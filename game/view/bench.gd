class_name Bench
extends Node
## BENCHMARK (Options > GRAPHICS SETTINGS > BENCHMARK, or `-- --demo --bench` on the command line): a four-CPU demo
## fight on the heaviest stage with the frame rate uncapped for a few seconds, then what this machine made of it at
## the settings it is on: frames a second on average and in its slowest moments, the graphics card's and the game's
## own time per frame, and whether that holds the frame rate being aimed for. One number to tune a handheld's power
## mode, a preset or a renderer against, and one line to read out to somebody else.
##
## Nothing is changed that would rebuild the 3D buffers (a rebuild can bring on a passing slow spell, see
## Gfx.upscaler_boot): the 3D resolution stays where AUTO RESOLUTION last left it and is reported; AUTO RESOLUTION
## itself is held still for the run. Vsync and the frame cap are off while it measures (GameConfig.bench_free) and
## come back after. Every result is also added to user://benchmark.txt and printed as a "[bench]" line.
##
## GRAPHICS MEMORY (Windows, a graphics card of its own): after the run Windows is asked where it has put the game's
## graphics memory. A card that other programs have filled (local AI tools holding their models, a second game)
## leaves the game's pictures in ordinary memory, and drawing from there is many times slower: measured 2026-11-27
## on an RTX 3080 Ti with 11.4 of 12 GB taken by others, 315 MB of the game on the card, 523 MB off it, and 38 ms
## of graphics-card time a frame instead of 1.5. The result says so when more than CROWDED of the game's graphics
## memory is off the card, because nothing in the game's settings will fix that.
## `--bench-quit` closes the game after the result (scripts); `--bench-shot=<png>` saves a picture of it first.

const WARMUP := 7.5     # seconds from the fight's scene opening: the VS splash and the countdown draw little
const SECONDS := 20.0   # measured
const STAGE := 2        # Clocktower Square: the most work for the graphics card (tools/cpu_parts.txt)
const RESULTS := "user://benchmark.txt"
const CROWDED := 0.4    # this share of the game's graphics memory off the card: other programs have filled it

## What the menu starts the fight with (the same four fighters and the same fight every time). Its --items=2 is set
## on the player's ITEMS rule by main.gd like any fight's arguments: the rule as it was is kept here and put back
## when the benchmark ends (it used to stay at NORMAL and be saved by the next change of any setting).
static var _keep_items := -1
static func args() -> PackedStringArray:
	_keep_items = GameConfig.rules_items
	return PackedStringArray(["--demo", "--bench", "--stage=%d" % STAGE, "--items=2", "--p1=0", "--cpus=5,3,8"])

var main: Node = null
var _t0 := 0
var _last := 0
var _ms := PackedFloat32Array()   # each measured frame's time
var _gpu := 0.0
var _script := 0.0
var _vp: RID
var _layer: CanvasLayer = null
var _note: Label = null
var _done := false
var _held_before := false
var _quit := false
var _shot := ""
var _shot_in := -1
var _line := ""
var _mem_thread: Thread = null
var _mem_asked := 0
var _started := false
var _box: VBoxContainer = null
var _verdict: Label = null

func _init(m: Node = null) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--bench-quit": _quit = true
		elif a.begins_with("--bench-shot="): _shot = a.substr(13)
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	GameConfig.bench_free = true
	GameConfig.apply_frame_rate()
	var perf: PerfGuard = main.get("perf") if main != null else null
	if perf != null:
		_held_before = perf.held
		perf.held = true
	_t0 = Time.get_ticks_usec()
	_last = _t0
	_layer = CanvasLayer.new()
	_layer.layer = 60
	add_child(_layer)
	_note = UiTheme.title("", 30, UiTheme.GOLD, 0)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.anchor_left = 0.0; _note.anchor_right = 1.0
	_note.offset_top = 150; _note.offset_bottom = 200
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_note)

func _exit_tree() -> void:
	_restore()
	if _mem_thread != null: _mem_thread.wait_to_finish()

func _restore() -> void:
	if _keep_items >= 0:
		GameConfig.rules_items = _keep_items
		_keep_items = -1
	if not GameConfig.bench_free: return
	GameConfig.bench_free = false
	GameConfig.apply_frame_rate()
	var perf: PerfGuard = main.get("perf") if is_instance_valid(main) else null
	if perf != null: perf.held = _held_before

