## Real character model driven by the simulation.
##
## Loads assets/characters/<id>/model.glb (rigged) plus the shared animation clips in
## assets/anims/*.glb, and poses the skeleton every frame from sim state. Animation time is
## derived from the fighter's state frame, never from wall-clock, so an attack's impact pose
## always lands exactly on its first active frame, and replays/rollbacks look identical.
class_name ModelFighterView
extends Node3D

const CHAR_DIR := "res://assets/characters/%s/"
const ANIM_DIR := "res://assets/anims/"
## clip name -> settings. "impact" = fraction of the clip where the blow lands.
const CLIPS := {
	"idle":      {"file": "idle.glb", "loop": true},
	"run":       {"file": "run.glb", "loop": true},
	"jump":      {"file": "jump.glb"},
	"punch1":    {"file": "punch1.glb", "impact": 0.38},
	"punch2":    {"file": "punch2.glb", "impact": 0.40},
	"punch3":    {"file": "punch3.glb", "impact": 0.42},
	"kick":      {"file": "kick.glb", "impact": 0.45},
	"air_attack":{"file": "air_attack.glb", "impact": 0.45},
	"hit":       {"file": "hit.glb"},
	"knockdown": {"file": "knockdown.glb"},
	# second set (2026-11-25, tools/hf/make_anim.sh); a clip that isn't installed is skipped and its uses fall back
	"victory":   {"file": "victory.glb", "start": 0.12, "end": 0.8},   # (a 9 s cheer: the lively middle, back and forth)
	# start / impact / end are fractions of the clip, measured with tests/anim_sheet.gd (its HAND line: the right
	# hand's reach and height through the clip); the part before start and after end isn't played
	"taunt":     {"file": "taunt.glb", "start": 0.40, "end": 0.70},              # chest pound (the pounding part)
	"slash":     {"file": "slash.glb", "start": 0.13, "impact": 0.37, "end": 0.52},   # one-handed slash across
	"smash":     {"file": "smash.glb", "start": 0.30, "impact": 0.85, "end": 1.0},    # two-handed overhead slam
	"throw":     {"file": "throw.glb", "start": 0.10, "impact": 0.23, "end": 0.40},   # judo throw: the grab and heave
	"toss":      {"file": "toss.glb", "start": 0.36, "impact": 0.50, "end": 0.62},    # (bend, pick up, then:) overhand throw
}
## Better clips for some moves when they are installed (else MOVE_CLIP's stand-in is used).
const MOVE_CLIP_NEW := {
	"sword1": "slash", "sword2": "slash", "sword3": "smash", "umbrella": "slash",
	"hammer": "smash", "spear2": "smash",
	"toss": "toss", "throw": "throw",
}
## A move that uses another part of its clip than the clip's own start / impact / end.
const MOVE_WINDOW := {
	"sword2": [0.46, 0.63, 0.90],   # the slash clip's second half: a rising backhand
}
## which clip each move uses (moves not listed fall back by prefix)
const MOVE_CLIP := {
	"p1": "punch1", "p2": "punch2", "p3": "punch3", "k1": "kick",
	"dash_p": "punch3", "dash_k": "kick", "air_p": "air_attack", "air_k": "air_attack",
	"throw": "punch3", "pc_p1": "punch1", "pc_p2": "punch3", "pc_k1": "kick",
	"fusion1": "punch3", "fusion2": "kick", "sp1": "air_attack", "sp2": "punch3", "coop": "kick",
	"sword1": "punch1", "sword2": "punch2", "sword3": "punch3",
	"shoot": "punch1", "toss": "punch2", "grab": "punch1",
	"hammer": "punch3", "spear1": "punch1", "spear2": "punch3", "umbrella": "punch2",
	"shield_bash": "punch2", "shotgun": "punch1", "rocket": "punch1",
	"drive": "punch2", "drive_air": "air_attack",
}

var char_id := 0
var slot := 0
var def: Dictionary
var model: Node3D
var player: AnimationPlayer
var skel: Skeleton3D
var meshes: Array[MeshInstance3D] = []
var clip_len := {}
var have := {}
var overlay: StandardMaterial3D
var _overlay_on := false   # overlay attached to the meshes (only while it glows: otherwise every mesh draws twice)
var ring: MeshInstance3D
var blob: MeshInstance3D           # contact shadow (FighterView.make_blob), on the surface below the fighter
var ground_y: float = FighterView.NO_GROUND   # world height of that surface (from the sim state in push_state)
var prev_pos := Vector3.ZERO
var cur_pos := Vector3.ZERO
var flash := 0.0
var base_scale := 1.0
var base_y := 0.0
var current := ""
var aura: PcAura
var last_t := 0.0
## Heads up: the fight camera looks down at ~44 deg, so a fighter looking straight ahead shows the top of its head.
## The neck and head are tipped back by this much in total (degrees) so the faces turn toward the camera;
## not while knocked down. Portraits (Portrait3D) use less, their cameras are near eye level.
var head_lift := 24.0
## Two rigs when the fighter has its own Power Change model (assets/characters/<id>/model_pc.glb):
## [normal, power]. Each is {model, player, skel, meshes, scale, y}. `model` / `player` / `skel` / `meshes` /
## `base_scale` / `base_y` always point at the rig in use, so the posing code works on either.
var rigs: Array = []
var rig_on := 0

