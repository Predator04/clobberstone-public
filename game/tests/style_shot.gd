extends SceneTree
## Side-by-side style test: each fighter rendered with its PBR materials (left) and a cel/toon look (right).
## godot --path . --script res://tests/style_shot.gd -- <out.png>
func _init():
	FighterDB.ensure_loaded()
	var out := OS.get_cmdline_user_args()[0]
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.55, 0.68, 0.82)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.75, 0.75, 0.8); e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_ACES; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -35, 0); sun.light_energy = 1.3; sun.shadow_enabled = true; root.add_child(sun)
	var floor_ := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(30, 30); floor_.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.32, 0.28, 0.24); floor_.material_override = fm; root.add_child(floor_)
	var s := Sim.new_match([0, 1], 1)
	var xs := [-2.9, -1.0, 1.0, 2.9]
	var i := 0
	for cid in [0, 1]:
		for toon in [false, true]:
			var v := ModelFighterView.new()
			root.add_child(v)
			v.setup(cid, i % 4)
			var f: PackedInt32Array = s.fighters[cid].duplicate()
			f[D.F_X] = 0; f[D.F_Z] = 0; f[D.F_FACE] = 1600; f[D.F_STATE] = D.S_IDLE; f[D.F_SFRAME] = 10
			v.push_state(f, s); v.push_state(f, s); v.pose(f, 1.0, 0.3)
			v.position = Vector3(xs[i], 0, 0)
			v.rotation.y = FighterView.face_to_yaw(1600)
			if toon: _toonify(v)
			i += 1
	var cam := Camera3D.new(); cam.fov = 38; root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.3, 6.2), Vector3(0, 1.0, 0))
	for k in 8: await process_frame
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()

## Cel look: two-tone toon lighting, flattened detail, black ink outline (inverted hull).
func _toonify(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si)
			var m := StandardMaterial3D.new()
			if src is BaseMaterial3D:
				m.albedo_texture = src.albedo_texture
				m.albedo_color = src.albedo_color.lightened(0.08)
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_TOON
			m.roughness = 0.6
			m.metallic = 0.0
			var ink := StandardMaterial3D.new()
			ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ink.albedo_color = Color(0.05, 0.04, 0.05)
			ink.cull_mode = BaseMaterial3D.CULL_FRONT
			ink.grow = true
			ink.grow_amount = 0.02
			m.next_pass = ink
			mi.set_surface_override_material(si, m)
	for c in n.get_children(): _toonify(c)
