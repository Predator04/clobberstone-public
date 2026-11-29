extends SceneTree
## Tidewater Aquarium (Stage.PH_AQUA, stage Stage.AQUA_STAGE): a hit on the red valve floods the hall for about 10 s
## (a gurgle first, the water rising, staying, draining) and it can't be turned again till its cooldown is over; while
## flooded, running is slower, jumps float and a circular current carries whoever stands on the floor round the hall
## (walking gets you out of it). Hits crack a fish tank and the sixth (or a bomb) bursts it: a wave knocks down those
## round it (not its breaker), the empty glass stays solid, and it fills again later. Geysers spout on their cycle only.
## The clam opens on its cycle, spits out an item, and snaps shut on whoever is in its mouth (not someone beside it),
## holding them a second and spitting them out hurt. Nobody gets stuck in a tank or the clam. CPUs dodge the geysers
## and the clam and now and then turn the valve. The same inputs give the same match, and a clone taken mid-flood with
## a tank mid-burst and someone held by the clam stays in step.
## usage: godot --headless --path . --script res://tests/aqua_test.gd

const NONE := [0, 0, 0, 0]
const VALVE := Stage.AQUA_VALVE
const CLAM := Stage.AQUA_CLAM
const TANK_W := 1   # (Stage.AQUA_TANKS[0]: on plats 0)
const TANK_E := 2
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_valve_floods()
	_valve_cooldown()
	_flood_slows_and_floats()
	_current()
	_tank_cracks_and_bursts()
	_tank_bomb()
	_geysers()
	_clam_cycle()
	_clam_snaps()
	_not_stuck()
	_cpu_dodges_geyser()
	_cpu_dodges_clam()
	_cpu_turns_valve()
	_determinism()
	_cpu_brawl()
	print("AQUA TEST: ALL PASS" if fails == 0 else "AQUA TEST: %d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _check(name: String, cond: bool, info := "") -> void:
	print(("  ok    " if cond else "  FAIL  ") + name + ("" if info == "" else "  (" + info + ")"))
	if not cond: fails += 1

## A match in the hall: no items, hazards on, no time limit; loose props cleared.
func _hall(chars := [0, 1, -1, -1], seed := 1210, items := 0) -> SimState:
	var s := Sim.new_match(chars, seed, Stage.AQUA_STAGE)
	Sim.set_rules(s, 0, items, 1, 0)
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	for st in s.stones: st[D.G_TIMER] = 1 << 20
	return s

func _put(f: PackedInt32Array, x: int, y: int, z: int, face: int, grounded := true) -> void:
	f[D.F_X] = x; f[D.F_Y] = y; f[D.F_Z] = z; f[D.F_FACE] = face
	f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	f[D.F_GROUNDED] = 1 if grounded else 0
	f[D.F_STATE] = D.S_IDLE if grounded else D.S_AIR
	f[D.F_SFRAME] = 0
	f[D.F_HITSTOP] = 0
	f[D.F_HITSTUN] = 0
	f[D.F_INVULN] = 0
	f[D.F_POLE] = -1

func _step(s: SimState, n: int, inp := NONE) -> void:
	for k in n: Sim.step(s, PackedByteArray(inp))

func _away(f: PackedInt32Array, k := 0) -> void:   # somewhere quiet: the near corner, off the vents, far from the tanks
	_put(f, -6600 + k * 900, 0, -7000, 0)

func _chip(f: PackedInt32Array, dmg: int) -> int:
	return dmg * int(FighterDB.defs[f[D.F_CHAR]].get("defense_q12", 4096)) >> 12

## Seat p walks up to the valve and hits it once. True if it turned.
func _hit_valve(s: SimState, p: int) -> bool:
	var f: PackedInt32Array = s.fighters[p]
	var vp: Array = Stage.LAYOUTS[Stage.PH_AQUA]["objs"][VALVE]["pos"]
	_put(f, vp[0], 0, vp[2] - 800, 0)   # (facing +Z, the valve in front)
	var last := Sim.obj_last(s, VALVE)
	var inp := [0, 0, 0, 0]
	inp[p] = D.IN_ATTACK
	_step(s, 1, inp)
	for k in 30:
		if Sim.obj_last(s, VALVE) != last: return true
		_step(s, 1)
	return Sim.obj_last(s, VALVE) != last

## The valve turned by seat p right now (no swing), as a hit would.
func _turn_valve(s: SimState, p: int) -> void:
	var b := VALVE * D.O_SIZE
	s.objs[b + D.O_STATE] = 1 - s.objs[b + D.O_STATE]
	s.objs[b + D.O_OWNER] = p
	s.objs[b + D.O_LAST] = s.frame
	s.objs[b + D.O_TIMER] = Stage.LAYOUTS[Stage.PH_AQUA]["objs"][VALVE]["cd"]

func _setup() -> void:
	var ok_reg: bool = Stage.STAGES[Stage.AQUA_STAGE][0] == "Tidewater Aquarium" and Stage.first_phase(Stage.AQUA_STAGE) == Stage.PH_AQUA
	_check("Tidewater Aquarium is stage %d, starting in PH_AQUA" % Stage.AQUA_STAGE, ok_reg)
	var s := _hall([0, 1, 2, 3], 1201)
	var kinds := []
	for i in Sim.obj_count(s): kinds.append(Sim.obj_kind(s, i))
	_check("its objects: the valve, three tanks, two geysers and the clam",
			kinds == [D.OBJ_SWITCH, D.OBJ_TANK, D.OBJ_TANK, D.OBJ_TANK, D.OBJ_PAD, D.OBJ_PAD, D.OBJ_CLAM], str(kinds))
	_check("AQUA_* name the right objects", Stage.obj_index(s, "valve") == VALVE and Stage.obj_index(s, "clam") == CLAM \
			and Stage.obj_index(s, "tank_w") == Stage.AQUA_TANKS[0] and Stage.obj_index(s, "geyser_e") == Stage.AQUA_GEYSERS[1])
	_check("the hall starts dry, the tanks full, the clam shut", Stage.water_state(s) == 0 and Stage.flood_level(s) == 0 \
			and Sim.obj_state(s, TANK_W) == 0 and Sim.obj_field(s, TANK_W, D.O_HP) == Sim.FISHTANK_HP and Stage.clam_state(s, CLAM) == Stage.CL_SHUT)
	_step(s, 60)
	var starts_ok := true
	var objs: Array = Stage.LAYOUTS[Stage.PH_AQUA]["objs"]
	for p in 4:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_Y] != 0 or f[D.F_GROUNDED] != 1 or Stage.solid_at(s, f[D.F_X], 0, f[D.F_Z], 500) >= 0: starts_ok = false
		for gi in Stage.AQUA_GEYSERS:
			var bx: Array = objs[gi]["box"]
			if f[D.F_X] > bx[0] - 500 and f[D.F_X] < bx[1] + 500 and f[D.F_Z] > bx[2] - 500 and f[D.F_Z] < bx[3] + 500: starts_ok = false
	_check("everyone starts on the floor, clear of the tanks, the clam and the geysers", starts_ok)
	var f0: PackedInt32Array = s.fighters[0]
	_put(f0, -5600, 4000, 3400, 0, false)
	_step(s, 50)
	_check("a tank's top holds someone dropped on it", f0[D.F_GROUNDED] == 1 and f0[D.F_Y] == 2700, "y %d" % f0[D.F_Y])
	s.stage_timer = 100
	_put(f0, 0, 2500, 0, 0, false)
	_step(s, 40)
	_check("so does the shut clam's", f0[D.F_GROUNDED] == 1 and f0[D.F_Y] == 1300, "y %d" % f0[D.F_Y])
	_put(f0, -2400, 0, 3400, 3072)
	_step(s, 60, [D.IN_LEFT, 0, 0, 0])
	_check("a tank is solid (walked into from the side)", f0[D.F_X] >= -4500 and f0[D.F_X] < -3600, "x %d" % f0[D.F_X])

