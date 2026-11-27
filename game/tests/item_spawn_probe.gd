extends SceneTree
## How long the first appearance of each item model costs (run in a window): making the copy, adding it to the
## tree, and the first frame that draws it. A second copy of each is timed too (should be near nothing).
## usage: godot --path . --script res://tests/item_spawn_probe.gd
func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1, 4)
	world.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	world.add_child(sun)
	for i in 10: await process_frame
	var t0 := Time.get_ticks_usec()
	ItemModels.warm()
	print("warm (load every model): %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for i in 5: await process_frame
	var names: Array = ItemModels.TUNE.keys()
	var worst := 0.0
	for pass_no in 2:
		var tot_make := 0.0
		var tot_add := 0.0
		var tot_frame := 0.0
		for nm in names:
			if not ItemModels.has_name(nm): continue
			var a := Time.get_ticks_usec()
			var n := ItemModels.make_name(nm)
			var b := Time.get_ticks_usec()
			world.add_child(n)
			var c := Time.get_ticks_usec()
			await process_frame
			await process_frame
			var d := Time.get_ticks_usec()
			var ms := [(b - a) / 1000.0, (c - b) / 1000.0, (d - c) / 1000.0]
			tot_make += ms[0]; tot_add += ms[1]; tot_frame += ms[2]
			if pass_no == 0:
				worst = maxf(worst, ms[0] + ms[1] + ms[2])
				if ms[0] + ms[1] + ms[2] > 6.0: print("  %-16s make %.1f  add %.1f  first two frames %.1f ms" % [nm, ms[0], ms[1], ms[2]])
			n.queue_free()
		print("pass %d (%s): make %.1f ms, add %.1f ms, frames %.1f ms over %d models" % [pass_no + 1, "first time" if pass_no == 0 else "again", tot_make, tot_add, tot_frame, names.size()])
	print("ITEM SPAWN PROBE: worst first appearance %.1f ms" % worst)
	quit()
