extends SceneTree
## Couch input, headless: which device lands on which player. Fake pads (LocalInput.test_pads: headless Godot has
## none) and real InputEventKey / InputEventJoypadButton events through Input.parse_input_event.
##  1. old settings (one pad set for everyone) load as every player's set;
##  2. the character select's join flow: keyboard 1 = P1, Numpad Enter = keyboard 2 joins, any button on a free pad
##     joins the next free seat, a pad unplugged frees its seat, Back moves P1's pad to a seat of its own and back,
##     a pad plugged back in doesn't take anyone's seat;
##  3. per-player remaps (each pad set, each keyboard): each press reaches only its own player, the saved file
##     round-trips;
##  4. in a fight: a pad unplugged pauses with "P3's controller disconnected", the seat reads nothing, any button on
##     a spare pad takes the seat back; unplugged during the round-over beat, it pauses once the next round runs.
## Settings go to a scratch file (GameConfig.SETTINGS), never the player's own.
## usage: godot --headless --path . --fixed-fps 60 -s tests/input_seats_test.gd
var fails := 0

func _initialize() -> void:
	_run()

func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok: fails += 1

func _key(k: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _btn(dev: int, b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = dev
	e.button_index = b
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## Press and let go (a moment later, so the press is seen first).
func _tap_btn(dev: int, b: int) -> void:
	_btn(dev, b, true)
	await process_frame
	_btn(dev, b, false)
	await create_timer(0.3).timeout   # (free pads' presses are decided DUP_MS later)
	OS.delay_msec(LocalInput.DUP_MS + 30)   # (and claims must be DUP_MS apart in real time: --fixed-fps runs timers faster)

func _tap_key(k: int) -> void:
	_key(k, true)
	await process_frame
	_key(k, false)
	await create_timer(0.05).timeout

func _frames(n: int) -> void:
	for i in n: await process_frame

const XBOX := ["Xbox Wireless Controller", "030000005e040000e002000000007801"]
const PS5 := ["DualSense Wireless Controller", "030000004c050000e60c000000006801"]

func _run() -> void:
	await process_frame
	# ---------------------------------------------------------------- 1. old settings: one pad set for everyone
	print("1. old settings migrate")
	GameConfig.SETTINGS = "user://input_seats_test.cfg"
	var old := ConfigFile.new()
	old.set_value("controls", "keys_p1", LocalInput.KB[0])
	old.set_value("controls", "keys_p2", LocalInput.KB[1])
	old.set_value("controls", "pad", [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y])   # (a build before per-seat sets)
	old.save(GameConfig.SETTINGS)
	GameConfig._loaded = false   # (view/boot.gd read the settings at start-up, before this file was written: read again)
	LocalInput.test_pads = {0: XBOX, 1: PS5, 2: XBOX}   # (pads 0 and 2: two identical Xbox pads)
	for s in LocalInput.SEATS: LocalInput.release(s)
	LocalInput.last_menu_pad = -1
	change_scene_to_file("res://view/menu.tscn")
	await _frames(10)
	var menu: Node = current_scene
	var all_same := true
	for s in LocalInput.SEATS:
		if LocalInput.pads[s] != [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y] or LocalInput.pad_sp[s] != LocalInput.PAD_SP: all_same = false
	_check(all_same, "the old shared pad set is every player's set (and LB / RB the shortcuts)")
	LocalInput.reset_defaults()

	# ---------------------------------------------------------------- 2. the character select
	print("2. joining on the character select")
	if menu.attract != null: menu._close_attract()
	menu.mode = "versus"
	menu._show_select()
	await _frames(3)
	await _tap_key(KEY_D)   # (keyboard 1 plays: free pads' buttons now join seats of their own)
	_check(LocalInput.seat_kb[0] == 0 and menu.p1_kb_active, "keyboard 1 plays P1")
	await _tap_key(KEY_KP_ENTER)
	_check(menu.joined[1] and LocalInput.seat_kb[1] == 1, "Numpad Enter: keyboard 2 joins as P2")
	await _tap_btn(0, JOY_BUTTON_X)
	_check(menu.joined[2] and LocalInput.seat_pad[2] == 0, "any button (X) on pad 0: joins as P3")
	await _tap_btn(1, JOY_BUTTON_Y)
	_check(menu.joined[3] and LocalInput.seat_pad[3] == 1, "any button (Y) on pad 1: joins as P4")
	await _tap_btn(2, JOY_BUTTON_A)
	_check(LocalInput.seat_pad[0] == 2 and LocalInput.seat_pad[2] == 0 and LocalInput.seat_pad[3] == 1, "pad 2, no seat left: P1's pad; nobody else's seat moves")
	var who: String = menu._who_text()
	print("    who's on what:\n      " + who.replace("\n", "\n      "))
	_check(who.contains("Keyboard 1 + Pad 3") and who.contains("Keyboard 2") and who.contains("Pad 1 (Xbox pad)") and who.contains("Pad 2 (PlayStation pad)"), "the who's-on-what box names every seat's devices")
	LocalInput.test_pads.erase(1)
	menu._on_joy_connection(1, false)
	_check(not menu.joined[3] and LocalInput.seat_free(3), "pad 1 unplugged: P4 is free again")
	await _tap_btn(2, JOY_BUTTON_BACK)
	_check(LocalInput.seat_pad[0] == -1 and LocalInput.seat_kb[0] == 0 and menu.joined[3] and LocalInput.seat_pad[3] == 2, "Back on P1's pad: it plays P4, keyboard 1 keeps P1")
	await _tap_btn(2, JOY_BUTTON_BACK)
	_check(LocalInput.seat_pad[0] == 2 and not menu.joined[3], "Back again: back to P1, P4 free")
	await _tap_btn(2, JOY_BUTTON_BACK)
	_check(LocalInput.seat_pad[3] == 2 and menu.joined[3], "and Back once more: P4 again")
	LocalInput.test_pads[1] = PS5
	menu._on_joy_connection(1, true)
	_check(LocalInput.claimed_seat(1) == -1 and LocalInput.seat_pad[3] == 2 and LocalInput.seat_pad[2] == 0, "pad 1 plugged back in: takes nobody's seat")
	await _tap_btn(1, JOY_BUTTON_B)
	_check(LocalInput.seat_pad[0] == 1, "a button on it: no seat free, so it's P1's pad (P1 had none)")
	# four people: keyboard 1 (+ pad 1) P1, keyboard 2 P2, pad 0 P3, pad 2 P4
	var four := LocalInput.seat_kb[0] == 0 and LocalInput.seat_kb[1] == 1 and LocalInput.seat_pad[2] == 0 and LocalInput.seat_pad[3] == 2
	_check(four, "keyboard 1 + keyboard 2 + two pads: four players")
	var blank := Node.new()   # (leave the menu, so the presses below don't drive it)
	root.add_child(blank)
	current_scene.queue_free()
	current_scene = blank
	await _frames(2)

	# ---------------------------------------------------------------- 3. per-player remaps
	print("3. per-player remaps")
	_check(LocalInput.bind_pad(2, 0, JOY_BUTTON_A), "P3: Attack on A (Jump swaps to X)")
	_check(LocalInput.pads[2] == [JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_X, JOY_BUTTON_B], "  P3's set %s" % str(LocalInput.pads[2]))
	_check(LocalInput.bind_pad(3, 4, JOY_BUTTON_Y), "P4: Special 1 on Y (Discard swaps to LB)")
	_check(LocalInput.pads[3] == [JOY_BUTTON_X, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_A, JOY_BUTTON_B] and LocalInput.pad_sp[3] == [JOY_BUTTON_Y, JOY_BUTTON_RIGHT_SHOULDER], "  P4's set %s %s" % [LocalInput.pads[3], LocalInput.pad_sp[3]])
	_check(LocalInput.pads[0] == LocalInput.PAD and LocalInput.pads[1] == LocalInput.PAD, "  P1's and P2's pad sets untouched")
	_check(not LocalInput.bind_pad(0, 0, JOY_BUTTON_START) and not LocalInput.bind_pad(0, 0, JOY_BUTTON_DPAD_UP), "Start / D-pad can't be bound")
	_check(LocalInput.bind_key(0, 4, KEY_F), "keyboard 1: Attack on F")
	_check(LocalInput.bind_key(1, 4, KEY_KP_7), "keyboard 2: Attack on Numpad 7")
	_check(not LocalInput.bind_key(1, 0, KEY_W) and LocalInput.kb[1][0] == KEY_UP, "keyboard 2 can't take W (keyboard 1's)")
	_check(LocalInput.bind_key(0, 8, KEY_J) and LocalInput.kb_special[0][0] == KEY_J, "keyboard 1: Special 1 on J")
	await _frames(1)
	var cases := [
		# [what, press(callable), release(callable), seat -> expected bits]
		["pad 0 A", func(): _btn(0, JOY_BUTTON_A, true), func(): _btn(0, JOY_BUTTON_A, false), {2: D.IN_ATTACK}],
		["pad 2 A", func(): _btn(2, JOY_BUTTON_A, true), func(): _btn(2, JOY_BUTTON_A, false), {3: D.IN_JUMP}],
		["pad 2 Y", func(): _btn(2, JOY_BUTTON_Y, true), func(): _btn(2, JOY_BUTTON_Y, false), {3: D.IN_ATTACK | D.IN_JUMP}],
		["pad 2 LB", func(): _btn(2, JOY_BUTTON_LEFT_SHOULDER, true), func(): _btn(2, JOY_BUTTON_LEFT_SHOULDER, false), {3: D.IN_DISCARD}],
		["pad 0 LB", func(): _btn(0, JOY_BUTTON_LEFT_SHOULDER, true), func(): _btn(0, JOY_BUTTON_LEFT_SHOULDER, false), {2: D.IN_ATTACK | D.IN_JUMP}],
		["pad 1 X", func(): _btn(1, JOY_BUTTON_X, true), func(): _btn(1, JOY_BUTTON_X, false), {0: D.IN_ATTACK}],
		["key F", func(): _key(KEY_F, true), func(): _key(KEY_F, false), {0: D.IN_ATTACK}],
		["key J", func(): _key(KEY_J, true), func(): _key(KEY_J, false), {0: D.IN_ATTACK | D.IN_JUMP}],
		["key Numpad 7", func(): _key(KEY_KP_7, true), func(): _key(KEY_KP_7, false), {1: D.IN_ATTACK}],
		["key Numpad 1 (no longer bound)", func(): _key(KEY_KP_1, true), func(): _key(KEY_KP_1, false), {}],
		["key Up", func(): _key(KEY_UP, true), func(): _key(KEY_UP, false), {1: D.IN_UP}],
	]
	for c in cases:
		(c[1] as Callable).call()
		var got := []
		var want: Dictionary = c[3]
		var ok := true
		for s in LocalInput.SEATS:
			var b := LocalInput.read_slot(s)
			got.append(b)
			if b != int(want.get(s, 0)): ok = false
		(c[2] as Callable).call()
		_check(ok, "%s -> %s" % [c[0], str(got)])
	var after := true
	for s in LocalInput.SEATS: if LocalInput.read_slot(s) != 0: after = false
	_check(after, "all released: nobody's input is held")
	# saved and loaded again (and the reset puts back one player only)
	GameConfig.save_settings()
	var p3: Array = LocalInput.pads[2].duplicate()
	var p4sp: Array = LocalInput.pad_sp[3].duplicate()
	var k1: Array = LocalInput.kb[0].duplicate()
	LocalInput.reset_defaults()
	GameConfig._load_settings_file()
	_check(LocalInput.pads[2] == p3 and LocalInput.pad_sp[3] == p4sp and LocalInput.kb[0] == k1 and LocalInput.kb_special[0][0] == KEY_J and LocalInput.kb[1][4] == KEY_KP_7, "saved and loaded: every player's bindings")
	LocalInput.reset_seat(2)
	_check(LocalInput.pads[2] == LocalInput.PAD and LocalInput.pad_sp[3] == p4sp and LocalInput.kb[0] == k1, "Reset P3: only P3's pad set")
	LocalInput.reset_seat(0)
	_check(LocalInput.kb[0] == LocalInput.KB[0] and LocalInput.kb_special[0] == LocalInput.KB_SPECIAL[0] and LocalInput.kb[1][4] == KEY_KP_7, "Reset P1: keyboard 1 back, keyboard 2 kept")

	# ---------------------------------------------------------------- 4. a pad unplugged mid-fight
	print("4. a pad unplugged in a fight")
	GameConfig.args = PackedStringArray(["--local", "--p1=0", "--p2=1", "--p3=2", "--p4=3", "--stage=0"])
	change_scene_to_file("res://view/main.tscn")
	var main: Node = null
	for i in 600:
		await process_frame
		main = current_scene
		if main != null and main.get("state") != null and main.state != null: break
	await _frames(5)
	if main == null or main.state == null:
		_check(false, "the fight started")
	else:
		_check(LocalInput.seat_pad[2] == 0 and LocalInput.seat_pad[3] == 2 and LocalInput.seat_kb[1] == 1, "the fight keeps the select screen's seats")
		if main.pause_menu != null: main._toggle_pause()
		LocalInput.test_pads.erase(0)
		main._on_joy_connection(0, false)
		await _frames(2)
		_check(LocalInput.seat_lost[2] and LocalInput.read_slot(2) == 0, "pad 0 unplugged: P3 waits for a pad, reads nothing")
		_check(main.pause_menu != null, "the fight paused")
		var note: String = main.input_notice.text if main.input_notice != null else ""
		_check(main.input_notice_layer != null and main.input_notice_layer.visible and note.contains("P3's controller disconnected"), "notice: \"%s\"" % note)
		LocalInput.test_pads[5] = XBOX
		await _tap_btn(5, JOY_BUTTON_X)
		_check(LocalInput.seat_pad[2] == 5 and not LocalInput.seat_lost[2], "a button on spare pad 5: it plays P3 now")
		note = main.input_notice.text if main.input_notice != null else ""
		_check(note.contains("P3's controller is back"), "notice: \"%s\"" % note)
		if main.pause_menu != null: main._toggle_pause()
		await _frames(2)
		main.state.round_over = 1   # (the KO / round-over beat: no pausing then)
		LocalInput.test_pads.erase(2)
		main._on_joy_connection(2, false)
		await _frames(2)
		_check(main.pause_menu == null and main.lost_pause_pending, "unplugged during the round-over beat: no pause yet")
		main.state.round_over = 0
		await _frames(3)
		_check(main.pause_menu != null and not main.lost_pause_pending, "pauses once the fight runs again")
	LocalInput.test_pads = {}
	for sfx in ["", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS) + sfx)   # (SaveFile keeps a .bak)
	print("INPUT SEATS TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
