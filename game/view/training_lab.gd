## Training tools (view-side, Training only): dummy settings, record & playback of the dummy's inputs, the info
## read-out (last hit, combo, frame data, advantage, the dummy's state), combo trials and position resets.
## Pure logic on the SimState (no nodes), so tests/training_test.gd drives it without the main scene; main.gd owns
## one (main.lab), asks it for the dummy's and P1's input each tick (the sim input path: deterministic), calls
## pre_step / post_step around Sim.step and shows info_lines() / trial_lines() in its own overlay.
## It never changes the rules: only what a Training player could set up by hand (a shield in the dummy's hands,
## stones held, the two fighters put back in place), and only on a Training state.
class_name TrainingLab
extends RefCounted

# ---- dummy settings (main.dummy_mode is the stance: Stand / Jump / Walk / Fight back) ----
## Block: there is no block button in Clobberstone: a held Shield is the guard (blocks blows from the front).
## Never / Always (a shield that never breaks) / After first hit (a gap in your string gets blocked) / Random (each combo).
const GUARDS := ["Never", "Always", "After first hit", "Random"]
const WAKEUPS := ["Normal", "Quick roll"]
const STONE_OPTS := ["Off", "0", "1", "2"]   # stones the dummy holds (Off: the normal stone race)
const ITEMS := [0, Sim.IK_SWORD, Sim.IK_HAMMER, Sim.IK_SPEAR, Sim.IK_PISTOL, Sim.IK_FROSTBLADE, Sim.IK_UMBRELLA]
const REC_MAX := 600   # 10 s at 60 ticks
const LINK_TICKS := 45   # a trial step may follow the last one this long after the dummy is back in neutral

var guard := 0
var wakeup := 0
var stones := 0          # index into STONE_OPTS
var item := 0            # index into ITEMS
var cpu_level := 1       # GameConfig.CPU_LEVELS index for the Fight back stance
var control := false     # P1's pad / keys drive the dummy (P1 stands still)
var info := true         # the info read-out shown

# ---- record & playback ----
enum { REC_OFF, REC_ON, REC_PLAY }
var rec_mode := REC_OFF
var rec := PackedByteArray()
var play_i := 0
var played := PackedByteArray()   # (tests) what playback actually fed the sim, in order

# ---- read-out ----
var combo_live := false
var combo_hits := 0
var combo_dmg := 0
var last_dmg := 0
var last_hit_move := ""
var move_name := ""      # P1's last move started
var move_fd := []        # [startup, active, recovery] from the fighter data
var hit_frame := 0       # the frame of the move it landed on
var hit_name := ""       # the move that landed last (hit or blocked) and its frame data
var hit_fd := []
var adv_down := false    # the dummy went down / flying after it (the advantage counts its whole get-up)
var adv := 0
var adv_kind := ""       # "hit" / "block" / "" (not measured yet)
var _adv_wait := false
var _p1_free := -1
var _d_free := -1
var _adv_t := 0
var _prev_hp := -1
var _prev_move := -1
var _prev_state := -1
var _prev_d_state := -1
var _shield_uses := -1
var _guard_roll := true
var _gave_i := -1        # the item slot of what we put in the dummy's hands
var _rng := RandomNumberGenerator.new()

# ---- combo trials ----
var fid := ""
var trials: Array = []    # [{name, steps: [move names], hint}]
var trial := 0            # the trial shown
var trial_step := 0       # steps of it done so far
var trial_last_t := -1000
var trials_done := 0      # bitmask (this session; Progress keeps the saved one)
var just_done := -1       # a trial finished this tick (main reports it to Progress)
var _t := 0

func _init() -> void:
	_rng.seed = 7

