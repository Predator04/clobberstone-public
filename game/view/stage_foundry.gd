## Gearworks Foundry: an indoor ironworks. Everything that collides comes from the sim layout
## (Stage.LAYOUTS[PH_FOUNDRY]); this file only dresses it and animates the hazards:
##   - steam vents (grates that glow when they're about to blow, then a column of steam);
##   - the molten flood that pours across the floor once a minute;
##   - the furnace bursting (Stage.PH_MELT): the floor seams glow and the room shakes for 5 s, then four
##     gear towers rise out of the vent grates, the freight lift locks at the top, and the melt floods
##     the floor for good;
##   - (2026-11-28) the molten ladle over its channel south of the dais (_ladle), and steam-pipe models on the poles.
## Reuses the Skyhook helpers (materials, poles, catwalks, the lift, hatches, pole fading).
class_name StageFoundry
extends StageSkyhook

var vent_nodes: Array = []      # [{ring_mat, steam: CPUParticles3D, light}]
var flood: MeshInstance3D
var flood_mat: ShaderMaterial
var spinners: Array = []        # [Node3D, speed] decorative gears turning on the walls
var furnace_light: OmniLight3D
var risers: Array = []          # [plat (PH_MELT), body MeshInstance3D, cap Node3D, gear Node3D] gear towers
var lift_foundry: Array = []    # the freight lift's PH_FOUNDRY entry ...
var lift_melt: Array = []       # ... and its PH_MELT entry (locked at the top)
# The molten ladle (2026-11-28; Stage.ladle_state): ld_* (no other class uses these names).
var ld_root: Node3D             # the ladle (model) hanging over the channel's +X end, turned so its spout faces -X
var ld_pivot: Node3D            # its bowl, tipping round the trunnions (the chains stay)
var ld_lip_local := Vector3.ZERO   # the spout's lip in ld_pivot's space
var ld_tilt := 0.0              # radians
var ld_stream: MeshInstance3D   # the pour, from the lip down to the channel
var ld_river: MeshInstance3D    # the molten stream running along the channel
var ld_river_mat: ShaderMaterial
var ld_warn: MeshInstance3D     # the channel marked (the warning)
var ld_warn_mat: ShaderMaterial
var ld_drips: CPUParticles3D
var ld_splash: CPUParticles3D
var ld_light: OmniLight3D
var ld_handle: Node3D           # the lever's handle (pulled down while busy)
var ld_ring: MeshInstance3D     # round the lever while it's ready
var ld_lamp: StandardMaterial3D
var ld_lamp_light: OmniLight3D
var ld_glow: OmniLight3D        # the molten iron's glow over the bowl

func build() -> void:
	var lay: Dictionary = Stage.LAYOUTS[Stage.PH_FOUNDRY]
	_foundry_environment()
	dock = Node3D.new(); add_child(dock); cur = dock
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck)
	fall.visible = false
	deck.visible = false
	_floor(lay["half"] / 1000.0)
	_walls(lay["half"] / 1000.0)
	_poles(lay["poles"], "foundry_pipe", PIPE_H, PIPE_R)   # (2026-11-28: steam pipes on the poles)
	_foundry_platforms(lay["plats"])
	_hatches(lay.get("hatches", []))
	_vents(lay.get("vents", []))
	_flood(lay["half"] / 1000.0)
	_gear_towers()
	_ladle(lay["half"] / 1000.0, lay["objs"][Stage.FOUNDRY_LADLE])
	cur = self

const PIPE_H := 6.0             # the pipe model on the poles (its own proportions: an 8.2 m post stretched it)
const PIPE_R := 0.46

