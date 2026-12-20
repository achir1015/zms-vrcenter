extends Node3D
## 主場景：偵測 VR 頭戴裝置（OpenXR），建立世界、房間、使用者、電腦版介面、語音導覽。
## 測試參數（-- 之後）：--test --spot=<地點> --shot=<png> --wait=<秒> --tour --press=<面板:按鈕文字> --sim-face

const TOUR := [
	{"id": "t01", "spot": "outside", "look": Vector3(0, 6, 0)},
	{"id": "t02", "spot": "entrance", "look": "intro_screen"},
	{"id": "t03", "spot": "intro", "look": "intro_screen"},
	{"id": "t04", "spot": "meeting", "look": "meeting_screen", "do": "meeting"},
	{"id": "t05", "spot": "lounge", "look": "lounge"},
	{"id": "t06", "spot": "music", "look": "music"},
	{"id": "t07", "spot": "balcony", "look": Vector3(60, -10, 40)},
	{"id": "t08", "spot": "portal", "look": "portal"},
	{"id": "t09", "spot": "practice", "look": "practice_steps", "do": "practice"},
	{"id": "t10", "spot": "media", "look": "media_screen"},
	{"id": "t11", "spot": "cinema", "look": "cinema_screen"},
	{"id": "t12", "spot": "quiz", "look": "quiz"},
	{"id": "t13", "spot": "hoops", "look": "hoops"},
	{"id": "t14", "spot": "reaction", "look": "reaction"},
	{"id": "t15", "spot": "lab", "look": "lab_blink"},
	{"id": "t16", "spot": "games", "look": "lift_2"},
]

var world: World
var rooms: Node3D
var player: CharacterBody3D
var skill_units: Array = []
var quiz_bank: Dictionary = {}
var hud: CanvasLayer
var menu_panel: Panel3D
var _menu_drawer: Control
var _sub: PanelContainer
var _sub_lbl: Label
var _where: Label
var _who: Label
var _sub3d: Label3D
var _hl: Node3D
var touring := false
var _tour_skip := false
var _low := false
var share: Node


func _ready() -> void:
	App.main = self
	if OS.get_name() == "Android":
		OS.request_permissions()      # Quest Pro：眼動追蹤、臉部追蹤權限（第一次會詢問）
	_load_data()
	var xri := XRServer.find_interface("OpenXR")
	App.xr = xri != null and xri.is_initialized() and not App.args.has("no-xr")
	if App.xr:
		get_viewport().use_xr = true
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.physics_ticks_per_second = int(App.arg("phys", "72"))
		if App.args.has("no-fov"):
			xri.set("foveation_level", 0)
			xri.set("foveation_dynamic", false)
		# Quest（相容渲染器）MSAA＋注視點渲染一起開，顯示晶片會逾時當機（kgsl gpu timeout）→ 手機型頭盔關 MSAA；--msaa 可強制開（測試用）
		if App.args.has("no-msaa") or (App.is_mobile() and not App.args.has("msaa")):
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		if App.args.has("rtm"):
			xri.set("render_target_size_multiplier", float(App.arg("rtm")))
		if App.args.has("hz"):
			xri.set("display_refresh_rate", float(App.arg("hz")))
		print("DIAG xr rtm=", xri.get("render_target_size_multiplier"), " fov=", xri.get("foveation_level"), " size=", xri.get_render_target_size())
		if App.args.has("scale"):
			get_viewport().scaling_3d_scale = float(App.arg("scale"))
	if App.args.has("simple"):              # 除錯：最簡場景（一個方塊＋地板）
		_simple_scene()
		return
	print("DIAG start xr=", App.xr, " os=", OS.get_name())
	_low = App.is_mobile() or App.settings.quality == "low" or App.args.has("low")
	# 先建使用者（頭盔鏡頭）＋載入畫面，再分段建場景：Meta VRC.Quest.Performance.3 要求啟動 4 秒內要有跟著頭動的畫面或載入提示
	player = preload("res://scripts/player.gd").new()
	player.name = "Player"
	add_child(player)
	player.setup(App.xr)
	player.set_physics_process(false)       # 地板還沒建好，先不要套重力
	_build_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	world = World.new()
	add_child(world)
	await world.build(_low, _load_step)
	rooms = preload("res://scripts/rooms.gd").new()
	rooms.name = "Rooms"
	add_child(rooms)
	player.menu_requested.connect(func(): toggle_menu())
	await rooms.build(self, _load_step)
	if not App.args.has("no-merge"):
		var skip: Array = rooms.props.values() + [rooms.turntable]
		for d in world.doors:
			skip.append(d.node)
		var t0 := Time.get_ticks_msec()
		var n := Kit.merge_static(world, skip) + Kit.merge_static(rooms, skip)
		print("DIAG merged ", n, " meshes in ", Time.get_ticks_msec() - t0, " ms")
		if App.args.has("diag"):
			get_tree().create_timer(2.0).timeout.connect(_census)
	App.user_changed.connect(rooms.apply_perms)
	var bgm := preload("res://scripts/bgm.gd").new()
	bgm.name = "Bgm"
	bgm.main = self
	add_child(bgm)
	share = preload("res://scripts/share.gd").new()
	share.name = "Share"
	add_child(share)
	rooms.apply_perms()
	_build_highlight()
	if App.xr:
		_build_xr_subtitles()
	else:
		_build_hud()
		if App.args.has("no-hud"):          # 拍商店截圖：不顯示電腦版上方資訊列
			hud.visible = false
	Snd.line_started.connect(_on_line)
	Snd.line_finished.connect(func(_id): _show_sub(""))
	var start_spot := App.arg("spot", "outside" if not App.settings.tutorial_done else "entrance")
	player.go_spot.call_deferred(start_spot)
	_finish_loading.call_deferred()
	if not App.test_mode:
		Updater.check.call_deferred()
		if not App.settings.tutorial_done:
			_first_run.call_deferred()
	_run_test.call_deferred()


