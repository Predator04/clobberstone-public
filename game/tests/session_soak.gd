extends SceneTree
## Long-session soak of the REAL game (menu.tscn / main.tscn, every view), not just the sim: a couch party playing for
## hours. Each cycle: menu -> QUICK FIGHT -> REMATCH xN -> Versus in each party mode (1..3, via the saved rules) ->
## Arcade (a few fights, route pick) -> Adventure (a few map nodes, ADV_AUTO) -> Training -> back to the menu.
## P1 is handed to a CpuBot once each fight scene is up (PROGRESS_CPU_P1=1 so progress / challenges still count).
## After every cycle, back on the menu, it logs static memory, objects, nodes, orphan nodes, resources and the wall
## time per simulated minute, then checks the growth from cycle 1 to the last cycle.
## Saves go to scratch files (user://soak_*), never the player's.
## usage: timeout 4000 godot --headless --path . --fixed-fps 60 --script res://tests/session_soak.gd
##   SOAK_CYCLES=N (default 6: ~3.5 play-hours, ~35-40 min wall)  SOAK_REMATCH=N (QUICK FIGHT rematches, default 2)  SOAK_ARCADE=N (fights, default 3)
##   SOAK_ADV=N (Adventure nodes, default 3)  SOAK_TRAIN=S (Training seconds, default 60)
##   SOAK_FIGHT_CAP=S (end any fight by its clock after S simulated seconds, default 0 = let it play out)
##   SOAK_ORPHANS=1 (print_orphan_nodes() after each cycle)  SOAK_CACHED=1 (res:// files still loaded, new ones listed)
##   SOAK_PHASES=quick,versus,arcade,adventure,training (a subset, to narrow something down)
## Exit code 1 if a growth limit is broken over the second half of the run (see _verdict), or a mode got stuck.

var cycles := 6
var rematches := 2
var arcade_fights := 3
var adv_nodes := 3
var train_secs := 60
var fight_cap := 0
var dump_orphans := false
var dump_cached := false
var phases: PackedStringArray = PackedStringArray(["quick", "versus", "arcade", "adventure", "training"])
var _cached_before: Dictionary = {}

var frames := 0             # process frames since the start (1/60 s of play each at --fixed-fps 60)
var t0_ms := 0
var rows: Array = []        # per cycle: [cycle, play_min, wall_s, ms_per_min, mem_mb, objects, nodes, orphans, resources]
var phase := ""
var phase_frames := 0
var problems: Array[String] = []

func _initialize() -> void:
	cycles = _env_int("SOAK_CYCLES", 6)
	rematches = _env_int("SOAK_REMATCH", 2)
	arcade_fights = _env_int("SOAK_ARCADE", 3)
	adv_nodes = _env_int("SOAK_ADV", 3)
	train_secs = _env_int("SOAK_TRAIN", 60)
	fight_cap = _env_int("SOAK_FIGHT_CAP", 0)
	dump_orphans = OS.get_environment("SOAK_ORPHANS") == "1"
	dump_cached = OS.get_environment("SOAK_CACHED") == "1"
	if OS.get_environment("SOAK_PHASES") != "": phases = OS.get_environment("SOAK_PHASES").split(",")
	# scratch saves: the soak never touches the player's settings, progress or replays
	OS.set_environment("PROGRESS_FILE", "user://soak_progress.cfg")
	OS.set_environment("PROGRESS_CPU_P1", "1")
	OS.set_environment("ADV_AUTO", "1")
	GameConfig.SETTINGS = "user://soak_settings.cfg"
	ReplayStore.DIR = "user://soak_replays/"
	_run()

func _env_int(k: String, d: int) -> int:
	var v := OS.get_environment(k)
	return int(v) if v != "" else d

func _frame() -> void:
	await process_frame
	frames += 1
	phase_frames += 1

func _wait(n: int) -> void:
	for i in n: await _frame()

func _scene_is(path: String) -> bool:
	return current_scene != null and current_scene.scene_file_path == path

func _wait_scene(path: String) -> Node:
	var guard := 0
	while not _scene_is(path):
		await _frame()
		guard += 1
		if guard > 3000:
			problems.append("%s: never reached %s" % [phase, path])
			return null
	return current_scene

