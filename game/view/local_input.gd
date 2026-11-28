## Reads keyboards / gamepads into the sim's one-byte input format.
class_name LocalInput

## Keyboard schemes: [up, down, left, right, attack, discard, jump, action]
const KB := [
	[KEY_W, KEY_S, KEY_A, KEY_D, KEY_J, KEY_K, KEY_SPACE, KEY_L],
	[KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_KP_1, KEY_KP_2, KEY_KP_0, KEY_KP_3],
]
const BITS := [D.IN_UP, D.IN_DOWN, D.IN_LEFT, D.IN_RIGHT, D.IN_ATTACK, D.IN_DISCARD, D.IN_JUMP, D.IN_ACTION]
const ACTION_NAMES := ["Up", "Down", "Left", "Right", "Attack", "Discard", "Jump", "Action"]
## One-key shortcuts for the two specials / Power Fusions, per keyboard scheme: [Attack+Jump, Action+Jump]
const KB_SPECIAL := [[KEY_U, KEY_I], [KEY_KP_4, KEY_KP_5]]
## Keyboard 2's layouts (Options > Controls > KEYBOARD P2): the numpad one, and one for laptops without a numpad
## (arrows to move, the punctuation keys above them for the buttons; nothing P1's WASD / J K L / U I / Space uses).
## [name, keys (as KB), special shortcuts (as KB_SPECIAL), a short description]
const KB2_PRESETS := [
	["NUMPAD", [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_KP_1, KEY_KP_2, KEY_KP_0, KEY_KP_3], [KEY_KP_4, KEY_KP_5],
		"Arrows move, Numpad 1 attack, 0 jump, 3 action, 2 drop"],
	["LAPTOP", [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_PERIOD, KEY_SEMICOLON, KEY_SLASH, KEY_COMMA], [KEY_APOSTROPHE, KEY_BRACKETRIGHT],
		"Arrows move, . attack, / jump, , action, ; drop, ' and ] specials"],
]
## Pad buttons for Attack, Discard, Jump, Action (default for every seat; movement is always the stick / D-pad).
const PAD := [JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_A, JOY_BUTTON_B]
## Pad buttons for the two special shortcuts [Attack+Jump, Action+Jump] (default for every seat).
const PAD_SP := [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
const SEATS := 4
## Pad buttons a player can't bind (Start pauses, the D-pad moves, Back swaps seats on the select screen).
const PAD_RESERVED := [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_GUIDE, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

# The bindings in use (remappable from Controls; saved by GameConfig). One pad set per seat.
static var kb: Array = [KB[0].duplicate(), KB[1].duplicate()]
static var kb_special: Array = [KB_SPECIAL[0].duplicate(), KB_SPECIAL[1].duplicate()]
static var kb2_preset := 0   # KB2_PRESETS index keyboard 2 was last set to (saved)
static var pads: Array = [PAD.duplicate(), PAD.duplicate(), PAD.duplicate(), PAD.duplicate()]
static var pad_sp: Array = [PAD_SP.duplicate(), PAD_SP.duplicate(), PAD_SP.duplicate(), PAD_SP.duplicate()]

static func reset_defaults() -> void:
	kb = [KB[0].duplicate(), KB[1].duplicate()]
	kb_special = [KB_SPECIAL[0].duplicate(), KB_SPECIAL[1].duplicate()]
	kb2_preset = 0
	pads = [PAD.duplicate(), PAD.duplicate(), PAD.duplicate(), PAD.duplicate()]
	pad_sp = [PAD_SP.duplicate(), PAD_SP.duplicate(), PAD_SP.duplicate(), PAD_SP.duplicate()]

## The keyboard layout a player's Controls page edits: P1 keyboard 1 (WASD), P2 keyboard 2 (arrows; it plays
## whichever seat it joins), P3 / P4 none (-1: pads only).
static func page_kb(seat: int) -> int:
	return seat if seat == 0 or seat == 1 else -1

## One player's defaults back (Options > Controls "Reset P2"): their pad buttons and shortcuts, and the keyboard
## layout their page edits (keyboard 2 back to its current preset's keys).
static func reset_seat(seat: int) -> void:
	if seat < 0 or seat >= SEATS: return
	pads[seat] = PAD.duplicate()
	pad_sp[seat] = PAD_SP.duplicate()
	var sc := page_kb(seat)
	if sc == 0:
		kb[0] = KB[0].duplicate()
		kb_special[0] = KB_SPECIAL[0].duplicate()
	elif sc == 1:
		apply_kb2_preset(kb2_preset)

## Bind keyboard layout `sc`'s key for `slot` (0-7 as KB, 8-9 the special shortcuts). A key already used in this
## layout swaps places with the old one. Refused (false) if the other keyboard layout uses it (one key, two players)
## or it's Esc (pause / cancel).
static func bind_key(sc: int, slot: int, k: int) -> bool:
	if sc < 0 or sc >= kb.size() or slot < 0 or slot >= 10 or k == 0 or k == KEY_ESCAPE: return false
	if key_owner(k) >= 0 and key_owner(k) != sc: return false
	var keys: Array = kb[sc]
	var sp: Array = kb_special[sc]
	var old: int = int(keys[slot]) if slot < 8 else int(sp[slot - 8])
	var j := keys.find(k)
	if j >= 0: keys[j] = old
	var j2 := sp.find(k)
	if j2 >= 0: sp[j2] = old
	if slot < 8: keys[slot] = k
	else: sp[slot - 8] = k
	return true

## Which keyboard layout uses key k (its keys or its special shortcuts), or -1.
static func key_owner(k: int) -> int:
	for sc in kb.size():
		if k in kb[sc] or k in kb_special[sc]: return sc
	return -1

## Bind a seat's pad button for `slot` (0-3 Attack / Discard / Jump / Action, 4-5 the special shortcuts). A button
## already used in this seat's set swaps places. Refused for Start, Back, Guide and the D-pad.
static func bind_pad(seat: int, slot: int, b: int) -> bool:
	if seat < 0 or seat >= SEATS or slot < 0 or slot >= 6 or b < 0 or b in PAD_RESERVED: return false
	var ps: Array = pads[seat]
	var sp: Array = pad_sp[seat]
	var old: int = int(ps[slot]) if slot < 4 else int(sp[slot - 4])
	var j := ps.find(b)
	if j >= 0: ps[j] = old
	var j2 := sp.find(b)
	if j2 >= 0: sp[j2] = old
	if slot < 4: ps[slot] = b
	else: sp[slot - 4] = b
	return true

## Keyboard 2 takes one of KB2_PRESETS (its keys and special shortcuts). Saved by the caller (GameConfig.save_settings).
static func apply_kb2_preset(i: int) -> void:
	kb2_preset = clampi(i, 0, KB2_PRESETS.size() - 1)
	kb[1] = (KB2_PRESETS[kb2_preset][1] as Array).duplicate()
	kb_special[1] = (KB2_PRESETS[kb2_preset][2] as Array).duplicate()

## How a keyboard scheme's player joins / confirms on the select screen ("Numpad Enter", or its Attack key).
static func kb_join_label(scheme: int) -> String:
	if scheme == 1 and kb2_preset == 0: return "Numpad Enter"
	return key_name(int(kb[scheme][4]))

## The pad buttons [Attack, Discard, Jump, Action] for a seat (the defaults for -1 / no seat).
static func pad_set(seat: int) -> Array:
	if seat < 0 or seat >= SEATS: return PAD
	return pads[seat]

## A seat's special-shortcut pad buttons [Attack+Jump, Action+Jump] (the defaults for -1 / no seat).
static func pad_sp_set(seat: int) -> Array:
	if seat < 0 or seat >= SEATS: return PAD_SP
	return pad_sp[seat]

static func key_name(k: int) -> String:
	return OS.get_keycode_string(k) if k != 0 else "-"

# ---------------------------------------------------------------- seats and devices
# Who plays which seat. Keyboard layout 0 (WASD) is always seat 0 (P1). Keyboard layout 1 (arrows +
# numpad) and pads claim a seat on the character select (Start / A), or mid-fight with Start. Seat 0 can
# also have a pad of its own (the one that drove the menu, or the first pad when playing alone).
# Lives across scene changes (static), so the fight reads what the menu set up.
static var seat_kb: Array[int] = [0, -1, -1, -1]        # keyboard layout per seat, -1 none
static var seat_pad: Array[int] = [-1, -1, -1, -1]      # joypad device index per seat, -1 none
static var seat_guid: Array[String] = ["", "", "", ""]  # the claimed pad's GUID (kept while it's unplugged)
static var seat_pad_name: Array[String] = ["", "", "", ""]
static var seat_pad_idx: Array[int] = [-1, -1, -1, -1]  # index it had (tells two identical pads apart on reconnect)
static var seat_lost: Array[bool] = [false, false, false, false]   # its pad was unplugged
static var seat_on_pad: Array[bool] = [false, false, false, false] # last input came from a pad (button prompts)
static var seat_last_pad: Array[int] = [-1, -1, -1, -1]  # the pad that last moved this seat (its family names the buttons)
static var last_menu_pad := -1    # the pad that last pressed something in the menus (-1: keyboard / mouse)
const DUP_MS := 120               # presses this close together on two pads: one physical press seen twice
static var _recent: Array = []    # recent pad presses [device, button, msec, let_through]
static var _last_claim_ms := -100000

## The seat that claimed this pad, or -1 (claims only; see seat_of_pad for the one-player convenience).
static func claimed_seat(dev: int) -> int:
	if dev < 0: return -1
	for s in SEATS:
		if seat_pad[s] == dev: return s
	return -1

static func seat_of_kb(scheme: int) -> int:
	for s in SEATS:
		if seat_kb[s] == scheme: return s
	return -1

## Nobody but P1 has a device (one human here): P1 then also takes the first free pad.
static func solo() -> bool:
	for s in range(1, SEATS):
		if seat_kb[s] >= 0 or seat_pad[s] >= 0 or seat_guid[s] != "": return false
	return true

## Tests only (tests/input_seats_test.gd): pretend these pads are plugged in, device -> [name, guid]. Empty: the
## real ones. Headless Godot has no pads, and Input can't be told one was plugged in.
static var test_pads := {}

## The connected pads' device indices (Input.get_connected_joypads, or test_pads in the input test).
static func connected() -> Array:
	if not test_pads.is_empty(): return test_pads.keys()
	return Input.get_connected_joypads()

static func joy_guid(dev: int) -> String:
	if test_pads.has(dev): return String(test_pads[dev][1])
	return Input.get_joy_guid(dev)

static func joy_name(dev: int) -> String:
	if test_pads.has(dev): return String(test_pads[dev][0])
	return Input.get_joy_name(dev)

static func _first_free_pad() -> int:
	for d in connected():
		var dv: int = d
		if claimed_seat(dv) < 0: return dv
	return -1

## The seat a pad plays: its claim, or P1 for the first free pad while P1 plays alone and has no pad.
static func seat_of_pad(dev: int) -> int:
	var s := claimed_seat(dev)
	if s >= 0 or dev < 0: return s
	if solo() and seat_pad[0] < 0 and seat_guid[0] == "" and dev == _first_free_pad(): return 0
	return -1

## Vibrate the pad this seat plays on (its claim; P1 alone: the pad it has been playing on). weak / strong 0..1, seconds.
## Nothing when the seat is on the keyboard, has no pad, or rumble is off in Options. (main.gd _rumble_events)
static func rumble(seat: int, weak: float, strong: float, secs: float) -> void:
	if not GameConfig.rumble_on or seat < 0 or seat >= SEATS: return
	var dev: int = seat_pad[seat]
	if dev < 0 and seat == 0 and solo() and seat_on_pad[0]: dev = seat_last_pad[0]
	if dev < 0 or not dev in connected(): return
	if not seat_on_pad[seat] and seat_kb[seat] >= 0: return   # (playing on the keyboard right now)
	Input.start_joy_vibration(dev, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), secs)

## True if the seat has no device at all.
static func seat_free(seat: int) -> bool:
	return seat_kb[seat] < 0 and seat_pad[seat] < 0 and seat_guid[seat] == ""

static func _attach(seat: int, dev: int) -> void:
	seat_pad[seat] = dev
	seat_pad_idx[seat] = dev
	seat_guid[seat] = joy_guid(dev)
	seat_pad_name[seat] = joy_name(dev)
	seat_lost[seat] = false
	seat_last_pad[seat] = dev
	seat_on_pad[seat] = true

## Give a pad to a seat (seat 0 keeps the keyboard too). A pad plays one seat only: false if it has another.
static func claim_pad(seat: int, dev: int) -> bool:
	if seat < 0 or seat >= SEATS or dev < 0: return false
	var other := claimed_seat(dev)
	if other >= 0 and other != seat: return false
	_attach(seat, dev)
	_last_claim_ms = Time.get_ticks_msec()
	return true

static func claim_kb(seat: int, scheme: int) -> bool:
	if seat < 0 or seat >= SEATS: return false
	var other := seat_of_kb(scheme)
	if other >= 0 and other != seat: return false
	seat_kb[seat] = scheme
	seat_on_pad[seat] = false
	return true

## A pad claimed a seat a moment ago: a second claim now is the same press seen on a twin pad.
static func claim_recent() -> bool:
	return Time.get_ticks_msec() - _last_claim_ms < DUP_MS

## Free a seat (P1 keeps keyboard layout 0 and only loses its pad).
static func release(seat: int) -> void:
	if seat < 0 or seat >= SEATS: return
	seat_kb[seat] = 0 if seat == 0 else -1
	seat_pad[seat] = -1
	seat_guid[seat] = ""
	seat_pad_name[seat] = ""
	seat_pad_idx[seat] = -1
	seat_lost[seat] = false
	seat_on_pad[seat] = false
	seat_last_pad[seat] = -1

## Fight start: free the seats that aren't people (CPUs, the dummy). Launched from the command line
## (no menu), give people without a device the old fixed mapping: pad N plays seat N, keyboard 2 seat 2.
static func keep_seats(human: Array[bool], from_menu: bool) -> void:
	for s in range(1, SEATS):
		if s >= human.size() or not human[s]: release(s)
	if from_menu: return
	for s in mini(human.size(), SEATS):
		if not human[s]: continue
		if s == 1 and seat_of_kb(1) < 0 and seat_kb[1] < 0: seat_kb[1] = 1
		if seat_pad[s] < 0 and seat_guid[s] == "" and s in connected() and claimed_seat(s) < 0: _attach(s, s)

## Seats whose pad is unplugged.
static func lost_seats() -> Array[int]:
	var out: Array[int] = []
	for s in SEATS:
		if seat_lost[s]: out.append(s)
	return out

## Input.joy_connection_changed: unplugged -> that seat is marked lost (returns it); plugged in with
## the GUID of a lost seat's pad -> it goes straight back to that seat (returns it). Else -1.
static func on_joy_connection(dev: int, connected: bool) -> int:
	if not connected:
		for i in range(_recent.size() - 1, -1, -1):
			if int(_recent[i][0]) == dev: _recent.remove_at(i)
		var s := claimed_seat(dev)
		if s >= 0:
			seat_pad[s] = -1
			seat_lost[s] = true
		return s
	if claimed_seat(dev) >= 0: return -1
	var guid := joy_guid(dev)
	if guid == "": return -1
	for strict in [true, false]:   # the same index first (two identical pads), then any pad of that model
		for s in SEATS:
			if seat_lost[s] and seat_guid[s] == guid and (not strict or seat_pad_idx[s] == dev):
				_attach(s, dev)
				return s
	return -1

## While a seat's pad is unplugged, a press on a free pad takes that seat over. Returns it, or -1.
static func claim_lost(dev: int) -> int:
	if claimed_seat(dev) >= 0: return -1
	for s in SEATS:
		if seat_lost[s]:
			_attach(s, dev)
			_last_claim_ms = Time.get_ticks_msec()
			return s
	return -1

## P1 has been playing alone on "the first free pad": make that pad P1's for good (before someone
## else claims a seat and the one-player convenience ends).
static func lock_solo_pad() -> void:
	if not solo() or seat_pad[0] >= 0 or seat_guid[0] != "": return
	var dev := _first_free_pad()
	if dev >= 0: _attach(0, dev)

## Every pad press goes through here first (menu and fight _input). True: drop it, it's the same
## physical press seen on a second device (Steam Input / DS4Windows virtual twin of a pad). The first
## to arrive wins, except that a seat's own pad is never dropped for a free pad's copy.
static func filter_press(e: InputEvent) -> bool:
	if not (e is InputEventJoypadButton and e.pressed): return false
	var dev: int = e.device
	var btn: int = e.button_index
	var now := Time.get_ticks_msec()
	var mine := seat_of_pad(dev) >= 0
	var drop := false
	for i in range(_recent.size() - 1, -1, -1):
		var r: Array = _recent[i]
		var rm: int = r[2]
		if now - rm >= DUP_MS: break
		var rd: int = r[0]
		var rb: int = r[1]
		var passed: bool = r[3]
		if rd != dev and rb == btn and passed and (not mine or seat_of_pad(rd) >= 0):
			drop = true
			break
	_recent.append([dev, btn, now, not drop])
	if _recent.size() > 16: _recent.pop_front()
	return drop

## The seat of a pad (not `dev`) that pressed `btn` within DUP_MS of `ms`: dev's press was its twin.
## -1 if none. Free pads' claims wait DUP_MS, then ask this, so one press never claims two seats.
static func twin_seat(dev: int, btn: int, ms: int) -> int:
	for r in _recent:
		var rd: int = r[0]
		var rb: int = r[1]
		var rm: int = r[2]
		if rd != dev and rb == btn and absi(rm - ms) < DUP_MS:
			var s := seat_of_pad(rd)
			if s >= 0: return s
	return -1

## Menus: remember whether a pad or the keyboard / mouse pressed something last (that pad becomes P1's).
static func note_menu_event(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed: last_menu_pad = e.device
	elif (e is InputEventKey and e.pressed) or (e is InputEventMouseButton and e.pressed): last_menu_pad = -1
	if e is InputEventKey and e.pressed: kb_seen = true

## A key has been pressed in this session (a handheld's touch screen sends mouse clicks, never keys: until a key is
## pressed, nobody is playing P1 on the keyboard, so a pad's Start on the select screen makes that pad P1's).
static var kb_seen := false

# ---------------------------------------------------------------- button names
enum { FAM_XBOX, FAM_PS, FAM_NINTENDO }
## Pad buttons by position, as each family prints them (PlayStation shapes spelt out: the font may lack the symbols).
const PAD_LABELS := [
	{JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
		JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start"},
	{JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle", JOY_BUTTON_LEFT_SHOULDER: "L1",
		JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_BACK: "Share", JOY_BUTTON_START: "Options"},
	{JOY_BUTTON_A: "B", JOY_BUTTON_B: "A", JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X", JOY_BUTTON_LEFT_SHOULDER: "L",
		JOY_BUTTON_RIGHT_SHOULDER: "R", JOY_BUTTON_LEFT_STICK: "L stick", JOY_BUTTON_RIGHT_STICK: "R stick", JOY_BUTTON_BACK: "-", JOY_BUTTON_START: "+"},
]
const FAMILY_NAMES := ["Xbox pad", "PlayStation pad", "Switch pad"]
# Actions for button_label: 0-7 as ACTION_NAMES, then the two special shortcuts and pause.
const ACT_ATTACK := 4
const ACT_DISCARD := 5
const ACT_JUMP := 6
const ACT_ACTION := 7
const ACT_SP1 := 8
const ACT_SP2 := 9
const ACT_PAUSE := 10

static func family_of_name(n: String) -> int:
	var l := n.to_lower()
	if l.contains("xbox") or l.contains("xinput"): return FAM_XBOX   # ("Xbox Wireless Controller": not a DualShock's "Wireless Controller")
	if n.contains("PS") or l.contains("dualsense") or l.contains("dualshock") or l.contains("wireless controller") or l.contains("playstation"): return FAM_PS
	if l.contains("nintendo") or l.contains("pro controller") or l.contains("joy-con"): return FAM_NINTENDO
	return FAM_XBOX

static func pad_label(b: int, fam: int = FAM_XBOX) -> String:
	var d: Dictionary = PAD_LABELS[clampi(fam, 0, PAD_LABELS.size() - 1)]
	var t := str(d.get(b, ""))
	if t == "": return TranslationServer.translate("Button %d") % b
	return TranslationServer.translate(t) if t in PAD_TR else t

## The pad names that are words (translated; the rest are letters and stay as printed on the pad).
const PAD_TR := ["Cross", "Circle", "Square", "Triangle", "L stick", "R stick"]

## Xbox names (kept for older callers).
static func pad_name(b: int) -> String:
	return pad_label(b, FAM_XBOX)

## The pad family a seat is using (its pad, else the last pad it used, else the first connected pad).
static func seat_family(seat: int) -> int:
	var s := clampi(seat, 0, SEATS - 1)
	if seat_pad_name[s] != "": return family_of_name(seat_pad_name[s])
	var dev: int = seat_last_pad[s]
	if dev < 0 or not dev in connected(): dev = _first_free_pad()
	return family_of_name(joy_name(dev)) if dev >= 0 else FAM_XBOX

## Does this seat play on a pad right now (for prompts)? P1 with both: whichever it used last.
static func seat_uses_pad(seat: int) -> bool:
	var s := clampi(seat, 0, SEATS - 1)
	if seat_kb[s] < 0: return seat_pad[s] >= 0 or seat_lost[s] or seat_on_pad[s]
	return seat_on_pad[s]

## The name of the button / key that does `action` (ACTION_NAMES index or ACT_*) for a seat, matching
## the device it's using: keyboard key names, or the pad family's names (Xbox / PlayStation / Switch).
static func button_label(seat: int, action: int) -> String:
	var s := clampi(seat, 0, SEATS - 1)
	if seat_uses_pad(s):
		var fam := seat_family(s)
		var bset: Array = pads[s]
		if action < 4: return TranslationServer.translate("Stick " + String(ACTION_NAMES[action]).to_lower())
		if action == ACT_PAUSE: return pad_label(JOY_BUTTON_START, fam)
		if action == ACT_SP1 or action == ACT_SP2:
			var sb: int = pad_sp[s][action - ACT_SP1]
			return "" if sb in bset else pad_label(sb, fam)
		if action >= 4 and action < 8: return pad_label(int(bset[action - 4]), fam)
		return ""
	var sc: int = seat_kb[s] if seat_kb[s] >= 0 else 0
	var keys: Array = kb[sc]
	if action == ACT_PAUSE: return "Esc"
	if action == ACT_SP1 or action == ACT_SP2:
		var k: int = kb_special[sc][action - ACT_SP1]
		return "" if k in keys else key_name(k)
	if action >= 0 and action < 8: return key_name(int(keys[action]))
	return ""

## One line of a seat's controls for the move list, in the device's own button names.
static func controls_line(seat: int) -> String:
	var bl := func(a: int) -> String: return button_label(seat, a)
	var mv: String
	if seat_uses_pad(seat): mv = String(TranslationServer.translate("stick / D-pad"))
	else: mv = "/".join([bl.call(0), bl.call(2), bl.call(1), bl.call(3)])
	var t := String(TranslationServer.translate("%s move, %s attack, %s jump, %s action, %s drop")) % [mv, bl.call(ACT_ATTACK), bl.call(ACT_JUMP), bl.call(ACT_ACTION), bl.call(ACT_DISCARD)]
	var s1: String = bl.call(ACT_SP1)
	var s2: String = bl.call(ACT_SP2)
	if s1 != "" and s2 != "": t += String(TranslationServer.translate(", %s / %s the two specials")) % [s1, s2]
	return t

## A pad's number as players see it: its place among the connected pads, from 1 (0: not connected).
static func pad_number(dev: int) -> int:
	return connected().find(dev) + 1

## Every device a seat holds, for the select screen's "who's on what" list and the Controls page:
## "Keyboard 1 + Pad 2 (Xbox pad)", "Keyboard 2", "Pad 1 unplugged", or "" for none.
static func seat_devices(seat: int) -> String:
	if seat < 0 or seat >= SEATS: return ""
	var T := func(t: String) -> String: return String(TranslationServer.translate(t))
	var parts := PackedStringArray()
	if seat_kb[seat] >= 0: parts.append(T.call("Keyboard %d") % (seat_kb[seat] + 1))
	var dev: int = seat_pad[seat]
	if dev < 0 and seat == 0 and solo() and seat_guid[0] == "": dev = _first_free_pad()   # (P1 alone: the first free pad too)
	if dev >= 0 and pad_number(dev) > 0:
		parts.append(T.call("Pad %d (%s)") % [pad_number(dev), T.call(String(FAMILY_NAMES[family_of_name(joy_name(dev))]))])
	elif seat_lost[seat]:
		parts.append(T.call("pad unplugged"))
	return " + ".join(parts)

## What a seat is playing on, for the move list ("keyboard", "PlayStation pad"...).
static func device_name(seat: int) -> String:
	return String(TranslationServer.translate(String(FAMILY_NAMES[seat_family(seat)]) if seat_uses_pad(seat) else "keyboard"))

# ---------------------------------------------------------------- reading
## Xbox layout, like the original's pad: X = Attack, Y = Discard, A = Jump, B = Action; LB = Attack+Jump,
## RB = Action+Jump (the specials, or the Power Fusions). Left stick or d-pad to move. `bset`: the seat's buttons.
static func read_pad(dev: int, bset: Array = PAD, sp: Array = PAD_SP) -> int:
	if not dev in connected(): return 0
	var pad: Array = bset
	var b := 0
	var ax := Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
	var ay := Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	if ay < -0.4 or Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP): b |= D.IN_UP
	if ay > 0.4 or Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN): b |= D.IN_DOWN
	if ax < -0.4 or Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT): b |= D.IN_LEFT
	if ax > 0.4 or Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT): b |= D.IN_RIGHT
	if Input.is_joy_button_pressed(dev, pad[0]): b |= D.IN_ATTACK
	if Input.is_joy_button_pressed(dev, pad[1]): b |= D.IN_DISCARD
	if Input.is_joy_button_pressed(dev, pad[2]): b |= D.IN_JUMP
	if Input.is_joy_button_pressed(dev, pad[3]): b |= D.IN_ACTION
	# shortcuts for the specials / Power Fusions (LB / RB by default; not if that button is bound to something itself)
	if not sp[0] in pad and Input.is_joy_button_pressed(dev, sp[0]): b |= D.IN_ATTACK | D.IN_JUMP
	if not sp[1] in pad and Input.is_joy_button_pressed(dev, sp[1]): b |= D.IN_ACTION | D.IN_JUMP
	return b

