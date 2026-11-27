extends RefCounted
## Records the live fight for replays (view/replay_director.gd owns one; tests/replay_test.gd drives one by hand).
## Pure bookkeeping, no nodes: call before_step(state, inputs) just before each Sim.step of the live sim and
## after_step(state) just after. It keeps
##   - the whole match: the SimState it started from plus every tick's inputs (4 bytes a tick), and the finished
##     segments of a run whose fights each start from a fresh state (Survival, Daily Brawl, Arcade: chain = true);
##   - a ring of cloned states every RING_EVERY ticks (the last RING_KEEP), plus one at each round's start;
##   - this round's KO "moments": who went down, to whom, how (plain / Clobber Burst / stage hazard / ghost bomb),
##     the ring state from LEAD ticks before and the live checksum at the KO tick, so an instant replay can
##     re-simulate from the ring state into a separate state and land on exactly the same moment.
## Nothing here ever touches the state it's handed except to read and clone it.

const RING_EVERY := 30
const RING_KEEP := 16       # 8 s of states
const LEAD := 180           # ticks before the KO the instant replay starts (3 s; it starts on the ring state at or before that)
const POST := 45            # ticks it runs on after the KO

var segs: Array = []        # finished segments of this run: {start, log, checks}
var start: SimState = null  # the current segment's first state
var inputs_log := PackedByteArray()
var checks := {}            # tick -> checksum of the state after that many ticks (every ReplayStore.CHECK_EVERY)
var ring: Array = []        # [tick, SimState]
var round_snap: Array = []  # [tick, SimState] at the current round's start
var obj := 0                # instance id of the live state being recorded
var next_frame := -1
var round_no := -1
var round_n := 0            # tick the current round began at
var round_end_n := -1       # tick its round_over turned 1 (-1: still on)
var moments: Array = []     # this round's KOs (see _moment)
var prev_hp := PackedInt32Array([0, 0, 0, 0])
var seen_n := -1
var runs := 0               # how many times a fresh run began (the director starts a new replay file on a change)

func ticks() -> int:
	return inputs_log.size() / 4

func input_at(i: int) -> PackedByteArray:
	return inputs_log.slice(i * 4, i * 4 + 4)

## Just before Sim.step(s, inputs) on the live state. chain: if s is a new state object, it carries on this run
## (the next fight of a Survival / Daily / Arcade run) rather than starting a new one.
func before_step(s: SimState, inputs: PackedByteArray, chain := false) -> void:
	if s.get_instance_id() != obj or s.frame != next_frame:
		_begin(s, chain)
	var n := ticks()
	if s.round_no != round_no:
		round_no = s.round_no
		round_n = n
		round_end_n = -1
		moments.clear()
		round_snap = [n, s.clone()]
		for p in 4: prev_hp[p] = s.fighters[p][D.F_HP] if p < s.fighters.size() else 0
	elif n % RING_EVERY == 0:
		_snap(s, n)
	if n % ReplayStore.CHECK_EVERY == 0: checks[n] = s.checksum()
	for k in 4: inputs_log.append(inputs[k] if k < inputs.size() else 0)
	next_frame = s.frame + 1

func _begin(s: SimState, chain: bool) -> void:
	if chain and start != null and ticks() > 0:
		segs.append(segment())
	else:
		segs.clear()
		runs += 1
	start = s.clone()
	inputs_log = PackedByteArray()
	checks = {}
	ring.clear()
	round_snap = []
	moments.clear()
	obj = s.get_instance_id()
	round_no = -1
	round_end_n = -1
	seen_n = -1

func _snap(s: SimState, n: int) -> void:
	ring.append([n, s.clone()])
	while ring.size() > RING_KEEP: ring.pop_front()

## The current segment as ReplayStore.save_match wants it.
func segment() -> Dictionary:
	return {"start": start, "log": inputs_log, "checks": checks.duplicate()}

## Every segment so far, the current one last.
func all_segments() -> Array:
	var out := segs.duplicate()
	if start != null and ticks() > 0: out.append(segment())
	return out

## Just after Sim.step on the live state: spot KOs (and the round's end).
func after_step(s: SimState) -> void:
	if s.get_instance_id() != obj: return
	var n := ticks()
	if n == seen_n: return
	seen_n = n
	if s.round_no != round_no: return   # (a new round began inside this step: before_step starts its bookkeeping)
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 1 and prev_hp[p] > 0 and f[D.F_HP] <= 0: moments.append(_moment(s, n, p))
		prev_hp[p] = f[D.F_HP]
	if s.round_over == 1 and round_end_n < 0: round_end_n = n

func _moment(s: SimState, n: int, p: int) -> Dictionary:
	var f: PackedInt32Array = s.fighters[p]
	var by: int = f[D.F_LASTHITBY]
	var kind := "ko"
	if by >= 0 and by < s.fighters.size() and by != p:
		var a: PackedInt32Array = s.fighters[by]
		if a[D.F_GHOST] > 0: kind = "ghost"
		elif a[D.F_STATE] == D.S_ATTACK and str(Sim._move_def(a)["name"]).begins_with("fusion"): kind = "burst"
	elif by < 0 and not Boss.active(s) and not Mobs.active(s):
		kind = "hazard"
	var sn := snap_before(n - LEAD)
	return {"n": n, "victim": p, "by": by, "kind": kind, "snap_n": sn[0], "snap": sn[1], "sum": s.checksum(), "round": s.round_no}

## [tick, state] of the latest ring state at or before tick t in this round (or the round's earliest).
func snap_before(t: int) -> Array:
	var best: Array = round_snap if not round_snap.is_empty() else [0, start]
	for e in ring:
		if int(e[0]) > int(best[0]) and int(e[0]) <= t: best = e
	return best

## The moment an instant replay should show at the end of this round, or {}.
## level: 0 off, 1 the deciding KO (only if deciding), 2 every round, and a Clobber Burst / hazard / ghost-bomb KO
## from earlier in the round takes the place of a plain finishing KO.
func pick(level: int, deciding: bool) -> Dictionary:
	if level <= 0 or moments.is_empty(): return {}
	if level == 1 and not deciding: return {}
	var fin: Dictionary = {}
	if round_end_n >= 0:
		for m in moments:
			if int(m["n"]) <= round_end_n and int(m["n"]) >= round_end_n - 3: fin = m
	var big: Dictionary = {}
	for m in moments:
		if str(m["kind"]) != "ko": big = m
	if not fin.is_empty() and (str(fin["kind"]) != "ko" or big.is_empty() or level < 2): return fin
	if level >= 2: return big
	return fin

## Re-simulate a moment into a fresh state (never the live one): the ring state, stepped through the logged inputs
## up to the KO tick. Returns that state (its checksum matches m["sum"] when all is well).
func resim_to(m: Dictionary, upto := -1) -> SimState:
	var st: SimState = (m["snap"] as SimState).clone()
	var end: int = int(m["n"]) if upto < 0 else upto
	for i in range(int(m["snap_n"]), mini(end, ticks())): Sim.step(st, input_at(i))
	return st
