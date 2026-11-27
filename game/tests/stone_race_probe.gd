extends SceneTree
## Stone race in 4-player free-for-alls, on the sim alone: is collecting the three Clobberstones still the heart of
## the fight, or do the stones take a back seat to four fighters just beating on each other?
## Four CPUs (mixed levels SR_LEVELS, seeded per match) on every stage (SR_STAGES, default all 8), SR_N matches per
## stage per rule set:
##   party:   PARTY rules (180 s KO race, respawns, items Many, hazards on, ghosts on)
##   classic: CLASSIC rules (180 s last one standing, items Normal, hazards on, ghosts on; one round = one sample)
## Reports per rule set: Clobber Modes per match (and per minute), seconds to the first transform (median, % of
## matches with one inside 60 s), share of time each stone is loose / held / held in Clobber Mode / waiting to drop
## in, how often a 1- or 2-stone holder loses them (to a hit / to a KO) against going on to transform, how long a
## loose stone lies before someone takes it and how many others were within 4 m (contested), and what the CPUs
## chase while a stone is loose (a stone / a fighter / an item / nothing).
## godot --headless --path . -s tests/stone_race_probe.gd      (SR_N=6 SR_RULES=party,classic SR_STAGES=0,1,..,7)
## SR_PULL=1,2,6 SR_HPULL=3: try other CpuBot.STONE_PULL / HOLDER_PULL_TWO values.
const LEVELS := [0.2, 0.35, 0.5, 0.65, 0.8, 0.95]

func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("SR_N")) if OS.get_environment("SR_N") != "" else 6
	var rules := (OS.get_environment("SR_RULES") if OS.get_environment("SR_RULES") != "" else "party,classic").split(",")
	var stages := (OS.get_environment("SR_STAGES") if OS.get_environment("SR_STAGES") != "" else "0,1,2,3,4,5,6,7").split(",")
	var levels: Array = LEVELS
	if OS.get_environment("SR_LEVELS") != "":
		levels = Array(OS.get_environment("SR_LEVELS").split(",")).map(func(x): return float(x))
	var nd := FighterDB.defs.size()
	if OS.get_environment("SR_PULL") != "":
		var pl: Array[int] = []
		for x in OS.get_environment("SR_PULL").split(","): pl.append(int(x))
		CpuBot.STONE_PULL = pl
	if OS.get_environment("SR_HPULL") != "": CpuBot.HOLDER_PULL_TWO = int(OS.get_environment("SR_HPULL"))
	print("CpuBot.STONE_PULL %s  HOLDER_PULL_TWO %d" % [CpuBot.STONE_PULL, CpuBot.HOLDER_PULL_TWO])
	for rule in rules:
		var A := _new_acc()
		var per_stage := []
		for si in stages.size():
			var st := int(stages[si])
			var S := _new_acc()
			for k in n:
				var seed := 9100 + k * 31 + st * 1013 + (0 if rule == "party" else 50000)
				var r := RandomNumberGenerator.new()
				r.seed = seed
				var chars := []
				for p in 4: chars.append(r.randi_range(0, nd - 1))
				var s := Sim.new_match(chars, seed, st)
				if rule == "party":
					Sim.set_rules(s, 180, 3, 1, 0, Sim.ITEM_MASK_ALL)
					Sim.set_ghosts(s, 1)
					Sim.set_respawn(s, 1)
				else:
					Sim.set_rules(s, 180, 2, 1, 0, Sim.ITEM_MASK_ALL)
					Sim.set_ghosts(s, 1)
					Sim.set_respawn(s, 0)
				var bots := []
				for p in 4:
					var b := CpuBot.new(p, seed + p * 17)
					b.level = levels[r.randi_range(0, levels.size() - 1)]
					bots.append(b)
				_run(s, bots, S)
			per_stage.append([st, S])
			_merge(A, S)
		print("== %s (%d matches) ==" % [rule, A.matches])
		_report(A)
		for ps in per_stage:
			var S2: Dictionary = ps[1]
			print("   stage %d %-22s  CM/match %.2f  first %s  loose %2.0f%%  held %2.0f%%  inCM %2.0f%%  wait %2.0f%%  stone-chase %2.0f%%" % [ps[0], Stage.STAGES[ps[0]][0],
				float(S2.transforms) / S2.matches, _med_s(S2.first), 100.0 * S2.t_free / maxi(S2.t_all, 1), 100.0 * S2.t_held / maxi(S2.t_all, 1),
				100.0 * S2.t_pc / maxi(S2.t_all, 1), 100.0 * S2.t_wait / maxi(S2.t_all, 1), 100.0 * S2.c_stone / maxi(S2.c_all, 1)])
	quit()

