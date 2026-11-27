## The Brass Colossus: a giant clockwork boss that stands in the middle of the arena (the Arcade's
## last fight, P1 + a CPU ally against it, like the original's co-op boss). Deterministic and
## rollback-safe: its whole state is SimState.boss (empty when there is no boss), and its choices
## come from the match RNG.
##
## It turns toward the nearest fighter and, after a short pause, does one of:
##   STOMP    raises a foot (1 s), then a shockwave ring runs out across the floor: jump it
##   SWEEP    winds an arm back (0.75 s), then sweeps it through the half in front of it, low
##   BARRAGE  lobs two boulders at fighters, one after the other (each lands about 0.8 s later)
##   VENT     vents steam round its feet (0.67 s warning): a short-range answer to hugging it
## Below half health it winds up a quarter faster. Arcade Remix (SimState.remix): Overdrive, see STOMP_ECHO. Any blow, shot, thrown thing or blast that
## touches its body hurts it; its body is solid.
class_name Boss

enum { B_HP, B_STATE, B_TIMER, B_FACE, B_HITS, B_FLASH, B_SPAN, B_KIND,
	B_H0,                                  # the Idol's hands: 2 x [X, Y, Z, state, timer]
	B_P3 = 18,                             # (B_H0 + 10; a literal so other scripts can resolve these) Remix: 1 once the Idol's third phase (Sunfall) has begun
	B_SUNT,                                # Sunfall: ticks to the next burst (warning in the last SUN_WARN)
	B_SUNHITS,                             # Sunfall: fighters already burnt by this burst (bits)
	B_SUN0,                                # Sunfall: the marked spots, SUN_SPOTS x [X, Z]
	B_SIZE = 29 }                          # (B_SUN0 + 8)
## Which boss: the Brass Colossus (the Arcade's first boss) or the Sun Idol (the last).
enum { KIND_COLOSSUS, KIND_IDOL }
# The Sun Idol: a giant stone idol behind the north edge of the ruins; only its two hands reach the
# plaza. Each hand in turn hovers over a fighter (a ring marks the spot), slams down, rests on the
# ground (now it can be hurt), and lifts again. Below half life the hands hover for less time.
enum { H_HOVER, H_FALL, H_REST, H_RISE }
const BS_IDOL := 20        # the Idol's B_STATE while alive (BS_DEAD when beaten)
const IDOL_HP := 3600      # (was 2900: the last Arcade boss went down easier than the Colossus; phase thresholds are fractions of it)
const HAND_R := 1100       # a hand's reach (hurtbox and slam centre) in mm
const HAND_Y := 4200       # hovering height
const HAND_HOVER := 95
const HAND_HOVER_FAST := 62
const HAND_FALL := 14
const HAND_REST := 78
const HAND_RISE := 24
const HAND_SPEED := 75     # mm per tick while hovering after its target
const SLAM_R := 1500
const SLAM_DMG := 70
# Sun Gaze (below two-thirds life): every GAZE_EVERY ticks the Idol picks a fighter's column and,
# after GAZE_WARN ticks of warning, burns a beam down the whole plaza along it (north to south).
const GAZE_EVERY := 660
const GAZE_WARN := 70
const GAZE_ON := 30
const GAZE_HALF := 700      # half the beam's width (mm)
const GAZE_DMG := 45
# Sunfall (Arcade Remix only, SimState.remix: the Idol's third phase, below half its life): the hands hover for
# HAND_HOVER_P3, and every SUN_EVERY ticks the Idol marks SUN_SPOTS spots on the plaza (one on each fighter standing,
# the rest from the RNG) and SUN_WARN ticks later sunfire bursts up from each (SUN_R, SUN_DMG): keep moving.
const HAND_HOVER_P3 := 50
const SUN_SPOTS := 4
const SUN_EVERY := 250     # (was 330 / 80 / 55 from a third of its life: a fair-level CPU with the Remix ally won 8/8,
const SUN_WARN := 70       #  burnt twice in 8 fights, Sunfall lasting ~33 s; tests/sunfall_probe.gd)
const SUN_FIRST := 150     # ticks from the start of the phase to the first burst
const SUN_R := 1300
const SUN_DMG := 70
const SUN_SHOW := 24       # ticks the burst stays on screen (view: sunfall_state 2)
enum { BS_IDLE, BS_STOMP_WIND, BS_STOMP, BS_SWEEP_WIND, BS_SWEEP, BS_BARRAGE, BS_VENT_WIND, BS_VENT, BS_DEAD }

