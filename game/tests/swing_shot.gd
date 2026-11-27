extends SceneTree
## Renders a fighter mid-swing around a pole at a few frames.
func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var root := Node3D.new(); get_root().add_child(root)
	var st := StageSkyhook.new(); root.add_child(st); st.build()
	var s := Sim.new_match([int(a[1]), 1], 3)
	var pole: Array = Sim.POLES[3]
	var f0: PackedInt32Array = s.fighters[0]
	f0[D.F_X] = pole[0] - 1900; f0[D.F_Z] = pole[1]; f0[D.F_FACE] = 1024
	s.fighters[1][D.F_ACTIVE] = 0
	# run and jump into the pole until we latch on
	for i in 90:
		Sim.step(s, PackedByteArray([D.IN_RIGHT | (D.IN_JUMP if i == 0 else 0), 0, 0, 0]))
		if f0[D.F_STATE] == D.S_POLE: break
	var v := ModelFighterView.new(); root.add_child(v); v.setup(int(a[1]), 0)
	for i in int(a[2]): Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	v.push_state(f0, s); v.push_state(f0, s)
	for k in 3: v.pose(f0, 1.0, 0.5)
	var cam := Camera3D.new(); root.add_child(cam)
	var pp := FighterView.sim_to_world(pole[0], 0, pole[1])
	cam.fov = 45
	if a.size() > 3 and a[3] == "game": cam.look_at_from_position(pp + Vector3(0, 0.78, 0.62) * 7.0, pp + Vector3(0, 0.6, 0))
	else: cam.look_at_from_position(pp + Vector3(-3.5, 2.8, 4.5), pp + Vector3(0, 0.9, 0))
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(a[0])
	quit()
