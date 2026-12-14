class_name MvPage
extends PanelContainer
## 公共空間 MV 螢幕旁的小面板：歌名清單（點了就播）、上一首／下一首。
## 也提供 add_list() 給一樓簡介區面板共用。

var screen_id := ""
var heading := "音樂 MV"


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 26))
	var v := Ui.vbox(self, 12)
	Ui.label(v, "♪ " + heading, 34, Ui.TEAL)
	Ui.label(v, "點歌名就在旁邊的大螢幕播放；播 MV 時背景輕音樂會先停。", 22, Ui.MUTED, true)
	add_list(v, screen_id, 26)
	Ui.spacer(v)
	Ui.label(v, App.CREDIT, 18, Ui.MUTED)


## 在 parent 裡放：每部影片一顆按鈕（兩欄）＋「◀ 上一部」「下一部 ▶」；目前播放的那顆會亮起
static func add_list(parent: Control, id: String, font := 24) -> void:
	var rooms = App.main.rooms
	var p: Dictionary = rooms.pub.get(id, {})
	if p.is_empty():
		return
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	parent.add_child(g)
	var btns: Array = []
	var names: Array = []
	for i in p.list.size():
		var it: Dictionary = p.list[i]
		var name := str(it.title).trim_prefix("♪ ") if str(it.title) != "" else "導覽影片"
		var b := Ui.button(g, "♪ " + name, rooms.pub_play.bind(id, i), font)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		btns.append(b)
		names.append(name)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	for it in [["◀ 上一部", -1], ["下一部 ▶", 1]]:
		var bb := Ui.button(h, it[0], rooms.pub_next.bind(id, it[1]), font)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 目前播放的那一部亮起（每半秒檢查）
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	parent.add_child(t)
	var last := [-2]
	t.timeout.connect(func():
		var idx := int(rooms.pub[id].idx)
		if idx == last[0]:
			return
		last[0] = idx
		for i in btns.size():
			btns[i].text = ("▶ 播放中：" if i == idx else "♪ ") + names[i])
