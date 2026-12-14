class_name PortalPage
extends PanelContainer
## 學習資源入口：帳號登入（含虛擬測試帳號）、過去開發的學習單元、學習紀錄、帳號管理（管理員）。

const UNITS := [
	{"name": "照顧服務員學科測驗", "desc": "897 題內建題庫＋解說，VR 裡在二樓學科測驗區作答。", "spot": "quiz", "url": "https://achir1015.github.io/zms-care-quiz/app/"},
	{"name": "長照服務員技術士 CAI", "desc": "術科 7 項＋洗手，二樓護理實作3D教室練步驟、影音教室看寫實影片。", "spot": "practice", "url": "https://achir1015.github.io/zms-skillcai/"},
	{"name": "照服員稽核動漫 CAI", "desc": "17 項稽核改編故事影片＋單元簡報七語配音。", "spot": "media", "url": "https://achir1015.github.io/zms-auditcai/"},
	{"name": "照服員技術稽核查詢", "desc": "17 單元簡報與稽核表查詢網站。", "spot": "", "url": "https://achir1015.github.io/caregiver-skills-audit/"},
	{"name": "家庭相簿影音編輯", "desc": "家庭影音後製：相片影片剪輯、字幕與配樂。", "spot": "cinema", "url": "https://achir1015.github.io/zms-family-album/"},
	{"name": "資料助秘 FTP 伺服器", "desc": "研習資料分享與上傳（電腦版）。", "spot": "", "url": "https://achir1015.github.io/zms-ftp/"},
	{"name": "Windows 11 學習 CAI", "desc": "虛擬 Windows 11 模擬器＋52 課。", "spot": "", "url": "https://achir1015.github.io/zms-win11cai/"},
	{"name": "Excel 學習 CAI", "desc": "虛擬 Excel＋58 課。", "spot": "", "url": "https://achir1015.github.io/zms-excelcai/"},
]

var _body: VBoxContainer
var _who: Label
var _tab := "units"


func _ready() -> void:
	add_theme_stylebox_override("panel", Ui.card(Ui.BG, 0, 24))
	var v := Ui.vbox(self, 12)
	Ui.header(v, "學習資源入口", "帳號、學習單元、學習紀錄")
	_who = Ui.label(v, "", 26, Ui.TEAL)
	var tabs := Ui.hbox(v, 8)
	for t in [["units", "學習單元"], ["account", "帳號登入"], ["records", "學習紀錄"], ["admin", "帳號管理"]]:
		Ui.button(tabs, t[1], _show.bind(t[0]), 26).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := Ui.scroll(v)
	_body = Ui.vbox(sc, 10)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_show.call_deferred("units")
	Net.status_changed.connect(func(): if _tab == "account": _show("account"))
	Net.users_loaded.connect(func(_l): if _tab == "account" and _mode == "": _show("account"))
	App.user_changed.connect(func(): _who.text = "目前使用者：%s（%s）" % [App.user_name(), App.role_name()])


func _show(tab: String) -> void:
	if tab != "account":
		_mode = ""
	_msg = null
	_tab = tab
	_who.text = "目前使用者：%s（%s）" % [App.user_name(), App.role_name()]
	Ui.clear(_body)
	match tab:
		"units": _units()
		"account": _account()
		"records": _records()
		"admin": _admin()


func _card() -> VBoxContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Ui.card(Ui.CARD, 12, 14))
	_body.add_child(c)
	return Ui.vbox(c, 6)


func _units() -> void:
	for u in UNITS:
		var c := _card()
		Ui.label(c, u.name, 30, Ui.INK)
		Ui.label(c, u.desc, 22, Ui.MUTED, true)
		var h := Ui.hbox(c, 10)
		if str(u.spot) != "":
			Ui.button(h, "在 VR 中學習（%s）" % Lay.SPOTS[u.spot].name, App.main.go_spot.bind(u.spot), 22)
		Ui.button(h, "開啟線上版", func(): OS.shell_open(u.url), 22, Color(0.3, 0.38, 0.45))


