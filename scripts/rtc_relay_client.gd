class_name RtcRelayClient
extends RefCounted
## Supabase Realtime 대신 WebRTC 데이터 채널로 교실 중계 PC(hub)와 연결하는 클라이언트.
## supabase_realtime_client.gd 와 같은 공개 API/신호를 가져서 network_manager.gd 를 그대로 쓴다.
## 연결 신호(SDP/ICE)만 Supabase 테이블 snow_park_signal 을 거치고, 게임 메시지는 중계 PC를 통해 주고받는다.

signal mqtt_connected
signal mqtt_subscribed
signal mqtt_disconnected
signal mqtt_message(topic: String, payload: String)
## 연결 단계 진단 문구 (상태 표시용)
signal stage(text: String)

const HUB_ID: String = "hub"
const SIGNAL_POLL_SEC: float = 0.6
const SIGNAL_TABLE: String = "/rest/v1/snow_park_signal"
## 데스크톱·안드로이드 빌드는 학교 네트워크가 Supabase 직접 요청을 막을 수 있어 Render 프록시를 거칩니다.
const NATIVE_SIGNAL_BASE: String = "https://snowpark-signal.onrender.com/sig"
const ICE_CONFIG: Dictionary = {"iceServers": [
	{"urls": ["stun:stun.l.google.com:19302"]},
	{"urls": ["turn:openrelay.metered.ca:80", "turn:openrelay.metered.ca:443", "turn:openrelay.metered.ca:443?transport=tcp"], "username": "openrelayproject", "credential": "openrelayproject"},
]}

var is_mqtt_ready: bool = false
var connecting: bool = false

var _peer_id: String = ""
var sid: String = ""  # 게임 쪽 플레이어 id (허브가 나갈 때 알리는 데 쓰임)
var _pc: WebRTCPeerConnection
var _channel: WebRTCDataChannel
var _joined: bool = false
var _room_prefix: String = ""
var _room: String = ""
var _signal_timer: float = 0.0
var _remote_set: bool = false
var _pending_ice: Array = []

# Supabase REST 요청 큐 (HTTPRequest 는 한 번에 하나만 처리)
var _http: HTTPRequest
var _http_busy: bool = false
var _queue: Array = []
var _current_cb: Callable = Callable()


func connect_broker(_url: String) -> Error:
	close()
	_peer_id = "c%d%d" % [Time.get_ticks_usec(), randi() % 100000]
	connecting = true
	_remote_set = false
	if OS.has_feature("web"):
		return _start_peer(ICE_CONFIG)
	# 데스크톱·안드로이드: 서버에서 임시 TURN 자격 정보를 받은 뒤 연결 시작 (실패 시 기본 설정 사용)
	_http_send(HTTPClient.METHOD_GET, "/ice", "", _on_ice_fetched)
	return OK


func _on_ice_fetched(ok: bool, text: String) -> void:
	if not connecting or _pc != null:
		return
	var cfg: Dictionary = ICE_CONFIG
	if ok:
		var d: Variant = JSON.parse_string(text)
		if d is Dictionary and d.has("iceServers"):
			cfg = d
	else:
		stage.emit("TURN 자격 정보를 받지 못해 기본 설정으로 연결합니다")
	_start_peer(cfg)


func _start_peer(cfg: Dictionary) -> Error:
	_pc = WebRTCPeerConnection.new()
	var err: Error = _pc.initialize(cfg)
	if err != OK:
		_pc = null
		connecting = false
		return err
	_pc.session_description_created.connect(_on_local_sdp)
	_pc.ice_candidate_created.connect(_on_local_ice)
	_channel = _pc.create_data_channel("relay", {"ordered": true})
	_pc.create_offer()
	return OK


func close() -> void:
	if _channel:
		_channel.close()
	if _pc:
		_pc.close()
	_channel = null
	_pc = null
	is_mqtt_ready = false
	connecting = false
	_joined = false
	_remote_set = false
	_pending_ice.clear()


