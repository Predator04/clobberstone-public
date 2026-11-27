## Immutable fighter definitions loaded from data/fighters/*.json.
## Not part of SimState: every peer loads identical files, so these never roll back.
class_name FighterDB

static var defs: Array = []          # index = character id
static var by_id: Dictionary = {}    # "corvo" -> index
static var item_moves: Dictionary = {}  # shared moves used while holding items

## Per-character copies of hot def fields, by character id (filled by ensure_loaded; the sim reads these
## instead of a Dictionary lookup per query).
static var hurt_r := PackedInt32Array()
static var hurt_h := PackedInt32Array()
static var pc_scale := PackedInt32Array()

## Bits of a move's "mk" (from its name, so the sim never compares strings per tick).
const MK_THROW := 1     # "throw"
const MK_GRAB := 2      # "grab"
const MK_FUSION := 4    # "fusion..."
const MK_SP := 8        # "sp<n>" (a fighter's own special)
const MK_SWORD := 16    # "sword..."
const MK_DRIVE := 32    # "drive..."
const MK_COOP := 64     # "coop"

static var signature := 0           # hash of every fighter file, in roster order (online peers must match)

## The roster: data/fighters/roster.json lists fighter ids in select-screen order. To add a fighter,
## drop <id>.json next to it (copy corvo.json or gully.json as a start) and add the id to the list.
## Without a roster file, every *.json in the folder is loaded, sorted by name.
## Optional per-fighter fields used by the view (all have fallbacks):
##   "model": "<id>"   borrow another fighter's model folder until this one has its own
##   "voice": "<id>"   borrow another fighter's voice lines
##   "pc_names": [drive, fusion 1, fusion 2], "drive_note": "...", "ending": [title, story]
##   "graybox": {"build": "slim"|"heavy", "body": "#rrggbb", "accent": "#rrggbb", "face": "beak"|"porthole"}
const FIGHTER_DIR := "res://data/fighters/"
const ROSTER_FILE := "res://data/fighters/roster.json"
## Tests that need a known fast/heavy pair point this at their own roster file before ensure_loaded().
static var roster_file := ROSTER_FILE

static func roster_paths() -> Array:
	var out := []
	if FileAccess.file_exists(roster_file):
		var r = JSON.parse_string(FileAccess.get_file_as_string(roster_file))
		for id in (r.get("fighters", []) if r is Dictionary else r):
			out.append(FIGHTER_DIR + str(id) + ".json")
		return out
	var files := []
	for f in DirAccess.get_files_at(FIGHTER_DIR):
		f = f.trim_suffix(".remap")
		if f.ends_with(".json") and f != "roster.json": files.append(f)
	files.sort()
	for f in files: out.append(FIGHTER_DIR + f)
	return out

static func ensure_loaded() -> void:
	if not defs.is_empty(): return
	var sig := ""
	for path in roster_paths():
		var txt := FileAccess.get_file_as_string(path)
		var raw = JSON.parse_string(txt)
		if not raw is Dictionary:
			push_error("FighterDB: could not read " + path)
			continue
		if by_id.has(raw["id"]):
			push_error("FighterDB: duplicate fighter id " + str(raw["id"]))
			continue
		defs.append(_build(raw))
		by_id[raw["id"]] = defs.size() - 1
		sig += txt
	# dev aid for testing big rosters: ROSTER_TEST=N pads the roster to N fighters with renamed
	# copies (they borrow the originals' models and voices). Never set it for online play.
	var want := int(OS.get_environment("ROSTER_TEST")) if OS.get_environment("ROSTER_TEST").is_valid_int() else 0
	var n0 := defs.size()
	while n0 > 0 and defs.size() < want:
		var k := defs.size()
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(roster_paths()[k % n0]))
		raw["model"] = raw.get("model", raw["id"])
		raw["voice"] = raw.get("voice", raw["id"])
		raw["id"] = "%s_%d" % [raw["id"], k]
		raw["name"] = "%s %d" % [raw["name"], k + 1]
		raw.erase("ending")
		defs.append(_build(raw))
		by_id[raw["id"]] = k
		sig += raw["id"]
	signature = hash(sig)
	item_moves = _build_item_moves()
	hurt_r.resize(defs.size())
	hurt_h.resize(defs.size())
	pc_scale.resize(defs.size())
	for i in defs.size():
		hurt_r[i] = int(defs[i]["hurt_radius"])
		hurt_h[i] = int(defs[i]["hurt_height"])
		pc_scale[i] = int(defs[i].get("pc_scale_q12", 4096))