func _account() -> void:
	# ---- 管理伺服器連線
	var c0 := _card()
	Ui.label(c0, Net.status_text(), 24, Ui.TEAL if Net.is_online() else Ui.MUTED, true)
	var h0 := Ui.hbox(c0, 10)
	Ui.button(h0, "重新搜尋伺服器", func(): _mode = ""; Net.search(), 22)
	Ui.button(h0, "手動輸入位址", func(): _mode = "ip"; _show("account"), 22, Color(0.3, 0.38, 0.45))
	if Net.is_online():
		Ui.button(h0, "改用單機模式", func(): Net.forget(); _show("account"), 22, Color(0.45, 0.48, 0.5))
	if App.settings.user != "guest":
		var c1 := _card()
		Ui.label(c1, "目前登入：%s（%s）%s" % [App.user_name(), App.role_name(), "・伺服器帳號" if App.server_user() else "・本機帳號"], 26, Ui.INK, true)
		Ui.button(c1, "登出（改回訪客）", func(): Net.logout(); _show("account"), 24, Color(0.45, 0.48, 0.5))
	if _mode == "ip":
		var ck := _card()
		var k := Keypad.make(ck, "輸入管理伺服器電腦的位址（電腦管理視窗「總覽」上有寫，例如 192.168.1.20）", false, true, 21)
		k.set_value(str(App.settings.get("server_url", "")).replace("http://", "").split(":")[0])
		k.submitted.connect(func(v): _mode = ""; Net.connect_to(v); _show("account"))
		k.cancelled.connect(func(): _mode = ""; _show("account"))
		return
	if _mode.begins_with("pin:"):
		var uid := _mode.substr(4)
		var who := uid
		for u in Net.server_users:
			if str(u.uid) == uid:
				who = str(u.name)
		var ck := _card()
		var k := Keypad.make(ck, "%s　請輸入 VR PIN 碼" % who, true, false, 6)
		_msg = Ui.label(ck, "", 24, Ui.BAD, true)
		k.submitted.connect(func(v): _do_login(uid, v))
		k.cancelled.connect(func(): _mode = ""; _show("account"))
		return
	if Net.is_online():
		var c := _card()
		Ui.label(c, "點自己的名字登入（%s）" % Net.company, 26, Ui.INK, true)
		if Net.server_users.is_empty():
			Ui.label(c, "伺服器沒有提供帳號清單（管理員可在「單位設定」開啟）。", 22, Ui.MUTED, true)
		var dept := "-"
		for u in Net.server_users:
			if str(u.dept) != dept:
				dept = str(u.dept)
				if dept != "":
					Ui.label(c, dept, 22, Ui.TEAL)
			var b := Ui.button(c, "%s　—　%s" % [u.name, u.role_name], _pick_user.bind(str(u.uid)), 24, Color(0.25, 0.4, 0.45))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	else:
		var c := _card()
		Ui.label(c, "虛擬測試帳號（單機模式，點一下直接登入）", 26, Ui.INK, true)
		for d in App.DEMO_USERS:
			var b := Ui.button(c, "%s　—　%s" % [d.name, App.role_name(d.role)], _login_demo.bind(d.id), 24, Color(0.25, 0.4, 0.45))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var c2 := _card()
	Ui.label(c2, "%s 的功能權限" % App.user_name(), 26)
	var g := GridContainer.new()
	g.columns = 2
	c2.add_child(g)
	for f in App.FUNC_NAMES:
		var lv := App.level(f)
		Ui.label(g, "%s：%s" % [App.FUNC_NAMES[f], ["無", "使用", "維護"][clampi(lv, 0, 2)]], 21, Ui.INK if lv > 0 else Ui.MUTED)
	Ui.label(c2, "單機模式依角色套用；用伺服器帳號登入後，以管理員在電腦上設定的權限為準。", 20, Ui.MUTED, true)


var _mode := ""          # ""、ip 輸入位址、pin:<帳號> 輸入 PIN 碼
var _msg: Label


func _pick_user(uid: String) -> void:
	if uid == "guest":
		_do_login(uid, "")
		return
	_mode = "pin:" + uid
	_show("account")


func _do_login(uid: String, pin: String) -> void:
	if _msg:
		_msg.text = "登入中…"
	var err: String = await Net.login_pin(uid, pin)
	if err != "":
		Snd.play("fail")
		if _msg:
			_msg.text = err
		return
	Snd.play("success")
	_mode = ""
	_show("account")


func _login_demo(id: String) -> void:
	App.login(id, str(App.users[id].get("pw", "")))
	Snd.play("success")
	_show("account")


func _records() -> void:
	var local := App.my_records()
	var pend := Net.pending_count()
	if Net.is_online() and App.server_user():
		var c0 := _card()
		Ui.label(c0, "讀取伺服器上的學習紀錄…", 24, Ui.MUTED)
		_server_records.call_deferred()
		return
	if App.can("TEACH"):
		var c := _card()
		Ui.label(c, "學員成績總覽（本機紀錄）", 28)
		var by := {}
		for r in App.records:
			by[r.user] = by.get(r.user, []) + [r]
		if by.is_empty():
			Ui.label(c, "還沒有紀錄。可到「帳號管理」產生範例紀錄。", 22, Ui.MUTED, true)
		for uid in by:
			var rs: Array = by[uid]
			var sum := 0.0
			for r in rs:
				sum += float(r.score) / maxf(float(r.total), 1.0)
			var nm := str(App.users.get(uid, {}).get("name", uid))
			Ui.label(c, "%s：%d 筆，平均 %d 分" % [nm, rs.size(), int(sum / rs.size() * 100.0)], 24, Ui.INK, true)
	_list_records("我的學習紀錄（本機 %d 筆%s）" % [local.size(), "，%d 筆等連上伺服器補傳" % pend if pend > 0 else ""], local)


