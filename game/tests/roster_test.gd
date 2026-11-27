extends SceneTree
## Roster plumbing: the roster file loads, ids are unique, and a match with any 4 fighters from the
## roster runs deterministically. Try a big roster with ROSTER_TEST=12 (renamed copies).
## usage: [ROSTER_TEST=N] godot --headless -s tests/roster_test.gd
func _init():
	FighterDB.ensure_loaded()
	var ok := true
	var n := FighterDB.defs.size()
	var paths := FighterDB.roster_paths()
	print("roster: %d fighters (%d files)  signature %d" % [n, paths.size(), FighterDB.signature])
	if n < 2 or FighterDB.signature == 0: ok = false; print("FAIL roster too small / no signature")
	for i in n:
		var d: Dictionary = FighterDB.defs[i]
		if FighterDB.by_id.get(d["id"], -1) != i: ok = false; print("FAIL by_id for ", d["id"])
		if FighterDB.pc_names(d).size() != 3: ok = false; print("FAIL pc_names ", d["id"])
		for mv in ["p1", "p2", "p3", "sp1", "sp2", "drive", "throw"]:
			if not d["move_index"].has(mv): ok = false; print("FAIL %s lacks move %s" % [d["id"], mv])
	# every fighter in a match, twice from the same seed: identical checksums
	for start in range(0, n, 4):
		var chars := []
		for p in 4: chars.append((start + p) % n)
		var sums := []
		for run in 2:
			var s := Sim.new_match(chars, 77 + start, start % Stage.STAGES.size())
			var bots := []
			for p in 4: bots.append(CpuBot.new(p, start * 4 + p))
			for t in 2400:
				var inp := PackedByteArray([0, 0, 0, 0])
				for p in 4: inp[p] = bots[p].next_input(s)
				Sim.step(s, inp)
			sums.append(s.checksum())
		var same: bool = sums[0] == sums[1]
		print("match %s: deterministic %s" % [str(chars), same])
		if not same: ok = false
	print("ROSTER OK" if ok else "ROSTER FAIL")
	quit(0 if ok else 1)
