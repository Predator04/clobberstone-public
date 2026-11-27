extends SceneTree
## HOW TO PLAY check: P1 is driven by a scripted stand-in through the hands-on steps (chest, sword, crate throw,
## catch, grab) from TUTORIAL_STEP (default 4 = the chest step) and must finish each within 40 s.
## godot --headless --path . --fixed-fps 60 --script res://tests/tutorial_probe.gd
class Driver extends RefCounted:
	var main: Node
	var level := 0.5
	var t := 0
	var last_xz := Vector2i.ZERO
	var still := 0
	var detour := 0
	var best_d := 1 << 30
	func stick(me: PackedInt32Array, x: int, z: int) -> int:
		var dx := x - me[D.F_X]; var dz := z - me[D.F_Z]
		# no closer for half a second (walked into the square's middle): go round it for a while
		var dist := int(sqrt(float(dx) * dx + float(dz) * dz))
		var goal := Vector2i(x, z)
		if goal != last_xz or dist < best_d - 60:
			best_d = dist
			still = 0
		else:
			still += 1
		last_xz = goal
		if still > 30 and detour == 0:
			still = 0
			detour = 70
			best_d = 1 << 30
		if detour > 0:
			detour -= 1
			var ox := dx
			dx = dz; dz = -ox
		var cy := FX.cos_q(Sim.input_yaw); var sy := FX.sin_q(Sim.input_yaw)
		var sx := (dx * cy - dz * sy) >> 12; var sz := (dx * sy + dz * cy) >> 12
		var b := 0
		if sx > 150: b |= D.IN_RIGHT
		elif sx < -150: b |= D.IN_LEFT
		if sz > 150: b |= D.IN_UP
		elif sz < -150: b |= D.IN_DOWN
		return b
	func near(me: PackedInt32Array, x: int, z: int, r: int) -> bool:
		var dx := x - me[D.F_X]; var dz := z - me[D.F_Z]
		return dx * dx + dz * dz < r * r
	func next_input(s: SimState) -> int:
		t += 1
		var tut: Node = main.tutorial
		var me: PackedInt32Array = s.fighters[0]
		var du: PackedInt32Array = s.fighters[1]
		var tap := t % 8 == 0
		var pl: int = tut.placed
		match int(tut.step):
			3:   # chest: walk to it, hit it
				if pl >= 0 and pl < s.items.size():
					var it: PackedInt32Array = s.items[pl]
					if not near(me, it[D.I_X], it[D.I_Z], 800): return stick(me, it[D.I_X], it[D.I_Z])
					return D.IN_ATTACK if tap else stick(me, it[D.I_X], it[D.I_Z]) & 0
			4:   # sword: walk to it, Action, then Attack
				if int(tut.sub) == 0 and pl >= 0 and pl < s.items.size():
					var it2: PackedInt32Array = s.items[pl]
					if not near(me, it2[D.I_X], it2[D.I_Z], 500): return stick(me, it2[D.I_X], it2[D.I_Z])
					return D.IN_ACTION if tap else 0
				return D.IN_ATTACK if t % 30 == 0 else 0
			5:   # crate: nearest crate / barrel on the ground, Action, then Action again
				if me[D.F_ITEM] >= 0: return D.IN_ACTION if t % 20 == 0 else 0
				var best := -1; var bd := 1 << 60
				for i in s.items.size():
					var c: PackedInt32Array = s.items[i]
					if c[D.I_STATE] != D.IS_GROUND or not (c[D.I_KIND] in [Sim.IK_CRATE, Sim.IK_BARREL]): continue
					var dd := (c[D.I_X] - me[D.F_X]) * (c[D.I_X] - me[D.F_X]) + (c[D.I_Z] - me[D.F_Z]) * (c[D.I_Z] - me[D.F_Z])
					if dd < bd: bd = dd; best = i
				if best < 0: return 0
				var cc: PackedInt32Array = s.items[best]
				if not near(me, cc[D.I_X], cc[D.I_Z], 950): return stick(me, cc[D.I_X], cc[D.I_Z])   # (crates are solid: reached from their side)
				return D.IN_ACTION if tap else 0
			6:   # catch: Action when the barrel is close and coming; then throw it
				if me[D.F_ITEM] >= 0: return D.IN_ACTION if t % 20 == 0 else 0
				if pl >= 0 and pl < s.items.size() and s.items[pl][D.I_STATE] == D.IS_FLYING:
					var b: PackedInt32Array = s.items[pl]
					var dx := b[D.I_X] - me[D.F_X]; var dz := b[D.I_Z] - me[D.F_Z]
					if dx * dx + dz * dz < 1100 * 1100: return D.IN_ACTION
				return 0
			7:   # grab: walk to the dummy, Action, then Attack
				if int(tut.sub) == 1: return D.IN_ATTACK if tap else 0
				if not near(me, du[D.F_X], du[D.F_Z], 900): return stick(me, du[D.F_X], du[D.F_Z])
				return D.IN_ACTION if tap else 0
		return 0

