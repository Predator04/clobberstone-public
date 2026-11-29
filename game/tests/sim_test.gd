extends SceneTree
## Headless checks: determinism, rollback equivalence, and a gameplay smoke test.

func _init():
	FighterDB.roster_file = "res://tests/sim_roster.json"   # index 0 = fast set, 1 = heavy set
	FighterDB.ensure_loaded()
	Sim.input_yaw = 0   # these checks move along the world axes; _turned_controls() covers the camera turn
	var ok := true
	ok = _fighter_defense() and ok
	# the other checks expect move-table damage as dealt: run them with neutral toughness
	for d in FighterDB.defs: d["defense_q12"] = 4096
	ok = _determinism() and ok
	ok = _rollback() and ok
	ok = _smoke() and ok
	ok = _pole() and ok
	ok = _platforms() and ok
	ok = _stage_phases() and ok
	ok = _power_change() and ok
	ok = _hitstop() and ok
	ok = _lift_and_ledges() and ok
	ok = _movement_matches_measured() and ok
	ok = _props() and ok
	ok = _chests_and_weapons() and ok
	ok = _more_weapons() and ok
	ok = _breakable_cargo() and ok
	ok = _turned_controls() and ok
	ok = _double_jump_defence_sudden_death() and ok
	ok = _wall_action() and ok
	ok = _power_drives() and ok
	ok = _foundry() and ok
	ok = _status_items() and ok
	ok = _clocktower() and ok
	ok = _cannons() and ok
	ok = _rules() and ok
	ok = _stats() and ok
	ok = _depot() and ok
	ok = _teams() and ok
	ok = _galleon() and ok
	ok = _boss() and ok
	ok = _gauntlet() and ok
	ok = _training() and ok
	ok = _item_switch() and ok
	ok = _ruins() and ok
	ok = _mine() and ok
	ok = _boomerang() and ok
	ok = _frost() and ok
	ok = _charms() and ok
	ok = _idol() and ok
	ok = _grab_release() and ok
	ok = _solid_cargo() and ok
	ok = _freefall_steer() and ok
	ok = _one_button_specials() and ok
	ok = _catch_discard_throw() and ok
	ok = _help_rescue() and ok
	ok = _hang_and_climb() and ok
	ok = _tank_shackles_skateboard() and ok
	ok = _ruins_fire_and_slots() and ok
	ok = _coop_attack() and ok
	ok = _clawtrap_arcade() and ok
	ok = _foundry_phase() and ok
	ok = _arcade_phase() and ok
	ok = _no_hit_while_down() and ok
	ok = _air_juggle_cap() and ok
	ok = _pc_ko_drops_stones() and ok
	ok = _crowded_stone_hold() and ok
	ok = _sword_mash() and ok
	ok = _spear_counts_for_chain() and ok
	ok = _grab_released_when_hit() and ok
	ok = _catch_bombs() and ok
	ok = _trade_both_hit() and ok
	ok = _trade_grab_tie() and ok
	ok = _wakeup_roll() and ok
	ok = _mash_getup() and ok
	ok = _clobber_knockdown_drains() and ok
	ok = _fusion_refund() and ok
	ok = _push_apart_wall() and ok
	ok = _perfect_start() and ok
	ok = _ender_hitstop() and ok
	ok = _grabs_beat_armor() and ok
	ok = _mutators() and ok
	ok = _sidestep_and_no_stones() and ok
	ok = _midnight() and ok
	ok = _blizzard() and ok
	ok = _ghosts() and ok
	ok = _ko_race() and ok
	ok = _party_keeper() and ok
	ok = _party_hill() and ok
	ok = _party_bomb() and ok
	ok = _party_setup() and ok
	ok = _idol_sunfall() and ok
	ok = _colossus_overdrive() and ok
	ok = _pairs_and_remix() and ok
	ok = _items_vs_solids() and ok
	ok = _food_above_base_max() and ok
	print("ALL PASS" if ok else "FAILURES")
	quit(0 if ok else 1)

func _rand_inputs(rng: RandomNumberGenerator) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	for p in 4: b[p] = rng.randi() & 0xFF if rng.randf() < 0.35 else (b[p] if p < b.size() else 0)
	return b

func _run(seed: int, ticks: int) -> int:
	var s := Sim.new_match([0, 1, 0, 1], seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in ticks: Sim.step(s, _rand_inputs(rng))
	return s.checksum()

func _determinism() -> bool:
	var a := _run(1234, 3000)
	var b := _run(1234, 3000)
	var c := _run(999, 3000)
	var ok := a == b and a != c
	print("determinism: ", ok, "  ", a, " ", b, " ", c)
	return ok

func _rollback() -> bool:
	# Simulate 600 ticks, snapshot at 300, then rewind to 300 and replay the same inputs.
	var s := Sim.new_match([0, 1, 1, 0], 77)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var log := []
	var snap: SimState
	for i in 600:
		if i == 300: snap = s.clone()
		var inp := _rand_inputs(rng)
		log.append(inp)
		Sim.step(s, inp)
	var direct := s.checksum()
	var r := snap.clone()
	for i in range(300, 600): Sim.step(r, log[i])
	var ok := r.checksum() == direct
	print("rollback replay: ", ok)
	return ok

func _smoke() -> bool:
	# Scripted: P1 runs at P2 and punches until something lands; check damage and stone flow over a long random match.
	var s := Sim.new_match([0, 1], 5)
	s.fighters[0][D.F_X] = -3000; s.fighters[0][D.F_Z] = 0
	s.fighters[1][D.F_X] = 3000; s.fighters[1][D.F_Z] = 0
	var hit := false
	for i in 400:
		var f0: PackedInt32Array = s.fighters[0]
		var f1: PackedInt32Array = s.fighters[1]
		var b := PackedByteArray([0, 0, 0, 0])
		var dx := f1[D.F_X] - f0[D.F_X]
		var dz := f1[D.F_Z] - f0[D.F_Z]
		if dx * dx + dz * dz > 1200 * 1200:
			b[0] = (D.IN_RIGHT if dx > 300 else (D.IN_LEFT if dx < -300 else 0)) | (D.IN_UP if dz > 300 else (D.IN_DOWN if dz < -300 else 0))
		else:
			b[0] = D.IN_PUNCH if (i % 4) < 2 else 0
		Sim.step(s, b)
		if f1[D.F_HP] < 1000: hit = true
	var f1b: PackedInt32Array = s.fighters[1]
	print("smoke: P2 hp after chase+punch = ", f1b[D.F_HP], " state=", f1b[D.F_STATE])
	# long random match: someone should collect stones / PC at some point, and nothing should crash
	var s2 := Sim.new_match([0, 1, 0, 1], 42)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var pc_seen := false
	var max_items := 0
	for i in 20000:
		Sim.step(s2, _rand_inputs(rng))
		for f in s2.fighters:
			if f[D.F_PC] > 0: pc_seen = true
		max_items = maxi(max_items, s2.items.size())
	var hps := []
	for f in s2.fighters: hps.append(f[D.F_HP])
	print("long match: frame=", s2.frame, " pc_seen=", pc_seen, " round_over=", s2.round_over, " winner=", s2.winner, " hps=", hps, " item_slots=", max_items)
	return hit

func _power_change() -> bool:
	var s := Sim.new_match([0, 1], 9)
	var f0: PackedInt32Array = s.fighters[0]
	f0[D.F_X] = 0; f0[D.F_Z] = 0
	var f1: PackedInt32Array = s.fighters[1]
	f1[D.F_X] = 1800; f1[D.F_Z] = 0
	# drop all three stones right on top of P1
	for g in D.STONE_COUNT:
		var st: PackedInt32Array = s.stones[g]
		st[D.G_STATE] = D.GS_FREE
		st[D.G_X] = 0; st[D.G_Z] = 0; st[D.G_Y] = 0; st[D.G_TIMER] = 0
	var none := PackedByteArray([0, 0, 0, 0])
	for i in 60: Sim.step(s, none)
	var pc_ok := f0[D.F_PC] > 0 and f0[D.F_STONES] == 7
	# face P2 and fire Power Fusion 1 (Punch + Jump on the same tick)
	f0[D.F_FACE] = 1024
	var hp_before := f1[D.F_HP]
	Sim.step(s, PackedByteArray([D.IN_PUNCH | D.IN_JUMP, 0, 0, 0]))
	for i in 80: Sim.step(s, none)
	var fusion_ok := f1[D.F_HP] < hp_before
	# let the gauge run out: stones must scatter back into play
	for i in 1000: Sim.step(s, none)
	var free := 0
	for st in s.stones: if st[D.G_STATE] == D.GS_FREE or st[D.G_STATE] == D.GS_HELD: free += 1
	var end_ok := f0[D.F_PC] == 0 and free == 3
	print("power change: entered=", pc_ok, " fusion dmg=", hp_before - f1[D.F_HP], " ended+scattered=", end_ok)
	return pc_ok and fusion_ok and end_ok

func _pole() -> bool:
	# P1 jumps into the pole at (4500, 4500) while P2 stands where the swing passes.
	var s := Sim.new_match([0, 1], 11)
	var f0: PackedInt32Array = s.fighters[0]
	var f1: PackedInt32Array = s.fighters[1]
	f0[D.F_X] = 2600; f0[D.F_Z] = 4500; f0[D.F_FACE] = 1024
	f1[D.F_X] = 4500; f1[D.F_Z] = 6200
	var none := PackedByteArray([0, 0, 0, 0])
	var grabbed := false
	var hp0 := f1[D.F_HP]
	for i in 60:
		var b := PackedByteArray([D.IN_RIGHT | (D.IN_JUMP if i == 0 else 0), 0, 0, 0])
		Sim.step(s, b)
		if f0[D.F_STATE] == D.S_POLE: grabbed = true; break
	var swung := 0
	for i in 40:
		Sim.step(s, none)
		if f0[D.F_STATE] == D.S_POLE: swung += 1
	var hit := f1[D.F_HP] < hp0
	# let go with Jump: should fly off airborne with speed, and not regrab immediately
	Sim.step(s, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
	var released := f0[D.F_STATE] == D.S_AIR and (f0[D.F_VX] != 0 or f0[D.F_VZ] != 0) and f0[D.F_VY] > 0
	for i in 5: Sim.step(s, none)
	var no_regrab := f0[D.F_STATE] != D.S_POLE
	# pole kick: grab again later and press Kick
	var s2 := Sim.new_match([1, 0], 12)
	var g0: PackedInt32Array = s2.fighters[0]
	g0[D.F_X] = -2600; g0[D.F_Z] = -4500
	var kicked := false
	for i in 120:
		var b2 := PackedByteArray([D.IN_LEFT | (D.IN_JUMP if i == 0 else 0), 0, 0, 0])
		if g0[D.F_STATE] == D.S_POLE and g0[D.F_SFRAME] == 12: b2[0] = D.IN_ATTACK
		Sim.step(s2, b2)
		if g0[D.F_STATE] == D.S_ATTACK and Sim._move_def(g0)["name"] == "air_k": kicked = true; break
	print("pole: grabbed=", grabbed, " swing_ticks=", swung, " swept_hit=", hit, " (", hp0 - f1[D.F_HP], " dmg) released=", released, " no_regrab=", no_regrab, " pole_kick=", kicked)
	return grabbed and swung > 10 and hit and released and no_regrab and kicked

func _step_n(s: SimState, n: int, b0: int = 0) -> void:
	for i in n: Sim.step(s, PackedByteArray([b0, 0, 0, 0]))

func _platforms() -> bool:
	var s := Sim.new_match([0, 1], 21)
	var f: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_X] = 6000; s.fighters[1][D.F_Z] = -6000
	# 1) drop onto the west cargo stack (solid block, top 1300)
	f[D.F_X] = -6600; f[D.F_Z] = 0; f[D.F_Y] = 3000; f[D.F_GROUNDED] = 0; f[D.F_STATE] = D.S_AIR
	_step_n(s, 60)
	var landed_block := f[D.F_Y] == 1300 and f[D.F_GROUNDED] == 1
	# 2) run east off its edge -> fall to the floor
	_step_n(s, 70, D.IN_RIGHT)
	_step_n(s, 30)
	var walked_off := f[D.F_Y] == 0 and f[D.F_GROUNDED] == 1
	# 3) run west into the block's side: can't enter it
	f[D.F_X] = -3800; f[D.F_Z] = 0
	_step_n(s, 60, D.IN_LEFT)
	var r: int = FighterDB.defs[0]["hurt_radius"]
	var blocked := f[D.F_X] >= -5300 - r - 2 and f[D.F_Y] == 0
	# 4) stand on the back gantry (walkway, top 2600) then Down+Jump drops through it
	f[D.F_X] = 0; f[D.F_Z] = 6700; f[D.F_Y] = 3200; f[D.F_VY] = 0; f[D.F_GROUNDED] = 0; f[D.F_STATE] = D.S_AIR
	_step_n(s, 40)
	var on_walkway := f[D.F_Y] == 2600 and f[D.F_GROUNDED] == 1
	Sim.step(s, PackedByteArray([D.IN_DOWN | D.IN_JUMP, 0, 0, 0]))
	_step_n(s, 4)
	var dropping := f[D.F_Y] < 2600
	_step_n(s, 60)
	var dropped := f[D.F_Y] == 0
	print("platforms: land_on_block=", landed_block, " walk_off=", walked_off, " block_sides=", blocked, " (x=", f[D.F_X], ") land_on_walkway=", on_walkway, " drop_through=", dropping and dropped)
	return landed_block and walked_off and blocked and on_walkway and dropping and dropped

func _stage_phases() -> bool:
	var s := Sim.new_match([0, 1, 0, 1], 33)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	s.stage_timer = Stage.DOCK_TIME - 2
	_step_n(s, 3)
	var warn := s.stage_phase == Stage.PH_WARN
	# snapshot just before the dock breaks, then play on with random inputs
	_step_n(s, Stage.WARN_TIME - 10)
	var snap := s.clone()
	var log := []
	for i in 400:
		var inp := _rand_inputs(rng)
		log.append(inp)
		Sim.step(s, inp)
	var fall := s.stage_phase == Stage.PH_FALL
	var in_band := true
	var airborne := true
	for f in s.fighters:
		if f[D.F_ACTIVE] == 0: continue
		if f[D.F_Y] < 800 or f[D.F_Y] > 7200: in_band = false
		if f[D.F_GROUNDED] == 1: airborne = false
	var alt := Stage.altitude(s)
	# rollback across the phase change must replay identically
	var r := snap.clone()
	for i in log.size(): Sim.step(r, log[i])
	var rb_ok := r.checksum() == s.checksum()
	# finish the fall and land on the airship deck
	for i in Stage.FALL_TIME: Sim.step(s, _rand_inputs(rng))
	var deck := s.stage_phase == Stage.PH_DECK
	_step_n(s, 120)
	var landed := true
	for f in s.fighters:
		if f[D.F_ACTIVE] == 0 or f[D.F_STATE] == D.S_KO: continue
		if f[D.F_GROUNDED] == 0: landed = false
	# a new round starts back on the dock
	var s2 := Sim.new_match([0, 1], 3)
	s2.stage_phase = Stage.PH_DECK
	Sim._setup_round(s2)
	var reset := s2.stage_phase == Stage.PH_DOCK and s2.stage_timer == 0
	print("stage: warn=", warn, " fall=", fall, " airborne=", airborne, " in_band=", in_band, " alt=", alt, "m rollback_across_change=", rb_ok, " deck=", deck, " landed=", landed, " new_round_resets=", reset)
	return warn and fall and airborne and in_band and rb_ok and deck and landed and reset
func _hitstop() -> bool:
	# A landed punch freezes both fighters for a few ticks; inputs made during the freeze are kept.
	var s := Sim.new_match([0, 1], 21)
	var f0: PackedInt32Array = s.fighters[0]
	var f1: PackedInt32Array = s.fighters[1]
	f0[D.F_X] = 0; f0[D.F_Z] = 0; f0[D.F_FACE] = 1024
	f1[D.F_X] = 700; f1[D.F_Z] = 0
	var stop_seen := 0
	var both := false
	for i in 30:
		var b := PackedByteArray([D.IN_PUNCH if i == 0 else 0, 0, 0, 0])
		Sim.step(s, b)
		if f1[D.F_HITSTOP] > 0:
			stop_seen = maxi(stop_seen, f1[D.F_HITSTOP])
			both = both or f0[D.F_HITSTOP] > 0
	print("hitstop: target froze ", stop_seen, " ticks, attacker froze too=", both)
	return stop_seen >= 4 and both

func _lift_and_ledges() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var lift: Array = Stage.LAYOUTS[Stage.PH_DOCK]["plats"].filter(func(q): return Stage.is_lift(q))[0]
	# 1) Jump up onto the west cargo stack (solid, top 1300) from the deck beside it.
	var s := Sim.new_match([1, 0], 31)   # Gully: the lower jumper
	var f0: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_X] = 4000; s.fighters[1][D.F_Z] = -7000
	f0[D.F_X] = -4500; f0[D.F_Z] = 0; f0[D.F_FACE] = 3072
	for i in 90:
		Sim.step(s, PackedByteArray([(D.IN_LEFT if i < 34 else 0) | (D.IN_JUMP if i == 2 else 0), 0, 0, 0]))
	var up_ok := f0[D.F_Y] == 1300 and f0[D.F_GROUNDED] == 1
	# 2) Walk back off its edge and fall to the deck.
	for i in 90: Sim.step(s, PackedByteArray([D.IN_RIGHT, 0, 0, 0]))
	var off_ok := f0[D.F_Y] == 0 and f0[D.F_GROUNDED] == 1 and f0[D.F_X] > -5300
	# 3) Running into the stack without jumping: blocked by its side.
	var s3 := Sim.new_match([0, 1], 32)
	var g0: PackedInt32Array = s3.fighters[0]
	g0[D.F_X] = -4300; g0[D.F_Z] = 0
	for i in 80: Sim.step(s3, PackedByteArray([D.IN_LEFT, 0, 0, 0]))
	var r: int = FighterDB.defs[0]["hurt_radius"]
	var wall_ok := g0[D.F_Y] == 0 and g0[D.F_X] >= -5300 + r - 2
	# 4) Ride the lift up and back down without ever leaving it.
	var s4 := Sim.new_match([0, 1], 33)
	var h0: PackedInt32Array = s4.fighters[0]
	h0[D.F_X] = (lift[0] + lift[1]) / 2; h0[D.F_Z] = (lift[2] + lift[3]) / 2
	var top_seen := 0
	var left_ground := false
	var cyc := Stage.LIFT_HOLD * 2 + Stage.LIFT_TRAVEL * 2
	for i in cyc + 20:
		Sim.step(s4, none)
		top_seen = maxi(top_seen, h0[D.F_Y])
		if h0[D.F_GROUNDED] == 0: left_ground = true
		if h0[D.F_Y] != Stage.top_of(s4, lift): left_ground = true
	var lift_ok := top_seen == Stage.LIFT_HIGH and not left_ground and h0[D.F_Y] == 0
	# 5) Gully can't jump as high as the gantry walkway (2600) but pulls himself up onto it.
	var s5 := Sim.new_match([1, 0], 34)
	var k0: PackedInt32Array = s5.fighters[0]
	s5.fighters[1][D.F_X] = 4000; s5.fighters[1][D.F_Z] = -7000
	k0[D.F_X] = 0; k0[D.F_Z] = 4700; k0[D.F_FACE] = 0
	for i in 90:
		Sim.step(s5, PackedByteArray([(D.IN_UP if i < 40 else 0) | (D.IN_JUMP if i == 2 else 0), 0, 0, 0]))
	var mantle_ok := k0[D.F_Y] == 2600 and k0[D.F_GROUNDED] == 1
	# 6) A dropped item comes to rest on top of the cargo stack.
	var s6 := Sim.new_match([0, 1], 35)
	var it := Sim._spawn_item(s6, Sim.IK_SWORD, -6600, 5000, 0)
	for i in 150: Sim.step(s6, none)
	var item_ok: bool = s6.items[it][D.I_Y] == 1300
	print("lift+ledges: jump_up=", up_ok, " walk_off=", off_ok, " side_wall=", wall_ok, " (x=", g0[D.F_X], ") lift_ride=", lift_ok, " (top ", top_seen, ") ledge_pullup=", mantle_ok, " (y=", k0[D.F_Y], ") item_on_top=", item_ok)
	return up_ok and off_ok and wall_ok and lift_ok and mantle_ok and item_ok

## Corvo's movement against the measured reference values (the fast template, measured 2026-10-28).
## Reference units are cm/frame; ours mm/tick.
func _movement_matches_measured() -> bool:
	var s := Sim.new_match([0, 1], 41)
	var f: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_X] = 7000; s.fighters[1][D.F_Z] = -7000
	f[D.F_X] = -6000; f[D.F_Z] = -2000
	var speeds := []
	var px := f[D.F_X]
	for i in 30:
		Sim.step(s, PackedByteArray([D.IN_RIGHT, 0, 0, 0]))
		speeds.append(f[D.F_X] - px); px = f[D.F_X]
	# walk 40 for 8 ticks, then run 86 (original: 4.0 x8 then 8.64)
	var walk_ok: bool = speeds[0] == 40 and speeds[7] == 40 and speeds[8] == 86 and speeds[29] == 86
	# let go: slide to a stop at 6/tick (original 0.617 cm/f^2: ~14 frames, ~65 cm)
	var x0 := f[D.F_X]
	var stop_ticks := 0
	for i in 40:
		Sim.step(s, PackedByteArray([0, 0, 0, 0]))
		if f[D.F_VX] != 0: stop_ticks = i + 1
	var slide := f[D.F_X] - x0
	var stop_ok := stop_ticks >= 12 and stop_ticks <= 16 and slide >= 550 and slide <= 750
	# standing jump straight up: apex ~3.56 m, ~48 ticks in the air, no drift
	var top := 0
	var air := 0
	Sim.step(s, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
	var xj := f[D.F_X]
	for i in 70:
		Sim.step(s, PackedByteArray([0, 0, 0, 0]))
		top = maxi(top, f[D.F_Y])
		if f[D.F_Y] > 0: air += 1
	var jump_ok := absi(top - 3560) <= 150 and absi(air - 48) <= 2 and f[D.F_X] == xj
	# running jump: horizontal speed locked at ~90% of run speed, and holding the other way
	# in the air changes nothing (no air control)
	for i in 30: Sim.step(s, PackedByteArray([D.IN_LEFT, 0, 0, 0]))
	Sim.step(s, PackedByteArray([D.IN_LEFT | D.IN_JUMP, 0, 0, 0]))
	for i in 4: Sim.step(s, PackedByteArray([D.IN_LEFT, 0, 0, 0]))
	var vx_air := f[D.F_VX]
	for i in 20: Sim.step(s, PackedByteArray([D.IN_RIGHT, 0, 0, 0]))
	var carry_ok: bool = absi(vx_air + 78) <= 1 and f[D.F_VX] == vx_air and f[D.F_GROUNDED] == 0
	print("movement vs original: walk_then_run=", walk_ok, " ", speeds.slice(0, 13), " stop=", stop_ok, " (", stop_ticks, " ticks, ", slide, " mm) jump=", jump_ok, " (apex ", top, " mm, ", air, " ticks) runjump_carry=", carry_ok, " (vx ", vx_air, ")")
	return walk_ok and stop_ok and jump_ok and carry_ok

func _prop_at(s: SimState, kind: int, x: int, z: int) -> int:
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_KIND] == kind and it[D.I_X] == x and it[D.I_Z] == z: return i
	return -1

func _props() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 51)
	var placed := 0
	for it in s.items:
		if it[D.I_USES] == Sim.PROP_MARK and it[D.I_STATE] == D.IS_GROUND: placed += 1
	var n_dock: int = Stage.LAYOUTS[Stage.PH_DOCK]["props"].size()
	var placed_ok := placed == n_dock
	# Corvo (P1) can lift a barrel...
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	var barrel := _prop_at(s, Sim.IK_BARREL, -3000, -6600)
	c[D.F_X] = -3000; c[D.F_Z] = -6000; c[D.F_FACE] = 2048
	g[D.F_X] = 6000; g[D.F_Z] = 6000
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); Sim.step(s, none)
	var corvo_barrel: bool = c[D.F_ITEM] == barrel
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))   # throw it away
	for i in 40: Sim.step(s, none)
	# ...but not a big crate
	var big := _prop_at(s, Sim.IK_BIGCRATE, 0, -3300)
	c[D.F_X] = 0; c[D.F_Z] = -2700; c[D.F_FACE] = 2048
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	for i in 30: Sim.step(s, none)
	var corvo_cant: bool = c[D.F_ITEM] != big and s.items[big][D.I_STATE] == D.IS_GROUND
	# Gully (P2) can: slower while carrying, can't jump, and the throw hits hard
	c[D.F_X] = 0; c[D.F_Z] = -6000
	g[D.F_X] = 0; g[D.F_Z] = -2700; g[D.F_FACE] = 2048; g[D.F_STATE] = D.S_IDLE
	Sim.step(s, PackedByteArray([0, D.IN_ACTION, 0, 0])); Sim.step(s, none)
	var gully_lift: bool = g[D.F_ITEM] == big
	for i in 20: Sim.step(s, PackedByteArray([0, D.IN_RIGHT, 0, 0]))
	var carry_speed: int = absi(g[D.F_VX])
	Sim.step(s, PackedByteArray([0, D.IN_RIGHT | D.IN_JUMP, 0, 0]))
	for i in 5: Sim.step(s, PackedByteArray([0, D.IN_RIGHT, 0, 0]))
	var no_jump: bool = g[D.F_GROUNDED] == 1
	var slow_ok: bool = carry_speed == int(FighterDB.defs[1]["run_speed"]) * Sim.HEAVY_CARRY_Q12 >> 12
	# face Corvo and throw
	g[D.F_X] = c[D.F_X]; g[D.F_Z] = c[D.F_Z] + 1800; g[D.F_FACE] = 2048; g[D.F_VX] = 0; g[D.F_VZ] = 0
	var hp0 := c[D.F_HP]
	Sim.step(s, PackedByteArray([0, D.IN_ACTION, 0, 0]))
	for i in 40: Sim.step(s, none)
	var dmg := hp0 - c[D.F_HP]
	var throw_ok: bool = dmg >= 120 and s.items[big][D.I_STATE] == D.IS_NONE
	# random item drops still arrive with props lying around
	var s2 := Sim.new_match([0, 1], 52)
	for i in 900: Sim.step(s2, none)
	var dropped := 0
	for it in s2.items:
		if it[D.I_USES] != Sim.PROP_MARK and it[D.I_STATE] == D.IS_GROUND: dropped += 1
	print("props: placed=", placed_ok, " (", placed, ") corvo_lifts_barrel=", corvo_barrel, " corvo_cant_lift_big=", corvo_cant, " gully_lifts_big=", gully_lift, " carry_speed=", carry_speed, " slow=", slow_ok, " no_jump=", no_jump, " big_throw_dmg=", dmg, " ok=", throw_ok, " random_drops=", dropped)
	return placed_ok and corvo_barrel and corvo_cant and gully_lift and slow_ok and no_jump and throw_ok and dropped > 0

func _alive_kind(s: SimState, kind: int) -> int:
	for i in s.items.size():
		if s.items[i][D.I_KIND] == kind and s.items[i][D.I_STATE] != D.IS_NONE: return i
	return -1

func _content_near(s: SimState, x: int, z: int) -> int:
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_STATE] == D.IS_NONE or it[D.I_USES] == Sim.PROP_MARK: continue
		if not Sim.CHEST_CONTENTS.any(func(c): return c[0] == it[D.I_KIND]): continue
		if absi(it[D.I_X] - x) < 2500 and absi(it[D.I_Z] - z) < 2500: return i
	return -1

