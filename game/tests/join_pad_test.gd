extends SceneTree
## Joining online with only a pad, headless:
##  1. join codes (view/join_code.gd): every IPv4 address + port round-trips, typos are caught, O / I / L / lower case
##     still read; the JOIN box's checks (address or code, friendly reason when it's neither); PASTE picks the address
##     or code out of a message;
##  2. the on-screen keyboard (view/pad_keyboard.gd): D-pad / stick move, A types, B deletes (and cancels when empty),
##     Y space, Start done, Back cancel, keyboard typing, the digits layout, wrap-around, max length;
##  3. the ONLINE screen: a pad's A on the JOIN box opens the keyboard, Start joins (GameConfig.args gets --join=),
##     a bad address shows a reason and doesn't join, RECENT hosts are saved / shown / join in one press;
##  5. (below) the screens that open right after a fight drop presses for main.gd's CONFIRM_GRACE, and a held key's
##     repeats after it: mashing A (Jump) at the end of a fight can't pick REMATCH / MAIN MENU.
##  4. the host's lobby with a pad: every button can be reached with the D-pad (stage < >, fighter < >, READY,
##     START NOW, LEAVE, each COPY), A presses it, B un-readies; a join code is shown for each address.
## Settings go to a scratch file, never the player's own.
## usage: godot --headless --path . -s tests/join_pad_test.gd
var fails := 0

func _initialize() -> void:
	_run()

func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok: fails += 1

func _btn(b: int, dev := 0) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = dev
	e.button_index = b
	e.pressed = true
	e.pressure = 1.0
	return e

func _keyev(k: int, uni := 0) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = uni
	e.pressed = true
	return e

## A real pad press and release through Input (reaches _input / the GUI like a player's).
func _tap(b: int) -> void:
	Input.parse_input_event(_btn(b))
	Input.flush_buffered_events()
	await process_frame
	var up := _btn(b)
	up.pressed = false
	up.pressure = 0.0
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await process_frame
	OS.delay_msec(LocalInput.DUP_MS + 10)   # (twin-pad filter: the same button again only counts after DUP_MS)

func _frames(n: int) -> void:
	for i in n: await process_frame

