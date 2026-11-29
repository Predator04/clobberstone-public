## Simple CPU opponent. Produces an input byte like a human pad would, so the
## sim (and netcode) can't tell the difference.
class_name CpuBot
extends RefCounted

var slot := 0
var rng := RandomNumberGenerator.new()
var hold := 0
var hold_ticks := 0
var think := 0
var level := 0.6   # 0..1 aggression/precision
var manning := 0   # ticks spent on a mounted cannon
var cannon_idle := 0   # ticks on it without a firing solution (gets off after CANNON_IDLE)
const CANNON_IDLE := 150
var gun_mood := false
# getting unstuck: walking into something that doesn't budge (a block, a crate, a wall)
var stuck := 0
var last_x := 0
var last_z := 0
var unstick := 0          # ticks left of the way-round move
var unstick_in := 0
var unstick_tries := 0
var stuck_limit := 10     # ticks of pushing without moving before trying a way round
## Fair play: a CPU attacks in short bursts, then gives ground for a moment (rest); it backs off a foe who is down,
## getting up or invulnerable instead of standing over them; and it prefers a foe nobody else is already beating on.
var shy_of := {}          # seat -> percent: that foe counts as this much farther off when picking whom to chase
                          # (the Arcade's early free-for-alls: the CPUs gang up on the player less; main._apply_arcade_levels)
var rest := 0             # ticks left of giving ground
var presses := 0          # attack presses in the current burst
var burst := 3            # presses before the next rest
var last_out := 0         # the input byte sent last tick (a press needs a release in between)
var jit_bits := 0         # stick wobble held for a while (sidesteps poles), instead of re-rolled every tick
var jit_ticks := 0
var alert := true         # notices hazards (meteors, lit bombs, rockets) this stretch; re-rolled every ALERT_TICKS
var alert_t := 0
const ALERT_TICKS := 12
var throw_mood := false   # in the mood to pick up a crate / barrel / bomb and throw it at someone nearby
var down_plan := false    # decided this knockdown how to get up
var down_mash := false
var down_roll := 0        # stick bits held while down: roll that way on getting up (0 = stand up in place)
var start_round := -1     # the round the perfect-start plan below was made for
var start_at := 99        # ticks from GO to press Attack (99: not trying); early = a false start
var ledge_wait := 0       # Foundry melt: ticks spent holding back at a platform's edge with nowhere to jump to
var lever_rolled := -1    # Rail Runner: the low-bridge cycle we last decided about the signal lever in ...
var lever_cyc := -1       # ... and the one we're on our way to throw it in (-1: not going). Hollowmoor Manor uses
                          # the pair for its gargoyle lever: the second we last decided in, and the frame we give up at
var net_ticks := 0        # Canopy Village: ticks spent standing on the net (the lower level) since we were last up
var goal_y := 0           # the height of the goal _decide last picked (Canopy Village: don't step off a deck for a foe up there)
var dodge_side := 0       # Frostpeak's snowball cannon: the way (+1 / -1 across its line) we started stepping out of it (0: not)
const STICK8 := [D.IN_UP, D.IN_UP | D.IN_RIGHT, D.IN_RIGHT, D.IN_DOWN | D.IN_RIGHT, D.IN_DOWN, D.IN_DOWN | D.IN_LEFT, D.IN_LEFT, D.IN_UP | D.IN_LEFT]
var zip_rolled := -1      # a zip line (any stage with one): the second we last decided whether to ride it in ...
var zip_until := -1       # ... and the frame we give up on getting onto it at (-1: not going)
## Not getting any closer: sliding along a prop's edge toward a foe tucked in a corner behind it moves us, so the
## stuck check above never fires. Count the ticks spent chasing a foe without closing in; after CHASE_GIVE_UP,
## go round (the same jump / sideways / back-off moves as when stuck).
var chase_who := -1       # the foe the plain chase at the end of _decide went for this tick (-1: not chasing)
var goal := -1            # what the last plan went for (a foe's seat, 100 + stone, 200 + item; -1: none / dodging etc.), kept through held inputs (tests/stone_race_probe.gd)
var chase_d := 0          # how far away they were
var chase_best := 0       # the closest we've got since the last progress
var chase_t := 0          # ticks chasing without closing in by CHASE_STEP
var chase_last := -1
## Probe-only (tests/cpu_feel_probe.gd): how many ticks after a foe's cue (their move starting, or its recovery
## starting for a punish) each reaction to it came; one entry per cue. View-only, never read by the bot.
var reacts := PackedInt32Array()
var react_key := -1
## Feel (tests/cpu_feel_probe.gd, 2026-11-05): a CPU that re-picked its target every tick dithered between two
## foes / a foe and a stone, and twitched the stick; one that answered a foe's swing on the tick it started read
## as a machine. So:
##  - a goal is kept at least COMMIT_TICKS unless another is much better (half the weighted distance squared) or
##    close by (COMMIT_NEAR), or the old one is gone;
##  - the stick doesn't turn right round within dir_hold ticks of the last turn, unless dodging something;
##  - each foe cue (a swing starting, a whiff's recovery) is noticed once, after a reaction time that scales with
##    level (never under REACT_MIN ticks), and answered or not on one roll, not a fresh roll every tick;
##  - low levels now and then hesitate a moment (daze) - openings a new player can use.
## All of it lives in the bot (its own rng, the state it's handed), like the rest: online the host's bot makes
## the seat's inputs and every peer is fed the same bytes.
const COMMIT_TICKS := 40
const COMMIT_NEAR := 1500
const REACT_MIN := 5
var commit_goal := -1
var commit_until := 0
var cues := {}            # cue key -> [answer it?, ticks before we can]
var dir_bits := 0         # the stick direction we're holding (0: none yet)
var dir_t := 0            # ticks since we turned to it
var urgent := false       # this tick's plan dodges something: no smoothing
var daze := 0
var combo_key := -1      # the chain link we rolled for (_combo_press)
var combo_go := false
const CHASE_STEP := 300
const CHASE_GIVE_UP := 75
## chase_who 100 + stone index / 200 + item index for pick-up goals: one given up on is skipped until give_up[key]
var give_up := {}
const GIVE_UP_TICKS := 180
var climb_tries := {}     # jumps made at a raised stone (key 100 + index) without getting it
var give_ups := {}        # times each one was given up on (the wait doubles)
const CLIMB_TRIES := 3
## A loose stone's distance (squared) is divided by STONE_PULL[stones we hold] when picking a goal; a foe carrying a
## stone by HOLDER_PULL_TWO more when we're one short (tests/stone_race_probe.gd).
static var STONE_PULL: Array[int] = [2, 3, 8]   # (static vars: tests/stone_race_probe.gd tries others, SR_PULL / SR_HPULL)
static var HOLDER_PULL_TWO := 3
const WANTED := [Sim.IK_CHEST, Sim.IK_HAMMER, Sim.IK_LAUNCHER, Sim.IK_SWORD, Sim.IK_PISTOL, Sim.IK_SHOTGUN, Sim.IK_SPEAR, Sim.IK_SHIELD, Sim.IK_UMBRELLA, Sim.IK_FROSTBLADE, Sim.IK_FIREBOTTLE, Sim.IK_MINE, Sim.IK_BOOMERANG, Sim.IK_WINDCHARM, Sim.IK_FURYCHARM, Sim.IK_SHACKLES, Sim.IK_SKATEBOARD,
	Sim.IK_GUSTFAN, Sim.IK_GRAPPLE, Sim.IK_PIE, Sim.IK_SPRINGBOOTS, Sim.IK_MAGNET, Sim.IK_DRUM, Sim.IK_ROCKETHAMMER, Sim.IK_CYCLONEBOMB, Sim.IK_STORMBLADE]

func _init(p_slot: int, seed: int = 0) -> void:
	slot = p_slot
	rng.seed = seed + p_slot * 7919

func next_input(s: SimState) -> int:
	var out := _next_input(s)
	if s.countdown > 0 and s.training == 0 and Sim.from_go(s) <= Sim.START_LATE: out = _start_try(s, out)
	if out & D.IN_JUMP and Stage.lowbridge_state(s) > 0: out = _duck_bridge(s, out)
	if out & D.IN_JUMP and s.stage_phase == Stage.PH_SHIP and Stage.heel_state(s) > 0: out = _duck_boom(s, out)
	last_out = out
	return out

func _next_input(s: SimState) -> int:
	var me: PackedInt32Array = s.fighters[slot]
	var want := _decide(s)
	if me[D.F_ACTIVE] == 0: return want
	if unstick > 0:
		unstick -= 1
		last_x = me[D.F_X]; last_z = me[D.F_Z]
		# jumps need a fresh press: let go of Jump every few ticks
		return unstick_in & ~D.IN_JUMP if unstick_in & D.IN_JUMP and unstick % 6 >= 3 else unstick_in
	want = _smooth(me, want)
	var dirs := want & (D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)
	if dirs != 0 and Stage.lava_on(s):
		want = _hop_gap(s, me, want, dirs)
		dirs = want & (D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)
	if dirs != 0 and s.stage_phase == Stage.PH_CANOPY and not urgent:
		want = _edge_guard(s, me, want, dirs)
		dirs = want & (D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)
	var walking: bool = s.round_over == 0 and me[D.F_GROUNDED] == 1 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN] and dirs != 0
	var mx: int = me[D.F_X] - last_x
	var mz: int = me[D.F_Z] - last_z
	last_x = me[D.F_X]; last_z = me[D.F_Z]
	if walking and mx * mx + mz * mz < 12 * 12: stuck += 1
	elif not walking or mx * mx + mz * mz > 25 * 25:
		stuck = maxi(stuck - 2, 0)
		if stuck == 0 and unstick_tries > 0 and s.frame % 120 == 0: unstick_tries -= 1
	if chase_who >= 0 and walking:
		if chase_who != chase_last or chase_d < chase_best - CHASE_STEP:
			chase_best = chase_d; chase_t = 0
		else:
			chase_t += 1
		chase_last = chase_who
	elif not walking and me[D.F_GROUNDED] == 1:
		chase_t = 0; chase_last = -1
	if chase_t >= CHASE_GIVE_UP:
		# a stone or item we can't get any closer to (inside / behind something): leave it for a while
		if chase_last >= 100: give_up[chase_last] = s.frame + GIVE_UP_TICKS
		chase_t = 0; chase_last = -1
		stuck = stuck_limit
	if stuck >= stuck_limit:
		stuck = 0
		unstick_tries += 1
		# first try jumping on / over it, then go round: sideways (alternating sides), then back off
		if unstick_tries % 3 == 1:
			unstick_in = dirs | D.IN_JUMP; unstick = 26
		else:
			unstick_in = _side_bits(dirs, unstick_tries % 3 == 2); unstick = 30 + rng.randi_range(0, 20)
		return unstick_in
	return want

## Walking: don't turn the stick right round (more than 90 degrees) within dir_hold ticks of the last turn (a
## twitch: the plan flipping between come-in and back-off, or two targets); keep going the way we were a moment
## longer instead. Dodging something (urgent) turns at once.
func _smooth(me: PackedInt32Array, want: int) -> int:
	var d := want & (D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)
	dir_t += 1
	if d == 0 or d == dir_bits: return want
	var hold_for := int(12.0 - 5.0 * level)   # (7 ticks at level 1, 11 at 0.2)
	if not urgent and dir_bits != 0 and dir_t < hold_for and me[D.F_GROUNDED] == 1 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
		var ax := (1 if d & D.IN_RIGHT else 0) - (1 if d & D.IN_LEFT else 0)
		var az := (1 if d & D.IN_UP else 0) - (1 if d & D.IN_DOWN else 0)
		var bx := (1 if dir_bits & D.IN_RIGHT else 0) - (1 if dir_bits & D.IN_LEFT else 0)
		var bz := (1 if dir_bits & D.IN_UP else 0) - (1 if dir_bits & D.IN_DOWN else 0)
		if ax * bx + az * bz < 0: return (want & ~(D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)) | dir_bits
	dir_bits = d
	dir_t = 0
	return want

## Rail Runner: no jumping up into the low bridge's girder: from a second before it comes until it has gone past
## (most of the time; a careless CPU forgets now and then).
func _duck_bridge(s: SimState, out: int) -> int:
	var me: PackedInt32Array = s.fighters[slot]
	if me[D.F_ACTIVE] == 0 or me[D.F_Y] >= Stage.LOWB_Y: return out
	var t := s.stage_timer % Stage.LOWB_EVERY
	var coming := t >= Stage.LOWB_SWEEP_AT - 60 and Stage.girder_x_at(t) > me[D.F_X] - 1500
	if coming and rng.randf() < 0.7 + 0.3 * level: return out & ~D.IN_JUMP
	return out

## Hollowmoor Manor (from _decide; -1: nothing to do here). Out of a chandelier's ring while it creaks and falls (out
## from its middle, away from the hall's middle if right under it); off the trapdoors while they warn or stand open; and,
## decided once a second, a CPU within 5 m of the gargoyle lever sometimes runs to it and swings while a foe stands on
## the shut trapdoors (it gives up after 4 s).
func _manor_moves(s: SimState, me: PackedInt32Array) -> int:
	var hall: bool = me[D.F_Y] > Stage.HALL_Y - 300
	var chs := Stage.chand_state(s)
	if (chs == 1 or chs == 2) and hall and me[D.F_Y] < Stage.HALL_Y + Stage.CHAND_HIT_H:
		var csp: Array = Stage.CHAND_SPOTS[Stage.chand_which(s)]
		var hx: int = me[D.F_X] - csp[0]
		var hz: int = me[D.F_Z] - csp[1]
		var rr: int = Stage.CHAND_R + 700
		if hx * hx + hz * hz < rr * rr and rng.randf() < 0.6 + 0.4 * level:
			if absi(hx) + absi(hz) < 200:
				hx = csp[0]; hz = csp[1]
			var ln := maxi(FX.isqrt(hx * hx + hz * hz), 1)
			var want_r: int = Stage.CHAND_R + 1800
			return _toward_exact(me, csp[0] + hx * want_r / ln, csp[1] + hz * want_r / ln)
	var ts := Stage.trap_state(s)
	var tb: Array = Stage.TRAP_BOX
	if ts != 0 and hall and me[D.F_GROUNDED] == 1 and me[D.F_X] > tb[0] - 400 and me[D.F_X] < tb[1] + 400 \
			and me[D.F_Z] > tb[2] - 400 and me[D.F_Z] < tb[3] + 400 and rng.randf() < 0.5 + 0.45 * level:
		# the nearest edge, and a step beyond it
		var dl: int = me[D.F_X] - tb[0]
		var dr: int = tb[1] - me[D.F_X]
		var dn: int = me[D.F_Z] - tb[2]
		var df: int = tb[3] - me[D.F_Z]
		var m := mini(mini(dl, dr), mini(dn, df))
		if m == dl: return _toward_exact(me, tb[0] - 1500, me[D.F_Z])
		if m == dr: return _toward_exact(me, tb[1] + 1500, me[D.F_Z])
		if m == dn: return _toward_exact(me, me[D.F_X], tb[2] - 1500)
		return _toward_exact(me, me[D.F_X], tb[3] + 1500)
	if ts == 0 and hall and me[D.F_GROUNDED] == 1 and Sim.obj_field(s, Stage.MANOR_LEVER, D.O_TIMER) == 0:
		var lp: Array = Stage.layout(s)["objs"][Stage.MANOR_LEVER]["pos"]
		var win: int = s.round_no * 100000 + s.stage_timer / 60
		if lever_rolled != win:
			lever_rolled = win
			if s.frame >= lever_cyc and _d2(me, lp[0], lp[2]) < 5000 * 5000 and _foe_on_trap(s) and rng.randf() < 0.15 + 0.35 * level:
				lever_cyc = s.frame + 240
		if s.frame < lever_cyc:
			var go := _toward_exact(me, lp[0], lp[2])
			if _d2(me, lp[0], lp[2]) < 1100 * 1100 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
				return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
			return go
	elif ts != 0:
		lever_cyc = -1
	return -1

## Someone this CPU would like to see fall through the trapdoors: a foe standing on them (shut).
func _foe_on_trap(s: SimState) -> bool:
	for p in s.fighters.size():
		if p == slot: continue
		var o: PackedInt32Array = s.fighters[p]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or o[D.F_GROUNDED] == 0 or Sim._ally(s, p, slot): continue
		if o[D.F_Y] == Stage.HALL_Y and Stage.in_trap(o[D.F_X], o[D.F_Z]): return true
	return false

