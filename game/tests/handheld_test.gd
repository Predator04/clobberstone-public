extends SceneTree
## Handheld detection (view/handheld.gd), first-run defaults and the frame-rate setting (view/game_config.gd).
## usage: godot --headless --path . -s tests/handheld_test.gd     Settings go to a scratch file.
var fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print(("  ok    " if ok else "  FAIL  ") + what)

func _init() -> void:
	const IGPU := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	const DGPU := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	print("1. which machines count as handhelds")
	_check(Handheld.guess("ROG Ally RC71L_RC71L", "AMD Ryzen Z1 Extreme", IGPU, 15.3, 1), "ROG Ally by its model name (whatever size the screen reports)")
	_check(Handheld.guess("", "AMD Ryzen Z1 Extreme", IGPU, 0.0, 1), "an unnamed machine with a handheld chip")
	_check(Handheld.guess("83E1", "AMD Ryzen Z1 Extreme", IGPU, 8.8, 1), "Legion Go by its chip")
	_check(Handheld.guess("Jupiter", "AMD Custom APU 0405", IGPU, 7.0, 1), "Steam Deck")
	_check(Handheld.guess("Claw A1M", "Intel(R) Core(TM) Ultra 7 155H", IGPU, 7.0, 1), "MSI Claw")
	_check(Handheld.guess("Some Pocket PC", "AMD Ryzen 7 7840U", IGPU, 7.0, 1), "an unknown one: built-in graphics, one 7-inch screen")
	_check(not Handheld.guess("Some Pocket PC", "AMD Ryzen 7 7840U", IGPU, 7.0, 2), "... but not with a second screen plugged in")
	_check(not Handheld.guess("ThinkPad X1", "Intel(R) Core(TM) i7-1365U", IGPU, 14.0, 1), "a 14-inch laptop is not")
	_check(not Handheld.guess("", "AMD Ryzen 7 7840U", IGPU, 0.0, 1), "built-in graphics with an unknown screen size is not")
	_check(not Handheld.guess("MS-7D75", "AMD Ryzen 7 5800X3D", DGPU, 27.0, 1), "a desktop is not")
	_check(not Handheld.guess("Surface Go", "Intel(R) Pentium(R) Gold", IGPU, 10.5, 1), "a 10.5-inch tablet is not")

	print("2. first-run defaults")
	GameConfig.SETTINGS = "user://handheld_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS))
	for hand in [true, false]:
		Handheld._known = 1 if hand else 0
		GameConfig.fullscreen = false; GameConfig.frame_rate = 0; GameConfig.text_large = false; GameConfig.hud_size = 0
		GameConfig.first_run = false
		GameConfig.first_run_defaults()
		if hand:
			_check(GameConfig.fullscreen and GameConfig.FRAME_RATES[GameConfig.frame_rate] == 60 and GameConfig.text_large and GameConfig.hud_size == 0,
				"handheld: fullscreen, 60 cap, large text")
		else:
			_check(not GameConfig.fullscreen and GameConfig.frame_rate == 0 and not GameConfig.text_large and GameConfig.hud_size == 0,
				"anything else: as before (windowed, vsync, normal text)")
	_check(UiTheme.fs(20) == 20 and UiTheme.fs(64) == 64, "text size NORMAL: sizes as written")
	GameConfig.text_large = true
	_check(UiTheme.fs(14) == 22 and UiTheme.fs(20) == 23 and UiTheme.fs(22) == 25 and UiTheme.fs(24) == 26 and UiTheme.fs(26) == 26 and UiTheme.fs(64) == 64,
		"text size LARGE: small print up to 22-26, big text untouched")
	GameConfig.text_large = false
	var keep_gfx := GameConfig.gfx
	Gfx._arg_level = -1
	var lods := []
	for hand in [false, true]:
		Handheld._known = 1 if hand else 0
		for preset in [0, 1, 2]:
			GameConfig.gfx = preset
			lods.append(Gfx.lod_px())
	GameConfig.gfx = keep_gfx
	Gfx._arg_level = -2
	Handheld._known = 0
	_check(lods == [4.0, 2.0, 1.0, 8.0, 4.0, 2.0], "model detail by preset (LOW / MEDIUM / HIGH): 4 / 2 / 1 px, doubled on a handheld (%s)" % str(lods))

	print("3. the frame-rate setting")
	_check(GameConfig.FRAME_RATES.size() == GameConfig.FRAME_RATE_NAMES.size(), "a name for every choice")
	for v in [30, 40, 45, 60, 90, 120]: _check(GameConfig.FRAME_RATES.has(v), "%d is offered" % v)
	# saved as frames a second, and read back
	for v in [0, 30, 45, 60, 144, -1]:
		GameConfig.frame_rate = GameConfig.FRAME_RATES.find(v)
		GameConfig.save_settings()
		GameConfig.frame_rate = 3
		GameConfig._load_settings_file()
		_check(GameConfig.FRAME_RATES[GameConfig.frame_rate] == v, "%d saved and loaded" % v)
	# an older build's file: an index into [vsync, 60, 120, 144, unlimited]
	for old_i in 5:
		var c := ConfigFile.new()
		c.set_value("video", "gfx", 1)
		c.set_value("video", "frame_rate", old_i)
		c.save(GameConfig.SETTINGS)
		GameConfig._load_settings_file()
		_check(GameConfig.FRAME_RATES[GameConfig.frame_rate] == GameConfig.OLD_FRAME_RATES[old_i], "older file, choice %d -> %s" % [old_i, GameConfig.FRAME_RATE_NAMES[GameConfig.frame_rate]])
	# what this build writes for an older build to read
	GameConfig.frame_rate = GameConfig.FRAME_RATES.find(45)
	GameConfig.save_settings()
	var w := ConfigFile.new()
	w.load(GameConfig.SETTINGS)
	_check(int(w.get_value("video", "frame_rate", -9)) == 1 and int(w.get_value("video", "frame_rate_fps", 0)) == 45, "a 45 cap reads as 60 in an older build")
	print("4. settings saved by a build from before the handheld options")
	for case in [[true, 0, 60, true, "a handheld on the untouched VSYNC: a 60 cap and large text, once"],
			[true, 2, 120, true, "a handheld whose player picked 120: kept (large text still on)"],
			[false, 0, 0, false, "not a handheld: nothing changes"]]:
		Handheld._known = 1 if case[0] else 0
		var oc := ConfigFile.new()
		oc.set_value("meta", "version", 1)
		oc.set_value("video", "gfx", 1)
		oc.set_value("video", "frame_rate", case[1])
		oc.save(GameConfig.SETTINGS)
		GameConfig.text_large = false
		GameConfig.frame_rate = 0
		GameConfig._load_settings_file()
		_check(GameConfig.FRAME_RATES[GameConfig.frame_rate] == case[2] and GameConfig.text_large == case[3], case[4])
	Handheld._known = 1
	var nc := ConfigFile.new()
	nc.set_value("meta", "version", 2)
	nc.set_value("video", "gfx", 1)
	nc.set_value("video", "frame_rate_fps", 0)
	nc.set_value("access", "text_large", false)
	nc.save(GameConfig.SETTINGS)
	GameConfig._load_settings_file()
	_check(GameConfig.frame_rate == 0 and not GameConfig.text_large, "settings from this build are never touched again (VSYNC and normal text chosen on a handheld stay)")
	Handheld._known = 0
	GameConfig.text_large = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS))
	print("5. RENDERER: which start each choice wants")
	var win := OS.get_name() == "Windows"
	_check(GameConfig.renderer_count() == (4 if win else 2), "four choices on Windows (two of them DirectX 12), two elsewhere")
	var want := []
	for i in GameConfig.renderer_count():
		GameConfig.renderer = i
		var on := []
		for m in ["forward_plus", "mobile"]:
			for d in ["vulkan", "d3d12"]:
				if GameConfig.renderer_is_current(m, d): on.append(m + "/" + d)
		want.append(on)
	if win:
		_check(want == [["forward_plus/vulkan"], ["mobile/vulkan"], ["forward_plus/d3d12"], ["mobile/d3d12"]], "STANDARD, LIGHT, STANDARD DX12, LIGHT DX12 each match one renderer and one driver (%s)" % str(want))
	else:
		_check(want == [["forward_plus/vulkan", "forward_plus/d3d12"], ["mobile/vulkan", "mobile/d3d12"]], "off Windows only the renderer counts (%s)" % str(want))
	GameConfig.renderer = 9
	_check(not GameConfig.renderer_is_current("gl_compatibility", "opengl3") and GameConfig.renderer_is_current("mobile", "d3d12") == win, "a value out of range reads as the last choice")
	GameConfig.renderer = 0
	for ext in ["", ".bak", ".tmp"]:   # (the scratch file, and the save's backup copy of it)
		if FileAccess.file_exists(GameConfig.SETTINGS + ext): DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS + ext))
	print("HANDHELD TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
