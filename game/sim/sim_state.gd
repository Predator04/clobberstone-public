## The complete, copyable state of one match at one tick.
## Everything that affects the future lives here and nowhere else, so rollback is
## "copy this object, later restore it". Only ints and packed int arrays.
class_name SimState
extends RefCounted

var frame: int
var rng: Array
var fighters: Array[PackedInt32Array]
var stones: Array[PackedInt32Array]
var items: Array[PackedInt32Array]
var stone_spawn_timer: int
var item_spawn_timer: int
var round_over: int     # 0 = fighting, >0 = ticks since round end
var winner: int
var chars: PackedInt32Array   # character per seat (-1 = empty)
var wins: PackedInt32Array
var round_no: int
var stage_phase: int    # Stage.PH_*
var stage_timer: int    # ticks spent in the current phase
var stage_id: int      # which stage (Stage.STAGES)
var fight_timer: int    # ticks since this fight started (time limit, then Sudden Death)
# Match rules (set at the start, the same on every peer): time limit in ticks (0 = none),
# item rate 0 off / 1 few / 2 normal / 3 many, stage hazards 1 on / 0 off.
var time_limit: int
var item_rate: int
var hazards: int
var countdown: int      # 3-2-1 before GO, in ticks (Sim.COUNT_GO; 0 = none): fighters can move but not attack. Off by default (tests); the game turns it on
var start_t: int        # ticks of this round's countdown gone by
var start_shift: int    # online: the input delay, so a press on the GO the player sees still counts (same on every peer)
var boss: PackedInt32Array   # Boss record (empty: no boss this match)
var mobs: PackedInt32Array   # Mobs records (empty: no gauntlet this match)
var mob_wave: int
var mob_left: int
var mob_timer: int
var item_mask: int     # item switch: which item groups appear (Sim.ITEM_GROUPS bits; 63 = Sim.ITEM_MASK_ALL)
var extra_items: int    # shop-only / mixed item kinds allowed this match (Sim.GATED_ITEMS bits, Sim.set_extra_items)
var training: int       # 1: training mode (nobody is KO'd, life refills in neutral, no round end)
var teams: int          # 0 every fighter for themselves, 1 two teams: seats 1 & 3 against 2 & 4
# This fight's tallies per seat (shown on the results panel): damage dealt, KOs scored, items picked up.
var stat_dmg: PackedInt32Array
var stat_kos: PackedInt32Array
var stat_items: PackedInt32Array
# Stage contraptions with a memory (Sunscorch Ruins' slot-machine wall): [state, timer, reel 1, reel 2, reel 3, who spun it]
var gimmick: PackedInt32Array
var mutators: int       # party mutators (Sim.MUT_* bits, Sim.set_mutators); 0 = a normal fight
var ghosts: int         # 1: knocked-out fighters come back as bomb-dropping ghosts (Sim.set_ghosts; free-for-all only)
var respawn: int        # 1: timed KO race: knocked-out fighters respawn, most KOs at the time limit wins (Sim.set_respawn)
var falls: PackedInt32Array   # times each seat was knocked out this round (the KO race's tie-break)
var team_pairs: int     # teams: 0 seats 1 & 3 against 2 & 4, 1 seats 1 & 2 against 3 & 4 (co-op Arcade, Sim.set_team_pairs)
var remix: int          # 1: Arcade Remix: the Gauntlet has more soldiers, the Sun Idol a third phase (Sim.set_remix)
var party: int          # Versus party mode on top of the KO race (Sim.PARTY_*, Sim.set_party): 0 none, 1 Stone Keeper, 2 King of the Hill, 3 Bomb Tag
var pts: PackedInt32Array   # party mode points per seat this round, in 1/60ths (Sim.party_points)
var pst: PackedInt32Array   # party mode state (Sim.PST_*): the hill's spot and timer / the bomb's holder, fuse, pass cooldown, blasts
# Interactive stage objects (switches, breakable bridges, launch pads, zip lines): D.O_SIZE ints each, matched by index
# to the current phase layout's "objs" list (Sim._place_objs). Empty on every stage without any.
var objs: PackedInt32Array

## A fresh state (the defaults). clone() makes its copies with _bare set, skipping all of this (it sets every
## field itself): building a SimState is a large part of a clone's cost, and rollback clones every tick.
static var _bare := false

func _init() -> void:
	if _bare: return
	rng = [0x9E3779B9]
	winner = -1
	wins = PackedInt32Array([0, 0, 0, 0])
	time_limit = 180 * 60
	item_rate = 2
	hazards = 1
	item_mask = 63
	stat_dmg = PackedInt32Array([0, 0, 0, 0])
	stat_kos = PackedInt32Array([0, 0, 0, 0])
	stat_items = PackedInt32Array([0, 0, 0, 0])
	gimmick = PackedInt32Array([0, 0, 0, 0, 0, -1])
	falls = PackedInt32Array([0, 0, 0, 0])
	pts = PackedInt32Array([0, 0, 0, 0])
	pst = PackedInt32Array([0, 0, 0, 0])

