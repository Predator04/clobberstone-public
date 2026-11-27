extends SceneTree
## ADVENTURE checks (view/adventure.gd, view/adventure_map.gd, the Adventure parts of main.gd).
##  1. Map generation: the same seed draws the same map, other seeds other maps; the shape holds for 200 seeds
##     (12 rows, the Colossus at row 5, the Eclipse Idol last, every node reachable, a shop before each boss,
##     a rest or shop before the Colossus).
##  2. A whole run on the logic alone (fights faked: one lost and retried), to the summary numbers.
##  3. A fight's setup in the sim (rules, twist, life, pack item, relics) and a few hundred ticks of it.
##  4. Live: main.gd with a CPU stand-in in seat 1 plays the run from the map for ADV_NODES nodes (default 4; 0 or
##     "all" = to the end), every screen taking its default.
## godot --headless --path . --fixed-fps 60 -s tests/adventure_test.gd      (ADV_SEED=n, ADV_LEVEL=0.6, ADV_NODES=4)
## Progress goes to PROGRESS_FILE (default user://adventure_test_progress.cfg), not the player's save.
var fails := 0
var main: Node = null
var bot: CpuBot = null
var rt := 0.0
var want_nodes := 4
var seen_nodes := -1
var fights := 0
var last_log := ""

func _ok(cond: bool, what: String) -> void:
	if cond: print("  ok   ", what)
	else:
		print("  FAIL ", what)
		fails += 1

var coop := OS.get_environment("ADV_COOP") == "1"
var bot2: CpuBot = null
var coop_fights_seen := 0
var coop_bad: Array = []

func _initialize() -> void:
	if OS.get_environment("PROGRESS_FILE") == "": OS.set_environment("PROGRESS_FILE", "user://adventure_test_progress.cfg")
	FighterDB.ensure_loaded()
	print("ADVENTURE TEST")
	_test_maps()
	_test_logic_run()
	_test_fight_setup()
	_test_bench_and_extras()
	_test_depth()
	var n :=OS.get_environment("ADV_NODES")
	want_nodes = 99 if n == "all" or n == "0" else (int(n) if n != "" else 4)
	if want_nodes < 0 or OS.get_environment("ADV_LIVE") == "0":
		_finish()
		return
	var s := OS.get_environment("ADV_SEED")
	GameConfig.args = PackedStringArray(["--local", "--adventure", "--p1=3", "--adventure-seed=%s" % (s if s != "" else "7")])
	if coop: GameConfig.args = GameConfig.args + PackedStringArray(["--coop", "--p2=6"])   # ADV_COOP=1: a second stand-in plays P2
	change_scene_to_file("res://view/main.tscn")

func _test_maps() -> void:
	print("- map generation")
	var a := Adventure.new(12345, 0)
	var b := Adventure.new(12345, 0)
	var c := Adventure.new(54321, 0)
	_ok(a.signature() == b.signature(), "same seed, same map")
	_ok(a.signature() != c.signature(), "another seed, another map")
	var bad := PackedStringArray()
	for sd in range(1, 201):
		var m := Adventure.new(sd, sd % FighterDB.defs.size())
		if m.rows.size() != Adventure.ROWS: bad.append("%d rows" % sd)
		if int(m.nodes[m.rows[Adventure.BOSS_ROW][0]]["type"]) != Adventure.N_BOSS: bad.append("%d boss" % sd)
		if int(m.nodes[m.rows[Adventure.FINAL_ROW][0]]["type"]) != Adventure.N_FINAL: bad.append("%d final" % sd)
		for row in range(1, Adventure.ROWS):
			for id in m.rows[row]:
				var has_in := false
				for pid in m.rows[row - 1]:
					if (m.nodes[pid]["links"] as Array).has(id): has_in = true
				if not has_in: bad.append("%d node %d unreachable" % [sd, id])
		for row in Adventure.ROWS - 1:
			for id in m.rows[row]:
				if (m.nodes[id]["links"] as Array).is_empty(): bad.append("%d node %d dead end" % [sd, id])
		var shop1 := false
		var shop2 := false
		var prep := false
		for n in m.nodes:
			if int(n["type"]) == Adventure.N_SHOP and int(n["row"]) < Adventure.BOSS_ROW: shop1 = true
			if int(n["type"]) == Adventure.N_SHOP and int(n["row"]) > Adventure.BOSS_ROW: shop2 = true
			if int(n["row"]) == Adventure.BOSS_ROW - 1 and int(n["type"]) in [Adventure.N_REST, Adventure.N_SHOP]: prep = true
			if int(n["type"]) in [Adventure.N_FIGHT, Adventure.N_ELITE]:
				for f in n["foes"]:
					if int(f) == m.p1_char and FighterDB.defs.size() > 4: bad.append("%d mirror foe" % sd)
		if not (shop1 and shop2 and prep): bad.append("%d shops/rest" % sd)
	_ok(bad.is_empty(), "200 seeds: shape holds" + ("" if bad.is_empty() else "  (" + ", ".join(bad.slice(0, 6)) + ")"))

