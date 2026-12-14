"""區網 HTTP 伺服器：VR 端 API（/api/…）與管理網頁（/）。

* 聽 0.0.0.0:47931，Quest 從同一個區網連進來（第一次開啟時 Windows 防火牆會詢問，請按「允許」）。
* VR 端與網頁用帳號登入取得權杖（標頭 X-Token）。
* 開伺服器的這台電腦本人：管理視窗網址帶 ?k=金鑰（每次啟動不同），只接受 127.0.0.1 來的連線，視為本機管理員。
* UDP 47932：VR 端廣播「ZMSVR?」自動找伺服器，不用手動輸入 IP。
"""
import json
import mimetypes
import os
import secrets
import socket
import threading
import traceback
from datetime import date, datetime
from decimal import Decimal
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

from . import APP_NAME, APP_VERSION, CREDIT
from .core import BizError, Core
from .database import DB
from .dbserver import LocalDatabaseServer
from .share import HUB
from . import tunnel as tunmod
from .settings import Settings, resource_dir

mimetypes.add_type("application/manifest+json", ".webmanifest")
KEY = os.environ.get("VRS_KEY") or secrets.token_urlsafe(18)
DISCOVERY_PORT = 47932
# 外出觀看：Cloudflare 通道（Mac／手機／線上版經 HTTPS 連進來看 VR 畫面）
TUN = {"t": None, "state": "off", "url": "", "error": "", "progress": 0.0}
FAILS = {}                     # 登入失敗次數（依來源 IP），防止從網路猜密碼
STATE = {"st": None, "db": None, "core": None, "dbsrv": None, "ready": False, "error": "", "started": datetime.now()}


def web_dir():
    return os.path.join(resource_dir(), "web")


def _json_default(o):
    if isinstance(o, (datetime, date)):
        return o.strftime("%Y-%m-%d %H:%M:%S") if isinstance(o, datetime) else o.isoformat()
    if isinstance(o, Decimal):
        return int(o) if o == int(o) else float(o)
    if isinstance(o, bytes):
        return o.decode("utf-8", "replace")
    return str(o)


def lan_ips():
    ips = []
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))                  # 不會真的送出封包，只是讓系統選出對外網卡
        ips.append(s.getsockname()[0])
        s.close()
    except OSError:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ip = info[4][0]
            if ip not in ips and not ip.startswith("127."):
                ips.append(ip)
    except OSError:
        pass
    return ips


def hello():
    core = STATE["core"]
    comp = core.company() if STATE["ready"] else {}
    st = STATE["st"]
    return {"app": APP_NAME, "server": "zms-vrcenter", "version": APP_VERSION, "credit": CREDIT,
            "ready": STATE["ready"], "error": STATE["error"], "company": comp.get("name", ""),
            "need_setup": core.need_setup() if STATE["ready"] else False,
            "ips": lan_ips(), "port": st.http_port if st else 0,
            "db": {"host": st.host, "port": st.port, "database": st.database} if st else {}}


