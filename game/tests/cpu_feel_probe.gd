extends SceneTree
## How each CPU level plays, on the sim alone: signs of erratic or robotic play, and how strong it is.
## For each level in CF_LEVELS (default 0.2,0.5,0.85,1.0) the CPU under test (seat k % 4) plays CF_N one-round free-for-alls
## against three reference CPUs at CF_REF (0.5), then CF_N one-on-one duels against one, stages 0-7 in turn
## (items Normal, hazards on, 180 s). Measured on the CPU under test while it's up and fighting:
##   goal switches / s  (CpuBot.goal changing from one target to another), flip-backs / s (back to the one before
##                      within 0.5 s: dithering between two targets)
##   reversals / s      (the stick turning more than 135 degrees within 8 ticks while walking: jitter)
##   stuck %            (walking ticks spent pushing the stick without moving: against walls / props)
##   idle %             (standing about with no input at all)
##   whiff %            (its own moves that hit nobody), far swings / min (a move started with nobody within 3 m)
##   env KOs / match    (KO'd with nobody's blow to blame: hazards, pits, its own bomb), env damage / min
##   reaction           (CpuBot.reacts: ticks from a foe's cue to the CPU's answer; median and % within 2 ticks: inhuman)
##   win %              (FFA: chance is 25%; duel: 50%)
## godot --headless --path . -s tests/cpu_feel_probe.gd      (CF_N=24 CF_LEVELS=0.2,0.5,0.85,1.0 CF_REF=0.5 CF_DUEL=1)
func _init() -> void:
	FighterDB.ensure_loaded()
	var n := int(OS.get_environment("CF_N")) if OS.get_environment("CF_N") != "" else 24
	var ref := float(OS.get_environment("CF_REF")) if OS.get_environment("CF_REF") != "" else 0.5
	var levels := (OS.get_environment("CF_LEVELS") if OS.get_environment("CF_LEVELS") != "" else "0.2,0.5,0.85,1.0").split(",")
	var duel := OS.get_environment("CF_DUEL") != "0"
	var nd := FighterDB.defs.size()
	print("level | goal sw/s | flipback/s | reversals/s | stuck% | idle% | whiff% | far swings/min | envKO/match | env dmg/min | react med | react<=2 | FFA win% | duel win%")
	for lvs in levels:
		var lv := float(lvs)
		var A := {play = 0, sw = 0, fb = 0, rev = 0, walk = 0, stuck = 0, idle = 0, atk = 0, miss = 0, far = 0, envko = 0, envdmg = 0, matches = 0, reacts = [], ffa_w = 0, ffa_n = 0, duel_w = 0, duel_n = 0}
		for mode in (["ffa", "duel"] if duel else ["ffa"]):
			for k in n:
				var st := k % 8
				var seed := 5300 + k * 37 + int(lv * 1000) * 0 + (0 if mode == "ffa" else 77777)
				var me := k % 4 if mode == "ffa" else k % 2
				var np := 4 if mode == "ffa" else 2
				var chars := []
				for p in np: chars.append((k * 3 + p * 5 + (k / nd)) % nd)
				var s := Sim.new_match(chars, seed, st)
				Sim.set_rules(s, 180, 2, 1, 0, Sim.ITEM_MASK_ALL)
				var bots := []
				for p in np:
					var b := CpuBot.new(p, seed + p * 13)
					b.level = lv if p == me else ref
					bots.append(b)
				_run(s, bots, me, A)
				if mode == "ffa":
					A.ffa_n += 1
					if s.winner == me: A.ffa_w += 1
				else:
					A.duel_n += 1
					if s.winner == me: A.duel_w += 1
		var r: Array = A.reacts
		r.sort()
		var fast := 0
		for x in r: if x <= 2: fast += 1
		var secs: float = maxf(A.play / 60.0, 1.0)
		print("%.2f | %.3f | %.3f | %.3f | %.1f | %.1f | %.0f | %.2f | %.2f | %.1f | %s | %.0f%% (%d) | %.0f%% | %s" % [lv, A.sw / secs, A.fb / secs, A.rev / secs,
			100.0 * A.stuck / maxi(A.walk, 1), 100.0 * A.idle / maxi(A.play, 1), 100.0 * A.miss / maxi(A.atk, 1), A.far / secs * 60.0,
			float(A.envko) / maxi(A.matches, 1), A.envdmg / secs * 60.0, str(r[r.size() / 2]) if r.size() > 0 else "-", 100.0 * fast / maxi(r.size(), 1), r.size(),
			100.0 * A.ffa_w / maxi(A.ffa_n, 1), ("%.0f%%" % (100.0 * A.duel_w / maxi(A.duel_n, 1))) if A.duel_n > 0 else "-"])
		if OS.get_environment("CF_DEBUG") != "": print("   switches ", A.keys().filter(func(x): return x.begins_with("k") or x.begins_with("e")).map(func(x): return "%s=%d" % [x, A[x]]))
	quit()

