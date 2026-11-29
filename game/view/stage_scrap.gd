## Scrapjaw Yard: a cartoon junkyard at sunset. Everything that collides comes from the sim layout
## (Stage.LAYOUTS[PH_SCRAP]); this file dresses it and animates it: the riveted steel-plate yard (scrap_floor) with a
## hazard-striped edge, junk heaps round it (tall tyre stacks, crushed cars and barrels on the far sides, low tyres and a
## fence on the near ones so the camera sees in), the conveyor (a scrolling chevron belt on rollers, into the crusher's
## mouth), the hydraulic crusher ("scrap_crusher": its press plate drops on Stage.crush_down; through the warning its
## stripes flash, a beacon spins and steam hisses out), the two junk cars ("scrap_junkcar" on their blocks), the blue
## control booth ("scrap_controls"; its lamp green while free, blue while someone runs the crane, red while it cools
## down), and the magnet crane: "scrap_crane" beyond the +Z edge slews to face its magnet; a yellow lattice jib reaches
## from its boom out over the magnet, a trolley and a cable drop to the red electromagnet (code-built: it glides, lowers,
## crackles and glows while it switches on, its ring on the floor under it while it hunts; sparks while it holds).
class_name StageScrap
extends StageSkyhook

const HALF := 8.5
const CRANE_H := 9.5             # the crane model's height (m)
const JIB_TIP := Vector3(0.0, 0.9, 0.36)   # where its boom ends, as fractions of [width, height, depth] from its foot (+Z: the boom's way)
const MAG_R_VIEW := 0.8          # the magnet disc's radius (m)
const PARK_LIFT := 1.8           # parked, it hangs this much higher than the sim's cruising height (out of the way)
const PRESS_UP := 3.0            # the press plate's underside when up (m) ...
const PRESS_DOWN := 0.25         # ... and on the bed

var belt_mat: ShaderMaterial
var belt_offset := 0.0
var press: Node3D
var stripe_mats: Array = []      # the crusher's warning stripes (glow while it hisses)
var beacon: Node3D
var beacon_light: OmniLight3D
var steam: Array = []            # CPUParticles3D at the crusher's rams
var crane: Node3D
var crane_dir := Vector3(0, 0, 1)
var jib: Node3D
var trolley: Node3D
var cable: MeshInstance3D
var magnet: Node3D
var mag_glow: StandardMaterial3D
var mag_light: OmniLight3D
var mag_sparks: CPUParticles3D
var ring: Node3D
var ring_mat: StandardMaterial3D
var ring_shadow: StandardMaterial3D
var booth_lamp: StandardMaterial3D
var booth_light: OmniLight3D
var booth_ring: MeshInstance3D
var booth_ring_mat: StandardMaterial3D
var welder: CPUParticles3D
var mag_group: Dictionary = {}
var mag_pos := Vector3.ZERO      # (smoothed between ticks)
var mag_seen := false
var park_k := 1.0                # 1 while it hangs parked (lifted PARK_LIFT), easing to 0 as it sets off

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_SCRAP]
	_scrap_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_yard()
	_conveyor(lay["conveyor"])
	_crusher()
	_cars(lay["plats"])
	_booth(lay["objs"][Stage.SCRAP_BOOTH])
	_junk_walls()
	_poles(lay["poles"])
	_hatches(lay.get("hatches", []))
	_crane()
	_magnet()
	_background()
	cur = self

## Sunset: a low orange sun from the near left (long shadows across the plates; the fighters' faces catch it), a
## purple-blue fill from the far side, a warm haze (CartoonLook keeps these lights for a SUNSET stage and puts the
## painted sky in: sky_11).
func _scrap_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.42, 0.3, 0.62)
	ps.sky_horizon_color = Color(1.0, 0.62, 0.34)
	ps.ground_horizon_color = Color(0.8, 0.5, 0.35)
	ps.ground_bottom_color = Color(0.35, 0.25, 0.22)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.ssao_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(1.0, 0.7, 0.48)
	e.fog_density = 0.008
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-27, -38, 0)
	sun.light_color = Color(1.0, 0.7, 0.42)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_opacity = 0.8
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 150, 0)
	fill.light_color = Color(0.58, 0.55, 0.95)
	fill.light_energy = 0.4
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

