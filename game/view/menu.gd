## Title, main menu, character select, stage select, online and options; writes GameConfig.args and loads
## the arena. Flow: title (once per session) -> main menu -> character select -> stage select (Versus,
## Training) -> fight. Online: character select -> host / join.
## P2 doesn't exist on the character select until they press Start (pad 2's Start or A, or Numpad Enter /
## Numpad 1 on the keyboard), and only in modes P2 can start in (Versus, Training). In the 1-player modes
## P2 can still join a fight in progress with Start, as before.
## Screenshots for checking the UI: MENU_SHOT=<png> MENU_SCREEN=title|main|select|select2|stage|options|online|online_kb|online_err
## (Adventure's map screens, view/adventure_map.gd: adventure|adventure_shop|adventure_end).
## (progression screens, view/extras_menu.gd: extras|challenges|shop|wardrobe|daily|jukebox|gallery|theater|records).
extends Control

enum { SCR_MAIN, SCR_SELECT, SCR_STAGE, SCR_ONLINE, SCR_OPTIONS, SCR_ACCESS, SCR_GFX }

const MODES := [
	["quick", "QUICK FIGHT", "One press and you're fighting: you against three CPUs on a random stage, a 3-minute KO race with lots of items."],
	["arcade", "ARCADE", "Seven fights: free-for-alls with a road to choose, a co-op Gauntlet and two bosses. Easy, Normal or Hard."],
	["adventure", "ADVENTURE", "A journey across the world: pick your road, fight, find treasure, shop for items and relics, and face the Colossus and the Eclipse Idol."],
	["versus", "VERSUS", "Up to four fighters, first to 2 rounds. Friends press Start to join; empty seats are CPUs."],
	["survival", "SURVIVAL", "Beat CPU after CPU until you fall. Life carries over (a little comes back)."],
	["bossrush", "BOSS RUSH", "Straight to the Arcade's two boss fights, the Brass Colossus and the Sun Idol, with a CPU ally."],
	["training", "TRAINING", "You against a dummy that never goes down, with a combo counter."],
	["howto", "HOW TO PLAY", "A one-minute guided lesson: moving, attacks, items, specials and Clobber Mode."],
	["online", "ONLINE", "Host or join a fight over the internet (rollback netcode)."],
	["extras", "EXTRAS", "Challenges, today's Daily Brawl, the Relic Shop, costumes, jukebox, ending gallery, fighter records and replays."],
	["options", "OPTIONS", "Graphics, sound, controls, item switch and your records."],
	["quit", "QUIT", "See you next time!"],
]
const STAGE_TIPS := [
	"Hit the cargo winch to swing its net across the dock, and ride the zip line down from the airship's gondola. After a minute the dock breaks loose: a skydiving fight, then an airship's deck.",
	"Pull the ladle's chain lever and it pours molten iron along the marked channel. Steam vents, and once a minute molten metal floods the floor: get up high!",
	"Ring the bell and its shockwave knocks over everyone near it: jump it! Every 45 seconds the clock's great hand sweeps the square. At midnight, 90 seconds in, hour stones rise and the hand speeds up.",
	"Hit the cargo cart and it races down its track, ramming anyone in the way. Conveyor belts that reverse, and a crane dropping crates on a marked spot.",
	"Big waves sweep the deck. Hit the ship's wheel and she heels over: the boom swings across the stern and sweeps the cabin roof. At a minute she breaks up on Castaway Island: dig up the X!",
	"Hit the sun idol and a stone ball rolls down its lane, bowling over anyone in it. A boulder rolls down an avenue every 15 seconds, and spike traps.",
	"Hit the snowball cannon and it's yours: it aims at your nearest foe and fires a volley. A sheet-ice floor you slide on, and icicles falling on ringed spots. At 90 seconds a blizzard blows in: gusts slide you across the ice.",
	"Pinball bumpers bounce away anyone who touches them. Blocks rising and sinking under your feet, and a giant claw sweeping the floor.",
	"A speeding train. When the whistle blows, get off the boxcar roofs before a low bridge sweeps them! Hit the signal lever to switch to the viaduct: no bridges there, but the train rattles you across the deck.",
	"A haunted hall at midnight. When a chandelier creaks, get out of its ring! Hit the gargoyle lever to drop whoever stands on the trapdoors into the cellar, and stand on a rug as the bookcases turn to pop out on the other side.",
	"Log decks high in the jungle trees. Three hits snap a rope bridge and whoever is on it drops to the net below: jump on a mushroom to bounce back up. Ride the zip line across, and when a branch shakes, get out of its ring before the coconuts fall!",
	"A junkyard at sunset. Hit the blue control booth and the magnet crane is yours for 8 seconds: it hunts your nearest foe, lifts them and drops them. Keep off the conveyor's far end and get out of the crusher's jaws when it hisses!",
	"An aquarium hall on the sea floor. Hit the red valve to flood it for 10 seconds: wading is slow, jumps float and a current swirls everyone round. Crack the fish tanks to burst them, keep off the bubbling geysers, and get out of the giant clam's mouth before it snaps shut!",
]
const GRID_COLS := 5      # select grid: 12 fighters + RANDOM in three rows between the side panels
const TILE_W := 158
const TILE_H := 200
const TILE_GAP := 12

var screen := -1
var mode := "quick"   # (a new session opens on QUICK FIGHT, the top entry)
var layer: Control = null        # the current screen
var desc: Label = null           # main menu: what the focused mode is
var menu_sfx: Sfx = null
var t := 0.0
var bg: TextureRect
var bg_dim: ColorRect

# character select
var pick := [0, 1, 2, 3]
var joined := [true, false, false, false]   # up to four players; which device plays which seat: LocalInput.seat_*
var locked := [false, false, false, false]
var costume := [0, 0, 0, 0]      # per player: the costume picked (Progress.costumes_unlocked; Action / pad Y cycles it)
var _specials_t := 0.0           # (the side panels' button names are redone every so often)
var tiles: Array = []            # per fighter: {panel, style, b1, b2}
var sides: Array = []            # per player: {panel, art, name, arch, stats, specials, ready, join, info}
var proceed_at := -1.0
var cpu_picks: Array = []        # Versus: the CPU fighters, chosen here so their models can start loading early
var stick_held := {}             # pad device -> stick direction held (one grid step per push)
var p1_kb_active := false        # keyboard P1 has been used on this select screen: free pads' A joins a seat
var who_label: RichTextLabel = null   # select screen: who plays on which keyboard / pad, and the free pads

# stage select
var stage_pick := 0              # Stage.STAGES index, -1 = random
var stage_tip: Label = null
var stage_name: Label = null

# online
var ip_edit: LineEdit
var players_opt: OptionButton
var fill_check: CheckBox
var port_edit: LineEdit
var delay_opt: OptionButton
var join_btn: Button
var join_err: Label

# overlays (controls, item switch, records)
var controls_layer: CanvasLayer = null

# title
static var attract_done := false
var attract: CanvasLayer = null
var attract_prompt: Label = null

# screenshot mode
var shot_path := ""
var shot_at := 1.4

func _ready() -> void:
	var game_args := Array(OS.get_cmdline_user_args()).filter(func(a): return not str(a).begins_with("--lang="))   # (--lang= alone: still the menu)
	if not game_args.is_empty():
		get_tree().change_scene_to_file.call_deferred("res://view/main.tscn")
		return
	FighterDB.ensure_loaded()
	GameConfig.load_settings()
	GameConfig.apply_window()
	Gfx.apply_viewport(get_viewport())
	Input.joy_connection_changed.connect(_on_joy_connection)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()
	pick[0] = clampi(GameConfig.last_p1, 0, FighterDB.defs.size() - 1)
	pick[1] = clampi(GameConfig.last_p2, 0, FighterDB.defs.size() - 1)
	pick[2] = (pick[0] + 2) % FighterDB.defs.size()
	pick[3] = (pick[0] + 3) % FighterDB.defs.size()
	stage_pick = clampi(GameConfig.last_stage, -1, Stage.STAGES.size() - 1)
	var under := ColorRect.new()
	under.color = Color(0.05, 0.08, 0.2)
	under.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(under)
	bg = TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/ui/title_bg.jpg"): bg.texture = load("res://assets/ui/title_bg.jpg")
	add_child(bg)
	bg_dim = ColorRect.new()
	bg_dim.color = Color(0.04, 0.06, 0.18, 0.35)
	bg_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_dim)
	menu_sfx = Sfx.new()
	add_child(menu_sfx)
	menu_sfx.music("menu")
	shot_path = OS.get_environment("MENU_SHOT")
	var want := OS.get_environment("MENU_SCREEN")
	if want.begins_with("select"): shot_at = 5.0   # (let the 3D models finish loading)
	if shot_path != "":
		attract_done = true
		match want:
			"title": attract_done = false; _show_main(); _open_attract()
			"select": mode = "versus"; _show_select()
			"select2":
				mode = "versus"; _show_select(); _join(1)
				_move(1, Vector2i(1, 0))
			"select_pads":   # (the join flow with three pretend pads: P1 keyboard + pad, keyboard 2, a pad, a free pad)
				LocalInput.test_pads = {0: ["Xbox Wireless Controller", "x"], 1: ["DualSense Wireless Controller", "p"], 2: ["Xbox Wireless Controller", "x"]}
				mode = "versus"; _show_select()
				LocalInput.claim_pad(0, 2)
				if LocalInput.claim_kb(1, 1): _join(1)
				if LocalInput.claim_pad(2, 0): _join(2)
				_move(2, Vector2i(2, 1))
				_refresh_select()
			"select4":
				mode = "versus"; _show_select(); _join(1); _join(2); _join(3)
				_confirm(2)
			"stage": mode = "versus"; _show_stage()
			"mutators":   # (the MUTATORS panel over the stage screen)
				mode = "versus"; _show_stage()
				MutatorsPanel.build(_overlay(), func(): pass)
			"loading": mode = "versus"; _show_stage(); _loading_card(["--stage=1"])   # (the card over the menu while a fight loads)
			"loading2": mode = "arcade"; _show_main(); _loading_card([])
			"options": _show_options()
			"access": _show_access()
			"graphics": _show_gfx()
			"controls", "controls_p2", "controls_p3":
				_show_options()
				_open_controls(null)
				var cpn := controls_layer.find_children("*", "ControlsPanel", true, false)
				if not cpn.is_empty() and want != "controls": (cpn[0] as ControlsPanel)._set_seat(int(want.substr(10)) - 1)
			"arcade": _show_main(); _pick_mode("arcade")   # (the difficulty prompt)
			"adventure", "adventure_shop", "adventure_bench", "adventure_event", "adventure_altar", "adventure_merchant", "adventure_start", "adventure_end": AdventureMap.demo(self, want)   # (view/adventure_map.gd: a sample run)
			"online", "online_kb", "online_err":
				mode = "online"
				if want != "online":   # (sample RECENT hosts, in memory only)
					GameConfig.recent_hosts = [["K7PQ-3XZ9", "Wei"], ["192.168.1.20:7777", ""], ["NX4D-81QF-7HC", "Anna"]]
				_show_online()
				if want == "online_kb":
					ip_edit.text = "K7PQ-3"
					PadKeyboard.open(ip_edit)
				elif want == "online_err":
					ip_edit.text = "203.0.113"
					_try_join(ip_edit.text)
			"extras", "challenges", "shop", "wardrobe", "daily", "jukebox", "gallery", "ending_page", "theater", "records", "album", "workshop":
				_show_main(); ExtrasMenu.open(self, want)   # (view/extras_menu.gd)
			_: _show_main()
		return
	if GameConfig.menu_return != "":
		# back from a Versus match's results (CHANGE FIGHTERS / CHANGE STAGE): straight to that screen, with the
		# same players joined and their fighters picked
		var where: String = GameConfig.menu_return
		GameConfig.menu_return = ""
		attract_done = true
		if where.begins_with("mode:"):   # after the first match: "what to try next" opens that mode (Arcade asks its difficulty)
			mode = where.substr(5)
			_show_main()
			_pick_mode(mode)
			return
		if where == "graphics":   # back from the benchmark
			_show_gfx()
			return
		# (after a QUICK FIGHT, CHANGE FIGHTERS picks P1's fighter for another Quick Fight: it used to land in Versus,
		# with Normal CPUs that don't hang back, no respawns and first to two rounds, without a word)
		mode = "quick" if where == "quick" else "versus"
		var nf := FighterDB.defs.size()
		for p in mini(4, GameConfig.menu_picks.size()): pick[p] = clampi(int(GameConfig.menu_picks[p]), 0, nf - 1)
		for p in range(1, 4): joined[p] = mode == "versus" and p < GameConfig.menu_joined.size() and bool(GameConfig.menu_joined[p])
		cpu_picks = GameConfig.menu_cpus.duplicate()
		if where == "stage": _show_stage()
		else: _show_select()
		return
	_show_main()
	if ExtrasMenu.pending != "" and attract_done:   # back from the Theater or a Daily Brawl: that screen again
		ExtrasMenu.open(self, ExtrasMenu.pending)
		ExtrasMenu.pending = ""
	if not attract_done: _open_attract()

# ------------------------------------------------------------------ screens

func _clear() -> void:
	if layer != null: layer.queue_free()
	layer = Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	tiles.clear()
	sides.clear()
	desc = null
	stage_tip = null
	_juice_later.call_deferred()   # (after the screen is built: every button pops when focused)

func _juice_later() -> void:
	if layer != null: UiTheme.juice_tree(layer)

func _set_bg(path: String, dim: float) -> void:
	if path != "" and ResourceLoader.exists(path): bg.texture = load(path)
	bg_dim.color.a = dim

