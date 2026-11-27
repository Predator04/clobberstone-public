## Stage data and geometry for the deterministic sim. Pure functions of SimState; integers only.
##
## A stage is a sequence of phases. Each phase has its own layout: arena size, whether there is a
## floor, poles, and platforms. Phase and phase timer live in SimState (stage_phase / stage_timer)
## so a phase change rolls back like everything else.
##
## Platforms are boxes [x0, x1, z0, z1, top, solid]:
##   solid = 1  a block standing on the floor (cargo stack): you can't walk into its sides,
##              you jump onto it.
##   solid = 0  a raised walkway (bridge, catwalk): you pass underneath, land on it from above,
##              and can drop through it with Down + Jump.
## An optional 7th field 2 marks a piston block (Clawtrap Arcade): flush with the floor, then it
## rises to p[4], stays up, and sinks again, on a cycle offset by the 8th field (see piston_top).
## An optional 7th field 1 marks a lift: a solid block whose top moves on a fixed cycle driven by
## stage_timer (see lift_top), so it needs no extra state and rolls back for free. p[4] is unused.
## An optional 7th field 3 marks a riser (a stage's mid-fight shape change): at the start of its phase
## its top is at the 8th field (where that block was the tick before the change, or 0 for a new one
## coming up out of the floor) and it moves to p[4] over RISE_TICKS, then stays (see riser_top).
class_name Stage

enum { PH_DOCK, PH_WARN, PH_FALL, PH_DECK, PH_FOUNDRY, PH_CLOCK, PH_DEPOT, PH_SHIP, PH_SINK, PH_ISLAND, PH_RUINS, PH_FROST, PH_ARCADE, PH_MELT, PH_TILT, PH_MIDNIGHT, PH_BLIZZARD }

## Stages: [name, first phase]. The phase id picks the layout, so every stage's phases are unique.
const STAGES := [["Skyhook Dock", PH_DOCK], ["Gearworks Foundry", PH_FOUNDRY], ["Clocktower Square", PH_CLOCK], ["Rivetworks Depot", PH_DEPOT], ["Stormbreak Galleon", PH_SHIP], ["Sunscorch Ruins", PH_RUINS], ["Frostpeak Observatory", PH_FROST], ["Clawtrap Arcade", PH_ARCADE]]

static func first_phase(stage_id: int) -> int:
	return STAGES[clampi(stage_id, 0, STAGES.size() - 1)][1]

# Gearworks Foundry hazards, all driven by stage_timer (so they roll back for free):
#  - steam vents: each erupts on its own 6 s cycle (offset per vent): 1 s warning, then 1 s of steam
#    that launches anyone standing over it;
#  - molten flood: once a minute the furnace overflows across the whole floor for 10 s (3 s warning).
#    Anyone on the floor gets burned and bounced: climb onto the catwalks, the gear dais or the stacks.
const VENT_CYCLE := 360
const VENT_WARN := 60
const VENT_ON := 60
const FLOOD_CYCLE := 3600
const FLOOD_WARN_AT := 2520       # 42 s into each minute
const FLOOD_AT := 2700            # floor floods at 45 s ...
const FLOOD_END := 3300           # ... until 55 s
# Then, once per fight (hazards on): at 60 s the furnace bursts (5 s of warning: the floor glows, the
# room shakes), and at 65 s the foundry changes shape for good (PH_MELT): four gear towers rise out of
# the vent grates and the freight lift locks at the top, and 2 s later molten iron floods the floor and
# stays. The fight goes on up on the gear towers, the dais, the ingot stacks and the catwalks; anyone who
# lands in the melt is burned and bounced toward the nearest platform. Stones that fall in come back
# down on a platform; loose items that fall in are gone.
const MELT_WARN_AT := 3600        # PH_FOUNDRY: the warning (flood_state 1) from here ...
const FOUNDRY_TIME := 3900        # ... to the change (65 s)
const MELT_FLOOD_AT := 150        # PH_MELT: the floor floods for good this long after the change
const RISE_TICKS := 120           # risers take 2 s to reach their height (at most 23 mm a tick: under STEP_UP / FLOOR_SNAP)

# Clocktower Square: every 45 s the great clock strikes. The bells toll for 3 s (the minute hand
# lowers), then the hand sweeps the whole square once, flat along the cobbles, in 4 s. Anyone on the
# ground in its path is bowled over: jump it, or be up on the plinth, the planters or the balconies.
const CLOCK_CYCLE := 2700
const CLOCK_WARN_AT := 2280       # bells from 38 s ...
const CLOCK_SWEEP_AT := 2460      # ... the sweep from 41 s to the end of the cycle (45 s)
const CLOCK_SWEEP := 240          # ticks for one full turn
const HAND_R0 := 1200             # the hand runs from the plinth edge ...
const HAND_R1 := 9000             # ... past the edge of the square
const HAND_H := 500               # only knocks over what's lower than this
const HAND_W := 350               # half its width (mm)
# Midnight (2026-11-26; hazards on): the hand's second sweep ends at 90 s, and as it does the clock strikes twelve
# (the bells and the darkening sky are the warning, from 85 s). PH_MIDNIGHT: night, four hour stones rise out of
# the dial at XII, III, VI and IX (1.2 m: above the hand), and the hand comes
# round every 30 s instead of every 45. 90 s keeps it out of the first match (90 s long) and most first Arcade fights.
const MIDNIGHT_WARN_AT := 5100    # PH_CLOCK: the warning from here (85 s) ...
const CLOCK_TIME := 5400          # ... to the change (90 s: the end of the hand's second sweep)
const MID_CYCLE := 1800           # PH_MIDNIGHT: the hand's cycle (30 s) ...
const MID_WARN_AT := 1380         # ... bells from 23 s ...
const MID_SWEEP_AT := 1560        # ... the sweep from 26 s to the end of the cycle
const HOUR_STONE_H := 1200

# Rivetworks Depot: two long conveyor belts carry anyone (and anything) standing on them; every
# 20 s they slow, stop and run the other way. A gantry crane drops a heavy crate on a marked spot
# every 8 s (the hook moves over it and a red ring shows where it will land).
const BELT_CYCLE := 1200          # ticks each way
const BELT_SPEED := 32            # mm per tick at full speed
const BELT_RAMP := 90             # ticks to slow down / speed up
const CRANE_EVERY := 480
const CRANE_WARN_AT := 300        # the ring appears under the hook ...
const CRANE_DROP_AT := 400        # ... the crate is let go (it lands about 0.6 s later)
const CRANE_FALL_END := 450

# Stormbreak Galleon: a fight on a galleon's deck in a storm. Every 12 s a big wave breaks over
# one rail (1.5 s warning) and sweeps everyone on the main deck toward the other side for 2/3 s;
# the raised fore and aft decks stay dry. After 60 s the ship strikes a reef: 3 s of breaking up,
# then everyone is thrown onto the beach of a small island, where the fight goes on.
const WAVE_EVERY := 720
const WAVE_WARN := 90
const WAVE_ON := 40
const WAVE_PUSH := 75             # mm per tick, toward the far rail
const SHIP_TIME := 3600
const SINK_TIME := 180

const DOCK_TIME := 3600     # 60 s on the sky dock
const WARN_TIME := 180      # 3 s of shaking before the dock breaks loose
const FALL_TIME := 720      # 12 s skydiving fight
const FALL_START_ALT := 2400  # metres shown on the altimeter when the fall starts
const NO_FLOOR := -1000000
const LAND_FROM := 5000     # height everyone drops in from when the airship deck arrives

