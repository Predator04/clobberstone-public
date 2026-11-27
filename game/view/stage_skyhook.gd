## "Skyhook Dock": airship landing deck above the clouds. Visual only; every collision shape
## (arena size, poles, platforms) comes from sim/stage.gd, per phase, so what you see matches.
## Phases: dock -> shaking -> the dock falls away and everyone skydives -> an airship deck
## rises up underneath and the fight finishes there.
class_name StageSkyhook
extends Node3D

const DIR := "res://assets/stage/skyhook/"
## Hand-painted textures from Higgsfield (tools/hf/stage_art.json -> tools/process_stage_art.py), by material key:
## <key>.png (+ <key>_n.png normal map). A material whose key has one wears it in place of its flat colour or old
## texture; PAINT_TILE gives the size one repeat covers in metres (else the material's own tile size, or 2 m).
const PAINTED := "res://assets/stage/painted/"
const PAINT_TILE := {
	"brass": 1.2, "iron": 1.6, "crate": 1.0, "hull": 2.0, "canvas": 3.0, "brick": 1.6, "grate": 1.0, "hazard": 1.2,
	"roof": 2.0, "plaster_trim": 2.0, "depot_brick": 1.8, "depot_roof": 2.5, "depot_door": 2.0, "rock": 3.0,
	"sailcloth": 3.0, "mastwood": 1.5, "ruins_column": 3.5, "ruins_tile": 1.2, "frost_snow": 3.0, "frost_ice": 5.0,
	"frost_rock": 3.0, "arcade_tile_a": 1.6, "arcade_tile_b": 1.6, "arcade_sea": 6.0,
}

var mats := {}
var pole_groups: Array = []   # [{pos: Vector3, mats: [StandardMaterial3D], fade: float, node: Node3D}]
var cur: Node3D = null        # parent for new meshes while building a phase group
var dock: Node3D
var fall: Node3D
var deck: Node3D
var clouds: Array = []        # [MeshInstance3D, speed]
var debris: Array = []        # [Node3D, spin Vector3, speed]
var shown_phase := -1
var backdrop: Node3D
var backdrop_home := Vector3.ZERO
var phase_t := 0.0
var lifts: Array[StagePlatforms] = []   # moving platforms, updated every frame

static func available() -> bool:
	return ResourceLoader.exists(DIR + "deck_albedo.png")

func build() -> void:
	_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	_deck()
	_poles(Stage.LAYOUTS[Stage.PH_DOCK]["poles"])
	_platforms(Stage.LAYOUTS[Stage.PH_DOCK]["plats"])
	_hatches(Stage.LAYOUTS[Stage.PH_DOCK].get("hatches", []))
	# _decor() retired: loose cargo is now real, throwable props placed by the sim (Stage layouts "props")
	_airship()
	fall = Node3D.new(); add_child(fall); cur = fall
	_freefall()
	deck = Node3D.new(); add_child(deck); cur = deck
	_airship_deck()
	cur = self
	fall.visible = false
	deck.visible = false

func _tex(name: String) -> Texture2D:
	return load(DIR + name) as Texture2D

func _pbr(key: String, base: String, tile_m: float, metal: float, tint := Color.WHITE) -> StandardMaterial3D:
	if mats.has(key): return mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(base + "_albedo.png")
	m.normal_enabled = true
	m.normal_texture = _tex(base + "_normal.png")
	m.normal_scale = 1.2
	m.roughness_texture = _tex(base + "_rough.png")
	m.roughness = 1.0
	m.metallic = metal
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tile_m
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_painted(m, key, tile_m)
	mats[key] = m
	return m