## MAIN: the logo on the left over the key art, the modes as big buttons on the right.
func _show_main() -> void:
	screen = SCR_MAIN
	Hud.session_reset()   # (the main menu ends a sitting: the after-match session scoreboard starts again)
	for p in 4: pick[p] = clampi(int(pick[p]), 0, FighterDB.defs.size() - 1)   # (a cursor left on RANDOM)
	_clear()
	mode_buttons.clear()
	_set_bg("res://assets/ui/title_bg.jpg", 0.25)
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		var logo := TextureRect.new()
		logo.texture = load("res://assets/ui/logo.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.position = Vector2(60, 70)
		logo.size = Vector2(880, 520)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(logo)
	else:
		var tl := UiTheme.title("CLOBBERSTONE", 110)
		tl.position = Vector2(80, 200)
		layer.add_child(tl)
	var col := VBoxContainer.new()
	col.position = Vector2(1180, 90)
	col.size = Vector2(620, 860)
	var bh: int = 86 if MODES.size() <= 9 else (72 if MODES.size() <= 10 else 64)   # (button height / gap: more modes, slimmer buttons, so they all fit)
	var gap: int = 14 if MODES.size() <= 9 else (10 if MODES.size() <= 10 else 8)
	col.add_theme_constant_override("separation", gap)
	layer.add_child(col)
	var first: Button = null
	for m in MODES:
		var b := Button.new()
		b.text = m[1]
		b.custom_minimum_size = Vector2(620, bh)
		b.add_theme_font_size_override("font_size", 40 if MODES.size() <= 10 else 34)
		var id: String = m[0]
		var text: String = m[2]
		b.pressed.connect(func(): _pick_mode(id))
		var mpic := AdventureMap.pic("res://assets/menu/mode_%s.png" % id)
		if mpic != null:   # the mode's picture at the button's left end (the name stays centred)
			var mr := TextureRect.new()
			mr.texture = mpic
			mr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			mr.position = Vector2(22, -4)
			mr.size = Vector2(bh + 8, bh + 8)
			mr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(mr)
		b.focus_entered.connect(_set_desc.bind(text))
		b.mouse_entered.connect(func(): b.grab_focus())
		_couch_focus(b, col)
		col.add_child(b)
		mode_buttons[id] = b
		if first == null: first = b
	var dp := PanelContainer.new()
	dp.position = Vector2(60, 860)
	dp.size = Vector2(1060, 120)
	layer.add_child(dp)
	desc = UiTheme.body("", 28, true)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dp.add_child(desc)
	# (no key pressed this session, a handheld or a pad-only couch: pad words only)
	var hint := UiTheme.body("Pads: D-pad / stick + A      Keyboard: arrows / WASD + Enter      F11: fullscreen" if LocalInput.kb_seen else "D-pad / stick: choose      A: select      B: back", 20)
	hint.position = Vector2(60, 1010)
	layer.add_child(hint)
	var sel := 0
	for i in MODES.size():
		if MODES[i][0] == mode: sel = i
	if not GameConfig.seen_tutorial:   # new here: point at QUICK FIGHT before the first fight (and start on it), then at HOW TO PLAY
		var first_fight := int(GameConfig.rec.get("fights", 0)) == 0
		var hi := 0
		for i in MODES.size():
			if MODES[i][0] == ("quick" if first_fight else "howto"): hi = i
		if first_fight: sel = hi
		var tip := UiTheme.badge("New here? Start here!" if first_fight else "New here? Try HOW TO PLAY", UiTheme.ORANGE, 22)
		layer.add_child(tip)
		var tw: float = tip.get_combined_minimum_size().x
		tip.position = Vector2(1180 - 48 - tw, col.position.y + hi * (bh + gap) + bh / 2 - 21)   # just left of its button
	if attract == null: (col.get_child(sel) as Button).grab_focus.call_deferred()
	desc.text = MODES[sel][2]

func _set_desc(text: String) -> void:
	if desc != null and is_instance_valid(desc): desc.text = text

var mode_buttons := {}   # main menu: mode id -> its button

## Main menu buttons read from across a room: the focused one turns cream with a thick orange rim and grows 10%,
## the others dim a little. (Replaces UiTheme.juice's smaller pop on these.)
func _couch_focus(b: Button, col: Control) -> void:
	b.set_meta("juiced", true)   # (UiTheme.juice_tree leaves it alone)
	var hot := UiTheme.slab(UiTheme.CREAM, UiTheme.ORANGE, 10, 18, 7, UiTheme.BTN_SKEW)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color.WHITE
	ring.set_border_width_all(6)
	ring.set_corner_radius_all(24)
	ring.set_expand_margin_all(9)
	ring.expand_margin_bottom = 18.0
	ring.skew = Vector2(UiTheme.BTN_SKEW, 0)
	ring.anti_aliasing = true
	b.add_theme_stylebox_override("focus", ring)
	var grow := func(on: bool) -> void:
		if not b.is_inside_tree(): return
		b.pivot_offset = b.size * 0.5
		if on:
			b.add_theme_stylebox_override("normal", hot)
			b.add_theme_stylebox_override("hover", hot)
			b.add_theme_color_override("font_focus_color", UiTheme.ORANGE.darkened(0.25))
			b.add_theme_color_override("font_hover_color", UiTheme.ORANGE.darkened(0.25))
		else:
			b.remove_theme_stylebox_override("normal")
			b.remove_theme_stylebox_override("hover")
			b.remove_theme_color_override("font_focus_color")
			b.remove_theme_color_override("font_hover_color")
		b.z_index = 1 if on else 0
		var tw := b.create_tween().set_parallel(true)
		tw.tween_property(b, "scale", Vector2.ONE * (1.1 if on else 1.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		for o in col.get_children():   # the rest dim while one is lit
			if o is Control and o != b: (o as Control).modulate = Color(0.8, 0.8, 0.86) if on else Color.WHITE
		tw.tween_property(b, "modulate", Color.WHITE, 0.1)
	b.focus_entered.connect(grow.bind(true))
	b.focus_exited.connect(grow.bind(false))
	b.button_down.connect(func(): b.create_tween().tween_property(b, "scale", Vector2.ONE * 1.02, 0.06))
	b.button_up.connect(func(): b.create_tween().tween_property(b, "scale", Vector2.ONE * (1.1 if b.has_focus() else 1.0), 0.14))

## The main menu's lit-button treatment for a button on a cream popup (the white ring vanishes on cream): the focused
## one turns orange with a thick navy ring round it; UiTheme.juice still does the pop.
func _popup_focus(b: Button) -> void:
	var hot := UiTheme.slab(UiTheme.ORANGE, UiTheme.INK, 8, 18, 5, UiTheme.BTN_SKEW)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = UiTheme.INK
	ring.set_border_width_all(5)
	ring.set_corner_radius_all(24)
	ring.set_expand_margin_all(7)
	ring.expand_margin_bottom = 15.0
	ring.skew = Vector2(UiTheme.BTN_SKEW, 0)
	ring.anti_aliasing = true
	b.add_theme_stylebox_override("focus", ring)
	var lit := func(on: bool) -> void:
		if on:
			b.add_theme_stylebox_override("normal", hot)
			b.add_theme_stylebox_override("hover", hot)
			b.add_theme_color_override("font_focus_color", UiTheme.CREAM)
			b.add_theme_color_override("font_hover_color", UiTheme.CREAM)
		else:
			b.remove_theme_stylebox_override("normal")
			b.remove_theme_stylebox_override("hover")
			b.remove_theme_color_override("font_focus_color")
			b.remove_theme_color_override("font_hover_color")
	b.focus_entered.connect(lit.bind(true))
	b.focus_exited.connect(lit.bind(false))

## ARCADE: how tough? EASY / NORMAL / HARD (GameConfig.arcade_diff, remembered), then the fighter select.
const ARCADE_DIFFS := [
	["EASY", "Gentler opponents, and a stronger CPU ally in the co-op fights. A good first run."],
	["NORMAL", "The Arcade as designed: the CPUs get tougher stage by stage."],
	["HARD", "Sharper opponents from the first fight, and your ally won't carry you."],
]
var diff_open := false
var quit_armed := false     # QUIT pressed once: the next press closes the game
var quit_n := 0
var arcade_remix := false   # REMIX picked on the prompt (Progress.remix_unlocked: after the first Arcade clear)
const REMIX_NOTE := "The Arcade remixed: a new stage order, sharper CPUs, mutators, a bigger Gauntlet, an overdriven Colossus and a third phase for the Sun Idol."

func _open_arcade_difficulty() -> void:
	var v := _overlay()
	diff_open = true
	var title := UiTheme.title("ARCADE", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := UiTheme.title("HOW TOUGH?", 30, UiTheme.INK)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var note := UiTheme.body("", 22, true)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size = Vector2(620, 64)
	var focus_me: Button = null
	for d in ARCADE_DIFFS.size():
		var b := Button.new()
		b.text = ARCADE_DIFFS[d][0]
		b.custom_minimum_size = Vector2(0, 74)
		b.add_theme_font_size_override("font_size", 36)
		var dd := d
		b.focus_entered.connect(func(): note.text = tr(String(ARCADE_DIFFS[dd][1])) + "\n" + Progress.diff_coin_text(dd))   # (coins scale with it: Progress.DIFF_COIN_MULT)
		b.mouse_entered.connect(func(): b.grab_focus())
		b.pressed.connect(func():
			GameConfig.arcade_diff = dd
			GameConfig.save_settings()
			arcade_remix = false
			_close_arcade_difficulty(false)
			_show_select())
		_popup_focus(b)
		v.add_child(b)
		if d == clampi(GameConfig.arcade_diff, 0, 2): focus_me = b
	# REMIX: open once the Arcade has been cleared (until then it says how to open it)
	var remix_open := Progress.remix_unlocked()
	var rb := Button.new()
	rb.text = "REMIX" if remix_open else "REMIX  (LOCKED)"
	rb.custom_minimum_size = Vector2(0, 74)
	rb.add_theme_font_size_override("font_size", 36)
	if remix_open: rb.add_theme_color_override("font_color", UiTheme.ORANGE)
	else: rb.modulate = Color(0.75, 0.75, 0.8)
	rb.focus_entered.connect(func(): note.text = tr(REMIX_NOTE) + ("" if remix_open else "\n" + tr("Clear the Arcade once to open it.")))
	rb.mouse_entered.connect(func(): rb.grab_focus())
	rb.pressed.connect(func():
		if not remix_open:
			if menu_sfx != null: menu_sfx.play("clank")
			return
		arcade_remix = true
		_close_arcade_difficulty(false)
		_show_select())
	_popup_focus(rb)
	v.add_child(rb)
	if remix_open and arcade_remix: focus_me = rb
	v.add_child(note)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(0, 56)
	back.pressed.connect(func(): _close_arcade_difficulty(true))
	_popup_focus(back)
	v.add_child(back)
	UiTheme.juice_tree.call_deferred(v)
	if focus_me != null: focus_me.grab_focus.call_deferred()

func _close_arcade_difficulty(back: bool) -> void:
	diff_open = false
	_close_overlay(mode_buttons.get("arcade", null) if back else null)

## The difficulty prompt's keys: WASD / P1's fight keys as on the other screens, Back (K / Esc / a pad's B) closes it.
## (Arrows, Enter, the D-pad and A work through the GUI focus.)
func _diff_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		var a := _key_action(e.physical_keycode)
		if a.is_empty(): return
		if a[1] == "back":
			_close_arcade_difficulty(true)
			get_viewport().set_input_as_handled()
		elif a[0] == 0 and e.physical_keycode in [LocalInput.kb[0][0], LocalInput.kb[0][1], LocalInput.kb[0][2], LocalInput.kb[0][3]]:
			_focus_step("ui_" + String(a[1]))
			get_viewport().set_input_as_handled()
		elif a[0] == 0 and a[1] == "ok" and e.physical_keycode != KEY_ENTER:
			var f := get_viewport().gui_get_focus_owner()
			if f is BaseButton: (f as BaseButton).pressed.emit()
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B:
		_close_arcade_difficulty(true)
		get_viewport().set_input_as_handled()

func _pick_mode(id: String) -> void:
	match id:
		"quit":   # press again to quit (a stray press doesn't close the game)
			var qb: Button = mode_buttons.get("quit", null)
			if qb == null or quit_armed: get_tree().quit()
			else:
				quit_armed = true
				quit_n += 1
				var n := quit_n
				qb.text = "PRESS AGAIN TO QUIT"
				_set_desc("Press QUIT again to close the game.")
				get_tree().create_timer(2.0).timeout.connect(func():
					if n != quit_n: return
					quit_armed = false
					if is_instance_valid(qb): qb.text = "QUIT")
				qb.focus_exited.connect(func():
					quit_armed = false
					if is_instance_valid(qb): qb.text = "QUIT", CONNECT_ONE_SHOT)
		"options":
			mode = id   # (back on the main menu, the focus returns here, not to the last mode played)
			_show_options()
		"daily", "extras":
			mode = id
			ExtrasMenu.open(self, id)   # Daily Brawl / the challenge board and extras (view/extras_menu.gd)
		"howto":   # the lesson: Training with the last fighter picked, against the next one standing still
			mode = id
			_go(["--local", "--tutorial", "--p1=%d" % pick[0], "--p2=%d" % ((pick[0] + 1) % FighterDB.defs.size())])
		"arcade":   # how hard first, then the fighter
			mode = id
			_open_arcade_difficulty()
		"quick":   # QUICK FIGHT: straight in (main.gd quick_fight); the first one on this machine shows the controls card
			mode = id
			var n := FighterDB.defs.size()
			if not GameConfig.picked_before:   # (the very first time: a random fighter)
				pick[0] = randi() % n
			costume[0] = _start_costume(0)
			var qa := ["--local", "--quick", "--p1=%d" % pick[0], "--solo", "--stage=-1"]
			if int(GameConfig.rec.get("fights", 0)) == 0: qa.append("--first-hint")
			stage_pick = GameConfig.last_stage   # (not the random stage: Versus keeps its own)
			for p in range(1, 4): joined[p] = false
			costume[1] = 0; costume[2] = 0; costume[3] = 0
			_go(qa)
		_:
			mode = id
			_show_select()

## SELECT: the grid in the middle; four player panels, P1 / P3 on the left and P2 / P4 on the right. Players 2-4 join
## with Start on their own pad (P2 also with Numpad Enter); a seat nobody joins is a CPU.
func _show_select() -> void:
	screen = SCR_SELECT
	_clear()
	_set_bg("res://assets/ui/title_bg.jpg", 0.62)
	locked = [false, false, false, false]
	proceed_at = -1.0
	costume[0] = _start_costume(0)   # (P1's fighter in the colours the WARDROBE picked)
	for q in range(1, 4):
		if q >= _max_players():
			joined[q] = false
			costume[q] = 0
	_sync_seats()
	var title := UiTheme.title("CHOOSE YOUR FIGHTER", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(560, 26)
	title.size = Vector2(800, 90)
	layer.add_child(title)
	var mb := UiTheme.badge(_mode_name(), UiTheme.ORANGE, 24)
	mb.position = Vector2(860, 112)
	layer.add_child(mb)
	mb.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mb.reset_size.call_deferred()
	(func(): mb.position.x = 960 - mb.size.x / 2).call_deferred()
	# the grid: every fighter, then RANDOM
	var nf := FighterDB.defs.size()
	for p in 4:   # (a cursor left on RANDOM, or a roster that shrank)
		pick[p] = clampi(int(pick[p]), 0, nf)
	var grid := GridContainer.new()
	grid.columns = GRID_COLS
	grid.add_theme_constant_override("h_separation", TILE_GAP)
	grid.add_theme_constant_override("v_separation", TILE_GAP)
	grid.position = Vector2(960 - (GRID_COLS * TILE_W + (GRID_COLS - 1) * TILE_GAP) / 2.0, 168)
	layer.add_child(grid)
	for i in nf + 1: grid.add_child(_tile(i))
	for p in 4: sides.append(_side(p))
	# who's on what: each seat's keyboard / pad (numbered as connected), and the pads nobody has yet
	var rows := (nf + 1 + GRID_COLS - 1) / GRID_COLS
	var gw := GRID_COLS * TILE_W + (GRID_COLS - 1) * TILE_GAP
	var wy := 168.0 + rows * TILE_H + (rows - 1) * TILE_GAP + 14.0
	who_label = RichTextLabel.new()
	who_label.bbcode_enabled = true
	who_label.scroll_active = false
	who_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who_label.position = Vector2(960 - gw / 2.0, wy)
	who_label.fit_content = true   # (as tall as its lines: one per seat, and the free pads)
	who_label.size = Vector2(gw, 0)
	who_label.add_theme_font_size_override("normal_font_size", 19)
	who_label.add_theme_font_size_override("bold_font_size", 19)
	who_label.add_theme_color_override("default_color", Color(1, 1, 1, 0.92))
	who_label.add_theme_color_override("font_outline_color", UiTheme.INK)
	who_label.add_theme_constant_override("outline_size", 5)
	var wsb := StyleBoxFlat.new()
	wsb.bg_color = Color(UiTheme.INK, 0.72)
	wsb.set_corner_radius_all(12)
	wsb.content_margin_left = 16; wsb.content_margin_right = 16; wsb.content_margin_top = 6; wsb.content_margin_bottom = 6
	who_label.add_theme_stylebox_override("normal", wsb)
	layer.add_child(who_label)
	# the side panels show live 3D models: load the picks first, then everyone (background threads)
	var real_picks: Array = []
	for p in 4: real_picks.append(int(pick[p]) % nf)
	ModelFighterView.preload_fighters(real_picks, false)
	ModelFighterView.preload_fighters(range(nf), false)
	# the controls, on one line under everything (the side panels end above it, so it can use the full width)
	var hint := UiTheme.body("", 20)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 1004)
	hint.size = Vector2(1920, 40)
	hint.text = _select_hint()
	layer.add_child(hint)
	_refresh_select()
	menu_sfx.announce("choose", true, 0.2)

## The select screen's controls line, in the keys actually bound (P1's keyboard, keyboard 2's layout).
func _select_hint() -> String:
	var mv := PackedStringArray()
	for i in 4: mv.append(LocalInput.key_name(int(LocalInput.kb[0][[0, 2, 1, 3][i]])))
	var mvs := "".join(mv) if "".join(mv).length() == 4 else "/".join(mv)
	var parts := PackedStringArray()
	if not LocalInput.kb_seen:   # (no key pressed this session: a handheld, or a pad-only couch. Pad words only)
		parts.append(tr("Stick / D-pad: choose   ·   A: pick"))
		if _max_players() > 1: parts.append(tr("Another pad: any button to join"))
		if _any_costumes(): parts.append(tr("Costume: Y"))
		parts.append(tr("Back: B"))
		return "      ·      ".join(parts)
	parts.append(tr("P1: %s + %s") % [mvs, LocalInput.key_name(int(LocalInput.kb[0][4]))])
	if _max_players() > 1:
		parts.append(tr("Another pad: any button to join"))
		var k2 := tr("Keyboard P2: %s to join") % LocalInput.kb_join_label(1)
		if LocalInput.kb2_preset == 0: k2 += tr("  (no numpad? Options > Controls)")
		parts.append(k2)
	if _any_costumes(): parts.append(tr("Costume: %s / Y") % LocalInput.key_name(int(LocalInput.kb[0][7])))
	parts.append(tr("Back: B / %s / Esc") % LocalInput.key_name(int(LocalInput.kb[0][5])))
	return "      ·      ".join(parts)

## Has any fighter more than one costume unlocked (Progress)? The costume picker only shows then.
func _any_costumes() -> bool:
	for d in FighterDB.defs:
		if _costumes(String(d["id"])).size() > 1: return true
	return false

## The costumes a fighter has unlocked (Progress.costumes_unlocked: costume numbers, 0 = the usual colours).
func _costumes(fid: String) -> Array:
	var out: Array = []
	for c in Progress.costumes_unlocked(fid): out.append(int(c))
	if not out.has(0): out.push_front(0)
	return out

func _p2_mode() -> bool:
	return mode == "versus" or mode == "training"

## How many players can join this mode on the select screen: Versus 4, Training 2 (you and the dummy), others 1.
func _max_players() -> int:
	return 4 if mode == "versus" else (2 if mode in ["training", "arcade", "adventure"] else 1)   # (Arcade and Adventure: P2 plays them co-op)

func _mode_name() -> String:
	for m in MODES:
		if m[0] == mode: return m[1] + (" REMIX" if mode == "arcade" and arcade_remix else "")
	return mode.to_upper()

## A grid tile: fighter i's face and name, or (i = roster size) RANDOM.
func _tile(i: int) -> Control:
	var rnd: bool = i >= FighterDB.defs.size()
	var def: Dictionary = {} if rnd else FighterDB.defs[i]
	var outer := Control.new()
	outer.custom_minimum_size = Vector2(TILE_W, TILE_H)
	outer.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(panel)
	var sb := UiTheme.slab(Color(0.15, 0.2, 0.42, 0.95), UiTheme.INK, 8, 18, 5)
	sb.content_margin_left = 6; sb.content_margin_right = 6; sb.content_margin_top = 6; sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	outer.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			var p: int = 0 if e.button_index == MOUSE_BUTTON_LEFT else (1 if e.button_index == MOUSE_BUTTON_RIGHT and joined[1] else -1)
			if p < 0 or locked[p]: return
			if pick[p] == i: _confirm(p)
			else:
				pick[p] = i
				_refresh_select())
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	panel.add_child(v)
	if rnd:
		var q := UiTheme.title("?", 110, UiTheme.GOLD)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.custom_minimum_size = Vector2(TILE_W - 12, TILE_H - 60)
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(q)
	else:
		var face := TextureRect.new()
		face.custom_minimum_size = Vector2(TILE_W - 12, TILE_H - 60)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.texture = UiTheme.fighter_art(def["id"], "face")
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(face)
	var name := UiTheme.title("RANDOM" if rnd else String(def["name"]).to_upper(), 16, Color.WHITE, 2)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.custom_minimum_size = Vector2(TILE_W - 12, 44)
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(name)
	if not rnd:   # cleared the Arcade with this fighter: a small stamp with the best rank (Progress)
		var st: Dictionary = Progress.fighter_stamp(String(def["id"]))
		if bool(st.get("cleared", false)):
			var rk := String(st.get("rank", ""))
			var cs := UiTheme.badge("★ " + (rk if rk != "" else "CLEAR"), UiTheme.ORANGE, 15, 2)   # (placed by a fixed offset: it mustn't grow much)
			outer.add_child(cs)
			cs.position = Vector2(TILE_W / 2.0 - 26, -12)
		_mastery_frame(outer, String(def["id"]))
	var badges := []
	for q in 4:   # P1 / P2 on the top corners, P3 / P4 on the bottom ones
		var b := UiTheme.badge("P%d" % (q + 1), UiTheme.p_color(q), 19)
		outer.add_child(b)
		b.position = Vector2(-12 if q % 2 == 0 else TILE_W - 42, -14 if q < 2 else TILE_H - 26)
		badges.append(b)
	tiles.append({"panel": outer, "style": sb, "badges": badges})
	return outer

## Fighter mastery on a select tile (Progress.mastery): a portrait frame from level 3 (bronze, silver, gold, then a
## two-tone prism at the top level) and a small level pip.
const FRAME_COLORS := [Color.TRANSPARENT, Color(0.82, 0.52, 0.26), Color(0.86, 0.9, 0.98), Color(1.0, 0.84, 0.3), Color(0.55, 0.95, 1.0)]
func _mastery_frame(outer: Control, fid: String) -> void:
	var md: Dictionary = Progress.mastery(fid)
	var lv: int = int(md["level"])
	if lv <= 0: return
	var fr: int = int(md["frame"])
	if fr > 0:
		for ring in (2 if fr == 4 else 1):
			var pnl := Panel.new()
			var fsb := StyleBoxFlat.new()
			fsb.draw_center = false
			fsb.border_color = FRAME_COLORS[fr] if ring == 0 else Color(1.0, 0.45, 0.85)
			fsb.set_border_width_all(4 if ring == 0 else 2)
			fsb.set_corner_radius_all(14)
			fsb.anti_aliasing = true
			pnl.add_theme_stylebox_override("panel", fsb)
			var inset := 7.0 + ring * 5.0
			pnl.position = Vector2(inset, inset)
			pnl.size = Vector2(TILE_W - inset * 2.0, TILE_H - 56 - inset)
			pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			outer.add_child(pnl)
	var pip := UiTheme.badge("Lv%d" % lv, FRAME_COLORS[maxi(fr, 1)].darkened(0.35) if fr > 0 else UiTheme.INK.lightened(0.25), 13, 1)   # (LARGE: 14 px; at 22 it sat on the fighter's name)
	outer.add_child(pip)
	pip.position = Vector2(TILE_W - 50, TILE_H - 78)
	var medal := Progress.frame_medal(fr)
	if medal != null:   # the frame's medal beside the level pip
		var mr := TextureRect.new()
		mr.texture = medal
		mr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mr.size = Vector2(34, 34)
		mr.position = Vector2(TILE_W - 84, TILE_H - 86)
		mr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		outer.add_child(mr)

func _side(p: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.position = Vector2(30 if p % 2 == 0 else 1390, 140 if p < 2 else 572)
	panel.size = Vector2(500, 412)
	var sb := UiTheme.slab(Color(UiTheme.CREAM, 0.96), UiTheme.p_color(p), 10, 24, 6)
	sb.content_margin_left = 14; sb.content_margin_right = 16; sb.content_margin_top = 10; sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)
	var v := HBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var left := VBoxContainer.new()
	v.add_child(left)
	left.add_child(UiTheme.badge("P%d" % (p + 1), UiTheme.p_color(p), 24))
	var art := Portrait3D.new("full", p, false)   # the fighter in 3D, idling on a turning pedestal
	art.custom_minimum_size = Vector2(190, 330)
	left.add_child(art)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 5)
	v.add_child(right)
	var name := UiTheme.title("", 32, UiTheme.p_color(p).lerp(Color.WHITE, 0.15))
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(name)
	var arch := UiTheme.body("", 20, true)
	right.add_child(arch)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 3)
	right.add_child(stats)
	var specials := RichTextLabel.new()   # each special with the buttons that do it, in this player's device's names
	specials.bbcode_enabled = true
	specials.fit_content = true
	specials.scroll_active = false
	specials.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	specials.mouse_filter = Control.MOUSE_FILTER_IGNORE
	specials.add_theme_font_size_override("normal_font_size", 17)
	specials.add_theme_font_size_override("bold_font_size", 17)
	specials.add_theme_color_override("default_color", UiTheme.INK)
	right.add_child(specials)
	var costume_l := UiTheme.body("", 16, true)   # COSTUME 2 / 3 (only with more than one unlocked)
	costume_l.modulate.a = 0.8
	right.add_child(costume_l)
	# READY! stamps over the fighter's pedestal (not over the stat bars); PRESS START sits over the panel
	var stamp := UiTheme.title("READY!", 60, UiTheme.GOLD)
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stamp.position = panel.position + Vector2(4, 296)
	stamp.size = Vector2(230, 100)
	stamp.pivot_offset = stamp.size * 0.5
	stamp.rotation = -0.12
	stamp.visible = false
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(stamp)
	var join := VBoxContainer.new()
	join.alignment = BoxContainer.ALIGNMENT_CENTER
	join.visible = false
	var jt := UiTheme.title("PRESS START", 48, UiTheme.p_color(p))
	jt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	join.add_child(jt)
	var info := UiTheme.body("", 20, true)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	join.add_child(info)
	panel.add_child(join)
	return {"panel": panel, "style": sb, "v": v, "art": art, "name": name, "arch": arch, "stats": stats, "specials": specials, "ready": stamp, "join": join, "jt": jt, "info": info, "costume": costume_l}

func _refresh_select() -> void:
	if screen != SCR_SELECT: return
	_refresh_who()
	for i in tiles.size():
		var tl: Dictionary = tiles[i]
		var col := UiTheme.INK
		var any := false
		for q in 4:
			var on: bool = joined[q] and pick[q] == i
			tl["badges"][q].visible = on
			if on:
				col = UiTheme.p_color(q) if not any else col.lerp(UiTheme.p_color(q), 0.5)
				any = true
		tl["style"].border_color = col
		tl["style"].bg_color = Color(0.22, 0.3, 0.6, 0.95) if any else Color(0.15, 0.2, 0.42, 0.92)
		var want := 1.07 if any else 1.0
		var pan: Control = tl["panel"]
		if not is_equal_approx(pan.scale.x, want) and pan.is_inside_tree():
			pan.pivot_offset = pan.custom_minimum_size * 0.5
			pan.z_index = 1 if want > 1.0 else 0
			pan.create_tween().tween_property(pan, "scale", Vector2.ONE * want, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for p in sides.size():
		var sd: Dictionary = sides[p]
		var here: bool = joined[p]
		sd["v"].modulate.a = 1.0 if here else 0.0
		# (hidden for real, not just see-through: a see-through 3D portrait still drew its fighter every frame,
		# three of them in a solo Versus; 2026-11-27)
		sd["art"].visible = here and int(pick[p]) < FighterDB.defs.size()
		sd["join"].visible = not here
		sd["panel"].visible = p < maxi(_max_players(), 2)
		sd["ready"].visible = here and locked[p] and sd["panel"].visible
		sd["style"].bg_color = Color(UiTheme.CREAM, 0.94) if here else Color(UiTheme.CREAM, 0.55)
		if not here:
			sd["jt"].visible = p < _max_players()
			if p < _max_players():
				sd["info"].text = tr("Any button on a free pad") + (("\n" + tr("Keyboard: %s") % LocalInput.kb_join_label(1).replace(" ", " ")) if LocalInput.seat_of_kb(1) < 0 else "") +("\n" + tr("(nobody joins: a CPU fights here)") if mode == "versus" else ("\n" + tr("to play the whole Arcade together") if mode == "arcade" else (("\n" + tr("to play the whole Adventure together")) if mode == "adventure" else "")))
			else:
				sd["info"].text = tr("P%d can join a fight in progress:\npress Start on another pad%s.") % [p + 1, (tr(" (or %s)") % LocalInput.kb_join_label(1)) if p == 1 else ""]
			continue
		if int(pick[p]) >= FighterDB.defs.size():   # on RANDOM: who it'll be is decided when they confirm
			sd["art"].modulate.a = 0.0
			sd["name"].text = "RANDOM"
			sd["arch"].text = "Anyone could turn up!"
			for c in sd["stats"].get_children(): c.queue_free()
			sd["specials"].text = ""
			sd["costume"].text = ""
			continue
		sd["art"].modulate.a = 1.0
		var def: Dictionary = FighterDB.defs[pick[p]]
		sd["art"].set_fighter(pick[p], _menu_look(p))
		sd["name"].text = String(def["name"]).to_upper()
		var arch := String(def.get("archetype", ""))
		sd["arch"].text = tr(arch) if tr(arch) != arch else arch.capitalize()   # (data/locale: archetypes keyed in lower case)
		var mdd: Dictionary = Progress.mastery(String(def["id"]))   # mastery: the title earned and the level
		if int(mdd["level"]) > 0: sd["arch"].text += "\n★ %s · Lv %d/%d" % [Progress.title_text(String(mdd["title"])).to_upper(), mdd["level"], mdd["max"]]
		var cl: Array = _costumes(String(def["id"]))
		sd["costume"].text = (tr("COSTUME %d / %d   (%s to change)") % [maxi(cl.find(int(costume[p])), 0) + 1, cl.size(), _seat_key(p, 7)]) if cl.size() > 1 else ""
		for c in sd["stats"].get_children(): c.queue_free()
		sd["stats"].add_child(UiTheme.stat("Speed", (int(def["run_speed"]) - 60) / 40.0))
		sd["stats"].add_child(UiTheme.stat("Power", (int(def["weight"]) - 50) / 110.0))
		sd["stats"].add_child(UiTheme.stat("Jump", (int(def["jump_vel"]) - 230) / 110.0 + (0.12 if int(def.get("air_jumps", 0)) > 0 else 0.0)))
		sd["stats"].add_child(UiTheme.stat("Toughness", (5000 - int(def.get("defense_q12", 4096))) / 1900.0))
		sd["specials"].text = _specials_text(p, def)

## A side panel's specials: each with the buttons that do it for that player ("J+Space: Gale Rise", "X+A (LB): ..."),
## then the Clobber Mode moves. Redone every so often (_process), so it follows a switch between keyboard and pad.
func _specials_text(p: int, def: Dictionary) -> String:
	var ml: Array = def["move_list"]
	var mi: Dictionary = def["move_index"]
	var out := PackedStringArray()
	for k in 2:
		var key := "sp%d" % (k + 1)
		if not mi.has(key): continue
		var nm: String = tr(str(ml[mi[key]].get("special", key)))
		var combo := "%s+%s" % [LocalInput.button_label(p, LocalInput.ACT_ATTACK if k == 0 else LocalInput.ACT_ACTION), LocalInput.button_label(p, LocalInput.ACT_JUMP)]
		var sh := LocalInput.button_label(p, LocalInput.ACT_SP1 + k)
		if sh != "": combo += " (%s)" % sh
		out.append("[b]%s[/b]:  %s" % [combo.replace("[", "[lb]"), nm])
	var pcn: Array = FighterDB.pc_names(def)
	out.append("%s: %s · %s · %s" % [tr(UiTheme.TERM_MODE), tr(pcn[0]), tr(pcn[1]), tr(pcn[2])])   # (no-break space before each dot: a wrapped line never starts with one)
	return "\n".join(out)

## The costume seat p shows on the select screen: the one picked, swapped for the other look when an earlier joined
## player is on the same fighter in the same costume (as main.gd does in the arena).
func _menu_look(p: int) -> int:
	var want: int = int(costume[p])
	var used: Array[int] = []
	for q in p:
		if joined[q] and pick[q] == pick[p]: used.append(_menu_look(q))
	for c in [want, 1 if want == 0 else 0]:
		if not used.has(int(c)): return int(c)
	return want

## The key / button name for one of seat p's actions (keyboard scheme or pad), for prompts.
func _seat_key(p: int, action: int) -> String:
	if action == 7 and LocalInput.seat_uses_pad(p): return LocalInput.pad_label(JOY_BUTTON_Y, LocalInput.seat_family(p))
	return LocalInput.button_label(p, action)

## Move a player's cursor on the grid (wraps).
func _move(p: int, d: Vector2i) -> void:
	if screen != SCR_SELECT or not joined[p] or locked[p]: return
	var n := FighterDB.defs.size() + 1   # (the fighters, then RANDOM)
	var rows := (n + GRID_COLS - 1) / GRID_COLS
	var c: int = int(pick[p]) % GRID_COLS
	var r: int = int(pick[p]) / GRID_COLS
	c = (c + d.x + GRID_COLS) % GRID_COLS
	r = (r + d.y + rows) % rows
	pick[p] = mini(r * GRID_COLS + c, n - 1)
	costume[p] = _start_costume(p)
	_refresh_select()

## Action (L) / a pad's Y: the next costume this player has unlocked for the fighter under their cursor.
func _cycle_costume(p: int) -> void:
	if screen != SCR_SELECT or not joined[p] or locked[p] or int(pick[p]) >= FighterDB.defs.size(): return
	var cl: Array = _costumes(String(FighterDB.defs[pick[p]]["id"]))
	if cl.size() < 2: return
	costume[p] = cl[(maxi(cl.find(int(costume[p])), 0) + 1) % cl.size()]
	menu_sfx.play("pickup", -6.0)
	_refresh_select()

## RANDOM confirmed: a fighter nobody else has picked, where the roster allows.
func _resolve_random(p: int) -> void:
	var n := FighterDB.defs.size()
	if int(pick[p]) < n: return
	var c := randi() % n
	for tries in n:
		var clash := false
		for q in 4:
			if q != p and joined[q] and pick[q] == c: clash = true
		if not clash: break
		c = (c + 1) % n
	pick[p] = c
	costume[p] = _start_costume(p)

func _join(p: int) -> void:
	if screen != SCR_SELECT or p < 1 or p >= _max_players() or joined[p]: return
	joined[p] = true
	locked[p] = false
	proceed_at = -1.0
	for tries in FighterDB.defs.size():   # start on a fighter nobody else is on
		var clash := false
		for q in 4:
			if q != p and joined[q] and pick[q] == pick[p]: clash = true
		if not clash: break
		pick[p] = (int(pick[p]) + 1) % FighterDB.defs.size()
	menu_sfx.announce("here_we_go", true)
	_refresh_select()

func _confirm(p: int) -> void:
	if screen != SCR_SELECT: return
	if not joined[p]:
		_join(p)
		return
	if locked[p]: return
	_resolve_random(p)
	locked[p] = true
	ModelFighterView.preload_fighters([pick[p]])   # start loading the model now (background thread)
	if p < sides.size(): sides[p]["art"].cheer()
	menu_sfx.announce("name_" + FighterDB.voice_id(FighterDB.defs[pick[p]]), true)
	_refresh_select()
	var all := true
	for q in 4:
		if joined[q] and not locked[q]: all = false
	if all: proceed_at = t + 0.9

func _back(p: int) -> void:
	match screen:
		SCR_SELECT:
			if locked[p]:
				locked[p] = false
				proceed_at = -1.0
				_refresh_select()
			elif p > 0 and joined[p]:
				LocalInput.release(p)   # (that pad or keyboard is free to join again)
				_seat_left(p)
			elif p == 0:
				_show_main()
		SCR_STAGE, SCR_ONLINE: _show_select()
		SCR_OPTIONS: _show_main()
		SCR_ACCESS: _show_options(true)
		SCR_GFX: _show_options(false, true)

## A player left the select screen (B, their pad unplugged, their pad handed back to P1): the seat is a CPU again,
## in the normal colours, and if everyone still here is locked in, the fight starts (it used to wait for someone to
## press something that no longer did anything).
func _seat_left(p: int) -> void:
	joined[p] = false
	locked[p] = false
	costume[p] = 0
	proceed_at = -1.0
	var all := true
	for q in 4:
		if joined[q] and not locked[q]: all = false
	if all and joined[0]: proceed_at = t + 0.9
	_refresh_select()

## The colours a seat starts in for its fighter: P1 wears what the WARDROBE says for that fighter (the others, and
## online, the normal ones: Progress.seat_costumes).
func _start_costume(p: int) -> int:
	if p != 0 or int(pick[p]) >= FighterDB.defs.size(): return 0
	return Progress.chosen_costume(String(FighterDB.defs[pick[p]]["id"]))

func _after_select() -> void:
	GameConfig.last_p1 = pick[0]
	GameConfig.last_p2 = pick[1]
	cpu_picks.clear()
	var n := FighterDB.defs.size()
	if mode == "versus":
		# the CPUs: different fighters from the players' where the roster allows
		var taken := [pick[0]]
		var cpus := 0
		for q in range(1, 4):
			if joined[q]: taken.append(pick[q])
			else: cpus += 1
		for k in cpus:
			var c := randi() % n
			for tries in n:
				if not c in taken: break
				c = (c + 1) % n
			taken.append(c)
			cpu_picks.append(c)
		ModelFighterView.preload_fighters(cpu_picks)
	elif mode == "training":
		ModelFighterView.preload_fighters([pick[1] if joined[1] else (pick[0] + 1) % n])
	match mode:
		"versus", "training": _show_stage()
		"online": _show_online()
		_: _launch()

## STAGE: the stage cards in two rows with Random (ten and Random: two rows of six, the cards narrower to fit), the
## stage's tip, the match rules, and FIGHT!
func _show_stage() -> void:
	screen = SCR_STAGE
	_clear()
	_set_bg(UiTheme.stage_card(maxi(stage_pick, 0)), 0.55)
	var title := UiTheme.title("CHOOSE A STAGE", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 24)
	title.size = Vector2(1920, 90)
	layer.add_child(title)
	var grid := GridContainer.new()
	var cols := maxi(5, ceili((Stage.STAGES.size() + 1) / 2.0))
	var card_w := mini(320, (1700 - 18 * (cols - 1)) / cols)
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	grid.position = Vector2((1920 - (card_w * cols + 18 * (cols - 1))) / 2, 140)
	layer.add_child(grid)
	var focus_me: Button = null
	for k in Stage.STAGES.size() + 1:
		var idx: int = k if k < Stage.STAGES.size() else -1
		var b := Button.new()
		b.custom_minimum_size = Vector2(card_w, 230)
		b.text = ""
		UiTheme.unskew(b)
		b.toggle_mode = true
		b.button_pressed = idx == stage_pick
		var img := TextureRect.new()
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		img.offset_left = 10; img.offset_top = 10; img.offset_right = -10; img.offset_bottom = -56
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var p := UiTheme.stage_card(idx)
		if idx >= 0 and p != "": img.texture = load(p)
		b.add_child(img)
		var nl := UiTheme.title(Stage.STAGES[idx][0].to_upper() if idx >= 0 else "RANDOM", 22 if card_w >= 300 else 19, UiTheme.INK)
		nl.add_theme_constant_override("outline_size", 0)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		nl.offset_top = -50; nl.offset_bottom = -10
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(nl)
		if idx < 0:
			var q := UiTheme.title("?", 120, UiTheme.INK)
			q.add_theme_constant_override("outline_size", 0)
			q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			q.set_anchors_preset(Control.PRESET_FULL_RECT)
			q.offset_bottom = -40
			q.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(q)
		b.focus_entered.connect(func(): _focus_stage(idx))
		b.mouse_entered.connect(func(): b.grab_focus())
		b.pressed.connect(func():
			stage_pick = idx
			_launch())
		grid.add_child(b)
		if idx == stage_pick: focus_me = b
	var info := PanelContainer.new()
	info.position = Vector2(110, 650)
	info.size = Vector2(1700, 120)
	layer.add_child(info)
	var iv := VBoxContainer.new()
	info.add_child(iv)
	stage_name = UiTheme.title("", 34, UiTheme.ORANGE)
	iv.add_child(stage_name)
	stage_tip = UiTheme.body("", 24, true)
	stage_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	iv.add_child(stage_tip)
	# match rules: click to cycle
	var rrow := HBoxContainer.new()
	rrow.position = Vector2(110, 820)
	rrow.add_theme_constant_override("separation", 14)
	layer.add_child(rrow)
	var how: Label = null
	if mode == "versus":   # how a match is won, just above the rules (on a dark strip: the stage art is busy)
		var hp := _dark_strip()
		hp.position = Vector2(100, 774)
		layer.add_child(hp)
		how = UiTheme.title("", 24, UiTheme.GOLD_HI)
		hp.add_child(how)
	var tb := _small_button(); var ib := _small_button(); var zb := _small_button(); var cb := _small_button(); var mb := _small_button()
	var isw := _small_button(); isw.text = "ITEM SWITCH"
	var mutb := _small_button()   # party mutators + ghosts (view/mutators_panel.gd)
	var kob := _small_button()    # how a round is won (VS_MODES): last one standing, the KO race (GameConfig.rules_respawn) or a party mode (rules_party)
	for b in [tb, ib, zb, cb, mb, isw, mutb, kob]: rrow.add_child(b)
	kob.visible = mode == "versus"
	var refresh := func():
		var vm: Array = VS_MODES[GameConfig.vs_mode()]
		kob.text = tr("MODE") + ": " + tr(str(vm[0]))
		if how != null:
			how.text = tr("MATCH: FIRST TO %d ROUNDS   ·   %s") % [GameConfig.MATCH_WINS, tr(str(vm[1]))]
		tb.text = UiTheme.tr_pair("TIME: " + GameConfig.time_name(GameConfig.rules_time).to_upper())
		ib.text = UiTheme.tr_pair("ITEMS: " + GameConfig.ITEM_NAMES[GameConfig.rules_items].to_upper()) + ("*" if GameConfig.rules_item_mask != Sim.ITEM_MASK_ALL and GameConfig.rules_items > 0 else "")
		zb.text = UiTheme.tr_pair("HAZARDS: " + ("ON" if GameConfig.rules_hazards == 1 else "OFF"))
		cb.text = UiTheme.tr_pair("CPU: " + GameConfig.CPU_NAMES[GameConfig.rules_cpu].to_upper())
		cb.tooltip_text = Progress.diff_coin_text(GameConfig.rules_cpu)   # (fights against CPUs pay by their strength)
		mb.text = UiTheme.tr_pair("TEAMS: 1&3 VS 2&4" if GameConfig.rules_teams == 1 else "TEAMS: OFF")
		mutb.text = MutatorsPanel.summary()
	tb.pressed.connect(func():
		var k := GameConfig.TIME_CHOICES.find(GameConfig.rules_time)
		GameConfig.rules_time = GameConfig.TIME_CHOICES[(k + 1) % GameConfig.TIME_CHOICES.size()]
		refresh.call())
	ib.pressed.connect(func():
		GameConfig.rules_items = (GameConfig.rules_items + 1) % 4
		refresh.call())
	zb.pressed.connect(func():
		GameConfig.rules_hazards = 1 - GameConfig.rules_hazards
		refresh.call())
	cb.pressed.connect(func():
		GameConfig.rules_cpu = (GameConfig.rules_cpu + 1) % 3
		refresh.call())
	mb.pressed.connect(func():
		GameConfig.rules_teams = 1 - GameConfig.rules_teams
		refresh.call())
	isw.pressed.connect(func(): _open_item_switch(isw, refresh))
	mutb.pressed.connect(func():
		var mv := _overlay()
		var mfirst := MutatorsPanel.build(mv, func():
			GameConfig.save_settings()
			_close_overlay(mutb)
			refresh.call())
		mfirst.grab_focus.call_deferred())
	kob.pressed.connect(func():
		GameConfig.set_vs_mode(GameConfig.vs_mode() + 1)   # (with no time limit set, a KO race runs Sim.RESPAWN_TIME, a party mode Sim.PARTY_TIME)
		GameConfig.save_settings()
		refresh.call())
	kob.focus_entered.connect(func():   # (what the mode is, in the info panel)
		if stage_tip == null: return
		var vm: Array = VS_MODES[GameConfig.vs_mode()]
		stage_name.text = tr("MODE") + ": " + tr(str(vm[0]))
		stage_tip.text = tr(str(vm[2])) + "\n" + tr("Press to change the mode."))
	# quick rule sets (Versus): one press sets the row above
	if mode == "versus":
		var qrow := HBoxContainer.new()
		qrow.position = Vector2(100, 900)
		qrow.add_theme_constant_override("separation", 14)
		layer.add_child(qrow)
		var qp := _dark_strip()
		qp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		qrow.add_child(qp)
		var ql := UiTheme.title("QUICK RULES:", 24, UiTheme.GOLD_HI)
		qp.add_child(ql)
		for preset in QUICK_RULES:
			var qb := _small_button()
			qb.text = str(preset[0])
			qb.tooltip_text = str(preset[1])
			var pr: Array = preset
			qb.focus_entered.connect(func():   # (what it sets, in the info panel: not only a mouse tooltip)
				if stage_tip == null: return
				stage_name.text = tr("QUICK RULES: %s") % tr(str(pr[0]))
				stage_tip.text = tr(str(pr[1])) + "\n" + tr("Press to set the rules above."))
			qb.pressed.connect(func():
				_apply_quick_rules(pr)
				refresh.call())
			qrow.add_child(qb)
		# FIGHTERS: 2, 3 or 4 in the match (a duel, three friends with no CPU, or the full four)
		var fb := _small_button()
		var fb_text := func(): fb.text = tr("FIGHTERS: %d") % _versus_seats()
		fb_text.call()
		fb.focus_entered.connect(func():
			if stage_tip == null: return
			stage_name.text = tr("FIGHTERS: %d") % _versus_seats()
			stage_tip.text = tr("How many fighters are in the match. Seats nobody joined are CPUs up to this number; the rest stay empty.") + "\n" + tr("2 is a duel. Everyone who joined always plays."))
		fb.pressed.connect(func():
			var least := 2
			for q in range(1, 4):
				if joined[q]: least = q + 1
			GameConfig.rules_fighters = GameConfig.rules_fighters + 1 if GameConfig.rules_fighters < 4 else least
			if GameConfig.rules_fighters < least: GameConfig.rules_fighters = least
			GameConfig.save_settings()
			fb_text.call()
			stage_name.text = fb.text)
		qrow.add_child(fb)
	refresh.call()
	var hint := UiTheme.body("Pick a stage to start the fight.   Back: B / Esc", 20)
	hint.position = Vector2(110, 1000)
	layer.add_child(hint)
	_focus_stage(stage_pick)
	if focus_me != null: focus_me.grab_focus.call_deferred()

## How a Versus round is won (the MODE button; rows in GameConfig.VS_MODE_NAMES order, GameConfig.vs_mode()):
## [name, the line under the stage art, the info panel's tip].
const VS_MODES := [
	["LAST ONE STANDING", "LAST ONE STANDING WINS A ROUND", "No respawns: knock everyone else out to win the round."],
	["KO RACE", "KO RACE: RESPAWNS, MOST KOs WHEN TIME RUNS OUT WINS A ROUND", "Knocked out? You're back in 2 seconds. Most KOs when the time runs out wins."],
	["STONE KEEPER", "STONE KEEPER: A POINT A SECOND FOR EACH STONE YOU HOLD, MOST POINTS WINS", "Hold on to the stones: a point a second for each one, 5 a second in Clobber Mode. Respawns on."],
	["KING OF THE HILL", "KING OF THE HILL: HOLD THE RING ALONE FOR 2 POINTS A SECOND, MOST POINTS WINS", "Alone in the ring: 2 points a second. Sharing it: a point every 2 seconds. It moves every 20 seconds. Respawns on."],
	["BOMB TAG", "BOMB TAG: HIT SOMEONE TO PASS THE BOMB, SCORE WHILE YOU DON'T HAVE IT", "Everyone without the bomb scores a point a second. It blows every 20 seconds: the holder loses 10 points."],
]

## Versus quick rule sets: [label, tip, time, items, hazards, KO race, teams, mutators off, ghosts]. PARTY is the
## research's couch default (timed, respawns so nobody sits out, lots of items); TOURNAMENT is the competitive
## standard (no items, no hazards, no mutators, no ghosts).
const QUICK_RULES := [
	["PARTY", "3 minutes, KO race (respawns), lots of items, hazards on, ghosts on", 180, 3, 1, true, 0, true, true],
	["CLASSIC", "Last one standing, 3 minutes, normal items, hazards on", 180, 2, 1, false, 0, true, true],
	["TOURNAMENT", "Last one standing, no items, no hazards, no mutators, no ghosts", 180, 0, 0, false, 0, true, false],
]

func _apply_quick_rules(p: Array) -> void:
	GameConfig.rules_time = int(p[2])
	GameConfig.rules_items = int(p[3])
	GameConfig.rules_item_mask = Sim.ITEM_MASK_ALL
	GameConfig.rules_hazards = int(p[4])
	GameConfig.rules_respawn = bool(p[5])
	GameConfig.rules_party = 0
	GameConfig.rules_teams = int(p[6])
	if bool(p[7]): GameConfig.rules_mutators = 0
	GameConfig.rules_ghosts = bool(p[8])
	GameConfig.save_settings()

## A dark rounded strip behind a line of text that sits straight on the stage art.
func _dark_strip() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UiTheme.box(Color(0.04, 0.05, 0.14, 0.78), Color(0, 0, 0, 0), 0, 12, 0)
	sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 4; sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _small_button() -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 62)
	b.add_theme_font_size_override("font_size", UiTheme.fs(22, 0))   # (a row that only just fits: not enlarged)
	return b

func _focus_stage(idx: int) -> void:
	if stage_tip == null: return
	if idx >= 0:
		stage_name.text = Stage.STAGES[idx][0].to_upper()
		stage_tip.text = STAGE_TIPS[idx] if idx < STAGE_TIPS.size() else ""
		_set_bg(UiTheme.stage_card(idx), 0.55)
	else:
		stage_name.text = "RANDOM"
		stage_tip.text = "A different stage each fight."

## ONLINE: host or join, as the fighter just picked.
func _show_online() -> void:
	screen = SCR_ONLINE
	_clear()
	_set_bg("res://assets/ui/title_bg.jpg", 0.6)
	var title := UiTheme.title("ONLINE", 72)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 40)
	title.size = Vector2(1920, 100)
	layer.add_child(title)
	var panel := PanelContainer.new()
	panel.position = Vector2(360, 160)
	panel.size = Vector2(1200, 720)
	layer.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	panel.add_child(v)
	v.add_child(UiTheme.body(tr("Playing as %s (you can switch in the lobby). One player hosts, up to 3 friends join.") % FighterDB.defs[pick[0]]["name"], 24, true))
	v.add_child(_name_row())
	v.add_child(UiTheme.title("HOST A FIGHT", 34, UiTheme.ORANGE))
	players_opt = OptionButton.new()
	for n in [2, 3, 4]: players_opt.add_item(tr("%d PLAYERS") % n, n)
	players_opt.select(clampi(GameConfig.net_players - 2, 0, 2))
	players_opt.item_selected.connect(func(_i: int):
		GameConfig.net_players = players_opt.get_selected_id()
		GameConfig.save_settings())
	fill_check = CheckBox.new()
	fill_check.text = "Fill all 4 seats (CPUs where nobody joins)"
	fill_check.button_pressed = GameConfig.net_fill
	fill_check.add_theme_color_override("font_color", UiTheme.INK)
	fill_check.add_theme_constant_override("outline_size", 0)
	fill_check.toggled.connect(func(on: bool):
		GameConfig.net_fill = on
		GameConfig.save_settings())
	port_edit = LineEdit.new()
	port_edit.text = GameConfig.last_port
	port_edit.max_length = 5
	port_edit.set_meta("pad_kb", "digits")
	port_edit.set_meta("pad_kb_title", "PORT")
	port_edit.custom_minimum_size = Vector2(140, 0)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 14)
	hrow.add_child(players_opt)
	hrow.add_child(fill_check)
	var hb := Button.new()
	hb.text = "HOST"
	hb.custom_minimum_size = Vector2(180, 64)
	hb.pressed.connect(func():
		var a := ["--host", "--players=%d" % players_opt.get_selected_id(), "--port=%s" % port_edit.text, "--char=%d" % pick[0], "--stage=%d" % stage_pick]
		if fill_check.button_pressed: a.append("--fill-cpu")
		if GameConfig.net_delay > 0: a.append("--delay=%d" % GameConfig.net_delay)
		_go(a))
	hrow.add_child(hb)
	v.add_child(hrow)
	v.add_child(UiTheme.title("JOIN A FIGHT", 34, UiTheme.ORANGE))
	# the host's address or join code: typed, PASTEd, or on the on-screen keyboard (TYPE, or A on the box with a pad)
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 14)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "address or join code, e.g. K7PQ-3XZ9"
	ip_edit.set_meta("pad_kb", "address")
	ip_edit.set_meta("pad_kb_join", true)
	ip_edit.set_meta("pad_kb_title", "HOST'S ADDRESS OR JOIN CODE")
	ip_edit.text = GameConfig.last_ip
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_edit.text_changed.connect(func(_t: String): join_err.visible = false)
	ip_edit.text_submitted.connect(func(t: String): _try_join(t))
	jrow.add_child(ip_edit)
	var kb_btn := Button.new()
	kb_btn.text = "TYPE"
	kb_btn.custom_minimum_size = Vector2(130, 64)
	kb_btn.tooltip_text = "On-screen keyboard (or press A on the box)"
	kb_btn.pressed.connect(func(): PadKeyboard.open(ip_edit, LocalInput.last_menu_pad))
	jrow.add_child(kb_btn)
	var paste_btn := Button.new()
	paste_btn.text = "PASTE"
	paste_btn.custom_minimum_size = Vector2(150, 64)
	paste_btn.tooltip_text = "Paste the address or code a friend sent you"
	paste_btn.pressed.connect(func():
		ip_edit.text = JoinCode.from_paste(DisplayServer.clipboard_get())
		ip_edit.caret_column = ip_edit.text.length()
		var r := JoinCode.resolve(ip_edit.text, _port_now())
		_join_error("" if r["ok"] else str(r["why"]))
		if r["ok"]: join_btn.grab_focus())
	jrow.add_child(paste_btn)
	join_btn = Button.new()
	join_btn.text = "JOIN"
	join_btn.custom_minimum_size = Vector2(160, 64)
	join_btn.pressed.connect(func(): _try_join(ip_edit.text))
	jrow.add_child(join_btn)
	v.add_child(jrow)
	join_err = UiTheme.body("", 21, true)
	join_err.add_theme_color_override("font_color", Color(0.75, 0.12, 0.1))
	join_err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	join_err.visible = false
	v.add_child(join_err)
	# RECENT: hosts joined before, one press to join again
	if not GameConfig.recent_hosts.is_empty():
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 12)
		var rl := UiTheme.body("RECENT", 22, true)
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rrow.add_child(rl)
		for r in GameConfig.recent_hosts:
			var addr: String = str(r[0])
			var nm: String = str(r[1])
			var rb := Button.new()
			rb.text = (nm + "  ·  " + addr) if nm != "" else addr
			rb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			rb.tooltip_text = tr("Join %s again") % rb.text
			rb.custom_minimum_size = Vector2(0, 52)
			rb.add_theme_font_size_override("font_size", UiTheme.fs(20))
			rb.clip_text = true
			rb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rb.pressed.connect(func():
				ip_edit.text = addr
				_try_join(addr))
			rrow.add_child(rb)
		for i in range(GameConfig.recent_hosts.size(), 3):   # (keep a lone button from stretching across the panel)
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rrow.add_child(sp)
		v.add_child(rrow)
	var note := UiTheme.body("Host, and the lobby shows your address and a short join code to send your friends (each with a COPY button). Friends type either one here, PASTE it, or pick it from RECENT, then JOIN. Everyone presses READY to start.", 20, true)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate.a = 0.75
	v.add_child(note)
	# port and input delay: most players never need them, so they're folded away
	var adv := VBoxContainer.new()
	adv.add_theme_constant_override("separation", 10)
	adv.visible = false
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 14)
	prow.add_child(UiTheme.body("PORT", 22, true))
	prow.add_child(port_edit)
	var pt := UiTheme.body("Leave it at 7777 unless that port is busy, or you set up another one on your router.", 20, true)
	pt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pt.modulate.a = 0.75
	prow.add_child(pt)
	adv.add_child(prow)
	adv.add_child(_delay_row())
	var adv_btn := Button.new()
	adv_btn.text = "ADVANCED  +"
	adv_btn.custom_minimum_size = Vector2(260, 52)
	adv_btn.add_theme_font_size_override("font_size", UiTheme.fs(22))
	adv_btn.pressed.connect(func():
		adv.visible = not adv.visible
		adv_btn.text = "ADVANCED  -" if adv.visible else "ADVANCED  +")
	var arow := HBoxContainer.new()
	arow.add_child(adv_btn)
	v.add_child(arow)
	v.add_child(adv)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(220, 60)
	back.pressed.connect(func(): _show_select())
	v.add_child(back)
	hb.grab_focus.call_deferred()

