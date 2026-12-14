"""第一次建立資料庫時寫入：單位設定、虛擬測試用範例帳號（與 VR 端內建的範例帳號相同）、範例學習紀錄。"""
import random

from . import passwords
from .schema import ROLES

# 範例帳號：網頁密碼 demo123、VR PIN 碼 1234（學習與測試用，管理網頁可一鍵清除）
DEMO_USERS = [
    ("demo_admin", "示範管理員", "admin", "示範"),
    ("demo_teacher", "林曉晴 護理師（示範講師）", "teacher", "示範"),
    ("demo_s1", "王建民（示範學員）", "student", "照服員訓練 A 班"),
    ("demo_s2", "黃美玲（示範學員）", "student", "照服員訓練 A 班"),
    ("demo_s3", "陳志豪（示範學員）", "student", "照服員訓練 B 班"),
    ("guest", "訪客", "guest", ""),
]
DEMO_ITEMS = [("quiz", "學科測驗 20 題", 20), ("practice", "洗手 步驟挑戰", 10), ("practice", "生命徵象測量 步驟挑戰", 10),
              ("media", "協助進食 影片測驗", 5), ("game", "知識投籃", 10), ("game", "眼動反應遊戲（平均 640 毫秒）", 12)]


def write_perms(db, uid, perms):
    db.exec("DELETE FROM sys_user_perm WHERE uid=%s", (uid,))
    db.exec_many("INSERT INTO sys_user_perm (uid, func, lvl) VALUES (%s,%s,%s)",
                 [(uid, f, int(l)) for f, l in perms.items()])


def seed_demo(db):
    pw = passwords.make("demo123")
    pin = passwords.make("1234")
    for uid, name, role, dept in DEMO_USERS:
        if db.value("SELECT COUNT(*) FROM sys_user WHERE uid=%s", (uid,)):
            continue
        db.exec("INSERT INTO sys_user (uid, name, pw_hash, pin_hash, role, dept, demo) VALUES (%s,%s,%s,%s,%s,%s,1)",
                (uid, name, pw if uid != "guest" else "", pin if uid != "guest" else "", role, dept))
        write_perms(db, uid, ROLES[role][1])
    rng = random.Random(2026)
    rows = []
    for uid in ("demo_s1", "demo_s2", "demo_s3"):
        for d in range(8):
            kind, item, total = rng.choice(DEMO_ITEMS)
            rows.append(("demo-%s-%d" % (uid, d), uid, "demo", item, rng.randint(total // 2, total), total,
                         "2026-12-%02d %02d:%02d:00" % (1 + d, 9 + rng.randint(0, 7), rng.randint(0, 59))))
    db.exec_many("INSERT IGNORE INTO vr_record (rid, uid, kind, item, score, total, at, device_id) "
                 "VALUES (%s,%s,%s,%s,%s,%s,%s,'demo')", rows)


def remove_demo(db):
    uids = [r["uid"] for r in db.rows("SELECT uid FROM sys_user WHERE demo=1")]
    for uid in uids:
        db.exec("DELETE FROM sys_user_perm WHERE uid=%s", (uid,))
        db.exec("DELETE FROM sys_session WHERE uid=%s", (uid,))
    db.exec("DELETE FROM vr_record WHERE kind='demo' OR device_id='demo'")
    db.exec("DELETE FROM sys_user WHERE demo=1")
    return len(uids)


def seed_all(db, first=False):
    if not db.value("SELECT COUNT(*) FROM sys_company"):
        db.exec("INSERT INTO sys_company (id, name) VALUES (1, '資料助秘長照研習中心（範例）')")
    if first:
        seed_demo(db)
