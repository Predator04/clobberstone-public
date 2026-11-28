"""Is the graphics card's memory full? Runs a demo fight and reads, every two seconds, how much of the game's
graphics memory Windows has put on the card (dedicated) and how much it has had to put in ordinary memory instead
(shared: many times slower to draw from), next to the graphics card's time per frame.
A card whose memory other programs have filled (an AI image tool holding its models, a second game, a browser
with many tabs) shows up here as shared memory in use and slow frames.
    python tools/vram_watch.py [vulkan|d3d12] [stage, default 0] [seconds, default 24]
Report: tools/vram_watch.txt (appended).  Starts and closes its own copy of the game only.
"""
import os
import re
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.join(ROOT, "tools", "Godot_v4.7.2-stable_win64_console.exe")
TMP = os.path.join(ROOT, "tools", "full_test_tmp")
driver = sys.argv[1] if len(sys.argv) > 1 else "vulkan"
stage = sys.argv[2] if len(sys.argv) > 2 else "0"
secs = int(sys.argv[3]) if len(sys.argv) > 3 else 24


def ps(cmd):
    return subprocess.run(["powershell", "-NoProfile", "-Command", cmd], capture_output=True, text=True).stdout


def card():
    out = subprocess.run(["nvidia-smi", "--query-gpu=memory.used,memory.total", "--format=csv,noheader,nounits"], capture_output=True, text=True).stdout
    try:
        a, b = [int(x) for x in out.strip().split(",")]
        return a, b
    except ValueError:
        return -1, -1


def process_memory(pid):
    """(dedicated MB, shared MB) Windows counts for one process."""
    out = ps("(Get-Counter -Counter '\\GPU Process Memory(pid_%d*)\\Dedicated Usage','\\GPU Process Memory(pid_%d*)\\Shared Usage' -ErrorAction SilentlyContinue).CounterSamples | ForEach-Object { \"$($_.Path)|$($_.CookedValue)\" }" % (pid, pid))
    ded = sha = 0.0
    for line in out.splitlines():
        if "|" not in line:
            continue
        path, val = line.rsplit("|", 1)
        try:
            v = float(val) / 1048576.0
        except ValueError:
            continue
        if "dedicated usage" in path.lower():
            ded += v
        elif "shared usage" in path.lower():
            sha += v
    return ded, sha


lines = []


def say(s):
    lines.append(s)
    print(s, flush=True)


used0, total = card()
say("== %s  %s, stage %s: the card had %d of %d MB in use before the game started" % (time.strftime("%Y-%m-%d %H:%M"), driver, stage, used0, total))
env = dict(os.environ, GFX_LEVEL="1")
report = os.path.join(TMP, "vram_timeline.txt")
log = open(os.path.join(TMP, "vram_watch.log"), "w")
p = subprocess.Popen([GODOT, "--path", os.path.join(ROOT, "game"), "--rendering-driver", driver, "--resolution", "1920x1080", "--script", "res://tests/gpu_timeline.gd",
                      "--", report, stage, str(secs)], stdout=log, stderr=subprocess.STDOUT, env=env)
t0 = time.time()
worst_shared = 0.0
try:
    game_pid = 0
    while p.poll() is None and time.time() - t0 < secs + 40:
        time.sleep(2.0)
        if game_pid == 0:   # (the console exe is a wrapper: the game is its child process)
            kid = ps("(Get-CimInstance Win32_Process -Filter 'ParentProcessId=%d' | Where-Object { $_.Name -like 'Godot*' } | Select-Object -First 1).ProcessId" % p.pid).strip()
            game_pid = int(kid) if kid.isdigit() else 0
        ded, sha = process_memory(game_pid if game_pid else p.pid)
        used, _ = card()
        worst_shared = max(worst_shared, sha)
        say("  %4.0f s   game: %5.0f MB on the card, %5.0f MB in ordinary memory   card in use: %5d MB" % (time.time() - t0, ded, sha, used))
finally:
    if p.poll() is None:
        p.kill()
    log.close()
try:
    head = open(report, encoding="utf-8", errors="replace").readline().strip()
    m = re.search(r"median ([0-9.]+) ms", head)
    say("  graphics card's time per frame: median %s ms" % (m.group(1) if m else "?"))
except OSError:
    say("  (no timeline report)")
say("  most of the game's graphics memory kept off the card: %.0f MB" % worst_shared)
with open(os.path.join(ROOT, "tools", "vram_watch.txt"), "a", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
