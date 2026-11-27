class_name ItemModels
## Real 3D models for pickup items: assets/items3d/<album name>.glb (Higgsfield Tripo H3.1 from the item picture,
## tools/hf/make_item_models.sh, logged in art/ASSET_LOG.md). An item with a model shows it on the floor, in the
## hand and in flight; one without keeps its picture (main.gd _draw_item_icon).
##
## The generator gives every model its own size and pose, so make() lines each one up from its own shape: the
## longest side becomes +Y (the business end up, the grip down), the widest of what's left the swing direction.
## TUNE says how each item is held and fixes what the shape alone can't tell (which end is the grip).
const DIR := "res://assets/items3d/"

## hold: "swing" a stick swung overhead (grip at the bottom), "thrust" a spear stabbed ahead, "aim" a gun pointed
##       ahead (grip under it), "flat" a flat thing (board, boomerang, mine) laid flat: longest side fore and aft,
##       thinnest up; "parasol" the umbrella: upright as the generator made it, grip at the bottom, carried over the
##       shoulder and held overhead to glide; "carry" a lump held out in front in the pose the generator gave it.
## len: longest side in metres.  flip: the grip came out at the top (a "flat" one: upside down).  side: an "aim"
## grip came out on the other side.  yaw: turned this many degrees so its face looks ahead.  grip: where the hand
## is along the length (0 = bottom end, 0.5 = the middle).  fly "flat": thrown, it spins flat instead of tumbling.
## front: held in front of the belly at this fraction of the holder's height (the drum).  wave: waved on use (fan).
const TUNE := {
	"boomerang": {"hold": "flat", "len": 0.8, "fly": "flat"},
	"cream_pie": {"hold": "carry", "len": 0.65, "fly": "flat"},
	"cyclone_bomb": {"hold": "carry", "len": 0.8},
	"fury_charm": {"hold": "carry", "len": 0.65},
	"wind_charm": {"hold": "carry", "len": 0.65},
	"grapple": {"hold": "aim", "len": 0.9, "grip": 0.3, "flip": true, "side": true},
	"gust_fan": {"hold": "carry", "len": 0.8, "wave": true},
	"magnet": {"hold": "carry", "len": 0.65},
	"mine": {"hold": "flat", "len": 0.6},
	"shackles": {"hold": "carry", "len": 0.8},
	"skateboard": {"hold": "flat", "len": 0.95, "flip": true},
	"spring_boots": {"hold": "carry", "len": 0.7},
	"thunder_drum": {"hold": "carry", "len": 0.7, "front": 0.42},
	"umbrella": {"hold": "parasol", "len": 1.15, "grip": 0.05},
	"hammer": {"hold": "swing", "len": 1.15, "grip": 0.18},
	"sword": {"hold": "swing", "len": 1.2, "grip": 0.12, "flip": true},
	"spear": {"hold": "thrust", "len": 1.6, "grip": 0.35, "flip": true},
	"rocket_hammer": {"hold": "swing", "len": 1.25, "grip": 0.18, "yaw": 180},
	"storm_blade": {"hold": "swing", "len": 1.25, "grip": 0.12, "flip": true},
	"frost_blade": {"hold": "swing", "len": 1.2, "grip": 0.12, "flip": true},
	"pistol": {"hold": "aim", "len": 0.85, "grip": 0.3, "flip": true, "side": true},
	"shotgun": {"hold": "aim", "len": 1.05, "grip": 0.3, "flip": true, "side": true},
	"launcher": {"hold": "aim", "len": 1.15, "grip": 0.45, "flip": true, "side": true},
	"bomb": {"hold": "carry", "len": 0.8},
	"food": {"hold": "carry", "len": 0.75},
	"shield": {"hold": "carry", "len": 0.9, "yaw": 90},
	"fire_bottle": {"hold": "carry", "len": 0.75},
}
## Turns a lined-up "aim" model (muzzle +Y, grip -X) to point ahead: muzzle -Z (forward), grip down.
const AIM_BASIS := Basis(Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0))
const FLOOR_SCALE := 1.15  # floor size = len * this
const HELD_SCALE := 1.0     # in the hand
const FLY_SCALE := 0.7      # thrown

static var _cache := {}     # album name -> [PackedScene, Transform3D, hand->middle, floor radius, floor half height] or null

static func tune(nm: String) -> Dictionary:
	return TUNE.get(nm, {"hold": "carry", "len": 0.8})

static func has_name(nm: String) -> bool:
	if nm == "": return false
	if not _cache.has(nm): _cache[nm] = _load(nm)
	return _cache[nm] != null

## Loads and lines up every model in TUNE (once; later calls cost nothing).
static func warm() -> void:
	for nm in TUNE.keys(): has_name(nm)

static func has(kind: int) -> bool:
	return has_name(Sim.item_name(kind))