func _test_logic_run() -> void:
	print("- a whole run on the logic (fights faked)")
	var a := Adventure.new(777, 2)
	a.add_coins(200)
	var lost_once := false
	var guard := 0
	var kinds := {}
	while not a.over and guard < 40:
		guard += 1
		var ch := a.choices()
		if ch.is_empty(): break
		var id: int = int(ch[guard % ch.size()])
		var type: int = int(a.nodes[id]["type"])
		kinds[type] = true
		a.enter(id)
		match type:
			Adventure.N_TREASURE: a.take_treasure(id)
			Adventure.N_SHOP:
				for row in a.shop_stock(id): a.buy(row)
			Adventure.N_REST: a.rest("rest" if a.hp < a.hp_max else "forage")
			Adventure.N_EVENT: a.resolve_event(0 if a.event_option_ok(0) else 1)
			_:
				a.ready_item(0 if not a.pack.is_empty() else -1)
				if not lost_once and type == Adventure.N_ELITE or (not lost_once and type == Adventure.N_BOSS):
					lost_once = true
					_ok(a.fight_lost(1, 200, 3000), "a lost fight leaves a heart to retry with")
					a.retry()
				var res := a.fight_won(maxi(a.hp - 300, 1), 2, 450, 60 * 80)
				for r in res.get("relics", []):
					a.add_relic(str(r))
					break
		if not a.over: a.complete_node()
	_ok(a.over and a.cleared, "run cleared")
	_ok(a.cleared_nodes == Adventure.ROWS, "all %d nodes cleared (%d)" % [Adventure.ROWS, a.cleared_nodes])
	_ok(a.score > 100000, "score %d" % a.score)
	_ok(a.hearts >= Adventure.START_HEARTS - 1 + (1 if a.relics.has("phoenix") else 0), "hearts %d (one spent on the retry)" % a.hearts)
	_ok(a.rank() in ["S", "A"], "rank " + a.rank())
	# spending in a shop doesn't lower the score: two runs, the same but for a shopping trip, finish level
	var sv := Adventure.new(778, 2)
	var sp := Adventure.new(778, 2)
	for x in [sv, sp]: x.add_coins(300)
	sp.buy({"what": "relic", "relic": "lucky_coin"})
	for x in [sv, sp]: x._finish(true)
	_ok(sp.coins < sv.coins and sp.score == sv.score, "shopping costs no score (%d / %d, coins %d / %d)" % [sp.score, sv.score, sp.coins, sv.coins])
	print("    path types: ", kinds.keys().map(func(k): return Adventure.TYPE_KEYS[int(k)]), "  relics ", a.relics, "  coins ", a.coins, "  earned ", a.coins_earned)

