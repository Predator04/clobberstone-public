extends SceneTree
## CPU strength check: P1 bot at level A vs P2 bot at level B, N fights, mirrored characters.
## usage: AI_A=0.85 AI_B=0.35 AI_N=10 godot --headless -s tests/ai_eval.gd
func _init():
	FighterDB.ensure_loaded()
	var la := float(OS.get_environment("AI_A")) if OS.get_environment("AI_A") != "" else 0.85
	var lb := float(OS.get_environment("AI_B")) if OS.get_environment("AI_B") != "" else 0.35
	var n := int(OS.get_environment("AI_N")) if OS.get_environment("AI_N") != "" else 10
	var stage := int(OS.get_environment("AI_STAGE")) if OS.get_environment("AI_STAGE") != "" else 0
	var wins := [0, 0]
	var draws := 0
	var total_t := 0
	for k in n:
		var chars := [k % 2, (k + 1) % 2]
		var s := Sim.new_match(chars, 1000 + k, stage)
		var a := CpuBot.new(0, 7 + k); a.level = la
		var b := CpuBot.new(1, 9 + k); b.level = lb
		var t := 0
		while s.round_no == 0 and t < 20000:
			var inp := PackedByteArray([a.next_input(s), b.next_input(s), 0, 0])
			Sim.step(s, inp)
			t += 1
		total_t += t
		if s.wins[0] > 0: wins[0] += 1
		elif s.wins[1] > 0: wins[1] += 1
		else: draws += 1
	print("AI level %.2f vs %.2f: wins %d - %d, draws %d, avg fight %.1f s" % [la, lb, wins[0], wins[1], draws, total_t / 60.0 / n])
	quit()
