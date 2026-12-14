class_name HoopsGame
extends Node3D
## 知識投籃：面板出學科題，牆上 4 個籃框標 1～4，用手把（或滑鼠）點選籃框投球，投進正確答案得分。

var page: HoopsPage
var hoops: Array = []         # [{area, ring, pos}]
var ball: MeshInstance3D
var _busy := false


func build(wall: Vector3) -> void:
	page = HoopsPage.new()
	page.game = self
	for i in 4:
		var x := wall.x - 3.3 + i * 2.2
		var y := wall.y + 2.25
		var z := wall.z + 0.1
		Kit.box(self, Vector3(1.4, 1.0, 0.05), Vector3(x, y + 0.3, z), Kit.col(Color(0.97, 0.97, 0.97), 0.4), false)
		Kit.box(self, Vector3(0.5, 0.36, 0.06), Vector3(x, y + 0.1, z + 0.01), Kit.col(Color(0.85, 0.2, 0.2), 0.5), false)
		Kit.label(self, str(i + 1), Vector3(x, y + 0.62, z + 0.04), 110, Color(0.1, 0.35, 0.45))
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.22
		tm.outer_radius = 0.25
		ring.mesh = tm
		ring.material_override = Kit.col(Color(0.95, 0.45, 0.1), 0.4, 0.5)
		ring.position = Vector3(x, y - 0.2, z + 0.3)
		add_child(ring)
		var net := Kit.cyl(self, 0.22, 0.35, Vector3(x, y - 0.55, z + 0.3), Kit.col(Color(1, 1, 1, 1), 0.9), false, 0.14, 12)
		net.transparency = 0.5
		var area := Area3D.new()
		area.collision_layer = 4
		area.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(1.4, 1.6, 0.6)
		cs.shape = sh
		area.add_child(cs)
		area.position = Vector3(x, y, z + 0.3)
		area.set_meta("on_click", shoot.bind(i))
		area.set_meta("on_hover", func(on): ring.material_override = Kit.emit(Color(1.0, 0.7, 0.2), 2.0) if on else Kit.col(Color(0.95, 0.45, 0.1), 0.4, 0.5))
		add_child(area)
		hoops.append({"area": area, "ring": ring, "pos": ring.position})
	ball = Kit.sphere(self, 0.12, Vector3(wall.x, wall.y + 1.0, wall.z + 4.0), Kit.col(Color(0.9, 0.45, 0.12), 0.6))
	ball.visible = false


func shoot(i: int) -> void:
	if _busy or not page.waiting:
		return
	_busy = true
	var start: Vector3 = App.main.player.head_pos() + App.main.player.look_dir() * 0.5 - Vector3(0, 0.3, 0)
	var target: Vector3 = hoops[i].pos + Vector3(0, 0.25, 0)
	ball.visible = true
	ball.global_position = start
	var tw := create_tween()
	var dur := 0.9
	tw.tween_method(func(t: float):
		var p := start.lerp(target, t)
		p.y += sin(t * PI) * 1.6
		ball.global_position = p, 0.0, 1.0, dur)
	tw.tween_property(ball, "global_position", target - Vector3(0, 0.7, 0), 0.3)
	tw.tween_callback(func():
		ball.visible = false
		_busy = false
		page.answered(i))


class HoopsPage:
	extends PanelContainer
	var game: HoopsGame
	var qs: Array = []
	var i := 0
	var score := 0
	var waiting := false
	var _body: VBoxContainer

	func _ready() -> void:
		add_theme_stylebox_override("panel", Ui.card(Color(0.98, 0.96, 0.92), 0, 24))
		var v := Ui.vbox(self, 10)
		Ui.header(v, "知識投籃", "看題目，把球投進正確答案的籃框（用手把或滑鼠點籃框）")
		_body = Ui.vbox(v, 10)
		_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_menu.call_deferred()

	func _menu() -> void:
		waiting = false
		Ui.clear(_body)
		Ui.label(_body, "一局 10 題，每題投一次。", 30, Ui.INK)
		Ui.button(_body, "🏀 開始投籃", _start, 36, Ui.WARM).custom_minimum_size.y = 90

	func _start() -> void:
		var all: Array = App.main.quiz_bank.get("questions", [])
		var pool := all.filter(func(q): return str(q.q).length() < 60)
		pool.shuffle()
		qs = pool.slice(0, 10)
		i = 0
		score = 0
		_show()

	func _show() -> void:
		Ui.clear(_body)
		if i >= qs.size():
			waiting = false
			Ui.label(_body, "投進 %d／%d 球！" % [score, qs.size()], 44, Ui.OK)
			App.record("game", "知識投籃", score, qs.size())
			Snd.play("chime")
			Ui.button(_body, "再玩一局", _start, 32)
			return
		var q: Dictionary = qs[i]
		Ui.label(_body, "第 %d／%d 題　得分 %d" % [i + 1, qs.size(), score], 26, Ui.TEAL)
		Ui.label(_body, str(q.q), 32, Ui.INK, true)
		var g := GridContainer.new()
		g.columns = 2
		_body.add_child(g)
		for k in 4:
			var l := Ui.label(g, "%d 號籃：%s" % [k + 1, q.o[k]], 26, Ui.INK, true)
			l.custom_minimum_size.x = 540
		waiting = true

	func answered(k: int) -> void:
		if not waiting:
			return
		waiting = false
		var q: Dictionary = qs[i]
		var ok := k == int(q.a) - 1
		if ok:
			score += 1
		Snd.play("success" if ok else "fail")
		Ui.clear(_body)
		Ui.label(_body, "✔ 進球得分！" if ok else "✘ 沒投進正確的籃框", 40, Ui.OK if ok else Ui.BAD)
		Ui.label(_body, "正確答案是 %d 號籃：%s" % [int(q.a), q.o[int(q.a) - 1]], 28, Ui.INK, true)
		Ui.label(_body, str(q.e), 22, Ui.MUTED, true)
		i += 1
		Ui.button(_body, "下一題 ▶", _show, 30)
