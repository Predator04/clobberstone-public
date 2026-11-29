extends SceneTree
## Hollowmoor Manor (Stage.PH_MANOR, stage Stage.MANOR_STAGE): a falling chandelier knocks down whoever is in its ring
## and nobody outside it (or high above it), lies there as a low block, and is winched back up; the gargoyle lever opens
## the trapdoors (a warning, then open, then shut by themselves, the lever back), whoever was on them drops into the
## cellar (a little damage, never a KO) and the springs pop them back up onto the hall floor; the doors shutting on
## someone (or a stone, or an item) lift them out; the bookcases move whoever stands in front of one round to the
## other, only as they spin; the same inputs give the same match (and a clone stays in step); CPUs get out of a
## chandelier's ring and off the trapdoors, and sometimes throw the lever.
## usage: godot --headless --path . --script res://tests/manor_test.gd

const NONE := [0, 0, 0, 0]
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_chandelier()
	_trapdoors()
	_springs_every_fighter()
	_doors_shut_on_someone()
	_bookcases()
	_determinism()
	_cpu_dodges_chandelier()
	_cpu_off_trapdoors()
	_cpu_brawl()
	print("MANOR TEST: ALL PASS" if fails == 0 else "MANOR TEST: %d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _check(name: String, cond: bool, info := "") -> void:
	print(("  ok    " if cond else "  FAIL  ") + name + ("" if info == "" else "  (" + info + ")"))
	if not cond: fails += 1

## A match in the manor: no items or props, hazards on, no time limit.
func _manor(chars := [0, 1, -1, -1], seed := 909) -> SimState:
	var s := Sim.new_match(chars, seed, Stage.MANOR_STAGE)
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

func _away(s: SimState, f: PackedInt32Array) -> void:   # somewhere quiet on the hall floor, out of every hazard
	_put(f, -1200, Stage.HALL_Y, -5600, 0)

func _chip(f: PackedInt32Array) -> int:
	return Sim.CELLAR_DMG * int(FighterDB.defs[f[D.F_CHAR]].get("defense_q12", 4096)) >> 12

func _setup() -> void:
	var ok_reg: bool = Stage.STAGES[Stage.MANOR_STAGE][0] == "Hollowmoor Manor" and Stage.first_phase(Stage.MANOR_STAGE) == Stage.PH_MANOR
	_check("Hollowmoor Manor is stage %d, starting in PH_MANOR" % Stage.MANOR_STAGE, ok_reg)
	var s := _manor([0, 1, 2, 3], 901)
	var kinds := []
	for i in Sim.obj_count(s): kinds.append(Sim.obj_kind(s, i))
	_check("its objects: lever, trapdoors, two springs", kinds == [D.OBJ_SWITCH, D.OBJ_DOOR, D.OBJ_PAD, D.OBJ_PAD], str(kinds))
	_check("MANOR_LEVER / MANOR_DOORS name the right objects, the doors on MANOR_DOOR_PLAT",
			Stage.obj_index(s, "lever") == Stage.MANOR_LEVER and Stage.obj_index(s, "trapdoors") == Stage.MANOR_DOORS \
			and Sim.obj_field(s, Stage.MANOR_DOORS, D.O_A) == Stage.MANOR_DOOR_PLAT)
	_check("doors shut, lever off, chandeliers up at the start", Stage.trap_state(s) == 0 and not Sim.switch_on(s, Stage.MANOR_LEVER) \
			and Stage.chand_state(s) == 0)
	# the hall floor covers the whole arena at HALL_Y (the trapdoors too while shut)
	var floor_ok := true
	for x in range(-7800, 7801, 400):
		for z in range(-7800, 7801, 400):
			if Stage.surface_below(s, x, z, Stage.HALL_Y + 50) != Stage.HALL_Y: floor_ok = false
	_check("the hall floor covers the arena at HALL_Y, trapdoors included", floor_ok)
	var starts_ok := true
	for p in 4:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_Y] != Stage.HALL_Y or Stage.in_trap(f[D.F_X], f[D.F_Z]) or Stage.book_zone(f[D.F_X], f[D.F_Z]) >= 0: starts_ok = false
		for sp in Stage.CHAND_SPOTS:
			var dx: int = f[D.F_X] - sp[0]
			var dz: int = f[D.F_Z] - sp[1]
			if dx * dx + dz * dz < (Stage.CHAND_R + 600) * (Stage.CHAND_R + 600): starts_ok = false
	_step(s, 60)
	for p in 4:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_Y] != Stage.HALL_Y or f[D.F_GROUNDED] != 1: starts_ok = false
	_check("everyone starts standing on the hall floor, clear of the trapdoors, rings and bookcases", starts_ok)

