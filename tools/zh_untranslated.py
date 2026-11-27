"""List player-facing English text that has no zh_CN (or, with --lang=ja, Japanese) translation.

Collects: fighter data (archetypes, drive notes, endings, Clobber Mode move names, specials, win quotes), the
string literals in game/view/*.gd and game/sim/*.gd (minus ids, paths, node / class names, prints and lookups),
and compares them with the keys of game/data/locale/zh_CN.json + zh_CN_extra.json (<lang>.json + <lang>_extra.json).
REVIEWED below are literals checked by hand that need no key (fighter names, key / button letters, node names,
BBCode wrappers, debug-only text, the halves of lines whose parts are translated on their own).

usage: python3 tools/zh_untranslated.py [game dir]      (exit code 1 if anything is left)
       python3 tools/zh_untranslated.py --lang=ja        (check data/locale/ja.json + ja_extra.json instead)
       python3 tools/zh_untranslated.py --all            (also print the reviewed ones)
A runtime check is in tests/adventure_test.gd (Adventure strings) and the menu crawl described in SESSION_NOTES.md.
"""
import glob, json, os, re, sys

REVIEWED = {
    # key / pad names, printed as on the keyboard or pad
    "WASD", "Numpad Enter", "LB", "RB", "Start", "Share", "Options", "Esc", "Stick ", "PS", "VS", "SABC",
    # language names (each in its own language), the title logo, credits, signs on the stages
    "ENGLISH", "日本語", "CLOBBERSTONE", "William", "Godot 4", "CLAWTRAP", "BAR",
    # internals: alphabet, node / class / font names, pad-name matching, the old save folder, ids
    "0123456789ABCDEFGHJKMNPQRSTVWXYZ", "GadgetView", "ControlsPanel", "LineEdit", "HSlider", "Skeleton3D",
    "AnimationPlayer", "PartyView", "CanvasLayer", "Hips", "Head", "Neck", "Bold", "Regular", "JP", "SC", "PanelContainer", "Panel", "Label", "CheckBox",
    "OptionButton", "ProgressBar", "TooltipLabel", "Button", "Sub", "Skip", "Tag", "Strip", "Ring", "Star",
    "wireless controller", "pro controller", "Relic Rumble (working title)", "@workshop", "@recipe", "the ",
    "TITLE:", " Shop only.",
    # graphics: technical names shown as they are (view/gfx.gd) and the adapter names it matches on
    "FXAA", "MSAA 2X", "MSAA 4X", "FORWARD+", "basic render", "arc(tm) graphics", "arc graphics",
    "radeon(tm) graphics", "radeon graphics", "radeon 6", "radeon 7", "radeon 8",
    # BBCode / number wrappers
    "[color=#ffd75e]%s[/color]", "[lb]", "[color=#ffe070][font_size=20]%s[/font_size][/color]", "   [color=#ffffffa0]",
    "[/color]", "[color=#ffffff90]%s[/color]", "[b][color=#%s]P%d[/color][/b]   %s", "[color=%s]%s[/color]",
    "[center]%s[/center]", "Lv%d", "\n★ %s · Lv %d/%d", "▶ %sx", " vs ",
    # view/save_file.gd: the save files' marker lines and the reasons it logs (never shown), its object-check regex
    "; Clobberstone save (do not edit the sum line)", "; sum=", "can't make the folder (%s)", "can't open (%s)",
    "write failed (%s)", "the file didn't read back the same (disk full?)", "can't rename the new file into place (%s)",
    "no file", "too big (%d bytes)", "doesn't parse (%s)", "not text (NUL bytes)", "not UTF-8 text",
    "cut short (no sum line)", "sum doesn't match (cut short or changed)", "asks to build objects",
    "the old file couldn't be read nor moved aside",
    "\\\\b(Object|Resource|SubResource|ExtResource)\\\\s*\\\\(", "Object", "Resource",
    # debug builds only
    "  ·  F1 hitboxes  F5 restart",
    # halves: the whole line is the key ("MUTATORS: 2", "ARCADE REMIX", "CLOBBER BURST KO!", "Clobber Mode now",
    # "RESTART MATCH" ...) or each side goes through UiTheme.tr_pair / menu._opt_text
    "MUTATORS: ", " REMIX", " KO!", " now", "Restart match", "Press again: restart match",
    "KO RACE: ", "TIME: ", "ITEMS: ", "HAZARDS: ", "CPU: ", "GRAPHICS: ", "FULLSCREEN: ", "SCREEN SHAKE: ",
    "MUSIC VOLUME: %d", "EFFECTS VOLUME: %d", "VOICE VOLUME: %d", "FRAME RATE: ", "PLAYER COLOURS: ",
    "INSTANT REPLAY: ", "LANGUAGE / 语言 / 言語: ", "RUMBLE: ", "SHADOWS: ", "ANTI-ALIASING: ", "GLOW: ", "EFFECTS DETAIL: ", "RENDER SCALE: ", "REDUCE FLASHING: ", "COLOUR ASSIST: ", "HUD SIZE: ", "HOLD TO GET UP: ", "CAPTIONS: ",
    # the on-screen keyboard's key ids (view/pad_keyboard.gd: the keys show SPECIAL's words) and the ONLINE
    # screenshot's sample RECENT hosts / half-typed code
    "@shift", "@space", "@del", "@ok", "@clear", "@paste", "a / A", "A / a", "Wei", "Anna", "K7PQ-3",
}

