extends SceneTree
## Pictures of the SIDESTEP rule's two moves, to check how they look (run in a window): Training with the rule on,
## P1's roll to the right and hop back started by hand, the screen saved at a few ticks of each.
## usage: godot --path . --resolution 1600x900 --script res://tests/sidestep_shot.gd -- <out dir> [fighter, default 3]
func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var dir := a[0] if a.size() > 0 else "user://"
	var who := int(a[1]) if a.size() > 1 else 3
	GameConfig.load_settings()
	GameConfig.args = PackedStringArray(["--local", "--training", "--stage=2", "--p1=%d" % who, "--p2=6", "--mutators=%d" % Sim.MUT_SIDESTEP])
	change_scene_to_file("res://view/main.tscn")
	var until := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < until: await process_frame
	var m: Node = current_scene
	for move in [["dodge", D.IN_RIGHT], ["backstep", 0]]:
		var s: SimState = m.state
		var f: PackedInt32Array = s.fighters[0]
		f[D.F_DODGECD] = 0
		Sim._start_dodge(s, 0, f, int(move[1]))
		print("started ", move[0], ": state ", f[D.F_STATE], " move ", Sim._move_def(f)["name"] if f[D.F_STATE] == D.S_ATTACK else "-")
		for tick in [2, 6, 10, 14, 19]:
			var guard := 0
			while m.state.fighters[0][D.F_STATE] == D.S_ATTACK and m.state.fighters[0][D.F_SFRAME] < tick and guard < 200:
				await process_frame
				guard += 1
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%02d.png" % [dir, move[0], tick])
		until = Time.get_ticks_msec() + 1200
		while Time.get_ticks_msec() < until: await process_frame
	GameConfig.args = PackedStringArray()
	print("SIDESTEP SHOTS DONE")
	quit()