class Handler(BaseHTTPRequestHandler):
    server_version = "ZMSVRServer/" + APP_VERSION
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    # ---------------------------------------------------------- 回應
    def _send(self, code, body, ctype="application/json; charset=utf-8", extra=None):
        if not isinstance(body, (bytes, bytearray)):
            body = json.dumps(body, ensure_ascii=False, default=_json_default).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Token, X-Key")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def do_OPTIONS(self):
        self._send(204, b"")

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0:
            return {}
        if n > 4 * 1024 * 1024:
            raise BizError("資料太大")
        try:
            return json.loads(self.rfile.read(n).decode("utf-8") or "{}")
        except ValueError:
            raise BizError("資料格式錯誤")

    def _via_tunnel(self):
        """經 Cloudflare 通道從網際網路進來的連線（cloudflared 在本機轉送，會帶 Cf-Connecting-Ip）。"""
        return self.client_address[0] in ("127.0.0.1", "::1") and bool(self.headers.get("Cf-Connecting-Ip"))

    def _is_local(self):
        return self.client_address[0] in ("127.0.0.1", "::1") and not self._via_tunnel()

    def _ip(self):
        return self.headers.get("Cf-Connecting-Ip") if self._via_tunnel() else self.client_address[0]

    def _me(self, q):
        key = self.headers.get("X-Key") or q.get("k", [""])[0]
        if key and key == KEY and self._is_local():
            return {"local": True, "uid": "", "name": "本機管理員", "role": "admin", "perms": {}}
        return STATE["core"].session(self.headers.get("X-Token") or q.get("t", [""])[0])

    # ---------------------------------------------------------- 路由
    def do_GET(self):
        self._route("GET")

    def do_HEAD(self):
        self._route("GET")

    def do_POST(self):
        self._route("POST")

    def _route(self, method):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        path = u.path
        try:
            if not path.startswith("/api/"):
                return self._static(path)
            if path == "/api/hello":
                return self._send(200, hello())
            if path.startswith("/api/share/"):
                return self._share(method, path, q)
            if not STATE["ready"]:
                return self._send(503, {"error": STATE["error"] or "資料庫啟動中，請稍候…"})
            core = STATE["core"]
            body = self._body() if method == "POST" else {}
            if self._via_tunnel():                             # 從網際網路進來：只能用網頁密碼登入
                if path == "/api/users/brief":
                    return self._send(200, {"users": []})
                if path == "/api/login" and (body.get("pin") is not None or str(body.get("uid", "")).strip() == "guest"):
                    raise BizError("從外部網路只能用帳號＋網頁密碼登入")
            me = self._me(q)
            ip = self._ip()
            out = self._api(core, method, path, q, body, me, ip)
            if isinstance(out, tuple):                         # (bytes, content-type, headers)
                return self._send(200, out[0], out[1], out[2])
            self._send(200, out if isinstance(out, dict) else {"data": out})
        except BizError as e:
            self._send(400, {"error": str(e)})
        except Exception as e:                                 # noqa: BLE001
            traceback.print_exc()
            self._send(500, {"error": "伺服器錯誤：%s" % e})
        finally:
            STATE["db"].close() if STATE["db"] else None

    def _api(self, core, method, path, q, b, me, ip):
        g = lambda k, d="": q.get(k, [d])[0]                   # noqa: E731
        if path == "/api/meta":
            return core.meta()
        if path == "/api/users/brief":
            return {"users": core.brief_users()}
        if path == "/api/login" and method == "POST":
            now = datetime.now().timestamp()
            fails = [t for t in FAILS.get(ip, []) if now - t < 900]
            if len(fails) >= 12:
                raise BizError("登入失敗太多次，請 15 分鐘後再試")
            try:
                token, user = core.login(b.get("uid"), pw=b.get("pw"), pin=b.get("pin"), device=b.get("device"), ip=ip)
            except BizError:
                FAILS[ip] = fails + [now]
                raise
            FAILS.pop(ip, None)
            return {"token": token, "user": user, "company": core.company().get("name", "")}
        if path == "/api/setup" and method == "POST":
            if not (me and me.get("local")) or not core.need_setup():
                raise BizError("只有在伺服器電腦上、第一次使用時可以設定")
            core.save_company(me, {**core.company(), "name": b.get("company") or "VR研習學習中心"})
            core.save_user(me, {"is_new": True, "uid": b.get("uid"), "name": b.get("name"), "role": "admin",
                                "pw": b.get("pw"), "pin": b.get("pin")})
            return {"ok": True}
        if me is None:
            raise BizError("請先登入")
        if path == "/api/me":
            return {"user": me, "company": core.company()}
        if path == "/api/logout" and method == "POST":
            core.logout(me.get("token"))
            return {"ok": True}
        if path == "/api/ping" and method == "POST":
            if me.get("device_id"):
                core.touch_device({"id": me["device_id"], "platform": b.get("platform", ""),
                                   "version": b.get("version", "")}, ip, me.get("uid", ""))
            return {"ok": True, "user": me}
        if path == "/api/records" and method == "POST":
            return {"saved": core.add_records(me, b.get("records"))}
        if path == "/api/records":
            return {"records": core.records(me, g("uid"), g("kind"), g("from"), g("to"), int(g("limit", "500")))}
        if path == "/api/report":
            return core.report(me)
        if path == "/api/stats":
            core.need(me, "REPT", 1)
            return core.stats()
        if path == "/api/own" and method == "POST":
            core.change_own(me, b)
            return {"ok": True}
        # ---- 管理
        if path == "/api/admin/users":
            return {"users": core.users(me)}
        if path == "/api/admin/user" and method == "POST":
            return {"uid": core.save_user(me, b)}
        if path == "/api/admin/user/delete" and method == "POST":
            core.delete_user(me, b.get("uid"))
            return {"ok": True}
        if path == "/api/admin/company" and method == "POST":
            core.save_company(me, b)
            return {"ok": True}
        if path == "/api/admin/company":
            return {"company": core.company()}
        if path == "/api/admin/devices":
            return {"devices": core.devices(me)}
        if path == "/api/admin/device" and method == "POST":
            core.save_device(me, b)
            return {"ok": True}
        if path == "/api/admin/record/delete" and method == "POST":
            core.delete_record(me, b.get("id"))
            return {"ok": True}
        if path == "/api/admin/demo" and method == "POST":
            return {"message": core.demo(me, b.get("action", "seed"))}
        if path == "/api/admin/audit":
            return {"log": core.audit_log(me)}
        if path == "/api/admin/export.csv":
            data = core.export_csv(me).encode("utf-8")
            name = "VR學習紀錄_%s.csv" % datetime.now().strftime("%Y%m%d")
            from urllib.parse import quote
            return (data, "text/csv; charset=utf-8", {"Content-Disposition": "attachment; filename*=UTF-8''" + quote(name)})
        if path == "/api/admin/tunnel":
            core.need(me, "USER", 1)
            if method == "POST":
                core.need(me, "USER", 2)
                if b.get("action") == "start":
                    tunnel_start()
                elif b.get("action") == "stop":
                    tunnel_stop()
            return tunnel_status()
        if path == "/api/admin/tunnel/qr.svg":
            core.need(me, "USER", 1)
            if not TUN["url"]:
                raise BizError("外出網址還沒開啟")
            import io
            import segno
            buf = io.BytesIO()
            segno.make(TUN["url"] + "/share.html", error="m").save(buf, kind="svg", scale=6, border=2)
            return (buf.getvalue(), "image/svg+xml", {})
        if path == "/api/admin/backup" and method == "POST":
            core.need(me, "USER", 2)
            return {"file": backup()}
        raise BizError("沒有這個功能：" + path)

    # ---------------------------------------------------------- VR 畫面分享
    def _raw(self, limit=2 * 1024 * 1024):
        n = int(self.headers.get("Content-Length") or 0)
        if n <= 0 or n > limit:
            raise BizError("資料大小不對")
        return self.rfile.read(n)

    def _viewer_ok(self, q):
        key = self.headers.get("X-Key") or q.get("k", [""])[0]
        if key and key == KEY and self._is_local():
            return True
        if not STATE["ready"]:
            return False
        try:
            me = STATE["core"].session(self.headers.get("X-Token") or q.get("t", [""])[0])
            # 看 VR 畫面要有「成績報表」或「帳號管理」權限（學員不能看別人的畫面）
            return bool(me) and (me.get("role") == "admin" or int(me["perms"].get("REPT", 0)) >= 1
                                 or int(me["perms"].get("USER", 0)) >= 1)
        except Exception:                                      # noqa: BLE001
            return False
        finally:
            STATE["db"].close() if STATE["db"] else None

    def _share(self, method, path, q):
        g = lambda k, d="": q.get(k, [d])[0]                   # noqa: E731
        dev = g("d")
        # VR 頭盔端（區域網路內，用裝置代碼識別）；從網際網路（通道）進來的一律不收
        if path in ("/api/share/frame", "/api/share/vraudio") or (path == "/api/share/talk" and method == "GET"):
            if self._via_tunnel():
                return self._send(403, {"error": "VR 頭盔只能從區域網路連線"})
        if path == "/api/share/frame" and method == "POST":
            return self._send(200, HUB.put_frame(dev, self._raw(), g("n"), g("u")))
        if path == "/api/share/vraudio" and method == "POST":
            return self._send(200, HUB.put_audio(dev, self._raw(512 * 1024)))
        if path == "/api/share/talk" and method == "GET":
            seq, data = HUB.get_talk(dev, int(g("since", "0") or 0))
            return self._send(200, data, "application/octet-stream", {"X-Seq": str(seq), "Access-Control-Expose-Headers": "X-Seq"})
        # 觀看端：要登入（或本機管理程式）
        if not self._viewer_ok(q):
            return self._send(401, {"error": "請先登入管理伺服器"})
        if path == "/api/share/list":
            return self._send(200, {"data": HUB.live()})
        if path == "/api/share/latest.jpg":
            return self._send(200, HUB.latest(dev) or b"", "image/jpeg")
        if path == "/api/share/audio":
            seq, data = HUB.get_audio(dev, int(g("since", "0") or 0))
            return self._send(200, data, "application/octet-stream", {"X-Seq": str(seq), "Access-Control-Expose-Headers": "X-Seq"})
        if path == "/api/share/talk" and method == "POST":
            return self._send(200, HUB.put_talk(dev, self._raw(512 * 1024)))
        if path == "/api/share/stream":
            self.close_connection = True
            self.send_response(200)
            self.send_header("Content-Type", "multipart/x-mixed-replace; boundary=zmsframe")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Access-Control-Allow-Origin", "*")      # 線上版錄影要畫到 canvas，需要跨網域許可
            self.send_header("Connection", "close")
            self.end_headers()
            ok = [True]

            def write(jpg):
                try:
                    self.wfile.write(b"--zmsframe\r\nContent-Type: image/jpeg\r\nContent-Length: %d\r\n\r\n" % len(jpg))
                    self.wfile.write(jpg)
                    self.wfile.write(b"\r\n")
                    self.wfile.flush()
                except OSError:
                    ok[0] = False
            HUB.stream(dev, write, lambda: ok[0])
            return None
        raise BizError("沒有這個功能：" + path)

    def _static(self, path):
        if path in ("", "/"):
            path = "/index.html"
        root = os.path.realpath(web_dir())
        f = os.path.realpath(os.path.join(root, path.lstrip("/")))
        if not f.startswith(root) or not os.path.isfile(f):
            return self._send(404, {"error": "找不到 " + path})
        ctype = mimetypes.guess_type(f)[0] or "application/octet-stream"
        if ctype.startswith("text/") or ctype.endswith("javascript"):
            ctype += "; charset=utf-8"
        with open(f, "rb") as fh:
            self._send(200, fh.read(), ctype)