# ------------------------------------------------------------------- the molten ladle (2026-11-28)
## The ladle (PropModels "foundry_ladle") hangs from a trolley on an I-beam out from the far +X wall, over the +X end of
## its channel (Stage.LADLE_STRIP: an iron gutter across the floor north of the dais, hazard-striped along its sides);
## its bowl is cut off the model at load so it tips round its trunnions while the chains stay. The chain lever beside
## it: a post with a red handle, a chain up to the bowl; a green ring round it and a lamp (green ready, amber busy, red
## cooling or held while the flood is coming). Pulled: the bowl tilts and drips glowing iron and the channel lights up
## in red stripes (running the way the iron will run), then it pours: a glowing stream down into the channel and the
## molten iron running along it (sparks where it lands, an orange glow), then it cools and the bowl swings back.
const LD_H := 2.4               # the ladle model's height (m), chains and hook included
const LD_BOTTOM := 2.5          # its bowl's bottom over the floor (it never hangs in anyone's way)
const LD_X := 3.35              # where it hangs: tipped, its lip comes down over the channel's +X end
const LD_BEAM_Y := 5.35
const LD_TILT_WARN := 0.55      # radians it tips while warning ...
const LD_TILT_POUR := 1.25      # ... and pouring
func _ladle(half: float, e: Dictionary) -> void:
	var iron := _plain("iron", Color(0.18, 0.17, 0.16), 0.9, 0.45)
	var trim := _pbr("brass", "brass", 1.2, 0.85)
	var dark := _plain("seam", Color(0.08, 0.07, 0.06), 0.6, 0.6)
	var stripe := _plain("hazard", Color(0.95, 0.7, 0.1), 0.0, 0.6)
	var x0: float = Stage.LADLE_STRIP[0] / 1000.0
	var x1: float = Stage.LADLE_STRIP[1] / 1000.0
	var zc: float = -(Stage.LADLE_STRIP[2] + Stage.LADLE_STRIP[3]) / 2000.0
	var zw: float = (Stage.LADLE_STRIP[3] - Stage.LADLE_STRIP[2]) / 1000.0
	var ln := x1 - x0
	# the channel: an iron gutter flush with the floor, hazard stripes down both sides
	_box(Vector3(ln, 0.012, zw), Vector3((x0 + x1) / 2, 0.006, zc), dark)
	for sd in [-1.0, 1.0]:
		var ez: float = zc + sd * (zw / 2 - 0.06)
		_box(Vector3(ln + 0.12, 0.028, 0.12), Vector3((x0 + x1) / 2, 0.014, ez), iron)
		var nk := int(ln / 0.5)
		for k in nk:
			if k % 2 == 0: _box(Vector3(ln / nk - 0.02, 0.03, 0.07), Vector3(x0 + (k + 0.5) * ln / nk, 0.016, ez - sd * 0.12), stripe)
	for ex in [x0, x1]: _box(Vector3(0.12, 0.028, zw), Vector3(ex, 0.014, zc), iron)
	# the warning stripes over it, and the molten iron that runs along it
	ld_warn_mat = _stripe_mat()
	ld_warn_mat.set_shader_parameter("reps", 8.0)
	ld_warn = _flat_rect(Vector3((x0 + x1) / 2, 0.035, zc), ln, zw, ld_warn_mat)
	ld_warn.visible = false
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float heat = 1.0;
uniform float alpha = 1.0;
varying vec2 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec2 p = wp * 1.7 + vec2(TIME * 2.2, 0.0);
	float v = n(p) * 0.6 + n(p * 2.3 + vec2(TIME * 1.1, 0.0)) * 0.4;
	float crust = clamp(smoothstep(0.62, 0.8, v) * 0.6 + (1.0 - heat) * 0.9, 0.0, 1.0);
	vec3 hot = mix(vec3(1.0, 0.56, 0.1), vec3(0.95, 0.2, 0.03), v);
	ALBEDO = mix(hot * (0.78 + 0.22 * heat), vec3(0.16, 0.05, 0.02), crust);
	float edge = smoothstep(0.0, 0.14, UV.y) * smoothstep(1.0, 0.86, UV.y);
	ALPHA = alpha * mix(0.55, 1.0, edge);
}"""
	ld_river_mat = ShaderMaterial.new()
	ld_river_mat.shader = sh
	ld_river_mat.set_meta("painted", true)
	ld_river = _flat_rect(Vector3(x1, 0.045, zc), 1.0, zw - 0.1, ld_river_mat)
	ld_river.visible = false
	# the I-beam out from the far +X wall, the trolley over the channel's end
	var wall_x := half + 0.6
	var bx := LD_X - 0.9
	_box(Vector3(wall_x - bx, 0.36, 0.22), Vector3((wall_x + bx) / 2, LD_BEAM_Y, zc), iron)
	for yy in [LD_BEAM_Y - 0.17, LD_BEAM_Y + 0.17]: _box(Vector3(wall_x - bx, 0.04, 0.4), Vector3((wall_x + bx) / 2, yy, zc), iron)
	_box(Vector3(0.5, 0.36, 0.5), Vector3(wall_x - 0.3, LD_BEAM_Y, zc), trim)   # its bracket on the wall
	_box(Vector3(0.6, 0.3, 0.5), Vector3(LD_X, LD_BEAM_Y - 0.33, zc), trim)      # the trolley
	_cyl(0.05, 0.05, LD_BEAM_Y - 0.45 - (LD_BOTTOM + LD_H) + 0.1, Vector3(LD_X, (LD_BEAM_Y - 0.45 + LD_BOTTOM + LD_H) / 2, zc), iron, Vector3.ZERO, 8)
	# the ladle
	ld_root = Node3D.new()
	ld_root.position = Vector3(LD_X, LD_BOTTOM, zc)
	ld_root.rotation.y = PI   # (its spout, +X on the model, toward -X: along the channel)
	cur.add_child(ld_root)
	ld_pivot = Node3D.new()
	var piv := Vector3(0, LD_H * 0.5, 0)
	ld_pivot.position = piv
	ld_root.add_child(ld_pivot)
	var w := 0.6
	var rim := LD_H * 0.54
	if PropModels.has("foundry_ladle"):
		var m := PropModels.fit("foundry_ladle", Vector3(0, LD_H, 0))
		ld_root.add_child(m)
		var cut := _split_model(m, func(f: Vector3) -> bool: return f.y < 0.6)
		if not cut.is_empty():
			var bowl: MeshInstance3D = cut[0]
			bowl.transform = Transform3D(Basis.IDENTITY, -piv) * bowl.transform
			ld_pivot.add_child(bowl)
			var lo: Vector3 = cut[1]
			var hi: Vector3 = cut[2]
			w = hi.x - lo.x
			rim = hi.y
		else:
			m.reparent(ld_pivot, false)
			m.position = -piv
	else:
		var bowl_mat := _plain("ld_bowl", Color(0.35, 0.22, 0.16), 0.5, 0.6)
		_cyl(0.65, 0.5, 1.2, Vector3(0, 0.6, 0) - piv, bowl_mat, Vector3.ZERO, 20, ld_pivot)
		w = 1.3
		rim = 1.2
	ld_lip_local = Vector3(w * 0.5, rim, 0) - piv
	var melt := _plain("ld_melt", Color(1.0, 0.5, 0.1), 0.0, 1.0, Color(1.0, 0.45, 0.08), 3.0)
	# the stream (a glowing column, stretched from the lip down to the channel each frame)
	ld_stream = MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.09; sm.bottom_radius = 0.16; sm.height = 1.0; sm.radial_segments = 10
	ld_stream.mesh = sm
	ld_stream.material_override = melt
	ld_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ld_stream.visible = false
	cur.add_child(ld_stream)
	ld_drips = _ld_particles(Color(1.0, 0.55, 0.12), 24, 0.9, 0.0, 1.0)
	ld_splash = _ld_particles(Color(1.0, 0.7, 0.2), 70, 0.5, 2.5, 4.5)
	ld_light = OmniLight3D.new()
	ld_light.light_color = Color(1.0, 0.5, 0.15)
	ld_light.light_energy = 0.0
	ld_light.omni_range = 7.0
	cur.add_child(ld_light)
	ld_glow = OmniLight3D.new()
	ld_glow.light_color = Color(1.0, 0.55, 0.2)
	ld_glow.light_energy = 0.6
	ld_glow.omni_range = 3.5
	ld_glow.position = ld_root.position + Vector3(0, rim + 0.4, 0)
	cur.add_child(ld_glow)
	# the chain lever: an iron post, a red handle on a pivot, a chain from it up to the bowl's trunnion
	var pos: Array = e["pos"]
	var lv := FighterView.sim_to_world(pos[0], 0, pos[2])
	_box(Vector3(0.5, 0.12, 0.5), lv + Vector3(0, 0.06, 0), iron)
	_cyl(0.07, 0.09, 1.3, lv + Vector3(0, 0.65, 0), iron, Vector3.ZERO, 10)
	ld_handle = Node3D.new()
	ld_handle.position = lv + Vector3(0, 1.25, 0)
	cur.add_child(ld_handle)
	var red := _plain("ld_red", Color(0.85, 0.12, 0.08), 0.2, 0.5)
	_cyl(0.035, 0.035, 0.7, Vector3(0, 0.0, 0.3), iron, Vector3(PI / 2, 0, 0), 8, ld_handle)
	_cyl(0.06, 0.06, 0.22, Vector3(0, 0.0, 0.66), red, Vector3(0, 0, PI / 2), 10, ld_handle)
	_cyl(0.08, 0.08, 0.16, Vector3.ZERO, trim, Vector3(0, 0, PI / 2), 12, ld_handle)
	var tr := ld_root.position + Vector3(0, LD_H * 0.5, 0) + (lv - ld_root.position).normalized() * 0.2
	_dk_seg(cur, lv + Vector3(0, 1.3, 0), Vector3(tr.x, LD_BOTTOM + LD_H * 0.5, tr.z), 0.025, iron)
	ld_ring = _dk_ring(float(int(e.get("r", 500))) / 1000.0 + 0.5, 0.12, _dk_glow(Color(0.35, 1.0, 0.45), 2.0, 0.7))
	ld_ring.position = lv + Vector3(0, 0.03, 0)
	ld_lamp = _dk_glow(Color(0.3, 1.0, 0.4), 2.5, 1.0)
	var lamp := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.11; lm.height = 0.22
	lamp.mesh = lm
	lamp.material_override = ld_lamp
	lamp.position = lv + Vector3(0, 1.42, 0)
	cur.add_child(lamp)
	ld_lamp_light = OmniLight3D.new()
	ld_lamp_light.light_color = Color(0.3, 1.0, 0.4)
	ld_lamp_light.light_energy = 0.6
	ld_lamp_light.omni_range = 2.5
	ld_lamp_light.position = lamp.position + Vector3(0, 0.25, 0)
	cur.add_child(ld_lamp_light)

## Glowing bits of molten iron (drips from the lip, sparks where the stream lands).
func _ld_particles(c: Color, n: int, life: float, v0: float, v1: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = n
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 70.0 if v1 > 1.5 else 10.0
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	mm.set_meta("painted", true)
	qm.material = mm
	p.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(c.r * 1.6, c.g * 1.4, c.b, 1.0))
	ramp.set_color(1, Color(0.4, 0.1, 0.05, 0.0))
	p.color_ramp = ramp
	cur.add_child(p)
	return p

## The ladle each frame: the bowl tips and rights itself, drips, the stream and the iron running along the channel, the
## channel's stripes, the lever, the ring and the lamp.
func _ld_update(s: SimState, delta: float) -> void:
	if ld_root == null: return
	var st := Stage.ladle_state(s)
	var ago := Stage.ladle_ago(s)
	var want := 0.0
	match st:
		1: want = LD_TILT_WARN * clampf(ago / 40.0, 0.0, 1.0) + sin(phase_t * 22.0) * 0.03
		2: want = LD_TILT_POUR
		3: want = LD_TILT_POUR * (1.0 - clampf(float(ago - Stage.LADLE_WARN - Stage.LADLE_POUR) / Stage.LADLE_RIGHT, 0.0, 1.0))
	ld_tilt = move_toward(ld_tilt, want, delta * (2.5 if st == 2 else 1.6))
	ld_pivot.rotation.z = -ld_tilt
	var lip := ld_pivot.global_transform * ld_lip_local
	var zc: float = -(Stage.LADLE_STRIP[2] + Stage.LADLE_STRIP[3]) / 2000.0
	var x0: float = Stage.LADLE_STRIP[0] / 1000.0
	var x1: float = Stage.LADLE_STRIP[1] / 1000.0
	ld_drips.position = lip
	ld_drips.emitting = st == 1 and ago > 20
	# the pour: from the lip straight down into the channel, the iron running along it
	var pouring := st == 2
	ld_stream.visible = pouring and ld_tilt > LD_TILT_POUR * 0.6
	var land := Vector3(lip.x, 0.05, zc)
	if ld_stream.visible:
		var hh := maxf(lip.y - land.y, 0.1)
		ld_stream.position = Vector3(lip.x, land.y + hh / 2, lip.z)
		ld_stream.scale = Vector3(1.0 + 0.15 * sin(phase_t * 30.0), hh, 1.0)
	ld_splash.position = land
	ld_splash.emitting = ld_stream.visible
	var heat := 1.0
	var reach := 0.0
	if pouring:
		reach = (x1 * 1000.0 - Stage.pour_front(s)) / 1000.0
	elif st == 3:
		reach = x1 - x0
		heat = 1.0 - clampf(float(ago - Stage.LADLE_WARN - Stage.LADLE_POUR) / Stage.LADLE_RIGHT, 0.0, 1.0)
	ld_river.visible = reach > 0.02 and heat > 0.02
	if ld_river.visible:
		ld_river.scale = Vector3(reach, 1, 1)
		ld_river.position = Vector3(x1 - reach / 2, 0.045, zc)
		ld_river_mat.set_shader_parameter("heat", heat)
		ld_river_mat.set_shader_parameter("alpha", clampf(heat * 1.5, 0.0, 1.0))
	ld_light.position = Vector3(x1 - reach / 2, 0.8, zc)
	ld_light.light_energy = (3.0 if pouring else 2.0 * heat) if ld_river.visible else 0.0
	ld_glow.light_energy = 0.6 + (1.2 if st == 1 or st == 2 else 0.0) + 0.15 * sin(phase_t * 5.0)
	# the warning: the channel striped, pulsing, the stripes running the way the iron will run (-X)
	ld_warn.visible = st == 1 or (pouring and ld_river.visible and reach < x1 - x0 - 0.05)
	if ld_warn.visible:
		ld_warn_mat.set_shader_parameter("a", 0.8 + 0.2 * sin(phase_t * 14.0) if st == 1 else 0.6)
		ld_warn_mat.set_shader_parameter("t", phase_t)
		ld_warn_mat.set_shader_parameter("dir", -1.0)
	# the lever, its ring and lamp
	var busy := st == 1 or st == 2
	ld_handle.rotation.x = move_toward(ld_handle.rotation.x, 0.9 if busy else 0.0, delta * 6.0)
	var melt := s.stage_phase == Stage.PH_MELT
	var ready := not melt and st == 0 and Sim.obj_field(s, Stage.FOUNDRY_LADLE, D.O_TIMER) == 0
	ld_ring.visible = ready
	var c := Color(0.3, 1.0, 0.4) if ready else (Color(1.0, 0.7, 0.2) if busy else Color(1.0, 0.25, 0.2))
	ld_lamp.albedo_color = c
	ld_lamp.emission = c
	ld_lamp_light.light_color = c
	ld_lamp_light.light_energy = 0.0 if melt else 0.6

func _foundry_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.035, 0.03)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.42, 0.34)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.1
	e.glow_enabled = true
	e.glow_intensity = 0.8
	e.glow_hdr_threshold = 1.1
	e.ssao_enabled = true
	e.ssao_intensity = 1.6
	e.fog_enabled = true
	e.fog_light_color = Color(0.3, 0.2, 0.14)
	e.fog_density = 0.0035
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.1
	env.environment = e
	add_child(env)
	# warm key light from the furnace corner, cool fill from the skylights
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, 130, 0)
	key.light_color = Color(1.0, 0.7, 0.45)
	key.light_energy = 1.3
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 60.0
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-70, -30, 0)
	fill.light_color = Color(0.55, 0.65, 0.9)
	fill.light_energy = 0.4
	add_child(fill)

func _floor(half: float) -> void:
	var iron := _pbr("foundry_floor", "brass", 1.6, 0.75, Color(0.3, 0.28, 0.26))
	var seam := _plain("seam", Color(0.08, 0.07, 0.06), 0.6, 0.6)
	var stripe := _plain("hazard", Color(0.95, 0.7, 0.1), 0.0, 0.6)
	_box(Vector3(half * 2 + 4, 0.5, half * 2 + 4), Vector3(0, -0.25, 0), iron)
	# riveted plate seams every 2 m
	var n := int(half)
	for i in range(-n, n + 1, 2):
		_box(Vector3(0.05, 0.02, half * 2), Vector3(i, 0.005, 0), seam)
		_box(Vector3(half * 2, 0.02, 0.05), Vector3(0, 0.005, i), seam)
	# hazard striping round the fighting area
	for k in range(0, int(half * 4), 1):
		var u := -half + k * 0.5 + 0.25
		var col := stripe if k % 2 == 0 else seam
		_box(Vector3(0.5, 0.025, 0.25), Vector3(u, 0.01, half - 0.12), col)
		_box(Vector3(0.5, 0.025, 0.25), Vector3(u, 0.01, -half + 0.12), col)
		_box(Vector3(0.25, 0.025, 0.5), Vector3(half - 0.12, 0.01, u), col)
		_box(Vector3(0.25, 0.025, 0.5), Vector3(-half + 0.12, 0.01, u), col)
	# a great painted cog set in the floor round the gear dais (its teeth stop short of the vent grates)
	_floor_emblem("emblem_foundry", 7.4, Vector3(0, 0.022, 0))

const FURNACE_H := 5.2          # the furnace model in the far corner, in metres
const WALL_BAY_CROP := 0.765    # a wall bay is 8.6 x 7.5 m; the painting is 3:2, so its middle three quarters

## Tall brick walls on the two sides away from the camera, low iron rails on the near sides.
func _walls(half: float) -> void:
	var brick := _plain("brick", Color(0.3, 0.2, 0.17), 0.0, 0.92)
	var trim := _pbr("brass", "brass", 1.2, 0.85)
	var iron := _plain("iron", Color(0.18, 0.17, 0.16), 0.9, 0.45)
	var h := 7.5
	var yaw := Sim.input_yaw * TAU / 4096.0
	var away := Vector3(sin(yaw), 0, -cos(yaw))    # screen-up direction on the ground
	for side in 4:
		var n: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var far := n.dot(away) > 0.1
		var along_x := absf(n.z) > 0.5
		var pos := n * (half + 0.6)
		if far:
			_box(Vector3(half * 2 + 2.4, h, 1.0) if along_x else Vector3(1.0, h, half * 2 + 2.4), pos + Vector3(0, h / 2, 0), brick)
			# the painted wall (two bays: brick, a furnace-lit window, brass pipes) when it's installed; the brass
			# band across the old plain brick otherwise
			if not _wall_bays("wall_foundry", pos - n * 0.52, n, half * 2 + 0.2, h, 2, brick, WALL_BAY_CROP):
				_box(Vector3(half * 2 + 2.5, 0.3, 1.1) if along_x else Vector3(1.1, 0.3, half * 2 + 2.5), pos + Vector3(0, 2.6, 0), trim)
			# big gears turning on the wall
			for k in [-0.45, 0.2]:
				var gp := pos - n * 0.55 + (Vector3(k * half * 2, 4.4, 0) if along_x else Vector3(0, 4.4, k * half * 2))
				var gear := Node3D.new()
				gear.position = gp
				cur.add_child(gear)
				var face_rot := Vector3(PI / 2, 0, 0) if along_x else Vector3(0, 0, PI / 2)
				_cyl(1.6, 1.6, 0.25, Vector3.ZERO, trim, face_rot, 32, gear)
				for t in 12:
					var a := t * TAU / 12.0
					var tooth := Vector3(cos(a), sin(a), 0) * 1.75 if along_x else Vector3(0, sin(a), cos(a)) * 1.75
					var tb := _box(Vector3(0.35, 0.35, 0.25) if along_x else Vector3(0.25, 0.35, 0.35), Vector3.ZERO, trim)
					tb.reparent(gear, false)
					tb.position = tooth
				_cyl(0.4, 0.4, 0.4, Vector3.ZERO, iron, face_rot, 16, gear)
				spinners.append([gear, (0.25 if k < 0 else -0.35), along_x])
		else:
			_box(Vector3(half * 2 + 2, 0.12, 0.12) if along_x else Vector3(0.12, 0.12, half * 2 + 2), pos + Vector3(0, 1.0, 0), iron)
			for k in 10:
				var u := lerpf(-half - 0.8, half + 0.8, k / 9.0)
				_cyl(0.05, 0.05, 1.0, pos + (Vector3(u, 0.5, 0) if along_x else Vector3(0, 0.5, u)), iron, Vector3.ZERO, 8)
	# the furnace in the far corner
	var corner := (Vector3(1, 0, 0) if Vector3(1, 0, 0).dot(away) > 0 else Vector3(-1, 0, 0)) * (half + 0.2) + (Vector3(0, 0, 1) if Vector3(0, 0, 1).dot(away) > 0 else Vector3(0, 0, -1)) * (half + 0.2)
	if _landmark("furnace", corner, Vector3(0, FURNACE_H, 0), _camera_yaw()) != null:
		# the real pot-bellied furnace (PropModels), its fire door toward the camera, the brick stack behind it
		_cyl(0.9, 1.1, 14.0, corner + away * 1.2 + Vector3(0, 7.0, 0), brick)
	else:
		_box(Vector3(4.5, 6.0, 4.5), corner + Vector3(0, 3.0, 0), brick)
		var mouth := _plain("furnace_mouth", Color(1.0, 0.45, 0.1), 0.0, 1.0, Color(1.0, 0.42, 0.08), 6.0)
		_box(Vector3(2.4, 1.6, 2.4), corner + Vector3(0, 1.4, 0) - away * 1.2, mouth)
		_cyl(0.9, 1.1, 8.0, corner + Vector3(0, 9.5, 0), brick)
	furnace_light = OmniLight3D.new()
	furnace_light.light_color = Color(1.0, 0.5, 0.18)
	furnace_light.light_energy = 3.5
	furnace_light.omni_range = 16.0
	furnace_light.position = corner + Vector3(0, 2.0, 0) - away * 3.0
	cur.add_child(furnace_light)

## Catwalks and the lift as on the Skyhook; the middle block is a great brass gear, the corner
## blocks are stacks of iron ingots.
func _foundry_platforms(plats: Array) -> void:
	var rest := []
	var trim := _pbr("brass", "brass", 1.2, 0.85)
	var iron := _plain("iron", Color(0.2, 0.19, 0.18), 0.9, 0.45)
	var ingot := _plain("ingot", Color(0.42, 0.4, 0.38), 0.5, 0.6)   # (was 0.95 / 0.35: the tops mirrored the sky and went white)
	var gold := _plain("gold_ingot", Color(1.0, 0.76, 0.3), 1.0, 0.25)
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
		if absf(c.x) < 0.1 and absf(c.z) < 0.1:
			# the gear dais: a fat gear lying flat, sized to cover the square it stands for
			var r := sqrt(w * w + d * d) / 2.0 - 0.05
			var gear := Node3D.new()
			cur.add_child(gear)
			spinners.append([gear, 0.08, false])
			_cyl(r, r, top, Vector3(0, top / 2, 0), trim, Vector3.ZERO, 48, gear)
			_cyl(r * 0.35, r * 0.35, top + 0.06, Vector3(0, top / 2, 0), iron, Vector3.ZERO, 24, gear)
			for t in 16:
				var a := t * TAU / 16.0
				var tb := _box(Vector3(0.45, top * 0.9, 0.45), Vector3.ZERO, trim)
				tb.reparent(gear, false)
				tb.position = Vector3(cos(a) * (r + 0.12), top * 0.45, sin(a) * (r + 0.12))
				tb.rotation.y = -a
		else:
			# a stack of ingots on an iron pallet
			_box(Vector3(w, 0.18, d), c + Vector3(0, 0.09, 0), iron)
			var rows := maxi(1, roundi(d / 0.55))
			var layers := maxi(1, roundi((top - 0.18) / 0.28))
			for L in layers:
				for k in rows:
					var mat := gold if (L + k) % 5 == 0 else ingot
					var along_x := L % 2 == 0
					if along_x:
						_box(Vector3(w - 0.06, 0.26, d / rows - 0.05), Vector3(c.x, 0.18 + 0.14 + L * 0.28, z0 + (k + 0.5) * d / rows), mat)
					else:
						var cols := maxi(1, roundi(w / 0.55))
						for q in cols:
							_box(Vector3(w / cols - 0.05, 0.26, d - 0.06), Vector3(x0 + (q + 0.5) * w / cols, 0.18 + 0.14 + L * 0.28, c.z), mat)
						break
	_platforms(rest)

func _vents(list: Array) -> void:
	var grate := _plain("grate", Color(0.08, 0.075, 0.07), 0.8, 0.5)
	var bar := _plain("iron", Color(0.2, 0.19, 0.18), 0.9, 0.45)
	for v in list:
		var p := FighterView.sim_to_world(v[0], 0, v[1])
		var r: float = v[2] / 1000.0
		_cyl(r, r, 0.04, p + Vector3(0, 0.02, 0), grate, Vector3.ZERO, 32)
		for k in 5:
			_box(Vector3(r * 1.9, 0.05, 0.07), p + Vector3(0, 0.028, 0), bar, Vector3(0, k * PI / 5, 0))   # (top 5.3 cm: under the melt's 6 cm)
		var ring_mat := _plain("vent_ring", Color(0.25, 0.22, 0.2), 0.6, 0.5, Color(1.0, 0.4, 0.05), 0.01).duplicate()
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = r - 0.12
		tor.outer_radius = r + 0.05
		tor.rings = 48
		ring.mesh = tor
		ring.material_override = ring_mat
		ring.scale = Vector3(1, 0.2, 1)
		ring.position = p + Vector3(0, 0.035, 0)
		cur.add_child(ring)
		var steam := CPUParticles3D.new()
		steam.position = p + Vector3(0, 0.1, 0)
		steam.emitting = false
		steam.amount = 90
		steam.lifetime = 1.1
		steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		steam.emission_sphere_radius = r * 0.6
		steam.direction = Vector3.UP
		steam.spread = 12.0
		steam.initial_velocity_min = 6.0
		steam.initial_velocity_max = 9.0
		steam.gravity = Vector3(0, -1.5, 0)
		steam.scale_amount_min = 0.8
		steam.scale_amount_max = 1.6
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.vertex_color_use_as_albedo = true
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.8))
		g.set_color(1, Color(1, 1, 1, 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		sm.albedo_texture = gt
		qm.material = sm
		steam.mesh = qm
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 0.9))
		ramp.set_color(1, Color(0.9, 0.9, 0.95, 0.0))
		steam.color_ramp = ramp
		cur.add_child(steam)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.55, 0.2)
		light.light_energy = 0.0
		light.omni_range = 5.0
		light.position = p + Vector3(0, 0.6, 0)
		cur.add_child(light)
		vent_nodes.append({"ring": ring_mat, "steam": steam, "light": light})

func _flood(half: float) -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded;
uniform float heat = 1.0;
uniform float alpha = 1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = UV * 18.0;
	float t = TIME * 0.35;
	float v = n(p + vec2(t, t * 0.7)) * 0.6 + n(p * 2.3 - vec2(t * 1.3, 0.0)) * 0.4;
	float crust = smoothstep(0.55, 0.75, v);
	// orange-red melt with dark crust (kept under 1.0 so the tonemapper doesn't bleach it to pale yellow)
	vec3 hot = mix(vec3(1.0, 0.5, 0.08), vec3(0.9, 0.16, 0.03), v);
	vec3 col = mix(hot * (0.75 + 0.35 * heat), vec3(0.16, 0.04, 0.02), crust * 0.9);
	ALBEDO = col;
	ALPHA = alpha;
}"""
	flood_mat = ShaderMaterial.new()
	flood_mat.shader = sh
	flood = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(half * 2 + 3.5, half * 2 + 3.5)
	flood.mesh = pm
	flood.material_override = flood_mat
	flood.position.y = -0.3
	flood.visible = false
	cur.add_child(flood)

