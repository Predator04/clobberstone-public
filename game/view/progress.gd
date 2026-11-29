extends RefCounted
class_name Progress
## Player progression: the challenge board, coins and the Relic Shop, unlockable extras (costumes, secret
## fighters, jukebox, ending gallery, mutators), per-fighter records and the Daily Brawl. All static, no scene
## dependencies (parses and runs headless). Saved in user://progress.cfg ([progress] section; PROGRESS_FILE=<path>
## points tests somewhere else). Nothing here gates a roster fighter or a stage: those are all open from the start.
##
## The game reports what happened with Progress.event(name, data) (main.gd's ending / survival code and
## view/progress_watch.gd, which watches the sim); each event updates the tallies, pays coins, checks every
## challenge, queues a toast for each one completed (pop_toast()) and saves.
##
## Events (data keys):
##   fight_end      {fid, won, kos, dmg, items, mode, fighters, humans, teams, secs, pc_win, flawless, boss, diff}
##                  mode: versus / arcade / survival / bossrush / daily; boss: "" / gauntlet / colossus / idol
##   vs_match       {humans}                      a Versus match decided (best of three; couch play counts)
##   ko             {kind}                        P1 KO'd someone with: mine / crate / hazard / burst
##   perfect_start  {fid}
##   clobber_mode   {fid}                         P1 went into Clobber Mode
##   training_combo {fid, hits}                   a combo on the Training dummy ended
##   idol_ally      {}                            the Sun Idol beaten and the ally was never KO'd
##   arcade_clear   {fid, rank, score, ticks, continues, remix, coop, guest}   remix: Arcade Remix (own records);
##                  guest: the co-op partner's fighter (its record only); coop: two players
##   bossrush_clear {fid, ticks, diff}
##   ending_seen    {fid}
##   survival_over  {fid, wins, diff}
##   (diff, optional: the CPU difficulty played against, 0 easy / 1 normal / 2 hard: the event's own coins are scaled
##   by DIFF_COIN_MULT. Left out where the difficulty prompt doesn't apply: the Remix, Daily, Adventure, people only.)
##   daily_result   {date, fid, score, cleared, wins}
##   adventure_start {fid, seed}                   an Adventure run set off (view/adventure.gd)
##   adventure_node  {fid, type, cleared, score}   an Adventure node dealt with (type: fight / elite / shop / ...)
##   adventure_end   {fid, cleared, nodes, score, seed, coins, elites, heroic, kit, relics, pcs}
##                   (heroic: a Heroic Journey; kit: the starting kit id; relics: how many carried; pcs: times in
##                   Clobber Mode in its fights)

const SAVE := "user://progress.cfg"
const SECRET := ["corvo", "gully"]          # complete fighters kept off roster.json (not pickable yet: older art, no Clobber Mode model; no challenge or shop item offers them until they are)
const COSTUMES := 3                         # 0 normal, 1 alt (model_alt.jpg), 2 third colours (model_alt2.jpg)
const DAILY_FIGHTS := 3
const TIER_NAMES := ["EASY", "MEDIUM", "HARD"]

# Coins (never real money; generous on purpose).
const COIN_FIGHT := 20
const COIN_WIN := 30
const COIN_KO := 10
const COIN_VS_MATCH := 25
const COIN_PERFECT := 10
const COIN_ARCADE := 300
const COIN_SURVIVAL_WIN := 15
const COIN_DAILY := 50
const COIN_DAILY_CLEAR := 150
const DIFF_COIN_MULT := [0.75, 1.0, 1.5]   # coins for a fight / clear / run by CPU difficulty (easy / normal / hard)
const COIN_ADVENTURE := 350        # an Adventure finished (+ score / 1000); a run that falls short: 10 a node

