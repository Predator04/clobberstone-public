## "Clawtrap Arcade": the floor of a giant claw machine on a seaside boardwalk. Everything that
## collides comes from the sim layout (Stage.LAYOUTS[PH_ARCADE]); this file dresses it and animates
## the piston blocks (Stage.top_of / piston_state: flush, flashing, rising, up, sinking) and the
## giant claw (Stage.claw_state / claw_lane / claw_dir / claw_x_at): parked high, lowering at the
## start of its lane while the lane flashes, sweeping along it, then rising and moving to the next.
## Once a fight the machine TILTs (Stage.PH_TILT): 5 s of the marquee flashing TILT, the caps and the
## floor flashing, then the nine blocks lock into a stepped pyramid (KING OF THE HILL on the marquee,
## the floor in new colours). (2026-11-28) Candy-striped light-pole models on the poles; three pinball bumpers along the
## south side (_bumpers; Stage.BUMPERS, Sim._bumper_tick): they flash, squash and pop a score when they bounce someone.
class_name StageArcade
extends StageClock

# The pinball bumpers (2026-11-28): pb_* (names no other class uses). Per bumper: [root Node3D, the model's Node3D (it
# squashes), its OmniLight3D, its floor halo's material, its score Label3D].
var pb: Array = []
const AP_H := 7.6               # the candy-striped pole model on the poles (its own proportions) ...
const AP_R := 0.24              # ... its shaft (its base disc still covers the sim's pole)
const PB_FLASH := 14            # ticks a bumper flashes after a bounce

const CANDY := [Color(0.95, 0.35, 0.4), Color(0.3, 0.62, 0.98), Color(1.0, 0.78, 0.2), Color(0.45, 0.85, 0.45),
	Color(0.75, 0.45, 0.95), Color(1.0, 0.55, 0.25), Color(0.25, 0.82, 0.82), Color(0.98, 0.5, 0.75), Color(0.6, 0.8, 0.3)]
const CLAW_PARK_Y := 22.0   # parked up out of shot
const CLAW_LOW_Y := 1.6

var pistons: Array = []       # [plat, body MeshInstance3D, cap MeshInstance3D, cap material]
var claw: Node3D              # the claw head (moves in x / y / z)
var prongs: Array = []        # three prong pivots (open / close)
var cable: MeshInstance3D
var bridge: Node3D            # the gantry beam across the cabinet, follows the claw's x
var lane_strip: MeshInstance3D
var lane_mat: StandardMaterial3D
var marquee: Label3D
var shown_tilt := -1          # 0 the normal game, 1 the TILT warning, 2 the new game (what the marquee / floor show)
const TILE_A := Color(0.98, 0.92, 0.78)
const TILE_B := Color(0.6, 0.84, 0.86)
const TILT_A := Color(0.99, 0.85, 0.95)
const TILT_B := Color(0.62, 0.45, 0.92)

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_ARCADE]
	var half: float = lay["half"] / 1000.0
	_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_arcade_floor(half)
	_poles(lay["poles"], "arcade_pole", AP_H, AP_R)   # (2026-11-28: candy-striped light poles; the joystick balls only without them)
	if not PropModels.has("arcade_pole"): _joystick_tops(lay["poles"])
	var rest := []
	for p in lay["plats"]:
		if Stage.is_piston(p): _piston(p, pistons.size())
		else: rest.append(p)
	_platforms(rest)
	_hatches(lay.get("hatches", []))
	_cabinet(half)
	_gantry(half)
	_boardwalk(half)
	_bumpers()
	cur = self

