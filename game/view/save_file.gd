extends RefCounted
class_name SaveFile
## Safe reading and writing of everything the game keeps under user:// (progress.cfg, settings.cfg, the replays and
## their pins.cfg). A Steam player must never lose progress to a crash, a full disk or a damaged file, so:
##
## WRITING (write_bytes / save_cfg): the new file goes to <file>.tmp first, is flushed, read back and compared, and
## only then takes the old one's place. With keep_bak the old file (if it still reads as good) becomes <file>.bak,
## the last good copy. DirAccess.rename on Windows doesn't replace an existing file atomically (Godot removes the
## target, then moves): so the old file is moved to .bak first (or removed), then .tmp is renamed in; a crash in
## between leaves .bak (and .tmp) behind, which load_cfg falls back to. A write that fails (disk full, read-only
## folder, missing user dir, a file locked by antivirus or Steam) returns false, leaves the old file alone and puts a
## one-time note on screen; the game keeps running on what it has in memory.
##
## CONFIG FILES (save_cfg / load_cfg) are stamped: a first line MARK and a last line "; sum=<md5 of the rest>" (both
## comments, so ConfigFile and older builds read the file as before). A stamped file that's cut short or changed
## fails its sum; an unstamped one (written by an older build, or by hand) is used if it parses. Before parsing,
## a file is refused if it is huge, holds NUL bytes, or asks ConfigFile to build an Object / Resource (a crafted
## file could otherwise load a script). A bad file is never deleted: it is renamed <file>.bad-<date-time> (the newest
## BAD_KEEP of them kept) and the .bak is tried; failing that, the caller starts from its defaults.
##
## Values inside a good file can still be the wrong type (hand edits, a newer build's save): the callers clean every
## value they read (Progress._clean, GameConfig's settings loader, ReplayStore._clean_head) with the helpers below.

const MARK := "; Clobberstone save (do not edit the sum line)"
const SUM := "; sum="
const MAX_CFG_BYTES := 8 * 1024 * 1024
const MAX_BIN_BYTES := 256 * 1024 * 1024
const BAD_KEEP := 3
const MAX_ITEMS := 4096     # entries kept from any one list / dictionary in a save

static var quiet := false          # tests: no on-screen notes (notes still collects them)
static var notes: Array = []       # [title, text, more] of every note raised this session (for tests and the log)
static var _write_noted := false   # (the "couldn't save" note is shown once a session)
static var last_load := ""         # how the last load_cfg went: ok / bak / fresh (damaged, nothing to fall back on) / unreadable (there, but
                                   # it wouldn't open and there was no good .bak: kept aside at the next save) / none (no file yet)
static var last_bad := ""          # the name a damaged file was set aside under ("" if none)
static var _good := {}             # path -> md5 of the file as this session last read it good or wrote it (a save
                                   # mid-fight then checks the old file with a native md5, not a full parse)
static var _unread := {}           # path -> true: the file was there but couldn't be opened when it was loaded (locked
                                   # by another program, no permission), so this session never saw what it holds
const OPEN_TRIES := 5              # load_cfg: tries at opening a file that's there but won't open (a passing lock) ...
const OPEN_WAIT_MS := 60           # ... this far apart

# ------------------------------------------------------------------ writing

