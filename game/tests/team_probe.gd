extends SceneTree
## Two CPUs as a team (seats 1 and 2, Sim.set_team_pairs) against two others: how often the first pair wins, how
## long the fights run and how they end. For tuning co-op (Arcade, Adventure) without two people to hand.
## usage: [TP_N=12] [TP_A=0.7] [TP_B=0.5] [TP_TIME=120] godot --headless --path . --script res://tests/team_probe.gd
func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("TP_N")) if OS.get_environment("TP_N") != "" else 12
	var la := float(OS.get_environment("TP_A")) if OS.get_environment("TP_A") != "" else 0.7
	var lb := float(OS.get_environment("TP_B")) if OS.get_environment("TP_B") != "" else 0.5
	var secs := int(OS.get_environment("TP_TIME")) if OS.get_environment("TP_TIME") != "" else 120
	var nf := FighterDB.defs.size()
	var wins_a := 0; var wins_b := 0; var draws := 0
	var ticks := 0; var timeouts := 0; var rescues := 0; var kos := 0
	for k in n:
		var chars := [(k * 5) % nf, (k * 5 + 3) % nf, (k * 5 + 6) % nf, (k * 5 + 9) % nf]
		var s := Sim.new_match(chars, 7000 + k, [0, 1, 2, 3, 5, 6][k % 6])
		Sim.set_rules(s, secs, 2, 1, 0, Sim.ITEM_MASK_ALL)
		Sim.set_team_pairs(s)
		var bots := []
		for p in 4:
			var b := CpuBot.new(p, 100 + k * 7 + p)
			b.level = la if p < 2 else lb
			bots.append(b)
		var was_help := [false, false, false, false]
		var t := 0
		while s.round_no == 0 and t < 40000:
			Sim.step(s, PackedByteArray([bots[0].next_input(s), bots[1].next_input(s), bots[2].next_input(s), bots[3].next_input(s)]))
			t += 1
			for p in 4:
				var help: bool = s.fighters[p][D.F_STATE] == D.S_HELP
				if was_help[p] and not help and s.fighters[p][D.F_HP] > 0: rescues += 1
				was_help[p] = help
		ticks += t
		if secs > 0 and t >= secs * 60: timeouts += 1
		kos += s.stat_kos[0] + s.stat_kos[1] + s.stat_kos[2] + s.stat_kos[3]
		if s.wins[0] + s.wins[1] > 0: wins_a += 1
		elif s.wins[2] + s.wins[3] > 0: wins_b += 1
		else: draws += 1
	print("TEAM PROBE: pair A (level %.2f) won %d, pair B (level %.2f) won %d, neither %d of %d   avg fight %.0f s   reached the time limit %d   rescues %d   KOs %d" % [
		la, wins_a, lb, wins_b, draws, n, ticks / 60.0 / n, timeouts, rescues, kos])
	quit()
