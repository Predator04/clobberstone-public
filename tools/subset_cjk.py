"""Rebuild the Noto Sans SC / JP subsets in game/assets/ui/fonts from the full fonts.

SC (Simplified Chinese, zh_CN*.json): GB2312 level 1 (the 3,755 common characters), the CJK punctuation and
every character the zh_CN translations use.
JP (Japanese, ja*.json): hiragana, katakana, JIS X 0208 level 1 (the 2,965 common kanji), the CJK punctuation
and every character the ja translations use.
So a new translation only needs this run again when it uses a rarer character (the check at the end lists any
that are still missing). The game picks the family by language (Han glyph shapes differ between SC and JP).

Full fonts (SIL OFL 1.1): NotoSansSC-Regular.otf / -Bold.otf and NotoSansJP-Regular.otf / -Bold.otf from
https://github.com/notofonts/noto-cjk (Sans/SubsetOTF/SC and /JP), 4-8 MB each; they are not kept in the repo.

usage: python3 tools/subset_cjk.py <folder with the full fonts> [sc|jp]   (needs fontTools: pip install fonttools;
                                                                         both families by default, each if present)
       python3 tools/subset_cjk.py --check                                (only list characters the fonts lack)
"""
import json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "game", "assets", "ui", "fonts")
LOCALE = os.path.join(ROOT, "game", "data", "locale")


# family -> locale file prefix
LANGS = {"SC": "zh_CN", "JP": "ja"}


def locale_files(fam: str) -> list:
    pre = LANGS[fam]
    return [n for n in sorted(os.listdir(LOCALE)) if n.endswith(".json") and (n == pre + ".json" or n.startswith(pre + "_"))]


def wanted(fam: str = "SC") -> set:
    chars = set(range(0x20, 0x7F)) | set(range(0xA0, 0x100))   # ASCII, Latin-1 (the default font also has them)
    chars |= set(range(0x2010, 0x2028))                 # dashes, quotes, ellipsis
    chars |= set(range(0x3000, 0x3040))                 # CJK symbols and punctuation
    chars |= set(range(0xFF00, 0xFFF0))                 # full-width forms
    if fam == "JP":
        chars |= set(range(0x3040, 0x3100))             # hiragana, katakana
        chars |= set(range(0x31F0, 0x3200))             # katakana phonetic extensions
        for row in range(0xA1, 0xD0):                   # JIS X 0208 (EUC-JP): symbols, kana, level-1 kanji (rows 16-47)
            for cell in range(0xA1, 0xFF):
                try:
                    chars.add(ord(bytes([row, cell]).decode("euc_jp")))
                except UnicodeDecodeError:
                    pass
        chars |= {ord(c) for c in "日本語简体中文"}         # the LANGUAGE option's names
        for name in locale_files(fam):
            d = json.load(open(os.path.join(LOCALE, name), encoding="utf-8"))
            for v in d.values():
                chars.update(ord(c) for c in str(v))
        return {c for c in chars if c >= 0x20}
    for row in range(0xB0, 0xD8):                       # GB2312 level 1: rows 16-55
        for cell in range(0xA1, 0xFF):
            try:
                chars.add(ord(bytes([row, cell]).decode("gb2312")))
            except UnicodeDecodeError:
                pass
    for row in range(0xA1, 0xA4):                       # GB2312 punctuation / symbols / full-width forms
        for cell in range(0xA1, 0xFF):
            try:
                chars.add(ord(bytes([row, cell]).decode("gb2312")))
            except UnicodeDecodeError:
                pass
    for name in locale_files(fam):
        d = json.load(open(os.path.join(LOCALE, name), encoding="utf-8"))
        for v in d.values():
            chars.update(ord(c) for c in str(v))
    return {c for c in chars if c >= 0x20}


def check() -> int:
    """Every character of each language's translations must be in that language's Noto subset (both weights)
    or in Luckiest Guy; a symbol that isn't Han (like the pause sign) may come from the other Noto family, which the
    game keeps behind it as a second fallback (UiTheme._set_cjk_fallbacks)."""
    from fontTools.ttLib import TTFont
    lucky = set(TTFont(os.path.join(FONTS, "LuckiestGuy.ttf")).getBestCmap())
    cmaps = {}
    for fam in LANGS:
        for w in ("Regular", "Bold"):
            path = os.path.join(FONTS, "NotoSans%s-%s.otf" % (fam, w))
            cm = set(TTFont(path).getBestCmap()) if os.path.exists(path) else set()
            cmaps[fam] = cm if fam not in cmaps else cmaps[fam] & cm
    han = lambda c: 0x3400 <= c <= 0x9FFF or 0xF900 <= c <= 0xFAFF or 0x20000 <= c
    total = 0
    for fam in LANGS:
        have = cmaps[fam] | lucky
        for other in LANGS:
            if other != fam:
                have |= {c for c in cmaps[other] if not han(c)}
        bad = {}
        for name in locale_files(fam):
            for k, v in json.load(open(os.path.join(LOCALE, name), encoding="utf-8")).items():
                for c in str(v):
                    if ord(c) > 0x20 and c not in "\n\t" and ord(c) not in have:
                        bad.setdefault(c, []).append(k[:40])
        for c, ks in bad.items():
            print("%s: missing %r U+%04X  in %s" % (LANGS[fam], c, ord(c), ks[:3]))
        print("%s (Noto Sans %s): characters missing from the shipped fonts: %d" % (LANGS[fam], fam, len(bad)))
        total += len(bad)
    return total


def main() -> None:
    if sys.argv[1:] == ["--check"]:
        sys.exit(1 if check() else 0)
    if len(sys.argv) not in (2, 3) or (len(sys.argv) == 3 and sys.argv[2].upper() not in LANGS):
        print(__doc__)
        sys.exit(2)
    from fontTools import subset
    src = sys.argv[1]
    fams = [sys.argv[2].upper()] if len(sys.argv) == 3 else list(LANGS)
    for fam, w in [(f, w) for f in fams for w in ("Regular", "Bold")]:
        full = os.path.join(src, "NotoSans%s-%s.otf" % (fam, w))
        if not os.path.exists(full):
            print("skipped (not in %s): %s" % (src, os.path.basename(full)))
            continue
        chars = wanted(fam)
        out = os.path.join(FONTS, "NotoSans%s-%s.otf" % (fam, w))
        opts = subset.Options()
        opts.layout_features = ["*"]
        opts.name_IDs = ["*"]
        opts.name_languages = ["*"]
        opts.notdef_outline = True
        opts.hinting = False                            # (Godot renders without hinting at these sizes)
        font = subset.load_font(full, opts)
        sub = subset.Subsetter(opts)
        sub.populate(unicodes=sorted(chars))
        sub.subset(font)
        subset.save_font(font, out, opts)
        print("%s: %d characters, %d bytes" % (out, len(font.getBestCmap()), os.path.getsize(out)))
    check()


if __name__ == "__main__":
    main()
