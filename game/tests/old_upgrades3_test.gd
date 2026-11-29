extends SceneTree
## The last three old stages' upgrade (2026-11-28). Sunscorch Ruins (stage 5): hit the sun idol and after a rumble a stone
## ball rolls down its lane, knocking down whoever is low in it (not beside it, not over it, never whoever hit the idol),
## sinks at the far end and is back for the next hit after the cooldown; it never rolls while the avenues' boulder comes.
## Frostpeak Observatory (stage 6): hit the snowball cannon and it turns after your nearest foe, holds its aim and fires
## snowballs down that line: they hit whoever is on it (not off it, not you), stop at a block, and it never fires into the
## icicles. Clawtrap Arcade (stage 7): the pinball bumpers bounce whoever touches them straight away (a short wait before
## the same bumper bounces them again), flying things ricochet off them, nobody gets stuck between one and a wall, and they
## carry on through the TILT. The poles still swing; nobody ends up inside the idol, the cannon or a bumper; the same
## inputs give the same match and a clone taken mid-roll / mid-volley / mid-bounce stays in step; CPUs dodge the ball and
## the snowballs, keep clear of the bumpers while the claw comes, and now and then use the idol and the cannon.
## usage: godot --headless --path . --script res://tests/old_upgrades3_test.gd

const NONE := [0, 0, 0, 0]
const RUINS := 5
const FROST := 6
const ARCADE := 7
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_idol_roll()
	_idol_jumped_and_reset()
	_idol_cooldown_and_the_boulder()
	_cannon_volley()
	_cannon_tracks()
	_cannon_blocked()
	_cannon_cooldown_and_the_icicles()
	_bumper_bounce()
	_bumper_things()
	_bumper_not_stuck()
	_poles_swing()
	_nobody_stuck()
	_determinism()
	_cpu_dodges()
	_cpu_uses_them()
	_cpu_bumpers()
	print("UPGRADES TEST (ruins, frost, arcade): ALL PASS" if fails == 0 else "UPGRADES TEST (ruins, frost, arcade): %d FAILED" % fails)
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
	f[D.F_INVULN] = 0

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

func _knocked(f: PackedInt32Array) -> bool:
	return f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_HITSTUN, D.S_GETUP]

func _idol_pos() -> Array:
	return Stage.LAYOUTS[Stage.PH_RUINS]["objs"][Stage.RUINS_IDOL]["pos"]

## Inside one of the arcade's bumpers (lower than its top, deeper in than 30 mm)?
func _in_bumper(f: PackedInt32Array) -> bool:
	if f[D.F_Y] >= Stage.BUMPER_H: return false
	var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
	for bp in Stage.BUMPERS:
		var dx: int = f[D.F_X] - bp[0]
		var dz: int = f[D.F_Z] - bp[1]
		var m: int = Stage.BUMPER_R + r - 30
		if dx * dx + dz * dz < m * m: return true
	return false

