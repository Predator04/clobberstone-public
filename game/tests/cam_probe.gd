extends SceneTree
## 4-player camera check (no rendering needed: it projects through the live camera). Run the attract demo (4 CPUs)
## on a stage and, every frame of the fight, measure: frames where any standing fighter's head or feet is off screen
## (or under the bottom player panels), and how tall fighters stand on screen (px at 1080p; small = hard to read).
## godot --headless --path . --resolution 1920x1080 --fixed-fps 60 --script res://tests/cam_probe.gd -- --demo --stage=N
## CP_TICKS (default 5400) frames.
var frame := 0
var main: Node = null
var counted := 0
var off := 0
var under := 0
var heights: Array = []
var worst_dist := 0.0
var why := {}
func _initialize():
	seed(int(OS.get_environment("CP_SEED")) if OS.get_environment("CP_SEED") != "" else 7)   # (the demo's fighter mix: same each run)
	change_scene_to_file("res://view/main.tscn")
func _process(_d: float) -> bool:
	frame += 1
	if main == null:
		main = current_scene
		return false
	var s: SimState = main.get("state")
	var cam: Camera3D = main.get("camera")
	if s == null or cam == null or not cam.is_inside_tree(): return false
	if frame == 2 or OS.get_environment("CP_W") != "":
		if OS.get_environment("CP_W") != "": main.set("CAM_HEIGHT_W", float(OS.get_environment("CP_W")))
		if OS.get_environment("CP_AIM") != "": main.set("CAM_AIM_UP", float(OS.get_environment("CP_AIM")))
	var lim := int(OS.get_environment("CP_TICKS")) if OS.get_environment("CP_TICKS") != "" else 5400
	if frame > lim:
		var hs := heights.duplicate(); hs.sort()
		var med: float = hs[hs.size() / 2] if hs.size() > 0 else 0.0
		var p10: float = hs[hs.size() / 10] if hs.size() > 0 else 0.0
		print("CAM stage %d: frames %d, someone off screen %.1f%%, feet under panels %.1f%%, fighter height px median %.0f (smallest 10%%: %.0f), farthest cam %.1f m" % [s.stage_id, counted, 100.0 * off / maxi(counted, 1), 100.0 * under / maxi(counted, 1), med, p10, worst_dist])
		print("   off-screen fighter-frames by edge/state: ", why)
		quit()
		return false
	if s.round_over > 0 or Sim.counting_down(s): return false
	var vs: Vector2 = root.get_visible_rect().size
	var any_off := false
	var any_under := false
	var n := 0
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_STATE] == D.S_KO or f[D.F_GHOST] > 0: continue
		n += 1
		var h: float = FighterDB.defs[f[D.F_CHAR]]["hurt_height"] / 1000.0
		var feet: Vector3 = FighterView.sim_to_world(f[D.F_X], f[D.F_Y], f[D.F_Z])
		var head := feet + Vector3(0, h, 0)
		if cam.is_position_behind(feet) or cam.is_position_behind(head):
			any_off = true; continue
		var a := cam.unproject_position(feet)
		var b := cam.unproject_position(head)
		var st_name := "air" if f[D.F_STATE] in [D.S_AIR, D.S_LAUNCHED, D.S_THROWN, D.S_JUMPSQUAT] or f[D.F_GROUNDED] == 0 else "ground"
		var tag := ""
		if b.y < 0: tag = "top"
		elif a.x < 0 or b.x < 0 or a.x > vs.x or b.x > vs.x: tag = "side"
		elif a.y > vs.y: tag = "bottom"
		if tag != "":
			any_off = true
			why[tag + "/" + st_name] = why.get(tag + "/" + st_name, 0) + 1
		if a.y > vs.y - 110.0 * vs.y / 1080.0: any_under = true
		heights.append(absf(a.y - b.y) * 1080.0 / vs.y)
	if n >= 2:
		counted += 1
		if any_off: off += 1
		if any_under: under += 1
		worst_dist = maxf(worst_dist, float(main.get("cam_dist")))
	return false
