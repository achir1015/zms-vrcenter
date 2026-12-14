"""產生「VR 畫面分享」線上版（靜態網頁，放 GitHub Pages）→ site/share/

線上版本身不含伺服器，使用者輸入管理伺服器的「外出觀看網址」（Cloudflare https）後連過去。
用法：python tools/make_share_online.py
"""
import os
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "server", "web")
OUT = os.path.join(ROOT, "site", "share")


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(OUT)
    for f in ("share.js", "icon.png", "share.webmanifest", "sw.js"):
        shutil.copy2(os.path.join(SRC, f), OUT)
    html = open(os.path.join(SRC, "share.html"), encoding="utf-8").read()
    html = html.replace('<script src="share.js">', '<script>window.ZMS_ONLINE = true;</script>\n<script src="share.js">', 1)
    open(os.path.join(OUT, "share.html"), "w", encoding="utf-8").write(html)
    open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write(
        '<!DOCTYPE html><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=share.html'
        '"><script>location.replace("share.html"+location.search)</script>')
    print("完成：", OUT)


if __name__ == "__main__":
    main()
