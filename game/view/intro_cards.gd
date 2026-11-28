class_name IntroCards
extends CanvasLayer
## First-time intro cards: the first match in each party mode, the first Adventure run, the first Training session
## and the first time in photo mode show a short card (title, three one-line rules with icons, GOT IT). A local
## card holds the fight (main.gd _physics_process asks holds()) until it's dismissed: A / B / Start on any pad,
## Enter / Space / Esc, or a click. Online it's a banner over the countdown that never takes input or holds anything.
## Each card shows once (GameConfig.tips_seen, saved); Options > RESET TIPS shows them again. Main owns one and calls
## tick() every frame. Not in the demo, capture runs, replays or headless runs (tests), unless --tips is given (which
## also shows a card already seen: screenshots). --no-tips turns them off.

const LAYER := 128             # over the pause menu (10), the Adventure map (9) and photo mode's own UI (120)
const BANNER_SECONDS := 6.0
const HOLD_AFTER := 15         # frames the fight stays held after GOT IT (the press doesn't become an attack)

## key -> [title, header icon, [[icon, line], ...]] (titles and lines go through tr()).
const CARDS := {
	"party_1": ["STONE KEEPER", "res://assets/stones/stone_star.png", [
		["res://assets/stones/stone_ring.png", "Hold stones: 1 point a second for each one"],
		["res://assets/twists/twist_clobber.png", "In Clobber Mode: 5 points a second"],
		["res://assets/badges/medal_gold.png", "Most points when time runs out wins the round"]]],
	"party_2": ["KING OF THE HILL", "res://assets/stones/stone_peak.png", [
		["res://assets/stones/stone_peak.png", "Stand in the ring alone: 2 points a second"],
		["res://assets/twists/twist_frenzy.png", "A foe in the ring with you: points come slowly"],
		["res://assets/twists/twist_clock.png", "The ring moves every 20 seconds"]]],
	"party_3": ["BOMB TAG", "res://assets/items/bomb.png", [
		["res://assets/items/bomb.png", "Got the bomb? Hit anyone to pass it on"],
		["res://assets/badges/medal_gold.png", "Score 1 point a second while you don't have it"],
		["res://assets/twists/twist_bombs.png", "After 20 seconds it blows up: the carrier loses points"]]],
	"adventure": ["ADVENTURE", "res://assets/menu/mode_adventure.png", [
		["res://assets/adventure/node_fight.png", "Pick your path on the map: fights, shops, events, rests"],
		["res://assets/adventure/relic_lucky_coin.png", "Win coins and spend them on items and relics"],
		["res://assets/adventure/node_boss.png", "Your life carries over between fights: reach the boss!"]]],
	"training": ["TRAINING", "res://assets/menu/mode_training.png", [
		["res://assets/menu/mode_options.png", "Pause: dummy settings, combo trials, reset position"],
		["res://assets/menu/mode_howto.png", "Keyboard shortcuts: F2 info, F4 record, F6 playback, F7 / F8 reset"],
		["res://assets/badges/medal_gold.png", "Clear a fighter's 3 combo trials for a challenge"]]],
	"photo": ["PHOTO MODE", "res://assets/menu/mode_extras.png", [
		["res://assets/menu/mode_options.png", "Move: left stick or WASD; turn: right stick or the mouse"],
		["res://assets/badges/medal_gold.png", "A or Space takes a picture"],
		["res://assets/menu/mode_quit.png", "X or H hides the help; B or Esc leaves"]]],
}

var main: Node = null
var key := ""                  # the card up now ("" = none)
var banner := false            # online: the non-blocking kind
var _t := 0.0
var _hold_left := 0            # frames still held after GOT IT
var _shown_here := {}          # (--tips: each card once a scene)
var _off := false
var _force := false
var _panel: Control = null
var _last_us := 0              # tick's real clock (Time.get_ticks_usec of the last call)

func _init(m: Node) -> void:
	main = m
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args() + GameConfig.args
	_force = "--tips" in args
	_off = "--no-tips" in args or (not _force and (DisplayServer.get_name() == "headless" or bool(main.get("demo"))
		or str(main.get("shot_dir")) != "" or str(main.get("ui_shot")) != "" or str(main.get("moves_shot")) != ""))

static func seen(k: String) -> bool:
	return GameConfig.tips_seen.has(k)

static func mark(k: String) -> void:
	if seen(k): return
	GameConfig.tips_seen.append(k)
	GameConfig.save_settings()

## Options > RESET TIPS.
static func reset() -> void:
	GameConfig.tips_seen.clear()
	GameConfig.save_settings()

## A local card is up (or was dismissed a moment ago): the fight waits.
func holds() -> bool:
	if key != "" and not banner: return true
	return _hold_left > 0

## A card or banner is on screen (the Quick Fight controls card waits for it).
func busy() -> bool:
	return key != "" or holds()

## The card this moment calls for ("" = none).
func _wanted() -> String:
	if main.get("photo") != null: return "photo"
	if bool(main.get("replaying")): return ""
	var adv_map: Node = main.get("adv_map")
	if main.get("adventure") != null:
		return "adventure" if adv_map != null and adv_map.visible else ""
	var s: SimState = main.get("state")
	if s == null: return ""
	if bool(main.get("training")):
		return "training" if main.get("tutorial") == null and main.get("lab") != null and main.get("net") == null else ""
	if Sim.party_on(s) and s.round_no == 0 and Sim.counting_down(s) and Time.get_ticks_msec() >= int(main.get("vs_until")):
		if main.get("pause_menu") != null: return ""
		return "party_%d" % s.party
	return ""

