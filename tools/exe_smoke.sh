#!/usr/bin/env bash
# A smoke test of the BUILT game (the one-file exe, where tests/ and a few folders are left out of the pack): every
# menu screen opened once, a four-CPU demo fight on every stage, and the special fights (party modes, the bosses,
# training, the tutorial). Anything the exported game is missing shows up as an error line here and nowhere else.
# Usage (Git Bash): bash tools/exe_smoke.sh [exe, default build/release/Clobberstone.exe]
#   Report: tools/exe_smoke.txt     Debug / screenshot runs: nothing is added to the player's records.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EXE="${1:-$ROOT/build/release/Clobberstone.exe}"
TMP="$ROOT/tools/full_test_tmp/exe_smoke"
OUT="$ROOT/tools/exe_smoke.txt"
mkdir -p "$TMP"
[ -f "$EXE" ] || { echo "no exe at $EXE (build one: tools/build_exe.sh)"; exit 1; }
W="$(cygpath -w "$TMP")"
# The special runs' throwaway pictures go to a folder with no space in its path: their arguments are split on
# spaces. With the project in a folder whose name has a space ("My Game"), a split path once saved a picture as a
# file named after the folder's first word ("My") next to it, and Windows then tried to run that picture on every
# start of Godot from the project ("CreateProcess failed, error 193"). 2026-11-27.
SHOTS="$(cygpath -w /tmp)"   # (not $S: the menu loop below uses S)
echo "== $(date '+%Y-%m-%d %H:%M')  $(basename "$EXE") $(stat -c %s "$EXE") bytes" > "$OUT"
bad=0
check() {   # name, log: errors other than the two lines every quit of a built game prints
  local n
  n=$(grep -E "ERROR|SCRIPT ERROR" "$2" | grep -v -E "resources still in use at exit|ObjectDB instances were leaked" | wc -l)
  if [ "$n" -gt 0 ] || [ "$3" != "0" ]; then
    bad=$((bad + 1))
    echo "$1: rc=$3, $n error lines" >> "$OUT"
    grep -E "ERROR|SCRIPT ERROR" "$2" | grep -v -E "resources still in use at exit|ObjectDB instances were leaked" | head -n 3 | cut -c1-220 >> "$OUT"
  else
    echo "$1: ok" >> "$OUT"
  fi
}
for S in title select select2 select4 select_pads stage mutators loading loading2 options access graphics controls arcade adventure adventure_shop adventure_bench adventure_event adventure_altar adventure_merchant adventure_start adventure_end online online_kb online_err extras challenges shop wardrobe daily jukebox gallery ending_page theater records album workshop; do
  rm -f "$TMP/menu_$S.png"
  MENU_SCREEN=$S MENU_SHOT="$W\\menu_$S.png" timeout 60 "$EXE" --resolution 1280x720 --quit-after 900 > "$TMP/menu_$S.log" 2>&1
  rc=$?
  [ -f "$TMP/menu_$S.png" ] || rc="no picture"
  check "menu $S" "$TMP/menu_$S.log" "$rc"
  rm -f "$TMP/menu_$S.png"
done
for s in 0 1 2 3 4 5 6 7; do
  timeout 90 "$EXE" --resolution 1280x720 --quit-after 1300 -- --demo --stage=$s --items=2 > "$TMP/demo_$s.log" 2>&1
  check "demo fight, stage $s" "$TMP/demo_$s.log" "$?"
done
i=0
for A in "--demo --stage=3 --party=1" "--demo --stage=3 --party=2" "--demo --stage=3 --party=3" "--local --training --stage=0 --ui-shot=$SHOTS\\smoke_x.png --ui-shot-at=8" "--local --tutorial --ui-shot=$SHOTS\\smoke_x.png --ui-shot-at=8" "--local --arcade --boss --ui-shot=$SHOTS\\smoke_x.png --ui-shot-at=14" "--local --survival --ui-shot=$SHOTS\\smoke_x.png --ui-shot-at=10" "--local --stage=2 --match-over-test --ui-shot=$SHOTS\\smoke_x.png --ui-shot-at=12" "--local --arcade --ending-test --p1=0 --ui-shot=$SHOTS\\smoke_x.png --ui-shot-at=8" "--local --arcade --route-test --p1=0 --ui-shot=$SHOTS\\smoke_x.png --ui-shot-at=7"; do
  i=$((i + 1))
  timeout 90 "$EXE" --resolution 1280x720 --quit-after 1300 -- $A > "$TMP/special_$i.log" 2>&1
  check "special: ${A%% --ui-shot*}" "$TMP/special_$i.log" "$?"
done
rm -f /tmp/smoke_x.png
echo "$bad not ok" >> "$OUT"
grep -v ": ok$" "$OUT"