## The challenge board. stat: a tally (see _stat) that must reach need. unlock: an extra it also gives.
const CHALLENGES := [
	# ---- easy
	{"id": "first_win", "name": "First Blood", "desc": "Win a fight", "tier": 0, "stat": "wins", "need": 1, "coins": 60},
	{"id": "fights_10", "name": "Warming Up", "desc": "Play 10 fights in any mode", "tier": 0, "stat": "fights", "need": 10, "coins": 60},
	{"id": "vs_10", "name": "Couch Regular", "desc": "Play 10 Versus matches (couch play counts)", "tier": 0, "stat": "vs_matches", "need": 10, "coins": 90},
	{"id": "tutorial", "name": "Top of the Class", "desc": "Finish HOW TO PLAY", "tier": 0, "stat": "tutorial", "need": 1, "coins": 60},
	{"id": "perfect_1", "name": "Off the Line", "desc": "Land a perfect start (Attack right on GO)", "tier": 0, "stat": "perfect_starts", "need": 1, "coins": 60},
	{"id": "clobber_1", "name": "Stoned", "desc": "Go into Clobber Mode", "tier": 0, "stat": "pc_count", "need": 1, "coins": 60},
	{"id": "kos_10", "name": "Brawler", "desc": "Score 10 KOs", "tier": 0, "stat": "kos", "need": 10, "coins": 60},
	{"id": "items_25", "name": "Sticky Fingers", "desc": "Pick up 25 items", "tier": 0, "stat": "items", "need": 25, "coins": 60},
	{"id": "trial_run", "name": "Trial Run", "desc": "Finish all the combo trials for one fighter (Training)", "tier": 0, "stat": "trial_fighters", "need": 1, "coins": 90},
	{"id": "combo_10", "name": "Ten Hit Wonder", "desc": "A 10-hit combo in Training", "tier": 0, "stat": "tr_combo_best", "need": 10, "coins": 90},
	{"id": "survival_5", "name": "Survivor", "desc": "Win 5 fights in one Survival run", "tier": 0, "stat": "survival_best_run", "need": 5, "coins": 120},
	{"id": "gauntlet", "name": "Clockwork Cleared", "desc": "Beat the Clockwork Gauntlet", "tier": 0, "stat": "boss_gauntlet", "need": 1, "coins": 120},
	{"id": "daily_play", "name": "Daily Visitor", "desc": "Play a Daily Brawl", "tier": 0, "stat": "daily_played", "need": 1, "coins": 60},
	{"id": "team_win", "name": "Tag Team", "desc": "Win a team battle", "tier": 0, "stat": "team_wins", "need": 1, "coins": 90},
	{"id": "shop_1", "name": "Window Shopper", "desc": "Buy something in the Relic Shop", "tier": 0, "stat": "bought", "need": 1, "coins": 50},
	{"id": "win_3_fighters", "name": "Branching Out", "desc": "Win a fight with 3 different fighters", "tier": 0, "stat": "fighters_won", "need": 3, "coins": 90},
	{"id": "album_10", "name": "Collector", "desc": "Find 10 different items (Relic Album)", "tier": 0, "stat": "album_found", "need": 10, "coins": 90},
	{"id": "mix_1", "name": "Tinkerer", "desc": "Mix a new item in the Relic Shop's workshop", "tier": 0, "stat": "recipes", "need": 1, "coins": 120},
	{"id": "adv_start", "name": "Off on an Adventure", "desc": "Set off on an Adventure", "tier": 0, "stat": "adv_runs", "need": 1, "coins": 60},
	{"id": "adv_half", "name": "Halfway There", "desc": "Clear 6 nodes in one Adventure", "tier": 0, "stat": "adv_best_nodes", "need": 6, "coins": 120},
	# ---- medium
	{"id": "arcade_clear", "name": "Champion", "desc": "Clear the Arcade", "tier": 1, "stat": "arcade_clears", "need": 1, "coins": 300, "unlock": "gallery"},
	{"id": "arcade_heavy", "name": "Heavyweight Title", "desc": "Clear the Arcade with a heavy fighter", "tier": 1, "stat": "arcade_clears_heavy", "need": 1, "coins": 240},
	{"id": "arcade_quick", "name": "Featherweight Title", "desc": "Clear the Arcade with a quick fighter", "tier": 1, "stat": "arcade_clears_quick", "need": 1, "coins": 240},
	{"id": "arcade_a", "name": "Grade A", "desc": "Clear the Arcade with an A rank or better", "tier": 1, "stat": "arcade_rank_a", "need": 1, "coins": 240},
	{"id": "colossus", "name": "Scrap Metal", "desc": "Beat the Brass Colossus", "tier": 1, "stat": "boss_colossus", "need": 1, "coins": 150},
	{"id": "idol", "name": "Sunset", "desc": "Beat the Sun Idol", "tier": 1, "stat": "boss_idol", "need": 1, "coins": 180},
	{"id": "bossrush", "name": "Boss Rusher", "desc": "Clear Boss Rush", "tier": 1, "stat": "bossrush_clears", "need": 1, "coins": 180},
	{"id": "survival_10", "name": "Iron Will", "desc": "Win 10 fights in one Survival run", "tier": 1, "stat": "survival_best_run", "need": 10, "coins": 240},
	{"id": "combo_15", "name": "Combo Artist", "desc": "A 15-hit combo in Training", "tier": 1, "stat": "tr_combo_best", "need": 15, "coins": 180},
	{"id": "perfect_5", "name": "Quick Draw", "desc": "Land 5 perfect starts", "tier": 1, "stat": "perfect_starts", "need": 5, "coins": 150},
	{"id": "vs_50", "name": "Party Starter", "desc": "Play 50 Versus matches", "tier": 1, "stat": "vs_matches", "need": 50, "coins": 240},
	{"id": "ffa4_win", "name": "Last One Standing", "desc": "Win a four-fighter free-for-all", "tier": 1, "stat": "ffa4_wins", "need": 1, "coins": 150},
	{"id": "pc_round", "name": "Stone Cold Finish", "desc": "Win a fight while in Clobber Mode", "tier": 1, "stat": "pc_round_wins", "need": 1, "coins": 150},
	{"id": "burst_ko", "name": "Burst Finish", "desc": "KO someone with a Clobber Burst", "tier": 1, "stat": "ko_burst", "need": 1, "coins": 150},
	{"id": "mine_ko", "name": "Watch Your Step", "desc": "KO someone with a mine", "tier": 1, "stat": "ko_mine", "need": 1, "coins": 150},
	{"id": "crate_ko", "name": "Special Delivery", "desc": "KO someone with a thrown crate or barrel", "tier": 1, "stat": "ko_crate", "need": 1, "coins": 150},
	{"id": "hazard_ko", "name": "Let the Stage Do It", "desc": "A foe you hit in the last 3 s is KO'd by a stage hazard", "tier": 1, "stat": "ko_hazard", "need": 1, "coins": 150},
	{"id": "hat_trick", "name": "Hat Trick", "desc": "Score 3 KOs in one fight", "tier": 1, "stat": "hat_tricks", "need": 1, "coins": 180},
	{"id": "speed_win", "name": "Speed Demon", "desc": "Win a fight in under 30 seconds", "tier": 1, "stat": "fast_wins", "need": 1, "coins": 180},
	{"id": "endings_3", "name": "Storyteller", "desc": "See 3 different endings", "tier": 1, "stat": "endings", "need": 3, "coins": 180, "unlock": "jukebox"},
	{"id": "daily_beat", "name": "Daily Champion", "desc": "Beat the Daily Brawl (all 3 fights)", "tier": 1, "stat": "daily_days", "need": 1, "coins": 180},
	{"id": "dmg_10k", "name": "Heavy Hitter", "desc": "Deal 10,000 damage in all", "tier": 0, "stat": "dmg", "need": 10000, "coins": 180},
	{"id": "kos_100", "name": "Knockout Artist", "desc": "Score 100 KOs", "tier": 1, "stat": "kos", "need": 100, "coins": 240},
	{"id": "win_6_fighters", "name": "Versatile", "desc": "Win a fight with 6 different fighters", "tier": 1, "stat": "fighters_won", "need": 6, "coins": 420},
	{"id": "item_kos_25", "name": "Armed and Dangerous", "desc": "KO 25 foes with items (Relic Album)", "tier": 1, "stat": "item_kos", "need": 25, "coins": 240},
	{"id": "album_25", "name": "Curator", "desc": "Find 25 different items (Relic Album)", "tier": 1, "stat": "album_found", "need": 25, "coins": 300},
	{"id": "adv_clear", "name": "World Traveller", "desc": "Finish an Adventure (beat the Eclipse Idol)", "tier": 1, "stat": "adv_clears", "need": 1, "coins": 400},
	{"id": "adv_elites", "name": "Elite Hunter", "desc": "Win 5 Elite fights in Adventure", "tier": 1, "stat": "adv_elites", "need": 5, "coins": 240},
	{"id": "adv_mix_1", "name": "Field Tinkerer", "desc": "Mix an item at an Adventure mixing bench", "tier": 0, "stat": "adv_recipes", "need": 1, "coins": 100},
	{"id": "adv_mix_all", "name": "Bench Master", "desc": "Find every Adventure mixing recipe (16)", "tier": 2, "stat": "adv_recipes", "need": 16, "coins": 600},
	{"id": "adv_mix_8", "name": "Recipe Collector", "desc": "Find 8 Adventure mixing recipes", "tier": 1, "stat": "adv_recipes", "need": 8, "coins": 300},
	{"id": "adv_relics_8", "name": "Magpie", "desc": "Carry 8 relics in one Adventure", "tier": 1, "stat": "adv_best_relics", "need": 8, "coins": 240},
	{"id": "adv_clobber", "name": "Storm Chaser", "desc": "Go into Clobber Mode 10 times in Adventure fights", "tier": 1, "stat": "adv_pcs", "need": 10, "coins": 200},
	{"id": "adv_kits", "name": "Old Hand", "desc": "Finish an Adventure with 3 different starting kits", "tier": 2, "stat": "adv_kits", "need": 3, "coins": 480},
	{"id": "adv_heroic", "name": "Heroic Journey", "desc": "Finish a Heroic Adventure (opens after your first clear)", "tier": 2, "stat": "adv_heroic_clears", "need": 1, "coins": 700},
	{"id": "adv_spender", "name": "Regular Customer", "desc": "Visit 5 Adventure item shops", "tier": 1, "stat": "adv_shops", "need": 5, "coins": 150},
	# ---- hard
	{"id": "arcade_s", "name": "S-Class", "desc": "Clear the Arcade with an S rank", "tier": 2, "stat": "arcade_rank_s", "need": 1, "coins": 480},
	{"id": "one_credit", "name": "One Credit", "desc": "Clear the Arcade without a continue", "tier": 2, "stat": "arcade_no_continue", "need": 1, "coins": 720},
	{"id": "arcade_200k", "name": "High Roller", "desc": "Score 200,000 in one Arcade run", "tier": 2, "stat": "arcade_best_score", "need": 200000, "coins": 360},
	{"id": "idol_ally", "name": "No One Left Behind", "desc": "Beat the Sun Idol without your ally being KO'd", "tier": 2, "stat": "idol_ally", "need": 1, "coins": 300},
	{"id": "bossrush_fast", "name": "Boss Sprint", "desc": "Clear Boss Rush in under 3 minutes", "tier": 2, "stat": "bossrush_fast", "need": 1, "coins": 360},
	{"id": "survival_15", "name": "Unbreakable", "desc": "Win 15 fights in one Survival run", "tier": 2, "stat": "survival_best_run", "need": 15, "coins": 480},
	{"id": "flawless", "name": "Flawless", "desc": "Win a fight without losing any life", "tier": 2, "stat": "flawless", "need": 1, "coins": 300},
	{"id": "vs_100", "name": "Living Room Legend", "desc": "Play 100 Versus matches", "tier": 2, "stat": "vs_matches", "need": 100, "coins": 480},
	{"id": "win_all", "name": "Roster Master", "desc": "Win a fight with all 12 fighters", "tier": 2, "stat": "fighters_won", "need": 12, "coins": 600},
	{"id": "endings_all", "name": "The Whole Story", "desc": "See all 12 endings", "tier": 2, "stat": "endings", "need": 12, "coins": 900},
	{"id": "daily_3", "name": "Creature of Habit", "desc": "Beat the Daily Brawl on 3 different days", "tier": 2, "stat": "daily_days", "need": 3, "coins": 360},
	{"id": "album_all", "name": "Relic Hunter", "desc": "Fill the Relic Album: find every item", "tier": 2, "stat": "album_found", "need": 33, "coins": 600},
	{"id": "mix_all", "name": "Master Tinkerer", "desc": "Discover every workshop recipe", "tier": 2, "stat": "recipes", "need": 3, "coins": 480},
	{"id": "adv_250k", "name": "Legendary Journey", "desc": "Score 250,000 in one Adventure", "tier": 2, "stat": "adv_best_score", "need": 250000, "coins": 480},
	{"id": "challenges_30", "name": "Overachiever", "desc": "Complete 30 other challenges", "tier": 2, "stat": "challenges", "need": 30, "coins": 600},
	# ---- modes: Arcade Remix, co-op Arcade, fighter mastery (modes developer)
	{"id": "coop_clear", "name": "Better Together", "desc": "Clear the Arcade in co-op (two players)", "tier": 1, "stat": "coop_clears", "need": 1, "coins": 240},
	{"id": "remix_clear", "name": "Remixed", "desc": "Clear Arcade Remix (opens after your first Arcade clear)", "tier": 2, "stat": "remix_clears", "need": 1, "coins": 600},
	{"id": "remix_one_credit", "name": "Encore!", "desc": "Clear Arcade Remix without a continue", "tier": 2, "stat": "remix_no_continue", "need": 1, "coins": 900},
	{"id": "mastery_1", "name": "Apprentice", "desc": "Reach mastery level 1 with any fighter", "tier": 0, "stat": "mastery_best", "need": 1, "coins": 60},
	{"id": "mastery_4", "name": "Specialist", "desc": "Reach mastery level 4 with one fighter", "tier": 1, "stat": "mastery_best", "need": 4, "coins": 240},
	{"id": "mastery_max", "name": "True Master", "desc": "Max out one fighter's mastery (level 8)", "tier": 2, "stat": "mastery_best", "need": 8, "coins": 900},
	{"id": "mastery_20", "name": "Well Rounded", "desc": "Earn 20 mastery levels across the roster", "tier": 2, "stat": "mastery_total", "need": 20, "coins": 480},
	# ---- Versus party modes (Sim.PARTY_*; PARTY_STATS tallies)
	{"id": "keeper_win", "name": "Finders Keepers", "desc": "Win a round of Stone Keeper", "tier": 0, "stat": "keeper_wins", "need": 1, "coins": 90},
	{"id": "keeper_100", "name": "Hoarder", "desc": "Score 100 points in one round of Stone Keeper", "tier": 1, "stat": "keeper_best", "need": 100, "coins": 180},
	{"id": "hill_win", "name": "King of the Hill", "desc": "Win a round of King of the Hill", "tier": 0, "stat": "hill_wins", "need": 1, "coins": 90},
	{"id": "hill_80", "name": "Squatter", "desc": "Score 80 points in one round of King of the Hill", "tier": 1, "stat": "hill_best", "need": 80, "coins": 180},
	{"id": "bomb_win", "name": "Hot Potato", "desc": "Win a round of Bomb Tag", "tier": 0, "stat": "bombtag_wins", "need": 1, "coins": 90},
	{"id": "bomb_5", "name": "Cool Under Fire", "desc": "Win 5 rounds of Bomb Tag", "tier": 1, "stat": "bombtag_wins", "need": 5, "coins": 180},
]
## The stats a party mode's rounds count under (Sim.PARTY_* index): <name>_wins (rounds won), <name>_best (most points in one).
const PARTY_STATS := ["", "keeper", "hill", "bombtag"]

## Per-fighter mastery. Each MASTERY milestone met with a fighter is one level (in any order; 8 in all). Each pays
## coins, and the levels earn more than colours: the title of the best milestone met (shown on the HUD card's item
## line and the select screen: "Zazzy Voltz · Storm Rider"; "*" is the fighter's own SIGNATURE title), a frame on the
## select tile (FRAME_AT: bronze, silver, gold, prism) and extra win quotes (MASTERY_QUOTES, by "quote" index).
## Per-fighter tallies used: wins, kos, cleared, remix_cleared, rank (best Arcade or Remix rank).
const MASTERY := [
	{"id": "w3", "stat": "wins", "need": 3, "title": "Contender", "coins": 100, "desc": "Win 3 fights"},
	{"id": "k15", "stat": "kos", "need": 15, "title": "Bruiser", "coins": 100, "quote": 0, "desc": "Score 15 KOs"},
	{"id": "w10", "stat": "wins", "need": 10, "title": "Veteran", "coins": 150, "desc": "Win 10 fights"},
	{"id": "arcade", "stat": "cleared", "need": 1, "title": "Champion", "coins": 200, "quote": 1, "desc": "Clear the Arcade"},
	{"id": "w25", "stat": "wins", "need": 25, "title": "Ace", "coins": 250, "desc": "Win 25 fights"},
	{"id": "remix", "stat": "remix_cleared", "need": 1, "title": "Remix Champion", "coins": 300, "desc": "Clear Arcade Remix"},
	{"id": "s_rank", "stat": "s_rank", "need": 1, "title": "S-Class", "coins": 300, "desc": "Clear the Arcade with an S rank"},
	{"id": "w50", "stat": "wins", "need": 50, "title": "*", "coins": 500, "desc": "Win 50 fights"},
]
const FRAME_AT := [3, 5, 7, 8]
const FRAME_NAMES := ["", "BRONZE", "SILVER", "GOLD", "PRISM"]
## A mastery frame's medal picture (assets/badges/medal_<frame>.png); null for none or when it isn't there.
static func frame_medal(fr: int) -> Texture2D:
	if fr <= 0 or fr >= FRAME_NAMES.size(): return null
	return AdventureMap.pic("res://assets/badges/medal_%s.png" % String(FRAME_NAMES[fr]).to_lower())
