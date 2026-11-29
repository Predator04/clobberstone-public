extends RefCounted
class_name Adventure
## ADVENTURE: a run-based single-player journey across the world's stages.
## Pick a fighter, then travel a seeded, branching map of ROWS nodes left to right: fights (1v1 to 1v3, sometimes with
## a mutator or a rule twist), elite fights, treasure, item shops, rest stops and events, with the Brass Colossus at
## BOSS_ROW and the Eclipse Idol (the Sun Idol under a rain of bombs) at the end. Same seed = same map.
##
## Carried from node to node: life (part of it comes back after a won fight), the run's coins, a pack of items (one is
## taken into each fight: a weapon starts in your hands, anything else lies beside you), relics (run-long buffs) and
## hearts (retries of a lost fight). Everything that touches a fight goes in as the fresh match's setup (apply_rules /
## apply_fighters: rules, mutators, starting life, starting item, stone, charm buff), never as view-side hacks, so the
## sim stays deterministic and replays hold.
##
## No scene dependencies: the map screen is view/adventure_map.gd; main.gd runs the fights (search "adventure").

enum { N_FIGHT, N_ELITE, N_TREASURE, N_SHOP, N_REST, N_EVENT, N_BOSS, N_FINAL }
const TYPE_NAMES := ["FIGHT", "ELITE FIGHT", "TREASURE", "ITEM SHOP", "REST", "EVENT", "BOSS", "FINAL BOSS"]
const TYPE_KEYS := ["fight", "elite", "treasure", "shop", "rest", "event", "boss", "final"]
const ROWS := 12
const BOSS_ROW := 5
const FINAL_ROW := 11
const START_HEARTS := 4          # (2 -> 3: a stand-in at 0.6 spent 1-2 in the first three fights; 3 -> 4 2026-11-04: tests/adventure_rate_probe.gd)
const PACK_SIZE := 3
const WIN_HEAL := 200            # life back after a won fight
const RETRY_LIFE := 0.5          # a heart spent: the fight again from at least this much life
const REST_HEAL := 0.4
const FIGHT_TIME := 180          # seconds a fight (sudden death after; still standing when it runs out = a win, see main.gd)
const SHORT_TIME := 60
# score (the Arcade's numbers, plus the journey)
const SCORE_PER_DMG := 10
const SCORE_PER_KO := 1000
const SCORE_WIN := 5000
const SCORE_PER_SEC := 50
const SCORE_NODE := 500
const SCORE_ELITE := 4000
const SCORE_COLOSSUS := 20000
const SCORE_IDOL := 40000
const SCORE_HEART := 5000
const SCORE_CLEAR := 25000

## Items: weapons start in your hands; the rest are put down beside you.
const WEAPONS := [Sim.IK_SWORD, Sim.IK_HAMMER, Sim.IK_SPEAR, Sim.IK_PISTOL, Sim.IK_SHOTGUN, Sim.IK_LAUNCHER,
	Sim.IK_FROSTBLADE, Sim.IK_UMBRELLA, Sim.IK_SHIELD, Sim.IK_BOOMERANG, Sim.IK_GUSTFAN, Sim.IK_GRAPPLE]
const BESIDE := [Sim.IK_BOMB, Sim.IK_FIREBOTTLE, Sim.IK_MINE, Sim.IK_SHACKLES, Sim.IK_WINDCHARM, Sim.IK_FURYCHARM, Sim.IK_SKATEBOARD,
	Sim.IK_PIE, Sim.IK_SPRINGBOOTS]
## The special items: never in shops, treasure or the road; only from the mixing bench (MIX_RECIPES). Held ones start
## in your hands like WEAPONS, the rest go beside you.
const SPECIAL_HELD := [Sim.IK_DRUM, Sim.IK_ROCKETHAMMER, Sim.IK_STORMBLADE]
const SPECIAL_BESIDE := [Sim.IK_MAGNET, Sim.IK_CYCLONEBOMB]
## Bench-made pack entries that aren't plain Sim kinds (pack entries are ints: a Sim.IK_* kind, or one of these):
## a TUNED item is kind + PLUS: the same item with twice the uses (it starts in your hands like its base kind); the
## Stone Shard and the Clobber Tonic are pack-only charges for one fight (apply_fighters: two Clobberstones held /
## Clobber Mode from the start). Never in shops, treasure or the road.
const PLUS := 100
const K_SHARD := 200
const K_TONIC := 201
const PACK_ONLY := [K_SHARD, K_TONIC]
const TUNED := [Sim.IK_SHOTGUN + PLUS, Sim.IK_HAMMER + PLUS, Sim.IK_LAUNCHER + PLUS, Sim.IK_SHIELD + PLUS,
	Sim.IK_BOOMERANG + PLUS, Sim.IK_SPEAR + PLUS]
## The mixing bench (every item shop has one): [id, a, b, out, hint]. Two pack items become one stronger one
## (the item workshop, inside the run). Found recipes are kept (Progress.adv_recipe_found) and shown in full
## from then on; the rest show their hint. a == b means two of the same. Some outputs mix again (Thunder Drum ->
## Storm Blade, Magnet -> Stone Shard).
const MIX_RECIPES := [
	["drum", Sim.IK_SHIELD, Sim.IK_BOMB, Sim.IK_DRUM, "Something to bang on + something that bangs"],
	["cyclone", Sim.IK_BOMB, Sim.IK_GUSTFAN, Sim.IK_CYCLONEBOMB, "Something that goes boom + something breezy"],
	["rhammer", Sim.IK_HAMMER, Sim.IK_LAUNCHER, Sim.IK_ROCKETHAMMER, "A heavy swing + a rocket"],
	["storm", Sim.IK_SWORD, Sim.IK_DRUM, Sim.IK_STORMBLADE, "A sharp edge + a clap of thunder"],
	["magnet", Sim.IK_SHACKLES, Sim.IK_GRAPPLE, Sim.IK_MAGNET, "Heavy iron + something that pulls"],
	["shotgun", Sim.IK_PISTOL, Sim.IK_PISTOL, Sim.IK_LAUNCHER, "Two of the same little gun"],   # (id kept: saves hold found ids)
	["springs", Sim.IK_SKATEBOARD, Sim.IK_WINDCHARM, Sim.IK_SPRINGBOOTS, "Wheels + a gust at your back"],
	["frost", Sim.IK_SWORD, Sim.IK_UMBRELLA, Sim.IK_FROSTBLADE, "A blade + something for bad weather"],
	["blunder", Sim.IK_SHOTGUN, Sim.IK_PISTOL, Sim.IK_SHOTGUN + PLUS, "A spread + a spare barrel"],
	["warhammer", Sim.IK_HAMMER, Sim.IK_SHACKLES, Sim.IK_HAMMER + PLUS, "A heavy swing + heavy iron"],
	["battery", Sim.IK_LAUNCHER, Sim.IK_LAUNCHER, Sim.IK_LAUNCHER + PLUS, "Two of the same rocket"],
	["tower", Sim.IK_SHIELD, Sim.IK_UMBRELLA, Sim.IK_SHIELD + PLUS, "Something to hide behind + something that opens wide"],
	["trusty", Sim.IK_BOOMERANG, Sim.IK_GUSTFAN, Sim.IK_BOOMERANG + PLUS, "Something that comes back + a wind to carry it"],
	["harpoon", Sim.IK_SPEAR, Sim.IK_GRAPPLE, Sim.IK_SPEAR + PLUS, "Long reach + a hook"],
	["shard", Sim.IK_MAGNET, Sim.IK_FIREBOTTLE, K_SHARD, "Something that pulls (mixed) + a spark"],
	["tonic", Sim.IK_WINDCHARM, Sim.IK_FURYCHARM, K_TONIC, "Two charms in one bottle"],
]
const MIX_FEE := 15
const PRICES := {Sim.IK_SWORD: 40, Sim.IK_HAMMER: 55, Sim.IK_SPEAR: 45, Sim.IK_PISTOL: 45, Sim.IK_SHOTGUN: 60,
	Sim.IK_LAUNCHER: 75, Sim.IK_FROSTBLADE: 60, Sim.IK_UMBRELLA: 30, Sim.IK_SHIELD: 40, Sim.IK_BOOMERANG: 45,
	Sim.IK_BOMB: 25, Sim.IK_FIREBOTTLE: 30, Sim.IK_MINE: 30, Sim.IK_SHACKLES: 30, Sim.IK_WINDCHARM: 35,
	Sim.IK_FURYCHARM: 45, Sim.IK_SKATEBOARD: 30, Sim.IK_GUSTFAN: 45, Sim.IK_GRAPPLE: 50, Sim.IK_PIE: 25, Sim.IK_SPRINGBOOTS: 35,
	Sim.IK_DRUM: 90, Sim.IK_ROCKETHAMMER: 110, Sim.IK_STORMBLADE: 120, Sim.IK_MAGNET: 90, Sim.IK_CYCLONEBOMB: 80,   # (specials: what they sell for)
	Sim.IK_SHOTGUN + PLUS: 110, Sim.IK_HAMMER + PLUS: 100, Sim.IK_LAUNCHER + PLUS: 140, Sim.IK_SHIELD + PLUS: 80,
	Sim.IK_BOOMERANG + PLUS: 85, Sim.IK_SPEAR + PLUS: 90, K_SHARD: 120, K_TONIC: 110}
