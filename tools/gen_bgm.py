# -*- coding: utf-8 -*-
"""公共空間背景輕音樂產生器（原創合成，無版權問題）。

全部用程式合成：加法合成的鋼琴、豎琴、吉他、古箏、笛子、弦樂、鋪底音色…＋自動作曲（和弦進行、旋律、伴奏型）＋殘響。
用法：python tools/gen_bgm.py [輸出資料夾] [只產生的編號,逗號分隔]
輸出：bgm01.ogg … bgm30.ogg ＋ tracks.json（曲名）
開發：吳玉柱 先生 與 Claude AI Opus 5.5
"""
import json
import os
import subprocess
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, lfilter

SR = 32000
TARGET_SEC = 205.0

MAJOR = [0, 2, 4, 5, 7, 9, 11]
PENTA = [0, 2, 4, 7, 9]


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


# ---------------------------------------------------------------- 音色
# 每個音色：partials（頻率倍數）、amps、decays（每秒衰減）、attack、sustain（是否持續到音長結束）、release、vib（顫音深度）、bend、bright_mul
INST = {
    "piano":   dict(p=[1, 2, 3, 4, 5, 6, 7, 8], a=[1, .45, .28, .16, .1, .06, .04, .025], d=[.7, 1.1, 1.6, 2.2, 2.8, 3.4, 4, 4.6], att=.004, sus=False, rel=.35, inh=.0003),
    "epiano":  dict(p=[1, 2, 3, 4], a=[1, .28, .08, .04], d=[.8, 1.6, 2.6, 3.5], att=.006, sus=False, rel=.4, trem=.12),
    "harp":    dict(p=[1, 2, 3, 4, 5, 6], a=[1, .4, .2, .1, .05, .03], d=[1.0, 1.8, 2.8, 3.8, 4.8, 6], att=.002, sus=False, rel=.5),
    "guitar":  dict(p=[1, 2, 3, 4, 5, 6, 7, 8], a=[1, .55, .38, .22, .12, .08, .05, .03], d=[1.3, 2.0, 2.8, 3.6, 4.4, 5.2, 6, 7], att=.002, sus=False, rel=.25),
    "jazzgtr": dict(p=[1, 2, 3, 4], a=[1, .35, .12, .05], d=[1.2, 2.2, 3.4, 4.5], att=.004, sus=False, rel=.25),
    "uke":     dict(p=[1, 2, 3, 4, 5], a=[1, .6, .35, .2, .1], d=[2.4, 3.4, 4.6, 6, 7], att=.002, sus=False, rel=.15),
    "guzheng": dict(p=[1, 2, 3, 4, 5, 6], a=[1, .6, .45, .3, .2, .12], d=[1.0, 1.7, 2.5, 3.3, 4.2, 5], att=.002, sus=False, rel=.4, bend=.018),
    "musicbox": dict(p=[1, 2.0, 4.0], a=[1, .12, .22], d=[1.4, 3.0, 4.5], att=.001, sus=False, rel=.6),
    "celesta": dict(p=[1, 4.0, 10.0], a=[1, .18, .04], d=[1.4, 5, 9], att=.001, sus=False, rel=.6),
    "glock":   dict(p=[1, 2.76, 5.4], a=[1, .3, .12], d=[1.2, 3, 6], att=.001, sus=False, rel=.6),
    "marimba": dict(p=[1, 3.9, 9.2], a=[1, .3, .08], d=[3.0, 9, 18], att=.002, sus=False, rel=.2),
    "flute":   dict(p=[1, 2, 3], a=[1, .14, .05], att=.09, sus=True, rel=.25, vib=.004, breath=.025),
    "dizi":    dict(p=[1, 2, 3, 4], a=[1, .32, .16, .07], att=.06, sus=True, rel=.2, vib=.006, breath=.035),
    "whistle": dict(p=[1, 2], a=[1, .05], att=.07, sus=True, rel=.2, vib=.005, breath=.01),
    "strings": dict(p=[1, 2, 3, 4, 5, 6, 7], a=[1, .5, .32, .22, .15, .1, .07], att=.35, sus=True, rel=.8, vib=.003, chorus=3),
    "cello":   dict(p=[1, 2, 3, 4, 5, 6], a=[1, .6, .4, .25, .15, .1], att=.18, sus=True, rel=.5, vib=.004, chorus=2),
    "erhu":    dict(p=[1, 2, 3, 4, 5, 6], a=[1, .55, .35, .2, .12, .07], att=.12, sus=True, rel=.35, vib=.009, chorus=1),
    "horn":    dict(p=[1, 2, 3, 4, 5], a=[1, .45, .22, .1, .05], att=.1, sus=True, rel=.4, vib=.002),
    "accord":  dict(p=[1, 2, 3, 4, 5, 6], a=[1, .6, .45, .3, .2, .12], att=.05, sus=True, rel=.15, chorus=2, det=.004),
    "pad":     dict(p=[1, 2, 3, 4], a=[1, .35, .15, .06], att=1.4, sus=True, rel=2.2, chorus=3, det=.003),
    "bass":    dict(p=[1, 2, 3], a=[1, .35, .1], d=[1.0, 1.8, 2.6], att=.006, sus=False, rel=.2),
    "ubass":   dict(p=[1, 2, 3, 4], a=[1, .45, .2, .08], d=[1.6, 2.6, 3.6, 5], att=.008, sus=False, rel=.15),
}


