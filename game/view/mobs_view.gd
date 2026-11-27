## The Clockwork Gauntlet's wind-up soldiers, drawn from primitives and posed from SimState.mobs
## every frame (view only): marching legs and a turning wind-up key, the club raised on the wind-up
## and brought down on the swing, a white flash when hit, and a topple when broken.
class_name MobsView
extends Node3D

var soldiers: Array = []   # [{root, body, arm, leg_l, leg_r, key, mats, fall}]

func _mat(c: Color, metal := 0.0, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	m.emission_enabled = true
	m.emission = Color(1, 1, 1)
	m.emission_energy_multiplier = 0.0
	return m

func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new(); c.top_radius = rt; c.bottom_radius = rb; c.height = h; c.radial_segments = 12
	mi.mesh = c; mi.material_override = m; mi.position = pos; mi.rotation = rot
	parent.add_child(mi)
	return mi

func _ball(parent: Node3D, r: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0; s.radial_segments = 12; s.rings = 6
	mi.mesh = s; mi.material_override = m; mi.position = pos
	parent.add_child(mi)
	return mi

func build() -> void:
	var coats := [Color(0.72, 0.14, 0.12), Color(0.15, 0.28, 0.6), Color(0.2, 0.45, 0.25)]
	for i in Mobs.MAX:
		var wood := _mat(Color(0.75, 0.55, 0.35), 0.0, 0.6)
		var coat := _mat(coats[i % coats.size()], 0.0, 0.55)
		var brass := _mat(Color(0.85, 0.65, 0.3), 1.0, 0.3)
		var black := _mat(Color(0.05, 0.05, 0.06), 0.2, 0.4)
		var root := Node3D.new()
		add_child(root)
		var body := Node3D.new()
		root.add_child(body)
		var leg_l := Node3D.new(); leg_l.position = Vector3(-0.15, 0.7, 0); body.add_child(leg_l)
		var leg_r := Node3D.new(); leg_r.position = Vector3(0.15, 0.7, 0); body.add_child(leg_r)
		for lg in [leg_l, leg_r]:
			_cyl(lg, 0.08, 0.09, 0.66, Vector3(0, -0.33, 0), wood)
			_cyl(lg, 0.1, 0.1, 0.1, Vector3(0, -0.66, -0.04), black)
		_cyl(body, 0.27, 0.3, 0.62, Vector3(0, 1.0, 0), coat)                   # coat (a painted barrel)
		_cyl(body, 0.31, 0.31, 0.06, Vector3(0, 0.8, 0), brass)                 # belt
		for k in 3: _ball(body, 0.03, Vector3(0, 0.92 + k * 0.12, -0.29), brass)  # buttons
		_ball(body, 0.2, Vector3(0, 1.48, 0), wood)                             # head
		_ball(body, 0.035, Vector3(-0.07, 1.52, -0.18), black)                  # painted eyes
		_ball(body, 0.035, Vector3(0.07, 1.52, -0.18), black)
		_cyl(body, 0.15, 0.17, 0.36, Vector3(0, 1.8, 0), black)                 # shako hat
		_ball(body, 0.05, Vector3(0, 1.72, -0.16), brass)
		var key := Node3D.new(); key.position = Vector3(0, 1.05, 0.34); body.add_child(key)   # wind-up key
		_cyl(key, 0.03, 0.03, 0.2, Vector3(0, 0, 0.08), brass, Vector3(PI / 2, 0, 0))
		_cyl(key, 0.11, 0.11, 0.03, Vector3(0, 0, 0.2), brass, Vector3(0, 0, PI / 2))
		_cyl(body, 0.06, 0.07, 0.5, Vector3(-0.34, 1.0, 0), coat, Vector3(0, 0, 0.15))     # left arm
		var arm := Node3D.new(); arm.position = Vector3(0.34, 1.22, 0); body.add_child(arm)   # right arm + club
		_cyl(arm, 0.06, 0.07, 0.5, Vector3(0, -0.25, 0), coat)
		_cyl(arm, 0.05, 0.09, 0.75, Vector3(0, -0.5, -0.32), wood, Vector3(PI / 2 + 0.3, 0, 0))
		root.visible = false
		soldiers.append({"root": root, "body": body, "arm": arm, "leg_l": leg_l, "leg_r": leg_r, "key": key,
			"mats": [wood, coat, brass, black], "fall": 0.0})

func update(s: SimState, t: float, delta: float) -> void:
	if not Mobs.active(s):
		visible = false
		return
	visible = true
	for i in Mobs.MAX:
		var sd: Dictionary = soldiers[i]
		var root: Node3D = sd["root"]
		var on: bool = s.mobs[Mobs.idx(i, Mobs.M_ACTIVE)] == 1
		if not on:
			root.visible = false
			sd["fall"] = 0.0
			continue
		var target := FighterView.sim_to_world(s.mobs[Mobs.idx(i, Mobs.M_X)], s.mobs[Mobs.idx(i, Mobs.M_Y)], s.mobs[Mobs.idx(i, Mobs.M_Z)])
		if not root.visible: root.position = target
		root.visible = true
		root.position = root.position.lerp(target, 0.5)
		root.rotation.y = lerp_angle(root.rotation.y, FighterView.face_to_yaw(s.mobs[Mobs.idx(i, Mobs.M_FACE)]), 0.3)
		var st: int = s.mobs[Mobs.idx(i, Mobs.M_STATE)]
		var tm: int = s.mobs[Mobs.idx(i, Mobs.M_TIMER)]
		var body: Node3D = sd["body"]
		var arm: Node3D = sd["arm"]
		var walk := st == Mobs.MS_WALK
		var ph := t * 9.0 + i
		sd["leg_l"].rotation.x = sin(ph) * 0.5 if walk else 0.0
		sd["leg_r"].rotation.x = -sin(ph) * 0.5 if walk else 0.0
		body.position.y = absf(sin(ph)) * 0.04 if walk else 0.0
		sd["key"].rotation.z += delta * (6.0 if walk else 1.5)
		match st:
			Mobs.MS_WIND: arm.rotation.x = lerpf(0.0, 2.4, clampf(1.0 - float(tm) / Mobs.WIND, 0.0, 1.0))
			Mobs.MS_SWING: arm.rotation.x = lerpf(2.4, -1.1, clampf(1.0 - float(tm) / Mobs.SWING, 0.0, 1.0))
			_: arm.rotation.x = lerpf(arm.rotation.x, 0.0, 0.2)
		body.rotation.x = 0.25 if st == Mobs.MS_HURT and tm > Mobs.HURT - 8 else 0.0
		if st == Mobs.MS_DOWN:
			sd["fall"] = minf(sd["fall"] + delta * 3.0, 1.0)
			body.rotation.x = sd["fall"] * sd["fall"] * 1.45
			root.position.y = target.y - (0.0 if tm > 25 else (25 - tm) / 25.0 * 0.6)
		else:
			sd["fall"] = 0.0
		var fl: float = s.mobs[Mobs.idx(i, Mobs.M_FLASH)] / 8.0
		for m in sd["mats"]: m.emission_energy_multiplier = fl * 0.8
