## Frostpeak Observatory: an iced-over courtyard on a mountain top in front of a domed observatory.
## Everything that collides comes from the sim layout (Stage.LAYOUTS[PH_FROST]); this file dresses
## it and animates the icicles (Stage.icicle_state / icicle_spots): three rings (five in the blizzard), then the icicles
## dropping from high above. The courtyard floor is sheet ice (Stage.on_ice): glossy and reflective.
## Reuses the Skyhook's lamp posts, crates, walkways and hatches and the Clocktower's stone texture.
## (2026-11-28) Icy lamp models on the poles; the snowball cannon by the courtyard's south edge (_snow_cannon;
## Stage.cannon_state).
class_name StageFrost
extends StageClock

# The snowball cannon (2026-11-28; Stage.cannon_state): sc_* (names no other class uses).
var sc_turn: Node3D             # turns with the barrel (the model on its turntable)
var sc_gun: Node3D              # (the model: kicks back as it fires)
var sc_aim: Node3D              # the aim line's pivot (on the ice)
var sc_line: MeshInstance3D     # the aim line: from the muzzle to the snowballs' reach
var sc_line_mat: ShaderMaterial
var sc_balls: Array = []        # a MeshInstance3D per snowball
var sc_splats: Array = []       # a CPUParticles3D per snowball (its splat)
var sc_puff: CPUParticles3D     # snow blown out of the muzzle as it fires
var sc_ready: MeshInstance3D    # round it while it can be hit
var sc_last_pos: Array = []     # where each snowball was last drawn (its splat goes there)
var sc_spent := 0               # the spent bits last drawn (a new bit: a splat)
var sc_fired := 0               # the snowballs already puffed out this volley
var sc_vol := -1                # the volley those are for (its hit's frame)

const FL_H := 6.0               # the frost lamp model on the poles (an 8.2 m post stretched it)
const FL_R := 0.2
const SC_H := 1.3               # the cannon model's height (m), on its turntable
const SC_DECK := 0.14           # the turntable's top

var rings: Array = []      # [MeshInstance3D ring, StandardMaterial3D]
var icicles: Array = []    # MeshInstance3D cones
var snow: CPUParticles3D
var storm: CPUParticles3D   # the blizzard's snow
var _storm := -1.0          # how far the weather has closed in, 0..1 (last applied)
var _clear := {}            # the clear-weather values it is mixed from

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_FROST]
	var half: float = lay["half"] / 1000.0
	_cold_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_courtyard(half)
	_poles(lay["poles"], "frost_lamp", FL_H, FL_R)   # (2026-11-28: the observatory's own icy lamps)
	_frost_blocks(lay["plats"].slice(0, Stage.FROST_CANNON_PLAT))   # (the cannon's block: the model, below)
	_hatches(lay.get("hatches", []))
	_observatory(half)
	_mountains(half)
	_icicle_markers()
	_snowfall(half)
	_snow_cannon()
	cur = self

