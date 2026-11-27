"""The balance table averaged over several sets of fights, because one run is not enough: the CPUs are deterministic
and a fight is chaotic, so a single run's figure for a fighter is good to about 10 points (2026-11-26: a 1 kg change
of weight, which should do nothing, moved Tiki from 43% to 62% and Snapdragon from 39% to 51%).

  python tools/balance_seeds.py [seeds, default 4] [fights per pairing, default 4] [rules mask, default 0]
  report: tools/balance_seeds.txt   (4 seeds x 4 fights = 176 fights a fighter, about 25 minutes)
"""
import io, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.path.join(ROOT, "tools", "Godot_v4.7.2-stable_win64_console.exe")
seeds = int(sys.argv[1]) if len(sys.argv) > 1 else 4
n = int(sys.argv[2]) if len(sys.argv) > 2 else 4
mut = int(sys.argv[3]) if len(sys.argv) > 3 else 0
wins, played, per_seed = {}, {}, {}
for s in range(seeds):
    env = dict(os.environ, BAL_N=str(n), BAL_SEED=str(s), BAL_LEVEL="0.7")   # (0.7: the level the earlier tables used)
    r = subprocess.run([GODOT, "--headless", "--path", os.path.join(ROOT, "game"), "--script", "res://tests/balance_test.gd"],
                       env=env, capture_output=True, text=True, errors="replace")
    # (tests/balance_test.gd prints one "RAW <mode> <fighter> <wins> <played> ..." line a fighter)
    for fid, w, p in re.findall(r"^RAW \S+ (\w+) (\d+) (\d+)", r.stdout, flags=re.M):
        wins[fid] = wins.get(fid, 0) + int(w)
        played[fid] = played.get(fid, 0) + int(p)
        per_seed.setdefault(fid, []).append(round(100 * int(w) / int(p)))
    print("seed %d done" % s, flush=True)
out = ["BALANCE over %d sets of fights (%d a pairing each, CPU level 0.7%s)" % (seeds, n, ", rules mask %d" % mut if mut else "")]
for fid in sorted(wins, key=lambda f: -wins[f] / played[f]):
    out.append("  %-11s %3d%%  (%d / %d)   each set: %s" % (fid, round(100 * wins[fid] / played[fid]), wins[fid], played[fid], " ".join("%d" % x for x in per_seed[fid])))
io.open(os.path.join(ROOT, "tools", "balance_seeds.txt"), "a", encoding="utf-8").write("\n".join(out) + "\n\n")
print("\n".join(out))