func _run() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)   # (a -s script's window is 64 x 64: the D-pad's focus search needs the real layout)
	GameConfig.SETTINGS = "user://join_pad_test.cfg"
	for sfx in ["", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS) + sfx)   # (SaveFile keeps a .bak)
	GameConfig.load_settings()
	GameConfig.recent_hosts = []
	_codes()
	await _keyboard()
	await _online_screen()
	await _lobby()
	await _after_fight_grace()
	print("JOIN PAD TEST: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAIL", fails])
	for sfx in ["", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS) + sfx)   # (SaveFile keeps a .bak)
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- 1. join codes
func _codes() -> void:
	print("1. join codes")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	var lens_ok := true
	var samples: Array = []
	for i in 3000:
		var ip := "%d.%d.%d.%d" % [rng.randi() % 256, rng.randi() % 256, rng.randi() % 256, rng.randi() % 256]
		if i < 4: ip = ["0.0.0.0", "255.255.255.255", "127.0.0.1", "192.168.1.20"][i]
		var p := 7777 if i % 2 == 0 else rng.randi_range(1024, 65535)
		if p == 7777 and i % 2 == 1: p = 7778
		var c := JoinCode.encode(ip, p)
		if c.length() != (9 if p == 7777 else 13): lens_ok = false
		var d := JoinCode.decode(c)
		if not d["ok"] or d["host"] != ip or int(d["port"]) != p: bad += 1
		if i < 400: samples.append(c)
	_check(bad == 0, "3000 addresses + ports round-trip (%d wrong)" % bad)
	_check(lens_ok, "8 characters (XXXX-XXXX) on port 7777, 11 (XXXX-XXXX-XXX) on another port")
	var c0 := JoinCode.encode("203.0.113.7")
	print("    203.0.113.7:7777 -> %s   203.0.113.8:7777 -> %s   203.0.113.7:7000 -> %s" % [c0, JoinCode.encode("203.0.113.8"), JoinCode.encode("203.0.113.7", 7000)])
	var sloppy := c0.to_lower().replace("-", " ").replace("0", "o").replace("1", "l")
	_check(JoinCode.decode(sloppy)["ok"] and JoinCode.decode(sloppy)["host"] == "203.0.113.7", "lower case, spaces, O for 0, L for 1 still read (%s)" % sloppy)
	# every single-character typo of 400 codes
	var tried := 0
	var slipped := 0
	for c in samples:
		var raw := JoinCode.normalize(c)
		for pos in raw.length():
			for ch in JoinCode.ALPHABET:
				if ch == raw[pos]: continue
				var t := raw.substr(0, pos) + ch + raw.substr(pos + 1)
				tried += 1
				if JoinCode.decode(t)["ok"]: slipped += 1
	_check(float(slipped) / tried < 0.01, "single-character typos caught: %d of %d slip by (%.2f%%)" % [slipped, tried, 100.0 * slipped / tried])
	_check(JoinCode.encode("::1") == "" and JoinCode.encode("example.com") == "" and JoinCode.encode("1.2.3.4", 80) == "", "no code for IPv6, host names, ports under 1024")
	# the JOIN box
	var cases := [
		["", false, "", 0], ["203.0.113", false, "", 0], ["1.2.3.4.5", false, "", 0], ["300.1.1.1", false, "", 0], ["bad host!", false, "", 0],
		["1.2.3.4", true, "1.2.3.4", 7777], ["1.2.3.4:7001", true, "1.2.3.4", 7001], [" http://127.0.0.1:7000/ ", true, "127.0.0.1", 7000],
		["[::1]:7002", true, "::1", 7002], ["localhost", true, "localhost", 7777], ["gamingpc", true, "gamingpc", 7777],
		["my-pc.lan:7003", true, "my-pc.lan", 7003], [c0, true, "203.0.113.7", 7777], [c0.to_lower(), true, "203.0.113.7", 7777],
		[JoinCode.encode("10.0.0.5", 7010), true, "10.0.0.5", 7010], ["K7PQ-3XZ9", JoinCode.decode("K7PQ-3XZ9")["ok"], "", 0],
	]
	var all_ok := true
	for cs in cases:
		var r := JoinCode.resolve(str(cs[0]))
		var good: bool = r["ok"] == cs[1] and (not r["ok"] or (r["host"] == cs[2] and int(r["port"]) == cs[3])) and (r["ok"] or str(r["why"]) != "")
		if not good:
			all_ok = false
			print("    wrong: %s -> %s" % [cs[0], r])
	_check(all_ok, "the JOIN box takes addresses, host names and codes; refuses the rest with a reason")
	var typo := c0.substr(0, 3) + ("Z" if c0[3] != "Z" else "Y") + c0.substr(4)
	var rt := JoinCode.resolve(typo)
	_check(not rt["ok"] and rt["code"] and str(rt["why"]).contains("join code"), "a typo in a code says so: \"%s\"" % rt["why"])
	_check(JoinCode.resolve("203.0.113")["why"].contains("isn't an address"), "a broken address says what an address looks like")
	_check(JoinCode.from_paste("Join me! 203.0.113.7:7777 (code %s)" % c0) == c0, "PASTE picks the code out of a message")
	_check(JoinCode.from_paste("come play at 203.0.113.7:7001, thx") == "203.0.113.7:7001", "PASTE picks an address out of a message")
	_check(JoinCode.from_paste("  1.2.3.4  ") == "1.2.3.4", "PASTE of a bare address keeps it")
	_check(JoinCode.canonical(c0.to_lower()) == c0 and JoinCode.canonical("http://1.2.3.4/") == "1.2.3.4:7777" and JoinCode.canonical("[::1]:7002") == "[::1]:7002", "RECENT keeps a tidy form (codes upper case, addresses host:port)")

