extends SceneTree
## Where the processor's time goes in a fight: the sim's ticks, the frame script (view/main.gd _frame: poses, items,
## camera, HUD), and the renderer's own processor work (culling, draw lists). A handheld's processor at a low power
## mode is 2-3 times slower per core than a desktop's, so a part that takes 3 ms here is worth knowing about.
## Vsync is off, so the frame rate is what the processor and the graphics card can do together.
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/cpu_parts.gd -- <report.txt> [stages, e.g. 0,2,6] [seconds each]
var out := []
var vp_rid: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://cpu_parts.txt"
	var stages: Array = [0, 2, 6]
	if a.size() > 1: stages = Array(a[1].split(",")).map(func(x): return int(x))
	var secs := float(a[2]) if a.size() > 2 else 12.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	_log("Processor time by part  (%s preset, %s, %s, window %s, renderer %s)  %s" % [Gfx.NAMES[Gfx.level()], OS.get_processor_name(), RenderingServer.get_video_adapter_name(),
		str(DisplayServer.window_get_size()), RenderingServer.get_current_rendering_method(), Time.get_datetime_string_from_system()])
	var tot := {}
	for st in stages:
		GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2", "--p1=%d" % (st % 12), "--p2=%d" % ((st + 5) % 12)])
		change_scene_to_file("res://view/main.tscn")
		for k in 30: await process_frame
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 7000: await process_frame   # (the VS splash and the countdown)
		var m: Node = current_scene
		var s := {"frame": [], "ticks": [], "script": [], "draw cpu": [], "gpu": []}
		var last := Time.get_ticks_usec()
		var start := last
		while Time.get_ticks_usec() - start < int(secs * 1000000.0):
			await process_frame
			if not is_instance_valid(m): break
			var now := Time.get_ticks_usec()
			s["frame"].append((now - last) / 1000.0)
			last = now
			var tk := int(m.get("_tick_prev"))
			if tk > 0: s["ticks"].append(tk / 1000.0)   # (only frames a tick ran in: at 600 fps most have none)
			s["script"].append(int(m.get("_proc_prev")) / 1000.0)
			s["draw cpu"].append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.get_frame_setup_time_cpu())
			s["gpu"].append(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
		_log("---- %s   (%d frames, %d fps; %d nodes, %d draws)" % [Stage.STAGES[st][0], s["frame"].size(), roundi(s["frame"].size() / secs),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
		for k in ["frame", "ticks", "script", "draw cpu", "gpu"]:
			var v: Array = s[k]
			if v.is_empty(): continue
			v.sort()
			var mean := 0.0
			for x in v: mean += x
			mean /= v.size()
			_log("  %-9s mean %6.3f ms   median %6.3f   99%% %6.3f   worst %7.3f   (%d samples)" % [k, mean, v[v.size() / 2], v[mini(v.size() - 1, int(v.size() * 0.99))], v[-1], v.size()])
			if not tot.has(k): tot[k] = []
			tot[k].append(mean)
	_log("---- mean of %d stages" % stages.size())
	for k in tot:
		var mean := 0.0
		for x in tot[k]: mean += x
		_log("  %-9s %6.3f ms" % [k, mean / tot[k].size()])
	_log("  (a 60 fps frame has 16.7 ms; the ticks line is per frame that ran one, 60 a second)")
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _log(s: String) -> void:
	out.append(s)
	print(s)
