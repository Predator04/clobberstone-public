extends SceneTree
## CAPTIONS (view/captions.gd): a voice line played through Sfx shows its text, with the setting's filter.
## godot --headless --path . --script res://tests/captions_test.gd        (exit 1 on a failure)
var sfx: Sfx
var caps: Captions
var step := 0
var fails := 0

func _initialize() -> void:
	sfx = Sfx.new()
	root.add_child(sfx)
	caps = Captions.new()
	root.add_child(caps)
	caps.listen(sfx)

func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _process(_d: float) -> bool:
	step += 1
	match step:
		2:
			GameConfig.captions = 0
			sfx.announce("knockout")
			sfx.say(0, "zazzy", "heavy", 3)
			_check(caps.shown().is_empty(), "OFF: nothing shown")
		3:
			GameConfig.captions = 1
			sfx.announce("knockout")
			sfx.say(1, "zazzy", "heavy", 3)
			_check(caps.shown() == ["Knockout!"], "ANNOUNCER: the announcer's line only  %s" % [caps.shown()])
		4:
			GameConfig.captions = 2
			sfx.say(2, "zazzy", "heavy", 3)
			var s := caps.shown()
			var ok: bool = s.size() == 2 and s[1] in ["Signed for!", "Zap!", "Return to sender!"]
			_check(ok, "ALL: the fighter's line too  %s" % [s])
			var row: HBoxContainer = caps.box.get_child(caps.box.get_child_count() - 1).get_child(0)
			_check((row.get_child(0) as Label).text == "ZAZZY: ", "speaker name  '%s'" % (row.get_child(0) as Label).text)
			_check((row.get_child(0) as Label).get_theme_color("font_color").is_equal_approx(FighterView.player_color(2).lerp(Color.WHITE, 0.15)), "speaker in P3's colour")
			_check(Captions.text_of("announcer", "go") == "Let's rumble!", "text table: announcer")
			_check(Captions.text_of("zazzy", "zazzy/intro_1") == "Special delivery, and it's addressed to your face!", "text table: fighter")
			# every voice file on disk has a caption
			var missing: Array = []
			for f in DirAccess.get_files_at("res://assets/voice/"):
				var b := f.trim_suffix(".import").trim_suffix(".remap")
				if b.ends_with(".wav") and Captions.text_of("announcer", b.get_basename()) == "": missing.append(b)
			for dir in DirAccess.get_directories_at("res://assets/voice/"):
				for f in DirAccess.get_files_at("res://assets/voice/" + dir):
					var b := f.trim_suffix(".import").trim_suffix(".remap")
					if b.ends_with(".wav") and Captions.text_of(dir, dir + "/" + b.get_basename()) == "": missing.append(dir + "/" + b)
			_check(missing.is_empty(), "every voice file has a caption  %s" % [missing])
			GameConfig.language = "zh_CN"
			GameConfig.apply_language()
			sfx.announce("perfect")
		5:
			var row: HBoxContainer = caps.box.get_child(caps.box.get_child_count() - 1).get_child(0)
			var t := (row.get_child(1) as Label).text
			_check(t == "完美！", "zh_CN caption  '%s'" % t)
			_check((row.get_child(0) as Label).text == "解说：", "zh_CN speaker  '%s'" % (row.get_child(0) as Label).text)
			_check(caps.shown().size() <= Captions.MAX_LINES, "at most %d lines" % Captions.MAX_LINES)
		6:
			GameConfig.captions = 0
		8:
			_check(not caps.box.visible, "OFF hides lines already up")
			print("CAPTIONS TEST: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
			GameConfig.captions = 0
			sfx.free()
			caps.free()
		9:
			quit(1 if fails > 0 else 0)
	return false
