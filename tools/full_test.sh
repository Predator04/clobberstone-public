#!/usr/bin/env bash
# Every automatic check in one go (about 15 minutes). Usage (Git Bash): bash tools/full_test.sh [quick]
#   logic:   parse, sim, fairness, roster, items, progress, drives, models, replays, modes, tutorial, adventure, soak
#   online:  a 4-player rollback match on three stages (checksums must agree), the back-to-lobby scenarios
#   drawing: a 25 s four-CPU fight on every stage and the item pile (script errors in the view code)
#   "quick" skips online and the fights.
# Log: tools/full_test_log.txt   Summary: tools/full_test_summary.txt
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
G="$ROOT/tools/Godot_v4.7.2-stable_win64_console.exe"
LOG="$ROOT/tools/full_test_log.txt"
SUM="$ROOT/tools/full_test_summary.txt"
TMP="$ROOT/tools/full_test_tmp"
mkdir -p "$TMP/bin"
printf '#!/usr/bin/env bash\nexec "%s" "$@"\n' "$G" > "$TMP/bin/godot"   # the net scripts call plain "godot"
chmod +x "$TMP/bin/godot"
export PATH="$TMP/bin:$PATH"
cd "$ROOT/game" || exit 1
: > "$LOG"; : > "$SUM"
# the player's own saves must come out of the tests untouched (Progress.debug_run / PROGRESS_FILE): checked at the end
UDIR="${APPDATA:-$HOME/AppData/Roaming}/Godot/app_userdata/Clobberstone"
sumof() { if [ -f "$1" ]; then md5sum "$1" | cut -d' ' -f1; else echo none; fi; }
PROG0=$(sumof "$UDIR/progress.cfg"); SETT0=$(sumof "$UDIR/settings.cfg")
run() {  # name, then the command
  local name=$1; shift
  echo "===== $name" >> "$LOG"
  local t0=$SECONDS
  "$@" >> "$LOG" 2>&1
  local rc=$?
  echo "===== end $name rc=$rc $((SECONDS - t0))s" >> "$LOG"
}
"$G" --headless --path . --import >> "$LOG" 2>&1
run model_textures python "$ROOT/tools/compress_prop_textures.py" --check   # (a new Tripo model's textures import uncompressed: 22 MB of video memory each)
run import_files python "$ROOT/tools/check_import_tracked.py"   # (import settings missing from the repo = GitHub builds with defaults)
for t in parse_check sim_test sim_golden_test objs_test rail_test manor_test canopy_test scrap_test aqua_test old_upgrades_test old_upgrades2_test old_upgrades3_test fairness_test roster_test items_test progress_test drive_test model_check replay_test perf_guard_test handheld_test captions_test hold_assist_test input_seats_test intro_cards_test join_pad_test save_robust_test training_test pad_menu_test; do
  run $t "$G" --headless --path . --script res://tests/$t.gd
done
run records_test "$G" --path . --resolution 1280x720 --script res://tests/records_test.gd   # (a decided match counts in RECORDS)
run bench_test "$G" --path . --resolution 1280x720 --script res://tests/bench_test.gd   # (in a window: the benchmark from the menu and back, about 40 s)
run modes_arcade "$G" --headless --path . --fixed-fps 60 --script res://tests/modes_probe.gd -- --arcade --remix --coop --p2=3
run modes_versus "$G" --headless --path . --fixed-fps 60 --script res://tests/modes_probe.gd -- --solo --respawn=1 --time=90
run tutorial_probe "$G" --headless --path . --fixed-fps 60 --script res://tests/tutorial_probe.gd
ADV_NODES=4 run adventure_test "$G" --headless --path . --fixed-fps 60 --script res://tests/adventure_test.gd
SOAK_TICKS=6000 run soak "$G" --headless --path . --script res://tests/soak_test.gd
if [ "${1:-}" != "quick" ]; then
  for s in 0 1 4 6 7 8 9 10 11 12; do   # (1: Gearworks Foundry, the ladle (2 and 3, the bell and the cart: the two runs below); 6: Frostpeak, the snowball cannon; 7: Clawtrap Arcade, the bumpers; 8: Rail Runner, the stage objects online; 9: Hollowmoor Manor, trapdoors and bookcases; 10: Canopy Village, bridges, zip line, mushrooms; 11: Scrapjaw Yard, the magnet crane, crusher and conveyor; 12: Tidewater Aquarium, the flood, tanks, geysers and clam)
    run "net stage $s" bash tests/net_test.sh 4 "--stage=$s" "$TMP/net_$s" 2400
  done
  run "net new rules" bash tests/net_test.sh 4 "--stage=2 --mutators=192" "$TMP/net_rules" 2400   # SIDESTEP + NO STONES on (Sim.MUT_*)
  run "net party mode" bash tests/net_test.sh 4 "--stage=3 --party=2" "$TMP/net_party" 2400   # King of the Hill
  run lobby bash "$ROOT/tools/lobby_test.sh" "$TMP/lobby"
  echo "----- lobby report" >> "$LOG"; python -c "import sys;print(open(sys.argv[1]).read())" "$TMP/lobby/report.txt" >> "$LOG" 2>&1
  for s in 0 1 2 3 4 5 6 7 8 9 10 11 12; do
    run "demo stage $s" "$G" --path . --resolution 1280x720 --quit-after 1600 -- --demo --stage=$s --items=2
  done
  for n in 14 15 16; do
    run "gear test $n" "$G" --path . --resolution 1280x720 --quit-after 600 -- --stage=2 --gear-test=$n --seats=4 --p3=6 --p4=8
  done
