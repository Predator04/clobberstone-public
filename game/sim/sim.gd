## Deterministic fight simulation. step() advances one 60 Hz tick.
## Pure function of (state, inputs): no floats, no Time, no randomness outside s.rng.
class_name Sim

# ---- Arena (millimetres) ----
const ARENA_HALF := 9000   # dock size; the current phase's size comes from Stage.half(s)
const POLES: Array = [[-4500, -4500], [4500, -4500], [-4500, 4500], [4500, 4500]]  # dock poles (see Stage)
const DROP_TICKS := 14

const STEP_UP := 80        # ledges this low are stepped onto (and a rising lift picks you up)
const FLOOR_SNAP := 40     # stay stuck to a floor that sinks this much in a tick (descending lift)
const POLE_R := 420
# Pole swing: jump into a pole to grab it and swing around; Jump lets go (steer with the stick),
# Punch/Kick lets go into a flying kick. Your legs hit anyone you sweep through.
const POLE_GRAB_SLACK := 260     # extra reach beyond touching the pole
const POLE_ORBIT := 320          # how far out from the pole you swing
const POLE_SPIN := 110           # angle per tick at the start (speeds up)
const POLE_MAX := 80             # longest swing before you drop off
const POLE_COOLDOWN := 30
const POLE_MIN_Y := 150
const POLE_MAX_Y := 4500
const POLE_HIT_DMG := 45
const POLE_HIT_R := 520
const POLE_SWING_Y := 450        # you slide down to this height so your legs sweep body height
const POLE_SLIDE := 70           # mm per tick while sliding down

# ---- Global tuning ----
const BUFFER_TICKS := 8
const COMBO_TICKS := 3      # presses this close together count as one combination
const BUTTONS := D.IN_ATTACK | D.IN_DISCARD | D.IN_JUMP | D.IN_ACTION
const THROW_AIM_R := 9000    # Attack throws a held object at an opponent within this range
const CATCH_R := 1300        # Action catches a thrown object this close
const PC_MELEE_R := 1800
const HANG_SPEED := 28        # hand over hand along a walkway's underside (mm/tick)
const HANG_MAX := 360         # you let go after this long
const HANG_REACH := 1500      # Action grabs a walkway's underside when your raised hands are this close to it
const HELP_TICKS := 420      # team play: how long a fallen fighter calls for HELP (7 s)
const HELP_R := 1400          # a partner this close can rescue them with Action
const HELP_GIVE_MIN := 60     # the rescuer needs more life than this to share    # Power Changed: Attack with a foe this close is a strike, otherwise the Power Drive
const JUMPSQUAT := 3
const LAND_TICKS := 4
const DOWN_TICKS := 34
const GETUP_TICKS := 14
const GETUP_INVULN := 30
## Mash to get up sooner: every tick with a fresh button press while down (S_DOWN) cuts MASH_STEP ticks off
## the time on the floor, up to MASH_CAP (40% of DOWN_TICKS: 34 -> 21 ticks after 7 presses). F_MASH counts it.
const MASH_STEP := 2
const MASH_CAP := DOWN_TICKS * 2 / 5
## Wake-up roll: holding a direction as you get up rolls you ~1.5 m that way over the getup (still covered by
## GETUP_INVULN) instead of standing up in place. F_ROLL is 1 for the length of the roll.
const ROLL_SPEED := 107          # mm per tick over GETUP_TICKS ticks: 14 x 107 = ~1.5 m
## Clobber Mode (Power Change) counterplay: every knockdown or launch taken while transformed drains
## PC_KNOCK_DRAIN ticks of the gauge (1.5 s of the 15), and once the gauge is under PC_THROWABLE (a third)
## the fighter can be grabbed and thrown again.
const PC_KNOCK_DRAIN := 90
const PC_THROWABLE := 300        # POW_MAX / 3
## Stun-lock breaker: the CHAIN_MAX-th light hit taken back to back (while reeling, or within CHAIN_GAP ticks of
## the last) knocks the victim down instead, and getting up gives GETUP_INVULN. A three-hit combo (which ends in a
## knockdown anyway) is untouched; a stream of jabs, kicks or shots can't hold someone forever. Multi-hit specials
## and fusions don't count, so their full hit strings still land.
const CHAIN_MAX := 4
const CHAIN_GAP := 20
## Air-juggle cap: a flying (S_LAUNCHED) fighter can be knocked back up at most JUGGLE_MAX times; after
## that blows, shots and blasts pass through them until they land (F_JUGGLE counts, reset on landing).
const JUGGLE_MAX := 2
const GRAB_HOLD_MAX := 45
const GRAB_PENDING := -2         # F_GRAB from a grab's catch frame until _resolve_grabs, later in the same step
const GRAB_CLASH_PUSH := 90      # two fighters grabbing each other on the same tick bounce apart this fast
# _apply_hit / _damage: the attacker as it was when the blow was struck (it may be hit itself in the
# same tick, a trade, before its own blow is applied)
const SWING_ATTACK := 1          # was in S_ATTACK: the blow freezes the attacker in hitstop too
const SWING_SPECIAL := 2         # was doing one of its own specials (doesn't count for the stun-lock breaker)
const SWING_FROST := 4           # was swinging the Frost Blade
const RUN_DASH_TICKS := 14       # run this long before P/K become dash attacks
const AUTO_AIM_RANGE := 3200
const PC_INTRO := 45
const POW_MAX := 900             # Power Change lasts up to 15 s
const PC_DAMAGE_Q := 6144        # x1.5 for normal moves while Power Changed
const STONE_PICK_R := 750
const STONE_RESPAWN := 300
const ITEM_RESPAWN := 300       # a new chest or item every 5 s (while there is room)
const MAX_GROUND_ITEMS := 5
const ITEM_PICK_R := 950
const HITSTOP_BASE := 4
const ROUND_END_HOLD := 240      # ticks the winner banner shows before the next round
## Time limit, then Sudden Death (as in the original): everyone left drops to 1 life while meteors
## rain down; if more than one fighter is still standing when it runs out, nobody wins.
const FIGHT_TICKS := 180 * 60
const SUDDEN_TICKS := 10 * 60
const METEOR_EVERY := 14
const VENT_DMG := 40
const FLOOD_DMG := 30
const AIR_JUMP_Q := 3480         # a second jump is 85% as strong as the first
const WALL_KICK_Q := 5734        # springing off a wall: 1.4x run speed away from it
const WALL_JUMP_Q := 3072        # ...and 75% of a normal jump upward

# ---- Item kinds ----
enum { IK_NONE, IK_CRATE, IK_BOMB, IK_SWORD, IK_PISTOL, IK_BULLET, IK_FOOD, IK_EXPLOSION, IK_BARREL, IK_BIGCRATE,
	IK_CHEST, IK_HAMMER, IK_LAUNCHER, IK_ROCKET, IK_SHOTGUN, IK_SPEAR, IK_UMBRELLA, IK_SHIELD, IK_BOLT, IK_FROSTBLADE, IK_FIREBOTTLE, IK_FIRE, IK_CANNON, IK_MINE, IK_BOOMERANG, IK_WINDCHARM, IK_FURYCHARM,
	IK_TANK, IK_SHACKLES, IK_SKATEBOARD,
	IK_GUSTFAN, IK_GUST, IK_GRAPPLE, IK_HOOK, IK_PIE, IK_SPRINGBOOTS, IK_MAGNET, IK_DRUM, IK_ROCKETHAMMER, IK_CYCLONEBOMB, IK_STORMBLADE }
const PROP_MARK := -7            # I_USES value for objects placed by the stage (drawn standing, not bobbing)
const HEAVY_CARRY_Q12 := 2253    # x0.55 run speed while carrying something heavy
## Per-kind throw and hit numbers: [throw speed, throw lift, hit radius, damage, hitstun, kb fwd, kb up, flags]
const THROWN := {
	IK_CRATE:    [260, 70, 300, 80, 24, 120, 180, D.HF_KNOCKDOWN | D.HF_DROP_STONE],
	IK_BARREL:   [240, 60, 340, 70, 22, 140, 140, D.HF_KNOCKDOWN | D.HF_DROP_STONE],
	IK_BIGCRATE: [170, 50, 520, 120, 32, 170, 240, D.HF_LAUNCH | D.HF_DROP_STONE],
	IK_CHEST:    [250, 70, 320, 70, 22, 120, 170, D.HF_KNOCKDOWN | D.HF_DROP_STONE],
	IK_HAMMER:   [230, 60, 360, 90, 26, 150, 170, D.HF_KNOCKDOWN | D.HF_DROP_STONE],
	IK_FIREBOTTLE: [250, 80, 300, 30, 18, 60, 120, D.HF_KNOCKDOWN],
	IK_MINE:     [190, 60, 280, 30, 18, 60, 100, D.HF_KNOCKDOWN],
	IK_PIE:      [280, 55, 340, 15, 50, 30, 0, 0],
	IK_CYCLONEBOMB: [240, 75, 300, 0, 0, 0, 0, 0],
}
## Land mine: toss it and it lies where it lands; after MINE_ARM ticks it's live (I_USES =
## MINE_ARMED, I_TIMER counts down the arming, I_HP counts its life) and the first foe to step near
## it sets it off. Its owner can walk over it; it can't be picked up once armed; it fizzles out after
## MINE_LIFE. Thrown straight into someone it goes off on contact.
## Boomerang: Punch throws it; it flies out (decelerating) for BOOM_OUT ticks, then homes back to
## its thrower, hitting each foe once each way, and is caught (or dropped if the thrower's hands are
## full). BOOM_USES throws. While thrown, I_HP holds BOOM_FLAG | the hit mask, I_TIMER the ticks.
## Charms: picked up (Action) like food, used at once. Wind Charm: run ×1.3; Fury Charm: your hits
## do ×1.3 damage. CHARM_TICKS each; a new charm replaces the old.
const CHARM_TICKS := 720
const WIND_Q := 5325      # x1.3
## Skateboard (pick-up, like the charms: F_BUFF 4): you roll along faster for SKATE_TICKS.
const SKATE_Q := 5734      # x1.4
const SKATE_TICKS := 900
## Shackles (thrown): a foe they hit is weighed down (F_BUFF 3): jumps only SHACKLE_JUMP_Q as high.
const SHACKLE_JUMP_Q := 2458   # x0.6
const SHACKLE_TICKS := 600
const SHACKLE_DMG := 25
## ---- Gadgets (items-and-economy pass) ----
## Gust Fan (held): Attack waves it and a gust (IK_GUST, I_HP = mask of fighters hit) rolls forward GUST_LIFE ticks,
## shoving each foe it passes once (GUST_DMG, a long slide back) and dragging loose items and free stones along.
const FAN_USES := 8
const GUST_SPEED := 200
const GUST_LIFE := 22
const GUST_R := 750
const GUST_DMG := 8
const GUST_KB := 230
const GUST_PUSH := 95
## Grapple Hook (held): Attack fires the hook (IK_HOOK). A foe it catches takes HOOK_DMG and is reeled in to arm's
## length at HOOK_REEL mm per tick (stunned the whole way; I_HP = target + 1 while reeling, I_TIMER the ticks).
const HOOK_USES := 4
const HOOK_SPEED := 380
const HOOK_LIFE := 26
const HOOK_R := 320
const HOOK_DMG := 20
const HOOK_STUN := 24
const HOOK_REEL := 260
const HOOK_REEL_MAX := 50
## Cream Pie (thrown): a splat staggers the foe (THROWN: PIE_STUN) and creams their face (F_BUFF 7 for PIE_TICKS):
## no lock-on (auto-aim and aimed throws) and PIE_SLOW_Q run speed till it wipes off. It splats on the floor too.
const PIE_TICKS := 300
const PIE_SLOW_Q := 3277          # x0.8
## Spring Boots (picked up like a charm: F_BUFF 5): jumps SPRING_Q as high for SPRING_TICKS.
const SPRING_Q := 5120            # x1.25 (jumps ~1.56x as high)
const SPRING_TICKS := 720
## Magnet (picked up like a charm: F_BUFF 6, shop only): for MAGNET_TICKS, free stones and loose items within
## MAGNET_R drift toward you MAGNET_PULL mm per tick.
const MAGNET_TICKS := 600
const MAGNET_R := 6000
const MAGNET_PULL := 55
## Thunder Drum (held, shop only): Attack beats it: every foe on their feet within DRUM_R is stunned (DRUM_STUN) and
## takes DRUM_DMG. DRUM_USES beats.
const DRUM_USES := 3
const DRUM_R := 2800
const DRUM_DMG := 35
const DRUM_STUN := 45
## Rocket Hammer (held, mixed: Hammer + Rockets): Attack is an armoured, rocket-driven charging swing ("rhammer").
const RHAMMER_USES := 4
## Cyclone Bomb (thrown, mixed: Bomb + Gust Fan): lit when picked up like a bomb. Where it bursts (thrown into
## something, on the floor, or the fuse running out) it whirls for CYCLONE_TICKS (I_USES = CYCLONE_MARK), dragging
## foes within CYCLONE_R toward the middle, then blows up (CYCLONE_DMG). Its thrower isn't dragged.
const CYCLONE_MARK := 11
const CYCLONE_TICKS := 45
const CYCLONE_R := 4000
const CYCLONE_PULL := 70
const CYCLONE_DMG := 130
## Storm Blade (held, mixed: Sword + Thunder Drum): the sword's moves; every slash that lands adds STORM_STUN
## hitstun, and the third slash throws STORM_BOLTS lightning bolts ahead. STORM_USES swings.
const STORM_USES := 18
const STORM_STUN := 8
const STORM_BOLTS := 3
const SWING_STORM := 8            # SWING_* flag: was swinging the Storm Blade
## Drivable mini tank (a stage object, like the cannons): Action next to it climbs in, the stick turns
## and drives it, Attack fires a shell, Action / Drop climbs out. Hits on the driver dent the tank
## instead (TANK_HP dents, heavy blows count double) until it blows up. Running into foes knocks them flat.
const TANK_HP := 10
const TANK_SPEED := 72
const TANK_TURN := 52
const TANK_COOL := 55
const TANK_SHOT_DMG := 70
const TANK_RAM_DMG := 45
const TANK_R := 760
const TANK_H := 950
const TANK_SHOT := 6       # I_USES on a rocket fired from a tank
const FURY_Q := 5325
const BOOM_USES := 5
const BOOM_OUT := 30
const BOOM_SPEED := 300
const BOOM_BACK := 240
const BOOM_DMG := 55
const BOOM_R := 380
const BOOM_FLAG := 1 << 10
const BOOM_MAX := 160
const MINE_ARMED := 4
const MINE_ARM := 45
const MINE_LIFE := 1500
const MINE_TRIGGER_R := 650
const MINE_DMG := 120
## Treasure chests pop out of the deck hatches (Stage layout "hatches") and burst open when hit,
## thrown or caught in a blast, throwing out one item. Weighted contents: [kind, weight].
const CHEST_CONTENTS := [[IK_HAMMER, 3], [IK_LAUNCHER, 2], [IK_SWORD, 2], [IK_PISTOL, 2], [IK_BOMB, 2], [IK_FOOD, 2],
	[IK_SHOTGUN, 2], [IK_SPEAR, 2], [IK_UMBRELLA, 1], [IK_SHIELD, 2], [IK_FROSTBLADE, 2], [IK_FIREBOTTLE, 2], [IK_MINE, 2], [IK_BOOMERANG, 2], [IK_WINDCHARM, 1], [IK_FURYCHARM, 1], [IK_SHACKLES, 2], [IK_SKATEBOARD, 1],
	[IK_GUSTFAN, 2], [IK_GRAPPLE, 2], [IK_PIE, 2], [IK_SPRINGBOOTS, 1], [IK_MAGNET, 1], [IK_DRUM, 1], [IK_ROCKETHAMMER, 1], [IK_CYCLONEBOMB, 1], [IK_STORMBLADE, 1]]
## Item switch groups (bit order): which chest contents and sky drops may appear. Crates, barrels
## and the stage's own objects always do; chests still appear while anything they hold is allowed.
const ITEM_GROUPS := [
	["Blades", [IK_SWORD, IK_HAMMER, IK_SPEAR, IK_FROSTBLADE, IK_BOOMERANG, IK_ROCKETHAMMER, IK_STORMBLADE]],
	["Guns", [IK_PISTOL, IK_SHOTGUN, IK_LAUNCHER, IK_GRAPPLE]],
	["Throwables", [IK_BOMB, IK_FIREBOTTLE, IK_MINE, IK_SHACKLES, IK_PIE, IK_CYCLONEBOMB]],
	["Gear", [IK_UMBRELLA, IK_SHIELD, IK_GUSTFAN, IK_DRUM]],
	["Food", [IK_FOOD]],
	["Charms", [IK_WINDCHARM, IK_FURYCHARM, IK_SKATEBOARD, IK_SPRINGBOOTS, IK_MAGNET]],
]
const ITEM_MASK_ALL := 63
## Shop-only and mixed items: they never appear until the player buys them in the Relic Shop
## or mixes them in the workshop (Progress.unlocked_item_mask()); then they join the pool in every mode. Bit i of
## SimState.extra_items = GATED_ITEMS[i] (same order as Progress.GATED_ITEMS). Set with set_extra_items; online the
## host's mask goes with the rules.
const GATED_ITEMS := [IK_MAGNET, IK_DRUM, IK_ROCKETHAMMER, IK_CYCLONEBOMB, IK_STORMBLADE]
const EXTRA_ITEMS_ALL := 31
## The Relic Album (and every name the progression code uses for an item kind): [kind, name, title, tip].
## Shots, blasts and flames aren't listed: they aren't things you find.
const ALBUM := [
	[IK_CRATE, "crate", "Crate", "Lift it, throw it, stand on it. Breaks in two hits."],
	[IK_BARREL, "barrel", "Barrel", "Rolls a little further than a crate when thrown."],
	[IK_BIGCRATE, "big_crate", "Big Crate", "Only the heavy set can lift it. Launches whoever it lands on."],
	[IK_CHEST, "chest", "Treasure Chest", "Pops out of the deck hatches. Hit or throw it to burst it open."],
	[IK_FOOD, "food", "Food", "Eat it on the spot for 200 life."],
	[IK_BOMB, "bomb", "Bomb", "Lit the moment you pick it up. Throw it before it goes off."],
	[IK_SWORD, "sword", "Sword", "Three-slash chain; the last one knocks down."],
	[IK_PISTOL, "pistol", "Pistol", "Six quick shots."],
	[IK_HAMMER, "hammer", "Hammer", "Slow, armoured, sends people flying."],
	[IK_LAUNCHER, "launcher", "Rocket Launcher", "Three rockets that blow up on contact."],
	[IK_SHOTGUN, "shotgun", "Shotgun", "Three pellets in a fan, short range."],
	[IK_SPEAR, "spear", "Spear", "The longest reach of any weapon."],
	[IK_UMBRELLA, "umbrella", "Umbrella", "Hold Jump in the air to float down."],
	[IK_SHIELD, "shield", "Shield", "Blocks blows from the front until it breaks."],
	[IK_FROSTBLADE, "frost_blade", "Frost Blade", "Light slashes freeze the target solid."],
	[IK_FIREBOTTLE, "fire_bottle", "Fire Bottle", "Smashes into a patch of flames."],
	[IK_MINE, "mine", "Land Mine", "Toss it down; the first foe to step near sets it off."],
	[IK_BOOMERANG, "boomerang", "Boomerang", "Hits on the way out and on the way back."],
	[IK_SHACKLES, "shackles", "Shackles", "A foe they hit can hardly jump."],
	[IK_WINDCHARM, "wind_charm", "Wind Charm", "Run 30% faster for a while."],
	[IK_FURYCHARM, "fury_charm", "Fury Charm", "Your hits do 30% more for a while."],
	[IK_SKATEBOARD, "skateboard", "Skateboard", "Roll around 40% faster."],
	[IK_CANNON, "cannon", "Deck Cannon", "Bolted to some stages. Man it with Action."],
	[IK_TANK, "tank", "Mini Tank", "Climb in, drive over people, fire shells."],
	[IK_GUSTFAN, "gust_fan", "Gust Fan", "Waves a gust that blows foes, items and stones away."],
	[IK_GRAPPLE, "grapple", "Grapple Hook", "Fires a hook that reels a foe right up to you."],
	[IK_PIE, "cream_pie", "Cream Pie", "Splat! Staggers the foe and creams their eyes: no lock-on, slower feet."],
	[IK_SPRINGBOOTS, "spring_boots", "Spring Boots", "Jump almost half as high again for a while."],
	[IK_MAGNET, "magnet", "Magnet", "Pulls loose stones and items toward you. Shop only."],
	[IK_DRUM, "thunder_drum", "Thunder Drum", "Beat it to stun everyone around you. Shop only."],
	[IK_ROCKETHAMMER, "rocket_hammer", "Rocket Hammer", "A rocket-driven charging swing. Mix: Hammer + Rockets."],
	[IK_CYCLONEBOMB, "cyclone_bomb", "Cyclone Bomb", "A whirlwind drags everyone in, then it blows. Mix: Bomb + Gust Fan."],
	[IK_STORMBLADE, "storm_blade", "Storm Blade", "Every slash zaps; the third throws lightning. Mix: Sword + Thunder Drum."],
]

## Name of an item kind (ALBUM), "" for a kind that isn't listed.
static func item_name(kind: int) -> String:
	for e in ALBUM:
		if e[0] == kind: return e[1]
	return ""

## Item kind for a name (ALBUM), IK_NONE if unknown.
static func item_kind(name: String) -> int:
	for e in ALBUM:
		if e[1] == name: return e[0]
	return IK_NONE

static func item_allowed(s: SimState, kind: int) -> bool:
	var gi := GATED_ITEMS.find(kind)
	if gi >= 0 and (s.extra_items >> gi) & 1 == 0: return false
	for g in ITEM_GROUPS.size():
		if kind in ITEM_GROUPS[g][1]: return (s.item_mask >> g) & 1 == 1
	return true

const CHEST_CHANCE := 70          # % of timed item spawns that are a chest from a hatch (the rest drop from the sky)
const CHEST_POP_VY := 130         # how hard a chest pops out of its hatch
const CHEST_HIT_R := 420          # chest body radius for attacks
const HAMMER_USES := 6
const LAUNCHER_USES := 3
const ROCKET_SPEED := 250
const ROCKET_LIFE := 80
# Mounted cannons (stage objects): Action next to one to man it, the stick traverses it, Punch fires
# a cannonball (a rocket-type shot), Jump or Action steps off. Any hit knocks you off it.
const CANNON_SHOT := 5            # I_USES on a rocket that came out of a cannon
const CANNON_SPEED := 300
const CANNON_DMG := 90
const CANNON_COOL := 80           # ticks between shots
const CANNON_TURN := 48           # traverse per tick
const CANNON_STAND := 700         # the gunner stands this far behind the breech
const CANNON_ASSIST := 340        # aim assist: snaps onto a foe this close to the aim (~30 degrees)
const SWORD_USES := 30            # melee weapons wear out one use per swing
const SPEAR_USES := 24
const UMBRELLA_USES := 20
const SHOTGUN_USES := 5           # shells; each fires a 3-pellet spread
const SHIELD_USES := 8            # blocks before it breaks
const PELLET_SPREAD := 260        # angle between pellets (4096 = full turn)
const PELLET_LIFE := 14           # short range
const PELLET_DMG := 32
const UMBRELLA_FALL := -38        # slowest fall speed while gliding (hold Jump)
const SHIELD_ARC := 900
const FREEZE_TICKS := 80          # Frost Blade: a light slash encases the target in ice this long
const FROST_USES := 24
const FIRE_TICKS := 240           # a fire bottle leaves a burning patch for 4 s
const FIRE_R := 1300
const FIRE_DMG := 25
## Power Drives: the Action button while Power Changed fires the fighter's drive ("drive" in its
## data: "bolts" = a fan of lightning bolts aimed at the nearest foe, "rocks" = lobbed boulders that
## burst on impact). Each costs gauge. Optional per-fighter shape in the same "drive" data: "count"
## (bolts 3 / rocks 2), "spread" (angle between neighbours, 4096 = full turn: bolts 220 / rocks 240),
## "speed" (bolts only, mm per tick: BOLT_SPEED).
const BOLT_SPEED := 300
const BOLT_LIFE := 45
const BOLT_DMG := 55
const DRIVE_ROCK := 3             # I_USES mark on a lobbed drive boulder (an IK_BOMB that spares its thrower)
const METEOR_MARK := 2            # I_USES mark on a Sudden Death meteor (an IK_BOMB with no thrower)
const BOMB_FUSE := 210            # a bomb's fuse once it's in someone's hands
## Cargo lying on the deck breaks when hit: [hits it takes, body radius, body height]. A heavy blow
## (100+ damage) counts double, a blast breaks it outright. Sometimes something was packed inside.
const CARGO := {IK_CRATE: [2, 450, 900], IK_BARREL: [2, 380, 1000], IK_BIGCRATE: [4, 760, 1550]}
const SOLID_CHEST := [420, 800]   # a treasure chest's body for walking into / standing on: [radius, height]
const CARGO_DROP_CHANCE := 35     # % of broken cargo that had an item inside
const CARGO_CONTENTS := [[IK_FOOD, 4], [IK_BOMB, 3], [IK_SWORD, 2], [IK_PISTOL, 1]]
## F_HITMASK bit: this swing already struck some cargo. (Bits in use: 0-3 fighters, 7 Boss.HIT_BIT,
## 8-15 Mobs.HIT_BIT_BASE + soldier; 16 is free.)
const CARGO_BIT := 1 << 16
## F_HITMASK bit: this swing already struck the stage's interactive objects (switches, bridges: see Stage's header).
## Kept through a multi-hit move's re-hit resets, so one swing flips a switch / chips a bridge once.
const OBJ_BIT := 1 << 17
## Interactive stage objects: defaults for entries that leave a key out (Stage's header has the schema).
const SWITCH_R := 400
const SWITCH_H := 1200
const SWITCH_CD := 30
const BRIDGE_HP := 3
const BRIDGE_REBUILD := 600
const BRIDGE_ABOVE := 900
const BRIDGE_BELOW := 400
const PAD_VY := 300
const PAD_CD := 60
const PAD_SLACK := 60             # feet within this of the pad's surface count as standing on it
const PAD_STATES := [D.S_IDLE, D.S_RUN, D.S_JUMPSQUAT, D.S_LAND, D.S_ATTACK]
const ZIP_SPEED := 60
const ZIP_REACH := 500            # hands (feet + hurt height + 200) this close to the cable grab it
const ZIP_HOLD_MIN := 6           # ticks on the line before Jump / Down / Attack let go
const ZIP_HOP_Q := 2048           # Jump off the line: this much of the fighter's jump (x0.5)
const ZIP_END := 150              # can't grab within this of the lower end
const ITEM_KIND_COUNT := 5   # spawnable kinds: crate, bomb, sword, pistol, food (food maps to IK_FOOD)

const ITEM_MOVE_BASE := 1000
## Perfect start: a 3-2-1 countdown (COUNT_STEP ticks a number) before GO. Fighters can walk and jump but not
## attack. Attack pressed within START_EARLY ticks before GO to START_LATE after it: a burst of speed (the Wind
## Charm's) for START_BOOST ticks. Pressed earlier, during "1": a false start, a stumble of FALSE_START_STUN at GO.
const COUNT_STEP := 45
const COUNT_GO := 135
const START_EARLY := 4
const START_LATE := 6
const START_BOOST := 180
const FALSE_START_STUN := 36
const START_FALSE := 1
const START_PERFECT := 2
const START_STUMBLED := 3
const STONE_SOLID_R := 300   # a free stone keeps this far out of solid blocks (Stage.push_out_of_solids)   # a false start that has had its stumble
const ITEM_SOLID_R := 300    # a lying item keeps this far out of solid blocks (an item buried in one can't be seen or picked up)
const SHOT_BURST_R := 100    # a rocket or bomb that hits the side of a block goes off this far out from its face
## Weight on enders: the blow that ends an exchange freezes both fighters a little longer. A knockdown, launch or
## the stun-lock breaker's last hit: +HITSTOP_ENDER; a KO blow or a Clobber Burst (fusion): +HITSTOP_FINISH.
## Capped at HITSTOP_CAP (ordinary hits keep their old cap, HITSTOP_HIT_CAP).
const HITSTOP_ENDER := 4
const HITSTOP_FINISH := 6
const HITSTOP_HIT_CAP := 14
const HITSTOP_CAP := 18
## Whiffed air attacks: landing out of an air attack that hit nobody costs AIR_WHIFF_LAND extra ticks of S_LAND
## (grabbable and punishable: ground anti-airs and throws get a job).
const AIR_WHIFF_LAND := 8
## Grabs vs armour: a grab whose catch frame finds no one keeps reaching through its active frames for a foe in
## the armoured startup / active frames of a move (or stuck in a whiffed air attack's landing), with GRAB_ARMOR_Q
## (x1.25) of the usual reach and a wider arc.
const GRAB_ARMOR_Q := 5120
const GRAB_ARMOR_ARC := 1000
## Party mutators (SimState.mutators bits, Sim.set_mutators). Same order as MUTATOR_NAMES (bit = 1 << index), so
## the progression code can gate them by name: Progress.is_unlocked("mut_" + MUTATOR_NAMES[i]).
const MUT_BIG_HEADS := 1        # view only: big heads (the sim just carries the flag)
const MUT_LOW_GRAVITY := 2      # fighters fall with LOW_GRAV_Q of their gravity (not while knocked flying)
const MUT_BOMBS_ONLY := 4       # the timed item drops are all bombs (no chests)
const MUT_CLOBBER_ALWAYS := 8   # everyone fights in Clobber Mode all round: the gauge refills instead of draining, no stones
const MUT_ONE_HIT := 16         # any blow that does damage is a KO
const MUT_TURBO := 32           # TURBO_Q faster walking, running and jumping
const MUT_NO_STONES := 64      # no stones drop, so nobody transforms: a plain brawl (ALWAYS CLOBBER wins if both are on)
const MUT_SIDESTEP := 128      # Drop with empty hands (or Attack + Action) is a quick dodge: see _start_dodge
const MUT_ALL := 255
const MUTATOR_NAMES := ["big_heads", "low_gravity", "bombs_only", "clobber_always", "one_hit", "turbo", "no_stones", "sidestep"]
const MUTATOR_LABELS := ["BIG HEADS", "LOW GRAVITY", "BOMBS ONLY", "ALWAYS CLOBBER", "ONE HIT KO", "TURBO", "NO STONES", "SIDESTEP"]
const MUTATOR_TIPS := ["Everyone's head is huge.", "Jumps float, falls are slow.", "Every item drop is a bomb.",
		"Everyone fights in Clobber Mode all round; the gauge refills.", "Any hit that does damage knocks out.",
		"Everyone walks, runs and jumps 30% faster.", "No stones drop and nobody transforms: fists and items only.",
		"Drop with empty hands is a dodge: a roll the way you point, a hop back with no direction."]
## SIDESTEP: how long the dodge can't be hit (from its 3rd tick) and how long before another may start.
const DODGE_SAFE := 11
const DODGE_COOLDOWN := 50     # ticks from the start of one sidestep (22 / 20 long) to the start of the next
const LOW_GRAV_Q := 3277        # x0.8 (x0.6 doubled match length: CPUs and players float for ages)
const TURBO_Q := 5325           # x1.3
const CLOBBER_REFILL := 1       # gauge per tick back while ALWAYS CLOBBER is on (a Burst's cost comes back in 5-10 s)
## Ghosts (SimState.ghosts, free-for-all Versus): a knocked-out fighter rises GHOST_DELAY ticks after its KO and
## floats at GHOST_Y, moving freely at half its run speed. Action drops a bomb straight down (GHOST_BOMB_DMG,
## GHOST_COOLDOWN between drops, the first after GHOST_FIRST_CD). It can't be hit, hold stones or items, or win.
const GHOST_DELAY := 90
const GHOST_Y := 4000
const GHOST_RISE := 45          # mm per tick on the way up
const GHOST_COOLDOWN := 480
const GHOST_FIRST_CD := 120
const GHOST_BOMB := 9           # I_USES mark on a ghost's bomb
const GHOST_BOMB_DMG := 90
const GHOST_BOMB_VY := -40
## KO race (SimState.respawn, Versus: the alternative to ghosts): a knocked-out fighter comes back RESPAWN_DELAY ticks
## after going down for good (S_KO; ~3 s after the blow), dropping in at the start spot farthest from its foes with
## full life and RESPAWN_INVULN ticks of invulnerability (its stones and item scatter at the KO as usual). Nobody is
## eliminated: the round ends at the time limit (RESPAWN_TIME s when the rules had none, no Sudden Death) and goes to
## the most KOs (stat_kos), then the fewest falls (SimState.falls), then the most damage dealt; still level: a draw.
## Teams add up their members' tallies. Ghosts and HELP are off while it's on.
const RESPAWN_DELAY := 120
const RESPAWN_INVULN := 120
const RESPAWN_TIME := 180
const RESPAWN_DROP := 1500       # mm above the floor it drops in from
## Versus party modes (SimState.party, Sim.set_party): the KO race (respawns, a time limit, no Sudden Death) with
## another way to score. Points (SimState.pts) are counted in 1/60ths of a point each tick (party_points rounds
## down); the most points at the time limit wins the round, then the KO race's own order (KOs, falls, damage).
##  STONE KEEPER: a point a second for every stone held; KEEPER_PC a second in Clobber Mode.
##  KING OF THE HILL: a HILL_R ring on one of the stage's spots (hill_spots), moving every HILL_MOVE ticks;
##    HILL_ALONE points a second to whoever stands in it with no foe in it too (each of a team, when it's only that
##    team); while foes share it, a point every HILL_SHARED seconds to everyone in it.
##  BOMB TAG: one fighter carries a lit bomb; any hit they land passes it on (TAG_PASS_CD before it can go again).
##    Everyone standing who isn't carrying it scores a point a second. TAG_FUSE after it's handed out it blows up
##    on whoever has it (a normal blast, TAG_DMG) and they lose TAG_COST points; TAG_GAP later it goes to the
##    leader (the most points, a tie decided by the rng). Carried into a KO, it goes the same way.
const PARTY_NONE := 0
const PARTY_KEEPER := 1
const PARTY_HILL := 2
const PARTY_BOMB := 3
const PARTY_NAMES := ["", "STONE KEEPER", "KING OF THE HILL", "BOMB TAG"]
const PARTY_TIME := 120          # seconds, when the rules had no time limit
const KEEPER_PC := 5             # points a second in Clobber Mode (a stone held: 1 each)
const HILL_R := 3000
const HILL_ALONE := 2            # points a second for being alone in the ring (each of a team, when it's only that team)
const HILL_SHARED := 2           # while foes share it: a point every HILL_SHARED seconds for everyone in it
const HILL_MOVE := 1200          # 20 s on a spot
const HILL_WARN := 180           # (view) the ring blinks this long before it moves
const HILL_LOW := 300            # in the ring: feet no more than this below its floor ...
const HILL_HIGH := 1600          # ... nor this far above it
const HILL_MAX_TOP := 1800       # a spot whose floor is higher than this (a tall block) isn't used
const TAG_FIRST := 180          # ticks after GO before the first bomb is handed out
const TAG_FUSE := 1200          # 20 s
const TAG_GAP := 180
const TAG_PASS_CD := 45
const TAG_DMG := 140
const TAG_COST := 10 * 60
## SimState.pst slots: King of the Hill [spot, ticks to the move]; Bomb Tag [holder, fuse / gap, pass cooldown, blasts]
const PST_SPOT := 0
const PST_TIMER := 1
const PST_HOLDER := 0
const PST_FUSE := 1
const PST_CD := 2
const PST_BLASTS := 3
## The camera looks at the arena turned ~38 degrees, like the reference (measured: pad
## right moves at -37.7 deg in world space). The stick is read relative to the screen, so stick
## directions are turned by the same amount. A static setting rather than per-match state: every
## peer runs the same code. Tests that predate the turned camera set it to 0.
static var input_yaw := 432
const DIR_ANGLE := { # (dx+1)*3+(dz+1) -> angle; 0 = +Z (away from camera), 1024 = +X (screen right)
	0: 2560, 1: 3072, 2: 3584,
	3: 2048, 5: 0,
	6: 1536, 7: 1024, 8: 512,
}

# =====================================================================
static func new_match(chars: Array, seed: int, stage_id: int = 0) -> SimState:
	FighterDB.ensure_loaded()
	var s := SimState.new()
	s.stage_id = clampi(stage_id, 0, Stage.STAGES.size() - 1)
	s.rng = [seed if seed != 0 else 0x9E3779B9]
	s.chars = PackedInt32Array()
	for p in D.MAX_PLAYERS: s.chars.append(chars[p] if p < chars.size() else -1)
	_setup_round(s)
	return s

## (Re)builds fighters, stones and items for a fresh round. Runs inside step(), so it rolls back cleanly.
static func _setup_round(s: SimState) -> void:
	var chars := s.chars
	s.fighters.clear()
	s.stones.clear()
	s.items.clear()
	s.round_over = 0
	s.winner = -1
	s.stat_dmg = PackedInt32Array([0, 0, 0, 0])
	s.stat_kos = PackedInt32Array([0, 0, 0, 0])
	s.stat_items = PackedInt32Array([0, 0, 0, 0])
	s.falls = PackedInt32Array([0, 0, 0, 0])
	s.gimmick = PackedInt32Array([0, 0, 0, 0, 0, -1])
	if Boss.active(s): Boss.spawn(s, s.boss[Boss.B_KIND])   # a retry faces a fresh boss
	if Mobs.active(s): Mobs.start(s)   # ... or the gauntlet from the first wave
	s.stage_phase = Stage.first_phase(s.stage_id)
	s.stage_timer = 0
	s.fight_timer = 0
	s.start_t = 0
	_place_objs(s)
	_party_reset(s)   # (after the stage is back in its first phase: the hill's first spot is checked against it)
	var starts: Array = Stage.layout(s).get("starts", [[-5500, -5500, 512], [5500, 5500, 2560], [5500, -5500, 3584], [-5500, 5500, 1536]])
	for p in D.MAX_PLAYERS:
		var f := PackedInt32Array()
		f.resize(D.F_SIZE)
		f.fill(0)
		if p < chars.size() and chars[p] >= 0:
			var def: Dictionary = FighterDB.defs[chars[p]]
			f[D.F_ACTIVE] = 1
			f[D.F_CHAR] = chars[p]
			f[D.F_TEAM] = (0 if Boss.active(s) or Mobs.active(s) else _team_of(s, p)) if s.teams == 1 else p
			f[D.F_X] = starts[p][0]
			f[D.F_Z] = starts[p][1]
			f[D.F_FACE] = starts[p][2]
			if starts[p].size() > 3: f[D.F_Y] = starts[p][3]   # (a start up on a raised floor: Hollowmoor Manor's hall)
			f[D.F_HP] = def["hp"]
			f[D.F_GROUNDED] = 1
		f[D.F_STATE] = D.S_IDLE
		f[D.F_MOVE] = -1
		f[D.F_ITEM] = -1
		f[D.F_GRAB] = -1
		f[D.F_LASTHITBY] = -1
		f[D.F_POLE] = -1
		f[D.F_PDIR] = 1
		f[D.F_DROPY] = -1
		s.fighters.append(f)
	for g in D.STONE_COUNT:
		var st := PackedInt32Array()
		st.resize(D.G_SIZE)
		st.fill(0)
		st[D.G_STATE] = D.GS_SPAWN_WAIT
		st[D.G_OWNER] = -1
		st[D.G_TIMER] = 90 + g * STONE_RESPAWN
		s.stones.append(st)
	s.item_spawn_timer = 120
	s.stone_spawn_timer = 0
	_place_props(s)
	_apply_round_mutators(s)

## Mutators that set a round up (run at every round's start, and by set_mutators on a fresh match).
static func _apply_round_mutators(s: SimState) -> void:
	if s.mutators & MUT_CLOBBER_ALWAYS == 0 or s.training == 1: return
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 1 and f[D.F_PC] == 0: _begin_power_change(s, p, f)

## Put the current phase's stage objects (crates, barrels…) on the floor or on platforms.
static func _place_props(s: SimState) -> void:
	for pr in Stage.layout(s).get("props", []):
		var y := maxi(Stage.surface_below(s, pr[1], pr[2], 99999), 0)
		var i := _spawn_item(s, pr[0], pr[1], y, pr[2])
		s.items[i][D.I_USES] = PROP_MARK
		s.items[i][D.I_TIMER] = pr[3] if pr.size() > 3 else 0   # yaw, for looks only
		if pr[0] == IK_CANNON:
			s.items[i][D.I_HP] = pr[3]      # aim (sim angle)
			s.items[i][D.I_TIMER] = 0       # reload countdown
		if pr[0] == IK_TANK:
			s.items[i][D.I_VX] = pr[3]      # facing (sim angle)
			s.items[i][D.I_HP] = TANK_HP
			s.items[i][D.I_TIMER] = 0

# =====================================================================
static func step(s: SimState, inputs: PackedByteArray) -> void:
	s.frame += 1
	if s.round_over > 0:
		s.round_over += 1
		if s.round_over > ROUND_END_HOLD:
			if s.winner >= 0:
				for p in s.fighters.size():
					if p == s.winner or _ally(s, p, s.winner): s.wins[p] += 1
			s.round_no += 1
			_setup_round(s)
			return
	var counting := s.round_over == 0 and counting_down(s)
	if counting:
		s.start_t += 1   # (the stage, clock, boss and soldiers wait for GO)
	elif s.round_over == 0:
		_update_stage(s)
		_update_fight_clock(s)
		Boss.update(s)
		Mobs.update(s)
	var n := s.fighters.size()
	for p in n:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		var inp: int = inputs[p] if s.round_over == 0 else 0
		if s.round_over == 0 and s.countdown > 0 and s.training == 0 and s.fight_timer <= START_LATE + s.start_shift: inp = _start_press(s, f, inp)
		if f[D.F_BUFFT] > 0:
			f[D.F_BUFFT] -= 1
			if f[D.F_BUFFT] == 0: f[D.F_BUFF] = 0
		if f[D.F_STONESAFE] > 0: f[D.F_STONESAFE] -= 1
		if f[D.F_HITSTOP] > 0:
			_buffer_input(f, inp)   # still remember presses made during the freeze
		else:
			_fighter_think(s, p, f, inp)
		f[D.F_PREVIN] = inp
	_resolve_grabs(s)   # every grab that reached its catch frame this tick, all at once
	# (nothing moves an item from here to the end of _push_apart: the solid ones are listed once for all fighters)
	_solids_list(s)
	for p in n:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		if f[D.F_HITSTOP] > 0:
			f[D.F_HITSTOP] -= 1
			continue
		_fighter_physics(s, p, f)
	_push_apart(s)
	_sc_on = false
	_resolve_hits(s)
	_resolve_pole_hits(s)
	_update_items(s)
	_update_stones(s)
	if s.round_over == 0 and not counting and party_on(s): _party_tick(s)
	if s.training == 1: _training_refill(s)
	else: _check_round(s)

# =====================================================================
# Fighter decision logic
static func _buffer_input(f: PackedInt32Array, inp: int) -> void:
	var pressed := inp & ~f[D.F_PREVIN]
	if pressed & BUTTONS:
		f[D.F_BUFFER] = (pressed & BUTTONS) | (f[D.F_BUFFER] if f[D.F_BUFTIME] > BUFFER_TICKS + 4 - COMBO_TICKS else 0)
		f[D.F_BUFTIME] = BUFFER_TICKS + 4

static func _fighter_think(s: SimState, p: int, f: PackedInt32Array, inp: int) -> void:
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	var pressed := inp & ~f[D.F_PREVIN]
	if pressed & BUTTONS:
		# presses a couple of ticks apart count as pressed together (Attack+Jump, Action+Jump, Attack+Action)
		f[D.F_BUFFER] = (pressed & BUTTONS) | (f[D.F_BUFFER] if f[D.F_BUFTIME] > BUFFER_TICKS - COMBO_TICKS else 0)
		f[D.F_BUFTIME] = BUFFER_TICKS
	elif f[D.F_BUFTIME] > 0:
		f[D.F_BUFTIME] -= 1
		if f[D.F_BUFTIME] == 0: f[D.F_BUFFER] = 0
	if f[D.F_INVULN] > 0: f[D.F_INVULN] -= 1
	if f[D.F_CHAINT] > 0 and f[D.F_STATE] != D.S_HITSTUN:
		f[D.F_CHAINT] -= 1
		if f[D.F_CHAINT] == 0: f[D.F_CHAIN] = 0
	if f[D.F_POLECD] > 0: f[D.F_POLECD] -= 1
	if f[D.F_DODGECD] > 0: f[D.F_DODGECD] -= 1
	if f[D.F_DROP] > 0: f[D.F_DROP] -= 1
	if s.mutators & MUT_CLOBBER_ALWAYS and s.training == 0:
		# ALWAYS CLOBBER: the gauge refills instead of running out; anyone knocked out of it is back in it on their feet
		if f[D.F_PC] > 0 and f[D.F_STATE] != D.S_KO: f[D.F_POW] = mini(f[D.F_POW] + CLOBBER_REFILL, POW_MAX)
		elif f[D.F_PC] == 0 and f[D.F_HP] > 0 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN]: _begin_power_change(s, p, f)
	elif f[D.F_PC] > 0 and f[D.F_STATE] != D.S_PCHANGE_IN and f[D.F_STATE] != D.S_KO:
		# (not below 1 while a Clobber Burst is under way: it was paid for, so it lands at Clobber Mode's size and
		# strength, and the mode ends right after it, as _try_fusion intends; it used to run out mid-Burst)
		if not (f[D.F_POW] <= 1 and f[D.F_STATE] == D.S_ATTACK and f[D.F_MOVE] >= 0 and f[D.F_MOVE] < ITEM_MOVE_BASE and (int(_move_def(f)["mk"]) & FighterDB.MK_FUSION)):
			f[D.F_POW] -= 1
		if f[D.F_POW] <= 0: _end_power_change(s, p, f)

	# a zip rider who left the line some other way than letting go / being knocked off (a Clobber Mode starting on a
	# stone picked up on the way, a throw, the round's end...) keeps no stale line in F_POLE (only on stages with one,
	# so every other stage's runs are as they were)
	# (Scrapjaw Yard's magnet too: one let go of some other way keeps no stale magnet in F_POLE)
	if f[D.F_POLE] >= 0 and f[D.F_STATE] != D.S_POLE and f[D.F_STATE] != D.S_ZIP and f[D.F_STATE] != D.S_MAGNET and Stage.has_rider(s): f[D.F_POLE] = -1
	f[D.F_SFRAME] += 1
	var st := f[D.F_STATE]
	match st:
		D.S_KO:
			if respawn_on(s):
				if f[D.F_SFRAME] >= RESPAWN_DELAY and s.round_over == 0: _respawn(s, p, f)
			elif f[D.F_GHOST] > 0 or _ghost_due(s, f): _ghost_tick(s, p, f, def, inp, pressed)
		D.S_IDLE, D.S_RUN:
			_ground_control(s, p, f, def, inp)
		D.S_JUMPSQUAT:
			# Attack / Action pressed just after Jump: that was a special (Attack+Jump / Action+Jump)
			if (f[D.F_BUFFER] & (D.IN_ATTACK | D.IN_ACTION)) and f[D.F_SFRAME] <= COMBO_TICKS:
				f[D.F_BUFFER] |= D.IN_JUMP
				if _try_combo(s, p, f, def): return
				f[D.F_BUFFER] &= ~D.IN_JUMP
			if f[D.F_SFRAME] >= JUMPSQUAT:
				if _try_wall_action(s, p, f, def, inp, true): return
				_jump_takeoff(f, def, inp, s.mutators & MUT_TURBO != 0)
				f[D.F_VY] = def["jump_vel"] if f[D.F_BUFF] != 3 else int(def["jump_vel"]) * SHACKLE_JUMP_Q >> 12
				if f[D.F_BUFF] == 5: f[D.F_VY] = int(def["jump_vel"]) * SPRING_Q >> 12   # Spring Boots
				f[D.F_GROUNDED] = 0
				f[D.F_AIRJUMPS] = def["air_jumps"]
				_set_state(f, D.S_AIR)
		D.S_AIR:
			_air_control(s, p, f, def, inp)
		D.S_LAND:
			_friction(f, 30)
			if f[D.F_SFRAME] >= LAND_TICKS + f[D.F_LANDLAG]:
				f[D.F_LANDLAG] = 0
				_set_state(f, D.S_IDLE)
		D.S_ATTACK:
			# Jump pressed just after Attack / Action: turn the start of that move into the special
			if (f[D.F_BUFFER] & D.IN_JUMP) and f[D.F_SFRAME] <= COMBO_TICKS + 1 and f[D.F_GROUNDED] == 1:
				var mn: String = _move_def(f)["name"]
				var first := mn in ["p1", "dash_p", "pc_p1", "drive"]
				if first or mn == "grab":
					f[D.F_BUFFER] |= D.IN_ATTACK if first else D.IN_ACTION
					if _try_combo(s, p, f, def): return
					f[D.F_BUFFER] &= ~(D.IN_ATTACK | D.IN_ACTION)
			_attack_tick(s, p, f, def, inp)
		D.S_HITSTUN:
			_friction(f, 6)
			f[D.F_HITSTUN] -= 1
			if f[D.F_FROZEN] > 0: f[D.F_FROZEN] -= 1
			if f[D.F_HITSTUN] <= 0:
				f[D.F_COMBO] = 0
				_set_state(f, D.S_IDLE if f[D.F_GROUNDED] == 1 else D.S_AIR)
		D.S_LAUNCHED:
			if not Stage.has_floor(s) and f[D.F_SFRAME] > 45 and f[D.F_HP] > 0:
				_set_state(f, D.S_AIR)   # recover in mid-air while skydiving (not with no life left: knocked out, they fall to the deck and go down there; 2026-11-27, they used to fight on at 0)
				f[D.F_JUGGLE] = 0
			elif f[D.F_GROUNDED] == 1 and f[D.F_SFRAME] > 2:
				_set_state(f, D.S_DOWN)
				f[D.F_VX] = 0
				f[D.F_VZ] = 0
				f[D.F_JUGGLE] = 0   # landed: the air-juggle count starts over
		D.S_DOWN:
			_friction(f, 40)
			if f[D.F_SFRAME] == 1: f[D.F_MASH] = 0
			# mashing buttons gets you up sooner (each tick with a fresh press, capped: MASH_STEP / MASH_CAP)
			if (pressed & BUTTONS) != 0 and f[D.F_HP] > 0:
				f[D.F_MASH] = mini(f[D.F_MASH] + MASH_STEP, MASH_CAP)
			if f[D.F_SFRAME] >= DOWN_TICKS - f[D.F_MASH]:
				f[D.F_MASH] = 0
				if f[D.F_HP] <= 0:
					# team play: with a partner still standing, call for HELP instead of going out
					_set_state(f, D.S_HELP if _partner_standing(s, p) and s.round_over == 0 and s.training == 0 and not respawn_on(s) else D.S_KO)
				else:
					_set_state(f, D.S_GETUP)
					f[D.F_INVULN] = GETUP_INVULN
					# a direction held: roll that way while getting up (the wake-up roll)
					var ra := _stick_angle(inp)
					f[D.F_ROLL] = 1 if ra >= 0 else 0
					if ra >= 0: f[D.F_FACE] = ra
					_roll_push(f)
		D.S_GETUP:
			f[D.F_JUGGLE] = 0
			if f[D.F_SFRAME] >= GETUP_TICKS:
				f[D.F_COMBO] = 0
				if f[D.F_ROLL] == 1:
					f[D.F_VX] = 0
					f[D.F_VZ] = 0
				_set_state(f, D.S_IDLE)
			else:
				_roll_push(f)
		D.S_GRABBING:
			_grab_tick(s, p, f, def, pressed)
		D.S_GRABBED:
			# positioned by the grabber; let go if nobody is holding us any more (the grabber was hit,
			# knocked out of the throw or left the match), so a victim can never be stuck held
			if not _held_by_someone(s, p) or f[D.F_SFRAME] > GRAB_HOLD_MAX + 120:
				_set_state(f, D.S_IDLE if f[D.F_GROUNDED] == 1 else D.S_AIR)
		D.S_PCHANGE_IN:
			_friction(f, 40)
			if f[D.F_SFRAME] >= PC_INTRO:
				_set_state(f, D.S_IDLE if f[D.F_GROUNDED] == 1 else D.S_AIR)
		D.S_POLE:
			_pole_tick(s, p, f, def, inp)
		D.S_HANG:
			_hang_tick(s, p, f, def, inp)
		D.S_ZIP:
			_zip_tick(s, p, f, def, inp)
		D.S_MAGNET:
			_magnet_held(s, f)
		D.S_HELP:
			_friction(f, 40)
			f[D.F_INVULN] = 2
			if f[D.F_SFRAME] >= HELP_TICKS or not _partner_standing(s, p):
				_drop_stone(s, p, f, true)   # (going out with stones: they go back in play, or nobody could transform for the rest of the round)
				_set_state(f, D.S_KO)

static func _set_state(f: PackedInt32Array, st: int) -> void:
	f[D.F_STATE] = st
	f[D.F_SFRAME] = 0
	f[D.F_ROLL] = 0   # (a wake-up roll sets it again right after entering S_GETUP)
	f[D.F_LANDLAG] = 0   # (a whiffed air attack's landing sets it again right after entering S_LAND)

## Wake-up roll: keep rolling the way we face (re-applied every tick, so a wall stops it cleanly).
static func _roll_push(f: PackedInt32Array) -> void:
	if f[D.F_ROLL] == 0: return
	f[D.F_VX] = ROLL_SPEED * FX.sin_q(f[D.F_FACE]) >> 12
	f[D.F_VZ] = ROLL_SPEED * FX.cos_q(f[D.F_FACE]) >> 12

static func _consume(f: PackedInt32Array, bits: int) -> bool:
	if f[D.F_BUFFER] & bits:
		f[D.F_BUFFER] &= ~bits
		if f[D.F_BUFFER] == 0: f[D.F_BUFTIME] = 0
		return true
	return false

static func _stick_angle(inp: int) -> int:
	var dx := (1 if inp & D.IN_RIGHT else 0) - (1 if inp & D.IN_LEFT else 0)
	var dz := (1 if inp & D.IN_UP else 0) - (1 if inp & D.IN_DOWN else 0)
	if dx == 0 and dz == 0: return -1
	return (DIR_ANGLE[(dx + 1) * 3 + (dz + 1)] + input_yaw) & FX.ANG_MASK

## Ground movement, measured from the reference (the fast template): you walk for a few frames,
## then snap to full run speed; letting go you slide to a stop at a steady deceleration.
static func _stick_move(s: SimState, f: PackedInt32Array, def: Dictionary, inp: int, can_turn: bool) -> bool:
	var a := _stick_angle(inp)
	var ice := Stage.on_ice(s, f[D.F_Y]) and f[D.F_GROUNDED] == 1
	if a < 0:
		_slow_down(f, maxi(def.get("stop_decel", 22) / Stage.ICE_DECEL_DIV, 2) if ice else def.get("stop_decel", 22))
		return false
	if can_turn: f[D.F_FACE] = FX.turn_toward(f[D.F_FACE], a, 640)
	var heavy := _holding_heavy(s, f)
	var walking: bool = (f[D.F_STATE] == D.S_IDLE or (f[D.F_STATE] == D.S_RUN and f[D.F_SFRAME] < def.get("walk_ticks", 0))) and def.get("walk_ticks", 0) > 0
	var spd: int = def.get("walk_speed", def["run_speed"]) if walking else def["run_speed"]
	if f[D.F_PC] > 0: spd = spd * 9 / 8
	if f[D.F_BUFF] == 1: spd = spd * WIND_Q >> 12
	elif f[D.F_BUFF] == 4: spd = spd * SKATE_Q >> 12
	elif f[D.F_BUFF] == 7: spd = spd * PIE_SLOW_Q >> 12   # creamed
	if heavy: spd = spd * HEAVY_CARRY_Q12 >> 12
	if s.mutators & MUT_TURBO: spd = spd * TURBO_Q >> 12
	if s.stage_phase == Stage.PH_AQUA and f[D.F_GROUNDED] == 1 and Stage.wading(s, f[D.F_Y]): spd = spd * Stage.WADE_RUN_Q >> 12   # (the flooded aquarium)
	if ice:
		# on ice you build up speed and can't turn on a dime
		if walking: spd = def["run_speed"]
		f[D.F_VX] = _approach(f[D.F_VX], spd * FX.sin_q(a) >> 12, Stage.ICE_ACCEL)
		f[D.F_VZ] = _approach(f[D.F_VZ], spd * FX.cos_q(a) >> 12, Stage.ICE_ACCEL)
		return true
	f[D.F_VX] = spd * FX.sin_q(a) >> 12
	f[D.F_VZ] = spd * FX.cos_q(a) >> 12
	return true

## True while holding a big object (heavy carry: slower, can't jump).
static func _holding_heavy(s: SimState, f: PackedInt32Array) -> bool:
	return f[D.F_ITEM] >= 0 and s.items[f[D.F_ITEM]][D.I_KIND] == IK_BIGCRATE

## Reduce horizontal speed by amt along the direction of travel (straight-line slide).
static func _slow_down(f: PackedInt32Array, amt: int) -> void:
	var vx := f[D.F_VX]
	var vz := f[D.F_VZ]
	var m := FX.isqrt(vx * vx + vz * vz)
	if m <= amt:
		f[D.F_VX] = 0
		f[D.F_VZ] = 0
		return
	f[D.F_VX] = vx * (m - amt) / m
	f[D.F_VZ] = vz * (m - amt) / m

## Takeoff: horizontal speed is fixed for the whole jump (the original has no air control).
## Out of a run you keep ~90% of run speed; from a standstill with a direction held you get a set
## jump speed in that direction; with no direction you go straight up.
static func _jump_takeoff(f: PackedInt32Array, def: Dictionary, inp: int, turbo: bool = false) -> void:
	var a := _stick_angle(inp)
	var vx := f[D.F_VX]
	var vz := f[D.F_VZ]
	var cur := FX.isqrt(vx * vx + vz * vz)
	var run: int = def["run_speed"]
	if f[D.F_PC] > 0: run = run * 9 / 8
	if turbo: run = run * TURBO_Q >> 12
	if a < 0:
		if cur * 4 < run * 3:   # not running: straight up (keeps any small drift)
			f[D.F_VX] = vx / 2
			f[D.F_VZ] = vz / 2
		else:
			f[D.F_VX] = vx * def.get("jump_carry_q12", 4096) >> 12
			f[D.F_VZ] = vz * def.get("jump_carry_q12", 4096) >> 12
		return
	var spd: int
	if cur * 4 >= run * 3: spd = run * def.get("jump_carry_q12", 4096) >> 12
	else: spd = def.get("jump_hspeed", run)
	if turbo and cur * 4 < run * 3: spd = spd * TURBO_Q >> 12
	f[D.F_FACE] = a
	f[D.F_VX] = spd * FX.sin_q(a) >> 12
	f[D.F_VZ] = spd * FX.cos_q(a) >> 12

## Wall action, like the original's: Jump while pressed against a wall (the arena edge or a cargo
## stack's side), on the ground or in the air, and you spring off it into a flying kick, briefly
## untouchable ("wall_invuln" per fighter; the heavy one gets longer).
static func _try_wall_action(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int, from_ground: bool, btn: int = D.IN_JUMP) -> bool:
	if not Stage.has_floor(s) or _holding_heavy(s, f): return false
	var n: Array = Stage.wall_normal(s, f[D.F_X], f[D.F_Y], f[D.F_Z], def["hurt_radius"])
	if n.is_empty(): return false
	# only when pushing into it (stick) or flying into it
	var a := _stick_angle(inp)
	var into: int = -(n[0] * f[D.F_VX] + n[1] * f[D.F_VZ])
	if a >= 0: into -= (n[0] * FX.sin_q(a) + n[1] * FX.cos_q(a)) >> 6
	if into <= 0: return false
	_consume(f, btn)
	var away := FX.atan2_q(n[0], n[1])
	var spd: int = def["run_speed"] * WALL_KICK_Q >> 12
	f[D.F_FACE] = away
	f[D.F_VX] = spd * FX.sin_q(away) >> 12
	f[D.F_VZ] = spd * FX.cos_q(away) >> 12
	f[D.F_VY] = def["jump_vel"] * WALL_JUMP_Q >> 12
	f[D.F_GROUNDED] = 0
	f[D.F_AIRJUMPS] = 0
	_start_move(s, p, f, def["move_index"]["air_k"])
	f[D.F_FACE] = away   # (auto-aim may have turned us; spring straight off the wall)
	f[D.F_INVULN] = maxi(f[D.F_INVULN], def.get("wall_invuln", 12))
	return true

static func _approach(v: int, target: int, step_: int) -> int:
	if v < target: return mini(v + step_, target)
	if v > target: return maxi(v - step_, target)
	return v

static func _friction(f: PackedInt32Array, amt: int) -> void:
	f[D.F_VX] = _approach(f[D.F_VX], 0, amt)
	f[D.F_VZ] = _approach(f[D.F_VZ], 0, amt)

static func _ground_control(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int) -> void:
	if _holding(s, f, IK_CANNON):
		_man_cannon(s, p, f, inp)
		return
	if _holding(s, f, IK_TANK):
		_drive_tank(s, p, f, inp)
		return
	if f[D.F_GROUNDED] == 0:   # walked off a ledge (or the floor went away)
		_set_state(f, D.S_AIR)
		return
	var moving := _stick_move(s, f, def, inp, true)
	if moving and f[D.F_STATE] != D.S_RUN: _set_state(f, D.S_RUN)
	elif not moving and f[D.F_STATE] == D.S_RUN: _set_state(f, D.S_IDLE)
	var running := f[D.F_STATE] == D.S_RUN and f[D.F_SFRAME] >= RUN_DASH_TICKS
	var pc := f[D.F_PC] > 0

	if _try_combo(s, p, f, def):
		return
	if (f[D.F_BUFFER] & D.IN_JUMP) and _holding_heavy(s, f):
		_consume(f, D.IN_JUMP)   # too loaded down to jump
	if _consume(f, D.IN_JUMP):
		# Down + Jump on a walkway drops through it
		if (inp & D.IN_DOWN) and f[D.F_Y] > 0 and _on_walkway(s, f):
			f[D.F_DROP] = DROP_TICKS
			f[D.F_DROPY] = f[D.F_Y]
			f[D.F_GROUNDED] = 0
			f[D.F_Y] -= 1
			_set_state(f, D.S_AIR)
			return
		_set_state(f, D.S_JUMPSQUAT)
		return
	if _consume(f, D.IN_DISCARD):
		if f[D.F_ITEM] < 0: _start_dodge(s, p, f, inp)   # (empty-handed: the SIDESTEP rule's dodge, when it is on)
		else: _discard(s, p, f)
		return
	if _consume(f, D.IN_ACTION):
		if _try_rescue(s, p, f): return
		if _try_catch(s, p, f): return
		if f[D.F_ITEM] < 0 and _pickup_target(s, f, def) < 0 and _try_wall_action(s, p, f, def, inp, true, D.IN_ACTION): return   # Action into a wall: spring off it
		_action_button(s, p, f, def)
		return
	if _consume(f, D.IN_ATTACK):
		_attack_button(s, p, f, def, running)

## The Attack button on the ground: weapon move or aimed throw when holding something; Power Changed,
## a strike up close or the Power Drive at range; otherwise the attack chain (a dash attack out of a run).
static func _attack_button(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, running: bool) -> void:
	var it := f[D.F_ITEM]
	if it >= 0:
		var k: int = s.items[it][D.I_KIND]
		if k == IK_SWORD or k == IK_FROSTBLADE or k == IK_STORMBLADE: _start_item_move(s, p, f, "sword1"); return
		if k == IK_GUSTFAN: _start_item_move(s, p, f, "fan"); return
		if k == IK_GRAPPLE: _start_item_move(s, p, f, "hook"); return
		if k == IK_DRUM: _start_item_move(s, p, f, "drum", false); return
		if k == IK_ROCKETHAMMER: _start_item_move(s, p, f, "rhammer"); return
		if k == IK_PISTOL: _start_item_move(s, p, f, "shoot"); return
		if k == IK_HAMMER: _start_item_move(s, p, f, "hammer"); return
		if k == IK_LAUNCHER: _start_item_move(s, p, f, "rocket"); return
		if k == IK_SHOTGUN: _start_item_move(s, p, f, "shotgun"); return
		if k == IK_SPEAR: _start_item_move(s, p, f, "spear1"); return
		if k == IK_UMBRELLA: _start_item_move(s, p, f, "umbrella"); return
		if k == IK_SHIELD: _start_item_move(s, p, f, "shield_bash"); return
		if k == IK_BOOMERANG: _start_item_move(s, p, f, "boomerang"); return
		_face_nearest_foe(s, p, f, THROW_AIM_R)   # Attack throws at an opponent
		_start_item_move(s, p, f, "toss"); return
	if f[D.F_PC] > 0:
		if def.has("drive") and _nearest_foe_d2(s, p, f) > PC_MELEE_R * PC_MELEE_R:
			_start_drive(s, p, f, def)
		else:
			_start_move(s, p, f, def["move_index"]["pc_p1"])
		return
	_start_move(s, p, f, def["move_index"]["dash_p" if running else "p1"])

## Two buttons pressed together: Attack+Jump and Action+Jump are the fighter's two specials (the two
## Power Fusions while Power Changed); Attack+Action drops what you hold. True if one went off.
static func _try_combo(s: SimState, p: int, f: PackedInt32Array, def: Dictionary) -> bool:
	var bf := f[D.F_BUFFER]
	if (bf & D.IN_ATTACK) and (bf & D.IN_ACTION) and f[D.F_ITEM] >= 0:
		f[D.F_BUFFER] = 0; f[D.F_BUFTIME] = 0
		_discard(s, p, f)
		return true
	# Attack + Action with empty hands: the SIDESTEP rule's dodge (from standing or running only)
	if (bf & D.IN_ATTACK) and (bf & D.IN_ACTION) and (bf & D.IN_JUMP) == 0 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN] and _can_dodge(s, f):
		f[D.F_BUFFER] = 0; f[D.F_BUFTIME] = 0
		_start_dodge(s, p, f, f[D.F_PREVIN])
		return true
	if (bf & D.IN_JUMP) == 0 or (bf & (D.IN_ATTACK | D.IN_ACTION)) == 0: return false
	if _holding(s, f, IK_CANNON) or _holding(s, f, IK_TANK): return false
	var first := (bf & D.IN_ATTACK) != 0
	if f[D.F_PC] > 0:
		var which := "fusion1" if first else "fusion2"
		var cost: int = def["move_list"][def["move_index"][which]]["cost"]
		# a Drive turned into a Fusion before it fired: its cost comes back (only the Fusion is paid for)
		var refund := 0
		if f[D.F_STATE] == D.S_ATTACK and f[D.F_MOVE] >= 0 and f[D.F_MOVE] < ITEM_MOVE_BASE and def.has("drive"):
			var cm := _move_def(f)
			if (int(cm["mk"]) & FighterDB.MK_DRIVE) and f[D.F_SFRAME] <= int(cm["startup"]):
				refund = def["drive"]["cost"]
		if f[D.F_POW] + refund < cost: return false   # both Fusions need their cost in the gauge
		f[D.F_BUFFER] = 0; f[D.F_BUFTIME] = 0
		f[D.F_POW] += refund
		f[D.F_POW] -= cost
		if f[D.F_POW] < 1: f[D.F_POW] = 1  # PC ends right after the fusion finishes
		_start_move(s, p, f, def["move_index"][which])
		return true
	if f[D.F_ITEM] >= 0 and _holding_heavy(s, f): return false
	if not def["move_index"].has("sp1"): return false
	f[D.F_BUFFER] = 0; f[D.F_BUFTIME] = 0
	_start_move(s, p, f, def["move_index"]["sp1" if first else "sp2"])
	return true

## Squared distance to the nearest live opponent (a huge number if none).
static func _nearest_foe_d2(s: SimState, p: int, f: PackedInt32Array) -> int:
	var best := 1 << 60
	for q in s.fighters.size():
		if q == p or _ally(s, p, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO or o[D.F_STATE] == D.S_HELP: continue
		var dx := o[D.F_X] - f[D.F_X]
		var dz := o[D.F_Z] - f[D.F_Z]
		best = mini(best, dx * dx + dz * dz)
	return best

## Turn to face the nearest live opponent within r (any direction). True if there was one.
static func _face_nearest_foe(s: SimState, p: int, f: PackedInt32Array, r: int) -> bool:
	if f[D.F_BUFF] == 7 and r == THROW_AIM_R: return false   # creamed: throws go the way you face
	var best := r * r
	var bq := -1
	for q in s.fighters.size():
		if q == p or _ally(s, p, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO or o[D.F_STATE] == D.S_HELP: continue
		var dx := o[D.F_X] - f[D.F_X]
		var dz := o[D.F_Z] - f[D.F_Z]
		if dx * dx + dz * dz < best:
			best = dx * dx + dz * dz; bq = q
	if bq < 0: return false
	f[D.F_FACE] = FX.atan2_q(s.fighters[bq][D.F_X] - f[D.F_X], s.fighters[bq][D.F_Z] - f[D.F_Z])
	return true

## The SIDESTEP rule (MUT_SIDESTEP; Versus, and Training when the rule is ticked): on the ground with empty hands,
## Drop (or Attack + Action) is a quick dodge. A direction held: a roll that way ("dodge", about 2 m, turning to face
## it). No direction: a hop straight back, still facing the foe ("backstep", about 1.3 m). Both are item-list moves
## (FighterDB._build_item_moves), so they run through the ordinary attack code: they can be hit for two ticks, then
## not for DODGE_SAFE ticks (hits, grabs, items and hazards all pass), then again while recovering. DODGE_COOLDOWN
## ticks must pass between two. Holding something, the button still drops it: a weapon costs you the dodge.
static func _can_dodge(s: SimState, f: PackedInt32Array) -> bool:
	return (s.mutators & MUT_SIDESTEP) != 0 and f[D.F_GROUNDED] == 1 and f[D.F_ITEM] < 0 and f[D.F_DODGECD] == 0 and f[D.F_BUFF] != 3

static func _start_dodge(s: SimState, p: int, f: PackedInt32Array, inp: int) -> void:
	if not _can_dodge(s, f): return
	var a := _stick_angle(inp)
	if a >= 0: f[D.F_FACE] = a
	_start_item_move(s, p, f, "dodge" if a >= 0 else "backstep", false)
	f[D.F_DODGECD] = DODGE_COOLDOWN

## Drop what you're holding at your feet (Discard, or Attack + Action).
static func _discard(s: SimState, p: int, f: PackedInt32Array) -> void:
	var i := f[D.F_ITEM]
	if i < 0: return
	var fixed := _holding(s, f, IK_CANNON) or _holding(s, f, IK_TANK)
	_drop_item(s, p, f)
	if fixed: return
	var it: PackedInt32Array = s.items[i]   # set down just in front
	var dm: Array = _solid_dims(it)
	var off: int = 350 + (dm[0] if not dm.is_empty() else 0) + int(FighterDB.hurt_r[f[D.F_CHAR]]) / 2
	var lim := Stage.half(s) - 300
	it[D.I_X] = clampi(f[D.F_X] + (off * FX.sin_q(f[D.F_FACE]) >> 12), -lim, lim)
	it[D.I_Z] = clampi(f[D.F_Z] + (off * FX.cos_q(f[D.F_FACE]) >> 12), -lim, lim)
	it[D.I_Y] = f[D.F_Y] + 300

static func _air_control(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int) -> void:
	var a := _stick_angle(inp)
	if not Stage.has_floor(s):
		# skydiving: everyone steers freely (and drifts to a stop with the stick let go)
		var tx := 0 if a < 0 else Stage.FALL_SPEED * FX.sin_q(a) >> 12
		var tz := 0 if a < 0 else Stage.FALL_SPEED * FX.cos_q(a) >> 12
		f[D.F_VX] += clampi(tx - f[D.F_VX], -Stage.FALL_ACCEL, Stage.FALL_ACCEL)
		f[D.F_VZ] += clampi(tz - f[D.F_VZ], -Stage.FALL_ACCEL, Stage.FALL_ACCEL)
		if a >= 0: f[D.F_FACE] = a
	elif a >= 0 and def["air_accel"] > 0:   # 0 = no air control, like the original
		var acc: int = def["air_accel"]
		var mx: int = def["air_speed"]
		f[D.F_VX] = clampi(f[D.F_VX] + (acc * FX.sin_q(a) >> 12), -mx, mx)
		f[D.F_VZ] = clampi(f[D.F_VZ] + (acc * FX.cos_q(a) >> 12), -mx, mx)
	if f[D.F_GROUNDED] == 1:
		_set_state(f, D.S_LAND)
		return
	if _try_pole(s, f, def, inp):
		return
	if not Stage.has_floor(s) and _consume(f, D.IN_JUMP):
		f[D.F_VY] = maxi(f[D.F_VY], 0) + Stage.FALL_FLAP   # flap upward while skydiving
		return
	# Jump against a wall: kick off it (wall action)
	if (f[D.F_BUFFER] & D.IN_JUMP) and _try_wall_action(s, p, f, def, inp, false):
		return
	# second jump in mid-air (fighters with air_jumps, e.g. Corvo); the stick picks a new direction
	if f[D.F_AIRJUMPS] > 0 and f[D.F_SFRAME] >= 4 and (f[D.F_BUFFER] & D.IN_JUMP) and not _holding_heavy(s, f):
		_consume(f, D.IN_JUMP)
		f[D.F_AIRJUMPS] -= 1
		if a >= 0:
			var spd: int = def.get("jump_hspeed", def["run_speed"])
			f[D.F_FACE] = a
			f[D.F_VX] = spd * FX.sin_q(a) >> 12
			f[D.F_VZ] = spd * FX.cos_q(a) >> 12
		f[D.F_VY] = def["jump_vel"] * AIR_JUMP_Q >> 12
		_set_state(f, D.S_AIR)
		return
	if _consume(f, D.IN_DISCARD):
		_discard(s, p, f)
		return
	if (f[D.F_BUFFER] & D.IN_ACTION) and f[D.F_ITEM] < 0 and _try_catch(s, p, f):
		return
	if (f[D.F_BUFFER] & D.IN_ACTION) and f[D.F_ITEM] < 0 and not s.objs.is_empty() and _try_zip(s, p, f, def):
		return
	if (f[D.F_BUFFER] & D.IN_ACTION) and f[D.F_ITEM] < 0 and _try_hang(s, f, def):
		return
	if (f[D.F_BUFFER] & D.IN_ACTION) and f[D.F_ITEM] < 0 and _try_wall_action(s, p, f, def, inp, false, D.IN_ACTION):
		return   # Action into a wall in mid-air springs off it too
	if _consume(f, D.IN_ACTION) and f[D.F_ITEM] >= 0:
		_start_item_move(s, p, f, "toss", false)   # Action throws the way you face
		return
	if _consume(f, D.IN_ATTACK):
		if f[D.F_ITEM] >= 0:
			_face_nearest_foe(s, p, f, THROW_AIM_R)
			_start_item_move(s, p, f, "toss")
		elif f[D.F_PC] > 0 and def.has("drive") and _nearest_foe_d2(s, p, f) > PC_MELEE_R * PC_MELEE_R:
			_start_drive(s, p, f, def)
		else:
			_start_move(s, p, f, def["move_index"]["air_k"])
		return

# =====================================================================
# Pole swinging
static func _try_pole(s: SimState, f: PackedInt32Array, def: Dictionary, inp: int) -> bool:
	if f[D.F_POLECD] > 0 or f[D.F_ITEM] >= 0: return false
	if f[D.F_Y] < POLE_MIN_Y or f[D.F_Y] > POLE_MAX_Y: return false
	var reach: int = def["hurt_radius"] + POLE_R + POLE_GRAB_SLACK
	var a := _stick_angle(inp)
	var poles: Array = Stage.poles(s)
	for i in poles.size():
		var dx: int = f[D.F_X] - poles[i][0]
		var dz: int = f[D.F_Z] - poles[i][1]
		if dx * dx + dz * dz > reach * reach: continue
		# only when heading into the pole (by momentum or by pushing the stick at it)
		var toward := -(dx * f[D.F_VX] + dz * f[D.F_VZ])
		if a >= 0: toward -= (dx * FX.sin_q(a) + dz * FX.cos_q(a)) >> 6
		if toward <= 0: continue
		f[D.F_POLE] = i
		f[D.F_PANG] = FX.atan2_q(dx, dz)
		# keep spinning the way we were already moving around it
		f[D.F_PDIR] = 1 if f[D.F_VX] * dz - f[D.F_VZ] * dx >= 0 else -1
		f[D.F_VX] = 0
		f[D.F_VY] = 0
		f[D.F_VZ] = 0
		f[D.F_HITMASK] = 0
		f[D.F_MOVE] = -1
		_set_state(f, D.S_POLE)
		return true
	return false

static func _pole_tick(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int) -> void:
	var poles: Array = Stage.poles(s)
	if f[D.F_POLE] < 0 or f[D.F_POLE] >= poles.size():
		_pole_release(f, f[D.F_FACE], 0, 0)
		return
	var pole: Array = poles[f[D.F_POLE]]
	var spin := POLE_SPIN + mini(f[D.F_SFRAME], 24) * 3
	f[D.F_PANG] = (f[D.F_PANG] + f[D.F_PDIR] * spin) & FX.ANG_MASK
	var rad: int = def["hurt_radius"] + POLE_R + POLE_ORBIT
	f[D.F_X] = pole[0] + (rad * FX.sin_q(f[D.F_PANG]) >> 12)
	f[D.F_Z] = pole[1] + (rad * FX.cos_q(f[D.F_PANG]) >> 12)
	f[D.F_FACE] = (f[D.F_PANG] + f[D.F_PDIR] * 1024) & FX.ANG_MASK   # face along the swing
	f[D.F_Y] = _approach(f[D.F_Y], POLE_SWING_Y, POLE_SLIDE)
	f[D.F_VX] = 0
	f[D.F_VY] = 0
	f[D.F_VZ] = 0
	if f[D.F_SFRAME] < 4: return
	var a := _stick_angle(inp)
	var dir := a if a >= 0 else f[D.F_FACE]
	if _consume(f, D.IN_JUMP):
		_pole_release(f, dir, 150, def["jump_vel"])
		return
	if _consume(f, D.IN_ATTACK):
		_pole_release(f, dir, 170, 110)
		_start_move(s, p, f, def["move_index"]["air_k"])
		return
	if f[D.F_SFRAME] >= POLE_MAX:
		_pole_release(f, f[D.F_FACE], 60, 40)

static func _pole_release(f: PackedInt32Array, dir: int, h: int, v: int) -> void:
	f[D.F_FACE] = dir
	f[D.F_VX] = h * FX.sin_q(dir) >> 12
	f[D.F_VZ] = h * FX.cos_q(dir) >> 12
	f[D.F_VY] = v
	f[D.F_GROUNDED] = 0
	f[D.F_POLE] = -1
	f[D.F_POLECD] = POLE_COOLDOWN
	_set_state(f, D.S_AIR)

## Legs sweeping round a pole hit whoever they pass through (once per swing).
static func _resolve_pole_hits(s: SimState) -> void:
	var n := s.fighters.size()
	for a in n:
		var att: PackedInt32Array = s.fighters[a]
		if att[D.F_ACTIVE] == 0 or att[D.F_STATE] != D.S_POLE or att[D.F_SFRAME] < 4: continue
		var scale := _scale_q(att)
		var hx: int = att[D.F_X] + ((300 * scale >> 12) * FX.sin_q(att[D.F_FACE]) >> 12)
		var hz: int = att[D.F_Z] + ((300 * scale >> 12) * FX.cos_q(att[D.F_FACE]) >> 12)
		var hy: int = att[D.F_Y] + (700 * scale >> 12)
		var hr: int = POLE_HIT_R * scale >> 12
		for t in n:
			if t == a or _ally(s, a, t) or att[D.F_HITMASK] & (1 << t): continue
			var tgt: PackedInt32Array = s.fighters[t]
			if tgt[D.F_ACTIVE] == 0 or tgt[D.F_STATE] == D.S_KO or tgt[D.F_INVULN] > 0: continue
			if tgt[D.F_STATE] == D.S_GRABBED or _untouchable(tgt): continue
			if _sphere_hits_fighter(hx, hy, hz, hr, tgt):
				att[D.F_HITMASK] |= (1 << t)
				var dmg := POLE_HIT_DMG
				if att[D.F_PC] > 0: dmg = dmg * PC_DAMAGE_Q >> 12
				_damage(s, a, att, t, tgt, dmg, 20, 130, 170, D.HF_KNOCKDOWN, att[D.F_FACE], true)

## The item Action would pick up from where f stands (nearest in reach), or -1.
static func _pickup_target(s: SimState, f: PackedInt32Array, def: Dictionary) -> int:
	var best := -1
	var best_d := ITEM_PICK_R * ITEM_PICK_R
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_STATE] != D.IS_GROUND or it[D.I_KIND] == IK_FIRE: continue
		if it[D.I_KIND] == IK_MINE and it[D.I_USES] == MINE_ARMED: continue   # live mines stay put
		if absi(it[D.I_Y] - f[D.F_Y]) > 700: continue   # not on your level
		if it[D.I_KIND] == IK_BIGCRATE and not def.get("can_lift_heavy", false): continue   # too heavy for you
		var dx := it[D.I_X] - f[D.F_X]
		var dz := it[D.I_Z] - f[D.F_Z]
		var d2 := dx * dx + dz * dz
		var dm: Array = _solid_dims(it)
		if not dm.is_empty():   # solid things are reached from their side, not their centre
			var gap := maxi(FX.isqrt(d2) - dm[0] - int(def["hurt_radius"]) + 450, 0)   # touching it counts as 450
			d2 = gap * gap
		if d2 < best_d:
			best_d = d2
			best = i
	return best

## The walkway (a platform you can walk under) whose underside is at height y_top over (x, z), or [].
static func _ceiling_at(s: SimState, x: int, z: int, hands: int, reach: int) -> Array:
	var bm := 0 if s.objs.is_empty() else Stage.broken_mask(s)   # (a broken bridge has no underside to hang from)
	var plats: Array = Stage.layout(s)["plats"]
	for k in plats.size():
		var pl: Array = plats[k]
		if pl[5] != 0 or bm & (1 << k): continue   # only walkways you can stand under
		var top: int = Stage.top_of(s, pl)
		if hands < top - reach or hands > top + reach: continue
		if x < pl[0] + 150 or x > pl[1] - 150 or z < pl[2] + 150 or z > pl[3] - 150: continue
		return pl
	return []

## Action in mid-air with your hands up by a walkway's underside: grab on and hang.
static func _try_hang(s: SimState, f: PackedInt32Array, def: Dictionary) -> bool:
	if not Stage.has_floor(s): return false
	var hands: int = f[D.F_Y] + int(def["hurt_height"]) + 200
	var pl: Array = _ceiling_at(s, f[D.F_X], f[D.F_Z], hands, HANG_REACH)
	if pl.is_empty() or f[D.F_Y] > Stage.top_of(s, pl) - 600: return false   # (body still below it)
	_consume(f, D.IN_ACTION)
	f[D.F_Y] = Stage.top_of(s, pl) - int(def["hurt_height"]) - 200
	f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	f[D.F_GROUNDED] = 0
	f[D.F_MOVE] = -1
	_set_state(f, D.S_HANG)
	return true

## Hanging: the stick moves you hand over hand; Jump pulls you up on top, Attack lets go into a
## flying kick, Action or Down + Jump... just let go (Action / Discard). Long enough and you drop.
static func _hang_tick(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int) -> void:
	var hands: int = f[D.F_Y] + int(def["hurt_height"]) + 200
	var pl: Array = _ceiling_at(s, f[D.F_X], f[D.F_Z], hands, 60)
	if pl.is_empty() or f[D.F_SFRAME] >= HANG_MAX:
		_set_state(f, D.S_AIR)   # the walkway's gone (or your grip is)
		return
	var a := _stick_angle(inp)
	if a >= 0:
		f[D.F_FACE] = FX.turn_toward(f[D.F_FACE], a, 400)
		f[D.F_X] = clampi(f[D.F_X] + (HANG_SPEED * FX.sin_q(a) >> 12), pl[0] + 160, pl[1] - 160)
		f[D.F_Z] = clampi(f[D.F_Z] + (HANG_SPEED * FX.cos_q(a) >> 12), pl[2] + 160, pl[3] - 160)
	if f[D.F_SFRAME] < 6: return
	if _consume(f, D.IN_JUMP):
		f[D.F_Y] = Stage.top_of(s, pl)   # pull yourself up on top
		f[D.F_GROUNDED] = 1
		_set_state(f, D.S_LAND)
		return
	if _consume(f, D.IN_ATTACK):
		_set_state(f, D.S_AIR)
		_start_move(s, p, f, def["move_index"]["air_k"])
		return
	if _consume(f, D.IN_ACTION | D.IN_DISCARD):
		_set_state(f, D.S_AIR)

## Co-op attack: Action with a partner standing ready right beside you (and no foe in grabbing
## reach in front): you both launch into it, facing the nearest foe.
static func _try_coop(s: SimState, p: int, f: PackedInt32Array) -> bool:
	if s.teams != 1: return false
	if _nearest_foe_d2(s, p, f) < 1100 * 1100: return false   # (a foe right there: grab them instead)
	for q in s.fighters.size():
		if q == p or not _ally(s, p, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or not o[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND] or o[D.F_ITEM] >= 0: continue
		var dx := o[D.F_X] - f[D.F_X]
		var dz := o[D.F_Z] - f[D.F_Z]
		if dx * dx + dz * dz > 1500 * 1500 or absi(o[D.F_Y] - f[D.F_Y]) > 300: continue
		_face_nearest_foe(s, p, f, 20000)
		_face_nearest_foe(s, q, o, 20000)
		_start_item_move(s, p, f, "coop", false)
		_start_item_move(s, q, o, "coop", false)
		return true
	return false

## Team play: someone on p's side (other than p) still on their feet with life left.
static func _partner_standing(s: SimState, p: int) -> bool:
	if s.teams != 1: return false
	for q in s.fighters.size():
		if q == p or not _ally(s, p, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 1 and o[D.F_HP] > 0 and o[D.F_STATE] != D.S_KO and o[D.F_STATE] != D.S_HELP: return true
	return false

## HELP: Action next to a fallen partner gives them half your life (up to a third of theirs) and back
## up they get. True if someone was rescued.
static func _try_rescue(s: SimState, p: int, f: PackedInt32Array) -> bool:
	if s.teams != 1 or f[D.F_HP] <= HELP_GIVE_MIN: return false
	for q in s.fighters.size():
		if q == p or not _ally(s, p, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] != D.S_HELP: continue
		var dx := o[D.F_X] - f[D.F_X]
		var dz := o[D.F_Z] - f[D.F_Z]
		if dx * dx + dz * dz > HELP_R * HELP_R or absi(o[D.F_Y] - f[D.F_Y]) > 600: continue
		var give := mini(f[D.F_HP] / 2, int(FighterDB.defs[o[D.F_CHAR]]["hp"]) / 3)
		f[D.F_HP] -= give
		o[D.F_HP] = give
		_set_state(o, D.S_GETUP)
		o[D.F_INVULN] = GETUP_INVULN * 2
		f[D.F_FACE] = FX.atan2_q(dx, dz)
		f[D.F_VX] = 0; f[D.F_VZ] = 0
		return true
	return false

## Catch: Action just as something thrown at you arrives (a crate, a barrel, a bomb...): it's yours.
static func _try_catch(s: SimState, p: int, f: PackedInt32Array) -> bool:
	if f[D.F_ITEM] >= 0: return false
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_STATE] != D.IS_FLYING or it[D.I_OWNER] == p: continue
		var k: int = it[D.I_KIND]
		if not (CARGO.has(k) or k in [IK_BOMB, IK_CHEST, IK_FIREBOTTLE, IK_MINE, IK_PIE, IK_CYCLONEBOMB]): continue
		if k == IK_CYCLONEBOMB and it[D.I_USES] == CYCLONE_MARK: continue   # (a whirlwind: no catching that)
		# meteors, the boss's boulders and Power Drive rocks only burst on impact (no fuse): not catchable
		if k == IK_BOMB and (it[D.I_OWNER] < 0 or it[D.I_USES] == METEOR_MARK or it[D.I_USES] == DRIVE_ROCK): continue
		if k == IK_BIGCRATE and not def.get("can_lift_heavy", false): continue
		var dx: int = it[D.I_X] - f[D.F_X]
		var dy: int = it[D.I_Y] - (f[D.F_Y] + 900)
		var dz: int = it[D.I_Z] - f[D.F_Z]
		if dx * dx + dy * dy + dz * dz > CATCH_R * CATCH_R: continue
		if dx * it[D.I_VX] + dz * it[D.I_VZ] >= 0: continue   # only things coming at you
		_consume(f, D.IN_ACTION)
		it[D.I_STATE] = D.IS_HELD
		it[D.I_OWNER] = p
		it[D.I_VX] = 0; it[D.I_VY] = 0; it[D.I_VZ] = 0
		# a caught bomb keeps ticking (and one thrown unlit is lit now, as on a pickup), never a dud
		if (k == IK_BOMB or k == IK_CYCLONEBOMB) and it[D.I_TIMER] == 0: it[D.I_TIMER] = BOMB_FUSE
		f[D.F_ITEM] = i
		f[D.F_FACE] = FX.atan2_q(dx, dz)
		f[D.F_VX] = 0; f[D.F_VZ] = 0
		return true
	return false

static func _action_button(s: SimState, p: int, f: PackedInt32Array, def: Dictionary) -> void:
	# Holding something: throw it the way you face.
	if f[D.F_ITEM] >= 0:
		_start_item_move(s, p, f, "toss", false)
		return
	# Item in reach: pick it up (food is eaten immediately).
	var best := _pickup_target(s, f, def)
	if best >= 0:
		var it2: PackedInt32Array = s.items[best]
		if it2[D.I_KIND] == IK_FOOD:
			f[D.F_HP] = mini(f[D.F_HP] + 200, maxi(def["hp"], f[D.F_HP]))   # (never lowers a life above the base max: Iron Stomach)
			it2[D.I_STATE] = D.IS_NONE
			return
		if it2[D.I_KIND] == IK_SKATEBOARD:
			f[D.F_BUFF] = 4
			f[D.F_BUFFT] = SKATE_TICKS
			it2[D.I_STATE] = D.IS_NONE
			if p < 4: s.stat_items[p] += 1
			return
		if it2[D.I_KIND] == IK_TANK:
			it2[D.I_STATE] = D.IS_HELD
			it2[D.I_OWNER] = p
			f[D.F_ITEM] = best
			f[D.F_FACE] = it2[D.I_VX]
			f[D.F_X] = it2[D.I_X]; f[D.F_Z] = it2[D.I_Z]; f[D.F_Y] = it2[D.I_Y]
			f[D.F_VX] = 0; f[D.F_VZ] = 0
			_set_state(f, D.S_IDLE)
			return
		if it2[D.I_KIND] == IK_SPRINGBOOTS or it2[D.I_KIND] == IK_MAGNET:
			f[D.F_BUFF] = 5 if it2[D.I_KIND] == IK_SPRINGBOOTS else 6
			f[D.F_BUFFT] = SPRING_TICKS if it2[D.I_KIND] == IK_SPRINGBOOTS else MAGNET_TICKS
			it2[D.I_STATE] = D.IS_NONE
			if p < 4: s.stat_items[p] += 1
			return
		if it2[D.I_KIND] == IK_WINDCHARM or it2[D.I_KIND] == IK_FURYCHARM:
			f[D.F_BUFF] = 1 if it2[D.I_KIND] == IK_WINDCHARM else 2
			f[D.F_BUFFT] = CHARM_TICKS
			it2[D.I_STATE] = D.IS_NONE
			if p < 4: s.stat_items[p] += 1
			return
		it2[D.I_STATE] = D.IS_HELD
		it2[D.I_OWNER] = p
		f[D.F_ITEM] = best
		if it2[D.I_KIND] != IK_CANNON and p < 4: s.stat_items[p] += 1
		if (it2[D.I_KIND] == IK_BOMB or it2[D.I_KIND] == IK_CYCLONEBOMB) and it2[D.I_TIMER] == 0: it2[D.I_TIMER] = BOMB_FUSE
		if it2[D.I_KIND] == IK_CANNON:
			f[D.F_FACE] = it2[D.I_HP]
			_set_state(f, D.S_IDLE)
		return
	# Team play: a partner right beside you: the co-op attack, together
	if _try_coop(s, p, f): return
	# Opponent in reach in front: grab.
	_start_item_move(s, p, f, "grab")

## Still in this round's 3-2-1 (fighters move, nothing else does)?
static func counting_down(s: SimState) -> bool:
	return s.countdown > 0 and s.training == 0 and s.start_t < s.countdown

## Ticks from GO (negative while counting down).
static func from_go(s: SimState) -> int:
	return s.fight_timer if not counting_down(s) else s.start_t - s.countdown

## The countdown and GO: judge an Attack press (perfect / false start), and keep attacks out until GO.
static func _start_press(s: SimState, f: PackedInt32Array, inp: int) -> int:
	var t := from_go(s)
	var press: bool = inp & D.IN_ATTACK != 0 and f[D.F_PREVIN] & D.IN_ATTACK == 0
	var tj := t - s.start_shift   # (online the press arrives input-delay ticks after the player made it)
	if press and f[D.F_START] == 0 and tj >= -COUNT_STEP:
		if tj < -START_EARLY: f[D.F_START] = START_FALSE
		elif tj <= START_LATE:
			f[D.F_START] = START_PERFECT
			f[D.F_BUFF] = 1; f[D.F_BUFFT] = START_BOOST
	if t >= 0 and f[D.F_START] == START_FALSE:
		f[D.F_START] = START_STUMBLED
		if f[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND, D.S_JUMPSQUAT]:
			_set_state(f, D.S_HITSTUN)
			f[D.F_HITSTUN] = FALSE_START_STUN
			f[D.F_VX] = 0; f[D.F_VZ] = 0
	if t <= 0: inp &= ~(D.IN_ATTACK | D.IN_ACTION | D.IN_DISCARD)   # (no fighting before GO; the GO press is the start)
	return inp

static func _start_move(s: SimState, p: int, f: PackedInt32Array, idx: int) -> void:
	_set_state(f, D.S_ATTACK)
	f[D.F_MOVE] = idx
	f[D.F_HITMASK] = 0
	_auto_aim(s, p, f)
	var m := _move_def(f)
	if m["invuln"] > 0: f[D.F_INVULN] = maxi(f[D.F_INVULN], m["invuln"])

static func _start_item_move(s: SimState, p: int, f: PackedInt32Array, name: String, aim := true) -> void:
	_set_state(f, D.S_ATTACK)
	f[D.F_MOVE] = ITEM_MOVE_BASE + FighterDB.item_moves["move_index"][name]
	f[D.F_HITMASK] = 0
	if aim: _auto_aim(s, p, f)

static func _move_def(f: PackedInt32Array) -> Dictionary:
	var mi := f[D.F_MOVE]
	if mi >= ITEM_MOVE_BASE: return FighterDB.item_moves["move_list"][mi - ITEM_MOVE_BASE]
	return FighterDB.defs[f[D.F_CHAR]]["move_list"][mi]

## Soft lock-on: snap facing toward the nearest opponent roughly in front.
static func _auto_aim(s: SimState, p: int, f: PackedInt32Array) -> void:
	if f[D.F_BUFF] == 7: return   # cream in the eyes: no lock-on
	var best := -1
	var best_d := AUTO_AIM_RANGE * AUTO_AIM_RANGE
	for q in s.fighters.size():
		if q == p or _ally(s, p, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO: continue
		var dx := o[D.F_X] - f[D.F_X]
		var dz := o[D.F_Z] - f[D.F_Z]
		var d2 := dx * dx + dz * dz
		if d2 >= best_d: continue
		if absi(FX.ang_diff(f[D.F_FACE], FX.atan2_q(dx, dz))) > 1100: continue
		best_d = d2
		best = q
	var tx := 0
	var tz := 0
	if best >= 0:
		tx = s.fighters[best][D.F_X]; tz = s.fighters[best][D.F_Z]
	# gauntlet soldiers and the boss are targets too
	if Mobs.active(s):
		for i in Mobs.MAX:
			if s.mobs[Mobs.idx(i, Mobs.M_ACTIVE)] == 0 or s.mobs[Mobs.idx(i, Mobs.M_STATE)] == Mobs.MS_DOWN: continue
			var mx: int = s.mobs[Mobs.idx(i, Mobs.M_X)] - f[D.F_X]
			var mz: int = s.mobs[Mobs.idx(i, Mobs.M_Z)] - f[D.F_Z]
			var md := mx * mx + mz * mz
			if md >= best_d or absi(FX.ang_diff(f[D.F_FACE], FX.atan2_q(mx, mz))) > 1100: continue
			best_d = md; best = 100 + i
			tx = s.mobs[Mobs.idx(i, Mobs.M_X)]; tz = s.mobs[Mobs.idx(i, Mobs.M_Z)]
	if Boss.is_idol(s) and s.boss[Boss.B_STATE] != Boss.BS_DEAD:
		for h in 2:   # a resting hand in front is a target
			var hd: Array = Boss.hand(s, h)
			if hd[3] != Boss.H_REST: continue
			var hx: int = hd[0] - f[D.F_X]
			var hz: int = hd[2] - f[D.F_Z]
			var hdd := hx * hx + hz * hz
			var hreach := AUTO_AIM_RANGE + Boss.HAND_R
			if hdd < hreach * hreach and absi(FX.ang_diff(f[D.F_FACE], FX.atan2_q(hx, hz))) <= 1100 and (best < 0 or hdd < best_d):
				best = 300 + h; best_d = hdd; tx = hd[0]; tz = hd[2]
	elif Boss.active(s) and s.boss[Boss.B_STATE] != Boss.BS_DEAD:
		var bd := f[D.F_X] * f[D.F_X] + f[D.F_Z] * f[D.F_Z]
		var reach := AUTO_AIM_RANGE + Boss.R
		if bd < reach * reach and (best < 0 or bd < (Boss.R + 1500) * (Boss.R + 1500)) and absi(FX.ang_diff(f[D.F_FACE], FX.atan2_q(-f[D.F_X], -f[D.F_Z]))) <= 1100:
			best = 200; tx = 0; tz = 0
	if best >= 0:
		f[D.F_FACE] = FX.atan2_q(tx - f[D.F_X], tz - f[D.F_Z])

static func _attack_tick(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int) -> void:
	var m := _move_def(f)
	var fr := f[D.F_SFRAME]
	var is_item := f[D.F_MOVE] >= ITEM_MOVE_BASE
	# Lunge forward
	if fr <= m["lunge_frames"] and m["lunge"] != 0:
		f[D.F_VX] = m["lunge"] * FX.sin_q(f[D.F_FACE]) >> 12
		f[D.F_VZ] = m["lunge"] * FX.cos_q(f[D.F_FACE]) >> 12
	elif f[D.F_GROUNDED] == 1:
		_friction(f, 18)
	# Rising moves (an uppercut special) leave the ground on their first frame
	if fr == 1 and m.get("rise", 0) > 0 and f[D.F_GROUNDED] == 1:
		f[D.F_VY] = m["rise"]
		f[D.F_GROUNDED] = 0
	# Multi-hit moves can re-hit every 6 frames
	if m["multi"] and fr % 6 == 0: f[D.F_HITMASK] &= OBJ_BIT   # (stage objects: once per swing)
	# One-shot effects on the first active frame
	if is_item and fr == m["startup"]:
		match m["name"]:
			"shoot": _fire_bullet(s, p, f)
			"rocket": _fire_rocket(s, p, f)
			"shotgun": _fire_shotgun(s, p, f)
			"toss": _toss_item(s, p, f)
			"boomerang": _throw_boomerang(s, p, f)
			"fan": _wave_fan(s, p, f)
			"hook": _fire_hook(s, p, f)
			"drum": _beat_drum(s, p, f)
			"sword3":
				if _holding(s, f, IK_STORMBLADE): _storm_bolts(s, p, f)
			"grab": f[D.F_GRAB] = GRAB_PENDING   # caught (or not) in _resolve_grabs once everyone has thought
			"dodge", "backstep": f[D.F_INVULN] = maxi(f[D.F_INVULN], DODGE_SAFE)   # (the sidestep: safe from here)
	# a grab that caught nobody keeps reaching through its active frames, for an armoured or landing foe only
	if is_item and fr > m["startup"] and fr < m["startup"] + m["active"] and f[D.F_GRAB] == -1 and (int(m["mk"]) & FighterDB.MK_GRAB):
		f[D.F_GRAB] = GRAB_PENDING
	if not is_item and (int(m["mk"]) & FighterDB.MK_DRIVE) and fr == m["startup"]:
		_fire_drive(s, p, f, def)
	if is_item and m.get("wears", false) and fr == m["startup"] + m["active"]:
		_use_up(s, f)   # the swing is over: one use of the weapon gone
	if f[D.F_STATE] != D.S_ATTACK: return
	# Chains: a buffered P/K after chain_from links into the next move
	var chain: Dictionary = m["chain"]
	# (never on the first active frame: hits are resolved after everyone thinks, so a chain taken there replaced
	# the swing before it could land: mashed sword slashes never hit)
	if not chain.is_empty() and fr >= m["chain_from"] and fr > m["startup"]:
		for key in ["P"]:
			var bit := D.IN_ATTACK
			if chain.has(key) and (f[D.F_BUFFER] & bit) and (f[D.F_BUFFER] & D.IN_JUMP) == 0:
				_consume(f, bit)
				var nxt: String = chain[key]
				if is_item and m.get("wears", false) and fr < m["startup"] + m["active"]:
					_use_up(s, f)   # (cut short into the next swing: it still costs a use, or mashing never wore a sword out)
					if f[D.F_ITEM] < 0:   # that was its last use: no next swing
						_set_state(f, D.S_IDLE if f[D.F_GROUNDED] == 1 else D.S_AIR)
						return
				if is_item:
					_start_item_move(s, p, f, nxt)
				else:
					_start_move(s, p, f, def["move_index"][nxt])
				return
	# Air moves end on landing
	if m["air"] and f[D.F_GROUNDED] == 1 and fr > 2:
		var whiffed: bool = f[D.F_HITMASK] == 0 and not is_item and int(m["damage"]) > 0
		f[D.F_MOVE] = -1
		_set_state(f, D.S_LAND)
		if whiffed: f[D.F_LANDLAG] = AIR_WHIFF_LAND   # it hit nobody: a longer, punishable landing
		return
	if fr >= m["total"]:
		f[D.F_MOVE] = -1
		_set_state(f, D.S_IDLE if f[D.F_GROUNDED] == 1 else D.S_AIR)

## Grabs whose catch frame came up this tick (F_GRAB == GRAB_PENDING), settled together after everyone
## has thought, so seat order never decides who gets hold of whom:
## - someone grabbed this tick loses their own grab (caught mid-reach), so two fighters grabbing each
##   other on the same tick both miss and bounce apart (a clash); a ring of three all miss too;
## - two grabbers reaching for the same fighter: the nearer one gets hold; equally near, neither does.
static func _resolve_grabs(s: SimState) -> void:
	var n := s.fighters.size()
	var tg := PackedInt32Array()
	tg.resize(n)
	tg.fill(-1)
	var any := false
	for p in n:
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_GRAB] != GRAB_PENDING: continue
		f[D.F_GRAB] = -1
		if f[D.F_ACTIVE] == 0 or f[D.F_STATE] != D.S_ATTACK or f[D.F_MOVE] < ITEM_MOVE_BASE: continue
		if (int(_move_def(f)["mk"]) & FighterDB.MK_GRAB) == 0: continue
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		tg[p] = _grab_target(s, p, f, def, f[D.F_SFRAME] > int(_move_def(f)["startup"]))
		if tg[p] >= 0: any = true
	if not any: return
	var caught := PackedInt32Array()   # how many grabs reach for each fighter
	caught.resize(n)
	caught.fill(0)
	for p in n:
		if tg[p] >= 0: caught[tg[p]] += 1
	for p in n:
		var q := tg[p]
		if q > p and tg[q] == p: _grab_clash(s, p, q)
	for p in n:
		var q := tg[p]
		if q < 0 or caught[p] > 0: continue   # being grabbed themselves: this grab misses
		var f: PackedInt32Array = s.fighters[p]
		var o: PackedInt32Array = s.fighters[q]
		var wins := true
		if caught[q] > 1:
			var d2 := _d2_xz(f, o)
			for g in n:
				if g == p or tg[g] != q or caught[g] > 0: continue
				if _d2_xz(s.fighters[g], o) <= d2: wins = false
		if wins: _grab_apply(s, p, f, q, o)

static func _d2_xz(a: PackedInt32Array, b: PackedInt32Array) -> int:
	var dx := b[D.F_X] - a[D.F_X]
	var dz := b[D.F_Z] - a[D.F_Z]
	return dx * dx + dz * dz

## Two fighters grabbed each other on the same tick: neither gets hold; both are pushed apart, equally,
## and finish their (missed) grab.
static func _grab_clash(s: SimState, p: int, q: int) -> void:
	var a: PackedInt32Array = s.fighters[p]
	var b: PackedInt32Array = s.fighters[q]
	var dx := b[D.F_X] - a[D.F_X]
	var dz := b[D.F_Z] - a[D.F_Z]
	if dx == 0 and dz == 0:
		dx = FX.sin_q(a[D.F_FACE])
		dz = FX.cos_q(a[D.F_FACE])
		if dx == 0 and dz == 0: dx = 1
	var d := maxi(FX.isqrt(dx * dx + dz * dz), 1)
	var vx := dx * GRAB_CLASH_PUSH / d
	var vz := dz * GRAB_CLASH_PUSH / d
	a[D.F_VX] = -vx
	a[D.F_VZ] = -vz
	b[D.F_VX] = vx
	b[D.F_VZ] = vz

static func _grab_apply(s: SimState, p: int, f: PackedInt32Array, q: int, o: PackedInt32Array) -> void:
	f[D.F_GRAB] = q
	_set_state(f, D.S_GRABBING)
	_drop_item(s, q, o)
	o[D.F_MOVE] = -1
	_set_state(o, D.S_GRABBED)
	o[D.F_VX] = 0
	o[D.F_VZ] = 0

## A foe a grab is meant for: in the startup or active frames of an armoured move (armour shrugs off blows, not
## throws), or stuck in the landing of an air attack that hit nobody.
static func grab_bait(o: PackedInt32Array) -> bool:
	if o[D.F_STATE] == D.S_LAND: return o[D.F_LANDLAG] > 0 and o[D.F_SFRAME] < LAND_TICKS + o[D.F_LANDLAG]
	if o[D.F_STATE] != D.S_ATTACK or o[D.F_MOVE] < 0: return false
	var m := _move_def(o)
	return m["armor"] and o[D.F_SFRAME] < int(m["startup"]) + int(m["active"])

## True while fighter f is winding up a grab (before its catch frame): armoured blows pass through it then, so
## the grab can catch the armoured fighter instead of being swatted mid-reach.
static func _grab_starting(f: PackedInt32Array) -> bool:
	if f[D.F_STATE] != D.S_ATTACK or f[D.F_MOVE] < ITEM_MOVE_BASE: return false
	var m := _move_def(f)
	return (int(m["mk"]) & FighterDB.MK_GRAB) != 0 and f[D.F_SFRAME] <= int(m["startup"])

## The fighter p's grab would catch right now (first in seat order that's in reach), or -1. late: past the
## grab's catch frame, when only grab_bait foes can still be caught.
static func _grab_target(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, late: bool = false) -> int:
	var rng_: int = def["grab_range"]
	for q in s.fighters.size():
		if q == p or _ally(s, p, q): continue
		var o: PackedInt32Array = s.fighters[q]
		if o[D.F_ACTIVE] == 0: continue
		var ost := o[D.F_STATE]
		if ost in [D.S_KO, D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_GRABBED, D.S_PCHANGE_IN]: continue
		if o[D.F_INVULN] > 0 or o[D.F_GROUNDED] == 0: continue
		if o[D.F_PC] > 0 and o[D.F_POW] >= PC_THROWABLE: continue   # Clobber Mode: throwable only once the gauge is low
		if absi(o[D.F_Y] - f[D.F_Y]) > 500: continue
		var dx := o[D.F_X] - f[D.F_X]
		var dz := o[D.F_Z] - f[D.F_Z]
		# a wider body stands further off (bodies are pushed apart), so reach covers the difference;
		# without this a small fighter could never grab a big one standing still
		var reach := rng_ + maxi(0, FighterDB.hurt_r[o[D.F_CHAR]] - def["hurt_radius"])
		var bait := grab_bait(o)
		if late and not bait: continue
		if bait: reach = reach * GRAB_ARMOR_Q >> 12
		if dx * dx + dz * dz > reach * reach: continue
		if absi(FX.ang_diff(f[D.F_FACE], FX.atan2_q(dx, dz))) > (GRAB_ARMOR_ARC if bait else 700): continue
		return q
	return -1

## [radius, height] of a solid object lying on the ground (crates, barrels, big crates, chests), or [].
static func _solid_dims(it: PackedInt32Array) -> Array:
	var k: int = it[D.I_KIND]
	if k == IK_TANK and (it[D.I_STATE] == D.IS_GROUND or it[D.I_STATE] == D.IS_HELD): return [TANK_R, TANK_H]
	if it[D.I_STATE] != D.IS_GROUND or it[D.I_VY] < -50: return []   # (not while it's still dropping)
	if CARGO.has(k): return [CARGO[k][1], CARGO[k][2]]
	if k == IK_CHEST: return SOLID_CHEST
	return []

## _solid_dims without the Array (hot: every fighter and item checks every item each tick): radius << 16 | height,
## or -1 for nothing solid.
static func _solid_rh(it: PackedInt32Array) -> int:
	var k: int = it[D.I_KIND]
	var st: int = it[D.I_STATE]
	if k == IK_TANK and (st == D.IS_GROUND or st == D.IS_HELD): return TANK_R << 16 | TANK_H
	if st != D.IS_GROUND or it[D.I_VY] < -50: return -1
	if k == IK_CRATE or k == IK_BARREL or k == IK_BIGCRATE:
		var c: Array = CARGO[k]
		return c[1] << 16 | c[2]
	if k == IK_CHEST: return SOLID_CHEST[0] << 16 | SOLID_CHEST[1]
	return -1

# Solid items (_solid_rh) listed once per step for the fighter physics pass (_solids_list): index, x, y, z,
# radius, height, in item order. Only used while _sc_on (inside step(), while no item moves).
static var _sc_on := false
static var _sc_n := 0
static var _sc := PackedInt32Array()

static func _solids_list(s: SimState) -> void:
	var items := s.items
	var out := PackedInt32Array()
	out.resize(items.size() * 6)
	var n := 0
	for ii in items.size():
		var it: PackedInt32Array = items[ii]
		if it[D.I_STATE] == D.IS_NONE: continue
		var rh := _solid_rh(it)
		if rh < 0: continue
		var o := n * 6
		out[o] = ii
		out[o + 1] = it[D.I_X]
		out[o + 2] = it[D.I_Y]
		out[o + 3] = it[D.I_Z]
		out[o + 4] = rh >> 16
		out[o + 5] = rh & 0xFFFF
		n += 1
	_sc = out
	_sc_n = n
	_sc_on = true

## Highest top of a solid object on the ground that (x, z) stands over, at or below from_y; 0 if none.
static func _cargo_top_below(s: SimState, x: int, z: int, from_y: int, skip: int = -1) -> int:
	var best := 0
	if _sc_on:
		var sc := _sc
		for j in _sc_n:
			var o := j * 6
			if sc[o] == skip: continue
			var top: int = sc[o + 2] + sc[o + 5]
			if top > from_y or top <= best: continue
			var dx: int = x - sc[o + 1]
			var dz: int = z - sc[o + 3]
			var rr: int = sc[o + 4]
			if dx * dx + dz * dz <= rr * rr: best = top
		return best
	var items := s.items
	for ii in items.size():
		if ii == skip: continue
		var it: PackedInt32Array = items[ii]
		if it[D.I_STATE] == D.IS_NONE: continue
		var rh := _solid_rh(it)
		if rh < 0: continue
		var top: int = it[D.I_Y] + (rh & 0xFFFF)
		if top > from_y or top <= best: continue
		var dx: int = x - it[D.I_X]
		var dz: int = z - it[D.I_Z]
		var rr := rh >> 16
		if dx * dx + dz * dz <= rr * rr: best = top
	return best

## Push fighter f (body radius r) out of any solid object on the ground it's beside and below the top of.
static func _push_out_of_cargo(s: SimState, f: PackedInt32Array, r: int) -> void:
	if _sc_on:
		var sc := _sc
		var held := f[D.F_ITEM]
		for j in _sc_n:
			var o := j * 6
			if sc[o] == held: continue   # (the tank you're driving)
			var iy: int = sc[o + 2]
			if f[D.F_Y] >= iy + sc[o + 5] - 40 or f[D.F_Y] + 1600 < iy: continue
			var ix: int = sc[o + 1]
			var iz: int = sc[o + 3]
			var dx: int = f[D.F_X] - ix
			var dz: int = f[D.F_Z] - iz
			var mind: int = r + sc[o + 4]
			var d2 := dx * dx + dz * dz
			if d2 >= mind * mind: continue
			if d2 == 0:
				dx = FX.sin_q(f[D.F_FACE]) >> 4; dz = FX.cos_q(f[D.F_FACE]) >> 4   # dead centre: step back the way we came
				if dx == 0 and dz == 0: dx = 1
				d2 = dx * dx + dz * dz
				dx = -dx; dz = -dz
			var d := maxi(FX.isqrt(d2), 1)
			f[D.F_X] = ix + dx * mind / d
			f[D.F_Z] = iz + dz * mind / d
		return
	var items := s.items
	for ii in items.size():
		if ii == f[D.F_ITEM]: continue   # (the tank you're driving)
		var it: PackedInt32Array = items[ii]
		if it[D.I_STATE] == D.IS_NONE: continue
		var rh := _solid_rh(it)
		if rh < 0: continue
		if f[D.F_Y] >= it[D.I_Y] + (rh & 0xFFFF) - 40 or f[D.F_Y] + 1600 < it[D.I_Y]: continue
		var dx: int = f[D.F_X] - it[D.I_X]
		var dz: int = f[D.F_Z] - it[D.I_Z]
		var mind: int = r + (rh >> 16)
		var d2 := dx * dx + dz * dz
		if d2 >= mind * mind: continue
		if d2 == 0:
			dx = FX.sin_q(f[D.F_FACE]) >> 4; dz = FX.cos_q(f[D.F_FACE]) >> 4   # dead centre: step back the way we came
			if dx == 0 and dz == 0: dx = 1
			d2 = dx * dx + dz * dz
			dx = -dx; dz = -dz
		var d := maxi(FX.isqrt(d2), 1)
		f[D.F_X] = it[D.I_X] + dx * mind / d
		f[D.F_Z] = it[D.I_Z] + dz * mind / d

## True while some active fighter holds fighter p: grabbing it, or in the throw that follows.
static func _held_by_someone(s: SimState, p: int) -> bool:
	for q in s.fighters.size():
		if q == p: continue
		var g: PackedInt32Array = s.fighters[q]
		if g[D.F_ACTIVE] == 1 and g[D.F_GRAB] == p and g[D.F_STATE] in [D.S_GRABBING, D.S_ATTACK]: return true
	return false

static func _grab_tick(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, pressed: int) -> void:
	var q := f[D.F_GRAB]
	if q < 0:
		_set_state(f, D.S_IDLE)
		return
	var o: PackedInt32Array = s.fighters[q]
	if o[D.F_STATE] != D.S_GRABBED:
		# knocked out of our hands (a shot, a blast, a thrown crate, a soldier...): let go, don't pin them
		f[D.F_GRAB] = -1
		_set_state(f, D.S_IDLE if f[D.F_GROUNDED] == 1 else D.S_AIR)
		return
	# keep the victim in front
	o[D.F_X] = f[D.F_X] + (700 * FX.sin_q(f[D.F_FACE]) >> 12)
	o[D.F_Z] = f[D.F_Z] + (700 * FX.cos_q(f[D.F_FACE]) >> 12)
	o[D.F_FACE] = (f[D.F_FACE] + 2048) & FX.ANG_MASK
	_wall_clamp(s, o)   # held out over a wall, a pole or a block: kept on this side of it
	var go := f[D.F_SFRAME] >= GRAB_HOLD_MAX or (f[D.F_SFRAME] > 6 and (pressed & (D.IN_ATTACK | D.IN_ACTION)))
	if go:
		_start_move(s, p, f, def["move_index"]["throw"])
		# the throw's hitbox connects with the held victim on its active frame
		f[D.F_GRAB] = q

static func _fighter_physics(s: SimState, p: int, f: PackedInt32Array) -> void:
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	var st := f[D.F_STATE]
	if st == D.S_GRABBED:
		_wall_clamp(s, f)   # placed by the grabber, not moved here: still never inside a wall, pole or block
		return
	if st == D.S_POLE or st == D.S_HANG or st == D.S_ZIP or st == D.S_MAGNET: return
	if f[D.F_GHOST] > 0: return   # a ghost floats where _ghost_tick puts it
	var floor_on := Stage.has_floor(s)
	if f[D.F_GROUNDED] == 0:
		if floor_on:
			# LOW GRAVITY floats jumps and falls; a fighter knocked flying keeps normal gravity (launches stay in shot)
			if s.stage_phase == Stage.PH_AQUA and st != D.S_LAUNCHED and Stage.floaty(s, f[D.F_Y]):   # (in the flooded aquarium's water, or just over it)
				f[D.F_VY] -= maxi(int(def["gravity"]) * Stage.WADE_GRAV_Q >> 12, 1)
			else:
				f[D.F_VY] -= def["gravity"] if s.mutators & MUT_LOW_GRAVITY == 0 or st == D.S_LAUNCHED else maxi(int(def["gravity"]) * LOW_GRAV_Q >> 12, 1)
			if f[D.F_VY] < -420: f[D.F_VY] = -420
			# holding Jump with an umbrella: float down slowly
			if f[D.F_VY] < UMBRELLA_FALL and (f[D.F_PREVIN] & D.IN_JUMP) and (st == D.S_AIR or st == D.S_ATTACK) and _holding(s, f, IK_UMBRELLA):
				f[D.F_VY] = UMBRELLA_FALL
		else:
			f[D.F_VY] = maxi(f[D.F_VY] - Stage.FALL_GRAVITY, Stage.FALL_TERMINAL)
	var prev_y := f[D.F_Y]
	f[D.F_X] += f[D.F_VX]
	f[D.F_Y] += f[D.F_VY]
	f[D.F_Z] += f[D.F_VZ]
	if f[D.F_GROUNDED] == 1 and (f[D.F_Y] == 0 or s.stage_phase == Stage.PH_RAIL or (s.stage_phase == Stage.PH_SHIP and Stage.heel_state(s) == 2)) and Stage.floor_pushes(s):   # carried along by a conveyor belt or a wave (a train's jolt, a ship's heel: on the roofs too)
		var bp: Array = Stage.floor_push(s, f[D.F_X], f[D.F_Z])
		f[D.F_X] += bp[0]
		f[D.F_Z] += bp[1]
	var r: int = def["hurt_radius"]
	# floor / platforms: land on the highest surface we were above last tick
	var skip := f[D.F_DROPY] if f[D.F_DROP] > 0 else -1
	var from_y := maxi(prev_y, f[D.F_Y]) + STEP_UP
	var surf := Stage.surface_below(s, f[D.F_X], f[D.F_Z], from_y, skip)
	surf = maxi(surf, _cargo_top_below(s, f[D.F_X], f[D.F_Z], from_y, f[D.F_ITEM]))   # stand on crates and barrels
	if f[D.F_GROUNDED] == 1 and f[D.F_Y] > surf and f[D.F_Y] - surf <= FLOOR_SNAP and f[D.F_VY] <= 0:
		f[D.F_Y] = surf   # ride a descending lift instead of hopping off it
	if f[D.F_Y] <= surf and f[D.F_VY] <= 0:
		f[D.F_Y] = surf
		if f[D.F_GROUNDED] == 0:
			f[D.F_GROUNDED] = 1
			f[D.F_VY] = 0
			f[D.F_AIRJUMPS] = def["air_jumps"]
			if st == D.S_LAUNCHED:
				# small bounce friction on landing
				f[D.F_VX] = f[D.F_VX] / 3
				f[D.F_VZ] = f[D.F_VZ] / 3
	elif f[D.F_GROUNDED] == 1 and f[D.F_Y] > surf:
		f[D.F_GROUNDED] = 0   # walked off an edge
	# grab a ledge you jumped up to and pull yourself onto it
	if f[D.F_GROUNDED] == 0 and st == D.S_AIR and f[D.F_VY] <= 150 and floor_on:
		var lg: Array = Stage.ledge_grab(s, f[D.F_X], f[D.F_Y], f[D.F_Z], f[D.F_VX], f[D.F_VZ], r)
		if not lg.is_empty():
			f[D.F_Y] = lg[0]
			f[D.F_X] = lg[1]
			f[D.F_Z] = lg[2]
			f[D.F_VY] = 0
			f[D.F_VX] = f[D.F_VX] / 2
			f[D.F_VZ] = f[D.F_VZ] / 2
			f[D.F_GROUNDED] = 1
			_set_state(f, D.S_LAND)
	# blocks you can't walk into (after landing, so falling onto a block's top lands instead)
	if Stage.inside_solid(s, f[D.F_X], f[D.F_Y], f[D.F_Z], r):
		var xz: Array = Stage.push_out_of_solids(s, f[D.F_X], f[D.F_Y], f[D.F_Z], r)
		f[D.F_X] = xz[0]
		f[D.F_Z] = xz[1]
	_push_out_of_cargo(s, f, r)   # crates, barrels and chests lying around are solid too
	if Stage.has_bumpers(s): _push_out_of_bumpers(f, r)   # (Clawtrap Arcade's round bumpers; before the walls, which win)
	# skydiving: gentle fall, updraft keeps everyone in the fight band
	if not floor_on:
		if f[D.F_Y] < Stage.FALL_FLOOR_Y: f[D.F_VY] = maxi(f[D.F_VY] + 18, -10)
		if f[D.F_Y] > Stage.FALL_CEIL_Y: f[D.F_VY] = mini(f[D.F_VY], 0)
	# arena walls
	var lim := Stage.half(s) - r
	if f[D.F_X] > lim: f[D.F_X] = lim; f[D.F_VX] = mini(f[D.F_VX], 0)
	if f[D.F_X] < -lim: f[D.F_X] = -lim; f[D.F_VX] = maxi(f[D.F_VX], 0)
	if f[D.F_Z] > lim: f[D.F_Z] = lim; f[D.F_VZ] = mini(f[D.F_VZ], 0)
	if f[D.F_Z] < -lim: f[D.F_Z] = -lim; f[D.F_VZ] = maxi(f[D.F_VZ], 0)
	# the boss's body is solid
	if s.boss.size() == Boss.B_SIZE:   # (Boss.active)
		var bxz: Array = Boss.push_out(s, f[D.F_X], f[D.F_Z], r)
		f[D.F_X] = bxz[0]
		f[D.F_Z] = bxz[1]
	# ...but the walls win: being shoved out of the boss next to a wall mustn't push anyone through it
	f[D.F_X] = clampi(f[D.F_X], -lim, lim)
	f[D.F_Z] = clampi(f[D.F_Z], -lim, lim)
	# poles (solid cylinders)
	var pxs := Stage.pole_xs(s)
	var pzs := Stage.pole_zs(s)
	for k in pxs.size():
		var dx: int = f[D.F_X] - pxs[k]
		var dz: int = f[D.F_Z] - pzs[k]
		var min_d := r + POLE_R
		var d2 := dx * dx + dz * dz
		if d2 < min_d * min_d and d2 > 0:
			var d := FX.isqrt(d2)
			f[D.F_X] = pxs[k] + dx * min_d / d
			f[D.F_Z] = pzs[k] + dz * min_d / d

static func _on_walkway(s: SimState, f: PackedInt32Array) -> bool:
	for p in Stage.layout(s)["plats"]:
		if p[5] == 0 and p[4] == f[D.F_Y] and f[D.F_X] >= p[0] and f[D.F_X] <= p[1] and f[D.F_Z] >= p[2] and f[D.F_Z] <= p[3]:
			return true
	return false

## Keep fighter f out of the stage's blocks, solid cargo and poles and inside the arena walls (the walls
## last, so nothing pushes anyone through them). Used after anything moves a fighter outside
## _fighter_physics: bodies pushed apart, a grabbed victim held out in front.
static func _wall_clamp(s: SimState, f: PackedInt32Array) -> void:
	var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
	var st := f[D.F_STATE]
	if st != D.S_HANG and st != D.S_ZIP and st != D.S_MAGNET:
		if Stage.inside_solid(s, f[D.F_X], f[D.F_Y], f[D.F_Z], r):
			var xz: Array = Stage.push_out_of_solids(s, f[D.F_X], f[D.F_Y], f[D.F_Z], r)
			f[D.F_X] = xz[0]
			f[D.F_Z] = xz[1]
		_push_out_of_cargo(s, f, r)
		if Stage.has_bumpers(s): _push_out_of_bumpers(f, r)
	if st != D.S_POLE and st != D.S_ZIP and st != D.S_MAGNET:
		var pxs := Stage.pole_xs(s)
		var pzs := Stage.pole_zs(s)
		for k in pxs.size():
			var dx: int = f[D.F_X] - pxs[k]
			var dz: int = f[D.F_Z] - pzs[k]
			var min_d := r + POLE_R
			var d2 := dx * dx + dz * dz
			if d2 < min_d * min_d and d2 > 0:
				var d := FX.isqrt(d2)
				f[D.F_X] = pxs[k] + dx * min_d / d
				f[D.F_Z] = pzs[k] + dz * min_d / d
	var lim := Stage.half(s) - r
	f[D.F_X] = clampi(f[D.F_X], -lim, lim)
	f[D.F_Z] = clampi(f[D.F_Z], -lim, lim)

static func _push_apart(s: SimState) -> void:
	var n := s.fighters.size()
	var moved := PackedByteArray()
	moved.resize(n)
	moved.fill(0)
	for a in n:
		var fa: PackedInt32Array = s.fighters[a]
		var sa := fa[D.F_STATE]
		if fa[D.F_ACTIVE] == 0 or sa == D.S_KO or sa == D.S_GRABBED or sa == D.S_MAGNET: continue
		var ra: int = FighterDB.hurt_r[fa[D.F_CHAR]]
		for b in range(a + 1, n):
			var fb: PackedInt32Array = s.fighters[b]
			var sb := fb[D.F_STATE]
			if fb[D.F_ACTIVE] == 0 or sb == D.S_KO or sb == D.S_GRABBED or sb == D.S_MAGNET: continue
			if absi(fa[D.F_Y] - fb[D.F_Y]) > 1200: continue
			var rb: int = FighterDB.hurt_r[fb[D.F_CHAR]]
			var dx := fb[D.F_X] - fa[D.F_X]
			var dz := fb[D.F_Z] - fa[D.F_Z]
			var min_d := ra + rb
			var d2 := dx * dx + dz * dz
			if d2 >= min_d * min_d: continue
			var d := FX.isqrt(d2)
			if d == 0:
				dx = 1
				d = 1
			var push := (min_d - d) / 2 + 1
			fa[D.F_X] -= dx * push / d
			fa[D.F_Z] -= dz * push / d
			fb[D.F_X] += dx * push / d
			fb[D.F_Z] += dz * push / d
			moved[a] = 1
			moved[b] = 1
	# being shoved mustn't put anyone through a wall, a pole or a block (physics already ran this tick)
	for p in n:
		if moved[p] == 1: _wall_clamp(s, s.fighters[p])

# =====================================================================
# Hits
## Blows between fighters are settled in two passes so seat order never decides a trade: first every
## swing's victims are found against everyone as they stand at the start of the pass, then all those
## blows land (in seat order). Two fighters who hit each other on the same tick both take their hit.
## _resolve_hits' blows found this tick, as flat records of HB_N ints: attacker, target, damage, direction,
## SWING_* flags (the move rides in _hb_m). Reused every tick (cleared on entry; nothing nests).
const HB_N := 5
static var _hb := PackedInt32Array()
static var _hb_m: Array = []

static func _resolve_hits(s: SimState) -> void:
	var n := s.fighters.size()
	var nb := 0
	for a in n:
		var att: PackedInt32Array = s.fighters[a]
		if att[D.F_ACTIVE] == 0 or att[D.F_STATE] != D.S_ATTACK: continue
		var m := _move_def(att)
		var fr := att[D.F_SFRAME]
		var st: int = m["startup"]
		if fr < st or fr >= st + int(m["active"]): continue
		var hit: Dictionary = m["hit"]
		if hit["r"] <= 0: continue
		var mk: int = m["mk"]
		var is_throw := (mk & FighterDB.MK_THROW) != 0
		var scale := _scale_q(att)
		var hx: int = att[D.F_X] + ((hit["fwd"] * scale >> 12) * FX.sin_q(att[D.F_FACE]) >> 12)
		var hz: int = att[D.F_Z] + ((hit["fwd"] * scale >> 12) * FX.cos_q(att[D.F_FACE]) >> 12)
		var hy: int = att[D.F_Y] + (hit["up"] * scale >> 12)
		var hr: int = hit["r"] * scale >> 12
		var dmg := _melee_dmg(att, m)
		var sw := _swing_flags(s, att, m)
		var armor: bool = m["armor"]
		for t in n:
			if t == a or _ally(s, a, t): continue
			if att[D.F_HITMASK] & (1 << t): continue
			var tgt: PackedInt32Array = s.fighters[t]
			if tgt[D.F_ACTIVE] == 0 or tgt[D.F_STATE] == D.S_KO: continue
			if tgt[D.F_INVULN] > 0: continue
			# the throw only hits the person being thrown; others can't be thrown
			if is_throw and att[D.F_GRAB] != t: continue
			if tgt[D.F_STATE] == D.S_GRABBED and not is_throw: continue
			if _untouchable(tgt) and not is_throw: continue   # lying down, or juggled to the cap
			if armor and _grab_starting(tgt): continue   # armour doesn't swat a grab mid-reach (grabs beat armour)
			if _sphere_hits_fighter(hx, hy, hz, hr, tgt):
				var k := nb * HB_N
				if _hb.size() < k + HB_N: _hb.resize(k + HB_N)
				_hb[k] = a; _hb[k + 1] = t; _hb[k + 2] = dmg; _hb[k + 3] = att[D.F_FACE]; _hb[k + 4] = sw
				if _hb_m.size() <= nb: _hb_m.resize(nb + 1)
				_hb_m[nb] = m
				nb += 1
		if is_throw:
			if fr == st + int(m["active"]) - 1:
				att[D.F_GRAB] = -1
			continue
		# blows land on the boss too (once per swing)
		if not (att[D.F_HITMASK] & Boss.HIT_BIT) and Boss.touches(s, hx, hy, hz, hr):
			att[D.F_HITMASK] |= Boss.HIT_BIT
			var bd: int = m["damage"]
			if m["multi"]: bd = bd / maxi(1, (m["active"] + 5) / 6)
			if att[D.F_PC] > 0 and (mk & FighterDB.MK_FUSION) == 0: bd = bd * PC_DAMAGE_Q >> 12
			Boss.hurt(s, bd)
			att[D.F_HITSTOP] = maxi(att[D.F_HITSTOP], mini(HITSTOP_BASE + bd / 18, 12))
		# ... and on the gauntlet's soldiers (each once per swing)
		if Mobs.active(s):
			var mi := Mobs.touched(s, hx, hy, hz, hr, att[D.F_HITMASK])
			while mi >= 0:
				att[D.F_HITMASK] |= 1 << (Mobs.HIT_BIT_BASE + mi)
				var md: int = m["damage"]
				if m["multi"]: md = md / maxi(1, (m["active"] + 5) / 6)
				if att[D.F_PC] > 0 and (mk & FighterDB.MK_FUSION) == 0: md = md * PC_DAMAGE_Q >> 12
				Mobs.hurt(s, mi, md, att[D.F_FACE], 60 + m["kb_fwd"])
				att[D.F_HITSTOP] = maxi(att[D.F_HITSTOP], mini(HITSTOP_BASE + md / 18, 10))
				mi = Mobs.touched(s, hx, hy, hz, hr, att[D.F_HITMASK])
		# any strike also bursts a treasure chest it touches
		var ci := _chest_at(s, hx, hy, hz, hr)
		while ci >= 0:
			_open_chest(s, ci)
			ci = _chest_at(s, hx, hy, hz, hr)
		_hit_slot(s, a, hx, hy, hz, hr)
		# ... and the stage's switches and breakable bridges (all it touches, once per swing)
		if not s.objs.is_empty() and (att[D.F_HITMASK] & OBJ_BIT) == 0 and _hit_objs(s, a, hx, hy, hz, hr, 2 if m["damage"] >= 100 else 1):
			att[D.F_HITMASK] |= OBJ_BIT
		if (att[D.F_HITMASK] & CARGO_BIT) == 0:
			var cg := _cargo_at(s, hx, hy, hz, hr)
			if cg >= 0:
				att[D.F_HITMASK] |= CARGO_BIT
				_hurt_cargo(s, cg, 2 if m["damage"] >= 100 else 1)
	# second pass: land them all, even on an attacker already hit this tick (a trade)
	for i in nb:
		var k := i * HB_N
		var a := _hb[k]
		var t := _hb[k + 1]
		var att: PackedInt32Array = s.fighters[a]
		var tgt: PackedInt32Array = s.fighters[t]
		var m: Dictionary = _hb_m[i]
		_hb_m[i] = null
		att[D.F_HITMASK] |= (1 << t)
		_apply_hit(s, a, att, t, tgt, m, _hb[k + 2], _hb[k + 3], _hb[k + 4])

## First piece of cargo on the deck whose body touches sphere (x, y, z, r), or -1.
static func _cargo_at(s: SimState, x: int, y: int, z: int, r: int) -> int:
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_STATE] != D.IS_GROUND or not CARGO.has(it[D.I_KIND]): continue
		var c: Array = CARGO[it[D.I_KIND]]
		var dx := x - it[D.I_X]
		var dy := y - clampi(y, it[D.I_Y] + c[1] / 2, it[D.I_Y] + c[2] - c[1] / 2)
		var dz := z - it[D.I_Z]
		var rr: int = r + c[1]
		if dx * dx + dy * dy + dz * dz <= rr * rr: return i
	return -1

## Knock `n` hits off a piece of cargo; when it breaks, maybe something pops out.
static func _hurt_cargo(s: SimState, i: int, n: int) -> void:
	var it: PackedInt32Array = s.items[i]
	it[D.I_HP] -= n
	if it[D.I_HP] > 0: return
	it[D.I_STATE] = D.IS_NONE
	var roll := FX.rng_next(s.rng)
	if roll % 100 >= CARGO_DROP_CHANCE: return
	var total := 0
	for c in CARGO_CONTENTS: total += c[1]
	var pick := (roll >> 8) % total
	var kind: int = CARGO_CONTENTS[0][0]
	for c in CARGO_CONTENTS:
		if pick < c[1]:
			kind = c[0]
			break
		pick -= c[1]
	var j := _spawn_item(s, kind, it[D.I_X], it[D.I_Y] + 1, it[D.I_Z])
	s.items[j][D.I_VY] = 100

## First treasure chest lying around whose body touches sphere (x, y, z, r), or -1.
static func _chest_at(s: SimState, x: int, y: int, z: int, r: int) -> int:
	for i in s.items.size():
		var ch: PackedInt32Array = s.items[i]
		if ch[D.I_KIND] != IK_CHEST or ch[D.I_STATE] != D.IS_GROUND: continue
		var dx := x - ch[D.I_X]
		var dy := y - clampi(y, ch[D.I_Y] + 250, ch[D.I_Y] + 550)   # chest body: a short upright capsule
		var dz := z - ch[D.I_Z]
		var rr := r + CHEST_HIT_R
		if dx * dx + dy * dy + dz * dz <= rr * rr: return i
	return -1

static func _scale_q(f: PackedInt32Array) -> int:
	if f[D.F_PC] > 0: return FighterDB.pc_scale[f[D.F_CHAR]]
	return FX.ONE

## Out of reach of blows, shots and blasts: lying on the floor (S_DOWN; getting up is covered by
## GETUP_INVULN), or flying after being knocked back up JUGGLE_MAX times. Throws and the stage's own
## hazards decide for themselves.
static func _untouchable(t: PackedInt32Array) -> bool:
	if t[D.F_STATE] == D.S_DOWN or t[D.F_STATE] == D.S_MAGNET: return true   # (up on a crane's magnet: out of reach till it drops them)
	return t[D.F_STATE] == D.S_LAUNCHED and t[D.F_JUGGLE] >= JUGGLE_MAX

## A fighter's own special (sp1, sp2...) or Power Fusion in progress. Item moves don't count, even
## ones whose names start the same way ("spear1").
static func _doing_special(f: PackedInt32Array) -> bool:
	if f[D.F_STATE] != D.S_ATTACK or f[D.F_MOVE] < 0 or f[D.F_MOVE] >= ITEM_MOVE_BASE: return false
	return (int(_move_def(f)["mk"]) & (FighterDB.MK_FUSION | FighterDB.MK_SP)) != 0

static func _sphere_hits_fighter(hx: int, hy: int, hz: int, hr: int, t: PackedInt32Array) -> bool:
	var ch := t[D.F_CHAR]
	var sc := FighterDB.pc_scale[ch] if t[D.F_PC] > 0 else FX.ONE
	var tr: int = FighterDB.hurt_r[ch] * sc >> 12
	var th: int = FighterDB.hurt_h[ch] * sc >> 12
	# vertical capsule from y+tr to y+th-tr
	var cy := clampi(hy, t[D.F_Y] + tr, t[D.F_Y] + maxi(th - tr, tr))
	var dx := hx - t[D.F_X]
	var dy := hy - cy
	var dz := hz - t[D.F_Z]
	var rr := hr + tr
	return dx * dx + dy * dy + dz * dz <= rr * rr

## Damage one blow of move m does, from attacker att as it stands now.
static func _melee_dmg(att: PackedInt32Array, m: Dictionary) -> int:
	var dmg: int = m["damage"]
	if m["multi"]:
		# damage is the move's total; spread it over the hits it can land (one per 6 frames)
		dmg = dmg / maxi(1, (m["active"] + 5) / 6)
	if att[D.F_PC] > 0 and (int(m["mk"]) & FighterDB.MK_FUSION) == 0:
		dmg = dmg * PC_DAMAGE_Q >> 12
	return dmg

## SWING_* flags describing attacker att swinging move m, as it stands now.
static func _swing_flags(s: SimState, att: PackedInt32Array, m: Dictionary) -> int:
	var sw := 0
	if att[D.F_ACTIVE] == 1 and att[D.F_STATE] == D.S_ATTACK: sw |= SWING_ATTACK
	if _doing_special(att): sw |= SWING_SPECIAL
	if (int(m["mk"]) & FighterDB.MK_SWORD) != 0:
		if _holding(s, att, IK_FROSTBLADE): sw |= SWING_FROST
		if _holding(s, att, IK_STORMBLADE): sw |= SWING_STORM
	return sw

## Weight on enders: freeze the target (and the attacker who struck it in person) for `stop` ticks, up to HITSTOP_CAP.
static func _ender_stop(tgt: PackedInt32Array, att: PackedInt32Array, swinging: bool, stop: int) -> void:
	stop = mini(stop, HITSTOP_CAP)
	tgt[D.F_HITSTOP] = maxi(tgt[D.F_HITSTOP], stop)
	if swinging: att[D.F_HITSTOP] = maxi(att[D.F_HITSTOP], stop)

## One blow found by _resolve_hits: dmg, dir and sw (SWING_* flags) were taken from the attacker when
## the blow was struck, since it may have been hit itself in the same tick before this lands.
static func _apply_hit(s: SimState, a: int, att: PackedInt32Array, t: int, tgt: PackedInt32Array, m: Dictionary,
		dmg: int, dir: int, sw: int) -> void:
	var was_frozen := tgt[D.F_FROZEN] > 0
	# ender hitstop (HITSTOP_ENDER / _FINISH): a multi-hit move gets it on its last hit only; a Clobber Burst always finishes
	var last: bool = not m["multi"] or att[D.F_SFRAME] + 6 >= int(m["startup"]) + int(m["active"])
	var ender := (2 if (int(m["mk"]) & FighterDB.MK_FUSION) else 1) if last else 0
	var hp0 := tgt[D.F_HP]
	_damage(s, a, att, t, tgt, dmg, m["hitstun"], m["kb_fwd"], m["kb_up"], m["flagbits"], dir, true, sw, ender)
	# (only a co-op attack that got through: a shield's block or the tank's armour stops it, and used to end the
	# target's Clobber Mode anyway)
	if (int(m["mk"]) & FighterDB.MK_COOP) and tgt[D.F_PC] > 0 and tgt[D.F_STATE] != D.S_PCHANGE_IN and tgt[D.F_HP] < hp0:
		_end_power_change(s, t, tgt)   # the co-op attack knocks someone out of their Power Change
	# Frost Blade: light slashes freeze the target solid (the finisher shatters the ice and launches;
	# a frozen target that gets hit thaws and can't be refrozen by that same hit)
	if (sw & SWING_STORM) and tgt[D.F_STATE] == D.S_HITSTUN and tgt[D.F_HP] > 0:
		tgt[D.F_HITSTUN] += STORM_STUN   # Storm Blade: the zap holds them a moment longer
	if not was_frozen and (sw & SWING_FROST) and tgt[D.F_STATE] == D.S_HITSTUN and tgt[D.F_HP] > 0:
		tgt[D.F_HITSTUN] = maxi(tgt[D.F_HITSTUN], FREEZE_TICKS)
		tgt[D.F_FROZEN] = FREEZE_TICKS
		tgt[D.F_VX] = 0
		tgt[D.F_VZ] = 0

## Shared damage path for fighters, bullets, thrown items and explosions.
## Team battle: true when fighters a and b (seats) are different fighters on the same side.
static func _ally(s: SimState, a: int, b: int) -> bool:
	return s.teams == 1 and a >= 0 and b >= 0 and a != b and s.fighters[a][D.F_TEAM] == s.fighters[b][D.F_TEAM]

## melee: a blow struck in person (fist, weapon, pole swing). Only those freeze the attacker in hitstop
## too and can count as a special; a shot or blast mustn't stop its shooter mid-move.
## sw: SWING_* flags for a melee attacker as it was when it struck (_resolve_hits), or -1 to read them
## off the attacker now. ender: 1 the usual extra hitstop on knockdowns / launches / KOs, 2 a Clobber Burst
## (always the finishing freeze), 0 a multi-hit move's earlier hits (a KO still gets it).
static func _damage(s: SimState, a: int, att: PackedInt32Array, t: int, tgt: PackedInt32Array,
		dmg: int, stun: int, kb_fwd: int, kb_up: int, flags: int, dir: int, melee: bool = false, sw: int = -1, ender: int = 1) -> void:
	if _ally(s, a, t): return   # no friendly fire
	if tgt[D.F_GHOST] > 0: return   # ghosts can't be touched
	if melee and sw < 0 and att != tgt:
		sw = (SWING_ATTACK if att[D.F_ACTIVE] == 1 and att[D.F_STATE] == D.S_ATTACK else 0) | (SWING_SPECIAL if _doing_special(att) else 0)
	var swinging := melee and att != tgt and sw >= 0 and (sw & SWING_ATTACK) != 0
	if a >= 0 and att != tgt and att[D.F_BUFF] == 2: dmg = dmg * FURY_Q >> 12
	var tdef: Dictionary = FighterDB.defs[tgt[D.F_CHAR]]
	# a shield held up front blocks anything but a throw (being grabbed means the shield is already gone)
	if _holding(s, tgt, IK_SHIELD) and tgt[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_LAND, D.S_JUMPSQUAT, D.S_ATTACK, D.S_AIR] \
			and absi(FX.ang_diff(tgt[D.F_FACE], (dir + 2048) & FX.ANG_MASK)) <= SHIELD_ARC:
		var bstop := mini(HITSTOP_BASE + dmg / 30, 10)
		tgt[D.F_HITSTOP] = maxi(tgt[D.F_HITSTOP], bstop)
		if swinging:
			att[D.F_HITSTOP] = maxi(att[D.F_HITSTOP], bstop)
		var push := 40 + kb_fwd / 3
		tgt[D.F_VX] = push * FX.sin_q(dir) >> 12
		tgt[D.F_VZ] = push * FX.cos_q(dir) >> 12
		_use_up(s, tgt)   # each block wears the shield down
		return
	if _holding(s, tgt, IK_CANNON): _drop_item(s, t, tgt)   # knocked off the cannon
	if _holding(s, tgt, IK_TANK):
		# the tank takes it: a dent (two for a heavy blow); enough dents and it blows up
		var tk: PackedInt32Array = s.items[tgt[D.F_ITEM]]
		tk[D.I_HP] -= 2 if dmg >= 80 or (flags & D.HF_LAUNCH) else 1
		if a >= 0 and a != t: tgt[D.F_LASTHITBY] = a
		if tk[D.I_HP] <= 0:
			var tx := tk[D.I_X]; var ty := tk[D.I_Y]; var tz := tk[D.I_Z]
			tgt[D.F_ITEM] = -1
			tk[D.I_STATE] = D.IS_NONE
			_explode(s, tx, ty + 500, tz, a, true, 90)
		return
	if tgt[D.F_PC] > 0: dmg = dmg / 2   # transformed fighters take half damage (double defence, like the original)
	# each fighter's own toughness (measured: the fast template takes x1.078, the heavy one x0.839)
	dmg = dmg * int(tdef.get("defense_q12", 4096)) >> 12
	# ONE HIT KO: a fighter's finishing blow (knockdown, launch, throw, Burst) KOs; jabs, hazards and ghost bombs
	# don't (any touch KO-ing made rounds last 4 s and stones, items and Clobber Mode never came into it)
	if s.mutators & MUT_ONE_HIT and dmg > 0 and s.training == 0 and a >= 0 and a != t and att[D.F_GHOST] == 0 and flags & (D.HF_KNOCKDOWN | D.HF_LAUNCH | D.HF_GRAB):
		dmg = maxi(dmg, tgt[D.F_HP])
	if tgt[D.F_FROZEN] > 0:
		tgt[D.F_FROZEN] = 0      # the blow shatters the ice
		tgt[D.F_HITSTUN] = mini(tgt[D.F_HITSTUN], 4)
	var hp_before := tgt[D.F_HP]
	# a ghost's bomb can't land the KO blow (it decided too many finishes); it leaves them on 1
	var floor_hp: int = 1 if s.training == 1 or (a >= 0 and a != t and att[D.F_GHOST] > 0) else 0
	tgt[D.F_HP] = maxi(tgt[D.F_HP] - dmg, mini(floor_hp, tgt[D.F_HP]))
	tgt[D.F_LASTHITBY] = a
	if a >= 0 and a != t and a < 4:
		s.stat_dmg[a] += hp_before - tgt[D.F_HP]
		if hp_before > 0 and tgt[D.F_HP] == 0: s.stat_kos[a] += 1
	if hp_before > 0 and tgt[D.F_HP] == 0 and t >= 0 and t < 4: s.falls[t] += 1   # (the KO race's tie-break)
	_bomb_pass(s, a, t, tgt)   # (Bomb Tag: the carrier's hit hands the bomb on)
	if tgt[D.F_HP] == 0 and tgt[D.F_PC] > 0:
		# knocked out while Power Changed: the transformation ends and the stones scatter back into play
		# (it only touches the gauge and stones; the KO below still decides the state)
		_end_power_change(s, t, tgt)
	if att != null and att[D.F_ACTIVE] == 1:
		att[D.F_COMBO] += 1
	# Super armor (e.g. Gully's shoulder charge) absorbs light hits.
	var armored := false
	if tgt[D.F_STATE] == D.S_ATTACK and tgt[D.F_HP] > 0:
		var tm := _move_def(tgt)
		armored = tm["armor"] and tgt[D.F_SFRAME] < tm["startup"] + tm["active"] and (flags & (D.HF_KNOCKDOWN | D.HF_LAUNCH)) == 0
	# Power Changed fighters shrug off light hits too.
	if tgt[D.F_PC] > 0 and (flags & (D.HF_KNOCKDOWN | D.HF_LAUNCH)) == 0 and tgt[D.F_HP] > 0:
		armored = true
	var stop := mini(HITSTOP_BASE + dmg / 18, HITSTOP_HIT_CAP)
	tgt[D.F_HITSTOP] = maxi(tgt[D.F_HITSTOP], stop)
	if swinging:
		att[D.F_HITSTOP] = maxi(att[D.F_HITSTOP], stop)
	var finish := (hp_before > 0 and tgt[D.F_HP] == 0) or ender == 2   # (ender 0: a multi-hit move's earlier hits: no knockdown bonus)
	if finish: _ender_stop(tgt, att, swinging, stop + HITSTOP_FINISH)   # a KO blow / a Clobber Burst
	if tgt[D.F_STATE] == D.S_ZIP:   # any blow that gets through knocks a rider off the zip line (armour or not)
		tgt[D.F_POLE] = -1
		tgt[D.F_POLECD] = POLE_COOLDOWN
		if armored: _set_state(tgt, D.S_AIR)
	if armored: return
	# Release anyone this target was holding (in the hold, or mid-throw).
	if tgt[D.F_GRAB] >= 0:
		var v: PackedInt32Array = s.fighters[tgt[D.F_GRAB]]
		if v[D.F_STATE] == D.S_GRABBED: _set_state(v, D.S_IDLE)
		tgt[D.F_GRAB] = -1
	tgt[D.F_MOVE] = -1
	var w: int = tdef["weight"]
	var kf := kb_fwd * 100 / w
	var ku := kb_up * 100 / w
	tgt[D.F_VX] = kf * FX.sin_q(dir) >> 12
	tgt[D.F_VZ] = kf * FX.cos_q(dir) >> 12
	tgt[D.F_FACE] = (dir + 2048) & FX.ANG_MASK
	var heavy := (flags & (D.HF_KNOCKDOWN | D.HF_LAUNCH)) != 0 or tgt[D.F_GROUNDED] == 0 or tgt[D.F_HP] == 0
	var juggled := tgt[D.F_STATE] == D.S_LAUNCHED   # already flying: this knocks them back up (capped, JUGGLE_MAX)
	# stun-lock breaker (CHAIN_MAX): count light hits taken back to back; the last one of a run knocks down
	# (a fighter's own specials and fusions don't count; item moves such as the spear do)
	var special := melee and a >= 0 and a != t and sw >= 0 and (sw & SWING_SPECIAL) != 0
	if heavy:
		tgt[D.F_CHAIN] = 0
		tgt[D.F_CHAINT] = 0
	elif not special:
		tgt[D.F_CHAIN] = tgt[D.F_CHAIN] + 1 if tgt[D.F_CHAINT] > 0 else 1
		tgt[D.F_CHAINT] = CHAIN_GAP
		if tgt[D.F_CHAIN] >= CHAIN_MAX:
			heavy = true
			tgt[D.F_CHAIN] = 0
			tgt[D.F_CHAINT] = 0
	if heavy and not finish and ender > 0: _ender_stop(tgt, att, swinging, stop + HITSTOP_ENDER)   # the blow that ends the exchange
	if heavy:
		# Clobber Mode counterplay: each knockdown / launch taken while transformed costs gauge
		# (run dry and the transformation ends on the next tick, stones scattering as usual)
		if tgt[D.F_PC] > 0: tgt[D.F_POW] = maxi(tgt[D.F_POW] - PC_KNOCK_DRAIN, 0)
		tgt[D.F_JUGGLE] = tgt[D.F_JUGGLE] + 1 if juggled else 0
		tgt[D.F_VY] = maxi(ku, 90)
		tgt[D.F_GROUNDED] = 0
		tgt[D.F_Y] = maxi(tgt[D.F_Y], 1)
		_set_state(tgt, D.S_LAUNCHED)
		_drop_item(s, t, tgt)
		if (flags & D.HF_DROP_STONE) or tgt[D.F_HP] == 0:
			_drop_stone(s, t, tgt, tgt[D.F_HP] == 0)
	else:
		tgt[D.F_HITSTUN] = stun
		_set_state(tgt, D.S_HITSTUN)

# =====================================================================
# Items
static func _alloc_item(s: SimState) -> int:
	for i in s.items.size():
		if s.items[i][D.I_STATE] == D.IS_NONE: return i
	var it := PackedInt32Array()
	it.resize(D.I_SIZE)
	it.fill(0)
	s.items.append(it)
	return s.items.size() - 1

static func _spawn_item(s: SimState, kind: int, x: int, y: int, z: int) -> int:
	var i := _alloc_item(s)
	var it: PackedInt32Array = s.items[i]
	it.fill(0)
	it[D.I_KIND] = kind
	it[D.I_STATE] = D.IS_GROUND if kind != IK_BULLET and kind != IK_EXPLOSION else D.IS_FLYING
	it[D.I_OWNER] = -1
	it[D.I_X] = x
	it[D.I_Y] = y
	it[D.I_Z] = z
	match kind:
		IK_PISTOL: it[D.I_USES] = 6
		IK_HAMMER: it[D.I_USES] = HAMMER_USES
		IK_SWORD: it[D.I_USES] = SWORD_USES
		IK_FROSTBLADE: it[D.I_USES] = FROST_USES
		IK_FIRE: it[D.I_STATE] = D.IS_GROUND
		IK_SPEAR: it[D.I_USES] = SPEAR_USES
		IK_UMBRELLA: it[D.I_USES] = UMBRELLA_USES
		IK_SHOTGUN: it[D.I_USES] = SHOTGUN_USES
		IK_SHIELD: it[D.I_USES] = SHIELD_USES
		IK_LAUNCHER: it[D.I_USES] = LAUNCHER_USES
		IK_BOOMERANG: it[D.I_USES] = BOOM_USES
		IK_ROCKET: it[D.I_STATE] = D.IS_FLYING
		IK_GUSTFAN: it[D.I_USES] = FAN_USES
		IK_GRAPPLE: it[D.I_USES] = HOOK_USES
		IK_DRUM: it[D.I_USES] = DRUM_USES
		IK_ROCKETHAMMER: it[D.I_USES] = RHAMMER_USES
		IK_STORMBLADE: it[D.I_USES] = STORM_USES
		IK_GUST, IK_HOOK: it[D.I_STATE] = D.IS_FLYING
	if CARGO.has(kind): it[D.I_HP] = CARGO[kind][0]
	return i

static func _drop_item(s: SimState, p: int, f: PackedInt32Array) -> void:
	var i := f[D.F_ITEM]
	if i < 0: return
	var it: PackedInt32Array = s.items[i]
	it[D.I_STATE] = D.IS_GROUND
	it[D.I_OWNER] = -1
	f[D.F_ITEM] = -1
	if it[D.I_KIND] == IK_CANNON: return   # bolted to the deck: the gunner just lets go
	if it[D.I_KIND] == IK_TANK:
		# the tank stays put; the driver hops out beside it
		it[D.I_X] = f[D.F_X]; it[D.I_Z] = f[D.F_Z]; it[D.I_Y] = maxi(f[D.F_Y], 0)
		it[D.I_VX] = f[D.F_FACE]
		var side := (f[D.F_FACE] + 1024) & FX.ANG_MASK
		var off: int = TANK_R + int(FighterDB.hurt_r[f[D.F_CHAR]]) + 60
		var lim := Stage.half(s) - 400
		f[D.F_X] = clampi(f[D.F_X] + (off * FX.sin_q(side) >> 12), -lim, lim)
		f[D.F_Z] = clampi(f[D.F_Z] + (off * FX.cos_q(side) >> 12), -lim, lim)
		return
	it[D.I_X] = f[D.F_X]
	it[D.I_Y] = f[D.F_Y] + 600
	it[D.I_Z] = f[D.F_Z]
	it[D.I_VX] = 0
	it[D.I_VZ] = 0
	it[D.I_VY] = 60
	f[D.F_ITEM] = -1

static func _toss_item(s: SimState, p: int, f: PackedInt32Array) -> void:
	var i := f[D.F_ITEM]
	if i < 0: return
	var it: PackedInt32Array = s.items[i]
	it[D.I_STATE] = D.IS_FLYING
	it[D.I_OWNER] = p
	it[D.I_X] = f[D.F_X] + (500 * FX.sin_q(f[D.F_FACE]) >> 12)
	it[D.I_Z] = f[D.F_Z] + (500 * FX.cos_q(f[D.F_FACE]) >> 12)
	it[D.I_Y] = f[D.F_Y] + 1300
	var th: Array = THROWN.get(it[D.I_KIND], [260, 70])
	it[D.I_VX] = th[0] * FX.sin_q(f[D.F_FACE]) >> 12
	it[D.I_VZ] = th[0] * FX.cos_q(f[D.F_FACE]) >> 12
	it[D.I_VY] = th[1]
	f[D.F_ITEM] = -1

static func _fire_bullet(s: SimState, p: int, f: PackedInt32Array) -> void:
	var gi := f[D.F_ITEM]
	if gi < 0: return
	var gun: PackedInt32Array = s.items[gi]
	var b := _spawn_item(s, IK_BULLET, f[D.F_X] + (600 * FX.sin_q(f[D.F_FACE]) >> 12), f[D.F_Y] + 1200, f[D.F_Z] + (600 * FX.cos_q(f[D.F_FACE]) >> 12))
	var bl: PackedInt32Array = s.items[b]
	bl[D.I_OWNER] = p
	bl[D.I_VX] = 420 * FX.sin_q(f[D.F_FACE]) >> 12
	bl[D.I_VZ] = 420 * FX.cos_q(f[D.F_FACE]) >> 12
	bl[D.I_TIMER] = 40
	gun = s.items[gi]  # array may have grown; re-fetch
	gun[D.I_USES] -= 1
	if gun[D.I_USES] <= 0:
		gun[D.I_STATE] = D.IS_NONE
		f[D.F_ITEM] = -1

static func _start_drive(s: SimState, p: int, f: PackedInt32Array, def: Dictionary) -> void:
	var dr: Dictionary = def["drive"]
	if f[D.F_POW] <= dr["cost"]: return    # not enough gauge left
	f[D.F_POW] -= dr["cost"]
	_start_move(s, p, f, def["move_index"]["drive_air" if f[D.F_GROUNDED] == 0 else "drive"])

static func _fire_drive(s: SimState, p: int, f: PackedInt32Array, def: Dictionary) -> void:
	var dr: Dictionary = def["drive"]
	var face := f[D.F_FACE]
	var hy := f[D.F_Y] + 1300
	if dr["kind"] == "bolts":
		# aim at the nearest foe (height too, so bolts from the air dive at them)
		var tgt := -1
		var best := 9000 * 9000
		for q in s.fighters.size():
			var o: PackedInt32Array = s.fighters[q]
			if q == p or _ally(s, p, q) or o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0: continue
			var d2 := (o[D.F_X] - f[D.F_X]) * (o[D.F_X] - f[D.F_X]) + (o[D.F_Z] - f[D.F_Z]) * (o[D.F_Z] - f[D.F_Z])
			if d2 < best:
				best = d2; tgt = q
		var vy := 0
		var bspeed: int = dr.get("speed", BOLT_SPEED)
		var bn: int = dr.get("count", 3)
		var bstep: int = dr.get("spread", 220)
		if tgt >= 0:
			var o2: PackedInt32Array = s.fighters[tgt]
			face = FX.atan2_q(o2[D.F_X] - f[D.F_X], o2[D.F_Z] - f[D.F_Z])
			var ticks := maxi(FX.isqrt(best) / bspeed, 1)
			vy = clampi((o2[D.F_Y] + 900 - hy) / ticks, -120, 60)
		f[D.F_FACE] = face
		for k in bn:
			var a: int = (face + (2 * k - (bn - 1)) * bstep / 2) & FX.ANG_MASK
			var b := _spawn_item(s, IK_BOLT, f[D.F_X] + (500 * FX.sin_q(a) >> 12), hy, f[D.F_Z] + (500 * FX.cos_q(a) >> 12))
			var bl: PackedInt32Array = s.items[b]
			bl[D.I_STATE] = D.IS_FLYING
			bl[D.I_OWNER] = p
			bl[D.I_VX] = bspeed * FX.sin_q(a) >> 12
			bl[D.I_VZ] = bspeed * FX.cos_q(a) >> 12
			bl[D.I_VY] = vy
			bl[D.I_TIMER] = BOLT_LIFE
	elif dr["kind"] == "rocks":
		# lob them so they come down on the nearest foe (flight time is fixed by the arc)
		var hs := 150
		var best2 := 9000 * 9000
		for q in s.fighters.size():
			var o3: PackedInt32Array = s.fighters[q]
			if q == p or _ally(s, p, q) or o3[D.F_ACTIVE] == 0 or o3[D.F_HP] <= 0: continue
			var dx3 := o3[D.F_X] - f[D.F_X]
			var dz3 := o3[D.F_Z] - f[D.F_Z]
			if dx3 * dx3 + dz3 * dz3 < best2:
				best2 = dx3 * dx3 + dz3 * dz3
				face = FX.atan2_q(dx3, dz3)
				hs = clampi((FX.isqrt(best2) - 600) / 38, 50, 220)
		f[D.F_FACE] = face
		var rn: int = dr.get("count", 2)
		var rstep: int = dr.get("spread", 240)
		for k in rn:
			var a2: int = (face + (2 * k - (rn - 1)) * rstep / 2) & FX.ANG_MASK
			var r := _spawn_item(s, IK_BOMB, f[D.F_X] + (600 * FX.sin_q(a2) >> 12), f[D.F_Y] + 1700, f[D.F_Z] + (600 * FX.cos_q(a2) >> 12))
			var rk: PackedInt32Array = s.items[r]
			rk[D.I_STATE] = D.IS_FLYING
			rk[D.I_OWNER] = p
			rk[D.I_VX] = hs * FX.sin_q(a2) >> 12
			rk[D.I_VZ] = hs * FX.cos_q(a2) >> 12
			rk[D.I_VY] = 150
			rk[D.I_TIMER] = 0
			rk[D.I_USES] = DRIVE_ROCK

## Three short-range pellets in a fan.
static func _fire_shotgun(s: SimState, p: int, f: PackedInt32Array) -> void:
	if f[D.F_ITEM] < 0: return
	for k in [-1, 0, 1]:
		var a: int = (f[D.F_FACE] + k * PELLET_SPREAD) & FX.ANG_MASK
		var b := _spawn_item(s, IK_BULLET, f[D.F_X] + (600 * FX.sin_q(a) >> 12), f[D.F_Y] + 1150, f[D.F_Z] + (600 * FX.cos_q(a) >> 12))
		var bl: PackedInt32Array = s.items[b]
		bl[D.I_OWNER] = p
		bl[D.I_VX] = 380 * FX.sin_q(a) >> 12
		bl[D.I_VZ] = 380 * FX.cos_q(a) >> 12
		bl[D.I_TIMER] = PELLET_LIFE
		bl[D.I_USES] = 1   # marks a pellet (less damage than a pistol bullet)
	_use_up(s, f)

static func _holding(s: SimState, f: PackedInt32Array, kind: int) -> bool:
	return f[D.F_ITEM] >= 0 and s.items[f[D.F_ITEM]][D.I_KIND] == kind

static func _fire_rocket(s: SimState, p: int, f: PackedInt32Array) -> void:
	var li := f[D.F_ITEM]
	if li < 0: return
	var r := _spawn_item(s, IK_ROCKET, f[D.F_X] + (700 * FX.sin_q(f[D.F_FACE]) >> 12), f[D.F_Y] + 1150, f[D.F_Z] + (700 * FX.cos_q(f[D.F_FACE]) >> 12))
	var rk: PackedInt32Array = s.items[r]
	rk[D.I_OWNER] = p
	rk[D.I_VX] = ROCKET_SPEED * FX.sin_q(f[D.F_FACE]) >> 12
	rk[D.I_VZ] = ROCKET_SPEED * FX.cos_q(f[D.F_FACE]) >> 12
	rk[D.I_TIMER] = ROCKET_LIFE
	_use_up(s, f)

static func _rocket_dmg(it: PackedInt32Array) -> int:
	if it[D.I_USES] == TANK_SHOT: return TANK_SHOT_DMG
	return CANNON_DMG if it[D.I_USES] == CANNON_SHOT else 140

## Manning a cannon: the gunner stays behind the breech, the stick traverses, Punch fires,
## Jump or Action steps off.
static func _man_cannon(s: SimState, p: int, f: PackedInt32Array, inp: int) -> void:
	var c: PackedInt32Array = s.items[f[D.F_ITEM]]
	if _consume(f, D.IN_JUMP) or _consume(f, D.IN_ACTION):
		_drop_item(s, p, f)
		return
	var a := _stick_angle(inp)
	if a >= 0:
		var d := FX.ang_diff(f[D.F_FACE], a)
		f[D.F_FACE] = (f[D.F_FACE] + clampi(d, -CANNON_TURN, CANNON_TURN)) & FX.ANG_MASK
	c[D.I_HP] = f[D.F_FACE]
	var sx := FX.sin_q(f[D.F_FACE])
	var cz := FX.cos_q(f[D.F_FACE])
	var lim := Stage.half(s) - 300
	f[D.F_X] = clampi(c[D.I_X] - (CANNON_STAND * sx >> 12), -lim, lim)
	f[D.F_Z] = clampi(c[D.I_Z] - (CANNON_STAND * cz >> 12), -lim, lim)
	f[D.F_Y] = c[D.I_Y]
	f[D.F_VX] = 0
	f[D.F_VZ] = 0
	if f[D.F_STATE] != D.S_IDLE: _set_state(f, D.S_IDLE)
	if _consume(f, D.IN_PUNCH) and c[D.I_TIMER] == 0:
		# the stick only gives 8 directions, so the gun lays itself on a foe within ~30 degrees of the aim
		var best := CANNON_ASSIST + 1
		for t in s.fighters.size():
			var o: PackedInt32Array = s.fighters[t]
			if t == p or _ally(s, p, t) or o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO: continue
			var dx := o[D.F_X] - c[D.I_X]
			var dz := o[D.F_Z] - c[D.I_Z]
			if dx * dx + dz * dz > 16000 * 16000: continue
			var ang := FX.atan2_q(dx, dz)
			var dd := absi(FX.ang_diff(f[D.F_FACE], ang))
			if dd < best:
				best = dd
				c[D.I_HP] = ang
		if best <= CANNON_ASSIST:
			f[D.F_FACE] = c[D.I_HP]
			sx = FX.sin_q(f[D.F_FACE])
			cz = FX.cos_q(f[D.F_FACE])
		var r := _spawn_item(s, IK_ROCKET, c[D.I_X] + (900 * sx >> 12), c[D.I_Y] + 800, c[D.I_Z] + (900 * cz >> 12))
		var b: PackedInt32Array = s.items[r]
		b[D.I_OWNER] = p
		b[D.I_USES] = CANNON_SHOT
		b[D.I_VX] = CANNON_SPEED * sx >> 12
		b[D.I_VZ] = CANNON_SPEED * cz >> 12
		b[D.I_TIMER] = ROCKET_LIFE
		c[D.I_TIMER] = CANNON_COOL
	_consume(f, D.IN_DISCARD)

## Driving the mini tank: the stick turns it toward that way and drives it forward once it's
## roughly facing there; Attack fires a shell; Action or Drop climbs out; no jumping.
static func _drive_tank(s: SimState, p: int, f: PackedInt32Array, inp: int) -> void:
	var tk: PackedInt32Array = s.items[f[D.F_ITEM]]
	_consume(f, D.IN_JUMP)
	if _consume(f, D.IN_ACTION) or _consume(f, D.IN_DISCARD):
		_drop_item(s, p, f)
		_set_state(f, D.S_IDLE)
		return
	var a := _stick_angle(inp)
	var spd := 0
	if a >= 0:
		var d := FX.ang_diff(f[D.F_FACE], a)
		f[D.F_FACE] = (f[D.F_FACE] + clampi(d, -TANK_TURN, TANK_TURN)) & FX.ANG_MASK
		if absi(d) < 700: spd = TANK_SPEED
		elif absi(d) < 1200: spd = TANK_SPEED / 3
	f[D.F_VX] = spd * FX.sin_q(f[D.F_FACE]) >> 12
	f[D.F_VZ] = spd * FX.cos_q(f[D.F_FACE]) >> 12
	var want := D.S_RUN if spd > 0 else D.S_IDLE
	if f[D.F_STATE] != want: _set_state(f, want)
	if f[D.F_GROUNDED] == 0:
		f[D.F_VX] = 0; f[D.F_VZ] = 0
	if _consume(f, D.IN_ATTACK) and tk[D.I_TIMER] == 0:
		var sx := FX.sin_q(f[D.F_FACE])
		var cz := FX.cos_q(f[D.F_FACE])
		var r := _spawn_item(s, IK_ROCKET, f[D.F_X] + (1000 * sx >> 12), f[D.F_Y] + 800, f[D.F_Z] + (1000 * cz >> 12))
		var b: PackedInt32Array = s.items[r]
		b[D.I_OWNER] = p
		b[D.I_USES] = TANK_SHOT
		b[D.I_VX] = CANNON_SPEED * sx >> 12
		b[D.I_VZ] = CANNON_SPEED * cz >> 12
		b[D.I_TIMER] = ROCKET_LIFE
		tk[D.I_TIMER] = TANK_COOL

## A driven tank goes where its driver is, and flattens foes it runs into.
static func _tank_follow(s: SimState, tk: PackedInt32Array) -> void:
	var p: int = tk[D.I_OWNER]
	if p < 0: return
	var f: PackedInt32Array = s.fighters[p]
	if f[D.F_ITEM] < 0 or s.items[f[D.F_ITEM]] != tk: return
	tk[D.I_X] = f[D.F_X]; tk[D.I_Y] = f[D.F_Y]; tk[D.I_Z] = f[D.F_Z]
	tk[D.I_VX] = f[D.F_FACE]
	if f[D.F_VX] * f[D.F_VX] + f[D.F_VZ] * f[D.F_VZ] < 40 * 40: return
	for t in s.fighters.size():
		if t == p or _ally(s, p, t): continue
		var o: PackedInt32Array = s.fighters[t]
		if o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or o[D.F_INVULN] > 0 or o[D.F_GROUNDED] == 0: continue
		if o[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_HELP, D.S_GRABBED]: continue
		var dx := o[D.F_X] - f[D.F_X]
		var dz := o[D.F_Z] - f[D.F_Z]
		var rr: int = TANK_R + int(FighterDB.hurt_r[o[D.F_CHAR]]) + 80
		if dx * dx + dz * dz > rr * rr or dx * f[D.F_VX] + dz * f[D.F_VZ] <= 0: continue
		_damage(s, p, f, t, o, TANK_RAM_DMG, 24, 120, 120, D.HF_KNOCKDOWN, f[D.F_FACE])

## One use of the held weapon; it's gone when the last one is spent.
static func _use_up(s: SimState, f: PackedInt32Array) -> void:
	var i := f[D.F_ITEM]
	if i < 0: return
	var w: PackedInt32Array = s.items[i]
	w[D.I_USES] -= 1
	if w[D.I_USES] <= 0:
		w[D.I_STATE] = D.IS_NONE
		f[D.F_ITEM] = -1

## A fire bottle smashes: a patch of flames that burns for a few seconds.
static func _ignite(s: SimState, x: int, y: int, z: int, owner: int) -> void:
	var surf := Stage.surface_below(s, x, z, maxi(y, 0) + STEP_UP)
	var fi := _spawn_item(s, IK_FIRE, x, maxi(surf, 0), z)
	s.items[fi][D.I_TIMER] = FIRE_TICKS
	s.items[fi][D.I_OWNER] = owner

## A burning patch: counts down, and scorches anyone standing in it (once per contact: the hit
## knocks them down and out of it).
static func _burn(s: SimState, it: PackedInt32Array) -> void:
	it[D.I_TIMER] -= 1
	if it[D.I_TIMER] <= 0:
		it[D.I_STATE] = D.IS_NONE
		return
	for t in s.fighters.size():
		var f: PackedInt32Array = s.fighters[t]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_PCHANGE_IN]: continue
		if absi(f[D.F_Y] - it[D.I_Y]) > 400: continue
		var dx := f[D.F_X] - it[D.I_X]
		var dz := f[D.F_Z] - it[D.I_Z]
		if dx * dx + dz * dz > FIRE_R * FIRE_R: continue
		var ow: int = it[D.I_OWNER]
		var att: PackedInt32Array = s.fighters[ow] if ow >= 0 and ow != t else f
		_damage(s, ow if ow != t else -1, att, t, f, FIRE_DMG, 20, 60, 220, D.HF_KNOCKDOWN, FX.atan2_q(dx, dz))

## A chest bursts: it disappears and one random item pops out where it was.
static func _open_chest(s: SimState, i: int) -> void:
	var ch: PackedInt32Array = s.items[i]
	if ch[D.I_KIND] != IK_CHEST or ch[D.I_STATE] == D.IS_NONE: return
	if ch[D.I_STATE] == D.IS_HELD and ch[D.I_OWNER] >= 0:
		s.fighters[ch[D.I_OWNER]][D.F_ITEM] = -1
	ch[D.I_STATE] = D.IS_NONE
	var ah := Stage.half(s) - 400
	var x := clampi(ch[D.I_X], -ah, ah)
	var z := clampi(ch[D.I_Z], -ah, ah)
	var total := 0
	for c in CHEST_CONTENTS:
		if item_allowed(s, c[0]): total += c[1]
	var roll := FX.rng_next(s.rng) % maxi(total, 1)
	var kind: int = IK_CRATE   # (everything switched off: a plain crate)
	for c in CHEST_CONTENTS:
		if not item_allowed(s, c[0]): continue
		if roll < c[1]:
			kind = c[0]
			break
		roll -= c[1]
	var surf := Stage.surface_below(s, x, z, maxi(ch[D.I_Y], 0) + STEP_UP)
	var y := maxi(ch[D.I_Y], surf if surf != Stage.NO_FLOOR else 0) + 1
	var j := _spawn_item(s, kind, x, y, z)
	s.items[j][D.I_VY] = 160   # pops up out of the chest, high enough to be seen over the fighter who opened it (110 hid under them)

static func _throw_boomerang(s: SimState, p: int, f: PackedInt32Array) -> void:
	var i := f[D.F_ITEM]
	if i < 0: return
	var it: PackedInt32Array = s.items[i]
	it[D.I_STATE] = D.IS_FLYING
	it[D.I_OWNER] = p
	it[D.I_X] = f[D.F_X] + (400 * FX.sin_q(f[D.F_FACE]) >> 12)
	it[D.I_Z] = f[D.F_Z] + (400 * FX.cos_q(f[D.F_FACE]) >> 12)
	it[D.I_Y] = f[D.F_Y] + 1100
	it[D.I_VX] = BOOM_SPEED * FX.sin_q(f[D.F_FACE]) >> 12
	it[D.I_VZ] = BOOM_SPEED * FX.cos_q(f[D.F_FACE]) >> 12
	it[D.I_VY] = 0
	it[D.I_TIMER] = 0
	it[D.I_HP] = BOOM_FLAG
	it[D.I_USES] -= 1
	f[D.F_ITEM] = -1

## One tick of a thrown boomerang: out, back, hits, the catch.
static func _boomerang_tick(s: SimState, i: int, it: PackedInt32Array) -> void:
	it[D.I_TIMER] += 1
	var t := it[D.I_TIMER]
	var ow := it[D.I_OWNER]
	var o: PackedInt32Array = s.fighters[ow]
	var ah := Stage.half(s) - 200
	if t <= BOOM_OUT:
		# out: slowing to a stop (it turns back early at the arena's edge)
		var k := BOOM_OUT - t
		it[D.I_X] += it[D.I_VX] * k / BOOM_OUT
		it[D.I_Z] += it[D.I_VZ] * k / BOOM_OUT
		if absi(it[D.I_X]) > ah or absi(it[D.I_Z]) > ah:
			it[D.I_X] = clampi(it[D.I_X], -ah, ah)
			it[D.I_Z] = clampi(it[D.I_Z], -ah, ah)
			it[D.I_TIMER] = BOOM_OUT
		if it[D.I_TIMER] >= BOOM_OUT: it[D.I_HP] = BOOM_FLAG   # on the way back it can hit everyone again
	else:
		# back: home in on the thrower
		var dx := o[D.F_X] - it[D.I_X]
		var dy := o[D.F_Y] + 1100 - it[D.I_Y]
		var dz := o[D.F_Z] - it[D.I_Z]
		var d := FX.isqrt(dx * dx + dz * dz)
		if d < 650 and absi(dy) < 1600 or o[D.F_ACTIVE] == 0 or o[D.F_STATE] == D.S_KO or t > BOOM_MAX:
			it[D.I_HP] = 0
			if it[D.I_USES] <= 0:
				it[D.I_STATE] = D.IS_NONE   # worn out
			elif d < 650 and o[D.F_ITEM] < 0 and o[D.F_STATE] != D.S_KO and o[D.F_ACTIVE] == 1:
				it[D.I_STATE] = D.IS_HELD   # caught
				o[D.F_ITEM] = i
			else:
				it[D.I_STATE] = D.IS_GROUND   # hands full (or gone): it drops
				it[D.I_OWNER] = -1
				it[D.I_X] = clampi(it[D.I_X], -ah, ah)
				it[D.I_Z] = clampi(it[D.I_Z], -ah, ah)
				it[D.I_Y] = maxi(Stage.surface_below(s, it[D.I_X], it[D.I_Z], it[D.I_Y]), 0)
				it[D.I_VX] = 0; it[D.I_VY] = 0; it[D.I_VZ] = 0
			return
		var step := mini(BOOM_BACK, d)
		it[D.I_X] += dx * step / maxi(d, 1)
		it[D.I_Z] += dz * step / maxi(d, 1)
		it[D.I_Y] += clampi(dy, -60, 60)
	# hits: foes once per leg, chests, cargo, soldiers, the boss
	var hc := _chest_at(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 150)
	if hc >= 0: _open_chest(s, hc)
	var hg := _cargo_at(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 120)
	if hg >= 0 and (it[D.I_HP] & (1 << 8)) == 0:
		it[D.I_HP] |= 1 << 8
		_hurt_cargo(s, hg, 1)
	var dir := FX.atan2_q(it[D.I_VX], it[D.I_VZ]) if t <= BOOM_OUT else FX.atan2_q(o[D.F_X] - it[D.I_X], o[D.F_Z] - it[D.I_Z])
	var hm := Mobs.touched(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 200)
	if hm >= 0 and (it[D.I_HP] & (1 << (11 + hm))) == 0:
		it[D.I_HP] |= 1 << (11 + hm)
		Mobs.hurt(s, hm, BOOM_DMG, dir, 120)
	if Boss.touches(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 200) and (it[D.I_HP] & (1 << 9)) == 0:
		it[D.I_HP] |= 1 << 9
		Boss.hurt(s, BOOM_DMG / 2)
	for q in s.fighters.size():
		if q == ow or _ally(s, ow, q) or (it[D.I_HP] & (1 << q)): continue
		var tg: PackedInt32Array = s.fighters[q]
		if tg[D.F_ACTIVE] == 0 or tg[D.F_STATE] == D.S_KO or tg[D.F_INVULN] > 0 or _untouchable(tg): continue
		if _sphere_hits_fighter(it[D.I_X], it[D.I_Y], it[D.I_Z], BOOM_R, tg):
			it[D.I_HP] |= 1 << q
			_damage(s, ow, o, q, tg, BOOM_DMG, 18, 70, 60, 0, dir)

# ---- gadgets (items-and-economy pass) ----

## Loose things a gust or a magnet may move: lying on the ground, not stage-placed, not solid or bolted down.
static func _drifts(it: PackedInt32Array) -> bool:
	if it[D.I_STATE] != D.IS_GROUND or it[D.I_USES] == PROP_MARK: return false
	var k: int = it[D.I_KIND]
	if CARGO.has(k) or k in [IK_CHEST, IK_CANNON, IK_TANK, IK_FIRE, IK_EXPLOSION]: return false
	return not (k == IK_MINE and it[D.I_USES] == MINE_ARMED)

## Move (x, z) of record r (an item or a stone: xi / zi are its X / Z field indices) toward or away from a point by
## step, kept inside the arena.
static func _nudge(s: SimState, r: PackedInt32Array, xi: int, zi: int, dx: int, dz: int, step: int) -> void:
	var d := maxi(FX.isqrt(dx * dx + dz * dz), 1)
	var lim := Stage.half(s) - 300
	r[xi] = clampi(r[xi] + dx * step / d, -lim, lim)
	r[zi] = clampi(r[zi] + dz * step / d, -lim, lim)

## Gust Fan: wave it (one use): a gust rolls out ahead.
static func _wave_fan(s: SimState, p: int, f: PackedInt32Array) -> void:
	if f[D.F_ITEM] < 0: return
	var sx := FX.sin_q(f[D.F_FACE])
	var cz := FX.cos_q(f[D.F_FACE])
	var g := _spawn_item(s, IK_GUST, f[D.F_X] + (500 * sx >> 12), f[D.F_Y] + 900, f[D.F_Z] + (500 * cz >> 12))
	var gu: PackedInt32Array = s.items[g]
	gu[D.I_OWNER] = p
	gu[D.I_VX] = GUST_SPEED * sx >> 12
	gu[D.I_VZ] = GUST_SPEED * cz >> 12
	gu[D.I_TIMER] = GUST_LIFE
	gu[D.I_HP] = 0
	_use_up(s, f)

static func _gust_tick(s: SimState, it: PackedInt32Array) -> void:
	it[D.I_TIMER] -= 1
	var ah := Stage.half(s)
	it[D.I_X] += it[D.I_VX]
	it[D.I_Z] += it[D.I_VZ]
	if it[D.I_TIMER] <= 0 or absi(it[D.I_X]) > ah or absi(it[D.I_Z]) > ah:
		it[D.I_STATE] = D.IS_NONE
		return
	var ow: int = it[D.I_OWNER]
	var dir := FX.atan2_q(it[D.I_VX], it[D.I_VZ])
	for q in s.fighters.size():
		if q == ow or _ally(s, ow, q) or (it[D.I_HP] & (1 << q)): continue
		var tg: PackedInt32Array = s.fighters[q]
		if tg[D.F_ACTIVE] == 0 or tg[D.F_STATE] == D.S_KO or tg[D.F_INVULN] > 0 or tg[D.F_GHOST] > 0 or _untouchable(tg): continue
		if _sphere_hits_fighter(it[D.I_X], it[D.I_Y], it[D.I_Z], GUST_R, tg):
			it[D.I_HP] |= 1 << q
			var att: PackedInt32Array = s.fighters[ow] if ow >= 0 else tg
			_damage(s, ow, att, q, tg, GUST_DMG, 16, GUST_KB, 40, 0, dir)
	# loose items and free stones go with the wind
	var px := GUST_PUSH * FX.sin_q(dir) >> 12
	var pz := GUST_PUSH * FX.cos_q(dir) >> 12
	var r2 := GUST_R * GUST_R
	for j in s.items.size():
		var o: PackedInt32Array = s.items[j]
		if not _drifts(o) or absi(o[D.I_Y] - it[D.I_Y]) > 1500: continue
		var dx := o[D.I_X] - it[D.I_X]
		var dz := o[D.I_Z] - it[D.I_Z]
		if dx * dx + dz * dz <= r2: _nudge(s, o, D.I_X, D.I_Z, px, pz, GUST_PUSH)
	for st in s.stones:
		if st[D.G_STATE] != D.GS_FREE or absi(st[D.G_Y] - it[D.I_Y]) > 1500: continue
		var sdx := st[D.G_X] - it[D.I_X]
		var sdz := st[D.G_Z] - it[D.I_Z]
		if sdx * sdx + sdz * sdz <= r2: _nudge(s, st, D.G_X, D.G_Z, px, pz, GUST_PUSH)

## Grapple Hook: fire the hook (one use).
static func _fire_hook(s: SimState, p: int, f: PackedInt32Array) -> void:
	if f[D.F_ITEM] < 0: return
	var sx := FX.sin_q(f[D.F_FACE])
	var cz := FX.cos_q(f[D.F_FACE])
	var h := _spawn_item(s, IK_HOOK, f[D.F_X] + (550 * sx >> 12), f[D.F_Y] + 1100, f[D.F_Z] + (550 * cz >> 12))
	var hk: PackedInt32Array = s.items[h]
	hk[D.I_OWNER] = p
	hk[D.I_VX] = HOOK_SPEED * sx >> 12
	hk[D.I_VZ] = HOOK_SPEED * cz >> 12
	hk[D.I_TIMER] = HOOK_LIFE
	hk[D.I_HP] = 0
	_use_up(s, f)

## One tick of a hook: flying out, or reeling in the foe it caught (I_HP = that seat + 1).
static func _hook_tick(s: SimState, it: PackedInt32Array) -> void:
	var ow: int = it[D.I_OWNER]
	if ow < 0 or ow >= s.fighters.size():
		it[D.I_STATE] = D.IS_NONE
		return
	var o: PackedInt32Array = s.fighters[ow]
	if it[D.I_HP] > 0:
		var q: int = it[D.I_HP] - 1
		var tg: PackedInt32Array = s.fighters[q]
		it[D.I_TIMER] += 1
		var dx := o[D.F_X] - tg[D.F_X]
		var dz := o[D.F_Z] - tg[D.F_Z]
		var d := FX.isqrt(dx * dx + dz * dz)
		var arm: int = int(FighterDB.hurt_r[o[D.F_CHAR]]) + int(FighterDB.hurt_r[tg[D.F_CHAR]]) + 350
		var done := d <= arm + HOOK_REEL or it[D.I_TIMER] > HOOK_REEL_MAX or tg[D.F_STATE] != D.S_HITSTUN \
				or o[D.F_STATE] in [D.S_KO, D.S_HITSTUN, D.S_LAUNCHED, D.S_DOWN, D.S_GRABBED] or o[D.F_ACTIVE] == 0
		if done:
			if tg[D.F_STATE] == D.S_HITSTUN: tg[D.F_HITSTUN] = maxi(tg[D.F_HITSTUN], HOOK_STUN)
			it[D.I_STATE] = D.IS_NONE
			return
		_nudge(s, tg, D.F_X, D.F_Z, dx, dz, mini(HOOK_REEL, d - arm))
		tg[D.F_VX] = 0
		tg[D.F_VZ] = 0
		tg[D.F_HITSTUN] = maxi(tg[D.F_HITSTUN], 4)
		_wall_clamp(s, tg)
		it[D.I_X] = tg[D.F_X]; it[D.I_Y] = tg[D.F_Y] + 1000; it[D.I_Z] = tg[D.F_Z]
		return
	it[D.I_TIMER] -= 1
	it[D.I_X] += it[D.I_VX]
	it[D.I_Z] += it[D.I_VZ]
	var ah := Stage.half(s)
	if it[D.I_TIMER] <= 0 or absi(it[D.I_X]) > ah or absi(it[D.I_Z]) > ah:
		it[D.I_STATE] = D.IS_NONE
		return
	var hc := _chest_at(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 120)
	if hc >= 0:
		_open_chest(s, hc)
		it[D.I_STATE] = D.IS_NONE
		return
	var hg := _cargo_at(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 100)
	if hg >= 0:
		_hurt_cargo(s, hg, 1)
		it[D.I_STATE] = D.IS_NONE
		return
	var dir := FX.atan2_q(it[D.I_VX], it[D.I_VZ])
	var hm := Mobs.touched(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 150)
	if hm >= 0:
		Mobs.hurt(s, hm, HOOK_DMG, (dir + 2048) & FX.ANG_MASK, 160)   # (soldiers are yanked toward you)
		it[D.I_STATE] = D.IS_NONE
		return
	if Boss.touches(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 150):
		Boss.hurt(s, HOOK_DMG)
		it[D.I_STATE] = D.IS_NONE
		return
	for q in s.fighters.size():
		if q == ow or _ally(s, ow, q): continue
		var tg2: PackedInt32Array = s.fighters[q]
		if tg2[D.F_ACTIVE] == 0 or tg2[D.F_STATE] == D.S_KO or tg2[D.F_INVULN] > 0 or tg2[D.F_GHOST] > 0 or _untouchable(tg2): continue
		if _sphere_hits_fighter(it[D.I_X], it[D.I_Y], it[D.I_Z], HOOK_R, tg2):
			_damage(s, ow, o, q, tg2, HOOK_DMG, HOOK_STUN, 0, 0, 0, dir)
			if tg2[D.F_HP] > 0 and tg2[D.F_STATE] == D.S_HITSTUN and not _holding(s, tg2, IK_TANK):
				it[D.I_HP] = q + 1   # caught: reel them in
				it[D.I_TIMER] = 0
				it[D.I_VX] = 0; it[D.I_VZ] = 0
			else:
				it[D.I_STATE] = D.IS_NONE
			return

## Thunder Drum: one beat (one use) stuns every foe on their feet close by.
static func _beat_drum(s: SimState, p: int, f: PackedInt32Array) -> void:
	if f[D.F_ITEM] < 0: return
	for q in s.fighters.size():
		if q == p or _ally(s, p, q): continue
		var tg: PackedInt32Array = s.fighters[q]
		if tg[D.F_ACTIVE] == 0 or tg[D.F_STATE] == D.S_KO or tg[D.F_INVULN] > 0 or tg[D.F_GHOST] > 0 or _untouchable(tg): continue
		if absi(tg[D.F_Y] - f[D.F_Y]) > 1200: continue
		var dx := tg[D.F_X] - f[D.F_X]
		var dz := tg[D.F_Z] - f[D.F_Z]
		if dx * dx + dz * dz > DRUM_R * DRUM_R: continue
		_damage(s, p, f, q, tg, DRUM_DMG, DRUM_STUN, 20, 0, 0, FX.atan2_q(dx, dz))
	if Mobs.active(s): Mobs.blast(s, f[D.F_X], f[D.F_Y] + 900, f[D.F_Z], DRUM_DMG)
	if Boss.touches(s, f[D.F_X], f[D.F_Y] + 900, f[D.F_Z], DRUM_R): Boss.hurt(s, DRUM_DMG)
	_use_up(s, f)

## Storm Blade's third slash: a fan of lightning bolts ahead.
static func _storm_bolts(s: SimState, p: int, f: PackedInt32Array) -> void:
	for k in STORM_BOLTS:
		var a: int = (f[D.F_FACE] + (k - STORM_BOLTS / 2) * 200) & FX.ANG_MASK
		var b := _spawn_item(s, IK_BOLT, f[D.F_X] + (600 * FX.sin_q(a) >> 12), f[D.F_Y] + 1100, f[D.F_Z] + (600 * FX.cos_q(a) >> 12))
		var bl: PackedInt32Array = s.items[b]
		bl[D.I_STATE] = D.IS_FLYING
		bl[D.I_OWNER] = p
		bl[D.I_VX] = BOLT_SPEED * FX.sin_q(a) >> 12
		bl[D.I_VZ] = BOLT_SPEED * FX.cos_q(a) >> 12
		bl[D.I_VY] = 0
		bl[D.I_TIMER] = BOLT_LIFE * 2 / 3

## Magnet charm (F_BUFF 6): free stones and loose items drift toward whoever has it.
static func _magnet_pull(s: SimState) -> void:
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_BUFF] != 6 or f[D.F_STATE] == D.S_KO or f[D.F_HP] <= 0: continue
		for st in s.stones:
			if st[D.G_STATE] != D.GS_FREE: continue
			var dx := f[D.F_X] - st[D.G_X]
			var dz := f[D.F_Z] - st[D.G_Z]
			var d2 := dx * dx + dz * dz
			if d2 > MAGNET_R * MAGNET_R or d2 < 300 * 300: continue
			_nudge(s, st, D.G_X, D.G_Z, dx, dz, MAGNET_PULL)
		for it in s.items:
			if not _drifts(it) or absi(it[D.I_Y] - f[D.F_Y]) > 1500: continue
			var ix := f[D.F_X] - it[D.I_X]
			var iz := f[D.F_Z] - it[D.I_Z]
			var i2 := ix * ix + iz * iz
			if i2 > MAGNET_R * MAGNET_R or i2 < 500 * 500: continue
			_nudge(s, it, D.I_X, D.I_Z, ix, iz, MAGNET_PULL)

## A Cyclone Bomb bursts into its whirlwind at (x, y, z).
static func _cyclone_start(s: SimState, it: PackedInt32Array, x: int, y: int, z: int) -> void:
	it[D.I_STATE] = D.IS_FLYING
	it[D.I_USES] = CYCLONE_MARK
	it[D.I_TIMER] = CYCLONE_TICKS
	var surf := Stage.surface_below(s, x, z, maxi(y, 0) + STEP_UP)
	it[D.I_X] = x; it[D.I_Z] = z
	it[D.I_Y] = maxi(surf, 0) if surf != Stage.NO_FLOOR else y
	it[D.I_VX] = 0; it[D.I_VY] = 0; it[D.I_VZ] = 0

## The whirlwind: drags foes in, then the blast.
static func _cyclone_tick(s: SimState, it: PackedInt32Array) -> void:
	it[D.I_TIMER] -= 1
	var ow: int = it[D.I_OWNER]
	if it[D.I_TIMER] <= 0:
		it[D.I_STATE] = D.IS_NONE
		_explode(s, it[D.I_X], it[D.I_Y] + 600, it[D.I_Z], ow, true, CYCLONE_DMG)
		return
	for q in s.fighters.size():
		if q == ow or _ally(s, ow, q): continue
		var tg: PackedInt32Array = s.fighters[q]
		if tg[D.F_ACTIVE] == 0 or tg[D.F_STATE] in [D.S_KO, D.S_GRABBED, D.S_POLE, D.S_HANG, D.S_ZIP] or tg[D.F_GHOST] > 0: continue
		if _holding(s, tg, IK_TANK) or absi(tg[D.F_Y] - it[D.I_Y]) > 2500: continue
		var dx := it[D.I_X] - tg[D.F_X]
		var dz := it[D.I_Z] - tg[D.F_Z]
		var d2 := dx * dx + dz * dz
		if d2 > CYCLONE_R * CYCLONE_R or d2 < 250 * 250: continue
		_nudge(s, tg, D.F_X, D.F_Z, dx, dz, mini(CYCLONE_PULL, FX.isqrt(d2)))
		_wall_clamp(s, tg)

## One tick of a live mine. True when it's gone (went off or fizzled).
static func _mine_tick(s: SimState, it: PackedInt32Array) -> bool:
	if it[D.I_TIMER] > 0:
		it[D.I_TIMER] -= 1
		return false
	it[D.I_HP] += 1
	if it[D.I_HP] >= MINE_LIFE:
		it[D.I_STATE] = D.IS_NONE
		return true
	var ow := it[D.I_OWNER]
	for t in s.fighters.size():
		if t == ow or _ally(s, ow, t): continue
		var f: PackedInt32Array = s.fighters[t]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_STATE] == D.S_KO: continue
		if _untouchable(f): continue   # (the blast couldn't touch them: the mine waits)
		if f[D.F_Y] - it[D.I_Y] > 500 or f[D.F_Y] < it[D.I_Y] - 300: continue
		var dx := f[D.F_X] - it[D.I_X]
		var dz := f[D.F_Z] - it[D.I_Z]
		if dx * dx + dz * dz < MINE_TRIGGER_R * MINE_TRIGGER_R:
			it[D.I_STATE] = D.IS_NONE
			_explode(s, it[D.I_X], it[D.I_Y] + 200, it[D.I_Z], ow, true, MINE_DMG)
			return true
	return false

static func _explode(s: SimState, x: int, y: int, z: int, owner: int, hurt_owner := true, dmg := 140) -> void:
	var e := _spawn_item(s, IK_EXPLOSION, x, y, z)
	s.items[e][D.I_TIMER] = 24
	s.items[e][D.I_OWNER] = owner
	# blasts burst any chest nearby
	for ci in s.items.size():
		var ch: PackedInt32Array = s.items[ci]
		if ch[D.I_KIND] != IK_CHEST or ch[D.I_STATE] != D.IS_GROUND: continue
		var cx := ch[D.I_X] - x
		var cy := ch[D.I_Y] + 400 - y
		var cz := ch[D.I_Z] - z
		if cx * cx + cy * cy + cz * cz <= 1900 * 1900: _open_chest(s, ci)
	for ki in s.items.size():
		var cg: PackedInt32Array = s.items[ki]
		if cg[D.I_STATE] != D.IS_GROUND or not CARGO.has(cg[D.I_KIND]): continue
		var kx := cg[D.I_X] - x
		var ky := cg[D.I_Y] + 500 - y
		var kz := cg[D.I_Z] - z
		if kx * kx + ky * ky + kz * kz <= 1900 * 1900: _hurt_cargo(s, ki, 99)
	if owner >= 0 and Boss.touches(s, x, y, z, 1900): Boss.hurt(s, dmg)
	if owner >= 0: Mobs.blast(s, x, y, z, dmg)
	blast_objs(s, x, y, z, 1900, owner)   # (and snaps any rope bridge it reaches)
	for t in s.fighters.size():
		var tgt: PackedInt32Array = s.fighters[t]
		if tgt[D.F_ACTIVE] == 0 or tgt[D.F_STATE] == D.S_KO or tgt[D.F_INVULN] > 0 or _untouchable(tgt): continue
		if t == owner and not hurt_owner: continue
		var dx := tgt[D.F_X] - x
		var dy := tgt[D.F_Y] + 900 - y
		var dz := tgt[D.F_Z] - z
		if dx * dx + dy * dy + dz * dz > 1900 * 1900: continue
		var att: PackedInt32Array = s.fighters[owner] if owner >= 0 else tgt
		_damage(s, owner, att, t, tgt, dmg, 30, 150, 260, D.HF_LAUNCH | D.HF_DROP_STONE, FX.atan2_q(dx, dz))

static func _update_items(s: SimState) -> void:
	_magnet_pull(s)
	# timed spawns
	s.item_spawn_timer -= 1
	if s.item_spawn_timer <= 0 and s.round_over == 0 and Stage.has_floor(s) and s.item_rate == 0:
		s.item_spawn_timer = 1 << 30   # items off
	if s.item_spawn_timer <= 0 and s.round_over == 0 and Stage.has_floor(s):
		s.item_spawn_timer = ITEM_RESPAWN_BY_RATE[s.item_rate]
		var max_ground: int = MAX_GROUND_BY_RATE[s.item_rate]
		var ground := 0
		for it in s.items:
			if (it[D.I_STATE] == D.IS_GROUND or it[D.I_STATE] == D.IS_HELD) and it[D.I_USES] != PROP_MARK and it[D.I_KIND] != IK_FIRE: ground += 1
		var hatches: Array = Stage.layout(s).get("hatches", [])
		var r0 := FX.rng_next(s.rng)
		var bombs_only := s.mutators & MUT_BOMBS_ONLY != 0
		if ground < max_ground and not hatches.is_empty() and r0 % 100 < CHEST_CHANCE and s.item_mask & ITEM_MASK_ALL != 0 and not bombs_only:
			# a treasure chest pops up out of one of the deck hatches (unless something sits on it)
			var hp: Array = hatches[(r0 >> 8) % hatches.size()]
			var blocked := false
			for it0 in s.items:
				if it0[D.I_STATE] == D.IS_GROUND and absi(it0[D.I_X] - hp[0]) < 700 and absi(it0[D.I_Z] - hp[1]) < 700: blocked = true
			if not blocked:
				var hy := maxi(Stage.surface_below(s, hp[0], hp[1], 99999), 0)
				var ci := _spawn_item(s, IK_CHEST, hp[0], hy + 1, hp[1])
				s.items[ci][D.I_VY] = CHEST_POP_VY
		elif ground < max_ground:
			var r := FX.rng_next(s.rng)
			var kinds := [IK_CRATE, IK_BOMB, IK_SWORD, IK_PISTOL, IK_FOOD, IK_CRATE]
			var kind: int = kinds[r % kinds.size()]
			if not item_allowed(s, kind): kind = IK_CRATE
			if bombs_only: kind = IK_BOMB   # BOMBS ONLY (whatever the item switch says)
			var x := ((r >> 8) % 14000) - 7000
			var z := ((r >> 20) % 14000) - 7000
			var sp0: Array = Stage.safe_spot(s, x, z)   # (onto a platform when the floor is molten)
			var i := _spawn_item(s, kind, sp0[0], 5000, sp0[1])
			s.items[i][D.I_VY] = 0
	var floor_moves := Stage.floor_pushes(s)   # (the stage doesn't change during this pass)
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		var st := it[D.I_STATE]
		if st == D.IS_NONE: continue
		var kind := it[D.I_KIND]
		if kind == IK_EXPLOSION:
			it[D.I_TIMER] -= 1
			if it[D.I_TIMER] <= 0: it[D.I_STATE] = D.IS_NONE
			continue
		if kind == IK_FIRE:
			_burn(s, it)
			continue
		if kind == IK_CANNON:
			if it[D.I_TIMER] > 0: it[D.I_TIMER] -= 1
			continue
		if kind == IK_TANK:
			if it[D.I_TIMER] > 0: it[D.I_TIMER] -= 1
			if st == D.IS_HELD: _tank_follow(s, it)
			continue
		# bomb fuse runs whether held, lying or flying
		if kind == IK_BOMB and it[D.I_TIMER] > 0:
			it[D.I_TIMER] -= 1
			if it[D.I_TIMER] == 0:
				var ox := it[D.I_X]
				var oy := it[D.I_Y]
				var oz := it[D.I_Z]
				if st == D.IS_HELD:
					var hf: PackedInt32Array = s.fighters[it[D.I_OWNER]]
					ox = hf[D.F_X]; oy = hf[D.F_Y] + 1200; oz = hf[D.F_Z]
					hf[D.F_ITEM] = -1
				it[D.I_STATE] = D.IS_NONE
				_explode(s, ox, oy, oz, it[D.I_OWNER])
				continue
		if kind == IK_CYCLONEBOMB:
			if it[D.I_USES] == CYCLONE_MARK:
				_cyclone_tick(s, it)
				continue
			if it[D.I_TIMER] > 0:   # lit: the fuse runs whether held, lying or flying
				it[D.I_TIMER] -= 1
				if it[D.I_TIMER] == 0:
					var cx := it[D.I_X]
					var cz := it[D.I_Z]
					if st == D.IS_HELD:
						var cf: PackedInt32Array = s.fighters[it[D.I_OWNER]]
						cx = cf[D.F_X]; cz = cf[D.F_Z]
						cf[D.F_ITEM] = -1
					_cyclone_start(s, it, cx, it[D.I_Y], cz)
					continue
		if kind == IK_GUST:
			_gust_tick(s, it)
			continue
		if kind == IK_HOOK:
			_hook_tick(s, it)
			continue
		if kind == IK_BOOMERANG and st == D.IS_FLYING and (it[D.I_HP] & BOOM_FLAG):
			_boomerang_tick(s, i, it)
			continue
		if kind == IK_MINE and st == D.IS_GROUND and it[D.I_USES] == MINE_ARMED:
			if _mine_tick(s, it): continue
		if st == D.IS_HELD:
			var owner: PackedInt32Array = s.fighters[it[D.I_OWNER]]
			it[D.I_X] = owner[D.F_X]
			it[D.I_Y] = owner[D.F_Y] + 1200
			it[D.I_Z] = owner[D.F_Z]
			continue
		if st == D.IS_GROUND:
			if it[D.I_Y] == 0 and it[D.I_VY] == 0 and it[D.I_KIND] != IK_CANNON:   # things lying on a conveyor ride it (or a wave sweeps them)
				var ilim := Stage.half(s) - 300
				if floor_moves:
					var ip: Array = Stage.floor_push(s, it[D.I_X], it[D.I_Z])
					it[D.I_X] = clampi(it[D.I_X] + ip[0], -ilim, ilim)
					it[D.I_Z] = clampi(it[D.I_Z] + ip[1], -ilim, ilim)
				else:
					it[D.I_X] = clampi(it[D.I_X], -ilim, ilim)
					it[D.I_Z] = clampi(it[D.I_Z], -ilim, ilim)
			var gsurf := Stage.surface_below(s, it[D.I_X], it[D.I_Z], it[D.I_Y] + STEP_UP)
			if it[D.I_Y] < gsurf and gsurf != Stage.NO_FLOOR: it[D.I_Y] = gsurf   # carried up by the lift
			if it[D.I_USES] != PROP_MARK and Stage.inside_solid(s, it[D.I_X], it[D.I_Y], it[D.I_Z], ITEM_SOLID_R):   # never inside a solid block (one rising up under it, or a drop beside one)
				var gpo: Array = Stage.push_out_of_solids(s, it[D.I_X], it[D.I_Y], it[D.I_Z], ITEM_SOLID_R, Stage.half(s) - ITEM_SOLID_R)
				if gpo[0] != it[D.I_X] or gpo[1] != it[D.I_Z]:
					it[D.I_X] = gpo[0]
					it[D.I_Z] = gpo[1]
					gsurf = Stage.surface_below(s, it[D.I_X], it[D.I_Z], it[D.I_Y] + STEP_UP)
			if it[D.I_Y] > gsurf:
				var gprev := it[D.I_Y]
				it[D.I_VY] -= 12
				it[D.I_Y] += it[D.I_VY]
				gsurf = Stage.surface_below(s, it[D.I_X], it[D.I_Z], gprev)
				if it[D.I_Y] <= gsurf:
					it[D.I_Y] = gsurf
					it[D.I_VY] = 0
				if it[D.I_Y] < -4000: it[D.I_STATE] = D.IS_NONE   # fell off the world
			continue
		# flying
		if kind == IK_BULLET or kind == IK_ROCKET or kind == IK_BOLT:
			it[D.I_TIMER] -= 1
			if it[D.I_TIMER] <= 0:
				it[D.I_STATE] = D.IS_NONE
				if kind == IK_ROCKET: _explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], it[D.I_OWNER], false, _rocket_dmg(it))
				continue
		else:
			it[D.I_VY] -= 10
		var iprev := it[D.I_Y]
		var ipx := it[D.I_X]
		var ipz := it[D.I_Z]
		it[D.I_X] += it[D.I_VX]
		it[D.I_Y] += it[D.I_VY]
		it[D.I_Z] += it[D.I_VZ]
		# into the side of a solid block (it was below the top last tick too: one coming down onto the top lands
		# there, below): shots stop dead, rockets and bombs go off, anything else drops at the face
		var sk := Stage.solid_at(s, it[D.I_X], it[D.I_Y], it[D.I_Z])
		if sk >= 0 and iprev < Stage.top_of(s, Stage.layout(s)["plats"][sk]):
			if kind == IK_BULLET or kind == IK_BOLT:
				it[D.I_STATE] = D.IS_NONE
				continue
			if kind == IK_ROCKET or kind == IK_BOMB:
				var bf: Array = Stage.block_face(s, sk, ipx, ipz, it[D.I_X], it[D.I_Y], it[D.I_Z], SHOT_BURST_R)
				it[D.I_STATE] = D.IS_NONE
				if kind == IK_ROCKET: _explode(s, bf[0], it[D.I_Y], bf[1], it[D.I_OWNER], false, _rocket_dmg(it))
				else: _explode(s, bf[0], it[D.I_Y], bf[1], it[D.I_OWNER], it[D.I_USES] != DRIVE_ROCK, _bomb_dmg(it))
				continue
			var wf: Array = Stage.block_face(s, sk, ipx, ipz, it[D.I_X], it[D.I_Y], it[D.I_Z], ITEM_SOLID_R)
			it[D.I_X] = wf[0]
			it[D.I_Z] = wf[1]
			it[D.I_VX] = 0
			it[D.I_VZ] = 0
			if it[D.I_VY] > 0: it[D.I_VY] = 0
		var hit_someone := false
		if kind == IK_CYCLONEBOMB and it[D.I_OWNER] >= 0 and (Mobs.touched(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 150) >= 0 or Boss.touches(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 150)):
			_cyclone_start(s, it, it[D.I_X], it[D.I_Y], it[D.I_Z])   # bursts into its whirlwind on a soldier or the boss
			continue
		var hit_mob := Mobs.touched(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 150) if it[D.I_OWNER] >= 0 else -1
		if hit_mob >= 0:
			var mdir := FX.atan2_q(it[D.I_VX], it[D.I_VZ])
			match kind:
				IK_BULLET: Mobs.hurt(s, hit_mob, PELLET_DMG if it[D.I_USES] == 1 else 45, mdir, 60)
				IK_BOLT: Mobs.hurt(s, hit_mob, BOLT_DMG, mdir, 120)
				IK_ROCKET, IK_BOMB: _explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], it[D.I_OWNER], false, _rocket_dmg(it) if kind == IK_ROCKET else 140)
				IK_FIREBOTTLE: _ignite(s, it[D.I_X], 0, it[D.I_Z], it[D.I_OWNER])
				_: Mobs.hurt(s, hit_mob, THROWN[kind][3] if THROWN.has(kind) else 50, mdir, 200)
			it[D.I_STATE] = D.IS_NONE
			continue
		if it[D.I_OWNER] >= 0 and Boss.touches(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 150):
			match kind:
				IK_BULLET: Boss.hurt(s, PELLET_DMG if it[D.I_USES] == 1 else 45)
				IK_BOLT: Boss.hurt(s, BOLT_DMG)
				IK_ROCKET, IK_BOMB: _explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], it[D.I_OWNER], false, _rocket_dmg(it) if kind == IK_ROCKET else 140)
				IK_FIREBOTTLE: Boss.hurt(s, 60)
				_: Boss.hurt(s, THROWN[kind][3] if THROWN.has(kind) else 50)
			it[D.I_STATE] = D.IS_NONE
			continue
		if kind == IK_BULLET or kind == IK_ROCKET or kind == IK_BOLT:
			# shots burst chests too
			var hc := _chest_at(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 120)
			if hc >= 0:
				it[D.I_STATE] = D.IS_NONE
				if kind == IK_ROCKET: _explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], it[D.I_OWNER], false, _rocket_dmg(it))
				else: _open_chest(s, hc)
				continue
			var hg := _cargo_at(s, it[D.I_X], it[D.I_Y], it[D.I_Z], 100)
			if hg >= 0:
				it[D.I_STATE] = D.IS_NONE
				if kind == IK_ROCKET: _explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], it[D.I_OWNER], false, _rocket_dmg(it))
				else: _hurt_cargo(s, hg, 1)
				continue
		for t in s.fighters.size():
			if t == it[D.I_OWNER] or _ally(s, it[D.I_OWNER], t): continue
			var tgt: PackedInt32Array = s.fighters[t]
			if tgt[D.F_ACTIVE] == 0 or tgt[D.F_STATE] == D.S_KO or tgt[D.F_INVULN] > 0 or _untouchable(tgt): continue   # (flies on over them)
			var hr: int = THROWN[kind][2] if THROWN.has(kind) else 260
			if _sphere_hits_fighter(it[D.I_X], it[D.I_Y], it[D.I_Z], hr, tgt):
				var dir := FX.atan2_q(it[D.I_VX], it[D.I_VZ])
				var ow: int = it[D.I_OWNER]
				var att: PackedInt32Array = s.fighters[ow] if ow >= 0 else tgt
				match kind:
					IK_BULLET: _damage(s, ow, att, t, tgt, PELLET_DMG if it[D.I_USES] == 1 else 45, 14, 30, 0, 0, dir)
					IK_BOMB:
						it[D.I_STATE] = D.IS_NONE
						_explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], ow, it[D.I_USES] != DRIVE_ROCK, _bomb_dmg(it))
					IK_ROCKET:
						it[D.I_STATE] = D.IS_NONE
						_explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], ow, false, _rocket_dmg(it))
					IK_MINE:
						it[D.I_STATE] = D.IS_NONE
						_explode(s, it[D.I_X], it[D.I_Y], it[D.I_Z], ow, false, MINE_DMG)
					IK_BOLT: _damage(s, ow, att, t, tgt, BOLT_DMG, 20, 70, 110, D.HF_KNOCKDOWN, dir)
					IK_SHACKLES:
						_damage(s, ow, att, t, tgt, SHACKLE_DMG, 20, 40, 0, 0, dir)
						if tgt[D.F_HP] > 0 and not _holding(s, tgt, IK_TANK):
							tgt[D.F_BUFF] = 3
							tgt[D.F_BUFFT] = SHACKLE_TICKS
					IK_CRATE, IK_BARREL, IK_BIGCRATE, IK_CHEST, IK_HAMMER:
						var th: Array = THROWN[kind]
						_damage(s, ow, att, t, tgt, th[3], th[4], th[5], th[6], th[7], dir)
					IK_PIE:
						var tp: Array = THROWN[kind]
						_damage(s, ow, att, t, tgt, tp[3], tp[4], tp[5], tp[6], tp[7], dir)
						if tgt[D.F_HP] > 0 and tgt[D.F_STATE] == D.S_HITSTUN and not _holding(s, tgt, IK_TANK):
							tgt[D.F_BUFF] = 7   # creamed (replaces any charm)
							tgt[D.F_BUFFT] = PIE_TICKS
					IK_CYCLONEBOMB:
						_cyclone_start(s, it, it[D.I_X], it[D.I_Y], it[D.I_Z])
					_: _damage(s, ow, att, t, tgt, 50, 20, 80, 120, D.HF_KNOCKDOWN, dir)
				hit_someone = true
				break
		if hit_someone:
			# (bombs and rockets already went off: their slot may now hold the explosion, leave it be)
			if kind == IK_CHEST: _open_chest(s, i)
			elif kind == IK_FIREBOTTLE:
				it[D.I_STATE] = D.IS_NONE
				_ignite(s, it[D.I_X], it[D.I_Y], it[D.I_Z], it[D.I_OWNER])
			elif kind != IK_BOMB and kind != IK_ROCKET and kind != IK_MINE and kind != IK_CYCLONEBOMB: it[D.I_STATE] = D.IS_NONE
			continue
		var ah := Stage.half(s)
		var outside := absi(it[D.I_X]) > ah or absi(it[D.I_Z]) > ah
		if kind == IK_BULLET or kind == IK_BOLT:
			if outside: it[D.I_STATE] = D.IS_NONE
			if kind == IK_BOLT and it[D.I_Y] < Stage.surface_below(s, it[D.I_X], it[D.I_Z], iprev): it[D.I_STATE] = D.IS_NONE   # into the deck
			continue
		if kind == IK_ROCKET:
			if outside:
				it[D.I_STATE] = D.IS_NONE
				_explode(s, clampi(it[D.I_X], -ah, ah), it[D.I_Y], clampi(it[D.I_Z], -ah, ah), it[D.I_OWNER], false, _rocket_dmg(it))
			continue
		var isurf := Stage.surface_below(s, it[D.I_X], it[D.I_Z], iprev)
		if isurf == Stage.NO_FLOOR and it[D.I_Y] < -4000:
			it[D.I_STATE] = D.IS_NONE
			continue
		if it[D.I_Y] <= isurf or outside:
			if kind == IK_BOMB:
				it[D.I_STATE] = D.IS_NONE
				_explode(s, clampi(it[D.I_X], -ah, ah), maxi(it[D.I_Y], isurf), clampi(it[D.I_Z], -ah, ah), it[D.I_OWNER], it[D.I_USES] != DRIVE_ROCK, _bomb_dmg(it))
			elif kind == IK_CRATE or kind == IK_BARREL or kind == IK_BIGCRATE or kind == IK_PIE:
				it[D.I_STATE] = D.IS_NONE   # thrown crates and barrels shatter (a pie splats)
			elif kind == IK_CYCLONEBOMB:
				_cyclone_start(s, it, clampi(it[D.I_X], -ah + 300, ah - 300), maxi(it[D.I_Y], isurf), clampi(it[D.I_Z], -ah + 300, ah - 300))
			elif kind == IK_CHEST:
				_open_chest(s, i)           # a thrown chest bursts open where it lands
			elif kind == IK_FIREBOTTLE:
				it[D.I_STATE] = D.IS_NONE   # the bottle smashes and the deck catches fire
				_ignite(s, clampi(it[D.I_X], -ah, ah), maxi(it[D.I_Y], isurf), clampi(it[D.I_Z], -ah, ah), it[D.I_OWNER])
			elif kind == IK_MINE and it[D.I_OWNER] >= 0:
				# a tossed mine settles where it lands and arms itself
				it[D.I_STATE] = D.IS_GROUND
				_land_item(s, it, iprev)
				it[D.I_VX] = 0; it[D.I_VY] = 0; it[D.I_VZ] = 0
				it[D.I_USES] = MINE_ARMED
				it[D.I_TIMER] = MINE_ARM
				it[D.I_HP] = 0
			else:
				it[D.I_STATE] = D.IS_GROUND
				_land_item(s, it, iprev)
				it[D.I_OWNER] = -1

## A flying item comes to rest: inside the arena, on the surface below where it was last tick (`from_y`),
## and never buried in a solid block (pushed out to its nearest face, like a free stone: STONE_SOLID_R).
## One landing ON a block's top stays up there.
static func _land_item(s: SimState, it: PackedInt32Array, from_y: int) -> void:
	var lim := Stage.half(s) - ITEM_SOLID_R
	it[D.I_X] = clampi(it[D.I_X], -lim, lim)
	it[D.I_Z] = clampi(it[D.I_Z], -lim, lim)
	var y := maxi(Stage.surface_below(s, it[D.I_X], it[D.I_Z], from_y), 0)
	var po: Array = Stage.push_out_of_solids(s, it[D.I_X], y, it[D.I_Z], ITEM_SOLID_R, lim)
	it[D.I_X] = po[0]
	it[D.I_Z] = po[1]
	it[D.I_Y] = maxi(Stage.surface_below(s, it[D.I_X], it[D.I_Z], from_y), 0)

# =====================================================================
# Stage phases (Skyhook Dock: dock -> shaking -> skydive -> airship deck)
static func _update_stage(s: SimState) -> void:
	s.stage_timer += 1
	match s.stage_phase:
		Stage.PH_DOCK:
			_dock_hazards(s)
			if s.stage_timer >= Stage.DOCK_TIME: _set_phase(s, Stage.PH_WARN)
		Stage.PH_WARN:
			_dock_hazards(s)
			if s.stage_timer >= Stage.WARN_TIME:
				_set_phase(s, Stage.PH_FALL)
				_begin_fall(s)
		Stage.PH_FALL:
			if s.stage_timer >= Stage.FALL_TIME:
				_set_phase(s, Stage.PH_DECK)
				_begin_deck(s)
		Stage.PH_FOUNDRY:
			_foundry_hazards(s)
			if s.hazards == 1 and s.stage_timer >= Stage.FOUNDRY_TIME: _set_phase(s, Stage.PH_MELT)   # the furnace bursts
		Stage.PH_MELT:
			_melt_hazards(s)
		Stage.PH_CLOCK:
			_clock_hazards(s)
			if s.hazards == 1 and s.stage_timer >= Stage.CLOCK_TIME: _set_phase(s, Stage.PH_MIDNIGHT)   # the clock strikes twelve
		Stage.PH_MIDNIGHT:
			_clock_hazards(s)
		Stage.PH_DEPOT:
			_depot_hazards(s)
		Stage.PH_RUINS:
			_ruins_hazards(s)
		Stage.PH_FROST:
			_frost_hazards(s)
			if s.hazards == 1 and s.stage_timer >= Stage.FROST_TIME: _set_phase(s, Stage.PH_BLIZZARD)   # the weather closes in
		Stage.PH_BLIZZARD:
			_frost_hazards(s)
		Stage.PH_ARCADE:
			_arcade_hazards(s)
			if s.hazards == 1 and s.stage_timer >= Stage.ARCADE_TIME: _set_phase(s, Stage.PH_TILT)   # TILT: a new game
		Stage.PH_TILT:
			_arcade_hazards(s)
			if s.stage_timer == Stage.TILT_PRIZE_AT and s.item_mask & ITEM_MASK_ALL != 0:
				var ci := _spawn_item(s, IK_CHEST, 0, 6000, 0)   # a prize on the summit
				s.items[ci][D.I_VY] = 0
		Stage.PH_RAIL:
			_rail_hazards(s)
		Stage.PH_MANOR:
			_manor_hazards(s)
		Stage.PH_CANOPY:
			_canopy_hazards(s)
		Stage.PH_SCRAP:
			_scrap_hazards(s)
		Stage.PH_SHIP:
			_ship_hazards(s)
			if s.stage_timer >= Stage.SHIP_TIME: _set_phase(s, Stage.PH_SINK)
		Stage.PH_SINK:
			_ship_hazards(s)
			if s.stage_timer >= Stage.SINK_TIME:
				_set_phase(s, Stage.PH_ISLAND)
				_begin_island(s)
		Stage.PH_ISLAND:
			_island_hazards(s)
	if not s.objs.is_empty(): _update_objs(s)

## Gearworks Foundry: steam vents launch whoever stands on one while it erupts; the molten flood
## burns and bounces anyone on the floor. Each fighter is hit once per contact: the launch takes
## them off the hazard, and they can't be hit again until they're back on their feet.
static func _foundry_hazards(s: SimState) -> void:
	_ladle(s)
	var vents: Array = Stage.layout(s).get("vents", [])
	var flood := Stage.flood_state(s) == 2
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_PCHANGE_IN]: continue
		var hit := false
		for i in vents.size():
			if Stage.vent_state(s, i) != 2 or f[D.F_Y] > 1800: continue
			var dx: int = f[D.F_X] - vents[i][0]
			var dz: int = f[D.F_Z] - vents[i][1]
			if dx * dx + dz * dz <= vents[i][2] * vents[i][2]:
				_damage(s, -1, f, p, f, VENT_DMG, 20, 40, 340, D.HF_LAUNCH, FX.atan2_q(dx, dz))
				hit = true
				break
		if not hit and flood and f[D.F_GROUNDED] == 1 and f[D.F_Y] < 150:
			_damage(s, -1, f, p, f, FLOOD_DMG, 20, 30, 280, D.HF_LAUNCH, f[D.F_FACE])

## Gearworks Foundry after the burst (PH_MELT): the floor is molten for good. Whoever stands in it is
## burned and bounced toward the nearest platform (aimed to come down on it); loose items that land in
## it are gone, and Clobberstones that land in it are spat back out onto a platform.
const MELT_DMG := 20
static func _melt_hazards(s: SimState) -> void:
	if not Stage.lava_on(s): return
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_HELP, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_PCHANGE_IN]: continue
		if f[D.F_GROUNDED] == 0 or f[D.F_Y] >= 150: continue
		var np: Array = Stage.nearest_platform(s, f[D.F_X], f[D.F_Z])
		var dir: int = f[D.F_FACE]
		var w: int = FighterDB.defs[f[D.F_CHAR]]["weight"]
		var kf := 30
		if np[0] >= 0:
			var pl: Array = Stage.layout(s)["plats"][np[0]]
			var tx: int = clampi(f[D.F_X], pl[0] + 500, pl[1] - 500) if pl[1] - pl[0] > 1000 else (pl[0] + pl[1]) / 2
			var tz: int = clampi(f[D.F_Z], pl[2] + 500, pl[3] - 500) if pl[3] - pl[2] > 1000 else (pl[2] + pl[3]) / 2
			dir = FX.atan2_q(tx - f[D.F_X], tz - f[D.F_Z])
			kf = clampi((np[1] + 500) / 44, 12, 95)   # about 44 ticks in the air before it comes down at platform height
		_damage(s, -1, f, p, f, MELT_DMG, 20, kf * w / 100, 300 * w / 100, D.HF_LAUNCH, dir)
	for it in s.items:
		if it[D.I_STATE] != D.IS_GROUND or it[D.I_Y] > 0: continue
		var k: int = it[D.I_KIND]
		if k == IK_FIRE or k == IK_EXPLOSION or k == IK_CANNON or k == IK_TANK: continue
		it[D.I_STATE] = D.IS_NONE
	for st in s.stones:
		if st[D.G_STATE] != D.GS_FREE or st[D.G_Y] > 0 or st[D.G_VY] > 0: continue
		var sp: Array = Stage.safe_spot(s, st[D.G_X], st[D.G_Z])
		st[D.G_X] = sp[0]; st[D.G_Z] = sp[1]
		st[D.G_Y] = 6000
		st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0

## Rivetworks Depot: the crane lets a heavy crate go over the marked spot (it falls as a lying
## item, so it lands intact and can be picked up and thrown); a falling crate that comes down on
## someone flattens them and shatters.
const CRANE_DMG := 70
const CRANE_CRATES := 6           # no more drops while this many big crates lie about
static func _depot_hazards(s: SimState) -> void:
	_cart(s)
	if Stage.crane_state(s) == 0: return
	if s.stage_timer % Stage.CRANE_EVERY == Stage.CRANE_DROP_AT:
		var n := 0
		for it in s.items:
			if it[D.I_KIND] == IK_BIGCRATE and it[D.I_STATE] != D.IS_NONE: n += 1
		if n < CRANE_CRATES:
			var sp: Array = Stage.crane_spot(s)
			var ci := _spawn_item(s, IK_BIGCRATE, sp[0], 8000, sp[1])
			s.items[ci][D.I_USES] = PROP_MARK
			s.items[ci][D.I_TIMER] = (s.stage_timer / Stage.CRANE_EVERY * 37) % 90   # yaw (looks)
	for it in s.items:
		if it[D.I_KIND] != IK_BIGCRATE or it[D.I_STATE] != D.IS_GROUND or it[D.I_VY] > -150: continue
		for p in s.fighters.size():
			var f: PackedInt32Array = s.fighters[p]
			if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_STATE] == D.S_KO: continue
			var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
			if it[D.I_Y] < f[D.F_Y] or it[D.I_Y] > f[D.F_Y] + def["hurt_height"]: continue
			var dx := f[D.F_X] - it[D.I_X]
			var dz := f[D.F_Z] - it[D.I_Z]
			var rr: int = def["hurt_radius"] + 650
			if dx * dx + dz * dz > rr * rr: continue
			_damage(s, -1, f, p, f, CRANE_DMG, 30, 60, 160, D.HF_KNOCKDOWN, FX.atan2_q(dx, dz))
			it[D.I_STATE] = D.IS_NONE   # smashed to splinters on their head
			break

## Clocktower Square: the sweeping minute hand bowls over anyone on the ground it passes.
## (Checked against the angle it swept this tick, so it can't skip over anyone.)
const HAND_DMG := 45
static func _clock_hazards(s: SimState) -> void:
	_bell(s)
	if Stage.hand_state(s) != 2: return
	var a1 := Stage.hand_angle(s)
	var a0 := a1 - (4096 + Stage.CLOCK_SWEEP - 1) / Stage.CLOCK_SWEEP
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_PCHANGE_IN]: continue
		if f[D.F_Y] >= Stage.HAND_H: continue
		var r := FX.isqrt(f[D.F_X] * f[D.F_X] + f[D.F_Z] * f[D.F_Z])
		if r < Stage.HAND_R0 or r > Stage.HAND_R1: continue
		var w := Stage.HAND_W * 652 / maxi(r, 1)         # the hand's half-width as an angle at this radius
		var d := (FX.atan2_q(f[D.F_X], f[D.F_Z]) - a0 + w) & FX.ANG_MASK
		if d > a1 - a0 + 2 * w: continue
		_damage(s, -1, f, p, f, HAND_DMG, 20, 140, 240, D.HF_KNOCKDOWN, (a1 + 1024) & FX.ANG_MASK)

## Clawtrap Arcade: the claw bowls over anyone low in its lane as it passes (checked against the
## stretch it covered this tick, so it can't skip anyone), smashes loose cargo it runs into, and at
## the end of its run drops a prize capsule (a treasure chest) at the far end of the lane.
const CLAW_DMG := 40
const CLAW_PRIZES := 3            # no prize while this many chests lie about
static func _arcade_hazards(s: SimState) -> void:
	var st := Stage.claw_state(s)
	if st != 2: return
	var lane := Stage.claw_lane(s)
	var dir := Stage.claw_dir(s)
	var x1 := Stage.claw_x_at(s, s.stage_timer)
	var x0 := Stage.claw_x_at(s, s.stage_timer - 1) if s.stage_timer % Stage.CLAW_EVERY > Stage.CLAW_SWEEP_AT else x1
	var lo := mini(x0, x1) - Stage.CLAW_R
	var hi := maxi(x0, x1) + Stage.CLAW_R
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_Y] >= Stage.CLAW_H: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_HELP, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_PCHANGE_IN]: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		if absi(f[D.F_Z] - lane) > Stage.CLAW_HW + r or f[D.F_X] < lo - r or f[D.F_X] > hi + r: continue
		_damage(s, -1, f, p, f, CLAW_DMG, 22, 170, 230, D.HF_KNOCKDOWN, 1024 if dir > 0 else 3072)
	var cg := _cargo_at(s, x1, 600, lane, Stage.CLAW_HW)
	if cg >= 0: _hurt_cargo(s, cg, 3)
	if s.stage_timer % Stage.CLAW_EVERY == Stage.CLAW_EVERY - 1 and s.item_mask & ITEM_MASK_ALL != 0:
		var n := 0
		for it in s.items:
			if it[D.I_KIND] == IK_CHEST and it[D.I_STATE] != D.IS_NONE: n += 1
		if n < CLAW_PRIZES:
			var px := dir * (Stage.half(s) - 1300)
			var ci := _spawn_item(s, IK_CHEST, px, 3200, lane)
			s.items[ci][D.I_VY] = 0

## Rail Runner: the lever springs back to the main line after a while; the low bridge's girder knocks down anyone up
## high as it passes over (checked against the stretch it swept this tick, so it can't skip anyone). The viaduct's
## jolts are a floor push (Stage.floor_push), the steam valves are pads (_update_objs).
const LOWB_DMG := 60
static func _rail_hazards(s: SimState) -> void:
	if Stage.on_viaduct(s) and Stage.lever_ago(s) >= Stage.VIADUCT_TIME: toggle_switch(s, Stage.RAIL_LEVER, -1)
	if Stage.lowbridge_state(s) != 2: return
	var t := s.stage_timer % Stage.LOWB_EVERY
	var x1 := Stage.girder_x_at(t)
	var x0 := Stage.girder_x_at(t - 1) if t > Stage.LOWB_SWEEP_AT else x1
	var lo := mini(x0, x1) - Stage.GIRDER_HW
	var hi := maxi(x0, x1) + Stage.GIRDER_HW
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_Y] < Stage.LOWB_Y: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_HELP, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_PCHANGE_IN]: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		if f[D.F_X] < lo - r or f[D.F_X] > hi + r: continue
		_damage(s, -1, f, p, f, LOWB_DMG, 24, 170, 140, D.HF_KNOCKDOWN, 3072)   # swept off backwards (-X)

## Stormbreak Galleon: the helm only turns on the open sea (held while she breaks up on the reef); its boom swinging
## across the stern knocks down whoever is up high in its sweep (checked against the angle it swept this tick, so it
## can't skip anyone; deck level passes under it). The heel's shove is a floor push (Stage.floor_push).
const SPAR_DMG := 60   # (BOOM_* is the boomerang's)
const HAZARD_SKIP := [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_HELP, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_MAGNET, D.S_PCHANGE_IN]
static func _ship_hazards(s: SimState) -> void:
	if obj_kind(s, Stage.SHIP_HELM) != D.OBJ_SWITCH: return
	if s.stage_phase == Stage.PH_SINK:
		var hb := Stage.SHIP_HELM * D.O_SIZE
		s.objs[hb + D.O_TIMER] = maxi(s.objs[hb + D.O_TIMER], 2)   # (breaking up: the wheel won't turn; _update_objs counts one off)
		return
	if not Stage.boom_swinging(s): return
	var u := Stage.heel_t(s)
	var a0 := Stage.boom_angle_at(s, u - 1)
	var a1 := Stage.boom_angle_at(s, u)
	var lo := mini(a0, a1)
	var hi := maxi(a0, a1)
	var px: int = Stage.BOOM_PIVOT[0]
	var pz: int = Stage.BOOM_PIVOT[1]
	var dir := 1024 if Stage.heel_dir(s) > 0 else 3072   # (swept off toward the low rail)
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0 or f[D.F_Y] < Stage.BOOM_Y: continue
		if f[D.F_STATE] in HAZARD_SKIP: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		var dx: int = f[D.F_X] - px
		var dz: int = f[D.F_Z] - pz
		var d := FX.isqrt(dx * dx + dz * dz)
		if d > Stage.BOOM_LEN + r: continue
		var w := mini((Stage.BOOM_HW + r) * 652 / maxi(d, 1), 1024)   # (its thickness and their girth, as an angle out there)
		var fa := FX.atan2_q(dx, dz)
		if fa < lo - w or fa > hi + w: continue
		_damage(s, -1, f, p, f, SPAR_DMG, 24, 170, 140, D.HF_KNOCKDOWN, dir)

## Castaway Island: the X digs up an item the tick after it's dug (a hit, a blast: Sim.blast_objs; or, while it's
## ready, a thrown thing or a dropped stone coming down on it).
static func _island_hazards(s: SimState) -> void:
	if obj_kind(s, Stage.ISLAND_DIG) != D.OBJ_SWITCH: return
	if Stage.dig_ago(s) == 1: _dig_give(s)
	if not Stage.dig_ready(s): return
	var pos: Array = Stage.layout(s)["objs"][Stage.ISLAND_DIG]["pos"]
	var rr := Stage.DIG_R
	for it in s.items:
		if it[D.I_STATE] != D.IS_FLYING or it[D.I_VY] >= 0 or it[D.I_Y] > 600: continue
		var k: int = it[D.I_KIND]
		if k == IK_BULLET or k == IK_BOLT or k == IK_EXPLOSION or k == IK_GUST or k == IK_HOOK or k == IK_ROCKET or k == IK_FIRE: continue
		var dx: int = it[D.I_X] - pos[0]
		var dz: int = it[D.I_Z] - pos[2]
		if dx * dx + dz * dz > rr * rr: continue
		toggle_switch(s, Stage.ISLAND_DIG, it[D.I_OWNER])
		return
	for st in s.stones:
		if st[D.G_STATE] != D.GS_FREE or st[D.G_VY] >= 0 or st[D.G_Y] > 600: continue
		var sx: int = st[D.G_X] - pos[0]
		var sz: int = st[D.G_Z] - pos[2]
		if sx * sx + sz * sz > rr * rr: continue
		toggle_switch(s, Stage.ISLAND_DIG, -1)
		return

## The X gives up its treasure: one thing a chest could hold (a bomb with BOMBS ONLY) pops up out of the sand; nothing
## with items off.
static func _dig_give(s: SimState) -> void:
	if s.item_rate == 0 or s.item_mask & ITEM_MASK_ALL == 0: return
	var pos: Array = Stage.layout(s)["objs"][Stage.ISLAND_DIG]["pos"]
	var kind := IK_BOMB if s.mutators & MUT_BOMBS_ONLY != 0 else _chest_pick(s)
	var ii := _spawn_item(s, kind, pos[0], 200, pos[2])
	s.items[ii][D.I_VY] = 90

## Skyhook Dock: the cargo winch's net, swinging round its arc, knocks down whoever is low in its path (checked against
## the angle it swept this tick), credited to whoever hit the winch; never them or their side.
const WINCH_DMG := 50
static func _dock_hazards(s: SimState) -> void:
	if Stage.winch_state(s) != 2: return
	var k := Stage.winch_ago(s) - Stage.WINCH_WARN
	var a0 := Stage.net_angle_at(s, k - 1)
	var a1 := Stage.net_angle_at(s, k)
	var lo := mini(a0, a1)
	var hi := maxi(a0, a1)
	var own := obj_field(s, Stage.DOCK_WINCH, D.O_OWNER)
	if own >= s.fighters.size() or (own >= 0 and s.fighters[own][D.F_ACTIVE] == 0): own = -1
	var sgn := Stage.winch_dir(s)
	var wx: int = Stage.WINCH_AT[0]
	var wz: int = Stage.WINCH_AT[1]
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0 or f[D.F_Y] >= Stage.NET_H: continue
		if (own >= 0 and (q == own or _ally(s, own, q))) or f[D.F_STATE] in HAZARD_SKIP: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		var dx: int = f[D.F_X] - wx
		var dz: int = f[D.F_Z] - wz
		var d := FX.isqrt(dx * dx + dz * dz)
		if absi(d - Stage.NET_R) > Stage.NET_HW + r / 2: continue
		var w := mini((Stage.NET_HW + r / 2) * 652 / maxi(d, 1), 1024)
		var fa := FX.atan2_q(dx, dz)
		if fa < lo - w or fa > hi + w: continue
		_damage(s, own, s.fighters[own] if own >= 0 else f, q, f, WINCH_DMG, 24, 150, 150, D.HF_KNOCKDOWN, (fa + 1024 * sgn) & FX.ANG_MASK)

## Object i's O_OWNER as a seat that can be credited (-1: the stage, or someone no longer in the match).
static func _obj_owner(s: SimState, i: int) -> int:
	var own := obj_field(s, i, D.O_OWNER)
	if own >= s.fighters.size() or (own >= 0 and s.fighters[own][D.F_ACTIVE] == 0): return -1
	return own

## Gearworks Foundry's molten ladle (Stage.ladle_state): its lever is held while the flood (or the burst) is coming; while
## it pours, whoever is low in the stretch of its channel the stream has reached is burned and bounced out over the
## channel's nearer side, credited to whoever pulled the lever, never them or their side.
const LADLE_DMG := 35
static func _ladle(s: SimState) -> void:
	if obj_kind(s, Stage.FOUNDRY_LADLE) != D.OBJ_SWITCH: return
	if Stage.ladle_locked(s):
		var lb := Stage.FOUNDRY_LADLE * D.O_SIZE
		s.objs[lb + D.O_TIMER] = maxi(s.objs[lb + D.O_TIMER], 2)   # (held: _update_objs counts one off)
	if Stage.ladle_state(s) != 2: return
	var own := _obj_owner(s, Stage.FOUNDRY_LADLE)
	var front := Stage.pour_front(s)
	var x1: int = Stage.LADLE_STRIP[1]
	var z0: int = Stage.LADLE_STRIP[2]
	var z1: int = Stage.LADLE_STRIP[3]
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0 or f[D.F_Y] >= Stage.LADLE_H: continue
		if (own >= 0 and (q == own or _ally(s, own, q))) or f[D.F_STATE] in HAZARD_SKIP: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		if f[D.F_X] < front - r or f[D.F_X] > x1 + r or f[D.F_Z] < z0 - r / 2 or f[D.F_Z] > z1 + r / 2: continue
		_damage(s, own, s.fighters[own] if own >= 0 else f, q, f, LADLE_DMG, 20, 90, 280, D.HF_LAUNCH, 0 if f[D.F_Z] * 2 >= z0 + z1 else 2048)

## Clocktower Square's bell (Stage.bell_state): held while the clock strikes; as it rings, whoever stands on high ground
## near it is shaken off, and the shockwave running out knocks down whoever is on the cobbles as it passes them (checked
## against the band it covered this tick, so it can't skip anyone); never the ringer or their side.
const BELL_DMG := 20
const BELL_SHAKE_DMG := 15
static func _bell(s: SimState) -> void:
	if obj_kind(s, Stage.CLOCK_BELL) != D.OBJ_SWITCH: return
	if Stage.bell_locked(s):
		var bb := Stage.CLOCK_BELL * D.O_SIZE
		s.objs[bb + D.O_TIMER] = maxi(s.objs[bb + D.O_TIMER], 2)
	if Stage.bell_state(s) != 2: return
	var u := Stage.bell_ago(s) - Stage.BELL_WIND
	var r0 := Stage.bell_radius_at(u - 1)
	var r1 := Stage.bell_radius_at(u)
	var own := _obj_owner(s, Stage.CLOCK_BELL)
	var bx: int = Stage.BELL_AT[0]
	var bz: int = Stage.BELL_AT[1]
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0: continue
		if (own >= 0 and (q == own or _ally(s, own, q))) or f[D.F_STATE] in HAZARD_SKIP: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		var dx: int = f[D.F_X] - bx
		var dz: int = f[D.F_Z] - bz
		var d := FX.isqrt(dx * dx + dz * dz)
		var away := FX.atan2_q(dx, dz) if d > 0 else (f[D.F_FACE] + 2048) & FX.ANG_MASK
		var att: PackedInt32Array = s.fighters[own] if own >= 0 else f
		if f[D.F_Y] >= Stage.BELL_LOW:
			# up on something as it rings: shaken off it (in the air: missed)
			if u == 0 and f[D.F_GROUNDED] == 1 and d <= Stage.BELL_SHAKE_R + r:
				_damage(s, own, att, q, f, BELL_SHAKE_DMG, 20, 150, 230, D.HF_LAUNCH, away)
			continue
		if d + r <= r0 or d - r > r1: continue   # (the ring has passed them already, or hasn't reached them yet)
		_damage(s, own, att, q, f, BELL_DMG, 20, 130, 160, D.HF_KNOCKDOWN, away)

## Rivetworks Depot's cart (Stage.cart_state): rolling, it rams whoever is low on the track where it is (knocked down
## ahead of it, along the track), credited to whoever sent it, never them or their side; cargo in its way is smashed.
const CART_DMG := 50
static func _cart(s: SimState) -> void:
	if obj_kind(s, Stage.DEPOT_CART) != D.OBJ_SWITCH or Stage.cart_state(s) != 2: return
	var u := Stage.cart_ago(s) - Stage.CART_WARN
	if u <= 0: return   # (it hasn't moved yet)
	var x := Stage.cart_x_at(s, u)
	var dir := Stage.cart_dir(s)
	var own := _obj_owner(s, Stage.DEPOT_CART)
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0 or f[D.F_Y] >= Stage.CART_TOP: continue
		if (own >= 0 and (q == own or _ally(s, own, q))) or f[D.F_STATE] in HAZARD_SKIP: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		if absi(f[D.F_X] - x) > Stage.CART_HL + r or absi(f[D.F_Z] - Stage.CART_Z) > Stage.CART_HW + r / 2: continue
		_damage(s, own, s.fighters[own] if own >= 0 else f, q, f, CART_DMG, 24, 220, 160, D.HF_KNOCKDOWN, 1024 if dir > 0 else 3072)
	var cg := _cargo_at(s, x + dir * Stage.CART_HL, 500, Stage.CART_Z, Stage.CART_HW)
	if cg >= 0: _hurt_cargo(s, cg, 3)

## Sunscorch Ruins' sun idol (Stage.roll_state): held while the avenues' boulder is coming; while its stone ball rolls
## down the lane, whoever is low where it passes (the stretch it covered this tick, so it can't skip anyone) is knocked
## down and out of the lane toward the nearer side, credited to whoever hit the idol, never them or their side; cargo in
## its way is smashed.
const ROLL_DMG := 45
static func _idol(s: SimState) -> void:
	if obj_kind(s, Stage.RUINS_IDOL) != D.OBJ_SWITCH: return
	if Stage.idol_locked(s):
		var ib := Stage.RUINS_IDOL * D.O_SIZE
		s.objs[ib + D.O_TIMER] = maxi(s.objs[ib + D.O_TIMER], 2)   # (held: _update_objs counts one off)
	if Stage.roll_state(s) != 2: return
	var u := Stage.idol_ago(s) - Stage.ROLL_WARN
	var z1 := Stage.roll_z_at(u)
	var z0 := Stage.roll_z_at(u - 1)
	var own := _obj_owner(s, Stage.RUINS_IDOL)
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0 or f[D.F_Y] >= Stage.ROLL_H: continue
		if (own >= 0 and (q == own or _ally(s, own, q))) or f[D.F_STATE] in HAZARD_SKIP: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		if absi(f[D.F_X] - Stage.ROLL_X) > Stage.ROLL_R + r: continue
		if f[D.F_Z] > z0 + Stage.ROLL_R + r or f[D.F_Z] < z1 - Stage.ROLL_R - r: continue
		var side := 400 if f[D.F_X] < Stage.ROLL_X else -400   # (bowled on down the lane and out over its nearer side)
		_damage(s, own, s.fighters[own] if own >= 0 else f, q, f, ROLL_DMG, 24, 200, 220, D.HF_KNOCKDOWN, (2048 + side) & FX.ANG_MASK)
	var cg := _cargo_at(s, Stage.ROLL_X, 500, z1 - Stage.ROLL_R, Stage.ROLL_R)
	if cg >= 0: _hurt_cargo(s, cg, 3)

## Frostpeak Observatory's snowball cannon (Stage.cannon_state): held while the icicles are coming. Hit, it turns after
## its owner's nearest foe (Sim._crane_pick, as Scrapjaw's magnet hunts), holds that aim and fires its snowballs down the
## line: each one splats on the first body it reaches that's low enough to be in its way (never the owner's side:
## SNOW_DMG and a slip along the line, credited to the owner), on a block, on cargo or at the wall. The barrel's angle and
## the spent snowballs live in its switch record (O_A, O_HP bits). Idle, it swings back to face the courtyard.
const SNOW_DMG := 8
static func _snow_cannon(s: SimState) -> void:
	if obj_kind(s, Stage.FROST_CANNON) != D.OBJ_SWITCH: return
	var b := Stage.FROST_CANNON * D.O_SIZE
	if Stage.cannon_locked(s): s.objs[b + D.O_TIMER] = maxi(s.objs[b + D.O_TIMER], 2)   # (held)
	var st := Stage.cannon_state(s)
	var yaw: int = s.objs[b + D.O_A]
	if st == 0:
		if yaw != Stage.CANNON_FACE: s.objs[b + D.O_A] = FX.turn_toward(yaw, Stage.CANNON_FACE, Stage.CANNON_TURN / 2)
		return
	var a := Stage.cannon_ago(s)
	var own := _obj_owner(s, Stage.FROST_CANNON)
	var cx: int = Stage.CANNON_AT[0]
	var cz: int = Stage.CANNON_AT[1]
	if st == 1:
		s.objs[b + D.O_HP] = 0   # (a fresh volley: none spent)
		if a < Stage.CANNON_TRACK and own >= 0:
			var q := _crane_pick(s, own)
			if q >= 0:
				var t: PackedInt32Array = s.fighters[q]
				s.objs[b + D.O_A] = FX.turn_toward(yaw, FX.atan2_q(t[D.F_X] - cx, t[D.F_Z] - cz), Stage.CANNON_TURN)
		return
	var sn := FX.sin_q(yaw)
	var cs := FX.cos_q(yaw)
	var half := Stage.half(s)
	for k in Stage.CANNON_SHOTS:
		if (s.objs[b + D.O_HP] >> k) & 1 == 1: continue
		var d1 := Stage.snow_d(k, a)
		if d1 < 0: continue
		var d0 := maxi(d1 - Stage.SNOW_SPEED, Stage.SNOW_MUZZLE)
		var best := -1
		var bd := 1 << 30
		for q in s.fighters.size():
			var f: PackedInt32Array = s.fighters[q]
			if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0: continue
			if (own >= 0 and (q == own or _ally(s, own, q))) or f[D.F_STATE] in HAZARD_SKIP: continue
			if f[D.F_Y] > Stage.SNOW_Y + Stage.SNOW_R or f[D.F_Y] + FighterDB.hurt_h[f[D.F_CHAR]] < Stage.SNOW_Y - Stage.SNOW_R: continue
			var rr: int = FighterDB.hurt_r[f[D.F_CHAR]] + Stage.SNOW_R
			var rx: int = f[D.F_X] - cx
			var rz: int = f[D.F_Z] - cz
			var along := (rx * sn + rz * cs) >> 12
			var perp := (rx * cs - rz * sn) >> 12
			if absi(perp) > rr or along < d0 - rr or along > d1 + rr: continue
			if along < bd:
				bd = along
				best = q
		if best >= 0:
			s.objs[b + D.O_HP] |= 1 << k
			var g: PackedInt32Array = s.fighters[best]
			_damage(s, own, s.fighters[own] if own >= 0 else g, best, g, SNOW_DMG, 18, 150, 0, 0, yaw)
			continue
		var bx := cx + (d1 * sn >> 12)
		var bz := cz + (d1 * cs >> 12)
		if absi(bx) > half or absi(bz) > half or Stage.solid_at(s, bx, Stage.SNOW_Y, bz) >= 0 or _cargo_at(s, bx, Stage.SNOW_Y, bz, Stage.SNOW_R) >= 0:
			s.objs[b + D.O_HP] |= 1 << k   # (splat)

## A body (fighter f, radius r) inside one of Clawtrap Arcade's bumpers (solid round blocks, Stage.BUMPERS) and lower than
## its top: pushed out to its side.
static func _push_out_of_bumpers(f: PackedInt32Array, r: int) -> void:
	if f[D.F_Y] >= Stage.BUMPER_H: return
	for bp in Stage.BUMPERS:
		var dx: int = f[D.F_X] - bp[0]
		var dz: int = f[D.F_Z] - bp[1]
		var min_d: int = r + Stage.BUMPER_R
		var d2 := dx * dx + dz * dz
		if d2 >= min_d * min_d: continue
		if d2 == 0:
			dx = 0; dz = -1; d2 = 1   # (dead centre: out toward the wall)
		var d := maxi(FX.isqrt(d2), 1)
		f[D.F_X] = bp[0] + dx * min_d / d
		f[D.F_Z] = bp[1] + dz * min_d / d

## A pinball bumper (OBJ_BUMPER, Stage's header; its body is the entry's "pos", one of Stage.BUMPERS): each seat's wait
## runs down; whoever touches it (feet under its top; not knocked down, held, on a pole or a zip line) and isn't waiting
## is bounced straight away from it: on their feet a stagger (BUMP_DMG with hazards on; the stage's, nobody's), in the
## air or knocked flying just sent away; then it leaves them be for BUMP_CD. Loose things flying into it ricochet off it
## (their thrower's still), lying ones are pushed clear, free stones hop away.
const BUMP_DMG := 6
const BUMP_KB := 210              # the stagger's push (weight 100)
const BUMP_FLY := 150             # mm a tick away for someone in the air (or flying, or shrugging blows off)
const BUMP_ITEM := 130            # at least this fast away for a loose thing
const BUMP_SKIP := [D.S_KO, D.S_HELP, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_MAGNET, D.S_HANG, D.S_PCHANGE_IN, D.S_DOWN, D.S_GETUP]
static func _bumper_tick(s: SimState, i: int, e: Dictionary) -> void:
	var b := i * D.O_SIZE
	var cds: int = s.objs[b + D.O_HP]
	if cds != 0:
		var nc := 0
		for q in 4:
			var c := (cds >> (q * 7)) & 127
			if c > 0: nc |= (c - 1) << (q * 7)
		cds = nc
	var pos: Array = e["pos"]
	var bx: int = pos[0]
	var bz: int = pos[1]
	for q in mini(s.fighters.size(), 4):
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_GHOST] > 0 or f[D.F_Y] >= Stage.BUMPER_H or f[D.F_STATE] in BUMP_SKIP: continue
		if (cds >> (q * 7)) & 127 != 0: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		var dx: int = f[D.F_X] - bx
		var dz: int = f[D.F_Z] - bz
		var reach: int = Stage.BUMPER_R + r + Stage.BUMP_TOUCH
		if dx * dx + dz * dz > reach * reach: continue
		if _holding(s, f, IK_TANK): continue   # (a tank just rolls up against it)
		var dir := FX.atan2_q(dx, dz) if dx != 0 or dz != 0 else (f[D.F_FACE] + 2048) & FX.ANG_MASK
		var st := f[D.F_STATE]
		if f[D.F_GROUNDED] == 1 and f[D.F_INVULN] == 0 and st != D.S_LAUNCHED and st != D.S_THROWN:
			_damage(s, -1, f, q, f, BUMP_DMG if s.hazards == 1 else 0, 14, BUMP_KB, 0, 0, dir)
		if f[D.F_STATE] != D.S_HITSTUN:   # (in the air, flying, invulnerable, or it shrugged the blow off: just sent away)
			f[D.F_VX] = BUMP_FLY * FX.sin_q(dir) >> 12
			f[D.F_VZ] = BUMP_FLY * FX.cos_q(dir) >> 12
		cds |= Stage.BUMP_CD << (q * 7)
		s.objs[b + D.O_OWNER] = q
		s.objs[b + D.O_LAST] = s.frame
	s.objs[b + D.O_HP] = cds
	for it in s.items:
		var ist: int = it[D.I_STATE]
		if (ist != D.IS_FLYING and ist != D.IS_GROUND) or it[D.I_Y] >= Stage.BUMPER_H: continue
		var k: int = it[D.I_KIND]
		if k == IK_FIRE or k == IK_EXPLOSION or k == IK_CANNON or k == IK_TANK or k == IK_GUST or k == IK_HOOK: continue
		if (k == IK_CYCLONEBOMB and it[D.I_USES] == CYCLONE_MARK) or (k == IK_BOOMERANG and (it[D.I_HP] & BOOM_FLAG)): continue
		var dx: int = it[D.I_X] - bx
		var dz: int = it[D.I_Z] - bz
		var reach: int = Stage.BUMPER_R + ITEM_SOLID_R
		var d2 := dx * dx + dz * dz
		if d2 >= reach * reach: continue
		if d2 == 0:
			dx = 0; dz = -1; d2 = 1
		var d := maxi(FX.isqrt(d2), 1)
		it[D.I_X] = bx + dx * (reach + 20) / d
		it[D.I_Z] = bz + dz * (reach + 20) / d
		if ist == D.IS_FLYING:
			var sp := maxi(FX.isqrt(it[D.I_VX] * it[D.I_VX] + it[D.I_VZ] * it[D.I_VZ]), BUMP_ITEM)
			it[D.I_VX] = sp * dx / d
			it[D.I_VZ] = sp * dz / d
		s.objs[b + D.O_OWNER] = -1
		s.objs[b + D.O_LAST] = s.frame
	for g in s.stones:
		if g[D.G_STATE] != D.GS_FREE or g[D.G_Y] >= Stage.BUMPER_H: continue
		var dx: int = g[D.G_X] - bx
		var dz: int = g[D.G_Z] - bz
		var reach: int = Stage.BUMPER_R + STONE_SOLID_R
		var d2 := dx * dx + dz * dz
		if d2 >= reach * reach: continue
		if d2 == 0:
			dx = 0; dz = -1; d2 = 1
		var d := maxi(FX.isqrt(d2), 1)
		g[D.G_X] = bx + dx * (reach + 20) / d
		g[D.G_Z] = bz + dz * (reach + 20) / d
		g[D.G_VX] = BUMP_ITEM * dx / d
		g[D.G_VZ] = BUMP_ITEM * dz / d
		g[D.G_VY] = maxi(g[D.G_VY], 90)
		s.objs[b + D.O_OWNER] = -1
		s.objs[b + D.O_LAST] = s.frame

## Hollowmoor Manor: the chandelier landing knocks down whoever is in its ring (not those high up, or already down);
## a fall through the open trapdoors into the cellar costs a little (never the last point); the bookcases whisk
## whoever stands in front of one round to the other. The trapdoors and the cellar's springs are objects
## (_update_objs); the fallen chandelier's block is a platform (Stage.chand_top).
const CHAND_DMG := 70
const CELLAR_DMG := 30
const MANOR_SKIP := [D.S_KO, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_HANG, D.S_PCHANGE_IN]
static func _manor_hazards(s: SimState) -> void:
	var t := s.stage_timer % Stage.CHAND_EVERY
	if s.hazards == 1 and t == Stage.CHAND_LAND_AT:
		var sp: Array = Stage.CHAND_SPOTS[Stage.chand_which(s)]
		for p in s.fighters.size():
			var f: PackedInt32Array = s.fighters[p]
			if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0: continue
			if f[D.F_STATE] in MANOR_SKIP or f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP]: continue
			if f[D.F_Y] < Stage.HALL_Y - 300 or f[D.F_Y] > Stage.HALL_Y + Stage.CHAND_HIT_H: continue
			var dx: int = f[D.F_X] - sp[0]
			var dz: int = f[D.F_Z] - sp[1]
			var reach: int = Stage.CHAND_R + FighterDB.hurt_r[f[D.F_CHAR]] / 2
			if dx * dx + dz * dz > reach * reach: continue
			var dir: int = FX.atan2_q(dx, dz) if dx != 0 or dz != 0 else f[D.F_FACE]
			_damage(s, -1, f, p, f, CHAND_DMG, 24, 150, 170, D.HF_KNOCKDOWN, dir)   # flattened, thrown out of the ring
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_GHOST] > 0: continue
		# through the trapdoors: the tick the feet went below the hall floor (the fall itself is the stage's floor)
		if s.hazards == 1 and f[D.F_HP] > 1 and f[D.F_VY] < 0 and f[D.F_Y] < Stage.HALL_Y and f[D.F_Y] - f[D.F_VY] >= Stage.HALL_Y \
				and Stage.in_trap(f[D.F_X], f[D.F_Z]):
			var dmg: int = CELLAR_DMG * int(FighterDB.defs[f[D.F_CHAR]].get("defense_q12", 4096)) >> 12
			if f[D.F_PC] > 0: dmg = dmg / 2
			f[D.F_HP] = maxi(f[D.F_HP] - dmg, 1)
	if s.stage_timer % Stage.BOOK_EVERY == Stage.BOOK_SWAP_AT:
		var moves: Array = []
		for p in s.fighters.size():
			var f: PackedInt32Array = s.fighters[p]
			if f[D.F_ACTIVE] == 0 or f[D.F_GHOST] > 0 or f[D.F_STATE] in MANOR_SKIP: continue
			if f[D.F_Y] < Stage.HALL_Y - 100 or f[D.F_Y] > Stage.HALL_Y + Stage.BOOK_REACH_H: continue
			var k := Stage.book_zone(f[D.F_X], f[D.F_Z])
			if k >= 0: moves.append([p, k])
		for m in moves:   # (everyone found first, then all moved: two on opposite sides swap places)
			var f: PackedInt32Array = s.fighters[m[0]]
			var to: Array = Stage.book_through(m[1], f[D.F_X], f[D.F_Z])
			var vx := f[D.F_VX]
			var vz := f[D.F_VZ]
			f[D.F_X] = to[0]
			f[D.F_Z] = to[1]
			if m[1] == 0:   # a quarter turn round: A's wall faces -Z, B's -X
				f[D.F_VX] = vz; f[D.F_VZ] = -vx
				f[D.F_FACE] = (f[D.F_FACE] + 1024) & FX.ANG_MASK
			else:
				f[D.F_VX] = -vz; f[D.F_VZ] = vx
				f[D.F_FACE] = (f[D.F_FACE] - 1024) & FX.ANG_MASK
			_wall_clamp(s, f)

## Canopy Village: the coconuts land on their zone, knocking down whoever is in it (on the deck or in the air over it;
## not those already down); a fall from up in the canopy onto the net costs a little (never the last point, not credited
## to anyone, no hitstun; off with hazards off). SimState.gimmick[p] (seats 0-3) is 1 while seat p was last standing up
## in the canopy (on a deck, a bridge, a roof or riding the zip line), 0 once down on the net: landing on the net with it
## set is the fall. The bridges, the zip line and the mushrooms are objects (_update_objs).
const COCO_DMG := 50
const CANOPY_FALL_DMG := 25
const COCO_SKIP := [D.S_KO, D.S_GRABBED, D.S_PCHANGE_IN, D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_HELP]
static func _canopy_hazards(s: SimState) -> void:
	if s.hazards == 1 and s.stage_timer % Stage.COCO_EVERY == Stage.COCO_HIT_AT:
		var sp: Array = Stage.coco_spot(s)
		for p in s.fighters.size():
			var f: PackedInt32Array = s.fighters[p]
			if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0: continue
			if f[D.F_STATE] in COCO_SKIP or f[D.F_Y] < int(sp[2]) - 300: continue
			if not Stage.in_coco(s, f[D.F_X], f[D.F_Z], FighterDB.hurt_r[f[D.F_CHAR]]): continue
			var dx: int = f[D.F_X] - sp[0]
			var dz: int = f[D.F_Z] - sp[1]
			var dir: int = FX.atan2_q(dx, dz) if dx != 0 or dz != 0 else f[D.F_FACE]
			_damage(s, -1, f, p, f, COCO_DMG, 24, 110, 160, D.HF_KNOCKDOWN, dir)   # bonked flat, out of the zone
	for p in mini(s.fighters.size(), 4):
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_GHOST] > 0: continue
		var st := f[D.F_STATE]
		if st == D.S_ZIP or (f[D.F_GROUNDED] == 1 and f[D.F_Y] >= Stage.CANOPY_UP_Y):
			s.gimmick[p] = 1
		elif f[D.F_GROUNDED] == 1 and f[D.F_Y] < Stage.NET_Y and s.gimmick[p] != 0:
			s.gimmick[p] = 0
			if s.hazards == 1 and f[D.F_HP] > 1 and st != D.S_KO and st != D.S_HELP:
				var dmg: int = CANOPY_FALL_DMG * int(FighterDB.defs[f[D.F_CHAR]].get("defense_q12", 4096)) >> 12
				if f[D.F_PC] > 0: dmg = dmg / 2
				f[D.F_HP] = maxi(f[D.F_HP] - dmg, 1)

## Scrapjaw Yard: the crusher's press hits the bed. Whoever is in its mouth and not high up (not those already down,
## flying or held) takes CRUSH_DMG and is knocked down and out of it toward -X; loose things in it are crushed to
## nothing (not a cannon, a tank, flames or a blast), stones are spat back out in front of it. Hazards off: none. The
## conveyor is a floor push (Stage.floor_push), the magnet crane an object (_update_objs, _crane_tick).
const CRUSH_DMG := 90
const CRUSH_SKIP := [D.S_KO, D.S_GRABBED, D.S_PCHANGE_IN, D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_HELP, D.S_MAGNET]
static func _scrap_hazards(s: SimState) -> void:
	if s.hazards == 0 or s.stage_timer % Stage.CRUSH_EVERY != Stage.CRUSH_HIT_AT: return
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_GHOST] > 0: continue
		if f[D.F_STATE] in CRUSH_SKIP or f[D.F_Y] >= Stage.CRUSH_HIT_H: continue
		if not Stage.in_crush(f[D.F_X], f[D.F_Z], FighterDB.hurt_r[f[D.F_CHAR]]): continue
		_damage(s, -1, f, p, f, CRUSH_DMG, 24, 110, 150, D.HF_KNOCKDOWN, 3072)   # flattened, flung out toward -X (3-4 m)
	for it in s.items:
		if it[D.I_STATE] != D.IS_GROUND or it[D.I_Y] >= Stage.CRUSH_HIT_H or not Stage.in_crush(it[D.I_X], it[D.I_Z]): continue
		var k: int = it[D.I_KIND]
		if k == IK_CANNON or k == IK_TANK or k == IK_FIRE or k == IK_EXPLOSION: continue
		it[D.I_STATE] = D.IS_NONE
	for st in s.stones:
		if st[D.G_STATE] != D.GS_FREE or st[D.G_Y] >= Stage.CRUSH_HIT_H or not Stage.in_crush(st[D.G_X], st[D.G_Z]): continue
		st[D.G_X] = Stage.CRUSH_BOX[0] - 900
		st[D.G_Y] = maxi(st[D.G_Y], 300)
		st[D.G_VX] = -50; st[D.G_VY] = 140; st[D.G_VZ] = 0

## Frostpeak: the icicles come down on their three spots.
const ICICLE_DMG := 75
static func _frost_hazards(s: SimState) -> void:
	_snow_cannon(s)
	if not Stage.layout(s).get("icicles", false) or s.hazards == 0: return
	if s.stage_timer % Stage.ICICLE_EVERY != Stage.ICICLE_HIT_AT: return
	for sp in Stage.icicle_spots(s):
		for p in s.fighters.size():
			var f: PackedInt32Array = s.fighters[p]
			if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_STATE] == D.S_KO: continue
			var dx: int = f[D.F_X] - sp[0]
			var dz: int = f[D.F_Z] - sp[1]
			if dx * dx + dz * dz < Stage.ICICLE_R * Stage.ICICLE_R and f[D.F_Y] < 2400:
				_damage(s, -1, f, p, f, ICICLE_DMG, 24, 60, 160, D.HF_KNOCKDOWN, FX.atan2_q(dx, dz))
		var cg := _cargo_at(s, sp[0], 600, sp[1], 600)
		if cg >= 0: _hurt_cargo(s, cg, 2)

## Sunscorch Ruins: the boulder bowls over anyone low in its avenue as it passes; active spike
## tiles launch anyone standing on them. Once each per contact (the knockdown takes them out of it).
const BOULDER_DMG := 80
const SPIKE_DMG := 45
## The ruins' fire-breathing face: anyone low in the plaza's middle strip while it breathes is
## blasted away westward (once; the launch carries them clear).
static func _fire_face(s: SimState) -> void:
	if Stage.fire_state(s) != 2: return
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0 or f[D.F_Y] > 1800: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_HELP, D.S_GRABBED, D.S_PCHANGE_IN]: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		if f[D.F_X] < Stage.FIRE_TO_X - r or f[D.F_X] > Stage.FIRE_FROM_X or absi(f[D.F_Z]) > Stage.FIRE_HALF_W + r: continue
		_damage(s, -1, f, p, f, 45, 24, 140, 160, D.HF_LAUNCH, 3072)

## The ruins' slot machine: struck by an attack (hit sphere at hx, hy, hz, radius hr) while idle, its
## reels spin (the outcome is drawn now, shown as the reels stop).
static func _hit_slot(s: SimState, a: int, hx: int, hy: int, hz: int, hr: int) -> void:
	if not Stage.layout(s).get("slot", false) or s.gimmick[0] != 0: return
	if hx - hr > Stage.SLOT_X + 150 or hx + hr < Stage.SLOT_X - 50: return
	if absi(hz) > Stage.SLOT_HALF_W + hr or hy - hr > Stage.SLOT_Y + 600 or hy + hr < Stage.SLOT_Y - 600: return
	var r := FX.rng_next(s.rng)
	var roll := r % 100
	var a1 := (r >> 8) % 4
	var a2 := (a1 + 1 + (r >> 12) % 3) % 4
	if roll < 22:
		s.gimmick[2] = 4; s.gimmick[3] = 4; s.gimmick[4] = 4          # 7 7 7
	elif roll < 58:
		s.gimmick[2] = a1; s.gimmick[3] = a1; s.gimmick[4] = a2        # a pair
	else:
		s.gimmick[2] = a1; s.gimmick[3] = a2; s.gimmick[4] = (a2 + 1 + (r >> 16) % 2) % 4
		if s.gimmick[4] == a1: s.gimmick[4] = (a1 + 3) % 4
	s.gimmick[0] = 1
	s.gimmick[1] = 0
	s.gimmick[5] = a

static func _slot_tick(s: SimState) -> void:
	if s.gimmick[0] == 0: return
	s.gimmick[1] += 1
	if s.gimmick[0] == 1 and s.gimmick[1] >= Stage.SLOT_SPIN:
		var g1: int = s.gimmick[2]; var g2: int = s.gimmick[3]; var g3: int = s.gimmick[4]
		if g1 == 4 and g2 == 4 and g3 == 4:
			_slot_pay(s, [IK_FOOD, _chest_pick(s), IK_FURYCHARM if (s.frame & 1) == 0 else IK_WINDCHARM])
		elif g1 == g2 or g2 == g3 or g1 == g3:
			_slot_pay(s, [_chest_pick(s)])
		else:
			var b := _spawn_item(s, IK_BOMB, Stage.SLOT_X + 700, Stage.SLOT_Y + 300, 0)
			s.items[b][D.I_TIMER] = 110   # lit!
		s.gimmick[0] = 2
		s.gimmick[1] = 0
	elif s.gimmick[0] == 2 and s.gimmick[1] >= Stage.SLOT_COOL:
		s.gimmick[0] = 0
		s.gimmick[1] = 0

## A random allowed item from the chest table (food if nothing is).
static func _chest_pick(s: SimState) -> int:
	var total := 0
	for c in CHEST_CONTENTS:
		if item_allowed(s, c[0]): total += c[1]
	if total == 0: return IK_FOOD
	var r := FX.rng_next(s.rng) % total
	for c in CHEST_CONTENTS:
		if not item_allowed(s, c[0]): continue
		r -= c[1]
		if r < 0: return c[0]
	return IK_FOOD

static func _slot_pay(s: SimState, kinds: Array) -> void:
	for k in kinds.size():
		var z: int = (k - (kinds.size() - 1) / 2.0) * 900
		var i := _spawn_item(s, kinds[k], Stage.SLOT_X + 900 + k * 250, Stage.SLOT_Y + 500, z)
		s.items[i][D.I_VY] = 60

static func _ruins_hazards(s: SimState) -> void:
	_idol(s)
	_fire_face(s)
	_slot_tick(s)
	var bst := Stage.boulder_state(s)
	var sst := Stage.spike_state(s)
	if bst != 2 and sst != 2: return
	var lane: Array = Stage.boulder_lane(s)
	var bx := Stage.boulder_x(s)
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_INVULN] > 0: continue
		if f[D.F_STATE] in [D.S_LAUNCHED, D.S_DOWN, D.S_GETUP, D.S_KO, D.S_GRABBED, D.S_POLE, D.S_ZIP, D.S_PCHANGE_IN]: continue
		if bst == 2 and f[D.F_Y] < Stage.BOULDER_R * 2 + 300:
			# the ball against a point just above the fighter's feet: jump high enough and it rolls under
			var rr := Stage.BOULDER_R + 250
			var dx: int = f[D.F_X] - bx
			var dy: int = f[D.F_Y] + 150 - Stage.BOULDER_R
			var dz: int = f[D.F_Z] - lane[0]
			if dx * dx + dy * dy + dz * dz < rr * rr:
				var away := 1024 if lane[1] > 0 else 3072   # bowled along the way it's rolling
				_damage(s, -1, f, p, f, BOULDER_DMG, 24, 200, 260, D.HF_LAUNCH, away)
				continue
		if sst == 2 and f[D.F_GROUNDED] == 1 and f[D.F_Y] < 150 and Stage.on_spikes(s, f[D.F_X], f[D.F_Z]):
			_damage(s, -1, f, p, f, SPIKE_DMG, 20, 40, 300, D.HF_LAUNCH, f[D.F_FACE])

static func _set_phase(s: SimState, ph: int) -> void:
	var old_objs: Array = Stage.layout_of(s.stage_phase).get("objs", [])
	s.stage_phase = ph
	s.stage_timer = 0
	var new_objs: Array = Stage.layout_of(ph).get("objs", [])
	if not (old_objs.is_empty() and new_objs.is_empty()) and not is_same(old_objs, new_objs):
		_place_objs(s)   # a layout with other objects: theirs, fresh (the same list carries on as it was)

# =====================================================================
# Interactive stage objects (switches, breakable bridges, launch pads, zip lines). Static data: the phase
# layout's "objs" entries (Stage's header has the schema); state: SimState.objs, D.O_SIZE ints each.

## The current layout's objects, fresh: switches at their "on", bridges whole, pads rested. Anyone riding a zip line
## lets go (the lines may be different ones now).
static func _place_objs(s: SimState) -> void:
	var lay: Array = Stage.layout(s).get("objs", [])
	var o := PackedInt32Array()
	o.resize(lay.size() * D.O_SIZE)
	o.fill(0)
	for i in lay.size():
		var e: Dictionary = lay[i]
		var b := i * D.O_SIZE
		var k: int = e["kind"]
		o[b + D.O_KIND] = k
		o[b + D.O_OWNER] = -1
		o[b + D.O_LAST] = -1
		match k:
			D.OBJ_SWITCH:
				o[b + D.O_STATE] = 1 if int(e.get("on", 0)) != 0 else 0
			D.OBJ_BRIDGE:
				o[b + D.O_HP] = e.get("hp", BRIDGE_HP)
				o[b + D.O_A] = e["plat"]
			D.OBJ_DOOR:
				o[b + D.O_A] = e["plat"]
			D.OBJ_ZIP:
				var a: Array = e["a"]
				var z: Array = e["b"]
				var dx: int = z[0] - a[0]
				var dy: int = z[1] - a[1]
				var dz: int = z[2] - a[2]
				o[b + D.O_A] = FX.isqrt(dx * dx + dy * dy + dz * dz)
			D.OBJ_CRANE:
				var pk: Array = e.get("park", [0, 0])
				o[b + D.O_STATE] = Stage.CR_PARK
				o[b + D.O_HP] = pk[0]
				o[b + D.O_A] = pk[1]
			D.OBJ_TANK:
				o[b + D.O_HP] = e.get("hp", FISHTANK_HP)
				o[b + D.O_A] = e["plat"]
			D.OBJ_CLAM:
				o[b + D.O_A] = e["plat"]
	s.objs = o
	for f in s.fighters:
		if f[D.F_STATE] == D.S_ZIP or f[D.F_STATE] == D.S_MAGNET:
			f[D.F_POLE] = -1
			_set_state(f, D.S_AIR)

## Number of objects in this phase (SimState.objs records).
static func obj_count(s: SimState) -> int:
	return s.objs.size() / D.O_SIZE

## Object i's kind (D.OBJ_*; 0 if there's no such object).
static func obj_kind(s: SimState, i: int) -> int:
	return s.objs[i * D.O_SIZE + D.O_KIND] if i >= 0 and i < obj_count(s) else 0

## Object i's O_STATE: switch 0 off / 1 on, bridge 0 whole / 1 broken, pad 1 while it can launch (0 if no such object).
static func obj_state(s: SimState, i: int) -> int:
	return s.objs[i * D.O_SIZE + D.O_STATE] if i >= 0 and i < obj_count(s) else 0

## Any field (D.O_*) of object i (0 if there's no such object).
static func obj_field(s: SimState, i: int, field: int) -> int:
	return s.objs[i * D.O_SIZE + field] if i >= 0 and i < obj_count(s) and field >= 0 and field < D.O_SIZE else 0

## SimState.frame of object i's last event (switch toggled, bridge broke / was rebuilt, pad launched, zip grabbed), -1 none.
static func obj_last(s: SimState, i: int) -> int:
	return s.objs[i * D.O_SIZE + D.O_LAST] if i >= 0 and i < obj_count(s) else -1

## Is switch i on? Stages read their switches with this (Stage.obj_index finds one by its "name").
static func switch_on(s: SimState, i: int) -> bool:
	return obj_kind(s, i) == D.OBJ_SWITCH and obj_state(s, i) == 1

## Flip switch i (by seat `by`, -1 the stage itself) unless it is cooling down. True if it flipped.
static func toggle_switch(s: SimState, i: int, by: int = -1) -> bool:
	if obj_kind(s, i) != D.OBJ_SWITCH: return false
	var b := i * D.O_SIZE
	if s.objs[b + D.O_TIMER] > 0: return false
	var e: Dictionary = Stage.layout(s)["objs"][i]
	s.objs[b + D.O_STATE] = 1 - s.objs[b + D.O_STATE]
	s.objs[b + D.O_TIMER] = e.get("cd", SWITCH_CD)
	s.objs[b + D.O_OWNER] = by
	s.objs[b + D.O_LAST] = s.frame
	return true

## n hits on bridge (or tank) i (by seat `by`, -1 for a hazard). True if this broke (burst) it.
static func hurt_obj(s: SimState, i: int, n: int, by: int = -1) -> bool:
	var kind := obj_kind(s, i)
	if kind != D.OBJ_BRIDGE and kind != D.OBJ_TANK: return false
	var b := i * D.O_SIZE
	if s.objs[b + D.O_STATE] == 1: return false
	s.objs[b + D.O_OWNER] = by
	s.objs[b + D.O_HP] = maxi(s.objs[b + D.O_HP] - n, 0)
	if s.objs[b + D.O_HP] > 0: return false
	var e: Dictionary = Stage.layout(s)["objs"][i]
	s.objs[b + D.O_STATE] = 1
	if kind == D.OBJ_TANK: s.objs[b + D.O_TIMER] = maxi(int(e.get("refill", FISHTANK_REFILL)), 2)   # (_tank_tick sends the wave out first)
	else: s.objs[b + D.O_TIMER] = maxi(int(e.get("rebuild", BRIDGE_REBUILD)), 1)
	s.objs[b + D.O_LAST] = s.frame
	return true

## A melee hit sphere (x, y, z, r) of seat a's swing: flips every switch and chips every whole bridge it touches
## (n hits each). True if it touched any (even a switch still cooling down: the swing is spent on it).
static func _hit_objs(s: SimState, a: int, x: int, y: int, z: int, r: int, n: int) -> bool:
	var lay: Array = Stage.layout(s).get("objs", [])
	var cnt := mini(obj_count(s), lay.size())
	var any := false
	for i in cnt:
		var b := i * D.O_SIZE
		var e: Dictionary = lay[i]
		match s.objs[b + D.O_KIND]:
			D.OBJ_SWITCH:
				var pos: Array = e["pos2"] if s.objs[b + D.O_STATE] == 1 and e.has("pos2") else e["pos"]   # (Rivetworks Depot's cart: where it's parked)
				var cy := clampi(y, pos[1], pos[1] + int(e.get("h", SWITCH_H)))
				var dx: int = x - pos[0]
				var dy: int = y - cy
				var dz: int = z - pos[2]
				var rr: int = r + int(e.get("r", SWITCH_R))
				if dx * dx + dy * dy + dz * dz > rr * rr: continue
				any = true
				toggle_switch(s, i, a)
			D.OBJ_BRIDGE, D.OBJ_TANK:
				if s.objs[b + D.O_STATE] == 1: continue
				var p: Array = Stage.layout(s)["plats"][s.objs[b + D.O_A]]
				var top := Stage.top_of(s, p)
				var dx: int = x - clampi(x, p[0], p[1])
				var dy: int = y - clampi(y, top - int(e.get("below", BRIDGE_BELOW)), top + int(e.get("above", BRIDGE_ABOVE)))
				var dz: int = z - clampi(z, p[2], p[3])
				if dx * dx + dy * dy + dz * dz > r * r: continue
				any = true
				hurt_obj(s, i, n if n < 2 else int(e.get("big", n)), a)   # (a heavy blow: the entry's "big" hits)
	return any

## A blast at (x, y, z) reaching r: every whole bridge whose box (as a swing would hit it) it reaches takes the entry's
## "blast" hits (99: snapped). Sim._explode calls it for every bomb, rocket and blown-up tank; a stage hazard may too.
## `by`: the seat it counts for (-1 the stage). An entry without "blast" is passed by (Rail Runner's plank, made before
## this: its runs stay as they were).
static func blast_objs(s: SimState, x: int, y: int, z: int, r: int, by: int = -1) -> void:
	if s.objs.is_empty(): return
	var lay: Array = Stage.layout(s).get("objs", [])
	var cnt := mini(obj_count(s), lay.size())
	for i in cnt:
		var b := i * D.O_SIZE
		if s.objs[b + D.O_KIND] == D.OBJ_SWITCH:   # (only one with an opt-in "blast": Castaway Island's X)
			var se: Dictionary = lay[i]
			if int(se.get("blast", 0)) <= 0: continue
			var pos: Array = se["pos"]
			var cy := clampi(y, pos[1], pos[1] + int(se.get("h", SWITCH_H)))
			var sx: int = x - pos[0]
			var sy: int = y - cy
			var sz: int = z - pos[2]
			if sx * sx + sy * sy + sz * sz <= r * r: toggle_switch(s, i, by)
			continue
		if (s.objs[b + D.O_KIND] != D.OBJ_BRIDGE and s.objs[b + D.O_KIND] != D.OBJ_TANK) or s.objs[b + D.O_STATE] == 1: continue
		var e: Dictionary = lay[i]
		if int(e.get("blast", 0)) <= 0: continue
		var p: Array = Stage.layout(s)["plats"][s.objs[b + D.O_A]]
		var top := Stage.top_of(s, p)
		var dx: int = x - clampi(x, p[0], p[1])
		var dy: int = y - clampi(y, top - int(e.get("below", BRIDGE_BELOW)), top + int(e.get("above", BRIDGE_ABOVE)))
		var dz: int = z - clampi(z, p[2], p[3])
		if dx * dx + dy * dy + dz * dz > r * r: continue
		hurt_obj(s, i, int(e["blast"]), by)

## Once a tick (in _update_stage): cooldowns run down, broken bridges come back, pads launch whoever stands on them.
static func _update_objs(s: SimState) -> void:
	var lay: Array = Stage.layout(s).get("objs", [])
	var cnt := mini(obj_count(s), lay.size())
	for i in cnt:
		var b := i * D.O_SIZE
		var e: Dictionary = lay[i]
		match s.objs[b + D.O_KIND]:
			D.OBJ_SWITCH:
				if s.objs[b + D.O_TIMER] > 0: s.objs[b + D.O_TIMER] -= 1
			D.OBJ_BRIDGE:
				if s.objs[b + D.O_STATE] == 1:
					s.objs[b + D.O_TIMER] -= 1
					if s.objs[b + D.O_TIMER] <= 0:   # rebuilt (anyone inside a rebuilt block is pushed out as usual)
						s.objs[b + D.O_STATE] = 0
						s.objs[b + D.O_TIMER] = 0
						s.objs[b + D.O_HP] = e.get("hp", BRIDGE_HP)
						s.objs[b + D.O_LAST] = s.frame
			D.OBJ_PAD:
				_pad_tick(s, i, e)
			D.OBJ_DOOR:
				_door_tick(s, i, e, cnt)
			D.OBJ_CRANE:
				_crane_tick(s, i, e, cnt)
			D.OBJ_TANK:
				_tank_tick(s, i, e)
			D.OBJ_CLAM:
				_clam_tick(s, i, e)
			D.OBJ_BUMPER:
				_bumper_tick(s, i, e)

## A trapdoor (OBJ_DOOR, Stage's header): shut until its switch is thrown on; then the warning, open, and shut again
## (lifting whoever is caught under it), its switch put back off. Its switch can't be thrown while it is busy.
const DOOR_WARN := 60
const DOOR_OPEN := 360
const DOOR_LOCK := 120
static func _door_tick(s: SimState, i: int, e: Dictionary, cnt: int) -> void:
	var b := i * D.O_SIZE
	var sw: int = e.get("switch", -1)
	var swb := sw * D.O_SIZE
	var has_sw := sw >= 0 and sw < cnt and s.objs[swb + D.O_KIND] == D.OBJ_SWITCH
	match s.objs[b + D.O_STATE]:
		0:
			if has_sw and s.objs[swb + D.O_STATE] == 1:
				s.objs[b + D.O_STATE] = 2
				s.objs[b + D.O_TIMER] = maxi(int(e.get("warn", DOOR_WARN)), 1)
				s.objs[b + D.O_OWNER] = s.objs[swb + D.O_OWNER]
				s.objs[b + D.O_LAST] = s.frame
		2:
			s.objs[b + D.O_TIMER] -= 1
			if s.objs[b + D.O_TIMER] <= 0:
				s.objs[b + D.O_STATE] = 1
				s.objs[b + D.O_TIMER] = maxi(int(e.get("open", DOOR_OPEN)), 1)
				s.objs[b + D.O_LAST] = s.frame
		1:
			s.objs[b + D.O_TIMER] -= 1
			if s.objs[b + D.O_TIMER] <= 0:
				s.objs[b + D.O_STATE] = 0
				s.objs[b + D.O_TIMER] = 0
				s.objs[b + D.O_LAST] = s.frame
				_door_shut(s, s.objs[b + D.O_A])
				if has_sw:   # the lever goes back
					s.objs[swb + D.O_STATE] = 0
					s.objs[swb + D.O_LAST] = s.frame
					s.objs[swb + D.O_TIMER] = maxi(int(e.get("lock", DOOR_LOCK)), s.objs[swb + D.O_TIMER])
	if has_sw and s.objs[b + D.O_STATE] != 0: s.objs[swb + D.O_TIMER] = maxi(s.objs[swb + D.O_TIMER], 1)   # (held while busy)

## A trapdoor (platform k) has shut: anyone and anything caught below its top in its box (grown by the widest fighter, so
## nobody's middle is left inside a wall of the pit) is lifted up onto it.
const DOOR_GROW := 600
static func _door_shut(s: SimState, k: int) -> void:
	var p: Array = Stage.layout(s)["plats"][k]
	var top := Stage.top_of(s, p)
	var x0: int = p[0] - DOOR_GROW
	var x1: int = p[1] + DOOR_GROW
	var z0: int = p[2] - DOOR_GROW
	var z1: int = p[3] + DOOR_GROW
	for f in s.fighters:
		if f[D.F_ACTIVE] == 0 or f[D.F_Y] >= top: continue
		if f[D.F_X] < x0 or f[D.F_X] > x1 or f[D.F_Z] < z0 or f[D.F_Z] > z1: continue
		f[D.F_X] = clampi(f[D.F_X], p[0], p[1])
		f[D.F_Z] = clampi(f[D.F_Z], p[2], p[3])
		f[D.F_Y] = top
		f[D.F_VY] = maxi(f[D.F_VY], 0)
	for it in s.items:
		if it[D.I_STATE] != D.IS_GROUND and it[D.I_STATE] != D.IS_FLYING: continue
		if it[D.I_Y] >= top or it[D.I_X] < x0 or it[D.I_X] > x1 or it[D.I_Z] < z0 or it[D.I_Z] > z1: continue
		it[D.I_X] = clampi(it[D.I_X], p[0], p[1])
		it[D.I_Z] = clampi(it[D.I_Z], p[2], p[3])
		it[D.I_Y] = top
		it[D.I_VY] = maxi(it[D.I_VY], 0)
	for st in s.stones:
		if st[D.G_STATE] != D.GS_FREE or st[D.G_Y] >= top: continue
		if st[D.G_X] < x0 or st[D.G_X] > x1 or st[D.G_Z] < z0 or st[D.G_Z] > z1: continue
		st[D.G_X] = clampi(st[D.G_X], p[0], p[1])
		st[D.G_Z] = clampi(st[D.G_Z], p[2], p[3])
		st[D.G_Y] = top
		st[D.G_VY] = maxi(st[D.G_VY], 0)

## A crane's magnet (OBJ_CRANE, Stage's header; its modes Stage.CR_*, its height Stage.crane_y). Whoever last threw its
## switch (the control booth) runs it for the entry's "control" ticks: it glides after their nearest foe, switches on
## over them, grabs everyone under it but its operator's side (and loose things), lifts and carries them toward the
## yard's middle and drops them (MAG_DMG and a knockdown, credited to the operator), rests and hunts again; with nobody
## at the controls it glides back to "park". Everything in SimState.objs (and the held fighters' S_MAGNET): rolls back.
const MAG_DMG := 60
const MAG_SPEED := 40             # mm/tick, an entry without "speed"
const MAG_SLOW := 36              # ... and within MAG_SLOW_R of what it's after, at most this (it settles over them)
const MAG_SLOW_R := 2000
const MAG_LOCK := 350             # over the foe (its middle this close): it switches on
const MAG_CARRY_SPEED := 40       # carrying someone toward the middle
const MAG_ITEM_R := 900           # loose items and stones this close under it stick to it
const MAG_CONTROL := 480          # an entry without "control": 8 s at the controls
const MAG_CATCH_SKIP := [D.S_KO, D.S_HELP, D.S_DOWN, D.S_GETUP, D.S_LAUNCHED, D.S_GRABBED, D.S_THROWN, D.S_POLE, D.S_HANG,
		D.S_ZIP, D.S_PCHANGE_IN, D.S_MAGNET]
const MAG_NO_STICK := [IK_FIRE, IK_EXPLOSION, IK_CANNON, IK_TANK, IK_CHEST, IK_BIGCRATE, IK_MINE, IK_GUST, IK_HOOK, IK_BULLET,
		IK_ROCKET, IK_BOLT, IK_CYCLONEBOMB]
const MAG_HOLD_OFF := [[-260, -200], [260, 200], [260, -200], [-260, 200]]   # each seat's spot under the magnet

## Who is running crane i right now: its switch's last thrower while that was under "control" ticks ago and they are
## still in the fight; -1 nobody.
static func crane_operator(s: SimState, i: int) -> int:
	if obj_kind(s, i) != D.OBJ_CRANE: return -1
	var e: Dictionary = Stage.layout(s)["objs"][i]
	var sw: int = e.get("switch", -1)
	if obj_kind(s, sw) != D.OBJ_SWITCH: return -1
	var who := obj_field(s, sw, D.O_OWNER)
	var last := obj_last(s, sw)
	if who < 0 or who >= s.fighters.size() or last < 0 or s.frame - last >= int(e.get("control", MAG_CONTROL)): return -1
	var f: PackedInt32Array = s.fighters[who]
	if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_GHOST] > 0 or f[D.F_STATE] == D.S_KO or f[D.F_STATE] == D.S_HELP: return -1
	return who

## Whose crane i is (whoever last threw its switch, however long ago; -1 nobody): never grabbed by it, credited with its drops.
static func crane_owner(s: SimState, i: int) -> int:
	if obj_kind(s, i) != D.OBJ_CRANE: return -1
	var sw: int = Stage.layout(s)["objs"][i].get("switch", -1)
	return obj_field(s, sw, D.O_OWNER) if obj_kind(s, sw) == D.OBJ_SWITCH else -1

static func _crane_mode(s: SimState, b: int, mode: int) -> void:
	s.objs[b + D.O_STATE] = mode
	s.objs[b + D.O_TIMER] = 0
	s.objs[b + D.O_LAST] = s.frame

## Someone the magnet could go after for seat op: in the fight, not op or on op's side.
static func _crane_foe(s: SimState, op: int, q: int) -> bool:
	if q < 0 or q >= s.fighters.size() or q == op or _ally(s, op, q): return false
	var f: PackedInt32Array = s.fighters[q]
	return f[D.F_ACTIVE] == 1 and f[D.F_HP] > 0 and f[D.F_GHOST] == 0 and f[D.F_STATE] != D.S_KO and f[D.F_STATE] != D.S_HELP

## Seat op's nearest foe (one down or flying counts as four times as far: it would only slip out from under), -1 none.
static func _crane_pick(s: SimState, op: int) -> int:
	var o: PackedInt32Array = s.fighters[op]
	var best := -1
	var bd := 1 << 62
	for q in s.fighters.size():
		if not _crane_foe(s, op, q): continue
		var f: PackedInt32Array = s.fighters[q]
		var d := _d2_xz(o, f)
		if f[D.F_STATE] in [D.S_DOWN, D.S_GETUP, D.S_LAUNCHED, D.S_MAGNET]: d *= 4
		if d < bd:
			bd = d; best = q
	return best

## (x, z) moved toward (tx, tz) by at most spd: [x, z].
static func _crane_glide(x: int, z: int, tx: int, tz: int, spd: int) -> Array:
	var dx := tx - x
	var dz := tz - z
	var d2 := dx * dx + dz * dz
	if d2 <= spd * spd: return [tx, tz]
	var d := FX.isqrt(d2)
	return [x + dx * spd / d, z + dz * spd / d]

static func _crane_tick(s: SimState, i: int, e: Dictionary, _cnt: int) -> void:
	var b := i * D.O_SIZE
	var op := crane_operator(s, i)
	s.objs[b + D.O_TIMER] += 1
	var t: int = s.objs[b + D.O_TIMER]
	var x: int = s.objs[b + D.O_HP]
	var z: int = s.objs[b + D.O_A]
	var spd: int = e.get("speed", MAG_SPEED)
	match s.objs[b + D.O_STATE]:
		Stage.CR_PARK:
			var pk: Array = e.get("park", [0, 0])
			var g := _crane_glide(x, z, pk[0], pk[1], spd)
			x = g[0]; z = g[1]
			if op >= 0:
				var tg := _crane_pick(s, op)
				if tg >= 0:
					s.objs[b + D.O_OWNER] = tg
					_crane_mode(s, b, Stage.CR_HUNT)
		Stage.CR_HUNT:
			var tg: int = s.objs[b + D.O_OWNER]
			if op >= 0 and not _crane_foe(s, op, tg): tg = _crane_pick(s, op)
			s.objs[b + D.O_OWNER] = tg if op >= 0 else -1
			if op < 0 or tg < 0:
				_crane_mode(s, b, Stage.CR_PARK)
			else:
				var tf: PackedInt32Array = s.fighters[tg]
				var dx: int = tf[D.F_X] - x
				var dz: int = tf[D.F_Z] - z
				var near := dx * dx + dz * dz < MAG_SLOW_R * MAG_SLOW_R
				var g := _crane_glide(x, z, tf[D.F_X], tf[D.F_Z], mini(spd, MAG_SLOW) if near else spd)
				x = g[0]; z = g[1]
				dx = tf[D.F_X] - x
				dz = tf[D.F_Z] - z
				if dx * dx + dz * dz <= MAG_LOCK * MAG_LOCK: _crane_mode(s, b, Stage.CR_CHARGE)
		Stage.CR_CHARGE:
			if t >= Stage.MAG_CHARGE:
				_crane_mode(s, b, Stage.CR_LIFT if _crane_grab(s, i, x, z) else Stage.CR_MISS)
		Stage.CR_LIFT:
			if t >= Stage.MAG_LIFT: _crane_mode(s, b, Stage.CR_CARRY)
		Stage.CR_CARRY:
			var g := _crane_glide(x, z, 0, 0, MAG_CARRY_SPEED)   # (toward the yard's middle: never into a wall)
			x = g[0]; z = g[1]
			if t >= Stage.MAG_CARRY:
				s.objs[b + D.O_HP] = x; s.objs[b + D.O_A] = z
				_crane_drop(s, i, x, z)
				_crane_mode(s, b, Stage.CR_REST)
		Stage.CR_REST:
			if t >= Stage.MAG_REST:
				s.objs[b + D.O_OWNER] = -1
				_crane_mode(s, b, Stage.CR_HUNT if op >= 0 else Stage.CR_PARK)
		Stage.CR_MISS:
			if t >= Stage.MAG_MISS:
				s.objs[b + D.O_OWNER] = -1
				_crane_mode(s, b, Stage.CR_HUNT if op >= 0 else Stage.CR_PARK)
	var lim := Stage.half(s) - 600
	s.objs[b + D.O_HP] = clampi(x, -lim, lim)
	s.objs[b + D.O_A] = clampi(z, -lim, lim)
	var mode: int = s.objs[b + D.O_STATE]
	if mode == Stage.CR_LIFT or mode == Stage.CR_CARRY: _crane_hold(s, i)

## The magnet switches on at (x, z): everyone under it (their middle within MAG_R + half their girth, their feet
## between the ground there and its bottom) but its owner's side, and not those down, flying, held, swinging, riding or
## changing, is pulled up onto it (S_MAGNET; whoever they held is let go). True if it caught anyone.
static func _crane_grab(s: SimState, i: int, x: int, z: int) -> bool:
	var own := crane_owner(s, i)
	var gy := Stage.crane_grab_y(s, x, z)
	var ground := maxi(Stage.surface_below(s, x, z, 99999), 0)
	var any := false
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_GHOST] > 0 or f[D.F_INVULN] > 0: continue
		if p == own or _ally(s, own, p) or f[D.F_STATE] in MAG_CATCH_SKIP: continue
		if _holding(s, f, IK_CANNON) or _holding(s, f, IK_TANK): continue   # (mounted: stays put)
		if f[D.F_Y] > gy - 200 or f[D.F_Y] < ground - 300: continue        # (over it, or below whatever it's over)
		var dx: int = f[D.F_X] - x
		var dz: int = f[D.F_Z] - z
		var rr: int = Stage.MAG_R + FighterDB.hurt_r[f[D.F_CHAR]] / 2
		if dx * dx + dz * dz > rr * rr: continue
		if f[D.F_GRAB] >= 0:
			var v: PackedInt32Array = s.fighters[f[D.F_GRAB]]
			if v[D.F_STATE] == D.S_GRABBED: _set_state(v, D.S_IDLE if v[D.F_GROUNDED] == 1 else D.S_AIR)
			f[D.F_GRAB] = -1
		f[D.F_POLE] = i
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
		f[D.F_GROUNDED] = 0
		f[D.F_MOVE] = -1
		f[D.F_HITSTUN] = 0
		f[D.F_DROP] = 0
		_set_state(f, D.S_MAGNET)
		any = true
	return any

## While the magnet lifts and carries: whoever it holds hangs under it (each seat at its own spot), and loose items and
## free stones close under it stick to it.
static func _crane_hold(s: SimState, i: int) -> void:
	var b := i * D.O_SIZE
	var x: int = s.objs[b + D.O_HP]
	var z: int = s.objs[b + D.O_A]
	var y := Stage.crane_y(s, i)
	var lim0 := Stage.half(s)
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_STATE] != D.S_MAGNET or f[D.F_POLE] != i: continue
		var off: Array = MAG_HOLD_OFF[p % MAG_HOLD_OFF.size()]
		var lim: int = lim0 - FighterDB.hurt_r[f[D.F_CHAR]]
		f[D.F_X] = clampi(x + int(off[0]), -lim, lim)
		f[D.F_Z] = clampi(z + int(off[1]), -lim, lim)
		f[D.F_Y] = y - FighterDB.hurt_h[f[D.F_CHAR]] - 200
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
		f[D.F_GROUNDED] = 0
	var k := 0
	for it in s.items:
		if it[D.I_STATE] != D.IS_GROUND or it[D.I_KIND] in MAG_NO_STICK: continue
		if it[D.I_Y] > y + 200 or it[D.I_Y] < y - 2600: continue
		var dx: int = it[D.I_X] - x
		var dz: int = it[D.I_Z] - z
		if dx * dx + dz * dz > MAG_ITEM_R * MAG_ITEM_R: continue
		it[D.I_X] = x + (k % 3 - 1) * 220
		it[D.I_Z] = z + (k / 3 % 3 - 1) * 220
		it[D.I_Y] = y - 350
		it[D.I_VX] = 0; it[D.I_VY] = 0; it[D.I_VZ] = 0
		k += 1
	for st in s.stones:
		if st[D.G_STATE] != D.GS_FREE or st[D.G_Y] > y + 200 or st[D.G_Y] < y - 2600: continue
		var dx: int = st[D.G_X] - x
		var dz: int = st[D.G_Z] - z
		if dx * dx + dz * dz > MAG_ITEM_R * MAG_ITEM_R: continue
		st[D.G_X] = x + (k % 3 - 1) * 220
		st[D.G_Z] = z + (k / 3 % 3 - 1) * 220
		st[D.G_Y] = y - 300
		st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0
		k += 1

## The magnet switches off over (x, z): everyone it held drops, taking MAG_DMG and a knockdown (from its owner, if
## they are still in the match), thrown out from under it; whatever stuck to it falls.
static func _crane_drop(s: SimState, i: int, x: int, z: int) -> void:
	var own := crane_owner(s, i)
	if own >= s.fighters.size() or (own >= 0 and s.fighters[own][D.F_ACTIVE] == 0): own = -1
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_STATE] != D.S_MAGNET or f[D.F_POLE] != i: continue
		f[D.F_POLE] = -1
		f[D.F_GROUNDED] = 0
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
		f[D.F_HITSTUN] = 1
		_set_state(f, D.S_HITSTUN)   # (let go: a held shield can't block the fall, and it isn't a juggle)
		var dx: int = f[D.F_X] - x
		var dz: int = f[D.F_Z] - z
		var dir: int = FX.atan2_q(dx, dz) if dx != 0 or dz != 0 else f[D.F_FACE]
		_damage(s, own, s.fighters[own] if own >= 0 else f, p, f, MAG_DMG, 24, 60, 60, D.HF_KNOCKDOWN, dir)

## Held up by a crane's magnet (S_MAGNET): no control; placed by the magnet (_crane_hold) until it drops them. Let go at
## once if the magnet isn't lifting or carrying any more (the round ended, the layout changed...).
static func _magnet_held(s: SimState, f: PackedInt32Array) -> void:
	var i := f[D.F_POLE]
	var k := obj_kind(s, i)
	var ok := s.round_over == 0 and ((k == D.OBJ_CRANE and obj_state(s, i) in [Stage.CR_LIFT, Stage.CR_CARRY]) \
			or (k == D.OBJ_CLAM and obj_field(s, i, D.O_TIMER) > 0))   # (or shut in a clam: _clam_tick spits them out)
	if ok: return
	f[D.F_POLE] = -1
	f[D.F_GROUNDED] = 0
	_set_state(f, D.S_AIR)

## A tank (OBJ_TANK, Stage's header): cracked by hits like a bridge (hurt_obj); burst, it sends its wave out on the
## next tick (_tank_burst), stands empty (still solid: the glass) for its "refill" ticks and comes back whole.
const FISHTANK_HP := 6   # (not TANK_*: the drivable tank item's)
const FISHTANK_REFILL := 900
const FISHTANK_WAVE := 2400
const FISHTANK_DMG := 45
const FISHTANK_SKIP := [D.S_KO, D.S_HELP, D.S_GRABBED, D.S_THROWN, D.S_PCHANGE_IN, D.S_MAGNET, D.S_DOWN, D.S_GETUP, D.S_LAUNCHED,
		D.S_ZIP]
static func _tank_tick(s: SimState, i: int, e: Dictionary) -> void:
	var b := i * D.O_SIZE
	if s.objs[b + D.O_STATE] != 1: return
	if s.objs[b + D.O_TIMER] >= maxi(int(e.get("refill", FISHTANK_REFILL)), 2): _tank_burst(s, i, e)
	s.objs[b + D.O_TIMER] -= 1
	if s.objs[b + D.O_TIMER] > 0: return
	s.objs[b + D.O_STATE] = 0
	s.objs[b + D.O_TIMER] = 0
	s.objs[b + D.O_HP] = e.get("hp", FISHTANK_HP)
	s.objs[b + D.O_LAST] = s.frame

## Tank i bursts: everyone (not high above it, not down / flying / held) whose middle is within its "wave" (plus half
## their girth) of its sides is shoved away from it for its "dmg" and a knockdown, credited to whoever burst it; they
## and their side are spared (behind the crack).
static func _tank_burst(s: SimState, i: int, e: Dictionary) -> void:
	var b := i * D.O_SIZE
	var p: Array = Stage.layout(s)["plats"][s.objs[b + D.O_A]]
	var top := Stage.top_of(s, p)
	var cx: int = (p[0] + p[1]) / 2
	var cz: int = (p[2] + p[3]) / 2
	var own: int = s.objs[b + D.O_OWNER]
	if own >= s.fighters.size() or (own >= 0 and s.fighters[own][D.F_ACTIVE] == 0): own = -1
	var reach: int = e.get("wave", FISHTANK_WAVE)
	var dmg: int = e.get("dmg", FISHTANK_DMG)
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_GHOST] > 0 or f[D.F_INVULN] > 0: continue
		if own >= 0 and (q == own or _ally(s, own, q)): continue
		if f[D.F_STATE] in FISHTANK_SKIP or f[D.F_Y] >= top: continue
		var dx: int = f[D.F_X] - clampi(f[D.F_X], p[0], p[1])
		var dz: int = f[D.F_Z] - clampi(f[D.F_Z], p[2], p[3])
		var rr: int = reach + FighterDB.hurt_r[f[D.F_CHAR]] / 2
		if dx * dx + dz * dz > rr * rr: continue
		var dir := FX.atan2_q(f[D.F_X] - cx, f[D.F_Z] - cz)
		_damage(s, own, s.fighters[own] if own >= 0 else f, q, f, dmg, 24, 170, 120, D.HF_KNOCKDOWN, dir)

## The giant clam (OBJ_CLAM, Stage's header; its timing Stage.CLAM_*, from the clock): spits out an item as it opens,
## snaps shut on whoever is in its mouth, holds them CLAM_HOLD ticks (S_MAGNET) and spits them out toward its "face"
## for CLAM_DMG and a knockdown. O_STATE mirrors Stage.clam_state; O_TIMER the hold; O_OWNER how many it caught.
const CLAM_DMG := 50
const CLAM_SKIP := [D.S_KO, D.S_HELP, D.S_GRABBED, D.S_THROWN, D.S_PCHANGE_IN, D.S_MAGNET, D.S_POLE, D.S_HANG, D.S_ZIP, D.S_LAUNCHED]
static func _clam_tick(s: SimState, i: int, e: Dictionary) -> void:
	var b := i * D.O_SIZE
	s.objs[b + D.O_STATE] = Stage.clam_state(s, i)
	if s.objs[b + D.O_TIMER] > 0:
		s.objs[b + D.O_TIMER] -= 1
		if s.objs[b + D.O_TIMER] == 0: _clam_spit(s, i, e)
	if s.hazards == 0: return
	var t := Stage.clam_t(s, i)
	if t == Stage.CLAM_GIVE_AT: _clam_give(s, e)
	elif t == Stage.CLAM_SNAP_AT: _clam_snap(s, i)

## (x, z) of a spot `dist` mm out from the clam's middle (cx, cz) toward its face, `side` mm to its side.
static func _clam_out(s: SimState, e: Dictionary, dist: int, side: int) -> Array:
	var p: Array = Stage.layout(s)["plats"][int(e["plat"])]
	var face: int = e.get("face", 0)
	var sx := FX.sin_q(face)
	var cz := FX.cos_q(face)
	var lim := Stage.half(s) - 500
	var x: int = (p[0] + p[1]) / 2 + (sx * dist + cz * side) / 4096
	var z: int = (p[2] + p[3]) / 2 + (cz * dist - sx * side) / 4096
	return [clampi(x, -lim, lim), clampi(z, -lim, lim)]

## How far the clam's block reaches from its middle toward its face (to just past its edge).
static func _clam_edge(s: SimState, e: Dictionary) -> int:
	var p: Array = Stage.layout(s)["plats"][int(e["plat"])]
	var face: int = e.get("face", 0)
	var h: int = maxi(p[1] - p[0], p[3] - p[2]) / 2
	return h * 4096 / maxi(maxi(absi(FX.sin_q(face)), absi(FX.cos_q(face))), 1)

## Open: the clam spits an item (one a chest could hold; a bomb with BOMBS ONLY) out in front of it, unless items are
## off or the floor already has its fill of them.
static func _clam_give(s: SimState, e: Dictionary) -> void:
	if s.item_rate == 0 or s.item_mask & ITEM_MASK_ALL == 0: return
	var ground := 0
	for it in s.items:
		if (it[D.I_STATE] == D.IS_GROUND or it[D.I_STATE] == D.IS_HELD) and it[D.I_USES] != PROP_MARK and it[D.I_KIND] != IK_FIRE: ground += 1
	if ground >= MAX_GROUND_BY_RATE[s.item_rate]: return
	var kind := IK_BOMB if s.mutators & MUT_BOMBS_ONLY != 0 else _chest_pick(s)
	var at := _clam_out(s, e, _clam_edge(s, e) + 900, 0)
	var ii := _spawn_item(s, kind, at[0], 1500, at[1])
	s.items[ii][D.I_VY] = 70

## Snap: everyone with their middle in its mouth and their feet low (not jumping over it), not held, swinging, riding,
## flying or changing, is caught (S_MAGNET, F_POLE = i; whoever they held is let go); loose things in it are lifted
## onto its shell.
static func _clam_snap(s: SimState, i: int) -> void:
	var b := i * D.O_SIZE
	var p: Array = Stage.layout(s)["plats"][s.objs[b + D.O_A]]
	var n := 0
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_GHOST] > 0 or f[D.F_INVULN] > 0: continue
		if f[D.F_STATE] in CLAM_SKIP or f[D.F_Y] >= Stage.CLAM_IN_H: continue
		if _holding(s, f, IK_CANNON) or _holding(s, f, IK_TANK): continue   # (mounted: stays put)
		if not Stage.in_clam(s, i, f[D.F_X], f[D.F_Z], FighterDB.hurt_r[f[D.F_CHAR]]): continue
		if f[D.F_GRAB] >= 0:
			var v: PackedInt32Array = s.fighters[f[D.F_GRAB]]
			if v[D.F_STATE] == D.S_GRABBED: _set_state(v, D.S_IDLE if v[D.F_GROUNDED] == 1 else D.S_AIR)
			f[D.F_GRAB] = -1
		f[D.F_POLE] = i
		f[D.F_X] = clampi(f[D.F_X], p[0] + 250, p[1] - 250)
		f[D.F_Z] = clampi(f[D.F_Z], p[2] + 250, p[3] - 250)
		f[D.F_Y] = Stage.CLAM_LIP
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
		f[D.F_GROUNDED] = 0
		f[D.F_MOVE] = -1
		f[D.F_HITSTUN] = 0
		f[D.F_DROP] = 0
		_set_state(f, D.S_MAGNET)
		n += 1
	s.objs[b + D.O_OWNER] = n
	s.objs[b + D.O_LAST] = s.frame
	if n > 0: s.objs[b + D.O_TIMER] = Stage.CLAM_HOLD
	for it in s.items:
		if it[D.I_STATE] != D.IS_GROUND or it[D.I_Y] >= Stage.CLAM_IN_H: continue
		if it[D.I_X] < p[0] or it[D.I_X] > p[1] or it[D.I_Z] < p[2] or it[D.I_Z] > p[3]: continue
		it[D.I_Y] = p[4] + 1
		it[D.I_VY] = 0
	for st in s.stones:
		if st[D.G_STATE] != D.GS_FREE or st[D.G_Y] >= Stage.CLAM_IN_H: continue
		if st[D.G_X] < p[0] or st[D.G_X] > p[1] or st[D.G_Z] < p[2] or st[D.G_Z] > p[3]: continue
		st[D.G_Y] = p[4] + 1
		st[D.G_VY] = 0

## The hold is over: everyone it caught is spat out in front of it (side by side), CLAM_DMG and a knockdown toward its face.
static func _clam_spit(s: SimState, i: int, e: Dictionary) -> void:
	var face: int = e.get("face", 0)
	var k := 0
	var dist := _clam_edge(s, e) + 300
	for q in s.fighters.size():
		var f: PackedInt32Array = s.fighters[q]
		if f[D.F_STATE] != D.S_MAGNET or f[D.F_POLE] != i: continue
		var r: int = FighterDB.hurt_r[f[D.F_CHAR]]
		var at := _clam_out(s, e, dist + r, (k % 3 - 1) * 1000)
		f[D.F_POLE] = -1
		f[D.F_X] = at[0]
		f[D.F_Z] = at[1]
		f[D.F_Y] = maxi(Stage.surface_below(s, at[0], at[1], 2000), 0)
		f[D.F_GROUNDED] = 0
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
		f[D.F_HITSTUN] = 1
		_set_state(f, D.S_HITSTUN)   # (let go: a held shield can't block it)
		_damage(s, -1, f, q, f, CLAM_DMG, 24, 130, 170, D.HF_KNOCKDOWN, face)
		k += 1

## Is pad entry e working right now (its periodic window, hazards)?
static func pad_active(s: SimState, e: Dictionary) -> bool:
	if e.get("hazard", false) and s.hazards == 0: return false
	var cyc: int = e.get("cycle", 0)
	if cyc <= 0: return true
	var t: int = (s.stage_timer + int(e.get("offset", 0))) % cyc
	return t >= int(e.get("from", 0)) and t < int(e.get("to", cyc))

static func _pad_tick(s: SimState, i: int, e: Dictionary) -> void:
	var b := i * D.O_SIZE
	var on := pad_active(s, e)
	s.objs[b + D.O_STATE] = 1 if on else 0
	if s.objs[b + D.O_TIMER] > 0:
		s.objs[b + D.O_TIMER] -= 1
		return
	if not on: return
	var box: Array = e["box"]
	var y: int = e.get("y", 0)
	var launched := false
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_HP] <= 0 or f[D.F_GROUNDED] == 0 or f[D.F_GHOST] > 0: continue
		if not f[D.F_STATE] in PAD_STATES: continue
		if absi(f[D.F_Y] - y) > PAD_SLACK: continue
		if f[D.F_X] < box[0] or f[D.F_X] > box[1] or f[D.F_Z] < box[2] or f[D.F_Z] > box[3]: continue
		if _holding(s, f, IK_CANNON) or _holding(s, f, IK_TANK): continue   # (mounted: stays put)
		f[D.F_VY] = e.get("vy", PAD_VY)
		if e.has("vx"): f[D.F_VX] = e["vx"]
		if e.has("vz"): f[D.F_VZ] = e["vz"]
		f[D.F_GROUNDED] = 0
		f[D.F_DROP] = 0
		f[D.F_MOVE] = -1
		f[D.F_AIRJUMPS] = FighterDB.defs[f[D.F_CHAR]]["air_jumps"]
		_set_state(f, D.S_AIR)
		s.objs[b + D.O_OWNER] = p
		launched = true
	if launched:
		s.objs[b + D.O_TIMER] = e.get("cd", PAD_CD)
		s.objs[b + D.O_LAST] = s.frame

## Point t mm along zip entry e (length L) from its "a" end: [x, y, z] (the cable).
static func zip_point(e: Dictionary, L: int, t: int) -> Array:
	var a: Array = e["a"]
	var z: Array = e["b"]
	var l := maxi(L, 1)
	return [a[0] + (z[0] - a[0]) * t / l, a[1] + (z[1] - a[1]) * t / l, a[2] + (z[2] - a[2]) * t / l]

## Action in mid-air with your hands by a zip line: grab on and ride it toward its lower end.
static func _try_zip(s: SimState, p: int, f: PackedInt32Array, def: Dictionary) -> bool:
	if f[D.F_POLECD] > 0 or f[D.F_ITEM] >= 0 or not Stage.has_floor(s): return false
	var lay: Array = Stage.layout(s).get("objs", [])
	var cnt := mini(obj_count(s), lay.size())
	var hands: int = f[D.F_Y] + int(def["hurt_height"]) + 200
	for i in cnt:
		var b := i * D.O_SIZE
		if s.objs[b + D.O_KIND] != D.OBJ_ZIP: continue
		var L: int = s.objs[b + D.O_A]
		if L <= 0: continue
		var e: Dictionary = lay[i]
		var a: Array = e["a"]
		var z: Array = e["b"]
		var dx: int = z[0] - a[0]
		var dy: int = z[1] - a[1]
		var dz: int = z[2] - a[2]
		var t := clampi(((f[D.F_X] - a[0]) * dx + (hands - a[1]) * dy + (f[D.F_Z] - a[2]) * dz) / L, 0, L)
		var q := zip_point(e, L, t)
		var ex: int = f[D.F_X] - q[0]
		var ey: int = hands - q[1]
		var ez: int = f[D.F_Z] - q[2]
		var reach: int = e.get("reach", ZIP_REACH)
		if ex * ex + ey * ey + ez * ez > reach * reach: continue
		# downhill: toward the lower end (a level line: the way you were moving along it)
		var dir := 1
		if dy > 0: dir = -1
		elif dy == 0 and f[D.F_VX] * dx + f[D.F_VZ] * dz < 0: dir = -1
		if (dir > 0 and t >= L - ZIP_END) or (dir < 0 and t <= ZIP_END): continue   # (already at the bottom)
		_consume(f, D.IN_ACTION)
		f[D.F_POLE] = i
		f[D.F_PANG] = t
		f[D.F_PDIR] = dir
		f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
		f[D.F_GROUNDED] = 0
		f[D.F_MOVE] = -1
		f[D.F_HITMASK] = 0
		_set_state(f, D.S_ZIP)
		_zip_place(s, f, def, e, L, t)
		s.objs[b + D.O_OWNER] = p
		s.objs[b + D.O_LAST] = s.frame
		return true
	return false

## Hang the rider from the cable at t mm along it, facing downhill.
static func _zip_place(s: SimState, f: PackedInt32Array, def: Dictionary, e: Dictionary, L: int, t: int) -> void:
	var q := zip_point(e, L, t)
	var lim: int = Stage.half(s) - int(def["hurt_radius"])
	f[D.F_X] = clampi(q[0], -lim, lim)
	f[D.F_Z] = clampi(q[2], -lim, lim)
	f[D.F_Y] = q[1] - int(def["hurt_height"]) - 200
	var a: Array = e["a"]
	var z: Array = e["b"]
	var hx: int = (z[0] - a[0]) * f[D.F_PDIR]
	var hz: int = (z[2] - a[2]) * f[D.F_PDIR]
	if hx != 0 or hz != 0: f[D.F_FACE] = FX.atan2_q(hx, hz)

## Riding a zip line: slide downhill at the line's speed; Jump hops off, Down / Action / Drop let go, Attack lets
## go into a flying kick; at the end you drop off with the line's speed.
static func _zip_tick(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int) -> void:
	var i := f[D.F_POLE]
	var lay: Array = Stage.layout(s).get("objs", [])
	if obj_kind(s, i) != D.OBJ_ZIP or i >= lay.size():
		f[D.F_POLE] = -1
		_set_state(f, D.S_AIR)
		return
	var e: Dictionary = lay[i]
	var L: int = s.objs[i * D.O_SIZE + D.O_A]
	var spd: int = e.get("speed", ZIP_SPEED)
	var t := clampi(f[D.F_PANG] + f[D.F_PDIR] * spd, 0, L)
	f[D.F_PANG] = t
	_zip_place(s, f, def, e, L, t)
	f[D.F_VX] = 0; f[D.F_VY] = 0; f[D.F_VZ] = 0
	if t <= 0 or t >= L:
		_zip_release(f, e, L, spd, 0)   # the end of the line
		return
	if f[D.F_SFRAME] < ZIP_HOLD_MIN: return
	if _consume(f, D.IN_JUMP):
		_zip_release(f, e, L, spd, int(def["jump_vel"]) * ZIP_HOP_Q >> 12)
		return
	if _consume(f, D.IN_ATTACK):
		_zip_release(f, e, L, spd, 0)
		_start_move(s, p, f, def["move_index"]["air_k"])
		return
	if (inp & D.IN_DOWN) or _consume(f, D.IN_ACTION | D.IN_DISCARD):
		_zip_release(f, e, L, spd, 0)

## Off the line, carrying its speed along it (level part only) and vy up.
static func _zip_release(f: PackedInt32Array, e: Dictionary, L: int, spd: int, vy: int) -> void:
	var a: Array = e["a"]
	var z: Array = e["b"]
	var l := maxi(L, 1)
	f[D.F_VX] = spd * (z[0] - a[0]) * f[D.F_PDIR] / l
	f[D.F_VZ] = spd * (z[2] - a[2]) * f[D.F_PDIR] / l
	f[D.F_VY] = vy
	f[D.F_GROUNDED] = 0
	f[D.F_POLE] = -1
	f[D.F_POLECD] = POLE_COOLDOWN
	_set_state(f, D.S_AIR)

## The dock breaks away: everyone is airborne, loose items and stones fall away.
static func _begin_fall(s: SimState) -> void:
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		f[D.F_GROUNDED] = 0
		f[D.F_POLE] = -1
		f[D.F_Y] = maxi(f[D.F_Y], 2500)
		# the skydive's arena is narrower than the dock: bring anyone near the dock's edge inside it now
		# (someone frozen in hitstop wouldn't be walled in until it ends)
		var flim: int = Stage.half(s) - int(FighterDB.hurt_r[f[D.F_CHAR]])
		f[D.F_X] = clampi(f[D.F_X], -flim, flim)
		f[D.F_Z] = clampi(f[D.F_Z], -flim, flim)
		f[D.F_VY] = 30
		match f[D.F_STATE]:
			D.S_IDLE, D.S_RUN, D.S_JUMPSQUAT, D.S_LAND, D.S_GETUP, D.S_POLE, D.S_DOWN, D.S_HANG, D.S_ZIP:
				if f[D.F_HP] > 0: _set_state(f, D.S_AIR)
			D.S_GRABBING:
				if f[D.F_GRAB] >= 0: _set_state(s.fighters[f[D.F_GRAB]], D.S_AIR)
				f[D.F_GRAB] = -1
				_set_state(f, D.S_AIR)
	for it in s.items:
		if (it[D.I_KIND] == IK_CANNON or it[D.I_KIND] == IK_TANK) and it[D.I_STATE] == D.IS_HELD:
			s.fighters[it[D.I_OWNER]][D.F_ITEM] = -1
			it[D.I_STATE] = D.IS_NONE
		if it[D.I_STATE] == D.IS_GROUND: it[D.I_STATE] = D.IS_NONE
	for st in s.stones:
		if st[D.G_STATE] == D.GS_FREE: _respawn_stone(st, 60)

## The galleon breaks up on the reef: everyone is thrown clear and lands on the island's beach;
## loose things on the deck go down with the ship (held ones come along, but not the guns).
static func _begin_island(s: SimState) -> void:
	for it in s.items:
		if (it[D.I_KIND] == IK_CANNON or it[D.I_KIND] == IK_TANK) and it[D.I_STATE] == D.IS_HELD:
			s.fighters[it[D.I_OWNER]][D.F_ITEM] = -1
			it[D.I_STATE] = D.IS_NONE
		if it[D.I_STATE] == D.IS_GROUND: it[D.I_STATE] = D.IS_NONE
	for st in s.stones:
		if st[D.G_STATE] == D.GS_FREE: _respawn_stone(st, 90)
	var starts: Array = Stage.layout(s)["starts"]
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		f[D.F_X] = starts[p][0]
		f[D.F_Z] = starts[p][1]
		f[D.F_Y] = maxi(f[D.F_Y], Stage.LAND_FROM)
		f[D.F_VX] = 0; f[D.F_VZ] = 0; f[D.F_VY] = 0
		f[D.F_GROUNDED] = 0
		f[D.F_POLE] = -1
		if f[D.F_HP] > 0 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN, D.S_JUMPSQUAT, D.S_LAND, D.S_GETUP, D.S_POLE, D.S_DOWN, D.S_ZIP]:
			_set_state(f, D.S_AIR)
		elif f[D.F_STATE] == D.S_GRABBING:   # (a throw under way as the ship goes down: let go, as the skydive does. The held one used to hang 5 m up)
			if f[D.F_GRAB] >= 0: _set_state(s.fighters[f[D.F_GRAB]], D.S_AIR)
			f[D.F_GRAB] = -1
			_set_state(f, D.S_AIR)
	s.item_spawn_timer = mini(s.item_spawn_timer, 90)
	_place_props(s)

## The airship deck arrives underneath: everyone drops in from above it.
static func _begin_deck(s: SimState) -> void:
	var h := Stage.half(s) - 1200
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		f[D.F_X] = clampi(f[D.F_X], -h, h)
		f[D.F_Z] = clampi(f[D.F_Z], -h, h)
		f[D.F_Y] = maxi(f[D.F_Y], Stage.LAND_FROM)
		f[D.F_VY] = 0
		f[D.F_GROUNDED] = 0
	s.item_spawn_timer = mini(s.item_spawn_timer, 90)
	_place_props(s)

static func _respawn_stone(st: PackedInt32Array, delay: int) -> void:
	st[D.G_STATE] = D.GS_SPAWN_WAIT
	st[D.G_OWNER] = -1
	st[D.G_TIMER] = delay
	st[D.G_VX] = 0; st[D.G_VY] = 0; st[D.G_VZ] = 0

# =====================================================================
# Clobberstones
const STONE_SAFE := 240   # 4 s: a stone just picked up can't be knocked loose (crowded matches only, see _crowded)

static func _drop_stone(s: SimState, p: int, f: PackedInt32Array, all: bool) -> void:
	if f[D.F_PC] > 0 or f[D.F_STONES] == 0: return
	if not all and f[D.F_STONESAFE] > 0: return   # just picked one up in a crowded match: it holds (a KO still scatters them)
	for g in D.STONE_COUNT:
		if f[D.F_STONES] & (1 << g):
			var st: PackedInt32Array = s.stones[g]
			f[D.F_STONES] &= ~(1 << g)
			st[D.G_STATE] = D.GS_FREE
			st[D.G_OWNER] = -1
			st[D.G_X] = f[D.F_X]
			st[D.G_Y] = f[D.F_Y] + 1200
			st[D.G_Z] = f[D.F_Z]
			var a := FX.rng_next(s.rng) & FX.ANG_MASK
			st[D.G_VX] = 70 * FX.sin_q(a) >> 12
			st[D.G_VZ] = 70 * FX.cos_q(a) >> 12
			st[D.G_VY] = 150
			st[D.G_TIMER] = 30   # can't be grabbed for half a second
			if not all: return

static func _end_power_change(s: SimState, p: int, f: PackedInt32Array) -> void:
	f[D.F_PC] = 0
	f[D.F_POW] = 0
	var k := 0
	for g in D.STONE_COUNT:
		if f[D.F_STONES] & (1 << g):
			var st: PackedInt32Array = s.stones[g]
			st[D.G_STATE] = D.GS_FREE
			st[D.G_OWNER] = -1
			st[D.G_X] = f[D.F_X]
			st[D.G_Y] = f[D.F_Y] + 1500
			st[D.G_Z] = f[D.F_Z]
			var a := (k * 1365 + (s.frame & 255)) & FX.ANG_MASK
			st[D.G_VX] = 110 * FX.sin_q(a) >> 12
			st[D.G_VZ] = 110 * FX.cos_q(a) >> 12
			st[D.G_VY] = 200
			st[D.G_TIMER] = 45
			k += 1
	f[D.F_STONES] = 0

static func _update_stones(s: SimState) -> void:
	for g in D.STONE_COUNT:
		var st: PackedInt32Array = s.stones[g]
		match st[D.G_STATE]:
			D.GS_SPAWN_WAIT:
				if s.round_over > 0 or not Stage.has_floor(s): continue
				if s.mutators & (MUT_CLOBBER_ALWAYS | MUT_NO_STONES) and s.training == 0: continue   # everyone's transformed already, or the NO STONES rule: no stones
				st[D.G_TIMER] -= 1
				if st[D.G_TIMER] <= 0:
					var r := FX.rng_next(s.rng)
					st[D.G_STATE] = D.GS_FREE
					st[D.G_X] = ((r & 0xFFFF) % 12000) - 6000
					st[D.G_Z] = (((r >> 16) & 0xFFFF) % 12000) - 6000
					var sp1: Array = Stage.safe_spot(s, st[D.G_X], st[D.G_Z])   # (onto a platform when the floor is molten)
					st[D.G_X] = sp1[0]; st[D.G_Z] = sp1[1]
					st[D.G_Y] = 6000
					st[D.G_VX] = 0
					st[D.G_VY] = 0
					st[D.G_VZ] = 0
					st[D.G_TIMER] = 0
			D.GS_HELD:
				var o: PackedInt32Array = s.fighters[st[D.G_OWNER]]
				st[D.G_X] = o[D.F_X]; st[D.G_Y] = o[D.F_Y]; st[D.G_Z] = o[D.F_Z]
			D.GS_FREE:
				if st[D.G_TIMER] > 0: st[D.G_TIMER] -= 1
				var gs_prev := st[D.G_Y]
				var gs_surf := Stage.surface_below(s, st[D.G_X], st[D.G_Z], gs_prev + STEP_UP)
				if st[D.G_Y] < gs_surf and gs_surf != Stage.NO_FLOOR:
					st[D.G_Y] = gs_surf   # carried up by the lift
					gs_prev = gs_surf
				if st[D.G_Y] > gs_surf or st[D.G_VY] > 0:
					st[D.G_VY] -= 10
					st[D.G_X] += st[D.G_VX]; st[D.G_Y] += st[D.G_VY]; st[D.G_Z] += st[D.G_VZ]
					gs_surf = Stage.surface_below(s, st[D.G_X], st[D.G_Z], gs_prev)
					if gs_surf == Stage.NO_FLOOR and st[D.G_Y] < -4000:
						_respawn_stone(st, 120)
						continue
					if st[D.G_Y] <= gs_surf:
						st[D.G_Y] = gs_surf
						st[D.G_VY] = -st[D.G_VY] / 3 if st[D.G_VY] < -40 else 0
						st[D.G_VX] = st[D.G_VX] * 2 / 3
						st[D.G_VZ] = st[D.G_VZ] * 2 / 3
				# never inside a solid block (a knocked-loose stone drifting into one fell through to the floor inside it,
				# where nobody could reach it: no Clobber Mode for the rest of the round)
				if Stage.inside_solid(s, st[D.G_X], st[D.G_Y], st[D.G_Z], STONE_SOLID_R):
					var po: Array = Stage.push_out_of_solids(s, st[D.G_X], st[D.G_Y], st[D.G_Z], STONE_SOLID_R)
					st[D.G_X] = po[0]; st[D.G_Z] = po[1]
				var sh := Stage.half(s)
				st[D.G_X] = clampi(st[D.G_X], -sh + 400, sh - 400)
				st[D.G_Z] = clampi(st[D.G_Z], -sh + 400, sh - 400)
				if st[D.G_TIMER] > 0: continue
				for p in s.fighters.size():
					var f: PackedInt32Array = s.fighters[p]
					if f[D.F_ACTIVE] == 0 or f[D.F_PC] > 0: continue
					if f[D.F_STATE] in [D.S_KO, D.S_LAUNCHED, D.S_DOWN, D.S_GRABBED, D.S_HELP, D.S_MAGNET] or f[D.F_HP] <= 0: continue
					var dx := st[D.G_X] - f[D.F_X]
					var dz := st[D.G_Z] - f[D.F_Z]
					var dy := st[D.G_Y] - f[D.F_Y]
					# a stone resting on a platform has to be collected up there
					var resting := st[D.G_Y] > 0 and st[D.G_VY] == 0
					if dx * dx + dz * dz <= STONE_PICK_R * STONE_PICK_R and dy > -400 and dy < (700 if resting else 2200):
						st[D.G_STATE] = D.GS_HELD
						st[D.G_OWNER] = p
						f[D.F_STONES] |= (1 << g)
						if _crowded(s): f[D.F_STONESAFE] = STONE_SAFE
						if f[D.F_STONES] == (1 << D.STONE_COUNT) - 1:
							_begin_power_change(s, p, f)
						break

## 3 or more fighters still in the fight (ghosts don't count): with that many fists around, a stone picked up is
## knocked loose again before its holder can find the next one (4-player CPU probe: 1.5 transformations a round and 6%
## of the damage dealt transformed, against 2.3 and 18% one on one), so the newest stone holds for STONE_SAFE ticks.
static func _crowded(s: SimState) -> bool:
	var k := 0
	for f in s.fighters:
		if f[D.F_ACTIVE] != 0 and f[D.F_GHOST] == 0 and f[D.F_STATE] != D.S_KO: k += 1
	return k >= 3

static func _begin_power_change(s: SimState, p: int, f: PackedInt32Array) -> void:
	f[D.F_PC] = 1
	f[D.F_POW] = POW_MAX
	f[D.F_MOVE] = -1
	if f[D.F_STATE] == D.S_GRABBING and f[D.F_GRAB] >= 0:
		_set_state(s.fighters[f[D.F_GRAB]], D.S_IDLE)
		f[D.F_GRAB] = -1
	_set_state(f, D.S_PCHANGE_IN)
	f[D.F_INVULN] = PC_INTRO + 10
	# nobody may hold stones while one fighter is Power Changed: they're all on this fighter

# =====================================================================
## Fight clock: at the time limit Sudden Death starts (everyone standing drops to 1 life and
## meteors fall); when that runs out with more than one fighter left, the fight is a draw.
static func _update_fight_clock(s: SimState) -> void:
	s.fight_timer += 1
	var lim := s.time_limit
	if lim <= 0: return   # no time limit: fight to the finish
	if s.fight_timer >= lim and respawn_on(s):   # the KO race: time's up, the tallies decide (no Sudden Death)
		s.round_over = 1
		s.winner = respawn_leader(s)
		return
	if s.fight_timer == lim:
		for f in s.fighters:
			if f[D.F_ACTIVE] == 1 and f[D.F_HP] > 0: f[D.F_HP] = 1
	if s.fight_timer < lim: return
	if s.fight_timer >= lim + SUDDEN_TICKS:
		s.round_over = 1
		s.winner = -1
		return
	if (s.fight_timer - lim) % METEOR_EVERY == 0 and Stage.has_floor(s):
		# a meteor drops toward a random spot, half the time right on top of someone
		var r := FX.rng_next(s.rng)
		var ah := Stage.half(s) - 600
		var x := ((r >> 4) % (ah * 2)) - ah
		var z := ((r >> 16) % (ah * 2)) - ah
		if r % 2 == 0:
			var t: PackedInt32Array = s.fighters[(r >> 8) % s.fighters.size()]
			if t[D.F_ACTIVE] == 1 and t[D.F_HP] > 0:
				x = t[D.F_X]
				z = t[D.F_Z]
		var m := _spawn_item(s, IK_BOMB, x, 9000, z)
		var mt: PackedInt32Array = s.items[m]
		mt[D.I_STATE] = D.IS_FLYING
		mt[D.I_OWNER] = -1
		mt[D.I_VY] = -120
		mt[D.I_TIMER] = 0
		mt[D.I_USES] = METEOR_MARK   # marks a meteor (drawn as a burning rock)

static func is_sudden_death(s: SimState) -> bool:
	return s.time_limit > 0 and s.fight_timer >= s.time_limit and s.round_over == 0

## Set the match rules on a fresh match (before the first step). time_s: seconds, 0 = no limit.
static func set_rules(s: SimState, time_s: int, item_rate: int, hazards: int, teams: int = 0, item_mask: int = ITEM_MASK_ALL) -> void:
	s.item_mask = item_mask & ITEM_MASK_ALL
	s.time_limit = maxi(time_s, 0) * 60
	s.item_rate = clampi(item_rate, 0, 3)
	s.hazards = 1 if hazards != 0 else 0
	s.teams = 1 if teams != 0 else 0
	for p in s.fighters.size(): s.fighters[p][D.F_TEAM] = _team_of(s, p) if s.teams == 1 else p
	if s.item_rate == 0: s.item_spawn_timer = 1 << 30

## Shop-only / mixed item kinds allowed in a fresh match (GATED_ITEMS bits; main.gd passes
## Progress.unlocked_item_mask(), online the host's mask from the rules). 0 = none of them (the default).
static func set_extra_items(s: SimState, mask: int) -> void:
	s.extra_items = mask & EXTRA_ITEMS_ALL

## Party mutators for a fresh match (before the first step; the same on every peer): MUT_* bits.
static func set_mutators(s: SimState, mask: int) -> void:
	s.mutators = mask & MUT_ALL
	_apply_round_mutators(s)

## Ghosts on (1) or off (0) for a fresh match. They only ever appear in a free-for-all fight (no teams, boss,
## gauntlet or training), whatever this says.
static func set_ghosts(s: SimState, on: int) -> void:
	s.ghosts = 1 if on != 0 else 0

## Ghosts allowed in this fight right now?
static func ghosts_on(s: SimState) -> bool:
	return s.ghosts == 1 and s.respawn == 0 and s.teams == 0 and s.training == 0 and not Boss.active(s) and not Mobs.active(s)

## The KO race on (1) or off (0) for a fresh match (after set_rules; the same on every peer). Needs a time limit:
## RESPAWN_TIME seconds when the rules had none.
static func set_respawn(s: SimState, on: int) -> void:
	s.respawn = 1 if on != 0 else 0
	if s.respawn == 1 and s.time_limit <= 0: s.time_limit = RESPAWN_TIME * 60

## KO race rules in force right now (never in training, boss fights or the Gauntlet).
static func respawn_on(s: SimState) -> bool:
	return s.respawn == 1 and s.training == 0 and s.time_limit > 0 and not Boss.active(s) and not Mobs.active(s)

## A seat's KO race tally [party points, KOs, falls, damage] (its team's, in a team battle; points are 0 outside
## a party mode).
static func respawn_score(s: SimState, p: int) -> Array:
	var out := [0, 0, 0, 0]
	for q in s.fighters.size():
		if s.fighters[q][D.F_ACTIVE] == 0 or q >= 4: continue
		if q != p and not _ally(s, p, q): continue
		out[0] += s.pts[q] / 60
		out[1] += s.stat_kos[q]
		out[2] += s.falls[q]
		out[3] += s.stat_dmg[q]
	return out

## Who's ahead in the KO race: the seat with the most party points (a party mode), then the most KOs, then the fewest
## falls, then the most damage (a team: its first seat). -1 when the best are level on all of them.
static func respawn_leader(s: SimState) -> int:
	var best := -1
	var bs: Array = []
	var tie := false
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 0: continue
		if best >= 0 and _ally(s, p, best): continue   # (a team counts once, as its first seat)
		var sc := respawn_score(s, p)
		var c := 0 if best < 0 else _respawn_cmp(sc, bs)
		if best < 0 or c > 0:
			best = p
			bs = sc
			tie = false
		elif c == 0:
			tie = true
	return -1 if tie else best

static func _respawn_cmp(a: Array, b: Array) -> int:
	if a[0] != b[0]: return 1 if a[0] > b[0] else -1
	if a[1] != b[1]: return 1 if a[1] > b[1] else -1
	if a[2] != b[2]: return 1 if a[2] < b[2] else -1
	if a[3] != b[3]: return 1 if a[3] > b[3] else -1
	return 0

## Back into the KO race: full life, no stones / item / Clobber Mode, dropping in at the start spot farthest from
## the nearest foe still standing (on a platform when the floor is lava), invulnerable for a moment.
static func _respawn(s: SimState, p: int, f: PackedInt32Array) -> void:
	if f[D.F_ITEM] >= 0: _drop_item(s, p, f)
	if f[D.F_PC] > 0: _end_power_change(s, p, f)
	_drop_stone(s, p, f, true)
	var starts: Array = Stage.layout(s).get("starts", [[-5500, -5500, 512], [5500, 5500, 2560], [5500, -5500, 3584], [-5500, 5500, 1536]])
	var pick: Array = starts[p % starts.size()]
	var far := -1
	for k in starts.size():
		var st: Array = starts[(p + k) % starts.size()]   # (ties go to the seat's own corner first)
		var near := 1 << 60
		for q in s.fighters.size():
			var o: PackedInt32Array = s.fighters[q]
			if q == p or o[D.F_ACTIVE] == 0 or o[D.F_HP] <= 0 or _ally(s, p, q): continue
			var dx: int = o[D.F_X] - int(st[0])
			var dz: int = o[D.F_Z] - int(st[1])
			near = mini(near, dx * dx + dz * dz)
		if near > far:
			far = near
			pick = st
	var xz := Stage.safe_spot(s, int(pick[0]), int(pick[1]))
	var y := f[D.F_Y]
	if Stage.has_floor(s):
		y = maxi(Stage.surface_below(s, xz[0], xz[1], 99999), 0) + RESPAWN_DROP
	else:   # the skydive: level with the highest fighter still in it
		for o in s.fighters:
			if o[D.F_ACTIVE] == 1 and o[D.F_HP] > 0: y = maxi(y, o[D.F_Y])
	var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
	f[D.F_X] = xz[0]
	f[D.F_Y] = y
	f[D.F_Z] = xz[1]
	f[D.F_VX] = 0
	f[D.F_VY] = 0
	f[D.F_VZ] = 0
	f[D.F_FACE] = int(pick[2]) if pick.size() > 2 else f[D.F_FACE]
	f[D.F_HP] = def["hp"]
	f[D.F_POW] = 0
	f[D.F_GROUNDED] = 0
	f[D.F_INVULN] = RESPAWN_INVULN
	f[D.F_HITSTUN] = 0
	f[D.F_HITSTOP] = 0
	f[D.F_FROZEN] = 0
	f[D.F_MOVE] = -1
	f[D.F_GRAB] = -1
	f[D.F_POLE] = -1
	f[D.F_DROPY] = -1
	f[D.F_LASTHITBY] = -1
	f[D.F_COMBO] = 0
	f[D.F_CHAIN] = 0
	f[D.F_CHAINT] = 0
	f[D.F_JUGGLE] = 0
	f[D.F_MASH] = 0
	f[D.F_ROLL] = 0
	f[D.F_LANDLAG] = 0
	f[D.F_GHOST] = 0
	f[D.F_AIRJUMPS] = def["air_jumps"]
	_set_state(f, D.S_AIR)

# =====================================================================
# Versus party modes (PARTY_*): Stone Keeper, King of the Hill, Bomb Tag

## A party mode for a fresh match (after set_rules; the same on every peer). Turns the KO race on (it needs the
## respawns and the time limit: PARTY_TIME seconds when the rules had none).
static func set_party(s: SimState, mode: int) -> void:
	s.party = mode if mode > PARTY_NONE and mode < PARTY_NAMES.size() else PARTY_NONE
	if s.party != PARTY_NONE:
		if s.time_limit <= 0: s.time_limit = PARTY_TIME * 60
		set_respawn(s, 1)
	_party_reset(s)

## How a Versus round is won, for a fresh match (after set_rules; the same on every peer): the KO race (respawn 1) and /
## or a party mode (PARTY_*). A party mode turns the KO race on itself, with PARTY_TIME when the rules have no time
## limit (set_respawn first would have given it RESPAWN_TIME).
static func set_win_rules(s: SimState, respawn: int, party: int) -> void:
	var pm := party if party > PARTY_NONE and party < PARTY_NAMES.size() else PARTY_NONE
	set_respawn(s, respawn if pm == PARTY_NONE else 0)
	set_party(s, pm)

## A party mode in force right now (it rides on the KO race: never in training, boss fights or the Gauntlet).
static func party_on(s: SimState) -> bool:
	return s.party != PARTY_NONE and respawn_on(s)

## Seat p's points this round (whole points; its own, not its team's).
static func party_points(s: SimState, p: int) -> int:
	return s.pts[p] / 60 if p >= 0 and p < s.pts.size() else 0

## The bomb's carrier in Bomb Tag (-1: nobody right now).
static func bomb_holder(s: SimState) -> int:
	return s.pst[PST_HOLDER] if s.party == PARTY_BOMB and party_on(s) else -1

static func _party_reset(s: SimState) -> void:
	s.pts = PackedInt32Array([0, 0, 0, 0])
	s.pst = PackedInt32Array([0, 0, 0, 0])
	if s.party == PARTY_HILL:
		s.pst[PST_SPOT] = 0   # the first ring is in the middle (or the next usable spot)
		if not _hill_ok(s, 0): s.pst[PST_SPOT] = _hill_next(s, 0, false)
		s.pst[PST_TIMER] = HILL_MOVE
	elif s.party == PARTY_BOMB:
		s.pst[PST_HOLDER] = -1
		s.pst[PST_FUSE] = TAG_FIRST

## The spots the hill can sit on, round the middle of the arena: [x, z] (Stage.safe_spot: on a platform over lava).
static func hill_spots(s: SimState) -> Array:
	var a := Stage.half(s) * 2 / 5
	return [[0, 0], [a, a], [-a, -a], [a, -a], [-a, a], [0, a], [0, -a], [a, 0], [-a, 0]]

## Where the hill is now: [x, y (its floor), z]; y is Stage.NO_FLOOR when there's nothing to stand on (the skydive).
static func hill_at(s: SimState) -> Array:
	var sp: Array = hill_spots(s)
	var c: Array = sp[clampi(s.pst[PST_SPOT], 0, sp.size() - 1)]
	var xz := Stage.safe_spot(s, int(c[0]), int(c[1]))
	return [xz[0], Stage.surface_below(s, xz[0], xz[1], 99999), xz[1]]

static func _hill_ok(s: SimState, i: int) -> bool:
	var sp: Array = hill_spots(s)
	var xz := Stage.safe_spot(s, int(sp[i][0]), int(sp[i][1]))
	var y := Stage.surface_below(s, xz[0], xz[1], 99999)
	return y != Stage.NO_FLOOR and y <= HILL_MAX_TOP

## The next spot after `cur`: a random other one (roll: the rng), skipping spots up on tall blocks.
static func _hill_next(s: SimState, cur: int, roll: bool) -> int:
	var n: int = hill_spots(s).size()
	var i := (cur + 1 + (FX.rng_next(s.rng) % (n - 1) if roll else 0)) % n
	for k in n:
		var j := (i + k) % n
		if j != cur and _hill_ok(s, j): return j
	return cur

## Is fighter f standing in the hill (h: hill_at)?
static func in_hill(f: PackedInt32Array, h: Array) -> bool:
	if not _standing(f) or int(h[1]) == Stage.NO_FLOOR: return false
	var dx: int = f[D.F_X] - int(h[0])
	var dz: int = f[D.F_Z] - int(h[2])
	var dy: int = f[D.F_Y] - int(h[1])
	return dx * dx + dz * dz <= HILL_R * HILL_R and dy >= -HILL_LOW and dy <= HILL_HIGH

static func _standing(f: PackedInt32Array) -> bool:
	return f[D.F_ACTIVE] == 1 and f[D.F_HP] > 0 and f[D.F_STATE] != D.S_KO and f[D.F_GHOST] == 0

static func _party_tick(s: SimState) -> void:
	var n := mini(s.fighters.size(), 4)
	match s.party:
		PARTY_KEEPER:
			for p in n:
				var f: PackedInt32Array = s.fighters[p]
				if not _standing(f): continue
				if f[D.F_PC] > 0:
					s.pts[p] += KEEPER_PC
				else:
					for g in D.STONE_COUNT:
						if f[D.F_STONES] & (1 << g): s.pts[p] += 1
		PARTY_HILL:
			s.pst[PST_TIMER] -= 1
			if s.pst[PST_TIMER] <= 0 or not _hill_ok(s, s.pst[PST_SPOT]):
				s.pst[PST_SPOT] = _hill_next(s, s.pst[PST_SPOT], true)
				s.pst[PST_TIMER] = HILL_MOVE
			var h := hill_at(s)
			var sides := 0
			for p in n:
				if in_hill(s.fighters[p], h): sides |= 1 << s.fighters[p][D.F_TEAM]
			# one side alone in the ring: HILL_ALONE a second each; shared with a foe: one every HILL_SHARED seconds
			var add := HILL_ALONE if sides != 0 and (sides & (sides - 1)) == 0 else (1 if s.fight_timer % HILL_SHARED == 0 else 0)
			for p in n:
				if in_hill(s.fighters[p], h): s.pts[p] += add
		PARTY_BOMB:
			if s.pst[PST_CD] > 0: s.pst[PST_CD] -= 1
			var hp: int = s.pst[PST_HOLDER]
			if hp >= 0 and not _standing(s.fighters[hp]):   # carried into a KO: it goes to the leader after the gap
				s.pst[PST_HOLDER] = -1
				s.pst[PST_FUSE] = TAG_GAP
				hp = -1
			s.pst[PST_FUSE] -= 1
			if s.pst[PST_FUSE] <= 0:
				if hp >= 0:
					var f: PackedInt32Array = s.fighters[hp]
					s.pts[hp] = maxi(s.pts[hp] - TAG_COST, 0)
					s.pst[PST_HOLDER] = -1
					s.pst[PST_FUSE] = TAG_GAP
					s.pst[PST_BLASTS] += 1
					_explode(s, f[D.F_X], f[D.F_Y] + 900, f[D.F_Z], -1, true, TAG_DMG)   # (hp stays: no point for it this tick)
				else:
					hp = _bomb_pick(s)
					s.pst[PST_HOLDER] = hp
					s.pst[PST_FUSE] = TAG_FUSE if hp >= 0 else TAG_GAP
					s.pst[PST_CD] = TAG_PASS_CD
			for p in n:
				if p != hp and _standing(s.fighters[p]): s.pts[p] += 1

## Who gets the bomb: the standing fighter with the most points (its own), a tie settled by the rng; -1 if nobody stands.
static func _bomb_pick(s: SimState) -> int:
	var best := -1
	var cands: Array[int] = []
	for p in mini(s.fighters.size(), 4):
		if not _standing(s.fighters[p]): continue
		if s.pts[p] > best:
			best = s.pts[p]
			cands = [p]
		elif s.pts[p] == best:
			cands.append(p)
	if cands.is_empty(): return -1
	if cands.size() == 1: return cands[0]
	return cands[FX.rng_next(s.rng) % cands.size()]

## Bomb Tag: a hit from the carrier hands the bomb to the fighter it hit (still standing, not on their side).
static func _bomb_pass(s: SimState, a: int, t: int, tgt: PackedInt32Array) -> void:
	if s.party != PARTY_BOMB or a < 0 or a >= 4 or t < 0 or t >= 4 or a == t: return
	if s.pst[PST_HOLDER] != a or s.pst[PST_CD] > 0 or tgt[D.F_HP] <= 0 or _ally(s, a, t) or not party_on(s): return
	s.pst[PST_HOLDER] = t
	s.pst[PST_CD] = TAG_PASS_CD

## Teams with seats 1 & 2 against 3 & 4 (the co-op Arcade's free-for-alls: both players on one side) for a fresh
## match: turns teams on.
static func set_team_pairs(s: SimState) -> void:
	s.teams = 1
	s.team_pairs = 1
	for p in s.fighters.size(): s.fighters[p][D.F_TEAM] = _team_of(s, p)

## A seat's side in a team battle (team_pairs: 1 & 2 / 3 & 4, else 1 & 3 / 2 & 4).
static func _team_of(s: SimState, p: int) -> int:
	return p / 2 if s.team_pairs == 1 else p % 2

## Arcade Remix (1) for a fresh match: the Gauntlet's bigger waves (Mobs.waves) and the Sun Idol's third phase
## (Boss sunfall). Call after set_gauntlet / set_boss.
static func set_remix(s: SimState, on: int) -> void:
	s.remix = 1 if on != 0 else 0
	if Mobs.active(s): Mobs.start(s)

## A knocked-out fighter whose time to rise as a ghost has come (the round still being fought).
static func _ghost_due(s: SimState, f: PackedInt32Array) -> bool:
	return f[D.F_SFRAME] >= GHOST_DELAY and f[D.F_HP] <= 0 and s.round_over == 0 and ghosts_on(s)

## A ghost's tick (S_KO with F_GHOST): float up to GHOST_Y and drift with the stick at half run speed inside
## the arena; Action drops a bomb straight down once the cooldown is over.
static func _ghost_tick(s: SimState, p: int, f: PackedInt32Array, def: Dictionary, inp: int, pressed: int) -> void:
	if f[D.F_GHOST] == 0:
		f[D.F_GHOST] = 1
		f[D.F_GHOSTCD] = GHOST_FIRST_CD
		f[D.F_GROUNDED] = 0
		f[D.F_INVULN] = 0
		f[D.F_HITSTOP] = 0
		if f[D.F_ITEM] >= 0: _drop_item(s, p, f)
		if f[D.F_PC] > 0: _end_power_change(s, p, f)
		_drop_stone(s, p, f, true)
	if f[D.F_GHOSTCD] > 0: f[D.F_GHOSTCD] -= 1
	# height: GHOST_Y over the floor; on a stage with no floor (the skydive) above the highest fighter still in it
	var want := GHOST_Y
	if not Stage.has_floor(s):
		want = -99999
		for o in s.fighters:
			if o[D.F_ACTIVE] == 1 and o[D.F_HP] > 0: want = maxi(want, o[D.F_Y] + GHOST_Y - 1000)
		if want == -99999: want = f[D.F_Y]
	f[D.F_VY] = clampi(want - f[D.F_Y], -GHOST_RISE, GHOST_RISE)
	var a := _stick_angle(inp)
	var spd: int = int(def["run_speed"]) / 2
	if s.mutators & MUT_TURBO: spd = spd * TURBO_Q >> 12
	if a >= 0 and s.round_over == 0:
		f[D.F_FACE] = FX.turn_toward(f[D.F_FACE], a, 640)
		f[D.F_VX] = spd * FX.sin_q(a) >> 12
		f[D.F_VZ] = spd * FX.cos_q(a) >> 12
	else:
		_friction(f, 6)
	f[D.F_X] += f[D.F_VX]
	f[D.F_Y] += f[D.F_VY]
	f[D.F_Z] += f[D.F_VZ]
	var lim := Stage.half(s) - 400
	f[D.F_X] = clampi(f[D.F_X], -lim, lim)
	f[D.F_Z] = clampi(f[D.F_Z], -lim, lim)
	if (pressed & D.IN_ACTION) and f[D.F_GHOSTCD] == 0 and s.round_over == 0:
		f[D.F_GHOSTCD] = GHOST_COOLDOWN
		var i := _spawn_item(s, IK_BOMB, f[D.F_X], f[D.F_Y] - 300, f[D.F_Z])
		var it: PackedInt32Array = s.items[i]
		it[D.I_STATE] = D.IS_FLYING
		it[D.I_OWNER] = p
		it[D.I_VY] = GHOST_BOMB_VY
		it[D.I_USES] = GHOST_BOMB   # bursts on whatever it lands on (no fuse), GHOST_BOMB_DMG

## A flying bomb's blast damage: Clobber Drive rocks and ghosts' bombs are softer than a real bomb.
static func _bomb_dmg(it: PackedInt32Array) -> int:
	if it[D.I_USES] == DRIVE_ROCK: return 70
	if it[D.I_USES] == GHOST_BOMB: return GHOST_BOMB_DMG
	return 140

## Make a fresh match a training session: life never runs out (it stops at 1 and refills once a
## fighter is back on their feet in neutral), no clock, and the round never ends.
static func set_training(s: SimState) -> void:
	s.training = 1
	s.time_limit = 0

static func _training_refill(s: SimState) -> void:
	for f in s.fighters:
		if f[D.F_ACTIVE] == 0: continue
		if f[D.F_GROUNDED] == 1 and f[D.F_HITSTUN] == 0 and f[D.F_STATE] in [D.S_IDLE, D.S_RUN]:
			f[D.F_HP] = FighterDB.defs[f[D.F_CHAR]]["hp"]

## Make a fresh match a boss fight: everyone on one side against the Brass Colossus. The stage's
## own hazards are off (the boss is hazard enough).
static func set_boss(s: SimState, kind: int = Boss.KIND_COLOSSUS) -> void:
	Boss.spawn(s, kind)
	s.teams = 1
	s.hazards = 0
	s.time_limit = 0   # no clock: beat it or fall
	for f in s.fighters: f[D.F_TEAM] = 0

## Make a fresh match the Clockwork Gauntlet: everyone on one side against waves of soldiers.
static func set_gauntlet(s: SimState) -> void:
	Mobs.start(s)
	s.teams = 1
	s.hazards = 0
	s.time_limit = 0
	for f in s.fighters: f[D.F_TEAM] = 0

const ITEM_RESPAWN_BY_RATE := [0, 600, 300, 160]
const MAX_GROUND_BY_RATE := [0, 3, 5, 8]

static func _check_round(s: SimState) -> void:
	if s.round_over > 0: return
	if respawn_on(s): return   # the KO race: nobody is out for good; the clock ends it (_update_fight_clock)
	var alive := 0
	var last := -1
	var total := 0
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		total += 1
		if f[D.F_HP] > 0:
			alive += 1
			last = p
	if Mobs.active(s):
		# gauntlet: won when the last wave is cleared, lost when every fighter is down
		var up2 := -1
		for p in s.fighters.size():
			if s.fighters[p][D.F_ACTIVE] == 1 and s.fighters[p][D.F_HP] > 0 and up2 < 0: up2 = p
		if Mobs.cleared(s) or up2 < 0:
			s.round_over = 1
			s.winner = up2 if Mobs.cleared(s) else -1
		return
	if Boss.active(s):
		# boss fight: won when the boss falls, lost when every fighter is down
		var up := -1
		for p in s.fighters.size():
			if s.fighters[p][D.F_ACTIVE] == 1 and s.fighters[p][D.F_HP] > 0 and up < 0: up = p
		if s.boss[Boss.B_HP] <= 0 or up < 0:
			s.round_over = 1
			s.winner = up if s.boss[Boss.B_HP] <= 0 else -1
		return
	if s.teams == 1:
		# team battle: over when only one side has anyone standing; the winner is that side's first seat
		var sides := 0
		var standing := 0
		var first := [-1, -1]
		for p in s.fighters.size():
			var f2: PackedInt32Array = s.fighters[p]
			if f2[D.F_ACTIVE] == 0: continue
			sides |= 1 << f2[D.F_TEAM]
			if f2[D.F_HP] > 0:
				standing |= 1 << f2[D.F_TEAM]
				if first[f2[D.F_TEAM]] < 0: first[f2[D.F_TEAM]] = p
		if sides == 3 and standing != 3:
			s.round_over = 1
			s.winner = first[0] if standing == 1 else (first[1] if standing == 2 else -1)
		return
	if total >= 2 and alive <= 1:
		s.round_over = 1
		s.winner = last