const SIGNATURE := {"bruno": "Steam King", "crabhammer": "Terror of the Tides", "dozer": "Wrecking Legend",
	"grizzle": "Old Growth", "kit": "Sky Ace", "luna": "Star of the Big Top", "mammoth": "Ice Age Matriarch",
	"ribbit": "Grand Duelist", "snapdragon": "Dragon Knight", "tempo": "Perfect Time", "tiki": "Living Monument",
	"zazzy": "Storm Rider", "corvo": "Thunderbolt", "gully": "Anchor of the Deep"}
const MASTERY_QUOTES := {
	"bruno": ["Mind the pressure valve, sunshine!", "Champion's boiler: always on the boil!"],
	"crabhammer": ["Ye've been keelhauled, matey!", "The seven seas bow to the hammer!"],
	"dozer": ["Site cleared. Ooh ooh!", "Employee of the month. Every month."],
	"grizzle": ["Hrrm. Wake me for the next one.", "Champion. Now where's the honey."],
	"kit": ["Loop-de-loop and down you go!", "Top of the leaderboard, top of the sky!"],
	"luna": ["And for my next trick: you vanish!", "The crowd goes wild! Well, I do."],
	"mammoth": ["Wrap up warm, sweetie. Mama's in charge.", "Champion of the frozen north, darling!"],
	"ribbit": ["Touché! Again, if you insist.", "The Marquis remains undefeated. Naturally."],
	"snapdragon": ["Size isn't everything. Skill is!", "Bow before the tiniest champion!"],
	"tempo": ["Perfectly on the beat.", "Wound up, worn down, won."],
	"tiki": ["Big Tiki stands. You lie down.", "Stone remembers champions."],
	"zazzy": ["Express delivery: one knockout!", "Signed, sealed, champion!"],
	"corvo": ["Too slow. Again.", "The relic chose well."],
	"gully": ["Anchors aweigh, and you're away!", "Brass, class and a champion's sash."],
}

## Mutator unlocks: the Nth mutator the combat code lists (Sim.MUTATORS or similar, see mutator_names()) is
## unlocked by the Nth of these challenges, or bought in the shop.
const MUT_CHALLENGES := []   # (was: mutators unlocked by easy challenges; now they're all open from the start)   # (easy ones: mutators are for couch fun)

## Shop prices (coins). Costumes: per fighter.
const PRICE_ALT := 150
const PRICE_ALT2 := 600   # (was 400: the whole shop went in 3-4 hours; see the economy note by PRICE_ITEM)
const PRICE := {"gallery": 300, "jukebox": 500, "fighter_corvo": 2500, "fighter_gully": 2500}
const PRICE_MUT := 400
## Item kinds that never appear in matches until bought (shop) or mixed (workshop). Same order as Sim.GATED_ITEMS
## (bit i of the extra_items mask).
const GATED_ITEMS := ["magnet", "thunder_drum", "rocket_hammer", "cyclone_bomb", "storm_blade"]
## Shop-only items you buy outright (item_<name> keys); the others come from mixing.
## Economy (2026-10-31): a fight pays ~50 coins (20 + 30 a win + 10 a KO), so ~1,500 an hour of play plus the
## challenge board (~11k in all, front-loaded: ~2k in the first hour). The old shop (7.4k) was bought out by hour
## 3-4. Now: extras 800 + costumes 12 x (150 + 600) = 9,000 + shop items 3,500 + recipes 7,200 = ~20.5k, plus
## mixing fees: the match-changing things land around hours 3-12 and the last costumes around 12-15.
const PRICE_ITEM := {"magnet": 1500, "thunder_drum": 2000}
## Workshop recipes: a + b -> out. cost: coins per successful mix. A mix that makes
## nothing costs MIX_FAIL_COST. Both parts must be found (album) or owned.
const RECIPES := [
	{"id": "cyclone", "a": "bomb", "b": "gust_fan", "out": "cyclone_bomb", "cost": 1800, "hint": "Something that goes boom + something breezy"},
	{"id": "rocket_hammer", "a": "hammer", "b": "launcher", "out": "rocket_hammer", "cost": 2400, "hint": "A heavy swing + a rocket"},
	{"id": "storm", "a": "sword", "b": "thunder_drum", "out": "storm_blade", "cost": 3000, "hint": "A sharp edge + a clap of thunder"},
]
const MIX_FAIL_COST := 30
const ALT_WINS := 3       # the alt colours also unlock after this many wins with that fighter; the third after an Arcade clear

static var toasts: Array = []     # [{title, text, coins}] waiting to be shown (pop_toast)
static var _d: Dictionary = {}
static var _loaded := false
const VERSION := 1                # progress.cfg's [progress] version (see _migrate)
static var _file_version := VERSION
static var _raw: ConfigFile = null   # the file as loaded (save() writes back keys this build doesn't know)

# ------------------------------------------------------------------ public API (select screen / menus)

## Per-fighter stamp for the select screen: Arcade cleared, best rank ("" none), best Arcade score.
static func fighter_stamp(fid: String) -> Dictionary:
	var r := fighter_record(fid)
	return {"cleared": bool(r.get("cleared", false)), "rank": str(r.get("rank", "")), "best_score": int(r.get("best_score", 0))}

const PF_DEFAULTS := {"cleared": false, "rank": "", "best_score": 0, "best_time": 0, "wins": 0, "survival_best": 0, "tr_combo": 0,
	"kos": 0, "remix_cleared": false, "remix_rank": "", "remix_best_score": 0, "remix_best_time": 0}

## Everything kept per fighter: cleared, rank, best_score, best_time (ticks), wins, survival_best, tr_combo,
## ending_seen.
static func fighter_record(fid: String) -> Dictionary:
	_ensure()
	var pf: Dictionary = _d["pf"]
	var r: Dictionary = pf.get(fid, {})
	var out := PF_DEFAULTS.duplicate()
	for k in r.keys(): out[k] = r[k]
	out["ending_seen"] = (_d["endings"] as Array).has(fid)
	return out

## Training combo trials done for a fighter (bit i = trial i).
static func trials_mask(fid: String) -> int:
	_ensure()
	return int((_d["pf"] as Dictionary).get(fid, {}).get("trials", 0))

## Costume indices this fighter may wear (0 always; 1 = alt colours, 2 = third colours).
static func costumes_unlocked(fid: String) -> Array:
	var out := [0]
	for c in range(1, COSTUMES):
		if is_unlocked("costume_%s_%d" % [fid, c]): out.append(c)
	return out

## Keys: fighter_<id>, costume_<fid>_<n>, mut_<name>, jukebox, gallery, theater.
static func is_unlocked(key: String) -> bool:
	_ensure()
	if (_d["bought"] as Array).has(key): return true
	for ch in CHALLENGES:
		if ch.get("unlock", "") == key and is_done(ch["id"]): return true
	if key == "theater": return true
	if key.begins_with("item_"): return item_unlocked(key.substr(5))
	if key.begins_with("fighter_"):
		var fid := key.substr(8)
		return not SECRET.has(fid)   # (roster fighters are always open; the secret ones only through the above)
	if key.begins_with("costume_"):
		var parts := key.split("_")
		if parts.size() < 3: return false
		var n := int(parts[parts.size() - 1])
		var fid2 := "_".join(parts.slice(1, parts.size() - 1))
		if n <= 0: return true
		var r := fighter_record(fid2)
		if n == 1: return int(r["wins"]) >= ALT_WINS or bool(r["cleared"])
		if n == 2: return bool(r["cleared"])
		return false
	if key.begins_with("mut_"): return true   # (party mutators are open from the start: couch fun shouldn't wait on solo play)
	return false

## How to get an extra, for the shop / wardrobe ("" when it's only bought).
static func unlock_hint(key: String) -> String:
	if key.begins_with("item_"):
		var tip := ""
		var k := Sim.item_kind(key.substr(5))
		for e in Sim.ALBUM:
			if e[0] == k: tip = str(e[3]).replace(" Shop only.", "")
		return TranslationServer.translate(tip) if tip != "" else tip   # (the shop's ITEMS header says they join the pool)
	for ch in CHALLENGES:
		if ch.get("unlock", "") == key: return TranslationServer.translate("or the challenge \"%s\"") % TranslationServer.translate(ch["name"])
	if key.begins_with("costume_"):
		var n := int(key.substr(key.length() - 1))
		var nm := _fighter_name(key.substr(8, key.length() - 10))
		return (TranslationServer.translate("or win %d fights as %s") % [ALT_WINS, nm]) if n == 1 else (TranslationServer.translate("or clear the Arcade as %s") % nm)
	if key.begins_with("mut_"):
		var i := mutator_names().find(key.substr(4))
		if i >= 0 and i < MUT_CHALLENGES.size(): return TranslationServer.translate("or the challenge \"%s\"") % TranslationServer.translate(challenge(MUT_CHALLENGES[i]).get("name", "?"))
	return ""

