extends SceneTree
## The two oldest stages' upgrade (2026-11-28). Stormbreak Galleon (stage 4): the helm on the quarterdeck throws the
## ship over: after a creak everyone standing is shoved toward the low rail (loose things on the deck slide too) and the
## mizzen's boom swings across the stern knocking down whoever is up on the cabin roof or in the air there (not deck
## level); it cools down; it only works on the open sea; a heel never shoves while a wave does. Castaway Island: the X
## gives an item when hit (or when a thrown thing lands on it, or a blast) and is spent for a while. Skyhook Dock (stage
## 0): the cargo winch swings its net round an arc, knocking down whoever is in its path (not outside it, never whoever
## hit it), and cools down; the zip line from the gondola carries a rider across the dock; the gondola can be reached.
## Nobody ends up inside the cabin; the same inputs give the same match and a clone from mid-run stays in step; CPUs
## dodge the boom and the net and now and then use the helm, the winch and the X.
## usage: godot --headless --path . --script res://tests/old_upgrades_test.gd

const NONE := [0, 0, 0, 0]
const SHIP := 4
const DOCK := 0
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_helm_heel_and_boom()
	_boom_hits_the_air_not_the_deck()
	_helm_cooldown()
	_helm_only_at_sea()
	_heel_waits_for_the_wave()
	_dig()
	_dig_by_throw_and_blast()
	_winch()
	_winch_cooldown()
	_dock_zip()
	_gondola_reachable()
	_nobody_in_the_cabin()
	_determinism()
	_cpu_dodges_boom()
	_cpu_dodges_net()
	_cpu_uses_them()
	print("UPGRADES TEST: ALL PASS" if fails == 0 else "UPGRADES TEST: %d FAILED" % fails)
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

func _helm_pos() -> Array:
	return Stage.LAYOUTS[Stage.PH_SHIP]["objs"][Stage.SHIP_HELM]["pos"]

## P1 throws the helm from beside it on the quarterdeck (facing +X: the helm is just ahead).
func _throw_helm(s: SimState) -> void:
	var hp := _helm_pos()
	_put(s.fighters[0], hp[0] - 700, 1800, hp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.SHIP_HELM)

## P1 swings (Attack) and the sim runs on until object i's record changes (its blow landing on it), at most 40 ticks.
func _swing(s: SimState, i: int) -> void:
	var last := Sim.obj_last(s, i)
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	for k in 40:
		if Sim.obj_last(s, i) != last: return
		Sim.step(s, PackedByteArray(NONE))

func _setup() -> void:
	var s := _match(SHIP)
	var kinds := []
	for i in Sim.obj_count(s): kinds.append(Sim.obj_kind(s, i))
	_check("the galleon's objects: the helm", kinds == [D.OBJ_SWITCH] and Stage.obj_index(s, "helm") == Stage.SHIP_HELM, str(kinds))
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_SHIP]
	var cab: Array = lay["plats"][Stage.SHIP_CABIN_PLAT]
	_check("the cabin: a solid block at the stern, its roof up in the boom's path", cab[5] == 1 and cab[4] == Stage.CABIN_Y \
			and Stage.CABIN_Y >= Stage.BOOM_Y and cab[2] <= -7800 and cab[3] <= -5000)
	var clear := true
	for st in lay["starts"]: if _in_box(cab, st[0], st[1], 600): clear = false
	for h in lay["hatches"]: if _in_box(cab, h[0], h[1], 700): clear = false
	for pr in lay["props"]: if _in_box(cab, pr[1], pr[2], 700): clear = false
	_check("no start, hatch or prop in the cabin", clear)
	var hp := _helm_pos()
	_check("the helm stands on the quarterdeck by the cabin", Stage.solid_at(s, hp[0], 1700, hp[2]) == 1 and hp[1] == 1800 and absi(hp[0] - cab[0]) < 1500)
	_check("before any throw: no heel, the boom lies over the -X rail", Stage.heel_state(s) == 0 and Stage.boom_angle(s) == 3072)
	Sim._set_phase(s, Stage.PH_ISLAND)
	_check("Castaway Island's objects: the X", Sim.obj_count(s) == 1 and Stage.obj_index(s, "dig") == Stage.ISLAND_DIG and Stage.dig_ready(s))
	var d := _match(DOCK)
	var dk := []
	for i in Sim.obj_count(d): dk.append(Sim.obj_kind(d, i))
	_check("the dock's objects: the winch and the zip line", dk == [D.OBJ_SWITCH, D.OBJ_ZIP] and Stage.obj_index(d, "winch") == Stage.DOCK_WINCH \
			and Stage.obj_index(d, "zip") == Stage.DOCK_ZIP, str(dk))
	var dl: Dictionary = Stage.LAYOUTS[Stage.PH_DOCK]
	var path_ok := true
	for pl in dl["poles"]: if Stage.in_net_path(pl[0], pl[1], 900): path_ok = false
	for h in dl["hatches"]: if _in_box(dl["plats"][Stage.DOCK_WINCH_PLAT], h[0], h[1], 700): path_ok = false
	_check("no mooring mast stands in the net's path; nothing under the winch", path_ok)
	_check("the gondola is a walkway (you pass under it)", dl["plats"][Stage.DOCK_GONDOLA_PLAT][5] == 0 and dl["plats"][Stage.DOCK_GONDOLA_PLAT][4] > 4000)