func poll(delta: float) -> void:
	if _pc == null:
		return
	_pc.poll()

	_signal_timer += delta
	if _signal_timer >= SIGNAL_POLL_SEC:
		_signal_timer = 0.0
		_poll_signals()

	if not is_mqtt_ready:
		if _channel and _channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
			is_mqtt_ready = true
			connecting = false
			mqtt_connected.emit()
		return

	if _channel == null:
		return
	while _channel.get_available_packet_count() > 0:
		var text: String = _channel.get_packet().get_string_from_utf8()
		_handle_packet(text)
	if _channel.get_ready_state() == WebRTCDataChannel.STATE_CLOSED:
		is_mqtt_ready = false
		_joined = false
		mqtt_disconnected.emit()


func subscribe(topic: String) -> void:
	if not is_mqtt_ready:
		return
	# "snowpark/pvp/1234/#" -> 방 토픽 "snowpark/pvp/1234", 방 코드 "1234"
	_room_prefix = topic.replace("/#", "")
	_room = _room_prefix.get_slice("/", 2)
	_send_text(JSON.stringify({"op": "join", "room": _room, "sid": sid}))


func publish(topic: String, payload: String) -> void:
	if not is_mqtt_ready or not _joined:
		return
	_send_text(JSON.stringify({"t": topic, "p": payload}))