func _test_fight_setup() -> void:
	print("- a fight's setup in the sim")
	var a := Adventure.new(4242, 1)
	a.enter(int(a.choices()[0]))
	a.relics = ["lodestone", "fury_band", "quartermaster"]
	a.hp = 610
	a.pack = [Sim.IK_SWORD]
	a.ready_item(0)
	var chars := a.fight_chars()
	var m := Sim.new_match(chars, 99, a.fight_stage())
	a.apply_rules(m)
	m.countdown = Sim.COUNT_GO
	a.apply_fighters(m)
	var f0: PackedInt32Array = m.fighters[0]
	_ok(f0[D.F_HP] == 610, "life carried over (610)")
	_ok(f0[D.F_ITEM] >= 0 and m.items[f0[D.F_ITEM]][D.I_KIND] == Sim.IK_SWORD, "the sword starts in hand")
	_ok(f0[D.F_STONES] & 1 == 1 and m.stones[0][D.G_STATE] == D.GS_HELD, "the Lodestone: a stone held")
	_ok(f0[D.F_BUFF] == 2, "the Fury Band's charm")
	var spare := 0
	for it in m.items:
		if int(it[D.I_KIND]) in Adventure.WEAPONS and int(it[D.I_STATE]) == D.IS_GROUND: spare += 1
	_ok(spare >= 1, "the Quartermaster's spare weapon beside you")
	var inputs := PackedByteArray([0, 0, 0, 0])
	for k in 400: Sim.step(m, inputs)
	_ok(m.frame == 400, "400 ticks of it")
	# a twist and a boss
	var found := {}
	for sd in range(1, 80):
		var b2 := Adventure.new(sd, 1)
		for n in b2.nodes:
			var tw := str(n["twist"])
			if tw in ["clock", "bare", "low_gravity"] and not found.has(tw):
				found[tw] = true
				b2.at = int(n["id"])
				var m2 := Sim.new_match(b2.fight_chars(), 5, b2.fight_stage())
				b2.apply_rules(m2)
				var ok := m2.time_limit == Adventure.SHORT_TIME * 60 if tw == "clock" else (m2.item_rate == 0 if tw == "bare" else m2.mutators == Sim.MUT_LOW_GRAVITY)
				_ok(ok, "twist %s applied (seed %d)" % [tw, sd])
	var b := Adventure.new(4242, 1)
	b.at = int(b.rows[Adventure.FINAL_ROW][0])
	var fc := b.fight_chars()
	_ok(fc[1] == b.ally_char and fc[2] == -1 and b.boss_kind() == "idol", "the final boss: you, an ally and the Idol")

