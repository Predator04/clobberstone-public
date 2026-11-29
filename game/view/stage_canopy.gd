## Canopy Village: log decks high in giant jungle trees on a bright morning, the misty valley far below. Everything
## that collides comes from the sim layout (Stage.LAYOUTS[PH_CANOPY]); this file dresses it and animates it: the four
## decks (log-cabin towers going down into the mist, the deck texture on top, a log rim along the gap, rope rails at the
## arena's edge), the rope net strung across the gap below them (moss, leaves; the valley's mist under it), the four
## sagging plank-and-rope bridges (they wobble when hit, lose planks as they weaken, snap into two halves hanging from
## the decks and swing back up as they are rebuilt), the two huts ("canopy_hut", a plank lookout built over the
## thatch: the roof's high ground), the six mushrooms ("canopy_mushroom", squashing as they throw someone), the zip
## line (a post with a pulley past the far corner, the cable across to an anchor past deck N, a pulley and bar over
## each rider's hands), the giant trunks in the corners with the coconut branches over each deck (they shake, drop
## leaves and then their coconuts; the zone is ringed on the deck), dappled leaf shade from a canopy above the camera.
class_name StageCanopy
extends StageSkyhook

const DY := Stage.DECK_Y / 1000.0
const HALF := 8.5
const TOWER_FOOT := -16.0            # the deck towers go down this far into the mist
const BRANCH_H := 4.3                # the coconut branches hang this far over their deck (any higher and, from the
                                     # fight camera, the near deck's seemed to hang over the middle of the arena)
const SAG := 0.1                     # a bridge's planks sag this much in the middle (the sim's top is flat)

var bridges: Array = []      # [{i, whole: Node3D, halves: [[pivot, axis Vector3, sign]], planks: [MeshInstance3D], home: Vector3}]
var mushrooms: Array = []    # [{i, node: Node3D}]
var trolleys: Array = []     # one per seat: a pulley and bar shown over a zip rider's hands
var branches: Array = []     # per coconut zone: {root, home_rot, nuts: [MeshInstance3D], nut_home: [Vector3], leaves, ring, ring_mat, shadow_mat, spot}
var zip_e: Dictionary = {}
var zip_wheel: Node3D
var drift: CPUParticles3D

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_CANOPY]
	_canopy_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_decks(lay["plats"])
	_net(lay["plats"])
	_bridges(lay["objs"], lay["plats"])
	_huts(lay["plats"])
	_mushrooms(lay["objs"], lay["plats"])
	_zip_line(lay["objs"][Stage.CANOPY_ZIP])
	_trees()
	_coconut_branches()
	_mist()
	_shade()
	_deck_hatches(lay.get("hatches", []))
	cur = self

## A sunny morning: a warm sun low-ish from the near left (so the fighters' faces catch it), a soft sky-blue fill, a
## light haze (CartoonLook puts the painted sky in: sky_10, the jungle valley).
func _canopy_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var ps := ProceduralSkyMaterial.new()
	ps.sky_top_color = Color(0.25, 0.55, 0.95)
	ps.sky_horizon_color = Color(0.9, 0.92, 0.8)
	ps.ground_horizon_color = Color(0.7, 0.82, 0.74)
	ps.ground_bottom_color = Color(0.4, 0.55, 0.45)
	sky.sky_material = ps
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.ssao_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(0.85, 0.92, 0.9)
	e.fog_density = 0.006
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -25, 0)
	sun.light_color = Color(1.0, 0.92, 0.76)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 150, 0)
	fill.light_color = Color(0.62, 0.8, 1.0)
	fill.light_energy = 0.3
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

## A sim box [x0, x1, z0, z1] as world [x0, x1, z0, z1] (world z runs the other way).
func _wbox(p: Array) -> Array:
	return [p[0] / 1000.0, p[1] / 1000.0, -p[3] / 1000.0, -p[2] / 1000.0]

