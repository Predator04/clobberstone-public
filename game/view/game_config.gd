## Settings chosen in the menu, read by main.gd (merged with command-line args).
class_name GameConfig

static var args: PackedStringArray = PackedStringArray()
# After a Versus match (main.gd's results menu): which menu screen to open ("select" / "stage", "" = the title),
# and who had joined / what they picked, so the menu comes back the way the fight started (session only).
static var menu_return := ""
static var menu_picks: Array = []    # fighter per seat
static var menu_joined: Array = []   # bool per seat (seat 0 is always P1)
static var menu_cpus: Array = []     # the CPU seats' fighters, in seat order (for --cpus=)
static var music_on := true   # toggled from the pause menu; lasts for the session
# Match rules from the title screen (also --time=SECONDS, --items=0..3, --hazards=0/1)
static var rules_time := 180     # seconds, 0 = no limit
static var rules_items := 2      # 0 off, 1 few, 2 normal, 3 many
static var rules_hazards := 1
const TIME_CHOICES := [90, 180, 300, 0]
const ITEM_NAMES := ["Off", "Few", "Normal", "Many"]
static var rules_item_mask := 63   # item switch (Sim.ITEM_GROUPS bits)
static var rules_teams := 0      # 1: team battle, P1 & P3 against P2 & P4
static var rules_mutators := 0   # Versus party mutators (Sim.MUT_* bits)
static var rules_fighters := 4   # Versus: how many fighters a match has (2, 3 or 4). Seats nobody joined up to that number are CPUs; the rest stay empty
static var rules_ghosts := true  # Versus free-for-all: knocked-out fighters come back as bomb-dropping ghosts
static var rules_respawn := false  # Versus KO race (Sim.set_respawn): knocked-out fighters respawn; most KOs when time runs out wins the round
static var rules_party := 0      # Versus party mode (Sim.PARTY_*, Sim.set_party): 0 none, 1 Stone Keeper, 2 King of the Hill, 3 Bomb Tag (with respawns)
## How a Versus round is won, as one list (the MODE buttons: menu.gd VS_MODES, the online lobby): 0 last one
## standing, 1 the KO race (rules_respawn), 2.. the party modes (rules_party = k - 1, Sim.PARTY_*).
const VS_MODE_NAMES := ["LAST ONE STANDING", "KO RACE", "STONE KEEPER", "KING OF THE HILL", "BOMB TAG"]
static func vs_mode() -> int:
	if rules_party > 0: return clampi(rules_party + 1, 2, VS_MODE_NAMES.size() - 1)
	return 1 if rules_respawn else 0
static func set_vs_mode(k: int) -> void:
	k = posmod(k, VS_MODE_NAMES.size())
	rules_respawn = k > 0
	rules_party = maxi(k - 1, 0)
static var rules_cpu := 1        # CPU strength: 0 easy, 1 normal, 2 hard (Arcade ramps up on its own)
const CPU_NAMES := ["Easy", "Normal", "Hard"]
const CPU_LEVELS := [0.2, 0.5, 0.85]   # Easy / Normal / Hard (eased 2026-10-31 when the CPU got combos and spacing)
const MATCH_WINS := 2            # Versus: rounds to win a match (main.gd MATCH_WINS; shown on the VS splash, stage select, HUD)
static var arcade_diff := 0      # (a first run starts on EASY: the prompt remembers what they pick) Arcade difficulty from the prompt when Arcade is picked: 0 easy, 1 normal, 2 hard (main._apply_arcade_levels)

