"""資料表定義（唯一來源）：建表 SQL 與欄位中文說明。

資料庫 zms_vrcenter：單位設定（單一公司）、使用者、功能權限、登入工作階段、VR 裝置、學習紀錄、操作紀錄。
"""

# 功能代號：VR 研習中心各空間與管理功能。等級 0 無、1 使用、2 維護
FUNCS = [
    ("TOUR", "參觀與語音導覽", "一樓各區、觀景台、音樂欣賞"),
    ("MEET", "會議室簡報", "1 看簡報；2 講師控制換頁與播放"),
    ("PRAC", "護理實作3D教室", "術科步驟學習與步驟挑戰"),
    ("MEDIA", "護理影音學習教室", "照護影片與影片測驗"),
    ("CINE", "電影播放室", "大銀幕影片"),
    ("QUIZ", "學科測驗區", "照服員學科題庫測驗"),
    ("GAME", "遊戲活動空間", "知識投籃、眼動反應遊戲"),
    ("LAB", "Quest Pro 感測實驗室", "表情、眨眼、眼動除錯"),
    ("REPT", "學員成績報表", "1 查看全部學員成績；2 匯出與刪除紀錄"),
    ("USER", "帳號與權限管理", "2 新增、修改帳號與權限"),
]
FUNC_NAMES = {f[0]: f[1] for f in FUNCS}
LEVEL_NAMES = {0: "無", 1: "使用", 2: "維護"}

# 角色範本（新增帳號時套用，之後可逐項調整）
ROLES = {
    "admin": ("管理員", {f[0]: 2 for f in FUNCS}),
    "teacher": ("講師", {"TOUR": 1, "MEET": 2, "PRAC": 1, "MEDIA": 1, "CINE": 1, "QUIZ": 1, "GAME": 1, "LAB": 1,
                         "REPT": 1, "USER": 0}),
    "student": ("學員", {"TOUR": 1, "MEET": 1, "PRAC": 1, "MEDIA": 1, "CINE": 1, "QUIZ": 1, "GAME": 1, "LAB": 1,
                         "REPT": 0, "USER": 0}),
    "guest": ("訪客", {"TOUR": 1, "MEET": 1, "PRAC": 0, "MEDIA": 0, "CINE": 1, "QUIZ": 0, "GAME": 1, "LAB": 0,
                       "REPT": 0, "USER": 0}),
}

