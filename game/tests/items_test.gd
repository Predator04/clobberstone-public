extends SceneTree
## Headless checks for the items-and-economy gadgets: each new item's behaviour, shop-only gating, and that matches
## full of them stay deterministic and roll back cleanly. Prints ITEMS ALL PASS.
##   godot --headless --path . -s tests/items_test.gd

const NONE := [0, 0, 0, 0]

func _init():
	FighterDB.roster_file = "res://tests/sim_roster.json"   # index 0 = fast set, 1 = heavy set
	FighterDB.ensure_loaded()
	for d in FighterDB.defs: d["defense_q12"] = 4096
	Sim.input_yaw = 0
	var ok := true
	ok = _album_table() and ok
	ok = _gust_fan() and ok
	ok = _grapple() and ok
	ok = _cream_pie() and ok
	ok = _spring_boots() and ok
	ok = _magnet() and ok
	ok = _thunder_drum() and ok
	ok = _rocket_hammer() and ok
	ok = _cyclone_bomb() and ok
	ok = _storm_blade() and ok
	ok = _gating() and ok
	ok = _determinism_rollback() and ok
	print("ITEMS ALL PASS" if ok else "ITEMS SOME FAILED")
	quit(0 if ok else 1)

func _inp(p0: int, p1 := 0, p2 := 0, p3 := 0) -> PackedByteArray:
	return PackedByteArray([p0, p1, p2, p3])

func _steps(s: SimState, n: int, p0 := 0) -> void:
	for i in n: Sim.step(s, _inp(p0))

## A quiet arena (Clocktower, items off, hazards off): P1 at (-3000, -3000) facing +X, the others parked far off.
func _arena(seed: int, chars := [0, 1, -1, -1]) -> SimState:
	var s := Sim.new_match(chars, seed, 2)
	Sim.set_rules(s, 180, 0, 0)
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	var spots := [[-3000, -3000], [6000, 6000], [-6000, 6000], [6000, -6000]]
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		f[D.F_X] = spots[p][0]; f[D.F_Z] = spots[p][1]; f[D.F_Y] = 0
		f[D.F_FACE] = 1024 if p == 0 else 3072
		f[D.F_STATE] = D.S_IDLE; f[D.F_GROUNDED] = 1
	return s

func _arm(s: SimState, p: int, kind: int) -> int:
	var f: PackedInt32Array = s.fighters[p]
	var i := Sim._spawn_item(s, kind, f[D.F_X], f[D.F_Y], f[D.F_Z])
	s.items[i][D.I_STATE] = D.IS_HELD
	s.items[i][D.I_OWNER] = p
	if kind == Sim.IK_CYCLONEBOMB: s.items[i][D.I_TIMER] = Sim.BOMB_FUSE
	f[D.F_ITEM] = i
	return i

func _place(f: PackedInt32Array, x: int, z: int, face := 3072) -> void:
	f[D.F_X] = x; f[D.F_Z] = z; f[D.F_Y] = 0; f[D.F_FACE] = face
	f[D.F_STATE] = D.S_IDLE; f[D.F_GROUNDED] = 1; f[D.F_VX] = 0; f[D.F_VZ] = 0

func _count(s: SimState, kind: int, owner := -9) -> int:
	var n := 0
	for it in s.items:
		if it[D.I_KIND] == kind and it[D.I_STATE] != D.IS_NONE and (owner == -9 or it[D.I_OWNER] == owner): n += 1
	return n