func _port_now() -> int:
	var p := int(port_edit.text) if port_edit != null and port_edit.text.is_valid_int() else JoinCode.DEFAULT_PORT
	return p if p >= 1024 and p <= 65535 else JoinCode.DEFAULT_PORT

func _join_error(why: String) -> void:
	if join_err == null or not is_instance_valid(join_err): return
	join_err.text = tr(why)
	join_err.visible = why != ""

## JOIN (the button, Enter / DONE in the box, a RECENT host): an address or a join code; a friendly line under
## the box if it can't be either.
func _try_join(text: String) -> void:
	var r := JoinCode.resolve(text, _port_now())
	if not r["ok"]:
		_join_error(str(r["why"]))
		ip_edit.grab_focus.call_deferred()
		return
	_join_error("")
	_go(["--join=%s" % text.strip_edges(), "--port=%s" % port_edit.text, "--char=%d" % pick[0]])

## Host's INPUT DELAY choice (saved): AUTO picks it from the pings in the lobby; a fixed number for those who
## prefer a steady feel over fewer rollbacks.
func _delay_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	delay_opt = OptionButton.new()
	for d in GameConfig.NET_DELAYS:
		var dv: int = d
		delay_opt.add_item(tr("DELAY: AUTO") if dv == 0 else tr("DELAY: %d FRAMES") % dv, dv)
	delay_opt.select(maxi(GameConfig.NET_DELAYS.find(GameConfig.net_delay), 0))
	delay_opt.item_selected.connect(func(_i: int):
		GameConfig.net_delay = delay_opt.get_selected_id()
		GameConfig.save_settings())
	row.add_child(delay_opt)
	var t := UiTheme.body("Host only. A small delay on your button presses that hides lag. AUTO is best: it picks one from everyone's ping.", 20, true)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.modulate.a = 0.75
	row.add_child(t)
	return row

