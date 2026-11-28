"""Which programs hold the graphics card's memory right now (Windows' own count, any make of card), biggest first.
    python tools/vram_holders.py
A game needs a share of the card's memory to itself: when other programs have filled it, the game's pictures are
kept in ordinary memory instead and drawing is many times slower (tools/vram_watch.py measures that).
"""
import re
import subprocess

PS = ("(Get-Counter -Counter '\\GPU Process Memory(*)\\Dedicated Usage' -ErrorAction SilentlyContinue).CounterSamples | "
      "ForEach-Object { \"$($_.InstanceName)|$($_.CookedValue)\" }")
out = subprocess.run(["powershell", "-NoProfile", "-Command", PS], capture_output=True, text=True).stdout
by_pid = {}
for line in out.splitlines():
    m = re.match(r"pid_(\d+)_.*\|([0-9.eE+]+)", line.strip())
    if m:
        by_pid[int(m.group(1))] = by_pid.get(int(m.group(1)), 0.0) + float(m.group(2)) / 1048576.0
names = {}
out = subprocess.run(["powershell", "-NoProfile", "-Command",
                      "Get-Process | ForEach-Object { \"$($_.Id)|$($_.ProcessName)|$($_.StartTime)\" }"], capture_output=True, text=True).stdout
for line in out.splitlines():
    p = line.split("|")
    if len(p) >= 3 and p[0].isdigit():
        names[int(p[0])] = (p[1], p[2])
total = sum(by_pid.values())
print("graphics memory held by programs: %.0f MB in all" % total)
for pid, mb in sorted(by_pid.items(), key=lambda kv: -kv[1])[:8]:
    if mb < 20:
        break
    name, since = names.get(pid, ("?", "?"))
    print("  %6.0f MB  %s (pid %d, running since %s)" % (mb, name, pid, since))
