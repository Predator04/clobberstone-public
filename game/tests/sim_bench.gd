extends SceneTree
## Sim speed bench (headless): us per Sim.step for 4 fighters on every stage in several modes, SimState.clone()
## and checksum() cost (clone into a pooled snapshot, as NetSession does), and the worst online rollback: a restore clone + (MAX_ROLLBACK + 1) x (step + clone),
## taken over the slowest run of consecutive ticks seen. Each case runs `reps` times (default 3): a tick's time is
## its fastest rep (the work is the same every rep; a shared machine only adds time); clone / checksum: the median.
##   godot --headless -s tests/sim_bench.gd [-- modes=normal,items reps=3 ticks=1800]

const SC := preload("res://tests/sim_scenarios.gd")
const WARM := 600
const ROLLBACK := 20   # NetSession.MAX_ROLLBACK
const BUDGET_US := 16667.0
const LOW_END := 3.0

func _init():
	var modes := ["normal", "clobber", "items", "party1", "party2", "party3"]
	var reps := 3
	var ticks := 1800
	for a in OS.get_cmdline_user_args():
		if a.begins_with("modes="): modes = Array(a.substr(6).split(","))
		elif a.begins_with("reps="): reps = int(a.substr(5))
		elif a.begins_with("ticks="): ticks = int(a.substr(6))
	print("%-10s %5s %8s %8s %8s %8s %10s" % ["mode", "stage", "step", "stepmax", "clone", "chksum", "rb_worst"])
	var worst_rb := 0.0
	var worst_name := ""
	var tot := {}
	for mode in modes:
		var mode_step := []
		for stage in Stage.STAGES.size():
			var r_per := []
			var r_clone := []
			var r_sum := []
			for rep in reps:
				var res := _run(stage, mode, ticks)
				r_per.append(res[0]); r_clone.append(res[1]); r_sum.append(res[2])
			# the runs are deterministic (the same work every rep) and other processes on this machine only ever add
			# time, so each tick's fastest rep is its cost
			var per := PackedInt32Array()
			per.resize(ticks)
			var col := []
			col.resize(reps)
			var tot_us := 0
			var mx := 0
			for i in ticks:
				for r in reps: col[r] = r_per[r][i]
				per[i] = int(col.min())
				tot_us += per[i]
				mx = maxi(mx, per[i])
			var st := tot_us / float(ticks)
			# slowest run of ROLLBACK + 1 consecutive steps, plus a clone for each and the restore
			var win := 0
			for i in ROLLBACK + 1: win += per[i]
			var best := win
			for i in range(ROLLBACK + 1, ticks):
				win += per[i] - per[i - ROLLBACK - 1]
				best = maxi(best, win)
			var rb := best + (ROLLBACK + 2) * _med(r_clone)
			mode_step.append(st)
			print("%-10s %5d %8.1f %8d %8.1f %8.1f %10.0f" % [mode, stage, st, mx, _med(r_clone), _med(r_sum), rb])
			if rb > worst_rb:
				worst_rb = rb
				worst_name = "%s stage %d" % [mode, stage]
			for k in [["step", st], ["clone", _med(r_clone)], ["sum", _med(r_sum)]]:
				tot[k[0]] = tot.get(k[0], 0.0) + k[1]
		var avg := 0.0
		for v in mode_step: avg += v
		print("%-10s   avg %8.1f" % [mode, avg / mode_step.size()])
	var n := float(modes.size() * Stage.STAGES.size())
	print("MEAN step %.1f us  clone %.1f us  checksum %.1f us" % [tot["step"] / n, tot["clone"] / n, tot["sum"] / n])
	print("WORST rollback (%d resims + clones): %.2f ms here, ~%.2f ms on a %.0fx slower CPU (budget %.1f ms) [%s]" % [ROLLBACK, worst_rb / 1000.0, worst_rb * LOW_END / 1000.0, LOW_END, BUDGET_US / 1000.0, worst_name])
	quit()

func _med(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2]

## [per-tick step us, clone us, checksum us]
func _run(stage: int, mode: String, ticks: int) -> Array:
	var s: SimState = SC.make(stage, mode)
	var drv = SC.Driver.new(7 + stage * 101 + SC.MODES.find(mode))
	for i in WARM: Sim.step(s, drv.next())
	var per := PackedInt32Array()
	per.resize(ticks)
	var cl := []
	var ring := []   # snapshots written over once they're ROLLBACK + 8 ticks old, as NetSession's pool does
	ring.resize(ROLLBACK + 8)
	for i in ticks:
		var inp: PackedByteArray = drv.next()
		var t0 := Time.get_ticks_usec()
		Sim.step(s, inp)
		var t1 := Time.get_ticks_usec()
		ring[i % ring.size()] = s.clone(ring[i % ring.size()])
		per[i] = t1 - t0
		cl.append(Time.get_ticks_usec() - t1)
	var t0 := Time.get_ticks_usec()
	for i in 300: s.checksum()
	var sum_us := (Time.get_ticks_usec() - t0) / 300.0
	cl.sort()
	var cm := 0.0
	for v in cl.slice(0, cl.size() * 9 / 10): cm += v   # (the slowest 10% are mostly other processes)
	return [per, cm / (cl.size() * 9 / 10), sum_us]
