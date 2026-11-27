## The Brass Colossus, drawn from primitives and posed from SimState.boss every frame (view only).
## Faces Boss.B_FACE (local -Z forward). Wind-ups are telegraphed: the foot lifts for the stomp,
## the arm-beam rises for the sweep, the furnace grate and eye flare before the steam, the mortar
## on its back glows before a barrage. It flashes white when hit and topples when beaten.
class_name BossView
extends Node3D

var body: Node3D           # everything above the legs (turns with the facing)
var leg_l: Node3D
var leg_r: Node3D
var beam_pivot: Node3D     # the sweeping arm-beam (world yaw follows the sweep angle)
var beam: Node3D
var eye_mat: StandardMaterial3D
var grate_mat: StandardMaterial3D
var mortar_mat: StandardMaterial3D
var flash_mats: Array = []
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D
var ring2: MeshInstance3D   # Overdrive's echo shockwave (Arcade Remix)
var steam: CPUParticles3D
var smoke: CPUParticles3D
var dead_t := 0.0
const STAND_Y := 1.5   # it stands on the clock's plinth

func _mat(c: Color, metal := 0.9, rough := 0.35, emit := Color.BLACK, e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = e
	flash_mats.append(m)
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = size
	mi.mesh = b; mi.material_override = m; mi.position = pos; mi.rotation = rot
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO, sides := 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new(); c.top_radius = rt; c.bottom_radius = rb; c.height = h; c.radial_segments = sides
	mi.mesh = c; mi.material_override = m; mi.position = pos; mi.rotation = rot
	parent.add_child(mi)
	return mi

func _sphere(parent: Node3D, r: float, pos: Vector3, m: Material, squash := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0 * squash
	mi.mesh = s; mi.material_override = m; mi.position = pos
	parent.add_child(mi)
	return mi

func build() -> void:
	var brass := _mat(Color(0.78, 0.56, 0.24), 1.0, 0.3)
	var dark := _mat(Color(0.18, 0.16, 0.15), 0.9, 0.45)
	var copper := _mat(Color(0.62, 0.32, 0.2), 1.0, 0.35)
	eye_mat = _mat(Color(1, 0.3, 0.1), 0.0, 0.3, Color(1.0, 0.25, 0.08), 3.0)
	grate_mat = _mat(Color(1, 0.5, 0.15), 0.0, 0.5, Color(1.0, 0.45, 0.1), 1.5)
	mortar_mat = _mat(Color(0.2, 0.2, 0.22), 0.9, 0.4, Color(1.0, 0.5, 0.15), 0.0)
	# legs (pistons and big feet) under a pelvis
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.75, 0, 0)
		add_child(leg)
		_box(leg, Vector3(1.0, 0.45, 1.5), Vector3(0, 0.22, -0.15), dark)                  # foot
		_cyl(leg, 0.32, 0.38, 2.1, Vector3(0, 1.4, 0), brass)                             # shin
		_sphere(leg, 0.42, Vector3(0, 2.45, 0), copper)                                   # knee / hip joint
		if side < 0: leg_l = leg
		else: leg_r = leg
	body = Node3D.new()
	add_child(body)
	_box(body, Vector3(2.2, 0.6, 1.4), Vector3(0, 2.7, 0), dark)                          # pelvis
	_cyl(body, 1.35, 1.45, 2.7, Vector3(0, 4.1, 0), brass, Vector3.ZERO, 28)              # boiler torso
	for y in [3.0, 4.1, 5.2]:
		_cyl(body, 1.48, 1.48, 0.12, Vector3(0, y, 0), copper, Vector3.ZERO, 28)          # riveted bands
	_box(body, Vector3(1.2, 0.9, 0.12), Vector3(0, 3.7, -1.42), grate_mat)               # furnace grate
	for k in 4:
		_box(body, Vector3(1.25, 0.06, 0.16), Vector3(0, 3.35 + k * 0.23, -1.47), dark)
	_sphere(body, 0.85, Vector3(0, 5.85, 0), brass, 0.85)                                 # domed head
	_cyl(body, 0.32, 0.32, 0.18, Vector3(0, 5.95, -0.78), dark, Vector3(PI / 2, 0, 0))    # eye socket
	_sphere(body, 0.24, Vector3(0, 5.95, -0.86), eye_mat)                                 # the eye
	for side in [-1, 1]:
		_cyl(body, 0.18, 0.22, 1.6, Vector3(side * 0.6, 6.0, 0.9), dark)                 # chimneys
		_sphere(body, 0.5, Vector3(side * 1.65, 4.95, 0), copper)                         # shoulders
		_cyl(body, 0.26, 0.3, 1.9, Vector3(side * 1.85, 3.9, 0), brass, Vector3(0, 0, side * 0.15))   # arms
		_sphere(body, 0.48, Vector3(side * 2.0, 2.85, -0.1), dark)                        # fists
	_cyl(body, 0.32, 0.4, 0.9, Vector3(0, 5.6, 1.05), mortar_mat, Vector3(-0.5, 0, 0))     # back mortar
	# the sweeping arm-beam (separate, so it can swing round independently of the facing)
	beam_pivot = Node3D.new()
	add_child(beam_pivot)
	beam = Node3D.new()
	beam_pivot.add_child(beam)
	_box(beam, Vector3(0.7, 0.6, 4.4), Vector3(0, 0, -3.4), copper)
	_box(beam, Vector3(1.2, 0.9, 0.8), Vector3(0, 0, -5.5), dark)                         # the hammer end
	beam_pivot.visible = false
	# stomp shockwave ring
	ring = MeshInstance3D.new()
	var tor := TorusMesh.new(); tor.inner_radius = 0.9; tor.outer_radius = 1.0; tor.rings = 64
	ring.mesh = tor
	ring_mat = StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.85, 0.5, 0.7)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = ring_mat
	ring.visible = false
	add_child(ring)
	ring2 = ring.duplicate()
	var r2_mat := ring_mat.duplicate() as StandardMaterial3D
	r2_mat.albedo_color = Color(1.0, 0.45, 0.25, 0.7)   # (hotter: the Overdrive echo)
	ring2.material_override = r2_mat
	add_child(ring2)
	steam = _particles(Vector3(0, 0.3, 0), 2.0, 160, Color(1, 1, 1, 0.8))
	smoke = _particles(Vector3(0, 6.8, 0.9), 0.3, 40, Color(0.35, 0.33, 0.32, 0.7))
	smoke.emitting = true
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 2.0
	smoke.lifetime = 2.0