## Fighter-level view helpers (data with fallbacks, so a new fighter needs only its JSON).
static func model_id(def: Dictionary) -> String: return str(def.get("model", def["id"]))
static func voice_id(def: Dictionary) -> String: return str(def.get("voice", def["id"]))
static func pc_names(def: Dictionary) -> Array:
	var a: Array = def.get("pc_names", [])
	return a if a.size() == 3 else [UiTheme.TERM_DRIVE, UiTheme.TERM_BURST + " 1", UiTheme.TERM_BURST + " 2"]   # (display names live in UiTheme)

static func _int_dict(src: Dictionary) -> Dictionary:
	var out := {}
	for k in src.keys():
		var v = src[k]
		if v is float: out[k] = int(v)
		elif v is Dictionary: out[k] = _int_dict(v)
		elif v is Array:
			var a := []
			for e in v: a.append(int(e) if e is float else e)
			out[k] = a
		else: out[k] = v
	return out

static func _build(raw: Dictionary) -> Dictionary:
	var d := _int_dict(raw)
	var names: Array = d["moves"].keys()
	names.sort()   # deterministic indices on every machine
	var list := []
	var index := {}
	for n in names:
		var m: Dictionary = d["moves"][n]
		m["name"] = n
		_fill_move_defaults(m)
		index[n] = list.size()
		list.append(m)
	d["move_list"] = list
	d["move_index"] = index
	return d

static func _fill_move_defaults(m: Dictionary) -> void:
	for k in ["lunge", "lunge_frames", "kb_up", "kb_fwd", "cost", "invuln", "chain_from"]:
		if not m.has(k): m[k] = 0
	if not m.has("flags"): m["flags"] = []
	if not m.has("chain"): m["chain"] = {}
	if not m.has("air"): m["air"] = false
	var fl := 0
	for f in m["flags"]:
		match f:
			"knockdown": fl |= D.HF_KNOCKDOWN
			"launch": fl |= D.HF_LAUNCH
			"drop_stone": fl |= D.HF_DROP_STONE
	m["flagbits"] = fl
	m["multi"] = "multi" in m["flags"]
	m["armor"] = "armor" in m["flags"]
	m["total"] = m["startup"] + m["active"] + m["recovery"]
	var n: String = m.get("name", "")
	var mk := 0
	if n == "throw": mk |= MK_THROW
	if n == "grab": mk |= MK_GRAB
	if n.begins_with("fusion"): mk |= MK_FUSION
	if n.begins_with("sp") and n.substr(2).is_valid_int(): mk |= MK_SP
	if n.begins_with("sword"): mk |= MK_SWORD
	if n.begins_with("drive"): mk |= MK_DRIVE
	if n == "coop": mk |= MK_COOP
	m["mk"] = mk