## A hit turns the valve; the pipes gurgle for 1 s, the water rises to WATER_Y, stays, and drains away 10.5 s after it
## began to come in.
func _valve_floods() -> void:
	var s := _hall([0, 1, -1, -1], 1220)
	_away(s.fighters[1])
	var hit := _hit_valve(s, 0)
	var at := Sim.obj_last(s, VALVE)
	_check("a hit turns the valve", hit and Sim.obj_field(s, VALVE, D.O_OWNER) == 0)
	_away(s.fighters[0])
	var seen := {}
	for k in 800:
		var a := s.frame - at
		var lv := Stage.flood_level(s)
		var st := Stage.water_state(s)
		if a in [30, Stage.FLOOD_GURGLE, 105, Stage.FLOOD_FULL_AT, 400, Stage.FLOOD_DRAIN_AT + 60, Stage.FLOOD_DRY_AT]: seen[a] = [st, lv]
		_step(s, 1)
	_check("a gurgle first: no water for 1 s", seen.get(30, []) == [1, 0], str(seen.get(30)))
	_check("then the water rises ...", seen.get(Stage.FLOOD_GURGLE, []) == [2, 0] and seen.get(105, []) == [2, 500], "%s %s" % [seen.get(Stage.FLOOD_GURGLE), seen.get(105)])
	_check("... to its full height, and stays", seen.get(Stage.FLOOD_FULL_AT, []) == [3, 1000] and seen.get(400, []) == [3, 1000] \
			and Stage.WATER_Y * 1000 / 1000 == 900)
	_check("then drains away, dry 11.5 s after the turn", seen.get(Stage.FLOOD_DRAIN_AT + 60, []) == [4, 500] and seen.get(Stage.FLOOD_DRY_AT, []) == [0, 0],
			"%s %s" % [seen.get(Stage.FLOOD_DRAIN_AT + 60), seen.get(Stage.FLOOD_DRY_AT)])
	_check("about 10 s of water", Stage.FLOOD_DRY_AT - Stage.FLOOD_GURGLE >= 540 and Stage.FLOOD_DRY_AT - Stage.FLOOD_GURGLE <= 660)
	# with hazards off it works too (a player's doing)
	var h := _hall([0, 1, -1, -1], 1221)
	Sim.set_rules(h, 0, 0, 0, 0)
	_hit_valve(h, 0)
	_step(h, 200)
	_check("hazards off: the valve still floods the hall", Stage.water_state(h) == 3)

