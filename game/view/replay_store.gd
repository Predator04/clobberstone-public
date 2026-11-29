extends RefCounted
class_name ReplayStore
## Saved replays in user://replays/ (one .rpl file each). A replay is a whole match: every round of a Versus match,
## or every fight of a Survival / Daily Brawl / Arcade run, as segments (a segment = the SimState a fight started
## from plus every tick's four input bytes, flat; the rounds of a Versus match roll over inside Sim.step, so a match
## is one segment). Clips saved in the Theater are short segments of their own (head "clip": true).
##
## The newest KEEP unpinned replays are kept; pinned ones (pins.cfg) are never rotated out (at most PIN_MAX).
## Each file is stamped with the game version, the netcode's NET_PROTOCOL, the fighter data's signature and a
## fingerprint of the simulation itself (sim_fingerprint: a short scripted fight's checksum, so a changed sim is
## caught even when the version number wasn't bumped). A replay only plays back on a build that matches all four;
## the rest are listed as unplayable with the reason. Checksums every CHECK_EVERY ticks are stored too: a replay
## that drifts while playing is marked broken (mark_broken) and listed as unplayable from then on.

static var DIR := "user://replays/"   # (tests point it elsewhere)
const KEEP := 10          # unpinned replays kept (whole matches / runs, not rounds)
const PIN_MAX := 20
const FORMAT := 2         # 1: one round ({head, start, log}); 2: segments ({head, segs: [{start, log, checks}]})
const CHECK_EVERY := 600

static var _fp := 0
static var _fp_done := false

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))

static func protocol() -> int:
	var sc: Script = load("res://net/net_session.gd")
	if sc == null: return 0
	return int(sc.get_script_constant_map().get("NET_PROTOCOL", 0))

## A fingerprint of the simulation code: four fighters, a fixed seed and 300 ticks of scripted presses, checksummed.
## Any change to the sim that matters to a replay almost surely changes it. Worked out once (~0.1 s).
static func sim_fingerprint() -> int:
	if _fp_done: return _fp
	_fp_done = true
	FighterDB.ensure_loaded()
	var n: int = FighterDB.defs.size()
	if n == 0: return 0
	var s := Sim.new_match([0, 1 % n, 2 % n, 3 % n], 777, 2)
	Sim.set_rules(s, 180, 3, 1)
	var x := 12345
	for i in 300:
		var b := PackedByteArray([0, 0, 0, 0])
		for p in 4:
			x = (x * 1103515245 + 12345) & 0x7FFFFFFF
			b[p] = (x >> 16) & 0xFF
		Sim.step(s, b)
	_fp = s.checksum()
	return _fp

static func _stamp(head: Dictionary) -> void:
	var d := Time.get_datetime_dict_from_system()
	head["format"] = FORMAT
	head["version"] = version()
	head["protocol"] = protocol()
	head["sig"] = FighterDB.signature
	head["simfp"] = sim_fingerprint()
	head["date"] = "%04d-%02d-%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]

static func _new_path() -> String:
	var d := Time.get_datetime_dict_from_system()
	var stamp := "%04d%02d%02d_%02d%02d%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"], d["second"]]
	var path := DIR + stamp + "_%03d.rpl" % (int(Time.get_unix_time_from_system() * 1000.0) % 1000)   # (the clock's own milliseconds: names sort oldest first)
	while FileAccess.file_exists(path): path = path.replace(".rpl", "b.rpl")
	return path