## The album lists every findable kind once, names round-trip, the progression constants agree with the sim.
func _album_table() -> bool:
	var names := {}
	var kinds := {}
	for e in Sim.ALBUM:
		names[e[1]] = true
		kinds[e[0]] = true
	var unique: bool = names.size() == Sim.ALBUM.size() and kinds.size() == Sim.ALBUM.size()
	var trip := true
	for e in Sim.ALBUM:
		if Sim.item_kind(str(e[1])) != e[0] or Sim.item_name(e[0]) != e[1]: trip = false
	var gated := Progress.GATED_ITEMS.size() == Sim.GATED_ITEMS.size()
	for i in Sim.GATED_ITEMS.size():
		if Sim.item_name(Sim.GATED_ITEMS[i]) != Progress.GATED_ITEMS[i]: gated = false
	var need_all: int = Progress.challenge("album_all").get("need", -1)
	var need_mix: int = Progress.challenge("mix_all").get("need", -1)
	var counts: bool = need_all == Sim.ALBUM.size() and need_mix == Progress.RECIPES.size()
	var recipes_ok := true
	for r in Progress.RECIPES:
		if Sim.item_kind(str(r["a"])) == Sim.IK_NONE or Sim.item_kind(str(r["b"])) == Sim.IK_NONE or not Progress.GATED_ITEMS.has(r["out"]): recipes_ok = false
	var moves := true
	for m in ["fan", "hook", "drum", "rhammer"]:
		if not FighterDB.item_moves["move_index"].has(m): moves = false
	print("album table: unique=%s round_trip=%s gated_order=%s challenge_counts=%s recipes=%s moves=%s (%d kinds)" % [unique, trip, gated, counts, recipes_ok, moves, Sim.ALBUM.size()])
	return unique and trip and gated and counts and recipes_ok and moves

## Gust Fan: the gust shoves a foe a long way, doesn't touch the waver, drags a loose item along; one use per wave.
func _gust_fan() -> bool:
	var s := _arena(501)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	_place(b, -1000, -3000)
	var food := Sim._spawn_item(s, Sim.IK_FOOD, -1800, 0, -2700)
	var fan := _arm(s, 0, Sim.IK_GUSTFAN)
	var hp := b[D.F_HP]
	var x0 := b[D.F_X]
	var fx0: int = s.items[food][D.I_X]
	Sim.step(s, _inp(D.IN_ATTACK))
	var gust := false
	for i in 50:
		Sim.step(s, _inp(0))
		if _count(s, Sim.IK_GUST, 0) > 0: gust = true
	var shoved: bool = b[D.F_X] - x0 > 1500 and hp - b[D.F_HP] > 0 and hp - b[D.F_HP] <= Sim.GUST_DMG
	var item_blown: bool = s.items[food][D.I_X] - fx0 > 500
	var used: bool = s.items[fan][D.I_USES] == Sim.FAN_USES - 1 and a[D.F_ITEM] == fan
	var spared: bool = a[D.F_HP] == int(FighterDB.defs[0]["hp"])
	print("gust fan: gust=%s shoved=%s (%d mm, -%d) item_blown=%s used=%s waver_spared=%s" % [gust, shoved, b[D.F_X] - x0, hp - b[D.F_HP], item_blown, used, spared])
	return gust and shoved and item_blown and used and spared

## Grapple Hook: a foe 7 m away is hooked, hurt and reeled in to arm's length.
func _grapple() -> bool:
	var s := _arena(502)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	_place(b, 4000, -3000)
	var g := _arm(s, 0, Sim.IK_GRAPPLE)
	var hp := b[D.F_HP]
	Sim.step(s, _inp(D.IN_ATTACK))
	var reeling := false
	var stunned_all_way := true
	for i in 80:
		Sim.step(s, _inp(0))
		for it in s.items:
			if it[D.I_KIND] == Sim.IK_HOOK and it[D.I_STATE] != D.IS_NONE and it[D.I_HP] == 2:
				reeling = true
				if b[D.F_STATE] != D.S_HITSTUN: stunned_all_way = false
	var d := absi(b[D.F_X] - a[D.F_X])
	var pulled: bool = d < 1600
	var hurt: bool = hp - b[D.F_HP] == Sim.HOOK_DMG
	var used: bool = s.items[g][D.I_USES] == Sim.HOOK_USES - 1
	var gone: bool = _count(s, Sim.IK_HOOK) == 0
	print("grapple: reeling=%s pulled=%s (%d mm apart) stunned=%s hurt=%s used=%s hook_gone=%s" % [reeling, pulled, d, stunned_all_way, hurt, used, gone])
	return reeling and pulled and stunned_all_way and hurt and used and gone

