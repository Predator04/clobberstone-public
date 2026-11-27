extends SceneTree
## (dev) Where Sim.step's time goes: a copy of step()'s sequence with each section timed. Keep in step with Sim.step.

const SC := preload("res://tests/sim_scenarios.gd")
var acc := {}

func _t(name: String, t0: int) -> int:
	var t := Time.get_ticks_usec()
	acc[name] = acc.get(name, 0) + t - t0
	return t

func _init():
	var modes := ["normal", "items", "clobber", "party2"]
	var n_steps := 0
	for mode in modes:
		for stage in Stage.STAGES.size():
			var s: SimState = SC.make(stage, mode)
			var drv = SC.Driver.new(7 + stage * 101 + SC.MODES.find(mode))
			for i in 1500:
				var inputs: PackedByteArray = drv.next()
				if s.round_over > 0 or i < 300:
					Sim.step(s, inputs)
					continue
				n_steps += 1
				s.frame += 1
				var t := Time.get_ticks_usec()
				var counting := Sim.counting_down(s)
				if counting: s.start_t += 1
				else:
					Sim._update_stage(s); t = _t("stage", t)
					Sim._update_fight_clock(s); t = _t("clock", t)
					Boss.update(s); Mobs.update(s); t = _t("boss/mobs", t)
				var n := s.fighters.size()
				for p in n:
					var f: PackedInt32Array = s.fighters[p]
					if f[D.F_ACTIVE] == 0: continue
					var inp: int = inputs[p]
					if s.countdown > 0 and s.training == 0 and s.fight_timer <= Sim.START_LATE + s.start_shift: inp = Sim._start_press(s, f, inp)
					if f[D.F_BUFFT] > 0:
						f[D.F_BUFFT] -= 1
						if f[D.F_BUFFT] == 0: f[D.F_BUFF] = 0
					if f[D.F_STONESAFE] > 0: f[D.F_STONESAFE] -= 1
					if f[D.F_HITSTOP] > 0: Sim._buffer_input(f, inp)
					else: Sim._fighter_think(s, p, f, inp)
					f[D.F_PREVIN] = inp
				t = _t("think", t)
				Sim._resolve_grabs(s); t = _t("grabs", t)
				Sim._solids_list(s)
				for p in n:
					var f: PackedInt32Array = s.fighters[p]
					if f[D.F_ACTIVE] == 0: continue
					if f[D.F_HITSTOP] > 0:
						f[D.F_HITSTOP] -= 1
						continue
					Sim._fighter_physics(s, p, f)
				t = _t("physics", t)
				Sim._push_apart(s)
				Sim._sc_on = false
				t = _t("push_apart", t)
				Sim._resolve_hits(s); t = _t("hits", t)
				Sim._resolve_pole_hits(s); t = _t("pole_hits", t)
				Sim._update_items(s); t = _t("items", t)
				Sim._update_stones(s); t = _t("stones", t)
				if not counting and Sim.party_on(s): Sim._party_tick(s)
				t = _t("party", t)
				if s.training == 1: Sim._training_refill(s)
				else: Sim._check_round(s)
				t = _t("check_round", t)
				var c := s.clone(); t = _t("clone", t)
				s.checksum(); t = _t("checksum", t)
	var keys := acc.keys()
	keys.sort_custom(func(a, b): return acc[a] > acc[b])
	for k in keys: print("%-12s %8.1f us/step" % [k, acc[k] / float(n_steps)])
	quit()