func _setup() -> void:
	var widest := 0
	for k in FighterDB.hurt_r.size(): widest = maxi(widest, FighterDB.hurt_r[k])
	# the Ruins: the idol on its pedestal; its lane clear of starts, hatches, props, poles, spike tiles and blocks
	var r := _match(RUINS)
	_check("the Ruins' objects: the idol", Sim.obj_count(r) == 1 and Stage.obj_index(r, "idol") == Stage.RUINS_IDOL \
			and Sim.obj_kind(r, Stage.RUINS_IDOL) == D.OBJ_SWITCH and Stage.roll_state(r) == 0)
	var rl: Dictionary = Stage.LAYOUTS[Stage.PH_RUINS]
	var lane := [Stage.ROLL_LANE[0], Stage.ROLL_LANE[1], Stage.ROLL_LANE[2], Stage.ROLL_LANE[3]]
	var clear := true
	var what := ""
	for st in rl["starts"]: if _in_box(lane, st[0], st[1], 700): clear = false; what += " start"
	for h in rl["hatches"]: if _in_box(lane, h[0], h[1], 700): clear = false; what += " hatch"
	for pr in rl["props"]: if _in_box(lane, pr[1], pr[2], 700): clear = false; what += " prop"
	for pl in rl["poles"]: if _in_box(lane, pl[0], pl[1], Sim.POLE_R + 500): clear = false; what += " pole"
	for sset in rl["spikes"]:
		for c in sset: if _in_box(lane, c[0], c[1], Stage.SPIKE_HALF): clear = false; what += " spikes"
	for k in rl["plats"].size():
		var p: Array = rl["plats"][k]
		if p[5] == 1 and p[1] > lane[0] - 300 and p[0] < lane[1] + 300 and p[3] > lane[2] - 300 and p[2] < lane[3] + 100: clear = false; what += " block %d" % k
	var ped: Array = rl["plats"][Stage.RUINS_IDOL_PLAT]
	var ip := _idol_pos()
	_check("the idol's lane is clear of starts, hatches, props, poles, spike tiles and blocks; the idol on its pedestal at its north end", clear \
			and ped[5] == 1 and Stage.solid_at(r, ip[0], 200, ip[2]) == Stage.RUINS_IDOL_PLAT and ped[2] >= Stage.ROLL_LANE[3] \
			and ip[0] > lane[0] and ip[0] < lane[1] and ped[2] - (Stage.ROLL_TOP + Stage.ROLL_R) >= 0 and ped[2] - (Stage.ROLL_TOP + Stage.ROLL_R) < 500, what)
	_check("the lane keeps out of the stone face's fire and the avenue boulder's path ends", Stage.ROLL_LANE[1] < Stage.FIRE_TO_X - 1000 \
			and ped[2] > Stage.BOULDER_LANE + Stage.BOULDER_R)
	# Frostpeak: the cannon on its block, clear of starts, hatches, props, icicle spots and poles; the same in the blizzard
	var f := _match(FROST)
	_check("Frostpeak's objects: the cannon", Sim.obj_count(f) == 1 and Stage.obj_index(f, "cannon") == Stage.FROST_CANNON \
			and Sim.obj_kind(f, Stage.FROST_CANNON) == D.OBJ_SWITCH and Stage.cannon_state(f) == 0 and Stage.cannon_yaw(f) == Stage.CANNON_FACE)
	var fl: Dictionary = Stage.LAYOUTS[Stage.PH_FROST]
	var cb: Array = fl["plats"][Stage.FROST_CANNON_PLAT]
	var cclear: bool = cb[5] == 1 and Stage.solid_at(f, Stage.CANNON_AT[0], 300, Stage.CANNON_AT[1]) == Stage.FROST_CANNON_PLAT
	for st in fl["starts"]: if _in_box(cb, st[0], st[1], 1500): cclear = false
	for h in fl["hatches"]: if _in_box(cb, h[0], h[1], 1200): cclear = false
	for pr in fl["props"]: if _in_box(cb, pr[1], pr[2], 1200): cclear = false
	for pl in fl["poles"]: if _in_box(cb, pl[0], pl[1], 1500): cclear = false
	for sp in Stage.ICICLE_SPOTS: if _in_box(cb, sp[0], sp[1], Stage.ICICLE_R + 300): cclear = false
	_check("the cannon's block: solid, clear of starts, hatches, props, poles and icicle spots; its muzzle outside it", cclear \
			and Stage.SNOW_MUZZLE * Stage.SNOW_MUZZLE > (cb[1] - cb[0]) * (cb[1] - cb[0]) / 2)
	Sim._set_phase(f, Stage.PH_BLIZZARD)
	_check("the same cannon in the blizzard", Sim.obj_count(f) == 1 and Stage.cannon_state(f) == 0)
	# the Arcade: three bumpers, the same in the TILT; each clear of the claw's lanes, the blocks, the poles and the walls
	# by more than the widest fighter, of the hatches, props and starts
	var a := _match(ARCADE)
	var three := Sim.obj_count(a) == 3
	for i in 3: if Sim.obj_kind(a, i) != D.OBJ_BUMPER: three = false
	_check("the Arcade's objects: three bumpers (and the same list in the TILT)", three and is_same(Stage.LAYOUTS[Stage.PH_ARCADE]["objs"], Stage.LAYOUTS[Stage.PH_TILT]["objs"]) \
			and Stage.BUMPERS.size() == 3)
	var al: Dictionary = Stage.LAYOUTS[Stage.PH_ARCADE]
	var room := 2 * widest + 40
	var bclear := true
	var why := ""
	for k in Stage.BUMPERS.size():
		var bp: Array = Stage.BUMPERS[k]
		var e: Array = al["objs"][k]["pos"]
		if e[0] != bp[0] or e[1] != bp[1]: bclear = false; why += " pos%d" % k
		if Stage.half(a) - absi(bp[0]) - Stage.BUMPER_R < room or Stage.half(a) - absi(bp[1]) - Stage.BUMPER_R < room: bclear = false; why += " wall%d" % k
		for lz in Stage.CLAW_LANES: if absi(bp[1] - lz) < Stage.CLAW_HW + Stage.BUMPER_R + 300: bclear = false; why += " lane%d" % k
		for ph in [Stage.PH_ARCADE, Stage.PH_TILT]:
			for p in Stage.LAYOUTS[ph]["plats"]:
				if p[5] != 1: continue
				var gx: int = maxi(maxi(p[0] - bp[0], bp[0] - p[1]), 0)
				var gz: int = maxi(maxi(p[2] - bp[1], bp[1] - p[3]), 0)
				if FX.isqrt(gx * gx + gz * gz) - Stage.BUMPER_R < room: bclear = false; why += " block%d" % k
		for pl in al["poles"]:
			var dx: int = pl[0] - bp[0]
			var dz: int = pl[1] - bp[1]
			if FX.isqrt(dx * dx + dz * dz) - Stage.BUMPER_R - Sim.POLE_R < room: bclear = false; why += " pole%d" % k
		for j in Stage.BUMPERS.size():
			if j <= k: continue
			var ox: int = Stage.BUMPERS[j][0] - bp[0]
			var oz: int = Stage.BUMPERS[j][1] - bp[1]
			if FX.isqrt(ox * ox + oz * oz) - 2 * Stage.BUMPER_R < room: bclear = false; why += " pair%d%d" % [k, j]
		for h in al["hatches"]: if (h[0] - bp[0]) * (h[0] - bp[0]) + (h[1] - bp[1]) * (h[1] - bp[1]) < 1700 * 1700: bclear = false; why += " hatch%d" % k
		for pr in al["props"]: if (pr[1] - bp[0]) * (pr[1] - bp[0]) + (pr[2] - bp[1]) * (pr[2] - bp[1]) < 2000 * 2000: bclear = false; why += " prop%d" % k
		for st in al["starts"]: if (st[0] - bp[0]) * (st[0] - bp[0]) + (st[1] - bp[1]) * (st[1] - bp[1]) < 2000 * 2000: bclear = false; why += " start%d" % k
	_check("each bumper is clear of the claw's lanes, and of the walls, blocks, poles and each other by more than the widest fighter; of hatches, props and starts", bclear, why)
	Sim._set_phase(a, Stage.PH_TILT)
	_check("the bumpers carry on through the TILT", Sim.obj_count(a) == 3 and Sim.obj_kind(a, 0) == D.OBJ_BUMPER)

