extends SceneTree
## Rail Runner (Stage.PH_RAIL, stage Stage.RAIL_STAGE): the low bridge knocks down someone on a roof (or in the air
## that high) and not someone on the deck or the tender; the signal lever switches the track (no bridges on the viaduct,
## jolts across the deck instead) and springs back; a bridge only comes after a whole warning on the main line; the
## steam valves throw whoever stands on them; the plank walkway breaks and comes back; the same inputs give the same
## match (and a clone stays in step); CPUs get off the roofs before a bridge.
## usage: godot --headless --path . --script res://tests/rail_test.gd

const NONE := [0, 0, 0, 0]
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_low_bridge()
	_lever_and_viaduct()
	_bridge_needs_whole_warning()
	_valves()
	_plank()
	_determinism()
	_cpu_leaves_roofs()
	_cpu_brawl()
	print("RAIL TEST: ALL PASS" if fails == 0 else "RAIL TEST: %d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _check(name: String, cond: bool, info := "") -> void:
	print(("  ok    " if cond else "  FAIL  ") + name + ("" if info == "" else "  (" + info + ")"))
	if not cond: fails += 1

## A match on the train: no items or props, hazards on, no time limit.
func _rail(chars := [0, 1, -1, -1], seed := 808) -> SimState:
	var s := Sim.new_match(chars, seed, Stage.RAIL_STAGE)
	Sim.set_rules(s, 0, 0, 1, 0)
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

func _setup() -> void:
	var ok_reg: bool = Stage.STAGES[Stage.RAIL_STAGE][0] == "Rail Runner" and Stage.first_phase(Stage.RAIL_STAGE) == Stage.PH_RAIL
	_check("Rail Runner is stage %d, starting in PH_RAIL" % Stage.RAIL_STAGE, ok_reg)
	var s := _rail()
	var kinds := []
	for i in Sim.obj_count(s): kinds.append(Sim.obj_kind(s, i))
	_check("its objects: lever, plank, two valves", kinds == [D.OBJ_SWITCH, D.OBJ_BRIDGE, D.OBJ_PAD, D.OBJ_PAD], str(kinds))
	_check("RAIL_LEVER / RAIL_PLANK name the right objects", Stage.obj_index(s, "lever") == Stage.RAIL_LEVER and Stage.obj_index(s, "plank") == Stage.RAIL_PLANK)
	_check("main line at the start, no bridge or jolt yet", not Stage.on_viaduct(s) and Stage.lowbridge_state(s) == 0 and Stage.rattle_state(s) == 0)
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_RAIL]
	var tops_ok := true
	for p in lay["plats"]:
		if p[4] >= Stage.LOWB_Y and p[4] < 2400: tops_ok = false   # (a roof is well up into the girder's path)
	var tender: Array = lay["plats"][3]
	_check("roofs are up in the girder's path, the tender's coal is under it", tops_ok and tender[4] < Stage.LOWB_Y and lay["plats"][0][4] >= Stage.LOWB_Y)
	var starts_ok := true
	for st in lay["starts"]:
		if Stage.solid_at(s, st[0], 0, st[1], 500) >= 0: starts_ok = false
	_check("starts are on open deck", starts_ok)

## The whistle (3 s), then the girder sweeps from +X to -X: the roof fighter and the one in the air that high are
## knocked down; the deck and the tender are under it.
func _low_bridge() -> void:
	var s := _rail([0, 1, 2, 3], 811)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	s.stage_timer = Stage.LOWB_WARN_AT - 5
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var warn_ticks := 0
	var hit_a := -1
	var hit_d := -1
	var a_state := -1
	for k in Stage.LOWB_EVERY - Stage.LOWB_WARN_AT + 10:
		if hit_a < 0: _put(a, -5000, 2600, 5000, 1024)          # on the rear boxcar's roof
		_put(b, 0, 0, 0, 1024)                                   # on the deck
		_put(c, 6800, 1800, 0, 3072)                             # on the tender's coal
		if hit_d < 0: _put(d, 2500, 2400, -4000, 0, false)       # in the air over the deck, that high
		Sim.step(s, PackedByteArray(NONE))
		if Stage.lowbridge_state(s) == 1: warn_ticks += 1
		if hit_a < 0 and a[D.F_HP] < hp[0]:
			hit_a = s.stage_timer % Stage.LOWB_EVERY
			a_state = a[D.F_STATE]
		if hit_d < 0 and d[D.F_HP] < hp[3]: hit_d = s.stage_timer % Stage.LOWB_EVERY
	_check("the whistle gives 3 s of warning", warn_ticks == Stage.LOWB_SWEEP_AT - Stage.LOWB_WARN_AT, "%d ticks" % warn_ticks)
	_check("the girder knocks the roof fighter down as it passes over them", hit_a > Stage.LOWB_SWEEP_AT and hit_a < Stage.LOWB_EVERY \
			and a_state in [D.S_LAUNCHED, D.S_DOWN, D.S_HITSTUN], "at %d, state %d" % [hit_a, a_state])
	_check("... and the one in the air above roof height, earlier (it comes from +X)", hit_d > Stage.LOWB_SWEEP_AT and hit_d < hit_a, "at %d" % hit_d)
	_check("the deck and the tender are under it", b[D.F_HP] == hp[1] and c[D.F_HP] == hp[2])
	# hazards off: no bridge at all
	var h := _rail([0, 1, -1, -1], 812)
	Sim.set_rules(h, 0, 0, 0, 0)
	h.stage_timer = Stage.LOWB_WARN_AT - 5
	var any := false
	for k in 260:
		_put(h.fighters[0], -5000, 2600, 5000, 1024)
		Sim.step(h, PackedByteArray(NONE))
		if Stage.lowbridge_state(h) != 0: any = true
	_check("hazards off: no low bridges", not any and h.fighters[0][D.F_HP] == hp[0])

