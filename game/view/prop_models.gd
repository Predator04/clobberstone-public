class_name PropModels
## Real 3D models for the arena furniture every stage shares (the lamp-post poles, cargo crates, barrels, the
## cannon) and for stage scenery: assets/props3d/<name>.glb. Higgsfield Tripo H3.1 from a picture in
## art/stage_props/ (tools/hf/stage_props_batch.sh, tools/hf/make_prop_model.sh), logged in art/ASSET_LOG.md.
## View only: every collision shape still comes from the sim. A prop without a model keeps its old primitives.
##
## The generator gives each model its own size, so fit() / column() measure it and scale it to the size asked for,
## standing on the origin (bottom centre). TUNE: long lays the model's longer side along that axis first; yaw
## (degrees) then turns it: a cannon's muzzle down -Z (its aim), a chest's lock and a toy's face toward +Z (the
## camera); lift gives its own colours that much glow, to brighten a model that came out dull. Check a new one
## with tools/prop_models.sh.
const DIR := "res://assets/props3d/"
const TUNE := {
	"cannon": {"long": "z", "yaw": 0.0},
	"chest": {"long": "x", "yaw": 180.0},
	"plush": {"yaw": -90.0},
	"tank": {"long": "z", "yaw": 0.0},
	"lamp_post": {"lift": 0.4},   # (its brass came out a dull brown once the mirror shine was taken off)
	# stage landmarks: front (the furnace's door, the statue's face, the wheel's hub) toward +Z
	"furnace": {"yaw": -90.0},
	"wagon": {"long": "x"},
	"helm": {"yaw": -90.0},
	"sunstatue": {"yaw": -90.0},
	"telescope": {"yaw": -90.0},
	# Rail Runner (view/stage_rail.gd): the train runs toward +X, so the cars lie along x, the engine's front toward +X
	"rail_loco": {"long": "x", "yaw": 0.0},
	"rail_tender": {"long": "x"},
	"rail_boxcar": {"long": "x"},
	"rail_lever": {"yaw": 0.0},
	# Hollowmoor Manor (view/stage_manor.gd): fronts toward +Z (each is turned to face into the hall where it stands);
	# the chandelier's candles glow a little of their own
	"manor_bookcase": {"yaw": -90.0},
	"manor_lever": {"yaw": -90.0},
	"manor_armor": {"yaw": -90.0},
	"manor_chandelier": {"lift": 0.35},
	# Canopy Village (view/stage_canopy.gd): the hut's door (front) toward +Z, turned to face into the arena where it
	# stands; the mushroom is round (no front)
	"canopy_hut": {"yaw": 0.0},
	"canopy_mushroom": {},
	# Scrapjaw Yard (view/stage_scrap.gd): fronts toward +Z: the crane's boom (it slews to point it at the magnet), the
	# crusher's striped mouth, the booth's control panel, the car's headlights (it lies along x)
	"scrap_crane": {"yaw": 180.0},
	"scrap_crusher": {"yaw": -90.0},
	"scrap_controls": {"yaw": -90.0},
	"scrap_junkcar": {"long": "x"},
	# Tidewater Aquarium (view/stage_aqua.gd): fronts toward +Z: the tank's fish side, the clam's open mouth (its hinge
	# behind), the valve's pressure gauge
	"aqua_tank": {"yaw": -90.0},
	"aqua_clam": {"yaw": -90.0},
	"aqua_valve": {"yaw": 180.0},
	# the old stages' upgrade (2026-11-28): Stormbreak Galleon (view/stage_galleon.gd): the wheel's face and the cabin's
	# stern windows (its long side) toward +Z; the palm is round. Skyhook Dock (view/stage_skyhook.gd): the winch's jib
	# along +X (it slews to point it at the net), the gondola lies along x, the mooring masts' brass toned up a little
	"galleon_helm": {"yaw": 90.0},
	"galleon_cabin": {"long": "x"},
	"galleon_palm": {},
	"dock_mast": {"lift": 0.25},
	"dock_winch": {"yaw": 0.0},
	"dock_gondola": {"long": "x"},
	# the next three (2026-11-28): Gearworks Foundry (view/stage_foundry.gd): the pipes on the poles, the ladle (its spout
	# toward +X: the view turns it to pour along its channel); Clocktower Square (view/stage_clock.gd): the lamps on the
	# poles, the bell's frame across x (the bell's face toward +Z); Rivetworks Depot (view/stage_depot.gd): the signals
	# on the poles, the cart along x (its track)
	"foundry_pipe": {"lift": 0.15},
	"foundry_ladle": {"yaw": 0.0},
	"clock_lamp": {"lift": 0.2},
	"clock_bell": {"long": "x"},
	"depot_signal": {"lift": 0.1},
	"depot_cart": {"long": "x"},
	# the last three (2026-11-28): Sunscorch Ruins (view/stage_ruins.gd): the idol's sun face toward +Z (down its lane), the
	# ball is round; Frostpeak Observatory (view/stage_frost.gd): the lamps on the poles, the snowball cannon's muzzle
	# down -Z (its aim, like the cannon's); Clawtrap Arcade (view/stage_arcade.gd): the poles, the bumpers are round
	"ruins_idol": {"yaw": -90.0},
	"ruins_boulder": {},
	"frost_lamp": {"lift": 0.15},
	"frost_cannon": {"yaw": 180.0},
	"arcade_pole": {"lift": 0.1},
	"arcade_bumper": {"lift": 0.1},
}
## The generator's metals are mirror-like, which reads dark brown wherever the sky isn't bright (indoors, under the
## Arcade's glass): like CartoonLook does for the stages' own metals, they're turned most of the way to paint.
const METAL_KEEP := 0.35