# ================= 啟動載入畫面 =================

var _loading: Label3D
var _load_n := 0
const LOAD_TOTAL := 17      # world 6 段＋rooms 11 區


func _build_loading() -> void:
	var env := WorldEnvironment.new()      # 世界還沒建好前的單色背景（world 建好後會被它的 WorldEnvironment 取代）
	env.name = "LoadingEnv"
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.93, 0.95, 0.96)
	add_child(env)
	_loading = Label3D.new()
	_loading.font = load("res://assets/fonts/ui_font.tres")
	_loading.font_size = 64
	_loading.pixel_size = 0.0016
	_loading.modulate = Color(0.1, 0.25, 0.35)
	_loading.outline_size = 0
	_loading.no_depth_test = true
	_loading.position = Vector3(0, 0, -1.6)
	player.head.add_child(_loading)
	_set_loading("準備中")


func _set_loading(what: String) -> void:
	var pct := int(100.0 * _load_n / LOAD_TOTAL)
	var bar := "■".repeat(_load_n * 12 / LOAD_TOTAL) + "□".repeat(12 - _load_n * 12 / LOAD_TOTAL)
	_loading.text = "資料助秘VR研習學習中心\n\n載入中… %d%%\n%s\n%s" % [pct, bar, what]


func _load_step(what: String) -> void:
	_load_n += 1
	_set_loading(what)
	print("DIAG load ", what, " @", Time.get_ticks_msec())
	await get_tree().process_frame


func _finish_loading() -> void:
	var env := get_node_or_null("LoadingEnv")
	if env:
		env.queue_free()
	if _loading:
		_loading.queue_free()
		_loading = null
	player.set_physics_process(true)
	print("DIAG loaded in ", Time.get_ticks_msec(), " ms")


