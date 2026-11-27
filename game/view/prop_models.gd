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