## An options line in the player's language: "GRAPHICS: FANCY" -> tr("GRAPHICS") + ": " + tr("FANCY").
func _opt_text(k: int) -> String:
	var t := _opt_label(k)
	if k == 10 or not t.contains(": "): return t
	var star := t.ends_with(" *")
	if star: t = t.trim_suffix(" *")
	var i := t.find(": ")
	return tr(t.substr(0, i)) + ": " + tr(t.substr(i + 2)) + (" *" if star else "")

func _opt_label(k: int) -> String:
	match k:
		0: return "GRAPHICS: " + Gfx.NAMES[Gfx.level()].to_upper() + (" *" if Gfx.aa_pending() else "")   # (*: its MSAA starts next launch, see the note and Gfx.aa_boot)
		17: return "SHADOWS: " + String(Gfx.SHADOW_NAMES[Gfx.shadows()])
		18: return "ANTI-ALIASING: " + String(Gfx.AA_NAMES[Gfx.aa()]) + (" *" if Gfx.aa_pending() else "")
		19: return "GLOW: " + ("ON" if Gfx.glow() else "OFF")
		20: return "EFFECTS DETAIL: " + String(Gfx.FX_NAMES[Gfx.fx()])
		21: return "RENDER SCALE: " + String(Gfx.SCALE_NAMES[Gfx.scale_i()]) + (" *" if Gfx.upscaler_pending() else "")
		24: return "RENDERER: " + String(GameConfig.RENDERER_NAMES[clampi(GameConfig.renderer, 0, GameConfig.renderer_count() - 1)]) + (" *" if Gfx.renderer_pending() else "")
		1: return "FULLSCREEN: " + ("ON" if GameConfig.fullscreen else "OFF")
		2: return "SCREEN SHAKE: " + String(GameConfig.SHAKE_NAMES[clampi(GameConfig.shake_amt, 0, 4)])
		3: return "MUSIC VOLUME: %d" % GameConfig.vol_music
		4: return "EFFECTS VOLUME: %d" % GameConfig.vol_sfx
		5: return "VOICE VOLUME: %d" % GameConfig.vol_voice
		6: return "FRAME RATE: " + String(GameConfig.FRAME_RATE_NAMES[clampi(GameConfig.frame_rate, 0, GameConfig.FRAME_RATES.size() - 1)])
		7: return "PLAYER COLOURS: " + ("COLOUR-BLIND" if GameConfig.cb_colours else "STANDARD")
		9: return "INSTANT REPLAY: " + String(GameConfig.KO_REPLAY_NAMES[clampi(GameConfig.ko_replay, 0, 2)])
		10: return "LANGUAGE / 语言 / 言語: " + tr(String(GameConfig.LANGUAGE_NAMES[maxi(GameConfig.LANGUAGES.find(GameConfig.language), 0)]))   # (AUTO translated; ENGLISH / 简体中文 / 日本語 stay as they are)
		11: return "AUTO RESOLUTION: " + ("ON" if GameConfig.auto_res else "OFF")
		12: return "REDUCE FLASHING: " + ("ON" if GameConfig.calm_flash else "OFF")
		13: return "COLOUR ASSIST: " + ("ON" if GameConfig.colour_assist else "OFF")
		14: return "HUD SIZE: " + String(GameConfig.HUD_SIZE_NAMES[clampi(GameConfig.hud_size, 0, GameConfig.HUD_SIZES.size() - 1)])
		15: return "HOLD TO GET UP: " + ("ON" if GameConfig.hold_getup else "OFF")
		23: return "TEXT SIZE: " + ("LARGE" if GameConfig.text_large else "NORMAL")
		22: return "CAPTIONS: " + String(GameConfig.CAPTION_NAMES[clampi(GameConfig.captions, 0, GameConfig.CAPTION_NAMES.size() - 1)])
		_: return "RUMBLE: " + ("ON" if GameConfig.rumble_on else "OFF")

