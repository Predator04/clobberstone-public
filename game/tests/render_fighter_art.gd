extends SceneTree
## Renders the menu / HUD art for every roster fighter into assets/ui/fighters/ (transparent PNGs):
##   <id>_full.png  (640x900, full body, idle, three-quarter view)
##   <id>_face.png  (320x320, head and shoulders, for the select grid and the HUD)
##   <id>_power.png (640x900, Power Changed: its own transformed model, or the recoloured look)
## Run in a window (it renders): godot --path . --script res://tests/render_fighter_art.gd
const OUT := "res://assets/ui/fighters/"

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	FighterDB.ensure_loaded()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var s := Sim.new_match([0, 1], 1)
	for i in FighterDB.defs.size():
		var id: String = FighterDB.defs[i]["id"]
		await _shot(s, i, Vector2i(640, 900), "full", false)
		await _shot(s, i, Vector2i(320, 320), "face", false)
		await _shot(s, i, Vector2i(640, 900), "power", true)
		print("art: ", id)
	print("ART DONE")
	quit()

func _shot(s: SimState, cid: int, size: Vector2i, kind: String, powered: bool) -> void:
	var def: Dictionary = FighterDB.defs[cid]
	var sv := SubViewport.new()
	sv.size = size
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_8X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sv)
	var world := Node3D.new()
	sv.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.74, 0.82)
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.2
	env.environment = e
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 35, 0)
	key.light_energy = 1.5
	world.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 160, 0)
	rim.light_color = Color(1.0, 0.85, 0.6)
	rim.light_energy = 1.4
	world.add_child(rim)
	var v := ModelFighterView.new()
	world.add_child(v)
	v.setup(cid, 0, 0, powered)
	v.head_lift = 22.0   # (the idle clip looks at the floor; tip the chin up toward this eye-level camera)
	v.ring.visible = false
	var f: PackedInt32Array = s.fighters[0].duplicate()
	f[D.F_CHAR] = cid
	f[D.F_X] = 0; f[D.F_Y] = 0; f[D.F_Z] = 0
	f[D.F_STATE] = D.S_IDLE
	f[D.F_SFRAME] = 0
	f[D.F_FACE] = 1700   # three-quarter view toward a camera on +Z (as tests/lineup_shot.gd)
	if powered: f[D.F_PC] = 1
	v.push_state(f, s); v.push_state(f, s)
	v.pose(f, 1.0, 0.35)
	v.rotation.y = FighterView.face_to_yaw(f[D.F_FACE])
	v.pose(f, 1.0, 0.35)
	v.rotation.y = FighterView.face_to_yaw(f[D.F_FACE])
	v.aura.visible = false
	var cam := Camera3D.new()
	world.add_child(cam)
	await process_frame   # let the pose settle before measuring the model
	_frame(cam, v, kind, float(size.x) / size.y)
	for k in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img := sv.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + "%s_%s.png" % [def["id"], kind]))
	sv.queue_free()
	await process_frame

## Frame the camera on the posed model itself (its mesh bounds and its head bone), so hats, plumes and
## big cartoon heads all land in frame: "face" = head and shoulders, the others = the whole body.
func _frame(cam: Camera3D, v: ModelFighterView, kind: String, aspect: float) -> void:
	var box := AABB()
	var first := true
	for m in v.meshes:
		if not m.is_visible_in_tree(): continue
		# skinned meshes render in the rig's space (the skin undoes the mesh node's own transform; see _fit_to_hurtbox)
		var b: AABB = v.model.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var H := maxf(box.size.y, 0.3)
	var top := box.position.y + box.size.y
	var c := box.get_center()
	cam.fov = 26.0 if kind == "face" else 30.0
	var half := deg_to_rad(cam.fov * 0.5)
	var target := c
	var ext := 0.0
	if kind == "face":
		var head := Portrait3D.head_of(v)
		if head == Vector3.INF: head = Vector3(c.x, top - 0.3 * H, c.z)
		var rh := Portrait3D.head_of(v, true)   # head size from the rest pose (the idle crouch lowers the head)
		var hs := clampf(top - (rh.y if rh != Vector3.INF else head.y), 0.15 * H, 0.36 * H)
		target = Vector3(head.x, head.y + hs * 0.3, head.z)
		ext = hs * 2.3
	else:
		ext = maxf(H, maxf(box.size.x, box.size.z) / aspect) * 1.12
	var d := ext * 0.5 / tan(half)
	var elev := deg_to_rad(6.0)
	cam.look_at_from_position(target + Vector3(0, sin(elev), cos(elev)) * d, target)
