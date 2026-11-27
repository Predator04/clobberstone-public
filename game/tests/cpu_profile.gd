extends SceneTree
## Where the frame goes on the processor, in a real window (not headless), vsync off, one 4-CPU demo fight.
##   1. the split: scripts (_process), physics step, the rest (drawing on the CPU side + the driver), GPU time
##   2. per script: every node that runs _process / _physics_process is grouped by its script; each group is
##      switched off for a moment and the drop in the scripts' time is that group's cost. (main.gd is left on:
##      the fight stops without it. Its cost is what is left over.)
## usage: godot --path . --script res://tests/cpu_profile.gd -- <report.txt> [stage, default 1] [gfx 0-2, default 1] [seconds per sample, default 2]
var out := []
var vp_rid: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var path := a[0] if a.size() > 0 else "user://cpu_profile.txt"
	var st := int(a[1]) if a.size() > 1 else 1
	var q := int(a[2]) if a.size() > 2 else 1
	var secs := float(a[3]) if a.size() > 3 else 2.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	GameConfig.load_settings()
	var keep_gfx := GameConfig.gfx
	GameConfig.gfx = q
	Gfx.apply_viewport(root)
	GameConfig.args = PackedStringArray(["--demo", "--stage=%d" % st, "--items=2"])
	change_scene_to_file("res://view/main.tscn")
	var until := Time.get_ticks_msec() + 7000   # past the intro, into the fight
	while Time.get_ticks_msec() < until: await process_frame
	_log("CPU profile: %s, %s, window %s" % [Stage.STAGES[st][0], Gfx.NAMES[q], str(DisplayServer.window_get_size())])
	var base: Dictionary = await _sample(secs)
	_log("frame: average %.2f ms (%.0f fps), typical (median, no sim tick in it) %.2f ms   | GPU %.2f ms, draw submission on the CPU %.2f ms" % [
		base.frame, 1000.0 / base.frame, base.median, base.gpu, base.rcpu])
	_log("nodes %d   objects %d   draw calls %d   tris %dk" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	# main.gd's own per-frame work, piece by piece: each piece is called once more per frame and timed
	var m: Node = current_scene
	var parts := {
		"fighter poses": func():
			for p in m.fighter_views.size(): m.fighter_views[p].pose(m.state.fighters[p], 0.5, m.t),
		"name tags": func(): m._update_tags(),
		"ground rings": func(): m._update_rings(Time.get_ticks_msec() / 1000.0),
		"items": func(): m._draw_items(),
		"stones": func(): m._draw_stones(),
		"ice": func(): m._draw_ice(),
		"buff gear": func(): m._draw_buff_gear(),
		"hitboxes (debug)": func(): m._draw_hitboxes(),
		"stage update_phase": func():
			if m.stage_node != null and m.stage_node.has_method("update_phase"): m.stage_node.update_phase(m.state, 0.0),
		"camera": func(): m._update_camera(0.0),
		"hud refresh": func(): m.hud.refresh(m.state, m.state.wins, m.t),
		"match menu": func(): m._update_match_menu(),
	}
	var cost := {}
	for k in parts: cost[k] = 0
	var frames := 180
	for i in frames:
		await process_frame
		if m.state == null: continue
		for k in parts:
			var t0 := Time.get_ticks_usec()
			(parts[k] as Callable).call()
			cost[k] += Time.get_ticks_usec() - t0
	_log("---- main.gd per frame, ms (one extra call of each piece, averaged over %d frames)" % frames)
	var keys := cost.keys()
	keys.sort_custom(func(x, y): return cost[x] > cost[y])
	var sum := 0.0
	for k in keys:
		sum += cost[k] / 1000.0 / frames
		_log("  %6.3f  %s" % [cost[k] / 1000.0 / frames, k])
	_log("  %6.3f  all of the above" % sum)
	# one sim tick + everything main does per tick (60 a second whatever the frame rate): an extra tick per frame, timed
	var tick_us := 0
	for i in 120:
		await process_frame
		if m.state == null: continue
		var t0 := Time.get_ticks_usec()
		m._physics_process(1.0 / 60.0)
		tick_us += Time.get_ticks_usec() - t0
	_log("---- one tick (main._physics_process: inputs, the sim step, sounds and effects for its events): %.3f ms" % (tick_us / 1000.0 / 120))
	# switch things off one at a time (and back on): the drop in the typical (median) frame is that thing's cost.
	# Three off/on rounds each, so a change in the fight between samples averages out.
	var toggles := []
	var by_script := {}
	_collect(root, by_script)
	for key in by_script:
		if str(key).ends_with("view/main.gd") or str(key).begins_with("(engine)"): continue
		var nodes: Array = by_script[key]
		toggles.append(["script off: " + str(key).get_file() + " x%d" % nodes.size(),
			func():
				for nd in nodes:
					if is_instance_valid(nd): nd.set_meta("_was", [nd.is_processing(), nd.is_physics_processing()]); nd.set_process(false); nd.set_physics_process(false),
			func():
				for nd in nodes:
					if is_instance_valid(nd) and nd.has_meta("_was"): nd.set_process(nd.get_meta("_was")[0]); nd.set_physics_process(nd.get_meta("_was")[1])])
	var subvps := root.find_children("*", "SubViewport", true, false)
	toggles.append(["live HUD faces not redrawn (%d SubViewports)" % subvps.size(),
		func():
			for v in subvps:
				if is_instance_valid(v): v.set_meta("_um", v.render_target_update_mode); v.render_target_update_mode = SubViewport.UPDATE_DISABLED,
		func():
			for v in subvps:
				if is_instance_valid(v) and v.has_meta("_um"): v.render_target_update_mode = v.get_meta("_um")])
	toggles.append(["HUD hidden", func(): m.hud.visible = false, func(): m.hud.visible = true])
	toggles.append(_vis_toggle("particles hidden", m, func(n): return n is CPUParticles3D or n is GPUParticles3D))
	toggles.append(_vis_toggle("fighters hidden", m, func(n): return m.fighter_views.has(n)))
	toggles.append(_vis_toggle("stage hidden", m, func(n): return n == m.stage_node))
	toggles.append(_vis_toggle("3D text (Label3D) hidden", m, func(n): return n is Label3D))
	var players := root.find_children("*", "AnimationPlayer", true, false) + root.find_children("*", "AnimationTree", true, false)
	toggles.append(["animation players stopped (%d)" % players.size(),
		func():
			for a2 in players:
				if is_instance_valid(a2): a2.set_meta("_act", a2.active); a2.active = false,
		func():
			for a2 in players:
				if is_instance_valid(a2) and a2.has_meta("_act"): a2.active = a2.get_meta("_act")])
	var lights := root.find_children("*", "Light3D", true, false)
	toggles.append(["shadows off",
		func():
			for l in lights:
				if is_instance_valid(l): l.set_meta("_sh", l.shadow_enabled); l.shadow_enabled = false,
		func():
			for l in lights:
				if is_instance_valid(l) and l.has_meta("_sh"): l.shadow_enabled = l.get_meta("_sh")])
	toggles.append(["3D at half resolution", func(): root.scaling_3d_scale = 0.5, func(): root.scaling_3d_scale = 1.0])
	var rows := []
	for tg in toggles:
		var on := PackedFloat32Array()
		var off := PackedFloat32Array()
		var gpu_on := 0.0
		var gpu_off := 0.0
		for r in 3:
			(tg[1] as Callable).call()
			var s_off: Dictionary = await _sample(0.8)
			(tg[2] as Callable).call()
			var s_on: Dictionary = await _sample(0.8)
			off.append(s_off.median); on.append(s_on.median)
			gpu_off += s_off.gpu / 3.0; gpu_on += s_on.gpu / 3.0
		on.sort(); off.sort()
		rows.append([on[1] - off[1], gpu_on - gpu_off, tg[0]])
	rows.sort_custom(func(x, y): return x[0] > y[0])
	_log("---- what each thing costs (typical frame ms saved when off | of which GPU ms)")
	for r in rows:
		_log("  %6.3f  %6.3f  %s" % [r[0], r[1], r[2]])
	GameConfig.gfx = keep_gfx
	GameConfig.args = PackedStringArray()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string("\n".join(out) + "\n")
	print("PROFILE DONE -> ", path)
	quit()

func _collect(nd: Node, groups: Dictionary) -> void:
	if nd != root and (nd.is_processing() or nd.is_physics_processing() or nd.is_processing_internal() or nd.is_physics_processing_internal()):
		var sc: Script = nd.get_script()
		var key := sc.resource_path if sc != null and sc.resource_path != "" else "(engine) " + nd.get_class()
		if not groups.has(key): groups[key] = []
		groups[key].append(nd)
	for c in nd.get_children(true):
		_collect(c, groups)

func _vis_toggle(label: String, from: Node, pick: Callable) -> Array:
	var nodes := []
	_each(from, func(n):
		if pick.call(n) and n.get("visible") == true: nodes.append(n))
	return [label + " (%d)" % nodes.size(),
		func():
			for n in nodes:
				if is_instance_valid(n): n.visible = false,
		func():
			for n in nodes:
				if is_instance_valid(n): n.visible = true]

func _each(n: Node, f: Callable) -> void:
	if n == null: return
	f.call(n)
	for c in n.get_children(): _each(c, f)

func _sample(secs: float) -> Dictionary:
	await process_frame
	await process_frame
	var times := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	var n := 0
	var proc := 0.0
	var phys := 0.0
	var gpu := 0.0
	var rcpu := 0.0
	var t0 := Time.get_ticks_usec()
	var end := t0 + int(secs * 1e6)
	while Time.get_ticks_usec() < end:
		await process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		n += 1
	n = maxi(n, 1)
	times.sort()
	return {"frame": (Time.get_ticks_usec() - t0) / 1000.0 / n, "median": times[times.size() / 2] if times.size() > 0 else 0.0,
		"proc": proc * 1000.0 / n, "phys": phys * 1000.0 / n, "gpu": gpu / n, "rcpu": rcpu / n}

func _log(s: String) -> void:
	out.append(s)
	print(s)