func _snapshot(cycle: int) -> void:
	var play_min := frames / 3600.0
	var wall_s := (Time.get_ticks_msec() - t0_ms) / 1000.0
	var prev: Array = rows[rows.size() - 1] if not rows.is_empty() else [0, 0.0, 0.0]
	var dmin: float = play_min - float(prev[1])
	var ms_per_min: float = (wall_s - float(prev[2])) * 1000.0 / dmin if dmin > 0.0 else 0.0
	var r := [cycle, play_min, wall_s, ms_per_min,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))]
	rows.append(r)
	print("SOAK| cycle %d  play %.1f min  wall %.0f s  %.0f ms/play-min  mem %.1f MB  objects %d  nodes %d  orphans %d  resources %d" % r)
	if dump_cached: _cached_diff(cycle)
	if dump_orphans and cycle > 0:
		print("SOAK| orphan nodes after cycle %d:" % cycle)
		Node.print_orphan_nodes()

## SOAK_CACHED=1: which res:// files are still loaded (ResourceLoader's cache) back on the menu, as a change from the
## last cycle: something that only ever grows here is held by a static cache or a leak.
func _cached_diff(cycle: int) -> void:
	var now := {}
	_scan_cached("res://assets/", now)
	_scan_cached("res://data/", now)
	var added: Array = []
	var gone := 0
	for k in now: if not _cached_before.has(k): added.append(k)
	for k in _cached_before: if not now.has(k): gone += 1
	print("SOAK| cached res:// files: %d (+%d, -%d)" % [now.size(), added.size(), gone])
	if cycle > 0:
		added.sort()
		for k in added.slice(0, 40): print("SOAK|   + ", k)
	_cached_before = now

	# background loads (load_threaded_request) nothing collected: each holds a load token and its resource until
	# someone calls load_threaded_get (at exit: "ObjectDB instances were leaked")
	var pending := {}
	_scan_cached("res://assets/", pending, true)
	var names: Array = pending.keys()
	names.sort()
	print("SOAK| background loads never collected: %d %s" % [names.size(), str(names.slice(0, 12))])

func _scan_cached(dir: String, out: Dictionary, pending := false) -> void:
	for d in DirAccess.get_directories_at(dir): _scan_cached(dir + d + "/", out, pending)
	for f in DirAccess.get_files_at(dir):
		var p := dir + f.trim_suffix(".import").trim_suffix(".remap")
		if pending:
			var st := ResourceLoader.load_threaded_get_status(p)
			if st == ResourceLoader.THREAD_LOAD_LOADED or st == ResourceLoader.THREAD_LOAD_IN_PROGRESS: out[p] = true
		elif ResourceLoader.has_cached(p): out[p] = true

func _run() -> void:
	await process_frame
	t0_ms = Time.get_ticks_msec()
	GameConfig.load_settings()
	GameConfig.rules_time = 90
	GameConfig.save_settings()
	change_scene_to_file("res://view/menu.tscn")
	phase = "boot"
	await _wait_scene("res://view/menu.tscn")
	await _wait(120)
	_snapshot(0)
	for c in range(1, cycles + 1):
		await _cycle(c)
		await _wait_scene("res://view/menu.tscn")
		await _wait(120)   # (queued frees and deferred calls settle)
		_snapshot(c)
	_verdict()

func _menu() -> Node:
	var m: Node = await _wait_scene("res://view/menu.tscn")
	await _wait(45)
	return current_scene

func _cycle(c: int) -> void:
	var menu: Node = null
	var main: Node = null
	# QUICK FIGHT, then REMATCH (the same fighters, stage and rules) a few times
	if phases.has("quick"):
		phase = "quick"
		menu = await _menu()
		menu.call("_pick_mode", "quick")
		main = await _fight_scene()
		for r in rematches + 1:
			await _play_match(main, "REMATCH" if r < rematches else "MAIN MENU")
	# Versus in each party mode (the saved rules, as the rules screen writes them); the last one goes back to the
	# fighter select (CHANGE FIGHTERS) before the menu
	for party in (range(1, Sim.PARTY_NAMES.size()) if phases.has("versus") else []):
		phase = "versus party %d" % party
		GameConfig.rules_party = party
		GameConfig.save_settings()
		menu = await _menu()
		menu.set("mode", "versus")
		menu.call("_show_select")
		await _wait(60)
		menu.call("_launch")
		main = await _fight_scene()
		await _play_match(main, "CHANGE FIGHTERS" if party == Sim.PARTY_NAMES.size() - 1 else "MAIN MENU")
	GameConfig.rules_party = 0
	GameConfig.save_settings()
	if _scene_is("res://view/menu.tscn"):   # (on the fighter select now: back out to the title the way a player would)
		await _wait(60)
		GameConfig.menu_return = ""
		change_scene_to_file("res://view/menu.tscn")
		await _wait(2)
	# Arcade: a few fights (the road choice after the first), then out
	if phases.has("arcade"): await _arcade()
	if phases.has("adventure"): await _adventure()
	if phases.has("training"): await _training()
	phase = "menu"