## Trials for a fighter, built from its moves (every fighter has p1-p3, sp1 and the shared grab / throw).
static func trials_for(def: Dictionary) -> Array:
	var out := []
	var mi: Dictionary = def["move_index"]
	if mi.has("p1") and mi.has("p2") and mi.has("p3"):
		out.append({"name": "Light ×3", "steps": ["p1", "p2", "p3"], "hint": "Attack, Attack, Attack"})
	# Light then a special: Special 1 (Jump + Attack), or Special 2 (Jump + Action) when Special 1 is an anti-air
	# that sails over a standing dummy (the quick set's rising specials)
	var sp := "sp1"
	if mi.has("sp1") and int(def["move_list"][mi["sp1"]].get("hit", {}).get("up", 0)) > 1200 and mi.has("sp2"): sp = "sp2"
	if mi.has("p1") and mi.has(sp):
		out.append({"name": "Light → %s", "arg": special_name(def, sp), "steps": ["p1", sp],
			"hint": "Attack, then Jump + Attack" if sp == "sp1" else "Attack, then Jump + Action"})
	if mi.has("throw"):
		out.append({"name": "Grab → Throw", "steps": ["grab", "throw"], "hint": "Action next to the dummy, then Attack"})
	return out

static func special_name(def: Dictionary, n: String) -> String:
	var m: Dictionary = def["move_list"][def["move_index"][n]]
	return str(m.get("special", "Special 1" if n == "sp1" else "Special 2"))

static func trial_title(t: Dictionary) -> String:
	var n: String = _tx(str(t["name"]))
	return n % _tx(str(t["arg"])) if t.has("arg") else n

func setup(def: Dictionary, done_mask: int) -> void:
	fid = str(def["id"])
	trials = trials_for(def)
	trials_done = done_mask
	trial = 0
	for i in trials.size():
		if trials_done & (1 << i) == 0:
			trial = i
			break
	trial_step = 0

## An item kind's title (Sim.ALBUM), as the Relic Album shows it.
static func item_title(kind: int) -> String:
	for e in Sim.ALBUM:
		if e[0] == kind: return str(e[2])
	return ""

## A move's display name ("Light 2", the special's own name, "Grab" ...).
static func move_title(def: Dictionary, n: String) -> String:
	match n:
		"p1": return "Light 1"
		"p2": return "Light 2"
		"p3": return "Light 3"
		"k1": return "Kick"
		"dash_p": return "Dash attack"
		"dash_k": return "Dash kick"
		"air_p": return "Air attack"
		"air_k": return "Air kick"
		"throw": return "Throw"
		"grab": return "Grab"
		"sp1", "sp2": return special_name(def, n)
		"drive", "drive_air": return str(FighterDB.pc_names(def)[0])
		"fusion1": return str(FighterDB.pc_names(def)[1])
		"fusion2": return str(FighterDB.pc_names(def)[2])
	return n.capitalize()

## Name and data of the move a fighter is doing ("" when none).
static func move_of(f: PackedInt32Array) -> Array:
	var mv: int = f[D.F_MOVE]
	if mv < 0: return ["", {}]
	if mv >= Sim.ITEM_MOVE_BASE:
		var il: Array = FighterDB.item_moves.get("move_list", [])
		var k := mv - Sim.ITEM_MOVE_BASE
		if k < 0 or k >= il.size(): return ["", {}]
		return [str(il[k]["name"]), il[k]]
	var ml: Array = FighterDB.defs[f[D.F_CHAR]]["move_list"]
	if mv >= ml.size(): return ["", {}]
	return [str(ml[mv]["name"]), ml[mv]]

const STATE_NAMES := ["Idle", "Running", "Jump start", "Airborne", "Landing", "Attacking", "Hitstun", "Launched",
	"Knocked down", "Getting up", "Grabbing", "Grabbed", "Thrown", "Picking up", "Throwing", "Clobber Mode", "KO",
	"On a pole", "Calling for help", "Hanging"]

## Can act (the frame-advantage end point): standing, running or in the air, no hitstun or hitstop.
static func can_act(f: PackedInt32Array) -> bool:
	return f[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_AIR] and f[D.F_HITSTUN] == 0 and f[D.F_HITSTOP] == 0