## 5. The mixing bench, the specials, the newer relics and events (pure logic).
func _test_bench_and_extras() -> void:
	print("- mixing bench, specials, relics, events")
	var a := Adventure.new(777, 0)
	var specials: Array = Adventure.SPECIAL_HELD + Adventure.SPECIAL_BESIDE
	var leak := false
	for id in a.nodes.size():
		for row in a.shop_stock(id):
			if str(row["what"]) == "item" and specials.has(int(row["kind"])): leak = true
		var t := a.treasure(id)
		if t.has("item") and specials.has(int(t["item"])): leak = true
	_ok(not leak, "specials never in shops or treasure")
	var ids := {}
	for r in Adventure.MIX_RECIPES:
		ids[r[0]] = true
		_ok(Adventure.PRICES.has(int(r[3])) and Adventure.ITEM_NAMES.has(int(r[3])) and Adventure.ITEM_TIPS.has(int(r[3])), "recipe %s: result named and priced" % r[0])
	_ok(ids.size() == Adventure.MIX_RECIPES.size(), "recipe ids unique")
	a.coins = 100
	a.pack = [Sim.IK_SHIELD, Sim.IK_BOMB, Sim.IK_PISTOL]
	_ok(a.can_mix("drum") and not a.can_mix("shotgun") and not a.can_mix("storm"), "can_mix needs both parts")
	var line := a.mix("drum")
	_ok(line != "" and a.pack == [Sim.IK_PISTOL, Sim.IK_DRUM] and a.coins == 100 - Adventure.MIX_FEE, "mix: parts out, Thunder Drum in, fee paid")
	a.pack.append(Sim.IK_SWORD)
	_ok(a.can_mix("storm") and a.mix("storm") != "" and a.pack == [Sim.IK_PISTOL, Sim.IK_STORMBLADE], "a mixed item mixes again (Storm Blade)")
	a.pack = [Sim.IK_PISTOL, Sim.IK_PISTOL]
	a.add_relic("tinker_kit")
	var c0 := a.coins
	_ok(a.mix("shotgun") != "" and a.pack == [Sim.IK_LAUNCHER] and a.coins == c0, "two of the same; Tinker's Kit mixes free")
	a.coins = 5
	a.relics.erase("tinker_kit")
	a.pack = [Sim.IK_PISTOL, Sim.IK_PISTOL]
	_ok(not a.can_mix("shotgun"), "no mix without the fee")
	var hm := a.hp_max
	a.add_relic("iron_stomach")
	_ok(a.hp_max == hm + 250, "Iron Stomach: +250 life")
	a.add_relic("second_wind")
	a.hp = 10
	a.hearts = 2
	a.retry()
	_ok(a.hp == a.hp_max and a.hearts == 1, "Second Wind: retry at full life")
	# a special in the hands at fight start; the Stone Shrine's stone
	var b := Adventure.new(778, 0)
	b.shrine_stone = true
	b.fight_item = Sim.IK_ROCKETHAMMER
	var m := Sim.new_match([0, 1, -1, -1], 1, 0)
	b.apply_fighters(m)
	var f0: PackedInt32Array = m.fighters[0]
	_ok(f0[D.F_ITEM] >= 0 and m.items[f0[D.F_ITEM]][D.I_KIND] == Sim.IK_ROCKETHAMMER, "a held special starts in your hands")
	_ok(f0[D.F_STONES] & 1 == 1, "Stone Shrine: start holding a stone")
	# the bookie: won heart-free pays double the stake; a heart spent loses it
	var c := Adventure.new(779, 0)
	var first := -1
	for id in c.choices():
		if c.is_fight(id): first = id
	c.enter(first)
	c.bet = 50
	var coins0 := c.coins
	var res := c.fight_won(800, 0, 100, 600)
	_ok(c.coins - coins0 == int(res["coins"]) + 100 and c.bet == 0, "Bookie: a heart-free win pays 100")
	_ok(not c.shrine_stone, "the shrine's stone is used up by a win")

## 6. The 2026-11-04 depth pass: 16 recipes (tuned items, the Stone Shard, the Clobber Tonic), six trade-off relics,
## four new events, starting kits, Heroic, act themes, the CPUs' shyness, pictures and zh_CN for every new string.
func _first_fight(a: Adventure) -> int:
	for id in a.choices():
		if int(a.nodes[id]["type"]) == Adventure.N_FIGHT: return int(id)
	return int(a.choices()[0])

func _setup_fight(a: Adventure, item: int) -> SimState:
	a.fight_item = item
	var m := Sim.new_match(a.fight_chars(), 3, a.fight_stage())
	m.countdown = Sim.COUNT_GO
	a.apply_rules(m)
	a.apply_fighters(m)
	return m

func _event_at(a: Adventure, e: int) -> void:
	for n in a.nodes:
		if int(n["type"]) == Adventure.N_EVENT or int(n["row"]) == 1:
			n["type"] = Adventure.N_EVENT
			n["event"] = e
			a.at = int(n["id"])
			return

