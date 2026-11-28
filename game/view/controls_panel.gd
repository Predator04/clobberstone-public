## Controls page (pause menu and title screen), one page per player (P1-P4 tabs): that player's pad buttons
## (Attack, Discard, Jump, Action and the two special shortcuts; one set per seat) and the keyboard layout their
## page owns (P1: keyboard 1, WASD; P2: keyboard 2, arrows, which plays whichever seat it joins; P3 / P4 play on
## pads). Click a binding (or focus it and press A / Enter), then press the new key or button; Esc cancels. A key
## or button already used in that set swaps places with the old one; a key the other keyboard uses is refused.
## "Reset P2" puts back only that player's defaults. Saved on Done (GameConfig.save_settings).
class_name ControlsPanel
extends VBoxContainer

signal done

const ROWS := 10           # Up, Down, Left, Right, Attack, Discard, Jump, Action, Special 1, Special 2
const ROW_NAMES := ["Up", "Down", "Left", "Right", "Attack", "Discard", "Jump", "Action", "Special 1 (Attack+Jump)", "Special 2 (Action+Jump)"]

var waiting := []          # [column (0 keyboard, 1 pad), row, button] while waiting for a press, else []
var cells := {}            # "c:r" -> Button
var hint: Label
var msg := ""              # shown once in the hint (a refused key...)
var seat := 0              # whose page
var tabs: Array[Button] = []
var dev_l: Label           # what this player is playing on now
var kb_head: Label
var pad_head: Label
var kb2_row: HBoxContainer # KEYBOARD 2 layout: NUMPAD / LAPTOP (LocalInput.KB2_PRESETS), on P2's page
var kb2_btn: Button
var page_note: Label       # the note under the tabs (keyboard 2's layout, or P3 / P4: pads only)
var reset_btn: Button

func _step_kb2(d: int) -> void:
	var n := LocalInput.KB2_PRESETS.size()
	LocalInput.apply_kb2_preset((LocalInput.kb2_preset + d + n) % n)
	_refresh()

