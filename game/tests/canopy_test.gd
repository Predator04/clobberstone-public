extends SceneTree
## Canopy Village (Stage.PH_CANOPY, stage Stage.CANOPY_STAGE): the rope bridges snap after three hits (or one heavy
## blow, or a blast), whoever stood on one drops to the net (a little damage, never a KO) along with anything lying on
## it, and it is rebuilt 8 s later; the mushrooms throw whoever lands on a cap back up onto a deck, and CPUs dropped
## anywhere on the net get back up; the zip line carries a rider from the post to deck N, Down lets go, Attack lets go
## into a kick, a hit knocks the rider off; the coconuts hit everyone in their zone (after 2.5 s of warning) and nobody
## outside it, and CPUs get out of it; the same inputs give the same match, and a clone taken with a rider mid-line and
## a bridge down stays in step; four CPUs brawl without getting stuck on the net or being knocked out by a fall.
## usage: godot --headless --path . --script res://tests/canopy_test.gd

const NONE := [0, 0, 0, 0]
var fails := 0

func _init():
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0
	_setup()
	_bridges()
	_bridge_heavy_and_blast()
	_bridge_drops_things()
	_falls_never_ko()
	_mushrooms()
	_off_the_net()
	_zip_line()
	_zip_knock_off()
	_coconuts()
	_cpu_dodges_coconuts()
	_cpu_rides_zip()
	_determinism()
	_cpu_brawl()
	print("CANOPY TEST: ALL PASS" if fails == 0 else "CANOPY TEST: %d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _check(name: String, cond: bool, info := "") -> void:
	print(("  ok    " if cond else "  FAIL  ") + name + ("" if info == "" else "  (" + info + ")"))
	if not cond: fails += 1

## A match in the canopy: no items, hazards on, no time limit; loose props cleared.
func _canopy(chars := [0, 1, -1, -1], seed := 1010) -> SimState:
	var s := Sim.new_match(chars, seed, Stage.CANOPY_STAGE)
	Sim.set_rules(s, 0, 0, 1, 0)
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	return s

func _no_stones(s: SimState) -> void:   # (no stone turning up to lead a CPU somewhere else)
	for st in s.stones: st[D.G_TIMER] = 1 << 20

func _put(f: PackedInt32Array, x: int, y: int, z: int, face: int, grounded := true) -> void:
	f[D.F_X] = x; f[D.F_Y] = y; f[D.F_Z] = z; f[D.F_FACE] = face
	f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	f[D.F_GROUNDED] = 1 if grounded else 0
	f[D.F_STATE] = D.S_IDLE if grounded else D.S_AIR
	f[D.F_SFRAME] = 0
	f[D.F_HITSTOP] = 0
	f[D.F_HITSTUN] = 0
	f[D.F_POLE] = -1

func _step(s: SimState, n: int, i0 := 0) -> void:
	for k in n: Sim.step(s, PackedByteArray([i0, 0, 0, 0]))

func _away(f: PackedInt32Array) -> void:   # somewhere quiet: deck R's far side, out of every zone and off every path
	_put(f, 7200, Stage.DECK_Y, -3200, 0)

func _chip(f: PackedInt32Array) -> int:
	return Sim.CANOPY_FALL_DMG * int(FighterDB.defs[f[D.F_CHAR]].get("defense_q12", 4096)) >> 12

func _plat(k: int) -> Array:
	return Stage.LAYOUTS[Stage.PH_CANOPY]["plats"][k]

func _bridge_plat(i: int) -> Array:   # bridge object i's platform
	return _plat(Stage.LAYOUTS[Stage.PH_CANOPY]["objs"][i]["plat"])

func _setup() -> void:
	var ok_reg: bool = Stage.STAGES[Stage.CANOPY_STAGE][0] == "Canopy Village" and Stage.first_phase(Stage.CANOPY_STAGE) == Stage.PH_CANOPY
	_check("Canopy Village is stage %d, starting in PH_CANOPY" % Stage.CANOPY_STAGE, ok_reg)
	var s := _canopy([0, 1, 2, 3], 1001)
	var kinds := []
	for i in Sim.obj_count(s): kinds.append(Sim.obj_kind(s, i))
	var want := [D.OBJ_BRIDGE, D.OBJ_BRIDGE, D.OBJ_BRIDGE, D.OBJ_BRIDGE, D.OBJ_ZIP, D.OBJ_PAD, D.OBJ_PAD, D.OBJ_PAD, D.OBJ_PAD, D.OBJ_PAD, D.OBJ_PAD]
	_check("its objects: four bridges, the zip line, six mushrooms", kinds == want, str(kinds))
	var names_ok := Stage.obj_index(s, "zip") == Stage.CANOPY_ZIP and Stage.obj_index(s, "mush_top") == Stage.CANOPY_MUSH_TOP \
			and Stage.obj_index(s, "bridge_w") == Stage.CANOPY_BRIDGES[0] and Stage.obj_index(s, "mush_c") == Stage.CANOPY_MUSH[0]
	_check("CANOPY_ZIP / CANOPY_BRIDGES / CANOPY_MUSH name the right objects", names_ok)
	_check("the far deck is the high one, the huts' roofs higher still", int(_plat(3)[4]) == Stage.HIGH_Y and int(_plat(0)[4]) == Stage.DECK_Y \
			and int(_plat(8)[4]) > Stage.HIGH_Y and int(_plat(9)[4]) > Stage.HIGH_Y)
	# the net covers the gap between the decks; the decks cover their corners
	var net_ok := true
	for x in range(-8200, 8201, 400):
		for z in range(-8200, 8201, 400):
			var top := Stage.surface_below(s, x, z, 99999)
			var deck := Stage.canopy_deck_at(x, z)
			if deck >= 0 and top < Stage.DECK_Y: net_ok = false
			if deck < 0 and top >= Stage.CANOPY_UP_Y and Stage.solid_at(s, x, 100, z) < 0:
				# (only the bridges are up there over the gap)
				var on_bridge := false
				for i in Stage.CANOPY_BRIDGES:
					var p := _bridge_plat(i)
					if x >= p[0] and x <= p[1] and z >= p[2] and z <= p[3]: on_bridge = true
				if not on_bridge: net_ok = false
	_check("the decks fill the corners; over the gap there's only the net, the mushrooms and the bridges", net_ok)
	_step(s, 60)
	var starts_ok := true
	for p in 4:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_Y] < Stage.DECK_Y or f[D.F_GROUNDED] != 1 or Stage.canopy_deck_at(f[D.F_X], f[D.F_Z]) < 0: starts_ok = false
		if s.gimmick[p] != 1: starts_ok = false
	_check("everyone starts standing on a deck (and counts as up in the canopy)", starts_ok)
	# a hut's roof is high ground: someone dropped on it stands there
	var f0: PackedInt32Array = s.fighters[0]
	_put(f0, -7000, 6500, 7000, 0, false)
	_step(s, 40)
	_check("a hut's lookout roof is somewhere to stand", f0[D.F_Y] == int(_plat(8)[4]) and f0[D.F_GROUNDED] == 1, "y %d" % f0[D.F_Y])