const HP := 2400
const R := 1500            # body radius (mm)
const H := 6500            # height
const TURN := 24           # facing turn per tick while idle
const IDLE := 100
const STOMP_WIND := 60
const STOMP_T := 32
const STOMP_R0 := 1500
const STOMP_R1 := 6500
const STOMP_BAND := 650
const STOMP_DMG := 45
const SWEEP_WIND := 45
const SWEEP_T := 40
const SWEEP_R1 := 5600
const SWEEP_DMG := 50
const BARRAGE_T := 75      # three boulders at ticks 20 / 40 / 60
const VENT_WIND := 40
const VENT_T := 20
const VENT_R := 3200
const VENT_DMG := 30
const HIT_BIT := 1 << 7    # attacker hitmask bit for "already hit the boss with this swing"
# Overdrive (Arcade Remix only, SimState.remix): every stomp sends a second shockwave STOMP_ECHO ticks behind the first
# (land the first jump and jump again), a barrage lobs three boulders (BARRAGE_REMIX ticks) instead of two, and below
# half life it winds up by OVERDRIVE_WIND (num / 8) instead of a quarter faster.
const STOMP_ECHO := 22
const ECHO_BIT := 16       # B_HITS bit (ECHO_BIT + p): fighter p already hit by the second ring
const BARRAGE_REMIX := [20, 35, 50]
const OVERDRIVE_WIND := 5

static func active(s: SimState) -> bool:
	return s.boss.size() == B_SIZE

static func spawn(s: SimState, kind: int = KIND_COLOSSUS) -> void:
	s.boss = PackedInt32Array()
	s.boss.resize(B_SIZE)
	s.boss.fill(0)
	s.boss[B_KIND] = kind
	s.boss[B_HP] = HP
	s.boss[B_STATE] = BS_IDLE
	s.boss[B_TIMER] = IDLE + 60
	s.boss[B_FACE] = 2048
	s.boss[B_SPAN] = 0
	if kind == KIND_IDOL:
		s.boss[B_HP] = IDOL_HP
		s.boss[B_STATE] = BS_IDOL
		s.boss[B_TIMER] = GAZE_EVERY
		for h in 2:
			s.boss[hi(h, 0)] = -3500 if h == 0 else 3500
			s.boss[hi(h, 1)] = HAND_Y
			s.boss[hi(h, 2)] = 5000
			s.boss[hi(h, 3)] = H_HOVER
			s.boss[hi(h, 4)] = 150 + h * 90

## Index of hand h's field f (0 X, 1 Y, 2 Z, 3 state, 4 timer).
static func hi(h: int, f: int) -> int:
	return B_H0 + h * 5 + f

static func is_idol(s: SimState) -> bool:
	return active(s) and s.boss[B_KIND] == KIND_IDOL

static func max_hp(s: SimState) -> int:
	return IDOL_HP if is_idol(s) else HP

static func _wind(s: SimState, t: int) -> int:
	if s.boss[B_HP] * 2 >= HP: return t
	return t * OVERDRIVE_WIND / 8 if s.remix == 1 else t * 3 / 4

## Overdrive: the Remix Colossus (stomps echo, three-boulder barrages).
static func overdrive(s: SimState) -> bool:
	return active(s) and s.boss[B_KIND] == KIND_COLOSSUS and s.remix == 1

## A stomp's whole length (the echo ring runs STOMP_ECHO ticks longer).
static func stomp_len(s: SimState) -> int:
	return STOMP_T + STOMP_ECHO if overdrive(s) else STOMP_T

