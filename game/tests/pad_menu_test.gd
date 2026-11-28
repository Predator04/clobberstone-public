extends SceneTree
## Controller-only play in the menus (a handheld has no keyboard): the things an audit on 2026-11-27 found a pad
## could not do. B closes the title's overlays and the focus comes back; a pad that pressed A on a KEYBOARD cell of
## CONTROLS is not left waiting for a key; every fighter's colours can be reached in the WARDROBE.
## usage: godot --headless --path . --script res://tests/pad_menu_test.gd
var fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print(("  ok    " if ok else "  FAIL  ") + what)

func _init() -> void:
	_run.call_deferred()

func _pad(button: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		for k in 3: await process_frame

func _run() -> void:
	GameConfig.load_settings()
	GameConfig.SETTINGS = "user://pad_menu_test_settings.cfg"
	change_scene_to_file("res://view/menu.tscn")
	for k in 12: await process_frame
	var menu: Node = current_scene
	menu.call("_close_attract")   # (past the title's PRESS START)
	var vp := root

	print("1. the title's overlays")
	menu.call("_show_options")
	for k in 4: await process_frame
	var opener: Button = null
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).text == "CONTROLS": opener = b
	_check(opener != null, "OPTIONS has a CONTROLS button")
	if opener != null:
		opener.grab_focus()
		for k in 2: await process_frame
		menu.call("_open_controls", opener)
		for k in 4: await process_frame
		_check(menu.get("controls_layer") != null, "CONTROLS opens")
		await _pad(JOY_BUTTON_B)
		_check(menu.get("controls_layer") == null, "B on a pad closes it")
		_check(vp.gui_get_focus_owner() == opener, "and the focus is back on the button that opened it (%s)" % str(vp.gui_get_focus_owner()))

		print("2. a pad on a keyboard cell")
		menu.call("_open_controls", opener)
		for k in 4: await process_frame
		var panels := (menu.get("controls_layer") as Node).find_children("*", "ControlsPanel", true, false)
		_check(not panels.is_empty(), "the panel is there")
		if not panels.is_empty():
			var cp: Node = panels[0]
			var cell: Button = null
			for b in cp.find_children("*", "Button", true, false):
				if cell == null and (b as Button).focus_mode != Control.FOCUS_NONE: cell = b
			cp.call("_wait", 0, 4, cell)
			_check(not (cp.get("waiting") as Array).is_empty(), "A on a keyboard cell: it waits for a key")
			await _pad(JOY_BUTTON_A)
			_check((cp.get("waiting") as Array).is_empty(), "the pad's next button ends the wait")
			_check(menu.get("controls_layer") != null, "(and does not close the panel)")
			cp.call("_wait", 1, 4, cell)
			await _pad(JOY_BUTTON_START)
			_check((cp.get("waiting") as Array).is_empty(), "waiting for a pad button: Start cancels")
		await _pad(JOY_BUTTON_B)
		_check(menu.get("controls_layer") == null, "B closes the panel again")

	print("3. the wardrobe")
	menu.call("_show_main")
	for k in 4: await process_frame
	ExtrasMenu.open(menu, "wardrobe")
	for k in 8: await process_frame
	var ex: Node = null
	for n in menu.find_children("*", "", true, false):
		if n.get("wardrobe_tiles") != null: ex = n
	_check(ex != null, "the WARDROBE opens")
	if ex != null:
		var tiles: Array = ex.get("wardrobe_tiles")
		var btns: Array = ex.get("wardrobe_btns")
		_check(tiles.size() >= 12 and btns.size() == 3, "%d fighters, %d colour buttons" % [tiles.size(), btns.size()])
		var reached := 0
		for i in tiles.size():
			(tiles[i] as Button).grab_focus()
			for k in 2: await process_frame
			await _pad(JOY_BUTTON_A)
			var f := vp.gui_get_focus_owner()
			if btns.has(f) and int(ex.get("wardrobe_pick")) == i:
				# and back: up from the colour button returns to this fighter's tile
				var back: Node = (f as Control).get_node_or_null((f as Control).focus_neighbor_top)
				if back == tiles[i]: reached += 1
		_check(reached == tiles.size(), "A on a fighter goes to that fighter's colour buttons, and up comes back: %d of %d" % [reached, tiles.size()])
	print("4. the Versus select on a handheld: a tap on the screen, then Start on the pad")
	LocalInput.test_pads = {0: ["Xbox 360 Controller for Windows", "030000005e0400008e02000000007801"]}
	LocalInput.kb_seen = false
	for q in 4: LocalInput.release(q)
	menu.call("_close_overlay", null)   # (the EXTRAS page from part 3)
	for k in 3: await process_frame
	var tap := InputEventMouseButton.new()
	tap.pressed = true
	LocalInput.note_menu_event(tap)   # (a touch tap on VERSUS arrives as a mouse click)
	menu.set("mode", "versus")
	menu.call("_show_select")
	for k in 4: await process_frame
	_check(LocalInput.seat_pad[0] < 0, "(P1 starts without a pad)")
	print("    (screen %s / %s, overlay %s, connected %s, claimed %d, p1_kb_active %s, takes pad %s)" % [menu.get("screen"), menu.get("SCR_SELECT"), menu.get("controls_layer"),
		str(LocalInput.connected()), LocalInput.claimed_seat(0), menu.get("p1_kb_active"), menu.call("_p1_takes_pad")])
	menu.call("_free_pad_press", 0, JOY_BUTTON_START, "start", Time.get_ticks_msec() - 500)
	_check(LocalInput.seat_pad[0] == 0, "Start makes the pad P1's, not P2's (P1 pad %d, P2 pad %d)" % [LocalInput.seat_pad[0], LocalInput.seat_pad[1]])
	_check(not String(menu.call("_select_hint")).contains("WASD"), "and the controls line names pad buttons, not keys")
	LocalInput.kb_seen = true
	_check(String(menu.call("_select_hint")).contains("P1:"), "(once a key has been pressed, the keyboard line is back)")
	LocalInput.test_pads = {}
	for ext in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(GameConfig.SETTINGS + ext): DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS + ext))
	print("PAD MENU TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