func _new_acc() -> Dictionary:
	return {matches = 0, ticks = 0, transforms = 0, first = [], first60 = 0, none = 0,
		t_free = 0, t_held = 0, t_pc = 0, t_wait = 0, t_all = 0,
		ep1 = 0, ep1_lost_hit = 0, ep1_lost_ko = 0, ep1_to2 = 0,
		ep2 = 0, ep2_lost_hit = 0, ep2_lost_ko = 0, ep2_cm = 0, t_two = 0,
		picks = 0, pick_wait = 0, pick_contested = 0,
		c_stone = 0, c_foe = 0, c_holder = 0, c_item = 0, c_none = 0, c_all = 0}

func _merge(a: Dictionary, b: Dictionary) -> void:
	for k in a.keys():
		if a[k] is Array: a[k].append_array(b[k])
		else: a[k] += b[k]

func _ns(f: PackedInt32Array) -> int:
	var n := 0
	for g in D.STONE_COUNT:
		if f[D.F_STONES] & (1 << g): n += 1
	return n

func _run(s: SimState, bots: Array, S: Dictionary) -> void:
	S.matches += 1
	var prev_n := [0, 0, 0, 0]
	var prev_pc := [0, 0, 0, 0]
	var free_since := [-1, -1, -1]
	var first := -1
	var t := 0
	while s.round_over == 0 and t < 60 * 60 * 6:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in 4: inp[p] = bots[p].next_input(s)
		# what each able CPU went for while a stone was there to be had
		var loose := false
		for st in s.stones:
			if st[D.G_STATE] == D.GS_FREE: loose = true
		if loose and s.countdown == 0:
			for p in 4:
				var f: PackedInt32Array = s.fighters[p]
				if f[D.F_ACTIVE] == 0 or f[D.F_PC] > 0 or f[D.F_GHOST] > 0 or f[D.F_HP] <= 0: continue
				var cw: int = bots[p].goal
				S.c_all += 1
				if cw >= 200: S.c_item += 1
				elif cw >= 100: S.c_stone += 1
				elif cw >= 0:
					S.c_foe += 1
					if _ns(s.fighters[cw]) > 0: S.c_holder += 1
				else: S.c_none += 1
		var was_free := []
		for g in D.STONE_COUNT: was_free.append(s.stones[g][D.G_STATE] == D.GS_FREE)
		Sim.step(s, inp)
		t += 1
		if s.countdown > 0: continue
		S.ticks += 1
		for g in D.STONE_COUNT:
			var st: PackedInt32Array = s.stones[g]
			S.t_all += 1
			match st[D.G_STATE]:
				D.GS_FREE:
					S.t_free += 1
					if free_since[g] < 0: free_since[g] = t
				D.GS_SPAWN_WAIT:
					S.t_wait += 1
					free_since[g] = -1
				D.GS_HELD:
					if s.fighters[st[D.G_OWNER]][D.F_PC] > 0: S.t_pc += 1
					else: S.t_held += 1
					if was_free[g] and free_since[g] >= 0:
						S.picks += 1
						S.pick_wait += t - free_since[g]
						var o: PackedInt32Array = s.fighters[st[D.G_OWNER]]
						for q in 4:
							if q == st[D.G_OWNER]: continue
							var f2: PackedInt32Array = s.fighters[q]
							if f2[D.F_ACTIVE] == 0 or f2[D.F_HP] <= 0 or f2[D.F_GHOST] > 0: continue
							var dx: int = f2[D.F_X] - o[D.F_X]
							var dz: int = f2[D.F_Z] - o[D.F_Z]
							if dx * dx + dz * dz < 4000 * 4000:
								S.pick_contested += 1
								break
					free_since[g] = -1
		for p in 4:
			var f: PackedInt32Array = s.fighters[p]
			var nn := _ns(f)
			var pc := 1 if f[D.F_PC] > 0 else 0
			if nn == 2 and pc == 0: S.t_two += 1
			if pc == 1 and prev_pc[p] == 0:
				S.transforms += 1
				if prev_n[p] == 2: S.ep2_cm += 1
				if first < 0: first = s.fight_timer
			elif pc == 0 and prev_pc[p] == 0:
				if nn > prev_n[p]:
					if prev_n[p] == 0: S.ep1 += 1
					if nn >= 2 and prev_n[p] < 2:
						S.ep2 += 1
						if prev_n[p] == 1: S.ep1_to2 += 1
				elif nn < prev_n[p]:
					var ko: bool = f[D.F_HP] <= 0 or f[D.F_STATE] == D.S_KO
					if prev_n[p] == 1:
						if ko: S.ep1_lost_ko += 1
						else: S.ep1_lost_hit += 1
					elif prev_n[p] == 2:
						if ko: S.ep2_lost_ko += 1
						else: S.ep2_lost_hit += 1
			prev_n[p] = nn
			prev_pc[p] = pc
	if first >= 0:
		S.first.append(first / 60.0)
		if first <= 60 * 60: S.first60 += 1
	else: S.none += 1