## One tick of the boss (called from Sim.step while the fight is on).
static func update(s: SimState) -> void:
	if not active(s): return
	var b := s.boss
	if b[B_FLASH] > 0: b[B_FLASH] -= 1
	if b[B_STATE] == BS_DEAD: return
	if b[B_KIND] == KIND_IDOL:
		_idol_update(s)
		return
	b[B_TIMER] -= 1
	var st := b[B_STATE]
	match st:
		BS_IDLE:
			var tq := _nearest(s)
			if tq >= 0:
				var o: PackedInt32Array = s.fighters[tq]
				b[B_FACE] = FX.turn_toward(b[B_FACE], FX.atan2_q(o[D.F_X], o[D.F_Z]), TURN)
			if b[B_TIMER] <= 0: _choose(s, tq)
		BS_STOMP_WIND:
			if b[B_TIMER] <= 0: _go(s, BS_STOMP, stomp_len(s))
		BS_STOMP:
			_ring(s, stomp_radius(s), 0)
			if overdrive(s): _ring(s, stomp_radius2(s), ECHO_BIT)
			if b[B_TIMER] <= 0: _go(s, BS_IDLE, _wind(s, IDLE))
		BS_SWEEP_WIND:
			if b[B_TIMER] <= 0: _go(s, BS_SWEEP, SWEEP_T)
		BS_SWEEP:
			var a1 := sweep_angle(s)
			var a0 := a1 - 2048 / SWEEP_T - 1
			for p in s.fighters.size():
				var f: PackedInt32Array = s.fighters[p]
				if not _can_hit(s, p, f) or f[D.F_Y] > 1500: continue
				var d := FX.isqrt(f[D.F_X] * f[D.F_X] + f[D.F_Z] * f[D.F_Z])
				if d > SWEEP_R1: continue
				var w := 500 * 652 / maxi(d, 1)
				var dd := (FX.atan2_q(f[D.F_X], f[D.F_Z]) - a0 + w) & FX.ANG_MASK
				if dd > a1 - a0 + 2 * w: continue
				b[B_HITS] |= 1 << p
				Sim._damage(s, -1, f, p, f, SWEEP_DMG, 24, 160, 200, D.HF_KNOCKDOWN, (a1 + 1024) & FX.ANG_MASK)
			if b[B_TIMER] <= 0: _go(s, BS_IDLE, _wind(s, IDLE))
		BS_BARRAGE:
			var k2 := BARRAGE_T - b[B_TIMER]
			if overdrive(s):
				if BARRAGE_REMIX.has(k2): _lob(s, BARRAGE_REMIX.find(k2))
			elif k2 == 20 or k2 == 50: _lob(s, k2 / 30)
			if b[B_TIMER] <= 0: _go(s, BS_IDLE, _wind(s, IDLE))
		BS_VENT_WIND:
			if b[B_TIMER] <= 0: _go(s, BS_VENT, VENT_T)
		BS_VENT:
			for p in s.fighters.size():
				var f: PackedInt32Array = s.fighters[p]
				if not _can_hit(s, p, f) or f[D.F_Y] > 2500: continue
				if f[D.F_X] * f[D.F_X] + f[D.F_Z] * f[D.F_Z] > VENT_R * VENT_R: continue
				b[B_HITS] |= 1 << p
				Sim._damage(s, -1, f, p, f, VENT_DMG, 20, 140, 300, D.HF_LAUNCH, FX.atan2_q(f[D.F_X], f[D.F_Z]))
			if b[B_TIMER] <= 0: _go(s, BS_IDLE, _wind(s, IDLE))

