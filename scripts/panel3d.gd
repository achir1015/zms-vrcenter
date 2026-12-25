class_name Panel3D
extends Node3D
## 3D 空間裡的觸控面板：SubViewport 內放一般 Control 介面，貼在一片四邊形上。
## Player 的雷射（VR 手把）、滑鼠點擊或眼控停留，都轉成滑鼠事件送進 SubViewport。

const LAYER_UI := 2
const VIS_PRIVATE := 1 << 10        # 繪圖層：只有本人看得到（感測面板），分享鏡頭不畫
const VIS_SHARE := 1 << 11          # 繪圖層：只有分享鏡頭看得到（「不分享」牌子）
const PRIVATE_TEXT := "感測畫面不分享"

var vp: SubViewport
var ui: Control
var px := Vector2i(1280, 800)
var meters := Vector2(1.6, 1.0)
var area: Area3D
var mesh: MeshInstance3D
var overlay: Control
var cursor := Vector2(-100, -100)    # 雷射／滑鼠落點（面板像素）
var gaze := Vector2(-100, -100)      # 眼睛注視落點
var dwell := 0.0                     # 0～1 眼控停留進度
var _down := false
var title := ""
var private := false                 # 感測資料面板：不出現在畫面分享


## 建立面板：ui 是要顯示的 Control（會被撐滿），width_m 是實際寬度（公尺）
static func make(parent: Node, p_ui: Control, p_px: Vector2i, width_m: float, pos: Vector3, yaw_deg := 0.0, p_title := "") -> Panel3D:
	var p := Panel3D.new()
	p.px = p_px
	p.meters = Vector2(width_m, width_m * p_px.y / p_px.x)
	p.position = pos
	p.rotation_degrees.y = yaw_deg
	p.title = p_title
	p.name = "Panel_" + (p_title if p_title != "" else "ui")
	p._build(p_ui)
	parent.add_child(p)
	return p


func _build(p_ui: Control) -> void:
	vp = SubViewport.new()
	vp.size = px
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.gui_embed_subwindows = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = Ui.theme()
	vp.add_child(root)
	ui = p_ui
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	overlay = _Overlay.new()
	overlay.panel = self
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay)

	mesh = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = meters
	mesh.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = vp.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	# 背板（面板邊框）
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(meters.x + 0.06, meters.y + 0.06, 0.03)
	back.mesh = bm
	back.position.z = -0.02
	back.material_override = Kit.col(Color(0.18, 0.2, 0.22), 0.4, 0.3)
	add_child(back)

	area = Area3D.new()
	area.collision_layer = 1 << (LAYER_UI - 1)
	area.collision_mask = 0
	area.monitoring = false
	area.input_ray_pickable = false
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(meters.x, meters.y, 0.02)
	cs.shape = sh
	area.add_child(cs)
	area.set_meta("panel", self)
	add_child(area)


## 設為不分享：本人照常看得到，分享出去的畫面只看到一塊「感測畫面不分享」的牌子
func set_private() -> void:
	private = true
	mesh.layers = VIS_PRIVATE
	var cover := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = meters
	cover.mesh = q
	var m := StandardMaterial3D.new()    # 每片各自一份材質，才不會被合併網格（合併後圖層會消失）
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.2, 0.24, 0.28)
	cover.material_override = m
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cover.layers = VIS_SHARE
	add_child(cover)
	var l := Label3D.new()
	l.text = PRIVATE_TEXT
	l.font = Ui.theme().default_font
	l.font_size = 96
	l.pixel_size = meters.x * 0.0011
	l.modulate = Color.WHITE
	l.outline_size = 0
	l.position.z = 0.01
	l.layers = VIS_SHARE
	add_child(l)


## 世界座標落點 → 面板像素
func to_px(world_point: Vector3) -> Vector2:
	var l := to_local(world_point)
	return Vector2((l.x / meters.x + 0.5) * px.x, (0.5 - l.y / meters.y) * px.y)


func pointer_move(world_point: Vector3) -> void:
	cursor = to_px(world_point)
	var ev := InputEventMouseMotion.new()
	ev.position = cursor
	ev.global_position = cursor
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if _down else 0
	vp.push_input(ev, true)


func pointer_button(world_point: Vector3, pressed: bool) -> void:
	cursor = to_px(world_point)
	_down = pressed
	var ev := InputEventMouseButton.new()
	ev.position = cursor
	ev.global_position = cursor
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	vp.push_input(ev, true)
	if pressed:
		Snd.play("click", 0.6)


