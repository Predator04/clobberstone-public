"""The textures that come out of a Tripo .glb (assets/items3d, assets/props3d: colour, normal and ORM maps, 2048 x 2048)
import as "lossless", which sits UNCOMPRESSED in video memory: 22 MB each, 2.6 GB for the 117 of them (the fighters'
textures are 5 MB each). This sets them to VRAM-compressed with mipmaps, at most 1024 px (2048 for the big stage
landmarks), like the fighters', and drops the old imported copies so the next import redoes them.

  python tools/compress_prop_textures.py      then: Godot --headless --path game --import
  python tools/compress_prop_textures.py --check    only counts the ones still lossless (tools/full_test.sh runs this)
Run it again after adding a model (tools/hf/make_item_models.sh / make_prop_model.sh): a new model's textures start
out lossless.
"""
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = os.path.join(ROOT, "game")
DIRS = ["assets/items3d", "assets/props3d"]
BIG = ("furnace", "wagon", "helm", "sunstatue", "telescope", "rail_loco", "rail_tender", "rail_boxcar", "scrap_crane", "scrap_crusher",
       "galleon_cabin", "dock_mast", "dock_gondola", "foundry_pipe", "clock_lamp", "depot_signal")   # landmarks: several metres tall on screen


def setting(text, key, value):
    pat = re.compile(r"^%s=.*$" % re.escape(key), re.M)
    line = "%s=%s" % (key, value)
    return pat.sub(line, text) if pat.search(text) else text.rstrip("\n") + "\n" + line + "\n"


def main():
    changed = 0
    for d in DIRS:
        folder = os.path.join(GAME, d)
        for f in sorted(os.listdir(folder)):
            if not f.endswith(".import") or not f[:-7].lower().endswith((".png", ".jpg", ".jpeg")):
                continue
            p = os.path.join(folder, f)
            old = open(p, encoding="utf-8").read()
            new = setting(old, "compress/mode", "2")
            new = setting(new, "mipmaps/generate", "true")
            new = setting(new, "compress/normal_map", "1" if "normal" in f.lower() else "0")
            new = setting(new, "process/size_limit", "2048" if f.startswith(BIG) else "1024")
            if new == old:
                continue
            if "--check" in sys.argv:
                changed += 1
                continue
            open(p, "w", encoding="utf-8", newline="\n").write(new)
            changed += 1
            for m in re.finditer(r'res://(\.godot/imported/[^"\]]+?)\.(?:s3tc\.|etc2\.|bptc\.)?ctex', old):   # the stale imported copies
                base = os.path.join(GAME, m.group(1))
                for ext in (".ctex", ".s3tc.ctex", ".bptc.ctex", ".etc2.ctex", ".md5"):
                    if os.path.exists(base + ext):
                        os.remove(base + ext)
    if "--check" in sys.argv:
        print("MODEL TEXTURES: %s" % ("OK (all VRAM-compressed)" if changed == 0 else "%d STILL LOSSLESS: run tools/compress_prop_textures.py" % changed))
    else:
        print("%d textures set to VRAM-compressed" % changed)


main()
