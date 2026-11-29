extends Node3D
class_name GadgetView
## Looks for the gadgets added in the items-and-economy pass (Gust Fan, Grapple Hook, Cream Pie, Spring Boots,
## Magnet, Thunder Drum, Rocket Hammer, Cyclone Bomb, Storm Blade), built from primitives like main.gd's other
## items, plus their effects: the gust, the hook and its rope, the cyclone's whirlwind, the drum's shockwave, and
## the charms worn (spring coils under the feet, a magnet ring, cream on the face).
## main.gd's _draw_items asks has() / build() / pose() for the item nodes and calls GadgetView.tick(self) once a
## frame (it makes its own child node the first time).

const KINDS := [Sim.IK_GUSTFAN, Sim.IK_GUST, Sim.IK_GRAPPLE, Sim.IK_HOOK, Sim.IK_PIE, Sim.IK_SPRINGBOOTS, Sim.IK_MAGNET,
	Sim.IK_DRUM, Sim.IK_ROCKETHAMMER, Sim.IK_CYCLONEBOMB, Sim.IK_STORMBLADE]

static var _mats: Dictionary = {}

var main: Node3D = null
var buff_nodes: Array = []      # per seat: [coils, magnet ring, cream]
var ropes: Dictionary = {}      # item index -> rope MeshInstance3D
var rings: Array = []           # [node, age] drum shockwaves
var last_drum: Dictionary = {}  # seat -> sim frame of the last beat drawn
var last_storm: Dictionary = {}

static func has(kind: int) -> bool:
	return kind in KINDS

## The view's own child under main (made on first use) updated for this frame.
static func tick(m: Node3D) -> void:
	var gv: GadgetView = m.get_node_or_null("GadgetView")
	if gv == null:
		gv = GadgetView.new()
		gv.name = "GadgetView"
		gv.main = m
		m.add_child(gv)
	gv._update()

static func _mat(key: String, c: Color, metal := 0.0, rough := 0.6, emit := Color.BLACK, emit_e := 0.0, alpha := 1.0) -> StandardMaterial3D:
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, alpha)
	m.metallic = metal
	m.roughness = rough
	if alpha < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	_mats[key] = m
	return m

