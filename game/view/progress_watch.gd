extends Node
class_name ProgressWatch
## Added to the arena by main.gd (one line at the end of its _ready). Watches the sim each tick after main has
## stepped it (a child's _physics_process runs after its parent's) and reports to Progress: fights won and lost,
## perfect starts, Clobber Mode, KOs by mine / thrown crate / stage hazard / Clobber Burst, Training combos, the
## Idol beaten with the ally standing, Versus matches decided. Also: shows the "CHALLENGE COMPLETE" toasts (top
## right, small, clear of the fight HUD), saves each finished fight's replay (ReplayStore) and plays a saved one
## back (--theater=<file>, the Theater screen). Nothing is counted in the demo or while a replay is showing.
## Online (not watching): the core tallies for this machine's seat only (fights, wins, KOs, damage, items, perfect
## starts, Versus matches), read ONLINE_SETTLE ticks after the round ends, when rollback can no longer change it.

const DECIDE_AT := 30          # ticks after the KO: the fight's tallies are final by then
const ONLINE_SETTLE := 68         # online: ticks after the KO, past any rollback (DECIDE_AT + net MAX_ROLLBACK 20 + MAX_DELAY 8 + 10)
const SAVE_REPLAY_AT := 95     # ticks after the KO: main.gd stops logging inputs at RP_TAIL (90)
const HAZARD_ASSIST := 180     # a stage hazard KO counts for P1 if P1 hit that fighter within 3 s
const MINE_WINDOW := 40
const MINE_R := 2600
const CRATE_R := 1900

var main: Node = null
var theater := false
var _theater_back := false

# per round
var _key := ""
var _prev_hp := PackedInt32Array([0, 0, 0, 0])
var _p1_hit := PackedInt32Array([-99999, -99999, -99999, -99999])
var _perfect_seen := false
var _prev_pc := 0
var _flawless := true
var _ally_ko := false
var _decided := false
var _replay_saved := false
var _match_counted := false
var _pc_at_end := false
var _prev_mines := {}          # item index -> [x, y, z] (P1's mines last tick)
var _prev_cargo: Array = []    # [x, y, z] of P1's flying crates / barrels last tick
var _mine_blasts: Array = []   # [x, y, z, frame]
var _tr_live := false
# Relic Album (P1): this fight's tallies {kind_name: {found, used, kos}}, flushed to Progress.album_record at the end
var _album := {}
var _prev_item := -1
var _last_boom := -1
var _prev_buff := 0
var _prev_bufft := 0
var _prev_start := -1          # sim frame P1's current item move started (new move = a use)
var _p1_shots := {}            # item index -> [album name, x, y, z] of P1's things in flight last tick
var _item_blasts: Array = []   # [album name, x, y, z, frame]: P1's thrown / fired things that just landed or went off
var _food_near := {}           # food lying within reach of P1 last tick
const ITEM_KO_WINDOW := 40
const ITEM_KO_R := 2600

# toasts
var _toast_layer: CanvasLayer = null
var _toast: Control = null
var _toast_t := -1.0
const TOAST_SECS := 3.4

func _ready() -> void:
	main = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("TOAST_SHOT") != "":   # (screenshots: a sample toast on screen)
		Progress.toasts.append({"title": "CHALLENGE COMPLETE", "text": "Off the Line", "reward": "100 coins"})
	for a in OS.get_cmdline_user_args() + GameConfig.args:
		if a.begins_with("--theater="):
			_start_theater.call_deferred(a.substr(10))

func _counting() -> bool:
	if main == null or theater: return false
	if Progress.debug_run(): return false   # (a screenshot / debug launch: nothing counts, no replay is saved)
	if main.get("demo") or main.get("replaying"): return false
	var n: Variant = main.get("net")
	if n != null and (n.get("spectating") or not n.get("started")): return false
	if main.get("state") == null: return false
	return true

func _mode() -> String:
	if main.get("training"): return "training"
	var dl: Variant = main.get("daily")
	if dl is Dictionary and not (dl as Dictionary).is_empty(): return "daily"
	if main.get("adventure") != null: return "adventure"
	if main.get("survival"): return "survival"
	if int(main.get("arcade_stage")) > 0: return "bossrush" if main.get("boss_rush") else "arcade"
	return "versus"

