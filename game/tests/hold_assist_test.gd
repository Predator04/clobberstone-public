extends SceneTree
## Options > ACCESSIBILITY > HOLD TO GET UP (view/hold_assist.gd): a held button while knocked down gets you up sooner,
## never sooner than real mashing, never fires an attack out of the get-up, and changes nothing when off or for a
## person who mashes. Sim only (HoldAssist filters the input the way main.gd / net_session.gd do).
## godot --headless --path . -s tests/hold_assist_test.gd

## Knock P1 down and feed it input(t) (raw, before HoldAssist) until it's up; returns [ticks down, attacked after].
func _run(assist: bool, input: Callable) -> Array:
	GameConfig.hold_getup = assist
	var s := Sim.new_match([0, 1], 3)
	s.fighters[0][D.F_X] = -4000
	s.fighters[1][D.F_X] = 4000
	for i in 5: Sim.step(s, PackedByteArray([0, 0, 0, 0]))
	Sim._set_state(s.fighters[0], D.S_DOWN)
	var down := 0
	var attacked := false
	for t in 120:
		var raw: int = input.call(t)
		var v := HoldAssist.filter(0, raw, s)
		Sim.step(s, PackedByteArray([v, 0, 0, 0]))
		var st: int = s.fighters[0][D.F_STATE]
		if st == D.S_DOWN: down = t + 1
		if st == D.S_ATTACK: attacked = true
	return [down, attacked]

func _init() -> void:
	var held := func(_t: int) -> int: return D.IN_ATTACK
	var mash := func(t: int) -> int: return D.IN_ATTACK if t % 2 == 0 else 0   # the fastest a person can mash
	var none := func(_t: int) -> int: return 0
	var off_held := _run(false, held)
	var on_held := _run(true, held)
	var off_mash := _run(false, mash)
	var on_mash := _run(true, mash)
	var on_none := _run(true, none)
	print("down ticks: nothing %d, held (off) %d, held (on) %d, fastest mash %d (with it on: %d)" % [on_none[0], off_held[0], on_held[0], off_mash[0], on_mash[0]])
	var ok := true
	ok = ok and on_none[0] - off_held[0] <= Sim.MASH_STEP   # off: holding is just its first press (as before)
	ok = ok and on_held[0] < off_held[0]                 # on: holding helps...
	ok = ok and on_held[0] >= off_mash[0]                # ... never more than the fastest mashing
	ok = ok and on_mash[0] == off_mash[0]                # a masher is untouched
	ok = ok and not on_held[1]                           # the held button doesn't swing out of the get-up
	GameConfig.hold_getup = false
	print("HOLD ASSIST TEST: ", "ALL PASS" if ok else "FAIL")
	quit(0 if ok else 1)
