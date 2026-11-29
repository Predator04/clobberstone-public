extends SceneTree
## Double audio: watches every AudioStreamPlayer in the game each frame and reports
##  - the same sound starting on two players within DOUBLE_MS of each other (heard as one sound, doubled / phasey),
##  - more than one music track (bus "Music") audible at once outside a crossfade,
##  - two Sfx nodes alive at once (two sets of channels),
## through the title menu, a Quick Fight started from it, the pause menu, and back to the menu.
## usage: godot --path . --resolution 1280x720 --script res://tests/audio_double_probe.gd
const DOUBLE_MS := 120
var starts := {}        # player instance id -> [path, msec] of its current sound
var recent := []        # [path, msec, player id, bus] of sounds started lately
var doubles := {}       # "path" -> count
var music_overlap := 0
var sfx_nodes_max := 0
var phase := ""
var log := []

func _init() -> void:
	_run.call_deferred()

func _note(s: String) -> void:
	log.append(s)
	print(s)

func _scan() -> void:
	var now := Time.get_ticks_msec()
	var music_on := 0
	var sfx_count := 0
	for n in root.find_children("*", "", true, false):
		if n is Sfx: sfx_count += 1
		if not (n is AudioStreamPlayer): continue
		var p := n as AudioStreamPlayer
		var id := p.get_instance_id()
		if p.playing and p.stream != null:
			if p.bus == "Music" and p.volume_db > -25.0: music_on += 1
			var path := p.stream.resource_path
			var pos := p.get_playback_position()
			var was: Array = starts.get(id, [])
			if was.is_empty() or was[0] != path or pos < 0.05:
				if was.is_empty() or was[0] != path or now - int(was[1]) > 200:
					starts[id] = [path, now]
					for r in recent:
						if r[0] == path and r[2] != id and now - int(r[1]) <= DOUBLE_MS:
							var k := "%s  [%s, %s]" % [path.get_file(), phase, p.bus]
							doubles[k] = int(doubles.get(k, 0)) + 1
					recent.append([path, now, id, p.bus])
		else:
			starts.erase(id)
	while not recent.is_empty() and now - int(recent[0][1]) > 1000: recent.pop_front()
	if music_on > 1: music_overlap += 1
	sfx_nodes_max = maxi(sfx_nodes_max, sfx_count)

func _wait(secs: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
		await process_frame
		_scan()

func _run() -> void:
	GameConfig.load_settings()
	GameConfig.SETTINGS = "user://audio_probe_settings.cfg"   # (nothing written over the player's settings)
	phase = "title menu"
	change_scene_to_file("res://view/menu.tscn")
	await _wait(4.0)
	var menu: Node = current_scene
	if menu.has_method("_close_attract"): menu.call("_close_attract")
	await _wait(2.0)
	phase = "menu -> quick fight"
	menu.call("_pick_mode", "quick")
	await _wait(8.0)
	phase = "quick fight"
	await _wait(25.0)
	var m: Node = current_scene
	phase = "pause menu"
	if m != null and m.has_method("_toggle_pause"): m.call("_toggle_pause")
	await _wait(3.0)
	if m != null and m.has_method("_toggle_pause"): m.call("_toggle_pause")
	phase = "fight after pause"
	await _wait(8.0)
	phase = "fight -> menu"
	if m != null and m.has_method("_leave_to_title"): m.call("_leave_to_title")
	await _wait(5.0)
	_note("most Sfx nodes alive at once: %d" % sfx_nodes_max)
	_note("frames with two music tracks audible: %d" % music_overlap)
	if doubles.is_empty(): _note("sounds started twice within %d ms: none" % DOUBLE_MS)
	else:
		_note("sounds started twice within %d ms:" % DOUBLE_MS)
		for k in doubles: _note("  %3d x  %s" % [doubles[k], k])
	for ext in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(GameConfig.SETTINGS + ext): DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS + ext))
	GameConfig.args = PackedStringArray()
	quit()