static func _cyl(r: float, h: float, mat: Material, pos: Vector3, rot := Vector3.ZERO, r2 := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r if r2 < 0.0 else r2; c.height = h; c.radial_segments = 16
	mi.mesh = c; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	return mi

static func _box(size: Vector3, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = size
	mi.mesh = b; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	return mi

static func _ball(r: float, mat: Material, pos: Vector3, squash := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0 * squash
	mi.mesh = s; mi.material_override = mat; mi.position = pos
	return mi

static func _ring(r_in: float, r_out: float, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new(); t.inner_radius = r_in; t.outer_radius = r_out; t.rings = 24; t.ring_segments = 8
	mi.mesh = t; mi.material_override = mat; mi.position = pos; mi.rotation = rot
	return mi

## A model for one of the gadget kinds (item origin at its grip / base).
static func build(kind: int) -> Node3D:
	var root := Node3D.new()
	var gold := _mat("g_gold", Color(1.0, 0.76, 0.3), 1.0, 0.25, Color(0.5, 0.32, 0.05), 0.4)
	var iron := _mat("g_iron", Color(0.2, 0.19, 0.18), 0.9, 0.45)
	var wood := _mat("g_wood", Color(0.55, 0.36, 0.22), 0.0, 0.8)
	match kind:
		Sim.IK_GUSTFAN:   # a folding paper fan, red and cream ribs on a gold pivot
			for k in 7:
				var a := -0.9 + k * 0.3
				var rib := _box(Vector3(0.12, 0.62, 0.02), _mat("g_fan%d" % (k % 2), Color(0.9, 0.2, 0.18) if k % 2 == 0 else Color(1.0, 0.93, 0.78), 0.0, 0.7), Vector3(sin(a) * 0.3, 0.3 + cos(a) * 0.3, 0), Vector3(0, 0, -a))
				root.add_child(rib)
			root.add_child(_cyl(0.05, 0.06, gold, Vector3(0, 0.02, 0), Vector3(PI / 2, 0, 0)))
			root.add_child(_cyl(0.03, 0.3, wood, Vector3(0, -0.14, 0)))
		Sim.IK_GUST:      # a pale swirl of wind
			var air := _mat("g_gust", Color(0.85, 0.95, 1.0), 0.0, 1.0, Color(0.6, 0.85, 1.0), 1.2, 0.45)
			air.cull_mode = BaseMaterial3D.CULL_DISABLED
			root.add_child(_ring(0.45, 0.62, air, Vector3.ZERO, Vector3(PI / 2, 0, 0)))
			root.add_child(_ring(0.25, 0.36, air, Vector3(0, 0, -0.3), Vector3(PI / 2, 0, 0)))
			root.add_child(_ring(0.62, 0.74, air, Vector3(0, 0, 0.3), Vector3(PI / 2, 0, 0)))
		Sim.IK_GRAPPLE:   # a brass hook gun: barrel along -Z with the three-pronged hook loaded
			var brass := _mat("g_brass", Color(0.78, 0.55, 0.25), 1.0, 0.3)
			root.add_child(_cyl(0.11, 0.7, brass, Vector3(0, 0, -0.1), Vector3(PI / 2, 0, 0)))
			root.add_child(_cyl(0.14, 0.18, iron, Vector3(0, 0, 0.2), Vector3(PI / 2, 0, 0)))   # the winch drum
			root.add_child(_box(Vector3(0.08, 0.26, 0.12), wood, Vector3(0, -0.18, 0.12)))
			root.add_child(_prongs(iron, Vector3(0, 0, -0.5), 0.7))
		Sim.IK_HOOK:
			root.add_child(_prongs(_mat("g_iron", Color(0.2, 0.19, 0.18), 0.9, 0.45), Vector3.ZERO, 1.0))
		Sim.IK_PIE:       # a tin of cream with a cherry on top
			root.add_child(_cyl(0.3, 0.1, _mat("g_tin", Color(0.75, 0.75, 0.78), 0.8, 0.35), Vector3(0, 0.05, 0), Vector3.ZERO, 0.24))
			root.add_child(_cyl(0.27, 0.06, _mat("g_crust", Color(0.86, 0.62, 0.32), 0.0, 0.8), Vector3(0, 0.12, 0)))
			root.add_child(_ball(0.26, _mat("g_cream", Color(1.0, 0.98, 0.94), 0.0, 0.5), Vector3(0, 0.16, 0), 0.45))
			root.add_child(_ball(0.06, _mat("g_cherry", Color(0.85, 0.08, 0.12), 0.0, 0.25, Color(0.5, 0.0, 0.02), 0.4), Vector3(0, 0.29, 0)))
		Sim.IK_SPRINGBOOTS:   # a pair of green boots on brass coils
			var boot := _mat("g_boot", Color(0.3, 0.68, 0.32), 0.0, 0.6)
			for x in [-0.14, 0.14]:
				root.add_child(_box(Vector3(0.14, 0.24, 0.3), boot, Vector3(x, 0.3, 0)))
				root.add_child(_box(Vector3(0.15, 0.08, 0.36), boot, Vector3(x, 0.18, -0.04)))
				for y in [0.04, 0.09, 0.14]:
					root.add_child(_ring(0.05, 0.075, gold, Vector3(x, y, 0)))
		Sim.IK_MAGNET:    # a red horseshoe magnet with silver tips
			var red := _mat("g_magnet", Color(0.86, 0.14, 0.12), 0.3, 0.4)
			var silver := _mat("g_silver", Color(0.85, 0.87, 0.92), 1.0, 0.2)
			root.add_child(_box(Vector3(0.5, 0.12, 0.12), red, Vector3(0, 0.06, 0)))
			for x in [-0.2, 0.2]:
				root.add_child(_box(Vector3(0.12, 0.4, 0.12), red, Vector3(x, 0.3, 0)))
				root.add_child(_box(Vector3(0.13, 0.1, 0.13), silver, Vector3(x, 0.54, 0)))
		Sim.IK_DRUM:      # a little red marching drum with gold rims and two sticks
			root.add_child(_cyl(0.3, 0.34, _mat("g_drum", Color(0.82, 0.16, 0.14), 0.2, 0.5), Vector3(0, 0.2, 0)))
			var head := _mat("g_drumhead", Color(0.98, 0.95, 0.88), 0.0, 0.7)
			root.add_child(_cyl(0.305, 0.02, head, Vector3(0, 0.38, 0)))
			for y in [0.04, 0.36]:
				root.add_child(_ring(0.29, 0.33, gold, Vector3(0, y, 0)))
			for x in [-0.12, 0.12]:
				root.add_child(_cyl(0.025, 0.5, wood, Vector3(x, 0.55, 0.05), Vector3(0.5, 0, x * 3.0)))
		Sim.IK_ROCKETHAMMER:   # the hammer with a rocket strapped behind its head
			root.add_child(_cyl(0.05, 1.25, wood, Vector3(0, 0.62, 0)))
			root.add_child(_cyl(0.25, 0.62, iron, Vector3(0, 1.32, 0), Vector3(0, 0, PI / 2)))
			var shell := _mat("g_rocket", Color(0.8, 0.22, 0.15), 0.5, 0.4)
			root.add_child(_cyl(0.13, 0.45, shell, Vector3(0, 1.32, 0.3), Vector3(PI / 2, 0, 0)))
			for a in [0.0, 2.1, 4.2]:
				root.add_child(_box(Vector3(0.02, 0.16, 0.14), gold, Vector3(sin(a) * 0.14, 1.32 + cos(a) * 0.14, 0.5), Vector3(0, 0, -a)))
			var flame := _ball(0.12, _mat("g_flame", Color(1, 0.6, 0.2), 0.0, 1.0, Color(1, 0.5, 0.1), 7.0), Vector3(0, 1.32, 0.6))
			flame.name = "flame"
			root.add_child(flame)
		Sim.IK_CYCLONEBOMB:   # a teal bomb with a swirl band and little fins
			var body := Node3D.new()
			body.name = "body"
			root.add_child(body)
			body.add_child(_ball(0.38, _mat("g_cbomb", Color(0.1, 0.42, 0.45), 0.6, 0.35, Color(0.2, 0.9, 0.9), 0.4), Vector3.ZERO))
			body.add_child(_ring(0.36, 0.42, _mat("g_cswirl", Color(0.8, 1.0, 1.0), 0.0, 0.4, Color(0.5, 1.0, 1.0), 1.5), Vector3.ZERO, Vector3(0.4, 0, 0.3)))
			body.add_child(_cyl(0.08, 0.14, iron, Vector3(0, 0.42, 0)))
			var funnel := _cyl(2.2, 3.4, _mat("g_funnel", Color(0.75, 0.95, 1.0), 0.0, 1.0, Color(0.5, 0.85, 1.0), 0.8, 0.3), Vector3(0, 1.7, 0), Vector3.ZERO, 0.35)
			(funnel.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
			funnel.name = "funnel"
			funnel.visible = false
			root.add_child(funnel)
			var inner := _cyl(1.3, 3.0, funnel.material_override, Vector3(0, 1.5, 0), Vector3.ZERO, 0.2)
			inner.name = "inner"
			inner.visible = false
			root.add_child(inner)
		Sim.IK_STORMBLADE:    # a sword of blue-violet glass that crackles
			root.add_child(_box(Vector3(0.1, 0.12, 1.4), _mat("g_storm", Color(0.45, 0.4, 1.0), 0.3, 0.1, Color(0.4, 0.55, 1.0), 2.2), Vector3.ZERO))
			root.add_child(_box(Vector3(0.36, 0.08, 0.08), gold, Vector3(0, 0, 0.62)))
			root.add_child(_cyl(0.035, 0.25, wood, Vector3(0, 0, 0.8), Vector3(PI / 2, 0, 0)))
	return root

static func _prongs(mat: Material, at: Vector3, sc: float) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.scale = Vector3.ONE * sc
	n.add_child(_cyl(0.04, 0.3, mat, Vector3.ZERO, Vector3(PI / 2, 0, 0)))
	for a in [0.0, 2.1, 4.2]:
		var p := _cyl(0.025, 0.2, mat, Vector3(sin(a) * 0.08, cos(a) * 0.08, -0.12), Vector3(PI / 2 + 0.7 * cos(a), 0.7 * sin(a), 0))
		n.add_child(p)
	return n

## Per-kind placement on top of main.gd's (pos is what main worked out). Returns the position to use.
static func pose(node: Node3D, it: PackedInt32Array, s: SimState, views: Array, pos: Vector3, t: float) -> Vector3:
	var kind: int = it[D.I_KIND]
	var st: int = it[D.I_STATE]
	var vel_yaw := FighterView.face_to_yaw(FX.atan2_q(it[D.I_VX], it[D.I_VZ])) if it[D.I_VX] != 0 or it[D.I_VZ] != 0 else 0.0
	match kind:
		Sim.IK_GUST:
			var age := 1.0 - it[D.I_TIMER] / float(Sim.GUST_LIFE)
			node.rotation = Vector3(0, vel_yaw, t * 14.0)
			node.rotation_order = EULER_ORDER_YXZ
			node.scale = Vector3.ONE * lerpf(0.8, 1.9, age)
			return FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z])
		Sim.IK_HOOK:
			node.rotation = Vector3(0, vel_yaw if it[D.I_HP] == 0 else node.rotation.y, 0)
			return FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z])
		Sim.IK_CYCLONEBOMB:
			var whirl: bool = it[D.I_USES] == Sim.CYCLONE_MARK
			var body: Node3D = _child(node, "body")
			var fun: Node3D = _child(node, "funnel")
			var inner: Node3D = _child(node, "inner")
			if body: body.visible = not whirl
			if fun: fun.visible = whirl
			if inner: inner.visible = whirl
			if st == D.IS_HELD: node.scale = Vector3.ONE * 0.7
			if whirl:
				node.rotation = Vector3(0, t * 9.0, 0)
				var k := 1.0 - it[D.I_TIMER] / float(Sim.CYCLONE_TICKS)
				node.scale = Vector3(lerpf(0.5, 1.15, minf(k * 3.0, 1.0)), 1.0, lerpf(0.5, 1.15, minf(k * 3.0, 1.0)))
				if inner: inner.rotation.y = -t * 16.0
				return FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z])
		Sim.IK_ROCKETHAMMER:
			var fl: Node3D = _child(node, "flame")
			if st == D.IS_HELD:
				var o: PackedInt32Array = s.fighters[it[D.I_OWNER]]
				var charging: bool = o[D.F_STATE] == D.S_ATTACK and o[D.F_MOVE] >= Sim.ITEM_MOVE_BASE and str(Sim._move_def(o)["name"]) == "rhammer"
				if fl: fl.scale = Vector3.ONE * ((1.6 + 0.4 * sin(t * 50.0)) if charging else 0.6)
				var yaw := FighterView.face_to_yaw(o[D.F_FACE])
				node.rotation = Vector3(-1.3 if charging else 0.45, yaw, 0)
				node.rotation_order = EULER_ORDER_YXZ
				node.scale = Vector3.ONE * 0.9
				return views[it[D.I_OWNER]].position + Vector3(0, 0.95, 0) + Vector3(0.4, 0, -0.35).rotated(Vector3.UP, yaw)
			if fl: fl.scale = Vector3.ONE * 0.4
		Sim.IK_STORMBLADE:
			if st == D.IS_HELD:
				var o2: PackedInt32Array = s.fighters[it[D.I_OWNER]]
				var y2 := FighterView.face_to_yaw(o2[D.F_FACE])
				node.rotation = Vector3(0, y2, 0)
				return views[it[D.I_OWNER]].position + Vector3(0, 1.1, 0) + Vector3(0.45, 0, -0.5 - (0.3 if o2[D.F_STATE] == D.S_ATTACK else 0.0)).rotated(Vector3.UP, y2)
		Sim.IK_DRUM:
			if st == D.IS_HELD:
				var o3: PackedInt32Array = s.fighters[it[D.I_OWNER]]
				var y3 := FighterView.face_to_yaw(o3[D.F_FACE])
				node.rotation = Vector3(0, y3, 0)
				var beat: bool = o3[D.F_STATE] == D.S_ATTACK and o3[D.F_MOVE] >= Sim.ITEM_MOVE_BASE
				return views[it[D.I_OWNER]].position + Vector3(0, 0.75 + (0.08 * absf(sin(t * 30.0)) if beat else 0.0), 0) + Vector3(0, 0, -0.5).rotated(Vector3.UP, y3)
		Sim.IK_GUSTFAN:
			if st == D.IS_HELD:
				var o4: PackedInt32Array = s.fighters[it[D.I_OWNER]]
				var y4 := FighterView.face_to_yaw(o4[D.F_FACE])
				var wave: bool = o4[D.F_STATE] == D.S_ATTACK and o4[D.F_MOVE] >= Sim.ITEM_MOVE_BASE
				node.rotation = Vector3(-0.9 * sin(t * 20.0) if wave else 0.0, y4, 0)
				node.rotation_order = EULER_ORDER_YXZ
				return views[it[D.I_OWNER]].position + Vector3(0, 1.2, 0) + Vector3(0.4, 0, -0.45).rotated(Vector3.UP, y4)
		Sim.IK_PIE:
			if st == D.IS_FLYING:
				node.rotation = Vector3(0, t * 6.0, 0)   # flies flat, cream up
	return pos