## A swing at the lever throws it: the viaduct (no bridges; a jolt every 4 s shoves everyone standing across the
## train, deck and roofs alike, the other way each time); it springs back to the main line after VIADUCT_TIME; another
## swing throws it back sooner.
func _lever_and_viaduct() -> void:
	var s := _rail([0, 1, 2, -1], 821)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var lv: Array = Stage.LAYOUTS[Stage.PH_RAIL]["objs"][Stage.RAIL_LEVER]["pos"]
	_put(a, lv[0] - 700, 0, lv[2], 1024)
	_put(b, -1000, 0, 0, 0)
	_put(c, -5000, 2600, 4600, 0)
	_step(s, 3)
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	_step(s, 40)
	var thrown_at := Sim.obj_last(s, Stage.RAIL_LEVER)
	_check("a swing at the lever switches the train to the viaduct", Stage.on_viaduct(s) and Sim.obj_field(s, Stage.RAIL_LEVER, D.O_OWNER) == 0)
	# no bridge on the viaduct, even through a whole bridge cycle's warning and sweep
	s.stage_timer = Stage.LOWB_WARN_AT - 2
	var bridge := false
	var saw_warn := false
	var saw_jolt := false
	var jolts := []          # [b's z change, c's z change] over each jolt
	var bz0 := b[D.F_Z]
	var cz0 := c[D.F_Z]
	var hp_c := c[D.F_HP]
	for k in 300:
		Sim.step(s, PackedByteArray(NONE))
		if Stage.lowbridge_state(s) != 0: bridge = true
		var rs := Stage.rattle_state(s)
		if rs == 1: saw_warn = true
		if rs == 2: saw_jolt = true
		if rs == 0 and saw_jolt and jolts.size() < 1:
			jolts.append([b[D.F_Z] - bz0, c[D.F_Z] - cz0])
		if rs == 1:
			bz0 = b[D.F_Z]; cz0 = c[D.F_Z]
	_check("no low bridge while on the viaduct", not bridge and c[D.F_HP] == hp_c)
	var push := Stage.RATTLE_PUSH * (Stage.RATTLE_EVERY - Stage.RATTLE_ON_AT)
	var jl: Array = jolts[0] if jolts.size() > 0 else [0, 0]
	_check("the rails clatter, then a jolt shoves the deck and the roofs across the train", saw_warn and saw_jolt \
			and absi(jl[0] - push) <= 40 and absi(jl[1] - push) <= 40, "moved %s, want %d" % [str(jl), push])
	_check("the next jolt shoves the other way", Stage.lever_ago(s) / Stage.RATTLE_EVERY == 1 and Stage.rattle_dir(s) == -1, "beat %d" % (Stage.lever_ago(s) / Stage.RATTLE_EVERY))
	# springs back by itself
	var back_at := -1
	for k in Stage.VIADUCT_TIME:
		Sim.step(s, PackedByteArray(NONE))
		if not Stage.on_viaduct(s): back_at = Sim.obj_last(s, Stage.RAIL_LEVER); break
	_check("the lever springs back to the main line after VIADUCT_TIME", back_at - thrown_at == Stage.VIADUCT_TIME \
			and Sim.obj_field(s, Stage.RAIL_LEVER, D.O_OWNER) == -1, "after %d" % (back_at - thrown_at))
	# another swing throws it back sooner
	var s2 := _rail([0, 1, -1, -1], 822)
	var f: PackedInt32Array = s2.fighters[0]
	_put(f, lv[0] - 700, 0, lv[2], 1024)
	_put(s2.fighters[1], -5000, 0, -5000, 0)
	_step(s2, 3)
	Sim.step(s2, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	_step(s2, 80)
	var on1 := Stage.on_viaduct(s2)
	_put(f, lv[0] - 700, 0, lv[2], 1024)
	Sim.step(s2, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	_step(s2, 40)
	_check("a second swing throws it back to the main line", on1 and not Stage.on_viaduct(s2))

## Thrown to the viaduct during a whistle and back again: that bridge never comes (it needs the main line all through
## its warning); the next one does.
func _bridge_needs_whole_warning() -> void:
	var s := _rail([0, 1, -1, -1], 831)
	_put(s.fighters[0], -5000, 0, -5000, 0)
	_put(s.fighters[1], 5000, 0, -5000, 0)
	s.stage_timer = Stage.LOWB_WARN_AT + 10
	_step(s, 1)
	var warned := Stage.lowbridge_state(s) == 1
	Sim.toggle_switch(s, Stage.RAIL_LEVER, 1)
	_step(s, 70)
	Sim.toggle_switch(s, Stage.RAIL_LEVER, 1)   # back on the main line, mid-warning
	var none := true
	while s.stage_timer % Stage.LOWB_EVERY != 0:
		_step(s, 1)
		if Stage.lowbridge_state(s) != 0: none = false
	var next := false
	for k in Stage.LOWB_WARN_AT + 5:
		_step(s, 1)
		if Stage.lowbridge_state(s) == 1: next = true
	_check("switching away mid-whistle calls that bridge off, even switched back; the next comes", warned and none and next)

## The steam valves vent for 40 ticks every 6 s (the front one half a cycle later) and throw whoever stands on them up
## past roof height; not with hazards off.
func _valves() -> void:
	var objs: Array = Stage.LAYOUTS[Stage.PH_RAIL]["objs"]
	for vi in [2, 3]:
		var e: Dictionary = objs[vi]
		var box: Array = e["box"]
		var s := _rail([0, 1, -1, -1], 840 + vi)
		var f: PackedInt32Array = s.fighters[0]
		_put(s.fighters[1], 6000, 0, -6500, 0)
		var start: int = (int(e["from"]) - int(e["offset"]) + 360 * 4) % 360 - 10
		s.stage_timer = start
		_put(f, (box[0] + box[1]) / 2, 0, (box[2] + box[3]) / 2, 0)
		var first := -1
		var top := 0
		for k in 120:
			Sim.step(s, PackedByteArray(NONE))
			if f[D.F_GROUNDED] == 0 and first < 0: first = s.stage_timer
			top = maxi(top, f[D.F_Y])
		var want: int = (int(e["from"]) - int(e["offset"]) + 360 * 4) % 360
		_check("valve %d throws the fighter on it when it vents, up past the roofs" % vi, first == want and top > 2600 + 500, "at %d (want %d), up to %d" % [first, want, top])
		var h := _rail([0, 1, -1, -1], 850 + vi)
		Sim.set_rules(h, 0, 0, 0, 0)
		var g: PackedInt32Array = h.fighters[0]
		_put(h.fighters[1], 6000, 0, -6500, 0)
		_put(g, (box[0] + box[1]) / 2, 0, (box[2] + box[3]) / 2, 0)
		_step(h, 400)
		_check("valve %d: hazards off, no steam" % vi, g[D.F_GROUNDED] == 1 and Sim.obj_last(h, vi) == -1)

## The plank walkway between the roofs: broken, whoever is on it drops to the deck; it is back after "rebuild".
func _plank() -> void:
	var s := _rail([0, 1, -1, -1], 861)
	var f: PackedInt32Array = s.fighters[0]
	_put(s.fighters[1], 5000, 0, -6000, 0)
	_put(f, -700, 2600, 5000, 1024)
	_step(s, 5)
	var stood: bool = f[D.F_Y] == 2600 and f[D.F_GROUNDED] == 1
	Sim.hurt_obj(s, Stage.RAIL_PLANK, 3, -1)
	var broke := Sim.obj_last(s, Stage.RAIL_PLANK)
	var fell := false
	for k in 90:
		Sim.step(s, PackedByteArray(NONE))
		if f[D.F_Y] == 0 and f[D.F_GROUNDED] == 1: fell = true; break
	_check("broken plank: whoever stood on it drops to the deck", stood and Stage.plat_broken(s, 2) and fell)
	var back := -1
	for k in 500:
		Sim.step(s, PackedByteArray(NONE))
		if not Stage.plat_broken(s, 2): back = s.frame; break
	_check("it is put back after its rebuild time", back - broke == 420, "after %d" % (back - broke))

## Four CPUs on the train with the lever thrown mid-run (bridges, jolts, valves, the plank): the same inputs give the
## same checksums, and a clone from mid-run stays in step.
func _determinism() -> void:
	var sums := []
	for run in 2:
		var s := Sim.new_match([0, 1, 2, 3], 870, Stage.RAIL_STAGE)
		Sim.set_rules(s, 0, 2, 1, 0)
		var bots := []
		for p in 4:
			var b := CpuBot.new(p, 71 + p); b.level = 0.8; bots.append(b)
		var snap: SimState = null
		var log_in := []
		for t in 3000:
			if t == 600: snap = s.clone()
			if t == 700 or t == 2500: Sim.toggle_switch(s, Stage.RAIL_LEVER, 2)
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			if t >= 600: log_in.append(inp)
			Sim.step(s, inp)
		if run == 0:
			for k in log_in.size():
				if k + 600 == 700 or k + 600 == 2500: Sim.toggle_switch(snap, Stage.RAIL_LEVER, 2)
				Sim.step(snap, log_in[k])
			_check("a clone from mid-run, stepped with the same inputs, stays in step", snap.checksum() == s.checksum())
		sums.append(s.checksum())
	_check("the same inputs give the same match", sums[0] == sums[1])

## A good CPU on a roof when the whistle blows gets down before the girder comes (most of the time).
func _cpu_leaves_roofs() -> void:
	var got_down := 0
	var tries := 6
	for k in tries:
		var s := _rail([0, 1, -1, -1], 880 + k)
		var bot := CpuBot.new(0, 90 + k)
		bot.level = 1.0
		_put(s.fighters[0], -5000 if k % 2 == 0 else 3600, 2600, 5000, 1024)
		_put(s.fighters[1], 6000 if k % 2 == 0 else -6000, 0, -6500, 0)
		s.stage_timer = Stage.LOWB_WARN_AT
		var hp: int = s.fighters[0][D.F_HP]
		for t in Stage.LOWB_EVERY - Stage.LOWB_WARN_AT:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if s.fighters[0][D.F_HP] == hp: got_down += 1
	_check("a CPU on a roof gets down before the low bridge", got_down >= tries - 1, "%d of %d" % [got_down, tries])

## Four CPUs brawling on the train for two minutes: nobody leaves it, and few girder hits.
func _cpu_brawl() -> void:
	var s := Sim.new_match([0, 1, 2, 3], 890, Stage.RAIL_STAGE)
	Sim.set_rules(s, 0, 2, 1, 0)
	var bots := []
	for p in 4:
		var b := CpuBot.new(p, 41 + p); b.level = 0.7; bots.append(b)
	var ok := true
	var high_at_sweep := 0
	var throws := 0
	var last := -1
	for t in 7200:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		Sim.step(s, inp)
		if s.stage_phase != Stage.PH_RAIL: break
		if Sim.obj_last(s, Stage.RAIL_LEVER) != last:
			last = Sim.obj_last(s, Stage.RAIL_LEVER)
			if last >= 0 and Sim.obj_field(s, Stage.RAIL_LEVER, D.O_OWNER) >= 0: throws += 1
		for f in s.fighters:
			if absi(f[D.F_X]) > 8000 or absi(f[D.F_Z]) > 8000 or f[D.F_Y] < -100: ok = false
			if Stage.lowbridge_state(s) == 2 and s.stage_timer % Stage.LOWB_EVERY == Stage.LOWB_SWEEP_AT and f[D.F_Y] >= Stage.LOWB_Y: high_at_sweep += 1
	_check("CPUs brawl on the train without leaving it", ok, "%d up high as a girder came, lever thrown by a CPU %d times" % [high_at_sweep, throws])
	# a CPU by the lever when the whistle blows throws it now and then
	var thrown := 0
	for k in 8:
		var s2 := _rail([0, 1, -1, -1], 900 + k)
		var bot := CpuBot.new(0, 60 + k)
		bot.level = 1.0
		var lv: Array = Stage.LAYOUTS[Stage.PH_RAIL]["objs"][Stage.RAIL_LEVER]["pos"]
		_put(s2.fighters[0], lv[0] - 2200, 0, lv[2] + 300, 1024)
		_put(s2.fighters[1], -6000, 0, -6500, 0)
		s2.stage_timer = Stage.LOWB_WARN_AT
		for t in 170:
			Sim.step(s2, PackedByteArray([bot.next_input(s2), 0, 0, 0]))
		if Stage.on_viaduct(s2): thrown += 1
	_check("a CPU by the lever when the whistle blows sometimes throws it", thrown >= 2 and thrown <= 7, "%d of 8" % thrown)
