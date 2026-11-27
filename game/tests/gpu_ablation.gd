extends SceneTree
## Where the GPU time goes: a 4-CPU demo fight at Balanced, then features switched off one after another
## (cumulative), measuring the GPU time of each step. Run in a window, vsync off.
## usage: godot --path . --script res://tests/gpu_ablation.gd -- <report.txt>
var out := []
var vp_rid: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://ablation.txt"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	GameConfig.load_settings()
	var keep := GameConfig.gfx
	GameConfig.gfx = 1
	_log("GPU ablation (Balanced, 1080p, cumulative: each line also has everything above it switched off)  GPU: %s" % RenderingServer.get_video_adapter_name())
	for st in [0, 2, 5, 7]:
		GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--p1=%d" % (st % 12), "--p2=%d" % ((st + 5) % 12)])
		change_scene_to_file("res://view/main.tscn")
		for k in 30: await process_frame
		var m: Node = current_scene
		var stage: Node = m.get("stage_node")
		var env: Environment = _find_env(stage)
		_log("---- %s" % Stage.STAGES[st][0])
		await _measure("base (Balanced)")
		if env: env.glow_enabled = false
		await _measure("- glow")
		root.msaa_3d = Viewport.MSAA_DISABLED
		root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		await _measure("- MSAA 2x")
		_each(stage, func(n):
			if n is DirectionalLight3D: (n as DirectionalLight3D).directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL)
		await _measure("- shadow cascades (1 split)")
		_each(m, func(n):
			if n is Light3D: (n as Light3D).shadow_enabled = false)
		await _measure("- shadows")
		if env: env.fog_enabled = false
		await _measure("- fog")
		if env:
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.5, 0.7, 1.0)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		await _measure("- sky (flat colour)")
		_each(m, func(n):
			if n is CPUParticles3D or n is GPUParticles3D: (n as Node3D).visible = false)
		await _measure("- particles")
		for fv in m.get("fighter_views"): (fv as Node3D).visible = false
		await _measure("- fighters")
		_each(stage, func(n):
			if n is GeometryInstance3D: (n as GeometryInstance3D).visible = false)
		await _measure("- stage geometry")
		root.scaling_3d_scale = 0.5
		await _measure("- half resolution")
		root.scaling_3d_scale = 1.0
	GameConfig.gfx = keep
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _find_env(n: Node) -> Environment:
	if n == null: return null
	if n is WorldEnvironment: return (n as WorldEnvironment).environment
	for c in n.get_children():
		var e := _find_env(c)
		if e != null: return e
	return null

func _each(n: Node, f: Callable) -> void:
	if n == null: return
	f.call(n)
	for c in n.get_children(): _each(c, f)

func _measure(label: String) -> void:
	for k in 10: await process_frame
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 2000000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		n += 1
	var frame_ms := (Time.get_ticks_usec() - t0) / 1000.0 / maxi(n, 1)
	_log("  %-30s gpu %5.1f ms   frame %5.1f ms   draws %d  tris %dk" % [label, gpu / maxi(n, 1), frame_ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

func _log(s: String) -> void:
	out.append(s)
	print(s)