## Save a match. segs: [{start: SimState, log: PackedByteArray (4 bytes a tick), checks: {tick: checksum}}].
## path: "" for a new file, or the file this match was saved to before (a Versus match is saved after every round,
## overwriting its file, so a match left half-way still keeps its rounds). pin: pin it too (Theater clips).
## Returns the path ("" on failure).
static func save_match(path: String, segs: Array, info: Dictionary, pin := false) -> String:
	if segs.is_empty(): return ""
	var head := info.duplicate()
	_stamp(head)
	var out_segs: Array = []
	var ticks := 0
	for sg in segs:
		var st: SimState = sg["start"]
		var lg: PackedByteArray = sg["log"]
		ticks += lg.size() / 4
		out_segs.append({"start": state_to_dict(st), "sum": st.checksum(), "log": lg, "checks": (sg.get("checks", {}) as Dictionary).duplicate()})
	head["ticks"] = ticks
	head["segs"] = segs.size()
	if path == "" or not path.begins_with(DIR): path = _new_path()
	# (written whole to a .tmp and renamed into place: a crash or a full disk never leaves half a replay; the same
	# bytes FileAccess.store_var writes, so older builds read it)
	if not SaveFile.write_bytes(path, SaveFile.var_bytes({"head": head, "segs": out_segs})): return ""
	_unbreak(path)
	if pin: set_pinned(path, true)   # (before pruning, so a pinned clip doesn't push a match out)
	_prune()
	return path

## One finished fight (start = the SimState at its first tick, log = Array of 4-byte PackedByteArrays): a match of
## one segment. (Kept for tests and older callers.)
static func save_fight(start: SimState, log: Array, info: Dictionary) -> String:
	return save_match("", [{"start": start, "log": flat_log(log), "checks": {}}], info)

static func flat_log(log: Array) -> PackedByteArray:
	var flat := PackedByteArray()
	flat.resize(log.size() * 4)
	for i in log.size():
		var b: PackedByteArray = log[i]
		for k in 4: flat[i * 4 + k] = b[k] if k < b.size() else 0
	return flat

static func _prune() -> void:
	var pins := _pins()
	var loose: Array = []
	for fn in _files():
		if not pins.has(fn): loose.append(fn)
	while loose.size() > KEEP:
		var fn: String = loose.pop_front()
		DirAccess.remove_absolute(DIR + fn)
		_unbreak(DIR + fn)

static func _files() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(DIR): return out
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".rpl"): out.append(f)
	out.sort()   # (names start with the date and time: oldest first)
	return out

# ------------------------------------------------------------------ pins and broken marks (pins.cfg)

static func _cfg() -> ConfigFile:
	var c := SaveFile.load_cfg(DIR + "pins.cfg", false)   # (damaged: its .bak, else none pinned)
	return c if c != null else ConfigFile.new()

static func _save_cfg(c: ConfigFile) -> void:
	SaveFile.save_cfg(c, DIR + "pins.cfg")

static func _pins() -> Array:
	var c := _cfg()
	return Array(c.get_section_keys("pins")) if c.has_section("pins") else []

static func is_pinned(path: String) -> bool:
	return _pins().has(path.get_file())

static func pin_count() -> int:
	var n := 0
	for fn in _pins():
		if FileAccess.file_exists(DIR + str(fn)): n += 1
	return n

## Pin or unpin. False when it's full (PIN_MAX) and can't pin another.
static func set_pinned(path: String, on: bool) -> bool:
	var c := _cfg()
	var fn := path.get_file()
	if on:
		if not c.has_section_key("pins", fn) and pin_count() >= PIN_MAX: return false
		c.set_value("pins", fn, true)
	elif c.has_section_key("pins", fn):
		c.erase_section_key("pins", fn)
	_save_cfg(c)
	# (no pruning on UNPIN: with the store full, the replay just unpinned was the oldest loose one and was deleted on
	# the spot, under the player's cursor. It now stays until the next match is saved, and can be pinned again)
	return true

## A replay that drifted while playing (its stored checksums no longer match): listed as unplayable from now on.
static func mark_broken(path: String, why: String) -> void:
	var c := _cfg()
	c.set_value("broken", path.get_file(), why)
	_save_cfg(c)

static func _unbreak(path: String) -> void:
	var c := _cfg()
	if c.has_section_key("broken", path.get_file()):
		c.erase_section_key("broken", path.get_file())
		_save_cfg(c)

