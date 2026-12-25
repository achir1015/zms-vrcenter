extends Node3D
## 各區域的家具、螢幕與互動面板。面板內容在 scripts/pages/*.gd。



var panels := {}          # id -> Panel3D（教學示範、測試會用到）
var screens := {}
var mv_list: Array = []         # 音樂 MV [{file, title}]（assets/video/mv/mv.json）
var pub := {}                   # 公共空間 MV 螢幕 id -> {"list": [{file, title}], "idx": int}
## 地點 → 該處的公共 MV 螢幕（播 MV 時背景輕音樂讓開）
# 只有一樓大廳中央電視牆播 MV（_mv_spot 保留給日後其他空間用）
const PUB_SPOT := {"intro": "intro_screen"}
var props := {}           # 護理實作教室的道具 name -> Node3D（步驟提到時發光）
var lights_cinema: Array = []
var music3d: AudioStreamPlayer3D
var turntable: Node3D
var main: Node


## step：每建好一區就呼叫（await），讓 VR 載入畫面更新
func build(p_main: Node, step := Callable()) -> void:
	main = p_main
	for part in [[_lobby, "大廳"], [_meeting, "會議室"], [_lounge, "休息區"], [_music, "音樂欣賞區"],
			[_portal, "學習資源入口"], [_practice, "護理實作教室"], [_media, "影音教室"], [_cinema, "電影播放室"],
			[_quiz_zone, "學科測驗區"], [_games, "遊戲空間"], [_elevators, "電梯"]]:
		part[0].call()
		if step.is_valid():
			await step.call(part[1])


## 面板 → 功能代號（用伺服器帳號登入時，沒有權限的教室面板會鎖住）
const PANEL_FUNC := {"meeting": "MEET", "practice": "PRAC", "practice_steps": "PRAC", "media": "MEDIA", "cinema": "CINE",
	"quiz": "QUIZ", "hoops": "GAME", "reaction": "GAME", "lab_face": "LAB", "lab_blink": "LAB", "lab_gaze": "LAB"}


func apply_perms() -> void:
	for id in PANEL_FUNC:
		var p: Panel3D = panels.get(id)
		if p == null:
			continue
		var f: String = PANEL_FUNC[id]
		var locked := App.server_user() and App.level(f) < 1
		p.set_lock(("%s 沒有「%s」的使用權限。\n請管理員在電腦的「VR管理伺服器」開放，或換帳號登入。" % [App.user_name(), App.FUNC_NAMES[f]]) if locked else "")


func _panel(id: String, page: Control, px: Vector2i, width: float, pos: Vector3, yaw := 0.0) -> Panel3D:
	var p := Panel3D.make(self, page, px, width, pos, yaw, id)
	panels[id] = p
	return p


func _screen(id: String, width: float, pos: Vector3, yaw := 0.0, px := Vector2i(1280, 720)) -> VideoScreen:
	var s := VideoScreen.new()
	var p := _panel(id, s, px, width, pos, yaw)
	screens[id] = s
	p.set_meta("screen", s)
	return s


# ================= 一樓 =================