fi
PROG1=$(sumof "$UDIR/progress.cfg"); SETT1=$(sumof "$UDIR/settings.cfg")
echo "progress.cfg touched: $([ "$PROG0" = "$PROG1" ] && echo no || echo YES)   settings.cfg touched: $([ "$SETT0" = "$SETT1" ] && echo no || echo YES)" >> "$LOG"
python - "$LOG" > "$SUM" <<'EOF'
import re, sys, io
txt = io.open(sys.argv[1], encoding="utf-8", errors="replace").read()
parts = re.split(r"^===== (?!end )(.+)$", txt, flags=re.M)
keys = re.compile(r"MODEL TEXTURES|PARSE CHECK|PERF GUARD|ALL PASS|RAIL TEST|MANOR TEST|CANOPY TEST|SCRAP TEST|AQUA TEST|UPGRADES TEST|FAIRNESS|ROSTER|SOAK|ITEMS|DRIVES|MODELS|PROGRESS TEST|REPLAY TEST|MODES PROBE|ADVENTURE TEST:|TUTORIAL|RESULT|DESYNC|\[PASS\]|\[FAIL\]|FAILED|SPREAD")
bad = 0
for i in range(1, len(parts), 2):
    name, body = parts[i].strip(), parts[i + 1]
    errs = len(re.findall(r"SCRIPT ERROR|Parse Error", body))
    hitches = re.findall(r"\[hitch\] (\d+) ms", body)   # frames over 40 ms in a fight (main.gd prints them)
    bad += errs
    rc = re.search(r"===== end .* rc=(\d+) (\d+)s", body)
    hits = [l.strip()[:150] for l in body.splitlines() if keys.search(l) and not l.startswith("  ok")]
    seen = []
    sums = re.findall(r"RESULT .*?checksum@\d+=(-?\d+)", body)
    if sums:   # an online match: every player's end checksum must be the same number
        hits = ["%d players, %s, desyncs %d" % (len(sums), "checksums agree" if len(set(sums)) == 1 else "CHECKSUMS DIFFER", len(re.findall(r"DESYNC", body)))]
    for h in hits:
        if h not in seen: seen.append(h)
    if name.startswith("demo stage"): seen.append("hitches over 40 ms: %d%s" % (len(hitches), " (worst %s ms)" % max(map(int, hitches)) if hitches else ""))
    print("%-16s rc=%s %4ss errors=%d  %s" % (name, rc.group(1) if rc else "?", rc.group(2) if rc else "?", errs, " | ".join(seen[-4:])))
    if errs:
        for m in re.finditer(r"(SCRIPT ERROR|Parse Error)[^\n]*\n[^\n]*", body):
            print("     ", m.group(0).replace("\n", " ")[:230])
            break
print("TOTAL script errors:", bad)
for l in txt.splitlines():
    if l.startswith("progress.cfg touched:"): print(l)
EOF
python -c "import sys;print(open(sys.argv[1]).read())" "$SUM"
