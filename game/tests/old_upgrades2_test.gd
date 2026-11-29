extends SceneTree
## The next three old stages' upgrade (2026-11-28). Gearworks Foundry (stage 1): pull the ladle's chain lever and after a
## warning it pours molten iron along its channel, burning whoever is low in it (not beside it, never whoever pulled
## it), and cools down; it's never pulled into the molten flood. Clocktower Square (stage 2): ring the bell and its
## shockwave knocks down whoever is on the cobbles within its reach (not past it, not in the air over it, never the
## ringer), shaking whoever is up on something near it off; it cools down and never rings while the clock strikes; it
## carries on through midnight. Rivetworks Depot (stage 3): hit the cart and it rolls down its track ramming whoever is on
## it (not beside it, never the sender), parks at the far end (its block there, none at the other end) and goes back on
## the next hit, after its cooldown. The poles still swing; nobody ends up inside the bell's frame or the parked cart; the
## same inputs give the same match and a clone taken mid-pour / mid-ring / mid-roll stays in step; CPUs dodge all three
## and now and then use them.
## usage: godot --headless --path . --script res://tests/old_upgrades2_test.gd

const NONE := [0, 0, 0, 0]
const FOUNDRY := 1
const CLOCK := 2
const DEPOT := 3
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_ladle_pour()
	_ladle_cooldown()
	_ladle_not_in_the_flood()
	_bell_ring()
	_bell_jumped()
	_bell_cooldown_and_the_clock()
	_cart_ram_and_park()
	_cart_cooldown()
	_poles_swing()
	_nobody_stuck()
	_determinism()
	_cpu_dodges()
	_cpu_uses_them()
	print("UPGRADES TEST (foundry, clock, depot): ALL PASS" if fails == 0 else "UPGRADES TEST (foundry, clock, depot): %d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _check(name: String, cond: bool, info := "") -> void:
	print(("  ok    " if cond else "  FAIL  ") + name + ("" if info == "" else "  (" + info + ")"))
	if not cond: fails += 1

## A match on the stage: no items or props, hazards on (or off), no time limit.
func _match(stage: int, chars := [0, 1, -1, -1], seed := 404, hazards := 1, items := 0) -> SimState:
	var s := Sim.new_match(chars, seed, stage)
	Sim.set_rules(s, 0, items, hazards, 0)
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	return s

func _put(f: PackedInt32Array, x: int, y: int, z: int, face: int, grounded := true) -> void:
	f[D.F_X] = x; f[D.F_Y] = y; f[D.F_Z] = z; f[D.F_FACE] = face
	f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	f[D.F_GROUNDED] = 1 if grounded else 0
	f[D.F_STATE] = D.S_IDLE if grounded else D.S_AIR
	f[D.F_SFRAME] = 0
	f[D.F_HITSTOP] = 0
	f[D.F_HITSTUN] = 0

func _step(s: SimState, n: int, i0 := 0) -> void:
	for k in n: Sim.step(s, PackedByteArray([i0, 0, 0, 0]))

## P1 swings (Attack) and the sim runs on until object i's record changes (its blow landing on it), at most 40 ticks.
func _swing(s: SimState, i: int) -> void:
	var last := Sim.obj_last(s, i)
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	for k in 40:
		if Sim.obj_last(s, i) != last: return
		Sim.step(s, PackedByteArray(NONE))

func _in_box(p: Array, x: int, z: int, m: int) -> bool:
	return x > p[0] - m and x < p[1] + m and z > p[2] - m and z < p[3] + m

func _lever_pos() -> Array:
	return Stage.LAYOUTS[Stage.PH_FOUNDRY]["objs"][Stage.FOUNDRY_LADLE]["pos"]

func _knocked(f: PackedInt32Array) -> bool:
	return f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_HITSTUN, D.S_GETUP]

