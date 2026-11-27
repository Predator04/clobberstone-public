## How a Clobberstone looks (in the arena and anywhere else one is drawn): not a faceted gem but a
## chunky, smooth slate pebble with a glowing rune carved into both faces and a glowing band round
## its middle. Each of the three has its own colour and rune: teal peak, magenta ring, lime star.
class_name StoneLook

const COLORS := [Color(0.15, 1.0, 0.85), Color(1.0, 0.25, 0.8), Color(0.45, 1.0, 0.12)]
const NAMES := ["Peak", "Ring", "Star"]
## COLOUR ASSIST (GameConfig.assist): teal, violet and gold instead. Under simulated protanopia, deuteranopia and
## tritanopia every pair stays >= 43 apart (CIELAB dE; the usual set falls to 32 for deuteranopia and 13 for
## tritanopia, teal against lime). The symbols (AssistMarks) do the rest.
const COLORS_ASSIST := [Color("#26FFD9"), Color("#A64DFF"), Color("#FFD21A")]

## Stone g's colour now (read this, not COLORS).
static func color(g: int) -> Color:
	return COLORS_ASSIST[posmod(g, 3)] if GameConfig.assist() else COLORS[posmod(g, 3)]
## X-ray (like the fighters, ModelFighterView): where a wall, a catwalk or a column hides an arena stone, it is drawn
## through it as a flat silhouette: the pebble gold-white, its band and rune in the stone's own colour.
const XRAY_BODY := Color(1.0, 0.9, 0.55, 0.75)
const XRAY_ALPHA := 0.9

## The stone's Higgsfield picture (art/stones, tools/make_item_icons.py), for the HUD sockets; null if it isn't there.
static var _pics := {}
static func pic(g: int) -> Texture2D:
	var path := "res://assets/stones/stone_%s.png" % String(NAMES[g % 3]).to_lower()
	if not _pics.has(path): _pics[path] = load(path) if ResourceLoader.exists(path) else null
	return _pics[path]

static func _xray(m: BaseMaterial3D, c: Color) -> void:
	m.stencil_mode = BaseMaterial3D.STENCIL_MODE_XRAY
	m.stencil_color = c

static func _glow(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	m.roughness = 0.3
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, rot_z: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = size
	mi.mesh = b; mi.material_override = m; mi.position = pos; mi.rotation.z = rot_z
	parent.add_child(mi)

## A stone node, about 0.6 m across, centred on its origin. xray: seen through walls (arena stones).
static func build(g: int, xray: bool = true) -> Node3D:
	var root := Node3D.new()
	var col: Color = color(g)
	# the pebble: a squashed sphere of dark slate with a faint tint of its colour
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.3; sm.height = 0.6; sm.radial_segments = 24; sm.rings = 12
	body.mesh = sm
	var slate := StandardMaterial3D.new()
	slate.albedo_color = Color(0.2, 0.19, 0.24).lerp(col, 0.06)
	slate.roughness = 0.75
	slate.rim_enabled = true; slate.rim = 0.35; slate.rim_tint = 0.8
	slate.emission_enabled = true; slate.emission = col; slate.emission_energy_multiplier = 0.06
	if xray: _xray(slate, XRAY_BODY)
	body.material_override = slate
	body.scale = Vector3(1.0, 0.78, 0.62)
	root.add_child(body)
	# the glowing band round its middle
	var band := MeshInstance3D.new()
	var tor := TorusMesh.new(); tor.inner_radius = 0.29; tor.outer_radius = 0.32; tor.rings = 32; tor.ring_segments = 8
	band.mesh = tor
	var band_m := _glow(col, 3.5)
	var xc := Color(col.lerp(Color.WHITE, 0.35), XRAY_ALPHA)
	if xray: _xray(band_m, xc)
	band.material_override = band_m
	band.rotation.x = PI / 2   # (a child of the pebble, so it hugs its squashed edge)
	body.add_child(band)
	# the rune on both faces
	var rune_m := _glow(col, 5.0)
	if xray: _xray(rune_m, xc)
	for side in [-1.0, 1.0]:
		var face := Node3D.new()
		face.position = Vector3(0, 0.0, side * 0.182)
		root.add_child(face)
		match g % 3:
			0:   # a peak (chevron) over a dot
				_box(face, Vector3(0.2, 0.045, 0.03), Vector3(-0.06, 0.03, 0), 0.7, rune_m)
				_box(face, Vector3(0.2, 0.045, 0.03), Vector3(0.06, 0.03, 0), -0.7, rune_m)
				_box(face, Vector3(0.06, 0.06, 0.03), Vector3(0, -0.09, 0), 0.0, rune_m)
			1:   # a ring
				var ring := MeshInstance3D.new()
				var rt := TorusMesh.new(); rt.inner_radius = 0.06; rt.outer_radius = 0.1; rt.rings = 20
				ring.mesh = rt; ring.material_override = rune_m; ring.rotation.x = PI / 2
				ring.scale = Vector3(1, 0.4, 1)
				face.add_child(ring)
			2:   # a four-point star
				_box(face, Vector3(0.24, 0.045, 0.03), Vector3.ZERO, 0.0, rune_m)
				_box(face, Vector3(0.045, 0.2, 0.03), Vector3.ZERO, 0.0, rune_m)
				_box(face, Vector3(0.11, 0.035, 0.03), Vector3.ZERO, PI / 4, rune_m)
				_box(face, Vector3(0.11, 0.035, 0.03), Vector3.ZERO, -PI / 4, rune_m)
	var lamp := OmniLight3D.new()
	lamp.light_color = col
	lamp.light_energy = 1.4
	lamp.omni_range = 3.5
	root.add_child(lamp)
	return root