func _plain(key: String, c: Color, metal := 0.0, rough := 0.8, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	if mats.has(key): return mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	_painted(m, key, 2.0)
	mats[key] = m
	return m

## Put the painted texture for this material key on it, if there is one (see PAINTED).
func _painted(m: StandardMaterial3D, key: String, tile_m: float) -> void:
	var p := PAINTED + key + ".png"
	if not ResourceLoader.exists(p): return
	m.albedo_texture = load(p)
	var pt: Color = CartoonLook.PAINT_TINT.get(key, Color.WHITE)   # (white: the painting's own colours)
	m.albedo_color = Color(pt.r, pt.g, pt.b, m.albedo_color.a)
	var n := PAINTED + key + "_n.png"
	if ResourceLoader.exists(n):
		m.normal_enabled = true
		m.normal_texture = load(n)
		m.normal_scale = 0.7
	m.roughness_texture = null
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / float(PAINT_TILE.get(key, tile_m))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.set_meta("painted", true)

func _box(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	(cur if cur != null else self).add_child(mi)
	return mi

func _cyl(r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 24, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = sides
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	(parent if parent != null else (cur if cur != null else self)).add_child(mi)
	return mi

## A painted emblem laid flat on the floor (assets/stage/painted/<nm>.png, transparent round its design), `size`
## metres across, its middle at `at` (y: just over the floor it lies on). False when the picture isn't installed.
func _floor_emblem(nm: String, size: float, at := Vector3(0, 0.014, 0)) -> bool:
	var p := PAINTED + nm + ".png"
	if not ResourceLoader.exists(p): return false
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(p)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.7
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.set_meta("painted", true)
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(cur if cur != null else self).add_child(mi)
	return true

## A scenery landmark (PropModels, assets/props3d/<nm>.glb) standing at `pos`, fitted to `size` (a side given as 0
## keeps the model's proportions), turned `yaw` radians. View only: stand it where fighters can't go. Null (and
## nothing drawn) when the model isn't installed.
func _landmark(nm: String, pos: Vector3, size: Vector3, yaw := 0.0) -> Node3D:
	if not PropModels.has(nm): return null
	var m := PropModels.fit(nm, size)
	m.position = pos
	m.rotation.y = yaw
	(cur if cur != null else self).add_child(m)
	return m

## The yaw that turns a landmark's front (+Z) back toward the camera, and the far corner of an arena `half` m
## across, pushed `out` m beyond the fighting area on both sides.
func _camera_yaw() -> float:
	var yaw := Sim.input_yaw * TAU / 4096.0
	return atan2(-sin(yaw), cos(yaw))

func _far_corner(half: float, out: float) -> Vector3:
	var yaw := Sim.input_yaw * TAU / 4096.0
	return Vector3((half + out) * signf(sin(yaw)), 0, (half + out) * signf(-cos(yaw)))

## A far wall wearing a painted bay (assets/stage/painted/<nm>.png) `bays` times side by side, every other one
## mirrored, with a pilaster of the wall's own stuff over each join. face: the middle of the wall's foot, on its
## surface; n: the wall's outward direction (the bays look back along -n). crop: the part of the picture's width
## used (its middle), for a bay narrower than the picture. False when the picture isn't installed.
func _wall_bays(nm: String, face: Vector3, n: Vector3, length: float, height: float, bays: int, pilaster: Material = null, crop := 1.0) -> bool:
	var p := PAINTED + nm + ".png"
	if not ResourceLoader.exists(p): return false
	var tangent := Vector3(1, 0, 0) if absf(n.z) > 0.5 else Vector3(0, 0, 1)
	var bw := length / bays
	for k in bays + 1:
		var u := -length / 2 + bw * k
		if pilaster != null:
			_box(Vector3(0.5, height, 0.3) if absf(n.z) > 0.5 else Vector3(0.3, height, 0.5), face + tangent * u - n * 0.1 + Vector3(0, height / 2, 0), pilaster)
		if k == bays: break
		var flip := k % 2 == 1
		var key := "bay_%s_%s" % [nm, "b" if flip else "a"]
		if not mats.has(key):
			var m := StandardMaterial3D.new()
			m.albedo_texture = load(p)
			m.roughness = 0.9
			m.emission_enabled = true          # (a little of its own light, so a wall in shadow keeps its colours)
			m.emission_texture = m.albedo_texture
			m.emission_energy_multiplier = 0.18
			m.uv1_scale = Vector3(-crop if flip else crop, 1, 1)
			m.uv1_offset = Vector3((1.0 + crop) / 2 if flip else (1.0 - crop) / 2, 0, 0)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m.set_meta("painted", true)
			mats[key] = m
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(bw, height)
		q.mesh = qm
		q.material_override = mats[key]
		q.position = face + tangent * (u + bw / 2) + Vector3(0, height / 2, 0)
		q.rotation.y = atan2(-n.x, -n.z)
		cur.add_child(q)
	return true

## Fade any pole that sits between the camera and the fight so it never hides the action.
func update_occlusion(cam: Vector3, target: Vector3, delta: float) -> void:
	var a := Vector2(cam.x, cam.z)
	var b := Vector2(target.x, target.z)
	for g in pole_groups:
		if not g["node"].is_visible_in_tree(): continue
		var p := Vector2(g["pos"].x, g["pos"].z)
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		var blocking := d < 2.2 and t < 0.92
		var want := 0.22 if blocking else 1.0
		g["fade"] = move_toward(g["fade"], want, delta * 3.0)
		for mi in g.get("geo", []):   # (a pole wearing a model: the whole mesh fades)
			(mi as GeometryInstance3D).transparency = 1.0 - g["fade"]
		for m in g["mats"]:
			m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if g["fade"] >= 0.999 else BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = g["fade"]
			if m.emission_enabled: m.emission_energy_multiplier = 3.2 * g["fade"] * g["fade"]

# -------------------------------------------------------------------
func _environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = _tex("sky.png")
	pano.energy_multiplier = 1.15
	sky.sky_material = pano
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_hdr_threshold = 1.3
	e.ssao_enabled = true
	e.ssao_intensity = 1.4
	e.ssil_enabled = true
	e.sdfgi_enabled = true
	e.fog_enabled = true
	e.fog_light_color = Color(1.0, 0.72, 0.5)
	e.fog_density = 0.0015
	e.fog_aerial_perspective = 0.6
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.08
	env.environment = e
	add_child(env)
	# low golden-hour sun from behind the deck so rim light catches the fighters
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24, 160, 0)
	sun.light_color = Color(1.0, 0.78, 0.55)
	sun.light_energy = 1.9
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	# soft cool fill from the camera side
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-50, -20, 0)
	fill.light_color = Color(0.55, 0.65, 0.95)
	fill.light_energy = 0.45
	add_child(fill)

func _deck() -> void:
	var half := Sim.ARENA_HALF / 1000.0
	var deck_half := half + 2.2
	var wood := _pbr("deck", "deck", 1.6, 0.0)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var dark_wood := _pbr("deck_dark", "deck", 1.6, 0.0, Color(0.55, 0.45, 0.38))
	# main deck slab
	_box(Vector3(deck_half * 2, 0.5, deck_half * 2), Vector3(0, -0.25, 0), wood)
	# under-structure beams (seen at the edges from the camera)
	for i in 5:
		var x := lerpf(-deck_half + 1.0, deck_half - 1.0, i / 4.0)
		_box(Vector3(0.5, 1.2, deck_half * 2 - 0.6), Vector3(x, -1.1, 0), dark_wood)
	_box(Vector3(deck_half * 2 + 0.2, 0.35, 0.35), Vector3(0, -0.4, deck_half), brass)
	_box(Vector3(deck_half * 2 + 0.2, 0.35, 0.35), Vector3(0, -0.4, -deck_half), brass)
	_box(Vector3(0.35, 0.35, deck_half * 2 + 0.2), Vector3(deck_half, -0.4, 0), brass)
	_box(Vector3(0.35, 0.35, deck_half * 2 + 0.2), Vector3(-deck_half, -0.4, 0), brass)
	# brass inlay marking the fighting area edge
	var t := 0.12
	_box(Vector3(half * 2, 0.02, t), Vector3(0, 0.005, half), brass)
	_box(Vector3(half * 2, 0.02, t), Vector3(0, 0.005, -half), brass)
	_box(Vector3(t, 0.02, half * 2), Vector3(half, 0.005, 0), brass)
	_box(Vector3(t, 0.02, half * 2), Vector3(-half, 0.005, 0), brass)
	# compass rose in the middle: the painted inlay (assets/stage/painted/compass.png) when it's installed...
	if _floor_emblem("compass", ROSE_SIZE, Vector3(0, 0.012, 0)):
		_deck_rails(deck_half, brass)
		return
	# ...else brass rings and spokes
	for r in [2.6, 2.2]:
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = r
		tor.outer_radius = r + 0.12
		tor.rings = 64
		ring.mesh = tor
		ring.material_override = brass
		ring.scale = Vector3(1, 0.15, 1)
		ring.position.y = 0.01
		cur.add_child(ring)
	for a in 4:
		_box(Vector3(0.14, 0.02, 5.4), Vector3(0, 0.01, 0), brass, Vector3(0, a * PI / 4, 0))
	_deck_rails(deck_half, brass)

const ROSE_SIZE := 6.6   # the painted compass rose, across, in metres

## Low railing around the deck rim.
func _deck_rails(deck_half: float, brass: Material) -> void:
	var rail_y := 0.9
	for side in 4:
		var along := side < 2
		var s := -1.0 if side % 2 == 0 else 1.0
		var len := deck_half * 2
		var pos := Vector3(0, rail_y, s * (deck_half - 0.15)) if along else Vector3(s * (deck_half - 0.15), rail_y, 0)
		_box(Vector3(len, 0.08, 0.08) if along else Vector3(0.08, 0.08, len), pos, brass)
		for k in 12:
			var u := lerpf(-deck_half + 0.3, deck_half - 0.3, k / 11.0)
			var p := Vector3(u, rail_y / 2, pos.z) if along else Vector3(pos.x, rail_y / 2, u)
			_cyl(0.035, 0.035, rail_y, p, brass, Vector3.ZERO, 8)

## Poles wear the lamp-post model (PropModels "lamp_post": POLE_H tall, its shaft as thick as the sim's pole) when
## it's installed; the brass cylinders below are the fallback.
const POLE_H := 8.2
func _poles(list: Array) -> void:
	for pole in list:
		var grp := Node3D.new()
		cur.add_child(grp)
		var base := FighterView.sim_to_world(pole[0], 0, pole[1])
		var r := Sim.POLE_R / 1000.0
		if PropModels.has("lamp_post"):
			var post := PropModels.column("lamp_post", POLE_H, r)
			post.position = base
			post.rotation.y = pole_groups.size() * 1.3   # (no two posts show the same face)
			grp.add_child(post)
			var geo: Array = []
			PropModels.meshes(post, geo)
			var glow := OmniLight3D.new()
			glow.light_color = Color(1.0, 0.65, 0.32)
			glow.light_energy = 2.4
			glow.omni_range = 10.0
			glow.shadow_enabled = false
			glow.position = base + Vector3(0, POLE_H * 0.9, 0)
			grp.add_child(glow)
			pole_groups.append({"pos": base, "mats": [], "geo": geo, "fade": 1.0, "node": grp})
			continue
		var brass: StandardMaterial3D = _pbr("brass", "brass", 1.2, 0.85).duplicate()
		var glass: StandardMaterial3D = _plain("lantern", Color(1.0, 0.8, 0.45), 0.0, 0.2, Color(1.0, 0.62, 0.25), 3.2).duplicate()
		_cyl(r * 1.35, r * 1.6, 0.5, base + Vector3(0, 0.25, 0), brass, Vector3.ZERO, 24, grp)          # foot
		_cyl(r, r, 6.6, base + Vector3(0, 3.5, 0), brass, Vector3.ZERO, 24, grp)                          # shaft
		for k in 3: _cyl(r * 1.2, r * 1.2, 0.12, base + Vector3(0, 1.6 + k * 1.8, 0), brass, Vector3.ZERO, 24, grp)
		_cyl(r * 0.9, r * 1.25, 0.25, base + Vector3(0, 6.9, 0), brass, Vector3.ZERO, 24, grp)           # lantern base
		_cyl(r * 0.75, r * 0.75, 0.75, base + Vector3(0, 7.4, 0), glass, Vector3.ZERO, 8, grp)
		_cyl(0.0, r * 1.1, 0.45, base + Vector3(0, 8.0, 0), brass, Vector3.ZERO, 8, grp)  # cap
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.65, 0.32)
		lamp.light_energy = 2.4
		lamp.omni_range = 10.0
		lamp.shadow_enabled = false
		lamp.position = base + Vector3(0, 7.4, 0)
		grp.add_child(lamp)
		pole_groups.append({"pos": base, "mats": [brass, glass], "fade": 1.0, "node": grp})