## Cream Pie: a thrown pie staggers and creams the foe: slower running, no lock-on; a miss splats on the floor.
func _cream_pie() -> bool:
	var s := _arena(503)
	var b: PackedInt32Array = s.fighters[1]
	_place(b, 0, -3000)
	_arm(s, 0, Sim.IK_PIE)
	var hp := b[D.F_HP]
	Sim.step(s, _inp(D.IN_ATTACK))
	var staggered := false
	for i in 40:
		Sim.step(s, _inp(0))
		if b[D.F_STATE] == D.S_HITSTUN: staggered = true
	var creamed: bool = b[D.F_BUFF] == 7 and b[D.F_BUFFT] > Sim.PIE_TICKS - 60
	var hurt: bool = hp - b[D.F_HP] == int(Sim.THROWN[Sim.IK_PIE][3])
	_steps(s, 30)
	_place(b, 0, -3000, 1024)
	for i in 20: Sim.step(s, _inp(0, D.IN_RIGHT))
	var slow: bool = absi(b[D.F_VX]) < int(FighterDB.defs[1]["run_speed"]) and absi(b[D.F_VX]) > 0
	# blinded: an attack doesn't turn toward a foe beside it
	var a: PackedInt32Array = s.fighters[0]
	_place(a, 0, -1900, 0)
	_place(b, 0, -3000, 1024)   # facing +X, P1 is right behind-ish (at +Z)
	Sim._auto_aim(s, 1, b)
	var no_lock: bool = b[D.F_FACE] == 1024
	# a pie that hits nobody splats
	var s2 := _arena(504)
	var pie2 := _arm(s2, 0, Sim.IK_PIE)
	Sim.step(s2, _inp(D.IN_ACTION))
	_steps(s2, 90)
	var splat: bool = s2.items[pie2][D.I_STATE] == D.IS_NONE
	print("cream pie: staggered=%s creamed=%s hurt=%s slow=%s no_lock=%s miss_splats=%s" % [staggered, creamed, hurt, slow, no_lock, splat])
	return staggered and creamed and hurt and slow and no_lock and splat

## Spring Boots: picked up like a charm; jumps go clearly higher.
func _spring_boots() -> bool:
	var tops := []
	for boots in [false, true]:
		var s := _arena(505)
		var a: PackedInt32Array = s.fighters[0]
		if boots:
			var bi := Sim._spawn_item(s, Sim.IK_SPRINGBOOTS, a[D.F_X] + 300, 0, a[D.F_Z])
			Sim.step(s, _inp(D.IN_ACTION))
			_steps(s, 5)
			if a[D.F_BUFF] != 5 or s.items[bi][D.I_STATE] != D.IS_NONE: tops.append(-1)
		Sim.step(s, _inp(D.IN_JUMP))
		var top := 0
		for i in 90:
			Sim.step(s, _inp(0))
			top = maxi(top, a[D.F_Y])
		tops.append(top)
	var ok: bool = tops.size() == 2 and tops[0] > 0 and tops[1] > tops[0] * 3 / 2
	print("spring boots: normal top %d, with boots %d -> %s" % [tops[0], tops[tops.size() - 1], ok])
	return ok

## Magnet: picked up like a charm; a free stone and a loose item 4-5 m away drift in toward you.
func _magnet() -> bool:
	var s := _arena(506)
	var a: PackedInt32Array = s.fighters[0]
	var mi := Sim._spawn_item(s, Sim.IK_MAGNET, a[D.F_X] + 300, 0, a[D.F_Z])
	Sim.step(s, _inp(D.IN_ACTION))
	var got: bool = a[D.F_BUFF] == 6 and s.items[mi][D.I_STATE] == D.IS_NONE
	var st: PackedInt32Array = s.stones[0]
	st[D.G_STATE] = D.GS_FREE; st[D.G_X] = a[D.F_X] + 4500; st[D.G_Y] = 0; st[D.G_Z] = a[D.F_Z]; st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0
	var sw := Sim._spawn_item(s, Sim.IK_SWORD, a[D.F_X], 0, a[D.F_Z] + 4000)
	var d0 := 4500
	_steps(s, 40)
	var sd: int = absi(st[D.G_X] - a[D.F_X]) if st[D.G_STATE] == D.GS_FREE else 0
	var stone_in: bool = sd < d0 - 1500 or st[D.G_STATE] == D.GS_HELD
	var item_in: bool = absi(s.items[sw][D.I_Z] - a[D.F_Z]) < 4000 - 1500
	_steps(s, Sim.MAGNET_TICKS)
	var wore_off: bool = a[D.F_BUFF] == 0
	print("magnet: got=%s stone_drifts=%s (%d mm) item_drifts=%s wore_off=%s" % [got, stone_in, sd, item_in, wore_off])
	return got and stone_in and item_in and wore_off