func _in_box(p: Array, x: int, z: int, m: int) -> bool:
	return x > p[0] - m and x < p[1] + m and z > p[2] - m and z < p[3] + m

## A swing at the helm throws it (credited); after HELM_CREAK the ship heels toward +X: the deck fighter is shoved
## about HEEL_PUSH * HEEL_ON that way (a barrel lying on the deck slides too); the boom swings across the stern and knocks
## the one on the cabin roof down; the one on the deck aft of the mizzen and the thrower on the quarterdeck stay up.
func _helm_heel_and_boom() -> void:
	var s := _match(SHIP, [0, 1, 2, 3], 411)
	s.stage_timer = 100   # (well clear of a wave)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	_put(b, -2000, 0, 2500, 0)
	_put(c, 4200, Stage.CABIN_Y, -6600, 0)
	_put(d, -3000, 0, -4600, 0)
	var bi := Sim._spawn_item(s, Sim.IK_BARREL, -3000, 0, -2000)
	_throw_helm(s)
	var thrown := Sim.obj_last(s, Stage.SHIP_HELM)
	_check("a swing at the helm throws it (P1's), heeling toward +X", thrown > 0 and Sim.obj_field(s, Stage.SHIP_HELM, D.O_OWNER) == 0 and Stage.heel_dir(s) == 1)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var creak := 0
	var heel := 0
	var bx0 := b[D.F_X]
	var ix0: int = s.items[bi][D.I_X]
	var c_hit := -1
	var hp_pos := _helm_pos()
	for k in Stage.HELM_CREAK + Stage.HEEL_ON + 30:
		_put(a, hp_pos[0] - 700, 1800, hp_pos[2], 1024)   # (the thrower stays at the wheel)
		_put(d, -3000, 0, -4600, 0)
		Sim.step(s, PackedByteArray(NONE))
		var hs := Stage.heel_state(s)
		if hs == 1: creak += 1
		if hs == 2: heel += 1
		if c_hit < 0 and c[D.F_HP] < hp[2]: c_hit = Stage.heel_t(s)
	var moved := b[D.F_X] - bx0
	var want := Stage.HEEL_PUSH * Stage.HEEL_ON
	_check("the wheel creaks for about a second first, then she heels for HEEL_ON", creak >= Stage.HELM_CREAK - 6 and creak <= Stage.HELM_CREAK and heel == Stage.HEEL_ON, "creak %d, heel %d" % [creak, heel])
	_check("the heel shoves the deck fighter toward the low rail", absi(moved - want) <= 60, "moved %d, want %d" % [moved, want])
	_check("... and a barrel on the deck slides that way too", s.items[bi][D.I_X] - ix0 >= want - 100, "slid %d" % (s.items[bi][D.I_X] - ix0))
	_check("the boom knocks the cabin-roof fighter down as it swings across", c_hit > Stage.BOOM_FROM and c_hit <= Stage.BOOM_FROM + Stage.BOOM_SWEEP + 2, "at heel tick %d" % c_hit)
	_check("deck level aft of the mizzen and the thrower on the quarterdeck pass under it", d[D.F_HP] == hp[3] and a[D.F_HP] == hp[0] and b[D.F_HP] == hp[1])
	_check("afterwards the boom lies over the +X rail", Stage.heel_state(s) == 0 and Stage.boom_angle(s) == 1024)

