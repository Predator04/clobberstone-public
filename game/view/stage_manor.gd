## Hollowmoor Manor: a friendly-spooky haunted mansion's grand hall at night. Everything that collides comes from the
## sim layout (Stage.LAYOUTS[PH_MANOR]); this file dresses it and animates it: the checkered hall floor (raised:
## Stage.HALL_Y) round the trapdoors, the cellar under them with its two bed-spring pads, the gallery up two big stair
## steps along the +Z wall (the back left on screen), the broken-down +X wall (back right) the moon shines over, the
## gargoyle lever ("manor_lever"), the two chandeliers ("manor_chandelier": they creak, flicker, crash down and are
## winched back up; their ring shows on the floor first), the two revolving bookcases ("manor_bookcase") with their rugs,
## suits of armour ("manor_armor") on the gallery, candles, banners and moonlit windows. The near walls are a low
## balustrade, so the camera sees in. The night sky (sky_9) is CartoonLook's, set low so its moon sits over the wall.
class_name StageManor
extends StageSkyhook

const H := Stage.HALL_Y / 1000.0     # the hall floor (world y)
const WALL := 8.0                     # the walls' inner faces (the arena's edge)
const THICK := 0.5
const TOP := 8.2                      # a full-height wall's top
const GALLERY_Y := 3.6
const BOOK_W := 2.2                   # a bookcase (model) across, tall, deep
const BOOK_H := 3.3
const BOOK_D := 0.6
const GAP := 2.5                      # the opening it turns in

var chands: Array = []        # [{root, light, ring, ring_mat, shadow_mat, spot: Vector3, sway: float}]
var books: Array = []         # [{pivot, base_yaw, frame_mat, rug_glow, rug_mat, dust: CPUParticles3D, light}]
var doors: Array = []         # [pivot, open sign]
var door_rim: StandardMaterial3D
var door_dust: CPUParticles3D
var springs: Array = []       # [plate Node3D, coil Node3D, pad index]
var lever_model: Node3D
var lever_light: OmniLight3D
var lever_ring: StandardMaterial3D
var lever_yaw := 0.0
var candles: Array = []       # [OmniLight3D, base energy, phase]
var _book_puffed := -1

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_MANOR]
	_manor_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_hall_floor()
	_cellar(lay["objs"])
	_trapdoors()
	_walls()
	_gallery(lay["plats"])
	_bookcases()
	_lever(lay["objs"][Stage.MANOR_LEVER])
	_chandeliers()
	_hall_hatches(lay.get("hatches", []))
	_outside()
	cur = self

## Night: a cold moon from the back right (the broken wall's side), a dim purple fill from the front, the sky dark
## (CartoonLook puts the painted night sky in, and leaves these lights as they are: CartoonLook.NIGHT).
func _manor_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.05, 0.05, 0.18)
	ps.sky_horizon_color = Color(0.16, 0.14, 0.38)
	ps.ground_horizon_color = Color(0.1, 0.1, 0.25)
	ps.ground_bottom_color = Color(0.04, 0.04, 0.1)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.4, 0.62)
	e.ambient_light_energy = 0.9
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.45
	e.glow_hdr_threshold = 1.1
	e.ssao_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(0.2, 0.18, 0.4)
	e.fog_density = 0.004
	env.environment = e
	add_child(env)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-42, 125, 0)   # from the back right, high
	moon.light_color = Color(0.68, 0.76, 1.0)
	moon.light_energy = 1.05
	moon.shadow_enabled = true
	moon.shadow_blur = 1.5
	moon.shadow_opacity = 0.7
	moon.directional_shadow_max_distance = 60.0
	add_child(moon)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, -60, 0)
	fill.light_color = Color(0.72, 0.5, 0.95)
	fill.light_energy = 0.35
	add_child(fill)

