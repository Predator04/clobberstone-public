#!/usr/bin/env bash
# Back-to-the-lobby check (headless bots, ~1.5 min). Report: $OUT/report.txt
#  A 2p_lobby_rejoin:   match 1 -> host goes BACK TO LOBBY at frame 500 (and changes the stage) -> the client picks
#                       another fighter and READYs -> match 2 (new gen) runs to frame 1300; checksums must agree.
#  B 3p_drop_then_join: a client drops out of match 1 (CPU takes over), a new player connects mid-match and waits,
#                       the host goes back to the lobby at frame 1500 -> the newcomer gets the free seat -> match 2.
#                       While waiting the newcomer WATCHES match 1: its checksums must match the host's at each frame.
#  The JOIN address is given as " http://127.0.0.1:PORT/ " with a wrong --port, to check the address parsing too.
set -u
OUT=${1:-/tmp/lobby_test}; mkdir -p "$OUT"
cd "$(dirname "$0")/../game"
: > "$OUT/report.txt"
check() {  # name dir want_results
  local name=$1 d=$2 want=$3
  sums=$(grep -ho "checksum@[0-9]*=-\?[0-9]*" "$d"/*.log | cut -d= -f2)
  cnt=$(echo "$sums" | grep -c .); uniq=$(echo "$sums" | sort -u | grep -c .)
  lob=$(grep -l "LOBBYTEST match gen=1" "$d"/*.log | wc -l)
  des=$(cat "$d"/*.log | grep -c "DESYNC"); err=$(cat "$d"/*.log | grep -c "SCRIPT ERROR\|Parse Error")
  ok=FAIL; if [ "$cnt" -eq "$want" ] && [ "$uniq" -eq 1 ] && [ "$lob" -eq "$want" ] && [ "$des" -eq 0 ] && [ "$err" -eq 0 ]; then ok=PASS; fi
  echo "[$ok] $name results $cnt/$want same=$([ "$uniq" -eq 1 ] && echo yes || echo no) second-match $lob/$want desyncs $des errors $err" >> "$OUT/report.txt"
}
# A
d="$OUT/2p_lobby_rejoin"; rm -rf "$d"; mkdir -p "$d"; port=$((7100 + RANDOM % 1800))
timeout 200 godot --headless --path . -- --host --port=$port --players=2 --bot --lobby-test=500 --quit-at=1300 > "$d/host.log" 2>&1 &
sleep 1.5
timeout 200 godot --headless --path . -- --join=" http://127.0.0.1:$port/ " --port=9999 --bot --quit-at=1300 > "$d/client1.log" 2>&1 &
wait
check 2p_lobby_rejoin "$d" 2
# B
d="$OUT/3p_drop_then_join"; rm -rf "$d"; mkdir -p "$d"; port=$((7100 + RANDOM % 1800))
timeout 240 godot --headless --path . -- --host --port=$port --players=3 --bot --lobby-test=1500 --quit-at=2300 > "$d/host.log" 2>&1 &
sleep 1.5
timeout 240 godot --headless --path . -- --join=127.0.0.1:$port --bot --quit-at=2300 > "$d/client1.log" 2>&1 &
sleep 0.4
timeout 240 godot --headless --path . -- --join=127.0.0.1:$port --bot --quit-at=2300 > "$d/dropper.log" 2>&1 &
drop=$!
for i in $(seq 1 120); do grep -q "Match started" "$d/dropper.log" 2>/dev/null && break; sleep 0.5; done   # (wait for match 1)
sleep 3; kill $drop 2>/dev/null; pkill -P $drop 2>/dev/null
sleep 2
timeout 240 godot --headless --path . -- --join=127.0.0.1:$port --bot --quit-at=2300 > "$d/client3.log" 2>&1 &
wait
mv "$d/dropper.log" "$d/dropper.txt"   # (no RESULT expected from it)
check 3p_drop_then_join "$d" 3
grep -q "waiting to join after this match" "$d/host.log" && echo "      newcomer waited during match 1: yes" >> "$OUT/report.txt" || echo "      newcomer waited during match 1: NO" >> "$OUT/report.txt"
# the newcomer watched match 1: every frame it checked must match the host's confirmed-only copy at that frame
sp_n=0; sp_bad=0
while read -r f v; do
  sp_n=$((sp_n + 1))
  hv=$(grep -o "SPECHOST specsum@$f=-\?[0-9]*" "$d/host.log" | head -1 | cut -d= -f2)
  [ "$hv" = "$v" ] || sp_bad=$((sp_bad + 1))
done < <(grep -o "SPEC specsum@[0-9]*=-\?[0-9]*" "$d/client3.log" | sed 's/SPEC specsum@//; s/=/ /')
echo "      newcomer watched match 1: $sp_n frames checked, $sp_bad off" >> "$OUT/report.txt"
if [ "$sp_n" -lt 2 ] || [ "$sp_bad" -gt 0 ]; then sed -i 's/^\[PASS\] 3p_drop_then_join/[FAIL] 3p_drop_then_join/' "$OUT/report.txt"; fi
p=$(grep -c "^\[PASS\]" "$OUT/report.txt")
echo "LOBBY TEST: $p / 2 passed" >> "$OUT/report.txt"
cat "$OUT/report.txt"
