## Autoload (project.godot [autoload] Boot): runs before the first scene is loaded and sets the graphics level's
## edge smoothing on the window, once, for the whole session (Gfx.apply_viewport).
##
## Why so early: changing multisampling (MSAA) on a viewport that already has 3D resources loaded leaves the
## renderer 5 to 50 times slower until the game is restarted, even after switching back (measured 2026-11-26 on an
## RTX 3080 Ti with tests/msaa_probe.gd: Balanced 1.5 ms of graphics-card time a frame; MSAA 2x switched on in
## mid-fight 7.9 ms, 4x 71 ms, back to Balanced 16 ms; a game STARTED on MSAA 2x 1.6 ms). So the smoothing mode is
## chosen here, before anything is loaded, and Gfx never changes it again: picking Fancy or Ultra in Options from
## Fast / Balanced (or the other way) changes everything else at once and the smoothing the next time the game opens.
extends Node

func _enter_tree() -> void:
	GameConfig.load_settings()
	Gfx.apply_viewport(get_tree().root)