def backup():
    """mariadb-dump → 資料夾 backup/zms_vrcenter_日期.sql.gz"""
    import gzip
    import subprocess
    st = STATE["st"]
    from .settings import data_dir
    d = os.path.join(data_dir(), "backup")
    os.makedirs(d, exist_ok=True)
    out = os.path.join(d, "zms_vrcenter_%s.sql.gz" % datetime.now().strftime("%Y%m%d_%H%M%S"))
    exe = os.path.join(st.mariadb_bin, "mariadb-dump" + (".exe" if os.name == "nt" else ""))
    r = subprocess.run([exe, "-h", st.host, "-P", str(st.port), "-u", st.user, "-p" + st.password,
                        "--single-transaction", "--routines", st.database], capture_output=True,
                       creationflags=0x08000000 if os.name == "nt" else 0)
    if r.returncode != 0:
        raise BizError("備份失敗：" + r.stderr.decode("utf-8", "replace")[:300])
    with gzip.open(out, "wb") as f:
        f.write(r.stdout)
    return out


# -------------------------------------------------------------- 啟動
def start_database():
    try:
        st = Settings.load()
        STATE["st"] = st
        if st.mode == "embedded":
            srv = LocalDatabaseServer(st)
            srv.start()
            STATE["dbsrv"] = srv
        db = DB(st)
        db.prepare()
        st.save()
        STATE["db"] = db
        STATE["core"] = Core(db)
        STATE["ready"] = True
        db.close()
    except Exception as e:                                     # noqa: BLE001
        traceback.print_exc()
        STATE["error"] = "資料庫啟動失敗：%s" % e


