## A live 3D fighter inside a UI box: its own little world (lights, transparent background) with the fighter's
## real model and animations, rendered into a SubViewport.
##   "face" (HUD): head and shoulders; the camera follows the head, and the portrait copies what the fighter is
##                 doing in the fight (flinches when hit, falls when knocked down, transforms on Power Change).
##   "full" (character select): the whole body idling on a slowly turning pedestal; cheer() plays a big swing.
## Until a fighter's model has finished loading (background thread) the pre-rendered art is shown instead.
class_name Portrait3D
extends Control

var mode := "face"
var slot := 0
var with_power := true
var svc: SubViewportContainer
var sv: SubViewport
var world: Node3D
var cam: Camera3D
var fallback: TextureRect
var pedestal: Node3D
var ring_mat: StandardMaterial3D
var views := {}          # "cid:costume" -> ModelFighterView (the select screen keeps the ones it has shown)
var view: ModelFighterView = null
var cid := -1
var costume := 0
var _want := -1          # fighter waiting for its model to load
var _spin := 0.0
var _cheer := -1.0
var _rig := -1
var _hs := 0.3           # head size of the rig in use (face mode)
var _body := Vector3(0.6, 1.2, 0.6)   # rest size of the rig in use (HUD: the whole fighter fits the box)
var _mid := 0.6          # height of the middle of the body
var _target := Vector3.ZERO
var _t := 0.0
var _redraw := 0.0       # face mode: time since the SubViewport last rendered (HUD faces render at 30 Hz)
var _static := false     # face mode on Fast graphics: the pre-rendered art instead of the live 3D face
var _pending := PackedInt32Array()   # face mode: the fight state to show at the next redraw (show_state)
var _pending_t := 0.0
var _stagger := true
const FACE_HZ := 30.0
static var _base_f := PackedInt32Array()

func _init(p_mode := "face", p_slot := 0, p_with_power := true) -> void:
	mode = p_mode
	slot = p_slot
	with_power = p_with_power
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback = TextureRect.new()
	fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
	fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fallback.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if mode == "face" else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fallback)
	svc = SubViewportContainer.new()
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	sv = SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	if mode == "face":
		# four of these sit on the HUD for the whole fight: no MSAA, and _process asks for a frame at FACE_HZ
		sv.msaa_3d = Viewport.MSAA_DISABLED
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_static = _want_static()
	else:
		sv.msaa_3d = Viewport.MSAA_4X if Gfx.detail() else Viewport.MSAA_2X
		sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	svc.add_child(sv)
	world = Node3D.new()
	sv.add_child(world)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.background_color = Color(0, 0, 0, 0)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.74, 0.82)
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.2
	env.environment = e
	world.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 35, 0)
	key.light_energy = 1.5
	world.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 160, 0)
	rim.light_color = Color(1.0, 0.85, 0.6)
	rim.light_energy = 1.4
	world.add_child(rim)
	cam = Camera3D.new()
	cam.fov = 26.0 if mode == "face" else 30.0
	world.add_child(cam)
	if mode == "full":
		_build_pedestal()
		resized.connect(_on_resized)

## A chunky gold disc with a glowing ring in the player's colour, for the fighter to stand on.
func _build_pedestal() -> void:
	pedestal = Node3D.new()
	world.add_child(pedestal)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.62; cyl.bottom_radius = 0.7; cyl.height = 0.16
	disc.mesh = cyl
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.95, 0.7, 0.25)
	dm.metallic = 0.6
	dm.roughness = 0.35
	disc.material_override = dm
	disc.position.y = -0.08
	pedestal.add_child(disc)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.6; tor.outer_radius = 0.68
	ring.mesh = tor
	ring_mat = StandardMaterial3D.new()
	ring_mat.emission_enabled = true
	ring_mat.emission = UiTheme.p_color(slot)
	ring_mat.emission_energy_multiplier = 2.0
	ring_mat.albedo_color = UiTheme.p_color(slot)
	ring.material_override = ring_mat
	ring.position.y = 0.01
	pedestal.add_child(ring)

## Show this fighter. The model is built once per fighter and kept (switching back is instant).
func set_fighter(p_cid: int, p_costume := 0) -> void:
	if p_cid == cid and p_costume == costume and view != null: return
	cid = p_cid
	costume = p_costume
	fallback.texture = UiTheme.fighter_art(FighterDB.defs[cid]["id"], "face" if mode == "face" else "full")
	var k := "%d:%d" % [cid, costume]
	if views.has(k):
		_show(views[k])
		return
	if ModelFighterView.is_ready(cid, with_power):
		_build(cid, costume)
	else:
		_want = cid
		ModelFighterView.preload_fighters([cid], with_power)
		if view != null: view.visible = false
		view = null
		svc.visible = false
		fallback.visible = true