## delta is main's _process delta; the card's own clock runs on real time (capped per frame), since a paused
## Theater sets Engine.time_scale to 0 and every scaled delta is then 0: the photo card shown over it would never
## fade in or take a key / pad press (tests/intro_cards_test.gd).
func tick(delta: float) -> void:
	if _off: return
	var now := Time.get_ticks_usec()
	if _last_us > 0: delta = minf((now - _last_us) / 1000000.0, 0.1)
	_last_us = now
	if _hold_left > 0: _hold_left -= 1
	if key == "":
		var k := _wanted()
		if k == "" or not CARDS.has(k) or _shown_here.has(k) or (seen(k) and not _force): return
		show_card(k, main.get("net") != null)
		return
	_t += delta
	if banner:
		_panel.modulate.a = clampf(minf(_t / 0.3, (BANNER_SECONDS - _t) / 0.8), 0.0, 1.0)
		if _t >= BANNER_SECONDS: _close()
	else:
		_panel.modulate.a = clampf(_t / 0.2, 0.0, 1.0)
		if key == "photo" and main.get("photo") == null: _close()   # (photo mode closed under it)

func show_card(k: String, as_banner: bool) -> void:
	key = k
	banner = as_banner
	_t = 0.0
	_shown_here[k] = true
	if get_parent() != null: get_parent().move_child(self, -1)   # (the last child sees input first: before photo mode)
	if banner: mark(k)   # (online: seen once it's been on screen; a local card when it's dismissed)
	var c: Array = CARDS[k]
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	add_child(root)
	_panel = root
	if not banner:
		var dim := ColorRect.new()
		dim.color = Color(0.02, 0.03, 0.1, 0.55)
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.mouse_filter = Control.MOUSE_FILTER_STOP
		root.add_child(dim)
	var pc := PanelContainer.new()
	var sb := UiTheme.box(Color(0.04, 0.05, 0.14, 0.93), UiTheme.GOLD, 4, 18, 6)
	sb.content_margin_left = 30; sb.content_margin_right = 30; sb.content_margin_top = 18; sb.content_margin_bottom = 20
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE if banner else Control.MOUSE_FILTER_STOP
	var w := 820.0 if banner else 940.0
	pc.custom_minimum_size = Vector2(w, 0)
	pc.position = Vector2((1920.0 - w) * 0.5, 190.0 if banner else 250.0)
	root.add_child(pc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8 if banner else 12)
	pc.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(head)
	head.add_child(_icon(str(c[1]), 56 if banner else 84))
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(hv)
	var kicker := UiTheme.title(tr("NEW MODE") if k.begins_with("party_") else tr("FIRST TIME HERE?"), 22, UiTheme.SKY)
	hv.add_child(kicker)
	hv.add_child(UiTheme.title(tr(str(c[0])), 44 if banner else 60, UiTheme.GOLD))
	for row in c[2]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		col.add_child(h)
		h.add_child(_icon(str(row[0]), 40 if banner else 52))
		var l := UiTheme.body(tr(str(row[1])), 22 if banner else 27)
		l.add_theme_color_override("font_color", UiTheme.CREAM)
		l.add_theme_color_override("font_outline_color", UiTheme.INK)
		l.add_theme_constant_override("outline_size", 6)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(l)
	if not banner:
		var foot := HBoxContainer.new()
		foot.alignment = BoxContainer.ALIGNMENT_CENTER
		foot.add_theme_constant_override("separation", 20)
		col.add_child(foot)
		var b := Button.new()
		b.text = tr("GOT IT")
		b.focus_mode = Control.FOCUS_NONE   # (keys and pads are read in _input: no fight with the pause menu's focus)
		b.custom_minimum_size = Vector2(260, 60)
		b.pressed.connect(dismiss)
		foot.add_child(b)
		var hint := UiTheme.body(tr("A / B on a pad, Enter / Esc on the keys"), 20)
		hint.modulate.a = 0.75
		hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		foot.add_child(hint)
	root.modulate.a = 0.0

func _icon(path: String, px: int) -> TextureRect:
	var tr_ := TextureRect.new()
	if ResourceLoader.exists(path): tr_.texture = load(path)
	tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_.custom_minimum_size = Vector2(px, px)
	tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr_

## GOT IT: the card goes and counts as seen.
func dismiss() -> void:
	if key == "" or banner: return
	mark(key)
	_hold_left = HOLD_AFTER
	_close()

func _close() -> void:
	key = ""
	banner = false
	if _panel != null: _panel.queue_free()
	_panel = null

## A local card takes every key and pad button (so nothing reaches the fight, the pause menu or photo mode);
## A / B / Start, Enter / Space / Esc dismiss it. Mouse events go on to its GOT IT button.
func _input(e: InputEvent) -> void:
	if key == "" or banner: return
	if e is InputEventMouse: return
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion): return
	get_viewport().set_input_as_handled()
	if _t < 0.3 or e.is_echo(): return   # (a press already on its way when the card came up doesn't skip it)
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]:
		dismiss()
	elif e is InputEventKey and e.pressed and e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
		dismiss()
