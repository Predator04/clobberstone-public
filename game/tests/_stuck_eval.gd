extends SceneTree
## How long CPUs spend walking into things without moving (the longest streak and the total), per stage.
func _init():
	FighterDB.ensure_loaded()
	var lim := int(OS.get_environment("LIMIT")) if OS.get_environment("LIMIT") != "" else 10
	var tot_all := 0
	var worst_all := 0
	for st in Stage.STAGES.size():
		var worst := 0
		var tot := 0
		for k in 2:
			var s := Sim.new_match([k % 2, (k + 1) % 2, k % 2, (k + 1) % 2], 300 + st * 7 + k, st)
			Sim.set_rules(s, 0, 2, 1, 0)
			var bots := []
			for p in 4:
				var b := CpuBot.new(p, st * 31 + k * 5 + p); b.level = [0.35, 0.6, 0.85, 0.6][p]; b.stuck_limit = lim; bots.append(b)
			var streak := [0, 0, 0, 0]
			var lx := [0, 0, 0, 0]
			var lz := [0, 0, 0, 0]
			for t in 5400:
				var inp := PackedByteArray([0, 0, 0, 0])
				for p in 4: inp[p] = bots[p].next_input(s)
				Sim.step(s, inp)
				for p in 4:
					var f: PackedInt32Array = s.fighters[p]
					var dirs: int = inp[p] & 15
					var mv: int = (f[D.F_X] - lx[p]) * (f[D.F_X] - lx[p]) + (f[D.F_Z] - lz[p]) * (f[D.F_Z] - lz[p])
					lx[p] = f[D.F_X]; lz[p] = f[D.F_Z]
					if s.round_over == 0 and f[D.F_ACTIVE] == 1 and f[D.F_GROUNDED] == 1 and dirs != 0 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN] and mv < 144:
						streak[p] += 1; tot += 1
						worst = maxi(worst, streak[p])
						if streak[p] == 120: print("  st%d k%d t%d P%d pos(%d,%d,%d) in=%d unstick=%d tries=%d face=%d" % [st, k, t, p + 1, f[D.F_X], f[D.F_Y], f[D.F_Z], inp[p], bots[p].unstick, bots[p].unstick_tries, f[D.F_FACE]]); print("    state%d frozen%d vx%d vz%d sf%d item%d" % [f[D.F_STATE], f[D.F_FROZEN], f[D.F_VX], f[D.F_VZ], f[D.F_SFRAME], f[D.F_ITEM]])
						if streak[p] == 120:
							for it in s.items:
								if it[D.I_STATE] != D.IS_NONE and absi(it[D.I_X] - f[D.F_X]) < 2000 and absi(it[D.I_Z] - f[D.F_Z]) < 2000: print("    item k%d st%d (%d,%d,%d) vy%d" % [it[D.I_KIND], it[D.I_STATE], it[D.I_X], it[D.I_Y], it[D.I_Z], it[D.I_VY]])
							for q in 4:
								var o: PackedInt32Array = s.fighters[q]
								if q != p and absi(o[D.F_X] - f[D.F_X]) < 2000 and absi(o[D.F_Z] - f[D.F_Z]) < 2000: print("    P%d (%d,%d,%d) st%d" % [q + 1, o[D.F_X], o[D.F_Y], o[D.F_Z], o[D.F_STATE]])
					else: streak[p] = 0
		print("stage %d %s: longest stuck streak %d ticks, total %d" % [st, Stage.STAGES[st], worst, tot])
		tot_all += tot; worst_all = maxi(worst_all, worst)
	print("ALL: longest %d, total %d" % [worst_all, tot_all])
	quit()