## Scrapjaw Yard (from _decide; -1: nothing to do here). In or near the crusher's mouth while it hisses: straight out
## of it (then off to the side, off the conveyor); on the conveyor's far end as the next slam nears: off it sideways;
## under the magnet while it crackles (or with it settling over us): out of its ring, away from its middle (not into
## the mouth); and, decided once a second, a CPU within 6 m of the control booth with nobody at the crane sometimes
## runs to it and hits it (it gives up after 4 s).
func _scrap_moves(s: SimState, me: PackedInt32Array) -> int:
	if me[D.F_GROUNDED] == 0 or me[D.F_Y] >= Stage.CRUSH_HIT_H: return -1
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	var cb: Array = Stage.CRUSH_BOX
	var side := 1 if me[D.F_Z] >= 0 else -1
	var cst := Stage.crush_state(s)
	if (cst == 1 or cst == 2) and me[D.F_X] + r / 2 > cb[0] - 900 and absi(me[D.F_Z]) < cb[3] + 400 and rng.randf() < 0.6 + 0.4 * level:
		if me[D.F_X] + r / 2 > cb[0] - 200: return _toward_exact(me, cb[0] - 4000, me[D.F_Z] / 2)   # in the mouth: straight out
		return _toward_exact(me, cb[0] - 2400, side * 2800)                                           # in front of it: aside
	var ct := s.stage_timer % Stage.CRUSH_EVERY
	if s.hazards == 1 and Stage.on_belt(me[D.F_X], me[D.F_Z]) and me[D.F_X] > cb[0] - 2600 and ct > Stage.CRUSH_WARN_AT - 180 \
			and ct < Stage.CRUSH_HIT_AT and rng.randf() < 0.4 + 0.5 * level:
		return _toward_exact(me, me[D.F_X] - 700, side * 2400)
	var mi := Stage.SCRAP_MAGNET
	var mode := Sim.obj_state(s, mi)
	var mxz: Array = Stage.crane_xz(s, mi)
	var mdx: int = me[D.F_X] - int(mxz[0])
	var mdz: int = me[D.F_Z] - int(mxz[1])
	var md2 := mdx * mdx + mdz * mdz
	var own := Sim.crane_owner(s, mi)
	var after_me: bool = mode == Stage.CR_HUNT and Sim.obj_field(s, mi, D.O_OWNER) == slot and md2 < 1800 * 1800
	if own != slot and (mode == Stage.CR_CHARGE or after_me):
		var rr: int = Stage.MAG_R + r / 2 + 700
		if md2 < rr * rr and rng.randf() < 0.55 + 0.45 * level:
			if md2 < 200 * 200:   # right under it: out toward the yard's middle
				mdx = -me[D.F_X] + 1; mdz = -me[D.F_Z]
			var ln := maxi(FX.isqrt(mdx * mdx + mdz * mdz), 1)
			var want: int = Stage.MAG_R + r + 1400
			var tx: int = int(mxz[0]) + mdx * want / ln
			var tz: int = int(mxz[1]) + mdz * want / ln
			if Stage.in_crush(tx, tz, r): tx = cb[0] - 1500   # (not into the crusher)
			return _toward_exact(me, tx, tz)
	# the control booth: a foe in the yard and nobody at the crane: go and hit it now and then
	var bi := Stage.SCRAP_BOOTH
	var bp: Array = Stage.layout(s)["objs"][bi]["pos"]
	if Sim.crane_operator(s, mi) < 0 and Sim.obj_field(s, bi, D.O_TIMER) == 0 and me[D.F_Y] < 600:
		var win: int = s.round_no * 100000 + s.stage_timer / 60
		if lever_rolled != win:
			lever_rolled = win
			if s.frame >= lever_cyc and _d2(me, bp[0], bp[2]) < 6000 * 6000 and _foe_within(s, me, 12000) and rng.randf() < 0.12 + 0.3 * level:
				lever_cyc = s.frame + 240
		if s.frame < lever_cyc:
			var go := _toward_exact(me, bp[0], bp[2])
			if _d2(me, bp[0], bp[2]) < 1500 * 1500 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
				return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
			return go
	elif Sim.crane_operator(s, mi) >= 0:
		lever_cyc = -1
	return -1

## Tidewater Aquarium (from _decide; -1: nothing to do here). In or by the clam's mouth as its snap nears: straight out
## of its nearest side; on or by a geyser while it bubbles (or is about to): off it, away from its middle; and, decided
## once a second, a CPU within 7 m of the free flood valve (the hall dry) with a foe about sometimes runs to it and hits
## it (it gives up after 4 s).
func _aqua_moves(s: SimState, me: PackedInt32Array) -> int:
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	var lay: Dictionary = Stage.layout(s)
	var objs: Array = lay["objs"]
	var ci := Stage.AQUA_CLAM
	if me[D.F_Y] < Stage.CLAM_IN_H and Stage.in_clam(s, ci, me[D.F_X], me[D.F_Z], r + 900):
		var cst := Stage.clam_state(s, ci)
		if cst != Stage.CL_SHUT and cst != Stage.CL_SNAP and Stage.clam_left(s, ci) < 150 and rng.randf() < 0.6 + 0.4 * level:
			var p: Array = lay["plats"][Stage.AQUA_CLAM_PLAT]
			var out := r + 1400
			var dl: int = me[D.F_X] - p[0]
			var dr: int = p[1] - me[D.F_X]
			var dn: int = me[D.F_Z] - p[2]
			var df: int = p[3] - me[D.F_Z]
			var m := mini(mini(dl, dr), mini(dn, df))
			if m == dl: return _toward_exact(me, p[0] - out, me[D.F_Z])
			if m == dr: return _toward_exact(me, p[1] + out, me[D.F_Z])
			if m == dn: return _toward_exact(me, me[D.F_X], p[2] - out)
			return _toward_exact(me, me[D.F_X], p[3] + out)
	if me[D.F_Y] < 400:
		for gi in Stage.AQUA_GEYSERS:
			var e: Dictionary = objs[gi]
			if Stage.geyser_state(s, e) == 0 and (s.hazards == 0 or Stage.geyser_left(s, e) > Stage.GEYSER_WARN + 30): continue
			var box: Array = e["box"]
			var mg := r / 2 + 400
			if me[D.F_X] < box[0] - mg or me[D.F_X] > box[1] + mg or me[D.F_Z] < box[2] - mg or me[D.F_Z] > box[3] + mg: continue
			if rng.randf() >= 0.55 + 0.45 * level: continue
			var cx: int = (box[0] + box[1]) / 2
			var cz: int = (box[2] + box[3]) / 2
			var dx: int = me[D.F_X] - cx
			var dz: int = me[D.F_Z] - cz
			if dx == 0 and dz == 0: dx = -1
			var ln := maxi(FX.isqrt(dx * dx + dz * dz), 1)
			var want: int = (box[1] - box[0]) / 2 + r + 1300
			return _toward_exact(me, cx + dx * want / ln, cz + dz * want / ln)
	# the flood valve: free, the hall dry, a foe about: go and turn it now and then
	var vi := Stage.AQUA_VALVE
	var vp: Array = objs[vi]["pos"]
	if Sim.obj_field(s, vi, D.O_TIMER) == 0 and Stage.water_state(s) == 0 and me[D.F_Y] < 600:
		var win: int = s.round_no * 100000 + s.stage_timer / 60
		if lever_rolled != win:
			lever_rolled = win
			if s.frame >= lever_cyc and _d2(me, vp[0], vp[2]) < 7000 * 7000 and _foe_within(s, me, 12000) and rng.randf() < 0.12 + 0.3 * level:
				lever_cyc = s.frame + 240
		if s.frame < lever_cyc:
			var go := _toward_exact(me, vp[0], vp[2])
			if _d2(me, vp[0], vp[2]) < 1300 * 1300 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
				return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
			return go
	else:
		lever_cyc = -1
	return -1

## Stormbreak Galleon: no jumping up into the boom's sweep over the stern (from the creak until it has swung across;
## most of the time).
func _duck_boom(s: SimState, out: int) -> int:
	var me: PackedInt32Array = s.fighters[slot]
	if me[D.F_ACTIVE] == 0 or me[D.F_Z] > int(Stage.BOOM_PIVOT[1]) + 600: return out
	if Stage.heel_t(s) > Stage.BOOM_FROM + Stage.BOOM_SWEEP: return out
	if rng.randf() < 0.7 + 0.3 * level: return out & ~D.IN_JUMP
	return out

## Stormbreak Galleon and Castaway Island (from _decide; -1: nothing to do here). The helm thrown (the wheel creaking,
## the boom about to swing across the stern): off the cabin roof's front edge down to the deck. Decided once a second, a
## CPU within 6 m of the free helm with a foe up in the boom's reach sometimes climbs onto the quarterdeck and throws it;
## on the island, a CPU within 7 m of the X (not spent) sometimes runs to it and digs (both give up after 4 s).
func _galleon_moves(s: SimState, me: PackedInt32Array) -> int:
	if s.stage_phase == Stage.PH_ISLAND:
		if not Stage.dig_ready(s) or me[D.F_Y] >= 600 or me[D.F_GROUNDED] == 0:
			return -1
		var xp: Array = Stage.layout(s)["objs"][Stage.ISLAND_DIG]["pos"]
		var win: int = s.round_no * 100000 + s.stage_timer / 60 + 50000
		if lever_rolled != win:
			lever_rolled = win
			if s.frame >= lever_cyc and _d2(me, xp[0], xp[2]) < 7000 * 7000 and rng.randf() < 0.15 + 0.35 * level:
				lever_cyc = s.frame + 240
		if s.frame < lever_cyc:
			var go := _toward_exact(me, xp[0], xp[2])
			if _d2(me, xp[0], xp[2]) < 1000 * 1000 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
				return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
			return go
		return -1
	var hs := Stage.heel_state(s)
	if hs != 0 and Stage.heel_t(s) <= Stage.BOOM_FROM + Stage.BOOM_SWEEP and me[D.F_GROUNDED] == 1 \
			and me[D.F_Y] >= Stage.BOOM_Y - 200 and rng.randf() < 0.6 + 0.4 * level:
		return _toward_exact(me, me[D.F_X], -4200)   # (off the cabin roof's front edge, down onto the main deck)
	if s.stage_phase != Stage.PH_SHIP: return -1
	var hp: Array = Stage.layout(s)["objs"][Stage.SHIP_HELM]["pos"]
	if hs == 0 and Sim.obj_field(s, Stage.SHIP_HELM, D.O_TIMER) == 0 and me[D.F_GROUNDED] == 1:
		var win: int = s.round_no * 100000 + s.stage_timer / 60
		if lever_rolled != win:
			lever_rolled = win
			if s.frame >= lever_cyc and _d2(me, hp[0], hp[2]) < 6000 * 6000 and _foe_aft(s) and rng.randf() < 0.12 + 0.3 * level:
				lever_cyc = s.frame + 240
		if s.frame < lever_cyc:
			var go := _toward_exact(me, hp[0], hp[2])
			if me[D.F_Y] < int(hp[1]) - 300:
				# still on the main deck: jump at the quarterdeck's side as we come to it (the ledge grab pulls us up)
				if me[D.F_Z] < -4000 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
					return go | (D.IN_JUMP if (last_out & D.IN_JUMP) == 0 else 0)
				return go
			if _d2(me, hp[0], hp[2]) < 1100 * 1100 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
				return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
			return go
	elif hs != 0:
		lever_cyc = -1
	return -1

## A foe up where the galleon's boom would sweep them (the cabin roof, or the quarterdeck: they'd only have to jump).
func _foe_aft(s: SimState) -> bool:
	for p in s.fighters.size():
		if p == slot or Sim._ally(s, p, slot): continue
		var o: PackedInt32Array = s.fighters[p]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or o[D.F_STATE] == D.S_KO: continue
		if o[D.F_Y] >= 1500 and o[D.F_Z] < int(Stage.BOOM_PIVOT[1]) - 1500: return true
	return false

## Skyhook Dock (from _decide; -1: nothing to do here). The cargo net dropping (its path showing on the deck) or
## swinging: out of its path (in toward the winch or out past it, whichever is nearer), or jump it as it comes. Decided
## once a second, a CPU within 7 m of the free winch with a foe standing in the net's path sometimes runs to it and hits
## it (gives up after 4 s). Whoever swung it is never hit: they needn't move.
func _dock_moves(s: SimState, me: PackedInt32Array) -> int:
	var ws := Stage.winch_state(s)
	var own := Sim.obj_field(s, Stage.DOCK_WINCH, D.O_OWNER)
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	var wx: int = Stage.WINCH_AT[0]
	var wz: int = Stage.WINCH_AT[1]
	if (ws == 1 or ws == 2) and own != slot and not Sim._ally(s, own, slot) and me[D.F_GROUNDED] == 1 and me[D.F_Y] < Stage.NET_H \
			and Stage.in_net_path(me[D.F_X], me[D.F_Z], r + 1000):
		var dx: int = me[D.F_X] - wx
		var dz: int = me[D.F_Z] - wz
		var d := maxi(FX.isqrt(dx * dx + dz * dz), 1)
		if ws == 2 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND]:
			var ahead := (FX.atan2_q(dx, dz) - Stage.net_angle(s)) * Stage.winch_dir(s)
			if ahead > 150 and ahead < 560 and rng.randf() < 0.3 + 0.6 * level:
				return D.IN_JUMP if (last_out & D.IN_JUMP) == 0 else 0   # (it's about to reach us: over it)
		if rng.randf() < 0.6 + 0.4 * level:
			var want := Stage.NET_R + Stage.NET_HW + r + 900
			if d < Stage.NET_R: want = Stage.NET_R - Stage.NET_HW - r - 900
			var tx := wx + dx * want / d
			var tz := wz + dz * want / d
			var lim := Stage.half(s) - 600
			if absi(tx) > lim or absi(tz) > lim:   # (out past it would be off the dock: in toward the winch)
				want = Stage.NET_R - Stage.NET_HW - r - 900
				tx = wx + dx * want / d
				tz = wz + dz * want / d
			return _toward_exact(me, tx, tz)
	if ws == 0 and Sim.obj_field(s, Stage.DOCK_WINCH, D.O_TIMER) == 0 and me[D.F_GROUNDED] == 1 and me[D.F_Y] < 600:
		var wp: Array = Stage.layout(s)["objs"][Stage.DOCK_WINCH]["pos"]
		var win: int = s.round_no * 100000 + s.stage_timer / 60
		if lever_rolled != win:
			lever_rolled = win
			if s.frame >= lever_cyc and _d2(me, wp[0], wp[2]) < 7000 * 7000 and _foe_in_net_path(s) and rng.randf() < 0.12 + 0.3 * level:
				lever_cyc = s.frame + 240
		if s.frame < lever_cyc:
			var go := _toward_exact(me, wp[0], wp[2])
			if _d2(me, wp[0], wp[2]) < 1600 * 1600 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
				return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
			return go
	elif ws != 0:
		lever_cyc = -1
	return -1

## The next three old stages' toys (2026-11-28; from _decide; -1: nothing to do here). Gearworks Foundry: out of the
## ladle's channel while it tips and pours (to its nearer side); Clocktower Square: jump the bell's shockwave as it comes
## (or, out at the edge of its reach, run clear), off high ground near it by jumping as it rings; Rivetworks Depot: off
## the cart's track while it hoots and rolls (if it's coming our way). Whoever set it off is never hit: they needn't move.
## Decided once a second, a CPU within 7 m of the free lever / bell / cart with a foe where it would catch them
## sometimes goes and sets it off (gives up after 4 s).
func _upg2_moves(s: SimState, me: PackedInt32Array) -> int:
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	var low: bool = me[D.F_GROUNDED] == 1
	var free_state: bool = me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND]
	if s.stage_phase == Stage.PH_FOUNDRY:
		var ls := Stage.ladle_state(s)
		var lown := Sim.obj_field(s, Stage.FOUNDRY_LADLE, D.O_OWNER)
		if (ls == 1 or ls == 2) and lown != slot and not Sim._ally(s, lown, slot) and low and me[D.F_Y] < Stage.LADLE_H \
				and Stage.in_ladle_strip(me[D.F_X], me[D.F_Z], r + 700):
			if rng.randf() < 0.6 + 0.4 * level:
				var zm: int = (Stage.LADLE_STRIP[2] + Stage.LADLE_STRIP[3]) / 2
				var tz: int = Stage.LADLE_STRIP[3] + r + 900 if me[D.F_Z] >= zm else Stage.LADLE_STRIP[2] - r - 900
				return _toward_exact(me, me[D.F_X], tz)
		var lp: Array = Stage.layout(s)["objs"][Stage.FOUNDRY_LADLE]["pos"]
		var ready := ls == 0 and Sim.obj_field(s, Stage.FOUNDRY_LADLE, D.O_TIMER) == 0 and not Stage.ladle_locked(s)
		return _use_toy(s, me, ready, lp[0], lp[2], 1100, _foe_where(s, 0))
	if s.stage_phase == Stage.PH_CLOCK or s.stage_phase == Stage.PH_MIDNIGHT:
		var bs := Stage.bell_state(s)
		var bown := Sim.obj_field(s, Stage.CLOCK_BELL, D.O_OWNER)
		if (bs == 1 or bs == 2) and bown != slot and not Sim._ally(s, bown, slot) and low:
			var dx: int = me[D.F_X] - int(Stage.BELL_AT[0])
			var dz: int = me[D.F_Z] - int(Stage.BELL_AT[1])
			var d := FX.isqrt(dx * dx + dz * dz)
			var ago := Stage.bell_ago(s)
			if me[D.F_Y] >= Stage.BELL_LOW:
				# up on something near it: in the air as it rings
				if d <= Stage.BELL_SHAKE_R + r + 300 and bs == 1 and ago >= Stage.BELL_WIND - 7 and free_state and rng.randf() < 0.5 + 0.5 * level:
					return D.IN_JUMP if (last_out & D.IN_JUMP) == 0 else 0
			elif d <= Stage.BELL_R + r + 600:
				var reach := maxi(d - r, 0) * Stage.BELL_WAVE / Stage.BELL_R   # (the ring's tick that reaches us)
				var left := Stage.BELL_WIND + reach - ago
				if left <= 7 and left >= -2 and free_state:
					if rng.randf() < 0.45 + 0.55 * level: return D.IN_JUMP if (last_out & D.IN_JUMP) == 0 else 0
				elif left > 7 and d > Stage.BELL_R - 1800 and rng.randf() < 0.6 + 0.4 * level:
					var want := Stage.BELL_R + r + 900
					var dd := maxi(d, 1)
					return _toward_exact(me, int(Stage.BELL_AT[0]) + dx * want / dd, int(Stage.BELL_AT[1]) + dz * want / dd)
				elif left > 7:
					return 0   # (close in: stand ready to jump it)
		var bp: Array = Stage.layout(s)["objs"][Stage.CLOCK_BELL]["pos"]
		var bready := bs == 0 and Sim.obj_field(s, Stage.CLOCK_BELL, D.O_TIMER) == 0 and not Stage.bell_locked(s)
		return _use_toy(s, me, bready, bp[0], bp[2], 1900, _foe_where(s, 1))
	if s.stage_phase == Stage.PH_DEPOT:
		var cs := Stage.cart_state(s)
		var cown := Sim.obj_field(s, Stage.DEPOT_CART, D.O_OWNER)
		if (cs == 1 or cs == 2) and cown != slot and not Sim._ally(s, cown, slot) and low and me[D.F_Y] < Stage.CART_TOP \
				and Stage.on_track(me[D.F_X], me[D.F_Z], r + 900):
			var ahead := (me[D.F_X] - Stage.cart_x(s)) * Stage.cart_dir(s)
			if ahead > -(Stage.CART_HL + r + 300) and rng.randf() < 0.6 + 0.4 * level:
				var tz: int = Stage.TRACK[3] + r + 900 if me[D.F_Z] >= Stage.CART_Z else Stage.TRACK[2] - r - 900
				return _toward_exact(me, me[D.F_X], tz)
		var cx := Stage.cart_x(s)
		var cready := cs == 0 and Sim.obj_field(s, Stage.DEPOT_CART, D.O_TIMER) == 0
		return _use_toy(s, me, cready, cx, Stage.CART_Z, 2000, _foe_where(s, 2))
	return -1