func _human(p: int) -> bool:
	var sl: Array = main.get("slots")
	return p < sl.size() and str(sl[p]["kind"]) == "human" and int(sl[p]["char"]) >= 0

func _physics_process(_delta: float) -> void:
	if theater:
		if _theater_back: return
		if main != null and not main.get("replaying") and main.get("state") != null:
			_theater_back = true
			GameConfig.args = PackedStringArray()
			ExtrasMenu.pending = "theater"
			get_tree().change_scene_to_file.call_deferred("res://view/menu.tscn")
		return
	if get_tree().paused or not _counting(): return
	var s: SimState = main.get("state")
	var nt: Variant = main.get("net")
	# (online the state object is swapped on every rollback: key the round on the match number instead)
	var key := "%d:%d" % [s.get_instance_id() if nt == null else -1 - int(nt.get("gen")), s.round_no]
	if key != _key:
		_key = key
		_new_round(s)
	if main.get("training"):
		_watch_training(s)
		return
	if main.get("net") != null:
		_online_tick(s)
		return
	var sl: Array = main.get("slots")
	if not Progress.p1_counts(str(sl[0]["kind"])) or int(sl[0]["char"]) < 0: return
	_watch_tick(s)
	if s.round_over >= 1 and not _decided and s.round_over < DECIDE_AT:
		_pc_at_end = s.fighters[0][D.F_PC] > 0
	if s.round_over >= DECIDE_AT and not _decided:
		_decided = true
		_fight_decided(s)
	if s.round_over >= SAVE_REPLAY_AT and not _replay_saved:
		_replay_saved = true
		_save_replay(s)
	if not _match_counted and _mode() == "versus" and main.call("match_point", s):
		_match_counted = true
		var humans := 0
		for p in s.fighters.size():
			if s.fighters[p][D.F_ACTIVE] == 1 and _human(p): humans += 1
		Progress.event("vs_match", {"humans": humans})

## Online: this machine's own (human) seat, -1 if none.
func _my_seat() -> int:
	var n: Node = main.get("net")
	var bots: Dictionary = n.get("bots")
	for x in n.get("my_seats"):
		if not bots.has(int(x)) or OS.get_environment("PW_ONLINE_BOTS") != "": return int(x)   # (tests: the --bot seat counts)
	return -1

func _online_tick(s: SimState) -> void:
	var me := _my_seat()
	if me < 0 or me >= s.fighters.size() or s.fighters[me][D.F_ACTIVE] == 0: return
	if s.round_over >= ONLINE_SETTLE and not _decided:
		_decided = true
		var w: int = s.winner
		var n := 0
		var humans := 0
		for p in s.fighters.size():
			if s.fighters[p][D.F_ACTIVE] == 1:
				n += 1
				if _human(p): humans += 1
		Progress.event("fight_end", {"fid": _fid(s, me), "won": w == me or (w >= 0 and Sim._ally(s, me, w)),
			"kos": s.stat_kos[me], "dmg": s.stat_dmg[me], "items": s.stat_items[me], "mode": "online", "fighters": n,
			"humans": humans, "teams": s.teams, "secs": s.fight_timer / 60.0, "party": s.party if Sim.party_on(s) else 0, "pts": Sim.party_points(s, me)})
		if s.fighters[me][D.F_START] == 2: Progress.event("perfect_start", {"fid": _fid(s, me)})
	if not _match_counted and s.round_over >= ONLINE_SETTLE and main.call("match_point", s):
		_match_counted = true
		var hm := 0
		for p in s.fighters.size():
			if s.fighters[p][D.F_ACTIVE] == 1 and _human(p): hm += 1
		Progress.event("vs_match", {"humans": hm})

func _process(delta: float) -> void:
	_update_toast(delta)

func _new_round(s: SimState) -> void:
	for p in 4:
		_prev_hp[p] = s.fighters[p][D.F_HP] if p < s.fighters.size() else 0
		_p1_hit[p] = -99999
	_perfect_seen = false
	_prev_pc = s.fighters[0][D.F_PC] if s.fighters.size() > 0 else 0
	_flawless = true
	_ally_ko = false
	_decided = s.round_over >= DECIDE_AT   # (a state that's already decided, e.g. back from a replay)
	_replay_saved = s.round_over >= SAVE_REPLAY_AT
	_match_counted = false
	_pc_at_end = false
	_prev_mines.clear()
	_prev_cargo.clear()
	_mine_blasts.clear()
	_prev_item = s.fighters[0][D.F_ITEM] if s.fighters.size() > 0 else -1
	_prev_buff = 0
	_prev_bufft = 0
	_prev_start = -1
	_p1_shots.clear()
	_item_blasts.clear()
	_food_near.clear()

