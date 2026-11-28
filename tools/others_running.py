"""Is another copy of the game (or of Godot) running? A benchmark taken while one is shares the graphics card with
it and reads anything up to ten times slower, in bursts (2026-11-27: a benchmark that had stopped on a script error
kept its fight running at full speed and spoiled the next run's numbers).

  python tools/others_running.py            lists them; exit code 1 if there are any
It only looks: closing someone's running game is for them to do. Test runs that might not end by themselves are
started under `timeout`.
"""
import subprocess
import sys

PS = ("Get-CimInstance Win32_Process | Where-Object { $_.Name -like 'Godot*' -or $_.Name -like 'Clobberstone*' } | "
      "ForEach-Object { \"$($_.ProcessId)|$($_.Name)|$($_.CommandLine)\" }")


def running():
    out = subprocess.run(["powershell", "-NoProfile", "-Command", PS], capture_output=True, text=True).stdout
    rows = []
    for line in out.splitlines():
        parts = line.split("|", 2)
        if len(parts) == 3 and parts[0].strip().isdigit():
            rows.append((int(parts[0]), parts[1], parts[2]))
    return rows


def card_memory():
    """(MB in use, MB in all) on an NVIDIA card, or (-1, -1)."""
    try:
        out = subprocess.run(["nvidia-smi", "--query-gpu=memory.used,memory.total", "--format=csv,noheader,nounits"], capture_output=True, text=True).stdout
        a, b = [int(x) for x in out.strip().splitlines()[0].split(",")]
        return a, b
    except (OSError, ValueError, IndexError):
        return -1, -1


if __name__ == "__main__":
    # A card whose memory other programs have filled (2026-11-27: an AI image tool holding 9 GB of a 12 GB card)
    # leaves the game little room: a likely cause of the passing "slow spells". A warning only: exit code unchanged.
    used, total = card_memory()
    if total > 0 and used > total * 0.7:
        print("NOTE: the graphics card's memory is %d%% full before the game starts (%d of %d MB): other programs hold it; numbers may be slow or erratic (python tools/vram_watch.py)" % (round(100.0 * used / total), used, total))
    rows = running()
    if rows:
        print("OTHER COPIES RUNNING (%d): numbers taken now can't be trusted" % len(rows))
        for pid, name, cmd in rows:
            print("  %d %s %s" % (pid, name, cmd[:140]))
        sys.exit(1)
    print("nothing else running")