func _lobby() -> void:
	# 學習中心簡介區：後牆大螢幕（播放導覽影片）＋左側簡介面板＋建築模型
	var wood := World.wood_mat(Color(0.7, 0.52, 0.34))
	Kit.span(self, Vector3(-5.2, 0, Lay.Z0), Vector3(5.2, 4.2, Lay.Z0 + 0.15), wood)
	var scr := _screen("intro_screen", 4.6, Vector3(1.6, 2.15, Lay.Z0 + 0.2))
	scr.title = "學習中心導覽影片"
	# 播放清單：導覽影片＋songs_mv 音樂 MV（assets/video/mv，tools/xkv2ogv.py 由 .xkv 轉檔），依序輪播
	_load_mv()
	_pub_screen("intro_screen", [{"file": "res://assets/video/center_tour.ogv", "title": ""}] + mv_list)
	_panel("intro", IntroPage.new(), Vector2i(1000, 1580), 1.9, Vector3(-3.4, 1.95, Lay.Z0 + 0.22))
	Kit.sign(self, "學習中心簡介區", Vector3(0, 3.95, Lay.Z0 + 0.2), 0.0, 3.0)
	# 接待櫃台
	Kit.box(self, Vector3(3.2, 1.05, 0.7), Vector3(-1.0, 0.52, 1.6), Kit.col(Color(0.95, 0.94, 0.92), 0.4))
	Kit.box(self, Vector3(3.3, 0.05, 0.8), Vector3(-1.0, 1.07, 1.6), wood, false)
	Kit.label(self, "服務台", Vector3(-1.0, 0.7, 1.96), 56, Ui.TEAL)
	# 建築模型（小型三層樓）
	var model := Node3D.new()
	model.position = Vector3(3.6, 0.95, -5.2)
	add_child(model)
	Kit.box(model, Vector3(1.0, 0.9, 0.7), Vector3(0, -0.5, 0), Kit.col(Color(0.92, 0.92, 0.9), 0.5), true)
	for i in 3:
		Kit.box(model, Vector3(0.6, 0.11, 0.36), Vector3(0, 0.04 + i * 0.13, 0), Kit.col(Color(0.96, 0.96, 0.95)), false)
		Kit.box(model, Vector3(0.58, 0.1, 0.34), Vector3(0, 0.1 + i * 0.13, 0), Kit.glass(Color(0.6, 0.8, 0.9, 0.5)), false)
	Kit.label(model, "學習中心模型", Vector3(0, -0.2, 0.36), 36, Ui.INK)
	World.plant(self, Vector3(-5.8, 0, -8.2))
	World.plant(self, Vector3(5.8, 0, -8.2))
	World.plant(self, Vector3(-3.0, 0, 8.2))
	World.plant(self, Vector3(3.0, 0, 8.2))


# ================= 公共空間 MV 螢幕 =================

## 一組公共 MV 螢幕：螢幕（底部 1.0 公尺高）＋右側點歌小面板；stand＝直立式腳架，否則為電視櫃
func _mv_spot(id: String, panel_id: String, heading: String, base: Vector3, yaw: float, width: float, stand: bool) -> void:
	_load_mv()
	var r := deg_to_rad(yaw)
	var fwd := Vector3(sin(r), 0, cos(r))              # 螢幕正面朝向
	var side := Vector3(cos(r), 0, -sin(r))           # 看著螢幕時的右手方向
	var h := width * 9.0 / 16.0
	var center := base + Vector3(0, 1.0 + h / 2.0, 0)
	var dark := Kit.col(Color(0.12, 0.13, 0.15), 0.5, 0.3)
	Kit.box(self, Vector3(width + 0.12, h + 0.12, 0.08), center - fwd * 0.05, dark, false, r)
	if stand:
		Kit.box(self, Vector3(0.14, 1.0, 0.1), base + Vector3(0, 0.5, 0) - fwd * 0.08, dark, true, r)
		Kit.box(self, Vector3(1.0, 0.05, 0.6), base + Vector3(0, 0.025, 0), dark, false, r)
	else:
		Kit.box(self, Vector3(width * 0.9, 0.5, 0.45), base + Vector3(0, 0.25, 0) + fwd * 0.1, World.wood_mat(Color(0.4, 0.3, 0.22)), true, r)
	var scr := _screen(id, width, center, yaw, Vector2i(1280, 720))
	scr.title = heading
	_pub_screen(id, mv_list.duplicate())
	var pg := MvPage.new()
	pg.screen_id = id
	pg.heading = heading
	_panel(panel_id, pg, Vector2i(700, 900), 1.0, base + side * (width / 2.0 + 0.7) + Vector3(0, 1.35, 0), yaw)

func _load_mv() -> void:
	if not mv_list.is_empty():
		return
	var fa := FileAccess.open("res://assets/video/mv/mv.json", FileAccess.READ)
	if fa:
		var mv = JSON.parse_string(fa.get_as_text())
		if typeof(mv) == TYPE_ARRAY:
			for it in mv:
				mv_list.append({"file": "res://assets/video/mv/" + str(it.file), "title": "♪ " + str(it.title)})


func _pub_screen(id: String, list: Array) -> void:
	var scr: VideoScreen = screens[id]
	pub[id] = {"list": list, "idx": -1}
	scr.loop = list.size() == 1
	scr.finished.connect(func(): pub_next(id, 1))
	if not list.is_empty():
		pub_play.call_deferred(id, 0)


