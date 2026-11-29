## Power Change aura attached to a fighter view. Purely visual: reads no sim state, writes none.
## The look comes from the fighter JSON: "pc_style" picks one of STYLES (unknown or missing -> storm),
## "pc_color" tints it. All procedural: CPUParticles3D, a few meshes, one OmniLight, no texture files.
##   storm      Corvo: lightning arcs + energy wings        tide     Gully: water rings + falling droplets
##   volt       Zazzy: crackling floor ring, arcs, sparks   dragonfire  Snapdragon: flames, embers, flame wings
##   kaboom     Kit: spark bursts, shock rings, light pops  swamp    Ribbit: rising bubbles, puddle ripples
##   moon       Luna: crescent halo, falling stars, feathers   clockwork  Tempo: turning gears, brass sparks
##   steam      Bruno: steam puffs, coal embers             frost    Mammoth: swirling snow, ice spikes
##   tiki       Big Tiki: fire ring, flames, lava embers    seafoam  Crabhammer: maelstrom ribbons, foam
##   timber     Grizzle: leaf whirlwind, dust               rubble   Dozer: orbiting rocks, dust, sparks
## Space: the view's own (it turns with the fighter's facing); +Z is the back, y = 0 the feet.
class_name PcAura
extends Node3D

const STYLES := ["storm", "tide", "volt", "dragonfire", "kaboom", "swamp", "moon", "clockwork",
	"steam", "frost", "tiki", "seafoam", "timber", "rubble"]
const ADD := true
const MIX := false

var style := "storm"
var color := Color(0.45, 0.75, 1.0)
var height := 1.8
var _emitters: Array[CPUParticles3D] = []
var _light: OmniLight3D
var _light_base := 2.5
var _arcs: MeshInstance3D
var _arc_mesh: ImmediateMesh
var _arc_mat: StandardMaterial3D
var _arc_floor := false        # volt: arcs jump from a floor ring up the body
var _wings: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _ring2: MeshInstance3D
var _spin: Array = []          # [node, base rotation, rotation speed (rad/s per axis), base scale]
var _pulses: Array = []        # [node, material, period s, phase 0..1, max scale, alpha, y squash]
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _arc_timer := 0.0
var strength := 0.0   # 0..1 fade in/out
static var _tex := {}         # procedural particle textures, made once

func setup(p_style: String, p_color: Color, p_height: float) -> void:
	style = p_style if STYLES.has(p_style) else "storm"
	color = p_color
	height = p_height
	_light = OmniLight3D.new()
	_light.light_color = color
	_light.omni_range = 4.5
	_light.position.y = height * 0.6
	add_child(_light)
	call("_build_" + style)

# ---------------------------------------------------------------- builders

func _build_storm() -> void:
	_emit({})
	_make_arcs(false)
	_make_wings()

func _build_tide() -> void:
	_emit({"gravity": Vector3(0, -4.0, 0), "vmin": 1.5, "vmax": 3.0, "spread": 60.0})   # droplets fall back
	var rm := _mat(Color(color.r, color.g, color.b, 0.45))
	for i in 2:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.95 + i * 0.25
		tor.outer_radius = 1.05 + i * 0.25
		tor.rings = 48
		var r := _mesh(tor, rm, Vector3(0, height * (0.35 + i * 0.3), 0))
		if i == 0: _ring = r
		else: _ring2 = r

func _build_volt() -> void:
	_light_base = 3.0
	_emit({"tex": "spark", "amount": 36, "life": 0.45, "size": 0.16, "radius": height * 0.45, "spread": 180.0,
		"gravity": Vector3.ZERO, "vmin": 2.0, "vmax": 4.0, "damp": 6.0, "color": color.lerp(Color.WHITE, 0.3)})
	_emit({"ring": 0.85, "pos": Vector3(0, 0.05, 0), "amount": 24, "life": 0.6, "size": 0.1,
		"vmin": 0.8, "vmax": 2.0, "spread": 15.0})
	var tor := TorusMesh.new()
	tor.inner_radius = 0.82
	tor.outer_radius = 0.9
	tor.rings = 48
	_spin_add(_mesh(tor, _mat(Color(color.r, color.g, color.b, 0.8)), Vector3(0, 0.06, 0)), Vector3(0, 4.0, 0))
	_make_arcs(true)

