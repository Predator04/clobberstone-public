## Autoload (project.godot [autoload] Boot): runs before the first scene is loaded.
##
## 1. Sets the graphics setting's MSAA on the window, once, for the whole session (Gfx.apply_viewport).
## Why so early: changing multisampling (MSAA) on a viewport that already has 3D resources loaded leaves the
## renderer 5 to 50 times slower until the game is restarted, even after switching back (measured 2026-11-26 on an
## RTX 3080 Ti with tests/msaa_probe.gd: FXAA 1.5 ms of graphics-card time a frame; MSAA 2x switched on in
## mid-fight 7.9 ms, 4x 71 ms, back to FXAA 16 ms; a game STARTED on MSAA 2x 1.6 ms). So MSAA is chosen here,
## before anything is loaded, and Gfx never changes it again (Gfx.aa_boot): a setting that wants another MSAA
## changes everything else at once and the MSAA the next time the game opens.
## (2026-11-27: the slowness was very likely one of the passing "slow spells" that any rebuild of the 3D buffers
## can bring on, see Gfx.upscaler_boot; each state was only measured for a few seconds. The rule stays: a rebuild
## not made is a spell not risked. The spells themselves came from a graphics card whose memory other programs
## had nearly filled: view/perf_guard.gd, SLOW SPELLS.)
##
## 2. RENDERER: LIGHT (GameConfig.renderer, Options > GRAPHICS SETTINGS): Godot picks its renderer before any
## script runs, so a game that wants the light one (Godot's Mobile renderer; about a quarter less graphics-card
## work than Forward+ here, measured 2026-11-27 on five stages) starts itself again with --rendering-method mobile
## and closes: one or two seconds, once a launch. The DX12 choices (Windows) add --rendering-driver d3d12 the same
## way: DirectX 12 instead of Vulkan, for a machine whose Vulkan driver draws wrongly. Safety net: every start on
## another renderer leaves a marker (TRIAL) that the restarted copy takes away once it has drawn TRIAL_FRAMES
## frames; if the next start still finds it, that renderer never got going on this machine, and the setting goes
## back to STANDARD by itself.
## The engine keeps its own command-line options to itself (OS.get_cmdline_args() never shows --rendering-method,
## --rendering-driver, --log-file, --quit-after, --fullscreen ...: checked 2026-11-27), so the restarted copy is
## told who it is through the environment (RESTARTED), and any engine option the player started the game with
## (a --fullscreen or --resolution on a shortcut) is not carried over to it. The game's own options after "--" are.
##
## 3. Slows the game's drawing while its window is MINIMISED (MINIMISED_FPS): nobody can see it, and drawing 60
## or 120 frames a second into nothing runs the battery down and the fan up. The fight keeps its 60 ticks a second
## (an online match goes on) and it is back at full speed within half a second of being restored. Only when
## minimised, never merely out of focus: a window that is still on screen may be being recorded or streamed, and
## a handheld's side panel (where players watch the frame rate while they tune the power mode) takes the focus
## too. Not in a test, screenshot or demo run.
extends Node

const MINIMISED_FPS := 10
const TRIAL := "user://renderer_trial"
const TRIAL_FRAMES := 300
const RESTART_LOG := "godot_restarted.log"   # user://logs/: the log of the copy started on another renderer
const RESTARTED := "CLOBBERSTONE_RESTARTED"   # environment variable: set for the copy this one starts

var _throttle := false
var _trial_left := 0
var _check_in := 0.0

func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # (a paused fight can be minimised too)
	GameConfig.load_settings()
	if _renderer_check(): return
	Gfx.apply_viewport(get_tree().root)
	_throttle = _normal_run()
	if Handheld.is_handheld(): print("[boot] handheld (%s)" % Handheld.why)

func _process(delta: float) -> void:
	if _trial_left > 0:
		_trial_left -= 1
		if _trial_left == 0 and FileAccess.file_exists(TRIAL):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(TRIAL))   # (it runs: the renderer is fine here)
	if not _throttle:
		if _trial_left <= 0: set_process(false)
		return
	_check_in -= delta
	if _check_in > 0.0: return
	_check_in = 0.5
	var hidden := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED
	GameConfig.set_idle_cap(MINIMISED_FPS if hidden else 0)

