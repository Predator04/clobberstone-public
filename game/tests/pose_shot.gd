extends SceneTree
## Renders a fighter in a given sim state at several frames.
## godot --path . --script res://tests/pose_shot.gd -- <out.png> <char> <state> [move] [frames...]
func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var cid := int(a[1])
	var st := int(a[2])
	var move := a[3] if a.size() > 3 else ""
	var frames := []
	for i in range(4, a.size()): frames.append(int(a[i]))
	if frames.is_empty(): frames = [0, 10, 20, 30]
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.3, 0.31, 0.34)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.7, 0.7, 0.75); e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_ACES; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, -40, 0); sun.light_energy = 1.7; root.add_child(sun)
	var s := Sim.new_match([cid, cid], 1)
	for i in frames.size():
		var v := ModelFighterView.new()
		root.add_child(v)
		v.setup(cid, i % 4)
		var f: PackedInt32Array = s.fighters[0].duplicate()
		f[D.F_X] = int((i - (frames.size() - 1) / 2.0) * 1600)
		f[D.F_Z] = 0
		f[D.F_FACE] = 1700   # three-quarter view toward the camera
		f[D.F_STATE] = st
		f[D.F_SFRAME] = frames[i]
		if move != "":
			var def: Dictionary = FighterDB.defs[cid]
			f[D.F_MOVE] = def["move_index"][move]
		v.push_state(f, s); v.push_state(f, s)
		v.pose(f, 1.0, frames[i] / 60.0)
		v.rotation.y = FighterView.face_to_yaw(f[D.F_FACE])
		v.pose(f, 1.0, frames[i] / 60.0)
	var cam := Camera3D.new(); cam.fov = 40; root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.3, 7.5), Vector3(0, 0.9, 0))
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	quit()