# Skydive feel
const FALL_GRAVITY := 4
const FALL_TERMINAL := -55
const FALL_FLOOR_Y := 1500  # updraft keeps you above this
const FALL_CEIL_Y := 6500
const FALL_FLAP := 95       # Jump during the fall gives a small upward push
const FALL_SPEED := 75      # skydiving: steer with the stick up to this speed (mm/tick)...
const FALL_ACCEL := 6       # ...speeding up / slowing down by this much a tick (everyone, even fighters with no air control)

# Cargo lift and ledges
const LIFT_HIGH := 2600
const LIFT_HOLD := 240      # ticks resting at the bottom and at the top
const LIFT_TRAVEL := 120    # ticks to rise or fall
const WALL_MIN_H := 3200   # a block side counts as a wall (for wall actions) only if it's taller than this
const MANTLE_H := 900       # jump to within this of a ledge top (moving toward it) and you pull up

# Sunscorch Ruins hazards (stage_timer driven, so they roll back for free):
#  - the rolling boulder: every 15 s a great stone ball thunders down one of the two avenues
#    (z = +-BOULDER_LANE), alternating avenue and direction, after a 1.5 s rumble. Jump it (it's
#    2 m tall: jump about 3-6 m before it reaches you), or get out of the avenue: onto the altar, the broken walls or the galleries.
#  - spike tiles: two sets of three tiles take turns every 10 s: 1 s of rattling, then 1 s of spikes.
const BOULDER_EVERY := 900
const BOULDER_WARN_AT := 690
const BOULDER_ROLL_AT := 780      # rolls from here to the end of the cycle
const BOULDER_LANE := 4500
const BOULDER_R := 1000
const BOULDER_FROM := 10500       # starts this far out (off the arena) and rolls to the other side
const SPIKE_CYCLE := 600
const SPIKE_WARN_AT := 360
const SPIKE_UP_AT := 420
const SPIKE_DOWN_AT := 480
const SPIKE_HALF := 1000          # tile half size (mm)
# Sunscorch Ruins also has, like the original's tomb, a stone face in the east wall stub that breathes
# fire down the plaza's middle every FIRE_EVERY ticks (FIRE_WARN glowing eyes first), and a slot
# machine set into the west wall stub: hit it to spin the reels; three sevens pay out three items,
# a pair one, and a miss coughs up a lit bomb.
const FIRE_EVERY := 720
const FIRE_OFFSET := 330          # (so it doesn't line up with the boulder)
const FIRE_WARN := 70
const FIRE_ON := 50
const FIRE_FROM_X := 5500         # the face's mouth (the east stub's west side), breathing toward -X
const FIRE_TO_X := 1500           # the flames reach the altar
const FIRE_HALF_W := 800
const SLOT_X := -5500             # the slot machine's face (on the west stub's east side), facing +X
const SLOT_Y := 900
const SLOT_HALF_W := 700
const SLOT_SPIN := 150            # reels stop at 60, 100 and 140 ticks
const SLOT_COOL := 420

# Frostpeak Observatory: the courtyard floor is sheet ice (stone platforms aren't): you speed up
# and slow down slowly on it. Every 12 s the observatory sheds icicles: three spots get a ring
# (1.5 s), then the icicles come down (ICICLE_DMG to anyone low within ICICLE_R).
const ICE_ACCEL := 5              # mm/tick^2 toward where the stick points, on ice
const ICE_DECEL_DIV := 6          # stopping takes this many times longer on ice
const ICICLE_EVERY := 720
const ICICLE_WARN_AT := 560
const ICICLE_HIT_AT := 650        # they land here (the view drops them over the ticks before)
const ICICLE_R := 950
# The blizzard (2026-11-26; hazards on): at 90 s the weather closes in (a 5 s warning). PH_BLIZZARD keeps the
# PH_FROST layout; five icicles come down each cycle instead of three, and once a cycle a 3 s gust of wind slides
# everyone standing on the ice across it (floor_push: the plinth, the crate stacks and the walkways are out of it).
# The gusts come from the four sides in turn; nobody is hurt by one, only moved.
const BLIZZARD_WARN_AT := 5100    # PH_FROST: the warning from here (85 s) ...
const FROST_TIME := 5400          # ... to the change (90 s)
const GUST_EVERY := 720           # PH_BLIZZARD: one gust a cycle (the icicles' cycle: they land at 650, clear of it)
const GUST_WARN_AT := 120         # the wind howls from 2 s ...
const GUST_ON_AT := 210           # ... blows from 3.5 s ...
const GUST_OFF_AT := 390          # ... to 6.5 s
const GUST_PUSH := 36             # mm per tick: about 6.5 m in all, on top of whatever the fighter is doing
const GUST_DIRS := [[1, 0], [0, 1], [-1, 0], [0, -1]]
const ICICLE_SPOTS := [[-5200, -3000], [-2000, 4800], [2400, -5000], [5600, 2600], [0, -1600], [-5800, 3600], [3800, 5800], [-3200, -6000], [6200, -2400]]

# Clawtrap Arcade: the floor of a giant claw machine. A 3x3 grid of piston blocks rises and sinks
# (each on its own beat: flush, a 1 s rise, 3 s up, a 1 s fall) carrying whoever stands on them.
# Every 14 s the giant claw lowers at one end of a lane (2 s warning) and sweeps along it for 2.5 s,
# bowling over anyone on the ground in its path (stand on a raised block or jump to let it pass),
# then drops a prize capsule (a treasure chest) at the far end.
const PISTON_CYCLE := 600
const PISTON_RISE_AT := 240       # flush until here (the block's top flashes from PISTON_WARN_AT)
const PISTON_WARN_AT := 180
const PISTON_MOVE := 60           # ticks to rise / sink (h / 60 per tick: well within STEP_UP and FLOOR_SNAP)
const PISTON_UP := 180            # ticks held at the top
const CLAW_EVERY := 840
const CLAW_WARN_AT := 570         # the claw drops to the start of its lane ...
const CLAW_SWEEP_AT := 690        # ... and sweeps from here to the end of the cycle
const CLAW_SWEEP := 150
const CLAW_FROM := 10000          # it starts this far out (beyond the arena edge) and crosses to the other side
const CLAW_H := 1100              # only bowls over what's lower than this
const CLAW_HW := 1000             # half the width of its grip (across the lane)
const CLAW_R := 700               # half its length along the lane
const CLAW_LANES := [-3600, 3600, 0, -1800, 1800]
# Then, once per fight (hazards on), the machine TILTs into a new game: at 51 s the marquee flashes TILT
# and every piston cap flashes (5 s, and the claw sits this cycle out), and at 56 s (PH_TILT) the nine
# piston blocks lock into a stepped pyramid: corners 1.2 m, edges 2 m, the summit 2.8 m (King of the
# Hill), and a prize chest drops on the summit. Every block is above the claw's reach, which goes on
# sweeping the floor lanes as before.
const TILT_WARN_AT := 3060        # PH_ARCADE: the warning from here ...
const ARCADE_TIME := 3360         # ... to the change (56 s; a whole number of claw cycles, so its lanes carry on in step)
const TILT_PRIZE_AT := 150        # PH_TILT: the summit's prize chest drops (once the blocks have locked)