## An unshaded see-through colour (rings, glows, rug highlights): `painted` so CartoonLook leaves it alone.
func _glow(c: Color, energy := 1.5, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.set_meta("painted", true)
	return m

func _flat(m: MeshInstance3D) -> MeshInstance3D:
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

# ------------------------------------------------------------------ the hall
## The checkered floor (manor_floor, painted) as four slabs round the trapdoors, on a stone foundation that goes down
## past the cellar; the trapdoors' iron frame.
func _hall_floor() -> void:
	var tile := _plain("manor_floor", Color(0.62, 0.5, 0.72), 0.0, 0.55)
	var stone := _plain("manor_stone", Color(0.3, 0.27, 0.38), 0.0, 0.9)
	var iron := _plain("manor_iron", Color(0.16, 0.15, 0.2), 0.4, 0.5)
	var tb: Array = Stage.TRAP_BOX
	var x0: float = tb[0] / 1000.0
	var x1: float = tb[1] / 1000.0
	var z0: float = -tb[3] / 1000.0   # (world z runs the other way)
	var z1: float = -tb[2] / 1000.0
	var e := WALL + THICK
	var slab := 0.3
	for part in [[-e, e, -e, z0], [-e, e, z1, e], [-e, x0, z0, z1], [x1, e, z0, z1]]:
		var w: float = part[1] - part[0]
		var d: float = part[3] - part[2]
		var c := Vector3((part[0] + part[1]) / 2.0, 0, (part[2] + part[3]) / 2.0)
		_box(Vector3(w, slab, d), c + Vector3(0, H - slab / 2, 0), tile)
		_box(Vector3(w, 4.0, d), c + Vector3(0, H - slab - 2.0, 0), stone)
	# the trapdoors' frame: iron rails round the hole, flush with the floor
	var fw := 0.14
	_box(Vector3(x1 - x0 + fw * 2, 0.04, fw), Vector3(0, H + 0.005, z0 - fw / 2), iron)
	_box(Vector3(x1 - x0 + fw * 2, 0.04, fw), Vector3(0, H + 0.005, z1 + fw / 2), iron)
	_box(Vector3(fw, 0.04, z1 - z0), Vector3(x0 - fw / 2, H + 0.005, 0), iron)
	_box(Vector3(fw, 0.04, z1 - z0), Vector3(x1 + fw / 2, H + 0.005, 0), iron)
	# a glowing rim just inside the frame: lights up while the doors warn / stand open
	door_rim = _glow(Color(1.0, 0.45, 0.15), 2.5, 0.0)
	for r in [[Vector3(x1 - x0, 0.02, 0.1), Vector3(0, H + 0.03, z0 - 0.05)], [Vector3(x1 - x0, 0.02, 0.1), Vector3(0, H + 0.03, z1 + 0.05)],
			[Vector3(0.1, 0.02, z1 - z0), Vector3(x0 - 0.05, H + 0.03, 0)], [Vector3(0.1, 0.02, z1 - z0), Vector3(x1 + 0.05, H + 0.03, 0)]]:
		_flat(_box(r[0], r[1], door_rim))

## The cellar under the trapdoors: dirt floor, stone walls (the foundation's insides), cobwebby beams, a dim green
## lantern; and the two springs (the PH_MANOR pads): an old bed-spring mattress in each half that bounces up when it
## throws someone out.
func _cellar(objs: Array) -> void:
	var dirt := _plain("manor_dirt", Color(0.24, 0.2, 0.2), 0.0, 1.0)
	var tb: Array = Stage.TRAP_BOX
	var w: float = (tb[1] - tb[0]) / 1000.0
	var d: float = (tb[3] - tb[2]) / 1000.0
	_box(Vector3(w + 0.4, 0.2, d + 0.4), Vector3(0, -0.1, 0), dirt)
	var wood := _plain("manor_wood", Color(0.36, 0.22, 0.16), 0.0, 0.8)
	for x in [-w / 2 + 0.09, w / 2 - 0.09]:   # corner posts (in the walls' corners: nothing to walk into)
		for z in [-d / 2 + 0.09, d / 2 - 0.09]:
			_box(Vector3(0.18, H, 0.18), Vector3(x, H / 2, z), wood)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.45, 1.0, 0.6)
	lamp.light_energy = 1.2
	lamp.omni_range = 4.0
	lamp.position = Vector3(0, 0.9, 0)
	add_child(lamp)
	var fabric := _plain("manor_mattress", Color(0.78, 0.66, 0.84), 0.0, 0.9)
	var stripe := _plain("manor_stripe", Color(0.42, 0.24, 0.55), 0.0, 0.9)
	var steel := _plain("manor_spring", Color(0.7, 0.7, 0.75), 0.6, 0.4)
	for i in objs.size():
		var e: Dictionary = objs[i]
		if int(e["kind"]) != D.OBJ_PAD: continue
		var box: Array = e["box"]
		var c := FighterView.sim_to_world((box[0] + box[1]) / 2, 0, (box[2] + box[3]) / 2)
		var pw: float = (box[1] - box[0]) / 1000.0 - 0.3
		var pd: float = (box[3] - box[2]) / 1000.0 - 0.3
		var coil := Node3D.new()
		coil.position = c
		cur.add_child(coil)
		for sx in [-0.3, 0.3]:   # the springs under it (squashed flat until it bounces)
			for sz in [-0.3, 0.3]:
				for k in 3:
					var t := MeshInstance3D.new()
					var tor := TorusMesh.new()
					tor.inner_radius = 0.16; tor.outer_radius = 0.22
					t.mesh = tor
					t.material_override = steel
					t.position = Vector3(sx * pw, 0.1 + k * 0.12, sz * pd)
					coil.add_child(t)
		var plate := Node3D.new()
		plate.position = c
		cur.add_child(plate)
		_box(Vector3(pw, 0.08, pd), Vector3(0, 0.04, 0), fabric).reparent(plate, false)
		for k in 5:   # ticking stripes
			_box(Vector3(pw * 0.16, 0.085, pd), Vector3((k - 2) * pw * 0.2, 0.045, 0), stripe).reparent(plate, false)
		springs.append([plate, coil, i])

## The trapdoors: two heavy plank doors over the cellar, hinged at their outer edges; they swing down into the
## cellar to open and back up to shut (lifting anyone down there); they rattle and the rim glows while they warn.
func _trapdoors() -> void:
	var wood := _plain("manor_door", Color(0.42, 0.27, 0.17), 0.0, 0.85)
	var dark := _plain("manor_door_gap", Color(0.12, 0.08, 0.06), 0.0, 0.9)
	var iron := _plain("manor_iron", Color(0.16, 0.15, 0.2), 0.4, 0.5)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var tb: Array = Stage.TRAP_BOX
	var hw: float = (tb[1] - tb[0]) / 2000.0   # each door's width (x)
	var d: float = (tb[3] - tb[2]) / 1000.0
	for sgn in [-1.0, 1.0]:   # west door hinged at -hw, east at +hw
		var piv := Node3D.new()
		piv.position = Vector3(sgn * hw, H, 0)
		cur.add_child(piv)
		var mid: float = -sgn * hw / 2.0     # the door's middle, from its hinge
		_box(Vector3(hw - 0.02, 0.1, d - 0.02), Vector3(mid, -0.05, 0), dark).reparent(piv, false)
		var n := 6
		for k in n:   # planks across
			var z := -d / 2 + (k + 0.5) * d / n
			_box(Vector3(hw - 0.06, 0.1, d / n - 0.05), Vector3(mid, -0.045, z), wood).reparent(piv, false)
		for z in [-d * 0.32, d * 0.32]:   # iron straps from the hinge
			_box(Vector3(hw * 0.8, 0.11, 0.12), Vector3(-sgn * hw * 0.4, -0.04, z), iron).reparent(piv, false)
		var ring := MeshInstance3D.new()   # a ring pull near the meeting edge
		var tor := TorusMesh.new()
		tor.inner_radius = 0.09; tor.outer_radius = 0.13
		ring.mesh = tor
		ring.material_override = brass
		ring.position = Vector3(-sgn * (hw - 0.3), 0.015, 0)
		piv.add_child(ring)
		doors.append([piv, sgn])
	door_dust = CPUParticles3D.new()
	door_dust.amount = 40
	door_dust.lifetime = 0.8
	door_dust.emitting = false
	door_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	door_dust.emission_box_extents = Vector3(hw * 2, 0.05, d / 2)
	door_dust.direction = Vector3(0, 1, 0)
	door_dust.spread = 30.0
	door_dust.initial_velocity_min = 0.6
	door_dust.initial_velocity_max = 1.4
	door_dust.gravity = Vector3(0, -0.5, 0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.75, 0.7, 0.65, 0.5))
	ramp.set_color(1, Color(0.6, 0.55, 0.5, 0.0))
	door_dust.color_ramp = ramp
	door_dust.mesh = _puff_mesh(0.35)
	door_dust.position = Vector3(0, H + 0.05, 0)
	add_child(door_dust)