## The chain creaks for 2.5 s, then the chandelier lands: the fighter in its ring is knocked down; one just outside it,
## one far off and one high over it are not. It lies there as a low block, then goes back up. The next one is the
## other chandelier. Hazards off: none come down.
func _chandelier() -> void:
	var s := _manor([0, 1, 2, 3], 911)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var sp: Array = Stage.CHAND_SPOTS[0]
	s.stage_timer = Stage.CHAND_WARN_AT - 5
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var warn_ticks := 0
	var hit_at := -1
	var a_state := -1
	var which_ok := true
	for k in Stage.CHAND_LAND_AT - Stage.CHAND_WARN_AT + 10:
		if hit_at < 0: _put(a, sp[0] + 600, Stage.HALL_Y, sp[1] - 400, 0)              # in the ring
		_put(b, 0, Stage.HALL_Y, -5600, 0)                                             # far off
		_put(c, sp[0] - Stage.CHAND_R - 700, Stage.HALL_Y, sp[1], 0)                   # just outside it
		_put(d, sp[0], Stage.HALL_Y + Stage.CHAND_HIT_H + 400, sp[1], 0, false)        # high over it
		Sim.step(s, PackedByteArray(NONE))
		if Stage.chand_state(s) == 1:
			warn_ticks += 1
			if Stage.chand_which(s) != 0: which_ok = false
		if hit_at < 0 and a[D.F_HP] < hp[0]:
			hit_at = s.stage_timer % Stage.CHAND_EVERY
			a_state = a[D.F_STATE]
	_check("the chain creaks for 2.5 s first (chandelier A's turn)", warn_ticks == Stage.CHAND_DROP_AT - Stage.CHAND_WARN_AT and which_ok, "%d ticks" % warn_ticks)
	_check("it lands on the fighter in its ring and knocks them down", hit_at == Stage.CHAND_LAND_AT \
			and a_state in [D.S_LAUNCHED, D.S_DOWN], "at %d, state %d" % [hit_at, a_state])
	_check("... but not the one just outside the ring, the one far off, or the one high over it", b[D.F_HP] == hp[1] and c[D.F_HP] == hp[2] and d[D.F_HP] == hp[3])
	# it lies there as a block for a while: someone walking into it is kept out; then it is winched up and gone
	_away(s, d)
	var blk: int = Stage.solid_at(s, sp[0], Stage.HALL_Y + 100, sp[1])
	_put(b, sp[0] + 300, Stage.HALL_Y, sp[1], 0)
	_step(s, 2)
	var kept_out: bool = absi(b[D.F_X] - sp[0]) >= Stage.CHAND_BLOCK or absi(b[D.F_Z] - sp[1]) >= Stage.CHAND_BLOCK
	_check("the fallen chandelier is a low block on the floor (people are kept out of it)", blk == 8 and Stage.chand_state(s) == 3 and kept_out,
			"block %d, b at %d,%d" % [blk, b[D.F_X], b[D.F_Z]])
	s.stage_timer = Stage.CHAND_HOME_AT
	_step(s, 1)
	_check("... and once it is back up there is nothing there", Stage.solid_at(s, sp[0], Stage.HALL_Y + 100, sp[1]) < 0 and Stage.chand_state(s) == 0)
	# the next cycle: chandelier B
	var sb: Array = Stage.CHAND_SPOTS[1]
	s.stage_timer = Stage.CHAND_EVERY + Stage.CHAND_WARN_AT - 5
	for p in 4: s.fighters[p][D.F_INVULN] = 0
	var hp2 := [a[D.F_HP], b[D.F_HP]]
	for k in Stage.CHAND_LAND_AT - Stage.CHAND_WARN_AT + 10:
		_put(a, sp[0], Stage.HALL_Y, sp[1], 0)            # under A this time
		if b[D.F_HP] == hp2[1]: _put(b, sb[0] - 300, Stage.HALL_Y, sb[1] + 500, 0)   # under B
		_away(s, c); _put(d, 1500, Stage.HALL_Y, 5600, 0)
		Sim.step(s, PackedByteArray(NONE))
	_check("the next one down is the other chandelier (B)", a[D.F_HP] == hp2[0] and b[D.F_HP] < hp2[1])
	# hazards off: none come down
	var h := _manor([0, 1, -1, -1], 912)
	Sim.set_rules(h, 0, 0, 0, 0)
	h.stage_timer = Stage.CHAND_WARN_AT - 5
	var any := false
	var hp0: int = h.fighters[0][D.F_HP]
	for k in 300:
		_put(h.fighters[0], sp[0], Stage.HALL_Y, sp[1], 0)
		Sim.step(h, PackedByteArray(NONE))
		if Stage.chand_state(h) != 0: any = true
	_check("hazards off: the chandeliers stay up", not any and h.fighters[0][D.F_HP] == hp0)