## Turned, the valve can't be turned again until its cooldown (from the turn) is over: well after the hall is dry.
func _valve_cooldown() -> void:
	var s := _hall([0, 1, -1, -1], 1230)
	_away(s.fighters[1])
	_hit_valve(s, 0)
	var at := Sim.obj_last(s, VALVE)
	_step(s, 300)
	var again := _hit_valve(s, 1)
	_check("it can't be turned again while the hall is flooded", not again and Sim.obj_last(s, VALVE) == at)
	var cd: int = Stage.LAYOUTS[Stage.PH_AQUA]["objs"][VALVE]["cd"]
	_check("its cooldown outlasts the flood", cd > Stage.FLOOD_DRY_AT + 300, "%d ticks" % cd)
	while s.frame - at < Stage.FLOOD_DRY_AT + 60: _step(s, 1)
	var early := _hit_valve(s, 1)
	_check("... nor just after it drains", not early and Stage.water_state(s) == 0)
	while s.frame - at < cd + 5: _step(s, 1)
	var later := _hit_valve(s, 1)
	_check("after the cooldown it turns again (and floods again)", later and Sim.obj_field(s, VALVE, D.O_OWNER) == 1)

## Flooded: running is slower (x0.75), and a jump from the water floats: higher and longer.
func _flood_slows_and_floats() -> void:
	var res := []
	for wet in 2:
		var s := _hall([0, 1, -1, -1], 1240)
		_away(s.fighters[1], 1)
		if wet == 1:
			_turn_valve(s, 1)
			_step(s, Stage.FLOOD_FULL_AT + 5)
		var f: PackedInt32Array = s.fighters[0]
		_put(f, -6000, 0, -3000, 1024)
		_step(s, 30, [D.IN_RIGHT, 0, 0, 0])
		var vx: int = f[D.F_VX]
		_put(f, -6000, 0, -3000, 0)
		_step(s, 1, [D.IN_JUMP, 0, 0, 0])
		var top := 0
		var air := 0
		for k in 300:
			_step(s, 1)
			top = maxi(top, f[D.F_Y])
			if f[D.F_GROUNDED] == 1 and k > 5: break
			air += 1
		res.append([vx, top, air])
	_check("wading is slower (x0.75)", res[1][0] * 4 == res[0][0] * 3 or absi(res[1][0] * 4 - res[0][0] * 3) <= 4, "%d dry, %d wet mm/tick" % [res[0][0], res[1][0]])
	_check("jumps float in the flooded hall (higher, longer in the air)", res[1][1] > res[0][1] * 5 / 4 and res[1][2] > res[0][2] * 5 / 4,
			"dry %d mm %d ticks, wet %d mm %d ticks" % [res[0][1], res[0][2], res[1][1], res[1][2]])

## Flooded: someone standing still is carried round the hall (counter-clockwise from above); dry, they aren't; walking
## against it still gets you somewhere; things on the floor swirl too.
func _current() -> void:
	var s := _hall([0, 1, -1, -1], 1250)
	var f: PackedInt32Array = s.fighters[0]
	_away(s.fighters[1], 1)
	_put(f, 5000, 0, 1500, 0)
	_step(s, 60)
	var dry_moved: int = absi(f[D.F_X] - 5000) + absi(f[D.F_Z] - 1500)
	_turn_valve(s, 1)
	_step(s, Stage.FLOOD_FULL_AT + 2)
	_put(f, 5000, 0, 0, 0)
	_step(s, 60)
	var dz: int = f[D.F_Z]
	var dx: int = f[D.F_X] - 5000
	_check("dry: no current", dry_moved == 0)
	_check("flooded: the current carries you round the hall", dz >= 60 * Stage.CURRENT_SPEED - 200 and absi(dx) < 300, "moved %d, %d in 1 s" % [dx, dz])
	_put(f, 5000, 0, 1500, 0)
	_step(s, 60, [D.IN_DOWN, 0, 0, 0])
	_check("walking against it still gets you somewhere", f[D.F_Z] < 1500 - 800, "z %d after 1 s" % f[D.F_Z])
	_put(f, 6200, 0, -2000, 0)
	_step(s, 40, [D.IN_RIGHT, 0, 0, 0])
	var near_wall_ok: bool = absi(f[D.F_X]) <= 8500 and absi(f[D.F_Z]) <= 8500
	_away(f)
	var ci := Sim._spawn_item(s, Sim.IK_BARREL, 4000, 0, -4000)
	s.items[ci][D.I_VY] = 0
	_step(s, 2)
	var ix: int = s.items[ci][D.I_X]
	var iz: int = s.items[ci][D.I_Z]
	_step(s, 40)
	_check("things on the floor swirl with it", s.items[ci][D.I_X] - ix > 300 and s.items[ci][D.I_Z] - iz > 300 and near_wall_ok,
			"%d, %d" % [s.items[ci][D.I_X] - ix, s.items[ci][D.I_Z] - iz])
	# as the water drains it lets go
	while Stage.current_on(s): _step(s, 1)
	_put(f, 5000, 0, 0, 0)
	_step(s, 30)
	_check("drained: the current stops", f[D.F_X] == 5000 and f[D.F_Z] == 0)