## Ink outline (inverted hull, Gfx Balanced and up): every surface material of both rigs gets a per-fighter copy
## whose next_pass is `outline_mat`, drawn back faces only and pushed out along the normal in screen space, so the
## line is OUTLINE_PX pixels at 1080p whatever the distance (scaled with the viewport height, at least 1 px).
## Being on the surface's own material chain it is skinned like the mesh. Colour: OUTLINE_INK with a touch of the
## player colour (OUTLINE_TINT). RIM_* is a soft rim light added to the same copies.
const OUTLINE_PX := 2.5
const OUTLINE_INK := Color(0.035, 0.03, 0.05)
const OUTLINE_TINT := 0.22
const RIM_AMOUNT := 0.3
const RIM_TINT := 0.45
const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, shadows_disabled, fog_disabled;
uniform vec3 ink : source_color = vec3(0.035, 0.03, 0.05);
uniform float width_px = 2.5;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	// shadow maps: draw nothing (all corners outside the clip box), the mesh itself already casts
	if (distance(INV_VIEW_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) > 0.001) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 n = MODELVIEW_NORMAL_MATRIX * NORMAL;
		// the normal's direction on screen, in pixels (so the push is round, not stretched by the aspect)
		vec2 d = (PROJECTION_MATRIX * vec4(n, 0.0)).xy * VIEWPORT_SIZE;
		float l = length(d);
		d = l > 1e-6 ? d / l : vec2(0.0);
		float px = max(width_px * VIEWPORT_SIZE.y / 1080.0, 1.0);
		clip.xy += d * (2.0 * px / VIEWPORT_SIZE) * clip.w;
		POSITION = clip;
	}
}
void fragment() {
	ALBEDO = ink;
}
"""
static var _outline_shader: Shader
var outline_mat: ShaderMaterial
## X-ray: where something in the stage (a wall, a catwalk, a column) hides part of this fighter, that part is drawn
## through it as a flat silhouette in the player's colour (all graphics levels). Godot's own stencil X-Ray on this
## fighter's copy of every surface material: XRAY_ALPHA is the silhouette's opacity.
const XRAY_ALPHA := 0.6
var xray_col := Color.WHITE
var want_xray := true      # (Portrait3D turns it off: nothing stands in front of a HUD portrait)
var _pass_head: Material   # pass appended to every surface's chain: the ink outline (Balanced+), or none
## Retargeted clip libraries per model file: every fighter's 10 clips are fitted to its rig once per run,
## not once per fighter view (the menu, rematches and mirror matches reuse them).
static var _lib_cache := {}
## Load timing (ms, summed over all views since reset_timers()): tests/frame_bench.gd reports these.
static var t_scene_ms := 0.0
static var t_clips_ms := 0.0
static var t_views := 0
static func reset_timers() -> void:
	t_scene_ms = 0.0; t_clips_ms = 0.0; t_views = 0

## Model scenes kept loaded between fights, and loads started early on background threads (the menu calls
## preload_fighters() as soon as fighters are picked, so the arena mostly finds them ready). Keeps the last
## SCENE_CACHE_MAX models.
const SCENE_CACHE_MAX := 24
static var _scene_cache := {}
static var _scene_order: Array = []

static func preload_fighters(ids: Array, with_pc := true) -> void:
	for cid in ids:
		if cid < 0 or cid >= FighterDB.defs.size(): continue
		var base: String = CHAR_DIR % FighterDB.model_id(FighterDB.defs[cid])
		for f in (["model.glb", "model_pc.glb"] if with_pc else ["model.glb"]):
			var path: String = base + f
			if _scene_cache.has(path) or not ResourceLoader.exists(path): continue
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				ResourceLoader.load_threaded_request(path, "", true)

## True when the fighter's model(s) can be built without waiting on the disk (loaded, or finished loading).
static func is_ready(cid: int, with_pc := true) -> bool:
	var base: String = CHAR_DIR % FighterDB.model_id(FighterDB.defs[cid])
	for f in (["model.glb", "model_pc.glb"] if with_pc else ["model.glb"]):
		var path: String = base + f
		if _scene_cache.has(path) or not ResourceLoader.exists(path): continue
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED: return false
	return true

static func _scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		# (used again: to the back of the line, so the models in use are the last to go. It was first in, first out:
		# with all 26 model files seen, the oldest went even if it was P1's fighter, and was read from disk again)
		_scene_order.erase(path)
		_scene_order.append(path)
		return _scene_cache[path]
	var ps: PackedScene = null
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS or st == ResourceLoader.THREAD_LOAD_LOADED:
		ps = ResourceLoader.load_threaded_get(path)   # waits if it's still loading
	if ps == null: ps = load(path)
	_scene_cache[path] = ps
	_scene_order.append(path)
	while _scene_order.size() > SCENE_CACHE_MAX:
		_scene_cache.erase(_scene_order.pop_front())
	return ps

static func has_model(id: String) -> bool:
	return ResourceLoader.exists((CHAR_DIR % id) + "model.glb")

## costume 1 = the alternate colours (model_alt.jpg), used when two players pick the same fighter.
## with_power = false skips the fighter's own Power Change model (menus never show it).
func setup(p_char: int, p_slot: int, costume := 0, with_power := true) -> void:
	char_id = p_char
	slot = p_slot
	def = FighterDB.defs[char_id]
	_heavy = str((def.get("graybox", {}) as Dictionary).get("build", "")) == "heavy"
	var base: String = CHAR_DIR % FighterDB.model_id(def)
	t_views += 1
	_build_rig(base + "model.glb")
	if costume > 0: _apply_costume(costume)
	if with_power and ResourceLoader.exists(base + "model_pc.glb"):
		_build_rig(base + "model_pc.glb")   # its own transformed model: no recoloured look needed
	else:
		_use_rig(0)
		_prepare_power_look()
	_use_rig(0)
	# overlay used for hit flash and the Power Change glow; attached by _set_glow only while it shows
	overlay = StandardMaterial3D.new()
	overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	overlay.albedo_color = Color(0, 0, 0)
	_overlay_on = false
	aura = PcAura.new()
	add_child(aura)
	aura.setup(def.get("pc_style", "storm"), Color(def.get("pc_color", "#ffffff")), def["hurt_height"] / 1000.0)
	# player-colored ring
	ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	var r: float = def["hurt_radius"] / 1000.0
	tor.inner_radius = r * 1.05
	tor.outer_radius = r * 1.3
	ring.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.emission_enabled = true
	rm.emission = FighterView.player_color(slot)
	rm.emission_energy_multiplier = 1.8
	rm.albedo_color = FighterView.player_color(slot)
	ring.material_override = rm
	ring.position.y = 0.03
	add_child(ring)
	# soft contact shadow on the floor / platform under the fighter (placed in pose())
	blob = FighterView.make_blob()
	add_child(blob)
	_add_outlines()

## The ink outline + rim light (see OUTLINE_SHADER). Surface materials may be shared with other views and the
## cached scenes, so each surface gets this fighter's own copy; the Power Change look's copies are fixed up too.
func _add_outlines() -> void:
	var c: Color = FighterView.player_color(slot)
	xray_col = Color(c.r, c.g, c.b, XRAY_ALPHA)
	_pass_head = null
	if Gfx.detail():
		if _outline_shader == null:
			_outline_shader = Shader.new()
			_outline_shader.code = OUTLINE_SHADER
		outline_mat = ShaderMaterial.new()
		outline_mat.shader = _outline_shader
		var ink := OUTLINE_INK.lerp(Color(c.r * 0.45, c.g * 0.45, c.b * 0.45), OUTLINE_TINT)
		outline_mat.set_shader_parameter("ink", Vector3(ink.r, ink.g, ink.b))
		outline_mat.set_shader_parameter("width_px", OUTLINE_PX)
		_pass_head = outline_mat
	if _pass_head == null and not want_xray: return
	_chain_passes()

func _xray(m: Material) -> void:
	if not want_xray or not (m is BaseMaterial3D): return
	var bm := m as BaseMaterial3D
	bm.stencil_mode = BaseMaterial3D.STENCIL_MODE_XRAY
	bm.stencil_color = xray_col

## Every surface of both rigs gets this fighter's own copy of its material with _pass_head at the end of its chain.
func _chain_passes() -> void:
	var done := {}   # original material -> this fighter's outlined copy (a material reused across surfaces is copied once)
	for rg in rigs:
		for m in rg["meshes"]:
			var mi := m as MeshInstance3D
			if mi.mesh == null: continue
			for i in mi.mesh.get_surface_count():
				var mat: Material = mi.get_active_material(i)
				if mat == null: continue
				var key := mat.get_instance_id()
				if not done.has(key): done[key] = _outlined(mat)
				mi.set_surface_override_material(i, done[key])
	# the power look swaps surface overrides: its "normal" entries must be the outlined copies now in place
	for e in normal_mats:
		e[2] = (e[0] as MeshInstance3D).get_surface_override_material(e[1])
	for e in power_mats:
		var pm: StandardMaterial3D = e[2]
		if Gfx.detail(): _rim(pm)
		_xray(pm)
		if pm.next_pass == null and _pass_head != null: pm.next_pass = _pass_head

func _outlined(mat: Material) -> Material:
	var cp: Material = mat.duplicate()
	if cp is BaseMaterial3D and Gfx.detail(): _rim(cp as BaseMaterial3D)
	_xray(cp)
	if _pass_head == null: return cp
	# end of the copy's pass chain (a material that already has passes keeps them, copied so the original is untouched)
	var last: Material = cp
	while last.next_pass != null:
		last.next_pass = last.next_pass.duplicate()
		last = last.next_pass
	last.next_pass = _pass_head
	return cp

func _rim(m: BaseMaterial3D) -> void:
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED: return
	m.rim_enabled = true
	m.rim = RIM_AMOUNT
	m.rim_tint = RIM_TINT

## Load one model as a rig: skeleton, meshes, fitted to the hurt capsule, with the shared clips retargeted onto it.
func _build_rig(path: String) -> void:
	var t0 := Time.get_ticks_usec()
	var ps: PackedScene = _scene(path)
	model = ps.instantiate()
	add_child(model)
	skel = _find(model, "Skeleton3D") as Skeleton3D
	player = _find(model, "AnimationPlayer") as AnimationPlayer
	if player == null:
		player = AnimationPlayer.new()
		model.add_child(player)
	meshes = []
	_collect_meshes(model)
	_fit_to_hurtbox()
	t_scene_ms += (Time.get_ticks_usec() - t0) / 1000.0
	t0 = Time.get_ticks_usec()
	_load_clips(path)
	t_clips_ms += (Time.get_ticks_usec() - t0) / 1000.0
	model.visible = rigs.is_empty()
	rigs.append({"model": model, "player": player, "skel": skel, "meshes": meshes, "scale": base_scale, "y": base_y})

func _use_rig(i: int) -> void:
	i = clampi(i, 0, rigs.size() - 1)
	var r: Dictionary = rigs[i]
	model = r["model"]; player = r["player"]; skel = r["skel"]; meshes = r["meshes"]
	base_scale = r["scale"]; base_y = r["y"]
	for k in rigs.size(): rigs[k]["model"].visible = k == i
	if i != rig_on: current = ""   # the other rig's player hasn't started a clip yet
	rig_on = i

## The Power Change look (model_power.jpg / model_power_emit.jpg from tools/make_alt_skins.py):
## materials made once, swapped in while Power Changed.
var normal_mats: Array = []   # [mesh, surface, material]
var power_mats: Array = []
var power_on := false

func _prepare_power_look() -> void:
	var base: String = CHAR_DIR % FighterDB.model_id(def)
	if not ResourceLoader.exists(base + "model_power.jpg"): return
	var alb: Texture2D = load(base + "model_power.jpg")
	var emit: Texture2D = load(base + "model_power_emit.jpg") if ResourceLoader.exists(base + "model_power_emit.jpg") else null
	for m in meshes:
		for i in m.mesh.get_surface_count():
			var mat := m.get_active_material(i)
			if not mat is StandardMaterial3D: continue
			var pm: StandardMaterial3D = mat.duplicate()
			pm.albedo_texture = alb
			if emit != null:
				pm.emission_enabled = true
				pm.emission_texture = emit
				pm.emission = Color(0, 0, 0)   # (ADD operator: the glow comes from the texture alone)
				pm.emission_energy_multiplier = 1.2
			normal_mats.append([m, i, m.get_surface_override_material(i)])
			power_mats.append([m, i, pm])

func _set_power_look(on: bool) -> void:
	if on == power_on or power_mats.is_empty(): return
	power_on = on
	for e in (power_mats if on else normal_mats):
		e[0].set_surface_override_material(e[1], e[2])

func _apply_costume(costume := 1) -> void:
	var path: String = (CHAR_DIR % FighterDB.model_id(def)) + ("model_alt2.jpg" if costume >= 2 else "model_alt.jpg")   # 2: the third colours (Progress)
	if not ResourceLoader.exists(path): path = (CHAR_DIR % FighterDB.model_id(def)) + "model_alt.jpg"
	if not ResourceLoader.exists(path): return
	var tex: Texture2D = load(path)
	for m in meshes:
		for i in m.mesh.get_surface_count():
			var mat := m.get_active_material(i)
			if mat is StandardMaterial3D:
				var alt: StandardMaterial3D = mat.duplicate()
				alt.albedo_texture = tex
				m.set_surface_override_material(i, alt)

func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls): return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null: return r
	return null

func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		meshes.append(n)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in n.get_children(): _collect_meshes(c)

## Scale the model so its height matches the fighter's hurt capsule, feet on the floor.
func _fit_to_hurtbox() -> void:
	var aabb := AABB()
	var first := true
	for m in meshes:
		# Skinned meshes render in bind-pose space (the skin already undoes any armature
		# scale in the GLB), so the mesh's own AABB is the true rendered size.
		var box: AABB = m.get_aabb()
		aabb = box if first else aabb.merge(box)
		first = false
	if first: return
	var want: float = def["hurt_height"] / 1000.0
	base_scale = want / maxf(aabb.size.y, 0.01)
	model.scale = Vector3.ONE * base_scale
	model.position.y = -aabb.position.y * base_scale
	base_y = model.position.y
	# Meshy exports face +Z; the game treats -Z as forward
	model.rotation.y = PI

func _load_clips(key: String = "") -> void:
	if key != "" and _lib_cache.has(key):
		var c: Array = _lib_cache[key]
		clip_len = c[1]; have = c[2]
		if player.has_animation_library(""): player.remove_animation_library("")
		player.add_animation_library("", c[0])
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		return
	clip_len = {}; have = {}
	var lib := AnimationLibrary.new()
	for name in CLIPS:
		var path: String = ANIM_DIR + CLIPS[name]["file"]
		if not ResourceLoader.exists(path): continue
		var cps: PackedScene = load(path)
		var inst := cps.instantiate()
		var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
		var cskel := _find(inst, "Skeleton3D") as Skeleton3D
		if ap == null or ap.get_animation_list().is_empty():
			inst.free()
			continue
		var anim: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate(true)
		if cskel != null and skel != null: _retarget(anim, cskel)
		_strip_root_motion(anim)
		anim.loop_mode = Animation.LOOP_LINEAR if CLIPS[name].get("loop", false) else Animation.LOOP_NONE
		lib.add_animation(name, anim)
		clip_len[name] = anim.length
		have[name] = true
		inst.free()
	if player.has_animation_library(""): player.remove_animation_library("")
	player.add_animation_library("", lib)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if key != "": _lib_cache[key] = [lib, clip_len, have]

## Clips come from a different rig of the same bone layout. Transfer each rotation
## relative to the clip's own rest pose, so small rest differences (or a different
## character's proportions) don't twist limbs. Hips translation is scaled by leg length.
func _retarget(anim: Animation, src: Skeleton3D) -> void:
	var hips_src := src.find_bone("Hips")
	var hips_dst := skel.find_bone("Hips")
	var hscale := 1.0
	if hips_src >= 0 and hips_dst >= 0:
		var hs := src.get_bone_rest(hips_src).origin.y
		var hd := skel.get_bone_rest(hips_dst).origin.y
		if absf(hs) > 0.0001: hscale = hd / hs
	for ti in anim.get_track_count():
		var path := anim.track_get_path(ti)
		var bone := String(path.get_concatenated_subnames())
		var bs := src.find_bone(bone)
		var bd := skel.find_bone(bone)
		if bs < 0 or bd < 0: continue
		var rs := src.get_bone_rest(bs)
		var rd := skel.get_bone_rest(bd)
		match anim.track_get_type(ti):
			Animation.TYPE_ROTATION_3D:
				var qs := rs.basis.get_rotation_quaternion()
				var qd := rd.basis.get_rotation_quaternion()
				var fix := qd * qs.inverse()
				for k in anim.track_get_key_count(ti):
					var q: Quaternion = anim.track_get_key_value(ti, k)
					anim.track_set_key_value(ti, k, (fix * q).normalized())
			Animation.TYPE_POSITION_3D:
				for k in anim.track_get_key_count(ti):
					var v: Vector3 = anim.track_get_key_value(ti, k)
					anim.track_set_key_value(ti, k, rd.origin + (v - rs.origin) * hscale)

## Where the right hand is in the world this frame (held item models sit in it, main.gd _pose_item_model), or null
## for a rig without a hand bone.
const HAND_BONES := ["RightHand", "Right_Hand", "hand_r", "Hand_R", "mixamorig_RightHand", "RightForeArm"]
var _hand := -2
var _hand_skel: Skeleton3D = null
func hand_world():
	if skel == null or not skel.is_inside_tree(): return null
	if _hand == -2 or _hand_skel != skel:   # (the Power Change model has its own skeleton)
		_hand_skel = skel
		_hand = -1
		for nm in HAND_BONES:
			_hand = skel.find_bone(nm)
			if _hand >= 0: break
	if _hand < 0: return null
	return skel.global_transform * skel.get_bone_global_pose(_hand).origin

## Tip the neck (40%) and head (60%) back by `a` radians round the character's own left-right axis, after the clip
## has posed them. Skeleton space is the rig's: up +Y, facing +Z, so "chin up" turns +Z toward +Y (about +X, negative).
var _neck := -2
var _head := -2
func _lift_head(a: float) -> void:
	if skel == null: return
	if _neck == -2 or _head == -2 or (_head >= 0 and skel.get_bone_name(_head) != "Head"):
		_head = skel.find_bone("Head")
		_neck = skel.find_bone("neck")
		if _neck < 0: _neck = skel.find_bone("Neck")
	for pair in [[_neck, 0.4], [_head, 0.6]]:
		var b: int = pair[0]
		if b < 0: continue
		var par := skel.get_bone_parent(b)
		var pg: Basis = skel.get_bone_global_pose(par).basis if par >= 0 else Basis()
		var hg: Basis = skel.get_bone_global_pose(b).basis
		var turned := Basis(Vector3.RIGHT, -a * float(pair[1])) * hg
		skel.set_bone_pose_rotation(b, (pg.inverse() * turned).get_rotation_quaternion())

## The sim owns movement. Keep the hips' height but pin them over the rest position
## (some clips start already displaced, so pinning to the first key isn't enough).
func _strip_root_motion(anim: Animation) -> void:
	var rest_xz := Vector2.ZERO
	if skel != null:
		var h := skel.find_bone("Hips")
		if h >= 0:
			var o := skel.get_bone_rest(h).origin
			rest_xz = Vector2(o.x, o.z)
	for ti in anim.get_track_count():
		if anim.track_get_type(ti) != Animation.TYPE_POSITION_3D: continue
		var p := String(anim.track_get_path(ti))
		if not p.ends_with(":Hips"): continue
		for k in anim.track_get_key_count(ti):
			var v: Vector3 = anim.track_get_key_value(ti, k)
			anim.track_set_key_value(ti, k, Vector3(rest_xz.x, v.y, rest_xz.y))

func _pose_rig(clip: String, time: float) -> void:
	if clip == "": return
	if current != clip:
		player.play(clip)
		current = clip
	var L: float = clip_len.get(clip, 1.0)
	if CLIPS[clip].get("loop", false): time = fmod(time, L)
	player.seek(clampf(time, 0.0, L), true)

## Ghost (Sim ghosts: knocked out, floating over the arena dropping bombs): translucent and washed out.
const GHOST_FADE := 0.5                       # GeometryInstance3D.transparency while a ghost
const GHOST_TINT := Color(0.8, 0.86, 0.98, 0.62)   # pale overlay mixed over the body (desaturates it)
## BIG HEADS mutator (Sim.MUT_BIG_HEADS): the head bone scaled by this.
const BIG_HEAD_SCALE := 2.1
var ghost := false
var big_heads := false
var _ghost_on := false
var _big_on := false
var _ghost_mat: StandardMaterial3D

func push_state(f: PackedInt32Array, s: SimState) -> void:
	ghost = f[D.F_GHOST] > 0
	big_heads = s != null and (s.mutators & Sim.MUT_BIG_HEADS) != 0
	prev_pos = cur_pos
	cur_pos = FighterView.sim_to_world(f[D.F_X], f[D.F_Y], f[D.F_Z])
	ground_y = FighterView.ground_below(f, s)
	# the round's winner (and their team) celebrates once the K.O. moment has passed
	won = s != null and s.round_over > WIN_CHEER_AT and s.winner >= 0 and f[D.F_HP] > 0 \
			and (slot == s.winner or Sim._ally(s, slot, s.winner))
	intro_k = -1.0
	if s != null and _heavy and Sim.counting_down(s) and s.start_t >= INTRO_AT and s.start_t < INTRO_AT + INTRO_TICKS:
		intro_k = (s.start_t - INTRO_AT) / float(INTRO_TICKS)
	if (f[D.F_STATE] == D.S_HITSTUN or f[D.F_STATE] == D.S_LAUNCHED) and f[D.F_SFRAME] == 1: flash = 1.0

const WIN_CHEER_AT := 55   # ticks after the round ends (the K.O. slow-motion is over by then)
const WIN_CHEER_SPEED := 1.35
static var cheer_yaw := PI   # rotation.y that faces the victory camera (main.gd _update_camera sets it as it swings)
const INTRO_AT := 25       # countdown ticks before a heavy fighter's chest pound, and how long it takes
const INTRO_TICKS := 88
var intro_k := -1.0        # 0..1 through that chest pound, -1 when not
var _heavy := false        # one of the six heavy fighters (def.graybox.build)

## Clip time at fraction k of the clip's own start..end part (or of a..b).
func _part(clip: String, k: float, a := -1.0, b := -1.0) -> float:
	var L: float = clip_len.get(clip, 1.0)
	if a < 0.0: a = CLIPS[clip].get("start", 0.0)
	if b < 0.0: b = CLIPS[clip].get("end", 1.0)
	return L * lerpf(a, b, clampf(k, 0.0, 1.0))
var won := false
var _win_t0 := -1.0        # view time the cheer started (the clip loops from there)

func _clip_for_move(f: PackedInt32Array) -> String:
	var m := Sim._move_def(f)
	var n: String = m["name"]
	var better: String = MOVE_CLIP_NEW.get(n, "")
	if better != "" and have.has(better): return better
	var c: String = MOVE_CLIP.get(n, "punch1")
	return c if have.has(c) else ("punch1" if have.has("punch1") else "idle")

## Map a move's frames onto a clip so the clip's impact moment hits the first active frame.
func _attack_time(f: PackedInt32Array, clip: String) -> float:
	var m := Sim._move_def(f)
	var fr := float(f[D.F_SFRAME])
	var su := float(maxi(m["startup"], 1))
	var total := float(maxi(m["total"], 2))
	var L: float = clip_len.get(clip, 1.0)
	var imp: float = CLIPS[clip].get("impact", 0.4) * L
	var from: float = CLIPS[clip].get("start", 0.0) * L   # (long library clips: skip the walk-up and the walk-away)
	var to: float = CLIPS[clip].get("end", 1.0) * L
	var win: Array = MOVE_WINDOW.get(m["name"], [])
	if win.size() == 3 and MOVE_CLIP_NEW.get(m["name"], "") == clip:
		from = win[0] * L; imp = win[1] * L; to = win[2] * L
	if fr <= su: return from + (imp - from) * fr / su
	return imp + (to - imp) * clampf((fr - su) / (total - su), 0.0, 1.0)

func pose(f: PackedInt32Array, alpha: float, t: float) -> void:
	position = prev_pos.lerp(cur_pos, alpha)
	var st := f[D.F_STATE]
	var fr := f[D.F_SFRAME]
	var cheer: bool = won and st == D.S_IDLE and have.has("victory")
	if cheer: rotation.y = lerp_angle(rotation.y, cheer_yaw, 0.1)   # the winner turns to the camera to celebrate
	else: rotation.y = lerp_angle(rotation.y, FighterView.face_to_yaw(f[D.F_FACE]), 0.5)
	# Power Changed (from halfway through the transformation): the fighter's own Power Change model if it has one
	var powered: bool = f[D.F_PC] > 0 and not (st == D.S_PCHANGE_IN and fr < Sim.PC_INTRO / 2)
	if rigs.size() > 1 and rig_on != (1 if powered else 0): _use_rig(1 if powered else 0)
	var clip := "idle"
	var time := t
	var spin := 0.0
	var tilt := 0.0
	var tilt_z := 0.0
	var shift_x := 0.0
	var lift := 0.0
	var roll := -1.0   # wake-up roll: 0..1 through it (somersault round the hips, see _roll_pivot)
	match st:
		D.S_RUN:
			clip = "run"
			time = t
		D.S_JUMPSQUAT:
			clip = "jump"; time = 0.15 * clip_len.get("jump", 1.0) * fr / float(Sim.JUMPSQUAT)
		D.S_AIR:
			clip = "jump"
			var vy := f[D.F_VY]
			# rising → middle of clip, falling → toward landing
			var k := clampf(0.5 - vy / 600.0, 0.2, 0.85)
			time = k * clip_len.get("jump", 1.0)
		D.S_LAND:
			clip = "jump"; time = clip_len.get("jump", 1.0) * (0.85 + 0.15 * fr / float(Sim.LAND_TICKS))
		D.S_HANG:
			# arms up at the top of a jump, swaying a little as you go hand over hand
			clip = "jump"; time = clip_len.get("jump", 1.0) * (0.42 + 0.03 * sin(fr * 0.25))
		D.S_ATTACK:
			clip = _clip_for_move(f)
			time = _attack_time(f, clip)
			var mn: String = Sim._move_def(f)["name"]
			if mn.begins_with("fusion") and fr >= Sim._move_def(f)["startup"]:
				spin = fr * 0.45
			if mn == "dodge":
				# the sidestep's roll: tucked and somersaulting the way it travels (the wake-up roll's look), landing
				# on its feet for the last few ticks
				var dk := clampf(fr / 15.0, 0.0, 1.0)
				clip = "jump"; time = clip_len.get("jump", 1.0) * (0.5 if dk < 1.0 else 0.92)
				if dk < 1.0:
					tilt = TAU * dk
					roll = dk
			elif mn == "backstep":
				# a hop straight back: off the ground for the travelling part, leaning away
				var bk := clampf(fr / 12.0, 0.0, 1.0)
				clip = "jump"; time = clip_len.get("jump", 1.0) * lerpf(0.3, 0.9, bk)
				lift = 0.28 * sin(PI * bk)
				tilt = -0.25 * sin(PI * bk)
		D.S_HITSTUN:
			clip = "hit"
			time = clip_len.get("hit", 1.0) * clampf(fr / 20.0, 0.0, 1.0)
			if f[D.F_FROZEN] > 0: time = clip_len.get("hit", 1.0) * 0.3   # frozen solid mid-flinch
		D.S_LAUNCHED:
			clip = "knockdown"
			time = clip_len.get("knockdown", 1.0) * clampf(fr / 40.0, 0.0, 0.7)
		D.S_DOWN, D.S_KO, D.S_HELP:
			clip = "knockdown"
			time = clip_len.get("knockdown", 1.0) * 0.98
			if ghost:   # floating, arms up a little, bobbing
				clip = "jump"; time = clip_len.get("jump", 1.0) * 0.45
				lift = 0.12 * sin(t * 2.6 + slot)
		D.S_GETUP:
			if f[D.F_ROLL] == 1:
				# wake-up roll: tucked (the jump clip's mid-air pose) and somersaulting forward along the roll
				var k := clampf(fr / float(Sim.GETUP_TICKS), 0.0, 1.0)
				clip = "jump"; time = clip_len.get("jump", 1.0) * 0.5
				tilt = TAU * k
				roll = k
			else:
				clip = "knockdown"
				time = clip_len.get("knockdown", 1.0) * (1.0 - fr / float(Sim.GETUP_TICKS))
		D.S_GRABBING:
			clip = "punch1"; time = clip_len.get("punch1", 1.0) * 0.35
			if have.has("throw"):   # both hands out, gripping
				clip = "throw"; time = clip_len["throw"] * 0.27
		D.S_GRABBED:
			clip = "hit"; time = clip_len.get("hit", 1.0) * 0.4
		D.S_MAGNET:
			# stuck up on a crane's magnet: the jump's arms-up pose, legs dangling, a little helpless wobble
			clip = "jump"; time = clip_len.get("jump", 1.0) * (0.42 + 0.02 * sin(fr * 0.35))
			tilt_z = 0.08 * sin(fr * 0.2)
		D.S_PCHANGE_IN:
			clip = "idle"; spin = fr * 0.3
			if have.has("taunt"):
				# one whirl (the model swaps halfway, mid-turn), then out of it pounding the chest
				var half := Sim.PC_INTRO / 2.0
				spin = TAU * smoothstep(0.0, 1.0, minf(fr / half, 1.0))
				if fr >= half: clip = "taunt"; time = _part("taunt", (fr - half) / half, 0.42, 0.54)
		D.S_POLE:
			# one hand on the pole, body flung out sideways, legs sweeping (sim slides you down to sweep height)
			clip = "air_attack"
			time = clip_len.get("air_attack", 1.0) * 0.45
			var side := float(f[D.F_PDIR])
			var k := minf(fr / 6.0, 1.0)
			tilt_z = -side * k * 1.15
			shift_x = side * k * 0.95
			lift = k * 0.25
	if intro_k >= 0.0 and st == D.S_IDLE and have.has("taunt"):   # a heavy's chest pound while the countdown starts
		clip = "taunt"; time = _part("taunt", intro_k)
	if cheer:
		if _win_t0 < 0.0: _win_t0 = t
		clip = "taunt" if _heavy and have.has("taunt") else "victory"   # (the heavies pound their chests instead)
		var vl: float = clip_len.get(clip, 1.0)
		var v0: float = CLIPS[clip]["start"] * vl
		var span: float = (CLIPS[clip]["end"] - CLIPS[clip]["start"]) * vl
		time = v0 + pingpong((t - _win_t0) * (WIN_CHEER_SPEED if clip == "victory" else 1.0), span)
	else:
		_win_t0 = -1.0
	if not have.has(clip): clip = "idle" if have.has("idle") else ""
	_pose_rig(clip, time)
	if head_lift > 0.0 and (ghost or not st in [D.S_LAUNCHED, D.S_DOWN, D.S_KO, D.S_HELP, D.S_GETUP, D.S_GRABBED]):
		_lift_head(deg_to_rad(head_lift))
	_size_head()
	model.rotation.y = PI + spin
	model.rotation.x = tilt
	model.rotation.z = tilt_z
	model.position.y = base_y + lift
	model.position.z = 0.0
	# shudder while frozen by hitstop after being hit
	if f[D.F_HITSTOP] > 0 and (st == D.S_HITSTUN or st == D.S_LAUNCHED):
		model.position.x = sin(t * 90.0) * 0.05 * minf(f[D.F_HITSTOP], 6) / 6.0
	else:
		model.position.x = shift_x
	if roll >= 0.0: _roll_pivot(roll)

	# size: Power Change growth
	var sc := 1.0
	if f[D.F_PC] > 0: sc = def["pc_scale_q12"] / 4096.0
	if st == D.S_PCHANGE_IN: sc = lerpf(1.0, def["pc_scale_q12"] / 4096.0, clampf(fr / float(Sim.PC_INTRO), 0, 1)) * (1.0 + 0.06 * sin(fr * 0.8))
	scale = Vector3.ONE * sc
	_set_power_look(powered)

	# hit flash / Power Change glow / invulnerability shimmer
	flash = maxf(flash - 0.2, 0.0)
	var glow := Color(0, 0, 0)
	if flash > 0.0:
		glow = Color(1.0, 0.95, 0.85) * (flash * 0.35 * GameConfig.flash_k())
	elif f[D.F_PC] > 0:
		glow = FighterView.player_color(slot) * (0.22 + 0.12 * sin(t * 8.0))
	elif f[D.F_INVULN] > 0 and st != D.S_PCHANGE_IN:
		glow = Color(0.6, 0.75, 1.0) * (0.12 + 0.1 * sin(t * 30.0))
	elif f[D.F_BUFF] == 1 or f[D.F_BUFF] == 2:   # a charm in effect: a soft pulse (quicker as it runs out)
		var rate := 5.0 if f[D.F_BUFFT] > 120 else 16.0
		glow = (Color(0.35, 0.8, 1.0) if f[D.F_BUFF] == 1 else Color(1.0, 0.3, 0.15)) * (0.08 + 0.07 * sin(t * rate))
	if ghost != _ghost_on: _set_ghost(ghost)
	if not ghost: _set_glow(glow)
	model.visible = true
	ring.visible = st != D.S_KO
	FighterView.place_blob(blob, self, ground_y, def["hurt_radius"] / 1000.0, st != D.S_KO)
	aura.update(f[D.F_PC] > 0 or st == D.S_PCHANGE_IN, clampf(t - last_t, 0.0, 0.1))
	last_t = t

## Wake-up roll (k = 0..1): model.rotation.x turns round the model's origin at its feet, which put the head
## through the floor half way round; and the jump clip used for the tuck lifts the hips about a metre. So move the
## model so its hips stay over the fighter's spot at a tuck's height (a little higher mid-roll) while it turns.
func _roll_pivot(k: float) -> void:
	if skel == null: return
	var hip := _hips_in_model()
	if hip == Vector3.INF: hip = Vector3(0.0, (def["hurt_height"] / 2000.0 - base_y) / maxf(base_scale, 0.0001), 0.0)   # (no skin bind: about mid-height)
	var flat: Vector3 = Basis.from_euler(Vector3(0.0, model.rotation.y, 0.0)).scaled(model.scale) * hip
	var now: Vector3 = model.basis * hip
	var want_y: float = def["hurt_height"] / 1000.0 * (0.35 + 0.15 * sin(PI * k))
	model.position = Vector3(model.position.x + flat.x - now.x, want_y - now.y, model.position.z + flat.z - now.z)

## The hips as posed right now, in the model's own space (mesh space). Not through the skeleton node's transform:
## the imported armature's 0.01 scale is undone by the skin, so go through the skin bind (as Portrait3D.head_of
## does). Vector3.INF when no skin binds the hips.
func _hips_in_model() -> Vector3:
	var hi := skel.find_bone("Hips")
	if hi < 0: return Vector3.INF
	for m in meshes:
		var skin: Skin = m.skin
		if skin == null: continue
		for j in skin.get_bind_count():
			var bn := String(skin.get_bind_name(j))
			var bi: int = skel.find_bone(bn) if bn != "" else skin.get_bind_bone(j)
			if bi != hi: continue
			var to_skel: Transform3D = skel.get_bone_global_rest(hi) * skin.get_bind_pose(j)
			return to_skel.affine_inverse() * skel.get_bone_global_pose(hi).origin
	return Vector3.INF

## Take the overlays (hit flash / glow, ghost) off the meshes before they go: freed while still attached, the
## overlay material went first and the dying mesh instance looked it up ("Parameter material is null" headless).
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE: return
	for r in rigs:
		for m in r["meshes"]:
			if is_instance_valid(m): (m as MeshInstance3D).material_overlay = null

## Kept for another round (main.gd _rebuild_views): back to how setup() left it, so nothing from the last fight
## (hit flash, Clobber glow / look / model, aura, KO) shows before pose() runs.
func reset_round() -> void:
	if _ghost_on: _set_ghost(false)
	ghost = false
	flash = 0.0
	_set_glow(Color(0, 0, 0))
	_set_power_look(false)
	if rigs.size() > 1: _use_rig(0)
	current = ""
	scale = Vector3.ONE
	visible = true
	model.visible = true
	ring.visible = true
	blob.visible = false
	aura.strength = 0.0
	aura.update(false, 0.0)

## BIG HEADS: scale the head bone (after the clip has posed it; clips don't key bone scale, so it is set back to
## one when the mutator is off).
func _size_head() -> void:
	if not big_heads and not _big_on: return
	_big_on = big_heads
	for r in rigs:
		var sk: Skeleton3D = r["skel"]
		if sk == null: continue
		var hb := sk.find_bone("Head")
		if hb >= 0: sk.set_bone_pose_scale(hb, Vector3.ONE * (BIG_HEAD_SCALE if big_heads else 1.0))

## Ghost look on / off: every mesh of both rigs half see-through, under a pale overlay (no hit flash or glow).
func _set_ghost(on: bool) -> void:
	_ghost_on = on
	if _ghost_mat == null:
		_ghost_mat = StandardMaterial3D.new()
		_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_mat.albedo_color = GHOST_TINT
	_overlay_on = false   # (_set_glow puts its own overlay back when the ghost look goes)
	for r in rigs:
		for m in r["meshes"]:
			var mi := m as MeshInstance3D
			mi.transparency = GHOST_FADE if on else 0.0
			mi.material_overlay = _ghost_mat if on else null

## The additive overlay (hit flash, Power Change glow, invulnerability / charm pulse): attached to every mesh of
## both rigs while the colour is above black, taken off again once it fades out.
func _set_glow(glow: Color) -> void:
	overlay.albedo_color = glow
	var on := glow.r > 0.0 or glow.g > 0.0 or glow.b > 0.0
	if on == _overlay_on: return
	_overlay_on = on
	for r in rigs:
		for m in r["meshes"]:
			(m as MeshInstance3D).material_overlay = overlay if on else null