# (表名, 中文名稱, [(欄位, SQL 型別與屬性, 中文說明)], 其他限制)
TABLES = [
    ("sys_meta", "系統參數", [
        ("k", "VARCHAR(40) NOT NULL PRIMARY KEY", "參數代號"),
        ("v", "TEXT", "參數值")], []),
    ("sys_company", "單位設定（單一公司／機構）", [
        ("id", "INT NOT NULL PRIMARY KEY", "固定 1"),
        ("name", "VARCHAR(120) NOT NULL DEFAULT ''", "機構名稱（VR 裡入口與報表顯示）"),
        ("phone", "VARCHAR(40) NOT NULL DEFAULT ''", "電話"),
        ("address", "VARCHAR(200) NOT NULL DEFAULT ''", "地址"),
        ("contact", "VARCHAR(60) NOT NULL DEFAULT ''", "聯絡人"),
        ("show_users", "TINYINT NOT NULL DEFAULT 1", "VR 登入時顯示帳號清單（點名字＋輸入 PIN 碼）"),
        ("pass_score", "INT NOT NULL DEFAULT 60", "及格分數（成績報表標示）")], []),
    ("sys_user", "使用者", [
        ("uid", "VARCHAR(30) NOT NULL PRIMARY KEY", "帳號"),
        ("name", "VARCHAR(60) NOT NULL", "姓名"),
        ("pw_hash", "VARCHAR(200) NOT NULL", "密碼雜湊（PBKDF2；管理網頁登入用）"),
        ("pin_hash", "VARCHAR(200) NOT NULL DEFAULT ''", "VR 登入 PIN 碼雜湊（4～6 位數字，VR 裡用數字鍵盤輸入）"),
        ("role", "VARCHAR(20) NOT NULL DEFAULT 'student'", "角色範本"),
        ("dept", "VARCHAR(40) NOT NULL DEFAULT ''", "班別／單位"),
        ("active", "TINYINT NOT NULL DEFAULT 1", "啟用"),
        ("demo", "TINYINT NOT NULL DEFAULT 0", "虛擬範例帳號（可一鍵清除）"),
        ("last_login", "DATETIME NULL", "最近登入"),
        ("created_at", "DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP", "建立時間")], []),
    ("sys_user_perm", "使用者功能權限", [
        ("uid", "VARCHAR(30) NOT NULL", "帳號"),
        ("func", "VARCHAR(10) NOT NULL", "功能代號"),
        ("lvl", "TINYINT NOT NULL DEFAULT 0", "等級 0 無、1 使用、2 維護")], ["PRIMARY KEY (uid, func)"]),
    ("sys_session", "登入工作階段", [
        ("token", "VARCHAR(64) NOT NULL PRIMARY KEY", "權杖"),
        ("uid", "VARCHAR(30) NOT NULL", "帳號"),
        ("device_id", "VARCHAR(64) NOT NULL DEFAULT ''", "裝置"),
        ("created_at", "DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP", "登入時間"),
        ("last_seen", "DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP", "最近使用")], ["KEY ix_uid (uid)"]),
    ("vr_device", "VR 裝置", [
        ("device_id", "VARCHAR(64) NOT NULL PRIMARY KEY", "裝置代號（程式第一次開啟時產生）"),
        ("name", "VARCHAR(80) NOT NULL DEFAULT ''", "裝置名稱（可改，例如 Quest Pro 1 號機）"),
        ("platform", "VARCHAR(40) NOT NULL DEFAULT ''", "平台（Quest／Windows…）"),
        ("version", "VARCHAR(20) NOT NULL DEFAULT ''", "程式版本"),
        ("ip", "VARCHAR(45) NOT NULL DEFAULT ''", "最近連線位址"),
        ("uid", "VARCHAR(30) NOT NULL DEFAULT ''", "最近登入帳號"),
        ("allowed", "TINYINT NOT NULL DEFAULT 1", "允許連線"),
        ("last_seen", "DATETIME NULL", "最近連線")], []),
    ("vr_record", "學習紀錄", [
        ("id", "BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY", "流水號"),
        ("rid", "VARCHAR(48) NOT NULL", "紀錄代號（VR 端產生，重送不會重複）"),
        ("uid", "VARCHAR(30) NOT NULL", "帳號"),
        ("kind", "VARCHAR(20) NOT NULL", "類別（quiz 學科、practice 實作、media 影音、game 遊戲、demo 範例）"),
        ("item", "VARCHAR(120) NOT NULL", "項目"),
        ("score", "INT NOT NULL DEFAULT 0", "得分"),
        ("total", "INT NOT NULL DEFAULT 0", "滿分"),
        ("at", "DATETIME NOT NULL", "完成時間"),
        ("device_id", "VARCHAR(64) NOT NULL DEFAULT ''", "裝置"),
        ("created_at", "DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP", "上傳時間")],
     ["UNIQUE KEY ux_rid (rid)", "KEY ix_uid_at (uid, at)"]),
    ("sys_audit_log", "操作紀錄", [
        ("id", "BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY", "流水號"),
        ("at", "DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP", "時間"),
        ("uid", "VARCHAR(30) NOT NULL DEFAULT ''", "使用者"),
        ("action", "VARCHAR(30) NOT NULL", "動作"),
        ("target", "VARCHAR(80) NOT NULL DEFAULT ''", "對象"),
        ("detail", "TEXT", "內容")], ["KEY ix_at (at)"]),
]


def ddl():
    out = []
    for name, _cn, cols, extra in TABLES:
        body = ",\n  ".join(["`%s` %s" % (c, t) for c, t, _ in cols] + list(extra))
        out.append("CREATE TABLE IF NOT EXISTS `%s` (\n  %s\n) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4" % (name, body))
    return out