func _load_data() -> void:
	var f := FileAccess.open("res://assets/data/skill_units.json", FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_ARRAY:
			skill_units = d
	f = FileAccess.open("res://assets/data/quiz.json", FileAccess.READ)
	if f:
		var d = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			quiz_bank = d


# ================= 地點 =================

func go_spot(id: String) -> void:
	player.go_spot(id)


func _census() -> void:
	var c := {}
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is GeometryInstance3D and (n as Node3D).is_visible_in_tree():
			var why := n.get_class()
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				why += ":" + (mi.mesh.get_class() if mi.mesh else "null") + (":nomat" if mi.material_override == null else "")
				var p := n.get_parent()
				why += "<" + (p.get_parent().name if p is MeshInstance3D else p.name).substr(0, 14)
			c[why] = c.get(why, 0) + 1
	var keys := c.keys()
	keys.sort_custom(func(a, b): return c[a] > c[b])
	for k in keys.slice(0, 25):
		print("CENSUS ", c[k], " ", k)


func _simple_scene() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.4, 0.6, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.6)
	we.environment = e
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	add_child(sun)
	var origin := XROrigin3D.new()
	add_child(origin)
	var c := XRCamera3D.new()
	origin.add_child(c)
	for i in 5:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.position = Vector3(-2 + i, 1.2, -2.0)
		m.material_override = Kit.col(Color.from_hsv(i / 5.0, 0.8, 0.9))
		add_child(m)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	fl.mesh = pm
	fl.material_override = Kit.col(Color(0.3, 0.5, 0.3))
	add_child(fl)
	print("DIAG simple scene")


func current_spot() -> String:
	var p: Vector3 = player.global_position
	var f := Lay.floor_of(p.y)
	var best := ""
	var bd := 1e9
	for id in Lay.SPOTS:
		var s: Dictionary = Lay.SPOTS[id]
		if int(s.floor) != f:
			continue
		var d := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
		if d < bd:
			bd = d
			best = id
	return best


func play_unit_video(u: Dictionary) -> void:
	go_spot("media")
	var p: Panel3D = rooms.panels.get("media")
	if p:
		(p.ui as MediaPage).play_unit(u)


# ================= 電腦版介面 =================

func _build_hud() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Ui.theme()
	hud.add_child(root)
	# 左上：名稱與位置
	var tl := PanelContainer.new()
	tl.add_theme_stylebox_override("panel", Ui.card(Color(1, 1, 1, 0.88), 12, 12))
	tl.position = Vector2(12, 12)
	root.add_child(tl)
	var tv := Ui.vbox(tl, 2)
	Ui.label(tv, App.APP_NAME, 22, Ui.TEAL)
	_where = Ui.label(tv, "", 20, Ui.INK)
	_who = Ui.label(tv, "", 16, Ui.MUTED)
	# 右上：按鈕
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 8)
	root.add_child(tr)
	for f in 3:
		Ui.button(tr, "%dF" % (f + 1), go_spot.bind(Lay.FLOOR_SPOT[f]), 20)
	Ui.button(tr, "🔊 語音導覽", start_tour, 20, Ui.WARM)
	Ui.button(tr, "☰ 主選單", func(): toggle_menu(), 20)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	# 下方說明
	var help := Ui.label(root, "W A S D 走動｜按住右鍵拖曳 轉頭｜左鍵 點面板，點地板就瞬移｜滾輪 捲動面板", 16, Color(1, 1, 1))
	help.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	help.add_theme_constant_override("outline_size", 5)
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(14, -30)
	# 字幕
	_sub = PanelContainer.new()
	_sub.add_theme_stylebox_override("panel", Ui.card(Color(0.05, 0.08, 0.1, 0.82), 14, 18))
	_sub.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sub.custom_minimum_size = Vector2(900, 0)
	_sub.position = Vector2(-450, -170)
	_sub.visible = false
	root.add_child(_sub)
	var sv := Ui.vbox(_sub, 8)
	_sub_lbl = Ui.label(sv, "", 24, Color.WHITE, true)
	Ui.button(sv, "跳過導覽", stop_tour, 18, Color(0.4, 0.42, 0.45)).size_flags_horizontal = Control.SIZE_SHRINK_END
	# 主選單抽屜
	_menu_drawer = PanelContainer.new()
	_menu_drawer.add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 0))
	_menu_drawer.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_menu_drawer.custom_minimum_size = Vector2(560, 0)
	_menu_drawer.position.x = -560
	_menu_drawer.visible = false
	root.add_child(_menu_drawer)
	_menu_drawer.add_child(MenuPage.new())