static func _child(n: Node, nm: String) -> Node3D:
	if n.get_child_count() == 0: return null
	return n.get_child(0).get_node_or_null(nm) as Node3D

# ------------------------------------------------------------------ per frame: worn charms, ropes, shockwaves

func _update() -> void:
	var s: SimState = main.get("state")
	var views: Array = main.get("fighter_views")
	if s == null: return
	var t: float = main.get("t")
	_draw_buffs(s, views, t)
	_draw_ropes(s, views)
	_draw_rings(s, views)

func _draw_buffs(s: SimState, views: Array, t: float) -> void:
	while buff_nodes.size() < s.fighters.size():
		var coils := Node3D.new()
		for x in [-0.13, 0.13]:
			for y in [0.02, 0.07, 0.12]:
				coils.add_child(_ring(0.07, 0.1, _mat("g_gold", Color(1.0, 0.76, 0.3), 1.0, 0.25, Color(0.5, 0.32, 0.05), 0.4), Vector3(x, y, 0)))
		var ring := Node3D.new()
		ring.add_child(_ring(0.62, 0.7, _mat("g_magring", Color(0.95, 0.2, 0.18), 0.4, 0.3, Color(1.0, 0.25, 0.2), 1.2, 0.7), Vector3.ZERO))
		ring.add_child(_ring(0.74, 0.78, _mat("g_magring2", Color(0.85, 0.87, 0.92), 1.0, 0.2, Color(0.7, 0.75, 1.0), 0.8, 0.6), Vector3.ZERO))
		var cream := Node3D.new()
		var cm := _mat("g_cream", Color(1.0, 0.98, 0.94), 0.0, 0.5)
		cream.add_child(_ball(0.2, cm, Vector3(0, 0, -0.12), 0.6))
		cream.add_child(_ball(0.12, cm, Vector3(0.12, -0.08, -0.14), 0.7))
		cream.add_child(_ball(0.1, cm, Vector3(-0.13, 0.05, -0.12), 0.7))
		cream.add_child(_ball(0.05, _mat("g_cherry", Color(0.85, 0.08, 0.12), 0.0, 0.25, Color(0.5, 0.0, 0.02), 0.4), Vector3(0.02, 0.1, -0.2)))
		for n in [coils, ring, cream]:
			n.visible = false
			add_child(n)
		buff_nodes.append([coils, ring, cream])
	for p in buff_nodes.size():
		var trio: Array = buff_nodes[p]
		var f: PackedInt32Array = s.fighters[p] if p < s.fighters.size() else PackedInt32Array()
		var on: bool = not f.is_empty() and f[D.F_ACTIVE] == 1 and p < views.size() and f[D.F_STATE] != D.S_KO
		var b: int = f[D.F_BUFF] if on else 0
		for k in 3: (trio[k] as Node3D).visible = on and b == [5, 6, 7][k]
		if not on or b < 5: continue
		var base: Vector3 = views[p].position
		var yaw := FighterView.face_to_yaw(f[D.F_FACE])
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		var sc: float = def["pc_scale_q12"] / 4096.0 if f[D.F_PC] > 0 else 1.0
		var hh: float = def["hurt_height"] / 1000.0 * sc
		match b:
			5:
				trio[0].position = base + Vector3(0, -0.06, 0)
				trio[0].rotation.y = yaw
				trio[0].scale = Vector3.ONE * (1.0 + 0.15 * absf(sin(t * 8.0)))
			6:
				trio[1].position = base + Vector3(0, hh * 0.5 + 0.06 * sin(t * 3.0), 0)
				trio[1].rotation = Vector3(0.25 * sin(t * 2.0), t * 4.0, 0.2)
				trio[1].scale = Vector3.ONE * sc * (1.0 + 0.06 * sin(t * 12.0))
			7:
				trio[2].position = base + Vector3(0, hh * 0.86, 0)
				trio[2].rotation.y = yaw
				var left: float = f[D.F_BUFFT] / float(Sim.PIE_TICKS)
				trio[2].scale = Vector3.ONE * sc * clampf(left * 3.0, 0.35, 1.0)