## A hit: about a second of rumbling, then the ball rolls down the lane from its top: whoever is low in it is knocked down
## (credited to the idol's hitter), the one nearer the top first; beside the lane, and the hitter in it, untouched.
func _idol_roll() -> void:
	var s := _match(RUINS, [0, 1, 2, 3], 411, 0)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var ip := _idol_pos()
	var lx := Stage.ROLL_X
	_put(b, lx, 0, 2500, 0)
	_put(c, lx - Stage.ROLL_R - 1200, 0, 0, 0)
	_put(d, lx + 200, 0, -5000, 0)
	_put(a, ip[0] + 1100, 0, ip[2], 3072)
	_step(s, 2)
	_swing(s, Stage.RUINS_IDOL)
	_check("a swing at the idol sets it off (P1's)", Sim.obj_last(s, Stage.RUINS_IDOL) > 0 and Sim.obj_field(s, Stage.RUINS_IDOL, D.O_OWNER) == 0 \
			and Stage.roll_state(s) == 1)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var warn := 0
	var b_hit := -1
	var d_hit := -1
	var b_vx := 0
	for k in Stage.ROLL_WARN + Stage.ROLL_TIME + 10:
		_put(a, lx, 0, -1500, 0)   # (the hitter, standing in the lane)
		if b_hit < 0: _put(b, lx, 0, 2500, 0)
		if d_hit < 0: _put(d, lx + 200, 0, -5000, 0)
		_put(c, lx - Stage.ROLL_R - 1200, 0, 0, 0)
		Sim.step(s, PackedByteArray(NONE))
		if Stage.roll_state(s) == 1: warn += 1
		if b_hit < 0 and b[D.F_HP] < hp[1]:
			b_hit = Stage.idol_ago(s) - Stage.ROLL_WARN
			b_vx = b[D.F_VX]
		if d_hit < 0 and d[D.F_HP] < hp[3]: d_hit = Stage.idol_ago(s) - Stage.ROLL_WARN
	_check("it rumbles for about a second first (the warning)", warn >= Stage.ROLL_WARN - 4, "%d ticks" % warn)
	_check("the ball knocks down whoever is low in the lane, credited to the idol's hitter", b_hit >= 0 and d_hit >= 0 and b[D.F_LASTHITBY] == 0 \
			and d[D.F_LASTHITBY] == 0 and _knocked(b), "at roll ticks %d and %d" % [b_hit, d_hit])
	_check("it rolls down from the top (the one nearer the top first), fast, and knocks them out of the lane", b_hit < d_hit and d_hit <= Stage.ROLL_TIME and b_vx != 0)
	_check("beside the lane: untouched; the hitter in it: untouched", c[D.F_HP] == hp[2] and a[D.F_HP] == hp[0])
	_check("then it sinks at the far end", Stage.roll_state(s) == 3 and Stage.roll_z(s) == Stage.ROLL_END)

## In the air over the ball as it passes (feet over ROLL_H): missed. After it sinks it's back for the next hit; with hazards
## off it works too.
func _idol_jumped_and_reset() -> void:
	var s := _match(RUINS, [0, 1, -1, -1], 421, 0)
	var b: PackedInt32Array = s.fighters[1]
	var hp := b[D.F_HP]
	_put(s.fighters[0], 4000, 0, -6000, 0)
	Sim.toggle_switch(s, Stage.RUINS_IDOL, 0)
	for k in Stage.ROLL_WARN + Stage.ROLL_TIME + 2:
		_put(b, Stage.ROLL_X, Stage.ROLL_H + 100, 0, 0, false)
		Sim.step(s, PackedByteArray(NONE))
	_check("in the air over it: missed", b[D.F_HP] == hp)
	_put(b, 4000, 0, 6000, 0)
	_step(s, Stage.ROLL_SINK + 10)
	_check("then it's gone back under the sand at the top", Stage.roll_state(s) == 0 and Stage.roll_z(s) == Stage.ROLL_END)
	_step(s, 720)
	var again := Sim.toggle_switch(s, Stage.RUINS_IDOL, 1)
	_step(s, Stage.ROLL_WARN - 2)
	_check("after its cooldown a hit sends it again, from the top", again and Stage.roll_state(s) == 1 and Stage.roll_z(s) == Stage.ROLL_TOP)

## No second hit for its cooldown; with hazards on it's held whenever its ball would roll while the avenues' boulder
## rumbles or rolls (hit at every chance through three boulders, it never rolls with one, and does roll between them).
func _idol_cooldown_and_the_boulder() -> void:
	var s := _match(RUINS, [0, 1, -1, -1], 431, 0)
	_put(s.fighters[1], 4000, 0, -6000, 0)
	var ip := _idol_pos()
	_put(s.fighters[0], ip[0] + 1100, 0, ip[2], 3072)
	_step(s, 2)
	_swing(s, Stage.RUINS_IDOL)
	var first := Sim.obj_last(s, Stage.RUINS_IDOL)
	_step(s, 300)
	_put(s.fighters[0], ip[0] + 1100, 0, ip[2], 3072)
	_step(s, 2)
	_swing(s, Stage.RUINS_IDOL)
	var held := Sim.obj_last(s, Stage.RUINS_IDOL) == first
	_step(s, 460)
	_put(s.fighters[0], ip[0] + 1100, 0, ip[2], 3072)
	_step(s, 2)
	_swing(s, Stage.RUINS_IDOL)
	_check("no second hit during the cooldown; after it, another", first > 0 and held and Sim.obj_last(s, Stage.RUINS_IDOL) != first)
	var h := _match(RUINS, [0, 1, -1, -1], 432, 1)
	var rolls := 0
	var clash := 0
	var last := -1
	for t in Stage.BOULDER_EVERY * 3 + 60:
		_put(h.fighters[0], -6600, 2500, 7000, 0)
		_put(h.fighters[1], 6600, 2500, -7000, 0)
		Sim.toggle_switch(h, Stage.RUINS_IDOL, 0)
		Sim.step(h, PackedByteArray(NONE))
		if Sim.obj_last(h, Stage.RUINS_IDOL) != last and Sim.obj_last(h, Stage.RUINS_IDOL) >= 0:
			last = Sim.obj_last(h, Stage.RUINS_IDOL)
			rolls += 1
		var rs := Stage.roll_state(h)
		if (rs == 1 or rs == 2) and Stage.boulder_state(h) != 0: clash += 1
	_check("hit at every chance: it rolls between the avenue boulders but never with one", rolls >= 3 and clash == 0, "%d rolls, %d ticks of clash" % [rolls, clash])
	var o := _match(RUINS, [0, 1, -1, -1], 433, 0)
	o.stage_timer = Stage.BOULDER_WARN_AT - 20
	_step(o, 1)
	_check("with hazards off it's never held", Sim.toggle_switch(o, Stage.RUINS_IDOL, 0))

