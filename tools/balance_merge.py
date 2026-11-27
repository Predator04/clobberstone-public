"""Add up the RAW lines of parallel game/tests/balance_test.gd runs (BAL_PART / BAL_PARTS) into one table.
usage: python tools/balance_merge.py part0.log part1.log ...   (1v1 and FFA logs may be mixed: one table per mode)"""
import sys, math, collections

KEYS = ["wins", "played", "ticks", "beat", "faced", "hits", "dmg", "kos", "ko_ticks", "pcs"]
tot = collections.defaultdict(lambda: collections.defaultdict(lambda: [0] * len(KEYS)))
for path in sys.argv[1:]:
    for line in open(path, encoding="utf-8", errors="replace"):
        if not line.startswith("RAW "): continue
        p = line.split()
        row = tot[p[1]][p[2]]
        for k, v in enumerate(p[3:3 + len(KEYS)]): row[k] += int(v)
for mode, rows in tot.items():
    print("%s: %d fighter-games" % (mode, sum(r[1] for r in rows.values())))
    print("  fighter      win%%  +-95%%  (wins/played)  place%%  dmg/hit  KO at s  clobber/fight  avg fight s")
    for fid, r in sorted(rows.items(), key=lambda kv: -kv[1][0] / max(kv[1][1], 1)):
        w, n, t, b, fc, h, d, ko, kt, pc = r
        p = w / max(n, 1)
        print("  %-11s %5.1f  %4.1f  (%4d / %4d)  %5.1f   %5.1f   %6.1f   %5.2f        %5.1f" % (fid, 100 * p,
              196 * math.sqrt(p * (1 - p) / max(n, 1)), w, n, 100 * b / max(fc, 1), d / max(h, 1), kt / 60 / max(ko, 1),
              pc / max(n, 1), t / 60 / max(n, 1)))
