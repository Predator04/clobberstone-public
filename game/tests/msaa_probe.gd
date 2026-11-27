extends SceneTree
## Why does switching the graphics level to Fancy in mid-session make the graphics card 10x slower (found
## 2026-11-26 with tests/frame_bench.gd)? A demo fight started at Balanced, then viewport settings changed one step
## at a time, the graphics-card time measured after each. Run in a window.
## usage: godot --path . --script res://tests/msaa_probe.gd -- [start level 0-2, default 1]
var vp_rid: RID

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var q := int(a[0]) if a.size() > 0 else 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vp_rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	GameConfig.load_settings()
	GameConfig.gfx = q
	Gfx.apply_viewport(root)
	GameConfig.args = PackedStringArray(["--demo", "--stage=1", "--p1=2", "--p2=3", "--time=0"])
	change_scene_to_file("res://view/main.tscn")
	await _wait(7.0)
	await _report("start (%s)" % Gfx.NAMES[q])
	var steps := [
		["3D at 70%, plain upscale", func(): root.scaling_3d_scale = 0.7],
		["3D at 70%, FSR upscale", func(): root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR],
		["3D at 50%, FSR", func(): root.scaling_3d_scale = 0.5],
		["3D at 100%, plain", func():
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			root.scaling_3d_scale = 1.0],
		["Gfx: Fast", func():
			GameConfig.gfx = 0
			Gfx.apply_viewport(root)
			Gfx.apply_stage(current_scene)],
		["Gfx: Balanced", func():
			GameConfig.gfx = 1
			Gfx.apply_viewport(root)],
		["glow off", func(): _env().glow_enabled = false],
		["glow on", func(): _env().glow_enabled = true],
		["FXAA off (no MSAA)", func(): root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED],
		["FXAA on again", func(): root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA],
		["FXAA off (no MSAA)", func(): root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED],
		["MSAA 2x on", func(): root.msaa_3d = Viewport.MSAA_2X],
		["MSAA off again", func(): root.msaa_3d = Viewport.MSAA_DISABLED],
		["MSAA 4x on", func(): root.msaa_3d = Viewport.MSAA_4X],
		["MSAA 2x on (from 4x)", func(): root.msaa_3d = Viewport.MSAA_2X],
		["glow off (with MSAA 2x)", func(): _env().glow_enabled = false],
		["glow on again", func(): _env().glow_enabled = true],
		["shadows off (with MSAA 2x)", func(): _shadows(false)],
		["shadows on again", func(): _shadows(true)],
		["MSAA off, FXAA on (Balanced again)", func():
			root.msaa_3d = Viewport.MSAA_DISABLED
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA],
	]
	for st in steps:
		(st[1] as Callable).call()
		await _wait(2.5)
		await _report(st[0])
	GameConfig.args = PackedStringArray()
	quit()

func _env() -> Environment:
	for n in root.find_children("*", "WorldEnvironment", true, false):
		if n.get_viewport() == root: return (n as WorldEnvironment).environment
	return Environment.new()

var _was := {}
func _shadows(on: bool) -> void:
	for n in root.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if not on:
			_was[l] = l.shadow_enabled
			l.shadow_enabled = false
		elif _was.has(l): l.shadow_enabled = _was[l]

func _wait(secs: float) -> void:
	var until := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until: await process_frame

func _report(what: String) -> void:
	var n := 0
	var gpu := 0.0
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 1500000:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		n += 1
	print("---- %-36s %6.2f ms a frame (%4.0f fps), graphics card %6.2f ms   [msaa %d, aa %d]" % [what, 1500.0 / n, n / 1.5, gpu / n, root.msaa_3d, root.screen_space_aa])
