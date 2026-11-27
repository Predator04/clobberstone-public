extends SceneTree
## Balance check: CPU vs CPU at the same level, on the sim alone.
##  1v1 (default): every roster fighter against every other, both sides, several stages (one round each).
##  BAL_MODE=ffa: 4-player free-for-alls with random line-ups (each fighter appears equally often), one round each.
## Per fighter: win rate (+-95% confidence), and for FFA the placement score (share of the other three it finished
## ahead of: last one standing beats all three; fair = 50%, like a 1v1 win rate), damage per hit landed, how quickly
## it KOs (seconds from GO to each KO it lands), and how often it reaches Clobber Mode (transforms per fight).
## usage: [BAL_N=4] [BAL_LEVEL=0.6] [BAL_ONLY=3] [BAL_MODE=1v1|ffa] [BAL_WITH=i] [BAL_PART=k BAL_PARTS=n] [BAL_SEED=0] [BAL_SET=...]
##        godot --headless -s tests/balance_test.gd
## (1v1: BAL_N fights per pairing, alternating sides and stages; BAL_ONLY=i runs fighter i against everyone, a quick
##  check. FFA: BAL_N fights. BAL_PART / BAL_PARTS split the fights over parallel runs; each prints RAW lines that
##  tools/balance_merge.py adds up.)
const STAGES := [0, 1, 2, 3, 5, 6]
const MAX_TICKS := 60 * 60 * 4

var nf := 0
# per fighter tallies
var wins := []; var played := []; var ticks := []; var beat := []; var faced := []
var hits := []; var dmg := []; var kos := []; var ko_ticks := []; var pcs := []

func _env(k: String, d: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else d

func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(_env("BAL_N", "4"))
	var lv := float(_env("BAL_LEVEL", "0.6"))
	var only := int(_env("BAL_ONLY", "-1"))
	var mode := _env("BAL_MODE", "1v1")
	var part := int(_env("BAL_PART", "0"))
	var parts := int(_env("BAL_PARTS", "1"))
	var seed0 := int(_env("BAL_SEED", "0"))
	var with_i := int(_env("BAL_WITH", "-1"))
	var cross := _env("BAL_CROSS", "0") == "1"   # 1v1: fast set against heavy set only (set-wide checks)
	nf = FighterDB.defs.size()
	_overrides(_env("BAL_SET", ""))
	for a in [wins, played, ticks, beat, faced, hits, dmg, kos, ko_ticks, pcs]:
		for i in nf: a.append(0)
	var pair := {}   # "i:j" -> wins of i over j
	var t0 := Time.get_ticks_msec()
	var idx := 0
	if mode == "ffa":
		var rng := RandomNumberGenerator.new()
		var deck := []
		for k in n:
			# line-ups dealt from a shuffled deck of the roster, so every fighter appears equally often
			var chars := []
			for p in 4:
				if deck.is_empty():
					rng.seed = 9001 + seed0 * 7919 + k * 31 + p
					deck = range(nf); _shuffle(deck, rng)
				var c: int = deck.pop_back()
				while c in chars and deck.size() > 0:
					deck.push_front(c); c = deck.pop_back()
				chars.append(c)
			if with_i >= 0 and not with_i in chars: chars[k % 4] = with_i   # BAL_WITH=i: fighter i in every line-up
			if idx % parts == part:
				_fight(chars, 7100 + seed0 * 100003 + k * 7, STAGES[k % STAGES.size()], lv, k, true)
			idx += 1
	else:
		for i in nf:
			for j in range(i + 1, nf):
				if only >= 0 and i != only and j != only: continue
				if cross and FighterDB.defs[i].get("can_lift_heavy", false) == FighterDB.defs[j].get("can_lift_heavy", false): continue
				var wi := 0
				for k in n:
					idx += 1
					if (idx - 1) % parts != part: continue
					var swap := k % 2 == 1
					var chars := [j, i] if swap else [i, j]
					var w: int = _fight(chars, 5000 + seed0 * 100003 + i * 97 + j * 13 + k, STAGES[(i + j + k) % STAGES.size()], lv, k + i * 3 + j, false)
					if w == i: wi += 1
				pair["%d:%d" % [i, j]] = wi
	print("BALANCE %s (%s, CPU level %.2f, part %d/%d, %.0f s)" % [mode, ("%d fights per pairing" % n) if mode != "ffa" else ("%d fights" % n), lv, part, parts, (Time.get_ticks_msec() - t0) / 1000.0])
	for i in nf:
		print("RAW %s %s %d %d %d %d %d %d %d %d %d %d" % [mode, FighterDB.defs[i]["id"], wins[i], played[i], ticks[i], beat[i], faced[i], hits[i], dmg[i], kos[i], ko_ticks[i], pcs[i]])
	var order := range(nf)
	order.sort_custom(func(x, y): return float(wins[x]) / maxi(played[x], 1) > float(wins[y]) / maxi(played[y], 1))
	print("  fighter      win%%  +-95%%   (wins/played)  place%%  dmg/hit  KO at s  clobber/fight  avg fight s")
	for i in order:
		if played[i] == 0: continue
		var p: float = float(wins[i]) / played[i]
		print("  %-11s %5.1f  %4.1f  (%4d / %4d)  %5.1f   %5.1f   %6.1f   %5.2f        %5.1f" % [FighterDB.defs[i]["id"], 100 * p,
				196.0 * sqrt(p * (1 - p) / played[i]), wins[i], played[i], 100.0 * beat[i] / maxi(faced[i], 1),
				float(dmg[i]) / maxi(hits[i], 1), ko_ticks[i] / 60.0 / maxi(kos[i], 1), float(pcs[i]) / played[i], ticks[i] / 60.0 / played[i]])
	if mode != "ffa" and parts == 1:
		var lop := []
		for key in pair:
			var r := float(pair[key]) / n
			if r >= 0.75 or r <= 0.25: lop.append([absf(r - 0.5), key, pair[key]])
		lop.sort_custom(func(x, y): return x[0] > y[0])
		print("  lopsided pairings (>= 75%):")
		for e in lop.slice(0, 15):
			var ij2: PackedStringArray = e[1].split(":")
			print("    %s %d - %d %s" % [FighterDB.defs[int(ij2[0])]["id"], e[2], n - e[2], FighterDB.defs[int(ij2[1])]["id"]])
	quit()

## BAL_SET="ribbit:jump_vel=300,kit:sp2.damage=70,@heavy:throw.damage=80,bruno:sp1.hit.r=2000": try numbers without
## editing the JSON (this run only; @fast / @heavy = every fighter of that set).
func _overrides(spec: String) -> void:
	for item in spec.split(",", false):
		var who: String = item.split(":")[0]
		var kv: PackedStringArray = item.split(":")[1].split("=")
		var path: PackedStringArray = kv[0].split(".")
		for d in FighterDB.defs:
			var heavy: bool = d.get("can_lift_heavy", false)
			if not (d["id"] == who or (who == "@heavy" and heavy) or (who == "@fast" and not heavy)): continue
			var tgt: Dictionary = d
			if path.size() > 1:
				tgt = d["drive"] if path[0] == "drive" else d["moves"][path[0]]
				for k in range(1, path.size() - 1): tgt = tgt[path[k]]
			tgt[path[path.size() - 1]] = int(kv[1])
			if path.size() > 1 and path[0] != "drive":
				var m: Dictionary = d["moves"][path[0]]
				m["total"] = int(m["startup"]) + int(m["active"]) + int(m["recovery"])
		print("BAL_SET ", item)

func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]; a[i] = a[j]; a[j] = t