static func _broken(path: String) -> String:
	return str(_cfg().get_value("broken", path.get_file(), ""))

# ------------------------------------------------------------------ listing and loading

## Newest first, pinned ones on top: [{path, head, ok, why, pinned}] (headers only).
static func list() -> Array:
	var pins := _pins()
	var top: Array = []
	var rest: Array = []
	var files := _files()
	files.reverse()
	for fn in files:
		var path: String = DIR + str(fn)
		var raw := _read(path)
		var row := {"path": path, "head": {}, "ok": false, "why": "damaged file", "pinned": pins.has(fn)}
		if not raw.is_empty():
			var head: Dictionary = raw["head"]
			var why := _why_not(head)
			if why == "": why = _broken(path)
			row["head"] = head
			row["ok"] = why == ""
			row["why"] = why
		if row["pinned"]: top.append(row)
		else: rest.append(row)
	return top + rest

static func _why_not(head: Dictionary) -> String:
	var fmt := SaveFile.as_int(head.get("format", 0))
	if fmt != FORMAT: return "old replay format (from before whole-match replays)" if fmt == 1 else "unknown replay format"
	if str(head.get("version", "")) != version() or int(head.get("protocol", -1)) != protocol(): return TranslationServer.translate("recorded with v%s: the game has changed since") % str(head.get("version", "?"))
	if int(head.get("sig", 0)) != FighterDB.signature: return "the fighters have changed since"
	if int(head.get("simfp", 0)) != sim_fingerprint(): return "the fighting has changed since (same version number, newer build)"
	return ""

## The file's {head, segs}, or {} if it's missing, damaged or not a replay. head is cleaned (_clean_head), so the
## Theater can trust its fields' types.
static func _read(path: String) -> Dictionary:
	var v: Variant = SaveFile.read_var(path)
	if not v is Dictionary or not v.get("head") is Dictionary: return {}
	var segs: Variant = v.get("segs", [])
	return {"head": _clean_head(v["head"]), "segs": segs if segs is Array else []}

## A replay header with every field the game reads the right type (ints, strings, the fighters as strings).
static func _clean_head(h: Dictionary) -> Dictionary:
	var out := h.duplicate()
	for k in ["format", "protocol", "sig", "simfp", "ticks", "segs", "stage", "rounds", "winner"]:
		if out.has(k): out[k] = SaveFile.as_int(out[k], -1 if k == "winner" else 0)
	for k in ["version", "date", "mode"]:
		if out.has(k): out[k] = str(out[k]) if (out[k] is String or out[k] is StringName or SaveFile.is_num(out[k])) else ""
	if out.has("clip"): out["clip"] = SaveFile.as_bool(out["clip"])
	for k in ["fighters", "kinds"]:   # (one per seat, in seat order: "" = an empty seat)
		if out.has(k): out[k] = (out[k] as Array).slice(0, 8).map(func(e): return str(e) if (e is String or SaveFile.is_num(e)) else "") if out[k] is Array else []
	if out.has("wins"): out["wins"] = SaveFile.int_array(out["wins"], 0, 999, 8)
	for k in out.keys():   # (anything else: plain values and lists only)
		if out[k] is Object or out[k] is Callable or out[k] is Signal: out.erase(k)
	return out