# Remembered between sessions (user://settings.cfg): rules, music, volumes, window, controls, last picks, last address.
# Volumes, 0..10 (8 = the mix as designed). Applied to the Music / Effects / Voices audio buses.
static var fullscreen := false
## ACCESSIBILITY (Options > ACCESSIBILITY, menu.gd _show_access): screen shake strength in quarters (0 off .. 4 full,
## older settings files: their SCREEN SHAKE on / off), fewer / softer flashes, COLOUR ASSIST (shapes on stones and
## seats, a stone palette safe for every kind of colour blindness: AssistMarks / StoneLook.color), HUD SIZE (the
## fight's cards and text), HOLD TO GET UP (a held button counts as mashing: HoldAssist).
static var shake_amt := 4
const SHAKE_NAMES := ["OFF", "25%", "50%", "75%", "100%"]
static var calm_flash := false
static var colour_assist := false
static var hud_size := 0
const HUD_SIZES := [1.0, 1.125, 1.25]
const HUD_SIZE_NAMES := ["100%", "112%", "125%"]
static var hold_getup := false
## CAPTIONS: 0 off, 1 the announcer's lines, 2 every voice line (fighters too) as subtitles (view/captions.gd).
static var captions := 0
const CAPTION_NAMES := ["OFF", "ANNOUNCER", "ALL"]
static var gfx := 1          # graphics preset: 0 Low, 1 Medium, 2 High, 3 Ultra, 4 Custom (see Gfx; 0-3 were Fast / Balanced / Fancy / Ultra)
static var gfx_saved := false   # a graphics preset was in the settings file (else the first run guesses one: Gfx.auto_level)
# GRAPHICS SETTINGS when the preset is CUSTOM (Gfx.SHADOW_NAMES, AA_NAMES, FX_NAMES, SCALES indices)
static var gfx_shadows := 1
static var gfx_aa := 1
static var gfx_glow := true
static var gfx_fx := 1
static var gfx_scale := 4
static var vol_music := 8
static var vol_sfx := 8
static var vol_voice := 8
static var cb_colours := false   # PLAYER COLOURS: COLOUR-BLIND (FighterView.player_color / UiTheme.p_color); --cb-colours for one run
## Language: "" follows the system (Chinese systems get 简体中文, Japanese ones 日本語), else "en" / "zh_CN" / "ja". Text comes from
## data/locale/<locale>.json (+ <locale>_extra.json): every Label / Button whose whole text is a key shows the
## translation (Godot's auto-translation), and tr() covers the lines built from parts. Chinese glyphs come from
## Noto Sans SC / Noto Sans JP (assets/ui/fonts, SIL OFL), fallbacks behind the game's fonts (UiTheme.cjk_font picks
## the one whose Han glyph shapes match the language).
const LANGUAGES := ["", "en", "zh_CN", "ja"]
const LANGUAGE_NAMES := ["AUTO", "ENGLISH", "简体中文", "日本語"]
static var language := ""
static var _translations := {}   # locale -> Translation already added to the TranslationServer

static func locale_now() -> String:
	for a in OS.get_cmdline_user_args():   # (screenshots / tests: --lang=zh_CN, --lang=ja)
		if a.begins_with("--lang=") and LANGUAGES.has(a.substr(7)): return a.substr(7)
	if language != "": return language
	match OS.get_locale_language():
		"zh": return "zh_CN"
		"ja": return "ja"
	return "en"

static func apply_language() -> void:
	var want := locale_now()
	if want != "en" and not _translations.has(want):
		var t := Translation.new()
		t.locale = want
		var n := 0
		for path in ["res://data/locale/%s.json" % want, "res://data/locale/%s_extra.json" % want]:
			if not FileAccess.file_exists(path): continue
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				for k in d.keys():
					t.add_message(str(k), str(d[k]))
					n += 1
		TranslationServer.add_translation(t)
		_translations[want] = t
	TranslationServer.set_locale(want)
	UiTheme.add_cjk_fallback()

static var rumble_on := true     # pads vibrate on hits, Clobber Mode and KOs (main.gd _rumble_events)
static var ko_replay := 1        # INSTANT REPLAY after a round (view/replay_director.gd): 0 off, 1 the match-deciding KO, 2 every round + big moments
const KO_REPLAY_NAMES := ["OFF", "DECIDING KO", "EVERY ROUND"]
static var auto_res := true      # AUTO RESOLUTION: a fight that can't hold 60 draws the 3D world a little smaller (view/perf_guard.gd)
static var frame_rate := 0       # FRAME RATE: index into FRAME_RATES (0 = vsync)
const FRAME_RATES := [0, 60, 120, 144, -1]   # 0 vsync, N = capped at N fps (vsync off), -1 unlimited
const FRAME_RATE_NAMES := ["VSYNC", "60", "120", "144", "UNLIMITED"]
static var _cb_arg := "--cb-colours" in OS.get_cmdline_user_args()   # (debug: colour-blind set for this run, not saved)

## Screen shake multiplier (0 = none).
static func shake_k() -> float:
	return clampi(shake_amt, 0, 4) / 4.0

## Flash strength multiplier: hit flashes, bursts, light pops, lightning (REDUCE FLASHING: softer and slower).
static func flash_k() -> float:
	return 0.3 if calm_flash else 1.0

