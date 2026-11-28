extends SceneTree
## The "slow after a change" lottery: after the root viewport's 3D buffers are rebuilt mid-run (FXAA switched, the
## render scale changed), the graphics card's time per frame sometimes comes back many times higher and stays
## there. This probe makes such changes over and over in a demo fight, logs the time after each, and when it lands
## in the slow state tries one thing at a time to see what clears it.
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/reconfig_probe.gd -- <report.txt> [stage] [cycles]
var out := []
var vp: RID
var base := 0.0

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://reconfig_probe.txt"
	var st := int(a[1]) if a.size() > 1 else 0
	var cycles := int(a[2]) if a.size() > 2 else 8
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2"])
	change_scene_to_file("res://view/main.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 8000: await process_frame
	var m: Node = current_scene
	var env: Environment = _find_env(m.get("stage_node"))
	_log("Reconfigure probe: %s, %s, %s, stage %s" % [RenderingServer.get_video_adapter_name(), Gfx.NAMES[Gfx.level()], RenderingServer.get_current_rendering_method(), Stage.STAGES[st][0]])
	base = await _measure("start")
	var changes := [
		["FXAA off", func(): root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED],
		["FXAA on", func(): root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA],
		["scale 0.75 (FSR)", func(): root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR; root.scaling_3d_scale = 0.75],
		["scale 1.0 (bilinear)", func(): root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = 1.0],
		["scale 0.75 (bilinear)", func(): root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = 0.75],
		["scale 1.0 (bilinear) again", func(): root.scaling_3d_scale = 1.0],
		["glow off", func(): if env: env.glow_enabled = false],
		["glow on", func(): if env: env.glow_enabled = true],
		["debanding on", func(): root.use_debanding = true],
		["debanding off", func(): root.use_debanding = false],
	]
	var slow_after := {}
	var tried := false
	for c in cycles:
		for ch in changes:
			(ch[1] as Callable).call()
			var g := await _measure(ch[0])
			if g > base * 3.0:
				slow_after[ch[0]] = int(slow_after.get(ch[0], 0)) + 1
				if not tried:
					tried = true
					await _find_cure(m, env)
	_log("---- slow (over 3x the start) after: %s" % str(slow_after))
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

## In the slow state: one harmless thing at a time, measuring after each, until one brings the time back down.
func _find_cure(m: Node, env: Environment) -> void:
	_log("  >> slow state: trying things")
	var hud: CanvasLayer = m.get("hud")
	var tries := [
		["nothing (2.5 s more)", func(): pass],
		["HUD hidden", func(): hud.visible = false],
		["HUD shown", func(): hud.visible = true],
		["glow off", func(): if env: env.glow_enabled = false],
		["glow on", func(): if env: env.glow_enabled = true],
		["window to the front", func(): DisplayServer.window_move_to_foreground()],
		["Gfx.apply_viewport (same values)", func(): Gfx.apply_viewport(root)],
		["fighters hidden", func(): for fv in m.get("fighter_views"): (fv as Node3D).visible = false],
		["fighters shown", func(): for fv in m.get("fighter_views"): (fv as Node3D).visible = true],
		["scale 0.99", func(): root.scaling_3d_scale = 0.99],
		["scale 1.0", func(): root.scaling_3d_scale = 1.0],
	]
	for t in tries:
		(t[1] as Callable).call()
		var g := await _measure("   try: " + t[0])
		if g < base * 2.0:
			_log("  >> back to normal after: %s" % t[0])
			return
	_log("  >> nothing here cleared it")

func _find_env(n: Node) -> Environment:
	if n == null: return null
	if n is WorldEnvironment: return (n as WorldEnvironment).environment
	for c in n.get_children():
		var e := _find_env(c)
		if e != null: return e
	return null

func _measure(label: String) -> float:
	for k in 10: await process_frame
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 1500000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
	var ms := gpu / maxi(n, 1)
	_log("  %-34s gpu %6.2f ms  %4d fps  focused %s  draws %d  window %s" % [label, ms, roundi(n / 1.5), str(DisplayServer.window_is_focused()),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), str(DisplayServer.window_get_size())])
	return ms

func _log(s: String) -> void:
	out.append(s)
	print(s)
