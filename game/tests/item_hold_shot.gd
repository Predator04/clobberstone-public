extends SceneTree
## A row of roster fighters, each holding one of the 3D item models (view/item_models.gd) in its right hand.
## godot --path . --script res://tests/item_hold_shot.gd -- <out.png> [use] [first] [count]
## use: -1 (default) just carrying; 0..1 winding up; 1..2 swinging through (0.9 = wound up, 1.8 = mid-swing);
##      "worn": no items in hand; every other fighter rides the skateboard, the rest drag the shackles.
func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var worn := a.size() > 1 and a[1] == "worn"
	var use := float(a[1]) if a.size() > 1 and not worn else -1.0
	var first := int(a[2]) if a.size() > 2 else 0
	var kinds := []
	for nm in ItemModels.TUNE.keys():
		if not ItemModels.has_name(nm): continue
		for e in Sim.ALBUM:
			if e[1] == nm: kinds.append(e[0])
	var count := mini(int(a[3]) if a.size() > 3 else 6, kinds.size() - first)
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e2 := Environment.new()
	e2.background_mode = Environment.BG_COLOR; e2.background_color = Color(0.55, 0.75, 0.95)
	e2.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e2.ambient_light_color = Color(0.75, 0.75, 0.8); e2.ambient_light_energy = 0.8
	e2.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e2; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.light_energy = 1.5; sun.shadow_enabled = true; root.add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 12); ground.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.85, 0.72, 0.5); ground.material_override = fm; root.add_child(ground)
	var s := Sim.new_match([0, 0], 1)
	var views := []
	var faces := []
	for k in count:
		var cid := (first + k) % FighterDB.defs.size()
		var v := ModelFighterView.new()
		root.add_child(v)
		v.setup(cid, k % 4)
		var f: PackedInt32Array = s.fighters[0].duplicate()
		f[D.F_CHAR] = cid
		f[D.F_X] = int((k - (count - 1) / 2.0) * 2100)
		f[D.F_Z] = 0
		f[D.F_FACE] = 1100   # turned a little, so the camera sees the item side on
		f[D.F_STATE] = D.S_IDLE
		v.push_state(f, s); v.push_state(f, s)
		v.pose(f, 1.0, 0.0)
		v.rotation.y = FighterView.face_to_yaw(f[D.F_FACE])
		v.pose(f, 1.0, 0.0)
		views.append(v); faces.append(f)
		var lab := Label3D.new(); lab.text = ("skateboard" if k % 2 == 0 else "shackles") if worn else Sim.item_name(kinds[first + k]); lab.font_size = 56; lab.outline_size = 14
		lab.position = Vector3(f[D.F_X] / 1000.0, 2.6, 0.3); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; root.add_child(lab)
	var cam := Camera3D.new(); cam.fov = 38; root.add_child(cam)
	var wide := count * 2.1
	cam.look_at_from_position(Vector3(0, 2.2, 2.0 + wide * 0.78), Vector3(0, 1.0, 0))
	for i in 4: await process_frame
	for k in count:   # (after a few frames, so the skeletons have their poses)
		var v2: ModelFighterView = views[k]
		var kind: int = kinds[first + k]
		if worn:
			var wk := Sim.IK_SKATEBOARD if k % 2 == 0 else Sim.IK_SHACKLES
			if wk == Sim.IK_SKATEBOARD: v2.position.y += ItemModels.ride_lift()   # (as main.gd lifts a rider)
			var wn := ItemModels.make(wk)
			root.add_child(wn)
			ItemModels.pose_worn(wn, wk, v2.position, FighterView.face_to_yaw(faces[k][D.F_FACE]))
			continue
		var n := ItemModels.make(kind)
		root.add_child(n)
		var yaw := FighterView.face_to_yaw(faces[k][D.F_FACE])
		var pos := v2.position + Vector3(0, 1.1, 0) + Vector3(0.45, 0, -0.5).rotated(Vector3.UP, yaw)
		var hand = v2.hand_world()
		print(Sim.item_name(kind), " hand=", hand)
		ItemModels.pose_held(n, kind, pos, v2.position, yaw, hand, use)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
