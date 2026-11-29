## Clobberstone's bright cartoon look (art/cartoon/stages), applied to every stage once it's built:
## a sunny painted sky with chunky clouds, clean daylight, livelier colours, and the flat "toon"
## stage textures (tools/make_toon_textures.py) in place of the gritty realistic ones.
## Visual only. Launch with --no-cartoon to see the old look.
class_name CartoonLook

## Per stage: sky top, sky horizon, below-horizon colour, cloud cover 0..1, sea of clouds below?
const SKIES := {
	0: [Color(0.18, 0.48, 0.95), Color(0.72, 0.9, 1.0), Color(0.9, 0.95, 1.0), 0.42, true],   # Skyhook Dock
	1: [Color(0.2, 0.5, 0.92), Color(0.78, 0.9, 1.0), Color(0.62, 0.66, 0.72), 0.35, false],  # Gearworks Foundry
	2: [Color(0.2, 0.52, 0.95), Color(0.75, 0.9, 1.0), Color(0.55, 0.6, 0.55), 0.38, false],  # Clocktower Square
	3: [Color(0.22, 0.52, 0.92), Color(0.76, 0.9, 1.0), Color(0.3, 0.55, 0.75), 0.4, false],  # Rivetworks Depot
	4: [Color(0.12, 0.5, 0.95), Color(0.7, 0.9, 1.0), Color(0.1, 0.45, 0.75), 0.36, false],   # Stormbreak Galleon
	5: [Color(0.15, 0.48, 0.95), Color(0.85, 0.92, 1.0), Color(0.86, 0.72, 0.5), 0.22, false],# Sunscorch Ruins
	6: [Color(0.25, 0.55, 0.95), Color(0.85, 0.93, 1.0), Color(0.9, 0.94, 1.0), 0.3, false],  # Frostpeak Observatory
	7: [Color(0.18, 0.5, 0.98), Color(0.75, 0.9, 1.0), Color(0.2, 0.55, 0.85), 0.4, false],   # Clawtrap Arcade
	8: [Color(0.28, 0.45, 0.9), Color(1.0, 0.8, 0.58), Color(0.42, 0.56, 0.3), 0.3, false],   # Rail Runner (sunset)
	9: [Color(0.04, 0.05, 0.2), Color(0.1, 0.1, 0.34), Color(0.07, 0.07, 0.24), 0.15, false],  # Hollowmoor Manor (night)
	10: [Color(0.2, 0.55, 0.95), Color(0.95, 0.94, 0.82), Color(0.62, 0.78, 0.72), 0.3, false], # Canopy Village (a sunny morning; misty valley)
	11: [Color(0.42, 0.3, 0.62), Color(1.0, 0.6, 0.32), Color(0.5, 0.34, 0.3), 0.32, false],   # Scrapjaw Yard (sunset)
	12: [Color(0.1, 0.42, 0.66), Color(0.24, 0.66, 0.78), Color(0.05, 0.28, 0.42), 0.0, false],   # Tidewater Aquarium (under the sea: no clouds)
}
## Undersea stages: they keep their own lights (sunbeams down through the water, a cool fill) instead of the sunny ones,
## and get a blue-green ambient and a deep blue haze: [ambient colour, ambient energy, fog colour].
const UNDERWATER := {
	12: [Color(0.5, 0.78, 0.86), 0.55, Color(0.1, 0.4, 0.6)],
}
## Sunset stages: they keep their own low, orange sun (long shadows) instead of the high white one, and get a warm
## haze: [fog colour].
const SUNSET := {
	11: [Color(1.0, 0.7, 0.48)],
}
## Night stages: they keep their own lights (a moon, candles) instead of the sunny ones, and get a dim coloured
## ambient and a dark fog in place of the daylight haze: [ambient colour, ambient energy, fog colour].
const NIGHT := {
	9: [Color(0.42, 0.4, 0.64), 0.85, Color(0.16, 0.14, 0.34)],
}