func _decor() -> void:
	var half := Sim.ARENA_HALF / 1000.0
	var crate := _pbr("crate", "deck", 0.9, 0.0, Color(0.85, 0.66, 0.45))
	var band := _plain("iron", Color(0.18, 0.17, 0.16), 0.9, 0.45)
	var rope := _plain("rope", Color(0.62, 0.5, 0.33), 0.0, 0.95)
	var barrel := _pbr("barrel", "deck", 0.7, 0.0, Color(0.7, 0.48, 0.3))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots := [
		Vector3(-half - 1.1, 0, -half + 1.0), Vector3(-half - 1.1, 0, -half + 2.2), Vector3(half + 1.1, 0, half - 1.5),
		Vector3(half + 1.1, 0, -3.0), Vector3(-half - 1.1, 0, 4.0), Vector3(2.5, 0, -half - 1.1), Vector3(-4.0, 0, -half - 1.1),
	]
	for p in spots:
		var n := rng.randi_range(1, 3)
		for k in n:
			var s := rng.randf_range(0.8, 1.1)
			var c := _box(Vector3(s, s, s), p + Vector3(rng.randf_range(-0.1, 0.1), s / 2 + k * s, rng.randf_range(-0.1, 0.1)), crate, Vector3(0, rng.randf_range(-0.3, 0.3), 0))
			for e in [-0.45, 0.45]:
				var b := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(s * 1.02, 0.06, s * 1.02)
				b.mesh = bm
				b.material_override = band
				b.position = Vector3(0, s * e, 0)
				c.add_child(b)
	for p in [Vector3(half + 1.2, 0, 2.0), Vector3(-2.0, 0, half + 1.2), Vector3(-half - 1.2, 0, -5.5)]:
		for k in 2:
			var bp: Vector3 = p + Vector3(0, 0.55, k * 0.9)
			_cyl(0.38, 0.32, 1.1, bp, barrel)
			for y in [-0.35, 0.35]: _cyl(0.4, 0.4, 0.06, bp + Vector3(0, y, 0), band)
	for p in [Vector3(half + 1.0, 0.12, 5.5), Vector3(-half - 1.0, 0.12, 1.0), Vector3(5.0, 0.12, -half - 1.0)]:
		for k in 3:
			var coil := MeshInstance3D.new()
			var tor := TorusMesh.new()
			tor.inner_radius = 0.25 + k * 0.05
			tor.outer_radius = 0.42 + k * 0.05
			coil.mesh = tor
			coil.material_override = rope
			coil.position = p + Vector3(0, k * 0.1, 0)
			cur.add_child(coil)

