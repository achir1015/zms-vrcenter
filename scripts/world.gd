class_name World
extends Node3D
## 戶外與建築外殼：半山腰地形、天空與山谷霧、照片樹、車道與廣場、三層樓建築（樓板、外牆、玻璃帷幕、
## 樓梯、室內隔間、天花板燈）。房間內的家具與互動由 rooms.gd 負責。



var rng := RandomNumberGenerator.new()
var low := false
var sun: DirectionalLight3D
var env: Environment
var noise := FastNoiseLite.new()
var doors: Array = []          # 自動門 [{node, axis, open_dir, closed, center}]


## step：每完成一段就呼叫（await），讓 VR 載入畫面有機會更新（Meta 要求啟動 4 秒內要有畫面）
func build(p_low: bool, step := Callable()) -> void:
	low = p_low
	Kit.low = low
	rng.seed = 7
	noise.seed = 11
	noise.frequency = 0.004
	noise.fractal_octaves = 4
	_environment()
	await _step(step, "天空")
	_terrain()
	await _step(step, "山坡地形")
	if not App.args.has("no-ridges"):
		_ridges()
		await _step(step, "遠山")
	if not App.args.has("no-trees"):
		_trees()
		await _step(step, "樹林")
	_plaza()
	await _step(step, "廣場")
	_building()
	await _step(step, "學習中心大樓")


func _step(step: Callable, what: String) -> void:
	if step.is_valid():
		await step.call(what)


# ================= 天空、光線 =================

func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/day.hdr")
	print("DIAG sky=", sm.panorama != null)
	sm.energy_multiplier = 1.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.84, 0.9)
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.15
	env.fog_height = -12.0
	env.fog_height_density = 0.018      # 山谷裡的嵐霧
	env.fog_aerial_perspective = 0.4
	if not low:
		env.ssao_enabled = true
		env.ssao_radius = 1.2
		env.ssao_intensity = 1.6
		env.glow_enabled = true
		env.glow_intensity = 0.4
		env.glow_bloom = 0.05
		env.ssil_enabled = false
		env.ssr_enabled = true
		env.ssr_max_steps = 48
	if App.args.has("no-fog"):
		env.fog_enabled = false
	if App.args.has("no-sky"):
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.5, 0.7, 0.9)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.7, 0.7, 0.7)
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	if App.args.has("no-tonemap"):
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 1.35
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = not low          # Quest／手機不畫即時陰影（效能）
	sun.directional_shadow_max_distance = 60.0 if not low else 30.0
	sun.shadow_blur = 1.5
	add_child(sun)


# ================= 地形 =================

## 地形高度：建築基地與廣場平坦，後方（-Z）山坡往上，前方（+Z）往山谷下降
func height(x: float, z: float) -> float:
	var dx := maxf(0.0, absf(x + 2.0) - 30.0)
	var dz_back := maxf(0.0, -z - 14.0)
	var dz_front := maxf(0.0, z - 26.0)
	var base := dz_back * 0.32 + dz_back * dz_back * 0.0012
	base -= dz_front * 0.38 + dz_front * dz_front * 0.0004
	base -= dx * 0.08
	var de := maxf(0.0, x - 17.0)      # 東側（觀景台外）往下陡降，視野開闊
	base -= de * 0.55 + de * de * 0.002
	var d := sqrt(dx * dx + maxf(dz_back, dz_front) ** 2)
	var amp := clampf(d / 40.0, 0.0, 1.0)
	base += noise.get_noise_2d(x, z) * 26.0 * amp
	# 車道沿線壓平
	return base - 0.03


func _terrain() -> void:
	var size := 900.0
	var n := 150 if not low else 90
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := size / n
	var pts := []
	for j in n + 1:
		var row := []
		for i in n + 1:
			# 靠近建築的格子比較密：用平方分布
			var u := float(i) / n * 2.0 - 1.0
			var v := float(j) / n * 2.0 - 1.0
			var x := signf(u) * u * u * size * 0.5
			var z := signf(v) * v * v * size * 0.5 + 60.0
			row.append(Vector3(x, height(x, z), z))
		pts.append(row)
	for j in n:
		for i in n:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var c: Vector3 = pts[j + 1][i + 1]
			var d: Vector3 = pts[j + 1][i]
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(d)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var sm := ShaderMaterial.new()
	sm.shader = load("res://scripts/terrain.gdshader")
	sm.set_shader_parameter("grass_tex", load("res://assets/tex/grass_diff.jpg"))
	sm.set_shader_parameter("cliff_tex", load("res://assets/tex/cliff_diff.jpg"))
	mi.material_override = sm
	if App.args.has("flat"):
		mi.material_override = Kit.col(Color(0.35, 0.45, 0.25))
	add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	sb.add_child(cs)
	mi.add_child(sb)
	step = step


