## The Sun Idol (the Arcade's final boss), drawn from primitives and posed from SimState.boss every
## frame (view only): a giant stone face rising behind the north edge of Sunscorch Ruins with eyes
## that glow, and its two great stone-and-gold hands (Boss.hand): a ring on the ground under a
## hovering hand that tightens as it's about to drop, the hand slamming down, resting (flashing
## when hit), lifting. When the Idol is beaten the face cracks dark and the hands sink.
class_name IdolView
extends Node3D

var face: Node3D
var eye_mat: StandardMaterial3D
var hands: Array = []      # [{root, mats, ring, ring_mat}]
var sink := 0.0
var beam: MeshInstance3D       # the Sun Gaze burning down its column
var beam_mat: StandardMaterial3D
var mark: MeshInstance3D       # the warning line on the ground
var mark_mat: StandardMaterial3D
var sun_rings: Array = []      # Remix third phase (Boss Sunfall): a ring on each marked spot, tightening to the burst
var sun_ring_mat: StandardMaterial3D
var sun_pillars: Array = []    # ... and a column of sunfire bursting up from each
var sun_pillar_mat: StandardMaterial3D

func _mat(c: Color, metal := 0.0, rough := 0.7, emit := Color.BLACK, e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.emission_enabled = true
	m.emission = emit if e > 0.0 else Color(1, 1, 1)
	m.emission_energy_multiplier = e
	return m

## Sandstone like the ruins around it (the Clocktower's procedural slab texture, world-mapped).
func _stone(tint: Color) -> StandardMaterial3D:
	var m := _mat(tint, 0.0, 1.0)
	var dir := "res://assets/stage/clock/"
	if ResourceLoader.exists(dir + "slab_albedo.png"):
		m.albedo_texture = load(dir + "slab_albedo.png")
		m.normal_enabled = true
		m.normal_texture = load(dir + "slab_normal.png")
		m.roughness_texture = load(dir + "slab_rough.png")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / 1.6
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = size
	mi.mesh = b; mi.material_override = m; mi.position = pos; mi.rotation = rot
	parent.add_child(mi)
	return mi

func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO, sides := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new(); c.top_radius = rt; c.bottom_radius = rb; c.height = h; c.radial_segments = sides
	mi.mesh = c; mi.material_override = m; mi.position = pos; mi.rotation = rot
	parent.add_child(mi)
	return mi

func build() -> void:
	var stone := _stone(Color(0.98, 0.86, 0.68))
	var gold := _mat(Color(0.92, 0.7, 0.28), 1.0, 0.3)
	eye_mat = _mat(Color(1.0, 0.6, 0.2), 0.0, 0.3, Color(1.0, 0.55, 0.15), 4.0)
	# the face, behind the north edge (sim +Z = world -Z), looking down at the plaza
	face = Node3D.new()
	face.position = FighterView.sim_to_world(0, 0, 13500)
	add_child(face)
	_box(face, Vector3(12, 16, 3), Vector3(0, 8, 0), stone)                          # head block
	_box(face, Vector3(14, 2.2, 3.6), Vector3(0, 15.6, 0.2), gold)                   # headdress band
	for k in 9:   # sun rays fanning out behind the head
		var a := -1.2 + k * 0.3
		var ray := _box(face, Vector3(1.0, 7.0, 0.6), Vector3(sin(a) * 9.5, 13.0 + cos(a) * 4.5, -1.6), gold)
		ray.rotation.z = -a
	for x in [-3.0, 3.0]:
		_box(face, Vector3(3.4, 1.6, 0.5), Vector3(x, 10.2, 1.6), _mat(Color(0.1, 0.07, 0.05)))   # eye sockets
		_box(face, Vector3(2.2, 0.9, 0.3), Vector3(x, 10.2, 1.85), eye_mat)                      # eyes
	_box(face, Vector3(1.8, 4.0, 1.4), Vector3(0, 7.2, 1.9), stone)                  # nose
	_box(face, Vector3(6.0, 1.0, 0.6), Vector3(0, 3.6, 1.7), _mat(Color(0.12, 0.08, 0.05)))   # mouth
	face.rotation.y = 0.0
	# the Sun Gaze: a strip marking the column, then the beam itself
	beam_mat = _mat(Color(1.0, 0.85, 0.5, 0.75), 0.0, 0.2, Color(1.0, 0.7, 0.25), 6.0)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam = MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(Boss.GAZE_HALF * 2 / 1000.0, 1.6, 22.0)
	beam.mesh = bm; beam.material_override = beam_mat; beam.visible = false
	add_child(beam)
	mark_mat = _mat(Color(1.0, 0.35, 0.1, 0.5), 0.0, 0.5, Color(1.0, 0.35, 0.1), 2.5)
	mark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark = MeshInstance3D.new()
	var mm := BoxMesh.new(); mm.size = Vector3(Boss.GAZE_HALF * 2 / 1000.0, 0.02, 17.0)
	mark.mesh = mm; mark.material_override = mark_mat; mark.visible = false
	add_child(mark)
	_build_sunfall()
	for h in 2:
		var root := Node3D.new()
		add_child(root)
		var hs := _stone(Color(0.98, 0.86, 0.68))
		var hg := _mat(Color(0.92, 0.7, 0.28), 1.0, 0.3)
		var side := -1.0 if h == 0 else 1.0
		# palm down: a broad slab, four fingers and a thumb, a gold cuff
		_box(root, Vector3(1.9, 0.6, 2.0), Vector3(0, 0.35, 0), hs)
		# (world -Z is toward the idol in the north: the fingers point south, the arm reaches back north)
		for f in 4:
			_box(root, Vector3(0.38, 0.4, 1.3), Vector3(-0.72 + f * 0.48, 0.25, 1.55), hs)
		_box(root, Vector3(0.45, 0.4, 1.0), Vector3(side * -1.2, 0.25, 0.3), hs, Vector3(0, side * -0.5, 0))
		_cyl(root, 0.9, 1.0, 0.7, Vector3(0, 0.55, -1.25), hg, Vector3(PI / 2, 0, 0))
		_cyl(root, 0.75, 0.85, 5.0, Vector3(0, 0.55, -4.0), hs, Vector3(PI / 2, 0, 0))   # forearm reaching back
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = Boss.SLAM_R / 1000.0 - 0.18; tor.outer_radius = Boss.SLAM_R / 1000.0; tor.rings = 48
		ring.mesh = tor
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(1.0, 0.45, 0.1, 0.7)
		rm.emission_enabled = true
		rm.emission = Color(1.0, 0.4, 0.1)
		rm.emission_energy_multiplier = 2.0
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = rm
		ring.scale = Vector3(1, 0.1, 1)
		add_child(ring)
		hands.append({"root": root, "mats": [hs, hg], "ring": ring, "ring_mat": rm})

## Sunfall (Arcade Remix, the Idol's third phase): rings on the floor while the spots are marked, pillars of fire
## when they burst.
func _build_sunfall() -> void:
	sun_ring_mat = _mat(Color(1.0, 0.3, 0.08, 0.7), 0.0, 0.4, Color(1.0, 0.35, 0.05), 3.0)
	sun_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sun_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sun_pillar_mat = _mat(Color(1.0, 0.8, 0.35, 0.7), 0.0, 0.2, Color(1.0, 0.6, 0.15), 7.0)
	sun_pillar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sun_pillar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in Boss.SUN_SPOTS:
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = Boss.SUN_R / 1000.0 - 0.22; tor.outer_radius = Boss.SUN_R / 1000.0; tor.rings = 48
		ring.mesh = tor
		ring.material_override = sun_ring_mat
		ring.visible = false
		add_child(ring)
		sun_rings.append(ring)
		var disc := MeshInstance3D.new()   # a dim fill inside the ring, so the danger reads from above
		var dm := CylinderMesh.new(); dm.top_radius = Boss.SUN_R / 1000.0; dm.bottom_radius = Boss.SUN_R / 1000.0; dm.height = 0.02; dm.radial_segments = 32
		disc.mesh = dm
		disc.material_override = sun_ring_mat
		disc.transparency = 0.7
		disc.position.y = -0.03
		ring.add_child(disc)
		var pil := MeshInstance3D.new()
		var pm := CylinderMesh.new(); pm.top_radius = Boss.SUN_R / 1000.0 * 0.7; pm.bottom_radius = Boss.SUN_R / 1000.0; pm.height = 7.0; pm.radial_segments = 20
		pil.mesh = pm
		pil.material_override = sun_pillar_mat
		pil.visible = false
		add_child(pil)
		sun_pillars.append(pil)

func _update_sunfall(s: SimState, t: float) -> void:
	var st := Boss.sunfall_state(s)
	for k in Boss.SUN_SPOTS:
		var sp: Array = Boss.sunfall_spot(s, k)
		var gy: int = maxi(Stage.surface_below(s, sp[0], sp[1], Boss.HAND_Y - 200), 0)
		var pos := FighterView.sim_to_world(sp[0], gy, sp[1])
		var ring: MeshInstance3D = sun_rings[k]
		ring.visible = st == 1
		if ring.visible:
			# tightens from 1.4x to the true size as the burst comes, flickering faster near the end
			var left := float(Boss.sunfall_left(s)) / Boss.SUN_WARN
			var sc := 1.0 + 0.4 * left
			ring.position = pos + Vector3(0, 0.06, 0)
			ring.scale = Vector3(sc, 0.12, sc)
		var pil: MeshInstance3D = sun_pillars[k]
		pil.visible = st == 2
		if pil.visible:
			pil.position = pos + Vector3(0, 3.5, 0)
			var w := 0.85 + 0.15 * sin(t * 40.0 + k)
			pil.scale = Vector3(w, 1, w)
	sun_ring_mat.albedo_color.a = 0.45 + 0.35 * (0.5 + 0.5 * sin(t * (14.0 if Boss.sunfall_left(s) > 30 else 30.0)))

func update(s: SimState, t: float, delta: float) -> void:
	if not Boss.is_idol(s):
		visible = false
		return
	visible = true
	var dead: bool = s.boss[Boss.B_STATE] == Boss.BS_DEAD
	sink = minf(sink + delta * 0.6, 1.0) if dead else 0.0
	var gz := Boss.gaze_state(s)
	eye_mat.emission_energy_multiplier = 0.0 if dead else (12.0 if gz > 0 else 3.0 + 1.5 * sin(t * 3.0))
	var p3 := Boss.phase3(s)   # the Remix's third phase: the eyes burn red-hot
	eye_mat.emission = Color(1.0, 0.18, 0.05) if p3 else Color(1.0, 0.55, 0.15)
	if p3 and not dead: eye_mat.emission_energy_multiplier = maxf(eye_mat.emission_energy_multiplier, 7.0 + 3.0 * sin(t * 8.0))
	_update_sunfall(s, t)
	var col := FighterView.sim_to_world(Boss.gaze_x(s), 0, 0)
	mark.visible = gz == 1
	mark.position = Vector3(col.x, 0.06, 0)
	mark_mat.albedo_color.a = 0.3 + 0.3 * (0.5 + 0.5 * sin(t * 18.0))
	beam.visible = gz == 2
	beam.position = Vector3(col.x, 0.8, -2.0)
	beam.scale = Vector3(0.8 + 0.2 * sin(t * 40.0), 1, 1)
	var fl: float = s.boss[Boss.B_FLASH] / 8.0
	for h in 2:
		var hd: Array = Boss.hand(s, h)
		var hv: Dictionary = hands[h]
		var root: Node3D = hv["root"]
		var target := FighterView.sim_to_world(hd[0], hd[1], hd[2])
		target.y -= sink * 3.0
		root.position = root.position.lerp(target, 0.6) if root.position.distance_to(target) < 6.0 else target
		# the arm leans back toward the idol; a hand at rest lies flat
		root.rotation.x = 0.0 if hd[3] == Boss.H_REST else 0.25
		# raised hands are see-through, so they never hide the fight below
		var alpha := 1.0 if hd[3] == Boss.H_REST or hd[3] == Boss.H_FALL else 0.45
		for m in hv["mats"]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if alpha >= 1.0 else BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = alpha
		root.rotation.y = 0.0
		for m in hv["mats"]: m.emission_energy_multiplier = fl * 0.9 if hd[3] == Boss.H_REST else 0.0
		var ring: MeshInstance3D = hv["ring"]
		ring.visible = not dead and (hd[3] == Boss.H_HOVER or hd[3] == Boss.H_FALL)
		if ring.visible:
			var gy: int = maxi(Stage.surface_below(s, hd[0], hd[2], Boss.HAND_Y - 200), 0)
			ring.position = FighterView.sim_to_world(hd[0], gy, hd[2]) + Vector3(0, 0.05, 0)
			var urgent: bool = hd[3] == Boss.H_FALL or hd[4] < 30
			var k := 1.0 if not urgent else 0.85 + 0.15 * sin(t * 30.0)
			ring.scale = Vector3(k, 0.1, k)
			hv["ring_mat"].albedo_color.a = 0.85 if urgent else 0.35