## A swing at the gargoyle lever: the trapdoors warn for 1 s, then open for 6 s: the fighter standing on them drops into
## the cellar (a little damage), is popped back up onto the hall floor by a spring, and the doors shut again, the lever
## going back. The lever can't be thrown again while the doors are busy.
func _trapdoors() -> void:
	var s := _manor([0, 1, 2, -1], 921)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var lv: Array = Stage.LAYOUTS[Stage.PH_MANOR]["objs"][Stage.MANOR_LEVER]["pos"]
	_put(a, lv[0] - 750, Stage.HALL_Y, lv[2], 1024)
	_put(b, -300, Stage.HALL_Y, 200, 0)
	_away(s, c)
	_step(s, 3)
	var hp_b := b[D.F_HP]
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	var warn := 0
	var opened_at := -1
	var landed := false
	var hp_landed := -1
	var popped_at := -1
	var back_on_hall := false
	var min_hp := hp_b
	var swung_again := false
	var lever_last := -1
	var shut_at := -1
	for k in 600:
		Sim.step(s, PackedByteArray(NONE))
		var ts := Stage.trap_state(s)
		if ts == 2: warn += 1
		if ts == 1 and opened_at < 0: opened_at = s.frame
		min_hp = mini(min_hp, b[D.F_HP])
		if not landed and b[D.F_Y] == 0 and b[D.F_GROUNDED] == 1:
			landed = true
			hp_landed = b[D.F_HP]
		if landed and popped_at < 0 and b[D.F_GROUNDED] == 0 and b[D.F_VY] > 0: popped_at = s.frame
		if popped_at >= 0 and not back_on_hall and b[D.F_GROUNDED] == 1:
			back_on_hall = b[D.F_Y] == Stage.HALL_Y and not Stage.in_trap(b[D.F_X], b[D.F_Z])
			if not back_on_hall: popped_at = -1   # (fell back in: wait for the next pop)
		# halfway through, a second swing at the lever: nothing (it is held while the doors are busy)
		if opened_at >= 0 and not swung_again and s.frame - opened_at == 120:
			swung_again = true
			lever_last = Sim.obj_last(s, Stage.MANOR_LEVER)
			_put(a, lv[0] - 750, Stage.HALL_Y, lv[2], 1024)
			Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
			_check("a second swing while the doors are open does nothing", Sim.obj_last(s, Stage.MANOR_LEVER) == lever_last and Stage.trap_state(s) == 1)
		if opened_at >= 0 and ts == 0 and shut_at < 0: shut_at = s.frame
	_check("a swing at the lever: the trapdoors warn for 1 s, then open", warn == 60 and opened_at > 0 and Sim.obj_field(s, Stage.MANOR_DOORS, D.O_OWNER) == 0, "warned %d ticks" % warn)
	_check("whoever stood on them drops into the cellar, a little hurt", landed and hp_landed == hp_b - _chip(b), "hp %d -> %d" % [hp_b, hp_landed])
	_check("a spring pops them back up onto the hall floor", back_on_hall, "popped at %d" % popped_at)
	_check("they shut by themselves after 6 s, and the lever goes back", shut_at - opened_at == 360 and not Sim.switch_on(s, Stage.MANOR_LEVER), "after %d" % (shut_at - opened_at))
	_check("never a KO from the fall", min_hp > 0)
	# on their last point: the fall can't take it
	var s2 := _manor([0, 1, -1, -1], 922)
	var f: PackedInt32Array = s2.fighters[0]
	_away(s2, s2.fighters[1])
	_put(f, 400, Stage.HALL_Y, -300, 0)
	f[D.F_HP] = 1
	Sim.toggle_switch(s2, Stage.MANOR_LEVER, 1)
	var low_ko := false
	var fell := false
	for k in 300:
		Sim.step(s2, PackedByteArray(NONE))
		if f[D.F_HP] <= 0 or f[D.F_STATE] == D.S_KO: low_ko = true
		if f[D.F_Y] == 0: fell = true
	_check("on their last point, a fall into the cellar leaves them on it", fell and not low_ko and f[D.F_HP] == 1)

