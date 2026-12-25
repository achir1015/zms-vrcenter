extends Node
## 全域：版本、設定、使用者（帳號／權限）、學習紀錄、測試參數。
## 資料先存在本機 user://；之後可同步到「資料助秘VR管理伺服器」（MariaDB）。

const APP_VERSION := "0.2.3"
const APP_NAME := "資料助秘VR研習學習中心"
const SHORT_NAME := "VR研習中心"
const CREDIT := "開發：吳玉柱 先生 與 Claude AI Opus 5.5"

## 權限：VIEW 參觀、LEARN 上課與測驗、TEACH 講師（控制會議室／影片、看學員成績）、ADMIN 帳號管理
const ROLES := {
	"admin": {"name": "管理員", "perms": ["VIEW", "LEARN", "TEACH", "ADMIN"]},
	"teacher": {"name": "講師", "perms": ["VIEW", "LEARN", "TEACH"]},
	"student": {"name": "學員", "perms": ["VIEW", "LEARN"]},
	"guest": {"name": "訪客", "perms": ["VIEW"]},
}

## 功能權限（與管理伺服器相同）：等級 0 無、1 使用、2 維護。單機模式依角色套用；連上伺服器後以伺服器設定為準
const FUNC_NAMES := {"TOUR": "參觀與語音導覽", "MEET": "會議室簡報", "PRAC": "護理實作3D教室", "MEDIA": "護理影音學習教室",
	"CINE": "電影播放室", "QUIZ": "學科測驗區", "GAME": "遊戲活動空間", "LAB": "Quest Pro 感測實驗室",
	"REPT": "學員成績報表", "USER": "帳號與權限管理"}
const ROLE_FUNCS := {
	"admin": {"TOUR": 2, "MEET": 2, "PRAC": 2, "MEDIA": 2, "CINE": 2, "QUIZ": 2, "GAME": 2, "LAB": 2, "REPT": 2, "USER": 2},
	"teacher": {"TOUR": 1, "MEET": 2, "PRAC": 1, "MEDIA": 1, "CINE": 1, "QUIZ": 1, "GAME": 1, "LAB": 1, "REPT": 1, "USER": 0},
	"student": {"TOUR": 1, "MEET": 1, "PRAC": 1, "MEDIA": 1, "CINE": 1, "QUIZ": 1, "GAME": 1, "LAB": 1, "REPT": 0, "USER": 0},
	"guest": {"TOUR": 1, "MEET": 1, "PRAC": 0, "MEDIA": 0, "CINE": 1, "QUIZ": 0, "GAME": 1, "LAB": 0, "REPT": 0, "USER": 0},
}
## 舊權限名稱 → 功能與等級
const PERM_MAP := {"VIEW": ["TOUR", 1], "LEARN": ["QUIZ", 1], "TEACH": ["REPT", 1], "ADMIN": ["USER", 2]}

signal user_changed

## 虛擬測試用範例帳號（學習與測試用，密碼都是 demo123）
const DEMO_USERS := [
	{"id": "demo_admin", "name": "示範管理員", "role": "admin", "pw": "demo123"},
	{"id": "demo_teacher", "name": "林曉晴 護理師（示範講師）", "role": "teacher", "pw": "demo123"},
	{"id": "demo_s1", "name": "王建民（示範學員）", "role": "student", "pw": "demo123"},
	{"id": "demo_s2", "name": "黃美玲（示範學員）", "role": "student", "pw": "demo123"},
	{"id": "guest", "name": "訪客", "role": "guest", "pw": ""},
]

const DEFAULTS := {
	"volume": 0.8,
	"music_volume": 0.5,
	"bgm_on": true,               # 公共空間背景輕音樂
	"bgm_volume": 0.35,
	"share_on": true,             # 允許把 VR 畫面分享給管理電腦觀看
	"share_v2": false,            # 已套用 Quest 省電分享（舊版曾預設關閉分享）
	"voice_on": true,
	"subtitles": true,
	"tutorial_done": false,
	"gaze_click": true,          # Quest Pro 眼控點選（看著按鈕停留就點）
	"dwell": 1.2,
	"snap_turn": 30.0,
	"move_speed": 2.2,
	"comfort_vignette": true,
	"sim_face": false,            # 沒有頭戴裝置時用模擬資料測試眼動／表情
	"quality": "high",
	"user": "guest",
	"device_id": "",
	"server_url": "",             # 管理伺服器位址（自動找到或手動輸入）
	"token": "",
	"token_uid": "",
}