## Stage materials (by their key in the stage's `mats`) that change colour for the cartoon look:
## the gloomy industrial ones become the concept art's red brick and blue machinery.
const RECOLOR := {
	"brick": Color(0.78, 0.36, 0.24), "depot_brick": Color(0.78, 0.36, 0.24),
	"iron": Color(0.24, 0.38, 0.66), "seam": Color(0.25, 0.28, 0.36), "grate": Color(0.22, 0.26, 0.34),
	"vent_ring": Color(0.95, 0.75, 0.2), "ingot": Color(0.33, 0.39, 0.52),   # (ingots were 0.62 0.64 0.68: blown out to white in the sun)
	"depot_door": Color(0.25, 0.5, 0.64), "depot_roof": Color(0.32, 0.48, 0.42), "belt_pit": Color(0.14, 0.14, 0.18),
}
## Hand-painted materials that get a tint over their painting (StageSkyhook._painted applies it). Sunscorch Ruins' four paintings are all the same
## sand colour, so its floor, walls, columns and the desert ran together: the paving goes terracotta, the columns
## pale and cool, the desert a deeper gold, and the walls keep the painting's own cream.
const PAINT_TINT := {
	"ruins_pave": Color(0.94, 0.7, 0.6), "ruins_column": Color(0.84, 0.92, 1.0), "ruins_sand": Color(1.0, 0.88, 0.66),
}
## ...and ones that get a different texture: [texture base, tint, metallic]
const RETEXTURE := {
	"foundry_floor": ["res://assets/stage/clock/slab", Color(0.6, 0.65, 0.74), 0.0],
}

const SKY_SHADER := """
shader_type sky;
uniform vec3 top_color : source_color;
uniform vec3 horizon_color : source_color;
uniform vec3 below_color : source_color;
uniform float cloud_cover = 0.4;
uniform float cloud_floor = 0.0;
uniform float energy = 1.0;
// a painted horizon (assets/stage/painted/sky_<id>.png), repeated round the sky, between two elevations.
// The fight camera looks ~44 deg down (its top edge ~20 deg below the horizon), so the painting sits low:
// its horizon line about 24 deg below, the land and sea spread out under the floating arena.
uniform sampler2D pano : source_color, filter_linear_mipmap, repeat_enable;
uniform float use_pano = 0.0;
uniform float pano_lo = -0.82;
uniform float pano_hi = 0.08;
uniform float pano_repeat = 3.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int k = 0; k < 5; k++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}
// chunky cartoon clouds: a hard-ish edge, a bright top and a soft lilac underside
vec3 clouds(vec3 col, vec2 uv, float cover, float fade) {
	float n = fbm(uv);
	float c = smoothstep(1.0 - cover, 1.0 - cover + 0.05, n) * fade;
	float lit = smoothstep(0.0, 0.12, fbm(uv + vec2(0.05, 0.08)) - n + 0.06);
	vec3 cc = mix(vec3(0.78, 0.8, 0.95), vec3(1.0), lit);
	return mix(col, cc, c);
}
vec3 painted(vec3 col, vec3 d) {
	if (use_pano < 0.5) return col;
	float el = asin(clamp(d.y, -1.0, 1.0));
	float v = (el - pano_lo) / (pano_hi - pano_lo);
	if (v <= 0.0 || v >= 1.0) return col;
	float u = fract((atan(d.x, -d.z) / 6.2831853 + 0.5) * pano_repeat);
	vec3 p = texture(pano, vec2(u, 1.0 - v)).rgb;
	float a = smoothstep(0.0, 0.1, v) * (1.0 - smoothstep(0.72, 0.98, v));
	return mix(col, p, a);
}
void sky() {
	vec3 d = EYEDIR;
	if (d.y >= 0.0) {
		vec3 col = mix(horizon_color, top_color, pow(clamp(d.y, 0.0, 1.0), 0.55));
		vec2 uv = d.xz / (d.y + 0.12) * 1.6;
		col = clouds(col, uv, cloud_cover, smoothstep(0.0, 0.18, d.y));
		// the sun: a soft white disc with a warm glow
		float s = dot(d, normalize(-LIGHT0_DIRECTION));
		col += vec3(1.0, 0.95, 0.8) * (smoothstep(0.9975, 0.999, s) * 1.5 + pow(max(s, 0.0), 60.0) * 0.25);
		COLOR = painted(col, d) * energy;
	} else {
		vec3 col = mix(horizon_color, below_color, clamp(-d.y * 4.0, 0.0, 1.0));
		if (cloud_floor > 0.5) {
			// a sea of puffy white clouds far below (Skyhook Dock)
			vec2 uv = d.xz / (-d.y + 0.05) * 1.2;
			float n = fbm(uv);
			float puff = smoothstep(0.38, 0.62, n);
			float puff2 = smoothstep(0.5, 0.56, n);
			vec3 gap = mix(vec3(0.42, 0.66, 0.96), vec3(0.78, 0.84, 0.98), puff);
			col = mix(gap, vec3(1.0), puff2);
			col = mix(horizon_color, col, smoothstep(0.0, 0.06, -d.y));
		}
		COLOR = painted(col, d) * energy;
	}
}
"""