## 遠山：三圈山脊，越遠越淡（山嵐感）
func _ridges() -> void:
	var cols := [Color(0.42, 0.52, 0.45), Color(0.52, 0.6, 0.62), Color(0.64, 0.7, 0.76)]
	for k in 3:
		var r0 := 560.0 + k * 260.0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 180
		var nz := FastNoiseLite.new()
		nz.seed = 40 + k
		nz.frequency = 0.9
		var prev_top := Vector3.ZERO
		var prev_bot := Vector3.ZERO
		for i in n + 1:
			var a := TAU * i / n
			var hgt := 70.0 + k * 55.0 + (nz.get_noise_1d(a) * 0.5 + 0.5) * (130.0 + k * 90.0)
			var dir := Vector3(cos(a), 0, sin(a))
			var top := dir * r0 + Vector3(0, hgt - 60.0, 60.0)
			var bot := dir * (r0 - 140.0) + Vector3(0, -160.0, 60.0)
			if i > 0:
				for v in [prev_bot, prev_top, top, prev_bot, top, bot]:
					st.add_vertex(v)
			prev_top = top
			prev_bot = bot
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[k]
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


# ================= 樹 =================

func _trees() -> void:
	var pos := []
	var count := 2400 if not low else 700
	var tries := 0
	while pos.size() < count and tries < count * 6:
		tries += 1
		var r := 35.0 + pow(rng.randf(), 1.6) * 330.0
		var a := rng.randf() * TAU
		var x := cos(a) * r
		var z := sin(a) * r + 10.0
		if absf(x) < 34.0 and z > -20.0 and z < 34.0:
			continue
		if _near_road(x, z, 7.0):
			continue
		if x > 22.0 and x < 140.0 and z > -25.0 and z < 120.0 and rng.randf() < 0.97:
			continue
		var h := height(x, z)
		var hx := height(x + 2.0, z) - h
		var hz := height(x, z + 2.0) - h
		if Vector2(hx, hz).length() > 1.6:
			continue
		pos.append(Vector3(x, h, z))
	# 基地周圍幾棵近景樹
	for p in [Vector3(-24, 0, 12), Vector3(-27, 0, 3), Vector3(-25, 0, -8), Vector3(-19, 0, 19), Vector3(14, 0, 20)]:
		pos.append(Vector3(p.x, height(p.x, p.z), p.z))
	var kinds := []
	for nm in ["tree_a", "tree_b"]:
		var meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/tex/%s.json" % nm))
		kinds.append([nm, float(meta.get("aspect_0", 1.0)) if typeof(meta) == TYPE_DICTIONARY else 1.0])
	var groups := {0: [], 1: []}
	for p in pos:
		groups[rng.randi() % 2].append(p)
	for k in groups:
		var nm: String = kinds[k][0]
		var aspect: float = kinds[k][1]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ang in [0.0, PI * 0.5]:
			var ax := Vector3(cos(ang), 0, sin(ang)) * aspect * 0.5
			var up := Vector3(0, 1, 0)
			st.set_uv(Vector2(0, 1)); st.add_vertex(-ax)
			st.set_uv(Vector2(1, 1)); st.add_vertex(ax)
			st.set_uv(Vector2(1, 0)); st.add_vertex(ax + up)
			st.set_uv(Vector2(0, 1)); st.add_vertex(-ax)
			st.set_uv(Vector2(1, 0)); st.add_vertex(ax + up)
			st.set_uv(Vector2(0, 0)); st.add_vertex(-ax + up)
		st.generate_normals()
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/tex/%s_0.png" % nm)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.45
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.95
		m.backlight_enabled = true
		m.backlight = Color(0.35, 0.4, 0.25)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = st.commit()
		var list: Array = groups[k]
		mm.instance_count = list.size()
		for i in list.size():
			var th := rng.randf_range(8.0, 13.0)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(th, th, th)), list[i] - Vector3(0, 0.1, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


# ================= 廣場與車道 =================

const ROAD := [Vector2(-6, 18), Vector2(-24, 21), Vector2(-40, 30), Vector2(-52, 48), Vector2(-58, 75), Vector2(-50, 110), Vector2(-30, 150)]


func _near_road(x: float, z: float, w: float) -> bool:
	for i in ROAD.size() - 1:
		var a: Vector2 = ROAD[i]
		var b: Vector2 = ROAD[i + 1]
		var p := Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b)
		if p.distance_to(Vector2(x, z)) < w:
			return true
	return false


