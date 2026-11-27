class_name PadKeyboard
extends CanvasLayer
## On-screen keyboard for a text box, so nothing in the menus needs a real keyboard (Steam "Full controller
## support"). Opens over everything when a pad's A is pressed on a LineEdit (open_for_event), or from a button.
## Pad: D-pad / left stick move, A types the key, B deletes (B on an empty box cancels), X deletes too, Y types a
## space (names), Start = done, Back = cancel. Keyboard: type as usual, arrows move, Enter = done, Esc = cancel.
## Mouse: click the keys. Done writes the text into the box and emits text_changed and text_submitted
## (the JOIN box joins, the Daily friend box adds the code).
## The box's meta "pad_kb" picks the layout: "text" (names: letters, digits, space, a/A), "address" (an address or
## a join code: digits, letters, . : - and PASTE), "digits" (a port). Meta "pad_kb_title": the heading (else the
## placeholder); "pad_kb_join": PASTE picks an address / join code out of a pasted message.

signal closed(done: bool)

const UNIT := 92.0
const GAP := 8.0
const ROWS_TEXT := [
	["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
	["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
	["A", "S", "D", "F", "G", "H", "J", "K", "L", "'"],
	["Z", "X", "C", "V", "B", "N", "M", ".", "-", "!"],
	[["@shift", 2], ["@space", 4], ["@del", 2], ["@ok", 2]],
]
const ROWS_ADDRESS := [
	["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
	["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
	["A", "S", "D", "F", "G", "H", "J", "K", "L", ":"],
	["Z", "X", "C", "V", "B", "N", "M", ".", "-", "/"],
	[["@clear", 2], ["@paste", 3], ["@del", 2], ["@ok", 3]],
]
const ROWS_DIGITS := [
	["1", "2", "3", "4", "5"],
	["6", "7", "8", "9", "0"],
	[["@del", 2], ["@ok", 3]],
]
const SPECIAL := {"@shift": "a / A", "@space": "SPACE", "@del": "DELETE", "@ok": "DONE", "@clear": "CLEAR ALL", "@paste": "PASTE"}

var target: LineEdit
var mode := "text"
var text := ""
var max_len := 0
var lower := false
var rows: Array = []        # per row: [[value, col, span, Button], ...]
var cur := Vector2i(0, 0)   # (row, index in the row)
var display: Label
var hint: Label
var family := LocalInput.FAM_XBOX
var _stick := Vector2.ZERO  # the left stick's last direction, for one move per push
static var _pending: PadKeyboard = null   # opened, not in the tree yet (counts as open)

## The keyboard for a LineEdit (added to the scene tree's root, above every menu layer).
static func open(t: LineEdit, dev := -1) -> PadKeyboard:
	var k := PadKeyboard.new()
	k.target = t
	k.mode = str(t.get_meta("pad_kb", "text"))
	k.text = t.text
	k.max_len = t.max_length
	if dev >= 0: k.family = LocalInput.family_of_name(LocalInput.joy_name(dev))
	_pending = k
	t.get_tree().root.add_child.call_deferred(k)   # (deferred: the root may be busy setting up a new scene)
	return k

## Menus' _input: a pad's A on a focused text box opens the keyboard for it. True when it did.
static func open_for_event(e: InputEvent, vp: Viewport) -> bool:
	if not (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_A): return false
	var f := vp.gui_get_focus_owner()
	if not (f is LineEdit) or not (f as LineEdit).editable: return false
	vp.set_input_as_handled()
	open(f as LineEdit, e.device)
	return true

static func is_open(tree: SceneTree) -> bool:
	if is_instance_valid(_pending): return true
	for c in tree.root.get_children():
		if c is PadKeyboard: return true
	return false

func _ready() -> void:
	if _pending == self: _pending = null
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme()
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var panel := PanelContainer.new()
	c.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var ttl := str(target.get_meta("pad_kb_title", ""))
	if ttl == "": ttl = target.placeholder_text
	var tl := UiTheme.title(ttl, 30, UiTheme.ORANGE)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	var shown := PanelContainer.new()
	shown.add_theme_stylebox_override("panel", UiTheme.box(Color.WHITE, UiTheme.ORANGE, 4, 12, 0))
	v.add_child(shown)
	display = UiTheme.title("", 40, UiTheme.INK)
	display.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	display.custom_minimum_size = Vector2(0, 56)
	display.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	display.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shown.add_child(display)
	var layout: Array = ROWS_DIGITS if mode == "digits" else (ROWS_ADDRESS if mode == "address" else ROWS_TEXT)
	for r in layout:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", int(GAP))
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(hb)
		var row: Array = []
		var col := 0
		for k in r:
			var val: String = str(k[0]) if k is Array else str(k)
			var span: int = int(k[1]) if k is Array else 1
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(UNIT * span + GAP * (span - 1), 70)
			b.add_theme_font_size_override("font_size", 26 if val.begins_with("@") else 32)
			if val.begins_with("@"):
				b.text = SPECIAL[val]
			else:
				b.text = val
				b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			var ri := rows.size()
			var ki := row.size()
			b.pressed.connect(func():
				cur = Vector2i(ri, ki)
				_press())
			hb.add_child(b)
			row.append([val, col, span, b])
			col += span
		rows.append(row)
	hint = UiTheme.body("", 20, true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	_hint()
	_refresh()

func _hint() -> void:
	var f := family
	var parts := [tr("%s type") % LocalInput.pad_label(JOY_BUTTON_A, f), tr("%s delete") % LocalInput.pad_label(JOY_BUTTON_B, f)]
	if mode == "text": parts.append(tr("%s space") % LocalInput.pad_label(JOY_BUTTON_Y, f))
	parts.append(tr("%s done") % LocalInput.pad_label(JOY_BUTTON_START, f))
	parts.append(tr("%s cancel") % LocalInput.pad_label(JOY_BUTTON_BACK, f))
	hint.text = "   ·   ".join(parts) + "\n" + tr("Keyboard: type, Enter done, Esc cancel")

static var _cursor_box: StyleBoxFlat = UiTheme.slab(UiTheme.ORANGE, UiTheme.INK, 8, 18, 5, UiTheme.BTN_SKEW)

func _refresh() -> void:
	display.text = text + "_"
	for ri in rows.size():
		for ki in (rows[ri] as Array).size():
			var k: Array = rows[ri][ki]
			var b: Button = k[3]
			var on: bool = ri == cur.x and ki == cur.y
			if on:   # (the cursor: an orange key)
				b.add_theme_stylebox_override("normal", _cursor_box)
				b.add_theme_color_override("font_color", Color.WHITE)
			else:
				b.remove_theme_stylebox_override("normal")
				b.remove_theme_color_override("font_color")
			var val: String = k[0]
			if val.length() == 1 and val >= "A" and val <= "Z": b.text = val.to_lower() if lower else val
			if val == "@shift": b.text = "A / a" if lower else "a / A"

func _input(e: InputEvent) -> void:
	if handle(e): get_viewport().set_input_as_handled()

## One input event (public for tests). True when it was the keyboard's (everything is, while it's open).
func handle(e: InputEvent) -> bool:
	if LocalInput.filter_press(e): return true   # (a twin pad's copy of a press)
	if e is InputEventJoypadButton:
		if not e.pressed: return true
		match e.button_index:
			JOY_BUTTON_DPAD_UP: _move(Vector2i(-1, 0))
			JOY_BUTTON_DPAD_DOWN: _move(Vector2i(1, 0))
			JOY_BUTTON_DPAD_LEFT: _move(Vector2i(0, -1))
			JOY_BUTTON_DPAD_RIGHT: _move(Vector2i(0, 1))
			JOY_BUTTON_A: _press()
			JOY_BUTTON_B:
				if text == "": finish(false)
				else: _delete()
			JOY_BUTTON_X: _delete()
			JOY_BUTTON_Y:
				if mode == "text": _type(" ")
			JOY_BUTTON_START: finish(true)
			JOY_BUTTON_BACK: finish(false)
		return true
	if e is InputEventJoypadMotion:
		var ax: int = e.axis
		if ax == JOY_AXIS_LEFT_X or ax == JOY_AXIS_LEFT_Y:
			var val: float = e.axis_value
			var d := 0 if absf(val) < 0.6 else (1 if val > 0.0 else -1)
			var was := int(_stick.x) if ax == JOY_AXIS_LEFT_X else int(_stick.y)
			if d != was and d != 0: _move(Vector2i(0, d) if ax == JOY_AXIS_LEFT_X else Vector2i(d, 0))
			if absf(val) < 0.3 or d != 0:
				if ax == JOY_AXIS_LEFT_X: _stick.x = d
				else: _stick.y = d
		return true
	if e is InputEventKey:
		if not e.pressed: return true
		match e.keycode:
			KEY_ENTER, KEY_KP_ENTER: finish(true)
			KEY_ESCAPE: finish(false)
			KEY_BACKSPACE: _delete()
			KEY_UP: _move(Vector2i(-1, 0))
			KEY_DOWN: _move(Vector2i(1, 0))
			KEY_LEFT: _move(Vector2i(0, -1))
			KEY_RIGHT: _move(Vector2i(0, 1))
			_:
				if e.ctrl_pressed and e.keycode == KEY_V: _paste()
				elif e.unicode >= 32: _type(String.chr(e.unicode))
		return true
	if e is InputEventAction:   # (ui_* actions sent by other tools: move; never the menu's focus underneath)
		if e.pressed:
			match e.action:
				&"ui_up": _move(Vector2i(-1, 0))
				&"ui_down": _move(Vector2i(1, 0))
				&"ui_left": _move(Vector2i(0, -1))
				&"ui_right": _move(Vector2i(0, 1))
				&"ui_accept": _press()
				&"ui_cancel": finish(false)
		return true
	return false   # (mouse: the keys are buttons)

## Move the cursor: left / right along the row (wrapping), up / down to the key under the same spot.
func _move(d: Vector2i) -> void:
	if d.y != 0:
		var row: Array = rows[cur.x]
		cur.y = posmod(cur.y + d.y, row.size())
	if d.x != 0:
		var k: Array = rows[cur.x][cur.y]
		var mid: float = float(k[1]) + float(k[2]) * 0.5
		cur.x = posmod(cur.x + d.x, rows.size())
		var to: Array = rows[cur.x]
		cur.y = to.size() - 1
		for i in to.size():
			var t: Array = to[i]
			if mid < float(t[1]) + float(t[2]):
				cur.y = i
				break
	_refresh()

func _press() -> void:
	var val: String = rows[cur.x][cur.y][0]
	match val:
		"@shift": lower = not lower
		"@space": _type(" ")
		"@del": _delete()
		"@ok": finish(true)
		"@clear": text = ""
		"@paste": _paste()
		_: _type(val.to_lower() if lower else val)
	_refresh()

## Add what was typed, if the layout takes it.
func _type(s: String) -> void:
	for ch in s:
		if mode == "digits" and not ch.is_valid_int(): continue
		if mode == "address" and (ch == " " or ch.unicode_at(0) > 126): continue
		if max_len > 0 and text.length() >= max_len: break
		text += ch
	_refresh()

func _delete() -> void:
	if text != "": text = text.substr(0, text.length() - 1)
	_refresh()

func _paste() -> void:
	var clip := DisplayServer.clipboard_get()
	if target.get_meta("pad_kb_join", false): text = JoinCode.from_paste(clip)   # (the JOIN box: pick the address / code out of a message)
	elif mode == "digits":
		text = ""
		_type(clip.strip_edges())
	else: text = clip.strip_edges().replace("\n", " ")
	if max_len > 0: text = text.substr(0, max_len)
	_refresh()

## Close: done writes the text into the box (text_changed, then text_submitted); cancel leaves the box as it was.
func finish(done: bool) -> void:
	if is_queued_for_deletion(): return
	if _pending == self: _pending = null
	queue_free()
	if is_instance_valid(target):
		target.grab_focus.call_deferred()
		if done:
			target.text = text
			target.caret_column = text.length()
			target.text_changed.emit(text)
			target.text_submitted.emit(text)
	closed.emit(done)