# ------------------------------------------------------------------- the snowball cannon (2026-11-28)
## The cannon (PropModels "frost_cannon": a hand-cranked snow cannon on runners, its muzzle down -Z) on a round wooden
## turntable over its block (Stage.FROST_CANNON_PLAT), turning with the barrel (Stage.cannon_yaw); its aim line on the ice
## (red and yellow stripes from the muzzle to the snowballs' reach) while it aims, flashing once it holds; the snowballs
## flying down the line, a puff at the muzzle as each one goes, a splat where each one stops; a green ring round it while
## it can be hit.
func _snow_cannon() -> void:
	var p: Array = Stage.LAYOUTS[Stage.PH_FROST]["plats"][Stage.FROST_CANNON_PLAT]
	var at := FighterView.sim_to_world(Stage.CANNON_AT[0], 0, Stage.CANNON_AT[1])
	var w: float = (p[1] - p[0]) / 1000.0
	var wood := _plain("sc_wood", Color(0.52, 0.34, 0.2), 0.0, 0.85)
	var iron := _plain("sc_iron", Color(0.3, 0.34, 0.4), 0.6, 0.5)
	var snow_m := _plain("frost_snow", Color(0.92, 0.95, 0.98), 0.0, 0.85)
	_cyl(w * 0.62, w * 0.68, SC_DECK, at + Vector3(0, SC_DECK / 2, 0), wood, Vector3.ZERO, 28)
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = w * 0.6; tor.outer_radius = w * 0.72; tor.rings = 36
	rim.mesh = tor
	rim.material_override = iron
	rim.scale = Vector3(1, 0.4, 1)
	rim.position = at + Vector3(0, SC_DECK - 0.02, 0)
	cur.add_child(rim)
	for k in 7:   # snow heaped round its foot
		var a := k * TAU / 7.0 + 0.3
		var heap := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.32; sm.height = 0.64; sm.radial_segments = 10; sm.rings = 5
		heap.mesh = sm
		heap.material_override = snow_m
		heap.scale = Vector3(1.0, 0.35, 0.8)
		heap.position = at + Vector3(sin(a) * w * 0.74, 0.03, cos(a) * w * 0.74)
		cur.add_child(heap)
	sc_turn = Node3D.new()
	sc_turn.position = at + Vector3(0, SC_DECK, 0)
	cur.add_child(sc_turn)
	sc_gun = Node3D.new()
	sc_turn.add_child(sc_gun)
	if PropModels.has("frost_cannon"):
		sc_gun.add_child(PropModels.fit("frost_cannon", Vector3(0, SC_H, 0)))
	else:
		var blue := _plain("sc_blue", Color(0.2, 0.45, 0.9), 0.2, 0.5)
		_cyl(0.32, 0.36, 1.3, Vector3(0, 0.7, -0.2), blue, Vector3(PI / 2, 0, 0), 20, sc_gun)
		_cyl(0.4, 0.25, 0.5, Vector3(0, 1.15, 0.2), blue, Vector3.ZERO, 16, sc_gun)
	# the aim line on the ice (a pivot turning with the barrel; the line runs out along its -Z)
	var ln := Stage.SNOW_SPEED * Stage.SNOW_FLIGHT / 1000.0
	var lw := 2.0 * (Stage.SNOW_R + 300) / 1000.0
	sc_aim = Node3D.new()
	sc_aim.position = at + Vector3(0, 0.032, 0)
	cur.add_child(sc_aim)
	sc_line_mat = _stripe_mat()
	sc_line_mat.set_shader_parameter("col", Color(0.95, 0.2, 0.15, 1.0))
	sc_line_mat.set_shader_parameter("reps", ln * 1.1)
	var keep := cur
	cur = sc_aim
	sc_line = _flat_rect(Vector3(0, 0, -(Stage.SNOW_MUZZLE / 1000.0 + ln / 2.0)), lw, ln, sc_line_mat, false)
	cur = keep
	sc_line.visible = false
	# the snowballs and their splats
	var ball_m := _plain("sc_ball", Color(0.96, 0.98, 1.0), 0.0, 0.7, Color(0.75, 0.85, 1.0), 0.25)
	for k in Stage.CANNON_SHOTS:
		var b := MeshInstance3D.new()
		var bs := SphereMesh.new()
		bs.radius = Stage.SNOW_R / 1000.0 * 1.25; bs.height = Stage.SNOW_R / 400.0; bs.radial_segments = 14; bs.rings = 7   # (a little big: they read on the ice)
		b.mesh = bs
		b.material_override = ball_m
		b.visible = false
		cur.add_child(b)
		sc_balls.append(b)
		sc_last_pos.append(Vector3.ZERO)
		var sp := _snow_burst(18, 0.55, 2.6)
		cur.add_child(sp)
		sc_splats.append(sp)
	sc_puff = _snow_burst(22, 0.5, 2.0)
	sc_puff.direction = Vector3(0, 0.3, -1)
	sc_puff.spread = 25.0
	sc_turn.add_child(sc_puff)
	sc_ready = _dk_ring(w * 0.72 + 0.45, 0.12, _dk_glow(Color(0.35, 1.0, 0.45), 2.0, 0.7))
	sc_ready.position = at + Vector3(0, 0.03, 0)

