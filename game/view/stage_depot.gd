## Rivetworks Depot: an open-air freight yard at sunset. Everything that collides comes from the
## sim layout (Stage.LAYOUTS[PH_DEPOT]); this file dresses it and animates the two conveyor belts
## (Stage.belt_speed), the gantry crane and the ring that marks where its crate will land
## (Stage.crane_state / crane_spot). Reuses the Skyhook sky, lamp posts, crate stacks and walkway,
## and the Clocktower's procedural stone textures. (2026-11-28) The cargo cart on its track along the north side (_track,
## _cart; Stage.cart_state), railway-signal models on the poles.
class_name StageDepot
extends StageClock

var belt_mats: Array = []       # [ShaderMaterial, dir sign]
var belt_offset := 0.0
var crane_bridge: Node3D        # runs along Z on rails outside the yard
var crane_trolley: Node3D       # runs along X on the bridge
var cable: MeshInstance3D
var hanging: MeshInstance3D     # the crate on the hook, until it's let go
var marker: MeshInstance3D
var marker_mat: StandardMaterial3D
var beacons: Array = []         # [Node3D spinner, OmniLight3D]
var crane_pos := Vector2.ZERO
# The cargo cart (2026-11-28; Stage.cart_state): ct_* (names no other class uses).
var ct_root: Node3D             # the cart (model), sliding along its track
var ct_lamps: Array = []        # its flashing beacons' glow materials
var ct_light: OmniLight3D
var ct_warn: MeshInstance3D     # the track ahead of it striped (the warning)
var ct_warn_mat: ShaderMaterial
var ct_sparks: CPUParticles3D
var ct_ready: MeshInstance3D    # round it while it can be sent
var ct_x := 0.0

const CRANE_Y := 14.0           # height of the bridge girder (m): above the camera, out of the way

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_DEPOT]
	var half: float = lay["half"] / 1000.0
	_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_yard(half)
	_belts(lay["belts"])
	_warehouses(half)
	_poles(lay["poles"], "depot_signal", SIGNAL_H, SIGNAL_R)   # (2026-11-28: railway signals on the poles)
	_platforms(lay["plats"].slice(0, Stage.CART_PLAT_W))   # (the parked cart's blocks: the cart model, below)
	_hatches(lay.get("hatches", []))
	_crane(half)
	_marker()
	_track()
	_cart()
	cur = self

const SIGNAL_H := 6.4           # the signal model on the poles: shorter and thinner than a lamp post (fitted to the
const SIGNAL_R := 0.18          # sim's pole its lamp head was 2.7 m across); its base still covers the pole

# ------------------------------------------------------------------- the cargo cart (2026-11-28)
## The cart's track along the yard's north side beside the north belt (Stage.TRACK): two steel rails on dark sleepers,
## flush with the concrete, yellow lines down its sides and a striped bumper at each end.
const CT_GAUGE := 1.2
func _track() -> void:
	var steel := _plain("belt_steel", Color(0.32, 0.33, 0.35), 0.9, 0.35)
	var wood := _plain("ct_sleeper", Color(0.3, 0.2, 0.13), 0.0, 0.9)
	var paint := _plain("yard_paint", Color(0.95, 0.75, 0.15), 0.0, 0.7)
	var red := _plain("ct_red", Color(0.85, 0.15, 0.1), 0.0, 0.6)
	var white := _plain("ct_white", Color(0.92, 0.9, 0.85), 0.0, 0.6)
	var x0: float = Stage.TRACK[0] / 1000.0
	var x1: float = Stage.TRACK[1] / 1000.0
	var zc: float = -Stage.CART_Z / 1000.0
	var zw: float = (Stage.TRACK[3] - Stage.TRACK[2]) / 1000.0
	var ln := x1 - x0
	var nk := int(ln / 0.6)
	for k in nk + 1:
		_box(Vector3(0.24, 0.014, CT_GAUGE + 0.4), Vector3(x0 + k * ln / nk, 0.007, zc), wood)
	for sd in [-1.0, 1.0]:
		_box(Vector3(ln + 0.3, 0.03, 0.08), Vector3((x0 + x1) / 2, 0.015, zc + sd * CT_GAUGE / 2), steel)
		_box(Vector3(ln + 0.3, 0.012, 0.07), Vector3((x0 + x1) / 2, 0.006, zc + sd * (zw / 2 - 0.035)), paint)
	for ex in [x0 - 0.12, x1 + 0.12]:
		for k in 4:
			_box(Vector3(0.14, 0.1, zw / 4 - 0.02), Vector3(ex, 0.05, zc - zw / 2 + (k + 0.5) * zw / 4), red if k % 2 == 0 else white)
	ct_warn_mat = _stripe_mat()
	ct_warn_mat.set_shader_parameter("reps", 12.0)
	ct_warn = _flat_rect(Vector3((x0 + x1) / 2, 0.035, zc), 1.0, zw, ct_warn_mat)
	ct_warn.visible = false