## Seat p, beside tank i, faces it and swings once (then waits for the swing to end).
func _swing_at_tank(s: SimState, p: int, x: int, z: int, face: int) -> void:
	_put(s.fighters[p], x, 0, z, face)
	var inp := [0, 0, 0, 0]
	inp[p] = D.IN_ATTACK
	_step(s, 1, inp)
	_step(s, 45)

## Six hits crack a tank to bursting (its cracks show on the way); the burst knocks down (and hurts) whoever stands round
## it, not the one who burst it nor someone well away; the empty tank stays solid; 15 s later it is full again.
func _tank_cracks_and_bursts() -> void:
	var s := _hall([0, 1, 2, -1], 1260)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var hp_trail := []
	var cracks := []
	for k in 5:   # (P2 behind the tank: P1's swings stay on it, not turned toward P2)
		_put(b, -7500, 0, 3600, 1024); _away(c)
		_swing_at_tank(s, 0, -4000, 3400, 3072)
		hp_trail.append(Sim.obj_field(s, TANK_W, D.O_HP))
		cracks.append(Stage.tank_cracks(s, TANK_W))
	_check("each hit cracks the tank a little (one hit off its six)", hp_trail == [5, 4, 3, 2, 1] and Sim.obj_state(s, TANK_W) == 0, str(hp_trail))
	_check("its cracks grow (for the view)", cracks[0] >= 1 and cracks[4] == 3 and cracks[0] <= cracks[2] and cracks[2] <= cracks[4], str(cracks))
	_put(b, -7500, 0, 3600, 1024); _away(c)
	var hpa: int = a[D.F_HP]
	var hpb: int = b[D.F_HP]
	var hpc: int = c[D.F_HP]
	_put(a, -4000, 0, 3400, 3072)
	_step(s, 1, [D.IN_ATTACK, 0, 0, 0])
	var burst_at := -1
	var b_state := -1
	var bx0: int = b[D.F_X]
	var bz0: int = b[D.F_Z]
	for k in 40:
		_step(s, 1)
		if burst_at < 0 and Sim.obj_state(s, TANK_W) == 1: burst_at = s.frame
		if b[D.F_STATE] in [D.S_DOWN, D.S_LAUNCHED] and b_state < 0: b_state = b[D.F_STATE]
	_check("the sixth hit bursts it", burst_at > 0 and Stage.tank_cracks(s, TANK_W) == 4)
	_check("the wave knocks down whoever is round it, for its damage", b_state >= 0 and hpb - b[D.F_HP] == _chip(b, Sim.FISHTANK_DMG),
			"state %d, %d damage" % [b_state, hpb - b[D.F_HP]])
	var d0 := FX.isqrt((bx0 + 5600) * (bx0 + 5600) + (bz0 - 3400) * (bz0 - 3400))
	var d1 := FX.isqrt((b[D.F_X] + 5600) * (b[D.F_X] + 5600) + (b[D.F_Z] - 3400) * (b[D.F_Z] - 3400))
	_check("... shoving them away from the tank", d1 > d0 + 300, "%d -> %d mm from its middle" % [d0, d1])
	_check("... credited to whoever burst it, who is spared (and so is someone well away)", s.stat_dmg[0] >= hpb - b[D.F_HP] and a[D.F_HP] == hpa and c[D.F_HP] == hpc)
	# empty, it is still solid
	_step(s, 120)
	_put(a, -2400, 0, 3400, 3072)
	_step(s, 60, [D.IN_LEFT, 0, 0, 0])
	_check("the empty tank is still solid glass", a[D.F_X] >= -4500 and Sim.obj_state(s, TANK_W) == 1, "x %d" % a[D.F_X])
	# hits on the empty tank do nothing; it fills again 15 s after it burst
	_swing_at_tank(s, 0, -4000, 3400, 3072)
	_check("an empty tank takes no hits", Sim.obj_state(s, TANK_W) == 1)
	var refill_at := -1
	for k in 1000:
		_step(s, 1)
		if Sim.obj_state(s, TANK_W) == 0:
			refill_at = s.frame
			break
	_check("it fills up again 15 s after it burst", absi(refill_at - burst_at - Sim.FISHTANK_REFILL) <= 1 and Sim.obj_field(s, TANK_W, D.O_HP) == Sim.FISHTANK_HP,
			"%d ticks" % (refill_at - burst_at))