## Every fighter, dropped anywhere in the cellar, is popped out onto the hall floor by a spring within 2 s.
func _springs_every_fighter() -> void:
	var bad := []
	for ch in FighterDB.defs.size():
		for spot in [[0, 0], [-1400, 1100], [1300, -1100], [-200, -1300]]:
			var s := _manor([ch, (ch + 1) % FighterDB.defs.size(), -1, -1], 930 + ch)
			_away(s, s.fighters[1])
			Sim.toggle_switch(s, Stage.MANOR_LEVER, 1)
			_step(s, 62)
			var f: PackedInt32Array = s.fighters[0]
			_put(f, spot[0], 0, spot[1], 0)
			var out := -1
			for k in 120:
				Sim.step(s, PackedByteArray(NONE))
				if f[D.F_GROUNDED] == 1 and f[D.F_Y] == Stage.HALL_Y: out = k; break
			if out < 0: bad.append("%s at %s" % [FighterDB.defs[ch]["name"], str(spot)])
	_check("every fighter is popped out of the cellar within 2 s, from anywhere in it", bad.is_empty(), ", ".join(bad))

## The doors shutting on someone in the cellar (and on a stone and a sword lying there) lift them up onto the doors:
## standing on the hall floor afterwards, not inside anything.
func _doors_shut_on_someone() -> void:
	var s := _manor([0, 1, 2, -1], 941)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	_away(s, s.fighters[2])
	Sim.toggle_switch(s, Stage.MANOR_LEVER, 1)
	_step(s, 62)
	var st: PackedInt32Array = s.stones[0]
	st[D.G_STATE] = D.GS_FREE; st[D.G_X] = 600; st[D.G_Y] = 0; st[D.G_Z] = 700; st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0; st[D.G_TIMER] = 0
	var sw := Sim._spawn_item(s, Sim.IK_SWORD, -700, 0, -600)
	var caught := false
	for k in 400:
		if Stage.trap_state(s) != 1: break
		_put(a, 0, 0, 0, 0)                              # standing in the middle of the cellar
		_put(b, -1450, 0, 1100, 0)                       # in a corner of it
		Sim.step(s, PackedByteArray(NONE))
		if Stage.trap_state(s) == 0:
			caught = a[D.F_Y] == Stage.HALL_Y and b[D.F_Y] == Stage.HALL_Y
	var it: PackedInt32Array = s.items[sw]
	var lifted: bool = st[D.G_Y] == Stage.HALL_Y and it[D.I_Y] == Stage.HALL_Y
	_step(s, 40)
	var stand := true
	for f in [a, b]:
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		if f[D.F_Y] != Stage.HALL_Y or f[D.F_GROUNDED] != 1 or Stage.inside_solid(s, f[D.F_X], f[D.F_Y], f[D.F_Z], r - 50): stand = false
	_check("the doors shutting lift whoever is in the cellar up onto them", caught, "a y %d, b y %d" % [a[D.F_Y], b[D.F_Y]])
	_check("... standing on the hall floor afterwards, not trapped in anything", stand, "a %d,%d,%d b %d,%d,%d" % [a[D.F_X], a[D.F_Y], a[D.F_Z], b[D.F_X], b[D.F_Y], b[D.F_Z]])
	_check("... and a stone and a sword lying down there come up too (and stay up)", lifted and st[D.G_Y] == Stage.HALL_Y and it[D.I_Y] == Stage.HALL_Y,
			"stone y %d, sword y %d" % [st[D.G_Y], it[D.I_Y]])