## The boom knocks down whoever is in the air over the quarterdeck (feet over BOOM_Y), but not the same spot at deck
## height; nothing forward of the mizzen.
func _boom_hits_the_air_not_the_deck() -> void:
	var s := _match(SHIP, [0, 1, 2, 3], 421)
	s.stage_timer = 1000
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var hp := [b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	_throw_helm(s)
	var hit_b := false
	for k in Stage.HELM_CREAK + Stage.HEEL_ON + 20:
		if not hit_b: _put(b, -3000, 3000, -6600, 0, false)   # (held in the air over the quarterdeck)
		_put(c, -3000, 1800, -6600, 0)                        # (standing on it)
		_put(d, 3000, 3000, 2000, 0, false)                   # (in the air forward of the mizzen)
		Sim.step(s, PackedByteArray(NONE))
		if b[D.F_HP] < hp[0]: hit_b = true
	_check("someone in the air over the stern is knocked down", hit_b)
	_check("on the quarterdeck itself, and in the air forward of the mizzen: untouched", c[D.F_HP] == hp[1] and d[D.F_HP] == hp[2])

## The helm can't be thrown again for its cooldown (12 s); after that it throws the other way.
func _helm_cooldown() -> void:
	var s := _match(SHIP, [0, 1, -1, -1], 431)
	s.stage_timer = 100
	_put(s.fighters[1], -5000, 0, 4000, 0)
	_throw_helm(s)
	var first := Sim.obj_last(s, Stage.SHIP_HELM)
	_step(s, 200)
	_throw_helm(s)
	var held := Sim.obj_last(s, Stage.SHIP_HELM) == first
	_step(s, 720)
	s.stage_timer = 2000
	_throw_helm(s)
	var again := Sim.obj_last(s, Stage.SHIP_HELM) != first
	_check("no second throw during the cooldown; after it the wheel goes the other way", held and again and Stage.heel_dir(s) == -1)

## Breaking up on the reef: the helm won't turn; on the island there's no helm. A throw just before she strikes doesn't
## heel her once she's breaking up.
func _helm_only_at_sea() -> void:
	var s := _match(SHIP, [0, 1, -1, -1], 441)
	_put(s.fighters[1], -5000, 0, 4000, 0)
	s.stage_timer = Stage.SHIP_TIME - 50
	_throw_helm(s)
	var late := Sim.obj_last(s, Stage.SHIP_HELM)
	var thrown_at := s.stage_timer
	var heeled := false
	for k in 70:
		Sim.step(s, PackedByteArray(NONE))
		if Stage.heel_state(s) == 2 or Stage.floor_push(s, 0, 0) != [0, 0]: heeled = true
	var sinking := s.stage_phase == Stage.PH_SINK
	_check("a throw just before she strikes: no heel once she's breaking up", late > 0 and thrown_at > Stage.SHIP_TIME - 50 and sinking and not heeled, "thrown at %d" % thrown_at)
	s.objs[Stage.SHIP_HELM * D.O_SIZE + D.O_TIMER] = 0   # (its cooldown over: only the reef holds it now)
	_throw_helm(s)
	_check("breaking up: the wheel won't turn", Sim.obj_last(s, Stage.SHIP_HELM) == late)
	_step(s, Stage.SINK_TIME)
	_check("ashore: no helm", s.stage_phase == Stage.PH_ISLAND and Stage.obj_index(s, "helm") < 0 and Stage.heel_state(s) == 0)

## Thrown so its heel would shove while a breaking wave does: it waits for the wave to pass (never both at once); with
## hazards off (no waves) it heels on time.
func _heel_waits_for_the_wave() -> void:
	var s := _match(SHIP, [0, 1, -1, -1], 451)
	_put(s.fighters[1], -5000, 0, 4000, 0)
	s.stage_timer = 2 * Stage.WAVE_EVERY + 620 - Stage.HELM_CREAK - 3   # (its heel would start 20 ticks before the wave's shove)
	_throw_helm(s)
	var both := false
	var heel_at := -1
	var wave_end := -1
	for k in 300:
		Sim.step(s, PackedByteArray(NONE))
		var ws := Stage.wave_state(s)
		var hs := Stage.heel_state(s)
		if ws == 2 and hs == 2: both = true
		if ws == 2: wave_end = s.stage_timer
		if hs == 2 and heel_at < 0: heel_at = s.stage_timer
	_check("the heel waits for the breaking wave to pass", not both and heel_at > wave_end - 40 and heel_at > 0 and Stage.heel_wait(s) > Stage.HELM_CREAK,
			"heel from %d, wave to %d, waited %d" % [heel_at, wave_end, Stage.heel_wait(s)])
	var h := _match(SHIP, [0, 1, -1, -1], 452, 0)
	_put(h.fighters[1], -5000, 0, 4000, 0)
	h.stage_timer = 2 * Stage.WAVE_EVERY + 620 - Stage.HELM_CREAK - 3
	_throw_helm(h)
	_check("hazards off: the helm still works, on time", Stage.heel_wait(h) == Stage.HELM_CREAK and Stage.heel_state(h) == 1)

## The X: a swing at it digs up an item the tick after; then it's spent (no more digging) for its cooldown; then it's
## ready again. Items off: it's dug, but there's only sand.
func _dig() -> void:
	var s := _match(SHIP, [0, 1, -1, -1], 461, 1, 2)
	Sim._set_phase(s, Stage.PH_ISLAND)
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	s.item_spawn_timer = 1 << 30
	var xp: Array = Stage.LAYOUTS[Stage.PH_ISLAND]["objs"][Stage.ISLAND_DIG]["pos"]
	_put(s.fighters[1], -6000, 0, -5000, 0)
	_put(s.fighters[0], xp[0] - 700, 0, xp[2], 1024)
	_step(s, 2)
	var n0 := _live_items(s)
	_swing(s, Stage.ISLAND_DIG)
	_step(s, 3)
	var dug := Sim.obj_last(s, Stage.ISLAND_DIG)
	var near := false
	for it in s.items:
		if it[D.I_STATE] != D.IS_NONE and absi(it[D.I_X] - xp[0]) < 800 and absi(it[D.I_Z] - xp[2]) < 800: near = true
	_check("a swing at the X digs up an item there", dug > 0 and _live_items(s) == n0 + 1 and near and not Stage.dig_ready(s))
	_step(s, 60)
	_put(s.fighters[0], xp[0] - 700, 0, xp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.ISLAND_DIG)
	_step(s, 3)
	_check("spent: another swing digs nothing", Sim.obj_last(s, Stage.ISLAND_DIG) == dug and _live_items(s) == n0 + 1)
	var back := -1
	for k in 1300:
		Sim.step(s, PackedByteArray(NONE))
		if Stage.dig_ready(s): back = s.frame - dug; break
	var cd: int = Stage.LAYOUTS[Stage.PH_ISLAND]["objs"][Stage.ISLAND_DIG]["cd"]
	_check("ready again after its cooldown (%d s)" % (cd / 60), back >= cd - 2 and back <= cd + 2, "after %d" % back)
	var h := _match(SHIP, [0, 1, -1, -1], 462, 1, 0)
	Sim._set_phase(h, Stage.PH_ISLAND)
	_put(h.fighters[1], -6000, 0, -5000, 0)
	var m0 := _live_items(h)
	Sim.toggle_switch(h, Stage.ISLAND_DIG, 0)
	_step(h, 5)
	_check("items off: dug, but nothing comes up", not Stage.dig_ready(h) and _live_items(h) == m0)

func _live_items(s: SimState) -> int:
	var n := 0
	for it in s.items: if it[D.I_STATE] != D.IS_NONE: n += 1
	return n

## A crate thrown down onto the X digs it (credited to the thrower), and so does a bomb going off by it.
func _dig_by_throw_and_blast() -> void:
	var s := _match(SHIP, [0, 1, -1, -1], 471, 1, 2)
	Sim._set_phase(s, Stage.PH_ISLAND)
	s.item_spawn_timer = 1 << 30
	_put(s.fighters[0], -6000, 0, -5000, 0)
	_put(s.fighters[1], 6000, 0, -5000, 0)
	var xp: Array = Stage.LAYOUTS[Stage.PH_ISLAND]["objs"][Stage.ISLAND_DIG]["pos"]
	var ci := Sim._spawn_item(s, Sim.IK_CRATE, xp[0] - 300, 900, xp[2])
	s.items[ci][D.I_STATE] = D.IS_FLYING
	s.items[ci][D.I_OWNER] = 0
	s.items[ci][D.I_VX] = 20; s.items[ci][D.I_VY] = -30
	_step(s, 20)
	_check("a crate thrown down onto the X digs it", Sim.obj_last(s, Stage.ISLAND_DIG) > 0 and Sim.obj_field(s, Stage.ISLAND_DIG, D.O_OWNER) == 0)
	var b := _match(SHIP, [0, 1, -1, -1], 472, 1, 2)
	Sim._set_phase(b, Stage.PH_ISLAND)
	_put(b.fighters[0], -6000, 0, -5000, 0)
	_put(b.fighters[1], 6000, 0, -5000, 0)
	_step(b, 3)
	Sim._explode(b, xp[0] + 1200, 300, xp[2], 1)
	_step(b, 3)
	_check("a blast by the X digs it", Sim.obj_last(b, Stage.ISLAND_DIG) > 0 and Sim.obj_field(b, Stage.ISLAND_DIG, D.O_OWNER) == 1)

func _winch_pos() -> Array:
	return Stage.LAYOUTS[Stage.PH_DOCK]["objs"][Stage.DOCK_WINCH]["pos"]

## A point on the net's path: angle a (FX), out `rr` from the winch.
func _arc(a: int, rr: int) -> Array:
	return [Stage.WINCH_AT[0] + rr * FX.sin_q(a) / 4096, Stage.WINCH_AT[1] + rr * FX.cos_q(a) / 4096]

## P1 hits the winch: after WINCH_WARN its net swings round the arc: P2 standing in its path is knocked down (credited
## to P1); P3 inside the arc (nearer the winch) and P4 beyond the arc's end are untouched; P1, stood in its path after
## the hit, is never hit.
func _winch() -> void:
	var s := _match(DOCK, [0, 1, 2, 3], 481)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var wp := _winch_pos()
	_put(a, wp[0] - 1400, 0, wp[2], 1024)
	_put(b, 0, 0, -6000, 0)
	_put(c, -6000, 0, -6000, 0)
	_put(d, -6000, 0, 3000, 0)
	_step(s, 2)
	_swing(s, Stage.DOCK_WINCH)
	_check("a swing at the winch lets the net go (P1's)", Stage.winch_state(s) == 1 and Sim.obj_field(s, Stage.DOCK_WINCH, D.O_OWNER) == 0 and Stage.winch_dir(s) == 1)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var pb := _arc(2944, Stage.NET_R)
	var pa := _arc(2700, Stage.NET_R)
	var pc := _arc(2944, Stage.NET_R - Stage.NET_HW - 1400)
	var pd := _arc(Stage.NET_A1 + 450, Stage.NET_R)
	var b_hit := -1
	var warn := 0
	for k in Stage.WINCH_WARN + Stage.WINCH_SWING + 20:
		_put(a, pa[0], 0, pa[1], 0)
		if b_hit < 0: _put(b, pb[0], 0, pb[1], 0)
		_put(c, pc[0], 0, pc[1], 0)
		_put(d, pd[0], 0, pd[1], 0)
		Sim.step(s, PackedByteArray(NONE))
		if Stage.winch_state(s) == 1: warn += 1
		if b_hit < 0 and b[D.F_HP] < hp[1]: b_hit = Stage.winch_ago(s) - Stage.WINCH_WARN
	_check("the net drops and its path shows for about a second first", warn >= Stage.WINCH_WARN - 4, "%d ticks" % warn)
	_check("the net knocks down whoever stands in its path, credited to the hitter", b_hit >= 0 and b_hit <= Stage.WINCH_SWING \
			and b[D.F_LASTHITBY] == 0 and b[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_HITSTUN, D.S_GETUP], "at swing tick %d" % b_hit)
	_check("inside its arc and past its end: untouched", c[D.F_HP] == hp[2] and d[D.F_HP] == hp[3])
	_check("never the one who hit the winch, even in its path", a[D.F_HP] == hp[0])
	_check("afterwards the net rests at the arc's other end", Stage.net_angle(s) == Stage.NET_A1)
	# jumped over: feet over NET_H as it passes
	var j := _match(DOCK, [0, 1, -1, -1], 482)
	var jb: PackedInt32Array = j.fighters[1]
	var jhp := jb[D.F_HP]
	_put(j.fighters[0], -6000, 0, -6000, 0)
	Sim.toggle_switch(j, Stage.DOCK_WINCH, -1)
	for k in Stage.WINCH_WARN + Stage.WINCH_SWING + 10:
		_put(jb, pb[0], Stage.NET_H + 200, pb[1], 0, false)
		Sim.step(j, PackedByteArray(NONE))
	_check("over it (feet higher than NET_H): untouched", jb[D.F_HP] == jhp)

## The winch can't be swung again for its cooldown (10 s); after that the net swings back the other way.
func _winch_cooldown() -> void:
	var s := _match(DOCK, [0, 1, -1, -1], 491)
	var wp := _winch_pos()
	_put(s.fighters[1], -6000, 0, -6000, 0)
	_put(s.fighters[0], wp[0] - 1400, 0, wp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.DOCK_WINCH)
	var first := Sim.obj_last(s, Stage.DOCK_WINCH)
	_step(s, 200)
	_put(s.fighters[0], wp[0] - 1400, 0, wp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.DOCK_WINCH)
	var held := Sim.obj_last(s, Stage.DOCK_WINCH) == first
	_step(s, 400)
	_put(s.fighters[0], wp[0] - 1400, 0, wp[2], 1024)
	_step(s, 2)
	_swing(s, Stage.DOCK_WINCH)
	var again := Sim.obj_last(s, Stage.DOCK_WINCH) != first
	_check("no second swing during the cooldown; after it the net goes back the other way", first > 0 and held and again and Stage.winch_dir(s) == -1)

## Action by the cable over the gondola: on the zip line, carried down across the dock to the near mooring mast.
func _dock_zip() -> void:
	var s := _match(DOCK, [0, 1, -1, -1], 501)
	var f: PackedInt32Array = s.fighters[0]
	_put(s.fighters[1], 6000, 0, -7000, 0)
	var e: Dictionary = Stage.LAYOUTS[Stage.PH_DOCK]["objs"][Stage.DOCK_ZIP]
	var za: Array = e["a"]
	var zb: Array = e["b"]
	var hh: int = FighterDB.defs[f[D.F_CHAR]]["hurt_height"]
	_put(f, za[0] + 300, int(za[1]) - hh - 200 - 100, za[2] - 400, 0, false)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	var on := f[D.F_STATE] == D.S_ZIP
	var ticks := 0
	var low := 99999
	while f[D.F_STATE] == D.S_ZIP and ticks < 400:
		Sim.step(s, PackedByteArray(NONE))
		ticks += 1
	for k in 120:
		Sim.step(s, PackedByteArray(NONE))
		if f[D.F_GROUNDED] == 1: break
	var dx: int = f[D.F_X] - zb[0]
	var dz: int = f[D.F_Z] - zb[2]
	_check("Action by the cable over the gondola: onto the zip line", on)
	_check("it carries the rider down across the dock to the near mast", ticks > 100 and ticks < 220 and dx * dx + dz * dz < 2500 * 2500 and f[D.F_Y] == 0,
			"%d ticks, ended %d mm from its end" % [ticks, FX.isqrt(dx * dx + dz * dz)])

## A running jump off the gantry's end (toward -X) lands on the gondola's roof.
func _gondola_reachable() -> void:
	var s := _match(DOCK, [0, 1, -1, -1], 511)
	var f: PackedInt32Array = s.fighters[0]
	_put(s.fighters[1], 6000, 0, -7000, 0)
	_put(f, -1200, 2600, 7300, 3072)
	var on := false
	for k in 120:
		var inp := D.IN_LEFT
		if k == 12: inp |= D.IN_JUMP
		Sim.step(s, PackedByteArray([inp, 0, 0, 0]))
		var g: Array = Stage.LAYOUTS[Stage.PH_DOCK]["plats"][Stage.DOCK_GONDOLA_PLAT]
		if f[D.F_GROUNDED] == 1 and f[D.F_Y] == g[4]: on = true; break
	_check("a running jump off the gantry's end lands on the gondola", on, "at %d, %d, %d" % [f[D.F_X], f[D.F_Y], f[D.F_Z]])

## Four CPUs brawling on the galleon (the helm thrown now and then, the waves, breaking up, the island): nobody is ever
## inside the cabin or off the ship / island.
func _nobody_in_the_cabin() -> void:
	var s := Sim.new_match([0, 1, 2, 3], 521, SHIP)
	Sim.set_rules(s, 0, 2, 1, 0)
	var bots := []
	for p in 4:
		var b := CpuBot.new(p, 31 + p); b.level = 0.7; bots.append(b)
	var inside := 0
	var out := 0
	var roof := 0
	var throws := 0
	var last := -1
	for t in 4400:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		if t == 900 or t == 2100: Sim.toggle_switch(s, Stage.SHIP_HELM, -1)
		Sim.step(s, inp)
		if s.stage_phase == Stage.PH_SHIP:
			if Sim.obj_last(s, Stage.SHIP_HELM) != last:
				last = Sim.obj_last(s, Stage.SHIP_HELM)
				if Sim.obj_field(s, Stage.SHIP_HELM, D.O_OWNER) >= 0: throws += 1
		for f in s.fighters:
			if f[D.F_ACTIVE] == 0: continue
			if s.stage_phase == Stage.PH_SHIP and Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) == Stage.SHIP_CABIN_PLAT: inside += 1
			if f[D.F_Y] >= Stage.CABIN_Y and s.stage_phase == Stage.PH_SHIP: roof += 1
			if absi(f[D.F_X]) > Stage.half(s) or absi(f[D.F_Z]) > Stage.half(s) or f[D.F_Y] < -100: out += 1
	_check("CPUs brawling on the galleon and the island: never inside the cabin, never off it", inside == 0 and out == 0,
			"inside %d, out %d, ticks up on the roof or higher %d, helm thrown by a CPU %d times" % [inside, out, roof, throws])