# ---------------------------------------------------------------- inputs
## The dummy's input this tick: playback, P1 driving it (control / recording), else `base` (its stance), with the
## quick-roll wake-up on top. p1_raw: P1's own pad / keys this tick.
func dummy_input(s: SimState, base: int, p1_raw: int) -> int:
	var inp := base
	if rec_mode == REC_PLAY and not rec.is_empty():
		inp = rec[play_i]
		played.append(inp)
		play_i = (play_i + 1) % rec.size()
	elif rec_mode == REC_ON:
		inp = p1_raw
		rec.append(inp)
		if rec.size() >= REC_MAX: rec_mode = REC_OFF
	elif control:
		inp = p1_raw
	else:
		inp = base
	var d: PackedInt32Array = s.fighters[1]
	if wakeup == 1 and d[D.F_STATE] == D.S_DOWN and rec_mode != REC_PLAY and not control:
		# mash (a fresh Jump press every other tick) and hold the stick away from P1: up sooner, rolling clear
		var f0: PackedInt32Array = s.fighters[0]
		inp = stick_toward(d, 2 * d[D.F_X] - f0[D.F_X], 2 * d[D.F_Z] - f0[D.F_Z]) | (D.IN_JUMP if s.frame % 2 == 0 else 0)
	return inp

## P1's own input: nothing while P1's pad drives the dummy.
func p1_input(raw: int) -> int:
	return 0 if control or rec_mode == REC_ON else raw

## Stick bits pointing fighter f at (x, z) (camera-relative, as the pads send them).
static func stick_toward(f: PackedInt32Array, x: int, z: int) -> int:
	var dx := x - f[D.F_X]; var dz := z - f[D.F_Z]
	var cy := FX.cos_q(Sim.input_yaw); var sy := FX.sin_q(Sim.input_yaw)
	var sx := (dx * cy - dz * sy) >> 12; var sz := (dx * sy + dz * cy) >> 12
	var b := 0
	if sx > 100: b |= D.IN_RIGHT
	elif sx < -100: b |= D.IN_LEFT
	if sz > 100: b |= D.IN_UP
	elif sz < -100: b |= D.IN_DOWN
	return b

func start_recording() -> void:
	rec = PackedByteArray()
	rec_mode = REC_ON
	play_i = 0

func stop_recording() -> void:
	if rec_mode == REC_ON: rec_mode = REC_OFF

func toggle_playback() -> void:
	if rec_mode == REC_PLAY: rec_mode = REC_OFF
	elif not rec.is_empty():
		rec_mode = REC_PLAY
		play_i = 0
		played = PackedByteArray()

# ---------------------------------------------------------------- around Sim.step
## Before the step: the dummy's shield / item / stones as set.
func pre_step(s: SimState) -> void:
	if s.training == 0 or s.fighters.size() < 2: return
	var d: PackedInt32Array = s.fighters[1]
	var f0: PackedInt32Array = s.fighters[0]
	var neutral := d[D.F_GRAB] < 0 and d[D.F_STATE] in [D.S_IDLE, D.S_RUN] and d[D.F_HITSTUN] == 0
	var want_shield := guard == 1 or (guard == 2 and combo_live) or (guard == 3 and _guard_roll)
	var holding: int = s.items[d[D.F_ITEM]][D.I_KIND] if d[D.F_ITEM] >= 0 else 0
	var want: int = Sim.IK_SHIELD if want_shield else int(ITEMS[item])
	if holding != want and d[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_HITSTUN, D.S_AIR, D.S_LAND] and d[D.F_PC] == 0:
		if holding != 0 and (d[D.F_ITEM] == _gave_i or want != 0):
			s.items[d[D.F_ITEM]][D.I_STATE] = D.IS_NONE   # (ours: it goes; anything it picked up stays in its hands)
			d[D.F_ITEM] = -1
			holding = 0
		if want != 0 and holding == 0: _gave_i = give_item(s, 1, want)
	if d[D.F_ITEM] >= 0 and s.items[d[D.F_ITEM]][D.I_KIND] == Sim.IK_SHIELD:
		var sh: PackedInt32Array = s.items[d[D.F_ITEM]]
		if guard == 1: sh[D.I_USES] = Sim.SHIELD_USES   # (Always: a shield that never breaks)
		_shield_uses = sh[D.I_USES]
		if neutral and d[D.F_ITEM] >= 0 and control == false and rec_mode == REC_OFF:
			d[D.F_FACE] = FX.atan2_q(f0[D.F_X] - d[D.F_X], f0[D.F_Z] - d[D.F_Z])   # the shield up towards P1
	else:
		_shield_uses = -1
	# stones held: topped back up to the count while P1 holds none and nobody is in Clobber Mode (so knocking
	# them loose and racing for the third is the drill: it resets once P1's stones are gone again)
	var want_st := stones - 1
	if want_st >= 0 and f0[D.F_PC] == 0 and d[D.F_PC] == 0 and f0[D.F_STONES] == 0 and neutral:
		var have := 0
		for g in D.STONE_COUNT:
			if d[D.F_STONES] & (1 << g): have += 1
		for g in D.STONE_COUNT:
			var st: PackedInt32Array = s.stones[g]
			if have < want_st and (d[D.F_STONES] & (1 << g)) == 0 and not (st[D.G_STATE] == D.GS_HELD and st[D.G_OWNER] != 1):
				st[D.G_STATE] = D.GS_HELD
				st[D.G_OWNER] = 1
				d[D.F_STONES] |= 1 << g
				have += 1
			elif have > want_st and (d[D.F_STONES] & (1 << g)) != 0:
				Sim._respawn_stone(st, 120)
				d[D.F_STONES] &= ~(1 << g)
				have -= 1

