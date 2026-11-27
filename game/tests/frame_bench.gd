extends SceneTree
## Frame-time benchmark, run in a real window (not headless): the menu, then a 4-CPU demo fight on every
## stage at Fancy, Balanced (default) and Fast (Ultra, the old look, is skipped). Vsync off so the numbers
## show headroom, not the 60 fps cap. Writes a report to the path given after --.
## From 2026-11-26 each stage is measured from 7 s in, when the fight is on (before that it measured the VS splash and
## the countdown, where little is drawn: those older reports read about twice as fast as a real fight).
## usage: bash tools/frame_bench.sh   (Fancy, Balanced and Fast, each in its own run: report tools/frame_bench_report_fight.txt)
##    or: GFX_LEVEL=1 godot --path . --script res://tests/frame_bench.gd -- <report.txt> [seconds per stage, default 8]
var out := []
var vp_rid: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://bench.txt"
	var secs := float(a[1]) if a.size() > 1 else 8.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	_log("Clobberstone frame benchmark  %s  GPU: %s  (%s)" % [Time.get_datetime_string_from_system(), RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])
	_log("window %s   (stages measured mid-fight, from 7 s in)" % str(DisplayServer.window_get_size()))
	GameConfig.load_settings()
	var keep_gfx := GameConfig.gfx
	# the menu (character select is built straight away)
	ModelFighterView.reset_timers()
	var t0 := Time.get_ticks_usec()
	if OS.get_environment("BENCH_MENU") != "0":
		change_scene_to_file("res://view/menu.tscn")
		await process_frame; await process_frame
		_log("menu: first frame after %d ms (%d fighter views: scenes %.0f ms, clips %.0f ms)" % [(Time.get_ticks_usec() - t0) / 1000, ModelFighterView.t_views, ModelFighterView.t_scene_ms, ModelFighterView.t_clips_ms])
		await _measure("menu", 3.0)
	var n := FighterDB.defs.size()
	# BENCH_LEVELS=1,0 and BENCH_STAGES=1,4 (environment) pick some of them; BENCH_MENU=0 skips the menu
	# (one level a run: a level's edge smoothing is fixed at start-up, view/boot.gd. tools/frame_bench.sh runs all three,
	# each with GFX_LEVEL set)
	var levels: Array = [GameConfig.gfx]
	if OS.get_environment("BENCH_LEVELS") != "": levels = Array(OS.get_environment("BENCH_LEVELS").split(",")).map(func(x): return int(x))
	var stages: Array = range(Stage.STAGES.size())
	if OS.get_environment("BENCH_STAGES") != "": stages = Array(OS.get_environment("BENCH_STAGES").split(",")).map(func(x): return int(x))
	for q in levels:
		GameConfig.gfx = q
		Gfx.apply_viewport(root)
		_log("---- graphics: %s" % Gfx.NAMES[q])
		for st in stages:
			GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--p1=%d" % ((st * 2) % n), "--p2=%d" % ((st * 2 + 1) % n)])
			ModelFighterView.reset_timers()
			t0 = Time.get_ticks_usec()
			change_scene_to_file("res://view/main.tscn")
			await process_frame; await process_frame
			var load_ms := (Time.get_ticks_usec() - t0) / 1000
			var ld := "load %d ms (%d views: scenes %.0f, clips %.0f)" % [load_ms, ModelFighterView.t_views, ModelFighterView.t_scene_ms, ModelFighterView.t_clips_ms]
			var fight_at := Time.get_ticks_msec() + 7000   # (past the intro and the countdown)
			while Time.get_ticks_msec() < fight_at: await process_frame
			await _measure("%-22s %s" % [Stage.STAGES[st][0], ld], secs)
	GameConfig.gfx = keep_gfx
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	print("BENCH DONE -> ", path)
	quit()

func _measure(label: String, secs: float) -> void:
	await process_frame   # skip the first frame after loading
	var frames := PackedFloat32Array()
	var gpu := 0.0
	var hitches := 0
	var worst_at := 0.0
	var worst := 0.0
	var t_start := Time.get_ticks_usec()
	var draws := 0.0
	var prims := 0.0
	var n := 0
	var last := Time.get_ticks_usec()
	var end := last + int(secs * 1e6)
	while Time.get_ticks_usec() < end:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		if frames[-1] > 40.0: hitches += 1
		if frames[-1] > worst:
			worst = frames[-1]
			worst_at = (now - t_start) / 1e6
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		n += 1
	var sorted := frames.duplicate()
	sorted.sort()
	var avg := 0.0
	for x in frames: avg += x
	avg /= maxi(n, 1)
	var p95: float = sorted[int(sorted.size() * 0.95)] if sorted.size() > 0 else 0.0
	var mx: float = sorted[sorted.size() - 1] if sorted.size() > 0 else 0.0
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	# shader pipelines built so far, by why: with the mesh / surface (ahead of time), while drawing (a stutter), and
	# the quick specialised ones that replace the slow all-purpose shader in the background
	var pc := []
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		pc.append(RenderingServer.get_rendering_info(k))
	label += " | pipelines canvas %d mesh %d surface %d draw %d special %d" % pc
	_log("%s | %.0f fps  avg %.1f ms  p95 %.1f  worst %.1f at %.1fs, %d frames over 40 ms | gpu %.1f ms | draws %.0f  tris %.0fk  vram %.0f MB" % [label, 1000.0 / maxf(avg, 0.01), avg, p95, mx, worst_at, hitches, gpu / maxi(n, 1), draws / maxi(n, 1), prims / maxi(n, 1) / 1000.0, vram])

func _log(s: String) -> void:
	out.append(s)
	print(s)