func _run(s: SimState, bots: Array, p: int, A: Dictionary) -> void:
	A.matches += 1
	var bot: CpuBot = bots[p]
	bot.reacts.clear()
	var lg := -1          # last goal (>= 0)
	var lg2 := -1         # the one before it
	var t_sw := -9999
	var ldx := 0
	var ldz := 0
	var ld_t := -9999
	var px := 0
	var pz := 0
	var hp0 := 0
	var in_atk := false
	var atk_hit := false
	var was_atk := false
	var was_fr := 0
	var t := 0
	var np := bots.size()
	while s.round_over == 0 and t < 60 * 60 * 4:
		var inp := PackedByteArray()
		inp.resize(4)
		for q in np: inp[q] = bots[q].next_input(s)
		var f: PackedInt32Array = s.fighters[p]
		px = f[D.F_X]; pz = f[D.F_Z]; hp0 = f[D.F_HP]
		var playing: bool = s.countdown == 0 and f[D.F_ACTIVE] == 1 and f[D.F_GHOST] == 0 and f[D.F_HP] > 0 and not f[D.F_STATE] in [D.S_KO, D.S_HELP]
		if playing:
			A.play += 1
			var g: int = bot.goal
			if g >= 0 and g != lg:
				if lg >= 0:
					A.sw += 1
					var kk := "k%d>%d" % [mini(lg / 100, 2), mini(g / 100, 2)]   # (0 foe, 1 stone, 2 item: CF_DEBUG=1 prints them)
					A[kk] = int(A.get(kk, 0)) + 1
					if g == lg2 and t - t_sw < 30: A.fb += 1
				t_sw = t
				lg2 = lg; lg = g
			var i: int = inp[p]
			var sx := (1 if i & D.IN_RIGHT else 0) - (1 if i & D.IN_LEFT else 0)
			var sz := (1 if i & D.IN_UP else 0) - (1 if i & D.IN_DOWN else 0)
			var free: bool = f[D.F_GROUNDED] == 1 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN]
			if free and i == 0 and f[D.F_STATE] == D.S_IDLE: A.idle += 1
			if free and (sx != 0 or sz != 0):
				A.walk += 1
				# (dot < 0 with both on the 8-way stick: more than 90 degrees; a full or 135-degree turn)
				if t - ld_t <= 8 and sx * ldx + sz * ldz < 0: A.rev += 1
				ldx = sx; ldz = sz; ld_t = t
		Sim.step(s, inp)
		t += 1
		f = s.fighters[p]
		if playing:
			var mx: int = f[D.F_X] - px
			var mz: int = f[D.F_Z] - pz
			var i2: int = inp[p]
			if f[D.F_GROUNDED] == 1 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN] and (i2 & (D.IN_UP | D.IN_DOWN | D.IN_LEFT | D.IN_RIGHT)) != 0 and mx * mx + mz * mz < 12 * 12:
				A.stuck += 1
		# its own moves: started, and did they hit anyone
		var attacking: bool = f[D.F_STATE] == D.S_ATTACK and f[D.F_MOVE] >= 0 and f[D.F_MOVE] < Sim.ITEM_MOVE_BASE
		var fresh: bool = attacking and (not was_atk or f[D.F_SFRAME] < was_fr)
		was_atk = attacking; was_fr = f[D.F_SFRAME]
		if in_atk and (not attacking or fresh):
			A.atk += 1
			if not atk_hit: A.miss += 1
			in_atk = false
		if fresh and not in_atk:
			in_atk = true; atk_hit = false
			var nd2 := 1 << 60
			for q in np:
				if q == p: continue
				var o: PackedInt32Array = s.fighters[q]
				if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0: continue
				var dx: int = o[D.F_X] - f[D.F_X]
				var dz: int = o[D.F_Z] - f[D.F_Z]
				nd2 = mini(nd2, dx * dx + dz * dz)
			if nd2 > 3000 * 3000: A.far += 1
		if in_atk and f[D.F_HITMASK] != 0: atk_hit = true
		# KO'd / hurt with nobody to blame
		if f[D.F_HP] < hp0 and (f[D.F_LASTHITBY] < 0 or f[D.F_LASTHITBY] == p):
			A.envdmg += hp0 - f[D.F_HP]
			var ek := "e%d" % s.stage_id   # (per stage: CF_DEBUG=1)
			A[ek] = int(A.get(ek, 0)) + hp0 - f[D.F_HP]
			if f[D.F_HP] <= 0: A.envko += 1
	(A.reacts as Array).append_array(Array(bot.reacts))
