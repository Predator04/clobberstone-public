extends SceneTree
## How many triangles each 3D model has, and whether it carries simpler versions (LODs) for when it is small on
## screen. Headless. usage: godot --headless --path . -s tests/mesh_census.gd [-- <report.txt>]
var out := []

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var rows := []
	for dir in ["res://assets/items3d", "res://assets/props3d", "res://assets/characters", "res://assets/stage", "res://assets/anims"]:
		_scan(dir, rows)
	rows.sort_custom(func(x, y): return int(x[1]) > int(y[1]))
	var total := 0
	var no_lod := 0
	_log("%-58s %9s %5s  %s" % ["model", "triangles", "LODs", "smallest LOD"])
	for r in rows:
		total += int(r[1])
		if int(r[2]) == 0: no_lod += 1
		_log("%-58s %9d %5d  %s" % [str(r[0]).trim_prefix("res://assets/"), r[1], r[2], ("%d" % r[3]) if int(r[2]) > 0 else "-"])
	_log("---- %d models, %d triangles in all; %d models have no LODs" % [rows.size(), total, no_lod])
	if a.size() > 0:
		var f := FileAccess.open(a[0], FileAccess.WRITE)
		if f: f.store_string("\n".join(out) + "\n")
	quit()

func _scan(dir: String, rows: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null: return
	for sub in d.get_directories(): _scan(dir + "/" + sub, rows)
	for f in d.get_files():
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if not (name.ends_with(".glb") or name.ends_with(".gltf")) or not f.ends_with(".import"): continue
		var path := dir + "/" + name
		var ps: Variant = load(path)
		if not (ps is PackedScene): continue
		var n: Node = (ps as PackedScene).instantiate()
		var tris := 0
		var lods := 99
		var smallest := 0
		var meshes := []
		_meshes(n, meshes)
		for m in meshes:
			var mesh: Mesh = m
			for s in mesh.get_surface_count():
				var arr := mesh.surface_get_arrays(s)
				var idx: Variant = arr[Mesh.ARRAY_INDEX]
				var t: int = (idx.size() if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
				tris += t
				var sd: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), s)
				var ls: Array = sd.get("lods", [])
				lods = mini(lods, ls.size())
				if ls.size() > 0:
					var last: Dictionary = ls[ls.size() - 1]
					var bytes: PackedByteArray = last.get("index_data", PackedByteArray())
					var per := 2 if (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() <= 65535 else 4
					smallest += bytes.size() / per / 3
				else:
					smallest += t
		if meshes.is_empty(): lods = 0
		rows.append([path, tris, 0 if lods == 99 else lods, smallest])
		n.free()

func _meshes(n: Node, into: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null: into.append((n as MeshInstance3D).mesh)
	for c in n.get_children(): _meshes(c, into)

func _log(s: String) -> void:
	out.append(s)
	print(s)