func _flat(m: MeshInstance3D) -> MeshInstance3D:
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## A cylinder from a to b (world), radius r, under parent.
func _seg(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material, sides := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r; cm.bottom_radius = r
	cm.height = maxf(a.distance_to(b), 0.001)
	cm.radial_segments = sides
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	_orient(mi, a, b)
	return mi

func _orient(mi: Node3D, a: Vector3, b: Vector3) -> void:
	var mid := (a + b) / 2
	var dir := (b - a).normalized()
	if dir.length() < 0.5 or absf(dir.dot(Vector3.UP)) > 0.999:
		mi.transform = Transform3D(Basis.IDENTITY, mid)
	else:
		var axis := Vector3.UP.cross(dir).normalized()
		mi.transform = Transform3D(Basis(axis, acos(clampf(Vector3.UP.dot(dir), -1.0, 1.0))), mid)

## A sim box [x0, x1, z0, z1] as world [x0, x1, z0, z1] (world z runs the other way).
func _wbox(p: Array) -> Array:
	return [p[0] / 1000.0, p[1] / 1000.0, -p[3] / 1000.0, -p[2] / 1000.0]

# ------------------------------------------------------------------ the yard
## The riveted steel plates over the arena, packed dirt and gravel round it, a yellow-and-black striped kerb along its
## edge, oil stains and a few loose bolts.
func _yard() -> void:
	var plates := _plain("scrap_floor", Color(0.45, 0.48, 0.55), 0.3, 0.7)
	var dirt := _plain("scrap_dirt", Color(0.55, 0.4, 0.3), 0.0, 1.0)
	var stripe := _plain("hazard", Color(0.95, 0.75, 0.1), 0.0, 0.7)
	_box(Vector3(HALF * 2, 0.3, HALF * 2), Vector3(0, -0.15, 0), plates)
	_box(Vector3(90, 0.3, 90), Vector3(0, -0.17, 0), dirt)
	for side in 4:
		var along := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0, 0.01, sgn * (HALF + 0.18)) if along else Vector3(sgn * (HALF + 0.18), 0.01, 0)
		_flat(_box(Vector3(HALF * 2 + 0.72, 0.06, 0.36) if along else Vector3(0.36, 0.06, HALF * 2 + 0.72), pos, stripe))
	var oil := _glow(Color(0.05, 0.05, 0.07), 0.0, 0.55)
	oil.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	oil.roughness = 0.15
	var rng := RandomNumberGenerator.new()
	rng.seed = 1111
	for k in 7:
		var x := rng.randf_range(-7.5, 7.5)
		var z := rng.randf_range(-7.5, 7.5)
		if absf(z) < 1.6 and x > -4.0: continue   # (not on the belt)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = rng.randf_range(0.35, 0.8); cm.bottom_radius = cm.top_radius; cm.height = 0.01; cm.radial_segments = 20
		mi.mesh = cm
		mi.material_override = oil
		mi.position = Vector3(x, 0.006, z)
		mi.scale = Vector3(1, 1, rng.randf_range(0.5, 0.9))
		mi.rotation.y = rng.randf() * TAU
		cur.add_child(_flat(mi))

