class_name SupabaseConfig
extends RefCounted

# Supabase 프로젝트 주소와 publishable(공개) 키. 이 값은 브라우저에 노출되어도 괜찮습니다.
# service_role 키는 절대 여기 넣지 마세요.
const URL: String = "https://poebpikxbnzvbzrccvzt.supabase.co"
const PUBLISHABLE_KEY: String = "sb_publishable_bpbcOBeUWq_aW8pKCRit4Q_KMhUb9mL"


static func realtime_url() -> String:
	var host: String = URL.replace("https://", "wss://")
	return "%s/realtime/v1/websocket?apikey=%s&vsn=1.0.0" % [host, PUBLISHABLE_KEY]


static func rest_headers() -> PackedStringArray:
	return PackedStringArray([
		"apikey: " + PUBLISHABLE_KEY,
		"Authorization: Bearer " + PUBLISHABLE_KEY,
		"Content-Type: application/json",
	])
