# -*- coding: utf-8 -*-
"""把 .xkv（XKV1：JPEG 畫面＋MP3 聲音）轉成 Godot 能播的 .ogv（Theora＋Vorbis）。

XKV1 格式：32 位元組檔頭（"XKV1"、寬、高、每秒張數、畫面數、…、取樣率），
之後是一連串區塊：1 位元組種類（'V' 畫面 JPEG、'A' 聲音 MP3 音框）＋3 位元組長度（小端）＋內容。

用法：python tools/xkv2ogv.py 來源資料夾 輸出資料夾
輸出：mv01.ogv …＋ mv.json（曲名清單，給一樓大螢幕播放）
開發：吳玉柱 先生 與 Claude AI Opus 5.5
"""
import json
import os
import struct
import subprocess
import sys
import tempfile


def parse(path):
    d = open(path, "rb").read()
    magic, w, h, fps, frames = struct.unpack("<4sHHB3xI", d[:16])
    if magic != b"XKV1":
        raise ValueError("不是 XKV1 檔案：" + path)
    video, audio = [], bytearray()
    p = 32
    while p + 4 <= len(d):
        t = d[p:p + 1]
        n = int.from_bytes(d[p + 1:p + 4], "little")
        body = d[p + 4:p + 4 + n]
        if t == b"V":
            video.append(body)
        elif t == b"A":
            audio += body
        p += 4 + n
    return w, h, fps, video, bytes(audio)


def convert(src, dst):
    w, h, fps, video, audio = parse(src)
    with tempfile.TemporaryDirectory() as tmp:
        mp3 = os.path.join(tmp, "a.mp3")
        mjpg = os.path.join(tmp, "v.mjpeg")
        open(mp3, "wb").write(audio)
        with open(mjpg, "wb") as f:
            for v in video:
                f.write(v)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "mjpeg", "-framerate", str(fps), "-i", mjpg, "-i", mp3,
                        "-vf", "scale=%d:%d" % (w, h), "-c:v", "libtheora", "-q:v", "6", "-g", str(fps * 2),
                        "-c:a", "libvorbis", "-q:a", "4", "-ar", "44100", "-ac", "2", "-shortest", dst], check=True)
    return len(video) / float(fps)


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    items = []
    for i, name in enumerate(sorted(f for f in os.listdir(src) if f.lower().endswith(".xkv")), 1):
        dst = os.path.join(out, "mv%02d.ogv" % i)
        sec = convert(os.path.join(src, name), dst)
        title = os.path.splitext(name)[0]
        items.append({"file": "mv%02d.ogv" % i, "title": title, "sec": round(sec)})
        print("%s %s %d 秒 %.1f MB" % (dst, title, sec, os.path.getsize(dst) / 1e6), flush=True)
    with open(os.path.join(out, "mv.json"), "w", encoding="utf-8") as f:
        json.dump(items, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