## P1 hits the cannon: it turns after P1's nearest foe (P2, north of it), holds, then fires: P2 takes several snowballs
## (credited to P1), P1 standing on the line between them is never hit, P3 (farther from P1) and P4 off to the side
## untouched; one just off the line untouched.
func _cannon_volley() -> void:
	var s := _match(FROST, [0, 1, 2, 3], 441, 0)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var cx: int = Stage.CANNON_AT[0]
	var cz: int = Stage.CANNON_AT[1]
	_put(b, cx + 1500, 0, cz + 6500, 0)
	_put(c, -6000, 0, 3500, 0)
	# P4 just off the line, beyond P2 (farther from P1 than P2 is)
	var want := FX.atan2_q(1500, 6500)
	var off: int = Stage.SNOW_R + FighterDB.hurt_r[d[D.F_CHAR]] + 300
	var dx4: int = cx + 9000 * FX.sin_q(want) / 4096 + off * FX.cos_q(want) / 4096
	var dz4: int = cz + 9000 * FX.cos_q(want) / 4096 - off * FX.sin_q(want) / 4096
	_put(d, dx4, 0, dz4, 0)
	_put(a, cx + 1200, 0, cz, 3072)
	_step(s, 2)
	_swing(s, Stage.FROST_CANNON)
	_check("a swing at the cannon makes it P1's (aiming)", Sim.obj_last(s, Stage.FROST_CANNON) > 0 and Sim.obj_field(s, Stage.FROST_CANNON, D.O_OWNER) == 0 \
			and Stage.cannon_state(s) == 1)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var aimed := -1
	var hits := 0
	var last_hp: int = b[D.F_HP]
	var aim_ticks := 0
	for k in Stage.CANNON_BUSY + 5:
		_put(a, cx + 3500 * FX.sin_q(want) / 4096, 0, cz + 3500 * FX.cos_q(want) / 4096, 0)   # (P1 on the line, between the cannon and P2)
		_put(c, -6000, 0, 3500, 0)
		_put(d, dx4, 0, dz4, 0)
		Sim.step(s, PackedByteArray(NONE))
		if Stage.cannon_state(s) == 1: aim_ticks += 1
		if Stage.cannon_ago(s) == Stage.CANNON_AIM - 1: aimed = Stage.cannon_yaw(s)
		if b[D.F_HP] < last_hp:
			hits += 1
			last_hp = b[D.F_HP]
	_check("it aims for about a second first, turned toward P1's nearest foe", aim_ticks >= Stage.CANNON_AIM - 4 and absi(FX.ang_diff(aimed, want)) <= 12,
			"%d ticks, yaw %d want %d" % [aim_ticks, aimed, want])
	_check("its snowballs hit the one on the line, several times, credited to P1", hits >= 3 and b[D.F_LASTHITBY] == 0, "%d hits" % hits)
	_check("P1 on the line: never hit; P3 and the one just off the line: untouched", a[D.F_HP] == hp[0] and c[D.F_HP] == hp[2] and d[D.F_HP] == hp[3])
	_check("then it goes quiet and swings back to face the courtyard", Stage.cannon_state(s) == 0)
	_step(s, 120)
	_check("(back facing the courtyard)", Stage.cannon_yaw(s) == Stage.CANNON_FACE)

## While it tracks, the barrel follows a foe who moves; once it holds, it doesn't; a foe up high over the snowballs (on a
## crate stack) is missed.
func _cannon_tracks() -> void:
	var s := _match(FROST, [0, 1, -1, -1], 451, 0)
	var b: PackedInt32Array = s.fighters[1]
	var cx: int = Stage.CANNON_AT[0]
	var cz: int = Stage.CANNON_AT[1]
	_put(s.fighters[0], -6000, 0, -2000, 0)
	_put(b, -3000, 0, cz + 3000, 0)
	Sim.toggle_switch(s, Stage.FROST_CANNON, 0)
	var early := 0
	var held := 0
	for k in Stage.CANNON_AIM:
		if k == 14: _put(b, 2000, 0, cz + 5000, 0)
		if k == Stage.CANNON_TRACK + 2: _put(b, -4000, 0, cz + 4000, 0)
		Sim.step(s, PackedByteArray(NONE))
		if k == 12: early = Stage.cannon_yaw(s)
		if k == Stage.CANNON_TRACK + 1: held = Stage.cannon_yaw(s)
	var late := Stage.cannon_yaw(s)
	_check("tracking it turns after the foe (and after them when they move); holding it doesn't", absi(FX.ang_diff(early, FX.atan2_q(-3000, 3000))) <= 50 \
			and absi(FX.ang_diff(held, FX.atan2_q(2000, 5000))) <= 40 and late == held, "%d %d %d" % [early, held, late])
	var h := _match(FROST, [0, 1, -1, -1], 452, 0)
	var hb: PackedInt32Array = h.fighters[1]
	var hhp := hb[D.F_HP]
	var walk: Array = Stage.LAYOUTS[Stage.PH_FROST]["plats"][3]   # (the north-west walkway, 2.6 m; the snowballs pass under it)
	_put(h.fighters[0], 6000, 0, 6000, 0)
	Sim.toggle_switch(h, Stage.FROST_CANNON, 0)
	for k in Stage.CANNON_BUSY:
		_put(hb, (walk[0] + walk[1]) / 2, walk[4], (walk[2] + walk[3]) / 2, 0)
		Sim.step(h, PackedByteArray(NONE))
	_check("a foe up on the walkway, over the snowballs: missed", hb[D.F_HP] == hhp)

