## Graybox visual for one fighter, posed every frame from the sim record.
## Stand-in until the real Corvo / Gully models are rigged; reads only, never writes sim state.
class_name FighterView
extends Node3D

const PLAYER_COLORS := [Color(0.92, 0.26, 0.22), Color(0.22, 0.52, 0.95), Color(0.3, 0.85, 0.4), Color(0.98, 0.8, 0.22)]
## Options > PLAYER COLOURS: COLOUR-BLIND. From the Okabe-Ito palette, picked so all four stay apart under protanopia,
## deuteranopia and tritanopia (simulated CIELAB distance >= 33 for every pair): vermillion, blue, reddish purple, yellow.
const PLAYER_COLORS_CB := [Color("#D55E00"), Color("#1F78FF"), Color("#CC79A7"), Color("#F0E442")]

## A seat's colour in the arena (rings, glows, tags, sparks). Read this, never PLAYER_COLORS directly.
static func player_color(p: int) -> Color:
	var i := clampi(p, 0, 3)
	return PLAYER_COLORS_CB[i] if GameConfig.cb() else PLAYER_COLORS[i]

var char_id := 0
var slot := 0
var def: Dictionary
var body: MeshInstance3D
var head: MeshInstance3D
var fist_r: MeshInstance3D
var fist_l: MeshInstance3D
var rig: Node3D
var ring: MeshInstance3D
var body_mat: StandardMaterial3D
var accent_mat: StandardMaterial3D
var glow_mat: StandardMaterial3D
var prev_pos := Vector3.ZERO
var cur_pos := Vector3.ZERO
var flash := 0.0
var blob: MeshInstance3D
var ground_y: float = NO_GROUND
var base_albedo := Color.WHITE   # body colour before a KO darkens it (reset_round)