# ---------------------------------------------------------------- 2. the on-screen keyboard
func _keyboard() -> void:
	print("2. on-screen keyboard")
	var holder := Control.new()
	root.add_child(holder)
	var ed := LineEdit.new()
	ed.set_meta("pad_kb", "address")
	ed.text = "old"
	holder.add_child(ed)
	var submitted: Array = []
	ed.text_submitted.connect(func(t: String): submitted.append(t))
	var kb := PadKeyboard.open(ed, 0)
	await process_frame
	_check(PadKeyboard.is_open(self) and kb.text == "old", "opens with the box's text")
	kb.text = ""
	kb._refresh()
	# cursor starts on "1" (row 0); K is row 2, 8th key
	for e in [_btn(JOY_BUTTON_DPAD_DOWN), _btn(JOY_BUTTON_DPAD_DOWN)]: kb.handle(e)
	for i in 7: kb.handle(_btn(JOY_BUTTON_DPAD_RIGHT))
	kb.handle(_btn(JOY_BUTTON_A))
	_check(kb.text == "K", "D-pad to K, A types it")
	kb.handle(_btn(JOY_BUTTON_DPAD_UP))
	kb.handle(_btn(JOY_BUTTON_DPAD_UP))
	kb.handle(_btn(JOY_BUTTON_DPAD_LEFT))
	kb.handle(_btn(JOY_BUTTON_A))
	_check(kb.text == "K7", "up to the number row, left, A: K7")
	var m := InputEventJoypadMotion.new()
	m.axis = JOY_AXIS_LEFT_X
	m.axis_value = 1.0
	kb.handle(m)
	kb.handle(m)   # (held: still one step)
	m = m.duplicate()
	m.axis_value = 0.0
	kb.handle(m)
	kb.handle(_btn(JOY_BUTTON_A))
	_check(kb.text == "K78", "the stick moves one key per push")
	kb.handle(_btn(JOY_BUTTON_B))
	_check(kb.text == "K7", "B deletes")
	# wrap: left from the first key of a row goes to its last; up from the top row to the bottom row
	kb.cur = Vector2i(0, 0)
	kb.handle(_btn(JOY_BUTTON_DPAD_LEFT))
	_check(kb.cur == Vector2i(0, 9), "left from the row's first key wraps to its last")
	kb.cur = Vector2i(0, 0)
	kb.handle(_btn(JOY_BUTTON_DPAD_UP))
	_check(kb.cur.x == 4 and str(kb.rows[4][kb.cur.y][0]) == "@clear", "up from the top row: the bottom row's key below the same spot")
	kb.cur = Vector2i(3, 9)
	kb.handle(_btn(JOY_BUTTON_DPAD_DOWN))
	_check(str(kb.rows[kb.cur.x][kb.cur.y][0]) == "@ok", "down from the last letter column: DONE")
	# keyboard typing still works in it
	for k in [[KEY_P, "p".unicode_at(0)], [KEY_Q, "q".unicode_at(0)], [KEY_SPACE, 32], [KEY_PERIOD, ".".unicode_at(0)]]: kb.handle(_keyev(k[0], k[1]))
	kb.handle(_keyev(KEY_BACKSPACE))
	_check(kb.text == "K7pq", "real keys type too (no spaces in an address), Backspace deletes")
	kb.handle(_btn(JOY_BUTTON_START))
	await process_frame
	_check(ed.text == "K7pq" and submitted == ["K7pq"] and not PadKeyboard.is_open(self), "Start: done, the box gets the text and is submitted")
	# B on an empty box cancels; Back cancels too, leaving the box as it was
	kb = PadKeyboard.open(ed, 0)
	await process_frame
	for i in 4: kb.handle(_btn(JOY_BUTTON_B))
	_check(kb.text == "" and ed.text == "K7pq", "B down to empty")
	kb.handle(_btn(JOY_BUTTON_B))
	await process_frame
	_check(not PadKeyboard.is_open(self) and ed.text == "K7pq" and submitted.size() == 1, "B on an empty box: cancel, the box keeps its text")
	kb = PadKeyboard.open(ed, 0)
	await process_frame
	kb.handle(_btn(JOY_BUTTON_A))
	kb.handle(_btn(JOY_BUTTON_BACK))
	await process_frame
	_check(not PadKeyboard.is_open(self) and ed.text == "K7pq", "Back: cancel")
	# a name: Y types a space, a / A lower case, max length
	var nm := LineEdit.new()
	nm.max_length = 5
	holder.add_child(nm)
	kb = PadKeyboard.open(nm, 0)
	await process_frame
	kb.cur = Vector2i(2, 0)
	kb.handle(_btn(JOY_BUTTON_A))
	kb.handle(_btn(JOY_BUTTON_Y))
	kb.cur = Vector2i(4, 0)
	kb.handle(_btn(JOY_BUTTON_A))   # (a / A)
	kb.cur = Vector2i(1, 2)
	kb.handle(_btn(JOY_BUTTON_A))
	kb.handle(_btn(JOY_BUTTON_A))
	kb.handle(_btn(JOY_BUTTON_A))
	kb.handle(_btn(JOY_BUTTON_A))
	_check(kb.text == "A eee", "names: Y space, a / A for lower case, max length 5 (got \"%s\")" % kb.text)
	kb.handle(_btn(JOY_BUTTON_START))
	await process_frame
	# digits: letters don't go in
	var pt := LineEdit.new()
	pt.set_meta("pad_kb", "digits")
	holder.add_child(pt)
	kb = PadKeyboard.open(pt, 0)
	await process_frame
	kb.handle(_keyev(KEY_A, "a".unicode_at(0)))
	kb.handle(_keyev(KEY_7, "7".unicode_at(0)))
	kb.cur = Vector2i(0, 0)
	kb.handle(_btn(JOY_BUTTON_A))
	kb.handle(_btn(JOY_BUTTON_DPAD_DOWN))
	kb.handle(_btn(JOY_BUTTON_DPAD_DOWN))
	_check(str(kb.rows[kb.cur.x][kb.cur.y][0]) == "@del", "digits layout: down twice from 1 is DELETE")
	kb.handle(_keyev(KEY_ENTER))
	await process_frame
	_check(pt.text == "71", "digits layout: only numbers, Enter is done (got \"%s\")" % pt.text)
	holder.queue_free()
	await process_frame

