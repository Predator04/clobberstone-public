#!/usr/bin/env bash
# The frame benchmark at Fancy, Balanced and Fast: the menu, then a 4-CPU demo fight on every stage, measured
# mid-fight with vsync off (game/tests/frame_bench.gd). Each level runs in its own process, because a level's edge
# smoothing can only be chosen at start-up (game/view/boot.gd). About 6 minutes; keep the screen on and don't use
# the PC meanwhile. Usage (Git Bash): bash tools/frame_bench.sh [seconds per stage, default 4]
# Report: tools/frame_bench_report_fight.txt
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="$ROOT/tools/Godot_v4.7.2-stable_win64_console.exe"
OUT="$ROOT/tools/frame_bench_report_fight.txt"
TMP="$ROOT/tools/full_test_tmp"
mkdir -p "$TMP"
cd "$ROOT/game" || exit 1
: > "$OUT"
for L in 2 1 0; do
  GFX_LEVEL=$L "$G" --path . --resolution 1920x1080 --script res://tests/frame_bench.gd -- "$(cygpath -m "$TMP/bench_$L.txt")" "${1:-4}" > "$TMP/bench_$L.log" 2>&1
  python -c "import sys;sys.stdout.write(open(sys.argv[1],encoding='utf-8',errors='replace').read())" "$TMP/bench_$L.txt" >> "$OUT"
done
python - "$OUT" <<'PY'
import io, re, sys
for l in io.open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines():
    m = re.match(r"(.{0,22}).*?\| (\d+) fps  avg ([\d.]+) ms  p95 ([\d.]+)  worst ([\d.]+).*?(\d+) frames over 40 ms \| gpu ([\d.]+) ms \| draws (\d+)  tris (\d+)k  vram (\d+)", l)
    if m: print("%-22s %4s fps  avg %s ms  p95 %s  worst %s  slow frames %s  gpu %s ms  draws %s  vram %s MB" % (m.group(1), m.group(2), m.group(3), m.group(4), m.group(5), m.group(6), m.group(7), m.group(8), m.group(10)))
    elif l.startswith("----"): print(l)
PY