## A bomb going off by a tank bursts it at once; a teammate of the bomber is spared by its wave too.
func _tank_bomb() -> void:
	var s := _hall([0, 1, 2, 3], 1270)
	Sim.set_rules(s, 0, 0, 1, 1)   # (teams)
	var mate := -1
	var foe := -1
	for q in [1, 2, 3]:
		if s.fighters[q][D.F_TEAM] == s.fighters[0][D.F_TEAM] and mate < 0: mate = q
		elif s.fighters[q][D.F_TEAM] != s.fighters[0][D.F_TEAM] and foe < 0: foe = q
	for q in 4: _away(s.fighters[q], q)
	_put(s.fighters[mate], 1000, 0, -5600, 1024)
	_put(s.fighters[foe], 6000, 0, -5000, 3072)
	var hm: int = s.fighters[mate][D.F_HP]
	var hf: int = s.fighters[foe][D.F_HP]
	Sim._explode(s, 3400, 3500, -5600, 0, true, 10)   # (a blast on its top: reaches the tank, not the fighters)
	var burst := Sim.obj_state(s, TANK_E) == 1
	_step(s, 30)
	_check("a bomb bursts a tank at once", burst)
	_check("its wave knocks down a foe of the bomber's, not the bomber's teammate", s.fighters[foe][D.F_HP] == hf - _chip(s.fighters[foe], Sim.FISHTANK_DMG) \
			and s.fighters[mate][D.F_HP] == hm, "foe -%d, mate -%d" % [hf - s.fighters[foe][D.F_HP], hm - s.fighters[mate][D.F_HP]])

## Someone standing on a geyser is thrown up only while it spouts (its pad's window), after the bubbles; none with
## hazards off.
func _geysers() -> void:
	for haz in [1, 0]:
		var s := _hall([0, 1, -1, -1], 1280)
		Sim.set_rules(s, 0, 0, haz, 0)
		_away(s.fighters[1])
		var gi: int = Stage.AQUA_GEYSERS[0]
		var e: Dictionary = Stage.LAYOUTS[Stage.PH_AQUA]["objs"][gi]
		var box: Array = e["box"]
		var cx: int = (box[0] + box[1]) / 2
		var cz: int = (box[2] + box[3]) / 2
		var f: PackedInt32Array = s.fighters[0]
		var launches := []
		var last := Sim.obj_last(s, gi)
		for k in 1000:
			if f[D.F_GROUNDED] == 1 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND]: _put(f, cx, 0, cz, 0)
			_step(s, 1)
			if Sim.obj_last(s, gi) != last:
				last = Sim.obj_last(s, gi)
				launches.append(s.stage_timer % int(e["cycle"]))
		if haz == 1:
			var in_window := true
			for t in launches:
				if t < int(e["from"]) or t >= int(e["to"]): in_window = false
			_check("a geyser throws you up on its cycle only", launches.size() == 2 and in_window, str(launches))
			var es := []
			for t in [e["from"] - Stage.GEYSER_WARN - 1, e["from"] - Stage.GEYSER_WARN, e["from"], e["to"]]:
				s.stage_timer = t
				es.append(Stage.geyser_state(s, e))
			_check("... after 2 s of bubbles", es == [0, 1, 2, 0], str(es))
		else:
			_check("hazards off: the geysers are still", launches.is_empty(), str(launches))