const LAYOUTS := {
	# Clawtrap Arcade after the TILT: the piston grid locked into a stepped pyramid. Same order as the
	# PH_ARCADE pistons; the 8th field is where each piston stood the tick before the change
	# (piston_top(ARCADE_TIME - 1 + its offset); sim_test checks it).
	PH_TILT: {
		"name": "Clawtrap Arcade", "half": 8500, "floor": true, "claw": true,
		"poles": [[-6200, 6200], [6200, -6200]],
		"plats": [
			[-4900, -2300, -4900, -2300, 1200, 1, 3, 1500],   # corner steps 1.2 m
			[-1300, 1300, -4900, -2300, 2000, 1, 3, 0],       # edge steps 2 m
			[2300, 4900, -4900, -2300, 1200, 1, 3, 0],
			[-4900, -2300, -1300, 1300, 2000, 1, 3, 0],
			[-1300, 1300, -1300, 1300, 2800, 1, 3, 2200],     # the summit 2.8 m
			[2300, 4900, -1300, 1300, 2000, 1, 3, 475],
			[-4900, -2300, 2300, 4900, 1200, 1, 3, 0],
			[-1300, 1300, 2300, 4900, 2000, 1, 3, 1500],
			[2300, 4900, 2300, 4900, 1200, 1, 3, 0],
			[-8300, -6600, -8300, -6600, 2000, 1],
			[6600, 8300, 6600, 8300, 2000, 1],
			[-6200, 6200, 6800, 8300, 2700, 0],
		],
		"hatches": [[-6800, 0], [6800, 0], [0, 6000], [0, -6000]],
		"starts": [[-6000, -6000, 512], [6000, 6000, 2560], [6000, -6000, 3584], [-6000, 6000, 1536]],
	},
	# Gearworks Foundry after the furnace bursts: the floor is molten for good. The first five platforms
	# are the PH_FOUNDRY ones unchanged; the freight lift locks at the top (from where it was the tick
	# before the change: lift_top(FOUNDRY_TIME - 1); sim_test checks it), and four gear towers rise out
	# of the vent grates. Chests pop up on the towers.
	PH_MELT: {
		"name": "Gearworks Foundry", "half": 8500, "floor": true, "flood": true, "lava": true,
		"poles": [[-3600, 0], [3600, 0]],
		"plats": [
			[-7800, -4400, 3600, 7800, 2300, 0],    # north-west catwalk
			[4400, 7800, -7800, -3600, 2300, 0],    # south-east catwalk
			[-1800, 1800, -1800, 1800, 1100, 1],    # the gear dais
			[4600, 7600, 3800, 6600, 1300, 1],      # ingot stack, north-east
			[-7600, -4600, -6600, -3800, 1300, 1],  # ingot stack, south-west
			[-1000, 1000, 5800, 7800, 2600, 1, 3, 1278],   # the freight lift, locked at the top
			[-6400, -4400, -2400, 2400, 1700, 1, 3, 0],    # gear tower, west
			[4400, 6400, -2400, 2400, 1700, 1, 3, 0],      # gear tower, east
			[-2400, 2400, 3000, 5000, 1700, 1, 3, 0],      # gear tower, north
			[-2400, 2400, -5000, -3000, 1700, 1, 3, 0],    # gear tower, south
		],
		"hatches": [[-5400, -1400], [5400, 1400], [1400, 4000], [-1400, -4000]],
		"starts": [[-2600, -3400, 512], [2600, 3400, 2560], [3400, -2600, 3584], [-3400, 2600, 1536]],
	},
	PH_ARCADE: {
		"name": "Clawtrap Arcade", "half": 8500, "floor": true, "claw": true,
		"poles": [[-6200, 6200], [6200, -6200]],     # giant joysticks
		"plats": [
			# piston blocks [x0, x1, z0, z1, height, solid, 2, cycle offset]
			[-4900, -2300, -4900, -2300, 1500, 1, 2, 0],
			[-1300, 1300, -4900, -2300, 1500, 1, 2, 200],
			[2300, 4900, -4900, -2300, 1500, 1, 2, 400],
			[-4900, -2300, -1300, 1300, 1500, 1, 2, 300],
			[-1300, 1300, -1300, 1300, 2200, 1, 2, 100],
			[2300, 4900, -1300, 1300, 1500, 1, 2, 500],
			[-4900, -2300, 2300, 4900, 1500, 1, 2, 400],
			[-1300, 1300, 2300, 4900, 1500, 1, 2, 0],
			[2300, 4900, 2300, 4900, 1500, 1, 2, 200],
			[-8300, -6600, -8300, -6600, 2000, 1],    # prize chute, south-west
			[6600, 8300, 6600, 8300, 2000, 1],        # prize chute, north-east
			[-6200, 6200, 6800, 8300, 2700, 0],       # coin-slot catwalk along the north side
		],
		"props": [
			[8, -6800, -2600, 0], [8, 6800, 2600, 0], [1, -6400, 3600, 10], [1, 6400, -3600, 30], [9, 0, -6600, 0],
		],
		"hatches": [[-6800, 0], [6800, 0], [0, 6000], [0, -6000]],
		"starts": [[-6000, -6000, 512], [6000, 6000, 2560], [6000, -6000, 3584], [-6000, 6000, 1536]],
	},
	PH_FROST: {
		"name": "Frostpeak Observatory", "half": 8500, "floor": true, "ice": true,
		"poles": [[-3600, 2600], [3600, -2600]],     # lamp posts
		"plats": [
			[-1800, 1800, 1200, 3200, 1300, 1],     # telescope plinth
			[-7800, -5200, -7800, -5200, 1500, 1],  # snowed-in crates, south-west
			[5200, 7800, 5200, 7800, 1500, 1],      # supply crates, north-east
			[-7800, -4800, 3800, 7800, 2600, 0],    # observation walkway, north-west
			[4800, 7800, -7800, -3800, 2600, 0],    # observation walkway, south-east
		],
		"icicles": true,
		"props": [
			[8, -2600, -3000, 0], [8, 3000, 1400, 0], [1, -4600, 600, 10], [1, 4400, -800, 30], [9, 0, -4400, 0],
			[22, -6800, 0, 1024], [22, 6800, 0, 3072],   # signal cannons
		],
		"hatches": [[-3600, -1400], [3600, 1400], [-1200, -5600], [1400, 5600]],
		"starts": [[-3000, -3000, 512], [3000, 3000, 2560], [3000, -3000, 3584], [-3000, 3000, 1536]],
	},
	PH_RUINS: {
		"name": "Sunscorch Ruins", "half": 8500, "floor": true,
		"poles": [[-4200, 1500], [4200, -1500]],     # broken columns
		"plats": [
			[-1500, 1500, -1500, 1500, 1200, 1],    # the sun altar
			[-7700, -5500, -1400, 1400, 1500, 1],   # west wall stub
			[5500, 7700, -1400, 1400, 1500, 1],     # east wall stub
			[-6200, 6200, 6400, 8100, 2500, 0],     # north gallery (over the avenue's edge)
			[-6200, 6200, -8100, -6400, 2500, 0],   # south gallery
		],
		"boulder": true,
		"fire_face": true,
		"slot": true,
		"spikes": [[[-3600, -2200], [3600, 2200], [0, -4500]], [[3600, -2200], [-3600, 2200], [0, 4500]]],
		"props": [
			[8, -2600, 2600, 0], [8, 2600, -2600, 0], [8, -6600, 3200, 0], [8, 6600, -3200, 0],
			[1, -3000, -1000, 20], [1, 3000, 1000, 5], [9, 6400, 2800, 0],
			[27, 0, -2900, 1024],    # a little desert tank (Sim.IK_TANK; 4th = facing): Action to climb in
		],
		"hatches": [[-2400, -2600], [2400, 2600], [-6400, -3000], [6400, 3000]],
		"starts": [[-3000, -2800, 512], [3000, 2800, 2560], [3000, -2800, 3584], [-3000, 2800, 1536]],
	},
	PH_SHIP: {
		"name": "Stormbreak Galleon", "half": 8000, "floor": true,
		"poles": [[0, 3400], [0, -3400]],            # foremast and mizzenmast (the mainmast is the hatch block)
		"plats": [
			[-7800, 7800, 5600, 7800, 1600, 1],     # forecastle
			[-7800, 7800, -7800, -5400, 1800, 1],   # quarterdeck
			[-1000, 1000, -1000, 1000, 1000, 1],    # mainmast base and cargo hatch
		],
		"waves": true,
		"props": [
			[8, -6600, 3800, 0], [8, 6800, -3800, 20], [1, -5600, -2400, 10], [1, 5800, 2600, 0], [8, 3000, 4400, 0],
			[22, -6900, -1800, 1024], [22, 6900, 1800, 3072],   # broadside guns, turned inboard
		],
		"hatches": [[-3600, 1800], [3600, -1800], [3600, 2000], [-3600, -2000]],
		"starts": [[-3200, -2600, 512], [3200, 2600, 2560], [3200, -2600, 3584], [-3200, 2600, 1536]],
	},
	PH_ISLAND: {
		"name": "Castaway Island", "half": 8500, "floor": true,
		"poles": [[-4300, -1600], [4300, 1800]],     # palm trees
		"plats": [
			[-7700, -5000, 4000, 6800, 1400, 1],    # rocks, north-west
			[4800, 7700, -6900, -4200, 1200, 1],    # rocks, south-east
			[-2200, 2200, 5800, 7900, 2200, 1],     # the wreck's broken bow, run aground
			[-7600, -4600, -6600, -5400, 2400, 0],  # a spar wedged between the rocks
		],
		"props": [
			[8, -2800, -4200, 0], [8, 3000, 3600, 30], [1, 6200, 1200, 0], [1, -6200, 1000, 20], [9, 0, -6200, 0],
			[27, -6000, -2600, 1024],   # the island's jeep-tank, left on the beach
		],
		"hatches": [[-3000, 1200], [3200, -1400], [0, 3600], [-600, -3800]],   # sandy mounds
		"starts": [[-3000, -3000, 512], [3000, 3000, 2560], [3000, -3000, 3584], [-3000, 3000, 1536]],
	},
	PH_DEPOT: {
		"name": "Rivetworks Depot", "half": 8500, "floor": true,
		"poles": [[-4800, 0], [4800, 0]],            # signal posts between the belts
		"plats": [
			[-1500, 1500, -900, 900, 1200, 1],      # loading block in the middle
			[-800, 800, -7800, 7800, 2600, 0],      # crane gantry walkway, across the yard
			[6000, 7800, 5600, 7800, 1300, 1],      # crate stack, north-east corner
			[-7800, -6000, -7800, -5600, 1300, 1],  # crate stack, south-west corner
		],
		# conveyor belts, flush with the floor: [x0, x1, z0, z1, dir x, dir z] (direction at forward speed)
		"belts": [[-7400, 7400, 2400, 4600, 1, 0], [-7400, 7400, -4600, -2400, -1, 0]],
		# where the crane drops its crates, in turn
		"drops": [[-3600, 3500], [3200, -3500], [-5600, -1200], [5600, 1300], [2000, 6200], [-2000, -6200], [2600, 3500], [-2600, -3500]],
		"props": [
			[8, -6600, 6400, 0], [8, 6900, -6200, 30], [1, -3400, -6600, 10], [1, 3600, 6600, 0],
			[9, -6400, 1200, 0],
		],
		"hatches": [[-3600, -6800], [3600, 6800], [6800, -1200], [-6800, 1200]],
		"starts": [[-3000, -1600, 512], [3000, 1600, 2560], [3000, -1600, 3584], [-3000, 1600, 1536]],
	},
	# Clocktower Square at midnight: the PH_CLOCK platforms unchanged (same order), then the four hour stones, risers
	# from flush with the cobbles (out at the dial's quarter marks, clear of the drain covers the chests come up from).
	PH_MIDNIGHT: {
		"name": "Clocktower Square", "half": 8500, "floor": true,
		"poles": [[-4300, -4300], [4300, 4300]],
		"plats": [
			[-1200, 1200, -1200, 1200, 1500, 1],
			[5000, 7700, 5000, 7700, 1300, 1],
			[-7700, -5000, -7700, -5000, 1300, 1],
			[-7800, -5400, 1800, 6600, 2500, 0],
			[5400, 7800, -6600, -1800, 2500, 0],
			[-900, 900, 4300, 6100, 1200, 1, 3, 0],     # hour stone XII (north), where the dial's hour mark was
			[4300, 6100, -900, 900, 1200, 1, 3, 0],     # III (east)
			[-900, 900, -6100, -4300, 1200, 1, 3, 0],   # VI (south)
			[-6100, -4300, -900, 900, 1200, 1, 3, 0],   # IX (west)
		],
		"hand": true,
		"hatches": [[-3200, 0], [3200, 0], [0, 3400], [0, -3400]],
		"starts": [[-3000, -3000, 512], [3000, 3000, 2560], [3000, -3000, 3584], [-3000, 3000, 1536]],
	},
	PH_CLOCK: {
		"name": "Clocktower Square", "half": 8500, "floor": true,
		"poles": [[-4300, -4300], [4300, 4300]],     # lamp posts
		"plats": [
			[-1200, 1200, -1200, 1200, 1500, 1],    # the clock tower's plinth (the hand pivots above it)
			[5000, 7700, 5000, 7700, 1300, 1],      # stone planter, north-east
			[-7700, -5000, -7700, -5000, 1300, 1],  # stone planter, south-west
			[-7800, -5400, 1800, 6600, 2500, 0],    # west balcony
			[5400, 7800, -6600, -1800, 2500, 0],    # east balcony
		],
		"hand": true,
		"props": [
			[8, -3000, -5400, 0], [8, 3200, 5600, 20], [8, 6400, 2400, 0],
			[1, 2800, -3000, 15], [1, -2600, 3200, 40], [1, -6400, -1600, 5],
			[9, 6300, -800, 0],
			[22, -6600, 4200, 1394], [22, 6600, -4200, 3442],   # ceremonial cannons on the balconies
		],
		"hatches": [[-3200, 0], [3200, 0], [0, 3400], [0, -3400]],   # drain covers
		"starts": [[-3000, -3000, 512], [3000, 3000, 2560], [3000, -3000, 3584], [-3000, 3000, 1536]],
	},
	PH_FOUNDRY: {
		"name": "Gearworks Foundry", "half": 8500, "floor": true,
		"poles": [[-3600, 0], [3600, 0]],
		"plats": [
			[-7800, -4400, 3600, 7800, 2300, 0],    # north-west catwalk
			[4400, 7800, -7800, -3600, 2300, 0],    # south-east catwalk
			[-1800, 1800, -1800, 1800, 1100, 1],    # the gear dais in the middle
			[4600, 7600, 3800, 6600, 1300, 1],      # ingot stack, north-east
			[-7600, -4600, -6600, -3800, 1300, 1],  # ingot stack, south-west
			[-1000, 1000, 5800, 7800, 0, 1, 1],     # freight lift, north wall
		],
		"vents": [[-4800, 0, 1100, 0], [4800, 0, 1100, 90], [0, 4600, 1100, 180], [0, -4600, 1100, 270]],
		"flood": true,
		"props": [
			[8, -2900, -2700, 0], [8, 2900, 2700, 0], [8, -6400, 1500, 0],
			[1, 3000, -2800, 15], [1, -3000, 2800, 40], [1, 6200, -1500, 5],
			[9, 6100, 5200, 0],
		],
		"hatches": [[-2600, -5600], [2600, 5600], [6400, 1800], [-6400, -1800]],
		"starts": [[-2600, -3400, 512], [2600, 3400, 2560], [3400, -2600, 3584], [-3400, 2600, 1536]],
	},
	PH_DOCK: {
		"name": "Skyhook Dock", "half": 9000, "floor": true,
		"poles": [[-4500, -4500], [4500, -4500], [-4500, 4500], [4500, 4500]],
		"plats": [
			[-7900, -5300, -1600, 1600, 1300, 1],   # west cargo stack
			[5600, 7800, -1100, 1100, 0, 1, 1],     # east cargo lift (moves)
			[-2800, 2800, 5800, 7600, 2600, 0],     # loading gantry along the back
		],
		# loose cargo you can pick up and throw: [Sim.IK_*, x, z, yaw]; big crates need a heavy lifter.
		# IK_CANNON (22) entries are mounted cannons; their 4th value is the starting aim (sim angle).
		"props": [
			[8, -3000, -6600, 0], [8, -2300, -7100, 30], [8, 3300, 2600, 0], [8, -6400, 4000, 0],
			[1, 2600, -6600, 15], [1, 6400, -4300, 40], [1, -1500, 3000, 5], [1, 1500, 6700, 20],
			[9, 0, -3300, 10], [9, 5400, 5600, 0],
			[22, 7000, -7000, 3584], [22, -7000, 7200, 1536],   # mounted cannons (Sim.IK_CANNON; 4th = aim)
		],
		# deck hatches treasure chests pop out of: [x, z]
		"hatches": [[-2500, -800], [2400, 900], [-600, 4300], [1800, -5200]],
	},
	PH_FALL: {
		"name": "Freefall", "half": 7000, "floor": false,
		"poles": [],
		"plats": [],
	},
	PH_DECK: {
		"name": "Airship Deck", "half": 8000, "floor": true,
		"poles": [[-3200, -5200], [3200, 5200]],
		"plats": [
			[-6500, 6500, -900, 900, 2400, 0],      # catwalk across the gas bag
			[-7600, -5000, 4200, 7000, 1200, 1],    # crate pile, back left
			[5000, 7600, -7000, -4200, 1200, 1],    # crate pile, front right
		],
		"props": [
			[8, -5500, -3600, 0], [8, 4000, -2600, 20], [8, -1500, 4300, 0],
			[1, 5800, 3000, 30], [1, -4200, 5600, 10],
			[9, -3000, 2600, 0],
			[22, 6800, 2000, 2886], [22, -6800, -2000, 838],    # the airship's deck guns
		],
		"hatches": [[-1500, -3500], [1800, 3200], [5200, -1800], [-5600, 1600]],
	},
}

