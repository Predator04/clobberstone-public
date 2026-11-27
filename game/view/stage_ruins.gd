## Sunscorch Ruins: a sun temple's sandstone plaza in the desert, half buried in sand, with an
## excavation's timber galleries along two sides. Everything that collides comes from the sim
## layout (Stage.LAYOUTS[PH_RUINS]); this file dresses it and animates the rolling boulder
## (Stage.boulder_state / boulder_lane / boulder_x) and the spike tiles (Stage.spike_state / spike_set).
## Uses the Clocktower's procedural sandstone and sand textures (tools/make_cobbles.py) and the
## Skyhook's walkway, hatch and material helpers.
class_name StageRuins
extends StageClock

var boulder: Node3D
var boulder_mesh: MeshInstance3D
var boulder_dust: CPUParticles3D
var boulder_roll := 0.0
var spike_sets: Array = [[], []]   # per set: [{node, mat}]
var gate_dust: Array = []          # CPUParticles3D at each avenue mouth (rumble before the boulder)
var sun_disc_mat: StandardMaterial3D
var face_eyes: StandardMaterial3D        # the fire-breathing face's eyes (glow before it breathes)
var face_flame: Node3D                   # the jet of fire
var face_flame_mat: StandardMaterial3D
var face_fire: CPUParticles3D
var reels: Array = []                    # the slot machine's three reel labels
const REEL_SYMBOLS := ["$", "BAR", "&", "#", "7"]
const REEL_COLORS := [Color(0.3, 0.9, 0.35), Color(0.95, 0.95, 0.95), Color(0.35, 0.7, 1.0), Color(0.9, 0.5, 1.0), Color(1.0, 0.25, 0.2)]

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_RUINS]
	var half: float = lay["half"] / 1000.0
	_desert_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_plaza(half)
	_avenues(half)
	_spikes(lay["spikes"])
	_columns(lay["poles"])
	_ruin_blocks(lay["plats"])
	_hatches(lay.get("hatches", []))
	_temple(half)
	_dunes(half)
	_boulder()
	if lay.get("fire_face", false): _fire_face()
	if lay.get("slot", false): _slot_machine()
	cur = self

## Clear desert sky, high hot sun, warm bounce light.
func _desert_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.22, 0.42, 0.78)
	ps.sky_horizon_color = Color(0.92, 0.8, 0.62)
	ps.ground_horizon_color = Color(0.85, 0.7, 0.5)
	ps.ground_bottom_color = Color(0.55, 0.42, 0.3)
	ps.sun_angle_max = 20.0
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.7
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 0.95
	e.glow_enabled = true
	e.glow_intensity = 0.4
	e.glow_hdr_threshold = 1.4
	e.ssao_enabled = true
	e.ssao_intensity = 1.2
	e.fog_enabled = true
	e.fog_light_color = Color(0.95, 0.82, 0.62)
	e.fog_density = 0.0022
	e.fog_aerial_perspective = 0.5
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.05
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 140, 0)
	sun.light_color = Color(1.0, 0.9, 0.74)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, -40, 0)
	fill.light_color = Color(1.0, 0.75, 0.5)
	fill.light_energy = 0.3
	add_child(fill)

## Sand all round; inside the arena, worn sandstone paving with a border of larger slabs.
func _plaza(half: float) -> void:
	var sand := _pbr("ruins_sand", "sand", 4.0, 0.0, Color(0.95, 0.85, 0.7))
	var pave := _pbr("ruins_pave", "slab", 2.0, 0.0, Color(1.0, 0.9, 0.74))
	var border := _pbr("ruins_border", "slab", 3.0, 0.0, Color(0.85, 0.72, 0.56))
	_box(Vector3(half * 2 + 90, 0.5, half * 2 + 90), Vector3(0, -0.27, 0), sand)
	_box(Vector3(half * 2, 0.06, half * 2), Vector3(0, -0.02, 0), pave)
	for side in 4:
		var along := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0, 0.02, sgn * (half + 0.4)) if along else Vector3(sgn * (half + 0.4), 0.02, 0)
		_box(Vector3(half * 2 + 1.6, 0.12, 0.8) if along else Vector3(0.8, 0.12, half * 2 + 1.6), pos, border)
	# drifts of sand creeping over the paving at the corners
	var rng := RandomNumberGenerator.new()
	rng.seed = 9031
	for k in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(half - 1.0, half + 0.6)
		var drift := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(1.2, 2.4); sm.height = sm.radius * 2.0; sm.radial_segments = 16; sm.rings = 8
		drift.mesh = sm
		drift.material_override = sand
		drift.scale = Vector3(1.0, 0.05, rng.randf_range(0.6, 1.0))
		drift.position = Vector3(cos(a) * r, 0.0, sin(a) * r)
		drift.rotation.y = rng.randf() * TAU
		cur.add_child(drift)
	# a sun mosaic in the paving round the altar
	_floor_emblem("emblem_ruins", 8.6, Vector3(0, 0.016, 0))

