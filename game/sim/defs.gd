## Shared constants for the deterministic simulation.
## Units: distance in millimetres (1000 = 1 m), time in ticks (60 per second),
## velocity in mm per tick, angles 0..4095.
class_name D

const TICK_HZ := 60
const MAX_PLAYERS := 4

# ---- Input bits (one byte per player per tick) ----
const IN_UP := 1
const IN_DOWN := 2
const IN_LEFT := 4
const IN_RIGHT := 8
const IN_ATTACK := 16     # the one Attack button (like the original's)
const IN_PUNCH := 16      # (old name for Attack)
const IN_DISCARD := 32    # drop what you're holding (Attack + Action together does it too)
const IN_JUMP := 64
const IN_ACTION := 128

# ---- Fighter record layout (PackedInt32Array) ----
enum {
	F_ACTIVE, F_CHAR, F_TEAM,
	F_X, F_Y, F_Z, F_VX, F_VY, F_VZ,
	F_FACE,             # facing angle
	F_STATE, F_SFRAME,  # state id and frames spent in it
	F_MOVE,             # current move index into the fighter's move list (-1 none)
	F_HP, F_POW,        # life (0..HP_MAX), power gauge (0..POW_MAX)
	F_STONES,           # bitmask of held stones
	F_PC,               # >0 while Power Changed
	F_HITSTUN, F_INVULN, F_GROUNDED, F_AIRJUMPS,
	F_ITEM,             # held item slot index (-1 none)
	F_GRAB,             # grabbed fighter index (-1 none)
	F_HITMASK,          # bitmask of fighters already hit by current move
	F_BUFFER, F_BUFTIME,# buffered attack input and its remaining life
	F_PREVIN,           # last tick's input (for press detection)
	F_COMBO,            # hits landed in the current combo (for display/scaling)
	F_LASTHITBY,
	F_KOS,
	F_POLE,             # pole being swung on (-1 none)
	F_PANG,             # angle around that pole
	F_PDIR,             # swing direction (+1 / -1)
	F_POLECD,           # ticks before another pole can be grabbed
	F_DROP,             # ticks left of dropping through a walkway
	F_DROPY,            # height of the walkway being dropped through
	F_HITSTOP,          # freeze frames left after landing / taking a hit
	F_FROZEN,           # ticks left encased in ice (Frost Blade); the hitstun does the holding, this is for show
	F_BUFF,             # charm in effect: 0 none, 1 Wind Charm (faster), 2 Fury Charm (harder hits)
	F_BUFFT,            # ticks left on it
	F_CHAIN,            # light hits taken back to back (the stun-lock breaker, see Sim.CHAIN_MAX)
	F_CHAINT,           # ticks left in which another light hit still adds to F_CHAIN
	F_JUGGLE,           # times re-launched while already flying (the air-juggle cap, see Sim.JUGGLE_MAX)
	F_MASH,             # ticks of S_DOWN cut short by mashing buttons (see Sim.MASH_STEP / MASH_CAP)
	F_ROLL,             # 1 while the current S_GETUP is a wake-up roll (see Sim.ROLL_SPEED)
	F_START,            # this round's start: 0 nothing yet, 1 false start, 2 perfect start (see Sim.COUNT_GO)
	F_GHOST,            # 1 while a knocked-out fighter floats over the arena as a ghost (SimState.ghosts, see Sim._ghost_tick)
	F_GHOSTCD,          # ghost: ticks before it can drop another bomb (Sim.GHOST_COOLDOWN)
	F_LANDLAG,          # extra S_LAND ticks after landing out of an air attack that hit nobody (Sim.AIR_WHIFF_LAND)
	F_STONESAFE,        # ticks left in which a hit can't knock loose the stone just picked up (3+ fighter matches, Sim.STONE_SAFE)
	F_DODGECD,          # ticks before another sidestep may start (the SIDESTEP rule, Sim.DODGE_COOLDOWN)
	F_SIZE
}