static func lift_top(t: int) -> int:
	var cyc := LIFT_HOLD * 2 + LIFT_TRAVEL * 2
	t = t % cyc
	if t < LIFT_HOLD: return 0
	t -= LIFT_HOLD
	if t < LIFT_TRAVEL: return LIFT_HIGH * t / LIFT_TRAVEL
	t -= LIFT_TRAVEL
	if t < LIFT_HOLD: return LIFT_HIGH
	t -= LIFT_HOLD
	return LIFT_HIGH - LIFT_HIGH * t / LIFT_TRAVEL

static func is_lift(p: Array) -> bool:
	return p.size() > 6 and p[6] == 1

static func is_piston(p: Array) -> bool:
	return p.size() > 7 and p[6] == 2

static func is_riser(p: Array) -> bool:
	return p.size() > 7 and p[6] == 3

## A riser's top at time t into its phase: from p[7] to p[4] over RISE_TICKS, then held.
static func riser_top(t: int, p: Array) -> int:
	var k := clampi(t, 0, RISE_TICKS)
	return p[7] + (p[4] - p[7]) * k / RISE_TICKS

## A piston block's top at stage time t (h = its full height); flush (0) with hazards off.
static func piston_top(t: int, h: int) -> int:
	t = t % PISTON_CYCLE
	if t < PISTON_RISE_AT: return 0
	t -= PISTON_RISE_AT
	if t < PISTON_MOVE: return h * t / PISTON_MOVE
	t -= PISTON_MOVE
	if t < PISTON_UP: return h
	t -= PISTON_UP
	if t < PISTON_MOVE: return h - h * t / PISTON_MOVE
	return 0

