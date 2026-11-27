extends SceneTree
## Renders the title screen with one of its overlays open.
## usage: SHOT=out.png OVERLAY=items|controls|records godot -s tests/menu_overlay_shot.gd
var frames := 0
func _init():
	change_scene_to_file("res://view/menu.tscn")
func _process(_d: float) -> bool:
	frames += 1
	if frames == 30:
		var m := current_scene
		if OS.get_environment("OVERLAY") == "controls": m._open_controls(m)
		elif OS.get_environment("OVERLAY") == "records":
			GameConfig.rec["fights"] = 12; GameConfig.rec["wins"] = 7; GameConfig.rec["kos"] = 19
			m._open_records(m)
		else: m._open_item_switch(m)
	if frames == 90:
		var out: String = OS.get_environment("SHOT") if OS.get_environment("SHOT") != "" else "menu.png"
		get_root().get_texture().get_image().save_png(out)
		return true
	return false