## Three swings at a bridge snap it (not two); whoever stood on it drops to the net, a little hurt; 8 s later it is
## back, whole, and holds someone again.
func _bridges() -> void:
	var s := _canopy([0, 1, -1, -1], 1011)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var bw := Stage.CANOPY_BRIDGES[0]
	var p := _bridge_plat(bw)
	var mx: int = (p[0] + p[1]) / 2
	_step(s, 5)
	_put(b, mx, Stage.DECK_Y, 300, 0)
	_step(s, 3)
	var hp_b := b[D.F_HP]
	var hps := []
	var broke_after := -1
	for k in 3:
		_put(a, mx, Stage.DECK_Y, -2400 - 500, 0)   # on deck N at the bridge's end, facing along it (+Z)
		Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
		_step(s, 45)
		hps.append(Sim.obj_field(s, bw, D.O_HP))
		if Sim.obj_state(s, bw) == 1 and broke_after < 0: broke_after = k + 1
	_check("each swing at the bridge takes a hit; the third snaps it", hps[0] == 2 and hps[1] == 1 and broke_after == 3, "hp %s" % str(hps))
	_check("snapped, it's gone (nothing to stand on there)", Stage.plat_broken(s, 4) and Stage.surface_below(s, mx, 0, 9999) < Stage.CANOPY_UP_Y)
	var landed := false
	var hp_landed := -1
	for k in 120:
		Sim.step(s, PackedByteArray(NONE))
		if not landed and b[D.F_GROUNDED] == 1 and b[D.F_Y] < Stage.NET_Y:
			landed = true
			hp_landed = b[D.F_HP]
	_check("whoever stood on it drops to the net, a little hurt", landed and hp_landed == hp_b - _chip(b), "hp %d -> %d" % [hp_b, hp_landed])
	var broke_at := Sim.obj_last(s, bw)
	var back := -1
	for k in 600:
		Sim.step(s, PackedByteArray(NONE))
		if Sim.obj_state(s, bw) == 0:
			back = s.frame - broke_at
			break
	_check("it's rebuilt 8 s after it snapped, whole again", back == 480 and Sim.obj_field(s, bw, D.O_HP) == 3, "after %d" % back)
	_put(b, mx, Stage.DECK_Y + 400, 0, 0, false)
	_step(s, 30)
	_check("... and holds someone again", b[D.F_Y] == Stage.DECK_Y and b[D.F_GROUNDED] == 1, "y %d" % b[D.F_Y])

