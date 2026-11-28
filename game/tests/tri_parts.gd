extends SceneTree
## Where a frame's triangles come from: a demo fight is frozen (so every count is of the same picture), then one
## thing at a time is hidden and the triangles drawn per frame are read. Nothing here rebuilds the 3D buffers.
## usage: GFX_LEVEL=1 godot --path . --resolution 1920x1080 --script res://tests/tri_parts.gd -- <report.txt> [stages, e.g. 1,4]
var out := []

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://tri_parts.txt"
	var stages: Array = [1, 4]
	if a.size() > 1: stages = Array(a[1].split(",")).map(func(x): return int(x))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	_log("Triangles by part: %s preset, model detail %.0f px, %s" % [Gfx.NAMES[Gfx.level()], root.mesh_lod_threshold, RenderingServer.get_current_rendering_method()])
	for st in stages:
		paused = false
		GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2"])
		change_scene_to_file("res://view/main.tscn")
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 12000: await process_frame
		paused = true
		var m: Node = current_scene
		var stage: Node = m.get("stage_node")
		var hud: CanvasLayer = m.get("hud")
		var all := await _tris()
		_log("---- %s: %dk triangles a frame, %d draw calls" % [Stage.STAGES[st][0], roundi(all / 1000.0), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		# shadows
		var lit := []
		_each(m, func(n):
			if n is Light3D and (n as Light3D).shadow_enabled: lit.append(n))
		for l in lit: (l as Light3D).shadow_enabled = false
		_part("shadows (everything drawn again from the sun)", all, await _tris())
		for l in lit: (l as Light3D).shadow_enabled = true
		# the HUD's live faces
		hud.visible = false
		var no_hud := await _tris()
		_part("the HUD (its four live 3D faces)", all, no_hud)
		hud.visible = true
		# fighters in the arena
		var fvs: Array = m.get("fighter_views")
		for fv in fvs: (fv as Node3D).visible = false
		_part("the four fighters in the arena (with their outlines and shadows)", all, await _tris())
		for fv in fvs: (fv as Node3D).visible = true
		# the stage
		var geo := []
		_each(stage, func(n):
			if n is GeometryInstance3D and (n as GeometryInstance3D).visible: geo.append(n))
		for g in geo: (g as GeometryInstance3D).visible = false
		_part("the stage's own models", all, await _tris())
		for g in geo: (g as GeometryInstance3D).visible = true
		# everything else under main that is 3D and not the stage or a fighter: items, props, effects
		var rest := []
		for c in m.get_children():
			if c == stage or fvs.has(c) or not (c is Node3D): continue
			if (c as Node3D).visible: rest.append(c)
		for r in rest: (r as Node3D).visible = false
		_part("items, props, rings and effects", all, await _tris())
		for r in rest: (r as Node3D).visible = true
		# model detail
		var keep := root.mesh_lod_threshold
		for v in [1.0, 2.0, 4.0, 8.0]:
			root.mesh_lod_threshold = v
			_log("  at model detail %.0f px: %dk" % [v, roundi(await _tris() / 1000.0)])
		root.mesh_lod_threshold = keep
	paused = false
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	quit()

func _part(what: String, all: float, without: float) -> void:
	_log("  %-66s %5dk  %3d%%" % [what, roundi((all - without) / 1000.0), roundi(100.0 * (all - without) / maxf(all, 1.0))])

func _tris() -> float:
	for k in 6: await process_frame
	return Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)

func _each(n: Node, f: Callable) -> void:
	if n == null: return
	f.call(n)
	for c in n.get_children(): _each(c, f)

func _log(s: String) -> void:
	out.append(s)
	print(s)