func _arcade() -> void:
	phase = "arcade"
	var menu: Node = await _menu()
	var main: Node = null
	menu = await _menu()
	menu.set("mode", "arcade")
	menu.set("arcade_remix", false)
	menu.call("_launch")
	main = await _fight_scene()
	await _play_arcade(main)

## Adventure: the map (ADV_AUTO picks for us), a few nodes, then out
func _adventure() -> void:
	phase = "adventure"
	var menu: Node = await _menu()
	var main: Node = null
	menu.set("mode", "adventure")
	menu.call("_launch")
	main = await _fight_scene()
	await _play_adventure(main)

## Training: a minute on the dummy, then out
func _training() -> void:
	phase = "training"
	var menu: Node = await _menu()
	var main: Node = null
	menu.set("mode", "training")
	menu.call("_launch")
	main = await _fight_scene()
	await _wait(train_secs * 60)
	if is_instance_valid(main): main.call("_leave_to_title")

## Counts inside one fight scene (QUICK FIGHT's rematches reuse it: views, HUD, fx must not pile up there).
func _in_scene(what: String) -> void:
	print("SOAK|     %s: nodes %d  objects %d  orphans %d  resources %d  mem %.1f MB" % [what,
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])

## The fight scene is up: hand P1 to a CPU (the seat stays P1 for the HUD, progress and challenges).
func _fight_scene() -> Node:
	var main: Node = await _wait_scene("res://view/main.tscn")
	if main == null: return null
	_cpu_p1(main)
	phase_frames = 0
	print("SOAK|   %s  (play %.1f min, wall %.0f s)" % [phase, frames / 3600.0, (Time.get_ticks_msec() - t0_ms) / 1000.0])
	return main

func _cpu_p1(main: Node) -> void:
	var slots: Array = main.get("slots")
	slots[0]["kind"] = "cpu"
	var bots: Dictionary = main.get("bots")
	if main.get("state") != null and not bots.has(0):
		var b := CpuBot.new(0, 1234 + frames % 977)
		b.level = 0.6
		bots[0] = b

## A fight going on too long (SOAK_FIGHT_CAP): run its clock out.
func _cap(main: Node, since: int) -> void:
	if fight_cap <= 0 or phase_frames - since < fight_cap * 60: return
	var s: SimState = main.get("state")
	if s != null and s.time_limit > 0 and s.round_over == 0 and s.fight_timer < s.time_limit - 2: s.fight_timer = s.time_limit - 2

## Plays a Versus / QUICK FIGHT match until it's decided, then presses `choice` on the after-match menu.
func _play_match(main: Node, choice: String) -> void:
	var since := phase_frames
	var round_seen := -1
	while is_instance_valid(main) and _scene_is("res://view/main.tscn"):
		await _frame()
		var s: SimState = main.get("state")
		if s == null: continue
		if s.round_no != round_seen:
			round_seen = s.round_no
			since = phase_frames
		_cap(main, since)
		if phase_frames > 60 * 60 * 30:
			problems.append("%s: a match ran 30 minutes" % phase)
			main.call("_leave_to_title")
			return
		var buttons: Array = main.get("match_buttons")
		if buttons.is_empty() or not is_instance_valid(buttons[0]) or (buttons[0] as Button).disabled: continue
		await _wait(90)   # (the results screen is read)
		_in_scene("%s, match decided" % phase)
		buttons = main.get("match_buttons")
		for b in buttons:
			if is_instance_valid(b) and (b as Button).text.to_upper().contains(choice):
				(b as Button).pressed.emit()
				break
		await _wait(2)
		if choice == "REMATCH":
			_cpu_p1(main)
			return
		return
	problems.append("%s: left the fight scene unexpectedly" % phase)

