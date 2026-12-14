class_name RtcRelayClient
extends RefCounted
## 방장 PC가 허브 역할을 겸하는 WebRTC 연결 모듈 (별도 허브 페이지 없음).
## - open_host(방코드): 방장이 방 코드를 신호 서버에 알리고, 참가자들의 연결을 받아 메시지를 전달합니다.
## - connect_room(방코드): 참가자가 방 코드로 방장을 찾아 직접 연결합니다.
## 연결 신호(SDP/ICE)만 Supabase 테이블 snow_park_signal 을 거치고(데스크톱·안드로이드는 Render 프록시 경유),
## 게임 메시지는 기기끼리 데이터 채널로 직접 주고받습니다.

signal mqtt_connected
signal mqtt_subscribed
signal mqtt_disconnected
signal mqtt_message(topic: String, payload: String)
signal stage(text: String)
signal room_missing

const SIGNAL_TABLE: String = "/rest/v1/snow_park_signal"
const SIGNAL_POLL_SEC: float = 0.6
const ADVERTISE_SEC: float = 8.0
const PEER_TIMEOUT_MS: int = 45000
const NATIVE_SIGNAL_BASE: String = "https://snowpark-signal.onrender.com/sig"
const ICE_CONFIG: Dictionary = {"iceServers": [
	{"urls": ["stun:stun.l.google.com:19302"]},
	{"urls": ["turn:openrelay.metered.ca:80", "turn:openrelay.metered.ca:443", "turn:openrelay.metered.ca:443?transport=tcp"], "username": "openrelayproject", "credential": "openrelayproject"},
]}

var is_mqtt_ready: bool = false
var connecting: bool = false
var sid: String = ""  # 게임 쪽 플레이어 id

var _peer_id: String = ""
var _target_id: String = ""  # 참가자: 연결할 방장 id
var _pc: WebRTCPeerConnection
var _channel: WebRTCDataChannel
var _joined: bool = false
var _room: String = ""
var _signal_timer: float = 0.0
var _remote_set: bool = false
var _pending_ice: Array = []

# --- 방장 모드 ---
var _host_mode: bool = false
var _host_room: String = ""
var _host_joined: bool = false
var _host_cfg: Dictionary = ICE_CONFIG
var _host_emit_pending: bool = false
var _advertise_timer: float = 0.0
var _peers: Dictionary = {}  # 참가자 peer_id -> {pc, ch, joined, room, sid, remote, pending, born}

# Supabase REST 요청 큐 (HTTPRequest 는 한 번에 하나만 처리)
var _http: HTTPRequest
var _http_busy: bool = false
var _queue: Array = []
var _current_cb: Callable = Callable()


# ---------------- 공개 API ----------------

func open_host(code: String) -> void:
	close()
	_host_mode = true
	_host_room = code
	_peer_id = "h%d%d" % [Time.get_ticks_usec(), randi() % 100000]
	_host_emit_pending = true
	_advertise_timer = 0.0
	connecting = false
	if not OS.has_feature("web"):
		_http_send(HTTPClient.METHOD_GET, "/ice", "", _on_host_cfg)


func connect_room(code: String) -> Error:
	close()
	_peer_id = "c%d%d" % [Time.get_ticks_usec(), randi() % 100000]
	_target_id = ""
	connecting = true
	_remote_set = false
	_http_send(HTTPClient.METHOD_GET, "%s?to_id=eq.room:%s&kind=eq.room&order=id.desc&limit=1" % [SIGNAL_TABLE, code], "", _on_room_found)
	return OK


func close() -> void:
	if _host_mode and not _host_room.is_empty():
		_http_send(HTTPClient.METHOD_DELETE, "%s?to_id=eq.room:%s&from_id=eq.%s" % [SIGNAL_TABLE, _host_room, _peer_id], "", Callable())
	for pid in _peers.keys():
		var info: Dictionary = _peers[pid]
		var ch = info["ch"]
		if ch != null:
			ch.close()
		var pc: WebRTCPeerConnection = info["pc"]
		pc.close()
	_peers.clear()
	_host_mode = false
	_host_room = ""
	_host_joined = false
	_host_emit_pending = false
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
	if _host_mode:
		_poll_host(delta)
		return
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
	if _host_mode:
		_host_joined = true
		_joined = true
		_room = _host_room
		mqtt_subscribed.emit()
		return
	if not is_mqtt_ready:
		return
	# "snowpark/pvp/1234/#" -> 방 코드 "1234"
	_room = topic.replace("/#", "").get_slice("/", 2)
	_send_text(JSON.stringify({"op": "join", "room": _room, "sid": sid}))