## A one-shot puff of snow (restart() to fire it).
func _snow_burst(amount: int, life: float, speed: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = false
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 75.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var qm := QuadMesh.new()
	qm.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.set_meta("painted", true)
	qm.material = m
	p.mesh = qm
	return p

## The cannon each frame: turned with the sim's barrel; its aim line while it aims (stripes running out along it, faster
## and brighter once it holds) and faintly while it fires; each snowball where the sim has it, a puff as it leaves the
## muzzle and a splat where it stops; a little kick at each shot; the ready ring.
func _sc_update(s: SimState) -> void:
	if sc_turn == null: return
	var st := Stage.cannon_state(s)
	var a := Stage.cannon_ago(s)
	var yaw := Stage.cannon_yaw(s)
	var wy := -yaw * TAU / 4096.0
	sc_turn.rotation.y = wy
	sc_aim.rotation.y = wy
	var vol := s.frame - a if a >= 0 else -1
	if vol != sc_vol:
		sc_vol = vol
		sc_fired = 0
		sc_spent = 0
	var last_shot := Stage.CANNON_AIM + (Stage.CANNON_SHOTS - 1) * Stage.CANNON_GAP
	sc_line.visible = st == 1 or (st == 2 and a <= last_shot + 6)
	if sc_line.visible:
		var hold := st == 1 and a >= Stage.CANNON_TRACK
		var aa := 0.3
		if st == 1: aa = (0.75 + 0.25 * sin(phase_t * 30.0)) if hold else (0.5 + 0.2 * sin(phase_t * 12.0))
		sc_line_mat.set_shader_parameter("a", aa)
		sc_line_mat.set_shader_parameter("t", phase_t * (2.0 if hold else 1.0))
		sc_line_mat.set_shader_parameter("dir", 1.0)
	var kick := 0.0
	if st == 2 and a <= last_shot + 8:
		var since := (a - Stage.CANNON_AIM) % Stage.CANNON_GAP
		if since < 8 and a - Stage.CANNON_AIM < Stage.CANNON_SHOTS * Stage.CANNON_GAP: kick = 1.0 - since / 8.0
	sc_gun.position = Vector3(0, 0, 0.18 * kick)
	var at := FighterView.sim_to_world(Stage.CANNON_AT[0], Stage.SNOW_Y, Stage.CANNON_AT[1])
	var fwd := Vector3(sin(yaw * TAU / 4096.0), 0, -cos(yaw * TAU / 4096.0))
	for k in Stage.CANNON_SHOTS:
		var b: MeshInstance3D = sc_balls[k]
		var d := Stage.snow_d(k, a) if st == 2 else -1
		var spent := Stage.snow_spent(s, k) and st == 2
		b.visible = d >= 0 and not spent
		if b.visible:
			b.position = at + fwd * (d / 1000.0)
			sc_last_pos[k] = b.position
			if (sc_fired >> k) & 1 == 0:
				sc_fired |= 1 << k
				sc_puff.position = Vector3(0, Stage.SNOW_Y / 1000.0 - SC_DECK, -Stage.SNOW_MUZZLE / 1000.0 + 0.2)
				sc_puff.restart()
		if spent and (sc_spent >> k) & 1 == 0:
			sc_spent |= 1 << k
			var sp: CPUParticles3D = sc_splats[k]
			sp.position = sc_last_pos[k] if sc_last_pos[k] != Vector3.ZERO else at + fwd * (Stage.SNOW_MUZZLE / 1000.0)
			sp.restart()
	sc_ready.visible = st == 0 and Sim.obj_field(s, Stage.FROST_CANNON, D.O_TIMER) == 0 and not Stage.cannon_locked(s)

func _cold_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.25, 0.42, 0.72)
	ps.sky_horizon_color = Color(0.78, 0.86, 0.95)
	ps.ground_horizon_color = Color(0.8, 0.86, 0.92)
	ps.ground_bottom_color = Color(0.6, 0.66, 0.72)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 0.9
	e.glow_enabled = true
	e.glow_intensity = 0.35
	e.glow_hdr_threshold = 1.4
	e.ssao_enabled = true
	e.ssr_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(0.82, 0.88, 0.96)
	e.fog_density = 0.003
	e.fog_aerial_perspective = 0.6
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, 150, 0)
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.shadow_blur = 1.3
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-40, -30, 0)
	fill.light_color = Color(0.6, 0.72, 1.0)
	fill.light_energy = 0.45
	add_child(fill)