## The clam's cycle: shut (its top high ground), opening (its top sinking to the lip: whoever stood on it rides down into
## its mouth), open (an item spat out in front of it), the warning, the snap; with hazards off it stays shut and gives
## nothing.
func _clam_cycle() -> void:
	var s := _hall([0, 1, -1, -1], 1290, 2)
	s.item_spawn_timer = 1 << 30   # (only the clam's)
	var p: Array = Stage.LAYOUTS[Stage.PH_AQUA]["plats"][Stage.AQUA_CLAM_PLAT]
	_away(s.fighters[1])
	var tops := []
	var states := []
	for t in [100, Stage.CLAM_OPEN_AT + 18, Stage.CLAM_OPENED_AT + 10, Stage.CLAM_WARN_AT + 5, Stage.CLAM_SNAP_AT + 3, Stage.CLAM_SHUT_AT]:
		s.stage_timer = t
		tops.append(Stage.top_of(s, p))
		states.append(Stage.clam_state(s, CLAM))
	_check("shut 1.3 m tall, sinking to its lip as it opens, back up as it snaps", tops[0] == 1300 and tops[1] > 600 and tops[1] < 800 \
			and tops[2] == Stage.CLAM_LIP and tops[3] == Stage.CLAM_LIP and tops[4] > 600 and tops[5] == 1300, str(tops))
	_check("its states in order", states == [Stage.CL_SHUT, Stage.CL_OPENING, Stage.CL_OPEN, Stage.CL_WARN, Stage.CL_SNAP, Stage.CL_SHUT], str(states))
	var f: PackedInt32Array = s.fighters[0]
	s.stage_timer = Stage.CLAM_OPEN_AT - 20
	_put(f, 300, 1300, -200, 0)
	_step(s, 70)
	_check("someone on top rides it down into its mouth as it opens", f[D.F_GROUNDED] == 1 and f[D.F_Y] == Stage.CLAM_LIP and Stage.in_clam(s, CLAM, f[D.F_X], f[D.F_Z]),
			"y %d at %d, %d" % [f[D.F_Y], f[D.F_X], f[D.F_Z]])
	_away(f)
	var n0 := 0
	for it in s.items:
		if it[D.I_STATE] == D.IS_GROUND: n0 += 1
	while s.stage_timer % Stage.CLAM_EVERY != Stage.CLAM_GIVE_AT + 60: _step(s, 1)
	var n1 := 0
	var spot := []
	for it in s.items:
		if it[D.I_STATE] == D.IS_GROUND:
			n1 += 1
			spot = [it[D.I_X], it[D.I_Y], it[D.I_Z]]
	_check("open, it spits out an item in front of it", n1 == n0 + 1 and spot.size() == 3 and not Stage.in_clam(s, CLAM, spot[0], spot[2], 600) \
			and spot[0] < 0 and spot[2] < 0 and spot[1] == 0, "%d -> %d items, at %s" % [n0, n1, str(spot)])
	# hazards off: shut all the way round, no item
	var h := _hall([0, 1, -1, -1], 1291, 2)
	Sim.set_rules(h, 0, 2, 0, 0)
	for it in h.items: it[D.I_STATE] = D.IS_NONE
	h.item_spawn_timer = 1 << 30
	_away(h.fighters[0]); _away(h.fighters[1], 1)
	var always := true
	for k in Stage.CLAM_EVERY:
		_step(h, 1)
		if Stage.top_of(h, p) != 1300 or Stage.clam_state(h, CLAM) != Stage.CL_SHUT: always = false
	var nh := 0
	for it in h.items:
		if it[D.I_STATE] != D.IS_NONE: nh += 1
	_check("hazards off: it stays shut and gives nothing", always and nh == 0, "%d items" % nh)

## Snap: someone standing in its mouth is caught (held, out of reach) and someone right beside it isn't; a second later
## the clam spits them out in front of it, hurt and knocked down; nobody ends up inside it.
func _clam_snaps() -> void:
	var s := _hall([0, 1, 2, -1], 1300)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	s.stage_timer = Stage.CLAM_OPENED_AT + 4
	_away(a)
	_put(b, 200, Stage.CLAM_LIP, 300, 0)
	_put(c, 1200 + 700, 0, 0, 3072)
	var hpb: int = b[D.F_HP]
	var hpc: int = c[D.F_HP]
	var caught_at := -1
	var c_caught := false
	var let_go := -1
	var landed := -1
	var hurt := -1
	var inside := 0
	var untouched := true
	for k in 400:
		_step(s, 1)
		if caught_at < 0 and b[D.F_STATE] == D.S_MAGNET: caught_at = s.stage_timer % Stage.CLAM_EVERY
		if c[D.F_STATE] == D.S_MAGNET: c_caught = true
		if b[D.F_STATE] == D.S_MAGNET and b[D.F_HP] != hpb: untouched = false
		if caught_at >= 0 and let_go < 0 and b[D.F_STATE] != D.S_MAGNET: let_go = s.stage_timer % Stage.CLAM_EVERY
		if let_go >= 0 and landed < 0 and b[D.F_GROUNDED] == 1:
			landed = b[D.F_STATE]
			hurt = hpb - b[D.F_HP]
		if b[D.F_STATE] != D.S_MAGNET and Stage.solid_at(s, b[D.F_X], b[D.F_Y], b[D.F_Z]) >= 0: inside += 1
	_check("it snaps shut on someone in its mouth", caught_at == Stage.CLAM_SNAP_AT and Sim.obj_field(s, CLAM, D.O_OWNER) >= 0, "caught at %d" % caught_at)
	_check("... not on someone right beside it", not c_caught and c[D.F_HP] == hpc)
	_check("it holds them a second, out of reach", let_go == Stage.CLAM_SNAP_AT + Stage.CLAM_HOLD and untouched, "let go at %d" % let_go)
	_check("then spits them out hurt and knocked down", hurt == _chip(b, Sim.CLAM_DMG) and landed in [D.S_DOWN, D.S_LAUNCHED],
			"%d damage, state %d" % [hurt, landed])
	_check("... in front of it, never inside it", inside == 0 and not Stage.in_clam(s, CLAM, b[D.F_X], b[D.F_Z]), "%d ticks inside, at %d, %d" % [inside, b[D.F_X], b[D.F_Z]])
	# jumping over its mouth as it snaps: not caught
	var j := _hall([0, 1, -1, -1], 1301)
	_away(j.fighters[1])
	j.stage_timer = Stage.CLAM_SNAP_AT - 1
	_put(j.fighters[0], 0, 1500, 0, 0, false)
	j.fighters[0][D.F_VY] = 60
	_step(j, 2)
	_check("someone in the air over it isn't caught", j.fighters[0][D.F_STATE] != D.S_MAGNET)