static var _cache := {}   # name -> [PackedScene, Basis, lo, hi (after the yaw), shaft radius] or null

## The props an item can turn up as mid-fight (cargo, the chest, the cannon, the tank): loaded and measured now, at
## the start of a match, instead of when the first one appears (17-30 ms each: a visible stutter).
const ITEM_PROPS := ["crate", "barrel", "chest", "cannon", "tank"]
static func warm() -> void:
	for nm in ITEM_PROPS: has(nm)

static func has(nm: String) -> bool:
	if nm == "": return false
	if not _cache.has(nm): _cache[nm] = _load(nm)
	return _cache[nm] != null

## The model scaled to `size` metres (x wide, y tall, z deep), bottom centre on the origin. A side given as 0 keeps
## the model's own proportions (scaled like the sides that were given).
static func fit(nm: String, size: Vector3) -> Node3D:
	var root := Node3D.new()
	if not has(nm): return root
	var c: Array = _cache[nm]
	var own: Vector3 = (c[3] as Vector3) - (c[2] as Vector3)
	var sc := Vector3.ZERO
	var sum := 0.0
	var n := 0
	for a in 3:
		if size[a] > 0.0:
			sc[a] = size[a] / maxf(own[a], 0.0001)
			sum += sc[a]; n += 1
	var rest := sum / n if n > 0 else 1.0
	for a in 3:
		if sc[a] == 0.0: sc[a] = rest
	_place(root, c, sc)
	return root

## A pole: `height` metres tall, its shaft (measured round the middle of its height) `radius` metres thick.
static func column(nm: String, height: float, radius: float) -> Node3D:
	var root := Node3D.new()
	if not has(nm): return root
	var c: Array = _cache[nm]
	var own: Vector3 = (c[3] as Vector3) - (c[2] as Vector3)
	var w := radius / maxf(float(c[4]), 0.0001)
	_place(root, c, Vector3(w, height / maxf(own.y, 0.0001), w))
	return root

## How far the widest part of a column() reaches from its axis, in metres (the foot or the lantern).
static func column_reach(nm: String, radius: float) -> float:
	if not has(nm): return radius
	var c: Array = _cache[nm]
	var own: Vector3 = (c[3] as Vector3) - (c[2] as Vector3)
	return maxf(own.x, own.z) * 0.5 * radius / maxf(float(c[4]), 0.0001)