## Snow all round; the courtyard is sheet ice with a few cracks, inside a snow-capped stone kerb.
func _courtyard(half: float) -> void:
	var snow_m := _plain("frost_snow", Color(0.92, 0.95, 0.98), 0.0, 0.85)
	var ice := _plain("frost_ice", Color(0.76, 0.87, 0.95), 0.15, 0.08)
	var crack := _plain("frost_crack", Color(0.85, 0.95, 1.0), 0.0, 0.3)
	var stone := _pbr("frost_stone", "slab", 2.4, 0.0, Color(0.72, 0.76, 0.82))
	_box(Vector3(half * 2 + 90, 0.5, half * 2 + 90), Vector3(0, -0.27, 0), snow_m)
	_box(Vector3(half * 2, 0.06, half * 2), Vector3(0, -0.02, 0), ice)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	for k in 26:
		var c := _box(Vector3(rng.randf_range(0.8, 3.0), 0.012, 0.035), Vector3(rng.randf_range(-half + 1, half - 1), 0.012, rng.randf_range(-half + 1, half - 1)), crack)
		c.rotation.y = rng.randf() * TAU
	# a great snowflake inlaid in the ice, in front of the plinth
	_floor_emblem("emblem_frost", 5.8, Vector3(0, 0.024, 1.8))
	for side in 4:
		var along := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0, 0.15, sgn * (half + 0.4)) if along else Vector3(sgn * (half + 0.4), 0.15, 0)
		_box(Vector3(half * 2 + 1.6, 0.3, 0.8) if along else Vector3(0.8, 0.3, half * 2 + 1.6), pos, stone)
		_box(Vector3(half * 2 + 1.6, 0.1, 0.9) if along else Vector3(0.9, 0.1, half * 2 + 1.6), pos + Vector3(0, 0.2, 0), snow_m)

## Stone plinth with a brass compass rose; the crate stacks and walkways get snow on top.
func _frost_blocks(plats: Array) -> void:
	var rest := []
	var stone := _pbr("frost_stone", "slab", 2.4, 0.0, Color(0.72, 0.76, 0.82))
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var snow_m := _plain("frost_snow", Color(0.92, 0.95, 0.98), 0.0, 0.85)
	for p in plats:
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		if p[5] == 1 and absf(c.x) < 0.1:
			_box(Vector3(w, top, d), c + Vector3(0, top / 2, 0), stone)
			_box(Vector3(w + 0.1, 0.14, d + 0.1), c + Vector3(0, top - 0.07, 0), stone)
			_cyl(0.8, 0.8, 0.03, c + Vector3(0, top + 0.015, 0), brass, Vector3.ZERO, 32)
			for k in 8:   # compass rose points
				var a := k * TAU / 8.0
				var ln := 1.0 if k % 2 == 0 else 0.6
				var pt := _box(Vector3(0.1, 0.035, ln), c + Vector3(sin(a) * (0.8 + ln / 2), top + 0.017, cos(a) * (0.8 + ln / 2)), brass)
				pt.rotation.y = a
		else:
			rest.append(p)
			# a cap of snow on top of each (the sim top stays where it is: it's only 4 cm)
			if p[5] == 1:
				_box(Vector3(w - 0.05, 0.04, d - 0.05), c + Vector3(0, top + 0.02, 0), snow_m)
	_platforms(rest)

## The observatory on the far side: a stone drum, a copper dome with an open slit and the telescope
## poking out, icicles along the eaves; low snowy walls on the near sides.
const TURRET_H := 4.8   # the lookout turret in the far corner, and the telescope on it, in metres
const SCOPE_H := 3.8
const WALL_BAY_ASPECT := 1024.0 / 688.0   # wall_frost.png, width over height