## The two avenues the boulder rolls down: rutted darker stone, and a gate at each end.
func _avenues(half: float) -> void:
	var rut := _pbr("ruins_rut", "slab", 1.6, 0.0, Color(0.7, 0.58, 0.45))
	var gate := _pbr("ruins_gate", "slab", 2.4, 0.0, Color(0.95, 0.82, 0.64))
	var r := Stage.BOULDER_R / 1000.0
	for lane: int in [Stage.BOULDER_LANE, -Stage.BOULDER_LANE]:
		var z: float = -lane / 1000.0
		_box(Vector3(half * 2, 0.02, r * 2.0), Vector3(0, 0.005, z), rut)
		for off in [-0.55, 0.55]:   # grooves worn by the ball
			_box(Vector3(half * 2, 0.025, 0.14), Vector3(0, 0.01, z + off * r), _plain("ruins_groove", Color(0.32, 0.25, 0.19), 0.0, 1.0))
		for sx: float in [-1.0, 1.0]:
			var gx: float = sx * (half + 2.2)
			# two pylons and a lintel framing the avenue's mouth
			for pz in [z - r - 0.9, z + r + 0.9]:
				_box(Vector3(1.4, 5.2, 1.4), Vector3(gx, 2.6, pz), gate)
				_box(Vector3(1.7, 0.4, 1.7), Vector3(gx, 5.4, pz), gate)
			_box(Vector3(1.6, 1.0, r * 2 + 3.4), Vector3(gx, 6.0, z), gate)
			var dust := CPUParticles3D.new()
			dust.amount = 40
			dust.lifetime = 1.4
			dust.emitting = false
			dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			dust.emission_box_extents = Vector3(0.6, 2.4, r * 1.2)
			dust.direction = Vector3(-sx, 0.3, 0)
			dust.spread = 35.0
			dust.initial_velocity_min = 0.8
			dust.initial_velocity_max = 2.2
			dust.gravity = Vector3(0, -0.6, 0)
			dust.scale_amount_min = 0.5
			dust.scale_amount_max = 1.2
			var qm := QuadMesh.new()
			qm.size = Vector2(0.7, 0.7)
			var dm := StandardMaterial3D.new()
			dm.albedo_color = Color(0.85, 0.72, 0.55, 0.45)
			dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			qm.material = dm
			dust.mesh = qm
			dust.position = Vector3(gx, 0.4, z)
			cur.add_child(dust)
			gate_dust.append([dust, lane, int(sx)])