func _build_dragonfire() -> void:
	_light_base = 3.0
	# solid (mix-blended) flames and wings: additive green washed out to yellow-white on the bright Skyhook deck
	_emit(_flame({"amount": 34, "life": 0.7, "size": 0.42, "radius": height * 0.28, "pos": Vector3(0, height * 0.35, 0)}, true))
	_emit({"tex": "spark", "amount": 20, "life": 1.3, "size": 0.09, "gravity": Vector3(0, 2.0, 0), "blend": MIX,
		"vmin": 0.6, "vmax": 1.6, "swirl": 2.5, "color": _vivid().lerp(Color(1, 1, 0.5), 0.35)})
	_make_wings(true)

func _build_kaboom() -> void:
	_light_base = 2.0
	var hot := color.lerp(Color(1, 1, 0.7), 0.5)
	_emit({"tex": "spark", "amount": 30, "life": 0.55, "burst": 0.9, "size": 0.22, "radius": 0.25,
		"pos": Vector3(0, height * 0.55, 0), "spread": 180.0, "gravity": Vector3(0, -3.0, 0), "vmin": 3.0, "vmax": 5.5,
		"damp": 5.0, "spin": 360.0, "color": Color.WHITE,
		"ramp": _ramp([Color(1, 1, 0.9, 1), hot, color, Color(color.r * 0.5, color.g * 0.2, 0.05, 0)], [0.0, 0.15, 0.5, 1.0])})
	_emit({"tex": "dot", "amount": 10, "life": 1.1, "size": 0.35, "radius": height * 0.3, "blend": MIX,
		"gravity": Vector3(0, 1.2, 0), "vmin": 0.3, "vmax": 0.8, "grow": [0.4, 1.0],
		"color": Color(0.35, 0.3, 0.3), "ramp": _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)], [0.0, 0.2, 1.0])})
	var tor := TorusMesh.new()
	tor.inner_radius = 0.92
	tor.outer_radius = 1.0
	tor.rings = 40
	var m := _mat(hot)
	_pulses.append([_mesh(tor, m, Vector3(0, height * 0.55, 0)), m, 0.55, 0.0, 1.6, 0.9, 1.0])

func _build_swamp() -> void:
	_light_base = 1.8
	_emit({"tex": "bubble", "amount": 26, "life": 1.8, "size": 0.2, "smin": 0.5, "smax": 1.3, "radius": height * 0.35,
		"pos": Vector3(0, height * 0.35, 0), "gravity": Vector3(0, 0.8, 0), "vmin": 0.2, "vmax": 0.7, "spread": 40.0,
		"color": color.lerp(Color.WHITE, 0.25)})
	_emit({"tex": "dot", "amount": 14, "life": 1.0, "size": 0.1, "ring": 0.7, "pos": Vector3(0, 0.05, 0),
		"vmin": 0.5, "vmax": 1.2, "color": color.darkened(0.2)})
	for i in 2:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.9
		tor.outer_radius = 1.0
		tor.rings = 40
		var m := _mat(color)
		_pulses.append([_mesh(tor, m, Vector3(0, 0.04, 0)), m, 1.4, i * 0.5, 1.5, 0.7, 0.3])

