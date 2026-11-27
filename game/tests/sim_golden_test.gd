extends SceneTree
## Golden checksums: every stage x every mode in tests/sim_scenarios.gd, run for TICKS ticks from a fixed seed
## with a fixed input script, must give exactly the checksums recorded from the original (pre-optimisation)
## sim in tests/sim_golden.json. Guards sim speed work against any change in results (NET_PROTOCOL).
## Every CLONE_EVERY ticks the run continues from a clone (clone() must copy everything), and the clone's
## checksum must equal the original's.
## GOLDEN_RECORD=1 rewrites the file (only from a known-good sim!).

const SC := preload("res://tests/sim_scenarios.gd")
const FILE := "res://tests/sim_golden.json"
const TICKS := 3600
const MARK_EVERY := 300
const CLONE_EVERY := 450

func _init():
	var t0 := Time.get_ticks_msec()
	var got := {}
	var ok := true
	for stage in Stage.STAGES.size():
		for mode in SC.MODES:
			var s: SimState = SC.make(stage, mode)
			var drv = SC.Driver.new(7 + stage * 101 + SC.MODES.find(mode))
			var marks := []
			for i in TICKS:
				Sim.step(s, drv.next())
				if (i + 1) % CLONE_EVERY == 0:
					var c := s.clone()
					if c.checksum() != s.checksum():
						print("FAIL clone checksum %s/%s at %d" % [stage, mode, i + 1])
						ok = false
					s = c
				if (i + 1) % MARK_EVERY == 0: marks.append(s.checksum())
			got["%d/%s" % [stage, mode]] = marks
	if OS.get_environment("GOLDEN_RECORD") == "1":
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(JSON.stringify(got, "\t"))
		f.close()
		print("golden: recorded %d runs in %.1f s" % [got.size(), (Time.get_ticks_msec() - t0) / 1000.0])
		quit(0)
		return
	var want = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if typeof(want) != TYPE_DICTIONARY:
		print("FAIL golden: no %s (run with GOLDEN_RECORD=1 on the original sim)" % FILE)
		quit(1)
		return
	var bad := 0
	for k in got:
		var w: Array = want.get(k, [])
		var g: Array = got[k]
		var same := w.size() == g.size()
		if same:
			for j in g.size():
				if int(w[j]) != g[j]:
					same = false
					print("FAIL golden %s: first mismatch at tick %d" % [k, (j + 1) * MARK_EVERY])
					break
		else:
			print("FAIL golden %s: missing / wrong length" % k)
		if not same: bad += 1
	if want.size() != got.size(): bad += 1
	ok = ok and bad == 0
	print("golden: %d runs, %d mismatches, %.1f s -> %s" % [got.size(), bad, (Time.get_ticks_msec() - t0) / 1000.0, "ALL PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