## A block in the way (the telescope plinth) stops the snowballs: the foe behind it is untouched.
func _cannon_blocked() -> void:
	var s := _match(FROST, [0, 1, -1, -1], 461, 0)
	var b: PackedInt32Array = s.fighters[1]
	var hp := b[D.F_HP]
	_put(s.fighters[0], -6000, 0, 6000, 0)
	var spent := 0
	Sim.toggle_switch(s, Stage.FROST_CANNON, 0)
	for k in Stage.CANNON_BUSY:
		_put(b, 0, 0, 5000, 0)   # (north of the plinth, straight up the line from the cannon)
		Sim.step(s, PackedByteArray(NONE))
	for k in Stage.CANNON_SHOTS: if Stage.snow_spent(s, k): spent += 1
	_check("a block in the way stops the snowballs (they splat on it)", b[D.F_HP] == hp and spent == Stage.CANNON_SHOTS, "%d of %d spent" % [spent, Stage.CANNON_SHOTS])

## No second volley during its cooldown; with hazards on it's held whenever its volley would fly while the icicles come
## (hit at every chance through three icicle cycles and into the blizzard, it never fires with them, and does between).
func _cannon_cooldown_and_the_icicles() -> void:
	var s := _match(FROST, [0, 1, -1, -1], 471, 0)
	_put(s.fighters[1], 6000, 0, 6000, 0)
	Sim.toggle_switch(s, Stage.FROST_CANNON, 0)
	var first := Sim.obj_last(s, Stage.FROST_CANNON)
	_step(s, 300)
	var held := not Sim.toggle_switch(s, Stage.FROST_CANNON, 0)
	_step(s, 430)
	_check("no second volley during the cooldown; after it, another", held and Sim.toggle_switch(s, Stage.FROST_CANNON, 0) and Sim.obj_last(s, Stage.FROST_CANNON) != first)
	var h := _match(FROST, [0, 1, -1, -1], 472, 1)
	var vols := 0
	var clash := 0
	var last := -1
	h.stage_timer = Stage.FROST_TIME - Stage.ICICLE_EVERY * 2 - 100
	for t in Stage.ICICLE_EVERY * 4:
		_put(h.fighters[0], -6400, 2600, 6400, 0)
		_put(h.fighters[1], 6400, 2600, -6400, 0)
		Sim.toggle_switch(h, Stage.FROST_CANNON, 0)
		Sim.step(h, PackedByteArray(NONE))
		if Sim.obj_last(h, Stage.FROST_CANNON) != last and Sim.obj_last(h, Stage.FROST_CANNON) >= 0:
			last = Sim.obj_last(h, Stage.FROST_CANNON)
			vols += 1
		if Stage.cannon_state(h) != 0 and Stage.icicle_state(h) != 0: clash += 1
	_check("hit at every chance: it fires between the icicles but never with them, into the blizzard too", vols >= 3 and clash == 0 \
			and h.stage_phase == Stage.PH_BLIZZARD, "%d volleys, %d ticks of clash" % [vols, clash])

## Touching a bumper on your feet: bounced straight away from it (a stagger, small damage with hazards on); the same bumper
## leaves you be for BUMP_CD, then bounces you again; with hazards off: bounced, no damage; in the air: knocked away, no
## damage; over its top: nothing.
func _bumper_bounce() -> void:
	var s := _match(ARCADE, [0, 1, -1, -1], 481, 1)
	var b: PackedInt32Array = s.fighters[1]
	var br: int = FighterDB.hurt_r[b[D.F_CHAR]]
	_put(s.fighters[0], 6000, 0, 6000, 0)
	var bp: Array = Stage.BUMPERS[1]
	var ang := 3500   # (north-west of it)
	var rr: int = Stage.BUMPER_R + br + 20
	_put(b, bp[0] + rr * FX.sin_q(ang) / 4096, 0, bp[1] + rr * FX.cos_q(ang) / 4096, 0)
	var hp := b[D.F_HP]
	Sim.step(s, PackedByteArray(NONE))
	var dirv := FX.atan2_q(b[D.F_VX], b[D.F_VZ])
	_check("touching a bumper: bounced straight away from it, staggered, a little damage", b[D.F_STATE] == D.S_HITSTUN and absi(FX.ang_diff(dirv, ang)) <= 40 \
			and b[D.F_HP] < hp and hp - b[D.F_HP] <= 10 and b[D.F_LASTHITBY] == -1 and Sim.obj_field(s, 1, D.O_OWNER) == 1,
			"dir %d want %d, damage %d" % [dirv, ang, hp - b[D.F_HP]])
	var bounced_again := false
	for k in Stage.BUMP_CD - 3:
		_put(b, bp[0] + rr * FX.sin_q(ang) / 4096, 0, bp[1] + rr * FX.cos_q(ang) / 4096, 0)
		Sim.step(s, PackedByteArray(NONE))
		if b[D.F_STATE] == D.S_HITSTUN: bounced_again = true
	var later := false
	for k in 8:
		_put(b, bp[0] + rr * FX.sin_q(ang) / 4096, 0, bp[1] + rr * FX.cos_q(ang) / 4096, 0)
		Sim.step(s, PackedByteArray(NONE))
		if b[D.F_STATE] == D.S_HITSTUN: later = true
	_check("the same bumper leaves them be for a moment, then bounces them again", not bounced_again and later)
	var o := _match(ARCADE, [0, 1, -1, -1], 482, 0)
	var ob: PackedInt32Array = o.fighters[1]
	_put(o.fighters[0], 6000, 0, 6000, 0)
	var ohp := ob[D.F_HP]
	_put(ob, bp[0], 0, bp[1] + Stage.BUMPER_R + br + 20, 2048)
	Sim.step(o, PackedByteArray(NONE))
	_check("with hazards off: bounced, no damage", ob[D.F_STATE] == D.S_HITSTUN and ob[D.F_VZ] > 0 and ob[D.F_HP] == ohp)
	var q := _match(ARCADE, [0, 1, -1, -1], 483, 1)
	var qb: PackedInt32Array = q.fighters[1]
	_put(q.fighters[0], 6000, 0, 6000, 0)
	var qhp := qb[D.F_HP]
	_put(qb, bp[0] + Stage.BUMPER_R + br + 20, 400, bp[1], 3072, false)
	Sim.step(q, PackedByteArray(NONE))
	var air_ok: bool = qb[D.F_VX] > 0 and qb[D.F_HP] == qhp
	_put(qb, bp[0] + Stage.BUMPER_R + br - 100, Stage.BUMPER_H + 50, bp[1], 3072, false)
	qb[D.F_VY] = 60
	Sim.step(q, PackedByteArray(NONE))
	_check("in the air beside it: knocked away, no damage; over its top: let be", air_ok and qb[D.F_VX] == 0 and qb[D.F_HP] == qhp)

