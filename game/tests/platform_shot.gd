extends SceneTree
## Renders the stage with fighters standing on each platform (lift at the top).
## usage: -- out.png [wide|lift]
func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var root := Node3D.new(); get_root().add_child(root)
	var st := StageSkyhook.new(); root.add_child(st); st.build()
	var s := Sim.new_match([0, 1, 1], 3)
	var spots := [[0, 6700, 1024 * 2], [6700, 0, 3072], [-6600, 0, 1024]]
	for p in 3:
		var f: PackedInt32Array = s.fighters[p]
		f[D.F_X] = spots[p][0]; f[D.F_Z] = spots[p][1]; f[D.F_FACE] = spots[p][2]
		f[D.F_Y] = maxi(Stage.surface_below(s, f[D.F_X], f[D.F_Z], 99999), 0)
	# run until the lift has carried P2 to the top
	var none := PackedByteArray([0, 0, 0, 0])
	for i in Stage.LIFT_HOLD + Stage.LIFT_TRAVEL + 30: Sim.step(s, none)
	st.update_phase(s, 0.016)
	for p in 3:
		var v := ModelFighterView.new(); root.add_child(v); v.setup(s.fighters[p][D.F_CHAR], p)
		v.push_state(s.fighters[p], s); v.push_state(s.fighters[p], s)
		for k in 3: v.pose(s.fighters[p], 1.0, 0.5)
	var cam := Camera3D.new(); root.add_child(cam)
	cam.fov = 45
	var mode: String = a[1] if a.size() > 1 else "wide"
	if mode == "lift":
		var lp := FighterView.sim_to_world(6700, 1500, 0)
		cam.look_at_from_position(lp + Vector3(-6.0, 3.0, 6.0), lp)
	else:
		cam.look_at_from_position(Vector3(0, 0.78, 0.62) * 22.0, Vector3(0, 0.5, 0))
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(a[0])
	quit()
