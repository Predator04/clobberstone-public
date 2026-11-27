## Options > ACCESSIBILITY > HOLD TO GET UP. The sim cuts a knockdown short for every fresh button press while down
## (Sim.MASH_STEP / MASH_CAP). With this on, a button HELD while knocked down is turned into steady presses on this
## side, before the input reaches the sim: one every PULSE ticks (10 a second, a steady mash; a fast masher still gets
## up a little sooner). Nothing in the sim changes and online the other machines just see presses, so it's fair and
## deterministic everywhere. It stops pressing near the end of the knockdown, so the held button doesn't fire an attack
## out of the get-up (Sim.BUFFER_TICKS). Presses the person makes themselves always pass straight through.
## Used by main.gd local_input_for (local seats) and net/net_session.gd (this machine's online seat).
class_name HoldAssist

const PULSE := 6
static var _prev: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]   # raw input last tick, per seat
static var _n: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]      # ticks held while down, per seat
static var _sup: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]    # buttons kept from the sim until they're let go (after the get-up)

## raw: the seat's input this tick, as read from its devices; s: the fight as it stands; p: the seat.
static func filter(p: int, raw: int, s: SimState) -> int:
	if p < 0 or p >= _prev.size(): return raw
	var held := raw & Sim.BUTTONS & _prev[p]   # buttons held since last tick (not a new press)
	_prev[p] = raw
	_sup[p] &= raw   # (a button let go is a button again)
	var down := GameConfig.hold_getup and held != 0 and s != null and p < s.fighters.size() \
		and s.fighters[p][D.F_STATE] == D.S_DOWN and s.fighters[p][D.F_HP] > 0
	if not down:
		_n[p] = 0
		return raw & ~_sup[p]
	var f: PackedInt32Array = s.fighters[p]
	_n[p] += 1
	_sup[p] |= held
	if Sim.DOWN_TICKS - f[D.F_MASH] - f[D.F_SFRAME] <= Sim.BUFFER_TICKS + 2: return raw & ~held   # (no press buffered into the get-up)
	return raw if _n[p] % PULSE == 0 else raw & ~held
