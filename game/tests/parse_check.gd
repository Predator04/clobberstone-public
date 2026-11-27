extends SceneTree
## Loads every script in the project so parse errors show up in the log straight away.
## usage: godot --headless --path . --script res://tests/parse_check.gd
func _init() -> void:
	var bad := 0
	var n := 0
	for dir in ["res://view/", "res://sim/", "res://net/", "res://tests/"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or f == "parse_check.gd": continue
			n += 1
			var s = load(dir + f)
			if s == null or not (s is GDScript) or not (s as GDScript).can_instantiate() and not (s as GDScript).is_abstract():
				print("PARSE PROBLEM: ", dir + f)
				bad += 1
	print("PARSE CHECK: %d scripts, %d with problems" % [n, bad])
	quit(1 if bad > 0 else 0)