func _plaza() -> void:
	var pav := Kit.tex("pavers", 0.35, Color(0.92, 0.9, 0.86))
	Kit.span(self, Vector3(-12, -0.05, 9.0), Vector3(12, 0.0, 26.0), pav)
	# 車道：沿路線的帶狀網格，貼地
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for i in ROAD.size() - 1:
		var a: Vector2 = ROAD[i]
		var b: Vector2 = ROAD[i + 1]
		var segs := int(a.distance_to(b) / 2.0) + 1
		for s in segs:
			pts.append(a.lerp(b, float(s) / segs))
	pts.append(ROAD[-1])
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var side := (b - a).normalized().orthogonal() * 3.2
		var q := [a - side, a + side, b + side, b - side]
		var v := []
		for p in q:
			v.append(Vector3(p.x, height(p.x, p.y) + 0.06, p.y))
		for idx in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(v[idx])
	st.generate_normals()
	var road := MeshInstance3D.new()
	road.mesh = st.commit()
	road.material_override = Kit.tex("pavers", 0.3, Color(0.75, 0.74, 0.72))
	add_child(road)
	# 入口石牌
	var stone := Kit.box(self, Vector3(4.6, 1.1, 0.7), Vector3(-6.5, 0.55, 14.0), Kit.tex("concrete", 0.6, Color(0.6, 0.6, 0.6)))
	Kit.label(stone, "VR研習學習中心", Vector3(0, 0.1, 0.36), 110, Color(0.96, 0.96, 0.94))
	Kit.label(stone, "資料助秘", Vector3(0, -0.3, 0.36), 60, Color(0.85, 0.85, 0.82))
	# 花台
	for x in [-10.5, 10.5]:
		Kit.box(self, Vector3(3.0, 0.5, 1.2), Vector3(x, 0.25, 11.0), Kit.tex("concrete", 0.6, Color(0.7, 0.7, 0.68)))
		Kit.box(self, Vector3(2.8, 0.1, 1.0), Vector3(x, 0.52, 11.0), Kit.col(Color(0.25, 0.4, 0.15)), false)


# ================= 建築 =================