## Record something that happened; checks challenges, pays coins and saves.
static func event(name: String, data: Dictionary = {}) -> void:
	_ensure()
	_weekly_roll()   # (a new week's baseline is taken before this event counts: the week's first fight used to go into the baseline, so "win 10" needed 11)
	if _log(): print("[progress] ", name, " ", data)
	var st: Dictionary = _d["stats"]
	var fid: String = str(data.get("fid", ""))
	var pay := 0
	match name:
		"fight_end":
			var won: bool = data.get("won", false)
			var kos: int = int(data.get("kos", 0))
			var guest: bool = data.get("guest", false)   # (another person on the couch: KOs, damage, items, wins count; the fight itself once)
			if not guest: _add("fights", 1)
			_add("kos", kos)
			_add("dmg", int(data.get("dmg", 0)))
			_add("items", int(data.get("items", 0)))
			pay += (0 if guest else COIN_FIGHT) + kos * COIN_KO
			if kos >= 3: _add("hat_tricks", 1)
			var party: int = int(data.get("party", 0))
			if party > 0 and party < PARTY_STATS.size():
				_max(PARTY_STATS[party] + "_best", int(data.get("pts", 0)))
				_add("party_pts", int(data.get("pts", 0)))   # (all party-mode points: a weekly challenge)
				if won: _add(PARTY_STATS[party] + "_wins", 1)
			if fid != "": _pf_add(fid, "kos", kos)   # (mastery)
			if won:
				_add("wins", 1)
				pay += COIN_WIN
				if fid != "": _pf_add(fid, "wins", 1)
				var boss: String = str(data.get("boss", ""))
				if boss != "":
					if not guest: _add("boss_" + boss, 1)
				else:
					if int(data.get("fighters", 0)) >= 4 and int(data.get("teams", 0)) == 0: _add("ffa4_wins", 1)
					if int(data.get("teams", 0)) == 1: _add("team_wins", 1)
					if float(data.get("secs", 999.0)) < 30.0: _add("fast_wins", 1)
					if data.get("flawless", false): _add("flawless", 1)
					if data.get("pc_win", false): _add("pc_round_wins", 1)
		"vs_match":
			_add("vs_matches", 1)
			pay += COIN_VS_MATCH
		"adventure_start":
			_add("adv_runs", 1)
		"adventure_node":
			_max("adv_best_nodes", int(data.get("cleared", 0)))
			match str(data.get("type", "")):
				"elite": _add("adv_elites", 1)
				"shop": _add("adv_shops", 1)
		"adventure_end":
			var adv_score: int = int(data.get("score", 0))
			_max("adv_best_nodes", int(data.get("nodes", 0)))
			_max("adv_best_score", adv_score)
			if fid != "": _pf_max(fid, "adv_best", adv_score)
			_max("adv_best_relics", int(data.get("relics", 0)))
			_add("adv_pcs", int(data.get("pcs", 0)))
			if data.get("cleared", false):
				_add("adv_clears", 1)
				if data.get("heroic", false): _add("adv_heroic_clears", 1)
				var kit: String = str(data.get("kit", ""))
				if kit != "" and kit != "none": _max("adv_kit_" + kit, 1)
				pay += COIN_ADVENTURE + adv_score / 1000
			else:
				pay += int(data.get("nodes", 0)) * 10
		"ko":
			_add("ko_" + str(data.get("kind", "other")), 1)
		"perfect_start":
			_add("perfect_starts", 1)
			pay += COIN_PERFECT
		"clobber_mode":
			_add("pc_count", 1)
		"training_trial":   # a Training combo trial done (bit per trial; all of a fighter's count for "Trial Run")
			if fid != "":
				var r := _pf(fid)
				r["trials"] = int(r.get("trials", 0)) | (1 << int(data.get("trial", 0)))
				var all_bits := (1 << int(data.get("count", 3))) - 1
				if int(r["trials"]) & all_bits == all_bits: r["trials_all"] = true
		"training_combo":
			var hits: int = int(data.get("hits", 0))
			_max("tr_combo_best", hits)
			if fid != "": _pf_max(fid, "tr_combo", hits)
		"idol_ally":
			_add("idol_ally", 1)
		"arcade_clear":
			var rank: String = str(data.get("rank", "C"))
			var score: int = int(data.get("score", 0))
			var ticks: int = int(data.get("ticks", 0))
			if data.get("remix", false) or data.get("guest", false):
				_remix_or_guest_clear(fid, data, rank, score, ticks)
				if data.get("remix", false) and not data.get("guest", false): pay += COIN_ARCADE * 2 + score / 1000
			else:
				_arcade_clear_main(fid, data, rank, score, ticks)
				pay += COIN_ARCADE + score / 1000
			if data.get("coop", false) and not data.get("guest", false): _add("coop_clears", 1)
		"bossrush_clear":
			var bt: int = int(data.get("ticks", 0))
			_add("bossrush_clears", 1)
			if bt > 0 and (int(st.get("bossrush_best", 0)) == 0 or bt < int(st["bossrush_best"])): st["bossrush_best"] = bt
			if bt > 0 and bt < 180 * 60: _max("bossrush_fast", 1)
			pay += 200
		"ending_seen":
			if fid != "" and not (_d["endings"] as Array).has(fid): (_d["endings"] as Array).append(fid)
		"survival_over":
			var w: int = int(data.get("wins", 0))
			_max("survival_best_run", w)
			if fid != "": _pf_max(fid, "survival_best", w)
			pay += w * COIN_SURVIVAL_WIN
		"daily_result":
			var date: String = str(data.get("date", today()))
			_add("daily_played", 1)
			var db: Dictionary = _d["daily"]
			var first_today: bool = not db.has(date)
			if first_today or int(data.get("score", 0)) > int(db.get(date, 0)): (_d["daily_w"] as Dictionary)[date] = int(data.get("wins", 0))   # (the best run's fights won, for its share code)
			db[date] = maxi(int(db.get(date, 0)), int(data.get("score", 0)))
			if first_today: pay += COIN_DAILY   # (once a day: replays only chase the best score)
			if data.get("cleared", false):
				if not (_d["daily_cleared"] as Array).has(date):
					(_d["daily_cleared"] as Array).append(date)
					pay += COIN_DAILY_CLEAR
	if data.has("diff"): pay = roundi(pay * diff_mult(int(data["diff"])))
	_d["coins"] = int(_d["coins"]) + pay
	if fid != "": _mastery_check(fid)   # (pays its own coins and toasts)
	_check()
	save()

## The coin multiplier for a CPU difficulty (0 easy / 1 normal / 2 hard; DIFF_COIN_MULT).
static func diff_mult(diff: int) -> float:
	return DIFF_COIN_MULT[clampi(diff, 0, DIFF_COIN_MULT.size() - 1)]

## "COINS x1.5" for a CPU difficulty (shown where it's picked).
static func diff_coin_text(diff: int) -> String:
	var m := diff_mult(diff)
	return TranslationServer.translate("COINS") + " \u00d7" + (str(m) if m != roundf(m) else str(int(m)))

## The usual Arcade's clear: the global tallies and the fighter's record (stamp, rank, bests).
static func _arcade_clear_main(fid: String, data: Dictionary, rank: String, score: int, ticks: int) -> void:
	_add("arcade_clears", 1)
	_add("arcade_clears_heavy" if _heavy(fid) else "arcade_clears_quick", 1)
	if rank == "S": _max("arcade_rank_s", 1)
	if rank == "S" or rank == "A": _max("arcade_rank_a", 1)
	if int(data.get("continues", 1)) == 0: _max("arcade_no_continue", 1)
	_max("arcade_best_score", score)
	if fid != "": _pf_clear(fid, "", rank, score, ticks)

## An Arcade Remix clear (its own tallies and records), and/or a co-op partner's clear (guest: only their fighter's
## record, so the shared board counts the run once).
static func _remix_or_guest_clear(fid: String, data: Dictionary, rank: String, score: int, ticks: int) -> void:
	var remix: bool = data.get("remix", false)
	if remix and not data.get("guest", false):
		_add("remix_clears", 1)
		if int(data.get("continues", 1)) == 0: _max("remix_no_continue", 1)
		_max("remix_best_score", score)
		var bt: int = int(_d["stats"].get("remix_best_time", 0))
		if ticks > 0 and (bt == 0 or ticks < bt): _d["stats"]["remix_best_time"] = ticks
		if "SABC".find(rank) >= 0: _max("remix_best_rank_n", 4 - "SABC".find(rank))   # (4 S, 3 A, 2 B, 1 C: remix_best_rank())
	if fid != "": _pf_clear(fid, "remix_" if remix else "", rank, score, ticks)

## A fighter's clear record (pre "" the Arcade's, "remix_" the Remix's): cleared, best rank, best score, best time.
## The best rank of either feeds the S-rank mastery milestone through "rank".
static func _pf_clear(fid: String, pre: String, rank: String, score: int, ticks: int) -> void:
	var r: Dictionary = _pf(fid)
	r[pre + "cleared"] = true
	var rk := pre + "rank"
	if str(r.get(rk, "")) == "" or "SABC".find(rank) < "SABC".find(str(r[rk])): r[rk] = rank
	if rank == "S": r["s_rank"] = 1
	r[pre + "best_score"] = maxi(int(r.get(pre + "best_score", 0)), score)
	var tk := pre + "best_time"
	if int(r.get(tk, 0)) == 0 or (ticks > 0 and ticks < int(r[tk])): r[tk] = ticks

# ------------------------------------------------------------------ mastery

## The best rank of any Remix clear ("" none).
static func remix_best_rank() -> String:
	var n := _stat("remix_best_rank_n")
	return "SABC"[4 - n] if n >= 1 and n <= 4 else ""

## Arcade Remix is offered once the Arcade has been cleared (REMIX_UNLOCK=1: screenshots / tests).
static func remix_unlocked() -> bool:
	return _stat("arcade_clears") >= 1 or OS.get_environment("REMIX_UNLOCK") == "1"

## A fighter's tally for a mastery milestone.
static func _mastery_have(fid: String, m: Dictionary) -> int:
	var r := fighter_record(fid)
	var k: String = str(m["stat"])
	if k == "s_rank": return 1 if int(r.get("s_rank", 0)) > 0 or str(r.get("rank", "")) == "S" or str(r.get("remix_rank", "")) == "S" else 0
	var v: Variant = r.get(k, 0)
	if v is bool: return 1 if v else 0
	return int(v)

## Everything about a fighter's mastery: level (milestones met), max, done (bool per MASTERY), title ("" none),
## frame (0 none .. 4 prism), next (the first milestone not met, {} when maxed), have / need (its progress).
static func mastery(fid: String) -> Dictionary:
	_ensure()
	var done: Array = []
	var level := 0
	var title := ""
	var nxt: Dictionary = {}
	var have := 0
	for m in MASTERY:
		var h := _mastery_have(fid, m)
		var ok: bool = h >= int(m["need"])
		done.append(ok)
		if ok:
			level += 1
			title = _title_of(fid, m)
		elif nxt.is_empty():
			nxt = m
			have = h
	var frame := 0
	for i in FRAME_AT.size():
		if level >= int(FRAME_AT[i]): frame = i + 1
	return {"level": level, "max": MASTERY.size(), "done": done, "title": title, "frame": frame, "next": nxt,
		"have": mini(have, int(nxt.get("need", 0))), "need": int(nxt.get("need", 0))}

static func _title_of(fid: String, m: Dictionary) -> String:
	return str(SIGNATURE.get(fid, "Master")) if str(m["title"]) == "*" else str(m["title"])

## A mastery title in the player's language. Looks up "TITLE:<title>" first, so a title can mean something else
## than the same word elsewhere ("Master": the fallback title, but also the audio bus 总音量), then the title itself.
static func title_text(t: String) -> String:
	if t == "": return t
	var s := TranslationServer.translate("TITLE:" + t)
	return s if s != "TITLE:" + t else TranslationServer.translate(t)