## Four CPUs on each stage with the helm / winch / X used mid-run: the same inputs give the same checksums, and a clone
## from mid-run stays in step.
func _determinism() -> void:
	for st in [SHIP, DOCK]:
		var sums := []
		for run in 2:
			var s := Sim.new_match([0, 1, 2, 3], 530 + st, st)
			Sim.set_rules(s, 0, 2, 1, 0)
			var bots := []
			for p in 4:
				var b := CpuBot.new(p, 61 + p); b.level = 0.8; bots.append(b)
			var snap: SimState = null
			var log_in := []
			var total := 4400 if st == SHIP else 3000
			for t in total:
				if t == 500: snap = s.clone()
				_poke(s, st, t)
				var inp := PackedByteArray([0, 0, 0, 0])
				for p in 4: inp[p] = bots[p].next_input(s)
				if t >= 500: log_in.append(inp)
				Sim.step(s, inp)
			if run == 0:
				for k in log_in.size():
					_poke(snap, st, k + 500)
					Sim.step(snap, log_in[k])
				_check("stage %d: a clone from mid-run, stepped with the same inputs, stays in step" % st, snap.checksum() == s.checksum())
			sums.append(s.checksum())
		_check("stage %d: the same inputs give the same match" % st, sums[0] == sums[1])

