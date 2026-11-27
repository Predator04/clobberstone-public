extends SceneTree
## Do stones matter in a 4-player free-for-all? 4 CPUs (SP_LEVEL, default 0.5), SP_N matches across stages: per match, how
## many Clobber Mode transformations happen, what share of all damage is dealt while transformed, ticks a stone sits
## free on the floor, and the match length. Headless: godot --headless --path . --script res://tests/stone_probe.gd
func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("SP_N")) if OS.get_environment("SP_N") != "" else 12
	var lv := float(OS.get_environment("SP_LEVEL")) if OS.get_environment("SP_LEVEL") != "" else 0.5
	var nchars: int = FighterDB.defs.size()
	var np := int(OS.get_environment("SP_P")) if OS.get_environment("SP_P") != "" else 4
	var tot_tf := 0; var tot_dmg := 0; var tot_pc_dmg := 0; var tot_free := 0; var tot_t := 0; var tot_pickups := 0
	for k in n:
		var chars := [k % nchars, (k + 3) % nchars, (k + 6) % nchars, (k + 9) % nchars].slice(0, np)
		var s := Sim.new_match(chars, 9100 + k, [0, 1, 2, 3, 5, 6][k % 6])
		var bots := []
		for p in np:
			var b := CpuBot.new(p, 31 + k * 7 + p)
			b.level = lv
			bots.append(b)
		var t := 0
		var tf := 0; var dmg := 0; var pc_dmg := 0; var free := 0; var pickups := 0
		var prev_pc := [0, 0, 0, 0]; var prev_st := [0, 0, 0, 0]
		while s.round_no == 0 and t < 36000:
			var hp := []
			var pc_now := []
			for p in np:
				hp.append(s.fighters[p][D.F_HP])
				pc_now.append(s.fighters[p][D.F_PC] > 0)
			var inp := PackedByteArray()
			for p in np: inp.append(bots[p].next_input(s))
			for p in range(np, 4): inp.append(0)
			Sim.step(s, inp)
			for p in np:
				var f: PackedInt32Array = s.fighters[p]
				var lost: int = hp[p] - f[D.F_HP]
				if lost > 0:
					dmg += lost
					var a: int = f[D.F_LASTHITBY]
					if a >= 0 and a < np and pc_now[a]: pc_dmg += lost
				if f[D.F_PC] > 0 and prev_pc[p] == 0: tf += 1
				prev_pc[p] = f[D.F_PC]
				var bits := 0
				var st: int = f[D.F_STONES]
				while st: bits += st & 1; st >>= 1
				if bits > prev_st[p]: pickups += bits - prev_st[p]
				prev_st[p] = bits
			for g in s.stones:
				if g[D.G_STATE] == D.GS_FREE: free += 1
			t += 1
		print("match %d stage %d: %.1f min, transforms %d, stone pickups %d, dmg while transformed %d%%, stones free %.0f%% of time" % [k, s.stage_id, t / 3600.0, tf, pickups, 100 * pc_dmg / maxi(dmg, 1), 100.0 * free / maxf(t * 3.0, 1.0)])
		tot_tf += tf; tot_dmg += dmg; tot_pc_dmg += pc_dmg; tot_free += free; tot_t += t; tot_pickups += pickups
	print("AVG over %d (level %.2f): %.1f min, %.1f transforms, %.1f pickups, %d%% dmg transformed, stones free %.0f%%" % [n, lv, tot_t / 3600.0 / n, float(tot_tf) / n, float(tot_pickups) / n, 100 * tot_pc_dmg / maxi(tot_dmg, 1), 100.0 * tot_free / maxf(tot_t * 3.0, 1.0)])
	quit()