## HUD SIZE: how much bigger the fight's cards and text are drawn (--hud-size=0..2 for one run: screenshots).
static func hud_k() -> float:
	var i := hud_size
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hud-size="): i = int(a.substr(11))
	return float(HUD_SIZES[clampi(i, 0, HUD_SIZES.size() - 1)])

## CAPTIONS now (the option, or --captions=0..2 for one run: tests and screenshots).
static func captions_mode() -> int:
	var i := captions
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--captions="): i = int(a.substr(11))
	return clampi(i, 0, CAPTION_NAMES.size() - 1)

## COLOUR ASSIST is on (the option, or --colour-assist for one run).
static var _assist_arg := "--colour-assist" in OS.get_cmdline_user_args()
static func assist() -> bool:
	return colour_assist or _assist_arg

## The colour-blind player colours are in use (the option, or --cb-colours).
static func cb() -> bool:
	return cb_colours or _cb_arg

static func vol_db(step: int) -> float:
	return -80.0 if step <= 0 else 20.0 * log(step / 8.0) / log(10.0)

## F11 or Alt+Enter anywhere: toggle fullscreen (remembered). True when the key was used.
static func fullscreen_key(e: InputEvent) -> bool:
	if not (e is InputEventKey and e.pressed and not e.echo): return false
	var k: int = e.physical_keycode
	if k == KEY_F11 or (e.alt_pressed and (k == KEY_ENTER or k == KEY_KP_ENTER)):
		fullscreen = not fullscreen
		apply_window()
		save_settings()
		return true
	return false

static func apply_window() -> void:
	if DisplayServer.get_name() == "headless": return
	if "--theater-video" in OS.get_cmdline_user_args(): return   # (rendering a clip: its own window size, view/clip_export.gd)
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want and not (not fullscreen and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED):
		DisplayServer.window_set_mode(want)
	apply_frame_rate()

## FRAME RATE: vsync (the default), a cap without vsync, or unlimited. Not under a test script (tests/frame_bench.gd
## turns vsync off itself and must keep it off).
static func apply_frame_rate() -> void:
	if DisplayServer.get_name() == "headless": return
	var ml := Engine.get_main_loop()
	if ml != null and ml.get_script() != null: return
	var fr: int = FRAME_RATES[clampi(frame_rate, 0, FRAME_RATES.size() - 1)]
	var want := DisplayServer.VSYNC_ENABLED if fr == 0 else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != want: DisplayServer.window_set_vsync_mode(want)
	Engine.max_fps = fr if fr > 0 else 0

## Make sure the three buses exist and carry the current volumes.
static func apply_volumes() -> void:
	# a limiter on the master bus: many hits, voices and the music at once must never clip (clipping crackles like static)
	var mi := AudioServer.get_bus_index("Master")
	var has_limit := false
	for i in AudioServer.get_bus_effect_count(mi):
		if AudioServer.get_bus_effect(mi, i) is AudioEffectHardLimiter: has_limit = true
	if not has_limit:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -1.0
		lim.pre_gain_db = -2.0
		AudioServer.add_bus_effect(mi, lim)
	for name in ["Music", "Effects", "Voices"]:
		if AudioServer.get_bus_index(name) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, name)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), vol_db(vol_music))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Effects"), vol_db(vol_sfx))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voices"), vol_db(vol_voice))

static var survival_best := 0   # most fights won in one Survival run
# Lifetime records for P1 on this machine (local play only): see record_fight / record_arcade.
static var rec := {"fights": 0, "wins": 0, "kos": 0, "damage": 0, "arcade_clears": 0, "best_rank": "", "best_time": 0, "best_score": 0, "char_wins": {}}

static func record_fight(char_id: String, won: bool, dmg: int, kos: int) -> void:
	rec["fights"] += 1
	if won:
		rec["wins"] += 1
		var cw: Dictionary = rec["char_wins"]
		cw[char_id] = int(cw.get(char_id, 0)) + 1
	rec["kos"] += kos
	rec["damage"] += dmg
	save_settings()

static func record_arcade(rank: String, ticks: int, score: int = 0) -> void:
	rec["arcade_clears"] += 1
	rec["best_score"] = maxi(int(rec.get("best_score", 0)), score)
	const ORDER := "SABC"
	if rec["best_rank"] == "" or ORDER.find(rank) < ORDER.find(rec["best_rank"]): rec["best_rank"] = rank
	if rec["best_time"] == 0 or ticks < rec["best_time"]: rec["best_time"] = ticks
	save_settings()