## A soft round billboard puff (dust, cobweb fluff).
func _puff_mesh(size: float) -> QuadMesh:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64; gt.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = gt
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.set_meta("painted", true)
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = m
	return qm

# ------------------------------------------------------------------ walls
## The two far walls (+Z: the back left on screen, tall, moonlit windows over the gallery; +X: the back right, broken
## down along most of its length so the moon shows over it) and the two near ones (a low balustrade).
func _walls() -> void:
	var plaster := _plain("manor_wall", Color(0.38, 0.33, 0.5), 0.0, 0.9)
	var panel := _plain("manor_panel", Color(0.3, 0.18, 0.2), 0.0, 0.75)
	var trim := _plain("manor_trim", Color(0.55, 0.45, 0.3), 0.3, 0.6)
	var stone := _plain("manor_stone", Color(0.3, 0.27, 0.38), 0.0, 0.9)
	var e := WALL + THICK
	var zc := -(WALL + THICK / 2)   # the +Z wall's middle (world z)
	var xc := WALL + THICK / 2      # the +X wall's middle (world x)
	var ax: float = Stage.BOOK_A / 1000.0
	var bz: float = -Stage.BOOK_B / 1000.0
	# +Z wall, round bookcase A's opening (and two shallow niches for the armour up on the gallery)
	for seg in [[-e, ax - GAP / 2, TOP], [ax + GAP / 2, -0.6, TOP], [0.6, 5.4, TOP], [6.6, e, TOP]]:
		_box(Vector3(seg[1] - seg[0], seg[2] + 1.0, THICK), Vector3((seg[0] + seg[1]) / 2, (seg[2] - 1.0) / 2, zc), plaster)
	_box(Vector3(GAP, TOP - (H + BOOK_H + 0.2), THICK), Vector3(ax, (TOP + H + BOOK_H + 0.2) / 2, zc), plaster)   # over the opening
	for nx in [0.0, 6.0]:   # the niches: below and above them, and their backs
		_box(Vector3(1.2, GALLERY_Y + 1.0, THICK), Vector3(nx, (GALLERY_Y - 1.0) / 2, zc), plaster)
		_box(Vector3(1.2, TOP - GALLERY_Y - 2.8, THICK), Vector3(nx, (TOP + GALLERY_Y + 2.8) / 2, zc), plaster)
		_box(Vector3(1.2, 2.8, 0.2), Vector3(nx, GALLERY_Y + 1.4, -(WALL + THICK + 0.1)), panel)
	# +X wall: full height by the gallery and the lever, broken down to a ragged top past them, whole again (lower)
	# round bookcase B's opening
	_box(Vector3(THICK, TOP + 1.0, 8.6 - 3.0), Vector3(xc, (TOP - 1.0) / 2, (-8.6 - 3.0) / 2), plaster)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var z := -3.0
	var bstart := bz - GAP / 2 - 0.7   # (a pillar beside bookcase B's opening holds its lintel up)
	while z < bstart - 0.01:   # the broken stretch: lumps of wall of uneven height, a jagged top
		var w := minf(rng.randf_range(0.6, 1.1), bstart - z)
		var top := H + rng.randf_range(1.6, 2.9)
		if z < -2.2: top = H + 4.2 - (z + 3.0) * 2.0   # (stepping down from the whole part)
		_box(Vector3(THICK, top + 1.0, w), Vector3(xc, (top - 1.0) / 2, z + w / 2), plaster)
		if rng.randf() < 0.5:   # a broken block sitting on top, askew
			_box(Vector3(THICK * 0.9, 0.35, w * 0.6), Vector3(xc + rng.randf_range(-0.05, 0.05), top + 0.12, z + w / 2), stone, Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.25, 0.25)))
		z += w
	var btop := H + BOOK_H + 1.4
	_box(Vector3(THICK, btop + 1.0, e - (bz + GAP / 2)), Vector3(xc, (btop - 1.0) / 2, (bz + GAP / 2 + e) / 2), plaster)
	_box(Vector3(THICK, btop + 1.0, bz - GAP / 2 - bstart), Vector3(xc, (btop - 1.0) / 2, (bstart + bz - GAP / 2) / 2), plaster)
	_box(Vector3(THICK, btop - (H + BOOK_H + 0.2), GAP), Vector3(xc, (btop + H + BOOK_H + 0.2) / 2, bz), plaster)
	# fallen rubble beyond the broken wall; the roof's broken beam ends jutting from the top of the whole corner (short:
	# anything spanning the hall up there came between the camera and the fight)
	var beam := _plain("manor_beam", Color(0.2, 0.13, 0.1), 0.0, 0.85)
	for k in 6:
		_box(Vector3(rng.randf_range(0.5, 1.1), rng.randf_range(0.3, 0.6), rng.randf_range(0.5, 1.0)), Vector3(WALL + THICK + rng.randf_range(0.6, 2.6), H - 0.1, rng.randf_range(-2.5, 3.0)), stone, Vector3(0, rng.randf_range(0, 3), 0))
	for k in 3:
		_box(Vector3(1.4, 0.3, 0.3), Vector3(WALL - 0.4, TOP - 0.3, -7.0 + k * 1.6), beam, Vector3(0, 0, 0.25 + 0.1 * k))
	# dark wood panelling (wainscot) along the far walls' foot, with a gold trim rail
	for seg in [[-WALL, ax - GAP / 2], [ax + GAP / 2, -5.0]]:
		_box(Vector3(seg[1] - seg[0], 1.1, 0.06), Vector3((seg[0] + seg[1]) / 2, H + 0.55, -WALL - 0.03), panel)
		_box(Vector3(seg[1] - seg[0], 0.07, 0.1), Vector3((seg[0] + seg[1]) / 2, H + 1.12, -WALL - 0.03), trim)
	for seg in [[-6.0, -3.0], [bz + GAP / 2, WALL]]:
		_box(Vector3(0.06, 1.1, seg[1] - seg[0]), Vector3(WALL + 0.03, H + 0.55, (seg[0] + seg[1]) / 2), panel)
		_box(Vector3(0.1, 0.07, seg[1] - seg[0]), Vector3(WALL + 0.03, H + 1.12, (seg[0] + seg[1]) / 2), trim)
	# moonlit windows over the gallery (and one over the stairs), banners between them
	for wx in [3.0, -3.8]:
		_window(Vector3(wx, GALLERY_Y + 0.9, -WALL + 0.02), 1.7, 2.8)
	var cloth := _plain("manor_banner", Color(0.42, 0.16, 0.55), 0.0, 0.85)
	for bx in [1.5, 4.5]:
		_box(Vector3(0.9, 2.2, 0.05), Vector3(bx, GALLERY_Y + 2.6, -WALL + 0.05), cloth)
		_box(Vector3(1.05, 0.08, 0.08), Vector3(bx, GALLERY_Y + 3.72, -WALL + 0.07), trim)
		_box(Vector3(0.9, 0.12, 0.06), Vector3(bx, GALLERY_Y + 1.55, -WALL + 0.06), trim)
	# candle sconces: by the stairs and either side of the lever
	_sconce(Vector3(-4.4, H + 2.6, -WALL + 0.1), Vector3(0, 0, 1))
	_sconce(Vector3(WALL - 0.1, H + 2.3, -3.4), Vector3(-1, 0, 0))
	_sconce(Vector3(WALL - 0.1, H + 2.3, -5.6), Vector3(-1, 0, 0))
	# the near sides: a low balustrade on the floor's edge, urns on the corners
	var rail := _plain("manor_rail", Color(0.52, 0.48, 0.62), 0.0, 0.8)
	for side in [0, 1]:
		var along := Vector3(1, 0, 0) if side == 0 else Vector3(0, 0, 1)
		var at := Vector3(0, 0, WALL + 0.15) if side == 0 else Vector3(-WALL - 0.15, 0, 0)
		var len := 2 * WALL + 0.3
		_box(along * len + Vector3(0.22, 0.12, 0.22) - along * 0.22, at + Vector3(0, H + 0.82, 0), rail)
		_box(along * len + Vector3(0.26, 0.1, 0.26) - along * 0.26, at + Vector3(0, H + 0.05, 0), rail)
		var n := 34
		for k in n:
			var p := at + along * (-len / 2 + (k + 0.5) * len / n)
			_cyl(0.05, 0.07, 0.66, p + Vector3(0, H + 0.43, 0), rail, Vector3.ZERO, 8)
	for c in [Vector3(-WALL - 0.15, 0, WALL + 0.15), Vector3(WALL + 0.15, 0, WALL + 0.15), Vector3(-WALL - 0.15, 0, -WALL - 0.15)]:
		_box(Vector3(0.45, 1.1, 0.45), c + Vector3(0, H + 0.55, 0), rail)
		_cyl(0.18, 0.12, 0.35, c + Vector3(0, H + 1.28, 0), trim, Vector3.ZERO, 12)

