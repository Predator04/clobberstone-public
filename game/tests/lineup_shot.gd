extends SceneTree
## Renders a row of roster fighters side by side in one pose.
## godot --path . --script res://tests/lineup_shot.gd -- <out.png> <first> <count> [move frame]
## No move = idle. e.g. -- lineup.png 0 6          (fast set, idle)
##                      -- swing.png 6 6 p3 12      (heavy set, mid-swing of their finisher)
##                      -- power.png 0 6 pc         (fast set, Power Changed)
func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var first := int(a[1]) if a.size() > 1 else 0
	var count := mini(int(a[2]) if a.size() > 2 else FighterDB.defs.size(), FighterDB.defs.size() - first)
	var move := a[3] if a.size() > 3 else ""
	var frame := int(a[4]) if a.size() > 4 else 0
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.55, 0.75, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.75, 0.75, 0.8); e.ambient_light_energy = 0.8
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.light_energy = 1.5; sun.shadow_enabled = true; root.add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 12); ground.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.85, 0.72, 0.5); ground.material_override = fm; root.add_child(ground)
	var s := Sim.new_match([first, first], 1)
	for k in count:
		var cid := first + k
		var v := ModelFighterView.new()
		root.add_child(v)
		v.setup(cid, k % 4)
		var f: PackedInt32Array = s.fighters[0].duplicate()
		f[D.F_CHAR] = cid
		f[D.F_X] = int((k - (count - 1) / 2.0) * 1700)
		f[D.F_Z] = 0
		f[D.F_FACE] = 1700
		f[D.F_STATE] = D.S_IDLE
		f[D.F_SFRAME] = frame
		if move == "pc":   # Power Changed, idling
			f[D.F_PC] = 1; f[D.F_POW] = 600
		elif move != "":
			f[D.F_STATE] = D.S_ATTACK
			f[D.F_MOVE] = FighterDB.defs[cid]["move_index"][move]
		v.push_state(f, s); v.push_state(f, s)
		v.pose(f, 1.0, frame / 60.0)
		v.rotation.y = FighterView.face_to_yaw(f[D.F_FACE])
		v.pose(f, 1.0, frame / 60.0)
		var lab := Label3D.new(); lab.text = String(FighterDB.defs[cid]["name"]); lab.font_size = 56; lab.outline_size = 14
		lab.position = Vector3(f[D.F_X] / 1000.0, 2.35, 0.3); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; root.add_child(lab)
	var cam := Camera3D.new(); cam.fov = 38; root.add_child(cam)
	var wide := count * 1.7
	cam.look_at_from_position(Vector3(0, 1.5, 2.0 + wide * 0.78), Vector3(0, 1.05, 0))
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
