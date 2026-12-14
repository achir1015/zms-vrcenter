class_name MeetingPage
extends PanelContainer
## 會議室：在大螢幕放簡報（學習中心介紹＋技術士 8 單元重點），講師可以切換頁面或播放單元影片。

var slides: Array = []
var idx := 0
var _info: Label


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 24))
	_make_slides()
	var v := Ui.vbox(self, 14)
	Ui.header(v, "會議簡報", "控制會議室大螢幕")
	_info = Ui.label(v, "", 26, Ui.INK, true)
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var h := Ui.hbox(v)
	Ui.button(h, "◀ 上一頁", func(): _go(idx - 1), 30).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.button(h, "下一頁 ▶", func(): _go(idx + 1), 30).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h2 := Ui.hbox(v)
	Ui.button(h2, "播放本單元影片", _play_video, 26, Ui.WARM).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Ui.button(h2, "回到第一頁", func(): _go(0), 26).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_go.call_deferred(0)


func _make_slides() -> void:
	slides.append({"t": "歡迎來到 VR研習學習中心", "b": "• 一樓：會議室、休息空間、學習中心簡介、音樂欣賞、觀景台\n• 二樓：護理實作3D教室、護理影音學習教室、電影播放室、學科測驗區\n• 三樓：遊戲活動空間、Quest Pro 感測實驗室\n\n本次研習：長期照顧服務員技術士術科重點", "v": ""})
	var units: Array = App.main.skill_units
	for u in units:
		var b := "情境：%s\n\n任務：%s\n\n用物：%s\n\n測試時間：%s" % [u.situation, u.task, u.supplies, u.time]
		if str(u.situation) == "":
			b = str(u.summary)
		slides.append({"t": "單元 %s　%s" % [u.id, u.title], "b": b, "v": u.video})


func _go(i: int) -> void:
	idx = clampi(i, 0, slides.size() - 1)
	var s: Dictionary = slides[idx]
	var scr: VideoScreen = App.main.rooms.screens.get("meeting_screen")
	if scr:
		scr.show_slide(s.t, s.b, "第 %d／%d 頁　　%s" % [idx + 1, slides.size(), App.SHORT_NAME])
	_info.text = "第 %d／%d 頁\n%s" % [idx + 1, slides.size(), s.t]


func _play_video() -> void:
	var s: Dictionary = slides[idx]
	var scr: VideoScreen = App.main.rooms.screens.get("meeting_screen")
	if scr and str(s.v) != "":
		scr.play(s.v, s.t)