func _exit_tree() -> void:
	_flush_album()   # (left mid-fight: what was found still counts)

func _flush_album() -> void:
	if _album.is_empty(): return
	Progress.album_record(_album)
	_album = {}

func _album_add(kind_name: String, k: String) -> void:
	if kind_name == "": return
	if not _album.has(kind_name): _album[kind_name] = {"found": 0, "used": 0, "kos": 0}
	_album[kind_name][k] = int(_album[kind_name][k]) + 1

## The album name for something of P1's in flight (or a whirlwind): what it came from.
func _shot_name(s: SimState, it: PackedInt32Array) -> String:
	var k: int = it[D.I_KIND]
	match k:
		Sim.IK_BULLET: return "shotgun" if it[D.I_USES] == 1 else "pistol"
		Sim.IK_ROCKET: return "cannon" if it[D.I_USES] == Sim.CANNON_SHOT else ("tank" if it[D.I_USES] == Sim.TANK_SHOT else "launcher")
		Sim.IK_BOLT: return "storm_blade" if Sim._holding(s, s.fighters[0], Sim.IK_STORMBLADE) else ""
		Sim.IK_GUST: return "gust_fan"
		Sim.IK_HOOK: return "grapple"
		Sim.IK_BOMB: return "bomb" if it[D.I_USES] == 0 else ""
	return Sim.item_name(k)

## Relic Album: P1 picking things up, using them, and (with _ko) KO'ing with them.
func _album_tick(s: SimState) -> void:
	var f0: PackedInt32Array = s.fighters[0]
	var hi: int = f0[D.F_ITEM]
	if hi >= 0 and hi != _prev_item and hi < s.items.size():
		var hk: int = s.items[hi][D.I_KIND]
		if not (hk == Sim.IK_BOOMERANG and hi == _last_boom): _album_add(Sim.item_name(hk), "found")
		if hk == Sim.IK_BOOMERANG: _last_boom = hi
	_prev_item = hi
	# charms are used the moment they're picked up
	var b: int = f0[D.F_BUFF]
	var full := {1: Sim.CHARM_TICKS, 2: Sim.CHARM_TICKS, 4: Sim.SKATE_TICKS, 5: Sim.SPRING_TICKS, 6: Sim.MAGNET_TICKS}
	if full.has(b) and f0[D.F_BUFFT] >= int(full[b]) - 2 and (b != _prev_buff or f0[D.F_BUFFT] > _prev_bufft):
		var cn: String = {1: "wind_charm", 2: "fury_charm", 4: "skateboard", 5: "spring_boots", 6: "magnet"}[b]
		_album_add(cn, "found")
		_album_add(cn, "used")
	_prev_buff = b
	_prev_bufft = f0[D.F_BUFFT]
	# food: something edible within reach last tick is gone and P1's life went up
	for fi in _food_near.keys():
		if fi >= s.items.size() or s.items[fi][D.I_STATE] == D.IS_NONE or s.items[fi][D.I_KIND] != Sim.IK_FOOD:
			if f0[D.F_HP] > int(_food_near[fi]):
				_album_add("food", "found")
				_album_add("food", "used")
	_food_near.clear()
	# a new item move: one use of what's in hand (grabs and the co-op attack aren't items)
	if f0[D.F_STATE] == D.S_ATTACK and f0[D.F_MOVE] >= Sim.ITEM_MOVE_BASE:
		var start: int = s.frame - f0[D.F_SFRAME]
		var mn: String = Sim._move_def(f0)["name"]
		if start != _prev_start and hi >= 0 and hi < s.items.size() and mn != "grab" and mn != "coop":
			_album_add(Sim.item_name(s.items[hi][D.I_KIND]), "used")
		_prev_start = start
	elif f0[D.F_STATE] != D.S_ATTACK:
		_prev_start = -1
	# P1's things in flight: when one is gone, it hit something or went off there
	for idx in _p1_shots.keys():
		var gone: bool = idx >= s.items.size() or s.items[idx][D.I_STATE] == D.IS_NONE or s.items[idx][D.I_OWNER] != 0
		if gone:
			var e: Array = _p1_shots[idx]
			_item_blasts.append([e[0], e[1], e[2], e[3], s.frame])
	while not _item_blasts.is_empty() and s.frame - int(_item_blasts[0][4]) > ITEM_KO_WINDOW: _item_blasts.pop_front()
	var fresh := {}
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_STATE] == D.IS_NONE: continue
		if it[D.I_KIND] == Sim.IK_FOOD and it[D.I_STATE] == D.IS_GROUND:
			var dx: int = it[D.I_X] - f0[D.F_X]
			var dz: int = it[D.I_Z] - f0[D.F_Z]
			if dx * dx + dz * dz < 1500 * 1500: _food_near[i] = f0[D.F_HP]
			continue
		if it[D.I_OWNER] != 0 or it[D.I_STATE] != D.IS_FLYING: continue
		var nm := _shot_name(s, it)
		if nm == "": continue
		if not _p1_shots.has(i) and it[D.I_KIND] in [Sim.IK_ROCKET] and nm != "launcher": _album_add(nm, "used")   # (a cannon / tank shell)
		fresh[i] = [nm, it[D.I_X], it[D.I_Y], it[D.I_Z]]
	_p1_shots = fresh

