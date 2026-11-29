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
## An optional 7th field 4 marks a fallen chandelier (Hollowmoor Manor): a block that is only there (top p[4]) while
## chandelier p[7] lies on the floor (chand_top); the rest of the time its top is NO_FLOOR (nothing at all).
## An optional 7th field 5 marks a clam (Tidewater Aquarium): a solid block worked by clam object p[7] (D.OBJ_CLAM):
## shut, its top is p[4] (high ground); open, only its lower shell's lip (CLAM_LIP) is left, a step up into its mouth
## (clam_top, from the clock).
##
## Interactive objects (optional "objs" list in a phase's layout; state in SimState.objs, D.O_* fields, one record per
## entry in the same order; set up each round and whenever the phase changes to a layout with a different list, and
## stepped by Sim._update_objs). Each entry is a Dictionary with "kind" (D.OBJ_*) and an optional "name" (Stage.obj_index):
##   SWITCH {"kind": D.OBJ_SWITCH, "pos": [x, y, z], "r": 400, "h": 1200, "cd": 30, "on": 0}
##          a lever / button: a cylinder of radius r and height h standing at pos. Any attack hitbox touching it
##          flips O_STATE (once per swing; then not again for cd ticks). Read it with Sim.switch_on / Sim.obj_last.
##          Opt-in "blast": 1 lets a blast (Sim.blast_objs) within 1.9 m of it flip it too (Castaway Island's X).
##          Opt-in "pos2": [x, y, z]: while it's on (O_STATE 1) it stands there instead (Rivetworks Depot's cart: hit
##          where it's parked, at either end of its track).
##   BRIDGE {"kind": D.OBJ_BRIDGE, "plat": k, "hp": 3, "rebuild": 600, "above": 900, "below": 400, "big": 2, "blast": 0}
##          platform k of "plats" is breakable: attack hits touching its box (from `below` under its top to `above` over
##          it) take a hit each (a heavy blow, 100 damage or more, takes `big`), and a blast (bomb, rocket, Sim._explode;
##          or a hazard calling Sim.blast_objs) within 1.9 m takes `blast` (0: blasts pass it by; 99 snaps it) (Sim.hurt_obj
##          for anything else); at 0 it is
##          broken: no surface, block, ceiling or ledge (tops() reports NO_FLOOR for it) until it is rebuilt `rebuild`
##          ticks later. Whoever, and whatever, stood on it falls.
##   PAD    {"kind": D.OBJ_PAD, "box": [x0, x1, z0, z1], "y": 0, "vy": 300, "vx": 0, "vz": 0, "cd": 60,
##           "cycle": 0, "from": 0, "to": 0, "offset": 0, "hazard": false}
##          a launch pad / trampoline / steam valve on the surface at height y: a fighter standing on it is thrown up
##          at vy (and pushed vx / vz); then cd ticks of rest. With cycle > 0 it only works while
##          (stage_timer + offset) % cycle is in [from, to) (a vent); "hazard": true turns it off with hazards off.
##   ZIP    {"kind": D.OBJ_ZIP, "a": [x, y, z], "b": [x, y, z], "speed": 60, "reach": 500}
##          a zip line between two points (the cable's height): Action in the air with your hands within reach of
##          it grabs on (S_ZIP) and you slide toward the lower end at speed mm/tick; Jump hops off, Down or Drop
##          lets go, Attack lets go into a flying kick, a hit knocks you off, and you drop off at the end.
##   DOOR   {"kind": D.OBJ_DOOR, "plat": k, "switch": i, "warn": 60, "open": 360, "lock": 120}
##          platform k (a solid block) is a trapdoor worked by switch i: when the switch is thrown on, the door warns
##          (O_STATE 2) for `warn` ticks, then opens (O_STATE 1): platform k is gone (NO_FLOOR, like a broken bridge)
##          for `open` ticks; then it shuts (O_STATE 0), lifting anyone and anything caught below its top in its box up
##          onto it, and puts its switch back off, held there for `lock` ticks. While the door is busy its switch can't
##          be thrown. Read it with Sim.obj_state (Stage.plat_broken(k) while open).
##   CRANE  {"kind": D.OBJ_CRANE, "switch": i, "park": [x, z], "speed": 40, "control": 480}
##          a crane's electromagnet worked by switch i (its control booth): whoever last threw the switch is its
##          operator for `control` ticks (Sim.crane_operator). The magnet (x, z in O_HP / O_A, its mode in O_STATE)
##          glides at `speed` mm/tick toward the operator's nearest foe (O_OWNER), switches on over them (a warning
##          glow, Stage.MAG_CHARGE ticks), grabs everyone under it but the operator's side (fighter state S_MAGNET, F_POLE
##          its index; loose items and stones stick to it too), lifts and carries them a little way and drops them for
##          damage and a knockdown (credited to the operator); then it rests and hunts again. Nobody at the controls:
##          it glides back to "park" and waits. Its height is Stage.crane_y (from mode and timer). Sim._crane_tick.
##   TANK   {"kind": D.OBJ_TANK, "plat": k, "hp": 6, "big": 2, "blast": 99, "refill": 900, "above": 300, "below": 2800,
##           "wave": 2400, "dmg": 45}
##          platform k (a solid block) is a tank full of water that cracks: hits take `hp` down like a bridge's (a heavy
##          blow `big`, a blast `blast`); at 0 it bursts (O_STATE 1): a wave of water shoves everyone whose middle is
##          within `wave` of its sides (and not above its top) away from it for `dmg` and a knockdown (credited to
##          whoever burst it; they and their side are behind the crack: spared). The block stays (empty glass); `refill`
##          ticks later it is whole again. Sim._tank_tick.
##   CLAM   {"kind": D.OBJ_CLAM, "plat": k, "face": 2480, "offset": 0}
##          platform k (7th field 5, 8th the clam's own index) is a giant clam on the clock (Stage.CL_* / CLAM_*, from
##          (stage_timer + offset) % CLAM_EVERY; hazards off: shut for good): it opens (its block sinks to the lip),
##          spits out an item toward `face` (an angle, the way its mouth looks), shudders (the warning) and snaps shut:
##          whoever stands in its mouth is caught (S_MAGNET, F_POLE its index) for CLAM_HOLD ticks, then spat out
##          toward `face` for CLAM_DMG and a knockdown. Sim._clam_tick.
##   BUMPER {"kind": D.OBJ_BUMPER, "pos": [x, z]}   (2026-11-28, Clawtrap Arcade; the bodies are Stage.BUMPERS)
##          a round pinball bumper, BUMPER_R across and BUMPER_H tall, solid: whoever touches it (not up over it) is
##          bounced straight away from it (small damage with hazards on, a stagger; in the air or flying: knocked away
##          without it), then not again by it for BUMP_CD ticks; flying loose things ricochet off it, lying ones are
##          pushed clear. Sim._bumper_tick.
## A vehicle kind would be a new OBJ_* with its own entry keys, its own case in Sim._place_objs /
## Sim._update_objs (and a rider state like S_ZIP / S_MAGNET if fighters ride it).
class_name Stage

enum { PH_DOCK, PH_WARN, PH_FALL, PH_DECK, PH_FOUNDRY, PH_CLOCK, PH_DEPOT, PH_SHIP, PH_SINK, PH_ISLAND, PH_RUINS, PH_FROST, PH_ARCADE, PH_MELT, PH_TILT, PH_MIDNIGHT, PH_BLIZZARD, PH_LAB, PH_RAIL, PH_MANOR, PH_CANOPY, PH_SCRAP, PH_AQUA }

## Stages: [name, first phase]. The phase id picks the layout, so every stage's phases are unique.
const STAGES := [["Skyhook Dock", PH_DOCK], ["Gearworks Foundry", PH_FOUNDRY], ["Clocktower Square", PH_CLOCK], ["Rivetworks Depot", PH_DEPOT], ["Stormbreak Galleon", PH_SHIP], ["Sunscorch Ruins", PH_RUINS], ["Frostpeak Observatory", PH_FROST], ["Clawtrap Arcade", PH_ARCADE], ["Rail Runner", PH_RAIL], ["Hollowmoor Manor", PH_MANOR], ["Canopy Village", PH_CANOPY], ["Scrapjaw Yard", PH_SCRAP], ["Tidewater Aquarium", PH_AQUA]]
const RAIL_STAGE := 8   # (Rail Runner's index in STAGES)
const MANOR_STAGE := 9  # (Hollowmoor Manor's)
const CANOPY_STAGE := 10   # (Canopy Village's)
const SCRAP_STAGE := 11    # (Scrapjaw Yard's)
const AQUA_STAGE := 12     # (Tidewater Aquarium's)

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
# The molten ladle (2026-11-28): a ladle of molten iron hangs on chains over the +X end of a channel across the floor
# south of the gear dais (LADLE_STRIP). Pull its chain lever (a hit) and it tips: LADLE_WARN of warning (it tilts, glowing
# drips, the channel marked), then it pours for LADLE_POUR, the stream running the channel's length in LADLE_FLOW:
# whoever stands in it is burned and bounced out over its side, credited to whoever pulled the lever (never them or their
# side). Only in PH_FOUNDRY, and never while the molten flood (or the furnace's burst) is coming: the lever is held then
# (Stage.ladle_locked: a pull can't pour into a flood's warning). From the frame and the lever's record: rolls back free.
const FOUNDRY_LADLE := 0          # objs: the ladle's chain lever (OBJ_SWITCH "ladle")
const LADLE_WARN := 60            # from the pull: it tips (1 s) ...
const LADLE_POUR := 90            # ... then pours (1.5 s) ...
const LADLE_RIGHT := 60           # ... (view) and swings back upright
const LADLE_FLOW := 15            # the stream's front runs the channel's length in this long
const LADLE_STRIP := [-3200, 3200, -3400, -2200]   # the channel: x0, x1, z0, z1 (it pours in at the +X end); south of the
												  #   dais, in the camera's view (north of it the dais hid it)
const LADLE_H := 600              # it burns whoever's feet are lower than this
const LADLE_DRAIN := 60           # (the flood drains away this long after FLOOD_END: held till then too)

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
# The bell (2026-11-28): a great bell in a timber frame stands in the square south-east of the plinth, by the east balcony (its frame a solid
# block, CLOCK_BELL_PLAT; its beam is high ground). Hit it and it swings back for BELL_WIND, then rings: a shockwave runs
# out to BELL_R over BELL_WAVE, knocking down whoever is on the cobbles as it passes (jump it), and as it rings, whoever
# stands on high ground within BELL_SHAKE_R (the plinth, a planter, an hour stone, the frame's beam) is shaken off;
# never the ringer or their side. It won't ring while the clock strikes (the hand's bells and sweep, the stroke of
# twelve and the hour stones rising): Stage.bell_locked holds it. Same object in PH_CLOCK and PH_MIDNIGHT (CLOCK_OBJS).
const CLOCK_BELL := 0             # objs: the bell (OBJ_SWITCH "bell")
const CLOCK_BELL_PLAT := 5        # plats: its frame (in PH_MIDNIGHT too, before the hour stones)
const BELL_AT := [2800, -4600]    # its middle
const BELL_WIND := 40             # from the hit: it swings back (the wind-up) ...
const BELL_WAVE := 18             # ... then rings, the shockwave running out to BELL_R in this long ...
const BELL_HUM := 90              # ... (view) and it hums on
const BELL_R := 4000
const BELL_LOW := 500             # on the ground: feet lower than this (in the air over it: missed)
const BELL_SHAKE_R := 4500        # standing on anything higher (grounded) this close as it rings: shaken off
const CLOCK_OBJS := [
	{"kind": D.OBJ_SWITCH, "name": "bell", "pos": [2800, 0, -4600], "r": 1100, "h": 2700, "cd": 720, "on": 0},
]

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
# The cargo cart (2026-11-28): a rail track runs along the depot's north side, beside the north belt (TRACK), the cart
# parked at one end of it (a solid block, its bed high ground: CART_PLAT_W / CART_PLAT_E, only the one where it stands is
# there: broken_mask). Hit it and after CART_WARN (horn, flashing lights) it rolls to the other end in CART_ROLL, ramming
# whoever is low on the track (knocked down along it), credited to whoever sent it, never them or their side; it parks
# there till it's hit again, then goes back (its switch's O_STATE: 1 sent east / parked east, 0 west). From the frame and
# the switch's record: rolls back for free.
const DEPOT_CART := 0             # objs: the cart (OBJ_SWITCH "cart": "pos" parked west, "pos2" parked east)
const CART_PLAT_W := 4            # plats: the cart parked at the west end ...
const CART_PLAT_E := 5            # ... and at the east end
const TRACK := [-7400, 5600, 4800, 6300]   # x0, x1, z0, z1: its rails
const CART_Z := 5550              # the track's middle line
const CART_HL := 1450             # half the cart's length ...
const CART_HW := 750              # ... and width
const CART_TOP := 1300           # its bed (crates): high ground while it's parked; it rams whoever's feet are lower
const CART_WEST := -5950          # its middle parked at each end
const CART_EAST := 4150
const CART_WARN := 60             # from the hit: horn and flashing lights (1 s) ...
const CART_ROLL := 48             # ... then it rolls end to end (10.1 m in 0.8 s)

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
# The helm (2026-11-28): hit the ship's wheel on the quarterdeck and it's thrown hard over (the other way each time:
# its switch's O_STATE 1 heels toward +X, 0 toward -X). After a creak the ship heels: everyone standing anywhere on
# board (and loose things on the deck) is shoved toward the low rail, and the mizzen's boom swings across the stern at
# roof height, knocking down whoever is up on the cabin roof or in the air there (deck level passes under it, like
# Rail Runner's low bridge). Only in PH_SHIP; a heel never shoves while a wave does (it waits for the wave to pass).
# Everything from stage_timer, the frame and the helm's record: rolls back for free.
const SHIP_HELM := 0              # objs: the helm (OBJ_SWITCH "helm")
const SHIP_CABIN_PLAT := 3        # plat: the captain's cabin (its roof: CABIN_Y)
const CABIN_Y := 3400
const HELM_CREAK := 60            # from the throw: the wheel spins and the timbers groan (1 s) ...
const HEEL_ON := 60               # ... then she heels this long ...
const HEEL_PUSH := 48             # ... shoving everyone standing toward the low rail, mm per tick (2.9 m in all: walking is
								  #     40, running 77-90, so you can fight it)