## (_upg2_moves) Decided once a second: within 7 m of a ready toy at (x, z) with a foe where it would catch them, now and
## then run to it and hit it once within `reach` of its middle (gives up after 4 s).
func _use_toy(s: SimState, me: PackedInt32Array, ready: bool, x: int, z: int, reach: int, foe: bool) -> int:
	if ready and me[D.F_GROUNDED] == 1:
		var win: int = s.round_no * 100000 + s.stage_timer / 60 + s.stage_phase * 1000
		if lever_rolled != win:
			lever_rolled = win
			if s.frame >= lever_cyc and _d2(me, x, z) < 7000 * 7000 and foe and rng.randf() < 0.12 + 0.3 * level:
				lever_cyc = s.frame + 240
		if s.frame < lever_cyc:
			var go := _toward_exact(me, x, z)
			if _d2(me, x, z) < reach * reach and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
				return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
			return go
	elif not ready:
		lever_cyc = -1
	return -1

## A foe where a toy would catch them: 0 low in the ladle's channel, 1 low within the bell's reach (or up on something
## near it), 2 low on the cart's track ahead of it.
func _foe_where(s: SimState, what: int) -> bool:
	for p in s.fighters.size():
		if p == slot or Sim._ally(s, p, slot): continue
		var o: PackedInt32Array = s.fighters[p]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or o[D.F_STATE] == D.S_KO: continue
		var orr: int = FighterDB.hurt_r[o[D.F_CHAR]]
		match what:
			0:
				if o[D.F_Y] < Stage.LADLE_H and Stage.in_ladle_strip(o[D.F_X], o[D.F_Z], orr): return true
			1:
				var dx: int = o[D.F_X] - int(Stage.BELL_AT[0])
				var dz: int = o[D.F_Z] - int(Stage.BELL_AT[1])
				if dx * dx + dz * dz < (Stage.BELL_R - 500) * (Stage.BELL_R - 500): return true
			2:
				if o[D.F_Y] < Stage.CART_TOP and Stage.on_track(o[D.F_X], o[D.F_Z], orr) and (o[D.F_X] - Stage.cart_x(s)) * (1 if Stage.cart_x(s) < 0 else -1) > Stage.CART_HL: return true
	return false

## The last three old stages' toys (2026-11-28; from _decide; -1: nothing to do here). Sunscorch Ruins: out of the
## idol's lane while its ball rises and rolls, if it hasn't passed us yet (to the nearer side; west beside the altar,
## where the gap is too narrow); Frostpeak Observatory: from late in the cannon's aim through its volley, out of its line
## sideways (the barrel tracks faster than anyone runs, so this starts as the aim is about to lock: on the ice a body
## needs the run-up). Whoever set it off is never hit: they needn't move. Decided once a second, a CPU within 7 m of the
## ready idol / cannon with a foe it would catch sometimes goes and sets it off (_use_toy).
func _upg3_moves(s: SimState, me: PackedInt32Array) -> int:
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	var low: bool = me[D.F_GROUNDED] == 1
	if s.stage_phase == Stage.PH_RUINS:
		var rs := Stage.roll_state(s)
		var rown := Sim.obj_field(s, Stage.RUINS_IDOL, D.O_OWNER)
		if (rs == 1 or rs == 2) and rown != slot and not Sim._ally(s, rown, slot) and low and me[D.F_Y] < Stage.ROLL_H \
				and Stage.in_roll_lane(me[D.F_X], me[D.F_Z], r + 500) and me[D.F_Z] <= Stage.roll_z(s) + Stage.ROLL_R + r:
			if rng.randf() < 0.6 + 0.4 * level:
				var east := me[D.F_X] >= Stage.ROLL_X and absi(me[D.F_Z]) > 1500 + r + 300   # (beside the altar: no room east)
				var tx: int = Stage.ROLL_X + Stage.ROLL_R + r + 1200 if east else Stage.ROLL_X - Stage.ROLL_R - r - 1200
				return _toward_exact(me, tx, me[D.F_Z])
		var ip: Array = Stage.layout(s)["objs"][Stage.RUINS_IDOL]["pos"]
		var iready := rs == 0 and Sim.obj_field(s, Stage.RUINS_IDOL, D.O_TIMER) == 0 and not Stage.idol_locked(s)
		return _use_toy(s, me, iready, ip[0], ip[2], 1350, _foe_where3(s, 0))
	if s.stage_phase == Stage.PH_FROST or s.stage_phase == Stage.PH_BLIZZARD:
		var cs := Stage.cannon_state(s)
		var cown := Sim.obj_field(s, Stage.FROST_CANNON, D.O_OWNER)
		if cs != 0 and cown != slot and not Sim._ally(s, cown, slot) and me[D.F_Y] < Stage.SNOW_Y + Stage.SNOW_R \
				and Stage.cannon_ago(s) >= Stage.CANNON_TRACK - 24 and Stage.in_cannon_line(s, me[D.F_X], me[D.F_Z], r + 600):
			if rng.randf() < 0.6 + 0.4 * level:
				var yaw := Stage.cannon_yaw(s)
				var rx: int = me[D.F_X] - int(Stage.CANNON_AT[0])
				var rz: int = me[D.F_Z] - int(Stage.CANNON_AT[1])
				var side := 1 if (rx * FX.cos_q(yaw) - rz * FX.sin_q(yaw)) >= 0 else -1
				if dodge_side != 0 and Stage.cannon_ago(s) > 0: side = dodge_side   # (keep going the way we started)
				dodge_side = side
				return _toward_exact(me, me[D.F_X] + side * 3000 * FX.cos_q(yaw) / 4096, me[D.F_Z] - side * 3000 * FX.sin_q(yaw) / 4096)
		if cs == 0: dodge_side = 0
		var cready := cs == 0 and Sim.obj_field(s, Stage.FROST_CANNON, D.O_TIMER) == 0 and not Stage.cannon_locked(s)
		return _use_toy(s, me, cready, Stage.CANNON_AT[0], Stage.CANNON_AT[1], 1500, _foe_where3(s, 1))
	return -1

## A foe a toy would catch: 0 low in the idol's lane (south of the ball's top), 1 low on the ice within the snowballs'
## reach of the cannon.
func _foe_where3(s: SimState, what: int) -> bool:
	for p in s.fighters.size():
		if p == slot or Sim._ally(s, p, slot): continue
		var o: PackedInt32Array = s.fighters[p]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or o[D.F_STATE] == D.S_KO: continue
		var orr: int = FighterDB.hurt_r[o[D.F_CHAR]]
		match what:
			0:
				if o[D.F_Y] < Stage.ROLL_H and Stage.in_roll_lane(o[D.F_X], o[D.F_Z], orr) and o[D.F_Z] < Stage.ROLL_TOP - 1500: return true
			1:
				var dx: int = o[D.F_X] - int(Stage.CANNON_AT[0])
				var dz: int = o[D.F_Z] - int(Stage.CANNON_AT[1])
				var reach: int = Stage.SNOW_MUZZLE + Stage.SNOW_SPEED * Stage.SNOW_FLIGHT - 2000
				if o[D.F_Y] < Stage.SNOW_Y and dx * dx + dz * dz < reach * reach and dx * dx + dz * dz > 2500 * 2500: return true
	return false

## Clawtrap Arcade (2026-11-28): within reach of a pinball bumper, step sideways (along x) clear of it; -1 if none is near.
func _bumper_moves(me: PackedInt32Array) -> int:
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	for bp in Stage.BUMPERS:
		var dx: int = me[D.F_X] - int(bp[0])
		var dz: int = me[D.F_Z] - int(bp[1])
		var near: int = Stage.BUMPER_R + r + 1100
		if dx * dx + dz * dz < near * near:
			return _toward_exact(me, int(bp[0]) + (Stage.BUMPER_R + r + 1300) * (1 if dx >= 0 else -1), me[D.F_Z])
	return -1

## (the claw dodge) Where along x to head for a spot at depth tz: as we are, unless that's a bumper's: then beside it.
func _past_bumpers(me: PackedInt32Array, tz: int) -> int:
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	for bp in Stage.BUMPERS:
		var dx: int = me[D.F_X] - int(bp[0])
		if absi(tz - int(bp[1])) < Stage.BUMPER_R + r + 400 and absi(dx) < Stage.BUMPER_R + r + 400:
			return int(bp[0]) + (Stage.BUMPER_R + r + 1000) * (1 if dx >= 0 else -1)
	return me[D.F_X]

## A foe standing low in the cargo net's path (worth swinging it at).
func _foe_in_net_path(s: SimState) -> bool:
	for p in s.fighters.size():
		if p == slot or Sim._ally(s, p, slot): continue
		var o: PackedInt32Array = s.fighters[p]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or o[D.F_STATE] == D.S_KO or o[D.F_Y] >= Stage.NET_H: continue
		if Stage.in_net_path(o[D.F_X], o[D.F_Z], FighterDB.hurt_r[o[D.F_CHAR]]): return true
	return false

## Canopy Village (from _decide; -1: nothing to do here). Out of the coconut zone while the branch shakes (to the
## nearest spot outside it with deck underfoot, not into a hut); down on the net with the foe we're after up in the
## canopy (or after 4 s down there anyway), back up: a mushroom (from where a jump lands on its cap) or a deck's side
## (jump at it: the ledge grab pulls us up), whichever is nearer. (_canopy_route, after the zip line: over the bridges.)
func _canopy_moves(s: SimState, me: PackedInt32Array, ty: int) -> int:
	var r: int = FighterDB.hurt_r[me[D.F_CHAR]]
	var cs := Stage.coco_state(s)
	if cs == 1 or cs == 2:
		var sp: Array = Stage.coco_spot(s)
		if me[D.F_Y] >= int(sp[2]) - 300 and Stage.in_coco(s, me[D.F_X], me[D.F_Z], r + 1200) and rng.randf() < 0.6 + 0.4 * level:
			var best := -1
			var bx := 0
			var bz := 0
			for k in 16:
				var ang := k * 256
				var px: int = int(sp[0]) + ((Stage.COCO_R + 1200) * FX.sin_q(ang) >> 12)
				var pz: int = int(sp[1]) + ((Stage.COCO_R + 1200) * FX.cos_q(ang) >> 12)
				if Stage.surface_below(s, px, pz, me[D.F_Y] + 200) < int(sp[2]) - 100: continue   # (off the deck's edge)
				if Stage.solid_at(s, px, me[D.F_Y] + 100, pz, r) >= 0: continue                   # (into a hut or a mushroom)
				var d := _d2(me, px, pz)
				if best < 0 or d < best:
					best = d; bx = px; bz = pz
			if best >= 0: return _toward_exact(me, bx, bz)
	if me[D.F_GROUNDED] == 1 and me[D.F_Y] < Stage.NET_Y:
		net_ticks += 1
		if ty >= Stage.CANOPY_UP_Y - 300 or net_ticks > 240: return _off_the_net(s, me, r)
	elif me[D.F_GROUNDED] == 1:
		net_ticks = 0
	return -1

## Back up off the net: to the nearest of the mushrooms' take-off spots (where a standing jump at it comes down on its
## cap: no fighter can steer in the air) and the decks' sides (jump at one: the ledge grab pulls us up; not the far
## deck's, too high), and jump there.
func _off_the_net(s: SimState, me: PackedInt32Array, r: int) -> int:
	var def: Dictionary = FighterDB.defs[me[D.F_CHAR]]
	var lay: Dictionary = Stage.layout(s)
	var best := 1 << 60
	var gx := 0
	var gz := 0
	var mush := false
	var cx := 0
	var cz := 0
	var jump_bits := 0
	# a standing jump's reach: its speed (jump_hspeed; _jump_takeoff) for as long as it takes to come down on a cap;
	# the stick has eight ways, so the take-off spots lie out from the cap along those
	var vj: int = def["jump_vel"]
	var g: int = def["gravity"]
	var drop := vj * vj - 2 * g * Stage.MUSH_Y
	var reach: int = int(def.get("jump_hspeed", def["run_speed"])) * (vj + FX.isqrt(maxi(drop, 0))) / maxi(g, 1)
	for i in Stage.CANOPY_MUSH:
		var bx: Array = lay["objs"][i]["box"]
		var mx: int = (bx[0] + bx[1]) / 2
		var mz: int = (bx[2] + bx[3]) / 2
		for bits in STICK8:
			var ang := Sim._stick_angle(bits)
			var px: int = mx - (reach * FX.sin_q(ang) >> 12)
			var pz: int = mz - (reach * FX.cos_q(ang) >> 12)
			if absi(px) > Stage.half(s) - r or absi(pz) > Stage.half(s) - r: continue
			if Stage.solid_at(s, px, 100, pz, r + 100) >= 0: continue
			var clear := true
			for k in [1, 2, 3]:   # nothing up there under the arc to come down on instead (a deck's corner, a bridge)
				if Stage.surface_below(s, px + (mx - px) * k / 4, pz + (mz - pz) * k / 4, 9999) >= Stage.MUSH_Y + 200: clear = false
			if not clear: continue
			var d := _d2(me, px, pz) - 600 * 600   # (a mushroom is the better ride: a little preferred)
			if d < best:
				best = d; gx = px; gz = pz; mush = true; cx = mx; cz = mz; jump_bits = bits
	for k in [0, 1, 2]:   # decks N, L, R (F is too high to pull up onto from the net)
		var p: Array = lay["plats"][Stage.CANOPY_DECKS[k]]
		var px: int = clampi(me[D.F_X], p[0], p[1])
		var pz: int = clampi(me[D.F_Z], p[2], p[3])
		var d := _d2(me, px, pz)
		if d < best:
			best = d; gx = px; gz = pz; mush = false; cx = px; cz = pz
	var idle: bool = me[D.F_STATE] in [D.S_IDLE, D.S_RUN]
	var fresh := (last_out & D.IN_JUMP) == 0
	if mush:
		if _d2(me, gx, gz) < 260 * 260 or (me[D.F_STATE] == D.S_JUMPSQUAT):
			if me[D.F_STATE] != D.S_JUMPSQUAT and absi(me[D.F_VX]) + absi(me[D.F_VZ]) > 20: return 0   # (stop: a standing jump's reach)
			return jump_bits | (D.IN_JUMP if idle and fresh else 0)
		return _toward_exact(me, gx, gz)
	var go := _toward_exact(me, cx, cz)
	if _d2(me, cx, cz) < (r + 160) * (r + 160) and idle and fresh: return go | D.IN_JUMP
	return go