## Bronze grates with a bed of spikes under each; the spikes come up through the grate.
func _spikes(sets: Array) -> void:
	var bronze := _plain("ruins_bronze", Color(0.45, 0.32, 0.18), 0.85, 0.4)
	var steel := _plain("ruins_spike", Color(0.62, 0.6, 0.56), 0.9, 0.3)
	var hs := Stage.SPIKE_HALF / 1000.0
	for k in sets.size():
		for c in sets[k]:
			var p := FighterView.sim_to_world(c[0], 0, c[1])
			var mat: StandardMaterial3D = _plain("ruins_tile", Color(0.25, 0.18, 0.12), 0.6, 0.6).duplicate()
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.3, 0.1)
			mat.emission_energy_multiplier = 0.0
			_box(Vector3(hs * 2, 0.03, hs * 2), p + Vector3(0, 0.016, 0), mat)
			for e in 4:   # bronze frame
				var along := e < 2
				var sg := -1.0 if e % 2 == 0 else 1.0
				_box(Vector3(hs * 2 + 0.16, 0.05, 0.08) if along else Vector3(0.08, 0.05, hs * 2 + 0.16), p + (Vector3(0, 0.03, sg * hs) if along else Vector3(sg * hs, 0.03, 0)), bronze)
			for g in 5:   # grate bars
				_box(Vector3(hs * 2, 0.04, 0.05), p + Vector3(0, 0.035, -hs + (g + 0.5) * hs * 2 / 5), bronze)
			var bed := Node3D.new()
			bed.position = p
			cur.add_child(bed)
			for i in 5:
				for j in 5:
					var sp := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = 0.0; cm.bottom_radius = 0.07; cm.height = 0.75; cm.radial_segments = 6
					sp.mesh = cm
					sp.material_override = steel
					sp.position = Vector3(-hs + (i + 0.5) * hs * 2 / 5, 0.375, -hs + (j + 0.5) * hs * 2 / 5)
					bed.add_child(sp)
			bed.visible = false
			spike_sets[k].append({"node": bed, "mat": mat})

## Broken sandstone columns (the swing poles), faded when they'd hide the fight.
func _columns(list: Array) -> void:
	for pole in list:
		var stone: StandardMaterial3D = _pbr("ruins_column", "slab", 1.6, 0.0, Color(0.98, 0.86, 0.68)).duplicate()
		var gold: StandardMaterial3D = _plain("ruins_gold", Color(0.9, 0.68, 0.25), 1.0, 0.3).duplicate()
		var grp := Node3D.new()
		cur.add_child(grp)
		var base := FighterView.sim_to_world(pole[0], 0, pole[1])
		var r := Sim.POLE_R / 1000.0 * 1.5
		_box(Vector3(r * 3.2, 0.5, r * 3.2), base + Vector3(0, 0.25, 0), stone, Vector3.ZERO)
		var drums := 6
		for k in drums:
			var d := _cyl(r, r * 1.05, 0.98, base + Vector3(0, 0.5 + k + 0.49, 0), stone, Vector3(0, k * 0.3, 0), 16, grp)
			d.rotation.z = (k % 2) * 0.012   # not quite true any more
		_cyl(r * 1.08, r * 1.08, 0.1, base + Vector3(0, 2.6, 0), gold, Vector3.ZERO, 16, grp)
		# the broken top: a tilted half drum
		_cyl(r * 0.9, r, 0.5, base + Vector3(0.05, 6.75, 0), stone, Vector3(0.25, 0, 0.18), 16, grp)
		pole_groups.append({"pos": base, "mats": [stone, gold], "fade": 1.0, "node": grp})

## The sun altar in the middle, the two broken wall stubs, and the excavation's timber galleries.
func _ruin_blocks(plats: Array) -> void:
	var rest := []
	var stone := _pbr("ruins_block", "slab", 1.4, 0.0, Color(0.96, 0.84, 0.66))
	var gold := _plain("ruins_gold", Color(0.9, 0.68, 0.25), 1.0, 0.3)
	sun_disc_mat = _plain("ruins_sun", Color(0.85, 0.62, 0.25), 0.55, 0.5, Color(1.0, 0.6, 0.15), 0.0)
	for p in plats:
		if p[5] != 1 or Stage.is_lift(p):
			rest.append(p)
			continue
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		# courses of stone blocks
		var courses := maxi(2, roundi(top / 0.5))
		for k in courses:
			var h := top / courses
			var inset := 0.0 if k % 2 == 0 else 0.04
			_box(Vector3(w - inset, h - 0.02, d - inset), c + Vector3(0, h * (k + 0.5), 0), stone)
		if absf(c.x) < 0.1 and absf(c.z) < 0.1:
			# the altar: a gold sun disc set in the top, with rays
			_cyl(1.0, 1.0, 0.04, c + Vector3(0, top + 0.02, 0), sun_disc_mat, Vector3.ZERO, 40)
			for k in 12:
				var a := k * TAU / 12.0
				var ray := _box(Vector3(0.12, 0.03, 0.35), c + Vector3(sin(a) * 1.25, top + 0.015, cos(a) * 1.25), gold)
				ray.rotation.y = a
			for e in 4:   # steps up the sides (decoration)
				var n: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][e]
				_box(Vector3(0.5 if absf(n.x) > 0.5 else 1.4, 0.4, 1.4 if absf(n.x) > 0.5 else 0.5), c + n * (w / 2 + 0.25) + Vector3(0, 0.2, 0), stone)
		else:
			# a broken wall: rubble at its foot
			var rng := RandomNumberGenerator.new()
			rng.seed = int(absf(c.x) * 31 + absf(c.z) * 7)
			for k in 6:
				var sz := rng.randf_range(0.25, 0.5)
				var rb := _box(Vector3(sz, sz * 0.7, sz), c + Vector3(rng.randf_range(-w / 2 - 0.5, w / 2 + 0.5), sz * 0.35, (d / 2 + 0.4) * (1.0 if k % 2 == 0 else -1.0)), stone)
				rb.rotation.y = rng.randf() * TAU
	_platforms(rest)