func build() -> void:
	add_theme_constant_override("separation", 8)
	var title := UiTheme.title("CONTROLS", 50)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	# one tab per player: moving the focus onto a tab (left / right) shows that player's page
	var trow := HBoxContainer.new()
	trow.alignment = BoxContainer.ALIGNMENT_CENTER
	trow.add_theme_constant_override("separation", 10)
	add_child(trow)
	for i in LocalInput.SEATS:
		var tb := Button.new()
		tb.text = "P%d" % (i + 1)
		tb.custom_minimum_size = Vector2(120, 46)
		tb.add_theme_font_size_override("font_size", UiTheme.fs(24, 1))
		var ii := i
		tb.pressed.connect(func(): _set_seat(ii))
		tb.focus_entered.connect(func(): if waiting.is_empty(): _set_seat(ii))
		trow.add_child(tb)
		tabs.append(tb)
	dev_l = Label.new()
	dev_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dev_l.add_theme_font_size_override("font_size", UiTheme.fs(19, 1))
	add_child(dev_l)
	# keyboard 2's layout (P2's page): the numpad one, or the laptop one (no numpad needed); other pages: a note
	var slot := VBoxContainer.new()
	slot.custom_minimum_size = Vector2(0, 92)
	slot.alignment = BoxContainer.ALIGNMENT_CENTER
	slot.add_theme_constant_override("separation", 2)
	add_child(slot)
	kb2_row = HBoxContainer.new()
	kb2_row.alignment = BoxContainer.ALIGNMENT_CENTER
	kb2_row.add_theme_constant_override("separation", 12)
	slot.add_child(kb2_row)
	var kl := Label.new()
	kl.text = "Keyboard P2 layout:"
	kl.add_theme_font_size_override("font_size", UiTheme.fs(21, 1))
	kb2_row.add_child(kl)
	kb2_btn = Button.new()
	kb2_btn.custom_minimum_size = Vector2(220, 40)
	kb2_btn.add_theme_font_size_override("font_size", UiTheme.fs(21, 1))
	kb2_btn.pressed.connect(func(): _step_kb2(1))
	kb2_btn.gui_input.connect(func(e: InputEvent):
		var d := -1 if e.is_action_pressed("ui_left") else (1 if e.is_action_pressed("ui_right") else 0)
		if d == 0 or not waiting.is_empty(): return
		_step_kb2(d)
		kb2_btn.accept_event())
	kb2_row.add_child(kb2_btn)
	page_note = Label.new()
	page_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page_note.custom_minimum_size = Vector2(760, 0)
	page_note.add_theme_font_size_override("font_size", UiTheme.fs(17, 1))
	page_note.modulate = Color(1, 1, 1, 0.65)
	slot.add_child(page_note)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 4)
	add_child(g)
	for h in 3:
		var l := Label.new()
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", UiTheme.fs(20, 1))
		l.modulate = Color(1, 1, 1, 0.65)
		g.add_child(l)
		if h == 1: kb_head = l
		elif h == 2: pad_head = l
	for r in ROWS:
		var name := Label.new()
		name.text = ROW_NAMES[r]
		name.custom_minimum_size = Vector2(250, 0)
		name.add_theme_font_size_override("font_size", UiTheme.fs(20, 1))
		g.add_child(name)
		for c in 2:
			if c == 1 and r < 4:
				var fixed := Label.new()
				fixed.text = "Stick / D-pad"
				fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				fixed.modulate = Color(1, 1, 1, 0.5)
				fixed.add_theme_font_size_override("font_size", UiTheme.fs(18, 1))
				g.add_child(fixed)
				continue
			var b := Button.new()
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # (key names: "Up" is the arrow key, not 上)
			b.custom_minimum_size = Vector2(220, 36)
			b.add_theme_font_size_override("font_size", UiTheme.fs(19, 1))
			var cc := c
			var rr := r
			b.pressed.connect(func(): _wait(cc, rr, b))
			g.add_child(b)
			cells["%d:%d" % [c, r]] = b
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", UiTheme.fs(17, 1))
	hint.modulate = Color(1, 1, 1, 0.6)
	add_child(hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	reset_btn = Button.new()
	reset_btn.custom_minimum_size = Vector2(0, 48)
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.add_theme_font_size_override("font_size", UiTheme.fs(21, 1))
	reset_btn.pressed.connect(func():
		LocalInput.reset_seat(seat)
		msg = tr("P%d's controls are back to the defaults.") % (seat + 1)
		_refresh())
	row.add_child(reset_btn)
	var ok := Button.new()
	ok.text = "Done"
	ok.custom_minimum_size = Vector2(0, 48)
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.add_theme_font_size_override("font_size", UiTheme.fs(21, 1))
	ok.pressed.connect(func():
		GameConfig.save_settings()
		done.emit())
	row.add_child(ok)
	_refresh()
	(func(): tabs[seat].grab_focus()).call_deferred()

func _set_seat(s: int) -> void:
	if s == seat and kb_head.text != "": return
	seat = clampi(s, 0, LocalInput.SEATS - 1)
	msg = ""
	_refresh()

func _refresh() -> void:
	var fam := LocalInput.seat_family(seat)
	var ps: Array = LocalInput.pad_set(seat)
	var pss: Array = LocalInput.pad_sp_set(seat)
	var sc := LocalInput.page_kb(seat)
	for i in tabs.size():
		var on := i == seat
		var col: Color = UiTheme.p_color(i)
		tabs[i].add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.35) if on else Color(1, 1, 1, 0.55))
		tabs[i].add_theme_color_override("font_focus_color", col.lerp(Color.WHITE, 0.5))
		tabs[i].add_theme_color_override("font_hover_color", col.lerp(Color.WHITE, 0.5))
		tabs[i].text = ("[ P%d ]" if on else "P%d") % (i + 1)
	for r in ROWS:
		var kc: Button = cells["0:%d" % r]
		if sc >= 0:
			kc.text = LocalInput.key_name(int(LocalInput.kb[sc][r]) if r < 8 else int(LocalInput.kb_special[sc][r - 8]))
			kc.disabled = false
			kc.focus_mode = Control.FOCUS_ALL
		else:
			kc.text = "—"
			kc.disabled = true
			kc.focus_mode = Control.FOCUS_NONE
		if r >= 4: cells["1:%d" % r].text = LocalInput.pad_label(int(ps[r - 4]) if r < 8 else int(pss[r - 8]), fam)
	kb_head.text = tr("Keyboard %d") % (sc + 1) if sc >= 0 else tr("Keyboard")
	pad_head.text = tr("P%d's pad") % (seat + 1)
	var devs := LocalInput.seat_devices(seat)
	dev_l.text = tr("P%d is playing on: %s") % [seat + 1, devs] if devs != "" else tr("P%d hasn't joined: press any button on a pad on the character select") % (seat + 1)
	dev_l.add_theme_color_override("font_color", UiTheme.p_color(seat).lerp(Color.WHITE, 0.45))
	kb2_row.visible = sc == 1
	kb2_btn.text = "<   %s   >" % LocalInput.KB2_PRESETS[LocalInput.kb2_preset][0]
	if sc == 1: page_note.text = tr(String(LocalInput.KB2_PRESETS[LocalInput.kb2_preset][3])) + "\n" + tr("(Keyboard 2 plays whichever seat it joins.)")
	elif sc == 0: page_note.text = tr("Keyboard 1 always plays P1. A pad can play P1 too.")
	else: page_note.text = tr("P%d plays on a pad. Keyboard 2 can also join as P%d (its keys are on P2's page).") % [seat + 1, seat + 1]
	reset_btn.text = tr("Reset P%d to defaults") % (seat + 1)
	hint.text = msg if msg != "" else tr("Pick a binding, then press the new key (pads: the new button).  Esc, or Start on a pad, cancels.")