## Where a model's walkable top is, as a share of its fitted height (0 its foot, 1 its very top): the height band in its
## top half holding the most up-facing vertices (a cabin's railed roof, a gondola's roof between its rope posts), for
## fitting a model whose top is high ground in the sim. 1.0 when it can't tell.
static var _deck_cache := {}
static func deck_frac(nm: String) -> float:
	if not has(nm): return 1.0
	if _deck_cache.has(nm): return _deck_cache[nm]
	var c: Array = _cache[nm]
	var inst := (c[0] as PackedScene).instantiate() as Node3D
	var rot: Basis = c[1]
	var lo: Vector3 = c[2]
	var hi: Vector3 = c[3]
	var bins := PackedInt32Array()
	bins.resize(40)
	bins.fill(0)
	var ms: Array = []
	meshes(inst, ms)
	for mi in ms:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null: continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != inst:
			if n is Node3D: xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns = arr[Mesh.ARRAY_NORMAL]
			if ns == null or (ns as PackedVector3Array).size() != vs.size(): continue
			for k in vs.size():
				var p: Vector3 = rot * (xf * vs[k])
				var nn: Vector3 = (rot * (xf.basis * (ns as PackedVector3Array)[k])).normalized()
				if nn.y < 0.85: continue
				var v := (p.y - lo.y) / maxf(hi.y - lo.y, 0.0001)
				if v < 0.5: continue
				bins[mini(int(v * 40.0), 39)] += 1
	inst.free()
	var best := -1
	for k in 40:
		if best < 0 or bins[k] > bins[best]: best = k
	var f := (best + 0.5) / 40.0 if best >= 0 and bins[best] > 0 else 1.0
	_deck_cache[nm] = f
	return f

## Every mesh under a made model (to fade a pole that hides the fight: GeometryInstance3D.transparency).
static func meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D: out.append(n)
	for ch in n.get_children(): meshes(ch, out)

static func _place(root: Node3D, c: Array, sc: Vector3) -> void:
	var inst: Node3D = (c[0] as PackedScene).instantiate()
	var lo: Vector3 = c[2]
	var hi: Vector3 = c[3]
	var foot := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
	inst.transform = Transform3D(Basis.from_scale(sc) * (c[1] as Basis), -foot * sc)   # p -> (rot * p - foot) * sc
	root.add_child(inst)

static func _load(nm: String):
	var path := DIR + nm + ".glb"
	if not ResourceLoader.exists(path): return null
	var ps := load(path) as PackedScene
	if ps == null: return null
	var inst := ps.instantiate() as Node3D
	if inst == null: return null
	var pts := PackedVector3Array()
	ItemModels._collect(inst, Transform3D.IDENTITY, pts)
	var tune_of: Dictionary = TUNE.get(nm, {})
	var ms: Array = []
	meshes(inst, ms)
	for mi in ms:   # (the mesh and its materials are shared by every copy made later)
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null: continue
		for si in mesh.get_surface_count():
			var mat := mesh.surface_get_material(si)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				bm.metallic *= METAL_KEEP
				bm.roughness = maxf(bm.roughness, 0.45)
				if tune_of.has("lift") and bm.albedo_texture != null:   # a little of its own light: brighter all over
					bm.emission_enabled = true
					bm.emission_texture = bm.albedo_texture
					bm.emission_energy_multiplier = float(tune_of["lift"])
	inst.free()
	if pts.size() < 3: return null
	var tu: Dictionary = TUNE.get(nm, {})
	var rot := Basis.IDENTITY
	if tu.has("long"):   # lay its longer side along this axis ("x" or "z"), whichever way the generator turned it
		var a := Vector3(INF, INF, INF)
		var b := -a
		for p in pts:
			a = a.min(p); b = b.max(p)
		if (b.x - a.x > b.z - a.z) != (str(tu["long"]) == "x"): rot = Basis(Vector3.UP, PI / 2)
	rot = Basis(Vector3.UP, deg_to_rad(float(tu.get("yaw", 0.0)))) * rot
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for p in pts:
		var q := rot * p
		lo = lo.min(q); hi = hi.max(q)
	# the shaft: how far the points round the middle of the height sit from the axis (their median, so a raised
	# band or a stray bracket doesn't count)
	var cx := (lo.x + hi.x) * 0.5
	var cz := (lo.z + hi.z) * 0.5
	var band: Array = []
	for p in pts:
		var q := rot * p
		var v := (q.y - lo.y) / maxf(hi.y - lo.y, 0.0001)
		if v > 0.35 and v < 0.65: band.append(Vector2(q.x - cx, q.z - cz).length())
	band.sort()
	var shaft: float = band[band.size() / 2] if band.size() > 0 else maxf(hi.x - lo.x, hi.z - lo.z) * 0.5
	return [ps, rot, lo, hi, shaft]