static func read_keyboard(scheme: int) -> int:
	var b := 0
	var keys: Array = kb[scheme]
	for i in keys.size():
		if Input.is_physical_key_pressed(keys[i]): b |= BITS[i]
	if scheme < kb_special.size():
		var sp: Array = kb_special[scheme]
		if Input.is_physical_key_pressed(sp[0]) and not sp[0] in keys: b |= D.IN_ATTACK | D.IN_JUMP
		if Input.is_physical_key_pressed(sp[1]) and not sp[1] in keys: b |= D.IN_ACTION | D.IN_JUMP
	return b

## A seat's input this tick: only the devices it claimed. P1 playing alone also takes the first free pad
## (and keeps it from its first press, so unplugging it is noticed).
static func read_slot(p: int) -> int:
	if p < 0 or p >= SEATS: return 0
	if p != 0 and seat_free(p) and solo(): return read_slot(0)   # (online: the one local player sits in another seat)
	var kbits := 0
	if seat_kb[p] >= 0: kbits = read_keyboard(seat_kb[p])
	var dev: int = seat_pad[p]
	var conv := false
	if dev < 0 and p == 0 and seat_guid[0] == "" and solo():
		dev = _first_free_pad()
		conv = true
	var pbits := 0
	if dev >= 0: pbits = read_pad(dev, pads[p], pad_sp[p])
	if pbits != 0:
		if conv: _attach(0, dev)
		seat_on_pad[p] = true
		seat_last_pad[p] = dev
	elif kbits != 0:
		seat_on_pad[p] = false
	return kbits | pbits
