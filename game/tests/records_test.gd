extends SceneTree
## RECORDS count the round that decides a match (it never ends the usual way: the fight holds on it for the
## after-match menu). Before 2026-11-27 a QUICK FIGHT (one round) was never counted, so the first-run prompts came
## back on every launch. A Quick Fight decided at once (--match-over-test), then a check it is counted once.
## usage: godot --path . --resolution 1280x720 --script res://tests/records_test.gd     (settings: a scratch file)
var fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print(("  ok    " if ok else "  FAIL  ") + what)

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.set_environment("PROGRESS_FILE", "user://records_test_progress.cfg")   # (coins and stats: a scratch file, not the player's)
	Progress._debug = -1
	Progress.reset(true)
	GameConfig.SETTINGS = "user://records_test_settings.cfg"
	for ext in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(GameConfig.SETTINGS + ext): DirAccess.remove_absolute(ProjectSettings.globalize_path(GameConfig.SETTINGS + ext))
	GameConfig.load_settings()
	var before := int(GameConfig.rec.get("fights", 0))
	print("  (fights recorded before: %d; writes go to a scratch file, never the player's)" % before)
	GameConfig.args = PackedStringArray(["--local", "--quick", "--p1=0", "--solo", "--stage=0", "--match-over-test"])
	change_scene_to_file("res://view/main.tscn")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
		var m: Node = current_scene
		if m != null and m.get("match_menu_at") != null and float(m.get("match_menu_at")) >= 0.0: break
	var m: Node = current_scene
	_check(m != null and float(m.get("match_menu_at")) >= 0.0, "the Quick Fight is decided and its after-match menu is up")
	for k in 60: await process_frame
	var after := int(GameConfig.rec.get("fights", 0))
	_check(after == before + 1, "it counts as one fight in RECORDS (%d -> %d)" % [before, after])
	var c := ConfigFile.new()
	_check(c.load(GameConfig.SETTINGS) == OK or FileAccess.file_exists(GameConfig.SETTINGS), "and the settings file was written")
	GameConfig.args = PackedStringArray()
	for f in [GameConfig.SETTINGS, "user://records_test_progress.cfg"]:
		for ext in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(f + ext): DirAccess.remove_absolute(ProjectSettings.globalize_path(f + ext))
	print("RECORDS TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