func publish(topic: String, payload: String) -> void:
	if _host_mode:
		if not _host_joined:
			return
		_broadcast(JSON.stringify({"t": topic, "p": payload}), "")
		return
	if not is_mqtt_ready or not _joined:
		return
	_send_text(JSON.stringify({"t": topic, "p": payload}))


# ---------------- 참가자 쪽 ----------------

func _on_room_found(ok: bool, text: String) -> void:
	if not connecting:
		return
	var rows: Variant = JSON.parse_string(text) if ok else null
	if not ok:
		connecting = false
		stage.emit("방 정보를 가져오지 못함 (인터넷 확인)")
		return
	if not (rows is Array) or rows.is_empty():
		connecting = false
		room_missing.emit()
		return
	_target_id = str(rows[0]["data"])
	stage.emit("방장 PC 찾음, 연결 요청 준비 중...")
	if OS.has_feature("web"):
		_start_peer(ICE_CONFIG)
	else:
		_http_send(HTTPClient.METHOD_GET, "/ice", "", _on_ice_fetched)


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


func _on_local_sdp(type: String, sdp: String) -> void:
	if _pc == null:
		return
	_pc.set_local_description(type, sdp)
	stage.emit("방장 PC에 연결 요청 보내는 중...")
	_send_signal(_target_id, type, sdp)


func _on_local_ice(media: String, index: int, cand_name: String) -> void:
	_send_signal(_target_id, "ice", JSON.stringify({"media": media, "index": index, "name": cand_name}))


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
			stage.emit("방장 PC 응답 받음, 연결 설정 중...")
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


# ---------------- 방장 쪽 ----------------

func _on_host_cfg(ok: bool, text: String) -> void:
	if not _host_mode or not ok:
		return
	var d: Variant = JSON.parse_string(text)
	if d is Dictionary and d.has("iceServers"):
		_host_cfg = d


func _poll_host(delta: float) -> void:
	if _host_emit_pending:
		_host_emit_pending = false
		is_mqtt_ready = true
		mqtt_connected.emit()
	_advertise_timer -= delta
	if _advertise_timer <= 0.0:
		_advertise_timer = ADVERTISE_SEC
		_advertise()
	_signal_timer += delta
	if _signal_timer >= SIGNAL_POLL_SEC:
		_signal_timer = 0.0
		_http_send(HTTPClient.METHOD_GET, "%s?to_id=eq.%s&order=id.asc" % [SIGNAL_TABLE, _peer_id], "", _on_host_signals)
	var now: int = Time.get_ticks_msec()
	for pid in _peers.keys():
		var info: Dictionary = _peers[pid]
		var pc: WebRTCPeerConnection = info["pc"]
		pc.poll()
		var ch = info["ch"]
		if ch != null and ch.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
			while ch.get_available_packet_count() > 0:
				_host_handle(pid, ch.get_packet().get_string_from_utf8())
		elif ch != null and ch.get_ready_state() == WebRTCDataChannel.STATE_CLOSED:
			_drop_peer(pid, true)
		elif now - int(info["born"]) > PEER_TIMEOUT_MS:
			_drop_peer(pid, false)


func _advertise() -> void:
	# 방 코드를 알리는 줄을 새로 쓴다 (이전 줄은 지움)
	var key: String = "room:" + _host_room
	_http_send(HTTPClient.METHOD_DELETE, "%s?to_id=eq.%s&from_id=eq.%s" % [SIGNAL_TABLE, key, _peer_id], "", Callable())
	var rows: Array = [{"from_id": _peer_id, "to_id": key, "kind": "room", "data": _peer_id}]
	_http_send(HTTPClient.METHOD_POST, SIGNAL_TABLE, JSON.stringify(rows), Callable())


func _on_host_signals(ok: bool, text: String) -> void:
	if not ok or not _host_mode:
		return
	var rows: Variant = JSON.parse_string(text)
	if not (rows is Array) or rows.is_empty():
		return
	var ids: Array = []
	for r in rows:
		ids.append(int(r["id"]))
		var kind: String = str(r["kind"])
		var src: String = str(r["from_id"])
		var data: String = str(r["data"])
		if kind == "offer":
			_host_accept(src, data)
		elif kind == "ice":
			_host_ice(src, data)
	_delete_signals(ids)