func _draw_ropes(s: SimState, views: Array) -> void:
	var seen := {}
	for i in s.items.size():
		var it: PackedInt32Array = s.items[i]
		if it[D.I_KIND] != Sim.IK_HOOK or it[D.I_STATE] == D.IS_NONE: continue
		var ow: int = it[D.I_OWNER]
		if ow < 0 or ow >= views.size(): continue
		seen[i] = true
		var rope: MeshInstance3D = ropes.get(i)
		if rope == null:
			rope = MeshInstance3D.new()
			var c := CylinderMesh.new(); c.top_radius = 0.025; c.bottom_radius = 0.025; c.height = 1.0; c.radial_segments = 6
			rope.mesh = c
			rope.material_override = _mat("g_rope", Color(0.75, 0.62, 0.42), 0.0, 0.9)
			add_child(rope)
			ropes[i] = rope
		var a: Vector3 = views[ow].position + Vector3(0, 1.1, 0)
		var b: Vector3 = FighterView.sim_to_world(it[D.I_X], it[D.I_Y], it[D.I_Z])
		var d := b - a
		var ln := d.length()
		rope.visible = ln > 0.05
		if not rope.visible: continue
		rope.position = (a + b) * 0.5
		var ay := d / ln   # the cylinder's Y axis along the rope, stretched to its length
		var ax := ay.cross(Vector3.UP if absf(ay.y) < 0.99 else Vector3.RIGHT).normalized()
		var az := ax.cross(ay)
		rope.basis = Basis(ax, ay * ln, az)
	for k in ropes.keys():
		if not seen.has(k):
			(ropes[k] as Node).queue_free()
			ropes.erase(k)