# ---------------------------------------------------------------- the Sun Idol
static func _idol_update(s: SimState) -> void:
	var b := s.boss
	var alive := []
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 1 and s.fighters[p][D.F_HP] > 0: alive.append(p)
	var lim := Stage.half(s) - HAND_R
	_gaze(s, alive)
	_sunfall(s, alive)
	for h in 2:
		var st := b[hi(h, 3)]
		b[hi(h, 4)] -= 1
		var t := b[hi(h, 4)]
		match st:
			H_HOVER:
				b[hi(h, 1)] = HAND_Y
				if not alive.is_empty():
					# each hand shadows its own fighter (they swap every slam)
					var f: PackedInt32Array = s.fighters[alive[(h + b[B_SPAN]) % alive.size()]]
					var dx := f[D.F_X] - b[hi(h, 0)]
					var dz := f[D.F_Z] - b[hi(h, 2)]
					var d := FX.isqrt(dx * dx + dz * dz)
					var stp := mini(HAND_SPEED, d)
					if d > 0 and t > 12:   # it stops following just before it drops
						b[hi(h, 0)] = clampi(b[hi(h, 0)] + dx * stp / d, -lim, lim)
						b[hi(h, 2)] = clampi(b[hi(h, 2)] + dz * stp / d, -lim, lim)
				if t <= 0: _hand(s, h, H_FALL, HAND_FALL)
			H_FALL:
				var gy := _ground(s, h)
				b[hi(h, 1)] = gy + (HAND_Y - gy) * maxi(t, 0) / HAND_FALL
				if t <= 0:
					b[hi(h, 1)] = gy
					_slam(s, h)
					_hand(s, h, H_REST, HAND_REST)
			H_REST:
				b[hi(h, 1)] = _ground(s, h)
				if t <= 0: _hand(s, h, H_RISE, HAND_RISE)
			H_RISE:
				var gy2 := _ground(s, h)
				b[hi(h, 1)] = gy2 + (HAND_Y - gy2) * (HAND_RISE - maxi(t, 0)) / HAND_RISE
				if t <= 0:
					b[B_SPAN] += 1
					_hand(s, h, H_HOVER, HAND_HOVER_P3 if phase3(s) else (HAND_HOVER_FAST if b[B_HP] * 2 < IDOL_HP else HAND_HOVER))

## The height a hand comes down to (the floor, or the top of the altar or a wall under it).
static func _ground(s: SimState, h: int) -> int:
	return maxi(Stage.surface_below(s, s.boss[hi(h, 0)], s.boss[hi(h, 2)], HAND_Y - 200), 0)

## The Sun Gaze: counts down only once the Idol is below two-thirds life.
static func _gaze(s: SimState, alive: Array) -> void:
	var b := s.boss
	if b[B_HP] * 3 >= IDOL_HP * 2: return
	b[B_TIMER] -= 1
	var t := b[B_TIMER]
	if t == GAZE_WARN + GAZE_ON and not alive.is_empty():
		var f: PackedInt32Array = s.fighters[alive[b[B_SPAN] % alive.size()]]
		b[B_FACE] = clampi(f[D.F_X], -Stage.half(s) + GAZE_HALF, Stage.half(s) - GAZE_HALF)   # the column
		b[B_HITS] = 0
	if t > 0 and t <= GAZE_ON:
		for p in s.fighters.size():
			var f2: PackedInt32Array = s.fighters[p]
			if f2[D.F_ACTIVE] == 0 or f2[D.F_HP] <= 0 or f2[D.F_INVULN] > 0 or (b[B_HITS] & (1 << p)): continue
			if f2[D.F_STATE] in [D.S_KO, D.S_GRABBED, D.S_PCHANGE_IN] or f2[D.F_Y] > 2500: continue
			if absi(f2[D.F_X] - b[B_FACE]) < GAZE_HALF:
				b[B_HITS] |= 1 << p
				Sim._damage(s, -1, f2, p, f2, GAZE_DMG, 22, 120, 200, D.HF_LAUNCH, 1024 if f2[D.F_X] >= b[B_FACE] else 3072)
	if t <= 0: b[B_TIMER] = GAZE_EVERY