func _observatory(half: float) -> void:
	var yaw := Sim.input_yaw * TAU / 4096.0
	var away := Vector3(sin(yaw), 0, -cos(yaw))
	var stone := _pbr("frost_wall", "slab", 2.0, 0.0, Color(0.78, 0.8, 0.86))
	var copper := _plain("frost_dome", Color(0.32, 0.55, 0.5), 0.7, 0.4)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var dark := _plain("frost_dark", Color(0.05, 0.06, 0.08), 0.0, 1.0)
	var ice_m := _plain("frost_icicle", Color(0.8, 0.92, 1.0), 0.1, 0.05)
	var snow_m := _plain("frost_snow", Color(0.92, 0.95, 0.98), 0.0, 0.85)
	var window := _plain("frost_window", Color(0.55, 0.45, 0.3), 0.0, 0.3, Color(1.0, 0.7, 0.35), 0.8)
	# the corner furthest from the camera holds the dome
	var corner := (Vector3(1, 0, 0) if Vector3(1, 0, 0).dot(away) > 0 else Vector3(-1, 0, 0)) * (half + 9.0) + (Vector3(0, 0, 1) if Vector3(0, 0, 1).dot(away) > 0 else Vector3(0, 0, -1)) * (half + 9.0)
	_cyl(8.0, 8.4, 10.0, corner + Vector3(0, 5.0, 0), stone, Vector3.ZERO, 40)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 8.2; sm.height = 16.4; sm.is_hemisphere = true; sm.radial_segments = 40; sm.rings = 16
	dome.mesh = sm
	dome.material_override = copper
	dome.position = corner + Vector3(0, 10.0, 0)
	cur.add_child(dome)
	var to_c := (-corner).normalized()
	var slit := _box(Vector3(1.6, 7.0, 0.3), corner + Vector3(0, 13.5, 0) + to_c * 7.6, dark)
	slit.rotation.y = atan2(to_c.x, to_c.z)
	var scope := _cyl(0.55, 0.75, 7.0, corner + Vector3(0, 15.0, 0) + to_c * 7.0, brass, Vector3.ZERO, 20)
	scope.look_at_from_position(scope.position, scope.position + to_c + Vector3(0, 0.9, 0), Vector3.UP)
	scope.rotate_object_local(Vector3(1, 0, 0), PI / 2)
	for k in 10:   # windows round the drum and icicles under the eaves
		var a := k * TAU / 10.0
		var n := Vector3(sin(a), 0, cos(a))
		var w := _box(Vector3(1.0, 1.8, 0.1), corner + n * 8.25 + Vector3(0, 5.5, 0), window)
		w.rotation.y = a
		for q in 3:
			var ic := _cyl(0.12, 0.0, 1.0 + 0.4 * ((k + q) % 3), corner + n.rotated(Vector3.UP, (q - 1) * 0.15) * 8.5 + Vector3(0, 9.4 - 0.2 * ((k + q) % 3), 0), ice_m, Vector3.ZERO, 6)
			ic.position.y -= 0.0
	# walls with snow caps along the sides
	for side in 4:
		var n2: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var far := n2.dot(away) > 0.1
		var along_x := absf(n2.z) > 0.5
		var h := 4.0 if far else 0.8
		var pos := n2 * (half + 1.8)
		_box(Vector3(half * 2 + 4, h, 1.0) if along_x else Vector3(1.0, h, half * 2 + 4), pos + Vector3(0, h / 2, 0), stone)
		_box(Vector3(half * 2 + 4.2, 0.25, 1.2) if along_x else Vector3(1.2, 0.25, half * 2 + 4.2), pos + Vector3(0, h + 0.1, 0), snow_m)
		if far:   # the far walls wear the painted bay: a lamplit window under a star dial, snow on the ledge
			var wl := half * 2 + 4
			var nb := maxi(1, ceili(wl / (h * WALL_BAY_ASPECT)))
			_wall_bays("wall_frost", pos - n2 * 0.52, n2, wl, h, nb, stone, minf(1.0, wl / nb / (h * WALL_BAY_ASPECT)))
	# a lookout turret where the two far walls meet, with a brass telescope on top (PropModels)
	if PropModels.has("telescope"):
		var tc := _far_corner(half, 1.8)
		_cyl(1.7, 1.9, TURRET_H, tc + Vector3(0, TURRET_H / 2, 0), stone, Vector3.ZERO, 24)
		_cyl(1.85, 1.85, 0.22, tc + Vector3(0, TURRET_H + 0.05, 0), snow_m, Vector3.ZERO, 24)
		_landmark("telescope", tc + Vector3(0, TURRET_H + 0.1, 0), Vector3(0, SCOPE_H, 0), _camera_yaw())

