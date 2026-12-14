class_name PracticePage
extends PanelContainer
## 護理實作3D教室：技術士術科 8 單元（洗手＋7 項）。
##   學習模式：一步一步看稽核步驟，提到的用物（耳溫槍、血壓計、洗手台、輪椅…）會在病床旁發光。
##   步驟挑戰：每一步從 3 個選項中選出「下一個正確步驟」，完成後記錄成績。

const KEYWORDS := {
	"耳溫": "耳溫槍", "血壓": "血壓計", "洗手": "洗手", "托盤": "托盤", "紀錄": "紀錄單",
	"輪椅": "輪椅", "餐": "餐食", "餵": "餐食", "AED": "AED", "電擊": "AED",
}

var unit: Dictionary = {}
var step := 0
var mode := "learn"           # learn / challenge
var score := 0
var _list: VBoxContainer
var _body: VBoxContainer
var _title: Label
var _opts: Array = []
var _glow_t := 0.0
var _glowing: Array = []


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 24))
	var v := Ui.vbox(self, 10)
	Ui.header(v, "護理實作3D教室", "技術士術科：步驟學習與挑戰")
	_title = Ui.label(v, "請選擇單元", 28, Ui.TEAL, true)
	_body = Ui.vbox(v, 10)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu.call_deferred()


func _menu() -> void:
	unit = {}
	_set_glow([])
	_board("請在右邊面板選擇要練習的單元", "")
	_title.text = "請選擇單元"
	Ui.clear(_body)
	var g := GridContainer.new()
	g.columns = 2
	_body.add_child(g)
	for u in App.main.skill_units:
		var b := Ui.button(g, "%s　%s" % [u.id, u.title], _pick.bind(u), 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		b.custom_minimum_size = Vector2(480, 96)


func _pick(u: Dictionary) -> void:
	unit = u
	_title.text = "%s　%s" % [u.id, u.title]
	Ui.clear(_body)
	Ui.label(_body, "情境：" + str(u.situation if str(u.situation) != "" else u.summary), 24, Ui.INK, true)
	Ui.label(_body, "任務：" + str(u.task), 24, Ui.INK, true)
	Ui.label(_body, "用物：" + str(u.supplies), 22, Ui.MUTED, true)
	Ui.label(_body, "共 %d 個步驟" % u.steps.size(), 24, Ui.TEAL)
	Ui.button(_body, "📖 學習模式（逐步看）", func(): _start("learn"), 30)
	Ui.button(_body, "🏆 步驟挑戰（選出下一步）", func(): _start("challenge"), 30, Ui.WARM)
	Ui.button(_body, "看本單元寫實影片（影音教室）", func(): App.main.play_unit_video(u), 24, Color(0.3, 0.38, 0.45))
	Ui.button(_body, "← 回單元列表", _menu, 24, Color(0.45, 0.48, 0.5))
	_board(u.title, "按「學習模式」開始")


func _start(m: String) -> void:
	mode = m
	step = 0
	score = 0
	_show_step()


func _show_step() -> void:
	var steps: Array = unit.steps
	Ui.clear(_body)
	if step >= steps.size():
		_finish()
		return
	var text: String = steps[step]
	if mode == "learn":
		Ui.label(_body, "步驟 %d／%d" % [step + 1, steps.size()], 28, Ui.TEAL)
		Ui.label(_body, text, 28, Ui.INK, true).size_flags_vertical = Control.SIZE_EXPAND_FILL
		var h := Ui.hbox(_body)
		Ui.button(h, "◀ 上一步", func(): step = maxi(0, step - 1); _show_step(), 28).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Ui.button(h, "下一步 ▶", func(): step += 1; _show_step(), 28).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_board("步驟 %d／%d" % [step + 1, steps.size()], text)
		_glow_for(text)
	else:
		Ui.label(_body, "第 %d 步應該做什麼？（已答對 %d）" % [step + 1, score], 28, Ui.TEAL)
		var opts := [step]
		var pool := range(steps.size()).filter(func(i): return i != step)
		pool.shuffle()
		for i in mini(2, pool.size()):
			opts.append(pool[i])
		opts.shuffle()
		_opts = opts
		for i in opts:
			var b := Ui.button(_body, str(steps[i]), _answer.bind(i), 23, Color(0.22, 0.36, 0.42))
			b.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size.y = 90
		_board("步驟挑戰：第 %d／%d 步" % [step + 1, steps.size()], "從面板選出下一個正確步驟")
	Ui.button(_body, "← 結束，回單元", _pick.bind(unit), 22, Color(0.45, 0.48, 0.5))


func _answer(i: int) -> void:
	var steps: Array = unit.steps
	if i == step:
		score += 1
		Snd.play("success")
		_glow_for(steps[step])
		step += 1
		_show_step()
	else:
		Snd.play("fail")
		Ui.clear(_body)
		Ui.label(_body, "再想想！正確的第 %d 步是：" % (step + 1), 28, Ui.BAD)
		Ui.label(_body, str(steps[step]), 26, Ui.INK, true)
		_board("正確的第 %d 步" % (step + 1), steps[step])
		_glow_for(steps[step])
		step += 1
		Ui.button(_body, "繼續 ▶", _show_step, 28)


func _finish() -> void:
	var total: int = unit.steps.size()
	Ui.label(_body, "完成！", 40, Ui.OK)
	if mode == "challenge":
		Ui.label(_body, "答對 %d／%d 步" % [score, total], 34, Ui.INK)
		App.record("practice", "%s 步驟挑戰" % unit.title, score, total)
		Snd.play("chime")
	_board("完成 " + str(unit.title), "")
	_set_glow([])
	Ui.button(_body, "再練一次", _start.bind(mode), 28)
	Ui.button(_body, "← 回單元", _pick.bind(unit), 24, Color(0.45, 0.48, 0.5))


func _board(t: String, body: String) -> void:
	var p: Panel3D = App.main.rooms.panels.get("practice_steps")
	if p:
		(p.ui as StepBoard).show_text(t, body)


func _glow_for(text: String) -> void:
	var names := []
	for k in KEYWORDS:
		if text.contains(k) and not KEYWORDS[k] in names:
			names.append(KEYWORDS[k])
	_set_glow(names)


func _set_glow(names: Array) -> void:
	for n in _glowing:
		if is_instance_valid(n):
			(n as MeshInstance3D).material_overlay = null
	_glowing.clear()
	var props: Dictionary = App.main.rooms.props
	for nm in names:
		if props.has(nm):
			_glowing.append(props[nm])
	if names.size() > 0:
		Snd.play("hover", 0.5)


var _gm: StandardMaterial3D


func _process(dt: float) -> void:
	_glow_t += dt
	if _glowing.is_empty():
		return
	if _gm == null:
		_gm = StandardMaterial3D.new()
		_gm.albedo_color = Color(1, 0.8, 0.2, 0.35)
		_gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_gm.emission_enabled = true
		_gm.emission = Color(1.0, 0.75, 0.15)
		_gm.grow = true
		_gm.grow_amount = 0.015
	_gm.emission_energy_multiplier = 1.0 + 1.5 * (0.5 + 0.5 * sin(_glow_t * 6.0))
	for n in _glowing:
		if is_instance_valid(n):
			(n as MeshInstance3D).material_overlay = _gm


func demo_pick(index: int) -> void:
	var units: Array = App.main.skill_units
	_pick(units[index])
	_start("learn")