## 0 flush, 1 about to rise (flashing), 2 rising / up / sinking.
static func piston_state(s: SimState, p: Array) -> int:
	if s.hazards == 0: return 0
	var t: int = (s.stage_timer + p[7]) % PISTON_CYCLE
	if t >= PISTON_WARN_AT and t < PISTON_RISE_AT: return 1
	return 2 if piston_top(t, p[4]) > 0 else 0

## Current top of a platform (lifts and pistons move; everything else is fixed).
static func top_of(s: SimState, p: Array) -> int:
	if p.size() > 6:
		if p[6] == 1: return lift_top(s.stage_timer)
		if p[6] == 2: return 0 if s.hazards == 0 else piston_top(s.stage_timer + p[7], p[4])
		if p[6] == 3: return riser_top(s.stage_timer, p)
	return p[4]

## The giant claw: 0 parked up high, 1 lowering at the start of its lane, 2 sweeping along it.
static func claw_state(s: SimState) -> int:
	if not layout(s).get("claw", false) or s.hazards == 0: return 0
	if s.stage_phase == PH_ARCADE and s.stage_timer >= ARCADE_TIME - CLAW_EVERY: return 0   # sits out the cycle before the TILT
	var t := s.stage_timer % CLAW_EVERY
	if t >= CLAW_SWEEP_AT: return 2
	if t >= CLAW_WARN_AT: return 1
	return 0

## This cycle's lane (z of its middle line) and direction along x (+1 / -1).
static func claw_lane(s: SimState) -> int:
	return CLAW_LANES[(s.stage_timer / CLAW_EVERY) % CLAW_LANES.size()]

static func claw_dir(s: SimState) -> int:
	return 1 if (s.stage_timer / CLAW_EVERY) % 2 == 0 else -1

## The claw's x at stage time t (parked at the start of the lane until the sweep).
static func claw_x_at(s: SimState, t: int) -> int:
	var dir := claw_dir(s)
	var u := clampi(t % CLAW_EVERY - CLAW_SWEEP_AT, 0, CLAW_SWEEP)
	return -dir * CLAW_FROM + dir * 2 * CLAW_FROM * u / CLAW_SWEEP

static func layout_of(phase: int) -> Dictionary:
	if phase == PH_WARN: return LAYOUTS[PH_DOCK]
	if phase == PH_BLIZZARD: return LAYOUTS[PH_FROST]
	if phase == PH_SINK: return LAYOUTS[PH_SHIP]
	return LAYOUTS[phase]

static func layout(s: SimState) -> Dictionary:
	return layout_of(s.stage_phase)

static func half(s: SimState) -> int:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	return _g_half

static func poles(s: SimState) -> Array:
	return layout(s)["poles"]

static func has_floor(s: SimState) -> bool:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	return _g_floor

# ---- Speed (rollback re-simulates many ticks per frame): the current phase's platforms as flat int arrays,
# and every platform's top at the current stage time, worked out once per tick instead of on every lookup.
# Pure caches keyed by what they're computed from (phase; phase, stage_timer, hazards), so any SimState,
# rolled back or not, reads exactly what layout() / top_of() give.
static var _g_phase := -999
static var _g_n := 0
static var _g_half := 0
static var _g_floor := true
static var _g_x0 := PackedInt32Array()
static var _g_x1 := PackedInt32Array()
static var _g_z0 := PackedInt32Array()
static var _g_z1 := PackedInt32Array()
static var _g_solid := PackedInt32Array()   # p[5]
static var _g_h := PackedInt32Array()       # p[4] (a walkway's / block's fixed top)
static var _g_moving := false               # any lift / piston / riser in this layout
static var _g_pole_x := PackedInt32Array()  # poles(s), flat
static var _g_pole_z := PackedInt32Array()
static var _fp_key := -1                    # floor_pushes cache: stage_timer, phase, hazards packed
static var _fp_val := false
static var _t_phase := -999
static var _t_timer := 0
static var _t_haz := 0
static var _t_tops := PackedInt32Array()

