extends SceneTree
## The stage prop models (view/prop_models.gd) as the game fits them, seen like the fight camera sees them (from
## the front, looking down): crate, big crate, barrel, cannon, lamp post, then any scenery named on the command
## line (fitted 3 m tall). The blue rod points forward (-Z, away from the camera: a cannon's muzzle should follow
## it); the grey post is a 1.8 m fighter for scale.
## godot --path . --script res://tests/prop_model_shot.gd -- <out.png> [extra model names...]
func _init():
	var a := OS.get_cmdline_user_args()
	var out := a[0] if a.size() > 0 else "user://prop_models.png"
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.55, 0.75, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.8, 0.8, 0.85); e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 40, 0); sun.light_energy = 1.3; sun.shadow_enabled = true; root.add_child(sun)
	var floor_mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 30); floor_mi.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.75, 0.7, 0.62); floor_mi.material_override = fm; root.add_child(floor_mi)
	var blue := StandardMaterial3D.new(); blue.albedo_color = Color(0.1, 0.3, 1); blue.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var grey := StandardMaterial3D.new(); grey.albedo_color = Color(0.4, 0.4, 0.45)
	var cells := []   # [label, node]
	if PropModels.has("crate"):
		cells.append(["crate 0.92", PropModels.fit("crate", Vector3(0.92, 0.92, 0.92))])
		cells.append(["big crate 1.55", PropModels.fit("crate", Vector3(1.55, 1.55, 1.55))])
	if PropModels.has("barrel"): cells.append(["barrel 1.05", PropModels.fit("barrel", Vector3(0, 1.05, 0))])
	if PropModels.has("cannon"): cells.append(["cannon 2.0", PropModels.fit("cannon", Vector3(0, 0, 2.0))])
	if PropModels.has("chest"): cells.append(["chest 1.02 (lock to camera)", PropModels.fit("chest", Vector3(1.02, 0, 0))])
	if PropModels.has("plush"): cells.append(["plush 2.2 (face to camera)", PropModels.fit("plush", Vector3(0, 2.2, 0))])
	if PropModels.has("tank"): cells.append(["tank 2.3 (gun follows the rod)", PropModels.fit("tank", Vector3(0, 0, 2.3))])
	if PropModels.has("lamp_post"):
		cells.append(["lamp post 8.2 (reach %.2f)" % PropModels.column_reach("lamp_post", 0.42), PropModels.column("lamp_post", 8.2, 0.42)])
	if a.size() > 1: cells.clear()   # (names given: only those, so they're big enough to judge)
	for nm in a.slice(1):
		if PropModels.has(nm): cells.append([nm + " 3 m (front to camera)", PropModels.fit(nm, Vector3(0, 3.0, 0))])
		else: print("no model: ", nm)
	print("prop models: ", cells.map(func(c): return c[0]))
	var gap := 3.2
	for k in cells.size():
		var cell := Node3D.new()
		cell.position = Vector3((k - (cells.size() - 1) / 2.0) * gap, 0, 0)
		root.add_child(cell)
		cell.add_child(cells[k][1])
		var rod := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.05, 0.05, 1.6); rod.mesh = bm; rod.material_override = blue; rod.position = Vector3(0, 0.03, -1.6); cell.add_child(rod)
		var man := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.radius = 0.25; cm.height = 1.8; man.mesh = cm; man.material_override = grey; man.position = Vector3(1.2, 0.9, 0.4); cell.add_child(man)
		var lab := Label3D.new(); lab.text = cells[k][0]; lab.font_size = 56; lab.outline_size = 14
		lab.position = Vector3(0, 0.05, 1.7); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; cell.add_child(lab)
	var cam := Camera3D.new(); cam.fov = 40.0; root.add_child(cam)
	var wide := maxf(cells.size() * gap, 8.0)
	cam.look_at_from_position(Vector3(0, wide * 0.62 + 3.0, wide * 0.72 + 3.0), Vector3(0, 2.2, 0))
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