## Up in the canopy with the foe on another deck: over a whole bridge (to the far deck's from its end: hop up). On a
## bridge, along it to the end nearer the foe. -1: no bridge to take (or nothing to do: same deck).
func _canopy_route(s: SimState, me: PackedInt32Array, tx: int, tz: int) -> int:
	var lay: Dictionary = Stage.layout(s)
	var mine := Stage.canopy_deck_at(me[D.F_X], me[D.F_Z])
	var theirs := Stage.canopy_deck_at(tx, tz)
	if theirs < 0 or mine == theirs: return -1   # (a foe on a bridge, or on our deck: straight at them)
	var best := 1 << 60
	var go := -1
	for i in Stage.CANOPY_BRIDGES:
		if Sim.obj_state(s, i) != 0: continue
		var p: Array = lay["plats"][lay["objs"][i]["plat"]]
		var along_z: bool = p[3] - p[2] > p[1] - p[0]
		var c0 := [(p[0] + p[1]) / 2, p[2] - 700] if along_z else [p[0] - 700, (p[2] + p[3]) / 2]   # a step onto the deck at each end
		var c1 := [(p[0] + p[1]) / 2, p[3] + 700] if along_z else [p[1] + 700, (p[2] + p[3]) / 2]
		var d0 := Stage.canopy_deck_at(c0[0], c0[1])
		var d1 := Stage.canopy_deck_at(c1[0], c1[1])
		var on_it: bool = me[D.F_X] >= p[0] - 200 and me[D.F_X] <= p[1] + 200 and me[D.F_Z] >= p[2] - 200 and me[D.F_Z] <= p[3] + 200 \
				and absi(me[D.F_Y] - int(p[4])) < 100 and mine < 0
		if on_it:
			# along it to the end nearer the foe; up the far deck's side from its end
			var t0: int = (int(c0[0]) - tx) * (int(c0[0]) - tx) + (int(c0[1]) - tz) * (int(c0[1]) - tz)
			var t1: int = (int(c1[0]) - tx) * (int(c1[0]) - tx) + (int(c1[1]) - tz) * (int(c1[1]) - tz)
			var far: Array = c0 if t0 < t1 else c1
			var mid := [(p[0] + p[1]) / 2, (p[2] + p[3]) / 2]
			var gx: int = mid[0] if along_z else far[0]
			var gz: int = far[1] if along_z else mid[1]
			var walk := _toward_exact(me, gx, gz)
			var dk := Stage.canopy_deck_at(far[0], far[1])
			var up: bool = dk >= 0 and int(lay["plats"][Stage.CANOPY_DECKS[dk]][4]) > me[D.F_Y] + 300
			if up and _d2(me, far[0], far[1]) < 1500 * 1500 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN] and (last_out & D.IN_JUMP) == 0:
				return walk | D.IN_JUMP
			return walk
		if mine < 0 or theirs < 0 or mine == theirs: continue
		var near: Array
		var other: Array
		var od: int
		if d0 == mine:
			near = c0; other = c1; od = d1
		elif d1 == mine:
			near = c1; other = c0; od = d0
		else:
			continue
		var cost := FX.isqrt(_d2(me, near[0], near[1])) + FX.isqrt((other[0] - tx) * (other[0] - tx) + (other[1] - tz) * (other[1] - tz))
		if od != theirs: cost += 4000   # (to the deck between: the long way round)
		if cost < best:
			best = cost
			# to the step at our end, then across
			if _d2(me, near[0], near[1]) > 600 * 600: go = _toward_exact(me, near[0], near[1])
			else: go = _toward_exact(me, other[0], other[1])
	return go

