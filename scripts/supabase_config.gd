class_name SupabaseConfig
extends RefCounted

# Supabase 프로젝트 주소와 publishable(공개) 키. 이 값은 브라우저에 노출되어도 괜찮습니다.
# service_role 키는 절대 여기 넣지 마세요.
const URL: String = "https://poebpikxbnzvbzrccvzt.supabase.co"
const PUBLISHABLE_KEY: String = "sb_publishable_bpbcOBeUWq_aW8pKCRit4Q_KMhUb9mL"


static func realtime_url() -> String:
	# 교실 서버(tools/lan_server.py)로 열었다면 같은 주소의 중계 서버에 붙는다
	var lan: String = _lan_realtime_url()
	if lan != "":
		return lan
	var host: String = URL.replace("https://", "wss://")
	return "%s/realtime/v1/websocket?apikey=%s&vsn=1.0.0" % [host, PUBLISHABLE_KEY]


static func _lan_realtime_url() -> String:
	if not OS.has_feature("web"):
		return ""
	var host: String = str(JavaScriptBridge.eval("location.host", true))
	var hostname: String = host.split(":")[0]
	var is_lan: bool = hostname == "localhost" or hostname.ends_with(".local") or hostname.is_valid_ip_address()
	if not is_lan:
		return ""
	var secure: bool = str(JavaScriptBridge.eval("location.protocol", true)) == "https:"
	return "%s://%s/realtime/v1/websocket?vsn=1.0.0" % ["wss" if secure else "ws", host]


static func rest_headers() -> PackedStringArray:
	return PackedStringArray([
		"apikey: " + PUBLISHABLE_KEY,
		"Authorization: Bearer " + PUBLISHABLE_KEY,
		"Content-Type: application/json",
	])
