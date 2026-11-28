## Graphics quality (Options > GRAPHICS and Options > GRAPHICS SETTINGS, remembered): a preset, or CUSTOM.
##   0 LOW     no shadows, no glow, FXAA, 3D at 67% (FSR 1 upscaled; bilinear on the Compatibility renderer),
##             40% particles, no ink outlines / rim light, HUD portraits from pre-rendered art. For integrated
##             graphics and old laptops.
##   1 MEDIUM  1 shadow cascade from the main sun (2048 map), trimmed glow, FXAA, 70% particles, full resolution.
##             Picked on first run for integrated graphics (Intel UHD / Iris, AMD Vega / Radeon(TM) Graphics).
##   2 HIGH    2 shadow cascades (4096 map), glow, 2x MSAA, every particle. Picked on first run otherwise.
##   3 ULTRA   the original look: real-time GI (SDFGI), SSIL, SSAO, screen-space reflections, volumetric fog,
##             shadows from every light, 4x MSAA + FXAA (needs a strong graphics card: SDFGI + SSIL alone cost
##             more than everything else on screen).
##   4 CUSTOM  SHADOWS (off / low / high), ANTI-ALIASING (off / FXAA / 2x / 4x MSAA), GLOW (on / off),
##             EFFECTS (particles, outlines: low / medium / high), RENDER SCALE (50-100%), each on its own.
## The indices 0-3 are the old Fast / Balanced / Fancy / Ultra levels (same "video/gfx" key), so older settings
## files load as the matching preset. CartoonLook.apply calls apply_stage() after every stage is built;
## menus/main call apply_viewport(). Particles: every CPUParticles3D that enters the tree gets its amount scaled
## (fx_k), so stage weather, auras (PcAura) and hit sparks (Fx) all follow EFFECTS without code of their own.
class_name Gfx

const NAMES := ["Low", "Medium", "High", "Ultra", "Custom"]
const ULTRA := 3
const CUSTOM := 4
## Per preset: [shadows, anti-aliasing, glow, effects, render scale index]
const PRESETS := [
	[0, 1, false, 0, 1],
	[1, 1, true, 1, 4],
	[2, 2, true, 2, 4],
	[2, 3, true, 2, 4],
]
const SHADOW_NAMES := ["OFF", "LOW", "HIGH"]
const AA_NAMES := ["OFF", "FXAA", "MSAA 2X", "MSAA 4X"]
const FX_NAMES := ["LOW", "MEDIUM", "HIGH"]
const FX_K := [0.4, 0.7, 1.0]
const SCALES := [0.5, 0.67, 0.75, 0.85, 1.0]
const SCALE_NAMES := ["50%", "67%", "75%", "85%", "100%"]

static var _hooked := false

static func level() -> int:
	if _arg_level == -2: _arg_level = _parse_arg()
	if _arg_level >= 0: return _arg_level
	return clampi(GameConfig.gfx, 0, NAMES.size() - 1)

## --gfx=low|medium|high|ultra (or 0-3) on the command line: that preset for this run, not saved (screenshots,
## benchmarks, and a Steam launch option for a PC that can't reach the menu).
static var _arg_level := -2
static func _parse_arg() -> int:
	# (GFX_LEVEL=0..3 in the environment does the same: tools/frame_bench.sh measures each preset in its own run)
	if OS.get_environment("GFX_LEVEL") != "": return clampi(int(OS.get_environment("GFX_LEVEL")), 0, ULTRA)
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if not a.begins_with("--gfx="): continue
		var v := a.substr(6).to_lower()
		for i in ULTRA + 1:
			if v == str(i) or v == String(NAMES[i]).to_lower(): return i
	return -1

static func _val(i: int) -> Variant:
	if level() == CUSTOM:
		match i:
			0: return clampi(GameConfig.gfx_shadows, 0, 2)
			1: return clampi(GameConfig.gfx_aa, 0, 3)
			2: return GameConfig.gfx_glow
			3: return clampi(GameConfig.gfx_fx, 0, 2)
			_: return clampi(GameConfig.gfx_scale, 0, SCALES.size() - 1)
	return PRESETS[level()][i]

