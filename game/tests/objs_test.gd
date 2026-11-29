extends SceneTree
## Headless checks for the interactive stage objects (switches, breakable bridges, launch pads, zip lines), on the
## test-only Object Lab layout (Stage.PH_LAB). usage: godot --headless --path . --script res://tests/objs_test.gd

const NONE := [0, 0, 0, 0]
const SWITCH := 0
const BRIDGE := 1
const PAD := 2
const ZIP := 3
const VENT := 4

var fails := 0

func _init():
	FighterDB.roster_file = "res://tests/sim_roster.json"   # index 0 = fast set, 1 = heavy set
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_existing_stages_have_none()
	_lab_setup()
	_switch()
	_bridge()
	_pad()
	_vent()
	_zip_ride()
	_zip_knocked_off()
	_clone_and_checksum()
	_rollback()
	_lab_soak()
	print("OBJS TEST: ALL PASS" if fails == 0 else "OBJS TEST: %d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _check(name: String, cond: bool, info := "") -> void:
	print(("  ok    " if cond else "  FAIL  ") + name + ("" if info == "" else "  (" + info + ")"))
	if not cond: fails += 1

## A two-fighter match moved into the Object Lab: no items, hazards on, no time limit, fighters parked out of the way.
func _lab() -> SimState:
	var s := Sim.new_match([0, 1, -1, -1], 4242, 0)
	Sim.set_rules(s, 0, 0, 1, 0)
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	Sim._set_phase(s, Stage.PH_LAB)
	_put(s.fighters[0], -2500, 0, 6500, 1024)
	_put(s.fighters[1], 2500, 0, 6500, 3072)
	return s

func _put(f: PackedInt32Array, x: int, y: int, z: int, face: int, grounded := true) -> void:
	f[D.F_X] = x; f[D.F_Y] = y; f[D.F_Z] = z; f[D.F_FACE] = face
	f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	f[D.F_GROUNDED] = 1 if grounded else 0
	f[D.F_STATE] = D.S_IDLE if grounded else D.S_AIR
	f[D.F_SFRAME] = 0
	f[D.F_HITSTOP] = 0
	f[D.F_HITSTUN] = 0

func _step(s: SimState, n: int, i0 := 0, i1 := 0) -> void:
	for k in n: Sim.step(s, PackedByteArray([i0, i1, 0, 0]))

func _existing_stages_have_none() -> void:
	var clean := true
	# (the upgraded old stages have some too: Skyhook Dock's winch and zip line, the galleon's helm, Castaway Island's
	# X: tests/old_upgrades_test.gd; the foundry's ladle, the square's bell, the depot's cart: tests/old_upgrades2_test.gd;
	# the ruins' idol, the observatory's cannon, the arcade's bumpers: tests/old_upgrades3_test.gd)
	var upgraded := [Stage.PH_DOCK, Stage.PH_SHIP, Stage.PH_ISLAND, Stage.PH_FOUNDRY, Stage.PH_CLOCK, Stage.PH_MIDNIGHT, Stage.PH_DEPOT,
			Stage.PH_RUINS, Stage.PH_FROST, Stage.PH_ARCADE, Stage.PH_TILT]
	for ph in Stage.LAYOUTS:
		if ph != Stage.PH_LAB and ph != Stage.PH_RAIL and ph != Stage.PH_MANOR and ph != Stage.PH_CANOPY and ph != Stage.PH_SCRAP and ph != Stage.PH_AQUA and not ph in upgraded and Stage.LAYOUTS[ph].has("objs"): clean = false
	var empty := true
	for st in Stage.STAGES.size():
		if st <= 7: continue   # (Skyhook Dock, Stormbreak Galleon: tests/old_upgrades_test.gd; the Foundry, the Square, the Depot: old_upgrades2_test.gd;
							   #  the Ruins, Frostpeak, the Arcade: old_upgrades3_test.gd)
		if st == Stage.RAIL_STAGE or st == Stage.MANOR_STAGE or st == Stage.CANOPY_STAGE or st == Stage.SCRAP_STAGE or st == Stage.AQUA_STAGE: continue   # (built on them: tests/rail_test.gd, manor_test.gd, canopy_test.gd, scrap_test.gd, aqua_test.gd)
		var s := Sim.new_match([0, 1, -1, -1], 9, st)
		_step(s, 30)
		if not s.objs.is_empty(): empty = false
	_check("layouts before Rail Runner declare no objects and their matches have none", clean and empty)

func _lab_setup() -> void:
	var s := _lab()
	var ok := Sim.obj_count(s) == 5 and Sim.obj_kind(s, SWITCH) == D.OBJ_SWITCH and Sim.obj_kind(s, BRIDGE) == D.OBJ_BRIDGE \
			and Sim.obj_kind(s, PAD) == D.OBJ_PAD and Sim.obj_kind(s, ZIP) == D.OBJ_ZIP
	_check("lab objects set up from the layout", ok, "count %d" % Sim.obj_count(s))
	_check("Stage.obj_index finds objects by name", Stage.obj_index(s, "bridge") == BRIDGE and Stage.obj_index(s, "nope") == -1)
	_check("bridge starts whole with its hp", Sim.obj_state(s, BRIDGE) == 0 and Sim.obj_field(s, BRIDGE, D.O_HP) == 3 and not Stage.plat_broken(s, 0))
	_check("zip length worked out", Sim.obj_field(s, ZIP, D.O_A) == FX.isqrt(12000 * 12000 + 2000 * 2000))

## One swing flips the switch once; swings during its cooldown don't; a swing after it flips it back.
func _switch() -> void:
	var s := _lab()
	var f: PackedInt32Array = s.fighters[0]
	_put(f, -5700, 0, 0, 1024)
	_step(s, 3)
	var toggles := 0
	var last := Sim.obj_state(s, SWITCH)
	var toggle_tick := -1
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	for k in 60:
		Sim.step(s, PackedByteArray(NONE))
		var st := Sim.obj_state(s, SWITCH)
		if st != last:
			toggles += 1
			last = st
			if toggle_tick < 0: toggle_tick = s.frame
	_check("a swing flips the switch exactly once", toggles == 1 and last == 1, "toggles %d" % toggles)
	_check("switch remembers who and when", Sim.obj_field(s, SWITCH, D.O_OWNER) == 0 and Sim.obj_last(s, SWITCH) == toggle_tick and Sim.switch_on(s, SWITCH))
	# swings inside the cooldown: touch it, but no flip
	_step(s, 40)
	var s2 := s.clone()
	var cd_ok := Sim.toggle_switch(s2, SWITCH, 1)   # (flip it by hand to start a cooldown)
	var t0 := s2.frame
	var touched := false
	var flips := 0
	var lst := Sim.obj_state(s2, SWITCH)
	var g: PackedInt32Array = s2.fighters[0]
	for k in 16:
		Sim.step(s2, PackedByteArray([D.IN_ATTACK if k % 4 == 0 else 0, 0, 0, 0]))
		if g[D.F_STATE] == D.S_ATTACK and (g[D.F_HITMASK] & Sim.OBJ_BIT) != 0 and s2.frame - g[D.F_SFRAME] > t0: touched = true
		if Sim.obj_state(s2, SWITCH) != lst:
			flips += 1
			lst = Sim.obj_state(s2, SWITCH)
	_check("no flip within the cooldown (though swings touched it)", cd_ok and touched and flips == 0, "touched %s flips %d" % [touched, flips])
	_check("toggle_switch refuses while cooling down", not Sim.toggle_switch(s2, SWITCH, 1))
	# after the cooldown, a new swing flips it back
	_step(s, 60)
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	_step(s, 40)
	_check("a swing after the cooldown flips it back", Sim.obj_state(s, SWITCH) == 0)

## Three swings break the walkway; whoever stands on it falls; it comes back after "rebuild" ticks.
func _bridge() -> void:
	var s := _lab()
	var a: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[1]
	_put(a, -700, 2000, 600, 3072)     # on the walkway, swinging away from the other one
	_put(v, 900, 2000, -500, 3072)
	_step(s, 3)
	var hps := []
	for sw in 3:
		_put(a, -700, 2000, 600, 3072)   # (back to the same spot: the jab steps forward)
		Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
		for k in 45:
			Sim.step(s, PackedByteArray(NONE))
			if Sim.obj_state(s, BRIDGE) == 1: break
		hps.append(Sim.obj_field(s, BRIDGE, D.O_HP))
	var broke_at := Sim.obj_last(s, BRIDGE)
	_check("each swing takes one hit off the bridge, the third breaks it", hps == [2, 1, 0] and Sim.obj_state(s, BRIDGE) == 1, str(hps))
	_check("broken: no surface, top NO_FLOOR, plat_broken", Stage.plat_broken(s, 0) and Stage.tops(s)[0] == Stage.NO_FLOOR \
			and Stage.surface_below(s, 0, 0, 3000) == 0)
	var fell := false
	for k in 90:
		Sim.step(s, PackedByteArray(NONE))
		if v[D.F_Y] == 0 and v[D.F_GROUNDED] == 1: fell = true; break
	_check("the fighter standing on it falls to the floor", fell, "y %d" % v[D.F_Y])
	var rebuilt_at := -1
	for k in 400:
		Sim.step(s, PackedByteArray(NONE))
		if Sim.obj_state(s, BRIDGE) == 0: rebuilt_at = s.frame; break
	_check("it is rebuilt after its rebuild time", rebuilt_at - broke_at == 300 and Sim.obj_field(s, BRIDGE, D.O_HP) == 3, "after %d" % (rebuilt_at - broke_at))
	_check("rebuilt: a surface again (cache follows)", not Stage.plat_broken(s, 0) and Stage.tops(s)[0] == 2000 and Stage.surface_below(s, 0, 0, 3000) == 2000)
	# a hazard can chip it too
	Sim.hurt_obj(s, BRIDGE, 2, -1)
	_check("hurt_obj (hazards) chips it", Sim.obj_field(s, BRIDGE, D.O_HP) == 1 and Sim.obj_field(s, BRIDGE, D.O_OWNER) == -1)

## A grounded fighter on the pad is thrown up; the pad then rests for its cooldown before throwing anyone else.
func _pad() -> void:
	var s := _lab()
	var f: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	_put(f, -5000, 0, 3800, 0)
	Sim.step(s, PackedByteArray(NONE))
	var t_launch := Sim.obj_last(s, PAD)
	var launched: bool = f[D.F_STATE] == D.S_AIR and f[D.F_GROUNDED] == 0 and f[D.F_VY] > 0
	_step(s, 10)
	_check("the pad launches a grounded fighter upward", launched and f[D.F_Y] > 1000 and Sim.obj_field(s, PAD, D.O_OWNER) == 0, "y %d" % f[D.F_Y])
	_put(g, -4800, 0, 4200, 0)   # someone else steps on while it rests
	var second := -1
	for k in 80:
		Sim.step(s, PackedByteArray(NONE))
		if g[D.F_GROUNDED] == 0 and second < 0: second = s.frame
	_check("no second launch until the cooldown is over", second - t_launch >= 60 and second - t_launch <= 62, "after %d" % (second - t_launch))
	# out of the box, or in the air: nothing
	var s2 := _lab()
	var h: PackedInt32Array = s2.fighters[0]
	_put(h, -3900, 0, 3800, 0)
	_step(s2, 5)
	_check("a fighter beside the pad stays put", h[D.F_GROUNDED] == 1 and Sim.obj_last(s2, PAD) == -1)

## The vent-style pad only works in its window of the cycle (and not with hazards off).
func _vent() -> void:
	var s := _lab()
	var f: PackedInt32Array = s.fighters[0]
	_put(f, 5000, 0, 3800, 0)
	var first := -1
	var state_before := 1
	for k in 320:
		Sim.step(s, PackedByteArray(NONE))
		if s.stage_timer == 299: state_before = Sim.obj_state(s, VENT)
		if f[D.F_GROUNDED] == 0 and first < 0: first = s.stage_timer
	_check("the vent stays shut until its window, then throws", state_before == 0 and first == 300, "first at %d" % first)
	var s2 := _lab()
	Sim.set_rules(s2, 0, 0, 0, 0)
	var g: PackedInt32Array = s2.fighters[0]
	_put(g, 5000, 0, 3800, 0)
	_step(s2, 400)
	_check("hazards off: the vent never throws", g[D.F_GROUNDED] == 1 and Sim.obj_last(s2, VENT) == -1)

## Grab the zip line with Action in the air, ride it downhill, drop off at the end.
func _zip_ride() -> void:
	var s := _lab()
	var f: PackedInt32Array = s.fighters[0]
	var hh: int = FighterDB.defs[f[D.F_CHAR]]["hurt_height"]
	_put(f, -3000, 3500 - hh - 200 - 100, -5000, 1024, false)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	var grabbed: bool = f[D.F_STATE] == D.S_ZIP and f[D.F_POLE] == ZIP
	_check("Action in the air by the line grabs it", grabbed, "state %d" % f[D.F_STATE])
	var x0 := f[D.F_X]
	var y0 := f[D.F_Y]
	_step(s, 20)
	_check("it slides downhill along the line", f[D.F_STATE] == D.S_ZIP and f[D.F_X] > x0 + 1000 and f[D.F_Y] < y0 and f[D.F_Z] == -5000,
			"dx %d dy %d" % [f[D.F_X] - x0, f[D.F_Y] - y0])
	var off_x := 0
	for k in 300:
		Sim.step(s, PackedByteArray(NONE))
		if f[D.F_STATE] != D.S_ZIP: off_x = f[D.F_X]; break
	_check("it drops off at the end", f[D.F_STATE] == D.S_AIR and off_x >= 5900 and f[D.F_POLE] == -1, "x %d" % off_x)
	var landed := false
	for k in 120:
		Sim.step(s, PackedByteArray(NONE))
		if f[D.F_GROUNDED] == 1: landed = true; break
	_check("and lands on the floor", landed)
	# a grounded fighter can't grab it, and Jump hops off
	var s2 := _lab()
	var g: PackedInt32Array = s2.fighters[0]
	_put(g, -3000, 3500 - hh - 200, -5000, 1024, false)
	Sim.step(s2, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step(s2, 10)
	Sim.step(s2, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
	_check("Jump hops off the line", g[D.F_STATE] == D.S_AIR and g[D.F_VY] > 0 and g[D.F_POLECD] > 0)
	var s3 := _lab()
	var h: PackedInt32Array = s3.fighters[0]
	_put(h, -3000, 3500 - hh - 200, -5000, 1024, false)
	Sim.step(s3, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step(s3, 10)
	Sim.step(s3, PackedByteArray([D.IN_DOWN, 0, 0, 0]))
	_check("Down lets go", h[D.F_STATE] == D.S_AIR and h[D.F_VY] <= 0 and h[D.F_POLE] == -1, "state %d vy %d" % [h[D.F_STATE], h[D.F_VY]])

## A rider hit by an attack is knocked off the line.
func _zip_knocked_off() -> void:
	var s := _lab()
	var f: PackedInt32Array = s.fighters[0]
	var a: PackedInt32Array = s.fighters[1]
	var hh: int = FighterDB.defs[f[D.F_CHAR]]["hurt_height"]
	_put(f, -3000, 3500 - hh - 200, -5000, 1024, false)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step(s, 8)
	var rode: bool = f[D.F_STATE] == D.S_ZIP
	_put(a, f[D.F_X] + 700, f[D.F_Y], -5000, 3072, false)
	var hp0 := f[D.F_HP]
	Sim.step(s, PackedByteArray([0, D.IN_ATTACK, 0, 0]))
	var off := false
	for k in 30:
		Sim.step(s, PackedByteArray(NONE))
		if f[D.F_STATE] != D.S_ZIP: off = true; break
	_check("a hit knocks the rider off", rode and off and f[D.F_HP] < hp0 and f[D.F_POLE] == -1 and f[D.F_STATE] != D.S_ZIP,
			"state %d hp %d->%d" % [f[D.F_STATE], hp0, f[D.F_HP]])

func _clone_and_checksum() -> void:
	var s := _lab()
	s.fighters[0][D.F_X] = -5700; s.fighters[0][D.F_Z] = 0; s.fighters[0][D.F_FACE] = 1024
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	_step(s, 20)
	Sim.hurt_obj(s, BRIDGE, 1, 1)
	var c := s.clone()
	_check("clone() copies objs", c.objs == s.objs and c.checksum() == s.checksum() and not c.objs.is_empty())
	c.objs[D.O_SIZE * BRIDGE + D.O_HP] -= 1
	_check("clone's objs are its own", s.objs[D.O_SIZE * BRIDGE + D.O_HP] == 2)
	_check("checksum() changes when an object changes", c.checksum() != s.checksum())

## Rollback: clone mid-sequence, step both with the same inputs: same checksums every tick.
func _rollback() -> void:
	var s := _lab()
	var f: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	var hh: int = FighterDB.defs[f[D.F_CHAR]]["hurt_height"]
	_put(f, -5700, 0, 0, 1024)          # at the switch
	_put(g, -5000, 0, 3800, 0)          # on the pad
	Sim.hurt_obj(s, BRIDGE, 3, -1)      # (the bridge comes back during the run)
	var script := []
	for t in 700:
		var i0 := D.IN_ATTACK if t % 40 == 0 and t < 120 else 0
		if t == 120: i0 = D.IN_ACTION
		if t == 230: i0 = D.IN_ACTION
		var i1 := D.IN_JUMP if t % 90 == 45 else 0
		script.append(PackedByteArray([i0, i1, 0, 0]))
	var c: SimState = null
	var same := true
	var events := 0
	for t in 700:
		if t == 120: _put(f, -3000, 3500 - hh - 200, -5000, 1024, false)   # by the zip line (it rides it through the clone)
		if t == 150: c = s.clone()
		Sim.step(s, script[t])
		if c != null:
			Sim.step(c, script[t])
			if c.checksum() != s.checksum(): same = false
	for i in Sim.obj_count(s):
		if Sim.obj_last(s, i) >= 0: events += 1
	_check("rollback: a clone stepped with the same inputs stays in step", same and c.objs == s.objs, "%d objects saw events" % events)

## CPUs brawling in the lab for a while: no script errors, nobody out of bounds.
func _lab_soak() -> void:
	var s := Sim.new_match([0, 1, 0, 1], 99, 0)
	Sim.set_rules(s, 0, 2, 1, 0)
	Sim._set_phase(s, Stage.PH_LAB)
	var bots := []
	for p in 4:
		var b := CpuBot.new(p, 31 + p); b.level = 0.85; bots.append(b)
	var ok := true
	for t in 3000:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		Sim.step(s, inp)
		if s.stage_phase != Stage.PH_LAB: break   # (a new round goes back to the dock)
		for f in s.fighters:
			if absi(f[D.F_X]) > 8200 or absi(f[D.F_Z]) > 8200 or f[D.F_Y] < -100: ok = false
	_check("CPUs brawl in the lab without leaving it", ok)