static func hold(kind: int) -> String:
	return str(tune(Sim.item_name(kind)).get("hold", "carry"))

## A fresh copy of the item's model, lined up and sized (longest side = len metres, see TUNE): a Node3D with the
## model under it. "swing" and "aim" models have their hand point at the origin; "carry" ones their middle.
static func make(kind: int) -> Node3D:
	return make_name(Sim.item_name(kind))

static func make_name(nm: String) -> Node3D:
	var root := Node3D.new()
	if not has_name(nm): return root
	var inst: Node3D = _cache[nm][0].instantiate()
	inst.transform = _cache[nm][1]
	root.add_child(inst)
	root.set_meta("at", inst.position)
	root.set_meta("mid", _cache[nm][2])
	return root

## Put a model's middle (on = true: lying on the floor, thrown) or its hand point (false: held) at its origin.
static func centre(root: Node3D, on: bool) -> void:
	if root.get_child_count() == 0: return
	var at: Vector3 = root.get_meta("at")
	(root.get_child(0) as Node3D).position = at - (root.get_meta("mid") as Vector3) if on else at

static func _load(nm: String):
	var path := DIR + nm + ".glb"
	if not ResourceLoader.exists(path): return null
	var ps := load(path) as PackedScene
	if ps == null: return null
	var inst := ps.instantiate() as Node3D
	if inst == null: return null
	var pts := PackedVector3Array()
	_collect(inst, Transform3D.IDENTITY, pts)
	inst.free()
	if pts.size() < 3: return null
	var tu := tune(nm)
	var h := str(tu.get("hold", "carry"))
	var rot := Basis.IDENTITY
	if h == "flat":
		rot = Basis(Vector3.RIGHT, PI / 2) * _principal(pts)          # longest -> Z (fore and aft), thinnest -> up
		if tu.get("flip", false): rot = Basis(Vector3(0, 0, 1), PI) * rot
	elif h == "parasol":
		if tu.get("flip", false): rot = Basis(Vector3(0, 0, 1), PI) * rot
	elif h != "carry":
		rot = _principal(pts)                                          # longest -> Y, next -> X, thinnest -> Z
		if tu.get("flip", false): rot = Basis(Vector3(0, 0, 1), PI) * rot
		if h == "swing": rot = Basis(Vector3.UP, PI / 2) * rot   # the wide side (hammer head, blade edge) fore and aft
		elif tu.get("side", false): rot = Basis(Vector3.UP, PI) * rot
	rot = Basis(Vector3.UP, deg_to_rad(float(tu.get("yaw", 0)))) * rot   # (any hold: turned round)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for p in pts:
		var q := rot * p
		lo = lo.min(q); hi = hi.max(q)
	var size := hi - lo
	var longest := maxf(size.x, maxf(size.y, size.z))
	var sc := float(tu.get("len", 0.8)) / maxf(longest, 0.0001)
	var mid := (lo + hi) * 0.5
	var grip := mid
	if h != "carry" and h != "flat":
		grip.y = lerpf(lo.y, hi.y, float(tu.get("grip", 0.5)))
	var xf := Transform3D(rot.scaled(Vector3.ONE * sc), -grip * sc)   # p -> (rot * p - grip) * sc
	# how much room it takes lying on the floor (leaning and turning round, see pose_floor): the radius it sweeps
	# and how far it reaches above and below its middle
	var lean := floor_lean(h)
	var reach := 0.0
	var half_h := 0.0
	for p in pts:
		var l := lean * ((rot * p - mid) * sc * FLOOR_SCALE)
		reach = maxf(reach, Vector2(l.x, l.z).length())
		half_h = maxf(half_h, absf(l.y))
	# ([2]: from the hand point to the middle; [5]: half its size along each axis, lined up, at len)
	return [ps, xf, (mid - grip) * sc, reach, half_h, (hi - lo) * 0.5 * sc]

## How a model leans while lying on the floor, so the camera sees its side (a gun on its side, a blade tipped over,
## a board's top).
static func floor_lean(h: String) -> Basis:
	if h == "aim": return Basis(Vector3.RIGHT, 0.3) * AIM_BASIS
	if h == "flat": return Basis(Vector3.RIGHT, 0.35)
	if h != "carry": return Basis(Vector3(0, 0, 1), 0.5)
	return Basis.IDENTITY

## Half the model's size along each axis (lined up, at its TUNE len); zero for an item without a model.
static func half_size(kind: int) -> Vector3:
	return _cache[Sim.item_name(kind)][5] if has(kind) else Vector3.ZERO

## Radius (metres) a model sweeps turning on the floor; 0 for an item without a model.
static func floor_radius(kind: int) -> float:
	return float(_cache[Sim.item_name(kind)][3]) if has(kind) else 0.0

