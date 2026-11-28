extends SceneTree
## How long does a fight run on Godot's slow stand-in shaders ("ubershaders") before the fast, specialised ones are
## ready? Starts a 4-CPU demo fight and, twice a second, logs the graphics card's time per frame, the frame rate
## and how many shader pipelines of each kind have been built so far. With the game's shader cache deleted first
## (tools/cold_start_test.sh does that) this is what a first-time player gets.
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/pipeline_probe.gd -- <report.txt> [stage, default 0] [seconds, default 40]
var out := []

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://pipeline_probe.txt"
	var st := int(a[1]) if a.size() > 1 else 0
	var secs := float(a[2]) if a.size() > 2 else 40.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	_log("Pipeline probe: %s, %s preset, %s, stage %s" % [RenderingServer.get_video_adapter_name(), Gfx.NAMES[Gfx.level()], RenderingServer.get_current_rendering_method(), Stage.STAGES[st][0]])
	_log("   t s   gpu ms    fps   built so far: canvas  mesh  surface  while-drawing  specialised")
	var t0 := Time.get_ticks_msec()
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2"])
	change_scene_to_file("res://view/main.tscn")
	var gpu := 0.0
	var n := 0
	var last := Time.get_ticks_msec()
	var worst := 0.0
	var prev_frame := Time.get_ticks_usec()
	while (Time.get_ticks_msec() - t0) / 1000.0 < secs:
		await process_frame
		var now_us := Time.get_ticks_usec()
		worst = maxf(worst, (now_us - prev_frame) / 1000.0)
		prev_frame = now_us
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
		var now := Time.get_ticks_msec()
		if now - last >= 500:
			var c := func(k: int) -> int: return RenderingServer.get_rendering_info(k)
			_log("%6.1f  %7.2f  %5d   %18d %5d %8d %14d %12d   worst frame %.0f ms" % [(now - t0) / 1000.0, gpu / maxi(n, 1), roundi(n * 1000.0 / (now - last)),
				c.call(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS), c.call(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
				c.call(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE), c.call(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
				c.call(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION), worst])
			gpu = 0.0; n = 0; last = now; worst = 0.0
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _log(s: String) -> void:
	out.append(s)
	print(s)
