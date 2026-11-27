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
	S_HANG              # hanging from the underside of a walkway (hand over hand with the stick)
}

# ---- Stones (3 Clobberstones) ----
enum { G_STATE, G_OWNER, G_X, G_Y, G_Z, G_VX, G_VY, G_VZ, G_TIMER, G_SIZE }
enum { GS_FREE, GS_HELD, GS_SPAWN_WAIT }
const STONE_COUNT := 3

# ---- Items ----
enum { I_KIND, I_STATE, I_OWNER, I_X, I_Y, I_Z, I_VX, I_VY, I_VZ, I_TIMER, I_USES, I_HP, I_SIZE }   # I_HP: hits left on breakable cargo
enum { IS_NONE, IS_GROUND, IS_HELD, IS_FLYING }

# ---- Hit result flags ----
const HF_KNOCKDOWN := 1
const HF_LAUNCH := 2
const HF_GRAB := 4
const HF_DROP_STONE := 8