# ---- Fighter states ----
enum {
	S_IDLE, S_RUN, S_JUMPSQUAT, S_AIR, S_LAND,
	S_ATTACK, S_HITSTUN, S_LAUNCHED, S_DOWN, S_GETUP,
	S_GRABBING, S_GRABBED, S_THROWN, S_PICKUP, S_THROW_ITEM,
	S_PCHANGE_IN, S_KO,
	S_POLE,             # swinging around a pole
	S_HELP,             # team play: out of life, calling for a partner's rescue
	S_HANG,             # hanging from the underside of a walkway (hand over hand with the stick)
	S_ZIP,              # riding a zip line (stage object OBJ_ZIP): F_POLE = its object index, F_PANG = mm along it, F_PDIR = +1 / -1
	S_MAGNET            # held up by a crane's magnet (stage object OBJ_CRANE) or shut in a clam (OBJ_CLAM): F_POLE = its object
	                    # index; placed by it, no control
}

# ---- Stones (3 Clobberstones) ----
enum { G_STATE, G_OWNER, G_X, G_Y, G_Z, G_VX, G_VY, G_VZ, G_TIMER, G_SIZE }
enum { GS_FREE, GS_HELD, GS_SPAWN_WAIT }
const STONE_COUNT := 3

# ---- Items ----
enum { I_KIND, I_STATE, I_OWNER, I_X, I_Y, I_Z, I_VX, I_VY, I_VZ, I_TIMER, I_USES, I_HP, I_SIZE }   # I_HP: hits left on breakable cargo
enum { IS_NONE, IS_GROUND, IS_HELD, IS_FLYING }

# ---- Interactive stage objects (SimState.objs: O_SIZE ints per object, in the order of the phase layout's "objs") ----
# O_KIND     OBJ_* below
# O_STATE    SWITCH 0 off / 1 on; BRIDGE 0 whole / 1 broken; PAD 1 while it can launch (its periodic window); ZIP 0;
#            DOOR 0 shut / 1 open (its platform gone) / 2 about to open (the warning; still shut);
#            CRANE its magnet's mode (Stage.CR_*: parked, hunting, charging, lifting, carrying, resting, missed);
#            TANK 0 whole / 1 burst (empty glass, refilling); CLAM its mode (Stage.CL_*, from the clock: shut, opening,
#            open, warning, snapping)
# O_HP       BRIDGE / TANK hits left before it breaks / bursts; CRANE the magnet's x (mm) (others 0)
# O_TIMER    SWITCH / PAD cooldown ticks; BRIDGE ticks until it is rebuilt (while broken); DOOR ticks left of its
#            warning / of being open; CRANE ticks spent in the current mode; TANK ticks until it is refilled (while
#            burst); CLAM ticks left of holding whoever it caught (0: nobody)
# O_OWNER    seat that last toggled / struck / was launched by / grabbed it (-1 nobody yet); DOOR: who threw its switch;
#            CRANE the seat the magnet is after (-1 none: its operator is its switch's O_OWNER); TANK who last cracked it;
#            CLAM how many it caught at its last snap
# O_A        per kind: BRIDGE / DOOR / TANK / CLAM its platform index in "plats"; ZIP its length in mm (those fixed for
#            the round); CRANE the magnet's z (mm); others 0
# O_LAST     SimState.frame of its last event (switch toggled, bridge broke or was rebuilt, pad launched, zip grabbed,
#            door began its warning / opened / shut, crane's magnet changed mode, tank burst or was refilled, clam
#            snapped shut); -1 none
enum { O_KIND, O_STATE, O_HP, O_TIMER, O_OWNER, O_A, O_LAST, O_SIZE }
const OBJ_SWITCH := 1
const OBJ_BRIDGE := 2
const OBJ_PAD := 3
const OBJ_ZIP := 4
const OBJ_DOOR := 5
const OBJ_CRANE := 6
const OBJ_TANK := 7
const OBJ_CLAM := 8
const OBJ_BUMPER := 9   # (2026-11-28, Clawtrap Arcade) O_HP: each seat's ticks left before it can bounce them again (7
						 #   bits a seat); O_OWNER: the seat it last bounced (-1 a loose thing); O_LAST: the frame of that
						 #   bounce

# ---- Hit result flags ----
const HF_KNOCKDOWN := 1
const HF_LAUNCH := 2
const HF_GRAB := 4
const HF_DROP_STONE := 8
