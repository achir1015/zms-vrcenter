#!/bin/bash
# 把影片轉成 Godot 可播放的 Ogg Theora（854x480，VR 內大螢幕夠用）
# 來源：技術士 CAI 的 8 支寫實 AI 影片＋學習中心導覽影片
set -e
cd "$(dirname "$0")/.."
SRC="/e/長期照顧服務員技術士考試/zms-skillcai/assets/film"
OUT=assets/video
mkdir -p $OUT
for i in 00 01 02 03 04 05 06 07; do
  [ -f $OUT/skill_$i.ogv ] && continue
  ffmpeg -hide_banner -loglevel error -y -i "$SRC/$i.mp4" -vf "scale=854:-2,fps=24" -c:v libtheora -q:v 6 -c:a libvorbis -q:a 3 -ac 2 -ar 44100 $OUT/skill_$i.ogv
  echo done $i
done
[ -f $OUT/center_tour.ogv ] || ffmpeg -hide_banner -loglevel error -y -i "../gemini_generated_video_d8dac047.mp4" -vf "scale=1280:-2" -c:v libtheora -q:v 8 -c:a libvorbis -q:a 4 $OUT/center_tour.ogv
ls -la $OUT
[ -f $OUT/center_view.ogv ] || ffmpeg -hide_banner -loglevel error -y -i "../gemini_generated_video_6df47393.mp4" -vf "scale=1280:-2" -c:v libtheora -q:v 8 -c:a libvorbis -q:a 4 $OUT/center_view.ogv