## Put an item of `kind` in fighter p's hands (Training: the dummy's item / shield).
static func give_item(s: SimState, p: int, kind: int) -> int:
	var f: PackedInt32Array = s.fighters[p]
	var i := Sim._spawn_item(s, kind, f[D.F_X], f[D.F_Y], f[D.F_Z])
	var it: PackedInt32Array = s.items[i]
	it[D.I_STATE] = D.IS_HELD
	it[D.I_OWNER] = p
	f[D.F_ITEM] = i
	return i

## After the step: the read-out (hits, combo, frame data, advantage) and the trials.
func post_step(s: SimState) -> void:
	_t += 1
	just_done = -1
	if s.fighters.size() < 2: return
	var f0: PackedInt32Array = s.fighters[0]
	var d: PackedInt32Array = s.fighters[1]
	var def0: Dictionary = FighterDB.defs[f0[D.F_CHAR]]
	# P1 started a move: its name and frame data
	var mv := move_of(f0)
	if f0[D.F_STATE] == D.S_ATTACK and (f0[D.F_MOVE] != _prev_move or _prev_state != D.S_ATTACK) and mv[0] != "":
		move_name = mv[0]
		var m: Dictionary = mv[1]
		move_fd = [int(m.get("startup", 0)), int(m.get("active", 0)), int(m.get("recovery", 0))]
	var hp: int = d[D.F_HP]
	var hit := _prev_hp >= 0 and hp < _prev_hp
	var blocked := false
	if _shield_uses >= 0 and d[D.F_ITEM] >= 0 and s.items[d[D.F_ITEM]][D.I_KIND] == Sim.IK_SHIELD and s.items[d[D.F_ITEM]][D.I_USES] < _shield_uses:
		blocked = true
	elif _shield_uses > 0 and d[D.F_ITEM] < 0 and _shield_uses == 1:
		blocked = true   # (its last block broke it)
	if hit or blocked:
		var nm: String = mv[0] if f0[D.F_STATE] == D.S_ATTACK and mv[0] != "" else move_name
		if hit:
			if not combo_live:
				combo_live = true
				combo_hits = 0
				combo_dmg = 0
			combo_hits += 1
			combo_dmg += _prev_hp - hp
			last_dmg = _prev_hp - hp
			last_hit_move = nm
		hit_frame = f0[D.F_SFRAME] if f0[D.F_STATE] == D.S_ATTACK else 0
		hit_name = nm
		hit_fd = move_fd.duplicate() if nm == move_name else []
		adv_down = false
		_adv_wait = true
		_p1_free = -1
		_d_free = -1
		_adv_t = 0
		adv_kind = "block" if blocked and not hit else "hit"
		if hit: _trial_event(nm)
	# P1 grabbed the dummy
	if d[D.F_STATE] == D.S_GRABBED and _prev_d_state != D.S_GRABBED and f0[D.F_GRAB] == 1:
		_trial_event("grab")
	# frame advantage: the dummy's first free tick minus P1's, after the last hit / block
	if _adv_wait:
		_adv_t += 1
		if d[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_THROWN]: adv_down = true
		if _p1_free < 0 and can_act(f0): _p1_free = _adv_t
		if _d_free < 0 and can_act(d): _d_free = _adv_t
		if _p1_free >= 0 and _d_free >= 0:
			adv = _d_free - _p1_free
			_adv_wait = false
		elif _adv_t > 600:
			_adv_wait = false
			adv_kind = ""
	var neutral: bool = d[D.F_GROUNDED] == 1 and d[D.F_HITSTUN] == 0 and d[D.F_STATE] in [D.S_IDLE, D.S_RUN]
	if combo_live and neutral:
		combo_live = false
		if guard == 3: _guard_roll = _rng.randi() % 2 == 0
	# a trial half done: it starts over once the dummy has been in neutral a while
	if trial_step > 0 and neutral and _t - trial_last_t > LINK_TICKS: trial_step = 0
	_prev_hp = hp
	_prev_move = f0[D.F_MOVE]
	_prev_state = f0[D.F_STATE]
	_prev_d_state = d[D.F_STATE]