func _building() -> void:
	var b := Node3D.new()
	b.name = "Building"
	add_child(b)
	var floor_m := Kit.tex("plaster", 0.12, Color(0.78, 0.75, 0.7), 0.28)
	var ceil_m := Kit.col(Color(0.96, 0.96, 0.95), 0.9)
	var plaster := Kit.tex("plaster", 0.4, Color(0.97, 0.96, 0.94))
	var wood := wood_mat()
	var frame := Kit.col(Color(0.2, 0.21, 0.22), 0.4, 0.6)

	for f in 4:
		var y := f * Lay.FH
		var opening := f in [1, 2]
		_slab(b, y, opening, floor_m if f < 3 else Kit.tex("concrete", 0.4, Color(0.7, 0.7, 0.7)))
		# 樓板外緣白色飾帶（伸出 0.5 m）
		Kit.span(b, Vector3(Lay.X0 - 0.5, y - 0.45, Lay.Z1), Vector3(Lay.X1 + 0.5, y + 0.02 if f < 3 else y + 0.6, Lay.Z1 + 0.5), plaster, false)
		Kit.span(b, Vector3(Lay.X0 - 0.5, y - 0.45, Lay.Z0 - 0.5), Vector3(Lay.X0, y + 0.02 if f < 3 else y + 0.6, Lay.Z1 + 0.5), plaster, false)
		if f < 3:
			# 天花板（下一層樓板底）＋嵌燈
			Kit.span(b, Vector3(Lay.X0, y + Lay.FH - Lay.SLAB - 0.02, Lay.Z0), Vector3(Lay.X1, y + Lay.FH - Lay.SLAB, Lay.Z1), ceil_m, false)
			_ceiling_lights(b, y + Lay.FH - Lay.SLAB - 0.03)
	# 屋頂女兒牆
	for s in [[Vector3(Lay.X0, 13.5, Lay.Z0), Vector3(Lay.X1, 14.5, Lay.Z0 + 0.25)], [Vector3(Lay.X1 - 0.25, 13.5, Lay.Z0), Vector3(Lay.X1, 14.5, Lay.Z1)]]:
		Kit.span(b, s[0], s[1], plaster)

	for f in 3:
		var y := f * Lay.FH
		var h := Lay.FH - Lay.SLAB
		# 後牆（-Z）：木作外牆＋高窗
		Kit.span(b, Vector3(Lay.X0, y, Lay.Z0 - 0.3), Vector3(Lay.X1, y + 1.0, Lay.Z0), wood)
		Kit.span(b, Vector3(Lay.X0, y + 2.6, Lay.Z0 - 0.3), Vector3(Lay.X1, y + h, Lay.Z0), wood)
		_glass_strip(b, Vector3(Lay.X0, y + 1.0, Lay.Z0 - 0.15), Vector3(Lay.X1, y + 2.6, Lay.Z0 - 0.15), "x", frame)
		# 西牆：白色牆面＋玻璃
		Kit.span(b, Vector3(Lay.X0 - 0.3, y, Lay.Z0), Vector3(Lay.X0, y + h, -2.0), plaster)
		Kit.span(b, Vector3(Lay.X0 - 0.3, y, 6.0), Vector3(Lay.X0, y + h, Lay.Z1), plaster)
		_glass_strip(b, Vector3(Lay.X0 - 0.15, y, -2.0), Vector3(Lay.X0 - 0.15, y + h, 6.0), "z", frame)
		# 正面（+Z）玻璃帷幕；一樓中央是入口
		if f == 0:
			_glass_strip(b, Vector3(Lay.X0, y, Lay.Z1), Vector3(-1.6, y + h, Lay.Z1), "x", frame)
			_glass_strip(b, Vector3(1.6, y, Lay.Z1), Vector3(Lay.X1, y + h, Lay.Z1), "x", frame)
			Kit.span(b, Vector3(-1.6, y + 2.6, Lay.Z1 - 0.05), Vector3(1.6, y + h, Lay.Z1 + 0.05), frame, false)
			_auto_door(b, Vector3(0, 0, Lay.Z1), "x")
		else:
			_glass_strip(b, Vector3(Lay.X0, y, Lay.Z1), Vector3(Lay.X1, y + h, Lay.Z1), "x", frame)
		# 東牆（+X）玻璃；一樓 z 0～4 通往觀景台
		if f == 0:
			_glass_strip(b, Vector3(Lay.X1, y, Lay.Z0), Vector3(Lay.X1, y + h, 0.4), "z", frame)
			_glass_strip(b, Vector3(Lay.X1, y, 3.6), Vector3(Lay.X1, y + h, Lay.Z1), "z", frame)
			Kit.span(b, Vector3(Lay.X1 - 0.05, y + 2.6, 0.4), Vector3(Lay.X1 + 0.05, y + h, 3.6), frame, false)
			_auto_door(b, Vector3(Lay.X1, 0, 2.0), "z")
		else:
			_glass_strip(b, Vector3(Lay.X1, y, Lay.Z0), Vector3(Lay.X1, y + h, Lay.Z1), "z", frame)
	# 屋頂、三樓窗台的木格柵裝飾
	for i in 13:
		Kit.span(b, Vector3(Lay.X0 + 1.0 + i * 2.2, 13.6, Lay.Z1 + 0.1), Vector3(Lay.X0 + 1.18 + i * 2.2, 14.4, Lay.Z1 + 0.3), wood, false)

	_stairs(b, 0)
	_stairs(b, 1)
	_balcony(b)
	_partitions(b, wood, frame)


