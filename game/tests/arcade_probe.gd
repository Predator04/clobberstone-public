extends SceneTree
## Arcade run with a CPU standing in for the player (seat 1 at ARC_LEVEL, default 0.55 = a fair player): plays the
## whole Arcade (route doors take ARC_ROUTE, default 0; continues always taken) and prints each stage's tries and
## minutes, then the total. Headless: godot --headless --path . --fixed-fps 60 --script res://tests/arcade_probe.gd -- --arcade
## (add --rules-cpu=N to the game args for another difficulty, if the game takes it).
var frame := 0
var main: Node = null
var bot: CpuBot = null
var stage_seen := 0
var stage_start := 0.0
var tries := 1
var rt := 0.0
var lines: PackedStringArray = []
var last_round := -1
var rounds_lost := 0
var cur_stage := 0

func _initialize():
	change_scene_to_file("res://view/main.tscn")

func _process(d: float) -> bool:
	frame += 1
	rt += d
	if main == null:
		main = current_scene
		return false
	if main.get("state") == null: return false
	var lv := float(OS.get_environment("ARC_LEVEL")) if OS.get_environment("ARC_LEVEL") != "" else 0.55
	if bot == null:
		bot = CpuBot.new(0, 99)
		bot.level = lv
	main.slots[0]["kind"] = "cpu"   # (main reads seat 1's input from its bot only when the seat is a CPU)
	if not main.bots.has(0) or main.bots[0] != bot:
		main.bots[0] = bot   # (each round rebuilds the bots from the seats: put the stand-in back)
	bot.level = lv   # (the Arcade's ramp sets every bot's level each fight)
	if main.choosing_route:
		main._pick_route(int(OS.get_environment("ARC_ROUTE")) if OS.get_environment("ARC_ROUTE") != "" else 0)
	if main.continue_layer != null and main.continue_t > 1.0:
		tries += 1
		main.continue_layer.queue_free()
		main.continue_layer = null
		if main.hud != null: main.hud.visible = true
	var st: int = main.arcade_stage
	if st != stage_seen:
		if stage_seen > 0:
			lines.append("  stage %d (%s): %d tr%s, %.1f min" % [stage_seen, Stage.STAGES[cur_stage][0], tries, "y" if tries == 1 else "ies", (rt - stage_start) / 60.0])
		if st > main.FINAL_ARCADE and OS.get_environment("ARC_WAIT_ENDING") != "":
			pass   # ARC_WAIT_ENDING=1: run on until the ending opens (its progression events), see below
		elif st == 0 or st > main.FINAL_ARCADE:
			lines.append("ARCADE %s at player level %.2f: %.1f min total" % ["CLEARED" if st > main.FINAL_ARCADE else "GAME OVER", lv, rt / 60.0])
			print("\n".join(lines))
			quit()
			return false
		stage_seen = st
		stage_start = rt
		tries = 1
	if main.state != null: cur_stage = clampi(main.state.stage_id, 0, Stage.STAGES.size() - 1)
	if main.ending_layer != null:
		lines.append("  stage %d (%s): %d tr%s, %.1f min" % [stage_seen, Stage.STAGES[cur_stage][0], tries, "y" if tries == 1 else "ies", (rt - stage_start) / 60.0])
		lines.append("ARCADE CLEARED at player level %.2f: %.1f min total" % [lv, rt / 60.0])
		print("\n".join(lines))
		quit()
	if rt > 3600:
		lines.append("TIMED OUT at stage %d" % st)
		print("\n".join(lines))
		quit()
	return false