## The Sun Gaze now: 0 none, 1 warning (the column's marked), 2 burning. Its column: gaze_x.
static func gaze_state(s: SimState) -> int:
	if not is_idol(s) or s.boss[B_STATE] == BS_DEAD or s.boss[B_HP] * 3 >= IDOL_HP * 2: return 0
	var t := s.boss[B_TIMER]
	if t > 0 and t <= GAZE_ON: return 2
	if t > GAZE_ON and t <= GAZE_ON + GAZE_WARN: return 1
	return 0

static func gaze_x(s: SimState) -> int:
	return s.boss[B_FACE]

## The Idol's third phase (Remix only): below a third of its life.
static func phase3(s: SimState) -> bool:
	return is_idol(s) and s.remix == 1 and s.boss[B_STATE] != BS_DEAD and s.boss[B_HP] * 2 < IDOL_HP

## Sunfall: mark the spots SUN_WARN ticks ahead, then burst sunfire up from all of them at once.
static func _sunfall(s: SimState, alive: Array) -> void:
	var b := s.boss
	if not phase3(s): return
	if b[B_P3] == 0:
		b[B_P3] = 1
		b[B_SUNT] = SUN_FIRST
	b[B_SUNT] -= 1
	var t := b[B_SUNT]
	if t == SUN_WARN:
		var lim := Stage.half(s) - SUN_R / 2
		for k in SUN_SPOTS:
			var r := FX.rng_next(s.rng)
			var x := ((r >> 4) % (lim * 2)) - lim
			var z := ((r >> 16) % (lim * 2)) - lim
			if k < alive.size():   # one on each fighter standing (round robin from B_SPAN), a little off
				var f: PackedInt32Array = s.fighters[alive[(k + b[B_SPAN]) % alive.size()]]
				x = f[D.F_X] + (r % 601) - 300
				z = f[D.F_Z] + ((r >> 9) % 601) - 300
			b[B_SUN0 + k * 2] = clampi(x, -lim, lim)
			b[B_SUN0 + k * 2 + 1] = clampi(z, -lim, lim)
		b[B_SUNHITS] = 0
	if t == 0:
		for p in s.fighters.size():
			var f2: PackedInt32Array = s.fighters[p]
			if f2[D.F_ACTIVE] == 0 or f2[D.F_HP] <= 0 or f2[D.F_INVULN] > 0 or (b[B_SUNHITS] & (1 << p)): continue
			if f2[D.F_STATE] in [D.S_KO, D.S_GRABBED, D.S_PCHANGE_IN] or f2[D.F_Y] > 2500: continue
			for k in SUN_SPOTS:
				var dx := f2[D.F_X] - b[B_SUN0 + k * 2]
				var dz := f2[D.F_Z] - b[B_SUN0 + k * 2 + 1]
				if dx * dx + dz * dz < SUN_R * SUN_R:
					b[B_SUNHITS] |= 1 << p
					Sim._damage(s, -1, f2, p, f2, SUN_DMG, 24, 110, 260, D.HF_LAUNCH, FX.atan2_q(dx, dz))
					break
		b[B_SUNT] = SUN_EVERY

## Sunfall now, for the view and the CPUs: 0 none, 1 the spots are marked (warning), 2 bursting (just went off).
static func sunfall_state(s: SimState) -> int:
	if not phase3(s) or s.boss[B_P3] == 0: return 0
	var t := s.boss[B_SUNT]
	if t > 0 and t <= SUN_WARN: return 1
	if t > SUN_EVERY - SUN_SHOW: return 2
	return 0

## Sunfall spot k: [x, z] (mm).
static func sunfall_spot(s: SimState, k: int) -> Array:
	return [s.boss[B_SUN0 + k * 2], s.boss[B_SUN0 + k * 2 + 1]]

## Ticks to the coming burst (only meaningful while sunfall_state is 1).
static func sunfall_left(s: SimState) -> int:
	return s.boss[B_SUNT]

static func _hand(s: SimState, h: int, st: int, t: int) -> void:
	s.boss[hi(h, 3)] = st
	s.boss[hi(h, 4)] = t

