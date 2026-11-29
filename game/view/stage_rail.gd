## Rail Runner: a fight on a speeding train at sunset. Everything that collides comes from the sim layout
## (Stage.LAYOUTS[PH_RAIL]); this file dresses it and animates it: the flatbed deck, the two boxcars (PropModels
## "rail_boxcar") with the plank walkway between their roofs (hidden while it is broken), the coal tender ("rail_tender")
## and the locomotive ("rail_loco") at the +X end with its smoke, the signal lever ("rail_lever") and its lamp, the two
## steam valves. The country streams past toward -X at SPEED (ground, sleepers, telegraph poles, trees, far hills);
## thrown onto the viaduct (Stage.on_viaduct) the ground drops away under a stone viaduct over a river valley. The low
## bridge's girder (Stage.lowbridge_state / girder_x_at) comes up the line during the whistle and sweeps over at the
## train's speed, the roofs glowing red meanwhile.
class_name StageRail
extends StageSkyhook

const SPEED := 22.0          # m/s: the girder's sweep in the sim (2 * GIRDER_FROM mm in 60 ticks) is the train's speed
const RANGE := 240.0         # scenery wraps round this stretch of line (m)
const GROUND_Y := -1.5       # the land beside the line
const RAIL_Y := -1.05        # top of the rails (where the tender's and the engine's wheels stand)
const LAMP_H := 3.4          # the deck lamps (the sim's poles), under the girder
const GIRDER_Y := 3.7        # the low bridge's underside (anyone standing on a roof is taller than this)
const TENDER_LEN := 6.0
const LOCO_LEN := 15.0

var scroll := 0.0            # metres of line gone by
var movers: Array = []       # [Node3D, base x, parallax factor]: wrap round RANGE
var repeats: Array = []      # [Node3D, spacing]: regular things (sleepers, fence) shifted by scroll mod spacing
var scrollers: Array = []    # [StandardMaterial3D, tile m]: textures that slide along the line
var wheels: Array = []       # [Node3D pivot, radius]
var land: Node3D
var viaduct: Node3D
var girder: Node3D
var girder_geo: Array = []  # its meshes (see-through while over the train)
var _girder_see := -1.0
var girder_seen := -1       # the bridge cycle whose girder we last saw sweeping (it rolls away behind afterwards)
var plank: Node3D
var lever_model: Node3D
var lever_yaw := 0.0
var lamp_mat: StandardMaterial3D
var lamp_light: OmniLight3D
var danger: Array = []       # [MeshInstance3D, StandardMaterial3D] over the plank's boards
var car_geo: Array = []      # the boxcars' meshes (a red overlay flashes on them while a low bridge is coming)
var car_flash: StandardMaterial3D
var _flashing := false
var valves: Array = []       # [CPUParticles3D, ring material, objs entry]
var smoke: CPUParticles3D
var _via := 0.0              # 0 on the main line .. 1 on the viaduct (eased)

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_RAIL]
	var half: float = lay["half"] / 1000.0
	_rail_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_flatbed(half)
	_deck_lamps(lay["poles"])
	_cars(lay["plats"])
	_hatches(lay.get("hatches", []))
	_lever(lay["objs"][Stage.RAIL_LEVER])
	_valves(lay["objs"])
	_engine(half)
	land = Node3D.new(); add_child(land); cur = land
	_land(half)
	viaduct = Node3D.new(); add_child(viaduct); cur = viaduct
	_viaduct(half)
	viaduct.visible = false
	girder = Node3D.new(); add_child(girder); cur = girder
	_girder(half)
	girder.visible = false
	cur = self

func _rail_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()   # (CartoonLook puts the painted sunset in its place)
	ps.sky_top_color = Color(0.3, 0.45, 0.85)
	ps.sky_horizon_color = Color(1.0, 0.75, 0.5)
	ps.ground_horizon_color = Color(0.6, 0.6, 0.4)
	ps.ground_bottom_color = Color(0.3, 0.4, 0.25)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 0.95
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.glow_hdr_threshold = 1.4
	e.ssao_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(1.0, 0.82, 0.62)
	e.fog_density = 0.0025
	e.fog_aerial_perspective = 0.5
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 120, 0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.shadow_blur = 1.3
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-40, -40, 0)
	fill.light_color = Color(0.7, 0.75, 1.0)
	fill.light_energy = 0.45
	add_child(fill)

## A texture of noise in two colours (grass, ballast, river): seamless, so it tiles and can slide along the line.
func _noise_mat(key: String, a: Color, b: Color, freq: float, tile: float, rough := 0.95) -> StandardMaterial3D:
	if mats.has(key): return mats[key]
	var n := FastNoiseLite.new()
	n.seed = key.hash() & 0xffff
	n.frequency = freq
	n.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256; tex.height = 256
	tex.seamless = true
	tex.noise = n
	var g := Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	tex.color_ramp = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = rough
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false   # (object space: the slide moves with uv1_offset)
	m.uv1_scale = Vector3.ONE / tile
	m.set_meta("painted", true)     # (CartoonLook leaves its colours alone)
	mats[key] = m
	scrollers.append([m, tile])
	return m