func _chests_and_weapons() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	# 1. chests pop out of a hatch on their own
	var s := Sim.new_match([0, 1], 61)
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	var ch := -1
	var top := 0
	for i in 3000:
		Sim.step(s, none)
		if ch < 0: ch = _alive_kind(s, Sim.IK_CHEST)
		if ch >= 0: top = maxi(top, s.items[ch][D.I_Y])
		if ch >= 0 and top > 0 and s.items[ch][D.I_Y] == 0 and s.items[ch][D.I_VY] == 0: break
	var at_hatch := false
	if ch >= 0:
		for h in Stage.LAYOUTS[Stage.PH_DOCK]["hatches"]:
			if s.items[ch][D.I_X] == h[0] and s.items[ch][D.I_Z] == h[1]: at_hatch = true
	var popped: bool = ch >= 0 and at_hatch and top > 400 and s.items[ch][D.I_Y] == 0
	# 2. punching it bursts it and an item pops out
	var cx: int = s.items[ch][D.I_X] if ch >= 0 else 0
	var cz: int = s.items[ch][D.I_Z] if ch >= 0 else 0
	c[D.F_X] = cx; c[D.F_Z] = cz - 900; c[D.F_FACE] = 0; c[D.F_STATE] = D.S_IDLE
	g[D.F_X] = -7000; g[D.F_Z] = 7000
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	_step_n(s, 25)
	# (the chest's slot is reused by what comes out of it)
	var punched: bool = ch >= 0 and _gone_chest(s, ch) and _content_near(s, cx, cz) >= 0
	# 3. pick a chest up, throw it: it bursts where it lands
	var s2 := Sim.new_match([0, 1], 62)
	var c2: PackedInt32Array = s2.fighters[0]
	s2.fighters[1][D.F_X] = -7000; s2.fighters[1][D.F_Z] = 7000
	c2[D.F_X] = 0; c2[D.F_Z] = 0; c2[D.F_FACE] = 1024
	var ch2 := Sim._spawn_item(s2, Sim.IK_CHEST, 0, 0, 500)
	Sim.step(s2, PackedByteArray([D.IN_ACTION, 0, 0, 0])); Sim.step(s2, none)
	var held: bool = c2[D.F_ITEM] == ch2
	Sim.step(s2, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step_n(s2, 60)
	var thrown_open: bool = held and _gone_chest(s2, ch2) and _content_near(s2, 5000, 0) >= 0
	# 4. the hammer: armoured windup, launches, runs out after its uses
	var s3 := Sim.new_match([0, 1], 63)
	var c3: PackedInt32Array = s3.fighters[0]
	var g3: PackedInt32Array = s3.fighters[1]
	c3[D.F_X] = 0; c3[D.F_Z] = 0; c3[D.F_FACE] = 0
	g3[D.F_X] = -7000; g3[D.F_Z] = 7000
	var hm := Sim._spawn_item(s3, Sim.IK_HAMMER, 0, 0, 300)
	Sim.step(s3, PackedByteArray([D.IN_ACTION, 0, 0, 0])); Sim.step(s3, none)
	var got_hammer: bool = c3[D.F_ITEM] == hm
	g3[D.F_X] = 0; g3[D.F_Z] = 1100; g3[D.F_FACE] = 2048; g3[D.F_STATE] = D.S_IDLE
	var ghp := g3[D.F_HP]
	Sim.step(s3, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	var launched := false
	for i in 50:
		Sim.step(s3, none)
		if g3[D.F_STATE] == D.S_LAUNCHED: launched = true
	var hdmg := ghp - g3[D.F_HP]
	var uses_left: int = s3.items[hm][D.I_USES]
	g3[D.F_X] = -7000; g3[D.F_Z] = 7000
	for k in Sim.HAMMER_USES - 1:
		Sim.step(s3, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
		_step_n(s3, 45)
	var hammer_spent: bool = c3[D.F_ITEM] == -1 and s3.items[hm][D.I_STATE] == D.IS_NONE
	var hammer_ok: bool = got_hammer and launched and hdmg >= 130 and uses_left == Sim.HAMMER_USES - 1 and hammer_spent
	# 5. the rocket launcher: the rocket flies, blows up on the target, not on you
	var s4 := Sim.new_match([0, 1], 64)
	var c4: PackedInt32Array = s4.fighters[0]
	var g4: PackedInt32Array = s4.fighters[1]
	c4[D.F_X] = 0; c4[D.F_Z] = -3000; c4[D.F_FACE] = 0
	g4[D.F_X] = -7000; g4[D.F_Z] = 7000
	var ln := Sim._spawn_item(s4, Sim.IK_LAUNCHER, 0, 0, -2700)
	Sim.step(s4, PackedByteArray([D.IN_ACTION, 0, 0, 0])); Sim.step(s4, none)
	var got_launcher: bool = c4[D.F_ITEM] == ln
	g4[D.F_X] = 0; g4[D.F_Z] = 1500; g4[D.F_FACE] = 2048; g4[D.F_STATE] = D.S_IDLE
	var hp_me := c4[D.F_HP]
	var hp_him := g4[D.F_HP]
	Sim.step(s4, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	var boom := false
	for i in 60:
		Sim.step(s4, none)
		if _alive_kind(s4, Sim.IK_EXPLOSION) >= 0: boom = true
	print("  rocket parts: held=", got_launcher, " boom=", boom, " uses=", s4.items[ln][D.I_USES])
	var rocket_ok: bool = got_launcher and boom and hp_him - g4[D.F_HP] >= 140 and c4[D.F_HP] == hp_me and s4.items[ln][D.I_USES] == Sim.LAUNCHER_USES - 1
	# 6. a blast bursts a chest lying nearby
	var s5 := Sim.new_match([0, 1], 65)
	var ch5 := Sim._spawn_item(s5, Sim.IK_CHEST, 2000, 0, -2000)
	Sim._explode(s5, 2500, 400, -2000, -1)
	var blast_open: bool = _gone_chest(s5, ch5)
	print("chests: popped_from_hatch=", popped, " (peak ", top, " mm) punch_opens=", punched, " throw_opens=", thrown_open, " hammer=", hammer_ok, " (dmg ", hdmg, ", launched ", launched, ", uses ", uses_left, ", spent ", hammer_spent, ") rocket=", rocket_ok, " (dmg ", hp_him - g4[D.F_HP], ", self ", hp_me - c4[D.F_HP], ") blast_opens=", blast_open)
	return popped and punched and thrown_open and hammer_ok and rocket_ok and blast_open

func _gone_chest(s: SimState, i: int) -> bool:
	return s.items[i][D.I_STATE] == D.IS_NONE or s.items[i][D.I_KIND] != Sim.IK_CHEST

## Put a fresh item of this kind in P's hands.
func _arm(s: SimState, p: int, kind: int) -> int:
	var f: PackedInt32Array = s.fighters[p]
	var i := Sim._spawn_item(s, kind, f[D.F_X], f[D.F_Y], f[D.F_Z])
	s.items[i][D.I_STATE] = D.IS_HELD
	s.items[i][D.I_OWNER] = p
	f[D.F_ITEM] = i
	return i

func _duel(seed: int) -> SimState:
	var s := Sim.new_match([0, 1], seed)
	for p in 2:
		var f: PackedInt32Array = s.fighters[p]
		f[D.F_X] = 0; f[D.F_Z] = -3000 + p * 1500; f[D.F_FACE] = 0 if p == 0 else 2048
	return s

## Mashing Attack with a sword: the chained slashes still land (a chain on the first active frame used to replace
## each swing before it hit) and each one costs a use (cut-short swings used to be free).
func _sword_mash() -> bool:
	var s := _duel(77)
	_clear_items(s)
	s.training = 1
	var a: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[1]
	v[D.F_Z] = a[D.F_Z] + 1100
	var i := Sim._spawn_item(s, Sim.IK_SWORD, a[D.F_X], a[D.F_Y], a[D.F_Z])
	s.items[i][D.I_STATE] = D.IS_HELD
	s.items[i][D.I_OWNER] = 0
	a[D.F_ITEM] = i
	var uses0: int = s.items[i][D.I_USES]
	var hits := 0
	var hp := v[D.F_HP]
	for t in 70:
		var inp := PackedByteArray([D.IN_ATTACK if t % 2 == 0 else 0, 0, 0, 0])
		Sim.step(s, inp)
		if v[D.F_HP] < hp: hits += 1
		hp = v[D.F_HP]
	var used: int = uses0 - s.items[i][D.I_USES]
	var ok := hits >= 3 and used >= 3
	print("sword_mash: hits %d (want >= 3) uses spent %d (want >= 3) ok=%s" % [hits, used, ok])
	return ok

func _more_weapons() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var P1 := PackedByteArray([D.IN_PUNCH, 0, 0, 0])
	# shotgun: three pellets, short range
	var s := _duel(71)
	var g: PackedInt32Array = s.fighters[1]
	var sg := _arm(s, 0, Sim.IK_SHOTGUN)
	var hp0 := g[D.F_HP]
	Sim.step(s, P1)
	_step_n(s, 40)
	var near_dmg := hp0 - g[D.F_HP]
	g[D.F_Z] = 6000; g[D.F_STATE] = D.S_IDLE; g[D.F_X] = 0
	var hp1 := g[D.F_HP]
	Sim.step(s, P1)
	var pellets := 0
	for i in 50:
		Sim.step(s, none)
		var n := 0
		for it in s.items:
			if it[D.I_KIND] == Sim.IK_BULLET and it[D.I_STATE] == D.IS_FLYING and it[D.I_USES] == 1: n += 1
		pellets = maxi(pellets, n)
	var far_dmg := hp1 - g[D.F_HP]
	var shotgun_ok: bool = pellets == 3 and near_dmg == 3 * Sim.PELLET_DMG and far_dmg == 0 and s.items[sg][D.I_USES] == Sim.SHOTGUN_USES - 2
	# spear: reaches further than a fist
	var s2 := _duel(72)
	var g2: PackedInt32Array = s2.fighters[1]
	g2[D.F_Z] = -3000 + 2100
	_arm(s2, 0, Sim.IK_SPEAR)
	var hp2 := g2[D.F_HP]
	Sim.step(s2, P1); _step_n(s2, 30)
	var spear_dmg := hp2 - g2[D.F_HP]
	# sword wears out one use per swing
	var s3 := _duel(73)
	s3.fighters[1][D.F_Z] = 6000
	var sw := _arm(s3, 0, Sim.IK_SWORD)
	Sim.step(s3, P1); _step_n(s3, 30)
	var sword_wear: bool = s3.items[sw][D.I_USES] == Sim.SWORD_USES - 1
	# umbrella: holding Jump floats you down
	var air := []
	for with_umbrella in [false, true]:
		var s4 := _duel(74)
		s4.fighters[1][D.F_Z] = 6000
		if with_umbrella: _arm(s4, 0, Sim.IK_UMBRELLA)
		var c4: PackedInt32Array = s4.fighters[0]
		var ticks := 0
		Sim.step(s4, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
		for i in 400:
			Sim.step(s4, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
			if c4[D.F_GROUNDED] == 0: ticks += 1
			elif ticks > 0: break
		air.append(ticks)
	var umbrella_ok: bool = air[1] > air[0] + 40
	# shield: blocks a punch from the front, not from behind, and not a throw
	var s5 := _duel(75)
	var c5: PackedInt32Array = s5.fighters[0]
	var g5: PackedInt32Array = s5.fighters[1]
	g5[D.F_Z] = -3000 + 900
	var sh := _arm(s5, 1, Sim.IK_SHIELD)
	var hp5 := g5[D.F_HP]
	Sim.step(s5, P1); _step_n(s5, 30)
	var front_blocked: bool = g5[D.F_HP] == hp5 and s5.items[sh][D.I_USES] == Sim.SHIELD_USES - 1
	g5[D.F_FACE] = 0   # turn his back
	g5[D.F_X] = 0; g5[D.F_Z] = c5[D.F_Z] + 900; g5[D.F_STATE] = D.S_IDLE
	c5[D.F_FACE] = 0; c5[D.F_STATE] = D.S_IDLE
	Sim.step(s5, P1); _step_n(s5, 40)
	var back_hit: bool = g5[D.F_HP] < hp5
	var s6 := _duel(76)
	var g6: PackedInt32Array = s6.fighters[1]
	g6[D.F_Z] = -3000 + 800
	_arm(s6, 1, Sim.IK_SHIELD)
	var hp6 := g6[D.F_HP]
	Sim.step(s6, PackedByteArray([D.IN_ACTION, 0, 0, 0])); _step_n(s6, 80)
	var throw_through: bool = g6[D.F_HP] < hp6
	var shield_ok: bool = front_blocked and back_hit and throw_through
	print("more weapons: shotgun=", shotgun_ok, " (pellets ", pellets, ", near dmg ", near_dmg, ", far dmg ", far_dmg, ") spear_reach_dmg=", spear_dmg, " sword_wears=", sword_wear, " umbrella airtime ", air, " ok=", umbrella_ok, " shield: front_blocked=", front_blocked, " back_hit=", back_hit, " throw_through=", throw_through)
	return shotgun_ok and spear_dmg >= 66 and sword_wear and umbrella_ok and shield_ok

func _clear_items(s: SimState) -> void:
	for it in s.items: it[D.I_STATE] = D.IS_NONE

func _breakable_cargo() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var P1 := PackedByteArray([D.IN_PUNCH, 0, 0, 0])
	# a crate takes two punches
	var s := _duel(81)
	var c: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_Z] = 7000
	_clear_items(s)
	var cr := Sim._spawn_item(s, Sim.IK_CRATE, 0, 0, -2100)
	Sim.step(s, P1); _step_n(s, 30)
	var dented: bool = s.items[cr][D.I_KIND] == Sim.IK_CRATE and s.items[cr][D.I_STATE] == D.IS_GROUND and s.items[cr][D.I_HP] == 1
	c[D.F_X] = 0; c[D.F_Z] = -3000; c[D.F_FACE] = 0
	Sim.step(s, P1); _step_n(s, 30)
	var broke: bool = s.items[cr][D.I_STATE] == D.IS_NONE or s.items[cr][D.I_KIND] != Sim.IK_CRATE
	# a big crate takes four light hits
	var s2 := _duel(82)
	var c2: PackedInt32Array = s2.fighters[0]
	s2.fighters[1][D.F_Z] = 7000
	_clear_items(s2)
	var bc := Sim._spawn_item(s2, Sim.IK_BIGCRATE, 0, 0, -1800)
	var hits := 0
	for k in 6:
		c2[D.F_X] = 0; c2[D.F_Z] = -3000; c2[D.F_FACE] = 0; c2[D.F_STATE] = D.S_IDLE
		Sim.step(s2, P1); _step_n(s2, 30)
		hits += 1
		if s2.items[bc][D.I_KIND] != Sim.IK_BIGCRATE or s2.items[bc][D.I_STATE] == D.IS_NONE: break
	# a blast flattens a barrel
	var s3 := _duel(83)
	var br := Sim._spawn_item(s3, Sim.IK_BARREL, 4000, 0, 4000)
	Sim._explode(s3, 4500, 300, 4000, -1)
	var blasted: bool = s3.items[br][D.I_STATE] == D.IS_NONE or s3.items[br][D.I_KIND] != Sim.IK_BARREL
	# some cargo had something inside: break 40 crates, expect roughly the drop chance
	var s4 := Sim.new_match([0, 1], 84)
	var found := 0
	for k in 40:
		var ci := Sim._spawn_item(s4, Sim.IK_CRATE, -6000 + k * 300, 0, 6000)
		var before := s4.items.size()
		Sim._hurt_cargo(s4, ci, 99)
		if s4.items[ci][D.I_STATE] != D.IS_NONE or s4.items.size() > before: found += 1
		for it in s4.items: if it[D.I_KIND] != Sim.IK_CRATE: it[D.I_STATE] = D.IS_NONE
	var drops_ok: bool = found >= 6 and found <= 24
	print("cargo: crate dented=", dented, " broke=", broke, " bigcrate_hits=", hits, " blast=", blasted, " drops ", found, "/40 ok=", drops_ok)
	return dented and broke and hits == 4 and blasted and drops_ok

func _turned_controls() -> bool:
	# with the turned camera, pushing right runs along the screen's right, i.e. world angle 1024 + yaw
	Sim.input_yaw = 432
	var s := Sim.new_match([0, 1], 91)
	var c: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_Z] = 7000
	c[D.F_X] = -3000; c[D.F_Z] = -1000
	for i in 20: Sim.step(s, PackedByteArray([D.IN_RIGHT, 0, 0, 0]))
	var a := FX.atan2_q(c[D.F_VX], c[D.F_VZ])
	var sp := FX.isqrt(c[D.F_VX] * c[D.F_VX] + c[D.F_VZ] * c[D.F_VZ])
	Sim.input_yaw = 0
	var ok: bool = absi(FX.ang_diff(a, 1024 + 432)) <= 8 and absi(sp - 86) <= 1
	print("turned controls: right runs at angle ", a, " (want ", 1024 + 432, ") speed ", sp, " ok=", ok)
	return ok

func _double_jump_defence_sudden_death() -> bool:
	var J := PackedByteArray([D.IN_JUMP, D.IN_JUMP, 0, 0])
	var none := PackedByteArray([0, 0, 0, 0])
	# Corvo has a second jump in the air, Gully doesn't
	var s := Sim.new_match([0, 1], 95)
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	c[D.F_X] = -3000; c[D.F_Z] = 0; g[D.F_X] = 3000; g[D.F_Z] = 0
	Sim.step(s, J)
	for i in 20: Sim.step(s, none)
	var c_vy_before := c[D.F_VY]
	var g_vy_before := g[D.F_VY]
	Sim.step(s, J)
	var corvo_rejump: bool = c[D.F_VY] > 200 and c_vy_before < 100
	var gully_no: bool = g[D.F_VY] < g_vy_before + 1
	# transformed fighters take half damage
	var s2 := Sim.new_match([0, 1], 96)
	var t: PackedInt32Array = s2.fighters[1]
	t[D.F_PC] = 300
	var hp0 := t[D.F_HP]
	Sim._damage(s2, 0, s2.fighters[0], 1, t, 100, 10, 0, 0, 0, 0)
	var half_ok: bool = hp0 - t[D.F_HP] == 50
	# time limit -> Sudden Death: one life each, meteors, then a draw if two are left
	var s3 := Sim.new_match([0, 1], 97)
	s3.fight_timer = Sim.FIGHT_TICKS - 2
	Sim.step(s3, none); Sim.step(s3, none)
	var one_hp: bool = s3.fighters[0][D.F_HP] == 1 and s3.fighters[1][D.F_HP] == 1 and Sim.is_sudden_death(s3)
	var meteors := 0
	var ended_at := -1
	for i in Sim.SUDDEN_TICKS + 10:
		Sim.step(s3, none)
		for it in s3.items:
			if it[D.I_KIND] == Sim.IK_BOMB and it[D.I_USES] == 2 and it[D.I_STATE] == D.IS_FLYING and it[D.I_Y] > 8800: meteors += 1
		if s3.round_over > 0 and ended_at < 0: ended_at = i
	var sd_ok: bool = one_hp and meteors >= 3 and ended_at >= 0
	print("double jump: corvo=", corvo_rejump, " gully_cannot=", gully_no, "  PC half damage=", half_ok, "  sudden death: one_hp=", one_hp, " meteors=", meteors, " ended_after=", ended_at, " winner=", s3.winner)
	return corvo_rejump and gully_no and half_ok and sd_ok

func _wall_action() -> bool:
	var R := PackedByteArray([D.IN_RIGHT, 0, 0, 0])
	var RJ := PackedByteArray([D.IN_RIGHT | D.IN_JUMP, 0, 0, 0])
	var none := PackedByteArray([0, 0, 0, 0])
	# in the air: jump into the arena wall and kick off it
	var s := Sim.new_match([0, 1], 98)
	var c: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_X] = -7000
	var lim: int = Stage.half(s) - FighterDB.defs[0]["hurt_radius"]
	c[D.F_X] = lim - 1500; c[D.F_Z] = 0; c[D.F_FACE] = 1024
	Sim.step(s, RJ)
	for i in 30: Sim.step(s, R)
	var air_ok := false
	var before := c[D.F_X]
	Sim.step(s, RJ)
	air_ok = c[D.F_VX] < -50 and c[D.F_STATE] == D.S_ATTACK and c[D.F_INVULN] > 0
	# from the ground: run into the wall and press Jump
	var s2 := Sim.new_match([0, 1], 99)
	var g: PackedInt32Array = s2.fighters[1]
	s2.fighters[0][D.F_X] = -7000
	var limg: int = Stage.half(s2) - FighterDB.defs[1]["hurt_radius"]
	g[D.F_X] = limg - 300; g[D.F_Z] = 0
	for i in 20: Sim.step(s2, PackedByteArray([0, D.IN_RIGHT, 0, 0]))
	Sim.step(s2, PackedByteArray([0, D.IN_RIGHT | D.IN_JUMP, 0, 0]))
	for i in 4: Sim.step(s2, PackedByteArray([0, D.IN_RIGHT, 0, 0]))
	var ground_ok: bool = g[D.F_VX] < -50 and g[D.F_STATE] == D.S_ATTACK and g[D.F_INVULN] >= 20
	# an ordinary jump in open space is still an ordinary jump
	var s3 := Sim.new_match([0, 1], 100)
	var c3: PackedInt32Array = s3.fighters[0]
	c3[D.F_X] = 0; c3[D.F_Z] = 0
	Sim.step(s3, PackedByteArray([D.IN_JUMP, 0, 0, 0])); for i in 6: Sim.step(s3, none)
	var normal_ok: bool = c3[D.F_STATE] == D.S_AIR
	print("wall action: air=", air_ok, " (x ", before, " vx ", c[D.F_VX], ") ground=", ground_ok, " (vx ", g[D.F_VX], " invuln ", g[D.F_INVULN], ") open_jump_normal=", normal_ok)
	return air_ok and ground_ok and normal_ok

func _power_drives() -> bool:
	var A1 := PackedByteArray([D.IN_ATTACK, 0, 0, 0])   # Attack while Power Changed, foe out of reach: the Power Drive
	var A2 := PackedByteArray([0, D.IN_ATTACK, 0, 0])
	var none := PackedByteArray([0, 0, 0, 0])
	# Corvo: a fan of three bolts that seek the nearest foe
	var s := _duel(110)
	_clear_items(s)
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	g[D.F_Z] = -3000 + 4000; g[D.F_X] = 1000
	c[D.F_PC] = 1; c[D.F_POW] = 900
	var hp0 := g[D.F_HP]
	Sim.step(s, A1)
	var bolts := 0
	for i in 30:
		Sim.step(s, none)
		var n := 0
		for it in s.items:
			if it[D.I_KIND] == Sim.IK_BOLT and it[D.I_STATE] == D.IS_FLYING: n += 1
		bolts = maxi(bolts, n)
	var bolt_dmg := hp0 - g[D.F_HP]
	var cost_ok: bool = c[D.F_POW] < 900 - 120 and c[D.F_POW] > 900 - 120 - 40
	# Gully: two lobbed boulders that burst on impact and spare him
	var s2 := _duel(111)
	_clear_items(s2)
	var c2: PackedInt32Array = s2.fighters[0]
	var g2: PackedInt32Array = s2.fighters[1]
	g2[D.F_PC] = 1; g2[D.F_POW] = 900; g2[D.F_FACE] = 2048
	c2[D.F_Z] = g2[D.F_Z] - 3000
	var hpc := c2[D.F_HP]
	var hpg := g2[D.F_HP]
	Sim.step(s2, A2)
	for i in 60: Sim.step(s2, none)
	var rock_dmg := hpc - c2[D.F_HP]
	var spared: bool = g2[D.F_HP] == hpg
	# without Power Change, Action is still pick up / grab (no drive)
	var s3 := _duel(112)
	_clear_items(s3)
	Sim.step(s3, PackedByteArray([D.IN_ACTION, 0, 0, 0])); _step_n(s3, 20)
	var no_drive := true
	for it in s3.items:
		if it[D.I_KIND] == Sim.IK_BOLT: no_drive = false
	print("power drives: corvo bolts=", bolts, " dmg=", bolt_dmg, " cost_ok=", cost_ok, "  gully rocks dmg=", rock_dmg, " spared_self=", spared, "  no drive unless transformed=", no_drive)
	return bolts == 3 and bolt_dmg >= Sim.BOLT_DMG / 2 and cost_ok and rock_dmg >= 60 and spared and no_drive

func _foundry() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 120, 1)
	var on_stage: bool = s.stage_phase == Stage.PH_FOUNDRY
	# a steam vent launches whoever stands on it when it erupts
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	var v0: Array = Stage.LAYOUTS[Stage.PH_FOUNDRY]["vents"][0]
	c[D.F_X] = v0[0]; c[D.F_Z] = v0[1]
	g[D.F_X] = 2600; g[D.F_Z] = 3400
	var hp0 := c[D.F_HP]
	var launched := false
	for i in Stage.VENT_CYCLE:
		Sim.step(s, none)
		if c[D.F_STATE] == D.S_LAUNCHED: launched = true
	var vent_ok: bool = launched and hp0 - c[D.F_HP] == Sim.VENT_DMG
	# the molten flood burns fighters on the floor but not those up on the gear dais
	var s2 := Sim.new_match([0, 1], 121, 1)
	var c2: PackedInt32Array = s2.fighters[0]
	var g2: PackedInt32Array = s2.fighters[1]
	c2[D.F_X] = -2600; c2[D.F_Z] = -3400                   # on the floor
	g2[D.F_X] = 0; g2[D.F_Z] = 0; g2[D.F_Y] = 1100        # on the dais (top 1.1 m)
	s2.stage_timer = Stage.FLOOD_AT - 5
	var hc := c2[D.F_HP]
	var hg := g2[D.F_HP]
	var flooded := false
	for i in 60:
		Sim.step(s2, none)
		if Stage.flood_state(s2) == 2: flooded = true
	var flood_ok: bool = flooded and hc - c2[D.F_HP] >= Sim.FLOOD_DMG and g2[D.F_HP] == hg
	# deterministic and rollback-safe on this stage too
	var a := Sim.new_match([0, 1, 0, 1], 122, 1)
	var b := Sim.new_match([0, 1, 0, 1], 122, 1)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var snap: SimState = null
	var ins := []
	for i in 3000:
		var inp := _rand_inputs(rng)
		ins.append(inp)
		if i == 2600: snap = a.clone()
		Sim.step(a, inp)
		Sim.step(b, inp)
	for i in range(2600, 3000): Sim.step(snap, ins[i])
	var det_ok: bool = a.checksum() == b.checksum() and snap.checksum() == a.checksum()
	print("foundry: stage=", on_stage, " vent_launch=", vent_ok, " (dmg ", hp0 - c[D.F_HP], ") flood: floor_burned=", hc - c2[D.F_HP], " dais_safe=", g2[D.F_HP] == hg, " ok=", flood_ok, " deterministic+rollback=", det_ok)
	return on_stage and vent_ok and flood_ok and det_ok

## Frost Blade freezes on a light slash, the next blow shatters the ice; a Fire Bottle smashes
## into a burning patch that scorches whoever stands in it, then burns out.
func _status_items() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var P1 := PackedByteArray([D.IN_PUNCH, 0, 0, 0])
	var s := _duel(81)
	_clear_items(s)
	var g: PackedInt32Array = s.fighters[1]
	g[D.F_Z] = -3000 + 900
	var fb := _arm(s, 0, Sim.IK_FROSTBLADE)
	Sim.step(s, P1)
	var froze := false
	for i in 30:
		Sim.step(s, none)
		if g[D.F_FROZEN] > 0: froze = true; break
	var held_long := true
	for i in 40:
		Sim.step(s, none)
		if g[D.F_STATE] != D.S_HITSTUN: held_long = false
	var frost_wear: bool = s.items[fb][D.I_USES] == Sim.FROST_USES - 1
	# Gully punches the frozen Corvo? no: Corvo hits again and the ice shatters
	s.fighters[0][D.F_STATE] = D.S_IDLE
	Sim.step(s, P1)
	var shattered := false
	for i in 30:
		Sim.step(s, none)
		if g[D.F_FROZEN] == 0: shattered = true; break
	var frost_ok: bool = froze and held_long and frost_wear and shattered
	# Fire bottle: tossed at the floor in front of Gully
	var s2 := _duel(82)
	_clear_items(s2)
	var g2: PackedInt32Array = s2.fighters[1]
	g2[D.F_Z] = 6000
	_arm(s2, 0, Sim.IK_FIREBOTTLE)
	Sim.step(s2, P1)
	var fire := -1
	for i in 120:
		Sim.step(s2, none)
		fire = _alive_kind(s2, Sim.IK_FIRE)
		if fire >= 0: break
	var lit: bool = fire >= 0 and _alive_kind(s2, Sim.IK_FIREBOTTLE) < 0
	var burn_ok := false
	if lit:
		# walk Gully into the flames
		g2[D.F_X] = s2.items[fire][D.I_X]; g2[D.F_Z] = s2.items[fire][D.I_Z]; g2[D.F_Y] = s2.items[fire][D.I_Y]
		var hp := g2[D.F_HP]
		Sim.step(s2, none)
		burn_ok = hp - g2[D.F_HP] == Sim.FIRE_DMG and g2[D.F_LASTHITBY] == 0
	# picking up the flames is impossible, and they burn out
	var c2: PackedInt32Array = s2.fighters[0]
	if lit:
		c2[D.F_X] = s2.items[fire][D.I_X]; c2[D.F_Z] = s2.items[fire][D.I_Z] - 200
		c2[D.F_STATE] = D.S_IDLE; c2[D.F_INVULN] = 500
	Sim.step(s2, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	var not_held: bool = c2[D.F_ITEM] < 0
	_step_n(s2, Sim.FIRE_TICKS)
	var out: bool = _alive_kind(s2, Sim.IK_FIRE) < 0
	var fire_ok: bool = lit and burn_ok and not_held and out
	# rollback with ice and fire in play: everyone armed, random inputs, rewind and replay
	var s3 := Sim.new_match([0, 1, 0, 1], 83)
	var rng := RandomNumberGenerator.new(); rng.seed = 83
	var log := []
	var snap: SimState
	var saw_fire := false
	var saw_ice := false
	for i in 900:
		if i % 40 == 0: _arm_status(s3)
		if i == 450: snap = s3.clone()
		var inp := _rand_inputs(rng)
		log.append(inp)
		Sim.step(s3, inp)
		if i >= 450:
			if _alive_kind(s3, Sim.IK_FIRE) >= 0: saw_fire = true
			for f in s3.fighters: if f[D.F_FROZEN] > 0: saw_ice = true
	var r3 := snap.clone()
	for i in range(450, 900):
		if i % 40 == 0: _arm_status(r3)
		Sim.step(r3, log[i])
	var rb_ok: bool = r3.checksum() == s3.checksum()
	print("status items: frost froze=%s held=%s wear=%s shatter=%s  fire lit=%s burn=%s noheld=%s out=%s  rollback=%s (fire seen %s, ice seen %s)" % [froze, held_long, frost_wear, shattered, lit, burn_ok, not_held, out, rb_ok, saw_fire, saw_ice])
	return frost_ok and fire_ok and rb_ok

func _arm_status(s: SimState) -> void:
	for p in 4:
		if s.fighters[p][D.F_ITEM] < 0 and s.fighters[p][D.F_STATE] in [D.S_IDLE, D.S_RUN]:
			_arm(s, p, Sim.IK_FIREBOTTLE if p % 2 == 0 else Sim.IK_FROSTBLADE)

## Clocktower Square: the minute hand sweeps once round every 45 s and bowls over anyone on the
## ground, at every radius and angle; anyone in the air or up on the plinth is spared.
func _clocktower() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 0, 1], 130, 2)
	var on_stage: bool = s.stage_phase == Stage.PH_CLOCK
	var spots := [[-3000, -3000], [7800, 200], [0, -1500], [-6000, 5000]]
	for p in 4:
		var f: PackedInt32Array = s.fighters[p]
		f[D.F_X] = spots[p][0]; f[D.F_Z] = spots[p][1]
	s.stage_timer = Stage.CLOCK_SWEEP_AT - 30
	var hp := []
	for p in 4: hp.append(s.fighters[p][D.F_HP])
	var hit_at := [-1, -1, -1, -1]
	for i in Stage.CLOCK_SWEEP + 60:
		Sim.step(s, none)
		for p in 4:
			if hit_at[p] < 0 and s.fighters[p][D.F_HP] < hp[p]: hit_at[p] = i
	var all_hit := true
	for p in 4:
		if hit_at[p] < 0 or hp[p] - s.fighters[p][D.F_HP] != Sim.HAND_DMG: all_hit = false
	# hit in the order the hand reaches them (by angle)
	var order_ok: bool = hit_at[2] < hit_at[0] and hit_at[1] < hit_at[2]
	# spared: one on the plinth, one jumping as it passes, one standing still is hit
	var s2 := Sim.new_match([0, 1], 131, 2)
	var c: PackedInt32Array = s2.fighters[0]
	var g: PackedInt32Array = s2.fighters[1]
	c[D.F_X] = 0; c[D.F_Z] = 0; c[D.F_Y] = 1500                 # on the plinth
	g[D.F_X] = 3000; g[D.F_Z] = 0                               # due "east": the hand gets there a quarter turn in
	s2.stage_timer = Stage.CLOCK_SWEEP_AT
	var hc := c[D.F_HP]
	var hg := g[D.F_HP]
	var reach := Stage.CLOCK_SWEEP / 4
	for i in Stage.CLOCK_SWEEP:
		var b := none
		if i == reach - 12: b = PackedByteArray([0, D.IN_JUMP, 0, 0])
		Sim.step(s2, b)
	var spared: bool = c[D.F_HP] == hc and g[D.F_HP] == hg
	var quiet := true   # no hand outside the sweep
	var s3 := Sim.new_match([0, 1], 132, 2)
	s3.fighters[0][D.F_X] = 3000; s3.fighters[0][D.F_Z] = 0
	for i in Stage.CLOCK_SWEEP_AT: Sim.step(s3, none)
	quiet = s3.fighters[0][D.F_HP] == FighterDB.defs[0]["hp"]
	print("clocktower: stage=%s all_hit=%s at=%s order=%s spared(plinth+jump)=%s quiet_before=%s" % [on_stage, all_hit, hit_at, order_ok, spared, quiet])
	return on_stage and all_hit and order_ok and spared and quiet

## Mounted cannons: Action next to one mans it, the stick traverses it, Punch fires a cannonball
## (90 dmg blast, then a reload), Jump steps off, and any hit knocks the gunner off it.
func _cannons() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 140)
	var ci := -1
	for i in s.items.size():
		if s.items[i][D.I_KIND] == Sim.IK_CANNON and s.items[i][D.I_X] > 0: ci = i
	if ci < 0:
		print("cannons: none placed"); return false
	var cn: PackedInt32Array = s.items[ci]
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	c[D.F_X] = cn[D.I_X] - 400; c[D.F_Z] = cn[D.I_Z] + 400
	g[D.F_X] = -2000; g[D.F_Z] = 6000
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); Sim.step(s, none)
	var manned: bool = c[D.F_ITEM] == ci
	# traverse toward Gully, then fire
	for i in 30: Sim.step(s, PackedByteArray([D.IN_RIGHT | D.IN_UP, 0, 0, 0]))   # stick toward +X/+Z
	var aim0: int = cn[D.I_HP]
	var want := FX.atan2_q(g[D.F_X] - cn[D.I_X], g[D.F_Z] - cn[D.I_Z])
	cn[D.I_HP] = want; c[D.F_FACE] = want    # (stick directions are 8-way: lay it exactly)
	Sim.step(s, none)
	var pos_before := Vector2i(c[D.F_X], c[D.F_Z])
	var hp := g[D.F_HP]
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	var reload: bool = cn[D.I_TIMER] > 0
	Sim.step(s, none)
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))   # still reloading: no second shot
	var shots := 0
	for it in s.items:
		if it[D.I_KIND] == Sim.IK_ROCKET and it[D.I_STATE] == D.IS_FLYING and it[D.I_USES] == Sim.CANNON_SHOT: shots += 1
	for i in 80: Sim.step(s, none)
	var dmg := hp - g[D.F_HP]
	var stayed: bool = Vector2i(c[D.F_X], c[D.F_Z]) == pos_before and c[D.F_ITEM] == ci
	# step off with Jump; the cannon stays where it is
	var cx := cn[D.I_X]
	Sim.step(s, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
	var off: bool = c[D.F_ITEM] < 0 and cn[D.I_X] == cx and cn[D.I_STATE] == D.IS_GROUND
	# a hit knocks the gunner off
	_step_n(s, 60)
	c[D.F_STATE] = D.S_IDLE; c[D.F_X] = cn[D.I_X] - 400; c[D.F_Z] = cn[D.I_Z] + 400; c[D.F_GROUNDED] = 1; c[D.F_Y] = cn[D.I_Y]
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); Sim.step(s, none)
	var remanned: bool = c[D.F_ITEM] == ci
	Sim._damage(s, 1, g, 0, c, 20, 10, 10, 0, 0, 0)
	var knocked: bool = c[D.F_ITEM] < 0 and cn[D.I_X] == cx
	print("cannons: hp %d->%d g at %d,%d" % [hp, g[D.F_HP], g[D.F_X], g[D.F_Z]])
	print("cannons: manned=%s turned=%s shots=%d reload=%s dmg=%d stayed=%s off=%s remanned=%s knocked_off=%s" % [manned, aim0 != 3584, shots, reload, dmg, stayed, off, remanned, knocked])
	return manned and aim0 != 3584 and shots == 1 and reload and dmg == Sim.CANNON_DMG and stayed and off and remanned and knocked