func _build_moon() -> void:
	_light_base = 2.2
	var crescent := func(t: float, s: float) -> Vector3:
		var a := lerpf(PI * 0.3, PI * 1.7, t)
		var r := 0.55 - s * 0.22 * sin(t * PI)
		return Vector3(cos(a) * r, sin(a) * r, 0.0)
	var cres := _strip(48, crescent)
	_spin_add(_mesh(cres, _mat(color.lerp(Color.WHITE, 0.45), true), Vector3(0, height * 0.88, 0.32), Vector3(0, 0, -0.6)),
		Vector3.ZERO)
	_emit({"tex": "spark", "amount": 22, "life": 1.6, "size": 0.14, "smin": 0.5, "smax": 1.2, "radius": height * 0.45,
		"pos": Vector3(0, height * 0.75, 0), "gravity": Vector3(0, -0.6, 0), "vmin": 0.1, "vmax": 0.4, "spread": 180.0,
		"spin": 90.0, "color": color.lerp(Color.WHITE, 0.5)})
	_emit({"tex": "leaf", "amount": 9, "life": 2.4, "size": 0.2, "radius": height * 0.4, "pos": Vector3(0, height * 0.9, 0),
		"gravity": Vector3(0, -0.5, 0), "vmin": 0.1, "vmax": 0.3, "spread": 180.0, "spin": 120.0, "swirl": 0.8,
		"color": color.lerp(Color.WHITE, 0.7)})

func _build_clockwork() -> void:
	_light_base = 2.0
	var gm := _mat(Color(color.r, color.g, color.b, 0.75), true)
	var big := _gear(0.42, 12)
	var small := _gear(0.27, 8)
	_spin_add(_mesh(big, gm, Vector3(-0.22, height * 0.68, 0.34)), Vector3(0, 0, 1.2))
	_spin_add(_mesh(small, gm, Vector3(0.36, height * 0.92, 0.36)), Vector3(0, 0, -1.2 * 12.0 / 8.0))
	_spin_add(_mesh(_gear(0.2, 6), gm, Vector3(0.3, height * 0.45, 0.36)), Vector3(0, 0, -2.4))
	_emit({"tex": "spark", "amount": 24, "life": 1.0, "size": 0.12, "gravity": Vector3(0, 1.2, 0),
		"vmin": 0.5, "vmax": 1.4, "spread": 50.0, "spin": 180.0, "color": color.lerp(Color(1, 0.95, 0.7), 0.4)})

func _build_steam() -> void:
	_light_base = 2.2
	# dense mix-blended puffs, grey-white with a shaded underside so they read on a light deck too
	_emit({"tex": "puff", "amount": 34, "life": 1.5, "size": 0.6, "smin": 0.8, "smax": 1.25, "radius": 0.2, "blend": MIX,
		"pos": Vector3(0, height * 0.75, 0.3), "dir": Vector3(0, 1, 0.3), "spread": 25.0, "gravity": Vector3(0, 0.6, 0),
		"vmin": 1.2, "vmax": 2.2, "damp": 0.8, "grow": [0.4, 1.0], "spin": 40.0, "color": Color(0.9, 0.9, 0.92),
		"ramp": _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.92), Color(0.95, 0.95, 0.95, 0.7), Color(0.9, 0.9, 0.9, 0)],
			[0.0, 0.1, 0.55, 1.0])})
	_emit({"tex": "spark", "amount": 26, "life": 0.9, "size": 0.09, "radius": height * 0.3, "pos": Vector3(0, height * 0.45, 0),
		"gravity": Vector3(0, 2.0, 0), "vmin": 0.6, "vmax": 1.8, "spread": 60.0, "color": color.lerp(Color(1, 0.8, 0.3), 0.3)})

func _build_frost() -> void:
	_light_base = 2.0
	_emit({"tex": "flake", "amount": 34, "life": 1.8, "size": 0.16, "smin": 0.6, "smax": 1.2, "ring": 0.9,
		"pos": Vector3(0, height * 0.2, 0), "gravity": Vector3(0, 0.5, 0), "vmin": 0.4, "vmax": 1.0, "swirl": 3.5,
		"spin": 90.0, "color": color.lerp(Color.WHITE, 0.55)})
	var im := StandardMaterial3D.new()
	im.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	im.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.albedo_color = Color(color.r, color.g, color.b, 0.55).lerp(Color(1, 1, 1, 0.7), 0.35)
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.09 + 0.03 * (i % 2)
		c.height = 0.45 + 0.2 * ((i * 3) % 4) / 3.0
		c.radial_segments = 5
		c.rings = 1
		var r := 0.8 + 0.08 * (i % 3)
		# leaning outward: tip away from the fighter
		_spin_add(_mesh(c, im, Vector3(cos(a) * r, c.height * 0.4, sin(a) * r), Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35)),
			Vector3.ZERO)