func _airship() -> void:
	var half := Sim.ARENA_HALF / 1000.0
	var canvas := _plain("canvas", Color(0.86, 0.8, 0.68), 0.0, 0.9)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var hull := _pbr("hull", "deck", 1.4, 0.0, Color(0.6, 0.42, 0.28))
	var ship := Node3D.new()
	ship.position = Vector3(0, 7.0, -half - 16.0)
	add_child(ship)   # not part of the dock: it casts off and flies away when the dock falls
	backdrop = ship
	backdrop_home = ship.position
	var balloon := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 48
	sp.rings = 24
	balloon.mesh = sp
	balloon.material_override = canvas
	balloon.scale = Vector3(22, 7, 7)
	ship.add_child(balloon)
	for k in 7:
		var rib := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.98
		tor.outer_radius = 1.02
		rib.mesh = tor
		rib.material_override = brass
		rib.rotation.z = PI / 2
		var x := lerpf(-15.0, 15.0, k / 6.0)
		var rr := sqrt(maxf(1.0 - (x / 22.0) * (x / 22.0), 0.05))
		rib.scale = Vector3(7.05 * rr, 1, 7.05 * rr)
		rib.position.x = x
		ship.add_child(rib)
	var gondola := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(14, 2.4, 3.6)
	gondola.mesh = gb
	gondola.material_override = hull
	gondola.position = Vector3(0, -8.2, 0)
	ship.add_child(gondola)
	for x in [-5.0, 0.0, 5.0]:
		var line := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.05
		cm.height = 2.2
		line.mesh = cm
		line.material_override = brass
		line.position = Vector3(x, -6.0, 0)
		ship.add_child(line)
	# gangplank cable to the deck
	var cable := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.06
	cc.bottom_radius = 0.06
	cc.height = 16.0
	cable.mesh = cc
	cable.material_override = _plain("rope", Color(0.62, 0.5, 0.33), 0.0, 0.95)
	cable.position = Vector3(0, -2.5, 8.0)
	cable.rotation.x = 1.15
	ship.add_child(cable)