## Contact shadow: a soft dark disc on the surface under a fighter (shared by FighterView and ModelFighterView).
## Radius BLOB_SIZE x the hurt radius on the ground, shrinking to half and fading out by BLOB_FADE_H metres up;
## BLOB_STRENGTH is its darkest alpha.
const NO_GROUND := -100000.0
const BLOB_SIZE := 1.9
const BLOB_FADE_H := 3.5
const BLOB_STRENGTH := 0.6
const BLOB_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(0.05, 0.04, 0.09);
uniform float strength = 0.55;
instance uniform float fade = 1.0;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = 1.0 - smoothstep(0.3, 1.0, d);
	ALBEDO = color;
	ALPHA = a * (0.6 + 0.4 * a) * strength * fade;
}
"""
static var _blob_mat: ShaderMaterial
static var _blob_mesh: PlaneMesh

static func make_blob() -> MeshInstance3D:
	if _blob_mat == null:
		var sh := Shader.new()
		sh.code = BLOB_SHADER
		_blob_mat = ShaderMaterial.new()
		_blob_mat.shader = sh
		_blob_mat.set_shader_parameter("strength", BLOB_STRENGTH)
		_blob_mesh = PlaneMesh.new()
		_blob_mesh.size = Vector2(2, 2)   # radius 1, scaled per fighter
	var b := MeshInstance3D.new()
	b.mesh = _blob_mesh
	b.material_override = _blob_mat
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.top_level = true   # placed in world space on the ground, not carried up with the fighter (visibility still follows it)
	b.visible = false
	return b

## World height of the surface a fighter would land on (floor or platform top), NO_GROUND if none / no state.
static func ground_below(f: PackedInt32Array, s: SimState) -> float:
	if s == null: return NO_GROUND
	var surf: int = Stage.surface_below(s, f[D.F_X], f[D.F_Z], f[D.F_Y])
	if surf == Stage.NO_FLOOR: return NO_GROUND
	return surf / 1000.0

## Put the contact shadow under view `v` on height `gy` (just below the player ring when standing there).
static func place_blob(b: MeshInstance3D, v: Node3D, gy: float, r: float, on: bool) -> void:
	if b == null: return
	if not on or gy <= NO_GROUND + 1.0 or not v.is_inside_tree():
		b.visible = false
		return
	var p: Vector3 = v.global_position
	var h: float = p.y - gy
	if h < -0.3:
		b.visible = false
		return
	var k: float = clampf(1.0 - h / BLOB_FADE_H, 0.0, 1.0)
	b.visible = k > 0.02
	if not b.visible: return
	var sc: float = r * BLOB_SIZE * lerpf(0.5, 1.0, k) * v.scale.x
	b.global_transform = Transform3D(Basis.from_scale(Vector3(sc, 1.0, sc)), Vector3(p.x, gy + 0.02, p.z))
	b.set_instance_shader_parameter("fade", k)

func setup(p_char: int, p_slot: int, _costume := 0) -> void:
	char_id = p_char
	slot = p_slot
	def = FighterDB.defs[char_id]
	var r: float = def["hurt_radius"] / 1000.0
	var h: float = def["hurt_height"] / 1000.0
	rig = Node3D.new()
	add_child(rig)

	body_mat = StandardMaterial3D.new()
	accent_mat = StandardMaterial3D.new()
	glow_mat = StandardMaterial3D.new()
	glow_mat.emission_enabled = true
	glow_mat.emission = player_color(slot)
	glow_mat.emission_energy_multiplier = 1.8
	glow_mat.albedo_color = player_color(slot)

	# look from the fighter's "graybox" data (used until it has a model): build, colours, face
	var gb: Dictionary = def.get("graybox", {})
	var heavy: bool = gb.get("build", "slim") == "heavy"
	body_mat.albedo_color = Color(gb.get("body", "#21334f"))
	body_mat.roughness = 0.75 if heavy else 0.6
	base_albedo = body_mat.albedo_color
	accent_mat.albedo_color = Color(gb.get("accent", "#d19e4d"))
	accent_mat.metallic = 1.0
	accent_mat.roughness = 0.32 if heavy else 0.25

	body = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = r
	cap.height = h * 0.78
	body.mesh = cap
	body.material_override = body_mat
	body.position.y = h * 0.39
	rig.add_child(body)

	head = MeshInstance3D.new()
	var hs := SphereMesh.new()
	var head_r := r * (0.95 if heavy else 0.62)
	hs.radius = head_r
	hs.height = head_r * 2.0
	head.mesh = hs
	head.material_override = accent_mat
	head.position.y = h * 0.78 + head_r * 0.6
	rig.add_child(head)

	# facing marker: a beak or a glowing porthole
	var face := MeshInstance3D.new()
	if gb.get("face", "porthole" if heavy else "beak") == "porthole":
		var port := CylinderMesh.new()
		port.top_radius = head_r * 0.45
		port.bottom_radius = head_r * 0.45
		port.height = 0.08
		face.mesh = port
		face.rotation.x = PI / 2
		face.position = Vector3(0, head.position.y, -head_r * 0.95)
		face.material_override = glow_mat
	else:
		var beak := CylinderMesh.new()
		beak.top_radius = 0.0
		beak.bottom_radius = head_r * 0.35
		beak.height = head_r * 1.4
		face.mesh = beak
		face.rotation.x = -PI / 2
		face.position = Vector3(0, head.position.y - head_r * 0.1, -head_r * 1.2)
		face.material_override = accent_mat
	rig.add_child(face)

	var fist_size := r * (0.62 if heavy else 0.38)
	fist_r = _make_fist(fist_size)
	fist_l = _make_fist(fist_size)

	# player-colored ring under the feet so you always know who is who
	ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = r * 1.05
	tor.outer_radius = r * 1.3
	ring.mesh = tor
	ring.material_override = glow_mat
	ring.position.y = 0.03
	add_child(ring)
	blob = make_blob()
	add_child(blob)

## Kept for another round (main.gd _rebuild_views): undo the hit flash, Clobber glow and KO darkening.
func reset_round() -> void:
	flash = 0.0
	body_mat.albedo_color = base_albedo
	body_mat.emission_enabled = false
	scale = Vector3.ONE
	visible = true
	rig.visible = true
	ring.visible = true
	blob.visible = false

func _make_fist(sz: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = sz
	s.height = sz * 2
	m.mesh = s
	m.material_override = accent_mat
	rig.add_child(m)
	return m

static func sim_to_world(x: int, y: int, z: int) -> Vector3:
	return Vector3(x / 1000.0, y / 1000.0, -z / 1000.0)

static func face_to_yaw(a: int) -> float:
	return -a * TAU / 4096.0

## Called once per sim tick.
func push_state(f: PackedInt32Array, s: SimState) -> void:
	prev_pos = cur_pos
	cur_pos = sim_to_world(f[D.F_X], f[D.F_Y], f[D.F_Z])
	ground_y = ground_below(f, s)
	if f[D.F_STATE] == D.S_HITSTUN and f[D.F_SFRAME] == 1: flash = 1.0
	if f[D.F_STATE] == D.S_LAUNCHED and f[D.F_SFRAME] == 1: flash = 1.0

## Called every rendered frame with the interpolation fraction.
func pose(f: PackedInt32Array, alpha: float, t: float) -> void:
	position = prev_pos.lerp(cur_pos, alpha)
	rotation.y = lerp_angle(rotation.y, face_to_yaw(f[D.F_FACE]), 0.5)
	var st := f[D.F_STATE]
	var fr := f[D.F_SFRAME]
	var h: float = def["hurt_height"] / 1000.0
	var r: float = def["hurt_radius"] / 1000.0

	var sc := 1.0
	if f[D.F_PC] > 0: sc = def["pc_scale_q12"] / 4096.0
	if st == D.S_PCHANGE_IN: sc = lerpf(1.0, def["pc_scale_q12"] / 4096.0, clampf(fr / float(Sim.PC_INTRO), 0, 1)) * (1.0 + 0.08 * sin(fr * 0.8))
	scale = Vector3.ONE * sc

	# base pose
	rig.rotation = Vector3.ZERO
	rig.position = Vector3.ZERO
	var fist_fwd := r * 0.9
	var fist_y := h * 0.55
	var lean := 0.0
	match st:
		D.S_RUN:
			lean = -0.22
			rig.position.y = abs(sin(t * 14.0)) * 0.06
		D.S_JUMPSQUAT, D.S_LAND:
			rig.scale = Vector3(1.12, 0.84, 1.12)
		D.S_AIR:
			lean = -0.1
		D.S_HANG, D.S_MAGNET:
			fist_fwd = 0.1
			fist_y = h * 1.15
		D.S_ATTACK:
			var m := Sim._move_def(f)
			var su: int = m["startup"]
			var ac: int = m["active"]
			var hit: Dictionary = m["hit"]
			var ext := 0.0
			if fr < su: ext = -0.3 * fr / float(max(su, 1))
			elif fr < su + ac: ext = 1.0
			else: ext = 1.0 - (fr - su - ac) / float(max(m["recovery"], 1))
			lean = -0.35 * maxf(ext, 0.0)
			fist_fwd = lerpf(r * 0.9, maxf(hit["fwd"] / 1000.0, r), clampf(ext, 0, 1))
			fist_y = lerpf(h * 0.55, hit["up"] / 1000.0, clampf(ext, 0, 1))
			if String(m["name"]).begins_with("fusion") and fr >= su:
				rig.rotation.y = fr * 0.5   # spinning super
		D.S_HITSTUN:
			lean = 0.3
		D.S_LAUNCHED:
			rig.rotation.x = fr * 0.25
			rig.position.y = h * 0.4
		D.S_DOWN, D.S_KO, D.S_HELP:
			rig.rotation.x = PI / 2
			rig.position.y = r
			rig.position.z = h * 0.4
		D.S_GETUP:
			rig.rotation.x = PI / 2 * (1.0 - fr / float(Sim.GETUP_TICKS))
		D.S_GRABBED:
			rig.position.y = 0.4
			lean = 0.4
		D.S_GRABBING:
			fist_fwd = r + 0.5
			fist_y = h * 0.65
		D.S_POLE:
			lean = -0.45
			fist_fwd = r + 0.3
			fist_y = h * 0.8
	if st != D.S_LAUNCHED and st != D.S_DOWN and st != D.S_KO and st != D.S_GETUP and st != D.S_HELP:
		rig.rotation.x = -lean
	if st != D.S_JUMPSQUAT and st != D.S_LAND:
		rig.scale = rig.scale.lerp(Vector3.ONE, 0.4)

	fist_r.position = Vector3(r * 0.75, fist_y, -fist_fwd)
	fist_l.position = Vector3(-r * 0.75, h * 0.5, -r * 0.6)

	# feedback: hit flash, invulnerability blink, Power Change glow, KO darken
	flash = maxf(flash - 0.12, 0.0)
	body_mat.emission_enabled = flash > 0.0 or f[D.F_PC] > 0
	if flash > 0.0:
		body_mat.emission = Color(1, 1, 1)
		body_mat.emission_energy_multiplier = flash * 1.2 * GameConfig.flash_k()
	elif f[D.F_PC] > 0:
		body_mat.emission = player_color(slot)
		body_mat.emission_energy_multiplier = 1.2 + 0.6 * sin(t * 8.0)
	visible = true
	if f[D.F_INVULN] > 0 and st != D.S_PCHANGE_IN:
		rig.visible = int(t * 20.0) % 2 == 0
	else:
		rig.visible = true
	ring.visible = st != D.S_KO
	place_blob(blob, self, ground_y, r, st != D.S_KO)
	if st == D.S_KO:
		body_mat.albedo_color = body_mat.albedo_color.lerp(Color(0.1, 0.1, 0.1), 0.05)