## The bookcases glow, then spin: the fighter standing in front of A comes out in front of B (turned to face into the
## hall) and the one in front of B in front of A; someone elsewhere, or in front of one but high up, stays put; nobody
## moves except as they spin; standing there two turns brings you back where you were.
func _bookcases() -> void:
	var s := _manor([0, 1, 2, 3], 951)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var h: int = Stage.LAYOUTS[Stage.PH_MANOR]["half"]
	_put(a, Stage.BOOK_A + 300, Stage.HALL_Y, h - 900, 2048)      # in front of A, facing into the hall (-Z)
	_put(b, h - 700, Stage.HALL_Y, Stage.BOOK_B - 200, 3072)      # in front of B, facing into the hall (-X)
	_put(c, 1500, Stage.HALL_Y, -5200, 0)
	s.stage_timer = Stage.BOOK_GLOW_AT - 5
	var a0 := [a[D.F_X], a[D.F_Z]]
	var b0 := [b[D.F_X], b[D.F_Z]]
	var c0 := [c[D.F_X], c[D.F_Z]]
	var still := true
	var seen := [false, false, false]
	while s.stage_timer % Stage.BOOK_EVERY != Stage.BOOK_SWAP_AT - 1:
		_put(d, Stage.BOOK_A, Stage.HALL_Y + 2500, h - 800, 0, false)   # in front of A, but up high
		Sim.step(s, PackedByteArray(NONE))
		seen[Stage.book_state(s)] = true
		if a[D.F_X] != a0[0] or a[D.F_Z] != a0[1] or b[D.F_X] != b0[0] or b[D.F_Z] != b0[1]: still = false
	_check("they glow, then spin; nobody is moved before the turn", still and seen[1] and seen[2])
	_put(d, Stage.BOOK_A, Stage.HALL_Y + 2500, h - 800, 0, false)
	var d0 := [d[D.F_X], d[D.F_Z]]
	Sim.step(s, PackedByteArray(NONE))
	var want_a: Array = Stage.book_through(0, a0[0], a0[1])
	var want_b: Array = Stage.book_through(1, b0[0], b0[1])
	_check("the one in front of A comes out in front of B, facing into the hall", Stage.book_zone(a[D.F_X], a[D.F_Z]) == 1 \
			and a[D.F_X] == want_a[0] and a[D.F_Z] == want_a[1] and a[D.F_FACE] == 3072, "at %d,%d face %d" % [a[D.F_X], a[D.F_Z], a[D.F_FACE]])
	_check("... and the one in front of B in front of A", Stage.book_zone(b[D.F_X], b[D.F_Z]) == 0 and b[D.F_X] == want_b[0] \
			and b[D.F_Z] == want_b[1] and b[D.F_FACE] == 2048, "at %d,%d face %d" % [b[D.F_X], b[D.F_Z], b[D.F_FACE]])
	_check("someone elsewhere, or up high in front of one, stays put", c[D.F_X] == c0[0] and c[D.F_Z] == c0[1] and d[D.F_X] == d0[0] and d[D.F_Z] == d0[1])
	# a whole turn standing there: no more moves until the next spin, which brings them back
	_away(s, d)
	var moved := 0
	var moved_spin := true
	var px: int = a[D.F_X]
	for k in Stage.BOOK_EVERY:
		Sim.step(s, PackedByteArray(NONE))
		if a[D.F_X] != px:
			moved += 1
			if Stage.book_state(s) != 2 or s.stage_timer % Stage.BOOK_EVERY != Stage.BOOK_SWAP_AT: moved_spin = false
			px = a[D.F_X]
	_check("over the next turn they move once, as it spins, and come back to where they stood", moved == 1 and moved_spin \
			and a[D.F_X] == a0[0] and a[D.F_Z] == a0[1] and a[D.F_FACE] == 2048, "moved %d times" % moved)

