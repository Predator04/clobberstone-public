extends SceneTree
## Headless: 4 CPUs for 6000 ticks; counts how often they swing on poles.
func _init():
	FighterDB.roster_file = "res://tests/sim_roster.json"   # index 0 = fast set, 1 = heavy set
	FighterDB.ensure_loaded()
	var s := Sim.new_match([0, 1, 0, 1], 5)
	var bots := []
	for p in 4: bots.append(CpuBot.new(p, 99))
	var pole_ticks := 0
	var high_ticks := 0
	var mantles := 0
	var grabs := 0
	var prev := [0, 0, 0, 0]
	for i in 6000:
		var b := PackedByteArray([0, 0, 0, 0])
		for p in 4: b[p] = bots[p].next_input(s)
		Sim.step(s, b)
		for p in 4:
			var st: int = s.fighters[p][D.F_STATE]
			if st == D.S_POLE:
				pole_ticks += 1
				if prev[p] != D.S_POLE: grabs += 1
			if s.fighters[p][D.F_Y] >= 1000 and s.fighters[p][D.F_GROUNDED] == 1: high_ticks += 1
			if st == D.S_LAND and prev[p] == D.S_AIR and s.fighters[p][D.F_Y] > 0: mantles += 1
			prev[p] = st
	print("cpu poles: grabs=", grabs, " pole_ticks=", pole_ticks, " rounds_won=", s.wins)
	print("cpu platforms: ticks standing up high=", high_ticks, " (", high_ticks * 100 / (6000 * 4), "% of fighter time) landings up high=", mantles)
	quit()
