extends SceneTree
## Every roster fighter's model loads, has the 24-bone rig, gets all 10 shared clips retargeted,
## and fits its hurt capsule. usage: godot --headless -s tests/model_check.gd
func _init():
	FighterDB.ensure_loaded()
	var ok := true
	var root := Node3D.new()
	get_root().add_child(root)
	for i in FighterDB.defs.size():
		var def: Dictionary = FighterDB.defs[i]
		var mid := FighterDB.model_id(def)
		if not ModelFighterView.has_model(mid):
			print("%-11s NO MODEL (assets/characters/%s/model.glb)" % [def["id"], mid]); ok = false; continue
		var v := ModelFighterView.new()
		root.add_child(v)
		v.setup(i, 0)
		var bones := v.skel.get_bone_count() if v.skel != null else 0
		var clips := v.have.size()
		var tex := ResourceLoader.exists("res://assets/characters/%s/model_alt.jpg" % mid) and ResourceLoader.exists("res://assets/characters/%s/model_power.jpg" % mid)
		var good := bones == 24 and clips == ModelFighterView.CLIPS.size() and v.meshes.size() > 0 and tex and v.base_scale > 0.0001
		var pc := "recolour"
		if v.rigs.size() > 1:
			var r: Dictionary = v.rigs[1]
			var pb: int = r["skel"].get_bone_count() if r["skel"] != null else 0
			var pgood: bool = pb == 24 and r["meshes"].size() > 0 and r["scale"] > 0.0001 and r["player"].has_animation("idle")
			pc = "own model (bones %d, scale %.4f) %s" % [pb, r["scale"], "ok" if pgood else "BAD"]
			good = good and pgood
		print("%-11s bones %d  clips %d/%d  meshes %d  scale %.4f  skins %s  power: %s  %s" % [def["id"], bones, clips, ModelFighterView.CLIPS.size(), v.meshes.size(), v.base_scale, "ok" if tex else "MISSING", pc, "OK" if good else "FAIL"])
		if not good: ok = false
		v.queue_free()
	print("MODELS OK" if ok else "MODELS FAIL")
	quit(0 if ok else 1)
