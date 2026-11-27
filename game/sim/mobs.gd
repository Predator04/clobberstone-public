## The Clockwork Gauntlet: waves of wind-up wooden soldiers that P1 and an ally fight together
## (the Arcade's co-op wave stage, like the original's mannequin corridor). Deterministic and
## rollback-safe: all of it lives in SimState.mobs (MAX x M_SIZE ints) and SimState.mob_wave.
##
## Soldiers march at the nearest fighter, wind up (0.4 s, club raised) and swing.
## A few blows break one; blasts and shots work too. Three waves (5, 7, then 10 soldiers, at most
## 6 on the field at once, the rest marching in as others fall). Clear them all to win; it's lost
## if both fighters go down.
class_name Mobs

enum { M_ACTIVE, M_HP, M_X, M_Y, M_Z, M_VX, M_VZ, M_STATE, M_TIMER, M_FACE, M_HITS, M_FLASH, M_SIZE }
enum { MS_WALK, MS_WIND, MS_SWING, MS_HURT, MS_DOWN, MS_GONE }

const MAX := 8
const ON_FIELD := 6
const WAVES := [5, 7, 10]
const WAVES_REMIX := [6, 9, 12, 9]   # Arcade Remix (SimState.remix): bigger waves, and a fourth
const HP := 130
const R := 380
const HEIGHT := 1600
const SPEED := 30
const REACH := 1050          # starts a swing when the target is this close
const WIND := 24
const SWING := 8
const RECOVER := 40
const HIT_FWD := 750
const HIT_R := 520
const DMG := 30
const HURT := 18
const DOWN_T := 70           # lies there before vanishing
const HIT_BIT_BASE := 8      # attacker hitmask bits 8..15: already hit soldier i with this swing

static func active(s: SimState) -> bool:
	return s.mobs.size() == MAX * M_SIZE

static func start(s: SimState) -> void:
	s.mobs = PackedInt32Array()
	s.mobs.resize(MAX * M_SIZE)
	s.mobs.fill(0)
	s.mob_wave = 0
	s.mob_left = waves(s)[0]
	s.mob_timer = 90

static func idx(i: int, field: int) -> int:
	return i * M_SIZE + field

static func alive_count(s: SimState) -> int:
	var n := 0
	for i in MAX:
		if s.mobs[idx(i, M_ACTIVE)] == 1 and s.mobs[idx(i, M_STATE)] != MS_DOWN: n += 1
	return n

## Soldiers still to beat in this wave (on the field and still to march in).
static func remaining(s: SimState) -> int:
	return alive_count(s) + s.mob_left

static func cleared(s: SimState) -> bool:
	return active(s) and s.mob_wave >= waves(s).size()

## This Gauntlet's waves (soldiers in each): the Remix has more.
static func waves(s: SimState) -> Array:
	return WAVES_REMIX if s.remix == 1 else WAVES

static func update(s: SimState) -> void:
	if not active(s) or cleared(s): return
	var m := s.mobs
	# march in: one at a time from the edges while there is room
	s.mob_timer -= 1
	if s.mob_left > 0 and s.mob_timer <= 0 and alive_count(s) < ON_FIELD:
		_spawn(s)
		s.mob_left -= 1
		s.mob_timer = 40
	# next wave once this one is all down
	if s.mob_left == 0 and alive_count(s) == 0:
		var lying := false
		for i in MAX:
			if m[idx(i, M_ACTIVE)] == 1: lying = true
		if not lying:
			s.mob_wave += 1
			if s.mob_wave < waves(s).size():
				s.mob_left = waves(s)[s.mob_wave]
				s.mob_timer = 150
			return
	for i in MAX:
		if m[idx(i, M_ACTIVE)] == 0: continue
		_think(s, i)

static func _spawn(s: SimState) -> void:
	var m := s.mobs
	for i in MAX:
		if m[idx(i, M_ACTIVE)] != 0: continue
		var r := FX.rng_next(s.rng)
		var side := r % 4
		var along := ((r >> 4) % 12000) - 6000
		var e := Stage.half(s) - 700
		var x := along if side < 2 else (e if side == 2 else -e)
		var z := along if side >= 2 else (e if side == 0 else -e)
		for f in M_SIZE: m[idx(i, f)] = 0
		m[idx(i, M_ACTIVE)] = 1
		m[idx(i, M_HP)] = HP
		m[idx(i, M_X)] = x
		m[idx(i, M_Z)] = z
		m[idx(i, M_Y)] = 0   # they march along the floor (never up on walkways or blocks)
		m[idx(i, M_FACE)] = FX.atan2_q(-x, -z)
		m[idx(i, M_STATE)] = MS_WALK
		return

static func _nearest(s: SimState, x: int, z: int) -> int:
	var best := 1 << 60
	var bi := -1
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0: continue
		var d := (f[D.F_X] - x) * (f[D.F_X] - x) + (f[D.F_Z] - z) * (f[D.F_Z] - z)
		if d < best:
			best = d; bi = p
	return bi