## Snowy peaks and pines all round.
func _mountains(half: float) -> void:
	var rock := _plain("frost_rock", Color(0.42, 0.45, 0.5), 0.0, 0.9)
	var snow_m := _plain("frost_snow", Color(0.92, 0.95, 0.98), 0.0, 0.85)
	var pine := _plain("frost_pine", Color(0.12, 0.36, 0.24), 0.0, 0.9)
	var trunk := _plain("frost_trunk", Color(0.38, 0.25, 0.17), 0.0, 0.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7272
	for k in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(half + 40, half + 80)
		var hgt := rng.randf_range(18, 40)
		var base := Vector3(cos(a) * r, -2, sin(a) * r)
		var rad := hgt * rng.randf_range(0.7, 1.0)
		_cyl(0.0, rad, hgt, base + Vector3(0, hgt / 2, 0), rock, Vector3.ZERO, 7)
		_cyl(0.0, rad * 0.4, hgt * 0.4, base + Vector3(0, hgt * 0.8 + 0.05, 0), snow_m, Vector3.ZERO, 7)
	for k in 30:
		var a := rng.randf() * TAU
		var r := rng.randf_range(half + 6, half + 26)
		var hgt := rng.randf_range(4, 8)
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		# a pine: a short trunk and three tiers of boughs, snow lying on the top half of each (it was one cone)
		_cyl(hgt * 0.05, hgt * 0.065, hgt * 0.25, base + Vector3(0, hgt * 0.125, 0), trunk, Vector3.ZERO, 8)
		for t in 3:
			var y0 := hgt * (0.15 + 0.25 * t)   # where this tier starts
			var th := hgt * (0.45 - 0.05 * t)   # how tall it is
			var tr := hgt * (0.34 - 0.08 * t)   # how wide
			_cyl(0.0, tr, th, base + Vector3(0, y0 + th / 2, 0), pine, Vector3.ZERO, 9)
			_cyl(0.0, tr * 0.5, th * 0.5, base + Vector3(0, y0 + th * 0.75 + 0.04, 0), snow_m, Vector3.ZERO, 9)

func _icicle_markers() -> void:
	var ice_m := _plain("frost_icicle", Color(0.8, 0.92, 1.0), 0.1, 0.05)
	for k in 5:   # (three fall a cycle; five in the blizzard)
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		var r := Stage.ICICLE_R / 1000.0
		tor.inner_radius = r - 0.15; tor.outer_radius = r + 0.05; tor.rings = 48
		ring.mesh = tor
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.85, 1.0, 0.8)
		m.emission_enabled = true
		m.emission = Color(0.4, 0.75, 1.0)
		m.emission_energy_multiplier = 2.2
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = m
		ring.scale = Vector3(1, 0.1, 1)
		ring.visible = false
		cur.add_child(ring)
		rings.append([ring, m])
		var ic := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.45; cm.bottom_radius = 0.0; cm.height = 2.4; cm.radial_segments = 8
		ic.mesh = cm
		ic.material_override = ice_m
		ic.visible = false
		cur.add_child(ic)
		icicles.append(ic)

func _snowfall(half: float) -> void:
	snow = CPUParticles3D.new()
	snow.amount = 400
	snow.lifetime = 7.0
	snow.preprocess = 7.0
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(half + 6, 0.5, half + 6)
	snow.direction = Vector3(0.2, -1, 0.1)
	snow.spread = 15.0
	snow.initial_velocity_min = 1.2
	snow.initial_velocity_max = 2.0
	snow.gravity = Vector3(0, -0.3, 0)
	snow.scale_amount_min = 0.5
	snow.scale_amount_max = 1.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.material = m
	snow.mesh = qm
	snow.position = Vector3(0, 14, 0)
	add_child(snow)
	# the blizzard's own snow: thicker and faster, blown flat across the yard while a gust is on (update_phase)
	storm = CPUParticles3D.new()
	storm.amount = 900
	storm.lifetime = 3.0
	storm.emitting = false
	storm.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	storm.emission_box_extents = Vector3(half + 10, 5.0, half + 10)
	storm.direction = Vector3(0.3, -1, 0.15)
	storm.spread = 25.0
	storm.initial_velocity_min = 3.0
	storm.initial_velocity_max = 5.0
	storm.gravity = Vector3(0, -1.0, 0)
	storm.scale_amount_min = 0.6
	storm.scale_amount_max = 1.3
	var sq := QuadMesh.new()
	sq.size = Vector2(0.09, 0.09)
	sq.material = m
	storm.mesh = sq
	storm.position = Vector3(0, 9, 0)
	add_child(storm)

