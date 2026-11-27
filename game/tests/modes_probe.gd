extends SceneTree
## Headless walk through the modes developer's game-side wiring (main.gd): the co-op Remix Arcade ladder (stage order,
## mutators, team pairs, P2 kept, the Remix Gauntlet / Colossus / Idol) and a Versus KO race. No fighting: each step
## calls main's own fight-over / route code and checks the next fight's SimState.
## usage: godot --headless --path . --fixed-fps 60 --script res://tests/modes_probe.gd -- --arcade --remix --coop --p2=3
##        godot --headless --path . --fixed-fps 60 --script res://tests/modes_probe.gd -- --solo --respawn=1 --time=90
##        godot --headless --path . --fixed-fps 60 --script res://tests/modes_probe.gd -- --quick --p1=2 --solo --stage=-1 --first-hint
##        godot --headless --path . --fixed-fps 60 --script res://tests/modes_probe.gd -- --solo --party=2 --stage=2   (1 Stone Keeper, 2 King of the Hill, 3 Bomb Tag)
var main: Node = null
var frame := 0
var fails := 0

func _initialize():
	change_scene_to_file("res://view/main.tscn")

func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok: fails += 1

func _process(_d: float) -> bool:
	frame += 1
	if main == null:
		main = current_scene
		return false
	if main.get("state") == null or frame < 5: return false
	if int(main.arcade_stage) > 0: _arcade()
	elif main.quick_fight: _quick()
	elif GameConfig.rules_party > 0: _party()
	else: _ko_race()
	print("MODES PROBE: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
	return true

func _teams(s: SimState) -> Array:
	var out := []
	for f in s.fighters: out.append(f[D.F_TEAM])
	return out

func _arcade() -> void:
	var s: SimState = main.state
	var coop: bool = main.arcade_coop
	var remix: bool = main.remix
	var p2: int = main.slots[1]["char"]
	print("arcade: remix=%s coop=%s p2=%d" % [remix, coop, p2])
	_check(s.stage_id == (main.REMIX_ROUTE[0] if remix else main.arcade_route[0]), "stage 1 on %s" % Stage.STAGES[s.stage_id][0])
	if coop: _check(s.team_pairs == 1 and s.teams == 1 and _teams(s) == [0, 0, 1, 1] and main.slots[1]["kind"] == "human", "co-op: P1 + P2 against two CPUs %s" % str(_teams(s)))
	for stage in range(2, main.FINAL_ARCADE + 1):
		main._arcade_fight_over(true)
		if main.choosing_route: main._pick_route(1)
		s = main.state
		var what: String = "Idol" if Boss.is_idol(s) else ("Colossus" if Boss.active(s) else ("Gauntlet" if Mobs.active(s) else "FFA " + Stage.STAGES[s.stage_id][0]))
		print("stage %d: %s  mutators=%d remix=%d teams=%s chars=%s" % [main.arcade_stage, what, s.mutators, s.remix, str(_teams(s)), str(s.chars)])
		_check(main.arcade_stage == stage, "on stage %d" % stage)
		if coop: _check(int(main.slots[1]["char"]) == p2 and main.slots[1]["kind"] == "human" and s.chars[1] == p2, "P2 keeps their fighter")
		if stage == main._colossus_at(): _check(Boss.active(s) and not Boss.is_idol(s) and s.chars[2] == -1, "the Colossus at %d" % stage)
		if stage == main._gauntlet_at():
			_check(Mobs.active(s) and s.mob_left == (Mobs.WAVES_REMIX[0] if remix else Mobs.WAVES[0]), "the Gauntlet at %d (first wave %d)" % [stage, s.mob_left])
		if stage == main.FINAL_ARCADE: _check(Boss.is_idol(s) and s.remix == (1 if remix else 0), "the Idol, remix=%d" % s.remix)
		if main.ARCADE_FFA.has(stage):
			var want: int = int(main.REMIX_MUTATORS.get(stage, 0)) if remix else 0
			_check(s.mutators == want, "mutators %d (want %d)" % [s.mutators, want])
			if coop: _check(s.team_pairs == 1 and _teams(s) == [0, 0, 1, 1], "co-op pairs in the free-for-all")
			if remix: _check(s.stage_id == main.arcade_route[main.ARCADE_FFA.find(stage)], "remix route stage %s" % Stage.STAGES[s.stage_id][0])
	# the Idol's third phase shows up in this match when the Remix is on
	if remix:
		s.boss[Boss.B_HP] = Boss.IDOL_HP / 4
		s.countdown = 0
		for i in 3: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
		_check(Boss.phase3(s) and s.boss[Boss.B_P3] == 1, "Sunfall begins below a third of the Idol's life")
		main.boss_view.update(s, 1.0, 0.016)
	print("levels now: ", main.bots.keys().map(func(k): return "%d=%.2f" % [k, main.bots[k].level]))

func _ko_race() -> void:
	var s: SimState = main.state
	print("versus: respawn=%d time_limit=%d ghosts=%d" % [s.respawn, s.time_limit, s.ghosts])
	_check(s.respawn == (1 if GameConfig.rules_respawn else 0), "the KO race rule reaches the sim")
	_check(not Sim.ghosts_on(s) if s.respawn == 1 else true, "no ghosts in a KO race")
	if s.respawn == 1:
		s.countdown = 0
		s.fighters[1][D.F_HP] = 0
		Sim._set_state(s.fighters[1], D.S_KO)
		for i in Sim.RESPAWN_DELAY + 3: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
		_check(s.fighters[1][D.F_STATE] != D.S_KO and s.fighters[1][D.F_HP] > 0 and s.round_over == 0, "CPU 2 is back in")
		main.hud.refresh(s, s.wins, 1.0)
		var kob: PanelContainer = main.hud.panels[0]["ko_badge"]
		_check(kob.visible and (kob.get_child(0) as Label).text.contains("KO"), "HUD KO tab: %s" % (kob.get_child(0) as Label).text)

## QUICK FIGHT: P1 against three Easy CPUs, its own PARTY rules (the saved Versus rules untouched), one round decides
## the match, and REMATCH keeps the fighters, stage and rules.
func _quick() -> void:
	var s: SimState = main.state
	var saved := [GameConfig.rules_time, GameConfig.rules_items, GameConfig.rules_respawn, GameConfig.rules_cpu]
	print("quick: stage=%s chars=%s time_limit=%d items=%d respawn=%d hazards=%d mutators=%d" % [Stage.STAGES[s.stage_id][0], str(s.chars), s.time_limit, s.item_rate, s.respawn, s.hazards, s.mutators])
	_check(s.chars[0] == 2 and s.chars[1] >= 0 and s.chars[2] >= 0 and s.chars[3] >= 0, "P1 plus three fighters")
	_check(main.slots[1]["kind"] == "cpu" and main.slots[2]["kind"] == "cpu" and main.slots[3]["kind"] == "cpu", "seats 2-4 are CPUs")
	_check(s.time_limit == main.QUICK_TIME * 60 and s.item_rate == main.QUICK_ITEMS and s.respawn == 1 and s.hazards == 1 and s.mutators == 0 and s.teams == 0, "PARTY rules: 3-minute KO race, many items, hazards, no mutators")
	var lv_ok: bool = main.bots.size() == 3
	for k in main.bots: lv_ok = lv_ok and is_equal_approx(main.bots[k].level, main.QUICK_CPU_LEVEL) and int(main.bots[k].shy_of.get(0, 0)) == main.QUICK_SHY
	_check(lv_ok, "three Easy CPUs, shy of P1: %s" % str(main.bots.keys().map(func(k): return "%d=%.2f" % [k, main.bots[k].level])))
	_check(int(main.match_wins()) == 1, "one round decides it")
	var hint: String = main._hint_text()
	_check(hint.contains(LocalInput.button_label(0, LocalInput.ACT_ATTACK)) and hint.contains(LocalInput.button_label(0, LocalInput.ACT_JUMP)), "controls card names P1's keys: %s" % hint.replace("\n", " | "))
	_check(main.quick_hint, "--first-hint turns the card on")
	# the round ends: P1 wins it, the match is decided, and the menu's first button is REMATCH
	var chars := s.chars.duplicate()
	var stage := s.stage_id
	s.countdown = 0
	s.round_over = Sim.ROUND_END_HOLD
	s.winner = 0
	_check(main.match_point(s), "the match is decided after one round")
	var choices: Array = main._quick_choices()
	_check(str(choices[0][0]) == "REMATCH", "after-match menu: %s" % str(choices.map(func(c): return c[0])))
	main._rematch()
	var r: SimState = main.state
	_check(r != s and r.chars == chars and r.stage_id == stage and r.time_limit == s.time_limit and r.respawn == 1 and r.item_rate == s.item_rate and r.wins == PackedInt32Array([0, 0, 0, 0]), "REMATCH: same fighters, stage and rules, a fresh score")
	_check([GameConfig.rules_time, GameConfig.rules_items, GameConfig.rules_respawn, GameConfig.rules_cpu] == saved, "the saved Versus rules aren't touched")

## A Versus party mode (--party=N): the rule reaches the sim (with the KO race under it), four CPUs score in it, the
## HUD shows points on the card tabs and a party line, the arena shows the ring / bomb, and the time limit ends the
## round with the points deciding it (winner banner and the results table's Points column).
func _party() -> void:
	var s: SimState = main.state
	var mode: int = GameConfig.rules_party
	print("party: %s party=%d respawn=%d time_limit=%d stage=%s" % [Sim.PARTY_NAMES[mode], s.party, s.respawn, s.time_limit, Stage.STAGES[s.stage_id][0]])
	_check(s.party == mode and s.respawn == 1 and Sim.party_on(s) and not Sim.ghosts_on(s), "the party mode reaches the sim, the KO race with it")
	s.countdown = 0
	var bots := []
	for p in 4: bots.append(CpuBot.new(p, 77 + p))
	var inp := PackedByteArray([0, 0, 0, 0])
	var pv := PartyView.new(main)
	main.add_child(pv)
	var shown := false
	for i in 40 * 60:
		for p in 4: inp[p] = bots[p].next_input(s)
		Sim.step(s, inp)
		pv.update(s, main.fighter_views, i / 60.0, true)
		if (mode == Sim.PARTY_HILL and pv.ring.visible) or (mode == Sim.PARTY_BOMB and pv.bomb.visible) or mode == Sim.PARTY_KEEPER: shown = true
	var pts := []
	var sum := 0
	for p in 4:
		pts.append(Sim.party_points(s, p))
		sum += Sim.party_points(s, p)
	_check(sum > 0, "four CPUs score in 40 s: %s" % str(pts))
	_check(shown, "the arena shows the mode (ring / bomb)")
	main.hud.refresh(s, s.wins, 1.0)
	var kob: PanelContainer = main.hud.panels[0]["ko_badge"]
	_check(kob.visible and (kob.get_child(0) as Label).text.contains("PT"), "HUD tab: %s" % (kob.get_child(0) as Label).text)
	var line: Array = main.hud._party_line(s, 1.0)
	_check(mode == Sim.PARTY_KEEPER or str(line[0]) != "", "HUD party line: %s" % str(line[0]))
	s.fight_timer = s.time_limit - 1
	for i in 2: Sim.step(s, inp)
	_check(s.round_over > 0, "the time limit ends the round (winner %d)" % s.winner)
	var wt: String = main.hud._winner_text(s)
	_check(s.winner < 0 or wt.contains("PTS"), "winner banner: %s" % wt)
	for i in 75: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	main.hud.refresh(s, s.wins, 2.0)
	var head := []
	for c in main.hud.results_grid.get_children().slice(0, 5): head.append((c as Label).text)
	_check(head.size() == 5 and str(head[3]) == "Points", "results table: %s" % str(head))
