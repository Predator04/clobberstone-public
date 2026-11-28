extends SceneTree
## AUTO RESOLUTION's decisions (view/perf_guard.gd), fed made-up seconds of frame rate and graphics-card time.
## usage: godot --headless --path . --script res://tests/perf_guard_test.gd
var fails := 0

func _ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("  FAIL ", what)
	else:
		print("  ok   ", what)

func _init() -> void:
	var g := PerfGuard.new()
	Gfx.res_scale = 1.0
	# a strong machine: 60 fps, the card barely busy -> never touched
	for i in 30: g.step(60.0, 3.0)
	_ok(Gfx.res_scale == 1.0, "holding 60: left at full resolution")
	# a slow processor: 40 fps but the card is idle -> a smaller picture would not help, left alone
	for i in 30: g.step(40.0, 4.0)
	_ok(Gfx.res_scale == 1.0, "slow processor, idle card: left at full resolution")
	# one bad second is not enough
	g.step(45.0, 20.0); g.step(60.0, 8.0); g.step(45.0, 20.0); g.step(60.0, 8.0)
	_ok(Gfx.res_scale == 1.0, "single slow seconds: no change")
	# a weak card: 38 fps, 24 ms of card time -> steps down after three seconds, by about sqrt(12 / 24)
	for i in 3: g.step(38.0, 24.0)
	_ok(Gfx.res_scale < 1.0 and Gfx.res_scale >= 0.65 and Gfx.res_scale <= 0.75, "weak card: down to about 70%% (got %d%%)" % roundi(Gfx.res_scale * 100.0))
	var first := Gfx.res_scale
	# still too slow at that size: down again, never under half
	for i in 12: g.step(40.0, 30.0)
	_ok(Gfx.res_scale < first and Gfx.res_scale >= PerfGuard.MIN_SCALE, "still slow: lower, but not under 50%% (got %d%%)" % roundi(Gfx.res_scale * 100.0))
	for i in 40: g.step(30.0, 40.0)
	_ok(is_equal_approx(Gfx.res_scale, PerfGuard.MIN_SCALE), "hopeless card: stops at 50%")
	# the heavy moment passes: the card has room, so it climbs back one step at a time to full
	var steps := 0
	var last := Gfx.res_scale
	for i in 80:
		g.step(60.0, 2.0)
		if Gfx.res_scale > last:
			steps += 1
			last = Gfx.res_scale
	_ok(is_equal_approx(Gfx.res_scale, 1.0) and steps >= 4, "room again: back to full in steps (%d steps)" % steps)
	# at a size where the next step up would not fit, it stays put (no see-saw)
	Gfx.res_scale = 0.7
	g.free()
	g = PerfGuard.new()
	for i in PerfGuard.PROBE_FIRST - 1: g.step(60.0, 9.5)   # 9.5 ms at 70% -> about 12.4 ms at 80%: too much
	_ok(is_equal_approx(Gfx.res_scale, 0.7), "no room for the next size up: stays where it is")
	# ... but not for good: a card that slows its clock to fit a frame cap always looks busy. After half a minute of
	# simply holding the frame rate the next size up is tried
	g.step(60.0, 9.5)
	_ok(is_equal_approx(Gfx.res_scale, 0.8), "the frame rate held for %d s: the next size up is tried (got %d%%)" % [PerfGuard.PROBE_FIRST, roundi(Gfx.res_scale * 100.0)])
	for i in PerfGuard.PROBE_WATCH + 1: g.step(60.0, 9.5)
	_ok(is_equal_approx(Gfx.res_scale, 0.8) and g._probing == 0 and g._probe_wait == PerfGuard.PROBE_FIRST, "it holds: kept")
	var waited := 0
	while is_equal_approx(Gfx.res_scale, 0.8) and waited < 100:
		g.step(60.0, 9.5)
		waited += 1
	_ok(is_equal_approx(Gfx.res_scale, 0.9) and waited <= PerfGuard.PROBE_FIRST, "and the one after that is tried in its turn (after %d s more)" % waited)
	# a try that does not hold: the old size comes back (not a smaller one) and the next try waits twice as long
	for i in 3: g.step(45.0, 19.0)
	_ok(is_equal_approx(Gfx.res_scale, 0.8) and g._probe_wait == PerfGuard.PROBE_FIRST * 2, "a try that drops frames: back to the size it came from, and the wait doubles (%d s)" % g._probe_wait)
	for i in PerfGuard.PROBE_FIRST * 2 - 1: g.step(60.0, 9.5)
	_ok(is_equal_approx(Gfx.res_scale, 0.8), "... so it is left alone for that long")
	g.step(60.0, 9.5)
	_ok(is_equal_approx(Gfx.res_scale, 0.9), "then tried again")
	for i in 3: g.step(45.0, 19.0)
	for k in 6:   # (failing every time: the wait stops growing at PROBE_MAX)
		for i in g._probe_wait: g.step(60.0, 9.5)
		for i in 3: g.step(45.0, 19.0)
	_ok(g._probe_wait == PerfGuard.PROBE_MAX and is_equal_approx(Gfx.res_scale, 0.8), "a size that never holds is tried at most every %d s" % PerfGuard.PROBE_MAX)
	# while the frame rate is held down on purpose (minimised, a handheld's pause menu) nothing is decided
	GameConfig._idle_cap = 10
	var capped := GameConfig.extra_cap_on()
	GameConfig._idle_cap = 0
	GameConfig._pause_cap = 30
	capped = capped and GameConfig.extra_cap_on()
	GameConfig._pause_cap = 0
	_ok(capped and not GameConfig.extra_cap_on(), "a minimised window's cap and a paused handheld's cap both count as 'held down on purpose'")
	g.free()
	g = PerfGuard.new()
	# FRAME RATE capped under 60 (a handheld on battery): the cap is the target, not 60
	Gfx.res_scale = 1.0
	for i in 10: g.step(30.0, 18.0, 30.0)
	_ok(Gfx.res_scale == 1.0, "30 cap, card at 18 ms: holding the cap, left alone")
	for i in 10: g.step(45.0, 12.0, 45.0)
	_ok(Gfx.res_scale == 1.0, "45 cap, card at 12 ms: left alone")
	for i in 10: g.step(24.0, 31.0, 30.0)
	_ok(Gfx.res_scale < 1.0 and Gfx.res_scale >= PerfGuard.MIN_SCALE, "30 cap, 24 fps with the card at 31 ms: smaller (got %d%%)" % roundi(Gfx.res_scale * 100.0))
	# a slow spell after the 3D buffers were rebuilt is waited out, not answered with a smaller picture
	g._expect_ms = 8.0
	g._spell_left = PerfGuard.SPELL_WAIT
	_ok(g.spell(40.0) and g.spells_waited == 1, "after a rebuild, five times the expected time: a spell, waited out")
	for i in PerfGuard.SPELL_WAIT - 2: g.spell(40.0)
	_ok(g.spell(40.0) and not g.spell(40.0), "... for ten seconds and no longer (then it is treated as real)")
	g._expect_ms = 8.0
	g._spell_left = PerfGuard.SPELL_WAIT
	_ok(not g.spell(9.0) and g._spell_left == 0, "a normal reading after a rebuild: nothing to wait for")
	g._spell_left = PerfGuard.SPELL_WAIT
	_ok(not g.spell(15.0), "... and the waiting is over once one normal reading has been seen")
	g._expect_ms = 0.0
	g._spell_left = PerfGuard.SPELL_WAIT
	_ok(not g.spell(40.0), "no reading from before the rebuild: no guess is made")
	Gfx.res_scale = 1.0
	g.free()
	print("PERF GUARD TEST: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
