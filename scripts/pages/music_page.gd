class_name MusicPage
extends PanelContainer
## 音樂欣賞區：9 首原創輕音樂（由兩顆喇叭以立體聲場播放）、黑膠唱盤會轉。

var tracks: Array = []
var cur := -1
var _now: Label
var _list: VBoxContainer
var _play_btn: Button


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 24))
	var f := FileAccess.open("res://assets/music/tracks.json", FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_ARRAY:
			tracks = d
	var v := Ui.vbox(self, 10)
	Ui.header(v, "音樂欣賞", "坐下來，聽一首放鬆的音樂")
	_now = Ui.label(v, "尚未播放", 28, Ui.TEAL, true)
	var h := Ui.hbox(v)
	_play_btn = Ui.button(h, "▶ 播放", _toggle, 30)
	Ui.button(h, "⏭ 下一首", func(): _play(posmod(cur + 1, tracks.size())), 30)
	Ui.label(h, "音量", 26)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = float(App.settings.music_volume)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size.y = 40
	sl.value_changed.connect(func(x): App.settings.music_volume = x; _apply_vol(); App.save())
	h.add_child(sl)
	var sc := Ui.scroll(v)
	_list = Ui.vbox(sc, 8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in tracks.size():
		var t: Dictionary = tracks[i]
		var b := Ui.button(_list, "%d. %s　（%s）" % [i + 1, t.title, t.style], _play.bind(i), 24, Color(0.25, 0.35, 0.4))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	Ui.label(v, "曲目為本系列自製原創音樂。", 18, Ui.MUTED)


func _player() -> AudioStreamPlayer3D:
	return App.main.rooms.music3d


func _apply_vol() -> void:
	_player().volume_db = linear_to_db(maxf(float(App.settings.music_volume) * Snd.vol(), 0.001)) + 4.0


func _play(i: int) -> void:
	if tracks.is_empty():
		return
	cur = i
	var t: Dictionary = tracks[i]
	var st: AudioStreamOggVorbis = load("res://assets/music/" + str(t.file))
	var p := _player()
	p.stream = st
	_apply_vol()
	p.play()
	if not p.finished.is_connected(_next):
		p.finished.connect(_next)
	_now.text = "正在播放：%s（%s）" % [t.title, t.style]
	_play_btn.text = "⏸ 暫停"


func _next() -> void:
	_play(posmod(cur + 1, tracks.size()))


func _toggle() -> void:
	var p := _player()
	if cur < 0:
		_play(0)
	elif p.playing:
		p.stream_paused = true
		_play_btn.text = "▶ 播放"
	else:
		p.stream_paused = false
		if not p.playing:
			p.play()
		_play_btn.text = "⏸ 暫停"


func _process(dt: float) -> void:
	var p := _player()
	if p and p.playing and not p.stream_paused:
		var tt: Node3D = App.main.rooms.turntable
		tt.rotation.y += dt * 3.5
