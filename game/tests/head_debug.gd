extends SceneTree
## Debug: where the head bone ends up vs the model's bounds (for the HUD portrait framing).
func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	FighterDB.ensure_loaded()
	for cid in [0, 8]:
		var v := ModelFighterView.new()
		root.add_child(v)
		v.setup(cid, 0, 0, false)
		await process_frame
		var sk := v.skel
		var hi := sk.find_bone("Head")
		print("---- ", FighterDB.defs[cid]["id"], "  head bone ", hi, "  bones ", sk.get_bone_count())
		print("view ", v.global_transform)
		print("model ", v.model.global_transform)
		print("skel ", sk.global_transform)
		var p := sk.get_parent()
		while p != null and p != v:
			print("  parent ", p.name, " ", (p as Node3D).transform if p is Node3D else "")
			p = p.get_parent()
		for m in v.meshes:
			print("mesh ", m.name, " xf ", m.global_transform, " aabb ", m.get_aabb(), " skin ", m.skin, " binds ", m.skin.get_bind_count() if m.skin else 0)
		print("bone rest global ", sk.get_bone_global_rest(hi).origin, "  pose global ", sk.get_bone_global_pose(hi).origin)
		print("hips rest ", sk.get_bone_global_rest(sk.find_bone("Hips")).origin, " head_end rest ", sk.get_bone_global_rest(sk.find_bone("head_end")).origin)
		var m0: MeshInstance3D = v.meshes[0]
		if m0.skin:
			for j in m0.skin.get_bind_count():
				if String(m0.skin.get_bind_name(j)) == "Head" or m0.skin.get_bind_bone(j) == hi:
					print("bind ", j, " name ", m0.skin.get_bind_name(j), " bone ", m0.skin.get_bind_bone(j), " pose ", m0.skin.get_bind_pose(j))
		print("head_of ", Portrait3D.head_of(v))
		print("skel*pose ", sk.global_transform * sk.get_bone_global_pose(hi).origin)
		v.queue_free()
	quit()
