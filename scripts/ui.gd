class_name Ui
## 面板介面共用：主題（大字、圓角、高對比，VR 裡看得清楚）與建介面的小工具。

const TEAL := Color(0.05, 0.47, 0.52)
const TEAL_L := Color(0.12, 0.62, 0.66)
const INK := Color(0.12, 0.14, 0.16)
const MUTED := Color(0.38, 0.42, 0.45)
const BG := Color(0.97, 0.975, 0.97)
const CARD := Color(1, 1, 1)
const OK := Color(0.13, 0.6, 0.3)
const BAD := Color(0.82, 0.22, 0.2)
const WARM := Color(0.86, 0.52, 0.12)

static var _theme: Theme


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = load("res://assets/fonts/ui_font.tres")
	t.default_font_size = 30
	t.set_stylebox("panel", "PanelContainer", _sb(BG, 0))
	t.set_stylebox("panel", "Panel", _sb(BG, 0))
	var nb := _sb(TEAL, 14)
	nb.content_margin_left = 22
	nb.content_margin_right = 22
	nb.content_margin_top = 12
	nb.content_margin_bottom = 12
	var hb := nb.duplicate() as StyleBoxFlat
	hb.bg_color = TEAL_L
	hb.border_width_bottom = 4
	hb.border_color = Color(1, 0.75, 0.2)
	var pb := nb.duplicate() as StyleBoxFlat
	pb.bg_color = Color(0.03, 0.33, 0.37)
	var db := nb.duplicate() as StyleBoxFlat
	db.bg_color = Color(0.7, 0.74, 0.76)
	t.set_stylebox("normal", "Button", nb)
	t.set_stylebox("hover", "Button", hb)
	t.set_stylebox("pressed", "Button", pb)
	t.set_stylebox("hover_pressed", "Button", pb)
	t.set_stylebox("disabled", "Button", db)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(s, "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.95, 0.95, 0.95))
	t.set_color("font_color", "Label", INK)
	t.set_constant("separation", "VBoxContainer", 12)
	t.set_constant("separation", "HBoxContainer", 12)
	t.set_constant("h_separation", "GridContainer", 12)
	t.set_constant("v_separation", "GridContainer", 12)
	var le := _sb(Color.WHITE, 10)
	le.border_width_left = 2
	le.border_width_right = 2
	le.border_width_top = 2
	le.border_width_bottom = 2
	le.border_color = Color(0.7, 0.75, 0.78)
	le.content_margin_left = 14
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le)
	t.set_color("font_color", "LineEdit", INK)
	t.set_stylebox("panel", "PopupMenu", _sb(Color.WHITE, 8))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_stylebox("normal", "OptionButton", nb)
	t.set_stylebox("hover", "OptionButton", hb)
	t.set_stylebox("pressed", "OptionButton", pb)
	t.set_color("font_color", "OptionButton", Color.WHITE)
	t.set_color("font_hover_color", "OptionButton", Color.WHITE)
	var sbg := _sb(Color(0.85, 0.88, 0.9), 8)
	sbg.content_margin_left = 10
	sbg.content_margin_right = 10
	t.set_stylebox("scroll", "VScrollBar", sbg)
	t.set_stylebox("grabber", "VScrollBar", _sb(TEAL, 8))
	t.set_stylebox("grabber_highlight", "VScrollBar", _sb(TEAL_L, 8))
	t.set_stylebox("grabber_pressed", "VScrollBar", _sb(TEAL_L, 8))
	var pr_bg := _sb(Color(0.85, 0.88, 0.9), 10)
	var pr_fg := _sb(TEAL, 10)
	t.set_stylebox("background", "ProgressBar", pr_bg)
	t.set_stylebox("fill", "ProgressBar", pr_fg)
	t.set_color("font_color", "ProgressBar", INK)
	var sl := _sb(Color(0.8, 0.83, 0.86), 6)
	sl.content_margin_top = 6
	sl.content_margin_bottom = 6
	t.set_stylebox("slider", "HSlider", sl)
	t.set_stylebox("grabber_area", "HSlider", _sb(TEAL, 6))
	t.set_stylebox("grabber_area_highlight", "HSlider", _sb(TEAL_L, 6))
	_theme = t
	return t


static func _sb(c: Color, r: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.corner_radius_top_left = r
	s.corner_radius_top_right = r
	s.corner_radius_bottom_left = r
	s.corner_radius_bottom_right = r
	return s


static func card(c := CARD, r := 16, pad := 18) -> StyleBoxFlat:
	var s := _sb(c, r)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s


## 有邊距與背景的根容器
static func page(pad := 26, bg := BG) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _sb(bg, 0)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	p.add_theme_stylebox_override("panel", s)
	return p


static func vbox(parent: Node = null, sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	if parent:
		parent.add_child(v)
	return v


static func hbox(parent: Node = null, sep := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	if parent:
		parent.add_child(h)
	return h


static func label(parent: Node, text: String, size := 30, color := INK, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent:
		parent.add_child(l)
	return l


static func button(parent: Node, text: String, cb: Callable, size := 30, color := Color(-1, 0, 0)) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	if color.r >= 0.0:
		var s := (theme().get_stylebox("normal", "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
		s.bg_color = color
		b.add_theme_stylebox_override("normal", s)
	b.pressed.connect(cb)
	if parent:
		parent.add_child(b)
	return b


static func header(parent: Node, title: String, sub := "") -> void:
	var h := hbox(parent)
	var bar := ColorRect.new()
	bar.color = TEAL
	bar.custom_minimum_size = Vector2(10, 52)
	h.add_child(bar)
	var v := vbox(h, 2)
	label(v, title, 42, INK)
	if sub != "":
		label(v, sub, 24, MUTED)


static func spacer(parent: Node, expand := true) -> Control:
	var c := Control.new()
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(c)
	return c


static func scroll(parent: Node) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(s)
	return s


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