## into: an old SimState nobody needs any more (a snapshot pool's), written over instead of building a new
## one; every field is set below, so nothing of its old contents survives.
func clone(into: SimState = null) -> SimState:
	var s := into
	if s == null:
		_bare = true
		s = SimState.new()
		_bare = false
	s.frame = frame
	s.rng = [rng[0]]
	s.fighters = fighters.duplicate(true)   # (a deep copy duplicates each packed record too)
	s.stones = stones.duplicate(true)
	s.items = items.duplicate(true)
	s.stone_spawn_timer = stone_spawn_timer
	s.item_spawn_timer = item_spawn_timer
	s.round_over = round_over
	s.winner = winner
	s.chars = chars.duplicate()
	s.wins = wins.duplicate()
	s.round_no = round_no
	s.stage_phase = stage_phase
	s.stage_timer = stage_timer
	s.fight_timer = fight_timer
	s.stage_id = stage_id
	s.time_limit = time_limit
	s.item_rate = item_rate
	s.hazards = hazards
	s.countdown = countdown
	s.start_t = start_t
	s.start_shift = start_shift
	s.teams = teams
	s.training = training
	s.item_mask = item_mask
	s.extra_items = extra_items
	s.boss = boss.duplicate()
	s.mobs = mobs.duplicate()
	s.mob_wave = mob_wave
	s.mob_left = mob_left
	s.mob_timer = mob_timer
	s.stat_dmg = stat_dmg.duplicate()
	s.stat_kos = stat_kos.duplicate()
	s.stat_items = stat_items.duplicate()
	s.gimmick = gimmick.duplicate()
	s.mutators = mutators
	s.ghosts = ghosts
	s.respawn = respawn
	s.falls = falls.duplicate()
	s.team_pairs = team_pairs
	s.remix = remix
	s.party = party
	s.pts = pts.duplicate()
	s.pst = pst.duplicate()
	s.objs = objs.duplicate()
	return s

## Cheap rolling checksum used to detect desyncs between peers.
## (FNV-1a style over 32-bit words, mixed inline: the same value as folding _mix over every field in this order.)
func checksum() -> int:
	const M := 0xFFFFFFFF
	const P := 16777619
	var h := 2166136261
	for v: int in [frame, rng[0], round_no, stage_phase, stage_timer, fight_timer, stage_id, time_limit, item_rate, hazards,
			countdown, start_t, start_shift, teams, training, item_mask, extra_items, round_over, winner, item_spawn_timer,
			stone_spawn_timer]:
		h = ((h ^ (v & M)) * P) & M
	for v: int in chars: h = ((h ^ (v & M)) * P) & M
	for v: int in boss: h = ((h ^ (v & M)) * P) & M
	for v: int in mobs: h = ((h ^ (v & M)) * P) & M
	for v: int in [mob_wave, mob_left, mob_timer]: h = ((h ^ (v & M)) * P) & M
	for v: int in wins: h = ((h ^ (v & M)) * P) & M
	for v: int in stat_dmg: h = ((h ^ (v & M)) * P) & M
	for v: int in stat_kos: h = ((h ^ (v & M)) * P) & M
	for v: int in stat_items: h = ((h ^ (v & M)) * P) & M
	for v: int in gimmick: h = ((h ^ (v & M)) * P) & M
	for v: int in [mutators, ghosts, respawn]: h = ((h ^ (v & M)) * P) & M
	for v: int in falls: h = ((h ^ (v & M)) * P) & M
	for v: int in [team_pairs, remix, party]: h = ((h ^ (v & M)) * P) & M
	for v: int in pts: h = ((h ^ (v & M)) * P) & M
	for v: int in pst: h = ((h ^ (v & M)) * P) & M
	for f: PackedInt32Array in fighters:
		for v: int in f: h = ((h ^ (v & M)) * P) & M
	for g: PackedInt32Array in stones:
		for v: int in g: h = ((h ^ (v & M)) * P) & M
	for i: PackedInt32Array in items:
		for v: int in i: h = ((h ^ (v & M)) * P) & M
	# last, and nothing when empty: stages without objects keep their old checksums
	for v: int in objs: h = ((h ^ (v & M)) * P) & M
	return h

static func _mix(h: int, v: int) -> int:
	h ^= v & 0xFFFFFFFF
	h = (h * 16777619) & 0xFFFFFFFF
	return h