func _opt_act(k: int, dir := 1) -> void:
	match k:
		0:
			# the presets Low, Medium, High, Ultra (CUSTOM, set on GRAPHICS SETTINGS, steps to Low / Ultra)
			var np := Gfx.ULTRA + 1
			GameConfig.gfx = (0 if dir > 0 else Gfx.ULTRA) if Gfx.level() == Gfx.CUSTOM else (Gfx.level() + dir + np) % np
			_gfx_changed()
		17, 18, 19, 20, 21:
			Gfx.to_custom()
			match k:
				17: GameConfig.gfx_shadows = (GameConfig.gfx_shadows + dir + 3) % 3
				18: GameConfig.gfx_aa = (GameConfig.gfx_aa + dir + 4) % 4
				19: GameConfig.gfx_glow = not GameConfig.gfx_glow
				20: GameConfig.gfx_fx = (GameConfig.gfx_fx + dir + 3) % 3
				_:
					var ns: int = Gfx.SCALES.size()
					GameConfig.gfx_scale = (GameConfig.gfx_scale + dir + ns) % ns
			_gfx_changed()
		1:
			GameConfig.fullscreen = not GameConfig.fullscreen
			GameConfig.apply_window()
		2: GameConfig.shake_amt = (clampi(GameConfig.shake_amt, 0, 4) + dir + 5) % 5   # off, 25%, 50%, 75%, 100%
		3: GameConfig.vol_music = clampi(GameConfig.vol_music + dir, 0, 10)
		4: GameConfig.vol_sfx = clampi(GameConfig.vol_sfx + dir, 0, 10)
		5: GameConfig.vol_voice = clampi(GameConfig.vol_voice + dir, 0, 10)
		6:
			var n: int = GameConfig.FRAME_RATES.size()
			GameConfig.frame_rate = (clampi(GameConfig.frame_rate, 0, n - 1) + dir + n) % n
			GameConfig.apply_frame_rate()
		7: GameConfig.cb_colours = not GameConfig.cb_colours
		12: GameConfig.calm_flash = not GameConfig.calm_flash
		13: GameConfig.colour_assist = not GameConfig.colour_assist
		14:
			var nh: int = GameConfig.HUD_SIZES.size()
			GameConfig.hud_size = (clampi(GameConfig.hud_size, 0, nh - 1) + dir + nh) % nh
		15: GameConfig.hold_getup = not GameConfig.hold_getup
		23:
			GameConfig.text_large = not GameConfig.text_large
			GameConfig.save_settings()
			_refocus_k = k
			call_deferred("_show_access")   # (the page again, in the new size)
		22:
			var nc: int = GameConfig.CAPTION_NAMES.size()
			GameConfig.captions = (clampi(GameConfig.captions, 0, nc - 1) + dir + nc) % nc   # off / the announcer / everyone
		9: GameConfig.ko_replay = (clampi(GameConfig.ko_replay, 0, 2) + dir + 3) % 3   # off / the deciding KO / every round (view/replay_director.gd)
		10:
			var nl: int = GameConfig.LANGUAGES.size()
			GameConfig.language = GameConfig.LANGUAGES[(maxi(GameConfig.LANGUAGES.find(GameConfig.language), 0) + dir + nl) % nl]
			GameConfig.apply_language()
			GameConfig.save_settings()
			_refocus_k = k
			call_deferred("_show_options")   # (every label on the screen in the new language)
		24:
			var nr := GameConfig.renderer_count()
			GameConfig.renderer = (clampi(GameConfig.renderer, 0, nr - 1) + dir + nr) % nr   # (boot.gd starts on it next time)
		11:
			GameConfig.auto_res = not GameConfig.auto_res
			Gfx.apply_viewport(get_viewport())
		_:
			GameConfig.rumble_on = not GameConfig.rumble_on
			if GameConfig.rumble_on:   # (feel it: a short buzz on the pad that changed it)
				var dev := LocalInput.last_menu_pad
				if dev < 0 and not LocalInput.connected().is_empty(): dev = LocalInput.connected()[0]
				if dev >= 0: Input.start_joy_vibration(dev, 0.5, 0.3, 0.25)
	GameConfig.apply_volumes()

func _opt_extra(what: String, b: Button) -> void:
	match what:
		"controls": _open_controls(b)
		"items": _open_item_switch(b)
		"records": _open_records(b)
		"access": _show_access()
		"graphics": _show_gfx()
		"tips":   # the first-time cards (party modes, Adventure, Training, photo mode) show again (view/intro_cards.gd)
			IntroCards.reset()
			b.text = tr("TIPS WILL SHOW AGAIN")
		_: _show_main()

