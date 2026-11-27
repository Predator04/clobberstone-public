#!/bin/bash
# Builds the one-file Windows game: build/release/Clobberstone.exe (the game packed inside the exe).
#   tools/build_exe.sh [template]   (template defaults to tools/templates/windows_release_x86_64.exe)
# Used by the GitHub release workflow (.github/workflows/release.yml) and works the same on any machine with godot
# 4.7.2 on PATH. The version comes from game/project.godot (config/version).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TPL="$(realpath "${1:-$ROOT/tools/templates/windows_release_x86_64.exe}")"
OUT="$ROOT/build/release"
GODOT="${GODOT:-godot}"
[ -f "$TPL" ] || { echo "missing Windows template: $TPL"; exit 1; }
VER="$(sed -n -E 's/^config\/version="(.*)"/\1/p' "$ROOT/game/project.godot")"
mkdir -p "$OUT"
rm -f "$OUT/Clobberstone.exe" "$OUT/Clobberstone.pck"
PRESETS="$ROOT/game/export_presets.cfg"
cp "$PRESETS" "$OUT/export_presets.cfg.bak"
trap 'cp "$OUT/export_presets.cfg.bak" "$PRESETS"' EXIT
python3 - "$PRESETS" "$TPL" "$VER" <<'PY'
import re, sys
p, tpl, ver = sys.argv[1:4]
s = open(p).read()
s = re.sub(r'^custom_template/release=.*$', 'custom_template/release="%s"' % tpl, s, flags=re.M)
s = re.sub(r'^binary_format/embed_pck=.*$', 'binary_format/embed_pck=true', s, flags=re.M)
s = re.sub(r'^application/(file|product)_version=.*$', lambda m: 'application/%s_version="%s.0"' % (m.group(1), ver), s, flags=re.M)
open(p, 'w').write(s)
PY
cd "$ROOT/game"
echo "importing assets..."
"$GODOT" --headless --path . --import > "$OUT/import_log.txt" 2>&1 || true
echo "exporting Clobberstone $VER..."
"$GODOT" --headless --path . --export-release "Windows Desktop" "$OUT/Clobberstone.exe" > "$OUT/export_log.txt" 2>&1 || true
[ -f "$OUT/Clobberstone.exe" ] || { echo "EXPORT FAILED"; tail -40 "$OUT/export_log.txt"; exit 1; }
[ ! -f "$OUT/Clobberstone.pck" ] || { echo "the pck came out separate (embed_pck not applied)"; exit 1; }
ls -la "$OUT/Clobberstone.exe"