static var last_p1 := 0
static var last_p2 := 1
static var picked_before := false   # a fighter has been picked on this machine (QUICK FIGHT's first time is a random one)
static var last_stage := 2   # (a first Versus starts on Clocktower Square, the easiest stage to read)
static var last_ip := ""
static var last_port := "7777"
static var player_name := ""   # shown over your fighter (and to everyone online); "" = just "1P"
static var seen_tutorial := false   # HOW TO PLAY finished once (until then the main menu suggests it)
static var tips_seen: Array = []   # the intro cards already shown (view/intro_cards.gd keys); Options > RESET TIPS empties it
# Online screen (hosting): players wanted, fill empty seats with CPUs, input delay (0 = auto from the lobby's pings)
static var net_players := 2
static var net_fill := false
static var net_delay := 0
# Online screen (joining): hosts joined before, newest first: [[address or join code, the host's name], ...]
const RECENT_MAX := 4
static var recent_hosts: Array = []
const NET_DELAYS := [0, 2, 3, 4, 5]
const NAME_MAX := 12
static var _loaded := false
static var SETTINGS := "user://settings.cfg"   # (var: tests/input_seats_test.gd points it at a scratch file)

static func load_settings() -> void:
	if _loaded: return
	_loaded = true
	_load_settings_file()
	if not gfx_saved: gfx = Gfx.auto_level()   # (first run: a preset that suits the graphics adapter)
	apply_language()
	pad_ui_actions()

## Godot's built-in ui_accept / ui_cancel have no pad buttons (only Enter / Space and Esc): add A and B, so a pad's
## A presses the focused button and B backs out of popups and the pause menu on every screen, not just the
## character select (Steam "Full controller support": nothing may need the keyboard).
static func pad_ui_actions() -> void:
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var has := false
		for ev in InputMap.action_get_events(pair[0]):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == pair[1]: has = true
		if not has:
			var jb := InputEventJoypadButton.new()
			jb.device = -1   # (any pad)
			jb.button_index = pair[1]
			InputMap.action_add_event(pair[0], jb)