# ------------------------------------------------------------------ the train
## The flatbed: a plank deck the size of the arena on an iron frame with a deep red skirt, bogies underneath; a notch
## at the +X end where the tender stands (on the rails, lower than the deck); stanchions and a rail along both sides.
func _flatbed(half: float) -> void:
	var deck_m := _plain("rail_deck", Color(0.72, 0.5, 0.32), 0.0, 0.85)
	var iron := _plain("rail_iron", Color(0.17, 0.17, 0.19), 0.5, 0.5)
	var red := _plain("rail_red", Color(0.62, 0.16, 0.12), 0.1, 0.6)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var e := half + 0.3          # the deck's edge (a little beyond the fighting area)
	var tx: float = 5.75          # where the tender's notch starts
	var tz := 2.05                # its half width
	_box(Vector3(e + tx, 0.45, e * 2), Vector3((tx - e) / 2, -0.225, 0), deck_m)
	for sgn in [-1.0, 1.0]:      # the two wings beside the notch
		_box(Vector3(e - tx, 0.45, e - tz), Vector3((tx + e) / 2, -0.225, sgn * (tz + e) / 2), deck_m)
	# the frame: side sills (red skirt over a dark beam) and end beams
	for sgn in [-1.0, 1.0]:
		_box(Vector3(e * 2 + 0.2, 0.55, 0.16), Vector3(0, -0.5, sgn * (e + 0.08)), red)
		_box(Vector3(e * 2 + 0.2, 0.14, 0.24), Vector3(0, -0.22, sgn * (e + 0.1)), iron)
	_box(Vector3(0.24, 0.6, e * 2 + 0.3), Vector3(-e - 0.1, -0.45, 0), iron)
	for sgn in [-1.0, 1.0]:
		_box(Vector3(0.24, 0.6, e - tz), Vector3(e + 0.1, -0.45, sgn * (tz + e) / 2), iron)
		_box(Vector3(0.12, 0.45, e - tz), Vector3(tx, -0.225, sgn * (tz + e) / 2), iron)   # the notch's walls
		_box(Vector3(e - tx, 0.45, 0.12), Vector3((tx + e) / 2, -0.225, sgn * tz), iron)
	# buffers and a coupling at the rear end
	for z in [-1.2, 1.2]:
		_cyl(0.18, 0.18, 0.5, Vector3(-e - 0.45, -0.4, z), iron, Vector3(0, 0, PI / 2), 12)
		_cyl(0.3, 0.3, 0.06, Vector3(-e - 0.72, -0.4, z), brass, Vector3(0, 0, PI / 2), 16)
	# stanchions with a low rail along both long sides (low: the fight shows over them)
	for sgn in [-1.0, 1.0]:
		var z: float = sgn * (e - 0.1)
		_box(Vector3(e * 2, 0.07, 0.07), Vector3(0, 0.55, z), iron)
		for k in 15:
			var x := lerpf(-e + 0.3, e - 0.3, k / 14.0)
			_box(Vector3(0.1, 0.55, 0.1), Vector3(x, 0.27, z), iron)
	# bogies under the deck (the single track runs down the middle); their wheels turn
	for bx in [-e + 2.2, -1.6, 3.4]:
		_bogie(Vector3(bx, 0, 0), iron, red)
	# a painted line marking the fighting area's edge would fight the planks: brass corner plates only
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.5, 0.03, 0.5), Vector3(sx * (half - 0.25), 0.012, sz * (half - 0.25)), brass)

func _bogie(at: Vector3, iron: Material, red: Material) -> void:
	_box(Vector3(2.6, 0.3, 2.0), at + Vector3(0, -0.6, 0), iron)
	_box(Vector3(2.9, 0.18, 0.2), at + Vector3(0, -0.62, 1.0), red)
	_box(Vector3(2.9, 0.18, 0.2), at + Vector3(0, -0.62, -1.0), red)
	for dx in [-0.85, 0.85]:
		for z in [-0.82, 0.82]:
			_wheel(at + Vector3(dx, RAIL_Y + 0.42, z), 0.42, iron, red)

func _wheel(at: Vector3, r: float, iron: Material, hub: Material) -> void:
	var piv := Node3D.new()
	piv.position = at
	cur.add_child(piv)
	_cyl(r, r, 0.14, Vector3.ZERO, iron, Vector3(PI / 2, 0, 0), 18, piv)
	_cyl(r * 0.35, r * 0.35, 0.18, Vector3.ZERO, hub, Vector3(PI / 2, 0, 0), 10, piv)
	_box(Vector3(r * 1.7, 0.08, 0.16), Vector3.ZERO, hub).reparent(piv, false)   # a spoke bar, so the turning shows
	wheels.append([piv, r])

