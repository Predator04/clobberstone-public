extends SceneTree
## Daily Brawl run with a CPU standing in for the player (like tests/arcade_probe.gd): plays today's run and prints
## how it went. godot --headless --path . --fixed-fps 60 --script res://tests/daily_probe.gd -- --daily
## (PROGRESS_CPU_P1=1 PROGRESS_LOG=1 PROGRESS_FILE=/tmp/x.cfg to see the progression events it fires).
var main: Node = null
var bot: CpuBot = null
var rt := 0.0
var party_seen := {}   # party mode (Sim.PARTY_*) -> P1's most points seen in it (a Daily party fight)

func _initialize():
	change_scene_to_file("res://view/main.tscn")

func _process(d: float) -> bool:
	rt += d
	if main == null:
		main = current_scene
		return false
	if not is_instance_valid(main) or main.get("state") == null: return false
	if bot == null:
		bot = CpuBot.new(0, 99)
	bot.level = float(OS.get_environment("ARC_LEVEL")) if OS.get_environment("ARC_LEVEL") != "" else 0.7
	main.slots[0]["kind"] = "cpu"
	if not main.bots.has(0) or main.bots[0] != bot: main.bots[0] = bot
	var st: SimState = main.state
	if Sim.party_on(st): party_seen[st.party] = maxi(int(party_seen.get(st.party, 0)), Sim.party_points(st, 0))
	if main.survival_over_at >= 0.0 or rt > 1800:
		if not party_seen.is_empty(): print("DAILY party fights (mode: P1 points): ", party_seen)
		print("DAILY %s: %d wins, score %d, plan %s" % ["CLEARED" if main.survival_wins >= Progress.DAILY_FIGHTS else "OVER", main.survival_wins, main.arcade_score, str(main.daily)])
		quit()
	return false