## What P1 KO'd foe p with, for the album ("" when it wasn't an item).
func _ko_item(s: SimState, f: PackedInt32Array) -> String:
	var f0: PackedInt32Array = s.fighters[0]
	if f0[D.F_ITEM] >= 0 and f0[D.F_ITEM] < s.items.size():
		var hk: int = s.items[f0[D.F_ITEM]][D.I_KIND]
		if hk == Sim.IK_TANK: return "tank"
		if f0[D.F_STATE] == D.S_ATTACK and f0[D.F_MOVE] >= Sim.ITEM_MOVE_BASE and not str(Sim._move_def(f0)["name"]) in ["toss", "grab", "coop"]:
			return Sim.item_name(hk)
	var best := ""
	var bd := ITEM_KO_R * ITEM_KO_R + 1
	for e in _item_blasts + _p1_shots.values().map(func(v): return [v[0], v[1], v[2], v[3], s.frame]):
		var dx: int = int(e[1]) - f[D.F_X]
		var dy: int = int(e[2]) - (f[D.F_Y] + 900)
		var dz: int = int(e[3]) - f[D.F_Z]
		var d2 := dx * dx + dy * dy + dz * dz
		if d2 < bd:
			bd = d2
			best = str(e[0])
	return best

## Training: a combo on the dummy just ended (main.gd's tr_live / tr_hits).
func _watch_training(s: SimState) -> void:
	if main.get("tutorial") != null: return
	var live: bool = main.get("tr_live")
	var sl: Array = main.get("slots")
	if _tr_live and not live and Progress.p1_counts(str(sl[0]["kind"])):
		Progress.event("training_combo", {"fid": _fid(s, 0), "hits": int(main.get("tr_hits"))})
	_tr_live = live

func _fid(s: SimState, p: int) -> String:
	var c: int = s.fighters[p][D.F_CHAR]
	return str(FighterDB.defs[c]["id"]) if c >= 0 and c < FighterDB.defs.size() else ""