const ITEM_NAMES := {Sim.IK_SWORD: "Sword", Sim.IK_HAMMER: "Hammer", Sim.IK_SPEAR: "Spear", Sim.IK_PISTOL: "Pistol",
	Sim.IK_SHOTGUN: "Shotgun", Sim.IK_LAUNCHER: "Rocket Launcher", Sim.IK_FROSTBLADE: "Frost Blade",
	Sim.IK_UMBRELLA: "Umbrella", Sim.IK_SHIELD: "Shield", Sim.IK_BOOMERANG: "Boomerang", Sim.IK_BOMB: "Bomb",
	Sim.IK_FIREBOTTLE: "Fire Bottle", Sim.IK_MINE: "Mine", Sim.IK_SHACKLES: "Shackles", Sim.IK_WINDCHARM: "Wind Charm",
	Sim.IK_FURYCHARM: "Fury Charm", Sim.IK_SKATEBOARD: "Skateboard", Sim.IK_GUSTFAN: "Gust Fan", Sim.IK_GRAPPLE: "Grapple Hook",
	Sim.IK_PIE: "Cream Pie", Sim.IK_SPRINGBOOTS: "Spring Boots", Sim.IK_DRUM: "Thunder Drum", Sim.IK_ROCKETHAMMER: "Rocket Hammer",
	Sim.IK_STORMBLADE: "Storm Blade", Sim.IK_MAGNET: "Magnet", Sim.IK_CYCLONEBOMB: "Cyclone Bomb",
	Sim.IK_SHOTGUN + PLUS: "Blunderbuss", Sim.IK_HAMMER + PLUS: "War Hammer", Sim.IK_LAUNCHER + PLUS: "Rocket Battery",
	Sim.IK_SHIELD + PLUS: "Tower Shield", Sim.IK_BOOMERANG + PLUS: "Trusty Boomerang", Sim.IK_SPEAR + PLUS: "Harpoon Spear",
	K_SHARD: "Stone Shard", K_TONIC: "Clobber Tonic"}
const ITEM_TIPS := {Sim.IK_SWORD: "Quick slashes, 30 swings.", Sim.IK_HAMMER: "Slow, huge knockback.",
	Sim.IK_SPEAR: "Long reach.", Sim.IK_PISTOL: "Six shots at range.", Sim.IK_SHOTGUN: "A close-range spread.",
	Sim.IK_LAUNCHER: "Three rockets that blow up.", Sim.IK_FROSTBLADE: "Slashes freeze foes in ice.",
	Sim.IK_UMBRELLA: "Swing it, or glide down with it.", Sim.IK_SHIELD: "Blocks eight hits from the front.",
	Sim.IK_BOOMERANG: "Throw it, and it comes back.", Sim.IK_BOMB: "Throw it before the fuse runs out.",
	Sim.IK_FIREBOTTLE: "Leaves a burning patch.", Sim.IK_MINE: "Lay it and wait.", Sim.IK_SHACKLES: "Weighs a foe down.",
	Sim.IK_WINDCHARM: "Pick it up: run faster for a while.", Sim.IK_FURYCHARM: "Pick it up: hit harder for a while.",
	Sim.IK_SKATEBOARD: "Pick it up: roll along fast.", Sim.IK_GUSTFAN: "Blow foes, items and stones away.",
	Sim.IK_GRAPPLE: "Reel a foe right up to you.", Sim.IK_PIE: "Splat: staggers and blinds a foe.",
	Sim.IK_SPRINGBOOTS: "Pick them up: jump much higher.", Sim.IK_DRUM: "Beat it: stuns everyone around you.",
	Sim.IK_ROCKETHAMMER: "A rocket-driven charging swing.", Sim.IK_STORMBLADE: "Slashes zap; the third throws lightning.",
	Sim.IK_MAGNET: "Pick it up: loose stones and items fly to you.", Sim.IK_CYCLONEBOMB: "A whirlwind drags them in, then it blows.",
	Sim.IK_SHOTGUN + PLUS: "A Shotgun with twice the shells.", Sim.IK_HAMMER + PLUS: "A Hammer with twice the swings.",
	Sim.IK_LAUNCHER + PLUS: "A Rocket Launcher with six rockets.", Sim.IK_SHIELD + PLUS: "A Shield that blocks sixteen hits.",
	Sim.IK_BOOMERANG + PLUS: "A Boomerang good for ten throws.", Sim.IK_SPEAR + PLUS: "A Spear with twice the thrusts.",
	K_SHARD: "Start the fight holding two Clobberstones: grab the third for Clobber Mode.",
	K_TONIC: "Drink it at the bell: start the fight in Clobber Mode."}
const MEAL_PRICE := 40
const MEAL_HEAL := 350
const RELIC_PRICE := 110

## Relics: [id, name, what it does]. Their fight effects are applied in apply_fighters (sim setup only).
const RELICS := [
	["lodestone", "Lodestone", "Start every fight holding a Clobberstone."],
	["wind_boots", "Wind Boots", "Start every fight with the Wind Charm's speed."],
	["fury_band", "Fury Band", "Start every fight with the Fury Charm's power."],
	["hearty", "Hearty Meals", "A won fight gives back 200 more life."],
	["lucky_coin", "Lucky Coin", "Half as many coins again from fights."],
	["big_pack", "Big Backpack", "Carry 4 items instead of 3."],
	["haggler", "Haggler's Ring", "Shop prices a quarter off."],
	["phoenix", "Phoenix Feather", "One more heart, right away."],
	["quartermaster", "Quartermaster", "A spare weapon lies beside you in every fight."],
	["first_aid", "First Aid Kit", "Resting heals you to full."],
	["tinker_kit", "Tinker's Kit", "Mixing at the bench is free."],
	["iron_stomach", "Iron Stomach", "250 more life, right away and for good."],
	["treasure_map", "Treasure Map", "Treasure piles hold twice the coins."],
	["pickpocket", "Pickpocket's Glove", "15 more coins for every KO."],
	["second_wind", "Second Wind", "A heart spent puts you back in at full life."],
	# trade-offs (2026-11-04): each one costs something
	["stone_heart", "Stone Heart", "Start every fight holding two Clobberstones, but 200 less life for good."],
	["gem_purse", "Gem Purse", "40 coins every time you go into Clobber Mode in a fight."],
	["alchemist", "Alchemist's Apron", "Every mix pays you 30 coins, but shop items cost 10 more."],
	["glass_cannon", "Glass Cannon", "The Fury Charm's power all fight long, but 300 less life for good."],
	["bounty_board", "Bounty Board", "Ordinary fights pay double coins, but have one more foe."],
	["pack_rat", "Pack Rat", "Every won fight finds an item for your pack, but gives back 100 less life."],
]
## The newer relics borrow an older relic's picture (no new art), tinted so they read apart: id -> [picture id, tint].
const RELIC_PICS := {"stone_heart": ["lodestone", Color(1.0, 0.55, 0.6)], "gem_purse": ["lucky_coin", Color(0.6, 1.0, 0.9)],
	"alchemist": ["tinker_kit", Color(0.8, 0.65, 1.0)], "glass_cannon": ["fury_band", Color(0.65, 0.9, 1.0)],
	"bounty_board": ["treasure_map", Color(1.0, 0.7, 0.45)], "pack_rat": ["big_pack", Color(0.7, 1.0, 0.6)]}
const RELIC_BUFF_TICKS := 720   # (+ the countdown) the boots' / band's charm at the start of a fight
const STONE_HEART_LIFE := 200
const GLASS_LIFE := 300
const GEM_COINS := 40
const ALCHEMIST_PAY := 30
const ALCHEMIST_MARKUP := 10
const PACK_RAT_LESS := 100

## Starting kits (the run's first screen: one of three, drawn from the seed): [id, name, what you get, relics, items,
## coins, hearts, locked until the first Adventure clear].
const KITS := [
	["scrapper", "THE SCRAPPER", "A Hammer and Shackles (a War Hammer at the first bench) and 30 coins.", [], [Sim.IK_HAMMER, Sim.IK_SHACKLES], 30, 0, false],
	["merchant", "THE MERCHANT", "150 coins and the Haggler's Ring.", ["haggler"], [], 150, 0, false],
	["tinkerer", "THE TINKERER", "The Tinker's Kit, a Shield and a Bomb (a free Thunder Drum at the first bench).", ["tinker_kit"], [Sim.IK_SHIELD, Sim.IK_BOMB], 0, 0, false],
	["survivor", "THE SURVIVOR", "One more heart, and the First Aid Kit.", ["first_aid"], [], 0, 1, false],
	["gambler", "THE GAMBLER", "The Bounty Board and the Lucky Coin: big pay, more foes.", ["bounty_board", "lucky_coin"], [], 0, 0, false],
	["scavenger", "THE SCAVENGER", "The Pack Rat and the Big Backpack: an item after every win.", ["pack_rat", "big_pack"], [], 0, 0, false],
	["stonecaller", "THE STONECALLER", "The Lodestone and the Stone Heart: every fight starts in Clobber Mode, but 200 less life.", ["lodestone", "stone_heart"], [], 0, 0, true],
	["daredevil", "THE DAREDEVIL", "The Glass Cannon, the Wind Boots and a Clobber Tonic.", ["glass_cannon", "wind_boots"], [K_TONIC], 0, 0, true],
]
## Heroic Journey (opens after the first clear): tougher CPUs, a heart less, half as much score again at the end.
const HEROIC_LEVEL := 0.08
const HEROIC_SCORE := 1.5