# -------------------------------------------------------------------
# Platforms from the sim layout: solid blocks look like crate stacks, walkways like gantries.
## Deck hatches the treasure chests pop out of (positions from the sim layout).
func _hatches(list: Array) -> void:
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var dark := _plain("hatch", Color(0.13, 0.1, 0.08), 0.2, 0.75)
	for h in list:
		var p := FighterView.sim_to_world(h[0], 0, h[1])
		_box(Vector3(1.15, 0.03, 1.15), p + Vector3(0, 0.016, 0), dark)
		for k in 4:
			var along := k < 2
			var sgn := -1.0 if k % 2 == 0 else 1.0
			var off := Vector3(0, 0.03, sgn * 0.6) if along else Vector3(sgn * 0.6, 0.03, 0)
			_box(Vector3(1.28, 0.05, 0.09) if along else Vector3(0.09, 0.05, 1.28), p + off, brass)
		for x in [-0.32, 0.32]:
			_box(Vector3(0.16, 0.06, 0.1), p + Vector3(x, 0.035, -0.5), brass)   # hinges
		_box(Vector3(0.5, 0.04, 0.05), p + Vector3(0, 0.04, 0.0), brass)       # handle bar

## Dark timber for the frames under gantries: the deck planks, stained.
func _frame_wood() -> StandardMaterial3D:
	if mats.has("plat_frame"): return mats["plat_frame"]
	var m: StandardMaterial3D = _pbr("deck", "deck", 1.6, 0.0).duplicate()
	m.albedo_color = Color(0.5, 0.34, 0.27)
	mats["plat_frame"] = m
	return m