## 樓板（f=1、2 留樓梯開口）
func _slab(parent: Node, y: float, opening: bool, mat: Material) -> void:
	var t := Lay.SLAB
	if not opening:
		Kit.span(parent, Vector3(Lay.X0, y - t, Lay.Z0), Vector3(Lay.X1, y, Lay.Z1), mat)
		return
	Kit.span(parent, Vector3(Lay.X0, y - t, Lay.Z0), Vector3(Lay.ST_X0, y, Lay.Z1), mat)
	Kit.span(parent, Vector3(Lay.ST_X1, y - t, Lay.Z0), Vector3(Lay.X1, y, Lay.Z1), mat)
	Kit.span(parent, Vector3(Lay.ST_X0, y - t, Lay.Z0), Vector3(Lay.ST_X1, y, Lay.ST_Z0), mat)
	Kit.span(parent, Vector3(Lay.ST_X0, y - t, Lay.ST_Z1), Vector3(Lay.ST_X1, y, Lay.Z1), mat)
	# 開口旁的玻璃欄杆（x=12.4 那一側）
	var rail := Kit.glass(Color(0.8, 0.9, 0.95, 0.25))
	Kit.span(parent, Vector3(Lay.ST_X0 - 0.03, y, Lay.ST_Z0), Vector3(Lay.ST_X0 + 0.03, y + 1.05, Lay.ST_Z1), rail)
	Kit.span(parent, Vector3(Lay.ST_X0 - 0.05, y + 1.05, Lay.ST_Z0), Vector3(Lay.ST_X0 + 0.05, y + 1.1, Lay.ST_Z1), Kit.col(Color(0.45, 0.3, 0.18), 0.5), false)
	if y > Lay.FH + 1.0:
		# 三樓：開口前緣也要欄杆（下面沒有樓梯接上來）
		Kit.span(parent, Vector3(Lay.ST_X0, y, Lay.ST_Z1 - 0.03), Vector3(Lay.ST_X1, y + 1.05, Lay.ST_Z1 + 0.03), rail)


## 玻璃帷幕：玻璃＋直向窗框（每 2.5 m）＋上下框
func _glass_strip(parent: Node, a: Vector3, b: Vector3, axis: String, frame: Material) -> void:
	var g := Kit.glass()
	if axis == "x":
		Kit.span(parent, Vector3(a.x, a.y, a.z - 0.03), Vector3(b.x, b.y, a.z + 0.03), g)
		var n := int(ceil((b.x - a.x) / 2.5))
		for i in n + 1:
			var x := a.x + (b.x - a.x) * i / n
			Kit.span(parent, Vector3(x - 0.05, a.y, a.z - 0.08), Vector3(x + 0.05, b.y, a.z + 0.08), frame, false)
		Kit.span(parent, Vector3(a.x, a.y, a.z - 0.08), Vector3(b.x, a.y + 0.08, a.z + 0.08), frame, false)
		Kit.span(parent, Vector3(a.x, b.y - 0.08, a.z - 0.08), Vector3(b.x, b.y, a.z + 0.08), frame, false)
	else:
		Kit.span(parent, Vector3(a.x - 0.03, a.y, a.z), Vector3(a.x + 0.03, b.y, b.z), g)
		var n := int(ceil((b.z - a.z) / 2.5))
		for i in n + 1:
			var z := a.z + (b.z - a.z) * i / n
			Kit.span(parent, Vector3(a.x - 0.08, a.y, z - 0.05), Vector3(a.x + 0.08, b.y, z + 0.05), frame, false)
		Kit.span(parent, Vector3(a.x - 0.08, a.y, a.z), Vector3(a.x + 0.08, a.y + 0.08, b.z), frame, false)
		Kit.span(parent, Vector3(a.x - 0.08, b.y - 0.08, a.z), Vector3(a.x + 0.08, b.y, b.z), frame, false)