func _build_tiki() -> void:
	_light_base = 3.2
	_emit(_flame({"amount": 40, "life": 0.6, "size": 0.38, "ring": 0.85, "pos": Vector3(0, 0.05, 0),
		"vmin": 1.0, "vmax": 2.2, "spread": 10.0}, true))
	_emit({"tex": "spark", "amount": 22, "life": 1.2, "size": 0.09, "radius": height * 0.35, "pos": Vector3(0, height * 0.4, 0),
		"gravity": Vector3(0, -1.5, 0), "vmin": 1.5, "vmax": 3.0, "spread": 70.0, "color": color.lerp(Color(1, 0.85, 0.3), 0.4)})
	var tor := TorusMesh.new()
	tor.inner_radius = 0.8
	tor.outer_radius = 0.92
	tor.rings = 40
	var r := _mesh(tor, _mat(color.lerp(Color(1, 0.8, 0.3), 0.3)), Vector3(0, 0.04, 0))
	r.scale.y = 0.3
	_spin_add(r, Vector3(0, 1.5, 0))

func _build_seafoam() -> void:
	_light_base = 2.0
	for k in 2:
		var off := k * PI
		var ribbon := func(t: float, s: float) -> Vector3:
			var a := t * TAU * 1.6 + off
			var r := lerpf(1.05, 0.6, t)
			var y := lerpf(0.05, height * 0.95, t) + s * 0.28 * sin(t * PI)
			return Vector3(cos(a) * r, y, sin(a) * r)
		var helix := _strip(64, ribbon)
		var m := _mat(Color(color.r, color.g, color.b, 0.55), true)
		_spin_add(_mesh(helix, m, Vector3.ZERO), Vector3(0, 3.0, 0))
	_emit({"tex": "bubble", "amount": 30, "life": 1.0, "size": 0.14, "smin": 0.5, "smax": 1.3, "ring": 0.9,
		"pos": Vector3(0, 0.1, 0), "spread": 50.0, "gravity": Vector3(0, -3.0, 0), "vmin": 1.5, "vmax": 3.0,
		"color": color.lerp(Color.WHITE, 0.6)})

func _build_timber() -> void:
	_light_base = 1.8
	_emit({"tex": "leaf", "amount": 30, "life": 1.6, "size": 0.2, "smin": 0.6, "smax": 1.2, "ring": 0.8,
		"pos": Vector3(0, 0.1, 0), "spread": 15.0, "gravity": Vector3(0, 0.4, 0), "vmin": 0.9, "vmax": 1.6,
		"swirl": 5.0, "spin": 240.0, "hue": 0.06, "color": color.lerp(Color(0.9, 0.7, 0.2), 0.2),
		"ramp": _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 0.1, 0.8, 1.0])})
	_emit(_dust({}))

func _build_rubble() -> void:
	_light_base = 2.0
	var pivot := Node3D.new()
	add_child(pivot)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.42, 0.37, 0.32)
	rm.roughness = 1.0
	rm.emission_enabled = true
	rm.emission = color
	rm.emission_energy_multiplier = 0.35
	for i in 6:
		var a := TAU * i / 6.0
		var s := SphereMesh.new()
		s.radial_segments = 5
		s.rings = 3
		var sz := 0.13 + 0.05 * ((i * 7) % 3)
		s.radius = sz
		s.height = sz * 1.6
		var rock := MeshInstance3D.new()
		rock.mesh = s
		rock.material_override = rm
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rock.position = Vector3(cos(a) * 1.0, height * (0.25 + 0.5 * ((i * 5) % 6) / 5.0), sin(a) * 1.0)
		pivot.add_child(rock)
		_spin_add(rock, Vector3(1.3 + 0.4 * i, 0.9, 0.7), rock.rotation, false)
	_spin_add(pivot, Vector3(0, 1.4, 0))
	_emit(_dust({"amount": 18}))
	_emit({"tex": "spark", "amount": 16, "life": 0.5, "size": 0.1, "radius": 0.6, "pos": Vector3(0, 0.15, 0),
		"spread": 60.0, "gravity": Vector3(0, -6.0, 0), "vmin": 2.0, "vmax": 3.5, "color": color.lerp(Color.WHITE, 0.3)})

