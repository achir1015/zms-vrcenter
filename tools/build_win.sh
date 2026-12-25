#!/usr/bin/env bash
# 匯出 Windows 版＋Inno 安裝程式＋免安裝 zip，輸出到 ../build/release
# 用法：bash tools/build_win.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(cd .. && pwd)"
GODOT="/e/從零建置 Godot 賽車遊戲/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
ISCC="$LOCALAPPDATA/Programs/Inno Setup 6/ISCC.exe"; [ -f "$ISCC" ] || ISCC="/e/AI Agent/Claude Code/tools/InnoSetup6/ISCC.exe"
VERSION="$(grep -E '^config/version=' project.godot | cut -d'"' -f2)"
REL="$ROOT/build/release"
mkdir -p "$REL" "$ROOT/build/windows"
echo "== v$VERSION"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release "Windows" "$ROOT/build/windows/ZMSVRCenter.exe" 2>&1 | grep -E "ERROR" || true
rm -f "$REL/ZMSVRCenter-Setup.exe"      # 先刪舊檔，打包失敗才不會誤用上一版
for i in 1 2 3; do
  (cd platform/windows && "$ISCC" //Q //DAppVersion="$VERSION" installer.iss) && break
  echo "ISCC 失敗，重試 $i"; sleep 3
done
[ -f "$REL/ZMSVRCenter-Setup.exe" ] || { echo "安裝程式打包失敗"; exit 1; }
rm -f "$REL/ZMSVRCenter-Windows-portable.zip"
(cd "$ROOT/build/windows" && powershell -NoProfile -Command "Compress-Archive -Path ZMSVRCenter.exe -DestinationPath '$(cygpath -w "$REL")\ZMSVRCenter-Windows-portable.zip'")
ls -la "$REL"