## Act themes: each half of the map is one (drawn from the seed, never the same twice in a run): [key, name, its
## stages (most of its fights are there), its favourite twist]. Bosses keep their own stages.
const THEMES := [
	["iron", "THE IRON ROAD", [1, 3], "turbo"],
	["coast", "THE STORMY COAST", [4, 0], "frenzy"],
	["frost", "THE FROZEN PASS", [6, 0], "blades"],
	["sands", "THE SUNSCORCH SANDS", [5, 3], "bombs"],
	["midway", "THE NEON MIDWAY", [7, 2], "big_heads"],
	["skies", "THE HIGH WINDS", [0, 4], "low_gravity"],
	["rails", "THE RAIL LINE", [8, 3], "turbo"],
	["manor", "THE HAUNTED HALLS", [9, 2], "low_gravity"],
	["canopy", "THE TREETOP TRAIL", [10, 5], "frenzy"],
	["scrap", "THE SCRAP HEAP", [11, 1], "bombs"],
	["aqua", "THE DEEP BLUE", [12, 4], "low_gravity"],
]
const THEME_STAGE_ODDS := 0.75
const THEME_TWIST_ODDS := 0.4

## CPUs go easy on ganging up on you (CpuBot.shy_of, the Arcade's lever): percent by row; elites a step less shy.
const SHY_EARLY := 300
const SHY_MID := 280
const SHY_LATE := 250
const SHY_ELITE := 40
## Your CPU ally in the two boss fights (was 0.72; tests/adventure_rate_probe.gd: the Colossus ended 8 of 24 runs at
## 0.55). The Arcade Remix's ally is 0.85 too. Beating the Colossus also gives a heart back (fight_won).
const BOSS_ALLY_LEVEL := 0.85
## The bosses start at this much of their life in an Adventure, and you go in at full life (apply_fighters).
const BOSS_HP_SCALE := 0.7

## Rule twists for fights: [key, label, tip, mutator mask, items rate (-1 keep), item mask (-1 keep), time (0 keep)].
const TWISTS := [
	["low_gravity", "LOW GRAVITY", "Jumps float and falls are slow.", Sim.MUT_LOW_GRAVITY, -1, -1, 0],
	["turbo", "TURBO", "Everyone moves faster.", Sim.MUT_TURBO, -1, -1, 0],
	["bombs", "BOMBS ONLY", "Every item drop is a bomb.", Sim.MUT_BOMBS_ONLY, 3, -1, 0],
	["big_heads", "BIG HEADS", "Everyone's head is huge.", Sim.MUT_BIG_HEADS, -1, -1, 0],
	["frenzy", "ITEM FRENZY", "Items rain down all fight.", 0, 3, -1, 0],
	["blades", "BLADES ONLY", "Lots of items, and all of them blades.", 0, 3, 1, 0],
	["guns", "GUNS ONLY", "Lots of items, and all of them guns.", 0, 3, 2, 0],
	["bare", "BARE KNUCKLES", "No items at all: fists only.", 0, 0, -1, 0],
	["clock", "BEAT THE CLOCK", "One minute, then sudden death.", 0, -1, -1, SHORT_TIME],
	["clobber", "ALWAYS CLOBBER", "Everyone is in Clobber Mode all fight.", Sim.MUT_CLOBBER_ALWAYS, -1, -1, 0],
]
const ELITE_ONLY_TWISTS := ["clobber"]

## Events: [title, text, [[option label, option tip], ...]] (resolve_event does the effects).
const EVENTS := [
	["THE ROPE BRIDGE", "A rickety bridge over a gorge: a short cut to a chest on the far side.",
		[["CROSS IT", "Most likely 70 coins. Or a fall: lose 150 life (but grab 20 coins)."], ["GO AROUND", "Safe, and nothing gained."]]],
	["THE FORTUNE TELLER", "\"Cross my palm with 50 coins, and the stones will show you a relic.\"",
		[["PAY 50 COINS", "A random relic."], ["NO THANKS", "Keep your coins."]]],
	["THE MYSTERY BOX", "A merchant in a hurry sells a sealed crate for 25 coins.",
		[["BUY IT", "An item for your pack. Probably."], ["LEAVE IT", "Keep your coins."]]],
	["THE WOUNDED TRAVELLER", "A fighter limps along the road. Share your supplies?",
		[["HELP (150 LIFE)", "Lose 150 life, gain a heart (a retry)."], ["WALK ON", "Nothing happens."]]],
	["THE GAMBLING DEN", "Double or nothing on the toss of a coin. The stake: 40 coins.",
		[["BET 40 COINS", "Half the time +40, half the time -40."], ["WALK AWAY", "Keep your coins."]]],
	["THE OLD DOJO", "A master offers a hard lesson, and a gift for the one who survives it.",
		[["SPAR (200 LIFE)", "Lose 200 life, gain a random relic."], ["BOW AND LEAVE", "Nothing happens."]]],
	["THE CURSED IDOL", "A gold idol hums on a plinth. Whoever takes it is followed...",
		[["TAKE IT", "+120 coins, but your next fight has one more foe."], ["LEAVE IT", "Nothing happens."]]],
	["THE HOT SPRING", "Steam rises from a pool in the rocks.",
		[["BATHE", "Get back 300 life."], ["BOTTLE THE WATER", "Sell it on: +45 coins."]]],
	["THE TRAVELLING TINKER", "\"Give me two of your things and I'll make you something special. No promises what!\"",
		[["HAND OVER TWO", "Two of your pack items (the oldest ordinary ones) become one special item."], ["NO THANKS", "Keep your things."]]],
	["THE STONE SHRINE", "A Clobberstone glows in a shrine. The keeper wants an offering.",
		[["OFFER 60 COINS", "Start your next fight holding a stone."], ["PRAY AND LEAVE", "Get back 100 life."]]],
	["THE ARENA BOOKIE", "\"Fancy a wager on yourself? Win your next fight without spending a heart.\"",
		[["BET 50 COINS", "Win it heart-free: +100 coins. Spend a heart: the stake's gone."], ["NO BET", "Keep your coins."]]],
	# 2026-11-04: three-way choices, stones and the bench
	["THE STONE MERCHANT", "A trader with a sack of glowing shards. \"Fresh from the mountain. Or I'll buy, if you're selling.\"",
		[["BUY A SHARD (70)", "A Stone Shard for your pack: start a fight holding two Clobberstones."],
		["SELL AN ITEM", "Sell the newest item in your pack for its full price, plus 15."], ["MOVE ON", "Nothing happens."]]],
	["THE ALCHEMIST'S CART", "Flasks bubble and rattle on a cart. \"Recipes! Tonics! Secrets! All cheap!\"",
		[["BUY A SECRET (30)", "Learn a mixing recipe you haven't found yet, for good."],
		["BUY A TONIC (80)", "A Clobber Tonic for your pack: start a fight in Clobber Mode."], ["NO THANKS", "Keep your coins."]]],
	["THE CHAMPION'S CHALLENGE", "A masked champion bars the road. \"Fists only, next fight. Win, and choose a prize.\"",
		[["ACCEPT", "Your next fight is BARE KNUCKLES (no items at all). Win it to choose a relic."], ["DECLINE", "Nothing happens."]]],
	["THE STORM ALTAR", "Lightning crackles over an old altar of three stones.",
		[["CALL THE STORM", "Your next fight: everyone in Clobber Mode all fight, and it pays double coins."],
		["TAKE A SPARK (150 LIFE)", "Lose 150 life; a Clobber Tonic for your pack."], ["WALK ON", "Nothing happens."]]],
]
## The newer events borrow a picture (no new art): title -> res path.
const EVENT_PICS := {"THE STONE MERCHANT": "res://assets/adventure/relic_lodestone.png",
	"THE ALCHEMIST'S CART": "res://assets/adventure/relic_tinker_kit.png",
	"THE CHAMPION'S CHALLENGE": "res://assets/twists/twist_bare.png", "THE STORM ALTAR": "res://assets/twists/twist_clobber.png"}
const E_MERCHANT := 11
const E_ALCHEMIST := 12
const E_CHAMPION := 13
const E_ALTAR := 14
const SHARD_PRICE := 70
const SECRET_PRICE := 30
const TONIC_PRICE := 80
const SPARK_LIFE := 150