static func shadows() -> int: return int(_val(0))
static func aa() -> int: return int(_val(1))
static func glow() -> bool: return bool(_val(2))
static func fx() -> int: return int(_val(3))
static func scale_i() -> int: return int(_val(4))
static func render_scale() -> float: return float(SCALES[scale_i()])
## Particle amount multiplier (EFFECTS).
static func fx_k() -> float: return float(FX_K[fx()])
## Ink outlines and rim light on the fighters, live 3D HUD portraits (off at EFFECTS LOW).
static func detail() -> bool: return fx() > 0

## How coarse a model may be drawn: the pixels of error a simpler version of a mesh may show before the engine
## uses it (Viewport.mesh_lod_threshold; Godot's default is 1). A frame of a fight is 1.1 to 1.45 million triangles
## at 1 px, 71% of that at 2 px, 64% at 4 px and 47% at 8 px, and at 1080p the models look the same in a frozen
## frame at all four (art/audit/lod/lod_compare.jpg, tests/lod_probe.gd, 2026-11-27). A desktop graphics card
## doesn't notice; a handheld's chip draws far fewer triangles a second. By EFFECTS DETAIL: HIGH 1, MEDIUM 2,
## LOW 4; doubled on a handheld, whose 7-inch 1080p screen has pixels a third the size of a monitor's.
static func lod_px() -> float:
	var px: float = [4.0, 2.0, 1.0][clampi(fx(), 0, 2)]
	if Handheld.is_handheld(): px *= 2.0
	return px

## Switch to CUSTOM keeping what the current preset does (before one setting is changed on its own).
static func to_custom() -> void:
	if level() == CUSTOM: return
	var p: Array = PRESETS[level()]
	GameConfig.gfx_shadows = p[0]
	GameConfig.gfx_aa = p[1]
	GameConfig.gfx_glow = p[2]
	GameConfig.gfx_fx = p[3]
	GameConfig.gfx_scale = p[4]
	GameConfig.gfx = CUSTOM

static func compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

## First run (no graphics setting saved yet): a guess from the graphics adapter. Software rendering -> LOW,
## integrated graphics -> MEDIUM, anything else -> HIGH. Headless / unknown -> MEDIUM.
static func auto_level() -> int:
	if DisplayServer.get_name() == "headless": return 1
	return guess_level(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type())

static func guess_level(adapter: String, type: int) -> int:
	var a := adapter.to_lower()
	if a == "": return 1
	for w in ["llvmpipe", "softpipe", "swiftshader", "lavapipe", "basic render", "software"]:
		if a.contains(w): return 0
	if type == RenderingDevice.DEVICE_TYPE_CPU: return 0
	if type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU: return 1
	if a.contains("arc(tm) graphics") or a.contains("arc graphics"): return 1   # (Core Ultra laptops' built-in Arc)
	if a.contains("arc") and a.contains("intel"): return 2   # (Intel Arc A / B cards: discrete)
	for w in ["intel", "uhd", "iris", "vega", "radeon(tm) graphics", "radeon graphics", "radeon 6", "radeon 7", "radeon 8", "adreno", "mali"]:
		if a.contains(w): return 1
	if compat(): return 1   # (no Vulkan / D3D12: an older card)
	return 2

## The ANTI-ALIASING setting this session's MSAA was started with: set by the first apply_viewport (view/boot.gd,
## before anything is loaded) and never changed after, because switching MSAA on a live viewport makes the renderer
## 5 to 50 times slower until a restart (measured 2026-11-26: tests/msaa_probe.gd, see boot.gd). -1 until then.
static var aa_boot := -1

