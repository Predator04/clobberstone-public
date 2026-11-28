extends SceneTree
## The graphics card's time through a whole demo fight with NO setting touched, in quarter-second slices, beside
## what the game was doing (round over, replay, a fighter in Clobber Mode, draw calls). Finds slow spells and what
## they go with: a game event, or nothing the game did.
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/gpu_timeline.gd -- <report.txt> [stage] [seconds] [wobble]
## "wobble" as a 4th argument: the 3D resolution scale is changed every 2 s (bilinear upscaling, never switched),
## as AUTO RESOLUTION might: the comparison run for "do size changes alone bring slow spells?".
var out := []

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://gpu_timeline.txt"
	var st := int(a[1]) if a.size() > 1 else 2
	var secs := float(a[2]) if a.size() > 2 else 150.0
	var wobble := a.size() > 3 and a[3] == "wobble"
	const WOBBLE := [1.0, 0.95, 0.9, 0.85, 0.8, 0.75, 0.85, 0.95]
	var wob_i := 0
	var wob_at := 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2"])
	change_scene_to_file("res://view/main.tscn")
	var t0 := Time.get_ticks_msec()
	var rows := []
	var gpu := 0.0
	var n := 0
	var last := t0
	var worst := 0.0
	var prev := Time.get_ticks_usec()
	while (Time.get_ticks_msec() - t0) / 1000.0 < secs:
		await process_frame
		var us := Time.get_ticks_usec()
		worst = maxf(worst, (us - prev) / 1000.0)
		prev = us
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
		var now := Time.get_ticks_msec()
		if wobble and now - t0 > 10000 and now - wob_at >= 2000:
			wob_at = now
			wob_i = (wob_i + 1) % WOBBLE.size()
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			root.scaling_3d_scale = WOBBLE[wob_i]
		if now - last < 250: continue
		var m: Node = current_scene
		var what := ""
		if m != null and m.get("state") != null:
			var s: SimState = m.get("state")
			if s.round_over > 0: what += " round-over"
			if bool(m.get("replaying")): what += " replay"
			var pcs := 0
			for f in s.fighters:
				if f[D.F_ACTIVE] == 1 and f[D.F_PC] > 0: pcs += 1
			if pcs > 0: what += " clobber-mode x%d" % pcs
			what += " phase%d" % s.stage_phase
			if Time.get_ticks_msec() < int(m.get("vs_until")): what += " vs-splash"
		if wobble: what += " 3D at %d%%" % roundi(root.scaling_3d_scale * 100.0)
		rows.append([(now - t0) / 1000.0, gpu / maxi(n, 1), roundi(n * 1000.0 / (now - last)), worst, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), what, DisplayServer.window_is_focused()])
		gpu = 0.0; n = 0; last = now; worst = 0.0
	var steady: Array = rows.filter(func(r): return r[0] > 10.0).map(func(r): return r[1])
	steady.sort()
	var med: float = steady[steady.size() / 2] if steady.size() > 0 else 0.0
	_log("GPU timeline%s: %s, %s, %s, stage %s, window %s; median %.2f ms over %d slices" % [" (3D size changed every 2 s)" if wobble else "", RenderingServer.get_video_adapter_name(), Gfx.NAMES[Gfx.level()],
		RenderingServer.get_current_rendering_method(), Stage.STAGES[st][0], str(DisplayServer.window_get_size()), med, steady.size()])
	var slow := 0
	for i in rows.size():
		var r: Array = rows[i]
		var is_slow: bool = r[0] > 10.0 and r[1] > med * 2.5
		if is_slow: slow += 1
		# print slow slices and their neighbours
		var near := false
		for j in range(maxi(0, i - 1), mini(rows.size(), i + 2)):
			if rows[j][0] > 10.0 and rows[j][1] > med * 2.5: near = true
		if near: _log("  %6.2f s  gpu %6.2f ms  %4d fps  worst %5.0f ms  draws %4d  nodes %4d  focused %s %s%s" % [r[0], r[1], r[2], r[3], r[4], r[5], str(r[7]), r[6], "   <-- slow" if is_slow else ""])
	_log("---- %d of %d slices (after the first 10 s) over 2.5x the median" % [slow, steady.size()])
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _log(s: String) -> void:
	out.append(s)
	print(s)
