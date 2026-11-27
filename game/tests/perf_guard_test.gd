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
	for i in 30: g.step(60.0, 9.5)   # 9.5 ms at 70% -> about 12.4 ms at 80%: too much
	_ok(is_equal_approx(Gfx.res_scale, 0.7), "no room for the next size up: stays where it is")
	Gfx.res_scale = 1.0
	g.free()
	print("PERF GUARD TEST: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