func _build(c: int, look: int) -> void:
	_want = -1
	var v := ModelFighterView.new()
	world.add_child(v)
	v.want_xray = false
	v.setup(c, slot, look, with_power)
	v.head_lift = 22.0   # (the idle clip looks at the floor; tip the chin up toward the eye-level portrait camera)
	v.ring.visible = false
	views["%d:%d" % [c, look]] = v
	_show(v)

func _show(v: ModelFighterView) -> void:
	if view != null and view != v: view.visible = false
	view = v
	view.visible = true
	_rig = -1
	_cheer = -1.0
	_static = _want_static()
	svc.visible = not _static
	fallback.visible = _static
	_redraw = 1.0   # (render the new fighter on the next frame)
	_stagger = true
	_pending = PackedInt32Array()
	_pose(_idle_state(), _t)
	if mode == "full": _frame_full.call_deferred()

## A big swing (character select, when the fighter is locked in).
func cheer() -> void:
	_cheer = 0.0

func _idle_state() -> PackedInt32Array:
	if _base_f.is_empty(): _base_f = Sim.new_match([0, 1], 1).fighters[0].duplicate()
	var f := _base_f.duplicate()
	f[D.F_CHAR] = cid
	f[D.F_STATE] = D.S_IDLE
	f[D.F_SFRAME] = 0
	return f

## HUD: copy the fighter's state from the fight (position and facing left out).
func show_state(f: PackedInt32Array, t: float) -> void:
	if view == null: return
	var down: bool = f[D.F_STATE] == D.S_KO or f[D.F_ACTIVE] == 0
	modulate = modulate.lerp(Color(0.45, 0.45, 0.5) if down else Color.WHITE, 0.15)
	if _static: return   # (Fast graphics: the art is showing, the 3D face isn't posed or drawn)
	# The face is drawn FACE_HZ times a second, so it is only posed then (_process): posing it every frame moved a
	# whole skeleton, and re-skinned its mesh, for frames nobody saw.
	_pending = f
	_pending_t = t

func _apply_state() -> void:
	var f := _pending
	var t := _pending_t
	if f.is_empty() or view == null: return
	var g := f.duplicate()
	g[D.F_X] = 0; g[D.F_Y] = 0; g[D.F_Z] = 0
	# flying, thrown, lying down or getting up: an upright flinch instead (the tumble and the lying pose leave the
	# little circle empty with the figure sticking out of it)
	if g[D.F_STATE] in [D.S_LAUNCHED, D.S_THROWN, D.S_DOWN, D.S_GETUP, D.S_GRABBED]:
		g[D.F_STATE] = D.S_HITSTUN
		g[D.F_SFRAME] = 3
		g[D.F_HITSTUN] = 12
		g[D.F_ROLL] = 0
		g[D.F_HITSTOP] = 0
	_pose(g, t)
	view.model.rotation.x = 0.0
	view.model.rotation.z = 0.0
	view.model.position = Vector3(0.0, view.base_y, 0.0)

func _pose(f: PackedInt32Array, t: float) -> void:
	f[D.F_FACE] = 1700   # three-quarter view toward the camera
	view.push_state(f, null)
	view.pose(f, 1.0, t)
	view.position = Vector3.ZERO
	view.ring.visible = false
	view.rotation.y = FighterView.face_to_yaw(1700) + _spin
	if _cheer >= 0.0:
		var clip := "punch3" if view.have.has("punch3") else "kick"
		var L: float = view.clip_len.get(clip, 1.0)
		if _cheer > L:
			_cheer = -1.0
		elif view.have.has(clip):
			view._pose_rig(clip, _cheer)
	if view.rig_on != _rig:
		_rig = view.rig_on
		_measure_head()

func _process(delta: float) -> void:
	_t += delta
	if _want >= 0 and ModelFighterView.is_ready(_want, with_power): _build(_want, costume)
	if view == null: return
	if mode == "face":   # (the HUD drives the pose through show_state; the camera follows the head)
		var st: bool = _want_static()
		if st != _static:   # graphics level changed (pause menu)
			_static = st
			svc.visible = not st
			fallback.visible = st
			_redraw = 1.0
		if _static: return
		_redraw += delta
		if _redraw + 0.004 >= 1.0 / FACE_HZ:   # (the slack: at 60 fps, every second frame)
			_redraw = -(slot % 4) * 0.25 / FACE_HZ if _stagger else 0.0   # (once: after that the four faces take turns)
			_stagger = false
			_apply_state()
			_face_cam()
			sv.render_target_update_mode = SubViewport.UPDATE_ONCE   # (drops back to disabled after that frame)
		return
	_spin = sin(_t * 0.45) * 0.55
	if _cheer >= 0.0: _cheer += delta
	_pose(_idle_state(), _t)
	if pedestal != null: pedestal.rotation.y = _spin