## Riding a zip line: a foe just ahead and below gets a flying kick (Attack); over a deck near a foe we let go (Down);
## otherwise ride it to the end (it drops us off there).
func _zip_ride(s: SimState, me: PackedInt32Array) -> int:
	if me[D.F_SFRAME] < Sim.ZIP_HOLD_MIN + 2: return 0
	var below := Stage.surface_below(s, me[D.F_X], me[D.F_Z], me[D.F_Y])
	for q in s.fighters.size():
		if q == slot or Sim._ally(s, slot, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO or o[D.F_HP] <= 0 or o[D.F_GHOST] > 0: continue
		var d2 := _d2(me, o[D.F_X], o[D.F_Z])
		var dy: int = me[D.F_Y] - o[D.F_Y]
		if d2 < 1600 * 1600 and dy > 300 and dy < 2800 and (last_out & D.IN_ATTACK) == 0 and rng.randf() < 0.1 + 0.15 * level:
			return D.IN_ATTACK
		if d2 < 3200 * 3200 and below >= o[D.F_Y] - 300 and below > Stage.NO_FLOOR and rng.randf() < 0.05 + 0.1 * level:
			return D.IN_DOWN
	return 0

## A zip line (any stage with one; from _decide, -1: not now): decided once a second, a CPU near the line's high end
## whose goal is much nearer its low end rides it: to the spot under the line, a jump, Action as its hands come by
## the cable (gives up after a little over 3 s).
func _zip_moves(s: SimState, me: PackedInt32Array, tx: int, tz: int) -> int:
	if me[D.F_ITEM] >= 0 or me[D.F_POLECD] > 0: return -1
	var lay: Array = Stage.layout(s).get("objs", [])
	var zi := -1
	for i in mini(lay.size(), Sim.obj_count(s)):
		if int(lay[i]["kind"]) == D.OBJ_ZIP:
			zi = i
			break
	if zi < 0: return -1
	var e: Dictionary = lay[zi]
	var L := Sim.obj_field(s, zi, D.O_A)
	if L <= 0: return -1
	var a: Array = e["a"]
	var b: Array = e["b"]
	var lo: Array = b if int(b[1]) <= int(a[1]) else a
	var hi: Array = a if int(b[1]) <= int(a[1]) else b
	var win: int = s.round_no * 100000 + s.frame / 60
	if zip_rolled != win and me[D.F_GROUNDED] == 1:
		zip_rolled = win
		var d_me := _d2(me, tx, tz)
		var d_lo: int = (int(lo[0]) - tx) * (int(lo[0]) - tx) + (int(lo[2]) - tz) * (int(lo[2]) - tz)
		if s.frame >= zip_until and _d2(me, hi[0], hi[2]) < 4500 * 4500 and d_me > 6000 * 6000 and d_lo * 4 < d_me \
				and rng.randf() < 0.25 + 0.45 * level:
			zip_until = s.frame + 200
	if s.frame >= zip_until: return -1
	var def: Dictionary = FighterDB.defs[me[D.F_CHAR]]
	var hands: int = me[D.F_Y] + int(def["hurt_height"]) + 200
	var dx: int = int(b[0]) - int(a[0])
	var dy: int = int(b[1]) - int(a[1])
	var dz: int = int(b[2]) - int(a[2])
	var t := clampi(((me[D.F_X] - int(a[0])) * dx + (hands - int(a[1])) * dy + (me[D.F_Z] - int(a[2])) * dz) / L, Sim.ZIP_END * 3, L - Sim.ZIP_END * 3)
	var q := Sim.zip_point(e, L, t)
	var reach: int = int(e.get("reach", Sim.ZIP_REACH)) - 100
	var ex: int = me[D.F_X] - q[0]
	var ey: int = hands - q[1]
	var ez: int = me[D.F_Z] - q[2]
	if me[D.F_GROUNDED] == 0:
		if me[D.F_STATE] == D.S_AIR and ex * ex + ey * ey + ez * ez <= reach * reach:
			return D.IN_ACTION if (last_out & D.IN_ACTION) == 0 else 0
		return 0
	if not me[D.F_STATE] in [D.S_IDLE, D.S_RUN]: return -1
	if ex * ex + ez * ez < 350 * 350:
		if absi(me[D.F_VX]) + absi(me[D.F_VZ]) > 20: return 0   # (stop first: a running jump would carry us past it)
		return D.IN_JUMP if (last_out & D.IN_JUMP) == 0 else 0
	return _toward_exact(me, q[0], q[2])

## The countdown: better CPUs press Attack right on GO (a perfect start); worse ones miss it, or jump the gun.
func _start_try(s: SimState, out: int) -> int:
	if start_round != s.round_no:
		start_round = s.round_no
		var r := rng.randf()
		if r < 0.15 + 0.7 * level: start_at = rng.randi_range(-Sim.START_EARLY, Sim.START_LATE)   # on time
		elif r < 0.15 + 0.7 * level + 0.25 * (1.0 - level): start_at = -rng.randi_range(10, 40)   # too eager
		else: start_at = 99
	var t := Sim.from_go(s)
	out &= ~D.IN_ATTACK
	if t == start_at: out |= D.IN_ATTACK
	return out

## Foundry after the burst (the floor is molten): about to walk off a platform's edge? Jump the gap
## if there's a platform to land on that way; otherwise hold back at the edge (for a while: after
## 1-4 s by level with nowhere better to go, walk off and climb back up, as on any stage).
func _hop_gap(s: SimState, me: PackedInt32Array, want: int, dirs: int) -> int:
	if me[D.F_GROUNDED] == 0 or me[D.F_Y] < 300 or not me[D.F_STATE] in [D.S_IDLE, D.S_RUN]: return want
	# the world direction the stick points (undo the camera turn _stick_bits applies)
	var sx := (1 if dirs & D.IN_RIGHT else 0) - (1 if dirs & D.IN_LEFT else 0)
	var sz := (1 if dirs & D.IN_UP else 0) - (1 if dirs & D.IN_DOWN else 0)
	var cy := FX.cos_q(Sim.input_yaw)
	var sy := FX.sin_q(Sim.input_yaw)
	var wx := sx * cy + sz * sy
	var wz := -sx * sy + sz * cy
	var wl := maxi(FX.isqrt(wx * wx + wz * wz), 1)
	var ax: int = me[D.F_X] + wx * 650 / wl
	var az: int = me[D.F_Z] + wz * 650 / wl
	if Stage.surface_below(s, ax, az, me[D.F_Y] + Sim.STEP_UP) >= me[D.F_Y] - 300:
		ledge_wait = maxi(ledge_wait - 1, 0)
		return want   # not an edge
	for d in [1400, 2200, 3000]:
		var lx: int = me[D.F_X] + wx * d / wl
		var lz: int = me[D.F_Z] + wz * d / wl
		if Stage.surface_below(s, lx, lz, me[D.F_Y] + 900) >= 900:
			ledge_wait = 0
			return want | D.IN_JUMP if (last_out & D.IN_JUMP) == 0 else want   # (a jump needs a fresh press)
	ledge_wait += 1
	var wait := 60 + int(180.0 * level)   # (a careless CPU tries the melt sooner; a good one waits ~4 s for its foe to come)
	if ledge_wait > wait:
		if ledge_wait > wait + 80: ledge_wait = 0
		return want
	return want & ~(D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)

## Canopy Village: about to walk off a deck's (or a bridge's) edge with the goal still up in the canopy? Hold back at
## the edge (a fall to the net is a detour: the way round is a bridge, _canopy_route); after 1.5-3 s by level with
## nowhere better to go, step off anyway. A goal down on the net: off we go.
func _edge_guard(s: SimState, me: PackedInt32Array, want: int, dirs: int) -> int:
	if me[D.F_GROUNDED] == 0 or me[D.F_Y] < Stage.CANOPY_UP_Y or not me[D.F_STATE] in [D.S_IDLE, D.S_RUN]: return want
	if goal_y < me[D.F_Y] - 1200: return want
	var sx := (1 if dirs & D.IN_RIGHT else 0) - (1 if dirs & D.IN_LEFT else 0)
	var sz := (1 if dirs & D.IN_UP else 0) - (1 if dirs & D.IN_DOWN else 0)
	var cy := FX.cos_q(Sim.input_yaw)
	var sy := FX.sin_q(Sim.input_yaw)
	var wx := sx * cy + sz * sy
	var wz := -sx * sy + sz * cy
	var wl := maxi(FX.isqrt(wx * wx + wz * wz), 1)
	var ax: int = me[D.F_X] + wx * 700 / wl
	var az: int = me[D.F_Z] + wz * 700 / wl
	if Stage.surface_below(s, ax, az, me[D.F_Y] + Sim.STEP_UP) >= me[D.F_Y] - 300:
		ledge_wait = maxi(ledge_wait - 1, 0)
		return want   # not an edge
	ledge_wait += 1
	var wait := 90 + int(90.0 * level)
	if ledge_wait > wait:
		if ledge_wait > wait + 60: ledge_wait = 0
		return want
	return want & ~(D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)

## Stick bits at right angles to dirs (one side or the other).
func _side_bits(dirs: int, left: bool) -> int:
	var x := (1 if dirs & D.IN_RIGHT else 0) - (1 if dirs & D.IN_LEFT else 0)
	var z := (1 if dirs & D.IN_UP else 0) - (1 if dirs & D.IN_DOWN else 0)
	var sx := -z if left else z
	var sz := x if left else -x
	var b := 0
	if sx > 0: b |= D.IN_RIGHT
	elif sx < 0: b |= D.IN_LEFT
	if sz > 0: b |= D.IN_UP
	elif sz < 0: b |= D.IN_DOWN
	return b

func _decide(s: SimState) -> int:
	var me: PackedInt32Array = s.fighters[slot]
	chase_who = -1
	urgent = true
	var goal0 := goal
	goal = -1
	if rest > 0: rest -= 1
	if me[D.F_ACTIVE] == 1 and me[D.F_GHOST] > 0: return _ghost_play(s, me)
	if me[D.F_ACTIVE] == 0 or me[D.F_STATE] == D.S_KO or me[D.F_STATE] == D.S_HELP: return 0
	if alert_t > 0: alert_t -= 1
	else:
		alert_t = ALERT_TICKS
		alert = rng.randf() < 0.2 + 0.75 * level
	if me[D.F_STATE] == D.S_DOWN:
		hold_ticks = 0
		return _down_play(s, me)
	down_plan = false
	if me[D.F_STATE] == D.S_ZIP:   # riding a zip line
		hold_ticks = 0
		zip_until = -1
		return _zip_ride(s, me)
	if me[D.F_STATE] == D.S_MAGNET:   # held up by a crane's magnet: nothing to do till it drops us
		hold_ticks = 0
		return 0
	var rescue := _rescue_play(s, me)
	if rescue >= 0:
		hold_ticks = 0
		return rescue
	var dodge := _dodge_hand(s, me)
	if dodge != 0:
		hold_ticks = 0
		return dodge
	var ss := _sidestep_play(s, me)
	if ss != 0:
		hold_ticks = 0
		return ss
	var danger := _danger_play(s, me)
	if danger >= 0:
		hold_ticks = 0
		return danger
	var mp := _mob_play(s, me)
	if mp >= 0:
		hold_ticks = 0
		return mp
	var bp := _boss_play(s, me)
	if bp >= 0:
		hold_ticks = 0
		return bp
	var gun := _cannon_play(s, me)
	if gun >= 0:
		hold_ticks = 0
		return gun
	urgent = false
	if hold_ticks > 0:
		hold_ticks -= 1
		goal = goal0
		return hold
	urgent = true
	var pp := _party_play(s, me)
	if pp >= 0: return pp
	urgent = false
	# low levels: now and then a moment's hesitation (dodging things is above: that still happens)
	if daze > 0:
		daze -= 1
		goal = goal0
		return 0
	# (only with a foe close by: an opening to use; dawdling far off just kept a weak CPU out of the fight, and alive)
	if (s.frame + slot * 15) % 60 == 0 and rng.randf() < 0.5 * (1.0 - level) * (1.0 - level) and _foe_within(s, me, 3000):
		daze = rng.randi_range(15, 35)
	think -= 1
	# goal: free stone nearby (unless Power Changed) > nearest opponent
	var tx := 0
	var tz := 0
	var ty := 0
	var best := 1 << 60
	var target_is_enemy := false
	var stone_i := -1
	var c_score := -1   # the committed goal's score this tick (-1: it's gone)
	# the stone race (tests/stone_race_probe.gd): a loose stone counts as closer the nearer it brings us to Clobber Mode
	# (STONE_PULL by the stones we hold), and closer again while a foe sits one short (take it before they do)
	var mine := _stone_count(me)
	var foe_two := false
	for q in s.fighters.size():
		var oq: PackedInt32Array = s.fighters[q]
		if q != slot and not Sim._ally(s, slot, q) and oq[D.F_ACTIVE] == 1 and oq[D.F_PC] == 0 and _stone_count(oq) == D.STONE_COUNT - 1: foe_two = true
	if me[D.F_PC] == 0:
		for gi in s.stones.size():
			var st: PackedInt32Array = s.stones[gi]
			if st[D.G_STATE] != D.GS_FREE or _ignored(s, 100 + gi): continue
			var d: int = _d2(me, st[D.G_X], st[D.G_Z]) / STONE_PULL[mini(mine, STONE_PULL.size() - 1)]
			if foe_two: d /= 2
			if 100 + gi == commit_goal: c_score = d
			if d < best:
				best = d; tx = st[D.G_X]; tz = st[D.G_Z]; ty = st[D.G_Y]; stone_i = gi
	var enemy := -1
	var ebest := 1 << 60
	for q in s.fighters.size():
		if q == slot or Sim._ally(s, slot, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO: continue
		var d2 := _d2(me, o[D.F_X], o[D.F_Z])
		# a foe carrying stones is the one to go after (knock them loose before they transform)
		var ns := _stone_count(o)
		if ns > 0: d2 = d2 / (1 + ns * (ns + 1))
		# one short ourselves: whoever carries a stone carries the one we need
		if ns > 0 and mine == D.STONE_COUNT - 1: d2 /= HOLDER_PULL_TWO
		# someone in Clobber Mode: only worth taking on when we're strong or their gauge is low; otherwise keep away
		if o[D.F_PC] > 0 and not _can_fight_pc(me, o): d2 *= 16
		# a foe who is already reeling, down or invulnerable is a worse pick; so is one another fighter is on
		var d2_steady := d2   # (the foe we're on: a moment's stagger or a passer-by doesn't make us look elsewhere)
		if o[D.F_STATE] in [D.S_HITSTUN, D.S_LAUNCHED, D.S_DOWN, D.S_GETUP] or o[D.F_INVULN] > 0: d2 *= 4
		# a foe down in the Foundry's melt: not worth following in (they'll be bounced out)
		if o[D.F_Y] < 300 and o[D.F_GROUNDED] == 1 and Stage.lava_on(s): d2 *= 16
		for r in s.fighters.size():
			if r == slot or r == q or s.fighters[r][D.F_ACTIVE] == 0: continue
			var rx: int = s.fighters[r][D.F_X] - o[D.F_X]
			var rz: int = s.fighters[r][D.F_Z] - o[D.F_Z]
			if rx * rx + rz * rz < 1600 * 1600:
				d2 *= 2
				break
		if shy_of.has(q): d2 = d2 * int(shy_of[q]) / 100
		if q == commit_goal: c_score = d2_steady * int(shy_of.get(q, 100)) / 100
		if d2 < ebest:
			ebest = d2; enemy = q
	if enemy >= 0 and (ebest < best / 2 or best == 1 << 60):
		var o2: PackedInt32Array = s.fighters[enemy]
		tx = o2[D.F_X]; tz = o2[D.F_Z]; ty = o2[D.F_Y]; best = ebest; target_is_enemy = true
	goal = enemy if target_is_enemy else (100 + stone_i if stone_i >= 0 else -1)
	# stick with the goal we picked a moment ago unless this one is much better or right here (or the old one's gone)
	if goal >= 0 and goal != commit_goal:
		# (a loose stone worth going for always wins at once: the stone race comes first, tests/stone_race_probe.gd;
		# it's leaving a stone for a foe that needs the margin)
		var keep: bool = commit_goal >= 0 and commit_goal < 200 and c_score >= 0 and not (goal >= 100 and commit_goal < 100) \
				and (best * 2 >= c_score if s.frame < commit_until else best * 3 >= c_score * 2)   # (after the first moment: still a margin)
		if keep and _d2(me, tx, tz) < COMMIT_NEAR * COMMIT_NEAR:
			# the new one is right here: switch, unless the one we're on is right here too (two foes at arm's length)
			var cx: int = s.stones[commit_goal - 100][D.G_X] if commit_goal >= 100 else s.fighters[commit_goal][D.F_X]
			var cz: int = s.stones[commit_goal - 100][D.G_Z] if commit_goal >= 100 else s.fighters[commit_goal][D.F_Z]
			keep = _d2(me, cx, cz) < (COMMIT_NEAR + 600) * (COMMIT_NEAR + 600)
		if keep:
			goal = commit_goal
			best = c_score
			if goal >= 100:
				stone_i = goal - 100
				var sk: PackedInt32Array = s.stones[stone_i]
				tx = sk[D.G_X]; tz = sk[D.G_Z]; ty = sk[D.G_Y]; target_is_enemy = false
			else:
				enemy = goal; ebest = c_score
				var ok: PackedInt32Array = s.fighters[enemy]
				tx = ok[D.F_X]; tz = ok[D.F_Z]; ty = ok[D.F_Y]; target_is_enemy = true
		elif not (commit_goal >= 200 and s.frame < commit_until and commit_goal - 200 < s.items.size() and s.items[commit_goal - 200][D.I_STATE] == D.IS_GROUND):
			# (an item we're on our way to: the item pick below decides whether to keep going for it)
			commit_goal = goal
			commit_until = s.frame + COMMIT_TICKS
	urgent = true
	# burning patches (Fire Bottle): walk out of them
	if me[D.F_GROUNDED] == 1 and me[D.F_STATE] != D.S_ATTACK:
		for it in s.items:
			var live_mine: bool = it[D.I_KIND] == Sim.IK_MINE and it[D.I_USES] == Sim.MINE_ARMED and it[D.I_STATE] == D.IS_GROUND and it[D.I_OWNER] != slot and not Sim._ally(s, it[D.I_OWNER], slot)
			if it[D.I_STATE] == D.IS_NONE or (it[D.I_KIND] != Sim.IK_FIRE and not live_mine) or absi(it[D.I_Y] - me[D.F_Y]) > 400: continue
			if live_mine and rng.randf() > 0.3 + 0.6 * level: continue   # (doesn't always notice it)
			var fx2: int = me[D.F_X] - it[D.I_X]
			var fz2: int = me[D.F_Z] - it[D.I_Z]
			var fr: int = (Sim.MINE_TRIGGER_R + 400) if live_mine else (Sim.FIRE_R + 500)
			if fx2 * fx2 + fz2 * fz2 < fr * fr:
				return _toward_exact(me, me[D.F_X] + fx2 * 4 + 1, me[D.F_Z] + fz2 * 4 + 1)
	# Depot: get out from under the crane's crate
	if Stage.crane_state(s) > 0:
		var cs: Array = Stage.crane_spot(s)
		var cx2: int = me[D.F_X] - cs[0]
		var cz2: int = me[D.F_Z] - cs[1]
		if cx2 * cx2 + cz2 * cz2 < 1900 * 1900 and rng.randf() < 0.6 + 0.4 * level:
			return _toward_exact(me, me[D.F_X] + cx2 * 4 + 1, me[D.F_Z] + cz2 * 4 + 1)
	# Clawtrap Arcade: out of the claw's lane before it sweeps (or jump it as it comes)
	var cst := Stage.claw_state(s)
	if cst > 0 and me[D.F_Y] < Stage.CLAW_H and me[D.F_GROUNDED] == 1:
		var lz := Stage.claw_lane(s)
		var dzc: int = me[D.F_Z] - lz
		if absi(dzc) < Stage.CLAW_HW + 900:
			if cst == 2:
				var ahead: int = (me[D.F_X] - Stage.claw_x_at(s, s.stage_timer)) * Stage.claw_dir(s)
				if ahead > 2000 and ahead < 3200 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND]:
					return D.IN_JUMP if rng.randf() < 0.3 + 0.6 * level else 0
			if rng.randf() < 0.5 + 0.45 * level:
				var side := 1 if dzc > 0 or (dzc == 0 and lz < 0) else -1
				return _toward_exact(me, _past_bumpers(me, lz + side * (Stage.CLAW_HW + 2000)) if Stage.has_bumpers(s) else me[D.F_X], lz + side * (Stage.CLAW_HW + 2000))
	# Clawtrap Arcade (2026-11-28): while the claw comes and sweeps, keep sideways clear of the pinball bumpers (one would
	# bounce us back into its lane)
	if Stage.has_bumpers(s) and Stage.claw_state(s) > 0 and me[D.F_Y] < Stage.BUMPER_H + 600:
		var bm := _bumper_moves(me)
		if bm >= 0: return bm
	# Rail Runner: off the boxcar roofs (and the plank) before the low bridge comes over (the deck is under it); off a
	# steam valve while it passes (one would throw us up into it)
	var lbs := Stage.lowbridge_state(s)
	if lbs > 0 and me[D.F_GROUNDED] == 1:
		if me[D.F_Y] >= Stage.LOWB_Y:
			if rng.randf() < 0.6 + 0.4 * level:
				return _toward_exact(me, me[D.F_X], 1600)   # (the roofs' and the plank's near edge: z 3800 / 4500; the deck below)
		elif me[D.F_Y] < 300:
			# now and then a CPU near the signal lever runs to it and throws it (the viaduct: no bridge)
			var bcyc := s.round_no * 1000 + s.stage_timer / Stage.LOWB_EVERY
			var lp: Array = Stage.layout(s)["objs"][Stage.RAIL_LEVER]["pos"]
			if lever_rolled != bcyc:
				lever_rolled = bcyc
				if _d2(me, lp[0], lp[2]) < 4500 * 4500 and rng.randf() < 0.2 + 0.4 * level: lever_cyc = bcyc
			if lever_cyc == bcyc:
				var go := _toward_exact(me, lp[0], lp[2])
				if _d2(me, lp[0], lp[2]) < 900 * 900 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
					return go | (D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0)
				return go
			for e in Stage.layout(s).get("objs", []):
				if int(e["kind"]) != D.OBJ_PAD: continue
				var bx: Array = e["box"]
				if me[D.F_X] > bx[0] - 400 and me[D.F_X] < bx[1] + 400 and me[D.F_Z] > bx[2] - 400 and me[D.F_Z] < bx[3] + 400:
					var out_z: int = bx[2] - 1500 if me[D.F_Z] - bx[2] < bx[3] - me[D.F_Z] else bx[3] + 1500
					return _toward_exact(me, me[D.F_X], out_z)
	# Hollowmoor Manor: out of a creaking chandelier's ring; off the trapdoors while they warn; and now and then a CPU
	# near the gargoyle lever throws it while a foe stands on the trapdoors
	if s.stage_phase == Stage.PH_MANOR:
		var mo := _manor_moves(s, me)
		if mo >= 0: return mo
	# Scrapjaw Yard: out of the crusher's mouth while it hisses; off the conveyor's far end before a slam; out from under
	# the magnet while it crackles; and now and then a CPU near the control booth hits it to take the crane
	if s.stage_phase == Stage.PH_SCRAP:
		var sm := _scrap_moves(s, me)
		if sm >= 0: return sm
	# Tidewater Aquarium: out of the clam's mouth before it snaps; off a geyser while it bubbles; and now and then a CPU
	# near the flood valve turns it
	if s.stage_phase == Stage.PH_AQUA:
		var am := _aqua_moves(s, me)
		if am >= 0: return am
	# Stormbreak Galleon: off the cabin roof when the helm is thrown (the boom is coming across); now and then a CPU near
	# the helm throws it at a foe up there; on Castaway Island, now and then a CPU digs up the X
	if s.stage_phase == Stage.PH_SHIP or s.stage_phase == Stage.PH_SINK or s.stage_phase == Stage.PH_ISLAND:
		var gm := _galleon_moves(s, me)
		if gm >= 0: return gm
	# Skyhook Dock: out of the cargo net's path (or over it); now and then a CPU near the winch swings it at a foe
	if s.stage_phase == Stage.PH_DOCK or s.stage_phase == Stage.PH_WARN:
		var dm := _dock_moves(s, me)
		if dm >= 0: return dm
	# Gearworks Foundry, Clocktower Square, Rivetworks Depot: out of the ladle's channel, over the bell's shockwave, off
	# the cart's track; now and then a CPU near the lever / bell / cart sets it off at a foe
	if s.stage_phase == Stage.PH_FOUNDRY or s.stage_phase == Stage.PH_CLOCK or s.stage_phase == Stage.PH_MIDNIGHT or s.stage_phase == Stage.PH_DEPOT:
		var um := _upg2_moves(s, me)
		if um >= 0: return um
	# Sunscorch Ruins, Frostpeak Observatory (2026-11-28): out of the idol's lane while its ball comes, out of the snowball
	# cannon's line; now and then a CPU near the idol / cannon sets it off at a foe
	if s.stage_phase == Stage.PH_RUINS or s.stage_phase == Stage.PH_FROST or s.stage_phase == Stage.PH_BLIZZARD:
		var u3 := _upg3_moves(s, me)
		if u3 >= 0: return u3
	# Canopy Village: out from under the coconuts; back up off the net; over the bridges to a foe on another deck
	goal_y = ty
	if s.stage_phase == Stage.PH_CANOPY:
		var cm := _canopy_moves(s, me, ty)
		if cm >= 0: return cm
	# a zip line (Canopy Village's; any stage's): ride it toward a far-off goal now and then
	if Stage.has_zip(s):
		var zm := _zip_moves(s, me, tx, tz)
		if zm >= 0: return zm
	if s.stage_phase == Stage.PH_CANOPY and me[D.F_GROUNDED] == 1 and me[D.F_Y] >= Stage.CANOPY_UP_Y - 100 and ty >= Stage.CANOPY_UP_Y - 300:
		var cr := _canopy_route(s, me, tx, tz)
		if cr >= 0: return cr
	# Frostpeak: step out of the icicle rings
	if Stage.icicle_state(s) == 1:
		for sp in Stage.icicle_spots(s):
			var ix: int = me[D.F_X] - sp[0]
			var iz: int = me[D.F_Z] - sp[1]
			if ix * ix + iz * iz < (Stage.ICICLE_R + 600) * (Stage.ICICLE_R + 600) and rng.randf() < 0.55 + 0.4 * level:
				return _toward_exact(me, me[D.F_X] + ix * 4 + 1, me[D.F_Z] + iz * 4 + 1)
	# Ruins: get out of the boulder's avenue (or jump it as it comes), step off rattling spike tiles
	var bst := Stage.boulder_state(s)
	if bst > 0 and me[D.F_Y] < 1500 and me[D.F_GROUNDED] == 1:
		var lane: Array = Stage.boulder_lane(s)
		var dzl: int = me[D.F_Z] - lane[0]
		if absi(dzl) < Stage.BOULDER_R + 700:
			if bst == 2:
				var ahead: int = (me[D.F_X] - Stage.boulder_x(s)) * lane[1]
				if ahead > 3700 and ahead < 4500 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND]:
					return D.IN_JUMP if rng.randf() < 0.3 + 0.6 * level else 0
			if rng.randf() < 0.5 + 0.45 * level:
				var side := 1 if dzl > 0 or (dzl == 0 and lane[0] < 0) else -1
				return _toward_exact(me, me[D.F_X], lane[0] + side * (Stage.BOULDER_R + 2200))
	# Ruins: out of the stone face's line of fire before it breathes
	if Stage.fire_state(s) >= 1 and me[D.F_Y] < 1800 and me[D.F_X] > Stage.FIRE_TO_X - 900 and me[D.F_X] < Stage.FIRE_FROM_X + 200 and absi(me[D.F_Z]) < Stage.FIRE_HALF_W + 900:
		if rng.randf() < 0.55 + 0.45 * level:
			return _toward_exact(me, me[D.F_X], 2600 if me[D.F_Z] >= 0 else -2600)
	if Stage.spike_state(s) >= 1 and me[D.F_GROUNDED] == 1 and me[D.F_Y] < 150 and Stage.on_spikes(s, me[D.F_X], me[D.F_Z]):
		for c in Stage.layout(s)["spikes"][Stage.spike_set(s)]:
			if absi(me[D.F_X] - c[0]) <= Stage.SPIKE_HALF and absi(me[D.F_Z] - c[1]) <= Stage.SPIKE_HALF:
				return _toward_exact(me, me[D.F_X] + (me[D.F_X] - c[0]) * 4 + 1, me[D.F_Z] + (me[D.F_Z] - c[1]) * 4 + 1)
	# Foundry hazards: step off a vent that's about to blow; get off the floor before the flood
	if Stage.has_floor(s) and me[D.F_GROUNDED] == 1:
		var vents: Array = Stage.layout(s).get("vents", [])
		for i in vents.size():
			if Stage.vent_state(s, i) == 0: continue
			var vx: int = me[D.F_X] - vents[i][0]
			var vz: int = me[D.F_Z] - vents[i][1]
			var rr: int = vents[i][2] + 500
			if vx * vx + vz * vz < rr * rr:
				return _toward_exact(me, me[D.F_X] + vx * 4 + 1, me[D.F_Z] + vz * 4 + 1)
		if Stage.flood_state(s) >= 1 and me[D.F_Y] < 300:
			var pb := 1 << 60
			var px := 0
			var pz := 0
			for pl in Stage.layout(s)["plats"]:
				if pl[5] != 1 or Stage.top_of(s, pl) < 900 or Stage.top_of(s, pl) > 1800: continue   # (the melt's gear towers are 1.7 m)
				var cx: int = (pl[0] + pl[1]) / 2
				var cz: int = (pl[2] + pl[3]) / 2
				var dd := _d2(me, cx, cz)
				if dd < pb:
					pb = dd; px = cx; pz = cz
			if pb < 1 << 60:
				var go := _toward_exact(me, px, pz)
				if pb < 3200 * 3200: go |= D.IN_JUMP if (s.frame + slot) % 3 == 0 else 0
				return go
	urgent = false
	# treasure chests and weapons lying nearby: go and get them (burst a chest, pick a weapon up); food when
	# hurt; and now and then a crate, barrel or bomb to throw at a foe close by
	if me[D.F_ITEM] < 0 and me[D.F_PC] == 0:
		var mydef: Dictionary = FighterDB.defs[me[D.F_CHAR]]
		var hurt: bool = me[D.F_HP] * 2 < int(mydef["hp"])
		if (s.frame + slot * 13) % 120 == 0: throw_mood = rng.randf() < 0.15 + 0.45 * level
		var foe_d2 := 1 << 60
		if enemy >= 0: foe_d2 = _d2(me, s.fighters[enemy][D.F_X], s.fighters[enemy][D.F_Z])
		var ib := 3500 * 3500
		var ii := -1
		var food := false
		for i in s.items.size():
			var it: PackedInt32Array = s.items[i]
			if it[D.I_STATE] != D.IS_GROUND or absi(it[D.I_Y] - me[D.F_Y]) > 600: continue
			var k: int = it[D.I_KIND]
			var di := _d2(me, it[D.I_X], it[D.I_Z])
			if k == Sim.IK_FOOD:
				if not hurt or di >= 6000 * 6000: continue
				di = di / 16   # below half life: food comes first
			elif k in [Sim.IK_CRATE, Sim.IK_BARREL, Sim.IK_BOMB, Sim.IK_BIGCRATE]:
				if not throw_mood or foe_d2 > 5500 * 5500 or di > 1800 * 1800: continue
				if k == Sim.IK_BIGCRATE and not mydef.get("can_lift_heavy", false): continue
				if k == Sim.IK_BOMB and it[D.I_TIMER] > 0: continue   # a lit one lying about: leave it be
			elif not k in WANTED: continue
			if k == Sim.IK_MINE and it[D.I_USES] == Sim.MINE_ARMED: continue
			if _ignored(s, 200 + i): continue
			if 200 + i == commit_goal: di /= 2
			if di < ib:
				ib = di; ii = i; food = k == Sim.IK_FOOD
		if ii >= 0 and (ib < best or food) and (food or 200 + ii == commit_goal or commit_goal < 0 or s.frame >= commit_until or ib * 2 < best):   # (not a weapon a step closer than the stone we're after: the stone)
			var it2: PackedInt32Array = s.items[ii]
			goal = 200 + ii
			if commit_goal != goal:
				commit_goal = goal
				commit_until = s.frame + COMMIT_TICKS
			ib = _d2(me, it2[D.I_X], it2[D.I_Z])
			var reach := 800 if it2[D.I_KIND] != Sim.IK_CHEST else 1150   # a chest is solid: punch it from beside it
			var dm: Array = Sim._solid_dims(it2)
			if it2[D.I_KIND] != Sim.IK_CHEST and not dm.is_empty():
				reach = int(dm[0]) + int(mydef["hurt_radius"]) + 350   # crates and barrels are lifted from beside them
			if ib < reach * reach:
				hold = D.IN_ATTACK if it2[D.I_KIND] == Sim.IK_CHEST else D.IN_ACTION
				hold_ticks = 1
				return hold if (s.frame + slot) % 3 != 0 else 0
			chase_who = 200 + ii; chase_d = FX.isqrt(ib)
			return _toward_exact(me, it2[D.I_X], it2[D.I_Z])
	# transformed: the Clobber Bursts when they'll connect (fusion2 hits all around, fusion1 straight ahead): a CPU
	# that only punched in Clobber Mode made the big moment of the fight fizzle
	if me[D.F_PC] > 0 and enemy >= 0 and me[D.F_GROUNDED] == 1 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN] and last_out & (D.IN_JUMP | D.IN_ACTION | D.IN_ATTACK) == 0:
		var fo: PackedInt32Array = s.fighters[enemy]
		if not fo[D.F_STATE] in [D.S_DOWN, D.S_GETUP, D.S_KO] and fo[D.F_INVULN] == 0:
			var ed := FX.isqrt(_d2(me, fo[D.F_X], fo[D.F_Z]))
			var mdef: Dictionary = FighterDB.defs[me[D.F_CHAR]]
			var mix: Dictionary = mdef["move_index"]
			if mix.has("fusion2"):
				var f2: Dictionary = mdef["move_list"][mix["fusion2"]]
				if me[D.F_POW] >= int(f2["cost"]) and ed < int(f2["hit"]["r"]) - 400 and rng.randf() < 0.02 + 0.12 * level:
					return D.IN_JUMP | D.IN_ACTION
			if mix.has("fusion1"):
				var f1: Dictionary = mdef["move_list"][mix["fusion1"]]
				if me[D.F_POW] >= int(f1["cost"]) and ed < _move_reach(f1, fo) - 200 and rng.randf() < 0.02 + 0.12 * level:
					return D.IN_JUMP | D.IN_ATTACK
	# transformed: fire the Power Drive at foes at mid range
	if me[D.F_PC] > 0 and enemy >= 0 and me[D.F_POW] > 250 and ebest > 1800 * 1800 and ebest < 7500 * 7500:
		if (s.frame + slot * 7) % 45 == 0: return D.IN_ACTION
	# something to shoot or throw in hand: turn to the enemy and let fly
	if me[D.F_ITEM] >= 0 and enemy >= 0:
		var hk: int = s.items[me[D.F_ITEM]][D.I_KIND]
		var oe: PackedInt32Array = s.fighters[enemy]
		var ranged := hk == Sim.IK_LAUNCHER or hk == Sim.IK_PISTOL or (hk == Sim.IK_SHOTGUN and ebest < 4000 * 4000) or (hk == Sim.IK_BOOMERANG and ebest < 5500 * 5500) \
				or (hk == Sim.IK_GUSTFAN and ebest < 4200 * 4200) or (hk == Sim.IK_GRAPPLE and ebest < 9000 * 9000 and ebest > 2500 * 2500)
		var throwy := hk in [Sim.IK_CRATE, Sim.IK_BARREL, Sim.IK_BIGCRATE, Sim.IK_CHEST, Sim.IK_BOMB, Sim.IK_FIREBOTTLE, Sim.IK_MINE, Sim.IK_SHACKLES, Sim.IK_PIE, Sim.IK_CYCLONEBOMB]
		# the Thunder Drum: beat it once a foe is close enough to be stunned (then the usual chase does the rest)
		if hk == Sim.IK_DRUM and ebest < (Sim.DRUM_R - 500) * (Sim.DRUM_R - 500) and oe[D.F_STATE] != D.S_HITSTUN and me[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
			if (s.frame + slot) % 6 == 0: return D.IN_ATTACK
		if (ranged and ebest < 7000 * 7000 and ebest > 1500 * 1500) or (throwy and ebest < 4500 * 4500 and ebest > 1200 * 1200):
			var aim := _toward_exact(me, oe[D.F_X], oe[D.F_Z])
			if (s.frame + slot) % 10 == 0: return D.IN_ATTACK
			return aim
	# a foe in Clobber Mode we shouldn't take on: keep our distance (along a wall rather than into it)
	if target_is_enemy and s.fighters[enemy][D.F_PC] > 0 and not _can_fight_pc(me, s.fighters[enemy]) and me[D.F_GROUNDED] == 1:
		var pd := _d2(me, tx, tz)
		if pd < 4000 * 4000:
			var away := _toward_exact(me, me[D.F_X] * 2 - tx + 1, me[D.F_Z] * 2 - tz + 1)
			var edge := Stage.half(s) - 1800
			if absi(me[D.F_X]) > edge or absi(me[D.F_Z]) > edge: return _side_bits(away, slot % 2 == 0)
			return away
	if best == 1 << 60: return 0
	var b := _toward(me, tx, tz)
	# target up on a platform: run at it and jump when close
	var climb: int = ty - me[D.F_Y]
	if climb > 500 and me[D.F_GROUNDED] == 1 and best < 2600 * 2600:
		if not target_is_enemy and stone_i >= 0:
			# a stone up on a crate or block: a jump goes ~3 m (no steering in the air), so take off from 1.4-2.6 m
			# (closer: step back first), and after CLIMB_TRIES jumps that didn't get it, leave it for a while
			# (longer each time: CPUs used to sail over the same stone again and again)
			var key := 100 + stone_i
			if best < 1400 * 1400:
				return _toward_exact(me, me[D.F_X] * 2 - tx + 1, me[D.F_Z] * 2 - tz + 1)
			climb_tries[key] = int(climb_tries.get(key, 0)) + 1
			if int(climb_tries[key]) > CLIMB_TRIES:
				var n: int = int(give_ups.get(key, 0))
				give_up[key] = s.frame + GIVE_UP_TICKS * (1 << mini(n, 3))
				give_ups[key] = n + 1
				climb_tries[key] = 0
				return 0
		hold = _toward_exact(me, tx, tz) | D.IN_JUMP
		hold_ticks = 24
		return hold if (s.frame + slot) % 2 == 0 else _toward_exact(me, tx, tz)
	if target_is_enemy and best < 1400 * 1400 and climb > 900:
		return _toward_exact(me, tx, tz)
	if target_is_enemy and best < 1400 * 1400:
		var oe2: PackedInt32Array = s.fighters[enemy]
		var helpless: bool = oe2[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP] or oe2[D.F_INVULN] > 0
		# a chain that's landing: keep it going (one fresh press per link), even mid-rest; not a new burst
		var combo := _combo_press(s, me, oe2)
		if combo >= 0: return combo
		if helpless or rest > 0:
			# give them room: back away, and circle once there's a gap, instead of standing over them
			if best > 1150 * 1150: return _side_bits(_toward_exact(me, tx, tz), slot % 2 == 0)
			return _toward_exact(me, me[D.F_X] * 2 - tx + 1, me[D.F_Z] * 2 - tz + 1)
		var dist := FX.isqrt(_d2(me, tx, tz))
		var my_reach := _reach(me, oe2, "p1")
		# their swing whiffed and they're stuck in its recovery: step in and punish
		var whiff := _foe_recovering(oe2, me, dist)
		if whiff and me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND] \
				and _react(s, enemy, oe2, oe2[D.F_SFRAME] - int(Sim._move_def(oe2)["startup"]) - int(Sim._move_def(oe2)["active"]), 0, 0.2 + 0.7 * level):
			if dist <= my_reach + 150:
				presses += 1
				return D.IN_ATTACK if last_out & D.IN_ATTACK == 0 else 0
			return _toward_exact(me, tx, tz)
		# a swing already live and headed our way (a jump kick coming down, a lunging special): sidestep it
		if _foe_live(oe2, me, dist) and me[D.F_STATE] in [D.S_IDLE, D.S_RUN] and me[D.F_GROUNDED] == 1 and _react(s, enemy, oe2, oe2[D.F_SFRAME], 1, 0.1 + 0.6 * level):
			urgent = true
			hold = _side_bits(_toward_exact(me, tx, tz), (s.frame / 90 + slot) % 2 == 0)
			hold_ticks = 10
			return hold
		# an armoured swing winding up, or a whiffed jump attack's clumsy landing: that's what a grab is for
		if Sim.grab_bait(oe2) and me[D.F_ITEM] < 0 and me[D.F_GROUNDED] == 1 and oe2[D.F_GROUNDED] == 1 and me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND] \
				and dist <= int(FighterDB.defs[me[D.F_CHAR]]["grab_range"]) * Sim.GRAB_ARMOR_Q / 4096 and _react(s, enemy, oe2, oe2[D.F_SFRAME], 2, 0.15 + 0.7 * level):
			presses += 1
			return D.IN_ACTION if last_out & D.IN_ACTION == 0 else 0
		# they've started something slower than our punch and we're in reach: hit them out of it
		if _can_beat(oe2, me, dist) and me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND] and _react(s, enemy, oe2, oe2[D.F_SFRAME], 3, 0.15 + 0.7 * level):
			presses += 1
			return D.IN_ATTACK if last_out & D.IN_ATTACK == 0 else 0
		# a slow swing coming that would reach us: back out of range instead of trading into it
		if _foe_winding_up(oe2, me, dist) and me[D.F_STATE] in [D.S_IDLE, D.S_RUN] and _react(s, enemy, oe2, oe2[D.F_SFRAME], 4, 0.1 + 0.65 * level):
			urgent = true
			return _toward_exact(me, me[D.F_X] * 2 - tx + 1, me[D.F_Z] * 2 - tz + 1)
		b = 0
		# style: heavies (who can lift the big crates) look for throws; the quick set fights on the ground, in combos
		var heavy: bool = FighterDB.defs[me[D.F_CHAR]].get("can_lift_heavy", false)
		var r := rng.randf()
		if dist <= int(FighterDB.defs[me[D.F_CHAR]]["grab_range"]) and me[D.F_GROUNDED] == 1 and oe2[D.F_GROUNDED] == 1 and rng.randf() < (0.12 if heavy else 0.04) * level:
			b = D.IN_ACTION
		elif r < 0.55 * level:
			b = D.IN_ATTACK
			# out of our own punch's reach: walk in rather than swing at the air (worse CPUs swing anyway)
			if dist > my_reach + 100 and rng.randf() < 0.3 + 0.7 * level: b = _toward_exact(me, tx, tz)
		elif r < 0.7 * level: b = D.IN_JUMP | (D.IN_ATTACK if rng.randf() < 0.5 else D.IN_ACTION)   # a special
		elif r < 0.75 * level:
			# a throw, only from close enough to catch them (a grab at the air is a free hit for them)
			b = D.IN_ACTION if dist <= int(FighterDB.defs[me[D.F_CHAR]]["grab_range"]) else D.IN_ATTACK
		elif r < (0.8 if heavy else 0.77): b = _toward(me, tx, tz) | D.IN_JUMP
		if me[D.F_PC] > 0 and rng.randf() < 0.05: b = D.IN_ATTACK | D.IN_JUMP
		# a Clobber Mode foe whose gauge has run low can be thrown again: grab them
		if oe2[D.F_PC] > 0 and oe2[D.F_POW] < Sim.PC_THROWABLE and rng.randf() < 0.35 * level: b = D.IN_ACTION
		if b & (D.IN_ATTACK | D.IN_ACTION):
			presses += 1
			if presses >= burst:
				presses = 0
				burst = 2 + rng.randi_range(0, 1 + int(level * 3)) + (0 if heavy else 1)
				rest = (rng.randi_range(25, 55) + int((1.0 - level) * 40)) * (10 if heavy else 7) / 10
		hold = b
		hold_ticks = 2
		# release so the next press registers
		return b if (s.frame + slot) % 3 != 0 else 0
	# swing on a pole when an enemy is close to it: jump into the pole (the sim latches on)
	if enemy >= 0 and me[D.F_STATE] != D.S_POLE:
		var o3: PackedInt32Array = s.fighters[enemy]
		for pole in Stage.poles(s):
			var dpx: int = me[D.F_X] - pole[0]
			var dpz: int = me[D.F_Z] - pole[1]
			var dex: int = o3[D.F_X] - pole[0]
			var dez: int = o3[D.F_Z] - pole[1]
			if dpx * dpx + dpz * dpz < 1700 * 1700 and dex * dex + dez * dez < 1700 * 1700 and rng.randf() < 0.08 * level:
				hold = _toward_exact(me, pole[0], pole[1]) | D.IN_JUMP
				hold_ticks = 18
				return hold
	# while swinging: kick off toward the enemy once we've gone round a bit
	if me[D.F_STATE] == D.S_POLE:
		if me[D.F_SFRAME] > 14 and rng.randf() < 0.12: return D.IN_ATTACK
		return 0
	# grab items when passing by
	if not target_is_enemy and me[D.F_ITEM] < 0 and rng.randf() < 0.02 and _item_near(s, me, 900): b |= D.IN_ACTION
	if target_is_enemy:
		chase_who = enemy; chase_d = FX.isqrt(_d2(me, tx, tz))
	elif stone_i >= 0:
		chase_who = 100 + stone_i; chase_d = FX.isqrt(_d2(me, tx, tz))
	return b

