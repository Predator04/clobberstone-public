## Tidewater Aquarium: a grand aquarium hall in a glass dome on the sea floor. Everything that collides comes from the
## sim layout (Stage.LAYOUTS[PH_AQUA]); this file dresses it and animates it: the teal and white wave mosaic floor
## (aqua_floor) with a gold trim and caustic light rippling over it, a ring walkway, the glass dome's far half (brass ribs,
## see-through panes; the near side only a low brass rail so the camera sees in), the sea floor outside (sand, rocks,
## coral, swaying kelp) with schools of fish circling the dome and sunbeams slanting down through the water; the three
## fish tanks ("aqua_tank" on their blocks: cracks show as they're hit, a burst throws spray and a ring wave across the
## floor and leaves the glass frosted-empty until it refills), the two geysers (a brass vent: bubbles and a pulsing ring
## through the warning, then a water spout), the giant clam ("aqua_clam", split into its lower and upper shell at load:
## the upper one swings shut on Stage.clam_open, the pearl glows while it's open, it shudders and a red ring shows its
## mouth through the warning), the red flood valve ("aqua_valve": its wheel spins when turned; a lamp ring green / blue /
## red) and the flood itself: a see-through water sheet rising to Stage.water_y, swirling with the current, ripples round
## anyone wading, bubbles and jets at the floor drains.
class_name StageAqua
extends StageSkyhook

const HALF := 8.5
const DOME_R := 12.6             # the glass dome's wall (round the square hall; its corners at 12 m)
const DOME_H := 7.0              # its wall's height (the far half)
const TANK_H := 3.0              # the tank model's height (its block's top is 2.7 m: the gold rim stands a little over it)
const CLAM_W := 2.9              # the clam model's width (its block is 2.4 m square)
const CLAM_HINGE := Vector3(-0.33, -0.06, 0.0)   # (the model's own space: its mouth toward +X, the hinge along z)
const CLAM_PEARL := Vector3(0.07, 0.03, 0.0)     # ... and its pearl (a 0.15 sphere)
const CLAM_SHUT_DEG := 58.0      # the upper shell's swing from wide open to shut
const VALVE_H := 1.8
const SPOUT_H := 4.6             # a geyser's column at its tallest

var floor_caustic: ShaderMaterial
var water: MeshInstance3D
var water_mat: ShaderMaterial
var ripples: Array = []          # a ring at the surface round each wading fighter
var drains: Array = []           # [CPUParticles3D jets at the floor drains]
var tanks: Array = []            # per tank: {node, cracks: [MeshInstance3D], overlay, spray, wave, wave_mat, last, at}
var geysers: Array = []          # per geyser: {bubbles, ring, ring_mat, column, col_mat, spray}
var clam_top: Node3D             # the upper shell's hinge
var clam_pearl: MeshInstance3D
var pearl_mat: StandardMaterial3D
var pearl_light: OmniLight3D
var clam_ring: MeshInstance3D
var clam_ring_mat: StandardMaterial3D
var clam_puff: CPUParticles3D
var clam_root: Node3D
var valve_wheel: Node3D
var valve_lamp: StandardMaterial3D
var valve_light: OmniLight3D
var valve_ring: MeshInstance3D
var valve_ring_mat: StandardMaterial3D
var valve_spin := 0.0
var fish: Array = []             # [Node3D, radius, height, speed, phase, bob]
var beams: Array = []            # [MeshInstance3D, ShaderMaterial, phase]
var kelp_mat: ShaderMaterial
var last_give := -1

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_AQUA]
	_aqua_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_hall()
	_dome()
	_seabed()
	_tanks(lay)
	_geysers(lay)
	_clam(lay)
	_valve(lay["objs"][Stage.AQUA_VALVE])
	_water()
	_hatches(lay.get("hatches", []))
	_fish()
	_sunbeams()
	cur = self

## Under the sea: a high, cool sun straight down through the water (sharp shadows under the fighters), a sea-green fill
## from the side, a blue haze (CartoonLook keeps these lights for an UNDERWATER stage and puts the painted view in:
## sky_12).
func _aqua_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.1, 0.42, 0.66)
	ps.sky_horizon_color = Color(0.24, 0.66, 0.78)
	ps.ground_horizon_color = Color(0.2, 0.5, 0.6)
	ps.ground_bottom_color = Color(0.05, 0.25, 0.38)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.85, 0.9)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.ssao_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(0.16, 0.5, 0.66)
	e.fog_density = 0.012
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-68, -25, 0)
	sun.light_color = Color(0.88, 1.0, 0.96)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.shadow_opacity = 0.7
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 140, 0)
	fill.light_color = Color(0.4, 0.85, 0.85)
	fill.light_energy = 0.45
	add_child(fill)

## An unshaded see-through colour (rings, glows): `painted` so CartoonLook leaves it alone.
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

func _flat(m: GeometryInstance3D) -> GeometryInstance3D:
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## A flat ring on the floor (or the water) of radius r, as thick as w, under the current parent.
func _ring(r: float, w: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(r - w, 0.01); tm.outer_radius = r
	tm.rings = 48; tm.ring_segments = 6
	mi.mesh = tm
	mi.scale = Vector3(1, 0.08, 1)
	mi.material_override = mat
	(cur if cur != null else self).add_child(_flat(mi))
	return mi

## A soft round puff (bubbles, spray): a camera-facing quad with a radial fade, or a bubble's bright rim.
func _puff_mesh(size := 0.3, rim := false) -> QuadMesh:
	var g := Gradient.new()
	if rim:
		g.offsets = PackedFloat32Array([0.0, 0.62, 0.8, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.15), Color(1, 1, 1, 0.25), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	else:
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

## Bubbles rising from a spot (emitting off until switched on): `amount` of them, spread `r` round it.
func _bubbles(at: Vector3, r: float, amount := 24, life := 1.6, speed := 1.4, size := 0.22) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = r
	p.direction = Vector3(0, 1, 0)
	p.spread = 12.0
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.85, 0.97, 1.0, 0.9))
	ramp.set_color(1, Color(0.85, 0.97, 1.0, 0.0))
	p.color_ramp = ramp
	p.mesh = _puff_mesh(size, true)
	p.position = at
	add_child(p)
	return p