# ---------------------------------------------------------------- pieces

## Flame particles. solid: mix-blended, saturated core going to a darker edge (keeps its colour on bright
## stages); otherwise additive glow.
func _flame(o: Dictionary, solid := false) -> Dictionary:
	var hot := color.lerp(Color(1, 1, 0.75), 0.6)
	var base := {"tex": "flame", "gravity": Vector3(0, 2.5, 0), "vmin": 0.6, "vmax": 1.4, "spread": 15.0, "grow": [1.0, 0.25],
		"color": Color.WHITE, "ramp": _ramp([Color(hot.r, hot.g, hot.b, 0), hot, color,
			Color(color.r * 0.6, color.g * 0.25, color.b * 0.2, 0)], [0.0, 0.12, 0.45, 1.0])}
	if solid:
		var v := _vivid()
		var core := Color.from_hsv(v.h + 0.04, v.s * 0.55, 1.0)   # bright tinted core, never white
		var edge := v.darkened(0.45)
		base["tex"] = "flame_shaded"
		base["blend"] = MIX
		base["ramp"] = _ramp([Color(core.r, core.g, core.b, 0), core, v, Color(edge.r, edge.g, edge.b, 0.85),
			Color(edge.r * 0.6, edge.g * 0.6, edge.b * 0.6, 0)], [0.0, 0.08, 0.35, 0.75, 1.0])
	base.merge(o, true)
	return base

## pc_color pushed to full saturation (for mix-blended pieces, which don't glow).
func _vivid() -> Color:
	return Color.from_hsv(color.h, minf(1.0, color.s * 1.15 + 0.15), 0.85)

func _dust(o: Dictionary) -> Dictionary:
	var base := {"tex": "dot", "amount": 14, "life": 1.2, "size": 0.45, "ring": 0.6, "pos": Vector3(0, 0.1, 0), "blend": MIX,
		"gravity": Vector3(0, 0.3, 0), "vmin": 0.6, "vmax": 1.2, "spread": 70.0, "dir": Vector3.UP, "damp": 1.0,
		"grow": [0.4, 1.0], "color": Color(0.55, 0.45, 0.33),
		"ramp": _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)], [0.0, 0.2, 1.0])}
	base.merge(o, true)
	return base

## One particle emitter from a handful of options; the empty dict gives Corvo's rising motes.
func _emit(o: Dictionary) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = o.get("amount", 40)
	p.lifetime = o.get("life", 1.0)
	p.explosiveness = o.get("burst", 0.0)
	if o.has("ring"):
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = o["ring"]
		p.emission_ring_inner_radius = o["ring"] * 0.8
		p.emission_ring_height = 0.05
	else:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = o.get("radius", height * 0.4)
	p.direction = o.get("dir", Vector3.UP)
	p.spread = o.get("spread", 25.0)
	p.gravity = o.get("gravity", Vector3(0, 1.5, 0))
	p.initial_velocity_min = o.get("vmin", 0.4)
	p.initial_velocity_max = o.get("vmax", 1.4)
	p.damping_min = o.get("damp", 0.0)
	p.damping_max = o.get("damp", 0.0)
	p.tangential_accel_min = o.get("swirl", 0.0)
	p.tangential_accel_max = o.get("swirl", 0.0)
	if o.has("spin"):
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.angular_velocity_min = -o["spin"]
		p.angular_velocity_max = o["spin"]
	p.scale_amount_min = o.get("smin", 1.0)
	p.scale_amount_max = o.get("smax", 1.0)
	if o.has("grow"):
		var c := Curve.new()
		c.add_point(Vector2(0, o["grow"][0]))
		c.add_point(Vector2(1, o["grow"][1]))
		p.scale_amount_curve = c
	p.hue_variation_min = -o.get("hue", 0.0)
	p.hue_variation_max = o.get("hue", 0.0)
	p.color = o.get("color", color)
	p.color_ramp = o.get("ramp", _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 0.2, 1.0]))
	var q := QuadMesh.new()
	var sz: float = o.get("size", 0.12)
	q.size = Vector2(sz, sz)
	q.material = _particle_mat(o.get("tex", "dot"), o.get("blend", ADD))
	p.mesh = q
	p.position = o.get("pos", Vector3(0, height * 0.5, 0))
	p.emitting = false
	add_child(p)
	_emitters.append(p)
	return p