## The title a fighter carries ("" before its first mastery level).
static func mastery_title(fid: String) -> String:
	return str(mastery(fid)["title"])

## Its select-tile frame: 0 none, 1 bronze, 2 silver, 3 gold, 4 prism.
static func mastery_frame(fid: String) -> int:
	return int(mastery(fid)["frame"])

## The extra win quotes its mastery has unlocked.
static func mastery_quotes(fid: String) -> Array:
	var out: Array = []
	var qs: Array = MASTERY_QUOTES.get(fid, [])
	var md: Dictionary = mastery(fid)
	for i in MASTERY.size():
		var qi: int = int(MASTERY[i].get("quote", -1))
		if qi >= 0 and qi < qs.size() and bool(md["done"][i]): out.append(qs[qi])
	return out

## What a mastery level gives, for the records screen and the toast.
static func mastery_reward_text(fid: String, i: int) -> String:
	var m: Dictionary = MASTERY[i]
	var parts := PackedStringArray([TranslationServer.translate("%d coins") % int(m["coins"]), TranslationServer.translate("title: ") + TranslationServer.translate(_title_of(fid, m))])
	for k in FRAME_AT.size():
		if int(FRAME_AT[k]) == i + 1: parts.append(TranslationServer.translate("%s frame") % TranslationServer.translate(FRAME_NAMES[k + 1]).to_lower())
	if int(m.get("quote", -1)) >= 0: parts.append(TranslationServer.translate("a new win quote"))
	return ", ".join(parts)

## Pay for (and toast) any milestone this fighter has newly met. Remembered per fighter ("mastery": ids).
static func _mastery_check(fid: String) -> void:
	if not FighterDB.by_id.has(fid) and not SIGNATURE.has(fid): return
	var r := _pf(fid)
	var got: Array = r.get("mastery", [])
	var md := mastery(fid)
	var changed := false
	for i in MASTERY.size():
		var id: String = str(MASTERY[i]["id"])
		if not bool(md["done"][i]) or got.has(id): continue
		got.append(id)
		changed = true
		_d["coins"] = int(_d["coins"]) + int(MASTERY[i]["coins"])
		toasts.append({"title": TranslationServer.translate("MASTERY LEVEL %d") % got.size(), "text": "%s · %s" % [_fighter_name(fid), TranslationServer.translate(_title_of(fid, MASTERY[i]))], "reward": mastery_reward_text(fid, i)})
	if changed: r["mastery"] = got

## Does P1's play count? A human seat (tests: PROGRESS_CPU_P1=1 counts a CPU stand-in, see tests/arcade_probe.gd).
static func p1_counts(kind: String) -> bool:
	if debug_run(): return false
	return kind == "human" or OS.get_environment("PROGRESS_CPU_P1") == "1"

## A screenshot / debug launch (one of these on the command line) never touches the player's save or the Theater
## list: no wins, coins, challenges or replays from a forced "P1 wins" picture run. A test that wants progress
## counted gives its own PROGRESS_FILE.
const DEBUG_ARGS := ["--ui-shot", "--shot", "--moves-shot", "--rp-shot", "--round-end-test", "--match-over-test",
	"--cutin-test", "--gear-test", "--power-test", "--route-test", "--ending-test", "--boss", "--idol", "--idol-gaze",
	"--idol-sunfall", "--gauntlet", "--rival-test", "--mutators", "--perf-log", "--stage-time", "--fight-time", "--hitboxes", "--cam-dist", "--no-hud", "--bot",
	"--daily-fight", "--daily-date"]   # (test arguments that skip Daily Brawl fights or pick its date: not progress)
static var _debug := -1

static func debug_run() -> bool:
	if _debug < 0:
		_debug = 0
		if OS.get_environment("PROGRESS_FILE") == "":
			# a test script running the game (godot --script tests/...) never counts toward the player's own save:
			# a test that wants progress names its own file with PROGRESS_FILE (2026-11-27: tests that played a
			# fight through the menu had added fights and coins to the real progress.cfg)
			var ml := Engine.get_main_loop()
			if ml != null and ml.get_script() != null: _debug = 1
			for a in OS.get_cmdline_user_args():
				var flag := a.get_slice("=", 0)
				if DEBUG_ARGS.has(flag): _debug = 1
	return _debug == 1

static func _log() -> bool:
	return OS.get_environment("PROGRESS_LOG") == "1"

static func session_note() -> String:
	_ensure()
	return TranslationServer.translate("%d / %d challenges   ·   %s coins   ·   %d / %d endings") % [done_count(), CHALLENGES.size(), ExtrasMenu._commas(coins()), endings_seen(), roster_ids().size()]

# ------------------------------------------------------------------ challenges

static func challenge(id: String) -> Dictionary:
	for ch in CHALLENGES:
		if ch["id"] == id: return ch
	return {}

static func is_done(id: String) -> bool:
	_ensure()
	return (_d["done"] as Dictionary).has(id)

static func done_count() -> int:
	_ensure()
	return (_d["done"] as Dictionary).size()

## [have, need] for a challenge's progress bar.
static func progress_of(ch: Dictionary) -> Array:
	var need: int = int(ch["need"])
	return [mini(_stat(str(ch["stat"])), need), need]

static func reward_text(ch: Dictionary) -> String:
	var t := TranslationServer.translate("%d coins") % int(ch["coins"])
	var u: String = str(ch.get("unlock", ""))
	if u != "": t += " + " + extra_name(u)
	var mi := MUT_CHALLENGES.find(ch["id"])
	var muts := mutator_names()
	if mi >= 0 and mi < muts.size(): t += TranslationServer.translate(" + mutator: ") + TranslationServer.translate(str(muts[mi]).capitalize())
	return t

static func _check() -> void:
	_weekly_check()
	var done: Dictionary = _d["done"]
	for _pass in 2:   # (a completed challenge can complete "Overachiever")
		for ch in CHALLENGES:
			if done.has(ch["id"]): continue
			if _stat(str(ch["stat"])) >= int(ch["need"]):
				done[ch["id"]] = int(Time.get_unix_time_from_system())
				_d["coins"] = int(_d["coins"]) + int(ch["coins"])
				toasts.append({"title": "CHALLENGE COMPLETE", "text": str(ch["name"]), "reward": reward_text(ch)})
				if _log(): print("[progress] CHALLENGE COMPLETE: ", ch["id"], " (", ch["name"], ")  ", reward_text(ch))

static func _stat(k: String) -> int:
	_ensure()
	match k:
		"fighters_won":
			var n := 0
			for fid in roster_ids():
				if int(fighter_record(fid)["wins"]) > 0: n += 1
			return n
		"endings": return endings_seen()
		"challenges":
			var n2 := 0
			for id in (_d["done"] as Dictionary).keys():
				if id != "challenges_30": n2 += 1
			return n2
		"tutorial": return 1 if GameConfig.seen_tutorial else 0
		"mastery_best", "mastery_total":   # (fighter mastery: the best level of any fighter / all levels added up)
			var best := 0
			var total := 0
			for fid2 in roster_ids():
				var lv: int = int(mastery(fid2)["level"])
				best = maxi(best, lv)
				total += lv
			return best if k == "mastery_best" else total
		"trial_fighters":   # fighters with every Training combo trial done
			var nt := 0
			for tf in (_d["pf"] as Dictionary).keys():
				if bool((_d["pf"][tf] as Dictionary).get("trials_all", false)): nt += 1
			return nt
		"daily_days": return (_d["daily_cleared"] as Array).size()
		"bought": return (_d["bought"] as Array).size()
		"album_found": return album_progress()["found"]
		"recipes": return (_d["recipes_found"] as Array).size()
		"adv_recipes": return (_d["adv_recipes"] as Array).size()
		"adv_kits":   # (starting kits an Adventure was finished with)
			var nk := 0
			for sk in (_d["stats"] as Dictionary).keys():
				if str(sk).begins_with("adv_kit_"): nk += 1
			return nk
	return int((_d["stats"] as Dictionary).get(k, 0))

## Adventure mixing bench recipes (Adventure.MIX_RECIPES ids): found ones show in full on the bench from then on.
## Known = made at a bench (found: counts for the challenges) or told by the Alchemist's Cart (shown, not counted).
static func adv_recipe_known(id: String) -> bool:
	_ensure()
	return (_d["adv_recipes"] as Array).has(id) or (_d["adv_told"] as Array).has(id)

static func adv_recipe_told(id: String) -> void:
	_ensure()
	if (_d["adv_told"] as Array).has(id): return
	(_d["adv_told"] as Array).append(id)
	save()

## The first Adventure clear opens Heroic Journeys and two more starting kits (Adventure.KITS, locked ones).
static func adv_unlocked() -> bool:
	return _stat("adv_clears") >= 1

static func adv_recipe_found(id: String, fid := "") -> void:
	_ensure()
	if (_d["adv_recipes"] as Array).has(id): return
	(_d["adv_recipes"] as Array).append(id)
	if _log(): print("[progress] adv_recipe ", id, " ", fid)
	_check()
	save()

static func stat(k: String) -> int:
	return _stat(k)

## Re-check the board (things like HOW TO PLAY finished that no event reports). Saves when something completed.
static func refresh() -> void:
	_ensure()
	var before := done_count()
	_check()
	if done_count() != before: save()

static func pop_toast() -> Dictionary:
	return toasts.pop_front() if not toasts.is_empty() else {}

# ------------------------------------------------------------------ coins and the Relic Shop

static func coins() -> int:
	_ensure()
	return int(_d["coins"])

## What the shop sells: [{key, name, price, owned, hint}] (owned = unlocked by any route).
static func shop_items() -> Array:
	var out: Array = []
	for n in PRICE_ITEM.keys():   # match-changing first: shop-only items that join the pool
		out.append(_shop_row("item_" + n, int(PRICE_ITEM[n])))
	for k in ["gallery", "jukebox"]:
		out.append(_shop_row(k, int(PRICE[k])))
	for fid in SECRET:
		if FighterDB.by_id.has(fid):   # (only once the select screen can offer them: see select_roster())
			out.append(_shop_row("fighter_" + fid, int(PRICE.get("fighter_" + fid, 2500))))
	for fid in roster_ids():
		out.append(_shop_row("costume_%s_1" % fid, PRICE_ALT))
		out.append(_shop_row("costume_%s_2" % fid, PRICE_ALT2))
	return out

static func _shop_row(key: String, price: int) -> Dictionary:
	return {"key": key, "name": extra_name(key), "price": price, "owned": is_unlocked(key), "hint": unlock_hint(key)}

