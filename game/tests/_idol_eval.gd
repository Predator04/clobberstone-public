extends SceneTree
## Balance check: two CPUs against the Sun Idol at three levels (won / avg fight length).
func _init():
	FighterDB.ensure_loaded()
	for lv in [0.35, 0.6, 0.85]:
		var wins := 0; var tot := 0; var hp_left := 0
		for k in 4:
			var s := Sim.new_match([k % 2, (k + 1) % 2, -1, -1], 500 + k, 5)
			Sim.set_rules(s, 180, 2, 1, 0)
			Sim.set_boss(s, Boss.KIND_IDOL)
			var a := CpuBot.new(0, 3 + k); a.level = lv
			var b := CpuBot.new(1, 5 + k); b.level = lv
			var t := 0
			while s.round_over == 0 and t < 60 * 300:
				Sim.step(s, PackedByteArray([a.next_input(s), b.next_input(s), 0, 0])); t += 1
			if s.winner >= 0: wins += 1
			tot += t; hp_left += s.boss[Boss.B_HP]
		print("CPU %.2f x2 vs Idol: won %d/4, avg %.0f s, idol hp left avg %d" % [lv, wins, tot / 240.0, hp_left / 4])
	quit()
