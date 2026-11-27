extends SceneTree
## Is the Remix Idol (Sunfall third phase) harder than the plain one? P1 = a CPU stand-in at SF_LEVEL (0.55, a fair
## player), the ally at 0.9 (the Remix's final level), Sunscorch Ruins, SF_N fights each with remix off / on:
## win rate, minutes, P1 life lost, times P1 was KO'd, Sunfall burns on P1.
func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("SF_N")) if OS.get_environment("SF_N") != "" else 8
	var lv := float(OS.get_environment("SF_LEVEL")) if OS.get_environment("SF_LEVEL") != "" else 0.55
	for remix in [0, 1]:
		var wins := 0; var ticks := 0; var lost := 0; var p1_ko := 0; var burns := 0; var p3_ticks := 0
		for k in n:
			var s := Sim.new_match([k % 12, (k + 5) % 12], 5100 + k, 5)
			Sim.set_boss(s, Boss.KIND_IDOL)
			Sim.set_remix(s, remix)
			var b0 := CpuBot.new(0, 11 + k); b0.level = lv
			var b1 := CpuBot.new(1, 29 + k); b1.level = 0.9
			var t := 0
			var hp0: int = s.fighters[0][D.F_HP]
			var prev_hits := 0
			var res := ""
			while s.round_over == 0 and t < 60 * 60 * 6:
				var h := s.fighters[0][D.F_HP]
				Sim.step(s, PackedByteArray([b0.next_input(s), b1.next_input(s), 0, 0]))
				if s.fighters[0][D.F_HP] < h: lost += h - s.fighters[0][D.F_HP]
				var hb: int = s.boss[Boss.B_SUNHITS] if s.boss.size() > Boss.B_SUNHITS else 0
				if (hb & 1) and not (prev_hits & 1): burns += 1
				prev_hits = hb
				if Boss.phase3(s): p3_ticks += 1
				t += 1
			for z in 40: Sim.step(s, PackedByteArray([0, 0, 0, 0]))   # (the round's result settles)
			if s.winner >= 0: wins += 1
			if s.fighters[0][D.F_HP] <= 0: p1_ko += 1
			if k == 0: print("  sample: winner %d boss hp %d P1 hp %d ally hp %d" % [s.winner, s.boss[Boss.B_HP], s.fighters[0][D.F_HP], s.fighters[1][D.F_HP]])
			ticks += t
		print("remix=%d: won %d/%d, %.1f min avg, P1 lost %d life a fight, P1 down at the end %d, Sunfall burns on P1 %d, phase-3 time %.0f s a fight" % [remix, wins, n, ticks / 3600.0 / n, lost / n, p1_ko, burns, p3_ticks / 60.0 / n])
	quit()
