extends SceneTree
## AUTO RESOLUTION end to end (view/perf_guard.gd), in a window: a demo fight, the guard told three slow seconds with a
## busy graphics card, and the window's 3D scale checked; then told there is room again until it is back at full.
## (tests/perf_guard_test.gd checks the decisions; this checks they reach the screen.)
## usage: PERF_GUARD_ON=1 godot --path . --script res://tests/perf_guard_live.gd
func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var vp_rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	GameConfig.load_settings()
	GameConfig.auto_res = true
	GameConfig.args = PackedStringArray(["--demo", "--stage=1"])
	change_scene_to_file("res://view/main.tscn")
	var until := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < until: await process_frame
	var guard: PerfGuard = null
	for c in current_scene.get_children():
		if c is PerfGuard: guard = c
	var ok := guard != null
	print("guard found: ", guard != null, "   3D scale now ", root.scaling_3d_scale)
	if guard != null:
		var g0 := await _gpu(vp_rid)
		for i in 3: guard.step(38.0, 24.0)
		await process_frame
		var low := root.scaling_3d_scale
		var g1 := await _gpu(vp_rid)
		print("after three slow seconds: 3D at %d%%, upscaler %d (1 = FSR); graphics card %.2f ms -> %.2f ms a frame" % [roundi(low * 100.0), root.scaling_3d_mode, g0, g1])
		# (the upscaler is the one the game started with: switching it on a live viewport brings on a slow spell, Gfx.upscaler_boot)
		ok = ok and low < 0.8 and low >= 0.5 and root.scaling_3d_mode == Gfx.upscaler_boot and g1 < g0
		for i in 40: guard.step(60.0, 2.0)
		await process_frame
		print("after room again: 3D at %d%%, upscaler %d" % [roundi(root.scaling_3d_scale * 100.0), root.scaling_3d_mode])
		ok = ok and is_equal_approx(root.scaling_3d_scale, 1.0)
	Gfx.res_scale = 1.0
	GameConfig.args = PackedStringArray()
	print("PERF GUARD LIVE: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)

func _gpu(vp: RID) -> float:
	var n := 0
	var g := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 700:
		await process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
	return g / maxi(n, 1)
