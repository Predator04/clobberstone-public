extends SceneTree
## A slow spell after the 3D buffers are rebuilt: left alone, does it pass, and how soon? Bilinear upscaling only.
## Changes the 3D scale every 2 s (as tests/gpu_timeline.gd's "wobble" does) until a change comes up slow for a
## whole second, then touches nothing and logs the graphics card's time every half second for WATCH seconds.
## Also logs, for every change, the time in each of the first eight tenths of a second (the ordinary settling).
## usage: GFX_LEVEL=1 PERF_GUARD_ON=0 godot --path . --resolution 1920x1080 --script res://tests/scale_stick.gd -- <report.txt> [stage] [max changes] [watch seconds]
var out := []
var vp: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://scale_stick.txt"
	var st := int(a[1]) if a.size() > 1 else 2
	var max_changes := int(a[2]) if a.size() > 2 else 150
	var watch := float(a[3]) if a.size() > 3 else 40.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2"])
	change_scene_to_file("res://view/main.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 10000: await process_frame
	var base := await _slice(1.0)
	_log("Scale stick probe: %s, %s, stage %s, window %s, base %.2f ms" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_method(), Stage.STAGES[st][0], str(DisplayServer.window_get_size()), base])
	const SIZES := [1.0, 0.95, 0.9, 0.85, 0.8, 0.75, 0.85, 0.95]
	var settle := []   # per tenth of a second after a change: [sum of (time / base), count]
	for k in 8: settle.append([0.0, 0])
	var found := 0
	for i in max_changes:
		var s: float = SIZES[(i + 1) % SIZES.size()]
		root.scaling_3d_scale = s
		var tenths := []
		for k in 8: tenths.append(await _slice(0.1))
		var expect := base * maxf(s * s, 0.5)
		var slow: bool = tenths[5] > expect * 2.0 and tenths[6] > expect * 2.0 and tenths[7] > expect * 2.0
		if not slow:
			for k in 8:
				settle[k][0] += tenths[k] / expect
				settle[k][1] += 1
			await _slice(1.1)
			continue
		found += 1
		var line := "  change %d to %d%%: slow (first 0.8 s: %s); left alone:" % [i + 1, roundi(s * 100.0), " ".join(tenths.map(func(x): return "%.1f" % x))]
		var cleared_at := -1.0
		var w0 := Time.get_ticks_msec()
		while (Time.get_ticks_msec() - w0) / 1000.0 < watch:
			var g := await _slice(0.5)
			line += " %.1f" % g
			if g < expect * 1.5 and cleared_at < 0.0: cleared_at = (Time.get_ticks_msec() - w0) / 1000.0
		_log(line)
		_log("     -> %s" % ("back to normal by itself after %.1f s" % cleared_at if cleared_at >= 0.0 else "still slow after %.0f s with nothing touched" % watch))
		if found >= 3: break
	var sl := "  ordinary settling after a change (time / expected, mean of %d changes), by tenth of a second:" % int(settle[0][1])
	for k in 8: sl += " %.2f" % (float(settle[k][0]) / maxi(int(settle[k][1]), 1))
	_log(sl)
	_log("---- %d slow spells caught" % found)
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _slice(secs: float) -> float:
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < int(secs * 1e6):
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
	return gpu / maxi(n, 1)

func _log(s: String) -> void:
	out.append(s)
	print(s)