## A crate thrown at a bumper ricochets off it (still the thrower's); one lying against it is pushed clear; a loose stone
## by it hops away.
func _bumper_things() -> void:
	var s := _match(ARCADE, [0, 1, -1, -1], 491, 0, 2)
	_put(s.fighters[0], 6000, 0, 6000, 0)
	_put(s.fighters[1], -6000, 0, 6000, 0)
	var bp: Array = Stage.BUMPERS[0]
	var ci := Sim._spawn_item(s, Sim.IK_CRATE, bp[0], 500, bp[1] + 1600)
	var it: PackedInt32Array = s.items[ci]
	it[D.I_STATE] = D.IS_FLYING
	it[D.I_OWNER] = 0
	it[D.I_VX] = 0; it[D.I_VY] = 70; it[D.I_VZ] = -90
	var back := false
	for k in 16:
		Sim.step(s, PackedByteArray(NONE))
		if it[D.I_STATE] == D.IS_FLYING and it[D.I_VZ] > 0: back = true
	_check("a crate thrown at a bumper ricochets off it, still the thrower's", back and it[D.I_OWNER] == 0)
	var li := Sim._spawn_item(s, Sim.IK_BARREL, bp[0] + 300, 0, bp[1])
	var lt: PackedInt32Array = s.items[li]
	lt[D.I_VY] = 0
	_step(s, 2)
	var ldx: int = lt[D.I_X] - bp[0]
	var ldz: int = lt[D.I_Z] - bp[1]
	_check("one lying against it is pushed clear", lt[D.I_STATE] == D.IS_GROUND and ldx * ldx + ldz * ldz >= Stage.BUMPER_R * Stage.BUMPER_R)
	var g: PackedInt32Array = s.stones[0]
	g[D.G_STATE] = D.GS_FREE
	g[D.G_X] = bp[0] - 200; g[D.G_Y] = 0; g[D.G_Z] = bp[1] + 300
	g[D.G_VX] = 0; g[D.G_VY] = 0; g[D.G_VZ] = 0
	_step(s, 1)
	var gdx: int = g[D.G_X] - bp[0]
	var gdz: int = g[D.G_Z] - bp[1]
	_check("a loose stone by it hops away", gdx * gdx + gdz * gdz > Stage.BUMPER_R * Stage.BUMPER_R and (g[D.G_VY] != 0 or g[D.G_Y] > 0))

## Holding the stick into a bumper from every side (between it and the wall too) for two and a half seconds, then away
## along the row: never inside it, never off the arena, and free of it at the end (nobody pinned between it and the
## wall).
func _bumper_not_stuck() -> void:
	var worst := 0
	var out := 0
	var pinned := 0
	for side in 8:
		var s := _match(ARCADE, [0, 1, -1, -1], 501 + side, 1)
		var b: PackedInt32Array = s.fighters[1]
		_put(s.fighters[0], -6000, 0, 6000, 0)
		var bp: Array = Stage.BUMPERS[side % 3]
		var ang := side * 512
		var rr: int = Stage.BUMPER_R + 1100
		_put(b, bp[0] + rr * FX.sin_q(ang) / 4096, 0, bp[1] + rr * FX.cos_q(ang) / 4096, 0)
		var run := 0
		var cpu := CpuBot.new(1, 7)
		var away: int = bp[0] + (1800 if side < 4 else -1800)
		for t in 300:
			# (P2's stick pushed toward the bumper's middle, then away along the row)
			var stick := cpu._stick_bits(bp[0] - b[D.F_X], bp[1] - b[D.F_Z], 150) if t < 150 else cpu._stick_bits(away - b[D.F_X], 0, 150)
			Sim.step(s, PackedByteArray([0, stick, 0, 0]))
			if _in_bumper(b):
				run += 1
				worst = maxi(worst, run)
			else: run = 0
			if absi(b[D.F_X]) > Stage.half(s) or absi(b[D.F_Z]) > Stage.half(s): out += 1
		var dx: int = b[D.F_X] - bp[0]
		var dz: int = b[D.F_Z] - bp[1]
		if dx * dx + dz * dz < (Stage.BUMPER_R + 1000) * (Stage.BUMPER_R + 1000): pinned += 1
	_check("running into a bumper from every side (the wall's too): never inside it, never off the arena, free of it after", worst < 3 and out == 0 and pinned == 0,
			"longest inside %d ticks, pinned %d, out %d" % [worst, pinned, out])