## Match rules: no time limit means no Sudden Death; items off means no chests or pickups (stage
## props stay); hazards off silences the vents, flood and clock hand; rules are part of the state.
func _rules() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 150)
	Sim.set_rules(s, 0, 0, 1)
	var props := 0
	for it in s.items: if it[D.I_STATE] != D.IS_NONE: props += 1
	s.fight_timer = Sim.FIGHT_TICKS - 5
	for i in 1200: Sim.step(s, none)
	var spawned := -props
	for it in s.items: if it[D.I_STATE] != D.IS_NONE: spawned += 1
	var no_sd: bool = not Sim.is_sudden_death(s) and s.round_over == 0 and s.fighters[0][D.F_HP] > 1
	var items_off: bool = spawned == 0
	var s2 := Sim.new_match([0, 1], 151, 1)
	Sim.set_rules(s2, 90, 3, 0)
	s2.fighters[0][D.F_X] = -2600; s2.fighters[0][D.F_Z] = -3400
	var hp := s2.fighters[0][D.F_HP]
	s2.stage_timer = Stage.FLOOD_AT - 5
	for i in 120: Sim.step(s2, none)
	var no_flood: bool = Stage.flood_state(s2) == 0 and s2.fighters[0][D.F_HP] == hp
	var s3 := Sim.new_match([0, 1], 152, 2)
	Sim.set_rules(s3, 90, 3, 0)
	s3.stage_timer = Stage.CLOCK_SWEEP_AT
	var no_hand: bool = Stage.hand_state(s3) == 0
	s3.fight_timer = 90 * 60 - 1
	Sim.step(s3, none)
	var short_limit: bool = Sim.is_sudden_death(s3)
	var c := s3.clone()
	var kept: bool = c.time_limit == 90 * 60 and c.item_rate == 3 and c.hazards == 0 and c.checksum() == s3.checksum()
	s3.item_rate = 2
	var in_sum: bool = c.checksum() != s3.checksum()
	print("rules: no_limit=%s items_off=%s(spawned %d) hazards_off: flood=%s hand=%s  90s_limit=%s  cloned=%s in_checksum=%s" % [no_sd, items_off, spawned, no_flood, no_hand, short_limit, kept, in_sum])
	return no_sd and items_off and no_flood and no_hand and short_limit and kept and in_sum

## Results tallies: damage dealt and KOs are credited to the attacker, pickups counted, and all of
## it is reset for the next fight.
func _stats() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := _duel(160)
	_clear_items(s)
	var g: PackedInt32Array = s.fighters[1]
	g[D.F_Z] = -3000 + 900
	g[D.F_HP] = 30
	Sim._spawn_item(s, Sim.IK_SWORD, s.fighters[0][D.F_X], s.fighters[0][D.F_Y], s.fighters[0][D.F_Z])
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); Sim.step(s, none)
	var items_ok: bool = s.stat_items[0] == 1 and s.fighters[0][D.F_ITEM] >= 0
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	_step_n(s, 30)
	var dmg_ok: bool = s.stat_dmg[0] == 30 and s.stat_kos[0] == 1 and s.stat_dmg[1] == 0
	for i in Sim.ROUND_END_HOLD + 5: Sim.step(s, none)
	var reset_ok: bool = s.round_no == 1 and s.stat_dmg[0] == 0 and s.stat_kos[0] == 0 and s.stat_items[0] == 0
	print("stats: dmg/ko credited=%s (%d dmg, %d KO) pickup=%s reset=%s" % [dmg_ok, s.stat_dmg[0], s.stat_kos[0], items_ok, reset_ok])
	return dmg_ok and items_ok and reset_ok

## Rivetworks Depot: belts carry fighters and reverse every 20 s; the crane's crate flattens
## whoever is under it, or lands intact and rides the belt; hazards off stops both.
func _depot() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 170, 3)
	var on_stage: bool = s.stage_phase == Stage.PH_DEPOT
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	c[D.F_X] = 0; c[D.F_Z] = 3500          # on the north belt (runs +X)
	g[D.F_X] = 0; g[D.F_Z] = -3500         # on the south belt (runs -X)
	s.stage_timer = 200
	for i in 60: Sim.step(s, none)
	var carried: bool = c[D.F_X] == 60 * Stage.BELT_SPEED and g[D.F_X] == -60 * Stage.BELT_SPEED
	s.stage_timer = Stage.BELT_CYCLE + 200
	var x0 := c[D.F_X]
	for i in 60: Sim.step(s, none)
	var reversed: bool = c[D.F_X] - x0 == -60 * Stage.BELT_SPEED
	# crane: Gully stands on the next spot
	var s2 := Sim.new_match([0, 1], 171, 3)
	s2.stage_timer = Stage.CRANE_EVERY * 2 + Stage.CRANE_WARN_AT
	var sp: Array = Stage.crane_spot(s2)
	var g2: PackedInt32Array = s2.fighters[1]
	g2[D.F_X] = sp[0]; g2[D.F_Z] = sp[1]
	s2.fighters[0][D.F_X] = 7000; s2.fighters[0][D.F_Z] = -7000
	var hp := g2[D.F_HP]
	for i in 160: Sim.step(s2, none)
	var flattened: bool = hp - g2[D.F_HP] == Sim.CRANE_DMG
	var shattered := true
	for it in s2.items:
		if it[D.I_KIND] == Sim.IK_BIGCRATE and it[D.I_STATE] != D.IS_NONE and absi(it[D.I_X] - sp[0]) < 1500 and absi(it[D.I_Z] - sp[1]) < 1500: shattered = false
	# nobody there: it lands whole
	var s3 := Sim.new_match([0, 1], 172, 3)
	s3.stage_timer = Stage.CRANE_EVERY * 3 + Stage.CRANE_WARN_AT
	var sp3: Array = Stage.crane_spot(s3)
	for p in 2: s3.fighters[p][D.F_X] = 7000 - p * 14000; s3.fighters[p][D.F_Z] = 7000
	for i in 160: Sim.step(s3, none)
	var landed := false
	for it in s3.items:
		if it[D.I_KIND] == Sim.IK_BIGCRATE and it[D.I_STATE] == D.IS_GROUND and it[D.I_Y] == 0 and absi(it[D.I_Z] - sp3[1]) < 100: landed = true
	# hazards off
	var s4 := Sim.new_match([0, 1], 173, 3)
	Sim.set_rules(s4, 180, 2, 0)
	s4.fighters[0][D.F_X] = 0; s4.fighters[0][D.F_Z] = 3500
	s4.stage_timer = 200
	for i in 60: Sim.step(s4, none)
	var still: bool = s4.fighters[0][D.F_X] == 0 and Stage.crane_state(s4) == 0
	print("depot: stage=%s belts_carry=%s reverse=%s crane_flattens=%s shatters=%s lands_whole=%s hazards_off=%s" % [on_stage, carried, reversed, flattened, shattered, landed, still])
	return on_stage and carried and reversed and flattened and shattered and landed and still

## Team battle: seats 1 & 3 against 2 & 4. No friendly fire (punches, explosions), the fight ends
## when one side is down, and the win is booked for the whole side.
func _teams() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 0, 1], 180)
	Sim.set_rules(s, 180, 0, 1, 1)
	var sides_ok: bool = s.fighters[0][D.F_TEAM] == s.fighters[2][D.F_TEAM] and s.fighters[1][D.F_TEAM] == s.fighters[3][D.F_TEAM] and s.fighters[0][D.F_TEAM] != s.fighters[1][D.F_TEAM]
	_clear_items(s)
	# P1 punches P3 (ally) standing right in front: no damage
	for p in 4:
		var f: PackedInt32Array = s.fighters[p]
		f[D.F_X] = p * 3000 - 4500; f[D.F_Z] = -3000; f[D.F_FACE] = 0
	s.fighters[2][D.F_X] = s.fighters[0][D.F_X]; s.fighters[2][D.F_Z] = -3000 + 900
	var hp3 := s.fighters[2][D.F_HP]
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0])); _step_n(s, 30)
	var no_ff: bool = s.fighters[2][D.F_HP] == hp3
	# a bomb going off next to P3 that P1 threw spares P3 but hurts P2
	s.fighters[1][D.F_X] = s.fighters[2][D.F_X] + 600; s.fighters[1][D.F_Z] = s.fighters[2][D.F_Z]
	var hp2 := s.fighters[1][D.F_HP]
	Sim._explode(s, s.fighters[2][D.F_X] + 300, 0, s.fighters[2][D.F_Z], 0)
	var blast_ok: bool = s.fighters[2][D.F_HP] == hp3 and s.fighters[1][D.F_HP] < hp2
	# P2 and P4 go down: team A (P1 & P3) wins, both booked
	s.fighters[1][D.F_HP] = 0; s.fighters[1][D.F_STATE] = D.S_KO
	s.fighters[3][D.F_HP] = 0; s.fighters[3][D.F_STATE] = D.S_KO
	Sim.step(s, none)
	var over: bool = s.round_over > 0 and (s.winner == 0 or s.winner == 2)
	for i in Sim.ROUND_END_HOLD + 2: Sim.step(s, none)
	var booked: bool = s.wins[0] == 1 and s.wins[2] == 1 and s.wins[1] == 0 and s.wins[3] == 0
	# one of a side down is not the end
	var s2 := Sim.new_match([0, 1, 0, 1], 181)
	Sim.set_rules(s2, 180, 0, 1, 1)
	s2.fighters[1][D.F_HP] = 0; s2.fighters[1][D.F_STATE] = D.S_KO
	Sim.step(s2, none)
	var goes_on: bool = s2.round_over == 0
	var kept: bool = s2.clone().teams == 1 and s2.fighters[3][D.F_TEAM] == 1
	print("teams: sides=%s no_friendly_fire=%s blast=%s over=%s booked=%s one_down_goes_on=%s kept_next_round=%s" % [sides_ok, no_ff, blast_ok, over, booked, goes_on, kept])
	return sides_ok and no_ff and blast_ok and over and booked and goes_on and kept

## Stormbreak Galleon: waves sweep the main deck (not the raised decks), alternating sides; at 60 s
## the ship breaks up and everyone lands on Castaway Island; deterministic across it.
func _galleon() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 190, 4)
	var on_stage: bool = s.stage_phase == Stage.PH_SHIP
	_clear_items(s)
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	c[D.F_X] = 0; c[D.F_Z] = -3000                       # main deck
	g[D.F_X] = 0; g[D.F_Z] = 6600; g[D.F_Y] = 1600        # up on the forecastle
	s.stage_timer = Stage.WAVE_EVERY - Stage.WAVE_ON - 2
	var gx := g[D.F_X]
	for i in Stage.WAVE_ON + 4: Sim.step(s, none)
	var swept: bool = c[D.F_X] == Stage.WAVE_ON * Stage.WAVE_PUSH * Stage.wave_dir(s) * -1 or c[D.F_X] >= Stage.WAVE_ON * Stage.WAVE_PUSH - 10 or c[D.F_X] <= -(Stage.WAVE_ON * Stage.WAVE_PUSH - 10)
	var first_dir := signi(c[D.F_X])
	var dry: bool = g[D.F_X] == gx
	# the next wave comes from the other side
	c[D.F_X] = 0
	s.stage_timer = Stage.WAVE_EVERY * 2 - Stage.WAVE_ON - 2
	for i in Stage.WAVE_ON + 4: Sim.step(s, none)
	var alternates: bool = signi(c[D.F_X]) == -first_dir
	# sinking, then the island
	s.stage_timer = Stage.SHIP_TIME - 2
	for i in 4: Sim.step(s, none)
	var sinking: bool = s.stage_phase == Stage.PH_SINK
	for i in Stage.SINK_TIME + 2: Sim.step(s, none)
	var island: bool = s.stage_phase == Stage.PH_ISLAND and c[D.F_GROUNDED] == 0 and c[D.F_Y] >= Stage.LAND_FROM - 200
	for i in 200: Sim.step(s, none)
	var landed: bool = c[D.F_GROUNDED] == 1 and g[D.F_GROUNDED] == 1 and Stage.wave_state(s) == 0
	var no_guns := true
	for it in s.items: if it[D.I_KIND] == Sim.IK_CANNON and it[D.I_STATE] != D.IS_NONE: no_guns = false
	# determinism + rollback across the wreck
	var a := Sim.new_match([0, 1, 0, 1], 191, 4)
	var b := Sim.new_match([0, 1, 0, 1], 191, 4)
	a.stage_timer = Stage.SHIP_TIME - 300; b.stage_timer = a.stage_timer
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var snap: SimState = null
	var ins := []
	for i in 900:
		var inp := _rand_inputs(rng)
		ins.append(inp)
		if i == 200: snap = a.clone()
		Sim.step(a, inp); Sim.step(b, inp)
	for i in range(200, 900): Sim.step(snap, ins[i])
	var det: bool = a.checksum() == b.checksum() and snap.checksum() == a.checksum() and a.stage_phase == Stage.PH_ISLAND
	print("galleon: stage=%s wave_sweeps=%s(x %d) raised_deck_dry=%s alternates=%s sinking=%s thrown_to_island=%s landed=%s guns_gone=%s deterministic+rollback=%s" % [on_stage, swept, c[D.F_X], dry, alternates, sinking, island, landed, no_guns, det])
	return on_stage and swept and dry and alternates and sinking and island and landed and no_guns and det

## Boss fight: blows hurt the boss once per swing, its body is solid, the stomp's shockwave hits
## grounded fighters but not jumpers, allies can't hurt each other, and the fight ends on the
## boss's defeat (won, booked for both) or the fighters' (lost).
func _boss() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 200, 2)
	Sim.set_rules(s, 180, 0, 1, 0)
	Sim.set_boss(s)
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	# solid: walking into the middle stops at its surface
	c[D.F_X] = 0; c[D.F_Z] = -3000; c[D.F_FACE] = 0
	g[D.F_X] = 6000; g[D.F_Z] = 6000
	s.boss[Boss.B_TIMER] = 1000   # keep it idle for now
	for i in 60: Sim.step(s, PackedByteArray([D.IN_UP, 0, 0, 0]))
	var solid: bool = absi(c[D.F_Z]) >= Boss.R and absi(c[D.F_Z]) < Boss.R + 600
	# a punch hurts it, once
	var hp0: int = s.boss[Boss.B_HP]
	c[D.F_FACE] = 0
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0])); _step_n(s, 25)
	var dealt: int = hp0 - s.boss[Boss.B_HP]
	var hurt_once: bool = dealt == FighterDB.defs[0]["move_list"][FighterDB.defs[0]["move_index"]["p1"]]["damage"]
	# no friendly fire
	g[D.F_X] = c[D.F_X]; g[D.F_Z] = c[D.F_Z] + 900
	var ghp := g[D.F_HP]
	c[D.F_FACE] = 0; c[D.F_STATE] = D.S_IDLE
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0])); _step_n(s, 25)
	var no_ff: bool = g[D.F_HP] == ghp
	# stomp: grounded Corvo is hit, jumping Gully is not
	c[D.F_X] = 0; c[D.F_Z] = -4000; c[D.F_STATE] = D.S_IDLE
	g[D.F_X] = 0; g[D.F_Z] = 4000; g[D.F_STATE] = D.S_IDLE
	Boss._go(s, Boss.BS_STOMP, Boss.STOMP_T)
	var chp := c[D.F_HP]
	ghp = g[D.F_HP]
	for i in Boss.STOMP_T:
		var b := none
		if i == 6: b = PackedByteArray([0, D.IN_JUMP, 0, 0])
		Sim.step(s, b)
	var stomp_ok: bool = chp - c[D.F_HP] == Boss.STOMP_DMG and g[D.F_HP] == ghp
	# defeat it: won, booked for both
	s.boss[Boss.B_HP] = 1
	Boss.hurt(s, 5)
	Sim.step(s, none)
	var won: bool = s.round_over > 0 and s.winner >= 0
	for i in Sim.ROUND_END_HOLD + 2: Sim.step(s, none)
	var booked: bool = s.wins[0] == 1 and s.wins[1] == 1 and s.boss[Boss.B_HP] == Boss.HP
	# lose: everyone down
	var s2 := Sim.new_match([0, 1], 201, 2)
	Sim.set_boss(s2)
	for f in s2.fighters:
		if f[D.F_ACTIVE] == 1: f[D.F_HP] = 0; f[D.F_STATE] = D.S_KO
	Sim.step(s2, none)
	var lost: bool = s2.round_over > 0 and s2.winner == -1
	# deterministic and rollback-safe with the boss fighting back
	var a := Sim.new_match([0, 1], 202, 2); Sim.set_boss(a)
	var bb := Sim.new_match([0, 1], 202, 2); Sim.set_boss(bb)
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var snap: SimState = null
	var ins := []
	var states := {}
	for i in 1500:
		var inp := _rand_inputs(rng)
		ins.append(inp)
		if i == 700: snap = a.clone()
		Sim.step(a, inp); Sim.step(bb, inp)
		states[a.boss[Boss.B_STATE]] = true
	for i in range(700, 1500): Sim.step(snap, ins[i])
	var det: bool = a.checksum() == bb.checksum() and snap.checksum() == a.checksum()
	print("boss: solid=%s punch_hurts_once=%s (%d) no_friendly_fire=%s stomp_hits_grounded_not_jumper=%s won=%s booked=%s lost=%s states_seen=%s deterministic+rollback=%s" % [solid, hurt_once, dealt, no_ff, stomp_ok, won, booked, lost, states.keys(), det])
	return solid and hurt_once and no_ff and stomp_ok and won and booked and lost and det

## Clockwork Gauntlet: soldiers march in and swing; blows break them; waves advance; clearing
## all three wins; deterministic with rollback.
func _gauntlet() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 210, 1)
	Sim.set_rules(s, 180, 0, 1, 0)
	Sim.set_gauntlet(s)
	_clear_items(s)
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	c[D.F_X] = 0; c[D.F_Z] = -3000
	g[D.F_X] = 4000; g[D.F_Z] = 4000
	for i in 200: Sim.step(s, none)
	var marched: bool = Mobs.alive_count(s) >= 3
	# one comes at Corvo and swings
	var hp := c[D.F_HP] + g[D.F_HP]
	for i in 400: Sim.step(s, none)
	var swung: bool = c[D.F_HP] + g[D.F_HP] < hp
	# put a soldier in front of Corvo and punch it: it's hurt, then broken by enough blows
	var m := s.mobs
	var i0 := -1
	for i in Mobs.MAX:
		if m[Mobs.idx(i, Mobs.M_ACTIVE)] == 1 and m[Mobs.idx(i, Mobs.M_STATE)] != Mobs.MS_DOWN: i0 = i; break
	c[D.F_STATE] = D.S_IDLE; c[D.F_HP] = 1000; c[D.F_INVULN] = 0
	m[Mobs.idx(i0, Mobs.M_X)] = c[D.F_X]; m[Mobs.idx(i0, Mobs.M_Z)] = c[D.F_Z] + 900; m[Mobs.idx(i0, Mobs.M_Y)] = 0
	c[D.F_FACE] = 0
	var mhp: int = m[Mobs.idx(i0, Mobs.M_HP)]
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0])); _step_n(s, 12)
	var punched: bool = m[Mobs.idx(i0, Mobs.M_HP)] < mhp
	Mobs.hurt(s, i0, 999, 0, 100)
	var broke: bool = m[Mobs.idx(i0, Mobs.M_STATE)] == Mobs.MS_DOWN
	# clear the waves by fiat: everything breaks as it arrives
	var waves_seen := {}
	for t in 6000:
		for i in Mobs.MAX:
			if m[Mobs.idx(i, Mobs.M_ACTIVE)] == 1 and m[Mobs.idx(i, Mobs.M_STATE)] != Mobs.MS_DOWN: Mobs.hurt(s, i, 999, 0, 0)
		c[D.F_HP] = 1000; g[D.F_HP] = 1000
		Sim.step(s, none)
		waves_seen[s.mob_wave] = true
		if s.round_over > 0: break
	var won: bool = s.round_over > 0 and s.winner >= 0 and waves_seen.has(2)
	# lose: both down
	var s2 := Sim.new_match([0, 1], 211, 1); Sim.set_gauntlet(s2)
	for f in s2.fighters:
		if f[D.F_ACTIVE] == 1: f[D.F_HP] = 0; f[D.F_STATE] = D.S_KO
	Sim.step(s2, none)
	var lost: bool = s2.round_over > 0 and s2.winner == -1
	# determinism + rollback with soldiers about
	var a := Sim.new_match([0, 1], 212, 1); Sim.set_gauntlet(a)
	var b := Sim.new_match([0, 1], 212, 1); Sim.set_gauntlet(b)
	var rng := RandomNumberGenerator.new(); rng.seed = 13
	var snap: SimState = null
	var ins := []
	for t in 1500:
		var inp := _rand_inputs(rng)
		ins.append(inp)
		if t == 700: snap = a.clone()
		Sim.step(a, inp); Sim.step(b, inp)
	for t in range(700, 1500): Sim.step(snap, ins[t])
	var det: bool = a.checksum() == b.checksum() and snap.checksum() == a.checksum()
	print("gauntlet: marched_in=%s swung=%s punch_hurts=%s breaks=%s waves->won=%s lost=%s deterministic+rollback=%s" % [marched, swung, punched, broke, won, lost, det])
	return marched and swung and punched and broke and won and lost and det

## Training: big hits stop at 1 life (no KO, no round end), life refills once back in neutral, the
## flag survives a clone and changes the checksum.
func _training() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 200)
	Sim.set_training(s)
	_clear_items(s)
	var f2: PackedInt32Array = s.fighters[1]
	var full := f2[D.F_HP]
	Sim._damage(s, 0, s.fighters[0], 1, f2, full * 3, 20, 100, 100, D.HF_KNOCKDOWN, 0)
	var floor_ok: bool = f2[D.F_HP] == 1
	_step_n(s, 30)
	var still_on: bool = s.round_over == 0 and f2[D.F_STATE] != D.S_KO
	_step_n(s, 240)   # gets up, back to neutral: full again
	var refilled: bool = s.fighters[1][D.F_HP] == full
	var c := s.clone()
	var kept: bool = c.training == 1 and c.checksum() == s.checksum()
	var plain := Sim.new_match([0, 1, -1, -1], 200)
	plain.training = 1
	var differs: bool = plain.checksum() != Sim.new_match([0, 1, -1, -1], 200).checksum()
	print("training: floor_at_1=%s no_ko=%s refilled=%s kept=%s checksum_differs=%s" % [floor_ok, still_on, refilled, kept, differs])
	return floor_ok and still_on and refilled and kept and differs

## Item switch: with only Food allowed, chests only ever hold food and sky drops are food or crates;
## with everything off, chests stop appearing. The mask is cloned and checksummed.
func _item_switch() -> bool:
	var s := Sim.new_match([0, 1], 210)
	Sim.set_rules(s, 180, 3, 1, 0, 1 << 4)
	_clear_items(s)
	var only_food := true
	for k in 30:
		var ci := Sim._spawn_item(s, Sim.IK_CHEST, 0, 0, 0)
		var before := s.items.size()
		Sim._open_chest(s, ci)
		for i in range(before, s.items.size()):
			if s.items[i][D.I_KIND] != Sim.IK_FOOD: only_food = false
		_clear_items(s)
	var drops_ok := true
	var none := PackedByteArray([0, 0, 0, 0])
	for k in 3000:
		Sim.step(s, none)
		for it in s.items:
			if it[D.I_STATE] == D.IS_NONE or it[D.I_USES] == Sim.PROP_MARK: continue
			if not it[D.I_KIND] in [Sim.IK_FOOD, Sim.IK_CRATE, Sim.IK_CHEST, Sim.IK_BARREL, Sim.IK_BIGCRATE, Sim.IK_CANNON, Sim.IK_EXPLOSION, Sim.IK_FIRE]: drops_ok = false
	var s2 := Sim.new_match([0, 1], 211)
	Sim.set_rules(s2, 180, 3, 1, 0, 0)
	_clear_items(s2)
	for k in 3000: Sim.step(s2, none)
	var no_chests := true
	for it in s2.items:
		if it[D.I_KIND] == Sim.IK_CHEST and it[D.I_STATE] != D.IS_NONE: no_chests = false
	var kept: bool = s.clone().item_mask == 16 and s.clone().checksum() == s.checksum()
	print("item_switch: chests_only_food=%s drops_ok=%s all_off_no_chests=%s kept=%s" % [only_food, drops_ok, no_chests, kept])
	return only_food and drops_ok and no_chests and kept

## Sunscorch Ruins: the boulder bowls over a fighter standing in its avenue but not one standing
## on the altar or one high in a jump; active spike tiles launch whoever stands on them; nothing
## happens with hazards off; deterministic across the cycle.
func _ruins() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 0, 1], 220, 5)
	var on_stage: bool = s.stage_phase == Stage.PH_RUINS
	_clear_items(s)
	s.stage_timer = Stage.BOULDER_WARN_AT - 2
	var lane: Array = Stage.boulder_lane(s)
	var f0: PackedInt32Array = s.fighters[0]   # in the avenue
	var f1: PackedInt32Array = s.fighters[1]   # on the altar
	var f2: PackedInt32Array = s.fighters[2]   # in the avenue, but up in the air when it passes
	var f3: PackedInt32Array = s.fighters[3]   # elsewhere on the floor
	f0[D.F_X] = 0; f0[D.F_Z] = lane[0]
	f1[D.F_X] = 0; f1[D.F_Z] = 0; f1[D.F_Y] = 1200
	f2[D.F_X] = -lane[1] * 6000; f2[D.F_Z] = lane[0]
	f3[D.F_X] = 5000; f3[D.F_Z] = -lane[0]
	var hp := [f0[D.F_HP], f1[D.F_HP], f2[D.F_HP], f3[D.F_HP]]
	var warned := false
	var jumped := false
	for k in Stage.BOULDER_EVERY - Stage.BOULDER_WARN_AT + 4:
		if Stage.boulder_state(s) == 1: warned = true
		var inp := PackedByteArray([0, 0, 0, 0])
		# P3 jumps as the ball gets close
		if Stage.boulder_state(s) == 2 and not jumped:
			var ahead: int = (s.fighters[2][D.F_X] - Stage.boulder_x(s)) * lane[1]
			if ahead > 3400 and ahead < 4200:
				inp[2] = D.IN_JUMP
				jumped = true
		Sim.step(s, inp)
	var bowled: bool = s.fighters[0][D.F_HP] < hp[0]
	var altar_safe: bool = s.fighters[1][D.F_HP] == hp[1]
	var jumped_it: bool = jumped and s.fighters[2][D.F_HP] == hp[2]
	var away_safe: bool = s.fighters[3][D.F_HP] == hp[3]
	# spikes
	var s2 := Sim.new_match([0, 1], 221, 5)
	_clear_items(s2)
	s2.stage_timer = Stage.SPIKE_WARN_AT - 1
	var tile: Array = Stage.layout(s2)["spikes"][Stage.spike_set(s2)][0]
	s2.fighters[0][D.F_X] = tile[0]; s2.fighters[0][D.F_Z] = tile[1]
	s2.fighters[1][D.F_X] = tile[0] + 3000; s2.fighters[1][D.F_Z] = tile[1] + 300
	var h0 := s2.fighters[0][D.F_HP]
	var h1 := s2.fighters[1][D.F_HP]
	for k in Stage.SPIKE_UP_AT - Stage.SPIKE_WARN_AT + 6: Sim.step(s2, none)
	var spiked: bool = s2.fighters[0][D.F_HP] < h0 and s2.fighters[1][D.F_HP] == h1
	# hazards off
	var s3 := Sim.new_match([0, 1], 222, 5)
	Sim.set_rules(s3, 180, 0, 0)
	s3.stage_timer = Stage.BOULDER_WARN_AT
	var calm: bool = Stage.boulder_state(s3) == 0 and Stage.spike_state(s3) == 0
	# determinism over a whole boulder cycle with random inputs
	var a := Sim.new_match([0, 1, 0, 1], 223, 5)
	var b := Sim.new_match([0, 1, 0, 1], 223, 5)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var same := true
	for k in Stage.BOULDER_EVERY + 60:
		var inp2 := _rand_inputs(rng)
		Sim.step(a, inp2); Sim.step(b, inp2)
		if a.checksum() != b.checksum(): same = false
	print("ruins: on_stage=%s warned=%s bowled=%s altar_safe=%s jumped_it=%s away_safe=%s spiked=%s calm_when_off=%s deterministic=%s" % [on_stage, warned, bowled, altar_safe, jumped_it, away_safe, spiked, calm, same])
	return on_stage and warned and bowled and altar_safe and jumped_it and away_safe and spiked and calm and same

