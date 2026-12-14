class_name IntroPage
extends PanelContainer
## 學習中心簡介區：中心介紹、各樓層導覽（點一下就到）、開始語音導覽。


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 30))
	var v := Ui.vbox(self, 14)
	Ui.header(v, "VR研習學習中心", "長期照顧服務人員的 3D 學習空間")
	Ui.label(v, "位在半山腰的三層樓學習中心，風景宜人。戴上 Meta Quest Pro，就能走進不同教室：護理實作、影音學習、電影欣賞、學科測驗，還有遊戲與眼動表情實驗室。", 27, Ui.INK, true)
	var t := Ui.button(v, "▶  開始語音導覽（第一次來請按這裡）", func(): App.main.start_tour(), 32, Ui.WARM)
	t.custom_minimum_size.y = 76
	# 大螢幕：導覽影片＋音樂 MV 切換
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 10)
	v.add_child(mh)
	Ui.label(mh, "大螢幕：", 26, Ui.INK)
	for it in [["◀ 上一部", -1], ["下一部 ▶", 1], ["導覽影片", 0]]:
		var bb := Ui.button(mh, it[0], func(): App.main.rooms.intro_next(it[1]), 24)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for f in 3:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Ui.card(Ui.CARD, 14, 14))
		v.add_child(card)
		var cv := Ui.vbox(card, 8)
		Ui.label(cv, Lay.FLOORS[f], 30, Ui.TEAL)
		var g := GridContainer.new()
		g.columns = 2
		cv.add_child(g)
		for id in Lay.SPOTS:
			var s: Dictionary = Lay.SPOTS[id]
			if int(s.floor) != f or id == "outside":
				continue
			var b := Ui.button(g, s.name, App.main.go_spot.bind(id), 26)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.spacer(v)
	Ui.label(v, App.CREDIT + "　版本 " + App.APP_VERSION, 20, Ui.MUTED)