static func _load_settings_file() -> void:
	# (SaveFile: the file, else its .bak if it's damaged (kept aside as .bad-<time>, never deleted), else defaults)
	var c := SaveFile.load_cfg(SETTINGS)
	if c == null:
		if SaveFile.last_load != "none": return   # (damaged, no good backup: the defaults)
		# the game used to be called "Relic Rumble (working title)": carry its settings and records over
		var old := OS.get_user_data_dir().get_base_dir().path_join("Relic Rumble (working title)").path_join("settings.cfg")
		var oc := SaveFile.read_cfg(old)
		if oc["state"] != "ok": return
		c = oc["cfg"]
		SaveFile.save_cfg(c, SETTINGS)
	_settings_raw = null
	_settings_version = maxi(0, SaveFile.as_int(c.get_value("meta", "version", 0)))
	if _settings_version < SETTINGS_VERSION: _migrate_settings(c, _settings_version)
	_clean_settings(c, _settings_cfg())   # (every value the type this build saves it as; wrong ones dropped)
	_settings_raw = c
	language = str(c.get_value("profile", "language", language))
	if not LANGUAGES.has(language): language = ""
	rules_time = int(c.get_value("rules", "time", rules_time))
	if not TIME_CHOICES.has(rules_time): rules_time = 180
	rules_items = clampi(int(c.get_value("rules", "items", rules_items)), 0, 3)
	rules_hazards = 1 if int(c.get_value("rules", "hazards", rules_hazards)) != 0 else 0
	rules_cpu = clampi(int(c.get_value("rules", "cpu", rules_cpu)), 0, 2)
	rules_teams = 1 if int(c.get_value("rules", "teams", rules_teams)) != 0 else 0
	arcade_diff = clampi(int(c.get_value("rules", "arcade_diff", arcade_diff)), 0, 2)
	rules_item_mask = int(c.get_value("rules", "item_mask", rules_item_mask)) & 63
	rules_mutators = int(c.get_value("rules", "mutators", rules_mutators)) & Sim.MUT_ALL
	rules_fighters = clampi(int(c.get_value("rules", "fighters", rules_fighters)), 2, 4)
	rules_ghosts = bool(c.get_value("rules", "ghosts", rules_ghosts))
	rules_respawn = bool(c.get_value("rules", "respawn", rules_respawn))
	rules_party = clampi(int(c.get_value("rules", "party", rules_party)), 0, Sim.PARTY_NAMES.size() - 1)
	music_on = bool(c.get_value("audio", "music", music_on))
	fullscreen = bool(c.get_value("video", "fullscreen", fullscreen))
	var shake_was := bool(c.get_value("video", "shake", true))
	shake_amt = clampi(int(c.get_value("access", "shake_amt", 4 if shake_was else 0)), 0, 4)   # (older settings: on / off)
	calm_flash = bool(c.get_value("access", "calm_flash", calm_flash))
	colour_assist = bool(c.get_value("access", "colour_assist", colour_assist))
	hud_size = clampi(int(c.get_value("access", "hud_size", hud_size)), 0, HUD_SIZES.size() - 1)
	hold_getup = bool(c.get_value("access", "hold_getup", hold_getup))
	captions = clampi(int(c.get_value("access", "captions", captions)), 0, CAPTION_NAMES.size() - 1)
	gfx_saved = c.has_section_key("video", "gfx")
	gfx = clampi(int(c.get_value("video", "gfx", gfx)), 0, 3)
	if bool(c.get_value("video", "gfx_custom", false)): gfx = Gfx.CUSTOM
	gfx_shadows = clampi(int(c.get_value("video", "gfx_shadows", gfx_shadows)), 0, 2)
	gfx_aa = clampi(int(c.get_value("video", "gfx_aa", gfx_aa)), 0, 3)
	gfx_glow = bool(c.get_value("video", "gfx_glow", gfx_glow))
	gfx_fx = clampi(int(c.get_value("video", "gfx_fx", gfx_fx)), 0, 2)
	gfx_scale = clampi(int(c.get_value("video", "gfx_scale", gfx_scale)), 0, Gfx.SCALES.size() - 1)
	auto_res = bool(c.get_value("video", "auto_res", auto_res))
	cb_colours = bool(c.get_value("video", "cb_colours", cb_colours))
	frame_rate = clampi(int(c.get_value("video", "frame_rate", frame_rate)), 0, FRAME_RATES.size() - 1)
	rumble_on = bool(c.get_value("controls", "rumble", rumble_on))
	ko_replay = clampi(int(c.get_value("video", "ko_replay", ko_replay)), 0, 2)
	vol_music = clampi(int(c.get_value("audio", "vol_music", vol_music)), 0, 10)
	vol_sfx = clampi(int(c.get_value("audio", "vol_sfx", vol_sfx)), 0, 10)
	vol_voice = clampi(int(c.get_value("audio", "vol_voice", vol_voice)), 0, 10)
	for sc in 2:
		var ks: Array = c.get_value("controls", "keys_p%d" % (sc + 1), [])
		if ks.size() == 8: LocalInput.kb[sc] = ks.map(func(k): return int(k))
	LocalInput.kb2_preset = clampi(int(c.get_value("controls", "kb2_preset", 0)), 0, LocalInput.KB2_PRESETS.size() - 1)
	LocalInput.kb_special[1] = (LocalInput.KB2_PRESETS[LocalInput.kb2_preset][2] as Array).duplicate()
	for sc in 2:   # the keyboards' special shortcuts (older settings: the defaults / keyboard 2's preset, as above)
		var sk: Array = c.get_value("controls", "special_p%d" % (sc + 1), [])
		if sk.size() == 2: LocalInput.kb_special[sc] = sk.map(func(k): return int(k))
	var pb: Array = c.get_value("controls", "pad", [])   # (older settings: one set for every pad, given to each seat)
	for seat in LocalInput.SEATS:
		var ps: Array = c.get_value("controls", "pad_p%d" % (seat + 1), pb)
		if ps.size() == 4: LocalInput.pads[seat] = ps.map(func(k): return int(k))
		var pss: Array = c.get_value("controls", "pad_sp_p%d" % (seat + 1), [])   # (older settings: LB / RB)
		if pss.size() == 2: LocalInput.pad_sp[seat] = pss.map(func(k): return int(k))
	survival_best = int(c.get_value("records", "survival", survival_best))
	for k in rec.keys():
		if c.has_section_key("records", k): rec[k] = c.get_value("records", k)
	last_p1 = int(c.get_value("last", "p1", last_p1))
	last_p2 = int(c.get_value("last", "p2", last_p2))
	last_stage = clampi(int(c.get_value("last", "stage", last_stage)), -1, 99)
	survival_best = maxi(0, survival_best)
	picked_before = bool(c.get_value("last", "picked", c.has_section_key("last", "p1") and int(rec.get("fights", 0)) > 0))   # (older settings: anyone who has fought)
	last_ip = str(c.get_value("last", "ip", last_ip))
	last_port = str(c.get_value("last", "port", last_port))
	player_name = clean_name(str(c.get_value("profile", "name", player_name)))
	seen_tutorial = bool(c.get_value("profile", "seen_tutorial", int(rec.get("fights", 0)) > 0))   # (older settings: anyone who has fought)
	tips_seen = []
	for k in c.get_value("profile", "tips_seen", []): tips_seen.append(str(k))
	net_players = clampi(int(c.get_value("online", "players", net_players)), 2, 4)
	net_fill = bool(c.get_value("online", "fill_cpu", net_fill))
	net_delay = int(c.get_value("online", "delay", net_delay))
	if not NET_DELAYS.has(net_delay): net_delay = 0
	recent_hosts = []
	for r in c.get_value("online", "recent", []):
		if r is Array and (r as Array).size() == 2 and str(r[0]) != "": recent_hosts.append([str(r[0]), clean_name(str(r[1]))])
	recent_hosts = recent_hosts.slice(0, RECENT_MAX)

