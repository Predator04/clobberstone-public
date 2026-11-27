## Stormbreak Galleon -> Castaway Island. Two phases, like the Skyhook: a galleon's deck in a storm
## (PH_SHIP, then PH_SINK as she breaks up on a reef) and the island beach where the fight ends up
## (PH_ISLAND). Collision comes from Stage.LAYOUTS; this file dresses both phases and animates the
## sea, the storm, the breaking waves (Stage.wave_state / wave_dir) and the wreck.
## Reuses the Skyhook deck and brass textures and the Clocktower's procedural stone and sand.
class_name StageGalleon
extends StageClock

var sea_mat: ShaderMaterial
var sea: MeshInstance3D
var env: Environment
var sun: DirectionalLight3D
var rain: CPUParticles3D
var wave_wall: MeshInstance3D       # the wave rising at the rail, then the sheet of water across the deck
var wave_mat: StandardMaterial3D
var spray: CPUParticles3D
var flash := 0.0
var cartoon := false   # set by CartoonLook: its sky is a shader, and the calm colours are brighter
const STORM_HAZE := Color(0.36, 0.52, 0.66)   # the cartoon storm's fog colour: what the far sea fades into
var flash_rng := RandomNumberGenerator.new()
var shown := -1

func build() -> void:
	_galleon_environment()
	_sea()
	dock = Node3D.new(); add_child(dock); cur = dock      # the ship
	_ship(Stage.LAYOUTS[Stage.PH_SHIP])
	_hatches(Stage.LAYOUTS[Stage.PH_SHIP]["hatches"])
	_waves()
	fall = Node3D.new(); add_child(fall)
	deck = Node3D.new(); add_child(deck); cur = deck      # the island
	_island(Stage.LAYOUTS[Stage.PH_ISLAND])
	cur = self
	fall.visible = false
	deck.visible = false
	_rain()

func _galleon_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = _tex("sky.png")
	pano.energy_multiplier = 0.5
	sky.sky_material = pano
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.36, 0.42)
	env.fog_density = 0.012
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.6
	env.adjustment_brightness = 0.85
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 150, 0)
	sun.light_color = Color(0.75, 0.82, 0.95)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-50, -20, 0)
	fill.light_color = Color(0.55, 0.65, 0.95)
	fill.light_energy = 0.35
	add_child(fill)