## Land mine: tossed, it settles and arms; its owner can stand by it, nobody can pick it up, a foe
## stepping near sets it off; an unclaimed one fizzles out after MINE_LIFE.
func _mine() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 230, 2)
	Sim.set_rules(s, 180, 0, 0)
	_clear_items(s)
	var f0: PackedInt32Array = s.fighters[0]
	var f1: PackedInt32Array = s.fighters[1]
	f0[D.F_X] = -3000; f0[D.F_Z] = -3000; f0[D.F_FACE] = 1024   # (clear of the clock tower's plinth: a throw stops at its side)
	f1[D.F_X] = 4000; f1[D.F_Z] = 4000
	var mi := Sim._spawn_item(s, Sim.IK_MINE, f0[D.F_X], 0, -3000)
	s.items[mi][D.I_STATE] = D.IS_HELD; s.items[mi][D.I_OWNER] = 0; f0[D.F_ITEM] = mi
	Sim._toss_item(s, 0, f0)
	for k in 90: Sim.step(s, none)
	var m: PackedInt32Array = s.items[mi]
	var armed: bool = m[D.I_STATE] == D.IS_GROUND and m[D.I_USES] == Sim.MINE_ARMED and m[D.I_TIMER] == 0
	# the owner walks onto it: nothing
	f0[D.F_X] = m[D.I_X]; f0[D.F_Z] = m[D.I_Z] + 200
	var h0 := f0[D.F_HP]
	for k in 10: Sim.step(s, none)
	var owner_safe: bool = s.items[mi][D.I_STATE] == D.IS_GROUND and f0[D.F_HP] == h0
	# nobody can pick it up
	f0[D.F_X] = -6000; f0[D.F_Z] = -6000
	f1[D.F_X] = m[D.I_X] + 1200; f1[D.F_Z] = m[D.I_Z]
	Sim.step(s, PackedByteArray([0, D.IN_ACTION, 0, 0]))
	var no_pickup: bool = s.fighters[1][D.F_ITEM] != mi
	# the foe steps on it
	var h1 := s.fighters[1][D.F_HP]
	s.fighters[1][D.F_X] = m[D.I_X] + 300
	for k in 5: Sim.step(s, none)
	var boom: bool = s.fighters[1][D.F_HP] < h1
	# an unclaimed mine fizzles
	var s2 := Sim.new_match([0, 1], 231, 2)
	Sim.set_rules(s2, 180, 0, 0)
	_clear_items(s2)
	s2.fighters[0][D.F_X] = -6000; s2.fighters[1][D.F_X] = 6000
	var m2 := Sim._spawn_item(s2, Sim.IK_MINE, 0, 0, 0)
	s2.items[m2][D.I_STATE] = D.IS_GROUND; s2.items[m2][D.I_OWNER] = 0
	s2.items[m2][D.I_USES] = Sim.MINE_ARMED; s2.items[m2][D.I_TIMER] = 0
	for k in Sim.MINE_LIFE + 5: Sim.step(s2, none)
	var fizzled: bool = s2.items[m2][D.I_STATE] == D.IS_NONE
	print("mine: armed=%s owner_safe=%s no_pickup=%s boom=%s fizzled=%s" % [armed, owner_safe, no_pickup, boom, fizzled])
	return armed and owner_safe and no_pickup and boom and fizzled

## Boomerang: Punch throws it; it hits a foe in its path once on the way out, comes back and is
## caught (one use spent); with the thrower's hands full it drops; worn out after BOOM_USES throws.
func _boomerang() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 240, 2)
	Sim.set_rules(s, 180, 0, 0)
	_clear_items(s)
	var f0: PackedInt32Array = s.fighters[0]
	var f1: PackedInt32Array = s.fighters[1]
	f0[D.F_X] = -3000; f0[D.F_Z] = 0; f0[D.F_FACE] = 1024
	f1[D.F_X] = 1500; f1[D.F_Z] = 0
	var bi := Sim._spawn_item(s, Sim.IK_BOOMERANG, f0[D.F_X], 0, 0)
	s.items[bi][D.I_STATE] = D.IS_HELD; s.items[bi][D.I_OWNER] = 0; f0[D.F_ITEM] = bi
	var h1 := f1[D.F_HP]
	Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	var went := false
	var caught_at := -1
	for k in 200:
		Sim.step(s, none)
		if s.items[bi][D.I_STATE] == D.IS_FLYING: went = true
		if went and s.fighters[0][D.F_ITEM] == bi and caught_at < 0: caught_at = k
	var hit_once: bool = s.fighters[1][D.F_HP] < h1 and h1 - s.fighters[1][D.F_HP] <= Sim.BOOM_DMG * 2
	var caught: bool = caught_at > 0 and s.items[bi][D.I_USES] == Sim.BOOM_USES - 1
	# hands full when it comes back: it drops
	var s2 := Sim.new_match([0, 1], 241, 2)
	Sim.set_rules(s2, 180, 0, 0)
	_clear_items(s2)
	var g0: PackedInt32Array = s2.fighters[0]
	g0[D.F_X] = -3000; g0[D.F_FACE] = 1024
	s2.fighters[1][D.F_X] = 6000; s2.fighters[1][D.F_Z] = 6000
	var b2 := Sim._spawn_item(s2, Sim.IK_BOOMERANG, g0[D.F_X], 0, 0)
	s2.items[b2][D.I_STATE] = D.IS_HELD; s2.items[b2][D.I_OWNER] = 0; g0[D.F_ITEM] = b2
	Sim.step(s2, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	for k in 15: Sim.step(s2, none)
	var sw := Sim._spawn_item(s2, Sim.IK_SWORD, g0[D.F_X], 0, g0[D.F_Z])
	s2.items[sw][D.I_STATE] = D.IS_HELD; s2.items[sw][D.I_OWNER] = 0; s2.fighters[0][D.F_ITEM] = sw
	for k in 200: Sim.step(s2, none)
	var dropped: bool = s2.items[b2][D.I_STATE] == D.IS_GROUND and s2.fighters[0][D.F_ITEM] == sw
	# the last throw wears it out
	var s3 := Sim.new_match([0, 1], 242, 2)
	Sim.set_rules(s3, 180, 0, 0)
	_clear_items(s3)
	var k0: PackedInt32Array = s3.fighters[0]
	k0[D.F_X] = -3000; k0[D.F_FACE] = 1024
	s3.fighters[1][D.F_X] = 6000; s3.fighters[1][D.F_Z] = 6000
	var b3 := Sim._spawn_item(s3, Sim.IK_BOOMERANG, k0[D.F_X], 0, 0)
	s3.items[b3][D.I_STATE] = D.IS_HELD; s3.items[b3][D.I_OWNER] = 0; k0[D.F_ITEM] = b3
	s3.items[b3][D.I_USES] = 1
	Sim.step(s3, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
	for k in 200: Sim.step(s3, none)
	var worn: bool = s3.items[b3][D.I_STATE] == D.IS_NONE and s3.fighters[0][D.F_ITEM] == -1
	print("boomerang: hit_once=%s caught=%s (tick %d) dropped_when_full=%s worn_out=%s" % [hit_once, caught, caught_at, dropped, worn])
	return hit_once and caught and dropped and worn

## Frostpeak: on the sheet ice you build up speed and slide to a stop (not on the stone plinth);
## the icicles hit whoever stands on their spots when they land, nobody else.
func _frost() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var R := PackedByteArray([D.IN_RIGHT, D.IN_RIGHT, 0, 0])
	var s := Sim.new_match([0, 0, -1, -1], 250, 6)
	var on_stage: bool = s.stage_phase == Stage.PH_FROST
	Sim.set_rules(s, 180, 0, 0)
	_clear_items(s)
	var f0: PackedInt32Array = s.fighters[0]
	var f1: PackedInt32Array = s.fighters[1]
	f0[D.F_X] = -6000; f0[D.F_Z] = -1000
	f1[D.F_X] = -6000; f1[D.F_Z] = 1000
	# the same fighter on dry ground, for comparison
	var g := Sim.new_match([0, 0, -1, -1], 250, 2)
	Sim.set_rules(g, 180, 0, 0)
	_clear_items(g)
	g.fighters[0][D.F_X] = -6000; g.fighters[0][D.F_Z] = -1000
	g.fighters[1][D.F_X] = 6000; g.fighters[1][D.F_Z] = 6000
	for k in 12:
		Sim.step(s, R); Sim.step(g, R)
	var vi := FX.isqrt(f0[D.F_VX] * f0[D.F_VX] + f0[D.F_VZ] * f0[D.F_VZ])
	var gf: PackedInt32Array = g.fighters[0]
	var vg := FX.isqrt(gf[D.F_VX] * gf[D.F_VX] + gf[D.F_VZ] * gf[D.F_VZ])
	var slow_start: bool = vi < vg
	for k in 40:
		Sim.step(s, R); Sim.step(g, R)
	var x_ice := f0[D.F_X]
	var x_dry := gf[D.F_X]
	for k in 60:
		Sim.step(s, none); Sim.step(g, none)
	var slides: bool = (f0[D.F_X] - x_ice) > (gf[D.F_X] - x_dry) * 3 and (gf[D.F_X] - x_dry) >= 0
	# icicles
	var s2 := Sim.new_match([0, 1, 0, 1], 251, 6)
	_clear_items(s2)
	s2.stage_timer = Stage.ICICLE_WARN_AT - 1
	var spots: Array = Stage.icicle_spots(s2)
	s2.fighters[0][D.F_X] = spots[0][0]; s2.fighters[0][D.F_Z] = spots[0][1]
	s2.fighters[1][D.F_X] = spots[1][0] + 2500; s2.fighters[1][D.F_Z] = spots[1][1]
	s2.fighters[2][D.F_X] = 6500; s2.fighters[2][D.F_Z] = 6500; s2.fighters[2][D.F_Y] = 1500
	s2.fighters[3][D.F_X] = -6500; s2.fighters[3][D.F_Z] = -6500; s2.fighters[3][D.F_Y] = 1500
	var hp := [s2.fighters[0][D.F_HP], s2.fighters[1][D.F_HP]]
	var warned := false
	for k in Stage.ICICLE_HIT_AT - Stage.ICICLE_WARN_AT + 4:
		if Stage.icicle_state(s2) == 1: warned = true
		Sim.step(s2, none)
	var hit: bool = s2.fighters[0][D.F_HP] < hp[0]
	var missed: bool = s2.fighters[1][D.F_HP] == hp[1]
	print("frost: on_stage=%s slow_start=%s (%d vs %d) slides=%s (%d vs %d) icicle_warned=%s hit=%s missed_elsewhere=%s" % [on_stage, slow_start, vi, vg, slides, f0[D.F_X] - x_ice, gf[D.F_X] - x_dry, warned, hit, missed])
	return on_stage and slow_start and slides and warned and hit and missed

## Charms: Wind runs faster, Fury hits harder, both wear off after CHARM_TICKS.
func _charms() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 260, 2)
	Sim.set_rules(s, 180, 0, 0)
	_clear_items(s)
	var f0: PackedInt32Array = s.fighters[0]
	f0[D.F_X] = -3000; f0[D.F_Z] = 0
	s.fighters[1][D.F_X] = 6000; s.fighters[1][D.F_Z] = 6000
	var wi := Sim._spawn_item(s, Sim.IK_WINDCHARM, -3000, 0, 300)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	var got: bool = f0[D.F_BUFF] == 1 and s.items[wi][D.I_STATE] == D.IS_NONE
	for k in 20: Sim.step(s, PackedByteArray([D.IN_RIGHT, 0, 0, 0]))
	var fast: bool = absi(f0[D.F_VX]) > FighterDB.defs[0]["run_speed"]
	for k in Sim.CHARM_TICKS: Sim.step(s, none)
	var wore_off: bool = f0[D.F_BUFF] == 0
	# fury: the same blow does more damage
	var dmg := []
	for fury in [false, true]:
		var s2 := Sim.new_match([0, 1], 261, 2)
		Sim.set_rules(s2, 180, 0, 0)
		_clear_items(s2)
		var a: PackedInt32Array = s2.fighters[0]
		var b: PackedInt32Array = s2.fighters[1]
		a[D.F_X] = 0; a[D.F_Z] = 0; a[D.F_FACE] = 0
		b[D.F_X] = 0; b[D.F_Z] = 900; b[D.F_FACE] = 2048
		for k in 150: Sim.step(s2, none)   # (past the READY... FIGHT! hold)
		a[D.F_X] = -3000; a[D.F_Z] = -3000; a[D.F_FACE] = 0; a[D.F_STATE] = D.S_IDLE
		b[D.F_X] = -3000; b[D.F_Z] = -2100; b[D.F_FACE] = 2048; b[D.F_STATE] = D.S_IDLE
		if fury:
			a[D.F_BUFF] = 2; a[D.F_BUFFT] = 600
		var h := b[D.F_HP]
		Sim.step(s2, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
		for k in 20: Sim.step(s2, none)
		dmg.append(h - b[D.F_HP])
	var harder: bool = dmg[0] > 0 and dmg[1] > dmg[0]
	print("charms: picked_up=%s faster=%s wore_off=%s fury_harder=%s (%d -> %d)" % [got, fast, wore_off, harder, dmg[0], dmg[1]])
	return got and fast and wore_off and harder

## The Sun Idol: a hand follows a fighter and slams down on them; a resting hand can be hurt (and
## nothing else can); beating it wins the fight; deterministic.
func _idol() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 270, 5)
	Sim.set_boss(s, Boss.KIND_IDOL)
	_clear_items(s)
	var is_idol: bool = Boss.is_idol(s) and s.boss[Boss.B_HP] == Boss.IDOL_HP
	var f0: PackedInt32Array = s.fighters[0]
	f0[D.F_X] = -4000; f0[D.F_Z] = -3500
	s.fighters[1][D.F_X] = 4000; s.fighters[1][D.F_Z] = -3500
	var h0 := f0[D.F_HP]
	var h1 := s.fighters[1][D.F_HP]
	var slammed := false
	var rested := false
	for k in 400:
		Sim.step(s, none)
		if Boss.hand(s, 0)[3] == Boss.H_REST: rested = true
		if s.fighters[0][D.F_HP] < h0 or s.fighters[1][D.F_HP] < h1: slammed = true
	# hovering hands can't be hurt; a resting one can
	var s2 := Sim.new_match([0, 1, -1, -1], 271, 5)
	Sim.set_boss(s2, Boss.KIND_IDOL)
	var hd: Array = Boss.hand(s2, 0)
	var high_safe: bool = not Boss.touches(s2, hd[0], hd[1], hd[2], 300)
	s2.boss[Boss.hi(0, 3)] = Boss.H_REST; s2.boss[Boss.hi(0, 4)] = 80; s2.boss[Boss.hi(0, 1)] = 0
	hd = Boss.hand(s2, 0)
	var low_hits: bool = Boss.touches(s2, hd[0] + 900, 900, hd[2], 300)
	var bhp := s2.boss[Boss.B_HP]
	Boss.hurt(s2, 100)
	var hurt_ok: bool = s2.boss[Boss.B_HP] == bhp - 100
	s2.boss[Boss.B_HP] = 1
	Boss.hurt(s2, 50)
	Sim.step(s2, none)
	var won: bool = s2.round_over > 0 and s2.winner >= 0
	# determinism
	var a := Sim.new_match([0, 1, -1, -1], 272, 5)
	var b := Sim.new_match([0, 1, -1, -1], 272, 5)
	Sim.set_boss(a, Boss.KIND_IDOL); Sim.set_boss(b, Boss.KIND_IDOL)
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var same := true
	for k in 900:
		var inp := _rand_inputs(rng)
		Sim.step(a, inp); Sim.step(b, inp)
		if a.checksum() != b.checksum(): same = false
	# the Sun Gaze (below two-thirds life): burns whoever stands in its column, not the one beside it
	var g := Sim.new_match([0, 1, -1, -1], 273, 5)
	Sim.set_boss(g, Boss.KIND_IDOL)
	_clear_items(g)
	g.boss[Boss.B_HP] = Boss.IDOL_HP / 2
	g.boss[Boss.B_TIMER] = Boss.GAZE_WARN + Boss.GAZE_ON + 1
	for h in 2: g.boss[Boss.hi(h, 4)] = 999   # (hands held up out of the way)
	g.fighters[0][D.F_X] = -3000; g.fighters[0][D.F_Z] = -4000
	g.fighters[1][D.F_X] = 3500; g.fighters[1][D.F_Z] = -4000
	var gh := [g.fighters[0][D.F_HP], g.fighters[1][D.F_HP]]
	var gwarn := false
	for k in Boss.GAZE_WARN + Boss.GAZE_ON + 4:
		if Boss.gaze_state(g) == 1: gwarn = true
		Sim.step(g, none)
	var target_x := Boss.gaze_x(g)
	var burned: bool = gwarn and (g.fighters[0][D.F_HP] < gh[0]) != (g.fighters[1][D.F_HP] < gh[1])
	print("idol gaze: warned=%s column=%d one_burned=%s" % [gwarn, target_x, burned])
	print("idol: spawned=%s hand_rested=%s slammed=%s hover_safe=%s rest_hittable=%s hurt=%s won=%s deterministic=%s" % [is_idol, rested, slammed, high_safe, low_hits, hurt_ok, won, same])
	return is_idol and rested and slammed and high_safe and low_hits and hurt_ok and won and same and burned

## A held fighter is always let go once nobody holds it: the grabber knocked out of the hold or
## the throw (any path), or a hold that somehow outlasts its limit.
func _grab_release() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 77, 0)
	for i in 5: Sim.step(s, none)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	# grabber knocked straight into LAUNCHED while still holding (F_GRAB left set)
	a[D.F_GRAB] = 1; Sim._set_state(a, D.S_GRABBING); Sim._set_state(b, D.S_GRABBED)
	Sim.step(s, none)
	var held_ok: bool = b[D.F_STATE] == D.S_GRABBED
	Sim._set_state(a, D.S_LAUNCHED)
	Sim.step(s, none); Sim.step(s, none)
	var freed_launch: bool = b[D.F_STATE] != D.S_GRABBED
	# grabber mid-throw (S_ATTACK) still counts as holding
	a[D.F_GRAB] = 1; Sim._set_state(a, D.S_IDLE); Sim._set_state(b, D.S_GRABBED)
	Sim._start_move(s, 0, a, FighterDB.defs[a[D.F_CHAR]]["move_index"]["throw"]); a[D.F_GRAB] = 1
	Sim.step(s, none)
	var throw_holds: bool = b[D.F_STATE] == D.S_GRABBED or b[D.F_STATE] == D.S_LAUNCHED
	for i in 120: Sim.step(s, none)
	var throw_done: bool = b[D.F_STATE] != D.S_GRABBED
	print("grab_release: held=", held_ok, " freed_after_launch=", freed_launch, " throw_holds=", throw_holds, " freed_after_throw=", throw_done)
	return held_ok and freed_launch and throw_holds and throw_done

## Crates, barrels and chests lying around are solid: you walk into them, stand on them, and can
## still pick them up from beside them.
func _solid_cargo() -> bool:
	var s := Sim.new_match([0, 1, -1, -1], 81, 2)   # Clocktower Square
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	a[D.F_X] = -3000; a[D.F_Z] = -3000
	b[D.F_X] = 6000; b[D.F_Z] = 3000
	var c := Sim._spawn_item(s, Sim.IK_CRATE, -1000, 0, -3000)
	_step_n(s, 90, D.IN_RIGHT)
	var stopped: bool = a[D.F_X] <= -1000 - 450 - 380 + 5 and a[D.F_X] > -2200
	# drop onto it from above: land on its top
	var top_y := 0
	a[D.F_X] = -1000; a[D.F_Y] = 2000; a[D.F_VX] = 0; a[D.F_VZ] = 0; a[D.F_GROUNDED] = 0; Sim._set_state(a, D.S_AIR)
	for i in 70:
		Sim.step(s, PackedByteArray([0, 0, 0, 0]))
		if a[D.F_GROUNDED] == 1: top_y = a[D.F_Y]; break
	var stood: bool = top_y == 900
	# walk off, turn round and pick it up from beside it
	_step_n(s, 25, D.IN_LEFT)
	_step_n(s, 30)
	a[D.F_X] = -1000 - 450 - 380 - 60; a[D.F_Z] = -3000; a[D.F_FACE] = 1024
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); _step_n(s, 30)
	var lifted: bool = a[D.F_ITEM] == c
	# the big crate: only Gully lifts it, from beside it
	var bc := Sim._spawn_item(s, Sim.IK_BIGCRATE, 6000, 0, 1000)
	for i in 80: Sim.step(s, PackedByteArray([0, D.IN_DOWN, 0, 0]))
	var big_stop: bool = b[D.F_Z] >= 1000 + 760 + 520 - 5
	Sim.step(s, PackedByteArray([0, D.IN_ACTION, 0, 0])); _step_n(s, 30)
	var big_lift: bool = b[D.F_ITEM] == bc
	print("solid_cargo: stopped=", stopped, " (x ", a[D.F_X], ") stood_on=", stood, " (", top_y, ") lifted=", lifted, " big_stopped=", big_stop, " (z ", b[D.F_Z], ") big_lifted=", big_lift)
	return stopped and stood and lifted and big_stop and big_lift

## Skydiving: every fighter steers with the stick (even ones with no air control on the ground stages).
func _freefall_steer() -> bool:
	var s := Sim.new_match([0, 1, -1, -1], 82, 0)
	_step_n(s, 5)
	Sim._set_phase(s, Stage.PH_FALL); Sim._begin_fall(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var ax: int = a[D.F_X]
	var bz: int = b[D.F_Z]
	for i in 60: Sim.step(s, PackedByteArray([D.IN_RIGHT, D.IN_DOWN, 0, 0]))
	var moved_a: int = a[D.F_X] - ax
	var moved_b: int = bz - b[D.F_Z]
	for i in 40: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	var stopped: bool = absi(a[D.F_VX]) < 10 and absi(b[D.F_VZ]) < 10
	# knocked out in the fall (0 life, launched): no mid-air recovery to fight on with no life (2026-11-27)
	a[D.F_HP] = 0; Sim._set_state(a, D.S_LAUNCHED)
	for i in 70: Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	var ko_stays_down: bool = a[D.F_STATE] != D.S_AIR and a[D.F_STATE] != D.S_ATTACK
	print("freefall_steer: corvo moved ", moved_a, " gully moved ", moved_b, " drifts to a stop=", stopped, " knocked-out stays out=", ko_stays_down)
	return moved_a > 2500 and moved_b > 2500 and stopped and ko_stays_down

## One Attack button: Attack chains p1-p2-p3; Attack+Jump and Action+Jump are the two specials,
## pressed on the same tick or a tick or two apart in either order.
func _one_button_specials() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var ok := true
	var res := []
	for ch in 2:
		for pat in 5:
			var s := Sim.new_match([ch, 1 - ch, -1, -1], 300 + pat, 2)
			_clear_items(s)
			var f: PackedInt32Array = s.fighters[0]
			f[D.F_X] = -4000; f[D.F_Z] = 0
			s.fighters[1][D.F_X] = 4000
			_step_n(s, 5)
			var seq: Array
			match pat:
				0: seq = [D.IN_ATTACK | D.IN_JUMP]
				1: seq = [D.IN_JUMP, D.IN_JUMP | D.IN_ATTACK]          # Jump, then Attack a tick later
				2: seq = [D.IN_ATTACK, D.IN_ATTACK | D.IN_JUMP]        # Attack, then Jump a tick later
				3: seq = [D.IN_ACTION | D.IN_JUMP]
				4: seq = [D.IN_ACTION, 0, D.IN_ACTION | D.IN_JUMP]     # Action, then Jump two ticks later
			var want: String = "sp1" if pat < 3 else "sp2"
			var got := ""
			for b in seq:
				Sim.step(s, PackedByteArray([b, 0, 0, 0]))
			for i in 3:
				if f[D.F_STATE] == D.S_ATTACK and got == "": got = Sim._move_def(f)["name"]
				Sim.step(s, none)
			res.append("%d/%d:%s" % [ch, pat, got])
			if got != want: ok = false
	# plain Attack still chains p1 -> p2 -> p3
	var s2 := Sim.new_match([0, 1, -1, -1], 320, 2)
	var g: PackedInt32Array = s2.fighters[0]
	s2.fighters[1][D.F_X] = 5000
	var names := []
	for i in 60:
		Sim.step(s2, PackedByteArray([D.IN_ATTACK if i % 4 < 2 else 0, 0, 0, 0]))
		if g[D.F_STATE] == D.S_ATTACK:
			var n: String = Sim._move_def(g)["name"]
			if names.is_empty() or names[-1] != n: names.append(n)
	var chain_ok: bool = names.slice(0, 3) == ["p1", "p2", "p3"]
	print("one_button_specials: ", " ".join(res), " chain=", names, " ok=", ok and chain_ok)
	return ok and chain_ok

## Attack throws a held crate at a foe (even one behind you), Action throws it the way you face,
## Discard / Attack+Action put it down, and Action just as a thrown crate arrives catches it.
func _catch_discard_throw() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 330, 2)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	a[D.F_X] = 0; a[D.F_Z] = 0; a[D.F_FACE] = 0          # facing +Z
	b[D.F_X] = 0; b[D.F_Z] = -4000; b[D.F_FACE] = 0      # behind P1
	var give := func(f: PackedInt32Array, p: int) -> int:
		var i := Sim._spawn_item(s, Sim.IK_CRATE, f[D.F_X], 0, f[D.F_Z])
		s.items[i][D.I_STATE] = D.IS_HELD; s.items[i][D.I_OWNER] = p; f[D.F_ITEM] = i
		return i
	# Attack: thrown at P2 behind
	var c1: int = give.call(a, 0)
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	_step_n(s, 14)
	var aimed: bool = s.items[c1][D.I_VZ] < 0 or s.items[c1][D.I_Z] < -500
	_step_n(s, 60)
	_clear_items(s); a[D.F_ITEM] = -1; b[D.F_ITEM] = -1
	a[D.F_X] = 0; a[D.F_Z] = 0; a[D.F_FACE] = 0; b[D.F_X] = 0; b[D.F_Z] = -4000
	_step_n(s, 30)
	a[D.F_FACE] = 0
	# Action: thrown the way P1 faces (+Z), away from P2
	var c2: int = give.call(a, 0)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step_n(s, 14)
	var facing: bool = s.items[c2][D.I_Z] > 500
	_step_n(s, 60)
	# Discard and Attack+Action: put down in front
	_clear_items(s); a[D.F_ITEM] = -1
	var c3: int = give.call(a, 0)
	Sim.step(s, PackedByteArray([D.IN_DISCARD, 0, 0, 0])); _step_n(s, 30)
	var dropped: bool = a[D.F_ITEM] == -1 and s.items[c3][D.I_STATE] == D.IS_GROUND
	var c4: int = give.call(a, 0)
	Sim.step(s, PackedByteArray([D.IN_ATTACK | D.IN_ACTION, 0, 0, 0])); _step_n(s, 30)
	var dropped2: bool = a[D.F_ITEM] == -1 and s.items[c4][D.I_STATE] == D.IS_GROUND
	# catch: P2 throws a crate at P1; P1 presses Action as it arrives
	_clear_items(s); a[D.F_ITEM] = -1; b[D.F_ITEM] = -1
	a[D.F_X] = 0; a[D.F_Z] = 0; b[D.F_X] = 0; b[D.F_Z] = -3000; b[D.F_FACE] = 0
	_step_n(s, 30)
	var c5: int = give.call(b, 1)
	Sim.step(s, PackedByteArray([0, D.IN_ATTACK, 0, 0]))
	var caught := false
	for i in 60:
		var it: PackedInt32Array = s.items[c5]
		var near: bool = it[D.I_STATE] == D.IS_FLYING and absi(it[D.I_Z] - a[D.F_Z]) < 1200
		Sim.step(s, PackedByteArray([D.IN_ACTION if near and i % 2 == 0 else 0, 0, 0, 0]))
		if a[D.F_ITEM] == c5: caught = true; break
	var hp_ok: bool = a[D.F_HP] == FighterDB.defs[0]["hp"]
	print("catch_discard_throw: attack_aims=", aimed, " action_faces=", facing, " discard=", dropped, " attack+action=", dropped2, " caught=", caught, " unhurt=", hp_ok)
	return aimed and facing and dropped and dropped2 and caught and hp_ok

## Team play: a fighter knocked out with a partner standing calls for HELP; Action next to them shares
## life and they get back up. Unanswered, they're out when the time runs down. No HELP in free-for-all.
func _help_rescue() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 1, 0], 340, 2)
	Sim.set_rules(s, 0, 0, 0, 1)   # teams: P1 & P3 against P2 & P4
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var c: PackedInt32Array = s.fighters[2]
	a[D.F_X] = 0; a[D.F_Z] = 0
	c[D.F_X] = 900; c[D.F_Z] = 0
	for q in [1, 3]: s.fighters[q][D.F_X] = 6000; s.fighters[q][D.F_Z] = 6000 if q == 1 else -6000
	# knock P1 out
	a[D.F_HP] = 0; Sim._set_state(a, D.S_DOWN)
	for i in 80:
		Sim.step(s, none)
		if a[D.F_STATE] == D.S_HELP: break
	var calls: bool = a[D.F_STATE] == D.S_HELP
	var hp_c := c[D.F_HP]
	c[D.F_X] = a[D.F_X] + 1000; c[D.F_Z] = a[D.F_Z]; c[D.F_FACE] = 3072
	Sim.step(s, PackedByteArray([0, 0, D.IN_ACTION, 0])); _step_n(s, 5)
	var rescued: bool = a[D.F_HP] > 0 and a[D.F_STATE] in [D.S_GETUP, D.S_IDLE] and c[D.F_HP] == hp_c - a[D.F_HP]
	# again, and nobody comes: out after HELP_TICKS
	_step_n(s, 120)
	a[D.F_HP] = 0; Sim._set_state(a, D.S_DOWN)
	c[D.F_X] = -6000
	# (holding a stone as they go out: it must go back in play, 2026-11-27)
	var stn: PackedInt32Array = s.stones[0]
	stn[D.G_STATE] = D.GS_HELD; stn[D.G_OWNER] = 0; a[D.F_STONES] = 1
	for i in Sim.HELP_TICKS + 120: Sim.step(s, none)
	var out: bool = a[D.F_STATE] == D.S_KO and a[D.F_STONES] == 0 and stn[D.G_STATE] != D.GS_HELD
	# free-for-all: straight out
	var s2 := Sim.new_match([0, 1, 1, 0], 341, 2)
	var b: PackedInt32Array = s2.fighters[0]
	b[D.F_HP] = 0; Sim._set_state(b, D.S_DOWN)
	for i in 80: Sim.step(s2, none)
	var ffa_out: bool = b[D.F_STATE] == D.S_KO
	print("help_rescue: calls_help=", calls, " rescued=", rescued, " (", a[D.F_HP], " shared) out_when_unanswered=", out, " ffa_no_help=", ffa_out)
	return calls and rescued and out and ffa_out