func _platforms(plats: Array) -> void:
	var crate :=_pbr("crate", "deck", 0.9, 0.0, Color(0.85, 0.66, 0.45))
	var band := _plain("iron", Color(0.18, 0.17, 0.16), 0.9, 0.45)
	var plank := _pbr("deck", "deck", 1.6, 0.0)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	if plats.any(func(q): return Stage.is_lift(q)):
		var lv := StagePlatforms.new()
		cur.add_child(lv)
		lv.build(plats, {
			"deck": plank, "trim": brass, "band": band,
			"glow": _plain("lantern", Color(1.0, 0.8, 0.45), 0.0, 0.2, Color(1.0, 0.62, 0.25), 3.2),
		})
		lifts.append(lv)
	for p in plats:
		if Stage.is_lift(p): continue
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0   # sim +Z is away from camera = world -Z
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var w := x1 - x0
		var d := z1 - z0
		if p[5] == 1:
			var nx := maxi(1, roundi(w / 1.3))
			var nz := maxi(1, roundi(d / 1.3))
			var cw := w / nx
			var cd := d / nz
			if PropModels.has("crate"):
				# a stack of real cargo crates (the same model as the loose ones), every other one turned round
				var ny := maxi(1, roundi(top / 1.3))
				var ch := top / ny
				for i in nx:
					for k in nz:
						for j in ny:
							var cm := PropModels.fit("crate", Vector3(cw - 0.02, ch, cd - 0.02))
							cm.position = Vector3(x0 + cw * (i + 0.5), ch * j, z0 + cd * (k + 0.5))
							cm.rotation.y = PI * ((i + k + j) % 2)
							cur.add_child(cm)
				continue
			for i in nx:
				for k in nz:
					var c := _box(Vector3(cw - 0.04, top, cd - 0.04), Vector3(x0 + cw * (i + 0.5), top / 2, z0 + cd * (k + 0.5)), crate)
					for e in [-0.47, 0.0, 0.47]:
						var b := MeshInstance3D.new()
						var bm := BoxMesh.new()
						bm.size = Vector3(cw * 1.01, 0.07, cd * 1.01)
						b.mesh = bm
						b.material_override = band
						b.position = Vector3(0, top * e, 0)
						c.add_child(b)
		else:
			# a gantry: plank deck with a brass rim all round, on a dark timber frame with four sturdy legs
			# (decoration outside the deck's footprint; no collision in the sim)
			var frame := _frame_wood()
			var cx := (x0 + x1) / 2
			var cz := (z0 + z1) / 2
			_box(Vector3(w, 0.22, d), Vector3(cx, top - 0.11, cz), plank)
			for ez in [z0, z1]: _box(Vector3(w + 0.16, 0.14, 0.1), Vector3(cx, top - 0.09, ez), brass)
			for ex in [x0, x1]: _box(Vector3(0.1, 0.14, d + 0.16), Vector3(ex, top - 0.09, cz), brass)
			for ez in [z0 + 0.16, z1 - 0.16]: _box(Vector3(w + 0.3, 0.2, 0.14), Vector3(cx, top - 0.32, ez), frame)
			var leg := 0.2
			for px in [x0 - 0.18, x1 + 0.18]:
				for pz in [z0 + 0.16, z1 - 0.16]:
					_box(Vector3(leg, top - 0.22, leg), Vector3(px, (top - 0.22) / 2, pz), frame)
					_box(Vector3(leg + 0.1, 0.12, leg + 0.1), Vector3(px, 0.06, pz), brass)            # shoe
					_box(Vector3(leg + 0.08, 0.1, leg + 0.08), Vector3(px, top - 0.45, pz), brass)     # collar
				# end rail between the two legs, and (on a tall gantry) a second one lower down
				_box(Vector3(0.1, 0.14, d - 0.32), Vector3(px, top - 0.32, cz), frame)
				if top > 2.0: _box(Vector3(0.08, 0.1, d - 0.32), Vector3(px, top * 0.45, cz), frame)