func toggle_menu(force = null) -> void:
	if App.xr:
		if menu_panel == null:
			menu_panel = Panel3D.make(self, MenuPage.new(), Vector2i(1000, 1200), 1.0, Vector3.ZERO, 0.0, "menu")
			menu_panel.visible = false
		var show: bool = (not menu_panel.visible) if force == null else bool(force)
		menu_panel.visible = show
		menu_panel.area.collision_layer = 2 if show else 0
		if show:
			var hp: Vector3 = player.head_pos()
			var fw: Vector3 = player.look_dir()
			fw.y = 0
			fw = fw.normalized()
			menu_panel.global_position = hp + fw * 1.1 - Vector3(0, 0.2, 0)
			menu_panel.look_at(hp + fw * 3.0, Vector3.UP)
			menu_panel.rotate_y(PI)
		return
	_menu_drawer.visible = (not _menu_drawer.visible) if force == null else bool(force)


var _diag_t := 0.0


func _process(dt: float) -> void:
	if player == null or _loading != null:
		return
	_diag_t += dt
	if _diag_t > 5.0 and (App.xr or App.args.has("diag")):
		_diag_t = 0.0
		var cam := get_viewport().get_camera_3d()
		print("DIAG fps=", Engine.get_frames_per_second(), " player=", player.global_position.snapped(Vector3.ONE * 0.1),
			" cam=", cam.global_position.snapped(Vector3.ONE * 0.1) if cam else "none", " spot=", current_spot(), " net=", Net.status,
			" draw=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			" proc=%.1fms phys=%.1fms nodes=%d objs=%d gpu=%.1fms cpu_r=%.1fms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
			RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),
			RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())])
	world.update_doors(dt, player.global_position)
	if _where:
		var s := current_spot()
		_where.text = "%s　%s%s" % [Lay.FLOORS[Lay.floor_of(player.global_position.y)].substr(0, 2), Lay.SPOTS.get(s, {}).get("name", ""), share.status_text() if share else ""]
		_who.text = "使用者：%s（%s）・%s%s" % [App.user_name(), App.role_name(), "已連線伺服器" if Net.is_online() else "單機",
			"　有新版本！" if Updater.has_update else ""]
	if _sub3d and _sub3d.visible:
		var hp: Vector3 = player.head_pos()
		var fw: Vector3 = player.look_dir()
		_sub3d.global_position = hp + fw * 1.2 - Vector3(0, 0.38, 0)
		_sub3d.look_at(hp, Vector3.UP)
		_sub3d.rotate_y(PI)
	if _hl and _hl.visible:
		_hl.scale = Vector3.ONE * (1.0 + 0.012 * sin(Time.get_ticks_msec() / 160.0))


# ================= 字幕與導覽 =================

func _build_xr_subtitles() -> void:
	_sub3d = Label3D.new()
	_sub3d.font = load("res://assets/fonts/ui_font.tres")
	_sub3d.font_size = 40
	_sub3d.pixel_size = 0.0018
	_sub3d.width = 900
	_sub3d.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_sub3d.outline_size = 12
	_sub3d.outline_modulate = Color(0, 0, 0, 0.85)
	_sub3d.no_depth_test = true
	_sub3d.visible = false
	add_child(_sub3d)


func _on_line(_id: String, text: String) -> void:
	_show_sub(text)


func _show_sub(text: String) -> void:
	var on := text != "" and bool(App.settings.subtitles)
	if _sub:
		_sub.visible = on
		_sub_lbl.text = text
	if _sub3d:
		_sub3d.visible = on
		_sub3d.text = text


## 導覽時，把要看的面板框起來（脈動的金色外框）
func _build_highlight() -> void:
	_hl = Node3D.new()
	_hl.visible = false
	add_child(_hl)


