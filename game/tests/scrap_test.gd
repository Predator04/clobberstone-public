extends SceneTree
## Scrapjaw Yard (Stage.PH_SCRAP, stage Stage.SCRAP_STAGE): a hit on the control booth gives the hitter the magnet crane
## for 8 s; the magnet glides to the hitter's nearest foe, switches on over them (a warning first), grabs them (and
## loose things) but never its operator, lifts, carries and drops them for damage and a knockdown; the booth cools down;
## with nobody at the controls the magnet parks. The crusher slams on its cycle and hits only those in its mouth; the
## conveyor carries whoever stands on it at its speed, and walking gets you off it. Nobody gets stuck in a car, the
## booth or the crusher. CPUs dodge the crusher and the magnet and now and then take the crane. The same inputs give
## the same match, and a clone taken with a fighter up on the magnet stays in step.
## usage: godot --headless --path . --script res://tests/scrap_test.gd

const NONE := [0, 0, 0, 0]
const BOOTH := Stage.SCRAP_BOOTH
const MAG := Stage.SCRAP_MAGNET
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_booth_control()
	_grab_and_drop()
	_never_the_operator()
	_magnet_things()
	_escape_and_cooldown()
	_crusher()
	_conveyor()
	_not_stuck()
	_cpu_dodges_crusher()
	_cpu_dodges_magnet()
	_cpu_takes_crane()
	_determinism()
	_cpu_brawl()
	print("SCRAP TEST: ALL PASS" if fails == 0 else "SCRAP TEST: %d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _check(name: String, cond: bool, info := "") -> void:
	print(("  ok    " if cond else "  FAIL  ") + name + ("" if info == "" else "  (" + info + ")"))
	if not cond: fails += 1

## A match in the yard: no items, hazards on, no time limit; loose props cleared.
func _yard(chars := [0, 1, -1, -1], seed := 1110) -> SimState:
	var s := Sim.new_match(chars, seed, Stage.SCRAP_STAGE)
	Sim.set_rules(s, 0, 0, 1, 0)
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	return s

func _no_stones(s: SimState) -> void:
	for st in s.stones: st[D.G_TIMER] = 1 << 20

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

func _away(f: PackedInt32Array, k := 0) -> void:   # somewhere quiet, off the belt, far from the crusher and booth
	_put(f, -6600 + k * 900, 0, -7200, 0)

## Seat p walks up to the booth's west side and hits it once. True if the switch counted it.
func _hit_booth(s: SimState, p: int) -> bool:
	var f: PackedInt32Array = s.fighters[p]
	_put(f, -3850, 0, -4400, 1024)
	var inp := [0, 0, 0, 0]
	inp[p] = D.IN_ATTACK
	_step(s, 1, inp)
	for k in 30:
		_step(s, 1)
		if Sim.obj_field(s, BOOTH, D.O_OWNER) == p and s.frame - Sim.obj_last(s, BOOTH) < 40: return true
	return false

func _chip(f: PackedInt32Array, dmg: int) -> int:
	return dmg * int(FighterDB.defs[f[D.F_CHAR]].get("defense_q12", 4096)) >> 12

func _setup() -> void:
	var ok_reg: bool = Stage.STAGES[Stage.SCRAP_STAGE][0] == "Scrapjaw Yard" and Stage.first_phase(Stage.SCRAP_STAGE) == Stage.PH_SCRAP
	_check("Scrapjaw Yard is stage %d, starting in PH_SCRAP" % Stage.SCRAP_STAGE, ok_reg)
	var s := _yard([0, 1, 2, 3], 1101)
	var kinds := []
	for i in Sim.obj_count(s): kinds.append(Sim.obj_kind(s, i))
	_check("its objects: the control booth (a switch) and the magnet crane", kinds == [D.OBJ_SWITCH, D.OBJ_CRANE], str(kinds))
	_check("SCRAP_BOOTH / SCRAP_MAGNET name the right objects", Stage.obj_index(s, "controls") == BOOTH and Stage.obj_index(s, "magnet") == MAG)
	var park: Array = Stage.LAYOUTS[Stage.PH_SCRAP]["objs"][MAG]["park"]
	_check("the magnet starts parked, nobody at the controls", Sim.obj_state(s, MAG) == Stage.CR_PARK and Stage.crane_xz(s, MAG) == park \
			and Sim.crane_operator(s, MAG) == -1 and Stage.crane_y(s, MAG) == Stage.MAG_CRUISE_Y)
	_step(s, 60)
	var starts_ok := true
	for p in 4:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_Y] != 0 or f[D.F_GROUNDED] != 1 or Stage.solid_at(s, f[D.F_X], 0, f[D.F_Z]) >= 0 or Stage.on_belt(f[D.F_X], f[D.F_Z]) \
				or Stage.in_crush(f[D.F_X], f[D.F_Z], 900): starts_ok = false
	_check("everyone starts on the yard's floor, clear of the cars, the belt and the crusher", starts_ok)
	# a junk car's roof and the booth's are high ground: dropped on one, you stand there
	var f0: PackedInt32Array = s.fighters[0]
	_put(f0, -5400, 3000, 4700, 0, false)
	_step(s, 40)
	_check("a junk car's roof holds someone dropped on it", f0[D.F_GROUNDED] == 1 and f0[D.F_Y] == 1600, "y %d" % f0[D.F_Y])
	_put(f0, -2600, 3000, -4400, 0, false)
	_step(s, 40)
	_check("so does the booth's", f0[D.F_GROUNDED] == 1 and f0[D.F_Y] == 1800, "y %d" % f0[D.F_Y])
	# the cars and the crusher's pillars are solid: walking into one stops you at its side
	_put(f0, -2400, 0, 4700, 3072)
	_step(s, 50, [D.IN_LEFT, 0, 0, 0])
	_check("a junk car is solid (walked into from the side)", f0[D.F_X] >= -3800 and f0[D.F_X] < -3000, "x %d" % f0[D.F_X])

