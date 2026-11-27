## HOW TO PLAY (--tutorial): a short guided lesson on top of Training (P1 against a dummy that stands still,
## nobody KO'd, stage hazards off). One prompt at a time in a panel at the top centre; a step ends when the
## player has done it, read from the sim state after every tick. Read-only: the one change it makes to the
## sim is the pause menu's own "Clobber Mode now" helper (main._training_give_stones), if the stones take
## too long. main.gd owns it and calls tick() after each sim step; Esc / Start still opens the pause menu
## (Main menu skips the lesson). Button names follow P1's device (LocalInput.button_label).
## The last step teaches how a match is won and offers FIGHT YOUR FIRST MATCH (main._start_first_match: one Easy
## CPU in Clocktower Square), or the menu.
extends Node

## Steps: 0 move, 1 jump, 2 hit, 3 open a chest, 4 use an item (a sword), 5 pick up + throw a crate, 6 catch,
## 7 grab + throw the dummy, 8 specials, 9 Clobber Mode, 10 you're ready.
const STEPS := 11
const ST_CHEST := 3
const ST_USE := 4
const ST_THROW := 5
const ST_CATCH := 6
const ST_GRAB := 7
const ST_SPECIALS := 8
const ST_CLOBBER := 9
const USE_GOAL := 2            # sword swings on the use-an-item step
const LOB_EVERY := 110         # ticks between barrels lobbed at P1 on the catch step
const LOB_FROM := 2600         # mm in front of P1 the barrel starts (it arrives at chest height ~20 ticks later)
const MOVE_GOAL := 3000        # sim units (mm): 3 m
const HITS_GOAL := 3
const STONE_WAIT := 600        # ticks on the stones step before they're handed over (10 s)
const PC_RETRY := 60           # Clobber Mode ran out before the drive: the stones come back after 1 s
const SHOW_AFTER := 150        # ticks: the panel comes in once READY / FIGHT and the stage name have gone
const NICE_SECS := 1.1         # the "NICE!" beat between steps
const DONE_READY := 0.5        # the last step takes its buttons this long after it comes up (not a press still being mashed)
const KEY_COL := "#ffd75e"

var main: Node = null          # the arena (main.gd), set before add_child
var step := 0                  # 0-based; STEPS - 1 is "You're ready!"
var sub := 0                   # a step's second part (holding the item / in Clobber Mode)
var ticks := 0                 # sim ticks since the lesson began
var step_ticks := 0            # sim ticks on this step
var nice_t := -1.0             # >= 0: this step was just done (seconds since); detection waits
var done_t := -1.0             # >= 0: on the last step (seconds since)
var moved := 0.0
var hits := 0
var sp_done: Array[bool] = [false, false]
var held := -1                 # the item P1 picked up on the items step
var placed := -1               # the chest / sword / barrel this step put in the arena (items index)
var old_sword := -1            # the use-an-item step's sword, taken away on the throw step (so a crate gets picked up)
var swings := 0
var lob_t := 0
var gave_stones := false
var last_frame := -1
var prev_x := 0
var prev_z := 0
var prev_hp := 0
var prev_grounded := 1

