## Clocktower Square: a cobbled town square laid out as a giant clock face, with the great clock's
## tower in the far corner. Everything that collides comes from the sim layout
## (Stage.LAYOUTS[PH_CLOCK]); this file dresses it and animates the minute hand that sweeps the
## square every 45 s (Stage.hand_state / Stage.hand_angle).
## At midnight (Stage.PH_MIDNIGHT, from 90 s with hazards on) night falls over five seconds (_set_night), four hour
## stones rise out of the dial at XII, III, VI and IX (_hour_stones: their tops lie flush in the cobbles before) and
## the hand keeps the quicker timetable Stage.hand_times gives.
## (2026-11-28) The bell in its frame south-east of the plinth (_bell; Stage.bell_state), street-lamp models on the poles.
## Reuses the Skyhook helpers (sky, materials, lamp posts, balconies, hatches, pole fading).
## Cobble and sandstone textures come from tools/make_cobbles.py (procedural).
class_name StageClock
extends StageSkyhook

const CDIR := "res://assets/stage/clock/"
const RAISED := 1.38          # how far the resting hand is tilted up off the cobbles (radians)
const HAND_ROOT := 1.75       # where the visible hand starts (the brass collar round the plinth)

var hand_pivot: Node3D        # turns the hand round the centre
var hand_arm: Node3D          # tilts it up off the cobbles while it rests
var tip_dust: CPUParticles3D
var tower_minute: Node3D
var tower_hour: Node3D
var bell: Node3D
var bell_light: OmniLight3D
var face_light: OmniLight3D
var hour_stones: Array = []   # [platform (PH_MIDNIGHT riser), Node3D whose origin is the stone's top]
var front_mats: Array = []    # the painted house fronts (their windows glow a little more at night)
var _night := -1.0            # how far night has fallen, 0..1 (last applied)
var _day := {}                # the daytime values night is mixed from (read the first time, after CartoonLook)
# The square's bell (2026-11-28; Stage.bell_state): built by this class's build() only (Arcade, Frostpeak, the galleon
# and the Depot are built on this class with their own build() and update_phase()). bl_*: names no subclass uses.
var bl_toys := false
var bl_swing: Node3D          # the bell itself (cut off the frame model), swinging on the beam
var bl_wave: MeshInstance3D   # the shockwave: a glowing band running out over the cobbles ...
var bl_wall: MeshInstance3D   # ... and a shimmering wall over it
var bl_wave_mat: StandardMaterial3D
var bl_wall_mat: ShaderMaterial
var bl_reach: MeshInstance3D  # the shockwave's reach, a ring on the cobbles while it winds up
var bl_reach_mat: StandardMaterial3D
var bl_dust: CPUParticles3D
var bl_ready: MeshInstance3D  # round the frame while it can be rung
var bl_flash: OmniLight3D
var bl_ang := 0.0

## Textures for this stage live in their own folder; anything else falls back to the Skyhook set.
func _tex(name: String) -> Texture2D:
	if ResourceLoader.exists(CDIR + name): return load(CDIR + name) as Texture2D
	return super._tex(name)

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_CLOCK]
	var half: float = lay["half"] / 1000.0
	_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_square(half)
	_clock_face()
	_surroundings(half)
	_poles(lay["poles"], "clock_lamp", LAMP_H)   # (2026-11-28: the square's own street lamps)
	_clock_platforms(lay["plats"].slice(0, Stage.CLOCK_BELL_PLAT))   # (the bell's frame: the model, below)
	_hour_stones()
	_hatches(lay.get("hatches", []))
	_hand()
	_bell(lay["objs"][Stage.CLOCK_BELL])
	bl_toys = true
	cur = self

const LAMP_H := 6.2            # the street lamp model on the poles (its own proportions)