## A tall arched window glowing with moonlight: glass panes, dark leading, a pointed arch over it.
func _window(foot: Vector3, w: float, h: float) -> void:
	var glass := _glow(Color(0.42, 0.62, 1.0), 1.1, 1.0)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var glass2 := _glow(Color(0.55, 0.42, 0.95), 1.0, 1.0)
	glass2.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var lead := _plain("manor_lead", Color(0.08, 0.07, 0.1), 0.2, 0.6)
	var stone := _plain("manor_rail", Color(0.52, 0.48, 0.62), 0.0, 0.8)
	var rows := 4
	for r in rows:
		for c in 2:
			var pw := w / 2 - 0.06
			var ph := h / rows - 0.06
			_flat(_box(Vector3(pw, ph, 0.02), foot + Vector3((c - 0.5) * w / 2, (r + 0.5) * h / rows, 0), glass if (r + c) % 3 != 1 else glass2))
	for k in 3:   # the leading: uprights and the arch's edges
		_box(Vector3(0.07, h, 0.04), foot + Vector3((k - 1) * w / 2, h / 2, 0.01), lead)
	for r in rows + 1:
		_box(Vector3(w, 0.06, 0.04), foot + Vector3(0, r * h / rows, 0.01), lead)
	_box(Vector3(w + 0.3, 0.14, 0.12), foot + Vector3(0, -0.07, 0.04), stone)   # the sill
	_box(Vector3(w + 0.4, 0.22, 0.14), foot + Vector3(0, h + 0.1, 0.05), stone)   # the lintel
	_box(Vector3(0.5, 0.3, 0.16), foot + Vector3(0, h + 0.3, 0.06), stone)       # its keystone
	var beam := SpotLight3D.new()   # moonlight falling in through it
	beam.light_color = Color(0.55, 0.68, 1.0)
	beam.light_energy = 2.0
	beam.spot_range = 9.0
	beam.spot_angle = 28.0
	beam.position = foot + Vector3(0, h, 0.4)
	beam.rotation_degrees = Vector3(-50, 0, 0)
	add_child(beam)