# ------------------------------------------------------------------- the pinball bumpers (2026-11-28)
## Each bumper (PropModels "arcade_bumper", fitted to the sim's body: Stage.BUMPER_R across, Stage.BUMPER_H tall) on a
## glowing halo ring on the floor, with its own light; a bounce makes it flash, squash and pop "+100".
func _bumpers() -> void:
	var r := Stage.BUMPER_R / 1000.0
	var h := Stage.BUMPER_H / 1000.0
	for bp in Stage.BUMPERS:
		var root := Node3D.new()
		root.position = FighterView.sim_to_world(bp[0], 0, bp[1])
		cur.add_child(root)
		var body := Node3D.new()
		root.add_child(body)
		if PropModels.has("arcade_bumper"):
			body.add_child(PropModels.fit("arcade_bumper", Vector3(r * 2.1, h, r * 2.1)))
		else:
			_cyl(r * 0.8, r * 0.9, h * 0.5, Vector3(0, h * 0.25, 0), _plain("pb_rubber", Color(0.1, 0.1, 0.12), 0.0, 0.6), Vector3.ZERO, 24, body)
			_cyl(r, r, h * 0.2, Vector3(0, h * 0.6, 0), _plain("arcade_red", Color(0.92, 0.25, 0.3), 0.0, 0.5), Vector3.ZERO, 24, body)
			_cyl(r * 0.2, r * 0.9, h * 0.3, Vector3(0, h * 0.85, 0), _plain("arcade_gold", Color(1.0, 0.8, 0.25), 0.3, 0.35), Vector3.ZERO, 24, body)
		var halo_m := _dk_glow(Color(1.0, 0.85, 0.3), 1.2, 0.55)
		var keep := cur
		cur = root
		var halo := _dk_ring(r + 0.25, 0.16, halo_m)
		cur = keep
		halo.position = Vector3(0, 0.03, 0)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.75, 0.35)
		lamp.light_energy = 0.4
		lamp.omni_range = 4.0
		lamp.position = Vector3(0, h + 0.4, 0)
		root.add_child(lamp)
		var score := Label3D.new()
		score.text = "+100"
		score.font_size = 96
		score.pixel_size = 0.0065
		score.outline_size = 18
		score.modulate = Color(1.0, 0.95, 0.4)
		score.outline_modulate = Color(0.7, 0.1, 0.35)
		score.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		score.no_depth_test = true
		score.visible = false
		root.add_child(score)
		pb.append([root, body, lamp, halo_m, score])

## The bumpers each frame: after a bounce (its record's O_LAST) a flash of light and colour, a squash and spring back,
## and (a body bounced, not a loose thing) "+100" floating up; at rest a gentle glow, its lights chasing.
func _pb_update(s: SimState) -> void:
	for i in pb.size():
		var e: Array = pb[i]
		var last := Sim.obj_last(s, i) if Stage.has_bumpers(s) else -1
		var k := s.frame - last if last >= 0 else 9999
		var fl := clampf(1.0 - float(k) / PB_FLASH, 0.0, 1.0)
		var body: Node3D = e[1]
		var sq := sin(clampf(float(k) / 10.0, 0.0, 1.0) * PI) * 0.14 if k < 10 else 0.0
		body.scale = Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5)
		(e[2] as OmniLight3D).light_energy = 0.4 + 0.15 * sin(phase_t * 3.0 + i) + 5.0 * fl
		var hm: StandardMaterial3D = e[3]
		hm.emission_energy_multiplier = 1.2 + 0.3 * sin(phase_t * 4.0 + i * 2.0) + 4.0 * fl
		hm.emission = Color(1.0, 0.85, 0.3).lerp(Color(1.0, 0.35, 0.8), fl)
		var lab: Label3D = e[4]
		lab.visible = k < 45 and Sim.obj_field(s, i, D.O_OWNER) >= 0
		if lab.visible:
			lab.position = Vector3(0, Stage.BUMPER_H / 1000.0 + 0.6 + k * 0.03, 0)
			lab.modulate.a = clampf(1.0 - (k - 25) / 20.0, 0.0, 1.0)

## A checkerboard play field inside a candy-striped kerb, on boardwalk planks.
func _arcade_floor(half: float) -> void:
	var planks := _pbr("deck", "deck", 1.6, 0.0)
	_box(Vector3(half * 2 + 60, 0.5, half * 2 + 60), Vector3(0, -0.26, 0), planks)
	var light := _plain("arcade_tile_a", TILE_A, 0.0, 0.6)
	var dark := _plain("arcade_tile_b", TILE_B, 0.0, 0.6)
	var n := 10
	var t := half * 2 / n
	for i in n:
		for j in n:
			_box(Vector3(t, 0.04, t), Vector3(-half + t * (i + 0.5), 0.0, -half + t * (j + 0.5)), light if (i + j) % 2 == 0 else dark)
	var red := _plain("arcade_red", Color(0.92, 0.25, 0.3), 0.0, 0.5)
	var white := _plain("arcade_white", Color(0.98, 0.97, 0.94), 0.0, 0.5)
	for side in 4:
		var along := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var seg := 1.0
		for k in int(half * 2 / seg) + 2:
			var o := -half - 0.5 + k * seg
			var pos := Vector3(o, 0.15, sgn * (half + 0.3)) if along else Vector3(sgn * (half + 0.3), 0.15, o)
			_box(Vector3(seg, 0.3, 0.6) if along else Vector3(0.6, 0.3, seg), pos, red if k % 2 == 0 else white)

