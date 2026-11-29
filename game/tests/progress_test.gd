extends SceneTree
## Headless checks for the progression layer (view/progress.gd, view/replay_store.gd): events -> tallies ->
## challenges -> coins and toasts, the shop, costume unlocks, mutator unlock hooks, the Daily Brawl plan and a
## saved replay that plays back to the same end state. Uses a throwaway save file (PROGRESS_FILE is set here).
## usage: godot --headless --path . --script res://tests/progress_test.gd

var fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL: ", what)

func _init() -> void:
	FighterDB.ensure_loaded()
	OS.set_environment("PROGRESS_FILE", "user://progress_test.cfg")
	Progress.reset(true)
	_events_and_challenges()
	_shop_and_unlocks()
	_daily()
	_replay()
	_save_load()
	_items_album_and_mixing()
	_mastery_and_remix()
	_weekly()
	_diff_rewards()
	_adventure_depth()
	_party_modes()
	for sfx in ["", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path("user://progress_test.cfg") + sfx)   # (SaveFile keeps a .bak)
	print("PROGRESS TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

func _events_and_challenges() -> void:
	var fid: String = FighterDB.defs[0]["id"]
	_check(Progress.coins() == 0 and Progress.done_count() == 0, "fresh save")
	Progress.event("fight_end", {"fid": fid, "won": true, "kos": 3, "dmg": 900, "items": 2, "mode": "versus", "fighters": 4, "humans": 1, "teams": 0, "secs": 25.0, "pc_win": true, "flawless": true, "boss": ""})
	for id in ["first_win", "ffa4_win", "pc_round", "flawless", "hat_trick", "speed_win"]:
		_check(Progress.is_done(id), "fight_end completes " + id)
	_check(not Progress.is_done("kos_10"), "kos_10 not yet")
	_check(Progress.coins() > 0 and not Progress.toasts.is_empty(), "coins and toasts after completing")
	var t := Progress.pop_toast()
	_check(str(t.get("title", "")) == "CHALLENGE COMPLETE", "toast title")
	for k in ["mine", "crate", "hazard", "burst"]: Progress.event("ko", {"kind": k})
	for id in ["mine_ko", "crate_ko", "hazard_ko", "burst_ko"]: _check(Progress.is_done(id), "ko completes " + id)
	for i in 10: Progress.event("vs_match", {"humans": 2})
	_check(Progress.is_done("vs_10") and not Progress.is_done("vs_50"), "vs_10 after 10 matches")
	Progress.event("training_combo", {"fid": fid, "hits": 12})
	_check(Progress.is_done("combo_10") and not Progress.is_done("combo_15"), "combo 12 -> combo_10 only")
	_check(int(Progress.fighter_record(fid)["tr_combo"]) == 12, "per-fighter training combo")
	Progress.event("perfect_start", {"fid": fid})
	_check(Progress.is_done("perfect_1"), "perfect start")
	Progress.event("survival_over", {"fid": fid, "wins": 11})
	_check(Progress.is_done("survival_5") and Progress.is_done("survival_10") and not Progress.is_done("survival_15"), "survival 11")
	_check(int(Progress.fighter_record(fid)["survival_best"]) == 11, "per-fighter survival best")
	var heavy := ""
	for d in FighterDB.defs:
		if bool(d.get("can_lift_heavy", false)) and heavy == "": heavy = d["id"]
	Progress.event("arcade_clear", {"fid": heavy, "rank": "S", "score": 210000, "ticks": 60 * 60 * 12, "continues": 0})
	Progress.event("ending_seen", {"fid": heavy})
	for id in ["arcade_clear", "arcade_heavy", "arcade_a", "arcade_s", "one_credit", "arcade_200k"]: _check(Progress.is_done(id), "arcade clear completes " + id)
	_check(not Progress.is_done("arcade_quick"), "not the quick clear")
	var st := Progress.fighter_stamp(heavy)
	_check(st["cleared"] and st["rank"] == "S" and st["best_score"] == 210000, "fighter stamp %s" % str(st))
	_check(Progress.endings_seen() == 1, "1 ending seen")
	_check(Progress.is_unlocked("gallery") and not Progress.is_unlocked("fighter_gully") and not Progress.is_unlocked("fighter_corvo"), "challenge unlocks (gallery; no secret fighters until they are pickable)")
	Progress.event("bossrush_clear", {"fid": fid, "ticks": 170 * 60})
	_check(Progress.is_done("bossrush") and Progress.is_done("bossrush_fast") and Progress.stat("bossrush_best") == 170 * 60, "boss rush best time")
	Progress.event("fight_end", {"fid": fid, "won": true, "boss": "idol"})
	Progress.event("idol_ally", {})
	_check(Progress.is_done("idol") and Progress.is_done("idol_ally"), "idol challenges")

func _shop_and_unlocks() -> void:
	var fid: String = FighterDB.defs[1]["id"]
	_check(Progress.costumes_unlocked(fid) == [0], "no costumes yet for " + fid)
	for i in Progress.ALT_WINS: Progress.event("fight_end", {"fid": fid, "won": true})
	_check(Progress.costumes_unlocked(fid) == [0, 1], "alt colours after %d wins" % Progress.ALT_WINS)
	var before := Progress.coins()
	_check(Progress.buy("costume_%s_2" % fid), "buy third colours (coins %d)" % before)
	_check(Progress.coins() == before - Progress.PRICE_ALT2 + int(Progress.challenge("shop_1")["coins"]), "price paid (+ Window Shopper)")
	_check(Progress.costumes_unlocked(fid) == [0, 1, 2] and Progress.is_done("shop_1"), "third colours owned")
	_check(not Progress.buy("costume_%s_2" % fid), "can't buy twice")
	Progress.set_costume(fid, 2)
	_check(Progress.chosen_costume(fid) == 2, "chosen costume")
	_check(not Progress.select_roster().has(FighterDB.by_id.get("corvo", -99)), "locked Corvo not offered")
	var muts := Progress.mutator_names()
	print("  mutators seen: ", muts)
	if not muts.is_empty():
		var all_open := true
		for m in muts: all_open = all_open and Progress.is_unlocked("mut_" + str(m))
		_check(all_open, "mutators open from the start")
		var found := false
		for r in Progress.shop_items():
			if str(r["key"]).begins_with("mut_"): found = true
		_check(not found, "mutators not sold")
	_check(Progress.shop_items().size() >= 2 + 2 * Progress.roster_ids().size(), "shop has the extras and costumes")

func _daily() -> void:
	var a := Progress.daily_plan("2026-10-31")
	var b := Progress.daily_plan("2026-10-31")
	var c := Progress.daily_plan("2026-11-01")
	_check(str(a) == str(b), "daily plan is the same for a date")
	_check(str(a) != str(c), "daily plan changes with the date")
	_check((a["stages"] as Array).size() == Progress.DAILY_FIGHTS and (a["foes"][2] as Array).size() == 3, "daily plan shape")
	_check(not (a["foes"][0] as Array).has(a["fid"]), "daily foes differ from your fighter")
	# party-mode fights: on some days, fight 2 or 3 only, the same for a date, and the rest of the plan as it was
	var days := 0
	var bad := 0
	var kinds := {}
	for d in 120:
		var date := "2027-%02d-%02d" % [1 + d / 28, 1 + d % 28]
		var pl := Progress.daily_plan(date)
		var pa: Array = pl["party"]
		if str(pa) != str(Progress.daily_plan(date)["party"]) or pa.size() != Progress.DAILY_FIGHTS or int(pa[0]) != 0: bad += 1
		var n := 0
		for k in pa.size():
			if int(pa[k]) > 0:
				n += 1
				kinds[int(pa[k])] = true
				if Progress.daily_party(pl, k) != int(pa[k]) or int(pa[k]) >= Sim.PARTY_NAMES.size(): bad += 1
		if n > 1: bad += 1
		if n == 1: days += 1
	_check(bad == 0 and days > 20 and days < 80 and kinds.size() == Sim.PARTY_NAMES.size() - 1, "daily party fights: %d of 120 days, every mode, fight 2 / 3 only (bad %d)" % [days, bad])
	_check(Progress.daily_party({}, 1) == 0, "daily plan without party (old) reads as none")
	Progress.event("daily_result", {"date": "2026-10-31", "score": 12345, "cleared": true, "wins": 3})
	Progress.event("daily_result", {"date": "2026-10-31", "score": 999, "cleared": false, "wins": 1})
	_check(Progress.daily_best("2026-10-31") == 12345 and Progress.daily_cleared("2026-10-31"), "daily best kept")
	_check(Progress.is_done("daily_play") and Progress.is_done("daily_beat") and not Progress.is_done("daily_3"), "daily challenges")

func _replay() -> void:
	var s := Sim.new_match([0, 1, 2, 3], 1234, 2)
	Sim.set_rules(s, 180, 2, 1)
	var start := s.clone()
	var log: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 900:
		var inp := PackedByteArray([rng.randi() % 256, rng.randi() % 256, rng.randi() % 256, rng.randi() % 256])
		log.append(inp)
		Sim.step(s, inp)
	var end_sum := s.checksum()
	ReplayStore.DIR = "user://progress_test_replays/"   # (its own folder: replays from older builds are listed as unplayable)
	DirAccess.make_dir_recursive_absolute(ReplayStore.DIR)
	for fn in DirAccess.get_files_at(ReplayStore.DIR): DirAccess.remove_absolute(ReplayStore.DIR + fn)
	var path := ReplayStore.save_fight(start, log, {"mode": "versus", "stage": 2, "fighters": ["a", "b", "c", "d"], "kinds": ["human", "cpu", "cpu", "cpu"], "winner": -1, "round": 0, "ticks": log.size()})
	_check(path != "", "replay saved")
	var rp := ReplayStore.load_replay(path)
	_check(rp.get("ok", false), "replay loads: " + str(rp.get("why", "")))
	if rp.get("ok", false):
		var st: SimState = rp["start"]
		_check(st.checksum() == start.checksum(), "start state round-trips")
		for b in rp["log"]: Sim.step(st, b)
		_check(st.checksum() == end_sum, "replay plays back to the same end state")
	var listed := ReplayStore.list()
	_check(not listed.is_empty() and listed[0]["ok"], "replay listed as playable")
	# a replay from another build is refused
	var f := FileAccess.open(path, FileAccess.READ)
	var raw: Dictionary = f.get_var()
	f.close()
	raw["head"]["version"] = "0.0.1"
	var f2 := FileAccess.open(path, FileAccess.WRITE)
	f2.store_var(raw)
	f2.close()
	_check(not ReplayStore.load_replay(path).get("ok", true), "old-version replay refused")
	ReplayStore.remove(path)

func _save_load() -> void:
	var coins := Progress.coins()
	var done := Progress.done_count()
	Progress.save()
	Progress._loaded = false   # read it back from disk
	_check(Progress.coins() == coins and Progress.done_count() == done, "save file round-trips (%d coins, %d done)" % [coins, done])
	print("  ", Progress.session_note())

## Items: the Relic Album, shop-only items, the workshop's mixing, Adventure's give_item / give_coins.
func _items_album_and_mixing() -> void:
	Progress.reset(true)
	_check(Progress.album("bomb") == {"found": 0, "used": 0, "kos": 0}, "album starts empty")
	_check(Progress.item_unlocked("bomb") and not Progress.item_unlocked("magnet") and Progress.unlocked_item_mask() == 0, "gated items start locked")
	Progress.album_record({"bomb": {"found": 2, "used": 3, "kos": 1}, "gust_fan": {"found": 1, "used": 0, "kos": 0}})
	var ab := Progress.album("bomb")
	_check(ab["found"] == 2 and ab["used"] == 3 and ab["kos"] == 1, "album counts %s" % str(ab))
	_check(Progress.album_progress()["found"] == 2 and Progress.stat("item_kos") == 1, "album progress and item KOs")
	var saw_album_toast := false
	while not Progress.toasts.is_empty():
		if str(Progress.pop_toast().get("title", "")) == "RELIC ALBUM": saw_album_toast = true
	_check(saw_album_toast, "new album entry toast")
	# mixing: both parts must be found, coins must cover it, a bad pair fizzles for a small fee
	_check(Progress.can_mix_part("bomb") and not Progress.can_mix_part("hammer"), "parts = found items")
	var r0 := Progress.mix("bomb", "hammer")
	_check(not r0["ok"] and Progress.coins() == 0, "can't mix an unfound part")
	var r1 := Progress.mix("bomb", "gust_fan")
	_check(not r1["ok"] and int(r1["cost"]) == 0 and int(r1["need"]) == 1800 and Progress.coins() == 0, "not enough coins: nothing spent, 1800 needed (%s)" % str(r1))
	Progress.give_coins(10000, "test purse")
	_check(Progress.coins() == 10000, "give_coins")
	Progress.album_record({"sword": {"found": 1}})
	var r2 := Progress.mix("bomb", "sword")
	_check(not r2["ok"] and Progress.coins() == 10000 - Progress.MIX_FAIL_COST, "a bad pair fizzles: %s" % str(r2))
	var r3 := Progress.mix("gust_fan", "bomb")   # (either order)
	_check(r3["ok"] and r3["made"] == "cyclone_bomb" and Progress.item_unlocked("cyclone_bomb"), "bomb + gust fan = cyclone bomb: %s" % str(r3))
	_check(Progress.unlocked_item_mask() == 1 << Progress.GATED_ITEMS.find("cyclone_bomb"), "mask has the cyclone bomb")
	_check(Progress.is_done("mix_1") and Progress.recipes().filter(func(q): return q["found"]).size() == 1, "first recipe: Tinkerer + listed")
	var c0 := Progress.coins()
	var r4 := Progress.mix("bomb", "gust_fan")
	_check(not r4["ok"] and Progress.coins() == c0, "a recipe already made costs nothing")
	# the shop sells the shop-only items; Adventure can hand one over
	var row_ok := false
	for row in Progress.shop_items():
		if row["key"] == "item_magnet" and not row["owned"] and int(row["price"]) == int(Progress.PRICE_ITEM["magnet"]): row_ok = true
	_check(row_ok, "shop row for the magnet")
	var shop1 := Progress.is_done("shop_1")
	_check(Progress.buy("item_magnet") and Progress.item_unlocked("magnet") and Progress.coins() == c0 - int(Progress.PRICE_ITEM["magnet"]) + (0 if shop1 else int(Progress.challenge("shop_1")["coins"])), "buy the magnet")
	Progress.give_item("thunder_drum")
	_check(Progress.item_unlocked("thunder_drum") and Progress.album("thunder_drum")["found"] >= 1, "give_item")
	_check(Progress.can_mix_part("thunder_drum"), "an owned item is a part")
	var r5 := Progress.mix("thunder_drum", "sword")
	_check(r5["ok"] and r5["made"] == "storm_blade", "sword + thunder drum = storm blade")
	var want := 0
	for n in ["magnet", "thunder_drum", "cyclone_bomb", "storm_blade"]: want |= 1 << Progress.GATED_ITEMS.find(n)
	_check(Progress.unlocked_item_mask() == want, "mask %d == %d" % [Progress.unlocked_item_mask(), want])
	# album challenges, and everything survives a save / load
	var names: Array = []
	for e in Sim.ALBUM: names.append(str(e[1]))
	var batch := {}
	for i in 10: batch[names[i]] = {"found": 1}
	Progress.album_record(batch)
	_check(Progress.is_done("album_10") and not Progress.is_done("album_all"), "Collector after 10 kinds")
	Progress.save()
	Progress._loaded = false
	_check(Progress.album("bomb")["used"] == 3 and Progress.item_unlocked("storm_blade") and Progress.item_unlocked("magnet") and Progress.recipes().filter(func(q): return q["found"]).size() == 2, "album, recipes and items round-trip the save")
	print("  items: album %d%%, %d recipes, mask %d, %d coins" % [Progress.album_progress()["percent"], Progress.stat("recipes"), Progress.unlocked_item_mask(), Progress.coins()])

## Fighter mastery (levels, titles, frames, extra win quotes, coins once each), the Remix's own records and unlock,
## and co-op clears (the partner's fighter gets the clear on its record only).
func _mastery_and_remix() -> void:
	Progress.reset(true)
	var fid := "zazzy"
	var other := "tiki"
	_check(Progress.mastery(fid)["level"] == 0 and Progress.mastery_title(fid) == "" and not Progress.remix_unlocked(), "fresh: no mastery, Remix locked")
	var win := {"fid": fid, "won": true, "kos": 2, "dmg": 300, "items": 0, "mode": "versus", "fighters": 2, "humans": 1, "teams": 0, "secs": 60.0, "boss": ""}
	for i in 3: Progress.event("fight_end", win)
	var m1 := Progress.mastery(fid)
	_check(m1["level"] == 1 and m1["title"] == "Contender" and m1["frame"] == 0, "3 wins: level 1 Contender (%s)" % str(m1))
	_check(Progress.is_done("mastery_1"), "mastery_1 challenge")
	var toast_found := false
	for t in Progress.toasts: if str(t["title"]).begins_with("MASTERY LEVEL"): toast_found = true
	_check(toast_found, "a mastery toast")
	_check(Progress.mastery_quotes(fid).is_empty(), "no extra quote yet")
	for i in 5: Progress.event("fight_end", win)   # 8 wins, 16 KOs: Bruiser (+ the first quote)
	var m2 := Progress.mastery(fid)
	_check(m2["level"] == 2 and Progress.mastery_quotes(fid).size() == 1 and m2["next"]["id"] == "w10", "15 KOs: level 2 and a quote (%s)" % str(m2["level"]))
	var c0 := Progress.coins()
	Progress.event("fight_end", {"fid": fid, "won": false, "kos": 0, "dmg": 0, "items": 0, "mode": "versus", "fighters": 2, "humans": 1, "teams": 0, "secs": 60.0, "boss": ""})
	_check(Progress.coins() == c0 + Progress.COIN_FIGHT, "mastery coins paid once (%d -> %d)" % [c0, Progress.coins()])
	# an Arcade clear with an S rank: Champion + S-Class; the Remix opens
	Progress.event("arcade_clear", {"fid": fid, "rank": "S", "score": 150000, "ticks": 36000, "continues": 0})
	var m3 := Progress.mastery(fid)
	_check(m3["level"] == 4 and Progress.remix_unlocked() and Progress.mastery_quotes(fid).size() == 2, "arcade S clear: level 4 (%d), Remix open, 2 quotes" % m3["level"])
	_check(m3["frame"] == 1 and Progress.mastery_frame(fid) == 1, "bronze frame at level 3+")
	_check(Progress.is_done("mastery_4"), "mastery_4 challenge")
	# a Remix clear in co-op: own tallies, the fighter's remix record, the partner's record (guest), co-op challenge
	var clears_before := Progress.stat("arcade_clears")
	Progress.event("arcade_clear", {"fid": fid, "rank": "A", "score": 210000, "ticks": 40000, "continues": 0, "remix": true, "coop": true})
	Progress.event("arcade_clear", {"fid": other, "rank": "A", "score": 210000, "ticks": 40000, "continues": 0, "remix": true, "coop": true, "guest": true})
	var r := Progress.fighter_record(fid)
	var ro := Progress.fighter_record(other)
	_check(Progress.stat("remix_clears") == 1 and Progress.stat("arcade_clears") == clears_before, "a Remix clear counts once, apart from the Arcade's")
	_check(bool(r["remix_cleared"]) and str(r["remix_rank"]) == "A" and int(r["remix_best_score"]) == 210000, "the fighter's Remix record")
	_check(bool(ro["remix_cleared"]) and not bool(ro["cleared"]), "the partner's fighter gets the Remix clear")
	_check(Progress.is_done("remix_clear") and Progress.is_done("remix_one_credit") and Progress.is_done("coop_clear"), "Remix / co-op challenges")
	_check(Progress.remix_best_rank() == "A", "Remix best rank")
	_check(Progress.mastery(fid)["level"] == 5 and Progress.mastery(other)["level"] == 1, "Remix Champion level (zazzy %d, tiki %d)" % [Progress.mastery(fid)["level"], Progress.mastery(other)["level"]])
	# the signature title at the top milestone
	for i in 45: Progress.event("fight_end", win)
	var m4 := Progress.mastery(fid)
	_check(m4["level"] == 8 and m4["title"] == "Storm Rider" and m4["frame"] == 4 and m4["next"].is_empty(), "50 wins: level 8, Storm Rider, prism frame (%s, %s, %d)" % [m4["level"], m4["title"], m4["frame"]])
	_check(Progress.stat("mastery_best") == 8 and Progress.stat("mastery_total") == 9 and Progress.is_done("mastery_max"), "mastery stats")
	Progress.save()
	Progress._loaded = false
	_check(Progress.mastery(fid)["level"] == 8 and Progress.remix_best_rank() == "A", "mastery and Remix records round-trip the save")
	# the milestones already paid round-trip too: after a reload, the next fight must not pay them all again
	var coins_before := Progress.coins()
	var toasts_before := Progress.toasts.size()
	Progress.event("fight_end", {"fid": fid, "won": false, "kos": 0, "dmg": 0, "items": 0})
	var paid_again := Progress.coins() - coins_before
	_check(paid_again < 200 and Progress.toasts.size() - toasts_before == 0, "after a reload no mastery milestone is paid twice (coins +%d, %d new mastery toasts)" % [paid_again, Progress.toasts.size() - toasts_before])
	print("  mastery: %s lv %d (%s), %s lv %d, %d coins" % [fid, Progress.mastery(fid)["level"], Progress.mastery_title(fid), other, Progress.mastery(other)["level"], Progress.coins()])

## Weekly challenges: three different ones, the same for the same week, counted from the week's start, paid once.
func _weekly() -> void:
	var w := Progress.week_no()
	var a := Progress.weekly_picks(w)
	var b := Progress.weekly_picks(w)
	var distinct: bool = a.size() == Progress.WEEKLY_COUNT and a[0] != a[1] and a[1] != a[2] and a[0] != a[2]
	_check(distinct and a == b, "weekly: 3 different picks, the same each time this week")
	var other := false
	for k in range(1, 6):
		if Progress.weekly_picks(w + k) != a: other = true
	_check(other, "weekly: other weeks pick others")
	var party_weeks := 0
	var two := false
	for k in 200:
		var n := 0
		for i in Progress.weekly_picks(w + k):
			if Progress.PARTY_WEEKLY.has(str(Progress.WEEKLY_POOL[i][0])): n += 1
		if n > 0: party_weeks += 1
		if n > 1: two = true
	_check(not two and party_weeks > 30, "weekly: a party-mode challenge in %d of 200 weeks, never two" % party_weeks)
	_check(Progress.week_no(1704672000.0 - float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0) == Progress.week_no(1704672000.0 + 6 * 86400.0 - float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0), "weekly: Monday to Sunday is one week")
	var list := Progress.weekly()
	var e: Array = Progress.WEEKLY_POOL[a[0]]
	var stat: String = str(e[0])
	_check(int(list[0]["have"]) == 0, "weekly: starts at 0 (base taken)")
	var coins0 := Progress.coins()
	var toasts0 := Progress.toasts.size()
	(Progress._d["stats"] as Dictionary)[stat] = int((Progress._d["stats"] as Dictionary).get(stat, 0)) + int(e[1])
	Progress.refresh()
	var list2 := Progress.weekly()
	_check(bool(list2[0]["done"]) and Progress.coins() >= coins0 + int(e[3]) and Progress.toasts.size() > toasts0, "weekly: done pays %d coins with a toast" % int(e[3]))
	var coins1 := Progress.coins()
	Progress.refresh()
	_check(Progress.coins() == coins1, "weekly: paid once")

## Coins scale with the CPU difficulty played against (Progress.DIFF_COIN_MULT): Survival's 4 wins pay 45 / 60 / 90;
## no diff (Remix, Daily, Adventure, people only) pays as before.
func _diff_rewards() -> void:
	var got := []
	for d in [0, 1, 2, -1]:
		var c0 := Progress.coins()
		var data := {"wins": 4}
		if d >= 0: data["diff"] = d
		Progress.event("survival_over", data)
		got.append(Progress.coins() - c0)
	var base := 4 * Progress.COIN_SURVIVAL_WIN
	_check(got == [45, base, 90, base], "difficulty scales coins (%s)" % str(got))
	_check(Progress.diff_coin_text(2).ends_with("1.5") and Progress.diff_coin_text(1).ends_with("1"), "difficulty coin text")

## Adventure depth (2026-11-04): told recipes show but don't count; Heroic / kit / relic / Clobber Mode tallies;
## the first clear opens Heroic and the locked kits.
func _adventure_depth() -> void:
	Progress.reset(true)
	var fid: String = FighterDB.defs[0]["id"]
	_check(not Progress.adv_unlocked(), "adventure: nothing opened before a clear")
	Progress.adv_recipe_told("tonic")
	_check(Progress.adv_recipe_known("tonic") and Progress.stat("adv_recipes") == 0, "adventure: a told recipe shows on the bench but isn't found")
	Progress.adv_recipe_found("tonic", fid)
	_check(Progress.stat("adv_recipes") == 1 and Progress.is_done("adv_mix_1"), "adventure: making it finds it")
	for r in Adventure.MIX_RECIPES: Progress.adv_recipe_found(str(r[0]), fid)
	_check(Progress.stat("adv_recipes") == Adventure.MIX_RECIPES.size() and Progress.is_done("adv_mix_8") and Progress.is_done("adv_mix_all"), "adventure: all %d recipes -> Recipe Collector + Bench Master" % Adventure.MIX_RECIPES.size())
	var mx := 0
	for ch in Progress.CHALLENGES:
		if str(ch["id"]) == "adv_mix_all": mx = int(ch["need"])
	_check(mx == Adventure.MIX_RECIPES.size(), "adventure: Bench Master needs every recipe (%d)" % mx)
	Progress.event("adventure_end", {"fid": fid, "cleared": false, "nodes": 7, "score": 50000, "seed": 1, "coins": 0, "elites": 1, "heroic": false, "kit": "merchant", "relics": 8, "pcs": 6})
	_check(Progress.is_done("adv_relics_8") and not Progress.is_done("adv_clobber") and not Progress.adv_unlocked(), "adventure: 8 relics carried; a lost run opens nothing")
	for kit in ["merchant", "scrapper", "merchant"]:
		Progress.event("adventure_end", {"fid": fid, "cleared": true, "nodes": 12, "score": 150000, "seed": 2, "coins": 0, "elites": 2, "heroic": false, "kit": kit, "relics": 3, "pcs": 2})
	_check(Progress.adv_unlocked() and Progress.is_done("adv_clobber") and Progress.stat("adv_kits") == 2 and not Progress.is_done("adv_kits"), "adventure: a clear opens Heroic; 2 kits so far (the same kit twice counts once)")
	_check(not Progress.is_done("adv_heroic"), "adventure: no Heroic clear yet")
	Progress.event("adventure_end", {"fid": fid, "cleared": true, "nodes": 12, "score": 200000, "seed": 3, "coins": 0, "elites": 2, "heroic": true, "kit": "stonecaller", "relics": 4, "pcs": 0})
	_check(Progress.is_done("adv_heroic") and Progress.is_done("adv_kits"), "adventure: a Heroic clear with a third kit")

## The Versus party modes' challenges (Progress.PARTY_STATS): a round won and a round's points, per mode.
func _party_modes() -> void:
	var fid: String = FighterDB.defs[1]["id"]
	var base := {"fid": fid, "kos": 0, "dmg": 100, "items": 0, "mode": "versus", "fighters": 4, "humans": 1, "teams": 0, "secs": 180.0, "boss": ""}
	for id in ["keeper_win", "keeper_100", "hill_win", "hill_80", "bomb_win", "bomb_5"]: _check(not Progress.is_done(id), "party challenge not done yet: " + id)
	var lost := base.duplicate(); lost["won"] = false; lost["party"] = Sim.PARTY_KEEPER; lost["pts"] = 120
	Progress.event("fight_end", lost)
	_check(Progress.is_done("keeper_100") and not Progress.is_done("keeper_win"), "Stone Keeper: 120 points (lost) -> Hoarder only")
	var w := base.duplicate(); w["won"] = true; w["party"] = Sim.PARTY_HILL; w["pts"] = 12
	Progress.event("fight_end", w)
	_check(Progress.is_done("hill_win") and not Progress.is_done("hill_80") and not Progress.is_done("keeper_win"), "King of the Hill win, 12 points -> King of the Hill only")
	w["pts"] = 81
	w["won"] = false
	Progress.event("fight_end", w)
	_check(Progress.is_done("hill_80"), "King of the Hill 81 points -> Squatter")
	var b := base.duplicate(); b["won"] = true; b["party"] = Sim.PARTY_BOMB; b["pts"] = 90
	for i in 4: Progress.event("fight_end", b)
	_check(Progress.is_done("bomb_win") and not Progress.is_done("bomb_5"), "Bomb Tag: 4 wins -> Hot Potato only")
	Progress.event("fight_end", b)
	_check(Progress.is_done("bomb_5") and Progress.stat("bombtag_wins") == 5, "Bomb Tag: 5 wins -> Cool Under Fire")
	var plain := base.duplicate(); plain["won"] = true
	Progress.event("fight_end", plain)
	_check(not Progress.is_done("keeper_win") and Progress.stat("keeper_wins") == 0, "a plain fight counts for no party mode")
	print("party modes: keeper_best %d  hill_best %d  bombtag_wins %d" % [Progress.stat("keeper_best"), Progress.stat("hill_best"), Progress.stat("bombtag_wins")])