## Running and jumping into a pole on each stage still swings you round it (the new pole models are only looks).
func _poles_swing() -> void:
	for st in [RUINS, FROST, ARCADE]:
		var s := _match(st, [0, 1, -1, -1], 511 + st, 0)
		var pl: Array = Stage.layout(s)["poles"][0]
		var f: PackedInt32Array = s.fighters[0]
		_put(s.fighters[1], 6000, 0, -7000 if pl[1] > 0 else 7000, 0)
		_put(f, pl[0], 0, pl[1] - 1900, 0)
		var grabbed := false
		for k in 60:
			Sim.step(s, PackedByteArray([D.IN_UP | (D.IN_JUMP if k == 0 else 0), 0, 0, 0]))
			if f[D.F_STATE] == D.S_POLE: grabbed = true; break
		_check("stage %d: running and jumping into a pole swings you round it" % st, grabbed)

## Four CPUs brawling on each stage with the toys going off now and then: nobody is ever stuck inside the idol's pedestal,
## the cannon or a bumper (3 ticks running), or off the arena.
func _nobody_stuck() -> void:
	for st in [RUINS, FROST, ARCADE]:
		var s := Sim.new_match([0, 1, 2, 3], 521 + st, st)
		Sim.set_rules(s, 0, 2, 1, 0)
		var bots := []
		for p in 4:
			var bb := CpuBot.new(p, 41 + p); bb.level = 0.7; bots.append(bb)
		var run := [0, 0, 0, 0]
		var stuck := 0
		var out := 0
		var used := 0
		var bounces := 0
		var last := [-1, -1, -1]
		for t in 3600:
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			_poke(s, st, t)
			Sim.step(s, inp)
			for i in mini(Sim.obj_count(s), 3):
				if Sim.obj_last(s, i) != last[i]:
					last[i] = Sim.obj_last(s, i)
					if Sim.obj_kind(s, i) == D.OBJ_BUMPER: bounces += 1
					elif Sim.obj_field(s, i, D.O_OWNER) >= 0 and Sim.obj_field(s, i, D.O_OWNER) < 4 and Sim.obj_field(s, i, D.O_OWNER) != 2: used += 1
			for p in 4:
				var f: PackedInt32Array = s.fighters[p]
				if f[D.F_ACTIVE] == 0: continue
				var sk := Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z])
				var mine: bool = (st == RUINS and sk == Stage.RUINS_IDOL_PLAT) or (st == FROST and sk == Stage.FROST_CANNON_PLAT)   # (only the new
				if mine or (Stage.has_bumpers(s) and _in_bumper(f)):                                                         #  things: the pistons rise through bodies frozen in hitstop)
					run[p] += 1
					if run[p] == 3: stuck += 1
				else: run[p] = 0
				if absi(f[D.F_X]) > Stage.half(s) or absi(f[D.F_Z]) > Stage.half(s) or f[D.F_Y] < -100: out += 1
		_check("stage %d: CPUs brawling with the toys going off: never stuck in a block or bumper, never off the arena" % st, stuck == 0 and out == 0,
				"stuck %d, out %d, set off by a CPU %d times, bounces %d" % [stuck, out, used, bounces])

## (_nobody_stuck, _determinism) each stage's toy set off at fixed ticks (by seat 2; its cooldown cleared first, so it
## goes off whatever the CPUs did), and on the Arcade seat 2 put against a bumper.
func _poke(s: SimState, st: int, t: int) -> void:
	if st == RUINS and (t == 430 or t == 1500) and s.stage_phase == Stage.PH_RUINS:
		s.objs[Stage.RUINS_IDOL * D.O_SIZE + D.O_TIMER] = 0
		Sim.toggle_switch(s, Stage.RUINS_IDOL, 2)
	if st == FROST and (t == 360 or t == 1800) and (s.stage_phase == Stage.PH_FROST or s.stage_phase == Stage.PH_BLIZZARD):
		s.objs[Stage.FROST_CANNON * D.O_SIZE + D.O_TIMER] = 0
		Sim.toggle_switch(s, Stage.FROST_CANNON, 2)
	if st == ARCADE and (t == 497 or t == 1500) and Stage.has_bumpers(s):
		var f: PackedInt32Array = s.fighters[2]
		if f[D.F_ACTIVE] == 1 and f[D.F_HP] > 0 and f[D.F_STATE] != D.S_KO and f[D.F_STATE] != D.S_HELP:
			for g in s.fighters:   # (let go of them if someone holds them)
				if g[D.F_GRAB] == 2: g[D.F_GRAB] = -1
			if f[D.F_ITEM] >= 0: Sim._drop_item(s, 2, f)
			var bp: Array = Stage.BUMPERS[1]
			f[D.F_X] = bp[0]; f[D.F_Z] = bp[1] + Stage.BUMPER_R + FighterDB.hurt_r[f[D.F_CHAR]] + 10; f[D.F_Y] = 0
			f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
			f[D.F_GROUNDED] = 1; f[D.F_POLE] = -1; f[D.F_GRAB] = -1; f[D.F_INVULN] = 0
			Sim._set_state(f, D.S_IDLE)

## Four CPUs on each stage with the toy set off mid-run: the same inputs give the same checksums, and a clone taken at
## tick 500 (mid-roll, mid-volley, mid-bounce) and stepped with the same inputs stays in step.
func _determinism() -> void:
	for st in [RUINS, FROST, ARCADE]:
		var sums := []
		var mid := ""
		for run in 2:
			var s := Sim.new_match([0, 1, 2, 3], 530 + st, st)
			Sim.set_rules(s, 0, 2, 1, 0)
			var bots := []
			for p in 4:
				var bb := CpuBot.new(p, 61 + p); bb.level = 0.8; bots.append(bb)
			var snap: SimState = null
			var log_in := []
			for t in 2400:
				if t == 500:
					snap = s.clone()
					var bcd := Sim.obj_field(s, 1, D.O_HP) if st == ARCADE else 0
					mid = "ball %d, cannon %d, bumper waits %d" % [Stage.roll_state(s), Stage.cannon_state(s), bcd]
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