## A piston block: a candy-coloured body that grows with the block's top, a lighter cap that
## flashes before it rises, and a coloured pad on the floor showing where it comes up.
func _piston(p: Array, k: int) -> void:
	var x0: float = p[0] / 1000.0
	var x1: float = p[1] / 1000.0
	var z0: float = -p[3] / 1000.0
	var z1: float = -p[2] / 1000.0
	var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
	var w := x1 - x0
	var d := z1 - z0
	var col: Color = CANDY[k % CANDY.size()]
	var body_m := _plain("piston_body_%d" % k, col, 0.0, 0.55)
	var cap_m := StandardMaterial3D.new()
	cap_m.albedo_color = col.lightened(0.35)
	cap_m.roughness = 0.45
	cap_m.emission_enabled = true
	cap_m.emission = Color(1, 1, 1)
	cap_m.emission_energy_multiplier = 0.0
	mats["piston_cap_%d" % k] = cap_m
	var pad_m := _plain("piston_pad_%d" % k, col.darkened(0.15), 0.0, 0.6)
	# the pad: a coloured frame on the floor (the cap covers its middle while flush)
	for e in [[Vector3(w, 0.05, 0.18), Vector3(0, 0.02, d / 2 - 0.09)], [Vector3(w, 0.05, 0.18), Vector3(0, 0.02, -d / 2 + 0.09)],
			[Vector3(0.18, 0.05, d), Vector3(w / 2 - 0.09, 0.02, 0)], [Vector3(0.18, 0.05, d), Vector3(-w / 2 + 0.09, 0.02, 0)]]:
		_box(e[0], c + e[1], pad_m)
	var body := _box(Vector3(w - 0.04, 1.0, d - 0.04), c, body_m)
	body.visible = false
	var cap := _box(Vector3(w, 0.12, d), c + Vector3(0, 0.03, 0), cap_m)
	# a star on the cap so the blocks read as toys
	var star_m := _plain("piston_star", Color(1.0, 0.95, 0.6), 0.0, 0.4)
	var star := _cyl(0.45, 0.45, 0.03, Vector3(0, 0.075, 0), star_m, Vector3.ZERO, 5, cap)
	star.position = Vector3(0, 0.075, 0)
	pistons.append([p, body, cap, cap_m])

## A big red ball on top of each pole: they're the cabinet's giant joysticks.
func _joystick_tops(list: Array) -> void:
	var ball_m := _plain("joy_ball", Color(0.95, 0.2, 0.25), 0.0, 0.25)
	for pole in list:
		var base := FighterView.sim_to_world(pole[0], 0, pole[1])
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.75; sm.height = 1.5
		mi.mesh = sm
		mi.material_override = ball_m
		mi.position = base + Vector3(0, 8.7, 0)
		cur.add_child(mi)