var layer: CanvasLayer
var panel: PanelContainer
var head: Label
var line: RichTextLabel
var sub_label: Label
var skip_label: Label
var pips: Array[StyleBoxFlat] = []
var shown := false
var _text_t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE   # (main runs ALWAYS; the lesson stops with the pause menu)
	layer = CanvasLayer.new()
	layer.layer = 6   # over the HUD, under the pause menu (10)
	add_child(layer)
	panel = PanelContainer.new()
	panel.anchor_left = 0.5; panel.anchor_right = 0.5
	panel.anchor_top = 0.0; panel.anchor_bottom = 0.0
	panel.offset_top = 60   # (under the top-left help chip)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(900, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.slab(Color(0.07, 0.09, 0.22, 0.93), UiTheme.GOLD, 7, 18, 4)
	sb.content_margin_left = 24; sb.content_margin_right = 24; sb.content_margin_top = 8; sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	v.add_child(top)
	head = UiTheme.title("", 22, UiTheme.GOLD)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(head)
	skip_label = UiTheme.body("", 16)
	skip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skip_label.modulate = Color(1, 1, 1, 0.6)
	top.add_child(skip_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(8, 0)
	top.add_child(gap)
	for i in STEPS:   # a pip per step: lit gold once done
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(16, 16)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ps := StyleBoxFlat.new()
		ps.set_corner_radius_all(8)
		ps.set_border_width_all(2)
		ps.border_color = Hud.GEM_EMPTY_EDGE   # (an empty socket, as on the HUD cards)
		ps.bg_color = Hud.GEM_EMPTY
		ps.anti_aliasing = true
		pip.add_theme_stylebox_override("panel", ps)
		top.add_child(pip)
		pips.append(ps)
	line = RichTextLabel.new()
	line.bbcode_enabled = true
	line.fit_content = true
	line.scroll_active = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("normal_font", UiTheme.font())
	line.add_theme_font_size_override("normal_font_size", 36)
	line.add_theme_color_override("default_color", UiTheme.CREAM)
	line.add_theme_color_override("font_outline_color", UiTheme.INK)
	line.add_theme_constant_override("outline_size", 9)
	v.add_child(line)
	sub_label = UiTheme.body("", 20)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	v.add_child(sub_label)
	panel.visible = false
	var at := OS.get_environment("TUTORIAL_STEP")   # (UI shots: TUTORIAL_STEP=4 or 4.1 starts there, on that part)
	if at != "":
		step = clampi(int(at.get_slice(".", 0)) - 1, 0, STEPS - 1)
		sub = int(at.get_slice(".", 1)) if at.contains(".") else 0
		for i in step: _pip(i, UiTheme.GOLD)

# ---------------------------------------------------------------- reading the sim (after every tick)

func tick(s: SimState) -> void:
	if s == null or s.fighters.size() < 2: return
	if last_frame >= 0 and s.frame <= last_frame: _restarted()   # (Restart / F5 cleared the arena's items)
	if last_frame < 0 or s.frame <= last_frame: _baseline(s)   # (first tick, or the fight was restarted)
	last_frame = s.frame
	ticks += 1
	var h: Variant = main.get("hud") if main != null else null
	if h != null: h.call("set_note", "")   # (the Training read-out would sit under the panel)
	if not shown:
		_baseline(s)
		if ticks >= SHOW_AFTER: _show()
		return
	if nice_t >= 0.0 or step >= STEPS - 1:
		_baseline(s)
		return
	step_ticks += 1
	var f0: PackedInt32Array = s.fighters[0]
	var d: PackedInt32Array = s.fighters[1]
	match step:
		0:   # move: 3 m on foot (big jumps in one tick, like a respawn, don't count)
			var dx := float(f0[D.F_X] - prev_x)
			var dz := float(f0[D.F_Z] - prev_z)
			var dl := sqrt(dx * dx + dz * dz)
			if dl < 400.0: moved += dl
			if moved >= MOVE_GOAL: _complete()
		1:   # jump: leave the ground on your own (not knocked into the air)
			if prev_grounded == 1 and f0[D.F_GROUNDED] == 0 and f0[D.F_HITSTUN] == 0 and f0[D.F_STATE] != D.S_ATTACK:
				_complete()
		2:   # hit the dummy: each tick its life drops is a hit (Training refills it)
			if d[D.F_HP] < prev_hp:
				hits += 1
				_render()
				if hits >= HITS_GOAL: _complete()
		ST_CHEST:
			_chest_step(s, f0)
		ST_USE:
			_use_step(s, f0)
		ST_THROW:
			_item_step(s, f0)
		ST_CATCH:
			_catch_step(s, f0)
		ST_GRAB:   # grab (Action up close), then the throw (it goes off by itself if you wait)
			if sub == 0 and f0[D.F_STATE] == D.S_GRABBING:
				sub = 1
				_render()
			if _own_move(f0) == "throw": _complete()
		ST_SPECIALS:   # the two specials (the two Clobber Bursts count too, if P1 is already in Clobber Mode)
			var n := _own_move(f0)
			var k := -1
			if n == "sp1" or n == "fusion1": k = 0
			elif n == "sp2" or n == "fusion2": k = 1
			if k >= 0 and not sp_done[k]:
				sp_done[k] = true
				if sp_done[0] and sp_done[1]: _complete()
				else:
					_sfx("pickup", -2.0)
					_render()
		ST_CLOBBER:
			_clobber_step(f0)
	_baseline(s)

## A spot `dist` mm in front of P1 (towards the dummy), on whatever floor is there.
func _spot_ahead(s: SimState, f0: PackedInt32Array, dist: int) -> Vector3i:
	var d: PackedInt32Array = s.fighters[1]
	var dx := d[D.F_X] - f0[D.F_X]
	var dz := d[D.F_Z] - f0[D.F_Z]
	var base := atan2(float(dx), float(dz))
	var first := Vector3i.ZERO
	for k in 8:   # towards the dummy first, then round P1: the first spot on P1's own level (not up on a table)
		var a := base + (PI / 4.0) * float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
		var x: int = f0[D.F_X] + int(sin(a) * dist)
		var z: int = f0[D.F_Z] + int(cos(a) * dist)
		var h := Stage.half(s) - 600
		x = clampi(x, -h, h); z = clampi(z, -h, h)
		var y: int = maxi(Stage.surface_below(s, x, z, f0[D.F_Y] + 1500), 0)
		if k == 0: first = Vector3i(x, y, z)
		if absi(y - f0[D.F_Y]) < 300: return Vector3i(x, y, z)
	return first

func _item_alive(s: SimState, i: int, kind: int) -> bool:
	return i >= 0 and i < s.items.size() and s.items[i][D.I_KIND] == kind and s.items[i][D.I_STATE] != D.IS_NONE

## A treasure chest appears beside P1; hit it (or throw it) open.
func _chest_step(s: SimState, f0: PackedInt32Array) -> void:
	if placed < 0:
		var p := _spot_ahead(s, f0, 1500)
		placed = Sim._spawn_item(s, Sim.IK_CHEST, p.x, p.y, p.z)
		_render()
		return
	if not _item_alive(s, placed, Sim.IK_CHEST): _complete()   # (burst open)

## A sword appears beside P1: pick it up (Action), swing it (Attack) USE_GOAL times.
func _use_step(s: SimState, f0: PackedInt32Array) -> void:
	if placed < 0 or not _item_alive(s, placed, Sim.IK_SWORD):
		var p := _spot_ahead(s, f0, 1200)
		placed = Sim._spawn_item(s, Sim.IK_SWORD, p.x, p.y, p.z)
		sub = 0
		swings = 0
		_render()
		return
	if sub == 0:
		if f0[D.F_ITEM] == placed:
			sub = 1
			_render()
		return
	if f0[D.F_ITEM] != placed:   # put down or thrown: pick it up again
		sub = 0
		_render()
		return
	if f0[D.F_STATE] == D.S_ATTACK and f0[D.F_MOVE] >= Sim.ITEM_MOVE_BASE and f0[D.F_SFRAME] == 1:
		swings += 1
		_render()
		if swings >= USE_GOAL: _complete()

## Barrels lobbed at P1 every LOB_EVERY ticks: Action as one arrives catches it, then throw it back.
func _catch_step(s: SimState, f0: PackedInt32Array) -> void:
	if sub == 0:
		if placed >= 0 and f0[D.F_ITEM] == placed:
			sub = 1
			_render()
			return
		lob_t += 1
		var flying := placed >= 0 and _item_alive(s, placed, Sim.IK_BARREL) and s.items[placed][D.I_STATE] == D.IS_FLYING
		if not flying and f0[D.F_ITEM] < 0 and lob_t >= LOB_EVERY and f0[D.F_GROUNDED] == 1:
			lob_t = 0
			if placed >= 0 and _item_alive(s, placed, Sim.IK_BARREL) and s.items[placed][D.I_STATE] == D.IS_GROUND:
				s.items[placed][D.I_STATE] = D.IS_NONE   # (the last one, dropped: no pile of barrels)
			var p := _spot_ahead(s, f0, LOB_FROM)
			placed = Sim._spawn_item(s, Sim.IK_BARREL, p.x, f0[D.F_Y] + 1300, p.z)
			var it: PackedInt32Array = s.items[placed]
			it[D.I_STATE] = D.IS_FLYING
			it[D.I_OWNER] = 1   # (the dummy's throw)
			it[D.I_VX] = (f0[D.F_X] - p.x) * 130 / LOB_FROM
			it[D.I_VZ] = (f0[D.F_Z] - p.z) * 130 / LOB_FROM
			it[D.I_VY] = 90
		return
	if f0[D.F_ITEM] == placed: return
	if _item_alive(s, placed, Sim.IK_BARREL) and s.items[placed][D.I_STATE] == D.IS_GROUND:   # put down, not thrown
		sub = 0
		lob_t = LOB_EVERY - 30
		_render()
	else:
		_complete()

## Pick something up (not a mounted cannon or the tank), then throw it. Put down instead: pick it up again.
func _item_step(s: SimState, f0: PackedInt32Array) -> void:
	if old_sword >= 0:   # the last step's sword goes away (not mid-swing), or throwing it would count as this step
		if not _item_alive(s, old_sword, Sim.IK_SWORD):
			old_sword = -1
		elif f0[D.F_ITEM] != old_sword or f0[D.F_STATE] != D.S_ATTACK:
			if f0[D.F_ITEM] == old_sword: f0[D.F_ITEM] = -1
			s.items[old_sword][D.I_STATE] = D.IS_NONE
			s.items[old_sword][D.I_OWNER] = -1
			old_sword = -1
		else:
			return
	if sub == 0:
		var i := f0[D.F_ITEM]
		if i >= 0 and i < s.items.size():
			var k: int = s.items[i][D.I_KIND]
			if k != Sim.IK_CANNON and k != Sim.IK_TANK:
				held = i
				sub = 1
				_render()
		return
	if f0[D.F_ITEM] == held: return
	var st: int = s.items[held][D.I_STATE] if held >= 0 and held < s.items.size() else D.IS_NONE
	if st == D.IS_GROUND:   # dropped, not thrown
		sub = 0
		held = -1
		_render()
	else:
		_complete()

## Get Clobber Mode (the stones are handed over after STONE_WAIT), then use it: a Clobber Drive at range,
## or the strike / Clobber Burst up close. If it runs out first, the stones come back.
func _clobber_step(f0: PackedInt32Array) -> void:
	if sub == 0:
		if f0[D.F_PC] > 0:
			sub = 1
			_render()
		elif step_ticks >= STONE_WAIT and main != null:
			gave_stones = true
			main.call("_training_give_stones")
		return
	if f0[D.F_PC] == 0:
		sub = 0
		step_ticks = STONE_WAIT - PC_RETRY
		_render()
		return
	var n := _own_move(f0)
	if n.begins_with("drive") or n.begins_with("pc_") or n.begins_with("fusion"): _complete()

## The name of the fighter's own move in progress ("sp1", "drive"...), "" if none (item moves don't count).
func _own_move(f: PackedInt32Array) -> String:
	if f[D.F_STATE] != D.S_ATTACK or f[D.F_MOVE] < 0 or f[D.F_MOVE] >= Sim.ITEM_MOVE_BASE: return ""
	var m: Dictionary = Sim._move_def(f)
	return str(m.get("name", ""))

## The fight was restarted (Restart / F5): the items this step placed are gone, so it starts over (the chest or
## sword comes back) instead of reading their disappearance as done.
func _restarted() -> void:
	placed = -1
	held = -1
	old_sword = -1
	swings = 0
	if step != ST_CLOBBER: sub = 0
	lob_t = LOB_EVERY - 40
	if shown and nice_t < 0.0: _render()

func _baseline(s: SimState) -> void:
	var f0: PackedInt32Array = s.fighters[0]
	prev_x = f0[D.F_X]
	prev_z = f0[D.F_Z]
	prev_grounded = f0[D.F_GROUNDED]
	prev_hp = s.fighters[1][D.F_HP]

# ---------------------------------------------------------------- steps

func _show() -> void:
	shown = true
	panel.visible = true
	_render()
	_slide_in()

func _complete() -> void:
	nice_t = 0.0
	_pip(step, UiTheme.GOLD)
	line.text = "[center][color=#7dff8a]NICE![/color][/center]"
	sub_label.text = ""
	_sfx("chest_pop", 0.0)
	_pop(1.1)

func _next() -> void:
	step += 1
	old_sword = placed if step == ST_THROW else -1
	sub = 0
	step_ticks = 0
	hits = 0
	moved = 0.0
	held = -1
	placed = -1
	swings = 0
	lob_t = LOB_EVERY - 40
	sp_done = [false, false]
	if step == ST_SPECIALS and not _has_specials():   # (a fighter without specials skips that step)
		_pip(step, UiTheme.GOLD)
		step += 1
	if step >= STEPS - 1:
		step = STEPS - 1
		done_t = 0.0
		_pip(step, UiTheme.GOLD)
		_sfx("bell", 0.0)
		if not GameConfig.seen_tutorial:
			GameConfig.seen_tutorial = true
			GameConfig.save_settings()
	_render()
	_slide_in()

func _has_specials() -> bool:
	var st: Variant = main.get("state") if main != null else null
	if st == null: return true
	var f0: PackedInt32Array = (st as SimState).fighters[0]
	var def: Dictionary = FighterDB.defs[f0[D.F_CHAR]]
	var mi: Dictionary = def.get("move_index", {})
	return mi.has("sp1") and mi.has("sp2")

func _finish() -> void:
	if main == null: return
	done_t = -1.0
	main.call("_leave_to_title")

## FIGHT YOUR FIRST MATCH: the arena reloads as P1 against one Easy CPU (main._start_first_match).
func _first_match() -> void:
	if main == null: return
	done_t = -1.0
	main.call("_start_first_match")

func _process(delta: float) -> void:
	if not shown: return
	if nice_t >= 0.0:
		nice_t += delta
		if nice_t >= NICE_SECS:
			nice_t = -1.0
			_next()
		return
	if done_t >= 0.0: done_t += delta   # (the last step waits for a choice: first match or the menu)
	_text_t += delta
	if _text_t > 0.3:   # (button names follow P1 switching between keyboard and pad)
		_text_t = 0.0
		_render()

## The last step: Attack / Jump / Enter (a pad's Attack, A or Start) fights the first match; Esc (a pad's B or Back)
## goes to the main menu, instead of opening the pause menu (half a second in). Children see input before main.gd does.
func _unhandled_input(e: InputEvent) -> void:
	if done_t < 0.0: return
	var fight := false
	var menu := false
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		fight = k == KEY_ENTER or k == KEY_KP_ENTER or k == int(LocalInput.kb[0][4]) or k == int(LocalInput.kb[0][6])
		menu = k == KEY_ESCAPE or k == int(LocalInput.kb[0][5])
	elif e is InputEventJoypadButton and e.pressed:
		var b: int = e.button_index
		fight = b == JOY_BUTTON_START or b == JOY_BUTTON_A or b == int(LocalInput.pad_set(0)[0])
		menu = b == JOY_BUTTON_B or b == JOY_BUTTON_BACK
	if fight or menu:
		get_viewport().set_input_as_handled()   # (no pause menu on this step)
		if done_t < DONE_READY: return   # (not the press still being mashed as the last step came up)
		if fight: _first_match()
		else: _finish()

# ---------------------------------------------------------------- the panel

## A button name in the prompt colour.
func _k(action: int) -> String:
	var n := LocalInput.button_label(0, action)
	return "[color=%s]%s[/color]" % [KEY_COL, n.replace("[", "[lb]")]

func _render() -> void:
	if nice_t >= 0.0: return
	var atk := _k(LocalInput.ACT_ATTACK)
	var jmp := _k(LocalInput.ACT_JUMP)
	var act := _k(LocalInput.ACT_ACTION)
	var mv := "[color=%s]%s[/color]" % [KEY_COL, tr("the stick")]
	if not LocalInput.seat_uses_pad(0):
		mv = "[color=%s]%s[/color]" % [KEY_COL, " ".join([LocalInput.button_label(0, 0), LocalInput.button_label(0, 2), LocalInput.button_label(0, 1), LocalInput.button_label(0, 3)])]
	var t := ""
	var st := ""
	match step:
		0:
			t = tr("Run around with %s") % mv
			st = "%.1f / %d m" % [minf(moved, MOVE_GOAL) / 1000.0, MOVE_GOAL / 1000]
		1:
			t = tr("Jump: press %s") % jmp
			st = "Hop up onto crates and ledges to get around"
		2:
			t = tr("Hit the dummy %d times: press %s") % [HITS_GOAL, atk]
			st = tr("%d / %d      Keep pressing it for a combo") % [mini(hits, HITS_GOAL), HITS_GOAL]
		ST_CHEST:
			t = tr("Open the treasure chest: hit it with %s") % atk
			st = "Chests drop from the sky and pop out of hatches. Something good is inside!"
		ST_USE:
			if sub == 0:
				t = tr("Pick up the sword: walk to it and press %s") % act
				st = "Every item works the same way"
			else:
				t = tr("Swing it: press %s") % atk
				st = tr("%d / %d      %s picks up, %s uses, %s throws") % [mini(swings, USE_GOAL), USE_GOAL, LocalInput.button_label(0, LocalInput.ACT_ACTION), LocalInput.button_label(0, LocalInput.ACT_ATTACK), LocalInput.button_label(0, LocalInput.ACT_ACTION)]
		ST_THROW:
			if sub == 0:
				t = tr("Walk up to a crate or barrel, press %s") % act
				st = "They're around the edge of the square"
			else:
				t = tr("Now throw it: press %s (it flies the way you face)") % act
				st = tr("Thrown things hit hard. Or press %s: that throws it straight at the dummy") % LocalInput.button_label(0, LocalInput.ACT_ATTACK)
		ST_CATCH:
			if sub == 0:
				t = tr("Catch! Press %s just as the barrel reaches you") % act
				st = "Too early or too late and it bonks you. Try again!"
			else:
				t = tr("Got it! Now throw it back: press %s") % act
				st = "You can catch crates, barrels, chests and bombs"
		ST_GRAB:
			if sub == 0:
				t = tr("Grab the dummy: walk right up to it and press %s") % act
				st = "Empty hands next to a foe: you grab them"
			else:
				t = tr("Throw them: press %s") % atk
				st = "Throws knock stones loose too"
		ST_SPECIALS:
			t = tr("Specials: %s + %s  and  %s + %s") % [atk, jmp, act, jmp]
			var s1 := LocalInput.button_label(0, LocalInput.ACT_SP1)
			var s2 := LocalInput.button_label(0, LocalInput.ACT_SP2)
			st = tr("Special 1: %s      Special 2: %s") % [tr("DONE") if sp_done[0] else "-", tr("DONE") if sp_done[1] else "-"]
			if s1 != "" and s2 != "": st = tr("Shortcuts: %s / %s      ") % [s1, s2] + st
		ST_CLOBBER:
			if sub == 0:
				t = tr("Grab all three stones for %s") % tr(UiTheme.TERM_MODE)
				st = "Run into the glowing stones. Careful: getting hit knocks one loose!" if step_ticks < STONE_WAIT - 120 else "Here, have them!"
			else:
				t = tr("%s!  Press %s for a %s") % [tr(UiTheme.TERM_MODE).to_upper(), atk, tr(UiTheme.TERM_DRIVE)]
				st = tr("From a distance it's a shot. %s + %s is a %s") % [LocalInput.button_label(0, LocalInput.ACT_ATTACK), LocalInput.button_label(0, LocalInput.ACT_JUMP), tr(UiTheme.TERM_BURST)]
		_:
			t = tr("You're ready!  %s: [color=#7dff8a]FIGHT YOUR FIRST MATCH[/color]") % atk
			st = tr("Knock everyone out. Last one standing wins the round. First to %d rounds wins.\n%s: back to the menu") % [GameConfig.MATCH_WINS, _menu_key()]
	if step < STEPS - 1: _pip(step, UiTheme.SKY)   # (the step you're on)
	line.text = "[center]%s[/center]" % t
	sub_label.text = st
	head.text = tr("HOW TO PLAY   ·   STEP %d / %d") % [step + 1, STEPS]
	skip_label.text = "" if step >= STEPS - 1 else tr("Skip: %s, then Main menu") % LocalInput.button_label(0, LocalInput.ACT_PAUSE)

## The last step's "back to the menu" button, in P1's device's names.
func _menu_key() -> String:
	if LocalInput.seat_uses_pad(0): return LocalInput.pad_label(JOY_BUTTON_B, LocalInput.seat_family(0))
	return "Esc"

## Light a step's pip (gold: done, sky: the one you're on).
func _pip(i: int, c: Color) -> void:
	if i < 0 or i >= pips.size(): return
	pips[i].bg_color = c
	pips[i].border_color = UiTheme.INK

func _slide_in() -> void:
	panel.offset_top = -40
	panel.modulate.a = 0.0
	var tw := panel.create_tween().set_parallel(true)
	tw.tween_property(panel, "offset_top", 60.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.2)

func _pop(sc: float) -> void:
	panel.pivot_offset = panel.size * 0.5
	var tw := panel.create_tween()
	tw.tween_property(panel, "scale", Vector2.ONE * sc, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var fl := panel.create_tween()
	fl.tween_property(panel, "self_modulate", Color(1.5, 1.5, 1.2), 0.06)
	fl.tween_property(panel, "self_modulate", Color.WHITE, 0.3)

func _sfx(n: String, db: float) -> void:
	var sx: Variant = main.get("sfx") if main != null else null
	if sx != null: sx.call("play", n, db, 0.0)