## A Versus party mode's objective (Sim.party_on): -1 to fight / chase stones as usual.
##  Stone Keeper: carrying stones, keep away from foes closing in (the usual stone race does the rest).
##  King of the Hill: get to the ring; in it on our own, stay near its middle; a foe in it or about to hit us: fight.
##  Bomb Tag: carrying the bomb, run at the nearest foe (the usual close fighting lands the hit); otherwise keep away
##  from whoever carries it.
static var PARTY_AWARE := true   # (tests/party_probe.gd PP_BLIND=1: CPUs that ignore the party mode, to compare)
func _party_play(s: SimState, me: PackedInt32Array) -> int:
	if not PARTY_AWARE or not Sim.party_on(s) or me[D.F_PC] > 0 and s.party != Sim.PARTY_HILL: return -1
	if not me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND, D.S_AIR, D.S_JUMPSQUAT]: return -1
	var near := -1
	var nd := 1 << 60
	for q in s.fighters.size():
		var o: PackedInt32Array = s.fighters[q]
		if q == slot or Sim._ally(s, slot, q) or not Sim._standing(o): continue
		var d := _d2(me, o[D.F_X], o[D.F_Z])
		if d < nd:
			nd = d; near = q
	match s.party:
		Sim.PARTY_KEEPER:
			if _stone_count(me) == 0 or near < 0 or nd > 2600 * 2600 or not alert: return -1
			if s.fighters[near][D.F_PC] == 0 and rng.randf() > 0.25 + 0.5 * level: return -1
			var o2: PackedInt32Array = s.fighters[near]
			return _flee(s, me, me[D.F_X] - o2[D.F_X], me[D.F_Z] - o2[D.F_Z])
		Sim.PARTY_HILL:
			var h := Sim.hill_at(s)
			if int(h[1]) == Stage.NO_FLOOR: return -1
			var hx: int = int(h[0]); var hz: int = int(h[2])
			var dh := _d2(me, hx, hz)
			if Sim.in_hill(me, h):
				if near >= 0 and (Sim.in_hill(s.fighters[near], h) or nd < 1500 * 1500): return -1   # a foe to push out
				if dh > 900 * 900: return _toward_exact(me, hx, hz)
				return 0
			if near >= 0 and nd < 1200 * 1200 and dh > 2600 * 2600: return -1   # someone on us on the way: deal with them first
			var go := _toward_exact(me, hx, hz)
			# the ring up on a block: jump on from close by
			if int(h[1]) - me[D.F_Y] > 500 and dh < 3200 * 3200 and me[D.F_GROUNDED] == 1 and (s.frame + slot) % 2 == 0: go |= D.IN_JUMP
			chase_who = 300; chase_d = FX.isqrt(dh)
			return go
		Sim.PARTY_BOMB:
			var hp := Sim.bomb_holder(s)
			if hp == slot:
				if near < 0 or nd < 1400 * 1400: return -1   # close: the usual fighting lands the hit
				var o3: PackedInt32Array = s.fighters[near]
				chase_who = near; chase_d = FX.isqrt(nd)
				return _toward_exact(me, o3[D.F_X], o3[D.F_Z])
			if hp >= 0 and not Sim._ally(s, slot, hp):
				var b: PackedInt32Array = s.fighters[hp]
				var db := _d2(me, b[D.F_X], b[D.F_Z])
				if db < 4200 * 4200 and alert:
					return _flee(s, me, me[D.F_X] - b[D.F_X], me[D.F_Z] - b[D.F_Z])
	return -1

