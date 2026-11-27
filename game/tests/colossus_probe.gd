extends SceneTree
## Is the Remix Colossus (Overdrive) harder than the plain one? P1 = a CPU stand-in at CO_LEVEL (0.55, a fair player),
## the ally at CO_ALLY (0.85, the Remix's level for it), Clocktower Square, CO_N fights each with remix off / on:
## win rate, minutes, P1 life lost, times P1 was down at the end.
## godot --headless --path . -s tests/colossus_probe.gd
func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("CO_N")) if OS.get_environment("CO_N") != "" else 8
	var lv := float(OS.get_environment("CO_LEVEL")) if OS.get_environment("CO_LEVEL") != "" else 0.55
	var al := float(OS.get_environment("CO_ALLY")) if OS.get_environment("CO_ALLY") != "" else 0.85
	for remix in [0, 1]:
		var wins := 0; var ticks := 0; var lost := 0; var p1_ko := 0
		for k in n:
			var s := Sim.new_match([k % 12, (k + 5) % 12], 5300 + k, 2)
			Sim.set_boss(s)
			Sim.set_remix(s, remix)
			var b0 := CpuBot.new(0, 11 + k); b0.level = lv
			var b1 := CpuBot.new(1, 29 + k); b1.level = al
			var t := 0
			while s.round_over == 0 and t < 60 * 60 * 6:
				var h := s.fighters[0][D.F_HP]
				Sim.step(s, PackedByteArray([b0.next_input(s), b1.next_input(s), 0, 0]))
				if s.fighters[0][D.F_HP] < h: lost += h - s.fighters[0][D.F_HP]
				t += 1
			for z in 40: Sim.step(s, PackedByteArray([0, 0, 0, 0]))   # (the round's result settles)
			if s.winner >= 0: wins += 1
			if s.fighters[0][D.F_HP] <= 0: p1_ko += 1
			ticks += t
		print("remix=%d: won %d/%d, %.1f min avg, P1 lost %d life a fight, P1 down at the end %d" % [remix, wins, n, ticks / 3600.0 / n, lost / n, p1_ko])
	quit()
