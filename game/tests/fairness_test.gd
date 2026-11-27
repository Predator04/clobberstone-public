extends SceneTree
## Fair-fight checks: the stun-lock breaker, and a CPU against a player who does nothing.
## usage: godot --headless --path . -s tests/fairness_test.gd   (prints FAIRNESS PASS / FAIL)

func _init() -> void:
	FighterDB.ensure_loaded()
	var ok := _chain_breaker()
	ok = _cpu_vs_idle(0.85) and ok
	ok = _cpu_vs_idle(0.6) and ok
	print("FAIRNESS PASS" if ok else "FAIRNESS FAIL")
	quit(0 if ok else 1)

## Light hits back to back: the CHAIN_MAX-th knocks down; a pause in between starts the count again.
func _chain_breaker() -> bool:
	var s := Sim.new_match([0, 1], 5)
	s.training = 1
	var v: PackedInt32Array = s.fighters[0]
	var a: PackedInt32Array = s.fighters[1]
	var states := []
	for k in Sim.CHAIN_MAX:
		Sim._damage(s, 1, a, 0, v, 10, 16, 10, 0, 0, 0)
		states.append(v[D.F_STATE])
		for i in 6: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	var broke: bool = states[Sim.CHAIN_MAX - 1] == D.S_LAUNCHED and not (D.S_LAUNCHED in states.slice(0, Sim.CHAIN_MAX - 1))
	# a fresh run after a real pause doesn't knock down early
	for i in 300: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	Sim._damage(s, 1, a, 0, v, 10, 16, 10, 0, 0, 0)
	var fresh: bool = v[D.F_STATE] == D.S_HITSTUN
	print("chain breaker: states ", states, " -> knocked down on hit ", Sim.CHAIN_MAX, ": ", broke, "; fresh run starts over: ", fresh)
	return broke and fresh

## A CPU (slot 1) against a player who never presses anything: how long is the player ever kept from acting?
func _cpu_vs_idle(level: float) -> bool:
	var worst := 0
	var total_locked := 0
	var ticks := 0
	for st in [0, 2, 5]:
		for cid in [0, 6, 11]:
			var s := Sim.new_match([cid, (cid + 3) % FighterDB.defs.size()], 77 + st, st)
			s.training = 1
			var bot := CpuBot.new(1, 9)
			bot.level = level
			var run := 0
			for i in 3600:
				var b := PackedByteArray([0, bot.next_input(s), 0, 0])
				Sim.step(s, b)
				ticks += 1
				var f: PackedInt32Array = s.fighters[0]
				var locked: bool = f[D.F_STATE] in [D.S_HITSTUN, D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_GRABBED] or f[D.F_HITSTOP] > 0
				run = run + 1 if locked else 0
				if locked: total_locked += 1
				worst = maxi(worst, run)
	var share := 100.0 * total_locked / maxf(ticks, 1)
	print("cpu %.2f vs idle player: longest stretch unable to act %d ticks (%.1f s), %.0f%% of the time unable to act" % [level, worst, worst / 60.0, share])
	return worst < 240 and share < 60.0