def synth(inst, f, dur, vel, rng):
    s = INST[inst]
    rel = s["rel"]
    n = int((dur + rel) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    voices = s.get("chorus", 1)
    det = s.get("det", .0025)
    # 音高曲線（顫音、起音彎音）
    vib = s.get("vib", 0.0)
    fm = np.ones(n)
    if vib:
        ramp = np.clip((t - .25) / .5, 0, 1)
        fm += vib * ramp * np.sin(2 * np.pi * 5.0 * t + rng.uniform(0, 6))
    if s.get("bend"):
        fm += s["bend"] * np.exp(-t / .06)
    for v in range(voices):
        dv = 1.0 + (v - (voices - 1) / 2) * det if voices > 1 else 1.0
        ph = 2 * np.pi * np.cumsum(f * dv * fm) / SR
        for i, k in enumerate(s["p"]):
            kk = k * np.sqrt(1 + s.get("inh", 0) * k * k)
            if f * kk > SR * .45:
                break
            amp = s["a"][i]
            # 高音較亮的泛音收斂一點
            amp *= (vel ** (0.5 + 0.3 * i))
            part = amp * np.sin(kk * ph + rng.uniform(0, 6.28))
            if "d" in s:
                part *= np.exp(-s["d"][i] * (f / 262.0) ** .35 * t)
            out += part
    out /= voices
    # 振幅包絡
    env = np.ones(n)
    att = int(max(s["att"], .006) * SR)
    if att > 0:
        env[:att] = np.linspace(0, 1, att) ** (1.5 if s["sus"] else 1)
    end = int(dur * SR)
    if s["sus"]:
        env[end:] *= np.linspace(1, 0, n - end) ** 2
    else:
        env[end:] *= np.linspace(1, 0, n - end)
    if s.get("trem"):
        env *= 1 - s["trem"] * (.5 + .5 * np.sin(2 * np.pi * 4.5 * t))
    out *= env
    if s.get("breath"):
        nz = rng.standard_normal(n)
        b, a = butter(2, [min(f * 1.5, 6000) / (SR / 2), min(f * 4, 12000) / (SR / 2)], btype="band")
        out += s["breath"] * lfilter(b, a, nz) * env * 6
    return out * vel


# ---------------------------------------------------------------- 打擊、環境音
def noise_hit(n_sec, decay, lo, hi, rng):
    n = int(n_sec * SR)
    b, a = butter(2, [lo / (SR / 2), hi / (SR / 2)], btype="band")
    return lfilter(b, a, rng.standard_normal(n)) * np.exp(-np.arange(n) / SR / decay)


def kick(rng):
    n = int(.35 * SR)
    t = np.arange(n) / SR
    f = 50 + 70 * np.exp(-t / .04)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .12)


