extends SceneTree
## A picture of the off-screen fighter badges (view/stone_arrows.gd): a 4-CPU demo fight in which two fighters are put
## far outside what the camera can show (one high in the air, one out past the edge), held there for a moment, and
## the screen saved. Run in a window.
## usage: godot --path . --resolution 1600x900 --script res://tests/offscreen_shot.gd -- <out.png> [stage, default 0]
func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out := a[0] if a.size() > 0 else "user://offscreen.png"
	var st := int(a[1]) if a.size() > 1 else 0
	GameConfig.load_settings()
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=0"])
	change_scene_to_file("res://view/main.tscn")
	var until := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < until: await process_frame
	var m: Node = current_scene
	var marks := 0
	for i in 40:   # hold two of them out of sight for 40 ticks (the camera gives up following past its limit)
		var s: SimState = m.state
		var f1: PackedInt32Array = s.fighters[1]
		f1[D.F_Y] = 30000; f1[D.F_VY] = 0; f1[D.F_GROUNDED] = 0; f1[D.F_STATE] = D.S_AIR
		var f3: PackedInt32Array = s.fighters[3]
		f3[D.F_X] = 60000; f3[D.F_Z] = 20000; f3[D.F_Y] = 3000; f3[D.F_VY] = 0; f3[D.F_GROUNDED] = 0; f3[D.F_STATE] = D.S_AIR
		await physics_frame
		for c in m.get_children():
			if c is StoneArrows: marks = maxi(marks, (c as StoneArrows)._marks.size())
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("OFFSCREEN SHOT: %d badges shown -> %s" % [marks, out])
	GameConfig.args = PackedStringArray()
	quit()