LIT = re.compile(r'"((?:[^"\\]|\\.)*)"')
NONDISP = re.compile(r'(get_node|has_node|find_child|\$|load|is_action_pressed|is_action_just_pressed|is_action|'
                     r'has_theme_[a-z_]+|add_theme_[a-z_]+_override|get_theme_[a-z_]+|tween_property|set_shader_parameter|'
                     r'\.name\s*==|\.name\s*=|has\(|get\(|erase\(|\[|==|!=|\bin|music\(|play\(|say\(|_play\(|has_meta\(|'
                     r'set_meta\(|get_meta\(|environment\(|stat\(|_bump\(|bump\(|_stat\(|begins_with\(|ends_with\(|'
                     r'connect\(|call\(|emit_signal\(|StringName\(|&|\^|key\(|setting\(|set_value\(|get_value\(|'
                     r'has_section_key\(|is_class\(|add_to_group\(|is_in_group\()\s*$')


def collect(game: str) -> dict:
    out = {}

    def add(s, src):
        if isinstance(s, str) and re.search("[A-Za-z]", s):
            out.setdefault(s, src)

    names = set()
    cap = game + "/data/captions.json"   # CAPTIONS: every voice line's text (tools/make_captions.py)
    if os.path.exists(cap):
        for part, lines in json.load(open(cap, encoding="utf-8")).items():
            for k, s in sorted(lines.items()):
                add(s, "captions.json:" + k)
    for f in sorted(glob.glob(game + "/data/fighters/*.json")):
        d = json.load(open(f, encoding="utf-8"))
        if "moves" not in d:
            continue
        b = os.path.basename(f)
        names |= {d["name"], d["name"].upper()}
        for k in ("archetype", "drive_note"):
            add(d.get(k), b + ":" + k)
        for k in ("ending", "pc_names", "win_quotes"):
            for s in d.get(k, []):
                add(s, b + ":" + k)
        for m in d["moves"].values():
            add(m.get("special"), b + ":special")
    for f in sorted(glob.glob(game + "/view/*.gd") + glob.glob(game + "/sim/*.gd")):
        b = os.path.basename(f)
        if b == "cpu_bot.gd":
            continue
        for n, line in enumerate(open(f, encoding="utf-8"), 1):
            code = line.rstrip("\n")
            if code.strip().startswith("#"):
                continue
            q, cut = False, len(code)
            for i, ch in enumerate(code):
                if ch == '"' and (i == 0 or code[i - 1] != "\\"):
                    q = not q
                elif ch == "#" and not q:
                    cut = i
                    break
            code = code[:cut]
            if re.search(r"\b(push_error|push_warning|print|printerr|prints|print_rich)\(", code):
                continue
            for m in LIT.finditer(code):
                s = m.group(1).replace('\\"', '"').replace("\\n", "\n").replace("\\t", "\t")
                pre = code[:m.start()]
                if len(s) < 2 or not re.search("[A-Za-z]{2}", s):
                    continue
                if re.fullmatch(r"[a-z0-9_./:\-%]+", s) or (re.fullmatch(r"[A-Za-z0-9_]+", s) and "_" in s):
                    continue
                if s.startswith(("res://", "user://", "--", "ui_", "#", "http")):
                    continue
                if NONDISP.search(pre[-30:]) and not re.search(r"tr\(\s*$", pre[-5:]):
                    continue
                add(s, "%s:%d" % (b, n))
    return out, names


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    game = args[0] if args else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "game")
    lang = next((a[7:] for a in sys.argv[1:] if a.startswith("--lang=")), "zh_CN")
    zh = {}
    for name in (lang + ".json", lang + "_extra.json"):
        zh.update(json.load(open(os.path.join(game, "data", "locale", name), encoding="utf-8")))
    found, names = collect(game)
    missing = {s: src for s, src in found.items() if s not in zh}
    left = {s: src for s, src in missing.items() if s not in REVIEWED and s not in names}
    show = missing if "--all" in sys.argv else left
    for s, src in show.items():
        print("%-28s %r" % (src, s[:120]))
    print("collected %d strings, %d without a key, %d of them reviewed (names / keys / internals), %d untranslated"
          % (len(found), len(missing), len(missing) - len(left), len(left)))
    sys.exit(1 if left else 0)


if __name__ == "__main__":
    main()