## How high a model's middle floats over the floor: high enough that its lowest point never dips into it as it
## turns and bobs (a long spear floats higher than a bomb).
const FLOOR_LIFT := 0.62
const FLOOR_CLEAR := 0.12
static func floor_lift(kind: int, sc := 1.0) -> float:
	return maxf(FLOOR_LIFT * maxf(sc, 0.75), float(_cache[Sim.item_name(kind)][4]) * sc + FLOOR_CLEAR) if has(kind) else FLOOR_LIFT

static func _collect(n: Node, xf: Transform3D, out: PackedVector3Array) -> void:
	var here := xf
	if n is Node3D: here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var step := maxi(1, vs.size() / 4000)   # (a few thousand points are plenty to find the axes)
			for k in range(0, vs.size(), step): out.append(here * vs[k])
	for c in n.get_children(): _collect(c, here, out)

## Rotation that turns the point cloud's longest spread onto Y, the next onto X and the thinnest onto Z
## (the axes of its covariance, found with Jacobi sweeps).
static func _principal(pts: PackedVector3Array) -> Basis:
	var mean := Vector3.ZERO
	for p in pts: mean += p
	mean /= pts.size()
	var a := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	for p in pts:
		var d := p - mean
		var v := [d.x, d.y, d.z]
		for i in 3:
			for j in 3: a[i][j] += v[i] * v[j]
	var e := [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]   # columns become the axes
	for sweep in 24:
		for pq in [[0, 1], [0, 2], [1, 2]]:
			var p: int = pq[0]
			var q: int = pq[1]
			if absf(a[p][q]) < 1e-12: continue
			var th := 0.5 * atan2(2.0 * a[p][q], a[q][q] - a[p][p])
			var c := cos(th)
			var s := sin(th)
			for k in 3:   # A <- A * J
				var akp: float = a[k][p]
				var akq: float = a[k][q]
				a[k][p] = c * akp - s * akq
				a[k][q] = s * akp + c * akq
			for k in 3:   # A <- J^T * A
				var apk: float = a[p][k]
				var aqk: float = a[q][k]
				a[p][k] = c * apk - s * aqk
				a[q][k] = s * apk + c * aqk
			for k in 3:   # E <- E * J
				var ekp: float = e[k][p]
				var ekq: float = e[k][q]
				e[k][p] = c * ekp - s * ekq
				e[k][q] = s * ekp + c * ekq
	var order := [0, 1, 2]
	order.sort_custom(func(x, y): return a[x][x] > a[y][y])
	var ax_long := Vector3(e[0][order[0]], e[1][order[0]], e[2][order[0]]).normalized()
	var ax_mid := Vector3(e[0][order[1]], e[1][order[1]], e[2][order[1]]).normalized()
	var ax_thin := ax_mid.cross(ax_long).normalized()   # X x Y = Z, so the result is a proper rotation
	# rows = the new axes: (rot * p).y is p's place along the longest spread
	return Basis(ax_mid, ax_long, ax_thin).transposed()

## Lying on the floor at `pos`: turning slowly, floating over its ring, leaning so the camera sees its side.
## sc: drawn smaller when squeezed in among other items (main.gd _spread_floor_items).
static func pose_floor(n: Node3D, kind: int, pos: Vector3, t: float, i: int, sc := 1.0) -> void:
	centre(n, true)
	var b := Basis(Vector3.UP, t * 1.5 + i) * floor_lean(hold(kind))
	n.transform = Transform3D(b.scaled(Vector3.ONE * FLOOR_SCALE * sc), pos + Vector3(0, floor_lift(kind, sc) + 0.07 * sin(t * 3.0 + i), 0))

## Thrown: tumbling end over end along its heading (a boomerang or a pie, TUNE fly "flat": spinning flat; a
## boomerang whirls, a pie turns slowly, cream up).
static func pose_thrown(n: Node3D, pos: Vector3, heading: float, t: float, i: int, kind := -1) -> void:
	centre(n, true)
	var b := Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, -(t * 11.0 + i))
	var sc := FLY_SCALE
	var tu := tune(Sim.item_name(kind)) if kind >= 0 else {}
	if tu.get("fly", "") == "flat":
		b = Basis(Vector3.UP, t * (28.0 if kind == Sim.IK_BOOMERANG else 6.0) + i)
		if kind == Sim.IK_BOOMERANG: sc = 1.0   # (it's the attack: big)
	n.transform = Transform3D(b.scaled(Vector3.ONE * sc), pos)