## Knocked out with ghosts on: hover over the fighter running away with the round (most life, Clobber Mode or
## stones) and drop a bomb on them now and then. Better CPUs lead their target and line up tighter.
func _ghost_play(s: SimState, me: PackedInt32Array) -> int:
	var best := -1
	var top := -1
	for q in s.fighters.size():
		if q == slot: continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0: continue
		var score: int = o[D.F_HP] + (300 if o[D.F_PC] > 0 else 0) + _stone_count(o) * 100
		if score > top:
			top = score
			best = q
	if best < 0: return 0
	var o2: PackedInt32Array = s.fighters[best]
	var lead := int(8.0 + 16.0 * level)   # a ghost's bomb takes ~25 ticks to fall: aim where they're going
	var wob := int((1.0 - level) * 1400.0)   # worse ghosts drift about
	var tx: int = o2[D.F_X] + o2[D.F_VX] * lead + int(sin(s.frame * 0.031 + slot) * wob)
	var tz: int = o2[D.F_Z] + o2[D.F_VZ] * lead + int(cos(s.frame * 0.027 + slot * 2) * wob)
	var d2 := _d2(me, tx, tz)
	var out := 0
	if d2 > 250 * 250: out = _toward_exact(me, tx, tz)
	if me[D.F_GHOSTCD] == 0 and d2 < 700 * 700 and last_out & D.IN_ACTION == 0 and rng.randf() < 0.03 + 0.12 * level:
		out |= D.IN_ACTION
	return out

## Our move hit (and can chain into another): press Attack again, a fresh press each link. -1: not combo time.
func _combo_press(s: SimState, me: PackedInt32Array, o: PackedInt32Array) -> int:
	if me[D.F_STATE] != D.S_ATTACK or me[D.F_MOVE] < 0 or me[D.F_MOVE] >= Sim.ITEM_MOVE_BASE or me[D.F_HITMASK] == 0: return -1
	if not o[D.F_STATE] in [D.S_HITSTUN, D.S_ATTACK]: return -1   # (knocked down or launched: the chain is over)
	var m := Sim._move_def(me)
	if (m["chain"] as Dictionary).is_empty() or me[D.F_SFRAME] < int(m["chain_from"]) - 3: return -1
	# (worse CPUs drop combos: one roll per link; a roll every tick kept nearly every chain going at any level)
	var key: int = s.frame - me[D.F_SFRAME]
	if key != combo_key:
		combo_key = key
		combo_go = rng.randf() < 0.2 + 0.8 * level
	if not combo_go: return -1
	return D.IN_ATTACK if last_out & D.IN_ATTACK == 0 else 0

## How far (centre to centre) a fighter's move reaches someone: the hit sphere's far edge, the lunge, their body.
func _reach(f: PackedInt32Array, o: PackedInt32Array, move: String) -> int:
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	if not def["move_index"].has(move): return 1000
	return _move_reach(def["move_list"][def["move_index"][move]], o)

func _move_reach(m: Dictionary, o: PackedInt32Array) -> int:
	var h: Dictionary = m.get("hit", {})
	return int(h.get("fwd", 600)) + int(h.get("r", 400)) + int(m.get("lunge", 0)) * int(m.get("lunge_frames", 0)) + int(FighterDB.defs[o[D.F_CHAR]]["hurt_radius"])

## The foe's swing is over (or missed) and they're in its recovery long enough for us to get a hit in.
func _foe_recovering(o: PackedInt32Array, me: PackedInt32Array, dist: int) -> bool:
	if o[D.F_STATE] != D.S_ATTACK or o[D.F_MOVE] < 0 or o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE: return false
	if o[D.F_HITMASK] != 0: return false   # (it hit someone: they may chain on)
	var m := Sim._move_def(o)
	var fr: int = o[D.F_SFRAME]
	return fr >= int(m["startup"]) + int(m["active"]) and int(m["total"]) - fr >= 6 and dist < 2600

## The foe is winding up a move that will reach us before ours lands (theirs is slow, or we're in its range only).
func _foe_winding_up(o: PackedInt32Array, me: PackedInt32Array, dist: int) -> bool:
	if o[D.F_STATE] != D.S_ATTACK or o[D.F_MOVE] < 0 or o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE: return false
	var m := Sim._move_def(o)
	if o[D.F_SFRAME] >= int(m["startup"]) or dist > _move_reach(m, me) + 150: return false
	return not _can_beat(o, me, dist)

## The foe's move is in its active frames (or about to be), hasn't hit anyone yet, and would reach us.
func _foe_live(o: PackedInt32Array, me: PackedInt32Array, dist: int) -> bool:
	if o[D.F_STATE] != D.S_ATTACK or o[D.F_MOVE] < 0 or o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE or o[D.F_HITMASK] != 0: return false
	var m := Sim._move_def(o)
	var fr: int = o[D.F_SFRAME]
	if not m["air"] or int(m["damage"]) < 30 or fr < int(m["startup"]) - 3 or fr >= int(m["startup"]) + int(m["active"]): return false
	return dist <= _move_reach(m, me) + 200

## The foe is winding up and our punch would land first (quicker than what's left of their wind-up, and in reach).
func _can_beat(o: PackedInt32Array, me: PackedInt32Array, dist: int) -> bool:
	if o[D.F_STATE] != D.S_ATTACK or o[D.F_MOVE] < 0 or o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE: return false
	var m := Sim._move_def(o)
	if o[D.F_SFRAME] >= int(m["startup"]) or "armor" in m.get("flags", []): return false
	var def: Dictionary = FighterDB.defs[me[D.F_CHAR]]
	var mine: Dictionary = def["move_list"][def["move_index"]["p1"]]
	return int(mine["startup"]) + 1 < int(m["startup"]) - o[D.F_SFRAME] and dist <= _reach(me, o, "p1")

## The SIDESTEP rule (Sim.MUT_SIDESTEP): a foe's swing is a few ticks from reaching us, so Drop with empty hands:
## a hop back out of it, or a roll round its side. Decided once per swing (more often the sharper the CPU), so a
## CPU doesn't dodge everything. With the rule off this returns before drawing a random number: the CPUs play
## exactly as they did.
var _ss_swing := {}   # foe seat -> the tick their current swing started (the one already decided on)
func _sidestep_play(s: SimState, me: PackedInt32Array) -> int:
	if (s.mutators & Sim.MUT_SIDESTEP) == 0 or not Sim._can_dodge(s, me): return 0
	if not me[D.F_STATE] in [D.S_IDLE, D.S_RUN] or (me[D.F_PREVIN] & D.IN_DISCARD) != 0: return 0
	for q in s.fighters.size():
		if q == slot or Sim._ally(s, slot, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] != D.S_ATTACK or o[D.F_MOVE] < 0: continue
		var m := Sim._move_def(o)
		if int(m["damage"]) <= 0: continue
		var left: int = int(m["startup"]) - o[D.F_SFRAME]   # ticks until it can hit
		if left < 2 or left > 6: continue   # (the sidestep is safe from its 3rd tick for 11: press 2 to 6 ticks ahead)
		var dx: int = me[D.F_X] - o[D.F_X]
		var dz: int = me[D.F_Z] - o[D.F_Z]
		var dist := int(sqrt(float(dx * dx + dz * dz)))
		if dist > _move_reach(m, me) + 150 or absi(me[D.F_Y] - o[D.F_Y]) > 900: continue
		if absi(FX.ang_diff(o[D.F_FACE], FX.atan2_q(dx, dz))) > 900: continue   # (swinging some other way)
		var started: int = s.frame - o[D.F_SFRAME]
		if int(_ss_swing.get(q, -1)) == started: continue   # already decided to take this one on the chin
		_ss_swing[q] = started
		if rng.randf() > 0.12 + 0.5 * level: continue
		if rng.randf() < 0.5: return D.IN_DISCARD   # a hop straight back
		var side := 1 if rng.randf() < 0.5 else -1
		return D.IN_DISCARD | _stick_bits(-dz * side, dx * side, 0)   # a roll round their side
	return 0

func _note_react(s: SimState, q: int, o: PackedInt32Array, late: int) -> void:
	var key: int = q * 1000000 + s.frame - o[D.F_SFRAME]
	if key == react_key: return
	react_key = key
	if reacts.size() < 4096: reacts.append(late)

## A foe's cue (their move started, kind = which answer) seen `late` ticks ago: do we answer it now? Rolled once
## per cue: whether we answer at all (chance) and how quickly (_react_ticks).
func _react(s: SimState, q: int, o: PackedInt32Array, late: int, kind: int, chance: float) -> bool:
	var key: int = (q * 1000000 + s.frame - o[D.F_SFRAME]) * 8 + kind
	if not cues.has(key):
		if cues.size() > 24: cues.clear()
		cues[key] = [rng.randf() < chance, _react_ticks()]
	var c: Array = cues[key]
	if not c[0] or late < int(c[1]): return false
	_note_react(s, q, o, late)
	return true

## Ticks from seeing something to answering it: 6-9 at level 1 (quick, but a person's quick), 13-19 at 0.5, 16-23 at 0.2.
func _react_ticks() -> int:
	return maxi(REACT_MIN, int(round(19.0 - 13.0 * level)) + rng.randi_range(0, 3 + int(6.0 * (1.0 - level))))