## 換片：step=1 下一部、-1 上一部、0 從頭
func pub_next(id: String, step := 1) -> void:
	var p: Dictionary = pub.get(id, {})
	if p.is_empty() or p.list.is_empty():
		return
	pub_play(id, 0 if step == 0 else posmod(int(p.idx) + step, p.list.size()))


## 播指定的第幾部（清單裡的位置）
func pub_play(id: String, idx: int) -> void:
	var p: Dictionary = pub.get(id, {})
	var scr: VideoScreen = screens.get(id)
	if p.is_empty() or scr == null or idx < 0 or idx >= p.list.size():
		return
	p.idx = idx
	var it: Dictionary = p.list[idx]
	scr.play(it.file, it.title)
	print("DIAG ", id, " ", idx, " ", it.file.get_file())


## 一樓簡介區大螢幕（舊名稱，面板與測試在用）
func intro_next(step := 1) -> void:
	pub_next("intro_screen", step)


## 某個地點的公共螢幕是否正在播 MV（有歌聲 → 背景輕音樂先停）
func mv_playing_at(spot: String) -> bool:
	var id: String = PUB_SPOT.get(spot, "")
	var p: Dictionary = pub.get(id, {})
	if p.is_empty() or int(p.idx) < 0:
		return false
	return str(p.list[p.idx].title) != "" and (screens[id] as VideoScreen).is_playing()


func intro_mv_playing() -> bool:
	return mv_playing_at("intro")


## 好幾面公共螢幕時，只讓離玩家最近（同一層、10 公尺內）的那面播放，其他暫停
var _pub_t := 0.0
func _process(dt: float) -> void:
	_pub_t -= dt
	if _pub_t > 0.0 or pub.size() < 2:
		return
	_pub_t = 0.5
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# 選「10 公尺內、同一層」且最靠近視線正前方的螢幕（距離 ×（2－朝向），背後的螢幕分數會變很大）
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var best := ""
	var best_s := INF
	for id in pub:
		var panel: Node3D = panels.get(id)
		if panel == null:
			continue
		var d := panel.global_position - cam.global_position
		var flat := Vector3(d.x, 0, d.z)
		var dist := flat.length()
		if absf(d.y) > 3.2 or dist > 10.0:
			continue
		var score := dist * (2.0 - fwd.dot(flat / maxf(dist, 0.01)))
		if score < best_s:
			best_s = score
			best = id
	for id in pub:
		(screens[id] as VideoScreen).set_hold(id != best)


func _meeting() -> void:
	var wood := World.wood_mat(Color(0.55, 0.38, 0.24))
	Kit.box(self, Vector3(1.4, 0.06, 4.4), Vector3(-10.5, 0.76, -5.0), wood)
	for z in [-6.6, -5.0, -3.4]:
		Kit.cyl(self, 0.05, 0.73, Vector3(-10.5, 0, z), Kit.col(Color(0.2, 0.2, 0.2), 0.4, 0.6))
	for s in [-1.0, 1.0]:
		for z in [-6.5, -5.0, -3.5]:
			chair(self, Vector3(-10.5 + s * 1.15, 0, z), PI / 2 * s)
	var scr := _screen("meeting_screen", 3.4, Vector3(-14.8, 1.9, -5.0), 90.0, Vector2i(1280, 720))
	scr.title = "會議簡報"
	_panel("meeting", MeetingPage.new(), Vector2i(900, 620), 1.1, Vector3(-7.6, 1.3, -2.4), -50.0)
	World.plant(self, Vector3(-14.3, 0, -1.6))