## HUD faces on the lowest graphics level show the pre-rendered art (no 3D world per HUD box).
func _want_static() -> bool:
	return mode == "face" and not Gfx.detail()

## HUD: the whole fighter, small, fitted inside the box (the camera stays put so the moves read).
func _face_cam() -> void:
	var s := maxf(view.scale.y, 0.01)   # (Power Change grows the fighter after it has been measured)
	var want := Vector3(0, _mid * s, 0)
	_target = want if _target == Vector3.ZERO else _target.lerp(want, 0.6)   # (called FACE_HZ times a second)
	var aspect := size.x / maxf(size.y, 1.0) if size.y > 0 else 0.8
	var ext := maxf(_body.y, maxf(_body.x, _body.z) / aspect) * s * 1.2
	var d := ext * 0.5 / tan(deg_to_rad(cam.fov * 0.5))
	var elev := deg_to_rad(8.0)
	cam.look_at_from_position(_target + Vector3(0, sin(elev), cos(elev)) * d, _target)

func _box() -> AABB:
	var box := AABB()
	var first := true
	for m in view.meshes:
		# skinned meshes render in the rig's space (the skin undoes the mesh node's own transform; see _fit_to_hurtbox)
		var b: AABB = view.model.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func _head_pos() -> Vector3:
	var p := head_of(view)
	if p != Vector3.INF: return p
	var box := _box()
	return Vector3(box.get_center().x, box.end.y - 0.3 * box.size.y, box.get_center().z)

## Where a fighter view's head bone is right now, in world space (Vector3.INF if it can't tell).
## The skeleton's own transform can't be trusted for this (the imported armature carries a 0.01 scale that the
## skin undoes), so the bone goes through its skin bind instead: rest pose x bind maps mesh space to skeleton
## space, and mesh space is the rig's space (as in ModelFighterView._fit_to_hurtbox).
static func head_of(v: ModelFighterView, rest := false) -> Vector3:
	var sk := v.skel
	if sk == null or v.meshes.is_empty(): return Vector3.INF
	var hi := sk.find_bone("Head")
	if hi < 0:
		for b in sk.get_bone_count():
			if sk.get_bone_name(b).to_lower().ends_with("head"):
				hi = b
				break
	if hi < 0: return Vector3.INF
	for m in v.meshes:
		var skin: Skin = m.skin
		if skin == null: continue
		for j in skin.get_bind_count():
			var bn := String(skin.get_bind_name(j))
			var bi: int = sk.find_bone(bn) if bn != "" else skin.get_bind_bone(j)
			if bi != hi: continue
			var to_skel: Transform3D = sk.get_bone_global_rest(hi) * skin.get_bind_pose(j)
			var at: Transform3D = sk.get_bone_global_rest(hi) if rest else sk.get_bone_global_pose(hi)
			var in_mesh: Vector3 = to_skel.affine_inverse() * at.origin
			return v.model.global_transform * in_mesh
	return Vector3.INF

func _measure_head() -> void:
	var box := _box()
	var H := maxf(box.size.y, 0.3)
	# head size from the rest pose (an idle crouch or a knockdown would make it look huge)
	var rh := head_of(view, true)
	var hy: float = rh.y if rh != Vector3.INF else box.end.y - 0.3 * H
	_hs = clampf(box.end.y - hy, 0.15 * H, 0.36 * H)
	var s := maxf(view.scale.y, 0.01)   # (stored at scale 1; _face_cam applies the current scale)
	_body = Vector3(box.size.x, H, box.size.z) / s
	_mid = (box.position.y + H * 0.5) / s
	_target = Vector3.ZERO

func _on_resized() -> void:
	if view != null: _frame_full()

func _frame_full() -> void:
	var box := _box()
	var H := maxf(box.size.y, 0.3)
	var aspect := size.x / maxf(size.y, 1.0) if size.y > 0 else 1.2
	var ext := maxf(H + 0.25, maxf(box.size.x, box.size.z) / aspect) * 1.08
	var c := Vector3(0, (box.end.y - 0.12) * 0.5, 0)
	var d := ext * 0.5 / tan(deg_to_rad(cam.fov * 0.5))
	var elev := deg_to_rad(10.0)
	cam.look_at_from_position(c + Vector3(0, sin(elev), cos(elev)) * d, c)