## The gear towers of the melt phase: an iron column that grows with the sim top (hidden while flush),
## a brass deck with hazard striping and a big gear lying on it that turns while it rises.
func _gear_towers() -> void:
	var iron := _plain("tower_iron", Color(0.24, 0.23, 0.25), 0.9, 0.4)
	var trim := _pbr("brass", "brass", 1.2, 0.85)
	var stripe := _plain("hazard", Color(0.95, 0.7, 0.1), 0.0, 0.6)
	var dark := _plain("seam", Color(0.08, 0.07, 0.06), 0.6, 0.6)
	for p in Stage.LAYOUTS[Stage.PH_MELT]["plats"]:
		if not Stage.is_riser(p): continue
		var a := FighterView.sim_to_world(p[0], 0, p[2])
		var b := FighterView.sim_to_world(p[1], 0, p[3])
		var c := (a + b) / 2.0
		var w := absf(b.x - a.x)
		var d := absf(b.z - a.z)
		if p[4] == Stage.LIFT_HIGH:   # the freight lift: the lift's own visuals follow it
			lift_melt = p
			continue
		var body := _box(Vector3(w - 0.08, 1.0, d - 0.08), c, iron)
		body.visible = false
		var cap := Node3D.new()
		cap.position = c
		cap.visible = false
		cur.add_child(cap)
		var slab := _box(Vector3(w, 0.16, d), Vector3(0, -0.08, 0), trim)
		slab.reparent(cap, false)
		for k in int(w / 0.5):
			var u := -w / 2 + (k + 0.5) * w / int(w / 0.5)
			for zz in [-d / 2 + 0.06, d / 2 - 0.06]:
				var st := _box(Vector3(0.5, 0.03, 0.12), Vector3(u, 0.01, zz), stripe if k % 2 == 0 else dark)
				st.reparent(cap, false)
		var gear := Node3D.new()
		cap.add_child(gear)
		var r := minf(w, d) / 2.0 - 0.25
		_cyl(r, r, 0.08, Vector3(0, 0.04, 0), trim, Vector3.ZERO, 32, gear)
		_cyl(r * 0.3, r * 0.3, 0.12, Vector3(0, 0.06, 0), iron, Vector3.ZERO, 16, gear)
		for t in 10:
			var ang := t * TAU / 10.0
			var tb := _box(Vector3(0.3, 0.08, 0.3), Vector3.ZERO, trim)
			tb.reparent(gear, false)
			tb.position = Vector3(cos(ang) * (r + 0.1), 0.04, sin(ang) * (r + 0.1))
			tb.rotation.y = -ang
		risers.append([p, body, cap, gear])