## The deck lamps (the sim's poles): green-painted iron stanchions with brass bands and a lantern on top, short, so the
## girder clears them (the lamp-post model squashed to this height read as a stack of coins).
func _deck_lamps(list: Array) -> void:
	for pole in list:
		var grp := Node3D.new()
		cur.add_child(grp)
		var base := FighterView.sim_to_world(pole[0], 0, pole[1])
		var r := Sim.POLE_R / 1000.0
		var green: StandardMaterial3D = _plain("rail_green", Color(0.15, 0.4, 0.25), 0.2, 0.55).duplicate()
		var brass: StandardMaterial3D = _pbr("brass", "brass", 1.2, 0.85).duplicate()
		var glass: StandardMaterial3D = _plain("lantern", Color(1.0, 0.8, 0.45), 0.0, 0.2, Color(1.0, 0.62, 0.25), 3.2).duplicate()
		_cyl(r * 1.25, r * 1.45, 0.35, base + Vector3(0, 0.175, 0), brass, Vector3.ZERO, 20, grp)            # foot
		_cyl(r * 0.8, r * 0.95, LAMP_H - 0.9, base + Vector3(0, (LAMP_H - 0.9) / 2 + 0.3, 0), green, Vector3.ZERO, 20, grp)
		for k in 2: _cyl(r, r, 0.1, base + Vector3(0, 1.0 + k * 1.1, 0), brass, Vector3.ZERO, 20, grp)
		_cyl(r * 0.7, r * 0.9, 0.16, base + Vector3(0, LAMP_H - 0.55, 0), brass, Vector3.ZERO, 16, grp)
		_cyl(r * 0.55, r * 0.55, 0.36, base + Vector3(0, LAMP_H - 0.29, 0), glass, Vector3.ZERO, 8, grp)
		_cyl(0.0, r * 0.85, 0.22, base + Vector3(0, LAMP_H, 0), brass, Vector3.ZERO, 8, grp)
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.7, 0.4)
		glow.light_energy = 1.4
		glow.omni_range = 6.0
		glow.position = base + Vector3(0, LAMP_H - 0.3, 0)
		grp.add_child(glow)
		pole_groups.append({"pos": base, "mats": [green, brass, glass], "fade": 1.0, "node": grp})

## The boxcars (on the flatbed, their roofs the sim tops), the plank walkway between them, and the tender in its notch.
func _cars(plats: Array) -> void:
	var wood := _plain("rail_plank", Color(0.62, 0.42, 0.26), 0.0, 0.85)
	var rope := _plain("rope", Color(0.62, 0.5, 0.33), 0.0, 0.95)
	var red := _plain("rail_red", Color(0.62, 0.16, 0.12), 0.1, 0.6)
	var iron := _plain("rail_iron", Color(0.17, 0.17, 0.19), 0.5, 0.5)
	for k in plats.size():
		var p: Array = plats[k]
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		if k == 3:   # the tender: in the notch, on the rails; the in-arena block is its back end
			var tc := Vector3(x0 + TENDER_LEN / 2, RAIL_Y, c.z)
			if PropModels.has("rail_tender"):
				_landmark("rail_tender", tc, Vector3(TENDER_LEN, top - RAIL_Y + 0.1, d))
			else:
				_box(Vector3(TENDER_LEN, top - RAIL_Y, d), tc + Vector3(0, (top - RAIL_Y) / 2, 0), _plain("rail_green", Color(0.15, 0.4, 0.25)))
		elif p[5] == 1:   # a boxcar (they flash red all over while a low bridge is coming: GeometryInstance3D.material_overlay)
			if PropModels.has("rail_boxcar"):
				PropModels.meshes(_landmark("rail_boxcar", c, Vector3(w, top, d)), car_geo)
			else:
				car_geo.append(_box(Vector3(w, top, d), c + Vector3(0, top / 2, 0), red))
				_box(Vector3(w + 0.1, 0.12, d + 0.1), c + Vector3(0, top - 0.06, 0), iron)
		else:   # the plank walkway: boards across, a rope rail each side; hidden while broken
			plank = Node3D.new()
			cur.add_child(plank)
			var n := maxi(3, roundi(w / 0.45))
			for i in n:
				var bx := x0 + (i + 0.5) * w / n
				var b := _box(Vector3(w / n - 0.04, 0.1, d + 0.1), Vector3(bx, top - 0.05, c.z), wood, Vector3(0, 0, 0.02 * ((i % 3) - 1)))
				b.reparent(plank, false)
			for ez in [z0, z1]:
				_box(Vector3(w, 0.16, 0.12), Vector3(c.x, top - 0.14, ez), wood).reparent(plank, false)
				_box(Vector3(w + 0.3, 0.05, 0.05), Vector3(c.x, top + 0.75, ez), rope).reparent(plank, false)
				for px in [x0 + 0.15, c.x, x1 - 0.15]:
					_box(Vector3(0.08, 0.8, 0.08), Vector3(px, top + 0.35, ez), wood).reparent(plank, false)
		if top >= Stage.LOWB_Y / 1000.0 and p[5] == 0:   # the plank: a red glow on its boards while a low bridge is coming
			var g := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(w - 0.1, d - 0.1)
			g.mesh = pm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(1.0, 0.15, 0.1, 0.0)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.2, 0.1)
			m.emission_energy_multiplier = 1.6
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.set_meta("painted", true)   # (CartoonLook leaves it as it is)
			g.material_override = m
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.position = Vector3(c.x, top + 0.04 if p[5] == 0 else top + 0.06, c.z)
			g.visible = false
			cur.add_child(g)
			danger.append([g, m])