func _lounge() -> void:
	var fabric := Kit.tex("leather", 0.8, Color(0.78, 0.74, 0.68))
	sofa(self, Vector3(-11.5, 0, 6.6), 0.0, fabric)
	sofa(self, Vector3(-13.6, 0, 3.8), -PI / 2, fabric)
	sofa(self, Vector3(-8.0, 0, 6.6), 0.0, Kit.tex("leather", 0.8, Color(0.55, 0.62, 0.6)))
	var wood := World.wood_mat(Color(0.6, 0.44, 0.28))
	Kit.cyl(self, 0.55, 0.42, Vector3(-10.5, 0, 4.4), wood, true)
	Kit.cyl(self, 0.4, 0.42, Vector3(-7.5, 0, 4.0), wood, true)
	# 書櫃
	Kit.box(self, Vector3(0.4, 2.0, 3.0), Vector3(-14.7, 1.0, -0.2 + 2.4), wood)
	for i in 4:
		for k in 8:
			var c := Color.from_hsv(fmod(i * 0.21 + k * 0.13, 1.0), 0.45, 0.75)
			Kit.box(self, Vector3(0.25, 0.3, 0.12), Vector3(-14.45, 0.35 + i * 0.48, 1.0 + k * 0.32), Kit.col(c), false)
	# 飲水機
	Kit.box(self, Vector3(0.45, 1.3, 0.45), Vector3(-5.6, 0.65, 8.3), Kit.col(Color(0.9, 0.9, 0.92), 0.3, 0.2))
	Kit.cyl(self, 0.16, 0.45, Vector3(-5.6, 1.3, 8.3), Kit.glass(Color(0.6, 0.8, 1.0, 0.5)))
	Kit.sign(self, "休息空間區", Vector3(-10.0, 3.0, 8.7), PI, 2.4)
	_panel("lounge", LoungePage.new(), Vector2i(800, 620), 1.0, Vector3(-6.0, 1.35, 2.6), -140.0)
	World.plant(self, Vector3(-14.2, 0, 8.3))


func _music() -> void:
	var wood := World.wood_mat(Color(0.5, 0.34, 0.22))
	# 吸音牆板
	for i in 6:
		Kit.box(self, Vector3(1.0, 2.6, 0.08), Vector3(5.6 + i * 1.1, 1.6, Lay.Z0 + 0.06), Kit.col(Color(0.3 + 0.05 * (i % 2), 0.34, 0.38), 0.95), false)
	# 喇叭
	for x in [5.4, 11.6]:
		Kit.box(self, Vector3(0.45, 1.2, 0.4), Vector3(x, 0.6, -7.4), Kit.col(Color(0.12, 0.12, 0.13), 0.5))
		Kit.cyl(self, 0.14, 0.05, Vector3(x, 0.75, -7.18), Kit.col(Color(0.25, 0.25, 0.27))).rotation.x = PI / 2
		Kit.cyl(self, 0.07, 0.05, Vector3(x, 1.05, -7.18), Kit.col(Color(0.25, 0.25, 0.27))).rotation.x = PI / 2
	# 黑膠唱盤
	Kit.box(self, Vector3(1.4, 0.8, 0.6), Vector3(8.5, 0.4, -7.6), wood)
	turntable = Node3D.new()
	turntable.position = Vector3(8.3, 0.84, -7.6)
	add_child(turntable)
	Kit.cyl(turntable, 0.22, 0.02, Vector3.ZERO, Kit.col(Color(0.05, 0.05, 0.05), 0.3))
	Kit.cyl(turntable, 0.06, 0.021, Vector3.ZERO, Kit.col(Color(0.8, 0.2, 0.2)))
	Kit.box(turntable, Vector3(0.02, 0.01, 0.16), Vector3(0.12, 0.03, 0.0), Kit.col(Color(0.9, 0.9, 0.9)), false)
	# 單人沙發
	var fabric := Kit.tex("leather", 0.8, Color(0.85, 0.8, 0.72))
	for x in [6.5, 8.5, 10.5]:
		armchair(self, Vector3(x, 0, -4.6), 0.0, fabric)
	music3d = AudioStreamPlayer3D.new()
	music3d.position = Vector3(8.5, 1.4, -7.0)
	music3d.unit_size = 6.0
	music3d.max_distance = 30.0
	add_child(music3d)
	Kit.sign(self, "音樂欣賞區", Vector3(8.5, 3.45, Lay.Z0 + 0.12), 0.0, 2.4)
	_panel("music", MusicPage.new(), Vector2i(1000, 760), 1.5, Vector3(10.6, 1.5, -6.9), -20.0)


func _portal() -> void:
	# 學習資源入口：直立觸控機台（面向西）
	var p := _panel("portal", PortalPage.new(), Vector2i(1100, 1300), 1.6, Vector3(9.4, 1.55, 5.2), -90.0)
	Kit.box(self, Vector3(0.3, 2.2, 1.9), Vector3(9.62, 1.1, 5.2), Kit.col(Color(0.92, 0.93, 0.93), 0.4))
	Kit.sign(self, "學習資源入口", Vector3(9.45, 2.85, 5.2), -PI / 2, 2.4)
	p.position.x = 9.45


