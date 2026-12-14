extends Node
## 公共空間背景輕音樂：assets/bgm/ 裡的 mp3／ogg（Suno 產生，約 30 首、每首 3 分多鐘）。
## 只在一樓公共空間播放（戶外廣場、大門、簡介區、休息區、學習資源入口、觀景台）；
## 進入會議室、教室、電影播放室、遊戲空間、音樂欣賞區時淡出，走回公共空間再淡入，從原位置接著播。

const PUBLIC := ["outside", "entrance", "intro", "lounge", "portal", "balcony"]
const DIR := "res://assets/bgm/"

var player := AudioStreamPlayer.new()
var tracks: Array[String] = []
var idx := -1
var main: Node
var _level := 0.0          # 目前淡入程度 0～1
var _want := false
var _check_t := 0.0


func _ready() -> void:
	add_child(player)
	player.finished.connect(next)
	for f: String in ResourceLoader.list_directory(DIR):
		if (f.ends_with(".mp3") or f.ends_with(".ogg")) and not tracks.has(f):
			tracks.append(f)
	tracks.sort()
	if not tracks.is_empty():
		idx = randi() % tracks.size()
	print("DIAG bgm tracks=", tracks.size())


func next() -> void:
	if tracks.is_empty():
		return
	idx = (idx + 1) % tracks.size()
	player.stream = load(DIR + tracks[idx])
	player.play()


func in_public() -> bool:
	if main == null or not main.has_method("current_spot"):
		return false
	var spot: String = main.current_spot()
	if spot == "intro" and main.rooms and main.rooms.intro_mv_playing():
		return false                    # 大螢幕正在播 MV（有歌聲）→ 背景音樂先停
	return spot in PUBLIC


func _process(dt: float) -> void:
	if tracks.is_empty() or main == null:
		return
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 0.5
		var w := bool(App.settings.bgm_on) and in_public()
		if w != _want and App.args.has("diag"):
			print("BGM ", "淡入" if w else "淡出", " spot=", main.current_spot(), " track=", tracks[idx])
		_want = w
	_level = move_toward(_level, 1.0 if _want else 0.0, dt / 2.0)   # 2 秒淡入淡出
	var v := _level * float(App.settings.bgm_volume) * Snd.vol()
	if v <= 0.001:
		if player.playing:
			player.stream_paused = true
		return
	if player.stream == null:
		next()
	player.stream_paused = false
	player.volume_db = linear_to_db(v) + 6.0     # 合成曲 -17 LUFS，Quest 喇叭偏小聲，加 6 dB