## The temple facade along the two far sides (columns, a lintel with a sun emblem); low broken
## walls along the near sides.
const STATUE_H := 7.0   # the sun statue on the temple's corner, in metres
const MURAL_H := 9.0    # the back wall's painted bays (square pictures): platform top to the lintel's underside

func _temple(half: float) -> void:
	var yaw := Sim.input_yaw * TAU / 4096.0
	var away := Vector3(sin(yaw), 0, -cos(yaw))
	var stone := _pbr("ruins_block", "slab", 1.4, 0.0, Color(0.96, 0.84, 0.66))
	var dark := _plain("ruins_shadow", Color(0.12, 0.08, 0.06), 0.0, 1.0)
	var gold := _plain("ruins_gold", Color(0.9, 0.68, 0.25), 1.0, 0.3)
	for side in 4:
		var n: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var far := n.dot(away) > 0.1
		var along_x := absf(n.z) > 0.5
		var tangent := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		if far:
			var c := n * (half + 6.5)
			var len := half * 2 + 14
			_box(Vector3(len, 1.2, 8) if along_x else Vector3(8, 1.2, len), c + Vector3(0, 0.6, 0), stone)       # platform
			_box(Vector3(len, 12, 2) if along_x else Vector3(2, 12, len), c + n * 3.0 + Vector3(0, 6.6, 0), stone)  # back wall
			# ... wearing the painted sun murals between the platform and the lintel, behind the colonnade
			var nb := ceili(len / MURAL_H)
			_wall_bays("wall_ruins", c + n * 1.97 + Vector3(0, 1.2, 0), n, len, MURAL_H, nb, stone, minf(1.0, len / nb / MURAL_H))
			for k in 9:
				var u := lerpf(-len / 2 + 2, len / 2 - 2, k / 8.0)
				if k == 4: continue   # the doorway
				_cyl(0.75, 0.85, 9.0, c + tangent * u + Vector3(0, 5.7, 0) - n * 1.5, stone, Vector3.ZERO, 16)
			_box(Vector3(len, 1.6, 4) if along_x else Vector3(4, 1.6, len), c + Vector3(0, 11.0, 0) + n * 0.5, stone)   # lintel
			_box(Vector3(3.2, 6.5, 0.2) if along_x else Vector3(0.2, 6.5, 3.2), c + n * 1.95 + Vector3(0, 4.4, 0), dark)   # dark doorway
			var emblem := _cyl(1.5, 1.5, 0.15, c - n * 1.6 + Vector3(0, 11.0, 0), gold, Vector3(PI / 2, 0, 0) if along_x else Vector3(0, 0, PI / 2), 32)
			emblem.material_override = sun_disc_mat
		else:
			var rng := RandomNumberGenerator.new()
			rng.seed = 77 + side
			var pos := n * (half + 1.6)
			var u := -half - 1.0
			while u < half + 1.0:
				var w := rng.randf_range(1.0, 2.2)
				var h := rng.randf_range(0.3, 1.1)
				_box(Vector3(w, h, 0.9) if along_x else Vector3(0.9, h, w), pos + tangent * (u + w / 2) + Vector3(0, h / 2, 0), stone)
				u += w + rng.randf_range(0.0, 0.6)
	# the great sun statue (PropModels) on the temple platform's far corner, looking down at the plaza
	_landmark("sunstatue", _far_corner(half, 3.6) + Vector3(0, 1.2, 0), Vector3(0, STATUE_H, 0), _camera_yaw())