const BOOM_FROM := 6              # the boom swings across from this far into the heel ...
const BOOM_SWEEP := 36            # ... for this long, from over one rail to over the other, round the stern
const BOOM_PIVOT := [0, -3400]    # the mizzenmast (a pole of PH_SHIP)
const BOOM_LEN := 9000            # it reaches the stern's far corners
const BOOM_Y := 2600              # it knocks down whoever's feet are at least this high (the cabin roof, high jumps)
const BOOM_HW := 450              # half its thickness
# Castaway Island's X (2026-11-28): hit it (or land a thrown thing or a stone on it, or blow it up) and an item is dug
# up; then it's a spent mound for its switch's cooldown.
const ISLAND_DIG := 0             # objs: the X (OBJ_SWITCH "dig")
const DIG_R := 700                # (its "r": a thrown thing or a stone coming down this close digs too)

const DOCK_TIME := 3600     # 60 s on the sky dock
# Skyhook Dock's cargo winch (2026-11-28): hit it and its jib swings the loaded cargo net round an arc across the dock's
# east side (the other way each time: its switch's O_STATE 1 from NET_A0 to NET_A1, 0 back). The net drops and its
# path shows for WINCH_WARN, then it sweeps the arc in WINCH_SWING, knocking down whoever is low in its path (credited
# to whoever hit the winch; never them or their side). From the frame and the winch's record: rolls back for free.
# The moored airship's gondola is a high perch at the far edge; a zip line runs from over it to the near mooring mast.
const DOCK_WINCH := 0             # objs: the winch (OBJ_SWITCH "winch") ...
const DOCK_ZIP := 1               # ... and the zip line
const DOCK_GONDOLA_PLAT := 3      # plats: the gondola ...
const DOCK_WINCH_PLAT := 4        # ... and the winch's plinth
const WINCH_AT := [7600, 3600]    # the jib's pivot (the winch)
const WINCH_WARN := 60            # from the hit: the net drops and its arc shows on the deck (1 s) ...
const WINCH_SWING := 45           # ... it swings round the arc (about 10 m of it in 0.75 s) ...
const WINCH_HOIST := 40           # ... (view) and is winched back up
const NET_R := 5200               # its middle swings round the pivot this far out ...
const NET_HW := 1100              # ... reaching this far either side (its path: 4.1 to 6.3 m out from the winch)
const NET_H := 2200               # it knocks down whoever's feet are lower than this (jump it!)
const NET_A0 := 2304              # one end of its arc (by the lift) ...
const NET_A1 := 3584              # ... the other (by the gantry)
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

# ---- The last three old stages' upgrade (2026-11-28): Sunscorch Ruins, Frostpeak Observatory, Clawtrap Arcade ----
# The sun idol (Sunscorch Ruins): a golden sun idol stands on its pedestal (a solid block, RUINS_IDOL_PLAT, its top high
# ground) at the north end of a lane running north-south across the plaza west of the altar (ROLL_LANE, along x =
# ROLL_X). Hit it and the ground rumbles: for ROLL_WARN a stone ball rises out of the sand at the lane's top (the lane
# marked), then it rolls down the lane to its south end in ROLL_TIME, knocking down whoever is low in it (jump it),
# credited to whoever hit the idol (never them or their side), and sinks into the sand there (it's back under the top
# for the next time). Never while the avenues' own boulder is coming (Stage.idol_locked: the idol is held then). From
# the frame and the idol's record: rolls back for free.
const RUINS_IDOL := 0             # objs: the idol (OBJ_SWITCH "idol")
const RUINS_IDOL_PLAT := 5        # plats: its pedestal
const ROLL_X := -2800             # the lane's middle line
const ROLL_LANE := [-3500, -2100, -8200, 5500]   # x0, x1, z0, z1: the marked lane (the ball's whole run)
const ROLL_TOP := 4800            # the ball's middle where it rises (z) ...
const ROLL_END := -7500           # ... and where it sinks
const ROLL_R := 700               # its radius
const ROLL_H := 1100              # it knocks down whoever's feet are lower than this
const ROLL_WARN := 60             # from the hit: it rumbles and rises (1 s) ...
const ROLL_TIME := 48             # ... rolls the lane (12.3 m in 0.8 s) ...
const ROLL_SINK := 50             # ... (view) and sinks into the sand

# The snowball cannon (Frostpeak Observatory): a hand-cranked snow cannon on runners stands near the courtyard's south
# edge (a solid block, FROST_CANNON_PLAT). Hit it and it's yours: for CANNON_TRACK it turns after your nearest foe (its
# aim line on the ice), holds its aim to CANNON_AIM, then fires CANNON_SHOTS snowballs along that line, one every
# CANNON_GAP: each one that reaches someone low enough (not you or your side) splats for SNOW_DMG and a slip; a block,
# a crate, the wall or the first one hit stops it. Never into the icicles (Stage.cannon_locked holds it). Its switch
# record keeps the barrel's angle (O_A) and which snowballs are spent (O_HP bits): rolls back with the frame.
const FROST_CANNON := 0           # objs: the cannon (OBJ_SWITCH "cannon")
const FROST_CANNON_PLAT := 5      # plats: its block
const CANNON_AT := [0, -5800]     # where it turns (its block's middle)
const CANNON_FACE := 0            # parked facing +Z (into the courtyard)
const CANNON_TURN := 40           # FX units a tick it turns after its target
const CANNON_TRACK := 44          # from the hit: it tracks ...
const CANNON_AIM := 60            # ... holds (the line flashing) and fires its first snowball here ...
const CANNON_SHOTS := 5
const CANNON_GAP := 18            # ... one every this many ticks
const SNOW_SPEED := 240           # mm a tick
const SNOW_FLIGHT := 54           # ticks a snowball flies at most (13 m)
const SNOW_MUZZLE := 1000         # it leaves the barrel this far out from CANNON_AT
const SNOW_Y := 900               # its height (middle) ...
const SNOW_R := 260               # ... and radius
const CANNON_BUSY := CANNON_AIM + (CANNON_SHOTS - 1) * CANNON_GAP + SNOW_FLIGHT + 1

# Pinball bumpers (Clawtrap Arcade): three big round bumpers on the floor along the south side (OBJ_BUMPER; solid
# round blocks, BUMPERS). Whoever touches one is bounced straight away from it (a ding, a flash; small damage with
# hazards on), then that bumper leaves them be for BUMP_CD; loose things flying into one ricochet off it. Always on
# (furniture, like the poles); in PH_TILT too (the same list).
const BUMPERS := [[-3600, -6700], [0, -6700], [3600, -6700]]   # their middles [x, z]: aligned with the piston columns,
																 #   1.2 m from the pistons and the wall
const BUMPER_R := 600
const BUMPER_H := 1000            # (whoever's feet are higher passes over)
const BUMP_CD := 30
const BUMP_TOUCH := 60            # touching: this close to its side
const ARCADE_OBJS := [
	{"kind": D.OBJ_BUMPER, "name": "bumper", "pos": [-3600, -6700]},
	{"kind": D.OBJ_BUMPER, "name": "bumper2", "pos": [0, -6700]},
	{"kind": D.OBJ_BUMPER, "name": "bumper3", "pos": [3600, -6700]},
]

# Rail Runner (2026-11-28): a fight on a train running toward +X: a flatbed deck (the floor), two boxcars (their roofs
# are the high ground, a breakable plank walkway between them), the coal tender at the front edge, the locomotive
# beyond it (scenery). The first stage built on the stage objects (D.OBJ_*): the signal lever, the plank, two steam
# valves.
#  - LOW BRIDGE: every 20 s the whistle blows (3 s warning), then a bridge girder sweeps over the train from front to
#    back (1 s, at the train's speed) and knocks down anyone up high: feet at LOWB_Y or more (on the boxcar roofs or
#    the plank, or in the air that high). On the deck (and the tender's coal, 1.8 m) you're under it.
#  - the signal LEVER by the tender (OBJ_SWITCH "lever", obj RAIL_LEVER): hit it and the train switches onto the
#    viaduct line: no low bridges there, but every 4 s the train rattles over a joint and shoves everyone standing
#    (deck and roofs alike) sideways across it, the other way each time. Back on the main line after VIADUCT_TIME, or
#    when someone hits it again. A bridge only comes if the train was on the main line when its whistle began.
#  - two STEAM VALVES on the deck (OBJ_PAD, cycling): they vent for 40 ticks every 6 s and throw whoever stands on
#    them up (high enough for the roofs; and into the girder's path if a bridge is passing).
const RAIL_LEVER := 0             # the lever's index in the PH_RAIL "objs" list
const RAIL_PLANK := 1             # the plank walkway's (OBJ_BRIDGE on platform 2)
const LOWB_EVERY := 1200          # a low bridge every 20 s ...
const LOWB_WARN_AT := 960         # ... the whistle from 16 s ...
const LOWB_SWEEP_AT := 1140       # ... the girder over the train from 19 s to the end of the cycle
const LOWB_Y := 1900              # knocks down anyone whose feet are at least this high
const GIRDER_FROM := 11000        # it comes in this far ahead (+X) of the middle and leaves as far behind
const GIRDER_HW := 600            # half its thickness along the track
const VIADUCT_TIME := 900         # the lever springs back to the main line 15 s after it was thrown
const RATTLE_EVERY := 240         # on the viaduct: a jolt every 4 s ...
const RATTLE_WARN_AT := 150       # ... the rails clatter from here ...
const RATTLE_ON_AT := 210         # ... and the shove runs from here to the end of the beat (30 ticks)
const RATTLE_PUSH := 32           # mm per tick across the train (+Z / -Z in turn): about 1 m in all

# Hollowmoor Manor (2026-11-28): a haunted mansion's grand hall at night (silly, not scary). The hall floor is a set of
# raised blocks (HALL_Y up); the stage floor (0) is the shallow cellar, only open under the trapdoors in the middle.
# The +Z wall (the back left on screen) has a gallery along it up a stair landing, the +X wall (back right) the
# gargoyle lever; the near walls are left low so the camera sees in.
#  - CHANDELIERS: two hang over the hall (CHAND_SPOTS). Every CHAND_EVERY one of them, the two in turn, creaks and its
#    candles flicker for 2.5 s (its ring shows on the floor), then crashes down: anyone in the ring and not high up is
#    knocked down (CHAND_DMG); it lies there as a low block for 3 s, then is winched back up.
#  - the gargoyle LEVER (OBJ_SWITCH "lever", obj MANOR_LEVER): a hit opens the TRAPDOORS (OBJ_DOOR "trapdoors",
#    platform MANOR_DOOR_PLAT) after a 1 s warning, for 6 s: whoever is over them drops into the cellar (a little
#    damage, CELLAR_DMG, never a KO), where two springs (OBJ_PAD, not hazards) pop them back up onto the hall floor.
#    The doors shut by themselves, lifting anyone still down there back up.
#  - the REVOLVING BOOKCASES: one on the +Z wall (A), one on the +X wall (B). Every BOOK_EVERY they glow, then spin:
#    anyone standing in front of one as it turns (book_zone) comes out in front of the other (book_through).
const MANOR_LEVER := 0            # the lever's index in the PH_MANOR "objs" list
const MANOR_DOORS := 1            # the trapdoors' (OBJ_DOOR on platform MANOR_DOOR_PLAT)
const MANOR_DOOR_PLAT := 4
const HALL_Y := 1200              # the hall floor's height (the cellar under the trapdoors is the stage floor, 0)
const TRAP_BOX := [-2000, 2000, -1600, 1600]   # the trapdoors (and the cellar under them): x0, x1, z0, z1
const CHAND_EVERY := 1080         # a chandelier comes down every 18 s, the two in turn ...
const CHAND_WARN_AT := 600        # ... its chain creaks and the candles flicker from here (2.5 s) ...
const CHAND_DROP_AT := 750        # ... it lets go ...
const CHAND_LAND_AT := 765        # ... and hits the floor (knocking down whoever is in its ring) ...
const CHAND_UP_AT := 945          # ... lies there 3 s, then is winched up ...
const CHAND_HOME_AT := 1065       # ... back in place here
const CHAND_SPOTS := [[-4500, 3500], [4500, -3500]]   # where each one hangs (and lands)
const CHAND_R := 1700             # its ring: whoever's middle is this close (plus half their girth) is under it
const CHAND_HIT_H := 2200         # ... unless their feet are this high over the hall floor
const CHAND_HANG := 4000          # (view) it hangs this high over the hall floor (its lowest crystals)
const CHAND_BLOCK := 900          # the fallen chandelier: a block this far each way from its middle ...
const CHAND_BLOCK_H := 700        # ... and this tall (platforms 8 and 9 of the layout)
const BOOK_EVERY := 480           # the bookcases turn every 8 s ...
const BOOK_GLOW_AT := 390         # ... glowing from here (1.5 s) ...
const BOOK_SPIN_AT := 450         # ... spinning from here to the end of the cycle ...
const BOOK_SWAP_AT := 465         # ... and whoever stands in front of one is whisked through at this tick
const BOOK_A := -6200             # bookcase A's middle (x) on the +Z wall ...
const BOOK_B := -6200             # ... and B's (z) on the +X wall
const BOOK_HW := 1000             # in front of one: within this of its middle along the wall ...
const BOOK_DEPTH := 1500          # ... and this far out from the wall ...
const BOOK_REACH_H := 1000        # ... with feet no higher than this over the hall floor

