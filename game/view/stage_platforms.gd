## Visuals for moving platforms (the cargo lift), plus plain boxes for every platform in the
## debug graybox stage. Geometry comes straight from the sim layout (sim/stage.gd), so what you
## see is what you collide with; the lift follows Stage.top_of() every tick.
class_name StagePlatforms
extends Node3D

var lift_top: Node3D          # moves with the lift's top surface
var lift_column: MeshInstance3D
var lift_box: BoxMesh
var lift_light: OmniLight3D
var lift_entry: Array = []
var _lift_rect := Rect2()

## plats: a Stage layout's platform list. lifts_only: build just the moving ones (the real stage
## draws the fixed ones itself). mats: deck, side, trim, crate, band, glow (missing → plain colour).
func build(plats: Array, mats: Dictionary, lifts_only := true) -> void:
	var deck: Material = mats.get("deck", _plain(Color(0.55, 0.4, 0.28)))
	var side: Material = mats.get("side", _plain(Color(0.36, 0.26, 0.19)))
	var trim: Material = mats.get("trim", _plain(Color(0.78, 0.6, 0.3), 0.85, 0.35))
	var crate: Material = mats.get("crate", _plain(Color(0.7, 0.52, 0.34)))
	var band: Material = mats.get("band", _plain(Color(0.18, 0.17, 0.16), 0.9, 0.45))
	var glow: Material = mats.get("glow", _plain(Color(1.0, 0.75, 0.4), 0.0, 0.3, Color(1.0, 0.6, 0.25), 2.5))
	for pl in plats:
		var r := _rect(pl)
		if Stage.is_lift(pl):
			lift_entry = pl
			_build_lift(r, deck, trim, band, glow)
		elif lifts_only:
			continue
		elif pl[5] == 1:
			_build_crates(r, pl[4] / 1000.0, crate, band)
		else:
			_build_deck(r, pl[4] / 1000.0, deck, side, trim)

## Platform rectangle in world metres. Layout entries are [x0, x1, z0, z1, ...]; sim z is flipped.
func _rect(pl: Array) -> Rect2:
	var a := FighterView.sim_to_world(pl[0], 0, pl[2])
	var b := FighterView.sim_to_world(pl[1], 0, pl[3])
	return Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(b.x - a.x), absf(b.z - a.z)))

func _build_deck(r: Rect2, h: float, deck: Material, side: Material, trim: Material) -> void:
	var c := r.get_center()
	_box(Vector3(r.size.x, 0.18, r.size.y), Vector3(c.x, h - 0.09, c.y), deck)          # planked top
	_box(Vector3(r.size.x - 0.1, h - 0.18, r.size.y - 0.1), Vector3(c.x, (h - 0.18) / 2, c.y), side)
	# brass edge trim and corner posts
	var t := 0.1
	_box(Vector3(r.size.x + t, t, t), Vector3(c.x, h, r.position.y), trim)
	_box(Vector3(r.size.x + t, t, t), Vector3(c.x, h, r.end.y), trim)
	_box(Vector3(t, t, r.size.y + t), Vector3(r.position.x, h, c.y), trim)
	_box(Vector3(t, t, r.size.y + t), Vector3(r.end.x, h, c.y), trim)
	for x in [r.position.x, r.end.x]:
		for z in [r.position.y, r.end.y]:
			_box(Vector3(0.16, h, 0.16), Vector3(x, h / 2, z), trim)
	# vertical boards on the front face so the height reads at a glance
	var n := int(r.size.x / 0.9)
	for k in n:
		var x := r.position.x + (k + 0.5) * r.size.x / n
		_box(Vector3(0.05, h - 0.25, 0.04), Vector3(x, (h - 0.18) / 2, r.end.y + 0.01), trim)

