class_name SupabaseRealtimeClient
extends RefCounted
## mqtt_ws_client.gd 와 같은 공개 API를 가진 Supabase Realtime(Phoenix 채널) 클라이언트.
## network_manager.gd 는 이 클래스로 바꿔도 나머지 코드를 그대로 쓸 수 있습니다.
## 토픽 "snowpark/pvp/<방코드>/<이벤트>" 는 채널 "realtime:pvp-<방코드>" 의 broadcast 이벤트 "<이벤트>" 로 매핑됩니다.

signal mqtt_connected
signal mqtt_subscribed
signal mqtt_disconnected
signal mqtt_message(topic: String, payload: String)

const HEARTBEAT_SEC: float = 25.0

var ws := WebSocketPeer.new()
var broker_url: String = ""
var is_ws_open: bool = false
var is_mqtt_ready: bool = false
var connecting: bool = false

var _ref: int = 0
var _hb_timer: float = 0.0
var _joined: bool = false
var _join_ref: String = ""
var _room_prefix: String = ""   # 예: "snowpark/pvp/1234"
var _channel: String = ""       # 예: "pvp-1234"


func connect_broker(url: String) -> Error:
	close()
	broker_url = url
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 131072
	ws.outbound_buffer_size = 131072
	var err: Error = ws.connect_to_url(url)
	connecting = (err == OK)
	return err


func close() -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _joined:
		_send({"topic": _realtime_topic(), "event": "phx_leave", "payload": {}, "ref": _next_ref()})
	if ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		ws.close()
	is_ws_open = false
	is_mqtt_ready = false
	connecting = false
	_joined = false


func poll(delta: float) -> void:
	if not connecting and not is_ws_open:
		return

	ws.poll()
	var state: int = ws.get_ready_state()

	if state == WebSocketPeer.STATE_OPEN:
		if not is_ws_open:
			is_ws_open = true
			is_mqtt_ready = true
			connecting = false
			mqtt_connected.emit()

		_hb_timer += delta
		if _hb_timer >= HEARTBEAT_SEC:
			_hb_timer = 0.0
			_send({"topic": "phoenix", "event": "heartbeat", "payload": {}, "ref": _next_ref()})

		while ws.get_available_packet_count() > 0:
			var text: String = ws.get_packet().get_string_from_utf8()
			_handle_text(text)

	elif state == WebSocketPeer.STATE_CLOSED:
		if is_ws_open or connecting:
			is_ws_open = false
			is_mqtt_ready = false
			connecting = false
			_joined = false
			mqtt_disconnected.emit()


func subscribe(topic: String) -> void:
	if not is_mqtt_ready:
		return
	# "snowpark/pvp/1234/#" -> room prefix "snowpark/pvp/1234"
	_room_prefix = topic.replace("/#", "")
	_channel = "pvp-" + _room_prefix.get_slice("/", 2)
	_join_ref = _next_ref()
	_send({
		"topic": _realtime_topic(),
		"event": "phx_join",
		"payload": {
			"config": {
				"broadcast": {"ack": false, "self": false},
				"presence": {"key": ""},
			},
			"access_token": SupabaseConfig.PUBLISHABLE_KEY,
		},
		"ref": _join_ref,
		"join_ref": _join_ref,
	})


func publish(topic: String, payload: String) -> void:
	if not is_mqtt_ready or not _joined:
		return
	var sub: String = topic.get_file()
	var data: Variant = JSON.parse_string(payload)
	_send({
		"topic": _realtime_topic(),
		"event": "broadcast",
		"payload": {"type": "broadcast", "event": sub, "payload": data},
		"ref": null,
	})


func _realtime_topic() -> String:
	return "realtime:" + _channel


func _next_ref() -> String:
	_ref += 1
	return str(_ref)


func _send(obj: Dictionary) -> void:
	if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	ws.send_text(JSON.stringify(obj))


func _handle_text(text: String) -> void:
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var msg: Dictionary = parsed
	var event: String = str(msg.get("event", ""))
	var payload: Dictionary = {}
	if msg.get("payload") is Dictionary:
		payload = msg["payload"]

	match event:
		"phx_reply":
			if str(msg.get("ref", "")) == _join_ref:
				if str(payload.get("status", "")) == "ok":
					_joined = true
					mqtt_subscribed.emit()
				else:
					_joined = false
					mqtt_disconnected.emit()
		"broadcast":
			var inner_event: String = str(payload.get("event", ""))
			var inner: Variant = payload.get("payload", {})
			mqtt_message.emit("%s/%s" % [_room_prefix, inner_event], JSON.stringify(inner))
		"phx_close", "phx_error":
			_joined = false