var seed := 0
var p1_char := 0
var ally_char := 1               # the CPU ally for the boss fights
var nodes: Array = []            # per node: Dictionary (see _make_node)
var rows: Array = []             # per row: Array of node ids
var at := -1                     # the node you're on (-1 = not set off yet)
var path: Array = []             # node ids entered, in order
var hp := 1000
var hp_max := 1000
var coins := 0
var coins_earned := 0
var coins_spent := 0
var pack: Array = []             # Sim.IK_* kinds
var relics: Array = []           # relic ids
var hearts := START_HEARTS
var score := 0
var fights_won := 0
var elites_won := 0
var kos := 0
var dmg := 0
var fight_ticks := 0
var items_found := 0
var cleared_nodes := 0
var curse := 0                   # extra foes in the next fight (the Cursed Idol)
var fight_item := -1             # the pack item taken into the current fight (kept for a retry)
var shrine_stone := false        # the Stone Shrine: the next fight starts holding a stone
var bet := 0                     # the Arena Bookie: coins staked on winning the next fight without spending a heart
var bet_heart := false           # a heart was spent during the bet's fight
var mixes := 0                   # items made at the bench / by the tinker this run
var kit := ""                    # the starting kit chosen ("" = not yet: the start screen is up)
var heroic := false              # Heroic Journey (tougher CPUs, a heart less, more score)
var themes: Array = []           # the two acts' THEMES indexes
var next_twist := ""             # an event's rule twist for your next ordinary / elite fight (the Champion, the Altar)
var next_pay := 1                # that fight's coins multiplier (the Storm Altar)
var next_relic := false          # that fight, won, offers a relic (the Champion)
var learned: Array = []          # recipes the Alchemist told you this run (the map makes them known for good)
var known_fn := Callable()       # recipe id -> known for good? (the map: Progress.adv_recipe_known); unset = none known
var pcs := 0                     # times P1 went into Clobber Mode in Adventure fights this run
var fight_pcs := 0               # ... in the current fight
var _pc_was := 0
var over := false
var cleared := false
var start_msec := 0
var end_msec := 0
var log_lines: Array = []

static func relic_def(id: String) -> Array:
	for r in RELICS:
		if r[0] == id: return r
	return [id, id.capitalize(), ""]

static func item_name(k: int) -> String:
	return str(ITEM_NAMES.get(k, "Item"))

static func item_tip(k: int) -> String:
	if PACK_ONLY.has(k): return TranslationServer.translate(str(ITEM_TIPS.get(k, "")))
	var where := TranslationServer.translate("Starts in your hands.") if is_held(k) else TranslationServer.translate("Lies beside you at the start.")
	return "%s %s" % [TranslationServer.translate(str(ITEM_TIPS.get(k, ""))), where]

## The Sim kind a pack entry spawns as (a tuned item: its base kind; a pack-only charge: IK_NONE).
static func base_kind(k: int) -> int:
	if PACK_ONLY.has(k): return Sim.IK_NONE
	return k - PLUS if k >= PLUS else k

## Does this pack entry start in your hands (a weapon, a held special, a tuned weapon)?
static func is_held(k: int) -> bool:
	var b := base_kind(k)
	return WEAPONS.has(b) or SPECIAL_HELD.has(b)

## A plain item from the shops / road (not a special, a tuned item or a pack-only charge).
static func is_ordinary(k: int) -> bool:
	return WEAPONS.has(k) or BESIDE.has(k)

## Something only the bench / the tinker / an event makes.
static func is_special(k: int) -> bool:
	return SPECIAL_HELD.has(k) or SPECIAL_BESIDE.has(k) or TUNED.has(k) or PACK_ONLY.has(k)

static func kit_def(id: String) -> Array:
	for k in KITS:
		if k[0] == id: return k
	return []

static func theme_def(i: int) -> Array:
	return THEMES[clampi(i, 0, THEMES.size() - 1)]

static func twist_def(key: String) -> Array:
	for tw in TWISTS:
		if tw[0] == key: return tw
	return []

## The Sim's name for an item kind (Sim.ITEM_NAMES, from the items code) or "" when the sim has no such table yet.
static func kind_name(k: int) -> String:
	var cm: Dictionary = (Sim as Script).get_script_constant_map()
	if not cm.has("ITEM_NAMES"): return ""
	var names: Variant = cm["ITEM_NAMES"]
	if names is Array and k >= 0 and k < (names as Array).size(): return str((names as Array)[k])
	if names is Dictionary: return str((names as Dictionary).get(k, ""))
	return ""

## Does the Progress script have this static function yet (other developers add API as they go)?
static func progress_has(fn: String) -> bool:
	for m in (Progress as Script).get_script_method_list():
		if str(m.get("name", "")) == fn: return true
	return false

# ------------------------------------------------------------------ map generation

func _init(run_seed: int = 0, fighter: int = 0) -> void:
	seed = run_seed if run_seed > 0 else (randi() % 999999) + 1
	p1_char = fighter
	FighterDB.ensure_loaded()
	if p1_char >= 0 and p1_char < FighterDB.defs.size(): hp_max = int(FighterDB.defs[p1_char].get("hp", 1000))
	hp = hp_max
	start_msec = Time.get_ticks_msec()
	var tr_ := _rng("themes")   # (its own generator: the acts don't shift the map's other draws)
	var a1 := tr_.randi() % THEMES.size()
	var a2 := (a1 + 1 + tr_.randi() % (THEMES.size() - 1)) % THEMES.size()
	themes = [a1, a2]
	_generate()

## The act (0: the road to the Colossus, 1: to the Sun Idol) a map row is in.
static func act_of(row: int) -> int:
	return 0 if row <= BOSS_ROW else 1

func theme_name(act: int) -> String:
	return str(theme_def(int(themes[clampi(act, 0, 1)]))[1])

# ------------------------------------------------------------------ the start: a kit, Heroic

## The three starting kits on offer (the same for the same seed). unlocked: the first clear's two extra kits join.
func start_offer(unlocked: bool) -> Array:
	var pool: Array = []
	for k in KITS:
		if unlocked or not bool(k[7]): pool.append(str(k[0]))
	var r := _rng("kits")
	var out: Array = []
	while out.size() < 3 and not pool.is_empty(): out.append(pool.pop_at(r.randi() % pool.size()))
	return out

## Set off with a kit: its relics, items, coins and hearts (start coins aren't "earned": no score for them).
func choose_kit(id: String) -> void:
	if kit != "": return
	var k := kit_def(id)
	kit = id if not k.is_empty() else "none"
	if k.is_empty(): return
	for rid in k[3]: add_relic(str(rid))
	for it in k[4]:
		if not pack_full(): pack.append(int(it))
	coins += int(k[5])
	hearts += int(k[6])
	_say("Kit: " + str(k[1]))

func set_heroic(on: bool) -> void:
	if on == heroic: return
	heroic = on
	hearts += -1 if on else 1