## Write data to path safely (see the top). keep_bak: keep the previous good file as path.bak (config files).
## note: show the one-time "couldn't save" note if it fails.
static func write_bytes(path: String, data: PackedByteArray, keep_bak := false, note := true) -> bool:
	var dir := path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		var de := DirAccess.make_dir_recursive_absolute(dir)
		if de != OK or not DirAccess.dir_exists_absolute(dir): return _write_failed(path, "can't make the folder (%s)" % error_string(de), note)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return _write_failed(path, "can't open (%s)" % error_string(FileAccess.get_open_error()), note)
	var stored := f.store_buffer(data)
	f.flush()
	var fe := f.get_error()
	f.close()
	if not stored or (fe != OK and fe != ERR_FILE_EOF):
		DirAccess.remove_absolute(tmp)
		return _write_failed(path, "write failed (%s)" % error_string(fe), note)
	if FileAccess.get_file_as_bytes(tmp) != data:   # (a full disk can take a short write without saying so)
		DirAccess.remove_absolute(tmp)
		return _write_failed(path, "the file didn't read back the same (disk full?)", note)
	if FileAccess.file_exists(path):
		if keep_bak and _unread.has(path):
			# it couldn't be read when the game loaded it, so what it holds was never seen (and it may be the only copy
			# of the player's progress): never rotate it into .bak, where the next save would delete it
			var kept := set_aside(path, "unread")
			if kept != "":
				_unread.erase(path)
				show_note("SAVE KEPT", "Your old save couldn't be opened", "It was kept aside, next to the new one.")
			else:
				return _write_failed(path, "the old file couldn't be read nor moved aside", note)
		elif keep_bak and _cfg_file_ok(path):
			var bak := path + ".bak"
			if FileAccess.file_exists(bak): DirAccess.remove_absolute(bak)
			if DirAccess.rename_absolute(path, bak) != OK: pass   # (keeps going: the rename below replaces it)
		elif keep_bak:
			set_aside(path)   # (it went bad since it was loaded: keep it, and keep the good .bak too)
	var re := DirAccess.rename_absolute(tmp, path)
	if re != OK and FileAccess.file_exists(path):   # (Windows, or a file another program holds: try once more)
		DirAccess.remove_absolute(path)
		re = DirAccess.rename_absolute(tmp, path)
	if re != OK: return _write_failed(path, "can't rename the new file into place (%s)" % error_string(re), note)
	if keep_bak: _good[path] = _md5(data)
	return true

