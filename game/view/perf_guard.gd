## AUTO RESOLUTION (Options, on by default): keeps a fight at 60 on a weak graphics card.
## Once a second it looks at the frame rate and at how long the graphics card took per frame. If the fight is under
## 54 fps for three seconds running AND the card is what is slow (its time fills most of the frame), the 3D world is
## drawn smaller and upscaled (FSR; the HUD stays sharp). When the card has room again it steps back up. It never
## goes under half resolution, and it does nothing at all on a machine that already holds 60: there the card's time
## is far under a frame. A slow PROCESSOR is not helped by a smaller picture, so that case is left alone.
## Added by main.gd for fights; the menus don't need it. Gfx.res_scale holds the result for the session.
class_name PerfGuard
extends Node

const LOW_FPS := 54.0
const GPU_BUSY_MS := 10.0      # the card took this long or more per frame: it is the bottleneck
const GPU_TARGET_MS := 12.0    # aim: the card's work fits a 60 fps frame with room to spare
const RAISE_BELOW_MS := 10.5   # step back up when the next size up is predicted to stay under this
const MIN_SCALE := 0.5
const STEP_UP := 0.1

var _frames := 0
var _usec := 0
var _gpu := 0.0
var _last := 0
var _low := 0          # seconds in a row under LOW_FPS with a busy card
var _room := 0         # seconds in a row with room to step up
var _settle := 3       # seconds to skip (loading, a change of size)
var _vp: RID
var log_changes := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_vp = get_viewport().get_viewport_rid()
	_last = Time.get_ticks_usec()
	log_changes = "--perf-log" in OS.get_cmdline_user_args()
	if _on(): RenderingServer.viewport_set_measure_render_time(_vp, true)

func _on() -> bool:
	if not GameConfig.auto_res or DisplayServer.get_name() == "headless": return false
	if OS.get_environment("PERF_GUARD_ON") == "1": return true   # (tests/perf_guard_live.gd: on under a test script too)
	var ml := Engine.get_main_loop()
	return ml == null or ml.get_script() == null   # (not under a test script: the benchmarks measure the real thing)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := now - _last
	_last = now
	if not _on():
		if Gfx.res_scale != 1.0: _set_scale(1.0)
		return
	if dt > 250000:   # a hitch (loading, the window dragged): not a sign of a slow card
		_frames = 0; _usec = 0; _gpu = 0.0
		return
	_frames += 1
	_usec += dt
	_gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	if _usec < 1000000: return
	var fps := _frames * 1e6 / _usec
	var gpu_ms := _gpu / _frames
	_frames = 0; _usec = 0; _gpu = 0.0
	if log_changes: print("[perf] %.0f fps, graphics card %.1f ms a frame, 3D at %d%%" % [fps, gpu_ms, roundi(Gfx.res_scale * 100.0)])
	if _settle > 0:
		_settle -= 1
		return
	step(fps, gpu_ms)

## One second's numbers in, maybe a change of size out (split out so tests/perf_guard_test.gd can feed it numbers).
func step(fps: float, gpu_ms: float) -> void:
	var sc := Gfx.res_scale
	if fps < LOW_FPS and gpu_ms >= GPU_BUSY_MS and sc > MIN_SCALE:
		_low += 1
		_room = 0
		if _low >= 3:
			# the card's work goes with the pixel count (scale squared): straight to the size that should fit
			var want := sc * sqrt(GPU_TARGET_MS / maxf(gpu_ms, 0.1))
			_set_scale(clampf(snappedf(minf(want, sc - 0.05), 0.05), MIN_SCALE, 1.0))
		return
	_low = 0
	if sc < 1.0:
		var up := minf(sc + STEP_UP, 1.0)
		if gpu_ms * (up * up) / (sc * sc) < RAISE_BELOW_MS:
			_room += 1
			if _room >= 5: _set_scale(up)
		else:
			_room = 0

func _set_scale(sc: float) -> void:
	if is_equal_approx(sc, Gfx.res_scale): return
	if log_changes: print("[perf] 3D resolution %d%% -> %d%%" % [roundi(Gfx.res_scale * 100.0), roundi(sc * 100.0)])
	Gfx.res_scale = sc
	_low = 0
	_room = 0
	_settle = 2
	if is_inside_tree(): Gfx.apply_viewport(get_viewport())