## OPTIONS: two columns. Left, VIDEO & ACCESSIBILITY: graphics, fullscreen, frame rate, rumble, instant replay, language
## (left / right changes them) and the ACCESSIBILITY page (screen shake, flashing, player colours, colour assist, HUD
## size, hold to get up). Right, PLAYER & SOUND: your name, the three volume bars and the panels (controls, item switch,
## records). BACK under both. Up / down runs down the left column, on into the right one, then BACK (and wraps round);
## right from a panel button crosses to the setting beside it.
const OPT_VIDEO := [0, 1, 6, 8, 9, 10]   # _opt_label / _opt_act keys, in screen order (9: INSTANT REPLAY, 10: LANGUAGE)
## A settings button: press / left / right change it (k: _opt_label / _opt_act key).
func _opt_button(k: int, w: float, h := 60.0) -> Button:
	var b := Button.new()
	b.set_meta("opt_k", k)
	b.custom_minimum_size = Vector2(w, h)
	b.text = _opt_text(k)
	b.pressed.connect(func():
		_opt_act(k)
		GameConfig.save_settings()
		b.text = _opt_text(k))
	# left / right (arrows, A / D, D-pad, stick) change it too, without having to click through
	b.gui_input.connect(func(e: InputEvent):
		var d := -1 if e.is_action_pressed("ui_left") else (1 if e.is_action_pressed("ui_right") else 0)
		if d == 0: return
		_opt_act(k, d)
		GameConfig.save_settings()
		b.text = _opt_text(k)
		b.accept_event())
	b.mouse_entered.connect(func(): b.grab_focus())
	return b

func _show_options(from_access := false, from_gfx := false) -> void:
	screen = SCR_OPTIONS
	_clear()
	_set_bg("res://assets/ui/title_bg.jpg", 0.6)
	var title := UiTheme.title("OPTIONS", 72)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 40)
	title.size = Vector2(1920, 100)
	layer.add_child(title)
	const W := 700.0
	const X0 := 200.0
	const X1 := 1020.0
	const Y := 236.0
	for hdr in [["VIDEO & ACCESSIBILITY", X0], ["PLAYER & SOUND", X1]]:
		var h := UiTheme.title(String(hdr[0]), 34, UiTheme.GOLD)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.position = Vector2(float(hdr[1]), 168)
		h.size = Vector2(W, 50)
		layer.add_child(h)
	var left := VBoxContainer.new()
	left.position = Vector2(X0, Y)
	left.size = Vector2(W, 500)
	left.add_theme_constant_override("separation", 10)
	layer.add_child(left)
	var right := VBoxContainer.new()
	right.position = Vector2(X1, Y)
	right.size = Vector2(W, 560)
	right.add_theme_constant_override("separation", 10)
	layer.add_child(right)
	var chain: Array[Control] = []   # every focusable control in up / down order
	var lefts: Array[Control] = []
	left.add_theme_constant_override("separation", 8)
	var gfx_btn: Button = null   # GRAPHICS SETTINGS (shadows, edges, effects, render scale), under GRAPHICS
	for k in OPT_VIDEO:
		var b := _opt_button(k, W)
		left.add_child(b)
		chain.append(b)
		lefts.append(b)
		if k == 0:
			gfx_btn = Button.new()
			gfx_btn.text = "GRAPHICS SETTINGS"
			gfx_btn.custom_minimum_size = Vector2(W, 60)
			gfx_btn.pressed.connect(_opt_extra.bind("graphics", gfx_btn))
			gfx_btn.mouse_entered.connect(func(): gfx_btn.grab_focus())
			left.add_child(gfx_btn)
			chain.append(gfx_btn)
			lefts.append(gfx_btn)
	var acc := Button.new()   # the ACCESSIBILITY page
	acc.text = "ACCESSIBILITY"
	acc.custom_minimum_size = Vector2(W, 60)
	acc.pressed.connect(_opt_extra.bind("access", acc))
	acc.mouse_entered.connect(func(): acc.grab_focus())
	left.add_child(acc)
	chain.append(acc)
	lefts.append(acc)
	var name_row := _name_row()
	right.add_child(name_row)
	chain.append(name_row.find_children("*", "LineEdit", true, false)[0] as Control)
	for k in [3, 4, 5]:
		var vr := _vol_row(k)   # the volumes are sliders: drag, or left / right
		right.add_child(vr)
		chain.append(vr.find_children("*", "HSlider", true, false)[0] as Control)
	var panel_buttons: Array[Button] = []
	for extra in [["CONTROLS", "controls"], ["ITEM SWITCH", "items"], ["RECORDS", "records"]]:
		var b := Button.new()
		b.text = extra[0]
		b.custom_minimum_size = Vector2(W, 64)
		b.pressed.connect(_opt_extra.bind(String(extra[1]), b))
		b.mouse_entered.connect(func(): b.grab_focus())
		right.add_child(b)
		chain.append(b)
		panel_buttons.append(b)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(460, 64)
	back.position = Vector2(730, 800)
	back.size = Vector2(460, 64)
	back.pressed.connect(_opt_extra.bind("back", back))
	back.mouse_entered.connect(func(): back.grab_focus())
	layer.add_child(back)
	chain.append(back)
	var tips := Button.new()   # RESET TIPS (beside BACK): the first-time cards show again (view/intro_cards.gd)
	tips.text = "RESET TIPS"
	tips.position = Vector2(1260, 800)
	tips.size = Vector2(460, 64)
	tips.pressed.connect(_opt_extra.bind("tips", tips))
	tips.mouse_entered.connect(func(): tips.grab_focus())
	layer.add_child(tips)
	chain.append(tips)
	for i in chain.size():
		var c: Control = chain[i]
		c.focus_neighbor_bottom = c.get_path_to(chain[(i + 1) % chain.size()])
		c.focus_neighbor_top = c.get_path_to(chain[(i - 1 + chain.size()) % chain.size()])
	# a panel button: right / left crosses to the setting in the same row of the left column
	for j in panel_buttons.size():
		var b: Button = panel_buttons[j]
		var across: Control = lefts[mini(j + 5, lefts.size() - 1)]
		b.focus_neighbor_left = b.get_path_to(across)
		b.focus_neighbor_right = b.get_path_to(across)
	back.focus_neighbor_left = back.get_path_to(lefts[lefts.size() - 1])
	back.focus_neighbor_right = back.get_path_to(tips)
	tips.focus_neighbor_left = tips.get_path_to(back)
	tips.focus_neighbor_right = tips.get_path_to(panel_buttons[panel_buttons.size() - 1])
	var note := UiTheme.body("Left / right changes a setting; drag the volume bars. Graphics: LOW for laptops and built-in graphics, MEDIUM for most PCs, HIGH for gaming graphics cards, ULTRA adds real-time lighting (needs a strong card). Screen shake, flashing, colour-blind help, HUD size and more are under ACCESSIBILITY.", 20)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.position = Vector2(360, 900)
	note.size = Vector2(1200, 100)
	layer.add_child(note)
	(acc if from_access else (gfx_btn if from_gfx else lefts[0]) as Button).grab_focus.call_deferred()
	_refocus()

## Options > GRAPHICS SETTINGS: the preset and each thing it sets (changing one makes it CUSTOM), a line under them
## saying what the one in focus does, the graphics adapter and renderer, and BACK (to OPTIONS). See Gfx.
const OPT_GFX := [0, 21, 11, 17, 18, 19, 20, 24]
const GFX_TIPS := {
	0: "LOW for laptops and built-in graphics (Intel UHD / Iris, AMD Radeon Graphics), MEDIUM for most PCs, HIGH for gaming graphics cards. ULTRA adds real-time lighting and reflections (needs a strong graphics card).",
	21: "Draws the 3D world at a lower resolution and sharpens it back up (FSR 1). Menus and the HUD stay sharp. The biggest speed-up on weak graphics. A * means the sharpening starts (or stops) the next time the game is opened.",
	11: "Lowers the render scale by itself while a fight can't hold 60 frames a second, and brings it back when there is room.",
	17: "Shadows from the sun. OFF saves the most on built-in graphics; HIGH stays sharp further away.",
	18: "Smooths jagged edges. FXAA costs almost nothing; MSAA is sharper but costs more on weak graphics. A * means MSAA starts (or stops) the next time the game is opened; FXAA fills in until then.",
	19: "The soft bloom round bright lights, fire and Clobber Mode.",
	24: "LIGHT is a simpler renderer for handhelds and built-in graphics: about a quarter less work for the graphics card, for a slightly plainer picture. DX12 draws with DirectX 12 instead of Vulkan, for a machine where Vulkan draws wrongly; it can be faster or much slower. A * means it starts the next time the game is opened.",
	20: "Sparks, dust, rain, snow and Clobber Mode auras. LOW also drops the fighters' ink outlines and the live HUD portraits.",
}
var gfx_buttons := {}   # GRAPHICS SETTINGS: _opt_label key -> its button (all relabelled when one changes)

## After a graphics setting changed: apply it, relabel the GRAPHICS SETTINGS page.
func _gfx_changed() -> void:
	Gfx._arg_level = -1   # (a --gfx= preset from the command line gives way once the player picks one)
	Gfx.apply_viewport(get_viewport())
	if screen != SCR_GFX: return
	for k in gfx_buttons:
		var b: Button = gfx_buttons[k]
		if is_instance_valid(b): b.text = _opt_text(k)

func _show_gfx() -> void:
	screen = SCR_GFX
	_clear()
	_set_bg("res://assets/ui/title_bg.jpg", 0.6)
	var title := UiTheme.title("GRAPHICS SETTINGS", 72)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 40)
	title.size = Vector2(1920, 100)
	layer.add_child(title)
	const W := 900.0
	var col := VBoxContainer.new()
	col.position = Vector2((1920.0 - W) / 2.0, 150)   # (eight rows: they end at about 690)
	col.size = Vector2(W, 500)
	col.add_theme_constant_override("separation", 6)   # (seven rows end above the tip line)
	layer.add_child(col)
	var tip := UiTheme.body("", 24)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.position = Vector2(210, 698)
	tip.size = Vector2(1500, 120)   # (three lines of LARGE text; the lines below start at 824)
	var chain: Array[Control] = []
	gfx_buttons.clear()
	for k in OPT_GFX:
		var b := _opt_button(k, W)
		var tip_text: String = GFX_TIPS[k]
		b.focus_entered.connect(func(): tip.text = tip_text)
		col.add_child(b)
		chain.append(b)
		gfx_buttons[k] = b
	layer.add_child(tip)
	var gpu := UiTheme.body(tr("GRAPHICS CARD: %s") % (RenderingServer.get_video_adapter_name() if RenderingServer.get_video_adapter_name() != "" else "?")
		+ "   " + tr("RENDERER: %s") % (tr("COMPATIBILITY") if Gfx.compat() else (("MOBILE" if RenderingServer.get_current_rendering_method() == "mobile" else "FORWARD+") + (" DX12" if RenderingServer.get_current_rendering_driver_name() == "d3d12" else "")))
		+ "   " + tr("HANDHELD: %s") % (tr("YES") + " (" + Handheld.why + ")" if Handheld.is_handheld() else tr("NO")), 20)
	gpu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gpu.position = Vector2(260, 824)
	gpu.size = Vector2(1400, 40)
	gpu.modulate.a = 0.75
	layer.add_child(gpu)
	# BENCHMARK: a short four-CPU fight with the frame rate uncapped, then what this machine made of it (view/bench.gd)
	var bench := Button.new()
	bench.text = "BENCHMARK"
	bench.custom_minimum_size = Vector2(460, 64)
	bench.position = Vector2(490, 862)
	bench.size = Vector2(460, 64)
	bench.pressed.connect(_go_bench)
	bench.mouse_entered.connect(func(): bench.grab_focus())
	bench.focus_entered.connect(func(): tip.text = tr("Plays half a minute of a four-fighter match with the frame rate uncapped, then shows what this machine makes of the settings above: frames a second, and whether there is room to spare."))
	layer.add_child(bench)
	chain.append(bench)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(460, 64)
	back.position = Vector2(970, 862)
	back.size = Vector2(460, 64)
	back.pressed.connect(func(): _show_options(false, true))
	back.mouse_entered.connect(func(): back.grab_focus())
	back.focus_entered.connect(func(): tip.text = "")
	layer.add_child(back)
	chain.append(back)
	for i in chain.size():
		var c: Control = chain[i]
		c.focus_neighbor_bottom = c.get_path_to(chain[(i + 1) % chain.size()])
		c.focus_neighbor_top = c.get_path_to(chain[(i - 1 + chain.size()) % chain.size()])
	# the two buttons sit side by side: left / right steps between them, up from either goes to the last setting,
	# down from either back to the first
	bench.focus_neighbor_right = bench.get_path_to(back)
	back.focus_neighbor_left = back.get_path_to(bench)
	bench.focus_neighbor_left = bench.get_path_to(back)
	back.focus_neighbor_right = back.get_path_to(bench)
	back.focus_neighbor_top = back.get_path_to(chain[chain.size() - 3])
	bench.focus_neighbor_bottom = bench.get_path_to(chain[0])
	(chain[chain.size() - 3] as Control).focus_neighbor_bottom = (chain[chain.size() - 3] as Control).get_path_to(back)
	(chain[0] as Control).focus_neighbor_top = (chain[0] as Control).get_path_to(back)
	var note := UiTheme.body("Left / right changes a setting. Saved for next time. Changing one setting makes the preset CUSTOM.", 20)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.position = Vector2(360, 938)
	note.size = Vector2(1200, 60)
	note.modulate.a = 0.75
	layer.add_child(note)
	var first := clampi(int(OS.get_environment("MENU_FOCUS")), 0, chain.size() - 1)   # (MENU_FOCUS=n: pictures of the n-th row's tip)
	(chain[first] as Button).grab_focus.call_deferred()

## Options > ACCESSIBILITY: one column of settings (left / right changes them), a line under them saying what the one
## in focus does, and BACK (to OPTIONS).
const OPT_ACCESS := [2, 12, 7, 13, 14, 23, 15, 22]
const ACCESS_TIPS := {
	2: "How hard the camera shakes on big hits, explosions and stage events. OFF keeps it perfectly still.",
	12: "Softer, slower flashes: hit flashes, Clobber Mode bursts, explosions, lightning and blinking text.",
	7: "Player colours that stay apart for red-green and blue-yellow colour blindness.",
	13: "Shapes as well as colours: each Clobberstone has its own symbol (in the arena, on your card and on the off-screen arrows) and each player a shape (P1 circle, P2 square, P3 triangle, P4 diamond). The stones also take colours that every kind of colour blindness can tell apart.",
	14: "Bigger player cards and fight text, for playing on a TV from the sofa.",
	23: "Small print drawn bigger in the menus and the fight, for a handheld's screen or a TV across the room. On by default on a handheld.",
	15: "Knocked down? Hold any button instead of mashing to get up sooner (as fast as steady mashing, never faster).",
	22: "Subtitles for the voices, above the player cards: the announcer's calls (ANNOUNCER), or the fighters' lines too (ALL).",
}
## A page rebuilt because a setting on it changed (LANGUAGE, TEXT SIZE): the focus goes back to that setting, not the
## first row (the next press then changed the GRAPHICS preset or SCREEN SHAKE instead; 2026-11-27).
var _refocus_k := -1
func _refocus() -> void:
	if _refocus_k < 0: return
	var k := _refocus_k
	_refocus_k = -1
	for b in layer.find_children("*", "Button", true, false):
		if b.has_meta("opt_k") and int(b.get_meta("opt_k")) == k:
			(b as Button).grab_focus.call_deferred()
			return

func _show_access() -> void:
	screen = SCR_ACCESS
	_clear()
	_set_bg("res://assets/ui/title_bg.jpg", 0.6)
	var title := UiTheme.title("ACCESSIBILITY", 72)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 40)
	title.size = Vector2(1920, 100)
	layer.add_child(title)
	const W := 900.0
	var col := VBoxContainer.new()
	col.position = Vector2((1920.0 - W) / 2.0, 176)
	col.size = Vector2(W, 500)
	col.add_theme_constant_override("separation", 6)   # (eight rows end above the tip line)
	layer.add_child(col)
	var tip := UiTheme.body("", 24)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.position = Vector2(310, 708)
	tip.size = Vector2(1300, 90)
	var chain: Array[Control] = []
	for k in OPT_ACCESS:
		var b := _opt_button(k, W)
		var tip_text: String = ACCESS_TIPS[k]
		b.focus_entered.connect(func(): tip.text = tip_text)
		col.add_child(b)
		chain.append(b)
	layer.add_child(tip)
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(460, 64)
	back.position = Vector2(730, 800)
	back.size = Vector2(460, 64)
	back.pressed.connect(func(): _show_options(true))
	back.mouse_entered.connect(func(): back.grab_focus())
	back.focus_entered.connect(func(): tip.text = "")
	layer.add_child(back)
	chain.append(back)
	for i in chain.size():
		var c: Control = chain[i]
		c.focus_neighbor_bottom = c.get_path_to(chain[(i + 1) % chain.size()])
		c.focus_neighbor_top = c.get_path_to(chain[(i - 1 + chain.size()) % chain.size()])
	var note := UiTheme.body("Left / right changes a setting. Saved for next time.", 20)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.position = Vector2(360, 900)
	note.size = Vector2(1200, 60)
	note.modulate.a = 0.75
	layer.add_child(note)
	(chain[0] as Button).grab_focus.call_deferred()
	_refocus()

