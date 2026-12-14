class_name ReactionGame
extends Node3D
## 眼動反應遊戲：牆上 12 個圓靶輪流亮起，用眼睛看著它（Quest Pro 眼動追蹤）或用手把／滑鼠點它。
## 練眼控能力，紀錄命中數與平均反應時間（毫秒）。

const ROUND := 40.0
const GAZE_HOLD := 0.25

var page: ReactionPage
var targets: Array = []       # [{mesh, area}]
var lit := -1
var lit_at := 0.0
var gaze_on := -1
var gaze_t := 0.0
var running := false
var t_left := 0.0
var hits := 0
var miss := 0
var times: Array = []
var _off: Material
var _on: Material
var _hit: Material


func build(wall: Vector3) -> void:
	page = ReactionPage.new()
	page.game = self
	_off = Kit.col(Color(0.82, 0.85, 0.88), 0.5)
	_on = Kit.emit(Color(1.0, 0.55, 0.1), 2.5)
	_hit = Kit.emit(Color(0.2, 0.85, 0.4), 2.5)
	Kit.box(self, Vector3(6.0, 3.0, 0.1), Vector3(wall.x, wall.y + 2.0, wall.z + 0.06), Kit.col(Color(0.2, 0.24, 0.28), 0.7), false)
	Kit.label(self, "眼動反應遊戲", Vector3(wall.x, wall.y + 3.65, wall.z + 0.13), 80, Color(0.1, 0.3, 0.4))
	for r in 3:
		for c in 4:
			var p := Vector3(wall.x - 2.1 + c * 1.4, wall.y + 1.05 + r * 0.95, wall.z + 0.15)
			var m := Kit.cyl(self, 0.32, 0.06, p, _off, false, -1.0, 32)
			m.rotation.x = PI / 2
			m.position = p
			var idx := targets.size()
			var area := Area3D.new()
			area.collision_layer = 4
			area.collision_mask = 0
			var cs := CollisionShape3D.new()
			var sh := SphereShape3D.new()
			sh.radius = 0.42
			cs.shape = sh
			area.add_child(cs)
			area.position = p
			area.set_meta("on_click", _hit_target.bind(idx))
			area.set_meta("on_gaze", func(on): _gaze(idx, on))
			add_child(area)
			targets.append({"mesh": m, "area": area})


func start() -> void:
	running = true
	t_left = ROUND
	hits = 0
	miss = 0
	times = []
	_next()


func _next() -> void:
	if lit >= 0:
		(targets[lit].mesh as MeshInstance3D).material_override = _off
	var n := randi() % targets.size()
	if n == lit:
		n = (n + 5) % targets.size()
	lit = n
	lit_at = Time.get_ticks_msec() / 1000.0
	(targets[lit].mesh as MeshInstance3D).material_override = _on


func _gaze(idx: int, on: bool) -> void:
	if on:
		gaze_on = idx
		gaze_t = 0.0
	elif gaze_on == idx:
		gaze_on = -1


func _hit_target(idx: int) -> void:
	if not running:
		return
	if idx != lit:
		miss += 1
		Snd.play("fail", 0.4)
		return
	hits += 1
	times.append((Time.get_ticks_msec() / 1000.0 - lit_at) * 1000.0)
	Snd.play("success", 0.6)
	var m: MeshInstance3D = targets[lit].mesh
	m.material_override = _hit
	lit = -1
	get_tree().create_timer(0.15).timeout.connect(func():
		if m.material_override == _hit:
			m.material_override = _off)
	if running:
		_next()


func avg_ms() -> int:
	if times.is_empty():
		return 0
	var s := 0.0
	for t in times:
		s += t
	return int(s / times.size())


func _process(dt: float) -> void:
	if not running:
		return
	t_left -= dt
	if gaze_on >= 0 and gaze_on == lit:
		gaze_t += dt
		if gaze_t >= GAZE_HOLD:
			gaze_t = 0.0
			_hit_target(lit)
	if t_left <= 0.0:
		running = false
		if lit >= 0:
			(targets[lit].mesh as MeshInstance3D).material_override = _off
		lit = -1
		App.record("game", "眼動反應遊戲（平均 %d 毫秒）" % avg_ms(), hits, hits + miss)
		Snd.play("chime")
	page.refresh()


class ReactionPage:
	extends PanelContainer
	var game: ReactionGame
	var _info: Label
	var _btn: Button

	func _ready() -> void:
		add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 22))
		var v := Ui.vbox(self, 10)
		Ui.header(v, "眼動反應遊戲", "看著亮起的圓靶就能擊中（沒有眼動追蹤可用手把或滑鼠點）")
		_info = Ui.label(v, "", 30, Ui.INK, true)
		_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_btn = Ui.button(v, "開始（40 秒）", func(): game.start(), 34, Ui.WARM)
		refresh.call_deferred()

	func refresh() -> void:
		var src := "Quest Pro 眼動追蹤" if Face.gaze_from_eyes else ("頭部方向／手把" if App.xr else "滑鼠（電腦模式）")
		if game.running:
			_info.text = "剩下 %d 秒\n命中 %d　失誤 %d\n平均反應 %d 毫秒\n注視來源：%s" % [ceili(game.t_left), game.hits, game.miss, game.avg_ms(), src]
			_btn.disabled = true
		else:
			_info.text = ("上一局：命中 %d、平均反應 %d 毫秒\n" % [game.hits, game.avg_ms()] if game.hits > 0 else "") + "注視來源：%s" % src
			_btn.disabled = false
