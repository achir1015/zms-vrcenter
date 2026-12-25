class_name ShareBoard
extends Control
## Quest 省電分享畫面（只畫 2D，不再多畫一次 3D 場景）：
## 左邊＝學員正在看／操作的面板畫面，右邊＝樓層位置圖（學員位置與面向）。
## 原因：Quest Pro 相容渲染器多畫一次 3D 旁觀鏡頭，約 2 分鐘內必定顯示晶片逾時當機。
## 開發：吳玉柱 先生 與 Claude AI Opus 5.5

const W := 640
const H := 360
const MAP := Rect2(420, 70, 210, 150)

var panel_tex: TextureRect
var title: Label
var place: Label
var hint: Label
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var floor_i := 0
var spot := ""
var mapc: Control              # 位置圖（子節點，才不會被背景蓋住）


func _init() -> void:
	size = Vector2(W, H)
	theme = Ui.theme()
	var bg := ColorRect.new()
	bg.color = Color(0.93, 0.95, 0.96)
	bg.size = size
	add_child(bg)
	var frame := ColorRect.new()
	frame.color = Color(0.2, 0.24, 0.28)
	frame.position = Vector2(8, 8)
	frame.size = Vector2(404, 344)
	add_child(frame)
	panel_tex = TextureRect.new()
	panel_tex.position = Vector2(10, 10)
	panel_tex.size = Vector2(400, 340)
	panel_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(panel_tex)
	mapc = Control.new()
	mapc.size = size
	mapc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mapc.draw.connect(_draw_map)
	add_child(mapc)
	title = _lab(Vector2(420, 8), 18, Ui.TEAL)
	place = _lab(Vector2(420, 34), 16, Ui.INK)
	hint = _lab(Vector2(420, 228), 12, Color(0.35, 0.4, 0.45))
	hint.size = Vector2(212, 124)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Quest 省電分享：左邊是學員正在看的面板。\n要看完整 VR 畫面，請在頭盔用 Meta「投放」到電腦。"


func _lab(pos: Vector2, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = Vector2(212, 26)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.clip_text = true
	add_child(l)
	return l


## 更新內容（每次送圖前呼叫）
func refresh(p: Panel3D, pos: Vector3, yaw: float, sp: String) -> void:
	player_pos = pos
	player_yaw = yaw
	floor_i = Lay.floor_of(pos.y)
	spot = sp
	panel_tex.texture = p.vp.get_texture() if p and not p.private else null
	title.text = _name(p)
	var s: Dictionary = Lay.SPOTS.get(sp, {})
	place.text = "%s・%s" % [Lay.FLOORS[clampi(floor_i, 0, 2)], s.get("name", "")]
	mapc.queue_redraw()


## 面板的顯示名稱：大螢幕用影片標題，其他面板用畫面上第一個標題文字
func _name(p: Panel3D) -> String:
	if p == null:
		return "（沒有看著面板）"
	if p.private:
		return Panel3D.PRIVATE_TEXT
	if p.has_meta("screen"):
		var t := str(p.get_meta("screen").get("title"))
		return "大螢幕" + ("：" + t if t != "" and t != "<null>" else "")
	var l := _first_label(p.ui)
	return l if l != "" else p.title


func _first_label(n: Node) -> String:
	if n is Label and n.is_visible_in_tree() and n.text.strip_edges().length() > 1:
		return n.text.strip_edges().split("\n")[0]
	for c in n.get_children():
		var s := _first_label(c)
		if s != "":
			return s
	return ""


func _to_map(x: float, z: float) -> Vector2:
	return MAP.position + Vector2((x - Lay.X0) / (Lay.X1 - Lay.X0) * MAP.size.x, (z - Lay.Z0) / (Lay.Z1 - Lay.Z0) * MAP.size.y)


func _draw_map() -> void:
	mapc.draw_rect(MAP, Color(1, 1, 1))
	mapc.draw_rect(MAP, Color(0.4, 0.45, 0.5), false, 2.0)
	for id in Lay.SPOTS:
		var s: Dictionary = Lay.SPOTS[id]
		if int(s.floor) != floor_i:
			continue
		var q := _to_map(s.pos.x, s.pos.z)
		if MAP.grow(6).has_point(q):
			mapc.draw_circle(q, 5.0 if id == spot else 3.0, Ui.TEAL if id == spot else Color(0.6, 0.65, 0.7))
	var c := _to_map(clampf(player_pos.x, Lay.X0, Lay.X1), clampf(player_pos.z, Lay.Z0, Lay.Z1))
	var f := Vector2(-sin(player_yaw), -cos(player_yaw))     # Godot：-Z 是前方
	var r := Vector2(-f.y, f.x)
	mapc.draw_colored_polygon(PackedVector2Array([c + f * 12.0, c - f * 6.0 + r * 7.0, c - f * 6.0 - r * 7.0]), Color(0.88, 0.33, 0.2))