## "YOUR NAME" row (options and online screens): the name shown over your fighter and to everyone online.
## Saved as you type.
func _name_row() -> Control:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(700, 64)
	var rs := UiTheme.slab(Color(0.09, 0.12, 0.31, 0.92), UiTheme.GOLD, 6, 18, 4)
	rs.content_margin_left = 22; rs.content_margin_right = 22; rs.content_margin_top = 6; rs.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", rs)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	row.add_child(h)
	var lbl := UiTheme.title("YOUR NAME", 26, UiTheme.GOLD)
	lbl.custom_minimum_size = Vector2(190, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(lbl)
	var ed := LineEdit.new()
	ed.text = GameConfig.player_name
	ed.max_length = GameConfig.NAME_MAX
	ed.placeholder_text = "shown over your fighter"
	ed.set_meta("pad_kb_title", "YOUR NAME")
	ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ed.add_theme_font_size_override("font_size", 26)
	ed.text_changed.connect(func(t: String):
		GameConfig.player_name = GameConfig.clean_name(t)
		GameConfig.save_settings())
	h.add_child(ed)
	return row

## A volume row for the options screen: name, a chunky slider 0-10 and the number. The slider takes the focus like a
## button; left / right (or dragging, or clicking along it) sets the volume at once and saves it.
func _vol_row(k: int) -> Control:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(700, 64)
	var rs := UiTheme.slab(Color(0.09, 0.12, 0.31, 0.92), UiTheme.GOLD, 6, 18, 4)
	rs.content_margin_left = 22; rs.content_margin_right = 22; rs.content_margin_top = 6; rs.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", rs)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	row.add_child(h)
	var name := UiTheme.title(["MUSIC", "EFFECTS", "VOICES"][k - 3], 26, UiTheme.GOLD)
	name.custom_minimum_size = Vector2(150, 0)
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(name)
	var sl := HSlider.new()
	sl.min_value = 0; sl.max_value = 10; sl.step = 1
	sl.value = [GameConfig.vol_music, GameConfig.vol_sfx, GameConfig.vol_voice][k - 3]
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.custom_minimum_size = Vector2(0, 40)
	var track := UiTheme.box(Color(0.05, 0.06, 0.16), UiTheme.INK, 3, 10, 0)
	track.content_margin_top = 8; track.content_margin_bottom = 8
	sl.add_theme_stylebox_override("slider", track)
	var fill := UiTheme.box(UiTheme.GOLD, UiTheme.INK, 3, 10, 0)
	fill.content_margin_top = 8; fill.content_margin_bottom = 8
	sl.add_theme_stylebox_override("grabber_area", fill)
	var fill_hi := UiTheme.box(UiTheme.GOLD_HI, UiTheme.INK, 3, 10, 0)
	fill_hi.content_margin_top = 8; fill_hi.content_margin_bottom = 8
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	var knob := _knob(UiTheme.CREAM)
	sl.add_theme_icon_override("grabber", knob)
	sl.add_theme_icon_override("grabber_highlight", _knob(Color.WHITE))
	sl.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	h.add_child(sl)
	var val := UiTheme.title(str(int(sl.value)), 28, Color.WHITE)
	val.custom_minimum_size = Vector2(44, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(val)
	sl.value_changed.connect(func(x: float):
		match k:
			3: GameConfig.vol_music = int(x)
			4: GameConfig.vol_sfx = int(x)
			_: GameConfig.vol_voice = int(x)
		GameConfig.apply_volumes()
		GameConfig.save_settings()
		val.text = str(int(x))
		if k == 4 and menu_sfx != null: menu_sfx.play("hit_light"))   # (hear the new effects level)
	# the row lights up while its slider has the focus, like a focused button
	sl.focus_entered.connect(func(): rs.border_color = Color.WHITE)
	sl.focus_exited.connect(func(): rs.border_color = UiTheme.GOLD)
	sl.mouse_entered.connect(func(): sl.grab_focus())
	return row

## A round slider knob: a filled circle with a navy rim.
func _knob(c: Color) -> Texture2D:
	var n := 36
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var r := n * 0.5 - 1.0
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n * 0.5, y + 0.5 - n * 0.5).length()
			if d > r: img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif d > r - 4.0: img.set_pixel(x, y, Color(UiTheme.INK, clampf(r - d + 0.5, 0.0, 1.0)))
			else: img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------ launching

func _launch() -> void:
	var p1 := "--p1=%d" % pick[0]
	match mode:
		"arcade":   # (+ the Remix, and P2 for co-op: main.gd arcade_coop)
			var aa := ["--local", "--arcade", p1]
			if arcade_remix: aa.append("--remix")
			if joined[1]: aa.append_array(["--coop", "--p2=%d" % pick[1]])
			_go(aa)
		"adventure":   # (view/adventure.gd: the map opens first; P2 joined: the whole journey co-op, main.gd adv_coop)
			var ad := ["--local", "--adventure", p1]
			if joined[1]: ad.append_array(["--coop", "--p2=%d" % pick[1]])
			_go(ad)
		"bossrush": _go(["--local", "--arcade", "--boss-rush", p1])
		"survival": _go(["--local", "--survival", p1])
		"quick": _go(["--local", "--quick", p1, "--solo", "--stage=-1"])   # (QUICK FIGHT with a fighter of your choosing)
		"training":
			var dummy: int = pick[1] if joined[1] else (pick[0] + 1) % FighterDB.defs.size()
			_go(["--local", "--training", p1, "--p2=%d" % dummy, "--stage=%d" % stage_pick])
		_:
			var a := ["--local", p1, "--stage=%d" % stage_pick]
			a.append("--p2=%d" % pick[1] if joined[1] else "--solo")
			for q in [2, 3]:   # players 3 and 4 (their pads); seats nobody joined stay CPUs
				if joined[q]: a.append("--p%d=%d" % [q + 1, pick[q]])
			# FIGHTERS (2, 3 or 4): the seats past that number stay empty, so two or three people can fight with no CPU
			var seats := _versus_seats() if mode == "versus" else 4
			if seats < 4: a.append("--seats=%d" % seats)
			var cpus_n := 0
			for q in range(1, seats):
				if not joined[q]: cpus_n += 1
			if not cpu_picks.is_empty() and cpus_n > 0: a.append("--cpus=" + ",".join(cpu_picks.slice(0, cpus_n).map(func(x): return str(x))))
			_go(a)

## Versus: how many fighters the match will have: the FIGHTERS rule, or more if more people joined (a joined seat is
## never left out, and neither is a seat below one).
func _versus_seats() -> int:
	var top := 1
	for q in range(1, 4):
		if joined[q]: top = q
	return clampi(maxi(GameConfig.rules_fighters, top + 1), 2, 4)

var _leaving := false   # _go is on its way to the fight (the music fades first): ignore a second press

func _go(a: Array) -> void:
	if _leaving: return
	_leaving = true
	var online := false
	for x in a:
		if String(x) == "--host" or String(x).begins_with("--join="): online = true
	if not online and (int(costume[0]) + int(costume[1]) + int(costume[2]) + int(costume[3])) > 0:   # (costumes aren't sent online)
		a.append("--costumes=%d,%d,%d,%d" % [costume[0], costume[1], costume[2], costume[3]])
	GameConfig.last_p1 = pick[0]
	GameConfig.last_p2 = pick[1]
	GameConfig.picked_before = true
	GameConfig.last_stage = stage_pick
	if port_edit != null and is_instance_valid(port_edit): GameConfig.last_port = port_edit.text
	if ip_edit != null and is_instance_valid(ip_edit) and ip_edit.text.strip_edges() != "": GameConfig.last_ip = ip_edit.text.strip_edges()
	GameConfig.save_settings()
	GameConfig.args = PackedStringArray(a)
	_loading_card(a)
	# a quick fade of the menu music, so the fight's track doesn't cut in on top of it
	var t: float = menu_sfx.fade_out_music() if menu_sfx != null else 0.0
	await get_tree().create_timer(maxf(t, 0.3)).timeout   # (at least long enough for the card to be on screen)
	get_tree().change_scene_to_file("res://view/main.tscn")

## What the loading card says when it has no stage to talk about.
const LOAD_TIPS := [
	"Grab all three stones for Clobber Mode.",
	"Getting hit knocks a stone loose. Grab it before they do!",
	"Thrown things hit hard.",
	"You can catch crates, barrels, chests and bombs.",
	"Chests drop from the sky and pop out of hatches. Something good is inside!",
	"Hop up onto crates and ledges to get around.",
]

## The card over the menu while the fight loads (the game freezes on its last picture for that second or two):
## the stage's painting with its name and what to watch out for there, or the key art and a tip.
## GRAPHICS SETTINGS > BENCHMARK: the settings as they stand are saved, then the benchmark's fight (view/bench.gd).
func _go_bench() -> void:
	if _leaving: return
	_leaving = true
	GameConfig.save_settings()
	var a := Bench.args()
	GameConfig.args = a
	_loading_card(Array(a))
	var t: float = menu_sfx.fade_out_music() if menu_sfx != null else 0.0
	await get_tree().create_timer(maxf(t, 0.3)).timeout
	get_tree().change_scene_to_file("res://view/main.tscn")

func _loading_card(a: Array) -> void:
	var st := -1
	for x in a:
		if String(x).begins_with("--stage="): st = int(String(x).substr(8))
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(root)
	var back := ColorRect.new()
	back.color = UiTheme.INK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)
	var path := UiTheme.stage_card(st) if st >= 0 and st < Stage.STAGES.size() else ""
	if path == "": path = "res://assets/ui/title_keyart.jpg"
	if ResourceLoader.exists(path):
		var pic := TextureRect.new()
		pic.texture = load(path)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(pic)
	# a navy fade up from the bottom, so the words read on any painting
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(UiTheme.INK, 0.0))
	g.set_color(1, Color(UiTheme.INK, 0.92))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.45); gt.fill_to = Vector2(0, 1.0)
	gt.width = 8; gt.height = 256
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var head := ""
	var tip := ""
	if st >= 0 and st < Stage.STAGES.size():
		head = str(Stage.STAGES[st][0]).to_upper()
		tip = tr(STAGE_TIPS[st]) if st < STAGE_TIPS.size() else ""
	else:
		for m in MODES:
			if m[0] == mode: head = tr(m[1])
		tip = tr(LOAD_TIPS[randi() % LOAD_TIPS.size()])
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	v.offset_left = 110; v.offset_right = -110; v.offset_top = -330; v.offset_bottom = -90
	v.alignment = BoxContainer.ALIGNMENT_END
	v.add_theme_constant_override("separation", 10)
	root.add_child(v)
	var small := UiTheme.title(tr("GET READY"), 36, UiTheme.SKY)
	v.add_child(small)
	if head != "": v.add_child(UiTheme.title(head, 96))
	if tip != "":
		var tl := UiTheme.body(tip, 34)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(tl)
	root.modulate.a = 0.0
	create_tween().tween_property(root, "modulate:a", 1.0, 0.22)

# ------------------------------------------------------------------ input

## Which player a key belongs to on the select screen, and what it does: [player, "up"/"down"/"left"/
## "right"/"ok"/"back"/"start"] or [] for other keys.
func _key_action(k: int) -> Array:
	for p in 2:
		var kb: Array = LocalInput.kb[p]
		if k == kb[0]: return [p, "up"]
		if k == kb[1]: return [p, "down"]
		if k == kb[2]: return [p, "left"]
		if k == kb[3]: return [p, "right"]
		if k == kb[4] or k == kb[6]: return [p, "ok"]
		if k == kb[5]: return [p, "back"]
		if k == kb[7]: return [p, "costume"]
	match k:
		KEY_ENTER: return [0, "ok"]
		KEY_ESCAPE, KEY_BACKSPACE: return [0, "back"]
		KEY_KP_ENTER: return [1, "start"]
	return []

func _input(e: InputEvent) -> void:
	if LocalInput.filter_press(e):   # the same press seen again on a twin (virtual) pad
		get_viewport().set_input_as_handled()
		return
	LocalInput.note_menu_event(e)
	if attract != null:
		var go: bool = (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode != KEY_F11 and not e.alt_pressed) or (e is InputEventJoypadButton and e.pressed) or (e is InputEventMouseButton and e.pressed)
		if go:
			_close_attract()
			get_viewport().set_input_as_handled()
		return
	if PadKeyboard.is_open(get_tree()): return   # (the on-screen keyboard takes every press while it's open)
	if PadKeyboard.open_for_event(e, get_viewport()): return   # (a pad's A on a text box: the on-screen keyboard)
	if e is InputEventKey and get_viewport().gui_get_focus_owner() is LineEdit:
		# typing a name / address: letters, Space and Backspace belong to the box, not the menu;
		# Esc leaves the box (back out of the screen) as it does everywhere else
		if (e as InputEventKey).physical_keycode == KEY_ESCAPE and e.pressed and not e.echo and controls_layer == null:
			get_viewport().gui_get_focus_owner().release_focus()
			_back(0)
			get_viewport().set_input_as_handled()
		return
	if diff_open and controls_layer != null:
		_diff_input(e)
		return
	if controls_layer != null: return
	if GameConfig.fullscreen_key(e):
		get_viewport().set_input_as_handled()
		return
	if screen == SCR_SELECT:
		_select_input(e)
		return
	# other screens: Godot's focus navigation (arrows / D-pad / Enter / A); add WASD + J and Back
	if e is InputEventKey and e.pressed and not e.echo:
		var a := _key_action(e.physical_keycode)
		if a.is_empty(): return
		if a[1] == "back":
			_back(0)
			get_viewport().set_input_as_handled()
		elif a[0] == 0 and e.physical_keycode in [LocalInput.kb[0][0], LocalInput.kb[0][1], LocalInput.kb[0][2], LocalInput.kb[0][3]]:
			_focus_step("ui_" + String(a[1]))
			get_viewport().set_input_as_handled()
		elif a[0] == 0 and a[1] == "ok" and e.physical_keycode != KEY_ENTER:
			var f := get_viewport().gui_get_focus_owner()
			if f is BaseButton: (f as BaseButton).pressed.emit()
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B:
		_back(0)
		get_viewport().set_input_as_handled()

## Move the GUI focus as the arrow keys would (WASD on screens other than the character select).
func _focus_step(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)

func _select_input(e: InputEvent) -> void:
	var p := -1
	var act := ""
	if e is InputEventKey and e.pressed and not e.echo:
		var a := _key_action(e.physical_keycode)
		if a.is_empty(): return
		var scheme: int = a[0]
		act = a[1]
		p = LocalInput.seat_of_kb(scheme)
		if scheme == 0: p1_kb_active = true
		elif p < 0:   # keyboard 2 has no seat yet: Numpad Enter (or Numpad 1) takes the next free one
			get_viewport().set_input_as_handled()
			if act == "start" or act == "ok":
				var q := _free_seat()
				if q > 0 and LocalInput.claim_kb(q, 1): _join(q)
			return
	elif e is InputEventJoypadButton and e.pressed:
		var dev: int = e.device
		var btn: int = e.button_index
		p = LocalInput.claimed_seat(dev)
		match btn:
			JOY_BUTTON_DPAD_UP: act = "up"
			JOY_BUTTON_DPAD_DOWN: act = "down"
			JOY_BUTTON_DPAD_LEFT: act = "left"
			JOY_BUTTON_DPAD_RIGHT: act = "right"
			JOY_BUTTON_START: act = "start"
			JOY_BUTTON_B: act = "back"
			JOY_BUTTON_BACK: act = "seat"   # (a seated pad: a seat of its own, see _pad_own_seat)
			_:
				if btn == JOY_BUTTON_A or btn == int(LocalInput.pad_set(p)[0]): act = "ok"
				elif btn in [JOY_BUTTON_Y, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]: act = "costume"
				elif p < 0: act = "ok"   # (a free pad: any button joins)
		if p < 0:   # a pad with no seat: decided a moment later (see _free_pad_press)
			get_viewport().set_input_as_handled()
			if act != "": get_tree().create_timer(LocalInput.DUP_MS / 1000.0 + 0.02).timeout.connect(_free_pad_press.bind(dev, btn, act, Time.get_ticks_msec()))
			return
	elif e is InputEventJoypadMotion and (e.axis == JOY_AXIS_LEFT_X or e.axis == JOY_AXIS_LEFT_Y):
		var d: int = e.device
		var sp := LocalInput.claimed_seat(d)   # (a free pad's stick does nothing: it might be a twin's)
		var held: Vector2i = stick_held.get(d, Vector2i.ZERO)
		var v: float = e.axis_value
		if e.axis == JOY_AXIS_LEFT_X:
			var nx := 1 if v > 0.6 else (-1 if v < -0.6 else 0)
			if nx != held.x and nx != 0 and sp >= 0: _move(sp, Vector2i(nx, 0))
			if absf(v) < 0.3 or nx != 0: held.x = nx
		else:
			var ny := 1 if v > 0.6 else (-1 if v < -0.6 else 0)
			if ny != held.y and ny != 0 and sp >= 0: _move(sp, Vector2i(0, ny))
			if absf(v) < 0.3 or ny != 0: held.y = ny
		stick_held[d] = held
		return
	if p < 0 or p > 3 or act == "": return
	get_viewport().set_input_as_handled()
	match act:
		"up": _move(p, Vector2i(0, -1))
		"down": _move(p, Vector2i(0, 1))
		"left": _move(p, Vector2i(-1, 0))
		"right": _move(p, Vector2i(1, 0))
		"ok": _confirm(p)
		"costume": _cycle_costume(p)
		"seat": _pad_own_seat(e.device, p)
		"start":
			if p > 0 and not joined[p]: _join(p)
			else: _confirm(p)
		"back": _back(p)