func _setup() -> void:
	# the Foundry: the ladle's lever; the channel clear of starts, hatches, props, vents and poles
	var f := _match(FOUNDRY)
	_check("the Foundry's objects: the ladle's lever", Sim.obj_count(f) == 1 and Stage.obj_index(f, "ladle") == Stage.FOUNDRY_LADLE \
			and Sim.obj_kind(f, Stage.FOUNDRY_LADLE) == D.OBJ_SWITCH and Stage.ladle_state(f) == 0)
	var fl: Dictionary = Stage.LAYOUTS[Stage.PH_FOUNDRY]
	var strip := [Stage.LADLE_STRIP[0], Stage.LADLE_STRIP[1], Stage.LADLE_STRIP[2], Stage.LADLE_STRIP[3]]
	var clear := true
	for st in fl["starts"]: if _in_box(strip, st[0], st[1], 600): clear = false
	for h in fl["hatches"]: if _in_box(strip, h[0], h[1], 700): clear = false
	for pr in fl["props"]: if _in_box(strip, pr[1], pr[2], 700): clear = false
	for v in fl["vents"]: if _in_box(strip, v[0], v[1], v[2]): clear = false
	for pl in fl["poles"]: if _in_box(strip, pl[0], pl[1], 700): clear = false
	for p in fl["plats"]: if p[5] == 1 and _in_box(strip, (p[0] + p[1]) / 2, (p[2] + p[3]) / 2, (p[1] - p[0]) / 2 + 200): clear = false
	var lp := _lever_pos()
	_check("the ladle's channel is clear of starts, hatches, props, vents, poles and blocks; its lever stands beside it", clear \
			and not Stage.in_ladle_strip(lp[0], lp[2], 0) and Stage.solid_at(f, lp[0], 200, lp[2]) < 0)
	Sim._set_phase(f, Stage.PH_MELT)
	_check("the melt has no lever (the floor is molten for good)", Sim.obj_count(f) == 0 and Stage.ladle_state(f) == 0)
	# the Square: the bell; its frame a solid block with nothing in it, in PH_MIDNIGHT too, and the same object list
	var c := _match(CLOCK)
	_check("the Square's objects: the bell", Sim.obj_count(c) == 1 and Stage.obj_index(c, "bell") == Stage.CLOCK_BELL and Stage.bell_state(c) == 0)
	var cl: Dictionary = Stage.LAYOUTS[Stage.PH_CLOCK]
	var ml: Dictionary = Stage.LAYOUTS[Stage.PH_MIDNIGHT]
	var bf: Array = cl["plats"][Stage.CLOCK_BELL_PLAT]
	var bclear: bool = bf[5] == 1 and ml["plats"][Stage.CLOCK_BELL_PLAT] == bf and is_same(cl["objs"], ml["objs"])
	for st in cl["starts"]: if _in_box(bf, st[0], st[1], 700): bclear = false
	for h in cl["hatches"]: if _in_box(bf, h[0], h[1], 800): bclear = false
	for pr in cl["props"]: if _in_box(bf, pr[1], pr[2], 800): bclear = false
	for pl in cl["poles"]: if _in_box(bf, pl[0], pl[1], 1500): bclear = false
	for p in ml["plats"]: if Stage.is_riser(p) and _in_box(bf, (p[0] + p[1]) / 2, (p[2] + p[3]) / 2, (p[1] - p[0]) / 2 + 500): bclear = false
	_check("the bell's frame: a solid block (in the midnight layout too), clear of starts, hatches, props, poles and hour stones", bclear)
	# the Depot: the cart; its two parking blocks, one there at a time; the track clear
	var d := _match(DEPOT)
	_check("the Depot's objects: the cart", Sim.obj_count(d) == 1 and Stage.obj_index(d, "cart") == Stage.DEPOT_CART and Stage.cart_state(d) == 0)
	var tp := Stage.tops(d)
	_check("the cart starts parked at the west end (its block there, none at the east end)", Stage.cart_x(d) == Stage.CART_WEST \
			and tp[Stage.CART_PLAT_W] == Stage.CART_TOP and tp[Stage.CART_PLAT_E] == Stage.NO_FLOOR)
	var dl: Dictionary = Stage.LAYOUTS[Stage.PH_DEPOT]
	var track := [Stage.TRACK[0], Stage.TRACK[1], Stage.TRACK[2], Stage.TRACK[3]]
	var tclear := true
	for st in dl["starts"]: if _in_box(track, st[0], st[1], 600): tclear = false
	for h in dl["hatches"]: if _in_box(track, h[0], h[1], 600): tclear = false
	for pr in dl["props"]: if _in_box(track, pr[1], pr[2], 700): tclear = false
	for dr in dl["drops"]: if _in_box(track, dr[0], dr[1], 900): tclear = false
	for pl in dl["poles"]: if _in_box(track, pl[0], pl[1], 700): tclear = false
	for b in dl["belts"]: if b[3] > Stage.TRACK[2] - 200 and b[2] < Stage.TRACK[3]: tclear = false
	_check("the track runs beside the belts, clear of starts, hatches, props, the crane's drops and poles", tclear)

