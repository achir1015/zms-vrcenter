class_name GazeDebugPage
extends PanelContainer
## Quest Pro 感測實驗室 ③ 眼動注視除錯器（Eye Gaze Debugger）：兩顆眼睛跟著你的視線轉，
## 面板上的紅色方塊被看到時會變大變亮。

var _canvas: Control
var _src: Label
var boxes: Array = []      # [Rect2 基準, 放大倍率]


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Color(0.17, 0.18, 0.2), 0, 22))
	var v := Ui.vbox(self, 8)
	var t := Ui.label(v, "眼動注視除錯器 Eye Gaze Debugger", 34, Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_src = Ui.label(v, "", 22, Color(0.75, 0.85, 0.9), true)
	_canvas = Control.new()
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.draw.connect(_draw_it)
	v.add_child(_canvas)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 8:
		var s := r.randf_range(40, 80)
		boxes.append([Rect2(r.randf_range(40, 760), r.randf_range(230, 640), s, s), 1.0])


func _panel() -> Panel3D:
	var n: Node = self
	while n:
		if n is SubViewport:
			return n.get_parent() as Panel3D
		n = n.get_parent()
	return null


func _gaze_px() -> Vector2:
	var p := _panel()
	if p == null:
		return Vector2(-1000, -1000)
	var g := p.to_px(Face.gaze_hit)
	var l := p.to_local(Face.gaze_hit)
	if absf(l.z) > 0.08:
		return Vector2(-1000, -1000)
	return g - _canvas.global_position


func _process(dt: float) -> void:
	_src.text = "注視來源：" + ("Quest Pro 眼動追蹤（XR_EXT_eye_gaze_interaction）" if Face.gaze_from_eyes else ("頭部方向（沒有眼動資料）" if App.xr else "滑鼠位置（電腦模擬）"))
	var g := _gaze_px()
	for b in boxes:
		var r: Rect2 = b[0]
		var hit := r.grow(10).has_point(g)
		b[1] = lerpf(b[1], 1.6 if hit else 1.0, dt * 8.0)
	_canvas.queue_redraw()


func _draw_it() -> void:
	var g := _gaze_px()
	var w := _canvas.size.x
	for k in 2:
		var c := Vector2(w * 0.5 + (k * 2 - 1) * 110, 100)
		_canvas.draw_circle(c, 78, Color(0.85, 0.83, 0.8))
		var dir := Vector2.ZERO
		if g.x > -500:
			dir = (g - c).limit_length(1000) / 1000.0
		else:
			dir = Vector2(Face.weight("FT_EYE_LOOK_OUT_LEFT") - Face.weight("FT_EYE_LOOK_IN_LEFT"), Face.weight("FT_EYE_LOOK_DOWN_LEFT") - Face.weight("FT_EYE_LOOK_UP_LEFT"))
		var pc := c + dir * 38.0
		var lid := Face.weight("FT_EYE_CLOSED_LEFT" if k == 0 else "FT_EYE_CLOSED_RIGHT")
		_canvas.draw_circle(pc, 32, Color(0.45, 0.3, 0.18))
		_canvas.draw_circle(pc, 14, Color(0.05, 0.05, 0.05))
		if lid > 0.1:
			_canvas.draw_rect(Rect2(c.x - 80, c.y - 80, 160, 160 * lid), Color(0.17, 0.18, 0.2))
	for b in boxes:
		var r: Rect2 = b[0]
		var s: float = b[1]
		var rr := Rect2(r.get_center() - r.size * s * 0.5, r.size * s)
		_canvas.draw_rect(rr, Color(0.85, 0.3, 0.3).lerp(Color(1.0, 0.75, 0.3), (s - 1.0) / 0.6))
	if g.x > -500:
		_canvas.draw_arc(g, 18, 0, TAU, 24, Color(0.7, 0.45, 1.0), 4.0)