## The cart (PropModels "depot_cart", fitted to the parked block's height: Stage.CART_TOP is its crates' top; the
## rails it was modelled standing on are cut off, the track is drawn) with four beacons that flash while it's coming
## (and a warm light), sparks off its wheels as it rolls, a green ring round it on the concrete while it can be sent.
func _cart() -> void:
	var top := Stage.CART_TOP / 1000.0
	var len := Stage.CART_HL * 2 / 1000.0
	var wid := Stage.CART_HW * 2 / 1000.0
	ct_root = Node3D.new()
	cur.add_child(ct_root)
	if PropModels.has("depot_cart"):
		var m := PropModels.fit("depot_cart", Vector3(0, top, 0))
		ct_root.add_child(m)
		var cut := _split_model(m, func(f: Vector3) -> bool: return f.y < 0.06, 20)
		if not cut.is_empty():
			(cut[0] as MeshInstance3D).free()
			m.position.y = -0.04   # (its wheels down onto the drawn rails)
	else:
		var yellow := _plain("crane_paint", Color(0.92, 0.66, 0.12), 0.4, 0.5)
		var crate := _pbr("crate", "deck", 0.9, 0.0, Color(0.85, 0.66, 0.45))
		_box(Vector3(len, 0.5, wid), Vector3(0, 0.45, 0), yellow).reparent(ct_root, false)
		_box(Vector3(len * 0.45, top - 0.7, wid * 0.8), Vector3(len * 0.22, 0.7 + (top - 0.7) / 2, 0), crate).reparent(ct_root, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var g := _dk_glow(Color(1.0, 0.55, 0.1), 0.5, 0.0)
			var b := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.1; sm.height = 0.2
			b.mesh = sm
			b.material_override = g
			b.position = Vector3(sx * (len / 2 - 0.15), top * 0.72, sz * (wid / 2 - 0.12))
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ct_root.add_child(b)
			ct_lamps.append(g)
	ct_light = OmniLight3D.new()
	ct_light.light_color = Color(1.0, 0.6, 0.15)
	ct_light.light_energy = 0.0
	ct_light.omni_range = 6.0
	ct_light.position = Vector3(0, top + 0.6, 0)
	ct_root.add_child(ct_light)
	ct_sparks = CPUParticles3D.new()
	ct_sparks.position = Vector3(0, 0.1, 0)
	ct_sparks.emitting = false
	ct_sparks.amount = 50
	ct_sparks.lifetime = 0.4
	ct_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ct_sparks.emission_box_extents = Vector3(len / 2, 0.02, CT_GAUGE / 2)
	ct_sparks.direction = Vector3(0, 1, 0)
	ct_sparks.spread = 60.0
	ct_sparks.initial_velocity_min = 1.5
	ct_sparks.initial_velocity_max = 3.5
	ct_sparks.gravity = Vector3(0, -9.0, 0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.06, 0.06)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	mm.set_meta("painted", true)
	qm.material = mm
	ct_sparks.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.6, 1.2, 0.5))
	ramp.set_color(1, Color(0.6, 0.3, 0.1, 0.0))
	ct_sparks.color_ramp = ramp
	ct_root.add_child(ct_sparks)
	ct_ready = _dk_ring(len / 2 + 0.35, 0.12, _dk_glow(Color(0.35, 1.0, 0.45), 2.0, 0.7))
	ct_ready.reparent(ct_root, false)
	ct_ready.position = Vector3(0, 0.03, 0)
	ct_x = Stage.CART_WEST / 1000.0
	ct_root.position = Vector3(ct_x, 0, -Stage.CART_Z / 1000.0)