## The engine beyond the +X edge (on the rails, coupled to the tender), its smoke streaming back. (Nothing trails the
## flatbed: a car behind the -X end came between the camera and the fight.)
func _engine(half: float) -> void:
	var lx := 5.75 + TENDER_LEN + 0.4 + LOCO_LEN / 2
	if PropModels.has("rail_loco"):
		_landmark("rail_loco", Vector3(lx, RAIL_Y, 0), Vector3(LOCO_LEN, 7.6, 4.4))
	else:
		_box(Vector3(LOCO_LEN, 4.0, 3.6), Vector3(lx, RAIL_Y + 2.0, 0), _plain("rail_green", Color(0.15, 0.4, 0.25)))
	smoke = CPUParticles3D.new()
	smoke.amount = 70
	smoke.lifetime = 3.2
	smoke.preprocess = 3.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.5
	smoke.direction = Vector3(0, 1, 0)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 4.0
	smoke.initial_velocity_max = 6.0
	smoke.gravity = Vector3(-11.0, 0.6, -3.5)   # blown back along the train and off to the far side
	smoke.damping_min = 1.0
	smoke.damping_max = 2.0
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 2.6))
	smoke.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.93, 0.9, 0.75))
	ramp.set_color(1, Color(0.7, 0.68, 0.7, 0.0))
	smoke.color_ramp = ramp
	smoke.mesh = _puff_mesh(1.4)
	smoke.position = Vector3(lx + LOCO_LEN * 0.24, RAIL_Y + 7.4, 0)
	add_child(smoke)

## A soft round billboard puff (smoke, steam).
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

## The signal lever (the model; turned round when it's thrown, so its handle leans the other way) and a two-lamp signal
## beside it: green on the main line, red with the track switched to the viaduct.
func _lever(e: Dictionary) -> void:
	var pos: Array = e["pos"]
	var at := FighterView.sim_to_world(pos[0], pos[1], pos[2])
	var iron := _plain("rail_iron", Color(0.17, 0.17, 0.19), 0.5, 0.5)
	lever_yaw = _camera_yaw()
	if PropModels.has("rail_lever"):
		lever_model = _landmark("rail_lever", at, Vector3(0, 1.5, 0), lever_yaw)
	else:
		lever_model = Node3D.new()
		lever_model.position = at
		cur.add_child(lever_model)
		_box(Vector3(0.6, 0.3, 0.6), Vector3(0, 0.15, 0), iron).reparent(lever_model, false)
		_box(Vector3(0.1, 1.3, 0.1), Vector3(0, 0.8, 0), _plain("rail_red", Color(0.62, 0.16, 0.12)), Vector3(0, 0, 0.35)).reparent(lever_model, false)
	# a hazard-striped plate round its foot, so it reads as something to hit
	_cyl(0.55, 0.55, 0.03, at + Vector3(0, 0.015, 0), _plain("rail_hazard", Color(0.95, 0.75, 0.15), 0.0, 0.6), Vector3.ZERO, 24)
	var post := at + Vector3(0.75, 0, 0.35)
	_cyl(0.06, 0.08, 2.1, post + Vector3(0, 1.05, 0), iron, Vector3.ZERO, 10)
	_box(Vector3(0.34, 0.5, 0.22), post + Vector3(0, 2.25, 0), iron)
	lamp_mat = StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(0.2, 1.0, 0.35)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(0.2, 1.0, 0.35)
	lamp_mat.emission_energy_multiplier = 3.0
	lamp_mat.set_meta("painted", true)
	var lamp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12; sm.height = 0.24
	lamp.mesh = sm
	lamp.material_override = lamp_mat
	lamp.position = post + Vector3(0, 2.25, 0.12)
	cur.add_child(lamp)
	lamp_light = OmniLight3D.new()
	lamp_light.light_color = Color(0.2, 1.0, 0.35)
	lamp_light.light_energy = 1.2
	lamp_light.omni_range = 3.0
	lamp_light.position = post + Vector3(0, 2.25, 0.4)
	cur.add_child(lamp_light)