func _wait(c: int, r: int, b: Button) -> void:
	if c == 0 and LocalInput.page_kb(seat) < 0: return
	waiting = [c, r, b]
	b.text = tr("press a button...") if c == 1 else tr("press a key...")
	var what := (tr("Keyboard %d") % (LocalInput.page_kb(seat) + 1)) if c == 0 else (tr("P%d's pad") % (seat + 1))
	hint.text = tr("Waiting for %s: %s") % [what, tr(ROW_NAMES[r])]

func _input(e: InputEvent) -> void:
	if waiting.is_empty() or not is_visible_in_tree(): return
	var c: int = waiting[0]
	var r: int = waiting[1]
	if e is InputEventKey and e.pressed and not e.echo:
		get_viewport().set_input_as_handled()
		if e.physical_keycode == KEY_ESCAPE or c == 1:
			_finish()
			return
		var k: int = e.physical_keycode
		var sc := LocalInput.page_kb(seat)
		var who := LocalInput.key_owner(k)
		if not LocalInput.bind_key(sc, r, k) and who >= 0 and who != sc:
			msg = tr("%s is already Keyboard %d's key: pick another.") % [LocalInput.key_name(k), who + 1]
		_finish()
	elif e is InputEventJoypadButton and e.pressed and c == 0:
		# a pad can't press a keyboard key: its next button ends the wait (a pad-only player who pressed A on a
		# keyboard cell was left looking at "press a key..." with B doing nothing)
		get_viewport().set_input_as_handled()
		_finish()
	elif e is InputEventJoypadButton and e.pressed and c == 1:
		get_viewport().set_input_as_handled()
		var bt: int = e.button_index
		if not LocalInput.bind_pad(seat, r - 4, bt):
			msg = tr("Start, Back and the D-pad can't be rebound.")
		_finish()

func _finish() -> void:
	var b: Button = waiting[2]
	waiting = []
	_refresh()
	msg = ""
	b.grab_focus.call_deferred()