func _foe_within(s: SimState, me: PackedInt32Array, r: int) -> bool:
	for q in s.fighters.size():
		if q == slot or Sim._ally(s, slot, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 1 and o[D.F_STATE] != D.S_KO and _d2(me, o[D.F_X], o[D.F_Z]) < r * r: return true
	return false

func _ignored(s: SimState, key: int) -> bool:
	return give_up.has(key) and s.frame < int(give_up[key])

## Something lying within r of us that Action would pick up.
func _item_near(s: SimState, me: PackedInt32Array, r: int) -> bool:
	for it in s.items:
		if it[D.I_STATE] == D.IS_GROUND and absi(it[D.I_Y] - me[D.F_Y]) < 600 and _d2(me, it[D.I_X], it[D.I_Z]) < r * r: return true
	return false

func _toward_exact(me: PackedInt32Array, x: int, z: int) -> int:
	return _stick_bits(x - me[D.F_X], z - me[D.F_Z], 150)

## Stick bits that move along world vector (dx, dz). The stick is read relative to the turned
## camera (Sim.input_yaw), so turn the vector into the stick's frame first.
func _stick_bits(dx: int, dz: int, dead: int) -> int:
	var cy := FX.cos_q(Sim.input_yaw)
	var sy := FX.sin_q(Sim.input_yaw)
	var sx := (dx * cy - dz * sy) >> 12
	var sz := (dx * sy + dz * cy) >> 12
	var b := 0
	if sx > dead: b |= D.IN_RIGHT
	elif sx < -dead: b |= D.IN_LEFT
	if sz > dead: b |= D.IN_UP
	elif sz < -dead: b |= D.IN_DOWN
	return b

func _d2(me: PackedInt32Array, x: int, z: int) -> int:
	var dx := x - me[D.F_X]
	var dz := z - me[D.F_Z]
	return dx * dx + dz * dz

func _toward(me: PackedInt32Array, x: int, z: int) -> int:
	var b := _stick_bits(x - me[D.F_X], z - me[D.F_Z], 250)
	# sidestep poles a little at random so we don't get stuck on them: a wobble held for 10-20 ticks at a
	# time (re-rolling it every tick made the stick twitch)
	if jit_ticks > 0: jit_ticks -= 1
	else:
		jit_ticks = rng.randi_range(10, 20)
		jit_bits = 0
		if rng.randf() < 0.08: jit_bits = 1 if rng.randf() < 0.5 else 2
	# (a veer to one side, 45 degrees: XOR-ing a left / right bit in used to cancel or flip the way we walked)
	if jit_bits != 0 and b != 0:
		b |= _side_bits(b, jit_bits == 1)
		if b & D.IN_LEFT and b & D.IN_RIGHT: b &= ~(D.IN_LEFT | D.IN_RIGHT)
		if b & D.IN_UP and b & D.IN_DOWN: b &= ~(D.IN_UP | D.IN_DOWN)
	return b

## Clocktower Square: jump the sweeping minute hand as it comes round (better CPUs time it better).
func _dodge_hand(s: SimState, me: PackedInt32Array) -> int:
	if Stage.hand_state(s) != 2 or me[D.F_GROUNDED] == 0 or me[D.F_Y] >= Stage.HAND_H: return 0
	if not me[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND]: return 0
	var r := FX.isqrt(me[D.F_X] * me[D.F_X] + me[D.F_Z] * me[D.F_Z])
	if r < Stage.HAND_R0 - 400: return 0
	var w := Stage.HAND_W * 652 / maxi(r, 1) + 40
	var ahead := (FX.atan2_q(me[D.F_X], me[D.F_Z]) - Stage.hand_angle(s) - w) & FX.ANG_MASK
	var eta := ahead * Stage.CLOCK_SWEEP / 4096
	if eta < Sim.JUMPSQUAT + 1 or eta > Sim.JUMPSQUAT + 7: return 0
	return D.IN_JUMP if rng.randf() < 0.12 + 0.4 * level else 0

## Mounted cannons: man a nearby one when the enemy is far off, shell them, get off when they close in.
## Returns an input byte, or -1 to carry on with the normal plan.
func _cannon_play(s: SimState, me: PackedInt32Array) -> int:
	var enemy := -1
	var ed := 1 << 60
	for q in s.fighters.size():
		if q == slot or Sim._ally(s, slot, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO: continue
		var d2 := _d2(me, o[D.F_X], o[D.F_Z])
		if d2 < ed:
			ed = d2; enemy = q
	if Sim._holding(s, me, Sim.IK_CANNON):
		manning += 1
		cannon_idle += 1
		if enemy < 0 or manning > 540 or ed < 2000 * 2000 or cannon_idle > CANNON_IDLE:
			manning = 0; cannon_idle = 0
			return D.IN_JUMP if last_out & D.IN_JUMP == 0 else 0   # (a fresh press every other tick: always gets off)
		var cn: PackedInt32Array = s.items[me[D.F_ITEM]]
		var o2: PackedInt32Array = s.fighters[enemy]
		var want := FX.atan2_q(o2[D.F_X] - cn[D.I_X], o2[D.F_Z] - cn[D.I_Z])
		var diff := absi(FX.ang_diff(me[D.F_FACE], want))
		if diff < Sim.CANNON_ASSIST - 40 and cn[D.I_TIMER] == 0 and absi(o2[D.F_Y] - cn[D.I_Y]) < 1500:
			cannon_idle = 0
			return D.IN_ATTACK if (s.frame + slot) % 2 == 0 else 0
		if diff < 200: return 0
		return _toward_exact(me, o2[D.F_X], o2[D.F_Z])
	if Sim._holding(s, me, Sim.IK_TANK):
		# driving: roll at the nearest foe, shell them when lined up, hop out if it's nearly wrecked
		manning += 1
		var tk: PackedInt32Array = s.items[me[D.F_ITEM]]
		if enemy < 0 or manning > 900 or tk[D.I_HP] <= 2:
			manning = 0
			return D.IN_ACTION if (s.frame + slot) % 2 == 0 else 0
		var o3: PackedInt32Array = s.fighters[enemy]
		var want2 := FX.atan2_q(o3[D.F_X] - me[D.F_X], o3[D.F_Z] - me[D.F_Z])
		if absi(FX.ang_diff(me[D.F_FACE], want2)) < 260 and tk[D.I_TIMER] == 0 and ed > 2500 * 2500 and (s.frame + slot) % 2 == 0:
			return D.IN_ATTACK
		return _toward_exact(me, o3[D.F_X], o3[D.F_Z])
	manning = 0
	if me[D.F_ITEM] >= 0 or me[D.F_PC] > 0 or me[D.F_GROUNDED] == 0 or enemy < 0: return -1
	if (s.frame + slot * 17) % 120 == 0: gun_mood = rng.randf() < 0.15 + 0.45 * level
	if not gun_mood or ed < 4500 * 4500: return -1
	var best := 3200 * 3200
	var bi := -1
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if (it[D.I_KIND] != Sim.IK_CANNON and it[D.I_KIND] != Sim.IK_TANK) or it[D.I_STATE] != D.IS_GROUND or absi(it[D.I_Y] - me[D.F_Y]) > 600: continue
		var d := _d2(me, it[D.I_X], it[D.I_Z])
		if d < best:
			best = d; bi = i
	if bi < 0: return -1
	var c: PackedInt32Array = s.items[bi]
	var near := 700 if c[D.I_KIND] == Sim.IK_CANNON else Sim.TANK_R + 650
	if best < near * near: return D.IN_ACTION if (s.frame + slot) % 2 == 0 else 0
	return _toward_exact(me, c[D.I_X], c[D.I_Z])

## Boss fight: dodge its attacks (jump the shockwave and the sweep, back off from the steam),
## otherwise close in and hit it; stones and items nearby still come first.
func _boss_play(s: SimState, me: PackedInt32Array) -> int:
	if not Boss.active(s) or s.boss[Boss.B_STATE] == Boss.BS_DEAD: return -1
	if Boss.is_idol(s): return _idol_play(s, me)
	if me[D.F_STATE] in [D.S_KO, D.S_GRABBED, D.S_LAUNCHED, D.S_DOWN]: return -1
	var b := s.boss
	var d := FX.isqrt(me[D.F_X] * me[D.F_X] + me[D.F_Z] * me[D.F_Z])
	var st: int = b[Boss.B_STATE]
	var skill := rng.randf() < 0.35 + 0.6 * level
	if me[D.F_GROUNDED] == 1:
		# shockwave about to reach us: jump
		if st == Boss.BS_STOMP:
			for rr in [Boss.stomp_radius(s), Boss.stomp_radius2(s)]:   # (the Remix's Overdrive sends a second ring)
				if rr > 0 and d - rr < 900 and d - rr > -100 and skill: return D.IN_JUMP
		if st == Boss.BS_STOMP_WIND and b[Boss.B_TIMER] < 4 and d < 2400 and skill: return D.IN_JUMP
		# arm about to swing through the front: jump if we're in front and in reach
		if (st == Boss.BS_SWEEP_WIND and b[Boss.B_TIMER] < 5) or st == Boss.BS_SWEEP:
			var ahead := absi(FX.ang_diff(b[Boss.B_FACE], FX.atan2_q(me[D.F_X], me[D.F_Z])))
			if ahead < 1100 and d < Boss.SWEEP_R1 and skill: return D.IN_JUMP
	# a boulder coming down near us: get clear
	var dodge := _dodge_falling(s, me)
	if dodge >= 0: return dodge
	# don't start a swing just before its stomp or sweep lands: stay ready to jump
	if (st == Boss.BS_STOMP_WIND or st == Boss.BS_SWEEP_WIND) and b[Boss.B_TIMER] < 22 and d < Boss.SWEEP_R1: return 0
	# steam coming: back off
	if st == Boss.BS_VENT_WIND and d < Boss.VENT_R + 400:
		return _toward_exact(me, me[D.F_X] * 3 + 1, me[D.F_Z] * 3 + 1)
	# a stone or an item close by: go and get it (the normal plan)
	for g in s.stones:
		if g[D.G_STATE] == D.GS_FREE and _d2(me, g[D.G_X], g[D.G_Z]) < 3000 * 3000: return -1
	# Power Changed: fire the drive at it from range now and then
	if me[D.F_PC] > 0 and me[D.F_POW] > 250 and d > 2500 and (s.frame + slot * 7) % 40 == 0: return D.IN_ACTION
	# close in to arm's length and hit it
	var reach := Boss.R + 500
	if d > reach:
		return _toward_exact(me, 0, 0)
	var r := rng.randf()
	var face_in := _toward_exact(me, 0, 0)
	if (s.frame + slot) % 3 == 0: return face_in
	if r < 0.6 * level + 0.2: return D.IN_ATTACK
	if r < 0.8: return D.IN_ATTACK | D.IN_JUMP if rng.randf() < 0.3 else D.IN_ATTACK
	return 0

## The Sun Idol: get out from under a hand about to drop; beat on a hand while it rests.
func _idol_play(s: SimState, me: PackedInt32Array) -> int:
	if me[D.F_STATE] in [D.S_KO, D.S_GRABBED, D.S_LAUNCHED, D.S_DOWN]: return -1
	var skill := rng.randf() < 0.4 + 0.55 * level
	for h in 2:
		var hd: Array = Boss.hand(s, h)
		if hd[3] != Boss.H_FALL and not (hd[3] == Boss.H_HOVER and hd[4] < 40): continue
		var dx: int = me[D.F_X] - hd[0]
		var dz: int = me[D.F_Z] - hd[2]
		if dx * dx + dz * dz < (Boss.SLAM_R + 700) * (Boss.SLAM_R + 700) and skill:
			return _toward_exact(me, me[D.F_X] + dx * 4 + 1, me[D.F_Z] + dz * 4 + 1)
	# Sunfall (the Remix Idol's third phase): walk out of any marked circle before it bursts
	if Boss.sunfall_state(s) == 1 and me[D.F_Y] < 2500 and skill:
		for k in Boss.SUN_SPOTS:
			var sp: Array = Boss.sunfall_spot(s, k)
			var sx: int = me[D.F_X] - int(sp[0])
			var sz: int = me[D.F_Z] - int(sp[1])
			if sx * sx + sz * sz < (Boss.SUN_R + 500) * (Boss.SUN_R + 500):
				return _toward_exact(me, me[D.F_X] + sx * 4 + 1, me[D.F_Z] + sz * 4 + 1)
	# the Sun Gaze: step out of its column
	if Boss.gaze_state(s) > 0 and absi(me[D.F_X] - Boss.gaze_x(s)) < Boss.GAZE_HALF + 700 and me[D.F_Y] < 2500 and skill:
		var side := 1 if me[D.F_X] >= Boss.gaze_x(s) else -1
		return _toward_exact(me, Boss.gaze_x(s) + side * (Boss.GAZE_HALF + 2500), me[D.F_Z])
	for g in s.stones:
		if g[D.G_STATE] == D.GS_FREE and _d2(me, g[D.G_X], g[D.G_Z]) < 3000 * 3000: return -1
	var best := -1
	var bd := 1 << 60
	for h in 2:
		var hd2: Array = Boss.hand(s, h)
		if hd2[3] != Boss.H_REST or hd2[4] < 12: continue
		var d2 := _d2(me, hd2[0], hd2[2])
		if d2 < bd:
			bd = d2; best = h
	if best < 0:
		if me[D.F_PC] > 0: return -1
		return 0 if (s.frame + slot) % 4 != 0 else _toward_exact(me, (slot * 2 - 1) * 2500, -2500)
	var hb: Array = Boss.hand(s, best)
	if bd > (Boss.HAND_R + 700) * (Boss.HAND_R + 700):
		return _toward_exact(me, hb[0], hb[2])
	if (s.frame + slot) % 3 == 0: return _toward_exact(me, hb[0], hb[2])
	var r := rng.randf()
	if r < 0.6 * level + 0.2: return D.IN_ATTACK
	if r < 0.85: return D.IN_ATTACK | D.IN_JUMP if rng.randf() < 0.3 else D.IN_ATTACK
	return 0

## Something heavy falling toward where we stand (a boss boulder, a Sudden Death meteor): run.
func _dodge_falling(s: SimState, me: PackedInt32Array) -> int:
	for it in s.items:
		if it[D.I_STATE] != D.IS_FLYING or it[D.I_KIND] != Sim.IK_BOMB: continue
		var ow: int = it[D.I_OWNER]
		if ow == slot or (ow >= 0 and Sim._ally(s, ow, slot)): continue   # (meteors and boss boulders have no owner)
		if it[D.I_VY] > 140: continue
		# where it comes down (rough: time to fall to our height under 10 / tick^2)
		var vy: int = it[D.I_VY]
		var hgt: int = it[D.I_Y] - me[D.F_Y]
		var tl := 1
		while tl < 120 and hgt + vy * tl - 5 * tl * tl > 0: tl += 1
		var lx: int = it[D.I_X] + it[D.I_VX] * tl
		var lz: int = it[D.I_Z] + it[D.I_VZ] * tl
		var dx: int = me[D.F_X] - lx
		var dz: int = me[D.F_Z] - lz
		if dx * dx + dz * dz < 2300 * 2300 and tl < 45:
			return _flee(s, me, dx, dz)
	return -1

## Run directly away along (dx, dz). Right under the danger (no clear way out yet) pick a way that doesn't
## flip from tick to tick: toward the middle of the arena when near a wall, else a set diagonal per seat.
func _flee(s: SimState, me: PackedInt32Array, dx: int, dz: int) -> int:
	if dx * dx + dz * dz < 700 * 700:
		var edge := Stage.half(s) - 2500
		if absi(me[D.F_X]) > edge or absi(me[D.F_Z]) > edge:
			dx = -me[D.F_X]; dz = -me[D.F_Z]
		else:
			var a := (slot * 1024 + 512) & FX.ANG_MASK
			dx = FX.sin_q(a); dz = FX.cos_q(a)
	return _toward_exact(me, me[D.F_X] + dx * 4, me[D.F_Z] + dz * 4)

## Gauntlet: go for the nearest soldier and knock it down; back off from one that's winding up
## if we're not already swinging; stones and items nearby still come first.
func _mob_play(s: SimState, me: PackedInt32Array) -> int:
	if not Mobs.active(s) or Mobs.cleared(s): return -1
	if me[D.F_STATE] in [D.S_KO, D.S_GRABBED, D.S_LAUNCHED, D.S_DOWN]: return -1
	for g in s.stones:
		if g[D.G_STATE] == D.GS_FREE and _d2(me, g[D.G_X], g[D.G_Z]) < 2500 * 2500: return -1
	var m := s.mobs
	var best := 1 << 60
	var bi := -1
	for i in Mobs.MAX:
		if m[Mobs.idx(i, Mobs.M_ACTIVE)] == 0 or m[Mobs.idx(i, Mobs.M_STATE)] == Mobs.MS_DOWN: continue
		var d := _d2(me, m[Mobs.idx(i, Mobs.M_X)], m[Mobs.idx(i, Mobs.M_Z)])
		if d < best:
			best = d; bi = i
	if bi < 0: return -1
	var mx: int = m[Mobs.idx(bi, Mobs.M_X)]
	var mz: int = m[Mobs.idx(bi, Mobs.M_Z)]
	# Power Changed: shoot the drive at a crowd from range
	if me[D.F_PC] > 0 and me[D.F_POW] > 250 and best > 2500 * 2500 and (s.frame + slot * 7) % 40 == 0: return D.IN_ACTION
	if best > 1150 * 1150: return _toward_exact(me, mx, mz)
	# one winding up at us: hop back out of reach now and then (better CPUs more often)
	if m[Mobs.idx(bi, Mobs.M_STATE)] == Mobs.MS_WIND and rng.randf() < 0.1 + 0.3 * level:
		return _toward_exact(me, me[D.F_X] * 2 - mx, me[D.F_Z] * 2 - mz)
	if (s.frame + slot) % 3 == 0: return _toward_exact(me, mx, mz)
	var r := rng.randf()
	if r < 0.55 * level + 0.25: return D.IN_ATTACK
	if r < 0.85: return D.IN_ATTACK | D.IN_JUMP if rng.randf() < 0.3 else D.IN_ATTACK
	return 0

## Team play: a partner calling for HELP nearby: run over and press Action next to them.
func _rescue_play(s: SimState, me: PackedInt32Array) -> int:
	if s.teams != 1 or me[D.F_HP] <= Sim.HELP_GIVE_MIN or me[D.F_GROUNDED] == 0: return -1
	for q in s.fighters.size():
		if q == slot or not Sim._ally(s, slot, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] != D.S_HELP: continue
		var d := _d2(me, o[D.F_X], o[D.F_Z])
		if d > 12000 * 12000: continue
		if d < 1100 * 1100:
			return D.IN_ACTION if (s.frame + slot) % 2 == 0 else 0
		return _toward_exact(me, o[D.F_X], o[D.F_Z])
	return -1

## Stones fighter o carries.
func _stone_count(o: PackedInt32Array) -> int:
	var n := 0
	for g in D.STONE_COUNT:
		if o[D.F_STONES] & (1 << g): n += 1
	return n

## Worth taking on foe o in Clobber Mode: their gauge is low enough to throw them, or we're a strong CPU in good
## health. (A weak CPU doesn't know any better and charges in anyway.)
func _can_fight_pc(me: PackedInt32Array, o: PackedInt32Array) -> bool:
	if o[D.F_POW] < Sim.PC_THROWABLE or level < 0.5: return true
	return level >= 0.6 and me[D.F_HP] * 10 >= int(FighterDB.defs[me[D.F_CHAR]]["hp"]) * 7

## Knocked down: mash to get up sooner and roll away from a foe standing close (decided once per knockdown,
## better CPUs more often). Presses alternate with releases so each one counts.
func _down_play(s: SimState, me: PackedInt32Array) -> int:
	if not down_plan:
		down_plan = true
		down_mash = rng.randf() < 0.1 + 0.85 * level
		down_roll = 0
		if rng.randf() < 0.05 + 0.7 * level:
			var nd := 3000 * 3000
			for q in s.fighters.size():
				if q == slot or Sim._ally(s, slot, q): continue
				var o: PackedInt32Array = s.fighters[q]
				if o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO: continue
				var d := _d2(me, o[D.F_X], o[D.F_Z])
				if d < nd:
					nd = d
					down_roll = _toward_exact(me, me[D.F_X] * 2 - o[D.F_X] + 1, me[D.F_Z] * 2 - o[D.F_Z] + 1)
	var out := down_roll
	if down_mash and (last_out & D.IN_ATTACK) == 0 and rng.randf() < 0.4 + 0.5 * level: out |= D.IN_ATTACK
	return out

## Hazards and things thrown at us: get rid of a bomb about to go off in our hands, catch something thrown
## at us now and then, run from meteors, lobbed rocks and lit bombs, step out of a rocket's path.
## An input byte, or -1 to carry on with the normal plan.
func _danger_play(s: SimState, me: PackedInt32Array) -> int:
	var st := me[D.F_STATE]
	if st in [D.S_GRABBED, D.S_LAUNCHED, D.S_KO, D.S_POLE, D.S_HANG]: return -1
	var free: bool = me[D.F_GROUNDED] == 1 and st in [D.S_IDLE, D.S_RUN]
	if me[D.F_ITEM] >= 0:
		var hi: PackedInt32Array = s.items[me[D.F_ITEM]]
		if hi[D.I_KIND] == Sim.IK_BOMB and hi[D.I_TIMER] > 0 and hi[D.I_TIMER] < 50 and free:
			return D.IN_ATTACK if (last_out & D.IN_ATTACK) == 0 else 0   # throw it (at a foe if there is one)
	elif free:
		var c := _catch_play(s, me)
		if c >= 0: return c
	if not alert or Sim._holding(s, me, Sim.IK_CANNON) or Sim._holding(s, me, Sim.IK_TANK): return -1
	var fall := _dodge_falling(s, me)
	if fall >= 0: return fall
	for it in s.items:
		if it[D.I_STATE] == D.IS_NONE or it[D.I_STATE] == D.IS_HELD: continue
		var k: int = it[D.I_KIND]
		# a lit bomb lying about (or bouncing) that's about to go off: get out of the blast
		if k == Sim.IK_BOMB and it[D.I_TIMER] > 0 and it[D.I_TIMER] < 75:
			var bx: int = me[D.F_X] - it[D.I_X]
			var bz: int = me[D.F_Z] - it[D.I_Z]
			if bx * bx + bz * bz < 2500 * 2500 and absi(it[D.I_Y] - me[D.F_Y]) < 2000:
				return _flee(s, me, bx, bz)
		# a rocket (or a cannon / tank shell) headed our way: step out of its line
		if k == Sim.IK_ROCKET and it[D.I_STATE] == D.IS_FLYING:
			var ow: int = it[D.I_OWNER]
			if ow == slot or (ow >= 0 and Sim._ally(s, ow, slot)): continue
			var rx: int = me[D.F_X] - it[D.I_X]
			var rz: int = me[D.F_Z] - it[D.I_Z]
			var vx: int = it[D.I_VX]
			var vz: int = it[D.I_VZ]
			var vv := vx * vx + vz * vz
			if vv == 0: continue
			var along := rx * vx + rz * vz
			if along <= 0 or along > vv * 30: continue   # behind it, or more than half a second off
			var cx: int = rx - vx * along / vv
			var cz: int = rz - vz * along / vv
			if cx * cx + cz * cz > 1500 * 1500: continue
			if cx == 0 and cz == 0:
				cx = -vz if slot % 2 == 0 else vz
				cz = vx if slot % 2 == 0 else -vx
			return _toward_exact(me, me[D.F_X] + cx * 4 + 1, me[D.F_Z] + cz * 4 + 1)
	return -1

## Something thrown at us (a crate, a barrel, a bomb...) arriving within catching reach: now and then press
## Action just then and catch it (Sim._try_catch). An input byte, or -1.
func _catch_play(s: SimState, me: PackedInt32Array) -> int:
	if last_out & D.IN_ACTION: return -1
	var mydef: Dictionary = FighterDB.defs[me[D.F_CHAR]]
	for it in s.items:
		if it[D.I_STATE] != D.IS_FLYING: continue
		var ow: int = it[D.I_OWNER]
		if ow < 0 or ow == slot or Sim._ally(s, ow, slot): continue
		var k: int = it[D.I_KIND]
		if not (Sim.CARGO.has(k) or k in [Sim.IK_BOMB, Sim.IK_CHEST, Sim.IK_FIREBOTTLE, Sim.IK_MINE]): continue
		if k == Sim.IK_BOMB and (it[D.I_USES] == Sim.METEOR_MARK or it[D.I_USES] == Sim.DRIVE_ROCK): continue
		if k == Sim.IK_BIGCRATE and not mydef.get("can_lift_heavy", false): continue
		var dx: int = it[D.I_X] - me[D.F_X]
		var dy: int = it[D.I_Y] - (me[D.F_Y] + 900)
		var dz: int = it[D.I_Z] - me[D.F_Z]
		if dx * dx + dy * dy + dz * dz > Sim.CATCH_R * Sim.CATCH_R: continue
		if dx * it[D.I_VX] + dz * it[D.I_VZ] >= 0: continue   # only things coming at us
		if rng.randf() < 0.05 + 0.3 * level: return D.IN_ACTION
		return -1
	return -1
