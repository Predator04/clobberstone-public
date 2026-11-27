"""Every asset's import settings (<file>.import beside it) must be in the repository: they hold what Godot can't
guess (texture compression for the 3D models, audio loops, mesh options). Without them a fresh checkout (GitHub's
release build) imports with defaults: 2026-11-26's releases shipped the new models' textures uncompressed, about
2 GB more video memory, because game/.gitignore had "*.import" and 278 of them were never committed.

  python tools/check_import_tracked.py      exit 1 and a list if any are missing (run by tools/full_test.sh)
Outside a git checkout it reports that and passes (the public copy's tests run without git history too).
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
r = subprocess.run(["git", "-C", ROOT, "-c", "core.quotepath=off", "ls-files", "game"], capture_output=True, text=True, encoding="utf-8")
if r.returncode != 0:
    print("IMPORT FILES: not a git checkout, nothing to compare")
    sys.exit(0)
tracked = set(r.stdout.splitlines())
missing = []
for base, dirs, files in os.walk(os.path.join(ROOT, "game")):
    dirs[:] = [d for d in dirs if d not in (".godot", ".gstack")]
    for f in files:
        if f.endswith(".import"):
            rel = os.path.relpath(os.path.join(base, f), ROOT).replace(os.sep, "/")
            if rel not in tracked:
                missing.append(rel)
if missing:
    print("IMPORT FILES: %d not in the repository (git add them):" % len(missing))
    for m in missing[:20]:
        print("  " + m)
    sys.exit(1)
print("IMPORT FILES: OK (all %d tracked)" % sum(1 for t in tracked if t.endswith(".import")))