func _handle_packet(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed
	if str(msg.get("op", "")) == "joined":
		_joined = true
		mqtt_subscribed.emit()
		return
	if msg.has("t"):
		mqtt_message.emit(str(msg["t"]), str(msg.get("p", "")))


func _send_text(text: String) -> void:
	if _channel and _channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
		_channel.put_packet(text.to_utf8_buffer())


# --- 신호 교환 (Supabase REST) ---

func _on_local_sdp(type: String, sdp: String) -> void:
	if _pc == null:
		return
	_pc.set_local_description(type, sdp)
	stage.emit("선생님 PC에 연결 요청 보내는 중...")
	_send_signal(HUB_ID, type, sdp)


func _on_local_ice(media: String, index: int, cand_name: String) -> void:
	_send_signal(HUB_ID, "ice", JSON.stringify({"media": media, "index": index, "name": cand_name}))


func _send_signal(to_id: String, kind: String, data: String) -> void:
	var rows: Array = [{"from_id": _peer_id, "to_id": to_id, "kind": kind, "data": data}]
	_http_send(HTTPClient.METHOD_POST, SIGNAL_TABLE, JSON.stringify(rows), _on_send_done.bind(kind))


func _on_send_done(ok: bool, _text: String, kind: String) -> void:
	if not ok:
		stage.emit("연결 요청 전송 실패 [%s] %s" % [kind, _text.left(140)])


func _poll_signals() -> void:
	if _peer_id.is_empty() or _pc == null:
		return
	_http_send(HTTPClient.METHOD_GET, "%s?to_id=eq.%s&order=id.asc" % [SIGNAL_TABLE, _peer_id], "", _on_signals_fetched)


func _on_signals_fetched(ok: bool, text: String) -> void:
	if not ok:
		stage.emit("신호 서버에서 응답을 읽지 못함 (인터넷 확인)")
		return
	if _pc == null:
		return
	var rows: Variant = JSON.parse_string(text)
	if not (rows is Array) or rows.is_empty():
		return
	var ids: Array = []
	for r in rows:
		ids.append(int(r["id"]))
		var kind: String = str(r["kind"])
		var data: String = str(r["data"])
		if kind == "answer" and not _remote_set:
			stage.emit("선생님 PC 응답 받음, 연결 설정 중...")
			_pc.set_remote_description("answer", data)
			_remote_set = true
			for c in _pending_ice:
				_pc.add_ice_candidate(c["media"], c["index"], c["name"])
			_pending_ice.clear()
		elif kind == "ice":
			var cand: Variant = JSON.parse_string(data)
			if cand is Dictionary:
				if _remote_set:
					_pc.add_ice_candidate(str(cand["media"]), int(cand["index"]), str(cand["name"]))
				else:
					_pending_ice.append(cand)
	_delete_signals(ids)


func _delete_signals(ids: Array) -> void:
	if ids.is_empty():
		return
	var list: PackedStringArray = PackedStringArray()
	for i in ids:
		list.append(str(i))
	_http_send(HTTPClient.METHOD_DELETE, "%s?id=in.(%s)" % [SIGNAL_TABLE, ",".join(list)], "", Callable())


# --- HTTP 큐 ---

func _http_send(method: int, path: String, body: String, cb: Callable) -> void:
	_queue.append({"method": method, "path": path, "body": body, "cb": cb})
	_pump()


var _web_done_cb: JavaScriptObject


func _pump() -> void:
	if _http_busy or _queue.is_empty():
		return
	if OS.has_feature("web"):
		var wjob: Dictionary = _queue.pop_front()
		_current_cb = wjob["cb"]
		_http_busy = true
		_web_fetch(int(wjob["method"]), str(wjob["path"]), str(wjob["body"]))
		return
	if _http == null or not is_instance_valid(_http):
		_http = HTTPRequest.new()
		_http.accept_gzip = false
		_http.request_completed.connect(_on_http_done)
		Engine.get_main_loop().root.add_child(_http)
	var job: Dictionary = _queue.pop_front()
	_current_cb = job["cb"]
	var headers: PackedStringArray = SupabaseConfig.rest_headers()
	headers.append("Prefer: return=minimal")
	_http_busy = true
	var base: String = NATIVE_SIGNAL_BASE
	var err: Error = _http.request(base + str(job["path"]), headers, int(job["method"]), str(job["body"]))
	if err != OK:
		_http_busy = false
		var cb: Callable = _current_cb
		_current_cb = Callable()
		if cb.is_valid():
			cb.call(false, "")
		_pump()


func _web_fetch(method: int, path: String, body: String) -> void:
	var win: JavaScriptObject = JavaScriptBridge.get_interface("window")
	var headers: Dictionary = {}
	for h in SupabaseConfig.rest_headers():
		var i: int = h.find(":")
		headers[h.substr(0, i).strip_edges()] = h.substr(i + 1).strip_edges()
	headers["Prefer"] = "return=minimal"
	var verb: String = "POST"
	if method == HTTPClient.METHOD_GET:
		verb = "GET"
	elif method == HTTPClient.METHOD_DELETE:
		verb = "DELETE"
	_web_done_cb = JavaScriptBridge.create_callback(_on_web_done)
	win.__rtcDone = _web_done_cb
	win.__rtcUrl = SupabaseConfig.URL + path
	win.__rtcMethod = verb
	win.__rtcHeaders = JSON.stringify(headers)
	win.__rtcBody = body
	JavaScriptBridge.eval("""fetch(window.__rtcUrl, {
		method: window.__rtcMethod,
		headers: JSON.parse(window.__rtcHeaders),
		body: (window.__rtcMethod === 'POST') ? window.__rtcBody : undefined
	}).then(function (r) {
		return r.text().then(function (t) { window.__rtcDone(r.ok, t); });
	}).catch(function () { window.__rtcDone(false, ''); });""", true)


func _on_web_done(args: Array) -> void:
	var ok: bool = bool(args[0])
	var text: String = str(args[1])
	_http_busy = false
	var cb: Callable = _current_cb
	_current_cb = Callable()
	if cb.is_valid():
		cb.call(ok, text)
	_pump()


func _on_http_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http_busy = false
	var cb: Callable = _current_cb
	_current_cb = Callable()
	if cb.is_valid():
		var ok: bool = result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300
		var txt: String = body.get_string_from_utf8()
		if not ok:
			txt = "result=%d code=%d %s" % [result, code, txt.left(100)]
		cb.call(ok, txt)
	_pump()