## (_determinism) the stage's toys used at fixed ticks: the helm (and the X once ashore), or the winch.
func _poke(s: SimState, st: int, t: int) -> void:
	if st == SHIP:
		if t == 700 or t == 1900: Sim.toggle_switch(s, Stage.SHIP_HELM, 2)
		if t == 4000 and s.stage_phase == Stage.PH_ISLAND: Sim.toggle_switch(s, Stage.ISLAND_DIG, 1)
	elif t == 700 or t == 1700 or t == 2500:
		Sim.toggle_switch(s, Stage.DOCK_WINCH, 3)

## A good CPU on the cabin roof when the helm is thrown gets down before the boom swings across (most of the time).
func _cpu_dodges_boom() -> void:
	var got := 0
	var tries := 6
	for k in tries:
		var s := _match(SHIP, [0, 1, -1, -1], 540 + k)
		var bot := CpuBot.new(0, 80 + k)
		bot.level = 1.0
		s.stage_timer = 100
		_put(s.fighters[0], 3600 + 700 * k, Stage.CABIN_Y, -6800 + 200 * (k % 3), 0)
		_put(s.fighters[1], -5000, 0, 4000, 0)
		var hp: int = s.fighters[0][D.F_HP]
		Sim.toggle_switch(s, Stage.SHIP_HELM, 1)
		for t in Stage.HELM_CREAK + Stage.HEEL_ON:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if s.fighters[0][D.F_HP] == hp: got += 1
	_check("a CPU on the cabin roof gets down before the boom", got >= tries - 1, "%d of %d" % [got, tries])