static func _slam(s: SimState, h: int) -> void:
	var b := s.boss
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0: continue
		if f[D.F_STATE] in [D.S_KO, D.S_GRABBED, D.S_PCHANGE_IN] or absi(f[D.F_Y] - b[hi(h, 1)]) > 1500: continue
		var dx := f[D.F_X] - b[hi(h, 0)]
		var dz := f[D.F_Z] - b[hi(h, 2)]
		if dx * dx + dz * dz < SLAM_R * SLAM_R:
			Sim._damage(s, -1, f, p, f, SLAM_DMG, 24, 150, 230, D.HF_LAUNCH, FX.atan2_q(dx, dz))

## A hand's state and position, for the view and the CPUs: [x, y, z, state, timer].
static func hand(s: SimState, h: int) -> Array:
	var b := s.boss
	return [b[hi(h, 0)], b[hi(h, 1)], b[hi(h, 2)], b[hi(h, 3)], b[hi(h, 4)]]

## The sweeping arm's angle now (it sweeps the front half, from its left to its right).
static func sweep_angle(s: SimState) -> int:
	var b := s.boss
	var k := SWEEP_T - b[B_TIMER]
	return (b[B_FACE] - 1024 + 2048 * k / SWEEP_T) & FX.ANG_MASK

## Stomp shockwave radius now (mm), or 0.
static func stomp_radius(s: SimState) -> int:
	if not active(s) or s.boss[B_STATE] != BS_STOMP: return 0
	return _ring_r(stomp_len(s) - s.boss[B_TIMER])

## Overdrive's second (echo) shockwave radius now (mm), or 0.
static func stomp_radius2(s: SimState) -> int:
	if not overdrive(s) or s.boss[B_STATE] != BS_STOMP: return 0
	return _ring_r(stomp_len(s) - s.boss[B_TIMER] - STOMP_ECHO)

static func _ring_r(k: int) -> int:
	if k < 0 or k > STOMP_T: return 0
	return STOMP_R0 + (STOMP_R1 - STOMP_R0) * k / STOMP_T

## A shockwave ring of radius rr (0: none) hits the grounded fighters on it (once each: B_HITS bit hb + p).
static func _ring(s: SimState, rr: int, hb: int) -> void:
	if rr <= 0: return
	var b := s.boss
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if not _can_hit(s, p, f, hb) or f[D.F_Y] > 300 or f[D.F_GROUNDED] == 0: continue
		var d := FX.isqrt(f[D.F_X] * f[D.F_X] + f[D.F_Z] * f[D.F_Z])
		if d >= rr - STOMP_BAND and d <= rr + 250:
			b[B_HITS] |= 1 << (hb + p)
			Sim._damage(s, -1, f, p, f, STOMP_DMG, 24, 90, 240, D.HF_LAUNCH, FX.atan2_q(f[D.F_X], f[D.F_Z]))

static func _go(s: SimState, st: int, t: int) -> void:
	s.boss[B_STATE] = st
	s.boss[B_TIMER] = t
	s.boss[B_HITS] = 0

static func _choose(s: SimState, tq: int) -> void:
	var r := FX.rng_next(s.rng)
	var near := false
	if tq >= 0:
		var o: PackedInt32Array = s.fighters[tq]
		near = o[D.F_X] * o[D.F_X] + o[D.F_Z] * o[D.F_Z] < 3200 * 3200
	var roll := r % 100
	if near:
		if roll < 35: _go(s, BS_STOMP_WIND, _wind(s, STOMP_WIND))
		elif roll < 70: _go(s, BS_SWEEP_WIND, _wind(s, SWEEP_WIND))
		else: _go(s, BS_VENT_WIND, _wind(s, VENT_WIND))
	else:
		if roll < 55: _go(s, BS_BARRAGE, BARRAGE_T)
		else: _go(s, BS_STOMP_WIND, _wind(s, STOMP_WIND))

static func _nearest(s: SimState) -> int:
	var best := 1 << 60
	var bi := -1
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0: continue
		var d := f[D.F_X] * f[D.F_X] + f[D.F_Z] * f[D.F_Z]
		if d < best:
			best = d; bi = p
	return bi