## The machine's cabinet: tall glass on the two far sides with bright frame posts, a marquee sign
## over the back, low rails on the near sides so the camera sees in.
func _cabinet(half: float) -> void:
	var yaw := Sim.input_yaw * TAU / 4096.0
	var away := Vector3(sin(yaw), 0, -cos(yaw))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.9, 1.0, 0.18)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.9
	mats["arcade_glass"] = glass
	var frame := _plain("arcade_frame", Color(0.95, 0.3, 0.35), 0.0, 0.4)
	var gold := _plain("arcade_gold", Color(1.0, 0.8, 0.25), 0.3, 0.35)
	var e := half + 1.2
	for side in 4:
		var n2: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var far := n2.dot(away) > 0.1
		var along_x := absf(n2.z) > 0.5
		var pos := n2 * e
		var h := 12.0 if far else 1.0
		if far:
			_box(Vector3(e * 2, h, 0.08) if along_x else Vector3(0.08, h, e * 2), pos + Vector3(0, h / 2, 0), glass)
		else:
			_box(Vector3(e * 2, 0.15, 0.2) if along_x else Vector3(0.2, 0.15, e * 2), pos + Vector3(0, h, 0), gold)
		if far: _box(Vector3(e * 2 + 0.6, 0.5, 0.5) if along_x else Vector3(0.5, 0.5, e * 2 + 0.6), pos + Vector3(0, 12.0, 0), frame)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			if Vector3(cx, 0, cz).normalized().dot(away) < -0.3: continue   # (not between the camera and the fight)
			_box(Vector3(0.6, 12.2, 0.6), Vector3(cx * e, 6.1, cz * e), frame)
			_cyl(0.45, 0.45, 0.4, Vector3(cx * e, 12.4, cz * e), gold, Vector3.ZERO, 16)
	# marquee over the far side
	var back := (Vector3(1, 0, 0) if absf(away.x) > absf(away.z) else Vector3(0, 0, 1)) * signf(away.x if absf(away.x) > absf(away.z) else away.z)
	var sign_pos := back * (e + 0.3) + Vector3(0, 14.2, 0)
	var board := _box(Vector3(10.0, 3.2, 0.5), sign_pos, frame)
	board.rotation.y = atan2(back.x, back.z)
	var lbl := Label3D.new()
	lbl.text = "CLAWTRAP"
	lbl.font_size = 220
	lbl.outline_size = 40
	lbl.modulate = Color(1.0, 0.9, 0.35)
	lbl.outline_modulate = Color(0.45, 0.1, 0.15)
	lbl.position = sign_pos - back * 0.3
	lbl.rotation.y = atan2(-back.x, -back.z)
	lbl.pixel_size = 0.012
	cur.add_child(lbl)
	marquee = lbl
	# bulbs round the sign
	var bulb := _plain("arcade_bulb", Color(1.0, 0.95, 0.7), 0.0, 0.3, Color(1.0, 0.85, 0.45), 2.5)
	var side_v := Vector3(back.z, 0, -back.x)
	for k in 12:
		var u := (k / 11.0 - 0.5) * 9.4
		for vy in [-1.45, 1.45]:
			var b := _cyl(0.12, 0.12, 0.12, sign_pos - back * 0.28 + side_v * u + Vector3(0, vy, 0), bulb, Vector3(PI / 2, 0, 0), 8)
			b.rotation.y = atan2(back.x, back.z)

## The claw: a cable from high above and the claw head with three prongs.
func _gantry(half: float) -> void:
	var steel := _plain("gantry", Color(0.85, 0.87, 0.92), 0.6, 0.3)
	var yellow := _plain("gantry_yellow", Color(1.0, 0.8, 0.2), 0.2, 0.4)
	var e := half + 1.2
	# (the gantry itself stays out of shot: up high it would hang between the camera and the fight;
	# the cable runs up out of view)
	bridge = Node3D.new()
	cur.add_child(bridge)
	claw = Node3D.new()
	claw.scale = Vector3.ONE * 1.8
	cur.add_child(claw)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.55; hm.bottom_radius = 0.75; hm.height = 0.7
	hub.mesh = hm
	hub.material_override = steel
	hub.position = Vector3(0, 0.9, 0)
	claw.add_child(hub)
	var cap := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.5; cm.height = 0.6
	cap.mesh = cm
	cap.material_override = yellow
	cap.position = Vector3(0, 1.3, 0)
	claw.add_child(cap)
	for k in 3:
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 0.6, 0)
		pivot.rotation.y = k * TAU / 3.0
		claw.add_child(pivot)
		var upper := MeshInstance3D.new()
		var um := BoxMesh.new()
		um.size = Vector3(0.18, 0.9, 0.18)
		upper.mesh = um
		upper.material_override = steel
		upper.position = Vector3(0, -0.4, 0.45)
		upper.rotation.x = 0.5
		pivot.add_child(upper)
		var tip := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.16, 0.6, 0.16)
		tip.mesh = tm
		tip.material_override = yellow
		tip.position = Vector3(0, -0.95, 0.55)
		tip.rotation.x = -0.4
		pivot.add_child(tip)
		prongs.append(pivot)
	cable = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.05; cyl.bottom_radius = 0.05; cyl.height = 1.0
	cable.mesh = cyl
	cable.material_override = steel
	cur.add_child(cable)
	# the lane the claw will sweep: a flashing strip on the floor
	lane_strip = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(e * 2, 0.02, Stage.CLAW_HW * 2 / 1000.0)
	lane_strip.mesh = lm
	lane_mat = StandardMaterial3D.new()
	lane_mat.albedo_color = Color(1.0, 0.85, 0.2, 0.35)
	lane_mat.emission_enabled = true
	lane_mat.emission = Color(1.0, 0.7, 0.15)
	lane_mat.emission_energy_multiplier = 1.5
	lane_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lane_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lane_strip.material_override = lane_mat
	lane_strip.visible = false
	cur.add_child(lane_strip)