# ------------------------------------------------------------------- the bell (2026-11-28)
## The bell in its timber frame (PropModels "clock_bell", fitted to the frame's block, Stage.CLOCK_BELL_PLAT: its beam
## is the block's top), the bell itself cut off the model at load so it can swing on the beam. A green ring round it on
## the cobbles while it can be rung. Hit: it swings back and forth harder and harder (its reach shows as a ring on the
## cobbles), then rings: a flash, a glowing band and a shimmering wall run out to its reach, dust thrown up; it hums
## on, swinging less and less.
func _bell(e: Dictionary) -> void:
	var p: Array = Stage.LAYOUTS[Stage.PH_CLOCK]["plats"][Stage.CLOCK_BELL_PLAT]
	var c := FighterView.sim_to_world((p[0] + p[1]) / 2, 0, (p[2] + p[3]) / 2)
	var w: float = (p[1] - p[0]) / 1000.0
	var d: float = (p[3] - p[2]) / 1000.0
	var top: float = p[4] / 1000.0
	var root := Node3D.new()
	root.position = c
	cur.add_child(root)
	bl_swing = Node3D.new()
	if PropModels.has("clock_bell"):
		var m := PropModels.fit("clock_bell", Vector3(w, top, d))
		root.add_child(m)
		var cut := _split_model(m, func(f: Vector3) -> bool:
			var dx := absf(f.x - 0.5)
			if f.y >= 0.42 and f.y <= 0.88: return dx < (0.2 if f.y > 0.78 else 0.26)
			return f.y > 0.13 and f.y < 0.42 and dx < 0.07)
		if not cut.is_empty():
			var hi: Vector3 = cut[2]
			var lo: Vector3 = cut[1]
			var piv := Vector3((lo.x + hi.x) / 2, hi.y, (lo.z + hi.z) / 2)
			bl_swing.position = piv
			var bell: MeshInstance3D = cut[0]
			bell.transform = Transform3D(Basis.IDENTITY, -piv) * bell.transform
			bl_swing.add_child(bell)
		root.add_child(bl_swing)
	else:
		var slab := _pbr("slab", "slab", 2.4, 0.0)
		var wood := _plain("bl_wood", Color(0.62, 0.38, 0.18), 0.0, 0.8)
		var brass := _pbr("brass", "brass", 1.2, 0.85)
		_box(Vector3(w, 0.3, d), c + Vector3(0, 0.15, 0), slab)
		for sx in [-1.0, 1.0]: _box(Vector3(0.25, top - 0.3, 0.3), c + Vector3(sx * (w / 2 - 0.2), 0.3 + (top - 0.3) / 2, 0), wood)
		_box(Vector3(w, 0.25, 0.35), c + Vector3(0, top - 0.12, 0), wood)
		bl_swing.position = Vector3(0, top - 0.3, 0)
		root.add_child(bl_swing)
		_cyl(0.35, 0.75, 1.2, Vector3(0, -0.75, 0), brass, Vector3.ZERO, 20, bl_swing)
	# the shockwave: a band on the cobbles and a wall over it (both scaled out to the wave's radius)
	var at := FighterView.sim_to_world(Stage.BELL_AT[0], 0, Stage.BELL_AT[1])
	bl_wave_mat = _dk_glow(Color(1.0, 0.85, 0.45), 2.2, 0.8)
	bl_wave = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.86; tor.outer_radius = 1.0; tor.rings = 64
	bl_wave.mesh = tor
	bl_wave.material_override = bl_wave_mat
	bl_wave.position = at + Vector3(0, 0.04, 0)
	bl_wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bl_wave.visible = false
	cur.add_child(bl_wave)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;