static func _think(s: SimState, i: int) -> void:
	var m := s.mobs
	if m[idx(i, M_FLASH)] > 0: m[idx(i, M_FLASH)] -= 1
	var st := m[idx(i, M_STATE)]
	var x := m[idx(i, M_X)]
	var z := m[idx(i, M_Z)]
	m[idx(i, M_TIMER)] -= 1
	match st:
		MS_WALK:
			var tq := _nearest(s, x, z)
			if tq < 0: return
			var o: PackedInt32Array = s.fighters[tq]
			var dx := o[D.F_X] - x
			var dz := o[D.F_Z] - z
			var want := FX.atan2_q(dx, dz)
			m[idx(i, M_FACE)] = FX.turn_toward(m[idx(i, M_FACE)], want, 120)
			if dx * dx + dz * dz < REACH * REACH and absi(o[D.F_Y] - m[idx(i, M_Y)]) < 1200:
				_state(s, i, MS_WIND, WIND)
				return
			var f := m[idx(i, M_FACE)]
			_move(s, i, SPEED * FX.sin_q(f) >> 12, SPEED * FX.cos_q(f) >> 12)
		MS_WIND:
			if m[idx(i, M_TIMER)] <= 0: _state(s, i, MS_SWING, SWING)
		MS_SWING:
			var f2 := m[idx(i, M_FACE)]
			var hx := x + (HIT_FWD * FX.sin_q(f2) >> 12)
			var hz := z + (HIT_FWD * FX.cos_q(f2) >> 12)
			var hy := m[idx(i, M_Y)] + 900
			for p in s.fighters.size():
				var t: PackedInt32Array = s.fighters[p]
				if t[D.F_ACTIVE] == 0 or t[D.F_STATE] == D.S_KO or t[D.F_INVULN] > 0 or Sim._untouchable(t): continue
				if m[idx(i, M_HITS)] & (1 << p): continue
				if Sim._sphere_hits_fighter(hx, hy, hz, HIT_R, t):
					m[idx(i, M_HITS)] |= 1 << p
					Sim._damage(s, -1, t, p, t, DMG, 18, 60, 120, D.HF_KNOCKDOWN, f2)
			if m[idx(i, M_TIMER)] <= 0: _state(s, i, MS_HURT, RECOVER)   # (recovering: open to hits)
		MS_HURT:
			_move(s, i, m[idx(i, M_VX)], m[idx(i, M_VZ)])
			m[idx(i, M_VX)] = m[idx(i, M_VX)] * 3 / 4
			m[idx(i, M_VZ)] = m[idx(i, M_VZ)] * 3 / 4
			if m[idx(i, M_TIMER)] <= 0: _state(s, i, MS_WALK, 0)
		MS_DOWN:
			if m[idx(i, M_TIMER)] <= 0: m[idx(i, M_ACTIVE)] = 0

static func _state(s: SimState, i: int, st: int, t: int) -> void:
	s.mobs[idx(i, M_STATE)] = st
	s.mobs[idx(i, M_TIMER)] = t
	s.mobs[idx(i, M_HITS)] = 0

## Move a soldier, keeping it in the arena, out of solid blocks and off the fighters.
static func _move(s: SimState, i: int, vx: int, vz: int) -> void:
	var m := s.mobs
	var x := m[idx(i, M_X)] + vx
	var z := m[idx(i, M_Z)] + vz
	var lim := Stage.half(s) - R
	x = clampi(x, -lim, lim)
	z = clampi(z, -lim, lim)
	var xz: Array = Stage.push_out_of_solids(s, x, m[idx(i, M_Y)], z, R)
	x = xz[0]; z = xz[1]
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0: continue
		var dx := x - f[D.F_X]
		var dz := z - f[D.F_Z]
		var md := R + 380
		var d2 := dx * dx + dz * dz
		if d2 < md * md and d2 > 0:
			var d := FX.isqrt(d2)
			x = f[D.F_X] + dx * md / d
			z = f[D.F_Z] + dz * md / d
	m[idx(i, M_X)] = x
	m[idx(i, M_Z)] = z

# ---------------------------------------------------------------- taking hits
## Which soldier (if any, and not yet hit by this swing) does a sphere touch? -1 for none.
static func touched(s: SimState, x: int, y: int, z: int, r: int, skip_mask: int = 0) -> int:
	if not active(s): return -1
	var m := s.mobs
	for i in MAX:
		if m[idx(i, M_ACTIVE)] == 0 or m[idx(i, M_STATE)] == MS_DOWN: continue
		if skip_mask & (1 << (HIT_BIT_BASE + i)): continue
		var my := m[idx(i, M_Y)]
		if y < my - r or y > my + HEIGHT + r: continue
		var dx := x - m[idx(i, M_X)]
		var dz := z - m[idx(i, M_Z)]
		var rr := R + r
		if dx * dx + dz * dz <= rr * rr: return i
	return -1

static func hurt(s: SimState, i: int, dmg: int, dir: int, kb: int) -> void:
	var m := s.mobs
	m[idx(i, M_HP)] = maxi(m[idx(i, M_HP)] - dmg, 0)
	m[idx(i, M_FLASH)] = 8
	m[idx(i, M_VX)] = kb * FX.sin_q(dir) >> 12
	m[idx(i, M_VZ)] = kb * FX.cos_q(dir) >> 12
	if m[idx(i, M_HP)] == 0:
		_state(s, i, MS_DOWN, DOWN_T)
		m[idx(i, M_FACE)] = (dir + 2048) & FX.ANG_MASK
	elif m[idx(i, M_STATE)] != MS_SWING:
		_state(s, i, MS_HURT, HURT)

## A blast hurts every soldier near it.
static func blast(s: SimState, x: int, y: int, z: int, dmg: int) -> void:
	if not active(s): return
	var m := s.mobs
	for i in MAX:
		if m[idx(i, M_ACTIVE)] == 0 or m[idx(i, M_STATE)] == MS_DOWN: continue
		var dx := m[idx(i, M_X)] - x
		var dz := m[idx(i, M_Z)] - z
		var dy := m[idx(i, M_Y)] + 800 - y
		if dx * dx + dy * dy + dz * dz <= 1900 * 1900:
			hurt(s, i, dmg, FX.atan2_q(dx, dz), 120)
