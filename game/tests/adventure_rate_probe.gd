extends SceneTree
## Adventure clear rate on the sim alone: AR_RUNS whole runs (seeds AR_SEED0, AR_SEED0+1, ...; fighter = seed % roster),
## every fight played out in the sim by a CPU stand-in for P1 at AR_LEVEL (0.55, a fair player, as
## tests/ffa_rate_probe.gd) against the node's own CPUs (Adventure.cpu_level), with the node's rules, twist, life,
## pack item and relics (Adventure.apply_rules / apply_fighters, then the boss set-up main.gd does). The map is
## played the way a sensible player would: rest when hurt, shop when there are coins (an item that completes a recipe
## first), mix whatever is ready at the bench, take the priciest pack item into a fight, the first relic offered, the
## first starting kit, the safe event option when life is low. Works on older Adventure code too (no kits / shyness /
## watch: skipped), for before / after numbers. A fight ends like main.gd's: the round over, or P1 down 100 ticks outside a boss
## fight; still standing at the end (or the boss beaten by the ally) is a win.
## Prints each run (nodes, hearts left, cleared) and the clear rate. AR_HEROIC=1: Heroic runs (where they exist).
## godot --headless --path . -s tests/adventure_rate_probe.gd      (AR_RUNS=12 AR_SEED0=1 AR_LEVEL=0.55)
var lv := 0.55

func _init() -> void:
	FighterDB.ensure_loaded()
	var runs := int(OS.get_environment("AR_RUNS")) if OS.get_environment("AR_RUNS") != "" else 12
	var s0 := int(OS.get_environment("AR_SEED0")) if OS.get_environment("AR_SEED0") != "" else 1
	lv = float(OS.get_environment("AR_LEVEL")) if OS.get_environment("AR_LEVEL") != "" else 0.55
	var heroic := OS.get_environment("AR_HEROIC") == "1"
	var cleared := 0
	var nodes_sum := 0
	var fights := 0
	var lost := 0
	var t0 := Time.get_ticks_msec()
	var died_at := {}
	for k in runs:
		var sd := s0 + k
		var a := Adventure.new(sd * 7919, sd % FighterDB.defs.size())
		if a.has_method("start_offer"):
			var offer: Array = a.call("start_offer", true)
			if heroic and a.has_method("set_heroic"): a.call("set_heroic", true)
			a.call("choose_kit", str(offer[0]))
		var guard := 0
		while not a.over and guard < 60:
			guard += 1
			var ch := a.choices()
			if ch.is_empty(): break
			var id := _pick(a, ch)
			var type: int = int(a.nodes[id]["type"])
			a.enter(id)
			match type:
				Adventure.N_TREASURE: a.take_treasure(id)
				Adventure.N_SHOP: _shop(a, id)
				Adventure.N_REST: a.rest("rest" if a.hp < a.hp_max * 0.8 else "forage")
				Adventure.N_EVENT: a.resolve_event(_event_choice(a))
				_:
					var best := -1   # the priciest thing in the pack goes in (a mixed one, mostly)
					for i in a.pack.size():
						if best < 0 or int(Adventure.PRICES.get(int(a.pack[i]), 0)) > int(Adventure.PRICES.get(int(a.pack[best]), 0)): best = i
					a.ready_item(best)
					while true:
						fights += 1
						var res := _fight(a, sd * 100 + guard + fights)
						if OS.get_environment("AR_VERBOSE") == "1": print("    node %d %s foes %s lv %.2f twist %s hp %d -> %s" % [a.path.size(), Adventure.TYPE_KEYS[type], str(a.fight_chars()), a.cpu_level(1), str(a.nodes[id]["twist"]), a.hp, str(res)])
						if res[0]:
							var won := a.fight_won(res[1], res[2], res[3], res[4])
							var offer2: Array = won.get("relics", [])
							if not offer2.is_empty(): a.add_relic(str(offer2[0]))
							break
						lost += 1
						if a.fight_lost(res[2], res[3], res[4]):
							a.retry()
						else:
							a.give_up()
							died_at[Adventure.TYPE_KEYS[type]] = int(died_at.get(Adventure.TYPE_KEYS[type], 0)) + 1
							break
			if not a.over: a.complete_node()
		nodes_sum += a.cleared_nodes
		if a.cleared: cleared += 1
		print("  run %2d seed %7d fighter %-10s nodes %2d/%d  hearts %d  relics %d  mixes %d  cleared %s  score %d" % [k, a.seed,
			str(FighterDB.defs[a.p1_char]["id"]), a.cleared_nodes, Adventure.ROWS, a.hearts, a.relics.size(), a.mixes, a.cleared, a.score])
	print("ADVENTURE RATE: cleared %d/%d (%.0f%%), mean nodes %.1f, fights played %d (lost %d), run ended at %s, level %.2f%s, %.0f s" % [
		cleared, runs, 100.0 * cleared / maxi(runs, 1), float(nodes_sum) / maxi(runs, 1), fights, lost, str(died_at), lv,
		" HEROIC" if heroic else "", (Time.get_ticks_msec() - t0) / 1000.0])
	quit()