func _watch_tick(s: SimState) -> void:
	_album_tick(s)
	var f0: PackedInt32Array = s.fighters[0]
	if f0[D.F_START] == Sim.START_PERFECT and not _perfect_seen:
		_perfect_seen = true
		Progress.event("perfect_start", {"fid": _fid(s, 0)})
	if f0[D.F_PC] > 0 and _prev_pc == 0: Progress.event("clobber_mode", {"fid": _fid(s, 0)})
	_prev_pc = f0[D.F_PC]
	# mines of P1's that went off since last tick
	for idx in _prev_mines.keys():
		var gone: bool = idx >= s.items.size() or s.items[idx][D.I_KIND] != Sim.IK_MINE or s.items[idx][D.I_STATE] == D.IS_NONE
		if gone:
			var mp: Array = _prev_mines[idx]
			_mine_blasts.append([mp[0], mp[1], mp[2], s.frame])
	while not _mine_blasts.is_empty() and s.frame - int(_mine_blasts[0][3]) > MINE_WINDOW: _mine_blasts.pop_front()
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		var hp: int = f[D.F_HP]
		if hp < _prev_hp[p]:
			if p == 0: _flawless = false
			elif f[D.F_LASTHITBY] == 0: _p1_hit[p] = s.frame
			if hp == 0 and _prev_hp[p] > 0:
				if p == 1 and Boss.is_idol(s): _ally_ko = true
				if p != 0 and not Sim._ally(s, 0, p): _ko(s, p, f)
		_prev_hp[p] = hp
	# remember P1's live mines and thrown cargo for next tick
	_prev_mines.clear()
	_prev_cargo.clear()
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_STATE] == D.IS_NONE or it[D.I_OWNER] != 0: continue
		var k: int = it[D.I_KIND]
		if k == Sim.IK_MINE and it[D.I_STATE] != D.IS_HELD: _prev_mines[i] = [it[D.I_X], it[D.I_Y], it[D.I_Z]]
		elif it[D.I_STATE] == D.IS_FLYING and (k == Sim.IK_CRATE or k == Sim.IK_BARREL or k == Sim.IK_BIGCRATE):
			_prev_cargo.append([it[D.I_X], it[D.I_Y], it[D.I_Z]])

## Foe p was just KO'd: how?
func _ko(s: SimState, p: int, f: PackedInt32Array) -> void:
	var by: int = f[D.F_LASTHITBY]
	var kind := ""
	if by == 0:
		var f0: PackedInt32Array = s.fighters[0]
		for c in _prev_cargo:
			if _near(c, f, CRATE_R): kind = "crate"
		for m in _mine_blasts:
			if _near(m, f, MINE_R): kind = "mine"
		if kind == "" and f0[D.F_STATE] == D.S_ATTACK and str(Sim._move_def(f0)["name"]).begins_with("fusion"): kind = "burst"
		var ik := "mine" if kind == "mine" else _ko_item(s, f)   # (Relic Album: KOs per item)
		if ik != "": _album_add(ik, "kos")
	elif by < 0 and s.frame - _p1_hit[p] <= HAZARD_ASSIST and not Boss.active(s) and not Mobs.active(s):
		kind = "hazard"
	if kind != "": Progress.event("ko", {"kind": kind, "fid": _fid(s, 0)})

## The CPU difficulty this fight's coins scale by (Progress.DIFF_COIN_MULT), or -1 where no prompt applies:
## Arcade / Boss Rush: the Arcade prompt (not the Remix, which has its own ramp); Survival and Versus with CPUs: the
## CPU rule. (Daily, Adventure and people-only fights pay as they are.)
func _diff(cpus: bool) -> int:
	match _mode():
		"arcade", "bossrush": return -1 if main.get("remix") else GameConfig.arcade_diff
		"survival": return GameConfig.rules_cpu
		"versus":
			if main.get("quick_fight"): return 0 if cpus else -1   # (QUICK FIGHT: Easy CPUs)
			return GameConfig.rules_cpu if cpus and not main.get("first_match") else -1
	return -1

func _near(pos: Array, f: PackedInt32Array, r: int) -> bool:
	var dx: int = int(pos[0]) - f[D.F_X]
	var dy: int = int(pos[1]) - (f[D.F_Y] + 900)
	var dz: int = int(pos[2]) - f[D.F_Z]
	return dx * dx + dy * dy + dz * dz <= r * r

