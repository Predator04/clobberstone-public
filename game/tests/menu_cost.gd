extends SceneTree
## What the main menu costs the graphics card, and how much of that is the (empty) 3D pipeline: measured as it is,
## then with 3D switched off on the window (Viewport.disable_3d), then back on.
## usage: MENU_COST_OUT=<report.txt> GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/menu_cost.gd
## (no arguments after --: the menu takes any as "start this fight" and leaves at once)
var out := []
var vp: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := OS.get_environment("MENU_COST_OUT") if OS.get_environment("MENU_COST_OUT") != "" else "user://menu_cost.txt"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	change_scene_to_file("res://view/menu.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000: await process_frame
	_log("Menu cost: %s, %s preset, %s, window %s" % [RenderingServer.get_video_adapter_name(), Gfx.NAMES[Gfx.level()], RenderingServer.get_current_rendering_method(), str(DisplayServer.window_get_size())])
	var cams := 0
	for n in _all(root):
		if n is Camera3D or n is MeshInstance3D or n is SubViewport: cams += 1
	_log("  3D things in the menu's tree (cameras, meshes, sub-viewports): %d" % cams)
	var kinds := {}
	var shown := 0
	for n in _all(root):
		if n is Node3D or n is SubViewport or n is WorldEnvironment:
			kinds[n.get_class()] = int(kinds.get(n.get_class(), 0)) + 1
			if shown < 14 and (n is Camera3D or n is SubViewport or n is WorldEnvironment or (n is Node3D and not (n.get_parent() is Node3D))):
				shown += 1
				_log("    %s  (%s)%s" % [str(n.get_path()).left(110), n.get_class(), "  visible" if (n is Node3D and (n as Node3D).is_visible_in_tree()) else ""])
	_log("  kinds: %s" % str(kinds))
	await _measure("as it is")
	root.disable_3d = true
	await _measure("3D switched off on the window")
	await _measure("3D switched off (again, 3 s later)")
	root.disable_3d = false
	await _measure("3D back on")
	await _measure("3D back on (again)")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _all(n: Node) -> Array:
	var r := [n]
	for c in n.get_children(): r.append_array(_all(c))
	return r

func _measure(label: String) -> void:
	for k in 10: await process_frame
	var gpu := 0.0
	var n := 0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 3000000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		n += 1
	_log("  %-40s gpu %5.2f ms   %4d fps   draws %d" % [label, gpu / maxi(n, 1), roundi(n / 3.0), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])

func _log(s: String) -> void:
	out.append(s)
	print(s)