func _process(_delta: float) -> void:
	if _shot_in > 0:
		_shot_in -= 1
		if _shot_in == 0:
			get_viewport().get_texture().get_image().save_png(_shot)
			if _quit: get_tree().quit()
		return
	if _mem_thread != null and not _mem_thread.is_alive():
		var mem: Array = _mem_thread.wait_to_finish()
		_mem_thread = null
		_conclude(mem)
	if _done: return
	var now := Time.get_ticks_usec()
	if not _started:   # (the lead-in runs from the first frame drawn, not from the load before it, however long that took)
		_started = true
		_t0 = now
		_last = now
	var dt := now - _last
	_last = now
	var t := (now - _t0) / 1e6
	if t < WARMUP:
		_note.text = tr("BENCHMARK")
		return
	if t < WARMUP + SECONDS:
		_ms.append(dt / 1000.0)
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		_script += float(main.get("_proc_prev")) / 1000.0 if main != null else 0.0
		_note.text = tr("BENCHMARK") + "  %d" % ceili(WARMUP + SECONDS - t)
		return
	_finish()

## The numbers of a run: [average fps, fps in the slowest 1% of frames, slowest frame ms].
static func summary(ms: PackedFloat32Array) -> Array:
	if ms.is_empty(): return [0.0, 0.0, 0.0]
	var v := Array(ms)
	v.sort()
	var total := 0.0
	for x in v: total += x
	var n := maxi(1, int(ceil(v.size() * 0.01)))
	var slow := 0.0
	for i in n: slow += v[v.size() - 1 - i]
	return [v.size() * 1000.0 / maxf(total, 0.001), 1000.0 / maxf(slow / n, 0.001), v[-1]]

## What the numbers mean for the frame rate aimed at (0: plenty of room, 1: holds it, 2: falls short).
static func verdict(low_fps: float, target: float) -> int:
	if low_fps >= target * 1.5: return 0
	if low_fps >= target * 1.03: return 1
	return 2

func _finish() -> void:
	_done = true
	_restore()
	var s := summary(_ms)
	var n := maxi(_ms.size(), 1)
	var v := get_viewport()
	var win := DisplayServer.window_get_size()
	var method := RenderingServer.get_current_rendering_method()
	var renderer := ("LIGHT" if method == "mobile" else ("OPENGL" if method == "gl_compatibility" else "STANDARD")) + (" DX12" if RenderingServer.get_current_rendering_driver_name() == "d3d12" else "")
	var target := PerfGuard.target()
	var vd := verdict(s[1], target)
	var where := "%s  ·  %s  ·  %d x %d  ·  3D %d%%" % [String(Gfx.NAMES[Gfx.level()]).to_upper(), renderer, win.x, win.y, roundi(v.scaling_3d_scale * 100.0)]
	var line := "%s  |  %.0f fps average, %.0f in the slowest 1%%, slowest frame %.1f ms  |  graphics card %.2f ms, game script %.2f ms a frame  |  %s  |  %s%s  |  %s" % [
		Time.get_datetime_string_from_system().replace("T", " "), s[0], s[1], s[2], _gpu / n, _script / n, where, RenderingServer.get_video_adapter_name(),
		"  (handheld: %s)" % Handheld.why if Handheld.is_handheld() else "", ProjectSettings.get_setting("application/config/version", "")]
	_line = line
	_note.visible = false
	_show(s, _gpu / n, _script / n, where, target, vd)
	if OS.get_name() == "Windows" and RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU and DisplayServer.get_name() != "headless":
		_mem_asked = Time.get_ticks_msec()
		_mem_thread = Thread.new()
		_mem_thread.start(read_memory.bind(OS.get_process_id()))
	else:
		_conclude([])

## Where Windows has put this process's graphics memory: [MB on the card, MB in ordinary memory], or [] when it
## can't be asked (not Windows, counters named in another language, PowerShell missing). Takes a second or two:
## run on a thread.
static func read_memory(pid: int) -> Array:
	var out := []
	var cmd := "(Get-Counter -Counter '\\GPU Process Memory(pid_%d*)\\Dedicated Usage','\\GPU Process Memory(pid_%d*)\\Shared Usage' -ErrorAction SilentlyContinue).CounterSamples | ForEach-Object { $_.Path + '|' + $_.CookedValue }" % [pid, pid]
	if OS.execute("powershell", ["-NoProfile", "-NonInteractive", "-Command", cmd], out, false, false) != 0 or out.is_empty(): return []
	var ded := 0.0
	var sha := 0.0
	var seen := false
	for l in String(out[0]).split("\n"):
		var parts := l.strip_edges().rsplit("|", true, 1)
		if parts.size() != 2 or not parts[1].is_valid_float(): continue
		var mb := float(parts[1]) / 1048576.0
		if parts[0].to_lower().contains("dedicated usage"): ded += mb; seen = true
		elif parts[0].to_lower().contains("shared usage"): sha += mb; seen = true
	return [ded, sha] if seen else []