## A sensible road: hurt -> a rest or shop; else a fight or treasure over an event; the first road otherwise.
func _pick(a: Adventure, ch: Array) -> int:
	var best := int(ch[0])
	var best_v := -999.0
	for id in ch:
		var t: int = int(a.nodes[id]["type"])
		var v := 0.0
		var hurt := float(a.hp) / a.hp_max < 0.55
		match t:
			Adventure.N_REST: v = 6.0 if hurt else 1.0
			Adventure.N_SHOP: v = 4.0 if a.coins >= 60 else 1.5
			Adventure.N_TREASURE: v = 3.0
			Adventure.N_EVENT: v = 2.5
			Adventure.N_FIGHT: v = 2.0 if not hurt else 0.5
			Adventure.N_ELITE: v = 2.2 if float(a.hp) / a.hp_max > 0.75 else -1.0
			_: v = 0.0
		if v > best_v:
			best_v = v
			best = int(id)
	return best

func _event_choice(a: Adventure) -> int:
	# option 0 when it's allowed and life isn't low; else the last allowed option (the safe one)
	var n := (a.event_def()[2] as Array).size()
	if a.event_option_ok(0) and float(a.hp) / a.hp_max > 0.45: return 0
	return n - 1

func _shop(a: Adventure, id: int) -> void:
	var stock := a.shop_stock(id)
	# a meal when hurt, then a relic when rich, then the cheapest items while there's room
	for row in stock:
		if str(row["what"]) == "meal" and a.hp < a.hp_max * 0.6: a.buy(row)
	for row in stock:
		if str(row["what"]) == "relic" and a.coins >= a.relic_price() + 30: a.buy(row)
	var bought := 0
	for row in stock:   # an item that completes a recipe with something already in the pack first
		if str(row["what"]) != "item" or bool(row["sold"]): continue
		for r in Adventure.MIX_RECIPES:
			var k: int = int(row["kind"])
			var other := int(r[2]) if int(r[1]) == k else (int(r[1]) if int(r[2]) == k else -1)
			if other >= 0 and a.pack.has(other) and bought < 2 and a.buy(row):
				bought += 1
				break
	for row in stock:
		if str(row["what"]) == "item" and bought < 2 and a.buy(row): bought += 1
	for k in 3:   # the bench: anything ready
		for r in Adventure.MIX_RECIPES:
			if a.can_mix(str(r[0])):
				a.mix(str(r[0]))
				break

## One fight on the sim: [won, hp_left, kos, dmg, ticks].
func _fight(a: Adventure, salt: int) -> Array:
	var chars := a.fight_chars()
	var boss := a.boss_kind()
	var st := a.fight_stage()
	if boss != "":
		st = 5 if boss == "idol" else 2
		chars[2] = -1
		chars[3] = -1
	var m := Sim.new_match(chars, 9000 + salt, st)
	m.countdown = Sim.COUNT_GO
	a.apply_rules(m)
	if boss == "idol": Sim.set_boss(m, Boss.KIND_IDOL)
	elif boss == "colossus": Sim.set_boss(m)
	a.apply_fighters(m)
	var bots := {}
	for p in 4:
		if int(chars[p]) < 0: continue
		var b := CpuBot.new(p, salt * 4 + p)
		b.level = lv if p == 0 else a.cpu_level(p)
		if a.has_method("cpu_shy"): b.shy_of = a.call("cpu_shy", p)   # (as main._apply_arcade_levels)
		bots[p] = b
	var rn := m.round_no
	var down := 0
	var hp_before := 0
	var won_before := 0
	var kos := 0
	var dmg := 0
	var ticks := 0
	var sd_hp := -1
	var t := 0
	while t < 60 * 60 * 8:
		var inp := PackedByteArray([0, 0, 0, 0])
		for p in bots: inp[p] = bots[p].next_input(m)
		hp_before = m.fighters[0][D.F_HP]
		won_before = m.wins[0]
		kos = m.stat_kos[0]
		dmg = m.stat_dmg[0]
		ticks = m.fight_timer
		var sd_was := Sim.is_sudden_death(m)
		Sim.step(m, inp)
		if a.has_method("watch"): a.call("watch", m)
		t += 1
		if not sd_was and m.round_no == rn and Sim.is_sudden_death(m) and hp_before > 0: sd_hp = hp_before
		if m.round_no != rn:
			var carry := sd_hp if sd_hp > 0 and hp_before > 0 else hp_before
			return [m.wins[0] > won_before or hp_before > 0, carry, kos, dmg, ticks]
		if not Boss.active(m) and m.round_over == 0 and m.fighters[0][D.F_HP] <= 0:
			down += 1
			if down >= 100: return [false, 0, m.stat_kos[0], m.stat_dmg[0], m.fight_timer]
		else: down = 0
	return [false, 0, kos, dmg, ticks]