func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	var melt := s.stage_phase == Stage.PH_MELT
	if not lifts.is_empty():
		if lift_foundry.is_empty(): lift_foundry = lifts[0].lift_entry
		lifts[0].lift_entry = lift_melt if melt and not lift_melt.is_empty() else lift_foundry
	for lv in lifts: lv.update(s)
	for rs in risers:
		var top := Stage.top_of(s, rs[0]) / 1000.0 if melt else 0.0
		var body: MeshInstance3D = rs[1]
		var cap: Node3D = rs[2]
		body.visible = top > 0.02
		cap.visible = body.visible
		if body.visible:
			var bh := maxf(top - 0.08, 0.01)   # (the column's top stays inside the deck slab: level with it, the two faces z-fought)
			body.scale = Vector3(1, bh, 1)
			body.position.y = bh / 2
			cap.position.y = top
			if s.stage_timer < Stage.RISE_TICKS: (rs[3] as Node3D).rotation.y += 2.5 * delta
	for sp in spinners:
		var n: Node3D = sp[0]
		if sp[2]: n.rotation.z += sp[1] * delta
		else: n.rotation.y += sp[1] * delta
	for i in vent_nodes.size():
		var vn: Dictionary = vent_nodes[i]
		var st := Stage.vent_state(s, i)
		vn["steam"].emitting = st == 2
		var pulse := 0.5 + 0.5 * sin(phase_t * 18.0)
		vn["ring"].emission_energy_multiplier = 0.0 if st == 0 else (2.0 + 4.0 * pulse if st == 1 else 7.0)
		vn["light"].light_energy = 0.0 if st == 0 else (1.0 * pulse if st == 1 else 3.0)
	var fl := Stage.flood_state(s)
	var t := s.stage_timer % Stage.FLOOD_CYCLE
	var warn := Stage.shift_warning(s) > 0
	var seam: StandardMaterial3D = mats.get("seam")
	if seam != null:
		# the burst: molten iron shows in the floor's seams, brighter as it comes
		var gk := 0.0
		if warn: gk = clampf(float(s.stage_timer - Stage.MELT_WARN_AT) / (Stage.FOUNDRY_TIME - Stage.MELT_WARN_AT), 0.0, 1.0)
		elif melt: gk = 1.0
		seam.emission_enabled = gk > 0.0
		seam.emission = Color(1.0, 0.42, 0.08)
		seam.emission_energy_multiplier = gk * (2.0 + 2.5 * (0.5 + 0.5 * sin(phase_t * 12.0)))
	if warn or melt:
		flood.visible = true
		flood_mat.set_shader_parameter("alpha", 1.0)
		if warn:
			# a thin glowing film creeping over the plates
			var wk := clampf(float(s.stage_timer - Stage.MELT_WARN_AT) / (Stage.FOUNDRY_TIME - Stage.MELT_WARN_AT), 0.0, 1.0)
			flood.position.y = lerpf(-0.3, -0.1, wk)
			flood_mat.set_shader_parameter("heat", 0.5 + 0.3 * wk)
		elif s.stage_timer < Stage.MELT_FLOOD_AT:
			var mk := float(s.stage_timer) / Stage.MELT_FLOOD_AT
			flood.position.y = lerpf(-0.1, 0.06, mk * mk)
			flood_mat.set_shader_parameter("heat", 0.8 + 0.2 * mk)
		else:
			flood.position.y = 0.06
			flood_mat.set_shader_parameter("heat", 0.72 + 0.06 * sin(phase_t * 2.0))   # (a deeper orange than the brief floods: it's here to stay)
	elif fl == 1:
		var k := float(t - Stage.FLOOD_WARN_AT) / (Stage.FLOOD_AT - Stage.FLOOD_WARN_AT)
		flood.position.y = lerpf(-0.25, 0.02, k)
		flood_mat.set_shader_parameter("heat", 0.6 + 0.4 * k)
		flood_mat.set_shader_parameter("alpha", 1.0)
	elif fl == 2:
		flood.position.y = 0.06
		flood_mat.set_shader_parameter("heat", 1.0)
	elif flood.visible:
		var k2 := float(t - Stage.FLOOD_END) / 60.0   # draining away and cooling
		flood.position.y = lerpf(0.06, -0.3, k2)
		flood_mat.set_shader_parameter("heat", 1.0 - k2)
	if furnace_light != null:
		furnace_light.light_energy = 3.5 + (2.5 if fl > 0 else 0.0) + (3.0 if warn or melt else 0.0) + 0.5 * sin(phase_t * 5.0)
	_ld_update(s, delta)