# -------------------------------------------------------------------
# Freefall: cloud streaks rushing up past the fighters and debris from the broken dock.
func _freefall() -> void:
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.albedo_color = Color(1.0, 0.95, 0.9, 0.55)
	cm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# soft round puff: white centre fading to transparent
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.45, Color(1, 1, 1, 0.45))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	cm.albedo_texture = gt
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 55:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(rng.randf_range(2.5, 5.0), rng.randf_range(7.0, 14.0))
		q.mesh = qm
		q.material_override = cm
		q.position = Vector3(rng.randf_range(-22, 22), rng.randf_range(-30, 40), rng.randf_range(-26, 14))
		cur.add_child(q)
		clouds.append([q, rng.randf_range(30.0, 55.0)])
	var crate := _pbr("crate", "deck", 0.9, 0.0, Color(0.85, 0.66, 0.45))
	var plank := _pbr("deck", "deck", 1.6, 0.0)
	for i in 14:
		var n := Node3D.new()
		cur.add_child(n)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rng.randf_range(0.6, 1.2), rng.randf_range(0.5, 1.0), rng.randf_range(0.6, 1.2)) if i % 2 == 0 else Vector3(rng.randf_range(2.0, 4.0), 0.2, 0.5)
		mi.mesh = bm
		mi.material_override = crate if i % 2 == 0 else plank
		n.add_child(mi)
		n.position = Vector3(rng.randf_range(-16, 16), rng.randf_range(-25, 15), rng.randf_range(-20, 8))
		debris.append([n, Vector3(rng.randf_range(-2, 2), rng.randf_range(-2, 2), rng.randf_range(-2, 2)), rng.randf_range(4.0, 9.0)])

# -------------------------------------------------------------------
# Airship deck: where the fight lands after the fall.
func _airship_deck() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_DECK]
	var half: float = lay["half"] / 1000.0
	var plank := _pbr("deck", "deck", 1.6, 0.0)
	var dark := _pbr("deck_dark", "deck", 1.6, 0.0, Color(0.55, 0.45, 0.38))
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var canvas := _plain("canvas", Color(0.86, 0.8, 0.68), 0.0, 0.9)
	var hull := _pbr("hull", "deck", 1.4, 0.0, Color(0.6, 0.42, 0.28))
	var dh := half + 1.6
	_box(Vector3(dh * 2, 0.5, dh * 2), Vector3(0, -0.25, 0), plank)
	for i in 6:
		var z := lerpf(-dh + 0.8, dh - 0.8, i / 5.0)
		_box(Vector3(dh * 2 - 0.6, 0.9, 0.4), Vector3(0, -0.95, z), dark)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.4, 0.4, dh * 2 + 0.3), Vector3(sx * dh, -0.35, 0), brass)
		_box(Vector3(dh * 2 + 0.3, 0.4, 0.4), Vector3(0, -0.35, sx * dh), brass)
	# the gas bag below the deck, bulging out at the sides
	var bag := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 48
	sp.rings = 24
	bag.mesh = sp
	bag.material_override = canvas
	bag.scale = Vector3(dh * 1.25, 6.0, dh * 1.6)
	bag.position = Vector3(0, -6.8, 0)
	cur.add_child(bag)
	# engine pods on outriggers left and right, with propellers
	for sx in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.position = Vector3(sx * (dh + 4.0), -0.5, -2.0)
		cur.add_child(pod)
		var arm := MeshInstance3D.new()
		var ab := BoxMesh.new()
		ab.size = Vector3(4.0, 0.3, 0.6)
		arm.mesh = ab
		arm.material_override = brass
		arm.position = Vector3(-sx * 2.0, 0, 0)
		pod.add_child(arm)
		var eng := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.9
		cy.bottom_radius = 1.1
		cy.height = 3.2
		eng.mesh = cy
		eng.material_override = hull
		eng.rotation.x = PI / 2
		pod.add_child(eng)
		var prop := Node3D.new()
		prop.name = "prop"
		prop.position = Vector3(0, 0, -1.8)
		pod.add_child(prop)
		for b in 3:
			var blade := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(0.3, 2.8, 0.08)
			blade.mesh = bb
			blade.material_override = dark
			blade.rotation.z = b * TAU / 3
			blade.position = Vector3(0, 0, 0)
			prop.add_child(blade)
	_poles(lay["poles"])
	_platforms(lay["plats"])
	_hatches(lay.get("hatches", []))

