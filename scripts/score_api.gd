class_name SnowScoreApi
extends Node
## Supabase 점수판 REST 클라이언트 (snow_park_scores / snow_park_top_scores)

signal score_submitted(ok: bool)
signal scores_loaded(rows: Array)

var _http_submit: HTTPRequest
var _http_fetch: HTTPRequest


func _ready() -> void:
	_http_submit = HTTPRequest.new()
	_http_submit.accept_gzip = false
	_http_fetch = HTTPRequest.new()
	_http_fetch.accept_gzip = false
	add_child(_http_submit)
	add_child(_http_fetch)
	_http_submit.request_completed.connect(_on_submit_done)
	_http_fetch.request_completed.connect(_on_fetch_done)


func submit(nickname: String, score: int, round_reached: int, kills: int, mode: String) -> void:
	var body: String = JSON.stringify({
		"nickname": nickname.strip_edges().left(12),
		"score": score,
		"round_reached": round_reached,
		"kills": kills,
		"mode": mode,
	})
	var headers: PackedStringArray = SupabaseConfig.rest_headers()
	headers.append("Prefer: return=minimal")
	_http_submit.request(SupabaseConfig.URL + "/rest/v1/snow_park_scores", headers, HTTPClient.METHOD_POST, body)


func fetch_top(limit: int = 10) -> void:
	var url: String = SupabaseConfig.URL + "/rest/v1/snow_park_top_scores?select=nickname,score,round_reached,kills,mode&limit=%d" % limit
	_http_fetch.request(url, SupabaseConfig.rest_headers(), HTTPClient.METHOD_GET)


func _on_submit_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	score_submitted.emit(result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300)


func _on_fetch_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		scores_loaded.emit([])
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	scores_loaded.emit(parsed if parsed is Array else [])
