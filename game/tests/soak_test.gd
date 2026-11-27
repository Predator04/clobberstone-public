extends SceneTree
## Soak test: CPU-vs-CPU matches on every stage under varied rules, checking for script errors,
## fighters leaving the arena, states that never end, item build-up, and that fights finish.
## usage: godot --headless -s tests/soak_test.gd   (SOAK_TICKS=N per match, default 9000)
func _init():
	FighterDB.ensure_loaded()
	var ticks := int(OS.get_environment("SOAK_TICKS")) if OS.get_environment("SOAK_TICKS") != "" else 9000
	var problems := []
	var configs := []
	for st in Stage.STAGES.size():
		configs.append([st, 180, 2, 1, 0, false])
		configs.append([st, 90, 3, 1, 1, false])
	configs.append([2, 0, 2, 1, 0, true])   # boss
	configs.append([2, 0, 2, 1, 0, "remix_colossus"])   # the Remix's Overdrive Colossus
	configs.append([1, 0, 2, 1, 0, "gauntlet"])
	configs.append([5, 0, 2, 1, 0, "idol"])
	configs.append([0, 0, 0, 0, 0, false])
	for m in range(1, Sim.PARTY_NAMES.size()):   # the Versus party modes (60 s rounds; one in teams)
		configs.append([m - 1, 60, 3, 1, 0, "party%d" % m])
		configs.append([m + 3, 60, 2, 1, 1 if m == 2 else 0, "party%d" % m])
	var k := 0
	for c in configs:
		k += 1
		var remix_boss: bool = typeof(c[5]) == TYPE_STRING and c[5] == "remix_colossus"
		var boss: bool = (typeof(c[5]) == TYPE_BOOL and c[5]) or remix_boss
		var gaunt: bool = typeof(c[5]) == TYPE_STRING and c[5] == "gauntlet"
		var idol: bool = typeof(c[5]) == TYPE_STRING and c[5] == "idol"
		var party: int = int(str(c[5]).substr(5)) if typeof(c[5]) == TYPE_STRING and str(c[5]).begins_with("party") else 0
		var n := FighterDB.defs.size()   # (ROSTER_TEST=N exercises a bigger roster)
		var chars := [k % n, (k + 1) % n, -1, -1] if boss or gaunt or idol else [k % n, (k + 1) % n, (k + 2) % n, (k + 3) % n]
		var s := Sim.new_match(chars, 900 + k, c[0])
		Sim.set_rules(s, c[1], c[2], c[3], c[4])
		if boss: Sim.set_boss(s)
		if remix_boss: Sim.set_remix(s, 1)
		if gaunt: Sim.set_gauntlet(s)
		if idol: Sim.set_boss(s, Boss.KIND_IDOL)
		if party > 0: Sim.set_party(s, party)
		var best_pts := 0
		var bots := []
		for p in 4:
			var b := CpuBot.new(p, k * 13 + p); b.level = [0.35, 0.6, 0.85][(k + p) % 3]; bots.append(b)
		var same_state := [0, 0, 0, 0]
		var last_state := [-1, -1, -1, -1]
		var fights := 0
		var max_items := 0
		for t in ticks:
			var inp := PackedByteArray([0, 0, 0, 0])
			for p in 4: inp[p] = bots[p].next_input(s)
			var rn := s.round_no
			Sim.step(s, inp)
			if s.round_no != rn: fights += 1
			if party > 0: best_pts = maxi(best_pts, s.pts[0] + s.pts[1] + s.pts[2] + s.pts[3])
			var live := 0
			for it in s.items: if it[D.I_STATE] != D.IS_NONE: live += 1
			max_items = maxi(max_items, live)
			for p in 4:
				var f: PackedInt32Array = s.fighters[p]
				if f[D.F_ACTIVE] == 0: continue
				var lim := Stage.half(s) + 200
				if absi(f[D.F_X]) > lim or absi(f[D.F_Z]) > lim or f[D.F_Y] < -3000 or f[D.F_Y] > 15500:   # (a fusion launch from a raised deck peaks near 12.7-14.1 m; it comes back down)
					problems.append("cfg %s: P%d out of bounds at tick %d (%d,%d,%d) state %d" % [c, p + 1, t, f[D.F_X], f[D.F_Y], f[D.F_Z], f[D.F_STATE]])
					break
				if f[D.F_STATE] == last_state[p] and f[D.F_STATE] != D.S_KO and f[D.F_STATE] != D.S_IDLE and f[D.F_STATE] != D.S_RUN: same_state[p] += 1
				else: same_state[p] = 0
				last_state[p] = f[D.F_STATE]
				if same_state[p] == 1500: problems.append("cfg %s: P%d stuck in state %d for 25 s at tick %d" % [c, p + 1, f[D.F_STATE], t])
		if max_items > 60: problems.append("cfg %s: items piled up to %d" % [c, max_items])
		print("soak %s: %d fights finished in %d ticks, max live items %d, phase %d" % [c, fights, ticks, max_items, s.stage_phase])
		if party > 0 and best_pts == 0: problems.append("cfg %s: nobody scored a party point" % [c])
		if fights == 0 and c[1] > 0 and ticks > (c[1] + 12) * 60: problems.append("cfg %s: no fight finished in %d ticks" % [c, ticks])
	print("SOAK OK" if problems.is_empty() else "SOAK PROBLEMS:\n  " + "\n  ".join(problems))
	quit(0 if problems.is_empty() else 1)
