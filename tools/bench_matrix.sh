#!/usr/bin/env bash
# The game's own benchmark (Options > GRAPHICS SETTINGS > BENCHMARK) run once per renderer and preset on the built
# exe, for a table of what this machine does. About 35 s each. The player's own benchmark.txt is left as it was.
# Usage (Git Bash): bash tools/bench_matrix.sh [exe] ["<driver> <method> <preset>" ...]
#   Report: tools/bench_matrix.txt
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EXE="${1:-$ROOT/build/release/Clobberstone.exe}"
[ $# -gt 0 ] && shift
U="$APPDATA/Godot/app_userdata/Clobberstone"
OUT="$ROOT/tools/bench_matrix.txt"
TMP="$ROOT/tools/full_test_tmp"
[ -f "$EXE" ] || { echo "no exe at $EXE (build one: tools/build_exe.sh)"; exit 1; }
if [ $# -eq 0 ]; then
  set -- "vulkan forward_plus low" "vulkan forward_plus medium" "vulkan forward_plus high" "vulkan mobile medium" "d3d12 forward_plus medium" "d3d12 mobile medium" "d3d12 forward_plus low"
fi
[ -f "$U/benchmark.txt" ] && cp "$U/benchmark.txt" "$TMP/benchmark_keep.txt"
echo "== $(date '+%Y-%m-%d %H:%M')  $(basename "$EXE")" | tee -a "$OUT"
for combo in "$@"; do
  set -- $combo
  rm -f "$U/benchmark.txt"
  timeout 120 "$EXE" --rendering-driver "$1" --rendering-method "$2" -- --demo --bench --stage=2 --items=2 --p1=0 --cpus=5,3,8 --gfx=$3 --bench-quit > "$TMP/bench_matrix_run.log" 2>&1
  if [ -f "$U/benchmark.txt" ]; then echo "$1 $2 $3:  $(tail -n 1 "$U/benchmark.txt" | cut -d'|' -f2-4)" | tee -a "$OUT"
  else echo "$1 $2 $3:  no result (rc $?)" | tee -a "$OUT"; fi
done
rm -f "$U/benchmark.txt"
[ -f "$TMP/benchmark_keep.txt" ] && mv "$TMP/benchmark_keep.txt" "$U/benchmark.txt"
