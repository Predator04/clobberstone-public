extends SceneTree
## Contact sheet of the 3D item models (view/item_models.gd), each as make() lines it up: seen from the holder's
## right side and a little in front, so "forward" (-Z) is to the RIGHT. Red ball = the hand point (origin),
## blue rod = forward. A swing item should stand grip-down; an aim item (drawn as held: rolled to point ahead)
## should have its muzzle to the right and its grip down.
## godot --path . --script res://tests/item_model_shot.gd -- <out.png> [item names...]
func _init():
	var a := OS.get_cmdline_user_args()
	var out := a[0] if a.size() > 0 else "user://item_models.png"
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.55, 0.75, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.8, 0.8, 0.85); e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 60, 0); sun.light_energy = 1.4; root.add_child(sun)
	var names := []
	var want := a.slice(1)   # (item names after the picture: only those)
	for nm in ItemModels.TUNE.keys():
		if ItemModels.has_name(nm) and (want.is_empty() or nm in want): names.append(nm)
	print("item models: ", names)
	var cols := 6
	var red := StandardMaterial3D.new(); red.albedo_color = Color(1, 0.1, 0.1); red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var blue := StandardMaterial3D.new(); blue.albedo_color = Color(0.1, 0.3, 1); blue.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in names.size():
		var nm: String = names[k]
		var cell := Node3D.new()
		# the camera looks down -X, so cells run along Z (screen left = -Z = forward) and stack along Y
		cell.position = Vector3(0, -(k / cols) * 1.9, ((k % cols) - (mini(names.size(), cols) - 1) / 2.0) * 1.7)
		root.add_child(cell)
		var m := ItemModels.make_name(nm)
		if ItemModels.tune(nm).get("hold") == "aim": m.basis = ItemModels.AIM_BASIS
		cell.add_child(m)
		var dot := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.04; sm.height = 0.08; dot.mesh = sm; dot.material_override = red; cell.add_child(dot)
		var rod := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.02, 0.02, 0.35); rod.mesh = bm; rod.material_override = blue; rod.position = Vector3(0, 0, -0.175); cell.add_child(rod)
		var lab := Label3D.new(); lab.text = nm; lab.font_size = 40; lab.outline_size = 10
		lab.position = Vector3(0, -0.55, 0); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; cell.add_child(lab)
	var rows := (names.size() + cols - 1) / cols
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; root.add_child(cam)
	cam.size = maxf(rows * 1.9 + 0.4, mini(names.size(), cols) * 1.7 * 9.0 / 16.0 + 0.4)
	var cy := -(rows - 1) * 0.95 + 0.25
	cam.look_at_from_position(Vector3(10, cy + 1.5, -2.5), Vector3(0, cy, 0))
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