## Thunder Drum: one beat stuns every foe close by (not one far off), and costs a use.
func _thunder_drum() -> bool:
	var s := _arena(507, [0, 1, 0, 1])
	var a: PackedInt32Array = s.fighters[0]
	_place(s.fighters[1], -1000, -3000)
	_place(s.fighters[2], -3000, -800)
	_place(s.fighters[3], 3000, -3000)
	var dr := _arm(s, 0, Sim.IK_DRUM)
	var hp := [s.fighters[1][D.F_HP], s.fighters[2][D.F_HP], s.fighters[3][D.F_HP]]
	Sim.step(s, _inp(D.IN_ATTACK))
	var st := [false, false, false]
	for i in 20:
		Sim.step(s, _inp(0))
		for k in 3:
			if s.fighters[k + 1][D.F_STATE] == D.S_HITSTUN: st[k] = true
	var near_hit: bool = st[0] and st[1] and hp[0] - s.fighters[1][D.F_HP] == Sim.DRUM_DMG and hp[1] - s.fighters[2][D.F_HP] == Sim.DRUM_DMG
	var far_spared: bool = not st[2] and s.fighters[3][D.F_HP] == hp[2]
	var used: bool = s.items[dr][D.I_USES] == Sim.DRUM_USES - 1
	var long_stun: bool = s.fighters[1][D.F_HITSTUN] > 15
	print("thunder drum: near_stunned=%s far_spared=%s used=%s long_stun=%s" % [near_hit, far_spared, used, long_stun])
	return near_hit and far_spared and used and long_stun

## Rocket Hammer: the charge carries P1 ~3 m and launches the foe at the end of it.
func _rocket_hammer() -> bool:
	var s := _arena(508)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	_place(b, -300, -3000)
	var rh := _arm(s, 0, Sim.IK_ROCKETHAMMER)
	var x0 := a[D.F_X]
	var hp := b[D.F_HP]
	Sim.step(s, _inp(D.IN_ATTACK))
	var launched := false
	for i in 50:
		Sim.step(s, _inp(0))
		if b[D.F_STATE] == D.S_LAUNCHED: launched = true
	var charged: bool = a[D.F_X] - x0 > 1500
	var hurt: bool = hp - b[D.F_HP] >= 100
	var used: bool = s.items[rh][D.I_USES] == Sim.RHAMMER_USES - 1
	print("rocket hammer: charged=%s (%d mm) launched=%s hurt=%s (-%d) used=%s" % [charged, a[D.F_X] - x0, launched, hurt, hp - b[D.F_HP], used])
	return charged and launched and hurt and used