## A good CPU caught in the idol's lane gets out before the ball comes; one the cannon is aimed at gets out of its line
## before the snowballs come; most of the time.
func _cpu_dodges() -> void:
	var got := [0, 0]
	var tries := 6
	for k in tries:
		var r := _match(RUINS, [0, 1, -1, -1], 540 + k, 0)
		var rb := CpuBot.new(0, 80 + k)
		rb.level = 1.0
		_put(r.fighters[0], Stage.ROLL_X + (k % 3 - 1) * 300, 0, 3000 - 1700 * k, 0)
		_put(r.fighters[1], 6000, 0, 6000, 0)
		var rhp: int = r.fighters[0][D.F_HP]
		Sim.toggle_switch(r, Stage.RUINS_IDOL, 1)
		for t in Stage.ROLL_WARN + Stage.ROLL_TIME + 2:
			Sim.step(r, PackedByteArray([rb.next_input(r), 0, 0, 0]))
		if r.fighters[0][D.F_HP] == rhp: got[0] += 1
		var f := _match(FROST, [0, 1, -1, -1], 550 + k, 0)
		var fb := CpuBot.new(0, 90 + k)
		fb.level = 1.0
		var ang := (3700 + 160 * k) & 4095
		var dd := 4500 + 800 * k
		_put(f.fighters[0], Stage.CANNON_AT[0] + dd * FX.sin_q(ang) / 4096, 0, Stage.CANNON_AT[1] + dd * FX.cos_q(ang) / 4096, 0)
		_put(f.fighters[1], Stage.CANNON_AT[0] + 1400, 0, Stage.CANNON_AT[1] - 1600, 0)
		var fhp: int = f.fighters[0][D.F_HP]
		Sim.toggle_switch(f, Stage.FROST_CANNON, 1)
		for t in Stage.CANNON_BUSY:
			Sim.step(f, PackedByteArray([fb.next_input(f), 0, 0, 0]))
		if f.fighters[0][D.F_HP] == fhp: got[1] += 1
	_check("a CPU in the idol's lane gets out before the ball comes", got[0] >= tries - 1, "%d of %d" % [got[0], tries])
	_check("a CPU the cannon is aimed at gets out of its line before the snowballs come", got[1] >= tries - 1, "%d of %d" % [got[1], tries])

## Now and then a CPU near the idol / cannon sets it off at a foe it would catch.
func _cpu_uses_them() -> void:
	var used := [0, 0]
	var ip := _idol_pos()
	for k in 8:
		var r := _match(RUINS, [0, 1, -1, -1], 570 + k, 0)
		var rb := CpuBot.new(0, 110 + k)
		rb.level = 1.0
		_put(r.fighters[0], ip[0] + 2500, 0, ip[2] - 1500, 3072)
		for t in 300:
			_put(r.fighters[1], Stage.ROLL_X, 0, -2500, 0)
			Sim.step(r, PackedByteArray([rb.next_input(r), 0, 0, 0]))
		if Sim.obj_field(r, Stage.RUINS_IDOL, D.O_OWNER) == 0: used[0] += 1
		var f := _match(FROST, [0, 1, -1, -1], 580 + k, 0)
		var fb := CpuBot.new(0, 120 + k)
		fb.level = 1.0
		_put(f.fighters[0], Stage.CANNON_AT[0] - 2500, 0, Stage.CANNON_AT[1] + 1500, 1024)
		for t in 300:
			_put(f.fighters[1], 2000, 0, 2500, 0)
			Sim.step(f, PackedByteArray([fb.next_input(f), 0, 0, 0]))
		if Sim.obj_field(f, Stage.FROST_CANNON, D.O_OWNER) == 0: used[1] += 1
	_check("a CPU by the idol with a foe in the lane sometimes sets it off", used[0] >= 1, "%d of 8" % used[0])
	_check("a CPU by the cannon with a foe in range sometimes takes it", used[1] >= 1, "%d of 8" % used[1])

## While the claw comes and sweeps, a good CPU near a bumper (its foe on the bumper's far side) keeps clear of it rather
## than being bounced back into the claw's lane; and the claw doesn't catch it.
func _cpu_bumpers() -> void:
	var clean := 0
	var tries := 6
	for k in tries:
		var s := _match(ARCADE, [0, 1, -1, -1], 600 + k, 1)
		var cb := CpuBot.new(0, 140 + k)
		cb.level = 1.0
		# the claw's first lane is CLAW_LANES[0] (-3600): its warning from CLAW_WARN_AT
		s.stage_timer = Stage.CLAW_WARN_AT
		var bp: Array = Stage.BUMPERS[k % 3]
		_put(s.fighters[0], bp[0] + (k % 2 * 2 - 1) * 500, 0, bp[1] + Stage.BUMPER_R + 1300, 2048)
		var hp: int = s.fighters[0][D.F_HP]
		var bounced := false
		var last := -1
		for i in 3: last = maxi(last, Sim.obj_last(s, i))
		for t in Stage.CLAW_EVERY - Stage.CLAW_WARN_AT - 1:
			_put(s.fighters[1], bp[0], 0, -8000, 0)
			Sim.step(s, PackedByteArray([cb.next_input(s), 0, 0, 0]))
			for i in 3: if Sim.obj_last(s, i) > last and Sim.obj_field(s, i, D.O_OWNER) == 0: bounced = true
		if not bounced and s.fighters[0][D.F_HP] == hp: clean += 1
	_check("a CPU by a bumper while the claw comes keeps clear of it (and of the claw)", clean >= tries - 1, "%d of %d" % [clean, tries])
