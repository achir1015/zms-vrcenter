class_name CinemaPage
extends PanelContainer
## 電影播放室：大銀幕播放學習中心導覽與 8 支照護故事影片；播放時燈光自動調暗。

var _now: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.14, 0.15, 0.17), 0, 24))
	var v := Ui.vbox(self, 10)
	var t := Ui.label(v, "電影播放室", 40, Color(1, 0.85, 0.4))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_now = Ui.label(v, "請選擇影片", 24, Color(0.85, 0.88, 0.9), true)
	var h := Ui.hbox(v)
	Ui.button(h, "⏯ 暫停／繼續", func(): _scr().toggle_pause(), 24).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.button(h, "⏹ 停止", _stop, 24, Color(0.45, 0.48, 0.5)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := Ui.scroll(v)
	var list := Ui.vbox(sc, 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.button(list, "🎬 VR研習學習中心 導覽", _play.bind("res://assets/video/center_tour.ogv", "VR研習學習中心 導覽"), 24, Color(0.5, 0.2, 0.22)).alignment = HORIZONTAL_ALIGNMENT_LEFT
	Ui.button(list, "🎬 觀景台晨景（山谷雲海）", _play.bind("res://assets/video/center_view.ogv", "觀景台晨景"), 24, Color(0.5, 0.2, 0.22)).alignment = HORIZONTAL_ALIGNMENT_LEFT
	for u in App.main.skill_units:
		Ui.button(list, "🎬 %s（%s）" % [u.story, u.title], _play.bind(u.video, str(u.story)), 22, Color(0.3, 0.2, 0.24)).alignment = HORIZONTAL_ALIGNMENT_LEFT


func _scr() -> VideoScreen:
	return App.main.rooms.screens.get("cinema_screen")


func _play(path: String, t: String) -> void:
	_scr().play(path, "")
	_now.text = "正在播放：" + t
	_dim(true)


func _stop() -> void:
	_scr().stop()
	_now.text = "請選擇影片"
	_dim(false)


func _dim(on: bool) -> void:
	for l in App.main.rooms.lights_cinema:
		var tw := create_tween()
		tw.tween_property(l, "light_energy", 0.08 if on else 0.8, 1.5)