def ambience(kind, total, rng):
    n = int(total * SR)
    out = np.zeros(n)
    t = np.arange(n) / SR
    if kind in ("stream", "ocean", "rain"):
        lo, hi = {"stream": (800, 5000), "ocean": (150, 1500), "rain": (1500, 7000)}[kind]
        b, a = butter(2, [lo / (SR / 2), hi / (SR / 2)], btype="band")
        nz = lfilter(b, a, rng.standard_normal(n))
        if kind == "ocean":
            nz *= .55 + .45 * np.sin(2 * np.pi * t / 9.0) ** 2
        else:
            nz *= .8 + .2 * np.sin(2 * np.pi * t / 3.7)
        out += nz * {"stream": .05, "ocean": .09, "rain": .035}[kind]
    if kind in ("birds",):
        k = 0.0
        while k < total - 2:
            k += rng.uniform(2.5, 9.0)
            base = rng.uniform(2600, 4200)
            for j in range(rng.integers(2, 5)):
                s0 = int((k + j * .13) * SR)
                m = int(.09 * SR)
                if s0 + m >= n:
                    break
                tt = np.arange(m) / SR
                fr = base * (1 + .25 * np.sin(np.pi * tt / .09))
                out[s0:s0 + m] += .025 * np.sin(2 * np.pi * np.cumsum(fr) / SR) * np.sin(np.pi * tt / .09)
    if kind == "vinyl":
        b, a = butter(1, 3000 / (SR / 2), btype="low")
        out += lfilter(b, a, rng.standard_normal(n)) * .006
        clicks = rng.random(n) < 1.2 / SR
        out[clicks] += rng.uniform(.03, .08, clicks.sum())
    return out


# ---------------------------------------------------------------- 作曲
PROGS = {
    "pop":   [0, 4, 5, 3],          # I V vi IV
    "fifties": [0, 5, 3, 4],        # I vi IV V
    "sad":   [5, 3, 0, 4],          # vi IV I V
    "lift":  [3, 0, 4, 5],          # IV I V vi
    "canon": [0, 4, 5, 2, 3, 0, 3, 4],
    "jazz":  [1, 4, 0, 5],          # ii V I vi（七和弦）
    "calm":  [0, 3, 0, 4],          # I IV I V
    "drift": [0, 2, 3, 0],          # I iii IV I
    "minor": [5, 1, 4, 5],          # vi ii V vi
    "pent":  [0, 5, 3, 0],
}

RHY_SLOW = [[4], [2, 2], [3, 1], [2, 1, 1], [1.5, .5, 2], [2, 2]]
RHY_MID = [[1, 1, 2], [2, 1, 1], [1, 1, 1, 1], [1.5, .5, 1, 1], [.5, .5, 1, 2], [3, 1], [1, .5, .5, 2]]
RHY_WALTZ = [[3], [2, 1], [1, 1, 1], [1.5, .5, 1]]


