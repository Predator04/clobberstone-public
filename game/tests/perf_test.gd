extends SceneTree
func _init():
	var s := Sim.new_match([0, 1, 0, 1], 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var inp := PackedByteArray([0, 0, 0, 0])
	var t0 := Time.get_ticks_usec()
	var n := 6000
	for i in n:
		if i % 5 == 0:
			for p in 4: inp[p] = rng.randi() & 0xFF
		Sim.step(s, inp)
	var step_us := (Time.get_ticks_usec() - t0) / float(n)
	t0 = Time.get_ticks_usec()
	for i in 2000: var c := s.clone()
	var clone_us := (Time.get_ticks_usec() - t0) / 2000.0
	print("sim step: %.1f us   clone: %.1f us   worst-case 18-frame rollback: %.2f ms (budget 16.7 ms)" % [step_us, clone_us, 18 * (step_us + clone_us) / 1000.0])
	quit()