## The steam valves (the PH_RAIL pads): a brass grate in a yellow ring, a valve wheel at its edge, steam when it vents.
func _valves(objs: Array) -> void:
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var iron := _plain("rail_iron", Color(0.17, 0.17, 0.19), 0.5, 0.5)
	var red := _plain("rail_red", Color(0.62, 0.16, 0.12), 0.1, 0.6)
	for e in objs:
		if int(e["kind"]) != D.OBJ_PAD: continue
		var box: Array = e["box"]
		var c := FighterView.sim_to_world((box[0] + box[1]) / 2, 0, (box[2] + box[3]) / 2)
		var r: float = minf(box[1] - box[0], box[3] - box[2]) / 2000.0
		var ring := StandardMaterial3D.new()
		ring.albedo_color = Color(0.95, 0.75, 0.15)
		ring.emission_enabled = true
		ring.emission = Color(1.0, 0.6, 0.1)
		ring.emission_energy_multiplier = 0.0
		ring.set_meta("painted", true)
		_cyl(r, r, 0.03, c + Vector3(0, 0.016, 0), ring, Vector3.ZERO, 32)
		_cyl(r - 0.12, r - 0.12, 0.04, c + Vector3(0, 0.02, 0), iron, Vector3.ZERO, 32)
		for k in 5:   # grate bars
			_box(Vector3(0.06, 0.03, (r - 0.15) * 2 * sqrt(1.0 - pow((k - 2) / 2.6, 2))), c + Vector3((k - 2) * (r - 0.15) / 2.6, 0.045, 0), brass)
		var vp := c + Vector3(r + 0.25, 0, 0)
		_cyl(0.1, 0.1, 0.5, vp + Vector3(0, 0.25, 0), brass, Vector3.ZERO, 10)
		var wheel := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.16; tor.outer_radius = 0.22
		wheel.mesh = tor
		wheel.material_override = red
		wheel.position = vp + Vector3(0, 0.55, 0)
		cur.add_child(wheel)
		var st := CPUParticles3D.new()
		st.amount = 70
		st.lifetime = 0.9
		st.emitting = false
		st.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		st.emission_sphere_radius = r * 0.6
		st.direction = Vector3(0, 1, 0)
		st.spread = 10.0
		st.initial_velocity_min = 7.0
		st.initial_velocity_max = 10.0
		st.gravity = Vector3(-2.0, -2.0, 0)
		st.damping_min = 3.0
		st.damping_max = 5.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0.5))
		ramp.set_color(1, Color(0.9, 0.92, 0.95, 0.0))
		st.color_ramp = ramp
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(1, 1.6))
		st.scale_amount_curve = curve
		st.mesh = _puff_mesh(0.75)
		st.position = c + Vector3(0, 0.1, 0)
		cur.add_child(st)
		valves.append([st, ring, e])

