"""RENDERER, live: saves LIGHT in the settings, starts the game the ordinary way and checks that it starts itself
again on the Mobile renderer, that the marker file goes once it runs, and that a marker left behind (a start that
never got going) sends the setting back to STANDARD; then the same start on STANDARD DX12 and LIGHT DX12 (DirectX 12
instead of Vulkan). The player's own settings files are put back exactly as they were whatever happens. Opens the
game's window four times for a few seconds each.
    python tools/renderer_live_test.py [Clobberstone.exe: test a built game instead of the project]
"""
import glob
import os
import re
import shutil
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.join(ROOT, "tools", "Godot_v4.7.2-stable_win64_console.exe")
USER = os.path.join(os.environ["APPDATA"], "Godot", "app_userdata", "Clobberstone")
CFG = os.path.join(USER, "settings.cfg")
TRIAL = os.path.join(USER, "renderer_trial")
TMP = os.path.join(ROOT, "tools", "full_test_tmp")
KEEP = os.path.join(TMP, "renderer_live_keep")
EXE = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else ""
START = [EXE] if EXE else [GODOT, "--path", os.path.join(ROOT, "game")]
fails = 0


def check(ok, what):
    global fails
    fails += 0 if ok else 1
    print(("  ok    " if ok else "  FAIL  ") + what, flush=True)


def godot_processes():
    """[(pid, command line)] of running Godot / game processes."""
    out = subprocess.run(["powershell", "-NoProfile", "-Command",
                          "Get-CimInstance Win32_Process | Where-Object { $_.Name -like 'Godot*' -or $_.Name -like 'Clobberstone*' } | ForEach-Object { \"$($_.ProcessId)|$($_.CommandLine)\" }"],
                         capture_output=True, text=True).stdout
    return [(int(l.split("|", 1)[0]), l.split("|", 1)[1]) for l in out.splitlines() if "|" in l]


def set_renderer(value):
    """Through the game's own save (the file has a checksum: a hand edit would count as damage)."""
    subprocess.run([GODOT, "--headless", "--path", os.path.join(ROOT, "game"), "--script", "res://tests/set_renderer.gd", "--", str(value)],
                   capture_output=True, timeout=60)


def get_renderer():
    m = re.search(r"(?m)^renderer=(\d+)", open(CFG, encoding="utf-8").read())
    return int(m.group(1)) if m else 0


before = {pid for pid, _ in godot_processes()}


def kill_mine():
    """Closes every copy of the game this test started (never one that was already running)."""
    for pid, _ in godot_processes():   # (asked to close first, as the window's X would: a built game only writes its log out then)
        if pid not in before:
            subprocess.run(["taskkill", "/PID", str(pid)], capture_output=True)
    time.sleep(2.5)
    for pid, _ in godot_processes():
        if pid not in before:
            subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True)
    time.sleep(1.0)


def start(log_name, wait):
    """Starts the game the ordinary way (output to a file, not a pipe: the second copy inherits the first one's
    output, and a pipe would never close) and returns what it had printed after `wait` seconds."""
    path = os.path.join(TMP, log_name)
    with open(path, "w") as f:
        subprocess.Popen(START, stdout=f, stderr=subprocess.STDOUT)
        time.sleep(wait)
    return open(path, encoding="utf-8", errors="replace").read()


def mine():
    return [(pid, cmd) for pid, cmd in godot_processes() if pid not in before]


