extends SceneTree
## Save files under attack (view/save_file.gd and its users: Progress, GameConfig's settings, ReplayStore): every
## file the game keeps is cut short, filled with random bytes, emptied, given wrong types / missing keys / negative
## counts / huge lists, written by a "newer version", or made unwritable. Checks the game never crashes, keeps
## progress from the .bak when the file is damaged, falls back to defaults when there's nothing good, keeps the bad
## file aside (<file>.bad-<time>) instead of deleting it, and writes atomically (no .tmp left, .bak = previous).
## Uses a scratch folder (SAVE_TEST_DIR, default user://save_robust_test/), never the player's own files.
## usage: godot --headless --path . --script res://tests/save_robust_test.gd

var fails := 0
var dir := ""

func _check(ok: bool, what: String) -> void:
	if ok: print("  ok    ", what)
	else:
		fails += 1
		print("  FAIL  ", what)

func _init() -> void:
	FighterDB.ensure_loaded()
	SaveFile.quiet = true
	var d := OS.get_environment("SAVE_TEST_DIR")
	dir = ProjectSettings.globalize_path(d if d != "" else "user://save_robust_test")
	_wipe(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	_progress()
	_settings()
	_replays()
	_write_failures()
	_wipe(dir)
	# the on-screen note itself: shown on the tree's root (any screen), gone after a few seconds
	print("the on-screen note")
	SaveFile.quiet = false
	_frames = 0   # (shown from _process: in _init the tree isn't the main loop yet)

var _frames := -1

func _process(_delta: float) -> bool:
	if _frames < 0: return false
	_frames += 1
	if _frames == 1: SaveFile.show_note("CAN'T SAVE", "Disk full or read-only?", "The game carries on, but this isn't being kept.")
	if _frames < 4: return false
	var shown := false
	for n in root.get_children():
		if n is CanvasLayer and (n as CanvasLayer).layer == 120 and n.get_child_count() == 1 and n.get_child(0) is PanelContainer: shown = true
	_check(shown, "the note is on screen")
	_frames = -1
	for n in root.get_children(): n.queue_free()
	print("SAVE ROBUST TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
	return false

# ------------------------------------------------------------------ helpers

func _wipe(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path): return
	for sub in DirAccess.get_directories_at(path): _wipe(path.path_join(sub))
	for f in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

func _put(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()

func _put_cfg(path: String, c: ConfigFile, stamped := true) -> void:
	var t := c.encode_to_text()
	_put(path, (SaveFile.stamp(t) if stamped else t).to_utf8_buffer())

func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)

func _bad_count(path: String) -> int:
	var n := 0
	for f in DirAccess.get_files_at(path.get_base_dir()):
		if f.begins_with(path.get_file() + ".bad-"): n += 1
	return n

func _random_bytes(n: int, seed: int) -> PackedByteArray:
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var b := PackedByteArray()
	b.resize(n)
	for i in n: b[i] = r.randi() & 0xFF
	return b

func _reload_progress() -> void:
	Progress._loaded = false
	Progress._ensure()

## The ways a file gets damaged: [name, bytes from the good file's bytes].
func _damages(good: PackedByteArray) -> Array:
	var trunc := good.slice(0, good.size() / 2)
	var trunc_line := good.slice(0, good.slice(0, good.size() - 40).rfind(10) + 1)   # (cut at a line end: still parses)
	var flipped := good.duplicate()
	flipped[flipped.size() / 2] = flipped[flipped.size() / 2] ^ 0x01
	return [["truncated", trunc], ["truncated at a line end", trunc_line], ["one byte changed", flipped],
		["random bytes", _random_bytes(3000, 7)], ["empty", PackedByteArray()], ["not a config", "{{{ ]] = = nope\n[[".to_utf8_buffer()],
		["NUL padded (lost power)", _zeros(good.size())]]

func _zeros(n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(n)
	return b

# ------------------------------------------------------------------ progress.cfg

func _progress() -> void:
	print("progress.cfg")
	var path := dir.path_join("progress.cfg")
	OS.set_environment("PROGRESS_FILE", path)
	_reload_progress()
	_check(Progress.coins() == 0 and SaveFile.last_load == "none", "no file: a fresh start")
	Progress.give_coins(500, "")
	_check(_bytes(path).get_string_from_utf8().begins_with(SaveFile.MARK) and SaveFile.read_cfg(path)["state"] == "ok", "saved stamped (mark + sum)")
	Progress.give_coins(100, "")
	_check(not FileAccess.file_exists(path + ".tmp"), "no .tmp left after a save")
	_check(SaveFile.read_cfg(path + ".bak")["state"] == "ok" and int((SaveFile.read_cfg(path + ".bak")["cfg"] as ConfigFile).get_value("progress", "coins")) == 500, ".bak holds the previous save (500)")
	_reload_progress()
	_check(Progress.coins() == 600 and SaveFile.last_load == "ok", "reload: 600 coins")
	var good := _bytes(path)
	var bak := _bytes(path + ".bak")

	for dmg in _damages(good):
		_put(path, dmg[1])
		_put(path + ".bak", bak)
		var bads := _bad_count(path)
		var nn := SaveFile.notes.size()
		_reload_progress()
		_check(Progress.coins() == 500 and SaveFile.last_load == "bak", "%s: progress kept from the .bak (coins %d)" % [dmg[0], Progress.coins()])
		_check(_bad_count(path) == mini(bads + 1, SaveFile.BAD_KEEP) and not FileAccess.file_exists(path), "%s: the bad file kept aside as .bad-<time>" % dmg[0])
		_check(SaveFile.notes.size() == nn + 1 and str(SaveFile.notes[-1][0]) == "SAVE RESTORED", "%s: the player is told" % dmg[0])
		Progress.give_coins(1, "")   # (and saving after it works: main back, .bak untouched by a missing main)
		_check(SaveFile.read_cfg(path)["state"] == "ok" and Progress.coins() == 501, "%s: the next save writes a good file" % dmg[0])
	_check(_bad_count(path) <= SaveFile.BAD_KEEP, "at most %d bad copies kept" % SaveFile.BAD_KEEP)

	# the file goes bad while the game runs (another program, a sync): the next save keeps it aside, not as the .bak
	Progress.give_coins(1, "")
	var bak_before := _bytes(path + ".bak")
	_put(path, _random_bytes(300, 9))
	var bads2 := _bad_count(path)
	Progress.give_coins(1, "")
	_check(_bytes(path + ".bak") == bak_before and SaveFile.read_cfg(path)["state"] == "ok" and _bad_count(path) >= mini(bads2 + 1, SaveFile.BAD_KEEP), "damaged under the game: kept aside, the good .bak kept")
	var t0 := Time.get_ticks_usec()
	for i in 20: Progress.save()
	print("  (a progress save takes %.2f ms)" % ((Time.get_ticks_usec() - t0) / 20000.0))

	# both damaged: defaults, both kept aside
	_put(path, _random_bytes(500, 3))
	_put(path + ".bak", good.slice(0, 100))
	_reload_progress()
	_check(Progress.coins() == 0 and SaveFile.last_load == "fresh", "file and .bak both damaged: defaults")
	_check(_bad_count(path) >= 1 and _bad_count(path + ".bak") == 1 and not FileAccess.file_exists(path + ".bak"), "both kept aside")
	_check(str(SaveFile.notes[-1][0]) == "SAVE DAMAGED", "the player is told a new save started")

	# main missing, .bak good (a crash between moving the old file to .bak and renaming .tmp in, on Windows)
	DirAccess.remove_absolute(path)
	_put(path + ".bak", bak)
	_put(path + ".tmp", good.slice(0, 50))
	_reload_progress()
	_check(Progress.coins() == 500, "main gone mid-save: the .bak is loaded")
	Progress.give_coins(5, "")
	_check(Progress.coins() == 505 and SaveFile.read_cfg(path)["state"] == "ok" and not FileAccess.file_exists(path + ".tmp"), "and the next save replaces the stale .tmp")
	# ... and when that .tmp is whole (the new save was written and read back, only its rename didn't happen): it's
	# the newest copy, so it wins over the .bak
	var whole_tmp := _bytes(path)
	DirAccess.rename_absolute(path, path + ".tmp")
	_put(path + ".bak", bak)
	_reload_progress()
	_check(Progress.coins() == 505 and SaveFile.last_load == "tmp", "main gone, a whole .tmp: the .tmp is loaded (coins %d, %s)" % [Progress.coins(), SaveFile.last_load])
	Progress.give_coins(0, "")
	Progress.save()
	_check(_bytes(path) == whole_tmp and not FileAccess.file_exists(path + ".tmp"), "and saved back in place")

	# the same file with CRLF line ends (opened and saved on Windows, nothing changed): its sum still holds
	_put(path, _bytes(path).get_string_from_utf8().replace("\n", "\r\n").to_utf8_buffer())
	_put(path + ".bak", bak)
	_reload_progress()
	_check(Progress.coins() == 505 and SaveFile.last_load == "ok", "CRLF line ends: still loads (coins %d, %s)" % [Progress.coins(), SaveFile.last_load])
	var crlf_bad := _bytes(path).get_string_from_utf8().replace("coins=505", "coins=999").to_utf8_buffer()
	_put(path, crlf_bad)
	_reload_progress()
	_check(Progress.coins() == 500 and SaveFile.last_load == "bak", "CRLF line ends and a changed value: refused, .bak used")
	Progress.give_coins(5, "")

	# a good file that won't open when the game starts (another program holds it, no permission) and no good .bak:
	# the game starts from the defaults, and its first save must not rotate that file into .bak, where the save
	# after would delete it (skipped where permissions don't apply: Windows, or root)
	DirAccess.remove_absolute(path + ".bak")
	var unread_had := Progress.coins()
	if OS.get_name() != "Windows" and OS.execute("chmod", ["000", path]) == 0:
		if FileAccess.open(path, FileAccess.READ) != null:
			print("  (unopenable file: skipped, permissions don't apply to this user)")
			OS.execute("chmod", ["644", path])
		else:
			_reload_progress()
			var ll := SaveFile.last_load
			OS.execute("chmod", ["644", path])   # (the lock goes away)
			Progress.give_coins(1, "")
			Progress.give_coins(1, "")
			var kept := false
			for fn in DirAccess.get_files_at(dir):
				if fn.begins_with(path.get_file() + ".unread-"):
					var r := SaveFile.read_cfg(dir.path_join(fn))
					if r["state"] == "ok" and int((r["cfg"] as ConfigFile).get_value("progress", "coins", 0)) == unread_had: kept = true
					DirAccess.remove_absolute(dir.path_join(fn))
			_check(ll == "unreadable" and kept, "a file that wouldn't open: kept aside (.unread-<time>), not lost after two saves (%s, kept %s)" % [ll, kept])
	_put(path + ".bak", bak)

	# an older build's unstamped file still loads
	var legacy := ConfigFile.new()
	legacy.set_value("progress", "coins", 42)
	legacy.set_value("progress", "bought", ["jukebox"])
	_put_cfg(path, legacy, false)
	_reload_progress()
	_check(Progress.coins() == 42 and Progress.is_unlocked("jukebox"), "an unstamped (older build) file loads")

	# wrong types, negative counts, missing keys
	var w := ConfigFile.new()
	w.set_value("progress", "coins", "lots")
	w.set_value("progress", "spent", -50)
	w.set_value("progress", "stats", {"wins": -3, "fights": "7", "kos": [1], 5: 2, "items": 1e300})
	w.set_value("progress", "done", "everything")
	w.set_value("progress", "bought", [1, "jukebox", "jukebox", [], {}, null])
	w.set_value("progress", "costume", {"oldhand": 99, "goner": "x"})
	w.set_value("progress", "pf", {"oldhand": {"cleared": "yes", "wins": "abc", "rank": 5, "best_score": -9, "odd": [1]}, "bad": 3})
	w.set_value("progress", "album", {"bomb": "x", "gust_fan": {"found": -5, "used": "2"}})
	w.set_value("progress", "weekly", {"week": "x"})
	w.set_value("progress", "daily", [1, 2])
	w.set_value("progress", "daily_w", {"2026-01-01": "x"})
	w.set_value("progress", "daily_friends", {"2026-01-01": [1, {"name": 5}], "2026-01-02": "x"})
	w.set_value("progress", "items_owned", "nope")
	w.set_value("progress", "endings", {"a": 1})
	_put_cfg(path, w)
	_reload_progress()
	_check(SaveFile.last_load == "ok", "wrong-typed file: parses (the types are cleaned, not the file refused)")
	_check(Progress.coins() == 0, "coins = \"lots\": default 0")
	_check(Progress.stat("wins") == 0 and Progress.stat("fights") == 7 and Progress.stat("kos") == 0, "stats: negative -> 0, \"7\" -> 7, a list dropped")
	_check(Progress.is_unlocked("jukebox") and (Progress._d["bought"] as Array).size() == 2, "bought: only strings, no duplicates")
	var rec := Progress.fighter_record("oldhand")
	_check(rec["cleared"] == true and int(rec["wins"]) == 0 and str(rec["rank"]) == "" and int(rec["best_score"]) == 0, "per-fighter record cleaned")
	_check(Progress.fighter_stamp("oldhand")["cleared"] == true and Progress.chosen_costume("oldhand") == 2, "stamp / costume calls work (costume 99 -> 2)")
	_check(Progress.album("gust_fan")["found"] == 0 and Progress.album("gust_fan")["used"] == 2 and Progress.album("bomb")["found"] == 0, "album cleaned")
	_check(Progress.weekly().size() > 0 and Progress.daily_friends("2026-01-01").size() == 1, "weekly / daily friends work")
	Progress.event("fight_end", {"fid": "oldhand", "won": true, "kos": 1, "dmg": 100, "items": 1, "mode": "versus", "fighters": 2, "humans": 1, "teams": 0, "secs": 30.0, "pc_win": false, "flawless": false, "boss": ""})
	Progress.give_item("gust_fan")
	_check(Progress.coins() > 0 and SaveFile.read_cfg(path)["state"] == "ok", "events and saving work after a wrong-typed load")

	# only some keys
	var m := ConfigFile.new()
	m.set_value("progress", "coins", 7)
	_put_cfg(path, m)
	_reload_progress()
	_check(Progress.coins() == 7 and Progress.done_count() == 0 and Progress.fighter_record("oldhand")["wins"] == 0, "missing keys: defaults for them")

	# huge lists
	var big: Array = []
	for i in 20000: big.append("item_%d" % i)
	var h := ConfigFile.new()
	h.set_value("progress", "coins", 9)
	h.set_value("progress", "bought", big)
	_put_cfg(path, h)
	_reload_progress()
	_check(Progress.coins() == 9 and (Progress._d["bought"] as Array).size() == SaveFile.MAX_ITEMS, "a 20000-entry list: capped at %d" % SaveFile.MAX_ITEMS)
	_put(path, ("[progress]\ncoins=1\n" + "x".repeat(SaveFile.MAX_CFG_BYTES + 10)).to_utf8_buffer())
	_put(path + ".bak", bak)
	_reload_progress()
	_check(Progress.coins() == 500, "a file over %d MB: refused, .bak used" % (SaveFile.MAX_CFG_BYTES / 1048576))

	# a file asking ConfigFile to build objects is refused (stamped or not); the same words inside a string are fine
	var evil := "[progress]\n\ncoins=123\nstats=Object(Node,\"name\":\"x\")\n"
	for stamped in [true, false]:
		_put(path, (SaveFile.stamp(evil) if stamped else evil).to_utf8_buffer())
		_put(path + ".bak", bak)
		_reload_progress()
		_check(Progress.coins() == 500, "Object(...) in the file (%s): refused, .bak used" % ("stamped" if stamped else "unstamped"))
	var fr := ConfigFile.new()
	fr.set_value("progress", "coins", 77)
	fr.set_value("progress", "daily_friends", {"2026-01-01": [{"name": "Object(Resource(", "score": 1, "wins": 0, "code": "x"}]})
	_put_cfg(path, fr)
	_reload_progress()
	_check(Progress.coins() == 77 and SaveFile.last_load == "ok", "\"Object(\" inside a friend's name: still loads")

	# a newer version's save: read, its unknown keys and version kept, a copy set aside
	var nv := ConfigFile.new()
	nv.set_value("progress", "version", 99)
	nv.set_value("progress", "coins", 300)
	nv.set_value("progress", "future_thing", {"a": 1})
	nv.set_value("future", "x", "kept")
	_put_cfg(path, nv)
	_reload_progress()
	_check(Progress.coins() == 300 and FileAccess.file_exists(path + ".v99"), "newer version: loads, a copy kept as .v99")
	Progress.give_coins(1, "")
	var after: ConfigFile = SaveFile.read_cfg(path)["cfg"]
	_check(int(after.get_value("progress", "version")) == 99 and after.get_value("progress", "future_thing") is Dictionary and str(after.get_value("future", "x")) == "kept", "newer version: saving keeps its version and unknown keys")
	_check(int(after.get_value("progress", "coins")) == 301, "newer version: and the coins")
	Progress.reset()

# ------------------------------------------------------------------ settings.cfg

func _settings() -> void:
	print("settings.cfg")
	var path := dir.path_join("settings.cfg")
	GameConfig.SETTINGS = path
	var kb0: Array = (LocalInput.kb[0] as Array).duplicate()
	GameConfig.vol_music = 3
	GameConfig.save_settings()
	GameConfig.vol_music = 4
	GameConfig.save_settings()
	_check(SaveFile.read_cfg(path)["state"] == "ok" and SaveFile.read_cfg(path + ".bak")["state"] == "ok", "saved with a .bak")
	var good := _bytes(path)
	var bak := _bytes(path + ".bak")
	GameConfig.vol_music = 9
	GameConfig._load_settings_file()
	_check(GameConfig.vol_music == 4, "reload: volume 4")
	for dmg in _damages(good):
		_put(path, dmg[1])
		_put(path + ".bak", bak)
		GameConfig.vol_music = 9
		GameConfig._load_settings_file()
		_check(GameConfig.vol_music == 3 and FileAccess.file_exists(path + ".bak") and _bad_count(path) >= 1, "%s: settings from the .bak, bad file kept aside" % dmg[0])
	_put(path, _random_bytes(400, 11))
	DirAccess.remove_absolute(path + ".bak")
	GameConfig.vol_music = 9
	GameConfig._load_settings_file()
	_check(GameConfig.vol_music == 9, "settings damaged, no .bak: the defaults stay")

	var w := ConfigFile.new()
	w.set_value("audio", "vol_music", "loud")
	w.set_value("audio", "vol_sfx", 6.0)
	w.set_value("audio", "vol_voice", -40)
	w.set_value("rules", "time", [1])
	w.set_value("rules", "items", NAN)
	w.set_value("controls", "keys_p1", ["a", "b", "c", "d", "e", "f", "g", "h"])
	w.set_value("controls", "keys_p2", 5)
	w.set_value("controls", "pad_p1", [1, 2])
	w.set_value("online", "recent", "x")
	w.set_value("online", "delay", 77)
	w.set_value("records", "char_wins", {"x": "y", "z": 2})
	w.set_value("records", "fights", "many")
	w.set_value("profile", "name", 5)
	w.set_value("profile", "language", ["zh"])
	w.set_value("video", "fullscreen", "yes")
	w.set_value("last", "stage", 100000)
	w.set_value("last", "p1", -7)
	w.set_value("future", "thing", "kept")
	w.set_value("meta", "version", 9)
	_put_cfg(path, w)
	GameConfig.vol_music = 9
	GameConfig.fullscreen = false
	GameConfig._load_settings_file()
	_check(GameConfig.vol_music == 9 and GameConfig.vol_sfx == 6 and GameConfig.vol_voice == 0, "volumes: a string ignored, 6.0 -> 6, -40 -> 0")
	_check(LocalInput.kb[0] == kb0 and (LocalInput.kb[1] as Array).size() == 8, "keys: a list of strings / a number ignored")
	_check(GameConfig.rules_time == 180 and GameConfig.net_delay == 0 and GameConfig.recent_hosts.is_empty(), "rules / online: bad values -> defaults")
	_check(GameConfig.rec["char_wins"] == {"z": 2} and int(GameConfig.rec["fights"]) >= 0, "records cleaned")
	_check(GameConfig.language == "" and GameConfig.fullscreen == false and GameConfig.last_stage <= 99, "profile / video / last cleaned")
	GameConfig.record_fight("oldhand", true, 10, 1)
	GameConfig.save_settings()
	var after: ConfigFile = SaveFile.read_cfg(path)["cfg"]
	_check(str(after.get_value("future", "thing", "")) == "kept" and int(after.get_value("meta", "version", 0)) == 9, "a newer version's unknown keys and version kept")
	_check(int(after.get_value("audio", "vol_music", -1)) == 9, "and the settings saved")

	# an older build's file (no mark, no sum)
	_put(path, "[audio]\nvol_music=2\n".to_utf8_buffer())
	GameConfig._load_settings_file()
	_check(GameConfig.vol_music == 2, "an unstamped (older build) settings file loads")
	GameConfig.vol_music = 10

# ------------------------------------------------------------------ replays and pins.cfg

func _replays() -> void:
	print("replays")
	var rdir := dir.path_join("replays") + "/"
	ReplayStore.DIR = rdir
	var n: int = FighterDB.defs.size()
	var s := Sim.new_match([0, 1 % n, 2 % n, 3 % n], 99, 2)
	var log: Array = []
	for i in 30: log.append(PackedByteArray([0, 0, 0, 0]))
	var info := {"mode": "versus", "stage": 2, "fighters": [FighterDB.defs[0]["id"], FighterDB.defs[1 % n]["id"], "", ""], "winner": 0, "rounds": 1, "wins": [1, 0, 0, 0]}
	var p1 := ReplayStore.save_fight(s, log, info)
	_check(p1 != "" and ReplayStore.load_replay(p1)["ok"] and not FileAccess.file_exists(p1 + ".tmp"), "a replay saves (atomically) and loads")
	var good := _bytes(p1)
	ReplayStore.save_match(p1, [{"start": s, "log": ReplayStore.flat_log(log + log), "checks": {}}], info)
	_check(ReplayStore.load_replay(p1)["ok"] and (ReplayStore.load_replay(p1)["segs"][0]["log"] as PackedByteArray).size() == 240, "overwriting a replay (rename over the old file) works")
	for dmg in _damages(good):
		if dmg[0] == "one byte changed": continue   # (replays: a changed input byte is caught while it plays, by its checks)
		_put(p1, dmg[1])
		var rows := ReplayStore.list()
		var r := ReplayStore.load_replay(p1)
		_check(rows.size() == 1 and not rows[0]["ok"] and not r["ok"], "%s replay: listed as damaged, won't play" % dmg[0])
	var junk_heads := [{"format": "x", "fighters": 5, "stage": [1], "wins": "x", "clip": "maybe", "rounds": "3", "segs": {}, "ticks": NAN, "date": [], "winner": "no"},
		{"format": 2, "fighters": [[], {}, 3], "kinds": 7, "mode": 12}]
	for hd in junk_heads:
		_put(p1, SaveFile.var_bytes({"head": hd, "segs": "no"}))
		var rows2 := ReplayStore.list()
		var hh: Dictionary = rows2[0]["head"]
		var txt := ReplayStore.describe(hh) + ReplayStore.rounds_text(hh)
		_check(rows2.size() == 1 and not rows2[0]["ok"] and txt != "" and not ReplayStore.load_replay(p1)["ok"] and ClipExport.offer(hh) == false, "wrong-typed replay header: listed, described, won't play")
	_put(p1, good)
	var hd0: Dictionary = ReplayStore._read(p1)["head"]
	_check(ReplayStore._why_not(hd0) == "", "(the good header plays on this build)")
	_put(p1, SaveFile.var_bytes({"head": hd0, "segs": [{"start": "x"}, 5]}))
	_check(not ReplayStore.load_replay(p1)["ok"], "segments of the wrong type: damaged")
	var bad_st := ReplayStore.state_to_dict(s)
	for k in bad_st.keys():
		if bad_st[k] is Array: bad_st[k] = 5
	_put(p1, SaveFile.var_bytes({"head": hd0, "segs": [{"start": bad_st, "sum": s.checksum(), "log": PackedByteArray()}]}))
	_check(not ReplayStore.load_replay(p1)["ok"], "a start state with wrong types: damaged")
	_put(p1, SaveFile.var_bytes({"head": hd0, "segs": [{"start": ReplayStore.state_to_dict(s), "sum": s.checksum(), "log": "x"}]}))
	_check(not ReplayStore.load_replay(p1)["ok"], "a log of the wrong type: damaged")

	# pins.cfg
	_put(p1, good)
	ReplayStore.set_pinned(p1, true)
	ReplayStore.mark_broken(p1, "test")
	_check(ReplayStore.is_pinned(p1) and SaveFile.read_cfg(rdir + "pins.cfg.bak")["state"] == "ok", "pins.cfg saved with a .bak")
	_put(rdir + "pins.cfg", _random_bytes(200, 5))
	_check(ReplayStore.is_pinned(p1), "pins.cfg damaged: the pin comes back from the .bak")
	_put(rdir + "pins.cfg", _random_bytes(200, 6))
	DirAccess.remove_absolute(rdir + "pins.cfg.bak")
	_check(not ReplayStore.is_pinned(p1) and ReplayStore.list().size() == 1, "pins.cfg and .bak damaged: nothing pinned, the list still works")
	ReplayStore.DIR = "user://replays/"

# ------------------------------------------------------------------ disk full / read-only / no user dir

func _write_failures() -> void:
	print("writes that fail")
	var blocker := dir.path_join("not_a_folder")
	_put(blocker, "x".to_utf8_buffer())   # (a file where the save folder should be: every write under it fails)
	SaveFile._write_noted = false
	var nn := SaveFile.notes.size()
	OS.set_environment("PROGRESS_FILE", blocker.path_join("progress.cfg"))
	_reload_progress()
	Progress.give_coins(50, "")
	Progress.give_coins(50, "")
	_check(Progress.coins() >= 100, "progress can't be written: the game carries on (coins in memory: %d)" % Progress.coins())
	GameConfig.SETTINGS = blocker.path_join("settings.cfg")
	GameConfig.save_settings()
	ReplayStore.DIR = blocker.path_join("replays") + "/"
	var n: int = FighterDB.defs.size()
	var p := ReplayStore.save_fight(Sim.new_match([0, 1 % n, 2 % n, 3 % n], 5, 2), [PackedByteArray([0, 0, 0, 0])], {"mode": "versus"})
	_check(p == "", "a replay that can't be written: \"\" (no crash)")
	var cant := 0
	for i in range(nn, SaveFile.notes.size()):
		if str(SaveFile.notes[i][0]) == "CAN'T SAVE": cant += 1
	_check(cant == 1, "the \"can't save\" note shows once (%d)" % cant)
	ReplayStore.DIR = "user://replays/"

	# a read-only folder (skipped where permissions don't apply: Windows, or root)
	var ro := dir.path_join("readonly")
	DirAccess.make_dir_recursive_absolute(ro)
	var rp := ro.path_join("progress.cfg")
	var c := ConfigFile.new()
	c.set_value("progress", "coins", 40)
	SaveFile.save_cfg(c, rp, false)
	if OS.get_name() != "Windows" and OS.execute("chmod", ["555", ro]) == 0:
		OS.set_environment("PROGRESS_FILE", rp)
		_reload_progress()
		var can_write := FileAccess.open(ro.path_join("probe"), FileAccess.WRITE) != null
		if can_write:
			print("  (read-only folder: skipped, permissions don't apply to this user)")
			DirAccess.remove_absolute(ro.path_join("probe"))
		else:
			Progress.give_coins(5, "")
			_check(Progress.coins() >= 45 and int((SaveFile.read_cfg(rp)["cfg"] as ConfigFile).get_value("progress", "coins")) == 40, "read-only folder: carries on, the old file untouched (coins %d: 45 plus any reward the first coins earn; file %s)" % [Progress.coins(), str((SaveFile.read_cfg(rp)["cfg"] as ConfigFile).get_value("progress", "coins")) if SaveFile.read_cfg(rp)["state"] == "ok" else SaveFile.read_cfg(rp)["state"]])
		OS.execute("chmod", ["755", ro])
	Progress.reset()
	OS.set_environment("PROGRESS_FILE", "")
	GameConfig.SETTINGS = "user://settings.cfg"