## The drum's shockwave and the Storm Blade's crackle, started off the sim (a beat's startup frame).
## Once per swing: _swing_fired remembers the swing that has sounded until the fighter winds up the next one. (It was
## keyed on the frame the swing started, worked out from the move's own frame counter; that counter stands still
## through hitstop while the sim's frame goes on, so the key changed every frame of a hit and the Storm Blade's zap
## played five to seven times per blow, every frame in the KO slow motion.)
var _swing_fired := {}   # seat -> the move whose sound has played in the swing under way
func _draw_rings(s: SimState, views: Array) -> void:
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_STATE] != D.S_ATTACK or f[D.F_MOVE] < Sim.ITEM_MOVE_BASE or p >= views.size():
			_swing_fired.erase(p)
			continue
		var m: Dictionary = Sim._move_def(f)
		var nm: String = m["name"]
		if f[D.F_SFRAME] < int(m["startup"]):   # (winding up: a new swing)
			_swing_fired.erase(p)
			continue
		if str(_swing_fired.get(p, "")) == nm: continue
		_swing_fired[p] = nm
		if nm == "drum":
			var r := _ring(0.9, 1.0, _mat("g_shock", Color(1.0, 0.95, 0.5), 0.0, 1.0, Color(1.0, 0.85, 0.3), 3.0, 0.7), views[p].position + Vector3(0, 0.3, 0))
			add_child(r)
			rings.append([r, 0.0])
			_sfx("bell", 2.0)
			_sfx("hit_heavy", -2.0)
		elif nm == "sword3" and Sim._holding(s, f, Sim.IK_STORMBLADE):
			_sfx("zap", 1.0)
		elif nm == "fan":
			_sfx("whoosh_big", 0.0)
		elif nm == "hook":
			_sfx("clank", -2.0)
	var dt := get_process_delta_time()
	for k in range(rings.size() - 1, -1, -1):
		var e: Array = rings[k]
		e[1] = float(e[1]) + dt
		var node: Node3D = e[0]
		var age: float = e[1]
		var full: float = Sim.DRUM_R / 1000.0
		node.scale = Vector3.ONE * lerpf(0.3, full, minf(age / 0.3, 1.0))
		node.visible = age < 0.45
		if age >= 0.45:
			node.queue_free()
			rings.remove_at(k)

func _sfx(name: String, vol: float) -> void:
	var sfx: Variant = main.get("sfx")
	if sfx != null: (sfx as Node).call("play", name, vol, 0.05)