## Outside the cabinet: piles of giant plush balls and prize capsules on the boardwalk, and the sea.
func _boardwalk(half: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8888
	for k in 40:
		var a := rng.randf() * TAU
		var r := rng.randf_range(half + 3.0, half + 9.0)
		var rad := rng.randf_range(0.5, 1.2)
		if k % 3 == 0 and PropModels.has("plush"):
			# every third prize is a giant plush toy (the real model), sitting facing the cabinet
			var toy := PropModels.fit("plush", Vector3(0, rad * 2.6, 0))
			toy.position = Vector3(cos(a) * r, 0, sin(a) * r)
			toy.rotation.y = atan2(-toy.position.x, -toy.position.z) + rng.randf_range(-0.5, 0.5)
			cur.add_child(toy)
			continue
		var m := _plain("plush_%d" % (k % CANDY.size()), CANDY[k % CANDY.size()], 0.0, 0.85)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = rad; sm.height = rad * 2
		mi.mesh = sm
		mi.material_override = m
		mi.position = Vector3(cos(a) * r, rad * 0.9, sin(a) * r)
		cur.add_child(mi)
	var sea := _plain("arcade_sea", Color(0.2, 0.55, 0.85), 0.0, 0.2)
	_box(Vector3(400, 0.1, 400), Vector3(0, -3.0, 0), sea)

func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	for lv in lifts: lv.update(s)
	var tilted := s.stage_phase == Stage.PH_TILT
	var warn := Stage.shift_warning(s) > 0
	_update_tilt_look(2 if tilted else (1 if warn else 0))
	var tilt_plats: Array = Stage.LAYOUTS[Stage.PH_TILT]["plats"]
	for i in pistons.size():
		var pe: Array = pistons[i]
		var p: Array = tilt_plats[i] if tilted else pe[0]
		var top := Stage.top_of(s, p) / 1000.0
		var body: MeshInstance3D = pe[1]
		body.visible = top > 0.02
		if body.visible:
			body.scale = Vector3(1, top, 1)
			body.position.y = top / 2
		var cap: MeshInstance3D = pe[2]
		cap.position.y = maxf(top, 0.0) - 0.06 + 0.09
		var st := Stage.piston_state(s, p) if not tilted else 0
		var fr := 0.4 if GameConfig.calm_flash else 1.0   # (REDUCE FLASHING: the warnings blink slower, under 1.5 a second)
		var flash := 0.5 + 0.5 * sin(phase_t * 22.0 * fr)
		var cm := pe[3] as StandardMaterial3D
		if warn:   # TILT: every cap flashes, chasing round the grid
			cm.emission = Color.from_hsv(fmod(phase_t * 0.8 + i / 9.0, 1.0), 0.6, 1.0)
			cm.emission_energy_multiplier = 1.6 * (0.5 + 0.5 * sin(phase_t * 18.0 * fr + i * 0.7))
		elif tilted and s.stage_timer < Stage.RISE_TICKS:
			cm.emission = Color(1, 1, 1)
			cm.emission_energy_multiplier = 0.8 * flash
		else:
			cm.emission = Color(1, 1, 1)
			cm.emission_energy_multiplier = flash * 1.2 if st == 1 else 0.0
	if warn:
		var fk := 0.5 + 0.5 * sin(phase_t * 10.0)
		for key in ["arcade_tile_a", "arcade_tile_b"]:
			var tm: StandardMaterial3D = mats.get(key)
			if tm == null: continue
			tm.emission_enabled = true
			tm.emission = Color(1.0, 0.4, 0.8)
			tm.emission_energy_multiplier = 0.35 * fk if key == "arcade_tile_a" else 0.35 * (1.0 - fk)
	if marquee != null and warn: marquee.modulate = Color(1, 0.25, 0.35).lerp(Color(1, 0.95, 0.4), 0.5 + 0.5 * sin(phase_t * 16.0))
	_update_claw(s)
	_pb_update(s)

## Marquee text and floor colours for the normal game (0), the TILT warning (1) and the new game (2).
func _update_tilt_look(k: int) -> void:
	if k == shown_tilt: return
	shown_tilt = k
	if marquee != null:
		marquee.text = ["CLAWTRAP", "TILT!", "KING OF THE HILL"][k]
		marquee.font_size = 220 if k < 2 else 150
		marquee.modulate = Color(1.0, 0.9, 0.35) if k != 2 else Color(1.0, 0.55, 0.9)
	var a: StandardMaterial3D = mats.get("arcade_tile_a")
	var b: StandardMaterial3D = mats.get("arcade_tile_b")
	if a == null or b == null: return
	for m in [a, b]:
		m.emission_enabled = k == 2
		m.emission_energy_multiplier = 0.15
	a.albedo_color = TILT_A if k == 2 else TILE_A
	b.albedo_color = TILT_B if k == 2 else TILE_B
	a.emission = TILT_A
	b.emission = TILT_B

## The HUD line for the TILT and the new game (main shows it over the usual phase text): [text, colour] or [].
func phase_text(s: SimState, t: float) -> Array:
	var w := Stage.shift_warning(s)
	if w > 0: return [TranslationServer.translate("TILT!  NEW GAME IN %d") % w, Color.from_hsv(fmod(t * 0.7, 1.0), 0.45, 1.0)]
	if s.stage_phase != Stage.PH_TILT: return []
	var cs := Stage.claw_state(s)
	if cs == 1: return ["THE CLAW!  GET UP ON A BLOCK OR OUT OF ITS LANE!", Color(1, 0.85, 0.3).lerp(Color(1, 1, 0.85), 0.5 + 0.5 * sin(t * 14.0))]
	if cs == 2: return ["JUMP IT!", Color(1, 0.85, 0.45)]
	if s.stage_timer < Stage.TILT_PRIZE_AT + 60: return ["KING OF THE HILL!  CLIMB TO THE TOP!", Color(1, 0.6, 0.9).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 12.0))]
	if s.stage_timer < Stage.TILT_PRIZE_AT + 200: return ["A PRIZE ON THE SUMMIT!", Color(1, 0.85, 0.35)]
	return []