## A pull: about a second of warning, then the iron pours in at the channel's +X end and runs along it: whoever is low
## in it is burned and bounced out (credited to the puller), the one at the +X end first; beside it, and the puller (in
## the channel), untouched.
func _ladle_pour() -> void:
	var s := _match(FOUNDRY, [0, 1, 2, 3], 411, 0)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var zm: int = (Stage.LADLE_STRIP[2] + Stage.LADLE_STRIP[3]) / 2
	var lp := _lever_pos()
	_put(b, -1800, 0, zm, 0)
	_put(c, -2600, 0, Stage.LADLE_STRIP[2] - 900, 0)
	_put(d, 2700, 0, zm, 0)
	_put(a, lp[0] - 800, 0, lp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.FOUNDRY_LADLE)
	var pulled := Sim.obj_last(s, Stage.FOUNDRY_LADLE)
	_check("a swing at the lever pulls it (P1's)", pulled > 0 and Sim.obj_field(s, Stage.FOUNDRY_LADLE, D.O_OWNER) == 0 and Stage.ladle_state(s) == 1)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var warn := 0
	var b_hit := -1
	var d_hit := -1
	for k in Stage.LADLE_WARN + Stage.LADLE_POUR + 10:
		_put(a, 200, 0, zm, 0)   # (the puller, standing in the channel)
		if b_hit < 0: _put(b, -1800, 0, zm, 0)
		if d_hit < 0: _put(d, 2700, 0, zm, 0)
		_put(c, -2600, 0, Stage.LADLE_STRIP[2] - 900, 0)
		Sim.step(s, PackedByteArray(NONE))
		if Stage.ladle_state(s) == 1: warn += 1
		if b_hit < 0 and b[D.F_HP] < hp[1]: b_hit = Stage.ladle_ago(s) - Stage.LADLE_WARN
		if d_hit < 0 and d[D.F_HP] < hp[3]: d_hit = Stage.ladle_ago(s) - Stage.LADLE_WARN
	_check("it tips for about a second first (the warning)", warn >= Stage.LADLE_WARN - 4, "%d ticks" % warn)
	_check("the pour burns whoever is in the channel, credited to the puller", b_hit >= 0 and d_hit >= 0 and b[D.F_LASTHITBY] == 0 and d[D.F_LASTHITBY] == 0,
			"+X end at pour tick %d, -X part at %d" % [d_hit, b_hit])
	_check("the iron runs along the channel from its +X end", d_hit >= 0 and b_hit > d_hit and b_hit <= Stage.LADLE_FLOW)
	_check("beside the channel: untouched; the puller in it: untouched", c[D.F_HP] == hp[2] and a[D.F_HP] == hp[0])
	_check("then it swings back upright and goes quiet", Stage.ladle_state(s) == 3 or Stage.ladle_state(s) == 0)
	# over it (feet higher than LADLE_H as it pours): missed
	var j := _match(FOUNDRY, [0, 1, -1, -1], 412, 0)
	var jb: PackedInt32Array = j.fighters[1]
	var jhp := jb[D.F_HP]
	_put(j.fighters[0], -6000, 0, -6000, 0)
	Sim.toggle_switch(j, Stage.FOUNDRY_LADLE, 0)
	for k in Stage.LADLE_WARN + Stage.LADLE_POUR:
		_put(jb, 0, Stage.LADLE_H + 200, zm, 0, false)
		Sim.step(j, PackedByteArray(NONE))
	_check("in the air over it: missed", jb[D.F_HP] == jhp)

## No second pull for its cooldown (12 s); then it pulls again.
func _ladle_cooldown() -> void:
	var s := _match(FOUNDRY, [0, 1, -1, -1], 421, 0)
	var lp := _lever_pos()
	_put(s.fighters[1], -6000, 0, -6000, 0)
	_put(s.fighters[0], lp[0] - 800, 0, lp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.FOUNDRY_LADLE)
	var first := Sim.obj_last(s, Stage.FOUNDRY_LADLE)
	_step(s, 300)
	_put(s.fighters[0], lp[0] - 800, 0, lp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.FOUNDRY_LADLE)
	var held := Sim.obj_last(s, Stage.FOUNDRY_LADLE) == first
	_step(s, 460)
	_put(s.fighters[0], lp[0] - 800, 0, lp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.FOUNDRY_LADLE)
	_check("no second pull during the cooldown; after it, another", first > 0 and held and Sim.obj_last(s, Stage.FOUNDRY_LADLE) != first)