## Other programs have filled the graphics card: too much of the game's graphics memory is kept off it.
static func crowded(mem: Array) -> bool:
	if mem.size() != 2: return false
	var all := float(mem[0]) + float(mem[1])
	return all >= 200.0 and float(mem[1]) > all * CROWDED

## The run's line goes to the log and the results file (with the graphics memory, when Windows told us), the
## warning goes on the result if the card is crowded, then the picture / the exit a script asked for.
func _conclude(mem: Array) -> void:
	if mem.size() == 2: _line += "  |  graphics memory: %.0f MB on the card, %.0f MB off it%s" % [mem[0], mem[1], "  (THE CARD IS FULL: other programs hold its memory)" if crowded(mem) else ""]
	print("[bench] " + _line)
	var f := FileAccess.open(RESULTS, FileAccess.READ_WRITE) if FileAccess.file_exists(RESULTS) else FileAccess.open(RESULTS, FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line(_line)
		f.close()
	if crowded(mem) and _box != null:
		var w := UiTheme.title(tr("The graphics card's memory is full: other programs are holding it (a local AI tool, another game). Close them and run this again: the game is drawing many times slower than it can."), 28, Color(1.0, 0.45, 0.4), 0)
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w.custom_minimum_size = Vector2(1300, 0)
		_box.add_child(w)
		_box.move_child(w, _box.get_child_count() - 2)   # (above "press any button")
		if _verdict != null: _verdict.visible = false    # ("try a lower preset" is the wrong advice here)
	if _shot != "": _shot_in = 4
	elif _quit: get_tree().quit()

func _show(s: Array, gpu_ms: float, script_ms: float, where: String, target: float, vd: int) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(1300, 0)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 16)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_layer.add_child(box)
	_box = box
	var rows := [
		UiTheme.title(tr("BENCHMARK"), 64),
		UiTheme.title(tr("%d FPS") % roundi(s[0]), 110, Color.WHITE, 0),
		UiTheme.body(tr("on average  ·  %d in the slowest moments") % roundi(s[1]), 30),
		UiTheme.body(tr("Graphics card %.1f ms a frame  ·  the game itself %.1f ms") % [gpu_ms, script_ms], 26),
		UiTheme.body(where, 26),
		UiTheme.body(RenderingServer.get_video_adapter_name(), 22),
		UiTheme.title(tr([
			"Plenty of room for %d frames a second: a higher preset would hold too.",
			"Holds %d frames a second at these settings.",
			"Falls short of %d frames a second: try a lower preset, RENDER SCALE, RENDERER: LIGHT or a lower FRAME RATE.",
		][vd]) % roundi(target), 30, [Color(0.55, 1.0, 0.6), UiTheme.GOLD, UiTheme.ORANGE][vd], 0),
		UiTheme.body(tr("Press any button to go back"), 24),
	]
	for r in rows:
		var l: Label = r
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(1300, 0)
		box.add_child(l)
	_verdict = rows[6]
	(rows[5] as Label).modulate.a = 0.75
	(rows[7] as Label).modulate.a = 0.75

## Any key or button: skip a run in progress, or leave the result. Nothing reaches the fight underneath.
func _input(e: InputEvent) -> void:
	var press: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed) or (e is InputEventMouseButton and e.pressed)
	if not press: return
	get_viewport().set_input_as_handled()   # (F11 too: a change of window size in mid-run would spoil the numbers)
	if _shot_in > 0: return
	# (a second or two after the result appears Windows is still being asked about the graphics memory: the press
	# waits for that, or the result would go unrecorded and the way out would stall; six seconds at the very most)
	if _mem_thread != null and Time.get_ticks_msec() - _mem_asked < 6000: return
	_leave()

func _leave() -> void:
	_restore()
	Engine.time_scale = 1.0   # (a KO's slow motion may be running)
	GameConfig.args = PackedStringArray()
	GameConfig.menu_return = "graphics"
	get_tree().change_scene_to_file("res://view/menu.tscn")