func _update_claw(s: SimState) -> void:
	var t := s.stage_timer % Stage.CLAW_EVERY
	var k := s.stage_timer / Stage.CLAW_EVERY
	var st := Stage.claw_state(s)
	var on: bool = Stage.LAYOUTS[Stage.PH_ARCADE].get("claw", false) and s.hazards != 0
	var lane: int = Stage.CLAW_LANES[k % Stage.CLAW_LANES.size()]
	var dir := 1 if k % 2 == 0 else -1
	var start_x := -dir * Stage.CLAW_FROM
	var pos: Vector3
	var open := 0.0
	if not on:
		pos = FighterView.sim_to_world(0, 0, 0) + Vector3(0, CLAW_PARK_Y, 0)
	elif st == 2:
		pos = FighterView.sim_to_world(Stage.claw_x_at(s, s.stage_timer), 0, lane) + Vector3(0, CLAW_LOW_Y, 0)
		open = 1.0
	elif st == 1:
		var u := clampf(float(t - Stage.CLAW_WARN_AT) / float(Stage.CLAW_SWEEP_AT - Stage.CLAW_WARN_AT), 0.0, 1.0)
		pos = FighterView.sim_to_world(start_x, 0, lane) + Vector3(0, lerpf(CLAW_PARK_Y, CLAW_LOW_Y, u * u), 0)
		open = u
	else:
		# rise from the end of the last run, then glide across to the start of the next lane
		var pk := k - 1
		var plane: int = Stage.CLAW_LANES[posmod(pk, Stage.CLAW_LANES.size())]
		var pdir := 1 if posmod(pk, 2) == 0 else -1
		var end := FighterView.sim_to_world(pdir * Stage.CLAW_FROM, 0, plane)
		var nxt := FighterView.sim_to_world(start_x, 0, lane)
		if k == 0: end = nxt
		var rise := clampf(t / 90.0, 0.0, 1.0)
		var glide := clampf((t - 90.0) / float(Stage.CLAW_WARN_AT - 120), 0.0, 1.0)
		pos = end.lerp(nxt, glide * glide * (3.0 - 2.0 * glide)) + Vector3(0, lerpf(CLAW_LOW_Y, CLAW_PARK_Y, rise), 0)
		open = 0.0
	claw.position = pos
	for pv in prongs: pv.rotation.x = -0.55 * open
	bridge.position.x = pos.x
	cable.position = Vector3(pos.x, (30.0 + pos.y + 2.6) / 2.0, pos.z)
	cable.scale = Vector3(1, maxf(30.0 - pos.y - 2.6, 0.1), 1)
	lane_strip.visible = on and st > 0
	if lane_strip.visible:
		lane_strip.position = FighterView.sim_to_world(0, 0, lane) + Vector3(0, 0.05, 0)
		lane_mat.albedo_color.a = (0.25 + 0.25 * sin(phase_t * (10.0 if st == 1 else 18.0))) if st == 1 else 0.3

func shake(_s: SimState) -> float:
	return 0.0