# -------------------------------------------------------------------
## Called every frame by main with the sim state. Shows the right phase and animates transitions.
func update_phase(s: SimState, delta: float) -> void:
	var ph := s.stage_phase
	if ph != shown_phase:
		if ph == Stage.PH_DOCK:
			dock.position = Vector3.ZERO
			dock.rotation = Vector3.ZERO
		shown_phase = ph
		phase_t = 0.0
	phase_t += delta
	for lv in lifts: lv.update(s)
	var tick := s.stage_timer
	if backdrop != null:
		backdrop.visible = ph != Stage.PH_DECK
		if ph == Stage.PH_FALL:
			backdrop.position = backdrop_home + Vector3(tick * 0.08, tick * 0.05, -tick * 0.12)
		else:
			backdrop.position = backdrop_home
	match ph:
		Stage.PH_DOCK:
			dock.visible = true; fall.visible = false; deck.visible = false
		Stage.PH_WARN:
			dock.visible = true; fall.visible = false; deck.visible = false
			var k := float(tick) / Stage.WARN_TIME
			dock.position = Vector3(sin(tick * 1.9) * 0.05, sin(tick * 2.7) * 0.04, cos(tick * 2.3) * 0.05) * (0.5 + 3.0 * k)
			dock.rotation = Vector3(sin(tick * 0.9) * 0.004, 0, cos(tick * 1.1) * 0.004) * (1.0 + 4.0 * k)
		Stage.PH_FALL:
			deck.visible = false
			fall.visible = true
			# the dock drops away below for the first two seconds
			dock.visible = tick < 150
			if dock.visible:
				var tt := tick / 60.0
				dock.position = Vector3(0, -4.9 * tt * tt * 3.0, 0)
				dock.rotation = Vector3(0.12 * tt, 0.05 * tt, -0.08 * tt)
			for c in clouds:
				var q: MeshInstance3D = c[0]
				q.position.y += c[1] * delta
				if q.position.y > 45.0: q.position.y -= 75.0
			for d in debris:
				var n: Node3D = d[0]
				n.position.y += (d[2] - 8.0) * delta
				n.rotation += d[1] * delta
				if n.position.y < -30.0: n.position.y += 50.0
				if n.position.y > 20.0: n.position.y -= 50.0
		Stage.PH_DECK:
			dock.visible = false
			fall.visible = false
			deck.visible = true
			# the airship rises into place under the falling fighters
			var rise := clampf(float(tick) / 40.0, 0.0, 1.0)
			deck.position.y = -30.0 * (1.0 - rise) * (1.0 - rise)
			for pod in deck.get_children():
				var prop := pod.get_node_or_null("prop")
				if prop != null: prop.rotation.z += delta * 14.0

## Camera shake amount for the current phase (metres).
func shake(s: SimState) -> float:
	if s.stage_phase == Stage.PH_WARN: return 0.04 + 0.22 * float(s.stage_timer) / Stage.WARN_TIME
	if s.stage_phase == Stage.PH_FALL and s.stage_timer < 30: return 0.25
	if s.stage_phase == Stage.PH_DECK and s.stage_timer > 30 and s.stage_timer < 42: return 0.18
	return 0.0