func _highlight(target) -> void:
	for c in _hl.get_children():
		c.queue_free()
	_hl.visible = false
	if target is String and rooms.panels.has(target):
		var p: Panel3D = rooms.panels[target]
		var m := Kit.emit(Color(1.0, 0.78, 0.2), 3.5)
		var w := p.meters.x + 0.16
		var h := p.meters.y + 0.16
		var holder := Node3D.new()
		_hl.add_child(holder)
		_hl.global_transform = p.global_transform
		for e in [[Vector3(0, h / 2, 0.02), Vector3(w, 0.04, 0.02)], [Vector3(0, -h / 2, 0.02), Vector3(w, 0.04, 0.02)], [Vector3(-w / 2, 0, 0.02), Vector3(0.04, h, 0.02)], [Vector3(w / 2, 0, 0.02), Vector3(0.04, h, 0.02)]]:
			Kit.box(holder, e[1], e[0], m, false)
		_hl.visible = true
		player.look_at_point(p.global_position)
	elif target is Vector3:
		player.look_at_point(target)


func _first_run() -> void:
	await get_tree().create_timer(1.5).timeout
	start_tour()


func start_tour() -> void:
	if touring:
		return
	touring = true
	_tour_skip = false
	player.frozen = not App.xr
	var fast := App.args.has("tour-fast")
	for st in TOUR:
		if _tour_skip:
			break
		player.go_spot(st.spot)
		await get_tree().process_frame
		_highlight(st.look)
		match str(st.get("do", "")):
			"meeting":
				var mp: Panel3D = rooms.panels.get("meeting")
				if mp:
					mp.press_text("下一頁")
			"practice":
				var pp: Panel3D = rooms.panels.get("practice")
				if pp:
					(pp.ui as PracticePage).demo_pick(1)
		Snd.say(st.id)
		if fast:
			await get_tree().create_timer(0.6).timeout
			if App.args.has("shot-tour"):
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(App.arg("shot-tour") + "_%s.png" % st.id)
			Snd.stop_voice()
		else:
			await Snd.line_finished
			await get_tree().create_timer(0.6).timeout
	_highlight(null)
	_show_sub("")
	touring = false
	player.frozen = false
	App.settings.tutorial_done = true
	App.save()
	print("TOUR_DONE spoken=", Snd.spoken_log.size())


func stop_tour() -> void:
	_tour_skip = true
	Snd.stop_voice()


# ================= 測試 =================

func _run_test() -> void:
	if not App.test_mode:
		return
	await get_tree().create_timer(float(App.arg("wait", "2.5"))).timeout
	if App.args.has("press"):
		for item in App.arg("press").split(";"):
			var kv := item.split(":", true, 1)
			if kv[0] == "app":                       # app:record（產生一筆測試成績）、app:connect=位址
				if kv[1] == "record":
					App.record("quiz", "自動測試紀錄", 8, 10)
				elif kv[1].begins_with("connect="):
					Net.connect_to(kv[1].substr(8))
				print("APP ", kv[1], " net=", Net.status, " pending=", Net.pending_count())
				await get_tree().create_timer(1.5).timeout
				continue
			var p: Panel3D = rooms.panels.get(kv[0])
			print("PRESS ", item, " -> ", p.press_text(kv[1]) if p else "no panel")
			await get_tree().create_timer(0.8).timeout
	if App.args.has("look"):
		_highlight(App.arg("look"))
		_hl.visible = false
	if App.args.has("shots"):
		for sp in App.arg("shots").split(","):
			player.go_spot(sp)
			if App.args.has("look-panel"):
				var lp := {"intro": "intro_screen", "meeting": "meeting_screen", "practice": "practice_steps", "media": "media_screen", "cinema": "cinema_screen", "lab": "lab_blink"}
				if lp.has(sp):
					_highlight(lp[sp])
					_hl.visible = false
			await get_tree().create_timer(1.2).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(App.arg("dir", ".") + "/s_%s.png" % sp)
			print("SHOT ", sp)
	if App.args.has("tour"):
		await start_tour()
	await get_tree().create_timer(float(App.arg("after", "1.0"))).timeout
	if App.args.has("shot"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(App.arg("shot"))
		print("SHOT ", App.arg("shot"))
	print("TEST_OK xr=", App.xr, " units=", skill_units.size(), " quiz=", quiz_bank.get("questions", []).size(), " panels=", rooms.panels.size(), " records=", App.records.size(), " net=", Net.status, " user=", App.settings.user, " pending=", Net.pending_count())
	if not App.args.has("stay"):
		get_tree().quit()