## 感應自動門（兩片玻璃滑開）；寬 3 m，axis＝牆的方向
func _auto_door(parent: Node, center: Vector3, axis: String) -> void:
	for s in [-1.0, 1.0]:
		var leaf := Node3D.new()
		parent.add_child(leaf)
		var off := Vector3(s * 0.78, 1.3, 0) if axis == "x" else Vector3(0, 1.3, s * 0.78)
		leaf.position = center + off
		var sz := Vector3(1.55, 2.6, 0.05) if axis == "x" else Vector3(0.05, 2.6, 1.55)
		Kit.box(leaf, sz, Vector3.ZERO, Kit.glass(Color(0.7, 0.85, 0.9, 0.3)), false)
		var fr := Vector3(1.55, 0.06, 0.08) if axis == "x" else Vector3(0.08, 0.06, 1.55)
		Kit.box(leaf, fr, Vector3(0, -1.27, 0), Kit.col(Color(0.2, 0.2, 0.2)), false)
		Kit.box(leaf, fr, Vector3(0, 1.27, 0), Kit.col(Color(0.2, 0.2, 0.2)), false)
		doors.append({"node": leaf, "closed": leaf.position, "dir": (Vector3(s, 0, 0) if axis == "x" else Vector3(0, 0, s)), "center": center, "t": 0.0})


func update_doors(dt: float, player_pos: Vector3) -> void:
	for d in doors:
		var near := Vector2(player_pos.x - d.center.x, player_pos.z - d.center.z).length() < 3.2 and player_pos.y < 2.0
		d.t = clampf(d.t + (dt * 1.6 if near else -dt * 1.2), 0.0, 1.0)
		var e: float = d.t * d.t * (3.0 - 2.0 * d.t)
		(d.node as Node3D).position = d.closed + d.dir * e * 1.5


## 樓梯：第 f 層到 f+1 層，懸浮踏板＋側板，碰撞用斜坡
func _stairs(parent: Node, f: int) -> void:
	var y0 := f * Lay.FH
	var run := Lay.ST_Z1 - Lay.ST_Z0
	var n := 26
	var rise := Lay.FH / n
	var tread := run / n
	var wood := wood_mat()
	var w := Lay.ST_X1 - Lay.ST_X0
	var cx := (Lay.ST_X0 + Lay.ST_X1) * 0.5
	for i in n:
		var top := y0 + rise * (i + 1)
		var z1 := Lay.ST_Z1 - tread * i
		Kit.box(parent, Vector3(w - 0.2, 0.06, tread + 0.02), Vector3(cx, top - 0.03, z1 - tread * 0.5), wood, false)
	# 側板（鋼）與扶手
	var ang := atan2(Lay.FH, run)
	var length := sqrt(run * run + Lay.FH * Lay.FH)
	for x in [Lay.ST_X0 + 0.05, Lay.ST_X1 - 0.05]:
		var s := Kit.box(parent, Vector3(0.08, 0.35, length), Vector3(x, y0 + Lay.FH * 0.5 - 0.1, (Lay.ST_Z0 + Lay.ST_Z1) * 0.5), Kit.col(Color(0.22, 0.22, 0.24), 0.4, 0.6), false)
		s.rotation.x = ang
		var r := Kit.box(parent, Vector3(0.06, 0.06, length), Vector3(x, y0 + Lay.FH * 0.5 + 0.95, (Lay.ST_Z0 + Lay.ST_Z1) * 0.5), Kit.col(Color(0.45, 0.3, 0.18), 0.5), false)
		r.rotation.x = ang
		var gl := Kit.box(parent, Vector3(0.02, 0.85, length), Vector3(x, y0 + Lay.FH * 0.5 + 0.5, (Lay.ST_Z0 + Lay.ST_Z1) * 0.5), Kit.glass(Color(0.8, 0.9, 0.95, 0.2)), false)
		gl.rotation.x = ang
	# 碰撞斜坡（看不見）
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(w, 0.2, length)
	cs.shape = sh
	sb.add_child(cs)
	sb.position = Vector3(cx, y0 + Lay.FH * 0.5 - 0.1 / cos(ang), (Lay.ST_Z0 + Lay.ST_Z1) * 0.5)
	sb.rotation.x = ang
	parent.add_child(sb)
	# 兩側擋牆（看不見，避免從樓梯側面掉下去）
	for x in [Lay.ST_X0, Lay.ST_X1]:
		var wb := StaticBody3D.new()
		var wc := CollisionShape3D.new()
		var ws := BoxShape3D.new()
		ws.size = Vector3(0.1, 1.2, length)
		wc.shape = ws
		wb.add_child(wc)
		wb.position = Vector3(x, y0 + Lay.FH * 0.5 + 0.6, (Lay.ST_Z0 + Lay.ST_Z1) * 0.5)
		wb.rotation.x = ang
		parent.add_child(wb)
	Kit.sign(parent, "往 %s 樓 ↑" % ["二", "三"][f], Vector3(cx, y0 + 2.6, Lay.ST_Z1 + 0.3), 0.0, 2.0)