# Canopy Village (2026-11-28): log decks high in giant jungle trees on a sunny morning. Four square decks fill the four
# corners of the arena (solid log towers; DECK_Y up, the far one HIGH_Y), with a plus-shaped gap between them; the
# stage floor (0) is a big rope net strung across the gap below them (moss on it, the misty valley far below). No
# ring-outs: a fall is a detour (CANOPY_FALL_DMG, never the last point; Sim._canopy_hazards).
# The camera looks toward +X +Z: deck N (near, -X -Z), L (left on screen, -X +Z), R (right, +X -Z), F (far, +X +Z).
#  - ROPE BRIDGES (OBJ_BRIDGE): four plank-and-rope bridges link the decks round the ring (the far deck's two end against
#    its side, 1.4 m below its top: hop up). Three hits (or one heavy blow, or a blast) snap one; whoever is on it drops
#    to the net. It is rebuilt 8 s later.
#  - THATCHED HUTS on decks L and R: solid blocks, their lookout roofs the high ground.
#  - MUSHROOMS (OBJ_PAD, not hazards): five big bouncy mushrooms on the net throw whoever lands on top back up onto a
#    deck (each toward its own deck); one on deck N throws you up high.
#  - the ZIP LINE (OBJ_ZIP "zip"): from a high post past the far deck's corner, across over the middle, down to deck N.
#  - COCONUTS (the one timed hazard): every COCO_EVERY a big branch over one deck (N, L, F, R in turn) shakes for 2.5 s
#    (leaves falling, its zone ringed on the deck), then drops a shower of coconuts: whoever is in the zone, on the deck
#    or in the air over it, is knocked down (COCO_DMG).
const DECK_Y := 3000              # the decks and bridges ...
const HIGH_Y := 4400              # ... and the far deck (F), 1.4 m higher
const CANOPY_UP_Y := 2400         # feet on something at least this high: up in the canopy
const NET_Y := 600                # feet on something lower than this: down on the net
const MUSH_Y := 1400              # the net's mushrooms' caps
const CANOPY_DECKS := [0, 1, 2, 3]            # plats: N, L, R, F
const CANOPY_BRIDGES := [0, 1, 2, 3]          # objs (OBJ_BRIDGE on plats 4..7): W (N-L), S (N-R), N (L-F), E (R-F)
const CANOPY_ZIP := 4                         # the zip line's index in the PH_CANOPY "objs" list
const CANOPY_MUSH := [5, 6, 7, 8, 9]          # the net's mushrooms (objs) ...
const CANOPY_MUSH_TOP := 10                   # ... and the one up on deck N
const COCO_EVERY := 1080          # coconuts every 18 s, one deck after another ...
const COCO_WARN_AT := 780         # ... the branch shakes from here (2.5 s) ...
const COCO_DROP_AT := 930         # ... lets the coconuts go ...
const COCO_HIT_AT := 945          # ... and they land (knocking down whoever is in the zone) ...
const COCO_DONE_AT := 1010        # ... (view) bouncing and rolling away until here
const COCO_R := 1800              # the zone: whoever's middle is this close (plus half their girth) ...
const COCO_SPOTS := [[-4800, -4800, 3000], [-4400, 4400, 3000], [5300, 5300, 4400], [4400, -4400, 3000]]   # ... to its middle [x, z, deck top]: N, L, F, R

# Scrapjaw Yard (2026-11-28): a cartoon junkyard at sunset, a riveted steel-plate floor, piles of tyres and junk round
# the edges (the walls). One level, ground fights first. The camera looks toward +X +Z.
#  - the MAGNET CRANE (OBJ_CRANE "magnet", obj SCRAP_MAGNET): a big yellow crane behind the +Z edge swings a red
#    electromagnet over the yard. Hit the blue CONTROL BOOTH (OBJ_SWITCH "controls", obj SCRAP_BOOTH, a solid block) and
#    the crane is yours for 8 s: the magnet glides after your nearest foe (its ring on the floor), switches on over them
#    (0.75 s of crackling glow), grabs whoever is under it (not you or your side; loose items and stones too), lifts
#    them, carries them a couple of metres toward the middle and drops them (Sim.MAG_DMG, a knockdown). The booth then
#    cools down (15 s from the hit in all). Nobody at the controls: the magnet glides back to its parking spot by the
#    crane and hangs there.
#  - the HYDRAULIC CRUSHER at the +X end (CRUSH_BOX, its mouth between two solid pillars): every CRUSH_EVERY it hisses
#    and its hazard stripes flash for 2 s, then the press slams: everyone in the mouth (not high above it) takes
#    Sim.CRUSH_DMG and is knocked down and out of it; loose items in it are crushed, stones spat out.
#  - the CONVEYOR (SCRAP_BELT): a belt across the yard into the crusher's mouth carries anyone standing on it (and
#    anything lying on it) toward the press at CONV_SPEED (walking against it still gets you off it). Hazards.
#  - two JUNK CARS (solid blocks, their roofs the high ground) and the booth's roof.
const SCRAP_BOOTH := 0            # the control booth's index in the PH_SCRAP "objs" list (OBJ_SWITCH "controls") ...
const SCRAP_MAGNET := 1           # ... and the crane's magnet's (OBJ_CRANE "magnet")
const SCRAP_CARS := [[2, 3, 4], [5, 6, 7]]   # plats: the junk cars (each a low boot / bonnet either side of its roof)
const SCRAP_BOOTH_PLAT := 8       # plat: the booth
const SCRAP_BELT := [-3400, 8500, -1000, 1000]   # the conveyor: x0, x1, z0, z1 (it runs toward +X, into the mouth)
const CONV_SPEED := 24            # mm per tick (1.4 m/s; walking is 40, running 77-90)
const CRUSH_BOX := [6200, 8500, -1300, 1300]     # the crusher's mouth (between its pillars, to the arena's edge)
const CRUSH_HIT_H := 2600         # the press only gets whoever's feet are lower than this in the mouth
const CRUSH_EVERY := 720          # the press slams every 12 s ...
const CRUSH_WARN_AT := 564        # ... hissing, its stripes flashing, from here (2 s) ...
const CRUSH_DROP_AT := 684        # ... the press drops ...
const CRUSH_HIT_AT := 690         # ... and hits the bed (whoever is in the mouth is crushed) ...
const CRUSH_UP_AT := 702          # ... and rises again, back up at the end of the cycle
const CRANE_BASE := [-2400, 13500]   # (view) where the crane stands, beyond the +Z edge
const MAG_CRUISE_Y := 4200        # the magnet's bottom while it glides about (over heads and the cars' roofs) ...
const MAG_GRAB_H := 2300          # ... while it grabs: this high over whatever is under it (just over a head) ...
const MAG_CARRY_Y := 4600         # ... and while it carries someone (their feet about 2.6 m up)
const MAG_R := 1300               # it grabs whoever's middle is this close (plus half their girth): its ring

# Tidewater Aquarium (2026-11-28): a grand aquarium hall in a glass dome on the sea floor, a teal and white mosaic floor.
# One level, ground fights first. The camera looks toward +X +Z.
#  - the FLOOD VALVE (OBJ_SWITCH "valve", obj AQUA_VALVE, by the far +Z wall): a hit turns it (whoever hit it); the pipes
#    gurgle for 1 s, then water rises over the floor to WATER_Y (knee to waist) by FLOOD_FULL_AT, stays and drains away
#    by FLOOD_DRY_AT (about 10 s of water). While the hall is flooded (flood_level at least half): wading is slower
#    (Sim: WADE_RUN_Q), jumps float (WADE_GRAV_Q below FLOAT_H over the surface) and a slow circular CURRENT carries
#    everyone standing on the floor round the hall (current_push: CURRENT_SPEED, counter-clockwise from above; walking
#    gets you out of it). Its cooldown ("cd") runs from the turn: it can't be turned again till well after the drain.
#    Everything from the valve's O_LAST and the clock: rolls back for free. Works with hazards off (a player's doing).
#  - three FISH TANKS (OBJ_TANK, objs AQUA_TANKS; solid blocks, their tops high ground): hits crack them (6 to burst, a
#    heavy blow 2, a bomb at once); a burst tank throws a wave of water out (Sim._tank_burst) and stands empty, refilled
#    15 s later. With hazards off too (a player's doing).
#  - two GEYSERS (OBJ_PAD, cycling, hazard; objs AQUA_GEYSERS): bubbles for 2 s, then a spout that throws whoever stands
#    on the vent high up (geyser_state).
#  - the GIANT CLAM in the middle (OBJ_CLAM "clam", obj AQUA_CLAM, platform AQUA_CLAM_PLAT): shut, a block you can stand
#    on; every CLAM_EVERY it opens (its pearl glows), spits out an item toward the camera, shudders for 1 s and snaps
#    shut on whoever is in its mouth (held CLAM_HOLD, then spat out for Sim.CLAM_DMG and a knockdown). Hazards.
const AQUA_VALVE := 0             # objs: the flood valve (OBJ_SWITCH "valve") ...
const AQUA_TANKS := [1, 2, 3]     # ... the fish tanks (OBJ_TANK; on plats 0, 1, 2) ...
const AQUA_GEYSERS := [4, 5]      # ... the geysers (OBJ_PAD) ...
const AQUA_CLAM := 6              # ... and the clam (OBJ_CLAM)
const AQUA_CLAM_PLAT := 3         # plat: the clam
const FLOOD_GURGLE := 60          # from the valve's turn: the pipes gurgle (no water yet) ...
const FLOOD_FULL_AT := 150        # ... the water rises till here ...
const FLOOD_DRAIN_AT := 570       # ... stays (7 s) ...
const FLOOD_DRY_AT := 690         # ... and drains away by here (10.5 s of water)
const WATER_Y := 900              # the surface with the hall full
const WADE_DEPTH := 300           # feet at least this far under the surface: wading (slower on the ground)
const FLOAT_H := 2000             # ... and up to this far over it, jumps float (lower gravity)
const WADE_RUN_Q := 3072          # x0.75 ground speed while wading
const WADE_GRAV_Q := 2253         # x0.55 gravity in and just over the water (not when knocked flying)
const CURRENT_SPEED := 20         # mm per tick round the hall (walking is 40 x 0.75 wading: you can walk out of it)
const CURRENT_R := 3000           # ... full speed from this far out from the middle, less nearer it
const GEYSER_WARN := 120          # a geyser bubbles this long before it spouts (its pad's "from")
const CLAM_EVERY := 900           # the clam's cycle (15 s): shut until CLAM_OPEN_AT ...
const CLAM_OPEN_AT := 540         # ... opening (its top sinking to the lip) ...
const CLAM_OPENED_AT := 576       # ... open, the pearl glowing ...
const CLAM_GIVE_AT := 600         # ... spitting out an item here ...
const CLAM_WARN_AT := 750         # ... shuddering (the warning, 1 s) from here ...
const CLAM_SNAP_AT := 810         # ... snapping shut: whoever is in its mouth is caught ...
const CLAM_SHUT_AT := 816         # ... shut again (a catch held CLAM_HOLD, till 876)
const CLAM_HOLD := 60
const CLAM_LIP := 60              # the open clam's lower shell: a step up into its mouth
const CLAM_IN_H := 1000           # caught: feet lower than this over the floor in its mouth (not jumping over it)
const CL_SHUT := 0
const CL_OPENING := 1
const CL_OPEN := 2
const CL_WARN := 3
const CL_SNAP := 4