## The weather closing in, k = 0 (clear) .. 1 (the blizzard): dimmer and colder light, thicker haze. In steps of a
## tenth (each change re-bakes the sky's light).
func _set_storm(k: float) -> void:
	if is_equal_approx(k, _storm): return
	if _clear.is_empty():
		var suns: Array = []
		for c in get_children():
			if c is WorldEnvironment: _clear["env"] = (c as WorldEnvironment).environment
			elif c is DirectionalLight3D: suns.append(c)
		_clear["suns"] = suns
		_clear["sun_e"] = suns.map(func(l): return (l as DirectionalLight3D).light_energy)
		var e: Environment = _clear.get("env")
		_clear["fog"] = e.fog_density if e != null else 0.001
		_clear["fog_c"] = e.fog_light_color if e != null else Color.WHITE
	_storm = k
	var suns2: Array = _clear["suns"]
	for i in suns2.size():
		(suns2[i] as DirectionalLight3D).light_energy = float(_clear["sun_e"][i]) * lerpf(1.0, 0.72, k)
	var env: Environment = _clear.get("env")
	if env != null:
		env.fog_density = float(_clear["fog"]) * lerpf(1.0, 2.2, k) + 0.002 * k   # (hazy, but the fighters still read)
		env.fog_light_color = (_clear["fog_c"] as Color).lerp(Color(0.82, 0.88, 0.96), k)
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			(env.sky.sky_material as ShaderMaterial).set_shader_parameter("energy", lerpf(1.0, 0.7, k))

func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	for lv in lifts: lv.update(s)
	var st := Stage.icicle_state(s)
	var t := s.stage_timer % Stage.ICICLE_EVERY
	var spots: Array = Stage.icicle_spots(s)
	# the blizzard: the weather closes in over the five seconds before it; its snow streams flat while a gust blows
	var blizzard := s.stage_phase == Stage.PH_BLIZZARD
	var sk := 1.0 if blizzard else 0.0
	if s.stage_phase == Stage.PH_FROST and s.hazards == 1 and s.stage_timer >= Stage.BLIZZARD_WARN_AT:
		sk = clampf(float(s.stage_timer - Stage.BLIZZARD_WARN_AT) / (Stage.FROST_TIME - Stage.BLIZZARD_WARN_AT), 0.0, 1.0)
	_set_storm(snappedf(sk, 0.1))
	if storm != null:
		storm.emitting = sk > 0.0
		var gs := Stage.gust_state(s)
		var gd: Array = Stage.gust_dir(s)
		var blow := 0.0 if gs == 0 else (26.0 if gs == 2 else 8.0)
		storm.gravity = Vector3(gd[0] * blow, -1.0, -gd[1] * blow)   # (sim z runs the other way from the world's)
	for k in rings.size():
		var ring: MeshInstance3D = rings[k][0]
		if k >= spots.size():
			ring.visible = false
			(icicles[k] as MeshInstance3D).visible = false
			continue
		var p := FighterView.sim_to_world(spots[k][0], 0, spots[k][1])
		ring.visible = st > 0 and t < Stage.ICICLE_HIT_AT
		ring.position = p + Vector3(0, 0.04, 0)
		var pulse := 0.5 + 0.5 * sin(phase_t * (9.0 if st == 1 else 20.0))
		rings[k][1].albedo_color.a = 0.4 + 0.5 * pulse
		var ic: MeshInstance3D = icicles[k]
		ic.visible = st == 2 and t < Stage.ICICLE_HIT_AT
		if ic.visible:
			var u := clampf(float(t - (Stage.ICICLE_HIT_AT - 24)) / 24.0, 0.0, 1.0)
			ic.position = p + Vector3(0, lerpf(16.0, 1.2, u * u), 0)
	_sc_update(s)

func shake(s: SimState) -> float:
	if Stage.gust_state(s) == 2: return 0.03   # the wind buffeting
	var t := s.stage_timer % Stage.ICICLE_EVERY
	if Stage.icicle_state(s) > 0 and t >= Stage.ICICLE_HIT_AT and t < Stage.ICICLE_HIT_AT + 10: return 0.07
	return 0.0