## Nobody ends up inside a tank or the clam: dropped onto their edges, the clam snapping on someone half in its mouth,
## or rising under someone on its lip at its edge.
func _not_stuck() -> void:
	var s := _hall([0, 1, 2, 3], 1310)
	var bad := 0
	var spots := [[-4600, 3400], [-5600, 2400], [3400, -4500], [4300, 5300], [6300, 4300], [1150, 0], [0, -1150], [-1150, 1150]]
	for sp in spots:
		for p in 4:
			_put(s.fighters[p], sp[0] + (p - 2) * 60, 2900 + p * 300, sp[1], 0, false)
		_step(s, 60)
		for f in s.fighters:
			if f[D.F_STATE] != D.S_MAGNET and Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: bad += 1
	_check("dropped onto a tank's or the clam's edge, nobody ends up inside one", bad == 0, "%d inside" % bad)
	# the clam snapping with people all round its mouth's edges
	var c := _hall([0, 1, 2, 3], 1311)
	c.stage_timer = Stage.CLAM_OPENED_AT + 10
	var edge := [[1300, 0], [-1250, 400], [0, 1350], [600, -1300]]
	for p in 4: _put(c.fighters[p], edge[p][0], 0, edge[p][1], 0)
	var inside := 0
	for k in 300:
		_step(c, 1)
		for f in c.fighters:
			if f[D.F_STATE] != D.S_MAGNET and Stage.solid_at(c, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: inside += 1
	_check("standing at the clam's edges as it snaps, nobody ends up inside it", inside == 0, "%d ticks inside" % inside)

## A good CPU standing on a geyser as it starts to bubble gets off before it spouts (nearly always).
func _cpu_dodges_geyser() -> void:
	var got_off := 0
	var tries := 8
	for k in tries:
		var s := _hall([k % 12, (k + 5) % 12, -1, -1], 1320 + k)
		var bot := CpuBot.new(0, 700 + k)
		bot.level = 1.0
		var gi: int = Stage.AQUA_GEYSERS[k % 2]
		var e: Dictionary = Stage.LAYOUTS[Stage.PH_AQUA]["objs"][gi]
		var box: Array = e["box"]
		_put(s.fighters[0], (box[0] + box[1]) / 2 + (k % 3 - 1) * 300, 0, (box[2] + box[3]) / 2 + (k % 2) * 200, k * 512)
		_put(s.fighters[1], -6000, 0, -6800 + k * 100, 0)
		s.stage_timer = (int(e["from"]) - Stage.GEYSER_WARN - int(e["offset"]) + 4800) % 4800
		var last := Sim.obj_last(s, gi)
		for t in Stage.GEYSER_WARN + 30:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if Sim.obj_last(s, gi) == last: got_off += 1
	_check("a CPU on a bubbling geyser gets off before it spouts", got_off >= tries - 1, "%d of %d" % [got_off, tries])

## A good CPU in the clam's mouth as it starts to shudder gets out before it snaps (nearly always).
func _cpu_dodges_clam() -> void:
	var got_out := 0
	var tries := 8
	for k in tries:
		var s := _hall([k % 12, (k + 3) % 12, -1, -1], 1330 + k)
		var bot := CpuBot.new(0, 800 + k)
		bot.level = 1.0
		s.stage_timer = Stage.CLAM_WARN_AT - 10
		_put(s.fighters[0], -700 + (k % 4) * 450, Stage.CLAM_LIP, -600 + (k % 3) * 500, k * 512)
		_put(s.fighters[1], 6000, 0, -6800 + k * 100, 0)
		var caught := false
		for t in Stage.CLAM_SNAP_AT - Stage.CLAM_WARN_AT + 20:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
			if s.fighters[0][D.F_STATE] == D.S_MAGNET: caught = true
		if not caught: got_out += 1
	_check("a CPU in the clam's mouth gets out before it snaps", got_out >= tries - 1, "%d of %d" % [got_out, tries])

## CPUs near the valve with a foe about turn it now and then.
func _cpu_turns_valve() -> void:
	var took := 0
	var tries := 8
	for k in tries:
		var s := _hall([k % 12, (k + 7) % 12, -1, -1], 1340 + k)
		var bot := CpuBot.new(0, 900 + k)
		bot.level = 0.9
		_put(s.fighters[0], -3000 + k * 600, 0, 4400, 0)
		for t in 240:
			_put(s.fighters[1], -5000, 0, -5000, 0)
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
			if Sim.obj_last(s, VALVE) >= 0 and Sim.obj_field(s, VALVE, D.O_OWNER) == 0:
				took += 1
				break
	_check("a CPU near the valve turns it now and then", took >= 2, "%d of %d within 4 s" % [took, tries])

## Four CPUs; the valve turned at 450 (the hall full by the clone at 600), a tank burst at 598, and P4 put in the clam's
## mouth just before it snaps at 598: the same inputs give the same checksums, and the clone stepped with the logged
## inputs stays in step.
func _determinism() -> void:
	var sums := []
	for run in 2:
		var s := Sim.new_match([0, 1, 2, 3], 1350, Stage.AQUA_STAGE)
		Sim.set_rules(s, 0, 2, 1, 0)
		var bots := []
		for p in 4:
			var bt := CpuBot.new(p, 91 + p); bt.level = 0.8; bots.append(bt)
		var snap: SimState = null
		var snap_ok := false
		var log_in := []
		for t in 3000:
			if t == 450: _turn_valve(s, 0)
			if t == 590: s.stage_timer = Stage.CLAM_SNAP_AT - 8
			if t == 597:
				_put(s.fighters[3], 100, Stage.CLAM_LIP, -100, 0)
				s.fighters[3][D.F_ITEM] = -1
				Sim.hurt_obj(s, TANK_W, 99, 1)
			if t == 600:
				snap = s.clone()
				snap_ok = snap.fighters[3][D.F_STATE] == D.S_MAGNET and Stage.water_state(snap) == 3 and Sim.obj_state(snap, TANK_W) == 1 \
						and Sim.obj_field(snap, CLAM, D.O_TIMER) > 0
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			if t >= 600: log_in.append(inp)
			Sim.step(s, inp)
		if run == 0:
			for k in log_in.size(): Sim.step(snap, log_in[k])
			_check("a clone mid-flood, a tank mid-burst, someone in the clam, stepped with the same inputs, stays in step",
					snap_ok and snap.checksum() == s.checksum(), "state at the clone: %s" % str(snap_ok))
		sums.append(s.checksum())
	_check("the same inputs give the same match", sums[0] == sums[1])

## Four CPUs brawling in the hall for two minutes (items on): nobody leaves it or gets stuck in anything, nobody is held
## by the clam longer than its hold; the geysers and the clam get someone, and the valve gets turned.
func _cpu_brawl() -> void:
	var s := Sim.new_match([0, 1, 2, 3], 1399, Stage.AQUA_STAGE)
	Sim.set_rules(s, 0, 2, 1, 0)
	var bots := []
	for p in 4:
		var bt := CpuBot.new(p, 71 + p); bt.level = 0.7; bots.append(bt)
	var ok := true
	var stuck := 0
	var held := [0, 0, 0, 0]
	var longest := 0
	var valve_uses := 0
	var chomps := 0
	var spouts := 0
	var bursts := 0
	var last_valve := -1
	var last_spout := [-1, -1]
	var last_burst := [-1, -1, -1]
	var why := ""
	for t in 7200:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		Sim.step(s, inp)
		var vl := Sim.obj_last(s, VALVE)
		if vl >= 0 and vl != last_valve:
			last_valve = vl
			valve_uses += 1
		for g in 2:
			var gl := Sim.obj_last(s, Stage.AQUA_GEYSERS[g])
			if gl >= 0 and gl != last_spout[g]:
				last_spout[g] = gl
				spouts += 1
		for k in 3:
			var ti: int = Stage.AQUA_TANKS[k]
			if Sim.obj_state(s, ti) == 1 and Sim.obj_last(s, ti) != last_burst[k]:
				last_burst[k] = Sim.obj_last(s, ti)
				bursts += 1
		for p in 4:
			var f: PackedInt32Array = s.fighters[p]
			if absi(f[D.F_X]) > 8500 or absi(f[D.F_Z]) > 8500 or f[D.F_Y] < 0:
				ok = false; why = "P%d out at %d,%d,%d" % [p + 1, f[D.F_X], f[D.F_Y], f[D.F_Z]]
			if f[D.F_STATE] != D.S_KO and f[D.F_STATE] != D.S_MAGNET and Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: stuck += 1
			if f[D.F_STATE] == D.S_MAGNET:
				if held[p] == 0: chomps += 1
				held[p] += 1
				longest = maxi(longest, held[p])
			else:
				held[p] = 0
	var info := "%d valve turns, %d spouts, %d tank bursts, %d chomps" % [valve_uses, spouts, bursts, chomps]
	_check("CPUs brawl in the hall without leaving it or sticking in anything", ok and stuck == 0, why if why != "" else "%d stuck ticks; %s" % [stuck, info])
	_check("nobody stays in the clam longer than its hold", longest <= Stage.CLAM_HOLD + 1, "longest %d ticks; %s" % [longest, info])
	_check("the valve gets turned in a CPU brawl", valve_uses >= 1, info)