func _particle_mat(tex: String, add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = _texture(tex)
	return m

## Glowing see-through surface (rings, ribbons, gears).
func _mat(c: Color, vcol := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = vcol
	m.albedo_color = c
	return m

func _mesh(m: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

## A node that turns at `speed` rad/s per axis and grows with the aura's strength (`fade` false: keeps its size).
func _spin_add(n: Node3D, speed: Vector3, base_rot = null, fade := true) -> void:
	_spin.append([n, n.rotation if base_rot == null else base_rot, speed, n.scale if fade else Vector3.ZERO])

func _ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	return g

## Triangle-strip ribbon: f(t 0..1 along, s 0/1 across) -> point. Vertex alpha fades out at both ends.
func _strip(n: int, f: Callable) -> ImmediateMesh:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in n + 1:
		var t := i / float(n)
		var a := clampf(sin(t * PI) * 2.0, 0.0, 1.0)
		for s in [0.0, 1.0]:
			im.surface_set_color(Color(1, 1, 1, a))
			im.surface_add_vertex(f.call(t, s))
	im.surface_end()
	return im

## Flat gear (XY plane) with `teeth` square-ish teeth; no end fade.
func _gear(r: float, teeth: int) -> ImmediateMesh:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := teeth * 8
	for i in n + 1:
		var t := i / float(n)
		var a := t * TAU
		var k := fposmod(t * teeth, 1.0)
		var ro := r * (1.22 if k > 0.12 and k < 0.5 else 1.0)
		var ri := r * 0.62
		im.surface_set_color(Color.WHITE)
		im.surface_add_vertex(Vector3(cos(a) * ri, sin(a) * ri, 0))
		im.surface_set_color(Color.WHITE)
		im.surface_add_vertex(Vector3(cos(a) * ro, sin(a) * ro, 0))
	im.surface_end()
	return im

func _make_arcs(floor_ring: bool) -> void:
	_arc_floor = floor_ring
	_arc_mesh = ImmediateMesh.new()
	_arcs = MeshInstance3D.new()
	_arcs.mesh = _arc_mesh
	_arc_mat = StandardMaterial3D.new()
	_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_mat.albedo_color = color.lerp(Color.WHITE, 0.5)
	_arc_mat.emission_enabled = true
	_arc_mat.emission = color
	_arc_mat.emission_energy_multiplier = 6.0
	_arcs.material_override = _arc_mat
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arcs)

## Two energy wings: large soft quads angled back from the shoulders.
func _make_wings(solid := false) -> void:
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if solid else BaseMaterial3D.BLEND_MODE_ADD
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	wm.albedo_texture = _wing_texture(solid)
	for side in [-1.0, 1.0]:
		var w := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.6, 1.0)
		qm.center_offset = Vector3(0.8, 0, 0)   # root at the shoulder; left wing is mirrored via scale
		w.mesh = qm
		w.material_override = wm
		w.position = Vector3(0, height * 0.72, 0.18)   # just behind the shoulders (+Z is the back)
		w.set_meta("side", side)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w)
		_wings.append(w)

## Feathered energy wing: tapered, streaked, fading at the tips. u runs root→tip.
## solid: saturated colour darkening toward the edges, for mix blending.
## Made once per colour and kind, then shared (it was 18,432 pixels worked out in script for every fighter view built:
## the fight's, each HUD face's and each select-screen panel's, tens of milliseconds a time; 2026-11-27).
static var _wing_cache := {}
func _wing_texture(solid := false) -> Texture2D:
	var ck := "%s|%s|%s" % [color.to_html(), str(solid), _vivid().to_html() if solid else ""]
	if _wing_cache.has(ck): return _wing_cache[ck]
	var tex := _make_wing_texture(solid)
	_wing_cache[ck] = tex
	return tex