func _test_depth() -> void:
	print("- depth: recipes, relics, events, kits, Heroic, acts")
	_ok(Adventure.MIX_RECIPES.size() >= 16, "%d recipes" % Adventure.MIX_RECIPES.size())
	var nopic := PackedStringArray()
	for r in Adventure.MIX_RECIPES:
		if AdventureMap.item_pic(int(r[3])) == null: nopic.append(str(r[0]))
	for rd in Adventure.RELICS:
		if AdventureMap.relic_pic(str(rd[0])) == null: nopic.append(str(rd[0]))
	for e in Adventure.EVENTS:
		if AdventureMap.event_pic(str(e[0])) == null: nopic.append(str(e[0]))
	_ok(nopic.is_empty(), "every recipe result, relic and event has a picture" + ("" if nopic.is_empty() else " (missing: %s)" % ", ".join(nopic)))
	# tuned items: twice the uses, in your hands
	var a := Adventure.new(901, 0)
	a.kit = "none"
	a.coins = 100
	a.pack = [Sim.IK_SHOTGUN, Sim.IK_PISTOL]
	_ok(a.mix("blunder") != "" and a.pack == [Sim.IK_SHOTGUN + Adventure.PLUS], "Shotgun + Pistol = Blunderbuss")
	a.enter(_first_fight(a))
	var m := _setup_fight(a, Sim.IK_SHOTGUN + Adventure.PLUS)
	var f0: PackedInt32Array = m.fighters[0]
	_ok(f0[D.F_ITEM] >= 0 and m.items[f0[D.F_ITEM]][D.I_KIND] == Sim.IK_SHOTGUN and m.items[f0[D.F_ITEM]][D.I_USES] == Sim.SHOTGUN_USES * 2, "the Blunderbuss: a shotgun in hand with twice the shells")
	# the Stone Shard; with the Lodestone, Clobber Mode at the bell; the Clobber Tonic
	m = _setup_fight(a, Adventure.K_SHARD)
	f0 = m.fighters[0]
	_ok(f0[D.F_STONES] == 3 and f0[D.F_PC] == 0 and f0[D.F_ITEM] < 0, "the Stone Shard: two stones held, nothing spawned")
	a.relics.append("lodestone")
	m = _setup_fight(a, Adventure.K_SHARD)
	_ok(m.fighters[0][D.F_PC] > 0 and m.fighters[0][D.F_STONES] == 7, "Shard + Lodestone: all three stones, Clobber Mode")
	a.relics.erase("lodestone")
	m = _setup_fight(a, Adventure.K_TONIC)
	_ok(m.fighters[0][D.F_PC] > 0, "the Clobber Tonic: Clobber Mode from the bell")
	for k in 300: Sim.step(m, PackedByteArray([0, 0, 0, 0]))
	_ok(m.frame == 300, "300 ticks of a Tonic fight")
	# the Gem Purse: Clobber Mode in a fight pays
	a.add_relic("gem_purse")
	m = _setup_fight(a, -1)
	m.fighters[0][D.F_PC] = 1
	a.watch(m)
	a.watch(m)
	var c0 := a.coins
	var res := a.fight_won(500, 0, 100, 600)
	_ok(a.fight_pcs == 1 and a.pcs == 1 and int(res["coins"]) >= Adventure.GEM_COINS and a.coins - c0 == int(res["coins"]), "Gem Purse: one Clobber Mode counted, +%d coins" % Adventure.GEM_COINS)
	# life-for-power relics
	var b := Adventure.new(902, 0)
	var hm := b.hp_max
	b.add_relic("stone_heart")
	b.add_relic("glass_cannon")
	_ok(b.hp_max == hm - Adventure.STONE_HEART_LIFE - Adventure.GLASS_LIFE and b.hp <= b.hp_max, "Stone Heart + Glass Cannon: %d less life" % (hm - b.hp_max))
	b.enter(_first_fight(b))
	m = _setup_fight(b, -1)
	_ok(m.fighters[0][D.F_STONES] == 3 and m.fighters[0][D.F_BUFF] == 2 and m.fighters[0][D.F_BUFFT] > m.time_limit, "Stone Heart: two stones; Glass Cannon: Fury all fight")
	# the Bounty Board, the Pack Rat, the Alchemist's Apron
	var c := Adventure.new(903, 0)
	var fid := _first_fight(c)
	var foes0 := (c.nodes[fid]["foes"] as Array).size()
	c.add_relic("bounty_board")
	c.add_relic("pack_rat")
	c.enter(fid)
	var n_foes := 0
	for x in c.fight_chars().slice(1): n_foes += 1 if int(x) >= 0 else 0
	_ok(n_foes == mini(3, foes0 + 1), "Bounty Board: one more foe (%d -> %d)" % [foes0, n_foes])
	var plain := Adventure.new(903, 0)
	plain.enter(fid)
	var g_plain := int(plain.fight_won(500, 0, 0, 600)["coins"])
	var pack0 := c.pack.size()
	var r2 := c.fight_won(500, 0, 0, 600)
	_ok(int(r2["coins"]) == g_plain * 2 and c.pack.size() == pack0 + 1 and c.hp == mini(500 + Adventure.WIN_HEAL - Adventure.PACK_RAT_LESS, c.hp_max), "Bounty pays double (%d); the Pack Rat finds an item, gives back 100 less life" % int(r2["coins"]))
	var d := Adventure.new(904, 0)
	var p_sword := d.price(Sim.IK_SWORD)
	d.add_relic("alchemist")
	d.coins = 100
	d.pack = [Sim.IK_WINDCHARM, Sim.IK_FURYCHARM]
	_ok(d.price(Sim.IK_SWORD) == p_sword + Adventure.ALCHEMIST_MARKUP and d.mix("tonic") != "" and d.coins == 100 - Adventure.MIX_FEE + Adventure.ALCHEMIST_PAY and d.pack == [Adventure.K_TONIC], "Alchemist's Apron: +10 on items, a mix pays 30; two charms = a Clobber Tonic")
	# the new events
	var e := Adventure.new(905, 0)
	e.coins = 300
	_event_at(e, Adventure.E_MERCHANT)
	_ok(e.event_option_ok(0) and not e.event_option_ok(1), "Stone Merchant: buy open, nothing to sell")
	e.resolve_event(0)
	_ok(e.pack == [Adventure.K_SHARD] and e.coins == 300 - Adventure.SHARD_PRICE, "Stone Merchant: a Stone Shard for 70")
	e.pack = [Sim.IK_HAMMER]
	var c1 := e.coins
	e.resolve_event(1)
	_ok(e.pack.is_empty() and e.coins == c1 + e.price(Sim.IK_HAMMER) + 15, "Stone Merchant: sold the Hammer")
	_event_at(e, Adventure.E_ALCHEMIST)
	e.pack = [Sim.IK_SPEAR]
	e.resolve_event(0)
	var told := Adventure.mix_def(str(e.learned[0])) if e.learned.size() == 1 else []
	_ok(not told.is_empty() and (int(told[1]) == Sim.IK_SPEAR or int(told[2]) == Sim.IK_SPEAR), "Alchemist's Cart: a secret you hold a part of (%s)" % str(e.learned))
	_ok(not e.unknown_recipes().has(str(e.learned[0])), "a told recipe isn't offered again")
	e.resolve_event(1)
	_ok(e.pack.has(Adventure.K_TONIC), "Alchemist's Cart: a Clobber Tonic")
	_event_at(e, Adventure.E_CHAMPION)
	e.resolve_event(0)
	var f2 := Adventure.new(905, 0)
	f2.next_twist = e.next_twist
	f2.next_relic = e.next_relic
	f2.enter(_first_fight(f2))
	m = _setup_fight(f2, -1)
	_ok(m.item_rate == 0 and f2.twist()[0] == "bare", "Champion's Challenge: the next fight is bare knuckles")
	var r3 := f2.fight_won(400, 0, 0, 600)
	_ok((r3["relics"] as Array).size() == 3 and f2.next_twist == "" and not f2.next_relic, "Champion's Challenge: won, three relics to choose from")
	var g := Adventure.new(906, 0)
	_event_at(g, Adventure.E_ALTAR)
	g.resolve_event(0)
	var g_at := _first_fight(Adventure.new(906, 0))
	g.at = -1
	g.enter(g_at)
	m = _setup_fight(g, -1)
	_ok(m.mutators & Sim.MUT_CLOBBER_ALWAYS != 0, "Storm Altar: everyone in Clobber Mode next fight")
	var gp := Adventure.new(906, 0)
	gp.enter(g_at)
	_ok(int(g.fight_won(500, 0, 0, 600)["coins"]) == 2 * int(gp.fight_won(500, 0, 0, 600)["coins"]), "Storm Altar: double coins")
	_event_at(g, Adventure.E_ALTAR)
	g.hp = g.hp_max
	g.pack.clear()
	g.resolve_event(1)
	_ok(g.pack == [Adventure.K_TONIC] and g.hp == g.hp_max - Adventure.SPARK_LIFE, "Storm Altar: a spark, 150 life")
	# kits and Heroic
	var k := Adventure.new(907, 0)
	var off: Array = k.start_offer(false)
	var off2: Array = Adventure.new(907, 0).start_offer(false)
	var locked_in := false
	for id in off:
		if bool(Adventure.kit_def(str(id))[7]): locked_in = true
	_ok(off.size() == 3 and off == off2 and not locked_in, "kits: three, the same for the seed, none locked before a clear (%s)" % str(off))
	var seen := {}
	for sd in range(1, 60):
		for id in Adventure.new(sd, 0).start_offer(true): seen[id] = true
	_ok(seen.size() == Adventure.KITS.size(), "kits: all %d turn up once unlocked" % seen.size())
	k.choose_kit("tinkerer")
	_ok(k.relics.has("tinker_kit") and k.pack == [Sim.IK_SHIELD, Sim.IK_BOMB] and k.can_mix("drum"), "the Tinkerer: Tinker's Kit, a Thunder Drum ready")
	k.choose_kit("merchant")
	_ok(k.kit == "tinkerer" and not k.relics.has("haggler"), "one kit a run")
	var h := Adventure.new(908, 0)
	var hearts0 := h.hearts
	h.set_heroic(true)
	h.enter(_first_fight(h))
	var plain2 := Adventure.new(908, 0)
	plain2.enter(_first_fight(plain2))
	_ok(h.hearts == hearts0 - 1 and absf(h.cpu_level(1) - plain2.cpu_level(1) - Adventure.HEROIC_LEVEL) < 0.001, "Heroic: a heart less, CPUs +%.2f" % Adventure.HEROIC_LEVEL)
	h._finish(true)
	plain2._finish(true)
	_ok(h.score > plain2.score, "Heroic: more score (%d vs %d)" % [h.score, plain2.score])
	_ok(not plain2.cpu_shy(1).is_empty() and plain2.cpu_shy(0).is_empty(), "CPUs shy of ganging up on you (%s)" % str(plain2.cpu_shy(1)))
	# act themes: two different ones, most fights on their stages
	var in_theme := 0
	var total := 0
	var same := false
	for sd in range(1, 51):
		var t := Adventure.new(sd, 0)
		if int(t.themes[0]) == int(t.themes[1]): same = true
		for n in t.nodes:
			if int(n["type"]) in [Adventure.N_FIGHT, Adventure.N_ELITE]:
				total += 1
				if (Adventure.theme_def(int(t.themes[Adventure.act_of(int(n["row"]))]))[2] as Array).has(int(n["stage"])): in_theme += 1
	_ok(not same and in_theme > total * 0.6, "acts: two themes a run, %d%% of fights on the act's stages" % (100 * in_theme / maxi(total, 1)))
	# every new player-facing string has a zh_CN and a ja line
	var want: Array = []
	for rd in Adventure.RELICS: want += [rd[1], rd[2]]
	for ev in Adventure.EVENTS:
		want += [ev[0], ev[1]]
		for o in ev[2]: want += [o[0], o[1]]
	for kd in Adventure.KITS: want += [kd[1], kd[2]]
	for th in Adventure.THEMES: want.append(th[1])
	for r in Adventure.MIX_RECIPES: want.append(r[4])
	for kk in Adventure.ITEM_NAMES: want += [Adventure.ITEM_NAMES[kk], Adventure.ITEM_TIPS[kk]]
	for loc in ["zh_CN", "ja"]:
		var tab: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/locale/%s.json" % loc))
		var miss := PackedStringArray()
		for w in want:
			if not tab.has(str(w)): miss.append(str(w))
		_ok(miss.is_empty(), "%s has every relic, event, kit, act, hint and item line" % loc + ("" if miss.is_empty() else " (missing %d: %s)" % [miss.size(), " | ".join(miss.slice(0, 5))]))

