extends SceneTree
## Headless checks for replays and Daily share codes:
##   - the instant KO replay: a CPU fight recorded by view/replay_recorder.gd, the KO's ring state re-simulated into
##     a separate state lands on the live fight's checksum at the KO tick (and the live state is untouched);
##   - whole-match replays: a Versus match of several rounds, and a two-fight run (two segments), saved with
##     ReplayStore.save_match, loaded and played back to the same end checksums, stored checkpoints included;
##   - pins (never rotated out), the version stamp (old format / other build / changed sim listed as unplayable),
##     broken marks;
##   - Daily Brawl share codes (view/daily_code.gd): round trips, every one-character edit caught, other days
##     refused, pasted text; friends' scores kept per day (Progress).
## Uses user://replays_test/ and a throwaway progress file. usage: godot --headless --path . -s tests/replay_test.gd

const Rec := preload("res://view/replay_recorder.gd")
const DailyCode := preload("res://view/daily_code.gd")

var fails := 0

func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL: ", what)
	else:
		print("  ok: ", what)

func _init() -> void:
	FighterDB.ensure_loaded()
	OS.set_environment("PROGRESS_FILE", "user://replay_test_progress.cfg")
	Progress.reset(true)
	ReplayStore.DIR = "user://replays_test/"
	_wipe()
	var t0 := Time.get_ticks_msec()
	_ko_replay()
	_whole_match()
	_run_segments()
	_pins_and_stamps()
	_share_codes()
	_wipe()
	for sfx in ["", ".bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path("user://replay_test_progress.cfg") + sfx)   # (SaveFile keeps a .bak)
	print("REPLAY TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails, "  (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	quit(1 if fails > 0 else 0)

func _wipe() -> void:
	var d := ReplayStore.DIR
	if DirAccess.dir_exists_absolute(d):
		for f in DirAccess.get_files_at(d): DirAccess.remove_absolute(d + f)

func _bots(s: SimState, level: float) -> Array:
	var out: Array = []
	for p in 4:
		var b := CpuBot.new(p, 17 + p * 31)
		b.level = level
		out.append(b)
	return out

func _inputs(s: SimState, bots: Array) -> PackedByteArray:
	var b := PackedByteArray([0, 0, 0, 0])
	for p in 4:
		if p < s.fighters.size() and s.fighters[p][D.F_ACTIVE] == 1: b[p] = bots[p].next_input(s)
	return b

## Run s with CPUs through the recorder until stop(s) or max ticks. Returns ticks run.
func _run(s: SimState, rec: RefCounted, bots: Array, stop: Callable, max_ticks: int, chain := false) -> int:
	var n := 0
	while n < max_ticks and not stop.call(s):
		var inp := _inputs(s, bots)
		rec.before_step(s, inp, chain)
		Sim.step(s, inp)
		rec.after_step(s)
		n += 1
	return n

# ------------------------------------------------------------------ instant replay

func _ko_replay() -> void:
	print("instant KO replay:")
	var s := Sim.new_match([0, 1, 2, 3], 4242, 2)
	Sim.set_rules(s, 90, 2, 1)
	s.countdown = Sim.COUNT_GO
	var rec := Rec.new()
	var bots := _bots(s, 0.85)
	var n := _run(s, rec, bots, func(st: SimState): return st.round_over >= 75, 90 * 60 + 1400)   # (time limit + 10 s sudden death + the round-over beat)
	_check(s.round_over >= 75, "the round ended (%d ticks)" % n)
	_check(not rec.moments.is_empty(), "KOs were spotted (%d)" % rec.moments.size())
	var m: Dictionary = rec.pick(2, true)
	if m.is_empty():
		_check(false, "a moment to replay at the round's end (round ended by %s)" % ("time" if rec.round_end_n < 0 else "KO"))
		return
	_check(int(m["n"]) - int(m["snap_n"]) >= Rec.LEAD or int(m["snap_n"]) == rec.round_n, "the ring state is ~3 s before the KO (%d ticks)" % (int(m["n"]) - int(m["snap_n"])))
	var live_sum := s.checksum()
	var t0 := Time.get_ticks_usec()
	var re: SimState = rec.resim_to(m)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check(re.checksum() == int(m["sum"]), "re-simulation matches the live fight's checksum at the KO tick (%s KO of P%d, %d ticks re-run in %.0f ms)" % [m["kind"], int(m["victim"]) + 1, int(m["n"]) - int(m["snap_n"]), ms])
	_check(re.fighters[int(m["victim"])][D.F_HP] <= 0, "the re-simulated victim is down at the KO tick")
	_check(s.checksum() == live_sum and re != s, "the live state is untouched by the replay")
	# carrying on past the KO, to where the instant replay ends, still tracks the live run: replay the whole log
	var whole := rec.start.clone()
	for i in rec.ticks(): Sim.step(whole, rec.input_at(i))
	_check(whole.checksum() == s.checksum(), "the recorded log replays the whole round to the live state")
	# the deciding-KO setting: only on a deciding round
	_check(rec.pick(1, false).is_empty() and not rec.pick(1, true).is_empty() and rec.pick(0, true).is_empty(), "level 0 off / level 1 only when deciding")

# ------------------------------------------------------------------ whole matches

func _whole_match() -> void:
	print("whole-match replay:")
	var s := Sim.new_match([0, 1, -1, -1], 777, 3)
	Sim.set_rules(s, 30, 2, 1)   # (short rounds: time-outs keep it quick)
	var rec := Rec.new()
	var bots := _bots(s, 0.85)
	# play until someone has 2 round wins and the deciding round is 95 ticks past its end (where the game saves)
	var decided := func(st: SimState) -> bool:
		if st.round_over < 95 or st.winner < 0: return false
		return st.wins[st.winner] + 1 >= 2
	var n := _run(s, rec, bots, decided, 12000)
	_check(decided.call(s), "a first-to-2 match finished (%d ticks, %d rounds)" % [n, s.round_no + 1])
	_check(s.round_no >= 1, "more than one round")
	var segs: Array = rec.all_segments()
	_check(segs.size() == 1, "one segment for a Versus match")
	(segs[0]["checks"] as Dictionary)[rec.ticks()] = s.checksum()
	var path := ReplayStore.save_match("", segs, {"mode": "versus", "stage": 3, "fighters": ["a", "b", "", ""], "kinds": ["human", "cpu", "cpu", "cpu"], "winner": s.winner, "wins": Array(s.wins), "rounds": s.round_no + 1})
	_check(path != "", "match saved")
	var rp := ReplayStore.load_replay(path)
	_check(rp.get("ok", false), "match loads: " + str(rp.get("why", "")))
	if not rp.get("ok", false): return
	var lsegs: Array = rp["segs"]
	var st: SimState = (lsegs[0]["start"] as SimState).clone()
	var lg: PackedByteArray = lsegs[0]["log"]
	var ck: Dictionary = lsegs[0]["checks"]
	var rounds_seen := {}
	var bad_checks := 0
	for i in lg.size() / 4:
		Sim.step(st, lg.slice(i * 4, i * 4 + 4))
		rounds_seen[st.round_no] = true
		if ck.has(i + 1) and int(ck[i + 1]) != st.checksum(): bad_checks += 1
	_check(st.checksum() == s.checksum(), "played back round after round to the same end state (%d rounds)" % rounds_seen.size())
	_check(rounds_seen.size() == s.round_no + 1, "every round is in the replay")
	_check(ck.size() >= 2 and bad_checks == 0, "stored checkpoints all match (%d)" % ck.size())
	var head: Dictionary = rp["info"]
	_check(int(head["rounds"]) == s.round_no + 1 and int(head["ticks"]) == n, "header: rounds and ticks")
	# saved again after another round (a match is rewritten in place, not added again)
	var p2 := ReplayStore.save_match(path, segs, head)
	_check(p2 == path and ReplayStore.list().size() == 1, "re-saving a match overwrites its file")

func _run_segments() -> void:
	print("run of fights (segments):")
	var rec := Rec.new()
	var ends: Array = []
	for k in 2:
		var s := Sim.new_match([0, 2, -1, -1], 900 + k, k)
		Sim.set_rules(s, 20, 2, 1)
		var bots := _bots(s, 0.85)
		_run(s, rec, bots, func(st: SimState): return st.round_over >= 95, 20 * 60 + 200, true)
		ends.append(s.checksum())
	var segs: Array = rec.all_segments()
	_check(segs.size() == 2, "two fights, two segments")
	var path := ReplayStore.save_match("", segs, {"mode": "survival", "stage": 0, "fighters": ["a", "b"], "kinds": ["human", "cpu"], "winner": -1, "rounds": 1})
	var rp := ReplayStore.load_replay(path)
	_check(rp.get("ok", false) and (rp["segs"] as Array).size() == 2, "run loads with both fights")
	if not rp.get("ok", false): return
	var all_ok := true
	for k in 2:
		var st: SimState = (rp["segs"][k]["start"] as SimState).clone()
		var lg: PackedByteArray = rp["segs"][k]["log"]
		for i in lg.size() / 4: Sim.step(st, lg.slice(i * 4, i * 4 + 4))
		if st.checksum() != int(ends[k]): all_ok = false
	_check(all_ok, "each fight plays back to its own end state")
	_check(ReplayStore.rounds_text(rp["info"]) == "2 fights", "listed as 2 fights")

# ------------------------------------------------------------------ pins, stamps

func _tiny(tag: String) -> String:
	var s := Sim.new_match([0, 1, -1, -1], 5, 2)
	var lg := PackedByteArray()
	lg.resize(4 * 30)
	return ReplayStore.save_match("", [{"start": s, "log": lg, "checks": {}}], {"mode": tag, "stage": 2, "fighters": ["a", "b"], "kinds": [], "winner": 0, "rounds": 1})

func _pins_and_stamps() -> void:
	print("pins and version stamps:")
	_wipe()
	var keep := _tiny("pinned")
	_check(ReplayStore.set_pinned(keep, true) and ReplayStore.is_pinned(keep), "pinned")
	for i in ReplayStore.KEEP + 3:
		_tiny("loose")
		OS.delay_msec(3)
	var rows := ReplayStore.list()
	var loose := 0
	for r in rows:
		if not r["pinned"]: loose += 1
	_check(FileAccess.file_exists(keep), "a pinned replay isn't rotated out")
	_check(loose == ReplayStore.KEEP, "only KEEP unpinned replays kept (%d)" % loose)
	_check(rows[0]["path"] == keep and rows[0]["pinned"], "pinned ones listed first")
	ReplayStore.set_pinned(keep, false)
	_check(FileAccess.file_exists(keep), "unpinned: kept for now (it can be pinned again; it used to be deleted on the spot)")
	ReplayStore._prune()   # (what saving the next match does)
	_check(not FileAccess.file_exists(keep), "unpinned: rotated out as the oldest when the next match is saved")
	# the stamp: other builds, older format, changed sim, broken
	var p := _tiny("stamp")
	_check(ReplayStore.load_replay(p).get("ok", false), "fresh replay playable")
	for t in [["version", "0.0.1", "recorded with v0.0.1"], ["simfp", 12345, "fighting has changed"], ["format", 1, "old replay format"], ["sig", 99, "fighters have changed"]]:
		var f := FileAccess.open(p, FileAccess.READ)
		var raw: Dictionary = f.get_var()
		f.close()
		var was: Variant = raw["head"][t[0]]
		raw["head"][t[0]] = t[1]
		var f2 := FileAccess.open(p, FileAccess.WRITE)
		f2.store_var(raw)
		f2.close()
		var lr := ReplayStore.load_replay(p)
		var listed: Dictionary = {}
		for r in ReplayStore.list():
			if r["path"] == p: listed = r
		_check(not lr.get("ok", true) and str(lr.get("why", "")).contains(str(t[2])) and not listed.get("ok", true), "%s changed: unplayable (%s)" % [t[0], lr.get("why", "")])
		raw["head"][t[0]] = was
		var f3 := FileAccess.open(p, FileAccess.WRITE)
		f3.store_var(raw)
		f3.close()
	ReplayStore.mark_broken(p, "drifted")
	_check(not ReplayStore.load_replay(p).get("ok", true), "a replay marked broken is unplayable")
	# an old-format (one round) file from before whole matches
	var old := ReplayStore.DIR + "20200101_000000_000.rpl"
	var fo := FileAccess.open(old, FileAccess.WRITE)
	fo.store_var({"head": {"format": 1, "version": ReplayStore.version()}, "start": {}, "log": PackedByteArray()})
	fo.close()
	var found := false
	for r in ReplayStore.list():
		if r["path"] == old: found = not r["ok"] and str(r["why"]).contains("old replay format")
	_check(found, "old-format replay listed as unplayable")
	_wipe()

# ------------------------------------------------------------------ share codes

func _share_codes() -> void:
	print("Daily share codes:")
	var date := Progress.today()   # (today, not a fixed day: friends' scores older than a fortnight are dropped on save)
	var fid: String = Progress.daily_plan(date)["fid"]
	var cases := [[0, 0], [123450, 3], [41943030, 2], [5000, 1], [987650, 3]]
	var rt := true
	for c in cases:
		var code := DailyCode.encode(date, fid, int(c[0]), int(c[1]))
		var d := DailyCode.decode(code, date)
		if not (d.get("ok", false) and int(d["score"]) == int(c[0]) and int(d["wins"]) == int(c[1]) and str(d["date"]) == date and str(d["fid"]) == fid): rt = false
		if code.length() != 14: rt = false
	_check(rt, "encode / decode round trip (e.g. %s)" % DailyCode.encode(date, fid, 123450, 3))
	var code := DailyCode.encode(date, fid, 123450, 3)
	var raw := DailyCode.normalize(code)
	var slipped := 0
	var tried := 0
	for i in raw.length():
		for ch in DailyCode.ALPHABET:
			if ch == raw[i]: continue
			var t := raw.substr(0, i) + ch + raw.substr(i + 1)
			tried += 1
			if DailyCode.decode(t, "").get("ok", false): slipped += 1
	_check(slipped == 0, "every one-character edit is caught (%d tried)" % tried)
	var swapped := raw.substr(0, 3) + raw[4] + raw[3] + raw.substr(5)
	_check(raw[3] == raw[4] or not DailyCode.decode(swapped, "").get("ok", false), "two swapped characters caught")
	_check(not DailyCode.decode(DailyCode.encode("2026-10-30", str(Progress.daily_plan("2026-10-30")["fid"]), 5000, 1), date).get("ok", true), "a code for another day is refused")
	_check(DailyCode.decode(DailyCode.encode("2026-10-30", str(Progress.daily_plan("2026-10-30")["fid"]), 5000, 1), "2026-10-30").get("ok", false), "... but accepted for its own day")
	_check(not DailyCode.decode("ABCD-EFGH", date).get("ok", true) and not DailyCode.decode("ABCD-EFGH-JKU!", date).get("ok", true), "wrong length / characters refused")
	_check(DailyCode.decode(code.to_lower().replace("0", "o").replace("-", " "), date).get("ok", false), "lower case, spaces and O-for-0 still read")
	var share := DailyCode.share_text("Anna", date, 123450, code)
	var sp: Array = DailyCode.split_paste(share)
	_check(str(sp[0]) == "Anna" and DailyCode.decode(str(sp[1]), date).get("ok", false), "pasted share text: name and code (%s)" % share)
	var sp2: Array = DailyCode.split_paste("Bob " + code)
	_check(str(sp2[0]) == "Bob" and DailyCode.normalize(str(sp2[1])) == raw, "\"name code\" pasted")
	var b := DailyCode.encode(date, fid, 123460, 3)
	_check(b != code and DailyCode.normalize(b).substr(0, 6) != raw.substr(0, 6), "a 10-point different score gives a very different code")
	# friends kept per day, alongside your best
	Progress.event("daily_result", {"date": date, "fid": fid, "score": 98000, "cleared": false, "wins": 2})
	_check(Progress.daily_best_wins(date) == 2 and Progress.daily_code(date) == DailyCode.encode(date, fid, 98000, 2), "your best run's code")
	Progress.add_daily_friend(date, "Anna", 123450, 3, code)
	Progress.add_daily_friend(date, "Anna B", 123450, 3, code)
	var fr := Progress.daily_friends(date)
	_check(fr.size() == 1 and str(fr[0]["name"]) == "Anna B" and int(fr[0]["score"]) == 123450, "friend's score kept (once per code)")
	_check(Progress.daily_friends("2026-10-30").is_empty(), "friends are per day")