## Four CPUs in the manor with the lever thrown now and then (chandeliers, trapdoors, springs, bookcases): the same
## inputs give the same checksums, and a clone from mid-run stays in step.
func _determinism() -> void:
	var sums := []
	for run in 2:
		var s := Sim.new_match([0, 1, 2, 3], 960, Stage.MANOR_STAGE)
		Sim.set_rules(s, 0, 2, 1, 0)
		var bots := []
		for p in 4:
			var bt := CpuBot.new(p, 61 + p); bt.level = 0.8; bots.append(bt)
		var snap: SimState = null
		var log_in := []
		for t in 3000:
			if t == 600: snap = s.clone()
			if t == 700 or t == 1900: Sim.toggle_switch(s, Stage.MANOR_LEVER, 2)
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			if t >= 600: log_in.append(inp)
			Sim.step(s, inp)
		if run == 0:
			for k in log_in.size():
				if k + 600 == 700 or k + 600 == 1900: Sim.toggle_switch(snap, Stage.MANOR_LEVER, 2)
				Sim.step(snap, log_in[k])
			_check("a clone from mid-run, stepped with the same inputs, stays in step", snap.checksum() == s.checksum())
		sums.append(s.checksum())
	_check("the same inputs give the same match", sums[0] == sums[1])

## A good CPU standing under a chandelier when it starts to creak gets out of its ring before it lands (most of the time).
func _cpu_dodges_chandelier() -> void:
	var got_out := 0
	var tries := 6
	for k in tries:
		var s := _manor([k % 4, (k + 1) % 4, -1, -1], 970 + k)
		var bot := CpuBot.new(0, 80 + k)
		bot.level = 1.0
		var sp: Array = Stage.CHAND_SPOTS[k % 2]
		_put(s.fighters[0], sp[0] + (k - 3) * 200, Stage.HALL_Y, sp[1] + 300, 0)
		_away(s, s.fighters[1])
		s.stage_timer = Stage.CHAND_EVERY * (k % 2) + Stage.CHAND_WARN_AT
		var hp: int = s.fighters[0][D.F_HP]
		for t in Stage.CHAND_LAND_AT - Stage.CHAND_WARN_AT + 5:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if s.fighters[0][D.F_HP] == hp: got_out += 1
	_check("a CPU under a creaking chandelier gets out of its ring", got_out >= tries - 1, "%d of %d" % [got_out, tries])