## A heavy blow (100 damage or more) snaps a bridge at once; so does a bomb going off next to one; Rail Runner's plank
## (no "blast" in its entry) is passed by as before.
func _bridge_heavy_and_blast() -> void:
	var s := _canopy([0, 1, -1, -1], 1012)
	var bs := Stage.CANOPY_BRIDGES[1]
	var p := _bridge_plat(bs)
	var cx: int = (p[0] + p[1]) / 2
	var cz: int = (p[2] + p[3]) / 2
	var hit := Sim._hit_objs(s, 0, cx, Stage.DECK_Y + 500, cz, 300, 2)
	_check("one heavy blow snaps a bridge", hit and Sim.obj_state(s, bs) == 1)
	var be := Stage.CANOPY_BRIDGES[3]
	var q := _bridge_plat(be)
	Sim._explode(s, (q[0] + q[1]) / 2 + 1200, Stage.DECK_Y + 300, (q[2] + q[3]) / 2, -1)
	_check("a blast beside a bridge snaps it", Sim.obj_state(s, be) == 1 and Sim.obj_field(s, be, D.O_OWNER) == -1)
	var bn := Stage.CANOPY_BRIDGES[2]
	_check("... and leaves one 4 m off alone", Sim.obj_state(s, bn) == 0 and Sim.obj_field(s, bn, D.O_HP) == 3)
	var r := Sim.new_match([0, 1, -1, -1], 9, Stage.RAIL_STAGE)
	var pl: Array = Stage.LAYOUTS[Stage.PH_RAIL]["plats"][2]
	Sim._explode(r, (pl[0] + pl[1]) / 2, 2700, (pl[2] + pl[3]) / 2, -1)
	_check("Rail Runner's plank shrugs a blast off, as it always did", Sim.obj_state(r, Stage.RAIL_PLANK) == 0 and Sim.obj_field(r, Stage.RAIL_PLANK, D.O_HP) == 3)

## A stone and a sword lying on a bridge when it snaps fall to the net (and stay there, reachable).
func _bridge_drops_things() -> void:
	var s := _canopy([0, 1, -1, -1], 1013)
	_away(s.fighters[0]); _away(s.fighters[1])
	s.fighters[1][D.F_Z] = -4200
	var bw := Stage.CANOPY_BRIDGES[0]
	var p := _bridge_plat(bw)
	var mx: int = (p[0] + p[1]) / 2
	var st: PackedInt32Array = s.stones[0]
	st[D.G_STATE] = D.GS_FREE; st[D.G_X] = mx; st[D.G_Y] = Stage.DECK_Y; st[D.G_Z] = 600; st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0; st[D.G_TIMER] = 0
	var sw := Sim._spawn_item(s, Sim.IK_SWORD, mx, Stage.DECK_Y, -600)
	s.items[sw][D.I_VY] = 0
	_step(s, 20)
	var resting: bool = st[D.G_Y] == Stage.DECK_Y and s.items[sw][D.I_Y] == Stage.DECK_Y
	Sim.hurt_obj(s, bw, 99, -1)
	_step(s, 90)
	var it: PackedInt32Array = s.items[sw]
	_check("a stone and a sword lying on a bridge fall to the net when it snaps", resting and st[D.G_Y] == 0 and it[D.I_Y] == 0 \
			and st[D.G_STATE] == D.GS_FREE and it[D.I_STATE] == D.IS_GROUND, "stone y %d, sword y %d (were resting: %s)" % [st[D.G_Y], it[D.I_Y], str(resting)])

