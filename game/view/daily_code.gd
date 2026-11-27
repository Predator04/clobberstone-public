extends RefCounted
## Daily Brawl share codes: 12 characters (shown as XXXX-XXXX-XXXX), Crockford base32 (no I, L, O, U; typing
## O for 0 or I / L for 1 still reads), no server. 60 bits:
##   date   12 bits  days since 2026-01-01 (good to 2037)
##   fighter 6 bits  FighterDB index (must be that day's Daily fighter)
##   wins    2 bits  fights won (0-3)
##   score  22 bits  score / 10 (every Daily score is a multiple of 10; up to 41,943,030)
##   check  18 bits  a hash of the 42 above: a typo or an edited score is caught (about 1 in 262,000 slips by)
## The 42 data bits are also mixed with a mask drawn from the check, so codes for the same score on other days
## look nothing alike. decode() refuses a bad length, bad characters, a bad check, another day or the wrong fighter.

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const EPOCH := "2026-01-01"
const LEN := 12
const CHECK_BITS := 18
const DATA_BITS := 42
const MASK42 := (1 << 42) - 1

static func day_number(date: String) -> int:
	var a := int(Time.get_unix_time_from_datetime_string(date + "T00:00:00"))
	var e := int(Time.get_unix_time_from_datetime_string(EPOCH + "T00:00:00"))
	return (a - e) / 86400

static func day_date(n: int) -> String:
	var e := int(Time.get_unix_time_from_datetime_string(EPOCH + "T00:00:00"))
	return Time.get_date_string_from_unix_time(e + n * 86400)

static func _check(data: int) -> int:
	var h := 2166136261
	for i in 6:
		h ^= (data >> (i * 8)) & 0xFF
		h = (h * 16777619) & 0xFFFFFFFF
	h ^= 0x5C10B
	h = (h * 16777619) & 0xFFFFFFFF
	return (h ^ (h >> 18)) & ((1 << CHECK_BITS) - 1)

static func _mask(check: int) -> int:
	var x := (check * 2654435761 + 0x9E3779B9) & 0xFFFFFFFF
	var m := 0
	for i in 3:
		x = (x * 1103515245 + 12345) & 0x7FFFFFFF
		m = (m << 15) | ((x >> 8) & 0x7FFF)
	return m & MASK42

## The code for a Daily result. fid: the fighter's id; score: the run's score; wins: fights won.
static func encode(date: String, fid: String, score: int, wins: int) -> String:
	FighterDB.ensure_loaded()
	var day := clampi(day_number(date), 0, 4095)
	var fi := clampi(int(FighterDB.by_id.get(fid, 0)), 0, 63)
	var sc := clampi(score / 10, 0, (1 << 22) - 1)
	var data := (day << 30) | (fi << 24) | (clampi(wins, 0, 3) << 22) | sc
	var ck := _check(data)
	var v := ((data ^ _mask(ck)) << CHECK_BITS) | ck
	var out := ""
	for i in LEN:
		out = ALPHABET[v & 31] + out
		v >>= 5
	return pretty(out)

static func pretty(raw12: String) -> String:
	return "%s-%s-%s" % [raw12.substr(0, 4), raw12.substr(4, 4), raw12.substr(8, 4)]

## Strip spaces / dashes, upper-case, O -> 0, I / L -> 1. "" if anything else is left over.
static func normalize(text: String) -> String:
	var out := ""
	for c in text.to_upper():
		if c == " " or c == "-" or c == "\t": continue
		if c == "O": c = "0"
		elif c == "I" or c == "L": c = "1"
		if ALPHABET.find(c) < 0: return ""
		out += c
	return out

## {ok, why, date, fid, score, wins}. want_date: refuse a code for any other day ("" accepts any day).
static func decode(text: String, want_date := "") -> Dictionary:
	var raw := normalize(text)
	if raw.length() != LEN: return {"ok": false, "why": "A code is 12 letters and numbers (like 7K3M-0QXA-9DPR)."}
	var v := 0
	for c in raw: v = (v << 5) | ALPHABET.find(c)
	var ck := v & ((1 << CHECK_BITS) - 1)
	var data := ((v >> CHECK_BITS) & MASK42) ^ _mask(ck)
	if _check(data) != ck: return {"ok": false, "why": "That code doesn't add up: check it for a typo."}
	var date := day_date((data >> 30) & 4095)
	var fi := (data >> 24) & 63
	FighterDB.ensure_loaded()
	var fid: String = str(FighterDB.defs[fi]["id"]) if fi < FighterDB.defs.size() else ""
	var res := {"ok": true, "why": "", "date": date, "fid": fid, "score": (data & ((1 << 22) - 1)) * 10, "wins": (data >> 22) & 3}
	if want_date != "" and date != want_date:
		return {"ok": false, "why": TranslationServer.translate("That code is for the %s Daily Brawl, not this one (%s).") % [date, want_date], "date": date}
	if want_date != "" and fid != str(Progress.daily_plan(date)["fid"]):
		return {"ok": false, "why": "That code's fighter isn't this day's Daily fighter (a different game version?).", "date": date}
	return res

## Pull a name and a code out of what a friend pasted: "Anna · Clobberstone Daily 2026-10-31 · 140,200 · 7K3M-0QXA-9DPR"
## (what COPY puts on the clipboard), or just the code. [name, code text].
static func split_paste(text: String) -> Array:
	var t := text.strip_edges()
	var parts := t.split("·")
	if parts.size() >= 2:
		return [parts[0].strip_edges().substr(0, 16), parts[parts.size() - 1].strip_edges()]
	var words := t.split(" ", false)
	if words.size() >= 2 and normalize(words[words.size() - 1]).length() == LEN:
		return [" ".join(words.slice(0, words.size() - 1)).substr(0, 16), words[words.size() - 1]]
	return ["", t]

## What COPY puts on the clipboard.
static func share_text(name: String, date: String, score: int, code: String) -> String:
	var n := name.strip_edges()
	if n == "": n = TranslationServer.translate("Player")
	return TranslationServer.translate("%s · Clobberstone Daily %s · %s · %s") % [n, date, _commas(score), code]   # (split_paste reads either language: it splits on the dots)

static func _commas(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out