## With hazards on, the lever is held whenever a pull would pour into the flood's warning, the flood or its draining
## away (or the furnace's burst): pulled at every chance through the first 65 s, it never pours while the floor floods,
## and it does pour the rest of the time. A pull just before the hold is fine; one in it isn't.
func _ladle_not_in_the_flood() -> void:
	var s := _match(FOUNDRY, [0, 1, -1, -1], 431, 1)
	var pours := 0
	var clash := 0
	var last := -1
	for t in Stage.FOUNDRY_TIME + 60:
		_put(s.fighters[0], -6000, 2300, 6000, 0)
		_put(s.fighters[1], 6000, 2300, -6000, 0)
		if s.stage_phase == Stage.PH_FOUNDRY: Sim.toggle_switch(s, Stage.FOUNDRY_LADLE, 0)
		Sim.step(s, PackedByteArray(NONE))
		if Sim.obj_last(s, Stage.FOUNDRY_LADLE) != last and Sim.obj_last(s, Stage.FOUNDRY_LADLE) >= 0:
			last = Sim.obj_last(s, Stage.FOUNDRY_LADLE)
			pours += 1
		if Stage.ladle_state(s) != 0 and Stage.flood_state(s) != 0: clash += 1
	_check("pulled at every chance: it pours between floods but never into one (or the burst)", pours >= 3 and clash == 0 and s.stage_phase == Stage.PH_MELT,
			"%d pours, %d ticks of ladle with the flood" % [pours, clash])
	var h := _match(FOUNDRY, [0, 1, -1, -1], 432, 1)
	h.stage_timer = Stage.FLOOD_WARN_AT - 100
	_step(h, 1)
	var in_hold := not Sim.toggle_switch(h, Stage.FOUNDRY_LADLE, 0)
	h.stage_timer = Stage.FLOOD_END + Stage.LADLE_DRAIN + 5
	_step(h, 3)
	var after := Sim.toggle_switch(h, Stage.FOUNDRY_LADLE, 0)
	var o := _match(FOUNDRY, [0, 1, -1, -1], 433, 0)
	o.stage_timer = Stage.FLOOD_WARN_AT - 100
	_step(o, 1)
	_check("held 1.7 s before the flood's warning, free once it has drained; with hazards off never held", in_hold and after and Sim.toggle_switch(o, Stage.FOUNDRY_LADLE, 0))

## A ring: after the wind-up the shockwave knocks down the one on the cobbles within its reach (credited to the ringer),
## not the one past it nor the ringer (right by it); the one up on the plinth near it is shaken off.
func _bell_ring() -> void:
	var s := _match(CLOCK, [0, 1, 2, 3], 441, 0)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var bx: int = Stage.BELL_AT[0]
	var bz: int = Stage.BELL_AT[1]
	_put(b, bx - 2500, 0, bz, 0)
	_put(c, bx - 5600, 0, bz, 0)
	_put(d, 1000, 1500, -1000, 0)
	_put(a, bx, 0, bz - 1250, 0)
	_step(s, 2)
	_swing(s, Stage.CLOCK_BELL)
	_check("a swing at the bell rings it (P1's)", Sim.obj_last(s, Stage.CLOCK_BELL) > 0 and Sim.obj_field(s, Stage.CLOCK_BELL, D.O_OWNER) == 0 and Stage.bell_state(s) == 1)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var wind := 0
	var b_hit := -1
	var d_hit := -1
	for k in Stage.BELL_WIND + Stage.BELL_WAVE + 40:
		if b_hit < 0: _put(b, bx - 2500, 0, bz, 0)
		_put(c, bx - 5600, 0, bz, 0)
		if Stage.bell_state(s) <= 1: _put(d, 1000, 1500, -1000, 0)
		Sim.step(s, PackedByteArray(NONE))
		if Stage.bell_state(s) == 1: wind += 1
		if b_hit < 0 and b[D.F_HP] < hp[1]: b_hit = Stage.bell_ago(s) - Stage.BELL_WIND
		if d_hit < 0 and d[D.F_HP] < hp[3]: d_hit = Stage.bell_ago(s) - Stage.BELL_WIND
	_check("it winds up for a moment first", wind >= Stage.BELL_WIND - 4, "%d ticks" % wind)
	_check("the shockwave knocks down whoever is on the cobbles within its reach, credited to the ringer", b_hit >= 0 and b_hit < Stage.BELL_WAVE \
			and b[D.F_LASTHITBY] == 0 and _knocked(b), "at wave tick %d" % b_hit)
	_check("past its reach: untouched; the ringer, right by it: untouched", c[D.F_HP] == hp[2] and a[D.F_HP] == hp[0])
	_check("the one on the plinth near it is shaken off it", d_hit == 0 and d[D.F_LASTHITBY] == 0 and (d[D.F_Y] < 1500 or d[D.F_GROUNDED] == 0 or _knocked(d)),
			"hit at %d, now at y %d" % [d_hit, d[D.F_Y]])

## In the air over the shockwave as it passes (feet over BELL_LOW): missed; with hazards off a ring still works.
func _bell_jumped() -> void:
	var s := _match(CLOCK, [0, 1, -1, -1], 451, 0)
	var b: PackedInt32Array = s.fighters[1]
	var hp := b[D.F_HP]
	_put(s.fighters[0], -6000, 0, -6000, 0)
	Sim.toggle_switch(s, Stage.CLOCK_BELL, 0)
	for k in Stage.BELL_WIND + Stage.BELL_WAVE + 5:
		_put(b, int(Stage.BELL_AT[0]) - 2000, Stage.BELL_LOW + 200, int(Stage.BELL_AT[1]), 0, false)
		Sim.step(s, PackedByteArray(NONE))
	_check("in the air over the shockwave: missed", b[D.F_HP] == hp)