## Dunes rolling away beyond the ruins.
func _dunes(half: float) -> void:
	var sand := _pbr("ruins_sand", "sand", 4.0, 0.0, Color(0.95, 0.85, 0.7))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	for k in 22:
		var a := rng.randf() * TAU
		var r := rng.randf_range(half + 18, half + 60)
		var dune := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(9, 20); sm.height = sm.radius * 2; sm.radial_segments = 24; sm.rings = 12
		dune.mesh = sm
		dune.material_override = sand
		dune.scale = Vector3(1.0, rng.randf_range(0.18, 0.32), rng.randf_range(0.5, 0.8))
		dune.position = Vector3(cos(a) * r, -1.0, sin(a) * r)
		dune.rotation.y = rng.randf() * TAU
		cur.add_child(dune)

func _boulder() -> void:
	boulder = Node3D.new()
	cur.add_child(boulder)
	boulder_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	var r := Stage.BOULDER_R / 1000.0
	sm.radius = r; sm.height = r * 2; sm.radial_segments = 20; sm.rings = 12
	boulder_mesh.mesh = sm
	boulder_mesh.material_override = _pbr("ruins_boulder", "slab", 0.9, 0.0, Color(0.82, 0.68, 0.52))
	boulder_mesh.position.y = r
	boulder.add_child(boulder_mesh)
	# a carved band round it, so the roll reads
	var band := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = r * 0.97; tor.outer_radius = r * 1.03; tor.rings = 40
	band.mesh = tor
	band.material_override = _plain("ruins_gold", Color(0.9, 0.68, 0.25), 1.0, 0.3)
	band.rotation.x = PI / 2
	boulder_mesh.add_child(band)
	boulder_dust = CPUParticles3D.new()
	boulder_dust.amount = 70
	boulder_dust.lifetime = 1.1
	boulder_dust.emitting = false
	boulder_dust.local_coords = false
	boulder_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	boulder_dust.emission_sphere_radius = 0.8
	boulder_dust.direction = Vector3(0, 1, 0)
	boulder_dust.spread = 60.0
	boulder_dust.initial_velocity_min = 0.5
	boulder_dust.initial_velocity_max = 2.0
	boulder_dust.gravity = Vector3(0, -1.0, 0)
	boulder_dust.scale_amount_min = 0.6
	boulder_dust.scale_amount_max = 1.6
	var qm := QuadMesh.new()
	qm.size = Vector2(0.8, 0.8)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.85, 0.72, 0.55, 0.4)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.material = dm
	boulder_dust.mesh = qm
	boulder_dust.position.y = 0.2
	boulder.add_child(boulder_dust)
	boulder.visible = false

