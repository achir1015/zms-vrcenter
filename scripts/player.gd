extends CharacterBody3D
## 使用者：VR 模式（Quest Pro 手把雷射、搖桿移動、瞬移、眼控停留點選）與電腦模式（滑鼠＋鍵盤）共用。
##   電腦：W A S D／方向鍵 走動、按住滑鼠右鍵拖曳 轉頭、左鍵 點面板／點地板瞬移、滾輪 捲動面板
##   VR  ：左搖桿 走動、右搖桿 左右 轉向、右板機 點面板／點地板瞬移、右搖桿往上推 瞬移、選單鍵 開選單

signal teleported(spot: String)
signal menu_requested

const MASK := 1 | 2 | 4          # 1 建築碰撞、2 面板、3 互動物件（layer 3 = 值 4）
const EYE_H := 1.62

var xr := false
var origin: XROrigin3D
var xr_cam: XRCamera3D
var right: XRController3D
var left: XRController3D
var eyes: XRController3D
var cam: Camera3D                 # 電腦模式
var head: Node3D
var laser: MeshInstance3D
var dot: MeshInstance3D
var gaze_dot: MeshInstance3D
var _pitch := 0.0
var _look_drag := false
var _hover_panel: Panel3D
var _hover_obj: Area3D
var _gaze_panel: Panel3D
var _gaze_btn: BaseButton
var _gaze_obj: Area3D
var _gaze_t := 0.0
var _press_panel: Panel3D
var _snap_ready := true
var _tp_ready := true
var _mouse_pos := Vector2.ZERO
var frozen := false               # 教學導覽時鎖住移動
var gravity := 9.8


func setup(p_xr: bool) -> void:
	xr = p_xr
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	add_child(col)
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = 0.4
	collision_mask = 1
	if xr:
		origin = XROrigin3D.new()
		add_child(origin)
		xr_cam = XRCamera3D.new()
		xr_cam.cull_mask &= ~Panel3D.VIS_SHARE
		xr_cam.near = 0.05
		xr_cam.far = 1500.0
		origin.add_child(xr_cam)
		right = XRController3D.new()
		right.tracker = "right_hand"
		right.pose = "aim"
		origin.add_child(right)
		left = XRController3D.new()
		left.tracker = "left_hand"
		left.pose = "aim"
		origin.add_child(left)
		eyes = XRController3D.new()
		eyes.tracker = "/user/eyes_ext"
		eyes.pose = "default"
		origin.add_child(eyes)
		_hand_model(right)
		_hand_model(left)
		right.button_pressed.connect(_on_r_pressed)
		right.button_released.connect(_on_r_released)
		left.button_pressed.connect(_on_l_pressed)
		head = xr_cam
	else:
		cam = Camera3D.new()
		cam.cull_mask &= ~Panel3D.VIS_SHARE
		cam.position.y = EYE_H
		cam.fov = 72.0
		cam.near = 0.05
		cam.far = 1500.0
		add_child(cam)
		cam.current = true
		head = cam
	laser = MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.003
	lm.bottom_radius = 0.003
	lm.height = 1.0
	laser.mesh = lm
	laser.material_override = Kit.emit(Color(0.3, 0.75, 1.0), 4.0)
	laser.visible = false
	laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child.call_deferred(laser)
	dot = Kit.sphere(self, 0.03, Vector3.ZERO, Kit.emit(Color(0.3, 0.75, 1.0), 4.0))
	dot.top_level = true
	dot.visible = false
	gaze_dot = Kit.sphere(self, 0.025, Vector3.ZERO, Kit.emit(Color(0.7, 0.4, 1.0), 4.0))
	gaze_dot.top_level = true
	gaze_dot.visible = false


func _hand_model(c: XRController3D) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.04, 0.03, 0.14)
	m.mesh = bm
	m.position = Vector3(0, -0.01, 0.05)
	m.material_override = Kit.col(Color(0.15, 0.16, 0.18), 0.4, 0.3)
	c.add_child(m)
	var ring := Kit.sphere(c, 0.012, Vector3(0, 0, -0.02), Kit.emit(Color(0.3, 0.75, 1.0), 3.0))
	ring.name = "tip"


# ---------- 位置 ----------

func yaw_deg() -> float:
	if xr:
		return rad_to_deg(xr_cam.global_rotation.y)
	return rotation_degrees.y


func head_pos() -> Vector3:
	return head.global_position


func look_dir() -> Vector3:
	return -head.global_transform.basis.z


## 瞬移到某個地點（Lay.SPOTS）
func go_spot(id: String) -> void:
	var s: Dictionary = Lay.SPOTS.get(id, {})
	if s.is_empty():
		return
	go_to(s.pos, float(s.yaw))
	teleported.emit(id)