## A one-shot burst of spray (droplets thrown out and falling).
func _spray(at: Vector3, amount := 60, speed := 5.0, up := 0.7) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.85
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.direction = Vector3(0, up, 0)
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.8, 0.95, 1.0, 0.95))
	ramp.set_color(1, Color(0.6, 0.85, 1.0, 0.0))
	p.color_ramp = ramp
	p.mesh = _puff_mesh(0.28)
	p.position = at
	add_child(p)
	return p

# ------------------------------------------------------------------ the hall
## The mosaic floor over the arena, a gold trim at its edge, the white marble walkway round it out to the dome, the four
## floor drains (brass grates at the middle of each side) and caustic light rippling over it all.
func _hall() -> void:
	var tiles := _plain("aqua_floor", Color(0.3, 0.75, 0.78), 0.0, 0.35)
	var marble := _plain("aqua_marble", Color(0.72, 0.85, 0.88), 0.0, 0.3)
	var gold := _plain("aqua_gold", Color(0.95, 0.75, 0.3), 0.6, 0.35)
	_box(Vector3(HALF * 2, 0.3, HALF * 2), Vector3(0, -0.15, 0), tiles)
	var walk := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = DOME_R + 0.4; cm.bottom_radius = DOME_R + 0.4; cm.height = 0.3; cm.radial_segments = 64
	walk.mesh = cm
	walk.material_override = marble
	walk.position = Vector3(0, -0.16, 0)
	cur.add_child(walk)
	for side in 4:
		var along := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0, 0.012, sgn * (HALF + 0.12)) if along else Vector3(sgn * (HALF + 0.12), 0.012, 0)
		_flat(_box(Vector3(HALF * 2 + 0.48, 0.05, 0.24) if along else Vector3(0.24, 0.05, HALF * 2 + 0.48), pos, gold))
	# the floor drains: where the water pours in and drains away
	var grate := _plain("aqua_grate", Color(0.25, 0.3, 0.32), 0.5, 0.5)
	for k in 4:
		var a := k * PI / 2 + PI / 4
		var at := Vector3(cos(a), 0, sin(a)) * (HALF + 1.3)
		_cyl(0.55, 0.55, 0.04, at + Vector3(0, 0.01, 0), gold, Vector3.ZERO, 24)
		_cyl(0.45, 0.45, 0.05, at + Vector3(0, 0.015, 0), grate, Vector3.ZERO, 24)
		var jet := CPUParticles3D.new()
		jet.amount = 40
		jet.lifetime = 0.9
		jet.emitting = false
		jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		jet.emission_sphere_radius = 0.3
		jet.direction = Vector3(0, 1, 0)
		jet.spread = 18.0
		jet.initial_velocity_min = 2.5
		jet.initial_velocity_max = 4.0
		jet.gravity = Vector3(0, -7.0, 0)
		var jr := Gradient.new()
		jr.set_color(0, Color(0.85, 0.97, 1.0, 0.9))
		jr.set_color(1, Color(0.6, 0.9, 1.0, 0.0))
		jet.color_ramp = jr
		jet.mesh = _puff_mesh(0.3)
		jet.position = at + Vector3(0, 0.1, 0)
		add_child(jet)
		drains.append([jet, _bubbles(at + Vector3(0, 0.1, 0), 0.35, 18, 1.4, 1.0, 0.2)])
	# caustics: sunlight through the waves above the dome, a soft pattern drifting over the floor
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform float t = 0.0;
uniform float strength = 0.16;
float c(vec2 p) {
	float a = sin(p.x * 1.7 + t * 0.9 + sin(p.y * 1.3 + t * 0.6));
	float b = sin(p.y * 1.9 - t * 0.7 + sin(p.x * 1.1 - t * 0.5));
	return pow(clamp(1.0 - abs(a + b) * 0.5, 0.0, 1.0), 6.0);
}
void fragment() {
	vec2 p = (UV - 0.5) * 34.0;
	float k = c(p) + c(p * 1.6 + vec2(3.1, 1.7)) * 0.6;
	float edge = 1.0 - smoothstep(0.42, 0.5, max(abs(UV.x - 0.5), abs(UV.y - 0.5)));
	ALBEDO = vec3(0.75, 1.0, 0.95) * k * strength * edge;
}"""
	floor_caustic = ShaderMaterial.new()
	floor_caustic.shader = sh
	var cp := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF * 2, HALF * 2)
	cp.mesh = pm
	cp.material_override = floor_caustic
	cp.position = Vector3(0, 0.014, 0)
	cur.add_child(_flat(cp))

# ------------------------------------------------------------------ the dome
## The dome's far half (away from the camera): a ring of brass ribs standing on a low plinth with glass panes between,
## a brass ring beam along their tops and the ribs curving on up and in; the near half only a low brass rail on posts.
func _dome() -> void:
	var brass := _plain("aqua_brass", Color(0.85, 0.62, 0.25), 0.6, 0.35)
	var plinth := _plain("aqua_plinth", Color(0.85, 0.9, 0.92), 0.0, 0.5)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.7, 0.95, 1.0, 0.1)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.roughness = 0.05
	glass.metallic_specular = 0.9
	glass.rim_enabled = true
	glass.rim = 0.6
	glass.rim_tint = 0.2
	glass.set_meta("painted", true)
	var cam_dir := _camera_yaw()   # the near side: the camera's way
	var n := 28
	for k in n:
		var a := k * TAU / n
		var p := Vector3(sin(a), 0, cos(a)) * DOME_R
		var toward_cam := cos(a - cam_dir) > 0.25   # (sin/cos with world yaw: front +Z of the camera yaw)
		if toward_cam:
			# the near side: a low brass rail on posts
			_cyl(0.06, 0.06, 1.1, p + Vector3(0, 0.55, 0), brass, Vector3.ZERO, 8)
			var a2 := (k + 1) * TAU / n
			if cos(a2 - cam_dir) > 0.25:
				var q := Vector3(sin(a2), 0, cos(a2)) * DOME_R
				_seg_box(p + Vector3(0, 1.05, 0), q + Vector3(0, 1.05, 0), 0.07, brass)
			continue
		# a rib: up the wall, then curving in over the hall
		var up := Vector3(0, DOME_H, 0)
		_seg_box(p, p + up, 0.16, brass)
		var prev := p + up
		for j in 5:
			var u := float(j + 1) / 5.0
			var rr := DOME_R * cos(u * 1.05)
			var hh := DOME_H + DOME_R * 0.55 * sin(u * 1.05)
			var q := Vector3(sin(a) * rr, hh, cos(a) * rr)
			_seg_box(prev, q, 0.13, brass)
			prev = q
		# the pane to the next rib (if it's on the far side too)
		var a3 := (k + 1) * TAU / n
		if cos(a3 - cam_dir) <= 0.25:
			var q2 := Vector3(sin(a3), 0, cos(a3)) * DOME_R
			var mid := (p + q2) / 2
			var pane := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(p.distance_to(q2), DOME_H)
			pane.mesh = qm
			pane.material_override = glass
			pane.position = mid + Vector3(0, DOME_H / 2, 0)
			pane.rotation.y = atan2(q2.x - p.x, q2.z - p.z) + PI / 2
			cur.add_child(_flat(pane))
			_seg_box(p + Vector3(0, DOME_H, 0), q2 + Vector3(0, DOME_H, 0), 0.12, brass)
			_seg_box(p + Vector3(0, 0.35, 0), q2 + Vector3(0, 0.35, 0), 0.5, plinth)

## A square beam from a to b (world), w thick, under the current parent.
func _seg_box(a: Vector3, b: Vector3, w: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, maxf(a.distance_to(b), 0.01), w)
	mi.mesh = bm
	mi.material_override = mat
	cur.add_child(mi)
	var mid := (a + b) / 2
	var dir := (b - a).normalized()
	if absf(dir.dot(Vector3.UP)) > 0.999:
		mi.transform = Transform3D(Basis.IDENTITY, mid)
	else:
		var axis := Vector3.UP.cross(dir).normalized()
		mi.transform = Transform3D(Basis(axis, acos(clampf(Vector3.UP.dot(dir), -1.0, 1.0))), mid)
	return mi

# ------------------------------------------------------------------ outside: the sea floor
## Sand all round outside the dome, rocks and coral clumps, and kelp swaying in the current.
func _seabed() -> void:
	var sand := _plain("aqua_sand", Color(0.42, 0.58, 0.62), 0.0, 1.0)   # (sea-floor sand seen through blue water)
	var bed := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 70.0; cm.bottom_radius = 70.0; cm.height = 0.2; cm.radial_segments = 48
	bed.mesh = cm
	bed.material_override = sand
	bed.position = Vector3(0, -0.45, 0)
	cur.add_child(bed)
	var rock := _plain("aqua_rock", Color(0.42, 0.5, 0.58), 0.0, 0.9)
	var corals := [Color(1.0, 0.45, 0.5), Color(1.0, 0.6, 0.25), Color(0.65, 0.4, 0.9), Color(0.25, 0.8, 0.75), Color(1.0, 0.85, 0.35)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1212
	for k in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(DOME_R + 2.0, DOME_R + 16.0)
		var at := Vector3(sin(a) * r, -0.35, cos(a) * r)
		if cos(a - _camera_yaw()) > 0.6 and r < DOME_R + 10.0: continue   # (not right in front of the camera)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(0.6, 1.8); sm.height = sm.radius * rng.randf_range(0.9, 1.4)
		sm.radial_segments = 10; sm.rings = 6
		mi.mesh = sm
		mi.material_override = rock
		mi.position = at
		mi.rotation = Vector3(rng.randf() * 0.4, rng.randf() * TAU, 0)
		cur.add_child(mi)
		for j in rng.randi_range(2, 4):   # coral on and round it
			var c: Color = corals[rng.randi() % corals.size()]
			var m := _plain("aqua_coral_%d" % (rng.randi() % corals.size()), c, 0.0, 0.6)
			var h := rng.randf_range(0.5, 1.4)
			_cyl(0.08, 0.14, h, at + Vector3(rng.randf_range(-1.0, 1.0), sm.height * 0.3 + h / 2, rng.randf_range(-1.0, 1.0)), m,
					Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)), 8)
	# kelp: tall ribbons swaying (a vertex shader: the higher, the more)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform float t = 0.0;
uniform vec3 col : source_color = vec3(0.3, 0.62, 0.25);
void vertex() {
	float k = VERTEX.y * VERTEX.y * 0.012;
	VERTEX.x += sin(t * 0.8 + NODE_POSITION_WORLD.x * 0.3 + VERTEX.y * 0.35) * k * 6.0;
	VERTEX.z += cos(t * 0.6 + NODE_POSITION_WORLD.z * 0.3) * k * 2.0;
}
void fragment() {
	ALBEDO = col * (0.65 + 0.45 * UV.y);
	ROUGHNESS = 0.7;
}"""
	kelp_mat = ShaderMaterial.new()
	kelp_mat.shader = sh
	for k in 34:
		var a := rng.randf() * TAU
		if cos(a - _camera_yaw()) > 0.35: continue
		var r := rng.randf_range(DOME_R + 1.2, DOME_R + 9.0)
		var h := rng.randf_range(4.0, 9.0)
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(rng.randf_range(0.35, 0.6), h)
		qm.subdivide_depth = 8
		mi.mesh = qm
		mi.material_override = kelp_mat
		mi.position = Vector3(sin(a) * r, -0.35 + h / 2, cos(a) * r)
		mi.rotation.y = rng.randf() * TAU
		cur.add_child(_flat(mi))