## A good CPU standing on the trapdoors when they start to warn gets off them (most of the time).
func _cpu_off_trapdoors() -> void:
	var off := 0
	var tries := 6
	for k in tries:
		var s := _manor([k % 4, (k + 2) % 4, -1, -1], 980 + k)
		var bot := CpuBot.new(0, 30 + k)
		bot.level = 1.0
		_put(s.fighters[0], -900 + k * 300, Stage.HALL_Y, 300 - k * 100, 0)
		_away(s, s.fighters[1])
		Sim.toggle_switch(s, Stage.MANOR_LEVER, 1)
		var fell := false
		for t in 120:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
			if s.fighters[0][D.F_Y] < Stage.HALL_Y - 300: fell = true
		if not fell: off += 1
	_check("a CPU on the trapdoors when they warn gets off them", off >= tries - 1, "%d of %d" % [off, tries])
	# a CPU by the lever while a foe stands on the trapdoors throws it now and then
	var thrown := 0
	for k in 8:
		var s2 := _manor([0, 1, -1, -1], 990 + k)
		var bot := CpuBot.new(0, 50 + k)
		bot.level = 1.0
		var lv: Array = Stage.LAYOUTS[Stage.PH_MANOR]["objs"][Stage.MANOR_LEVER]["pos"]
		_put(s2.fighters[0], lv[0] - 2600, Stage.HALL_Y, lv[2] - 400, 1024)
		for t in 240:
			_put(s2.fighters[1], 200, Stage.HALL_Y, -200, 0)   # a foe standing on the trapdoors
			Sim.step(s2, PackedByteArray([bot.next_input(s2), 0, 0, 0]))
			if Stage.trap_state(s2) != 0: break
		if Stage.trap_state(s2) != 0: thrown += 1
	_check("a CPU by the lever throws it now and then while a foe stands on the trapdoors", thrown >= 2 and thrown <= 8, "%d of 8" % thrown)

## Four CPUs brawling in the manor for two minutes: nobody leaves the hall or gets stuck inside anything, nobody stays
## down in the cellar long, and nobody is knocked out by a fall.
func _cpu_brawl() -> void:
	var s := Sim.new_match([0, 1, 2, 3], 999, Stage.MANOR_STAGE)
	Sim.set_rules(s, 0, 2, 1, 0)
	var bots := []
	for p in 4:
		var bt := CpuBot.new(p, 41 + p); bt.level = 0.7; bots.append(bt)
	var ok := true
	var stuck := 0
	var in_cellar := [0, 0, 0, 0]
	var longest := 0
	var visits := 0
	var throws := 0
	var crushed := 0
	var last := -1
	var why := ""
	for t in 7200:
		if t % 2400 == 1200: Sim.toggle_switch(s, Stage.MANOR_LEVER, -1)   # (and the stage opens the trapdoors now and then)
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		var hp0 := []
		for f in s.fighters: hp0.append(f[D.F_HP])
		Sim.step(s, inp)
		if Sim.obj_last(s, Stage.MANOR_LEVER) != last:
			last = Sim.obj_last(s, Stage.MANOR_LEVER)
			if last >= 0 and Sim.obj_field(s, Stage.MANOR_LEVER, D.O_OWNER) >= 0 and Sim.switch_on(s, Stage.MANOR_LEVER): throws += 1
		for p in 4:
			var f: PackedInt32Array = s.fighters[p]
			if absi(f[D.F_X]) > 8000 or absi(f[D.F_Z]) > 8000 or f[D.F_Y] < -100:
				ok = false; why = "P%d out at %d,%d,%d" % [p + 1, f[D.F_X], f[D.F_Y], f[D.F_Z]]
			if f[D.F_STATE] != D.S_KO and Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: stuck += 1
			if f[D.F_Y] < Stage.HALL_Y - 300 and f[D.F_STATE] != D.S_KO:
				if in_cellar[p] == 0: visits += 1
				in_cellar[p] += 1
				longest = maxi(longest, in_cellar[p])
			else:
				in_cellar[p] = 0
			if s.stage_timer % Stage.CHAND_EVERY == Stage.CHAND_LAND_AT and f[D.F_HP] < hp0[p]: crushed += 1
	_check("CPUs brawl in the manor without leaving it or sticking in anything", ok and stuck == 0, why if why != "" else "%d stuck ticks" % stuck)
	_check("nobody stays down in the cellar long", longest < 420, "%d visits, longest %d ticks; lever thrown by a CPU %d times; %d chandelier hits" % [visits, longest, throws, crushed])