func _build_crates(r: Rect2, h: float, crate: Material, band: Material) -> void:
	# 2 x 2 big cargo crates filling the footprint exactly
	var cw := r.size.x / 2
	var cd := r.size.y / 2
	for i in 2:
		for j in 2:
			var p := Vector3(r.position.x + cw * (i + 0.5), h / 2, r.position.y + cd * (j + 0.5))
			var c := _box(Vector3(cw - 0.04, h, cd - 0.04), p, crate)
			for e in [-0.42, 0.0, 0.42]:
				var b := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(cw * 1.0, 0.07, cd * 1.0)
				b.mesh = bm
				b.material_override = band
				b.position = Vector3(0, h * e, 0)
				c.add_child(b)

func _build_lift(r: Rect2, deck: Material, trim: Material, band: Material, glow: Material) -> void:
	_lift_rect = r
	var c := r.get_center()
	var tall := Stage.LIFT_HIGH / 1000.0 + 0.9
	# four guide rails with a crossbeam and a lamp on top
	for x in [r.position.x - 0.08, r.end.x + 0.08]:
		for z in [r.position.y - 0.08, r.end.y + 0.08]:
			_box(Vector3(0.14, tall, 0.14), Vector3(x, tall / 2, z), trim)
	_box(Vector3(r.size.x + 0.3, 0.14, 0.14), Vector3(c.x, tall, r.position.y - 0.08), trim)
	_box(Vector3(r.size.x + 0.3, 0.14, 0.14), Vector3(c.x, tall, r.end.y + 0.08), trim)
	var lamp := _box(Vector3(0.3, 0.25, 0.3), Vector3(c.x, tall - 0.2, r.position.y - 0.08), glow)
	lift_light = OmniLight3D.new()
	lift_light.light_color = Color(1.0, 0.65, 0.3)
	lift_light.light_energy = 1.6
	lift_light.omni_range = 6.0
	lift_light.position = lamp.position + Vector3(0, -0.3, 0)
	add_child(lift_light)
	# the moving part: a solid piston column under a planked top
	lift_column = MeshInstance3D.new()
	lift_box = BoxMesh.new()
	lift_box.size = Vector3(r.size.x - 0.12, 0.01, r.size.y - 0.12)
	lift_column.mesh = lift_box
	lift_column.material_override = trim   # riveted brass piston
	add_child(lift_column)
	lift_top = Node3D.new()
	add_child(lift_top)
	var slab := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(r.size.x, 0.16, r.size.y)
	slab.mesh = sb
	slab.material_override = deck
	slab.position = Vector3(0, -0.08, 0)
	lift_top.add_child(slab)
	for z in [-r.size.y / 2, r.size.y / 2]:
		var edge := MeshInstance3D.new()
		var eb := BoxMesh.new()
		eb.size = Vector3(r.size.x + 0.06, 0.08, 0.08)
		edge.mesh = eb
		edge.material_override = trim
		edge.position = Vector3(0, 0.0, z)
		lift_top.add_child(edge)
	for x in [-r.size.x / 2, r.size.x / 2]:
		var edge2 := MeshInstance3D.new()
		var eb2 := BoxMesh.new()
		eb2.size = Vector3(0.08, 0.08, r.size.y + 0.06)
		edge2.mesh = eb2
		edge2.material_override = trim
		edge2.position = Vector3(x, 0.0, 0)
		lift_top.add_child(edge2)
	_place_lift(0.0)

func _place_lift(h: float) -> void:
	var c := _lift_rect.get_center()
	lift_top.position = Vector3(c.x, maxf(h, 0.01), c.y)
	var col_h := maxf(h - 0.16, 0.01)
	lift_box.size.y = col_h
	lift_column.position = Vector3(c.x, col_h / 2, c.y)
	lift_column.visible = h > 0.2

func update(s: SimState) -> void:
	if lift_top == null: return
	var h := Stage.top_of(s, lift_entry) / 1000.0
	_place_lift(h)
	# lamp pulses while the lift is moving
	var moving := h > 0.0 and h < Stage.LIFT_HIGH / 1000.0
	lift_light.light_energy = 2.6 if moving and (s.frame / 10) % 2 == 0 else 1.2

func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func _plain(c: Color, metal := 0.0, rough := 0.8, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m
