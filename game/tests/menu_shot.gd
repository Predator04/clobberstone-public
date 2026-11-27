extends SceneTree
## Renders the title / character-select screen.  usage: SHOT=out.png godot -s tests/menu_shot.gd
var frames := 0
func _init():
	change_scene_to_file("res://view/menu.tscn")
func _process(_d: float) -> bool:
	frames += 1
	if frames == 90:
		var out: String = OS.get_environment("SHOT") if OS.get_environment("SHOT") != "" else "menu.png"
		get_root().get_texture().get_image().save_png(out)
		return true
	return false