# ================= 二樓 =================

func _practice() -> void:
	var y := Lay.FH
	# 病床
	bed(self, Vector3(-9.0, y, -6.2))
	# 床旁桌與用物
	Kit.box(self, Vector3(0.6, 0.8, 0.5), Vector3(-7.5, y + 0.4, -7.4), Kit.col(Color(0.92, 0.92, 0.9), 0.5))
	var tray := Kit.box(self, Vector3(0.5, 0.03, 0.34), Vector3(-7.5, y + 0.82, -7.4), Kit.col(Color(0.7, 0.75, 0.8), 0.3, 0.5), false)
	props["托盤"] = tray
	props["耳溫槍"] = Kit.box(self, Vector3(0.05, 0.14, 0.05), Vector3(-7.62, y + 0.9, -7.36), Kit.col(Color(0.95, 0.95, 0.95), 0.4), false)
	props["血壓計"] = Kit.box(self, Vector3(0.16, 0.08, 0.12), Vector3(-7.4, y + 0.88, -7.42), Kit.col(Color(0.85, 0.87, 0.9), 0.4), false)
	props["紀錄單"] = Kit.box(self, Vector3(0.21, 0.005, 0.29), Vector3(-7.4, y + 0.81, -7.0), Kit.col(Color(0.98, 0.98, 0.98)), false)
	# 洗手台
	Kit.box(self, Vector3(1.2, 0.85, 0.55), Vector3(-13.9, y + 0.43, -8.4), Kit.col(Color(0.95, 0.95, 0.96), 0.3))
	props["洗手"] = Kit.box(self, Vector3(0.6, 0.1, 0.4), Vector3(-13.9, y + 0.86, -8.4), Kit.col(Color(0.85, 0.88, 0.9), 0.2, 0.4), false)
	Kit.cyl(self, 0.02, 0.3, Vector3(-13.9, y + 0.88, -8.6), Kit.col(Color(0.8, 0.8, 0.82), 0.2, 0.9))
	Kit.label(self, "洗手台", Vector3(-13.9, y + 1.6, -8.75), 48, Ui.TEAL)
	# 輪椅
	props["輪椅"] = wheelchair(self, Vector3(-12.0, y, -4.0), 0.6)
	# 餐車／餐食
	Kit.box(self, Vector3(0.9, 0.05, 0.45), Vector3(-6.0, y + 0.9, -4.3), Kit.col(Color(0.8, 0.82, 0.84), 0.3, 0.5), false)
	props["餐食"] = Kit.cyl(self, 0.1, 0.06, Vector3(-6.1, y + 0.93, -4.3), Kit.col(Color(0.97, 0.95, 0.9)))
	Kit.box(self, Vector3(0.9, 0.9, 0.05), Vector3(-6.0, y + 0.45, -4.3), Kit.col(Color(0.6, 0.62, 0.64), 0.3, 0.6), false)
	# 急救：AED 掛牆
	props["AED"] = Kit.box(self, Vector3(0.4, 0.45, 0.12), Vector3(-14.85, y + 1.4, -5.0), Kit.col(Color(0.1, 0.6, 0.3), 0.4), false)
	props["AED"].rotation.y = PI / 2
	Kit.label(self, "AED", Vector3(-14.78, y + 1.4, -5.0), 40, Color.WHITE, PI / 2)
	_panel("practice", PracticePage.new(), Vector2i(1100, 1000), 1.8, Vector3(-12.6, y + 1.55, -2.0), 135.0)
	_panel("practice_steps", StepBoard.new(), Vector2i(1400, 600), 3.2, Vector3(-9.0, y + 2.6, Lay.Z0 + 0.05))