func _particles(pos: Vector3, radius: float, amount: int, col: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount
	p.lifetime = 0.9
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 50.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, 0.5, 0)
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.6
	var qm := QuadMesh.new(); qm.size = Vector2(0.6, 0.6)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.vertex_color_use_as_albedo = true
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	sm.albedo_texture = gt
	qm.material = sm
	p.mesh = qm
	var ramp := Gradient.new(); ramp.set_color(0, col); ramp.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = ramp
	add_child(p)
	return p

func update(s: SimState, t: float, delta: float) -> void:
	if not Boss.active(s):
		visible = false
		return
	visible = true
	var b := s.boss
	var st: int = b[Boss.B_STATE]
	var yaw := FighterView.face_to_yaw(b[Boss.B_FACE])
	var tm: int = b[Boss.B_TIMER]
	# facing (legs and body together, except while dying)
	rotation.y = lerp_angle(rotation.y, yaw, 0.25)
	# stomp: right foot lifts during the wind-up, slams down
	var lift := 0.0
	if st == Boss.BS_STOMP_WIND:
		lift = clampf(1.0 - float(tm) / 40.0, 0.0, 1.0) * 1.3
	leg_r.position.y = lift
	body.rotation.z = -lift * 0.06
	# sweep beam
	beam_pivot.visible = st == Boss.BS_SWEEP_WIND or st == Boss.BS_SWEEP
	if beam_pivot.visible:
		beam_pivot.global_rotation.y = FighterView.face_to_yaw(Boss.sweep_angle(s) if st == Boss.BS_SWEEP else (b[Boss.B_FACE] - 1024) & FX.ANG_MASK)
		beam_pivot.position.y = (0.6 if st == Boss.BS_SWEEP else lerpf(4.0, 0.6, clampf(1.0 - float(tm) / Boss.SWEEP_WIND, 0.0, 1.0))) - STAND_Y
		beam.rotation.x = 0.0 if st == Boss.BS_SWEEP else lerpf(1.0, 0.0, clampf(1.0 - float(tm) / Boss.SWEEP_WIND, 0.0, 1.0))
	# steam vent
	steam.emitting = st == Boss.BS_VENT or (st == Boss.BS_VENT_WIND and tm < 25)
	steam.initial_velocity_max = 9.0 if st == Boss.BS_VENT else 3.0
	grate_mat.emission_energy_multiplier = 1.5 + (5.0 * (0.5 + 0.5 * sin(t * 30.0)) if st == Boss.BS_VENT_WIND else 0.0) + (8.0 if st == Boss.BS_VENT else 0.0)
	# eye flares on every wind-up; mortar glows before a barrage
	var winding := st in [Boss.BS_STOMP_WIND, Boss.BS_SWEEP_WIND, Boss.BS_VENT_WIND]
	eye_mat.emission_energy_multiplier = 3.0 + (6.0 * (0.5 + 0.5 * sin(t * 25.0)) if winding else 0.0)
	mortar_mat.emission_energy_multiplier = 4.0 if st == Boss.BS_BARRAGE else 0.0
	# shockwave
	_show_ring(ring, Boss.stomp_radius(s))
	_show_ring(ring2, Boss.stomp_radius2(s))
	# hit flash
	var fl: float = b[Boss.B_FLASH] / 8.0
	for m in flash_mats:
		if m == eye_mat or m == grate_mat or m == mortar_mat: continue
		m.emission = Color(1, 0.9, 0.7)
		m.emission_energy_multiplier = fl * 0.35
	# beaten: topple backwards and sink
	if st == Boss.BS_DEAD:
		dead_t += delta
		var k := clampf(dead_t / 2.0, 0.0, 1.0)
		body.rotation.x = k * k * 1.3
		position.y = STAND_Y - k * k * 1.5
		smoke.emitting = false
	else:
		dead_t = 0.0
		body.rotation.x = 0.0
		position.y = STAND_Y
		smoke.emitting = true

## A shockwave ring at radius rr mm (0: hidden), fading as it spreads.
func _show_ring(rg: MeshInstance3D, rr: int) -> void:
	rg.visible = rr > 0
	if not rg.visible: return
	var r := rr / 1000.0
	rg.global_rotation = Vector3.ZERO
	rg.scale = Vector3(r, 0.25, r)
	rg.global_position = Vector3(0, 0.15, 0)
	(rg.material_override as StandardMaterial3D).albedo_color.a = 0.8 * (1.0 - float(rr - Boss.STOMP_R0) / (Boss.STOMP_R1 - Boss.STOMP_R0))