## Spend coins on an extra. True if bought.
static func buy(key: String) -> bool:
	_ensure()
	if is_unlocked(key): return false
	var price := -1
	for row in shop_items():
		if row["key"] == key: price = int(row["price"])
	if price < 0 or coins() < price: return false
	_d["coins"] = coins() - price
	_d["spent"] = int(_d.get("spent", 0)) + price
	(_d["bought"] as Array).append(key)
	toasts.append({"title": "UNLOCKED", "text": extra_name(key), "reward": TranslationServer.translate("-%d coins") % price})
	_check()
	save()
	return true

# ------------------------------------------------------------------ items: Relic Album, shop-only items, mixing
# (Item code owner: items-and-economy. Stubs first so Adventure / modes code can call them; filled in below.)

## Album entry for an item kind (Sim.ITEM_NAMES value, e.g. "bomb", "gust_fan"): times P1 found (picked up) it,
## used it (swings / shots / throws) and KO'd someone with it.
static func album(kind_name: String) -> Dictionary:
	_ensure()
	var a: Dictionary = (_d["album"] as Dictionary).get(kind_name, {})
	return {"found": int(a.get("found", 0)), "used": int(a.get("used", 0)), "kos": int(a.get("kos", 0))}

## Is this item kind allowed in matches? Every ordinary kind is; the shop-only and mixed ones once bought / mixed
## (or given by the Adventure mode with give_item).
static func item_unlocked(kind_name: String) -> bool:
	_ensure()
	if not GATED_ITEMS.has(kind_name): return true
	return (_d["items_owned"] as Array).has(kind_name) or (_d["bought"] as Array).has("item_" + kind_name)

## How a gated item is had: "shop" (bought outright), "mix" (a workshop recipe) or "" (an ordinary item).
static func item_source(kind_name: String) -> String:
	if PRICE_ITEM.has(kind_name): return "shop"
	for r in RECIPES:
		if r["out"] == kind_name: return "mix"
	return ""

## Album totals: kinds found, kinds in the album, and the completion percentage.
static func album_progress() -> Dictionary:
	_ensure()
	var found := 0
	for e in Sim.ALBUM:
		if album(str(e[1]))["found"] > 0: found += 1
	var n: int = Sim.ALBUM.size()
	return {"found": found, "total": n, "percent": found * 100 / maxi(n, 1)}

## ProgressWatch's tallies for one fight: {kind_name: {"found": n, "used": n, "kos": n}}. Saves once.
static func album_record(counts: Dictionary) -> void:
	_ensure()
	if counts.is_empty(): return
	var newly: Array = []
	for kn in counts.keys():
		var c: Dictionary = counts[kn]
		if album(str(kn))["found"] == 0 and int(c.get("found", 0)) > 0: newly.append(str(kn))
		for k in ["found", "used", "kos"]:
			if int(c.get(k, 0)) > 0: _album_add(str(kn), k, int(c[k]))
		if int(c.get("kos", 0)) > 0: _add("item_kos", int(c["kos"]))
	for kn in newly:
		toasts.append({"title": "RELIC ALBUM", "text": item_label(kn), "reward": TranslationServer.translate("new entry (%d / %d)") % [album_progress()["found"], Sim.ALBUM.size()]})
	_check()
	save()

## A part the workshop will take: found in a match at least once, or owned.
static func can_mix_part(kind_name: String) -> bool:
	_ensure()
	return album(kind_name)["found"] > 0 or (GATED_ITEMS.has(kind_name) and item_unlocked(kind_name))

## Item kind names the workshop offers as parts (in album order); locked ones are shown greyed by the menu.
static func mix_parts() -> Array:
	var out: Array = []
	for e in Sim.ALBUM:
		var k: int = e[0]
		if k in [Sim.IK_CHEST, Sim.IK_CANNON, Sim.IK_TANK, Sim.IK_CRATE, Sim.IK_BARREL, Sim.IK_BIGCRATE]: continue   # (props aren't parts)
		out.append(str(e[1]))
	return out

## The recipe two parts make (either order), or {}.
static func recipe_for(a: String, b: String) -> Dictionary:
	for r in RECIPES:
		if (r["a"] == a and r["b"] == b) or (r["a"] == b and r["b"] == a): return r
	return {}

## Mix two parts in the workshop. Returns {ok, made (item name or ""), cost, msg}. A good pair makes its item for
## the recipe's cost (the item joins the match pool, the recipe is listed); a pair that makes nothing costs
## MIX_FAIL_COST; a recipe already made costs nothing and does nothing.
static func mix(a: String, b: String) -> Dictionary:
	_ensure()
	if a == b: return {"ok": false, "made": "", "cost": 0, "msg": "Pick two different parts."}
	if not can_mix_part(a) or not can_mix_part(b): return {"ok": false, "made": "", "cost": 0, "msg": "You haven't found both parts yet."}
	var r := recipe_for(a, b)
	if not r.is_empty() and (_d["recipes_found"] as Array).has(r["id"]):
		return {"ok": false, "made": "", "cost": 0, "msg": TranslationServer.translate("You already make the %s from these.") % item_label(str(r["out"]))}
	var cost: int = int(r["cost"]) if not r.is_empty() else MIX_FAIL_COST
	if coins() < cost: return {"ok": false, "made": "", "cost": 0, "need": cost, "msg": TranslationServer.translate("Not enough coins: %d needed.") % cost}   # ("cost" is what was spent: nothing. The bench keeps the two parts)
	_d["coins"] = coins() - cost
	_d["spent"] = int(_d.get("spent", 0)) + cost
	_add("mixes", 1)
	if r.is_empty():
		save()
		return {"ok": false, "made": "", "cost": cost, "msg": TranslationServer.translate("Fizz... %s and %s don't go together.") % [item_label(a), item_label(b)]}
	(_d["recipes_found"] as Array).append(r["id"])
	var out: String = str(r["out"])
	if not (_d["items_owned"] as Array).has(out): (_d["items_owned"] as Array).append(out)
	toasts.append({"title": "NEW RECIPE", "text": item_label(out), "reward": TranslationServer.translate("joins the item pool  ·  -%d coins") % cost})
	_check()
	save()
	return {"ok": true, "made": out, "cost": cost, "msg": TranslationServer.translate("%s + %s = %s! It turns up in matches from now on.") % [item_label(a), item_label(b), item_label(out)]}

## Bitmask of the extra (gated) item kinds allowed in matches: bit i = GATED_ITEMS[i] (same order as
## Sim.GATED_ITEMS). main.gd passes it to Sim.set_rules; online, the host's mask goes with the rules.
static func unlocked_item_mask() -> int:
	var m := 0
	for i in GATED_ITEMS.size():
		if item_unlocked(GATED_ITEMS[i]): m |= 1 << i
	return m

## Adventure mode: hand the player an item kind for keeps (a gated kind joins the match pool; any kind counts as
## found in the album). No coins change hands.
static func give_item(kind_name: String) -> void:
	_ensure()
	if GATED_ITEMS.has(kind_name) and not (_d["items_owned"] as Array).has(kind_name):
		(_d["items_owned"] as Array).append(kind_name)
		toasts.append({"title": "NEW ITEM", "text": item_label(kind_name), "reward": TranslationServer.translate("joins the item pool")})
	_album_add(kind_name, "found", 0)   # (makes sure it shows as found)
	var a: Dictionary = _d["album"][kind_name]
	if int(a.get("found", 0)) == 0: a["found"] = 1
	_check()
	save()

## Adventure mode (and anything else outside the usual events): pay n coins with a reason for the log / toast.
static func give_coins(n: int, reason: String) -> void:
	_ensure()
	if n == 0: return
	_d["coins"] = maxi(0, coins() + n)
	if _log(): print("[progress] coins %+d (%s)" % [n, reason])
	if reason != "": toasts.append({"title": "COINS", "text": reason, "reward": TranslationServer.translate("%+d coins") % n})
	_check()
	save()

## The workshop's recipes, each {id, a, b, out, name, cost, hint, found}: a + b (item kind names, either order)
## make out. found = mixed at least once (otherwise the menu shows only the hint).
static func recipes() -> Array:
	_ensure()
	var out: Array = []
	for r in RECIPES:
		var d: Dictionary = (r as Dictionary).duplicate()
		d["found"] = (_d["recipes_found"] as Array).has(r["id"])
		d["name"] = item_label(str(r["out"]))
		out.append(d)
	return out

## Display name of an item kind name ("gust_fan" -> "Gust Fan"), from Sim.ALBUM.
static func item_label(kind_name: String) -> String:
	for e in Sim.ALBUM:
		if e[1] == kind_name: return TranslationServer.translate(str(e[2]))
	return kind_name.capitalize()

static func _album_add(kind_name: String, k: String, n: int) -> void:
	var al: Dictionary = _d["album"]
	if not al.has(kind_name): al[kind_name] = {}
	var a: Dictionary = al[kind_name]
	a[k] = int(a.get(k, 0)) + n

static func extra_name(key: String) -> String:
	match key:
		"gallery": return TranslationServer.translate("Ending Gallery")
		"jukebox": return TranslationServer.translate("Jukebox")
		"theater": return TranslationServer.translate("Replay Theater")
	if key.begins_with("item_"): return TranslationServer.translate("Item: ") + item_label(key.substr(5))
	if key.begins_with("fighter_"): return TranslationServer.translate("Secret fighter: ") + _fighter_name(key.substr(8))
	if key.begins_with("mut_"): return TranslationServer.translate("Mutator: ") + TranslationServer.translate(key.substr(4).capitalize())
	if key.begins_with("costume_"):
		var n := int(key.substr(key.length() - 1))
		return "%s: %s" % [_fighter_name(key.substr(8, key.length() - 10)), TranslationServer.translate(["Normal", "Alt colours", "Third colours"][clampi(n, 0, 2)])]
	return key

# ------------------------------------------------------------------ costumes

## The costume this fighter wears when you pick it (falls back to 0 if no longer unlocked).
static func chosen_costume(fid: String) -> int:
	_ensure()
	var c: int = int((_d["costume"] as Dictionary).get(fid, 0))
	return c if costumes_unlocked(fid).has(c) else 0

static func set_costume(fid: String, c: int) -> void:
	_ensure()
	if not costumes_unlocked(fid).has(c): return
	(_d["costume"] as Dictionary)[fid] = c
	save()

