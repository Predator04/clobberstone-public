extends SceneTree
## Where does the damage come from? CPU vs CPU, A vs B, N fights: damage dealt by move name, per side.
## usage: PA=tempo PB=dozer [PN=10] [PL=0.7] godot --headless -s tests/dmg_probe.gd
func _init() -> void:
	FighterDB.ensure_loaded()
	var A := OS.get_environment("PA"); var B := OS.get_environment("PB")
	var n := int(OS.get_environment("PN")) if OS.get_environment("PN") != "" else 10
	var lv := float(OS.get_environment("PL")) if OS.get_environment("PL") != "" else 0.7
	var ia := -1; var ib := -1
	for i in FighterDB.defs.size():
		if FighterDB.defs[i]["id"] == A: ia = i
		if FighterDB.defs[i]["id"] == B: ib = i
	var dmg := [{}, {}]
	var wins := [0, 0]
	var swings := [{}, {}]
	for k in n:
		var chars := [ia, ib]
		var s := Sim.new_match(chars, 7000 + k, [0, 1, 2, 3, 5, 6][k % 6])
		var bots := [CpuBot.new(0, 11 + k), CpuBot.new(1, 23 + k)]
		bots[0].level = lv; bots[1].level = lv
		var t := 0
		var prev_move := [-1, -1]
		while s.round_no == 0 and t < 30000:
			var hp := [s.fighters[0][D.F_HP], s.fighters[1][D.F_HP]]
			var mv := ["", ""]
			for p in 2:
				var f: PackedInt32Array = s.fighters[p]
				if f[D.F_STATE] == D.S_ATTACK and f[D.F_MOVE] >= 0: mv[p] = Sim._move_def(f)["name"]
				elif f[D.F_STATE] == D.S_GRABBING: mv[p] = "grab/throw"
				else: mv[p] = "other:%d" % f[D.F_STATE]
			Sim.step(s, PackedByteArray([bots[0].next_input(s), bots[1].next_input(s), 0, 0]))
			for p in 2:
				var f2: PackedInt32Array = s.fighters[p]
				if f2[D.F_STATE] == D.S_ATTACK and f2[D.F_MOVE] != prev_move[p] and f2[D.F_MOVE] >= 0:
					var nm: String = Sim._move_def(f2)["name"]
					swings[p][nm] = swings[p].get(nm, 0) + 1
				prev_move[p] = f2[D.F_MOVE] if f2[D.F_STATE] == D.S_ATTACK else -1
			for p in 2:
				var lost: int = hp[p] - s.fighters[p][D.F_HP]
				if lost > 0:
					var key: String = mv[1 - p]
					dmg[1 - p][key] = dmg[1 - p].get(key, 0) + lost
			t += 1
		if s.wins[0] > 0: wins[0] += 1
		elif s.wins[1] > 0: wins[1] += 1
	print("%s %d - %d %s (level %.2f)" % [A, wins[0], wins[1], B, lv])
	for p in 2:
		var tot := 0
		for k2 in dmg[p]: tot += dmg[p][k2]
		var keys: Array = dmg[p].keys()
		keys.sort_custom(func(x, y): return dmg[p][x] > dmg[p][y])
		var line := "  %s dealt %d:" % [[A, B][p], tot]
		for k3 in keys.slice(0, 8): line += " %s %d%%" % [k3, 100 * dmg[p][k3] / maxi(tot, 1)]
		print(line)
		var sk: Array = swings[p].keys()
		sk.sort_custom(func(x, y): return swings[p][x] > swings[p][y])
		var sl := "    swings:"
		for k4 in sk.slice(0, 10): sl += " %s %d" % [k4, swings[p][k4]]
		print(sl)
	quit()