static func _load_geo(phase: int) -> void:
	var lay := layout_of(phase)
	var plats: Array = lay["plats"]
	var n := plats.size()
	_g_x0 = PackedInt32Array(); _g_x0.resize(n)
	_g_x1 = PackedInt32Array(); _g_x1.resize(n)
	_g_z0 = PackedInt32Array(); _g_z0.resize(n)
	_g_z1 = PackedInt32Array(); _g_z1.resize(n)
	_g_solid = PackedInt32Array(); _g_solid.resize(n)
	_g_h = PackedInt32Array(); _g_h.resize(n)
	_g_moving = false
	for k in n:
		var p: Array = plats[k]
		_g_x0[k] = p[0]; _g_x1[k] = p[1]; _g_z0[k] = p[2]; _g_z1[k] = p[3]
		_g_h[k] = p[4]; _g_solid[k] = p[5]
		if p.size() > 6 and (p[6] == 1 or p[6] == 2 or p[6] == 3): _g_moving = true
	var pl: Array = lay["poles"]
	_g_pole_x = PackedInt32Array(); _g_pole_x.resize(pl.size())
	_g_pole_z = PackedInt32Array(); _g_pole_z.resize(pl.size())
	for k in pl.size():
		_g_pole_x[k] = pl[k][0]
		_g_pole_z[k] = pl[k][1]
	_g_n = n
	_g_half = lay["half"]
	_g_floor = lay["floor"]
	_g_phase = phase
	_t_phase = -999

## poles(s) as flat [x...], [z...] arrays (shared: read them, never write them).
static func pole_xs(s: SimState) -> PackedInt32Array:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	return _g_pole_x

static func pole_zs(s: SimState) -> PackedInt32Array:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	return _g_pole_z

## Every platform's top_of() right now, in layout order (shared: read it, never write it).
static func tops(s: SimState) -> PackedInt32Array:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	if s.stage_phase == _t_phase and (not _g_moving or (s.stage_timer == _t_timer and s.hazards == _t_haz)): return _t_tops
	var plats: Array = layout_of(s.stage_phase)["plats"]
	var t := PackedInt32Array()
	t.resize(_g_n)
	for k in _g_n: t[k] = top_of(s, plats[k])
	_t_tops = t
	_t_phase = s.stage_phase
	_t_timer = s.stage_timer
	_t_haz = s.hazards
	return t

## Highest surface at (x, z) whose top is at or below `from_y` (where the body was last tick),
## i.e. the surface something falling from `from_y` would land on. `skip_top` ignores one
## walkway height (drop-through). Returns NO_FLOOR when there's nothing below.
static func surface_below(s: SimState, x: int, z: int, from_y: int, skip_top: int = -1) -> int:
	var tp := tops(s)
	var best := 0 if _g_floor else NO_FLOOR
	var x0 := _g_x0
	var x1 := _g_x1
	var z0 := _g_z0
	var z1 := _g_z1
	var sol := _g_solid
	for k in _g_n:
		var top := tp[k]
		if top > from_y or top <= best: continue
		if sol[k] == 0 and top == skip_top: continue
		if x >= x0[k] and x <= x1[k] and z >= z0[k] and z <= z1[k]:
			best = top
	return best

## Would push_out_of_solids move a body of radius r at (x, y, z)? (Only if some block holds it; the usual answer is
## no, and this way the caller skips the call and its result array.)
static func inside_solid(s: SimState, x: int, y: int, z: int, r: int) -> bool:
	var tp := tops(s)
	var sol := _g_solid
	for k in _g_n:
		if sol[k] == 0 or y >= tp[k] - 40: continue
		if x <= _g_x0[k] - r or x >= _g_x1[k] + r or z <= _g_z0[k] - r or z >= _g_z1[k] + r: continue
		return true
	return false

## Push a body of radius r out of any solid block it is inside (below the block's top).
## Returns [x, z] after resolution. With lim > 0, a way out that would leave |x| or |z| above lim
## (a block in a corner of the arena, against its edge) isn't taken.
static func push_out_of_solids(s: SimState, x: int, y: int, z: int, r: int, lim: int = 0) -> Array:
	var tp := tops(s)
	var sol := _g_solid
	for k in _g_n:
		if sol[k] == 0 or y >= tp[k] - 40: continue
		var x0: int = _g_x0[k] - r
		var x1: int = _g_x1[k] + r
		var z0: int = _g_z0[k] - r
		var z1: int = _g_z1[k] + r
		if x <= x0 or x >= x1 or z <= z0 or z >= z1: continue
		# shortest way out
		var far := 1 << 30
		var dl: int = x - x0 if lim <= 0 or x0 >= -lim else far
		var dr: int = x1 - x if lim <= 0 or x1 <= lim else far
		var dn: int = z - z0 if lim <= 0 or z0 >= -lim else far
		var df: int = z1 - z if lim <= 0 or z1 <= lim else far
		var m := mini(mini(dl, dr), mini(dn, df))
		if m == dl: x = x0
		elif m == dr: x = x1
		elif m == dn: z = z0
		else: z = z1
	return [x, z]

## Index (in layout(s)["plats"]) of the solid block whose inside holds the point (x, y, z): below
## its top and within its footprint grown by r. -1 when the point is in the open.
static func solid_at(s: SimState, x: int, y: int, z: int, r: int = 0) -> int:
	var tp := tops(s)
	var sol := _g_solid
	for k in _g_n:
		if sol[k] == 0 or y >= tp[k]: continue
		if x > _g_x0[k] - r and x < _g_x1[k] + r and z > _g_z0[k] - r and z < _g_z1[k] + r: return k
	return -1

## Something moving from (px, pz) to (x, z) ran into the side of solid block k: the point on the face
## it came in through, r out from it. Returns [x, z]. (Falls back to the shortest way out.)
static func block_face(s: SimState, k: int, px: int, pz: int, x: int, y: int, z: int, r: int) -> Array:
	var p: Array = layout(s)["plats"][k]
	var x0: int = p[0] - r
	var x1: int = p[1] + r
	var z0: int = p[2] - r
	var z1: int = p[3] + r
	var out_x := px <= x0 or px >= x1
	var out_z := pz <= z0 or pz >= z1
	if out_x and out_z:
		# came in over a corner: whichever side it crossed last (the deeper fraction of its move)
		var fx: int = ((x - x0) if px <= x0 else (x1 - x)) * 1024 / maxi(absi(x - px), 1)
		var fz: int = ((z - z0) if pz <= z0 else (z1 - z)) * 1024 / maxi(absi(z - pz), 1)
		if fx <= fz: out_z = false
		else: out_x = false
	if out_x: return [x0 if px <= x0 else x1, z]
	if out_z: return [x, z0 if pz <= z0 else z1]
	return push_out_of_solids(s, x, y, z, r)