# ------------------------------------------------------------------ the decks
## Each deck: the painted log deck on top, a log-cabin tower under it down into the mist (the same logs, darker), a
## round log rim along the edges that face the gap, a rope rail along the arena's edge, vines hanging into the gap,
## moss and leaves.
func _decks(plats: Array) -> void:
	var top_mat := _plain("canopy_deck", Color(0.7, 0.45, 0.25), 0.0, 0.85)
	var tower := _plain("canopy_tower", Color(0.42, 0.27, 0.16), 0.0, 0.95)
	var rim := _plain("canopy_rim", Color(0.55, 0.36, 0.2), 0.0, 0.85)
	var end_mat := _plain("canopy_logend", Color(0.86, 0.68, 0.45), 0.0, 0.8)
	var rope := _plain("canopy_rope", Color(0.82, 0.7, 0.48), 0.0, 0.9)
	var post := _plain("canopy_post", Color(0.45, 0.3, 0.18), 0.0, 0.9)
	var vine := _plain("canopy_vine", Color(0.25, 0.55, 0.2), 0.0, 0.9)
	var moss := _plain("canopy_moss", Color(0.35, 0.6, 0.22), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1010
	for k in Stage.CANOPY_DECKS:
		var p: Array = plats[k]
		var b := _wbox(p)
		var top: float = p[4] / 1000.0
		# outward past the arena's edge (the deck carries on a little there, under the rail)
		var ex0: float = b[0] - (0.5 if b[0] <= -HALF + 0.01 else 0.0)
		var ex1: float = b[1] + (0.5 if b[1] >= HALF - 0.01 else 0.0)
		var ez0: float = b[2] - (0.5 if b[2] <= -HALF + 0.01 else 0.0)
		var ez1: float = b[3] + (0.5 if b[3] >= HALF - 0.01 else 0.0)
		var c := Vector3((ex0 + ex1) / 2, 0, (ez0 + ez1) / 2)
		_box(Vector3(ex1 - ex0, 0.3, ez1 - ez0), c + Vector3(0, top - 0.15, 0), top_mat)
		var th := top - 0.3 - TOWER_FOOT
		_box(Vector3(b[1] - b[0], th, b[3] - b[2]), Vector3((b[0] + b[1]) / 2, TOWER_FOOT + th / 2, (b[2] + b[3]) / 2), tower)
		# the edges: [from, to, fixed, along x?, faces the gap?]
		var edges := [[b[0], b[1], b[2], true], [b[0], b[1], b[3], true], [b[2], b[3], b[0], false], [b[2], b[3], b[1], false]]
		for ed in edges:
			var fixed: float = ed[2]
			var on_edge: bool = absf(absf(fixed) - HALF) < 0.01
			var a0: float = ed[0]
			var a1: float = ed[1]
			var mid := (a0 + a1) / 2
			var len := a1 - a0
			if on_edge:   # the arena's edge: a rope rail on short posts, just outside it
				var out := signf(fixed) * 0.25
				var n := int(len / 1.6) + 1
				for j in n + 1:
					var u := a0 + len * j / n
					var pp := Vector3(u, 0, fixed + out) if ed[3] else Vector3(fixed + out, 0, u)
					_cyl(0.07, 0.09, 1.0, pp + Vector3(0, top + 0.4, 0), post, Vector3.ZERO, 8)
				for hgt in [0.45, 0.85]:
					var rr := _cyl(0.025, 0.025, len, Vector3(mid, top + hgt, fixed + out) if ed[3] else Vector3(fixed + out, top + hgt, mid), rope,
							Vector3(0, 0, PI / 2) if ed[3] else Vector3(PI / 2, 0, 0), 6)
					_flat(rr)
			else:   # facing the gap: a fat log along the rim, its ends showing; vines hanging down the tower
				var lg := _cyl(0.2, 0.2, len + 0.3, Vector3(mid, top - 0.12, fixed) if ed[3] else Vector3(fixed, top - 0.12, mid), rim,
						Vector3(0, 0, PI / 2) if ed[3] else Vector3(PI / 2, 0, 0), 12)
				lg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				for sgn in [-1.0, 1.0]:
					var endp := Vector3(mid + sgn * (len / 2 + 0.152), top - 0.12, fixed) if ed[3] else Vector3(fixed, top - 0.12, mid + sgn * (len / 2 + 0.152))
					_cyl(0.19, 0.19, 0.01, endp, end_mat, Vector3(0, 0, PI / 2) if ed[3] else Vector3(PI / 2, 0, 0), 12)
				var nv := int(len / 0.9)
				for j in nv:
					if rng.randf() < 0.35: continue
					var u := a0 + 0.4 + rng.randf() * (len - 0.8)
					var vl := rng.randf_range(0.8, 2.6)
					var off := signf(fixed - (b[2] + b[3]) / 2 if ed[3] else fixed - (b[0] + b[1]) / 2) * 0.04
					var vp := Vector3(u, top - 0.25 - vl / 2, fixed + off) if ed[3] else Vector3(fixed + off, top - 0.25 - vl / 2, u)
					_flat(_box(Vector3(0.06, vl, 0.06), vp, vine))
					if rng.randf() < 0.6:   # a leaf or two on it
						_flat(_box(Vector3(0.22, 0.04, 0.14), vp + Vector3(0, rng.randf_range(-vl / 3, vl / 3), 0), moss, Vector3(rng.randf(), rng.randf() * 3, 0.4)))

# ------------------------------------------------------------------ the net
## The rope net across the gap (the plus shape between the decks; the stage floor): a rope mesh you can see the mist
## through, thick edge ropes where it is tied to the arena's edge, moss and fallen leaves on it.
func _net(plats: Array) -> void:
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 128:
		for x in 128:
			var dx := mini(x % 32, 32 - x % 32)
			var dy := mini(y % 32, 32 - y % 32)
			var d := mini(dx, dy)
			if d <= 3:
				var shade := 0.82 + 0.18 * float((x + y) % 7) / 6.0
				img.set_pixel(x, y, Color(0.86 * shade, 0.74 * shade, 0.52 * shade, 1.0))
			elif (dx <= 6 and dy <= 6):   # the knots
				img.set_pixel(x, y, Color(0.7, 0.58, 0.4, 1.0))
	img.generate_mipmaps()
	var net_mat := StandardMaterial3D.new()
	net_mat.albedo_texture = ImageTexture.create_from_image(img)
	net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	net_mat.alpha_scissor_threshold = 0.5
	net_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	net_mat.uv1_triplanar = true
	net_mat.uv1_world_triplanar = true
	net_mat.uv1_scale = Vector3.ONE / 1.4
	net_mat.roughness = 0.95
	net_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	net_mat.set_meta("painted", true)
	mats["canopy_net"] = net_mat
	var g := 2.4   # the gap's half width (the decks start there)
	for r in [[-g, g, -HALF, HALF], [-HALF, -g, -g, g], [g, HALF, -g, g]]:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(r[1] - r[0], r[3] - r[2])
		mi.mesh = pm
		mi.material_override = net_mat
		mi.position = Vector3((r[0] + r[1]) / 2, 0.0, (r[2] + r[3]) / 2)
		cur.add_child(mi)
	# a faint green shadow-catcher under it (the net reads as something, the mist shows through its holes)
	var under := _glow(Color(0.5, 0.72, 0.6), 0.0, 0.28)
	under.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	for r in [[-g, g, -HALF, HALF], [-HALF, -g, -g, g], [g, HALF, -g, g]]:
		_flat(_box(Vector3(r[1] - r[0], 0.01, r[3] - r[2]), Vector3((r[0] + r[1]) / 2, -0.35, (r[2] + r[3]) / 2), under))
	# thick ropes where the arms meet the arena's edge, on stakes
	var rope := _plain("canopy_rope", Color(0.82, 0.7, 0.48), 0.0, 0.9)
	var post := _plain("canopy_post", Color(0.45, 0.3, 0.18), 0.0, 0.9)
	for side in [[Vector3(-HALF - 0.15, 0.05, 0), Vector3(0, 0, 1)], [Vector3(HALF + 0.15, 0.05, 0), Vector3(0, 0, 1)],
			[Vector3(0, 0.05, -HALF - 0.15), Vector3(1, 0, 0)], [Vector3(0, 0.05, HALF + 0.15), Vector3(1, 0, 0)]]:
		var at: Vector3 = side[0]
		var along: Vector3 = side[1]
		_flat(_cyl(0.06, 0.06, 2 * g, at, rope, Vector3(PI / 2, 0, 0) if along.z > 0.5 else Vector3(0, 0, PI / 2), 8))
		for sgn in [-1.0, 1.0]:
			_cyl(0.1, 0.12, 1.6, at + along * sgn * g + Vector3(0, 0.3, 0), post, Vector3.ZERO, 8)
	# moss and fallen leaves on the net
	var moss := _plain("canopy_netmoss", Color(0.24, 0.42, 0.17), 0.0, 1.0)
	var leaf := _plain("canopy_netleaf", Color(0.5, 0.48, 0.2), 0.0, 0.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2020
	var placed := 0
	while placed < 18:
		var x := rng.randf_range(-HALF + 0.5, HALF - 0.5)
		var z := rng.randf_range(-HALF + 0.5, HALF - 0.5)
		if absf(x) > g - 0.3 and absf(z) > g - 0.3: continue   # (under a deck)
		placed += 1
		var md := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = rng.randf_range(0.25, 0.6); cm.bottom_radius = cm.top_radius; cm.height = 0.03; cm.radial_segments = 12
		md.mesh = cm
		md.material_override = moss if placed % 3 != 0 else leaf
		md.position = Vector3(x, 0.01, z)
		md.scale = Vector3(1, 1, rng.randf_range(0.45, 0.9))
		md.rotation.y = rng.randf() * TAU
		cur.add_child(_flat(md))

# ------------------------------------------------------------------ the bridges
## Each bridge: planks across on two stringers, sagging a little, rope hand-lines sagging more on posts at both ends,
## hangers down to the planks. While it is broken it hangs as two halves from the decks' edges (they swing back up
## over the last moments before it is rebuilt).
func _bridges(objs: Array, plats: Array) -> void:
	var plank := _plain("canopy_plank", Color(0.66, 0.46, 0.27), 0.0, 0.85)
	var plank2 := _plain("canopy_plank2", Color(0.58, 0.4, 0.24), 0.0, 0.85)
	var rope := _plain("canopy_rope", Color(0.82, 0.7, 0.48), 0.0, 0.9)
	var post := _plain("canopy_post", Color(0.45, 0.3, 0.18), 0.0, 0.9)
	for i in Stage.CANOPY_BRIDGES:
		var p: Array = plats[int(objs[i]["plat"])]
		var b := _wbox(p)
		var top: float = p[4] / 1000.0
		var along_z: bool = (b[3] - b[2]) > (b[1] - b[0])
		var length: float = (b[3] - b[2]) if along_z else (b[1] - b[0])
		var width: float = (b[1] - b[0]) if along_z else (b[3] - b[2])
		var c := Vector3((b[0] + b[1]) / 2, top, (b[2] + b[3]) / 2)
		var ax := Vector3(0, 0, 1) if along_z else Vector3(1, 0, 0)    # along it
		var sx := Vector3(1, 0, 0) if along_z else Vector3(0, 0, 1)    # across it
		var whole := Node3D.new()
		whole.position = c
		cur.add_child(whole)
		var n := int(length / 0.4)
		var planks: Array = []
		for j in n:
			var u := -length / 2 + (j + 0.5) * length / n
			var sag := SAG * sin(PI * (u / length + 0.5))
			var pl := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = sx * (width - 0.1) + ax * (length / n - 0.07) + Vector3(0, 0.06, 0)
			pl.mesh = bm
			pl.material_override = plank if j % 3 != 1 else plank2
			pl.position = ax * u + Vector3(0, -0.03 - sag, 0)
			pl.rotation = Vector3(0, 0, (j % 2 - 0.5) * 0.04) if along_z else Vector3((j % 2 - 0.5) * 0.04, 0, 0)
			whole.add_child(pl)
			planks.append(pl)
		for sgn in [-1.0, 1.0]:   # the stringers under the planks' ends, and the hand-lines on posts
			var segs := 8
			for j in segs:
				var u0 := -length / 2 + j * length / segs
				var u1 := u0 + length / segs
				var y0 := -SAG * sin(PI * (u0 / length + 0.5)) - 0.08
				var y1 := -SAG * sin(PI * (u1 / length + 0.5)) - 0.08
				_seg(whole, sx * sgn * (width / 2 - 0.12) + ax * u0 + Vector3(0, y0, 0), sx * sgn * (width / 2 - 0.12) + ax * u1 + Vector3(0, y1, 0), 0.04, rope)
				var h0 := 0.95 - 0.3 * sin(PI * (u0 / length + 0.5))
				var h1 := 0.95 - 0.3 * sin(PI * (u1 / length + 0.5))
				_seg(whole, sx * sgn * (width / 2) + ax * u0 + Vector3(0, h0, 0), sx * sgn * (width / 2) + ax * u1 + Vector3(0, h1, 0), 0.03, rope)
				if j > 0:   # a hanger down to the planks
					_seg(whole, sx * sgn * (width / 2) + ax * u0 + Vector3(0, h0, 0), sx * sgn * (width / 2 - 0.12) + ax * u0 + Vector3(0, y0, 0), 0.015, rope)
			for e in [-1.0, 1.0]:   # the posts at each end (on the decks' rims)
				var pp: Vector3 = sx * sgn * (width / 2 + 0.05) + ax * e * (length / 2 + 0.15)
				var pm := _cyl(0.08, 0.1, 1.4, pp + Vector3(0, 0.45, 0), post, Vector3.ZERO, 8)
				pm.reparent(whole, false)
		# the two halves it snaps into, hanging from the decks' edges (hidden while it's whole)
		var halves: Array = []
		for e in [-1.0, 1.0]:
			var piv := Node3D.new()
			piv.position = c + ax * e * (length / 2)
			cur.add_child(piv)
			var hn := n / 2
			for j in hn:
				var u := (j + 0.5) * length / n   # from the edge inward
				var hp := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = sx * (width - 0.1) + ax * (length / n - 0.07) + Vector3(0, 0.06, 0)
				hp.mesh = bm
				hp.material_override = plank if j % 3 != 1 else plank2
				hp.position = -ax * e * u + Vector3(0, -0.03, 0)
				hp.rotation = Vector3(0, 0, (j % 2 - 0.5) * 0.25) if along_z else Vector3((j % 2 - 0.5) * 0.25, 0, 0)
				piv.add_child(hp)
			for sgn in [-1.0, 1.0]:   # frayed rope down the side
				_seg(piv, sx * sgn * (width / 2 - 0.1), sx * sgn * (width / 2 - 0.1) - ax * e * (hn * length / n + 0.3), 0.03, rope)
			piv.visible = false
			# hanging: turned 90 degrees about the edge (the way that takes its free end down, under the deck's rim)
			var down_sign := signf(sx.cross(-ax * e).dot(Vector3.DOWN))
			halves.append([piv, sx, down_sign, e])
		bridges.append({"i": i, "whole": whole, "halves": halves, "planks": planks, "home": c})

## A thin rope / pole between two points, a child of `parent` (local coordinates).
func _seg(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r; cm.bottom_radius = r
	cm.height = maxf(a.distance_to(b), 0.001)
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var mid := (a + b) / 2
	var dir := (b - a).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.999: mi.transform = Transform3D(Basis.IDENTITY, mid)
	else:
		var axis := up.cross(dir).normalized()
		var ang := acos(clampf(up.dot(dir), -1.0, 1.0))
		mi.transform = Transform3D(Basis(axis, ang), mid)
	return mi

# ------------------------------------------------------------------ the huts
## The two huts (the sim's hut blocks): the model standing on its own little deck at the deck's height, door toward
## the arena's middle; over its thatch a square plank lookout on four corner posts at the block's top (the high
## ground), a rope rail round three sides of it, a lantern.
func _huts(plats: Array) -> void:
	var plank := _plain("canopy_plank", Color(0.66, 0.46, 0.27), 0.0, 0.85)
	var post := _plain("canopy_post", Color(0.45, 0.3, 0.18), 0.0, 0.9)
	var straw := _plain("canopy_straw", Color(0.92, 0.72, 0.3), 0.0, 0.9)
	var wall := _plain("canopy_wicker", Color(0.85, 0.68, 0.42), 0.0, 0.9)
	for k in [8, 9]:
		var p: Array = plats[k]
		var b := _wbox(p)
		var top: float = p[4] / 1000.0
		var c := Vector3((b[0] + b[1]) / 2, DY, (b[2] + b[3]) / 2)
		var w: float = b[1] - b[0]
		var face := atan2(-c.x, -c.z)   # the door toward the arena's middle
		var hh := top - DY              # the block's height over the deck
		if PropModels.has("canopy_hut"):
			# its own deck sits 0.28 of its height up; the peak of its thatch just under the lookout
			var mh := hh / 0.68
			var m := PropModels.fit("canopy_hut", Vector3(0, mh, 0))
			m.position = c - Vector3(0, mh * 0.28, 0)
			m.rotation.y = face
			cur.add_child(m)
		else:
			_cyl(w * 0.42, w * 0.45, hh * 0.45, c + Vector3(0, hh * 0.225, 0), wall, Vector3.ZERO, 16)
			_cyl(0.1, w * 0.62, hh * 0.55, c + Vector3(0, hh * 0.45 + hh * 0.275, 0), straw, Vector3.ZERO, 16)
		# the lookout: planks over the block's footprint, its top the block's top
		var deck_n := 7
		for j in deck_n:
			var z := -w / 2 + (j + 0.5) * w / deck_n
			_box(Vector3(w + 0.1, 0.12, w / deck_n - 0.04), c + Vector3(0, hh - 0.06, z), plank)
		for sx in [-1.0, 1.0]:
			_box(Vector3(0.14, 0.16, w + 0.12), c + Vector3(sx * (w / 2 - 0.05), hh - 0.16, 0), post)
			for sz in [-1.0, 1.0]:   # corner posts from the deck up through the thatch
				_cyl(0.09, 0.11, hh - 0.1, c + Vector3(sx * (w / 2 - 0.12), (hh - 0.1) / 2, sz * (w / 2 - 0.12)), post, Vector3.ZERO, 8)
				_cyl(0.06, 0.07, 0.8, c + Vector3(sx * (w / 2 + 0.02), hh + 0.4, sz * (w / 2 + 0.02)), post, Vector3.ZERO, 8)
		var rope := _plain("canopy_rope", Color(0.82, 0.7, 0.48), 0.0, 0.9)
		# a rope rail round the outer two sides (the ones toward the arena's edge: the camera sees in over the others)
		var ox := signf(c.x)
		var oz := signf(c.z)
		_flat(_cyl(0.025, 0.025, w + 0.04, c + Vector3(ox * (w / 2 + 0.02), hh + 0.7, 0), rope, Vector3(PI / 2, 0, 0), 6))
		_flat(_cyl(0.025, 0.025, w + 0.04, c + Vector3(0, hh + 0.7, oz * (w / 2 + 0.02)), rope, Vector3(0, 0, PI / 2), 6))
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.8, 0.45)
		lamp.light_energy = 0.8
		lamp.omni_range = 3.5
		lamp.position = c + Vector3(-ox * 1.6, 2.0, -oz * 1.6)
		add_child(lamp)

# ------------------------------------------------------------------ the mushrooms
## The mushrooms (the sim's mushroom blocks; their pads): the model fitted to the block, its cap a little wider than
## the block and its top at the block's top. They squash and spring back as they throw someone.
func _mushrooms(objs: Array, plats: Array) -> void:
	var cap := _plain("canopy_cap", Color(0.92, 0.25, 0.15), 0.0, 0.6)
	var stem := _plain("canopy_stem", Color(0.95, 0.9, 0.78), 0.0, 0.8)
	var idx := [10, 11, 12, 13, 14, 15]
	var ids: Array = Stage.CANOPY_MUSH + [Stage.CANOPY_MUSH_TOP]
	for n in idx.size():
		var p: Array = plats[idx[n]]
		var b := _wbox(p)
		var top: float = p[4] / 1000.0
		var foot: float = 0.0 if top < DY else DY
		var w: float = b[1] - b[0]
		var node := Node3D.new()
		node.position = Vector3((b[0] + b[1]) / 2, foot, (b[2] + b[3]) / 2)
		node.rotation.y = float(n) * 1.3
		cur.add_child(node)
		if PropModels.has("canopy_mushroom"):
			node.add_child(PropModels.fit("canopy_mushroom", Vector3(w * 1.12, (top - foot) * 1.06, w * 1.12)))
		else:
			_cyl(w * 0.22, w * 0.26, (top - foot) * 0.6, Vector3(0, (top - foot) * 0.3, 0), stem).reparent(node, false)
			_cyl(w * 0.2, w * 0.56, (top - foot) * 0.45, Vector3(0, (top - foot) * 0.78, 0), cap).reparent(node, false)
		mushrooms.append({"i": ids[n], "node": node})

# ------------------------------------------------------------------ the zip line
## The zip line: a tall post with a pulley wheel just past the far deck's corner (where the cable starts, "a"), the
## cable across over the middle to an anchor post past deck N's corner, a bundle of leaves where riders drop off
## ("b"); and a pulley with a bar for each seat, shown over a rider's hands.
func _zip_line(e: Dictionary) -> void:
	zip_e = e
	var wood := _plain("canopy_post", Color(0.45, 0.3, 0.18), 0.0, 0.9)
	var iron := _plain("canopy_iron", Color(0.28, 0.29, 0.32), 0.5, 0.5)
	var rope := _plain("canopy_rope", Color(0.82, 0.7, 0.48), 0.0, 0.9)
	var vine := _plain("canopy_vine", Color(0.25, 0.55, 0.2), 0.0, 0.9)
	var leaf := _plain("canopy_leaf", Color(0.48, 0.72, 0.25), 0.0, 0.9)
	var a: Array = e["a"]
	var bb: Array = e["b"]
	var A := FighterView.sim_to_world(a[0], a[1], a[2])
	var B := FighterView.sim_to_world(bb[0], bb[1], bb[2])
	var dir := (B - A).normalized()
	var hdir := Vector3(dir.x, 0, dir.z).normalized()
	# the post: behind the cable's start, on the far deck's corner (outside the arena)
	var post_at := A - hdir * 0.75
	var hy := Stage.HIGH_Y / 1000.0
	_cyl(0.24, 0.28, A.y - hy + 0.9, Vector3(post_at.x, (A.y + hy + 0.9) / 2, post_at.z), wood, Vector3.ZERO, 12)
	for y in [hy + 1.2, A.y - 0.5]:   # iron bands
		_cyl(0.27, 0.27, 0.16, Vector3(post_at.x, y, post_at.z), iron, Vector3.ZERO, 12)
	_box(Vector3(0.9, 0.08, 0.6), Vector3(post_at.x, hy + 1.6, post_at.z) + hdir * 0.4, wood, Vector3(0, atan2(hdir.x, hdir.z), 0))   # the step
	for j in 6:   # a vine winding up it
		var y := hy + 0.4 + j * (A.y - hy) / 6.0
		var ang := j * 1.7
		_box(Vector3(0.3, 0.05, 0.12), Vector3(post_at.x + cos(ang) * 0.27, y, post_at.z + sin(ang) * 0.27), leaf, Vector3(0.3, ang, 0.5))
	zip_wheel = Node3D.new()
	zip_wheel.position = A + Vector3(0, 0.05, 0)
	zip_wheel.rotation.y = atan2(hdir.x, hdir.z) + PI / 2
	add_child(zip_wheel)
	var wheel := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.18; tor.outer_radius = 0.3
	wheel.mesh = tor
	wheel.material_override = iron
	wheel.rotation.z = PI / 2
	zip_wheel.add_child(wheel)
	_box(Vector3(0.1, 0.1, 0.8), (A + post_at) / 2 + Vector3(0, 0.05, 0), iron, Vector3(0, atan2(hdir.x, hdir.z), 0))   # its bracket
	# the cable, from the pulley across to the anchor past deck N (on past "b")
	var anchor := B + dir * (4.6 / maxf(Vector2(dir.x, dir.z).length(), 0.01))
	_seg(self, A, anchor, 0.035, rope)
	_cyl(0.18, 0.22, anchor.y - DY + 0.4, Vector3(anchor.x, (anchor.y + DY + 0.4) / 2, anchor.z), wood, Vector3.ZERO, 10)
	# where riders drop off: a bundle of leaves tied round the cable
	for j in 4:
		var off := Vector3(sin(j * 1.6) * 0.1, cos(j * 1.9) * 0.07, cos(j * 1.6) * 0.1)
		_flat(_box(Vector3(0.18, 0.04, 0.1), B + dir * 0.15 + off, vine, Vector3(j * 0.7, j * 1.1, 0.3)))
	_flat(_cyl(0.08, 0.08, 0.25, B + dir * 0.15, rope, Vector3(PI / 2, atan2(hdir.x, hdir.z), 0), 8))
	# the riders' pulleys
	for k in D.MAX_PLAYERS:
		var t := Node3D.new()
		t.visible = false
		add_child(t)
		var wm := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.06; tm.outer_radius = 0.11
		wm.mesh = tm
		wm.material_override = iron
		wm.rotation = Vector3(0, atan2(hdir.x, hdir.z) + PI / 2, PI / 2)
		t.add_child(wm)
		var strap := _seg(t, Vector3(0, -0.02, 0), Vector3(0, -0.35, 0), 0.02, rope)
		strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var bar := _seg(t, Vector3(-0.28, -0.38, 0), Vector3(0.28, -0.38, 0), 0.035, wood)
		bar.rotation.y = atan2(hdir.x, hdir.z)
		trolleys.append(t)

# ------------------------------------------------------------------ the trees
## The giant trunks in the corners past the decks (not the near one: it would stand between the camera and the
## fight), their roots going down into the mist, branches and big leafy clumps high up; more leafy crowns round the
## far side, half in the mist.
func _trees() -> void:
	var bark := _plain("canopy_bark", Color(0.4, 0.28, 0.2), 0.0, 1.0)
	var leaves_a := _plain("canopy_crown", Color(0.28, 0.58, 0.22), 0.0, 0.95)
	var leaves_b := _plain("canopy_crown2", Color(0.38, 0.68, 0.24), 0.0, 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3030
	for corner in [Vector3(-11.8, 0, -11.8), Vector3(11.8, 0, -11.8), Vector3(11.8, 0, 11.8)]:
		_cyl(1.5, 2.1, 46.0, Vector3(corner.x, 0.0, corner.z), bark, Vector3.ZERO, 18)   # from deep in the mist up past the top
		for j in 6:   # bark ridges
			var ang := j * TAU / 6 + 0.3
			_box(Vector3(0.28, 30.0, 0.28), corner + Vector3(cos(ang) * 1.62, 3.0, sin(ang) * 1.62), bark, Vector3(0, -ang, 0))
		for j in 4:   # leafy clumps up high (above the camera's view mostly)
			var cp: Vector3 = corner + Vector3(rng.randf_range(-3, 3), rng.randf_range(15, 20), rng.randf_range(-3, 3))
			_ball(cp, rng.randf_range(3.5, 5.5), leaves_a if j % 2 == 0 else leaves_b)
	# far crowns round the back, beyond the arena
	for j in 14:
		var t := float(j) / 13.0
		var p := Vector3(-14.0 + 28.0 * t, rng.randf_range(-6.0, 3.0), -16.0 - rng.randf_range(0, 6)) if j % 2 == 0 \
				else Vector3(16.0 + rng.randf_range(0, 6), rng.randf_range(-6.0, 3.0), 14.0 - 28.0 * t)
		_ball(p, rng.randf_range(3.0, 5.0), leaves_a if j % 3 != 0 else leaves_b)

func _ball(at: Vector3, r: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r; sm.height = r * 1.6
	sm.radial_segments = 14; sm.rings = 7
	mi.mesh = sm
	mi.material_override = mat
	mi.position = at
	cur.add_child(mi)

# ------------------------------------------------------------------ the coconut branches
## Over each deck's zone a branch reaches in from the nearest trunk (deck N's from off the left edge, low and thin, so
## it never blocks the view), with a cluster of coconuts and a clump of leaves at its end. It shakes and sheds leaves
## through the warning (the zone ringed on the deck), lets its coconuts go, and they bonk down, bounce and roll away.
func _coconut_branches() -> void:
	var bark := _plain("canopy_bark", Color(0.4, 0.28, 0.2), 0.0, 1.0)
	var husk := _plain("canopy_husk", Color(0.45, 0.3, 0.17), 0.0, 0.85)
	var leaves_a := _plain("canopy_crown", Color(0.28, 0.58, 0.22), 0.0, 0.95)
	var roots := [Vector3(-11.8, 0, -11.8), Vector3(-11.8, 0, -11.8), Vector3(11.8, 0, -11.8), Vector3(11.8, 0, 11.8)]   # N, L, F, R zones
	var rng := RandomNumberGenerator.new()
	rng.seed = 4040
	for k in Stage.COCO_SPOTS.size():
		var sp: Array = Stage.COCO_SPOTS[k]
		var spot := FighterView.sim_to_world(sp[0], sp[2], sp[1])
		var tip := spot + Vector3(0, BRANCH_H, 0)
		var root := Node3D.new()
		root.position = tip
		add_child(root)
		var base: Vector3 = roots[k] + Vector3(0, tip.y + 1.2, 0)
		if k == 0: base += Vector3(0, 2.5, 0)   # deck N's: a long thin one from the left trunk, higher up
		var geo: Array = []
		geo.append(_seg(root, base - tip, Vector3.ZERO, 0.32 if k != 0 else 0.18, bark))
		geo.append(_seg(root, Vector3.ZERO, (spot - base).normalized() * 1.6 + Vector3(0, 0.3, 0), 0.16, bark))
		var crown := MeshInstance3D.new()
		crown.visible = k != 0   # (no leafy clump at the end of deck N's: near the camera it filled a corner of the screen)
		var sm := SphereMesh.new()
		sm.radius = 1.0; sm.height = 0.9
		sm.radial_segments = 12; sm.rings = 6
		crown.mesh = sm
		crown.material_override = leaves_a
		crown.position = Vector3(0, 0.55, 0)
		root.add_child(crown)
		geo.append(crown)
		var nuts: Array = []
		var homes: Array = []
		for j in 7:
			var nut := MeshInstance3D.new()
			var nm := SphereMesh.new()
			nm.radius = 0.2; nm.height = 0.36
			nm.radial_segments = 10; nm.rings = 6
			nut.mesh = nm
			nut.material_override = husk
			var h := Vector3(rng.randf_range(-0.5, 0.5), -0.2 - rng.randf() * 0.25, rng.randf_range(-0.5, 0.5))
			nut.position = h
			root.add_child(nut)
			nuts.append(nut)
			homes.append(h)
		# the falling leaves (through the warning)
		var lv := CPUParticles3D.new()
		lv.amount = 40
		lv.lifetime = 2.0
		lv.emitting = false
		lv.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		lv.emission_sphere_radius = 1.4
		lv.direction = Vector3(0, -1, 0)
		lv.spread = 25.0
		lv.initial_velocity_min = 0.5
		lv.initial_velocity_max = 1.4
		lv.gravity = Vector3(0, -1.6, 0)
		lv.angular_velocity_min = -180.0
		lv.angular_velocity_max = 180.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.5, 0.8, 0.3, 1.0))
		ramp.set_color(1, Color(0.6, 0.75, 0.25, 0.0))
		lv.color_ramp = ramp
		lv.mesh = _leaf_mesh()
		lv.position = tip + Vector3(0, 0.6, 0)
		add_child(lv)
		# the zone's ring on the deck: a shadow disc and a glowing hoop
		var ring := Node3D.new()
		ring.position = spot + Vector3(0, 0.02, 0)
		add_child(ring)
		var shadow_mat := _glow(Color(0.1, 0.06, 0.0), 0.0, 0.0)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = Stage.COCO_R / 1000.0; cm.bottom_radius = cm.top_radius; cm.height = 0.01; cm.radial_segments = 48
		disc.mesh = cm
		disc.material_override = shadow_mat
		ring.add_child(_flat(disc))
		var ring_mat := _glow(Color(1.0, 0.62, 0.12), 2.6, 0.0)
		var hoop := MeshInstance3D.new()
		var tr := TorusMesh.new()
		tr.inner_radius = Stage.COCO_R / 1000.0 - 0.12; tr.outer_radius = Stage.COCO_R / 1000.0 + 0.05
		tr.rings = 48
		hoop.mesh = tr
		hoop.scale = Vector3(1, 0.12, 1)
		hoop.position = Vector3(0, 0.01, 0)
		hoop.material_override = ring_mat
		ring.add_child(_flat(hoop))
		ring.visible = false
		branches.append({"root": root, "nuts": nuts, "homes": homes, "leaves": lv, "ring": ring, "ring_mat": ring_mat, "shadow_mat": shadow_mat,
				"spot": spot, "tip": tip})
		# up over the fight it can come between the camera and someone: fade it then (update_occlusion; not the coconuts)
		pole_groups.append({"pos": tip, "mats": [], "fade": 1.0, "node": root, "geo": geo})

## A small leaf (a falling-leaf particle): a flat green diamond, both sides.
func _leaf_mesh() -> QuadMesh:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 32:
		for x in 32:
			var u := absf(x - 15.5) / 15.5
			var v := absf(y - 15.5) / 15.5
			if u * 1.6 + v * v < 1.0: img.set_pixel(x, y, Color(1, 1, 1, 1))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.set_meta("painted", true)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.22, 0.14)
	qm.material = m
	return qm

# ------------------------------------------------------------------ mist, shade, hatches
## The valley's mist under the net and round the towers: soft round sheets at a few depths, thicker the deeper; a few
## leaves drifting across the arena.
func _mist() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128; gt.height = 128
	for layer in [[-2.5, 30.0, 0.32], [-7.0, 50.0, 0.55], [-14.0, 80.0, 0.85]]:
		var m := StandardMaterial3D.new()
		m.albedo_texture = gt
		m.albedo_color = Color(0.86, 0.93, 0.95, layer[2])
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.set_meta("painted", true)
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(layer[1], layer[1])
		mi.mesh = pm
		mi.material_override = m
		mi.position = Vector3(0, layer[0], 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	drift = CPUParticles3D.new()
	drift.amount = 24
	drift.lifetime = 9.0
	drift.preprocess = 9.0
	drift.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(10, 0.5, 10)
	drift.direction = Vector3(1, -0.3, 0.4)
	drift.spread = 30.0
	drift.initial_velocity_min = 0.4
	drift.initial_velocity_max = 0.9
	drift.gravity = Vector3(0, -0.25, 0)
	drift.angular_velocity_min = -90.0
	drift.angular_velocity_max = 90.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.55, 0.8, 0.3, 0.0))
	ramp.add_point(0.15, Color(0.55, 0.8, 0.3, 1.0))
	ramp.add_point(0.85, Color(0.7, 0.75, 0.25, 1.0))
	ramp.set_color(1, Color(0.7, 0.7, 0.25, 0.0))
	drift.color_ramp = ramp
	drift.mesh = _leaf_mesh()
	drift.position = Vector3(0, 9.0, 0)
	add_child(drift)