func _make_wing_texture(solid: bool) -> Texture2D:
	var w := 192
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := x / float(w - 1)
			var v := (y / float(h - 1)) * 2.0 - 1.0
			# wing outline: wide at the shoulder, sweeping up and narrowing to the tip
			var center := -0.35 * u * u
			var half := 0.75 * (1.0 - u) + 0.08
			var d := absf(v - center) / half
			var shape := clampf(1.0 - d, 0.0, 1.0)
			shape = shape * shape * (3.0 - 2.0 * shape)
			# feather streaks
			var streak := 0.55 + 0.45 * absf(sin(u * 9.0 + v * 7.0))
			var a := shape * streak * (1.0 - u * u) * smoothstep(0.0, 0.12, u)
			var c := color.lerp(Color.WHITE, 0.35 * shape)
			if solid:
				c = _vivid().lerp(Color(1, 1, 0.6), 0.25 * shape * shape).darkened(0.5 * (1.0 - shape))
				a = minf(a * 1.3, 0.85)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	return ImageTexture.create_from_image(img)

## White particle sprites (tinted by the particle colour): dot, spark (4-point star), flake (6 arms),
## bubble (ring + glint), flame (teardrop, tip up), leaf (pointed oval with a midrib); flame_shaded and puff
## (lumpy cloud) also darken toward their edges, for mix-blended solid-looking particles.
static func _texture(kind: String) -> Texture2D:
	if _tex.has(kind): return _tex[kind]
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var px := (x + 0.5) / n * 2.0 - 1.0
			var py := (y + 0.5) / n * 2.0 - 1.0     # +y is down in the image
			var r := sqrt(px * px + py * py)
			var a := 0.0
			var shade := 1.0      # rgb: < 1 darkens that part of the sprite (shaded kinds, for mix blending)
			match kind:
				"spark":
					var star := maxf(exp(-absf(px) * 14.0) * maxf(1.0 - absf(py), 0.0),
						exp(-absf(py) * 14.0) * maxf(1.0 - absf(px), 0.0))
					a = maxf(star, pow(maxf(1.0 - r * 2.2, 0.0), 2.0))
				"flake":
					var ang := atan2(py, px)
					var arm := pow(absf(cos(ang * 3.0)), 40.0) * maxf(1.0 - r, 0.0)
					var tick := pow(absf(cos(ang * 3.0 + PI * 0.5)), 30.0) * exp(-pow((r - 0.55) * 8.0, 2.0)) * 0.7
					a = clampf(arm * 1.4 + tick + maxf(1.0 - r * 4.0, 0.0), 0.0, 1.0)
				"bubble":
					a = exp(-pow((r - 0.78) * 9.0, 2.0)) + 0.12 * float(r < 0.8)
					a += exp(-(pow(px + 0.32, 2.0) + pow(py + 0.32, 2.0)) * 60.0)
				"flame", "flame_shaded":
					var v := (py + 1.0) * 0.5                      # 0 top .. 1 bottom
					var half := 0.75 * sqrt(clampf(v, 0.0, 1.0)) * (1.0 - smoothstep(0.75, 1.0, v) * 0.6)
					var d := absf(px) / maxf(half, 0.001)
					a = clampf(1.0 - d, 0.0, 1.0) * smoothstep(0.0, 0.25, v) * (1.0 - smoothstep(0.85, 1.0, v))
					a = a * a * (3.0 - 2.0 * a)
					if kind == "flame_shaded": shade = lerpf(0.5, 1.0, sqrt(clampf(1.0 - d, 0.0, 1.0)))
				"puff":   # lumpy cloud, lit from above: darker underside and rim
					var blob := 0.0
					for c in [Vector3(0.0, 0.1, 0.62), Vector3(-0.38, 0.22, 0.45), Vector3(0.36, 0.2, 0.48), Vector3(0.05, -0.3, 0.45)]:
						blob = maxf(blob, 1.0 - Vector2(px - c.x, py - c.y).length() / c.z)
					a = smoothstep(0.0, 0.35, blob)
					shade = clampf(1.0 - 0.4 * clampf(py * 0.6 + 0.35, 0.0, 1.0) - 0.25 * (1.0 - smoothstep(0.0, 0.5, blob)), 0.4, 1.0)
				"leaf":
					var half := 0.42 * sqrt(maxf(1.0 - py * py, 0.0)) * (1.0 - 0.3 * absf(py))
					var d := absf(px) / maxf(half, 0.001)
					a = clampf((1.0 - d) * 3.0, 0.0, 1.0) * (1.0 - 0.35 * exp(-px * px * 400.0))
				_:
					a = pow(clampf(1.0 - r, 0.0, 1.0), 1.5)
			img.set_pixel(x, y, Color(shade, shade, shade, clampf(a, 0.0, 1.0)))
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t