## Cyclone Bomb: thrown, it bursts into a whirlwind that drags a foe standing beside it in, then blows up.
func _cyclone_bomb() -> bool:
	var s := _arena(509, [0, 1, 0, -1])
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var c: PackedInt32Array = s.fighters[2]
	_place(b, 3000, -6500)   # off to the side: the toss goes straight on and lands on the floor
	_place(c, 1500, -1000)
	var cb := _arm(s, 0, Sim.IK_CYCLONEBOMB)
	a[D.F_FACE] = 1024
	Sim.step(s, _inp(D.IN_ACTION))   # Action: thrown straight ahead
	var whirl_at := -1
	var cx := 0
	var cz := 0
	for i in 120:
		Sim.step(s, _inp(0))
		if s.items[cb][D.I_KIND] == Sim.IK_CYCLONEBOMB and s.items[cb][D.I_USES] == Sim.CYCLONE_MARK and whirl_at < 0:
			whirl_at = i
			cx = s.items[cb][D.I_X]; cz = s.items[cb][D.I_Z]
			_place(c, cx + 3000, cz)
			_place(a, cx - 2500, cz, 1024)
		if whirl_at >= 0 and i == whirl_at + Sim.CYCLONE_TICKS - 3: break
	var dragged: bool = whirl_at >= 0 and absi(c[D.F_X] - cx) < 3000 - 1500
	var owner_stays: bool = absi(a[D.F_X] - (cx - 2500)) < 100
	var hp := c[D.F_HP]
	var boom := false
	for i in 20:
		Sim.step(s, _inp(0))
		if _count(s, Sim.IK_EXPLOSION) > 0: boom = true
	var hurt: bool = c[D.F_HP] < hp
	print("cyclone bomb: whirled=%s dragged=%s (%d mm from the eye) thrower_not_dragged=%s boom=%s hurt=%s" % [whirl_at >= 0, dragged, absi(c[D.F_X] - cx), owner_stays, boom, hurt])
	return whirl_at >= 0 and dragged and owner_stays and boom and hurt

## Storm Blade: the three-slash chain; slashes stun longer than a plain sword's and the third throws bolts.
func _storm_blade() -> bool:
	var stuns := []
	var dealt := []
	for storm in [false, true]:
		var s := _arena(510)
		var b: PackedInt32Array = s.fighters[1]
		_place(b, -1900, -3000, 3072)
		_arm(s, 0, Sim.IK_STORMBLADE if storm else Sim.IK_SWORD)
		Sim.step(s, _inp(D.IN_ATTACK))
		var first := -1
		for i in 60:
			Sim.step(s, _inp(D.IN_ATTACK if i % 9 == 7 else 0))   # (a press each time the last slash has landed)
			if first < 0 and b[D.F_STATE] == D.S_HITSTUN: first = b[D.F_HITSTUN]
		stuns.append(first)
		dealt.append(int(FighterDB.defs[1]["hp"]) - b[D.F_HP])
	var longer: bool = stuns[0] > 0 and stuns[1] > stuns[0]
	var zapped: bool = dealt[1] > dealt[0]   # the third slash's bolts land too
	# the bolts on their own: a fan of STORM_BOLTS ahead, owned by the swinger
	var s2 := _arena(514)
	_arm(s2, 0, Sim.IK_STORMBLADE)
	Sim._storm_bolts(s2, 0, s2.fighters[0])
	var bolts := _count(s2, Sim.IK_BOLT, 0)
	print("storm blade: hitstun sword %d / storm %d -> %s, chain damage %d / %d, bolts %d" % [stuns[0], stuns[1], longer, dealt[0], dealt[1], bolts])
	return longer and zapped and bolts == Sim.STORM_BOLTS