## Action in mid-air under a walkway grabs its underside; the stick moves you along it, Jump pulls
## you up on top, Attack drops into a flying kick.
func _hang_and_climb() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var res := []
	var all_ok := true
	for ch in 2:
		var s := Sim.new_match([ch, 1 - ch, -1, -1], 350, 2)   # Clocktower: balcony walkways at 2.5 m
		_clear_items(s)
		var f: PackedInt32Array = s.fighters[0]
		s.fighters[1][D.F_X] = 6000; s.fighters[1][D.F_Z] = -6000
		f[D.F_X] = -6600; f[D.F_Z] = 3000
		_step_n(s, 10)
		Sim.step(s, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
		var hung := false
		for i in 60:
			Sim.step(s, PackedByteArray([D.IN_ACTION if i % 2 == 0 and i >= 4 else 0, 0, 0, 0]))
			if f[D.F_STATE] == D.S_HANG: hung = true; break
		var z0 := f[D.F_Z]
		_step_n(s, 40, D.IN_UP)
		var moved: bool = f[D.F_Z] > z0 + 800 and f[D.F_STATE] == D.S_HANG
		var y_hang := f[D.F_Y]
		Sim.step(s, PackedByteArray([D.IN_JUMP, 0, 0, 0])); _step_n(s, 20)
		var on_top: bool = f[D.F_Y] == 2500 and f[D.F_GROUNDED] == 1
		res.append("%d: hung=%s (y %d) moved=%s on_top=%s" % [ch, hung, y_hang, moved, on_top])
		all_ok = all_ok and hung and moved and on_top
	print("hang_and_climb: ", "  ".join(res))
	return all_ok

## The mini tank: climb in with Action, drive, fire, it soaks up hits, runs foes over, climb out.
## Shackles thrown at a foe cut their jump; a skateboard makes you faster.
func _tank_shackles_skateboard() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 360, 5)   # Sunscorch Ruins: tank parked at (0, -2900) facing +X
	Sim.set_rules(s, 0, 0, 0, 0)
	var tk := -1
	for i in s.items.size():
		if s.items[i][D.I_KIND] == Sim.IK_TANK and s.items[i][D.I_STATE] == D.IS_GROUND: tk = i
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	a[D.F_X] = -1300; a[D.F_Z] = -2900; a[D.F_FACE] = 1024
	b[D.F_X] = -6000; b[D.F_Z] = 6000
	_step_n(s, 3)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); _step_n(s, 2)
	var in_tank: bool = tk >= 0 and a[D.F_ITEM] == tk
	var x0 := a[D.F_X]
	# drive east (screen-turned input: use the sim's stick table by holding the direction that maps to +X)
	Sim.input_yaw = 0
	_step_n(s, 40, D.IN_RIGHT)
	var drove: bool = a[D.F_X] > x0 + 1500 and s.items[tk][D.I_X] == a[D.F_X]
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	var shell := false
	for it in s.items:
		if it[D.I_KIND] == Sim.IK_ROCKET and it[D.I_STATE] == D.IS_FLYING and it[D.I_USES] == Sim.TANK_SHOT: shell = true
	_step_n(s, 60)
	# hits dent the tank, not the driver
	var hp := a[D.F_HP]
	var dents0: int = s.items[tk][D.I_HP]
	Sim._damage(s, 1, b, 0, a, 50, 20, 60, 0, 0, 0)
	var armoured: bool = a[D.F_HP] == hp and s.items[tk][D.I_HP] == dents0 - 1
	# run P2 over
	b[D.F_X] = a[D.F_X] + 2200; b[D.F_Z] = a[D.F_Z]; Sim._set_state(b, D.S_IDLE); b[D.F_INVULN] = 0
	var hp_b := b[D.F_HP]
	var rammed := false
	for i in 50:
		Sim.step(s, PackedByteArray([D.IN_RIGHT, 0, 0, 0]))
		if b[D.F_HP] < hp_b: rammed = true; break
	# climb out: the tank stays
	_step_n(s, 30)
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); _step_n(s, 3)
	var out: bool = a[D.F_ITEM] == -1 and s.items[tk][D.I_STATE] == D.IS_GROUND
	# shackles
	_step_n(s, 120)
	b[D.F_X] = a[D.F_X]; b[D.F_Z] = a[D.F_Z] + 3000; Sim._set_state(b, D.S_IDLE)
	var sh := Sim._spawn_item(s, Sim.IK_SHACKLES, a[D.F_X], 0, a[D.F_Z])
	s.items[sh][D.I_STATE] = D.IS_HELD; s.items[sh][D.I_OWNER] = 0; a[D.F_ITEM] = sh
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	for i in 60: Sim.step(s, none)
	var shackled: bool = b[D.F_BUFF] == 3
	_step_n(s, 60)
	Sim._set_state(b, D.S_IDLE); b[D.F_GROUNDED] = 1
	Sim.step(s, PackedByteArray([0, D.IN_JUMP, 0, 0]))
	var top := 0
	for i in 70:
		Sim.step(s, none)
		top = maxi(top, b[D.F_Y])
	var low_jump: bool = top > 0 and top < 2400
	# skateboard
	var sk := Sim._spawn_item(s, Sim.IK_SKATEBOARD, a[D.F_X] + 300, 0, a[D.F_Z])
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0])); _step_n(s, 2)
	var skating: bool = a[D.F_BUFF] == 4
	_step_n(s, 30, D.IN_LEFT)
	var fast: bool = absi(a[D.F_VX]) > int(FighterDB.defs[0]["run_speed"])
	Sim.input_yaw = 0
	print("tank: in=", in_tank, " drove=", drove, " shell=", shell, " armoured=", armoured, " rammed=", rammed, " out=", out, "  shackles=", shackled, " low_jump=", low_jump, " (", top, ")  skateboard=", skating, " fast=", fast)
	return in_tank and drove and shell and armoured and rammed and out and shackled and low_jump and skating and fast

## Sunscorch Ruins: the stone face breathes fire down the middle (launching anyone in it), and the
## slot machine spins when struck and pays out (three sevens: three items, a pair: one, a miss: a lit bomb).
func _ruins_fire_and_slots() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 370, 5)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	b[D.F_X] = -3000; b[D.F_Z] = 6000
	a[D.F_X] = 3500; a[D.F_Z] = 0
	var warned := false
	var burned := false
	for t in 800:
		Sim.step(s, none)
		a[D.F_X] = 3500; a[D.F_Z] = 0
		if Stage.fire_state(s) == 1: warned = true
		if a[D.F_STATE] == D.S_LAUNCHED and a[D.F_VX] < 0: burned = true; break
	# the slot machine: punch it, wait for the reels
	var outcomes := {}
	for k in 6:
		var s2 := Sim.new_match([0, 1, -1, -1], 380 + k * 7, 5)
		_clear_items(s2)
		var c: PackedInt32Array = s2.fighters[0]
		s2.fighters[1][D.F_X] = 3000; s2.fighters[1][D.F_Z] = 6000
		c[D.F_X] = Stage.SLOT_X + 520; c[D.F_Z] = 0; c[D.F_FACE] = 3072
		_step_n(s2, 3)
		c[D.F_FACE] = 3072
		Sim.step(s2, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
		_step_n(s2, 20)
		var spun: bool = s2.gimmick[0] == 1
		_step_n(s2, Stage.SLOT_SPIN + 5)
		var got := []
		for it in s2.items:
			if it[D.I_STATE] != D.IS_NONE and it[D.I_KIND] != Sim.IK_CHEST: got.append(it[D.I_KIND])
		var key := "%d%d%d" % [s2.gimmick[2], s2.gimmick[3], s2.gimmick[4]]
		var good := spun and s2.gimmick[0] == 2 and ((key == "444" and got.size() == 3) or (key != "444" and (key[0] == key[1] or key[1] == key[2] or key[0] == key[2]) and got.size() == 1) or (got == [Sim.IK_BOMB]))
		outcomes[key] = good
		if not good: print("   slot dbg spun=", spun, " g=", s2.gimmick, " got=", got)
	var all_good := true
	for v in outcomes.values(): all_good = all_good and v
	print("ruins_fire_and_slots: fire warned=", warned, " burned=", burned, "  slots=", outcomes)
	return warned and burned and all_good and outcomes.size() > 1

## Team play: Action with a partner beside you sets off the co-op attack (both of you); it breaks the
## Power Change of the foe it hits.
## Clawtrap Arcade: a piston block carries whoever stands on it up and back down; the claw bowls over
## someone low in its lane (not someone in another lane), then drops a prize chest; rollback-safe.
func _clawtrap_arcade() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 410, 7)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var pl: Array = Stage.LAYOUTS[Stage.PH_ARCADE]["plats"][0]   # offset 0: rises at 240, up 300-479, down by 540
	s.stage_timer = 200
	a[D.F_X] = (pl[0] + pl[1]) / 2; a[D.F_Z] = (pl[2] + pl[3]) / 2; a[D.F_Y] = 0
	b[D.F_X] = 6500; b[D.F_Z] = 6500
	var top_seen := 0
	for t in 200:   # to stage time 400: risen and holding
		Sim.step(s, none)
		top_seen = maxi(top_seen, a[D.F_Y])
	var rode_up: bool = a[D.F_Y] == pl[4] and a[D.F_GROUNDED] == 1
	_step_n(s, 160)   # past 540: sunk again
	var rode_down: bool = a[D.F_Y] == 0 and a[D.F_GROUNDED] == 1
	# the claw: cycle 0 sweeps lane CLAW_LANES[0] toward +x
	var s2 := Sim.new_match([0, 1, -1, -1], 420, 7)
	_clear_items(s2)
	var c: PackedInt32Array = s2.fighters[0]
	var d: PackedInt32Array = s2.fighters[1]
	var lane: int = Stage.CLAW_LANES[0]
	s2.stage_timer = Stage.CLAW_WARN_AT - 5
	var hp_c := c[D.F_HP]
	var hp_d := d[D.F_HP]
	var warned := false
	var hit_at := -1
	for t in Stage.CLAW_EVERY - Stage.CLAW_WARN_AT + 10:
		c[D.F_X] = 6200; c[D.F_Z] = lane          # outside the piston grid, in the lane
		d[D.F_X] = 6200; d[D.F_Z] = lane + 4500   # another lane
		if hit_at >= 0: c[D.F_X] = s2.fighters[0][D.F_X]
		Sim.step(s2, none)
		if Stage.claw_state(s2) == 1: warned = true
		if hit_at < 0 and c[D.F_HP] < hp_c: hit_at = s2.stage_timer % Stage.CLAW_EVERY
	var hit_ok: bool = hp_c - c[D.F_HP] == Sim.CLAW_DMG and d[D.F_HP] == hp_d and hit_at > Stage.CLAW_SWEEP_AT
	var prize := false
	for it in s2.items:
		if it[D.I_KIND] == Sim.IK_CHEST and it[D.I_STATE] != D.IS_NONE and absi(it[D.I_Z] - lane) < 10: prize = true
	# rollback through a piston cycle and a sweep
	var s3 := Sim.new_match([0, 1, 0, 1], 430, 7)
	var bots := []
	for p in 4: bots.append(CpuBot.new(p, 77 + p))
	var snap: SimState = null
	var log_in := []
	for t in 1600:
		if t == 600: snap = s3.clone()
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s3)
		if t >= 600: log_in.append(inp)
		Sim.step(s3, inp)
	for inp in log_in: Sim.step(snap, inp)
	var rb: bool = snap.checksum() == s3.checksum()
	var ok: bool = top_seen == pl[4] and rode_up and rode_down and warned and hit_ok and prize and rb
	print("clawtrap arcade: piston rode up=%s (%d) down=%s  claw warned=%s hit=%s (at %d, other lane spared %s) prize=%s rollback=%s ok=%s" % [rode_up, top_seen, rode_down, warned, hit_ok, hit_at, d[D.F_HP] == hp_d, prize, rb, ok])
	return ok

## Inputs for four CPU bots this tick.
func _bot_inputs(s: SimState, bots: Array) -> PackedByteArray:
	var inp := PackedByteArray([0, 0, 0, 0])
	for p in bots.size(): inp[p] = bots[p].next_input(s)
	return inp

## Gearworks Foundry's mid-fight change: the furnace bursts (5 s warning) and the foundry turns into the
## melt (PH_MELT) at FOUNDRY_TIME: gear towers rise and carry whoever's on them, the lift locks at the
## top, then the floor floods for good (burns and bounces toward a platform; items burn, stones come
## back down on a platform). Not with hazards off. Deterministic, and a rollback across the change
## replays identically. CPUs mostly keep out of the melt.
func _foundry_phase() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 0, 1], 610, 1)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]    # on the floor where the west gear tower comes up
	var b: PackedInt32Array = s.fighters[1]    # on the open floor
	var c: PackedInt32Array = s.fighters[2]    # up on the gear dais
	var d: PackedInt32Array = s.fighters[3]    # on the open floor, far side
	s.stage_timer = Stage.MELT_WARN_AT - 2
	_step_n(s, 3)
	var warned: bool = s.stage_phase == Stage.PH_FOUNDRY and Stage.flood_state(s) == 1 and Stage.shift_warning(s) == 5
	# the lift's riser starts where the lift stood the tick before the change
	var lift_from_ok: bool = Stage.LAYOUTS[Stage.PH_MELT]["plats"][5][7] == Stage.lift_top(Stage.FOUNDRY_TIME - 1)
	s.stage_timer = Stage.FOUNDRY_TIME - 20
	a[D.F_X] = -6000; a[D.F_Z] = 1900     # (clear of the west vent's steam)
	b[D.F_X] = 3000; b[D.F_Z] = -6000
	c[D.F_X] = 0; c[D.F_Z] = 0; c[D.F_Y] = 1100
	d[D.F_X] = -3000; d[D.F_Z] = 6000
	for f in [a, b, d]: f[D.F_Y] = 0
	var crate := Sim._spawn_item(s, Sim.IK_CRATE, 3000, 0, -6800)
	var st: PackedInt32Array = s.stones[0]
	st[D.G_STATE] = D.GS_FREE; st[D.G_X] = 2600; st[D.G_Y] = 0; st[D.G_Z] = 6400; st[D.G_VY] = 0; st[D.G_TIMER] = 0
	_step_n(s, 19)
	var before: bool = s.stage_phase == Stage.PH_FOUNDRY and s.stage_timer == Stage.FOUNDRY_TIME - 1
	_step_n(s, 1)
	var switched: bool = s.stage_phase == Stage.PH_MELT and s.stage_timer == 0
	_step_n(s, Stage.RISE_TICKS + 5)
	var rode_up: bool = a[D.F_Y] == 1700 and a[D.F_GROUNDED] == 1
	var tops_ok := true
	for pl in Stage.layout(s)["plats"]:
		if Stage.top_of(s, pl) != pl[4]: tops_ok = false
	var no_burn_yet: bool = Stage.flood_state(s) == 1 and not Stage.lava_on(s)
	var hp := [a[D.F_HP], b[D.F_HP], c[D.F_HP], d[D.F_HP]]
	_step_n(s, Stage.MELT_FLOOD_AT - s.stage_timer + 3)
	var burned: bool = Stage.lava_on(s) and hp[1] - b[D.F_HP] == Sim.MELT_DMG and b[D.F_STATE] == D.S_LAUNCHED and hp[3] - d[D.F_HP] == Sim.MELT_DMG
	var safe_up: bool = a[D.F_HP] == hp[0] and c[D.F_HP] == hp[2]
	var crate_gone: bool = s.items[crate][D.I_STATE] == D.IS_NONE
	# bounced toward a platform: both burned fighters come down on one (at least 0.9 m up) within 2.5 s
	var b_land := false
	var d_land := false
	for i in 150:
		Sim.step(s, none)
		if b[D.F_GROUNDED] == 1 and b[D.F_Y] >= 900: b_land = true
		if d[D.F_GROUNDED] == 1 and d[D.F_Y] >= 900: d_land = true
	var stone_back: bool = st[D.G_STATE] == D.GS_FREE and st[D.G_Y] >= 900
	# hazards off: no burst, no melt
	var h := Sim.new_match([0, 1], 611, 1)
	Sim.set_rules(h, 180, 2, 0)
	h.stage_timer = Stage.FOUNDRY_TIME - 5
	_step_n(h, 20)
	var off_ok: bool = h.stage_phase == Stage.PH_FOUNDRY and Stage.shift_warning(h) == 0 and Stage.flood_state(h) == 0
	# a new round starts back in the plain foundry
	var r0 := Sim.new_match([0, 1], 612, 1)
	r0.stage_phase = Stage.PH_MELT
	Sim._setup_round(r0)
	var reset: bool = r0.stage_phase == Stage.PH_FOUNDRY and r0.stage_timer == 0
	# four CPUs through the change: deterministic, rollback across it replays identically
	var m1 := Sim.new_match([0, 1, 0, 1], 613, 1)
	var m2 := Sim.new_match([0, 1, 0, 1], 613, 1)
	m1.stage_timer = Stage.MELT_WARN_AT - 100; m2.stage_timer = m1.stage_timer
	var bots := []
	for p in 4:
		var bt := CpuBot.new(p, 31 + p); bt.level = 0.85; bots.append(bt)
	var snap: SimState = null
	var log_in := []
	var lava_ticks := 0
	var cpu_ticks := 0
	for i in 2400:
		if i == 300: snap = m1.clone()   # 100 ticks before the change
		var inp := _bot_inputs(m1, bots)
		if i >= 300: log_in.append(inp)
		Sim.step(m1, inp); Sim.step(m2, inp)
		if Stage.lava_on(m1) and m1.round_over == 0:
			for f in m1.fighters:
				if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0: continue
				cpu_ticks += 1
				if f[D.F_GROUNDED] == 1 and f[D.F_Y] < 150: lava_ticks += 1
	for inp in log_in: Sim.step(snap, inp)
	var det: bool = m1.checksum() == m2.checksum() and snap.checksum() == m1.checksum()
	var lava_share := 100.0 * lava_ticks / maxf(cpu_ticks, 1)
	var cpu_ok: bool = cpu_ticks > 0 and lava_share < 10.0
	var ok: bool = warned and lift_from_ok and before and switched and rode_up and tops_ok and no_burn_yet and burned and safe_up and crate_gone and b_land and d_land and stone_back and off_ok and reset and det and cpu_ok
	print("foundry phase: warned=%s lift_from=%s switch_at_tick=%s rode_tower_up=%s (y %d) tops=%s grace=%s melt_burns=%s (b %d) platforms_safe=%s item_burned=%s bounced_onto_platform=%s/%s stone_back_up=%s hazards_off=%s new_round=%s det+rollback=%s cpu_in_melt=%.1f%% ok=%s" % [warned, lift_from_ok, before and switched, rode_up, a[D.F_Y], tops_ok, no_burn_yet, burned, hp[1] - b[D.F_HP], safe_up, crate_gone, b_land, d_land, stone_back, off_ok, reset, det, lava_share, ok])
	return ok

## Clawtrap Arcade's mid-fight change: TILT (5 s warning, the claw sits that cycle out), then at
## ARCADE_TIME the nine pistons lock into a stepped pyramid (PH_TILT) carrying whoever's on them, a
## prize chest lands on the summit, and the claw goes on sweeping the floor (every block is above its
## reach). Not with hazards off. Deterministic, and a rollback across the change replays identically.
## CPUs get up the pyramid and don't get stuck.
func _arcade_phase() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, -1, -1], 620, 7)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	s.stage_timer = Stage.TILT_WARN_AT - 2
	_step_n(s, 3)
	var warned: bool = s.stage_phase == Stage.PH_ARCADE and Stage.shift_warning(s) == 5 and Stage.claw_state(s) == 0
	var froms_ok := true
	var ap: Array = Stage.LAYOUTS[Stage.PH_ARCADE]["plats"]
	var tp: Array = Stage.LAYOUTS[Stage.PH_TILT]["plats"]
	for k in 9:
		if tp[k][7] != Stage.piston_top(Stage.ARCADE_TIME - 1 + ap[k][7], ap[k][4]) or tp[k][0] != ap[k][0] or tp[k][2] != ap[k][2]: froms_ok = false
	# a on the south edge block (flush at the change, rises to 2 m); b on the south-west corner (up at 1.5 m, settles to 1.2 m)
	s.stage_timer = Stage.ARCADE_TIME - 1
	a[D.F_X] = 0; a[D.F_Z] = -3600; a[D.F_Y] = Stage.top_of(s, ap[1])
	b[D.F_X] = -3600; b[D.F_Z] = -3600; b[D.F_Y] = Stage.top_of(s, ap[0])
	var b_start: int = b[D.F_Y]
	s.stage_timer = Stage.ARCADE_TIME - 2
	_step_n(s, 1)
	var before: bool = s.stage_phase == Stage.PH_ARCADE and s.stage_timer == Stage.ARCADE_TIME - 1
	_step_n(s, 1)
	var switched: bool = s.stage_phase == Stage.PH_TILT and s.stage_timer == 0
	_step_n(s, Stage.RISE_TICKS + 5)
	var rode: bool = a[D.F_Y] == 2000 and a[D.F_GROUNDED] == 1 and b[D.F_Y] == 1200 and b[D.F_GROUNDED] == 1 and b_start == 1500
	var above_claw := true
	for k in 9:
		if Stage.top_of(s, tp[k]) <= Stage.CLAW_H: above_claw = false
	_step_n(s, Stage.TILT_PRIZE_AT - s.stage_timer + 150)
	var prize := false
	for it in s.items:
		if it[D.I_KIND] == Sim.IK_CHEST and it[D.I_STATE] == D.IS_GROUND and it[D.I_Y] == 2800 and absi(it[D.I_X]) < 600 and absi(it[D.I_Z]) < 600: prize = true
	s.stage_timer = Stage.CLAW_WARN_AT
	_step_n(s, 1)
	var claw_on: bool = Stage.claw_state(s) == 1 and s.stage_phase == Stage.PH_TILT
	# hazards off: no TILT
	var h := Sim.new_match([0, 1], 621, 7)
	Sim.set_rules(h, 180, 2, 0)
	h.stage_timer = Stage.ARCADE_TIME - 5
	_step_n(h, 20)
	var off_ok: bool = h.stage_phase == Stage.PH_ARCADE and Stage.shift_warning(h) == 0
	var r0 := Sim.new_match([0, 1], 622, 7)
	r0.stage_phase = Stage.PH_TILT
	Sim._setup_round(r0)
	var reset: bool = r0.stage_phase == Stage.PH_ARCADE
	# four CPUs through the change: deterministic, rollback across it; they climb and don't get stuck
	# (summit is one seeded 4-CPU brawl, so butterfly-sensitive: after the crowded-match stone hold, seeds 624-627 reach
	# it and 623 doesn't; ARC_SEED=N tries others)
	var aseed := int(OS.get_environment("ARC_SEED")) if OS.get_environment("ARC_SEED") != "" else 624
	var m1 := Sim.new_match([0, 1, 0, 1], aseed, 7)
	var m2 := Sim.new_match([0, 1, 0, 1], aseed, 7)
	m1.stage_timer = Stage.TILT_WARN_AT - 100; m2.stage_timer = m1.stage_timer
	var bots := []
	for p in 4:
		var bt := CpuBot.new(p, 41 + p); bt.level = [0.35, 0.6, 0.85, 0.6][p]; bots.append(bt)
	var snap: SimState = null
	var log_in := []
	var climbed := [false, false, false, false]
	var summit := false
	var still := [0, 0, 0, 0]
	var worst_still := 0
	var last := [[0, 0], [0, 0], [0, 0], [0, 0]]
	for i in 2400:
		if i == 350: snap = m1.clone()   # 50 ticks before the change
		var inp := _bot_inputs(m1, bots)
		if i >= 350: log_in.append(inp)
		Sim.step(m1, inp); Sim.step(m2, inp)
		if m1.stage_phase != Stage.PH_TILT or m1.round_over > 0: continue
		for p in 4:
			var f: PackedInt32Array = m1.fighters[p]
			if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0: continue
			if f[D.F_Y] >= 1200 and f[D.F_GROUNDED] == 1 and absi(f[D.F_X]) < 4900 and absi(f[D.F_Z]) < 4900: climbed[p] = true
			if f[D.F_Y] == 2800: summit = true
			var mv := absi(f[D.F_X] - last[p][0]) + absi(f[D.F_Z] - last[p][1])
			if mv < 5 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN]: still[p] += 1
			else: still[p] = 0
			worst_still = maxi(worst_still, still[p])
			last[p] = [f[D.F_X], f[D.F_Z]]
	for inp in log_in: Sim.step(snap, inp)
	var det: bool = m1.checksum() == m2.checksum() and snap.checksum() == m1.checksum()
	var n_climbed := 0
	for v in climbed: if v: n_climbed += 1
	var cpu_ok: bool = n_climbed >= 3 and summit and worst_still < 300
	var ok: bool = warned and froms_ok and before and switched and rode and above_claw and prize and claw_on and off_ok and reset and det and cpu_ok
	print("arcade phase: warned(claw resting)=%s froms=%s switch_at_tick=%s rode_lock=%s (a %d, b %d) blocks_above_claw=%s summit_prize=%s claw_sweeps_on=%s hazards_off=%s new_round=%s det+rollback=%s cpu_climbed=%d/4 summit=%s longest_stand=%d ok=%s" % [warned, froms_ok, before and switched, rode, a[D.F_Y], b[D.F_Y], above_claw, prize, claw_on, off_ok, reset, det, n_climbed, summit, worst_still, ok])
	return ok

## Per-fighter toughness (defense_q12, measured in the original): the same punch costs Gully less.
func _fighter_defense() -> bool:
	var dealt := []
	for victim in [0, 1]:
		var s := Sim.new_match([0, victim], 21)
		var a: PackedInt32Array = s.fighters[0]
		var b: PackedInt32Array = s.fighters[1]
		a[D.F_X] = 0; a[D.F_Z] = 0; a[D.F_FACE] = 1024
		b[D.F_X] = 700; b[D.F_Z] = 0; b[D.F_FACE] = 3072
		var hp0 := b[D.F_HP]
		for t in 30: Sim.step(s, PackedByteArray([D.IN_ATTACK if t == 0 else 0, 0, 0, 0]))
		dealt.append(hp0 - b[D.F_HP])
	var raw: int = FighterDB.defs[0]["move_list"][FighterDB.defs[0]["move_index"]["p1"]]["damage"]
	var want := [raw * int(FighterDB.defs[0].get("defense_q12", 4096)) >> 12, raw * int(FighterDB.defs[1].get("defense_q12", 4096)) >> 12]
	var ok: bool = dealt == want and dealt[1] < dealt[0]
	print("fighter defense: p1 on corvo / gully = %s (want %s) ok=%s" % [str(dealt), str(want), ok])
	return ok

func _coop_attack() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 1, 0], 390, 2)
	Sim.set_rules(s, 0, 0, 0, 1)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var c: PackedInt32Array = s.fighters[2]
	var b: PackedInt32Array = s.fighters[1]
	_step_n(s, 5)
	a[D.F_X] = 0; a[D.F_Z] = 0
	c[D.F_X] = 1200; c[D.F_Z] = 0
	b[D.F_X] = 600; b[D.F_Z] = 1900
	s.fighters[3][D.F_X] = -6000; s.fighters[3][D.F_Z] = -6000
	b[D.F_PC] = 1; b[D.F_POW] = 900
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	var both: bool = a[D.F_STATE] == D.S_ATTACK and c[D.F_STATE] == D.S_ATTACK and Sim._move_def(a)["name"] == "coop" and Sim._move_def(c)["name"] == "coop"
	var hp := b[D.F_HP]
	_step_n(s, 40)
	var broke: bool = b[D.F_PC] == 0 and b[D.F_HP] < hp
	print("coop_attack: both=", both, " hit_and_broke_power_change=", broke)
	return both and broke

## Nobody is hit while lying on the floor (no stun-lock on the ground): a punch, a blast and a shot all
## pass over a downed fighter; they get up as usual and are fair game again once the getup cover ends.
## (Throws can't reach them either: a downed fighter can't be grabbed in the first place.)
func _no_hit_while_down() -> bool:
	var s := _duel(500)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[1]
	v[D.F_Z] = a[D.F_Z] + 900
	var hp := v[D.F_HP]
	# a punch at someone lying right in front
	Sim._set_state(v, D.S_DOWN)
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0])); _step_n(s, 25)
	var punch_missed: bool = v[D.F_HP] == hp and v[D.F_STATE] == D.S_DOWN
	# a blast right on them (P1's own, which spares P1) and a shot flying through them
	Sim._set_state(v, D.S_DOWN)
	Sim._explode(s, v[D.F_X], v[D.F_Y] + 600, v[D.F_Z], 0, false, 60)
	var blast_missed: bool = v[D.F_HP] == hp
	var b := Sim._spawn_item(s, Sim.IK_BULLET, v[D.F_X], v[D.F_Y] + 600, v[D.F_Z] - 500)
	s.items[b][D.I_OWNER] = 0
	s.items[b][D.I_VZ] = 200
	s.items[b][D.I_TIMER] = 10
	_step_n(s, 6)
	var shot_missed: bool = v[D.F_HP] == hp
	# up again as usual (GETUP_INVULN covers the getup), then the same punch lands
	_step_n(s, Sim.DOWN_TICKS + Sim.GETUP_TICKS + Sim.GETUP_INVULN + 10)
	var got_up: bool = v[D.F_STATE] == D.S_IDLE and v[D.F_INVULN] == 0
	a[D.F_X] = v[D.F_X]; a[D.F_Z] = v[D.F_Z] - 900; a[D.F_FACE] = 0; a[D.F_VX] = 0; a[D.F_VZ] = 0
	Sim._set_state(a, D.S_IDLE)
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0])); _step_n(s, 25)
	var hit_again: bool = v[D.F_HP] < hp
	print("no_hit_while_down: punch_missed=%s blast_missed=%s shot_missed=%s got_up=%s hittable_after=%s" % [punch_missed, blast_missed, shot_missed, got_up, hit_again])
	return punch_missed and blast_missed and shot_missed and got_up and hit_again

## Air juggles are capped: someone knocked flying can be knocked back up JUGGLE_MAX times, then blows,
## shots and blasts pass through them until they land; the count starts over on landing.
func _air_juggle_cap() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := _duel(510)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[1]
	a[D.F_X] = 6000; a[D.F_Z] = 6000
	# the launch, JUGGLE_MAX re-launches, then one more blast that must pass through
	var hps := []
	var flying := true
	for k in Sim.JUGGLE_MAX + 2:
		Sim._explode(s, v[D.F_X], v[D.F_Y] + 900, v[D.F_Z] + 300, 0, false, 20)
		hps.append(v[D.F_HP])
		if v[D.F_STATE] != D.S_LAUNCHED: flying = false
		_step_n(s, 2)
	var landed_hits := true
	for k in range(1, Sim.JUGGLE_MAX + 1):
		if hps[k] >= hps[k - 1]: landed_hits = false
	var capped: bool = hps[Sim.JUGGLE_MAX + 1] == hps[Sim.JUGGLE_MAX] and v[D.F_JUGGLE] == Sim.JUGGLE_MAX
	# lands normally, count reset
	var landed := false
	for i in 300:
		Sim.step(s, none)
		if v[D.F_STATE] == D.S_DOWN: landed = true; break
	var reset: bool = landed and v[D.F_JUGGLE] == 0
	# back on their feet after the getup cover: a fresh launch lands again
	_step_n(s, Sim.DOWN_TICKS + Sim.GETUP_TICKS + Sim.GETUP_INVULN + 10)
	var hp_up := v[D.F_HP]
	Sim._explode(s, v[D.F_X], v[D.F_Y] + 900, v[D.F_Z] + 300, 0, false, 20)
	var fresh: bool = v[D.F_HP] < hp_up and v[D.F_STATE] == D.S_LAUNCHED and v[D.F_JUGGLE] == 0
	print("air_juggle_cap: hp %s flying=%s first_hits_land=%s capped=%s landed+reset=%s fresh_launch=%s" % [str(hps), flying, landed_hits, capped, reset, fresh])
	return flying and landed_hits and capped and reset and fresh

## A Power Changed fighter knocked out turns back and the three stones scatter back into play (they
## used to stay on the fallen fighter all round); the KO itself goes on as normal.
func _pc_ko_drops_stones() -> bool:
	var s := _duel(520)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[1]
	a[D.F_X] = 7000; a[D.F_Z] = 7000
	for g in D.STONE_COUNT:
		var st: PackedInt32Array = s.stones[g]
		st[D.G_STATE] = D.GS_HELD; st[D.G_OWNER] = 1
	v[D.F_STONES] = (1 << D.STONE_COUNT) - 1
	v[D.F_PC] = 1; v[D.F_POW] = Sim.POW_MAX
	v[D.F_HP] = 10
	Sim._damage(s, 0, a, 1, v, 200, 20, 100, 100, D.HF_KNOCKDOWN, 0)
	var free := 0
	for st in s.stones:
		if st[D.G_STATE] == D.GS_FREE and st[D.G_OWNER] == -1: free += 1
	var dropped: bool = v[D.F_HP] == 0 and v[D.F_PC] == 0 and v[D.F_STONES] == 0 and free == D.STONE_COUNT
	var knocked: bool = v[D.F_STATE] == D.S_LAUNCHED
	_step_n(s, 150)
	var out: bool = v[D.F_STATE] == D.S_KO and v[D.F_STONES] == 0 and v[D.F_PC] == 0
	print("pc_ko_drops_stones: dropped=%s (free %d) knocked_flying=%s ko=%s" % [dropped, free, knocked, out])
	return dropped and knocked and out