uniform float a = 1.0;
void fragment() {
	float v = 1.0 - UV.y;
	float shimmer = 0.75 + 0.25 * sin(UV.x * 120.0 + TIME * 20.0);
	ALBEDO = vec3(1.0, 0.85, 0.5) * a * pow(v, 1.6) * shimmer;
}"""
	bl_wall_mat = ShaderMaterial.new()
	bl_wall_mat.shader = sh
	bl_wall_mat.set_meta("painted", true)
	bl_wall = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0; cm.bottom_radius = 1.0; cm.height = 1.0; cm.radial_segments = 64
	cm.cap_top = false; cm.cap_bottom = false
	bl_wall.mesh = cm
	bl_wall.material_override = bl_wall_mat
	bl_wall.position = at + Vector3(0, 0.45, 0)
	bl_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bl_wall.visible = false
	cur.add_child(bl_wall)
	bl_reach_mat = _dk_glow(Color(1.0, 0.55, 0.15), 2.4, 0.7)
	bl_reach = _dk_ring(Stage.BELL_R / 1000.0, 0.3, bl_reach_mat)
	bl_reach.position = at + Vector3(0, 0.03, 0)
	bl_reach.visible = false
	bl_ready = _dk_ring(maxf(w, d) / 2 + 0.45, 0.12, _dk_glow(Color(0.35, 1.0, 0.45), 2.0, 0.7))
	bl_ready.position = at + Vector3(0, 0.03, 0)
	bl_dust = CPUParticles3D.new()
	bl_dust.position = at + Vector3(0, 0.1, 0)
	bl_dust.emitting = false
	bl_dust.one_shot = true
	bl_dust.explosiveness = 0.9
	bl_dust.amount = 90
	bl_dust.lifetime = 0.9
	bl_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	bl_dust.emission_ring_axis = Vector3.UP
	bl_dust.emission_ring_radius = 1.6
	bl_dust.emission_ring_inner_radius = 1.2
	bl_dust.emission_ring_height = 0.05
	bl_dust.direction = Vector3(0, 0.5, 0)
	bl_dust.spread = 80.0
	bl_dust.initial_velocity_min = 3.0
	bl_dust.initial_velocity_max = 6.0
	bl_dust.gravity = Vector3(0, -6.0, 0)
	bl_dust.scale_amount_min = 1.0
	bl_dust.scale_amount_max = 2.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.25, 0.25)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.vertex_color_use_as_albedo = true
	dm.set_meta("painted", true)
	qm.material = dm
	bl_dust.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.88, 0.7, 0.8))
	ramp.set_color(1, Color(0.8, 0.75, 0.65, 0.0))
	bl_dust.color_ramp = ramp
	cur.add_child(bl_dust)
	bl_flash = OmniLight3D.new()
	bl_flash.light_color = Color(1.0, 0.85, 0.5)
	bl_flash.light_energy = 0.0
	bl_flash.omni_range = 9.0
	bl_flash.position = at + Vector3(0, top - 0.8, 0)
	cur.add_child(bl_flash)

## The bell each frame: the swing (winding up, the strike, humming down), its reach while it winds up, the shockwave
## running out, the flash and the dust, the ready ring.
func _bl_update(s: SimState, delta: float) -> void:
	var st := Stage.bell_state(s)
	var ago := Stage.bell_ago(s)
	var amp := 0.0
	match st:
		1: amp = 0.12 + 0.4 * float(ago) / Stage.BELL_WIND
		2: amp = 0.55
		3: amp = 0.5 * (1.0 - float(ago - Stage.BELL_WIND - Stage.BELL_WAVE) / Stage.BELL_HUM)
	var ang := sin(float(maxi(ago, 0)) / 60.0 * TAU * 1.6) * amp if st > 0 else 0.0
	bl_ang = move_toward(bl_ang, ang, delta * 8.0)
	if bl_swing != null: bl_swing.rotation.x = bl_ang
	var u := ago - Stage.BELL_WIND
	var ringing := st == 2 or (st == 3 and u < Stage.BELL_WAVE + 12)
	bl_wave.visible = ringing
	bl_wall.visible = ringing
	if ringing:
		var r := maxf(Stage.bell_radius_at(mini(u, Stage.BELL_WAVE - 1)) / 1000.0, 0.3)
		var fade := 1.0 if u < Stage.BELL_WAVE else 1.0 - float(u - Stage.BELL_WAVE) / 12.0
		bl_wave.scale = Vector3(r, 0.08, r)
		bl_wave_mat.albedo_color.a = 0.85 * fade
		bl_wall.scale = Vector3(r, 0.9, r)
		bl_wall_mat.set_shader_parameter("a", 0.9 * fade)
	if st == 2 and u <= 1 and not bl_dust.emitting: bl_dust.restart()
	bl_flash.light_energy = maxf(0.0, 6.0 * (1.0 - float(u) / 20.0)) if u >= 0 and u < 20 else 0.0
	bl_reach.visible = st == 1
	if st == 1: bl_reach_mat.albedo_color.a = 0.65 + 0.3 * sin(phase_t * 14.0)
	bl_ready.visible = st == 0 and Sim.obj_field(s, Stage.CLOCK_BELL, D.O_TIMER) == 0 and not Boss.active(s)

func _square(half: float) -> void:
	var cobble := _pbr("cobble", "cobble", 3.2, 0.0)
	var slab := _pbr("slab", "slab", 2.4, 0.0)
	_box(Vector3(half * 2 + 70, 0.5, half * 2 + 70), Vector3(0, -0.25, 0), cobble)
	# a sandstone kerb marks the edge of the fighting area
	for side in 4:
		var along := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var pos := Vector3(0, 0.03, sgn * (half + 0.2)) if along else Vector3(sgn * (half + 0.2), 0.03, 0)
		_box(Vector3(half * 2 + 0.8, 0.08, 0.4) if along else Vector3(0.4, 0.08, half * 2 + 0.8), pos, slab)

## The square is the clock's dial: a sandstone chapter ring, brass hour marks and minute ticks.
func _clock_face() -> void:
	var slab := _pbr("slab", "slab", 2.4, 0.0)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var r_out := 8.0
	var r_in := 7.0
	for k in 60:
		var a := k * TAU / 60.0
		var mid := (r_out + r_in) / 2.0
		var seg := _box(Vector3(TAU * mid / 60.0 + 0.02, 0.03, r_out - r_in), Vector3(sin(a) * mid, 0.012, -cos(a) * mid), slab)
		seg.rotation.y = -a
		var tick := _box(Vector3(0.07, 0.035, 0.32), Vector3(sin(a) * (r_out - 0.25), 0.02, -cos(a) * (r_out - 0.25)), brass)
		tick.rotation.y = -a
	for h in 12:
		var a := h * TAU / 12.0
		var big := h % 3 == 0
		var len := 1.3 if big else 0.8
		var mark := _box(Vector3(0.36 if big else 0.2, 0.04, len), Vector3(sin(a) * (r_in - 0.1 - len / 2), 0.02, -cos(a) * (r_in - 0.1 - len / 2)), brass)
		mark.rotation.y = -a
		if big:   # double bars at the quarters
			for off in [-0.32, 0.32]:
				var m2 := _box(Vector3(0.12, 0.04, len * 0.7), Vector3(sin(a) * (r_in - 0.1 - len / 2) + cos(a) * off, 0.02, -cos(a) * (r_in - 0.1 - len / 2) + sin(a) * off), brass)
				m2.rotation.y = -a
	for r in [r_out + 0.05, r_in - 0.05, 1.9]:
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = r - 0.06
		tor.outer_radius = r + 0.06
		tor.rings = 96
		ring.mesh = tor
		ring.material_override = brass
		ring.scale = Vector3(1, 0.2, 1)
		ring.position.y = 0.012
		cur.add_child(ring)

## Townhouses along the two far sides, a railing and bollards on the near sides, and the clock
## tower itself in the far corner.
## Painted house fronts for the square (assets/stage/painted/facade_<n>.png: Higgsfield, art/ASSET_LOG.md), one
## material each; none installed = the old boxes for windows. FRONT_WALL: each painting's wall colour, for the
## sides of its house; FRONT_ORDER: which front each house along a side wears (no two the same side by side).
const FRONT_ASPECT := 1344.0 / 752.0
const FRONT_WALL := [Color(0.95, 0.86, 0.68), Color(0.86, 0.47, 0.46), Color(0.23, 0.66, 0.9)]
const FRONT_ORDER := [0, 1, 2, 1, 0, 2]
func _house_fronts() -> Array:
	var out: Array = []
	for i in FRONT_WALL.size():
		var p := PAINTED + "facade_%d.png" % i
		if not ResourceLoader.exists(p): return []
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(p)
		m.roughness = 0.9
		m.emission_enabled = true          # (a little of its own light, so a front in shadow keeps its colours)
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.18
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.set_meta("painted", true)
		out.append(m)
	front_mats = out
	return out

func _surroundings(half: float) -> void:
	var yaw := Sim.input_yaw * TAU / 4096.0
	var away := Vector3(sin(yaw), 0, -cos(yaw))    # screen-up direction on the ground
	var iron := _plain("iron", Color(0.16, 0.15, 0.15), 0.85, 0.45)
	var roof := _plain("roof", Color(0.24, 0.17, 0.15), 0.1, 0.75)
	var trim := _plain("plaster_trim", Color(0.92, 0.88, 0.8), 0.0, 0.8)
	var window := _plain("window", Color(0.55, 0.45, 0.3), 0.0, 0.3, Color(1.0, 0.66, 0.32), 0.7)
	var dark_win := _plain("window_dark", Color(0.12, 0.13, 0.16), 0.3, 0.15)
	var plasters := [Color(0.86, 0.72, 0.55), Color(0.72, 0.5, 0.42), Color(0.8, 0.78, 0.66), Color(0.62, 0.66, 0.6), Color(0.9, 0.82, 0.62)]
	var fronts := _house_fronts()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4517
	for side in 4:
		var n: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var far := n.dot(away) > 0.1
		var along_x := absf(n.z) > 0.5
		var tangent := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		if far:
			var u := -half - 6.0
			var k := 0
			while u < half + 6.0:
				var w := rng.randf_range(4.2, 6.2)
				var h := rng.randf_range(9.0, 14.0)
				var depth := 6.0
				var fi := -1   # which painted front this house wears (-1: the old boxes for windows)
				if not fronts.is_empty():
					fi = FRONT_ORDER[k % FRONT_ORDER.size()] % fronts.size()
					w += 1.0
					h = w * FRONT_ASPECT   # (as tall as its painting is)
				var c := n * (half + 3.0 + depth / 2) + tangent * (u + w / 2)
				var wall := _plain("plaster%d" % (k % plasters.size()), plasters[k % plasters.size()], 0.0, 0.9)
				if fi >= 0: wall = _plain("house_wall%d" % fi, FRONT_WALL[fi], 0.0, 0.9)
				var house := _box(Vector3(w, h, depth) if along_x else Vector3(depth, h, w), c + Vector3(0, h / 2, 0), wall)
				house.rotation = Vector3.ZERO
				# pitched roof
				var pr := MeshInstance3D.new()
				var pm := PrismMesh.new()
				pm.size = Vector3(w + 0.3, 2.4, depth + 0.4) if along_x else Vector3(depth + 0.4, 2.4, w + 0.3)
				pr.mesh = pm
				pr.material_override = roof
				pr.position = c + Vector3(0, h + 1.2, 0)
				if not along_x: pr.rotation.y = PI / 2; pm.size = Vector3(w + 0.3, 2.4, depth + 0.4)
				cur.add_child(pr)
				# cornice and windows on the face toward the square
				var face := c - n * (depth / 2 + 0.02)
				if fi >= 0:
					# the painted front, one picture over the whole face toward the square
					var front := MeshInstance3D.new()
					var qm := QuadMesh.new()
					qm.size = Vector2(w, h)
					front.mesh = qm
					front.material_override = fronts[fi]
					front.position = face + Vector3(0, h / 2, 0)
					front.rotation.y = atan2(-n.x, -n.z)
					cur.add_child(front)
					u += w
					k += 1
					continue
				_box(Vector3(w, 0.25, 0.25) if along_x else Vector3(0.25, 0.25, w), face + Vector3(0, h - 0.4, 0), trim)
				var floors := int((h - 2.0) / 3.0)
				var cols := maxi(2, int(w / 1.6))
				for fl in floors:
					for q in cols:
						var wu := -w / 2 + (q + 0.5) * w / cols
						var wy := 3.2 + fl * 3.0
						var lit := rng.randf() < 0.35
						_box(Vector3(0.8, 1.3, 0.08) if along_x else Vector3(0.08, 1.3, 0.8), face + tangent * wu + Vector3(0, wy, 0), window if lit else dark_win)
						_box(Vector3(1.0, 0.1, 0.15) if along_x else Vector3(0.15, 0.1, 1.0), face + tangent * wu + Vector3(0, wy - 0.72, 0), trim)
				# shop front on the ground floor
				_box(Vector3(w * 0.7, 2.2, 0.1) if along_x else Vector3(0.1, 2.2, w * 0.7), face + Vector3(0, 1.3, 0), window if k % 2 == 0 else dark_win)
				u += w
				k += 1
		else:
			var pos := n * (half + 0.9)
			_box(Vector3(half * 2 + 2, 0.08, 0.08) if along_x else Vector3(0.08, 0.08, half * 2 + 2), pos + Vector3(0, 0.95, 0), iron)
			_box(Vector3(half * 2 + 2, 0.06, 0.06) if along_x else Vector3(0.06, 0.06, half * 2 + 2), pos + Vector3(0, 0.5, 0), iron)
			for q in 14:
				var uu := lerpf(-half - 0.8, half + 0.8, q / 13.0)
				_cyl(0.07, 0.09, 1.05, pos + tangent * uu + Vector3(0, 0.52, 0), iron, Vector3.ZERO, 10)
				_cyl(0.11, 0.0, 0.16, pos + tangent * uu + Vector3(0, 1.12, 0), iron, Vector3.ZERO, 10)
	# the clock tower stands in the far corner, its dial turned toward the square
	var corner := (Vector3(1, 0, 0) if Vector3(1, 0, 0).dot(away) > 0 else Vector3(-1, 0, 0)) * (half + 3.4) + (Vector3(0, 0, 1) if Vector3(0, 0, 1).dot(away) > 0 else Vector3(0, 0, -1)) * (half + 3.4)
	_tower(corner)

func _tower(pos: Vector3) -> void:
	var slab := _pbr("slab", "slab", 2.4, 0.0)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var roof := _plain("tower_roof", Color(0.22, 0.32, 0.3), 0.6, 0.45)   # weathered copper
	var dial := _plain("dial", Color(0.95, 0.92, 0.82), 0.0, 0.5, Color(1.0, 0.92, 0.7), 0.35)
	var hand_mat := _plain("tower_hand", Color(0.08, 0.08, 0.1), 0.7, 0.4)
	var t := Node3D.new()
	t.position = pos
	cur.add_child(t)
	t.look_at_from_position(pos, Vector3(0, 0, 0), Vector3.UP)   # local -Z points at the square
	var prev := cur
	cur = t
	var w := 5.0
	_box(Vector3(w + 0.6, 1.2, w + 0.6), Vector3(0, 0.6, 0), slab)
	_box(Vector3(w, 17.0, w), Vector3(0, 9.0, 0), slab)
	for y in [5.5, 11.0, 17.3]:
		_box(Vector3(w + 0.3, 0.35, w + 0.3), Vector3(0, y, 0), slab)
	# belfry: four corner piers, an open chamber, and the bell
	for cx in [-1, 1]:
		for cz in [-1, 1]:
			_box(Vector3(0.8, 4.0, 0.8), Vector3(cx * (w / 2 - 0.4), 19.5, cz * (w / 2 - 0.4)), slab)
	_box(Vector3(w + 0.3, 0.5, w + 0.3), Vector3(0, 21.7, 0), slab)
	var spire := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05; cm.bottom_radius = w * 0.72; cm.height = 6.0; cm.radial_segments = 4
	spire.mesh = cm
	spire.material_override = roof
	spire.position = Vector3(0, 24.9, 0)
	spire.rotation.y = PI / 4
	t.add_child(spire)
	_cyl(0.06, 0.06, 1.6, Vector3(0, 28.6, 0), brass, Vector3.ZERO, 8)
	bell = Node3D.new()
	bell.position = Vector3(0, 21.0, 0)
	t.add_child(bell)
	_cyl(0.55, 1.15, 1.6, Vector3(0, -0.9, 0), brass, Vector3.ZERO, 24, bell)
	_cyl(1.2, 1.2, 0.15, Vector3(0, -1.7, 0), brass, Vector3.ZERO, 24, bell)
	bell_light = OmniLight3D.new()
	bell_light.light_color = Color(1.0, 0.8, 0.45)
	bell_light.light_energy = 0.0
	bell_light.omni_range = 9.0
	bell_light.position = Vector3(0, 19.0, 0)
	t.add_child(bell_light)
	# the dial, facing the square (local -Z)
	var dial_c := Vector3(0, 13.6, -w / 2 - 0.06)
	_cyl(2.0, 2.0, 0.1, dial_c, dial, Vector3(PI / 2, 0, 0), 48)
	var bezel := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.95; tor.outer_radius = 2.25; tor.rings = 64
	bezel.mesh = tor
	bezel.material_override = brass
	bezel.position = dial_c
	bezel.rotation.x = PI / 2
	t.add_child(bezel)
	for h in 12:
		var a := h * TAU / 12.0
		var mk := _box(Vector3(0.12, 0.42 if h % 3 == 0 else 0.28, 0.05), dial_c + Vector3(sin(a) * 1.65, cos(a) * 1.65, -0.07), hand_mat)
		mk.rotation.z = -a
	tower_hour = Node3D.new()
	tower_hour.position = dial_c + Vector3(0, 0, -0.1)
	t.add_child(tower_hour)
	_box(Vector3(0.16, 1.1, 0.05), Vector3(0, 0.5, 0), hand_mat).reparent(tower_hour, false)
	tower_minute = Node3D.new()
	tower_minute.position = dial_c + Vector3(0, 0, -0.14)
	t.add_child(tower_minute)
	_box(Vector3(0.1, 1.65, 0.05), Vector3(0, 0.78, 0), hand_mat).reparent(tower_minute, false)
	face_light = OmniLight3D.new()
	face_light.light_color = Color(1.0, 0.85, 0.6)
	face_light.light_energy = 1.2
	face_light.omni_range = 5.0
	face_light.position = dial_c + Vector3(0, 0, -1.5)
	t.add_child(face_light)
	cur = prev

## The plinth in the middle (sandstone with a brass collar the great hand turns on) and the stone
## planters; the balconies are the Skyhook's walkways.
func _clock_platforms(plats: Array) -> void:
	var rest := []
	var slab := _pbr("slab", "slab", 2.4, 0.0)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var leaf := _plain("leaves", Color(0.2, 0.36, 0.14), 0.0, 0.85)
	var flower := _plain("flowers", Color(0.85, 0.22, 0.25), 0.0, 0.7)
	for p in plats:
		if p[5] != 1 or Stage.is_lift(p):
			rest.append(p)
			continue
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		_box(Vector3(w, top, d), c + Vector3(0, top / 2, 0), slab)
		_box(Vector3(w + 0.12, 0.16, d + 0.12), c + Vector3(0, top - 0.08, 0), slab)   # coping stones
		if absf(c.x) < 0.1 and absf(c.z) < 0.1:
			# the plinth: brass banding, the arbor boss on top and the collar the hand hangs from
			for y in [0.35, top - 0.3]:
				_box(Vector3(w + 0.06, 0.1, d + 0.06), c + Vector3(0, y, 0), brass)
			_cyl(0.5, 0.55, 0.08, c + Vector3(0, top + 0.04, 0), brass, Vector3.ZERO, 32)
			var collar := MeshInstance3D.new()
			var tor := TorusMesh.new()
			tor.inner_radius = HAND_ROOT - 0.12; tor.outer_radius = HAND_ROOT + 0.06; tor.rings = 64
			collar.mesh = tor
			collar.material_override = brass
			collar.scale = Vector3(1, 1.4, 1)
			collar.position = c + Vector3(0, 0.18, 0)
			cur.add_child(collar)
		else:
			# a planter: soil, a low hedge round the rim and a bed of flowers (all flat enough to stand on)
			_box(Vector3(w - 0.3, 0.04, d - 0.3), c + Vector3(0, top + 0.01, 0), _plain("soil", Color(0.2, 0.14, 0.1), 0.0, 1.0))
			var rng := RandomNumberGenerator.new()
			rng.seed = int(absf(c.x) * 100 + absf(c.z) * 7)
			for k in 26:
				var px := rng.randf_range(x0 + 0.3, x1 - 0.3)
				var pz := rng.randf_range(z0 + 0.3, z1 - 0.3)
				var bush := MeshInstance3D.new()
				var sm := SphereMesh.new()
				var r := rng.randf_range(0.12, 0.22)
				sm.radius = r; sm.height = r * 1.2; sm.radial_segments = 8; sm.rings = 4
				bush.mesh = sm
				bush.material_override = flower if k % 3 == 0 else leaf
				bush.position = Vector3(px, top + 0.06, pz)
				cur.add_child(bush)
	_platforms(rest)

## The four hour stones (the risers of Stage.LAYOUTS[PH_MIDNIGHT]): sandstone blocks banded in brass, a Roman numeral
## cut in the top. Each hangs under a node at its top, so update_phase only moves that node: flush with the cobbles
## by day (the numeral shows as a paving slab), up to Stage.HOUR_STONE_H at midnight.
func _hour_stones() -> void:
	var slab := _pbr("slab", "slab", 2.4, 0.0)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var yaw := Sim.input_yaw * TAU / 4096.0
	var numerals := ["XII", "III", "VI", "IX"]
	var prev := cur
	for p in Stage.LAYOUTS[Stage.PH_MIDNIGHT]["plats"]:
		if not Stage.is_riser(p): continue
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var h: float = p[4] / 1000.0
		var w := x1 - x0
		var d := z1 - z0
		var top := Node3D.new()
		top.position = Vector3((x0 + x1) / 2, 0.03, (z0 + z1) / 2)
		prev.add_child(top)
		cur = top
		_box(Vector3(w, h, d), Vector3(0, -h / 2, 0), slab)
		_box(Vector3(w + 0.1, 0.14, d + 0.1), Vector3(0, -0.07, 0), slab)   # coping
		for y in [-0.34, -h + 0.22]: _box(Vector3(w + 0.05, 0.09, d + 0.05), Vector3(0, y, 0), brass)
		var lb := Label3D.new()
		lb.text = numerals[hour_stones.size() % numerals.size()]
		lb.font = UiTheme.font()
		lb.font_size = 150
		lb.pixel_size = 0.0052
		lb.modulate = Color(1.0, 0.78, 0.32)
		lb.outline_size = 26
		lb.outline_modulate = Color(0.27, 0.17, 0.06)
		lb.rotation = Vector3(-PI / 2, -yaw, 0)   # lying on the stone, its top toward the far side of the screen
		lb.position = Vector3(0, 0.012, 0)
		top.add_child(lb)
		hour_stones.append([p, top])
	cur = prev

## Night over the square, k = 0 (day) .. 1 (midnight): a cool, dimmer sun and sky, the lamps, the clock dial and
## the house windows brighter. Kept light enough to read the fight by. Called with k in steps of a tenth (every
## change re-bakes the light the sky gives).
func _set_night(k: float) -> void:
	if is_equal_approx(k, _night): return
	if _day.is_empty():
		var suns: Array = []
		for c in get_children():
			if c is WorldEnvironment: _day["env"] = (c as WorldEnvironment).environment
			elif c is DirectionalLight3D: suns.append(c)
		_day["suns"] = suns
		_day["sun_e"] = suns.map(func(l): return (l as DirectionalLight3D).light_energy)
		_day["sun_c"] = suns.map(func(l): return (l as DirectionalLight3D).light_color)
		var e: Environment = _day.get("env")
		_day["amb"] = e.ambient_light_energy if e != null else 0.5
		_day["fog"] = e.fog_light_color if e != null else Color.WHITE
		_day["exposure"] = e.tonemap_exposure if e != null else 1.0
		_day["face"] = face_light.light_energy if face_light != null else 1.2
		_day["fronts"] = front_mats.map(func(m): return (m as StandardMaterial3D).emission_energy_multiplier)
		var lamps: Array = []
		for g in pole_groups:
			for c in (g["node"] as Node).get_children():
				if c is OmniLight3D: lamps.append(c)
		_day["lamps"] = lamps
		_day["lamp_e"] = lamps.map(func(l): return (l as OmniLight3D).light_energy)
	_night = k
	var suns2: Array = _day["suns"]
	for i in suns2.size():
		var l: DirectionalLight3D = suns2[i]
		l.light_energy = float(_day["sun_e"][i]) * lerpf(1.0, 0.42 if i == 0 else 0.7, k)
		l.light_color = (_day["sun_c"][i] as Color).lerp(Color(0.45, 0.6, 1.0), k * (0.92 if i == 0 else 0.7))
	var env: Environment = _day.get("env")
	if env != null:
		env.ambient_light_energy = float(_day["amb"]) * lerpf(1.0, 1.1, k)   # (the sky it comes from is dimmer: keep the shadows open)
		env.tonemap_exposure = float(_day["exposure"]) * lerpf(1.0, 0.86, k)
		env.fog_light_color = (_day["fog"] as Color).lerp(Color(0.35, 0.45, 0.75), k)
		if env.sky != null:
			var sm := env.sky.sky_material
			if sm is ShaderMaterial: (sm as ShaderMaterial).set_shader_parameter("energy", lerpf(1.0, 0.3, k))
			elif sm is PanoramaSkyMaterial: (sm as PanoramaSkyMaterial).energy_multiplier = lerpf(1.15, 0.5, k)
	if face_light != null: face_light.light_energy = float(_day["face"]) * lerpf(1.0, 3.0, k)
	for i in front_mats.size():
		(front_mats[i] as StandardMaterial3D).emission_energy_multiplier = float(_day["fronts"][i]) * lerpf(1.0, 1.5, k)
		(front_mats[i] as StandardMaterial3D).albedo_color = Color.WHITE.lerp(Color(0.5, 0.58, 0.9), k)   # (dusk-blue walls, the painted windows still glowing)
	var lamps2: Array = _day["lamps"]
	for i in lamps2.size():
		if is_instance_valid(lamps2[i]):   # the lamp posts throw warm pools on the cobbles
			(lamps2[i] as OmniLight3D).light_energy = float(_day["lamp_e"][i]) * lerpf(1.0, 3.6, k)
			(lamps2[i] as OmniLight3D).omni_range = lerpf(10.0, 15.0, k)

## The great minute hand: blued iron with brass edging and a spade tip, hinged at the collar.
func _hand() -> void:
	var iron := _plain("hand_iron", Color(0.1, 0.12, 0.17), 0.85, 0.35)
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	hand_pivot = Node3D.new()
	cur.add_child(hand_pivot)
	hand_arm = Node3D.new()
	hand_arm.position = Vector3(0, 0.2, -HAND_ROOT)
	hand_pivot.add_child(hand_arm)
	var length := Stage.HAND_R1 / 1000.0 - HAND_ROOT - 0.3
	var bar_len := length - 1.3
	var wide := Stage.HAND_W / 1000.0 * 2.2
	var prev := cur
	cur = hand_arm
	_box(Vector3(wide, 0.26, bar_len), Vector3(0, 0.0, -bar_len / 2), brass)
	_box(Vector3(wide * 0.35, 0.3, bar_len - 0.4), Vector3(0, 0.02, -bar_len / 2), iron)   # blued spine
	# spade tip
	var tip := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(wide * 2.4, 1.5, 0.26)
	tip.mesh = pm
	tip.material_override = brass
	tip.position = Vector3(0, 0, -bar_len - 0.7)
	tip.rotation = Vector3(-PI / 2, 0, 0)
	hand_arm.add_child(tip)
	# filigree ring near the root, and the hinge
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.42; tor.outer_radius = 0.56; tor.rings = 32
	ring.mesh = tor
	ring.material_override = brass
	ring.position = Vector3(0, 0, -1.3)
	hand_arm.add_child(ring)
	_cyl(0.18, 0.18, wide + 0.3, Vector3(0, 0, 0), brass, Vector3(0, 0, PI / 2), 16, hand_arm)
	cur = prev
	# grit and sparks thrown up where the tip scrapes the cobbles
	tip_dust = CPUParticles3D.new()
	tip_dust.position = Vector3(0, 0.0, -bar_len - 0.9)
	tip_dust.emitting = false
	tip_dust.amount = 60
	tip_dust.lifetime = 0.6
	tip_dust.direction = Vector3(0, 1, 0.6)
	tip_dust.spread = 40.0
	tip_dust.initial_velocity_min = 2.0
	tip_dust.initial_velocity_max = 4.5
	tip_dust.gravity = Vector3(0, -9.0, 0)
	tip_dust.scale_amount_min = 0.5
	tip_dust.scale_amount_max = 1.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	sm.albedo_color = Color(1.0, 0.75, 0.35)
	qm.material = sm
	tip_dust.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.6, 1.1, 0.5))
	ramp.set_color(1, Color(0.5, 0.45, 0.4))
	tip_dust.color_ramp = ramp
	hand_arm.add_child(tip_dust)

func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	for lv in lifts: lv.update(s)
	var midnight := s.stage_phase == Stage.PH_MIDNIGHT
	var ht := Stage.hand_times(s)   # [cycle, bells from, sweep from]: quicker at midnight
	var cycle: int = ht[0]
	var warn_at: int = ht[1]
	var sweep_at: int = ht[2]
	var t: int = s.stage_timer % cycle
	var st := Stage.hand_state(s)
	var tilt := RAISED
	var yaw := 0.0
	if st == 2:
		tilt = 0.0
		yaw = FighterView.face_to_yaw(Stage.hand_angle(s))
	elif st == 1:
		var k := float(t - warn_at) / (sweep_at - warn_at)
		tilt = RAISED * (1.0 - smoothstep(0.15, 1.0, k))
	elif t < 90 and (s.stage_timer >= cycle or midnight) and s.hazards == 1:
		tilt = RAISED * smoothstep(0.0, 1.0, t / 90.0)   # lifts back up after a sweep (midnight begins as one ends)
	# the hour stones: flush by day, risen at midnight
	for hs in hour_stones:
		(hs[1] as Node3D).position.y = 0.03 + (Stage.top_of(s, hs[0]) / 1000.0 if midnight else 0.0)
	# night falls over the five seconds before midnight
	var nk := 1.0 if midnight else 0.0
	if s.stage_phase == Stage.PH_CLOCK and s.hazards == 1 and s.stage_timer >= Stage.MIDNIGHT_WARN_AT:
		nk = clampf(float(s.stage_timer - Stage.MIDNIGHT_WARN_AT) / (Stage.CLOCK_TIME - Stage.MIDNIGHT_WARN_AT), 0.0, 1.0)
	_set_night(snappedf(nk, 0.1))
	hand_arm.rotation.x = tilt
	hand_pivot.rotation.y = yaw
	hand_pivot.visible = not Boss.active(s)   # the boss stands on the plinth
	tip_dust.emitting = st == 2
	# the tower clock: its minute hand comes round to twelve as the great hand starts its sweep
	var frac := float((t - sweep_at + cycle) % cycle) / cycle
	tower_minute.rotation.z = -frac * TAU
	tower_hour.rotation.z = -(frac / 12.0 + 4.0 / 12.0) * TAU
	# the bell swings while it tolls
	var ring := 0.0
	if st == 1:
		ring = sin(float(t - warn_at) / 60.0 * TAU) * 0.35
	elif Stage.shift_warning(s) > 0:   # tolling twelve
		ring = sin(float(s.stage_timer - Stage.MIDNIGHT_WARN_AT) / 60.0 * TAU) * 0.4
	bell.rotation.x = ring
	bell_light.light_energy = absf(ring) * 6.0
	if bl_toys: _bl_update(s, delta)

func shake(s: SimState) -> float:
	var bu := Stage.bell_ago(s) - Stage.BELL_WIND
	if bl_toys and bu >= 0 and bu < 16: return 0.1 * (1.0 - bu / 16.0)   # (the bell rings: the square shudders)
	if s.hazards == 0: return 0.0
	if s.stage_phase == Stage.PH_MIDNIGHT and s.stage_timer < Stage.RISE_TICKS: return 0.09   # the hour stones grinding up
	var ht := Stage.hand_times(s)
	var t: int = s.stage_timer % ht[0]
	if t >= ht[1] and t < ht[2]:
		var since := (t - ht[1]) % 60     # a jolt with each toll
		return 0.06 * maxf(0.0, 1.0 - since / 20.0)
	if t >= ht[2]: return 0.02
	return 0.0