## The cart each frame: where it is on its track (with the sim; a little rock as it rolls), the beacons, the track
## striped ahead of it while it's coming, sparks, the ready ring.
func _ct_update(s: SimState, delta: float) -> void:
	if ct_root == null: return
	var st := Stage.cart_state(s)
	ct_x = Stage.cart_x(s) / 1000.0
	ct_root.position = Vector3(ct_x, 0, -Stage.CART_Z / 1000.0)
	ct_root.rotation.x = sin(phase_t * 40.0) * 0.012 if st == 2 else 0.0
	var flash := st == 1 or st == 2
	var on := flash and fmod(phase_t * 6.0, 1.0) < 0.5
	for g in ct_lamps:
		(g as StandardMaterial3D).emission_energy_multiplier = 4.0 if on else 0.5
		(g as StandardMaterial3D).albedo_color.a = 1.0 if on else 0.55
	ct_light.light_energy = 2.5 if on else 0.0
	ct_sparks.emitting = st == 2
	# the warning: the track between the cart and where it's going, striped the way it will come
	ct_warn.visible = st == 1
	if st == 1:
		var to := (Stage.CART_EAST if Stage.cart_dir(s) > 0 else Stage.CART_WEST) / 1000.0
		var a := minf(ct_x, to) - Stage.CART_HL / 1000.0
		var b := maxf(ct_x, to) + Stage.CART_HL / 1000.0
		ct_warn.scale = Vector3(b - a, 1, 1)
		ct_warn.position.x = (a + b) / 2
		ct_warn_mat.set_shader_parameter("a", 0.8 + 0.2 * sin(phase_t * 14.0))
		ct_warn_mat.set_shader_parameter("t", phase_t)
		ct_warn_mat.set_shader_parameter("dir", float(Stage.cart_dir(s)))
		ct_warn_mat.set_shader_parameter("reps", (b - a) * 1.2)
	ct_ready.visible = st == 0 and Sim.obj_field(s, Stage.DEPOT_CART, D.O_TIMER) == 0

func _yard(half: float) -> void:
	var concrete := _pbr("concrete", "slab", 3.0, 0.0, Color(0.62, 0.62, 0.64))
	var paint := _plain("yard_paint", Color(0.95, 0.75, 0.15), 0.0, 0.7)
	_box(Vector3(half * 2 + 70, 0.5, half * 2 + 70), Vector3(0, -0.25, 0), concrete)
	# painted safety lines round the fighting area
	for side in 4:
		var along := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0, 0.006, sgn * (half - 0.1)) if along else Vector3(sgn * (half - 0.1), 0.006, 0)
		_box(Vector3(half * 2, 0.012, 0.16) if along else Vector3(0.16, 0.012, half * 2), pos, paint)