static func _build_item_moves() -> Dictionary:
	var raw := {
		"sword1": {"wears": true, "startup": 5, "active": 4, "recovery": 12, "damage": 60, "hitstun": 18, "kb_fwd": 25, "kb_up": 0, "hit": {"fwd": 1000, "up": 1100, "r": 500}, "lunge": 30, "lunge_frames": 5, "chain": {"P": "sword2"}, "chain_from": 5},
		"sword2": {"wears": true, "startup": 6, "active": 4, "recovery": 13, "damage": 64, "hitstun": 19, "kb_fwd": 28, "kb_up": 0, "hit": {"fwd": 1050, "up": 1100, "r": 520}, "lunge": 30, "lunge_frames": 5, "chain": {"P": "sword3"}, "chain_from": 5},
		"sword3": {"wears": true, "startup": 9, "active": 5, "recovery": 20, "damage": 100, "hitstun": 26, "kb_fwd": 110, "kb_up": 150, "flags": ["knockdown", "drop_stone"], "hit": {"fwd": 1100, "up": 1000, "r": 600}, "lunge": 50, "lunge_frames": 7},
		# big hammer: slow, shrugs off light hits while winding up, sends people flying
		"hammer": {"wears": true, "startup": 13, "active": 6, "recovery": 22, "damage": 130, "hitstun": 30, "kb_fwd": 150, "kb_up": 230, "flags": ["launch", "drop_stone", "armor"], "hit": {"fwd": 1150, "up": 800, "r": 650}, "lunge": 25, "lunge_frames": 8},
		# spear: long reach thrusts, two-hit chain
		"spear1": {"wears": true, "startup": 7, "active": 4, "recovery": 14, "damage": 66, "hitstun": 20, "kb_fwd": 40, "kb_up": 0, "hit": {"fwd": 1550, "up": 1100, "r": 380}, "lunge": 35, "lunge_frames": 5, "chain": {"P": "spear2"}, "chain_from": 6},
		"spear2": {"wears": true, "startup": 9, "active": 5, "recovery": 22, "damage": 96, "hitstun": 26, "kb_fwd": 130, "kb_up": 120, "flags": ["knockdown", "drop_stone"], "hit": {"fwd": 1650, "up": 1050, "r": 420}, "lunge": 55, "lunge_frames": 7},
		# umbrella: a light swat (its real job is floating down: hold Jump in the air)
		"umbrella": {"wears": true, "startup": 5, "active": 4, "recovery": 12, "damage": 45, "hitstun": 16, "kb_fwd": 50, "kb_up": 0, "hit": {"fwd": 1000, "up": 1100, "r": 480}, "lunge": 20, "lunge_frames": 4},
		# shield bash: short shove that knocks down
		"shield_bash": {"startup": 6, "active": 4, "recovery": 16, "damage": 40, "hitstun": 18, "kb_fwd": 120, "kb_up": 90, "flags": ["knockdown"], "hit": {"fwd": 800, "up": 1000, "r": 450}, "lunge": 45, "lunge_frames": 6},
		"shotgun": {"startup": 7, "active": 1, "recovery": 22, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"rocket": {"startup": 10, "active": 1, "recovery": 24, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"shoot": {"startup": 6, "active": 1, "recovery": 14, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"boomerang": {"startup": 7, "active": 1, "recovery": 14, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"toss": {"startup": 6, "active": 1, "recovery": 12, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"grab": {"startup": 4, "active": 3, "recovery": 18, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		# gadgets (items-and-economy pass): the fan's gust, the grapple's hook and the drum's beat are made on the
		# startup frame (Sim._wave_fan / _fire_hook / _beat_drum); the rocket hammer is a long armoured charge
		"fan": {"startup": 8, "active": 1, "recovery": 18, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"hook": {"startup": 9, "active": 1, "recovery": 22, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"drum": {"startup": 14, "active": 1, "recovery": 30, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}},
		"rhammer": {"wears": true, "startup": 12, "active": 12, "recovery": 26, "damage": 120, "hitstun": 30, "kb_fwd": 170, "kb_up": 220, "flags": ["launch", "drop_stone", "armor"], "hit": {"fwd": 1100, "up": 900, "r": 650}, "lunge": 150, "lunge_frames": 22},
		# co-op attack (team play: Action next to a partner): both spin out together; it also breaks
		# the Power Change of anyone it hits
		"coop": {"startup": 10, "active": 16, "recovery": 18, "damage": 70, "hitstun": 26, "kb_fwd": 130, "kb_up": 200, "flags": ["launch", "drop_stone", "multi"], "hit": {"fwd": 500, "up": 900, "r": 1100}, "lunge": 40, "lunge_frames": 12, "invuln": 10},
		# the SIDESTEP rule (Sim.MUT_SIDESTEP, Sim._start_dodge): Drop with empty hands. "dodge" is a roll the way the
		# stick points (about 2 m), "backstep" a hop back with no direction (about 1.3 m). Neither hits. They can be
		# hit for the first two ticks, then not for Sim.DODGE_SAFE ticks, then again while recovering (9 / 8 ticks).
		"dodge": {"startup": 3, "active": 1, "recovery": 18, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}, "lunge": 130, "lunge_frames": 12},
		"backstep": {"startup": 3, "active": 1, "recovery": 16, "damage": 0, "hitstun": 0, "hit": {"fwd": 0, "up": 0, "r": 0}, "lunge": -110, "lunge_frames": 9},
	}
	var out := {"move_list": [], "move_index": {}}
	var names := raw.keys()
	names.sort()
	for n in names:
		var m := _int_dict(raw[n])
		m["name"] = n
		_fill_move_defaults(m)
		out["move_index"][n] = out["move_list"].size()
		out["move_list"].append(m)
	return out