## The first seat (after P1) nobody has joined and no device holds, or -1.
func _free_seat() -> int:
	for q in range(1, _max_players()):
		if not joined[q] and LocalInput.seat_free(q): return q
	return -1

## P1 may still take a free pad: it has none and the keyboard hasn't been playing P1 here.
func _p1_takes_pad() -> bool:
	return LocalInput.seat_pad[0] < 0 and not LocalInput.seat_lost[0] and not p1_kb_active

## A press on a pad with no seat, DUP_MS after it happened (so a twin virtual pad mirroring a seated
## pad never claims a seat of its own, and one press never claims two seats). One-player modes: it
## becomes P1's pad. Otherwise Start (or A, unless P1 still takes a pad) claims the next free seat;
## while P1 has no pad and the keyboard hasn't been playing P1, any other button makes it P1's.
func _free_pad_press(dev: int, btn: int, act: String, ms: int) -> void:
	if screen != SCR_SELECT or controls_layer != null or attract != null: return
	if LocalInput.claimed_seat(dev) >= 0 or LocalInput.twin_seat(dev, btn, ms) >= 0: return
	if not dev in LocalInput.connected(): return
	var joins := act == "start" or act == "seat" or (act in ["ok", "back", "costume"] and not _p1_takes_pad())
	# no key pressed yet this session (a handheld: pad and touch only): P1 has nothing to play on, so even Start
	# makes this pad P1's instead of seating it as P2 (it used to, after a tap on the touch screen, and the select
	# screen then waited for a P1 that had no device)
	if act == "start" and _p1_takes_pad() and not LocalInput.kb_seen: joins = false
	if _max_players() == 1:
		LocalInput.claim_pad(0, dev)
		_hello_pad(0)
	elif joins:
		if LocalInput.claim_recent(): return
		var q := _free_seat()
		if q > 0:
			if LocalInput.claim_pad(q, dev):
				_join(q)
				_hello_pad(q)
			return
		if LocalInput.seat_pad[0] < 0 and LocalInput.claim_pad(0, dev): _hello_pad(0)
	elif _p1_takes_pad():
		LocalInput.claim_pad(0, dev)
		_hello_pad(0)
	_refresh_select()

## The select screen's who's-on-what box: a line per seat (its keyboard / pad, or CPU / open), then the free pads.
func _who_text() -> String:
	var lines := PackedStringArray()
	for q in _max_players():
		var col := UiTheme.p_color(q).lerp(Color.WHITE, 0.3).to_html(false)
		var what: String
		if joined[q]:
			what = LocalInput.seat_devices(q).replace("[", "[lb]")
			if q == 0 and LocalInput.seat_pad[0] >= 0 and _max_players() > 1 and not locked[0] and _free_seat() > 0:
				what += "   [color=#ffffffa0]" + tr("(Back on that pad: a seat of its own)") + "[/color]"
		else:
			what = "[color=#ffffff90]%s[/color]" % (tr("CPU") if mode == "versus" else tr("open"))
		lines.append("[b][color=#%s]P%d[/color][/b]   %s" % [col, q + 1, what])
	var free := PackedStringArray()
	var pads := LocalInput.connected()
	var solo_pad := -1
	if LocalInput.solo() and LocalInput.seat_pad[0] < 0 and LocalInput.seat_guid[0] == "": solo_pad = LocalInput._first_free_pad()
	for d in pads:
		var dv: int = d
		if LocalInput.claimed_seat(dv) < 0 and dv != solo_pad: free.append(tr("Pad %d") % LocalInput.pad_number(dv))
	if not free.is_empty() and _max_players() > 1:
		lines.append("[color=#ffd75e]%s[/color]" % (tr("Free: %s — press any button on it to join") % ", ".join(free)))
	elif pads.is_empty():
		lines.append("[color=#ffffff90]%s[/color]" % tr("No pads connected: plug one in any time"))
	return "\n".join(lines)

func _refresh_who() -> void:
	if who_label == null or not is_instance_valid(who_label): return
	var txt := _who_text()
	if who_label.text != txt: who_label.text = txt

## A pad just took seat p: a short buzz on it, so its holder knows it's theirs (the who's-on-what list says which).
func _hello_pad(p: int) -> void:
	LocalInput.rumble(p, 0.45, 0.2, 0.15)
	_refresh_select()

## Back / Share / - on a seated pad swaps it between P1 and a seat of its own. On P1's pad (P1 shares it with
## keyboard 1): it plays the next free seat instead. That's how the pad that drove the menus hands P1 to the
## keyboard, so keyboard 1 + keyboard 2 + two pads make four players. On another seat's pad while P1 has no pad:
## that seat is left and the pad plays P1 again (undoes a stray press).
func _pad_own_seat(dev: int, p: int) -> void:
	if _max_players() < 2 or locked[p]: return
	if p > 0:
		if LocalInput.seat_pad[0] >= 0 or LocalInput.seat_kb[p] >= 0: return
		LocalInput.release(p)
		_seat_left(p)
		if LocalInput.claim_pad(0, dev): _hello_pad(0)
		return
	var q := _free_seat()
	if q < 0: return
	LocalInput.release(0)   # (P1 keeps keyboard 1)
	p1_kb_active = true     # (and doesn't take a free pad back by itself)
	if LocalInput.claim_pad(q, dev):
		_join(q)
		_hello_pad(q)

## Entering the character select: seats nobody has joined are free again, and the pad that pressed
## its way here (if it was a pad) plays P1 along with keyboard P1.
func _sync_seats() -> void:
	for q in range(1, 4):
		if not joined[q]: LocalInput.release(q)
	var pads := LocalInput.connected()
	if LocalInput.seat_lost[0] or (LocalInput.seat_pad[0] >= 0 and not LocalInput.seat_pad[0] in pads): LocalInput.release(0)
	var mp := LocalInput.last_menu_pad
	if mp >= 0 and mp in pads and LocalInput.claimed_seat(mp) < 0: LocalInput.claim_pad(0, mp)
	p1_kb_active = false

## A pad unplugged / plugged in. On the select screen a seat whose pad went away is free again (press
## Start to come back); P1 just loses the pad (it still has the keyboard). Elsewhere the seat waits for
## its pad (the same model plugged back in takes it again; the fight shows a notice).
func _on_joy_connection(dev: int, connected: bool) -> void:
	var s := LocalInput.on_joy_connection(dev, connected)
	if not connected and s >= 0:
		stick_held.erase(dev)
		if s == 0: LocalInput.release(0)
		elif screen == SCR_SELECT:
			LocalInput.release(s)
			if joined[s]: _seat_left(s)
	if screen == SCR_SELECT: _refresh_select()

func _process(delta: float) -> void:
	t += delta
	if attract != null and attract_prompt != null:
		attract_prompt.modulate.a = 0.8 + 0.2 * sin(t * 4.0)
	if screen == SCR_SELECT:
		_specials_t += delta
		var redo := _specials_t > 0.4   # (the specials' button names follow a switch between keyboard and pad)
		if redo: _specials_t = 0.0
		for p in sides.size():
			var sd: Dictionary = sides[p]
			if sd["join"].visible: sd["jt"].modulate.a = 0.5 + 0.5 * sin(t * 5.0)
			if sd["ready"].visible:
				sd["ready"].pivot_offset = sd["ready"].size / 2
				sd["ready"].scale = Vector2.ONE * (1.0 + 0.04 * sin(t * 6.0))
			if redo and p == 0: _refresh_who()
			if redo and joined[p] and int(pick[p]) < FighterDB.defs.size():
				var txt := _specials_text(p, FighterDB.defs[pick[p]])
				if sd["specials"].text != txt: sd["specials"].text = txt
		for i in tiles.size():
			var on: bool = false
			for q in 4:
				if joined[q] and pick[q] == i: on = true
			var pnl: Control = tiles[i]["panel"]
			pnl.pivot_offset = pnl.size / 2
			pnl.scale = pnl.scale.lerp(Vector2.ONE * (1.06 if on else 1.0), minf(delta * 12.0, 1.0))
		if proceed_at > 0.0 and t >= proceed_at:
			proceed_at = -1.0
			_after_select()
	if shot_path != "" and t > shot_at:
		get_viewport().get_texture().get_image().save_png(shot_path)
		shot_path = ""
		get_tree().quit()

# ------------------------------------------------------------------ title (attract)

func _open_attract() -> void:
	if not ResourceLoader.exists("res://assets/ui/title_keyart.jpg"): return
	attract = CanvasLayer.new()
	attract.layer = 20
	add_child(attract)
	menu_sfx.announce("title", true, 0.6)   # "Clobberstone!"
	var art := TextureRect.new()
	art.texture = load("res://assets/ui/title_keyart.jpg")
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	attract.add_child(art)
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		var logo := TextureRect.new()
		logo.texture = load("res://assets/ui/logo.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.anchor_left = 0.29; logo.anchor_right = 0.71
		logo.anchor_top = 0.01; logo.anchor_bottom = 0.39
		attract.add_child(logo)
	attract_prompt = UiTheme.title("PRESS START", 64, UiTheme.GOLD)
	attract_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	attract_prompt.anchor_left = 0.0; attract_prompt.anchor_right = 1.0
	attract_prompt.anchor_top = 0.86; attract_prompt.anchor_bottom = 0.98
	attract.add_child(attract_prompt)

func _close_attract() -> void:
	attract_done = true
	if attract == null: return
	attract.queue_free()
	attract = null
	attract_prompt = null
	if screen == SCR_MAIN: _show_main()

# ------------------------------------------------------------------ overlays

var _overlay_from: Control = null   # what had the focus when the overlay opened (it goes back there on Esc / B)

func _overlay() -> VBoxContainer:
	_overlay_from = get_viewport().gui_get_focus_owner()
	controls_layer = CanvasLayer.new()
	controls_layer.layer = 5
	add_child(controls_layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme()
	controls_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var panel := PanelContainer.new()
	c.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.custom_minimum_size = Vector2(620, 0)
	panel.add_child(v)
	return v

func _close_overlay(back_to: Control) -> void:
	if controls_layer != null: controls_layer.queue_free()
	controls_layer = null
	if back_to == null: back_to = _overlay_from   # (closed with Esc / B: without this nothing had the focus, and a pad could do nothing more)
	_overlay_from = null
	if back_to != null and is_instance_valid(back_to) and back_to.is_inside_tree(): back_to.grab_focus.call_deferred()

func _open_controls(back_to: Control) -> void:
	_overlay_from = back_to if back_to != null else get_viewport().gui_get_focus_owner()
	controls_layer = CanvasLayer.new()
	controls_layer.layer = 5
	add_child(controls_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls_layer.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls_layer.add_child(c)
	var cp := ControlsPanel.new()
	c.add_child(cp)
	cp.build()
	cp.done.connect(func(): _close_overlay(back_to))

## Item switch: tick which groups of items may turn up (sent to every peer when hosting).
func _open_item_switch(back_to: Control, on_done := Callable()) -> void:
	var v := _overlay()
	var title := UiTheme.title("ITEM SWITCH", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	const WHAT := ["swords, hammers, spears, Frost Blades, boomerangs", "pistols, shotguns, rocket launchers", "bombs, Fire Bottles, mines", "umbrellas, shields", "heals", "Wind Charm: faster; Fury Charm: harder hits"]
	var first: Control = null
	for g in Sim.ITEM_GROUPS.size():
		var cb := CheckBox.new()
		cb.text = tr("%s  (%s)") % [tr(Sim.ITEM_GROUPS[g][0]), tr(WHAT[g])]
		cb.add_theme_font_override("font", ThemeDB.fallback_font)
		cb.add_theme_font_size_override("font_size", UiTheme.fs(22))
		cb.add_theme_color_override("font_color", UiTheme.INK)
		cb.add_theme_color_override("font_hover_color", UiTheme.ORANGE)
		cb.add_theme_color_override("font_focus_color", UiTheme.ORANGE)
		cb.add_theme_color_override("font_pressed_color", UiTheme.INK)
		cb.add_theme_constant_override("outline_size", 0)
		cb.button_pressed = (GameConfig.rules_item_mask >> g) & 1 == 1
		var bit := 1 << g
		cb.toggled.connect(func(on: bool):
			GameConfig.rules_item_mask = (GameConfig.rules_item_mask | bit) if on else (GameConfig.rules_item_mask & ~bit))
		v.add_child(cb)
		if first == null: first = cb
	var note := UiTheme.body("Crates, barrels and each stage's own objects always appear.\nChests appear while anything they can hold is on.", 18, true)
	note.modulate.a = 0.75
	v.add_child(note)
	var ok := Button.new()
	ok.text = "DONE"
	ok.custom_minimum_size = Vector2(0, 64)
	ok.pressed.connect(func():
		GameConfig.save_settings()
		_close_overlay(back_to)
		if on_done.is_valid(): on_done.call())
	v.add_child(ok)
	first.grab_focus.call_deferred()

## Records: P1's lifetime tallies on this machine (local play).
func _open_records(back_to: Control) -> void:
	var v := _overlay()
	var title := UiTheme.title("RECORDS", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var r: Dictionary = GameConfig.rec
	var secs := int(r["best_time"]) / 60
	var rows := [
		["Fights", str(r["fights"])],
		["Won", "%d  (%d%%)" % [r["wins"], 0 if int(r["fights"]) == 0 else int(r["wins"]) * 100 / int(r["fights"])]],
		["KOs", str(r["kos"])],
		["Damage dealt", str(r["damage"])],
		["Arcade clears", str(r["arcade_clears"])],
		["Best Arcade rank", r["best_rank"] if r["best_rank"] != "" else "-"],
		["Fastest Arcade", "%d:%02d" % [secs / 60, secs % 60] if secs > 0 else "-"],
		["Best Arcade score", str(r.get("best_score", 0))],
		["Best Survival run", tr("%d wins") % GameConfig.survival_best],
	]
	for i in FighterDB.defs.size():
		var d: Dictionary = FighterDB.defs[i]
		rows.append([tr("Wins as %s") % String(d["name"]), str(int((r["char_wins"] as Dictionary).get(d["id"], 0)))])
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 40)
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for row in rows:
		var a := UiTheme.body(row[0], 20, true)
		a.modulate.a = 0.7
		var b := UiTheme.body(row[1], 20, true)
		g.add_child(a); g.add_child(b)
	v.add_child(g)
	var ok := Button.new()
	ok.text = "DONE"
	ok.custom_minimum_size = Vector2(0, 64)
	ok.pressed.connect(func(): _close_overlay(back_to))
	v.add_child(ok)
	ok.grab_focus.call_deferred()

func _unhandled_input(e: InputEvent) -> void:
	# Esc, or B on a pad (ui_cancel), closes the overlay that is open (CONTROLS, ITEM SWITCH, RECORDS, MUTATORS)
	if controls_layer != null and ((e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE) or e.is_action_pressed("ui_cancel")):
		# (its DONE button, if it has one: that saves the settings and refreshes the screen under it. Closing it any
		# other way left new key bindings unsaved and the stage screen's MUTATORS / ITEMS labels out of date)
		for b in controls_layer.find_children("*", "Button", true, false):
			if String((b as Button).text).to_upper() == "DONE" and (b as Button).is_visible_in_tree():
				(b as Button).pressed.emit()
				get_viewport().set_input_as_handled()
				return
		_close_overlay(null)
		get_viewport().set_input_as_handled()