func _process(d: float) -> bool:
	rt += d
	if main == null:
		if current_scene != null and current_scene.name != "": main = current_scene
		return false
	if not is_instance_valid(main): return false
	var adv: Adventure = main.get("adventure")
	if adv == null: return false
	var lv := float(OS.get_environment("ADV_LEVEL")) if OS.get_environment("ADV_LEVEL") != "" else 0.6
	if bot == null:
		bot = CpuBot.new(0, 99)
		print("- live run: seed %d, stand-in level %.2f, %s nodes" % [adv.seed, lv, "all" if want_nodes >= 99 else str(want_nodes)])
	bot.level = lv
	main.slots[0]["kind"] = "cpu"
	if not main.bots.has(0) or main.bots[0] != bot: main.bots[0] = bot
	if coop:   # co-op: P2's stand-in, and a look at how the fights are set up
		if bot2 == null: bot2 = CpuBot.new(1, 77)
		bot2.level = lv
		main.slots[1]["kind"] = "cpu"
		if not main.bots.has(1) or main.bots[1] != bot2: main.bots[1] = bot2
		var st: SimState = main.get("state")
		var amap: AdventureMap = main.get("adv_map")
		if st != null and (amap == null or not amap.visible) and st.fighters.size() >= 3 and st.fighters[1][D.F_ACTIVE] == 1:
			coop_fights_seen += 1
			if st.fighters[1][D.F_CHAR] != 6: coop_bad.append("P2 isn't the fighter they picked")
			if adv.boss_kind() == "":
				if st.teams != 1 or st.fighters[0][D.F_TEAM] != st.fighters[1][D.F_TEAM]: coop_bad.append("P1 and P2 aren't a team")
				if st.fighters[2][D.F_ACTIVE] != 1 or st.fighters[3][D.F_ACTIVE] != 1: coop_bad.append("fewer than two foes")
				elif st.fighters[2][D.F_TEAM] == st.fighters[0][D.F_TEAM]: coop_bad.append("a foe is on the players' team")
	var am: AdventureMap = main.get("adv_map")
	if am != null: am.auto = true
	if adv.cleared_nodes != seen_nodes:
		seen_nodes = adv.cleared_nodes
		print("    %5.1f s  nodes cleared %d  hp %d  coins %d  hearts %d  pack %s  relics %s" % [rt, adv.cleared_nodes, adv.hp, adv.coins, adv.hearts, str(adv.pack.map(func(k): return Adventure.item_name(int(k)))), str(adv.relics)])
	if not adv.log_lines.is_empty() and str(adv.log_lines[-1]) != last_log:
		last_log = str(adv.log_lines[-1])
		print("           ", last_log)
	if adv.over or adv.cleared_nodes >= want_nodes:
		_ok(adv.cleared_nodes >= mini(want_nodes, 1) or adv.over, "live run reached %d nodes (over=%s, cleared=%s, score %d)" % [adv.cleared_nodes, adv.over, adv.cleared, adv.score])
		if adv.over: _ok(am != null and am.panel != null, "summary on screen")
		if coop:
			var uniq := {}
			for b in coop_bad: uniq[b] = true
			_ok(coop_fights_seen > 0 and uniq.is_empty(), "co-op: P2 fought beside P1 as a team against two foes (%d ticks checked%s)" % [coop_fights_seen, "" if uniq.is_empty() else "; " + ", ".join(uniq.keys())])
		_finish()
		return true
	if rt > float(OS.get_environment("ADV_TIMEOUT") if OS.get_environment("ADV_TIMEOUT") != "" else "1500"):
		_ok(false, "live run timed out at %d nodes" % adv.cleared_nodes)
		_finish()
	return false

func _finish() -> void:
	print("ADVENTURE TEST: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