const SETTINGS_VERSION := 1   # settings.cfg's [meta] version (0: written before it was stamped; nothing to migrate yet)
static var _settings_version := SETTINGS_VERSION
static var _settings_raw: ConfigFile = null   # the file as loaded: keys this build doesn't know are written back as they were

## Older settings brought up to SETTINGS_VERSION in place (from: the file's [meta] version, 0 = before it had one;
## the loader below already reads those older keys). A later format change adds its step here ("if from < 2: ...").
static func _migrate_settings(_c: ConfigFile, _from: int) -> void:
	pass

## Make every value in a loaded settings file the type this build saves it as (want: what save_settings would
## write now): numbers and bools stand in for each other, a list must hold numbers if this build's does, a table
## keeps only number values; anything else is dropped, so the loader below uses its default. Keys this build
## doesn't write are kept if they're plain values.
static func _clean_settings(c: ConfigFile, want: ConfigFile) -> void:
	for sec in c.get_sections():
		for k in c.get_section_keys(sec):
			var v: Variant = c.get_value(sec, k)
			var ok := true
			if want.has_section_key(sec, k):
				var w: Variant = want.get_value(sec, k)
				if SaveFile.is_num(w): ok = SaveFile.is_num(v) and not (v is float and (is_nan(v) or is_inf(v)))
				elif w is String: ok = v is String or v is StringName
				elif w is Array:
					ok = v is Array and (v as Array).size() <= 64
					if ok and not (w as Array).is_empty() and SaveFile.is_num(w[0]):
						ok = (v as Array).all(func(e): return SaveFile.is_num(e))
				elif w is Dictionary:
					if v is Dictionary: c.set_value(sec, k, SaveFile.int_dict(v))
					else: ok = false
			else:
				ok = SaveFile.is_num(v) or v is String or v is Array or v is Dictionary
			if not ok: c.erase_section_key(sec, k)

static func save_settings() -> void:
	SaveFile.save_cfg(_settings_cfg(), SETTINGS)