## Wall touching a body of radius r at (x, y, z): the arena edge or the side of a solid block it
## stands below the top of. Returns the outward normal as [nx, nz] (0 / +-1 each), or [] for none.
static func wall_normal(s: SimState, x: int, y: int, z: int, r: int, slack: int = 80) -> Array:
	var tp := tops(s)
	var lim := _g_half - r
	if _g_floor:
		if x >= lim - slack: return [-1, 0]
		if x <= -lim + slack: return [1, 0]
		if z >= lim - slack: return [0, -1]
		if z <= -lim + slack: return [0, 1]
	var sol := _g_solid
	for k in _g_n:
		# low stacks you can jump on top of are not walls (only blocks taller than a jump)
		if sol[k] == 0 or tp[k] - y < WALL_MIN_H: continue
		var x0 := _g_x0[k] - r
		var x1 := _g_x1[k] + r
		var inx: bool = z > _g_z0[k] - r and z < _g_z1[k] + r
		var inz: bool = x > x0 and x < x1
		if inx and absi(x - x0) <= slack: return [-1, 0]
		if inx and absi(x - x1) <= slack: return [1, 0]
		if inz and absi(z - (_g_z0[k] - r)) <= slack: return [0, -1]
		if inz and absi(z - (_g_z1[k] + r)) <= slack: return [0, 1]
	return []

## Ledge grab: a body in the air just below a platform's top, touching its edge from outside and
## moving toward it, pulls itself up. Returns [top, x, z] to stand at, or [] for no grab.
static func ledge_grab(s: SimState, x: int, y: int, z: int, vx: int, vz: int, r: int) -> Array:
	var tp := tops(s)
	for k in _g_n:
		var top := tp[k]
		if top <= y or top - y > MANTLE_H: continue
		var cx := clampi(x, _g_x0[k], _g_x1[k])
		var cz := clampi(z, _g_z0[k], _g_z1[k])
		var dx := x - cx
		var dz := z - cz
		var d2 := dx * dx + dz * dz
		if d2 == 0 or d2 >= r * r: continue          # inside (under a walkway) or not touching
		if dx * vx + dz * vz >= 0: continue           # not moving toward it
		return [top, cx, cz]
	return []

## Steam vent i of the current layout: 0 idle, 1 warning (rumbling), 2 erupting.
static func vent_state(s: SimState, i: int) -> int:
	var vents: Array = layout(s).get("vents", [])
	if i >= vents.size() or s.hazards == 0: return 0
	var t: int = (s.stage_timer + vents[i][3]) % VENT_CYCLE
	if t >= VENT_CYCLE - VENT_WARN - VENT_ON and t < VENT_CYCLE - VENT_ON: return 1
	if t >= VENT_CYCLE - VENT_ON: return 2
	return 0

## Molten flood on the foundry floor: 0 none, 1 warning, 2 flooded. (The burst before the change and
## the first moments after it count as a warning; after that the melt is there for good.)
static func flood_state(s: SimState) -> int:
	if not layout(s).get("flood", false) or s.hazards == 0: return 0
	if s.stage_phase == PH_MELT: return 2 if s.stage_timer >= MELT_FLOOD_AT else 1
	if s.stage_timer >= MELT_WARN_AT: return 1
	var t := s.stage_timer % FLOOD_CYCLE
	if t >= FLOOD_AT and t < FLOOD_END: return 2
	if t >= FLOOD_WARN_AT and t < FLOOD_AT: return 1
	return 0

## Foundry after the burst: is the floor molten for good right now?
static func lava_on(s: SimState) -> bool:
	return s.stage_phase == PH_MELT and s.stage_timer >= MELT_FLOOD_AT and s.hazards == 1

## Seconds-to-go countdown of a stage's coming shape change (0: none coming). For the HUD and the views.
static func shift_warning(s: SimState) -> int:
	if s.hazards == 0 or s.round_over > 0: return 0
	if s.stage_phase == PH_FOUNDRY and s.stage_timer >= MELT_WARN_AT: return (FOUNDRY_TIME - s.stage_timer + 59) / 60
	if s.stage_phase == PH_ARCADE and s.stage_timer >= TILT_WARN_AT: return (ARCADE_TIME - s.stage_timer + 59) / 60
	if s.stage_phase == PH_CLOCK and s.stage_timer >= MIDNIGHT_WARN_AT: return (CLOCK_TIME - s.stage_timer + 59) / 60
	if s.stage_phase == PH_FROST and s.stage_timer >= BLIZZARD_WARN_AT: return (FROST_TIME - s.stage_timer + 59) / 60
	return 0

## Where a platform in the current layout is nearest to (x, z): [platform index, distance in mm] (-1 if none).
## Only blocks / walkways at least 900 high count (the ones that keep you out of the melt).
static func nearest_platform(s: SimState, x: int, z: int) -> Array:
	var best := -1
	var bd := 1 << 40
	var ps: Array = layout(s)["plats"]
	for i in ps.size():
		var p: Array = ps[i]
		if top_of(s, p) < 900: continue
		var dx: int = x - clampi(x, p[0], p[1])
		var dz: int = z - clampi(z, p[2], p[3])
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d; best = i
	return [best, FX.isqrt(bd) if best >= 0 else 0]

## A spot on one of the platforms for something that would otherwise come down in the melt
## (picked from (x, z), so it's deterministic). Elsewhere: (x, z) unchanged.
static func safe_spot(s: SimState, x: int, z: int) -> Array:
	if not layout(s).get("lava", false): return [x, z]
	var ps: Array = layout(s)["plats"]
	var p: Array = ps[absi(x / 7 + z / 3) % ps.size()]
	var hx: int = maxi((p[1] - p[0]) / 2 - 450, 1)
	var hz: int = maxi((p[3] - p[2]) / 2 - 450, 1)
	return [(p[0] + p[1]) / 2 + x % hx, (p[2] + p[3]) / 2 + z % hz]

## The clock's minute hand: 0 resting (raised), 1 bells tolling (lowering), 2 sweeping.
static func hand_state(s: SimState) -> int:
	if not layout(s).get("hand", false) or s.hazards == 0: return 0
	var ht := hand_times(s)
	var t: int = s.stage_timer % ht[0]
	if t >= ht[2]: return 2
	if t >= ht[1]: return 1
	return 0

## The hand's timetable in the current phase: [cycle, bells from, sweep from] in ticks (midnight: every 30 s).
static func hand_times(s: SimState) -> Array[int]:
	if s.stage_phase == PH_MIDNIGHT: return [MID_CYCLE, MID_WARN_AT, MID_SWEEP_AT]
	return [CLOCK_CYCLE, CLOCK_WARN_AT, CLOCK_SWEEP_AT]

## Angle (0..4095, same convention as fighter facing) of the sweeping hand right now.
static func hand_angle(s: SimState) -> int:
	var ht := hand_times(s)
	var t: int = s.stage_timer % ht[0]
	if t < ht[2]: return 0
	return (t - ht[2]) * 4096 / CLOCK_SWEEP

## Stormbreak Galleon waves: 0 calm, 1 a wave building at the rail, 2 sweeping the deck.
static func wave_state(s: SimState) -> int:
	if s.stage_phase != PH_SHIP or s.hazards == 0: return 0
	var t := s.stage_timer % WAVE_EVERY
	if t >= WAVE_EVERY - WAVE_ON: return 2
	if t >= WAVE_EVERY - WAVE_ON - WAVE_WARN: return 1
	return 0

## Which way the current / next wave sweeps the deck: +1 toward +X, -1 toward -X.
static func wave_dir(s: SimState) -> int:
	return 1 if (s.stage_timer / WAVE_EVERY) % 2 == 0 else -1

## Can floor_push give anything but [0, 0] right now? (Saves the call, and its arrays, on most stages and ticks.)
static func floor_pushes(s: SimState) -> bool:
	var key := (s.stage_timer * 64 + s.stage_phase) * 2 + s.hazards
	if key != _fp_key:
		_fp_val = wave_state(s) == 2 or belt_speed(s) != 0 or gust_state(s) == 2   # (waves, belts, the blizzard's gusts)
		_fp_key = key
	return _fp_val