## A brass candle sconce on a wall (n: the way the wall faces) with a flickering flame and its own little light.
func _sconce(at: Vector3, n: Vector3, lit := true) -> void:
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var wax := _plain("manor_wax", Color(0.95, 0.9, 0.75), 0.0, 0.7)
	var flame := _glow(Color(1.0, 0.7, 0.3), 4.0, 1.0)
	_box(Vector3(0.12 if absf(n.x) > 0.5 else 0.3, 0.3, 0.12 if absf(n.z) > 0.5 else 0.3), at, brass)
	for k in [-1, 0, 1]:
		var side: Vector3 = Vector3(n.z, 0, n.x) * k * 0.18
		var c: Vector3 = at + n * 0.22 + side + Vector3(0, 0.12 - absf(k) * 0.06, 0)
		_cyl(0.07, 0.05, 0.05, c, brass, Vector3.ZERO, 10)
		_cyl(0.035, 0.035, 0.22, c + Vector3(0, 0.13, 0), wax, Vector3.ZERO, 8)
		var f := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.035; sm.height = 0.11
		f.mesh = sm
		f.material_override = flame
		f.position = c + Vector3(0, 0.28, 0)
		cur.add_child(_flat(f))
	if not lit: return
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.4)
	l.light_energy = 1.4
	l.omni_range = 4.5
	l.position = at + n * 0.35 + Vector3(0, 0.45, 0)
	add_child(l)
	candles.append([l, 1.4, at.x * 1.7 + at.z])

# ------------------------------------------------------------------ the gallery
## The two big stair steps (red carpet up them) and the gallery along the +Z wall: a panelled stone front, a carpet
## runner on top, a slim balustrade at its edge (see-through: it sits between the camera and whoever is up there), and
## a suit of armour in each niche.
func _gallery(plats: Array) -> void:
	var stone := _plain("manor_rail", Color(0.52, 0.48, 0.62), 0.0, 0.8)
	var panel := _plain("manor_panel", Color(0.3, 0.18, 0.2), 0.0, 0.75)
	var carpet := _plain("manor_carpet", Color(0.62, 0.1, 0.22), 0.0, 0.95)
	var trim := _plain("manor_trim", Color(0.55, 0.45, 0.3), 0.3, 0.6)
	for k in [5, 6, 7]:
		var p: Array = plats[k]
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		_box(Vector3(w, top - H, d), c + Vector3(0, (top + H) / 2, 0), stone)
		_box(Vector3(w + 0.04, top - H - 0.35, 0.05), Vector3(c.x, (top + H) / 2 - 0.05, z1 + 0.02), panel)   # the panelled front
		_box(Vector3(w + 0.06, 0.08, 0.08), Vector3(c.x, top - 0.04, z1 + 0.03), trim)                          # the nosing
		if k == 7:
			_box(Vector3(w, 0.02, 1.0), Vector3(c.x, top + 0.01, c.z), carpet)   # the runner
			for i in int(w / 1.6):   # arched panels along its front
				var px := x0 + 0.8 + i * 1.6
				_box(Vector3(0.9, top - H - 0.9, 0.04), Vector3(px, H + (top - H) / 2 - 0.1, z1 + 0.05), _plain("manor_panel_dark", Color(0.2, 0.11, 0.13), 0.0, 0.8))
			# the balustrade: a top rail on slim balusters
			_box(Vector3(w, 0.08, 0.1), Vector3(c.x, top + 0.85, z1 - 0.06), trim)
			var n := int(w / 0.5)
			for i in n + 1:
				_cyl(0.025, 0.035, 0.82, Vector3(x0 + i * w / n, top + 0.42, z1 - 0.06), stone, Vector3.ZERO, 6)
		else:
			_box(Vector3(w, 0.02, 1.2), Vector3(c.x, top + 0.01, c.z), carpet)
			_box(Vector3(w, top - H - 0.05, 0.02), Vector3(c.x, (top + H) / 2, z1 + 0.06), carpet)   # down its front
	for nx in [0.0, 6.0]:   # the suits of armour in their niches over the gallery
		if PropModels.has("manor_armor"):
			_landmark("manor_armor", Vector3(nx, GALLERY_Y, -WALL - 0.2), Vector3(0, 2.3, 0), 0.0)