## Falls never knock anyone out: on their last point, a fall to the net leaves them on it; a heavy fall off the high
## deck too. Jumping about on the net (never having been up) costs nothing.
func _falls_never_ko() -> void:
	var s := _canopy([0, 1, -1, -1], 1014)
	var f: PackedInt32Array = s.fighters[0]
	_away(s.fighters[1])
	_put(f, 3000, Stage.HIGH_Y, 3000, 0)
	_step(s, 5)
	f[D.F_HP] = 1
	_put(f, 2300, Stage.HIGH_Y, 7200, 3072)   # just off the far deck's edge (beyond bridge N, clear of the mushrooms)
	var ko := false
	var fell := false
	for k in 200:
		Sim.step(s, PackedByteArray(NONE))
		if f[D.F_HP] <= 0 or f[D.F_STATE] == D.S_KO: ko = true
		if f[D.F_Y] < Stage.NET_Y and f[D.F_GROUNDED] == 1: fell = true
	_check("on their last point, a fall from the high deck leaves them on it", fell and not ko and f[D.F_HP] == 1, "fell %s hp %d" % [str(fell), f[D.F_HP]])
	var s2 := _canopy([2, 3, -1, -1], 1015)
	var g: PackedInt32Array = s2.fighters[0]
	_away(s2.fighters[1])
	_put(g, 0, 0, -1800, 0)
	_step(s2, 3)
	var hp0 := g[D.F_HP]
	for k in 160:   # hopping about on the net
		Sim.step(s2, PackedByteArray([D.IN_JUMP if k % 50 < 3 else 0, 0, 0, 0]))
	_check("hopping about on the net (never up) costs nothing", g[D.F_HP] == hp0 and s2.gimmick[0] == 0)
	var s3 := _canopy([4, 5, -1, -1], 1016)
	Sim.set_rules(s3, 0, 0, 0, 0)   # hazards off
	var h: PackedInt32Array = s3.fighters[0]
	_away(s3.fighters[1])
	_step(s3, 5)
	var hp1 := h[D.F_HP]
	_put(h, -2300, Stage.DECK_Y, -7500, 1024)   # (just off deck N's edge, over the south arm's net beyond bridge S)
	for k in 120: Sim.step(s3, PackedByteArray(NONE))
	_check("hazards off: a fall costs nothing", h[D.F_Y] < Stage.NET_Y and h[D.F_HP] == hp1)

## Every fighter standing on any mushroom's cap (middle or near a corner) is thrown up onto a deck; the one up on deck N
## throws higher than a jump.
func _mushrooms() -> void:
	var bad := []
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_CANOPY]
	for ch in FighterDB.defs.size():
		for i in Stage.CANOPY_MUSH:
			var bx: Array = lay["objs"][i]["box"]
			for off in [[0, 0], [700, 700], [-700, 700], [700, -700], [-700, -700]]:
				var s := _canopy([ch, (ch + 1) % FighterDB.defs.size(), -1, -1], 1020 + ch)
				_away(s.fighters[1])
				var f: PackedInt32Array = s.fighters[0]
				_put(f, (bx[0] + bx[1]) / 2 + off[0], Stage.MUSH_Y + 300, (bx[2] + bx[3]) / 2 + off[1], 0, false)
				var up := -1
				for k in 150:
					Sim.step(s, PackedByteArray(NONE))
					if f[D.F_GROUNDED] == 1 and f[D.F_Y] >= Stage.DECK_Y and Stage.canopy_deck_at(f[D.F_X], f[D.F_Z]) >= 0:
						up = k
						break
				if up < 0: bad.append("%s on %s %s (at %d,%d,%d)" % [FighterDB.defs[ch]["name"], lay["objs"][i]["name"], str(off), f[D.F_X], f[D.F_Y], f[D.F_Z]])
	_check("every fighter landing anywhere on a mushroom's cap is thrown up onto a deck (2.5 s at most)", bad.is_empty(), ", ".join(bad.slice(0, 6)))
	var s2 := _canopy([0, 1, -1, -1], 1029)
	_away(s2.fighters[1])
	var f2: PackedInt32Array = s2.fighters[0]
	var tb: Array = lay["objs"][Stage.CANOPY_MUSH_TOP]["box"]
	_put(f2, (tb[0] + tb[1]) / 2, 4300, (tb[2] + tb[3]) / 2, 0, false)
	var peak := 0
	for k in 120:
		Sim.step(s2, PackedByteArray(NONE))
		peak = maxi(peak, f2[D.F_Y])
	var jump: int = int(FighterDB.defs[0]["jump_vel"]) * int(FighterDB.defs[0]["jump_vel"]) / (2 * int(FighterDB.defs[0]["gravity"]))
	_check("the mushroom up on deck N throws higher than a jump, and lands you on the deck", peak - Stage.DECK_Y > jump and f2[D.F_Y] == Stage.DECK_Y,
			"peak %d over the deck (a jump: %d)" % [peak - Stage.DECK_Y, jump])