# ------------------------------------------------------------------ the tanks
## Each tank: the model on its block (a little wider than the block: its round glass bulges past the square's sides,
## the square's corners hidden inside the base), cracks on its camera side, a frosted-empty overlay, spray and a ring
## wave for its burst.
func _tanks(lay: Dictionary) -> void:
	var objs: Array = lay["objs"]
	for ti in Stage.AQUA_TANKS:
		var e: Dictionary = objs[ti]
		var p: Array = lay["plats"][int(e["plat"])]
		var b := _wbox(p)
		var at := Vector3((b[0] + b[1]) / 2, 0, (b[2] + b[3]) / 2)
		var w: float = b[1] - b[0]
		var node := Node3D.new()
		node.position = at
		cur.add_child(node)
		var geo: Array = []
		if PropModels.has("aqua_tank"):
			var m := PropModels.fit("aqua_tank", Vector3(w + 0.35, TANK_H, w + 0.35))
			# the fish side toward the camera
			m.rotation.y = _camera_yaw()
			node.add_child(m)
			PropModels.meshes(m, geo)
		else:
			var glassm := _glow(Color(0.4, 0.8, 1.0), 0.3, 0.5)
			geo.append(_cyl(w / 2 + 0.1, w / 2, TANK_H, Vector3(0, TANK_H / 2, 0), glassm, Vector3.ZERO, 32, node))
		var overlay := StandardMaterial3D.new()
		overlay.albedo_color = Color(0.82, 0.93, 0.97, 0.0)
		overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		overlay.set_meta("painted", true)
		for g in geo: (g as GeometryInstance3D).material_overlay = overlay
		# cracks: white zig-zags on the glass toward the camera
		var crack_mat := _glow(Color(0.95, 1.0, 1.0), 1.6, 0.95)
		var face := Node3D.new()
		var cy := _camera_yaw()
		face.position = Vector3(sin(cy), 0, cos(cy)) * (w / 2 + 0.2) + Vector3(0, 1.4, 0)
		face.rotation.y = cy
		node.add_child(face)
		var cracks: Array = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 400 + ti
		for k in 9:
			var line := Node3D.new()
			face.add_child(line)
			var x := rng.randf_range(-0.6, 0.6)
			var y := rng.randf_range(-0.7, 0.8)
			var ang := rng.randf() * TAU
			for j in 3:
				var len := rng.randf_range(0.18, 0.4)
				var seg := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.035, len, 0.02)
				seg.mesh = bm
				seg.material_override = crack_mat
				seg.position = Vector3(x + sin(ang) * len / 2, y + cos(ang) * len / 2, 0)
				seg.rotation.z = -ang
				line.add_child(_flat(seg))
				x += sin(ang) * len; y += cos(ang) * len
				ang += rng.randf_range(-0.9, 0.9)
			line.visible = false
			cracks.append(line)
		var spray := _spray(at + Vector3(0, 1.4, 0), 90, 7.0, 0.5)
		var wave_mat := _glow(Color(0.75, 0.95, 1.0), 1.2, 0.0)
		var prev := cur
		cur = self
		var wave := _ring(1.0, 0.35, wave_mat)
		cur = prev
		wave.position = at + Vector3(0, 0.05, 0)
		wave.visible = false
		var leak := _bubbles(at + face.position, 0.3, 10, 1.0, 0.8, 0.12)
		tanks.append({"node": node, "cracks": cracks, "overlay": overlay, "spray": spray, "wave": wave, "wave_mat": wave_mat,
				"last": -1, "at": -100.0, "reach": float(int(e.get("wave", 2400))) / 1000.0 + w / 2, "leak": leak, "obj": ti})
		var grp := {"pos": at, "mats": [], "fade": 1.0, "node": node, "geo": geo}
		pole_groups.append(grp)