func _trial_event(nm: String) -> void:
	if trials.is_empty(): return
	var steps: Array = trials[trial]["steps"]
	if trial_step > 0 and trial_step <= steps.size() and nm == steps[trial_step - 1] and nm != steps[mini(trial_step, steps.size() - 1)]:
		trial_last_t = _t   # another hit of the move just ticked off (a multi-hit): fine
		return
	if trial_step < steps.size() and nm == steps[trial_step]:
		trial_step += 1
		trial_last_t = _t
	else:
		trial_step = 1 if nm == steps[0] else 0
		trial_last_t = _t
	if trial_step >= steps.size():
		trials_done |= 1 << trial
		just_done = trial
		trial_step = 0

func select_trial(i: int) -> void:
	trial = clampi(i, 0, maxi(trials.size() - 1, 0))
	trial_step = 0

# ---------------------------------------------------------------- positions
## Both fighters back in place, facing each other: "centre" (open floor near the middle) or "wall" (the dummy
## with its back to the arena's +X wall). dist: the gap between them.
static func reset_positions(s: SimState, where: String, dist: int = 2000) -> void:
	var h := Stage.half(s)
	var cx := 0
	var gap := dist / 2
	if where == "wall":
		cx = h - 700 - gap
	for z in [0, 1800, -1800, 3600, -3600, 5400, -5400]:
		var ok := true
		for x in [cx - gap, cx + gap, cx]:
			var y0 := maxi(Stage.surface_below(s, x, z, 1000000), 0)
			if y0 > 300: ok = false
		if ok:
			_place(s, 0, cx - gap, z, cx + gap)
			_place(s, 1, cx + gap, z, cx - gap)
			return
	_place(s, 0, cx - gap, 0, cx + gap)
	_place(s, 1, cx + gap, 0, cx - gap)

static func _place(s: SimState, p: int, x: int, z: int, look_x: int) -> void:
	var f: PackedInt32Array = s.fighters[p]
	f[D.F_X] = x
	f[D.F_Z] = z
	f[D.F_Y] = maxi(Stage.surface_below(s, x, z, 1000000), 0) if Stage.has_floor(s) else f[D.F_Y]
	f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	f[D.F_FACE] = FX.atan2_q(look_x - x, 0)
	f[D.F_HITSTUN] = 0
	f[D.F_HITSTOP] = 0
	f[D.F_GRAB] = -1
	f[D.F_MOVE] = -1
	f[D.F_POLE] = -1
	f[D.F_GROUNDED] = 1 if Stage.has_floor(s) else f[D.F_GROUNDED]
	if f[D.F_STATE] != D.S_PCHANGE_IN: Sim._set_state(f, D.S_IDLE if f[D.F_GROUNDED] == 1 else D.S_AIR)
	f[D.F_HP] = FighterDB.defs[f[D.F_CHAR]]["hp"]