## Costume for every seat of a match on this machine: seat 0 wears P1's pick (offline only, so every online
## peer draws the same thing), and a second (third...) copy of a fighter takes the next free costume.
static func seat_costumes(s: SimState) -> Array:
	var out: Array = []
	var offline := offline_play()
	for p in s.fighters.size():
		var cid: int = s.fighters[p][D.F_CHAR]
		var want := 0
		if p == 0 and offline and cid >= 0 and cid < FighterDB.defs.size(): want = chosen_costume(str(FighterDB.defs[cid]["id"]))
		var taken: Array = []
		for q in p:
			if s.fighters[q][D.F_ACTIVE] == 1 and s.fighters[q][D.F_CHAR] == cid: taken.append(out[q])
		var avail: Array = [0, 1, 2] if _has_alt2(cid) else [0, 1]
		var c: int = want if avail.has(want) else 0
		var i0: int = avail.find(c)
		for k in avail.size():
			var cand: int = avail[(i0 + k) % avail.size()]
			if not taken.has(cand):
				c = cand
				break
		out.append(c)
	return out

static func _has_alt2(cid: int) -> bool:
	if cid < 0 or cid >= FighterDB.defs.size(): return false
	return ResourceLoader.exists("res://assets/characters/%s/model_alt2.jpg" % FighterDB.model_id(FighterDB.defs[cid]))

static func offline_play() -> bool:
	for a in OS.get_cmdline_user_args() + GameConfig.args:
		if a == "--host" or a.begins_with("--join="): return false
	return true

# ------------------------------------------------------------------ fighters, endings, mutators

## Ids on roster.json (the 12), in select order (secret fighters not included).
static func roster_ids() -> Array:
	var out: Array = []
	for d in FighterDB.defs:
		if not SECRET.has(str(d["id"])) and not str(d["id"]).contains("_"): out.append(str(d["id"]))
	return out

## Fighter indices the select screen should offer: the roster plus any secret fighter that's unlocked (once
## FighterDB loads the secret ones; until then this is just every loaded fighter that isn't a locked secret).
static func select_roster() -> Array:
	var out: Array = []
	for i in FighterDB.defs.size():
		var id := str(FighterDB.defs[i]["id"])
		if not SECRET.has(id) or is_unlocked("fighter_" + id): out.append(i)
	return out

static func unlocked_secrets() -> Array:
	var out: Array = []
	for id in SECRET:
		if is_unlocked("fighter_" + id): out.append(id)
	return out

static func endings_seen() -> int:
	_ensure()
	var n := 0
	for fid in roster_ids():
		if (_d["endings"] as Array).has(fid): n += 1
	return n

static func seen_endings() -> Array:
	_ensure()
	return (_d["endings"] as Array).duplicate()

## Mutator names the combat code exposes in Sim (MUTATORS / MUTATOR_NAMES / PARTY_MUTATORS: an Array of names,
## an Array of [name, ...], or a Dictionary keyed by name). [] while there are none.
static func mutator_names() -> Array:
	var sc: Script = load("res://sim/sim.gd")
	if sc == null: return []
	var cm: Dictionary = sc.get_script_constant_map()
	for k in ["MUTATORS", "MUTATOR_NAMES", "PARTY_MUTATORS"]:
		if not cm.has(k): continue
		var v: Variant = cm[k]
		var out: Array = []
		if v is Dictionary:
			for n in (v as Dictionary).keys(): out.append(str(n))
		elif v is Array:
			for e in (v as Array):
				if e is Array and not (e as Array).is_empty(): out.append(str(e[0]))
				elif e is Dictionary: out.append(str((e as Dictionary).get("name", (e as Dictionary).get("id", ""))))
				else: out.append(str(e))
		return out.filter(func(x): return str(x) != "")
	return []

static func _heavy(fid: String) -> bool:
	var i: int = FighterDB.by_id.get(fid, -1)
	return i >= 0 and bool(FighterDB.defs[i].get("can_lift_heavy", false))

static func _fighter_name(fid: String) -> String:
	var i: int = FighterDB.by_id.get(fid, -1)
	if i >= 0: return str(FighterDB.defs[i]["name"])
	var path := "res://data/fighters/%s.json" % fid
	if FileAccess.file_exists(path):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if raw is Dictionary: return str((raw as Dictionary).get("name", fid))
	return fid.capitalize()

# ------------------------------------------------------------------ Daily Brawl

# ------------------------------------------------------------------ weekly challenges
## Three a week (Monday to Sunday, local time), the same three on every machine: picked from WEEKLY_POOL by the
## week number. Progress is what a stat gained since the week began (the base is taken the first time the game
## looks that week), so a week's work never counts toward the next. Each pays its coins once, with a toast.
## [stat, need, text, coins]
const WEEKLY_POOL := [
	["wins", 10, "Win 10 fights", 250],
	["kos", 40, "Score 40 KOs", 250],
	["pc_count", 6, "Go into Clobber Mode 6 times", 250],
	["perfect_starts", 5, "Get 5 perfect starts", 200],
	["ffa4_wins", 3, "Win 3 four-fighter free-for-alls", 300],
	["adv_shops", 3, "Visit 3 Adventure item shops", 200],
	["items", 40, "Pick up 40 items", 200],
	["vs_matches", 5, "Play 5 Versus matches", 250],
	["hat_tricks", 2, "Score 3 KOs in one fight, twice", 300],
	["fights", 15, "Fight 15 fights", 200],
	["adv_elites", 2, "Win 2 Adventure Elite fights", 300],
	["team_wins", 3, "Win 3 team fights", 250],
	# the party modes (Sim.PARTY_*: Versus, or a Daily Brawl fight that uses one); at most one a week (PARTY_WEEKLY)
	["keeper_wins", 3, "Win 3 rounds of Stone Keeper", 250],
	["hill_wins", 3, "Win 3 rounds of King of the Hill", 250],
	["bombtag_wins", 3, "Win 3 rounds of Bomb Tag", 250],
	["party_pts", 250, "Score 250 points in party modes", 300],
]
## The party-mode entries of WEEKLY_POOL (by stat): a week draws at most one of them.
const PARTY_WEEKLY := ["keeper_wins", "hill_wins", "bombtag_wins", "party_pts"]
const WEEKLY_COUNT := 3

## Week number (weeks since Monday 1970-01-05, local time).
static func week_no(unix := -1.0) -> int:
	var t := Time.get_unix_time_from_system() if unix < 0 else unix
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var days := int(floor((t + bias) / 86400.0))
	return int(floor((days - 4) / 7.0))   # (1970-01-01 was a Thursday: day 4 is the first Monday)

## This week's three: indexes into WEEKLY_POOL.
static func weekly_picks(week := -1) -> Array:
	var w := week_no() if week < 0 else week
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("clobber-weekly-%d" % w)
	var pool: Array = range(WEEKLY_POOL.size())
	var out: Array = []
	for k in WEEKLY_COUNT:
		var i: int = pool.pop_at(rng.randi() % pool.size())
		out.append(i)
		if PARTY_WEEKLY.has(str(WEEKLY_POOL[i][0])):   # (one party challenge is enough: the rest leave the draw)
			pool = pool.filter(func(j): return not PARTY_WEEKLY.has(str(WEEKLY_POOL[j][0])))
	return out

## [{text, need, have, coins, done}] for this week (starts the week's tally if it hasn't begun).
static func weekly() -> Array:
	_ensure()
	_weekly_roll()
	var wk: Dictionary = _d["weekly"]
	_weekly_base_fill(wk)
	var out: Array = []
	for i in weekly_picks(int(wk["week"])):
		var e: Array = WEEKLY_POOL[i]
		var have := clampi(_stat(str(e[0])) - int((wk["base"] as Dictionary).get(str(e[0]), 0)), 0, int(e[1]))
		out.append({"text": str(e[2]), "need": int(e[1]), "have": have, "coins": int(e[3]), "done": (wk["paid"] as Array).has(i)})
	return out

## Days left in this week (1-7).
static func weekly_days_left() -> int:
	var t := Time.get_unix_time_from_system()
	var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var days := int(floor((t + bias) / 86400.0))
	return 7 - posmod(days - 4, 7)

static func _weekly_roll() -> void:
	var w := week_no()
	var wk: Dictionary = _d["weekly"]
	if int(wk.get("week", -1)) == w: return
	var base := {}
	for e in WEEKLY_POOL: base[str(e[0])] = _stat(str(e[0]))
	_d["weekly"] = {"week": w, "base": base, "paid": []}

## A week's tally that began before a stat was in WEEKLY_POOL (a save from an older build) counts it from now on,
## not from the very first game.
static func _weekly_base_fill(wk: Dictionary) -> void:
	var base: Dictionary = wk["base"]
	for e in WEEKLY_POOL:
		if not base.has(str(e[0])): base[str(e[0])] = _stat(str(e[0]))

static func _weekly_check() -> void:
	_weekly_roll()
	var wk: Dictionary = _d["weekly"]
	_weekly_base_fill(wk)
	for i in weekly_picks(int(wk["week"])):
		if (wk["paid"] as Array).has(i): continue
		var e: Array = WEEKLY_POOL[i]
		if _stat(str(e[0])) - int((wk["base"] as Dictionary).get(str(e[0]), 0)) >= int(e[1]):
			(wk["paid"] as Array).append(i)
			_d["coins"] = int(_d["coins"]) + int(e[3])
			toasts.append({"title": "WEEKLY CHALLENGE", "text": TranslationServer.translate(str(e[2])), "reward": TranslationServer.translate("+%d coins") % int(e[3])})

static func today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]

## Today's (or date's) run, the same on every machine: fighter, three stages, the CPUs of each fight (1, 2,
## then 3 of them), CPU levels, and a mutator when the combat code has any.
static func daily_plan(date := "") -> Dictionary:
	if date == "": date = today()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("clobber-daily-" + date)
	var ids := roster_ids()
	if ids.is_empty():
		for d in FighterDB.defs: ids.append(str(d["id"]))
	var fid: String = ids[rng.randi() % ids.size()]
	var stages: Array = []
	var ns: int = Stage.STAGES.size()
	var nb: int = mini(ns, DAILY_BASE_STAGES)   # (the first eight; newer stages come in at the end, below)
	while stages.size() < mini(DAILY_FIGHTS, nb):
		var st := rng.randi() % nb
		if not stages.has(st): stages.append(st)
	var foes: Array = []
	var others: Array = ids.filter(func(x): return str(x) != fid)
	if others.is_empty(): others = [fid]
	for k in DAILY_FIGHTS:
		# no one twice in a fight ("vs Tempo, Tempo, Big Tiki"), unless the roster runs out
		var pool: Array = others.duplicate()
		var f: Array = []
		for j in k + 1:
			if pool.is_empty(): pool = others.duplicate()
			var pick: int = rng.randi() % pool.size()
			f.append(pool[pick])
			pool.remove_at(pick)
		foes.append(f)
	# (no ONE HIT KO in the Daily: every fight turns into a few-second coin flip)
	var muts := mutator_names().filter(func(x): return not str(x) in ["one_hit", "no_stones", "sidestep"])   # (NO STONES and SIDESTEP are Versus rules, not party twists; leaving them out also keeps every day's Brawl what it was)
	var mut: String = str(muts[rng.randi() % muts.size()]) if not muts.is_empty() and rng.randf() < 0.5 else ""
	# a party mode (Sim.PARTY_*) for fight 2 or 3 on about two days in five: most points wins that fight, not the last
	# one standing. Drawn last, so every date keeps the fighter, stages, line-ups and mutator it always had.
	var party := [0, 0, 0]
	if rng.randf() < DAILY_PARTY_CHANCE:
		var pk := 1 + rng.randi() % (DAILY_FIGHTS - 1)
		party[pk] = 1 + rng.randi() % (Sim.PARTY_NAMES.size() - 1)
	# a stage newer than the first eight (Rail Runner, Hollowmoor Manor, Canopy Village, Scrapjaw Yard, Tidewater Aquarium...) takes one fight's place on about a third of
	# days: drawn after everything else, so the other days keep exactly the run they always had (a new stage joining
	# only changes which newer stage those days get)
	if ns > nb and rng.randf() < DAILY_NEW_STAGE_CHANCE:
		var nst := nb + rng.randi() % (ns - nb)
		var slot := rng.randi() % stages.size()
		if not stages.has(nst): stages[slot] = nst
	return {"date": date, "fid": fid, "stages": stages, "foes": foes, "levels": [0.45, 0.6, 0.72], "mutator": mut, "party": party}