func _list_records(title: String, rs: Array) -> void:
	var c2 := _card()
	Ui.label(c2, title, 28, Ui.INK, true)
	if rs.is_empty():
		Ui.label(c2, "完成測驗、實作或遊戲後，成績會記在這裡。", 22, Ui.MUTED, true)
	for i in range(rs.size() - 1, maxi(-1, rs.size() - 31), -1):
		var r: Dictionary = rs[i]
		var mark := "" if r.get("synced", true) else "　（待上傳）"
		Ui.label(c2, "%s　%s　%d／%d%s" % [str(r.at).substr(5, 11), r.item, int(r.score), int(r.total), mark], 22, Ui.INK, true)


func _server_records() -> void:
	Net.flush()
	var mine: Dictionary = await Net.fetch_records(str(App.settings.user))
	var rep: Dictionary = {}
	if App.can("TEACH"):
		rep = await Net.fetch_report()
	if _tab != "records":
		return
	Ui.clear(_body)
	if rep.get("ok", false):
		var c := _card()
		var ps := int(rep.data.get("pass_score", 60))
		Ui.label(c, "學員成績總覽（伺服器，及格 %d%%）" % ps, 28)
		for x in rep.data.get("rows", []):
			if int(x.n) == 0:
				continue
			Ui.label(c, "%s　%s：%d 筆，平均 %d%%，及格 %d 筆" % [x.dept, x.name, int(x.n), int(x.avg), int(x.passed)], 23,
				Ui.INK if int(x.avg) >= ps else Ui.BAD, true)
	if not mine.get("ok", false):
		Ui.label(_card(), "讀取失敗：" + str(mine.get("error", "")), 22, Ui.BAD, true)
		return
	var rs: Array = mine.data.get("records", [])
	rs.reverse()                  # 伺服器回傳新到舊 → 轉成舊到新，跟本機一樣由新往下列
	_list_records("我的學習紀錄（伺服器 %d 筆）" % rs.size(), rs)


func _admin() -> void:
	if Net.is_online() and App.server_user():
		var c := _card()
		Ui.label(c, "帳號與權限請在電腦上管理", 28)
		Ui.label(c, "電腦開啟「資料助秘VR管理伺服器」，或用瀏覽器開 %s 登入管理網頁：新增學員、設定 PIN 碼、調整各教室權限、匯出成績。" % Net.server_url, 23, Ui.INK, true)
		if App.can("ADMIN"):
			Ui.button(c, "在電腦瀏覽器開啟管理網頁", func(): OS.shell_open(Net.server_url), 24)
		return
	if not App.can("ADMIN"):
		var c := _card()
		Ui.label(c, "只有管理員可以管理帳號。可在「帳號登入」用「示範管理員」登入試用。", 24, Ui.MUTED, true)
		return
	var c := _card()
	Ui.label(c, "帳號清單（%d）" % App.users.size(), 28)
	for id in App.users:
		var u: Dictionary = App.users[id]
		Ui.label(c, "%s　%s　%s%s" % [id, u.name, App.role_name(u.role), "（範例）" if u.get("demo", false) else ""], 22, Ui.INK, true)
	var c2 := _card()
	Ui.label(c2, "快速新增學員帳號", 28)
	var h := Ui.hbox(c2)
	var id_e := LineEdit.new()
	id_e.placeholder_text = "帳號"
	id_e.custom_minimum_size = Vector2(220, 50)
	h.add_child(id_e)
	var nm_e := LineEdit.new()
	nm_e.placeholder_text = "姓名"
	nm_e.custom_minimum_size = Vector2(260, 50)
	h.add_child(nm_e)
	var role := OptionButton.new()
	for r in ["student", "teacher", "admin", "guest"]:
		role.add_item(App.role_name(r))
		role.set_item_metadata(role.item_count - 1, r)
	h.add_child(role)
	var msg := Ui.label(c2, "新帳號預設密碼 1234（VR 裡不方便打字，帳號可用電腦管理伺服器建立）", 20, Ui.MUTED, true)
	Ui.button(c2, "新增", func():
		var err := App.add_user(id_e.text, nm_e.text if nm_e.text != "" else id_e.text, str(role.get_item_metadata(role.selected)), "1234")
		msg.text = err if err != "" else "已新增 " + id_e.text
		if err == "":
			_show.call_deferred("admin"), 24)
	Ui.button(c2, "產生範例學習紀錄（虛擬測試用）", func(): App.seed_demo_records(); _show("records"), 24, Ui.WARM)