static func apply(stage: Node3D, id: int) -> void:
	var env: Environment = null
	var suns: Array = []
	for c in stage.get_children():
		if c is WorldEnvironment: env = c.environment
		elif c is DirectionalLight3D: suns.append(c)
	if env != null: _environment(env, id)
	if "cartoon" in stage: stage.set("cartoon", true)
	if not NIGHT.has(id) and not SUNSET.has(id) and not UNDERWATER.has(id): _lights(suns)
	var mats: Dictionary = stage.get("mats") if "mats" in stage else {}
	for k in mats:
		var m = mats[k]
		if not m is StandardMaterial3D: continue
		if m.has_meta("painted"): continue   # wears its own hand-painted texture (StageSkyhook._painted)
		if RECOLOR.has(k): m.albedo_color = RECOLOR[k]
		if RETEXTURE.has(k):
			var r: Array = RETEXTURE[k]
			m.albedo_texture = load(r[0] + "_albedo.png")
			m.normal_texture = load(r[0] + "_normal.png")
			m.albedo_color = r[1]
			m.metallic = r[2]
	var seen := {}
	_materials(stage, seen)
	_darken_ground(stage, Transform3D.IDENTITY, {})
	Gfx.apply_stage(stage)

static func sky_material(id: int) -> ShaderMaterial:
	var cfg: Array = SKIES.get(id, SKIES[2])
	var sh := Shader.new()
	sh.code = SKY_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("top_color", cfg[0])
	m.set_shader_parameter("horizon_color", cfg[1])
	m.set_shader_parameter("below_color", cfg[2])
	m.set_shader_parameter("cloud_cover", cfg[3])
	m.set_shader_parameter("cloud_floor", 1.0 if cfg[4] else 0.0)
	m.set_shader_parameter("energy", 1.0)
	var pano := "res://assets/stage/painted/sky_%d.png" % id
	if ResourceLoader.exists(pano):
		m.set_shader_parameter("pano", load(pano))
		m.set_shader_parameter("use_pano", 1.0)
	return m

static func _environment(e: Environment, id: int) -> void:
	var sky := Sky.new()
	sky.sky_material = sky_material(id)
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 0.95
	e.ssao_intensity = minf(e.ssao_intensity, 0.6)
	e.ssil_enabled = false
	e.glow_hdr_threshold = maxf(e.glow_hdr_threshold, 1.2)
	e.glow_intensity = minf(e.glow_intensity, 0.25)   # glow haze washes the colours out
	e.fog_aerial_perspective = minf(e.fog_aerial_perspective, 0.1)
	e.fog_light_color = Color(0.85, 0.92, 1.0)
	e.fog_density = e.fog_density * 0.4
	if ResourceLoader.exists("res://assets/stage/painted/sky_%d.png" % id):
		e.fog_sky_affect = 0.15   # keep the painted horizon clear of the haze
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.1   # (was 1.3: the stages out-shouted the fighters)
	e.adjustment_contrast = 1.06
	e.adjustment_brightness = 1.0
	if NIGHT.has(id):   # moonlight and candles: a dim coloured ambient, a dark fog
		var nt: Array = NIGHT[id]
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = nt[0]
		e.ambient_light_energy = nt[1]
		e.fog_light_color = nt[2]
	if SUNSET.has(id): e.fog_light_color = SUNSET[id][0]
	if UNDERWATER.has(id):   # sunbeams through the sea: a blue-green ambient, a deep blue haze
		var uw: Array = UNDERWATER[id]
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = uw[0]
		e.ambient_light_energy = uw[1]
		e.fog_light_color = uw[2]