var settings := DEFAULTS.duplicate(true)
var users := {}                  # id -> {name, role, pw}
var records := []                # 學習紀錄 [{user, kind, item, score, total, at}]
var test_mode := false
var args := {}
var xr := false                  # 是否在 VR 頭戴裝置中
var main: Node                   # 主場景（main.gd），面板用來呼叫 go_spot 等


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var argv := Array(OS.get_cmdline_user_args())
	# Quest 除錯：adb push 到 /sdcard/Android/data/<套件>/files/args.txt（每行一個 --參數）
	if OS.get_name() == "Android":
		var fa := FileAccess.open("/sdcard/Android/data/com.achir.zmsvrcenter/files/args.txt", FileAccess.READ)
		if fa:
			for line in fa.get_as_text().split("\n"):
				if line.strip_edges() != "":
					argv.append(line.strip_edges())
			print("DIAG args.txt ", argv)
	for a: String in argv:
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	test_mode = args.has("test")
	_load()
	if test_mode:
		settings = DEFAULTS.duplicate(true)
		settings.tutorial_done = true
		settings.sim_face = args.has("sim-face")
		if args.has("user"):
			settings.user = args.user
	for u in DEMO_USERS:
		if not users.has(u.id):
			users[u.id] = {"name": u.name, "role": u.role, "pw": u.pw, "demo": true}


static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or OS.get_name() in ["iOS", "Android"]


func arg(key: String, def := "") -> String:
	return str(args.get(key, def))


# ---------- 使用者與權限 ----------

func user() -> Dictionary:
	return users.get(settings.user, users.get("guest", {"name": "訪客", "role": "guest"}))


func user_name() -> String:
	return str(user().get("name", "訪客"))


func role_name(role: String = "") -> String:
	if role == "":
		role = str(user().get("role", "guest"))
	return str(ROLES.get(role, ROLES.guest).name)


## 權限檢查：can("TEACH")（舊名稱）或 can("PRAC")、can("USER", 2)
func can(perm: String, need := 1) -> bool:
	if PERM_MAP.has(perm):
		need = PERM_MAP[perm][1]
		perm = PERM_MAP[perm][0]
	return level(perm) >= need


func level(func_code: String) -> int:
	var u := user()
	if u.get("server", false) and typeof(u.get("perms")) == TYPE_DICTIONARY:
		return int(u.perms.get(func_code, 0))
	return int(ROLE_FUNCS.get(str(u.get("role", "guest")), ROLE_FUNCS.guest).get(func_code, 0))


## 是否用伺服器帳號登入（權限由管理員設定，VR 裡會鎖住沒有權限的教室）
func server_user() -> bool:
	return bool(user().get("server", false))


func set_user(id: String) -> void:
	settings.user = id
	save()
	user_changed.emit()


func perms_changed() -> void:
	save()
	user_changed.emit()


func login(id: String, pw: String) -> bool:
	if not users.has(id):
		return false
	if str(users[id].get("pw", "")) != pw:
		return false
	set_user(id)
	return true


func add_user(id: String, uname: String, role: String, pw: String) -> String:
	if not can("ADMIN"):
		return "只有管理員可以新增帳號"
	id = id.strip_edges()
	if id == "" or users.has(id):
		return "帳號已存在或空白"
	users[id] = {"name": uname, "role": role, "pw": pw}
	save()
	return ""


# ---------- 學習紀錄 ----------

func record(kind: String, item: String, score: int, total: int) -> void:
	records.append({"user": settings.user, "kind": kind, "item": item, "score": score, "total": total,
		"at": Time.get_datetime_string_from_system(false, true), "synced": false,
		"rid": "%s-%d-%d" % [str(settings.get("device_id", "dev")).substr(0, 24), int(Time.get_unix_time_from_system() * 1000.0), randi() % 1000000]})
	save()
	if has_node("/root/Net"):
		get_node("/root/Net").flush()


func my_records(uid: String = "") -> Array:
	if uid == "":
		uid = settings.user
	return records.filter(func(r): return r.user == uid)


## 範例學習紀錄（給講師／管理員看成績報表用）
func seed_demo_records() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var items := ["學科測驗 20 題", "洗手 7 步驟實作", "生命徵象測量實作", "知識投籃", "眼動反應遊戲"]
	for uid in ["demo_s1", "demo_s2"]:
		for d in 6:
			var it: String = items[rng.randi() % items.size()]
			var total := 20 if it.begins_with("學科") else 10
			records.append({"user": uid, "kind": "demo", "item": it, "score": rng.randi_range(int(total * 0.5), total),
				"total": total, "at": "2026-12-%02d 10:%02d" % [1 + d * 2, rng.randi() % 60]})
	save()


# ---------- 存讀 ----------

func _load() -> void:
	var d = _read_json("user://settings.json")
	if typeof(d) == TYPE_DICTIONARY:
		for k in d:
			if settings.has(k):
				settings[k] = d[k]
	# Quest 改用省電分享（面板畫面＋位置圖）後不再當機 → 舊版預設關閉的分享重新打開一次
	if is_mobile() and not settings.share_v2:
		settings.share_on = true
		settings.share_v2 = true
	var u = _read_json("user://users.json")
	if typeof(u) == TYPE_DICTIONARY:
		users = u
	var r = _read_json("user://records.json")
	if typeof(r) == TYPE_ARRAY:
		records = r


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func save() -> void:
	if test_mode:
		return
	_write("user://settings.json", settings)
	_write("user://users.json", users)
	_write("user://records.json", records)


func _write(path: String, data: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