## The stone face in the east wall stub: carved brows, eyes that glow before it breathes, an open mouth.
func _fire_face() -> void:
	var x := Stage.FIRE_FROM_X / 1000.0
	var stone := _pbr("ruins_face", "slab", 0.9, 0.0, Color(0.9, 0.75, 0.55))
	var face := Node3D.new()
	face.position = Vector3(x - 0.05, 0, 0)
	cur.add_child(face)
	var slab := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.3, 1.45, 2.3)
	slab.mesh = bm; slab.material_override = stone; slab.position = Vector3(-0.1, 0.75, 0); face.add_child(slab)
	var brow := MeshInstance3D.new(); var bb := BoxMesh.new(); bb.size = Vector3(0.25, 0.18, 1.9)
	brow.mesh = bb; brow.material_override = _plain("ruins_gold", Color(0.9, 0.68, 0.25), 1.0, 0.3); brow.position = Vector3(-0.3, 1.25, 0); face.add_child(brow)
	face_eyes = _plain("ruins_face_eyes", Color(1.0, 0.45, 0.1), 0.0, 0.4)
	face_eyes.emission_enabled = true
	face_eyes.emission = Color(1.0, 0.4, 0.05)
	for z in [-0.5, 0.5]:
		var eye := MeshInstance3D.new(); var em := BoxMesh.new(); em.size = Vector3(0.1, 0.18, 0.4)
		eye.mesh = em; eye.material_override = face_eyes; eye.position = Vector3(-0.27, 1.05, z); face.add_child(eye)
	var mouth := MeshInstance3D.new(); var mm := BoxMesh.new(); mm.size = Vector3(0.12, 0.42, 1.1)
	mouth.mesh = mm; mouth.material_override = _plain("ruins_mouth", Color(0.08, 0.04, 0.02), 0.0, 1.0); mouth.position = Vector3(-0.27, 0.5, 0); face.add_child(mouth)
	# the jet: a long glowing cone from the mouth toward the altar
	var length := (Stage.FIRE_FROM_X - Stage.FIRE_TO_X) / 1000.0
	face_flame = Node3D.new()
	face_flame.position = Vector3(x - 0.3, 0.6, 0)
	cur.add_child(face_flame)
	face_flame_mat = StandardMaterial3D.new()
	face_flame_mat.albedo_color = Color(1.0, 0.55, 0.15, 0.6)
	face_flame_mat.emission_enabled = true
	face_flame_mat.emission = Color(1.0, 0.45, 0.1)
	face_flame_mat.emission_energy_multiplier = 4.0
	face_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	face_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var cone := MeshInstance3D.new(); var cm := CylinderMesh.new()
	cm.top_radius = 0.25; cm.bottom_radius = Stage.FIRE_HALF_W / 1000.0; cm.height = length; cm.radial_segments = 16
	cone.mesh = cm; cone.material_override = face_flame_mat
	cone.rotation.z = PI / 2   # along -X, wide end at the far side
	cone.position = Vector3(-length / 2.0, 0, 0)
	face_flame.add_child(cone)
	face_fire = CPUParticles3D.new()
	face_fire.amount = 90; face_fire.lifetime = 0.6; face_fire.emitting = false; face_fire.local_coords = false
	face_fire.direction = Vector3(-1, 0.1, 0); face_fire.spread = 14.0
	face_fire.initial_velocity_min = 5.0; face_fire.initial_velocity_max = 8.0; face_fire.gravity = Vector3(0, 1.5, 0)
	face_fire.scale_amount_min = 0.8; face_fire.scale_amount_max = 1.8
	var fq := QuadMesh.new(); fq.size = Vector2(0.6, 0.6)
	var fqm := StandardMaterial3D.new(); fqm.albedo_color = Color(1.0, 0.6, 0.2, 0.7)
	fqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; fqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fqm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; fqm.emission_enabled = true; fqm.emission = Color(1, 0.5, 0.1)
	fq.material = fqm
	face_fire.mesh = fq
	face_fire.position = Vector3(x - 0.3, 0.6, 0)
	cur.add_child(face_fire)
	face_flame.visible = false

## The slot machine in the west wall stub: a gilded cabinet front with three reel windows and a lever.
func _slot_machine() -> void:
	var x := Stage.SLOT_X / 1000.0
	var gold := _plain("ruins_gold", Color(0.9, 0.68, 0.25), 1.0, 0.3)
	var red := _plain("slot_red", Color(0.75, 0.12, 0.12), 0.2, 0.5)
	var cab := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.25, 1.5, 2.0)
	cab.mesh = bm; cab.material_override = red; cab.position = Vector3(x + 0.1, 0.9, 0); cur.add_child(cab)
	var top := MeshInstance3D.new(); var tb := BoxMesh.new(); tb.size = Vector3(0.3, 0.2, 2.1)
	top.mesh = tb; top.material_override = gold; top.position = Vector3(x + 0.12, 1.7, 0); cur.add_child(top)
	for k in 3:
		var z: float = (k - 1) * 0.6
		var win := MeshInstance3D.new(); var wb := BoxMesh.new(); wb.size = Vector3(0.06, 0.6, 0.5)
		win.mesh = wb; win.material_override = _plain("slot_window", Color(0.95, 0.93, 0.85), 0.0, 0.4)
		win.position = Vector3(x + 0.24, 1.05, z); cur.add_child(win)
		var lab := Label3D.new()
		lab.text = "7"
		lab.font_size = 96
		lab.pixel_size = 0.004
		lab.outline_size = 10
		lab.position = Vector3(x + 0.29, 1.05, z)
		lab.rotation.y = PI / 2
		cur.add_child(lab)
		reels.append(lab)
	var lever := MeshInstance3D.new(); var lc := CylinderMesh.new(); lc.top_radius = 0.04; lc.bottom_radius = 0.04; lc.height = 0.8
	lever.mesh = lc; lever.material_override = gold; lever.position = Vector3(x + 0.3, 1.25, -1.15); cur.add_child(lever)
	var knob := MeshInstance3D.new(); var ks := SphereMesh.new(); ks.radius = 0.12; ks.height = 0.24
	knob.mesh = ks; knob.material_override = red; knob.position = Vector3(x + 0.3, 1.68, -1.15); cur.add_child(knob)