## No second ring for its cooldown; with hazards on it's held while the clock strikes (rung at every chance through two
## sweeps and midnight it never rings with the hand, the stroke of twelve or the hour stones rising), and the same bell
## carries on through midnight.
func _bell_cooldown_and_the_clock() -> void:
	var s := _match(CLOCK, [0, 1, -1, -1], 461, 0)
	Sim.toggle_switch(s, Stage.CLOCK_BELL, 0)
	var first := Sim.obj_last(s, Stage.CLOCK_BELL)
	_step(s, 300)
	var held := not Sim.toggle_switch(s, Stage.CLOCK_BELL, 0)
	_step(s, 430)
	_check("no second ring during the cooldown; after it, another", held and Sim.toggle_switch(s, Stage.CLOCK_BELL, 0) and Sim.obj_last(s, Stage.CLOCK_BELL) != first)
	var c := _match(CLOCK, [0, 1, -1, -1], 462, 1)
	var rings := 0
	var clash := 0
	var last := -1
	var carried := true
	for t in Stage.CLOCK_TIME + Stage.MID_CYCLE + 60:
		_put(c.fighters[0], -6600, 2500, 4000, 0)
		_put(c.fighters[1], 6600, 2500, -4000, 0)
		Sim.toggle_switch(c, Stage.CLOCK_BELL, 0)
		var ph := c.stage_phase
		var before := Sim.obj_last(c, Stage.CLOCK_BELL)
		Sim.step(c, PackedByteArray(NONE))
		if ph == Stage.PH_CLOCK and c.stage_phase == Stage.PH_MIDNIGHT and Sim.obj_last(c, Stage.CLOCK_BELL) != before: carried = false
		if Sim.obj_last(c, Stage.CLOCK_BELL) != last and Sim.obj_last(c, Stage.CLOCK_BELL) >= 0:
			last = Sim.obj_last(c, Stage.CLOCK_BELL)
			rings += 1
		var bs := Stage.bell_state(c)
		if (bs == 1 or bs == 2) and (Stage.hand_state(c) != 0 or Stage.shift_warning(c) > 0 or (c.stage_phase == Stage.PH_MIDNIGHT and c.stage_timer < Stage.RISE_TICKS)):
			clash += 1
	_check("rung at every chance: it rings between the clock's strokes but never with them", rings >= 6 and clash == 0 and c.stage_phase == Stage.PH_MIDNIGHT,
			"%d rings, %d ticks of bell with the clock" % [rings, clash])
	var m := _match(CLOCK, [0, 1, -1, -1], 463, 0)
	Sim.toggle_switch(m, Stage.CLOCK_BELL, 0)
	var l0 := Sim.obj_last(m, Stage.CLOCK_BELL)
	var cd0 := Sim.obj_field(m, Stage.CLOCK_BELL, D.O_TIMER)
	Sim._set_phase(m, Stage.PH_MIDNIGHT)
	_check("the same bell carries on at midnight (its record kept)", carried and Sim.obj_last(m, Stage.CLOCK_BELL) == l0 and Sim.obj_field(m, Stage.CLOCK_BELL, D.O_TIMER) == cd0 \
			and Stage.bell_state(m) == 1)

