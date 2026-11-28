extends SceneTree
## Mesh level of detail: how many triangles a frame draws, and the graphics card's time, at several values of the
## viewport's mesh_lod_threshold (how many pixels of error a simpler version of a model may show before it is
## used; 1 is Godot's default). Changing it rebuilds nothing, so it is safe to sweep in one run. With a 4th argument
## it also saves a picture at each value (the fight frozen, HUD off) to look for visible differences.
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/lod_probe.gd -- <report.txt> [stages, e.g. 0,2,6] [picture folder]
var out := []
var vp: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://lod_probe.txt"
	var stages: Array = [0, 2, 6]
	if a.size() > 1: stages = Array(a[1].split(",")).map(func(x): return int(x))
	var shots := a[2] if a.size() > 2 else ""
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	_log("Mesh LOD probe: %s, %s, %s, window %s" % [RenderingServer.get_video_adapter_name(), Gfx.NAMES[Gfx.level()], RenderingServer.get_current_rendering_method(), str(DisplayServer.window_get_size())])
	const VALUES := [1.0, 2.0, 3.0, 4.0, 6.0, 8.0]
	var sums := {}
	for st in stages:
		paused = false
		GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2", "--no-hud"] if shots != "" else ["--demo", "--stage=%d" % st, "--items=2"])
		change_scene_to_file("res://view/main.tscn")
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 9000: await process_frame
		if shots != "": paused = true   # (a frozen fight: the same picture at every value, only the models' detail differs)
		var line := "  %-22s" % Stage.STAGES[st][0]
		for v in VALUES:
			root.mesh_lod_threshold = v
			for k in 6: await process_frame
			var gpu := 0.0
			var tris := 0.0
			var n := 0
			var t1 := Time.get_ticks_usec()
			while Time.get_ticks_usec() - t1 < 1500000:
				await process_frame
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
				n += 1
			line += "   %.0f px: %4dk tris %.2f ms" % [v, roundi(tris / n / 1000.0), gpu / n]
			sums[v] = [float(sums.get(v, [0.0, 0.0])[0]) + tris / n, float(sums.get(v, [0.0, 0.0])[1]) + gpu / n]
			if shots != "":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/lod_stage%d_%dpx.png" % [shots, st, int(v)])
		_log(line)
	var base: Array = sums[1.0]
	var line2 := "  mean, against 1 px:   "
	for v in VALUES:
		line2 += "   %.0f px: %3d%% of the triangles, %3d%% of the time" % [v, roundi(100.0 * float(sums[v][0]) / float(base[0])), roundi(100.0 * float(sums[v][1]) / float(base[1]))]
	_log(line2)
	root.mesh_lod_threshold = 1.0
	paused = false
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _log(s: String) -> void:
	out.append(s)
	print(s)
