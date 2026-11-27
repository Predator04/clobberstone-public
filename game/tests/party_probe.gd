extends SceneTree
## The Versus party modes (Sim.PARTY_*) played by four CPUs on the sim alone: do the CPUs go for the objective, does
## every round end at the time limit with a winner, and how are the points spread?
## PP_N rounds per mode (default 4, stages in turn from PP_STAGE0), 120 s rounds, items Many, hazards on, mixed levels.
## Per mode: rounds with a winner, the winner's points, points per CPU (mean), the leader's share of all points, KOs per
## round; King of the Hill: share of the time someone scores (alone in the ring); Bomb Tag: passes and blasts per round.
## PP_BLIND=1: the same with CpuBot.PARTY_AWARE off (CPUs that play a plain KO race), to compare.
## godot --headless --path . -s tests/party_probe.gd      (PP_N=4 PP_MODES=1,2,3 PP_TIME=120)
const LEVELS := [0.2, 0.35, 0.5, 0.65, 0.8, 0.95]

func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("PP_N")) if OS.get_environment("PP_N") != "" else 4
	var secs := int(OS.get_environment("PP_TIME")) if OS.get_environment("PP_TIME") != "" else 120
	var st0 := int(OS.get_environment("PP_STAGE0")) if OS.get_environment("PP_STAGE0") != "" else 0
	var modes := (OS.get_environment("PP_MODES") if OS.get_environment("PP_MODES") != "" else "1,2,3").split(",")
	CpuBot.PARTY_AWARE = OS.get_environment("PP_BLIND") != "1"
	var all_ok := true
	print("party probe: %d rounds per mode, %d s, CPUs %s" % [n, secs, "aware" if CpuBot.PARTY_AWARE else "BLIND (PARTY_AWARE off)"])
	for ms in modes:
		var mode := int(ms)
		var won := 0
		var wpts := 0
		var tot := 0
		var lead_share := 0.0
		var kos := 0
		var scoring_ticks := 0
		var ticks := 0
		var passes := 0
		var blasts := 0
		var zero_rounds := 0
		var lines := PackedStringArray()
		for k in n:
			var seed := 7300 + k * 131 + mode * 9001
			var st := (st0 + k) % Stage.STAGES.size()
			var r := RandomNumberGenerator.new()
			r.seed = seed
			var chars := []
			for p in 4: chars.append(r.randi_range(0, FighterDB.defs.size() - 1))
			var s := Sim.new_match(chars, seed, st)
			Sim.set_rules(s, secs, 3, 1, 0, Sim.ITEM_MASK_ALL)
			Sim.set_party(s, mode)
			var bots := []
			var lv := []
			for p in 4:
				var b := CpuBot.new(p, seed + p * 17)
				b.level = LEVELS[r.randi_range(0, LEVELS.size() - 1)]
				lv.append(b.level)
				bots.append(b)
			var inp := PackedByteArray([0, 0, 0, 0])
			var last_holder := -1
			var guard := 0
			while s.round_over == 0 and guard < (secs + 30) * 60:
				guard += 1
				for p in 4: inp[p] = bots[p].next_input(s)
				var before := s.pts.duplicate()
				Sim.step(s, inp)
				if s.round_over != 0: break
				if Sim.party_on(s) and not Sim.counting_down(s):
					ticks += 1
					if mode == Sim.PARTY_HILL:
						for p in 4:
							if s.pts[p] > before[p]:
								scoring_ticks += 1
								break
					if mode == Sim.PARTY_BOMB:
						var hp := Sim.bomb_holder(s)
						if hp >= 0 and last_holder >= 0 and hp != last_holder: passes += 1
						last_holder = hp
			if mode == Sim.PARTY_BOMB: blasts += s.pst[Sim.PST_BLASTS]
			var pts := []
			var sum := 0
			var mx := 0
			for p in 4:
				pts.append(Sim.party_points(s, p))
				sum += Sim.party_points(s, p)
				mx = maxi(mx, Sim.party_points(s, p))
				kos += s.stat_kos[p]
			tot += sum
			if sum == 0: zero_rounds += 1
			lead_share += float(mx) / maxf(sum, 1)
			if s.winner >= 0:
				won += 1
				wpts += Sim.party_points(s, s.winner)
			lines.append("   %-22s winner %s  pts %s  KOs %s  levels %s  ended@%ds" % [Stage.STAGES[st][0], ("P%d" % (s.winner + 1)) if s.winner >= 0 else "draw", str(pts), str(Array(s.stat_kos)), str(lv), s.fight_timer / 60])
		print("== %s ==" % Sim.PARTY_NAMES[mode])
		for l in lines: print(l)
		var msg := "   rounds with a winner %d/%d  winner pts %.1f  pts per CPU %.1f  leader share %.0f%%  KOs/round %.1f" % [won, n, float(wpts) / maxi(won, 1), float(tot) / (4.0 * n), 100.0 * lead_share / n, float(kos) / n]
		if mode == Sim.PARTY_HILL: msg += "  someone scoring %.0f%% of the time" % (100.0 * scoring_ticks / maxi(ticks, 1))
		if mode == Sim.PARTY_BOMB: msg += "  passes/round %.1f  blasts/round %.1f" % [float(passes) / n, float(blasts) / n]
		print(msg)
		var ok := won >= n - 1 and zero_rounds == 0
		print("   %s" % ("OK" if ok else "PROBLEM: rounds without a winner or without points"))
		all_ok = all_ok and ok
	print("PARTY PROBE: %s" % ("ALL OK" if all_ok else "PROBLEMS"))
	quit()