static func _md5(data: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(data)
	return h.finish().hex_encode()

## A ConfigFile, stamped with MARK and its sum (see the top), written safely with a .bak.
static func save_cfg(c: ConfigFile, path: String, note := true) -> bool:
	return write_bytes(path, stamp(c.encode_to_text()).to_utf8_buffer(), true, note)

static func stamp(body: String) -> String:
	return MARK + "\n" + body + "\n" + SUM + body.md5_text() + "\n"

static func _write_failed(path: String, why: String, note: bool) -> bool:
	push_warning("[save] couldn't save %s: %s" % [path, why])
	if note and not _write_noted:
		_write_noted = true
		show_note("CAN'T SAVE", "Disk full or read-only?", "The game carries on, but this isn't being kept.")
	return false

# ------------------------------------------------------------------ reading

## The good copy of a stamped config file: path itself, else (path missing) a whole stamped path.tmp, else path.bak
## (a bad one is set aside on the way), else null (last_load says why: none = no file yet, fresh = damaged with no
## good backup, unreadable = there but it wouldn't open). note: tell the player when
## the backup was used or the file was damaged.
static func load_cfg(path: String, note := true) -> ConfigFile:
	last_bad = ""
	var main := read_cfg(path)
	for i in OPEN_TRIES - 1:   # (there but won't open: another program may hold it for a moment)
		if main["state"] != "unreadable": break
		OS.delay_msec(OPEN_WAIT_MS)
		main = read_cfg(path)
	if main["state"] == "unreadable": _unread[path] = true
	else: _unread.erase(path)
	if main["state"] == "ok":
		last_load = "ok"
		return main["cfg"]
	if main["state"] == "bad": last_bad = set_aside(path)
	if main["state"] == "missing":
		# a save that stopped between moving the old file away and renaming the new one in: its .tmp is the newest
		# copy (a .tmp is only ever left behind after it was written and read back whole; stamped, so its sum checks it)
		var tmp := read_cfg(path + ".tmp")
		if tmp["state"] == "ok" and FileAccess.get_file_as_string(path + ".tmp").begins_with(MARK):
			last_load = "tmp"
			push_warning("[save] %s was missing: using the save that was being written (%s.tmp)" % [path, path.get_file()])
			return tmp["cfg"]
	var bak := read_cfg(path + ".bak")
	if bak["state"] == "ok":
		last_load = "bak"
		if main["state"] == "bad":
			push_warning("[save] %s was damaged (%s): using the backup" % [path, main["why"]])
			if note: show_note("SAVE RESTORED", "Loaded the backup copy", "Your save file was damaged.")
		elif main["state"] == "unreadable":
			push_warning("[save] %s couldn't be opened (%s): using the backup; the file is kept aside at the next save" % [path, main["why"]])
		return bak["cfg"]
	if bak["state"] == "bad": set_aside(path + ".bak")
	if main["state"] == "missing" and bak["state"] == "missing":
		last_load = "none"
		return null
	last_load = "unreadable" if main["state"] == "unreadable" else "fresh"
	push_warning("[save] %s was damaged or couldn't be opened (%s) and has no good backup: starting from the defaults" % [path, main.get("why", "")])
	if note and main["state"] == "bad": show_note("SAVE DAMAGED", "Started a new save", "The damaged file was kept aside.")
	return null

## {state: ok / missing / unreadable / bad, cfg, why}.
static func read_cfg(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {"state": "missing", "why": "no file"}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return {"state": "unreadable", "why": error_string(FileAccess.get_open_error())}
	var n := f.get_length()
	if n > MAX_CFG_BYTES:
		f.close()
		return {"state": "bad", "why": "too big (%d bytes)" % n}
	var bytes := f.get_buffer(n)
	f.close()
	var why := check_text(bytes)
	if why != "": return {"state": "bad", "why": why}
	var c := ConfigFile.new()
	var pe := c.parse(bytes.get_string_from_utf8())
	if pe != OK: return {"state": "bad", "why": "doesn't parse (%s)" % error_string(pe)}
	_good[path] = _md5(bytes)
	return {"state": "ok", "cfg": c, "why": ""}

## "" if these bytes are a usable config file's text, else why not (see the top).
static func check_text(bytes: PackedByteArray) -> String:
	if bytes.is_empty(): return "empty"
	if bytes.has(0): return "not text (NUL bytes)"
	if not _utf8_ok(bytes): return "not UTF-8 text"   # (checked first: decoding junk floods the log)
	var text := bytes.get_string_from_utf8()
	if text == "": return "not UTF-8 text"
	# (a file whose line ends were turned into CRLF, e.g. opened and saved on Windows without a change, still has its
	# sum: it was taken over the LF text this game writes)
	if text.contains("\r\n"): text = text.replace("\r\n", "\n")
	if text.begins_with(MARK):
		var i := text.rfind("\n" + SUM)
		if i < 0: return "cut short (no sum line)"
		var start := MARK.length() + 1
		var body := text.substr(start, i - start) if i >= start else ""
		if body.md5_text() != text.substr(i + 1 + SUM.length()).strip_edges(): return "sum doesn't match (cut short or changed)"
	if _builds_objects(text): return "asks to build objects"
	return ""

## Is this valid UTF-8? (Plain ASCII, the usual case, is a quick check.)
static func _utf8_ok(b: PackedByteArray) -> bool:
	var sorted := b.duplicate()
	sorted.sort()
	if sorted.is_empty() or sorted[-1] < 0x80: return true   # (plain ASCII: a native sort finds out quickly)
	var i := 0
	var n := b.size()
	while i < n:
		var c := b[i]
		if c < 0x80:
			i += 1
			continue
		var more := 1 if (c & 0xE0) == 0xC0 else (2 if (c & 0xF0) == 0xE0 else (3 if (c & 0xF8) == 0xF0 else -1))
		if more < 0 or c == 0xC0 or c == 0xC1 or c > 0xF4 or i + more > n - 1: return false
		for k in range(1, more + 1):
			if (b[i + k] & 0xC0) != 0x80: return false
		i += more + 1
	return true

static var _re_str: RegEx = null
static var _re_obj: RegEx = null

## Does this ConfigFile text (outside its strings) use Object( / Resource( / SubResource( / ExtResource(?
static func _builds_objects(text: String) -> bool:
	if _re_str == null:
		_re_str = RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"")
		_re_obj = RegEx.create_from_string("\\b(Object|Resource|SubResource|ExtResource)\\s*\\(")
	if not ("Object" in text or "Resource" in text): return false
	return _re_obj.search(_re_str.sub(text, "\"\"", true)) != null

static func _cfg_file_ok(path: String) -> bool:
	if _good.has(path) and FileAccess.get_md5(path) == _good[path]: return true   # (as this session left it)
	return read_cfg(path)["state"] == "ok"

## Rename a damaged file to <file>.bad-<date-time> (never deleted; only the newest BAD_KEEP are kept). Returns the
## new name ("" if it couldn't be moved).
## tag "unread": a file the game couldn't open when it loaded it (<file>.unread-<date-time>, never pruned).
static func set_aside(path: String, tag := "bad") -> String:
	if not FileAccess.file_exists(path): return ""
	var d := Time.get_datetime_dict_from_system()
	var to := path + ".%s-%04d%02d%02d-%02d%02d%02d" % [tag, d["year"], d["month"], d["day"], d["hour"], d["minute"], d["second"]]
	while FileAccess.file_exists(to): to += "b"
	if DirAccess.rename_absolute(path, to) != OK:
		if DirAccess.copy_absolute(path, to) != OK: return ""
		DirAccess.remove_absolute(path)
	push_warning("[save] %s file kept as %s" % ["damaged" if tag == "bad" else "unopened", to])
	if tag != "bad": return to
	var dir := path.get_base_dir()
	var olds: Array = []
	for fn in DirAccess.get_files_at(dir):
		if fn.begins_with(path.get_file() + ".bad-"): olds.append(fn)
	olds.sort()
	while olds.size() > BAD_KEEP: DirAccess.remove_absolute(dir.path_join(olds.pop_front()))
	return to

## A file written with write_bytes(store_var-style: a length then var_to_bytes) read back: the Variant, or null if
## it's missing, too big, cut short or not decodable. Never builds objects.
static func read_var(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return null
	var n := f.get_length()
	if n < 8 or n > MAX_BIN_BYTES:
		f.close()
		return null
	var len := f.get_32()
	if len <= 0 or len > n - 4:
		f.close()
		return null
	var buf := f.get_buffer(len)
	f.close()
	if buf.size() != len: return null
	return bytes_to_var(buf)

## var_to_bytes with FileAccess.store_var's length in front (so read_var / get_var read it).
static func var_bytes(v: Variant) -> PackedByteArray:
	var b := var_to_bytes(v)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, b.size())
	out.append_array(b)
	return out

# ------------------------------------------------------------------ cleaning values read from a file

static func is_num(v: Variant) -> bool:
	return v is int or v is float or v is bool

## v as an int: numbers (finite, clamped to +-2^52), bools and numeric strings; anything else is def.
static func as_int(v: Variant, def := 0) -> int:
	if v is int: return v
	if v is bool: return 1 if v else 0
	if v is float:
		if is_nan(v) or is_inf(v): return def
		return int(clampf(v, -4503599627370496.0, 4503599627370496.0))
	if v is String and (v as String).strip_edges().is_valid_int(): return (v as String).strip_edges().to_int()
	return def

static func as_bool(v: Variant, def := false) -> bool:
	if v is bool: return v
	if v is int or v is float: return as_int(v) != 0
	if v is String:
		var s := (v as String).strip_edges().to_lower()
		if s in ["true", "1", "yes", "on"]: return true
		if s in ["false", "0", "no", "off"]: return false
	return def

## A list of distinct strings (numbers made strings; anything else dropped), at most max_n.
static func str_array(v: Variant, max_n := MAX_ITEMS) -> Array:
	var out: Array = []
	if not v is Array: return out
	for e in v:
		if out.size() >= max_n: break
		if e is String or e is StringName or e is int:
			var s := str(e)
			if not out.has(s): out.append(s)
	return out

## A list of ints (numbers only), at most max_n.
static func int_array(v: Variant, lo := -9007199254740991, hi := 9007199254740991, max_n := MAX_ITEMS) -> Array:
	var out: Array = []
	if not v is Array: return out
	for e in v:
		if out.size() >= max_n: break
		if is_num(e): out.append(clampi(as_int(e), lo, hi))
	return out

## {String: int} with each value clamped to lo..hi (entries that aren't numbers dropped), at most max_n.
static func int_dict(v: Variant, lo := 0, hi := 9007199254740991, max_n := MAX_ITEMS) -> Dictionary:
	var out := {}
	if not v is Dictionary: return out
	for k in v:
		if out.size() >= max_n: break
		var x: Variant = v[k]
		if is_num(x) or (x is String and (x as String).strip_edges().is_valid_int()): out[str(k)] = clampi(as_int(x), lo, hi)
	return out

# ------------------------------------------------------------------ the on-screen note

## A short note in the top-left corner for a few seconds (any screen: it sits on the tree's root, so it lasts
## through a scene change). Text is translated as it's shown.
static func show_note(title: String, text: String, more := "") -> void:
	notes.append([title, text, more])
	if quiet: return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null: return
	var layer := CanvasLayer.new()
	layer.layer = 120
	var panel: Control = load("res://view/extras_menu.gd").toast_panel({"title": title, "text": text, "reward": more})
	panel.position = Vector2(24, 24)
	layer.add_child(panel)
	tree.root.add_child.call_deferred(layer)
	tree.create_timer(7.0, true, false, true).timeout.connect(func(): if is_instance_valid(layer): layer.queue_free())
