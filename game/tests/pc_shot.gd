extends SceneTree
## Renders two fighters Power Changed on the stage (their auras: pc_aura.gd).
## usage: godot -s tests/pc_shot.gd -- out.png [fighter_id [fighter_id [foundry]]]   (default: the first two in the
## roster on the bright Skyhook deck; "foundry" dresses the darker indoor Foundry instead, for contrast checks)
func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var ids := [0, 1]
	for k in range(1, mini(a.size(), 3)): ids[k - 1] = FighterDB.by_id.get(a[k], ids[k - 1])
	var root := Node3D.new(); get_root().add_child(root)
	var st: StageSkyhook = StageFoundry.new() if a.size() > 3 and a[3] == "foundry" else StageSkyhook.new()
	root.add_child(st); st.build()
	var s := Sim.new_match(ids, 3)
	var views := []
	for i in 2:
		var f: PackedInt32Array = s.fighters[i]
		f[D.F_X] = -1300 + i * 2600; f[D.F_Z] = 0
		f[D.F_FACE] = 1700 if i == 0 else 2400
		f[D.F_PC] = 1; f[D.F_POW] = 600
		var v := ModelFighterView.new(); root.add_child(v); v.setup(ids[i], i)
		v.push_state(f, s); v.push_state(f, s)
		views.append([v, f])
	var cam := Camera3D.new(); cam.fov = 40; root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.6, 7.2), Vector3(0, 1.2, 0))
	var t := 0.0
	for i in 40:
		t += 1.0 / 60.0
		for vf in views: vf[0].pose(vf[1], 1.0, t)
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(a[0])
	quit()
