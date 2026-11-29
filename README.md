<p align="center">
  <img src="docs/screenshots/logo.png" alt="Clobberstone" width="520">
</p>

<p align="center"><b>A chaotic 4-player 3D arena brawler.</b><br>
Grab the three Clobberstones, transform, and clobber everyone.</p>

<p align="center">
  <img src="docs/screenshots/keyart.jpg" alt="Clobberstone key art" width="100%">
</p>

## About

Clobberstone is a couch-party arena fighter in the spirit of the late-90s arcade brawlers, built from scratch
in **Godot 4.7** with all-original characters, stages, art, music and voices.

Up to four players fight across stages that fall apart under them: docks that break loose into a skydive, foundries
that flood with molten metal, a clocktower whose great hand sweeps the square. Pick up whatever is lying around and
use it: swords, bombs, rocket hammers, magnets, storm blades and more. Collect all three **Clobberstones** to go into
**Clobber Mode**, a huge powered-up form with its own super moves, until it runs out and the stones scatter again.

## Screenshots

| | |
|---|---|
| ![Four-player fight on Skyhook Dock](docs/screenshots/fight_skyhook.jpg) | ![Clocktower Square](docs/screenshots/fight_clocktower.jpg) |
| ![Stormbreak Galleon](docs/screenshots/fight_galleon.jpg) | ![Frostpeak Observatory](docs/screenshots/fight_frost.jpg) |
| ![Sunscorch Ruins](docs/screenshots/fight_ruins.jpg) | ![Main menu](docs/screenshots/main_menu.jpg) |
| ![Adventure map](docs/screenshots/adventure_map.jpg) | ![Adventure shop](docs/screenshots/adventure_shop.jpg) |
| ![Quick Fight with the first-fight controls card](docs/screenshots/quick_fight.jpg) | ![Clobber Mode auras: Sir Snapdragon and Bruno Boilerbelly](docs/screenshots/aura_snapdragon_bruno.jpg) |
| ![Clobber Mode auras: Luna Lark and Tempo](docs/screenshots/aura_luna_tempo.jpg) | ![Clobber Mode auras: Kit Kaboom and Marquis Ribbit](docs/screenshots/aura_kit_ribbit.jpg) |
| ![Adventure: choose a starting kit](docs/screenshots/adventure_start.jpg) | ![Adventure mixing bench with 16 recipes](docs/screenshots/adventure_bench.jpg) |
| ![Two stones callout](docs/screenshots/two_stones.jpg) | ![Fighter select with pads joining](docs/screenshots/select_join.jpg) |
| ![Colour assist: shapes on stones and players](docs/screenshots/colour_assist.jpg) | ![Adventure in Simplified Chinese](docs/screenshots/adventure_zh.jpg) |
| ![King of the Hill party mode](docs/screenshots/mode_hill.jpg) | ![Bomb Tag party mode](docs/screenshots/mode_bomb.jpg) |
| ![On-screen keyboard for joining online with a pad](docs/screenshots/online_keyboard.jpg) | ![Graphics settings](docs/screenshots/graphics_settings.jpg) |
| ![Photo mode](docs/screenshots/photo_mode.jpg) | ![A picture taken in photo mode](docs/screenshots/photo_picture.jpg) |
| ![Training tools: info display and combo trials](docs/screenshots/training.jpg) | ![Captions for voice lines](docs/screenshots/captions.jpg) |
| ![A first-time card for a party mode](docs/screenshots/intro_card.jpg) | ![Main menu in Japanese](docs/screenshots/menu_ja.jpg) |

## Features

- **The stone race**: CPUs fight over loose Clobberstones, and anyone one stone short of Clobber Mode is called out on screen.
- **12 fighters**: six fast ones (Zazzy Voltz, Sir Snapdragon, Kit Kaboom, Marquis Ribbit, Luna Lark, Tempo) and six
  heavies (Bruno Boilerbelly, Mama Mammoth, Big Tiki, Captain Crabhammer, Grizzle Grumbs, Dozer), each with two
  specials and a Clobber Mode form with its own aura (lightning, dragonfire, gears, frost, steam and more).
