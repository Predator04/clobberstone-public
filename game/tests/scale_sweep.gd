extends SceneTree
## RENDER SCALE / AUTO RESOLUTION: the graphics card's time at every 3D resolution scale, with each way of
## upscaling (FSR 1, bilinear), in a demo fight. Looks for sizes that are slower than a bigger one (2026-11-27:
## 75% with FSR measured seven times slower than 100% on two stages).
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/scale_sweep.gd -- <report.txt> [stage] [passes]
var out := []
var vp: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://scale_sweep.txt"
	var st := int(a[1]) if a.size() > 1 else 2
	var passes := int(a[2]) if a.size() > 2 else 2
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	if a.size() > 3: root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if a[3] == "fsr" else Viewport.SCALING_3D_MODE_BILINEAR
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2"])
	change_scene_to_file("res://view/main.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000: await process_frame
	_log("Scale sweep: %s, %s, %s, stage %s, window %s" % [RenderingServer.get_video_adapter_name(), Gfx.NAMES[Gfx.level()],
		RenderingServer.get_current_rendering_method(), Stage.STAGES[st][0], str(DisplayServer.window_get_size())])
	var scales := [1.0, 0.95, 0.9, 0.85, 0.8, 0.77, 0.75, 0.7, 0.67, 0.6, 0.59, 0.55, 0.5]
	# [fsr | bilinear] as a 4th argument: that upscaler only, set here once and never switched (100% included),
	# sizes going down and up again each pass: is staying on one upscaler always safe?
	if a.size() > 3:
		var one := Viewport.SCALING_3D_MODE_FSR if a[3] == "fsr" else Viewport.SCALING_3D_MODE_BILINEAR
		root.scaling_3d_mode = one
		_log("  one upscaler only: %s (never switched)" % a[3])
		for pass_j in passes:
			var l3 := "  pass %d down" % (pass_j + 1)
			for s3 in scales:
				root.scaling_3d_scale = s3
				l3 += "  %d%%: %5.2f" % [roundi(s3 * 100.0), await _measure()]
			_log(l3)
			l3 = "  pass %d up  " % (pass_j + 1)
			for k3 in range(scales.size() - 1, -1, -1):
				root.scaling_3d_scale = scales[k3]
				l3 += "  %d%%: %5.2f" % [roundi(float(scales[k3]) * 100.0), await _measure()]
			_log(l3)
		GameConfig.args = PackedStringArray()
		var f3 := FileAccess.open(path, FileAccess.WRITE)
		if f3: f3.store_string("
".join(out) + "
")
		quit()
		return
	for pass_i in passes:
		for mode in [Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_BILINEAR]:
			var line := "  pass %d  %-8s" % [pass_i + 1, "FSR" if mode == Viewport.SCALING_3D_MODE_FSR else "bilinear"]
			for s in scales:
				root.scaling_3d_mode = mode if s < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
				root.scaling_3d_scale = s
				line += "  %d%%: %5.2f" % [roundi(s * 100.0), await _measure()]
			_log(line)
	# the same sizes going UP, in case the order matters
	var line2 := "  rising   FSR     "
	for k in range(scales.size() - 1, -1, -1):
		var s2: float = scales[k]
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s2 < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
		root.scaling_3d_scale = s2
		line2 += "  %d%%: %5.2f" % [roundi(s2 * 100.0), await _measure()]
	_log(line2)
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _measure() -> float:
	for k in 10: await process_frame
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 1200000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
	return gpu / maxi(n, 1)

func _log(s: String) -> void:
	out.append(s)
	print(s)
