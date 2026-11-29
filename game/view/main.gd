## Game shell: builds the arena, runs the sim at 60 Hz, renders it, draws the HUD.
## In online play the NetSession supplies the confirmed/predicted inputs instead of LocalInput.
extends Node3D

const ROUND_END_HOLD := 240
## Versus (local and online): a match is first to this many round wins. The sim just keeps playing rounds;
## the view holds on the deciding round's last frame (see match_point) and offers Rematch / Change fighters /
## Change stage / Title. Arcade, Survival, Training and the boss / gauntlet fights don't use it.
const MATCH_WINS := GameConfig.MATCH_WINS   # (2: the menus and the HUD read it from GameConfig)
var match_buttons: Array = []    # the after-match menu's buttons (in the HUD's results panel), [] when not built
var match_menu_at := -1.0        # t when the decided match's menu first opened (-1: no decided match on screen)

var state: SimState
var slots := [   # who plays each seat
	{"char": 0, "kind": "human"},
	{"char": 1, "kind": "human"},
	{"char": 0, "kind": "cpu"},
	{"char": 1, "kind": "cpu"},
]
var bots := {}
var fighter_views: Array = []   # FighterView (stand-in) or ModelFighterView
var item_nodes: Array[MeshInstance3D] = []
var stone_nodes: Array[MeshInstance3D] = []
var two_rings: Array[MeshInstance3D] = []   # under a fighter one stone short of Clobber Mode (_draw_two_rings)
var stone_marks: Array[Sprite3D] = []   # COLOUR ASSIST: each free stone's symbol floating over it (AssistMarks)
var two_marks: Array = []               # COLOUR ASSIST: per fighter, the missing stone's symbol circling its 2-stones ring
var hit_debug: Array[MeshInstance3D] = []
var show_hitboxes := false
var camera: Camera3D
var cam_target := Vector3.ZERO
var cam_dist := 16.0
var cam_dist_debug := 0.0   # --cam-dist=N: hold the camera this far back (for overview screenshots)
var hud: Hud
var boss_view: Node3D = null   # BossView or IdolView
var idol_test := false        # --idol: the Sun Idol straight away
var prev_hand_state := [-1, -1]
var prev_gaze := 0
var prev_sunfall := 0             # Boss.sunfall_state last frame (the Remix Idol's third phase)
var prev_ko := [false, false, false, false]   # KO race: who was out last frame (a puff when they drop back in)
var slowmo_round := -1
var ff_on := false   # fast-forwarding a CPU-only finish (StoneArrows.cpu_only_left)
var slowmo_until := 0
const SLOWMO_MS := 900       # real milliseconds of slow motion after the deciding blow
const SLOWMO_SCALE := 0.3
var idol_gaze_test := false
var idol_sunfall_test := false   # --idol-sunfall (debug screenshots): the Sunfall warning is held on (see _process)
var mobs_view: MobsView = null
var gauntlet_test := false   # --gauntlet: straight to the Clockwork Gauntlet
const GAUNTLET_STAGE_ID := 1  # fought in the Gearworks Foundry (its hazards off)
# Arcade run (7 fights): 1 Clocktower Square (the gentlest stage, also the tutorial's), [door choice] 2 the road you
# picked, 3 the Gauntlet, 4 Skyhook Dock, 5 the Brass Colossus, 6 Gearworks Foundry, 7 the Sun Idol. (Free-for-alls are
# ARCADE_FFA; the bosses and the gauntlet are spread out between them instead of coming in a block.)
const GAUNTLET_ARCADE := 3    # the Clockwork Gauntlet (P1 + ally)
const BOSS_ARCADE := 5       # the Brass Colossus
const FINAL_ARCADE := 7      # the Sun Idol, the last fight
const ROUTE_ARCADE := 2      # the fight you pick a road for (the door choice opens after stage 1)
const ARCADE_FFA := [1, 2, 4, 6]   # the free-for-all fights, in arcade_route order
const IDOL_STAGE_ID := 5     # fought in Sunscorch Ruins (its hazards off)
var prev_boss_state := -1
var mob_was_down := [false, false, false, false, false, false, false, false]
var boss_test := false   # --boss: a boss fight straight away (P1 + P2 against the Brass Colossus)
const BOSS_STAGE_ID := 2  # the boss is fought in Clocktower Square (its hazards off)
var t := 0.0
var net: Node = null          # NetSession when playing online
var demo := false
var shot_frames: Array = []   # --shot=<dir> --shot-at=120,300,... capture frames for review
var rail_lever_at: Array = []  # --rail-lever-at=F,... (or --lever-at=): (--demo screenshots) the stage's lever (object 0: Rail Runner's, Hollowmoor Manor's) is thrown at those frames
var cellar_at: Array = []      # --manor-cellar-at=F,...: (--demo screenshots) P2 is dropped into Hollowmoor Manor's open cellar at those frames
var zip_at: Array = []         # --canopy-zip-at=F,...: (--demo screenshots) P2 is put on Canopy Village's zip line near its top at those frames
var snap_at: Array = []        # --canopy-snap-at=F,...: (--demo screenshots) P2 is put on Canopy Village's south bridge and it snaps
var scrap_crane_at: Array = [] # --scrap-crane-at=F,...: (--demo screenshots) P1 takes Scrapjaw Yard's crane (as if they hit the booth)
var scrap_grab_at: Array = []  # --scrap-grab-at=F,...: (--demo screenshots) P2 stands still in the yard's middle and the magnet grabs them a tick later (P1 at the controls)
var scrap_belt_at: Array = []  # --scrap-belt-at=F,...: (--demo screenshots) P2 is put standing on Scrapjaw Yard's conveyor
var aqua_burst_at: Array = []  # --aqua-burst-at=F,...: (--demo screenshots) Tidewater Aquarium's far tank bursts (P1's), P2 beside it
var aqua_geyser_at: Array = [] # --aqua-geyser-at=F,...: (--demo screenshots) P2 on the west geyser 3 ticks before it spouts
var aqua_clam_at: Array = []   # --aqua-clam-at=F,...: (--demo screenshots) the clam open (its pearl lit), P2 in its mouth
var aqua_snap_at: Array = []   # --aqua-snap-at=F,...: (--demo screenshots) P2 in the clam's mouth 3 ticks before it snaps
## (--demo screenshots of the old stages' upgrade) --upg-<what>-at=F,...: "roof" P2 onto the galleon's cabin roof and P1
## throws the helm; "island" straight to Castaway Island; "dig" P1 digs the X; "net" P2 into the cargo net's path and P1
## swings the winch; "zip" P2 onto the dock's zip line near its top; (2026-11-28) "ladle" P2 in the Foundry's channel and
## P1 pulls the ladle's lever; "bell" P2 near the Square's bell, P3 on the plinth, P1 rings it; "cart" P2 on the Depot's
## track and P1 sends the cart; "idol" P2 in the Ruins' lane and P1 hits the idol; "cannon" P2 out on Frostpeak's ice
## and P1 takes the snowball cannon; "bumper" P2 and P3 run into the Arcade's bumpers.
var upg_at := {}
var shot_dir := ""
var stage_time_skip := 0
var gear_test := 0
var pause_menu: CanvasLayer = null
var photo: PhotoMode = null      # PHOTO MODE while it's open (view/photo_mode.gd: pause menu, or G / R3 in the Theater)
var _photo_focus := 0             # the pause menu button that opened it (the focus goes back there)
var stage_choice := 0          # --stage=N (Stage.STAGES), -1 = random
var built_stage := -1
## Arcade: a ladder of 4-player fights against 3 CPUs that get tougher each stage. Lose and you
## continue on the same stage; win the last one and it's cleared.
const ARCADE_STAGES := 4
# CPU level per fight (index = arcade stage - 1). The free-for-alls (stages 1, 2, 4, 6) are your opponents and ramp
# 0.3, 0.45, 0.6, 0.7 (was 0.65, 0.8: stage 6 was the wall). Stages 3, 5 and 7 (the Gauntlet, the Colossus, the Sun Idol) are co-op: there the CPU is
# your ally, which is why those values are higher. The Arcade difficulty (GameConfig.arcade_diff, asked when Arcade
# is picked) shifts the foes' levels and the ally's the other way: see _apply_arcade_levels.
const ARCADE_LEVELS := [0.3, 0.45, 0.8, 0.6, 0.85, 0.7, 0.88]
const ARCADE_DIFF_SHIFT := [-0.15, 0.0, 0.1]   # Easy / Normal / Hard
# In a one-against-three free-for-all the CPUs' level hardly moves a fair player's odds (they wear each other down as
# much as you: ~25% a fight at foe level 0.3 and at 0.8, tests/ffa_rate_probe.gd), so the free-for-alls also ramp how
# much the CPUs gang up on the people (CpuBot.shy_of, percent: a person counts as that much farther off when a CPU
# picks whom to chase). Index = arcade stage - 1 (0: the co-op fights). Normal: a fair stand-in wins ~62 / 49 / 41 / 31% (was ~23-27% at every one).
const ARCADE_SHY := [300, 200, 0, 190, 0, 170, 0]
const ARCADE_DIFF_SHY := [50, 0, -50]   # Easy / Normal / Hard (added; never below 100, an even pick)
# Arcade route (the stage of each free-for-all, ARCADE_FFA): Clocktower Square, your pick of the roads (like the
# original's doors), Skyhook Dock, the Foundry.
var arcade_route := [2, 4, 0, 1]
## Arcade Remix (opened by the first Arcade clear: REMIX on the difficulty prompt, --remix): the Colossus comes third
## and the Gauntlet fifth (bigger waves, Mobs.WAVES_REMIX), the fixed stages run the other way round (REMIX_ROUTE:
## Foundry, your road, Skyhook, Clocktower), the CPUs are sharper (REMIX_LEVELS; the prompt's difficulty doesn't
## apply), some free-for-alls carry a mutator (REMIX_MUTATORS), the Colossus goes into Overdrive (Boss.overdrive: echo
## stomps, three-boulder barrages) and the Sun Idol has a third phase (Boss Sunfall).
var remix := false
const REMIX_ROUTE := [1, 4, 0, 2]
const REMIX_LEVELS := [0.5, 0.62, 0.85, 0.78, 0.88, 0.9, 0.9]
const REMIX_MUTATORS := {2: Sim.MUT_TURBO, 4: Sim.MUT_LOW_GRAVITY, 6: Sim.MUT_BOMBS_ONLY}
## Co-op Arcade: a second person plays the whole run as P2 (picked on the select screen: --coop --p2=N, or Start /
## Numpad Enter during the run). They take the CPU ally's seat in the Gauntlet and the boss fights, and in the
## free-for-alls P1 and P2 team up against two CPUs (Sim.set_team_pairs). Continues are shared.
var arcade_coop := false
const COOP_FOE_BONUS := 0.05   # the free-for-all CPUs are this much sharper against two people
var boss_only := false         # Boss Rush: the Colossus, then straight to the Idol
const ROUTE_CHOICES := [[4, "Stormbreak Galleon", "Big waves sweep the deck; then the ship breaks up on an island"], [3, "Rivetworks Depot", "Conveyor belts and a crane dropping crates"], [5, "Sunscorch Ruins", "A rolling boulder down the avenues, and spike traps"], [6, "Frostpeak Observatory", "Sheet ice underfoot and falling icicles"], [7, "Clawtrap Arcade", "Rising and sinking blocks, and a giant claw sweeping the floor"], [8, "Rail Runner", "A speeding train: low bridges sweep the roofs, and a lever switches the track"], [9, "Hollowmoor Manor", "A haunted hall: falling chandeliers, trapdoors to the cellar, and revolving bookcases"], [10, "Canopy Village", "Treetop decks: rope bridges that snap, a zip line, mushrooms, and falling coconuts"], [11, "Scrapjaw Yard", "A junkyard: a magnet crane you can take over, a crusher, and a conveyor belt"], [12, "Tidewater Aquarium", "An undersea hall: a flood valve, bursting fish tanks, geysers, a snapping clam"]]
const ROUTE_COLS := 5   # route cards a row (ten: two rows of five)
const ROUTE_CARD := Vector2(344, 330)   # (five a row: 5 x 344 + 4 x 30 = 1840 of the 1920; tall enough for three lines of description)
var choosing_route := false
var route_layer: CanvasLayer = null
var route_pick := 0
var route_buttons: Array = []
var route_stick_latch := {}    # stick axis -> pushed past the step threshold and not yet back near the centre (_route_input)
var arcade_stage := 0          # 0 = not in arcade
var arcade_continues := 0
var arcade_clear_at := -1.0
var arcade_score := 0           # the Arcade's running score (shown on the HUD and at the end)
const SCORE_PER_DMG := 10
const SCORE_PER_KO := 1000
const SCORE_WIN := 5000
const SCORE_PER_SEC := 50         # for each second under two minutes in a won fight
const SCORE_PER_PT := 100         # the Daily Brawl's party-mode fights: each point P1 scores (Progress.daily_party)
var arcade_dmg := 0            # P1's damage dealt / KOs / time across the whole run (for the ending)
var arcade_kos := 0
var arcade_time := 0
var ending_layer: CanvasLayer = null
var ending_t := 0.0
var ending_roll: VBoxContainer = null
var ending_thanked := false
var training := false          # Training: P1 against a dummy in seat 2, nobody KO'd
var dummy_mode := 0
const DUMMY_MODES := ["Stand", "Jump", "Walk", "Fight back"]
var tr_prev_hp := 0
var tr_live := false
var tr_hits := 0
var tr_dmg := 0
var tr_last := ""
var tr_best := 0
var lab: TrainingLab = null    # Training's tools (view/training_lab.gd): dummy settings, record & playback, info, trials
var lab_ui: CanvasLayer = null # their overlay (the info read-out and the trial checklist), our own layer over the HUD
var lab_panels: Array[PanelContainer] = []   # the overlay's two panels: info (left), trial checklist (right)
var lab_texts: Array[Label] = []
var _p1_raw := 0               # P1's pad / keys this tick (Training: they may drive the dummy instead)
var tutorial: Node = null      # HOW TO PLAY (--tutorial): the guided lesson on top of Training (view/tutorial.gd)
const TUTORIAL_STAGE := 2      # Clocktower Square (hazards off): crates near the start, no phase changes
## FIGHT YOUR FIRST MATCH (offered at the end of HOW TO PLAY, --first-match): P1 against one Easy CPU in Clocktower
## Square, FIRST_MATCH_TIME a round, the perfect-start countdown on; afterwards a card says how it went and what to try
## next. The player's saved rules (time, CPU level) aren't touched.
var first_match := false
const FIRST_MATCH_TIME := 90
const FIRST_MATCH_STAGE := 2
## QUICK FIGHT (main menu, --quick): P1 against three Easy CPUs on a random stage, one round of the PARTY rules
## (QUICK_TIME KO race with respawns, lots of items, hazards on, ghosts, no mutators). The player's saved Versus
## rules aren't touched. --first-hint: the first fight on this machine shows a small controls card for HINT_SECONDS.
var quick_fight := false
const QUICK_TIME := 180
const QUICK_ITEMS := 3        # Many
const QUICK_CPU_LEVEL := 0.2  # (GameConfig.CPU_LEVELS Easy)
const QUICK_SHY := 300        # CpuBot.shy_of on P1 (Arcade's first fight): three CPUs don't all pile onto a new player
var quick_hint := false
var hint_layer: CanvasLayer = null
var intro: IntroCards = null   # first-time cards: party modes, Adventure, Training, photo mode (view/intro_cards.gd)
var hint_label: RichTextLabel = null
var hint_t := -1.0
const HINT_SECONDS := 20.0
var match_over_test := false   # --match-over-test: debug, open on a decided match (after-match menu screenshots)
var round_end_test := false    # --round-end-test: debug, open as a round ends on P1's knockout (K.O.!, then the winner)
var cutin_test := false        # --cutin-test (with --training): debug, P1 gets the stones a second in (the Clobber Mode cut-in)
var survival := false         # Survival: fight on until you lose; life carries over (a little comes back)
var survival_wins := 0
var survival_hp := 0
var survival_over_at := -1.0
var survival_new_best := false
const SURVIVAL_REFILL := 250
var sd_hp := -1               # P1's life the moment this fight's Sudden Death began (the sim drops everyone to 1 then):
                              # carried on instead of that 1 when P1 wins it (Survival / Daily / Adventure); -1 none
var overlay_closed_ms := -100000   # msec: an overlay (continue / route / map) just closed (no drop-in right after, _join_device)
var daily := {}               # --daily: today's Daily Brawl (Progress.daily_plan), run on the Survival machinery: 3 fights
var adventure: Adventure = null   # --adventure [--adventure-seed=N]: the run (view/adventure.gd); its map between fights:
var adv_map: AdventureMap = null  # view/adventure_map.gd. Fights are set up from adventure.fight_*/apply_* in _new_round.
var adv_ko_ticks := 0             # ticks P1 has been down in an Adventure free-for-all (ends the fight early, _adv_check_ko)
var no_hud := false            # --no-hud: hide the HUD and name tags (clean screenshots)
var ending_test_run := false
var boss_rush := false         # the Arcade started at the bosses (Boss Rush): no Arcade records
var ending_test := false       # --ending-test: open the Arcade ending straight away (debug)
var ending_skip := 0.0         # --ending-at=SECONDS: start the ending that far in (debug)
var power_test := false
var two_test := false      # --two-stones-test: P1 starts on one stone with a second at their feet (the 2-stone callout)
var fight_time_skip := 0

var mat_cache := {}
var stage_node: Node = null
var platforms_node: StagePlatforms = null
var tags: Array[Label3D] = []   # overhead 1P / COM / KO markers
var use_rings: Array = []         # per seat: the glowing ring under whatever Action would use (human players)
var fx: Fx
var sfx: Sfx
var party_view: PartyView = null   # a party mode's ring / bomb (view/party_view.gd)
var party_arg := 0                 # --party=N given on the command line (a --demo run plays it too)
var prev_stones := PackedInt32Array([0, 0, 0, 0])
var prev_item := PackedInt32Array([-1, -1, -1, -1])
var prev_move := PackedInt32Array([-1, -1, -1, -1])
var seen_bullets := {}
var last_round_call := -1
var voice_once := {}      # once-per-round voice cues, keyed "round:what"
var aqua_seen := {}       # Tidewater Aquarium: each tank's hits left as last heard (a crack sound when it drops)
var round_start := {}     # round_no -> first sim frame seen in that round
var prev_alive := 0
var prev_phase := -1
var prev_lift_up := false
var prev_stone_state := PackedInt32Array([0, 0, 0])
var stone_holder := PackedInt32Array([-1, -1, -1])     # who last held each stone
var stone_freed_at := PackedInt32Array([0, 0, 0])      # frame it was knocked loose
var last_steal_call := -100000
var last_weapon_call := -100000
var prev_hp := PackedInt32Array([0, 0, 0, 0])
var prev_st := PackedInt32Array([0, 0, 0, 0])
## Combo counter (versus): hits a fighter takes without getting back to neutral in between; from the 2nd hit a
## "3 HITS" pops up beside them in the attacker's colour (_combo_pop, faded in _update_combos).
var combo_hits := PackedInt32Array([0, 0, 0, 0])
var combo_live := [false, false, false, false]
var combo_labels: Array = [null, null, null, null]
var combo_t := PackedFloat32Array([-9.0, -9.0, -9.0, -9.0])
var seen_boom := {}
var prev_frozen := PackedInt32Array([0, 0, 0, 0])   # freeze ticks left last frame (ice block fx)
var ice_nodes: Array[MeshInstance3D] = []
var prev_shield := PackedInt32Array([-1, -1, -1, -1])   # uses left on each fighter's held shield (-1 none)
var fx_round := -1
var prev_item_hp := PackedInt32Array()     # per item slot: hits left on cargo
var prev_item_kind := PackedInt32Array()   # per item slot: kind while alive, -1 when empty (to spot chests bursting)
var seen_rockets := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # so Esc still works while paused; the sim checks paused itself
	FighterDB.ensure_loaded()
	ItemModels.warm()   # (load and line up the item models now, not mid-fight when the first chest bursts)
	PropModels.warm()   # (and the cargo, chest, cannon and tank models)
	# (and the hand-built weapons' materials: the first one built mid-fight cost 16-20 ms, a dropped frame)
	var w0 := Time.get_ticks_usec()
	for gk in [Sim.IK_HAMMER, Sim.IK_SHOTGUN, Sim.IK_BOOMERANG, Sim.IK_FIREBOTTLE, Sim.IK_LAUNCHER, Sim.IK_SPEAR, Sim.IK_UMBRELLA, Sim.IK_SHIELD, Sim.IK_ROCKET, Sim.IK_FIRE, Sim.IK_SHACKLES, Sim.IK_SKATEBOARD]:
		var g0 := Time.get_ticks_usec()
		_gear_node(gk).free()
		if "--perf-log" in OS.get_cmdline_user_args(): print("[warm] %s prop %.1f ms" % [Sim.item_name(gk), (Time.get_ticks_usec() - g0) / 1000.0])
	if "--perf-log" in OS.get_cmdline_user_args(): print("[warm] hand-built weapons %.1f ms" % ((Time.get_ticks_usec() - w0) / 1000.0))
	GameConfig.load_settings()   # first, so --time= / --items= / --teams= below override the saved rules (Sfx loading them later would undo that)
	var args := OS.get_cmdline_user_args() + GameConfig.args
	demo = "--demo" in args
	slots[0]["name"] = GameConfig.player_name   # (online, the net session hands out everyone's names)
	for a in args:
		if a.begins_with("--p1="): slots[0]["char"] = int(a.substr(5))
		if a.begins_with("--p2="): slots[1]["char"] = int(a.substr(5))
		# players 3 and 4 joined on the select screen (their pads): those seats are people, not CPUs
		if a.begins_with("--p3="): slots[2] = {"char": int(a.substr(5)), "kind": "human"}
		if a.begins_with("--p4="): slots[3] = {"char": int(a.substr(5)), "kind": "human"}
	for a in args:
		if a.begins_with("--seats="):
			for p in range(int(a.substr(8)), 4): slots[p]["char"] = -1
	if "--solo" in args:
		slots[1]["kind"] = "cpu"
	if "--training" in args:
		training = true
		slots[1]["kind"] = "dummy"
		slots[2]["char"] = -1
		slots[3]["char"] = -1
	if "--tutorial" in args:   # HOW TO PLAY: Training (a dummy that stands still) with the lesson's prompts on top
		training = true
		dummy_mode = 0
		slots[1]["kind"] = "dummy"
		slots[2]["char"] = -1
		slots[3]["char"] = -1
		if not " ".join(args).contains("--p1="): slots[0]["char"] = clampi(GameConfig.last_p1, 0, FighterDB.defs.size() - 1)
		if not " ".join(args).contains("--p2="): slots[1]["char"] = _other_fighter(int(slots[0]["char"]), 0)
		stage_choice = TUTORIAL_STAGE   # (--stage= below still wins)
		tutorial = load("res://view/tutorial.gd").new()
		tutorial.name = "Tutorial"
		tutorial.set("main", self)
		add_child(tutorial)
	if "--first-match" in args:   # (the menu passes --solo --seats=2 --stage=2 with it)
		first_match = true
		stage_choice = FIRST_MATCH_STAGE
	if "--quick" in args:   # QUICK FIGHT: the menu passes --p1=N --solo --stage=-1 with it; every other seat is a CPU
		quick_fight = true
		for p in range(1, 4): slots[p]["kind"] = "cpu"
		quick_hint = "--first-hint" in args
	if "--survival" in args:
		survival = true
		for p in range(1, 4): slots[p]["kind"] = "cpu"
	if "--arcade" in args:
		arcade_stage = 1
		slots[1]["kind"] = "cpu"
		if "--remix" in args:
			remix = true
			arcade_route = REMIX_ROUTE.duplicate()
		if "--coop" in args:   # (the menu passes --p2=N with it: P2's pick)
			arcade_coop = true
			slots[1]["kind"] = "human"
	if "--daily" in args:   # the Daily Brawl: Survival's machinery with today's fighter, stages and line-ups (view/progress.gd)
		var dday := ""   # (--daily-date=YYYY-MM-DD: that day's run; tests/daily_probe.gd)
		for a in args:
			if a.begins_with("--daily-date="): dday = a.substr(13)
			if a.begins_with("--daily-fight="): survival_wins = clampi(int(a.substr(14)) - 1, 0, Progress.DAILY_FIGHTS - 1)   # (tests: start at fight N)
		daily = Progress.daily_plan(dday)
		survival = true
		slots[0]["char"] = int(FighterDB.by_id.get(daily["fid"], 0))
		for p in range(1, 4): slots[p]["kind"] = "cpu"
	if "--adventure" in args:   # ADVENTURE: the seeded journey (view/adventure.gd); the map opens instead of a fight
		var adv_seed := 0
		for a in args:
			if a.begins_with("--adventure-seed="): adv_seed = int(a.substr(17))
		adventure = Adventure.new(adv_seed, clampi(int(slots[0]["char"]), 0, FighterDB.defs.size() - 1))
		for p in range(1, 4): slots[p]["kind"] = "cpu"
		if "--coop" in args:   # co-op Adventure (the menu passes --p2=N with it: P2's pick): see _adv_coop_chars
			adv_coop = true
			slots[1]["kind"] = "human"
	for a in args:
		if a.begins_with("--shot="): shot_dir = a.substr(7)
		if a.begins_with("--shot-at="):
			for n in a.substr(10).split(","): shot_frames.append(int(n))
		if a.begins_with("--rail-lever-at="):   # (screenshots: --demo only; the stage throws Rail Runner's lever at these frames)
			for n in a.substr(16).split(","): rail_lever_at.append(int(n))
		if a.begins_with("--lever-at="):   # (the same, any stage whose object 0 is a lever)
			for n in a.substr(11).split(","): rail_lever_at.append(int(n))
		if a.begins_with("--manor-cellar-at="):   # (screenshots: --demo only)
			for n in a.substr(18).split(","): cellar_at.append(int(n))
		if a.begins_with("--canopy-zip-at="):   # (screenshots: --demo only)
			for n in a.substr(16).split(","): zip_at.append(int(n))
		if a.begins_with("--canopy-snap-at="):   # (screenshots: --demo only)
			for n in a.substr(17).split(","): snap_at.append(int(n))
		if a.begins_with("--scrap-crane-at="):   # (screenshots: --demo only)
			for n in a.substr(17).split(","): scrap_crane_at.append(int(n))
		if a.begins_with("--scrap-grab-at="):   # (screenshots: --demo only)
			for n in a.substr(16).split(","): scrap_grab_at.append(int(n))
		if a.begins_with("--scrap-belt-at="):   # (screenshots: --demo only)
			for n in a.substr(16).split(","): scrap_belt_at.append(int(n))
		if a.begins_with("--aqua-burst-at="):   # (screenshots: --demo only)
			for n in a.substr(16).split(","): aqua_burst_at.append(int(n))
		if a.begins_with("--aqua-geyser-at="):   # (screenshots: --demo only)
			for n in a.substr(17).split(","): aqua_geyser_at.append(int(n))
		if a.begins_with("--aqua-clam-at="):   # (screenshots: --demo only)
			for n in a.substr(15).split(","): aqua_clam_at.append(int(n))
		if a.begins_with("--aqua-snap-at="):   # (screenshots: --demo only)
			for n in a.substr(15).split(","): aqua_snap_at.append(int(n))
		if a.begins_with("--upg-") and a.contains("-at="):   # (screenshots: --demo only)
			var what := a.substr(6, a.find("-at=") - 6)
			upg_at[what] = Array(a.substr(a.find("-at=") + 4).split(",")).map(func(n): return int(n))
	show_hitboxes = "--hitboxes" in args
	for a in args:
		if a.begins_with("--stage-time="): stage_time_skip = int(a.substr(13))
		if a.begins_with("--fight-time="): fight_time_skip = int(a.substr(13))   # debug: jump ahead on the fight clock
		if a == "--gear-test": gear_test = 1
		if a.begins_with("--stage="): stage_choice = int(a.substr(8))
		if a.begins_with("--time="): GameConfig.rules_time = int(a.substr(7))
		if a.begins_with("--items="): GameConfig.rules_items = int(a.substr(8))
		if a.begins_with("--hazards="): GameConfig.rules_hazards = int(a.substr(10))
		if a.begins_with("--cpu="): GameConfig.rules_cpu = int(a.substr(6))
		if a.begins_with("--arcade-diff="): GameConfig.arcade_diff = clampi(int(a.substr(14)), 0, 2)
		if a == "--match-over-test": match_over_test = true
		if a == "--round-end-test": round_end_test = true
		if a == "--cutin-test": cutin_test = true
		if a.begins_with("--costumes="):   # the select screen's costume picks, per seat (main still swaps a clash, _seat_costume)
			var cs := a.substr(11).split(",")
			for p in mini(cs.size(), slots.size()): slots[p]["costume"] = maxi(int(cs[p]), 0)
		if a.begins_with("--teams="): GameConfig.rules_teams = int(a.substr(8))
		if a.begins_with("--respawn="): GameConfig.rules_respawn = int(a.substr(10)) != 0   # the KO race (Versus)
		if a.begins_with("--mutators="): mut_arg = int(a.substr(11)) & Sim.MUT_ALL   # debug: this run's mutators (Sim.MUT_* bits), whatever the mode
		if a.begins_with("--party="):   # a party mode (Versus): 1 Stone Keeper, 2 King of the Hill, 3 Bomb Tag
			GameConfig.rules_party = clampi(int(a.substr(8)), 0, Sim.PARTY_NAMES.size() - 1)
			party_arg = GameConfig.rules_party
		if a.begins_with("--item-mask="): GameConfig.rules_item_mask = int(a.substr(12))
		if a.begins_with("--moves-shot="): moves_shot = a.substr(13)
		if a.begins_with("--pause-page="): pause_page = a.substr(13)
		if a == "--auto-replay": auto_replay = true
		if a == "--boss": boss_test = true
		if a == "--idol": idol_test = true
		if a == "--idol-gaze": idol_test = true; idol_gaze_test = true   # debug: the Idol at half life, about to gaze
		if a == "--idol-sunfall": idol_test = true; idol_sunfall_test = true   # debug: the Remix Idol in its third phase, Sunfall rings held up
		if a == "--gauntlet": gauntlet_test = true
		if a.begins_with("--arcade-stage=") and arcade_stage > 0: arcade_stage = clampi(int(a.substr(15)), 1, FINAL_ARCADE); boss_rush = arcade_stage > 1   # debug: start the Arcade further on
		if (a == "--boss-rush" or a == "--arcade-stage=6") and arcade_stage > 0: arcade_stage = BOSS_ARCADE; boss_rush = true; boss_only = true   # Boss Rush (the title menu still asks for it as stage 6, the Colossus's old place)
		if a == "--rival-test" and arcade_stage > 0: arcade_stage = RIVAL_ARCADE; boss_rush = true   # debug: straight to the rival's fight (the story splash)
		if a == "--route-test": route_test = true
		if a.begins_with("--ui-shot="): ui_shot = a.substr(10)
		if a.begins_with("--ui-shot-at="): ui_shot_at = float(a.substr(13))
		if a == "--ending-test": ending_test = true
		if a == "--no-hud": no_hud = true
		if a.begins_with("--ending-at="): ending_skip = float(a.substr(12))
		if a.begins_with("--cam-dist="): cam_dist_debug = float(a.substr(11))
		if a == "--power-test": power_test = true   # debug: P1 and P2 start Power Changed
		if a == "--two-stones-test": two_test = true
		if a.begins_with("--gear-test="): gear_test = int(a.substr(12))
	if demo:
		for s in slots:
			if s["kind"] == "human": s["kind"] = "cpu"
	# a bigger roster: the CPU seats get a random mix of the others instead of the fixed 1/0/1, all different
	# (not FIGHT YOUR FIRST MATCH: its foe was picked on purpose, see _start_first_match)
	if FighterDB.defs.size() > 2 and not first_match:
		var cpu_from := 1 if ("--solo" in args or arcade_stage > 0 or survival) else 2
		var keep: Array = []   # fighters already taken by the seats that aren't re-picked
		var redo: Array[int] = []
		for p in 4:
			if int(slots[p]["char"]) < 0: continue
			if p >= cpu_from and slots[p]["kind"] == "cpu": redo.append(p)
			else: keep.append(int(slots[p]["char"]))
		var picks := _distinct_picks(keep, redo.size())
		for k in redo.size(): slots[redo[k]]["char"] = picks[k]
	# the menu may have picked the CPU fighters already (and started loading their models): --cpus=a,b,c
	for a in args:
		if a.begins_with("--cpus="):
			var ids := a.substr(7).split(",")
			var k := 0
			for p in range(1, 4):
				if slots[p]["kind"] == "cpu" and slots[p]["char"] >= 0 and k < ids.size():
					slots[p]["char"] = clampi(int(ids[k]), 0, FighterDB.defs.size() - 1)
					k += 1
	_build_world()
	fx = Fx.new()
	add_child(fx)
	sfx = Sfx.new()
	sfx.log_events = "--sfx-log" in OS.get_cmdline_user_args()
	add_child(sfx)
	hud = Hud.new()
	add_child(hud)
	var caps := Captions.new()   # CAPTIONS (Options > ACCESSIBILITY): voice lines as subtitles over the cards
	caps.main = self
	add_child(caps)
	caps.listen(sfx)
	var arrows := StoneArrows.new()   # off-screen stone arrows + the fast-forward chip (view/stone_arrows.gd)
	arrows.main = self
	add_child(arrows)
	perf = PerfGuard.new()   # AUTO RESOLUTION: steps the 3D resolution down if a fight can't hold 60 (view/perf_guard.gd)
	add_child(perf)
	if "--bench" in args: add_child(Bench.new(self))   # BENCHMARK (Options > GRAPHICS SETTINGS): view/bench.gd
	CutIn.warm(hud)   # (the Clobber Mode cut-in's shader, compiled now instead of at the first transformation)
	var online := false
	for a in args:
		if a == "--host" or a.begins_with("--join="): online = true
	# who plays on what: the seats the menu handed out (LocalInput); CPU / dummy seats let theirs go
	Input.joy_connection_changed.connect(_on_joy_connection)
	if not online and not demo:
		var human: Array[bool] = []
		for p in slots.size(): human.append(slots[p]["kind"] == "human" and int(slots[p]["char"]) >= 0)
		LocalInput.keep_seats(human, not GameConfig.args.is_empty())
		_refresh_input_notice.call_deferred()   # (a pad unplugged on the stage screen)
	if online:
		var ns: Node = load("res://net/net_session.gd").new()
		ns.name = "Net"
		net = ns
		add_child(ns)
		ns.start_from_args(self, args)
	elif adventure != null:
		_adv_begin()   # (the map first; the fights come from it)
	else:
		_new_round()
	rp_dir = load("res://view/replay_director.gd").new()   # whole-match recording, instant KO replays, the Theater's controls (view/replay_director.gd)
	rp_dir.name = "ReplayDirector"
	add_child(rp_dir)
	add_child(ProgressWatch.new())   # challenges, coins, toasts, saved replays and the Theater (view/progress_watch.gd)
	intro = IntroCards.new(self)
	add_child(intro)

## Some fighter other than `mine` (any roster size), picked by k.
func _other_fighter(mine: int, k: int) -> int:
	var n := FighterDB.defs.size()
	if n <= 1: return mine
	return (mine + 1 + absi(k) % (n - 1)) % n

## n random fighters, all different and none of `avoid` while the roster allows (then any other than avoid[0]).
func _distinct_picks(avoid: Array, n: int) -> Array:
	var pool: Array = []
	for c in FighterDB.defs.size():
		if not avoid.has(c): pool.append(c)
	pool.shuffle()
	var out: Array = []
	for i in n:
		out.append(pool[i] if i < pool.size() else _other_fighter(int(avoid[0]) if not avoid.is_empty() else 0, randi()))
	return out

## Arcade story (data/story.json, view/story.gd): the last free-for-all has your fighter's rival in it. They take the
## first CPU seat (whoever else had drawn that fighter swaps with them), and the VS splash carries their exchange.
const RIVAL_ARCADE := 6
var rival_seat := -1

## Co-op Adventure (P2 joined on the select screen: --adventure --coop --p2=N): P2 fights the whole journey beside
## P1, as a team (Sim.set_team_pairs: a fallen partner can be rescued). Seat 2 is theirs; in a boss fight they take the
## CPU ally's place. The foes move to seats 3 and 4: two at most, and never fewer than two (two players on one CPU is
## no fight), a little sharper than alone (COOP_FOE_BONUS). Life is one shared pool: both start a fight as worn as
## the run's life says, and what is carried on is what the better-off of the two has left (so a partner who goes
## down costs the pair nothing once the fight is won). Relics, the pack item and the coins stay P1's; P1 drives the map.
var adv_coop := false

func _adv_coop_chars(chars: Array) -> Array:
	var n := FighterDB.defs.size()
	var p2 := clampi(int(slots[1]["char"]), 0, n - 1)
	if adventure.boss_kind() != "": return [chars[0], p2, -1, -1]
	var foes: Array = []
	for i in range(1, chars.size()):
		if int(chars[i]) >= 0: foes.append(int(chars[i]))
	var k := 0
	while foes.size() < 2 and k < n * 2:
		var c := (int(chars[0]) + 5 + k * 3 + maxi(adventure.at, 0)) % n
		if c != int(chars[0]) and c != p2 and not foes.has(c): foes.append(c)
		k += 1
	return [chars[0], p2, foes[0] if foes.size() > 0 else -1, foes[1] if foes.size() > 1 else -1]
var mut_arg := -1   # --mutators=N

func _seat_rival() -> void:
	rival_seat = -1
	if arcade_stage != RIVAL_ARCADE or boss_only or FighterDB.defs.size() <= 2: return
	var mine := int(slots[0]["char"])
	if mine < 0 or mine >= FighterDB.defs.size(): return
	var rid := Story.rival(str(FighterDB.defs[mine].get("id", "")))
	if rid == "" or not FighterDB.by_id.has(rid): return
	var rc := int(FighterDB.by_id[rid])
	var seat := 2 if (arcade_coop and slots[1]["kind"] == "human") else 1
	if int(slots[seat]["char"]) < 0 or slots[seat]["kind"] != "cpu": return
	for p in range(1, 4):
		if p != seat and slots[p]["kind"] == "cpu" and int(slots[p]["char"]) == rc: slots[p]["char"] = slots[seat]["char"]
	slots[seat]["char"] = rc
	rival_seat = seat

func _new_round() -> void:
	_seat_rival()
	var chars := []
	for s in slots: chars.append(s["char"])
	if stage_choice < 0: stage_choice = randi() % Stage.STAGES.size()
	if arcade_stage > 0 and ARCADE_FFA.has(arcade_stage): stage_choice = arcade_route[ARCADE_FFA.find(arcade_stage)]
	if survival:
		# a random stage each fight; one CPU at first, two from the 5th fight, three from the 10th
		stage_choice = randi() % Stage.STAGES.size()
		var foes := 1 if survival_wins < 4 else (2 if survival_wins < 9 else 3)
		var picks := _distinct_picks([int(chars[0])], foes)   # (all different, and not P1's fighter while the roster allows)
		for p in range(1, 4):
			chars[p] = int(picks[p - 1]) if p <= foes else -1
		if not daily.is_empty():   # the Daily Brawl: today's stage and CPUs for this fight
			var k := mini(survival_wins, daily["stages"].size() - 1)
			stage_choice = daily["stages"][k]
			var fl: Array = daily["foes"][k]
			for p in range(1, 4): chars[p] = int(FighterDB.by_id.get(fl[p - 1], 0)) if p - 1 < fl.size() else -1
	if adventure != null:   # ADVENTURE: the node's stage and line-up (the bosses: P1 and a CPU ally)
		stage_choice = adventure.fight_stage()
		chars = adventure.fight_chars()
		if adv_coop: chars = _adv_coop_chars(chars)
	var idol_fight := idol_test or arcade_stage == FINAL_ARCADE or (adventure != null and adventure.boss_kind() == "idol")
	var boss_fight := boss_test or (arcade_stage > 0 and arcade_stage == _colossus_at()) or (adventure != null and adventure.boss_kind() == "colossus")
	var gauntlet := gauntlet_test or (arcade_stage > 0 and arcade_stage == _gauntlet_at())
	if boss_fight or gauntlet or idol_fight:
		stage_choice = IDOL_STAGE_ID if idol_fight else (BOSS_STAGE_ID if boss_fight else GAUNTLET_STAGE_ID)
		chars[2] = -1
		chars[3] = -1
	var m := Sim.new_match(chars, randi() if not demo else 4242, stage_choice)
	sd_hp = -1
	# (the lesson spawns its own items: no random ones dropping in to confuse its chest step)
	Sim.set_rules(m, FIRST_MATCH_TIME if first_match else GameConfig.rules_time, 0 if tutorial != null else GameConfig.rules_items, 0 if tutorial != null or first_match else GameConfig.rules_hazards, 0 if first_match else GameConfig.rules_teams, GameConfig.rules_item_mask)
	Sim.set_extra_items(m, Progress.unlocked_item_mask() if tutorial == null and not first_match and not demo else 0)   # shop-only / mixed items the player owns join the pool
	if training:
		Sim.set_training(m)
		if tutorial == null: _lab_setup()
	elif tutorial == null and not power_test and not two_test and stage_time_skip == 0 and fight_time_skip == 0: m.countdown = Sim.COUNT_GO   # 3-2-1 GO (perfect starts)
	if quick_fight:   # QUICK FIGHT: its own PARTY rules, whatever Versus is set to
		Sim.set_rules(m, QUICK_TIME, QUICK_ITEMS, 1, 0, Sim.ITEM_MASK_ALL)
		Sim.set_ghosts(m, 1)
		Sim.set_respawn(m, 1)
	elif arcade_stage == 0 and not survival and not training and tutorial == null and not demo and not first_match and adventure == null:
		Sim.set_mutators(m, MutatorsPanel.active_mask())   # Versus only: party mutators, and ghosts (the sim keeps those to free-for-alls)
		Sim.set_ghosts(m, 1 if GameConfig.rules_ghosts else 0)
		Sim.set_win_rules(m, 1 if GameConfig.rules_respawn else 0, GameConfig.rules_party)   # the KO race / a party mode (after set_rules: they need a time limit)
	elif demo and party_arg > 0 and arcade_stage == 0:
		Sim.set_party(m, party_arg)   # (4-CPU --demo runs: screenshots and checks of a party mode)
	elif training and tutorial == null and (MutatorsPanel.active_mask() & Sim.MUT_SIDESTEP) != 0:
		Sim.set_mutators(m, Sim.MUT_SIDESTEP)   # (Training: the SIDESTEP rule, when it is ticked for Versus, so it can be practised)
	if mut_arg >= 0 and arcade_stage == 0: Sim.set_mutators(m, mut_arg)   # --mutators=N (tests: any mode, the demo too)
	if not daily.is_empty():   # the Daily Brawl: the same rules for everyone, plus today's mutator (if any)
		var dparty := _daily_party()   # (some days one fight is a party mode: most points wins it)
		Sim.set_rules(m, Sim.PARTY_TIME if dparty > 0 else 180, 2, 1, 0, Sim.ITEM_MASK_ALL)
		Sim.set_extra_items(m, 0)   # (the Daily is the same for everyone: no shop items)
		var mi: int = Sim.MUTATOR_NAMES.find(str(daily["mutator"]))
		if mi >= 0: Sim.set_mutators(m, 1 << mi)
		if dparty > 0: Sim.set_party(m, dparty)
	if survival and survival_hp > 0: m.fighters[0][D.F_HP] = survival_hp
	if adventure != null: adventure.apply_rules(m)   # the node's rules / twist (before a boss turns the clock off)
	if adv_coop and adventure.boss_kind() == "": Sim.set_team_pairs(m)   # co-op Adventure: P1 and P2 against the CPUs
	if idol_fight:
		Sim.set_boss(m, Boss.KIND_IDOL)
		if idol_gaze_test:
			m.boss[Boss.B_HP] = Boss.IDOL_HP / 2
			m.boss[Boss.B_TIMER] = Boss.GAZE_WARN + Boss.GAZE_ON + 70
		if idol_sunfall_test:
			Sim.set_remix(m, 1)
			m.boss[Boss.B_HP] = Boss.IDOL_HP / 4
			m.boss[Boss.B_P3] = 1
			m.boss[Boss.B_SUNT] = Boss.SUN_WARN + 2
			m.boss[Boss.B_TIMER] = 99999
	elif boss_fight: Sim.set_boss(m)
	elif gauntlet: Sim.set_gauntlet(m)
	_arcade_rules(m, boss_fight or gauntlet or idol_fight)
	if adventure != null: adventure.apply_fighters(m)   # life carried over, the pack item, the relics' starting gear
	if adv_coop and m.fighters.size() > 1 and m.fighters[1][D.F_ACTIVE] == 1:   # the partner starts as worn as P1 is (one shared journey)
		var max2: int = FighterDB.defs[m.fighters[1][D.F_CHAR]]["hp"]
		m.fighters[1][D.F_HP] = clampi(max2 * adventure.hp / maxi(adventure.hp_max, 1), 1, max2)
	if stage_time_skip > 0: m.stage_timer = stage_time_skip
	if fight_time_skip > 0: m.fight_timer = fight_time_skip
	if gear_test > 0: _give_gear(m)
	if match_over_test:   # debug: the deciding round of a match has just ended (P1 wins), with some stats to award
		match_over_test = false
		m.wins[0] = match_wins() - 1
		m.round_over = Sim.ROUND_END_HOLD
		m.winner = 0
		m.countdown = 0
		for p in m.fighters.size():
			if m.fighters[p][D.F_ACTIVE] == 0: continue
			m.stat_dmg[p] = [412, 160, 95, 230][p]
			m.stat_kos[p] = [2, 0, 1, 0][p]
			m.stat_items[p] = [1, 4, 0, 2][p]
			if p > 0: m.fighters[p][D.F_HP] = 0
		m.fighters[0][D.F_START] = Sim.START_PERFECT
	if round_end_test:
		round_end_test = false
		m.round_over = 1
		m.winner = 0
		m.countdown = 0
		for p in range(1, m.fighters.size()):
			if m.fighters[p][D.F_ACTIVE] == 1: m.fighters[p][D.F_HP] = 0
	if power_test:
		for p in 2:
			m.fighters[p][D.F_PC] = 1
			m.fighters[p][D.F_POW] = Sim.POW_MAX
	if two_test:   # P1 holds the first stone; the second lies at their feet (picked up on the first tick)
		var f1: PackedInt32Array = m.fighters[0]
		for g in 2:
			var st: PackedInt32Array = m.stones[g]
			st[D.G_STATE] = D.GS_HELD if g == 0 else D.GS_FREE
			st[D.G_OWNER] = 0 if g == 0 else -1
			st[D.G_X] = f1[D.F_X]; st[D.G_Y] = f1[D.F_Y]; st[D.G_Z] = f1[D.F_Z]; st[D.G_TIMER] = 0
		f1[D.F_STONES] = 1
	start_match(m)

## Debug (--gear-test, --gear-test=2): everyone starts holding a weapon, with a chest in the middle.
func _give_gear(m: SimState) -> void:
	if gear_test == 4:   # P1 starts on a mounted cannon
		for i in m.items.size():
			if m.items[i][D.I_KIND] == Sim.IK_CANNON:
				var f0: PackedInt32Array = m.fighters[0]
				m.items[i][D.I_STATE] = D.IS_HELD; m.items[i][D.I_OWNER] = 0
				f0[D.F_ITEM] = i; f0[D.F_FACE] = m.items[i][D.I_HP]
				break
		return
	var gear := [Sim.IK_HAMMER, Sim.IK_LAUNCHER, Sim.IK_SPEAR, Sim.IK_SHIELD]
	if gear_test == 2: gear = [Sim.IK_SHOTGUN, Sim.IK_UMBRELLA, Sim.IK_SWORD, Sim.IK_PISTOL]
	if gear_test == 3: gear = [Sim.IK_FROSTBLADE, Sim.IK_FIREBOTTLE, Sim.IK_FROSTBLADE, Sim.IK_FIREBOTTLE]
	if gear_test == 5: gear = [Sim.IK_MINE, Sim.IK_BOOMERANG, Sim.IK_MINE, Sim.IK_BOOMERANG]
	if gear_test >= 8 and gear_test <= 13:   # the item models (view/item_models.gd): 8-10 four held and the lot lying about, 11-13 the next fours
		var mk := [Sim.IK_SWORD, Sim.IK_PISTOL, Sim.IK_BOMB, Sim.IK_SPEAR, Sim.IK_FROSTBLADE, Sim.IK_SHOTGUN, Sim.IK_FOOD, Sim.IK_FIREBOTTLE, Sim.IK_HAMMER, Sim.IK_LAUNCHER, Sim.IK_SHIELD, Sim.IK_SWORD]
		var g0 := ((gear_test - 8) % 3) * 4
		gear = [mk[g0], mk[g0 + 1], mk[g0 + 2], mk[g0 + 3]]
		if gear_test <= 10:
			for k in 11: Sim._spawn_item(m, mk[k], -3000 + (k % 6) * 1200, 0, 1400 + (k / 6) * 1300)
	if gear_test == 14:   # floor items piled on one spot beside a crate and a barrel: the view spreads them apart (_spread_floor_items)
		var pile := [Sim.IK_HAMMER, Sim.IK_SWORD, Sim.IK_BOMB, Sim.IK_PISTOL, Sim.IK_FOOD, Sim.IK_SPEAR, Sim.IK_SHIELD, Sim.IK_GUSTFAN]
		for k in pile.size(): Sim._spawn_item(m, pile[k], -3200 + (k % 3) * 120, 0, -1200 + (k / 3) * 120)
		Sim._spawn_item(m, Sim.IK_CRATE, -1900, 0, -1200)
		Sim._spawn_item(m, Sim.IK_BARREL, -3200, 0, -2500)
	if gear_test >= 15 and gear_test <= 17:   # the second batch of models: held (15 / 16), the lot lying about (not 17), and riding a board / dragging the chain
		gear = [Sim.IK_ROCKETHAMMER, Sim.IK_STORMBLADE, Sim.IK_BOOMERANG, Sim.IK_PIE] if gear_test == 16 else [Sim.IK_UMBRELLA, Sim.IK_DRUM, Sim.IK_GUSTFAN, Sim.IK_GRAPPLE]
		var lie16 := [Sim.IK_BOOMERANG, Sim.IK_PIE, Sim.IK_CYCLONEBOMB, Sim.IK_FURYCHARM, Sim.IK_GRAPPLE, Sim.IK_GUSTFAN, Sim.IK_MAGNET, Sim.IK_MINE,
			Sim.IK_ROCKETHAMMER, Sim.IK_SHACKLES, Sim.IK_SKATEBOARD, Sim.IK_SPRINGBOOTS, Sim.IK_STORMBLADE, Sim.IK_DRUM, Sim.IK_UMBRELLA, Sim.IK_WINDCHARM]
		if gear_test != 17:
			for k in lie16.size(): Sim._spawn_item(m, lie16[k], -3300 + (k % 6) * 1300, 0, 1300 + (k / 6) * 1300)
		var act: Array[int] = []
		for p in m.fighters.size():
			if m.fighters[p][D.F_ACTIVE] == 1: act.append(p)
		if act.size() >= 2:   # the last two seats: one on a skateboard, one shackled
			m.fighters[act[-2]][D.F_BUFF] = 4; m.fighters[act[-2]][D.F_BUFFT] = 6000
			m.fighters[act[-1]][D.F_BUFF] = 3; m.fighters[act[-1]][D.F_BUFFT] = 6000
	for p in 4:
		var f: PackedInt32Array = m.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		var i := Sim._spawn_item(m, gear[p], f[D.F_X], f[D.F_Y], f[D.F_Z])
		m.items[i][D.I_STATE] = D.IS_HELD
		m.items[i][D.I_OWNER] = p
		f[D.F_ITEM] = i
	Sim._spawn_item(m, Sim.IK_CHEST, 0, 0, 0)
	if gear_test == 3:   # a patch of fire to look at
		Sim._ignite(m, 2500, 0, 1500, -1)
		m.items[_last_fire(m)][D.I_TIMER] = 6000

func _last_fire(m: SimState) -> int:
	for i in range(m.items.size() - 1, -1, -1):
		if m.items[i][D.I_KIND] == Sim.IK_FIRE: return i
	return -1

## Shared by local play and NetSession.
var vs_until := 0               # msec: the local sim waits while the VS splash shows
const VS_SECONDS := 1.6

## The first round of a local fight: the line-up (art, names, "VS") slides in for a moment before READY.
## Not online (the net session drives time), not in demo / capture runs, training, or later rounds.
func _vs_splash(s: SimState) -> void:
	if net != null or demo or training or s.round_no != 0 or replaying: return
	if (shot_dir != "" or ui_shot != "" or moves_shot != "") and OS.get_environment("VS_SHOT") == "": return   # (VS_SHOT=1: capture it)
	var ids: Array[int] = []
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 1: ids.append(p)
	if ids.size() < 2: return
	# Arcade story: the fighter's opening before the first fight, the exchange with their rival before the last
	# free-for-all. Those splashes stay up long enough to read (Attack / Jump skips them).
	var story: Array = _vs_story(s)
	var secs := VS_STORY_SECONDS if not story.is_empty() else VS_SECONDS
	vs_until = Time.get_ticks_msec() + int(secs * 1000.0)
	_vs_from = Time.get_ticks_msec()
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_vs_layer = layer if not story.is_empty() else null
	_vs_held = true
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.05, 0.14, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(dim)
	var comic := PauseScreen.tex(PauseScreen.ART_DIR + "bg_comic.png")   # (speed lines and halftone behind the line-up)
	if comic != null:
		var cb := TextureRect.new()
		cb.texture = comic
		cb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cb.stretch_mode = TextureRect.STRETCH_SCALE
		cb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cb.modulate = Color(0.45, 0.55, 1.0, 0.16)
		cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(cb)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(row)
	var w := mini(420, (1780 - 150 * (ids.size() - 1)) / ids.size())   # (each "VS" takes about 150 px)
	for i in ids.size():
		var p: int = ids[i]
		var def: Dictionary = FighterDB.defs[s.fighters[p][D.F_CHAR]]
		if i > 0:
			var vs_pic := PauseScreen.tex("res://assets/ui/callouts/vs.png")
			if vs_pic != null:   # the VS in the logo's lettering
				var vr := TextureRect.new()
				vr.texture = vs_pic
				vr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				vr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				vr.custom_minimum_size = Vector2(130, 130) if ids.size() > 2 else Vector2(200, 200)
				vr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				vr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(vr)
			else:
				var vs := UiTheme.title("VS", 84 if ids.size() > 2 else 110, UiTheme.ORANGE)
				vs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				row.add_child(vs)
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.custom_minimum_size = Vector2(w, 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(col)
		var art := TextureRect.new()
		art.texture = PauseScreen.fighter_splash(String(def["id"]))   # (the action art; the render if it isn't there)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size = Vector2(w, 520)
		col.add_child(art)
		var nm := UiTheme.title(String(def["name"]).to_upper(), 34, FighterView.player_color(p).lightened(0.3))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(nm)
		var who := UiTheme.title(_tag_text(p), 24, UiTheme.CREAM)
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(who)
	# how to win, under the line-up (Versus): "FIRST TO 2 ROUNDS WINS" / "Last one standing wins a round"
	if _match_mode(s):
		var how := VBoxContainer.new()
		how.anchor_left = 0.0; how.anchor_right = 1.0
		how.anchor_top = 0.785; how.anchor_bottom = 0.785
		how.add_theme_constant_override("separation", 0)
		how.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(how)
		var ft := UiTheme.title("QUICK FIGHT!" if quick_fight else tr("FIRST TO %d ROUNDS WINS") % MATCH_WINS, 54, UiTheme.GOLD)
		ft.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		how.add_child(ft)
		var ls := UiTheme.title(PARTY_HOW[s.party] if Sim.party_on(s) else ("Most KOs when the time runs out wins the round" if Sim.respawn_on(s) else "Last one standing wins the round"), 26, UiTheme.CREAM)
		ls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		how.add_child(ls)
		how.modulate.a = 0.0
		var tw2 := create_tween()
		tw2.tween_interval(0.25)
		tw2.tween_property(how, "modulate:a", 1.0, 0.2)
	if s.mutators != 0:   # the mutators on for this fight (they stay on between sessions: say so up front)
		var ml := UiTheme.title(tr("MUTATORS: %s") % _mutator_text(s.mutators), 30, UiTheme.ORANGE)
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ml.anchor_left = 0.0; ml.anchor_right = 1.0
		ml.anchor_top = 0.93; ml.anchor_bottom = 0.93
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(ml)
	if not story.is_empty():
		var sp := PanelContainer.new()
		var ssb := UiTheme.box(Color(0.04, 0.05, 0.14, 0.9), UiTheme.GOLD, 3, 18, 0)
		ssb.content_margin_left = 34; ssb.content_margin_right = 34; ssb.content_margin_top = 14; ssb.content_margin_bottom = 16
		sp.add_theme_stylebox_override("panel", ssb)
		sp.anchor_left = 0.5; sp.anchor_right = 0.5; sp.anchor_top = 0.755; sp.anchor_bottom = 0.755
		sp.grow_horizontal = Control.GROW_DIRECTION_BOTH
		sp.custom_minimum_size = Vector2(1240, 0)
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(sp)
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 6)
		sp.add_child(sv)
		var head := UiTheme.title(str(story[0]), 34, UiTheme.GOLD_HI)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sv.add_child(head)
		for k in range(1, story.size()):
			var ln: Array = story[k]   # [who ("" = the narrator), words, colour]
			var words := tr(str(ln[1]))   # (data/story.json's words are the keys in the locale files)
			var lb := UiTheme.body(("%s:  \"%s\"" % [ln[0], words]) if str(ln[0]) != "" else words, 28)
			lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lb.custom_minimum_size = Vector2(1170, 0)
			lb.add_theme_color_override("font_color", ln[2])
			sv.add_child(lb)
		var skip := UiTheme.body(tr("%s: skip") % LocalInput.button_label(0, LocalInput.ACT_ATTACK), 20)
		skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		skip.modulate.a = 0.6
		sv.add_child(skip)
		sp.modulate.a = 0.0
		var tw3 := create_tween()
		tw3.tween_interval(0.35)
		tw3.tween_property(sp, "modulate:a", 1.0, 0.25)
	row.modulate.a = 0.0
	row.position.y = 60.0 - (70.0 if not story.is_empty() else 0.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(row, "modulate:a", 1.0, 0.25)
	tw.tween_property(row, "position:y", -70.0 if not story.is_empty() else 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)   # (the line-up sits higher over the story panel)
	tw.chain().tween_interval(secs - 0.6)
	tw.chain().tween_property(layer, "offset:y", -1080.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(layer.queue_free)

const VS_STORY_SECONDS := 5.5
var _vs_layer: CanvasLayer = null   # a story splash that can be skipped
var _vs_from := 0
var _vs_held := true                # Attack / Jump has been down since the splash came up (it must be let go first)
var _rival_said := false            # the rival's exchange has been shown this run (not again on a continue)

## What the VS splash says in the Arcade: [heading, [who, words, colour]...], or [] for an ordinary splash.
## Stage 1 (first try): the fighter's opening. The rival's fight: the two lines they trade.
func _vs_story(s: SimState) -> Array:
	if arcade_stage <= 0 or boss_only or s.fighters.size() == 0: return []
	var mine := int(slots[0]["char"])
	if mine < 0 or mine >= FighterDB.defs.size(): return []
	var me: Dictionary = FighterDB.defs[mine]
	var id := str(me.get("id", ""))
	if arcade_stage == 1 and arcade_continues == 0 and Story.opening(id) != "":
		return [str(me["name"]).to_upper(), ["", Story.opening(id), UiTheme.CREAM]]
	if arcade_stage == RIVAL_ARCADE and rival_seat > 0 and rival_seat < s.fighters.size() and s.fighters[rival_seat][D.F_ACTIVE] == 1:
		var them: Dictionary = FighterDB.defs[s.fighters[rival_seat][D.F_CHAR]]
		var rid := str(them.get("id", ""))
		if Story.rival(id) != rid or Story.line(id) == "" or _rival_said: return []
		_rival_said = true
		var mine_ln: Array = [str(me["name"]), Story.line(id), FighterView.player_color(0).lightened(0.45)]
		if Story.line(rid) == "": return ["RIVAL!", mine_ln]
		var their_ln: Array = [str(them["name"]), Story.line(rid), FighterView.player_color(rival_seat).lightened(0.45)]
		# (each pair's two lines are a jibe and its answer: the jibe first, whichever of them the player is)
		return ["RIVAL!", their_ln, mine_ln] if bool(Story.of(rid).get("first", false)) and not bool(Story.of(id).get("first", false)) else ["RIVAL!", mine_ln, their_ln]
	return []

## Attack or Jump during a story splash (after half a second): on with the fight.
func _vs_skip_check() -> void:
	if _vs_layer == null or not is_instance_valid(_vs_layer):
		_vs_layer = null
		return
	if slots[0]["kind"] != "human": return
	# a fresh press, not a button still held from the screen before
	var down: bool = (LocalInput.read_slot(0) & (D.IN_ATTACK | D.IN_JUMP)) != 0
	if not down:
		_vs_held = false
		return
	if _vs_held or Time.get_ticks_msec() < _vs_from + 600: return
	vs_until = Time.get_ticks_msec()
	var layer := _vs_layer
	_vs_layer = null
	var tw := create_tween()
	tw.tween_property(layer, "offset:y", -1080.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(layer.queue_free)

func start_match(s: SimState) -> void:
	state = s
	if s.round_no == 0:
		_reset_match_tally()
		# a new match (a Rematch, the next Arcade stage or Survival fight, an Adventure node) starts at round 0
		# again: its round calls, countdown and FIGHT! must sound again (they were remembered from the last match
		# and stayed silent), and its deciding blow gets the slow motion again (only the first fight's did)
		if not replaying:
			voice_once.clear()
			slowmo_round = -1
	rp_round = -1
	replaying = false
	var want_idol := Boss.is_idol(s)
	if boss_view != null and (not Boss.active(s) or (boss_view is IdolView) != want_idol):
		boss_view.queue_free()
		boss_view = null
	if Boss.active(s) and boss_view == null:
		boss_view = IdolView.new() if want_idol else BossView.new()
		add_child(boss_view)
		boss_view.build()
	if Mobs.active(s) and mobs_view == null:
		mobs_view = MobsView.new()
		add_child(mobs_view)
		mobs_view.build()
	elif not Mobs.active(s) and mobs_view != null:
		mobs_view.queue_free()
		mobs_view = null
	if stage_node != null and s.stage_id != built_stage: _build_stage(s.stage_id)
	if sfx != null and not demo:
		sfx.music(STAGE_MUSIC[clampi(s.stage_id, 0, STAGE_MUSIC.size() - 1)])
		sfx.ambience("amb_" + STAGE_MUSIC[clampi(s.stage_id, 0, STAGE_MUSIC.size() - 1)])
	bots.clear()
	_vs_splash(s)
	for p in slots.size():
		if slots[p]["kind"] == "cpu" or slots[p]["kind"] == "dummy":
			bots[p] = CpuBot.new(p, p * 31)
			bots[p].level = GameConfig.CPU_LEVELS[0 if first_match else clampi(GameConfig.rules_cpu, 0, 2)]   # (first match: Easy)
	_apply_arcade_levels()
	_rebuild_views()
	if sfx != null:
		var who: Array = []
		for p in s.fighters.size(): who.append(_who(s.fighters[p]))
		sfx.warm(who)

## Fresh fighter views, overhead tags and HUD for the state on screen (a new round, a replay and its end, a rematch).
## A seat whose fighter, costume, colours and outline setting are unchanged keeps its view (reset_round() puts it
## back to normal: no glow, Clobber look or aura left over), and the HUD keeps its 3D face; only changed seats build
## a new rig (each model view is two rigs plus a retargeted clip set: rebuilding all four hitched on weak PCs).
var view_keys: Array = []   # per seat: what fighter_views[p] was built as: "fighter:costume:model:cb colours:outlines"
func _rebuild_views() -> void:
	var t0 := Time.get_ticks_usec()
	for p in 4:
		prev_hp[p] = state.fighters[p][D.F_HP] if p < state.fighters.size() else 0
	var old: Array = fighter_views.duplicate()
	var old_keys: Array = view_keys
	fighter_views.clear()
	view_keys = []
	for tg in tags: tg.queue_free()
	tags.clear()
	var reused := 0
	for p in state.fighters.size():
		var cid: int = state.fighters[p][D.F_CHAR]
		var model: bool = ModelFighterView.has_model(FighterDB.model_id(FighterDB.defs[cid])) and not ("--graybox" in GameConfig.args or "--graybox" in OS.get_cmdline_user_args())
		var costume := _seat_costume(p)   # the costume picked on the select screen; a clash with an earlier seat swaps
		if p < slots.size(): slots[p]["look"] = costume   # (the HUD face wears the same)
		var key := "%d:%d:%d:%d:%d" % [cid, costume, int(model), int(GameConfig.cb()), int(Gfx.detail())]
		var fv: Node3D = null
		if p < old.size() and p < old_keys.size() and old_keys[p] == key and is_instance_valid(old[p]) and not "--no-view-reuse" in OS.get_cmdline_user_args():   # (--no-view-reuse: debug, for timing)
			fv = old[p]
			old[p] = null
			fv.call("reset_round")
			reused += 1
		else:
			fv = ModelFighterView.new() if model else FighterView.new()
			add_child(fv)
			fv.setup(cid, p, costume)
		fv.push_state(state.fighters[p], state)
		fv.push_state(state.fighters[p], state)
		fv.rotation.y = FighterView.face_to_yaw(state.fighters[p][D.F_FACE])
		fighter_views.append(fv)
		view_keys.append(key)
		tags.append(_make_tag(p))
	for v in old:
		if v != null and is_instance_valid(v): v.queue_free()
	hud.win_target = match_wins() if _match_mode(state) and not quick_fight else 0   # (win sockets on the cards in Versus)
	hud.setup(state, slots)
	if "--view-timing" in OS.get_cmdline_user_args() or (sfx != null and sfx.log_events):
		print("[views] rebuilt in %.1f ms: %d of %d fighter views kept, %d HUD faces kept" % [(Time.get_ticks_usec() - t0) / 1000.0, reused, fighter_views.size(), hud.faces_reused])

## Seat p's costume: what was picked on the select screen (slots[p]["costume"], 0 = the usual colours). Two seats on the
## same fighter never look the same: a clash with an earlier seat swaps to the other look (0 <-> the alternate), so
## duplicate picks with no costume chosen still go usual / alternate / usual as before.
func _seat_costume(p: int) -> int:
	var cid: int = state.fighters[p][D.F_CHAR]
	var want: int = int(slots[p].get("costume", 0)) if p < slots.size() else 0
	var used: Array[int] = []
	for q in p:
		if state.fighters[q][D.F_ACTIVE] == 1 and state.fighters[q][D.F_CHAR] == cid:
			used.append(int(slots[q].get("look", 0)) if q < slots.size() else 0)
	for c in [want, 1 if want == 0 else 0]:
		if not used.has(int(c)): return int(c)
	return want

## Floating marker over a fighter's head, always readable in a 4-player scramble.
func _make_tag(p: int) -> Label3D:
	var tg := Label3D.new()
	tg.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tg.no_depth_test = true
	tg.fixed_size = true
	tg.pixel_size = 0.0011
	var cpu: bool = p < slots.size() and str(slots[p]["kind"]) != "human"   # CPU / dummy tags: smaller and fainter
	tg.font_size = 27 if cpu else 40
	tg.outline_size = 9 if cpu else 12
	tg.outline_modulate = Color(0, 0, 0, 0.85)
	tg.modulate = _tag_color(p)
	tg.set_meta("cpu", cpu)
	tg.render_priority = 10
	tg.outline_render_priority = 9
	tg.text = _tag_text(p) + "\n▼"
	tg.set_meta("label", tg.text)
	tg.set_meta("short", _tag_text(p))   # (without the pointer: when raised above a neighbour's tag, see _unstack_tags)
	if AssistMarks.on():   # COLOUR ASSIST: the seat's shape just left of the name (it rides along with the tag)
		var px := 30.0 if not cpu else 22.0
		var mk := AssistMarks.sprite(AssistMarks.seat_tex(p), px)
		mk.name = "assist_mark"
		mk.render_priority = 12
		mk.set_meta("px", px)
		tg.add_child(mk)
	add_child(tg)
	return tg

## COLOUR ASSIST: keep a tag's seat shape beside its name line (the name may be one line or two, and change).
func _place_tag_mark(tg: Label3D) -> void:
	var mk := tg.get_node_or_null("assist_mark") as Sprite3D
	if mk == null: return
	var lines := tg.text.split("\n")
	var fnt: Font = ThemeDB.fallback_font
	var w := fnt.get_string_size(lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, tg.font_size).x
	var px: float = mk.get_meta("px")
	var y := (lines.size() - 1) * tg.font_size * 1.15 * 0.5   # (label px: the first line's centre above the tag's)
	mk.offset = Vector2(-(w * 0.5 + px * 0.5 + 8.0), y) * (AssistMarks.SIZE / px)
	mk.modulate = Color(tg.modulate.lightened(0.15), tg.modulate.a)

## Overhead tag, in the one naming scheme (Hud.seat_name): "P1" (with the player's name when they set one: "P1 BILLY"),
## "CPU" / "CPU 3" (by seat when more than one CPU fights), "DUMMY".
func _tag_text(p: int) -> String:
	var seat := Hud.seat_name(slots, p, state, false)
	var team := ""   # team battles: "P1 · A" (allies read as allies)
	if Hud.teams_shown(state) and p < state.fighters.size(): team = " · " + Hud.team_letter(state.fighters[p][D.F_TEAM])
	if str(slots[p]["kind"]) != "human": return seat + team
	var nm: String = GameConfig.clean_name(str(slots[p].get("name", "")))
	return (seat if nm == "" else "%s %s" % [seat, nm.to_upper()]) + team

## A tag's usual colour: the seat's colour, lighter; CPU / dummy tags a little see-through.
func _tag_color(p: int) -> Color:
	var c: Color = FighterView.player_color(p).lightened(0.25)
	if p < slots.size() and str(slots[p]["kind"]) != "human": c.a = TAG_CPU_ALPHA
	return c
const TAG_CPU_ALPHA := 0.7
const TAG_CPU_FADED := 0.2   # a CPU tag that would sit on another tag fades out instead of stacking (_unstack_tags)

## The shining circle from the original: under the thing Action would use right now (an item to pick up,
## a cannon to man, a fallen partner to rescue) or a pole close enough to jump on, for each human player.
func _update_rings(t: float) -> void:
	if use_rings.is_empty():
		for p in state.fighters.size():
			var mi := MeshInstance3D.new()
			var tor := TorusMesh.new(); tor.inner_radius = 0.42; tor.outer_radius = 0.55; tor.rings = 32
			mi.mesh = tor
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = FighterView.player_color(p).lerp(Color(1, 1, 0.8), 0.45)
			m.no_depth_test = false
			mi.material_override = m
			mi.scale = Vector3(1, 0.12, 1)
			mi.visible = false
			add_child(mi)
			use_rings.append(mi)
	for p in use_rings.size():
		var ring: MeshInstance3D = use_rings[p]
		ring.visible = false
		if p >= slots.size() or slots[p]["kind"] != "human" or no_hud or demo: continue
		var f: PackedInt32Array = state.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or not f[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND]: continue
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		var at := Vector3.INF
		var size := 1.0
		for q in state.fighters.size():   # a partner calling for HELP
			var o: PackedInt32Array = state.fighters[q]
			if q != p and Sim._ally(state, p, q) and o[D.F_STATE] == D.S_HELP:
				var dx: int = o[D.F_X] - f[D.F_X]; var dz: int = o[D.F_Z] - f[D.F_Z]
				if dx * dx + dz * dz <= Sim.HELP_R * Sim.HELP_R:
					at = FighterView.sim_to_world(o[D.F_X], o[D.F_Y], o[D.F_Z]); size = 1.8
		if at == Vector3.INF and f[D.F_ITEM] < 0:
			var i := Sim._pickup_target(state, f, def)
			if i >= 0:
				var it: PackedInt32Array = state.items[i]
				var dm: Array = Sim._solid_dims(it)
				at = FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z])
				size = 1.0 if dm.is_empty() else (dm[0] / 1000.0 + 0.35) / 0.55
		if at == Vector3.INF and f[D.F_ITEM] < 0 and f[D.F_Y] < 300:
			for pole in Stage.poles(state):
				var dx2: int = pole[0] - f[D.F_X]; var dz2: int = pole[1] - f[D.F_Z]
				if dx2 * dx2 + dz2 * dz2 < 2600 * 2600:
					at = FighterView.sim_to_world(pole[0], 0, pole[1]); size = 1.1
					break
		if at == Vector3.INF: continue
		ring.visible = true
		ring.position = at + Vector3(0, 0.05, 0)
		var k := size * (1.0 + 0.08 * sin(t * 9.0))
		ring.scale = Vector3(k, 0.12, k)
		(ring.material_override as StandardMaterial3D).albedo_color.a = 0.55 + 0.3 * sin(t * 9.0)

func _update_tags() -> void:
	for p in tags.size():
		var f: PackedInt32Array = state.fighters[p]
		var tg := tags[p]
		tg.visible = f[D.F_ACTIVE] == 1 and p < fighter_views.size() and not no_hud
		if not tg.visible: continue
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		var sc: float = def["pc_scale_q12"] / 4096.0 if f[D.F_PC] > 0 else 1.0
		var head: float = def["hurt_height"] / 1000.0 * sc
		var fv: Node3D = fighter_views[p]
		tg.position = fv.global_position + Vector3(0, head + (1.05 if Sim.bomb_holder(state) == p else 0.45), 0)   # (Bomb Tag: over the bomb held up)
		if f[D.F_GHOST] == 0 and (f[D.F_STATE] == D.S_KO or f[D.F_STATE] == D.S_DOWN):
			tg.position = fv.global_position + Vector3(0, 0.6, 0)   # lying down: just over the body, not where the head stood
		if f[D.F_GHOST] > 0:   # a ghost (Sim ghosts): its bomb cooldown under the word
			var gcd: int = f[D.F_GHOSTCD]
			# keep who it is (two ghosts look alike) and, for a person, which button drops the bomb
			var bomb_key: String = LocalInput.button_label(p, LocalInput.ACT_ACTION) if slots[p]["kind"] == "human" and net == null else ""
			var ready_txt: String = (tr("%s: BOMB") % bomb_key) if bomb_key != "" else tr("BOMB READY")
			tg.text = Hud.seat_name(slots, p, state, false) + tr(" GHOST") + "\n" + (ready_txt if gcd == 0 else "%d" % ceili(gcd / 60.0))
			tg.modulate = FighterView.player_color(p).lightened(0.45 if gcd == 0 else 0.2)
		elif f[D.F_STATE] == D.S_KO:
			tg.text = Hud.seat_name(slots, p, state, false) + " ✗"   # ("P1 ✗": whose KO it is)
			tg.modulate = Color(1.0, 0.25, 0.2)
			if Sim.respawn_on(state) and state.round_over == 0:   # the KO race: back in N
				tg.text += "  " + tr("BACK IN %d") % maxi(ceili((Sim.RESPAWN_DELAY - f[D.F_SFRAME]) / 60.0), 1)
		elif f[D.F_STATE] == D.S_HELP:
			# calling for a partner: a big flashing HELP with the seconds left
			var left: int = ceili((Sim.HELP_TICKS - f[D.F_SFRAME]) / 60.0)
			tg.text = tr("HELP!") + "\n%d" % left
			tg.modulate = Color(1.0, 0.9, 0.2) if (f[D.F_SFRAME] / 10) % 2 == 0 else Color(1.0, 0.45, 0.2)
		elif tg.text != tg.get_meta("label") and tg.text != tg.get_meta("short"):   # (back from KO / HELP)
			tg.text = tg.get_meta("label")
			tg.modulate = _tag_color(p)
	_unstack_tags()
	for tg in tags: _place_tag_mark(tg)
	_update_combos()

## A chest just burst: name what came out of it ("ROCKET LAUNCHER!") in gold, floating up off the item, so the
## item doesn't get lost under the burst (players read an opened chest as one that was just smashed).
func _chest_loot(s: SimState, x: int, z: int) -> void:
	if no_hud: return
	var best := -1
	for j in s.items.size():
		var o: PackedInt32Array = s.items[j]
		if o[D.I_STATE] != D.IS_GROUND or o[D.I_VY] <= 0 or o[D.I_KIND] == Sim.IK_CHEST: continue
		if absi(o[D.I_X] - x) < 700 and absi(o[D.I_Z] - z) < 700: best = j
	if best < 0: return
	var o2: PackedInt32Array = s.items[best]
	var nm := Progress.item_label(Sim.item_name(o2[D.I_KIND]))
	if nm == "": return
	var lb := Label3D.new()
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.fixed_size = true
	lb.font = UiTheme.font()
	lb.font_size = 40
	lb.outline_size = 12
	lb.outline_modulate = Color(UiTheme.INK, 0.9)
	lb.render_priority = 11
	lb.outline_render_priority = 10
	lb.pixel_size = 0.0011
	lb.modulate = UiTheme.GOLD_HI
	lb.text = nm.to_upper() + "!"
	add_child(lb)
	var p0 := FighterView.sim_to_world(o2[D.I_X], o2[D.I_Y] + 1100, o2[D.I_Z])   # (over the item, on whatever floor it's on)
	lb.position = p0
	fx.burst(FighterView.sim_to_world(o2[D.I_X], o2[D.I_Y] + 300, o2[D.I_Z]), Color(1.0, 0.95, 0.6), 0.9)
	var tw := lb.create_tween()
	tw.tween_property(lb, "position", p0 + Vector3(0, 0.5, 0), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)   # (stays over the item while it lands, so the eye ends up on the item, not the sky)
	tw.tween_property(lb, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lb.queue_free)

func _combo_pop(p: int, by: int, n: int) -> void:
	if no_hud: return
	var lb: Label3D = combo_labels[p]
	if lb == null:
		lb = Label3D.new()
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.fixed_size = true
		lb.font = UiTheme.font()
		lb.font_size = 44
		lb.outline_size = 14
		lb.outline_modulate = Color(UiTheme.INK, 0.9)
		lb.render_priority = 11
		lb.outline_render_priority = 10
		lb.offset = Vector2(120, 0)   # (beside the fighter, clear of their overhead tag)
		add_child(lb)
		combo_labels[p] = lb
	lb.text = tr("%d HITS") % n
	if sfx != null and sfx.log_events: print("[combo] P%d %d hits by P%d at frame %d" % [p + 1, n, by + 1, state.frame])
	lb.modulate = FighterView.player_color(by).lightened(0.35)
	lb.visible = true
	combo_t[p] = t

func _update_combos() -> void:
	for p in combo_labels.size():
		var lb: Label3D = combo_labels[p]
		if lb == null or not lb.visible: continue
		var age: float = t - combo_t[p]
		if age > 1.1 or p >= fighter_views.size() or state.fighters[p][D.F_ACTIVE] == 0:
			lb.visible = false
			continue
		var f: PackedInt32Array = state.fighters[p]
		var head: float = FighterDB.defs[f[D.F_CHAR]]["hurt_height"] / 1000.0
		lb.position = (fighter_views[p] as Node3D).global_position + Vector3(0, head * 0.8, 0)
		lb.pixel_size = 0.0011 * (1.5 - 0.5 * minf(age * 10.0, 1.0))   # pops in, settles
		lb.modulate.a = clampf((1.1 - age) / 0.35, 0.0, 1.0)

var tag_lift := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])   # screen px each overhead tag is raised to clear another (eased)
var _tag_ms := 0
var _tag_w := {}   # "font size|text" -> its width in label px

## Fighters close together would print their tags on top of each other ("1PCOM"). On screen, lowest tag first:
## a tag whose box overlaps one below it drops its ▼ pointer and its name is raised just above the tags it
## overlaps (stacking as needed), eased so it glides rather than jumps. KO / HELP tags are raised whole.
func _unstack_tags() -> void:
	var now := Time.get_ticks_msec()
	var k: float = clampf(float(now - _tag_ms) / 1000.0 * 14.0, 0.0, 1.0)
	_tag_ms = now
	var n := tags.size()
	if n == 0 or camera == null or not camera.is_inside_tree(): return
	if tag_lift.size() < n: tag_lift.resize(n)
	var vh: float = get_viewport().get_visible_rect().size.y
	# a fixed-size Label3D is drawn at the same screen size at any distance: screen px per label px
	var px: float = tags[0].pixel_size * vh / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	var fnt: Font = ThemeDB.fallback_font
	var sx := PackedFloat32Array(); sx.resize(n)
	var sy := PackedFloat32Array(); sy.resize(n)
	var hw := PackedFloat32Array(); hw.resize(n)   # half width of the tag on screen
	var hf := PackedFloat32Array(); hf.resize(n)   # half height of the whole tag (name + pointer)
	var ht := PackedFloat32Array(); ht.resize(n)   # half height of the name alone
	var named: Array[bool] = []                    # showing its normal name (not KO / HELP): can drop the pointer
	named.resize(n)
	var order: Array[int] = []
	for p in n:
		var tg := tags[p]
		named[p] = false
		if not tg.visible or camera.is_position_behind(tg.global_position): continue
		var sp: Vector2 = camera.unproject_position(tg.global_position)
		var full: String = tg.get_meta("label")
		var short: String = tg.get_meta("short", full)
		named[p] = tg.text == full or tg.text == short
		var lines: PackedStringArray = (full if named[p] else tg.text).split("\n")
		var w := 0.0
		for ln in lines:   # (measuring shapes the text: once per wording, kept)
			var wk := "%d|%s" % [tg.font_size, ln]
			if not _tag_w.has(wk):
				if _tag_w.size() > 200: _tag_w.clear()
				_tag_w[wk] = fnt.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, tg.font_size).x
			w = maxf(w, _tag_w[wk])
		sx[p] = sp.x
		sy[p] = sp.y
		hw[p] = (w + tg.outline_size) * px * 0.5
		hf[p] = (lines.size() * tg.font_size * 1.15 + tg.outline_size) * px * 0.5
		ht[p] = (short.split("\n").size() * tg.font_size * 1.15 + tg.outline_size) * px * 0.5 if named[p] else hf[p]
		order.append(p)
	# lowest on screen first, by where they're drawn now (so a raised tag stays the raised one instead of two
	# tags trading places every frame); each later (higher) tag climbs above any it overlaps
	var shown := PackedFloat32Array(); shown.resize(n)
	for p in n: shown[p] = sy[p] - tag_lift[p]
	order.sort_custom(func(a: int, b: int) -> bool: return shown[a] > shown[b] if absf(shown[a] - shown[b]) > 0.5 else a < b)
	# people's tags claim their places first; a CPU's (named) tag that would land on another fades out instead of
	# climbing above it, so a huddle of CPUs never builds a tower of tags
	var cpu_named: Array[bool] = []
	cpu_named.resize(n)
	var people: Array[int] = []
	var cpus_last: Array[int] = []
	for p in order:
		cpu_named[p] = named[p] and bool(tags[p].get_meta("cpu", false))
		if cpu_named[p]: cpus_last.append(p)
		else: people.append(p)
	order.clear()
	order.append_array(people)
	order.append_array(cpus_last)
	var faded: Array[bool] = []
	faded.resize(n)
	faded.fill(false)
	var ctr :=PackedFloat32Array(); ctr.resize(n)   # where each placed box ends up (centre y) and its half height
	var half := PackedFloat32Array(); half.resize(n)
	var want := PackedFloat32Array(); want.resize(n); want.fill(0.0)
	var raised: Array[bool] = []
	raised.resize(n)
	raised.fill(false)
	var placed: Array[int] = []
	for p in order:
		ctr[p] = sy[p]
		half[p] = hf[p]
		var hit := false
		var slack: float = 16.0 if tag_lift[p] > 4.0 else 0.0   # (a raised tag comes back down a little later: no flicker at the edge)
		for q in placed:
			if absf(sx[p] - sx[q]) < hw[p] + hw[q] + slack and absf(ctr[p] - ctr[q]) < half[p] + half[q] + slack - 0.5: hit = true
		if hit and cpu_named[p]:
			faded[p] = true   # (stays where it is, faded, and doesn't push anything else up)
			continue
		if hit:
			raised[p] = true
			if named[p]:   # just the name, top-aligned where the whole tag was
				half[p] = ht[p]
				ctr[p] = sy[p] - hf[p] + ht[p]
			for _pass in placed.size() + 1:
				var moved := false
				for q in placed:
					if absf(sx[p] - sx[q]) >= hw[p] + hw[q]: continue
					if absf(ctr[p] - ctr[q]) < half[p] + half[q] - 0.5:
						ctr[p] = minf(ctr[p], ctr[q] - half[q] - half[p])
						moved = true
				if not moved: break
			want[p] = sy[p] - ctr[p]
		placed.append(p)
	var cam_inv: Transform3D = camera.global_transform.affine_inverse()
	for p in n:
		var tg := tags[p]
		if named[p]:
			var t_want: String = tg.get_meta("short", tg.text) if raised[p] else tg.get_meta("label")
			if tg.text != t_want: tg.text = t_want
		if p < cpu_named.size() and cpu_named[p]:
			tg.modulate.a = lerpf(tg.modulate.a, TAG_CPU_FADED if faded[p] else TAG_CPU_ALPHA, k)
		tag_lift[p] = lerpf(tag_lift[p], want[p], k)
		if absf(tag_lift[p]) < 0.5 or not order.has(p): continue
		var depth: float = -(cam_inv * tg.global_position).z
		tg.global_position = camera.project_position(Vector2(sx[p], sy[p] - tag_lift[p]), depth)

## Arcade bookkeeping after each fight. Returns true when it started a new match itself.
## The Arcade fight at which the Clockwork Gauntlet / the Brass Colossus comes (the Remix swaps them round).
func _gauntlet_at() -> int:
	return BOSS_ARCADE if remix else GAUNTLET_ARCADE

func _colossus_at() -> int:
	return GAUNTLET_ARCADE if remix else BOSS_ARCADE

## Arcade-only rules for a fresh fight: the Remix's harder Gauntlet / Idol and its mutators, and co-op's pairing of
## P1 and P2 against the CPUs in the free-for-alls. co_op_fight: a Gauntlet / boss fight (everyone's on one side).
func _arcade_rules(m: SimState, co_op_fight: bool) -> void:
	if arcade_stage <= 0 or arcade_stage > FINAL_ARCADE: return
	if remix:
		Sim.set_remix(m, 1)
		if REMIX_MUTATORS.has(arcade_stage): Sim.set_mutators(m, int(REMIX_MUTATORS[arcade_stage]))
	if arcade_coop and not co_op_fight and slots[1]["kind"] == "human" and m.fighters[1][D.F_ACTIVE] == 1:
		Sim.set_team_pairs(m)

## The party mutators in a Sim.MUT_* mask, by name: "BIG HEADS  ·  TURBO".
func _mutator_text(mask: int) -> String:
	var parts := PackedStringArray()
	for i in Sim.MUTATOR_LABELS.size():
		if mask & (1 << i): parts.append(tr(str(Sim.MUTATOR_LABELS[i])))
	return "  ·  ".join(parts)

## "MUTATOR: TURBO" for this Remix fight ("" when none).
func _remix_mut_text() -> String:
	if not remix or not REMIX_MUTATORS.has(arcade_stage): return ""
	var i := 0
	while i < Sim.MUTATOR_LABELS.size() and (1 << i) != int(REMIX_MUTATORS[arcade_stage]): i += 1
	return str(Sim.MUTATOR_LABELS[i]) if i < Sim.MUTATOR_LABELS.size() else ""

func _arcade_fight_over(player_won: bool) -> bool:
	if sfx.log_events: print("[arcade] stage ", arcade_stage, " won=", player_won, " continues=", arcade_continues)
	if not player_won:
		arcade_continues += 1
		_open_continue()
		return false   # same stage again (the sim has already reset the fight) once they continue
	arcade_stage += 1
	if boss_only and arcade_stage == BOSS_ARCADE + 1: arcade_stage = FINAL_ARCADE   # Boss Rush: on to the Idol
	if arcade_stage > FINAL_ARCADE:   # the last boss is beaten
		arcade_stage = FINAL_ARCADE + 1
		arcade_clear_at = t
		# (unless the round's own result call just said the same word: a full-life win with no continues used made
		# "perfect" twice, a low-life win after continues "comeback" twice)
		var said: String = "perfect" if arcade_continues == 0 else "comeback"
		if _result_call != said: sfx.announce(said, false)
		return false
	# next stage: a fresh match with a new line-up and tougher CPUs (the last one: you and a CPU
	# ally against the boss)
	var mine: int = slots[0]["char"]
	var other := _other_fighter(mine, arcade_stage)
	var p2_human: bool = arcade_coop and slots[1]["kind"] == "human"   # (co-op: P2 keeps their fighter all the way)
	for p in range(1, 4):
		if p == 1 and p2_human: continue
		if FighterDB.defs.size() <= 2:
			slots[p]["char"] = other if (p + arcade_stage) % 2 == 1 else mine   # mirror matches mixed in
		else:
			slots[p]["char"] = _other_fighter(mine, arcade_stage * 3 + p)
	if arcade_stage in [GAUNTLET_ARCADE, BOSS_ARCADE, FINAL_ARCADE] and not p2_human:
		slots[1]["char"] = other   # your ally (a CPU, or whoever joined in as P2)
	if arcade_stage == ROUTE_ARCADE:
		_open_route_choice()   # the next fight starts once a road is picked
		return true
	_new_round()
	return true

# ---------------------------------------------------------------- arcade continue
var continue_layer: CanvasLayer = null
var continue_t := 0.0
var continue_count: Label
var continue_hint: Label
var continue_quit_armed := false   # Esc / Back pressed once on the continue screen: the next one gives up
const CONTINUE_SECS := 10

## Lost an Arcade fight: "CONTINUE?" with a 10 s countdown. Punch / Jump / Enter / A (or a click)
## fights again; Esc / Back, or the count running out, ends the run.
func _open_continue() -> void:
	continue_t = 0.0
	_guard_confirm()
	if hud != null: hud.visible = false
	sfx.announce("continue", false, 0.4)
	continue_layer = CanvasLayer.new()
	continue_layer.layer = 9
	add_child(continue_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	continue_layer.add_child(dim)
	# P1's fighter, knocked down to grey on the left, waiting on the answer (their action art, view/pause_screen.gd)
	var cid: int = int(slots[0]["char"]) if not slots.is_empty() else 0
	var fart := PauseScreen.fighter_splash(str(FighterDB.defs[clampi(cid, 0, FighterDB.defs.size() - 1)].get("id", "")))
	if fart != null:
		var ar := TextureRect.new()
		ar.texture = fart
		ar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ar.position = Vector2(60, 90)
		ar.size = Vector2(620, 900)
		ar.modulate = Color(0.42, 0.44, 0.55, 0.9)
		continue_layer.add_child(ar)
		ar.create_tween().tween_property(ar, "position:y", 120.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)   # (sinks a little)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	continue_layer.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	var clogo := PauseScreen.tex("res://assets/ui/callouts/continue.png") if GameConfig.locale_now() == "en" else null
	if clogo != null:
		var cl := TextureRect.new()
		cl.texture = clogo
		cl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cl.custom_minimum_size = Vector2(820, 200)
		v.add_child(cl)
	else:
		v.add_child(_end_label("CONTINUE?", 84, Color(0.98, 0.78, 0.36)))
	continue_count = _end_label(str(CONTINUE_SECS - 1), 150, Color.WHITE)
	v.add_child(continue_count)
	continue_quit_armed = false
	continue_hint = _end_label("Attack / Jump / Enter / A to fight on      Esc / Back to give up", 24, Color(0.85, 0.85, 0.9))
	v.add_child(continue_hint)
	if arcade_continues > 1: v.add_child(_end_label(tr("continues used: %d") % (arcade_continues - 1), 20, Color(0.7, 0.7, 0.75)))

func _update_continue(delta: float) -> void:
	continue_t += delta
	var left := CONTINUE_SECS - 1 - int(continue_t)
	continue_count.text = str(maxi(left, 0))
	continue_count.scale = Vector2.ONE * (1.0 + 0.15 * maxf(0.0, 1.0 - fmod(continue_t, 1.0) * 4.0))
	continue_count.pivot_offset = continue_count.size * 0.5
	if continue_t >= CONTINUE_SECS: _give_up()

func _continue_input(e: InputEvent) -> void:
	if continue_t < CONFIRM_GRACE: return   # (don't take the button that was being mashed when the fight ended)
	var yes := false
	var no := false
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		var fight_keys: Array = [KEY_ENTER, KEY_KP_ENTER]   # every fight button of both keyboards (attack, drop, jump, action, specials)
		var move_keys: Array = []
		for sc in 2:
			for i in range(4, 8): fight_keys.append(LocalInput.kb[sc][i])
			fight_keys.append_array(LocalInput.kb_special[sc])
			for i in 4: move_keys.append(LocalInput.kb[sc][i])
		if k == KEY_ESCAPE: no = true
		elif k in fight_keys: yes = true
		elif not k in move_keys: continue_t = floorf(continue_t) + 0.999   # any other key: count down faster
	elif e is InputEventJoypadButton and e.pressed:
		var ps: Array = LocalInput.pad_set(LocalInput.seat_of_pad(e.device)) + LocalInput.pad_sp_set(LocalInput.seat_of_pad(e.device))
		if e.button_index == JOY_BUTTON_BACK: no = true
		elif e.button_index in [JOY_BUTTON_A, JOY_BUTTON_START, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] or e.button_index in ps: yes = true
	elif e is InputEventMouseButton and e.pressed: yes = true
	if yes:
		continue_layer.queue_free()
		continue_layer = null
		overlay_closed_ms = Time.get_ticks_msec()
		if hud != null: hud.visible = true
		sfx.announce("here_we_go", true)
	elif no:
		if continue_quit_armed: _give_up()
		else:   # the first Esc / Back only asks: a second one gives up the run
			continue_quit_armed = true
			continue_hint.text = "Press Esc / Back again to give up      Attack / Jump / A to fight on"
			continue_hint.add_theme_color_override("font_color", Color(1.0, 0.6, 0.45))

func _give_up() -> void:
	continue_layer.queue_free()
	continue_layer = null
	sfx.announce("game_over", true)
	arcade_stage = 0
	game_over_at = t
	if hud != null:
		hud.visible = true
		hud.results.visible = false

var game_over_at := -1.0

# ---------------------------------------------------------------- arcade ending
const CREDITS := [
	["CLOBBERSTONE", ""],
	["Produced by", "William"],
	["Design, code & tuning", "Claude, with William"],
	["Fighters & stage art", "Generated with Higgsfield\n(specs in art/ASSET_LOG.md)"],
	["Announcer & fighter voices", "Higgsfield text-to-speech\n(lines in art/VOICE_LINES.md)"],
	["Music, effects & ambience", "Procedural, made in code\n(tools/make_*.py)"],
	["Engine", "Godot 4"],
	["Inspired by", "the four-player 3D arena brawlers\nof the arcade years"],
	["", ""],
	["THANK YOU FOR PLAYING!", ""],
]

static func _commas(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

func _rank() -> String:
	var mins := arcade_time / 3600
	if arcade_continues == 0 and mins < 15: return "S"
	if arcade_continues <= 1: return "A"
	if arcade_continues <= 3: return "B"
	return "C"

## After the boss falls: the P1 fighter's epilogue, the run's stats and a rank, then the credits
## roll. Any button skips ahead (first to the credits, then back to the menu).
func _open_ending() -> void:
	ending_t = 0.0
	if hud != null: hud.visible = false
	sfx.music("ending")
	ending_thanked = false
	if not demo and not ending_test_run and not boss_rush and not remix: GameConfig.record_arcade(_rank(), arcade_time, arcade_score)   # (the Remix keeps its own records: Progress)
	if not demo and not ending_test_run and Progress.p1_counts(slots[0]["kind"]):   # progression (view/progress.gd)
		var pfid: String = FighterDB.defs[slots[0]["char"]]["id"]
		var clear := {"fid": pfid, "rank": _rank(), "score": arcade_score, "ticks": arcade_time, "continues": arcade_continues, "remix": remix, "coop": arcade_coop and slots[1]["kind"] == "human"}
		if not remix: clear["diff"] = GameConfig.arcade_diff   # (coins scale with the prompt's difficulty: Progress.DIFF_COIN_MULT)
		if boss_only: Progress.event("bossrush_clear", {"fid": pfid, "ticks": arcade_time, "diff": GameConfig.arcade_diff})
		elif not boss_rush:
			Progress.event("arcade_clear", clear)
			if arcade_coop and slots[1]["kind"] == "human":   # co-op: P2's fighter gets the clear on its record (and mastery) too
				var c2 := clear.duplicate()
				c2["fid"] = String(FighterDB.defs[slots[1]["char"]]["id"])
				c2["guest"] = true
				Progress.event("arcade_clear", c2)
		if not boss_rush: Progress.event("ending_seen", {"fid": pfid})
	ending_layer = CanvasLayer.new()
	ending_layer.layer = 11
	add_child(ending_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.name = "bg"
	ending_layer.add_child(bg)
	var def: Dictionary = FighterDB.defs[slots[0]["char"]] if slots.size() > 0 else {}
	var e: Array = def.get("ending", [])
	if e.size() != 2: e = [str(def.get("name", "THE CHAMPION")).to_upper(), "The Colossus is scrap, the Idol is rubble, the relics are yours, and the arena is quiet at last."]
	# first, when the fighter has one: their ending illustration, full screen, the story as its caption
	ending_pic_secs = 0.0
	var etex := UiTheme.ending_art(str(def.get("id", "")))
	if etex != null:
		ending_pic_secs = ENDING_PIC
		var pc := Control.new()
		pc.set_anchors_preset(Control.PRESET_FULL_RECT)
		pc.name = "picture"
		pc.modulate.a = 0.0
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.clip_contents = true
		ending_layer.add_child(pc)
		var im := TextureRect.new()
		im.name = "img"
		im.texture = etex
		im.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		im.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		im.set_anchors_preset(Control.PRESET_FULL_RECT)
		im.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(im)
		var cap := PanelContainer.new()
		cap.name = "caption"
		cap.add_theme_stylebox_override("panel", UiTheme.slab(Color(UiTheme.INK, 0.9), UiTheme.GOLD, 8, 22, 4))
		cap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		cap.offset_left = 150; cap.offset_right = -150; cap.offset_top = -250; cap.offset_bottom = -56
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(cap)
		var cm := MarginContainer.new()
		for side in ["left", "right"]: cm.add_theme_constant_override("margin_" + side, 36)
		for side in ["top", "bottom"]: cm.add_theme_constant_override("margin_" + side, 18)
		cap.add_child(cm)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cm.add_child(cv)
		cv.add_child(UiTheme.title(str(e[0]), 44, UiTheme.GOLD))
		var cs := _end_label(e[1], 27, Color(0.95, 0.95, 0.98))
		cs.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		cs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(cs)
	# the epilogue: P1's colour band with their action art on the left (as on the pause screen), the story on the right
	var ep := Control.new()
	ep.set_anchors_preset(Control.PRESET_FULL_RECT)
	ep.name = "epilogue"
	ep.modulate.a = 0.0
	ep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ending_layer.add_child(ep)
	var band := ColorRect.new()
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bsm := ShaderMaterial.new()
	bsm.shader = PauseScreen._band_shader()
	bsm.set_shader_parameter("base_col", FighterView.player_color(0))
	var comic := PauseScreen.tex(PauseScreen.ART_DIR + "bg_comic.png")
	bsm.set_shader_parameter("comic", comic)
	bsm.set_shader_parameter("has_comic", comic != null)
	bsm.set_shader_parameter("edge_top", 0.40)
	bsm.set_shader_parameter("edge_bot", 0.30)
	band.material = bsm
	ep.add_child(band)
	var fart := PauseScreen.fighter_splash(str(def.get("id", "")))
	if fart != null:
		var ar := TextureRect.new()
		ar.texture = fart
		ar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ar.position = Vector2(40, 40)
		ar.size = Vector2(680, 1000)
		ar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ep.add_child(ar)
	var c := CenterContainer.new()
	c.anchor_left = 0.36; c.anchor_right = 1.0; c.anchor_top = 0.0; c.anchor_bottom = 1.0
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ep.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	v.custom_minimum_size = Vector2(980, 0)
	c.add_child(v)
	var head := UiTheme.title("THE SUN IDOL CRUMBLES", 34, UiTheme.CREAM)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var nm := UiTheme.title(str(e[0]), 76, UiTheme.GOLD)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	var story := _end_label(e[1], 27, Color(0.95, 0.95, 0.98))
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size = Vector2(980, 0)
	story.add_theme_color_override("font_outline_color", UiTheme.INK)
	story.add_theme_constant_override("outline_size", 6)
	v.add_child(story)
	var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 10); v.add_child(gap)
	var secs := arcade_time / 60
	var sbox := PanelContainer.new()   # the run's numbers on a navy slab
	var ssb := UiTheme.slab(Color(0.05, 0.07, 0.18, 0.9), UiTheme.INK, 8, 22, 4)
	ssb.content_margin_left = 40; ssb.content_margin_right = 40; ssb.content_margin_top = 16; ssb.content_margin_bottom = 16
	sbox.add_theme_stylebox_override("panel", ssb)
	sbox.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(sbox)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 40)
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sbox.add_child(g)
	var end_rows := [["Time", "%d:%02d" % [secs / 60, secs % 60]], ["Continues", str(arcade_continues)],
			["Damage dealt", str(arcade_dmg)], ["KOs", str(arcade_kos)], ["Score", _commas(arcade_score)]]
	if remix or arcade_coop: end_rows.push_front(["Mode", (tr("REMIX") if remix else tr("ARCADE")) + (tr(" CO-OP") if arcade_coop else "")])
	for row in end_rows:
		var l := UiTheme.title(tr(row[0]).to_upper(), 26, Color(0.72, 0.76, 0.9)); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_constant_override("shadow_offset_y", 1)
		g.add_child(l)
		var r := UiTheme.title(row[1], 30, Color.WHITE); r.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		r.add_theme_constant_override("shadow_offset_y", 2)
		g.add_child(r)
	var rank := UiTheme.title(tr("RANK  ") + _rank(), 72, UiTheme.GOLD_HI)
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.name = "rank"
	v.add_child(rank)
	# the credits roll (starts below the screen, scrolls up once the epilogue has had its time)
	ending_roll = VBoxContainer.new()
	ending_roll.add_theme_constant_override("separation", 10)
	ending_roll.custom_minimum_size = Vector2(900, 0)
	ending_roll.visible = false
	ending_layer.add_child(ending_roll)
	for cr in CREDITS:
		if cr[1] == "":
			if cr[0] != "":   # (headings in the logo's font)
				var hl := UiTheme.title(cr[0], 52, UiTheme.GOLD)
				hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				ending_roll.add_child(hl)
			else:
				ending_roll.add_child(_end_label(cr[0], 20, Color(0.98, 0.78, 0.36)))
		else:
			ending_roll.add_child(_end_label(cr[0], 22, Color(0.65, 0.68, 0.75)))
			ending_roll.add_child(_end_label(cr[1], 30, Color.WHITE))
		var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 46); ending_roll.add_child(sp)

func _end_label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6 if size >= 40 else 0)
	return l

const ENDING_STORY := 14.0   # seconds on the epilogue before the credits roll
const CREDITS_SPEED := 70.0  # px / s

const ENDING_PIC := 9.0      # seconds on the ending illustration first (fighters that have one)
var ending_pic_secs := 0.0   # ENDING_PIC, or 0 without a picture

func _update_ending(delta: float) -> void:
	ending_t += delta
	var bg: ColorRect = ending_layer.get_node("bg")
	bg.color.a = minf(ending_t / 1.2, 0.92)
	var ep: Control = ending_layer.get_node("epilogue")
	var vs := get_viewport().get_visible_rect().size
	var pc: Control = ending_layer.get_node_or_null("picture")
	if pc != null:
		# the picture: fades in, drifts closer, its caption slides up; then it stays on, faint, behind the rest
		var img: Control = pc.get_node("img")
		img.pivot_offset = vs * 0.5
		img.scale = Vector2.ONE * (1.0 + 0.05 * minf(ending_t / ENDING_PIC, 1.6))
		var cap: Control = pc.get_node("caption")
		var ck := clampf((ending_t - 1.8) / 0.6, 0.0, 1.0)
		cap.modulate.a = ck * clampf((ending_pic_secs - ending_t) / 0.6, 0.0, 1.0)
		cap.position.y = vs.y - 250.0 + (1.0 - ease(ck, 0.3)) * 60.0
		pc.modulate.a = clampf((ending_t - 0.8) / 1.0, 0.0, 1.0) * lerpf(1.0, 0.13, clampf((ending_t - ending_pic_secs + 0.6) / 0.8, 0.0, 1.0))
	var et := ending_t - ending_pic_secs   # (the epilogue page and the credits run on this clock)
	if et < 0.0:
		ep.modulate.a = 0.0
		return
	if et < ENDING_STORY:
		ep.modulate.a = clampf((et - (0.8 if pc == null else 0.0)) / 1.0, 0.0, 1.0)
		var rk: Label = ep.find_child("rank", true, false)
		if rk != null: rk.modulate.a = clampf((et - 3.0) / 0.4, 0.0, 1.0)
		return
	ep.modulate.a = maxf(1.0 - (et - ENDING_STORY) / 1.0, 0.0)
	ending_roll.visible = true
	ending_roll.size.x = 900
	ending_roll.position = Vector2((vs.x - 900) * 0.5, vs.y - (et - ENDING_STORY - 0.5) * CREDITS_SPEED)
	if ending_roll.position.y + ending_roll.size.y < vs.y * 0.45 - 40:
		# park the last line ("thank you for playing") in the middle of the screen for a while, then leave
		ending_roll.position.y = vs.y * 0.45 - 40 - ending_roll.size.y
		if not ending_thanked:
			ending_thanked = true
			sfx.announce("thanks")
		if et > ENDING_STORY + 0.5 + (vs.y * 0.55 + 40 + ending_roll.size.y) / CREDITS_SPEED + 4.0: _leave_ending()

func _ending_input(e: InputEvent) -> void:
	var go: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed) \
		or (e is InputEventMouseButton and e.pressed)
	if not go or ending_t < 1.5: return
	if ending_t < ending_pic_secs - 0.6: ending_t = ending_pic_secs - 0.6   # picture -> epilogue page -> credits -> out
	elif ending_t < ending_pic_secs + ENDING_STORY: ending_t = ending_pic_secs + ENDING_STORY
	else: _leave_ending()

func _leave_ending() -> void:
	ending_layer.queue_free()
	ending_layer = null
	GameConfig.args = PackedStringArray()
	get_tree().change_scene_to_file("res://view/menu.tscn")

## Between stages 1 and 2 (ROUTE_ARCADE): pick one of the roads (A/D, arrows, D-pad or a click; Punch, Jump,
## Enter or A to go). The finished fight stays frozen behind the panel meanwhile.
func _open_route_choice() -> void:
	choosing_route = true
	_guard_confirm()
	route_pick = 0
	route_stick_latch.clear()
	if hud != null: hud.visible = false
	route_layer = CanvasLayer.new()
	route_layer.layer = 9
	add_child(route_layer)
	var root := Control.new()   # (holds the UI theme: gold slab cards like the stage select)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme()
	route_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = UiTheme.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	c.add_child(v)
	var title := UiTheme.title("CHOOSE YOUR ROUTE", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var row := GridContainer.new()   # ROUTE_COLS doors a row
	row.columns = ROUTE_COLS
	row.add_theme_constant_override("h_separation", 30)
	row.add_theme_constant_override("v_separation", 30)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(row)
	route_buttons.clear()
	for k in ROUTE_CHOICES.size():
		var b := Button.new()
		b.text = ""
		b.custom_minimum_size = ROUTE_CARD
		UiTheme.unskew(b)
		var img := TextureRect.new()
		img.set_anchors_preset(Control.PRESET_FULL_RECT)
		img.offset_left = 10; img.offset_top = 10; img.offset_right = -10; img.offset_bottom = -134
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tp := UiTheme.stage_card(ROUTE_CHOICES[k][0])
		if tp != "": img.texture = load(tp)
		b.add_child(img)
		var nl := UiTheme.title(tr(String(ROUTE_CHOICES[k][1])).to_upper(), 24, UiTheme.INK)
		nl.add_theme_constant_override("outline_size", 0)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		nl.offset_top = -130; nl.offset_bottom = -98
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(nl)
		var dl := UiTheme.body(ROUTE_CHOICES[k][2], 17, true)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		dl.offset_left = 16; dl.offset_right = -16; dl.offset_top = -96; dl.offset_bottom = -8
		dl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dl)
		b.focus_mode = Control.FOCUS_NONE   # (_route_input moves the pick; GUI focus moving too would double-step)
		b.pressed.connect(func(): _pick_route(k))
		b.mouse_entered.connect(func():
			route_pick = k
			_refresh_route())
		row.add_child(b)
		route_buttons.append(b)
	var hint := UiTheme.body("Move to choose, Attack or Jump to go", 22)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	_refresh_route()

func _refresh_route() -> void:
	for k in route_buttons.size():
		var b: Button = route_buttons[k]
		b.modulate = Color(1, 1, 1) if k == route_pick else Color(0.62, 0.62, 0.7)
		b.pivot_offset = b.custom_minimum_size * 0.5
		b.scale = Vector2.ONE * (1.06 if k == route_pick else 1.0)
		b.z_index = 1 if k == route_pick else 0

func _pick_route(k: int) -> void:
	if not choosing_route: return
	arcade_route[ARCADE_FFA.find(ROUTE_ARCADE)] = ROUTE_CHOICES[k][0]
	choosing_route = false
	overlay_closed_ms = Time.get_ticks_msec()
	if hud != null: hud.visible = true
	route_layer.queue_free()
	route_layer = null
	sfx.play("pickup", 0.0, 0.0)
	_new_round()

func _route_input(e: InputEvent) -> void:
	var step := 0
	var go := false
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_A, KEY_LEFT: step = -1
			KEY_D, KEY_RIGHT: step = 1
			KEY_W, KEY_UP: step = -ROUTE_COLS
			KEY_S, KEY_DOWN: step = ROUTE_COLS
			KEY_J, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_KP_0, KEY_KP_1: go = true
		if e.physical_keycode in [LocalInput.kb[0][4], LocalInput.kb[0][6], LocalInput.kb[1][4], LocalInput.kb[1][6]]: go = true
		if e.physical_keycode in [LocalInput.kb[0][2], LocalInput.kb[1][2]]: step = -1
		if e.physical_keycode in [LocalInput.kb[0][3], LocalInput.kb[1][3]]: step = 1
	if e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_DPAD_LEFT: step = -1
			JOY_BUTTON_DPAD_RIGHT: step = 1
			JOY_BUTTON_DPAD_UP: step = -ROUTE_COLS
			JOY_BUTTON_DPAD_DOWN: step = ROUTE_COLS
			JOY_BUTTON_A, JOY_BUTTON_X, JOY_BUTTON_START: go = true
	# the stick: one card per flick; it has to come back under 0.3 before it moves the pick again
	if e is InputEventJoypadMotion and (e.axis == JOY_AXIS_LEFT_X or e.axis == JOY_AXIS_LEFT_Y):
		var ax: int = e.axis
		var v: float = e.axis_value
		if absf(v) < 0.3: route_stick_latch[ax] = false
		elif absf(v) > 0.6 and not route_stick_latch.get(ax, false):
			route_stick_latch[ax] = true
			step = signi(int(signf(v))) * (1 if ax == JOY_AXIS_LEFT_X else ROUTE_COLS)
	if step != 0:
		if route_pick + step >= 0 and route_pick + step < ROUTE_CHOICES.size(): route_pick += step
		_refresh_route()
	if go: _pick_route(route_pick)

func _apply_arcade_levels() -> void:
	if adventure != null:   # ADVENTURE: each node has its CPU level (a boss fight's seat 1 is your ally)
		for p in bots:
			bots[p].level = clampf(adventure.cpu_level(p) + (COOP_FOE_BONUS if adv_coop and adventure.boss_kind() == "" else 0.0), 0.15, 0.95)
			bots[p].shy_of = adventure.cpu_shy(p)   # (the free-for-alls: CPUs a little shy of ganging up on P1)
		return
	if not daily.is_empty():   # the Daily Brawl's own CPU ramp (the same for everyone)
		for p in bots: bots[p].level = float(daily["levels"][clampi(survival_wins, 0, daily["levels"].size() - 1)])
		return
	if survival:
		for p in bots: bots[p].level = clampf(0.35 + survival_wins * 0.05 + [-0.15, 0.0, 0.1][clampi(GameConfig.rules_cpu, 0, 2)], 0.15, 0.95)
		return
	if quick_fight:   # Easy CPUs that don't all go after P1 first
		for p in bots:
			bots[p].level = QUICK_CPU_LEVEL
			bots[p].shy_of = {0: QUICK_SHY}
		return
	if arcade_stage <= 0: return
	var lv: float = ARCADE_LEVELS[clampi(arcade_stage - 1, 0, ARCADE_LEVELS.size() - 1)]   # (the Idol uses the last)
	# the Arcade difficulty shifts the whole ramp: foes weaker on Easy, stronger on Hard; in the co-op fights the CPU
	# is your ally, so there it goes the other way (a better ally on Easy)
	var shift: float = ARCADE_DIFF_SHIFT[clampi(GameConfig.arcade_diff, 0, 2)]
	var ally := arcade_stage in [GAUNTLET_ARCADE, BOSS_ARCADE, FINAL_ARCADE]
	if remix:   # the Remix has its own sharper ramp (the prompt's difficulty doesn't touch it)
		lv = REMIX_LEVELS[clampi(arcade_stage - 1, 0, REMIX_LEVELS.size() - 1)]
		shift = 0.0
	if arcade_coop and not ally and slots[1]["kind"] == "human": lv += COOP_FOE_BONUS   # two people against them
	lv = clampf(lv - shift if ally else lv + shift, 0.15, 0.95)
	var shy := 0   # (the Remix keeps its CPUs sharp: no mercy there)
	if not remix and not ally:
		shy = maxi(int(ARCADE_SHY[clampi(arcade_stage - 1, 0, ARCADE_SHY.size() - 1)]) + int(ARCADE_DIFF_SHY[clampi(GameConfig.arcade_diff, 0, 2)]), 100)
	for p in bots:
		bots[p].level = lv
		bots[p].shy_of = {}
		if shy > 100:
			for q in slots.size():
				if q == 0 or slots[q]["kind"] == "human": bots[p].shy_of[q] = shy   # (P1 always: tests/arcade_probe.gd drives it with a CPU)

## Local input for one seat this tick (humans and CPUs).
func local_input_for(p: int, s: SimState) -> int:
	if slots[p]["kind"] == "cpu":
		return bots[p].next_input(s)
	if slots[p]["kind"] == "dummy":
		if lab != null: return lab.dummy_input(s, _dummy_input(p, s), _p1_raw)
		return _dummy_input(p, s)
	var raw := HoldAssist.filter(p, LocalInput.read_slot(p), s)   # (Options > ACCESSIBILITY > HOLD TO GET UP)
	if p == 0 and lab != null:
		_p1_raw = raw
		return lab.p1_input(raw)
	return raw

## The training dummy: stands still, hops, paces, or fights back like a CPU.
func _dummy_input(p: int, s: SimState) -> int:
	match dummy_mode:
		1: return D.IN_JUMP if s.frame % 70 == 0 else 0
		2: return D.IN_LEFT if (s.frame / 100) % 2 == 0 else D.IN_RIGHT
		3:
			if lab != null: bots[p].level = GameConfig.CPU_LEVELS[clampi(lab.cpu_level, 0, 2)]   # (the dummy's CPU level, Training's Dummy page)
			return bots[p].next_input(s)
	return 0

## The Daily Brawl's party mode for the fight on now (Progress.daily_party; 0: a normal fight).
func _daily_party() -> int:
	return 0 if daily.is_empty() else Progress.daily_party(daily, mini(survival_wins, Progress.DAILY_FIGHTS - 1))

## What the fight on now adds to the Daily Brawl's score so far: P1's damage, KOs and (a party fight) points.
func _daily_fight_score(s: SimState) -> int:
	return s.stat_dmg[0] * SCORE_PER_DMG + s.stat_kos[0] * SCORE_PER_KO + (Sim.party_points(s, 0) * SCORE_PER_PT if Sim.party_on(s) else 0)

func _survival_over() -> void:
	if not daily.is_empty():   # the Daily Brawl is over: cleared (all its fights won) or lost (Survival's records untouched)
		var cleared := survival_wins >= Progress.DAILY_FIGHTS
		if not cleared and state != null: arcade_score += _daily_fight_score(state)
		survival_new_best = arcade_score > Progress.daily_best(daily["date"])
		if sfx.log_events: print("[daily] over: ", survival_wins, " wins, score ", arcade_score, " cleared=", cleared)
		if not demo and Progress.p1_counts(slots[0]["kind"]):
			Progress.event("daily_result", {"date": daily["date"], "fid": daily["fid"], "score": arcade_score, "cleared": cleared, "wins": survival_wins})
		survival_over_at = t
		if hud != null: hud.results.visible = false
		sfx.announce("perfect" if cleared else "game_over", true)
		return
	if not demo and Progress.p1_counts(slots[0]["kind"]):
		Progress.event("survival_over", {"fid": FighterDB.defs[slots[0]["char"]]["id"], "wins": survival_wins, "diff": GameConfig.rules_cpu})
	survival_over_at = t
	if sfx.log_events: print("[survival] over after ", survival_wins, " wins")
	survival_new_best = survival_wins > GameConfig.survival_best
	if survival_new_best:
		GameConfig.survival_best = survival_wins
		GameConfig.save_settings()
	if hud != null: hud.results.visible = false
	sfx.announce("game_over", true)
	if survival_new_best: sfx.announce("new_record", false)

# ---------------------------------------------------------------- ADVENTURE (view/adventure.gd, view/adventure_map.gd)
## The run opens on its map; the fights come from the nodes picked there (fight_chosen -> _adv_start_fight).
func _adv_begin() -> void:
	if not demo and Progress.p1_counts(str(slots[0]["kind"])):
		Progress.event("adventure_start", {"fid": str(FighterDB.defs[adventure.p1_char]["id"]), "seed": adventure.seed})
	_adv_show_map()
	adv_map.show_map()

func _adv_show_map() -> void:
	if adv_map == null:
		adv_map = AdventureMap.new()
		adv_map.counts = not demo and Progress.p1_counts(str(slots[0]["kind"]))
		adv_map.auto = OS.get_environment("ADV_AUTO") == "1"   # (tests set it too: a CPU stand-in takes every screen's default)
		add_child(adv_map)
		adv_map.setup(adventure)
		adv_map.fight_chosen.connect(_adv_start_fight)
		adv_map.leave.connect(_adv_leave)
	adv_map.visible = true
	if hud != null: hud.visible = false
	ff_on = false
	slowmo_until = 0
	Engine.time_scale = 1.0
	if sfx != null: sfx.music("menu")

func _adv_start_fight() -> void:
	adv_map.visible = false
	overlay_closed_ms = Time.get_ticks_msec()
	if hud != null: hud.visible = true
	adv_ko_ticks = 0
	_new_round()

## An Adventure fight is over (won: P1 or the boss-fight ally won it).
func _adv_fight_over(won: bool, hp_left: int, f_kos: int, f_dmg: int, ticks: int) -> void:
	adv_ko_ticks = 0
	if sfx != null and sfx.log_events: print("[adventure] node ", adventure.path.size(), " won=", won, " hp=", hp_left, " kos=", f_kos, " dmg=", f_dmg)
	_adv_show_map()
	_guard_confirm()   # (VICTORY / the relic pick / the summary come up under fingers still mashing)
	if won: adv_map.show_after_fight(adventure.fight_won(hp_left, f_kos, f_dmg, ticks))
	else: adv_map.show_lost(adventure.fight_lost(f_kos, f_dmg, ticks))

## Adventure free-for-alls end once P1 has been down a moment (no waiting for the CPUs to finish each other off).
## Boss fights go on: the ally may still win them.
func _adv_check_ko(_dmg_before: int, _kos_before: int, _ticks: int) -> bool:
	var partner_up: bool = adv_coop and state.fighters.size() > 1 and state.fighters[1][D.F_ACTIVE] == 1 and state.fighters[1][D.F_HP] > 0
	if Boss.active(state) or state.round_over > 0 or replaying or state.fighters[0][D.F_HP] > 0 or partner_up:   # (co-op: the partner fights on, and can pick P1 back up)
		adv_ko_ticks = 0
		return false
	adv_ko_ticks += 1
	if adv_ko_ticks < 100: return false
	_adv_fight_over(false, 0, state.stat_kos[0], state.stat_dmg[0], state.fight_timer)
	return true

## The summary's buttons: the same seed again, a new run (same fighter), or the main menu.
func _adv_leave(where: String) -> void:
	Engine.time_scale = 1.0
	if where == "same_seed" or where == "new_run":
		var a := ["--local", "--adventure", "--p1=%d" % adventure.p1_char]
		if where == "same_seed": a.append("--adventure-seed=%d" % adventure.seed)
		if adv_coop: a.append_array(["--coop", "--p2=%d" % int(slots[1]["char"])])
		for x in GameConfig.args:
			if String(x).begins_with("--costumes="): a.append(String(x))
		GameConfig.args = PackedStringArray(a)
		get_tree().change_scene_to_file("res://view/main.tscn")
		return
	_leave_to_title()

## The HUD line and the fight card during an Adventure fight.
func _adv_hud() -> void:
	if state == null or adventure.at < 0: return
	var n := adventure.node()
	var type: int = int(n["type"])
	var tw := adventure.twist()
	var what: String = Adventure.TYPE_NAMES[type]
	if type == Adventure.N_BOSS: what = "BOSS: THE BRASS COLOSSUS"
	elif type == Adventure.N_FINAL: what = "FINAL BOSS: THE ECLIPSE IDOL"
	var live := adventure.score + state.stat_dmg[0] * Adventure.SCORE_PER_DMG + state.stat_kos[0] * Adventure.SCORE_PER_KO
	hud.set_note(tr("ADVENTURE   NODE %d / %d   |   %s%s   |   COINS %d   |   SCORE %s") % [adventure.path.size(), Adventure.ROWS, tr(what),
		("  ·  " + tr(str(tw[1]))) if not tw.is_empty() and type != Adventure.N_FINAL else "", adventure.coins, _commas(live)])
	if state.round_over == 0 and _round_card(state):
		hud.banner.text = "FINAL BOSS!" if type == Adventure.N_FINAL else ("BOSS!" if type == Adventure.N_BOSS else ("ELITE!" if type == Adventure.N_ELITE else (str(tw[1]) if not tw.is_empty() else "FIGHT!")))
		hud.banner.modulate = Color(1, 0.85, 0.4)

## Combo read-out for Training: hits and damage since the dummy was last in neutral, best so far.
func _training_track() -> void:
	var d: PackedInt32Array = state.fighters[1]
	var hp: int = d[D.F_HP]
	if hp < tr_prev_hp:
		if not tr_live:
			tr_live = true
			tr_hits = 0
			tr_dmg = 0
		tr_hits += 1
		tr_dmg += tr_prev_hp - hp
	var neutral: bool = d[D.F_GROUNDED] == 1 and d[D.F_HITSTUN] == 0 and d[D.F_STATE] in [D.S_IDLE, D.S_RUN]
	if tr_live and neutral:
		tr_live = false
		tr_best = maxi(tr_best, tr_dmg)
		tr_last = (tr("%d hit  %d damage") if tr_hits == 1 else tr("%d hits  %d damage")) % [tr_hits, tr_dmg]
		if sfx != null and sfx.log_events: print("[training] combo ", tr_last, "  best ", tr_best)
	tr_prev_hp = hp
	if hud == null: return
	var now := ((tr("COMBO  %d hit  %d damage") if tr_hits == 1 else tr("COMBO  %d hits  %d damage")) % [tr_hits, tr_dmg]) if tr_live else (tr("Last: ") + tr_last if tr_last != "" else tr("Hit the dummy!"))
	hud.set_note((tr("TRAINING   Dummy: %s   |   %s   |   Best: %d   (Start: options)") if LocalInput.seat_uses_pad(0) else tr("TRAINING   Dummy: %s   |   %s   |   Best: %d   (Esc: options)")) % [tr(DUMMY_MODES[dummy_mode]), now, tr_best])

## A spot `dist` mm from P1 (towards the dummy first, then round P1) on P1's own floor: not up on a table or inside a
## block. Falls back to the first spot tried. (The same idea as the lesson's own placing.)
func _spot_beside_p1(dist: int) -> Vector3i:
	var f0: PackedInt32Array = state.fighters[0]
	var d: PackedInt32Array = state.fighters[1]
	var base := atan2(float(d[D.F_X] - f0[D.F_X]), float(d[D.F_Z] - f0[D.F_Z]))
	var floor_y: int = maxi(Stage.surface_below(state, f0[D.F_X], f0[D.F_Z], f0[D.F_Y] + 300), 0)   # (P1 may be mid-jump)
	var h := Stage.half(state) - 600
	# first pass: open sky above (no block top over the spot, so never inside one); then the lesson's rule (P1's level)
	for pass_n in 2:
		for r in [dist, dist * 2 / 3, dist * 3 / 2]:
			for k in 8:
				var a := base + (PI / 4.0) * float((k + 1) / 2) * (1.0 if k % 2 == 1 else -1.0)
				var x: int = clampi(f0[D.F_X] + int(sin(a) * r), -h, h)
				var z: int = clampi(f0[D.F_Z] + int(cos(a) * r), -h, h)
				var y: int = maxi(Stage.surface_below(state, x, z, floor_y + 1500), 0)
				if absi(y - floor_y) >= 300: continue
				if pass_n == 0 and absi(maxi(Stage.surface_below(state, x, z, 1000000), 0) - y) >= 300: continue
				return Vector3i(x, y, z)
	return Vector3i(f0[D.F_X], floor_y, f0[D.F_Z])

## Training only (the pause menu's "Clobber Mode now", and the HOW TO PLAY lesson): every stone to P1, from the
## dummy too, and P1 goes into Clobber Mode. Nothing if either of them is in it already.
func _training_give_stones() -> void:
	if not training or state == null: return
	var f0: PackedInt32Array = state.fighters[0]
	if f0[D.F_PC] == 0 and state.fighters[1][D.F_PC] == 0:
		for g in D.STONE_COUNT:
			var st: PackedInt32Array = state.stones[g]
			st[D.G_STATE] = D.GS_HELD
			st[D.G_OWNER] = 0
		state.fighters[1][D.F_STONES] = 0
		f0[D.F_STONES] = (1 << D.STONE_COUNT) - 1
		Sim._begin_power_change(state, 0, f0)

# ---------------------------------------------------------------- TRAINING TOOLS (view/training_lab.gd)
## Training (not the lesson): the tools and their overlay, once per scene (they keep their settings over restarts).
func _lab_setup() -> void:
	if lab != null: return
	lab = TrainingLab.new()
	var def: Dictionary = FighterDB.defs[int(slots[0]["char"])]
	lab.setup(def, Progress.trials_mask(str(def["id"])))
	lab.cpu_level = clampi(GameConfig.rules_cpu, 0, 2)
	if no_hud: lab.info = false
	if "--lab-centre" in OS.get_cmdline_user_args(): _lab_reset.call_deferred("centre")   # (debug / screenshots: start face to face)
	lab_ui = CanvasLayer.new()
	lab_ui.name = "TrainingOverlay"
	lab_ui.layer = 4   # over the HUD, under the pause menu (10)
	add_child(lab_ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	lab_ui.add_child(root)
	for side in 2:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.04, 0.05, 0.14, 0.72), Color(1, 1, 1, 0.25), 2, 10, 0))
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if side == 0:
			pc.anchor_left = 0.0; pc.anchor_right = 0.0
			pc.offset_left = 24
		else:
			pc.anchor_left = 1.0; pc.anchor_right = 1.0
			pc.offset_left = -24; pc.offset_right = -24
			pc.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		pc.anchor_top = 0.22; pc.anchor_bottom = 0.22
		root.add_child(pc)
		var l := Label.new()
		l.add_theme_font_size_override("font_size", UiTheme.fs(19))
		l.add_theme_color_override("font_color", UiTheme.CREAM)
		l.add_theme_constant_override("outline_size", 0)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # (translated piece by piece already)
		pc.add_child(l)
		lab_panels.append(pc)
		lab_texts.append(l)
	_lab_refresh()

## After each Training step: a finished trial is saved (Progress: "Trial Run" for all of a fighter's), the overlay.
func _lab_after_step() -> void:
	lab.post_step(state)
	if lab.just_done >= 0:
		if sfx != null:
			sfx.play("pickup", 0.0, 0.0)
			if sfx.log_events: print("[training] trial done ", lab.fid, " #", lab.just_done)
		if not demo and Progress.p1_counts(str(slots[0]["kind"])):
			Progress.event("training_trial", {"fid": lab.fid, "trial": lab.just_done, "count": lab.trials.size()})
		if hud != null:
			hud.banner.text = tr("TRIAL CLEAR!")
			hud.banner.modulate = Color(0.55, 1.0, 0.6)
		# on to the next one not yet done
		for k in lab.trials.size():
			var i := (lab.just_done + 1 + k) % lab.trials.size()
			if lab.trials_done & (1 << i) == 0:
				lab.select_trial(i)
				break
	if Engine.get_physics_frames() % 3 == 0 or lab.just_done >= 0: _lab_refresh()

func _lab_refresh() -> void:
	if lab_ui == null or state == null: return
	var on: bool = lab.info and pause_menu == null and photo == null
	lab_panels[0].visible = on
	lab_panels[1].visible = on and not lab.trials.is_empty()
	if lab_panels[0].visible: lab_texts[0].text = "\n".join(lab.info_lines(state))
	if lab_panels[1].visible: lab_texts[1].text = "\n".join(lab.trial_lines())

func _lab_reset(where: String) -> void:
	if lab == null or state == null: return
	TrainingLab.reset_positions(state, where)
	tr_live = false
	_lab_refresh()

## Training hotkeys: F2 info, F3 drive the dummy, F4 record / stop, F6 playback, F7 / F8 reset to the centre / wall.
func _lab_key(k: int) -> void:
	if lab == null or pause_menu != null or state == null: return
	match k:
		KEY_F2: lab.info = not lab.info
		KEY_F3: lab.control = not lab.control
		KEY_F4:
			if lab.rec_mode == TrainingLab.REC_ON: lab.stop_recording()
			else: lab.start_recording()
		KEY_F6: lab.toggle_playback()
		KEY_F7: _lab_reset("centre")
		KEY_F8: _lab_reset("wall")
	_lab_refresh()

## Pause pages: "dummy" (its settings, driving it, record & playback) and "trials" (pick one, see what's done).
func _show_lab_page(v: VBoxContainer, page: String, focus_i := 0) -> void:
	if _pause_sub != page: _pause_enter_sub(page)
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var title := Label.new()
	title.text = tr("DUMMY SETTINGS") if page == "dummy" else tr("COMBO TRIALS")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(0.98, 0.78, 0.36))
	v.add_child(title)
	var rows := []   # [text, callable]
	if page == "dummy":
		rows.append([tr("Stance: ") + tr(DUMMY_MODES[dummy_mode]), func(): dummy_mode = (dummy_mode + 1) % DUMMY_MODES.size()])
		rows.append([tr("CPU level: ") + tr(GameConfig.CPU_NAMES[lab.cpu_level]) + ("" if dummy_mode == 3 else tr(" (for Fight back)")), func(): lab.cpu_level = (lab.cpu_level + 1) % 3])
		rows.append([tr("Shield block: ") + tr(TrainingLab.GUARDS[lab.guard]), func(): lab.guard = (lab.guard + 1) % TrainingLab.GUARDS.size()])
		rows.append([tr("Wake-up: ") + tr(TrainingLab.WAKEUPS[lab.wakeup]), func(): lab.wakeup = (lab.wakeup + 1) % TrainingLab.WAKEUPS.size()])
		rows.append([tr("Stones held: ") + tr(TrainingLab.STONE_OPTS[lab.stones]), func(): lab.stones = (lab.stones + 1) % TrainingLab.STONE_OPTS.size()])
		var ik: int = TrainingLab.ITEMS[lab.item]
		rows.append([tr("Item: ") + (tr(TrainingLab.item_title(ik)) if ik != 0 else tr("None")), func(): lab.item = (lab.item + 1) % TrainingLab.ITEMS.size()])
		var fk := func(k: String) -> String: return "" if LocalInput.seat_uses_pad(0) else "  (" + k + ")"   # (the keyboard's shortcut, for a keyboard player)
		rows.append([tr("Control dummy: ") + (tr("On") if lab.control else tr("Off")) + fk.call("F3"), func(): lab.control = not lab.control])
		if lab.rec_mode == TrainingLab.REC_ON:
			rows.append([tr("Stop recording") + fk.call("F4"), func(): lab.stop_recording()])
		else:
			rows.append([tr("Record dummy (10 s)") + fk.call("F4"), func():
				lab.start_recording()
				_close_pause()])
		rows.append([(tr("Playback: ") + (tr("On") if lab.rec_mode == TrainingLab.REC_PLAY else tr("Off")) + fk.call("F6")) if not lab.rec.is_empty() else tr("Playback: nothing recorded yet"), func(): lab.toggle_playback()])
	else:
		var def: Dictionary = FighterDB.defs[int(slots[0]["char"])]
		var sub := Label.new()
		var n_done := 0
		for i in lab.trials.size():
			if lab.trials_done & (1 << i): n_done += 1
		sub.text = (tr("%s: %d / %d done") % [tr(str(def["name"])), n_done, lab.trials.size()]) + "   ·   " + tr("All of them: the challenge \"Trial Run\"")
		sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_size_override("font_size", UiTheme.fs(20))
		v.add_child(sub)
		for i in lab.trials.size():
			var t: Dictionary = lab.trials[i]
			var mark := "✓ " if lab.trials_done & (1 << i) else ""
			var pick := i
			rows.append([mark + (tr("Trial %d: ") % (i + 1)) + TrainingLab.trial_title(t) + ("   ◆" if i == lab.trial else ""), func():
				lab.select_trial(pick)
				lab.info = true
				_close_pause()])
	var btns: Array[Button] = []
	for r in rows:
		var b := Button.new()
		b.text = String(r[0]).to_upper()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(640, 50)
		b.add_theme_font_size_override("font_size", UiTheme.fs(22))
		var act: Callable = r[1]
		var idx := btns.size()
		b.pressed.connect(func():
			act.call()
			if pause_menu != null and _pause_sub == page: _show_lab_page.call_deferred(v, page, idx))
		v.add_child(b)
		btns.append(b)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(0, 50)
	back.add_theme_font_size_override("font_size", UiTheme.fs(22))
	back.pressed.connect(_pause_back)
	v.add_child(back)
	btns.append(back)
	btns[clampi(focus_i, 0, btns.size() - 1)].grab_focus.call_deferred()

# ---------------------------------------------------------------- end of a Versus match
## True on the last frame of a match's deciding round (Versus, local or online): this round's winner reaches
## MATCH_WINS. The next sim step would start another round, so local play and NetSession stop stepping here.
## Online it's the same frame on every peer (it depends only on the simulated state, 240 frames after the
## KO, long past anything a rollback can change).
func match_point(s: SimState) -> bool:
	if s == null or s.round_over < Sim.ROUND_END_HOLD or s.winner < 0 or s.winner >= s.wins.size(): return false
	if not _match_mode(s): return false
	return s.wins[s.winner] + 1 >= match_wins()

## The round that decides a match goes into RECORDS here: the fight holds on its last frame for the after-match
## menu (match_point), so the round never ends the usual way and on_tick's round-end record never sees it. Before
## 2026-11-27 that left a QUICK FIGHT (one round) out of RECORDS altogether, so "New here? Start here!" and the
## first-fight controls card came back on every launch, and every Versus match was one round short.
## (Called once per decided match: where match_menu_at is first set. A rematch is a new match and records again.)
func _record_deciding_round() -> void:
	if state == null: return
	if demo or training or replaying or slots[0]["kind"] != "human" or Boss.active(state) or Mobs.active(state): return
	var won: bool = state.winner == 0 or Sim._ally(state, 0, state.winner)
	GameConfig.record_fight(FighterDB.defs[slots[0]["char"]]["id"], won, state.stat_dmg[0], state.stat_kos[0])

## Rounds to win a match: MATCH_WINS, or one for a QUICK FIGHT.
func match_wins() -> int:
	return 1 if quick_fight else MATCH_WINS

## A fight played as a match of rounds (first to MATCH_WINS): Versus, local or online. Not Arcade, Survival,
## Training or the boss / gauntlet fights (one round each), nor the demo.
func _match_mode(s: SimState) -> bool:
	if s == null or arcade_stage > 0 or survival or training or demo or Boss.active(s) or Mobs.active(s) or adventure != null: return false
	return true

## Every frame: while a decided match is on screen, keep the after-match menu up in the results panel (hud.setup()
## clears it on a replay or a new challenger, so it's rebuilt when its buttons are gone) and the focus on it.
func _update_match_menu() -> void:
	if hud == null or no_hud or state == null or replaying: return   # (during a replay it comes back afterwards)
	if not match_point(state) or (net != null and not net.started):   # (online: back in the lobby)
		match_menu_at = -1.0
		match_buttons = []
		return
	if match_menu_at < 0.0:
		match_menu_at = t
		_guard_confirm()
		_book_session(state)   # (once per decided match: the session scoreboard)
		_record_deciding_round()
	if match_buttons.is_empty() or not is_instance_valid(match_buttons[0]):
		var choices: Array = _first_match_choices() if first_match else (_quick_choices() if quick_fight else _match_choices())
		var labels: Array = []
		for c in choices: labels.append(c[0])
		var head := tr("%s WINS THE MATCH!") % _winners_name(state)
		var lines: Array = _match_awards(state)
		if first_match:
			var won: bool = state.winner == 0 or Sim._ally(state, 0, state.winner)
			head = "YOU WON YOUR FIRST MATCH!" if won else "GOOD FIGHT! THE CPU TOOK THIS ONE"
			lines = [["WHAT TO TRY NEXT", UiTheme.GOLD_HI, 22],
				"ARCADE: fight your way through the stages to two bosses",
				"VERSUS: up to four players, pads or keyboards",
				"TRAINING: practise combos on a dummy"]
		else:
			lines.append([_session_line(state), Color(0.8, 0.88, 1.0), 19])
		if net != null and not net.is_host: head = "Waiting for the host…   (MAIN MENU to leave)"
		# the table above the awards: the whole match's totals (finished rounds + this one), as the awards count them
		var td := PackedInt32Array([0, 0, 0, 0]); var tk := PackedInt32Array([0, 0, 0, 0]); var ti := PackedInt32Array([0, 0, 0, 0])
		for p in mini(4, state.fighters.size()):
			td[p] = mt_dmg[p] + state.stat_dmg[p]
			tk[p] = mt_kos[p] + state.stat_kos[p]
			ti[p] = mt_items[p] + state.stat_items[p]
		var tp := PackedInt32Array()
		if Sim.party_on(state):
			tp = Hud._round_pts(state)
			for p in 4: tp[p] += mt_pts[p]
		hud.show_match_totals(state, state.wins, td, tk, ti, tp)
		match_buttons = hud.show_match_menu(head, labels, lines)
		if sfx != null and sfx.log_events: print("[match] %s | %s" % [head, " | ".join(lines.map(func(l): return str(l[0]) if l is Array else str(l)))])
		for i in match_buttons.size():
			var cb: Callable = choices[i][1]
			(match_buttons[i] as Button).pressed.connect(cb)
	var ready: bool = t - match_menu_at > CONFIRM_GRACE   # (not the button still being mashed as the round ended)
	for b in match_buttons: (b as Button).disabled = not ready
	if ready and pause_menu == null:
		var fo: Control = get_viewport().gui_get_focus_owner()
		if fo == null or not match_buttons.has(fo): (match_buttons[0] as Button).grab_focus()

## [label, action] for each after-match button. Online only the host can call a rematch.
func _match_choices() -> Array:
	if net != null:
		var out: Array = []
		if net.is_host: out.append(["REMATCH", Callable(net, "request_rematch")])
		if net.is_host: out.append(["BACK TO LOBBY", Callable(net, "request_lobby")])
		out.append(["MAIN MENU", _leave_to_title])
		return out
	return [["REMATCH", _rematch], ["CHANGE FIGHTERS", _back_to_menu.bind("select")],
		["CHANGE STAGE", _back_to_menu.bind("stage")], ["MAIN MENU", _leave_to_title]]

## After a QUICK FIGHT: the same again in one press (same fighters, stage and rules), a fresh one (new stage and
## CPUs), or the Versus fighter select with this line-up.
func _quick_choices() -> Array:
	return [["REMATCH", _rematch], ["NEW QUICK FIGHT", _new_quick_fight], ["CHANGE FIGHTER", _back_to_menu.bind("quick")],
		["MAIN MENU", _leave_to_title]]

## The first QUICK FIGHT's controls card (--first-hint): top left, under the timer row, for HINT_SECONDS once the
## line-up splash is gone; it never takes input and fades out. Button names follow P1's device as it's used.
func _update_hint(delta: float) -> void:
	if hint_layer == null:
		if hint_t >= HINT_SECONDS or Time.get_ticks_msec() < vs_until or state.round_no != 0: return
		if intro != null and intro.busy(): return   # (one card at a time: a first-time card goes first)
		hint_layer = CanvasLayer.new()
		hint_layer.layer = 6
		add_child(hint_layer)
		var pc := PanelContainer.new()
		var sb := UiTheme.box(Color(0.04, 0.05, 0.14, 0.8), UiTheme.GOLD, 3, 14, 0)
		sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 10; sb.content_margin_bottom = 12
		pc.add_theme_stylebox_override("panel", sb)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.position = Vector2(28, 150)
		pc.custom_minimum_size = Vector2(600, 0)
		hint_layer.add_child(pc)
		hint_label = RichTextLabel.new()
		hint_label.bbcode_enabled = true
		hint_label.fit_content = true
		hint_label.scroll_active = false
		hint_label.custom_minimum_size = Vector2(600, 0)
		hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_label.add_theme_font_override("normal_font", UiTheme.font())
		hint_label.add_theme_font_size_override("normal_font_size", 24)
		hint_label.add_theme_color_override("default_color", UiTheme.CREAM)
		hint_label.add_theme_color_override("font_outline_color", UiTheme.INK)
		hint_label.add_theme_constant_override("outline_size", 6)
		hint_label.add_theme_constant_override("line_separation", 4)
		pc.add_child(hint_label)
		hint_t = 0.0
		pc.modulate.a = 0.0
	if get_tree().paused: return
	hint_t += delta
	var pc: Control = hint_label.get_parent()
	pc.modulate.a = clampf(minf(hint_t / 0.4, (HINT_SECONDS - hint_t) / 1.0), 0.0, 1.0)
	if hint_t >= HINT_SECONDS:
		hint_layer.queue_free()
		hint_layer = null
		hint_label = null
		quick_hint = false
		return
	if int(hint_t * 2.0) != int((hint_t - delta) * 2.0) or hint_label.text == "": hint_label.text = _hint_text()

## The controls card's lines in P1's own buttons (keyboard keys, or the pad family's names).
func _hint_text() -> String:
	var k := func(a: int) -> String: return "[color=#ffd75e]%s[/color]" % LocalInput.button_label(0, a).replace("[", "[lb]")
	var mv: String
	if LocalInput.seat_uses_pad(0): mv = "[color=#ffd75e]%s[/color]" % tr("stick / D-pad")
	else: mv = "[color=#ffd75e]%s[/color]" % " ".join([LocalInput.button_label(0, 0), LocalInput.button_label(0, 2), LocalInput.button_label(0, 1), LocalInput.button_label(0, 3)])
	var lines := PackedStringArray()
	lines.append("[color=#ffe070][font_size=20]%s[/font_size][/color]" % (tr("CONTROLS (%s)") % LocalInput.device_name(0)))
	lines.append(tr("%s move") % mv)
	lines.append(tr("%s attack   ·   %s jump") % [k.call(LocalInput.ACT_ATTACK), k.call(LocalInput.ACT_JUMP)])
	lines.append(tr("%s action: pick up, grab, throw") % k.call(LocalInput.ACT_ACTION))
	lines.append(tr("Grab all 3 glowing stones: %s!") % tr(UiTheme.TERM_MODE).to_upper())
	return "\n".join(lines)

func _new_quick_fight() -> void:
	GameConfig.args = PackedStringArray(["--local", "--quick", "--p1=%d" % int(slots[0]["char"]), "--solo", "--stage=-1"])
	get_tree().change_scene_to_file("res://view/main.tscn")

## After FIGHT YOUR FIRST MATCH: where to go next (the menu opens on that mode; Arcade asks its difficulty first).
func _first_match_choices() -> Array:
	return [["ARCADE", _menu_mode.bind("arcade")], ["VERSUS", _menu_mode.bind("versus")],
		["TRAINING", _menu_mode.bind("training")], ["REMATCH", _rematch], ["MAIN MENU", _leave_to_title]]

func _menu_mode(id: String) -> void:
	GameConfig.menu_return = "mode:" + id
	GameConfig.args = PackedStringArray()
	get_tree().change_scene_to_file("res://view/menu.tscn")

## HOW TO PLAY's last step: FIGHT YOUR FIRST MATCH (tutorial.gd calls this): one Easy CPU in Clocktower Square.
func _start_first_match() -> void:
	# the first opponent: a middle-of-the-road fighter (Sir Snapdragon, or Zazzy for a Snapdragon player), not a random heavy
	var foe: int = int(FighterDB.by_id.get("snapdragon", 1))
	if foe == int(slots[0]["char"]): foe = int(FighterDB.by_id.get("zazzy", 0))
	GameConfig.args = PackedStringArray(["--local", "--first-match", "--p1=%d" % int(slots[0]["char"]), "--p2=%d" % foe, "--solo", "--seats=2", "--stage=%d" % FIRST_MATCH_STAGE])
	get_tree().change_scene_to_file("res://view/main.tscn")

# ---------------------------------------------------------------- match tallies: awards and the session scoreboard
## View-side tallies for the after-match awards, read from the states shown (local and online; not replays).
## s.stat_* only cover the round in progress, so finished rounds are added up here.
var mt_round := -1
var mt_dmg := PackedInt32Array([0, 0, 0, 0])      # finished rounds of this match
var mt_kos := PackedInt32Array([0, 0, 0, 0])
var mt_items := PackedInt32Array([0, 0, 0, 0])
var mt_pts := PackedInt32Array([0, 0, 0, 0])       # (a party mode's points, whole points)
## The VS splash's line for each party mode (Sim.PARTY_*).
const PARTY_HOW := ["", "Stone Keeper: a point a second for each stone you hold", "King of the Hill: hold the ring alone for 2 points a second",
	"Bomb Tag: hit someone to pass the bomb, score while you don't have it"]
var mt_perfect := PackedInt32Array([0, 0, 0, 0])  # perfect starts
var mt_untouched := [false, false, false, false]  # won a round without losing any life
var mt_comeback := [false, false, false, false]   # won a round from under COMEBACK_LIFE, or after trailing in rounds
var mt_trailed := [false, false, false, false]    # someone else had more round wins at some point
var mt_last := []                                 # [dmg, kos, items, wins] as last seen in the round in progress
var mt_low := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])   # this round's lowest life (fraction)
var mt_start_seen := [false, false, false, false]  # this round's perfect start counted
const COMEBACK_LIFE := 0.2

func _reset_match_tally() -> void:
	mt_round = -1
	for p in 4:
		mt_dmg[p] = 0; mt_kos[p] = 0; mt_items[p] = 0; mt_perfect[p] = 0; mt_pts[p] = 0
		mt_untouched[p] = false; mt_comeback[p] = false; mt_trailed[p] = false
	mt_last = []

func _track_match(s: SimState) -> void:
	if replaying or s == null or s.fighters.size() < 2: return
	if s.round_no != mt_round:
		if mt_round >= 0 and s.round_no == mt_round + 1 and mt_last.size() == 5: _close_round(s)
		mt_round = s.round_no
		for p in 4:
			mt_low[p] = 1.0
			mt_start_seen[p] = false
	mt_last = [s.stat_dmg.duplicate(), s.stat_kos.duplicate(), s.stat_items.duplicate(), s.wins.duplicate(), Hud._round_pts(s)]
	for p in mini(4, s.fighters.size()):
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		var mx: int = FighterDB.defs[f[D.F_CHAR]]["hp"]
		if s.round_over == 0: mt_low[p] = minf(mt_low[p], float(f[D.F_HP]) / maxf(float(mx), 1.0))
		if f[D.F_START] == Sim.START_PERFECT and not mt_start_seen[p]:
			mt_start_seen[p] = true
			mt_perfect[p] += 1

## A round has just given way to the next (s is the new one): add up the finished round, who won it and how.
func _close_round(s: SimState) -> void:
	var d: PackedInt32Array = mt_last[0]
	var k: PackedInt32Array = mt_last[1]
	var it: PackedInt32Array = mt_last[2]
	var w_before: PackedInt32Array = mt_last[3]
	var pt: PackedInt32Array = mt_last[4]
	for p in mini(4, s.wins.size()):
		mt_dmg[p] += d[p]; mt_kos[p] += k[p]; mt_items[p] += it[p]
		if pt.size() > p: mt_pts[p] += pt[p]
		if s.wins[p] > w_before[p]: _round_won(p)
	_note_trailing(s.wins)

## Seat p won a round: untouched / comeback marks.
func _round_won(p: int) -> void:
	if mt_low[p] >= 1.0: mt_untouched[p] = true
	if mt_low[p] < COMEBACK_LIFE or mt_trailed[p]: mt_comeback[p] = true

func _note_trailing(w: PackedInt32Array) -> void:
	for p in mini(4, w.size()):
		for q in mini(4, w.size()):
			if q != p and w[q] > w[p]: mt_trailed[p] = true

## The match winner's name ("P1", "CPU 3", "TEAM A").
func _winners_name(s: SimState) -> String:
	if s.winner < 0: return tr("NOBODY")
	if s.teams == 1: return tr("TEAM A") if s.fighters[s.winner][D.F_TEAM] == 0 else tr("TEAM B")
	return Hud.seat_name(slots, s.winner, s)

## The seats that won the decided match (the winner and any team-mates).
func _match_winners(s: SimState) -> Array[int]:
	var out: Array[int] = []
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 1 and s.winner >= 0 and (p == s.winner or Sim._ally(s, p, s.winner)): out.append(p)
	return out

## Session scoreboard: a decided match counts once for its winners (not the first match after the lesson).
func _book_session(s: SimState) -> void:
	if first_match or s == null: return
	for p in _match_winners(s):
		if p < Hud.session_wins.size(): Hud.session_wins[p] += 1
	Hud.session_matches += 1

## "SESSION WINS   P1: 3  ·  CPU 2: 1  ·  P3: 0": match wins per seat in this sitting.
func _session_line(s: SimState) -> String:
	var parts := PackedStringArray()
	for p in mini(4, s.fighters.size()):
		if s.fighters[p][D.F_ACTIVE] == 1: parts.append("%s: %d" % [Hud.seat_name(slots, p, s), Hud.session_wins[p]])
	return tr("SESSION WINS   ") + "   ·   ".join(parts) + (tr("   (%d matches)") % Hud.session_matches if Hud.session_matches > 1 else "")

## 1-3 one-line awards for the decided match, from what the fight recorded: [text, colour] rows for the after-match menu.
## Tries to give them to different players.
func _match_awards(s: SimState) -> Array:
	var act: Array[int] = []
	for p in mini(4, s.fighters.size()):
		if s.fighters[p][D.F_ACTIVE] == 1: act.append(p)
	if act.size() < 2: return []
	var dmg := PackedInt32Array([0, 0, 0, 0]); var kos := PackedInt32Array([0, 0, 0, 0]); var items := PackedInt32Array([0, 0, 0, 0])
	for p in act:
		dmg[p] = mt_dmg[p] + s.stat_dmg[p]
		kos[p] = mt_kos[p] + s.stat_kos[p]
		items[p] = mt_items[p] + s.stat_items[p]
	var winners := _match_winners(s)
	var untouched: Array = mt_untouched.duplicate()
	var comeback: Array = mt_comeback.duplicate()
	for p in winners:   # the deciding round (it isn't closed yet: the match stops on its last frame)
		if mt_low[p] >= 1.0: untouched[p] = true
		if mt_low[p] < COMEBACK_LIFE or mt_trailed[p]: comeback[p] = true
	var cands: Array = []   # [seat, title, detail], best first
	for p in winners:
		if comeback[p]: cands.append([p, "COMEBACK WIN", "came back from the brink"])
	for p in act:
		if untouched[p]: cands.append([p, "UNTOUCHABLE", "won a round without a scratch"])
	var top_k := _unique_best(act, kos, true)
	if top_k >= 0 and kos[top_k] >= 2: cands.append([top_k, "KO KING", tr("%d knockouts") % kos[top_k]])
	var top_d := _unique_best(act, dmg, true)
	if top_d >= 0 and dmg[top_d] > 0: cands.append([top_d, "HEAVY HITTER", tr("%d damage dealt") % dmg[top_d]])
	var perf := PackedInt32Array([0, 0, 0, 0])
	for p in act: perf[p] = mt_perfect[p]
	var top_s := _unique_best(act, perf, true)
	if top_s >= 0 and perf[top_s] > 0: cands.append([top_s, "QUICK DRAW", (tr("%d perfect start") if perf[top_s] == 1 else tr("%d perfect starts")) % perf[top_s]])
	var top_i := _unique_best(act, items, true)
	if top_i >= 0 and items[top_i] >= 3: cands.append([top_i, "SCAVENGER", tr("%d items picked up") % items[top_i]])
	var low_d := _unique_best(act, dmg, false)
	if act.size() >= 3 and low_d >= 0 and not winners.has(low_d) and top_d >= 0 and dmg[top_d] > 0: cands.append([low_d, "PACIFIST", tr("only %d damage dealt") % dmg[low_d]])
	var out: Array = []
	var given: Array[int] = []
	for pass_n in 2:   # first one each, then any left over
		for c in cands:
			if out.size() >= 3: break
			var p: int = c[0]
			if (pass_n == 0 and given.has(p)) or out.any(func(o): return o[3] == c): continue
			given.append(p)
			out.append(["★ %s   %s  —  %s" % [tr(c[1]), Hud.seat_name(slots, p, s), tr(c[2])], FighterView.player_color(p).lightened(0.45), 21, c])
	for o in out: o.resize(3)
	return out

## The one seat with the highest (or lowest) value, or -1 on a tie.
func _unique_best(seats: Array[int], v: PackedInt32Array, highest: bool) -> int:
	var best := -1
	var tie := false
	for p in seats:
		if best < 0 or (v[p] > v[best] if highest else v[p] < v[best]):
			best = p
			tie = false
		elif v[p] == v[best]: tie = true
	return -1 if tie else best

## Same fighters, seats and stage; a new seed and a fresh score.
func _rematch() -> void:
	match_buttons = []
	match_menu_at = -1.0
	_new_round()

## Back to the menu's character select ("select") or stage select ("stage"), keeping who joined, their picks
## and (for the stage select) the CPU fighters.
func _back_to_menu(where: String) -> void:
	var picks: Array = []
	var joined: Array = []
	var cpus: Array = []
	for p in slots.size():
		var ch: int = int(slots[p]["char"])
		var kind: String = str(slots[p]["kind"])
		picks.append(maxi(ch, 0))
		joined.append(p == 0 or (kind == "human" and ch >= 0))
		if p > 0 and kind == "cpu" and ch >= 0: cpus.append(ch)
	GameConfig.menu_return = where
	GameConfig.menu_picks = picks
	GameConfig.menu_joined = joined
	GameConfig.menu_cpus = cpus
	GameConfig.args = PackedStringArray()
	get_tree().change_scene_to_file("res://view/menu.tscn")

func _leave_to_title() -> void:
	if net != null: multiplayer.multiplayer_peer = null
	GameConfig.menu_return = ""
	GameConfig.args = PackedStringArray()
	get_tree().change_scene_to_file("res://view/menu.tscn")

## The after-match menu also answers the fight keys: P1 / P2 move keys step along it, Attack / Jump (and a pad's
## Attack button) choose. Arrows, Enter, D-pad and A already work through the GUI focus. True if it took the event.
func _match_menu_input(e: InputEvent) -> bool:
	if match_buttons.is_empty() or not is_instance_valid(match_buttons[0]) or pause_menu != null or replaying: return false
	var step := 0
	var go := false
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		for sc in 2:
			var kb: Array = LocalInput.kb[sc]
			if k == kb[0] or k == kb[2]: step = -1
			elif k == kb[1] or k == kb[3]: step = 1
			elif k == kb[4] or k == kb[6]: go = true
	elif e is InputEventJoypadButton and e.pressed and e.button_index == int(LocalInput.pad_set(LocalInput.seat_of_pad(e.device))[0]):
		go = true   # (that pad's Attack button)
	if step == 0 and not go: return false
	var n := match_buttons.size()
	var i: int = maxi(match_buttons.find(get_viewport().gui_get_focus_owner()), 0)
	var b: Button = match_buttons[i]
	if step != 0: (match_buttons[(i + step + n) % n] as Button).grab_focus()
	elif not b.disabled: b.pressed.emit()
	return true

func _physics_process(_delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_tick_frame()
	_tick_us += Time.get_ticks_usec() - t0

func _tick_frame() -> void:
	if get_tree().paused: return
	if net != null:
		return  # NetSession drives ticks and calls on_tick()
	if state == null or choosing_route or ending_layer != null or survival_over_at >= 0.0 or continue_layer != null or game_over_at >= 0.0: return
	if arcade_clear_at >= 0.0: return   # (ARCADE CLEAR! until the ending: a new Sun Idol fight used to run under it for six seconds)
	if adv_map != null and adv_map.visible: return   # the Adventure's map is up between fights
	if survival and state.round_over == Sim.ROUND_END_HOLD and not replaying and rp_live == null:
		var w := state.winner
		var outlasted: bool = w < 0 and state.fighters[0][D.F_HP] > 0   # time-up with P1 still standing: a win, as in the Adventure
		if w != 0 and not (w >= 0 and Sim._ally(state, 0, w)) and not outlasted:
			_survival_over()
			return
	if replaying:
		if rp_dir != null and rp_dir.drive_replay(): return   # an instant KO replay or the Theater steps itself (view/replay_director.gd)
		if rp_i >= rp_log.size():
			_end_replay()
			return
		Sim.step(state, rp_log[rp_i])
		rp_i += 1
		on_tick(state)
		hud.replay_label.text = "● REPLAY   (R / Back to skip)" if int(t * 2.0) % 2 == 0 else "   REPLAY   (R / Back to skip)"
		return
	if match_point(state): return   # a decided Versus match: hold on its last frame while the after-match menu is up
	if Time.get_ticks_msec() < vs_until:   # the VS splash is up: the fight starts when it's gone
		_vs_skip_check()
		return
	if intro != null and intro.holds(): return   # a first-time card is up (view/intro_cards.gd): the fight waits for GOT IT
	var ff: bool = StoneArrows.cpu_only_left(self)   # every human out (ghosts off): the CPUs finish at triple speed
	if ff != ff_on:
		ff_on = ff
		Engine.time_scale = 3.0 if ff else (Engine.time_scale if slowmo_until > 0 else 1.0)
	if rp_round != state.round_no:
		rp_start = state.clone()
		rp_log.clear()
		rp_round = state.round_no
	var inputs := PackedByteArray([0, 0, 0, 0])
	for p in 4: inputs[p] = local_input_for(p, state)
	if state.round_over < RP_TAIL and not training: rp_log.append(inputs.duplicate())
	if auto_replay and state.round_over == 100 and rp_live == null and not auto_replayed:   # debug: --auto-replay
		auto_replayed = true
		_replay_key()
		return
	if hud != null: hud.results_hint.text = "R (or Back on a pad): watch the replay" if rp_start != null and not demo else ""
	var rn := state.round_no
	var won_before: int = state.wins[0]
	var dmg_before: int = state.stat_dmg[0]
	var hp_before: int = state.fighters[0][D.F_HP]
	var kos_before: int = state.stat_kos[0]
	var pts_before: int = Sim.party_points(state, 0) if Sim.party_on(state) else 0
	var fight_ticks: int = state.fight_timer
	var sd_before: bool = Sim.is_sudden_death(state)
	var p2_won_before: int = state.wins[1]   # co-op Arcade: P2's share (their win counts as the players', their hits score)
	# (P2 joined during this round's results: the round was the CPU's in that seat. Its win, damage and KOs are not
	# the players': a lost Arcade fight used to become a won one when someone pressed Start on the results)
	var p2_counts: bool = (arcade_coop or adv_coop) and slots[1]["kind"] == "human" and p2_joined_round != state.round_no
	var p2_dmg_before: int = state.stat_dmg[1] if p2_counts else 0
	var p2_kos_before: int = state.stat_kos[1] if p2_counts else 0
	var p2_hp_before: int = state.fighters[1][D.F_HP] if state.fighters.size() > 1 else 0
	if rp_dir != null: rp_dir.record(state, inputs)   # whole-match replay + the instant replay's ring of states
	if lab != null: lab.pre_step(state)
	if demo and rail_lever_at.has(state.frame): Sim.toggle_switch(state, Stage.RAIL_LEVER, -1)   # (Stage.MANOR_LEVER too: both object 0)
	if demo and cellar_at.has(state.frame) and Stage.trap_state(state) == 1 and state.fighters.size() > 1:
		var cf: PackedInt32Array = state.fighters[1]
		cf[D.F_X] = 300; cf[D.F_Y] = 0; cf[D.F_Z] = -200; cf[D.F_VX] = 0; cf[D.F_VY] = 0; cf[D.F_VZ] = 0
		cf[D.F_GROUNDED] = 1
		Sim._set_state(cf, D.S_IDLE)
	if demo and state.stage_phase == Stage.PH_CANOPY and state.fighters.size() > 1 and (zip_at.has(state.frame) or snap_at.has(state.frame)):
		var zf: PackedInt32Array = state.fighters[1]
		var zdef: Dictionary = FighterDB.defs[zf[D.F_CHAR]]
		zf[D.F_VX] = 0; zf[D.F_VY] = 0; zf[D.F_VZ] = 0
		zf[D.F_GRAB] = -1; zf[D.F_HITSTOP] = 0; zf[D.F_HITSTUN] = 0
		if zip_at.has(state.frame):   # onto the line near the post
			var ze: Dictionary = Stage.LAYOUTS[Stage.PH_CANOPY]["objs"][Stage.CANOPY_ZIP]
			var zq := Sim.zip_point(ze, Sim.obj_field(state, Stage.CANOPY_ZIP, D.O_A), 900)
			zf[D.F_X] = zq[0]; zf[D.F_Y] = zq[1] - int(zdef["hurt_height"]) - 300; zf[D.F_Z] = zq[2]
			zf[D.F_GROUNDED] = 0; zf[D.F_POLECD] = 0
			if zf[D.F_ITEM] >= 0: Sim._drop_item(state, 1, zf)
			Sim._set_state(zf, D.S_AIR)
			zf[D.F_BUFFER] |= D.IN_ACTION
			Sim._try_zip(state, 1, zf, zdef)
		else:   # onto the south bridge, which snaps under them
			zf[D.F_X] = 300; zf[D.F_Y] = Stage.DECK_Y; zf[D.F_Z] = -5450
			zf[D.F_GROUNDED] = 1
			Sim._set_state(zf, D.S_IDLE)
			Sim.hurt_obj(state, Stage.CANOPY_BRIDGES[1], 99, -1)
	if demo and state.stage_phase == Stage.PH_SCRAP and state.fighters.size() > 1:
		if scrap_crane_at.has(state.frame):   # P1 at the controls (the booth "hit")
			var sb := Stage.SCRAP_BOOTH * D.O_SIZE
			state.objs[sb + D.O_OWNER] = 0
			state.objs[sb + D.O_LAST] = state.frame
			state.objs[sb + D.O_TIMER] = 900
		if scrap_grab_at.has(state.frame) or scrap_belt_at.has(state.frame):
			var gf: PackedInt32Array = state.fighters[1]
			gf[D.F_VX] = 0; gf[D.F_VY] = 0; gf[D.F_VZ] = 0
			gf[D.F_GRAB] = -1; gf[D.F_HITSTOP] = 0; gf[D.F_HITSTUN] = 0; gf[D.F_INVULN] = 0
			gf[D.F_GROUNDED] = 1; gf[D.F_Y] = 0
			Sim._set_state(gf, D.S_IDLE)
			if scrap_belt_at.has(state.frame):   # on the conveyor, halfway along
				gf[D.F_X] = 1200; gf[D.F_Z] = 200
			else:   # under the magnet, which has just finished crackling (P1 at the controls)
				gf[D.F_X] = -800; gf[D.F_Z] = 3200
				var sb2 := Stage.SCRAP_BOOTH * D.O_SIZE
				state.objs[sb2 + D.O_OWNER] = 0
				state.objs[sb2 + D.O_LAST] = state.frame
				state.objs[sb2 + D.O_TIMER] = 900
				var mb := Stage.SCRAP_MAGNET * D.O_SIZE
				state.objs[mb + D.O_HP] = -800; state.objs[mb + D.O_A] = 3200
				state.objs[mb + D.O_STATE] = Stage.CR_CHARGE
				state.objs[mb + D.O_TIMER] = Stage.MAG_CHARGE - 1
				state.objs[mb + D.O_OWNER] = 1
	if demo and state.stage_phase == Stage.PH_AQUA and state.fighters.size() > 1:
		var place := []   # where P2 goes this frame (screenshots)
		if aqua_burst_at.has(state.frame):   # the far tank bursts (from P1) with P2 beside it
			place = [3600, 0, 3800]
			Sim.hurt_obj(state, Stage.AQUA_TANKS[2], 99, 0)
		if aqua_geyser_at.has(state.frame):   # P2 on the west geyser, 3 ticks before it spouts
			var ge: Dictionary = Stage.LAYOUTS[Stage.PH_AQUA]["objs"][Stage.AQUA_GEYSERS[0]]
			var gb: Array = ge["box"]
			place = [(gb[0] + gb[1]) / 2, 0, (gb[2] + gb[3]) / 2]
			state.stage_timer = state.stage_timer - state.stage_timer % int(ge["cycle"]) + int(ge["from"]) - 3
		if aqua_clam_at.has(state.frame) or aqua_snap_at.has(state.frame):   # P2 in the clam's mouth: open (or about to snap)
			place = [200, Stage.CLAM_LIP, 300]
			var ct := Stage.clam_t(state, Stage.AQUA_CLAM)
			var want := Stage.CLAM_OPENED_AT + 30 if aqua_clam_at.has(state.frame) else Stage.CLAM_SNAP_AT - 3
			state.stage_timer += want - ct
		if not place.is_empty():
			var af: PackedInt32Array = state.fighters[1]
			af[D.F_VX] = 0; af[D.F_VY] = 0; af[D.F_VZ] = 0
			af[D.F_GRAB] = -1; af[D.F_HITSTOP] = 0; af[D.F_HITSTUN] = 0; af[D.F_INVULN] = 0; af[D.F_POLE] = -1
			af[D.F_GROUNDED] = 1
			af[D.F_X] = place[0]; af[D.F_Y] = place[1]; af[D.F_Z] = place[2]
			Sim._set_state(af, D.S_IDLE)
	if demo and not upg_at.is_empty(): _upg_demo()
	Sim.step(state, inputs)
	if lab != null: _lab_after_step()
	# Sudden Death just began (Sim._update_fight_clock drops everyone standing to 1): remember P1's life before it
	if not sd_before and state.round_no == rn and Sim.is_sudden_death(state) and state.fight_timer == state.time_limit and hp_before > 0:
		sd_hp = hp_before
	if training: _training_track()
	if tutorial != null: tutorial.call("tick", state)
	if adventure != null: adventure.watch(state)   # (Clobber Mode counted: the Gem Purse, the challenge)
	if adventure != null and state.round_no == rn and _adv_check_ko(dmg_before, kos_before, fight_ticks): return
	if arcade_stage > 0 and arcade_stage <= FINAL_ARCADE: arcade_time += 1
	if state.round_no != rn:
		# won in Sudden Death: carry the life P1 had going into it, not the 1 it was dropped to
		var hp_carry: int = sd_hp if sd_hp > 0 and hp_before > 0 else hp_before
		sd_hp = -1
		if arcade_stage > 0 or not daily.is_empty():   # (the Daily Brawl keeps the Arcade's score)
			arcade_dmg += dmg_before
			arcade_kos += kos_before
			arcade_score += (dmg_before + p2_dmg_before) * SCORE_PER_DMG + (kos_before + p2_kos_before) * SCORE_PER_KO + pts_before * SCORE_PER_PT
			if state.wins[0] > won_before or (not daily.is_empty() and hp_before > 0):   # a won fight (the Daily: still standing at time-up counts): a bonus, more the quicker it was
				arcade_score += SCORE_WIN + maxi(0, 120 - fight_ticks / 60) * SCORE_PER_SEC
				if Boss.is_idol(state): arcade_score += 30000     # the Sun Idol
				elif Boss.active(state): arcade_score += 20000    # the Colossus
				elif Mobs.active(state): arcade_score += 10000    # the Gauntlet
		if not demo and not training and slots[0]["kind"] == "human" and not Boss.active(state) and not Mobs.active(state):
			GameConfig.record_fight(FighterDB.defs[slots[0]["char"]]["id"], state.wins[0] > won_before, dmg_before, kos_before)
		if adventure != null:
			if adv_coop:   # the two share the journey's life: what's carried on is what the better-off of the two has left
				var max2: int = FighterDB.defs[state.fighters[1][D.F_CHAR]]["hp"] if state.fighters.size() > 1 else 1000
				var shared: int = maxi(hp_carry, p2_hp_before * adventure.hp_max / maxi(max2, 1))
				_adv_fight_over(state.wins[0] > won_before or state.wins[1] > p2_won_before or hp_before > 0 or p2_hp_before > 0, maxi(shared, 1), kos_before + p2_kos_before, dmg_before + p2_dmg_before, fight_ticks)
				return
			_adv_fight_over(state.wins[0] > won_before or hp_before > 0, hp_carry, kos_before, dmg_before, fight_ticks)   # (still standing at a sudden-death draw: you outlasted them)
			return
		if arcade_stage > 0 and _arcade_fight_over(state.wins[0] > won_before or (p2_counts and state.wins[1] > p2_won_before)): return
		if arcade_stage > FINAL_ARCADE: return   # (the last boss beaten: hold the last frame under ARCADE CLEAR!, not the fresh boss round the sim already set up)
		if survival:
			survival_wins += 1
			if not daily.is_empty() and survival_wins >= Progress.DAILY_FIGHTS:   # the Daily Brawl's last fight won
				_survival_over()
				return
			var mx: int = FighterDB.defs[slots[0]["char"]]["hp"]
			survival_hp = mini(hp_carry + SURVIVAL_REFILL, mx)
			if sfx.log_events: print("[survival] won fight ", survival_wins, " hp carried ", survival_hp)
			_new_round()
			return
		_rebuild_views()
	on_tick(state)

## Called after each confirmed or predicted tick with the state to show.
func on_tick(s: SimState) -> void:
	if state == null or s.round_no != state.round_no:
		state = s
		_rebuild_views()
	state = s
	_track_match(s)
	for p in s.fighters.size():
		if p < fighter_views.size(): fighter_views[p].push_state(s.fighters[p], s)
	_spawn_fx(s)
	if platforms_node != null: platforms_node.update(s)
	# the finishing blow plays out in slow motion for a moment (local play only)
	if net == null and not replaying and s.round_over == 1 and slowmo_round != s.round_no:
		slowmo_round = s.round_no
		slowmo_until = Time.get_ticks_msec() + SLOWMO_MS
		Engine.time_scale = SLOWMO_SCALE

## Pad rumble (Options > RUMBLE) for a seat played on this machine: never in a replay or the demo, and online only for
## our own seats (which read this machine's P1 devices, see NetSession). weak / strong 0..1, seconds.
func _rumble(p: int, weak: float, strong: float, secs: float) -> void:
	if replaying or demo or not GameConfig.rumble_on or p < 0 or p >= slots.size(): return
	if net != null:
		var mine: Array = net.get("my_seats")
		var nb: Dictionary = net.get("bots")
		if not p in mine or nb.has(p): return
		LocalInput.rumble(0, weak, strong, secs)
	elif slots[p]["kind"] == "human":
		LocalInput.rumble(p, weak, strong, secs)

## Fighter p just lost `dmg` life to seat `by` (-1: a hazard): the victim feels it (light: a short weak buzz; heavy,
## knocked flying or KO'd: a longer strong one), the attacker a short buzz for a heavy hit or a KO.
func _rumble_hit(p: int, by: int, dmg: int, hp: int, st: int) -> void:
	var heavy: bool = dmg >= 70 or st == D.S_LAUNCHED or st == D.S_DOWN
	if hp == 0: _rumble(p, 1.0, 1.0, 0.6)
	elif heavy: _rumble(p, 0.35, 0.9, 0.35)
	else: _rumble(p, 0.6, 0.0, 0.25)
	if by >= 0 and by != p:
		if hp == 0: _rumble(by, 0.6, 0.4, 0.3)
		elif heavy: _rumble(by, 0.45, 0.0, 0.12)

## Turn state changes into effects and sounds (view-only; tolerant of rollback re-delivery).
func _spawn_fx(s: SimState) -> void:
	if fx == null: return
	_voice_cues(s)
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		var st := f[D.F_STATE]
		var hp := f[D.F_HP]
		if hp < prev_hp[p] and prev_hp[p] > 0:
			var dmg := prev_hp[p] - hp
			var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
			var pos := FighterView.sim_to_world(f[D.F_X], f[D.F_Y] + def["hurt_height"] * 6 / 10, f[D.F_Z])
			var col := Color(1.0, 0.85, 0.5) if dmg < 80 else Color(1.0, 0.55, 0.2)
			var by := f[D.F_LASTHITBY]
			if by >= 0 and s.fighters[by][D.F_PC] > 0: col = FighterView.player_color(by).lerp(Color.WHITE, 0.3)
			fx.impact(pos, dmg, col)
			if hp == 0 or (st == D.S_LAUNCHED and prev_st[p] != D.S_LAUNCHED): fx.shake = maxf(fx.shake, 0.34 if hp == 0 else 0.22)   # enders shake harder (Sim.HITSTOP_ENDER)
			_rumble_hit(p, by, dmg, hp, st)
			var who := _who(f)
			if hp == 0:
				sfx.play("ko", 2.0, 0.0)
				sfx.say(p, who, "ko", 3)
				if _alive(s) > 0: sfx.announce("ko" if randf() < 0.5 else "knockout")
			else:
				sfx.play("hit_light" if dmg < 70 else "hit_heavy", 0.0 if dmg < 70 else 2.0)
				if st == D.S_LAUNCHED:
					# only the hit that sends them flying, not every juggle or burn tick after it
					if prev_st[p] != D.S_LAUNCHED: sfx.say(p, who, "hurt_big", 1, 0.3)
				else: sfx.say(p, who, "hurt", 1, 0.2)
				var maxhp: int = FighterDB.defs[f[D.F_CHAR]]["hp"]
				if hp * 4 < maxhp and prev_hp[p] * 4 >= maxhp and _once(s, "lowhp%d" % p):
					sfx.say(p, who, "low_hp", 2, 1.0, 0.6)
		var reeling: bool = st in [D.S_HITSTUN, D.S_LAUNCHED, D.S_DOWN, D.S_GRABBED, D.S_THROWN]
		if hp < prev_hp[p] and prev_hp[p] > 0:
			combo_hits[p] = combo_hits[p] + 1 if combo_live[p] else 1
			combo_live[p] = true
			var by: int = f[D.F_LASTHITBY]
			if combo_hits[p] >= 2 and by >= 0 and by < s.fighters.size() and by != p: _combo_pop(p, by, combo_hits[p])
		elif combo_live[p] and not reeling:
			combo_live[p] = false
		prev_hp[p] = hp
		if f[D.F_BUFFT] == Sim.CHARM_TICKS - 1:   # just picked up a charm
			sfx.play("power_change", -8.0, 0.05)
			fx.burst(FighterView.sim_to_world(f[D.F_X], f[D.F_Y] + 900, f[D.F_Z]), Color(0.45, 0.85, 1.0) if f[D.F_BUFF] == 1 else Color(1.0, 0.35, 0.15), 1.2)
		if st != prev_st[p]:
			match st:
				D.S_PCHANGE_IN:
					fx.burst(FighterView.sim_to_world(f[D.F_X], f[D.F_Y] + 1000, f[D.F_Z]), FighterView.player_color(p), 3.0)
					_rumble(p, 0.6, 0.6, 0.5)   # Clobber Mode!
					sfx.play("power_change", 1.0, 0.0)
					sfx.announce("clobber_mode")   # (voice/clobber_mode.wav: made by tools\hf\14_clobber_mode_voice.bat; silent until it exists)
					sfx.say(p, _who(f), "pchange", 3, 1.0, 0.9)
				D.S_AIR:
					if prev_st[p] == D.S_JUMPSQUAT: sfx.play("jump", -6.0)
				D.S_LAND:
					sfx.play("land", -4.0)
				D.S_POLE:
					sfx.play("whoosh_big", -1.0)
					sfx.say(p, _who(f), "pole", 1, 0.3)
				D.S_GETUP:
					if prev_st[p] == D.S_HELP:   # rescued by a partner
						sfx.play("power_change", -4.0, 0.05)
						fx.burst(FighterView.sim_to_world(f[D.F_X], f[D.F_Y] + 600, f[D.F_Z]), Color(0.5, 1.0, 0.6), 2.0)
					sfx.say(p, _who(f), "getup", 1, 0.2)
				D.S_HELP:
					sfx.say(p, _who(f), "low_hp", 3, 1.0)
					sfx.play("zap", -2.0)
				D.S_GRABBING:
					sfx.play("grab", 0.0)
		if st == D.S_ATTACK and f[D.F_MOVE] != prev_move[p] and f[D.F_SFRAME] <= 2:
			var mn: String = Sim._move_def(f)["name"]
			_attack_voice(p, f, mn)
			if mn.begins_with("fusion"): sfx.play("fusion", 2.0, 0.0)
			elif mn == "hammer": sfx.play("whoosh_heavy", 0.0, 0.05)
			elif mn == "rocket": pass
			elif mn == "shotgun": sfx.play("gunshot", 4.0, 0.0)
			elif mn.begins_with("drive"): sfx.play("zap", 1.0, 0.05)
			elif mn == "sp1" or mn == "sp2": sfx.play("whoosh_heavy", 0.0, 0.05); sfx.play("whoosh_big", -2.0)
			elif mn == "shield_bash": sfx.play("whoosh_big", -2.0)
			elif mn == "shoot" or mn == "grab" or mn == "toss": pass
			elif mn == "dodge" or mn == "backstep": sfx.play("whoosh", -3.0, 0.2)   # (the sidestep: a quick swish, no shout)
			elif "k" in mn.substr(0, 2) or mn.begins_with("dash") or mn == "pole_kick": sfx.play("whoosh_big", -3.0)
			else: sfx.play("whoosh", -5.0, 0.12)
		prev_move[p] = f[D.F_MOVE] if st == D.S_ATTACK else -1
		prev_st[p] = st
		var stones := 0
		for g in D.STONE_COUNT:
			if f[D.F_STONES] & (1 << g): stones += 1
		if stones > prev_stones[p]:
			sfx.play("stone", -2.0, 0.0)
			if stones < D.STONE_COUNT: sfx.say(p, _who(f), "stone", 1, 0.35)
			if stones == D.STONE_COUNT - 1 and _once(s, "two%d" % p): sfx.announce("two_stones", false)
		prev_stones[p] = stones
		if f[D.F_ITEM] >= 0 and prev_item[p] < 0:
			sfx.play("pickup", -6.0)
			sfx.say(p, _who(f), "pickup", 1, 0.2)
		prev_item[p] = f[D.F_ITEM]
		# shield blocks: each one wears a use off the shield
		var su := -1
		if f[D.F_ITEM] >= 0 and s.items[f[D.F_ITEM]][D.I_KIND] == Sim.IK_SHIELD: su = s.items[f[D.F_ITEM]][D.I_USES]
		if prev_shield[p] > 0 and (su < prev_shield[p]) and (su >= 0 or prev_shield[p] == 1):
			var spot := FighterView.sim_to_world(f[D.F_X] + (550 * FX.sin_q(f[D.F_FACE]) >> 12), f[D.F_Y] + 1050, f[D.F_Z] + (550 * FX.cos_q(f[D.F_FACE]) >> 12))
			fx.impact(spot, 40 if su > 0 else 120, Color(0.75, 0.85, 1.0))
			sfx.play("block", 0.0 if su > 0 else 3.0, 0.08)
		prev_shield[p] = su
		# Frost Blade: a crackle as the ice forms, a shatter when a blow breaks it early
		var fz := f[D.F_FROZEN]
		var chest := FighterView.sim_to_world(f[D.F_X], f[D.F_Y] + 900, f[D.F_Z])
		if fz > 0 and prev_frozen[p] == 0:
			fx.impact(chest, 70, Color(0.6, 0.9, 1.0))
			sfx.play("zap", -3.0, 0.05)
			sfx.play("block", -4.0, 0.1)
		elif fz == 0 and prev_frozen[p] > 1:
			fx.burst(chest, Color(0.7, 0.92, 1.0), 1.2)
			sfx.play("crate_break", -2.0, 0.1)
		prev_frozen[p] = fz
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_STATE] == D.IS_NONE: continue
		if it[D.I_KIND] == Sim.IK_EXPLOSION:
			var key := "%d:%d:%d" % [i, it[D.I_X], it[D.I_Z]]
			if not seen_boom.has(key):
				seen_boom[key] = s.frame
				fx.burst(FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z]), Color(1.0, 0.5, 0.15), 2.2)
				sfx.play("explosion", 3.0)
		elif it[D.I_KIND] == Sim.IK_BULLET and it[D.I_TIMER] >= 38:
			var bkey := "%d:%d" % [i, s.frame - (40 - it[D.I_TIMER])]
			if not seen_bullets.has(bkey):
				seen_bullets[bkey] = s.frame
				sfx.play("gunshot", -2.0)
		elif it[D.I_KIND] == Sim.IK_BOMB and it[D.I_USES] == 2 and it[D.I_STATE] == D.IS_FLYING:
			if s.frame % 2 == 0:
				fx.burst(FighterView.sim_to_world(it[D.I_X], it[D.I_Y] + 500, it[D.I_Z]), Color(1.0, 0.55, 0.15), 0.6)
			if it[D.I_Y] > 8700 and not seen_rockets.has("m%d:%d" % [i, it[D.I_X]]):
				seen_rockets["m%d:%d" % [i, it[D.I_X]]] = s.frame
				sfx.play("whoosh_big", -4.0, 0.2)
		elif it[D.I_KIND] == Sim.IK_FIRE:
			var fkey := "f%d:%d:%d" % [i, it[D.I_X], it[D.I_Z]]
			if not seen_boom.has(fkey):
				seen_boom[fkey] = s.frame
				var fp := FighterView.sim_to_world(it[D.I_X], it[D.I_Y] + 200, it[D.I_Z])
				fx.burst(fp, Color(1.0, 0.55, 0.15), 1.3)
				fx.burst(fp, Color(0.6, 0.85, 0.5), 0.5)   # glass
				sfx.play("ignite", 0.0, 0.08)
		elif it[D.I_KIND] == Sim.IK_BOLT and s.frame % 2 == 0:
			var bc := _drive_col(it[D.I_OWNER])
			fx.burst(FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z]), Color(0.35, 0.6, 1.0) if bc.r < 0 else bc, 0.16)
		elif it[D.I_KIND] == Sim.IK_ROCKET:
			var rkey := "%d:%d" % [i, s.frame - (Sim.ROCKET_LIFE - it[D.I_TIMER])]
			if not seen_rockets.has(rkey):
				seen_rockets[rkey] = s.frame
				if it[D.I_USES] == Sim.CANNON_SHOT:
					sfx.play("cannon", 2.0, 0.05)
					var muzzle := FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z])
					fx.burst(muzzle, Color(1.0, 0.7, 0.3), 1.0)
					fx.burst(muzzle, Color(0.6, 0.58, 0.55), 1.4)
				else:
					sfx.play("rocket", 0.0)
			if s.frame % 3 == 0:
				fx.burst(FighterView.sim_to_world(it[D.I_X] - it[D.I_VX], it[D.I_Y], it[D.I_Z] - it[D.I_VZ]), Color(0.55, 0.52, 0.5), 0.28)
	# treasure chests: popping out of a hatch, and bursting open
	# (stay quiet when the stage clears its loose objects: new round, or the dock falling away)
	var quiet := s.stage_phase == Stage.PH_FALL or s.round_no != fx_round
	fx_round = s.round_no
	if prev_item_kind.size() > s.items.size():
		prev_item_kind.resize(s.items.size())
		prev_item_hp.resize(s.items.size())
	if prev_item_kind.size() < s.items.size():
		var old := prev_item_kind.size()
		prev_item_kind.resize(s.items.size())
		prev_item_hp.resize(s.items.size())
		for k in range(old, s.items.size()):
			prev_item_kind[k] = -1
			prev_item_hp[k] = 0
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		var kind_now: int = it[D.I_KIND] if it[D.I_STATE] != D.IS_NONE else -1
		var was: int = prev_item_kind[i]
		if quiet:
			pass
		elif was == Sim.IK_CHEST and kind_now != Sim.IK_CHEST:
			var cp := FighterView.sim_to_world(it[D.I_X], it[D.I_Y] + 400, it[D.I_Z])
			fx.burst(cp, Color(1.0, 0.8, 0.3), 1.6)
			fx.impact(cp, 60, Color(1.0, 0.85, 0.4))
			sfx.play("chest_open", 1.0, 0.04)
			_chest_loot(s, it[D.I_X], it[D.I_Z])
		elif kind_now == Sim.IK_CHEST and was != Sim.IK_CHEST and it[D.I_VY] > 0:
			fx.burst(FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z]), Color(0.55, 0.45, 0.35), 1.2)
			sfx.play("chest_pop", -1.0)
		# cargo: splinters when it breaks, a puff of dust when it's dented
		var cargo_was := was == Sim.IK_CRATE or was == Sim.IK_BARREL or was == Sim.IK_BIGCRATE
		if quiet:
			pass
		elif cargo_was and kind_now != was:
			var bp := FighterView.sim_to_world(it[D.I_X], it[D.I_Y] + 500, it[D.I_Z])
			fx.burst(bp, Color(0.7, 0.5, 0.3), 1.4 if was != Sim.IK_BIGCRATE else 2.0)
			sfx.play("crate_break", 0.0, 0.08)
		elif cargo_was and kind_now == was and it[D.I_HP] < prev_item_hp[i]:
			fx.burst(FighterView.sim_to_world(it[D.I_X], it[D.I_Y] + 500, it[D.I_Z]), Color(0.6, 0.48, 0.36), 0.6)
		prev_item_kind[i] = kind_now
		prev_item_hp[i] = it[D.I_HP]
	# (old entries go, never the ones still burning or flying: clearing them all made every live fire, explosion and
	# rocket burst and sound again on the next frame; 2026-11-27)
	for seen in [seen_rockets, seen_boom, seen_bullets]:
		if seen.size() > 64:
			for k in seen.keys():
				if s.frame - int(seen[k]) > 900 or s.frame < int(seen[k]): seen.erase(k)

# ---------------------------------------------------------------- voices
func _who(f: PackedInt32Array) -> String:
	return FighterDB.voice_id(FighterDB.defs[f[D.F_CHAR]])

func _alive(s: SimState) -> int:
	var n := 0
	for f in s.fighters:
		if f[D.F_ACTIVE] == 1 and f[D.F_HP] > 0: n += 1
	return n

## True the first time it's asked for this key in this round (rollback re-delivery safe).
## The round's title card ("STAGE 3", "FIGHT 2") has the banner: the start of the countdown (or of READY).
func _round_card(s: SimState) -> bool:
	if Sim.counting_down(s): return s.start_t < 30
	return s.countdown == 0 or s.training != 0 if s.fight_timer < 36 else false

## Rail Runner: the whistle for a low bridge and the girder thundering over; the lever's clunk (and the points
## clattering as the train changes line); the viaduct's rails clattering before each jolt; the steam valves' hiss;
## the plank walkway snapping.
func _rail_sounds(s: SimState) -> void:
	var lb := Stage.lowbridge_state(s)
	var cyc := s.stage_timer / Stage.LOWB_EVERY
	if lb == 1 and _once(s, "whistle%d" % cyc): sfx.play("whistle", 0.0, 0.0)
	if lb == 2 and _once(s, "girder%d" % cyc):
		sfx.play("whoosh_heavy", 3.0, 0.0)
		sfx.play("clank", 0.0, 0.05)
	var lv := Sim.obj_last(s, Stage.RAIL_LEVER)
	if lv >= 0 and s.frame - lv < 30 and _once(s, "lever%d" % lv):
		sfx.play("clank", -2.0, 0.1)
		sfx.play("grind", -10.0, 0.1)
	var rs := Stage.rattle_state(s)
	var beat := Stage.lever_ago(s) / Stage.RATTLE_EVERY
	if rs == 1 and _once(s, "rattle%d_%d" % [lv, beat]): sfx.play("clank", -8.0, 0.15)
	if rs == 2 and _once(s, "jolt%d_%d" % [lv, beat]): sfx.play("crunch", -6.0, 0.1)
	var objs: Array = Stage.layout(s).get("objs", [])
	for i in objs.size():
		var e: Dictionary = objs[i]
		if int(e["kind"]) == D.OBJ_PAD and Sim.pad_active(s, e) and _once(s, "valve%d_%d" % [i, (s.stage_timer + int(e.get("offset", 0))) / int(e.get("cycle", 360))]):
			sfx.play("steam", -2.0, 0.08)
	var pl := Sim.obj_last(s, Stage.RAIL_PLANK)
	if pl >= 0 and Sim.obj_state(s, Stage.RAIL_PLANK) == 1 and s.frame - pl < 30 and _once(s, "plank%d" % pl):
		sfx.play("crate_break", 0.0, 0.05)
		var pp: Array = Stage.layout(s)["plats"][2]
		if fx != null: fx.burst(FighterView.sim_to_world((pp[0] + pp[1]) / 2, pp[4], (pp[2] + pp[3]) / 2), Color(0.7, 0.5, 0.3), 1.6)

## Hollowmoor Manor: a chandelier's chain creaking, snapping, the crash (and its dust), the winch; the gargoyle lever's
## clunk and the trapdoors banging open and shut; the cellar springs; the bookcases grinding round (dust either side).
func _manor_sounds(s: SimState) -> void:
	var cs := Stage.chand_state(s)
	var cyc := s.stage_timer / Stage.CHAND_EVERY
	if cs == 1 and _once(s, "creak%d" % cyc): sfx.play("chain_creak", -2.0, 0.05)
	if cs == 2 and _once(s, "snap%d" % cyc):
		sfx.play("chain_snap", 0.0, 0.05)
		sfx.play("whoosh_heavy", -4.0, 0.1)
	if cs == 3 and _once(s, "crash%d" % cyc):
		sfx.play("chandelier_crash", 1.0, 0.04)
		var sp: Array = Stage.CHAND_SPOTS[Stage.chand_which(s)]
		if fx != null: fx.burst(FighterView.sim_to_world(sp[0], Stage.HALL_Y + 300, sp[1]), Color(0.75, 0.68, 0.6), 2.2)
	if cs == 4 and _once(s, "winch%d" % cyc): sfx.play("grind", -12.0, 0.1)
	var lv := Sim.obj_last(s, Stage.MANOR_LEVER)
	if lv >= 0 and s.frame - lv < 30 and Sim.switch_on(s, Stage.MANOR_LEVER) and _once(s, "glever%d" % lv): sfx.play("clank", -2.0, 0.1)
	var dl := Sim.obj_last(s, Stage.MANOR_DOORS)
	var ts := Stage.trap_state(s)
	if dl >= 0 and s.frame - dl < 20:
		if ts == 2 and _once(s, "trapwarn%d" % dl): sfx.play("grind", -10.0, 0.15)
		if ts == 1 and _once(s, "trapopen%d" % dl): sfx.play("trapdoor", 0.0, 0.05)
		if ts == 0 and _once(s, "trapshut%d" % dl): sfx.play("trapdoor", -3.0, 0.1)
	for i in [2, 3]:   # the cellar springs
		var pl := Sim.obj_last(s, i)
		if pl >= 0 and s.frame - pl < 10 and _once(s, "spring%d_%d" % [i, pl]): sfx.play("jump", 2.0, 0.15)
	var bcyc := s.stage_timer / Stage.BOOK_EVERY
	if Stage.book_state(s) == 2 and _once(s, "books%d" % bcyc): sfx.play("bookcase_spin", -2.0, 0.05)

## Canopy Village: the branch rustling as the coconuts are about to come down, and their bonks on the deck (a burst of
## husk and leaves); a rope bridge snapping (splinters) and creaking back into place; the zip line's whizz as someone
## grabs on; the mushrooms' boing.
func _canopy_sounds(s: SimState) -> void:
	var cs := Stage.coco_state(s)
	var cyc := s.stage_timer / Stage.COCO_EVERY
	if cs == 1 and _once(s, "rustle%d" % cyc): sfx.play("branch_rustle", -1.0, 0.05)
	if cs == 3 and _once(s, "bonk%d" % cyc):
		sfx.play("coconut_bonk", 0.0, 0.05)
		var sp: Array = Stage.coco_spot(s)
		if fx != null: fx.burst(FighterView.sim_to_world(sp[0], int(sp[2]) + 300, sp[1]), Color(0.55, 0.42, 0.26), 2.0)
	var plats: Array = Stage.LAYOUTS[Stage.PH_CANOPY]["plats"]
	var objs: Array = Stage.LAYOUTS[Stage.PH_CANOPY]["objs"]
	for i in Stage.CANOPY_BRIDGES:
		var bl := Sim.obj_last(s, i)
		if bl < 0 or s.frame - bl > 20: continue
		if Sim.obj_state(s, i) == 1 and _once(s, "rope%d_%d" % [i, bl]):
			sfx.play("rope_snap", 0.0, 0.08)
			var pp: Array = plats[int(objs[i]["plat"])]
			if fx != null: fx.burst(FighterView.sim_to_world((pp[0] + pp[1]) / 2, pp[4], (pp[2] + pp[3]) / 2), Color(0.72, 0.55, 0.32), 1.8)
		elif Sim.obj_state(s, i) == 0 and _once(s, "mend%d_%d" % [i, bl]): sfx.play("grind", -14.0, 0.2)
	var zl := Sim.obj_last(s, Stage.CANOPY_ZIP)
	if zl >= 0 and s.frame - zl < 10 and _once(s, "zip%d" % zl): sfx.play("zip_whizz", -1.0, 0.08)
	for i in Stage.CANOPY_MUSH + [Stage.CANOPY_MUSH_TOP]:
		var ml := Sim.obj_last(s, i)
		if ml >= 0 and s.frame - ml < 10 and _once(s, "boing%d_%d" % [i, ml]): sfx.play("mushroom_boing", 0.0, 0.12)

## Scrapjaw Yard: the crusher's hiss through its warning and its slam on the bed (a burst of sparks and grit); the
## control booth's beep when someone takes the crane; the magnet crackling as it switches on, a clang as it grabs
## (sparks), a clank as it drops or misses; the conveyor's rumble now and then under the yard's ambience.
func _scrap_sounds(s: SimState) -> void:
	var cs := Stage.crush_state(s)
	var cyc := s.stage_timer / Stage.CRUSH_EVERY
	if cs == 1 and _once(s, "hiss%d" % cyc): sfx.play("crush_hiss", -2.0, 0.05)
	if cs == 3 and _once(s, "slam%d" % cyc):
		sfx.play("crush_slam", 0.0, 0.05)
		if fx != null: fx.burst(FighterView.sim_to_world(7300, 400, 0), Color(1.0, 0.75, 0.3), 2.4)
	var bl := Sim.obj_last(s, Stage.SCRAP_BOOTH)
	if bl >= 0 and s.frame - bl < 10 and _once(s, "booth%d" % bl): sfx.play("booth_beep", -2.0, 0.0)
	var ml := Sim.obj_last(s, Stage.SCRAP_MAGNET)
	if ml >= 0 and s.frame - ml < 10:
		var mode := Sim.obj_state(s, Stage.SCRAP_MAGNET)
		var mxz: Array = Stage.crane_xz(s, Stage.SCRAP_MAGNET)
		var at := FighterView.sim_to_world(mxz[0], Stage.crane_y(s, Stage.SCRAP_MAGNET), mxz[1])
		if mode == Stage.CR_CHARGE and _once(s, "crackle%d" % ml): sfx.play("mag_crackle", -1.0, 0.05)
		elif mode == Stage.CR_LIFT and _once(s, "clang%d" % ml):
			sfx.play("mag_clang", 0.0, 0.08)
			if fx != null: fx.burst(at, Color(1.0, 0.9, 0.4), 1.6)
		elif (mode == Stage.CR_REST or mode == Stage.CR_MISS) and _once(s, "unclang%d" % ml): sfx.play("clank", -4.0, 0.1)
	if s.hazards == 1 and s.stage_timer % 240 == 30 and _once(s, "belt%d" % (s.stage_timer / 240)): sfx.play("belt_rumble", -10.0, 0.05)

## Tidewater Aquarium: the valve's squeak as it's turned, the pipes' gurgle and the rush of water coming in, the drain
## gurgling as it goes; a crack of glass at each hit on a tank and a big splash (a burst of spray) when one bursts; each
## geyser's whoosh as it spouts; the clam's snap (a chomp if it caught anyone).
func _aqua_sounds(s: SimState) -> void:
	var vl := Sim.obj_last(s, Stage.AQUA_VALVE)
	if vl >= 0:
		var a := s.frame - vl
		if a < 10 and _once(s, "valve%d" % vl): sfx.play("valve_squeak", -2.0, 0.05)
		if a >= Stage.FLOOD_GURGLE - 10 and a < Stage.FLOOD_GURGLE and _once(s, "rush%d" % vl): sfx.play("flood_rush", -1.0, 0.0)
		if a >= Stage.FLOOD_DRAIN_AT and a < Stage.FLOOD_DRAIN_AT + 10 and _once(s, "drain%d" % vl): sfx.play("drain_gurgle", -3.0, 0.0)
	for k in Stage.AQUA_TANKS.size():
		var ti: int = Stage.AQUA_TANKS[k]
		var hp := Sim.obj_field(s, ti, D.O_HP)
		var key := "tankhp%d" % k
		if Sim.obj_state(s, ti) == 0 and hp < int(aqua_seen.get(key, hp)): sfx.play("glass_crack", -3.0, 0.1)
		aqua_seen[key] = hp
		var tl := Sim.obj_last(s, ti)
		if Sim.obj_state(s, ti) == 1 and tl >= 0 and s.frame - tl < 10 and _once(s, "burst%d_%d" % [k, tl]):
			sfx.play("tank_burst", 0.0, 0.05)
			var p: Array = Stage.layout(s)["plats"][Sim.obj_field(s, ti, D.O_A)]
			if fx != null: fx.burst(FighterView.sim_to_world((p[0] + p[1]) / 2, 1200, (p[2] + p[3]) / 2), Color(0.55, 0.85, 1.0), 2.6)
	var objs: Array = Stage.layout(s)["objs"]
	for gi in Stage.AQUA_GEYSERS:
		var gl := Sim.obj_last(s, gi)
		var e: Dictionary = objs[gi]
		if Stage.geyser_state(s, e) == 2 and _once(s, "spout%d_%d" % [gi, s.stage_timer / int(e["cycle"])]): sfx.play("geyser_whoosh", -3.0, 0.08)
		if gl >= 0 and s.frame - gl < 2 and _once(s, "launch%d_%d" % [gi, gl]) and fx != null:
			var bx: Array = e["box"]
			fx.burst(FighterView.sim_to_world((bx[0] + bx[1]) / 2, 200, (bx[2] + bx[3]) / 2), Color(0.8, 0.95, 1.0), 1.6)
	var cl := Sim.obj_last(s, Stage.AQUA_CLAM)
	if cl >= 0 and s.frame - cl < 10 and _once(s, "clam%d" % cl):
		sfx.play("clam_snap", 0.0 if Sim.obj_field(s, Stage.AQUA_CLAM, D.O_OWNER) > 0 else -4.0, 0.05)
	if Stage.clam_t(s, Stage.AQUA_CLAM) == Stage.CLAM_GIVE_AT and s.hazards == 1 and _once(s, "give%d" % (s.stage_timer / Stage.CLAM_EVERY)):
		sfx.play("pickup", -4.0, 0.0)

## Stormbreak Galleon: the wheel's creak as the helm is thrown (with a groan of the timbers), a splash over the low rail
## as she heels, the boom's swish as it swings across. Castaway Island: the dig (a burst of sand) and a pickup blip.
func _galleon_sounds(s: SimState) -> void:
	var hl := Stage.helm_ago(s)
	if hl >= 0:
		var thrown := s.frame - hl
		if hl < 10 and _once(s, "helm%d" % thrown): sfx.play("wheel_creak", 0.0, 0.05)
		var u := Stage.heel_t(s)
		if u >= 0 and u < 10 and _once(s, "heel%d" % thrown): sfx.play("wave", -4.0, 0.1)
		if u >= Stage.BOOM_FROM and u < Stage.BOOM_FROM + 10 and _once(s, "boom%d" % thrown): sfx.play("boom_swish", 1.0, 0.05)
	var dg := Stage.dig_ago(s)
	if dg >= 0 and dg < 10 and _once(s, "dig%d" % (s.frame - dg)):
		sfx.play("dig", 0.0, 0.05)
		sfx.play("pickup", -6.0, 0.0)
		var xp: Array = Stage.layout(s)["objs"][Stage.ISLAND_DIG]["pos"]
		if fx != null: fx.burst(FighterView.sim_to_world(xp[0], 300, xp[2]), Color(0.9, 0.8, 0.55), 1.8)

## Skyhook Dock: the winch's ratchet as it's let go, a heavy whoosh as the net swings round; the zip line's whizz.
func _dock_sounds(s: SimState) -> void:
	var wl := Stage.winch_ago(s)
	if wl >= 0:
		var hit := s.frame - wl
		if wl < 10 and _once(s, "winch%d" % hit): sfx.play("winch_ratchet", 0.0, 0.05)
		if wl >= Stage.WINCH_WARN and wl < Stage.WINCH_WARN + 10 and _once(s, "netswing%d" % hit): sfx.play("whoosh_heavy", 2.0, 0.05)
	var zl := Sim.obj_last(s, Stage.DOCK_ZIP)
	if zl >= 0 and s.frame - zl < 10 and _once(s, "dzip%d" % zl): sfx.play("zip_whizz", -1.0, 0.08)

## Gearworks Foundry's ladle: the chain lever's clank and the iron's hiss as it starts to tip, a heavy pour as it comes
## down into the channel (2026-11-28).
func _foundry_sounds(s: SimState) -> void:
	var la := Stage.ladle_ago(s)
	if la < 0: return
	var pulled := s.frame - la
	if la < 10 and _once(s, "ladle%d" % pulled): sfx.play("winch_ratchet", -4.0, 0.15)
	if la >= 20 and la < 30 and _once(s, "ladlehiss%d" % pulled): sfx.play("pour_hiss", -6.0, 0.05)
	if la >= Stage.LADLE_WARN and la < Stage.LADLE_WARN + 10 and _once(s, "ladlepour%d" % pulled): sfx.play("pour_hiss", 2.0, 0.05)

## Clocktower Square's bell: a creak as it starts to swing, the great BONG as it rings (2026-11-28).
func _bell_sounds(s: SimState) -> void:
	var ba := Stage.bell_ago(s)
	if ba < 0: return
	var rung := s.frame - ba
	if ba < 10 and _once(s, "bellhit%d" % rung): sfx.play("hit_heavy", -6.0, 0.05)
	if ba >= Stage.BELL_WIND and ba < Stage.BELL_WIND + 10 and _once(s, "bellbong%d" % rung): sfx.play("bell_bong", 3.0, 0.0)

## Rivetworks Depot's cart: its horn as it's sent, the rumble of its wheels as it rolls (2026-11-28).
func _depot_sounds(s: SimState) -> void:
	var ca := Stage.cart_ago(s)
	if ca < 0: return
	var sent := s.frame - ca
	if ca < 10 and _once(s, "carthorn%d" % sent): sfx.play("cart_horn", 0.0, 0.03)
	if ca >= Stage.CART_WARN and ca < Stage.CART_WARN + 10 and _once(s, "cartroll%d" % sent): sfx.play("cart_rumble", 1.0, 0.05)

## Sunscorch Ruins' sun idol: a clunk as it's hit and the ground rumbling as the ball rises, the ball rolling, a soft
## crunch as it sinks (2026-11-28).
func _idol_sounds(s: SimState) -> void:
	var ia := Stage.idol_ago(s)
	if ia < 0: return
	var hit := s.frame - ia
	if ia < 10 and _once(s, "idolhit%d" % hit):
		sfx.play("hit_heavy", -6.0, 0.05)
		sfx.play("idol_rumble", 0.0, 0.03)
	if ia >= Stage.ROLL_WARN and ia < Stage.ROLL_WARN + 10 and _once(s, "idolroll%d" % hit): sfx.play("stone_roll", 2.0, 0.05)
	if ia >= Stage.ROLL_WARN + Stage.ROLL_TIME and ia < Stage.ROLL_WARN + Stage.ROLL_TIME + 10 and _once(s, "idolsink%d" % hit): sfx.play("crunch", -4.0, 0.1)

## Frostpeak's snowball cannon: its crank ratcheting round as it's taken, a thump at each shot, a splat for each snowball
## that stops (2026-11-28).
func _cannon_sounds(s: SimState) -> void:
	var ca := Stage.cannon_ago(s)
	if ca < 0 or Stage.cannon_state(s) == 0: return
	var hit := s.frame - ca
	if ca < 10 and _once(s, "snowcrank%d" % hit): sfx.play("winch_ratchet", -3.0, 0.1)
	for k in Stage.CANNON_SHOTS:
		var u := ca - Stage.CANNON_AIM - k * Stage.CANNON_GAP
		if u >= 0 and u < 8 and _once(s, "snowshot%d_%d" % [hit, k]): sfx.play("snow_thump", 0.0, 0.08)
		if Stage.snow_spent(s, k) and _once(s, "snowsplat%d_%d" % [hit, k]): sfx.play("snow_splat", -2.0, 0.12)

## Clawtrap Arcade's pinball bumpers: a ding at each bounce (2026-11-28).
func _bumper_sounds(s: SimState) -> void:
	for i in mini(Sim.obj_count(s), Stage.BUMPERS.size()):
		var last := Sim.obj_last(s, i)
		if last >= 0 and s.frame - last < 6 and _once(s, "ding%d_%d" % [i, last]): sfx.play("bumper_ding", -2.0, 0.06)

## (--demo screenshots) the --upg-<what>-at= frames: see upg_at.
func _upg_demo() -> void:
	var fr := state.frame
	var has := func(what: String) -> bool: return upg_at.has(what) and (upg_at[what] as Array).has(fr)
	var put := func(p: int, x: int, y: int, z: int, face: int) -> void:
		if p >= state.fighters.size(): return
		var f: PackedInt32Array = state.fighters[p]
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
		f[D.F_GRAB] = -1; f[D.F_HITSTOP] = 0; f[D.F_HITSTUN] = 0; f[D.F_INVULN] = 0; f[D.F_POLE] = -1
		f[D.F_GROUNDED] = 1
		f[D.F_X] = x; f[D.F_Y] = y; f[D.F_Z] = z; f[D.F_FACE] = face
		Sim._set_state(f, D.S_IDLE)
	if has.call("roof") and state.stage_phase == Stage.PH_SHIP:
		put.call(1, 5400, Stage.CABIN_Y, -6500, 3072)
		var hp: Array = Stage.layout(state)["objs"][Stage.SHIP_HELM]["pos"]
		put.call(0, hp[0] - 800, hp[1], hp[2], 1024)
		Sim.toggle_switch(state, Stage.SHIP_HELM, 0)
	if has.call("island") and state.stage_phase != Stage.PH_ISLAND:
		Sim._set_phase(state, Stage.PH_ISLAND)
		Sim._begin_island(state)
	if has.call("dig") and state.stage_phase == Stage.PH_ISLAND:
		var xp: Array = Stage.layout(state)["objs"][Stage.ISLAND_DIG]["pos"]
		put.call(0, xp[0] - 900, 0, xp[2] - 300, 1024)
		Sim.toggle_switch(state, Stage.ISLAND_DIG, 0)
	if has.call("net") and (state.stage_phase == Stage.PH_DOCK or state.stage_phase == Stage.PH_WARN):
		var wp: Array = Stage.layout(state)["objs"][Stage.DOCK_WINCH]["pos"]
		put.call(0, wp[0] - 1500, 0, wp[2], 1024)
		var a := 3100
		put.call(1, Stage.WINCH_AT[0] + Stage.NET_R * FX.sin_q(a) / 4096, 0, Stage.WINCH_AT[1] + Stage.NET_R * FX.cos_q(a) / 4096, 1024)
		Sim.toggle_switch(state, Stage.DOCK_WINCH, 0)
	# (2026-11-28) "ladle": P1 by the lever pulls it, P2 in the channel; "bell": P1 rings it, P2 on the cobbles near it
	# and P3 on the plinth; "cart": P1 sends it, P2 on the track
	if has.call("ladle") and state.stage_phase == Stage.PH_FOUNDRY:
		var lp: Array = Stage.layout(state)["objs"][Stage.FOUNDRY_LADLE]["pos"]
		put.call(0, lp[0] + 900, 0, lp[2], 3072)
		put.call(1, -1200, 0, (Stage.LADLE_STRIP[2] + Stage.LADLE_STRIP[3]) / 2, 1024)
		Sim.toggle_switch(state, Stage.FOUNDRY_LADLE, 0)
	if has.call("bell") and (state.stage_phase == Stage.PH_CLOCK or state.stage_phase == Stage.PH_MIDNIGHT):
		put.call(0, Stage.BELL_AT[0] - 300, 0, Stage.BELL_AT[1] - 1300, 0)
		put.call(1, Stage.BELL_AT[0] - 2600, 0, Stage.BELL_AT[1] - 1600, 1024)
		put.call(2, 1000, 1500, -1000, 1024)
		Sim.toggle_switch(state, Stage.CLOCK_BELL, 0)
	if has.call("cart") and state.stage_phase == Stage.PH_DEPOT:
		var cx := Stage.cart_x(state)
		put.call(0, cx - Stage.CART_HL - 700 if cx < 0 else cx + Stage.CART_HL + 700, 0, Stage.CART_Z, 1024 if cx < 0 else 3072)
		put.call(1, -800, 0, Stage.CART_Z + 100, 3072)
		Sim.toggle_switch(state, Stage.DEPOT_CART, 0)
	# (2026-11-28) "idol": P1 by the idol hits it, P2 in its lane; "cannon": P1 by the cannon takes it, P2 out on the ice
	# (P1's nearest foe), the others well away; "bumper": P2 runs into a bumper (P3 into another)
	if has.call("idol") and state.stage_phase == Stage.PH_RUINS:
		var ip: Array = Stage.layout(state)["objs"][Stage.RUINS_IDOL]["pos"]
		put.call(0, ip[0] + 1100, 0, ip[2] - 200, 3072)
		put.call(1, Stage.ROLL_X + 150, 0, -1800, 0)
		put.call(2, -6000, 0, -2600, 1024)
		state.objs[Stage.RUINS_IDOL * D.O_SIZE + D.O_TIMER] = 0
		Sim.toggle_switch(state, Stage.RUINS_IDOL, 0)
	if has.call("cannon") and (state.stage_phase == Stage.PH_FROST or state.stage_phase == Stage.PH_BLIZZARD):
		put.call(0, Stage.CANNON_AT[0] + 1300, 0, Stage.CANNON_AT[1] - 300, 3072)
		put.call(1, 2600, 0, 1000, 2048)
		put.call(2, -6400, 2600, 6400, 1024)
		put.call(3, 6400, 2600, -6400, 3072)
		state.objs[Stage.FROST_CANNON * D.O_SIZE + D.O_TIMER] = 0
		Sim.toggle_switch(state, Stage.FROST_CANNON, 0)
	if has.call("bumper") and Stage.has_bumpers(state):
		var b1: Array = Stage.BUMPERS[1]
		var r1: int = FighterDB.hurt_r[state.fighters[1][D.F_CHAR]] + Stage.BUMPER_R + 20
		put.call(1, b1[0] - r1 * 2 / 5, 0, b1[1] + r1 * 9 / 10, 2048 - 300)
		if state.fighters.size() > 2:
			var b0: Array = Stage.BUMPERS[0]
			put.call(2, b0[0] + FighterDB.hurt_r[state.fighters[2][D.F_CHAR]] + Stage.BUMPER_R + 20, 0, b0[1], 3072)
	if has.call("zip") and (state.stage_phase == Stage.PH_DOCK or state.stage_phase == Stage.PH_WARN) and state.fighters.size() > 1:
		var zf: PackedInt32Array = state.fighters[1]
		var zdef: Dictionary = FighterDB.defs[zf[D.F_CHAR]]
		var ze: Dictionary = Stage.layout(state)["objs"][Stage.DOCK_ZIP]
		for g in state.fighters:   # (let go of them if someone holds them)
			if g[D.F_GRAB] == 1: g[D.F_GRAB] = -1
		zf[D.F_INVULN] = 0
		var zq := Sim.zip_point(ze, Sim.obj_field(state, Stage.DOCK_ZIP, D.O_A), 4500)
		zf[D.F_VX] = 0; zf[D.F_VY] = 0; zf[D.F_VZ] = 0
		zf[D.F_GRAB] = -1; zf[D.F_HITSTOP] = 0; zf[D.F_HITSTUN] = 0
		zf[D.F_X] = zq[0]; zf[D.F_Y] = zq[1] - int(zdef["hurt_height"]) - 300; zf[D.F_Z] = zq[2]
		zf[D.F_GROUNDED] = 0; zf[D.F_POLECD] = 0
		if zf[D.F_ITEM] >= 0:
			state.items[zf[D.F_ITEM]][D.I_STATE] = D.IS_NONE   # (whatever they held: gone, for the picture)
			zf[D.F_ITEM] = -1
		zf[D.F_POLE] = Stage.DOCK_ZIP
		zf[D.F_PANG] = 4500
		zf[D.F_PDIR] = 1
		Sim._set_state(zf, D.S_ZIP)
		Sim._zip_place(state, zf, zdef, ze, Sim.obj_field(state, Stage.DOCK_ZIP, D.O_A), 4500)

func _once(s: SimState, what: String) -> bool:
	var k := "%d:%s" % [s.round_no, what]
	if voice_once.has(k): return false
	voice_once[k] = true
	if voice_once.size() > 400:
		# (a long match on a hazard stage: forget the rounds already over, never this one. Clearing it all made the
		# whole round intro, the stage call, FIGHT! and the hazard horns play again in the middle of the fight)
		var here := "%d:" % s.round_no
		for key in voice_once.keys():
			if not String(key).begins_with(here): voice_once.erase(key)
	return true

func _attack_voice(p: int, f: PackedInt32Array, mn: String) -> void:
	var who := _who(f)
	match mn:
		"fusion1", "fusion2":
			sfx.say(p, who, mn, 3)
			if randf() < 0.3: sfx.announce("fusion", false, 0.4)
		"throw": sfx.say(p, who, "throw", 2, 0.5)
		# Like the original, in-fight chatter is mostly wordless shouts (atk = "Hah!", "Hyah!" ...);
		# the spoken phrases only come out some of the time on the bigger moves.
		"dash_p", "dash_k": sfx.say(p, who, "dash" if randf() < 0.5 else "atk", 1, 0.3)
		"p3", "k1", "air_k", "pc_p2", "pc_k1", "pole_kick", "hammer", "spear2", "shield_bash": sfx.say(p, who, "heavy" if randf() < 0.4 else "atk", 1, 0.25)
		"shoot", "toss", "grab", "rocket", "shotgun", "dodge", "backstep": pass
		"drive", "drive_air": sfx.say(p, who, "heavy", 2, 0.5)
		_: sfx.say(p, who, "atk", 1, 0.1)

## Announcer and once-per-round calls driven by the round, the stage and the stones.
func _voice_cues(s: SimState) -> void:
	var r := s.round_no
	# the sim's frame counter runs on across rounds, so time round-start calls from the round's own start
	if not round_start.has(r): round_start[r] = s.frame
	var rf: int = s.frame - round_start[r]
	var names := r == 0 and _two_fighters(s)
	# round start: names (1v1), round call, one fighter's intro line, then the fight call
	if rf >= 2 and _once(s, "start"):
		if Boss.is_idol(s): sfx.announce("idol_intro")
		elif Boss.active(s): sfx.announce("colossus_intro")
		elif Mobs.active(s): sfx.announce("gauntlet_intro")
		elif training and r == 0: sfx.announce("training_mode")
		elif survival and survival_wins == 0 and r == 0 and daily.is_empty(): sfx.announce("survival_mode")
		elif r == 0: sfx.announce(STAGE_CALLS[clampi(s.stage_id, 0, STAGE_CALLS.size() - 1)])
		if not demo: sfx.ambience("amb_" + STAGE_MUSIC[clampi(s.stage_id, 0, STAGE_MUSIC.size() - 1)])   # (a new fight on the galleon starts back on the ship)
		if names:
			sfx.announce("name_" + _who(s.fighters[0]), false)
			sfx.announce("name_" + _who(s.fighters[1]), false)
		# Versus' later rounds: the HUD shows ROUND 2 / 3 ... or FINAL ROUND, and the announcer says it (round_2,
		# ... round_5, final_round); everything else (and ROUND 6+) is "ready" / "here we go"
		var call: String = hud.round_call(s, s.wins) if hud != null else "READY..."
		if call == "FINAL ROUND": sfx.announce("final_round", false)
		elif call.begins_with("ROUND ") and int(call.substr(6)) <= 5: sfx.announce("round_%d" % int(call.substr(6)), false)
		else: sfx.announce("ready" if r % 2 == 0 else "here_we_go", false)
		prev_alive = _alive(s)
		prev_phase = s.stage_phase
		prev_lift_up = false
	if rf >= 20 and not names and _once(s, "intro"):
		var seats := []
		for p in s.fighters.size():
			if s.fighters[p][D.F_ACTIVE] == 1: seats.append(p)
		if not seats.is_empty():
			var p: int = seats[randi() % seats.size()]
			sfx.say(p, _who(s.fighters[p]), "intro", 2)
	if s.countdown > 0 and s.training == 0:
		# the 3-2-1: a clank on each number, the bell and the call on GO; perfect / false starts get their own sound
		if Sim.counting_down(s):
			var num: int = (s.countdown - s.start_t - 1) / Sim.COUNT_STEP + 1
			if _once(s, "count%d" % num): sfx.play("clank", -6.0, 0.0)
		elif _once(s, "fight"):
			sfx.play("bell", -2.0, 0.0)
			sfx.announce("fight" if r % 2 == 0 else "go", false)
		if Sim.from_go(s) <= Sim.START_LATE + s.start_shift + 1:
			for p in s.fighters.size():
				var sf: PackedInt32Array = s.fighters[p]
				if sf[D.F_ACTIVE] == 0: continue
				if sf[D.F_START] == Sim.START_PERFECT and _once(s, "perfect%d" % p):
					sfx.play("zap", 0.0, 0.0)
					fx.burst(FighterView.sim_to_world(sf[D.F_X], sf[D.F_Y] + 900, sf[D.F_Z]), Color(0.45, 0.85, 1.0), 1.4)
				elif sf[D.F_START] == Sim.START_STUMBLED and _once(s, "false%d" % p):
					sfx.play("block", 0.0, 0.0)
	elif rf >= 50 and _once(s, "fight"):
		sfx.announce("fight" if r % 2 == 0 else "go", false)
	# down to two
	var alive := _alive(s)
	if alive == 2 and prev_alive > 2 and s.round_over == 0 and _once(s, "twoleft"):
		sfx.announce("two_left", false, 0.8)
	prev_alive = alive
	# round result
	if s.round_over == 40 and _once(s, "result"):
		if s.winner >= 0:
			var wf: PackedInt32Array = s.fighters[s.winner]
			var who := _who(wf)
			var same_char := 0
			for f in s.fighters:
				if f[D.F_ACTIVE] == 1 and f[D.F_CHAR] == wf[D.F_CHAR]: same_char += 1
			if Boss.is_idol(s): sfx.announce("idol_down", false)
			elif Boss.active(s): sfx.announce("boss_down", false)
			elif Mobs.active(s): sfx.announce("gauntlet_clear", false)
			elif s.teams == 0:
				# a fighter without a recorded name call gets "Player N wins"
				var named := same_char == 1 and ResourceLoader.exists(sfx.VOICE_DIR + "wins_" + who + ".wav")
				sfx.announce(("wins_" + who) if named else ("p%d_wins" % (s.winner + 1)), false)
			var maxhp: int = FighterDB.defs[wf[D.F_CHAR]]["hp"]
			_result_call = ""
			if wf[D.F_HP] >= maxhp:
				sfx.announce("perfect", false)
				_result_call = "perfect"
			elif wf[D.F_HP] * 5 < maxhp and not (s.time_limit > 0 and s.fight_timer >= s.time_limit):
				sfx.announce("comeback", false)
				_result_call = "comeback"
			sfx.say(s.winner, who, "win", 3, 1.0, 1.8)
		else:
			var active := 0
			for f in s.fighters: active += f[D.F_ACTIVE]
			if s.time_limit > 0 and s.fight_timer >= s.time_limit + Sim.SUDDEN_TICKS: sfx.announce("time_up", false)
			else: sfx.announce("double_ko" if active == 2 else "draw", false)
	# foundry: the furnace overflows once a minute
	if Stage.flood_state(s) == 1 and _once(s, "flood%d" % (s.stage_timer / Stage.FLOOD_CYCLE)): sfx.announce("flood")
	if s.stage_phase == Stage.PH_ARCADE and Stage.shift_warning(s) > 0 and _once(s, "tilt"): sfx.play("grind", 0.0, 0.0)
	# the boss: a slam for the stomp, a heavy whoosh for the sweep, steam, the mortar's thump
	if Boss.active(s):
		var bst: int = s.boss[Boss.B_STATE]
		if bst != prev_boss_state:
			match bst:
				Boss.BS_STOMP: sfx.play("explosion", 2.0, 0.05); sfx.play("hit_heavy", 0.0, 0.05)
				Boss.BS_SWEEP: sfx.play("whoosh_heavy", 3.0, 0.05)
				Boss.BS_VENT: sfx.play("zap", -2.0, 0.05); sfx.play("whoosh_big", 0.0, 0.05)
				Boss.BS_BARRAGE: sfx.play("cannon", -2.0, 0.05)
				Boss.BS_DEAD: sfx.play("crunch", 3.0, 0.0); sfx.play("ko", 2.0, 0.0)
				Boss.BS_STOMP_WIND, Boss.BS_SWEEP_WIND, Boss.BS_VENT_WIND: sfx.play("horn", -8.0, 0.1)
			prev_boss_state = bst
	# the Idol: a rumble as a hand starts to drop, a crash as it lands; the gaze hums, then burns
	if Boss.is_idol(s):
		var gzs := Boss.gaze_state(s)
		if gzs != prev_gaze:
			if gzs == 1: sfx.play("zap", -4.0, 0.0)
			elif gzs == 2: sfx.play("whoosh_big", 2.0, 0.0); sfx.play("ignite", 0.0, 0.0)
			prev_gaze = gzs
		# the Remix's third phase: a roar as it begins, a hum as the circles light, the sunfire bursting up
		if Boss.phase3(s) and _once(s, "sunfall_start"): sfx.play("horn", 0.0, 0.0); sfx.play("ignite", 2.0, 0.0)
		var sfs := Boss.sunfall_state(s)
		if sfs != prev_sunfall:
			if sfs == 1: sfx.play("zap", -2.0, 0.0)
			elif sfs == 2:
				sfx.play("explosion", 2.0, 0.05); sfx.play("ignite", 0.0, 0.0)
				for k in Boss.SUN_SPOTS:
					var sp: Array = Boss.sunfall_spot(s, k)
					fx.burst(FighterView.sim_to_world(sp[0], 300, sp[1]), Color(1.0, 0.6, 0.2), 2.4)
			prev_sunfall = sfs
		for h in 2:
			var hd: Array = Boss.hand(s, h)
			if hd[3] != prev_hand_state[h]:
				match hd[3]:
					Boss.H_FALL: sfx.play("whoosh_heavy", 0.0, 0.1)
					Boss.H_REST:
						sfx.play("explosion", 1.0, 0.1); sfx.play("crunch", 0.0, 0.1)
						fx.burst(FighterView.sim_to_world(hd[0], hd[1] + 200, hd[2]), Color(0.85, 0.72, 0.55), 2.0)
				prev_hand_state[h] = hd[3]
	# KO race: a puff in the player's colour and a chime where a knocked-out fighter drops back in
	if Sim.respawn_on(s):
		for p in mini(s.fighters.size(), 4):
			var rf2: PackedInt32Array = s.fighters[p]
			var out: bool = rf2[D.F_ACTIVE] == 1 and rf2[D.F_STATE] == D.S_KO
			if prev_ko[p] and not out and rf2[D.F_ACTIVE] == 1 and s.round_over == 0:
				fx.burst(FighterView.sim_to_world(rf2[D.F_X], rf2[D.F_Y] + 800, rf2[D.F_Z]), FighterView.player_color(p), 2.0)
				sfx.play("pickup", 0.0, 0.05)
			prev_ko[p] = out
	# gauntlet: a call for each new wave, a crack and clatter as a soldier breaks
	if Mobs.active(s):
		if s.mob_wave > 0 and s.mob_wave < Mobs.waves(s).size() and _once(s, "mobwave%d" % s.mob_wave): sfx.announce("next_wave")
		for i in Mobs.MAX:
			var down: bool = s.mobs[Mobs.idx(i, Mobs.M_ACTIVE)] == 1 and s.mobs[Mobs.idx(i, Mobs.M_STATE)] == Mobs.MS_DOWN
			if down and not mob_was_down[i]:
				sfx.play("crate_break", 0.0, 0.1)
				fx.burst(FighterView.sim_to_world(s.mobs[Mobs.idx(i, Mobs.M_X)], 900, s.mobs[Mobs.idx(i, Mobs.M_Z)]), Color(0.8, 0.6, 0.35), 1.0)
			mob_was_down[i] = down
	# galleon: a wave crashing over the rail (the announcer warns of every other one)
	var wv := Stage.wave_state(s)
	if wv == 1 and _once(s, "wavecall%d" % (s.stage_timer / Stage.WAVE_EVERY)) and (s.stage_timer / Stage.WAVE_EVERY) % 2 == 0:
		sfx.announce("big_wave", false)
	if wv == 2 and _once(s, "wave%d" % (s.stage_timer / Stage.WAVE_EVERY)): sfx.play("wave", 3.0, 0.05)
	# depot: a klaxon before the belts turn round, a clank when the crane lets go
	if Stage.belts_about_to_turn(s) and _once(s, "klaxon%d" % (s.stage_timer / Stage.BELT_CYCLE)):
		sfx.play("horn", -5.0, 0.0)   # (horn.wav is 6 dB hotter than the other effects and this one repeats all fight)
		if _once(s, "beltcall%d" % (s.stage_timer / (Stage.BELT_CYCLE * 4))): sfx.announce("belts_reversing", false, 0.4)
	if Stage.crane_state(s) == 2 and _once(s, "crane%d" % (s.stage_timer / Stage.CRANE_EVERY)):
		sfx.play("clank", 0.0, 0.05)
	# ruins: a rumble behind the gate, the call, the boulder thundering past; spikes rattle and snap up
	var bs := Stage.boulder_state(s)
	var bcyc := s.stage_timer / Stage.BOULDER_EVERY
	if bs == 1 and _once(s, "rumble%d" % bcyc):
		sfx.play("grind", -2.0, 0.0)
		if bcyc % 2 == 0: sfx.announce("boulder", false, 0.3)
	if bs == 2 and _once(s, "roll%d" % bcyc):
		sfx.play("whoosh_heavy", 2.0, 0.0)
		sfx.play("crunch", -2.0, 0.1)
	# clawtrap: the claw whirs down, clanks into its sweep, and a prize thumps down at the end;
	# pistons hiss as they rise
	var cst := Stage.claw_state(s)
	var ccyc := s.stage_timer / Stage.CLAW_EVERY
	if cst == 1 and _once(s, "clawdown%d" % ccyc):
		sfx.play("grind", -4.0, 0.0)
		if ccyc % 2 == 0: sfx.announce("the_claw", false, 0.3)
	if cst == 2 and _once(s, "clawsweep%d" % ccyc):
		sfx.play("clank", 0.0, 0.0)
		sfx.play("whoosh_heavy", 0.0, 0.0)
	if Stage.layout(s).get("claw", false) and s.hazards == 1:
		for pl in Stage.layout(s)["plats"]:
			if Stage.is_piston(pl) and (s.stage_timer + pl[7]) % Stage.PISTON_CYCLE == Stage.PISTON_RISE_AT and _once(s, "piston%d_%d" % [pl[7], s.stage_timer / Stage.PISTON_CYCLE]):
				sfx.play("whoosh", -8.0, 0.1)
	if s.stage_phase == Stage.PH_RAIL: _rail_sounds(s)
	if s.stage_phase == Stage.PH_MANOR: _manor_sounds(s)
	if s.stage_phase == Stage.PH_CANOPY: _canopy_sounds(s)
	if s.stage_phase == Stage.PH_SCRAP: _scrap_sounds(s)
	if s.stage_phase == Stage.PH_AQUA: _aqua_sounds(s)
	if s.stage_phase == Stage.PH_SHIP or s.stage_phase == Stage.PH_ISLAND: _galleon_sounds(s)
	if s.stage_phase == Stage.PH_DOCK or s.stage_phase == Stage.PH_WARN: _dock_sounds(s)
	if s.stage_phase == Stage.PH_FOUNDRY: _foundry_sounds(s)
	if s.stage_phase == Stage.PH_CLOCK or s.stage_phase == Stage.PH_MIDNIGHT: _bell_sounds(s)
	if s.stage_phase == Stage.PH_DEPOT: _depot_sounds(s)
	if s.stage_phase == Stage.PH_RUINS: _idol_sounds(s)
	if s.stage_phase == Stage.PH_FROST or s.stage_phase == Stage.PH_BLIZZARD: _cannon_sounds(s)
	if Stage.has_bumpers(s): _bumper_sounds(s)
	# frostpeak: a creak as the rings show, the icicles shattering as they land
	var ist := Stage.icicle_state(s)
	var icyc: int = s.stage_timer / Stage.ICICLE_EVERY + s.stage_phase * 100   # (the blizzard starts its count again)
	# the blizzard's gusts: the wind rising, then a long rush
	var gst := Stage.gust_state(s)
	if gst == 1 and _once(s, "howl%d" % icyc): sfx.play("whoosh_big", -4.0, 0.0)
	if gst == 2 and _once(s, "gust%d" % icyc):
		sfx.play("whoosh_heavy", 3.0, 0.0)
		sfx.play("whoosh_big", 0.0, 0.0)
	if ist == 1 and _once(s, "creak%d" % icyc):
		sfx.play("grind", -6.0, 0.15)
		if icyc % 2 == 0: sfx.announce("icicles", false, 0.2)
	if s.stage_timer % Stage.ICICLE_EVERY == Stage.ICICLE_HIT_AT and Stage.layout(s).get("icicles", false) and s.hazards == 1 and _once(s, "shatter%d" % icyc):
		sfx.play("crate_break", 2.0, 0.15)
		sfx.play("crunch", 0.0, 0.1)
		for sp in Stage.icicle_spots(s): fx.burst(FighterView.sim_to_world(sp[0], 300, sp[1]), Color(0.8, 0.92, 1.0), 1.2)
	var ss := Stage.spike_state(s)
	var scyc := s.stage_timer / Stage.SPIKE_CYCLE
	if ss == 1 and _once(s, "rattle%d" % scyc):
		sfx.play("clank", -6.0, 0.1)
		if scyc == 1: sfx.announce("spike_traps", false, 0.2)
	if ss == 2 and _once(s, "spikes%d" % scyc): sfx.play("block", 0.0, 0.1)
	# ruins: the stone face draws breath and roars fire; the slot machine's reels clunk to a stop
	var fs := Stage.fire_state(s)
	var fcyc := (s.stage_timer + Stage.FIRE_OFFSET) / Stage.FIRE_EVERY
	if fs == 1 and _once(s, "facewarn%d" % fcyc): sfx.play("grind", -4.0, 0.2)
	if fs == 2 and _once(s, "facefire%d" % fcyc):
		sfx.play("ignite", 4.0, 0.0)
		sfx.play("whoosh_heavy", 0.0, 0.0)
	if s.gimmick[0] == 1:
		for stop in [60, 100, 140]:
			if s.gimmick[1] == stop: sfx.play("clank", -2.0, 0.05)
		if s.gimmick[1] == 1: sfx.play("grind", -8.0, 0.3)
	if s.gimmick[0] == 2 and s.gimmick[1] == 1:
		if s.gimmick[2] == 4 and s.gimmick[3] == 4 and s.gimmick[4] == 4:
			sfx.play("bell", 2.0, 0.0); sfx.play("chest_open", 0.0, 0.0)
		elif s.gimmick[2] == s.gimmick[3] or s.gimmick[3] == s.gimmick[4] or s.gimmick[2] == s.gimmick[4]:
			sfx.play("chest_pop", 0.0, 0.0)
		else:
			sfx.play("zap", -2.0, 0.0)
	# clocktower: three tolls of the bell, a warning call, then the hand grinds round the square
	var hs := Stage.hand_state(s)
	if hs > 0:
		var ht := Stage.hand_times(s)   # (midnight has its own, quicker timetable)
		var cyc: int = s.stage_timer / ht[0] + s.stage_phase * 100
		var ct: int = s.stage_timer % ht[0]
		if hs == 1:
			var toll: int = (ct - ht[1]) / 60
			if _once(s, "bell%d_%d" % [cyc, toll]): sfx.play("bell", 2.0 if toll == 0 else 0.0, 0.0)
			if toll == 0 and _once(s, "clockcall%d" % cyc): sfx.announce("clock_strikes", true, 0.5)
		elif _once(s, "grind%d" % cyc):
			sfx.play("grind", 1.0, 0.0)
	# midnight coming (the last five seconds before the square changes): a toll a second
	if s.stage_phase == Stage.PH_CLOCK and Stage.shift_warning(s) > 0 and _once(s, "twelve%d" % Stage.shift_warning(s)):
		sfx.play("bell", 1.0, 0.0)
	# the clock: a warning at thirty seconds, then Sudden Death
	if s.round_over == 0 and s.time_limit > 30 * 60 and s.fight_timer >= s.time_limit - 30 * 60 and _once(s, "thirty"): sfx.announce("thirty_seconds", false)
	if Sim.is_sudden_death(s) and _once(s, "sudden"): sfx.announce("sudden_death")
	# stage phases
	if s.stage_phase != prev_phase:
		match s.stage_phase:
			Stage.PH_WARN: sfx.announce("dock_breaking")
			Stage.PH_FALL:
				sfx.announce("freefall", false)
				for p in s.fighters.size():
					var f: PackedInt32Array = s.fighters[p]
					if f[D.F_ACTIVE] == 1 and f[D.F_HP] > 0: sfx.say(p, _who(f), "fall", 2, 0.4, 1.6 + p * 1.2)
			Stage.PH_DECK: sfx.announce("airship")
			Stage.PH_SINK:
				sfx.play("crunch", 3.0, 0.0)
				sfx.announce("ship_breaking", true, 0.3)
			Stage.PH_ISLAND:
				sfx.announce("castaway_island", true, 0.6)
				sfx.ambience("amb_island")
			Stage.PH_MELT: sfx.play("crunch", 3.0, 0.0)
			Stage.PH_BLIZZARD: sfx.play("whoosh_heavy", 2.0, 0.0)   # the weather closes in
			Stage.PH_MIDNIGHT:   # the clock strikes twelve: the hour stones grind up out of the dial
				sfx.play("bell", 3.0, 0.0)
				sfx.play("grind", 0.0, 0.0)
			Stage.PH_TILT:
				sfx.play("clank", 2.0, 0.0)
				sfx.announce("here_we_go", true, 0.2)
		prev_phase = s.stage_phase
	# cargo lift starting to rise (first time each round)
	if s.stage_phase == Stage.PH_DOCK:
		var up := false
		for pl in Stage.layout(s)["plats"]:
			if Stage.is_lift(pl) and Stage.top_of(s, pl) > 0: up = true
		if up and not prev_lift_up and rf > 150 and _once(s, "lift"): sfx.announce("lift", false)
		prev_lift_up = up
	# stones appearing
	for g in mini(s.stones.size(), prev_stone_state.size()):
		var gs: int = s.stones[g][D.G_STATE]
		if gs == D.GS_FREE and prev_stone_state[g] == D.GS_SPAWN_WAIT and s.round_over == 0 and rf > 150:
			if _once(s, "stone_first"): sfx.announce("stone_appears", false)
		if gs == D.GS_FREE and prev_stone_state[g] == D.GS_HELD: stone_freed_at[g] = s.frame
		if gs == D.GS_SPAWN_WAIT: stone_holder[g] = -1
		if gs == D.GS_HELD and prev_stone_state[g] != D.GS_HELD:
			var o: int = s.stones[g][D.G_OWNER]
			# knocked out of one fighter and grabbed by another soon after: a steal
			# (not when a Power Change ends and all three scatter at once)
			var scatter := 0
			for h in prev_stone_state.size():
				if stone_freed_at[h] == stone_freed_at[g]: scatter += 1
			if stone_holder[g] >= 0 and o != stone_holder[g] and s.frame - stone_freed_at[g] < 600 and scatter < D.STONE_COUNT \
					and s.frame - last_steal_call > 1800 and rf > 150 and randf() < 0.5:
				last_steal_call = s.frame
				sfx.announce("stone_stolen", false)
			stone_holder[g] = o
		prev_stone_state[g] = gs
	# fresh items dropping in from above
	for it in s.items:
		if it[D.I_STATE] == D.IS_GROUND and it[D.I_Y] >= 4900 and s.frame - last_weapon_call > 2400 and rf > 150:
			last_weapon_call = s.frame
			if randf() < 0.2: sfx.announce("weapons", false)

func _two_fighters(s: SimState) -> bool:
	var n := 0
	for f in s.fighters: n += f[D.F_ACTIVE]
	return n == 2 and s.fighters[0][D.F_CHAR] != s.fighters[1][D.F_CHAR]

# Replay of the last fight (local play only): the state at the fight's start plus every tick's inputs.
var rp_start: SimState = null
var rp_log: Array[PackedByteArray] = []
var rp_round := -1
var replaying := false
var rp_live: SimState = null
var rp_dir: Node = null   # view/replay_director.gd: records every live tick (record()), instant KO replays and the Theater (drive_replay(), drive_camera())
var rp_i := 0
const RP_TAIL := 90   # ticks of the finish kept after the fight ends
var auto_replay := false
var auto_replayed := false

var route_test := false   # --route-test: open the route chooser straight away
var ui_shot := ""          # --ui-shot=PATH: screenshot after 1.5 s and quit (for UI checks)
var ui_shot_t := 0.0
var ui_shot_at := 1.5
var moves_shot := ""   # --moves-shot=PATH: debug, screenshot the pause menu's move list and quit
var moves_shot_t := 0.0
var pause_page := "Move list"   # --pause-page=Sound: which pause page --moves-shot opens

## Frames slower than 40 ms during a fight are printed (with what changed), so lag can be traced from the log.
var _hitch_objs := 0
var _hitch_pd := 0
var _hitch_ps := 0
var _hitch_t := 0.0
func _hitch_check(delta: float) -> void:
	_hitch_t += delta
	var objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	# shader pipelines the renderer had to build in the middle of drawing (the stutter kind) and ahead of time
	var pd := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW)
	var ps := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH)
	if delta > 0.040 and _hitch_t > 1.0 and state != null:
		# where it went: the sim ticks, this script's own frame work, or the rest (drawing, loading, the driver)
		print("[hitch] %.0f ms at %.1f s  (ticks %.0f ms, frame script %.0f ms; pipelines built: %d while drawing, %d ahead; objects %+d, nodes %d, draws %d)" % [delta * 1000.0, _hitch_t,
			_tick_prev / 1000.0, _proc_prev / 1000.0, pd - _hitch_pd, ps - _hitch_ps, objs - _hitch_objs,
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	if _hitch_t > 1.0 and state != null:   # (the run's totals, for --perf-log's last line: tools/cold_start_test.sh)
		_sum_pd += pd - _hitch_pd
		_sum_ps += ps - _hitch_ps
		_sum_frames += 1
		if delta > 0.025: _sum_over25 += 1
		_sum_worst = maxf(_sum_worst, delta)
	_hitch_objs = objs
	_hitch_pd = pd
	_hitch_ps = ps

var _sum_pd := 0
var _sum_ps := 0
var _sum_frames := 0
var _sum_over25 := 0
var _sum_worst := 0.0
var perf: PerfGuard = null
var _perf_label: Label = null
var _perf_shown := ""

## The frame-rate readout (pause menu > Frame rate display): one small line in the top right corner with the frame
## rate, the graphics card's time per frame, the 3D resolution, the preset and the renderer, once a second. For
## tuning a handheld's power mode against the game's settings, and for telling someone else what a machine does.
func _perf_readout() -> void:
	if not GameConfig.perf_shown() or perf == null or hud == null:
		if _perf_label != null: _perf_label.visible = false
		return
	if _perf_label == null:
		_perf_label = UiTheme.body("", 20)
		_perf_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_perf_label.anchor_left = 1.0; _perf_label.anchor_right = 1.0
		_perf_label.offset_left = -900; _perf_label.offset_right = -18; _perf_label.offset_top = 44; _perf_label.offset_bottom = 76
		_perf_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_perf_label.add_theme_constant_override("outline_size", 6)
		_perf_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(_perf_label)
	_perf_label.visible = true
	var v := get_viewport()
	var method := RenderingServer.get_current_rendering_method()
	var text := "%d fps  ·  %.1f ms  ·  3D %d%%  ·  %s  ·  %s%s" % [roundi(perf.last_fps), perf.last_gpu_ms, roundi(v.scaling_3d_scale * 100.0),
		String(Gfx.NAMES[Gfx.level()]).to_upper(), ("LIGHT" if method == "mobile" else ("OPENGL" if method == "gl_compatibility" else "STANDARD")) + (" DX12" if RenderingServer.get_current_rendering_driver_name() == "d3d12" else ""),
		"  ·  HANDHELD" if Handheld.is_handheld() else ""]
	if text != _perf_shown:
		_perf_shown = text
		_perf_label.text = text

func _run_summary() -> void:
	if "--perf-log" in OS.get_cmdline_user_args():
		print("[run] %d frames; over 25 ms: %d; worst %.0f ms; shader pipelines built while drawing %d, ahead of use %d" % [_sum_frames, _sum_over25, _sum_worst * 1000.0, _sum_pd, _sum_ps])

## A piece of the frame that took over 8 ms is named in the log ("[slow] items took 50 ms"): what a [hitch] was.
var _lap_us := 0
func _lap(what: String) -> void:
	var now := Time.get_ticks_usec()
	if now - _lap_us > 8000 and _hitch_t > 1.0: print("[slow] %s took %.0f ms at %.1f s%s" % [what, (now - _lap_us) / 1000.0, _hitch_t, "  (" + _built_note + ")" if _built_note != "" else ""])
	_lap_us = now
	_built_note = ""

var _built_note := ""   # what the frame's slow piece built, for the [slow] line

var _warm_key := -1   # the fighters whose pictures were last asked for (Warm.fight)
var _tick_us := 0     # time in this frame's sim ticks so far (_physics_process)
var _tick_prev := 0   # ... and in the frame before (what a hitch is checked against)
var _proc_prev := 0   # time the frame before spent in _frame

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_hitch_check(delta)
	_frame(delta)
	_proc_prev = Time.get_ticks_usec() - t0
	_tick_prev = _tick_us
	_tick_us = 0

func _frame(delta: float) -> void:
	_lap_us = Time.get_ticks_usec()
	if sfx != null: sfx.quiet_voices = replaying and rp_dir != null and not bool(rp_dir.get("theater"))   # (the instant KO replay: no voices a second time)
	_lost_pause_check()
	if slowmo_until > 0 and Time.get_ticks_msec() >= slowmo_until:
		slowmo_until = 0
		Engine.time_scale = 1.0
	if ending_test and state != null and ending_layer == null:
		ending_test = false
		ending_test_run = true
		arcade_continues = 1; arcade_score = 187650; arcade_dmg = 4210; arcade_kos = 9; arcade_time = 60 * 60 * 11 + 60 * 23
		_open_ending()
		ending_t = ending_skip
	if ending_layer != null: _update_ending(delta)
	if continue_layer != null: _update_continue(delta)
	if not is_inside_tree(): return   # (the ending or GAME OVER just went back to the menu)
	if intro != null: intro.tick(delta)
	if no_hud and hud != null: hud.visible = false
	if route_test and not choosing_route and route_layer == null and state != null:
		route_test = false
		_open_route_choice()
	if idol_sunfall_test and state != null and Boss.is_idol(state) and state.boss[Boss.B_SUNT] < 30: state.boss[Boss.B_SUNT] = 30   # (debug: keep the rings up)
	if ui_shot != "":
		ui_shot_t += delta
		if ui_shot_t > ui_shot_at:
			get_viewport().get_texture().get_image().save_png(ui_shot)
			get_tree().quit()
	if moves_shot != "":
		moves_shot_t += delta
		if moves_shot_t > 1.5 and pause_menu == null: _toggle_pause()
		if moves_shot_t > 1.7 and moves_shot_t < 5.0:
			moves_shot_t = 5.0
			for b in pause_menu.find_children("*", "Button", true, false):
				if b.text.to_lower() == pause_page.to_lower(): b.pressed.emit()   # (buttons show their key upper-cased)
		if moves_shot_t > 5.6:
			get_viewport().get_texture().get_image().save_png(moves_shot)
			get_tree().quit()
	if get_tree().paused: return
	t += delta
	if state == null: return
	if cutin_test and t > 1.0:
		cutin_test = false
		_training_give_stones()
	var alpha := Engine.get_physics_interpolation_fraction()
	# this match's pictures (announcer callouts, cut-ins, the winner's art) load in the background (view/warm.gd)
	var wk := 0
	for p in state.fighters.size(): wk = wk * 64 + state.fighters[p][D.F_CHAR] + 1
	if wk != _warm_key:
		_warm_key = wk
		var ids := []
		for p in state.fighters.size(): ids.append(str(FighterDB.defs[state.fighters[p][D.F_CHAR]].get("id", "")))
		Warm.fight(ids)
	Warm.poll()
	_lap("screens and background loading")
	for p in fighter_views.size():
		fighter_views[p].pose(state.fighters[p], alpha, t)
		fighter_views[p].visible = state.fighters[p][D.F_ACTIVE] == 1
		if state.fighters[p][D.F_BUFF] == 4 and state.fighters[p][D.F_STATE] != D.S_KO:   # riding the skateboard model: stood on its deck, not through it
			fighter_views[p].position.y += ItemModels.ride_lift()
	_lap("fighter poses")
	_update_tags()
	_update_rings(Time.get_ticks_msec() / 1000.0)
	_lap("tags and rings")
	_draw_items()
	_lap("items")
	_draw_stones()
	_draw_ice()
	_draw_buff_gear()
	_lap("stones, ice, worn gear")
	if party_view == null and Sim.party_on(state):
		party_view = PartyView.new(self)
		add_child(party_view)
	if party_view != null: party_view.update(state, fighter_views, t, false)
	if boss_view != null: boss_view.update(state, t, delta)
	if mobs_view != null: mobs_view.update(state, t, delta)
	if quick_hint: _update_hint(delta)
	_draw_hitboxes()
	_lap("boss and soldiers")
	if stage_node != null and stage_node.has_method("update_phase"): stage_node.update_phase(state, delta)
	_lap("stage")
	_update_camera(delta)
	hud.refresh(state, state.wins, t)
	_perf_readout()
	_lap("camera and HUD")
	if Time.get_ticks_msec() < vs_until: hud.banner.text = ""   # (READY... would show through the VS splash, between the fighters)
	if stage_node != null and stage_node.has_method("phase_text") and state.round_over == 0 and not Sim.is_sudden_death(state):
		var pt: Array = stage_node.phase_text(state, t)   # a stage's mid-fight shape change (Foundry burst, Arcade TILT)
		if not pt.is_empty(): hud.phase_label.text = pt[0]; hud.phase_label.modulate = pt[1]
	_lap("stage words")
	_update_match_menu()
	_lap("results screen")
	if t < challenger_until and hud != null:
		hud.banner.text = (tr("P2 JOINS THE ARCADE!") if arcade_stage > 0 and challenger_seat == 1 else tr("NEW CHALLENGER!  P%d") % (challenger_seat + 1))
		hud.banner.modulate = FighterView.player_color(challenger_seat).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * (18.0 if not GameConfig.calm_flash else 4.0)) * GameConfig.flash_k())
	if game_over_at >= 0.0 and hud != null:
		hud.banner.text = "GAME OVER"
		hud.banner.modulate = Color(1, 0.45, 0.35)
		hud.set_note("")
		if t - game_over_at > 4.0:
			game_over_at = -1.0
			GameConfig.args = PackedStringArray()
			get_tree().change_scene_to_file("res://view/menu.tscn")
			return
	if adventure != null and hud != null and (adv_map == null or not adv_map.visible): _adv_hud()
	if survival and hud != null:
		if survival_over_at >= 0.0:
			if not daily.is_empty():
				hud.banner.text = "DAILY BRAWL CLEAR!" if survival_wins >= Progress.DAILY_FIGHTS else "DAILY BRAWL OVER"
				hud.banner.modulate = Color(1, 0.85, 0.35) if survival_wins >= Progress.DAILY_FIGHTS else Color(1, 0.6, 0.4)
				hud.set_note(tr("SCORE %s%s   (today's best %s)") % [_commas(arcade_score), tr("   NEW BEST!") if survival_new_best else "", _commas(Progress.daily_best(daily["date"]))])
			else:
				hud.banner.text = "SURVIVAL OVER"
				hud.banner.modulate = Color(1, 0.6, 0.4)
				hud.set_note((tr("%d win%s   (best %d)") if survival_wins == 1 else tr("%d wins%s   (best %d)")) % [survival_wins, tr("   NEW RECORD!") if survival_new_best else "", GameConfig.survival_best])
			if t - survival_over_at > 6.0:
				survival_over_at = -1.0
				GameConfig.args = PackedStringArray()
				get_tree().change_scene_to_file("res://view/menu.tscn")
				return
		elif not daily.is_empty():
			var live := arcade_score + _daily_fight_score(state)
			var dparty := _daily_party()
			if dparty > 0 and Sim.party_on(state) and state.fight_timer < 6 * 60:   # a party fight: how it's won, first
				hud.set_note(tr("DAILY BRAWL   Fight %d / %d   |   %s") % [survival_wins + 1, Progress.DAILY_FIGHTS, tr(PARTY_HOW[dparty])])
			elif dparty > 0:
				hud.set_note(tr("DAILY BRAWL   Fight %d / %d   |   %s   |   SCORE %s   |   Today's best: %s") % [survival_wins + 1, Progress.DAILY_FIGHTS, tr(Sim.PARTY_NAMES[dparty]), _commas(live), _commas(Progress.daily_best(daily["date"]))])
			else:
				hud.set_note(tr("DAILY BRAWL   Fight %d / %d   |   SCORE %s   |   Today's best: %s") % [survival_wins + 1, Progress.DAILY_FIGHTS, _commas(live), _commas(Progress.daily_best(daily["date"]))])
			if state.round_over == 0 and _round_card(state):
				hud.banner.text = tr("FIGHT %d") % (survival_wins + 1) + ("  ·  " + tr(Sim.PARTY_NAMES[dparty]) if dparty > 0 else "")
				hud.banner.modulate = Color(1, 0.85, 0.4)
		else:
			hud.set_note(tr("SURVIVAL   Fight %d   |   Wins: %d   |   Best: %d") % [survival_wins + 1, survival_wins, GameConfig.survival_best])
			if state.round_over == 0 and _round_card(state):
				hud.banner.text = tr("FIGHT %d") % (survival_wins + 1)
				hud.banner.modulate = Color(1, 0.85, 0.4)
	if arcade_stage > 0:
		if arcade_stage > FINAL_ARCADE:
			hud.set_note(tr("ARCADE CLEAR!   continues used: %d") % arcade_continues)
			hud.banner.text = "ARCADE CLEAR!"
			hud.banner.modulate = Color(1, 0.85, 0.35)
			if arcade_clear_at >= 0.0 and t - arcade_clear_at > 6.0:
				arcade_clear_at = -1.0
				_open_ending()
		else:
			var head := (tr("REMIX") if remix else tr("ARCADE")) + (tr("  CO-OP") if arcade_coop and slots[1]["kind"] == "human" else "")
			var label := tr("%s   STAGE %d / %d") % [head, arcade_stage, FINAL_ARCADE]
			if arcade_stage == _gauntlet_at(): label = head + "   " + tr("THE CLOCKWORK GAUNTLET")
			elif arcade_stage == _colossus_at(): label = head + "   " + tr("BOSS: THE BRASS COLOSSUS")
			elif arcade_stage == FINAL_ARCADE: label = head + "   " + tr("FINAL BOSS: THE SUN IDOL")
			var mt := _remix_mut_text()
			if mt != "": label += "   ·   " + tr(mt)
			var live := arcade_score + state.stat_dmg[0] * SCORE_PER_DMG + state.stat_kos[0] * SCORE_PER_KO
			hud.set_note(label + tr("   |   SCORE %s") % _commas(live) + (tr("   (continue %d)") % arcade_continues if arcade_continues > 0 else ""))
			if state.round_over == 0 and _round_card(state):   # stage card before the countdown
				hud.banner.text = "FINAL BOSS!" if arcade_stage == FINAL_ARCADE else ("BOSS!" if arcade_stage == _colossus_at() else ("GAUNTLET!" if arcade_stage == _gauntlet_at() else tr("STAGE %d") % arcade_stage))
				hud.banner.modulate = Color(1, 0.85, 0.4)
	if hud != null and _match_mode(state) and state.mutators != 0:   # Versus: a quiet reminder that party mutators are on
		hud.set_note(tr("MUTATORS: %s") % _mutator_text(state.mutators))
	if shot_dir != "" and not shot_frames.is_empty() and state.frame >= shot_frames[0]:
		var at: int = shot_frames.pop_front()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/frame_%05d.png" % [shot_dir, at])
		if shot_frames.is_empty(): get_tree().quit()

func _unhandled_input(e: InputEvent) -> void:
	if photo != null: return   # (photo mode takes every key and button: view/photo_mode.gd)
	if GameConfig.fullscreen_key(e):
		get_viewport().set_input_as_handled()
		return
	if choosing_route:
		_route_input(e)
		return
	if adv_map != null and adv_map.visible:   # the Adventure's map (its own keys: P1's move / Attack keys, Esc / B)
		adv_map.handle_input(e)
		return
	if ending_layer != null:
		_ending_input(e)
		return
	if continue_layer != null:
		_continue_input(e)
		return
	if _match_menu_input(e):   # after-match menu: WASD / fight keys (Esc pause and R replay still work below)
		get_viewport().set_input_as_handled()
		return
	# B / Esc (ui_cancel) with the pause menu open: back out of a page, or resume from the main page
	if pause_menu != null and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _pause_sub != "": _pause_back()
		else: _close_pause(true)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			# debug keys: editor / debug builds only (never in the shipped export); no restarting an online match
			KEY_F1:
				if OS.is_debug_build(): show_hitboxes = not show_hitboxes
			KEY_F5:
				if OS.is_debug_build() and net == null: _new_round()
			KEY_ESCAPE:
				if pause_menu == null: pause_seat = LocalInput.seat_kb.find(0)   # (the seat on the main keys)
				if pause_menu != null or _can_pause(): _toggle_pause()
			KEY_F2, KEY_F3, KEY_F4, KEY_F6, KEY_F7, KEY_F8: _lab_key(e.physical_keycode)
			KEY_R: _replay_key()
			KEY_ENTER, KEY_KP_ENTER: _join_device(-1, 1)   # keyboard 2 takes over the first CPU seat
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		# a seat's own pad pauses; a free pad (nobody plays on pads here) joins as a challenger, else pauses
		if LocalInput.seat_of_pad(e.device) >= 0 or not _join_device(e.device, -1):
			if pause_menu == null: pause_seat = LocalInput.seat_of_pad(e.device)
			if pause_menu != null or _can_pause(): _toggle_pause()
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_BACK: _replay_key()

## Pads before the GUI: a press that's a twin (virtual) pad's copy of another pad's press is dropped, and
## once anyone plays on a pad, a pad with no seat doesn't drive the menus here. Its press is looked at
## DUP_MS later (_free_pad_press): it takes over a seat whose pad was unplugged, or with Start joins as a
## challenger (or pauses).
func _input(e: InputEvent) -> void:
	if photo != null: return
	if LocalInput.filter_press(e):
		get_viewport().set_input_as_handled()
		return
	if _confirm_guarded(e):
		get_viewport().set_input_as_handled()
		return
	if demo or not (e is InputEventJoypadButton and e.pressed):
		LocalInput.note_menu_event(e)   # (back on the select screen, the pad that got there plays P1)
		return
	var dev: int = e.device
	if LocalInput.seat_of_pad(dev) >= 0:
		LocalInput.last_menu_pad = dev
		return
	if pause_menu != null and _pause_sub == "controls": return   # (rebinding takes any pad's buttons)
	if net != null and not bool(net.get("started")): return   # (the online lobby: any pad works its buttons)
	var lost := not LocalInput.lost_seats().is_empty()
	var seated := LocalInput.solo()
	for s in LocalInput.SEATS:
		if LocalInput.seat_pad[s] >= 0: seated = true
	if not lost and not seated: return   # nobody plays on a pad: any pad may work the menus, as before
	get_viewport().set_input_as_handled()
	var btn: int = e.button_index
	if lost or btn == JOY_BUTTON_START:
		get_tree().create_timer(LocalInput.DUP_MS / 1000.0 + 0.02).timeout.connect(_free_pad_press.bind(dev, btn, Time.get_ticks_msec()))

## The screens that open right after a fight (after-match buttons, Arcade CONTINUE?, the route choice, the
## Adventure's VICTORY / relic pick / summary) ignore every press for CONFIRM_GRACE s, so a button still being
## mashed (pad A is Jump) can't pick REMATCH / MAIN MENU by accident. Pads only send a press on a new push, and
## held keys' repeats are dropped, so after the grace only a release and a fresh press counts.
const CONFIRM_GRACE := 0.8
var confirm_guard_until := 0   # Time.get_ticks_msec() until which presses are dropped

func _guard_confirm() -> void:
	confirm_guard_until = Time.get_ticks_msec() + int(CONFIRM_GRACE * 1000.0)

func _confirm_guarded(e: InputEvent) -> bool:
	var press: bool = (e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton) and e.is_pressed()
	if not press: return false
	if Time.get_ticks_msec() < confirm_guard_until: return true
	# (a key held through the grace: its repeats must not press the focused button either)
	return e is InputEventKey and e.echo and (match_menu_at >= 0.0 or continue_layer != null or choosing_route or (adv_map != null and adv_map.visible))

func _free_pad_press(dev: int, btn: int, ms: int) -> void:
	if LocalInput.seat_of_pad(dev) >= 0 or LocalInput.twin_seat(dev, btn, ms) >= 0: return   # (a seated pad's twin)
	if not dev in LocalInput.connected(): return
	if not LocalInput.lost_seats().is_empty():
		var s := LocalInput.claim_lost(dev)
		if s >= 0: _input_seat_back(s)
		return
	if btn == JOY_BUTTON_START and not _join_device(dev, -1) and _can_pause(): _toggle_pause()

## A new challenger takes the first CPU seat nobody holds: a free pad (dev), or keyboard 2 (dev -1,
## scheme 1). Local play only. True if they joined.
func _join_device(dev: int, scheme: int) -> bool:
	if net != null or state == null or replaying or pause_menu != null: return false
	# the one-player runs take no drop-in (a stray Enter would hand a CPU seat to an idle keyboard 2)
	if survival or adventure != null or boss_rush or first_match or tutorial != null or game_over_at >= 0.0: return false
	# the Arcade: only between fights (the results after one), never just after the continue / route screen closed
	if arcade_stage > 0 and (state.round_over == 0 or Time.get_ticks_msec() - overlay_closed_ms < 1000 or choosing_route or continue_layer != null): return false
	if dev >= 0 and (LocalInput.claimed_seat(dev) >= 0 or LocalInput.claim_recent()): return false
	if dev < 0 and LocalInput.seat_of_kb(scheme) >= 0: return false
	for p in range(1, mini(slots.size(), state.fighters.size())):
		if slots[p]["kind"] != "cpu" or state.fighters[p][D.F_ACTIVE] == 0 or not LocalInput.seat_free(p): continue
		if arcade_stage > 0 and p != 1: continue   # (the Arcade: a newcomer joins as P2, P1's partner, not a foe's seat)
		LocalInput.lock_solo_pad()   # P1 keeps the pad it was playing on alone
		if not _join(p): return false
		if dev >= 0: LocalInput.claim_pad(p, dev)
		else: LocalInput.claim_kb(p, scheme)
		return true
	return false

## A pad unplugged: its seat waits for it (the same model plugged back in takes it again), local fights
## pause, and a notice says so. Online the match can't stop: just the notice.
func _on_joy_connection(dev: int, connected: bool) -> void:
	var s := LocalInput.on_joy_connection(dev, connected)
	if s < 0 or demo: return
	if connected:
		_input_seat_back(s)
		return
	_refresh_input_notice()
	lost_pause_pending = true
	_auto_pause()
	if pause_menu != null: lost_pause_pending = false

## A pad went while the fight couldn't pause (the KO / round-over beat, a splash): pause as soon as it can, so the
## player isn't left standing there in the next round. Cleared once paused or the seat has a pad again.
var lost_pause_pending := false

func _lost_pause_check() -> void:
	if not lost_pause_pending: return
	if LocalInput.lost_seats().is_empty():
		lost_pause_pending = false
		return
	if pause_menu != null:
		lost_pause_pending = false
		return
	_auto_pause()
	if pause_menu != null: lost_pause_pending = false

var input_notice_layer: CanvasLayer = null
var input_notice: Label = null
var input_back_text := ""
var input_back_until := 0   # msec: show input_back_text until then

func _input_seat_back(s: int) -> void:
	input_back_text = tr("Your controller is back") if net != null else tr("P%d's controller is back") % (s + 1)
	input_back_until = Time.get_ticks_msec() + 3000
	_refresh_input_notice()
	get_tree().create_timer(3.05).timeout.connect(_refresh_input_notice)

## The controller notice (above the pause menu): a line per seat whose pad is unplugged.
func _refresh_input_notice() -> void:
	var lines := PackedStringArray()
	for s in LocalInput.lost_seats():
		lines.append(tr("Your controller disconnected — reconnect it or press any button on another pad") if net != null else tr("P%d's controller disconnected — reconnect it or press any button on another pad") % (s + 1))
	if lines.is_empty() and Time.get_ticks_msec() < input_back_until: lines.append(input_back_text)
	if lines.is_empty():
		if input_notice_layer != null: input_notice_layer.visible = false
		return
	if input_notice_layer == null:
		input_notice_layer = CanvasLayer.new()
		input_notice_layer.layer = 11
		input_notice_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(input_notice_layer)
		input_notice = Label.new()
		input_notice.anchor_left = 0.5; input_notice.anchor_right = 0.5
		input_notice.anchor_top = 0.0; input_notice.anchor_bottom = 0.0
		input_notice.offset_top = 24
		input_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
		input_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		input_notice.add_theme_font_size_override("font_size", 26)
		input_notice.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.06, 0.15, 0.9)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 10; sb.content_margin_bottom = 10
		input_notice.add_theme_stylebox_override("normal", sb)
		input_notice_layer.add_child(input_notice)
	input_notice.text = "\n".join(lines)
	input_notice_layer.visible = true

## A new challenger: a pad's Start (or Enter for keyboard P2) takes over that seat from the CPU
## mid-fight, like the original's join-in. Local play only. Returns true if someone joined.
func _join(p: int) -> bool:
	if net != null or state == null or replaying or pause_menu != null: return false
	if p < 0 or p >= slots.size() or p >= state.fighters.size(): return false
	if slots[p]["kind"] != "cpu" or state.fighters[p][D.F_ACTIVE] == 0: return false
	slots[p]["kind"] = "human"
	bots.erase(p)
	if arcade_stage > 0 and p == 1: arcade_coop = true   # co-op Arcade from here on (P1's partner from the next fight)
	p2_joined_round = state.round_no if state.round_over > 0 else -1
	hud.setup(state, slots)
	challenger_until = t + 2.5
	challenger_seat = p
	sfx.announce("new_challenger", true)
	return true

var challenger_until := -1.0
var p2_joined_round := -1
var _result_call := ""   # the last round's "perfect" / "comeback" (the Arcade clear doesn't say it again)   # the round whose results P2 joined during (that round was still the CPU's)
var challenger_seat := 0

## R / Back: during the results, watch the fight again; during a replay, skip back to the results.
func _replay_key() -> void:
	if net != null or state == null: return
	if replaying:
		_end_replay()
		return
	if state.round_over <= 40 or rp_start == null or rp_log.is_empty(): return
	rp_live = state
	state = rp_start.clone()
	rp_i = 0
	replaying = true
	if sfx != null and sfx.log_events: print("[replay] start, ", rp_log.size(), " ticks")
	_rebuild_views()

func _end_replay() -> void:
	if sfx != null and sfx.log_events: print("[replay] end at tick ", rp_i, ", live frame ", rp_live.frame if rp_live else -1)
	replaying = false
	state = rp_live
	rp_live = null
	hud.replay_label.text = ""
	_rebuild_views()

## Esc / Start: pause menu. Local games freeze; online the match keeps running underneath.
## focus_i: which button of the main list gets the focus (rebuilds keep it on the button that was pressed).
func _toggle_pause(focus_i := 0, quick := false) -> void:
	if pause_menu != null:
		_close_pause(true)
		return
	_pause_sub = ""
	GameConfig.set_paused(true)
	pause_menu = CanvasLayer.new()
	pause_menu.layer = 10
	pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pause_menu)
	# the look (blurred fight, the pauser's colour band and fighter art, PAUSED logo): view/pause_screen.gd
	var seat := _pause_whose()
	var cid: int = state.fighters[seat][D.F_CHAR] if state != null and seat < state.fighters.size() else 0
	var fdef: Dictionary = FighterDB.defs[clampi(cid, 0, FighterDB.defs.size() - 1)]
	var items := [["Resume", func(): _close_pause(true), "play"]]
	# a restart would be a free retry in the runs (life, pack and continues back): only Versus / Training have one,
	# and there it starts the whole match again (wins reset), so it asks for a second press
	var no_retry: bool = survival or adventure != null or arcade_stage > 0 or tutorial != null or game_over_at >= 0.0 or survival_over_at >= 0.0
	if net == null and not no_retry: items.append(["Restart match", func():
		_close_pause()
		_rematch(), "restart"])
	items.append(["Main menu", func():   # (menu.tscn opens on the main menu: the title screen shows once per session)
		_close_pause()
		if tutorial != null and not GameConfig.seen_tutorial:   # (left HOW TO PLAY part-way: it has been seen, stop pointing at it)
			GameConfig.seen_tutorial = true
			GameConfig.save_settings()
		if net != null: multiplayer.multiplayer_peer = null
		GameConfig.args = PackedStringArray()
		get_tree().change_scene_to_file("res://view/menu.tscn"), "home"])
	if training and tutorial == null:   # (the lesson keeps to its own steps: no Training tools in its pause menu)
		items.append([tr("Dummy: ") + tr(DUMMY_MODES[dummy_mode]), func():
			dummy_mode = (dummy_mode + 1) % DUMMY_MODES.size()
			_pause_reopen(), "dummy"])
		if lab != null:
			items.append(["Dummy settings", func(): _show_lab_page(_pause_col(), "dummy")])
			items.append(["Combo trials", func(): _show_lab_page(_pause_col(), "trials")])
			items.append([tr("Info display: ") + (tr("On") if lab.info else tr("Off")), func():
				lab.info = not lab.info
				_lab_refresh()
				_pause_reopen()])
			items.append(["Reset: centre", func():
				_lab_reset("centre")
				_close_pause()])
			items.append(["Reset: wall", func():
				_lab_reset("wall")
				_close_pause()])
		items.append([tr(UiTheme.TERM_MODE + " now"), func():
			_training_give_stones()
			_close_pause(), "stones"])
		items.append(["Drop a chest", func():
			var at := _spot_beside_p1(1500)   # (beside P1 on P1's floor: (0, 0, 0) is inside the centre block on most stages)
			Sim._spawn_item(state, Sim.IK_CHEST, at.x, at.y, at.z)
			_close_pause(), "chest"])
		items.append([tr("Hitboxes: ") + (tr("On") if show_hitboxes else tr("Off")), func():
			show_hitboxes = not show_hitboxes
			_pause_reopen(), "hitbox"])
	if net == null and state != null and camera != null and tutorial == null:   # (never online: the match keeps running under the menu)
		items.append(["Photo mode", func(): _open_photo("pause")])
	items.append(["Move list", func(): _show_moves(_pause_col()), "scroll"])
	items.append(["Sound", func(): _show_sound(_pause_col()), "sound"])
	items.append(["Controls", func(): _show_controls(_pause_col()), "pad"])
	items.append([tr("Graphics: ") + tr(Gfx.NAMES[Gfx.level()]) + (" *" if Gfx.aa_pending() else ""), func():   # (*: its MSAA starts next launch, Gfx.aa_boot)
		GameConfig.gfx = 0 if Gfx.level() == Gfx.CUSTOM else (Gfx.level() + 1) % (Gfx.ULTRA + 1)   # Low -> Medium -> High -> Ultra -> Low (Custom -> Low; its settings are under Options)
		Gfx._arg_level = -1
		GameConfig.save_settings()
		Gfx.apply_viewport(get_viewport())
		if stage_node != null: Gfx.apply_stage(stage_node)   # (shadows, glow, Ultra's effects and the stage's particles now; outlines from the next round)
		_pause_reopen(), "monitor"])
	items.append([tr("Screen shake: ") + (tr("Off") if GameConfig.shake_amt <= 0 else String(GameConfig.SHAKE_NAMES[clampi(GameConfig.shake_amt, 0, 4)])), func():
		GameConfig.shake_amt = (clampi(GameConfig.shake_amt, 0, 4) + 1) % 5   # off, 25%, 50%, 75%, 100%
		GameConfig.save_settings()
		_pause_reopen(), "shake"])
	items.append([tr("Frame rate display: ") + (tr("On") if GameConfig.show_perf else tr("Off")), func():
		GameConfig.show_perf = not GameConfig.show_perf
		GameConfig.save_settings()
		_pause_reopen(), "monitor"])
	items.append([tr("Music: ") + (tr("On") if GameConfig.music_on else tr("Off")), func():
		sfx.set_music_on(not GameConfig.music_on)
		_pause_reopen(), "music"])
	items.append(["Quit game", func(): get_tree().quit(), "door"])
	# these need a second press: the first only arms the button (its text says so)
	var confirm := {"Main menu": "Press again: main menu", "Quit game": "Press again to quit", "Restart match": "Press again: restart match"}
	# a long list (Training's tools) goes in two columns so it fits a 1080p screen, QUIT and all
	var two_cols: bool = items.size() > 10
	var ps := PauseScreen.new()
	ps.name = "PauseScreen"
	ps.stats_text = _pause_stats(seat)
	pause_menu.add_child(ps)
	ps.build(seat, str(fdef.get("id", "")), str(fdef.get("name", "")), _pause_info(), _pause_hints(seat), two_cols, quick)
	var v: VBoxContainer = ps.column
	var list: Container = v
	if two_cols:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 10)
		v.add_child(grid)
		list = grid
	var btns: Array[Button] = []
	var icons: Array = []
	for it in items:
		var b := Button.new()
		var key: String = it[0]
		var btn_text := key.to_upper()
		b.text = btn_text
		b.custom_minimum_size = Vector2(440 if two_cols else 0, 56)
		b.add_theme_font_size_override("font_size", 26)
		var act: Callable = it[1]
		if confirm.has(key):
			var armed: String = String(confirm[key]).to_upper()
			b.pressed.connect(_pause_confirm.bind(b, armed, act))
			b.focus_exited.connect(_pause_disarm.bind(b, btn_text, armed))
		else:
			b.pressed.connect(act)
		list.add_child(b)
		btns.append(b)
		icons.append(it[2] if it.size() > 2 else "")
	ps.wire(btns, icons, quick)
	btns[clampi(focus_i, 0, btns.size() - 1)].grab_focus()
	if net == null: get_tree().paused = true
	_hud_texts_visible(false)   # (the stage name, start text and banner would show through PAUSED)
	if lab != null: _lab_refresh()   # (the Training overlay hides under the pause menu)

## The pause screen's column (the pages build into it).
func _pause_col() -> VBoxContainer:
	var ps := pause_menu.get_node_or_null("PauseScreen") as PauseScreen if pause_menu != null else null
	return ps.column if ps != null else null

## Whose pause screen it is: the seat whose pad / keys pressed Start / Esc (pause_seat), else online our first seat,
## else the first person playing here, else P1.
func _pause_whose() -> int:
	var n: int = state.fighters.size() if state != null else 0
	if pause_seat >= 0 and pause_seat < n and state.fighters[pause_seat][D.F_ACTIVE] == 1: return pause_seat
	if net != null:
		var mine: Array = net.get("my_seats")
		if not mine.is_empty() and int(mine[0]) < n: return int(mine[0])
		return 0
	for p in mini(slots.size(), n):
		if slots[p]["kind"] == "human" and state.fighters[p][D.F_ACTIVE] == 1: return p
	return 0

## The strip at the top of the pause screen: the mode, the stage and the time left.
func _pause_info() -> String:
	var mode := "VERSUS"
	if net != null: mode = "ONLINE"
	elif tutorial != null: mode = "TUTORIAL"
	elif training: mode = "TRAINING"
	elif adventure != null: mode = "ADVENTURE"
	elif not daily.is_empty(): mode = "DAILY BRAWL"
	elif survival: mode = "SURVIVAL"
	elif boss_rush: mode = "BOSS RUSH"
	elif arcade_stage > 0: mode = "ARCADE"
	var parts: PackedStringArray = [tr(mode)]
	if state != null and state.stage_id >= 0 and state.stage_id < Stage.STAGES.size():
		parts.append(tr(str(Stage.STAGES[state.stage_id][0])).to_upper())
		if state.time_limit > 0 and state.training == 0 and state.round_over == 0:
			var left: int = maxi(0, ceili((state.time_limit - state.fight_timer) / 60.0))
			parts.append(tr("%d:%02d LEFT") % [left / 60, left % 60])
	return "   ·   ".join(parts)

## Under the fighter's name on the pause screen: this fight's damage and KOs so far, and round wins in a match.
func _pause_stats(seat: int) -> String:
	if state == null or seat < 0 or seat >= 4 or training or tutorial != null: return ""
	var parts: PackedStringArray = [tr("DAMAGE %d") % state.stat_dmg[seat], (tr("%d KO") if state.stat_kos[seat] == 1 else tr("%d KOs")) % state.stat_kos[seat]]
	if _match_mode(state) and seat < state.wins.size():
		parts.append((tr("%d ROUND WON") if state.wins[seat] == 1 else tr("%d ROUNDS WON")) % state.wins[seat])
	return "   ·   ".join(parts)

## The button hints under the column, in the pauser's device's names.
func _pause_hints(seat: int) -> String:
	var s := 0 if net != null else seat   # (online: this machine's P1 devices)
	if LocalInput.seat_uses_pad(s):
		var fam := LocalInput.seat_family(s)
		return tr("%s SELECT     %s BACK     %s RESUME") % [LocalInput.pad_label(JOY_BUTTON_A, fam).to_upper(),
			LocalInput.pad_label(JOY_BUTTON_B, fam).to_upper(), LocalInput.pad_label(JOY_BUTTON_START, fam).to_upper()]
	return tr("ENTER SELECT     ESC BACK / RESUME")

## The HUD's centre texts (banner, start line, stage / phase line): hidden while the pause menu is up.
func _hud_texts_visible(on: bool) -> void:
	if hud == null: return
	for l in [hud.banner, hud.start_label, hud.phase_label]:
		if l != null and is_instance_valid(l): (l as Label).visible = on

## Main menu / Quit: the first press arms the button ("press again"), a second press does it.
func _pause_confirm(b: Button, armed: String, action: Callable) -> void:
	if b.text == armed:
		action.call()
		return
	b.text = armed

## Moving off an armed button puts its label back.
func _pause_disarm(b: Button, btn_text: String, armed: String) -> void:
	if is_instance_valid(b) and b.text == armed: b.text = btn_text

## Index of the focused button on the pause menu's main list (0 if none has the focus).
func _pause_focus_index() -> int:
	if pause_menu == null: return 0
	var fo: Control = get_viewport().gui_get_focus_owner()
	if fo == null: return 0
	var all: Array[Node] = pause_menu.find_children("*", "Button", true, false)
	return maxi(all.find(fo), 0)

## Rebuild the pause menu (a setting changed a button's label), keeping the focus on the same button.
func _pause_reopen() -> void:
	var i: int = _pause_focus_index()
	var keep := pause_seat
	_close_pause()
	pause_seat = keep
	_toggle_pause(i, true)

## A pause page (move list, sound, controls) replaces the main list; remember which button opened it.
func _pause_enter_sub(page: String) -> void:
	_pause_sub_from = _pause_focus_index()
	_pause_sub = page
	var ps := pause_menu.get_node_or_null("PauseScreen") as PauseScreen if pause_menu != null else null
	if ps != null:
		ps.set_page(true)
		ps.play("pickup", -6.0, 0.9)

## Back from a pause page to the main list, the focus on the button that opened the page.
func _pause_back() -> void:
	var page: String = _pause_sub
	if page == "sound" or page == "controls": GameConfig.save_settings()
	var i: int = _pause_sub_from
	var keep := pause_seat
	_close_pause()
	pause_seat = keep
	_toggle_pause(i, true)
	if page == "controls" and hud != null: hud.refresh_help()

var _pause_sub := ""        # the pause page showing ("" = the main list; B / Esc goes back from a page)
var _pause_sub_from := 0    # index of the main-list button that opened that page
var pause_seat := -1        # the seat whose Start / Esc opened the pause menu (-1: not known; see _pause_whose)

## Window lost focus during a local fight: open the pause menu (online matches can't stop).
## Somewhere a pause menu makes sense: a fight, not the screens between them (the ending, the continue countdown,
## the route choice, the Adventure's map, ARCADE CLEAR!). A spare pad's Start or a focus loss on one of those used to
## pause the tree under them: the ending then went to the menu with the game still paused (frozen), the continue
## countdown ran out under the pause menu, and the map's B went to the map instead of closing it.
func _can_pause() -> bool:
	if choosing_route or ending_layer != null or continue_layer != null or arcade_clear_at >= 0.0: return false
	if survival_over_at >= 0.0 or game_over_at >= 0.0: return false
	if adv_map != null and adv_map.visible: return false
	return true

func _auto_pause() -> void:
	if net != null or pause_menu != null or state == null or demo or replaying: return
	if state.round_over != 0 or not _can_pause(): return
	if shot_dir != "" or ui_shot != "" or moves_shot != "": return   # (capture runs)
	_toggle_pause()

## A window that pops up for a moment (some other program's console flashing) shouldn't stop the fight: only pause
## when the game has been out of focus for AUTO_PAUSE_WAIT seconds (and still is).
const AUTO_PAUSE_WAIT := 1.5
var _focus_out_n := 0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focus_out_n += 1
		var n := _focus_out_n
		get_tree().create_timer(AUTO_PAUSE_WAIT, true, false, true).timeout.connect(func() -> void:
			if n == _focus_out_n and not get_window().has_focus(): _auto_pause())
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focus_out_n += 1   # (back in time: the waiting pause is called off)

## Pause menu page: controls, the moves every fighter shares, and each fighter's specials.
func _show_moves(v: VBoxContainer) -> void:
	_pause_enter_sub("moves")
	for c in v.get_children(): c.queue_free()
	var title := UiTheme.title("MOVE LIST", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	# whose buttons: the people playing here (online: you)
	var seats: Array[int] = []
	if net != null: seats.append(0)
	else:
		for p in mini(slots.size(), state.fighters.size()):
			if slots[p]["kind"] == "human" and state.fighters[p][D.F_ACTIVE] == 1: seats.append(p)
	if seats.is_empty(): seats.append(0)
	var box := PanelContainer.new()   # a dark backing so the arena doesn't show through the text
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.04, 0.05, 0.14, 0.88)
	bsb.set_corner_radius_all(14)
	bsb.content_margin_left = 22; bsb.content_margin_right = 14; bsb.content_margin_top = 10; bsb.content_margin_bottom = 12
	box.add_theme_stylebox_override("panel", bsb)
	v.add_child(box)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(1000, 600)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(sc)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	sc.add_child(col)
	for p in seats:
		var bl := Label.new()
		bl.text = tr("%s buttons (%s): %s") % [tr("Your") if net != null else "P%d" % (p + 1), LocalInput.device_name(p), LocalInput.controls_line(p)]
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.add_theme_font_size_override("font_size", UiTheme.fs(17))
		bl.modulate = Color(1, 1, 1, 0.75)
		col.add_child(bl)
	var modes_first: bool = training or Sim.party_on(state)   # (in a party mode or Training, its own lines come first)
	if modes_first: _moves_modes(col)
	_moves_section(col, "BASICS", [
		["Attack, Attack, Attack", "Combo (the third hit knocks down)"],
		["Attack while running", "Dash attack"],
		["Attack in the air", "Flying attack"],
		["Jump", "Jump (jump at a wall to spring off it)"],
		["Action next to a foe", "Grab, then Attack to throw them"],
		["Action as something flies at you", "Catch it"]])
	_moves_section(col, "ITEMS", [
		["Action", "Pick up an item, crate or barrel"],
		["Attack while holding", "Use it (swing, shoot), or throw it at a foe"],
		["Action while holding", "Throw it the way you face"],
		["Attack + Action", "Put it down"],
		["Hit a treasure chest", "It bursts open with an item inside"]])
	var around := [
		["Jump into a pole", "Swing round it (Attack springs off)"],
		["Down + Jump on a walkway", "Drop through it"]]
	if state != null and (state.mutators & Sim.MUT_SIDESTEP) != 0:   # (the SIDESTEP rule is on for this fight)
		around.append(["Drop with empty hands", "Sidestep: a roll the way you point, a hop back with no direction. You can't be hit in the middle of it"])
	_moves_section(col, "GETTING AROUND", around)
	_moves_section(col, tr(UiTheme.TERM_MODE).to_upper() + "   " + tr("(hold all three stones)"), [
		["Attack", tr(UiTheme.TERM_DRIVE) + " " + tr("(a strike up close)")],
		["Attack + Jump", tr(UiTheme.TERM_BURST) + " 1"],
		["Action + Jump", tr(UiTheme.TERM_BURST) + " 2"]])
	if not modes_first: _moves_modes(col)
	var seen := {}
	for p in seats:
		var c: int = state.fighters[p][D.F_CHAR] if p < state.fighters.size() else -1
		if c < 0 or seen.has(c): continue
		seen[c] = true
		var def: Dictionary = FighterDB.defs[c]
		var ml: Array = def["move_list"]
		var mi: Dictionary = def["move_index"]
		var rows: Array = []
		if mi.has("sp1"): rows.append(["Attack + Jump", str(ml[mi["sp1"]].get("special", ""))])
		if mi.has("sp2"): rows.append(["Action + Jump", str(ml[mi["sp2"]].get("special", ""))])
		var pcn: Array = FighterDB.pc_names(def)
		rows.append([tr(UiTheme.TERM_MODE), " / ".join(pcn.map(func(n): return tr(str(n))))])
		if def.get("air_jumps", 0) > 0: rows.append(["Jump in the air", "Double jump"])
		if def.get("can_lift_heavy", false): rows.append(["Action at a big crate", "Lift it (heavy crates)"])
		_moves_section(col, str(def["name"]).to_upper(), rows)
	var back := Button.new()
	back.text = "BACK"
	back.icon = PauseScreen.icon("back")
	back.add_theme_constant_override("icon_max_width", 40)
	back.custom_minimum_size = Vector2(0, 56)
	back.add_theme_font_size_override("font_size", 26)
	back.pressed.connect(_pause_back)
	back.gui_input.connect(func(e: InputEvent):   # (up / down on a pad or the keys scroll the list)
		var dy := -90 if e.is_action_pressed("ui_up", true) else (90 if e.is_action_pressed("ui_down", true) else 0)
		if dy != 0:
			sc.scroll_vertical += dy
			back.accept_event())
	v.add_child(back)
	back.grab_focus.call_deferred()

## The move list's PARTY MODES (how each scores, one line each) and TRAINING TOOLS (hotkeys and pause pages).
func _moves_modes(col: VBoxContainer) -> void:
	_moves_section(col, tr("PARTY MODES") + "   " + tr("(MODE on the Versus rules screen and the online lobby)"), [
		["STONE KEEPER", "1 point a second for each stone you hold (5 in Clobber Mode)"],
		["KING OF THE HILL", "2 points a second alone in the ring (it moves every 20 s)"],
		["BOMB TAG", "Hit to pass the bomb; 1 point a second while you don't have it"]])
	var tools := [["Pause menu", "Dummy settings, Combo trials, Record, Playback, Reset, Info display"]]
	if not LocalInput.seat_uses_pad(0):   # (the F-keys: a keyboard player's shortcuts)
		tools.push_front(["F2 · F3 · F4 · F6 · F7 / F8", "Info display · control dummy · record · playback · reset centre / wall"])
	_moves_section(col, "TRAINING TOOLS", tools)

## A move list section: a heading, then one move a line: what to press (gold) and what it does.
func _moves_section(col: VBoxContainer, heading: String, rows: Array) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	col.add_child(gap)
	var h := UiTheme.title(heading, 30)
	h.add_theme_constant_override("shadow_offset_y", 2)
	col.add_child(h)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 4)
	col.add_child(g)
	for r in rows:
		var k := Label.new()
		k.text = str(r[0])
		k.custom_minimum_size = Vector2(360, 0)
		k.add_theme_font_size_override("font_size", UiTheme.fs(21))
		k.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
		g.add_child(k)
		var d := Label.new()
		d.text = str(r[1])
		d.custom_minimum_size = Vector2(600, 0)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.add_theme_font_size_override("font_size", UiTheme.fs(21))
		g.add_child(d)


## Pause menu page: music / effects / voices volume sliders (saved between sessions).
func _show_sound(v: VBoxContainer) -> void:
	_pause_enter_sub("sound")
	for c in v.get_children(): c.queue_free()
	var title := UiTheme.title("SOUND", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var box := PanelContainer.new()   # a navy slab holding the three rows
	var bsb := UiTheme.slab(Color(0.05, 0.07, 0.18, 0.92), UiTheme.INK, 8, 22, 4)
	bsb.content_margin_left = 34; bsb.content_margin_right = 34; bsb.content_margin_top = 26; bsb.content_margin_bottom = 26
	box.add_theme_stylebox_override("panel", bsb)
	v.add_child(box)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 26)
	box.add_child(rows)
	var first: Control = null
	var ps := pause_menu.get_node_or_null("PauseScreen") as PauseScreen
	for row in [["Music", "vol_music", "music"], ["Effects", "vol_sfx", "sound"], ["Voices", "vol_voice", "star"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 22)
		var ic := TextureRect.new()
		ic.texture = PauseScreen.icon(row[2])
		ic.custom_minimum_size = Vector2(56, 56)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(ic)
		var l := UiTheme.title(tr(row[0]).to_upper(), 34, Color.WHITE)
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.custom_minimum_size = Vector2(200, 0)
		h.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0; sl.max_value = 10; sl.step = 1
		sl.value = _vol_get(row[1])
		sl.custom_minimum_size = Vector2(520, 44)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		UiTheme.chunky_slider(sl)
		var num := UiTheme.title(str(int(sl.value)), 36, UiTheme.GOLD)
		num.custom_minimum_size = Vector2(56, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var key: String = row[1]
		sl.value_changed.connect(func(val: float):
			_vol_set(key, int(val))
			GameConfig.apply_volumes()
			num.text = str(int(val))
			if key == "vol_sfx" and ps != null: ps.play("pickup", 0.0, 1.0))   # (hear the new effects level)
		h.add_child(sl)
		h.add_child(num)
		rows.add_child(h)
		if first == null: first = sl
	var back := Button.new()
	back.text = "BACK"
	back.icon = PauseScreen.icon("back")
	back.add_theme_constant_override("icon_max_width", 40)
	back.custom_minimum_size = Vector2(0, 58)
	back.add_theme_font_size_override("font_size", 26)
	back.pressed.connect(_pause_back)   # (saves the volumes)
	v.add_child(back)
	UiTheme.juice(back)
	first.grab_focus.call_deferred()

## Pause menu page: rebind keys and pad buttons.
func _show_controls(v: VBoxContainer) -> void:
	_pause_enter_sub("controls")
	var ps := pause_menu.get_node_or_null("PauseScreen")
	if ps != null and ps.get("hints") != null: ps.hints.visible = false   # (this page runs to the foot of the screen and has its own help line)
	for c in v.get_children(): c.queue_free()
	var box := PanelContainer.new()   # the navy slab the other pages sit on
	var bsb := UiTheme.slab(Color(0.05, 0.07, 0.18, 0.92), UiTheme.INK, 8, 22, 4)
	bsb.content_margin_left = 24; bsb.content_margin_right = 24; bsb.content_margin_top = 8; bsb.content_margin_bottom = 18
	box.add_theme_stylebox_override("panel", bsb)
	v.add_child(box)
	var cp := ControlsPanel.new()
	box.add_child(cp)
	cp.build()
	cp.done.connect(_pause_back)   # (saves, refreshes the HUD's controls line)

func _vol_get(key: String) -> int:
	match key:
		"vol_music": return GameConfig.vol_music
		"vol_sfx": return GameConfig.vol_sfx
	return GameConfig.vol_voice

func _vol_set(key: String, val: int) -> void:
	match key:
		"vol_music": GameConfig.vol_music = val
		"vol_sfx": GameConfig.vol_sfx = val
		_: GameConfig.vol_voice = val


## PHOTO MODE (view/photo_mode.gd) over a frozen fight (from the pause menu) or the Theater (paused there): a free
## camera, looks, a frame, pictures to user://screenshots/. Closing it puts the camera, HUD and pause menu back.
func _open_photo(from: String) -> void:
	if photo != null or camera == null or state == null or net != null: return
	if from == "pause" and pause_menu == null: return
	_photo_focus = _pause_focus_index()
	get_viewport().gui_release_focus()
	photo = PhotoMode.new()
	add_child(photo)
	photo.closed.connect(_photo_closed)
	photo.open(self, from)

func _photo_closed() -> void:
	photo = null
	if pause_menu != null:
		var all: Array[Node] = pause_menu.find_children("*", "Button", true, false)
		if not all.is_empty(): (all[clampi(_photo_focus, 0, all.size() - 1)] as Button).grab_focus()

## fade: Resume (the button, or Esc / Start again): the screen fades out over 0.14 s; rebuilds and leaving go at once.
func _close_pause(fade := false) -> void:
	if photo != null: photo.close()
	if pause_menu != null:
		var ps := pause_menu.get_node_or_null("PauseScreen") as PauseScreen
		if fade and ps != null: ps.fade_out()   # (frees its layer when done)
		else: pause_menu.queue_free()
		pause_menu = null
	_pause_sub = ""
	pause_seat = -1
	GameConfig.set_paused(false)
	get_tree().paused = false
	_hud_texts_visible(true)
	if lab != null: _lab_refresh()

# ---------------------------------------------------------------- world
## The dressed stage for a stage id (rebuilt when an online match turns out to be on another stage).
func _build_stage(id: int) -> void:
	if stage_node != null:
		stage_node.queue_free()
		stage_node = null
	var stage: StageSkyhook
	match id:
		1: stage = StageFoundry.new()
		2: stage = StageClock.new()
		3: stage = StageDepot.new()
		4: stage = StageGalleon.new()
		5: stage = StageRuins.new()
		6: stage = StageFrost.new()
		7: stage = StageArcade.new()
		8: stage = StageRail.new()
		9: stage = StageManor.new()
		10: stage = StageCanopy.new()
		11: stage = StageScrap.new()
		12: stage = StageAqua.new()
		_: stage = StageSkyhook.new()
	stage_node = stage
	built_stage = id
	add_child(stage)
	stage.build()
	if not ("--no-cartoon" in GameConfig.args or "--no-cartoon" in OS.get_cmdline_user_args()):
		CartoonLook.apply(stage, id)
	else:
		Gfx.apply_stage(stage)
	Gfx.apply_viewport(get_viewport())

func _build_world() -> void:
	var graybox := "--graybox" in GameConfig.args or "--graybox" in OS.get_cmdline_user_args()
	if StageSkyhook.available() and not graybox:
		_build_stage(stage_choice)
		_make_camera()
		return
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = Color(0.08, 0.16, 0.3)
	psky.sky_horizon_color = Color(0.55, 0.42, 0.36)
	psky.ground_bottom_color = Color(0.12, 0.1, 0.08)
	psky.ground_horizon_color = Color(0.62, 0.5, 0.38)
	psky.sun_angle_max = 30.0
	sky.sky_material = psky
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.45
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_hdr_threshold = 1.4
	e.glow_bloom = 0.0
	e.ssao_enabled = true
	e.ssao_intensity = 1.6
	e.ssil_enabled = true
	e.sdfgi_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(0.45, 0.4, 0.38)
	e.fog_density = 0.0012
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.12
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	var half := Sim.ARENA_HALF / 1000.0
	# deck: weathered wooden planks over a brass-trimmed rim (airship dock placeholder)
	var floor := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(half * 2 + 1.2, 0.6, half * 2 + 1.2)
	floor.mesh = fm
	floor.position.y = -0.3
	var wood := StandardMaterial3D.new()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	noise.fractal_octaves = 5
	var ntex := NoiseTexture2D.new()
	ntex.noise = noise
	ntex.width = 512
	ntex.height = 512
	ntex.seamless = true
	wood.albedo_texture = ntex
	wood.albedo_color = Color(0.55, 0.36, 0.22)
	wood.roughness = 0.85
	wood.uv1_triplanar = true
	wood.uv1_scale = Vector3(0.6, 0.6, 0.04)
	floor.material_override = wood
	add_child(floor)

	var brass := _mat("brass", Color(0.8, 0.6, 0.3), 1.0, 0.3)
	for i in 4:
		var rail := MeshInstance3D.new()
		var rm := BoxMesh.new()
		var along := i < 2
		rm.size = Vector3(half * 2 + 1.2, 0.5, 0.25) if along else Vector3(0.25, 0.5, half * 2 + 1.2)
		rail.mesh = rm
		rail.material_override = brass
		var sgn := -1.0 if i % 2 == 0 else 1.0
		rail.position = Vector3(0, 0.25, sgn * (half + 0.48)) if along else Vector3(sgn * (half + 0.48), 0.25, 0)
		add_child(rail)
	for pole in Sim.POLES:
		var pm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = Sim.POLE_R / 1000.0
		cyl.bottom_radius = Sim.POLE_R / 1000.0
		cyl.height = 7.0
		pm.mesh = cyl
		pm.material_override = brass
		pm.position = FighterView.sim_to_world(pole[0], 3500, pole[1])
		add_child(pm)
		var cap := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.38
		sp.height = 0.76
		cap.mesh = sp
		cap.material_override = _mat("lamp", Color(1.0, 0.7, 0.35), 0.0, 0.4, Color(1.0, 0.6, 0.25), 1.6)
		cap.position = FighterView.sim_to_world(pole[0], 7100, pole[1])
		add_child(cap)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.65, 0.3)
		lamp.light_energy = 2.0
		lamp.omni_range = 9.0
		lamp.position = cap.position
		add_child(lamp)

	platforms_node = StagePlatforms.new()
	add_child(platforms_node)
	platforms_node.build(Stage.LAYOUTS[Stage.PH_DOCK]["plats"], {}, false)   # graybox: dock layout only
	_make_camera()

func _make_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 48
	add_child(camera)
	camera.position = Vector3(0, 14, 14)
	camera.look_at(Vector3.ZERO)

## The owner's pc_color (fighter JSON) for a Power Drive bolt / boulder; the stock look for anyone else.
func _drive_col(owner: int) -> Color:
	if owner < 0 or owner >= state.fighters.size(): return Color(-1, 0, 0)
	return Color(FighterDB.defs[state.fighters[owner][D.F_CHAR]].get("pc_color", "#73c0ff"))

var _plain_item_mat := {}
func _drive_mat(kind: int, owner: int) -> StandardMaterial3D:
	var c := _drive_col(owner)
	if c.r < 0:   # (no owner, the Colossus's boulders: the item's own material, looked up once; it used to build and throw away a mesh every frame per boulder to reach it)
		if not _plain_item_mat.has(kind): _plain_item_mat[kind] = _item_mesh(kind)[1]
		return _plain_item_mat[kind]
	var key := "drive_%d_%s" % [kind, c.to_html(false)]
	if kind == Sim.IK_BOLT: return _mat(key, c.lerp(Color.WHITE, 0.45), 0.0, 0.2, c, 9.0)
	return _mat(key, c.darkened(0.6), 0.1, 0.8, c, 1.8)

func _mat(key: String, c: Color, metal: float, rough: float, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	if mat_cache.has(key): return mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	mat_cache[key] = m
	return m

# ---------------------------------------------------------------- items & stones
## Textured wood for crates and barrels (stage textures when present, plain colour otherwise).
static var _wood_tex: Array = []
func _wood_mat(key: String, tint: Color) -> Material:
	var path := "res://assets/stage/skyhook/deck_albedo.png"
	if not ResourceLoader.exists(path): return _mat(key, tint, 0.0, 0.85)
	if mat_cache.has(key): return mat_cache[key]
	# (the three textures are kept for the whole session: off Skyhook Dock nothing else holds them, and reading them
	# when the first hammer or shotgun was picked up stopped the fight for 16-20 ms)
	if _wood_tex.is_empty():
		_wood_tex = [load(path), load("res://assets/stage/skyhook/deck_normal.png"), load("res://assets/stage/skyhook/deck_rough.png")]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _wood_tex[0]
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _wood_tex[1]
	m.roughness_texture = _wood_tex[2]
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.1
	mat_cache[key] = m
	return m

## A crate or barrel model: a body plus iron bands, as one mesh node tree.
## Cargo wears its real model (PropModels: assets/props3d/crate.glb, barrel.glb) when it's installed, standing on
## the node's origin at the size the primitives below had.
func _prop_node(kind: int) -> Node3D:
	var root := Node3D.new()
	if kind == Sim.IK_BARREL and PropModels.has("barrel"):
		root.add_child(PropModels.fit("barrel", Vector3(0, 1.05, 0)))
		return root
	if kind != Sim.IK_BARREL and PropModels.has("crate"):
		var cs := 1.55 if kind == Sim.IK_BIGCRATE else 0.92
		root.add_child(PropModels.fit("crate", Vector3(cs, cs, cs)))
		return root
	var iron := _mat("iron", Color(0.17, 0.16, 0.15), 0.9, 0.45)
	if kind == Sim.IK_BARREL:
		var body := MeshInstance3D.new()
		var c := CylinderMesh.new(); c.top_radius = 0.36; c.bottom_radius = 0.36; c.height = 1.0; c.radial_segments = 20
		body.mesh = c; body.material_override = _wood_mat("barrel", Color(0.72, 0.48, 0.3))
		body.position.y = 0.5
		root.add_child(body)
		for y in [0.15, 0.85]:
			var band := MeshInstance3D.new()
			var t := TorusMesh.new(); t.inner_radius = 0.35; t.outer_radius = 0.4; t.rings = 20
			band.mesh = t; band.material_override = iron; band.position.y = y; band.scale = Vector3(1, 0.5, 1)
			root.add_child(band)
		return root
	var sz := 1.55 if kind == Sim.IK_BIGCRATE else 0.9
	var box := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = Vector3(sz, sz, sz)
	box.mesh = b; box.material_override = _wood_mat("crate" if kind == Sim.IK_CRATE else "bigcrate", Color(0.86, 0.66, 0.44) if kind == Sim.IK_CRATE else Color(0.62, 0.45, 0.3))
	box.position.y = sz / 2
	root.add_child(box)
	for e in [0.1, 0.9]:
		var band := MeshInstance3D.new()
		var bb := BoxMesh.new(); bb.size = Vector3(sz * 1.02, 0.06, sz * 1.02)
		band.mesh = bb; band.material_override = iron; band.position.y = sz * e
		root.add_child(band)
	return root

func _cyl(r: float, h: float, mat: Material, pos: Vector3, rot := Vector3.ZERO, r2 := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r if r2 < 0.0 else r2; c.height = h; c.radial_segments = 16
	mi.mesh = c; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	return mi

func _boxm(size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = size
	mi.mesh = b; mi.material_override = mat; mi.position = pos
	return mi

const CANNON_LEN := 2.0   # the cannon model, muzzle to trail, in metres

## Models for the treasure chest and the new weapons (built from primitives, like the crates).
func _gear_node(kind: int) -> Node3D:
	if GadgetView.has(kind): return GadgetView.build(kind)   # (the items-and-economy gadgets: view/gadget_view.gd)
	var root := Node3D.new()
	var iron := _mat("iron", Color(0.17, 0.16, 0.15), 0.9, 0.45)
	var gold := _mat("gold", Color(1.0, 0.76, 0.3), 1.0, 0.25, Color(0.5, 0.32, 0.05), 0.4)
	match kind:
		Sim.IK_BOOMERANG:   # a carved wooden V with red-painted tips
			var bw := _wood_mat("boomerang", Color(0.72, 0.5, 0.3))
			var paint := _mat("boom_paint", Color(0.75, 0.12, 0.08), 0.0, 0.6)
			for sgn in [-1.0, 1.0]:
				var arm := _boxm(Vector3(0.5, 0.05, 0.11), bw, Vector3(sgn * 0.17, 0, -0.1))
				arm.rotation.y = sgn * 0.6
				root.add_child(arm)
				var tip := _boxm(Vector3(0.1, 0.06, 0.12), paint, Vector3(sgn * 0.38, 0, -0.25))
				tip.rotation.y = sgn * 0.6
				root.add_child(tip)
		Sim.IK_CHEST:
			if PropModels.has("chest"):   # the real model, lock toward the camera
				root.add_child(PropModels.fit("chest", Vector3(1.02, 0, 0)))
				return root
			var wood := _wood_mat("chest", Color(0.62, 0.28, 0.16))
			root.add_child(_boxm(Vector3(0.95, 0.5, 0.62), wood, Vector3(0, 0.25, 0)))
			root.add_child(_cyl(0.31, 0.95, wood, Vector3(0, 0.5, 0), Vector3(0, 0, PI / 2)))   # rounded lid
			for x in [-0.36, 0.36]:
				root.add_child(_boxm(Vector3(0.08, 0.52, 0.64), gold, Vector3(x, 0.26, 0)))
				root.add_child(_cyl(0.325, 0.08, gold, Vector3(x, 0.5, 0), Vector3(0, 0, PI / 2)))
			root.add_child(_boxm(Vector3(0.16, 0.2, 0.06), gold, Vector3(0, 0.48, 0.33)))      # lock plate
		Sim.IK_HAMMER:
			var grip := _wood_mat("handle", Color(0.55, 0.36, 0.22))
			root.add_child(_cyl(0.05, 1.25, grip, Vector3(0, 0.62, 0)))
			root.add_child(_cyl(0.25, 0.62, iron, Vector3(0, 1.32, 0), Vector3(0, 0, PI / 2)))   # the head
			for x in [-0.26, 0.26]:
				root.add_child(_cyl(0.265, 0.07, gold, Vector3(x, 1.32, 0), Vector3(0, 0, PI / 2)))
		Sim.IK_LAUNCHER:
			var tube := _mat("launcher", Color(0.22, 0.3, 0.22), 0.7, 0.4)
			root.add_child(_cyl(0.13, 1.25, tube, Vector3.ZERO, Vector3(PI / 2, 0, 0)))
			for z in [-0.6, 0.6]:
				root.add_child(_cyl(0.16, 0.08, gold, Vector3(0, 0, z), Vector3(PI / 2, 0, 0)))
			root.add_child(_boxm(Vector3(0.08, 0.28, 0.12), iron, Vector3(0, -0.2, 0.1)))      # grip
		Sim.IK_SHOTGUN:
			var steel := _mat("gunsteel", Color(0.3, 0.3, 0.32), 0.95, 0.3)
			for x in [-0.05, 0.05]:
				root.add_child(_cyl(0.05, 0.85, steel, Vector3(x, 0, -0.2), Vector3(PI / 2, 0, 0)))
			root.add_child(_boxm(Vector3(0.12, 0.16, 0.5), _wood_mat("handle", Color(0.55, 0.36, 0.22)), Vector3(0, -0.04, 0.42)))
			root.add_child(_cyl(0.07, 0.06, gold, Vector3(0, 0, -0.62), Vector3(PI / 2, 0, 0)))
		Sim.IK_SPEAR:
			root.add_child(_cyl(0.035, 2.0, _wood_mat("handle", Color(0.55, 0.36, 0.22)), Vector3.ZERO, Vector3(PI / 2, 0, 0)))
			root.add_child(_cyl(0.0, 0.34, _mat("blade", Color(0.85, 0.88, 0.95), 1.0, 0.15), Vector3(0, 0, -1.15), Vector3(-PI / 2, 0, 0), 0.09))
			root.add_child(_cyl(0.06, 0.08, gold, Vector3(0, 0, -0.96), Vector3(PI / 2, 0, 0)))
		Sim.IK_UMBRELLA:
			root.add_child(_cyl(0.025, 1.1, iron, Vector3(0, 0.55, 0)))
			var canopy := _cyl(0.0, 0.32, _mat("umbrella", Color(0.85, 0.2, 0.25), 0.0, 0.6), Vector3(0, 1.0, 0), Vector3.ZERO, 0.75)
			canopy.name = "canopy"
			root.add_child(canopy)
			root.add_child(_cyl(0.05, 0.12, gold, Vector3(0, 1.2, 0)))
		Sim.IK_SHIELD:
			var face := _mat("shieldface", Color(0.25, 0.35, 0.6), 0.6, 0.35)
			root.add_child(_cyl(0.46, 0.07, face, Vector3.ZERO, Vector3(PI / 2, 0, 0)))
			var rim := MeshInstance3D.new()
			var tr := TorusMesh.new(); tr.inner_radius = 0.43; tr.outer_radius = 0.5; tr.rings = 24
			rim.mesh = tr; rim.material_override = gold; rim.rotation = Vector3(PI / 2, 0, 0)
			root.add_child(rim)
			var boss := MeshInstance3D.new()
			var bs := SphereMesh.new(); bs.radius = 0.12; bs.height = 0.24
			boss.mesh = bs; boss.material_override = gold; boss.position = Vector3(0, 0, -0.05)
			root.add_child(boss)
		Sim.IK_FIREBOTTLE:
			var glass := _mat("bottleglass", Color(0.35, 0.6, 0.3), 0.1, 0.05)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.albedo_color.a = 0.45
			root.add_child(_cyl(0.13, 0.36, glass, Vector3(0, 0.18, 0)))
			root.add_child(_cyl(0.11, 0.26, _mat("bottleoil", Color(1.0, 0.5, 0.1), 0.0, 0.4, Color(1.0, 0.4, 0.05), 1.5), Vector3(0, 0.14, 0)))
			root.add_child(_cyl(0.045, 0.16, glass, Vector3(0, 0.44, 0), Vector3.ZERO, 0.11))   # neck
			root.add_child(_cyl(0.035, 0.14, _mat("rag", Color(0.85, 0.8, 0.65), 0.0, 1.0), Vector3(0, 0.56, 0)))
			var wick := MeshInstance3D.new()
			var ws := SphereMesh.new(); ws.radius = 0.07; ws.height = 0.16
			wick.mesh = ws; wick.material_override = _mat("flame", Color(1, 0.6, 0.2), 0.0, 1.0, Color(1, 0.5, 0.1), 7.0)
			wick.position = Vector3(0, 0.66, 0)
			root.add_child(wick)
		Sim.IK_TANK:
			# a chunky little yellow tank: hull, tracks, turret with an open hatch, the gun along -Z
			if PropModels.has("tank"):   # the real model, the size the primitives below add up to
				var tk := PropModels.fit("tank", Vector3(0, 0, 2.3))
				tk.position.z = -0.2
				root.add_child(tk)
				return root
			var paint := _mat("tankpaint", Color(0.98, 0.78, 0.15), 0.2, 0.45)
			var dark := _mat("tanktrack", Color(0.15, 0.15, 0.17), 0.3, 0.7)
			var trim := _mat("tanktrim", Color(0.85, 0.25, 0.15), 0.2, 0.5)
			root.add_child(_boxm(Vector3(1.25, 0.5, 1.75), paint, Vector3(0, 0.5, 0)))
			for x in [-0.72, 0.72]:
				root.add_child(_boxm(Vector3(0.32, 0.42, 1.85), dark, Vector3(x, 0.24, 0)))
				for z in [-0.6, 0.0, 0.6]:
					root.add_child(_cyl(0.17, 0.34, iron, Vector3(x, 0.22, z), Vector3(0, 0, PI / 2)))
			var turret := _cyl(0.5, 0.36, paint, Vector3(0, 0.92, 0.15))
			root.add_child(turret)
			var hatch := MeshInstance3D.new()
			var ht := TorusMesh.new(); ht.inner_radius = 0.28; ht.outer_radius = 0.36; ht.rings = 20
			hatch.mesh = ht; hatch.material_override = trim; hatch.position = Vector3(0, 1.1, 0.15)
			root.add_child(hatch)
			root.add_child(_cyl(0.09, 1.1, iron, Vector3(0, 0.92, -0.75), Vector3(PI / 2, 0, 0)))
			root.add_child(_cyl(0.12, 0.12, trim, Vector3(0, 0.92, -1.3), Vector3(PI / 2, 0, 0)))
			root.add_child(_boxm(Vector3(1.3, 0.08, 0.2), trim, Vector3(0, 0.76, -0.86)))
		Sim.IK_SHACKLES:
			# two iron cuffs on a chain with a little ball
			for x in [-0.22, 0.22]:
				var cuff := MeshInstance3D.new()
				var ct := TorusMesh.new(); ct.inner_radius = 0.1; ct.outer_radius = 0.16; ct.rings = 16
				cuff.mesh = ct; cuff.material_override = iron; cuff.position = Vector3(x, 0, 0); cuff.rotation.z = PI / 2
				root.add_child(cuff)
			root.add_child(_boxm(Vector3(0.3, 0.04, 0.04), iron, Vector3(0, 0, 0)))
			var ball := MeshInstance3D.new()
			var bsm := SphereMesh.new(); bsm.radius = 0.16; bsm.height = 0.32
			ball.mesh = bsm; ball.material_override = iron; ball.position = Vector3(0, -0.12, 0.25)
			root.add_child(ball)
		Sim.IK_SKATEBOARD:
			var deck := _mat("skatedeck", Color(0.2, 0.75, 0.95), 0.1, 0.5)
			root.add_child(_boxm(Vector3(0.28, 0.04, 0.85), deck, Vector3(0, 0.12, 0)))
			root.add_child(_boxm(Vector3(0.26, 0.05, 0.15), _mat("skatetrim", Color(1.0, 0.85, 0.2), 0.1, 0.5), Vector3(0, 0.15, -0.3)))
			for z in [-0.28, 0.28]:
				for x in [-0.12, 0.12]:
					root.add_child(_cyl(0.05, 0.05, _mat("skatewheel", Color(1.0, 0.4, 0.5), 0.0, 0.6), Vector3(x, 0.05, z), Vector3(0, 0, PI / 2)))
		Sim.IK_CANNON:
			# a bronze gun on a wooden carriage, barrel along -Z (the aim): the real model when it's installed
			if PropModels.has("cannon"):
				var gun := PropModels.fit("cannon", Vector3(0, 0, CANNON_LEN))
				gun.position.z = -0.22   # (the muzzle reaches further ahead than the carriage does behind)
				root.add_child(gun)
				return root
			var bronze := _mat("bronze", Color(0.62, 0.42, 0.22), 1.0, 0.3)
			var wood := _wood_mat("carriage", Color(0.45, 0.28, 0.16))
			root.add_child(_boxm(Vector3(0.75, 0.35, 1.3), wood, Vector3(0, 0.42, 0.1)))
			for x in [-0.45, 0.45]:
				root.add_child(_cyl(0.36, 0.1, wood, Vector3(x, 0.36, -0.25), Vector3(0, 0, PI / 2)))
				root.add_child(_cyl(0.37, 0.04, iron, Vector3(x * 1.12, 0.36, -0.25), Vector3(0, 0, PI / 2)))
				root.add_child(_cyl(0.3, 0.1, wood, Vector3(x, 0.3, 0.55), Vector3(0, 0, PI / 2)))
			var barrel := _cyl(0.24, 1.7, bronze, Vector3(0, 0.78, -0.35), Vector3(PI / 2 + 0.08, 0, 0), 0.17)
			root.add_child(barrel)
			root.add_child(_cyl(0.21, 0.12, bronze, Vector3(0, 0.85, -1.15), Vector3(PI / 2 + 0.08, 0, 0)))   # muzzle ring
			var knob := MeshInstance3D.new()
			var ks := SphereMesh.new(); ks.radius = 0.13; ks.height = 0.26
			knob.mesh = ks; knob.material_override = bronze; knob.position = Vector3(0, 0.74, 0.55)
			root.add_child(knob)
		Sim.IK_FIRE:
			var pool := MeshInstance3D.new()
			var pm := CylinderMesh.new(); pm.top_radius = 1.25; pm.bottom_radius = 1.3; pm.height = 0.03; pm.radial_segments = 20
			var scorch := _mat("scorch", Color(0.1, 0.05, 0.02), 0.0, 1.0, Color(1.0, 0.35, 0.05), 1.6)
			scorch.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			scorch.albedo_color.a = 0.8
			pool.mesh = pm; pool.material_override = scorch
			root.add_child(pool)
			var flames := CPUParticles3D.new()
			flames.amount = 70
			flames.lifetime = 0.7
			flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			flames.emission_sphere_radius = 1.0
			flames.direction = Vector3.UP
			flames.spread = 15.0
			flames.gravity = Vector3(0, 2.5, 0)
			flames.initial_velocity_min = 0.6
			flames.initial_velocity_max = 1.6
			flames.scale_amount_min = 0.5
			flames.scale_amount_max = 1.0
			var curve := Curve.new(); curve.add_point(Vector2(0, 0.4)); curve.add_point(Vector2(0.3, 1.0)); curve.add_point(Vector2(1, 0.0))
			flames.scale_amount_curve = curve
			var ramp := Gradient.new()
			ramp.set_color(0, Color(1.0, 0.85, 0.35)); ramp.set_color(1, Color(0.9, 0.15, 0.02, 0.0))
			flames.color_ramp = ramp
			var quad := QuadMesh.new(); quad.size = Vector2(0.45, 0.6)
			var fm := StandardMaterial3D.new()
			fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fm.vertex_color_use_as_albedo = true
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			var soft := GradientTexture2D.new()
			soft.fill = GradientTexture2D.FILL_RADIAL
			soft.fill_from = Vector2(0.5, 0.6); soft.fill_to = Vector2(0.5, 0.0)
			var sg := Gradient.new(); sg.set_color(0, Color(1, 1, 1, 1)); sg.set_color(1, Color(1, 1, 1, 0))
			soft.gradient = sg
			fm.albedo_texture = soft
			quad.material = fm
			flames.mesh = quad
			flames.position = Vector3(0, 0.1, 0)
			root.add_child(flames)
			var glow := OmniLight3D.new()
			glow.name = "glow"
			glow.light_color = Color(1.0, 0.55, 0.2); glow.light_energy = 2.2; glow.omni_range = 4.0
			glow.position = Vector3(0, 0.7, 0)
			root.add_child(glow)
		Sim.IK_ROCKET:
			var shell := _mat("rocket", Color(0.75, 0.2, 0.15), 0.5, 0.4)
			root.add_child(_cyl(0.08, 0.42, shell, Vector3.ZERO, Vector3(PI / 2, 0, 0)))
			root.add_child(_cyl(0.0, 0.16, shell, Vector3(0, 0, -0.29), Vector3(PI / 2, 0, 0), 0.08))
			var flame := MeshInstance3D.new()
			var fs := SphereMesh.new(); fs.radius = 0.13; fs.height = 0.3
			flame.mesh = fs; flame.material_override = _mat("flame", Color(1, 0.6, 0.2), 0.0, 1.0, Color(1, 0.5, 0.1), 7.0)
			flame.position = Vector3(0, 0, 0.3)
			root.add_child(flame)
	return root

const STAGE_CALLS := ["stage_skyhook", "stage_foundry", "stage_clock", "stage_depot", "stage_galleon", "stage_ruins", "stage_frost", "stage_arcade", "stage_rail", "stage_manor", "stage_canopy", "stage_scrapyard", "stage_aquarium"]   # (no stage_rail / stage_manor / stage_canopy / stage_scrapyard / stage_aquarium line recorded yet: Sfx skips a missing one)
const STAGE_MUSIC := ["skyhook", "foundry", "clock", "depot", "galleon", "ruins", "frost", "arcade", "rail", "manor", "canopy", "scrapyard", "aquarium"]
const CANNONBALL_VIEW := 97
const METEOR_VIEW := 99
const DRIVE_ROCK_VIEW := 98

func _item_mesh(kind: int) -> Array:
	match kind:
		CANNONBALL_VIEW:
			var ball := SphereMesh.new(); ball.radius = 0.2; ball.height = 0.4
			return [ball, _mat("cannonball", Color(0.08, 0.08, 0.09), 0.9, 0.35)]
		DRIVE_ROCK_VIEW:
			var boulder := SphereMesh.new(); boulder.radius = 0.5; boulder.height = 0.9; boulder.radial_segments = 9; boulder.rings = 5
			return [boulder, _mat("boulder", Color(0.2, 0.35, 0.33), 0.1, 0.8, Color(0.2, 1.0, 0.85), 1.8)]
		Sim.IK_BOLT:
			var cap := CapsuleMesh.new(); cap.radius = 0.12; cap.height = 0.9
			return [cap, _mat("bolt", Color(0.6, 0.85, 1.0), 0.0, 0.2, Color(0.45, 0.8, 1.0), 9.0)]
		METEOR_VIEW:
			var rock := SphereMesh.new(); rock.radius = 0.6; rock.height = 1.1; rock.radial_segments = 10; rock.rings = 6
			return [rock, _mat("meteor", Color(0.35, 0.18, 0.1), 0.0, 0.9, Color(1.0, 0.4, 0.08), 3.5)]
		Sim.IK_WINDCHARM, Sim.IK_FURYCHARM:
			var gem := SphereMesh.new(); gem.radius = 0.22; gem.height = 0.5; gem.radial_segments = 6; gem.rings = 2
			if kind == Sim.IK_WINDCHARM: return [gem, _mat("windcharm", Color(0.7, 0.95, 1.0), 0.2, 0.15, Color(0.4, 0.85, 1.0), 2.5)]
			return [gem, _mat("furycharm", Color(1.0, 0.4, 0.3), 0.2, 0.15, Color(1.0, 0.25, 0.1), 2.5)]
		Sim.IK_MINE:
			var disc := CylinderMesh.new(); disc.top_radius = 0.24; disc.bottom_radius = 0.3; disc.height = 0.12; disc.radial_segments = 16
			return [disc, _mat("mine", Color(0.16, 0.17, 0.14), 0.75, 0.45, Color(1.0, 0.12, 0.06), 0.35)]
		Sim.IK_CRATE:
			var b := BoxMesh.new(); b.size = Vector3(0.9, 0.9, 0.9)
			return [b, _mat("crate", Color(0.55, 0.38, 0.2), 0.0, 0.9)]
		Sim.IK_BOMB:
			var s := SphereMesh.new(); s.radius = 0.38; s.height = 0.76
			return [s, _mat("bomb", Color(0.08, 0.08, 0.1), 0.6, 0.35, Color(1, 0.2, 0.1), 0.6)]
		Sim.IK_SWORD:
			var b2 := BoxMesh.new(); b2.size = Vector3(0.1, 0.12, 1.4)
			return [b2, _mat("blade", Color(0.85, 0.88, 0.95), 1.0, 0.15)]
		Sim.IK_FROSTBLADE:
			var b5 := PrismMesh.new(); b5.size = Vector3(0.16, 1.5, 0.1)   # a jagged icicle of a blade
			var ice := _mat("frostblade", Color(0.4, 0.72, 1.0), 0.2, 0.05, Color(0.15, 0.5, 1.0), 1.6)
			ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ice.albedo_color.a = 0.8
			return [b5, ice]
		Sim.IK_PISTOL:
			var b3 := BoxMesh.new(); b3.size = Vector3(0.18, 0.3, 0.6)
			return [b3, _mat("gun", Color(0.25, 0.22, 0.2), 0.9, 0.3)]
		Sim.IK_FOOD:
			var s2 := SphereMesh.new(); s2.radius = 0.32; s2.height = 0.64
			return [s2, _mat("food", Color(0.85, 0.15, 0.12), 0.0, 0.4, Color(0.4, 0.05, 0.02), 0.5)]
		Sim.IK_BULLET:
			var s3 := SphereMesh.new(); s3.radius = 0.12; s3.height = 0.24
			return [s3, _mat("bullet", Color(1, 0.9, 0.5), 0.0, 0.2, Color(1, 0.8, 0.3), 6.0)]
		Sim.IK_EXPLOSION:
			var s4 := SphereMesh.new(); s4.radius = 1.0; s4.height = 2.0
			var m := _mat("boom", Color(1, 0.5, 0.1), 0.0, 1.0, Color(1, 0.45, 0.1), 8.0)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.6
			return [s4, m]
	return [null, null]

## A glowing gold ring on the floor under every item lying there to be picked up (weapons, throwables, charms,
## food), so a small or plain item reads as "something to grab" (players lost what came out of chests).
const NOT_PICKUPS := [Sim.IK_CRATE, Sim.IK_BARREL, Sim.IK_BIGCRATE, Sim.IK_CHEST, Sim.IK_CANNON, Sim.IK_TANK, Sim.IK_FIRE,
	Sim.IK_EXPLOSION, Sim.IK_BULLET, Sim.IK_ROCKET, Sim.IK_BOLT, Sim.IK_GUST, Sim.IK_HOOK]
var item_rings: Array[MeshInstance3D] = []
var _ring_mesh: TorusMesh = null
var _ring_mat: StandardMaterial3D = null

func _pickup_ring(i: int) -> MeshInstance3D:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.36
		_ring_mesh.outer_radius = 0.46
		_ring_mesh.rings = 24
		_ring_mesh.ring_segments = 6
		_ring_mat = StandardMaterial3D.new()
		_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ring_mat.albedo_color = Color(1.0, 0.85, 0.3, 0.85)
		_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	while item_rings.size() <= i:
		var r := MeshInstance3D.new()
		r.mesh = _ring_mesh
		r.material_override = _ring_mat
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.scale = Vector3(1, 0.25, 1)
		r.visible = false
		add_child(r)
		item_rings.append(r)
	return item_rings[i]

## Item pictures (assets/items/<album name>.png, Higgsfield art via tools/make_item_icons.py): an item lying on the
## floor shows as its picture, big (ITEM_ICON_M tall), floating over its ring, instead of the small 3D prop; held,
## thrown or flying it's the 3D model again. Kinds without a picture keep the 3D prop.
const ITEM_ICON_M := 0.95
var item_sprites: Array[Sprite3D] = []
var _icon_tex := {}   # kind -> Texture2D or null

func _item_icon(kind: int) -> Texture2D:
	if not _icon_tex.has(kind):
		var path := "res://assets/items/%s.png" % Sim.item_name(kind)
		_built_note = "loaded the %s picture" % Sim.item_name(kind)
		_icon_tex[kind] = load(path) if ResourceLoader.exists(path) else null
	return _icon_tex[kind]

func _item_sprite(i: int) -> Sprite3D:
	while item_sprites.size() <= i:
		var sp := Sprite3D.new()
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp.visible = false
		add_child(sp)
		item_sprites.append(sp)
	return item_sprites[i]

## True (and the picture placed) when item i is drawn as its picture this frame.
func _draw_item_icon(i: int, it: PackedInt32Array) -> bool:
	var on := _is_floor_pickup(it)
	if on and ItemModels.has(it[D.I_KIND]):   # a real model: turning slowly over its ring
		if i < item_sprites.size(): item_sprites[i].visible = false
		_pose_item_model(i, it, _floor_pos(i, it))
		return true
	var tex: Texture2D = _item_icon(it[D.I_KIND]) if on else null
	if tex == null:
		if i < item_sprites.size(): item_sprites[i].visible = false
		return false
	var sp := _item_sprite(i)
	if sp.texture != tex: sp.texture = tex
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.flip_h = false
	sp.basis = Basis()   # (a picture that was just held had a tilt)
	var fs := _floor_scale(i)
	sp.pixel_size = ITEM_ICON_M * fs / float(maxi(tex.get_height(), 1))
	sp.position = _floor_pos(i, it) + Vector3(0, 0.62 * maxf(fs, 0.75) + 0.07 * sin(t * 3.0 + i), 0)
	sp.visible = true
	return true

## Held and thrown items show their picture too (so an item looks the same in the hand as on the floor): a flat
## cut-out facing the camera at the hand, tilted back at rest and swung through on each use; thrown ones spin.
const ITEM_ICON_HELD_M := 0.72
const ITEM_ICON_FLY_M := 0.6
func _draw_item_icon_held(i: int, it: PackedInt32Array, node: Node3D, pos: Vector3) -> void:
	var st: int = it[D.I_STATE]
	if st != D.IS_HELD and st != D.IS_FLYING: return
	if it[D.I_KIND] in NOT_PICKUPS: return
	if it[D.I_KIND] == Sim.IK_CYCLONEBOMB and it[D.I_USES] == Sim.CYCLONE_MARK: return   # (whirling: GadgetView's funnel shows, not the bomb)
	if ItemModels.has(it[D.I_KIND]):
		_pose_item_model(i, it, pos)
		node.visible = false   # (the model stands in for the primitive prop)
		return
	var tex := _item_icon(it[D.I_KIND])
	if tex == null or camera == null: return
	var sp := _item_sprite(i)
	if sp.texture != tex: sp.texture = tex
	sp.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	var tilt := 0.0
	var size := ITEM_ICON_HELD_M
	if st == D.IS_FLYING:
		tilt = t * 11.0 + i
		size = ITEM_ICON_FLY_M
	elif it[D.I_OWNER] >= 0 and it[D.I_OWNER] < state.fighters.size():
		var o: PackedInt32Array = state.fighters[it[D.I_OWNER]]
		var face_right := (FighterView.sim_to_world(o[D.F_X] + FX.sin_q(o[D.F_FACE]), 0, o[D.F_Z] + FX.cos_q(o[D.F_FACE])) - FighterView.sim_to_world(o[D.F_X], 0, o[D.F_Z])).dot(camera.global_transform.basis.x) >= 0.0
		tilt = 0.45   # resting: tipped back over the shoulder
		if o[D.F_STATE] == D.S_ATTACK and o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE:
			var m := Sim._move_def(o)
			var fr: int = o[D.F_SFRAME]
			var su: int = maxi(int(m["startup"]), 1)
			if fr < su: tilt = lerpf(0.45, 1.3, float(fr) / su)                                     # wind up
			else: tilt = lerpf(1.3, -1.2, clampf(float(fr - su) / maxf(float(m["active"]), 1.0), 0.0, 1.0))   # swing through
		if not face_right: tilt = -tilt   # (mirror for a fighter facing screen-left)
		sp.flip_h = not face_right
	sp.pixel_size = size / float(maxi(tex.get_height(), 1))
	var cb := camera.global_transform.basis
	sp.global_transform = Transform3D(cb * Basis(Vector3(0, 0, 1), -tilt), pos + Vector3(0, 0.05, 0))
	sp.visible = true
	node.visible = false   # (the picture stands in for the 3D model)

## Real item models (view/item_models.gd): one node per item slot, rebuilt when the slot's kind changes. On the
## floor the model turns slowly over its ring, leaning so the camera sees its side; thrown it tumbles; held it sits
## in the owner's right hand (ModelFighterView.hand_world) and is swung, thrust or aimed by how it's used
## (ItemModels.TUNE "hold").
var item_models: Array[Node3D] = []

func _hide_item_model(i: int) -> void:
	if i < item_models.size() and item_models[i] != null: item_models[i].visible = false

func _pose_item_model(i: int, it: PackedInt32Array, pos: Vector3) -> void:
	var kind: int = it[D.I_KIND]
	while item_models.size() <= i: item_models.append(null)
	var n := item_models[i]
	if n == null or n.get_meta("kind") != kind:
		if n != null: n.queue_free()
		_built_note = "made the %s model" % Sim.item_name(kind)
		n = ItemModels.make(kind)
		n.set_meta("kind", kind)
		add_child(n)
		item_models[i] = n
	n.visible = true
	var st: int = it[D.I_STATE]
	if st == D.IS_GROUND:
		ItemModels.pose_floor(n, kind, pos, t, i, _floor_scale(i))
	elif st == D.IS_FLYING or it[D.I_OWNER] < 0 or it[D.I_OWNER] >= state.fighters.size():
		ItemModels.pose_thrown(n, pos, FighterView.face_to_yaw(FX.atan2_q(it[D.I_VX], it[D.I_VZ])), t, i, kind)
	else:
		var o: PackedInt32Array = state.fighters[it[D.I_OWNER]]
		var fv: Node3D = fighter_views[it[D.I_OWNER]]
		var use := -1.0   # not in use; 0..1 winding up, 1..2 swinging through
		if o[D.F_STATE] == D.S_ATTACK and o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE:
			var m := Sim._move_def(o)
			var su := maxi(int(m["startup"]), 1)
			var fr: int = o[D.F_SFRAME]
			use = float(fr) / su if fr < su else 1.0 + clampf(float(fr - su) / maxf(float(m["active"]), 1.0), 0.0, 1.0)
		var tall: float = FighterDB.defs[o[D.F_CHAR]]["hurt_height"] / 1000.0 * fv.scale.y
		var glide := kind == Sim.IK_UMBRELLA and o[D.F_GROUNDED] == 0 and (o[D.F_PREVIN] & D.IN_JUMP) != 0 and o[D.F_VY] <= Sim.UMBRELLA_FALL
		ItemModels.pose_held(n, kind, pos, fv.position, FighterView.face_to_yaw(o[D.F_FACE]), fv.hand_world() if fv.has_method("hand_world") else null, use, tall, glide)

## An item lying on the floor to be picked up (drawn over a gold ring, as its model or picture).
func _is_floor_pickup(it: PackedInt32Array) -> bool:
	return it[D.I_STATE] == D.IS_GROUND and not (it[D.I_KIND] in NOT_PICKUPS) and it[D.I_USES] != Sim.PROP_MARK \
		and not (it[D.I_KIND] == Sim.IK_MINE and it[D.I_USES] == Sim.MINE_ARMED)

## Floor items kept apart on screen. The sim lets items land close together (a chest bursting, two drops on one
## spot), and the real models, bigger than the old props, would sink into each other and into crates, barrels and
## chests. So, view only (the sim, replays and online play are untouched), every frame:
## 1. each pickup is nudged sideways: every overlapping pair is pushed apart until each has its room (its model's
##    turning radius, at least its ring: _spread_radius) plus SPREAD_GAP. Crates, barrels, chests and cannons don't
##    move; pickups make way for them. A nudge stays under SPREAD_MAX (well inside Sim.ITEM_PICK_R, so standing on
##    the drawn item still picks it up) and out of stage blocks;
## 2. what still doesn't fit (a pile too big to spread that far) is drawn smaller, model, picture and ring alike,
##    until it does (never below SPREAD_MIN_SCALE).
## Both ease in, so a newly landed item slides aside instead of popping. The layout is only worked out again when
## something on the floor lands, goes or moves (_spread_key).
const SPREAD_GAP := 0.1
const SPREAD_MAX := 0.55
const SPREAD_PASSES := 12
const SPREAD_ROUNDS := 12
const SPREAD_SHRINK := 0.88
const SPREAD_EASE := 10.0
const SPREAD_MIN_SCALE := 0.3
const SPREAD_ICON_R := 0.45    # a picture item's half width
const SPREAD_RING_R := 0.5     # the gold ring's outer edge (pulsing)
const SPREAD_SAME_LEVEL := 0.8 # items further apart in height than this are on different floors and never meet
const SPREAD_PROP_R := {Sim.IK_CRATE: 0.64, Sim.IK_BIGCRATE: 1.1, Sim.IK_BARREL: 0.42, Sim.IK_CHEST: 0.62,
	Sim.IK_CANNON: 0.85, Sim.IK_TANK: 1.0}
var _spread := {}        # item index -> Vector3 nudge being drawn (eased toward the target)
var _spread_scale := {}  # item index -> size it's drawn at (eased; 1 = full size)
var _spread_t := -1.0

## Room item `it` takes on the floor, 0 for an item that isn't spread (held, flying, an effect).
func _spread_radius(it: PackedInt32Array) -> float:
	if it[D.I_STATE] != D.IS_GROUND: return 0.0
	var k: int = it[D.I_KIND]
	if _is_floor_pickup(it):
		if ItemModels.has(k): return maxf(ItemModels.floor_radius(k), SPREAD_RING_R)
		return maxf(SPREAD_ICON_R, SPREAD_RING_R)
	return float(SPREAD_PROP_R.get(k, 0.0))

func _spread_floor_items() -> void:
	var dt := clampf(t - _spread_t, 0.0, 0.1) if _spread_t >= 0.0 else 1.0
	_spread_t = t
	var idx: Array[int] = []
	var at: Array[Vector3] = []
	var rad: Array[float] = []
	var pin: Array[bool] = []
	var key: Array[int] = []   # what was lying where: the layout is only worked out again when this changes
	var who: Array[int] = []   # ... and just which items, for the rate limit below
	for i in state.items.size():
		var it: PackedInt32Array = state.items[i]
		var r := _spread_radius(it)
		if r <= 0.0 or not _is_floor_pickup(it):
			_spread.erase(i)
			_spread_scale.erase(i)
		if r <= 0.0: continue
		idx.append(i)
		at.append(FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z]))
		rad.append(r)
		pin.append(not _is_floor_pickup(it))
		key.append_array([i, it[D.I_KIND], it[D.I_X] / 150, it[D.I_Y] / 150, it[D.I_Z] / 150, int(pin[-1])])
		who.append_array([i, it[D.I_KIND], int(pin[-1])])
	for i in _spread.keys():
		if i >= state.items.size():
			_spread.erase(i)
			_spread_scale.erase(i)
	# The same items only moved (the Foundry's belts, the Galleon's waves and the Frostpeak gusts carry everything on
	# the floor every tick): worked out again ten times a second at most, the easing covers the rest. Something new
	# landed or went: at once. (It used to run every frame on those stages: up to 12 x 12 passes over every pair,
	# several milliseconds of a handheld's frame with a pile of items; 2026-11-27.)
	var moved_only: bool = who == _spread_who and key != _spread_key
	if key != _spread_key and (not moved_only or t - _spread_solved_t >= 0.1):
		_spread_key = key
		_spread_who = who
		_spread_solved_t = t
		_spread_solve(idx, at, rad, pin)
	var k := 1.0 - exp(-SPREAD_EASE * dt)
	for a in idx.size():
		if pin[a]: continue
		var i: int = idx[a]
		_spread[i] = (_spread.get(i, Vector3.ZERO) as Vector3).lerp(_spread_goal.get(i, Vector3.ZERO), k)
		_spread_scale[i] = lerpf(float(_spread_scale.get(i, 1.0)), float(_spread_goal_scale.get(i, 1.0)), k)
	if gear_test == 14 and Engine.get_frames_drawn() % 90 == 0:   # (the pile test: the tightest pair as drawn)
		print("SPREAD items=%d tightest gap=%.3f m smallest=%.2f" % _spread_report(idx, at, rad, pin))

var _spread_key: Array[int] = []
var _spread_who: Array[int] = []
var _spread_solved_t := -1.0
var _spread_goal := {}        # item index -> nudge the layout wants
var _spread_goal_scale := {}  # item index -> size the layout wants

## Works out where every floor pickup goes: push overlapping pairs apart (radii scaled by fit); whatever still
## overlaps is made a little smaller (SPREAD_SHRINK) and the pushing runs again, until nothing touches.
func _spread_solve(idx: Array[int], at: Array[Vector3], rad: Array[float], pin: Array[bool]) -> void:
	var n := idx.size()
	var push: Array[Vector3] = []
	push.resize(n)
	push.fill(Vector3.ZERO)
	var fit: Array[float] = []
	fit.resize(n)
	fit.fill(1.0)
	for round_n in SPREAD_ROUNDS:
		for pass_n in SPREAD_PASSES:
			var moved := false
			for a in n:
				for b in range(a + 1, n):
					if pin[a] and pin[b]: continue
					if absf(at[a].y - at[b].y) > SPREAD_SAME_LEVEL: continue
					var d := (at[b] + push[b]) - (at[a] + push[a])
					d.y = 0.0
					var need := rad[a] * fit[a] + rad[b] * fit[b] + SPREAD_GAP
					var dist := d.length()
					if dist >= need - 0.001: continue
					var dir := d / dist if dist > 0.001 else Vector3(cos(idx[b] * 2.4), 0, sin(idx[b] * 2.4))   # (same spot: a fixed way per item)
					var over := need - dist
					if pin[a]: push[b] += dir * over
					elif pin[b]: push[a] -= dir * over
					else:
						push[a] -= dir * (over * 0.5)
						push[b] += dir * (over * 0.5)
					moved = true
			for a in n:   # never too far; never into a block (backed off until it's clear)
				if pin[a] or push[a] == Vector3.ZERO: continue
				push[a] = push[a].limit_length(SPREAD_MAX)
				for tries in 4:
					var p := at[a] + push[a]
					if Stage.solid_at(state, int(p.x * 1000.0), int(p.y * 1000.0) + 1, int(-p.z * 1000.0), Sim.ITEM_SOLID_R) < 0: break
					push[a] = Vector3.ZERO if tries == 3 else push[a] * 0.5
			if not moved: break
		var crowded := false
		var shrink: Array[bool] = []
		shrink.resize(n)
		shrink.fill(false)
		for a in n:
			for b in range(a + 1, n):
				if pin[a] and pin[b]: continue
				if absf(at[a].y - at[b].y) > SPREAD_SAME_LEVEL: continue
				var pa := at[a] + push[a]
				var pb := at[b] + push[b]
				if Vector2(pa.x - pb.x, pa.z - pb.z).length() >= rad[a] * fit[a] + rad[b] * fit[b] + SPREAD_GAP - 0.005: continue
				crowded = true
				if not pin[a]: shrink[a] = true
				if not pin[b]: shrink[b] = true
		if not crowded: break
		for a in n:
			if shrink[a]: fit[a] = maxf(fit[a] * SPREAD_SHRINK, SPREAD_MIN_SCALE)
	_spread_goal.clear()
	_spread_goal_scale.clear()
	for a in n:
		if pin[a]: continue
		_spread_goal[idx[a]] = push[a]
		_spread_goal_scale[idx[a]] = fit[a]

## [items, tightest gap between two as drawn (metres, below 0 = touching), smallest size] for the pile test.
func _spread_report(idx: Array[int], at: Array[Vector3], rad: Array[float], pin: Array[bool]) -> Array:
	var n := idx.size()
	var worst := INF
	var smallest := 1.0
	for a in n:
		if not pin[a]: smallest = minf(smallest, _floor_scale(idx[a]))
		for b in range(a + 1, n):
			if (pin[a] and pin[b]) or absf(at[a].y - at[b].y) > SPREAD_SAME_LEVEL: continue
			var pa: Vector3 = at[a] + (_spread.get(idx[a], Vector3.ZERO) as Vector3)
			var pb: Vector3 = at[b] + (_spread.get(idx[b], Vector3.ZERO) as Vector3)
			var ra: float = rad[a] * (1.0 if pin[a] else _floor_scale(idx[a]))
			var rb: float = rad[b] * (1.0 if pin[b] else _floor_scale(idx[b]))
			worst = minf(worst, Vector2(pa.x - pb.x, pa.z - pb.z).length() - ra - rb)
	return [n, worst, smallest]

## Where floor item i is drawn: where the sim has it, plus its spread nudge.
func _floor_pos(i: int, it: PackedInt32Array) -> Vector3:
	return FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z]) + (_spread.get(i, Vector3.ZERO) as Vector3)

## Size floor item i is drawn at (below 1 when it's squeezed in among others).
func _floor_scale(i: int) -> float:
	return float(_spread_scale.get(i, 1.0))

func _update_pickup_rings() -> void:
	for i in maxi(item_rings.size(), state.items.size()):
		var show := false
		var it: PackedInt32Array
		if i < state.items.size():
			it = state.items[i]
			show = _is_floor_pickup(it)
		if not show:
			if i < item_rings.size(): item_rings[i].visible = false
			continue
		var r := _pickup_ring(i)
		r.visible = true
		r.position = _floor_pos(i, it) + Vector3(0, 0.04, 0)
		var pulse := (1.0 + 0.1 * sin(t * 4.0 + i)) * _floor_scale(i)
		r.scale = Vector3(pulse, 0.25, pulse)

func _draw_items() -> void:
	_spread_floor_items()
	_update_pickup_rings()
	while item_nodes.size() < state.items.size():
		var mi := MeshInstance3D.new()
		mi.set_meta("kind", -1)
		add_child(mi)
		item_nodes.append(mi)
	for k in range(state.items.size(), item_sprites.size()): item_sprites[k].visible = false
	for k in range(state.items.size(), item_models.size()): _hide_item_model(k)
	for i in item_nodes.size():
		var node := item_nodes[i]
		_hide_item_model(i)   # (shown again below if this item is drawn as its model this frame)
		if i >= state.items.size() or state.items[i][D.I_STATE] == D.IS_NONE:
			node.visible = false
			if i < item_sprites.size(): item_sprites[i].visible = false
			continue
		if _draw_item_icon(i, state.items[i]):
			node.visible = false   # (the picture stands in for the prop)
			continue
		var it: PackedInt32Array = state.items[i]
		var kind: int = it[D.I_KIND]
		if kind == Sim.IK_BOMB and it[D.I_USES] == 2: kind = METEOR_VIEW   # Sudden Death meteor
		if kind == Sim.IK_BOMB and it[D.I_USES] == Sim.DRIVE_ROCK: kind = DRIVE_ROCK_VIEW   # Gully's lobbed boulder
		if kind == Sim.IK_ROCKET and (it[D.I_USES] == Sim.CANNON_SHOT or it[D.I_USES] == Sim.TANK_SHOT): kind = CANNONBALL_VIEW
		# carried overhead in both hands: cargo and treasure chests
		var is_prop_kind := kind == Sim.IK_CRATE or kind == Sim.IK_BARREL or kind == Sim.IK_BIGCRATE or kind == Sim.IK_CHEST
		var is_gear := kind in [Sim.IK_BOOMERANG, Sim.IK_CHEST, Sim.IK_HAMMER, Sim.IK_LAUNCHER, Sim.IK_ROCKET, Sim.IK_SHOTGUN, Sim.IK_SPEAR, Sim.IK_UMBRELLA, Sim.IK_SHIELD, Sim.IK_FIREBOTTLE, Sim.IK_FIRE, Sim.IK_CANNON, Sim.IK_TANK, Sim.IK_SHACKLES, Sim.IK_SKATEBOARD] or GadgetView.has(kind)
		if node.get_meta("kind") != kind:
			var b0 := Time.get_ticks_usec()
			for c in node.get_children(): c.queue_free()
			if is_gear:
				node.mesh = null
				node.add_child(_gear_node(kind))
			elif is_prop_kind:
				node.mesh = null
				node.add_child(_prop_node(kind))
			else:
				var mm := _item_mesh(kind)
				node.mesh = mm[0]
				node.material_override = mm[1]
			node.set_meta("kind", kind)
			_built_note = "built the %s prop in %.1f ms" % [Sim.item_name(kind), (Time.get_ticks_usec() - b0) / 1000.0]
		if kind == Sim.IK_BOLT or kind == DRIVE_ROCK_VIEW:   # a Power Drive shot glows in its thrower's Power Change colour
			var dm := _drive_mat(kind, it[D.I_OWNER])
			if node.material_override != dm: node.material_override = dm
		node.visible = true
		var pos := FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z])
		node.rotation = Vector3.ZERO
		node.scale = Vector3.ONE
		if is_prop_kind and it[D.I_STATE] == D.IS_GROUND and it[D.I_USES] == Sim.PROP_MARK:
			node.rotation.y = deg_to_rad(it[D.I_TIMER])   # placed cargo just sits there
		elif is_prop_kind and it[D.I_STATE] == D.IS_HELD:
			var o2: PackedInt32Array = state.fighters[it[D.I_OWNER]]
			var yaw2 := FighterView.face_to_yaw(o2[D.F_FACE])
			var hh: float = FighterDB.defs[o2[D.F_CHAR]]["hurt_height"] / 1000.0
			pos = fighter_views[it[D.I_OWNER]].position + Vector3(0, hh * 0.92, 0) + Vector3(0, 0, -0.15).rotated(Vector3.UP, yaw2)
			node.rotation.y = yaw2   # hoisted overhead
		elif is_prop_kind and it[D.I_STATE] == D.IS_FLYING:
			node.rotation = Vector3(t * 6.0, t * 4.0, 0)
		elif kind == Sim.IK_CHEST:
			node.rotation.y = 0.25   # sits still, turned a little toward the camera
		elif is_prop_kind:
			pos.y += 0.05
			node.rotation.y = t * 1.5
		elif kind == Sim.IK_ROCKET:
			node.rotation.y = FighterView.face_to_yaw(FX.atan2_q(it[D.I_VX], it[D.I_VZ])) + PI
		elif kind == Sim.IK_BOLT:
			node.rotation = Vector3(PI / 2, FighterView.face_to_yaw(FX.atan2_q(it[D.I_VX], it[D.I_VZ])), 0)
			node.rotation_order = EULER_ORDER_YXZ
		elif (kind == Sim.IK_HAMMER or kind == Sim.IK_LAUNCHER) and it[D.I_STATE] == D.IS_HELD:
			var ow: PackedInt32Array = state.fighters[it[D.I_OWNER]]
			var oyaw := FighterView.face_to_yaw(ow[D.F_FACE])
			var base: Vector3 = fighter_views[it[D.I_OWNER]].position
			node.rotation.y = oyaw
			if kind == Sim.IK_LAUNCHER:
				pos = base + Vector3(0, 1.45, 0) + Vector3(0.32, 0, -0.1).rotated(Vector3.UP, oyaw)   # on the shoulder
			else:
				pos = base + Vector3(0, 0.95, 0) + Vector3(0.4, 0, -0.35).rotated(Vector3.UP, oyaw)
				# swing: raised back over the shoulder while winding up, slammed down in front on the hit
				var tilt := 0.45
				if ow[D.F_STATE] == D.S_ATTACK and ow[D.F_MOVE] >= Sim.ITEM_MOVE_BASE and Sim._move_def(ow)["name"] == "hammer":
					var m: Dictionary = Sim._move_def(ow)
					var fr: int = ow[D.F_SFRAME]
					if fr < m["startup"]: tilt = lerpf(0.45, 1.5, float(fr) / m["startup"])
					elif fr < m["startup"] + m["active"]: tilt = lerpf(1.5, -1.7, minf(1.0, float(fr - m["startup"]) / 3.0))
					else: tilt = lerpf(-1.7, 0.45, float(fr - m["startup"] - m["active"]) / m["recovery"])
				node.rotation.x = tilt
				node.scale = Vector3.ONE * 0.9
		elif kind == Sim.IK_CANNON:
			node.rotation.y = FighterView.face_to_yaw(it[D.I_HP])   # stays put; turns with its aim
		elif kind == Sim.IK_TANK:
			node.rotation.y = FighterView.face_to_yaw(it[D.I_VX])
			if it[D.I_STATE] == D.IS_HELD: pos = fighter_views[it[D.I_OWNER]].position
			var dent := 1.0 - clampf(it[D.I_HP] / float(Sim.TANK_HP), 0.0, 1.0)
			node.scale = Vector3(1.0, 1.0 - 0.08 * dent, 1.0)   # squashing as it takes a beating
			if it[D.I_STATE] == D.IS_HELD and state.fighters[it[D.I_OWNER]][D.F_STATE] == D.S_RUN:
				pos.y += 0.03 * sin(t * 40.0)   # engine rumble on the move
		elif kind == Sim.IK_FIRE:
			pos.y += 0.03
			var left := it[D.I_TIMER] / float(Sim.FIRE_TICKS)
			node.scale = Vector3.ONE * clampf(left * 4.0, 0.25, 1.0)   # dies down at the end
			var glow: OmniLight3D = node.get_child(0).get_node_or_null("glow") if node.get_child_count() > 0 else null
			if glow: glow.light_energy = 2.2 * clampf(left * 4.0, 0.2, 1.0) * (0.85 + 0.15 * sin(t * 23.0 + i))
		elif kind == Sim.IK_FROSTBLADE and it[D.I_STATE] == D.IS_HELD:
			var of: PackedInt32Array = state.fighters[it[D.I_OWNER]]
			var fyaw := FighterView.face_to_yaw(of[D.F_FACE])
			pos = fighter_views[it[D.I_OWNER]].position + Vector3(0, 1.1, 0) + Vector3(0.45, 0, -0.5 - (0.3 if of[D.F_STATE] == D.S_ATTACK else 0.0)).rotated(Vector3.UP, fyaw)
			node.rotation = Vector3(-PI / 2, fyaw, 0)
			node.rotation_order = EULER_ORDER_YXZ
		elif kind == Sim.IK_BOOMERANG and it[D.I_STATE] == D.IS_FLYING:
			node.rotation.y = t * 28.0   # whirling
			node.scale = Vector3.ONE * 1.3
		elif kind == Sim.IK_MINE and it[D.I_STATE] == D.IS_GROUND and it[D.I_USES] == Sim.MINE_ARMED:
			pos.y += 0.06   # lying flat; pulses once it's live
			if it[D.I_TIMER] == 0: node.scale = Vector3.ONE * (1.0 + 0.12 * maxf(0.0, sin(t * 9.0 + i)))
		elif kind == Sim.IK_HAMMER and it[D.I_STATE] == D.IS_GROUND:
			pos.y += 0.1 + 0.06 * sin(t * 3.0 + i)
			node.rotation.y = t * 1.2
		elif it[D.I_STATE] == D.IS_GROUND:
			pos.y += 0.45 + 0.08 * sin(t * 3.0 + i)
			node.rotation.y = t * 1.5
		elif it[D.I_STATE] == D.IS_HELD:
			var o: PackedInt32Array = state.fighters[it[D.I_OWNER]]
			var yaw := FighterView.face_to_yaw(o[D.F_FACE])
			var fb: Vector3 = fighter_views[it[D.I_OWNER]].position
			pos = fb + Vector3(0, 1.1, 0) + Vector3(0.45, 0, -0.5).rotated(Vector3.UP, yaw)
			node.rotation.y = yaw
			var using := o[D.F_STATE] == D.S_ATTACK and o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE
			match kind:
				Sim.IK_SHIELD:   # strapped to the forearm, held up in front
					pos = fb + Vector3(0, 1.05, 0) + Vector3(0.12, 0, -0.55 - (0.25 if using else 0.0)).rotated(Vector3.UP, yaw)
				Sim.IK_SPEAR:    # thrust forward while attacking
					pos = fb + Vector3(0, 1.15, 0) + Vector3(0.35, 0, -0.35 - (0.7 if using else 0.0)).rotated(Vector3.UP, yaw)
				Sim.IK_SHOTGUN:
					pos = fb + Vector3(0, 1.15, 0) + Vector3(0.3, 0, -0.45).rotated(Vector3.UP, yaw)
				Sim.IK_UMBRELLA:
					var canopy: Node3D = node.get_child(0).get_node_or_null("canopy") if node.get_child_count() > 0 else null
					var gliding := o[D.F_GROUNDED] == 0 and (o[D.F_PREVIN] & D.IN_JUMP) != 0 and o[D.F_VY] <= Sim.UMBRELLA_FALL
					if gliding:   # opened over the head
						pos = fb + Vector3(0, 1.35, 0)
						if canopy: canopy.scale = Vector3.ONE
					else:         # furled, carried at the side
						pos = fb + Vector3(0, 0.55, 0) + Vector3(0.42, 0, -0.25).rotated(Vector3.UP, yaw)
						node.rotation.x = -0.5 if not using else -1.4
						if canopy: canopy.scale = Vector3(0.18, 1.6, 0.18)
		elif it[D.I_KIND] == Sim.IK_EXPLOSION:
			var k := 1.0 - it[D.I_TIMER] / 24.0
			node.scale = Vector3.ONE * lerpf(0.4, 1.9, k)
		else:
			node.rotation = Vector3(t * 9.0, t * 7.0, 0)
		if GadgetView.has(kind): pos = GadgetView.pose(node, it, state, fighter_views, pos, t)
		node.position = pos
		_draw_item_icon_held(i, it, node, pos)
	GadgetView.tick(self)   # gadget effects: worn charms, hook ropes, drum shockwaves

## Frozen fighters are encased in a block of ice.
var buff_nodes: Array = []   # per seat: [skateboard under the feet, ball and chain at the ankle]

## Skateboard riders roll on a board; shackled fighters drag a ball and chain.
func _draw_buff_gear() -> void:
	while buff_nodes.size() < state.fighters.size():   # (the real item models when there are some: view/item_models.gd)
		var board := _worn_node(Sim.IK_SKATEBOARD)
		var chain := _worn_node(Sim.IK_SHACKLES)
		add_child(board); add_child(chain)
		buff_nodes.append([board, chain])
	for p in buff_nodes.size():
		var f: PackedInt32Array = state.fighters[p]
		var on: bool = f[D.F_ACTIVE] == 1 and p < fighter_views.size() and f[D.F_STATE] != D.S_KO
		var board: Node3D = buff_nodes[p][0]
		var chain: Node3D = buff_nodes[p][1]
		board.visible = on and f[D.F_BUFF] == 4
		chain.visible = on and f[D.F_BUFF] == 3
		if board.visible:
			var yaw := FighterView.face_to_yaw(f[D.F_FACE])
			if board.has_meta("model"): ItemModels.pose_worn(board, Sim.IK_SKATEBOARD, fighter_views[p].position, yaw)
			else:
				board.position = fighter_views[p].position + Vector3(0, -0.08, 0)
				board.rotation.y = yaw
				board.scale = Vector3.ONE * 1.25
		if chain.visible:
			var yaw2 := FighterView.face_to_yaw(f[D.F_FACE])
			if chain.has_meta("model"): ItemModels.pose_worn(chain, Sim.IK_SHACKLES, fighter_views[p].position, yaw2)
			else:
				chain.rotation.y = yaw2
				chain.position = fighter_views[p].position + Vector3(0.18, 0.12, 0.35).rotated(Vector3.UP, yaw2)

## What a rider stands on / a shackled fighter drags: the item's model, centred, or the old primitive one.
func _worn_node(kind: int) -> Node3D:
	if not ItemModels.has(kind): return _gear_node(kind)
	var n := ItemModels.make(kind)
	ItemModels.centre(n, true)
	n.set_meta("model", true)
	return n

func _draw_ice() -> void:
	while ice_nodes.size() < state.fighters.size():
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3.ONE
		mi.mesh = bm
		var m := _mat("iceblock", Color(0.65, 0.88, 1.0), 0.1, 0.05, Color(0.3, 0.6, 0.9), 0.5)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = 0.42
		m.rim_enabled = true; m.rim = 0.8
		mi.material_override = m
		add_child(mi)
		ice_nodes.append(mi)
	for p in ice_nodes.size():
		var node := ice_nodes[p]
		var f: PackedInt32Array = state.fighters[p]
		node.visible = f[D.F_ACTIVE] == 1 and f[D.F_FROZEN] > 0 and p < fighter_views.size()
		if not node.visible: continue
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		var sc: float = def["pc_scale_q12"] / 4096.0 if f[D.F_PC] > 0 else 1.0
		var h: float = def["hurt_height"] / 1000.0 * sc * 1.08
		var w: float = def["hurt_radius"] / 1000.0 * sc * 2.6
		# grows over the first few frames, cracks (wobbles) in the last few
		var grow := clampf((Sim.FREEZE_TICKS - f[D.F_FROZEN]) / 5.0, 0.3, 1.0)
		node.scale = Vector3(w, h * grow, w)
		node.position = fighter_views[p].position + Vector3(0, h * grow / 2.0, 0)
		node.rotation.y = fighter_views[p].rotation.y
		if f[D.F_FROZEN] < 15: node.position.x += sin(t * 70.0) * 0.03

## The three Clobberstones: chunky slate pebbles, each with its own glowing carved rune (a peak, a
## ring, a star) and a glowing band round its middle; teal, magenta and lime (StoneLook.color: COLOUR ASSIST swaps the
## colours and floats each free stone's symbol over it).
func _draw_stones() -> void:
	if stone_nodes.is_empty():
		for g in D.STONE_COUNT:
			var mi := MeshInstance3D.new()
			mi.add_child(StoneLook.build(g))
			add_child(mi)
			stone_nodes.append(mi)
			if AssistMarks.on():
				var mk := AssistMarks.sprite(AssistMarks.stone_tex(g), 40.0 * GameConfig.hud_k())
				mk.modulate = StoneLook.color(g).lerp(Color.WHITE, 0.45)
				mk.visible = false
				add_child(mk)
				stone_marks.append(mk)
	for g in D.STONE_COUNT:
		var st: PackedInt32Array = state.stones[g]
		var node := stone_nodes[g]
		if g < stone_marks.size(): stone_marks[g].visible = false
		match st[D.G_STATE]:
			D.GS_SPAWN_WAIT:
				node.visible = false
			D.GS_FREE:
				node.visible = true
				node.position = FighterView.sim_to_world(st[D.G_X], st[D.G_Y], st[D.G_Z]) + Vector3(0, 0.55 + 0.12 * sin(t * 4.0 + g), 0)
				node.rotation = Vector3(0.25 * sin(t * 1.7 + g), t * 1.8, 0.2 * sin(t * 2.3 + g))   # a lazy tumble
				node.scale = Vector3.ONE * 1.3
				if g < stone_marks.size():
					stone_marks[g].visible = not no_hud
					stone_marks[g].position = node.position + Vector3(0, 0.75, 0)
			D.GS_HELD:
				var owner := st[D.G_OWNER]
				var fv: Node3D = fighter_views[owner]
				var f: PackedInt32Array = state.fighters[owner]
				node.visible = f[D.F_PC] == 0
				var safe: bool = f[D.F_STONESAFE] > 0 and (f[D.F_STONESAFE] > 60 or int(t * 8.0) % 2 == 0)   # (blinks out its last second)
				var ang := t * (6.0 if safe else 3.0) + g * TAU / 3.0
				var h: float = FighterDB.defs[f[D.F_CHAR]]["hurt_height"] / 1000.0
				var rad := 0.45 if safe else 0.7   # held safe (crowded match, just picked up): a tight, fast, bigger orbit
				node.position = fv.position + Vector3(cos(ang) * rad, h + 0.5, sin(ang) * rad)
				node.scale = Vector3.ONE * (0.9 + 0.08 * sin(t * 12.0) if safe else 0.7)
	_draw_two_rings()

## One stone short of Clobber Mode: a bright ring pulses on the floor round that fighter, in the colour of the stone
## they still need, so everyone can see across the arena whom to knock them loose from (the HUD calls it out too).
func _draw_two_rings() -> void:
	if two_rings.is_empty():
		for p in state.fighters.size():
			var mi := MeshInstance3D.new()
			var tor := TorusMesh.new(); tor.inner_radius = 0.82; tor.outer_radius = 1.0; tor.rings = 40; tor.ring_segments = 8
			mi.mesh = tor
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.no_depth_test = false
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)
			two_rings.append(mi)
			var marks: Array = []
			if AssistMarks.on():
				for i in 3:
					var mk := AssistMarks.sprite(AssistMarks.stone_tex(0), 30.0 * GameConfig.hud_k())
					mk.visible = false
					add_child(mk)
					marks.append(mk)
			two_marks.append(marks)
	for p in two_rings.size():
		var ring := two_rings[p]
		ring.visible = false
		for mk in two_marks[p]: (mk as Sprite3D).visible = false
		if p >= state.fighters.size() or p >= fighter_views.size() or no_hud or state.round_over > 0: continue
		var f: PackedInt32Array = state.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_PC] > 0 or f[D.F_HP] <= 0: continue
		var miss := -1
		var n := 0
		for g in D.STONE_COUNT:
			if f[D.F_STONES] & (1 << g): n += 1
			else: miss = g
		if n != D.STONE_COUNT - 1: continue
		var k := 0.5 + 0.5 * sin(t * 8.0 + p)
		var fv: Node3D = fighter_views[p]
		ring.visible = true
		ring.position = fv.position + Vector3(0, 0.06, 0)
		var w := 1.0 + 0.18 * k
		ring.scale = Vector3(w, 0.1, w)
		(ring.material_override as StandardMaterial3D).albedo_color = Color(StoneLook.color(miss).lerp(Color.WHITE, 0.3 * k), 0.75 + 0.25 * k)
		var marks: Array = two_marks[p]
		for i in marks.size():   # COLOUR ASSIST: the stone they still need, three times round the ring, turning slowly
			var mk: Sprite3D = marks[i]
			var a := t * 1.2 + i * TAU / 3.0
			mk.texture = AssistMarks.stone_tex(miss)
			mk.modulate = StoneLook.color(miss).lerp(Color.WHITE, 0.45)
			mk.position = ring.position + Vector3(cos(a) * w * 0.95, 0.25, sin(a) * w * 0.95)
			mk.visible = true

func _draw_hitboxes() -> void:
	for n in hit_debug: n.visible = false
	if not show_hitboxes: return
	var k := 0
	for p in state.fighters.size():
		var f: PackedInt32Array = state.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		# hurt capsule
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		k = _debug_sphere(k, FighterView.sim_to_world(f[D.F_X], f[D.F_Y] + def["hurt_height"] / 2, f[D.F_Z]), def["hurt_radius"] / 1000.0, Color(0.2, 0.6, 1.0, 0.25))
		if f[D.F_STATE] != D.S_ATTACK: continue
		var m := Sim._move_def(f)
		var fr := f[D.F_SFRAME]
		if fr < m["startup"] or fr >= m["startup"] + m["active"]: continue
		var hit: Dictionary = m["hit"]
		var sc := Sim._scale_q(f)
		var hx: int = f[D.F_X] + ((hit["fwd"] * sc >> 12) * FX.sin_q(f[D.F_FACE]) >> 12)
		var hz: int = f[D.F_Z] + ((hit["fwd"] * sc >> 12) * FX.cos_q(f[D.F_FACE]) >> 12)
		var hy: int = f[D.F_Y] + (hit["up"] * sc >> 12)
		k = _debug_sphere(k, FighterView.sim_to_world(hx, hy, hz), (hit["r"] * sc >> 12) / 1000.0, Color(1, 0.1, 0.1, 0.4))

func _debug_sphere(k: int, pos: Vector3, r: float, c: Color) -> int:
	while hit_debug.size() <= k:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 1.0; s.height = 2.0
		mi.mesh = s
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		add_child(mi)
		hit_debug.append(mi)
	var n := hit_debug[k]
	n.visible = true
	n.position = pos
	n.scale = Vector3.ONE * r
	(n.material_override as StandardMaterial3D).albedo_color = c
	return k + 1

# ---------------------------------------------------------------- camera
const WIN_CAM_SIDE := 2.5   # metres the victory camera aims to the winner's left, so they stand right of the panels

func _update_camera(delta: float) -> void:
	if photo != null: return   # (photo mode drives the camera)
	if rp_dir != null and rp_dir.drive_camera(delta): return   # instant replay / Theater cameras (view/replay_director.gd)
	var pts: Array[Vector3] = []
	for p in fighter_views.size():
		var f: PackedInt32Array = state.fighters[p]
		if f[D.F_ACTIVE] == 1 and f[D.F_STATE] != D.S_KO: pts.append(fighter_views[p].position)
		elif f[D.F_ACTIVE] == 1 and f[D.F_GHOST] > 0 and slots[p]["kind"] == "human":   # a player's ghost stays in view: its spot below, and ~4 m up on screen
			var gp: Vector3 = fighter_views[p].position
			var gy := Sim.input_yaw * TAU / 4096.0
			pts.append(Vector3(gp.x, 0.0, gp.z)); pts.append(Vector3(gp.x, 0.0, gp.z) + Vector3(sin(gy), 0, -cos(gy)) * 3.5)
	if pts.is_empty(): pts.append(Vector3.ZERO)
	var live_pts: Array[Vector3] = pts.duplicate()   # (where they are now: _fit_above_hud measures these)
	if state.party == Sim.PARTY_HILL and Sim.party_on(state) and state.round_over == 0:   # King of the Hill: the ring stays in shot
		var hl := Sim.hill_at(state)
		if int(hl[1]) != Stage.NO_FLOOR: pts.append(FighterView.sim_to_world(int(hl[0]), int(hl[1]), int(hl[2])))
	var mn := pts[0]
	var mx := pts[0]
	for q in pts:
		mn = mn.min(q)
		mx = mx.max(q)
	var center := (mn + mx) * 0.5
	center.y = clampf((mn.y + mx.y) * 0.5 + 0.8, 0.8, 6.5)   # follow fighters up onto platforms / while skydiving
	# look ahead: a fighter still flying upward is framed at the top of its arc (vy^2 / 2g, read from the sim; view
	# only), so the camera starts easing back / up while they rise instead of after their head has left the screen
	# (cam_probe: nearly every off-screen frame was a launched fighter past the top)
	var frame_pts: Array[Vector3] = pts.duplicate()
	for p in fighter_views.size():
		var f: PackedInt32Array = state.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_STATE] == D.S_KO or f[D.F_GHOST] > 0 or f[D.F_VY] <= 0 or f[D.F_GROUNDED] != 0: continue
		var g: float = maxf(float(FighterDB.defs[f[D.F_CHAR]].get("gravity", 12)), 1.0)
		var rise := minf(float(f[D.F_VY]) * float(f[D.F_VY]) / (2.0 * g) / 1000.0, CAM_APEX_MAX)
		if rise > 0.3: frame_pts.append(fighter_views[p].position + Vector3(0, rise * CAM_APEX_W, 0))
	pts = frame_pts   # (mn stays: an arc's top is never below its fighter)
	# like the original: the view is turned ~38 deg round the arena (Sim.input_yaw, the stick turns with it),
	# pitched ~44 deg so the horizon shows, and kept close, pulling back only as far as the spread needs
	var yaw := Sim.input_yaw * TAU / 4096.0
	var right := Vector3(cos(yaw), 0, sin(yaw))     # screen right on the ground
	var ahead := Vector3(sin(yaw), 0, -cos(yaw))    # screen up on the ground
	var r0 := INF; var r1 := -INF; var a0 := INF; var a1 := -INF
	var g0 := INF; var g1 := -INF
	for q in pts:
		r0 = minf(r0, q.dot(right)); r1 = maxf(r1, q.dot(right))
		g0 = minf(g0, q.dot(ahead)); g1 = maxf(g1, q.dot(ahead))
		# height reads as "up the screen" too: a fighter launched 4 m up sits where one 3 m further ahead would
		# (4-player probe: 8-11% of fight frames had someone's head off the top, nearly all of them airborne)
		var up := maxf(q.y - mn.y, 0.0) * CAM_HEIGHT_W
		a0 = minf(a0, q.dot(ahead) + up); a1 = maxf(a1, q.dot(ahead) + up)
	center += ahead * ((a0 + a1) - (g0 + g1)) * CAM_AIM_UP   # (aim up at the airborne ones, a little: the rest stay above the panels)
	var spread := maxf(r1 - r0, (a1 - a0) * 1.45)   # (a little taller: the player panels cover the bottom tenth)
	# kept close so fighters read (~CAM_MAX_DIST); past that only cam_out (someone near a screen edge) and the HUD fix
	# may pull it back further, never beyond CAM_HARD_MAX
	var want_dist := clampf(CAM_BASE + spread * CAM_SPREAD, CAM_MIN_DIST, CAM_MAX_DIST + cam_out)
	want_dist = minf(want_dist + cam_fix * 0.8, CAM_HARD_MAX)
	# keep everyone above the player panels: aim a little nearer the camera than the middle of the fight
	# (things move up the screen), plus cam_fix, which grows while anyone's feet are still down behind the panels
	center -= ahead * (cam_dist * 0.06 + cam_fix - cam_tilt)   # (cam_tilt: someone above the top with room below: aim up)
	# victory: close in on the winner and swing slowly round them
	if state.round_over > 30 and state.winner >= 0 and state.winner < fighter_views.size():
		want_dist = 5.2
		yaw += (state.round_over - 30) * 0.004
		right = Vector3(cos(yaw), 0, sin(yaw))
		ahead = Vector3(sin(yaw), 0, -cos(yaw))
		# the winner stands in the right-hand third of the screen: the WINS! call and the results table have the
		# middle, the winner's picture the left. They turn to this camera to cheer (ModelFighterView.cheer_yaw).
		center = fighter_views[state.winner].position + Vector3(0, 1.0, 0) - right * WIN_CAM_SIDE
		ModelFighterView.cheer_yaw = PI - yaw
	if cam_dist_debug > 0.0:
		want_dist = cam_dist_debug
		center = Vector3(0, 1.0, 0)
	# quicker while someone is past an edge (cam_hurry), and pulling back quicker than closing in
	var hurry := cam_hurry if cam_dist_debug <= 0.0 else 0.0
	cam_target = cam_target.lerp(center, 1.0 - exp(-delta * (4.0 + CAM_HURRY_AIM * hurry)))
	cam_dist = lerpf(cam_dist, want_dist, 1.0 - exp(-delta * ((CAM_BACK_RATE + CAM_HURRY_DIST * hurry) if want_dist > cam_dist else 3.0)))
	var dir := (Vector3(0, 0.70, 0) - ahead * 0.72).normalized()
	camera.position = cam_target + dir * cam_dist
	camera.look_at(cam_target)
	_fit_above_hud(live_pts)
	if stage_node != null and stage_node.has_method("shake") and GameConfig.shake_k() > 0.0:
		var sh: float = stage_node.shake(state) * GameConfig.shake_k()
		if sh > 0.0:
			camera.position += Vector3(sin(t * 47.0), sin(t * 61.0), cos(t * 53.0)) * sh
	if fx != null:
		var so: Vector3 = fx.shake_offset(delta)
		camera.position += so * GameConfig.shake_k()
	if stage_node != null: stage_node.update_occlusion(camera.position, cam_target, delta)

## Fight camera framing: distance = CAM_BASE + spread * CAM_SPREAD, held between CAM_MIN_DIST and CAM_MAX_DIST.
## If someone still ends up near a screen edge at that distance, cam_out lets it ease back further, up to
## CAM_HARD_MAX (losing a fighter off screen is worse than smaller fighters).
const CAM_BASE := 4.0
const CAM_SPREAD := 0.7
const CAM_MIN_DIST := 7.5
const CAM_MAX_DIST := 16.0
const CAM_HARD_MAX := 18.0
static var CAM_HEIGHT_W := 0.75   # how much a fighter's height above the lowest one counts as screen spread (see _update_camera)
static var CAM_AIM_UP := 0.25   # how far the aim follows that height (0.5 = all the way; more pushed grounded feet under the panels)
## Bottom player panels, px at 1080p (feet are kept above them, plus a small gap), and the side/top margins
## (fraction of the screen) a fighter must stay inside before cam_out starts pulling back.
const CAM_APEX_MAX := 6.0   # look-ahead: at most this far above a rising fighter (m)
const CAM_APEX_W := 1.2     # how much of the predicted rise is framed (a little over: the head sits above the feet)
const CAM_TILT_MAX := 5.0   # most the aim moves up the screen (m along the ground) for someone over the top
const CAM_TILT_RATE := 120.0   # tilt speed per unit of overshoot (screen fraction) per second
const CAM_TILT_ROOM := 0.06    # tilt only while the lowest feet are at least this far (screen fraction) above the panels
const CAM_OUT_RATE := 20.0     # cam_out growth per unit of overshoot per second
## Smoothing (per-second rates for exp easing): the aim follows at 4, the distance at 3; pulling back uses
## CAM_BACK_RATE; while anyone is past an edge (cam_hurry 1, easing to 0 over half a second) both get + CAM_HURRY_*.
const CAM_BACK_RATE := 5.0
const CAM_HURRY_AIM := 8.0
const CAM_HURRY_DIST := 8.0
var cam_hurry := 0.0
const HUD_PANEL_PX := 110.0
const CAM_EDGE_X := 0.04
const CAM_EDGE_TOP := 0.06
var cam_out := 0.0

## Where are the fighters on screen? If anyone's feet are down where the player panels are, raise cam_fix (next
## frame the view aims nearer the camera and pulls back a little); let it ease off when there's room. Anyone past
## the side or top margins raises cam_out (allowed distance beyond CAM_MAX_DIST); it eases off once all are inside.
var cam_fix := 0.0
var cam_tilt := 0.0   # aims the view up the screen while someone's head is over the top and the feet have room below
func _fit_above_hud(pts: Array[Vector3]) -> void:
	if state == null or state.round_over > 30 or cam_dist_debug > 0.0:
		cam_fix = lerpf(cam_fix, 0.0, 0.1)
		cam_out = lerpf(cam_out, 0.0, 0.1)
		cam_tilt = lerpf(cam_tilt, 0.0, 0.1)
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var vh: float = vp_size.y
	var vw: float = vp_size.x
	var low := 0.0
	var high := vh
	var out := -1.0   # worst overshoot past the side/top margins, as a fraction of the screen (negative: inside)
	for q in pts:
		if camera.is_position_behind(q):
			out = maxf(out, 0.1)
			continue
		var foot: Vector2 = camera.unproject_position(q)
		var head: Vector2 = camera.unproject_position(q + Vector3(0, 1.9, 0))
		low = maxf(low, foot.y)
		high = minf(high, head.y)
		out = maxf(out, (vw * CAM_EDGE_X - minf(foot.x, head.x)) / vw)
		out = maxf(out, (maxf(foot.x, head.x) - vw * (1.0 - CAM_EDGE_X)) / vw)
		out = maxf(out, (vh * CAM_EDGE_TOP - head.y) / vh)
	var dt := get_process_delta_time()
	cam_hurry = 1.0 if out > 0.0 else maxf(cam_hurry - 2.0 * dt, 0.0)
	if out > 0.0: cam_out = minf(cam_out + (0.8 + out * CAM_OUT_RATE) * dt, CAM_HARD_MAX - CAM_MAX_DIST)
	elif out < -0.05: cam_out = maxf(cam_out - 0.5 * dt, 0.0)
	# tilt up: a head over the top margin while the lowest feet still have room above the panels moves the aim up
	# the screen (quicker than pulling back, and it keeps fighters big); it eases back down once everyone's in
	var foot_px := vh * (1.0 - (HUD_PANEL_PX * GameConfig.hud_k() + 30.0) / 1080.0)
	var over_top := (vh * CAM_EDGE_TOP - high) / vh
	var room := (foot_px - low) / vh
	if over_top > 0.0 and room > CAM_TILT_ROOM: cam_tilt = minf(cam_tilt + minf(over_top, room) * CAM_TILT_RATE * dt, CAM_TILT_MAX)
	elif room < 0.0 or over_top < -0.04: cam_tilt = maxf(cam_tilt - (1.5 + maxf(-room, 0.0) * 30.0) * dt, 0.0)
	if hud == null or not hud.visible:
		cam_fix = lerpf(cam_fix, 0.0, 0.1)
		return
	var foot_line := 1.0 - (HUD_PANEL_PX * GameConfig.hud_k() + 30.0) / 1080.0   # (~0.87: just above the panels; HUD SIZE: higher)
	var want := cam_fix
	if low > vh * foot_line: want += (low - vh * foot_line) / vh * 6.0
	elif low < vh * (foot_line - 0.08) and high > vh * 0.14: want -= 0.03
	cam_fix = clampf(lerpf(cam_fix, want, 0.2), 0.0, 5.0)

func _exit_tree() -> void:
	_run_summary()
	Engine.time_scale = 1.0   # (never leave the game in slow motion)
	if get_tree() != null: get_tree().paused = false   # (nor paused: the menu has no way to unpause it)
	GameConfig.set_paused(false)