# ---------------------------------------------------------------- 3. the ONLINE screen
func _online_screen() -> void:
	print("3. the ONLINE screen")
	load("res://view/menu.gd").set("attract_done", true)
	GameConfig.recent_hosts = []
	change_scene_to_file("res://view/menu.tscn")
	await _frames(8)
	var menu: Node = current_scene
	if menu.attract != null: menu._close_attract()
	menu.mode = "online"
	menu._show_online()
	await _frames(3)
	var ip: LineEdit = menu.ip_edit
	_check(menu.layer.find_children("*", "Label", true, false).filter(func(l): return l.text == "RECENT").is_empty(), "no RECENT row before anyone joined")
	ip.text = ""
	ip.grab_focus()
	await process_frame
	await _tap(JOY_BUTTON_A)
	_check(PadKeyboard.is_open(self), "A on the JOIN box opens the on-screen keyboard")
	var kb: PadKeyboard = null
	for c in root.get_children():
		if c is PadKeyboard: kb = c
	# a bad address first: "1." then Start
	if kb != null:
		kb.cur = Vector2i(0, 0)
		kb.handle(_btn(JOY_BUTTON_A))
		kb.cur = Vector2i(3, 7)   # "."
		kb.handle(_btn(JOY_BUTTON_A))
	GameConfig.args = PackedStringArray()
	await _tap(JOY_BUTTON_START)
	await _frames(2)
	_check(not PadKeyboard.is_open(self) and ip.text == "1." and GameConfig.args.is_empty(), "Start with a bad address: no join")
	_check(menu.join_err.visible and menu.join_err.text.contains("isn't an address"), "... and a reason under the box: \"%s\"" % menu.join_err.text)
	_check(menu.get_viewport().gui_get_focus_owner() == ip, "... and the box has the focus again")
	# PASTE a message with a code in it
	var code := JoinCode.encode("127.0.0.1", 7790)
	var pasted := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if pasted: DisplayServer.clipboard_set("join me: %s" % code)
	if pasted:
		var pb: Button = menu.layer.find_children("*", "Button", true, false).filter(func(b): return b.text == "PASTE")[0]
		pb.pressed.emit()
		await process_frame
		_check(ip.text == code and not menu.join_err.visible and menu.get_viewport().gui_get_focus_owner() == menu.join_btn, "PASTE: the code from the message, JOIN focused")
	else:
		print("    (no clipboard headless: PASTE skipped)")
		ip.text = code
		menu.join_btn.grab_focus()
	await _frames(2)
	await _tap(JOY_BUTTON_A)   # A on JOIN
	_check(Array(GameConfig.args).has("--join=%s" % code), "A on JOIN: joins with the code (args %s)" % [GameConfig.args])
	_check(GameConfig.last_ip == code, "the box remembers it for next time")
	# RECENT: the session saves it once connected; the next ONLINE screen shows it, one press joins
	GameConfig.remember_host(JoinCode.canonical(code), "")
	GameConfig.remember_host("127.0.0.1:7791", "Wei")
	GameConfig.remember_host(JoinCode.canonical(code), "Anna")
	_check(GameConfig.recent_hosts == [[code, "Anna"], ["127.0.0.1:7791", "Wei"]], "RECENT: newest first, no repeats, the host's name kept (%s)" % [GameConfig.recent_hosts])
	var cf := ConfigFile.new()
	cf.load(GameConfig.SETTINGS)
	_check(cf.get_value("online", "recent", []) == GameConfig.recent_hosts, "RECENT is saved in the settings")
	for i in 6: GameConfig.remember_host("10.0.0.%d:7777" % i, "")
	_check(GameConfig.recent_hosts.size() == GameConfig.RECENT_MAX, "RECENT keeps the last %d" % GameConfig.RECENT_MAX)
	GameConfig.recent_hosts = [[code, "Anna"], ["127.0.0.1:7791", "Wei"]]
	GameConfig.args = PackedStringArray()
	await _frames(30)   # (JOIN went on to the fight scene: back to the menu)
	change_scene_to_file("res://view/menu.tscn")
	await _frames(8)
	menu = current_scene
	menu.mode = "online"
	menu._show_online()
	await _frames(2)
	var rec: Array = menu.layer.find_children("*", "Button", true, false).filter(func(b): return (b as Button).text.contains("Wei"))
	_check(rec.size() == 1, "the ONLINE screen lists RECENT hosts")
	if rec.size() == 1:
		(rec[0] as Button).grab_focus()
		await process_frame
		await _tap(JOY_BUTTON_A)
		_check(Array(GameConfig.args).has("--join=127.0.0.1:7791"), "one press on a RECENT host joins it")
	await _frames(30)