## Everything that moves a body standing on the floor: conveyor belts and breaking waves. [dx, dz]
static func floor_push(s: SimState, x: int, z: int) -> Array:
	if gust_state(s) == 2:
		var gd: Array = gust_dir(s)
		return [gd[0] * GUST_PUSH, gd[1] * GUST_PUSH]
	if wave_state(s) == 2:
		if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
		for k in _g_n:   # the raised decks stay dry
			if _g_solid[k] == 1 and x >= _g_x0[k] and x <= _g_x1[k] and z >= _g_z0[k] and z <= _g_z1[k]: return [0, 0]
		return [wave_dir(s) * WAVE_PUSH, 0]
	return belt_push(s, x, z)

## Conveyor belt speed right now (mm/tick, signed: + runs the belts their listed way).
static func belt_speed(s: SimState) -> int:
	if not layout(s).has("belts") or s.hazards == 0: return 0
	var t := s.stage_timer % (BELT_CYCLE * 2)
	var dir := 1 if t < BELT_CYCLE else -1
	var u := t % BELT_CYCLE
	var mag := BELT_SPEED
	if u < BELT_RAMP: mag = BELT_SPEED * u / BELT_RAMP
	elif u > BELT_CYCLE - BELT_RAMP: mag = BELT_SPEED * (BELT_CYCLE - u) / BELT_RAMP
	return dir * mag

## True for the second before the belts start slowing to reverse (klaxon, HUD warning).
static func belts_about_to_turn(s: SimState) -> bool:
	var u := s.stage_timer % BELT_CYCLE
	return s.hazards == 1 and layout(s).has("belts") and u >= BELT_CYCLE - BELT_RAMP - 60 and u < BELT_CYCLE - BELT_RAMP

## How far a body on the floor at (x, z) is carried this tick: [dx, dz] (or [0, 0] off the belts).
static func belt_push(s: SimState, x: int, z: int) -> Array:
	var v := belt_speed(s)
	if v == 0: return [0, 0]
	for b in layout(s)["belts"]:
		if x >= b[0] and x <= b[1] and z >= b[2] and z <= b[3]:
			return [b[4] * v, b[5] * v]
	return [0, 0]

## The crane: 0 idle, 1 hook over the next spot (ring showing), 2 crate falling.
static func crane_state(s: SimState) -> int:
	if not layout(s).has("drops") or s.hazards == 0: return 0
	var t := s.stage_timer % CRANE_EVERY
	if t >= CRANE_DROP_AT and t < CRANE_FALL_END: return 2
	if t >= CRANE_WARN_AT and t < CRANE_DROP_AT: return 1
	return 0

## Where the crane's next (or current) crate comes down: [x, z].
static func crane_spot(s: SimState) -> Array:
	var drops: Array = layout(s).get("drops", [[0, 0]])
	return drops[(s.stage_timer / CRANE_EVERY) % drops.size()]

## Metres left on the altimeter during the fall (for the HUD).
static func altitude(s: SimState) -> int:
	if s.stage_phase != PH_FALL: return 0
	return maxi(0, FALL_START_ALT - FALL_START_ALT * s.stage_timer / FALL_TIME)

## The fire-breathing face: 0 quiet, 1 eyes glowing (about to breathe), 2 breathing fire.
static func fire_state(s: SimState) -> int:
	if not layout(s).get("fire_face", false) or s.hazards == 0: return 0
	var t := (s.stage_timer + FIRE_OFFSET) % FIRE_EVERY
	if t >= FIRE_EVERY - FIRE_ON: return 2
	if t >= FIRE_EVERY - FIRE_ON - FIRE_WARN: return 1
	return 0

## The rolling boulder: 0 none, 1 rumbling (it's coming), 2 rolling.
static func boulder_state(s: SimState) -> int:
	if not layout(s).get("boulder", false) or s.hazards == 0: return 0
	var t := s.stage_timer % BOULDER_EVERY
	if t >= BOULDER_ROLL_AT: return 2
	if t >= BOULDER_WARN_AT: return 1
	return 0

## This (or the coming) boulder's avenue and direction: [lane z, dir +1/-1 along X].
static func boulder_lane(s: SimState) -> Array:
	var k := s.stage_timer / BOULDER_EVERY
	return [BOULDER_LANE if k % 2 == 0 else -BOULDER_LANE, 1 if (k / 2) % 2 == 0 else -1]

## Where the rolling boulder's centre is along X now (only meaningful while rolling).
static func boulder_x(s: SimState) -> int:
	var t := s.stage_timer % BOULDER_EVERY
	var k := clampi(t - BOULDER_ROLL_AT, 0, BOULDER_EVERY - BOULDER_ROLL_AT)
	var dir: int = boulder_lane(s)[1]
	return dir * (-BOULDER_FROM + 2 * BOULDER_FROM * k / (BOULDER_EVERY - BOULDER_ROLL_AT))

## Spike tiles: 0 down, 1 rattling, 2 up. Which set is active: spike_set().
static func spike_state(s: SimState) -> int:
	if not layout(s).has("spikes") or s.hazards == 0: return 0
	var t := s.stage_timer % SPIKE_CYCLE
	if t >= SPIKE_UP_AT and t < SPIKE_DOWN_AT: return 2
	if t >= SPIKE_WARN_AT and t < SPIKE_UP_AT: return 1
	return 0

static func spike_set(s: SimState) -> int:
	return (s.stage_timer / SPIKE_CYCLE) % 2

## Is (x, z) on one of the active spike tiles?
static func on_spikes(s: SimState, x: int, z: int) -> bool:
	for c in layout(s)["spikes"][spike_set(s)]:
		if absi(x - c[0]) <= SPIKE_HALF and absi(z - c[1]) <= SPIKE_HALF: return true
	return false

## Is (x, y, z) on the stage's sheet ice? (the floor only: platforms are stone or timber)
static func on_ice(s: SimState, y: int) -> bool:
	return layout(s).get("ice", false) and y <= 0

## The blizzard's gusts: 0 calm, 1 the wind howling (about to blow), 2 blowing.
static func gust_state(s: SimState) -> int:
	if s.stage_phase != PH_BLIZZARD or s.hazards == 0: return 0
	var t := s.stage_timer % GUST_EVERY
	if t >= GUST_ON_AT and t < GUST_OFF_AT: return 2
	if t >= GUST_WARN_AT and t < GUST_ON_AT: return 1
	return 0

## Which way this cycle's gust blows: [dx, dz], one of the four sides in turn.
static func gust_dir(s: SimState) -> Array:
	return GUST_DIRS[(s.stage_timer / GUST_EVERY) % GUST_DIRS.size()]

## Icicles: 0 none, 1 rings showing, 2 falling / just landed (until ICICLE_HIT_AT + 30).
static func icicle_state(s: SimState) -> int:
	if not layout(s).get("icicles", false) or s.hazards == 0: return 0
	var t := s.stage_timer % ICICLE_EVERY
	if t >= ICICLE_WARN_AT and t < ICICLE_HIT_AT - 24: return 1
	if t >= ICICLE_HIT_AT - 24 and t < ICICLE_HIT_AT + 30: return 2
	return 0

## The three spots this cycle's icicles come down on.
static func icicle_spots(s: SimState) -> Array:
	var k := s.stage_timer / ICICLE_EVERY
	var n := ICICLE_SPOTS.size()
	var a := (k * 4) % n
	if s.stage_phase == PH_BLIZZARD:   # five in the blizzard
		return [ICICLE_SPOTS[a], ICICLE_SPOTS[(a + 3) % n], ICICLE_SPOTS[(a + 6) % n], ICICLE_SPOTS[(a + 1) % n], ICICLE_SPOTS[(a + 5) % n]]
	return [ICICLE_SPOTS[a], ICICLE_SPOTS[(a + 3) % n], ICICLE_SPOTS[(a + 6) % n]]