func _update_contraptions(s: SimState) -> void:
	if face_eyes:
		var fs := Stage.fire_state(s)
		face_eyes.emission_energy_multiplier = 0.3 if fs == 0 else (3.0 + 2.0 * sin(phase_t * 25.0) if fs == 1 else 6.0)
		face_flame.visible = fs == 2
		face_fire.emitting = fs == 2
		if fs == 2: face_flame_mat.albedo_color.a = 0.45 + 0.2 * sin(phase_t * 40.0)
	if not reels.is_empty():
		var g: PackedInt32Array = s.gimmick
		for k in 3:
			var lab: Label3D = reels[k]
			var sym: int = g[2 + k]
			if g[0] == 1 and g[1] < [60, 100, 140][k]:
				sym = int(phase_t * 22.0 + k * 1.7) % REEL_SYMBOLS.size()   # whirring
			lab.text = REEL_SYMBOLS[sym]
			lab.modulate = REEL_COLORS[sym]
			lab.font_size = 64 if REEL_SYMBOLS[sym].length() > 1 else 96
			if g[0] == 2 and g[2] == 4 and g[3] == 4 and g[4] == 4 and g[1] < 150:
				lab.modulate = REEL_COLORS[4].lerp(Color(1, 1, 0.5), 0.5 + 0.5 * sin(phase_t * 30.0))

func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	for lv in lifts: lv.update(s)
	var bst := Stage.boulder_state(s)
	var lane: Array = Stage.boulder_lane(s)
	var z: float = -lane[0] / 1000.0
	var dir: int = lane[1]
	boulder.visible = bst > 0
	if bst > 0:
		var x := Stage.boulder_x(s) / 1000.0 if bst == 2 else -dir * Stage.BOULDER_FROM / 1000.0
		var prev := boulder.position.x
		boulder.position = Vector3(x, 0, z)
		if bst == 2:
			boulder_roll += (x - prev) / (Stage.BOULDER_R / 1000.0)
			boulder_mesh.rotation = Vector3(0, 0, -boulder_roll)
		else:
			boulder_mesh.position.x = sin(phase_t * 40.0) * 0.04   # straining at the gate
	boulder_dust.emitting = bst == 2
	for gd in gate_dust:
		gd[0].emitting = bst == 1 and gd[1] == lane[0] and gd[2] == -dir
	# spikes
	var sst := Stage.spike_state(s)
	var active := Stage.spike_set(s)
	var t := s.stage_timer % Stage.SPIKE_CYCLE
	for k in 2:
		for tile in spike_sets[k]:
			var on := k == active and sst > 0
			var bed: Node3D = tile["node"]
			bed.visible = on
			var y := -0.75
			if on and sst == 1: y = -0.62 + 0.03 * sin(phase_t * 60.0)
			elif on and sst == 2: y = lerpf(-0.75, 0.0, clampf(float(t - Stage.SPIKE_UP_AT) / 4.0, 0.0, 1.0))
			bed.position.y = y
			tile["mat"].emission_energy_multiplier = (0.6 + 0.6 * sin(phase_t * 18.0)) if on and sst == 1 else 0.0
	sun_disc_mat.emission_energy_multiplier = 0.05 + 0.04 * sin(phase_t * 1.3)
	_update_contraptions(s)

func shake(s: SimState) -> float:
	var bst := Stage.boulder_state(s)
	if bst == 1: return 0.03
	if bst == 2: return 0.06
	return 0.0
