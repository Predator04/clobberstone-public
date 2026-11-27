class_name JoinCode
extends RefCounted
## Online join codes and the JOIN box's address checks. A code is the host's IPv4 address and port, so a friend
## can read it out or type it with a pad instead of "203.0.113.7:7777". Crockford base32 like the Daily Brawl codes
## (no I, L, O, U; typing O for 0 or I / L for 1 still reads), no server:
##   port 7777:   8 characters, XXXX-XXXX       32 bits address + 8 bits check
##   other port: 11 characters, XXXX-XXXX-XXX   32 bits address + 16 bits port + 7 bits check
## The data bits are mixed with a mask drawn from the check, so neighbouring addresses get codes that look nothing
## alike, and a typo is usually caught (tests/join_pad_test.gd: 0.6% of single-character typos slip by).
## IPv6 and host names have no code: friends type or paste those as before.

const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const DEFAULT_PORT := 7777
const SHORT_LEN := 8
const LONG_LEN := 11

static func _ip_to_int(ip: String) -> int:
	var parts := ip.split(".")
	if parts.size() != 4: return -1
	var v := 0
	for p in parts:
		if not p.is_valid_int() or p.length() > 3: return -1
		var n := int(p)
		if n < 0 or n > 255: return -1
		v = (v << 8) | n
	return v

static func _int_to_ip(v: int) -> String:
	return "%d.%d.%d.%d" % [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]

static func _check(data: int, bits: int) -> int:
	var h := 2166136261
	for i in 6:
		h ^= (data >> (i * 8)) & 0xFF
		h = (h * 16777619) & 0xFFFFFFFF
	h ^= 0x7E3D + bits
	h = (h * 16777619) & 0xFFFFFFFF
	return (h ^ (h >> 13) ^ (h >> 24)) & ((1 << bits) - 1)

static func _mask(check: int, bits: int) -> int:
	var x := (check * 2654435761 + 0x6A09E667) & 0xFFFFFFFF
	var m := 0
	for i in 4:
		x = (x * 1103515245 + 12345) & 0x7FFFFFFF
		m = (m << 15) | ((x >> 8) & 0x7FFF)
	return m & ((1 << bits) - 1)

## The code for an IPv4 address and port ("" for anything else: IPv6, a host name, a port outside 1024-65535).
static func encode(ip: String, port := DEFAULT_PORT) -> String:
	var a := _ip_to_int(ip.strip_edges())
	if a < 0 or port < 1024 or port > 65535: return ""
	var data_bits := 32 if port == DEFAULT_PORT else 48
	var ck_bits := 8 if port == DEFAULT_PORT else 7
	var n := SHORT_LEN if port == DEFAULT_PORT else LONG_LEN
	var data := a if port == DEFAULT_PORT else (a << 16) | port
	var ck := _check(data, ck_bits)
	var v := ((data ^ _mask(ck, data_bits)) << ck_bits) | ck
	var out := ""
	for i in n:
		out = ALPHABET[v & 31] + out
		v >>= 5
	return pretty(out)

static func pretty(raw: String) -> String:
	var out := ""
	for i in range(0, raw.length(), 4):
		if out != "": out += "-"
		out += raw.substr(i, 4)
	return out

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

## Is this meant as a code (rather than an address)? 8 or 11 code characters, no dots or colons.
static func looks_like_code(text: String) -> bool:
	var t := text.strip_edges()
	if t.contains(".") or t.contains(":"): return false
	var n := normalize(t).length()
	return n == SHORT_LEN or n == LONG_LEN

## {ok, host, port, why}.
static func decode(text: String) -> Dictionary:
	var raw := normalize(text)
	if raw.length() != SHORT_LEN and raw.length() != LONG_LEN:
		return {"ok": false, "why": "A join code is 8 or 11 letters and numbers, like K7PQ-3XZ9."}
	var long := raw.length() == LONG_LEN
	var data_bits := 48 if long else 32
	var ck_bits := 7 if long else 8
	var v := 0
	for c in raw: v = (v << 5) | ALPHABET.find(c)
	if v >> (data_bits + ck_bits) != 0: return {"ok": false, "why": "That join code isn't right: check it for a typo."}
	var ck := v & ((1 << ck_bits) - 1)
	var data := ((v >> ck_bits) & ((1 << data_bits) - 1)) ^ _mask(ck, data_bits)
	if _check(data, ck_bits) != ck: return {"ok": false, "why": "That join code isn't right: check it for a typo."}
	var port := DEFAULT_PORT
	var a := data
	if long:
		port = data & 0xFFFF
		a = data >> 16
		if port < 1024 or port == DEFAULT_PORT: return {"ok": false, "why": "That join code isn't right: check it for a typo."}
	return {"ok": true, "why": "", "host": _int_to_ip(a), "port": port}