## 觀景台：東側懸挑木平台＋玻璃欄杆＋座椅
func _balcony(parent: Node) -> void:
	var deck := wood_mat(Color(0.62, 0.45, 0.3))
	Kit.span(parent, Vector3(Lay.X1, -0.3, -4.0), Vector3(Lay.X1 + 8.0, 0.0, 9.0), deck)
	var g := Kit.glass(Color(0.85, 0.93, 0.97, 0.08))
	var rail := Kit.col(Color(0.45, 0.3, 0.18), 0.5)
	Kit.span(parent, Vector3(Lay.X1 + 7.95, 0, -4.0), Vector3(Lay.X1 + 8.0, 1.1, 9.0), g)
	Kit.span(parent, Vector3(Lay.X1, 0, 8.95), Vector3(Lay.X1 + 8.0, 1.1, 9.0), g)
	Kit.span(parent, Vector3(Lay.X1, 0, -4.0), Vector3(Lay.X1 + 8.0, 1.1, -3.95), g)
	Kit.span(parent, Vector3(Lay.X1 + 7.92, 1.1, -4.0), Vector3(Lay.X1 + 8.04, 1.16, 9.0), rail, false)
	Kit.span(parent, Vector3(Lay.X1, 1.1, 8.92), Vector3(Lay.X1 + 8.0, 1.16, 9.04), rail, false)
	# 支柱
	for z in [-3.5, 2.5, 8.5]:
		Kit.span(parent, Vector3(Lay.X1 + 7.6, -9.0, z - 0.15), Vector3(Lay.X1 + 7.9, -0.3, z + 0.15), Kit.tex("concrete", 0.5, Color(0.7, 0.7, 0.7)), false)
	# 長椅與盆栽
	for z in [-1.5, 6.0]:
		Kit.box(parent, Vector3(0.6, 0.08, 2.0), Vector3(Lay.X1 + 6.6, 0.45, z), deck, true)
		Kit.box(parent, Vector3(0.5, 0.42, 0.1), Vector3(Lay.X1 + 6.6, 0.21, z - 0.9), Kit.col(Color(0.2, 0.2, 0.2)), false)
		Kit.box(parent, Vector3(0.5, 0.42, 0.1), Vector3(Lay.X1 + 6.6, 0.21, z + 0.9), Kit.col(Color(0.2, 0.2, 0.2)), false)
	plant(parent, Vector3(Lay.X1 + 1.0, 0, 7.8))
	plant(parent, Vector3(Lay.X1 + 1.0, 0, -3.0))
	Kit.sign(parent, "觀景台", Vector3(Lay.X1 - 0.2, 2.75, 2.0), -PI / 2, 1.6)


