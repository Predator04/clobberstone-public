#!/usr/bin/env bash
# How long the built game takes from double-click to its first frames on each way of drawing, the first time ever
# (the game's shader cache cleared: it is rebuilt as the game runs) and every time after (cache kept).
# Direct3D 12 has to convert every shader on a first start; Vulkan does not.
# The graphics driver keeps a cache of its own that this can't clear, so a truly new PC is somewhat slower.
# Usage (Git Bash): bash tools/start_time_test.sh [exe, default build/release/Clobberstone.exe]
#   Report: tools/start_time_report.txt
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EXE="${1:-$ROOT/build/release/Clobberstone.exe}"
U="$APPDATA/Godot/app_userdata/Clobberstone"
TMP="$ROOT/tools/full_test_tmp"
OUT="$ROOT/tools/start_time_report.txt"
mkdir -p "$TMP"
[ -f "$EXE" ] || { echo "no exe at $EXE (build one: tools/build_exe.sh)"; exit 1; }
echo "== $(date '+%Y-%m-%d %H:%M')  $(basename "$EXE") $(stat -c %s "$EXE") bytes" | tee -a "$OUT"
for combo in "vulkan forward_plus" "vulkan mobile" "d3d12 forward_plus" "d3d12 mobile"; do
  set -- $combo
  line="$1 / $2:"
  for mode in first later later; do
    if [ "$mode" = "first" ]; then rm -rf "$U/shader_cache" "$U/vulkan"; fi
    t0=$(date +%s%N)
    timeout 300 "$EXE" --rendering-driver "$1" --rendering-method "$2" --quit-after 30 > "$TMP/start_$1_$2_$mode.log" 2>&1
    rc=$?
    ms=$(( ($(date +%s%N) - t0) / 1000000 ))
    line="$line  $mode ${ms} ms (rc $rc)"
  done
  echo "$line" | tee -a "$OUT"
done
