#!/usr/bin/env bash
# Usage: tests/net_test.sh <players> "<extra args>" <logdir>
# Starts a host and players-1 clients on localhost with CPU-driven inputs and prints each RESULT.
set -u
P=$1; EXTRA=$2; LOG=$3; FRAMES=${4:-3600}
mkdir -p "$LOG"
PORT=$((7000 + RANDOM % 2000))
timeout 700 godot --headless --path . -- --host --port=$PORT --players=$P --bot --quit-at=$FRAMES $EXTRA > "$LOG/host.log" 2>&1 &
sleep 1
for i in $(seq 1 $((P-1))); do
  timeout 700 godot --headless --path . -- --join=127.0.0.1 --port=$PORT --bot --quit-at=$FRAMES $EXTRA > "$LOG/client$i.log" 2>&1 &
  sleep 0.3
done
wait
grep -h "RESULT" "$LOG"/*.log
grep -h "DESYNC\|SCRIPT ERROR" "$LOG"/*.log | head -5