## A hit from the track: after the horn the cart rolls east, ramming the one on the track ahead (knocked down along it,
## credited to the sender); beside the track and behind it: untouched; the sender, on the track: untouched. It parks at
## the east end (its block there, none at the west end), stays, and the next hit sends it back.
func _cart_ram_and_park() -> void:
	var s := _match(DEPOT, [0, 1, 2, 3], 471, 0)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var cz := Stage.CART_Z
	_put(b, 0, 0, cz, 0)
	_put(c, 0, 0, Stage.TRACK[3] + 800, 0)
	_put(d, Stage.TRACK[0] - 500, 0, cz, 0)
	_put(a, Stage.CART_WEST + Stage.CART_HL + 600, 0, cz, 3072)
	_step(s, 2)
	_swing(s, Stage.DEPOT_CART)
	_check("a swing at the cart sends it (P1's), east", Sim.obj_last(s, Stage.DEPOT_CART) > 0 and Sim.obj_field(s, Stage.DEPOT_CART, D.O_OWNER) == 0 \
			and Stage.cart_state(s) == 1 and Stage.cart_dir(s) == 1)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var horn := 0
	var b_hit := -1
	var bvx := 0
	var parked_w := true
	for k in Stage.CART_WARN + Stage.CART_ROLL + 10:
		_put(a, -3000, 0, cz, 3072)
		if b_hit < 0: _put(b, 0, 0, cz, 0)
		_put(c, 0, 0, Stage.TRACK[3] + 800, 0)
		_put(d, Stage.TRACK[0] - 500, 0, cz, 0)
		Sim.step(s, PackedByteArray(NONE))
		if Stage.cart_state(s) == 1:
			horn += 1
			if Stage.tops(s)[Stage.CART_PLAT_W] != Stage.CART_TOP: parked_w = false
		if b_hit < 0 and b[D.F_HP] < hp[1]:
			b_hit = Stage.cart_ago(s) - Stage.CART_WARN
			bvx = b[D.F_VX]
	_check("the horn sounds for about a second first (the cart still parked, solid)", horn >= Stage.CART_WARN - 4 and parked_w, "%d ticks" % horn)
	_check("it rams whoever is on the track ahead, knocked along it, credited to the sender", b_hit > 0 and b_hit <= Stage.CART_ROLL and bvx > 0 \
			and b[D.F_LASTHITBY] == 0 and _knocked(b), "at roll tick %d" % b_hit)
	_check("beside the track, behind the cart and the sender on the track: untouched", c[D.F_HP] == hp[2] and d[D.F_HP] == hp[3] and a[D.F_HP] == hp[0])
	_step(s, 300)
	var tp := Stage.tops(s)
	_check("it parks at the east end and stays (its block there, none at the west end)", Stage.cart_state(s) == 0 and Stage.cart_x(s) == Stage.CART_EAST \
			and tp[Stage.CART_PLAT_E] == Stage.CART_TOP and tp[Stage.CART_PLAT_W] == Stage.NO_FLOOR)
	var inside := false
	for f in s.fighters:
		if f[D.F_ACTIVE] == 1 and Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: inside = true
	_check("nobody is left inside the parked cart", not inside)
	_put(a, Stage.CART_EAST - Stage.CART_HL - 600, 0, cz, 1024)
	_step(s, 2)
	_swing(s, Stage.DEPOT_CART)
	var back := Stage.cart_dir(s) == -1 and Stage.cart_state(s) == 1
	_step(s, Stage.CART_WARN + Stage.CART_ROLL + 5)
	tp = Stage.tops(s)
	_check("the next hit sends it back west, where it parks again", back and Stage.cart_x(s) == Stage.CART_WEST and tp[Stage.CART_PLAT_W] == Stage.CART_TOP \
			and tp[Stage.CART_PLAT_E] == Stage.NO_FLOOR)
	# a body standing where it parks as it arrives is pushed out of the block
	var e := _match(DEPOT, [0, 1, -1, -1], 472, 0)
	_put(e.fighters[0], -6000, 0, -6000, 0)
	Sim.toggle_switch(e, Stage.DEPOT_CART, -1)
	var ef: PackedInt32Array = e.fighters[1]
	for k in Stage.CART_WARN + Stage.CART_ROLL + 40:
		if k < Stage.CART_WARN + Stage.CART_ROLL - 1: _put(ef, Stage.CART_EAST + 600, Stage.CART_TOP - 100, Stage.CART_Z, 0, false)
		Sim.step(e, PackedByteArray(NONE))
	_check("whoever is where it parks isn't left inside it", Stage.solid_at(e, ef[D.F_X], ef[D.F_Y], ef[D.F_Z]) < 0, "at %d, %d, %d" % [ef[D.F_X], ef[D.F_Y], ef[D.F_Z]])

## No second send during its cooldown (7 s).
func _cart_cooldown() -> void:
	var s := _match(DEPOT, [0, 1, -1, -1], 481, 0)
	_put(s.fighters[1], 6000, 0, -7000, 0)
	_step(s, 2)
	Sim.toggle_switch(s, Stage.DEPOT_CART, 0)
	var first := Sim.obj_last(s, Stage.DEPOT_CART)
	_step(s, 200)
	var held := not Sim.toggle_switch(s, Stage.DEPOT_CART, 0)
	_step(s, 230)
	_check("no second send during the cooldown; after it, back the other way", first > 0 and held and Sim.toggle_switch(s, Stage.DEPOT_CART, 0) and Stage.cart_dir(s) == -1)

## Running and jumping into a pole on each stage still swings you round it (the new pole models are only looks).
func _poles_swing() -> void:
	for st in [FOUNDRY, CLOCK, DEPOT]:
		var s := _match(st, [0, 1, -1, -1], 491 + st, 0)
		var pl: Array = Stage.layout(s)["poles"][0]
		var f: PackedInt32Array = s.fighters[0]
		_put(s.fighters[1], 6000, 0, 7000, 0)
		_put(f, pl[0], 0, pl[1] - 1900, 0)
		var grabbed := false
		for k in 60:
			Sim.step(s, PackedByteArray([D.IN_UP | (D.IN_JUMP if k == 0 else 0), 0, 0, 0]))
			if f[D.F_STATE] == D.S_POLE: grabbed = true; break
		_check("stage %d: running and jumping into a pole swings you round it" % st, grabbed)