## P1 hits the booth: P1 runs the crane for 8 s, and the magnet sets off after P1's nearest foe (P2, not P3 further off).
func _booth_control() -> void:
	var s := _yard([0, 1, 2, -1], 1120)
	_no_stones(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	_put(b, -1200, 0, 3600, 0)        # nearer P1's booth spot ...
	_put(c, 5400, 0, 6400, 0)         # ... than this one
	var hit := _hit_booth(s, 0)
	_check("a hit on the booth gives the hitter the crane", hit and Sim.crane_operator(s, MAG) == 0, "owner %d" % Sim.obj_field(s, BOOTH, D.O_OWNER))
	_step(s, 2)
	_check("the magnet goes after the hitter's nearest foe", Sim.obj_state(s, MAG) == Stage.CR_HUNT and Sim.obj_field(s, MAG, D.O_OWNER) == 1,
			"mode %d after %d" % [Sim.obj_state(s, MAG), Sim.obj_field(s, MAG, D.O_OWNER)])
	var xz0: Array = Stage.crane_xz(s, MAG)
	_step(s, 20)
	var xz1: Array = Stage.crane_xz(s, MAG)
	var d0: int = (b[D.F_X] - xz0[0]) * (b[D.F_X] - xz0[0]) + (b[D.F_Z] - xz0[1]) * (b[D.F_Z] - xz0[1])
	var d1: int = (b[D.F_X] - xz1[0]) * (b[D.F_X] - xz1[0]) + (b[D.F_Z] - xz1[1]) * (b[D.F_Z] - xz1[1])
	var moved := FX.isqrt((xz1[0] - xz0[0]) * (xz1[0] - xz0[0]) + (xz1[1] - xz0[1]) * (xz1[1] - xz0[1]))
	_check("it glides toward them at a readable speed", d1 < d0 and moved > 20 * 30 and moved <= 20 * 55, "%d mm in 20 ticks" % moved)
	# control lasts 8 s from the hit
	var hit_at := Sim.obj_last(s, BOOTH)
	var ran_to := -1
	for k in 600:
		_put(b, -6600, 0, -7200, 0); _put(c, 6600, 0, -7200, 0)   # (kept apart, out of reach)
		_step(s, 1)
		if ran_to < 0 and Sim.crane_operator(s, MAG) != 0: ran_to = s.frame - hit_at
	_check("the crane is the hitter's for 8 s", ran_to == 480, "%d ticks" % ran_to)

## The magnet settles over a foe who stands still, crackles for 0.75 s (lowering), grabs them, lifts and carries them
## and drops them: damage and a knockdown, credited to the operator.
func _grab_and_drop() -> void:
	var s := _yard([0, 1, -1, -1], 1130)
	_no_stones(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	_put(b, -3000, 0, 2200, 0)
	_hit_booth(s, 0)
	_put(a, -6600, 0, -7200, 0)
	var hp: int = b[D.F_HP]
	var charge_at := -1
	var grab_at := -1
	var drop_at := -1
	var high := 0
	var landed_state := -1
	var b_y_at_grab := -1
	var dmg := -1
	var credit := -1
	for k in 600:
		if grab_at < 0: _put(b, -3000, 0, 2200, 0)
		_step(s, 1)
		var mode := Sim.obj_state(s, MAG)
		if charge_at < 0 and mode == Stage.CR_CHARGE: charge_at = s.frame
		if grab_at < 0 and b[D.F_STATE] == D.S_MAGNET:
			grab_at = s.frame
			b_y_at_grab = b[D.F_Y]
		if grab_at >= 0 and b[D.F_STATE] == D.S_MAGNET: high = maxi(high, b[D.F_Y])
		if grab_at >= 0 and drop_at < 0 and b[D.F_STATE] != D.S_MAGNET: drop_at = s.frame
		if drop_at >= 0 and b[D.F_GROUNDED] == 1 and landed_state < 0:
			landed_state = b[D.F_STATE]
			dmg = hp - b[D.F_HP]
			credit = s.stat_dmg[0]
	_check("it switches on over them, crackling for 0.75 s before it grabs", charge_at > 0 and grab_at - charge_at == Stage.MAG_CHARGE,
			"charge at %d, grab at %d" % [charge_at, grab_at])
	_check("it lifts them up", high > 2000 and b_y_at_grab < high, "feet up to %d" % high)
	_check("it carries them and drops them", drop_at - grab_at == Stage.MAG_LIFT + Stage.MAG_CARRY, "%d ticks held" % (drop_at - grab_at))
	_check("the drop hurts and knocks them down", dmg == _chip(b, Sim.MAG_DMG) and landed_state in [D.S_DOWN, D.S_LAUNCHED],
			"%d damage, state %d" % [dmg, landed_state])
	_check("... credited to the operator", credit == dmg)
	# then it rests, and with control left it hunts again; later, nobody at the controls: it glides home and parks
	_step(s, 400)
	var park: Array = Stage.LAYOUTS[Stage.PH_SCRAP]["objs"][MAG]["park"]
	_check("with nobody at the controls it goes back and parks", Sim.obj_state(s, MAG) == Stage.CR_PARK and Stage.crane_xz(s, MAG) == park,
			"mode %d at %s" % [Sim.obj_state(s, MAG), str(Stage.crane_xz(s, MAG))])

## The operator standing right next to the victim, under the ring: only the victim is taken. Its operator's teammate
## neither (team battle).
func _never_the_operator() -> void:
	var s := _yard([0, 1, -1, -1], 1140)
	_no_stones(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	_hit_booth(s, 0)
	var hpa: int = a[D.F_HP]
	var a_taken := false
	var b_taken := false
	for k in 400:
		if not b_taken:
			_put(a, 1500, 0, 3800, 0)
			_put(b, 2200, 0, 3800, 0)
		_step(s, 1)
		if a[D.F_STATE] == D.S_MAGNET: a_taken = true
		if b[D.F_STATE] == D.S_MAGNET: b_taken = true
	_check("the magnet never takes its operator, even right beside its victim", b_taken and not a_taken and a[D.F_HP] == hpa)
	# teams: P1 and P3 against P2 and P4; P1 runs it, P3 stands with P2 under it
	var t := Sim.new_match([0, 1, 2, 3], 1141, Stage.SCRAP_STAGE)
	Sim.set_rules(t, 0, 0, 1, 1)
	for it in t.items: it[D.I_STATE] = D.IS_NONE
	_no_stones(t)
	_hit_booth(t, 0)
	_put(t.fighters[0], 2200, 0, 6800, 0)    # (near P2: the nearest foe)
	_put(t.fighters[3], 6600, 0, -7200, 0)
	var mate_taken := false
	var foe_taken := false
	for k in 400:
		if not foe_taken:
			_put(t.fighters[1], 2200, 0, 3800, 0)
			_put(t.fighters[2], 1500, 0, 3800, 0)
		_step(t, 1)
		if t.fighters[2][D.F_STATE] == D.S_MAGNET: mate_taken = true
		if t.fighters[1][D.F_STATE] == D.S_MAGNET: foe_taken = true
	_check("... or its operator's teammate (team battle)", foe_taken and not mate_taken)

## Loose items and stones under it stick to it as it lifts, and fall when it drops.
func _magnet_things() -> void:
	var s := _yard([0, 1, -1, -1], 1150)
	var b: PackedInt32Array = s.fighters[1]
	_hit_booth(s, 0)
	_away(s.fighters[0])
	var ci := Sim._spawn_item(s, Sim.IK_SWORD, 1900, 0, 4300)
	s.items[ci][D.I_VY] = 0
	var st: PackedInt32Array = s.stones[0]
	st[D.G_STATE] = D.GS_FREE; st[D.G_X] = 2300; st[D.G_Y] = 0; st[D.G_Z] = 3900; st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0; st[D.G_TIMER] = 1 << 20
	for g in [1, 2]: s.stones[g][D.G_TIMER] = 1 << 20
	var item_up := 0
	var stone_up := 0
	var grabbed := false
	var dropped_at := -1
	for k in 500:
		if not grabbed: _put(b, 2000, 0, 4000, 0)
		_step(s, 1)
		if b[D.F_STATE] == D.S_MAGNET: grabbed = true
		if grabbed:
			item_up = maxi(item_up, s.items[ci][D.I_Y])
			stone_up = maxi(stone_up, st[D.G_Y])
		if grabbed and dropped_at < 0 and b[D.F_STATE] != D.S_MAGNET: dropped_at = s.frame
		if dropped_at >= 0 and s.frame - dropped_at > 50: break
	_check("a loose item and a stone under it go up with the magnet", item_up > 3000 and stone_up > 3000, "item to %d, stone to %d" % [item_up, stone_up])
	_check("... and fall when it drops", s.items[ci][D.I_STATE] == D.IS_GROUND and s.items[ci][D.I_Y] < 100 and (st[D.G_Y] < 100 or st[D.G_STATE] == D.GS_HELD),
			"item y %d, stone y %d" % [s.items[ci][D.I_Y], st[D.G_Y]])

## A foe who runs off as it crackles gets away (it switches on over the spot and lifts nobody); the booth can't be hit
## again for 15 s from the first hit (another hit in that time takes nothing); after that someone else can take it.
func _escape_and_cooldown() -> void:
	var s := _yard([0, 1, -1, -1], 1160)
	_no_stones(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	_put(b, 0, 0, 4500, 0)
	_hit_booth(s, 0)
	_put(a, -6600, 0, -7200, 0)
	var charged := false
	var missed := false
	var taken := false
	for k in 400:
		if not charged: _put(b, 0, 0, 4500, 0)
		var inp := [0, 0, 0, 0]
		if charged: inp[1] = D.IN_RIGHT   # run for it
		_step(s, 1, inp)
		if Sim.obj_state(s, MAG) == Stage.CR_CHARGE: charged = true
		if Sim.obj_state(s, MAG) == Stage.CR_MISS: missed = true
		if b[D.F_STATE] == D.S_MAGNET: taken = true
		if missed: break
	_check("a foe who runs as it crackles gets away (it lifts nobody)", charged and missed and not taken)
	# the booth again, by P2, 5 s after P1's hit: nothing changes
	var t0 := Sim.obj_last(s, BOOTH)
	_step(s, maxi(0, 300 - (s.frame - t0)))
	var again := _hit_booth(s, 1)
	_check("the booth cools down: a hit soon after takes nothing", not again and Sim.obj_field(s, BOOTH, D.O_OWNER) == 0)
	_step(s, maxi(0, 900 - (s.frame - t0)))
	_check("... the crane is idle again by then", Sim.crane_operator(s, MAG) == -1)
	var later := _hit_booth(s, 1)
	_check("... and after 15 s someone else can take it", later and Sim.crane_operator(s, MAG) == 1)

## The crusher: hisses for 2 s, slams every 12 s; knocks down whoever is in its mouth (not someone just outside it, or
## high above it), crushes loose things in it; nothing with hazards off.
func _crusher() -> void:
	var s := _yard([0, 1, 2, 3], 1170)
	_no_stones(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	s.stage_timer = Stage.CRUSH_WARN_AT - 5
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var ci := Sim._spawn_item(s, Sim.IK_CRATE, 7600, 0, 600)
	s.items[ci][D.I_VY] = 0
	var warn := 0
	var hit_at := -1
	var a_state := -1
	for k in Stage.CRUSH_HIT_AT - Stage.CRUSH_WARN_AT + 10:
		if hit_at < 0: _put(a, 7400, 0, -300, 3072)                          # in the mouth
		_put(b, Stage.CRUSH_BOX[0] - 900, 0, 2600, 0)                          # just outside it (beside the pillar)
		_put(c, -5000, 0, -6000, 0)                                            # far off
		if s.stage_timer % Stage.CRUSH_EVERY < Stage.CRUSH_HIT_AT - 1: _put(d, 7600, 0, 500, 0)
		elif s.stage_timer % Stage.CRUSH_EVERY == Stage.CRUSH_HIT_AT - 1: _put(d, 7600, Stage.CRUSH_HIT_H + 200, 500, 0, false)   # jumping, up high
		_step(s, 1)
		if Stage.crush_state(s) == 1: warn += 1
		if hit_at < 0 and a[D.F_HP] < hp[0]:
			hit_at = s.stage_timer % Stage.CRUSH_EVERY
			a_state = a[D.F_STATE]
	_check("the press hisses for 2 s first", warn == Stage.CRUSH_DROP_AT - Stage.CRUSH_WARN_AT, "%d ticks" % warn)
	_check("it slams on its cycle, knocking down whoever is in its mouth", hit_at == Stage.CRUSH_HIT_AT and a_state in [D.S_LAUNCHED, D.S_DOWN] \
			and hp[0] - a[D.F_HP] == _chip(a, Sim.CRUSH_DMG), "at %d, state %d, %d damage" % [hit_at, a_state, hp[0] - a[D.F_HP]])
	_check("... but not one just outside it, far off or high above it", b[D.F_HP] == hp[1] and c[D.F_HP] == hp[2] and d[D.F_HP] == hp[3])
	_check("... and crushes what lies in it", s.items[ci][D.I_STATE] == D.IS_NONE)
	_step(s, 40)
	_check("the one crushed is flung out of the mouth", not Stage.in_crush(a[D.F_X], a[D.F_Z]) and a[D.F_X] < Stage.CRUSH_BOX[0], "x %d" % a[D.F_X])
	# the next slam: 12 s on
	var e := _yard([0, 1, -1, -1], 1171)
	var ea: PackedInt32Array = e.fighters[0]
	var hits := []
	var hp0: int = ea[D.F_HP]
	for k in Stage.CRUSH_EVERY * 2 + 10:
		_put(ea, 7400, 0, 0, 3072)
		_away(e.fighters[1])
		_step(e, 1)
		if ea[D.F_HP] < hp0:
			hits.append(e.stage_timer)
			hp0 = ea[D.F_HP]
	_check("it slams every 12 s", hits.size() == 2 and hits[0] == Stage.CRUSH_HIT_AT and hits[1] - hits[0] == Stage.CRUSH_EVERY, str(hits))
	var h := _yard([0, 1, -1, -1], 1172)
	Sim.set_rules(h, 0, 0, 0, 0)
	var hh: int = h.fighters[0][D.F_HP]
	var x0 := 0
	var moved := false
	for k in 800:
		_put(h.fighters[0], 7400, 0, 0, 3072)
		_away(h.fighters[1])
		_step(h, 1)
	_put(h.fighters[1], 0, 0, 0, 0)
	x0 = h.fighters[1][D.F_X]
	_step(h, 30)
	moved = h.fighters[1][D.F_X] != x0
	_check("hazards off: no slams, no conveyor", h.fighters[0][D.F_HP] == hh and Stage.crush_state(h) == 0 and not moved)

## The conveyor: someone standing on it is carried toward the crusher at CONV_SPEED; walking against it still gets you
## off it, and so does stepping off sideways; things lying on it ride it too.
func _conveyor() -> void:
	var s := _yard([0, 1, -1, -1], 1180)
	_no_stones(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	s.stage_timer = 0
	_put(a, -2000, 0, 0, 0)
	_away(b)
	_step(s, 2)
	var x0: int = a[D.F_X]
	_step(s, 60)
	var v := (a[D.F_X] - x0) / 60
	_check("standing on the conveyor carries you toward the crusher at its speed", v == Stage.CONV_SPEED and a[D.F_Z] == 0, "%d mm/tick" % v)
	# walking against it (toward -X)
	_put(a, 2000, 0, 0, 3072)
	var off_at := -1
	for k in 600:
		_step(s, 1, [D.IN_LEFT, 0, 0, 0])
		if not Stage.on_belt(a[D.F_X], a[D.F_Z]):
			off_at = k
			break
	_check("walking against it still gets you off its far end", off_at > 0 and a[D.F_X] < Stage.SCRAP_BELT[0], "%d ticks" % off_at)
	_put(a, 3000, 0, 0, 0)
	var side_at := -1
	for k in 120:
		_step(s, 1, [D.IN_UP, 0, 0, 0])
		if not Stage.on_belt(a[D.F_X], a[D.F_Z]):
			side_at = k
			break
	_check("... and stepping off sideways is quick", side_at > 0 and side_at < 40, "%d ticks" % side_at)
	var ci := Sim._spawn_item(s, Sim.IK_BARREL, 0, 0, 200)
	s.items[ci][D.I_VY] = 0
	_away(a)
	_step(s, 2)
	var ix: int = s.items[ci][D.I_X]
	_step(s, 50)
	_check("things lying on it ride it too", s.items[ci][D.I_X] - ix == 50 * Stage.CONV_SPEED, "%d mm" % (s.items[ci][D.I_X] - ix))

## Nobody ends up inside a car, the booth or a pillar: dropped onto their edges, thrown at them, crushed against the
## back of the mouth by the belt.
func _not_stuck() -> void:
	var s := _yard([0, 1, 2, 3], 1190)
	_no_stones(s)
	var bad := 0
	var spots := [[-3700, 4700], [-5400, 3500], [1500, -5500], [4900, -4400], [-3350, -4400], [-2600, -3650], [6100, -1700], [7300, 1250], [6150, 1800]]
	for sp in spots:
		for p in 4:
			_put(s.fighters[p], sp[0] + (p - 2) * 60, 2500 + p * 300, sp[1], 0, false)
		_step(s, 60)
		for f in s.fighters:
			if Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: bad += 1
	_check("dropped onto a car's, the booth's or a pillar's edge, nobody ends up inside one", bad == 0, "%d inside" % bad)
	# the belt pushes someone into the back of the mouth: they stay in the arena, not in a pillar
	var f0: PackedInt32Array = s.fighters[0]
	_put(f0, 6000, 0, 900, 3072)
	for p in [1, 2, 3]: _away(s.fighters[p], p)
	s.stage_timer = 0
	var ok := true
	for k in 500:
		_step(s, 1)
		if Stage.solid_at(s, f0[D.F_X], f0[D.F_Y], f0[D.F_Z]) >= 0 or f0[D.F_X] > 8500: ok = false
	_check("the belt carries you to the back of the mouth, not into the crusher's frame", ok and f0[D.F_X] > 7500, "x %d" % f0[D.F_X])

## A good CPU standing in the crusher's mouth as it starts to hiss gets out before it slams (nearly always).
func _cpu_dodges_crusher() -> void:
	var got_out := 0
	var tries := 8
	for k in tries:
		var s := _yard([k % 12, (k + 5) % 12, -1, -1], 1200 + k)
		_no_stones(s)
		var bot := CpuBot.new(0, 400 + k)
		bot.level = 1.0
		_put(s.fighters[0], 7000 + (k % 4) * 300, 0, -900 + (k % 3) * 600, 3072)
		_put(s.fighters[1], 6000, 0, -6000 + k * 200, 0)
		s.stage_timer = Stage.CRUSH_WARN_AT
		var hp: int = s.fighters[0][D.F_HP]
		for t in Stage.CRUSH_HIT_AT - Stage.CRUSH_WARN_AT + 5:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if s.fighters[0][D.F_HP] == hp: got_out += 1
	_check("a CPU in the crusher's mouth gets out before it slams", got_out >= tries - 1, "%d of %d" % [got_out, tries])

## A good CPU the magnet is crackling over gets out from under it (most of the time).
func _cpu_dodges_magnet() -> void:
	var got_out := 0
	var tries := 8
	for k in tries:
		var s := _yard([k % 12, (k + 3) % 12, -1, -1], 1210 + k)
		_no_stones(s)
		var bot := CpuBot.new(1, 500 + k)
		bot.level = 1.0
		_hit_booth(s, 0)
		_put(s.fighters[0], -6600, 0, -7200, 0)
		var b: PackedInt32Array = s.fighters[1]
		# the magnet arrives over P2 (a CPU), who has been standing still
		var bx := -1500 + k * 400
		var bz := 3000 - k * 300
		var started := false
		var taken := false
		for t in 500:
			var inp := PackedByteArray([0, bot.next_input(s), 0, 0])
			if not started:
				_put(b, bx, 0, bz, 0)
				inp[1] = 0
			Sim.step(s, inp)
			if not started and Sim.obj_state(s, MAG) == Stage.CR_CHARGE: started = true
			if b[D.F_STATE] == D.S_MAGNET: taken = true
			if started and Sim.obj_state(s, MAG) != Stage.CR_CHARGE: break
		if started and not taken: got_out += 1
	_check("a CPU the magnet crackles over gets out from under it", got_out >= tries - 2, "%d of %d" % [got_out, tries])

## CPUs near the booth with a foe about take the crane now and then.
func _cpu_takes_crane() -> void:
	var took := 0
	var tries := 8
	for k in tries:
		var s := _yard([k % 12, (k + 7) % 12, -1, -1], 1220 + k)
		_no_stones(s)
		var bot := CpuBot.new(0, 600 + k)
		bot.level = 0.9
		_put(s.fighters[0], -4600 + k * 250, 0, -2600, 0)
		for t in 240:
			_put(s.fighters[1], 4500, 0, 4500, 0)
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
			if Sim.crane_operator(s, MAG) == 0:
				took += 1
				break
	_check("a CPU near the booth takes the crane now and then", took >= 2, "%d of %d within 4 s" % [took, tries])

## Four CPUs; just before the clone at 600 P4 is put under the magnet as it switches on (P2 at the controls): the same
## inputs give the same checksums, and the clone (P4 up on the magnet) stepped with the logged inputs stays in step.
func _determinism() -> void:
	var sums := []
	for run in 2:
		var s := Sim.new_match([0, 1, 2, 3], 1230, Stage.SCRAP_STAGE)
		Sim.set_rules(s, 0, 2, 1, 0)
		var bots := []
		for p in 4:
			var bt := CpuBot.new(p, 81 + p); bt.level = 0.8; bots.append(bt)
		var snap: SimState = null
		var snap_ok := false
		var log_in := []
		for t in 3000:
			if t == 597: _force_grab(s, 1, 3)
			if t == 600:
				snap = s.clone()
				snap_ok = snap.fighters[3][D.F_STATE] == D.S_MAGNET and Sim.obj_state(snap, MAG) == Stage.CR_LIFT
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			if t >= 600: log_in.append(inp)
			Sim.step(s, inp)
		if run == 0:
			for k in log_in.size(): Sim.step(snap, log_in[k])
			_check("a clone with a fighter up on the magnet, stepped with the same inputs, stays in step", snap_ok and snap.checksum() == s.checksum(),
					"held at the clone: %s" % str(snap_ok))
		sums.append(s.checksum())
	_check("the same inputs give the same match", sums[0] == sums[1])

## Seat op takes the crane; the magnet is put over seat v (standing still) a tick before it grabs.
func _force_grab(s: SimState, op: int, v: int) -> void:
	var f: PackedInt32Array = s.fighters[v]
	_put(f, 0, 0, 3500, 0)
	f[D.F_ITEM] = -1
	var sb := BOOTH * D.O_SIZE
	s.objs[sb + D.O_OWNER] = op
	s.objs[sb + D.O_LAST] = s.frame
	s.objs[sb + D.O_TIMER] = 900
	var mb := MAG * D.O_SIZE
	s.objs[mb + D.O_HP] = 0
	s.objs[mb + D.O_A] = 3500
	s.objs[mb + D.O_STATE] = Stage.CR_CHARGE
	s.objs[mb + D.O_TIMER] = Stage.MAG_CHARGE - 1
	s.objs[mb + D.O_OWNER] = v

## Four CPUs brawling in the yard for two minutes: nobody leaves the arena or gets stuck inside anything, nobody is held
## by the magnet longer than a lift and carry; the crusher and the magnet both get someone, and the booth gets used.
func _cpu_brawl() -> void:
	var s := Sim.new_match([0, 1, 2, 3], 1299, Stage.SCRAP_STAGE)
	Sim.set_rules(s, 0, 2, 1, 0)
	var bots := []
	for p in 4:
		var bt := CpuBot.new(p, 61 + p); bt.level = 0.7; bots.append(bt)
	var ok := true
	var stuck := 0
	var held := [0, 0, 0, 0]
	var longest := 0
	var booth_uses := 0
	var grabs := 0
	var crushed := 0
	var last_booth := -1
	var why := ""
	for t in 7200:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		var hp0 := []
		var st0 := []
		for f in s.fighters:
			hp0.append(f[D.F_HP]); st0.append(f[D.F_STATE])
		Sim.step(s, inp)
		var bl := Sim.obj_last(s, BOOTH)
		if bl >= 0 and bl != last_booth:
			last_booth = bl
			booth_uses += 1
		for p in 4:
			var f: PackedInt32Array = s.fighters[p]
			if absi(f[D.F_X]) > 8500 or absi(f[D.F_Z]) > 8500 or f[D.F_Y] < 0:
				ok = false; why = "P%d out at %d,%d,%d" % [p + 1, f[D.F_X], f[D.F_Y], f[D.F_Z]]
			if f[D.F_STATE] != D.S_KO and Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: stuck += 1
			if f[D.F_STATE] == D.S_MAGNET:
				if held[p] == 0: grabs += 1
				held[p] += 1
				longest = maxi(longest, held[p])
			else:
				held[p] = 0
			if s.stage_timer % Stage.CRUSH_EVERY == Stage.CRUSH_HIT_AT + 1 and f[D.F_HP] < hp0[p] and Stage.in_crush(f[D.F_X], f[D.F_Z], 2000): crushed += 1
	_check("CPUs brawl in the yard without leaving it or sticking in anything", ok and stuck == 0, why if why != "" else "%d stuck ticks" % stuck)
	_check("nobody hangs on the magnet longer than a lift and a carry", longest <= Stage.MAG_LIFT + Stage.MAG_CARRY + 1,
			"longest %d ticks; %d booth hits, %d grabs, %d crushed" % [longest, booth_uses, grabs, crushed])
	_check("the booth gets used in a CPU brawl", booth_uses >= 1, "%d booth hits, %d grabs, %d crushed" % [booth_uses, grabs, crushed])
