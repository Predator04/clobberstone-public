## AUTO RESOLUTION (Options, on by default): keeps a fight at 60 on a weak graphics card.
## Once a second it looks at the frame rate and at how long the graphics card took per frame. If the fight is under
## 54 fps for three seconds running AND the card is what is slow (its time fills most of the frame), the 3D world is
## drawn smaller and upscaled (FSR; the HUD stays sharp). When the card has room again it steps back up. It never
## goes under half resolution, and it does nothing at all on a machine that already holds 60: there the card's time
## is far under a frame. A slow PROCESSOR is not helped by a smaller picture, so that case is left alone.
## With FRAME RATE capped under 60 (30 / 40 / 45, a handheld on battery) the cap is what it protects: all the
## thresholds below are for 60 and scale with the frame's length (target()).
## Added by main.gd for fights; the menus don't need it. Gfx.res_scale holds the result for the session.
##
## SLOW SPELLS. Whenever Godot rebuilds its 3D buffers (the 3D scale changes, the window changes size) there is a
## small chance that the graphics card runs up to eleven times slower for about eight seconds and then recovers by
## itself (Gfx.upscaler_boot has the measurements). That is not a weak card, and shrinking the picture for it would
## be wrong twice over (it is not needed, and the next rebuild is another roll of the dice). So after a rebuild,
## a reading more than twice what the size predicts is waited out for up to SPELL_WAIT seconds before anything is
## decided.
## (Their cause, found 2026-11-27: the test PC's graphics card had 9.4 of its 12 GB held by two local AI model
## servers all along. A rebuild needs the old and the new buffers at once; on a card that full, Windows puts the new
## ones in ordinary memory, where drawing is many times slower, and moves them onto the card some seconds later.
## With another 0.8 GB taken the game stayed there for good: 38 ms a frame instead of 1.5. The benchmark tells the
## player when that is what is wrong: view/bench.gd, GRAPHICS MEMORY. The waiting rule stays: it is right for any
## card that is nearly full.)
class_name PerfGuard
extends Node

const LOW_FPS := 54.0
const GPU_BUSY_MS := 10.0      # the card took this long or more per frame: it is the bottleneck
const GPU_TARGET_MS := 12.0    # aim: the card's work fits a 60 fps frame with room to spare
const RAISE_BELOW_MS := 10.5   # step back up when the next size up is predicted to stay under this
const MIN_SCALE := 0.5
const STEP_UP := 0.1
const SPELL_WAIT := 10         # seconds a much-too-slow reading after a rebuild is given to pass
const SPELL_FACTOR := 2.0      # "much too slow": this many times what the new size predicts
const PROBE_FIRST := 30        # seconds of holding the frame rate at a reduced size before the next size up is simply tried
const PROBE_MAX := 240         # ... doubling after each try that failed, up to this
const PROBE_WATCH := 10        # seconds a try is watched: a drop within them puts the old size back

var _frames := 0
var _usec := 0
var _gpu := 0.0
var _last := 0
var _low := 0          # seconds in a row under LOW_FPS with a busy card
var _room := 0         # seconds in a row with room to step up
var _held := 0         # seconds in a row at a reduced size with the frame rate held but no room by the card's time
var _probe_wait := PROBE_FIRST
var _probing := 0      # seconds since a try of the next size up (0: none being watched)
var _probe_from := 1.0 # the size the try came from
var _settle := 3       # seconds to skip (loading, a change of size)
var _vp: RID
var log_changes := false
var _built_for := []   # [window size, 3D scale] the buffers were last seen built for
var _last_ms := 0.0    # the last full second's graphics-card time, and the 3D scale it was at
var _last_scale := 1.0
var _expect_ms := 0.0  # what the current size should cost, going by the last reading before the rebuild (0: unknown)
var _spell_left := 0   # seconds a slow reading may still be waited out
var spells_waited := 0 # (for the log and the tests)
var last_fps := 0.0    # the last full second's frame rate and graphics-card time (the on-screen readout, main.gd)
var last_gpu_ms := 0.0
var _measuring := false
var held := false      # the benchmark is running: the 3D resolution stays exactly where it is (view/bench.gd)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_vp = get_viewport().get_viewport_rid()
	_last = Time.get_ticks_usec()
	log_changes = "--perf-log" in OS.get_cmdline_user_args()
	_measure_if_needed()

## The graphics card's time is only measured while something reads it (AUTO RESOLUTION, the readout, the log).
func _measure_if_needed() -> void:
	var want := _on() or held or GameConfig.perf_shown() or log_changes
	if want == _measuring: return
	_measuring = want
	RenderingServer.viewport_set_measure_render_time(_vp, want)