# ------------------------------------------------------------------ the bookcases
## The two revolving bookcases (A on the +Z wall, B on the +X wall), each in its opening with a dark passage behind, a
## carved frame that glows purple as it is about to turn, and a rug in front marking where you have to stand.
func _bookcases() -> void:
	var dark := _plain("manor_void", Color(0.04, 0.03, 0.06), 0.0, 1.0)
	var wood := _plain("manor_case", Color(0.38, 0.17, 0.22), 0.0, 0.8)
	var rug := _plain("manor_rug", Color(0.36, 0.14, 0.46), 0.0, 0.95)
	var rug_edge := _plain("manor_trim", Color(0.55, 0.45, 0.3), 0.3, 0.6)
	var depth := Stage.BOOK_DEPTH / 1000.0
	var hw := Stage.BOOK_HW / 1000.0
	for k in 2:
		# where it stands (its middle on the wall line), which way it faces into the hall, and its rug
		var at: Vector3 = Vector3(Stage.BOOK_A / 1000.0, H, -WALL) if k == 0 else Vector3(WALL, H, -Stage.BOOK_B / 1000.0)
		var into: Vector3 = Vector3(0, 0, 1) if k == 0 else Vector3(-1, 0, 0)
		var yaw := 0.0 if k == 0 else -PI / 2
		var along := Vector3(1, 0, 0) if k == 0 else Vector3(0, 0, 1)
		_box(Vector3(GAP, BOOK_H + 0.2, 1.4) if k == 0 else Vector3(1.4, BOOK_H + 0.2, GAP), at - into * 0.85 + Vector3(0, (BOOK_H + 0.2) / 2, 0), dark)
		var frame_mat := _glow(Color(0.7, 0.35, 1.0), 0.0, 1.0)
		frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		frame_mat.albedo_color = Color(0.32, 0.16, 0.36)
		frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		for sgn in [-1.0, 1.0]:   # the frame's jambs and lintel, a little proud of the wall
			_box((Vector3(0.18, BOOK_H + 0.35, 0.12) if k == 0 else Vector3(0.12, BOOK_H + 0.35, 0.18)), at + along * sgn * (GAP / 2 + 0.02) + into * 0.06 + Vector3(0, (BOOK_H + 0.35) / 2, 0), frame_mat)
		_box((Vector3(GAP + 0.4, 0.22, 0.14) if k == 0 else Vector3(0.14, 0.22, GAP + 0.4)), at + into * 0.06 + Vector3(0, BOOK_H + 0.3, 0), frame_mat)
		var pivot := Node3D.new()
		pivot.position = at
		pivot.rotation.y = yaw
		cur.add_child(pivot)
		var m: Node3D = null
		if PropModels.has("manor_bookcase"):
			m = PropModels.fit("manor_bookcase", Vector3(BOOK_W, BOOK_H, BOOK_D))
			pivot.add_child(m)
		else:
			_box(Vector3(BOOK_W, BOOK_H, BOOK_D), Vector3(0, BOOK_H / 2, 0), wood).reparent(pivot, false)
		# the rug in front (the swap zone: BOOK_HW either side of the middle, BOOK_DEPTH out)
		var rc := at + into * (depth / 2) + Vector3(0, 0.012, 0)
		var rs := Vector3(hw * 2, 0.02, depth) if k == 0 else Vector3(depth, 0.02, hw * 2)
		_flat(_box(rs, rc, rug_edge))
		_flat(_box(rs - Vector3(0.16, -0.004, 0.16), rc, rug))
		var rug_mat := _glow(Color(0.75, 0.4, 1.0), 2.0, 0.0)
		var rug_glow := _flat(_box(rs - Vector3(0.1, -0.01, 0.1), rc + Vector3(0, 0.006, 0), rug_mat))
		rug_glow.visible = false
		var light := OmniLight3D.new()
		light.light_color = Color(0.7, 0.4, 1.0)
		light.light_energy = 0.0
		light.omni_range = 4.0
		light.position = at + into * 1.0 + Vector3(0, 2.0, 0)
		add_child(light)
		var dust := CPUParticles3D.new()
		dust.amount = 60
		dust.lifetime = 1.1
		dust.one_shot = true
		dust.explosiveness = 0.9
		dust.emitting = false
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		dust.emission_box_extents = Vector3(hw, 0.6, depth / 2) if k == 0 else Vector3(depth / 2, 0.6, hw)
		dust.direction = Vector3(0, 1, 0)
		dust.spread = 70.0
		dust.initial_velocity_min = 0.8
		dust.initial_velocity_max = 2.2
		dust.gravity = Vector3(0, -0.6, 0)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.82, 0.75, 0.9, 0.65))
		ramp.set_color(1, Color(0.6, 0.55, 0.7, 0.0))
		dust.color_ramp = ramp
		dust.mesh = _puff_mesh(0.6)
		dust.position = at + into * (depth / 2) + Vector3(0, 0.7, 0)
		add_child(dust)
		books.append({"pivot": pivot, "yaw": yaw, "frame": frame_mat, "rug": rug_glow, "rug_mat": rug_mat, "dust": dust, "light": light})

# ------------------------------------------------------------------ the lever
## The gargoyle lever on the +X wall (the sim switch): the model mounted with its handle at chest height, a gold ring
## on the floor below it so it reads as something to hit, and a light in its mouth: green when it can be thrown, red
## while the trapdoors are busy. Thrown, the gargoyle's face tips down.
func _lever(e: Dictionary) -> void:
	var pos: Array = e["pos"]
	var at := FighterView.sim_to_world(pos[0], pos[1], pos[2])
	var wall_at := Vector3(WALL - 0.05, H + 0.75, at.z)
	lever_yaw = -PI / 2
	if PropModels.has("manor_lever"):
		lever_model = Node3D.new()
		lever_model.position = wall_at
		lever_model.rotation.y = lever_yaw
		cur.add_child(lever_model)
		lever_model.add_child(PropModels.fit("manor_lever", Vector3(0, 1.55, 0)))
	else:
		lever_model = Node3D.new()
		lever_model.position = wall_at
		cur.add_child(lever_model)
		_box(Vector3(0.2, 1.2, 1.0), Vector3(0, 0.6, 0), _plain("manor_stone", Color(0.3, 0.27, 0.38))).reparent(lever_model, false)
	lever_ring = _glow(Color(0.35, 1.0, 0.5), 1.6, 0.9)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	var r: float = int(e.get("r", 400)) / 1000.0
	tor.inner_radius = r - 0.06; tor.outer_radius = r + 0.04
	ring.mesh = tor
	ring.scale = Vector3(1, 0.15, 1)
	ring.material_override = lever_ring
	ring.position = Vector3(at.x, H + 0.02, at.z)
	cur.add_child(_flat(ring))
	lever_light = OmniLight3D.new()
	lever_light.light_color = Color(0.35, 1.0, 0.5)
	lever_light.light_energy = 1.5
	lever_light.omni_range = 3.0
	lever_light.position = wall_at + Vector3(-0.5, 0.8, 0)
	add_child(lever_light)