# -------------------------------------------------------------- 外出觀看（Cloudflare 通道）
def tunnel_status():
    t = TUN["t"]
    if TUN["state"] == "on" and not (t and t.running):
        TUN.update(state="error", error="通道已中斷，請重新開啟", url="")
    return {"state": TUN["state"], "url": TUN["url"], "error": TUN["error"],
            "progress": round(TUN["progress"], 2), "share_url": TUN["url"] + "/share.html" if TUN["url"] else ""}


def tunnel_start():
    if TUN["state"] in ("starting", "on"):
        return
    st = STATE["st"] or Settings.load()
    TUN.update(state="starting", error="", url="", progress=0.0)

    def run():
        try:
            t = tunmod.Tunnel(st.http_port, "quick")
            TUN["t"] = t
            url = t.start(progress=lambda p: TUN.update(progress=p))
            TUN.update(state="on", url=url)
        except Exception as e:                                 # noqa: BLE001
            TUN.update(state="error", error=str(e), url="")
    threading.Thread(target=run, daemon=True).start()


def tunnel_stop():
    t = TUN["t"]
    TUN.update(t=None, state="off", url="", error="")
    if t:
        t.stop()


def stop_database():
    tunnel_stop()
    srv = STATE.get("dbsrv")
    STATE["ready"] = False
    if srv:
        srv.stop()