# ------------------------------------------------------------------ the conveyor
## The belt: a scrolling chevron strip (toward +X, into the crusher's mouth) in a dark steel bed with side rails and a
## fat roller at its far-from-the-crusher end; small rollers show between the rails' supports.
func _conveyor(c: Array) -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform float offset = 0.0;
uniform float len = 11.9;
void fragment() {
	float u = UV.x * len - offset;
	float v = abs(UV.y - 0.5) * 2.0;
	float chev = fract(u * 0.7 - v * 0.35);
	float stripe = step(0.8, chev);
	float slat = step(0.9, fract(u * 2.5));
	vec3 rubber = vec3(0.09, 0.085, 0.09);
	ALBEDO = mix(rubber, vec3(1.0, 0.62, 0.12), stripe * 0.9) * (1.0 - slat * 0.45);
	ROUGHNESS = 0.8 - stripe * 0.3;
	METALLIC = 0.0;
}"""
	var steel := _plain("scrap_steel", Color(0.36, 0.38, 0.42), 0.8, 0.4)
	var dark := _plain("scrap_beltbed", Color(0.05, 0.05, 0.06), 0.2, 0.9)
	var x0: float = c[0] / 1000.0
	var x1: float = c[1] / 1000.0
	var z0: float = -c[3] / 1000.0
	var z1: float = -c[2] / 1000.0
	var w := x1 - x0
	var d := z1 - z0
	var mid := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
	_flat(_box(Vector3(w + 0.4, 0.02, d + 0.3), mid + Vector3(0, 0.004, 0), dark))
	belt_mat = ShaderMaterial.new()
	belt_mat.shader = sh
	belt_mat.set_shader_parameter("len", w)
	var strip := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d - 0.08)
	strip.mesh = pm
	strip.material_override = belt_mat
	strip.position = mid + Vector3(0, 0.018, 0)
	cur.add_child(_flat(strip))
	var rail_end := Stage.CRUSH_BOX[0] / 1000.0 - 0.1   # (the rails stop at the crusher's mouth)
	for zz in [z0 - 0.07, z1 + 0.07]:
		_box(Vector3(rail_end - x0 + 0.3, 0.14, 0.12), Vector3((x0 - 0.3 + rail_end) / 2, 0.07, zz), steel)
		for k in int((rail_end - x0) / 1.5) + 1:   # roller ends showing along the rails
			_cyl(0.07, 0.07, 0.04, Vector3(x0 + 0.4 + k * 1.5, 0.09, zz + (0.07 if zz > 0 else -0.07)), steel, Vector3(PI / 2, 0, 0), 10)
	_cyl(0.2, 0.2, d + 0.1, Vector3(x0 - 0.12, 0.05, mid.z), steel, Vector3(PI / 2, 0, 0), 16)   # the end roller
	# a yellow-and-black kerb plate where it starts
	var stripe := _plain("hazard", Color(0.95, 0.75, 0.1), 0.0, 0.7)
	_flat(_box(Vector3(0.3, 0.03, d + 0.3), Vector3(x0 - 0.45, 0.015, mid.z), stripe))

# ------------------------------------------------------------------ the crusher
## The crusher model at the +X edge, its mouth facing -X over the belt's end; a code-built press plate (orange, striped
## edge) on two chrome rams inside the mouth that drops onto the bed; warning stripes up the mouth's sides and across
## its lip and a striped floor plate in it (they glow and flash through the warning), a beacon on top, steam from the
## rams.
func _crusher() -> void:
	var cb: Array = Stage.CRUSH_BOX
	var mx0: float = cb[0] / 1000.0
	var cz := 0.0
	var width := 4.4
	var h := 6.8
	var depth := HALF - mx0 + 0.25
	if PropModels.has("scrap_crusher"):
		var m := PropModels.fit("scrap_crusher", Vector3(width, 0, 0))
		m.position = Vector3(HALF - depth / 2 + 0.05, 0, cz)
		m.rotation.y = -PI / 2
		cur.add_child(m)
	else:
		var orange := _plain("scrap_orange", Color(0.95, 0.45, 0.1), 0.2, 0.6)
		for sz in [-1.0, 1.0]:
			_box(Vector3(depth, h, 0.8), Vector3(HALF - depth / 2, h / 2, sz * 1.7), orange)
		_box(Vector3(depth, 1.4, width), Vector3(HALF - depth / 2, h - 0.7, 0), orange)
	var orange2 := _plain("scrap_press", Color(0.95, 0.5, 0.12), 0.25, 0.55)
	var chrome := _plain("scrap_chrome", Color(0.85, 0.87, 0.9), 0.9, 0.2)
	var mw: float = (cb[3] - cb[2]) / 1000.0 - 0.15
	press = Node3D.new()
	press.position = Vector3((mx0 + HALF) / 2, PRESS_UP, cz)
	cur.add_child(press)
	var plate := _box(Vector3(HALF - mx0 - 0.1, 0.45, mw), Vector3(0, 0.225, 0), orange2)
	plate.reparent(press, false)
	var lip_mat: StandardMaterial3D = _plain("hazard", Color(0.95, 0.75, 0.1), 0.0, 0.7).duplicate()
	lip_mat.emission_enabled = true
	lip_mat.emission = Color(1.0, 0.45, 0.1)
	lip_mat.emission_energy_multiplier = 0.0
	stripe_mats.append(lip_mat)
	var lip := _box(Vector3(0.06, 0.45, mw), Vector3(-(HALF - mx0 - 0.1) / 2 - 0.03, 0.225, 0), lip_mat)
	lip.reparent(press, false)
	for sz in [-0.6, 0.6]:   # the rams (long: they slide up into the frame)
		var ram := _cyl(0.16, 0.16, 2.6, Vector3(0, 1.7, sz * mw / 2), chrome, Vector3.ZERO, 14)
		ram.reparent(press, false)
	# warning stripes: up both sides of the mouth and across its top, a striped plate on its floor
	for sz in [-1.0, 1.0]:
		var m2: StandardMaterial3D = lip_mat
		_box(Vector3(0.1, 3.2, 0.24), Vector3(mx0 - 0.05, 1.6, sz * (cb[3] / 1000.0 + 0.1)), m2)
	_flat(_box(Vector3(HALF - mx0, 0.02, 0.22), Vector3((mx0 + HALF) / 2, 0.03, (cb[3] / 1000.0) - 0.08), lip_mat))
	_flat(_box(Vector3(HALF - mx0, 0.02, 0.22), Vector3((mx0 + HALF) / 2, 0.03, (cb[2] / 1000.0) + 0.08), lip_mat))
	_flat(_box(Vector3(0.3, 0.02, mw), Vector3(mx0 + 0.12, 0.03, cz), lip_mat))
	# the beacon on top
	beacon = Node3D.new()
	beacon.position = Vector3(HALF - depth / 2, h + 0.05, -1.4)
	cur.add_child(beacon)
	var red := _plain("scrap_beacon", Color(1.0, 0.2, 0.1), 0.0, 0.3, Color(1.0, 0.25, 0.1), 1.5)
	_cyl(0.22, 0.25, 0.4, Vector3(0, 0.2, 0), red).reparent(beacon, false)
	beacon_light = OmniLight3D.new()
	beacon_light.light_color = Color(1.0, 0.35, 0.15)
	beacon_light.light_energy = 0.0
	beacon_light.omni_range = 9.0
	beacon_light.position = Vector3(-1.5, -1.0, 1.4)
	beacon.add_child(beacon_light)
	# steam from the rams
	for sz in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.amount = 26
		p.lifetime = 1.2
		p.emitting = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.2
		p.direction = Vector3(-0.6, 0.6, sz * 0.5)
		p.spread = 25.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.0
		p.gravity = Vector3(0, 0.8, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.2
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0.7))
		ramp.set_color(1, Color(1, 0.95, 0.9, 0.0))
		p.color_ramp = ramp
		p.mesh = _puff_mesh()
		p.position = Vector3(mx0 + 0.1, PRESS_UP + 0.9, sz * (mw / 2 + 0.2))
		add_child(p)
		steam.append(p)

## A soft round puff (steam, dust): a camera-facing quad with a radial fade.
func _puff_mesh() -> QuadMesh:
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
	qm.size = Vector2(0.6, 0.6)
	qm.material = m
	return qm

# ------------------------------------------------------------------ the cars, the booth
## Each junk car: the model filling its three blocks (boot, roof, bonnet), its nose the way the layout says.
func _cars(plats: Array) -> void:
	var noses := [0.0, PI]   # car A's nose toward +X, car B's toward -X
	var paint := [Color(0.2, 0.75, 0.75), Color(0.85, 0.35, 0.25)]
	for c in Stage.SCRAP_CARS.size():
		var ks: Array = Stage.SCRAP_CARS[c]
		var a: Array = _wbox(plats[ks[0]])
		var b: Array = _wbox(plats[ks[2]])
		var x0: float = minf(a[0], b[0])
		var x1: float = maxf(a[1], b[1])
		var z0: float = a[2]
		var z1: float = a[3]
		var top: float = plats[ks[1]][4] / 1000.0
		var at := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		if PropModels.has("scrap_junkcar"):
			var m := PropModels.fit("scrap_junkcar", Vector3(x1 - x0 + 0.1, top, z1 - z0))
			m.position = at
			m.rotation.y = noses[c]
			cur.add_child(m)
		else:
			var body := _plain("scrap_car%d" % c, paint[c], 0.3, 0.5)
			_box(Vector3(x1 - x0, 0.9, z1 - z0), at + Vector3(0, 0.45, 0), body)
			_box(Vector3((x1 - x0) / 2, top - 0.9, z1 - z0 - 0.2), at + Vector3(0, (top + 0.9) / 2, 0), body)

## The control booth: the model on the booth's block, its panel toward the yard's middle; a lamp over it (green: free,
## blue: someone has the crane, red: cooling down) and a ring on the floor round it while it's free.
func _booth(_e: Dictionary) -> void:
	var p: Array = Stage.LAYOUTS[Stage.PH_SCRAP]["plats"][Stage.SCRAP_BOOTH_PLAT]
	var b := _wbox(p)
	var at := Vector3((b[0] + b[1]) / 2, 0, (b[2] + b[3]) / 2)
	var top: float = p[4] / 1000.0
	var face := atan2(-at.x, -at.z)
	if PropModels.has("scrap_controls"):
		var m := PropModels.fit("scrap_controls", Vector3(b[1] - b[0] + 0.1, top + 0.3, b[3] - b[2]))
		m.position = at
		m.rotation.y = face
		cur.add_child(m)
	else:
		var blue := _plain("scrap_booth", Color(0.15, 0.4, 0.9), 0.2, 0.5)
		_box(Vector3(b[1] - b[0], top, b[3] - b[2]), at + Vector3(0, top / 2, 0), blue)
	booth_lamp = _glow(Color(0.3, 1.0, 0.4), 2.5, 1.0)
	var lamp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14; sm.height = 0.28
	lamp.mesh = sm
	lamp.material_override = booth_lamp
	lamp.position = at + Vector3(0, top + 0.55, 0)
	cur.add_child(_flat(lamp))
	booth_light = OmniLight3D.new()
	booth_light.light_color = Color(0.3, 1.0, 0.4)
	booth_light.light_energy = 1.2
	booth_light.omni_range = 4.0
	booth_light.position = at + Vector3(0, top + 0.8, 0)
	add_child(booth_light)
	booth_ring_mat = _glow(Color(0.35, 1.0, 0.45), 2.0, 0.5)
	booth_ring = MeshInstance3D.new()
	var tr := TorusMesh.new()
	tr.inner_radius = 1.55; tr.outer_radius = 1.7
	tr.rings = 40
	booth_ring.mesh = tr
	booth_ring.scale = Vector3(1, 0.1, 1)
	booth_ring.position = at + Vector3(0, 0.02, 0)
	booth_ring.material_override = booth_ring_mat
	cur.add_child(_flat(booth_ring))

# ------------------------------------------------------------------ the junk round the yard
## Tall heaps on the far sides (+X past the crusher, +Z behind the crane's side): stacked tyres, crushed car blocks,
## barrels, a junk car or two lying on top; low tyre piles and a chain-link fence on the near sides (the camera's).
func _junk_walls() -> void:
	var tyre := _plain("scrap_tyre", Color(0.1, 0.1, 0.11), 0.0, 0.85)
	var hub := _plain("scrap_hub", Color(0.7, 0.7, 0.72), 0.7, 0.35)
	var cols := [Color(0.85, 0.3, 0.25), Color(0.25, 0.6, 0.8), Color(0.95, 0.75, 0.25), Color(0.4, 0.7, 0.35), Color(0.75, 0.45, 0.8), Color(0.9, 0.55, 0.25)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1212
	# the far +X side (behind the crusher): heaps either side of it
	for k in 9:
		var z := -7.6 + k * 1.9
		if absf(z) < 2.6: continue
		_heap(Vector3(HALF + 1.6 + rng.randf_range(0.0, 0.8), 0, z), rng.randf_range(2.6, 4.6), rng, cols, tyre, hub)
	# the far side (world -Z, sim +Z): heaps, leaving the crane's spot clear-ish
	for k in 10:
		var x := -8.0 + k * 1.8
		_heap(Vector3(x, 0, -HALF - 1.6 - rng.randf_range(0.0, 0.8)), rng.randf_range(2.2, 4.2), rng, cols, tyre, hub)
	for x in [-9.6, 6.0]:   # junk cars lying up on the heaps
		if PropModels.has("scrap_junkcar"):
			var m := PropModels.fit("scrap_junkcar", Vector3(3.2, 0, 0))
			m.position = Vector3(x, 2.4, -HALF - 2.6)
			m.rotation = Vector3(0.25, rng.randf_range(-0.6, 0.6), 0.15)
			cur.add_child(m)
	if PropModels.has("scrap_junkcar"):
		var m2 := PropModels.fit("scrap_junkcar", Vector3(3.2, 0, 0))
		m2.position = Vector3(HALF + 2.4, 3.0, 5.8)
		m2.rotation = Vector3(-0.2, PI / 2 + 0.3, 0.2)
		cur.add_child(m2)
	# the near sides: low tyre piles and a fence
	var mesh_mat := _fence_mat()
	var post := _plain("scrap_post", Color(0.5, 0.52, 0.55), 0.6, 0.4)
	for side in 2:
		for k in 9:
			var u := -8.0 + k * 2.0
			var at := Vector3(-HALF - 0.9, 0, u) if side == 0 else Vector3(u, 0, HALF + 0.9)
			if rng.randf() < 0.55:
				for j in rng.randi_range(1, 3):
					_tyre(at + Vector3(rng.randf_range(-0.2, 0.2), 0.14 + j * 0.27, rng.randf_range(-0.2, 0.2)), tyre, hub, Vector3.ZERO)
		var fence := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(HALF * 2 + 2.0, 1.1)
		fence.mesh = qm
		fence.material_override = mesh_mat
		fence.position = Vector3(-HALF - 1.6, 0.55, 0) if side == 0 else Vector3(0, 0.55, HALF + 1.6)
		fence.rotation.y = PI / 2 if side == 0 else 0.0
		cur.add_child(_flat(fence))
		for k in 10:
			var u2 := -HALF - 1.0 + k * (HALF * 2 + 2.0) / 9.0
			_cyl(0.04, 0.04, 1.2, (Vector3(-HALF - 1.6, 0.6, u2) if side == 0 else Vector3(u2, 0.6, HALF + 1.6)), post, Vector3.ZERO, 6)

## One junk heap: a mound of crushed car blocks and barrels with tyres piled on and round it, about `h` tall.
func _heap(at: Vector3, h: float, rng: RandomNumberGenerator, cols: Array, tyre: Material, hub: Material) -> void:
	var dirt := _plain("scrap_mound", Color(0.42, 0.33, 0.28), 0.0, 1.0)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.6; sm.height = 2.0 * h * 0.6
	sm.radial_segments = 12; sm.rings = 6
	mi.mesh = sm
	mi.material_override = dirt
	mi.position = at + Vector3(0, h * 0.1, 0)
	cur.add_child(mi)
	for j in 5:
		var s := rng.randf_range(0.6, 1.1)
		var c: Color = cols[rng.randi() % cols.size()]
		var m := _plain("scrap_block_%d" % (rng.randi() % cols.size()), c, 0.3, 0.55)
		_box(Vector3(s * 1.4, s * 0.8, s), at + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.3, h * 0.75), rng.randf_range(-1.0, 1.0)), m,
				Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4)))
	for j in 3:
		var br := _plain("scrap_barrel", Color(0.25, 0.45, 0.75) if j % 2 == 0 else Color(0.8, 0.3, 0.2), 0.4, 0.5)
		_cyl(0.32, 0.32, 0.9, at + Vector3(rng.randf_range(-1.2, 1.2), 0.45 + rng.randf_range(0.0, h * 0.4), rng.randf_range(-1.2, 1.2)), br,
				Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5)), 12)
	for j in rng.randi_range(3, 6):
		_tyre(at + Vector3(rng.randf_range(-1.3, 1.3), rng.randf_range(0.2, h * 0.9), rng.randf_range(-1.3, 1.3)), tyre, hub,
				Vector3(rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(-1.2, 1.2)))

func _tyre(at: Vector3, tyre: Material, hub: Material, rot: Vector3) -> void:
	var t := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.24; tm.outer_radius = 0.48
	tm.rings = 16; tm.ring_segments = 8
	t.mesh = tm
	t.material_override = tyre
	t.position = at
	t.rotation = rot
	t.scale = Vector3(1, 1.4, 1)
	cur.add_child(t)
	var h := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.22; cm.bottom_radius = 0.22; cm.height = 0.12; cm.radial_segments = 12
	h.mesh = cm
	h.material_override = hub
	t.add_child(h)

## A chain-link fence: a generated diamond mesh with alpha scissor (the yard shows through).
func _fence_mat() -> StandardMaterial3D:
	if mats.has("scrap_fence"): return mats["scrap_fence"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 64:
		for x in 64:
			var a := (x + y) % 32
			var b := (x - y + 64) % 32
			if a < 2 or b < 2: img.set_pixel(x, y, Color(0.72, 0.74, 0.78, 1))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.metallic = 0.6
	m.roughness = 0.4
	m.uv1_scale = Vector3(18.0, 1.1, 1)
	m.set_meta("painted", true)
	mats["scrap_fence"] = m
	return m

## Far off: more heaps, a water tower and a chimney or two against the sunset; a welder's sparks spitting now and then
## up on the far heap.
func _background() -> void:
	var dark := _plain("scrap_far", Color(0.35, 0.25, 0.3), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1313
	for k in 12:
		var t := float(k) / 11.0
		var p := Vector3(-14.0 + 30.0 * t, -0.5, -18.0 - rng.randf_range(0, 5)) if k % 2 == 0 else Vector3(16.0 + rng.randf_range(0, 5), -0.5, 14.0 - 30.0 * t)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rng.randf_range(3.5, 6.0); sm.height = sm.radius * 1.3
		sm.radial_segments = 12; sm.rings = 6
		mi.mesh = sm
		mi.material_override = dark
		mi.position = p
		cur.add_child(mi)
	var steel := _plain("scrap_tower", Color(0.45, 0.35, 0.35), 0.5, 0.6)
	var tw := Vector3(19.0, 0, -15.0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_cyl(0.15, 0.15, 9.0, tw + Vector3(sx * 1.2, 4.5, sz * 1.2), steel, Vector3.ZERO, 6)
	_cyl(2.0, 2.0, 2.4, tw + Vector3(0, 10.2, 0), steel, Vector3.ZERO, 16)
	_cyl(0.0, 2.2, 1.0, tw + Vector3(0, 11.9, 0), steel, Vector3.ZERO, 16)
	welder = CPUParticles3D.new()
	welder.amount = 40
	welder.lifetime = 0.6
	welder.explosiveness = 0.8
	welder.one_shot = true
	welder.emitting = false
	welder.direction = Vector3(0, 1, 0)
	welder.spread = 70.0
	welder.initial_velocity_min = 2.0
	welder.initial_velocity_max = 5.0
	welder.gravity = Vector3(0, -9.8, 0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.95, 0.6, 1))
	ramp.set_color(1, Color(1.0, 0.45, 0.1, 0))
	welder.color_ramp = ramp
	welder.mesh = _spark_mesh()
	welder.position = Vector3(HALF + 2.0, 3.6, -5.0)
	add_child(welder)

func _spark_mesh() -> QuadMesh:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(1.0, 0.8, 0.4)
	m.emission_energy_multiplier = 2.0
	m.set_meta("painted", true)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.06, 0.06)
	qm.material = m
	return qm

# ------------------------------------------------------------------ the crane and its magnet
## The crane model beyond the +Z edge (it turns to face its magnet), a yellow lattice jib from its boom out over the
## magnet, a trolley on the jib's end and the cable down from it.
func _crane() -> void:
	var base := FighterView.sim_to_world(Stage.CRANE_BASE[0], 0, Stage.CRANE_BASE[1])
	crane = Node3D.new()
	crane.position = base
	add_child(crane)
	var plinth := _plain("scrap_plinth", Color(0.62, 0.6, 0.58), 0.0, 0.95)
	_cyl(3.2, 3.4, 0.6, base + Vector3(0, 0.3, 0), plinth, Vector3.ZERO, 20)
	if PropModels.has("scrap_crane"):
		var m := PropModels.fit("scrap_crane", Vector3(0, CRANE_H, 0))
		m.position = Vector3(0, 0.6, 0)
		crane.add_child(m)
	var yellow := _plain("scrap_jib", Color(1.0, 0.78, 0.12), 0.2, 0.5)
	jib = Node3D.new()
	add_child(jib)
	var lattice := _lattice_mat()
	for k in 2:   # the two side frames (lattice) ...
		var side := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.02, 0.8, 1.0)
		side.mesh = bm
		side.material_override = lattice
		side.position = Vector3(-0.3 if k == 0 else 0.3, 0, 0.5)
		jib.add_child(side)
	for y in [-0.4, 0.4]:   # ... and its four chords
		for x in [-0.3, 0.3]:
			var ch := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.09, 0.09, 1.0)
			ch.mesh = cm
			ch.material_override = yellow
			ch.position = Vector3(x, y, 0.5)
			jib.add_child(ch)
	trolley = Node3D.new()
	add_child(trolley)
	var grey := _plain("scrap_trolley", Color(0.3, 0.32, 0.36), 0.6, 0.45)
	_box(Vector3(0.9, 0.35, 0.9), Vector3(0, -0.6, 0), grey).reparent(trolley, false)
	for sx in [-0.35, 0.35]:
		_cyl(0.12, 0.12, 0.1, Vector3(sx, -0.42, 0.3), grey, Vector3(0, 0, PI / 2), 10).reparent(trolley, false)
		_cyl(0.12, 0.12, 0.1, Vector3(sx, -0.42, -0.3), grey, Vector3(0, 0, PI / 2), 10).reparent(trolley, false)
	var steel := _plain("scrap_cable", Color(0.18, 0.18, 0.2), 0.7, 0.4)
	cable = MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.045; cc.bottom_radius = 0.045; cc.height = 1.0; cc.radial_segments = 6
	cable.mesh = cc
	cable.material_override = steel
	add_child(cable)

func _lattice_mat() -> StandardMaterial3D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 64:
		for x in 64:
			var on := absi(x - y) < 4 or absi(x + y - 63) < 4 or x < 4 or x > 59
			if on: img.set_pixel(x, y, Color(1.0, 0.78, 0.12, 1))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 0.8
	m.roughness = 0.5
	m.set_meta("painted", true)
	return m

## The electromagnet: a fat red disc with a striped band, a grey cap, chains up to a ring; a glowing underside, a light
## and sparks while it's on; its ring and shadow on whatever is under it.
func _magnet() -> void:
	magnet = Node3D.new()
	add_child(magnet)
	var red := _plain("scrap_magnet", Color(0.9, 0.15, 0.12), 0.3, 0.45)
	var cap := _plain("scrap_magcap", Color(0.25, 0.25, 0.28), 0.6, 0.4)
	var band := _plain("hazard", Color(0.95, 0.75, 0.1), 0.0, 0.7)
	var geo: Array = []
	geo.append(_cyl(MAG_R_VIEW, MAG_R_VIEW, 0.42, Vector3(0, 0.21, 0), red, Vector3.ZERO, 28, magnet))
	geo.append(_cyl(MAG_R_VIEW + 0.02, MAG_R_VIEW + 0.02, 0.14, Vector3(0, 0.26, 0), band, Vector3.ZERO, 28, magnet))
	geo.append(_cyl(0.42, 0.55, 0.28, Vector3(0, 0.56, 0), cap, Vector3.ZERO, 16, magnet))
	var chain_mat := _plain("scrap_chain", Color(0.35, 0.35, 0.38), 0.7, 0.4)
	for k in 3:
		var ang := k * TAU / 3.0
		geo.append(_seg(magnet, Vector3(cos(ang) * 0.6, 0.42, sin(ang) * 0.6), Vector3(0, 1.25, 0), 0.035, chain_mat))
	var ringtop := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.08; tor.outer_radius = 0.16
	ringtop.mesh = tor
	ringtop.material_override = chain_mat
	ringtop.position = Vector3(0, 1.32, 0)
	ringtop.rotation.x = PI / 2
	magnet.add_child(ringtop)
	geo.append(ringtop)
	mag_glow = _glow(Color(0.5, 0.8, 1.0), 0.0, 0.0)
	var under := MeshInstance3D.new()
	var uc := CylinderMesh.new()
	uc.top_radius = MAG_R_VIEW - 0.05; uc.bottom_radius = MAG_R_VIEW - 0.05; uc.height = 0.02; uc.radial_segments = 28
	under.mesh = uc
	under.material_override = mag_glow
	under.position = Vector3(0, -0.005, 0)
	magnet.add_child(_flat(under))
	mag_light = OmniLight3D.new()
	mag_light.light_color = Color(0.55, 0.8, 1.0)
	mag_light.light_energy = 0.0
	mag_light.omni_range = 5.0
	mag_light.position = Vector3(0, -0.6, 0)
	magnet.add_child(mag_light)
	mag_sparks = CPUParticles3D.new()
	mag_sparks.amount = 36
	mag_sparks.lifetime = 0.35
	mag_sparks.emitting = false
	mag_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	mag_sparks.emission_ring_axis = Vector3.UP
	mag_sparks.emission_ring_radius = MAG_R_VIEW
	mag_sparks.emission_ring_inner_radius = MAG_R_VIEW * 0.6
	mag_sparks.emission_ring_height = 0.05
	mag_sparks.direction = Vector3(0, -1, 0)
	mag_sparks.spread = 80.0
	mag_sparks.initial_velocity_min = 1.0
	mag_sparks.initial_velocity_max = 3.0
	mag_sparks.gravity = Vector3(0, -4.0, 0)
	var sr := Gradient.new()
	sr.set_color(0, Color(0.8, 0.95, 1.0, 1))
	sr.set_color(1, Color(0.4, 0.6, 1.0, 0))
	mag_sparks.color_ramp = sr
	mag_sparks.mesh = _spark_mesh()
	mag_sparks.position = Vector3(0, -0.02, 0)
	magnet.add_child(mag_sparks)
	# the ring on the floor under it
	ring = Node3D.new()
	add_child(ring)
	ring_shadow = _glow(Color(0.12, 0.02, 0.0), 0.0, 0.0)
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = Stage.MAG_R / 1000.0; dm.bottom_radius = dm.top_radius; dm.height = 0.01; dm.radial_segments = 40
	disc.mesh = dm
	disc.material_override = ring_shadow
	ring.add_child(_flat(disc))
	ring_mat = _glow(Color(1.0, 0.25, 0.15), 2.6, 0.0)
	var hoop := MeshInstance3D.new()
	var ht := TorusMesh.new()
	ht.inner_radius = Stage.MAG_R / 1000.0 - 0.12; ht.outer_radius = Stage.MAG_R / 1000.0 + 0.04
	ht.rings = 40
	hoop.mesh = ht
	hoop.scale = Vector3(1, 0.12, 1)
	hoop.position = Vector3(0, 0.01, 0)
	hoop.material_override = ring_mat
	ring.add_child(_flat(hoop))
	ring.visible = false
	# up over the fight it can come between the camera and someone: fade it then (update_occlusion)
	mag_group = {"pos": Vector3.ZERO, "mats": [], "fade": 1.0, "node": magnet, "geo": geo}
	pole_groups.append(mag_group)

# ------------------------------------------------------------------ every frame
func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	_update_belt(s, delta)
	_update_crusher(s)
	_update_booth(s)
	_update_crane(s, delta)
	if welder != null and not welder.emitting and fmod(phase_t, 5.3) < delta: welder.emitting = true

func _update_belt(s: SimState, delta: float) -> void:
	if belt_mat == null: return
	var v := Stage.CONV_SPEED if s.hazards == 1 else 0
	belt_offset += v * 60.0 / 1000.0 * delta
	belt_mat.set_shader_parameter("offset", belt_offset)

func _update_crusher(s: SimState) -> void:
	var down := Stage.crush_down(s) / 1000.0
	if press != null: press.position.y = lerpf(PRESS_UP, PRESS_DOWN, down)
	var st := Stage.crush_state(s)
	var warn := st == 1 or st == 2
	var pulse := 0.5 + 0.5 * sin(phase_t * (14.0 if st == 1 else 24.0))
	for m in stripe_mats:
		(m as StandardMaterial3D).emission_energy_multiplier = (0.6 + 2.2 * pulse) if warn else 0.0
	if beacon != null:
		beacon.rotation.y += 0.25 if warn else 0.0
		beacon_light.light_energy = (1.5 + 2.5 * pulse) if warn else 0.0
	for p in steam:
		(p as CPUParticles3D).emitting = warn or (st == 3 and s.stage_timer % Stage.CRUSH_EVERY < Stage.CRUSH_HIT_AT + 20)

func _update_booth(s: SimState) -> void:
	if booth_lamp == null: return
	var op := Sim.crane_operator(s, Stage.SCRAP_MAGNET)
	var cool := Sim.obj_field(s, Stage.SCRAP_BOOTH, D.O_TIMER)
	var c := Color(0.3, 1.0, 0.4)
	var e := 2.5
	if op >= 0:
		c = Color(0.35, 0.65, 1.0); e = 2.0 + 2.0 * (0.5 + 0.5 * sin(phase_t * 10.0))
	elif cool > 0:
		c = Color(1.0, 0.25, 0.15); e = 1.6
	booth_lamp.albedo_color = c
	booth_lamp.emission = c
	booth_lamp.emission_energy_multiplier = e
	booth_light.light_color = c
	booth_light.light_energy = 0.6 + e * 0.3
	booth_ring.visible = op < 0 and cool == 0
	booth_ring_mat.albedo_color.a = 0.3 + 0.25 * (0.5 + 0.5 * sin(phase_t * 3.0))

func _update_crane(s: SimState, delta: float) -> void:
	if magnet == null or Sim.obj_kind(s, Stage.SCRAP_MAGNET) != D.OBJ_CRANE: return
	var mi := Stage.SCRAP_MAGNET
	var xz: Array = Stage.crane_xz(s, mi)
	var want := FighterView.sim_to_world(xz[0], Stage.crane_y(s, mi), xz[1])
	mag_pos = want if not mag_seen else mag_pos.lerp(want, minf(1.0, delta * 20.0))
	mag_seen = true
	var mode := Sim.obj_state(s, mi)
	var t := Sim.obj_field(s, mi, D.O_TIMER)
	var sway := Vector3(sin(phase_t * 0.9) * 0.05, 0, cos(phase_t * 0.7) * 0.05) if mode == Stage.CR_PARK else Vector3.ZERO
	var held := false
	for f in s.fighters:
		if f[D.F_ACTIVE] == 1 and f[D.F_STATE] == D.S_MAGNET and f[D.F_POLE] == mi: held = true
	park_k = move_toward(park_k, 1.0 if mode == Stage.CR_PARK else 0.0, delta * 1.5)
	magnet.position = mag_pos + sway + Vector3(0, PARK_LIFT * smoothstep(0.0, 1.0, park_k), 0)
	mag_group["pos"] = magnet.position
	# the crane turns to face it; the jib runs from its boom's end out over it; the trolley and cable above it
	var base := crane.position
	var flat := Vector3(magnet.position.x - base.x, 0, magnet.position.z - base.z)
	if flat.length() > 0.5:
		var yaw := atan2(flat.x, flat.z)
		crane.rotation.y = lerp_angle(crane.rotation.y, yaw, minf(1.0, delta * 6.0))
	var fwd := Vector3(sin(crane.rotation.y), 0, cos(crane.rotation.y))
	var depth := CRANE_H * 1.06
	var tip := base + Vector3(0, 0.6 + CRANE_H * JIB_TIP.y, 0) + fwd * depth * JIB_TIP.z
	var over := Vector3(magnet.position.x, tip.y, magnet.position.z)
	var span := tip.distance_to(over)
	if span > 0.05:
		jib.visible = true
		var bs := Basis.looking_at(over - tip, Vector3.UP, true)
		bs.z = bs.z * span   # (stretched along its length)
		jib.transform = Transform3D(bs, tip)
	else:
		jib.visible = false
	trolley.position = over
	trolley.rotation.y = crane.rotation.y
	var top := magnet.position + Vector3(0, 1.35, 0)
	var bottom_of_trolley := over + Vector3(0, -0.78, 0)
	_orient(cable, bottom_of_trolley, top)
	cable.scale = Vector3(1, maxf(bottom_of_trolley.distance_to(top), 0.01), 1)
	# on: crackling (charging), holding (lifting / carrying)
	var on := mode == Stage.CR_CHARGE or ((mode == Stage.CR_LIFT or mode == Stage.CR_CARRY) and held)
	var k := 0.0
	if mode == Stage.CR_CHARGE: k = clampf(float(t) / float(Stage.MAG_CHARGE), 0.0, 1.0)
	elif on: k = 1.0
	var flick := 0.75 + 0.25 * sin(phase_t * 47.0) * sin(phase_t * 31.0)
	mag_glow.albedo_color.a = k * 0.9
	mag_glow.emission_energy_multiplier = (1.0 + 3.0 * k) * flick if on else 0.0
	mag_light.light_energy = 3.0 * k * flick if on else 0.0
	mag_sparks.emitting = on
	# the ring under it: hunting (a thin, slow pulse), crackling (bright, fast; the shadow darkening)
	var ground := maxi(Stage.surface_below(s, xz[0], xz[1], 99999), 0) / 1000.0
	ring.position = Vector3(magnet.position.x, ground + 0.025, magnet.position.z)
	ring.visible = mode == Stage.CR_HUNT or mode == Stage.CR_CHARGE
	if ring.visible:
		if mode == Stage.CR_CHARGE:
			var p := 0.5 + 0.5 * sin(phase_t * 22.0)
			ring_mat.albedo_color = Color(1.0, 0.2, 0.12, 0.6 + 0.4 * p)
			ring_mat.emission = Color(1.0, 0.25, 0.12)
			ring_shadow.albedo_color.a = 0.2 + 0.35 * k
		else:
			var p2 := 0.5 + 0.5 * sin(phase_t * 6.0)
			ring_mat.albedo_color = Color(1.0, 0.6, 0.15, 0.35 + 0.3 * p2)
			ring_mat.emission = Color(1.0, 0.55, 0.15)
			ring_shadow.albedo_color.a = 0.12

## Camera shake: the press hitting the bed; the magnet's clang as it grabs.
func shake(s: SimState) -> float:
	var t := s.stage_timer % Stage.CRUSH_EVERY
	if Stage.crush_state(s) == 3 and t < Stage.CRUSH_HIT_AT + 12: return 0.16 * (1.0 - float(t - Stage.CRUSH_HIT_AT) / 12.0)
	if Sim.obj_state(s, Stage.SCRAP_MAGNET) == Stage.CR_LIFT and Sim.obj_field(s, Stage.SCRAP_MAGNET, D.O_TIMER) < 5: return 0.05
	return 0.0