- **13 stages with live hazards**: Skyhook Dock, Gearworks Foundry, Clocktower Square, Rivetworks Depot, Stormbreak
  Galleon, Sunscorch Ruins, Frostpeak Observatory, Clawtrap Arcade, Rail Runner, Hollowmoor Manor, Canopy Village,
  Scrapjaw Yard and Tidewater Aquarium. Many have something to hit: Skyhook Dock's cargo winch swings its net across
  the dock (and a zip line runs down from the moored airship's gondola), Gearworks Foundry's ladle pours molten iron
  along a channel, Clocktower Square's bell knocks everyone near it over, Rivetworks Depot's cargo cart races down its
  track, Stormbreak Galleon's wheel heels the ship over
  and swings the boom across the cabin roof, Castaway Island's X digs up an item, Sunscorch Ruins' sun idol sends a
  stone ball down its lane, Frostpeak Observatory's snowball cannon fires a volley at your nearest foe, Clawtrap
  Arcade's pinball bumpers bounce anyone who touches them, Rail Runner's signal lever, the Manor's trapdoor lever,
  Scrapjaw Yard's magnet crane, the Aquarium's flood valve.
- **27 items** from chests and crates: weapons, guns, throwables, charms and gadgets, with an item switch to pick
  which ones appear.
- **Modes**
  - **Quick Fight**: one press from the main menu: your last fighter (a random one the first time) against three
    Easy CPUs on a random stage, a 3-minute KO race with lots of items; REMATCH runs it again in one press. The
    first one shows a short controls card.
  - **Arcade**: seven fights with a road to choose, a co-op Gauntlet and two bosses (the Brass Colossus and the
    Eclipse Idol), on three difficulties (Hard pays 1.5x the coins, Easy 0.75x).
  - **Adventure**: a roguelite journey across a branching map in two themed acts: pick 1 of 3 starting kits, then
    fights with rule twists, elites, treasure, shops, rest stops, 15 events, 21 relics (several with a price, some
    built around Clobber Mode) and a mixing bench with 16 recipes (specials, tuned weapons, Stone Shards and
    Clobber Tonics) that you discover for good. Your first clear opens Heroic Journeys and two more kits. Shopping
    never lowers your score.
  - **Versus**: up to four local players and CPUs, free-for-all or teams, with party mutators. Modes (the MODE
    button on the stage screen): Last One Standing, KO Race, and three party modes with respawns, most points at
    the time limit: **Stone Keeper** (a point a second per stone held, 5 in Clobber Mode), **King of the Hill**
    (2 points a second alone in the ring, 1 every 2 s when it's shared; it moves every 20 s) and **Bomb Tag** (hit someone to pass the lit bomb; score while
    you don't have it; it blows every 20 s). All of them work online.
  - **Survival**, **Boss Rush**, **Training** (a dummy that never goes down, with stance / CPU level / shield
    block / quick-roll / stones / item settings, an info read-out of damage, combo and frame data, record &
    playback of the dummy, position resets and three combo trials per fighter) and a guided **How to Play** lesson.
  - **Online**: host or join over the internet with rollback netcode; latecomers watch the match live. Share a short
    join code, type it with a pad on the on-screen keyboard, or rejoin a recent host in one press.
- **Extras**: 78 challenges plus weekly challenges, a Daily Brawl (some days one fight is a party mode), a Relic Shop with costumes and unlocks, fighter
  mastery titles and frames, a jukebox, a gallery, and a replay theater that can export clips as video.
- **Accessibility** (Options > Accessibility): colour assist (a symbol on each Clobberstone, a shape for each player,
  and stone colours that every kind of colour blindness can tell apart), colour-blind player colours, screen shake from
  off to 100%, reduced flashing, a bigger HUD for TVs (up to 125%), hold-to-get-up instead of mashing, and
  captions for the announcer or for every voice line (fighters' lines with their name in the player's colour).
- **Graphics presets** LOW / MEDIUM / HIGH / ULTRA (or CUSTOM: render scale, shadows, anti-aliasing, glow, effects),
  picked for your graphics card on first launch.
- **Photo mode** (pause menu in local fights, or G / R3 in the replay theater): freeze the fight, fly a free camera
  round any fighter, pick a look (warm, cool, black & white, high contrast, vignette, focus blur), add a logo frame and
  save a PNG (window size or 2x) to the screenshots folder.
- **Safe saves**: every save is written atomically with a backup copy; a damaged file is set aside, never lost.
- English, Simplified Chinese and Japanese.

## Controls

Gamepads work out of the box (up to four). Keyboard:

| Action | Player 1 | Player 2 (numpad) |
|---|---|---|
| Move | W A S D | Arrow keys |
| Attack | J | Numpad 1 |
| Jump | Space | Numpad 0 |
| Action (grab / pick up / throw) | L | Numpad 3 |
| Drop item | K | Numpad 2 |
| Specials | U, I | Numpad 4, 5 |

**Up to four on one PC.** On the character select, press any button on a free pad to join as the next free
player (keyboard 2: Numpad Enter). The box under the fighters shows who plays on what ("P3 Pad 1 (Xbox pad)")
and which pads are still free; a pad buzzes when it takes a seat. The pad you used in the menus plays P1 with
keyboard 1. To give P1 to the keyboard instead, press Back / Share / − on that pad and it moves to a seat of its
own (press it again to move back). Keyboard 1 + keyboard 2 + two pads makes four players. Pads can be plugged in
or pulled out at any time. If a pad disconnects mid-fight, the game pauses with "P2's controller disconnected".
Plug it back in, or press any button on another pad, to carry on.

**Options > Controls** has a page for each player (P1–P4). Each player can rebind their own pad buttons (Attack,
Drop, Jump, Action, and the two special shortcuts) and their keyboard keys (P1: keyboard 1, P2: keyboard 2),
and each page has its own reset. Player 2 also has a laptop layout there. Bindings are saved. F11 toggles fullscreen.

## Handhelds and low-end PCs

The game recognises a handheld gaming PC (ROG Ally, Legion Go, MSI Claw, Steam Deck and the like) the first time it
runs and starts with settings that suit one: fullscreen, a 60 frames-a-second cap, larger small text, and the
MEDIUM graphics preset with AUTO RESOLUTION on. Everything is played with the built-in pad, including text entry.
All of it can be changed under **Options**:

- **FRAME RATE**: VSYNC, or a cap of 30, 40, 45, 60, 90, 120 or 144. A lower cap is the biggest battery saver.
- **GRAPHICS SETTINGS > AUTO RESOLUTION**: draws the 3D world a little smaller while a fight can't hold the frame
  rate (the HUD stays sharp), and goes back up when there is room.
- **GRAPHICS SETTINGS > RENDERER: LIGHT**: a simpler renderer with about a quarter less work for the graphics
  card. It starts the next time the game is opened. If it ever fails to start, the game goes back to STANDARD.
  **STANDARD DX12** and **LIGHT DX12** are the same two drawn with DirectX 12 instead of Vulkan, for a machine
  whose Vulkan driver draws the picture wrongly. Whether it is faster or slower depends on the machine: the
  benchmark tells you what it does on yours.
- **GRAPHICS SETTINGS > BENCHMARK**: half a minute of a four-fighter match with the frame rate uncapped, then
  what the machine made of it at the settings it is on: frames a second on average and in the slowest moments,
  the graphics card's time per frame, and whether there is room to spare. Run it once per power mode, preset or
  renderer to compare them. Every result is also added to `benchmark.txt` in the game's data folder
  (`%APPDATA%\Godot\app_userdata\Clobberstone`).
- **ACCESSIBILITY > TEXT SIZE: LARGE** and **HUD SIZE** for a small screen or a TV across the room.
- A paused fight on a handheld is drawn 30 times a second, and a minimised window 10 times a second.
- **Pause menu > FRAME RATE DISPLAY** shows the frame rate, the graphics card's time per frame, the 3D resolution,
  the preset and the renderer in a corner of the fight: handy while tuning a handheld's power mode.

If the game suddenly runs many times slower than it should on a PC with a good graphics card, other programs have
probably filled the card's memory (local AI tools that keep their models loaded, a second game): the benchmark
says so when that is the case, and `python tools/vram_holders.py` lists who holds it. Close them and it is back.

If the picture is wrong or the game won't start on a PC, these launch options pick another way of drawing it:
`--rendering-driver d3d12`, `--rendering-driver vulkan`, or `--rendering-driver opengl3 --rendering-method
gl_compatibility` (the plainest, for old graphics cards). `--gfx=low` starts on the LOW preset.

## Download and play

There is no ready-made download here yet: build it yourself (below).

## Building it yourself

- **Edit**: open `game/project.godot` in Godot 4.7.2 (`EDIT_GAME.bat`). `PLAY.bat` runs the project straight from
  the editor binary.
- **A local exe**: `MAKE_EXE.bat` builds `build/Game/Clobberstone.exe` and puts a shortcut on the desktop;
  `tools/build_exe.sh` builds the one-file exe.
- **Tests**: headless Godot scripts in `game/tests/` (for example
  `godot --headless --path game --script res://tests/sim_test.gd`).

The Godot editor and the Windows export template are not stored in the repository: put
`Godot_v4.7.2-stable_win64.exe` and `Godot_v4.7.2-stable_win64_console.exe` in `tools/`, and
`windows_release_x86_64.exe` in `tools/templates/`.

## Project layout

| Folder | What's in it |
|---|---|
| `game/sim/` | The deterministic fight simulation (fixed-point, rollback-safe): fighters, items, stages, bosses |
| `game/view/` | Everything you see and hear: 3D views, HUD, menus, modes, progression, online play |
| `game/net/` | Rollback netcode, lobby and spectators |
| `game/assets/` | Models, animations, textures, music, sound effects and voices |
| `game/data/` | Fighter definitions, roster, translations |
| `art/` | Source art and the asset log (how every generated asset was made) |
| `tools/` | Build, test, art and audio scripts |

## Credits

Made by William, with Claude (Anthropic) as co-developer. Characters, stages and item art were generated with
Higgsfield and finished by hand; see `art/ASSET_LOG.md` for every prompt. Fonts: Luckiest Guy (Apache License 2.0) and Noto
Sans SC (SIL Open Font License).

*Clobberstone is an original game. It is not affiliated with or endorsed by any other game or publisher.*