class _Server(ThreadingHTTPServer):
    # Windows 的 SO_REUSEADDR 會讓兩支程式同時佔用同一個連接埠（連線亂跳到別支）→ 關掉，改用獨佔
    allow_reuse_address = os.name != "nt"

    def server_bind(self):
        if os.name == "nt" and hasattr(socket, "SO_EXCLUSIVEADDRUSE"):
            self.socket.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        super().server_bind()


def serve(port=None, host="0.0.0.0"):
    st = STATE["st"] or Settings.load()
    STATE["st"] = st
    port = st.http_port if port is None else port
    try:
        httpd = _Server((host, port), Handler)
    except OSError:
        httpd = _Server((host, 0), Handler)       # 連接埠被佔用 → 換一個（VR 端靠 UDP 自動找到）
    httpd.daemon_threads = True
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    st.http_port = httpd.server_address[1]
    threading.Thread(target=_discovery, args=(httpd,), daemon=True).start()
    return httpd


def _discovery(httpd):
    """回覆 VR 端的廣播「ZMSVR?」。"""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        s.bind(("0.0.0.0", DISCOVERY_PORT))
    except OSError:
        return
    while True:
        try:
            data, addr = s.recvfrom(256)
            if data.strip().startswith(b"ZMSVR?"):
                comp = STATE["core"].company().get("name", "") if STATE["ready"] else ""
                STATE["db"].close() if STATE["db"] else None
                s.sendto(json.dumps({"zmsvr": 1, "port": httpd.server_address[1], "name": APP_NAME,
                                     "company": comp, "version": APP_VERSION}, ensure_ascii=False).encode("utf-8"), addr)
        except OSError:
            continue
        except Exception:                                      # noqa: BLE001
            continue