func _med_s(a: Array) -> String:
	if a.is_empty(): return "  -  "
	var b := a.duplicate()
	b.sort()
	return "%4.0fs" % b[b.size() / 2]

func _report(A: Dictionary) -> void:
	var mins: float = A.ticks / 3600.0
	print("  Clobber Modes: %.2f a match (%.2f a minute), matches with none %d/%d" % [float(A.transforms) / A.matches, A.transforms / maxf(mins, 0.01), A.none, A.matches])
	print("  first transform: median %s, inside 60 s in %d/%d matches (%.0f%%)" % [_med_s(A.first), A.first60, A.matches, 100.0 * A.first60 / A.matches])
	print("  stones: loose %.0f%%  held %.0f%%  held in Clobber Mode %.0f%%  waiting to drop in %.0f%%" % [100.0 * A.t_free / maxi(A.t_all, 1),
		100.0 * A.t_held / maxi(A.t_all, 1), 100.0 * A.t_pc / maxi(A.t_all, 1), 100.0 * A.t_wait / maxi(A.t_all, 1)])
	print("  someone on 2 stones %.0f%% of the time" % [100.0 * A.t_two / maxi(A.ticks, 1)])
	var l1: int = A.ep1_lost_hit + A.ep1_lost_ko
	print("  1-stone holds: %d, lost %d (%.0f%%: hit %d, KO %d), went on to 2: %d (%.0f%%)" % [A.ep1, l1, 100.0 * l1 / maxi(A.ep1, 1), A.ep1_lost_hit, A.ep1_lost_ko, A.ep1_to2, 100.0 * A.ep1_to2 / maxi(A.ep1, 1)])
	var l2: int = A.ep2_lost_hit + A.ep2_lost_ko
	print("  2-stone holds: %d, lost %d (%.0f%%: hit %d, KO %d), transformed %d (%.0f%%)" % [A.ep2, l2, 100.0 * l2 / maxi(A.ep2, 1), A.ep2_lost_hit, A.ep2_lost_ko, A.ep2_cm, 100.0 * A.ep2_cm / maxi(A.ep2, 1)])
	print("  loose stone taken after %.1f s on average, %.0f%% with another fighter within 4 m (%d pick-ups)" % [A.pick_wait / 60.0 / maxi(A.picks, 1), 100.0 * A.pick_contested / maxi(A.picks, 1), A.picks])
	print("  CPU goal while a stone is loose: stone %.0f%%  fighter %.0f%% (a stone holder %.0f%%)  item %.0f%%  none/other %.0f%%" % [100.0 * A.c_stone / maxi(A.c_all, 1),
		100.0 * A.c_foe / maxi(A.c_all, 1), 100.0 * A.c_holder / maxi(A.c_all, 1), 100.0 * A.c_item / maxi(A.c_all, 1), 100.0 * A.c_none / maxi(A.c_all, 1)])