def chord_tones(key, deg, seventh, scale=MAJOR):
    return [key + (scale[(deg + i) % 7] + 12 * ((deg + i) // 7)) for i in ((0, 2, 4, 6) if seventh else (0, 2, 4))]


def scale_notes(key, lo, hi, scale):
    return [m for m in range(lo, hi + 1) if (m - key) % 12 in scale]


class Song:
    def __init__(self, cfg):
        self.c = cfg
        self.rng = np.random.default_rng(cfg["seed"])
        self.beats = cfg.get("meter", 4)
        self.spb = 60.0 / cfg["bpm"]
        self.ev = []        # (時間, 音色, midi, 秒數, 力度, 左右)
        self.perc = []      # (時間, 種類, 力度)

    def note(self, beat, inst, m, beats_len, vel, pan):
        if inst is None:
            return
        hum = self.rng.normal(0, .008)
        self.ev.append((max(0.0, beat * self.spb + hum), inst, m, beats_len * self.spb, vel * self.rng.uniform(.9, 1.05), pan))

    def motif(self, rhy_pool, nbars):
        return [list(rhy_pool[self.rng.integers(len(rhy_pool))]) for _ in range(nbars)]

    def melody_phrase(self, start_bar, chords, rhythms, cur, notes, final_root=None, shift=0):
        c = self.c
        for b, rh in enumerate(rhythms):
            tones = chords[b]
            pos = 0.0
            for i, ln in enumerate(rh):
                strong = pos in (0.0, 2.0) or (self.beats == 3 and pos == 0.0)
                last = b == len(rhythms) - 1 and i == len(rh) - 1
                if last and final_root is not None:
                    cands = [m for m in notes if (m - final_root) % 12 == 0]
                    cur = min(cands, key=lambda m: abs(m - cur))
                elif strong:
                    cands = [m for m in notes if (m % 12) in [t % 12 for t in tones]]
                    near = sorted(cands, key=lambda m: abs(m - cur))[:3]
                    cur = near[self.rng.integers(len(near))]
                else:
                    idx = notes.index(min(notes, key=lambda m: abs(m - cur)))
                    step = self.rng.choice([-2, -1, -1, 1, 1, 2, 0])
                    idx = int(np.clip(idx + step, 0, len(notes) - 1))
                    cur = notes[idx]
                vel = c.get("mvel", .55) * (1.0 if strong else .85)
                self.note((start_bar + b) * self.beats + pos, c["lead"], cur + shift, ln * (1.0 if INST[c["lead"]]["sus"] else 1.3), vel, c.get("lpan", .1))
                pos += ln
        return cur

    def accomp(self, bar, tones, pattern):
        c = self.c
        B = bar * self.beats
        acc = c["acc"]
        av = c.get("avel", .32)
        root = tones[0]
        bass_m = root - 12 * ((root - 36) // 12) if root >= 48 else root
        while bass_m > 47:
            bass_m -= 12
        while bass_m < 36:
            bass_m += 12
        if pattern == "arp":
            seq = [tones[0], tones[2 % len(tones)], tones[1], tones[2 % len(tones)] + 0, tones[0] + 12, tones[2 % len(tones)], tones[1], tones[2 % len(tones)]]
            for i in range(self.beats * 2):
                self.note(B + i * .5, acc, seq[i % len(seq)], 1.2, av * (1.0 if i % 2 == 0 else .8), -.15)
        elif pattern == "arp3":
            seq = [tones[0], tones[1], tones[2], tones[1] + 12 if False else tones[2] + 5 - 5, tones[1], tones[2]]
            for i in range(self.beats * 2):
                self.note(B + i * .5, acc, seq[i % len(seq)], 1.0, av * (1.0 if i % 2 == 0 else .8), -.15)
        elif pattern == "block":
            for b0 in ([0, 2] if self.beats == 4 else [0]):
                for k, m in enumerate(tones):
                    self.note(B + b0 + k * .03, acc, m, 2.0, av * .8, -.1 + .1 * k)
        elif pattern == "sustain":
            for k, m in enumerate(tones):
                self.note(B + k * .02, acc, m, self.beats, av * .8, -.2 + .15 * k)
        elif pattern == "waltz":
            self.note(B, c.get("bass") or acc, bass_m, 1.0, av * 1.1, 0)
            for b0 in (1, 2):
                for k, m in enumerate(tones):
                    self.note(B + b0, acc, m, .9, av * .6, -.1 + .1 * k)
        elif pattern == "bossa":
            for b0, ln in ((0, 1.2), (1.5, .8), (2.5, .5), (3.0, .9)):
                for k, m in enumerate(tones):
                    self.note(B + b0, acc, m, ln, av * .7, -.1 + .1 * k)
        elif pattern == "strum":
            for b0 in (0, 1.5, 2, 3):
                for k, m in enumerate(tones + [tones[0] + 12]):
                    self.note(B + b0 + k * .025, acc, m, 1.0, av * .55, -.2 + .1 * k)
        if c.get("bass") and pattern != "waltz":
            self.note(B, c["bass"], bass_m, 2.0 if self.beats == 4 else 3.0, c.get("bvel", .45), 0)
            if self.beats == 4 and c.get("bass5", True):
                self.note(B + 2, c["bass"], bass_m + 7 if bass_m + 7 <= 50 else bass_m - 5, 2.0, c.get("bvel", .45) * .8, 0)
        if c.get("pad"):
            for k, m in enumerate(tones[:3]):
                self.note(B, "pad", m - 12 if m > 60 else m, self.beats, c.get("pvel", .16), -.3 + .3 * k)
        if c.get("drums"):
            self.perc.append((B, c["drums"]))

    def compose(self):
        c = self.c
        key = c["key"]
        scale = PENTA if c.get("penta") else MAJOR
        seventh = c.get("seventh", False)
        progA = PROGS[c["progA"]]
        progB = PROGS[c["progB"]]
        bar_sec = self.spb * self.beats
        nbars = int(round(TARGET_SEC / bar_sec))
        lo, hi = c.get("range", (67, 84))
        notes = scale_notes(key + 60 - 60, lo, hi, scale)
        notesB = scale_notes(key, lo + 3, hi + 3, scale)
        rpool = RHY_WALTZ if self.beats == 3 else (RHY_SLOW if c["bpm"] < 72 else RHY_MID)
        motifA = self.motif(rpool, 2)
        motifB = self.motif(rpool, 2)
        # 段落：前奏 4、A 8、A 8、B 8、間奏 4、A 8、B 8、A 8 …直到湊滿，結尾 4
        plan = [("intro", 4)]
        cyc = [("A", 8), ("A2", 8), ("B", 8), ("inter", 4), ("A", 8), ("B", 8), ("A2", 8), ("inter", 4)]
        used = 4
        i = 0
        while used + cyc[i % len(cyc)][1] <= nbars - 4:
            plan.append(cyc[i % len(cyc)])
            used += cyc[i % len(cyc)][1]
            i += 1
        plan.append(("outro", max(4, nbars - used)))
        bar = 0
        cur = notes[len(notes) // 2]
        cpat = c["pattern"]
        for name, ln in plan:
            prog = progB if name == "B" else progA
            chords = []
            for b in range(ln):
                deg = prog[b % len(prog)]
                ct = chord_tones(key + 48, deg, seventh)
                ct = [m if m >= 52 else m + 12 for m in ct]
                chords.append(ct)
            for b in range(ln):
                pat = cpat
                if name in ("intro", "outro", "inter") and c.get("soft_pattern"):
                    pat = c["soft_pattern"]
                self.accomp(bar + b, chords[b], pat)
            if name in ("A", "A2"):
                for half in range(0, ln, 4):
                    rh = motifA + (self.motif(rpool, 2) if name == "A2" else motifB)
                    cur = self.melody_phrase(bar + half, chords[half:half + 4], rh, cur, notes,
                                             final_root=key if half + 4 >= ln else None)
            elif name == "B":
                for half in range(0, ln, 4):
                    rh = motifB + self.motif(rpool, 2)
                    cur = self.melody_phrase(bar + half, chords[half:half + 4], rh, cur, notesB,
                                             final_root=(key + scale[4 % len(scale)]) if half + 4 >= ln else None)
            elif name == "outro":
                # 結尾：主和弦長音
                for k, m in enumerate(chord_tones(key + 48, 0, False)):
                    self.note((bar + ln - 2) * self.beats + k * .1, c["acc"], m if m >= 52 else m + 12, self.beats * 2, .3, -.1 + .1 * k)
                self.note((bar + ln - 2) * self.beats, c["lead"], [m for m in notes if (m - key) % 12 == 0][0], self.beats * 2, .4, .1)
            bar += ln
        self.total = bar * bar_sec + 4.0

    def render(self):
        n = int(self.total * SR)
        L = np.zeros(n)
        R = np.zeros(n)
        for (t0, inst, m, dur, vel, pan) in self.ev:
            s = synth(inst, mtof(m), dur, vel, self.rng)
            i0 = int(t0 * SR)
            if i0 >= n:
                continue
            s = s[:n - i0]
            L[i0:i0 + len(s)] += s * np.sqrt(.5 * (1 - pan))
            R[i0:i0 + len(s)] += s * np.sqrt(.5 * (1 + pan))
        # 打擊（很輕，只是律動）
        for (B, kind) in self.perc:
            for beat in range(self.beats):
                tt = (B + beat) * self.spb
                for sub in (0, .5):
                    i0 = int((tt + sub * self.spb) * SR)
                    if kind == "brush":
                        h = noise_hit(.18, .06, 2500, 9000, self.rng) * (.035 if beat % 2 else .02)
                    elif kind == "shaker":
                        h = noise_hit(.08, .025, 4000, 12000, self.rng) * (.02 if sub else .028)
                    elif kind == "lofi":
                        if sub == 0 and beat in (0, 2):
                            h = kick(self.rng) * .16
                        elif sub == 0 and beat in (1, 3):
                            h = noise_hit(.2, .07, 1200, 6000, self.rng) * .05
                        else:
                            h = noise_hit(.05, .015, 6000, 13000, self.rng) * .018
                    else:
                        continue
                    if i0 + len(h) < n:
                        L[i0:i0 + len(h)] += h
                        R[i0:i0 + len(h)] += h
        for amb in self.c.get("amb", []):
            a = ambience(amb, self.total, self.rng)
            L[:len(a)] += a
            R[:len(a)] += np.roll(a, 400)
        # 殘響（指數衰減雜訊）
        rt = self.c.get("reverb", 2.4)
        m = int(rt * SR)
        tt = np.arange(m) / SR
        irs = []
        for ch in range(2):
            ir = self.rng.standard_normal(m) * np.exp(-6.9 * tt / rt)
            b, a = butter(1, 5000 / (SR / 2), btype="low")
            ir = lfilter(b, a, ir)
            ir[:int(.02 * SR)] = 0
            irs.append(ir / np.sqrt(np.sum(ir ** 2)))
        wet = self.c.get("wet", .32)
        Lw = fftconvolve(L, irs[0])[:n]
        Rw = fftconvolve(R, irs[1])[:n]
        L = L * (1 - wet * .5) + Lw * wet
        R = R * (1 - wet * .5) + Rw * wet
        # 去低頻轟鳴、音量標準化、柔和限幅、淡入淡出
        b, a = butter(1, 45 / (SR / 2), btype="high")
        L = lfilter(b, a, L)
        R = lfilter(b, a, R)
        rms = np.sqrt(np.mean(np.concatenate([L, R]) ** 2)) + 1e-9
        g = 10 ** (-20 / 20) / rms
        L = np.tanh(L * g * 1.1) / 1.1
        R = np.tanh(R * g * 1.1) / 1.1
        fi = int(3 * SR)
        fo = int(7 * SR)
        env = np.ones(n)
        env[:fi] = np.linspace(0, 1, fi)
        env[-fo:] = np.linspace(1, 0, fo) ** 1.5
        return np.stack([L * env, R * env], axis=1)


# ---------------------------------------------------------------- 30 首設定
def K(name):
    return {"C": 0, "Db": 1, "D": 2, "Eb": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "Ab": 8, "A": 9, "Bb": 10, "B": 11}[name]


TRACKS = [
    dict(title="山嵐晨光", key=K("D"), bpm=70, lead="piano", acc="piano", pattern="arp", progA="pop", progB="sad", pad=True, mvel=.5, avel=.24),
    dict(title="森林小徑", key=K("G"), bpm=80, lead="flute", acc="guitar", pattern="arp", progA="calm", progB="lift", bass="bass", amb=["birds"]),
    dict(title="午後陽光", key=K("F"), bpm=85, lead="piano", acc="epiano", pattern="block", progA="jazz", progB="fifties", seventh=True, bass="ubass", drums="brush"),
    dict(title="雲海", key=K("Eb"), bpm=60, lead="celesta", acc="pad", pattern="sustain", progA="drift", progB="sad", pad=False, avel=.3, reverb=3.6, wet=.45),
    dict(title="溪水輕吟", key=K("A"), bpm=72, lead="harp", acc="piano", pattern="arp", progA="fifties", progB="lift", amb=["stream"], avel=.22),
    dict(title="茶香時光", key=K("D"), bpm=70, lead="guzheng", acc="piano", pattern="sustain", progA="pent", progB="calm", penta=True, pad=True, avel=.2),
    dict(title="微風草原", key=K("C"), bpm=90, lead="whistle", acc="guitar", pattern="strum", progA="pop", progB="lift", bass="bass", drums="shaker"),
    dict(title="書香午後", key=K("Bb"), bpm=66, lead="cello", acc="piano", pattern="arp", progA="sad", progB="calm", range=(55, 72), avel=.24),
    dict(title="晨間散步", key=K("F"), bpm=95, lead="glock", acc="uke", pattern="strum", progA="fifties", progB="pop", bass="bass", drums="shaker", mvel=.45),
    dict(title="星光觀景台", key=K("E"), bpm=64, lead="celesta", acc="piano", pattern="arp", progA="drift", progB="sad", pad=True, reverb=3.2, wet=.4),
    dict(title="咖啡小憩", key=K("Eb"), bpm=80, lead="epiano", acc="epiano", pattern="sustain", progA="jazz", progB="minor", seventh=True, bass="ubass", drums="lofi", amb=["vinyl"], avel=.26),
    dict(title="山城小鎮", key=K("G"), bpm=150, meter=3, lead="accord", acc="guitar", pattern="waltz", progA="calm", progB="fifties", bass="bass", mvel=.42, avel=.3),
    dict(title="竹林清風", key=K("A"), bpm=62, lead="dizi", acc="pad", pattern="sustain", progA="pent", progB="drift", penta=True, amb=["birds"], mvel=.45, reverb=3.0, wet=.4),
    dict(title="溫暖陪伴", key=K("C"), bpm=68, lead="piano", acc="strings", pattern="sustain", progA="fifties", progB="lift", avel=.22, bass="bass", bass5=False),
    dict(title="花園小徑", key=K("F"), bpm=76, lead="musicbox", acc="strings", pattern="sustain", progA="pop", progB="calm", avel=.2, range=(72, 89)),
    dict(title="海風", key=K("D"), bpm=88, lead="flute", acc="guitar", pattern="bossa", progA="jazz", progB="fifties", seventh=True, bass="ubass", drums="shaker", amb=["ocean"]),
    dict(title="慢慢來", key=K("G"), bpm=58, lead="piano", acc="piano", pattern="sustain", progA="calm", progB="sad", avel=.22, mvel=.5),
    dict(title="雨後彩虹", key=K("Bb"), bpm=82, lead="marimba", acc="piano", pattern="arp", progA="lift", progB="pop", amb=["rain"], avel=.2),
    dict(title="山谷回音", key=K("E"), bpm=70, lead="guitar", acc="pad", pattern="sustain", progA="drift", progB="calm", reverb=3.8, wet=.5, avel=.3),
    dict(title="學習之光", key=K("D"), bpm=80, lead="piano", acc="strings", pattern="sustain", progA="canon", progB="lift", bass="cello", bass5=False, avel=.2, bvel=.3),
    dict(title="午睡時分", key=K("F"), bpm=60, lead="musicbox", acc="harp", pattern="arp", progA="calm", progB="fifties", avel=.18, range=(72, 86), mvel=.4),
    dict(title="小溪邊野餐", key=K("G"), bpm=92, lead="whistle", acc="uke", pattern="strum", progA="pop", progB="calm", bass="bass", drums="shaker", amb=["stream"]),
    dict(title="秋日楓紅", key=K("A"), bpm=66, lead="cello", acc="piano", pattern="arp", progA="minor", progB="sad", range=(55, 72), avel=.22),
    dict(title="晨露", key=K("C"), bpm=72, lead="piano", acc="pad", pattern="sustain", progA="drift", progB="pop", range=(72, 88), mvel=.42),
    dict(title="微笑的日子", key=K("Bb"), bpm=90, lead="jazzgtr", acc="epiano", pattern="bossa", progA="jazz", progB="fifties", seventh=True, bass="ubass", drums="brush"),
    dict(title="林間鳥語", key=K("D"), bpm=74, lead="flute", acc="guitar", pattern="arp", progA="calm", progB="drift", amb=["birds"], avel=.22),
    dict(title="寧靜港灣", key=K("Eb"), bpm=64, lead="epiano", acc="pad", pattern="sustain", progA="sad", progB="drift", seventh=True, amb=["ocean"], avel=.3),
    dict(title="溫泉山莊", key=K("G"), bpm=62, lead="erhu", acc="piano", pattern="arp", progA="pent", progB="minor", penta=True, range=(62, 79), avel=.2, mvel=.42),
    dict(title="一起前進", key=K("C"), bpm=84, lead="piano", acc="strings", pattern="sustain", progA="lift", progB="canon", bass="bass", drums="shaker", avel=.2),
    dict(title="夕陽山頭", key=K("F"), bpm=60, lead="horn", acc="piano", pattern="arp", progA="fifties", progB="calm", pad=True, range=(60, 77), avel=.22, mvel=.42),
]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "assets", "bgm")
    only = [int(x) for x in sys.argv[2].split(",")] if len(sys.argv) > 2 else None
    os.makedirs(out, exist_ok=True)
    meta = []
    for i, cfg in enumerate(TRACKS, 1):
        cfg = dict(cfg)
        cfg.setdefault("seed", 1000 + i * 37)
        name = "bgm%02d" % i
        meta.append({"file": name + ".ogg", "title": cfg["title"]})
        if only and i not in only:
            continue
        song = Song(cfg)
        song.compose()
        audio = song.render()
        wav = os.path.join(out, name + ".wav")
        wavfile.write(wav, SR, (audio * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "2", os.path.join(out, name + ".ogg")], check=True)
        os.remove(wav)
        print("%s %s %.0f 秒 %d 個音" % (name, cfg["title"], song.total, len(song.ev)), flush=True)
    with open(os.path.join(out, "tracks.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