func _fight_decided(s: SimState) -> void:
	var w: int = s.winner
	var won: bool = w == 0 or (w >= 0 and Sim._ally(s, 0, w))
	var boss := ""
	if Boss.is_idol(s): boss = "idol"
	elif Boss.active(s): boss = "colossus"
	elif Mobs.active(s): boss = "gauntlet"
	if boss != "" and w >= 0: won = true   # (every fighter is on the players' side against a boss or the Gauntlet)
	var n := 0
	var humans := 0
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 1:
			n += 1
			if _human(p): humans += 1
	var data := {"fid": _fid(s, 0), "won": won, "kos": s.stat_kos[0], "dmg": s.stat_dmg[0], "items": s.stat_items[0],
		"mode": _mode(), "fighters": n, "humans": humans, "teams": s.teams if boss == "" else 0,
		"secs": s.fight_timer / 60.0, "pc_win": won and _pc_at_end, "flawless": won and _flawless, "boss": boss,
		"party": s.party if Sim.party_on(s) else 0, "pts": Sim.party_points(s, 0)}
	var dv := _diff(humans < n)
	if dv >= 0: data["diff"] = dv
	Progress.event("fight_end", data)
	_flush_album()
	# the couch counts too: one shared save per household, so a guest's fight adds to the board, coins and that
	# fighter's record (wins, KOs, damage, items); the Clobber-Mode win / flawless checks stay P1's
	for g in range(1, s.fighters.size()):
		if s.fighters[g][D.F_ACTIVE] == 0 or not _human(g): continue
		var gwon: bool = w == g or (w >= 0 and Sim._ally(s, g, w)) or (boss != "" and w >= 0)
		Progress.event("fight_end", {"fid": _fid(s, g), "won": gwon, "kos": s.stat_kos[g], "dmg": s.stat_dmg[g],
			"items": s.stat_items[g], "mode": _mode(), "fighters": n, "humans": humans, "teams": s.teams if boss == "" else 0,
			"secs": s.fight_timer / 60.0, "pc_win": false, "flawless": false, "boss": boss, "guest": true, "diff": data.get("diff", 1),
			"party": data["party"], "pts": Sim.party_points(s, g)})
	if boss == "idol" and won and s.fighters.size() > 1 and s.fighters[1][D.F_ACTIVE] == 1 and not _ally_ko:
		Progress.event("idol_ally", {})

## After each round: the whole match so far (every round, or every fight of a run) is (re)written by the replay
## director as one replay (view/replay_director.gd save_now, ReplayStore.save_match).
func _save_replay(s: SimState) -> void:
	var rd: Variant = main.get("rp_dir")
	if rd != null: (rd as Node).call("save_now", s, _mode())

# ------------------------------------------------------------------ Theater

func _start_theater(path: String) -> void:
	theater = true
	# the replay director plays it (whole matches, round after round, with the Theater's controls)
	var rd: Variant = main.get("rp_dir")
	if rd == null or not (rd as Node).call("start_theater", path):
		_theater_back = true
		if Array(OS.get_cmdline_user_args()).any(func(a): return str(a).begins_with("--theater=")):
			# (from the command line, e.g. a video export's second copy: the menu would hand the same args straight
			# back to main, a scene change every frame forever. Give up instead.)
			get_tree().quit(1)
			return
		GameConfig.args = PackedStringArray()
		ExtrasMenu.pending = "theater"
		get_tree().change_scene_to_file.call_deferred("res://view/menu.tscn")

# ------------------------------------------------------------------ toasts

func _update_toast(delta: float) -> void:
	if _toast == null:
		if Progress.toasts.is_empty(): return
		if main != null and main.get("demo"):
			Progress.toasts.clear()
			return
		_show_toast(Progress.pop_toast())
		return
	_toast_t += delta
	var vw: float = get_viewport().get_visible_rect().size.x
	var w: float = _toast.size.x
	var shown := vw - w - 24.0
	var hidden := vw + 20.0
	var k: float
	if _toast_t < 0.3: k = ease(_toast_t / 0.3, 0.4)
	elif _toast_t < TOAST_SECS - 0.3: k = 1.0
	else: k = 1.0 - ease((_toast_t - (TOAST_SECS - 0.3)) / 0.3, 2.0)
	_toast.position.x = lerpf(hidden, shown, clampf(k, 0.0, 1.0))
	if _toast_t >= TOAST_SECS:
		_toast.queue_free()
		_toast = null

func _show_toast(d: Dictionary) -> void:
	if d.is_empty(): return
	if _toast_layer == null:
		_toast_layer = CanvasLayer.new()
		_toast_layer.layer = 12
		add_child(_toast_layer)
	_toast = ExtrasMenu.toast_panel(d)
	_toast.position = Vector2(get_viewport().get_visible_rect().size.x + 20.0, 132.0)   # (under the HUD's note and phase lines)
	_toast_layer.add_child(_toast)
	_toast_t = 0.0
	var sfx: Variant = main.get("sfx") if main != null else null
	if sfx != null: (sfx as Node).call("play", "stone", -6.0, 0.0)