func _on() -> bool:
	if not GameConfig.auto_res or DisplayServer.get_name() == "headless": return false
	if OS.get_environment("PERF_GUARD_ON") == "1": return true   # (tests/perf_guard_live.gd: on under a test script too)
	var ml := Engine.get_main_loop()
	return ml == null or ml.get_script() == null   # (not under a test script: the benchmarks measure the real thing)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := now - _last
	_last = now
	var deciding := _on() and not held
	if not deciding and not held and Gfx.res_scale != 1.0: _set_scale(1.0)
	_measure_if_needed()
	if not _measuring: return
	if dt > 250000 or GameConfig.extra_cap_on():   # a hitch (loading, the window dragged), or the frame rate is held down on purpose (minimised; a handheld's pause menu over an online match): not a sign of a slow card
		_frames = 0; _usec = 0; _gpu = 0.0
		_low = 0; _room = 0; _held = 0
		return
	_frames += 1
	_usec += dt
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	if _usec < 1000000: return
	var fps := _frames * 1e6 / _usec
	var gpu_ms := _gpu / _frames
	_frames = 0; _usec = 0; _gpu = 0.0
	last_fps = fps
	last_gpu_ms = gpu_ms
	if log_changes: print("[perf] %.0f fps, graphics card %.1f ms a frame, 3D at %d%%" % [fps, gpu_ms, roundi(Gfx.res_scale * 100.0)])
	if not deciding: return
	var v := get_viewport()
	var now_for := [DisplayServer.window_get_size(), v.scaling_3d_scale]
	if now_for != _built_for:   # the 3D buffers were rebuilt since the last reading (by us or by a setting)
		var same_window: bool = _built_for.size() == 2 and _built_for[0] == now_for[0]
		_expect_ms = _last_ms * pow(float(now_for[1]) / maxf(_last_scale, 0.01), 2.0) if same_window and _last_ms > 0.0 else 0.0
		_spell_left = SPELL_WAIT
		_built_for = now_for
	if _settle > 0:
		_settle -= 1
		return
	if spell(gpu_ms): return
	_last_ms = gpu_ms
	_last_scale = float(now_for[1])
	step(fps, gpu_ms, target())

## A slow spell after a rebuild? True while this second's reading is one to wait out (see SLOW SPELLS above).
func spell(gpu_ms: float) -> bool:
	if _spell_left <= 0 or _expect_ms <= 0.0: return false
	if gpu_ms > _expect_ms * SPELL_FACTOR:
		if _spell_left == SPELL_WAIT:
			spells_waited += 1
			if log_changes: print("[perf] a slow spell after the 3D buffers were rebuilt (%.1f ms; %.1f expected): waiting it out" % [gpu_ms, _expect_ms])
		_spell_left -= 1
		return true
	_spell_left = 0
	return false

## The frame rate being protected: 60, or the FRAME RATE cap when that is lower.
static func target() -> float:
	var cap: int = GameConfig.FRAME_RATES[clampi(GameConfig.frame_rate, 0, GameConfig.FRAME_RATES.size() - 1)]
	return float(cap) if cap > 0 and cap < 60 else 60.0

## One second's numbers in, maybe a change of size out (split out so tests/perf_guard_test.gd can feed it numbers).
func step(fps: float, gpu_ms: float, target_fps := 60.0) -> void:
	var sc := Gfx.res_scale
	var k := 60.0 / maxf(target_fps, 1.0)   # (how much longer a frame may take than at 60)
	if _probing > 0:
		_probing += 1
		if _probing > PROBE_WATCH:   # the size that was tried holds: the next try may come as soon as the first did
			_probing = 0
			_probe_wait = PROBE_FIRST
	if fps < LOW_FPS / k and gpu_ms >= GPU_BUSY_MS * k and sc > MIN_SCALE:
		_low += 1
		_room = 0
		_held = 0
		if _low >= 3:
			if _probing > 0:
				# the size just tried does not hold: back to the one it came from, and wait twice as long next time
				_probe_wait = mini(_probe_wait * 2, PROBE_MAX)
				_probing = 0
				_set_scale(_probe_from)
			else:
				# the card's work goes with the pixel count (scale squared): straight to the size that should fit
				var want := sc * sqrt(GPU_TARGET_MS * k / maxf(gpu_ms, 0.1))
				_set_scale(clampf(snappedf(minf(want, sc - 0.05), 0.05), MIN_SCALE, 1.0))
		return
	_low = 0
	if sc < 1.0:
		var up := minf(sc + STEP_UP, 1.0)
		if gpu_ms * (up * up) / (sc * sc) < RAISE_BELOW_MS * k:
			_room += 1
			_held = 0
			if _room >= 5: _set_scale(up)
		else:
			_room = 0
			# No room going by the card's time. But a card that slows its clock to fit the frame cap (built-in
			# graphics do; the desktop's card reads 4.7 ms a frame under vsync and 1.5 uncapped) always looks busy,
			# and would sit at a reduced size for good. So when the frame rate has simply been held for a good
			# while, the next size up is tried; if it doesn't hold, the old one comes back and the wait doubles.
			if fps >= target_fps * 0.97 and _probing == 0:
				_held += 1
				if _held >= _probe_wait:
					_probe_from = sc
					_set_scale(up)
					_probing = 1
			else:
				_held = 0

func _set_scale(sc: float) -> void:
	if is_equal_approx(sc, Gfx.res_scale): return
	if log_changes: print("[perf] 3D resolution %d%% -> %d%%" % [roundi(Gfx.res_scale * 100.0), roundi(sc * 100.0)])
	Gfx.res_scale = sc
	_low = 0
	_room = 0
	_held = 0
	_settle = 2
	if is_inside_tree(): Gfx.apply_viewport(get_viewport())