## Held by a fighter standing at `body`, facing `yaw`, right hand at `hand` (null: no hand bone, so a fixed spot
## beside the body; `pos` is where the old prop sat). use: -1 not in use, 0..1 winding up, 1..2 swinging through.
## height: the holder's height in metres (a launcher rides the shoulder, at SHOULDER of it).
## glide: an umbrella holder gliding (held up overhead, canopy up).
const SHOULDER := 0.8
static func pose_held(n: Node3D, kind: int, pos: Vector3, body: Vector3, yaw: float, hand, use: float, height := 1.8, glide := false) -> void:
	var h := hold(kind)
	var tu := tune(Sim.item_name(kind))
	centre(n, h == "carry" or h == "flat")
	var using := use >= 0.0
	var at: Vector3 = hand if hand != null else pos
	var hb := Basis(Vector3.UP, yaw)
	match h:
		"swing":   # tipped back over the shoulder; wound up, then swung through to the front
			var tilt := 0.45
			if using: tilt = lerpf(0.45, 1.3, use) if use < 1.0 else lerpf(1.3, -1.5, use - 1.0)
			if hand == null: at = body + Vector3(0, 1.0, 0) + Vector3(0.4, 0, -0.3).rotated(Vector3.UP, yaw)
			hb = hb * Basis(Vector3.RIGHT, tilt)
		"thrust":  # carried point-up and forward; levelled and driven ahead on the stab
			if hand == null: at = body + Vector3(0, 1.1, 0) + Vector3(0.35, 0, -0.3).rotated(Vector3.UP, yaw)
			if using: at += Vector3(0, 0.25, -0.55 * minf(use, 1.0)).rotated(Vector3.UP, yaw)
			hb = hb * Basis(Vector3.RIGHT, -PI / 2 if using else -1.0)
		"aim":     # pointed where the owner faces; a launcher rides the shoulder
			if kind == Sim.IK_LAUNCHER: at = body + Vector3(0, height * SHOULDER, 0) + Vector3(0.32, 0, -0.1).rotated(Vector3.UP, yaw)
			elif using or hand == null: at = body + Vector3(0, 1.15, 0) + Vector3(0.3, 0, -0.45).rotated(Vector3.UP, yaw)
			hb = hb * AIM_BASIS
		"parasol": # carried over the shoulder, canopy behind; held straight up overhead to glide
			if glide:
				at = body + Vector3(0, height * 0.72, 0) + Vector3(0.12, 0, 0).rotated(Vector3.UP, yaw)
			else:
				if hand == null: at = body + Vector3(0, 1.0, 0) + Vector3(0.4, 0, -0.3).rotated(Vector3.UP, yaw)
				hb = hb * Basis(Vector3.RIGHT, 0.55 if not using else lerpf(0.55, -1.2, clampf(use - 1.0, 0.0, 1.0)))
		_:         # carried: a shield up in front, a drum before the belly, anything else in the hand
			if kind == Sim.IK_SHIELD: at = pos
			elif tu.has("front"):
				var beat := 0.08 * absf(sin(use * PI * 3.0)) if using else 0.0
				at = body + Vector3(0, height * float(tu["front"]) + beat, 0) + Vector3(0, 0, -0.42).rotated(Vector3.UP, yaw)
			elif hand != null: at += Vector3(0.1, 0.12, -0.12).rotated(Vector3.UP, yaw)
			if tu.get("wave", false) and using: hb = hb * Basis(Vector3.RIGHT, -0.9 * sin(use * PI * 2.0))
	n.transform = Transform3D(hb.scaled(Vector3.ONE * HELD_SCALE), at)

## Worn: the skateboard under a rider's feet (wheels on the floor, nose ahead) and the shackles dragging behind a
## shackled fighter's ankle, resting on the floor. [size times len, offset from the feet (x right, z behind)].
const WORN := {Sim.IK_SKATEBOARD: [1.15, Vector3.ZERO], Sim.IK_SHACKLES: [0.75, Vector3(0.18, 0, 0.4)]}
## body: where the fighter is drawn (a rider is lifted by ride_lift, so the board goes that much lower).
static func pose_worn(n: Node3D, kind: int, body: Vector3, yaw: float) -> void:
	centre(n, true)
	var w: Array = WORN.get(kind, [1.0, Vector3.ZERO])
	var sc: float = w[0]
	var feet := body
	if kind == Sim.IK_SKATEBOARD: feet.y -= ride_lift()
	n.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), feet + Vector3(0, half_size(kind).y * sc, 0) + (w[1] as Vector3).rotated(Vector3.UP, yaw))

## How far a skateboard rider is lifted: onto the deck (the board's height, less the deck's own thickness, which
## the feet sink into a little). 0 without a board model.
const DECK_SINK := 0.05
static func ride_lift() -> float:
	if not has(Sim.IK_SKATEBOARD): return 0.0
	return maxf(half_size(Sim.IK_SKATEBOARD).y * 2.0 * float(WORN[Sim.IK_SKATEBOARD][0]) - DECK_SINK, 0.0)