func go_to(pos: Vector3, yaw := INF) -> void:
	velocity = Vector3.ZERO
	if xr:
		# VR：讓「頭」落在 pos 上方，保留使用者真實的身高
		var head_off := xr_cam.position
		head_off.y = 0
		global_position = pos
		if yaw != INF:
			var cur := xr_cam.rotation.y
			origin.rotation.y = deg_to_rad(yaw) - cur
		origin.position = Vector3.ZERO
		var rotated := origin.transform.basis * head_off
		origin.position = -rotated
	else:
		global_position = pos
		if yaw != INF:
			rotation_degrees.y = yaw
			_pitch = 0.0
			cam.rotation.x = 0.0
	Snd.play("teleport", 0.5)


## 讓視線朝向某個點（教學示範時用）
func look_at_point(p: Vector3) -> void:
	if xr:
		return
	var d := p - head_pos()
	rotation.y = atan2(-d.x, -d.z)
	_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 1.2)
	cam.rotation.x = _pitch


# ---------- 電腦模式輸入 ----------

func _unhandled_input(event: InputEvent) -> void:
	if xr:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_mouse_pos = mb.position
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_look_drag = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_click(_mouse_ray(), mb.pressed)
		elif mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and mb.pressed:
			var hit = _cast(_mouse_ray())
			if hit and hit.panel:
				(hit.panel as Panel3D).scroll(hit.pos, 1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_mouse_pos = mm.position
		if _look_drag and not frozen:
			rotation.y -= mm.relative.x * 0.004
			_pitch = clampf(_pitch - mm.relative.y * 0.004, -1.3, 1.3)
			cam.rotation.x = _pitch


func _mouse_ray() -> Array:
	var vp := get_viewport()
	var mp := vp.get_mouse_position()
	return [cam.project_ray_origin(mp), cam.project_ray_normal(mp)]


# ---------- 射線 ----------

## 回傳 {pos, normal, panel, obj, body} 或 null
func _cast(ray: Array, dist := 40.0) -> Variant:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(ray[0], ray[0] + ray[1] * dist, MASK, [get_rid()])
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var r := space.intersect_ray(q)
	if r.is_empty():
		return null
	var out := {"pos": r.position, "normal": r.normal, "panel": null, "obj": null, "body": null}
	var c: Object = r.collider
	if c is Area3D and (c as Area3D).has_meta("panel"):
		out.panel = (c as Area3D).get_meta("panel")
	elif c is Area3D and (c as Area3D).has_meta("on_click"):
		out.obj = c
	else:
		out.body = c
	return out


func _click(ray: Array, pressed: bool) -> void:
	var hit = _cast(ray)
	if pressed:
		if hit == null:
			return
		if hit.panel:
			_press_panel = hit.panel
			_press_panel.pointer_button(hit.pos, true)
		elif hit.obj:
			var cb: Callable = (hit.obj as Area3D).get_meta("on_click")
			Snd.play("click", 0.6)
			cb.call()
		elif hit.normal.y > 0.7 and not frozen:
			go_to(hit.pos + Vector3(0, 0.02, 0))
	else:
		if _press_panel:
			var pos: Vector3 = hit.pos if hit and hit.panel == _press_panel else _press_panel.to_global(Vector3.ZERO)
			_press_panel.pointer_button(pos, false)
			_press_panel = null


# ---------- VR 手把 ----------

func _right_ray() -> Array:
	return [right.global_position, -right.global_transform.basis.z]


func _on_r_pressed(n: String) -> void:
	if n == "trigger_click":
		_click(_right_ray(), true)
	elif n in ["by_button", "menu_button"]:
		menu_requested.emit()


func _on_r_released(n: String) -> void:
	if n == "trigger_click":
		_click(_right_ray(), false)


func _on_l_pressed(n: String) -> void:
	if n in ["menu_button", "by_button"]:
		menu_requested.emit()
	elif n == "trigger_click":
		_click([left.global_position, -left.global_transform.basis.z], true)
		_click([left.global_position, -left.global_transform.basis.z], false)


# ---------- 每格 ----------

func _physics_process(dt: float) -> void:
	var move := Vector2.ZERO
	var spd := float(App.settings.move_speed)
	if xr:
		var ls: Vector2 = left.get_vector2("primary")
		if ls.length() > 0.15:
			move = Vector2(ls.x, -ls.y)
		var rs: Vector2 = right.get_vector2("primary")
		if absf(rs.x) > 0.7 and _snap_ready:
			_snap_ready = false
			_snap_turn(-signf(rs.x) * float(App.settings.snap_turn))
		elif absf(rs.x) < 0.3:
			_snap_ready = true
		if rs.y > 0.75 and _tp_ready:
			_tp_ready = false
			var hit = _cast(_right_ray(), 25.0)
			if hit and hit.body and hit.normal.y > 0.7:
				go_to(hit.pos)
		elif rs.y < 0.3:
			_tp_ready = true
		if absf(rs.y) > 0.3 and _hover_panel:
			_hover_panel.scroll(dot.global_position, rs.y * 0.3)
	elif not frozen:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move.y += 1
		if Input.is_key_pressed(KEY_A):
			move.x -= 1
		if Input.is_key_pressed(KEY_D):
			move.x += 1
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_Q):
			rotation.y += dt * 1.8
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_E):
			rotation.y -= dt * 1.8
		if Input.is_key_pressed(KEY_SHIFT):
			spd *= 1.8
	if frozen:
		move = Vector2.ZERO
	var basis_y := Basis(Vector3.UP, deg_to_rad(yaw_deg()))
	var dir := basis_y * Vector3(move.x, 0, move.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	if not is_on_floor():
		velocity.y -= gravity * dt
	else:
		velocity.y = -0.5
	move_and_slide()
	if global_position.y < -40.0:
		go_spot("entrance")


func _snap_turn(deg: float) -> void:
	var pivot := xr_cam.global_position
	origin.rotate_y(deg_to_rad(deg))
	var after := xr_cam.global_position
	origin.global_position += Vector3(pivot.x - after.x, 0, pivot.z - after.z)


func _process(dt: float) -> void:
	_update_pointer()
	_update_gaze(dt)


func _update_pointer() -> void:
	var ray: Array
	if xr:
		ray = _right_ray()
	else:
		ray = _mouse_ray()
	var hit = _cast(ray)
	var panel: Panel3D = hit.panel if hit else null
	var obj: Area3D = hit.obj if hit else null
	if _hover_panel and _hover_panel != panel and _press_panel != _hover_panel:
		_hover_panel.pointer_leave()
	_hover_panel = panel
	if panel:
		panel.pointer_move(hit.pos)
	elif _press_panel and hit:
		_press_panel.pointer_move(hit.pos)
	if _hover_obj != obj:
		if _hover_obj and is_instance_valid(_hover_obj) and _hover_obj.has_meta("on_hover"):
			(_hover_obj.get_meta("on_hover") as Callable).call(false)
		_hover_obj = obj
		if obj and obj.has_meta("on_hover"):
			(obj.get_meta("on_hover") as Callable).call(true)
			Snd.play("hover", 0.4)
	if xr:
		var end: Vector3 = hit.pos if hit else ray[0] + ray[1] * 6.0
		var len: float = (ray[0] as Vector3).distance_to(end)
		laser.visible = true
		laser.global_transform = Transform3D(Basis.looking_at(ray[1], Vector3.UP if absf(ray[1].y) < 0.99 else Vector3.FORWARD) * Basis(Vector3.RIGHT, PI / 2).scaled(Vector3(1, len, 1)), ray[0] + ray[1] * len * 0.5)
		dot.visible = hit != null
		if hit:
			dot.global_position = hit.pos
	else:
		dot.visible = false


## 眼控：Quest Pro 眼動追蹤（沒有就用頭部方向；電腦用滑鼠）。看著按鈕停留 dwell 秒＝點一下。
func _update_gaze(dt: float) -> void:
	var o: Vector3
	var d: Vector3
	Face.gaze_from_eyes = false
	if xr:
		if eyes and eyes.get_has_tracking_data():
			o = eyes.global_position
			d = -eyes.global_transform.basis.z
			Face.gaze_from_eyes = true
		else:
			o = xr_cam.global_position
			d = -xr_cam.global_transform.basis.z
	else:
		var r := _mouse_ray()
		o = r[0]
		d = r[1]
	Face.gaze_valid = true
	Face.gaze_origin = o
	Face.gaze_dir = d
	var hit = _cast([o, d])
	Face.gaze_hit = hit.pos if hit else o + d * 10.0
	var panel: Panel3D = hit.panel if hit else null
	var obj: Area3D = hit.obj if hit else null
	if _gaze_panel and _gaze_panel != panel:
		_gaze_panel.gaze = Vector2(-100, -100)
		_gaze_panel.dwell = 0.0
	_gaze_panel = panel
	# 互動物件的注視（眼動反應遊戲等）
	if obj != _gaze_obj:
		if _gaze_obj and is_instance_valid(_gaze_obj) and _gaze_obj.has_meta("on_gaze"):
			(_gaze_obj.get_meta("on_gaze") as Callable).call(false)
		_gaze_obj = obj
		if obj and obj.has_meta("on_gaze"):
			(obj.get_meta("on_gaze") as Callable).call(true)
	gaze_dot.visible = xr and hit != null and Face.gaze_from_eyes
	if hit:
		gaze_dot.global_position = hit.pos
	if panel == null:
		_gaze_btn = null
		_gaze_t = 0.0
		return
	var p := panel.to_px(hit.pos)
	panel.gaze = p if xr else Vector2(-100, -100)
	# 眼控點選只在 VR 啟用（電腦上滑鼠就是游標，不需要停留點選）
	if not (xr and App.settings.gaze_click):
		panel.dwell = 0.0
		return
	var b := panel.button_at(p)
	if b != _gaze_btn:
		_gaze_btn = b
		_gaze_t = 0.0
	if b:
		_gaze_t += dt
		panel.dwell = clampf(_gaze_t / float(App.settings.dwell), 0.0, 1.0)
		if _gaze_t >= float(App.settings.dwell):
			panel.click_px(b.get_global_rect().get_center())
			_gaze_t = -0.8     # 點完要再看 0.8 秒以上才會再點
	else:
		panel.dwell = 0.0