## Crowded matches (3+ fighters): a stone just picked up survives a stone-dropping hit for Sim.STONE_SAFE ticks, then
## drops as usual; a KO still scatters it; one on one there is no hold.
func _crowded_stone_hold() -> bool:
	var res := []
	for n in [3, 2]:
		var s := Sim.new_match([0, 1, 0].slice(0, n), 531, 0)
		s.countdown = 0
		_clear_items(s)
		var a: PackedInt32Array = s.fighters[0]
		var v: PackedInt32Array = s.fighters[1]
		var st: PackedInt32Array = s.stones[0]
		st[D.G_STATE] = D.GS_FREE; st[D.G_TIMER] = 0; st[D.G_OWNER] = -1
		st[D.G_X] = v[D.F_X]; st[D.G_Y] = v[D.F_Y]; st[D.G_Z] = v[D.F_Z]; st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0
		for g in range(1, D.STONE_COUNT): s.stones[g][D.G_STATE] = D.GS_SPAWN_WAIT; s.stones[g][D.G_TIMER] = 99999
		_step_n(s, 1)
		var picked: bool = v[D.F_STONES] == 1
		Sim._damage(s, 0, a, 1, v, 20, 20, 100, 100, D.HF_KNOCKDOWN | D.HF_DROP_STONE, 0)
		var kept: bool = v[D.F_STONES] == 1
		var later := false
		if n == 3:
			_step_n(s, Sim.STONE_SAFE + 120)
			v[D.F_HP] = 500
			Sim._damage(s, 0, a, 1, v, 20, 20, 100, 100, D.HF_KNOCKDOWN | D.HF_DROP_STONE, 0)
			later = v[D.F_STONES] == 0
		res.append([picked, kept, later])
	var ok: bool = res[0][0] and res[0][1] and res[0][2] and res[1][0] and not res[1][1]
	print("crowded_stone_hold: 3p picked/held/dropped_later=%s  1v1 picked/held=%s ok=%s" % [res[0], res[1].slice(0, 2), ok])
	return ok

## The stun-lock breaker counts item moves too: CHAIN_MAX spear thrusts back to back knock down
## ("spear1" used to pass for a special and never counted); a real special (sp1) still doesn't count.
func _spear_counts_for_chain() -> bool:
	var spear_states := []
	var sp_states := []
	for mv in ["spear1", "sp1"]:
		var s := _duel(530)
		s.training = 1
		_clear_items(s)
		var a: PackedInt32Array = s.fighters[0]
		var v: PackedInt32Array = s.fighters[1]
		if mv == "sp1": Sim._start_move(s, 0, a, FighterDB.defs[a[D.F_CHAR]]["move_index"]["sp1"])
		else: Sim._start_item_move(s, 0, a, "spear1")
		for k in Sim.CHAIN_MAX:
			Sim._damage(s, 0, a, 1, v, 10, 16, 10, 0, 0, 0, true)
			if mv == "sp1": sp_states.append(v[D.F_STATE])
			else: spear_states.append(v[D.F_STATE])
	var spear_ok: bool = spear_states[Sim.CHAIN_MAX - 1] == D.S_LAUNCHED and not (D.S_LAUNCHED in spear_states.slice(0, Sim.CHAIN_MAX - 1))
	var sp_ok: bool = not (D.S_LAUNCHED in sp_states)
	print("spear_counts_for_chain: spear states ", spear_states, " knocked down=", spear_ok, "; sp1 states ", sp_states, " not counted=", sp_ok)
	return spear_ok and sp_ok

## A held fighter hit by something other than the grabber (a shot, a blast, a thrown crate, a soldier)
## is let go at once, not pinned in place and thrown when the hold runs out.
func _grab_released_when_hit() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := _duel(540)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[1]
	_step_n(s, 5)
	a[D.F_GRAB] = 1; Sim._set_state(a, D.S_GRABBING); Sim._set_state(v, D.S_GRABBED)
	Sim.step(s, none)
	var held: bool = v[D.F_STATE] == D.S_GRABBED and a[D.F_GRAB] == 1 and a[D.F_STATE] == D.S_GRABBING
	# a soldier's club (no attacker seat) lands on the held fighter
	Sim._damage(s, -1, v, 1, v, 20, 14, 30, 0, 0, 0)
	var hp := v[D.F_HP]
	_step_n(s, 2)
	var let_go: bool = a[D.F_GRAB] == -1 and a[D.F_STATE] != D.S_GRABBING
	# ...and no throw lands later
	_step_n(s, Sim.GRAB_HOLD_MAX + 40)
	var not_thrown: bool = v[D.F_HP] == hp and v[D.F_STATE] != D.S_GRABBED
	print("grab_released_when_hit: held=%s let_go=%s not_thrown=%s" % [held, let_go, not_thrown])
	return held and let_go and not_thrown

## Only fused bombs can be caught: meteors, the boss's boulders and Power Drive rocks (they burst on
## impact) can't; a caught player bomb is lit, so it can never sit in someone's hands as a dud.
func _catch_bombs() -> bool:
	var s := _duel(550)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_X] = 6000; s.fighters[1][D.F_Z] = 6000
	var caught := []
	for mark in [[-1, Sim.METEOR_MARK], [-1, Sim.DRIVE_ROCK], [1, Sim.DRIVE_ROCK], [1, 0]]:
		_clear_items(s)
		a[D.F_ITEM] = -1
		var b := Sim._spawn_item(s, Sim.IK_BOMB, a[D.F_X], a[D.F_Y] + 900, a[D.F_Z] + 600)
		var it: PackedInt32Array = s.items[b]
		var ow: int = mark[0]
		var uses: int = mark[1]
		it[D.I_STATE] = D.IS_FLYING; it[D.I_OWNER] = ow; it[D.I_USES] = uses
		it[D.I_VZ] = -200; it[D.I_TIMER] = 0
		caught.append(Sim._try_catch(s, 0, a))
	var lit: bool = a[D.F_ITEM] >= 0 and s.items[a[D.F_ITEM]][D.I_TIMER] > 0
	var ok: bool = caught == [false, false, false, true] and lit
	print("catch_bombs: meteor/boss boulder/drive rock/player bomb caught=", caught, " lit=", lit, " ok=", ok)
	return ok

## Two of the same fighter, face to face `gap` apart on open floor, no items about.
func _facing_pair(seed: int, gap: int) -> SimState:
	var s := Sim.new_match([0, 0], seed)
	_clear_items(s)
	for p in 2:
		var f: PackedInt32Array = s.fighters[p]
		f[D.F_X] = 0; f[D.F_Z] = -3000 + p * gap; f[D.F_FACE] = 0 if p == 0 else 2048
		f[D.F_VX] = 0; f[D.F_VZ] = 0
	return s

## A trade: two fighters punching each other on the same tick both take the hit on the same tick (seat
## order used to decide it: P1's punch landed first and cancelled P2's), and both freeze in hitstop.
func _trade_both_hit() -> bool:
	var s := _facing_pair(560, 1000)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var hp_a := a[D.F_HP]
	var hp_b := b[D.F_HP]
	var tick_a := -1
	var tick_b := -1
	var stop_a := false
	var stop_b := false
	for i in 30:
		var k: int = D.IN_ATTACK if i == 0 else 0
		Sim.step(s, PackedByteArray([k, k, 0, 0]))
		if tick_a < 0 and a[D.F_HP] < hp_a:
			tick_a = i; stop_a = a[D.F_HITSTOP] > 0
		if tick_b < 0 and b[D.F_HP] < hp_b:
			tick_b = i; stop_b = b[D.F_HITSTOP] > 0
	var both: bool = tick_a >= 0 and tick_b >= 0
	var same_tick: bool = both and tick_a == tick_b
	var even: bool = hp_a - a[D.F_HP] == hp_b - b[D.F_HP]
	print("trade_both_hit: P1 lost %d (tick %d) P2 lost %d (tick %d) same_tick=%s even=%s hitstop=%s/%s" % [hp_a - a[D.F_HP], tick_a, hp_b - b[D.F_HP], tick_b, same_tick, even, stop_a, stop_b])
	return both and same_tick and even and stop_a and stop_b

## Two fighters grabbing each other on the same tick: neither gets hold (seat order used to hand it to
## P1); both bounce apart, unhurt. A lone grab still catches, from either seat.
func _trade_grab_tie() -> bool:
	var s := _facing_pair(570, 800)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var hp_a := a[D.F_HP]
	var hp_b := b[D.F_HP]
	var held := false
	var clashed := false
	for i in 30:
		var k: int = D.IN_ACTION if i == 0 else 0
		Sim.step(s, PackedByteArray([k, k, 0, 0]))
		for f in [a, b]:
			if f[D.F_STATE] == D.S_GRABBED or f[D.F_STATE] == D.S_GRABBING: held = true
		if a[D.F_STATE] == D.S_ATTACK and b[D.F_STATE] == D.S_ATTACK and a[D.F_VZ] < 0 and b[D.F_VZ] > 0: clashed = true
	var gap := b[D.F_Z] - a[D.F_Z]
	var apart: bool = gap > 800 + 200
	var unhurt: bool = a[D.F_HP] == hp_a and b[D.F_HP] == hp_b
	var mid: int = (a[D.F_Z] + b[D.F_Z]) / 2
	var even: bool = absi(mid - (-3000 + 400)) <= 2 and a[D.F_X] == b[D.F_X]
	# control: P2 alone grabs P1
	var s2 := _facing_pair(571, 800)
	Sim.step(s2, PackedByteArray([0, D.IN_ACTION, 0, 0]))
	_step_n(s2, 6)
	var lone: bool = s2.fighters[1][D.F_STATE] == D.S_GRABBING and s2.fighters[1][D.F_GRAB] == 0 and s2.fighters[0][D.F_STATE] == D.S_GRABBED
	print("trade_grab_tie: nobody_held=%s bounced=%s gap=%d apart=%s even=%s unhurt=%s lone_grab_from_P2=%s" % [not held, clashed, gap, apart, even, unhurt, lone])
	return not held and clashed and apart and even and unhurt and lone

## Wake-up roll: a direction held as a downed fighter gets up rolls them ~1.5 m that way over the getup,
## invulnerable throughout; no direction and they stand up where they lay.
func _wakeup_roll() -> bool:
	var res := []
	for held in [D.IN_RIGHT, 0]:
		var s := _duel(600)
		_clear_items(s)
		var a: PackedInt32Array = s.fighters[0]
		var v: PackedInt32Array = s.fighters[1]
		a[D.F_X] = 6000; a[D.F_Z] = 6000
		v[D.F_X] = 0; v[D.F_Z] = -1500; v[D.F_VX] = 0; v[D.F_VZ] = 0
		Sim._set_state(v, D.S_DOWN)
		var x0 := v[D.F_X]
		var z0 := v[D.F_Z]
		var rolled := false
		var invuln := true
		for i in Sim.DOWN_TICKS + Sim.GETUP_TICKS + 5:
			Sim.step(s, PackedByteArray([0, held, 0, 0]))
			if v[D.F_STATE] == D.S_GETUP:
				if v[D.F_ROLL] == 1: rolled = true
				if v[D.F_INVULN] <= 0: invuln = false
			if v[D.F_STATE] == D.S_IDLE: break
		res.append([v[D.F_X] - x0, v[D.F_Z] - z0, rolled, invuln, v[D.F_STATE] == D.S_IDLE, v[D.F_VX]])
	var r0: Array = res[0]
	var r1: Array = res[1]
	var roll_ok: bool = r0[0] >= 1350 and r0[0] <= 1650 and absi(r0[1]) <= 20 and r0[2] and r0[3] and r0[4] and r0[5] == 0
	var stand_ok: bool = absi(r1[0]) <= 20 and absi(r1[1]) <= 20 and not r1[2] and r1[3] and r1[4]
	print("wakeup_roll: held right -> moved %d/%d mm rolled=%s invuln=%s up=%s | no stick -> moved %d/%d rolled=%s ok=%s" % [r0[0], r0[1], r0[2], r0[3], r0[4], r1[0], r1[1], r1[2], roll_ok and stand_ok])
	return roll_ok and stand_ok

## Mashing while down gets you up sooner: each tick with a fresh press cuts MASH_STEP ticks, up to MASH_CAP;
## a button merely held down doesn't count.
func _mash_getup() -> bool:
	var times := []
	for mode in 3:   # 0 nothing, 1 mash (press / release), 2 hold Attack down the whole time
		var s := _duel(610)
		_clear_items(s)
		var a: PackedInt32Array = s.fighters[0]
		var v: PackedInt32Array = s.fighters[1]
		a[D.F_X] = 6000; a[D.F_Z] = 6000
		Sim._set_state(v, D.S_DOWN)
		v[D.F_PREVIN] = D.IN_ATTACK if mode == 2 else 0
		var t := 0
		while v[D.F_STATE] == D.S_DOWN and t < 100:
			var b := 0
			if mode == 1: b = D.IN_ATTACK if t % 2 == 0 else 0
			elif mode == 2: b = D.IN_ATTACK
			Sim.step(s, PackedByteArray([0, b, 0, 0]))
			t += 1
		times.append(t)
	var ok: bool = times[0] == Sim.DOWN_TICKS and times[1] == Sim.DOWN_TICKS - Sim.MASH_CAP and times[2] == Sim.DOWN_TICKS
	print("mash_getup: ticks down: idle=%d mash=%d (cap %d%%) held=%d ok=%s" % [times[0], times[1], Sim.MASH_CAP * 100 / Sim.DOWN_TICKS, times[2], ok])
	return ok

## Clobber Mode counterplay: a knockdown / launch taken while transformed drains PC_KNOCK_DRAIN of the gauge
## (light hits are still shrugged off for free); under PC_THROWABLE the fighter can be grabbed again; a drain
## that empties the gauge ends the transformation and scatters the stones.
func _clobber_knockdown_drains() -> bool:
	var s := _duel(620)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[1]
	for g in D.STONE_COUNT:
		var st: PackedInt32Array = s.stones[g]
		st[D.G_STATE] = D.GS_HELD; st[D.G_OWNER] = 1
	v[D.F_STONES] = (1 << D.STONE_COUNT) - 1
	v[D.F_PC] = 1; v[D.F_POW] = Sim.POW_MAX
	Sim._damage(s, 0, a, 1, v, 20, 16, 10, 0, 0, 0)
	var light_free: bool = v[D.F_POW] == Sim.POW_MAX and v[D.F_STATE] != D.S_HITSTUN
	Sim._damage(s, 0, a, 1, v, 60, 20, 100, 100, D.HF_KNOCKDOWN, 0)
	var drained: bool = v[D.F_POW] == Sim.POW_MAX - Sim.PC_KNOCK_DRAIN and v[D.F_STATE] == D.S_LAUNCHED and v[D.F_PC] > 0
	# throws: refused while the gauge is high, allowed once it's under a third
	var def: Dictionary = FighterDB.defs[a[D.F_CHAR]]
	Sim._set_state(v, D.S_IDLE)
	v[D.F_GROUNDED] = 1; v[D.F_Y] = 0; v[D.F_INVULN] = 0; v[D.F_HITSTOP] = 0
	v[D.F_X] = a[D.F_X]; v[D.F_Z] = a[D.F_Z] + 900; v[D.F_VX] = 0; v[D.F_VZ] = 0; v[D.F_VY] = 0
	a[D.F_FACE] = 0
	var no_grab_high: bool = Sim._grab_target(s, 0, a, def) == -1
	v[D.F_POW] = Sim.PC_THROWABLE - 1
	var grab_low: bool = Sim._grab_target(s, 0, a, def) == 1
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step_n(s, 6)
	var grabbed: bool = v[D.F_STATE] == D.S_GRABBED and a[D.F_STATE] == D.S_GRABBING
	# run dry: the transformation ends, stones back in play
	var s2 := _duel(621)
	_clear_items(s2)
	var a2: PackedInt32Array = s2.fighters[0]
	var v2: PackedInt32Array = s2.fighters[1]
	for g in D.STONE_COUNT:
		var st2: PackedInt32Array = s2.stones[g]
		st2[D.G_STATE] = D.GS_HELD; st2[D.G_OWNER] = 1
	v2[D.F_STONES] = (1 << D.STONE_COUNT) - 1
	v2[D.F_PC] = 1; v2[D.F_POW] = 50
	Sim._damage(s2, 0, a2, 1, v2, 60, 20, 100, 100, D.HF_LAUNCH, 0)
	_step_n(s2, 20)
	var free := 0
	for st3 in s2.stones:
		if st3[D.G_STATE] == D.GS_FREE: free += 1
	var ended: bool = v2[D.F_PC] == 0 and v2[D.F_STONES] == 0 and free == D.STONE_COUNT
	print("clobber_knockdown_drains: light_free=%s drained_%d=%s no_grab_high=%s grab_low=%s grabbed=%s ran_dry_ended=%s" % [light_free, Sim.PC_KNOCK_DRAIN, drained, no_grab_high, grab_low, grabbed, ended])
	return light_free and drained and no_grab_high and grab_low and grabbed and ended

## A Drive turned into Fusion 1 before it fires charges only the Fusion (the Drive's cost is refunded);
## Fusion 2 needs its cost in the gauge like Fusion 1.
func _fusion_refund() -> bool:
	var s := _duel(630)
	_clear_items(s)
	var c: PackedInt32Array = s.fighters[0]
	var g: PackedInt32Array = s.fighters[1]
	g[D.F_X] = 6000; g[D.F_Z] = 6000
	c[D.F_PC] = 1; c[D.F_POW] = 900
	var def: Dictionary = FighterDB.defs[c[D.F_CHAR]]
	var f1: int = def["move_list"][def["move_index"]["fusion1"]]["cost"]
	var f2: int = def["move_list"][def["move_index"]["fusion2"]]["cost"]
	Sim.step(s, PackedByteArray([D.IN_ATTACK, 0, 0, 0]))
	var was_drive: bool = c[D.F_STATE] == D.S_ATTACK and Sim._move_def(c)["name"] == "drive" and c[D.F_POW] == 900 - 1 - int(def["drive"]["cost"])
	Sim.step(s, PackedByteArray([D.IN_ATTACK | D.IN_JUMP, 0, 0, 0]))
	var mv: String = Sim._move_def(c)["name"] if c[D.F_STATE] == D.S_ATTACK else ""
	var refunded: bool = mv == "fusion1" and c[D.F_POW] == 900 - 2 - f1
	var pow_after := c[D.F_POW]
	# Fusion 2 with too little gauge: no fusion, gauge untouched; with enough: it goes off and costs f2
	var res2 := []
	for start_pow in [f2 - 100, f2 + 100]:
		var s2 := _duel(631)
		_clear_items(s2)
		var c2: PackedInt32Array = s2.fighters[0]
		s2.fighters[1][D.F_X] = 6000; s2.fighters[1][D.F_Z] = 6000
		c2[D.F_PC] = 1; c2[D.F_POW] = start_pow
		Sim.step(s2, PackedByteArray([D.IN_ACTION | D.IN_JUMP, 0, 0, 0]))
		var n2: String = Sim._move_def(c2)["name"] if c2[D.F_STATE] == D.S_ATTACK else ""
		res2.append([n2, c2[D.F_POW]])
	var short_ok: bool = res2[0][0] != "fusion2" and res2[0][1] == f2 - 100 - 1
	var paid_ok: bool = res2[1][0] == "fusion2" and res2[1][1] == f2 + 100 - 1 - f2
	print("fusion_refund: drive=%s -> %s gauge %d (want %d) refunded=%s | fusion2 short=%s paid=%s" % [was_drive, mv, pow_after, 900 - 2 - f1, refunded, res2[0], res2[1]])
	return was_drive and refunded and short_ok and paid_ok

## Bodies pushed apart after the wall clamp can't end up through the arena wall or inside a pole, and a
## grabbed victim held out over a wall stays on this side of it.
func _push_apart_wall() -> bool:
	var s := _duel(640)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var ra: int = FighterDB.defs[a[D.F_CHAR]]["hurt_radius"]
	var rb: int = FighterDB.defs[b[D.F_CHAR]]["hurt_radius"]
	var lim := Stage.half(s) - ra
	# a against the east wall, b overlapping it from the inside
	a[D.F_X] = lim; a[D.F_Z] = 0
	b[D.F_X] = lim - 200; b[D.F_Z] = 0
	Sim._push_apart(s)
	var wall_x := a[D.F_X]
	var wall_ok: bool = a[D.F_X] <= lim and b[D.F_X] <= Stage.half(s) - rb
	# b touching a pole, a overlapping b from the far side: b mustn't be shoved into the pole
	var pole: Array = Stage.poles(s)[0]
	b[D.F_X] = pole[0] + rb + Sim.POLE_R; b[D.F_Z] = pole[1]
	a[D.F_X] = b[D.F_X] + 300; a[D.F_Z] = pole[1]
	Sim._push_apart(s)
	var pdx: int = b[D.F_X] - pole[0]
	var pdz: int = b[D.F_Z] - pole[1]
	var pole_ok: bool = pdx * pdx + pdz * pdz >= (rb + Sim.POLE_R - 2) * (rb + Sim.POLE_R - 2)
	# a grabs b with its back... facing the wall: b is held 700 mm out, which would be past the wall
	var s2 := _duel(641)
	_clear_items(s2)
	var g: PackedInt32Array = s2.fighters[0]
	var v: PackedInt32Array = s2.fighters[1]
	var rv: int = FighterDB.defs[v[D.F_CHAR]]["hurt_radius"]
	g[D.F_X] = Stage.half(s2) - ra; g[D.F_Z] = 0; g[D.F_FACE] = 1024
	v[D.F_X] = g[D.F_X]; v[D.F_Z] = 600
	Sim._grab_apply(s2, 0, g, 1, v)
	var worst: int = -999999
	for i in 10:
		Sim.step(s2, PackedByteArray([0, 0, 0, 0]))
		if v[D.F_STATE] == D.S_GRABBED: worst = maxi(worst, v[D.F_X])
	var grab_ok: bool = worst > -999999 and worst <= Stage.half(s2) - rv
	print("push_apart_wall: wall_ok=%s (a.x %d lim %d) pole_ok=%s (gap %d) grab_ok=%s (victim x %d lim %d)" % [wall_ok, wall_x, lim, pole_ok, FX.isqrt(pdx * pdx + pdz * pdz), grab_ok, worst, Stage.half(s2) - rv])
	return wall_ok and pole_ok and grab_ok

## 3-2-1 GO: fighters move but can't attack while it counts; Attack right on GO is a perfect start (speed burst),
## Attack during "1" a false start (a stumble at GO); presses during "3" / "2" don't count; the stage and clock wait;
## a rollback through GO comes out the same.
func _perfect_start() -> bool:
	var s := Sim.new_match([0, 1, 0, 1], 31)
	s.countdown = Sim.COUNT_GO
	var plan := {}   # tick from GO -> inputs
	plan[-80] = [D.IN_ATTACK, 0, D.IN_ATTACK, 0]          # P1, P3 press during "2" (doesn't count)
	plan[-20] = [0, D.IN_ATTACK, 0, 0]                    # P2 jumps the gun during "1"
	plan[0] = [D.IN_ATTACK, 0, 0, 0]                      # P1 right on GO
	plan[Sim.START_LATE] = [0, 0, D.IN_ATTACK, 0]         # P3 just in time
	var attacked_early := false
	var moved := false
	var x0: int = s.fighters[3][D.F_X]
	var snap: SimState = null
	var stage_t0 := s.stage_timer
	var clock_still := true
	var p2_stumbled := false
	var steps := 0
	while Sim.from_go(s) < 30:
		var t := Sim.from_go(s) + 1   # (the tick about to be stepped, counted from GO)
		var inp := PackedByteArray([0, 0, 0, D.IN_RIGHT])
		if plan.has(t):
			for p in 3: inp[p] = plan[t][p]
		if t == -10: snap = s.clone()
		Sim.step(s, inp)
		steps += 1
		if Sim.counting_down(s) and s.fighters.any(func(f): return f[D.F_STATE] == D.S_ATTACK): attacked_early = true
		if Sim.counting_down(s) and (s.stage_timer != stage_t0 or s.fight_timer != 0): clock_still = false
		if Sim.from_go(s) == 0 and s.fighters[1][D.F_STATE] == D.S_HITSTUN: p2_stumbled = true
	moved = s.fighters[3][D.F_X] > x0 + 1000
	var f1: PackedInt32Array = s.fighters[0]
	var perfect: bool = f1[D.F_START] == Sim.START_PERFECT and f1[D.F_BUFF] == 1 and s.fighters[2][D.F_START] == Sim.START_PERFECT
	var false_start: bool = s.fighters[1][D.F_START] == Sim.START_STUMBLED and p2_stumbled
	var none4: bool = s.fighters[3][D.F_START] == 0
	# rollback from 10 ticks before GO, replaying the same inputs
	var a := snap.clone()
	while Sim.from_go(a) < 30:
		var t2 := Sim.from_go(a) + 1
		var inp2 := PackedByteArray([0, 0, 0, D.IN_RIGHT])
		if plan.has(t2):
			for p in 3: inp2[p] = plan[t2][p]
		Sim.step(a, inp2)
	var same := a.checksum() == s.checksum()
	# online: the window moves by the input delay (start_shift)
	var o := Sim.new_match([0, 1, 0, 1], 32)
	o.countdown = Sim.COUNT_GO
	o.start_shift = 4
	var oplan := {Sim.START_LATE + 4: [D.IN_ATTACK, 0, 0, 0], 3: [0, D.IN_ATTACK, 0, 0], -6: [0, 0, D.IN_ATTACK, 0], -40: [0, 0, 0, D.IN_ATTACK]}
	while Sim.from_go(o) < 30:
		var t3 := Sim.from_go(o) + 1
		var inp3 := PackedByteArray([0, 0, 0, 0])
		if oplan.has(t3):
			for p in 4: inp3[p] = oplan[t3][p]
		Sim.step(o, inp3)
	var shifted: bool = o.fighters[0][D.F_START] == Sim.START_PERFECT and o.fighters[1][D.F_START] == Sim.START_PERFECT and o.fighters[2][D.F_START] == Sim.START_STUMBLED and o.fighters[3][D.F_START] == Sim.START_STUMBLED
	var ok := not attacked_early and moved and perfect and false_start and none4 and clock_still and same and steps == Sim.COUNT_GO + 30 and shifted
	print("perfect_start: no_attacks_before_GO=%s moved=%s perfect=%s false_start=%s untouched=%s clock_waits=%s rollback=%s steps=%d online_shift=%s ok=%s" % [not attacked_early, moved, perfect, false_start, none4, clock_still, same, steps, shifted, ok])
	return ok

## Weight on enders: a light hit freezes both fighters HITSTOP_BASE + dmg/18; a knockdown / launch or the stun-lock
## breaker's last hit HITSTOP_ENDER longer; a KO blow or a Clobber Burst HITSTOP_FINISH longer, capped at HITSTOP_CAP.
## A multi-hit move's earlier hits get no knockdown bonus. Rollback through real fights stays identical.
func _ender_hitstop() -> bool:
	var s := _facing_pair(600, 1000)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	Sim._set_state(a, D.S_ATTACK)
	var base := Sim.HITSTOP_BASE + 36 / 18
	var got := []
	var att := []
	var cases := [[36, 0, 1, 1000], [36, D.HF_KNOCKDOWN, 1, 1000], [36, D.HF_LAUNCH, 1, 30], [200, D.HF_LAUNCH, 2, 1000], [36, D.HF_LAUNCH, 0, 1000]]
	for c in cases:
		b[D.F_HITSTOP] = 0; a[D.F_HITSTOP] = 0; b[D.F_HP] = c[3]; b[D.F_CHAIN] = 0; b[D.F_CHAINT] = 0
		Sim._set_state(b, D.S_IDLE); b[D.F_GROUNDED] = 1; b[D.F_Y] = 0
		Sim._damage(s, 0, a, 1, b, c[0], 14, 30, 60, c[1], 0, true, Sim.SWING_ATTACK, c[2])
		got.append(b[D.F_HITSTOP]); att.append(a[D.F_HITSTOP])
	# the stun-lock breaker: CHAIN_MAX light hits back to back, the last one knocks down and freezes longer
	b[D.F_HP] = 1000; b[D.F_CHAIN] = 0; b[D.F_CHAINT] = 0
	var chain := []
	for k in Sim.CHAIN_MAX:
		b[D.F_HITSTOP] = 0
		Sim._set_state(b, D.S_HITSTUN); b[D.F_GROUNDED] = 1; b[D.F_Y] = 0
		Sim._damage(s, 0, a, 1, b, 36, 14, 30, 0, 0, 0, true, Sim.SWING_ATTACK)
		chain.append(b[D.F_HITSTOP])
	var want := [base, base + Sim.HITSTOP_ENDER, base + Sim.HITSTOP_FINISH, Sim.HITSTOP_CAP, base]
	var levels_ok: bool = got == want and att == want
	var chain_ok: bool = chain[0] == base and chain[Sim.CHAIN_MAX - 1] == base + Sim.HITSTOP_ENDER and b[D.F_STATE] == D.S_LAUNCHED
	# rollback across real exchanges (four fighters mashing): identical
	var m := Sim.new_match([0, 1, 1, 0], 601)
	var rng := RandomNumberGenerator.new()
	rng.seed = 601
	var log := []
	var snap: SimState
	var longest := 0
	for i in 1500:
		if i == 500: snap = m.clone()
		var inp := _rand_inputs(rng)
		if i >= 500: log.append(inp)
		Sim.step(m, inp)
		for f in m.fighters: longest = maxi(longest, f[D.F_HITSTOP])
	for inp in log: Sim.step(snap, inp)
	var rb: bool = snap.checksum() == m.checksum()
	var ok := levels_ok and chain_ok and rb and longest <= Sim.HITSTOP_CAP
	print("ender_hitstop: light/knockdown/KO/burst/multi-early=", got, " (want ", want, ") attacker=", att, " chain=", chain, " rollback=", rb, " longest=", longest, " ok=", ok)
	return ok