# ---------------------------------------------------------------- 4. the lobby
func _lobby() -> void:
	print("4. the lobby with a pad")
	var port := 7400 + randi() % 400
	# (P1 plays on keyboard 1 here, as after a character select done on the keyboard: a pad that isn't P1's must
	# still work the lobby)
	GameConfig.args = PackedStringArray(["--host", "--players=2", "--bot", "--port=%d" % port, "--char=0", "--stage=1"])
	change_scene_to_file("res://view/main.tscn")
	await _frames(40)
	var main: Node = current_scene
	var net: Node = main.get("net")
	_check(net != null and net.lobby_layer.visible, "hosting: the lobby is up")
	if net == null: return
	# the invite rows: address, COPY, join code, COPY
	net.upnp_state = "ok"
	net.upnp_ext = "203.0.113.7"
	net.invite_key = ""
	net._show_lobby()
	await _frames(2)
	var shown_code := false
	for l in net.invite_grid.find_children("*", "Label", true, false):
		if (l as Label).text == JoinCode.encode("203.0.113.7", port): shown_code = true
	_check(shown_code, "the lobby shows the Internet address's join code (%s)" % JoinCode.encode("203.0.113.7", port))
	var want: Array = []
	for b in net.lobby_layer.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and not (b as Button).disabled: want.append(b)
	var seen := {}
	var vp: Viewport = main.get_viewport()
	var f0: Control = vp.gui_get_focus_owner()
	_check(f0 == net.ready_btn, "READY has the focus when the lobby opens")
	if f0 != null: seen[f0] = true
	# the D-pad's focus moves from READY (the focus search the GUI does for each direction), every button reached?
	var todo: Array = [f0]
	while not todo.is_empty():
		var c: Control = todo.pop_back()
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var nb: Control = c.find_valid_focus_neighbor(side)
			if nb != null and not seen.has(nb):
				seen[nb] = true
				todo.append(nb)
	var missed: Array = []
	for b in want:
		if not seen.has(b): missed.append("%s(%s)" % [(b as Button).text, (b as Button).get_parent().name])
	_check(missed.is_empty(), "D-pad reaches every lobby button from READY (%d buttons; missed: %s)" % [want.size(), ", ".join(missed)])
	# and real D-pad presses move the focus
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	var f1: Control = vp.gui_get_focus_owner()
	await _tap(JOY_BUTTON_DPAD_UP)
	var f2: Control = vp.gui_get_focus_owner()
	_check(f1 != f0 and f1 is Button and f2 != f1 and f2 is Button, "D-pad presses move the focus (%s, then %s)" % [(f1 as Button).text if f1 is Button else "-", (f2 as Button).text if f2 is Button else "-"])
	# A on stage > / fighter > / READY; B un-readies
	var st0: int = net.lobby_stage
	net.stage_btns[1].grab_focus()
	await process_frame
	await _tap(JOY_BUTTON_A)
	_check(net.lobby_stage != st0, "A on the stage's > changes the stage (%d -> %d)" % [st0, net.lobby_stage])
	# A on MODE (host only): the next way to win a round, and the rules sent to everyone carry it
	var m0: int = GameConfig.vs_mode()
	net.mode_btn.grab_focus()
	await process_frame
	await _tap(JOY_BUTTON_A)
	await process_frame
	var r_now: Array = net._rules_now()
	_check(net.mode_btn.is_visible_in_tree() and GameConfig.vs_mode() == (m0 + 1) % GameConfig.VS_MODE_NAMES.size() and int(r_now[9]) == GameConfig.rules_party and net.mode_btn.text.contains(tr(str(GameConfig.VS_MODE_NAMES[GameConfig.vs_mode()]))),
		"A on MODE changes the mode (%s), sent with the rules %s" % [net.mode_btn.text, str(r_now)])
	GameConfig.set_vs_mode(m0)
	var ch0: int = net.my_char
	var fb: Array = net.fighter_box.get_children().filter(func(c): return c is Button)
	(fb[1] as Button).grab_focus()
	await process_frame
	await _tap(JOY_BUTTON_A)
	_check(net.my_char != ch0, "A on the fighter's > changes your fighter")
	net.ready_btn.grab_focus()
	await process_frame
	net._set_ready(false)
	await _tap(JOY_BUTTON_A)
	_check(net.my_ready, "A on READY: ready")
	await _tap(JOY_BUTTON_B)
	_check(not net.my_ready, "B: not ready any more")
	await _tap(JOY_BUTTON_B)
	_check(vp.gui_get_focus_owner() == net.leave_btn, "B again: the focus goes to LEAVE")
	vp.gui_release_focus()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check(vp.gui_get_focus_owner() == net.ready_btn, "nothing focused: a direction puts it back on READY")
	var copies: Array = net.invite_grid.find_children("*", "Button", true, false)
	if not copies.is_empty():
		(copies[1] as Button).grab_focus()
		await process_frame
		net.upnp_ext = "203.0.113.9"   # (the invite rows are rebuilt)
		net._show_lobby()
		await _frames(2)
		var f: Control = vp.gui_get_focus_owner()
		_check(f != null and f is Button and net.invite_grid.is_ancestor_of(f), "a COPY button rebuilt under the pad's focus: the focus stays on COPY")
	net.multiplayer.multiplayer_peer = null
	GameConfig.args = PackedStringArray()