## How much MSAA an ANTI-ALIASING value means: 0 none (OFF, FXAA), 1 two samples, 2 four.
static func msaa_of(a: int) -> int:
	return 2 if a >= 3 else (1 if a == 2 else 0)

## The setting picked now wants another MSAA than this session started with: it comes in the next time the game is
## opened (FXAA stands in until then; everything else about the preset is already on). Shown as a * in Options.
static func aa_pending() -> bool:
	return aa_boot >= 0 and msaa_of(aa_boot) != msaa_of(aa())

## RENDERER (GameConfig.renderer) wants another renderer than the one this session runs on: it starts the next
## time the game is opened (view/boot.gd). Never while the engine fell back to OpenGL: there is no choice then.
static func renderer_pending() -> bool:
	var now := RenderingServer.get_current_rendering_method()
	if not GameConfig.RENDERER_METHODS.has(now): return false
	if GameConfig.renderer_is_current(now, RenderingServer.get_current_rendering_driver_name()): return false
	return GameConfig.renderer != 0 or GameConfig.renderer_forced   # (STANDARD on a start nobody forced: whatever the engine chose is it)

## AUTO RESOLUTION's current share of the 3D resolution (this session; view/perf_guard.gd moves it), on top of
## RENDER SCALE.
static var res_scale := 1.0

## The upscaler this session started with (Viewport.SCALING_3D_MODE_*): FSR 1 when the game opened below 100%
## on the Forward+ renderer, plain bilinear otherwise. Never switched after. Whenever Godot rebuilds its 3D
## buffers there is a small chance of a "slow spell": the graphics card takes up to eleven times longer per frame
## for about eight seconds, then recovers by itself (measured 2026-11-27, tests/scale_stick.gd: 17 ms for 3 s,
## 10 ms for 5 s, then 1.4 ms again; 1 change in 170 with the upscaler left alone). Switching between bilinear and
## FSR brought one on in most tries (tests/scale_sweep.gd: 8-20 ms at 95-70% right after the switch), so that
## switch is not made on a live viewport: same rule as MSAA. -1 until the first apply_viewport.
static var upscaler_boot := -1

## RENDER SCALE is under 100% but the game opened at 100% (or the other way round): the sharper FSR upscaling comes
## in (or goes) the next time the game is opened; until then the picture is upscaled the way it started.
static func upscaler_pending() -> bool:
	if upscaler_boot < 0 or compat() or RenderingServer.get_current_rendering_method() != "forward_plus": return false
	return (render_scale() < 0.999) != (upscaler_boot == Viewport.SCALING_3D_MODE_FSR)

static func apply_viewport(vp: Viewport) -> void:
	_hook()
	if vp == null: return
	if aa_boot < 0:
		aa_boot = aa()
		vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][msaa_of(aa_boot)]
	# FXAA can change at any time. It is on for FXAA, for ULTRA (on top of its MSAA), and standing in for an MSAA
	# setting that can't start until the next launch.
	var want := aa()
	var fxaa := want == 1 or (want == 3 and level() == ULTRA) or (msaa_of(want) > 0 and msaa_of(aa_boot) == 0)
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if fxaa else Viewport.SCREEN_SPACE_AA_DISABLED
	# RENDER SCALE: the 3D world renders smaller and is upscaled (the HUD and menus stay full resolution).
	# FSR 1 sharpens the upscale; the Compatibility renderer has bilinear only. AUTO RESOLUTION (PerfGuard) lowers
	# it further while a fight can't hold 60.
	var s := maxf(render_scale() * (res_scale if GameConfig.auto_res else 1.0), 0.4)
	if upscaler_boot < 0:
		var fsr := s < 0.999 and not compat() and RenderingServer.get_current_rendering_method() == "forward_plus"
		upscaler_boot = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_mode = upscaler_boot
	vp.scaling_3d_scale = s
	if not is_equal_approx(vp.mesh_lod_threshold, lod_px()): vp.mesh_lod_threshold = lod_px()   # (rebuilds nothing)
	RenderingServer.directional_shadow_atlas_set_size(4096 if shadows() >= 2 else 2048, true)