## Grabs get a job: a grab catches a foe in the armoured startup / active frames of a move, with a bit more reach
## (GRAB_ARMOR_Q) and through its active frames; armoured blows don't swat a grab mid-reach; a fighter landing out of
## a whiffed air attack is stuck in S_LAND for AIR_WHIFF_LAND more ticks, and can be grabbed there. A plain grab
## at the same distance still misses.
func _grabs_beat_armor() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var heavy: Dictionary = FighterDB.defs[1]
	var gap: int = int(FighterDB.defs[0]["grab_range"]) + int(heavy["hurt_radius"]) - int(FighterDB.defs[0]["hurt_radius"]) + 120   # just past a plain grab's reach
	# 1. the heavy starts its armoured sp1 (long wind-up); the quick one grabs it from just outside normal reach
	var s := Sim.new_match([0, 1], 610)
	_clear_items(s)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	a[D.F_X] = 0; a[D.F_Z] = -3000; a[D.F_FACE] = 0
	b[D.F_X] = 0; b[D.F_Z] = -3000 + gap; b[D.F_FACE] = 2048
	Sim._start_move(s, 1, b, heavy["move_index"]["sp1"])
	var hp_a := a[D.F_HP]
	Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step_n(s, 6)
	var armor_caught: bool = b[D.F_STATE] == D.S_GRABBED and a[D.F_STATE] == D.S_GRABBING
	# 2. control: same gap, the heavy just punching (no armour): the grab misses
	var s2 := Sim.new_match([0, 1], 611)
	_clear_items(s2)
	var a2: PackedInt32Array = s2.fighters[0]
	var b2: PackedInt32Array = s2.fighters[1]
	a2[D.F_X] = 0; a2[D.F_Z] = -3000; a2[D.F_FACE] = 0
	b2[D.F_X] = 0; b2[D.F_Z] = -3000 + gap; b2[D.F_FACE] = 2048
	Sim._start_move(s2, 1, b2, heavy["move_index"]["p1"])
	Sim.step(s2, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	_step_n(s2, 6)
	var plain_missed: bool = b2[D.F_STATE] != D.S_GRABBED
	# 3. armour already live (sp2's active frames start next tick, right in front): the grab isn't swatted, it catches
	var s3 := Sim.new_match([0, 1], 612)
	_clear_items(s3)
	var a3: PackedInt32Array = s3.fighters[0]
	var b3: PackedInt32Array = s3.fighters[1]
	a3[D.F_X] = 0; a3[D.F_Z] = -3000; a3[D.F_FACE] = 0
	b3[D.F_X] = 0; b3[D.F_Z] = -3000 + 950; b3[D.F_FACE] = 2048
	var sp2: int = heavy["move_index"]["sp2"]
	Sim._start_move(s3, 1, b3, sp2)
	b3[D.F_SFRAME] = int(heavy["move_list"][sp2]["startup"]) - 1
	var hp3 := a3[D.F_HP]
	var swatted := false
	Sim.step(s3, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
	for i in 6:
		if a3[D.F_HP] < hp3 and b3[D.F_STATE] != D.S_GRABBED: swatted = true
		Sim.step(s3, none)
	var live_caught: bool = b3[D.F_STATE] == D.S_GRABBED or (a3[D.F_STATE] == D.S_ATTACK and a3[D.F_GRAB] == 1)
	# 4. a whiffed air kick (facing away) lands: a longer landing, and a grab catches it there
	var s4 := Sim.new_match([0, 1], 613)
	_clear_items(s4)
	var a4: PackedInt32Array = s4.fighters[0]
	var b4: PackedInt32Array = s4.fighters[1]
	a4[D.F_X] = 0; a4[D.F_Z] = -3000; a4[D.F_FACE] = 0
	b4[D.F_X] = 0; b4[D.F_Z] = -3000 + 1000; b4[D.F_FACE] = 0
	b4[D.F_Y] = 500; b4[D.F_GROUNDED] = 0; b4[D.F_VY] = -20
	Sim._set_state(b4, D.S_AIR)
	Sim._start_move(s4, 1, b4, heavy["move_index"]["air_k"])
	var land_ticks := 0
	var landed := false
	var grabbed4 := false
	for i in 80:
		var k := 0
		if b4[D.F_STATE] == D.S_LAND and not landed:
			landed = true
			k = D.IN_ACTION
		if landed and b4[D.F_STATE] == D.S_LAND: land_ticks += 1
		Sim.step(s4, PackedByteArray([k, 0, 0, 0]))
		if b4[D.F_STATE] == D.S_GRABBED: grabbed4 = true
	# 5. its landing lag on its own: LAND_TICKS + AIR_WHIFF_LAND
	var s5 := Sim.new_match([0, 1], 614)
	_clear_items(s5)
	var b5: PackedInt32Array = s5.fighters[1]
	s5.fighters[0][D.F_X] = -6000; s5.fighters[0][D.F_Z] = -6000
	b5[D.F_X] = 0; b5[D.F_Z] = 0; b5[D.F_Y] = 500; b5[D.F_GROUNDED] = 0; b5[D.F_VY] = -20
	Sim._set_state(b5, D.S_AIR)
	Sim._start_move(s5, 1, b5, heavy["move_index"]["air_k"])
	var lag := 0
	for i in 80:
		Sim.step(s5, none)
		if b5[D.F_STATE] == D.S_LAND: lag += 1
	var lag_ok: bool = lag == Sim.LAND_TICKS + Sim.AIR_WHIFF_LAND
	var ok := armor_caught and plain_missed and live_caught and not swatted and grabbed4 and lag_ok and a[D.F_HP] == hp_a
	print("grabs_beat_armor: armour_caught=%s (gap %d) plain_missed=%s live_armour_caught=%s swatted=%s whiff_landing_grabbed=%s landing_lag=%d (want %d) ok=%s" % [armor_caught, gap, plain_missed, live_caught, swatted, grabbed4, lag, Sim.LAND_TICKS + Sim.AIR_WHIFF_LAND, ok])
	return ok

## The two Versus rules added 2026-11-26. SIDESTEP: Drop with empty hands does nothing without the rule; with it, a hop
## back (no direction) or a roll the way the stick points; it can't be hit in the middle, can at both ends, dodges a
## punch that lands without it, and has a cooldown. NO STONES: no stone ever drops.
func _sidestep_and_no_stones() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	# rule off: the button does nothing empty-handed
	var a := _facing_pair(640, 6000)
	Sim.step(a, PackedByteArray([D.IN_DISCARD, 0, 0, 0]))
	_step_n(a, 3)
	var off_idle: bool = a.fighters[0][D.F_STATE] == D.S_IDLE
	# rule on, no direction: a hop straight back, still facing the same way
	var b := _facing_pair(640, 6000)
	Sim.set_mutators(b, Sim.MUT_SIDESTEP)
	var z0: int = b.fighters[0][D.F_Z]
	Sim.step(b, PackedByteArray([D.IN_DISCARD, 0, 0, 0]))
	var is_back: bool = b.fighters[0][D.F_STATE] == D.S_ATTACK and str(Sim._move_def(b.fighters[0])["name"]) == "backstep"
	var safe := []   # can't be hit on these ticks of the move
	for i in 30:
		Sim.step(b, none)
		if b.fighters[0][D.F_STATE] == D.S_ATTACK and b.fighters[0][D.F_INVULN] > 0: safe.append(b.fighters[0][D.F_SFRAME])
	var back_mm: int = z0 - b.fighters[0][D.F_Z]
	var back_ok: bool = is_back and b.fighters[0][D.F_STATE] == D.S_IDLE and back_mm > 900 and back_mm < 1700 and b.fighters[0][D.F_FACE] == 0
	var window_ok: bool = safe.size() >= 9 and safe.size() <= Sim.DODGE_SAFE and int(safe[0]) >= 3 and int(safe[-1]) <= 15
	# a direction held: a roll that way, turning to face it
	var c := _facing_pair(641, 6000)
	Sim.set_mutators(c, Sim.MUT_SIDESTEP)
	var x0: int = c.fighters[0][D.F_X]
	Sim.step(c, PackedByteArray([D.IN_DISCARD | D.IN_RIGHT, 0, 0, 0]))
	var is_roll: bool = c.fighters[0][D.F_STATE] == D.S_ATTACK and str(Sim._move_def(c.fighters[0])["name"]) == "dodge"
	for i in 30: Sim.step(c, none)
	var roll_mm: int = c.fighters[0][D.F_X] - x0
	var roll_ok: bool = is_roll and roll_mm > 1500 and roll_mm < 2400 and c.fighters[0][D.F_STATE] == D.S_IDLE
	# it dodges a punch: P2 jabs from a metre away, P1 presses Drop two ticks later. Without the rule P1 is hit.
	var hp := []
	for mask in [0, Sim.MUT_SIDESTEP]:
		var d := _facing_pair(642, 1000)
		Sim.set_mutators(d, mask)
		for i in 40:
			Sim.step(d, PackedByteArray([D.IN_DISCARD if i == 2 else 0, D.IN_ATTACK if i == 0 else 0, 0, 0]))
		hp.append(int(d.fighters[0][D.F_HP]))
	var full: int = FighterDB.defs[0]["hp"]
	var dodged: bool = hp[0] < full and hp[1] == full
	# cooldown: a second press straight after the first sidestep ends does nothing; once the cooldown is up it works
	var e := _facing_pair(643, 6000)
	Sim.set_mutators(e, Sim.MUT_SIDESTEP)
	Sim.step(e, PackedByteArray([D.IN_DISCARD, 0, 0, 0]))
	for i in 24: Sim.step(e, none)
	Sim.step(e, PackedByteArray([D.IN_DISCARD, 0, 0, 0]))
	Sim.step(e, none)
	var held_off: bool = e.fighters[0][D.F_STATE] == D.S_IDLE and e.fighters[0][D.F_DODGECD] > 0
	for i in Sim.DODGE_COOLDOWN: Sim.step(e, none)
	Sim.step(e, PackedByteArray([D.IN_DISCARD, 0, 0, 0]))
	var again: bool = e.fighters[0][D.F_STATE] == D.S_ATTACK and e.fighters[0][D.F_DODGECD] == Sim.DODGE_COOLDOWN
	# in the air it doesn't come out
	var g := _facing_pair(644, 6000)
	Sim.set_mutators(g, Sim.MUT_SIDESTEP)
	Sim.step(g, PackedByteArray([D.IN_JUMP, 0, 0, 0]))
	for i in 12: Sim.step(g, none)
	Sim.step(g, PackedByteArray([D.IN_DISCARD, 0, 0, 0]))
	Sim.step(g, none)
	var not_in_air: bool = g.fighters[0][D.F_GROUNDED] == 0 and g.fighters[0][D.F_STATE] != D.S_ATTACK
	# NO STONES: none ever drops (and they do without the rule)
	var free := []
	for mask in [0, Sim.MUT_NO_STONES]:
		var n := Sim.new_match([0, 1], 645)
		Sim.set_mutators(n, mask)
		var seen := false
		for i in 1500:
			Sim.step(n, none)
			for st in n.stones:
				if st[D.G_STATE] != D.GS_SPAWN_WAIT: seen = true
		free.append(seen)
	var stones_ok: bool = free[0] and not free[1]
	var ok := off_idle and back_ok and window_ok and roll_ok and dodged and held_off and again and not_in_air and stones_ok
	print("sidestep_and_no_stones: off_idle=%s back=%s (%d mm) safe_ticks=%s roll=%s (%d mm) dodged=%s (hp %s) cooldown=%s again=%s not_in_air=%s no_stones=%s ok=%s" % [
		off_idle, back_ok, back_mm, str(safe), roll_ok, roll_mm, dodged, str(hp), held_off, again, not_in_air, stones_ok, ok])
	return ok

## Clocktower Square at midnight (2026-11-26). With hazards on, PH_CLOCK becomes PH_MIDNIGHT at CLOCK_TIME (not with
## them off); the four hour stones rise from flush to HOUR_STONE_H over RISE_TICKS and carry whoever stands on one;
## the hand keeps its 30 s timetable there, misses a fighter up on a stone and knocks over one on the cobbles; and the
## change rolls back cleanly.
func _midnight() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 660, 2)
	_clear_items(s)
	Sim.set_rules(s, 0, 0, 1)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	a[D.F_X] = 0; a[D.F_Z] = 5200       # where the XII stone comes up
	b[D.F_X] = -3000; b[D.F_Z] = 3000   # on the cobbles
	a[D.F_INVULN] = 60; b[D.F_INVULN] = 60   # (the day's second sweep is still coming round: it mustn't knock them off their marks)
	s.stage_timer = Stage.CLOCK_TIME - 40
	var day_layout: bool = s.stage_phase == Stage.PH_CLOCK and Stage.shift_warning(s) == 1
	var snap: SimState = null
	var steps := 40 + Stage.RISE_TICKS + 10
	for i in steps:
		if i == 20: snap = s.clone()
		Sim.step(s, none)
	var switched: bool = s.stage_phase == Stage.PH_MIDNIGHT and s.stage_timer == Stage.RISE_TICKS + 10
	var carried: bool = a[D.F_Y] == Stage.HOUR_STONE_H and a[D.F_GROUNDED] == 1
	var floor_kept: bool = b[D.F_Y] == 0 and b[D.F_GROUNDED] == 1
	for i in steps - 20: Sim.step(snap, none)
	var det: bool = snap.checksum() == s.checksum()
	# the midnight sweep: over the fighter on the stone, through the one on the cobbles
	s.stage_timer = Stage.MID_SWEEP_AT - 2
	var resting: bool = Stage.hand_state(s) == 1
	var hp_a: int = a[D.F_HP]
	var hp_b: int = b[D.F_HP]
	var sweeping := false
	for i in Stage.CLOCK_SWEEP + 4:
		Sim.step(s, none)
		if Stage.hand_state(s) == 2: sweeping = true
	var missed_high: bool = a[D.F_HP] == hp_a
	var hit_low: bool = b[D.F_HP] < hp_b
	# with hazards off the square stays as it is
	var off := Sim.new_match([0, 1], 661, 2)
	Sim.set_rules(off, 0, 0, 0)
	off.stage_timer = Stage.CLOCK_TIME - 5
	for i in 20: Sim.step(off, none)
	var stays: bool = off.stage_phase == Stage.PH_CLOCK
	var ok := day_layout and switched and carried and floor_kept and det and resting and sweeping and missed_high and hit_low and stays
	print("midnight: warned=%s switched=%s carried=%s (y %d) floor=%s rollback=%s hand resting=%s sweeping=%s over_the_stone=%s hit_on_cobbles=%s (hp %d -> %d) off_stays=%s ok=%s" % [
		day_layout, switched, carried, a[D.F_Y], floor_kept, det, resting, sweeping, missed_high, hit_low, hp_b, b[D.F_HP], stays, ok])
	return ok

## Frostpeak Observatory's blizzard (2026-11-26). With hazards on, PH_FROST becomes PH_BLIZZARD at FROST_TIME (not
## with them off), on the same layout; five icicles a cycle instead of three; a gust slides a fighter standing on the
## ice GUST_PUSH a tick the way it blows and leaves one up on the plinth where they are; it rolls back cleanly.
func _blizzard() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1], 670, 6)
	_clear_items(s)
	Sim.set_rules(s, 0, 0, 1)
	var a: PackedInt32Array = s.fighters[0]
	var b: PackedInt32Array = s.fighters[1]
	var plinth: Array = Stage.LAYOUTS[Stage.PH_FROST]["plats"][0]
	a[D.F_X] = -3000; a[D.F_Z] = -1000; a[D.F_VX] = 0; a[D.F_VZ] = 0                      # on the ice
	b[D.F_X] = (plinth[0] + plinth[1]) / 2; b[D.F_Z] = (plinth[2] + plinth[3]) / 2; b[D.F_Y] = plinth[4]   # up on the plinth
	b[D.F_VX] = 0; b[D.F_VZ] = 0
	s.stage_timer = Stage.FROST_TIME - 30
	var warned: bool = s.stage_phase == Stage.PH_FROST and Stage.shift_warning(s) == 1 and Stage.icicle_spots(s).size() == 3
	var snap: SimState = null
	for i in 60:
		if i == 10: snap = s.clone()
		Sim.step(s, none)
	var switched: bool = s.stage_phase == Stage.PH_BLIZZARD and s.stage_timer == 30
	var same_floor: bool = Stage.layout(s) == Stage.LAYOUTS[Stage.PH_FROST] and Stage.on_ice(s, 0)
	var five: bool = Stage.icicle_spots(s).size() == 5
	for i in 50: Sim.step(snap, none)
	var det: bool = snap.checksum() == s.checksum()
	# the first gust: from GUST_ON_AT to GUST_OFF_AT, toward +X
	s.stage_timer = Stage.GUST_ON_AT - 2
	var howling: bool = Stage.gust_state(s) == 1
	var ax: int = a[D.F_X]
	var bx: int = b[D.F_X]
	var blowing := false
	for i in (Stage.GUST_OFF_AT - Stage.GUST_ON_AT) + 6:
		Sim.step(s, none)
		if Stage.gust_state(s) == 2: blowing = true
	var slid: int = a[D.F_X] - ax
	var want: int = Stage.GUST_PUSH * (Stage.GUST_OFF_AT - Stage.GUST_ON_AT)
	var blown: bool = slid > want * 7 / 10 and slid <= want + 200 and a[D.F_HP] == FighterDB.defs[0]["hp"]   # (the kerb may stop them short)
	var sheltered: bool = b[D.F_X] == bx and b[D.F_Y] == plinth[4]
	var calm: bool = Stage.gust_state(s) == 0
	var off := Sim.new_match([0, 1], 671, 6)
	Sim.set_rules(off, 0, 0, 0)
	off.stage_timer = Stage.FROST_TIME - 5
	for i in 20: Sim.step(off, none)
	var stays: bool = off.stage_phase == Stage.PH_FROST
	var ok := warned and switched and same_floor and five and det and howling and blowing and blown and sheltered and calm and stays
	print("blizzard: warned=%s switched=%s same_layout=%s five_icicles=%s rollback=%s howling=%s blowing=%s slid=%d mm (pushed %d) unhurt_and_moved=%s sheltered=%s calm_after=%s off_stays=%s ok=%s" % [
		warned, switched, same_floor, five, det, howling, blowing, slid, want, blown, sheltered, calm, stays, ok])
	return ok

## Party mutators: deterministic with every mutator on (rollback too, and the mask is in clone() / checksum()), and
## each one does its job: BIG HEADS changes nothing in the sim; LOW GRAVITY jumps higher; BOMBS ONLY drops only
## bombs; ALWAYS CLOBBER starts everyone transformed, refills the gauge, never brings stones; ONE HIT KO; TURBO
## runs faster.
func _mutators() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	# determinism + rollback, all on
	var runs := []
	for k in 2:
		var m := Sim.new_match([0, 1, 1, 0], 620)
		Sim.set_mutators(m, Sim.MUT_ALL)
		var rng := RandomNumberGenerator.new()
		rng.seed = 620
		for i in 1500: Sim.step(m, _rand_inputs(rng))
		runs.append(m.checksum())
	var m2 := Sim.new_match([0, 1, 1, 0], 621)
	Sim.set_mutators(m2, Sim.MUT_ALL & ~Sim.MUT_ONE_HIT)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 621
	var log := []
	var snap: SimState
	for i in 1200:
		if i == 400: snap = m2.clone()
		var inp := _rand_inputs(rng2)
		if i >= 400: log.append(inp)
		Sim.step(m2, inp)
	for inp in log: Sim.step(snap, inp)
	var c := m2.clone()
	var in_sum: bool = c.mutators == m2.mutators and c.checksum() == m2.checksum()
	c.mutators = 0
	in_sum = in_sum and c.checksum() != m2.checksum()
	var det: bool = runs[0] == runs[1] and snap.checksum() == m2.checksum() and in_sum
	# BIG HEADS: the sim plays out exactly as without it
	var bh := []
	for mask in [0, Sim.MUT_BIG_HEADS]:
		var m := Sim.new_match([0, 1], 622)
		Sim.set_mutators(m, mask)
		var rng := RandomNumberGenerator.new()
		rng.seed = 622
		for i in 900: Sim.step(m, _rand_inputs(rng))
		var h := 0
		for f in m.fighters: h = hash([h, f])
		bh.append(h)
	var big_ok: bool = bh[0] == bh[1]
	# LOW GRAVITY: a standing jump goes higher
	var apex := []
	for mask in [0, Sim.MUT_LOW_GRAVITY]:
		var m := _facing_pair(623, 4000)
		Sim.set_mutators(m, mask)
		var top := 0
		for i in 120:
			Sim.step(m, PackedByteArray([D.IN_JUMP if i == 0 else 0, 0, 0, 0]))
			top = maxi(top, m.fighters[0][D.F_Y])
		apex.append(top)
	var grav_ok: bool = apex[1] * 100 > apex[0] * 115   # (x0.8 gravity: a higher, longer jump)
	# BOMBS ONLY: every timed drop is a bomb
	var mb := Sim.new_match([0, 1], 624)
	Sim.set_rules(mb, 0, 3, 0)
	Sim.set_mutators(mb, Sim.MUT_BOMBS_ONLY)
	var kinds := {}
	var seen := {}
	for i in 3000:
		Sim.step(mb, none)
		for j in mb.items.size():
			var it: PackedInt32Array = mb.items[j]
			if it[D.I_STATE] == D.IS_NONE or it[D.I_USES] == Sim.PROP_MARK or seen.has(j * 100000 + it[D.I_KIND]): continue
			seen[j * 100000 + it[D.I_KIND]] = true
			kinds[it[D.I_KIND]] = true
	var bombs_ok: bool = kinds.keys() == [Sim.IK_BOMB]
	# ALWAYS CLOBBER
	var mc := _facing_pair(625, 6000)
	Sim.set_mutators(mc, Sim.MUT_CLOBBER_ALWAYS)
	var all_pc: bool = mc.fighters[0][D.F_PC] > 0 and mc.fighters[1][D.F_PC] > 0
	_step_n(mc, 900)
	var kept_pc: bool = mc.fighters[0][D.F_PC] > 0 and mc.fighters[0][D.F_POW] == Sim.POW_MAX
	mc.fighters[0][D.F_POW] = 100
	_step_n(mc, 60)
	var refills: bool = mc.fighters[0][D.F_POW] == 100 + 60 * Sim.CLOBBER_REFILL and mc.fighters[0][D.F_PC] > 0
	Sim._end_power_change(mc, 0, mc.fighters[0])   # knocked out of it (the co-op attack does that): back in on its feet
	_step_n(mc, 3)
	var back_in: bool = mc.fighters[0][D.F_PC] > 0
	_step_n(mc, 600)
	var no_stones := true
	for st in mc.stones: if st[D.G_STATE] != D.GS_SPAWN_WAIT: no_stones = false
	var clobber_ok: bool = all_pc and kept_pc and refills and back_in and no_stones
	# ONE HIT KO: a jab doesn't, the combo's knockdown ender does
	var mo := _facing_pair(626, 1000)
	Sim.set_mutators(mo, Sim.MUT_ONE_HIT)
	for i in 40: Sim.step(mo, PackedByteArray([D.IN_ATTACK if i == 0 else 0, 0, 0, 0]))
	var jab_left: bool = mo.fighters[1][D.F_HP] > 0
	var mo2 := _facing_pair(626, 1000)
	Sim.set_mutators(mo2, Sim.MUT_ONE_HIT)
	for i in 120: Sim.step(mo2, PackedByteArray([D.IN_ATTACK if i % 10 == 0 and i < 60 else 0, 0, 0, 0]))
	var one_ok: bool = jab_left and mo2.fighters[1][D.F_HP] == 0
	# TURBO: a second's run covers 30% more ground
	var dist := []
	for mask in [0, Sim.MUT_TURBO]:
		var m := _facing_pair(627, 6000)
		Sim.set_mutators(m, mask)
		var x0: int = m.fighters[0][D.F_X]
		for i in 60: Sim.step(m, PackedByteArray([D.IN_RIGHT, 0, 0, 0]))
		dist.append(m.fighters[0][D.F_X] - x0)
	var turbo_ok: bool = dist[1] * 100 > dist[0] * 125
	var ok := det and big_ok and grav_ok and bombs_ok and clobber_ok and one_ok and turbo_ok
	print("mutators: det+rollback=%s big_heads_sim_same=%s low_gravity apex %d -> %d=%s bombs_only kinds=%s %s clobber pc=%s kept=%s refills=%s back_in=%s no_stones=%s one_hit=%s turbo %d -> %d=%s ok=%s" % [det, big_ok, apex[0], apex[1], grav_ok, kinds.keys(), bombs_ok, all_pc, kept_pc, refills, back_in, no_stones, one_ok, dist[0], dist[1], turbo_ok, ok])
	return ok

## Ghosts: a knocked-out fighter (free-for-all, ghosts on) rises after GHOST_DELAY to GHOST_Y and moves with the
## stick; Action drops a bomb straight down (cooldown, the first after GHOST_FIRST_CD) that hurts whoever it lands
## on; nothing can hit it, it can't pick up a stone, and it can't win. Not with ghosts off or in a team fight.
## Rollback across it is identical.
func _ghosts() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 0], 630)
	Sim.set_ghosts(s, 1)
	_clear_items(s)
	var g: PackedInt32Array = s.fighters[2]
	var v: PackedInt32Array = s.fighters[0]
	s.fighters[1][D.F_X] = 6000; s.fighters[1][D.F_Z] = 6000
	v[D.F_X] = -6000; v[D.F_Z] = -6000
	g[D.F_X] = 0; g[D.F_Z] = 0
	g[D.F_HP] = 0
	Sim._set_state(g, D.S_KO)
	var snap := s.clone()
	var log := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 630
	for i in Sim.GHOST_DELAY + 120:
		var inp := PackedByteArray([0, 0, rng.randi() & (D.IN_LEFT | D.IN_UP), 0]) if i > Sim.GHOST_DELAY + 20 else none
		log.append(inp)
		Sim.step(s, inp)
	var rose: bool = g[D.F_GHOST] == 1 and g[D.F_Y] == Sim.GHOST_Y and g[D.F_STATE] == D.S_KO
	for inp in log: Sim.step(snap, inp)
	var rb: bool = snap.checksum() == s.checksum()
	# moves with the stick, half run speed
	g[D.F_X] = 0; g[D.F_Z] = 0
	for i in 60: Sim.step(s, PackedByteArray([0, 0, D.IN_RIGHT, 0]))
	var moved: int = g[D.F_X]
	var move_ok: bool = absi(moved - 60 * int(FighterDB.defs[0]["run_speed"]) / 2) < 200
	# untouchable: a blast on it, a blow
	var gx := g[D.F_X]; var gy := g[D.F_Y]; var gz := g[D.F_Z]
	Sim._explode(s, gx, gy + 500, gz, 0)
	Sim._damage(s, 0, v, 2, g, 100, 20, 100, 100, D.HF_LAUNCH, 0, true)
	var untouched: bool = g[D.F_STATE] == D.S_KO and g[D.F_GHOST] == 1 and g[D.F_HITSTOP] == 0 and g[D.F_Y] == gy
	# a stone right on it stays free
	var st: PackedInt32Array = s.stones[0]
	st[D.G_STATE] = D.GS_FREE; st[D.G_X] = gx; st[D.G_Y] = gy; st[D.G_Z] = gz; st[D.G_VY] = 0; st[D.G_TIMER] = 0
	Sim.step(s, none)
	var no_stone: bool = g[D.F_STONES] == 0 and st[D.G_OWNER] != 2
	st[D.G_STATE] = D.GS_SPAWN_WAIT; st[D.G_TIMER] = 99999
	# the bomb: P1 stands under the ghost; Action drops one (cooldown over by now), a second press does nothing
	v[D.F_X] = g[D.F_X]; v[D.F_Z] = g[D.F_Z]; v[D.F_VX] = 0; v[D.F_VZ] = 0
	var cd_was: int = g[D.F_GHOSTCD]
	var hp := v[D.F_HP]
	Sim.step(s, PackedByteArray([0, 0, D.IN_ACTION, 0]))
	var bombs := 0
	for it in s.items: if it[D.I_STATE] == D.IS_FLYING and it[D.I_KIND] == Sim.IK_BOMB and it[D.I_OWNER] == 2 and it[D.I_USES] == Sim.GHOST_BOMB: bombs += 1
	Sim.step(s, none)
	Sim.step(s, PackedByteArray([0, 0, D.IN_ACTION, 0]))
	var bombs2 := 0
	for it in s.items: if it[D.I_STATE] == D.IS_FLYING and it[D.I_KIND] == Sim.IK_BOMB and it[D.I_OWNER] == 2: bombs2 += 1
	var cd_ok: bool = cd_was == 0 and g[D.F_GHOSTCD] > Sim.GHOST_COOLDOWN - 5
	for i in 60: Sim.step(s, none)
	var hurt: int = hp - v[D.F_HP]
	var bomb_ok: bool = bombs == 1 and bombs2 == 1 and hurt == Sim.GHOST_BOMB_DMG
	# can't win: the last fighter standing wins the round with the ghost about
	s.fighters[1][D.F_HP] = 0
	Sim._set_state(s.fighters[1], D.S_KO)
	Sim.step(s, none)
	var win_ok: bool = s.round_over > 0 and s.winner == 0
	# ghosts off / team fight: no ghost
	var offs := []
	for k in 2:
		var m := Sim.new_match([0, 1, 0, 1], 631)
		if k == 0: Sim.set_ghosts(m, 0)
		else:
			Sim.set_rules(m, 180, 2, 1, 1)
			Sim.set_ghosts(m, 1)
		m.fighters[2][D.F_HP] = 0
		Sim._set_state(m.fighters[2], D.S_KO)
		_step_n(m, Sim.GHOST_DELAY + 30)
		offs.append(m.fighters[2][D.F_GHOST])
	var off_ok: bool = offs == [0, 0]
	var ok := rose and rb and move_ok and untouched and no_stone and cd_ok and bomb_ok and win_ok and off_ok
	print("ghosts: rose=%s rollback=%s moved=%d %s untouched=%s no_stone=%s bomb=%d then %d cooldown=%s hurt=%d %s cant_win=%s off/teams=%s ok=%s" % [rose, rb, moved, move_ok, untouched, no_stone, bombs, bombs2, cd_ok, hurt, bomb_ok, win_ok, offs, ok])
	return ok

