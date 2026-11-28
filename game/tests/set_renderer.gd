extends SceneTree
## Saves RENDERER = N the way the game does (the settings file carries a checksum: one edited by hand counts as
## damaged and the backup is used instead). For tools/renderer_live_test.py.
## usage: godot --headless --path . --script res://tests/set_renderer.gd -- <0..3>
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	GameConfig.load_settings()
	GameConfig.renderer = clampi(int(a[0]) if a.size() > 0 else 0, 0, GameConfig.renderer_count() - 1)
	GameConfig.save_settings()
	print("RENDERER saved as %s" % GameConfig.RENDERER_NAMES[GameConfig.renderer])
	quit()