## The HUD line for the burst and the melt (main shows it over the usual phase text): [text, colour] or [].
func phase_text(s: SimState, t: float) -> Array:
	var w := Stage.shift_warning(s)
	if w > 0: return [TranslationServer.translate("THE FURNACE IS BURSTING!  GET UP HIGH!   %d") % w, Color(1, 0.35, 0.1).lerp(Color(1, 0.9, 0.5), 0.5 + 0.5 * sin(t * 16.0))]
	if s.stage_phase == Stage.PH_MELT:
		if s.stage_timer < Stage.MELT_FLOOD_AT: return ["GEAR TOWERS RISING!  CLIMB!", Color(1, 0.75, 0.3).lerp(Color(1, 1, 0.8), 0.5 + 0.5 * sin(t * 14.0))]
		if s.stage_timer < Stage.MELT_FLOOD_AT + 180: return ["THE FLOOR IS MOLTEN!  STAY UP HIGH!", Color(1, 0.55, 0.15)]
	return []

func shake(s: SimState) -> float:
	if Stage.shift_warning(s) > 0: return 0.04 + 0.1 * clampf(float(s.stage_timer - Stage.MELT_WARN_AT) / (Stage.FOUNDRY_TIME - Stage.MELT_WARN_AT), 0.0, 1.0)
	if s.stage_phase == Stage.PH_MELT: return 0.12 if s.stage_timer < Stage.RISE_TICKS else 0.0
	var t := s.stage_timer % Stage.FLOOD_CYCLE
	if t >= Stage.FLOOD_WARN_AT and t < Stage.FLOOD_AT: return 0.05
	var la := Stage.ladle_ago(s) - Stage.LADLE_WARN
	if la >= 0 and la < 12: return 0.04   # (the ladle's iron hits the channel)
	return 0.0
