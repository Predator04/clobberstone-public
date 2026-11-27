extends SceneTree
## Video export check: a 10 s 4-CPU clip saved as a Theater entry, then ClipExport renders it (a second godot with
## --write-movie) and the .avi must come out with frames. Needs a display (xvfb) for the render.
## godot --path . --script res://tests/clip_export_test.gd   (CLIP_KEEP=1 keeps the clip in the Theater list)
func _init() -> void:
	FighterDB.ensure_loaded()
	var s := Sim.new_match([0, 3, 6, 9], 4321, 2)
	var start := s.clone()
	var bots := []
	for p in 4:
		var b := CpuBot.new(p, 70 + p); b.level = 0.6; bots.append(b)
	var lg := PackedByteArray()
	for t in 600:
		var inp := PackedByteArray()
		for p in 4: inp.append(bots[p].next_input(s))
		lg.append_array(inp)
		Sim.step(s, inp)
	var head := {"mode": "fight", "stage": 2, "fighters": [], "kinds": [], "winner": -1, "rounds": 1, "clip": true}
	for p in 4: (head["fighters"] as Array).append(str(FighterDB.defs[start.fighters[p][D.F_CHAR]]["id"]))
	var path := ReplayStore.save_match("", [{"start": start, "log": lg, "checks": {600: s.checksum()}}], head, false)
	var rp := ReplayStore.load_replay(path)
	print("clip saved ", path, " playable=", rp.get("ok", false), " offer=", ClipExport.offer(rp.get("info", {})))
	var out := ClipExport.clips_dir().path_join("clip_export_test.ogv")
	if FileAccess.file_exists(out): DirAccess.remove_absolute(out)
	var args := ClipExport.args_for(ProjectSettings.globalize_path(path), 2, out)
	print("running: ", OS.get_executable_path(), " ", " ".join(args))
	var outp := []
	var code := OS.execute(OS.get_executable_path(), args, outp, true)
	var sz := FileAccess.get_file_as_bytes(out).size() if FileAccess.file_exists(out) else 0
	print("exit ", code, "  video ", out, " bytes ", sz)
	if OS.get_environment("CLIP_KEEP") == "": ReplayStore.remove(path)
	print("CLIP EXPORT: %s" % ("PASS" if sz > 200000 else "FAIL"))
	quit()