## Shop-only / mixed kinds never come out of chests until allowed; once allowed they do; clone and checksum carry
## the mask.
func _gating() -> bool:
	var seen := {}
	for allowed in [0, Sim.EXTRA_ITEMS_ALL]:
		var s := _arena(511)
		Sim.set_extra_items(s, allowed)
		var got := {}
		for k in 600:
			var ci := Sim._spawn_item(s, Sim.IK_CHEST, 0, 0, 0)
			Sim._open_chest(s, ci)
			for it in s.items:
				if it[D.I_STATE] != D.IS_NONE and it[D.I_KIND] != Sim.IK_CHEST:
					got[it[D.I_KIND]] = true
					it[D.I_STATE] = D.IS_NONE
		seen[allowed] = got
	var none_when_off := true
	var all_when_on := true
	for k in Sim.GATED_ITEMS:
		if (seen[0] as Dictionary).has(k): none_when_off = false
		if not (seen[Sim.EXTRA_ITEMS_ALL] as Dictionary).has(k): all_when_on = false
	var new_spawn := true
	for k in [Sim.IK_GUSTFAN, Sim.IK_GRAPPLE, Sim.IK_PIE, Sim.IK_SPRINGBOOTS]:
		if not (seen[0] as Dictionary).has(k): new_spawn = false
	var s2 := _arena(512)
	Sim.set_extra_items(s2, 5)
	var c2 := s2.clone()
	var carried: bool = c2.extra_items == 5 and c2.checksum() == s2.checksum()
	c2.extra_items = 0
	var hashed: bool = c2.checksum() != s2.checksum()
	# the item switch still rules: Blades off means no Rocket Hammer / Storm Blade even when owned
	var s3 := _arena(513)
	Sim.set_extra_items(s3, Sim.EXTRA_ITEMS_ALL)
	s3.item_mask = Sim.ITEM_MASK_ALL & ~1
	var switch_ok: bool = not Sim.item_allowed(s3, Sim.IK_ROCKETHAMMER) and Sim.item_allowed(s3, Sim.IK_MAGNET)
	print("gating: none_when_off=%s all_when_on=%s new_kinds_spawn=%s clone_carries=%s checksum_has_it=%s item_switch=%s" % [none_when_off, all_when_on, new_spawn, carried, hashed, switch_ok])
	return none_when_off and all_when_on and new_spawn and carried and hashed and switch_ok

## A four-player brawl with every gadget lying about (and many timed items), random inputs: two runs agree, a
## different seed differs, and rewinding to a snapshot and replaying gives the same result.
func _brawl(seed: int, ticks: int, snap_at := -1) -> Array:
	var s := Sim.new_match([0, 1, 0, 1], seed, 0)
	Sim.set_rules(s, 180, 3, 1)
	Sim.set_extra_items(s, Sim.EXTRA_ITEMS_ALL)
	var gad := [Sim.IK_GUSTFAN, Sim.IK_GRAPPLE, Sim.IK_PIE, Sim.IK_SPRINGBOOTS, Sim.IK_MAGNET, Sim.IK_DRUM, Sim.IK_ROCKETHAMMER, Sim.IK_CYCLONEBOMB, Sim.IK_STORMBLADE]
	for k in gad.size():
		Sim._spawn_item(s, gad[k], -4000 + (k % 3) * 4000, 0, -4000 + (k / 3) * 4000)
	for p in 4:   # everyone starts holding one too
		var f: PackedInt32Array = s.fighters[p]
		var i := Sim._spawn_item(s, [Sim.IK_GUSTFAN, Sim.IK_GRAPPLE, Sim.IK_DRUM, Sim.IK_STORMBLADE][p], f[D.F_X], 0, f[D.F_Z])
		s.items[i][D.I_STATE] = D.IS_HELD; s.items[i][D.I_OWNER] = p; f[D.F_ITEM] = i
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var log: Array = []
	var snap: SimState = null
	var used := {}
	for t in ticks:
		if t == snap_at: snap = s.clone()
		var b := PackedByteArray()
		b.resize(4)
		for p in 4: b[p] = rng.randi() & 0xFF if rng.randf() < 0.35 else 0
		log.append(b)
		Sim.step(s, b)
		for it in s.items:
			if it[D.I_STATE] != D.IS_NONE: used[it[D.I_KIND]] = true
	return [s.checksum(), snap, log, used]

func _determinism_rollback() -> bool:
	var a := _brawl(4242, 2400)
	var b := _brawl(4242, 2400)
	var c := _brawl(777, 2400)
	var same: bool = a[0] == b[0] and a[0] != c[0]
	var r := _brawl(99, 900, 400)
	var snap: SimState = r[1]
	var re := snap.clone()
	for t in range(400, 900): Sim.step(re, r[2][t])
	var rolled: bool = re.checksum() == r[0]
	var used: Dictionary = a[3]
	var effects: bool = used.has(Sim.IK_GUST) or used.has(Sim.IK_HOOK)
	print("brawl: deterministic=%s rollback=%s gadget_effects_seen=%s" % [same, rolled, effects])
	return same and rolled and effects