# ---------------------------------------------------------------- 5. after a fight: no accidental presses
func _after_fight_grace() -> void:
	print("5. after-fight grace")
	GameConfig.args = PackedStringArray(["--local", "--solo", "--p1=0", "--stage=0"])
	change_scene_to_file("res://view/main.tscn")
	await _frames(30)
	var main: Node = current_scene
	LocalInput.test_pads = {0: ["Xbox Wireless Controller", "030000005e040000e002000000007801"]}
	LocalInput.claim_pad(0, 0)   # (P1 plays on pad 0, as after a character select done on it)
	var layer := CanvasLayer.new()
	layer.layer = 30
	main.add_child(layer)
	var b := Button.new()
	b.text = "REMATCH"
	b.position = Vector2(800, 500)
	b.size = Vector2(300, 80)
	layer.add_child(b)
	var presses := [0]
	b.pressed.connect(func(): presses[0] += 1)
	b.grab_focus()
	await process_frame
	main._guard_confirm()   # (what the after-match menu, CONTINUE?, the route choice and the Adventure's result do)
	main.match_menu_at = main.t
	await _tap(JOY_BUTTON_A)
	Input.parse_input_event(_keyev(KEY_ENTER))
	Input.flush_buffered_events()
	await process_frame
	var up := _keyev(KEY_ENTER)
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await process_frame
	_check(presses[0] == 0, "inside the grace: pad A and Enter press nothing")
	OS.delay_msec(int(main.CONFIRM_GRACE * 1000.0) + 50)
	var held := _keyev(KEY_ENTER)
	held.echo = true   # (Enter held down through the grace: only its repeats arrive)
	Input.parse_input_event(held)
	Input.flush_buffered_events()
	await process_frame
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await process_frame
	_check(presses[0] == 0, "after it: a held key's repeats press nothing")
	await _tap(JOY_BUTTON_A)
	_check(presses[0] == 1, "after it: a fresh pad A press works")
	main._guard_confirm()
	await _tap(JOY_BUTTON_A)
	_check(presses[0] == 1, "P1's own pad inside a new grace: nothing")
	main.match_menu_at = -1.0
	LocalInput.release(0)
	LocalInput.test_pads = {}
	GameConfig.args = PackedStringArray()