## {ok, why, info, segs: [{start: SimState, log: PackedByteArray, checks: Dictionary}], start, log} (start / log:
## the first segment, log as an Array of 4-byte PackedByteArrays, for older callers).
static func load_replay(path: String) -> Dictionary:
	var raw := _read(path)
	if raw.is_empty(): return {"ok": false, "why": TranslationServer.translate("can't read ") + path}
	var head: Dictionary = raw["head"]
	var why := _why_not(head)
	if why == "": why = _broken(path)
	if why != "": return {"ok": false, "why": why, "info": head}
	var segs: Array = []
	for sg in raw.get("segs", []):
		if not sg is Dictionary: return {"ok": false, "why": "damaged replay", "info": head}
		if not sg.get("start") is Dictionary: return {"ok": false, "why": "damaged replay", "info": head}
		var st := dict_to_state(sg["start"])
		if st == null or st.checksum() != SaveFile.as_int(sg.get("sum", 0)): return {"ok": false, "why": "damaged replay", "info": head}
		var lg: Variant = sg.get("log", PackedByteArray())
		if not lg is PackedByteArray or (lg as PackedByteArray).size() % 4 != 0: return {"ok": false, "why": "damaged replay", "info": head}
		var ck: Variant = sg.get("checks", {})
		segs.append({"start": st, "log": lg, "checks": ck if ck is Dictionary else {}})
	if segs.is_empty(): return {"ok": false, "why": "empty replay", "info": head}
	var flat: PackedByteArray = segs[0]["log"]
	var lg0: Array = []
	for i in flat.size() / 4: lg0.append(flat.slice(i * 4, i * 4 + 4))
	return {"ok": true, "why": "", "info": head, "segs": segs, "start": segs[0]["start"], "log": lg0}

static func remove(path: String) -> void:
	if not path.begins_with(DIR): return
	DirAccess.remove_absolute(path)
	set_pinned(path, false)
	_unbreak(path)

## Every script variable of a SimState (ints, packed arrays, arrays of packed arrays): new fields added to
## SimState later are picked up automatically.
static func state_to_dict(s: SimState) -> Dictionary:
	var out := {}
	for p in s.get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0: continue
		var v: Variant = s.get(p["name"])
		out[p["name"]] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	return out

static func dict_to_state(d: Dictionary) -> SimState:
	if d.is_empty(): return null
	var s := SimState.new()
	for p in s.get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0: continue
		var n: String = p["name"]
		if not d.has(n): continue
		var cur: Variant = s.get(n)
		if cur is Array:
			if not d[n] is Array: return null   # (a damaged file)
			(cur as Array).assign(d[n])
		else:
			s.set(n, d[n])
	return s

## Short description for the Theater list: "Versus · Clocktower Square · Zazzy vs Bruno vs ...".
static func describe(head: Dictionary) -> String:
	var names: Array = []
	for id in head.get("fighters", []):
		if str(id) == "": continue
		var i: int = FighterDB.by_id.get(str(id), -1)
		names.append(str(FighterDB.defs[i]["name"]).split(" ")[0] if i >= 0 else str(id))
	var st: int = int(head.get("stage", 0))
	var stage_name: String = TranslationServer.translate(str(Stage.STAGES[st][0])) if st >= 0 and st < Stage.STAGES.size() and Stage.STAGES[st] is Array else TranslationServer.translate("Stage %d") % (st + 1)
	var mode := TranslationServer.translate(str(head.get("mode", "fight")).capitalize())
	if bool(head.get("clip", false)): mode = TranslationServer.translate("Clip  ·  ") + mode
	var n := int(head.get("segs", 1))
	if n > 1: stage_name = TranslationServer.translate("%d fights from %s") % [n, stage_name]
	return "%s  ·  %s  ·  %s" % [mode, stage_name, " vs ".join(names)]

## "3 rounds, 2-1" / "1 fight" style line for the Theater card.
static func rounds_text(head: Dictionary) -> String:
	if bool(head.get("clip", false)): return TranslationServer.translate("from a saved run") if str(head.get("mode", "")) in ["survival", "daily", "arcade", "bossrush"] else TranslationServer.translate("from a saved match")
	var n := int(head.get("segs", 1))
	if n > 1: return TranslationServer.translate("%d fights") % n
	var r := int(head.get("rounds", 1))
	return (TranslationServer.translate("%d round") if r == 1 else TranslationServer.translate("%d rounds")) % r