def restarted_on(n, name, method, driver, engine_words):
    print("%d. RENDERER: %s chosen, an ordinary start" % (n, name))
    set_renderer(GAME_NAMES.index(name))
    check(get_renderer() == GAME_NAMES.index(name), "the setting is saved")
    log = start("renderer_live_%d.log" % n, 5)
    check("starting again on the %s renderer" % name in log, "the first copy says it is starting again on %s" % name)
    # (the copy has been drawing for a second or so: the marker goes only after 300 frames, so a renderer that
    # starts and then dies leaves it for the next start to find)
    check(os.path.exists(TRIAL), "a few seconds in, the marker file is still there")
    time.sleep(5)
    kids = [(pid, cmd) for pid, cmd in mine() if "--rendering-method" in cmd]
    check(len(kids) >= 1 and ("--rendering-method " + method) in kids[0][1] and ("--rendering-driver " + driver) in kids[0][1],
          "a copy is running with --rendering-method %s --rendering-driver %s" % (method, driver))
    check(all("--rendering-method" in cmd or "_console" in cmd for _, cmd in mine()), "the first copy has closed")
    time.sleep(8)
    check(not os.path.exists(TRIAL), "after a few seconds of running the marker file is gone")
    check(get_renderer() == GAME_NAMES.index(name), "and the setting is still %s" % name)
    kill_mine()
    # (the second copy's output does not come down the first one's: its words are in its own log file)
    own = open(os.path.join(USER, "logs", "godot_restarted.log"), encoding="utf-8", errors="replace").read()
    check(all(w in own for w in engine_words), "the engine says it was drawing with " + ", ".join(engine_words))
    # (a built game always ends with "2 resources still in use at exit", however it is closed)
    check("SCRIPT ERROR" not in log and "SCRIPT ERROR" not in own and own.count("ERROR") <= 1, "no errors from either copy")


GAME_NAMES = ["STANDARD", "LIGHT", "STANDARD DX12", "LIGHT DX12"]
print("testing", EXE if EXE else "the project (editor build)", flush=True)
# every settings file as it is now (the file, its backup, anything set aside), to put back exactly afterwards
os.makedirs(KEEP, exist_ok=True)
for f in glob.glob(os.path.join(KEEP, "*")):
    os.remove(f)
had = [os.path.basename(p) for p in glob.glob(os.path.join(USER, "settings.cfg*"))]
for name in had:
    shutil.copy2(os.path.join(USER, name), os.path.join(KEEP, name))
try:
    if os.path.exists(TRIAL):
        os.remove(TRIAL)
    restarted_on(1, "LIGHT", "mobile", "vulkan", ["Vulkan", "Forward Mobile"])

    print("2a. a marker seconds old: another copy is starting on LIGHT right now (the game opened twice)")
    set_renderer(1)
    open(TRIAL, "w").write("LIGHT")
    log = start("renderer_live_2a.log", 8)
    check(all("--rendering-method" not in cmd for _, cmd in mine()) and len(mine()) >= 1, "this copy stays as it is (no second restart)")
    check(get_renderer() == 1, "and the setting is still LIGHT (not reset)")
    kill_mine()
    check("another copy is starting" in open(os.path.join(TMP, "renderer_live_2a.log"), encoding="utf-8", errors="replace").read(), "it says why in the log")

    print("2. a marker left behind: the light renderer never got going last time")
    set_renderer(1)
    open(TRIAL, "w").write("LIGHT")
    old = time.time() - 120   # (a minute or two old: the last start, not one going on right now)
    os.utime(TRIAL, (old, old))
    log = start("renderer_live_2.log", 10)
    check(all("--rendering-method" not in cmd for _, cmd in mine()) and len(mine()) >= 1, "it stays on the standard renderer (no second copy)")
    check(get_renderer() == 0, "the saved setting is back to STANDARD")
    check(not os.path.exists(TRIAL), "the marker is gone")
    kill_mine()
    check("did not start last time" in open(os.path.join(TMP, "renderer_live_2.log"), encoding="utf-8", errors="replace").read(), "and it says why in the log")

    restarted_on(3, "STANDARD DX12", "forward_plus", "d3d12", ["D3D12", "Forward+"])
    restarted_on(4, "LIGHT DX12", "mobile", "d3d12", ["D3D12", "Forward Mobile"])
finally:
    kill_mine()
    for p in glob.glob(os.path.join(USER, "settings.cfg*")):
        os.remove(p)
    for name in had:
        shutil.copy2(os.path.join(KEEP, name), os.path.join(USER, name))
    if os.path.exists(TRIAL):
        os.remove(TRIAL)
print("RENDERER LIVE TEST:", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
sys.exit(1 if fails else 0)
