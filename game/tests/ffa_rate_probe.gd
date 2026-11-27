extends SceneTree
## Arcade free-for-all win rate, on the sim alone (much faster and steadier than a whole tests/arcade_probe.gd run):
## P1 = a CPU stand-in at FR_LEVEL (0.55, a fair player) against three CPUs at each of FR_FOES (comma list, default
## the Normal Arcade's free-for-all levels), in Stage.STAGES id FR_STAGE (default each FFA's own: Clocktower,
## Galleon, Skyhook, Foundry), FR_N one-round fights each (an Arcade fight is one round). Prints P1's win rate.
## FR_HAZ=0: stage hazards off. FR_ARCADE=N: Arcade stage N's line-up for P1 = FR_P1. FR_SHY=N: the foes' CpuBot.shy_of P1 (percent, as the Arcade sets it).
## godot --headless --path . -s tests/ffa_rate_probe.gd      (FR_FOES=0.3,0.45,0.65,0.8 FR_STAGES=2,4,0,1 FR_N=40)
func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("FR_N")) if OS.get_environment("FR_N") != "" else 40
	var lv := float(OS.get_environment("FR_LEVEL")) if OS.get_environment("FR_LEVEL") != "" else 0.55
	var foes := (OS.get_environment("FR_FOES") if OS.get_environment("FR_FOES") != "" else "0.3,0.45,0.65,0.8").split(",")
	var stages := (OS.get_environment("FR_STAGES") if OS.get_environment("FR_STAGES") != "" else "2,4,0,1").split(",")
	var nd := FighterDB.defs.size()
	var arc := int(OS.get_environment("FR_ARCADE"))   # FR_ARCADE=N: arcade stage N's line-up (P1 = FR_P1, default 0)
	var p1 := int(OS.get_environment("FR_P1"))
	var shy := int(OS.get_environment("FR_SHY")) if OS.get_environment("FR_SHY") != "" else 0   # (CpuBot.shy_of P1, percent)
	for i in foes.size():
		var fl := float(foes[i])
		var st := int(stages[mini(i, stages.size() - 1)])
		var wins := 0
		var ticks := 0
		for k in n:
			var mine := k % nd
			var chars := [mine, (mine + 1 + k) % nd, (mine + 3 + k) % nd, (mine + 5 + k) % nd]
			if arc > 0:   # the Arcade's own line-up for that stage (main._arcade_fight_over / _other_fighter)
				chars = [p1]
				for p in range(1, 4): chars.append((p1 + 1 + absi(arc * 3 + p) % (nd - 1)) % nd)
			var s := Sim.new_match(chars, 7100 + k * 7 + i, st)
			Sim.set_rules(s, 180, 2, 0 if OS.get_environment("FR_HAZ") == "0" else 1, 0, Sim.ITEM_MASK_ALL)
			var bots := []
			for p in 4:
				var b := CpuBot.new(p, 31 * k + p + 100 * i)
				b.level = lv if p == 0 else fl
				if p > 0 and shy > 0: b.shy_of = {0: shy}
				bots.append(b)
			var t := 0
			while s.round_over == 0 and t < 60 * 60 * 5:
				var inp := PackedByteArray([0, 0, 0, 0])
				for p in 4: inp[p] = bots[p].next_input(s)
				Sim.step(s, inp)
				t += 1
			for z in 40: Sim.step(s, PackedByteArray([0, 0, 0, 0]))   # (the round's result settles)
			if s.winner == 0: wins += 1
			ticks += t
		print("shy %d stage %d foes %.2f: P1 won %d/%d (%.0f%%, ~%.1f tries), %.1f min a fight" % [shy, st, fl, wins, n, 100.0 * wins / n, float(n) / maxi(wins, 1), ticks / 3600.0 / n])
	if arc > 0: print("  line-up ", [p1] + range(1, 4).map(func(p): return FighterDB.defs[(p1 + 1 + absi(arc * 3 + p) % (nd - 1)) % nd]["id"]))
	quit()