## A good CPU dropped anywhere on the net, with its foe up on a deck, is back up in the canopy within a few seconds
## (a mushroom or a deck's side), for every fighter.
func _off_the_net() -> void:
	var bad := []
	var worst := 0
	var spots := [[0, 1700], [-1700, -1700], [1800, 1800], [-7800, 0], [7800, 300], [0, -7800], [200, 7800], [-5400, 1200], [5400, -1500], [-1500, -5400], [1700, 5600]]
	for ch in FighterDB.defs.size():
		for k in spots.size():
			var sp: Array = spots[k]
			var s := _canopy([ch, (ch + 3) % FighterDB.defs.size(), -1, -1], 1030 + ch * 17 + k)
			_no_stones(s)
			var bot := CpuBot.new(0, 200 + ch * 13 + k)
			bot.level = 1.0
			var f: PackedInt32Array = s.fighters[0]
			_put(f, sp[0], 0, sp[1], 0)
			var up := -1
			for t in 420:
				_put(s.fighters[1], 5200, Stage.HIGH_Y, 5200, 0)   # the foe, up on the far deck
				Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
				if f[D.F_GROUNDED] == 1 and f[D.F_Y] >= Stage.CANOPY_UP_Y:
					up = t
					break
			if up < 0: bad.append("%s from %s" % [FighterDB.defs[ch]["name"], str(sp)])
			else: worst = maxi(worst, up)
	_check("a CPU dropped anywhere on the net is back up in the canopy within 7 s", bad.is_empty(), (", ".join(bad.slice(0, 6))) if not bad.is_empty() else "slowest %d ticks" % worst)