# ---------------------------------------------------------------- per frame

func update(active: bool, delta: float) -> void:
	_t += delta
	strength = move_toward(strength, 1.0 if active else 0.0, delta * 3.0)
	visible = strength > 0.01
	if not visible:
		for e in _emitters: e.emitting = false
		return
	for e in _emitters: e.emitting = active
	var flick := 0.8 + 0.2 * sin(_t * 13.0)
	if style == "kaboom":
		flick = 0.7 + 2.0 * GameConfig.flash_k() * maxf(0.0, 1.0 - fposmod(_t, 0.55) / 0.15)   # pops with each burst (softer: REDUCE FLASHING)
	elif style == "dragonfire" or style == "tiki":
		flick = 0.75 + 0.15 * sin(_t * 17.0) + 0.1 * sin(_t * 29.0)
	_light.light_energy = _light_base * strength * flick
	if _arcs != null:
		_arc_timer -= delta
		if _arc_timer <= 0.0:
			_arc_timer = 0.05
			_draw_arcs()
	for w in _wings:
		var side: float = w.get_meta("side")
		w.rotation = Vector3(0.25, side * (0.55 + 0.25 * sin(_t * 6.0)), side * 0.3)
		w.scale = Vector3(side, 1.0, 1.0) * strength
	if _ring != null:
		_ring.rotation = Vector3(0.25 * sin(_t * 1.7), _t * 2.5, 0.2 * cos(_t * 1.3))
		_ring2.rotation = Vector3(0.3 * cos(_t * 1.1), -_t * 1.8, 0.25 * sin(_t * 1.9))
		_ring.scale = Vector3.ONE * strength
		_ring2.scale = Vector3.ONE * strength
	for s in _spin:
		var n: Node3D = s[0]
		n.rotation = s[1] + s[2] * _t
		if s[3] != Vector3.ZERO: n.scale = s[3] * strength
	if style == "moon" and _spin.size() > 0:
		(_spin[0][0] as Node3D).rotation.z = -0.6 + 0.2 * sin(_t * 1.5)   # the crescent rocks gently
	for p in _pulses:
		var k := fposmod(_t / p[2] + p[3], 1.0)
		var n: Node3D = p[0]
		var sc: float = lerpf(0.3, p[4], k) * strength
		n.scale = Vector3(sc, sc * p[6], sc)
		var m: StandardMaterial3D = p[1]
		m.albedo_color.a = (1.0 - k) * p[5]

func _draw_arcs() -> void:
	_arc_mesh.clear_surfaces()
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for k in 4:
		var a: Vector3
		var b: Vector3
		if _arc_floor:   # from the floor ring up to the body
			var ang := _rng.randf() * TAU
			a = Vector3(cos(ang) * 0.86, 0.06, sin(ang) * 0.86)
			b = Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.3, height * 0.8), _rng.randf_range(-0.3, 0.3))
		else:
			a = Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.2, height), _rng.randf_range(-0.5, 0.5))
			b = a + Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.9, 0.9))
		var prev := a
		for s in range(1, 7):
			var p := a.lerp(b, s / 6.0) + Vector3(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.12, 0.12))
			_arc_mesh.surface_add_vertex(prev)
			_arc_mesh.surface_add_vertex(p)
			prev = p
	_arc_mesh.surface_end()