# ------------------------------------------------------------------ the chandeliers
## The two chandeliers (model, hung on a long chain from the dark), each with its candlelight; and their rings on the
## floor (a shadow disc and a glowing hoop) that show while one creaks and falls.
func _chandeliers() -> void:
	var chain := _plain("manor_chain", Color(0.12, 0.11, 0.14), 0.5, 0.5)
	for k in Stage.CHAND_SPOTS.size():
		var sp: Array = Stage.CHAND_SPOTS[k]
		var spot := FighterView.sim_to_world(sp[0], Stage.HALL_Y, sp[1])
		var root := Node3D.new()
		root.position = spot + Vector3(0, Stage.CHAND_HANG / 1000.0, 0)
		add_child(root)
		var geo: Array = []
		if PropModels.has("manor_chandelier"):
			var m := PropModels.fit("manor_chandelier", Vector3(2.9, 0, 2.9))
			root.add_child(m)
			PropModels.meshes(m, geo)
		else:
			var hoop := MeshInstance3D.new()
			var tor := TorusMesh.new()
			tor.inner_radius = 1.2; tor.outer_radius = 1.35
			hoop.mesh = tor
			hoop.material_override = chain
			hoop.position = Vector3(0, 0.6, 0)
			root.add_child(hoop)
			geo.append(hoop)
		var c := _cyl(0.05, 0.05, 14.0, Vector3(0, 2.2 + 7.0, 0), chain, Vector3.ZERO, 6, root)   # the chain, up out of sight
		geo.append(c)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.42)
		l.light_energy = 2.6
		l.omni_range = 9.0
		l.position = Vector3(0, 1.0, 0)
		root.add_child(l)
		# the ring on the floor
		var ring := Node3D.new()
		ring.position = spot + Vector3(0, 0.015, 0)
		add_child(ring)
		var shadow_mat := _glow(Color(0.02, 0.0, 0.05), 0.0, 0.0)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = Stage.CHAND_R / 1000.0; cm.bottom_radius = cm.top_radius; cm.height = 0.01; cm.radial_segments = 48
		disc.mesh = cm
		disc.material_override = shadow_mat
		ring.add_child(_flat(disc))
		var ring_mat := _glow(Color(1.0, 0.4, 0.12), 2.6, 0.0)
		var hoop2 := MeshInstance3D.new()
		var tr := TorusMesh.new()
		tr.inner_radius = Stage.CHAND_R / 1000.0 - 0.12; tr.outer_radius = Stage.CHAND_R / 1000.0 + 0.04
		tr.rings = 48
		hoop2.mesh = tr
		hoop2.scale = Vector3(1, 0.12, 1)
		hoop2.position = Vector3(0, 0.01, 0)
		hoop2.material_override = ring_mat
		ring.add_child(_flat(hoop2))
		ring.visible = false
		chands.append({"root": root, "light": l, "ring": ring, "ring_mat": ring_mat, "shadow_mat": shadow_mat, "spot": spot})
		# hanging high over the fight it can come between the camera and someone: fade it then (update_occlusion)
		pole_groups.append({"pos": spot, "mats": [], "fade": 1.0, "node": root, "geo": geo})

## The item hatches, up on the hall floor.
func _hall_hatches(list: Array) -> void:
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var dark := _plain("hatch", Color(0.13, 0.1, 0.08), 0.2, 0.75)
	for h in list:
		var p := FighterView.sim_to_world(h[0], Stage.HALL_Y, h[1])
		_box(Vector3(1.15, 0.03, 1.15), p + Vector3(0, 0.016, 0), dark)
		for k in 4:
			var along := k < 2
			var sgn := -1.0 if k % 2 == 0 else 1.0
			var off := Vector3(0, 0.03, sgn * 0.6) if along else Vector3(sgn * 0.6, 0.03, 0)
			_box(Vector3(1.28, 0.05, 0.09) if along else Vector3(0.09, 0.05, 1.28), p + off, brass)

## Outside: the hall stands high on its hill in the night (the painted sky's hills below it), and the huge full moon
## (manor_moon, cut from the sky painting) hangs over the broken wall. The fight camera looks ~44 deg down, so a moon
## in the sky would never be in shot: this one is a disc kept at a fixed spot on screen (MOON_AT), far beyond the walls
## (update_phase), so the walls still hide it wherever they stand in front of it.
const MOON_AT := Vector2(0.8, 0.66)   # where on screen (-1..1 each way, up positive): over the broken wall
const MOON_DIST := 45.0
const MOON_SIZE := 0.27              # the picture's height as a part of the screen's (the disc is ~70% of it)
var moon: MeshInstance3D

func _outside() -> void:
	var p := PAINTED + "manor_moon.png"
	if not ResourceLoader.exists(p): return
	moon = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	moon.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(p)
	m.albedo_color = Color(0.88, 0.88, 0.86)   # (its craters show: brighter, it bloomed into a white blot)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.disable_fog = true
	m.set_meta("painted", true)
	moon.material_override = m
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)

func _place_moon() -> void:
	if moon == null or not is_inside_tree(): return
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var b := cam.global_transform.basis
	var ty := tan(deg_to_rad(cam.fov) / 2.0)
	var vs := get_viewport().get_visible_rect().size
	var tx := ty * vs.x / maxf(vs.y, 1.0)
	var dir := (-b.z + b.x * MOON_AT.x * tx + b.y * MOON_AT.y * ty).normalized()
	moon.global_position = cam.global_position + dir * MOON_DIST
	var s := 2.0 * MOON_DIST * ty * MOON_SIZE
	moon.scale = Vector3(s, s, s)

# ------------------------------------------------------------------ every frame
func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	_update_chandeliers(s, delta)
	_update_trapdoors(s)
	_update_bookcases(s)
	_update_lever(s, delta)
	_place_moon()
	for c in candles:
		var l: OmniLight3D = c[0]
		l.light_energy = float(c[1]) * (0.85 + 0.15 * sin(phase_t * 9.0 + float(c[2])) * sin(phase_t * 5.3 + float(c[2]) * 0.7))

