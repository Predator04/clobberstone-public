extends SceneTree
## One animation clip as a row of poses (left = start, right = end), for picking its impact moment and checking
## how it retargets. Each copy of the fighter is posed straight from the clip (no sim state).
## godot --path . --script res://tests/anim_sheet.gd -- <out.png> <clip> [fighter id, default 0] [poses, default 8]
func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var clip := a[1]
	var cid := int(a[2]) if a.size() > 2 else 0
	var count := int(a[3]) if a.size() > 3 else 8
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e2 := Environment.new()
	e2.background_mode = Environment.BG_COLOR; e2.background_color = Color(0.55, 0.75, 0.95)
	e2.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e2.ambient_light_color = Color(0.75, 0.75, 0.8); e2.ambient_light_energy = 0.8
	e2.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e2; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.light_energy = 1.5; sun.shadow_enabled = true; root.add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 12); ground.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.85, 0.72, 0.5); ground.material_override = fm; root.add_child(ground)
	var s := Sim.new_match([0, 0], 1)
	var views := []
	for k in count:
		var v := ModelFighterView.new()
		root.add_child(v)
		v.setup(cid, k % 4)
		var f: PackedInt32Array = s.fighters[0].duplicate()
		f[D.F_CHAR] = cid
		f[D.F_X] = int((k - (count - 1) / 2.0) * 1500)
		f[D.F_Z] = 0
		f[D.F_STATE] = D.S_IDLE
		v.push_state(f, s); v.push_state(f, s)
		v.pose(f, 1.0, 0.0)
		v.rotation.y = PI - 0.5   # facing the camera, turned a little so arms read
		views.append(v)
		var frac := k / float(maxi(count - 1, 1))
		var lab := Label3D.new(); lab.text = "%.2f" % frac; lab.font_size = 40; lab.outline_size = 10
		lab.position = Vector3(f[D.F_X] / 1000.0, 2.75, 0.3); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; root.add_child(lab)
	var cam := Camera3D.new(); cam.fov = 38; root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.6, 1.0 + count * 1.5 * 0.66), Vector3(0, 1.15, 0))
	for i in 4: await process_frame
	var v0: ModelFighterView = views[0]
	if not v0.have.has(clip):
		print("NO CLIP ", clip, " (have: ", v0.have.keys(), ")")
		quit(); return
	print(clip, " length ", v0.clip_len[clip], " s")
	for k in count:
		var v2: ModelFighterView = views[k]
		v2._pose_rig(clip, v2.clip_len[clip] * k / float(maxi(count - 1, 1)) * 0.999)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	# the right hand through the clip, in the fighter's own frame (fwd = towards where it faces, up = height):
	# an attack's impact is where fwd peaks (a slash, a throw) or where up bottoms out after its peak (a smash)
	var line := "HAND"
	for k in 25:
		v0._pose_rig(clip, v0.clip_len[clip] * k / 24.0 * 0.999)
		await process_frame
		var h = v0.hand_world()
		if h == null: break
		var loc: Vector3 = v0.global_transform.affine_inverse() * (h as Vector3)
		line += " %.2f:f%.2f,u%.2f" % [k / 24.0, -loc.z, loc.y]
	print(line)
	print("saved ", out)
	quit()