## One round; returns the winning character (-1: none). Tallies everything above.
func _fight(chars: Array, seed: int, stage: int, lv: float, bseed: int, ffa: bool) -> int:
	var np := chars.size()
	var s := Sim.new_match(chars, seed, stage)
	if ffa: Sim.set_rules(s, 180, 2, 1, 0, Sim.ITEM_MASK_ALL)
	var bots := []
	for p in np:
		var b := CpuBot.new(p, 31 + bseed * 7 + p * 26 + chars[p])
		b.level = lv
		bots.append(b)
	var hp := []; var pc := []; var out_at := []
	for p in np:
		hp.append(s.fighters[p][D.F_HP]); pc.append(0); out_at.append(-1)
	var t := 0
	var inp := PackedByteArray([0, 0, 0, 0])
	while s.round_over == 0 and t < MAX_TICKS:
		for p in np: inp[p] = bots[p].next_input(s)
		Sim.step(s, inp)
		t += 1
		for p in np:
			var f: PackedInt32Array = s.fighters[p]
			var h: int = f[D.F_HP]
			if h < hp[p] and s.fight_timer != s.time_limit:   # (not Sudden Death dropping everyone to 1)
				var a: int = f[D.F_LASTHITBY]
				if a >= 0 and a < np and a != p:
					hits[chars[a]] += 1
					if h == 0: kos[chars[a]] += 1; ko_ticks[chars[a]] += t
			if h == 0 and out_at[p] < 0: out_at[p] = t
			hp[p] = h
			if f[D.F_PC] > 0 and pc[p] == 0: pcs[chars[p]] += 1
			pc[p] = f[D.F_PC]
	for z in 40:
		if s.round_over > 0: break
		Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	var w: int = s.winner
	for p in np:
		var c: int = chars[p]
		played[c] += 1; ticks[c] += t
		dmg[c] += s.stat_dmg[p]
		if p == w: wins[c] += 1
		# placement: out later (or still in, with more life) beats out earlier
		for q in np:
			if q == p: continue
			faced[c] += 1
			var mine: int = MAX_TICKS * 2 + s.fighters[p][D.F_HP] if out_at[p] < 0 else out_at[p]
			var theirs: int = MAX_TICKS * 2 + s.fighters[q][D.F_HP] if out_at[q] < 0 else out_at[q]
			if p == w or (q != w and mine > theirs): beat[c] += 1
			elif mine == theirs and q != w: beat[c] += 0   # (a tie counts for neither)
	return chars[w] if w >= 0 and w < np else -1