func _update_chandeliers(s: SimState, _delta: float) -> void:
	var st := Stage.chand_state(s)
	var which := Stage.chand_which(s)
	var t := s.stage_timer % Stage.CHAND_EVERY
	var hang := Stage.CHAND_HANG / 1000.0
	for k in chands.size():
		var c: Dictionary = chands[k]
		var root: Node3D = c["root"]
		var light: OmniLight3D = c["light"]
		var ring: Node3D = c["ring"]
		var y := hang
		var tilt := Vector3.ZERO
		var energy := 2.6
		var show_ring := false
		var sway := 0.02 * sin(phase_t * 0.9 + k * 2.0)   # a slow idle sway
		if k == which and st != 0:
			match st:
				1:   # creaking: swinging harder and harder, the candles guttering
					var u := float(t - Stage.CHAND_WARN_AT) / float(Stage.CHAND_DROP_AT - Stage.CHAND_WARN_AT)
					sway = (0.04 + 0.12 * u) * sin(phase_t * (7.0 + 9.0 * u))
					tilt = Vector3(0.06 * u * sin(phase_t * 23.0), 0, 0)
					energy = 2.6 * (0.45 + 0.55 * absf(sin(phase_t * 17.0 + sin(phase_t * 41.0))))
					show_ring = true
				2:   # falling
					var u := float(t - Stage.CHAND_DROP_AT) / float(Stage.CHAND_LAND_AT - Stage.CHAND_DROP_AT)
					y = hang * (1.0 - u * u)
					energy = 2.0
					show_ring = true
				3:   # lying on the floor, a little askew, the candles low
					y = 0.0
					tilt = Vector3(0.08, 0, -0.06)
					energy = 1.0
					sway = 0.0
				4:   # winched back up
					var u := float(t - Stage.CHAND_UP_AT) / float(Stage.CHAND_HOME_AT - Stage.CHAND_UP_AT)
					y = hang * u
					sway = 0.05 * sin(phase_t * 3.0)
					energy = 1.0 + 1.6 * u
		root.position = (c["spot"] as Vector3) + Vector3(0, y, 0)
		root.rotation = Vector3(sway, k * 0.4, sway * 0.6) + tilt
		light.light_energy = energy
		ring.visible = show_ring
		if show_ring:
			var pulse := 0.5 + 0.5 * sin(phase_t * (9.0 if st == 1 else 20.0))
			(c["ring_mat"] as StandardMaterial3D).albedo_color.a = 0.45 + 0.45 * pulse
			# the shadow darkens as it comes down
			var near := 1.0 - y / hang
			(c["shadow_mat"] as StandardMaterial3D).albedo_color.a = 0.35 + 0.45 * near

func _update_trapdoors(s: SimState) -> void:
	var ts := Stage.trap_state(s)
	var left := Stage.trap_left(s)
	var ang := 0.0
	if ts == 2:   # rattling in their frame
		ang = 0.05 * sin(phase_t * 38.0)
	elif ts == 1:
		var since: int = s.frame - Sim.obj_last(s, Stage.MANOR_DOORS)
		ang = PI / 2 * minf(1.0, float(since) / 12.0)        # they drop open fast
		if left < 16: ang = PI / 2 * float(left) / 16.0       # and swing back up as they shut
	for dd in doors:   # (the west door's free edge swings down turning -z, the east one's +z)
		(dd[0] as Node3D).rotation.z = float(dd[1]) * ang
	door_rim.albedo_color.a = 0.0 if ts == 0 else (0.5 + 0.5 * sin(phase_t * 16.0) if ts == 2 else 0.55)
	door_dust.emitting = ts == 2 or (ts == 1 and s.frame - Sim.obj_last(s, Stage.MANOR_DOORS) < 20)
	# the cellar springs: bounce up when they throw someone, squashed flat otherwise
	for sp in springs:
		var plate: Node3D = sp[0]
		var coil: Node3D = sp[1]
		var since: int = s.frame - Sim.obj_last(s, int(sp[2]))
		var up := 0.0
		if Sim.obj_last(s, int(sp[2])) >= 0 and since < 24:
			up = 0.55 * sin(PI * minf(float(since) / 12.0, 1.0)) if since < 12 else 0.55 * maxf(0.0, 1.0 - float(since - 12) / 12.0) * 0.4
		plate.position.y = up
		coil.scale = Vector3(1, 0.12 + up * 2.6, 1)

func _update_bookcases(s: SimState) -> void:
	var bs := Stage.book_state(s)
	var t := s.stage_timer % Stage.BOOK_EVERY
	var pulse := 0.5 + 0.5 * sin(phase_t * (8.0 if bs == 1 else 18.0))
	for b in books:
		var spin := 0.0
		if bs == 2:
			var u := float(t - Stage.BOOK_SPIN_AT) / float(Stage.BOOK_EVERY - Stage.BOOK_SPIN_AT)
			spin = TAU * (u * u * (3.0 - 2.0 * u))
		(b["pivot"] as Node3D).rotation.y = float(b["yaw"]) + spin
		var fm: StandardMaterial3D = b["frame"]
		fm.emission_energy_multiplier = 0.0 if bs == 0 else (0.8 + 2.2 * pulse)
		(b["rug"] as Node3D).visible = bs != 0
		(b["rug_mat"] as StandardMaterial3D).albedo_color.a = 0.25 + 0.35 * pulse
		(b["light"] as OmniLight3D).light_energy = 0.0 if bs == 0 else 1.2 + 1.8 * pulse
	var cyc := s.stage_timer / Stage.BOOK_EVERY + s.round_no * 10000
	if bs == 2 and t >= Stage.BOOK_SWAP_AT and _book_puffed != cyc:
		_book_puffed = cyc
		for b in books:
			var d: CPUParticles3D = b["dust"]
			d.restart()
			d.emitting = true

func _update_lever(s: SimState, delta: float) -> void:
	var busy := Stage.trap_state(s) != 0
	var cooling := Sim.obj_field(s, Stage.MANOR_LEVER, D.O_TIMER) > 0
	var c := Color(1.0, 0.3, 0.2) if busy else (Color(1.0, 0.75, 0.3) if cooling else Color(0.35, 1.0, 0.5))
	lever_light.light_color = c
	lever_ring.albedo_color = Color(c.r, c.g, c.b, 0.9)
	lever_ring.emission = c
	if lever_model != null:
		var want := 0.3 if busy else 0.0   # thrown: the face tips forward
		lever_model.rotation.x = lerpf(lever_model.rotation.x, want, 1.0 - exp(-delta * 14.0))
		lever_model.rotation.y = lever_yaw

## Camera shake: the chandelier crashing down, a little creak while it sways, the trapdoors banging open.
func shake(s: SimState) -> float:
	var st := Stage.chand_state(s)
	var t := s.stage_timer % Stage.CHAND_EVERY
	if st == 3 and t < Stage.CHAND_LAND_AT + 14: return 0.22 * (1.0 - float(t - Stage.CHAND_LAND_AT) / 14.0)
	if st == 1 and t > Stage.CHAND_DROP_AT - 40: return 0.015
	if Stage.trap_state(s) == 1 and s.frame - Sim.obj_last(s, Stage.MANOR_DOORS) < 8: return 0.06
	return 0.0
