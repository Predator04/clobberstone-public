## Rivetworks Depot: an open-air freight yard at sunset. Everything that collides comes from the
## sim layout (Stage.LAYOUTS[PH_DEPOT]); this file dresses it and animates the two conveyor belts
## (Stage.belt_speed), the gantry crane and the ring that marks where its crate will land
## (Stage.crane_state / crane_spot). Reuses the Skyhook sky, lamp posts, crate stacks and walkway,
## and the Clocktower's procedural stone textures.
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
	_poles(lay["poles"])
	_platforms(lay["plats"])
	_hatches(lay.get("hatches", []))
	_crane(half)
	_marker()
	cur = self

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

func shake(s: SimState) -> float:
	var t := s.stage_timer % Stage.CRANE_EVERY
	if Stage.layout(s).has("drops") and s.hazards == 1 and t >= Stage.CRANE_DROP_AT + 34 and t < Stage.CRANE_DROP_AT + 44: return 0.08
	return 0.0