func _media() -> void:
	var y := Lay.FH
	var scr := _screen("media_screen", 4.2, Vector3(2.5, y + 2.2, Lay.Z0 + 0.1))
	scr.title = "護理影音學習"
	# 桌椅（三排電腦桌）
	var desk := Kit.col(Color(0.95, 0.95, 0.94), 0.5)
	for r in 2:
		var z := -5.2 + r * 1.8
		Kit.box(self, Vector3(5.0, 0.05, 0.7), Vector3(2.5, y + 0.74, z), desk)
		for x in [0.8, 2.5, 4.2]:
			Kit.box(self, Vector3(0.55, 0.34, 0.03), Vector3(x, y + 0.98, z - 0.2), Kit.col(Color(0.1, 0.1, 0.12)), false)
			Kit.box(self, Vector3(0.5, 0.29, 0.005), Vector3(x, y + 0.98, z - 0.18), Kit.emit(Color(0.35, 0.55, 0.75), 0.8), false)
			chair(self, Vector3(x, y, z + 0.6), 0.0)
	_panel("media", MediaPage.new(), Vector2i(1000, 1100), 1.5, Vector3(6.6, y + 1.5, -5.0), -70.0)


func _cinema() -> void:
	var y := Lay.FH
	var scr := _screen("cinema_screen", 7.6, Vector3(-10.0, y + 2.25, 1.25), 0.0)
	scr.title = "電影播放室"
	# 階梯座位（面向 -Z）
	var seat := Kit.tex("leather", 0.8, Color(0.55, 0.12, 0.14))
	for r in 3:
		var z := 4.2 + r * 1.3
		var h := r * 0.25
		if r > 0:
			Kit.span(self, Vector3(-14.9, y, z - 0.65), Vector3(-5.2, y + h, z + 0.65), Kit.col(Color(0.18, 0.18, 0.2), 0.9))
		for i in 6:
			armchair(self, Vector3(-13.2 + i * 1.3, y + h, z), 0.0, seat, 0.85)
	var dark := Kit.col(Color(0.1, 0.1, 0.12), 0.95)
	Kit.span(self, Vector3(-15, y + 0.01, 1.1), Vector3(-5.1, y + 0.02, 8.3), dark, false)
	var l1 := Kit.light(self, Vector3(-10, y + 3.6, 3.0), 0.8, 8.0)
	var l2 := Kit.light(self, Vector3(-10, y + 3.6, 6.5), 0.8, 8.0)
	lights_cinema = [l1, l2]
	_panel("cinema", CinemaPage.new(), Vector2i(900, 900), 1.1, Vector3(-5.6, y + 1.3, 6.2), -90.0)


func _quiz_zone() -> void:
	var y := Lay.FH
	_panel("quiz", QuizPage.new(), Vector2i(1200, 1000), 2.0, Vector3(5.0, y + 1.6, 7.8), 180.0)
	Kit.box(self, Vector3(2.3, 0.08, 0.6), Vector3(5.0, y + 0.45, 7.9), Kit.col(Color(0.92, 0.92, 0.92)), true)
	Kit.sign(self, "學科測驗區", Vector3(5.0, y + 3.0, 8.4), PI, 2.4)
	var fabric := Kit.tex("leather", 0.8, Color(0.6, 0.7, 0.72))
	sofa(self, Vector3(-1.5, y, 7.6), PI, fabric)
	World.plant(self, Vector3(9.0, y, 8.2))
	World.plant(self, Vector3(-4.0, y, 4.0))


# ================= 三樓 =================