## Every particle emitter, wherever it is made, follows EFFECTS (connected once, from apply_viewport).
static func _hook() -> void:
	if _hooked: return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null: return
	_hooked = true
	tree.node_added.connect(_node_added)

static func _node_added(n: Node) -> void:
	if n is CPUParticles3D: scale_particles(n as CPUParticles3D)

## amount = the amount its code asked for x fx_k (at least 1). Safe to call again: the asked-for amount is kept in a
## meta, and a new amount set by code since becomes the new asked-for amount.
static func scale_particles(p: CPUParticles3D) -> void:
	var base := p.amount
	if p.has_meta("gfx_base") and p.amount == int(p.get_meta("gfx_set", -1)): base = int(p.get_meta("gfx_base"))
	var want := maxi(1, roundi(base * fx_k()))
	p.set_meta("gfx_base", base)
	p.set_meta("gfx_set", want)
	if p.amount != want: p.amount = want

## The stage's environment: Ultra keeps (or gets back) its own effects; the rest drop them. The originals are
## kept in metas, so changing the setting mid-fight (pause menu) can turn them back on.
static func apply_env(e: Environment) -> void:
	if e == null: return
	if not e.has_meta("gfx_orig"):
		e.set_meta("gfx_orig", [e.sdfgi_enabled, e.ssil_enabled, e.ssr_enabled, e.ssao_enabled, e.volumetric_fog_enabled,
			e.glow_enabled, e.get_glow_level(5), e.get_glow_level(6)])
	var o: Array = e.get_meta("gfx_orig")
	var ultra := level() == ULTRA
	e.sdfgi_enabled = o[0] and ultra
	e.ssil_enabled = o[1] and ultra
	e.ssr_enabled = o[2] and ultra
	e.ssao_enabled = o[3] and ultra
	e.volumetric_fog_enabled = o[4] and ultra
	e.glow_enabled = o[5] and glow()
	# the big blur levels cost the most and barely show on a bright cartoon stage
	e.set_glow_level(5, o[6] if ultra else 0.0)
	e.set_glow_level(6, o[7] if ultra else 0.0)

## Shadows: the first sun only (fill suns and lamps don't cast; Ultra: every light as built), fewer cascades,
## shorter reach; SHADOWS OFF: none. Particles: EFFECTS. Safe to call again (originals kept in metas).
static func apply_stage(root: Node) -> void:
	_hook()
	if root == null: return
	var first := [true]
	_walk(root, first)

static func _walk(n: Node, first: Array) -> void:
	if n is WorldEnvironment: apply_env((n as WorldEnvironment).environment)
	elif n is DirectionalLight3D:
		var l := n as DirectionalLight3D
		if not l.has_meta("gfx_orig"): l.set_meta("gfx_orig", [l.shadow_enabled, l.directional_shadow_mode, l.directional_shadow_max_distance])
		var o: Array = l.get_meta("gfx_orig")
		if level() == ULTRA:
			l.shadow_enabled = o[0]
			l.directional_shadow_mode = o[1]
			l.directional_shadow_max_distance = o[2]
		elif o[0] and first[0]:
			first[0] = false
			l.shadow_enabled = shadows() > 0
			l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if shadows() >= 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
			l.directional_shadow_max_distance = minf(o[2], 40.0)
		else:
			l.shadow_enabled = false
	elif n is OmniLight3D or n is SpotLight3D:
		var ll := n as Light3D
		if not ll.has_meta("gfx_orig"): ll.set_meta("gfx_orig", ll.shadow_enabled)
		ll.shadow_enabled = bool(ll.get_meta("gfx_orig")) and level() == ULTRA
	elif n is CPUParticles3D: scale_particles(n as CPUParticles3D)
	for c in n.get_children(): _walk(c, first)