## A good CPU standing in the cargo net's path when it drops gets out of the way (or over it), most of the time.
func _cpu_dodges_net() -> void:
	var got := 0
	var tries := 6
	for k in tries:
		var s := _match(DOCK, [0, 1, -1, -1], 550 + k)
		var bot := CpuBot.new(0, 90 + k)
		bot.level = 1.0
		var p := _arc(2500 + 180 * k, Stage.NET_R + (k % 3 - 1) * 500)
		_put(s.fighters[0], p[0], 0, p[1], 0)
		_put(s.fighters[1], -6000, 0, -7000, 0)
		var hp: int = s.fighters[0][D.F_HP]
		Sim.toggle_switch(s, Stage.DOCK_WINCH, 1)
		for t in Stage.WINCH_WARN + Stage.WINCH_SWING + 5:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if s.fighters[0][D.F_HP] == hp: got += 1
	_check("a CPU in the net's path gets out of it (or over it)", got >= tries - 1, "%d of %d" % [got, tries])

## Now and then a CPU by the helm throws it at a foe on the cabin roof; by the winch swings it at a foe in its path; by
## the X digs it.
func _cpu_uses_them() -> void:
	var helm := 0
	var winch := 0
	var dig := 0
	for k in 8:
		var s := _match(SHIP, [0, 1, -1, -1], 560 + k)
		var bot := CpuBot.new(0, 100 + k)
		bot.level = 1.0
		s.stage_timer = 100
		var hp := _helm_pos()
		_put(s.fighters[0], hp[0] - 1800, 1800, hp[2] + 400, 1024)
		for t in 300:
			_put(s.fighters[1], 5600, Stage.CABIN_Y, -6800, 3072)
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if Sim.obj_field(s, Stage.SHIP_HELM, D.O_OWNER) == 0: helm += 1
		var d := _match(DOCK, [0, 1, -1, -1], 570 + k)
		var db := CpuBot.new(0, 110 + k)
		db.level = 1.0
		var wp := _winch_pos()
		_put(d.fighters[0], wp[0] - 3000, 0, wp[2] - 1500, 1024)
		var pb := _arc(2944, Stage.NET_R)
		for t in 300:
			_put(d.fighters[1], pb[0], 0, pb[1], 0)
			Sim.step(d, PackedByteArray([db.next_input(d), 0, 0, 0]))
		if Sim.obj_field(d, Stage.DOCK_WINCH, D.O_OWNER) == 0: winch += 1
		var i := _match(SHIP, [0, 1, -1, -1], 580 + k, 1, 2)
		Sim._set_phase(i, Stage.PH_ISLAND)
		i.item_spawn_timer = 1 << 30
		var ib := CpuBot.new(0, 120 + k)
		ib.level = 1.0
		var xp: Array = Stage.LAYOUTS[Stage.PH_ISLAND]["objs"][Stage.ISLAND_DIG]["pos"]
		_put(i.fighters[0], xp[0] - 3000, 0, xp[2] - 2000, 1024)
		_put(i.fighters[1], -6500, 0, -6000, 0)
		for t in 300:
			Sim.step(i, PackedByteArray([ib.next_input(i), 0, 0, 0]))
		if Sim.obj_last(i, Stage.ISLAND_DIG) > 0: dig += 1
	_check("a CPU by the helm with a foe on the cabin roof sometimes throws it", helm >= 1, "%d of 8" % helm)
	_check("a CPU by the winch with a foe in the net's path sometimes swings it", winch >= 1, "%d of 8" % winch)
	_check("a CPU by the X sometimes digs it", dig >= 1, "%d of 8" % dig)