## A random number generator for one purpose, the same for the same seed (and node), whatever happened before.
func _rng(salt: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("clobber-adventure-%d-%s" % [seed, salt])
	return r

func _pick_weighted(r: RandomNumberGenerator, weights: Dictionary) -> int:
	var total := 0
	for k in weights: total += int(weights[k])
	var x := r.randi() % maxi(total, 1)
	for k in weights:
		x -= int(weights[k])
		if x < 0: return int(k)
	return N_FIGHT

func _generate() -> void:
	var r := _rng("map")
	nodes.clear()
	rows.clear()
	var n_roster := FighterDB.defs.size()
	ally_char = (p1_char + 1 + r.randi() % maxi(n_roster - 1, 1)) % maxi(n_roster, 1)
	for row in ROWS:
		var count := 1
		if row == BOSS_ROW or row == FINAL_ROW or row == 0: count = 1
		elif row == FINAL_ROW - 1: count = 2 + (1 if r.randf() < 0.4 else 0)
		else: count = 2 + (1 if r.randf() < 0.6 else 0)
		var ids: Array = []
		for c in count:
			var type := N_FIGHT
			if row == 0: type = N_FIGHT
			elif row == BOSS_ROW: type = N_BOSS
			elif row == FINAL_ROW: type = N_FINAL
			elif row == FINAL_ROW - 1: type = [N_REST, N_SHOP, N_EVENT][c]
			elif row == 1: type = _pick_weighted(r, {N_FIGHT: 45, N_TREASURE: 20, N_EVENT: 20, N_SHOP: 15})
			elif row == BOSS_ROW + 1: type = _pick_weighted(r, {N_TREASURE: 35, N_EVENT: 30, N_SHOP: 20, N_FIGHT: 15})
			else: type = _pick_weighted(r, {N_FIGHT: 36, N_ELITE: 14 if row < BOSS_ROW else 20, N_TREASURE: 12, N_EVENT: 18, N_SHOP: 10, N_REST: 10})
			var id := nodes.size()
			nodes.append(_make_node(id, row, c, type))
			ids.append(id)
		rows.append(ids)
	# at least three fights a half (then the shop / rest guarantees, below)
	for half in [range(1, BOSS_ROW), range(BOSS_ROW + 1, FINAL_ROW - 1)]:
		var fights := 0
		for row in half:
			for id in rows[row]:
				if nodes[id]["type"] in [N_FIGHT, N_ELITE]: fights += 1
		var tries := 0
		while fights < 3 and tries < 20:
			tries += 1
			var row2: int = half[r.randi() % half.size()]
			var id2: int = rows[row2][r.randi() % rows[row2].size()]
			if nodes[id2]["type"] in [N_FIGHT, N_ELITE, N_SHOP]: continue
			_retype(id2, N_FIGHT)
			fights += 1
	# links: each node to the nearest one(s) in the next row; every node reachable
	for row in ROWS - 1:
		var a: Array = rows[row]
		var b: Array = rows[row + 1]
		for i in a.size():
			var pi := (i + 0.5) / a.size()
			var near := 0
			for j in b.size():
				if absf((j + 0.5) / b.size() - pi) < absf((near + 0.5) / b.size() - pi): near = j
			_link(a[i], b[near])
			# sometimes a second road, to a neighbour
			if b.size() > 1 and r.randf() < 0.45:
				var other := near + (1 if r.randf() < 0.5 else -1)
				if other >= 0 and other < b.size(): _link(a[i], b[other])
		for j in b.size():
			var has_in := false
			for i in a.size():
				if (nodes[a[i]]["links"] as Array).has(b[j]): has_in = true
			if not has_in:
				var qj := (j + 0.5) / b.size()
				var near_i := 0
				for i in a.size():
					if absf((i + 0.5) / a.size() - qj) < absf((near_i + 0.5) / a.size() - qj): near_i = i
				_link(a[near_i], b[j])
	# two neighbouring nodes of the same kind in a row read badly: vary the second
	for row in range(1, ROWS - 1):
		var ids2: Array = rows[row]
		for k in range(1, ids2.size()):
			if nodes[ids2[k]]["type"] == nodes[ids2[k - 1]]["type"] and nodes[ids2[k]]["type"] in [N_TREASURE, N_EVENT, N_REST]:
				_retype(ids2[k], N_FIGHT)
	# guarantees: a rest or shop just before the Colossus, and a shop somewhere on each half
	_ensure_type(BOSS_ROW - 1, [N_REST, N_SHOP], N_REST, r)
	_ensure_type_in(range(1, BOSS_ROW), N_SHOP, BOSS_ROW - 2, r)
	_ensure_type_in(range(BOSS_ROW + 1, FINAL_ROW - 1), N_SHOP, FINAL_ROW - 3, r)

func _link(a: int, b: int) -> void:
	var l: Array = nodes[a]["links"]
	if not l.has(b):
		l.append(b)
		l.sort_custom(func(x, y): return int(nodes[x]["col"]) < int(nodes[y]["col"]))

func _ensure_type(row: int, ok: Array, want: int, r: RandomNumberGenerator) -> void:
	for id in rows[row]:
		if nodes[id]["type"] in ok: return
	_retype(rows[row][r.randi() % rows[row].size()], want)

func _ensure_type_in(row_range: Array, type: int, fallback_row: int, r: RandomNumberGenerator) -> void:
	for row in row_range:
		for id in rows[row]:
			if nodes[id]["type"] == type: return
	_retype(rows[fallback_row][r.randi() % rows[fallback_row].size()], type)

func _retype(id: int, type: int) -> void:
	var n: Dictionary = nodes[id]
	var fresh := _make_node(id, int(n["row"]), int(n["col"]), type)
	fresh["links"] = n["links"]
	nodes[id] = fresh

## One node. Fights get their stage, foes, CPU level and twist here, from the node's own generator.
func _make_node(id: int, row: int, col: int, type: int) -> Dictionary:
	var r := _rng("node-%d-%d-%d" % [row, col, type])
	var n := {"id": id, "row": row, "col": col, "type": type, "links": [], "stage": -1, "foes": [], "level": 0.0,
		"twist": "", "event": -1, "done": false}
	var nf := FighterDB.defs.size()
	match type:
		N_FIGHT, N_ELITE:
			n["stage"] = r.randi() % Stage.STAGES.size()
			var th := theme_def(int(themes[act_of(row)])) if themes.size() == 2 else []
			if not th.is_empty() and r.randf() < THEME_STAGE_ODDS:   # (the act's own stages, mostly)
				var ts: Array = th[2]
				n["stage"] = int(ts[r.randi() % ts.size()])
			var count := 1
			if row <= 1: count = 1 + (1 if row == 1 and r.randf() < 0.4 else 0)
			elif row <= 4: count = 2
			elif row <= 7: count = 2 + (1 if r.randf() < 0.5 else 0)
			else: count = 3
			if type == N_ELITE: count = mini(count + 1, 3)
			var taken := [p1_char]
			var foes: Array = []
			for k in count:
				var c := r.randi() % maxi(nf, 1)
				for tries in nf:
					if not taken.has(c) or nf <= 4: break
					c = (c + 1) % nf
				taken.append(c)
				foes.append(c)
			n["foes"] = foes
			n["level"] = clampf(0.2 + row * 0.04 + (0.12 if type == N_ELITE else 0.0) - (0.05 if count >= 3 else 0.0), 0.15, 0.9)
			var twist_odds := 1.0 if type == N_ELITE else (0.0 if row < 2 else 0.35)
			if r.randf() < twist_odds:
				var pool: Array = []
				for tw in TWISTS:
					if type != N_ELITE and ELITE_ONLY_TWISTS.has(tw[0]): continue
					pool.append(tw[0])
				n["twist"] = pool[r.randi() % pool.size()]
				if not th.is_empty() and r.randf() < THEME_TWIST_ODDS: n["twist"] = str(th[3])   # (the act's favourite)
		N_BOSS:
			n["stage"] = 2   # Clocktower Square (main.gd's BOSS_STAGE_ID)
		N_FINAL:
			n["stage"] = 5   # Sunscorch Ruins (IDOL_STAGE_ID)
			n["twist"] = "bombs"
		N_EVENT:
			n["event"] = r.randi() % EVENTS.size()
	return n

## A short text of the whole map (tests compare two of them for the same seed).
func signature() -> String:
	var parts := PackedStringArray([str(themes)])
	for n in nodes:
		parts.append("%d:%d/%d:%s:%d:%s:%s:%d:%s" % [int(n["id"]), int(n["row"]), int(n["col"]), TYPE_KEYS[int(n["type"])],
			int(n["stage"]), str(n["foes"]), str(n["twist"]), int(n["event"]), str(n["links"])])
	return "|".join(parts)

# ------------------------------------------------------------------ the journey

func choices() -> Array:
	if over: return []
	if at < 0: return (rows[0] as Array).duplicate()
	if not bool(nodes[at]["done"]): return []
	return (nodes[at]["links"] as Array).duplicate()

func node() -> Dictionary:
	return nodes[at] if at >= 0 else {}

func is_fight(id: int = -2) -> bool:
	var i := at if id == -2 else id
	if i < 0 or i >= nodes.size(): return false
	return int(nodes[i]["type"]) in [N_FIGHT, N_ELITE, N_BOSS, N_FINAL]

func pack_size() -> int:
	return PACK_SIZE + (1 if relics.has("big_pack") else 0)

func pack_full() -> bool:
	return pack.size() >= pack_size()

func elapsed_msec() -> int:
	return (end_msec if end_msec > 0 else Time.get_ticks_msec()) - start_msec

func nodes_total() -> int:
	return ROWS

## Step onto a node (one of choices()).
func enter(id: int) -> void:
	if not choices().has(id): return
	at = id
	path.append(id)
	fight_item = -1
	_say("Node %d: %s" % [path.size(), TYPE_NAMES[int(nodes[id]["type"])]])

## The current node is dealt with: mark it, count it, and (the last boss) end the run.
func complete_node() -> void:
	if at < 0 or bool(nodes[at]["done"]): return
	nodes[at]["done"] = true
	cleared_nodes += 1
	score += SCORE_NODE

func price(k: int) -> int:
	var p: int = int(PRICES.get(k, 40)) if k >= 0 else k
	if relics.has("alchemist"): p += ALCHEMIST_MARKUP
	return int(ceil(p * 0.75)) if relics.has("haggler") else p

func relic_price() -> int:
	return int(ceil(RELIC_PRICE * 0.75)) if relics.has("haggler") else RELIC_PRICE

func meal_price() -> int:
	return int(ceil(MEAL_PRICE * 0.75)) if relics.has("haggler") else MEAL_PRICE

func add_coins(n: int) -> void:
	coins += n
	if n > 0: coins_earned += n

func heal(n: int) -> void:
	hp = clampi(hp + n, 1, hp_max)

func add_item(k: int) -> bool:
	if pack_full(): return false
	pack.append(k)
	items_found += 1
	return true

func add_relic(id: String) -> void:
	if relics.has(id): return
	relics.append(id)
	if id == "phoenix": hearts += 1
	if id == "iron_stomach":
		hp_max += 250
		hp += 250
	if id == "stone_heart" or id == "glass_cannon":   # (the price: less life for good, never below 300)
		hp_max = maxi(300, hp_max - (STONE_HEART_LIFE if id == "stone_heart" else GLASS_LIFE))
		hp = clampi(hp, 1, hp_max)
	_say("Relic: " + str(relic_def(id)[1]))

## Up to n relics you don't have yet, picked by the generator named salt.
func relic_offer(n: int, salt: String) -> Array:
	var pool: Array = []
	for rd in RELICS:
		if not relics.has(rd[0]): pool.append(rd[0])
	var r := _rng(salt)
	var out: Array = []
	while out.size() < n and not pool.is_empty():
		out.append(pool.pop_at(r.randi() % pool.size()))
	return out

## What this node's shop sells: [{kind (Sim.IK_* or "meal"/"relic"), ...}] (the same for the same seed).
func shop_stock(id: int) -> Array:
	var r := _rng("shop-%d" % id)
	var pool: Array = WEAPONS.duplicate() + BESIDE.duplicate()
	var out: Array = []
	for k in 4:
		var kind: int = pool.pop_at(r.randi() % pool.size())
		out.append({"what": "item", "kind": kind, "sold": false})
	out.append({"what": "meal", "kind": -1, "sold": false})
	var rel := relic_offer(1, "shop-relic-%d" % id)
	if not rel.is_empty(): out.append({"what": "relic", "relic": rel[0], "kind": -1, "sold": false})
	return out

## Buy one row of the shop (marks it sold). True if bought.
func buy(row: Dictionary) -> bool:
	if bool(row.get("sold", false)): return false
	var cost := 0
	match str(row["what"]):
		"item":
			cost = price(int(row["kind"]))
			if coins < cost or pack_full(): return false
			add_item(int(row["kind"]))
		"meal":
			cost = meal_price()
			if coins < cost or hp >= hp_max: return false
			heal(MEAL_HEAL)
		"relic":
			cost = relic_price()
			if coins < cost: return false
			add_relic(str(row["relic"]))
	coins -= cost
	coins_spent += cost
	row["sold"] = str(row["what"]) != "meal"   # (meals: buy as many as you like)
	return true

## What the treasure at a node holds: {"coins": n} / {"item": kind} / {"relic": id}.
func treasure(id: int) -> Dictionary:
	var r := _rng("treasure-%d" % id)
	var x := r.randf()
	if x < 0.15:
		var rel := relic_offer(1, "treasure-relic-%d" % id)
		if not rel.is_empty(): return {"relic": rel[0]}
	if x < 0.55:
		var pool: Array = WEAPONS.duplicate() + BESIDE.duplicate()
		return {"item": pool[r.randi() % pool.size()]}
	return {"coins": 45 + r.randi() % 50}

## Take a treasure. Returns the line to show.
func take_treasure(id: int) -> String:
	var t := treasure(id)
	if t.has("relic"):
		add_relic(str(t["relic"]))
		return tr("A relic: %s! %s") % [tr(relic_def(str(t["relic"]))[1]), tr(relic_def(str(t["relic"]))[2])]
	if t.has("item"):
		var k: int = int(t["item"])
		if add_item(k): return tr("A %s for your pack!") % tr(item_name(k))
		add_coins(price(k))
		return tr("A %s, but your pack is full: you sell it for %d coins.") % [tr(item_name(k)), price(k)]
	var c: int = int(t["coins"]) * (2 if relics.has("treasure_map") else 1)
	add_coins(c)
	return tr("A pile of %d coins!") % c

## Rest: "rest" heals, "forage" finds an item. Returns the line to show.
func rest(choice: String) -> String:
	if choice == "forage":
		var r := _rng("forage-%d" % at)
		var pool: Array = WEAPONS.duplicate() + BESIDE.duplicate()
		var k: int = pool[r.randi() % pool.size()]
		if add_item(k): return tr("You search the camp and find a %s.") % tr(item_name(k))
		add_coins(20)
		return "Your pack is full; you trade what you find for 20 coins."
	var before := hp
	heal(hp_max if relics.has("first_aid") else int(hp_max * REST_HEAL))
	return tr("You rest by the fire and get back %d life.") % (hp - before)

func event_def(id: int = -2) -> Array:
	var n: Dictionary = nodes[at if id == -2 else id]
	return EVENTS[clampi(int(n["event"]), 0, EVENTS.size() - 1)]

## Recipes not known yet (for good, or told this run), in MIX_RECIPES order.
func unknown_recipes() -> Array:
	var out: Array = []
	for r in MIX_RECIPES:
		var id := str(r[0])
		if learned.has(id): continue
		if known_fn.is_valid() and bool(known_fn.call(id)): continue
		out.append(id)
	return out

## Can this event option be chosen now?
func event_option_ok(choice: int) -> bool:
	var e := int(nodes[at]["event"])
	match e:
		E_MERCHANT:
			if choice == 0: return coins >= SHARD_PRICE and not pack_full()
			if choice == 1: return not pack.is_empty()
			return true
		E_ALCHEMIST:
			if choice == 0: return coins >= SECRET_PRICE and not unknown_recipes().is_empty()
			if choice == 1: return coins >= TONIC_PRICE and not pack_full()
			return true
		E_ALTAR:
			if choice == 1: return hp > SPARK_LIFE + 100 and not pack_full()
			return true
	if choice != 0: return true
	match e:
		1: return coins >= 50
		2: return coins >= 25
		4: return coins >= 40
		3: return hp > 150 + 100   # (a price paid in life never leaves you on your last legs)
		5: return hp > 200 + 100
		7: return hp < hp_max   # (BATHE at full life would do nothing)
		8: return pack.size() >= 2
		9: return coins >= 60
		10: return coins >= 50
	return true

## Do an event option (0 or 1). Returns the line to show.
func resolve_event(choice: int) -> String:
	var e := int(nodes[at]["event"])
	var r := _rng("event-%d-%d" % [at, choice])
	if not event_option_ok(choice): choice = (event_def()[2] as Array).size() - 1   # (the last option: always open)
	match e:
		0:
			if choice == 1: return "You take the long way round. The view is nice."
			if r.randf() < 0.65:
				add_coins(70)
				return "You make it across and open the chest: 70 coins!"
			hp = maxi(1, hp - 150)
			add_coins(20)
			return "A plank snaps! You fall, lose 150 life, and find 20 coins in the river."
		1:
			if choice == 1: return "\"Your loss,\" she says, and draws the curtain."
			coins -= 50; coins_spent += 50
			var rel := relic_offer(1, "fortune-%d" % at)
			if rel.is_empty():
				add_coins(50)
				return "The stones are silent. She gives your coins back."
			add_relic(str(rel[0]))
			return tr("The stones glow: %s! %s") % [tr(relic_def(str(rel[0]))[1]), tr(relic_def(str(rel[0]))[2])]
		2:
			if choice == 1: return "You let the merchant hurry on."
			coins -= 25; coins_spent += 25
			if r.randf() < 0.15: return "The crate is full of straw. Nothing else."
			var pool: Array = WEAPONS.duplicate() + BESIDE.duplicate()
			var k: int = pool[r.randi() % pool.size()]
			if add_item(k): return tr("Inside: a %s!") % tr(item_name(k))
			add_coins(25)
			return tr("Inside: a %s, but your pack is full. You sell it back.") % tr(item_name(k))
		3:
			if choice == 1: return "You walk on. You hope they're all right."
			hp = maxi(1, hp - 150)
			hearts += 1
			return "You patch them up. \"I owe you one,\" they say. +1 heart!"
		4:
			if choice == 1: return "You keep your coins in your pocket."
			if r.randf() < 0.5:
				add_coins(40)
				return "Heads! You win 40 coins."
			coins -= 40; coins_spent += 40
			return "Tails. The house takes your 40 coins."
		5:
			if choice == 1: return "You bow, and leave the master to his tea."
			hp = maxi(1, hp - 200)
			var rel2 := relic_offer(1, "dojo-%d" % at)
			if rel2.is_empty():
				add_coins(60)
				return "A bruising lesson. The master hands you 60 coins."
			add_relic(str(rel2[0]))
			return tr("A bruising lesson (-200 life). The master's gift: %s! %s") % [tr(relic_def(str(rel2[0]))[1]), tr(relic_def(str(rel2[0]))[2])]
		6:
			if choice == 1: return "You leave the idol humming to itself."
			add_coins(120)
			curse += 1
			return "+120 coins. Something follows you down the road... (one more foe in your next fight)"
		7:
			if choice == 1:
				add_coins(45)
				return "You bottle the water and sell it on: 45 coins."
			var before := hp
			heal(300)
			return tr("You soak until your bruises fade: +%d life.") % (hp - before)
		8:
			if choice == 1: return "The tinker shrugs and rattles off down the road."
			var specials: Array = SPECIAL_HELD + SPECIAL_BESIDE
			var take := _tinker_picks()
			var a: int = int(pack[take[0]])
			var b: int = int(pack[take[1]])
			pack.remove_at(take[1])   # (the later index first)
			pack.remove_at(take[0])
			var k2: int = specials[r.randi() % specials.size()]
			pack.append(k2)
			mixes += 1
			var line := tr("Clank, whirr, bang! Your %s and %s are now a %s!") % [tr(item_name(a)), tr(item_name(b)), tr(item_name(k2))]
			if is_special(a) or is_special(b): line += "  " + tr("(The tinker had to use a special item: you had nothing else to give.)")
			return line
		9:
			if choice == 1:
				var before2 := hp
				heal(100)
				return tr("A moment of quiet: +%d life.") % (hp - before2)
			coins -= 60; coins_spent += 60
			shrine_stone = true
			return "The stone's glow follows you. You'll start your next fight holding it."
		10:
			if choice == 1: return "\"Suit yourself.\""
			coins -= 50; coins_spent += 50
			bet = 50
			bet_heart = false
			return "\"Fifty on you, then. Don't let me down.\" Win your next fight without spending a heart."
		E_MERCHANT:
			if choice == 2: return "\"Another time, then.\""
			if choice == 0:
				coins -= SHARD_PRICE; coins_spent += SHARD_PRICE
				add_item(K_SHARD)
				return "The shard hums in your pack. Take it into a fight to start with two Clobberstones."
			var k3: int = int(pack.pop_back())
			var pay := price(k3) + 15
			add_coins(pay)
			return tr("He turns your %s over in his hands and pays %d coins.") % [tr(item_name(k3)), pay]
		E_ALCHEMIST:
			if choice == 2: return "\"Your loss!\" The cart rattles away."
			if choice == 1:
				coins -= TONIC_PRICE; coins_spent += TONIC_PRICE
				add_item(K_TONIC)
				return "A fizzing Clobber Tonic for your pack. Drink it at the bell: Clobber Mode from the start."
			coins -= SECRET_PRICE; coins_spent += SECRET_PRICE
			var sid := _secret_pick(r)
			learned.append(sid)
			var rd := mix_def(sid)
			return tr("She whispers: \"%s and %s make a %s.\" The bench will remember.") % [tr(item_name(int(rd[1]))), tr(item_name(int(rd[2]))), tr(item_name(int(rd[3])))]
		E_CHAMPION:
			if choice == 1: return "The champion shrugs and steps aside."
			next_twist = "bare"
			next_relic = true
			return "\"Next fight, then. Fists only.\" Win it to choose a relic."
		E_ALTAR:
			if choice == 2: return "You leave the stones to the storm."
			if choice == 1:
				hp = maxi(1, hp - SPARK_LIFE)
				add_item(K_TONIC)
				return "The spark burns (-150 life), then settles in a bottle: a Clobber Tonic."
			next_twist = "clobber"
			next_pay = 2
			return "Thunder answers. Your next fight: everyone in Clobber Mode all fight, for double coins."
	return ""

## The Alchemist's secret: an unknown recipe you already hold a part of, if there is one (else any unknown one).
func _secret_pick(r: RandomNumberGenerator) -> String:
	var unknown := unknown_recipes()
	var near: Array = []
	for id in unknown:
		var rd := mix_def(str(id))
		if pack.has(int(rd[1])) or pack.has(int(rd[2])): near.append(id)
	var pool: Array = near if not near.is_empty() else unknown
	return str(pool[r.randi() % pool.size()])

## The Travelling Tinker's two pack indexes (ascending): the oldest ordinary items first, specials only to make up two.
func _tinker_picks() -> Array:
	var out: Array = []
	for i in pack.size():
		if out.size() < 2 and not is_special(int(pack[i])): out.append(i)
	for i in pack.size():
		if out.size() < 2 and not out.has(i): out.append(i)
	out.sort()
	return out

# ------------------------------------------------------------------ the mixing bench (at every item shop)

static func mix_def(id: String) -> Array:
	for r in MIX_RECIPES:
		if r[0] == id: return r
	return []

func mix_fee() -> int:
	return 0 if relics.has("tinker_kit") else MIX_FEE

## Can recipe id be made from the pack now (both parts there, a fee you can pay)?
func can_mix(id: String) -> bool:
	var r := mix_def(id)
	if r.is_empty() or coins < mix_fee(): return false
	if int(r[1]) == int(r[2]): return pack.count(int(r[1])) >= 2
	return pack.has(int(r[1])) and pack.has(int(r[2]))

## Make recipe id: both parts out of the pack, the result in (it always fits: two out, one in). Returns the line.
func mix(id: String) -> String:
	if not can_mix(id): return ""
	var r := mix_def(id)
	pack.remove_at(pack.find(int(r[1])))
	pack.remove_at(pack.find(int(r[2])))
	pack.append(int(r[3]))
	var fee := mix_fee()
	coins -= fee
	coins_spent += fee
	mixes += 1
	_say("Mixed: " + item_name(int(r[3])))
	var line := tr("%s + %s = %s!  %s") % [tr(item_name(int(r[1]))), tr(item_name(int(r[2]))), tr(item_name(int(r[3]))), item_tip(int(r[3]))]
	if relics.has("alchemist"):
		add_coins(ALCHEMIST_PAY)
		line += "  " + tr("(The Apron: +%d coins.)") % ALCHEMIST_PAY
	return line

# ------------------------------------------------------------------ fights (main.gd calls these)

## Fighters for the current node's match: [P1, foes or ally..., -1 for the empty seats].
func fight_chars() -> Array:
	var n := node()
	var out := [p1_char, -1, -1, -1]
	if int(n["type"]) in [N_BOSS, N_FINAL]:
		out[1] = ally_char
		return out
	var foes: Array = (n["foes"] as Array).duplicate()
	var nf := FighterDB.defs.size()
	var k := 0
	while foes.size() < mini(3, (n["foes"] as Array).size() + extra_foes(int(n["id"]))) and k < 8:
		var c := (p1_char + 3 + k * 5 + int(n["id"])) % maxi(nf, 1)
		if not foes.has(c) and c != p1_char: foes.append(c)
		k += 1
	for i in mini(3, foes.size()): out[i + 1] = int(foes[i])
	return out

## Foes beyond the node's own in a fight there: the Cursed Idol's, and the Bounty Board's in ordinary fights.
func extra_foes(id: int) -> int:
	return curse + (1 if relics.has("bounty_board") and int(nodes[id]["type"]) == N_FIGHT else 0)

func fight_stage() -> int:
	return int(node().get("stage", 0))

func boss_kind() -> String:
	var t := int(node().get("type", -1))
	return "idol" if t == N_FINAL else ("colossus" if t == N_BOSS else "")

## CPU level for seat p this fight (in the boss fights seat 1 is your ally).
func cpu_level(p: int) -> float:
	var t := int(node().get("type", -1))
	var hero := HEROIC_LEVEL if heroic else 0.0
	if t in [N_BOSS, N_FINAL]: return BOSS_ALLY_LEVEL if p == 1 else 0.5 + hero
	return minf(float(node().get("level", 0.4)) + hero, 0.95)

## CpuBot.shy_of for seat p this fight: CPUs a little shy of ganging up on you in the free-for-alls (the Arcade's
## lever, main.ARCADE_SHY); {} in the boss fights (seat 1 is your ally there).
func cpu_shy(p: int) -> Dictionary:
	var n := node()
	var t := int(n.get("type", -1))
	if p == 0 or t not in [N_FIGHT, N_ELITE]: return {}
	var row := int(n.get("row", 0))
	var shy := SHY_EARLY if row <= 2 else (SHY_MID if row <= BOSS_ROW else SHY_LATE)
	if t == N_ELITE: shy -= SHY_ELITE
	if heroic: shy -= 40
	return {0: maxi(shy, 100)}

## The current fight's twist: the node's own, or an event's for the next ordinary / elite fight (it wins).
func twist() -> Array:
	var t := int(node().get("type", -1))
	if next_twist != "" and t in [N_FIGHT, N_ELITE]: return twist_def(next_twist)
	return twist_def(str(node().get("twist", "")))

## The match rules for this fight (before main sets a boss up, which turns the clock and hazards off itself).
func apply_rules(m: SimState) -> void:
	var tw := twist()
	var time := FIGHT_TIME
	var rate := 2
	var mask := Sim.ITEM_MASK_ALL
	var muts := 0
	if not tw.is_empty():
		muts = int(tw[3])
		if int(tw[4]) >= 0: rate = int(tw[4])
		if int(tw[5]) >= 0: mask = int(tw[5])
		if int(tw[6]) > 0: time = int(tw[6])
	Sim.set_rules(m, time, rate, 1, 0, mask)
	Sim.set_mutators(m, muts)

## P1's side of the fresh match: life carried over, the pack item, the relics' starting gear.
func apply_fighters(m: SimState) -> void:
	if m.fighters.is_empty(): return
	var f0: PackedInt32Array = m.fighters[0]
	if boss_kind() != "":   # (the bosses: you steel yourself first, full life; and the road has worn them down a little)
		hp = hp_max
		if m.boss.size() > Boss.B_HP: m.boss[Boss.B_HP] = int(m.boss[Boss.B_HP] * BOSS_HP_SCALE)
	f0[D.F_HP] = clampi(hp, 1, hp_max)
	fight_pcs = 0
	if fight_item >= 0 and not PACK_ONLY.has(fight_item): _give(m, fight_item, 0)
	if relics.has("quartermaster"):
		var r := _rng("quartermaster-%d-%d" % [at, fights_won])
		var spare: int = WEAPONS[r.randi() % WEAPONS.size()]
		_place_beside(m, spare, 1)
	# Clobberstones in hand at the bell: the Lodestone / the Shrine 1, the Stone Heart 2, a Stone Shard 2 (all three:
	# Clobber Mode from the start, as picking up the third does); a Clobber Tonic goes straight into Clobber Mode
	var held := (1 if relics.has("lodestone") else 0) + (1 if shrine_stone else 0) + (2 if relics.has("stone_heart") else 0) + (2 if fight_item == K_SHARD else 0)
	var tonic := fight_item == K_TONIC
	if m.mutators & Sim.MUT_CLOBBER_ALWAYS == 0 and m.stones.size() >= D.STONE_COUNT and f0[D.F_PC] == 0:
		if tonic or held >= D.STONE_COUNT:
			if not tonic:
				for g in D.STONE_COUNT:
					m.stones[g][D.G_STATE] = D.GS_HELD
					m.stones[g][D.G_OWNER] = 0
				f0[D.F_STONES] = (1 << D.STONE_COUNT) - 1
			Sim._begin_power_change(m, 0, f0)
		else:
			for g in mini(held, D.STONE_COUNT):
				var st: PackedInt32Array = m.stones[g]
				st[D.G_STATE] = D.GS_HELD
				st[D.G_OWNER] = 0
				f0[D.F_STONES] |= 1 << g
	_pc_was = f0[D.F_PC]
	if relics.has("glass_cannon"):   # the Fury Charm's power, all fight (and sudden death) long
		f0[D.F_BUFF] = 2
		f0[D.F_BUFFT] = int(m.time_limit) + 60 * 60 + Sim.COUNT_GO
	elif relics.has("fury_band"):
		f0[D.F_BUFF] = 2
		f0[D.F_BUFFT] = RELIC_BUFF_TICKS + Sim.COUNT_GO
	elif relics.has("wind_boots"):
		f0[D.F_BUFF] = 1
		f0[D.F_BUFFT] = RELIC_BUFF_TICKS + Sim.COUNT_GO

## A weapon into P1's hands; anything else beside them.
func _give(m: SimState, kind: int, p: int) -> void:
	var f: PackedInt32Array = m.fighters[p]
	var b := base_kind(kind)
	if is_held(kind) and f[D.F_ITEM] < 0:
		var i := Sim._spawn_item(m, b, f[D.F_X], f[D.F_Y], f[D.F_Z])
		m.items[i][D.I_STATE] = D.IS_HELD
		m.items[i][D.I_OWNER] = p
		if TUNED.has(kind): m.items[i][D.I_USES] *= 2   # (a tuned item: twice the uses)
		f[D.F_ITEM] = i
	else:
		var j := _place_beside(m, b, 0)
		if TUNED.has(kind) and j >= 0: m.items[j][D.I_USES] *= 2

## Each tick of an Adventure fight (main.gd, the rate probe): counts P1 going into Clobber Mode (the Gem Purse).
func watch(m: SimState) -> void:
	if m.fighters.is_empty(): return
	var pc: int = m.fighters[0][D.F_PC]
	if pc > 0 and _pc_was == 0:
		fight_pcs += 1
		pcs += 1
	_pc_was = pc

func _place_beside(m: SimState, kind: int, slot: int) -> int:
	var f: PackedInt32Array = m.fighters[0]
	var a: int = f[D.F_FACE] + (700 if slot == 0 else -700)
	var x: int = f[D.F_X] + (900 * FX.sin_q(a) >> 12)
	var z: int = f[D.F_Z] + (900 * FX.cos_q(a) >> 12)
	var y: int = maxi(Stage.surface_below(m, x, z, f[D.F_Y] + 1500), 0)
	return Sim._spawn_item(m, kind, x, y, z)

## Take a pack item into the coming fight (-1: none). It's used up: gone from the pack now, kept for a retry.
func ready_item(pack_index: int) -> void:
	if pack_index < 0 or pack_index >= pack.size():
		fight_item = -1
		return
	fight_item = int(pack.pop_at(pack_index))

## A fight won. hp_left: P1's life at the end; ticks: the fight clock. Returns {coins, heal, relics (to choose from)}.
func fight_won(hp_left: int, f_kos: int, f_dmg: int, ticks: int) -> Dictionary:
	var n := node()
	var t := int(n["type"])
	fights_won += 1
	kos += f_kos
	dmg += f_dmg
	fight_ticks += ticks
	curse = 0
	fight_item = -1
	shrine_stone = false
	var bet_line := ""
	if bet > 0:
		if not bet_heart:
			add_coins(bet * 2)
			bet_line = tr("  Bet won: +%d coins!") % (bet * 2)
		else:
			bet_line = tr("  (The bookie keeps your stake.)")
		bet = 0
		bet_heart = false
	score += f_dmg * SCORE_PER_DMG + f_kos * SCORE_PER_KO + SCORE_WIN + maxi(0, 120 - ticks / 60) * SCORE_PER_SEC
	var gold := 0
	var offer: Array = []
	var ordinary := t in [N_FIGHT, N_ELITE]
	match t:
		N_FIGHT: gold = 25 + 8 * (n["foes"] as Array).size()
		N_ELITE:
			gold = 60 + 10 * (n["foes"] as Array).size()
			elites_won += 1
			score += SCORE_ELITE
			offer = relic_offer(3, "elite-%d" % at)
		N_BOSS:
			gold = 120
			score += SCORE_COLOSSUS
			offer = relic_offer(3, "boss-%d" % at)
		N_FINAL:
			gold = 200
			score += SCORE_IDOL
	gold += f_kos * (25 if relics.has("pickpocket") else 10)
	if relics.has("gem_purse"): gold += fight_pcs * GEM_COINS
	if relics.has("bounty_board") and t == N_FIGHT: gold *= 2
	if ordinary and next_pay > 1: gold *= next_pay
	if relics.has("lucky_coin"): gold = gold * 3 / 2
	if ordinary and next_relic and offer.is_empty(): offer = relic_offer(3, "champion-%d" % at)
	if ordinary:   # (an event's next-fight terms are used up by it)
		next_twist = ""
		next_pay = 1
		next_relic = false
	add_coins(gold)
	var before := maxi(hp_left, 1)
	hp = clampi(hp_left, 1, hp_max)
	var regen := WIN_HEAL + (200 if relics.has("hearty") else 0) - (PACK_RAT_LESS if relics.has("pack_rat") else 0)
	if t == N_BOSS:   # (the halfway checkpoint: extra life and a heart back)
		regen += 300
		hearts += 1
	heal(regen)
	var found := ""
	if relics.has("pack_rat") and t != N_FINAL:
		var pr := _rng("packrat-%d-%d" % [at, fights_won])
		var pool: Array = WEAPONS + BESIDE
		var k: int = pool[pr.randi() % pool.size()]
		if add_item(k): found = tr("  The Pack Rat found a %s.") % tr(item_name(k))
	if t == N_FINAL: _finish(true)
	_say("Won: +%d coins%s" % [gold, bet_line])
	return {"coins": gold, "heal": hp - before, "relics": offer, "bet": bet_line + found}

## A fight lost. Returns true when a heart is left to try again with.
func fight_lost(f_kos: int, f_dmg: int, ticks: int) -> bool:
	kos += f_kos
	dmg += f_dmg
	fight_ticks += ticks
	score += f_dmg * SCORE_PER_DMG + f_kos * SCORE_PER_KO
	return hearts > 0

## Spend a heart: the same fight again, from at least half life.
func retry() -> void:
	hearts -= 1
	if bet > 0: bet_heart = true
	hp = hp_max if relics.has("second_wind") else maxi(hp, int(hp_max * RETRY_LIFE))

func give_up() -> void:
	_finish(false)

func _finish(won: bool) -> void:
	if over: return
	over = true
	cleared = won
	end_msec = Time.get_ticks_msec()
	if won:
		if at >= 0 and not bool(nodes[at]["done"]): complete_node()
		score += SCORE_CLEAR + hearts * SCORE_HEART + coins_earned * 10   # (coins earned, not held: shopping costs no score)
		if heroic: score = int(score * HEROIC_SCORE)

## Rank for the summary: S/A/B/C from how far you got and how cleanly.
func rank() -> String:
	if cleared and hearts >= START_HEARTS - (1 if heroic else 0): return "S"
	if cleared: return "A"
	if cleared_nodes > BOSS_ROW: return "B"
	return "C"

func _say(s: String) -> void:
	log_lines.append(s)
	if log_lines.size() > 40: log_lines.pop_front()

## What a node is, in a line or two (map screen).
func describe(id: int) -> Array:
	var n: Dictionary = nodes[id]
	var t := int(n["type"])
	var title: String = TYPE_NAMES[t]
	var lines := PackedStringArray()
	match t:
		N_FIGHT, N_ELITE:
			var base := (n["foes"] as Array).size()
			var live := choices().has(id) or id == at
			var bounty := 1 if relics.has("bounty_board") and t == N_FIGHT else 0
			var foes := mini(3, base + extra_foes(id)) if live else mini(3, base + bounty)   # (the Cursed Idol: one more in your next fight)
			lines.append((tr("%s  ·  you against %d CPU") if foes == 1 else tr("%s  ·  you against %d CPUs")) % [tr(Stage.STAGES[int(n["stage"])][0]), foes])
			if live and curse > 0 and foes > base: lines.append(tr("The idol's curse: one more foe than usual."))
			elif bounty > 0 and foes > base: lines.append(tr("The Bounty Board: one more foe, double the coins."))
			var tw := twist_def(next_twist if live and next_twist != "" else str(n["twist"]))
			if live and next_relic: lines.append(tr("The champion's challenge: win it to choose a relic."))
			if live and next_pay > 1: lines.append(tr("The storm altar: double coins."))
			if not tw.is_empty(): lines.append(tr("%s: %s") % [tr(tw[1]), tr(tw[2])])
			if t == N_ELITE: lines.append(tr("Tougher CPUs. Win to choose a relic."))
		N_BOSS:
			title = "BOSS: THE BRASS COLOSSUS"
			lines.append(tr("Clocktower Square  ·  you and a CPU ally against the Colossus"))
			lines.append(tr("Win to choose a relic, get back extra life and a heart."))
			lines.append(tr("You go in at full life."))
		N_FINAL:
			title = "FINAL BOSS: THE ECLIPSE IDOL"
			lines.append(tr("Sunscorch Ruins  ·  the Sun Idol, with bombs raining down"))
			lines.append(tr("You and a CPU ally. Beat it to finish the journey."))
			lines.append(tr("You go in at full life."))
		N_TREASURE: lines.append(tr("Something glints by the road. Free for the taking."))
		N_SHOP: lines.append(tr("Spend your coins on items to carry into fights, a meal or a relic."))
		N_REST: lines.append(tr("A quiet camp: get back %d%% of your life, or forage for an item.") % int(REST_HEAL * 100))
		N_EVENT: lines.append(tr("Something's happening up ahead. A choice, a risk, a reward."))
	return [title, "\n".join(lines)]
