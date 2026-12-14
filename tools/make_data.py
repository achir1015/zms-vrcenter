#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""資料助秘VR研習學習中心 — 內建資料產生器

1. 照服員學科題庫（zms-care-quiz 內建 897 題＋解說）→ assets/data/quiz.json
2. 技術士術科 8 單元（zms-skillcai 單元：情境、用物、稽核步驟、測驗）→ assets/data/skill_units.json
3. 音樂欣賞區曲目（眼動鼠寶島卡車自製原創曲，挑 9 首輕柔的）→ assets/music/

用法：python -I tools/make_data.py
"""
import gzip
import json
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
QUIZ_SRC = Path(r"E:/照顧服務員學科/zms-care-quiz/assets/seed/bank.json.gz")
SKILL_SRC = Path(r"E:/長期照顧服務員技術士考試/zms-skillcai/assets")
MUSIC_SRC = Path(r"E:/眼動鼠之歐卡 2/eyemouse-truck/assets/music")
MUSIC_PICK = [2, 4, 6, 7, 9, 11, 12, 17, 20]


def make_quiz():
    d = json.load(gzip.open(QUIZ_SRC))
    units = {u["code"]: u["name"] for u in d["qb_unit"]}
    qs = []
    for q in d["qb_question"]:
        if q.get("deleted") or not q.get("active"):
            continue
        text = " ".join([q["stem"], q["opt1"], q["opt2"], q["opt3"], q["opt4"]])
        if "[[img:" in text:      # VR 內不顯示圖形題
            continue
        qs.append({
            "id": q["id"], "u": q["unit"],
            "q": q["stem"].strip(),
            "o": [q["opt1"].strip(), q["opt2"].strip(), q["opt3"].strip(), q["opt4"].strip()],
            "a": int(q["answer"]),
            "e": (q.get("explain_text") or "").strip(),
        })
    out = {"units": units, "questions": qs}
    p = ROOT / "assets/data/quiz.json"
    p.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print("quiz", len(qs), p.stat().st_size // 1024, "KB")


def make_skill():
    units = []
    for i in range(8):
        code = "%02d" % i
        u = json.loads((SKILL_SRC / "units" / f"{code}.json").read_text(encoding="utf-8"))
        film = json.loads((SKILL_SRC / "film" / f"{code}.json").read_text(encoding="utf-8"))
        steps = [re.sub(r"\s+", " ", a["text"]).strip() for a in u.get("audit", [])]
        quiz = []
        for q in u.get("quiz", [])[:5]:
            if isinstance(q, dict) and "q" in q:
                quiz.append(q)
        exam = u.get("exam", {}) or {}
        units.append({
            "id": code, "title": u["title"], "story": u.get("story_title", ""),
            "summary": u.get("summary", ""),
            "situation": exam.get("situation", ""), "task": exam.get("task", ""),
            "supplies": exam.get("supplies", ""), "time": exam.get("time", ""),
            "steps": steps, "quiz": quiz,
            "video": f"res://assets/video/skill_{code}.ogv",
            "duration": film.get("duration", 0),
            "scenes": film.get("scenes", []),
        })
    p = ROOT / "assets/data/skill_units.json"
    p.write_text(json.dumps(units, ensure_ascii=False, indent=1), encoding="utf-8")
    print("skill units", len(units), [len(u["steps"]) for u in units], [len(u["quiz"]) for u in units])


def copy_music():
    meta = json.loads((MUSIC_SRC / "tracks.json").read_text(encoding="utf-8"))
    out = []
    dst = ROOT / "assets/music"
    dst.mkdir(parents=True, exist_ok=True)
    for n in MUSIC_PICK:
        t = meta[n - 1]
        shutil.copy2(MUSIC_SRC / t["file"], dst / t["file"])
        out.append(t)
    (dst / "tracks.json").write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
    print("music", len(out))


if __name__ == "__main__":
    make_quiz()
    make_skill()
    copy_music()