## 室內隔間：玻璃＋木框；名牌掛在門上方
func _partitions(parent: Node, wood: Material, frame: Material) -> void:
	var y1 := 0.0
	var y2 := Lay.FH
	var h := Lay.FH - Lay.SLAB
	# 一樓 會議室：x=-5（z -9～-1，門在 z -2.6～-1.2）、z=-1（x -15～-5）
	_glass_wall(parent, Vector3(-5, y1, Lay.Z0), Vector3(-5, y1 + h, -2.6), "z", frame)
	_glass_wall(parent, Vector3(-15, y1, -1), Vector3(-5, y1 + h, -1), "x", frame)
	Kit.span(parent, Vector3(-5.05, y1 + 2.5, -2.6), Vector3(-4.95, y1 + h, -1.0), wood, false)
	Kit.sign(parent, "會議室", Vector3(-4.9, 2.9, -1.8), PI / 2, 1.6)
	# 二樓 護理實作3D教室：z=-1（x -15～-3，門 x -5～-3.6）；x=-3 實牆（與影音教室共用）
	_glass_wall(parent, Vector3(-15, y2, -1), Vector3(-5, y2 + h, -1), "x", frame)
	Kit.span(parent, Vector3(-5, y2 + 2.5, -1.05), Vector3(-3, y2 + h, -0.95), wood, false)
	Kit.span(parent, Vector3(-3.1, y2, Lay.Z0), Vector3(-2.9, y2 + h, -1), wood)
	Kit.sign(parent, "護理實作3D教室", Vector3(-4.3, y2 + 2.9, -0.9), 0.0, 2.6)
	# 二樓 護理影音學習教室：z=-1（x -3～8，門 x 5.6～7.0）；x=8 實牆
	_glass_wall(parent, Vector3(-3, y2, -1), Vector3(5.6, y2 + h, -1), "x", frame)
	Kit.span(parent, Vector3(5.6, y2 + 2.5, -1.05), Vector3(8, y2 + h, -0.95), wood, false)
	Kit.span(parent, Vector3(7.0, y2, -1.05), Vector3(8, y2 + 2.5, -0.95), wood)
	Kit.span(parent, Vector3(7.9, y2, Lay.Z0), Vector3(8.1, y2 + h, -1), wood)
	Kit.sign(parent, "護理影音學習教室", Vector3(6.3, y2 + 2.9, -0.9), 0.0, 3.0)
	# 二樓 電影播放室：z=1 實牆、x=-5 實牆（門 z 1.4～2.8）、z=8.4 實牆（遮光）
	var dark := Kit.col(Color(0.16, 0.16, 0.18), 0.9)
	Kit.span(parent, Vector3(-15, y2, 0.9), Vector3(-5, y2 + h, 1.1), wood)
	Kit.span(parent, Vector3(-5.1, y2, 2.8), Vector3(-4.9, y2 + h, 8.4), wood)
	Kit.span(parent, Vector3(-5.1, y2 + 2.5, 1.1), Vector3(-4.9, y2 + h, 2.8), wood, false)
	Kit.span(parent, Vector3(-15, y2, 8.3), Vector3(-5, y2 + h, 8.5), dark)
	Kit.sign(parent, "電影播放室", Vector3(-4.8, y2 + 2.9, 1.95), PI / 2, 2.0)


func _glass_wall(parent: Node, a: Vector3, b: Vector3, axis: String, frame: Material) -> void:
	_glass_strip(parent, a, b, axis, frame)


func _ceiling_lights(parent: Node, y: float) -> void:
	var m := Kit.emit(Color(1.0, 0.97, 0.9), 2.5)
	for x in [-10.0, 0.0, 10.0]:
		for z in [-5.0, 4.0]:
			Kit.box(parent, Vector3(2.4, 0.03, 0.5), Vector3(x, y, z), m, false)
			if not low:
				Kit.light(parent, Vector3(x, y - 0.4, z), 0.9, 9.0)
	if low:
		Kit.light(parent, Vector3(0, y - 0.5, 0), 1.2, 18.0)


# ================= 共用：木紋、植栽 =================

static var _wood := {}


## 程式產生的木紋材質
static func wood_mat(tint := Color(0.66, 0.47, 0.3)) -> StandardMaterial3D:
	var k := tint.to_html()
	if _wood.has(k):
		return _wood[k]
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var nz := FastNoiseLite.new()
	nz.seed = 3
	nz.frequency = 0.02
	for y in 256:
		for x in 256:
			var n := nz.get_noise_2d(x * 0.15, y * 2.0)
			var g := 0.5 + 0.5 * sin(y * 0.22 + n * 9.0)
			var c := tint.darkened(0.28 * g + 0.06 * nz.get_noise_2d(x * 2.0, y * 0.3))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.55
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_wood[k] = m
	return m


## 盆栽（花盆＋綠葉球）
static func plant(parent: Node, pos: Vector3, h := 1.4) -> void:
	Kit.cyl(parent, 0.28, 0.5, pos, Kit.col(Color(0.85, 0.83, 0.78), 0.7), true, 0.22)
	var leaf := Kit.col(Color(0.22, 0.42, 0.18), 0.85)
	var r := RandomNumberGenerator.new()
	r.seed = int(pos.x * 31 + pos.z * 17)
	for i in 6:
		var p := pos + Vector3(r.randf_range(-0.2, 0.2), 0.5 + r.randf_range(0.2, h - 0.4), r.randf_range(-0.2, 0.2))
		Kit.sphere(parent, r.randf_range(0.22, 0.34), p, leaf)
