extends SceneTree
## PHOTO MODE (view/photo_mode.gd), headless: a local 4-player fight is paused, PHOTO MODE is picked on the pause
## menu; the sim must not step while it's open; the HUD and the pause menu are hidden; keys, a pad and the camera
## calls move the camera, which stays near the arena; settings change from the keys; a picture is taken at the
## window's size and at 2x (to a scratch folder); Esc puts the camera, FOV, HUD, tags and the pause menu back
## exactly (the focus on the PHOTO MODE button), the fight still paused; resuming runs the sim again.
## Settings go to a scratch file. usage: godot --headless --path . -s tests/photo_mode_test.gd
var fails := 0

func _initialize() -> void:
	_run()

func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok: fails += 1

func _frames(n: int) -> void:
	for i in n: await process_frame

## Holds for real time (photo mode moves by wall-clock time, and headless frames can be very short).
func _hold_ms(ms: int) -> void:
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end: await process_frame

func _key(k: int, down := true, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.shift_pressed = shift
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap_key(k: int) -> void:
	_key(k, true)
	await process_frame
	_key(k, false)
	await process_frame

func _pad(b: int, down := true) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = b
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _wipe(dir: String) -> void:
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)

func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	GameConfig.SETTINGS = "user://photo_mode_test.cfg"
	for sfx in ["", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS) + sfx)
	GameConfig.load_settings()
	PhotoMode.DIR = "user://photo_mode_test_shots/"
	_wipe(PhotoMode.DIR)
	GameConfig.args = PackedStringArray(["--local", "--p1=0", "--p2=1", "--p3=2", "--p4=3", "--stage=0"])
	change_scene_to_file("res://view/main.tscn")
	var main: Node = null
	for i in 600:
		await process_frame
		main = current_scene
		if main != null and main.get("state") != null and main.state != null: break
	if main == null or main.state == null:
		_check(false, "the fight started")
		_finish()
		return
	main.vs_until = 0   # (the VS splash is timed by the wall clock: skip it)
	await _frames(90)
	var f0: int = main.state.frame
	await _frames(10)
	_check(main.state.frame > f0, "the fight runs before the pause (frame %d -> %d)" % [f0, main.state.frame])
	if main.pause_menu != null: main._close_pause()

	print("1. pause menu -> PHOTO MODE")
	main._toggle_pause()
	await _frames(2)
	_check(paused and main.pause_menu != null, "paused")
	var cam: Camera3D = main.camera
	var xf0: Transform3D = cam.global_transform
	var fov0: float = cam.fov
	var hud_vis0: bool = main.hud.visible
	var tag_vis0: Array = []
	for tg in main.tags: tag_vis0.append(tg.visible)
	var photo_btn: Button = null
	for b in main.pause_menu.find_children("*", "Button", true, false):
		if (b as Button).text == "PHOTO MODE": photo_btn = b
	_check(photo_btn != null, "the pause menu has PHOTO MODE")
	if photo_btn == null:
		_finish()
		return
	photo_btn.grab_focus()
	photo_btn.pressed.emit()
	await _frames(2)
	var pm: PhotoMode = main.photo
	_check(pm != null and pm.active, "photo mode is open")
	if pm == null:
		_finish()
		return
	_check(not main.hud.visible and not main.pause_menu.visible, "HUD and pause menu hidden")
	var tags_hidden := true
	for tg in main.tags: if tg.visible: tags_hidden = false
	_check(tags_hidden, "player tags hidden")
	var f1: int = main.state.frame
	await _frames(40)
	_check(main.state.frame == f1 and paused, "the sim doesn't step in photo mode (frame %d -> %d)" % [f1, main.state.frame])

	print("2. moving the camera")
	var p0 := cam.global_position
	_key(KEY_D, true)
	await _hold_ms(250)
	_key(KEY_D, false)
	await _frames(2)
	_check(cam.global_position.distance_to(p0) > 0.05, "D moves the camera (%.2f m)" % cam.global_position.distance_to(p0))
	var p1 := cam.global_position
	_key(KEY_L, true)
	await _hold_ms(250)
	_key(KEY_L, false)
	await _frames(2)
	_check(cam.global_position.distance_to(p1) > 0.05, "L turns round the target")
	var d0: float = pm.dist
	_key(KEY_O, true)
	await _hold_ms(250)
	_key(KEY_O, false)
	await _frames(1)
	_check(pm.dist > d0, "O zooms out (%.2f -> %.2f)" % [d0, pm.dist])
	var t0: int = pm.target
	_pad(JOY_BUTTON_Y)
	await process_frame
	_pad(JOY_BUTTON_Y, false)
	await _frames(2)
	_check(pm.target != t0 and pm.target in pm.targets(), "pad Y: next target (%d -> %d)" % [t0, pm.target])
	await _tap_key(KEY_DOWN)   # (TARGET -> LOOK)
	await _tap_key(KEY_RIGHT)
	_check(pm.look == 1, "Down, Right: look WARM")
	pm.roll = 0.0
	_key(KEY_C, true)
	await _hold_ms(250)
	_key(KEY_C, false)
	await _frames(1)
	_check(pm.roll > 0.5 and pm.roll <= PhotoMode.ROLL_MAX, "C rolls (%.1f deg)" % pm.roll)
	# clamping: run far away, high and wide
	for i in 400: pm.nudge(Vector2(0, -1), Vector2(1, 1), 1.0, 1.0, 0.1)
	await _frames(2)
	var h: float = Stage.half(main.state) / 1000.0
	var cp := cam.global_position
	var pv: Vector3 = pm.pivot()
	_check(absf(pv.x) <= h + PhotoMode.PIVOT_MARGIN + 0.01 and absf(pv.z) <= h + PhotoMode.PIVOT_MARGIN + 0.01 and pv.y <= 10.01, "the pivot stays by the arena (%s, half %.1f)" % [pv, h])
	_check(absf(cp.x) <= h + PhotoMode.CAM_MARGIN + 0.01 and absf(cp.z) <= h + PhotoMode.CAM_MARGIN + 0.01 and cp.y <= PhotoMode.CAM_Y.y + 0.01 and cp.y >= PhotoMode.CAM_Y.x - 0.01, "the camera stays near the arena (%s)" % cp)
	_check(pm.dist <= PhotoMode.DIST_MAX, "zoom is held (%.1f)" % pm.dist)
	await _tap_key(KEY_R)
	_check(pm.target == PhotoMode.T_FIGHT and pm.pan == Vector3.ZERO, "R resets the camera")

	print("3. taking pictures")
	pm.row = PhotoMode.R_FRAME
	pm.change(1)
	_check(pm.frame_on, "frame on")
	var path1: String = await pm.take_picture()
	_check(path1 != "" and FileAccess.file_exists(path1), "picture saved: %s" % path1)
	var img1 := Image.load_from_file(ProjectSettings.globalize_path(path1)) if path1 != "" else null
	_check(img1 != null and not img1.is_empty(), "it reads back as a PNG (%s)" % (str(img1.get_size()) if img1 != null else "-"))
	_check(not FileAccess.file_exists(path1 + ".tmp"), "no .tmp left behind")
	_check(path1.get_file().begins_with("clobberstone_") and path1.ends_with(".png"), "named clobberstone_<date-time>.png")
	pm.big = true
	var path2: String = await pm.take_picture()
	var img2 := Image.load_from_file(ProjectSettings.globalize_path(path2)) if path2 != "" else null
	_check(path2 != path1 and img2 != null and img1 != null and img2.get_width() == mini(img1.get_width() * 2, PhotoMode.MAX_SIDE), "2x picture (%s)" % (str(img2.get_size()) if img2 != null else "-"))
	_check(main.state.frame == f1, "still no sim step after the pictures")
	_check(pm._ui.visible, "the photo UI is back after the picture")

	print("4. exit")
	_key(KEY_ESCAPE, true)
	await process_frame
	_key(KEY_ESCAPE, false)
	await _frames(2)
	_check(main.photo == null, "Esc closes photo mode")
	_check(cam.global_transform.is_equal_approx(xf0) and is_equal_approx(cam.fov, fov0) and cam.attributes == null, "camera put back exactly")
	_check(main.hud.visible == hud_vis0 and main.pause_menu != null and main.pause_menu.visible and paused, "HUD and pause menu back, still paused")
	var tags_back := true
	for i in main.tags.size(): if main.tags[i].visible != tag_vis0[i]: tags_back = false
	_check(tags_back, "tags back as they were")
	_check(root.gui_get_focus_owner() == photo_btn, "focus back on PHOTO MODE")
	await _frames(10)
	_check(main.state.frame == f1, "the pause holds after photo mode")
	main._close_pause()
	await _frames(20)
	_check(main.state.frame > f1, "resume: the sim runs again (frame %d -> %d)" % [f1, main.state.frame])
	_finish()

func _finish() -> void:
	_wipe(PhotoMode.DIR)
	for sfx in ["", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS) + sfx)
	GameConfig.args = PackedStringArray()
	print("PHOTO MODE TEST: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