static func _lights(suns: Array) -> void:
	for k in suns.size():
		var l: DirectionalLight3D = suns[k]
		if k == 0:
			# the sun: high, clean, warm-white
			l.light_color = Color(1.0, 0.96, 0.88)
			l.light_energy = 1.25
			l.rotation_degrees.x = minf(l.rotation_degrees.x, -48.0)
			l.shadow_opacity = 0.75   # soft-ish shadows, not black holes
		else:
			l.light_color = Color(0.75, 0.85, 1.0)
			l.light_energy = 0.55

static func _materials(n: Node, seen: Dictionary) -> void:
	if n is GeometryInstance3D:
		var g := n as GeometryInstance3D
		if g.material_override is StandardMaterial3D: _toon(g.material_override, seen)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			for i in mi.get_surface_override_material_count():
				var m := mi.get_surface_override_material(i)
				if m is StandardMaterial3D: _toon(m, seen)
	for c in n.get_children(): _materials(c, seen)

## Floors and other big flat ground pieces a shade darker, so the fighters standing on them stand out:
## GROUND_DARKEN for plain / toon materials, GROUND_DARKEN_PAINTED for hand-painted ones. A mesh counts as ground
## when its footprint (in stage space) is at least GROUND_MIN_SIZE m both ways, it's flat-ish and its top is near
## arena level. Each material is darkened once ever (meta "ground_dark"), even if a cached one comes back.
const GROUND_DARKEN := 0.87
const GROUND_DARKEN_PAINTED := 0.89
const GROUND_MIN_SIZE := 5.0

static func _darken_ground(n: Node, xf: Transform3D, seen: Dictionary) -> void:
	var here := xf
	if n is Node3D: here = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			var box: AABB = here * mi.get_aabb()
			var flat := box.size.y < maxf(box.size.x, box.size.z) * 0.5
			var top := box.end.y
			if box.size.x >= GROUND_MIN_SIZE and box.size.z >= GROUND_MIN_SIZE and flat and top > -4.0 and top < 1.5:
				for i in mi.mesh.get_surface_count():
					var m: Material = mi.get_active_material(i)
					if m is StandardMaterial3D: _darken(m as StandardMaterial3D, seen)
	for c in n.get_children(): _darken_ground(c, here, seen)

static func _darken(m: StandardMaterial3D, seen: Dictionary) -> void:
	var key := m.get_instance_id()
	if seen.has(key) or m.has_meta("ground_dark"): return
	seen[key] = true
	m.set_meta("ground_dark", true)
	var k: float = GROUND_DARKEN_PAINTED if m.has_meta("painted") else GROUND_DARKEN
	var c := m.albedo_color
	m.albedo_color = Color(c.r * k, c.g * k, c.b * k, c.a)

static func _toon(m: StandardMaterial3D, seen: Dictionary) -> void:
	var key := m.get_instance_id()
	if seen.has(key): return
	seen[key] = true
	if m.has_meta("painted"): return
	var swapped := false
	if m.albedo_texture != null:
		var p := m.albedo_texture.resource_path
		if p.ends_with("_albedo.png"):
			var tp := p.trim_suffix(".png") + "_toon.png"
			if ResourceLoader.exists(tp):
				m.albedo_texture = load(tp)
				var np := p.trim_suffix("_albedo.png") + "_normal_toon.png"
				if ResourceLoader.exists(np): m.normal_texture = load(np)
				m.normal_scale = 0.8
				m.roughness_texture = null
				m.roughness = 0.88
				m.metallic_specular = 0.25
				m.metallic = m.metallic * 0.35
				var a := m.albedo_color.a
				m.albedo_color = m.albedo_color.lerp(Color.WHITE, 0.12)   # tints were made for darker photos
				m.albedo_color.a = a
				swapped = true
	if not swapped:
		# plain colours: livelier and a bit lighter; metals less mirror-dark (there's little to reflect)
		var c := m.albedo_color
		var v := lerpf(c.v, sqrt(c.v), 0.15)
		var s := minf(c.s * 1.2, 1.0)
		m.albedo_color = Color.from_hsv(c.h, s, v, c.a)
		m.metallic = m.metallic * 0.5
		m.roughness = maxf(m.roughness, 0.35)
	m.normal_scale = minf(m.normal_scale, 0.8) if m.normal_enabled else m.normal_scale