static func _can_hit(s: SimState, p: int, f: PackedInt32Array, hb: int = 0) -> bool:
	if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0: return false
	if s.boss[B_HITS] & (1 << (hb + p)): return false
	return not f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_GRABBED, D.S_PCHANGE_IN]

## A boulder lobbed from its shoulder at a fighter (the k-th standing one, round robin).
static func _lob(s: SimState, k: int) -> void:
	var alive := []
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 1 and s.fighters[p][D.F_HP] > 0: alive.append(p)
	if alive.is_empty(): return
	var f: PackedInt32Array = s.fighters[alive[k % alive.size()]]
	var r := FX.rng_next(s.rng)
	var ox := (r % 1601) - 800          # not dead-on: a little scatter
	var oz := ((r >> 11) % 1601) - 800
	var sy := 6200
	var i := Sim._spawn_item(s, Sim.IK_BOMB, 0, sy, 0)
	var it: PackedInt32Array = s.items[i]
	it[D.I_STATE] = D.IS_FLYING
	it[D.I_OWNER] = -1
	it[D.I_USES] = Sim.DRIVE_ROCK
	it[D.I_TIMER] = 0
	# fixed 50-tick flight under the item gravity (10 / tick^2): vy chosen to land at y 0
	var tf := 50
	it[D.I_VX] = (f[D.F_X] + ox) / tf
	it[D.I_VZ] = (f[D.F_Z] + oz) / tf
	it[D.I_VY] = (10 * tf * tf / 2 - sy) / tf

# ---------------------------------------------------------------- taking damage
## Does a sphere (x, y, z, r) touch the boss's body?
static func touches(s: SimState, x: int, y: int, z: int, r: int) -> bool:
	if not active(s) or s.boss[B_STATE] == BS_DEAD: return false
	if s.boss[B_KIND] == KIND_IDOL:
		# only a hand resting on the ground can be hurt
		for h in 2:
			if s.boss[hi(h, 3)] != H_REST: continue
			var dx := x - s.boss[hi(h, 0)]
			var dy := y - s.boss[hi(h, 1)] - 600
			var dz := z - s.boss[hi(h, 2)]
			var rr := HAND_R + r
			if dx * dx + dy * dy + dz * dz <= rr * rr: return true
		return false
	if y < -r or y > H + r: return false
	var rr := R + r
	return x * x + z * z <= rr * rr

static func hurt(s: SimState, dmg: int) -> void:
	if not active(s) or s.boss[B_STATE] == BS_DEAD: return
	s.boss[B_HP] = maxi(s.boss[B_HP] - dmg, 0)
	s.boss[B_FLASH] = 8
	if s.boss[B_HP] == 0: _go(s, BS_DEAD, 0)

## Keep a body of radius r out of the boss (it's solid). Returns [x, z].
static func push_out(s: SimState, x: int, z: int, r: int) -> Array:
	if not active(s) or s.boss[B_STATE] == BS_DEAD: return [x, z]
	if s.boss[B_KIND] == KIND_IDOL:
		for h in 2:   # a resting hand is solid
			if s.boss[hi(h, 3)] != H_REST and s.boss[hi(h, 3)] != H_FALL: continue
			var hx := s.boss[hi(h, 0)]
			var hz := s.boss[hi(h, 2)]
			var md := HAND_R - 200 + r
			var dx := x - hx
			var dz := z - hz
			var d2 := dx * dx + dz * dz
			if d2 < md * md:
				if d2 == 0: return [hx + md, hz]
				var d := FX.isqrt(d2)
				x = hx + dx * md / d
				z = hz + dz * md / d
		var lim := Stage.half(s) - r   # (never shoved out of the arena)
		return [clampi(x, -lim, lim), clampi(z, -lim, lim)]
	var min_d := R + r
	var d2 := x * x + z * z
	if d2 >= min_d * min_d: return [x, z]
	if d2 == 0: return [min_d, 0]
	var d := FX.isqrt(d2)
	return [x * min_d / d, z * min_d / d]
