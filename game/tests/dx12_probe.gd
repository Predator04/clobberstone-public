extends SceneTree
## Why is Forward+ at MEDIUM so much slower on Direct3D 12 than on Vulkan (7 ms against 1.6 on an RTX 3080 Ti,
## 2026-11-27) when LOW and the Mobile renderer cost the same on both? One thing at a time is switched off for good
## (in this order, each on top of the last) and the graphics card's time read after it.
## usage: GFX_LEVEL=1 godot --path . --rendering-driver d3d12 --resolution 1920x1080 --script res://tests/dx12_probe.gd -- <report.txt> [stage]
var out := []
var vp_rid: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://dx12_probe.txt"
	var st := int(a[1]) if a.size() > 1 else 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	_log("%s preset, %s, %s / %s, window %s" % [Gfx.NAMES[Gfx.level()], RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_current_rendering_method(), str(DisplayServer.window_get_size())])
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2", "--p1=0", "--cpus=5,3,8"])
	change_scene_to_file("res://view/main.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 7500: await process_frame
	var m: Node = current_scene
	await _measure("everything on")
	# 1. the other viewports (live HUD portraits and the like)
	var subs := []
	_each(root, func(n):
		if n is SubViewport: subs.append(n))
	_log("  (%d SubViewports: %s)" % [subs.size(), ", ".join(subs.map(func(s): return "%s %s mode %d" % [s.name, str(s.size), s.render_target_update_mode]))])
	for s in subs: (s as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _measure("SubViewports stopped")
	# 2. every light but the sun
	var lights := []
	_each(m, func(n):
		if (n is OmniLight3D or n is SpotLight3D) and (n as Node3D).visible: lights.append(n))
	for l in lights: (l as Node3D).visible = false
	await _measure("no omni / spot lights (%d)" % lights.size())
	# 3. the sun's shadow
	var suns := []
	_each(m, func(n):
		if n is DirectionalLight3D: suns.append(n))
	for s in suns: (s as DirectionalLight3D).shadow_enabled = false
	await _measure("no sun shadow (%d suns)" % suns.size())
	# 4. the environment's extras
	var env := _find_env(m)
	if env != null:
		_log("  (environment: glow %s, ssao %s, ssil %s, ssr %s, sdfgi %s, fog %s, volumetric fog %s, tonemap %d, background %d)" % [env.glow_enabled, env.ssao_enabled, env.ssil_enabled,
			env.ssr_enabled, env.sdfgi_enabled, env.fog_enabled, env.volumetric_fog_enabled, env.tonemap_mode, env.background_mode])
		env.glow_enabled = false
		await _measure("no glow")
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		await _measure("no fog")
		env.ssao_enabled = false; env.ssil_enabled = false; env.ssr_enabled = false; env.sdfgi_enabled = false
		await _measure("no screen-space effects")
	# 5. particles, decals, probes
	var misc := []
	_each(m, func(n):
		if n is GPUParticles3D or n is CPUParticles3D or n is Decal or n is ReflectionProbe or n is FogVolume or n is VoxelGI or n is LightmapGI: misc.append(n))
	for n in misc: (n as Node3D).visible = false
	await _measure("no particles / decals / probes (%d)" % misc.size())
	# 6. the fighters
	for fv in m.get("fighter_views"):
		if is_instance_valid(fv): (fv as Node3D).visible = false
	await _measure("no fighters")
	# 7. transparent things and things with their own shaders, by kind of material
	var kinds := {}
	var stage: Node = m.get("stage_node")
	_each(stage, func(n):
		if n is MeshInstance3D and (n as MeshInstance3D).visible and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var mat: Material = mi.get_active_material(s)
				var k := "none"
				if mat is ShaderMaterial: k = "shader: " + (mat as ShaderMaterial).shader.resource_path.get_file()
				elif mat is BaseMaterial3D:
					var bm := mat as BaseMaterial3D
					k = "standard%s%s%s" % [" transparent" if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else "", " unshaded" if bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else "",
						" refraction" if bm.refraction_enabled else ""]
				if not kinds.has(k): kinds[k] = []
				if not kinds[k].has(mi): kinds[k].append(mi))
	var keys := kinds.keys()
	keys.sort_custom(func(x, y): return kinds[x].size() < kinds[y].size())
	for k in keys:
		for mi in kinds[k]:
			if is_instance_valid(mi): (mi as MeshInstance3D).visible = false
		await _measure("stage without '%s' (%d meshes)" % [k, kinds[k].size()])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	GameConfig.args = PackedStringArray()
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
	for k in 10: await process_frame
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 2000000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		n += 1
	var ms := gpu / maxi(n, 1)
	_log("  %-52s gpu %5.2f ms   %4d fps   draws %4d" % [label, ms, roundi(n / 2.0), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	return ms

func _log(s: String) -> void:
	out.append(s)
	print(s)