func _games() -> void:
	var y := 2 * Lay.FH
	Kit.sign(self, "遊戲活動空間", Vector3(-3.6, y + 3.6, Lay.Z0 + 0.12), 0.0, 3.0)
	# 知識投籃：四個籃框掛在後牆
	var hoops := HoopsGame.new()
	hoops.name = "Hoops"
	add_child(hoops)
	hoops.build(Vector3(-9.0, y, Lay.Z0))
	_panel("hoops", hoops.page, Vector2i(1200, 760), 2.2, Vector3(-9.0, y + 1.5, -4.0), 0.0)
	# 眼動反應遊戲：目標牆
	var react := ReactionGame.new()
	react.name = "Reaction"
	add_child(react)
	react.build(Vector3(1.0, y, Lay.Z0))
	_panel("reaction", react.page, Vector2i(900, 560), 1.4, Vector3(4.2, y + 1.3, -3.4), -35.0)
	# Quest Pro 感測實驗室：三片除錯面板（表情、眨眼、眼動）
	_panel("lab_face", FaceDebugPage.new(), Vector2i(1100, 1000), 1.6, Vector3(6.6, y + 1.7, -1.6), 25.0)
	_panel("lab_blink", BlinkPage.new(), Vector2i(900, 900), 1.3, Vector3(8.6, y + 1.7, -2.1), 0.0)
	_panel("lab_gaze", GazeDebugPage.new(), Vector2i(900, 900), 1.3, Vector3(10.6, y + 1.7, -1.6), -25.0)
	for id in ["lab_face", "lab_blink", "lab_gaze"]:      # 表情、眨眼、眼動屬於敏感資料，不出現在畫面分享
		(panels[id] as Panel3D).set_private()
	Kit.sign(self, "Quest Pro 感測實驗室", Vector3(8.6, y + 3.0, -2.2), 0.0, 3.2)
	# 擺設：撞球桌、桌上冰球、街機、懶骨頭
	pool_table(self, Vector3(-6.0, y, 5.0))
	Kit.box(self, Vector3(1.2, 0.8, 2.2), Vector3(-1.5, y + 0.4, 5.5), Kit.col(Color(0.95, 0.95, 0.97), 0.3))
	Kit.box(self, Vector3(1.1, 0.02, 2.1), Vector3(-1.5, y + 0.81, 5.5), Kit.col(Color(0.85, 0.92, 1.0), 0.1))
	for i in 3:
		arcade(self, Vector3(10.5 + i * 1.1, y, 7.8), 0.0, Color.from_hsv(0.55 + i * 0.12, 0.7, 0.9))
	for i in 4:
		Kit.sphere(self, 0.42, Vector3(2.0 + i * 1.3, y + 0.3, 7.5), Kit.col(Color.from_hsv(0.08 + i * 0.2, 0.55, 0.85), 0.9)).scale = Vector3(1, 0.65, 1)
	World.plant(self, Vector3(-14.0, y, 8.2))
	World.plant(self, Vector3(-14.0, y, -8.2))


## 樓層按鈕（像電梯面板，放在每層樓梯口）
func _elevators() -> void:
	for f in 3:
		var y := f * Lay.FH
		_panel("lift_%d" % f, LiftPage.new(), Vector2i(560, 760), 0.55, Vector3(11.6, y + 1.35, 1.0), -60.0)


# ================= 家具 =================

static func chair(parent: Node, pos: Vector3, yaw: float) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	var c := Kit.col(Color(0.22, 0.23, 0.25), 0.6)
	Kit.box(n, Vector3(0.48, 0.06, 0.46), Vector3(0, 0.46, 0), c, true)
	Kit.box(n, Vector3(0.48, 0.5, 0.05), Vector3(0, 0.75, 0.22), c, false)
	Kit.cyl(n, 0.03, 0.43, Vector3(0, 0, 0), Kit.col(Color(0.6, 0.6, 0.62), 0.3, 0.8))


static func sofa(parent: Node, pos: Vector3, yaw: float, mat: Material) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	Kit.box(n, Vector3(2.2, 0.42, 0.9), Vector3(0, 0.21, 0), mat, true)
	Kit.box(n, Vector3(2.2, 0.5, 0.22), Vector3(0, 0.62, 0.34), mat, false)
	Kit.box(n, Vector3(0.22, 0.3, 0.9), Vector3(-1.0, 0.55, 0), mat, false)
	Kit.box(n, Vector3(0.22, 0.3, 0.9), Vector3(1.0, 0.55, 0), mat, false)
	for x in [-0.5, 0.5]:
		Kit.box(n, Vector3(0.9, 0.12, 0.7), Vector3(x, 0.47, -0.05), mat, false)


static func armchair(parent: Node, pos: Vector3, yaw: float, mat: Material, s := 1.0) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	parent.add_child(n)
	Kit.box(n, Vector3(0.8, 0.42, 0.8), Vector3(0, 0.21, 0), mat, true)
	Kit.box(n, Vector3(0.8, 0.55, 0.18), Vector3(0, 0.68, 0.31), mat, false)
	Kit.box(n, Vector3(0.14, 0.26, 0.8), Vector3(-0.33, 0.55, 0), mat, false)
	Kit.box(n, Vector3(0.14, 0.26, 0.8), Vector3(0.33, 0.55, 0), mat, false)