# ---------------------------------------------------------------- text
static func _tx(x: String) -> String:
	return String(TranslationServer.translate(x))

func info_lines(s: SimState) -> Array:
	var out := []
	var def0: Dictionary = FighterDB.defs[s.fighters[0][D.F_CHAR]]
	if last_hit_move != "":
		out.append(_tx("Last hit: %s   %d damage") % [_tx(move_title(def0, last_hit_move)), last_dmg])
	else:
		out.append(_tx("Last hit: -"))
	out.append((_tx("Combo: %d hits   %d damage" if combo_hits != 1 else "Combo: %d hit   %d damage") % [combo_hits, combo_dmg]) + ("" if combo_live else "   " + _tx("(ended)")) if combo_hits > 0 else _tx("Combo: -"))
	# frame data: the move that landed last (else the last one P1 threw out)
	var fd_name := hit_name if hit_fd.size() == 3 else move_name
	var fd: Array = hit_fd if hit_fd.size() == 3 else move_fd
	if fd_name != "" and fd.size() == 3:
		out.append(_tx("%s: startup %d · active %d · recovery %d") % [_tx(move_title(def0, fd_name)), fd[0], fd[1], fd[2]])
	if adv_kind != "" and not _adv_wait:
		var a := ("+%d" % adv) if adv > 0 else str(adv)
		out.append((_tx("On hit: %s frames (landed on frame %d)") if adv_kind == "hit" else _tx("On block: %s frames (landed on frame %d)")) % [a, hit_frame]
			+ ("   " + _tx("(knockdown)") if adv_down else ""))
	var d: PackedInt32Array = s.fighters[1]
	var st: int = d[D.F_STATE]
	var stn: String = _tx(STATE_NAMES[st]) if st >= 0 and st < STATE_NAMES.size() else "?"
	if d[D.F_HITSTUN] > 0: stn += " (%d)" % d[D.F_HITSTUN]
	out.append(_tx("Dummy: %s") % stn)
	var pad := LocalInput.seat_uses_pad(0)   # (a pad player: the same things are in the pause menu; no F-key names)
	match rec_mode:
		REC_ON: out.append((_tx("● REC %.1f / %d s  (pause menu: stop)") if pad else _tx("● REC %.1f / %d s  (F4: stop)")) % [rec.size() / 60.0, REC_MAX / 60])
		REC_PLAY: out.append((_tx("▶ PLAYBACK %.1f s  (pause menu: stop)") if pad else _tx("▶ PLAYBACK %.1f s  (F6: stop)")) % (rec.size() / 60.0))
	if control and rec_mode == REC_OFF: out.append(_tx("You are driving the dummy (pause menu: back)") if pad else _tx("You are driving the dummy (F3: back)"))
	out.append(_tx("Pause menu: drive the dummy, record, play, reset, hide this") if pad else _tx("F2 hide · F3 drive dummy · F4 record · F6 play · F7/F8 reset"))
	return out

## The trial checklist: the title, then one line per step with its tick.
func trial_lines() -> Array:
	if trials.is_empty(): return []
	var t: Dictionary = trials[trial]
	var def0: Dictionary = FighterDB.defs[FighterDB.by_id.get(fid, 0)]
	var out := [_tx("TRIAL %d / %d: %s") % [trial + 1, trials.size(), trial_title(t)] + ("   ✓" if trials_done & (1 << trial) else "")]
	var steps: Array = t["steps"]
	for i in steps.size():
		out.append(("✓  " if i < trial_step else "○  ") + _tx(move_title(def0, str(steps[i]))))
	out.append(_tx(str(t["hint"])))
	return out
