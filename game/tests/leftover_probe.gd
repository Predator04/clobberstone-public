extends SceneTree
## What is still being drawn after the menu hands over to a fight (run in a window, vsync off): the frame time and
## graphics-card time of a demo fight started (a) straight away and (b) after the menu has been up, with every
## viewport in the tree and the root's children listed. Written to find why tests/frame_bench.gd's fights were slow.
## usage: godot --path . --script res://tests/leftover_probe.gd -- [menu seconds, default 3] [gfx level, default 1]
var vp_rid: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var menu_secs := float(a[0]) if a.size() > 0 else 3.0
	var q := int(a[1]) if a.size() > 1 else 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	GameConfig.load_settings()
	GameConfig.gfx = q
	Gfx.apply_viewport(root)
	print("window ", DisplayServer.window_get_size(), "  gfx ", Gfx.NAMES[q], "  vsync ", DisplayServer.window_get_vsync_mode(), "  max_fps ", Engine.max_fps)
	if menu_secs > 0.0:
		change_scene_to_file("res://view/menu.tscn")
		await _wait(menu_secs)
		await _report("menu")
	if a.size() > 2:   # a third argument: switch to this graphics level now, with the menu up (as Options does)
		GameConfig.gfx = int(a[2])
		Gfx.apply_viewport(root)
		print("switched to ", Gfx.NAMES[int(a[2])])
		if a.size() > 3:
			await _wait(float(a[3]))
			await _report("menu after the switch")
	GameConfig.args = PackedStringArray(["--demo", "--stage=1", "--p1=2", "--p2=3"])
	change_scene_to_file("res://view/main.tscn")
	await _wait(8.0)
	await _report("fight")
	print("vsync now ", DisplayServer.window_get_vsync_mode(), "  max_fps ", Engine.max_fps, "  time_scale ", Engine.time_scale, "  physics ticks ", Engine.physics_ticks_per_second)
	GameConfig.args = PackedStringArray()
	quit()

func _wait(secs: float) -> void:
	var until := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until: await process_frame

func _report(what: String) -> void:
	var n := 0
	var gpu := 0.0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 2000000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		n += 1
	print("---- %s: %.2f ms a frame (%.0f fps), graphics card %.2f ms, draws %d, tris %dk, vram %d MB, nodes %d" % [what,
		2000.0 / n, n / 2.0, gpu / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	print("  root: 3D scale %.2f mode %d, msaa %d, aa %d, size %s" % [root.scaling_3d_scale, root.scaling_3d_mode, root.msaa_3d, root.screen_space_aa, str(root.size)])
	for c in root.get_children(): print("  root child: ", c.name, " (", c.get_class(), ")  nodes under it: ", _count(c))
	for v in root.find_children("*", "SubViewport", true, false):
		var sv := v as SubViewport
		print("  viewport ", sv.get_path(), "  size ", sv.size, "  update ", sv.render_target_update_mode, "  msaa ", sv.msaa_3d, "  own world ", sv.own_world_3d)

func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children(true): k += _count(c)
	return k