## A sim box [x0, x1, z0, z1] as world [x0, x1, z0, z1] (world z runs the other way).
func _wbox(p: Array) -> Array:
	return [p[0] / 1000.0, p[1] / 1000.0, -p[3] / 1000.0, -p[2] / 1000.0]

# ------------------------------------------------------------------ the geysers
## Each geyser: a brass vent in the floor; bubbles and a pulsing ring through its warning; a water column and spray as
## it spouts.
func _geysers(lay: Dictionary) -> void:
	var objs: Array = lay["objs"]
	var brass := _plain("aqua_gold", Color(0.95, 0.75, 0.3), 0.6, 0.35)
	var dark := _plain("aqua_vent", Color(0.12, 0.2, 0.24), 0.2, 0.6)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
uniform float t = 0.0;
uniform float a = 1.0;
void fragment() {
	float s = sin(UV.y * 30.0 + t * 18.0 + sin(UV.x * 25.1) * 2.0) * 0.5 + 0.5;
	float rim = pow(abs(UV.x * 2.0 - 1.0), 2.0);
	ALBEDO = mix(vec3(0.3, 0.7, 0.95), vec3(1.0), s * 0.6 + rim * 0.3);
	ALPHA = a * (0.75 + 0.25 * s) * (1.0 - smoothstep(0.85, 1.0, UV.y));
}"""
	for gi in Stage.AQUA_GEYSERS:
		var e: Dictionary = objs[gi]
		var box: Array = e["box"]
		var at := FighterView.sim_to_world((box[0] + box[1]) / 2, 0, (box[2] + box[3]) / 2)
		var r: float = (box[1] - box[0]) / 2000.0
		_cyl(r * 0.9, r * 0.95, 0.06, at + Vector3(0, 0.01, 0), brass, Vector3.ZERO, 28)
		_cyl(r * 0.7, r * 0.7, 0.07, at + Vector3(0, 0.015, 0), dark, Vector3.ZERO, 28)
		for k in 4:   # its grate bars
			_box(Vector3(r * 1.35, 0.04, 0.06), at + Vector3(0, 0.05, 0), brass, Vector3(0, k * PI / 4, 0))
		var ring_mat := _glow(Color(0.5, 0.95, 1.0), 2.0, 0.0)
		var ring := _ring(r + 0.25, 0.14, ring_mat)
		ring.position = at + Vector3(0, 0.04, 0)
		var col_mat := ShaderMaterial.new()
		col_mat.shader = sh
		var column := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r * 0.45; cm.bottom_radius = r * 0.6; cm.height = 1.0; cm.radial_segments = 20
		column.mesh = cm
		column.material_override = col_mat
		column.position = at
		column.visible = false
		add_child(_flat(column))
		var bub := _bubbles(at + Vector3(0, 0.1, 0), r * 0.6, 30, 1.2, 1.6, 0.2)
		var top := CPUParticles3D.new()
		top.amount = 40
		top.lifetime = 0.8
		top.emitting = false
		top.direction = Vector3(0, 1, 0)
		top.spread = 55.0
		top.initial_velocity_min = 1.5
		top.initial_velocity_max = 3.5
		top.gravity = Vector3(0, -8.0, 0)
		var tr := Gradient.new()
		tr.set_color(0, Color(0.9, 1.0, 1.0, 0.9))
		tr.set_color(1, Color(0.7, 0.9, 1.0, 0.0))
		top.color_ramp = tr
		top.mesh = _puff_mesh(0.3)
		add_child(top)
		geysers.append({"e": e, "at": at, "ring": ring, "ring_mat": ring_mat, "column": column, "col_mat": col_mat, "bubbles": bub,
				"top": top, "h": 0.0})

# ------------------------------------------------------------------ the clam
## The giant clam on its block, its mouth toward its "face": the model split in two at load (the upper shell on a hinge,
## the pearl and everything else below), a glowing pearl and its light, a red ring round its mouth through the warning,
## a puff of bubbles as it spits an item.
func _clam(lay: Dictionary) -> void:
	var e: Dictionary = lay["objs"][Stage.AQUA_CLAM]
	var p: Array = lay["plats"][int(e["plat"])]
	var b := _wbox(p)
	var at := Vector3((b[0] + b[1]) / 2, 0, (b[2] + b[3]) / 2)
	var f: float = float(int(e.get("face", 0))) * TAU / 4096.0
	var yaw := atan2(sin(f), -cos(f))   # (the sim's face, as a world yaw for a model whose front is +Z)
	clam_root = Node3D.new()
	clam_root.position = at
	clam_root.rotation.y = yaw
	cur.add_child(clam_root)
	if PropModels.has("aqua_clam"):
		var m := PropModels.fit("aqua_clam", Vector3(CLAM_W, 0, 0))
		clam_root.add_child(m)
		var ms: Array = []
		PropModels.meshes(m, ms)
		if not ms.is_empty():
			var mi: MeshInstance3D = ms[0]
			var halves := _split_clam(mi.mesh)
			if not halves.is_empty():
				mi.mesh = halves[0]
				clam_top = Node3D.new()
				clam_top.position = CLAM_HINGE
				mi.add_child(clam_top)
				var top := MeshInstance3D.new()
				top.mesh = halves[1]
				top.position = -CLAM_HINGE
				clam_top.add_child(top)
			# the pearl's glow (in the model's own space, like the split)
			pearl_mat = _glow(Color(1.0, 0.95, 0.88), 0.0, 0.0)
			clam_pearl = MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.165; sm.height = 0.33
			clam_pearl.mesh = sm
			clam_pearl.material_override = pearl_mat
			clam_pearl.position = CLAM_PEARL
			mi.add_child(_flat(clam_pearl))
	else:
		var pink := _plain("aqua_clam", Color(1.0, 0.5, 0.6), 0.0, 0.5)
		_cyl(1.2, 1.3, 0.7, Vector3(0, 0.35, 0), pink, Vector3.ZERO, 24, clam_root)
		clam_top = Node3D.new()
		clam_top.position = Vector3(0, 0.7, -1.1)
		clam_root.add_child(clam_top)
		_cyl(1.2, 1.2, 0.5, Vector3(0, 0.0, 1.1), pink, Vector3.ZERO, 24, clam_top)
	pearl_light = OmniLight3D.new()
	pearl_light.light_color = Color(1.0, 0.92, 0.85)
	pearl_light.light_energy = 0.0
	pearl_light.omni_range = 4.5
	pearl_light.position = at + Vector3(0, 1.0, 0)
	add_child(pearl_light)
	clam_ring_mat = _glow(Color(1.0, 0.3, 0.35), 2.4, 0.0)
	var prev := cur
	cur = self
	clam_ring = _ring((b[1] - b[0]) * 0.72, 0.16, clam_ring_mat)
	cur = prev
	clam_ring.position = at + Vector3(0, 0.03, 0)
	clam_ring.visible = false
	var fw := Vector3(sin(yaw), 0, cos(yaw))
	clam_puff = _spray(at + fw * 1.4 + Vector3(0, 0.9, 0), 40, 3.0, 0.9)
	# between the camera and the fight (it stands in the middle) it fades like a pole
	var geo: Array = []
	PropModels.meshes(clam_root, geo)
	pole_groups.append({"pos": at, "mats": [], "fade": 1.0, "node": clam_root, "geo": geo})

## The clam model (one mesh, its mouth toward +X) cut in two by triangles: [the rest, the upper shell]. The upper shell
## is what lies over a plane rising from the hinge toward the mouth, less the pearl (it stays below).
func _split_clam(mesh: Mesh) -> Array:
	if mesh == null or mesh.get_surface_count() < 1: return []
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx.resize(v.size())
		for i in v.size(): idx[i] = i
	var lo := PackedInt32Array()
	var hi := PackedInt32Array()
	for k in range(0, idx.size() - 2, 3):
		var c := (v[idx[k]] + v[idx[k + 1]] + v[idx[k + 2]]) / 3.0
		var cut := CLAM_HINGE.y + 0.28 * (c.x - CLAM_HINGE.x)
		var up := c.y > cut and c.distance_to(CLAM_PEARL) > 0.19
		if up:
			hi.append(idx[k]); hi.append(idx[k + 1]); hi.append(idx[k + 2])
		else:
			lo.append(idx[k]); lo.append(idx[k + 1]); lo.append(idx[k + 2])
	if lo.is_empty() or hi.is_empty(): return []
	var mat := mesh.surface_get_material(0)
	var out: Array = []
	for part in [lo, hi]:
		var a2 := arr.duplicate()
		a2[Mesh.ARRAY_INDEX] = part
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
		am.surface_set_material(0, mat)
		out.append(am)
	return out

# ------------------------------------------------------------------ the valve
## The red valve by the far wall, turned to face the hall, a brass pipe from it into the dome's plinth; its wheel cut
## off the model at load so it can spin; a lamp over it and a ring on the floor (green: ready, blue: the hall flooding,
## red: cooling down).
func _valve(e: Dictionary) -> void:
	var pos: Array = e["pos"]
	var at := FighterView.sim_to_world(pos[0], 0, pos[2])
	var face := atan2(-at.x, -at.z)
	var brass := _plain("aqua_brass", Color(0.85, 0.62, 0.25), 0.6, 0.35)
	var out := Vector3(sin(face), 0, cos(face))
	_seg_box(at - out * 0.1 + Vector3(0, 0.45, 0), at - out * (DOME_R - at.length() + 0.4) + Vector3(0, 0.45, 0), 0.26, brass)
	if PropModels.has("aqua_valve"):
		var m := PropModels.fit("aqua_valve", Vector3(0, VALVE_H, 0))
		m.position = at
		m.rotation.y = face
		cur.add_child(m)
		var ms: Array = []
		PropModels.meshes(m, ms)
		if not ms.is_empty():
			var mi: MeshInstance3D = ms[0]
			var parts := _split_top(mi.mesh, 0.78)
			if not parts.is_empty():
				mi.mesh = parts[0]
				valve_wheel = Node3D.new()
				valve_wheel.position = parts[2]
				mi.add_child(valve_wheel)
				var w := MeshInstance3D.new()
				w.mesh = parts[1]
				w.position = -parts[2]
				valve_wheel.add_child(w)
	else:
		var red := _plain("aqua_valve", Color(0.9, 0.15, 0.12), 0.2, 0.4)
		_cyl(0.18, 0.22, VALVE_H - 0.2, at + Vector3(0, (VALVE_H - 0.2) / 2, 0), brass, Vector3.ZERO, 16)
		valve_wheel = Node3D.new()
		valve_wheel.position = at + Vector3(0, VALVE_H - 0.1, 0)
		cur.add_child(valve_wheel)
		var tm := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.42; tor.outer_radius = 0.55
		tm.mesh = tor
		tm.material_override = red
		valve_wheel.add_child(tm)
	valve_lamp = _glow(Color(0.3, 1.0, 0.4), 2.5, 1.0)
	var lamp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13; sm.height = 0.26
	lamp.mesh = sm
	lamp.material_override = valve_lamp
	lamp.position = at - out * 0.5 + Vector3(0, VALVE_H + 0.35, 0)
	cur.add_child(_flat(lamp))
	valve_light = OmniLight3D.new()
	valve_light.light_color = Color(0.3, 1.0, 0.4)
	valve_light.light_energy = 1.0
	valve_light.omni_range = 4.0
	valve_light.position = lamp.position + Vector3(0, 0.3, 0)
	add_child(valve_light)
	valve_ring_mat = _glow(Color(0.35, 1.0, 0.45), 2.0, 0.5)
	valve_ring = _ring(float(int(e.get("r", 600))) / 1000.0 + 0.55, 0.12, valve_ring_mat)
	valve_ring.position = at + Vector3(0, 0.03, 0)

## A one-surface model cut by height: [below, above (the top `frac` of its height up), the above part's middle]. The
## above part's middle (its triangles' average) is where it turns round.
func _split_top(mesh: Mesh, frac: float) -> Array:
	if mesh == null or mesh.get_surface_count() < 1: return []
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx.resize(v.size())
		for i in v.size(): idx[i] = i
	var ab := mesh.get_aabb()
	var cut := ab.position.y + ab.size.y * frac
	var lo := PackedInt32Array()
	var hi := PackedInt32Array()
	var sum := Vector3.ZERO
	for k in range(0, idx.size() - 2, 3):
		var c := (v[idx[k]] + v[idx[k + 1]] + v[idx[k + 2]]) / 3.0
		if c.y > cut:
			hi.append(idx[k]); hi.append(idx[k + 1]); hi.append(idx[k + 2])
			sum += c
		else:
			lo.append(idx[k]); lo.append(idx[k + 1]); lo.append(idx[k + 2])
	if lo.is_empty() or hi.is_empty(): return []
	var mid := sum / (hi.size() / 3)
	var mat := mesh.surface_get_material(0)
	var out: Array = []
	for part in [lo, hi]:
		var a2 := arr.duplicate()
		a2[Mesh.ARRAY_INDEX] = part
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
		am.surface_set_material(0, mat)
		out.append(am)
	out.append(Vector3(mid.x, mid.y, mid.z))
	return out

# ------------------------------------------------------------------ the flood
## The water sheet (a disc out to the dome, see-through, swirling with the current), hidden while the hall is dry; a
## ripple ring for each fighter wading.
func _water() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform float t = 0.0;
uniform float a = 0.0;
uniform float swirl = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 25.6;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float w1 = sin(ang * 7.0 + r * 0.9 - t * 1.6 * swirl - r * 0.15 * t * swirl);
	float w2 = sin(p.x * 1.3 + t * 1.1) * sin(p.y * 1.1 - t * 0.9);
	float s = w1 * 0.5 * swirl + w2 * 0.5;
	float foam = smoothstep(0.7, 0.95, s) * 0.7;
	vec3 deep = vec3(0.02, 0.32, 0.45);
	vec3 light = vec3(0.2, 0.62, 0.72);
	ALBEDO = mix(deep, light, 0.45 + 0.35 * s) + foam * 0.8;
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	ALPHA = a * (0.42 + 0.1 * s + foam * 0.5) * (1.0 - smoothstep(0.47, 0.5, length(UV - 0.5)));
}"""
	water_mat = ShaderMaterial.new()
	water_mat.shader = sh
	water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(DOME_R * 2 + 0.6, DOME_R * 2 + 0.6)
	water.mesh = pm
	water.material_override = water_mat
	water.visible = false
	add_child(_flat(water))
	var rm := _glow(Color(0.85, 1.0, 1.0), 1.0, 0.55)
	for k in 4:
		var prev := cur
		cur = self
		var r := _ring(0.62, 0.08, rm)
		cur = prev
		r.visible = false
		ripples.append(r)