func _host_accept(pid: String, sdp: String) -> void:
	if _peers.has(pid):
		_drop_peer(pid, false)
	var pc := WebRTCPeerConnection.new()
	if pc.initialize(_host_cfg) != OK:
		return
	pc.session_description_created.connect(_on_host_sdp.bind(pid))
	pc.ice_candidate_created.connect(_on_host_ice.bind(pid))
	pc.data_channel_received.connect(_on_host_channel.bind(pid))
	var info: Dictionary = {"pc": pc, "ch": null, "joined": false, "room": "", "sid": "", "remote": false, "pending": [], "born": Time.get_ticks_msec()}
	_peers[pid] = info
	pc.set_remote_description("offer", sdp)
	info["remote"] = true
	for c in info["pending"]:
		pc.add_ice_candidate(c["media"], c["index"], c["name"])
	info["pending"].clear()
	pc.create_answer()


func _on_host_sdp(type: String, sdp: String, pid: String) -> void:
	var info: Dictionary = _peers.get(pid, {})
	if info.is_empty():
		return
	var pc: WebRTCPeerConnection = info["pc"]
	pc.set_local_description(type, sdp)
	if type == "answer":
		_send_signal(pid, "answer", sdp)


func _on_host_ice(media: String, index: int, cand_name: String, pid: String) -> void:
	_send_signal(pid, "ice", JSON.stringify({"media": media, "index": index, "name": cand_name}))


func _on_host_channel(ch: WebRTCDataChannel, pid: String) -> void:
	var info: Dictionary = _peers.get(pid, {})
	if not info.is_empty():
		info["ch"] = ch


func _host_ice(pid: String, data: String) -> void:
	var info: Dictionary = _peers.get(pid, {})
	if info.is_empty():
		return
	var cand: Variant = JSON.parse_string(data)
	if not (cand is Dictionary):
		return
	var c: Dictionary = cand
	if bool(info["remote"]):
		var pc: WebRTCPeerConnection = info["pc"]
		pc.add_ice_candidate(str(c["media"]), int(c["index"]), str(c["name"]))
	else:
		info["pending"].append(c)


func _host_handle(pid: String, text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed
	var info: Dictionary = _peers.get(pid, {})
	if info.is_empty():
		return
	if str(msg.get("op", "")) == "join":
		info["room"] = str(msg.get("room", ""))
		info["sid"] = str(msg.get("sid", ""))
		info["joined"] = true
		_send_to(info, JSON.stringify({"op": "joined"}))
		return
	if msg.has("t") and bool(info["joined"]) and str(info["room"]) == _host_room:
		# 보낸 기기를 뺀 같은 방 참가자들에게 전달하고, 방장 게임에도 전달
		_broadcast(text, pid)
		mqtt_message.emit(str(msg["t"]), str(msg.get("p", "")))


func _broadcast(text: String, except_pid: String) -> void:
	for pid in _peers.keys():
		if pid == except_pid:
			continue
		var info: Dictionary = _peers[pid]
		if not bool(info["joined"]) or str(info["room"]) != _host_room:
			continue
		_send_to(info, text)


func _send_to(info: Dictionary, text: String) -> void:
	var ch = info["ch"]
	if ch != null and ch.get_ready_state() == WebRTCDataChannel.STATE_OPEN:
		ch.put_packet(text.to_utf8_buffer())


func _drop_peer(pid: String, announce: bool) -> void:
	var info: Dictionary = _peers.get(pid, {})
	if info.is_empty():
		return
	_peers.erase(pid)
	if announce and bool(info["joined"]) and str(info["room"]) == _host_room and not str(info["sid"]).is_empty():
		# 나간 플레이어를 같은 방 사람들과 방장 게임에 알려서 캐릭터가 사라지게 함
		var t: String = "snowpark/pvp/%s/leave" % _host_room
		var p: String = JSON.stringify({"sid": info["sid"]})
		_broadcast(JSON.stringify({"t": t, "p": p}), "")
		mqtt_message.emit(t, p)
	var ch = info["ch"]
	if ch != null:
		ch.close()
	var pc: WebRTCPeerConnection = info["pc"]
	pc.close()


# ---------------- 신호 / HTTP 공통 ----------------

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


func _send_signal(to_id: String, kind: String, data: String) -> void:
	var rows: Array = [{"from_id": _peer_id, "to_id": to_id, "kind": kind, "data": data}]
	_http_send(HTTPClient.METHOD_POST, SIGNAL_TABLE, JSON.stringify(rows), _on_send_done.bind(kind))


func _on_send_done(ok: bool, _text: String, kind: String) -> void:
	if not ok:
		stage.emit("연결 요청 전송 실패 [%s] %s" % [kind, _text.left(140)])


func _delete_signals(ids: Array) -> void:
	if ids.is_empty():
		return
	var list: PackedStringArray = PackedStringArray()
	for i in ids:
		list.append(str(i))
	_http_send(HTTPClient.METHOD_DELETE, "%s?id=in.(%s)" % [SIGNAL_TABLE, ",".join(list)], "", Callable())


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
