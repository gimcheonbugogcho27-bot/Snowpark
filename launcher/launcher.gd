extends Control
## 우리반 중계 PC 실행기: 중계 페이지를 앱 창으로 띄우고 화면 꺼짐을 막습니다.

const HUB_URL := "https://snow-park.onrender.com/hub.html"

var _status: Label
var _pid: int = -1


func _ready() -> void:
	get_window().title = "우리반 중계 PC"
	DisplayServer.screen_set_keep_on(true)
	_build_ui()
	_open_hub()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.2, 0.14)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)

	var title := Label.new()
	title.text = "우리반 중계 PC"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	v.add_child(title)

	var info := Label.new()
	info.text = "이 창을 닫지 말고 켜 두세요.\n학생들은 snow-park.onrender.com 으로 접속하면 됩니다."
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 15)
	v.add_child(info)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 15)
	_status.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
	v.add_child(_status)

	var btn := Button.new()
	btn.text = "중계 창 다시 열기"
	btn.custom_minimum_size = Vector2(240, 44)
	btn.pressed.connect(_open_hub)
	v.add_child(btn)


func _open_hub() -> void:
	var exe := _find_browser()
	if exe.is_empty():
		OS.shell_open(HUB_URL)
		_status.text = "앱 창을 찾지 못해 기본 브라우저로 열었습니다."
		return
	_pid = OS.create_process(exe, ["--app=" + HUB_URL])
	_status.text = "중계 창 열림 · 화면 꺼짐 방지 켜짐" if _pid > 0 else "중계 창을 열지 못했습니다."


func _find_browser() -> String:
	var candidates := [
		"C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
		"C:/Program Files/Microsoft/Edge/Application/msedge.exe",
		"C:/Program Files/Google/Chrome/Application/chrome.exe",
		"C:/Program Files (x86)/Google/Chrome/Application/chrome.exe",
	]
	for c in candidates:
		if FileAccess.file_exists(c):
			return c
	return ""
