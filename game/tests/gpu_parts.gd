extends SceneTree
## Where the graphics card's time goes at the MEDIUM preset (what a handheld starts on): a 4-CPU demo fight on a few
## stages, and one thing at a time switched off, measured, and switched back on (so every line is "the whole frame
## without this one thing"). MSAA is never touched: changing it on a live viewport slows the renderer for the rest
## of the run (view/boot.gd), which is what made the older gpu_ablation.gd's lower lines worthless.
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/gpu_parts.gd -- <report.txt> [stages, e.g. 0,2,6]
var out := []
var vp_rid: RID
var last_tris := 0.0

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://gpu_parts.txt"
	var stages: Array = [0, 2, 6]
	if a.size() > 1: stages = Array(a[1].split(",")).map(func(x): return int(x))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	_log("Graphics-card time by part  (%s preset, %s, window %s, renderer %s)  %s" % [Gfx.NAMES[Gfx.level()], RenderingServer.get_video_adapter_name(),
		str(DisplayServer.window_get_size()), RenderingServer.get_current_rendering_method(), Time.get_datetime_string_from_system()])
	var sums := {}
	for st in stages:
		GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2", "--p1=%d" % (st % 12), "--p2=%d" % ((st + 5) % 12)])
		change_scene_to_file("res://view/main.tscn")
		for k in 30: await process_frame
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 7000: await process_frame   # (the VS splash and the countdown: little is drawn)
		var m: Node = current_scene
		var stage: Node = m.get("stage_node")
		var env: Environment = _find_env(stage)
		var hud: CanvasLayer = m.get("hud")
		_log("---- %s" % Stage.STAGES[st][0])
		var base := await _measure("everything on")
		var rows := []
		if env != null and env.glow_enabled:
			env.glow_enabled = false
			rows.append(["glow", await _measure("without glow")])
			env.glow_enabled = true
		var lit := []
		_each(m, func(n):
			if n is Light3D and (n as Light3D).shadow_enabled: lit.append(n))
		for l in lit: (l as Light3D).shadow_enabled = false
		rows.append(["shadows", await _measure("without shadows")])
		for l in lit:
			if is_instance_valid(l): (l as Light3D).shadow_enabled = true
		var lamps := []
		_each(m, func(n):
			if (n is OmniLight3D or n is SpotLight3D) and (n as Node3D).visible: lamps.append(n))
		for l in lamps: (l as Node3D).visible = false
		rows.append(["lamps", await _measure("without the %d lamps (omni / spot lights)" % lamps.size())])
		for l in lamps:
			if is_instance_valid(l): (l as Node3D).visible = true
		if env != null and env.fog_enabled:
			env.fog_enabled = false
			rows.append(["fog", await _measure("without fog")])
			env.fog_enabled = true
		var parts := []
		_each(m, func(n):
			if (n is CPUParticles3D or n is GPUParticles3D) and (n as Node3D).visible: parts.append(n))
		for p in parts: (p as Node3D).visible = false
		rows.append(["particles", await _measure("without particles")])
		for p in parts:
			if is_instance_valid(p): (p as Node3D).visible = true
		if hud != null:
			hud.visible = false
			rows.append(["HUD", await _measure("without the HUD (cards, live faces)")])
			hud.visible = true
		var fvs: Array = m.get("fighter_views")
		for fv in fvs:
			if is_instance_valid(fv): (fv as Node3D).visible = false
		rows.append(["fighters", await _measure("without the fighters")])
		for fv in fvs:
			if is_instance_valid(fv): (fv as Node3D).visible = true
		var geo := []
		_each(stage, func(n):
			if n is GeometryInstance3D and (n as GeometryInstance3D).visible: geo.append(n))
		for g in geo: (g as GeometryInstance3D).visible = false
		rows.append(["stage", await _measure("without the stage's models")])
		for g in geo:
			if is_instance_valid(g): (g as GeometryInstance3D).visible = true
		# (from here on the 3D buffers are rebuilt at each step: a slow spell can follow one, see Gfx.upscaler_boot)
		var aa := root.screen_space_aa
		root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		rows.append(["FXAA", await _measure("without FXAA")])
		root.screen_space_aa = aa
		var sc := root.scaling_3d_scale
		for k in [0.75, 0.5]:
			root.scaling_3d_scale = k
			rows.append(["3D at %d%%" % roundi(k * 100.0), await _measure("3D at %d%% resolution" % roundi(k * 100.0))])
		root.scaling_3d_scale = sc
		Gfx.apply_viewport(root)
		var again := await _measure("everything on, again")
		base = (base + again) * 0.5
		sums["(base)"] = float(sums.get("(base)", 0.0)) + base
		for r in rows: sums[r[0]] = float(sums.get(r[0], 0.0)) + (base - float(r[1]))
	_log("---- what each part costs, mean of %d stages (base %.2f ms)" % [stages.size(), float(sums["(base)"]) / stages.size()])
	var keys := sums.keys()
	keys.erase("(base)")
	keys.sort_custom(func(x, y): return float(sums[x]) > float(sums[y]))
	for k in keys:
		_log("  %-12s %5.2f ms  %3d%%" % [k, float(sums[k]) / stages.size(), roundi(100.0 * float(sums[k]) / maxf(float(sums["(base)"]), 0.001))])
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

func _measure(label: String) -> float:
	for k in 12: await process_frame
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 2500000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		n += 1
	var ms := gpu / maxi(n, 1)
	last_tris = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_log("  %-38s gpu %5.2f ms   %4d fps   draws %4d   %5dk triangles" % [label, ms, roundi(n / 2.5), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), roundi(last_tris / 1000.0)])
	return ms

func _log(s: String) -> void:
	out.append(s)
	print(s)