var main: Node = null
var drv: Driver = null
var last_step := -1
var step_t := 0.0
var rt := 0.0
var fails := 0
var lines: PackedStringArray = []
var shot_t := -1   # TP_SHOT=<prefix>: real-render frames right after the chest step is done (needs xvfb, no --headless)

func _initialize():
	if OS.get_environment("TUTORIAL_STEP") == "": OS.set_environment("TUTORIAL_STEP", "4")
	GameConfig.args = PackedStringArray(["--local", "--tutorial", "--p1=0"])
	change_scene_to_file("res://view/main.tscn")

func _process(d: float) -> bool:
	rt += d
	if main == null:
		main = current_scene
		return false
	if main.get("tutorial") == null or main.get("state") == null: return false
	if drv == null:
		drv = Driver.new()
		drv.main = main
	main.slots[0]["kind"] = "cpu"
	main.bots[0] = drv
	var st: int = int(main.tutorial.step)
	if OS.get_environment("TP_SHOT") != "":
		if shot_t < 0 and st == 3 and main.tutorial.nice_t >= 0.0: shot_t = 0
		if shot_t >= 0:
			shot_t += 1
			if shot_t in [1, 6, 15, 40]:
				root.get_texture().get_image().save_png("%s_%d.png" % [OS.get_environment("TP_SHOT"), shot_t])
			if shot_t > 41:
				var live := []
				for it in main.state.items:
					if it[D.I_STATE] != D.IS_NONE: live.append("%s@%d,%d,%d" % [Sim.item_name(it[D.I_KIND]), it[D.I_X], it[D.I_Y], it[D.I_Z]])
				var me: PackedInt32Array = main.state.fighters[0]
				print("after the chest: P1 at %d,%d,%d  items %s" % [me[D.F_X], me[D.F_Y], me[D.F_Z], str(live)])
				quit(); return false
		if last_step >= 0: lines.append("  step %d done in %.1f s" % [last_step + 1, rt - step_t])
		last_step = st
		step_t = rt
	if st >= 8:
		lines.append("TUTORIAL PROBE: %s" % ("PASS" if fails == 0 else "FAIL"))
		print("\n".join(lines)); quit(); return false
	if rt - step_t > 40.0:
		fails += 1
		var me: PackedInt32Array = main.state.fighters[0]
		var pl: int = int(main.tutorial.placed)
		var it: Variant = main.state.items[pl] if pl >= 0 and pl < main.state.items.size() else null
		lines.append("  step %d STUCK (sub %d) me %d,%d,%d state %d item %d  placed %d %s" % [st + 1, int(main.tutorial.sub), me[D.F_X], me[D.F_Y], me[D.F_Z], me[D.F_STATE], me[D.F_ITEM], pl, str(it)])
		lines.append("TUTORIAL PROBE: FAIL")
		print("\n".join(lines)); quit(); return false
	return false