## True when the game is starting itself again on the other renderer (this copy is about to close).
func _renderer_check() -> bool:
	var now := RenderingServer.get_current_rendering_method()
	var args := OS.get_cmdline_args()
	if OS.get_environment(RESTARTED) != "":
		# this is the copy the game started on the renderer it wanted: never restart again from here, and take the
		# marker away only once frames have been drawn (a renderer that starts and then dies leaves it behind)
		GameConfig.renderer_forced = true
		if FileAccess.file_exists(TRIAL): _trial_left = TRIAL_FRAMES
		return false
	if not _normal_run() or not GameConfig.RENDERER_METHODS.has(now): return false
	if OS.has_feature("editor") and EngineDebugger.is_active(): return false   # (F5 in the editor: stay attached)
	var pick := clampi(GameConfig.renderer, 0, GameConfig.renderer_count() - 1)
	var want := String(GameConfig.RENDERER_NAMES[pick])
	# STANDARD never restarts: what the engine started on by itself (Vulkan, or its own fallback) is the standard
	if pick == 0 or GameConfig.renderer_is_current(now, RenderingServer.get_current_rendering_driver_name()):
		if FileAccess.file_exists(TRIAL): DirAccess.remove_absolute(ProjectSettings.globalize_path(TRIAL))
		return false
	if FileAccess.file_exists(TRIAL) and Time.get_unix_time_from_system() - FileAccess.get_modified_time(TRIAL) < 20:
		# a marker only seconds old: another copy is starting on that renderer right now (the game was opened twice
		# in quick succession). Not a failure: leave the setting alone and carry on as this copy is.
		print("[boot] another copy is starting on the %s renderer just now: staying as I am" % want)
		return false
	if FileAccess.file_exists(TRIAL):
		# the last start on that renderer never ran long enough to clear its marker: give it up
		print("[boot] the %s renderer did not start last time: back to STANDARD" % want)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TRIAL))
		GameConfig.renderer = 0
		GameConfig.save_settings()
		return false
	var f := FileAccess.open(TRIAL, FileAccess.WRITE)
	if f != null:
		f.store_string(want)
		f.close()
	var again := PackedStringArray(args)
	again.append("--rendering-method")
	again.append(String(GameConfig.RENDERER_METHODS[pick]))
	if OS.get_name() == "Windows":
		again.append("--rendering-driver")
		again.append(String(GameConfig.RENDERER_DRIVERS[pick]))
	# its own log file: this copy still holds logs/godot.log open when that one starts, which would leave the
	# copy that actually plays with no log at all (seen in the built game, 2026-11-27)
	again.append("--log-file")
	again.append(OS.get_user_data_dir().path_join("logs").path_join(RESTART_LOG))
	var user := OS.get_cmdline_user_args()
	if not user.is_empty():
		again.append("--")
		again.append_array(user)
	OS.set_environment(RESTARTED, want)   # (inherited by the copy)
	var started := OS.create_process(OS.get_executable_path(), again)
	OS.unset_environment(RESTARTED)
	if started <= 0:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TRIAL))   # (couldn't start a second copy: carry on as we are)
		return false
	print("[boot] starting again on the %s renderer" % want)
	get_tree().quit()
	return true

## An ordinary run of the game: no test script, no debug or screenshot argument. (A run started with the engine's
## own --quit-after can't be told apart: see the note on engine options at the top.)
static func _normal_run() -> bool:
	if DisplayServer.get_name() == "headless": return false
	var ml := Engine.get_main_loop()
	if ml != null and ml.get_script() != null: return false
	if Progress.debug_run(): return false
	if OS.get_environment("MENU_SHOT") != "" or OS.get_environment("MENU_SCREEN") != "": return false
	for a in OS.get_cmdline_user_args():
		if a == "--demo" or a.begins_with("--theater-video") or a.begins_with("--gear-test"): return false
	return true