## What a player typed in the JOIN box -> [host, port]. Accepts "1.2.3.4", "1.2.3.4:7777", "[2001:db8::1]:7777",
## a bare IPv6 address, "name.example:7777", with spaces, "http://" / "udp://" and a trailing "/..." trimmed.
## A port outside 1024-65535 (or none) leaves `default_port`. (Not codes: see resolve.)
static func parse_address(text: String, default_port: int) -> Array:
	var s := text.strip_edges().replace(" ", "")
	var scheme := s.find("://")
	if scheme >= 0: s = s.substr(scheme + 3)
	var slash := s.find("/")
	if slash >= 0: s = s.substr(0, slash)
	var p := default_port
	var host_part := s
	var port_txt := ""
	if s.begins_with("["):   # [ipv6]:port
		var close := s.find("]")
		if close > 0:
			host_part = s.substr(1, close - 1)
			if s.length() > close + 1 and s[close + 1] == ":": port_txt = s.substr(close + 2)
	elif s.count(":") == 1:   # host:port (more than one ':' is a bare IPv6 address)
		var c := s.rfind(":")
		host_part = s.substr(0, c)
		port_txt = s.substr(c + 1)
	if port_txt.is_valid_int():
		var pv: int = int(port_txt)
		if pv >= 1024 and pv <= 65535: p = pv
	if host_part == "": host_part = "127.0.0.1"
	return [host_part, p]

## A host part that can work: an IPv4 / IPv6 address, or a host name (letters, digits, '-', dots between).
static func valid_host(h: String) -> bool:
	if h.is_valid_ip_address(): return true
	if h.contains(":"): return false
	var all_digits := true
	for label in h.split("."):
		if label == "" or label.length() > 63: return false
		if label.begins_with("-") or label.ends_with("-"): return false
		for c in label:
			if not (c.is_valid_int() or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "-"): return false
		if not label.is_valid_int(): all_digits = false
	return not all_digits and h.length() <= 253   # (all numbers: only a full IPv4 address, checked above)

## The JOIN box (an address or a code) -> {ok, host, port, why, code: true when it was a code}.
## `why` is an English key for tr().
static func resolve(text: String, default_port := DEFAULT_PORT) -> Dictionary:
	var t := text.strip_edges()
	if t == "": return {"ok": false, "why": "Type the host's address or join code first.", "code": false}
	if looks_like_code(t):
		var d := decode(t)
		var mixed := false   # (letters and numbers, or dashes: a code; only letters: maybe a PC's name)
		for c in t:
			if c.is_valid_int(): mixed = true
		if d["ok"] or mixed or t.contains("-"):
			d["code"] = true
			return d
	var pa := parse_address(t, default_port)
	if not valid_host(str(pa[0])):
		return {"ok": false, "why": "That isn't an address or a join code. An address looks like 203.0.113.7:7777, a code like K7PQ-3XZ9.", "code": false}
	return {"ok": true, "why": "", "host": pa[0], "port": pa[1], "code": false}

## Pull a join code or an address out of pasted text ("Join me! 203.0.113.7:7777 (code K7PQ-3XZ9)"): the first
## word that works, a code first; else the text as it is (trimmed, so the JOIN box shows what's wrong with it).
static func from_paste(text: String) -> String:
	var t := text.strip_edges()
	if not t.contains(" ") and not t.contains("\n") and resolve(t)["ok"]: return t
	var words := t.replace("\n", " ").replace("\t", " ").replace("(", " ").replace(")", " ").replace(",", " ").split(" ", false)
	for w in words:
		var s := w.strip_edges().trim_suffix(".")
		if looks_like_code(s) and decode(s)["ok"]: return pretty(normalize(s))
	for w in words:
		var s := w.strip_edges().trim_suffix(".")
		if s.length() >= 7 and (s.contains(".") or s.contains(":")) and resolve(s)["ok"]: return s
	return t.substr(0, 80)

## How a host / code shows in RECENT and is saved: a code pretty-printed, an address as host:port.
static func canonical(text: String, default_port := DEFAULT_PORT) -> String:
	var r := resolve(text, default_port)
	if not r["ok"]: return text.strip_edges()
	if r["code"]: return pretty(normalize(text))
	var h := str(r["host"])
	if h.contains(":"): h = "[%s]" % h
	return "%s:%d" % [h, int(r["port"])]
