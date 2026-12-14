class_name VideoScreen
extends Control
## 大螢幕：播放 Ogg Theora 影片，也可以顯示簡報頁。

signal finished

var player: VideoStreamPlayer
var title := ""
var loop := false
var autoplay := ""
var _idle: Label
var _cap: Label
var _slide: PanelContainer
var _slide_title: Label
var _slide_body: Label
var _slide_foot: Label
var current := ""


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	player = VideoStreamPlayer.new()
	player.expand = true
	player.set_anchors_preset(Control.PRESET_FULL_RECT)
	player.volume_db = -4.0
	add_child(player)
	player.finished.connect(_on_finished)
	_idle = Label.new()
	_idle.text = title + "\n\n請在旁邊的面板選擇要播放的內容"
	_idle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_idle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_idle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_idle.add_theme_font_size_override("font_size", 44)
	_idle.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85))
	add_child(_idle)
	_cap = Label.new()
	_cap.position = Vector2(24, 16)
	_cap.add_theme_font_size_override("font_size", 28)
	_cap.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_cap.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_cap.add_theme_constant_override("outline_size", 6)
	add_child(_cap)
	_build_slide()
	if autoplay != "":
		play.call_deferred(autoplay, "")


## 玩家走遠時暫停播放（省 Quest 的解碼效能），走近再繼續
## hold：公共空間有好幾面 MV 螢幕時，只讓離玩家最近的那面播（聲音不重疊、Quest 只解一支影片）
var _far := false
var _hold := false
var _auto_paused := false
func set_far(far: bool) -> void:
	_far = far
	_apply_auto()


func set_hold(hold: bool) -> void:
	if hold == _hold:
		return
	_hold = hold
	_apply_auto()


func _apply_auto() -> void:
	var want := _far or _hold
	if want and player.is_playing() and not player.paused:
		player.paused = true
		_auto_paused = true
	elif not want and _auto_paused:
		player.paused = false
		_auto_paused = false


func _build_slide() -> void:
	_slide = PanelContainer.new()
	_slide.add_theme_stylebox_override("panel", Ui.card(Color(0.98, 0.98, 0.96), 0, 60))
	_slide.set_anchors_preset(Control.PRESET_FULL_RECT)
	_slide.visible = false
	add_child(_slide)
	var v := Ui.vbox(_slide, 22)
	var bar := ColorRect.new()
	bar.color = Ui.TEAL
	bar.custom_minimum_size = Vector2(0, 10)
	v.add_child(bar)
	_slide_title = Ui.label(v, "", 56, Ui.INK, true)
	_slide_body = Ui.label(v, "", 34, Ui.INK, true)
	_slide_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_slide_foot = Ui.label(v, "", 24, Ui.MUTED)


func play(path: String, cap := "") -> bool:
	_slide.visible = false
	if not ResourceLoader.exists(path):
		_idle.text = "找不到影片檔：\n" + path.get_file()
		_idle.visible = true
		return false
	player.stop()
	player.stream = load(path)
	player.play()
	_auto_paused = false
	_apply_auto()
	current = path
	_idle.visible = false
	_cap.text = cap
	return true


func stop() -> void:
	player.stop()
	current = ""
	_idle.text = title + "\n\n請在旁邊的面板選擇要播放的內容"
	_idle.visible = true
	_cap.text = ""


func toggle_pause() -> void:
	if player.is_playing():
		player.paused = not player.paused


func is_playing() -> bool:
	return player.is_playing() and not player.paused


func seek(sec: float) -> void:
	if player.is_playing():
		player.stream_position = sec


func position_sec() -> float:
	return player.stream_position if player.is_playing() else 0.0


func show_slide(t: String, body: String, foot := "") -> void:
	player.stop()
	current = ""
	_idle.visible = false
	_cap.text = ""
	_slide.visible = true
	_slide_title.text = t
	_slide_body.text = body
	_slide_foot.text = foot


func _on_finished() -> void:
	if loop and current != "":
		player.play()
		return
	finished.emit()
