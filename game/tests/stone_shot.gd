extends SceneTree
## Close-up of the three Clobberstones (StoneLook).  usage: SHOT=out.png godot -s tests/stone_shot.gd
var frames := 0
func _init():
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.62, 0.85)
	e.ambient_light_color = Color(0.8, 0.85, 1.0); e.ambient_light_energy = 0.6
	e.glow_enabled = true
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 30, 0); sun.light_energy = 1.2
	root.add_child(sun)
	var cam := Camera3D.new(); cam.position = Vector3(0, 0.25, 2.4); cam.fov = 40
	root.add_child(cam)
	for g in 3:
		var s := StoneLook.build(g)
		s.position = Vector3((g - 1) * 0.85, 0, 0)
		s.rotation = Vector3(0.15, 0.35 * (g - 1), 0.1)
		root.add_child(s)
func _process(_d: float) -> bool:
	frames += 1
	if frames == 30:
		get_root().get_texture().get_image().save_png(OS.get_environment("SHOT") if OS.get_environment("SHOT") != "" else "stones.png")
		return true
	return false
