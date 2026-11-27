## Shared fixed-seed match setups for tests/sim_golden_test.gd and tests/sim_bench.gd: 4 fighters on every
## stage in a list of modes, driven by a deterministic pseudo-random input script (no CPU bots, so the
## results only depend on the sim).
extends RefCounted

const MODES := ["normal", "clobber", "items", "party1", "party2", "party3", "teams", "mutators", "ghosts", "boss", "gauntlet"]

static func make(stage: int, mode: String) -> SimState:
	FighterDB.ensure_loaded()
	var nc := FighterDB.defs.size()
	var chars := [(stage * 3) % nc, (stage * 3 + 1) % nc, (stage * 3 + 2) % nc, (stage * 3 + 5) % nc]
	var s := Sim.new_match(chars, 1000 + stage * 17 + MODES.find(mode), stage)
	match mode:
		"normal": Sim.set_rules(s, 180, 2, 1)
		"clobber":
			Sim.set_rules(s, 180, 2, 1)
			Sim.set_mutators(s, Sim.MUT_CLOBBER_ALWAYS)
		"items":
			Sim.set_rules(s, 180, 3, 1)
			Sim.set_extra_items(s, Sim.EXTRA_ITEMS_ALL)
		"party1", "party2", "party3":
			Sim.set_rules(s, 120, 2, 1)
			Sim.set_win_rules(s, 1, int(mode.right(1)))
		"teams": Sim.set_rules(s, 180, 2, 1, 1)
		"mutators":
			Sim.set_rules(s, 180, 3, 1)
			Sim.set_mutators(s, Sim.MUT_ALL & ~Sim.MUT_ONE_HIT)
		"ghosts":
			Sim.set_rules(s, 60, 2, 1)
			Sim.set_ghosts(s, 1)
		"boss":
			Sim.set_rules(s, 0, 2, 1)
			Sim.set_boss(s, Boss.KIND_COLOSSUS if stage % 2 == 0 else Boss.KIND_IDOL)
		"gauntlet":
			Sim.set_rules(s, 0, 2, 1)
			Sim.set_gauntlet(s)
	return s

## Input script: each seat holds a direction for a while and presses buttons often (fights, grabs, jumps, items).
class Driver:
	var rng := RandomNumberGenerator.new()
	var inp := PackedByteArray([0, 0, 0, 0])
	var hold := PackedInt32Array([0, 0, 0, 0])
	const DIRS := [0, 1, 2, 4, 8, 5, 9, 6, 10]
	func _init(seed: int) -> void:
		rng.seed = seed
	func next() -> PackedByteArray:
		for p in 4:
			var v := inp[p] & 15
			hold[p] -= 1
			if hold[p] <= 0:
				hold[p] = rng.randi_range(6, 40)
				v = DIRS[rng.randi_range(0, 8)]
			var r := rng.randi_range(0, 99)
			if r < 14: v |= D.IN_ATTACK
			elif r < 18: v |= D.IN_JUMP
			elif r < 22: v |= D.IN_ACTION
			elif r < 23: v |= D.IN_DISCARD
			inp[p] = v
		return inp
