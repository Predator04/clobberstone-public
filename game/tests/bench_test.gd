extends SceneTree
## BENCHMARK (view/bench.gd): its sums, then the whole trip in a window: GRAPHICS SETTINGS > BENCHMARK starts the
## fight, the run measures and shows its result, a line is added to the results file, the frame-rate and AUTO
## RESOLUTION holds are let go, and a button press comes back to GRAPHICS SETTINGS. About 40 seconds.
## usage: godot --path . --resolution 1280x720 --script res://tests/bench_test.gd
var fails := 0
const SCRATCH := "user://bench_test_settings.cfg"

func _check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print(("  ok    " if ok else "  FAIL  ") + what)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	print("1. the sums")
	var ms := PackedFloat32Array()
	for i in 99: ms.append(10.0)
	ms.append(50.0)
	var s := Bench.summary(ms)
	_check(absf(s[0] - 100000.0 / 1040.0) < 0.01, "average: frames over the time they took (%.2f fps)" % s[0])
	_check(absf(s[1] - 20.0) < 0.01 and absf(s[2] - 50.0) < 0.01, "slowest 1%%: the one 50 ms frame in a hundred reads as 20 fps (%.1f), slowest frame %.0f ms" % [s[1], s[2]])
	_check(Bench.summary(PackedFloat32Array()) == [0.0, 0.0, 0.0], "no frames: zeros, not a crash")
	_check(Bench.verdict(95.0, 60.0) == 0 and Bench.verdict(70.0, 60.0) == 1 and Bench.verdict(61.0, 60.0) == 2 and Bench.verdict(48.0, 60.0) == 2 and Bench.verdict(45.0, 40.0) == 1,
		"verdict: 1.5x the aim is plenty, 3% over holds, anything less falls short (and it follows a 40 cap)")
	_check(not Bench.crowded([698.0, 139.0]) and not Bench.crowded([563.0, 230.0]) and Bench.crowded([315.0, 523.0]) and not Bench.crowded([]) and not Bench.crowded([50.0, 60.0]),
		"graphics memory: 139 of 837 MB off the card is normal, 523 of 838 is a card other programs have filled (the two measured cases)")
	_check("--demo" in Bench.args() and "--bench" in Bench.args() and ("--stage=%d" % Bench.STAGE) in Bench.args(), "its fight: a demo on the heavy stage")

	print("2. from the menu and back")
	var results := ProjectSettings.globalize_path(Bench.RESULTS)
	var had := FileAccess.get_file_as_string(Bench.RESULTS) if FileAccess.file_exists(Bench.RESULTS) else ""
	GameConfig.load_settings()
	GameConfig.SETTINGS = SCRATCH   # (BENCHMARK saves the settings before it starts: not over the player's own file)
	GameConfig.rules_items = 0      # (ITEMS: OFF, to see the benchmark's own --items=2 is not left behind)
	GameConfig.menu_return = "graphics"
	change_scene_to_file("res://view/menu.tscn")
	for k in 20: await process_frame
	var menu: Node = current_scene
	var btn: Button = null
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "BENCHMARK": btn = b
	_check(btn != null and int(menu.get("screen")) == int(menu.get("SCR_GFX")), "GRAPHICS SETTINGS opens with a BENCHMARK button")
	if btn == null:
		_end(had)
		return
	btn.pressed.emit()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and (current_scene == null or current_scene == menu or current_scene.get("perf") == null): await process_frame
	var m: Node = current_scene
	var bench: Bench = null
	if m != null:
		for c in m.get_children():
			if c is Bench: bench = c
	_check(bench != null and bool(m.get("demo")), "pressing it starts the benchmark's demo fight")
	if bench == null:
		_end(had)
		return
	for k in 30: await process_frame
	var perf: PerfGuard = m.get("perf")
	_check(GameConfig.bench_free and perf.held, "while it runs: no frame cap, AUTO RESOLUTION held still")
	var scale0 := root.scaling_3d_scale
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int((Bench.WARMUP + Bench.SECONDS + 6.0) * 1000.0) and not bench._done: await process_frame
	_check(bench._done, "it finishes in about %d seconds" % roundi(Bench.WARMUP + Bench.SECONDS))
	_check(bench._ms.size() > 200, "it measured %d frames" % bench._ms.size())
	_check(not GameConfig.bench_free and not perf.held, "afterwards the cap and AUTO RESOLUTION are let go")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 10000 and bench._mem_thread != null: await process_frame   # (Windows is being asked about the graphics memory)
	_check(bench._mem_thread == null, "the graphics-memory question is answered within ten seconds")
	_check(is_equal_approx(root.scaling_3d_scale, scale0), "the 3D resolution was never touched")
	var now := FileAccess.get_file_as_string(Bench.RESULTS) if FileAccess.file_exists(Bench.RESULTS) else ""
	var line := now.substr(had.length()).strip_edges()
	_check(line.contains("fps average") and line.contains("graphics card") and line.contains(RenderingServer.get_video_adapter_name()), "one line added to %s: %s" % [results.get_file(), line.left(150)])
	for k in 5: await process_frame
	var labels := bench.find_children("*", "Label", true, false).filter(func(l): return (l as Label).visible and (l as Label).text.contains("FPS"))
	_check(not labels.is_empty(), "the result is on screen (%s)" % ((labels[0] as Label).text if not labels.is_empty() else "-"))
	var ev := InputEventKey.new()
	ev.keycode = KEY_ENTER
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	Input.parse_input_event(ev)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000 and (current_scene == null or current_scene == m or current_scene.get("screen") == null): await process_frame
	for k in 10: await process_frame
	var back: Node = current_scene
	_check(back != null and back.get("screen") != null and int(back.get("screen")) == int(back.get("SCR_GFX")), "a key press goes back to GRAPHICS SETTINGS")
	_check(Engine.time_scale == 1.0 and GameConfig.args.is_empty(), "and leaves nothing of the fight behind")
	_check(GameConfig.rules_items == 0, "the ITEMS rule is what it was before (%d)" % GameConfig.rules_items)
	_end(had)

func _end(had: String) -> void:
	# the results file as it was (a test run is not a result)
	if had == "": DirAccess.remove_absolute(ProjectSettings.globalize_path(Bench.RESULTS))
	else:
		var f := FileAccess.open(Bench.RESULTS, FileAccess.WRITE)
		if f != null: f.store_string(had)
	for ext in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(SCRATCH + ext): DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH + ext))
	print("BENCH TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