const LAYOUTS := {
	# Rail Runner: the train runs toward +X; the locomotive is just beyond the +X edge, the tender at that edge.
	PH_RAIL: {
		"name": "Rail Runner", "half": 8000, "floor": true,
		"poles": [[-5000, 2200], [3600, 2200]],      # deck lamps in front of the boxcars
		"plats": [
			[-7400, -2600, 3800, 6200, 2600, 1],    # boxcar, rear
			[1200, 6000, 3800, 6200, 2600, 1],      # boxcar, front
			[-2600, 1200, 4500, 5500, 2600, 0],     # plank walkway between their roofs (breakable: obj RAIL_PLANK)
			[5800, 8000, -2000, 2000, 1800, 1],     # the coal tender's back end (under the low bridges)
		],
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "lever", "pos": [4600, 0, -3000], "r": 400, "h": 1300, "cd": 60, "on": 0},
			{"kind": D.OBJ_BRIDGE, "name": "plank", "plat": 2, "hp": 3, "rebuild": 420, "above": 900, "below": 400},
			{"kind": D.OBJ_PAD, "name": "valve_rear", "box": [-5200, -3800, -4800, -3400], "y": 0, "vy": 330, "cd": 30,
				"cycle": 360, "from": 300, "to": 340, "offset": 0, "hazard": true},
			{"kind": D.OBJ_PAD, "name": "valve_front", "box": [800, 2200, -4400, -3000], "y": 0, "vy": 330, "cd": 30,
				"cycle": 360, "from": 300, "to": 340, "offset": 180, "hazard": true},
		],
		"props": [
			[8, -6800, -6600, 0], [1, 6800, -6200, 20], [1, -1200, -6800, 0], [9, -6600, 1500, 0],
		],
		"hatches": [[-1500, -1500], [3000, -6400], [-6000, -1800], [3200, 800]],
		"starts": [[-3000, -2000, 512], [3000, 1800, 2560], [3000, -2000, 3584], [-3000, 1800, 1536]],
	},
	# Hollowmoor Manor: the hall floor is raised blocks (HALL_Y) round the trapdoors; the cellar (the floor, 0) is under
	# them. The camera looks toward +X +Z: the gallery is on the +Z wall, the lever and bookcase B on the +X wall.
	PH_MANOR: {
		"name": "Hollowmoor Manor", "half": 8000, "floor": true,
		"poles": [],
		"plats": [
			[-8000, 8000, -8000, -1600, 1200, 1],   # 0 the hall floor: the near side ...
			[-8000, 8000, 1600, 8000, 1200, 1],     # 1 ... the far side ...
			[-8000, -2000, -1600, 1600, 1200, 1],   # 2 ... and either side of the trapdoors
			[2000, 8000, -1600, 1600, 1200, 1],     # 3
			[-2000, 2000, -1600, 1600, 1200, 1],    # 4 the trapdoors (obj MANOR_DOORS: gone while open; the cellar below)
			[-5000, -3800, 6000, 8000, 1800, 1],    # 5 the stairs up to the gallery: a low step ...
			[-3800, -2600, 6000, 8000, 2400, 1],    # 6 ... and a higher one
			[-2600, 8000, 6000, 8000, 3600, 1],     # 7 the gallery along the +Z wall (solid: nobody hides under it)
			[-5400, -3600, 2600, 4400, 1900, 1, 4, 0],   # 8 chandelier A where it lies once fallen (only then)
			[3600, 5400, -4400, -2600, 1900, 1, 4, 1],   # 9 chandelier B
		],
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "lever", "pos": [7500, 1200, 4500], "r": 500, "h": 1400, "cd": 60, "on": 0},
			{"kind": D.OBJ_DOOR, "name": "trapdoors", "plat": 4, "switch": 0, "warn": 60, "open": 360, "lock": 120},
			{"kind": D.OBJ_PAD, "name": "spring_w", "box": [-2000, 0, -1600, 1600], "y": 0, "vy": 250, "vx": -80, "cd": 0,
				"cycle": 60, "from": 30, "to": 60},
			{"kind": D.OBJ_PAD, "name": "spring_e", "box": [1, 2000, -1600, 1600], "y": 0, "vy": 250, "vx": 80, "cd": 0,
				"cycle": 60, "from": 30, "to": 60},
		],
		"hatches": [[-5600, -1200], [5600, 1000], [-1200, -5200], [1500, 5000]],
		"starts": [[-5000, -4500, 512, 1200], [5000, 4500, 2560, 1200], [5500, -6200, 3584, 1200], [-6000, 5600, 1536, 1200]],
	},
	# Canopy Village: four decks in the corners (solid log towers), the net (the floor, 0) in the plus-shaped gap between
	# them, four rope bridges across the gap's arms, two huts, six mushrooms, a zip line from the far corner to deck N.
	PH_CANOPY: {
		"name": "Canopy Village", "half": 8500, "floor": true,
		"poles": [],
		"plats": [
			[-8500, -2400, -8500, -2400, 3000, 1],   # 0 deck N (near: -X -Z)
			[-8500, -2400, 2400, 8500, 3000, 1],     # 1 deck L (-X +Z)
			[2400, 8500, -8500, -2400, 3000, 1],     # 2 deck R (+X -Z)
			[2400, 8500, 2400, 8500, 4400, 1],       # 3 deck F (far: +X +Z), the high one
			[-6250, -4650, -2400, 2400, 3000, 0],    # 4 bridge W (N-L)   (obj 0)
			[-2400, 2400, -6250, -4650, 3000, 0],    # 5 bridge S (N-R)   (obj 1)
			[-2400, 2400, 4650, 6250, 3000, 0],      # 6 bridge N (L-F)   (obj 2: ends against F's side)
			[4650, 6250, -2400, 2400, 3000, 0],      # 7 bridge E (R-F)   (obj 3: ends against F's side)
			[-8300, -5700, 5700, 8300, 5800, 1],     # 8 hut on deck L (its lookout roof: high ground)
			[5700, 8300, -8300, -5700, 5800, 1],     # 9 hut on deck R
			[-1000, 1000, -1000, 1000, 1400, 1],     # 10 mushroom, the net's middle   (obj 5)
			[-4600, -2600, -1000, 1000, 1400, 1],    # 11 mushroom, west arm          (obj 6)
			[-1000, 1000, -4600, -2600, 1400, 1],    # 12 mushroom, south arm         (obj 7)
			[2600, 4600, -1000, 1000, 1400, 1],      # 13 mushroom, east arm          (obj 8)
			[-1000, 1000, 2600, 4600, 1400, 1],      # 14 mushroom, north arm         (obj 9)
			[-8000, -6600, -8000, -6600, 4000, 1],   # 15 mushroom up on deck N       (obj 10)
		],
		"objs": [
			{"kind": D.OBJ_BRIDGE, "name": "bridge_w", "plat": 4, "hp": 3, "big": 3, "blast": 99, "rebuild": 480, "above": 900, "below": 400},
			{"kind": D.OBJ_BRIDGE, "name": "bridge_s", "plat": 5, "hp": 3, "big": 3, "blast": 99, "rebuild": 480, "above": 900, "below": 400},
			{"kind": D.OBJ_BRIDGE, "name": "bridge_n", "plat": 6, "hp": 3, "big": 3, "blast": 99, "rebuild": 480, "above": 900, "below": 400},
			{"kind": D.OBJ_BRIDGE, "name": "bridge_e", "plat": 7, "hp": 3, "big": 3, "blast": 99, "rebuild": 480, "above": 900, "below": 400},
			{"kind": D.OBJ_ZIP, "name": "zip", "a": [8000, 7600, 8000], "b": [-5400, 5300, -5400], "speed": 110, "reach": 600},
			# the mushrooms: each throws whoever lands on its cap up onto a deck (the middle and west ones to N, south to R,
			# east to F (higher), north to L); not hazards
			{"kind": D.OBJ_PAD, "name": "mush_c", "box": [-1000, 1000, -1000, 1000], "y": 1400, "vy": 300, "vx": -90, "vz": -90, "cd": 0},
			{"kind": D.OBJ_PAD, "name": "mush_w", "box": [-4600, -2600, -1000, 1000], "y": 1400, "vy": 300, "vz": -90, "cd": 0},
			{"kind": D.OBJ_PAD, "name": "mush_s", "box": [-1000, 1000, -4600, -2600], "y": 1400, "vy": 300, "vx": 90, "cd": 0},
			{"kind": D.OBJ_PAD, "name": "mush_e", "box": [2600, 4600, -1000, 1000], "y": 1400, "vy": 330, "vz": 90, "cd": 0},
			{"kind": D.OBJ_PAD, "name": "mush_n", "box": [-1000, 1000, 2600, 4600], "y": 1400, "vy": 300, "vx": -90, "cd": 0},
			{"kind": D.OBJ_PAD, "name": "mush_top", "box": [-8000, -6600, -8000, -6600], "y": 4000, "vy": 280, "vx": 22, "vz": 22, "cd": 0},
		],
		"props": [
			[8, -3600, -7400, 0], [1, 7300, -3300, 15], [8, 3500, 7400, 0], [1, -7400, 3500, 30],
		],
		"hatches": [[-3600, -6400], [-3500, 6600], [6800, -3500], [4000, 7200]],
		"starts": [[-5000, -4200, 512, 3000], [5600, 4800, 2560, 4400], [4200, -5200, 3584, 3000], [-4400, 5000, 1536, 3000]],
	},
	# Scrapjaw Yard: the crusher at the +X end (its mouth between two pillars), the conveyor across the yard into it, two
	# junk cars, the control booth; the crane stands beyond the +Z edge (view only), its magnet an object.
	PH_SCRAP: {
		"name": "Scrapjaw Yard", "half": 8500, "floor": true,
		"poles": [[6800, 6800], [-6800, 6900]],      # floodlight masts (the far corners: none near the camera)
		"plats": [
			[6200, 8500, -2100, -1300, 6000, 1],     # 0 the crusher's pillar, -Z side
			[6200, 8500, 1300, 2100, 6000, 1],       # 1 ... and +Z side (the mouth between them: CRUSH_BOX)
			[-7000, -6200, 3600, 5800, 900, 1],      # 2 junk car A (nose toward +X): its boot ...
			[-6200, -4600, 3600, 5800, 1600, 1],     # 3 ... its roof (the high ground) ...
			[-4600, -3800, 3600, 5800, 900, 1],      # 4 ... and its bonnet
			[1600, 2400, -6600, -4400, 900, 1],      # 5 junk car B (nose toward -X): its bonnet ...
			[2400, 4000, -6600, -4400, 1600, 1],     # 6 ... its roof ...
			[4000, 4800, -6600, -4400, 900, 1],      # 7 ... and its boot
			[-3300, -1900, -5100, -3700, 1800, 1],   # 8 the control booth (obj SCRAP_BOOTH round it)
		],
		"conveyor": [-3400, 8500, -1000, 1000, 1, 0, 24],   # [x0, x1, z0, z1, dir x, dir z, speed] (SCRAP_BELT, CONV_SPEED)
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "controls", "pos": [-2600, 0, -4400], "r": 900, "h": 2000, "cd": 900, "on": 0},
			{"kind": D.OBJ_CRANE, "name": "magnet", "switch": 0, "park": [-1800, 7200], "speed": 55, "control": 480},
		],
		"props": [
			[8, -7400, -3400, 0], [1, 6900, 4600, 20], [8, 7000, -5800, 0], [1, -800, -7300, 10],
		],
		"hatches": [[-5600, -6400], [5200, 4400], [-6200, 1800], [400, 5600]],
		"starts": [[-5200, -2400, 512], [4200, 3800, 2560], [5000, -3600, 3584], [-1600, 3600, 1536]],
	},
	# Tidewater Aquarium: the giant clam in the middle, three round fish tanks (square blocks a little inside the glass)
	# round the far half, the flood valve by the far (+Z) wall, two geysers between the tanks.
	PH_AQUA: {
		"name": "Tidewater Aquarium", "half": 8500, "floor": true,
		"poles": [],
		"plats": [
			[-6700, -4500, 2300, 4500, 2700, 1],     # 0 tank W (obj 1)
			[2300, 4500, -6700, -4500, 2700, 1],     # 1 tank E (obj 2)
			[4200, 6400, 4200, 6400, 2700, 1],       # 2 tank N, the far corner (obj 3)
			[-1200, 1200, -1200, 1200, 1300, 1, 5, 6],   # 3 the clam (obj 6: shut 1.3 m; open, its lip)
		],
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "valve", "pos": [-800, 0, 7300], "r": 600, "h": 1700, "cd": 1200, "on": 0},
			{"kind": D.OBJ_TANK, "name": "tank_w", "plat": 0, "hp": 6, "big": 2, "blast": 99, "refill": 900, "above": 300,
				"below": 2700, "wave": 2400, "dmg": 45},
			{"kind": D.OBJ_TANK, "name": "tank_e", "plat": 1, "hp": 6, "big": 2, "blast": 99, "refill": 900, "above": 300,
				"below": 2700, "wave": 2400, "dmg": 45},
			{"kind": D.OBJ_TANK, "name": "tank_n", "plat": 2, "hp": 6, "big": 2, "blast": 99, "refill": 900, "above": 300,
				"below": 2700, "wave": 2400, "dmg": 45},
			{"kind": D.OBJ_PAD, "name": "geyser_w", "box": [-2300, -900, 4300, 5700], "y": 0, "vy": 360, "cd": 30,
				"cycle": 480, "from": 420, "to": 460, "offset": 0, "hazard": true},
			{"kind": D.OBJ_PAD, "name": "geyser_e", "box": [4300, 5700, -2300, -900], "y": 0, "vy": 360, "cd": 30,
				"cycle": 480, "from": 420, "to": 460, "offset": 240, "hazard": true},
			{"kind": D.OBJ_CLAM, "name": "clam", "plat": 3, "face": 2480, "offset": 0},
		],
		"hatches": [[-6000, -6000], [6800, 1000], [1400, 6800], [-6800, -1600]],
		"starts": [[-4400, -4400, 512], [3200, 3200, 2560], [2600, -3200, 3584], [-3200, 2600, 1536]],
	},
	# Object Lab: not a stage (not in STAGES), a test bench for the interactive objects (tests/objs_test.gd puts a
	# match in this phase with Sim._set_phase). One of each kind, and a vent-style periodic pad.
	PH_LAB: {
		"name": "Object Lab", "half": 8000, "floor": true,
		"poles": [],
		"plats": [
			[-1500, 1500, -1000, 1000, 2000, 0],    # a breakable walkway (obj 1)
			[4000, 6000, -1000, 1000, 1000, 1],     # a plain block
		],
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "lever", "pos": [-5000, 0, 0], "r": 350, "h": 1200, "cd": 30},
			{"kind": D.OBJ_BRIDGE, "name": "bridge", "plat": 0, "hp": 3, "rebuild": 300},
			{"kind": D.OBJ_PAD, "name": "pad", "box": [-5800, -4200, 3000, 4600], "y": 0, "vy": 300, "cd": 60},
			{"kind": D.OBJ_ZIP, "name": "zip", "a": [-6000, 4000, -5000], "b": [6000, 2000, -5000], "speed": 60},
			{"kind": D.OBJ_PAD, "name": "vent", "box": [4200, 5800, 3000, 4600], "y": 0, "vy": 250, "cd": 0,
				"cycle": 360, "from": 300, "to": 360, "hazard": true},
		],
		"starts": [[-3000, -3000, 512], [3000, 3000, 2560], [3000, -3000, 3584], [-3000, 3000, 1536]],
	},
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
		"objs": ARCADE_OBJS,   # (the same list: the bumpers carry on through the TILT)
		"hatches": [[-6800, 0], [6800, 0], [0, 6000], [-1800, -5600]],   # (2026-11-28: the fourth moved off the bumpers)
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
		"poles": [[-6200, 6200], [6200, -6200]],     # candy-striped light poles (2026-11-28; were giant joysticks)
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
		# the pinball bumpers along the south side (Stage.BUMPERS; Sim._bumper_tick)
		"objs": ARCADE_OBJS,
		"props": [
			[8, -6800, -2600, 0], [8, 6800, 2600, 0], [1, -6400, 3600, 10], [1, 6400, -3600, 30], [9, 2200, 6300, 0],   # (2026-11-28: the big
																														 #  crate moved off the bumpers)
		],
		"hatches": [[-6800, 0], [6800, 0], [0, 6000], [-1800, -5600]],   # (2026-11-28: the fourth moved off the bumpers)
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
			[-600, 600, -6400, -5200, 1200, 1],     # 5 the snowball cannon (FROST_CANNON_PLAT, 2026-11-28)
		],
		# the snowball cannon (FROST_CANNON): a hit makes it yours for a volley (Stage.cannon_state)
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "cannon", "pos": [0, 0, -5800], "r": 750, "h": 1300, "cd": 720, "on": 0},
		],
		"icicles": true,
		"props": [
			[8, -2600, -3000, 0], [8, 3000, 1400, 0], [1, -4600, 600, 10], [1, 4400, -800, 30],
			[9, -1800, -4000, 0],   # (2026-11-28: the big crate moved off the snowball cannon)
			[22, -6800, 0, 1024], [22, 6800, 0, 3072],   # signal cannons
		],
		"hatches": [[-3600, -1400], [3600, 1400], [-2600, -6800], [1400, 5600]],   # (2026-11-28: the third moved off the cannon)
		"starts": [[-3000, -3000, 512], [3000, 3000, 2560], [3000, -3000, 3584], [-3000, 3000, 1536]],
	},
	PH_RUINS: {
		"name": "Sunscorch Ruins", "half": 8500, "floor": true,
		"poles": [[-4500, 1500], [4200, -1500]],     # broken columns (2026-11-28: the west one 0.3 m west, off the idol's lane)
		"plats": [
			[-1500, 1500, -1500, 1500, 1200, 1],    # the sun altar
			[-7700, -5500, -1400, 1400, 1500, 1],   # west wall stub
			[5500, 7700, -1400, 1400, 1500, 1],     # east wall stub
			[-6200, 6200, 6400, 8100, 2500, 0],     # north gallery (over the avenue's edge)
			[-6200, 6200, -8100, -6400, 2500, 0],   # south gallery
			[-3300, -2300, 5600, 6400, 2300, 1],    # 5 the sun idol on its pedestal (RUINS_IDOL_PLAT, 2026-11-28)
		],
		# the sun idol (RUINS_IDOL), at the north end of its lane (ROLL_LANE): a hit sends a stone ball down it (Stage.roll_state)
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "idol", "pos": [-2800, 0, 6000], "r": 650, "h": 2300, "cd": 720, "on": 0},
		],
		"boulder": true,
		"fire_face": true,
		"slot": true,
		# (2026-11-28: the two west tiles moved off the idol's lane, into the avenues)
		"spikes": [[[-5000, -4500], [3600, 2200], [0, -4500]], [[3600, -2200], [-5000, 4500], [0, 4500]]],
		"props": [
			[8, -1300, 2700, 0], [8, 2600, -2600, 0], [8, -6600, 3200, 0], [8, 6600, -3200, 0],   # (2026-11-28: the first barrel and
			[1, -4300, -1300, 20], [1, 3000, 1000, 5], [9, 6400, 2800, 0],                       #  crate moved off the idol's lane)
			[27, 0, -2900, 1024],    # a little desert tank (Sim.IK_TANK; 4th = facing): Action to climb in
		],
		"hatches": [[-1300, -2800], [2400, 2600], [-6400, -3000], [6400, 3000]],   # (2026-11-28: the first moved off the lane)
		"starts": [[-4300, -2700, 512], [3000, 2800, 2560], [3000, -2800, 3584], [-4300, 2800, 1536]],   # (two moved off the lane)
	},
	PH_SHIP: {
		"name": "Stormbreak Galleon", "half": 8000, "floor": true,
		"poles": [[0, 3400], [0, -3400]],            # foremast and mizzenmast (the mainmast is the hatch block)
		"plats": [
			[-7800, 7800, 5600, 7800, 1600, 1],     # 0 forecastle
			[-7800, 3400, -7800, -5400, 1800, 1],   # 1 quarterdeck
			[-1000, 1000, -1000, 1000, 1000, 1],    # 2 mainmast base and cargo hatch
			[3400, 7800, -7800, -5200, 3400, 1],    # 3 the captain's cabin at the stern (SHIP_CABIN_PLAT): its railed roof is
													#   high ground (in the boom's path)
		],
		# the ship's wheel on the quarterdeck by the cabin (SHIP_HELM): a hit throws it hard over (Stage.heel_state)
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "helm", "pos": [2300, 1800, -6600], "r": 500, "h": 1500, "cd": 720, "on": 0},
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
		# the X-marked spot (ISLAND_DIG): a hit, a thrown thing or a dropped stone landing on it, or a blast, digs up an
		# item; then it's spent (a mound) for its cooldown
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "dig", "pos": [1200, 0, 800], "r": 700, "h": 700, "cd": 1200, "on": 0, "blast": 1},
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
			[-7400, -4500, 4800, 6300, 1300, 1],    # 4 the cargo cart parked at the west end of its track (CART_PLAT_W) ...
			[2700, 5600, 4800, 6300, 1300, 1],      # 5 ... and at the east end (CART_PLAT_E): only one is there (broken_mask)
		],
		# the cargo cart (DEPOT_CART): a hit sends it down its track (TRACK) to the other end (Stage.cart_state)
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "cart", "pos": [-5950, 0, 5550], "pos2": [4150, 0, 5550], "r": 1500, "h": 1700, "cd": 420, "on": 0},
		],
		# conveyor belts, flush with the floor: [x0, x1, z0, z1, dir x, dir z] (direction at forward speed)
		"belts": [[-7400, 7400, 2400, 4600, 1, 0], [-7400, 7400, -4600, -2400, -1, 0]],
		# where the crane drops its crates, in turn (2026-11-28: the fifth moved off the cart's track)
		"drops": [[-3600, 3500], [3200, -3500], [-5600, -1200], [5600, 1300], [2000, 7500], [-2000, -6200], [2600, 3500], [-2600, -3500]],
		"props": [
			[8, -6600, 7300, 0], [8, 6900, -6200, 30], [1, -3400, -6600, 10], [1, 4600, 7400, 0],   # (2026-11-28: the first and last moved
																									#  off the cart's track)
			[9, -6400, 1200, 0],
		],
		"hatches": [[-3600, -6800], [3600, 7400], [6800, -1200], [-6800, 1200]],   # (2026-11-28: the second moved off the track)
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
			[1600, 4000, -5150, -4050, 2700, 1],          # the bell's frame (CLOCK_BELL_PLAT)
			[-900, 900, 4300, 6100, 1200, 1, 3, 0],     # hour stone XII (north), where the dial's hour mark was
			[4300, 6100, -900, 900, 1200, 1, 3, 0],     # III (east)
			[-900, 900, -6100, -4300, 1200, 1, 3, 0],   # VI (south)
			[-6100, -4300, -900, 900, 1200, 1, 3, 0],   # IX (west)
		],
		"objs": CLOCK_OBJS,   # (the same list: the bell carries on through the stroke of twelve)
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
			[1600, 4000, -5150, -4050, 2700, 1],      # 5 the bell's frame (CLOCK_BELL_PLAT): its beam is high ground
		],
		# the bell (CLOCK_BELL): a hit rings it (Stage.bell_state)
		"objs": CLOCK_OBJS,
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
		# the molten ladle's chain lever, by the +X end of its channel (LADLE_STRIP; Stage.ladle_state)
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "ladle", "pos": [4500, 0, -2600], "r": 500, "h": 1600, "cd": 720, "on": 0},
		],
		"props": [
			[8, -2900, -1300, 0], [8, 2900, 2700, 0], [8, -6400, 1500, 0],   # (2026-11-28: the two in the ladle's channel
			[1, 3000, -1300, 15], [1, -3000, 2800, 40], [1, 6200, -1500, 5],   #  moved out of it)
			[9, 6100, 5200, 0],
		],
		"hatches": [[-2600, -5600], [2600, 5600], [6400, 1800], [-6400, -1800]],
		"starts": [[-2600, -4400, 512], [2600, 3400, 2560], [3400, -1500, 3584], [-3400, 2600, 1536]],   # (two moved off the channel)
	},
	PH_DOCK: {
		"name": "Skyhook Dock", "half": 9000, "floor": true,
		"poles": [[-4500, -4500], [4500, -4500], [-4500, 4500], [4500, 4500]],
		"plats": [
			[-7900, -5300, -1600, 1600, 1300, 1],   # 0 west cargo stack
			[5600, 7800, -1100, 1100, 0, 1, 1],     # 1 east cargo lift (moves)
			[-2800, 2800, 5800, 7600, 2600, 0],     # 2 loading gantry along the back
			[-7400, -3400, 7000, 8900, 4500, 0],    # 3 the moored airship's gondola, hung over the far edge (DOCK_GONDOLA_PLAT):
													#   a high perch (its roof) you can walk under; the zip line starts over it
			[7000, 8200, 3000, 4200, 2000, 1],      # 4 the cargo winch (its drum: you can stand on it) (DOCK_WINCH_PLAT; obj DOCK_WINCH round it)
		],
		# the cargo winch (a hit swings its loaded net round an arc: Stage.winch_state) and the zip line from the gondola
		# down across the dock to the near mooring mast
		"objs": [
			{"kind": D.OBJ_SWITCH, "name": "winch", "pos": [7600, 0, 3600], "r": 900, "h": 2000, "cd": 600, "on": 0},
			{"kind": D.OBJ_ZIP, "name": "zip", "a": [-4400, 6900, 7900], "b": [4000, 2600, -4000], "speed": 100, "reach": 600},
		],
		# loose cargo you can pick up and throw: [Sim.IK_*, x, z, yaw]; big crates need a heavy lifter.
		# IK_CANNON (22) entries are mounted cannons; their 4th value is the starting aim (sim angle).
		"props": [
			[8, -3000, -6600, 0], [8, -2300, -7100, 30], [8, 3300, 2600, 0], [8, -6400, 4000, 0],
			[1, 2600, -6600, 15], [1, 6400, -4300, 40], [1, -1500, 3000, 5], [1, 1500, 6700, 20],
			[9, 0, -3300, 10], [9, 5400, 5600, 0],
			[22, 7000, -7000, 3584], [22, -8000, 4600, 1536],   # mounted cannons (Sim.IK_CANNON; 4th = aim) (the far one
															   # out from under the gondola: 2026-11-28)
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
		if p[6] == 4: return chand_top(s, p[7], p[4])
		if p[6] == 5: return clam_top(s, p[7], p[4])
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
static var _g_zip := false                  # any zip line (D.OBJ_ZIP) in this layout's objects
static var _g_rider := false                # any object a fighter rides or hangs from (a zip line, a crane's magnet)
static var _g_pole_x := PackedInt32Array()  # poles(s), flat
static var _g_pole_z := PackedInt32Array()
static var _fp_key := -1                    # floor_pushes cache: stage_timer, phase, hazards packed
static var _fp_val := false
static var _t_phase := -999
static var _t_timer := 0
static var _t_haz := 0
static var _t_broken := 0                   # broken_mask() the cached tops were made with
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
		if p.size() > 6 and (p[6] == 1 or p[6] == 2 or p[6] == 3 or p[6] == 4 or p[6] == 5): _g_moving = true
	var pl: Array = lay["poles"]
	_g_pole_x = PackedInt32Array(); _g_pole_x.resize(pl.size())
	_g_pole_z = PackedInt32Array(); _g_pole_z.resize(pl.size())
	for k in pl.size():
		_g_pole_x[k] = pl[k][0]
		_g_pole_z[k] = pl[k][1]
	_g_zip = false
	_g_rider = false
	for e in lay.get("objs", []):
		if int(e["kind"]) == D.OBJ_ZIP: _g_zip = true
		if int(e["kind"]) == D.OBJ_ZIP or int(e["kind"]) == D.OBJ_CRANE or int(e["kind"]) == D.OBJ_CLAM: _g_rider = true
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

## Every platform's top_of() right now, in layout order (shared: read it, never write it). A broken bridge's
## platform (D.OBJ_BRIDGE) reads NO_FLOOR: nothing stands on it, bumps into it, hangs from it or grabs its ledge.
static func tops(s: SimState) -> PackedInt32Array:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	var bm := 0 if s.objs.is_empty() else broken_mask(s)
	if s.stage_phase == _t_phase and bm == _t_broken and (not _g_moving or (s.stage_timer == _t_timer and s.hazards == _t_haz)): return _t_tops
	var plats: Array = layout_of(s.stage_phase)["plats"]
	var t := PackedInt32Array()
	t.resize(_g_n)
	for k in _g_n: t[k] = NO_FLOOR if bm & (1 << k) else top_of(s, plats[k])
	_t_tops = t
	_t_phase = s.stage_phase
	_t_timer = s.stage_timer
	_t_haz = s.hazards
	_t_broken = bm
	return t

## Bit k set: platform k of the current layout is a broken bridge or an open trapdoor right now (from SimState.objs alone),
## or Rivetworks Depot's cart isn't parked there (from its switch's record and the frame).
static func broken_mask(s: SimState) -> int:
	var o := s.objs
	var m := 0
	for i in range(0, o.size(), D.O_SIZE):
		var k := o[i + D.O_KIND]
		if (k == D.OBJ_BRIDGE or k == D.OBJ_DOOR) and o[i + D.O_STATE] == 1: m |= 1 << o[i + D.O_A]
	if s.stage_phase == PH_DEPOT: m |= cart_gone_mask(s)
	return m

## Is platform k of the current layout a broken bridge or an open trapdoor (gone for now)? (For the view: hide it.)
static func plat_broken(s: SimState, k: int) -> bool:
	return not s.objs.is_empty() and (broken_mask(s) & (1 << k)) != 0

## Index (into SimState.objs records) of the current layout's object with this "name", or -1.
static func obj_index(s: SimState, name: String) -> int:
	var objs: Array = layout(s).get("objs", [])
	for i in objs.size():
		if objs[i].get("name", "") == name: return i
	return -1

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

## A switch object's ticks since it was last thrown (this phase's layout must have it at index i as `kind`), -1 never.
static func _switch_ago(s: SimState, i: int) -> int:
	var b := i * D.O_SIZE
	if s.objs.size() < b + D.O_SIZE or s.objs[b + D.O_KIND] != D.OBJ_SWITCH: return -1
	var last: int = s.objs[b + D.O_LAST]
	return -1 if last < 0 else s.frame - last

## Ticks since the galleon's helm was thrown (PH_SHIP only), -1 never.
static func helm_ago(s: SimState) -> int:
	if s.stage_phase != PH_SHIP: return -1
	return _switch_ago(s, SHIP_HELM)

## How long after its throw the heel starts: HELM_CREAK, or (hazards on) later if it would shove while a breaking wave
## does: then it waits for the wave to pass. (The clock at the throw is stage_timer - helm_ago: only in PH_SHIP.)
static func heel_wait(s: SimState) -> int:
	var h := HELM_CREAK
	if s.hazards == 1:
		var u := posmod(s.stage_timer - helm_ago(s) + h, WAVE_EVERY)   # (where in the wave's cycle the heel would start)
		if u + HEEL_ON > WAVE_EVERY - WAVE_ON: h += WAVE_EVERY - u
	return h

## Ticks into the heel (0 at its start; negative while the wheel still creaks), or -1 << 20 with no heel coming.
static func heel_t(s: SimState) -> int:
	var a := helm_ago(s)
	if a < 0: return -(1 << 20)
	return a - heel_wait(s)

## The helm: 0 nothing, 1 the wheel spinning and the timbers groaning (the warning), 2 the ship heeling over.
static func heel_state(s: SimState) -> int:
	var u := heel_t(s)
	if u <= -(1 << 20) or u >= HEEL_ON: return 0
	return 1 if u < 0 else 2

## Which way she heels (and the boom swings): +1 toward +X, -1 toward -X (from the helm's state: the other way each time).
static func heel_dir(s: SimState) -> int:
	var b := SHIP_HELM * D.O_SIZE
	if s.objs.size() < b + D.O_SIZE: return -1
	return 1 if s.objs[b + D.O_STATE] == 1 else -1

## The boom's angle round the mizzen at ticks u into the heel (FX angle: 1024 over the +X rail, 2048 straight aft, 3072
## over the -X rail). It lies over the low rail of the last heel and swings round the stern to the new one.
static func boom_angle_at(s: SimState, u: int) -> int:
	var to := 1024 if heel_dir(s) > 0 else 3072
	var from := 4096 - to
	if u <= -(1 << 20): return to   # (never thrown: it lies where it was left, over -X)
	var k := clampi(u - BOOM_FROM, 0, BOOM_SWEEP)
	return from + (to - from) * k / BOOM_SWEEP

static func boom_angle(s: SimState) -> int:
	return boom_angle_at(s, heel_t(s))

## Is the boom swinging across right now?
static func boom_swinging(s: SimState) -> bool:
	var u := heel_t(s)
	return u > BOOM_FROM and u <= BOOM_FROM + BOOM_SWEEP

## Ticks since Castaway Island's X was dug (PH_ISLAND only), -1 never.
static func dig_ago(s: SimState) -> int:
	if s.stage_phase != PH_ISLAND: return -1
	return _switch_ago(s, ISLAND_DIG)

## Can the X be dug right now (it's not a spent mound)?
static func dig_ready(s: SimState) -> bool:
	if s.stage_phase != PH_ISLAND or s.objs.size() < (ISLAND_DIG + 1) * D.O_SIZE: return false
	return s.objs[ISLAND_DIG * D.O_SIZE + D.O_TIMER] == 0

## Ticks since the dock's cargo winch was hit (PH_DOCK / PH_WARN), -1 never.
static func winch_ago(s: SimState) -> int:
	if s.stage_phase != PH_DOCK and s.stage_phase != PH_WARN: return -1
	return _switch_ago(s, DOCK_WINCH)

## The winch: 0 idle, 1 the net dropping (its arc showing: the warning), 2 swinging round the arc, 3 (view) hoisted back up.
static func winch_state(s: SimState) -> int:
	var a := winch_ago(s)
	if a < 0: return 0
	if a < WINCH_WARN: return 1
	if a < WINCH_WARN + WINCH_SWING: return 2
	if a < WINCH_WARN + WINCH_SWING + WINCH_HOIST: return 3
	return 0

## Which way the net swings: +1 from NET_A0 to NET_A1, -1 back (the other way each time).
static func winch_dir(s: SimState) -> int:
	var b := DOCK_WINCH * D.O_SIZE
	if s.objs.size() < b + D.O_SIZE: return 1
	return 1 if s.objs[b + D.O_STATE] == 1 else -1

## The net's angle round the winch (FX angle) k ticks into its swing (held at its ends before and after).
static func net_angle_at(s: SimState, k: int) -> int:
	var from := NET_A0 if winch_dir(s) > 0 else NET_A1
	var to := NET_A1 if winch_dir(s) > 0 else NET_A0
	var u := clampi(k, 0, WINCH_SWING)
	return from + (to - from) * u / WINCH_SWING

static func net_angle(s: SimState) -> int:
	return net_angle_at(s, winch_ago(s) - WINCH_WARN)

## Is (x, z) (a body of girth r) in the net's path round its arc?
static func in_net_path(x: int, z: int, r: int = 0) -> bool:
	var dx: int = x - WINCH_AT[0]
	var dz: int = z - WINCH_AT[1]
	var d := FX.isqrt(dx * dx + dz * dz)
	if absi(d - NET_R) > NET_HW + r / 2: return false
	var a := FX.atan2_q(dx, dz)
	var w := mini((NET_HW + r / 2) * 652 / maxi(d, 1), 1024)
	return a >= NET_A0 - w and a <= NET_A1 + w

## Ticks since the foundry's ladle lever was pulled (PH_FOUNDRY only), -1 never.
static func ladle_ago(s: SimState) -> int:
	if s.stage_phase != PH_FOUNDRY: return -1
	return _switch_ago(s, FOUNDRY_LADLE)

## The ladle: 0 hanging level, 1 tipping (the warning: the channel marked), 2 pouring, 3 (view) swinging back upright.
static func ladle_state(s: SimState) -> int:
	var a := ladle_ago(s)
	if a < 0: return 0
	if a < LADLE_WARN: return 1
	if a < LADLE_WARN + LADLE_POUR: return 2
	if a < LADLE_WARN + LADLE_POUR + LADLE_RIGHT: return 3
	return 0

## Is the lever held right now (hazards on: a pull now would pour into the molten flood's warning, the flood or its
## draining away, or into the furnace's burst)?
static func ladle_locked(s: SimState) -> bool:
	if s.stage_phase != PH_FOUNDRY or s.hazards == 0: return false
	var busy := LADLE_WARN + LADLE_POUR
	if s.stage_timer >= MELT_WARN_AT - busy: return true
	var c := s.stage_timer % FLOOD_CYCLE
	return c >= FLOOD_WARN_AT - busy and c < FLOOD_END + LADLE_DRAIN

## How far along the channel the molten stream has run (its front's x; it comes in at the +X end), ticks u into the pour.
static func pour_front_at(u: int) -> int:
	var x0: int = LADLE_STRIP[0]
	var x1: int = LADLE_STRIP[1]
	return x1 - (x1 - x0) * clampi(u + 1, 0, LADLE_FLOW) / LADLE_FLOW

static func pour_front(s: SimState) -> int:
	return pour_front_at(ladle_ago(s) - LADLE_WARN)

## Is (x, z) (a body of girth r) in the ladle's channel (all of it: the warning marks the whole of it)?
static func in_ladle_strip(x: int, z: int, r: int = 0) -> bool:
	return x >= LADLE_STRIP[0] - r and x <= LADLE_STRIP[1] + r and z >= LADLE_STRIP[2] - r / 2 and z <= LADLE_STRIP[3] + r / 2

## Ticks since the square's bell was hit (PH_CLOCK / PH_MIDNIGHT), -1 never.
static func bell_ago(s: SimState) -> int:
	if s.stage_phase != PH_CLOCK and s.stage_phase != PH_MIDNIGHT: return -1
	return _switch_ago(s, CLOCK_BELL)

## The bell: 0 still, 1 swinging back (the wind-up: the warning), 2 ringing (the shockwave running out), 3 (view) humming.
static func bell_state(s: SimState) -> int:
	var a := bell_ago(s)
	if a < 0: return 0
	if a < BELL_WIND: return 1
	if a < BELL_WIND + BELL_WAVE: return 2
	if a < BELL_WIND + BELL_WAVE + BELL_HUM: return 3
	return 0

## The shockwave's radius u ticks into the ring (0 before it).
static func bell_radius_at(u: int) -> int:
	if u < 0: return 0
	return BELL_R * mini(u + 1, BELL_WAVE) / BELL_WAVE

## Is the bell held right now (hazards on: it would ring while the clock strikes: the hand's bells and sweep, the stroke
## of twelve, the hour stones rising)?
static func bell_locked(s: SimState) -> bool:
	if s.hazards == 0 or (s.stage_phase != PH_CLOCK and s.stage_phase != PH_MIDNIGHT): return false
	var busy := BELL_WIND + BELL_WAVE
	if s.stage_phase == PH_CLOCK and s.stage_timer >= MIDNIGHT_WARN_AT - busy: return true
	if s.stage_phase == PH_MIDNIGHT and s.stage_timer < RISE_TICKS: return true
	var ht := hand_times(s)
	var t: int = s.stage_timer % ht[0]
	return t >= ht[1] - busy

## Ticks since the depot's cart was hit (PH_DEPOT only), -1 never.
static func cart_ago(s: SimState) -> int:
	if s.stage_phase != PH_DEPOT: return -1
	return _switch_ago(s, DEPOT_CART)

## Which way the cart was last sent: +1 east (it's going or parked there), -1 west (and where it starts).
static func cart_dir(s: SimState) -> int:
	var b := DEPOT_CART * D.O_SIZE
	if s.stage_phase != PH_DEPOT or s.objs.size() < b + D.O_SIZE: return -1
	return 1 if s.objs[b + D.O_STATE] == 1 else -1

## The cart: 0 parked, 1 horn and lights (the warning; still parked), 2 rolling.
static func cart_state(s: SimState) -> int:
	var a := cart_ago(s)
	if a < 0: return 0
	if a < CART_WARN: return 1
	if a <= CART_WARN + CART_ROLL: return 2
	return 0

## Its middle's x u ticks into its roll (held at its ends before and after).
static func cart_x_at(s: SimState, u: int) -> int:
	var to := CART_EAST if cart_dir(s) > 0 else CART_WEST
	var from := CART_WEST if cart_dir(s) > 0 else CART_EAST
	return from + (to - from) * clampi(u, 0, CART_ROLL) / CART_ROLL

static func cart_x(s: SimState) -> int:
	var a := cart_ago(s)
	if a < 0: return CART_WEST
	return cart_x_at(s, a - CART_WARN)

## The parked cart's blocks that aren't there right now (bits of CART_PLAT_W / CART_PLAT_E): both while it rolls.
static func cart_gone_mask(s: SimState) -> int:
	var st := cart_state(s)
	if st == 2: return (1 << CART_PLAT_W) | (1 << CART_PLAT_E)
	var east := cart_x(s) > 0
	return 1 << (CART_PLAT_W if east else CART_PLAT_E)

## Is (x, z) (a body of girth r) on the cart's track?
static func on_track(x: int, z: int, r: int = 0) -> bool:
	return x >= TRACK[0] - r and x <= TRACK[1] + r and z >= TRACK[2] - r / 2 and z <= TRACK[3] + r / 2

## Can floor_push give anything but [0, 0] right now? (Saves the call, and its arrays, on most stages and ticks.)
static func floor_pushes(s: SimState) -> bool:
	if s.stage_phase == PH_RAIL: return rattle_state(s) == 2   # (from the lever's state, not the clock alone: no cache)
	if s.stage_phase == PH_SCRAP: return s.hazards == 1        # (Scrapjaw Yard's conveyor never stops)
	if s.stage_phase == PH_AQUA: return current_on(s)          # (Tidewater Aquarium's current: from the valve, not the clock alone)
	if s.stage_phase == PH_SHIP: return wave_state(s) == 2 or heel_state(s) == 2   # (the galleon's heel: from the helm)
	var key := (s.stage_timer * 64 + s.stage_phase) * 2 + s.hazards
	if key != _fp_key:
		_fp_val = wave_state(s) == 2 or belt_speed(s) != 0 or gust_state(s) == 2   # (waves, belts, the blizzard's gusts)
		_fp_key = key
	return _fp_val

## Everything that moves a body standing on the floor: conveyor belts and breaking waves. [dx, dz]
## (Rail Runner's jolts on the viaduct and the galleon's heel move whoever stands anywhere: Sim._fighter_physics asks for
## them off the floor too.)
static func floor_push(s: SimState, x: int, z: int) -> Array:
	if s.stage_phase == PH_RAIL:
		return [0, rattle_dir(s) * RATTLE_PUSH] if rattle_state(s) == 2 else [0, 0]
	if s.stage_phase == PH_SCRAP: return conveyor_push(s, x, z)
	if s.stage_phase == PH_AQUA: return current_push(s, x, z)
	if s.stage_phase == PH_SHIP and heel_state(s) == 2: return [heel_dir(s) * HEEL_PUSH, 0]   # (heeling: everyone, anywhere)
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

# ---- The last three old stages' toys (2026-11-28; from the frame and the toy's record: they roll back for free) ----

## Ticks since the ruins' sun idol was hit (PH_RUINS only), -1 never.
static func idol_ago(s: SimState) -> int:
	if s.stage_phase != PH_RUINS: return -1
	return _switch_ago(s, RUINS_IDOL)

## The idol's stone ball: 0 under the sand, 1 rumbling up out of it at the lane's top (the warning: the lane marked),
## 2 rolling down the lane, 3 (view) sinking into the sand at its far end.
static func roll_state(s: SimState) -> int:
	var a := idol_ago(s)
	if a < 0: return 0
	if a < ROLL_WARN: return 1
	if a <= ROLL_WARN + ROLL_TIME: return 2
	if a <= ROLL_WARN + ROLL_TIME + ROLL_SINK: return 3
	return 0

## The ball's middle's z u ticks into its roll (at the top before it, at the far end after).
static func roll_z_at(u: int) -> int:
	return ROLL_TOP + (ROLL_END - ROLL_TOP) * clampi(u, 0, ROLL_TIME) / ROLL_TIME

static func roll_z(s: SimState) -> int:
	var a := idol_ago(s)
	if a < 0: return ROLL_TOP
	return roll_z_at(a - ROLL_WARN)

## Is the idol held right now (hazards on: its ball would still be rolling when the avenues' boulder starts to rumble,
## or that one is coming now)?
static func idol_locked(s: SimState) -> bool:
	if s.stage_phase != PH_RUINS or s.hazards == 0 or not layout(s).get("boulder", false): return false
	return s.stage_timer % BOULDER_EVERY >= BOULDER_WARN_AT - ROLL_WARN - ROLL_TIME - 1

## Is (x, z) (a body of girth r) in the idol's lane (all of it: the warning marks the whole of it)?
static func in_roll_lane(x: int, z: int, r: int = 0) -> bool:
	return x >= ROLL_LANE[0] - r and x <= ROLL_LANE[1] + r and z >= ROLL_LANE[2] - r and z <= ROLL_LANE[3] + r

## Ticks since the observatory's snowball cannon was hit (PH_FROST / PH_BLIZZARD), -1 never.
static func cannon_ago(s: SimState) -> int:
	if s.stage_phase != PH_FROST and s.stage_phase != PH_BLIZZARD: return -1
	return _switch_ago(s, FROST_CANNON)

## The cannon: 0 idle, 1 aiming (turning after its owner's nearest foe, then holding: the warning), 2 firing (its
## snowballs on their way).
static func cannon_state(s: SimState) -> int:
	var a := cannon_ago(s)
	if a < 0: return 0
	if a < CANNON_AIM: return 1
	if a < CANNON_BUSY: return 2
	return 0

## Its barrel's angle now (FX; CANNON_FACE parked).
static func cannon_yaw(s: SimState) -> int:
	var b := FROST_CANNON * D.O_SIZE
	if (s.stage_phase != PH_FROST and s.stage_phase != PH_BLIZZARD) or s.objs.size() < b + D.O_SIZE: return CANNON_FACE
	return s.objs[b + D.O_A]

## How far snowball k (0..CANNON_SHOTS-1) is from CANNON_AT along the barrel `a` ticks after the hit; -1 while it isn't
## in the air (not fired yet, or flown its course). Whether it has splatted already: snow_spent.
static func snow_d(k: int, a: int) -> int:
	var u := a - CANNON_AIM - k * CANNON_GAP
	if u < 0 or u > SNOW_FLIGHT: return -1
	return SNOW_MUZZLE + SNOW_SPEED * u

static func snow_spent(s: SimState, k: int) -> bool:
	var b := FROST_CANNON * D.O_SIZE
	return s.objs.size() >= b + D.O_SIZE and ((s.objs[b + D.O_HP] >> k) & 1) == 1

## Is the cannon held right now (hazards on: its volley would still be flying when the icicles' rings show, or they're
## showing or coming down now)?
static func cannon_locked(s: SimState) -> bool:
	if (s.stage_phase != PH_FROST and s.stage_phase != PH_BLIZZARD) or s.hazards == 0: return false
	var t := s.stage_timer % ICICLE_EVERY
	return t >= ICICLE_WARN_AT - CANNON_BUSY - 1 and t < ICICLE_HIT_AT + 30

## Is (x, z) (a body of girth r) within the cannon's aim line right now (from its muzzle to its snowballs' reach)?
static func in_cannon_line(s: SimState, x: int, z: int, r: int = 0) -> bool:
	var yaw := cannon_yaw(s)
	var rx: int = x - CANNON_AT[0]
	var rz: int = z - CANNON_AT[1]
	var along := (rx * FX.sin_q(yaw) + rz * FX.cos_q(yaw)) >> 12
	var perp := (rx * FX.cos_q(yaw) - rz * FX.sin_q(yaw)) >> 12
	return absi(perp) <= SNOW_R + r and along >= SNOW_MUZZLE - r and along <= SNOW_MUZZLE + SNOW_SPEED * SNOW_FLIGHT + r

## Clawtrap Arcade's bumpers (both of its phases).
static func has_bumpers(s: SimState) -> bool:
	return s.stage_phase == PH_ARCADE or s.stage_phase == PH_TILT

# ---- Rail Runner (everything from stage_timer, frame and SimState.objs: rolls back for free) ----

## Is the train on the viaduct line (the signal lever thrown)? Read straight from SimState.objs.
static func on_viaduct(s: SimState) -> bool:
	if s.stage_phase != PH_RAIL or s.objs.size() < (RAIL_LEVER + 1) * D.O_SIZE: return false
	return s.objs[RAIL_LEVER * D.O_SIZE + D.O_KIND] == D.OBJ_SWITCH and s.objs[RAIL_LEVER * D.O_SIZE + D.O_STATE] == 1

## Ticks since the lever was last thrown (either way); a big number if it never was this round.
static func lever_ago(s: SimState) -> int:
	if s.objs.size() < (RAIL_LEVER + 1) * D.O_SIZE: return 1 << 30
	var last: int = s.objs[RAIL_LEVER * D.O_SIZE + D.O_LAST]
	return 1 << 30 if last < 0 else s.frame - last

## Ticks left before the lever springs back to the main line (0 on the main line).
static func viaduct_left(s: SimState) -> int:
	return maxi(VIADUCT_TIME - lever_ago(s), 0) if on_viaduct(s) else 0

## The low bridge: 0 none, 1 the whistle (it's coming), 2 the girder sweeping over the train. Only when the train was
## on the main line all through this one's warning (thrown to the viaduct, or back, in the meantime: no bridge).
static func lowbridge_state(s: SimState) -> int:
	if s.stage_phase != PH_RAIL or s.hazards == 0: return 0
	var t := s.stage_timer % LOWB_EVERY
	if t < LOWB_WARN_AT or on_viaduct(s) or lever_ago(s) <= t - LOWB_WARN_AT: return 0
	return 2 if t >= LOWB_SWEEP_AT else 1

## The girder's x (its middle) at cycle time t: parked GIRDER_FROM ahead until the sweep, then from +X to -X.
static func girder_x_at(t: int) -> int:
	var u := clampi(t % LOWB_EVERY - LOWB_SWEEP_AT, 0, LOWB_EVERY - LOWB_SWEEP_AT)
	return GIRDER_FROM - 2 * GIRDER_FROM * u / (LOWB_EVERY - LOWB_SWEEP_AT)

## On the viaduct: 0 smooth, 1 the rails clattering (a jolt is coming), 2 the jolt (shoving everyone across).
static func rattle_state(s: SimState) -> int:
	if s.hazards == 0 or not on_viaduct(s): return 0
	var k := lever_ago(s) % RATTLE_EVERY
	if k >= RATTLE_ON_AT: return 2
	if k >= RATTLE_WARN_AT: return 1
	return 0

## Which way this (or the coming) jolt shoves: +1 toward +Z, -1 toward -Z (the other way each time).
static func rattle_dir(s: SimState) -> int:
	return 1 if (lever_ago(s) / RATTLE_EVERY) % 2 == 0 else -1

# ---- Hollowmoor Manor (everything from stage_timer and SimState.objs: rolls back for free) ----

## The chandelier cycle: 0 both hanging still, 1 one creaking and flickering (the warning: its ring shows), 2 falling,
## 3 lying on the floor (a low block), 4 being winched back up. chand_which says which one (0 or 1).
static func chand_state(s: SimState) -> int:
	if s.stage_phase != PH_MANOR or s.hazards == 0: return 0
	var t := s.stage_timer % CHAND_EVERY
	if t < CHAND_WARN_AT: return 0
	if t < CHAND_DROP_AT: return 1
	if t < CHAND_LAND_AT: return 2
	if t < CHAND_UP_AT: return 3
	if t < CHAND_HOME_AT: return 4
	return 0

## Which chandelier this cycle's is: the two take turns (A first).
static func chand_which(s: SimState) -> int:
	return (s.stage_timer / CHAND_EVERY) % 2

## Ticks left before this cycle's chandelier lands (0 once it is down, or out of its warning).
static func chand_left(s: SimState) -> int:
	var st := chand_state(s)
	return CHAND_LAND_AT - s.stage_timer % CHAND_EVERY if st == 1 or st == 2 else 0

## A fallen-chandelier platform's top: `h` while chandelier k lies on the floor, else nothing there (NO_FLOOR).
static func chand_top(s: SimState, k: int, h: int) -> int:
	return h if chand_state(s) == 3 and chand_which(s) == k else NO_FLOOR

## (x, z) over the trapdoors (and the cellar under them)?
static func in_trap(x: int, z: int) -> bool:
	return x >= TRAP_BOX[0] and x <= TRAP_BOX[1] and z >= TRAP_BOX[2] and z <= TRAP_BOX[3]

## The trapdoors: 0 shut, 1 open, 2 about to open (the warning). Read straight from SimState.objs.
static func trap_state(s: SimState) -> int:
	if s.stage_phase != PH_MANOR or s.objs.size() < (MANOR_DOORS + 1) * D.O_SIZE: return 0
	if s.objs[MANOR_DOORS * D.O_SIZE + D.O_KIND] != D.OBJ_DOOR: return 0
	return s.objs[MANOR_DOORS * D.O_SIZE + D.O_STATE]

## Ticks left in the trapdoors' warning / of their being open (0 shut).
static func trap_left(s: SimState) -> int:
	return s.objs[MANOR_DOORS * D.O_SIZE + D.O_TIMER] if trap_state(s) != 0 else 0

## The bookcases: 0 still, 1 glowing (about to turn), 2 spinning (whoever stands in front goes through at BOOK_SWAP_AT).
static func book_state(s: SimState) -> int:
	if s.stage_phase != PH_MANOR: return 0
	var t := s.stage_timer % BOOK_EVERY
	if t >= BOOK_SPIN_AT: return 2
	if t >= BOOK_GLOW_AT: return 1
	return 0

## Which bookcase (x, z) stands in front of: 0 (A, on the +Z wall), 1 (B, on the +X wall), -1 neither.
static func book_zone(x: int, z: int) -> int:
	var h: int = LAYOUTS[PH_MANOR]["half"]
	if z >= h - BOOK_DEPTH and x >= BOOK_A - BOOK_HW and x <= BOOK_A + BOOK_HW: return 0
	if x >= h - BOOK_DEPTH and z >= BOOK_B - BOOK_HW and z <= BOOK_B + BOOK_HW: return 1
	return -1

## Where someone in front of bookcase k comes out in front of the other one: the same distance out from the wall and
## the same way along it (a quarter turn round: A's wall faces -Z, B's -X). [x, z]
static func book_through(k: int, x: int, z: int) -> Array:
	var h: int = LAYOUTS[PH_MANOR]["half"]
	if k == 0:   # A -> B: u along A's wall (+X), d out from it
		return [h - (h - z), BOOK_B - (x - BOOK_A)]
	return [BOOK_A + (BOOK_B - z), h - (h - x)]   # B -> A

# ---- Canopy Village (everything from stage_timer and SimState.objs; the fall flags in SimState.gimmick) ----

## The coconut branch: 0 still, 1 shaking (the warning: leaves falling, the zone ringed), 2 the coconuts falling,
## 3 landed (bouncing away; for the view). coco_which says which deck's.
static func coco_state(s: SimState) -> int:
	if s.stage_phase != PH_CANOPY or s.hazards == 0: return 0
	var t := s.stage_timer % COCO_EVERY
	if t < COCO_WARN_AT: return 0
	if t < COCO_DROP_AT: return 1
	if t < COCO_HIT_AT: return 2
	if t < COCO_DONE_AT: return 3
	return 0

## Which zone this cycle's coconuts come down on (COCO_SPOTS: N, L, F, R in turn).
static func coco_which(s: SimState) -> int:
	return (s.stage_timer / COCO_EVERY) % COCO_SPOTS.size()

## This cycle's zone: [x, z, deck top].
static func coco_spot(s: SimState) -> Array:
	return COCO_SPOTS[coco_which(s)]

## Ticks left before this cycle's coconuts land (0 once they have, or out of the warning).
static func coco_left(s: SimState) -> int:
	var st := coco_state(s)
	return COCO_HIT_AT - s.stage_timer % COCO_EVERY if st == 1 or st == 2 else 0

## Is (x, z) in this cycle's zone (a body of girth r: its middle within COCO_R + r / 2)?
static func in_coco(s: SimState, x: int, z: int, r: int = 0) -> bool:
	var sp: Array = coco_spot(s)
	var dx: int = x - sp[0]
	var dz: int = z - sp[1]
	var rr: int = COCO_R + r / 2
	return dx * dx + dz * dz <= rr * rr

## Which deck (index into CANOPY_DECKS / plats 0..3) (x, z) is over, -1 none (the gap: bridges, the net).
static func canopy_deck_at(x: int, z: int) -> int:
	var ps: Array = LAYOUTS[PH_CANOPY]["plats"]
	for k in CANOPY_DECKS.size():
		var p: Array = ps[CANOPY_DECKS[k]]
		if x >= p[0] and x <= p[1] and z >= p[2] and z <= p[3]: return k
	return -1

## Does the current layout have a zip line? (Cached with the layout.)
static func has_zip(s: SimState) -> bool:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	return _g_zip

## Does the current layout have anything a fighter rides or hangs from (a zip line, a crane's magnet)? (Cached with
## the layout: Sim keeps a rider's F_POLE tidy only there, so every other stage's runs are as they were.)
static func has_rider(s: SimState) -> bool:
	if s.stage_phase != _g_phase: _load_geo(s.stage_phase)
	return _g_rider

# ---- Scrapjaw Yard (everything from stage_timer and SimState.objs: rolls back for free) ----

## The conveyor's push on a body standing on the floor at (x, z): [dx, dz] ([0, 0] off it, or with hazards off).
static func conveyor_push(s: SimState, x: int, z: int) -> Array:
	var c: Array = layout(s).get("conveyor", [])
	if c.is_empty() or s.hazards == 0: return [0, 0]
	if x < c[0] or x > c[1] or z < c[2] or z > c[3]: return [0, 0]
	return [c[4] * c[6], c[5] * c[6]]

## Is (x, z) on Scrapjaw Yard's conveyor?
static func on_belt(x: int, z: int) -> bool:
	return x >= SCRAP_BELT[0] and x <= SCRAP_BELT[1] and z >= SCRAP_BELT[2] and z <= SCRAP_BELT[3]

## The crusher: 0 up (idle), 1 hissing (the warning: stripes flashing), 2 the press dropping, 3 down / rising again.
static func crush_state(s: SimState) -> int:
	if s.stage_phase != PH_SCRAP or s.hazards == 0: return 0
	var t := s.stage_timer % CRUSH_EVERY
	if t < CRUSH_WARN_AT: return 0
	if t < CRUSH_DROP_AT: return 1
	if t < CRUSH_HIT_AT: return 2
	return 3

## Ticks left before the press hits the bed (0 outside the warning and the drop).
static func crush_left(s: SimState) -> int:
	var st := crush_state(s)
	return CRUSH_HIT_AT - s.stage_timer % CRUSH_EVERY if st == 1 or st == 2 else 0

## How far down the press is, 0 (up) .. 1000 (on the bed) (for the view; from the clock).
static func crush_down(s: SimState) -> int:
	if s.stage_phase != PH_SCRAP or s.hazards == 0: return 0
	var t := s.stage_timer % CRUSH_EVERY
	if t < CRUSH_DROP_AT: return 0
	if t < CRUSH_HIT_AT: return (t - CRUSH_DROP_AT) * 1000 / (CRUSH_HIT_AT - CRUSH_DROP_AT)
	if t < CRUSH_UP_AT: return 1000
	return 1000 - (t - CRUSH_UP_AT) * 1000 / (CRUSH_EVERY - CRUSH_UP_AT)

## Is a body of girth r with its middle at (x, z) in the crusher's mouth (any part of it past the mouth's front)?
static func in_crush(x: int, z: int, r: int = 0) -> bool:
	return x + r / 2 >= CRUSH_BOX[0] and z > CRUSH_BOX[2] and z < CRUSH_BOX[3]

## The crane's magnet (an OBJ_CRANE): modes (O_STATE) and how long each lasts.
const CR_PARK := 0                # nobody at the controls: gliding back to "park" and hanging there
const CR_HUNT := 1                # gliding after the operator's nearest foe (O_OWNER)
const CR_CHARGE := 2              # switched on over them: still, crackling and glowing, lowering (MAG_CHARGE ticks) ...
const CR_LIFT := 3                # ... grabbed someone: lifting (MAG_LIFT) ...
const CR_CARRY := 4               # ... carrying them toward the middle (MAG_CARRY), then the drop ...
const CR_REST := 5                # ... and a rest, rising back up (MAG_REST)
const CR_MISS := 6                # caught nobody: rising back up (MAG_MISS)
const MAG_CHARGE := 45
const MAG_LIFT := 40
const MAG_CARRY := 60
const MAG_REST := 60
const MAG_MISS := 45

## Crane i's magnet: [x, z] (from SimState.objs).
static func crane_xz(s: SimState, i: int) -> Array:
	if i < 0 or (i + 1) * D.O_SIZE > s.objs.size(): return [0, 0]
	return [s.objs[i * D.O_SIZE + D.O_HP], s.objs[i * D.O_SIZE + D.O_A]]

## The height the magnet grabs at over (x, z): MAG_GRAB_H over whatever is under it (a car's roof, the booth's, the
## floor), never above its carrying height.
static func crane_grab_y(s: SimState, x: int, z: int) -> int:
	return mini(maxi(surface_below(s, x, z, 99999), 0) + MAG_GRAB_H, MAG_CARRY_Y - 100)

## Crane i's magnet: the height of its bottom right now (from its mode and how long it has been in it).
static func crane_y(s: SimState, i: int) -> int:
	if i < 0 or (i + 1) * D.O_SIZE > s.objs.size(): return MAG_CRUISE_Y
	var b := i * D.O_SIZE
	var t: int = s.objs[b + D.O_TIMER]
	match s.objs[b + D.O_STATE]:
		CR_CHARGE:
			var gy := crane_grab_y(s, s.objs[b + D.O_HP], s.objs[b + D.O_A])
			return MAG_CRUISE_Y + (gy - MAG_CRUISE_Y) * mini(t, MAG_CHARGE) / MAG_CHARGE
		CR_LIFT:
			var gy := crane_grab_y(s, s.objs[b + D.O_HP], s.objs[b + D.O_A])
			return gy + (MAG_CARRY_Y - gy) * mini(t, MAG_LIFT) / MAG_LIFT
		CR_CARRY:
			return MAG_CARRY_Y
		CR_REST:
			return MAG_CARRY_Y + (MAG_CRUISE_Y - MAG_CARRY_Y) * mini(t, MAG_REST) / MAG_REST
		CR_MISS:
			var gy := crane_grab_y(s, s.objs[b + D.O_HP], s.objs[b + D.O_A])
			return gy + (MAG_CRUISE_Y - gy) * mini(t, MAG_MISS) / MAG_MISS
	return MAG_CRUISE_Y

# ---- Tidewater Aquarium (everything from stage_timer and SimState.objs: rolls back for free) ----

## Ticks since the flood valve was last turned (this round), -1 never (or not this stage).
static func flood_ago(s: SimState) -> int:
	if s.stage_phase != PH_AQUA: return -1
	var b := AQUA_VALVE * D.O_SIZE
	if s.objs.size() < b + D.O_SIZE or s.objs[b + D.O_KIND] != D.OBJ_SWITCH: return -1
	var last: int = s.objs[b + D.O_LAST]
	return -1 if last < 0 else s.frame - last

## How full the hall is, 0 (dry) .. 1000 (the water at WATER_Y).
static func flood_level(s: SimState) -> int:
	var a := flood_ago(s)
	if a < FLOOD_GURGLE or a >= FLOOD_DRY_AT: return 0
	if a < FLOOD_FULL_AT: return (a - FLOOD_GURGLE) * 1000 / (FLOOD_FULL_AT - FLOOD_GURGLE)
	if a < FLOOD_DRAIN_AT: return 1000
	return 1000 - (a - FLOOD_DRAIN_AT) * 1000 / (FLOOD_DRY_AT - FLOOD_DRAIN_AT)

## The aquarium's flood: 0 dry, 1 gurgling (the warning), 2 rising, 3 full, 4 draining. (Not flood_state: the
## Foundry's molten flood.)
static func water_state(s: SimState) -> int:
	var a := flood_ago(s)
	if a < 0 or a >= FLOOD_DRY_AT: return 0
	if a < FLOOD_GURGLE: return 1
	if a < FLOOD_FULL_AT: return 2
	if a < FLOOD_DRAIN_AT: return 3
	return 4

## The water's surface right now (0: dry).
static func water_y(s: SimState) -> int:
	return WATER_Y * flood_level(s) / 1000

## Is the hall flooded enough to slow, float and carry people (at least half full)?
static func current_on(s: SimState) -> bool:
	return flood_level(s) >= 500

## Feet at y: wading (slower on the ground)?
static func wading(s: SimState, y: int) -> bool:
	return current_on(s) and water_y(s) - y >= WADE_DEPTH

## Feet at y: in the water or just over it (jumps float)?
static func floaty(s: SimState, y: int) -> bool:
	return current_on(s) and y < water_y(s) + FLOAT_H

## The current's push on a body standing on the floor at (x, z): [dx, dz] round the middle, counter-clockwise seen
## from above ([0, 0] while the hall isn't flooded).
static func current_push(s: SimState, x: int, z: int) -> Array:
	if not current_on(s): return [0, 0]
	var r := FX.isqrt(x * x + z * z)
	if r < 200: return [0, 0]
	var sp := CURRENT_SPEED if r >= CURRENT_R else CURRENT_SPEED * r / CURRENT_R
	return [-z * sp / r, x * sp / r]

## Geyser (pad entry e of the current layout): 0 still, 1 bubbling (the warning), 2 spouting.
static func geyser_state(s: SimState, e: Dictionary) -> int:
	if s.hazards == 0: return 0
	var cyc: int = e.get("cycle", 0)
	if cyc <= 0: return 0
	var t: int = (s.stage_timer + int(e.get("offset", 0))) % cyc
	var from: int = e.get("from", 0)
	if t >= from and t < int(e.get("to", cyc)): return 2
	if t >= from - GEYSER_WARN and t < from: return 1
	return 0

## Ticks till geyser entry e next spouts (0 while it does).
static func geyser_left(s: SimState, e: Dictionary) -> int:
	var cyc: int = maxi(int(e.get("cycle", 1)), 1)
	var t: int = (s.stage_timer + int(e.get("offset", 0))) % cyc
	var from: int = e.get("from", 0)
	if t >= from and t < int(e.get("to", cyc)): return 0
	return (from - t + cyc) % cyc

## Clam object i's place in its cycle (0 .. CLAM_EVERY - 1).
static func clam_t(s: SimState, i: int) -> int:
	var objs: Array = layout(s).get("objs", [])
	var off: int = int(objs[i].get("offset", 0)) if i >= 0 and i < objs.size() else 0
	return (s.stage_timer + off) % CLAM_EVERY

## Clam object i: CL_SHUT, CL_OPENING, CL_OPEN, CL_WARN or CL_SNAP (hazards off: shut).
static func clam_state(s: SimState, i: int) -> int:
	if s.hazards == 0: return CL_SHUT
	var t := clam_t(s, i)
	if t < CLAM_OPEN_AT or t >= CLAM_SHUT_AT: return CL_SHUT
	if t < CLAM_OPENED_AT: return CL_OPENING
	if t < CLAM_WARN_AT: return CL_OPEN
	if t < CLAM_SNAP_AT: return CL_WARN
	return CL_SNAP

## How open clam i is, 0 (shut) .. 1000 (wide open) (its top shell's swing, for the view and its block's top).
static func clam_open(s: SimState, i: int) -> int:
	if s.hazards == 0: return 0
	var t := clam_t(s, i)
	if t < CLAM_OPEN_AT or t >= CLAM_SHUT_AT: return 0
	if t < CLAM_OPENED_AT: return (t - CLAM_OPEN_AT) * 1000 / (CLAM_OPENED_AT - CLAM_OPEN_AT)
	if t < CLAM_SNAP_AT: return 1000
	return 1000 - (t - CLAM_SNAP_AT) * 1000 / (CLAM_SHUT_AT - CLAM_SNAP_AT)

## A clam block's top (platform kind 5): h shut, sinking to CLAM_LIP as it opens and rising back as it snaps.
static func clam_top(s: SimState, i: int, h: int) -> int:
	return h - (h - CLAM_LIP) * clam_open(s, i) / 1000

## Ticks till clam i next snaps shut (counting through its open time; a whole cycle's worth while it is shut).
static func clam_left(s: SimState, i: int) -> int:
	var t := clam_t(s, i)
	return (CLAM_SNAP_AT - t + CLAM_EVERY) % CLAM_EVERY

## Is a body with its middle at (x, z) (girth r: any of it counts, less a little) in clam i's mouth (its block)?
static func in_clam(s: SimState, i: int, x: int, z: int, r: int = 0) -> bool:
	var objs: Array = layout(s).get("objs", [])
	if i < 0 or i >= objs.size(): return false
	var p: Array = layout(s)["plats"][int(objs[i]["plat"])]
	var m := r / 3
	return x > p[0] - m and x < p[1] + m and z > p[2] - m and z < p[3] + m

## Tank object i's cracks for the view: 0 whole .. 3 about to go (from its hits left), 4 burst.
static func tank_cracks(s: SimState, i: int) -> int:
	if i < 0 or (i + 1) * D.O_SIZE > s.objs.size(): return 0
	var b := i * D.O_SIZE
	if s.objs[b + D.O_STATE] == 1: return 4
	var objs: Array = layout(s).get("objs", [])
	var hp0: int = int(objs[i].get("hp", 6)) if i < objs.size() else 6
	var hp: int = s.objs[b + D.O_HP]
	if hp >= hp0: return 0
	return clampi(1 + (hp0 - hp - 1) * 3 / maxi(hp0 - 1, 1), 1, 3)