## 在面板像素位置點一下（眼控停留、測試用）
func click_px(p: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.position = p
		ev.global_position = p
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		vp.push_input(ev, true)
	Snd.play("click", 0.6)


func scroll(world_point: Vector3, amount: float) -> void:
	cursor = to_px(world_point)
	var ev := InputEventMouseButton.new()
	ev.position = cursor
	ev.global_position = cursor
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if amount > 0 else MOUSE_BUTTON_WHEEL_DOWN
	ev.factor = absf(amount)
	ev.pressed = true
	vp.push_input(ev, true)


func pointer_leave() -> void:
	if _down:
		pointer_button(to_global(Vector3(cursor.x, cursor.y, 0)), false)
	cursor = Vector2(-100, -100)
	var ev := InputEventMouseMotion.new()
	ev.position = cursor
	vp.push_input(ev, true)


## 找出面板像素位置底下可按的按鈕（眼控停留用）
func button_at(p: Vector2) -> BaseButton:
	return _find_btn(_lock if _lock else ui, p)


func _find_btn(n: Node, p: Vector2) -> BaseButton:
	var kids := n.get_children()
	for i in range(kids.size() - 1, -1, -1):
		var c = kids[i]
		if c is Control and not (c as Control).is_visible_in_tree():
			continue
		var r := _find_btn(c, p)
		if r:
			return r
	if n is BaseButton and (n as BaseButton).is_visible_in_tree() and not (n as BaseButton).disabled:
		if (n as Control).get_global_rect().has_point(p):
			return n
	return null


## 依按鈕文字找按鈕並按下（教學示範與自動測試用）
func press_text(text: String) -> bool:
	var exact := text.begins_with("=")          # 「=1」：按鈕文字完全相同（數字鍵盤用）
	var b := _find_text(ui.get_parent(), text.substr(1) if exact else text, exact)
	if b == null:
		return false
	click_px(b.get_global_rect().get_center())
	return true


func _find_text(n: Node, text: String, exact := false) -> BaseButton:
	if n is BaseButton and (n as BaseButton).is_visible_in_tree() and n is Button \
			and ((n as Button).text.strip_edges() == text if exact else (n as Button).text.contains(text)):
		return n
	for c in n.get_children():
		var r := _find_text(c, text, exact)
		if r:
			return r
	return null


var _lod_t := randf()


func _process(dt: float) -> void:
	_lod_t += dt
	if _lod_t > 0.3:
		_lod_t = 0.0
		_update_lod()
	if vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		overlay.queue_redraw()


## 效能（Quest）：離鏡頭遠、或不同樓層的面板停止重繪（保留最後一張畫面），影片暫停
func _update_lod() -> void:
	if App.args.has("no-panels"):
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position - global_position
	var near := absf(d.y) < 3.2 and Vector2(d.x, d.z).length() < 11.0
	var mode := SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
	if vp.render_target_update_mode != mode:
		vp.render_target_update_mode = mode
		if ui.has_method("set_far"):
			ui.set_far(not near)


## 沒有權限時蓋上一層說明（擋住面板操作）；msg 空白＝解除
var _lock: PanelContainer
func set_lock(msg: String) -> void:
	if msg == "":
		if _lock:
			_lock.queue_free()
			_lock = null
		return
	if _lock == null:
		_lock = PanelContainer.new()
		_lock.add_theme_stylebox_override("panel", Ui.card(Color(0.1, 0.13, 0.15, 0.93), 0, 40))
		_lock.mouse_filter = Control.MOUSE_FILTER_STOP
		_lock.set_anchors_preset(Control.PRESET_FULL_RECT)
		ui.get_parent().add_child(_lock)
		ui.get_parent().move_child(_lock, overlay.get_index())
		var v := Ui.vbox(_lock, 20)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		Ui.label(v, "🔒", 90, Color(1, 0.85, 0.4)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var l := Ui.label(v, "", 34, Color.WHITE, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.name = "Msg"
		Ui.button(v, "前往學習資源入口登入", func(): App.main.go_spot("portal"), 30, Ui.WARM).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(_lock.find_child("Msg", true, false) as Label).text = msg


class _Overlay:
	extends Control
	var panel: Panel3D

	func _draw() -> void:
		var c: Vector2 = panel.cursor
		if c.x > -50:
			draw_circle(c, 9.0, Color(0.1, 0.55, 0.95, 0.85))
			draw_arc(c, 13.0, 0, TAU, 24, Color.WHITE, 2.0)
		var g: Vector2 = panel.gaze
		if g.x > -50:
			draw_arc(g, 22.0, 0, TAU, 32, Color(0.6, 0.3, 0.95, 0.7), 3.0)
			if panel.dwell > 0.0:
				draw_arc(g, 22.0, -PI / 2, -PI / 2 + TAU * panel.dwell, 32, Color(0.95, 0.5, 0.1), 7.0)