# ------------------------------------------------------------------ life outside
## Schools of bright cartoon fish circling the dome (a body, a tail fin, a back fin, eyes), each its own colour.
func _fish() -> void:
	var cols := [Color(1.0, 0.55, 0.15), Color(1.0, 0.85, 0.2), Color(0.3, 0.6, 1.0), Color(0.95, 0.35, 0.55), Color(0.4, 0.9, 0.6), Color(0.7, 0.45, 1.0)]
	var eye := _plain("aqua_eye", Color(0.05, 0.05, 0.08), 0.0, 0.3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2424
	for school in 4:
		var radius := rng.randf_range(DOME_R + 3.0, DOME_R + 9.0)
		var height := rng.randf_range(2.5, 8.0)
		var speed := rng.randf_range(0.08, 0.16) * (1.0 if school % 2 == 0 else -1.0)
		var phase := rng.randf() * TAU
		var c: Color = cols[school % cols.size()]
		var body := _plain("aqua_fish_%d" % school, c, 0.0, 0.4)
		var fin := _plain("aqua_fin_%d" % school, c.lightened(0.25), 0.0, 0.5)
		var size := rng.randf_range(0.5, 1.0)
		for k in 7:
			var f := Node3D.new()
			add_child(f)
			var b := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.3; sm.height = 0.6; sm.radial_segments = 12; sm.rings = 6
			b.mesh = sm
			b.scale = Vector3(0.55, 0.75, 1.3) * size
			b.material_override = body
			f.add_child(b)
			var tail := MeshInstance3D.new()
			var pr := PrismMesh.new()
			pr.size = Vector3(0.5, 0.45, 0.06)
			tail.mesh = pr
			tail.material_override = fin
			tail.position = Vector3(0, 0, -0.45) * size
			tail.rotation = Vector3(0, PI / 2, PI / 2)   # (a vertical fin, its point toward the body)
			tail.scale = Vector3.ONE * size
			f.add_child(tail)
			for sx in [-1.0, 1.0]:
				var e := MeshInstance3D.new()
				var es := SphereMesh.new()
				es.radius = 0.045; es.height = 0.09
				e.mesh = es
				e.material_override = eye
				e.position = Vector3(sx * 0.14, 0.06, 0.24) * size
				f.add_child(e)
			fish.append([f, radius + rng.randf_range(-1.2, 1.2), height + rng.randf_range(-0.8, 0.8), speed, phase + k * 0.07 + rng.randf() * 0.05,
					rng.randf() * TAU])

## Shafts of sunlight slanting down through the sea: tall soft additive quads, outside the dome and a few faint ones
## over the hall, swaying.
func _sunbeams() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform float a = 0.12;
void fragment() {
	float edge = sin(UV.x * 3.14159);
	float fade = smoothstep(0.0, 0.35, UV.y) * smoothstep(1.0, 0.6, UV.y);
	ALBEDO = vec3(0.75, 1.0, 0.92) * edge * edge * fade * a;
}"""
	var rng := RandomNumberGenerator.new()
	rng.seed = 3131
	var cy := _camera_yaw()
	for k in 6:
		var inside := false   # (beams over the hall itself washed the fight out: outside only)
		var a := cy + PI + rng.randf_range(-1.6, 1.6)
		var r := rng.randf_range(2.0, 7.0) if inside else rng.randf_range(DOME_R + 2.0, DOME_R + 12.0)
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("a", 0.07 if inside else 0.16)
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(rng.randf_range(1.5, 3.0), 26.0)
		mi.mesh = qm
		mi.material_override = mat
		mi.position = Vector3(sin(a) * r, 11.0, cos(a) * r)
		mi.rotation = Vector3(0, cy, 0.32)
		add_child(_flat(mi))
		beams.append([mi, mat, rng.randf() * TAU, 0.07 if inside else 0.16])

# ------------------------------------------------------------------ every frame
func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	floor_caustic.set_shader_parameter("t", phase_t)
	if kelp_mat != null: kelp_mat.set_shader_parameter("t", phase_t)
	_update_water(s)
	_update_tanks(s)
	_update_geysers(s, delta)
	_update_clam(s)
	_update_valve(s, delta)
	for f in fish:
		var ang: float = f[4] + phase_t * f[3]
		var node: Node3D = f[0]
		node.position = Vector3(sin(ang) * f[1], f[2] + sin(phase_t * 0.7 + f[5]) * 0.3, cos(ang) * f[1])
		node.rotation.y = ang + (PI / 2 if f[3] > 0 else -PI / 2)
		node.rotation.z = sin(phase_t * 4.0 + f[5]) * 0.08
	for b in beams:
		(b[1] as ShaderMaterial).set_shader_parameter("a", b[3] * (0.7 + 0.3 * sin(phase_t * 0.5 + b[2])))

func _update_water(s: SimState) -> void:
	var lv := Stage.flood_level(s) / 1000.0
	var wy := Stage.water_y(s) / 1000.0
	water.visible = lv > 0.0
	if water.visible:
		water.position = Vector3(0, wy + 0.01, 0)
		water_mat.set_shader_parameter("t", phase_t)
		water_mat.set_shader_parameter("a", clampf(lv * 3.0, 0.0, 1.0))
		water_mat.set_shader_parameter("swirl", 1.0 if Stage.current_on(s) else 0.0)
	floor_caustic.set_shader_parameter("strength", 0.16 + 0.1 * lv)
	# ripples round anyone wading
	for k in ripples.size():
		var r: MeshInstance3D = ripples[k]
		var on := false
		if k < s.fighters.size() and lv > 0.15:
			var f: PackedInt32Array = s.fighters[k]
			if f[D.F_ACTIVE] == 1 and f[D.F_STATE] != D.S_KO and f[D.F_Y] < Stage.water_y(s) and f[D.F_Y] > Stage.water_y(s) - 2200:
				on = true
				r.position = FighterView.sim_to_world(f[D.F_X], Stage.water_y(s) + 15, f[D.F_Z])
				var w := 1.0 + 0.12 * sin(phase_t * 6.0 + k)
				r.scale = Vector3(w, 0.08, w)
		r.visible = on
	# the drains: jets while it rises, bubbles while it's full or draining
	var ws := Stage.water_state(s)
	for d in drains:
		(d[0] as CPUParticles3D).emitting = ws == 1 or ws == 2
		(d[1] as CPUParticles3D).emitting = ws == 3 or ws == 4

func _update_tanks(s: SimState) -> void:
	for t in tanks:
		var ti: int = t["obj"]
		var crk := Stage.tank_cracks(s, ti)
		var shown := 0 if crk == 0 else (2 if crk == 1 else (5 if crk == 2 else 9))
		if crk == 4: shown = 9
		var cr: Array = t["cracks"]
		for k in cr.size(): (cr[k] as Node3D).visible = k < shown
		(t["leak"] as CPUParticles3D).emitting = crk == 3
		# empty: frosted glass; filling again over its last 2 s
		var ov: StandardMaterial3D = t["overlay"]
		var a := 0.0
		if Sim.obj_state(s, ti) == 1:
			var left := Sim.obj_field(s, ti, D.O_TIMER)
			a = 0.72 * clampf(float(left) / 120.0, 0.0, 1.0)
		ov.albedo_color.a = a
		var last := Sim.obj_last(s, ti)
		if Sim.obj_state(s, ti) == 1 and last != int(t["last"]):
			t["last"] = last
			if s.frame - last < 20:
				(t["spray"] as CPUParticles3D).restart()
				(t["spray"] as CPUParticles3D).emitting = true
				t["at"] = phase_t
		elif Sim.obj_state(s, ti) == 0:
			t["last"] = last
		var age: float = phase_t - float(t["at"])
		var wave: MeshInstance3D = t["wave"]
		wave.visible = age >= 0.0 and age < 0.6
		if wave.visible:
			var reach: float = t["reach"]
			var rr := lerpf(1.3, reach, age / 0.6)
			wave.scale = Vector3(rr, 0.12, rr)
			(t["wave_mat"] as StandardMaterial3D).albedo_color.a = 0.85 * (1.0 - age / 0.6)

func _update_geysers(s: SimState, delta: float) -> void:
	for g in geysers:
		var st := Stage.geyser_state(s, g["e"])
		var ring: MeshInstance3D = g["ring"]
		var rm: StandardMaterial3D = g["ring_mat"]
		ring.visible = st == 1
		if st == 1: rm.albedo_color.a = 0.35 + 0.45 * (0.5 + 0.5 * sin(phase_t * 14.0))
		(g["bubbles"] as CPUParticles3D).emitting = st >= 1
		var want := SPOUT_H if st == 2 else 0.0
		var h: float = g["h"]
		h = move_toward(h, want, delta * (SPOUT_H * 10.0 if st == 2 else SPOUT_H * 3.0))
		g["h"] = h
		var col: MeshInstance3D = g["column"]
		col.visible = h > 0.05
		if col.visible:
			col.scale = Vector3(1, h, 1)
			col.position = (g["at"] as Vector3) + Vector3(0, h / 2, 0)
			var cm: ShaderMaterial = g["col_mat"]
			cm.set_shader_parameter("t", phase_t)
			cm.set_shader_parameter("a", clampf(h / 1.0, 0.0, 1.0))
		var top: CPUParticles3D = g["top"]
		top.position = (g["at"] as Vector3) + Vector3(0, h, 0)
		top.emitting = st == 2

func _update_clam(s: SimState) -> void:
	var ci := Stage.AQUA_CLAM
	var open := Stage.clam_open(s, ci) / 1000.0
	var cst := Stage.clam_state(s, ci)
	var shake := 0.0
	if cst == Stage.CL_WARN: shake = sin(phase_t * 55.0) * 2.5
	if clam_top != null: clam_top.rotation.z = -deg_to_rad(CLAM_SHUT_DEG * (1.0 - open) + shake * open)
	var glow := open * (0.75 + 0.25 * sin(phase_t * 3.0))
	if pearl_mat != null:
		pearl_mat.albedo_color.a = 0.55 * open
		pearl_mat.emission_energy_multiplier = 2.5 * glow
	pearl_light.light_energy = 2.2 * glow
	clam_ring.visible = cst == Stage.CL_WARN or cst == Stage.CL_SNAP
	if clam_ring.visible: clam_ring_mat.albedo_color.a = 0.45 + 0.45 * (0.5 + 0.5 * sin(phase_t * 18.0))
	if s.hazards == 1 and Stage.clam_t(s, ci) >= Stage.CLAM_GIVE_AT and Stage.clam_t(s, ci) < Stage.CLAM_GIVE_AT + 10:
		var cyc := s.stage_timer / Stage.CLAM_EVERY
		if cyc != last_give:
			last_give = cyc
			clam_puff.restart()
			clam_puff.emitting = true

func _update_valve(s: SimState, delta: float) -> void:
	var vi := Stage.AQUA_VALVE
	var cool := Sim.obj_field(s, vi, D.O_TIMER)
	var ws := Stage.water_state(s)
	var c := Color(0.3, 1.0, 0.4)
	var e := 2.5
	if ws != 0:
		c = Color(0.35, 0.65, 1.0); e = 2.0 + 2.0 * (0.5 + 0.5 * sin(phase_t * 10.0))
	elif cool > 0:
		c = Color(1.0, 0.25, 0.15); e = 1.6
	valve_lamp.albedo_color = c
	valve_lamp.emission = c
	valve_lamp.emission_energy_multiplier = e
	valve_light.light_color = c
	valve_light.light_energy = 0.5 + e * 0.3
	valve_ring.visible = ws == 0 and cool == 0
	valve_ring_mat.albedo_color.a = 0.3 + 0.25 * (0.5 + 0.5 * sin(phase_t * 3.0))
	# the wheel spins hard as it's turned (the gurgle), then eases off
	var ago := Stage.flood_ago(s)
	var spin := 0.0
	if ago >= 0 and ago < Stage.FLOOD_FULL_AT: spin = 14.0 * (1.0 - float(ago) / Stage.FLOOD_FULL_AT)
	valve_spin += spin * delta
	if valve_wheel != null: valve_wheel.rotation.y = valve_spin

## Camera shake: a tank bursting; the clam snapping shut on someone.
func shake(s: SimState) -> float:
	for ti in Stage.AQUA_TANKS:
		var l := Sim.obj_last(s, ti)
		if Sim.obj_state(s, ti) == 1 and l >= 0 and s.frame - l < 12: return 0.12 * (1.0 - float(s.frame - l) / 12.0)
	var cl := Sim.obj_last(s, Stage.AQUA_CLAM)
	if cl >= 0 and s.frame - cl < 8 and Sim.obj_field(s, Stage.AQUA_CLAM, D.O_OWNER) > 0: return 0.08
	return 0.0