## Everything save_settings writes, as a ConfigFile.
static func _settings_cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.set_value("meta", "version", maxi(SETTINGS_VERSION, _settings_version))
	c.set_value("profile", "name", player_name)
	c.set_value("profile", "seen_tutorial", seen_tutorial)
	c.set_value("profile", "tips_seen", tips_seen.duplicate())
	c.set_value("profile", "language", language)
	c.set_value("rules", "time", rules_time)
	c.set_value("rules", "items", rules_items)
	c.set_value("rules", "hazards", rules_hazards)
	c.set_value("rules", "cpu", rules_cpu)
	c.set_value("rules", "teams", rules_teams)
	c.set_value("rules", "arcade_diff", arcade_diff)
	c.set_value("rules", "item_mask", rules_item_mask)
	c.set_value("rules", "mutators", rules_mutators)
	c.set_value("rules", "fighters", rules_fighters)
	c.set_value("rules", "ghosts", rules_ghosts)
	c.set_value("rules", "respawn", rules_respawn)
	c.set_value("rules", "party", rules_party)
	c.set_value("audio", "music", music_on)
	c.set_value("video", "fullscreen", fullscreen)
	c.set_value("video", "shake", shake_amt > 0)   # (for older builds)
	c.set_value("access", "shake_amt", shake_amt)
	c.set_value("access", "calm_flash", calm_flash)
	c.set_value("access", "colour_assist", colour_assist)
	c.set_value("access", "hud_size", hud_size)
	c.set_value("access", "hold_getup", hold_getup)
	c.set_value("access", "captions", captions)
	c.set_value("video", "gfx", gfx if gfx < Gfx.CUSTOM else 1)   # (CUSTOM: older builds read MEDIUM)
	c.set_value("video", "gfx_custom", gfx == Gfx.CUSTOM)
	c.set_value("video", "gfx_shadows", gfx_shadows)
	c.set_value("video", "gfx_aa", gfx_aa)
	c.set_value("video", "gfx_glow", gfx_glow)
	c.set_value("video", "gfx_fx", gfx_fx)
	c.set_value("video", "gfx_scale", gfx_scale)
	c.set_value("video", "auto_res", auto_res)
	c.set_value("video", "cb_colours", cb_colours)
	c.set_value("video", "frame_rate", frame_rate)
	c.set_value("controls", "rumble", rumble_on)
	c.set_value("video", "ko_replay", ko_replay)
	c.set_value("audio", "vol_music", vol_music)
	c.set_value("audio", "vol_sfx", vol_sfx)
	c.set_value("audio", "vol_voice", vol_voice)
	c.set_value("controls", "keys_p1", LocalInput.kb[0])
	c.set_value("controls", "keys_p2", LocalInput.kb[1])
	c.set_value("controls", "kb2_preset", LocalInput.kb2_preset)
	c.set_value("controls", "pad", LocalInput.pads[0])   # (for older builds)
	for seat in LocalInput.SEATS:
		c.set_value("controls", "pad_p%d" % (seat + 1), LocalInput.pads[seat])
		c.set_value("controls", "pad_sp_p%d" % (seat + 1), LocalInput.pad_sp[seat])
	for sc in 2: c.set_value("controls", "special_p%d" % (sc + 1), LocalInput.kb_special[sc])
	c.set_value("records", "survival", survival_best)
	for k in rec.keys(): c.set_value("records", k, rec[k])
	c.set_value("last", "p1", last_p1)
	c.set_value("last", "p2", last_p2)
	c.set_value("last", "stage", last_stage)
	c.set_value("last", "picked", picked_before)
	c.set_value("last", "ip", last_ip)
	c.set_value("last", "port", last_port)
	c.set_value("online", "players", net_players)
	c.set_value("online", "fill_cpu", net_fill)
	c.set_value("online", "delay", net_delay)
	c.set_value("online", "recent", recent_hosts)
	if _settings_raw != null:   # (keys a newer build wrote, kept as they were)
		for sec in _settings_raw.get_sections():
			for k in _settings_raw.get_section_keys(sec):
				if not c.has_section_key(sec, k): c.set_value(sec, k, _settings_raw.get_value(sec, k))
	return c

static func time_name(sec: int) -> String:
	return "No limit" if sec <= 0 else "%d:%02d" % [sec / 60, sec % 60]

## A player name as shown over a fighter: trimmed, one line, at most NAME_MAX characters.
## A host joined (addr: the address or code as JoinCode.canonical writes it), to the top of RECENT; host_name ""
## keeps the name it had. Saves.
static func remember_host(addr: String, host_name := "") -> void:
	if addr.strip_edges() == "": return
	var nm := clean_name(host_name)
	for i in range(recent_hosts.size() - 1, -1, -1):
		if str(recent_hosts[i][0]) == addr:
			if nm == "": nm = str(recent_hosts[i][1])
			recent_hosts.remove_at(i)
	recent_hosts.push_front([addr, nm])
	recent_hosts = recent_hosts.slice(0, RECENT_MAX)
	save_settings()

static func clean_name(n: String) -> String:
	var t := n.strip_edges().replace("\n", " ").replace("\t", " ")
	return t.substr(0, NAME_MAX)