## The zip line: Action in the air by the cable at the post grabs on; the rider slides down to deck N (about 3 s), can't
## swing while riding (Attack lets go into a flying kick), and drops off at the end onto the deck. Down lets go mid-way.
func _zip_line() -> void:
	var s := _canopy([0, 1, -1, -1], 1040)
	var f: PackedInt32Array = s.fighters[0]
	_away(s.fighters[1])
	var e: Dictionary = Stage.LAYOUTS[Stage.PH_CANOPY]["objs"][Stage.CANOPY_ZIP]
	var L := Sim.obj_field(s, Stage.CANOPY_ZIP, D.O_A)
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	var q := Sim.zip_point(e, L, 400)
	_put(f, q[0], q[1] - int(def["hurt_height"]) - 200 - 100, q[2], 0, false)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	var grabbed: bool = f[D.F_STATE] == D.S_ZIP and f[D.F_POLE] == Stage.CANOPY_ZIP
	var ride := 0
	var max_d := 0
	var px: int = f[D.F_X]
	while f[D.F_STATE] == D.S_ZIP and ride < 400:
		Sim.step(s, PackedByteArray(NONE))
		if f[D.F_STATE] == D.S_ZIP: max_d = maxi(max_d, absi(f[D.F_X] - px))   # (the tick it drops off it flies on)
		px = f[D.F_X]
		ride += 1
	var b: Array = e["b"]
	var end_ok: bool = absi(f[D.F_X] - int(b[0])) < 300 and absi(f[D.F_Z] - int(b[2])) < 300
	_step(s, 60)
	var on_n: bool = f[D.F_GROUNDED] == 1 and f[D.F_Y] == Stage.DECK_Y and Stage.canopy_deck_at(f[D.F_X], f[D.F_Z]) == 0
	_check("Action by the cable at the post grabs the zip line", grabbed)
	_check("it carries the rider across to deck N in about 3 s and drops them off there", end_ok and on_n and ride > 140 and ride < 200,
			"%d ticks, at %d,%d,%d" % [ride, f[D.F_X], f[D.F_Y], f[D.F_Z]])
	_check("... at a steady speed (no jumps along the way)", max_d <= int(e["speed"]), "largest step %d" % max_d)
	# Down lets go mid-way
	var s2 := _canopy([2, 1, -1, -1], 1041)
	var g: PackedInt32Array = s2.fighters[0]
	_away(s2.fighters[1])
	var def2: Dictionary = FighterDB.defs[g[D.F_CHAR]]
	var q2 := Sim.zip_point(e, L, 400)
	_put(g, q2[0], q2[1] - int(def2["hurt_height"]) - 200 - 100, q2[2], 0, false)
	Sim.step(s2, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step(s2, 60)
	var mid: bool = g[D.F_STATE] == D.S_ZIP
	Sim.step(s2, PackedByteArray([D.IN_DOWN, 0, 0, 0]))
	_check("Down lets go mid-way", mid and g[D.F_STATE] == D.S_AIR and g[D.F_POLE] == -1)
	# Attack: no swing on the line, it lets go into a flying kick
	var s3 := _canopy([5, 1, -1, -1], 1042)
	var h: PackedInt32Array = s3.fighters[0]
	_away(s3.fighters[1])
	var def3: Dictionary = FighterDB.defs[h[D.F_CHAR]]
	_put(h, q2[0], q2[1] - int(def3["hurt_height"]) - 200 - 100, q2[2], 0, false)
	Sim.step(s3, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step(s3, 30)
	var riding: bool = h[D.F_STATE] == D.S_ZIP
	Sim.step(s3, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	var kick: bool = h[D.F_STATE] == D.S_ATTACK and h[D.F_POLE] == -1 and h[D.F_GROUNDED] == 0
	_check("a rider can't swing on the line: Attack lets go into a flying kick", riding and kick, "state %d" % h[D.F_STATE])

## A blow knocks a rider off the line (a punch from someone jumping up at them; a coconut too); the line is free again.
func _zip_knock_off() -> void:
	var s := _canopy([0, 1, -1, -1], 1043)
	var f: PackedInt32Array = s.fighters[0]
	var a: PackedInt32Array = s.fighters[1]
	var e: Dictionary = Stage.LAYOUTS[Stage.PH_CANOPY]["objs"][Stage.CANOPY_ZIP]
	var L := Sim.obj_field(s, Stage.CANOPY_ZIP, D.O_A)
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	var q := Sim.zip_point(e, L, 400)
	_put(f, q[0], q[1] - int(def["hurt_height"]) - 200 - 100, q[2], 0, false)
	_away(a)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step(s, 20)
	var hp := f[D.F_HP]
	Sim._damage(s, 1, a, 0, f, 30, 14, 60, 80, 0, 0, true)
	_step(s, 2)
	_check("a hit knocks the rider off the line", f[D.F_STATE] != D.S_ZIP and f[D.F_POLE] == -1 and f[D.F_HP] < hp, "state %d" % f[D.F_STATE])
	# the stale-pole tidy-up: a rider who leaves the line some other way keeps no line in F_POLE
	var s2 := _canopy([0, 1, -1, -1], 1044)
	var g: PackedInt32Array = s2.fighters[0]
	_away(s2.fighters[1])
	_put(g, q[0], q[1] - int(def["hurt_height"]) - 200 - 100, q[2], 0, false)
	Sim.step(s2, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step(s2, 10)
	Sim._set_state(g, D.S_AIR)   # (left some other way, F_POLE still set)
	var stale: bool = g[D.F_POLE] == Stage.CANOPY_ZIP
	_step(s2, 1)
	_check("a rider who left the line some other way keeps no stale line (F_POLE)", stale and g[D.F_POLE] == -1)

## The branch shakes for 2.5 s over this cycle's deck (zone ringed), then the coconuts land: whoever is in the zone (on
## the deck, or jumping over it) is knocked down; one just outside, one on another deck are not. The next shower is
## over the next deck (N, L, F, R). Hazards off: none.
func _coconuts() -> void:
	var s := _canopy([0, 1, 2, 3], 1050)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	var d: PackedInt32Array = s.fighters[3]
	var sp: Array = Stage.COCO_SPOTS[0]
	s.stage_timer = Stage.COCO_WARN_AT - 5
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	var warn := 0
	var hit_at := -1
	var a_state := -1
	var d_hit := false
	for k in Stage.COCO_HIT_AT - Stage.COCO_WARN_AT + 10:
		if hit_at < 0: _put(a, sp[0] + 500, Stage.DECK_Y, sp[1] - 400, 0)                 # in the zone
		_put(b, sp[0] - Stage.COCO_R - 800, Stage.DECK_Y, sp[1], 0)                       # just outside it
		_put(c, 7200, Stage.DECK_Y, -3200, 0)                                              # another deck
		if not d_hit and s.stage_timer % Stage.COCO_EVERY >= Stage.COCO_HIT_AT - 2:
			_put(d, sp[0] - 300, Stage.DECK_Y + 1500, sp[1] + 300, 0, false)                # jumping over it
		elif not d_hit: _put(d, -7000, Stage.DECK_Y, -3600, 0)
		Sim.step(s, PackedByteArray(NONE))
		if Stage.coco_state(s) == 1:
			warn += 1
			if Stage.coco_which(s) != 0: warn = -999
		if hit_at < 0 and a[D.F_HP] < hp[0]:
			hit_at = s.stage_timer % Stage.COCO_EVERY
			a_state = a[D.F_STATE]
		if d[D.F_HP] < hp[3]: d_hit = true
	_check("the branch shakes for 2.5 s first (over deck N)", warn == Stage.COCO_DROP_AT - Stage.COCO_WARN_AT, "%d ticks" % warn)
	_check("the coconuts land on the one in the zone and knock them down", hit_at == Stage.COCO_HIT_AT and a_state in [D.S_LAUNCHED, D.S_DOWN] \
			and hp[0] - a[D.F_HP] > 0, "at %d, state %d" % [hit_at, a_state])
	_check("... and on one jumping over it", d_hit)
	_check("... but not one just outside it, or on another deck", b[D.F_HP] == hp[1] and c[D.F_HP] == hp[2])
	# the next cycle: deck L's zone
	var spl: Array = Stage.COCO_SPOTS[1]
	s.stage_timer = Stage.COCO_EVERY + Stage.COCO_WARN_AT - 5
	for p in 4: s.fighters[p][D.F_INVULN] = 0
	var hp2 := [a[D.F_HP], b[D.F_HP]]
	for k in Stage.COCO_HIT_AT - Stage.COCO_WARN_AT + 10:
		_put(a, sp[0], Stage.DECK_Y, sp[1], 0)            # in N's zone this time
		if b[D.F_HP] == hp2[1]: _put(b, spl[0], Stage.DECK_Y, spl[1], 0)
		_away(c); _put(d, 7200, Stage.DECK_Y, -2800, 0)
		Sim.step(s, PackedByteArray(NONE))
	_check("the next shower is over the next deck (L)", a[D.F_HP] == hp2[0] and b[D.F_HP] < hp2[1])
	var h := _canopy([0, 1, -1, -1], 1051)
	Sim.set_rules(h, 0, 0, 0, 0)
	h.stage_timer = Stage.COCO_WARN_AT - 5
	var any := false
	var hp0: int = h.fighters[0][D.F_HP]
	for k in 300:
		_put(h.fighters[0], sp[0], Stage.DECK_Y, sp[1], 0)
		Sim.step(h, PackedByteArray(NONE))
		if Stage.coco_state(h) != 0: any = true
	_check("hazards off: no coconuts", not any and h.fighters[0][D.F_HP] == hp0)

## A good CPU standing in the zone when the branch starts to shake gets out of it before the coconuts land (most of the
## time), without walking off the deck.
func _cpu_dodges_coconuts() -> void:
	var got_out := 0
	var fell := 0
	var tries := 8
	for k in tries:
		var s := _canopy([k % 4, (k + 1) % 4, -1, -1], 1060 + k)
		_no_stones(s)
		var bot := CpuBot.new(0, 90 + k)
		bot.level = 1.0
		var zi := k % 4
		var sp: Array = Stage.COCO_SPOTS[zi]
		_put(s.fighters[0], sp[0] + (k - 4) * 150, sp[2], sp[1] - 300, 0)
		_away(s.fighters[1])
		if zi == 3: _put(s.fighters[1], -7000, Stage.DECK_Y, -3600, 0)
		s.stage_timer = Stage.COCO_EVERY * zi + Stage.COCO_WARN_AT
		var hp: int = s.fighters[0][D.F_HP]
		for t in Stage.COCO_HIT_AT - Stage.COCO_WARN_AT + 5:
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
		if s.fighters[0][D.F_HP] == hp: got_out += 1
		if s.fighters[0][D.F_Y] < Stage.CANOPY_UP_Y: fell += 1
	_check("a CPU under the shaking branch gets out of the zone", got_out >= tries - 1 and fell <= 1, "%d of %d (%d fell off)" % [got_out, tries, fell])

## A CPU on the far deck whose foe is on deck N rides the zip line there now and then.
func _cpu_rides_zip() -> void:
	var rode := 0
	var tries := 8
	for k in tries:
		var s := _canopy([k % 6, (k + 3) % 6, -1, -1], 1070 + k)
		_no_stones(s)
		var bot := CpuBot.new(0, 300 + k)
		bot.level = 1.0
		_put(s.fighters[0], 5800 - k * 200, Stage.HIGH_Y, 6000, 2560)
		for t in 360:
			_put(s.fighters[1], -6800, Stage.DECK_Y, -6000, 0)
			Sim.step(s, PackedByteArray([bot.next_input(s), 0, 0, 0]))
			if s.fighters[0][D.F_STATE] == D.S_ZIP:
				rode += 1
				break
	_check("a CPU on the far deck with its foe on deck N rides the zip line now and then", rode >= 2, "%d of %d" % [rode, tries])

## Four CPUs; a bridge snapped and a rider put on the line just before the clone at 600: the same inputs give the same
## checksums, and the clone (a rider mid-line, a bridge down) stepped with the logged inputs stays in step.
func _determinism() -> void:
	var sums := []
	for run in 2:
		var s := Sim.new_match([0, 1, 2, 3], 1080, Stage.CANOPY_STAGE)
		Sim.set_rules(s, 0, 2, 1, 0)
		var bots := []
		for p in 4:
			var bt := CpuBot.new(p, 71 + p); bt.level = 0.8; bots.append(bt)
		var snap: SimState = null
		var snap_ok := false
		var log_in := []
		for t in 3000:
			if t == 590:
				Sim.hurt_obj(s, Stage.CANOPY_BRIDGES[1], 99, -1)
				_mount(s, 3)
			if t == 600:
				snap = s.clone()
				snap_ok = snap.fighters[3][D.F_STATE] == D.S_ZIP and Sim.obj_state(snap, Stage.CANOPY_BRIDGES[1]) == 1
			if t == 1700: Sim.hurt_obj(s, Stage.CANOPY_BRIDGES[0], 99, -1)
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			if t >= 600: log_in.append(inp)
			Sim.step(s, inp)
		if run == 0:
			for k in log_in.size():
				if k + 600 == 1700: Sim.hurt_obj(snap, Stage.CANOPY_BRIDGES[0], 99, -1)
				Sim.step(snap, log_in[k])
			_check("a clone with a rider mid-line and a bridge down, stepped with the same inputs, stays in step", snap_ok and snap.checksum() == s.checksum(),
					"rider and bridge at the clone: %s" % str(snap_ok))
		sums.append(s.checksum())
	_check("the same inputs give the same match", sums[0] == sums[1])

## Put seat p on the zip line near its top (as if it had grabbed it there).
func _mount(s: SimState, p: int) -> void:
	var f: PackedInt32Array = s.fighters[p]
	var e: Dictionary = Stage.LAYOUTS[Stage.PH_CANOPY]["objs"][Stage.CANOPY_ZIP]
	var L := Sim.obj_field(s, Stage.CANOPY_ZIP, D.O_A)
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	var q := Sim.zip_point(e, L, 600)
	_put(f, q[0], q[1] - int(def["hurt_height"]) - 200 - 100, q[2], 0, false)
	f[D.F_POLECD] = 0
	f[D.F_ITEM] = -1
	f[D.F_BUFFER] |= D.IN_ACTION
	Sim._try_zip(s, p, f, def)

## Four CPUs brawling in the canopy for two minutes: nobody leaves the arena or gets stuck inside anything, nobody stays
## down on the net long, and nobody is knocked out by a fall; the bridges snap, the mushrooms and the zip line get used.
func _cpu_brawl() -> void:
	var s := Sim.new_match([0, 1, 2, 3], 1099, Stage.CANOPY_STAGE)
	Sim.set_rules(s, 0, 2, 1, 0)
	var bots := []
	for p in 4:
		var bt := CpuBot.new(p, 51 + p); bt.level = 0.7; bots.append(bt)
	var ok := true
	var stuck := 0
	var on_net := [0, 0, 0, 0]
	var longest := 0
	var visits := 0
	var fall_ko := 0
	var snaps := 0
	var bounces := 0
	var rides := 0
	var bonked := 0
	var last_obj := {}
	var why := ""
	for t in 7200:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		var up0 := [s.gimmick[0], s.gimmick[1], s.gimmick[2], s.gimmick[3]]
		var hp0 := []
		for f in s.fighters: hp0.append(f[D.F_HP])
		Sim.step(s, inp)
		for i in Sim.obj_count(s):
			var lst := Sim.obj_last(s, i)
			if lst >= 0 and lst != last_obj.get(i, -1):
				last_obj[i] = lst
				var k := Sim.obj_kind(s, i)
				if k == D.OBJ_BRIDGE and Sim.obj_state(s, i) == 1: snaps += 1
				elif k == D.OBJ_PAD: bounces += 1
				elif k == D.OBJ_ZIP: rides += 1
		for p in 4:
			var f: PackedInt32Array = s.fighters[p]
			if absi(f[D.F_X]) > 8500 or absi(f[D.F_Z]) > 8500 or f[D.F_Y] < -100:
				ok = false; why = "P%d out at %d,%d,%d" % [p + 1, f[D.F_X], f[D.F_Y], f[D.F_Z]]
			if f[D.F_STATE] != D.S_KO and f[D.F_STATE] != D.S_ZIP and Stage.solid_at(s, f[D.F_X], f[D.F_Y], f[D.F_Z]) >= 0: stuck += 1
			if up0[p] == 1 and s.gimmick[p] == 0 and hp0[p] > 0 and f[D.F_HP] <= 0: fall_ko += 1   # (landed on the net this tick, and that was the end of them)
			if f[D.F_Y] < Stage.NET_Y and f[D.F_STATE] != D.S_KO:
				if on_net[p] == 0: visits += 1
				on_net[p] += 1
				longest = maxi(longest, on_net[p])
			else:
				on_net[p] = 0
			if s.stage_timer % Stage.COCO_EVERY == Stage.COCO_HIT_AT and f[D.F_HP] < hp0[p]: bonked += 1
	_check("CPUs brawl in the canopy without leaving it or sticking in anything", ok and stuck == 0, why if why != "" else "%d stuck ticks" % stuck)
	_check("nobody stays down on the net long, and no fall knocks anyone out", longest < 600 and fall_ko == 0,
			"%d trips to the net, longest %d ticks, %d fall KOs; %d bridges snapped, %d mushroom throws, %d zip rides, %d coconut hits" % [visits, longest, fall_ko, snaps, bounces, rides, bonked])
	_check("the bridges snap and the mushrooms get used in a CPU brawl", snaps >= 1 and bounces >= 1, "%d snaps, %d throws, %d rides" % [snaps, bounces, rides])