func _play_arcade(main: Node) -> void:
	var stage := 1
	var fought := 0
	var since := phase_frames
	while is_instance_valid(main) and _scene_is("res://view/main.tscn"):
		await _frame()
		if bool(main.get("choosing_route")):
			await _wait(60)
			main.call("_pick_route", randi() % 2)
			continue
		var cont: Variant = main.get("continue_layer")
		var a_stage: int = int(main.get("arcade_stage"))
		if a_stage != stage:
			stage = a_stage
			fought += 1
			since = phase_frames
			_cpu_p1(main)
		if cont != null or float(main.get("game_over_at")) >= 0.0 or fought >= arcade_fights or a_stage == 0:
			await _wait(90)
			if is_instance_valid(main): main.call("_leave_to_title")
			return
		if main.get("state") != null: _cap(main, since)
		if phase_frames > 60 * 60 * 30:
			problems.append("arcade: ran 30 minutes")
			main.call("_leave_to_title")
			return

func _play_adventure(main: Node) -> void:
	var last: Object = null
	var nodes := 0
	var since := phase_frames
	var idle := 0
	while is_instance_valid(main) and _scene_is("res://view/main.tscn"):
		await _frame()
		var s: Object = main.get("state")
		if s != null and s != last:
			last = s
			nodes += 1
			since = phase_frames
			_cpu_p1(main)
		if s != null: _cap(main, since)
		var amap: Node = main.get("adv_map")
		var on_map: bool = amap != null and amap.visible
		idle = idle + 1 if on_map and not (amap.get("auto_action") as Callable).is_valid() else 0
		if (nodes > adv_nodes and on_map) or idle > 600:   # (enough nodes, or the run's summary is up)
			await _wait(60)
			if is_instance_valid(main): main.call("_leave_to_title")
			return
		if phase_frames > 60 * 60 * 30:
			problems.append("adventure: ran 30 minutes")
			main.call("_leave_to_title")
			return

## Growth per cycle over the second half of the run: the first cycles fill the caches that are meant to stay (every
## fighter's model and retargeted clips, the stage / item / Adventure pictures, as each is first seen), so the
## growth that matters is what still goes on once each mode has been played a couple of times.
func _verdict() -> void:
	print("SOAK| cycle,play_min,wall_s,ms_per_play_min,mem_mb,objects,nodes,orphans,resources")
	for r in rows: print("SOAK| %d,%.1f,%.0f,%.0f,%.1f,%d,%d,%d,%d" % r)
	if rows.size() >= 4:
		for from in [1, rows.size() / 2]:
			var a: Array = rows[from]
			var b: Array = rows[rows.size() - 1]
			var n: float = b[0] - a[0]
			print("SOAK| growth per cycle (cycle %d -> %d): mem %+.2f MB  objects %+.0f  nodes %+.0f  orphans %+.0f  resources %+.0f  ms/play-min %+.0f" % [
				a[0], b[0], (b[4] - a[4]) / n, (b[5] - a[5]) / n, (b[6] - a[6]) / n, (b[7] - a[7]) / n, (b[8] - a[8]) / n, (b[3] - a[3]) / n])
			if from == 1: continue
			if (b[6] - a[6]) / n > 5: problems.append("nodes grow %.0f per cycle" % ((b[6] - a[6]) / n))
			if (b[7] - a[7]) / n > 2: problems.append("orphan nodes grow %.0f per cycle" % ((b[7] - a[7]) / n))
			if (b[5] - a[5]) / n > 100: problems.append("objects grow %.0f per cycle" % ((b[5] - a[5]) / n))
			if (b[8] - a[8]) / n > 20: problems.append("resources grow %.0f per cycle" % ((b[8] - a[8]) / n))
			if (b[4] - a[4]) / n > 8.0: problems.append("memory grows %.1f MB per cycle" % ((b[4] - a[4]) / n))
			if float(b[3]) > float(a[3]) * 1.5 and float(b[3]) - float(a[3]) > 2000: problems.append("slowing down: %.0f -> %.0f ms per play-minute" % [a[3], b[3]])
	for p in problems: print("SOAK| PROBLEM: ", p)
	print("SESSION SOAK: ", "OK" if problems.is_empty() else "%d PROBLEMS" % problems.size())
	for f in ["soak_progress.cfg", "soak_progress.cfg.bak", "soak_settings.cfg", "soak_settings.cfg.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	quit(1 if not problems.is_empty() else 0)