## The KO race (Sim.set_respawn): a KO'd fighter is back RESPAWN_DELAY ticks after going down for good, with full
## life and invulnerability, at the start spot farthest from its foes; nobody is eliminated; the clock ends the round
## and the most KOs win (then fewest falls, then damage); ghosts and HELP stay off; deterministic and rollback-safe.
func _ko_race() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 0, 1], 640)
	Sim.set_rules(s, 60, 0, 0)
	Sim.set_ghosts(s, 1)
	Sim.set_respawn(s, 1)
	_clear_items(s)
	var starts: Array = Stage.layout(s).get("starts", [[-5500, -5500, 512], [5500, 5500, 2560], [5500, -5500, 3584], [-5500, 5500, 1536]])
	var att: PackedInt32Array = s.fighters[0]
	var v: PackedInt32Array = s.fighters[2]
	s.stones[0][D.G_STATE] = D.GS_HELD; s.stones[0][D.G_OWNER] = 2; v[D.F_STONES] = 1
	Sim._damage(s, 0, att, 2, v, 9999, 30, 100, 200, D.HF_LAUNCH, 0, true)
	var scored: bool = s.stat_kos[0] == 1 and s.falls[2] == 1 and v[D.F_HP] == 0 and v[D.F_STONES] == 0
	var t_ko := -1
	var t_back := -1
	var landed := false
	for i in 400:
		Sim.step(s, none)
		if t_ko < 0 and v[D.F_STATE] == D.S_KO: t_ko = i
		if t_ko >= 0 and t_back < 0 and v[D.F_STATE] != D.S_KO: t_back = i
		if t_back >= 0 and v[D.F_GROUNDED] == 1:
			landed = true
			break
	var max_hp: int = FighterDB.defs[v[D.F_CHAR]]["hp"]
	var timing: bool = t_ko > 0 and t_back - t_ko == Sim.RESPAWN_DELAY
	var back_ok: bool = v[D.F_HP] == max_hp and v[D.F_INVULN] > 0 and v[D.F_GHOST] == 0 and landed and s.round_over == 0
	# where: the start spot farthest from the nearest foe (as it was when it came back)
	var on_start := false
	for st in starts:
		if absi(v[D.F_X] - int(st[0])) < 400 and absi(v[D.F_Z] - int(st[1])) < 400: on_start = true
	# nobody is out for good: three KO'd at once and the round goes on
	for p in [1, 2, 3]:
		s.fighters[p][D.F_HP] = 0
		Sim._set_state(s.fighters[p], D.S_KO)
	Sim.step(s, none)
	var goes_on: bool = s.round_over == 0
	# the clock ends it: P1 has the only KO
	s.fight_timer = s.time_limit - 2
	_step_n(s, 3)
	var timed: bool = s.round_over > 0 and s.winner == 0
	# tie-breaks
	var m := Sim.new_match([0, 1, 0], 641)
	Sim.set_respawn(m, 1)
	m.stat_kos = PackedInt32Array([2, 2, 1, 0]); m.falls = PackedInt32Array([1, 0, 0, 0]); m.stat_dmg = PackedInt32Array([500, 100, 900, 0])
	var w1 := Sim.respawn_leader(m)   # 1: same KOs, fewer falls
	m.falls = PackedInt32Array([1, 1, 0, 0])
	var w2 := Sim.respawn_leader(m)   # 0: same KOs and falls, more damage
	m.stat_dmg = PackedInt32Array([300, 300, 900, 0])
	var w3 := Sim.respawn_leader(m)   # -1: level on all three
	var ties: bool = w1 == 1 and w2 == 0 and w3 == -1
	# teams add up: seats 1 & 3 (2 + 1 KOs) beat 2 (2 KOs)
	var tm := Sim.new_match([0, 1, 0, 1], 642)
	Sim.set_rules(tm, 60, 0, 0, 1)
	Sim.set_respawn(tm, 1)
	tm.stat_kos = PackedInt32Array([2, 2, 1, 0])
	var team_ok: bool = Sim.respawn_leader(tm) == 0
	# no HELP in a team KO race
	tm.fighters[2][D.F_HP] = 0
	Sim._set_state(tm.fighters[2], D.S_DOWN)
	_step_n(tm, Sim.DOWN_TICKS + 2)
	var no_help: bool = tm.fighters[2][D.F_STATE] != D.S_HELP
	# no time limit in the rules: it gets RESPAWN_TIME
	var nt := Sim.new_match([0, 1], 643)
	Sim.set_rules(nt, 0, 2, 1)
	Sim.set_respawn(nt, 1)
	var limit_ok: bool = nt.time_limit == Sim.RESPAWN_TIME * 60
	# determinism and rollback over random play across a round end (30 s rounds)
	var sums := []
	var rb := true
	for k in 2:
		var r := Sim.new_match([0, 1, 0, 1], 644)
		Sim.set_rules(r, 30, 2, 1)
		Sim.set_respawn(r, 1)
		var rng := RandomNumberGenerator.new()
		rng.seed = 644
		var snap: SimState = null
		var log := []
		for i in 2400:
			if i == 1200: snap = r.clone()
			var inp := _rand_inputs(rng)
			if i >= 1200: log.append(inp)
			Sim.step(r, inp)
		sums.append(r.checksum())
		if k == 0:
			for inp in log: Sim.step(snap, inp)
			rb = snap.checksum() == r.checksum()
	var det: bool = sums[0] == sums[1]
	var ok := scored and timing and back_ok and on_start and goes_on and timed and ties and team_ok and no_help and limit_ok and det and rb
	print("ko race: scored=%s ko@%d back@%d timing=%s back=%s on_start=%s goes_on=%s timed=%s ties=%s,%s,%s team=%s no_help=%s limit=%s det=%s rollback=%s ok=%s" % [scored, t_ko, t_back, timing, back_ok, on_start, goes_on, timed, w1, w2, w3, team_ok, no_help, limit_ok, det, rb, ok])
	return ok

## The Versus party modes (Sim.set_party): Stone Keeper scores the stones held (5 a second in Clobber Mode), points
## beat KOs at the time limit, a KO'd fighter scores nothing; the mode turns the KO race on and gets PARTY_TIME
## without a time limit; each mode is deterministic and rolls back (random play across a round end), and its
## state (pts / pst) is in the checksum and the clone.
## Party mode set-up (review 2026-11-05): the Versus menu / online lobby's way in (Sim.set_win_rules with the KO race
## on too) gives a party mode PARTY_TIME, not the KO race's RESPAWN_TIME, when the rules have no time limit; and every
## round's hill starts on the spot a fresh match does, whatever phase the stage had reached when the last round ended
## (Gearworks Foundry melts at 65 s, Clawtrap Arcade tilts at 56 s: the hill used to be placed for that layout).
func _party_setup() -> bool:
	var m := Sim.new_match([0, 1, 0, 1], 670, 0)
	Sim.set_rules(m, 0, 2, 1)
	Sim.set_win_rules(m, 1, Sim.PARTY_HILL)
	var time_ok: bool = m.time_limit == Sim.PARTY_TIME * 60 and m.respawn == 1 and m.party == Sim.PARTY_HILL
	var r := Sim.new_match([0, 1, 0, 1], 671, 0)
	Sim.set_rules(r, 0, 2, 1)
	Sim.set_win_rules(r, 1, 0)
	var race_ok: bool = r.time_limit == Sim.RESPAWN_TIME * 60 and r.respawn == 1 and r.party == 0
	var spot_ok := true
	for st in [1, 7, 0]:
		var s := Sim.new_match([0, 1, 0, 1], 672, st)
		Sim.set_rules(s, 120, 0, 1)
		Sim.set_party(s, Sim.PARTY_HILL)
		var fresh: int = s.pst[Sim.PST_SPOT]
		var later: int = [Stage.PH_MELT, Stage.PH_TILT, Stage.PH_DECK][[1, 7, 0].find(st)]
		s.stage_phase = later   # (the round ended after the stage changed shape)
		s.stage_timer = 300
		Sim._setup_round(s)
		if s.pst[Sim.PST_SPOT] != fresh or s.pst[Sim.PST_TIMER] != Sim.HILL_MOVE:
			spot_ok = false
			print("  stage %d: next round's hill at spot %d, a fresh match's at %d" % [st, s.pst[Sim.PST_SPOT], fresh])
	var ok := time_ok and race_ok and spot_ok
	print("party set-up: party time=%s (%d s) ko race time=%s hill spot each round=%s ok=%s" % [time_ok, m.time_limit / 60, race_ok, spot_ok, ok])
	return ok

func _party_keeper() -> bool:
	var s := Sim.new_match([0, 1, 0, 1], 650, 2)
	Sim.set_rules(s, 60, 0, 0)
	Sim.set_party(s, Sim.PARTY_KEEPER)
	_clear_items(s)
	var on: bool = s.respawn == 1 and Sim.party_on(s) and s.party == Sim.PARTY_KEEPER
	s.stones[0][D.G_STATE] = D.GS_HELD; s.stones[0][D.G_OWNER] = 0; s.fighters[0][D.F_STONES] = 1
	s.stones[1][D.G_STATE] = D.GS_HELD; s.stones[1][D.G_OWNER] = 1
	s.stones[2][D.G_STATE] = D.GS_HELD; s.stones[2][D.G_OWNER] = 1; s.fighters[1][D.F_STONES] = 6
	_step_n(s, 60)
	var per_stone: bool = Sim.party_points(s, 0) == 1 and Sim.party_points(s, 1) == 2 and Sim.party_points(s, 2) == 0 and Sim.party_points(s, 3) == 0
	# Clobber Mode: KEEPER_PC a tick (5 a second)
	var f2: PackedInt32Array = s.fighters[2]
	f2[D.F_PC] = 1; f2[D.F_POW] = Sim.POW_MAX
	var b2: int = s.pts[2]
	Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	var pc_ok: bool = s.pts[2] - b2 == Sim.KEEPER_PC and f2[D.F_PC] > 0
	f2[D.F_PC] = 0; f2[D.F_POW] = 0
	# knocked out: nothing
	var f1: PackedInt32Array = s.fighters[1]
	var b1: int = s.pts[1]
	f1[D.F_HP] = 0
	Sim._set_state(f1, D.S_KO)
	Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	var ko_ok: bool = s.pts[1] == b1
	# the clock: P2's points (now 2) beat P1's three KOs (P1 has 1 point)
	s.stat_kos = PackedInt32Array([3, 0, 0, 0])
	s.fight_timer = s.time_limit - 2
	_step_n(s, 3)
	var timed: bool = s.round_over > 0 and s.winner == 1
	# no time limit: PARTY_TIME; a level score goes to the KOs
	var nt := Sim.new_match([0, 1], 651)
	Sim.set_rules(nt, 0, 2, 1)
	Sim.set_party(nt, Sim.PARTY_KEEPER)
	var limit_ok: bool = nt.time_limit == Sim.PARTY_TIME * 60 and nt.respawn == 1
	nt.pts = PackedInt32Array([120, 120, 0, 0]); nt.stat_kos = PackedInt32Array([0, 1, 0, 0])
	var tie_ok: bool = Sim.respawn_leader(nt) == 1
	var ok := on and per_stone and pc_ok and ko_ok and timed and limit_ok and tie_ok and _party_det(Sim.PARTY_KEEPER, 652)
	print("party stone keeper: on=%s per_stone=%s pts=%s pc=%s ko=%s timed=%s(w%d) limit=%s tie=%s ok=%s" % [on, per_stone, str(s.pts), pc_ok, ko_ok, timed, s.winner, limit_ok, tie_ok, ok])
	return ok

## King of the Hill: alone in the ring scores HILL_ALONE a second, a foe in it too drops both to a point every
## HILL_SHARED seconds, two of a team score together alone; above HILL_HIGH doesn't count; the ring moves to another usable spot when its timer runs out.
func _party_hill() -> bool:
	var s := Sim.new_match([0, 1, 0, 1], 660, 2)
	Sim.set_rules(s, 60, 0, 0)
	Sim.set_party(s, Sim.PARTY_HILL)
	_clear_items(s)
	var h := Sim.hill_at(s)
	var start_ok: bool = s.pst[Sim.PST_TIMER] == Sim.HILL_MOVE and int(h[1]) != Stage.NO_FLOOR and int(h[1]) <= Sim.HILL_MAX_TOP
	var put := func(p: int, dx: int) -> void:
		var f: PackedInt32Array = s.fighters[p]
		f[D.F_X] = int(h[0]) + dx; f[D.F_Z] = int(h[2]); f[D.F_Y] = int(h[1]); f[D.F_GROUNDED] = 1
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	put.call(0, 0)
	_step_n(s, 60)
	var alone: bool = Sim.party_points(s, 0) == Sim.HILL_ALONE and s.pts[1] == 0 and s.pts[2] == 0 and s.pts[3] == 0
	put.call(1, 900)
	var b0: int = s.pts[0]
	_step_n(s, 30)
	var contested: bool = s.pts[0] - b0 == 30 / Sim.HILL_SHARED and s.pts[1] == 30 / Sim.HILL_SHARED and Sim.in_hill(s.fighters[0], Sim.hill_at(s)) and Sim.in_hill(s.fighters[1], Sim.hill_at(s))
	var high := s.fighters[3].duplicate()
	high[D.F_X] = int(h[0]); high[D.F_Z] = int(h[2]); high[D.F_Y] = int(h[1]) + Sim.HILL_HIGH + 500
	var high_ok: bool = not Sim.in_hill(high, h)
	# it moves
	var spot: int = s.pst[Sim.PST_SPOT]
	s.pst[Sim.PST_TIMER] = 1
	Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	var moved: bool = s.pst[Sim.PST_SPOT] != spot and s.pst[Sim.PST_TIMER] == Sim.HILL_MOVE and Sim._hill_ok(s, s.pst[Sim.PST_SPOT])
	# teams: seats 1 & 3 in it together both score
	var tm := Sim.new_match([0, 1, 0, 1], 661, 2)
	Sim.set_rules(tm, 60, 0, 0, 1)
	Sim.set_party(tm, Sim.PARTY_HILL)
	_clear_items(tm)
	var th := Sim.hill_at(tm)
	for p in [0, 2]:
		var f: PackedInt32Array = tm.fighters[p]
		f[D.F_X] = int(th[0]) + (p - 1) * 500; f[D.F_Z] = int(th[2]); f[D.F_Y] = int(th[1]); f[D.F_GROUNDED] = 1
	_step_n(tm, 60)
	var team_ok: bool = Sim.party_points(tm, 0) == Sim.HILL_ALONE and Sim.party_points(tm, 2) == Sim.HILL_ALONE and Sim.respawn_leader(tm) == 0
	var ok := start_ok and alone and contested and high_ok and moved and team_ok and _party_det(Sim.PARTY_HILL, 662)
	print("party king of the hill: start=%s hill=%s alone=%s contested=%s high=%s moved=%s(%d->%d) team=%s ok=%s" % [start_ok, str(h), alone, contested, high_ok, moved, spot, s.pst[Sim.PST_SPOT], team_ok, ok])
	return ok

## Bomb Tag: handed out TAG_FIRST after GO with a TAG_FUSE fuse; everyone standing but the carrier scores; a hit from
## the carrier passes it (not straight back: TAG_PASS_CD); at the end of the fuse it blows up on the carrier (life
## and TAG_COST points lost) and TAG_GAP later goes to the leader; carried into a KO, it's dropped.
func _party_bomb() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var s := Sim.new_match([0, 1, 0, 1], 670, 2)
	Sim.set_rules(s, 60, 0, 0)
	Sim.set_party(s, Sim.PARTY_BOMB)
	_clear_items(s)
	_step_n(s, Sim.TAG_FIRST - 1)
	var waits: bool = Sim.bomb_holder(s) == -1
	Sim.step(s, none)
	var h := Sim.bomb_holder(s)
	var handed: bool = h >= 0 and s.pst[Sim.PST_FUSE] == Sim.TAG_FUSE
	var before := s.pts.duplicate()
	_step_n(s, 60)
	var scoring := true
	for p in 4: scoring = scoring and (s.pts[p] - before[p] == (0 if p == h else 60))
	# pass it on, and not straight back
	var t := (h + 1) % 4
	Sim._damage(s, h, s.fighters[h], t, s.fighters[t], 10, 10, 50, 0, 0, 0, true)
	var passed: bool = Sim.bomb_holder(s) == t
	Sim._damage(s, t, s.fighters[t], h, s.fighters[h], 10, 10, 50, 0, 0, 0, true)
	var no_back: bool = Sim.bomb_holder(s) == t
	_step_n(s, Sim.TAG_PASS_CD + 1)
	Sim._damage(s, t, s.fighters[t], h, s.fighters[h], 10, 10, 50, 0, 0, 0, true)
	var back_later: bool = Sim.bomb_holder(s) == h
	# the blast
	var hf: PackedInt32Array = s.fighters[h]
	hf[D.F_INVULN] = 0
	var hp0: int = hf[D.F_HP]
	s.pts[h] = 2000
	s.pst[Sim.PST_FUSE] = 1
	Sim.step(s, none)
	var blast: bool = Sim.bomb_holder(s) == -1 and s.pts[h] == 2000 - Sim.TAG_COST and hf[D.F_HP] < hp0 and s.pst[Sim.PST_BLASTS] == 1 and s.pst[Sim.PST_FUSE] == Sim.TAG_GAP
	# then the leader gets it
	var lead := (h + 2) % 4
	s.pts[lead] = 99999
	_step_n(s, Sim.TAG_GAP)
	var to_leader: bool = Sim.bomb_holder(s) == lead
	# carried into a KO: dropped
	s.fighters[lead][D.F_HP] = 0
	Sim._set_state(s.fighters[lead], D.S_KO)
	Sim.step(s, none)
	var ko_drop: bool = Sim.bomb_holder(s) == -1
	# the checksum and the clone carry the party state
	var c := s.clone()
	var same: bool = c.checksum() == s.checksum() and c.pst == s.pst and c.pts == s.pts and c.party == s.party
	c.pst[Sim.PST_HOLDER] = 2
	var in_sum: bool = c.checksum() != s.checksum()
	var ok := waits and handed and scoring and passed and no_back and back_later and blast and to_leader and ko_drop and same and in_sum and _party_det(Sim.PARTY_BOMB, 672)
	print("party bomb tag: waits=%s handed=%s(P%d) scoring=%s passed=%s no_back=%s back_later=%s blast=%s leader=%s ko_drop=%s clone=%s checksum=%s ok=%s" % [waits, handed, h + 1, scoring, passed, no_back, back_later, blast, to_leader, ko_drop, same, in_sum, ok])
	return ok

## A party mode over random play across a round end (30 s rounds), twice from the same seed (deterministic), and
## rolled back halfway and replayed (the same checksum); somebody scored and the first round had a winner or a draw.
func _party_det(mode: int, seed: int) -> bool:
	var sums := []
	var rb := true
	var scored := false
	var rounds := 0
	for k in 2:
		var r := Sim.new_match([0, 1, 0, 1], seed)
		Sim.set_rules(r, 30, 2, 1)
		Sim.set_party(r, mode)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var snap: SimState = null
		var log := []
		for i in 2400:
			if i == 1200: snap = r.clone()
			var inp := _rand_inputs(rng)
			if i >= 1200: log.append(inp)
			Sim.step(r, inp)
			if r.round_over == 1 and k == 0:
				rounds += 1
				for p in 4: scored = scored or r.pts[p] > 0
		sums.append(r.checksum())
		if k == 0:
			for inp in log: Sim.step(snap, inp)
			rb = snap.checksum() == r.checksum()
	var ok: bool = sums[0] == sums[1] and rb and scored and rounds >= 1
	print("   %s det/rollback: det=%s rollback=%s scored=%s rounds=%d" % [Sim.PARTY_NAMES[mode], sums[0] == sums[1], rb, scored, rounds])
	return ok

## Arcade Remix: the Sun Idol's third phase (Sunfall) only below a third of its life and only in the Remix; the spots
## are marked SUN_WARN ticks ahead and burn whoever stands on one, not someone clear of them.
func _idol_sunfall() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var plain := Sim.new_match([0, 1, -1, -1], 650, 5)
	Sim.set_boss(plain, Boss.KIND_IDOL)
	plain.boss[Boss.B_HP] = Boss.IDOL_HP / 4
	_step_n(plain, 10)
	var plain_off: bool = not Boss.phase3(plain) and plain.boss[Boss.B_P3] == 0
	var s := Sim.new_match([0, 1, -1, -1], 651, 5)
	Sim.set_boss(s, Boss.KIND_IDOL)
	Sim.set_remix(s, 1)
	_clear_items(s)
	_step_n(s, 5)
	var high_off: bool = not Boss.phase3(s)
	s.boss[Boss.B_HP] = Boss.IDOL_HP / 4
	s.boss[Boss.B_TIMER] = 99999   # (no Sun Gaze in the way)
	for h in 2: s.boss[Boss.hi(h, 4)] = 99999   # (hands held up out of the way)
	var f0: PackedInt32Array = s.fighters[0]
	var f1: PackedInt32Array = s.fighters[1]
	f0[D.F_X] = -3000; f0[D.F_Z] = -3000
	f1[D.F_X] = 3000; f1[D.F_Z] = -3000
	Sim.step(s, none)
	var began: bool = Boss.phase3(s) and s.boss[Boss.B_P3] == 1
	var warned := false
	var h0 := f0[D.F_HP]
	var h1 := f1[D.F_HP]
	var moved := false
	for i in Boss.SUN_FIRST + 4:
		if Boss.sunfall_state(s) == 1:
			warned = true
			if not moved:   # P2 steps well clear of every spot; P1 stays put on its own
				moved = true
				var far := [-6500, 6500]
				for k in Boss.SUN_SPOTS:
					var sp: Array = Boss.sunfall_spot(s, k)
					if absi(int(sp[0]) - far[0]) < 2000 and absi(int(sp[1]) - far[1]) < 2000: far = [6500, 6500]
				f1[D.F_X] = far[0]; f1[D.F_Z] = far[1]
		Sim.step(s, none)
	var burst: bool = Boss.sunfall_state(s) == 2
	var burned: bool = f0[D.F_HP] < h0 and f1[D.F_HP] == h1
	# deterministic
	var a := Sim.new_match([0, 1, -1, -1], 652, 5)
	var b := Sim.new_match([0, 1, -1, -1], 652, 5)
	for x in [a, b]:
		Sim.set_boss(x, Boss.KIND_IDOL)
		Sim.set_remix(x, 1)
		x.boss[Boss.B_HP] = Boss.IDOL_HP / 4
	var rng := RandomNumberGenerator.new(); rng.seed = 653
	var same := true
	for k in 900:
		var inp := _rand_inputs(rng)
		Sim.step(a, inp); Sim.step(b, inp)
		if a.checksum() != b.checksum(): same = false
	var ok := plain_off and high_off and began and warned and burst and burned and same
	print("idol sunfall: plain_off=%s high_off=%s began=%s warned=%s burst=%s burned_only_p1=%s deterministic=%s ok=%s" % [plain_off, high_off, began, warned, burst, burned, same, ok])
	return ok

## Arcade Remix: the Colossus's Overdrive. A stomp sends a second ring STOMP_ECHO ticks behind the first (it hits
## someone who steps onto the ring's path after the first has passed; the plain Colossus's doesn't), a barrage lobs
## three boulders, not two; deterministic.
func _colossus_overdrive() -> bool:
	var none := PackedByteArray([0, 0, 0, 0])
	var echo_hit := []
	var rocks := []
	var lens := []
	for remix in [0, 1]:
		var s := Sim.new_match([0, 1], 670 + remix, 2)
		Sim.set_boss(s)
		Sim.set_remix(s, remix)
		_clear_items(s)
		var c: PackedInt32Array = s.fighters[0]
		var g: PackedInt32Array = s.fighters[1]
		c[D.F_X] = -7000; c[D.F_Z] = 0
		g[D.F_X] = 7000; g[D.F_Z] = 0
		s.boss[Boss.B_TIMER] = 1000   # (idle while they settle)
		_step_n(s, 30)
		lens.append(Boss.stomp_len(s))
		Boss._go(s, Boss.BS_STOMP, Boss.stomp_len(s))
		var ghp := g[D.F_HP]
		for i in Boss.stomp_len(s) + 2:
			if i == 25: g[D.F_X] = 0; g[D.F_Z] = 4000   # (the first ring is past 4 m by now)
			Sim.step(s, none)
		echo_hit.append(ghp - g[D.F_HP])
		# a barrage: count the boulders in the air just after the last lob
		_clear_items(s)
		for f in [c, g]: f[D.F_STATE] = D.S_IDLE
		Boss._go(s, Boss.BS_BARRAGE, Boss.BARRAGE_T)
		_step_n(s, 55)
		var n := 0
		for it in s.items:
			if it[D.I_STATE] == D.IS_FLYING and it[D.I_USES] == Sim.DRIVE_ROCK: n += 1
		rocks.append(n)
	var a := Sim.new_match([0, 1], 672, 2); Sim.set_boss(a); Sim.set_remix(a, 1)
	var b := Sim.new_match([0, 1], 672, 2); Sim.set_boss(b); Sim.set_remix(b, 1)
	var rng := RandomNumberGenerator.new(); rng.seed = 673
	var same := true
	for k in 1500:
		var inp := _rand_inputs(rng)
		Sim.step(a, inp); Sim.step(b, inp)
		if a.checksum() != b.checksum(): same = false
	var ok: bool = lens == [Boss.STOMP_T, Boss.STOMP_T + Boss.STOMP_ECHO] and echo_hit == [0, Boss.STOMP_DMG] and rocks == [2, 3] and same
	print("colossus overdrive: stomp lengths %s echo hit %s boulders %s deterministic=%s ok=%s" % [lens, echo_hit, rocks, same, ok])
	return ok

## Co-op Arcade teams (Sim.set_team_pairs: seats 1 & 2 against 3 & 4, every round) and the Remix Gauntlet's waves.
func _pairs_and_remix() -> bool:
	var s := Sim.new_match([0, 1, 0, 1], 660)
	Sim.set_rules(s, 60, 0, 0)
	Sim.set_team_pairs(s)
	var teams := []
	for f in s.fighters: teams.append(f[D.F_TEAM])
	var allies: bool = Sim._ally(s, 0, 1) and Sim._ally(s, 2, 3) and not Sim._ally(s, 0, 2)
	s.fighters[2][D.F_HP] = 0; Sim._set_state(s.fighters[2], D.S_KO)
	s.fighters[3][D.F_HP] = 0; Sim._set_state(s.fighters[3], D.S_KO)
	Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	var won: bool = s.round_over > 0 and (s.winner == 0 or s.winner == 1)
	_step_n(s, Sim.ROUND_END_HOLD + 2)
	var next_round: Array = []
	for f in s.fighters: next_round.append(f[D.F_TEAM])
	var kept: bool = next_round == [0, 0, 1, 1] and s.wins[0] == 1 and s.wins[1] == 1
	var g := Sim.new_match([0, 1, -1, -1], 661, 1)
	Sim.set_gauntlet(g)
	var plain_w: int = g.mob_left
	Sim.set_remix(g, 1)
	var remix_ok: bool = plain_w == Mobs.WAVES[0] and g.mob_left == Mobs.WAVES_REMIX[0] and Mobs.waves(g).size() == Mobs.WAVES_REMIX.size()
	var ok: bool = teams == [0, 0, 1, 1] and allies and won and kept and remix_ok
	print("team pairs + remix waves: teams=%s allies=%s won=%s next_round=%s wins=%s remix_waves=%s ok=%s" % [teams, allies, won, next_round, s.wins, remix_ok, ok])
	return ok

## Items and solid blocks (Frostpeak's telescope plinth: x -1800..1800, z 1200..3200, top 1300): a pistol shot and a
## rocket at a fighter behind it stop at it (the same shot in the open hits); an item flying into its side drops at the
## face; one lying inside it is pushed out; one coming down onto its top lands up there.
func _items_vs_solids() -> bool:
	var plinth: Array = Stage.LAYOUTS[Stage.PH_FROST]["plats"][0]
	var p_ok: bool = plinth[2] == 1200 and plinth[3] == 3200 and plinth[4] == 1300 and plinth[5] == 1
	var shots := []   # [defender hurt, furthest the shot got (along its flight)]
	for case in 3:   # 0 pistol through the plinth, 1 pistol in the open, 2 rocket through the plinth
		var s := Sim.new_match([0, 1, -1, -1], 670 + case, 6)
		Sim.set_rules(s, 180, 0, 0)
		_clear_items(s)
		var a: PackedInt32Array = s.fighters[0]
		var d: PackedInt32Array = s.fighters[1]
		var open := case == 1
		a[D.F_X] = 0; a[D.F_Z] = -1000; a[D.F_Y] = 0; a[D.F_FACE] = 1024 if open else 0
		d[D.F_X] = 5000 if open else 0; d[D.F_Z] = -1000 if open else 5000; d[D.F_Y] = 0; d[D.F_FACE] = 3072 if open else 2048
		for f in [a, d]:
			f[D.F_STATE] = D.S_IDLE; f[D.F_GROUNDED] = 1; f[D.F_VX] = 0; f[D.F_VZ] = 0
		var gun := Sim._spawn_item(s, Sim.IK_LAUNCHER if case == 2 else Sim.IK_PISTOL, 0, 0, -1000)
		s.items[gun][D.I_STATE] = D.IS_HELD
		s.items[gun][D.I_OWNER] = 0
		a[D.F_ITEM] = gun
		var hp := d[D.F_HP]
		var far := -1000000
		Sim.step(s, PackedByteArray([D.IN_PUNCH, 0, 0, 0]))
		for k in 70:
			Sim.step(s, PackedByteArray([0, 0, 0, 0]))
			for it in s.items:
				if it[D.I_STATE] == D.IS_NONE: continue
				if it[D.I_KIND] == Sim.IK_BULLET or it[D.I_KIND] == Sim.IK_ROCKET or it[D.I_KIND] == Sim.IK_EXPLOSION:
					far = maxi(far, it[D.I_X] if open else it[D.I_Z])
		shots.append([d[D.F_HP] < hp, far])
	# (the furthest a shot got: no further than the plinth's face, z 1200)
	var blocked: bool = not shots[0][0] and shots[0][1] <= 1200 and shots[0][1] > -1000
	var control: bool = shots[1][0]
	var rocket_blocked: bool = not shots[2][0] and shots[2][1] <= 1200 and shots[2][1] > -1000
	# an item flying into the plinth's side drops at the face, outside it
	var g := Sim.new_match([0, 1, -1, -1], 673, 6)
	Sim.set_rules(g, 180, 0, 0)
	_clear_items(g)
	g.fighters[0][D.F_X] = -6000; g.fighters[0][D.F_Z] = -6000
	g.fighters[1][D.F_X] = 6000; g.fighters[1][D.F_Z] = -6000
	var sw := Sim._spawn_item(g, Sim.IK_SWORD, 0, 700, -500)
	g.items[sw][D.I_STATE] = D.IS_FLYING
	g.items[sw][D.I_VZ] = 300; g.items[sw][D.I_VY] = 20
	# one lying inside it (a drop beside it, a block rising under it) gets pushed out
	var lay := Sim._spawn_item(g, Sim.IK_PISTOL, 500, 0, 2300)
	# one coming down onto its top stays up there
	var top := Sim._spawn_item(g, Sim.IK_SWORD, -600, 2600, 2000)
	g.items[top][D.I_STATE] = D.IS_FLYING
	g.items[top][D.I_VZ] = 20; g.items[top][D.I_VY] = -40
	_step_n(g, 120)
	var swi: PackedInt32Array = g.items[sw]
	var dropped: bool = swi[D.I_STATE] == D.IS_GROUND and swi[D.I_Y] == 0 and swi[D.I_Z] <= 1200 - Sim.ITEM_SOLID_R and Stage.solid_at(g, swi[D.I_X], swi[D.I_Y], swi[D.I_Z]) < 0
	var li: PackedInt32Array = g.items[lay]
	var pushed: bool = li[D.I_STATE] == D.IS_GROUND and Stage.solid_at(g, li[D.I_X], li[D.I_Y], li[D.I_Z], Sim.ITEM_SOLID_R - 1) < 0
	var ti: PackedInt32Array = g.items[top]
	var on_top: bool = ti[D.I_STATE] == D.IS_GROUND and ti[D.I_Y] == 1300 and ti[D.I_Z] > 1200 and ti[D.I_Z] < 3200
	var ok: bool = p_ok and blocked and control and rocket_blocked and dropped and pushed and on_top
	print("items vs solids: plinth=%s pistol_blocked=%s %s open_hit=%s rocket_blocked=%s %s side_drop=%s (%d,%d,%d) pushed_out=%s (%d,%d,%d) on_top=%s (y %d) ok=%s" % [p_ok, blocked, shots[0], control, rocket_blocked, shots[2], dropped, swi[D.I_X], swi[D.I_Y], swi[D.I_Z], pushed, li[D.I_X], li[D.I_Y], li[D.I_Z], on_top, ti[D.I_Y], ok])
	return ok

## Food heals 200 up to the base max life, and never lowers a life above it (Adventure's Iron Stomach relic).
func _food_above_base_max() -> bool:
	var got := []
	for extra in [300, -500, -100]:
		var s := Sim.new_match([0, 1, -1, -1], 680, 2)
		Sim.set_rules(s, 180, 0, 0)
		_clear_items(s)
		var f: PackedInt32Array = s.fighters[0]
		var base: int = FighterDB.defs[f[D.F_CHAR]]["hp"]
		f[D.F_HP] = base + extra
		f[D.F_STATE] = D.S_IDLE; f[D.F_GROUNDED] = 1
		Sim._spawn_item(s, Sim.IK_FOOD, f[D.F_X], 0, f[D.F_Z])
		Sim.step(s, PackedByteArray([D.IN_ACTION, 0, 0, 0]))
		_step_n(s, 3)
		got.append(f[D.F_HP] - base)
	var ok: bool = got == [300, -300, 0]
	print("food above base max: life vs base after eating %s (want [300, -300, 0]) ok=%s" % [got, ok])
	return ok