## Four CPUs brawling on each stage with the toys set off now and then: nobody is ever stuck inside the bell's frame or
## the parked cart (3 ticks running), or off the arena.
func _nobody_stuck() -> void:
	for st in [FOUNDRY, CLOCK, DEPOT]:
		var s := Sim.new_match([0, 1, 2, 3], 501 + st, st)
		Sim.set_rules(s, 0, 2, 1, 0)
		var bots := []
		for p in 4:
			var b := CpuBot.new(p, 41 + p); b.level = 0.7; bots.append(b)
		var run := [0, 0, 0, 0]
		var stuck := 0
		var out := 0
		var used := 0
		var last := -1
		for t in 3600:
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			_poke(s, st, t)
			Sim.step(s, inp)
			if Sim.obj_count(s) > 0 and Sim.obj_last(s, 0) != last:
				last = Sim.obj_last(s, 0)
				if Sim.obj_field(s, 0, D.O_OWNER) >= 0 and Sim.obj_field(s, 0, D.O_OWNER) < 4: used += 1
			for p in 4:
				var f: PackedInt32Array = s.fighters[p]
				if f[D.F_ACTIVE] == 0: continue
				if Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0:
					run[p] += 1
					if run[p] == 3: stuck += 1
				else: run[p] = 0
				if absi(f[D.F_X]) > Stage.half(s) or absi(f[D.F_Z]) > Stage.half(s) or f[D.F_Y] < -100: out += 1
		_check("stage %d: CPUs brawling with the toy going off: never stuck in a block, never off the arena" % st, stuck == 0 and out == 0,
				"stuck %d, out %d, set off by a CPU %d times" % [stuck, out, used])

## (_nobody_stuck, _determinism) each stage's toy set off at fixed ticks (by seat 2).
func _poke(s: SimState, st: int, t: int) -> void:
	if st == FOUNDRY and (t == 420 or t == 1500) and s.stage_phase == Stage.PH_FOUNDRY: Sim.toggle_switch(s, Stage.FOUNDRY_LADLE, 2)
	if st == CLOCK and (t == 450 or t == 1500 or t == 3000): Sim.toggle_switch(s, Stage.CLOCK_BELL, 2)
	if st == DEPOT and (t == 420 or t == 1100 or t == 2000): Sim.toggle_switch(s, Stage.DEPOT_CART, 2)

## Four CPUs on each stage with the toy set off mid-run: the same inputs give the same checksums, and a clone taken at
## tick 500 (mid-pour, mid-ring, mid-roll) and stepped with the same inputs stays in step.
func _determinism() -> void:
	for st in [FOUNDRY, CLOCK, DEPOT]:
		var sums := []
		var mid := ""
		for run in 2:
			var s := Sim.new_match([0, 1, 2, 3], 530 + st, st)
			Sim.set_rules(s, 0, 2, 1, 0)
			var bots := []
			for p in 4:
				var b := CpuBot.new(p, 61 + p); b.level = 0.8; bots.append(b)
			var snap: SimState = null
			var log_in := []
			for t in 2400:
				if t == 500:
					snap = s.clone()
					mid = "ladle %d, bell %d, cart %d" % [Stage.ladle_state(s), Stage.bell_state(s), Stage.cart_state(s)]
				_poke(s, st, t)
				var inp := PackedByteArray([0, 0, 0, 0])
				for p in 4: inp[p] = bots[p].next_input(s)
				if t >= 500: log_in.append(inp)
				Sim.step(s, inp)
			if run == 0:
				for k in log_in.size():
					_poke(snap, st, k + 500)
					Sim.step(snap, log_in[k])
				_check("stage %d: a clone from mid-run (%s), stepped with the same inputs, stays in step" % [st, mid], snap.checksum() == s.checksum())
			sums.append(s.checksum())
		_check("stage %d: the same inputs give the same match" % st, sums[0] == sums[1])