## A wide sea all round, its swell and colour driven by a shader (stormy, then calm).
func _sea() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform float storm = 1.0;
uniform float t = 0.0;
uniform float toon = 0.0;   // the cartoon look: painted blue water, not a mirror of the grey sky
varying float crest;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	vec2 p = VERTEX.xz;
	float a = mix(0.25, 1.4, storm);
	float w = sin(p.x * 0.18 + t * 1.3) * 0.6 + sin(p.y * 0.23 - t * 1.1) * 0.5 + sin((p.x + p.y) * 0.4 + t * 2.0) * 0.25;
	VERTEX.y += w * a;
	crest = w;
}
void fragment() {
	vec2 p = UV * 60.0;
	float f = n(p + vec2(t * 0.3, t * 0.2)) * 0.6 + n(p * 3.1 - vec2(t * 0.5, 0.0)) * 0.4;
	vec3 deep = mix(vec3(0.02, 0.12, 0.16), vec3(0.03, 0.08, 0.1), storm);
	vec3 shallow = mix(vec3(0.05, 0.42, 0.45), vec3(0.12, 0.2, 0.22), storm);
	vec3 col = mix(deep, shallow, clamp(crest * 0.4 + 0.5, 0.0, 1.0) * 0.6 + f * 0.25);
	vec3 tdeep = mix(vec3(0.04, 0.34, 0.5), vec3(0.04, 0.16, 0.3), storm);
	vec3 tshallow = mix(vec3(0.16, 0.66, 0.72), vec3(0.1, 0.33, 0.5), storm);
	vec3 tcol = mix(tdeep, tshallow, clamp(crest * 0.4 + 0.5, 0.0, 1.0) * 0.6 + step(0.5, f) * 0.22);
	col = mix(col, tcol, toon);
	float foam = smoothstep(0.65, 0.95, f) * smoothstep(0.2, 1.0, crest) * (0.4 + storm * 0.6);
	ALBEDO = mix(col, vec3(0.9, 0.95, 1.0), foam);
	ROUGHNESS = mix(0.08, 0.7, toon) + foam * 0.3;
	METALLIC = 0.0;
	SPECULAR = mix(0.7, 0.15, toon);
}"""
	sea_mat = ShaderMaterial.new()
	sea_mat.shader = sh
	sea = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	pm.subdivide_width = 120
	pm.subdivide_depth = 120
	sea.mesh = pm
	sea.material_override = sea_mat
	sea.position.y = -1.6
	add_child(sea)

# ------------------------------------------------------------------ the ship
const HELM_H := 2.7   # the ship's wheel beyond the forecastle, in metres

func _ship(lay: Dictionary) -> void:
	var half: float = lay["half"] / 1000.0
	var planks := _pbr("deck", "deck", 1.6, 0.0)
	var dark := _pbr("deck_dark", "deck", 1.6, 0.0, Color(0.5, 0.38, 0.3))
	var hullwood := _pbr("hull", "deck", 2.2, 0.0, Color(0.32, 0.2, 0.14))
	var brass := _pbr("brass", "brass", 1.2, 0.85)
	var yaw := Sim.input_yaw * TAU / 4096.0
	var away := Vector3(sin(yaw), 0, -cos(yaw))
	# main deck and hull
	_box(Vector3(half * 2 + 0.6, 0.5, half * 2 + 0.6), Vector3(0, -0.25, 0), planks)
	_box(Vector3(half * 2 + 1.0, 3.0, half * 2 + 1.0), Vector3(0, -1.9, 0), hullwood)
	# bow (far end, world -Z) and stern (near end) beyond the fighting area
	var bow := MeshInstance3D.new()
	var bm := PrismMesh.new()
	bm.size = Vector3(half * 2 + 1.0, 7.0, 3.5)
	bow.mesh = bm
	bow.material_override = hullwood
	bow.rotation = Vector3(-PI / 2, 0, 0)
	bow.position = Vector3(0, -0.95, -half - 0.5 - 3.5)
	bow.scale = Vector3(1, 1, 1)
	cur.add_child(bow)
	_box(Vector3(half * 2 + 1.0, 1.6, 3.0), Vector3(0, -0.6, half + 2.0), hullwood)   # stern counter
	# a wind rose painted on the main deck round the mainmast
	_floor_emblem("emblem_galleon", 6.2, Vector3(0, 0.012, 0))
	# the ship's wheel (PropModels) on a step just beyond the forecastle's far edge, level with it, where the fight
	# camera sees it (a wheel at the bow is wrong for a real ship; at the stern it would sit under the HUD)
	if PropModels.has("helm"):
		var hp := Vector3(3.0, 0.8, (-half - 0.85) * signf(cos(yaw)))
		_box(Vector3(2.6, 0.8, 1.3), hp + Vector3(0, 0.4, 0), dark)
		_box(Vector3(2.8, 0.1, 1.5), hp + Vector3(0, 0.8, 0), planks)
		_landmark("helm", hp + Vector3(0, 0.85, 0), Vector3(0, HELM_H, 0), _camera_yaw())
	# bulwarks: tall along the far sides, low on the sides facing the camera
	for side in 4:
		var n: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][side]
		var far := n.dot(away) > 0.1
		var along_x := absf(n.z) > 0.5
		var hgt := 1.1 if far else 0.45
		var pos := n * (half + 0.35)
		_box(Vector3(half * 2 + 0.9, hgt, 0.25) if along_x else Vector3(0.25, hgt, half * 2 + 0.9), pos + Vector3(0, hgt / 2, 0), dark)
		_box(Vector3(half * 2 + 1.0, 0.1, 0.4) if along_x else Vector3(0.4, 0.1, half * 2 + 1.0), pos + Vector3(0, hgt, 0), brass)
	# raised decks (forecastle, quarterdeck) and the mainmast's hatch block
	for p in lay["plats"]:
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		_box(Vector3(w, top - 0.12, d), c + Vector3(0, (top - 0.12) / 2, 0), dark)
		_box(Vector3(w + 0.1, 0.12, d + 0.1), c + Vector3(0, top - 0.06, 0), planks)
		_box(Vector3(w + 0.14, 0.08, 0.1), c + Vector3(0, top, d / 2), brass)
		_box(Vector3(w + 0.14, 0.08, 0.1), c + Vector3(0, top, -d / 2), brass)
		if absf(c.x) < 0.1 and absf(c.z) < 0.1:
			_mast(c + Vector3(0, top, 0), 17.0, 0.38, true)
	for pole in lay["poles"]:
		_mast(FighterView.sim_to_world(pole[0], 0, pole[1]), 14.0, Sim.POLE_R / 1000.0, false)

## A mast with its yards and furled-and-reefed storm sails; fades out like a pole when it would
## hide the fight.
func _mast(base: Vector3, h: float, r: float, main: bool) -> void:
	var wood: StandardMaterial3D = _plain("mastwood", Color(0.42, 0.28, 0.17), 0.0, 0.7).duplicate()
	var canvas: StandardMaterial3D = _plain("sailcloth", Color(0.86, 0.82, 0.72), 0.0, 0.95).duplicate()
	canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rope: StandardMaterial3D = _plain("rope", Color(0.3, 0.25, 0.18), 0.0, 1.0).duplicate()
	var grp := Node3D.new()
	cur.add_child(grp)
	_cyl(r * 0.8, r, h, base + Vector3(0, h / 2, 0), wood, Vector3.ZERO, 14, grp)
	# yards and sails start high, above the camera, so they never hide the fight
	for k in (2 if main else 1):
		var y: float = 11.0 + k * 3.4
		var span: float = (7.0 if main else 5.6) - k * 1.4
		_cyl(0.11, 0.11, span, base + Vector3(0, y, 0), wood, Vector3(0, 0, PI / 2), 8, grp)
		var sail := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(span * 0.92, 2.6)
		sail.mesh = q
		sail.material_override = canvas
		sail.position = base + Vector3(0, y - 1.4, -0.25)
		sail.rotation.x = 0.12
		grp.add_child(sail)
	pole_groups.append({"pos": base, "mats": [wood, canvas, rope], "fade": 1.0, "node": grp})

## The breaking wave: a wall of water that rises at one rail, then a sheet of foam that runs
## across the deck with spray off its front.
func _waves() -> void:
	wave_mat = StandardMaterial3D.new()
	wave_mat.albedo_color = Color(0.7, 0.85, 0.88, 0.6)
	wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wave_mat.roughness = 0.1
	wave_mat.emission_enabled = true
	wave_mat.emission = Color(0.6, 0.8, 0.85)
	wave_mat.emission_energy_multiplier = 0.3
	wave_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wave_wall = MeshInstance3D.new()
	var bm := PrismMesh.new()   # a ridge of water, sloped both sides
	bm.size = Vector3(1.0, 1.0, 16.6)
	wave_wall.mesh = bm
	wave_wall.material_override = wave_mat
	wave_wall.visible = false
	cur.add_child(wave_wall)
	spray = CPUParticles3D.new()
	spray.amount = 160
	spray.lifetime = 0.9
	spray.emitting = false
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.3, 0.4, 8.0)
	spray.direction = Vector3(0, 1, 0)
	spray.spread = 35.0
	spray.initial_velocity_min = 3.0
	spray.initial_velocity_max = 6.0
	spray.gravity = Vector3(0, -9.0, 0)
	spray.scale_amount_min = 1.0
	spray.scale_amount_max = 2.2
	var qm := QuadMesh.new()
	qm.size = Vector2(0.25, 0.25)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.vertex_color_use_as_albedo = true
	var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 0.9)); g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(1.0, 0.5)
	sm.albedo_texture = gt
	qm.material = sm
	spray.mesh = qm
	cur.add_child(spray)

func _rain() -> void:
	rain = CPUParticles3D.new()
	rain.amount = 900
	rain.lifetime = 0.9
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(14, 0.5, 14)
	rain.position = Vector3(0, 12, 0)
	rain.direction = Vector3(0.15, -1, 0.05)
	rain.spread = 3.0
	rain.initial_velocity_min = 18.0
	rain.initial_velocity_max = 22.0
	rain.gravity = Vector3.ZERO
	var qm := QuadMesh.new()
	qm.size = Vector2(0.015, 0.5)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.8, 0.85, 0.95, 0.35)
	qm.material = sm
	rain.mesh = qm
	add_child(rain)

# ------------------------------------------------------------------ the island
func _island(lay: Dictionary) -> void:
	var half: float = lay["half"] / 1000.0
	var sandm := _pbr("sand", "sand", 3.0, 0.0, Color(0.82, 0.8, 0.76))
	var rock := _pbr("rock", "slab", 4.0, 0.0, Color(0.3, 0.3, 0.31))
	var hullwood := _pbr("hull", "deck", 2.2, 0.0, Color(0.32, 0.2, 0.14))
	var planks := _pbr("deck", "deck", 1.6, 0.0)
	# the beach: a broad sandy island with a wet margin running down into the sea
	_cyl(half * 1.62, half * 1.75, 2.0, Vector3(0, -1.0, 0), sandm, Vector3.ZERO, 48)
	var wet := _pbr("wetsand", "sand", 3.0, 0.0, Color(0.62, 0.55, 0.42))
	_cyl(half * 1.9, half * 2.1, 1.0, Vector3(0, -1.55, 0), wet, Vector3.ZERO, 48)
	for p in lay["plats"]:
		var x0: float = p[0] / 1000.0
		var x1: float = p[1] / 1000.0
		var z0: float = -p[3] / 1000.0
		var z1: float = -p[2] / 1000.0
		var top: float = p[4] / 1000.0
		var c := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
		var w := x1 - x0
		var d := z1 - z0
		if p[5] == 0:
			continue   # the spar: drawn by _platforms below
		if top > 2.0 and d < 2.6:
			# the wreck's bow, run aground: a slab of hull with its deck on top and a snapped bowsprit
			_box(Vector3(w, top - 0.15, d), c + Vector3(0, (top - 0.15) / 2, 0), hullwood)
			_box(Vector3(w + 0.1, 0.15, d + 0.1), c + Vector3(0, top - 0.07, 0), planks)
			var spr := _cyl(0.18, 0.12, 5.0, c + Vector3(0.6, top + 1.2, -d / 2 - 1.2), hullwood)
			spr.rotation = Vector3(-1.0, 0.2, 0.3)
		else:
			# a rock outcrop: the block that collides plus a few tilted boulders to break its outline
			_box(Vector3(w, top, d), c + Vector3(0, top / 2, 0), rock)
			var rng := RandomNumberGenerator.new()
			rng.seed = int(absf(c.x) * 31 + absf(c.z) * 17)
			for k in 4:
				var bb := _box(Vector3(rng.randf_range(0.8, 1.5), rng.randf_range(0.6, top * 0.9), rng.randf_range(0.8, 1.5)),
					c + Vector3(rng.randf_range(-w / 2, w / 2), 0.2, rng.randf_range(-d / 2, d / 2)) + (Vector3(w / 2 + 0.3, 0, 0) if k % 2 == 0 else Vector3(0, 0, d / 2 + 0.3)) * (1 if k < 2 else -1), rock)
				bb.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0, PI), rng.randf_range(-0.3, 0.3))
	_platforms(lay["plats"].filter(func(q): return q[5] == 0))
	for pole in lay["poles"]:
		_palm(FighterView.sim_to_world(pole[0], 0, pole[1]))
	# sandy mounds where the treasure chests come up
	for hh in lay.get("hatches", []):
		var mound := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.8; sm.height = 0.5; sm.radial_segments = 16; sm.rings = 6
		mound.mesh = sm
		mound.material_override = sandm
		mound.position = FighterView.sim_to_world(hh[0], 0, hh[1]) + Vector3(0, -0.12, 0)
		cur.add_child(mound)
		var red := _plain("x_mark", Color(0.7, 0.12, 0.08), 0.0, 0.8)
		for a in [PI / 4, -PI / 4]:
			_box(Vector3(0.9, 0.02, 0.14), mound.position + Vector3(0, 0.14, 0), red, Vector3(0, a, 0))

func _palm(base: Vector3) -> void:
	var bark: StandardMaterial3D = _plain("palm_bark", Color(0.45, 0.36, 0.25), 0.0, 0.9).duplicate()
	var leaf: StandardMaterial3D = _plain("palm_leaf", Color(0.2, 0.42, 0.16), 0.0, 0.8).duplicate()
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var grp := Node3D.new()
	cur.add_child(grp)
	var r := Sim.POLE_R / 1000.0
	var top := base
	for k in 14:   # a tall, gently leaning trunk in rings: the crown sits up above the camera
		var seg := base + Vector3(0.012 * k * k, 0.85 * k + 0.42, 0)
		_cyl(r * (1.0 - k * 0.03), r * (1.04 - k * 0.03), 0.84, seg, bark, Vector3(0, 0, -0.012 * k), 10, grp)
		top = seg + Vector3(0, 0.42, 0)
	for k in 7:
		var fr := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.8, 2.6)
		fr.mesh = q
		fr.material_override = leaf
		var a := k * TAU / 7.0
		fr.position = top + Vector3(cos(a), -0.2, sin(a)) * 1.4
		fr.rotation = Vector3(1.15, -a + PI / 2, 0)
		fr.rotation_order = EULER_ORDER_YXZ
		grp.add_child(fr)
	pole_groups.append({"pos": base, "mats": [bark, leaf], "fade": 1.0, "node": grp})

# ------------------------------------------------------------------ per frame
func update_phase(s: SimState, delta: float) -> void:
	phase_t += delta
	var ph := s.stage_phase
	var storm := ph == Stage.PH_SHIP or ph == Stage.PH_SINK
	if ph != shown:
		shown = ph
		dock.position = Vector3.ZERO
		dock.rotation = Vector3.ZERO
	dock.visible = storm
	deck.visible = ph == Stage.PH_ISLAND
	rain.emitting = storm
	sea_mat.set_shader_parameter("t", phase_t)
	sea_mat.set_shader_parameter("storm", 1.0 if storm else 0.15)
	sea_mat.set_shader_parameter("toon", 1.0 if cartoon else 0.0)
	sea.position.y = -1.6 if storm else -0.9
	# weather: the storm clears once everyone is ashore
	var target_sun := 0.9 if storm else 1.25
	sun.light_energy = lerpf(sun.light_energy, target_sun, 1.0 - exp(-delta * 1.5))
	# (cartoon storm: still grey and wet, but thin enough that the deck and the fighters keep their colour;
	# it was 0.8 / 0.85 / 0.006 and the whole ship looked washed out)
	env.adjustment_saturation = lerpf(env.adjustment_saturation, (0.98 if storm else 1.1) if cartoon else (0.6 if storm else 1.05), 1.0 - exp(-delta * 1.5))
	env.adjustment_brightness = lerpf(env.adjustment_brightness, (0.95 if cartoon else 0.85) if storm else 1.0, 1.0 - exp(-delta * 1.5))
	env.fog_density = lerpf(env.fog_density, (0.0026 if storm else 0.0008) if cartoon else (0.012 if storm else 0.002), 1.0 - exp(-delta * 1.5))
	# (cartoon: the haze is sea-coloured in the storm; the look's near-white haze turned the far sea into a blank
	# white sheet beside the ship)
	if cartoon: env.fog_light_color = env.fog_light_color.lerp(STORM_HAZE if storm else Color(0.85, 0.92, 1.0), 1.0 - exp(-delta * 1.5))
	if env.sky.sky_material is PanoramaSkyMaterial:
		(env.sky.sky_material as PanoramaSkyMaterial).energy_multiplier = lerpf((env.sky.sky_material as PanoramaSkyMaterial).energy_multiplier, 0.5 if storm else 1.1, 1.0 - exp(-delta * 1.5))
	elif env.sky.sky_material is ShaderMaterial:
		# (only touch the sky while it's changing: every change re-renders its lighting)
		var sm := env.sky.sky_material as ShaderMaterial
		for pv in [["energy", 0.72 if storm else 1.0], ["cloud_cover", 0.75 if storm else 0.36]]:
			var v = sm.get_shader_parameter(pv[0])
			var cur: float = 1.0 if v == null else float(v)
			if absf(cur - pv[1]) > 0.005: sm.set_shader_parameter(pv[0], lerpf(cur, pv[1], 1.0 - exp(-delta * 1.5)))
	# lightning
	if storm:
		flash = maxf(flash - delta * (4.0 if not GameConfig.calm_flash else 1.5), 0.0)   # (REDUCE FLASHING: a dim, slow glow)
		if flash_rng.randf() < delta * 0.25: flash = 1.0
		# (cartoon: a flicker, not a whiteout. At 3.0 the bright look's whole screen went white every few seconds
		# and the fight couldn't be read through it)
		sun.light_energy += flash * (0.8 if cartoon else 3.0) * GameConfig.flash_k()
	# the wave
	var ws := Stage.wave_state(s)
	var dir := float(Stage.wave_dir(s))
	var tw := s.stage_timer % Stage.WAVE_EVERY
	wave_wall.visible = ws > 0
	spray.emitting = ws == 2
	if ws == 1:
		var k := float(tw - (Stage.WAVE_EVERY - Stage.WAVE_ON - Stage.WAVE_WARN)) / Stage.WAVE_WARN
		var hgt := lerpf(0.2, 3.2, k)
		wave_wall.scale = Vector3(1.2, hgt, 1)
		wave_wall.position = Vector3(-dir * 8.6, hgt / 2 - 0.5, 0)
		wave_mat.albedo_color.a = 0.55
	elif ws == 2:
		var k2 := float(tw - (Stage.WAVE_EVERY - Stage.WAVE_ON)) / Stage.WAVE_ON
		var front := lerpf(-8.0, 8.6, k2) * dir
		var hgt2 := lerpf(1.6, 0.35, k2)
		wave_wall.scale = Vector3(2.4, hgt2, 1)
		wave_wall.position = Vector3(front - dir * 1.0, hgt2 / 2, 0)
		wave_mat.albedo_color.a = lerpf(0.6, 0.25, k2)
		spray.position = Vector3(front, 0.3, 0)
	# breaking up on the reef: shudder, list and settle
	if ph == Stage.PH_SINK:
		var kk := float(s.stage_timer) / Stage.SINK_TIME
		dock.rotation = Vector3(0.05 * kk, 0, -0.08 * kk)
		dock.position = Vector3(sin(phase_t * 40.0) * 0.06, -0.5 * kk * kk, 0)

func shake(s: SimState) -> float:
	if s.stage_phase == Stage.PH_SINK: return 0.12 + 0.2 * float(s.stage_timer) / Stage.SINK_TIME
	if s.stage_phase == Stage.PH_ISLAND and s.stage_timer > 30 and s.stage_timer < 42: return 0.15
	if Stage.wave_state(s) == 2: return 0.05
	return 0.0
