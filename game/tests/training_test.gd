extends SceneTree
## Training tools (view/training_lab.gd) on a bare Training SimState, no main scene:
## dummy settings apply (shield guard, item, stones held, quick roll, CPU level path), record & playback feeds the
## sim the very inputs recorded (and the same start + inputs give the same state), the info read-out fills in,
## position resets, and every roster fighter's combo trials are completed by scripted P1 inputs.
## godot --headless --path . --script res://tests/training_test.gd
var fails := 0

func _initialize() -> void:
	FighterDB.ensure_loaded()
	_check(_settings(), "dummy settings")
	_check(_record_playback(), "record & playback")
	_check(_info(), "info read-out")
	_check(_trials(), "combo trials (every fighter)")
	print("TRAINING TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: fails += 1

func _clear_items(s: SimState) -> void:
	for it in s.items: it[D.I_STATE] = D.IS_NONE
	s.item_spawn_timer = 1 << 20

func _new(c0: int, c1: int, seed := 300) -> SimState:
	var s := Sim.new_match([c0, c1, -1, -1], seed)
	Sim.set_training(s)
	s.hazards = 0
	_clear_items(s)
	return s

## One tick through the lab as main.gd does it.
func _tick(s: SimState, lab: TrainingLab, p1_raw: int, dummy_base := 0) -> void:
	var inp := PackedByteArray([0, 0, 0, 0])
	inp[1] = lab.dummy_input(s, dummy_base, p1_raw)
	inp[0] = lab.p1_input(p1_raw)
	lab.pre_step(s)
	Sim.step(s, inp)
	s.item_spawn_timer = 1 << 20
	lab.post_step(s)

func _held(s: SimState, p: int) -> int:
	var f: PackedInt32Array = s.fighters[p]
	return s.items[f[D.F_ITEM]][D.I_KIND] if f[D.F_ITEM] >= 0 else 0

func _settings() -> bool:
	var s := _new(0, 1)
	var lab := TrainingLab.new()
	lab.setup(FighterDB.defs[0], 0)
	TrainingLab.reset_positions(s, "centre", 1400)
	var f0: PackedInt32Array = s.fighters[0]
	var d: PackedInt32Array = s.fighters[1]
	var close: bool = absi(d[D.F_X] - f0[D.F_X]) == 1400 and d[D.F_Z] == f0[D.F_Z]
	# item
	lab.item = TrainingLab.ITEMS.find(Sim.IK_SPEAR)
	_tick(s, lab, 0)
	var has_item := _held(s, 1) == Sim.IK_SPEAR
	# guard Always: a shield, and P1's jab is blocked (no life lost), the shield never breaks
	lab.guard = 1
	for k in 3: _tick(s, lab, 0)
	var has_shield := _held(s, 1) == Sim.IK_SHIELD
	var hp0: int = d[D.F_HP]
	for k in 120: _tick(s, lab, D.IN_ATTACK if k % 12 == 0 else 0)
	var blocked: bool = s.fighters[1][D.F_HP] == hp0 and _held(s, 1) == Sim.IK_SHIELD and lab.adv_kind == "block"
	# guard Never: the shield goes, the item comes back, the jab hits
	lab.guard = 0
	for k in 40: _tick(s, lab, 0)
	var back_item := _held(s, 1) == Sim.IK_SPEAR
	lab.item = 0
	for k in 2: _tick(s, lab, 0)
	var no_item := _held(s, 1) == 0
	# stones held: 2
	lab.stones = 3
	_tick(s, lab, 0)
	var st2: int = 0
	for g in D.STONE_COUNT:
		if s.fighters[1][D.F_STONES] & (1 << g): st2 += 1
	lab.stones = 1   # 0 held: they go back to the stone spawns
	_tick(s, lab, 0)
	var st0: bool = s.fighters[1][D.F_STONES] == 0
	lab.stones = 0
	# quick roll: knocked down, the dummy mashes and rolls (up sooner than lying still)
	var down_ticks := []
	for w in 2:
		lab.wakeup = w
		var s2 := _new(0, 1)
		TrainingLab.reset_positions(s2, "centre", 1400)
		var dd: PackedInt32Array = s2.fighters[1]
		Sim._damage(s2, 0, s2.fighters[0], 1, dd, 50, 20, 100, 100, D.HF_KNOCKDOWN, 0)
		var n := 0
		var rolled := false
		while n < 400 and dd[D.F_STATE] != D.S_GETUP:
			_tick(s2, lab, 0)
			n += 1
		for k in 4:
			_tick(s2, lab, 0)
			if dd[D.F_ROLL] == 1: rolled = true
		down_ticks.append([n, rolled])
	var quick: bool = down_ticks[1][0] < down_ticks[0][0] and down_ticks[1][1] and not down_ticks[0][1]
	# reset to the wall: the dummy near the +X wall
	TrainingLab.reset_positions(s, "wall", 1400)
	var wall: bool = s.fighters[1][D.F_X] > Stage.half(s) - 1500 and s.fighters[0][D.F_X] < s.fighters[1][D.F_X]
	print("  settings: close=%s item=%s shield=%s blocked=%s item_back=%s no_item=%s stones2=%d stones0=%s down=%s wall=%s" % [close, has_item, has_shield, blocked, back_item, no_item, st2, st0, down_ticks, wall])
	return close and has_item and has_shield and blocked and back_item and no_item and st2 == 2 and st0 and quick and wall

func _record_playback() -> bool:
	var s := _new(0, 1)
	var lab := TrainingLab.new()
	lab.setup(FighterDB.defs[0], 0)
	TrainingLab.reset_positions(s, "centre", 3000)
	var start := s.clone()
	lab.start_recording()
	var script := PackedByteArray()
	for k in 240:
		var b := D.IN_RIGHT if k < 60 else (D.IN_UP if k < 100 else 0)
		if k == 120 or k == 150: b |= D.IN_JUMP
		if k == 180 or k == 200: b |= D.IN_ATTACK
		script.append(b)
		_tick(s, lab, b)
	lab.stop_recording()
	var rec_ok: bool = lab.rec == script and s.fighters[0][D.F_X] == start.fighters[0][D.F_X]   # (P1 stood still)
	var end_rec := s.checksum()
	# play it back from the same start: the same inputs reach the sim, the same state comes out
	var s2 := start.clone()
	var lab2 := TrainingLab.new()
	lab2.setup(FighterDB.defs[0], 0)
	lab2.rec = lab.rec.duplicate()
	lab2.toggle_playback()
	for k in 240: _tick(s2, lab2, 0)
	var same_inputs: bool = lab2.played == script
	var same_state: bool = s2.checksum() == end_rec
	# it loops
	for k in 10: _tick(s2, lab2, 0)
	var loops: bool = lab2.played.size() == 250 and lab2.played[240] == script[0] and lab2.play_i == 10
	lab2.toggle_playback()
	var off: bool = lab2.rec_mode == TrainingLab.REC_OFF
	# the cap: 10 s
	var lab3 := TrainingLab.new()
	lab3.start_recording()
	for k in 700: _tick(s, lab3, D.IN_LEFT)
	var capped: bool = lab3.rec.size() == TrainingLab.REC_MAX and lab3.rec_mode == TrainingLab.REC_OFF
	print("  record: rec=%s same_inputs=%s same_state=%s loops=%s off=%s capped=%s" % [rec_ok, same_inputs, same_state, loops, off, capped])
	return rec_ok and same_inputs and same_state and loops and off and capped

func _info() -> bool:
	var s := _new(0, 1)
	var lab := TrainingLab.new()
	lab.setup(FighterDB.defs[0], 0)
	TrainingLab.reset_positions(s, "centre", 1300)
	for k in 90: _tick(s, lab, D.IN_ATTACK if k == 0 else 0)
	var lines := lab.info_lines(s)
	print("  info: ", lines)
	return lab.last_dmg > 0 and lab.combo_hits == 1 and lab.move_fd.size() == 3 and lab.adv_kind == "hit" and lines.size() >= 5

## Scripted P1 inputs for each trial, a few timings each; a trial passes if any timing completes it.
func _trial_inputs(t: Dictionary, k: int, v: int) -> int:
	var steps: Array = t["steps"]
	var w := v / 4
	if steps[0] == "grab":   # Action, then Attack while holding
		if k == 2: return D.IN_ACTION
		if k == 12 + w * 3: return D.IN_ATTACK
		return 0
	if steps.size() == 3:   # Light x3: Attack presses every few ticks
		return D.IN_ATTACK if k % (4 + w) == 0 and k < 80 else 0
	# Light, then the special (Jump + Attack / Jump + Action) a little later
	if k == 0: return D.IN_ATTACK
	if k == 6 + w * 6: return D.IN_JUMP | (D.IN_ATTACK if steps[1] == "sp1" else D.IN_ACTION)
	return 0

func _trials() -> bool:
	var ok := true
	for c in FighterDB.defs.size():
		var def: Dictionary = FighterDB.defs[c]
		if Progress.SECRET.has(str(def["id"])): continue
		var trs := TrainingLab.trials_for(def)
		var got := []
		for i in trs.size():
			var done := false
			for v in 24:
				var s := _new(c, 0 if c != 0 else 1, 400 + v)
				var lab := TrainingLab.new()
				lab.setup(def, 0)
				lab.select_trial(i)
				TrainingLab.reset_positions(s, "centre", [400, 600, 800, 1100][v % 4])
				for k in 160:
					_tick(s, lab, _trial_inputs(trs[i], k, v))
					if lab.just_done == i: done = true
				if done: break
			got.append(done)
			if not done: ok = false
		print("  trials %s: %s" % [def["id"], got])
		if trs.size() != 3: ok = false
	return ok
