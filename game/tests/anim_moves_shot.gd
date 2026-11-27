extends SceneTree
## The second set of animation clips in use: a row of one fighter caught mid-move, with the item in hand, to check the
## clip windows (ModelFighterView.CLIPS / MOVE_WINDOW) against the sim's frames.
## godot --path . --script res://tests/anim_moves_shot.gd -- <out.png> [fighter id, default 0] [set: items / body]
## Each pose: [label, item kind (-1 none), move name ("" = a state pose), phase]
##   phase 0..1 = through the startup (1 = the first active frame, where the blow lands), 1..2 = through the rest
const ITEMS := [
	["sword 1 wind-up", "sword", "sword1", 0.5], ["sword 1 hit", "sword", "sword1", 1.0], ["sword 1 after", "sword", "sword1", 1.4],
	["sword 2 hit", "sword", "sword2", 1.0], ["sword 3 hit", "sword", "sword3", 1.0],
	["hammer up", "hammer", "hammer", 0.6], ["hammer hit", "hammer", "hammer", 1.0],
	["toss wind-up", "bomb", "toss", 0.5], ["toss release", "", "toss", 1.0], ["toss after", "", "toss", 1.5],
]
const BODY := [
	["grab hold", "", "S_GRABBING", 0.0], ["throw start", "", "throw", 0.5], ["throw", "", "throw", 1.0], ["throw after", "", "throw", 1.5],
	["Clobber 0.6", "", "S_PCHANGE_IN", 0.6], ["Clobber 0.8", "", "S_PCHANGE_IN", 0.8], ["Clobber 0.98", "", "S_PCHANGE_IN", 0.98],
	["cheer", "", "CHEER", 0.0], ["cheer +1.2s", "", "CHEER", 1.2], ["cheer +2.4s", "", "CHEER", 2.4],
]

func _init():
	FighterDB.ensure_loaded()
	var a := OS.get_cmdline_user_args()
	var out := a[0]
	var cid := int(a[1]) if a.size() > 1 else 0
	var rows: Array = BODY if a.size() > 2 and a[2] == "body" else ITEMS
	var count := rows.size()
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new(); var e2 := Environment.new()
	e2.background_mode = Environment.BG_COLOR; e2.background_color = Color(0.55, 0.75, 0.95)
	e2.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e2.ambient_light_color = Color(0.75, 0.75, 0.8); e2.ambient_light_energy = 0.8
	e2.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e2; root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -30, 0); sun.light_energy = 1.5; sun.shadow_enabled = true; root.add_child(sun)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 12); ground.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.85, 0.72, 0.5); ground.material_override = fm; root.add_child(ground)
	var s := Sim.new_match([cid, cid], 1)
	var views := []
	var fs := []
	var kinds := []
	var uses := []
	var yaw_face := 1100
	for k in count:
		var row: Array = rows[k]
		var v := ModelFighterView.new()
		root.add_child(v)
		v.setup(cid, k % 4)
		var f: PackedInt32Array = s.fighters[0].duplicate()
		f[D.F_CHAR] = cid
		f[D.F_X] = int((k - (count - 1) / 2.0) * 1900)
		f[D.F_Z] = 0
		f[D.F_FACE] = yaw_face
		f[D.F_STATE] = D.S_IDLE
		var use := -1.0
		var mv: String = row[2]
		var ph: float = row[3]
		var cheer_t := -1.0
		if mv == "S_GRABBING": f[D.F_STATE] = D.S_GRABBING
		elif mv == "S_PCHANGE_IN":
			f[D.F_STATE] = D.S_PCHANGE_IN; f[D.F_SFRAME] = int(Sim.PC_INTRO * ph); f[D.F_PC] = 600
		elif mv == "CHEER": cheer_t = ph
		elif mv != "":
			f[D.F_STATE] = D.S_ATTACK
			if FighterDB.item_moves["move_index"].has(mv): f[D.F_MOVE] = Sim.ITEM_MOVE_BASE + FighterDB.item_moves["move_index"][mv]
			else: f[D.F_MOVE] = FighterDB.defs[cid]["move_index"][mv]
			var m := Sim._move_def(f)
			var su := float(maxi(int(m["startup"]), 1))
			var total := float(maxi(int(m["total"]), 2))
			f[D.F_SFRAME] = int(round(su * ph)) if ph <= 1.0 else int(round(su + (total - su) * (ph - 1.0)))
			use = ph if ph < 1.0 else 1.0 + clampf((f[D.F_SFRAME] - su) / maxf(float(m["active"]), 1.0), 0.0, 1.0)
		v.push_state(f, s); v.push_state(f, s)
		if cheer_t >= 0.0:
			v.won = true
			v.pose(f, 1.0, 0.0)          # (the cheer starts counting here)
			ModelFighterView.cheer_yaw = PI - 0.4
			for i in 40: v.pose(f, 1.0, cheer_t)
		else:
			v.pose(f, 1.0, 0.0)
			v.rotation.y = FighterView.face_to_yaw(f[D.F_FACE])
			v.pose(f, 1.0, 0.0)
		views.append(v); fs.append(f); uses.append(use)
		var kind := -1
		for e in Sim.ALBUM:
			if str(row[1]) != "" and e[1] == row[1]: kind = e[0]
		kinds.append(kind)
		var lab := Label3D.new(); lab.text = str(row[0]); lab.font_size = 44; lab.outline_size = 12
		lab.position = Vector3(f[D.F_X] / 1000.0, 2.8, 0.3); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED; root.add_child(lab)
	var cam := Camera3D.new(); cam.fov = 38; root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.0, 1.5 + count * 1.9 * 0.68), Vector3(0, 1.1, 0))
	for i in 4: await process_frame
	for k in count:   # (after a few frames, so the skeletons have their poses)
		if kinds[k] < 0: continue
		var v2: ModelFighterView = views[k]
		var n := ItemModels.make(kinds[k])
		root.add_child(n)
		var yaw := FighterView.face_to_yaw(fs[k][D.F_FACE])
		var pos := v2.position + Vector3(0, 1.1, 0) + Vector3(0.45, 0, -0.5).rotated(Vector3.UP, yaw)
		ItemModels.pose_held(n, kinds[k], pos, v2.position, yaw, v2.hand_world(), uses[k])
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()