const DAILY_PARTY_CHANCE := 0.4
const DAILY_BASE_STAGES := 8          # the stages the Daily drew from before Rail Runner (Stage.RAIL_STAGE) came
const DAILY_NEW_STAGE_CHANCE := 0.34
## The Daily's party mode for fight k (0-based; Sim.PARTY_NONE for a normal fight).
static func daily_party(plan: Dictionary, k: int) -> int:
	var p: Array = plan.get("party", [])
	return int(p[k]) if k >= 0 and k < p.size() else 0

static func daily_best(date := "") -> int:
	_ensure()
	return int((_d["daily"] as Dictionary).get(date if date != "" else today(), 0))

static func daily_cleared(date := "") -> bool:
	_ensure()
	return (_d["daily_cleared"] as Array).has(date if date != "" else today())

## Fights won in that day's best run (for its share code).
static func daily_best_wins(date := "") -> int:
	_ensure()
	return int((_d["daily_w"] as Dictionary).get(date if date != "" else today(), 3 if daily_cleared(date) else 0))

## That day's share code (view/daily_code.gd) for the best run, "" if not played.
static func daily_code(date := "") -> String:
	_ensure()
	if date == "": date = today()
	if not (_d["daily"] as Dictionary).has(date): return ""
	return load("res://view/daily_code.gd").encode(date, str(daily_plan(date)["fid"]), daily_best(date), daily_best_wins(date))

## Friends' results entered from their share codes for that day: [{name, score, wins, code}], best first.
static func daily_friends(date := "") -> Array:
	_ensure()
	var all: Dictionary = _d["daily_friends"]
	var out: Array = (all.get(date if date != "" else today(), []) as Array).duplicate(true)
	out.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	return out

const DAILY_FRIENDS_MAX := 8

## Keep a friend's decoded code for its day (DailyCode.decode result). A code already there is updated (name).
static func add_daily_friend(date: String, name: String, score: int, wins: int, code: String) -> void:
	_ensure()
	var all: Dictionary = _d["daily_friends"]
	var list: Array = all.get(date, [])
	for r in list:
		if str(r["code"]) == code:
			if name != "": r["name"] = name
			all[date] = list
			save()
			return
	list.append({"name": name if name != "" else TranslationServer.translate("Friend %d") % (list.size() + 1), "score": score, "wins": wins, "code": code})
	while list.size() > DAILY_FRIENDS_MAX: list.pop_front()
	all[date] = list
	for d in all.keys():   # (only the last fortnight's are worth keeping)
		if str(d) < _days_ago(14): all.erase(d)
	save()

static func _days_ago(n: int) -> String:
	return Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - n * 86400)

# ------------------------------------------------------------------ save / load

static func _path() -> String:
	var p := OS.get_environment("PROGRESS_FILE")
	return p if p != "" else SAVE

static func _blank() -> Dictionary:
	return {"stats": {}, "done": {}, "coins": 0, "spent": 0, "bought": [], "costume": {}, "pf": {}, "endings": [],
		"daily": {}, "daily_cleared": [], "daily_w": {}, "daily_friends": {},"album": {}, "items_owned": [], "recipes_found": [], "adv_recipes": [], "adv_told": [], "weekly": {}}

static func _ensure() -> void:
	if _loaded: return
	_loaded = true
	if not MutatorsPanel.is_locked.is_valid():   # the Versus MUTATORS panel greys out the ones not unlocked yet
		MutatorsPanel.is_locked = func(n: String) -> bool: return not Progress.is_unlocked("mut_" + n)
	_d = _blank()
	_raw = null
	_file_version = VERSION
	# (SaveFile: the file, else its .bak if the file is damaged (set aside, not deleted), else a fresh start)
	var c := SaveFile.load_cfg(_path())
	if c == null: return
	_file_version = maxi(0, SaveFile.as_int(c.get_value("progress", "version", 0)))
	if _file_version > VERSION:
		# a newer build's save (a Steam beta, say): keep a copy as it was, read what this build understands and
		# write its unknown keys back untouched (_raw), so going back to the newer build loses nothing
		var keep := _path() + ".v%d" % _file_version
		if not FileAccess.file_exists(keep): SaveFile.save_cfg(c, keep, false)
	elif _file_version < VERSION:
		_migrate(c, _file_version)
	_raw = c
	for k in _d.keys():
		if not c.has_section_key("progress", k): continue
		var v: Variant = _clean(k, c.get_value("progress", k))
		if v != null: _d[k] = v

## Older saves brought up to VERSION, in place (from: the file's version, 0 = written before it was stamped).
## Version 1 is the first: nothing to do yet. A later format change adds its step here ("if from < 2: ...").
static func _migrate(_c: ConfigFile, _from: int) -> void:
	pass

## A value read from progress.cfg made safe to use: the type _blank() has for it, every number clamped, lists
## and tables capped (SaveFile.MAX_ITEMS), entries of the wrong type dropped. null: unusable (the default stays).
static func _clean(k: String, v: Variant) -> Variant:
	match k:
		"coins", "spent":
			return clampi(SaveFile.as_int(v), 0, 1000000000000) if SaveFile.is_num(v) else null
		"stats", "done", "daily", "daily_w":
			return SaveFile.int_dict(v) if v is Dictionary else null
		"costume":
			return SaveFile.int_dict(v, 0, COSTUMES - 1) if v is Dictionary else null
		"bought", "endings", "daily_cleared", "items_owned", "recipes_found", "adv_recipes", "adv_told":
			return SaveFile.str_array(v) if v is Array else null
		"album":
			if not v is Dictionary: return null
			var al := {}
			for kind in v:
				if al.size() >= SaveFile.MAX_ITEMS: break
				if v[kind] is Dictionary: al[str(kind)] = SaveFile.int_dict(v[kind])
			return al
		"pf":
			if not v is Dictionary: return null
			var pf := {}
			for fid in v:
				if pf.size() >= SaveFile.MAX_ITEMS: break
				if not v[fid] is Dictionary: continue
				var r := {}
				for rk in v[fid]:
					var x: Variant = v[fid][rk]
					var want: Variant = PF_DEFAULTS.get(str(rk))
					if want is bool: r[str(rk)] = SaveFile.as_bool(x)
					elif want is String: r[str(rk)] = str(x) if (x is String or x is StringName) else ""
					elif want is int or SaveFile.is_num(x): r[str(rk)] = maxi(0, SaveFile.as_int(x))
					elif x is String: r[str(rk)] = str(x).left(64)
					# ("mastery": the milestone ids already paid. A list: dropped here before 2026-11-27, so every
					# milestone was paid again, coins and toasts, the first time a fighter did anything after a restart)
					elif x is Array: r[str(rk)] = SaveFile.str_array(x)
				pf[str(fid)] = r
			return pf
		"daily_friends":
			if not v is Dictionary: return null
			var all := {}
			for date in v:
				if all.size() >= 64: break
				if not v[date] is Array: continue
				var list: Array = []
				for e in v[date]:
					if list.size() >= DAILY_FRIENDS_MAX: break
					if e is Dictionary:
						list.append({"name": str(e.get("name", "")).left(32), "score": maxi(0, SaveFile.as_int(e.get("score", 0))),
							"wins": maxi(0, SaveFile.as_int(e.get("wins", 0))), "code": str(e.get("code", "")).left(64)})
				all[str(date)] = list
			return all
		"weekly":
			if not v is Dictionary or not v.has("week") or not v.get("base") is Dictionary or not v.get("paid") is Array: return {}
			return {"week": SaveFile.as_int(v["week"], -1), "base": SaveFile.int_dict(v["base"]), "paid": SaveFile.int_array(v["paid"], 0, WEEKLY_POOL.size() - 1, 64)}
	return v if typeof(v) == typeof(_blank()[k]) else null

static func save() -> void:
	_ensure()
	var c := ConfigFile.new()
	for k in _d.keys(): c.set_value("progress", k, _d[k])
	c.set_value("progress", "version", maxi(VERSION, _file_version))
	if _raw != null:   # (keys a newer build wrote, kept as they were)
		for sec in _raw.get_sections():
			for k in _raw.get_section_keys(sec):
				if not c.has_section_key(sec, k): c.set_value(sec, k, _raw.get_value(sec, k))
	SaveFile.save_cfg(c, _path())

## Tests: forget everything in memory (and on disk when wipe).
static func reset(wipe := false) -> void:
	_d = _blank()
	_loaded = true
	_raw = null
	_file_version = VERSION
	toasts.clear()
	if wipe: save()

static func _add(k: String, n: int) -> void:
	var st: Dictionary = _d["stats"]
	st[k] = int(st.get(k, 0)) + n

static func _max(k: String, n: int) -> void:
	var st: Dictionary = _d["stats"]
	st[k] = maxi(int(st.get(k, 0)), n)

static func _pf(fid: String) -> Dictionary:
	var pf: Dictionary = _d["pf"]
	if not pf.has(fid): pf[fid] = {}
	return pf[fid]

static func _pf_add(fid: String, k: String, n: int) -> void:
	var r := _pf(fid)
	r[k] = int(r.get(k, 0)) + n

static func _pf_max(fid: String, k: String, n: int) -> void:
	var r := _pf(fid)
	r[k] = maxi(int(r.get(k, 0)), n)
