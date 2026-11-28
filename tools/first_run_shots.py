"""A handheld's very first start, on the built game: the player's settings files are set aside (and put back
exactly afterwards, whatever happens), the exe is started as a handheld (HANDHELD=1) with no settings at all, and
pictures are taken of OPTIONS, GRAPHICS SETTINGS and ACCESSIBILITY as a new player would find them.
    python tools/first_run_shots.py [exe, default build/release/Clobberstone.exe] [0 = as an ordinary PC]
Pictures: art/audit/handheld/first_run_<screen>.jpg   (needs Pillow)
"""
import glob
import os
import shutil
import subprocess
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
EXE = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(ROOT, "build", "release", "Clobberstone.exe")
HAND = sys.argv[2] if len(sys.argv) > 2 else "1"
USER = os.path.join(os.environ["APPDATA"], "Godot", "app_userdata", "Clobberstone")
TMP = os.path.join(ROOT, "tools", "full_test_tmp")
KEEP = os.path.join(TMP, "first_run_keep")
OUT = os.path.join(ROOT, "art", "audit", "handheld")

os.makedirs(KEEP, exist_ok=True)
for f in glob.glob(os.path.join(KEEP, "*")):
    os.remove(f)
had = [os.path.basename(p) for p in glob.glob(os.path.join(USER, "settings.cfg*"))]
for name in had:
    shutil.copy2(os.path.join(USER, name), os.path.join(KEEP, name))
try:
    for screen in ["options", "graphics", "access"]:
        for p in glob.glob(os.path.join(USER, "settings.cfg*")):
            os.remove(p)   # (each start is a first start)
        png = os.path.join(TMP, "first_run_%s.png" % screen)
        if os.path.exists(png):
            os.remove(png)
        env = dict(os.environ, HANDHELD=HAND, MENU_SCREEN=screen, MENU_SHOT=png)
        log = open(os.path.join(TMP, "first_run_%s.log" % screen), "w")
        try:
            rc = subprocess.run([EXE, "--resolution", "1920x1080"], env=env, stdout=log, stderr=subprocess.STDOUT, timeout=60).returncode
        except subprocess.TimeoutExpired:
            rc = "timed out"
        log.close()
        if os.path.exists(png):
            im = Image.open(png).convert("RGB")
            im.resize((1280, 720)).save(os.path.join(OUT, "first_run_%s%s.jpg" % (screen, "" if HAND == "1" else "_pc")), quality=86)
            print("%-9s rc=%s  picture %dx%d" % (screen, rc, im.size[0], im.size[1]), flush=True)
        else:
            print("%-9s rc=%s  NO PICTURE" % (screen, rc), flush=True)
finally:
    for p in glob.glob(os.path.join(USER, "settings.cfg*")):
        os.remove(p)
    for name in had:
        shutil.copy2(os.path.join(KEEP, name), os.path.join(USER, name))
print("settings files put back:", ", ".join(had) if had else "(there were none)")