## Belts: a scrolling chevron shader on a dark rubber strip, steel side frames and end rollers.
func _belts(list: Array) -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform float offset = 0.0;
uniform float dir = 1.0;
uniform float len = 14.8;
void fragment() {
	float u = UV.x * len - offset * dir;
	float v = abs(UV.y - 0.5) * 2.0;
	float chev = fract(u * 0.8 + v * 0.35 * dir);
	float stripe = step(0.82, chev);
	float slat = step(0.92, fract(u * 3.0));
	vec3 rubber = vec3(0.07, 0.07, 0.075);
	ALBEDO = mix(rubber, vec3(0.95, 0.72, 0.12), stripe * 0.85) * (1.0 - slat * 0.4);
	ROUGHNESS = 0.75 - stripe * 0.3;
	METALLIC = 0.0;
}"""
	var steel := _plain("belt_steel", Color(0.32, 0.33, 0.35), 0.9, 0.35)
	var dark := _plain("belt_pit", Color(0.04, 0.04, 0.045), 0.2, 0.9)
	for b in list:
		var x0: float = b[0] / 1000.0
		var x1: float = b[1] / 1000.0
		var z0: float = -b[3] / 1000.0
		var z1: float = -b[2] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		_box(Vector3(w + 0.6, 0.02, d + 0.3), c + Vector3(0, 0.002, 0), dark)
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("len", w)
		var strip := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(w, d - 0.1)
		strip.mesh = pm
		strip.material_override = m
		strip.position = c + Vector3(0, 0.014, 0)
		cur.add_child(strip)
		belt_mats.append([m, float(b[4])])
		for zz in [z0 - 0.06, z1 + 0.06]:
			_box(Vector3(w + 0.5, 0.09, 0.12), Vector3(c.x, 0.045, zz), steel)
		for xx in [x0 - 0.15, x1 + 0.15]:
			_cyl(0.16, 0.16, d, Vector3(xx, 0.02, c.z), steel, Vector3(PI / 2, 0, 0), 16)

## Brick warehouses with loading doors along the two far sides, a fence on the near sides.
const WAGON_LEN := 4.6   # the goods wagon, buffer to buffer, in metres

func _warehouses(half: float) -> void:
	var yaw := Sim.input_yaw * TAU / 4096.0
	var away := Vector3(sin(yaw), 0, -cos(yaw))
	var brick := _plain("depot_brick", Color(0.45, 0.25, 0.19), 0.0, 0.9)
	var trim := _plain("depot_trim", Color(0.75, 0.72, 0.65), 0.0, 0.8)
	var door := _plain("depot_door", Color(0.24, 0.3, 0.27), 0.5, 0.55)
	var roof := _plain("depot_roof", Color(0.2, 0.2, 0.22), 0.6, 0.5)
	var window := _plain("depot_window", Color(0.55, 0.45, 0.3), 0.0, 0.3, Color(1.0, 0.66, 0.32), 0.7)
	var iron := _plain("iron", Color(0.16, 0.15, 0.15), 0.85, 0.45)
	var sign_mat := _plain("depot_sign", Color(0.95, 0.85, 0.6), 0.0, 0.6, Color(1.0, 0.8, 0.45), 0.5)
	for side in 4:
		var n: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var far := n.dot(away) > 0.1
		var along_x := absf(n.z) > 0.5
		var tangent := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		if far:
			var depth := 10.0
			var h := 11.0
			var c := n * (half + 2.5 + depth / 2)
			var len := half * 2 + 20
			_box(Vector3(len, h, depth) if along_x else Vector3(depth, h, len), c + Vector3(0, h / 2, 0), brick)
			_box(Vector3(len, 0.6, depth + 0.6) if along_x else Vector3(depth + 0.6, 0.6, len), c + Vector3(0, h + 0.3, 0), roof)
			var face := c - n * (depth / 2 + 0.03)
			# the painted warehouse front (six bays: a roller door under three lit windows) when it's installed;
			# the old boxes for doors and windows otherwise
			if _wall_bays("wall_depot", face, n, len, h, 6, brick): continue
			_box(Vector3(len, 0.3, 0.2) if along_x else Vector3(0.2, 0.3, len), face + Vector3(0, 4.6, 0), trim)
			for k in 5:
				var u := lerpf(-half + 1.5, half - 1.5, k / 4.0)
				# a roller door with a lamp over it, and a row of windows above
				_box(Vector3(3.2, 3.8, 0.1) if along_x else Vector3(0.1, 3.8, 3.2), face + tangent * u + Vector3(0, 1.9, 0), door)
				for r in 6:
					_box(Vector3(3.2, 0.04, 0.12) if along_x else Vector3(0.12, 0.04, 3.2), face + tangent * u + Vector3(0, 0.4 + r * 0.6, 0) - n * 0.03, iron)
				for q in [-1.2, 0.0, 1.2]:
					_box(Vector3(0.8, 1.6, 0.08) if along_x else Vector3(0.08, 1.6, 0.8), face + tangent * (u + q) + Vector3(0, 7.2, 0), window)
			_box(Vector3(7.0, 1.4, 0.12) if along_x else Vector3(0.12, 1.4, 7.0), face + Vector3(0, 9.3, 0), sign_mat)
		else:
			var pos := n * (half + 0.9)
			_box(Vector3(half * 2 + 2, 0.06, 0.06) if along_x else Vector3(0.06, 0.06, half * 2 + 2), pos + Vector3(0, 1.1, 0), iron)
			for q in 12:
				var uu := lerpf(-half - 0.8, half + 0.8, q / 11.0)
				_cyl(0.05, 0.05, 1.15, pos + tangent * uu + Vector3(0, 0.58, 0), iron, Vector3.ZERO, 8)
	# a loaded goods wagon (PropModels) standing in front of the far warehouse, beyond the yard's edge
	_landmark("wagon", Vector3(3.0, 0, -half - 1.3) * Vector3(1, 1, signf(cos(yaw))), Vector3(WAGON_LEN, 0, 0))
	# amber beacons on the belt posts (they spin while the belts are about to turn)
	for b in Stage.LAYOUTS[Stage.PH_DEPOT]["belts"]:
		for xs in [-9100, 9100]:   # just outside the yard, at each belt's ends
			var p := FighterView.sim_to_world(xs, 0, (b[2] + b[3]) / 2)
			_cyl(0.08, 0.1, 2.0, p + Vector3(0, 1.0, 0), iron, Vector3.ZERO, 8)
			var spin := Node3D.new()
			spin.position = p + Vector3(0, 2.15, 0)
			cur.add_child(spin)
			var glass := _plain("beacon", Color(1.0, 0.6, 0.1), 0.0, 0.3, Color(1.0, 0.55, 0.1), 2.0)
			_cyl(0.16, 0.16, 0.28, Vector3.ZERO, glass, Vector3.ZERO, 12, spin)
			var lamp := SpotLight3D.new()
			lamp.light_color = Color(1.0, 0.6, 0.15)
			lamp.light_energy = 0.0
			lamp.spot_range = 9.0
			lamp.spot_angle = 30.0
			lamp.rotation = Vector3(-0.35, 0, 0)
			spin.add_child(lamp)
			beacons.append([spin, lamp])

## The overhead crane: a girder that rolls along the yard and a trolley with the hook that rolls
## along the girder.
func _crane(half: float) -> void:
	var yellow := _plain("crane_paint", Color(0.92, 0.66, 0.12), 0.4, 0.5)
	var steel := _plain("belt_steel", Color(0.32, 0.33, 0.35), 0.9, 0.35)
	var span := half + 1.6
	crane_bridge = Node3D.new()
	cur.add_child(crane_bridge)
	var prev := cur
	cur = crane_bridge
	# (the girder runs on the warehouse roofs, high above the camera: only the hook, cable and
	# crate come down into view)
	_box(Vector3(span * 2 + 0.8, 0.9, 0.8), Vector3(0, CRANE_Y, 0), yellow)
	crane_trolley = Node3D.new()
	crane_bridge.add_child(crane_trolley)
	cur = crane_trolley
	_box(Vector3(1.4, 0.7, 1.4), Vector3(0, CRANE_Y - 0.75, 0), steel)
	cable = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035; cm.bottom_radius = 0.035; cm.height = 1.0; cm.radial_segments = 6
	cable.mesh = cm
	cable.material_override = steel
	crane_trolley.add_child(cable)
	hanging = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.5, 1.5, 1.5)
	hanging.mesh = bm
	hanging.material_override = _pbr("crate", "deck", 0.9, 0.0, Color(0.85, 0.66, 0.45))
	crane_trolley.add_child(hanging)
	cur = prev

func _marker() -> void:
	marker = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.85; tor.outer_radius = 1.3; tor.rings = 48
	marker.mesh = tor
	marker_mat = StandardMaterial3D.new()
	marker_mat.albedo_color = Color(1.0, 0.2, 0.1, 0.8)
	marker_mat.emission_enabled = true
	marker_mat.emission = Color(1.0, 0.15, 0.05)
	marker_mat.emission_energy_multiplier = 2.5
	marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = marker_mat
	marker.scale = Vector3(1, 0.1, 1)
	marker.visible = false
	cur.add_child(marker)
	var disc := MeshInstance3D.new()   # a faint red pool inside the ring
	var dm := CylinderMesh.new()
	dm.top_radius = 0.9; dm.bottom_radius = 0.9; dm.height = 0.02; dm.radial_segments = 32
	disc.mesh = dm
	disc.material_override = marker_mat
	disc.scale = Vector3(1, 10, 1)   # (undoes the ring's flattening)
	disc.transparency = 0.6
	marker.add_child(disc)

func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	for lv in lifts: lv.update(s)
	# belts
	var v := Stage.belt_speed(s)
	belt_offset += v * 60.0 / 1000.0 * delta
	for bm in belt_mats:
		bm[0].set_shader_parameter("offset", belt_offset)
		bm[0].set_shader_parameter("dir", bm[1])
	var turning := Stage.belts_about_to_turn(s) or (absi(v) < Stage.BELT_SPEED and Stage.layout(s).has("belts") and s.hazards == 1)
	for b in beacons:
		b[0].rotation.y += delta * (9.0 if turning else 0.0)
		b[1].light_energy = 3.0 if turning else 0.0
	# crane: roll over the next drop spot, lower the hook, let go
	var sp: Array = Stage.crane_spot(s)
	var target := Vector2(sp[0] / 1000.0, -sp[1] / 1000.0)
	var t := s.stage_timer % Stage.CRANE_EVERY
	var cst := Stage.crane_state(s)
	crane_pos = crane_pos.lerp(target, 1.0 - exp(-delta * (2.5 if t < Stage.CRANE_WARN_AT else 6.0)))
	crane_bridge.position.z = crane_pos.y
	crane_trolley.position.x = crane_pos.x
	var hook_y := CRANE_Y - 1.1
	if t >= 120 and t < Stage.CRANE_DROP_AT:
		hook_y = lerpf(CRANE_Y - 1.1, 8.0 + 0.75, clampf(float(t - 120) / 120.0, 0.0, 1.0))
	var carrying := s.hazards == 1 and t >= 60 and t < Stage.CRANE_DROP_AT
	hanging.visible = carrying
	hanging.position = Vector3(0, hook_y - 0.75, 0)
	var cable_len := CRANE_Y - 1.1 - hook_y + 0.3
	cable.visible = cable_len > 0.05
	cable.scale = Vector3(1, maxf(cable_len, 0.01), 1)
	cable.position = Vector3(0, CRANE_Y - 1.1 - cable_len / 2.0, 0)
	marker.visible = cst > 0
	if marker.visible:
		marker.position = FighterView.sim_to_world(sp[0], 0, sp[1]) + Vector3(0, 0.03, 0)
		var pulse := 0.5 + 0.5 * sin(phase_t * (10.0 if cst == 1 else 22.0))
		marker_mat.albedo_color.a = 0.45 + 0.45 * pulse
		marker.scale = Vector3(1, 0.1, 1) * (1.0 + 0.08 * pulse)
	_ct_update(s, delta)

func shake(s: SimState) -> float:
	if Stage.cart_state(s) == 2: return 0.03   # (the cart thundering down its track)
	var t := s.stage_timer % Stage.CRANE_EVERY
	if Stage.layout(s).has("drops") and s.hazards == 1 and t >= Stage.CRANE_DROP_AT + 34 and t < Stage.CRANE_DROP_AT + 44: return 0.08
	return 0.0