static func bed(parent: Node, pos: Vector3) -> void:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	var metal := Kit.col(Color(0.82, 0.84, 0.86), 0.3, 0.6)
	Kit.box(n, Vector3(1.0, 0.12, 2.1), Vector3(0, 0.55, 0), metal, true)
	Kit.box(n, Vector3(0.95, 0.16, 2.0), Vector3(0, 0.69, 0), Kit.col(Color(0.96, 0.96, 0.97), 0.9), false)
	Kit.box(n, Vector3(0.96, 0.05, 1.3), Vector3(0, 0.79, 0.35), Kit.col(Color(0.55, 0.75, 0.85), 0.9), false)
	Kit.box(n, Vector3(0.6, 0.12, 0.35), Vector3(0, 0.82, -0.78), Kit.col(Color(1, 1, 1), 0.9), false)
	for z in [-1.0, 1.0]:
		Kit.box(n, Vector3(1.0, 0.5, 0.05), Vector3(0, 0.85, z * 1.05), metal, false)
	for x in [-0.52, 0.52]:
		Kit.box(n, Vector3(0.03, 0.25, 0.9), Vector3(x, 0.92, -0.2), metal, false)
		for z in [-0.95, 0.95]:
			Kit.cyl(n, 0.03, 0.5, Vector3(x * 0.9, 0, z), metal)
	# 臥床長者（簡化人形）
	var skin := Kit.col(Color(0.88, 0.72, 0.6), 0.7)
	Kit.sphere(n, 0.12, Vector3(0, 0.92, -0.72), skin)
	Kit.sphere(n, 0.125, Vector3(0, 0.98, -0.74), Kit.col(Color(0.85, 0.85, 0.85), 0.9)).scale = Vector3(1, 0.55, 1)
	var body := Kit.box(n, Vector3(0.42, 0.16, 0.8), Vector3(0, 0.84, -0.1), Kit.col(Color(0.62, 0.78, 0.86), 0.9), false)
	body.scale = Vector3(1, 1, 1)
	Kit.box(n, Vector3(0.1, 0.08, 0.55), Vector3(-0.3, 0.86, -0.1), skin, false)


static func wheelchair(parent: Node, pos: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	var metal := Kit.col(Color(0.7, 0.72, 0.75), 0.3, 0.8)
	var seat := Kit.col(Color(0.15, 0.25, 0.45), 0.7)
	Kit.box(n, Vector3(0.48, 0.05, 0.45), Vector3(0, 0.5, 0), seat, true)
	Kit.box(n, Vector3(0.48, 0.45, 0.04), Vector3(0, 0.78, 0.22), seat, false)
	for x in [-0.3, 0.3]:
		var w := Kit.cyl(n, 0.3, 0.03, Vector3(x, 0.3, 0.05), metal, false, -1.0, 28)
		w.rotation.z = PI / 2
		w.position = Vector3(x, 0.3, 0.05)
	return n


static func pool_table(parent: Node, pos: Vector3) -> void:
	var wood := World.wood_mat(Color(0.45, 0.25, 0.14))
	Kit.box(parent, Vector3(1.4, 0.75, 2.5), pos + Vector3(0, 0.38, 0), wood, true)
	Kit.box(parent, Vector3(1.25, 0.02, 2.35), pos + Vector3(0, 0.77, 0), Kit.col(Color(0.1, 0.45, 0.3), 0.9), false)
	var colors := [Color.WHITE, Color.YELLOW, Color.BLUE, Color.RED, Color.PURPLE, Color.ORANGE, Color.GREEN, Color.BLACK]
	for i in colors.size():
		Kit.sphere(parent, 0.028, pos + Vector3(-0.3 + (i % 4) * 0.2, 0.81, -0.4 + int(i / 4) * 0.3), Kit.col(colors[i], 0.2))


static func arcade(parent: Node, pos: Vector3, yaw: float, c: Color) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	Kit.box(n, Vector3(0.8, 1.8, 0.75), Vector3(0, 0.9, 0), Kit.col(Color(0.1, 0.1, 0.12), 0.4), true)
	Kit.box(n, Vector3(0.66, 0.5, 0.02), Vector3(0, 1.35, -0.38), Kit.emit(c, 1.5), false)
	Kit.box(n, Vector3(0.82, 0.2, 0.77), Vector3(0, 1.75, 0), Kit.emit(c.lightened(0.3), 1.2), false)