## A good CPU caught by each toy's warning gets clear (out of the channel, over the shockwave, off the track), most of
## the time.
func _cpu_dodges() -> void:
	var got := [0, 0, 0]
	var tries := 6
	var zm: int = (Stage.LADLE_STRIP[2] + Stage.LADLE_STRIP[3]) / 2
	for k in tries:
		var f := _match(FOUNDRY, [0, 1, -1, -1], 540 + k, 0)
		var fb := CpuBot.new(0, 80 + k)
		fb.level = 1.0
		_put(f.fighters[0], -2800 + 900 * k, 0, zm + (k % 3 - 1) * 300, 0)
		_put(f.fighters[1], -6000, 0, -6000, 0)
		var fhp: int = f.fighters[0][D.F_HP]
		Sim.toggle_switch(f, Stage.FOUNDRY_LADLE, 1)
		for t in Stage.LADLE_WARN + Stage.LADLE_POUR:
			Sim.step(f, PackedByteArray([fb.next_input(f), 0, 0, 0]))
		if f.fighters[0][D.F_HP] == fhp: got[0] += 1
		var c := _match(CLOCK, [0, 1, -1, -1], 550 + k, 0)
		var cb := CpuBot.new(0, 90 + k)
		cb.level = 1.0
		var ang := (3500 + 300 * k) & 4095
		var rr := 1500 + 450 * k
		_put(c.fighters[0], int(Stage.BELL_AT[0]) + rr * FX.sin_q(ang) / 4096, 0, int(Stage.BELL_AT[1]) + rr * FX.cos_q(ang) / 4096, 0)
		_put(c.fighters[1], -6600, 0, -6600, 0)
		var chp: int = c.fighters[0][D.F_HP]
		Sim.toggle_switch(c, Stage.CLOCK_BELL, 1)
		for t in Stage.BELL_WIND + Stage.BELL_WAVE + 5:
			Sim.step(c, PackedByteArray([cb.next_input(c), 0, 0, 0]))
		if c.fighters[0][D.F_HP] == chp: got[1] += 1
		var d := _match(DEPOT, [0, 1, -1, -1], 560 + k, 0)
		var db := CpuBot.new(0, 100 + k)
		db.level = 1.0
		_put(d.fighters[0], -3000 + 1300 * k, 0, Stage.CART_Z + (k % 3 - 1) * 300, 0)
		_put(d.fighters[1], 6000, 0, -7000, 0)
		var dhp: int = d.fighters[0][D.F_HP]
		Sim.toggle_switch(d, Stage.DEPOT_CART, 1)
		for t in Stage.CART_WARN + Stage.CART_ROLL + 5:
			Sim.step(d, PackedByteArray([db.next_input(d), 0, 0, 0]))
		if d.fighters[0][D.F_HP] == dhp: got[2] += 1
	_check("a CPU in the ladle's channel gets out before the pour", got[0] >= tries - 1, "%d of %d" % [got[0], tries])
	_check("a CPU near the bell gets over (or clear of) its shockwave", got[1] >= tries - 1, "%d of %d" % [got[1], tries])
	_check("a CPU on the cart's track gets off it before it comes", got[2] >= tries - 1, "%d of %d" % [got[2], tries])

## Now and then a CPU near the lever / bell / cart sets it off at a foe it would catch.
func _cpu_uses_them() -> void:
	var used := [0, 0, 0]
	var zm: int = (Stage.LADLE_STRIP[2] + Stage.LADLE_STRIP[3]) / 2
	for k in 8:
		var f := _match(FOUNDRY, [0, 1, -1, -1], 570 + k, 0)
		var fb := CpuBot.new(0, 110 + k)
		fb.level = 1.0
		var lp := _lever_pos()
		_put(f.fighters[0], lp[0] + 2500, 0, lp[2] - 2000, 3072)
		for t in 300:
			_put(f.fighters[1], -1500, 0, zm, 0)
			Sim.step(f, PackedByteArray([fb.next_input(f), 0, 0, 0]))
		if Sim.obj_field(f, Stage.FOUNDRY_LADLE, D.O_OWNER) == 0: used[0] += 1
		var c := _match(CLOCK, [0, 1, -1, -1], 580 + k, 0)
		var cb := CpuBot.new(0, 120 + k)
		cb.level = 1.0
		_put(c.fighters[0], int(Stage.BELL_AT[0]) - 3000, 0, int(Stage.BELL_AT[1]) - 3500, 0)
		for t in 300:
			_put(c.fighters[1], int(Stage.BELL_AT[0]) + 2500, 0, int(Stage.BELL_AT[1]) - 1500, 0)
			Sim.step(c, PackedByteArray([cb.next_input(c), 0, 0, 0]))
		if Sim.obj_field(c, Stage.CLOCK_BELL, D.O_OWNER) == 0: used[1] += 1
		var d := _match(DEPOT, [0, 1, -1, -1], 590 + k, 0)
		var db := CpuBot.new(0, 130 + k)
		db.level = 1.0
		_put(d.fighters[0], Stage.CART_WEST + 1500, 0, Stage.CART_Z - 2500, 0)
		for t in 300:
			_put(d.fighters[1], 1500, 0, Stage.CART_Z, 0)
			Sim.step(d, PackedByteArray([db.next_input(d), 0, 0, 0]))
		if Sim.obj_field(d, Stage.DEPOT_CART, D.O_OWNER) == 0: used[2] += 1
	_check("a CPU by the lever with a foe in the channel sometimes pulls it", used[0] >= 1, "%d of 8" % used[0])
	_check("a CPU by the bell with a foe near it sometimes rings it", used[1] >= 1, "%d of 8" % used[1])
	_check("a CPU by the cart with a foe on the track sometimes sends it", used[2] >= 1, "%d of 8" % used[2])