## Dappled leaf shade: a sheet of leafy holes high over the arena (above the camera's view) that only casts shadows.
func _shade() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.045
	noise.seed = 77
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var v := noise.get_noise_2d(x, y)
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if v > -0.35 else 0.0))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.uv1_scale = Vector3(3, 3, 1)
	m.set_meta("painted", true)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	mi.mesh = pm
	mi.material_override = m
	mi.position = Vector3(2.0, 24.0, -2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(mi)

## The item hatches, on the decks: a round lid in a rope ring.
func _deck_hatches(list: Array) -> void:
	var dark := _plain("hatch", Color(0.13, 0.1, 0.08), 0.2, 0.75)
	var rope := _plain("canopy_rope", Color(0.82, 0.7, 0.48), 0.0, 0.9)
	var s0 := Stage.LAYOUTS[Stage.PH_CANOPY]
	for h in list:
		var top := 0
		for k in Stage.CANOPY_DECKS:
			var p: Array = s0["plats"][k]
			if h[0] >= p[0] and h[0] <= p[1] and h[1] >= p[2] and h[1] <= p[3]: top = p[4]
		var at := FighterView.sim_to_world(h[0], top, h[1])
		_flat(_cyl(0.6, 0.6, 0.02, at + Vector3(0, 0.012, 0), dark, Vector3.ZERO, 20))
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.6; tor.outer_radius = 0.7
		ring.mesh = tor
		ring.scale = Vector3(1, 0.4, 1)
		ring.material_override = rope
		ring.position = at + Vector3(0, 0.02, 0)
		cur.add_child(_flat(ring))

# ------------------------------------------------------------------ every frame
func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	_update_bridges(s)
	_update_mushrooms(s)
	_update_zip(s)
	_update_coconuts(s)

func _update_bridges(s: SimState) -> void:
	for br in bridges:
		var i: int = br["i"]
		var broken := Sim.obj_state(s, i) == 1
		var whole: Node3D = br["whole"]
		var left := Sim.obj_field(s, i, D.O_TIMER)
		var rising := broken and left <= 24   # (the halves swing back up just before it's rebuilt)
		whole.visible = not broken
		for hv in br["halves"]:
			var piv: Node3D = hv[0]
			var axis: Vector3 = hv[1]
			var dsign: float = hv[2]
			var e: float = hv[3]
			piv.visible = broken
			if broken:
				var since: int = s.frame - Sim.obj_last(s, i)
				var down := minf(1.0, float(since) / 10.0)                    # they drop fast ...
				var swing := 0.12 * sin(phase_t * 3.0 + e) * maxf(0.0, 1.0 - float(since) / 120.0)   # ... and sway a while
				if rising: down = float(left) / 24.0
				piv.transform.basis = Basis(axis, dsign * (PI / 2 * down * 0.94 + swing))
		if broken:
			br["hp_seen"] = 3
			continue
		# whole: a hit sets it bouncing a moment (view-side: the hits leave only O_HP behind); weakened, planks are missing
		var hp := Sim.obj_field(s, i, D.O_HP)
		if hp < int(br.get("hp_seen", 3)): br["wob"] = 1.0
		br["hp_seen"] = hp
		var wob: float = br.get("wob", 0.0)
		br["wob"] = maxf(0.0, wob - 0.035)
		var home: Vector3 = br["home"]
		whole.position = home + Vector3(0, -0.07 * wob * sin(phase_t * 30.0), 0)
		var planks: Array = br["planks"]
		var gone := 0 if hp >= 3 else (2 if hp == 2 else 5)
		for j in planks.size():
			(planks[j] as MeshInstance3D).visible = not (gone > 0 and ((j * 7 + i * 3) % planks.size()) < gone)

func _update_mushrooms(s: SimState) -> void:
	for m in mushrooms:
		var node: Node3D = m["node"]
		var last := Sim.obj_last(s, int(m["i"]))
		var since: int = s.frame - last
		var sq := 1.0
		if last >= 0 and since < 30:
			var u := float(since) / 30.0
			sq = 1.0 - 0.28 * sin(PI * minf(u * 3.0, 1.0)) * (1.0 - u) + 0.12 * sin(u * TAU * 1.5) * (1.0 - u)
		node.scale = Vector3(1.0 + (1.0 - sq) * 0.5, sq, 1.0 + (1.0 - sq) * 0.5)

func _update_zip(s: SimState) -> void:
	var L := Sim.obj_field(s, Stage.CANOPY_ZIP, D.O_A)
	var any := false
	for k in trolleys.size():
		var t: Node3D = trolleys[k]
		var on := k < s.fighters.size() and s.fighters[k][D.F_ACTIVE] == 1 and s.fighters[k][D.F_STATE] == D.S_ZIP and s.fighters[k][D.F_POLE] == Stage.CANOPY_ZIP
		t.visible = on
		if on:
			any = true
			var q := Sim.zip_point(zip_e, L, s.fighters[k][D.F_PANG])
			t.position = FighterView.sim_to_world(q[0], q[1], q[2]) + Vector3(0, 0.1, 0)
	if zip_wheel != null and any: zip_wheel.rotation.x += 0.4

func _update_coconuts(s: SimState) -> void:
	var st := Stage.coco_state(s)
	var which := Stage.coco_which(s)
	var t := s.stage_timer % Stage.COCO_EVERY
	for k in branches.size():
		var br: Dictionary = branches[k]
		var root: Node3D = br["root"]
		var ring: Node3D = br["ring"]
		var lv: CPUParticles3D = br["leaves"]
		var nuts: Array = br["nuts"]
		var homes: Array = br["homes"]
		var mine := k == which and st != 0
		var shake := 0.0
		if mine and st == 1:
			var u := float(t - Stage.COCO_WARN_AT) / float(Stage.COCO_DROP_AT - Stage.COCO_WARN_AT)
			shake = (0.03 + 0.09 * u) * sin(phase_t * (14.0 + 10.0 * u))
		root.rotation = Vector3(shake, 0, shake * 0.7) + Vector3(0.015 * sin(phase_t * 0.8 + k), 0, 0)
		lv.emitting = mine and st == 1
		ring.visible = mine and (st == 1 or st == 2)
		if ring.visible:
			var pulse := 0.5 + 0.5 * sin(phase_t * (9.0 if st == 1 else 20.0))
			(br["ring_mat"] as StandardMaterial3D).albedo_color.a = 0.45 + 0.45 * pulse
			(br["shadow_mat"] as StandardMaterial3D).albedo_color.a = 0.2 + 0.35 * float(t - Stage.COCO_WARN_AT) / float(Stage.COCO_HIT_AT - Stage.COCO_WARN_AT)
		for j in nuts.size():
			var nut: MeshInstance3D = nuts[j]
			var home: Vector3 = homes[j]
			if not mine or st == 1:
				nut.position = home + (Vector3(sin(phase_t * 21.0 + j) * 0.04, 0, 0) if mine else Vector3.ZERO)
				nut.visible = true
				nut.scale = Vector3.ONE
			elif st == 2:   # falling: from the branch to the deck (the zone spread a little wider than the cluster)
				var u := float(t - Stage.COCO_DROP_AT) / float(Stage.COCO_HIT_AT - Stage.COCO_DROP_AT)
				var land := Vector3(home.x * 2.6, -BRANCH_H + 0.2, home.z * 2.6)
				nut.position = home.lerp(land, u * u)
			else:   # landed: a bounce, then rolling out of the zone and shrinking away
				var u := float(t - Stage.COCO_HIT_AT) / float(Stage.COCO_DONE_AT - Stage.COCO_HIT_AT)
				var out := Vector3(home.x, 0, home.z).normalized() if Vector2(home.x, home.z).length() > 0.01 else Vector3(1, 0, 0)
				var land := Vector3(home.x * 2.6, -BRANCH_H + 0.2, home.z * 2.6)
				nut.position = land + out * u * 1.6 + Vector3(0, 0.6 * absf(sin(PI * minf(u * 2.0, 1.0))) * (1.0 - u), 0)
				nut.scale = Vector3.ONE * clampf(1.4 - u * 1.4, 0.01, 1.0)
				nut.visible = u < 0.98

## Camera shake: the coconuts landing; a bridge snapping.
func shake(s: SimState) -> float:
	var t := s.stage_timer % Stage.COCO_EVERY
	if Stage.coco_state(s) == 3 and t < Stage.COCO_HIT_AT + 10: return 0.12 * (1.0 - float(t - Stage.COCO_HIT_AT) / 10.0)
	for i in Stage.CANOPY_BRIDGES:
		if Sim.obj_state(s, i) == 1 and s.frame - Sim.obj_last(s, i) < 6: return 0.05
	return 0.0