# ------------------------------------------------------------------ the country going by
func _land(half: float) -> void:
	var grass := _noise_mat("rail_grass", Color(0.33, 0.55, 0.2), Color(0.5, 0.68, 0.26), 0.02, 14.0)
	var ballast := _noise_mat("rail_ballast", Color(0.42, 0.38, 0.33), Color(0.6, 0.56, 0.5), 0.18, 3.0)
	_box(Vector3(RANGE * 2.5, 0.2, RANGE * 2.0), Vector3(0, GROUND_Y - 0.1, -RANGE * 0.6), grass)
	_box(Vector3(RANGE * 2.5, 0.35, 6.0), Vector3(0, GROUND_Y + 0.1, 0), ballast)
	_track(RAIL_Y)
	# the line-side: telegraph poles on the far side, a fence on the near side, trees, far hills
	var wood := _plain("rail_pole", Color(0.42, 0.3, 0.2), 0.0, 0.9)
	var wire := _plain("rail_wire", Color(0.1, 0.1, 0.1), 0.0, 0.6)
	var white := _plain("rail_insulator", Color(0.9, 0.9, 0.85), 0.0, 0.4)
	for k in 10:
		var n := Node3D.new()
		cur.add_child(n)
		var bx := k * RANGE / 10.0
		var z := -half - 7.0
		_cyl(0.13, 0.17, 8.5, Vector3(0, GROUND_Y + 4.25, z), wood, Vector3.ZERO, 8).reparent(n, false)
		_box(Vector3(0.12, 0.12, 2.0), Vector3(0, GROUND_Y + 7.9, z), wood).reparent(n, false)
		for iz in [-0.8, -0.3, 0.3, 0.8]:
			_cyl(0.05, 0.06, 0.2, Vector3(0, GROUND_Y + 8.05, z + iz), white, Vector3.ZERO, 6).reparent(n, false)
		movers.append([n, bx, 1.0])
	for iz in [-0.8, -0.3, 0.3, 0.8]:   # the wires (they look the same wherever the poles are)
		_box(Vector3(RANGE * 2, 0.025, 0.025), Vector3(0, GROUND_Y + 8.12, -half - 7.0 + iz), wire)
	var fence := Node3D.new()
	cur.add_child(fence)
	for k in 70:
		var x := -105.0 + k * 3.0
		_box(Vector3(0.12, 1.0, 0.12), Vector3(x, GROUND_Y + 0.5, half + 4.5), wood).reparent(fence, false)
	for y in [0.45, 0.85]:
		_box(Vector3(210, 0.08, 0.06), Vector3(0, GROUND_Y + y, half + 4.5), wood).reparent(fence, false)
	repeats.append([fence, 3.0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 8181
	var leaf := _plain("rail_leaf", Color(0.24, 0.5, 0.2), 0.0, 0.9)
	var leaf2 := _plain("rail_leaf2", Color(0.38, 0.58, 0.18), 0.0, 0.9)
	var pine := _plain("rail_pine", Color(0.12, 0.36, 0.22), 0.0, 0.9)
	var trunk := _plain("rail_trunk", Color(0.38, 0.25, 0.17), 0.0, 0.9)
	for k in 46:
		var n := Node3D.new()
		cur.add_child(n)
		var far := k % 5 != 0
		var z := -rng.randf_range(half + 11, half + 70) if far else rng.randf_range(half + 9, half + 16)
		var hgt := rng.randf_range(4.0, 9.0) if far else rng.randf_range(2.0, 3.2)
		if far and k % 3 == 0:   # a pine
			_cyl(hgt * 0.05, hgt * 0.065, hgt * 0.25, Vector3(0, GROUND_Y + hgt * 0.125, z), trunk, Vector3.ZERO, 6).reparent(n, false)
			for t in 3:
				var y0 := hgt * (0.15 + 0.25 * t)
				var th := hgt * (0.45 - 0.05 * t)
				_cyl(0.0, hgt * (0.34 - 0.08 * t), th, Vector3(0, GROUND_Y + y0 + th / 2, z), pine, Vector3.ZERO, 8).reparent(n, false)
		else:   # a round tree (or a bush near the line)
			if far: _cyl(hgt * 0.05, hgt * 0.07, hgt * 0.45, Vector3(0, GROUND_Y + hgt * 0.22, z), trunk, Vector3.ZERO, 6).reparent(n, false)
			var crown := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = hgt * 0.32; sp.height = hgt * 0.6; sp.radial_segments = 10; sp.rings = 6
			crown.mesh = sp
			crown.material_override = leaf if k % 2 == 0 else leaf2
			crown.position = Vector3(0, GROUND_Y + (hgt * 0.62 if far else hgt * 0.3), z)
			n.add_child(crown)
		movers.append([n, rng.randf() * RANGE, 1.0])
	var hill := _plain("rail_hill", Color(0.36, 0.5, 0.36), 0.0, 1.0)
	var hill2 := _plain("rail_hill2", Color(0.45, 0.48, 0.55), 0.0, 1.0)
	for k in 12:   # far hills: slide by slowly (parallax)
		var n := Node3D.new()
		cur.add_child(n)
		var r := rng.randf_range(18, 40)
		var h := rng.randf_range(10, 26)
		var hm := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = r; sp.height = h * 2; sp.radial_segments = 16; sp.rings = 8; sp.is_hemisphere = true
		hm.mesh = sp
		hm.material_override = hill if k % 3 != 0 else hill2
		hm.position = Vector3(0, GROUND_Y, -rng.randf_range(110, 170))
		n.add_child(hm)
		movers.append([n, k * RANGE / 12.0 + rng.randf_range(-6, 6), 0.18])

## Sleepers and two rails down the middle of the line (the sleepers slide; the rails look the same anywhere).
func _track(y: float) -> void:
	var steel := _plain("rail_steel", Color(0.55, 0.55, 0.58), 0.7, 0.35)
	var wood := _plain("rail_sleeper", Color(0.32, 0.24, 0.18), 0.0, 0.9)
	for z in [-0.72, 0.72]:
		_box(Vector3(RANGE * 2, 0.14, 0.1), Vector3(0, y - 0.07, z), steel)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.28, 0.16, 2.6)
	mm.mesh = bm
	var n := 300
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(-180.0 + i * 1.2, y - 0.22, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = wood
	cur.add_child(mi)
	repeats.append([mi, 1.2])

## The viaduct line: a stone viaduct (parapets, piers going down to a river far below) and the valley's sides.
func _viaduct(half: float) -> void:
	var stone := _noise_mat("rail_viastone", Color(0.42, 0.36, 0.3), Color(0.6, 0.52, 0.42), 0.25, 4.0)
	var water := _noise_mat("rail_river", Color(0.2, 0.45, 0.62), Color(0.42, 0.68, 0.8), 0.05, 20.0, 0.2)
	var cliff := _noise_mat("rail_cliff", Color(0.4, 0.42, 0.3), Color(0.55, 0.52, 0.38), 0.08, 18.0)
	_box(Vector3(RANGE * 2.5, 0.6, 7.0), Vector3(0, GROUND_Y, 0), stone)   # the viaduct's top
	_track(RAIL_Y)
	for sgn in [-1.0, 1.0]:   # low parapets just outside the train
		_box(Vector3(RANGE * 2, 0.9, 0.5), Vector3(0, GROUND_Y + 0.3, sgn * (half + 1.6)), stone)
		_box(Vector3(RANGE * 2, 0.6, 3.0), Vector3(0, GROUND_Y - 0.2, sgn * (half + 0.3)), stone)
	var piers := Node3D.new()
	cur.add_child(piers)
	for k in 14:   # piers and arches, every 18 m
		var x := -126.0 + k * 18.0
		_box(Vector3(3.5, 44.0, 10.0), Vector3(x, GROUND_Y - 22.5, 0), stone).reparent(piers, false)
		for sgn in [-1.0, 1.0]:
			_box(Vector3(18.0, 3.0, 0.8), Vector3(x + 9.0, GROUND_Y - 1.8, sgn * (half + 1.2)), stone).reparent(piers, false)
	repeats.append([piers, 18.0])
	_box(Vector3(RANGE * 3, 0.2, RANGE * 1.2), Vector3(0, GROUND_Y - 45.0, -RANGE * 0.3), water)
	for k in 8:   # the valley's sides, far off
		var n := Node3D.new()
		cur.add_child(n)
		var hm := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 40.0; sp.height = 70.0; sp.radial_segments = 14; sp.rings = 8; sp.is_hemisphere = true
		hm.mesh = sp
		hm.material_override = cliff
		hm.position = Vector3(0, GROUND_Y - 45.0, -150.0 if k % 2 == 0 else 110.0)
		n.add_child(hm)
		movers.append([n, k * RANGE / 8.0, 0.25])

## The low bridge: a riveted girder across the line, its underside at GIRDER_Y, painted in warning stripes, on stone
## abutments either side of the train; a road on top.
func _girder(half: float) -> void:
	var red := _plain("rail_stripe_red", Color(0.85, 0.15, 0.1), 0.2, 0.5)
	var white := _plain("rail_stripe_white", Color(0.95, 0.93, 0.88), 0.2, 0.5)
	var steel := _plain("rail_girder", Color(0.3, 0.32, 0.36), 0.6, 0.45)
	var stone := _plain("rail_abutment", Color(0.62, 0.57, 0.5), 0.0, 0.95)
	var thick := Stage.GIRDER_HW * 2 / 1000.0
	var span := (half + 5.0) * 2
	var n := 14
	for i in n:   # the warning stripes along its underside beam
		var z := -span / 2 + (i + 0.5) * span / n
		_box(Vector3(thick, 0.8, span / n), Vector3(0, GIRDER_Y + 0.4, z), red if i % 2 == 0 else white)
	_box(Vector3(thick + 0.2, 0.2, span), Vector3(0, GIRDER_Y + 0.9, 0), steel)
	_box(Vector3(thick * 0.6, 0.18, span), Vector3(0, GIRDER_Y + 1.75, 0), steel)
	for i in 9:   # a low truss over it: posts and diagonals (slim: it passes between the camera and the fight)
		var z := -span / 2 + i * span / 8
		_box(Vector3(0.22, 0.85, 0.22), Vector3(0, GIRDER_Y + 1.35, z), steel)
		if i < 8:
			var dg := _box(Vector3(0.16, 0.16, sqrt(pow(span / 8, 2) + 0.72)), Vector3(0, GIRDER_Y + 1.35, z + span / 16), steel)
			dg.rotation.x = atan2(0.85, span / 8) * (1.0 if i % 2 == 0 else -1.0)
	for sgn in [-1.0, 1.0]:   # its stone abutments, either side of the train
		_box(Vector3(2.4, GIRDER_Y + 1.9 - GROUND_Y, 2.2), Vector3(0, (GIRDER_Y + 1.9 + GROUND_Y) / 2, sgn * (span / 2 + 1.1)), stone)
	PropModels.meshes(girder, girder_geo)

# ------------------------------------------------------------------ every frame
func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	scroll += SPEED * delta
	# main line / viaduct: the ground drops away below a stone viaduct, and comes back
	var via := Stage.on_viaduct(s)
	_via = move_toward(_via, 1.0 if via else 0.0, delta * 1.1)
	var k := _via * _via * (3.0 - 2.0 * _via)
	land.visible = k < 0.999
	land.position.y = -28.0 * k
	viaduct.visible = k > 0.001
	viaduct.position.y = -28.0 * (1.0 - k)
	for m in movers:
		var n: Node3D = m[0]
		if not n.is_visible_in_tree(): continue
		n.position.x = wrapf(float(m[1]) - scroll * float(m[2]), -RANGE / 2, RANGE / 2)
	for r in repeats:
		(r[0] as Node3D).position.x = -fposmod(scroll, float(r[1]))
	for sc in scrollers:
		(sc[0] as StandardMaterial3D).uv1_offset.x = fposmod(scroll / float(sc[1]), 1.0)
	for w in wheels:
		(w[0] as Node3D).rotation.z = -fposmod(scroll / float(w[1]), TAU)
	# the lever: turned round while the track is switched; its lamp green (main line) or red (viaduct)
	if lever_model != null:
		var want := _camera_yaw() + (PI if via else 0.0)
		lever_model.rotation.y = lerp_angle(lever_model.rotation.y, want, 1.0 - exp(-delta * 14.0))
	var lc := Color(1.0, 0.25, 0.15) if via else Color(0.2, 1.0, 0.35)
	if via and Stage.viaduct_left(s) < 180 and fmod(phase_t, 0.4) < 0.2: lc = Color(0.3, 0.1, 0.05)   # (about to spring back)
	lamp_mat.albedo_color = lc
	lamp_mat.emission = lc
	lamp_light.light_color = lc
	if plank != null: plank.visible = not Stage.plat_broken(s, 2)
	# the steam valves: a hiss of steam before they vent, then the jet
	for v in valves:
		var st: CPUParticles3D = v[0]
		var e: Dictionary = v[2]
		var cyc := int(e.get("cycle", 360))
		var t := (s.stage_timer + int(e.get("offset", 0))) % cyc
		var on := Sim.pad_active(s, e)
		var warn := s.hazards == 1 and not on and t >= int(e.get("from", 0)) - 60 and t < int(e.get("from", 0))
		st.emitting = on or warn
		st.initial_velocity_min = 7.0 if on else 1.0
		st.initial_velocity_max = 10.0 if on else 2.0
		(v[1] as StandardMaterial3D).emission_energy_multiplier = 2.5 if on else (1.2 + 1.2 * sin(phase_t * 18.0) if warn else 0.0)
	_update_girder(s)

func _update_girder(s: SimState) -> void:
	var lb := Stage.lowbridge_state(s)
	var t := s.stage_timer % Stage.LOWB_EVERY
	var cyc := s.stage_timer / Stage.LOWB_EVERY
	var x := INF
	if lb > 0:
		if lb == 2: girder_seen = cyc
		x = Stage.GIRDER_FROM / 1000.0 - SPEED * (t - Stage.LOWB_SWEEP_AT) / 60.0   # coming up the line at the train's speed
	elif girder_seen == cyc - 1 and t < 300:
		x = Stage.GIRDER_FROM / 1000.0 - SPEED * (t + Stage.LOWB_EVERY - Stage.LOWB_SWEEP_AT) / 60.0   # rolling away behind
	girder.visible = x != INF and not Stage.on_viaduct(s)
	if girder.visible:
		girder.position.x = x
		# see-through while it is over the train (it passes right between the camera and the fight)
		var see := clampf(1.0 - (absf(x) - 6.0) / 8.0, 0.0, 1.0) * 0.45
		if not is_equal_approx(see, _girder_see):
			_girder_see = see
			for mi in girder_geo: (mi as GeometryInstance3D).transparency = see
	var glow := lb > 0
	var pulse := 0.5 + 0.5 * sin(phase_t * (10.0 if lb == 1 else 22.0))
	for d in danger:
		var g: MeshInstance3D = d[0]
		g.visible = glow and not Stage.plat_broken(s, 2)
		if glow: (d[1] as StandardMaterial3D).albedo_color.a = 0.22 + 0.25 * pulse
	if car_flash == null:
		car_flash = StandardMaterial3D.new()
		car_flash.albedo_color = Color(1.0, 0.25, 0.1, 0.0)
		car_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		car_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		car_flash.set_meta("painted", true)
	if glow != _flashing:
		_flashing = glow
		for mi in car_geo: (mi as GeometryInstance3D).material_overlay = car_flash if glow else null
	if glow: car_flash.albedo_color.a = 0.12 + 0.3 * pulse

## Camera shake: the rails' clack now and then (subtle), the viaduct's jolts, the girder thundering over.
func shake(s: SimState) -> float:
	var rs := Stage.rattle_state(s)
	if rs == 2: return 0.07
	if rs == 1: return 0.025
	if Stage.lowbridge_state(s) == 2: return 0.05
	if s.round_over == 0 and s.stage_timer % 43 < 3: return 0.012
	return 0.0
