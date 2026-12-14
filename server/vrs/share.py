# -*- coding: utf-8 -*-
"""VR 畫面分享中繼：VR 頭盔上傳畫面（JPEG）與聲音（16kHz 單聲道 PCM），觀看端（Windows／瀏覽器）即時觀看、錄影、對 VR 說話。

只在區域網路內轉送，不存檔（錄影由觀看端自己存）。
開發：吳玉柱 先生 與 Claude AI Opus 5.5
"""
import threading
import time

from .core import BizError

AUDIO_KEEP = 80          # 每個方向保留最近幾段聲音
LIVE_SEC = 6.0           # 多久沒有新畫面就視為停止分享


class Feed:
    def __init__(self, dev):
        self.dev = dev
        self.name = ""
        self.user = ""
        self.frame = b""
        self.fseq = 0
        self.ftime = 0.0
        self.watchers = 0
        self.vr_audio = []       # [(seq, bytes)] VR → 觀看端
        self.aseq = 0
        self.talk = []           # [(seq, bytes)] 觀看端 → VR
        self.tseq = 0
        self.cond = threading.Condition()


class Hub:
    def __init__(self):
        self.feeds = {}
        self.lock = threading.Lock()

    def feed(self, dev):
        dev = (dev or "")[:64]
        if not dev:
            raise BizError("缺少裝置代碼")
        with self.lock:
            f = self.feeds.get(dev)
            if f is None:
                f = self.feeds[dev] = Feed(dev)
            return f

    # ---------------- VR 端
    def put_frame(self, dev, data, name="", user=""):
        f = self.feed(dev)
        with f.cond:
            f.frame = bytes(data)
            f.fseq += 1
            f.ftime = time.time()
            f.name = name or f.name
            f.user = user or f.user
            f.cond.notify_all()
        return {"watchers": f.watchers, "talk_seq": f.tseq}

    def put_audio(self, dev, data):
        f = self.feed(dev)
        with f.cond:
            f.aseq += 1
            f.vr_audio.append((f.aseq, bytes(data)))
            del f.vr_audio[:-AUDIO_KEEP]
            f.cond.notify_all()
        return {"watchers": f.watchers, "talk_seq": f.tseq}

    def get_talk(self, dev, since):
        f = self.feed(dev)
        with f.cond:
            chunks = [c for s, c in f.talk if s > since]
            return f.tseq, b"".join(chunks)

    # ---------------- 觀看端
    def put_talk(self, dev, data):
        f = self.feed(dev)
        with f.cond:
            f.tseq += 1
            f.talk.append((f.tseq, bytes(data)))
            del f.talk[:-AUDIO_KEEP]
        return {"seq": f.tseq}

    def get_audio(self, dev, since, wait=0.6):
        f = self.feed(dev)
        with f.cond:
            if since >= f.aseq:
                f.cond.wait(wait)
            if since > f.aseq or since < f.aseq - AUDIO_KEEP:     # VR 重開或落後太多 → 從最新開始
                since = max(0, f.aseq - 2)
            chunks = [c for s, c in f.vr_audio if s > since]
            return f.aseq, b"".join(chunks)

    def live(self):
        now = time.time()
        with self.lock:
            out = []
            for f in self.feeds.values():
                if now - f.ftime < LIVE_SEC:
                    out.append({"dev": f.dev, "name": f.name, "user": f.user, "watchers": f.watchers,
                                "age": round(now - f.ftime, 1)})
            return out

    def latest(self, dev):
        f = self.feed(dev)
        return f.frame

    def stream(self, dev, write, alive):
        """MJPEG：每有新畫面就送一張，直到連線中斷。"""
        f = self.feed(dev)
        with f.cond:
            f.watchers += 1
        last = -1
        try:
            while alive():
                with f.cond:
                    if f.fseq == last:
                        f.cond.wait(2.0)
                    if f.fseq == last:
                        if time.time() - f.ftime > LIVE_SEC:
                            continue
                        continue
                    last = f.fseq
                    frame = f.frame
                if frame:
                    write(frame)
        finally:
            with f.cond:
                f.watchers -= 1


HUB = Hub()
