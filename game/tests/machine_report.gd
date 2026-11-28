extends SceneTree
## What this machine tells the game about itself (the inputs of view/handheld.gd and Gfx.auto_level), and how much
## memory a fight uses. Run in a window. A report to paste when a device isn't recognised or runs badly.
## usage: godot --path . --script res://tests/machine_report.gd        (prints; MACHINE_REPORT=<file> also writes it)
var out := []

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	GameConfig.load_settings()
	Gfx.apply_viewport(root)
	var scr := DisplayServer.window_get_current_screen()
	_log("model: \"%s\"" % OS.get_model_name())
	_log("processor: \"%s\" (%d threads)" % [OS.get_processor_name(), OS.get_processor_count()])
	_log("graphics: \"%s\" (%s), type %d (1 = built-in, 2 = card), %s, renderer %s" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_type(), RenderingServer.get_video_adapter_api_version(),
		RenderingServer.get_current_rendering_method()])
	_log("screens: %d; this one %s at %d dpi, %.0f Hz, scale %.2f -> %.1f inches" % [DisplayServer.get_screen_count(), str(DisplayServer.screen_get_size(scr)),
		DisplayServer.screen_get_dpi(scr), DisplayServer.screen_get_refresh_rate(scr), DisplayServer.screen_get_scale(scr), Handheld.screen_inches()])
	_log("pads: %s" % str(Input.get_connected_joypads().map(func(d): return Input.get_joy_name(d))))
	_log("handheld: %s%s; first-run graphics preset would be %s" % [str(Handheld.is_handheld()), " (" + Handheld.why + ")" if Handheld.why != "" else "", Gfx.NAMES[Gfx.auto_level()]])
	_log("system memory: %s" % str(OS.get_memory_info()))
	GameConfig.args = PackedStringArray(["--demo", "--stage=1", "--items=2"])
	change_scene_to_file("res://view/main.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 14000: await process_frame
	_log("in a fight: game memory %d MB (peak %d MB), video memory %d MB (textures %d MB), %d nodes, %d objects" % [OS.get_static_memory_usage() / 1048576,
		OS.get_static_memory_peak_usage() / 1048576, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576,
		int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT))])
	GameConfig.args = PackedStringArray()
	var path := OS.get_environment("MACHINE_REPORT")
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f: f.store_string("\n".join(out) + "\n")
	quit()

func _log(s: String) -> void:
	out.append(s)
	print(s)
