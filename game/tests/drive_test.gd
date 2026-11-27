extends SceneTree
## Every roster fighter's Power Drive fires its own number of shots ("drive" count, default bolts 3 /
## rocks 2), and a match where everyone fires their drive stays deterministic.
## usage: godot --headless -s tests/drive_test.gd
func _init():
	FighterDB.ensure_loaded()
	var ok := true
	for i in FighterDB.defs.size():
		var def: Dictionary = FighterDB.defs[i]
		var dr: Dictionary = def["drive"]
		var want: int = dr.get("count", 3 if dr["kind"] == "bolts" else 2)
		var sums := []
		for run in 2:
			var s := Sim.new_match([i, (i + 1) % FighterDB.defs.size()], 5)
			var f: PackedInt32Array = s.fighters[0]
			s.fighters[1][D.F_X] = f[D.F_X] + 4000
			var before := _shots(s)
			Sim._fire_drive(s, 0, f, def)
			var got := _shots(s) - before
			if run == 0:
				var good := got == want
				print("%-11s %s x%d  fired %d  %s" % [def["id"], dr["kind"], want, got, "OK" if good else "FAIL"])
				if not good: ok = false
			for t in 240: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
			sums.append(s.checksum())
		if sums[0] != sums[1]: ok = false; print("FAIL not deterministic: ", def["id"])
	print("DRIVES OK" if ok else "DRIVES FAIL")
	quit(0 if ok else 1)

func _shots(s: SimState) -> int:
	var n := 0
	for it in s.items:
		if it[D.I_STATE] != D.IS_FLYING: continue
		if it[D.I_KIND] == Sim.IK_BOLT or (it[D.I_KIND] == Sim.IK_BOMB and it[D.I_USES] == Sim.DRIVE_ROCK): n += 1
	return n
