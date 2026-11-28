extends Node
class_name PhotoMode
## PHOTO MODE: opened from the pause menu in a local fight ("Photo mode") or from the replay Theater (G / R3).
## Never online: there the match keeps running under the pause menu.
##
## The fight is already frozen (the pause menu pauses the tree, so the sim doesn't step; in the Theater the playback
## is paused). Photo mode hides every CanvasLayer (HUD, pause menu, overlays, the Theater bar) and drives main.gd's
## camera itself: it orbits a pivot on a target (where the fight camera looked, P1-P4, or the stage centre), with
## zoom, pan, raise / lower, a little roll and the field of view. The camera is kept near the arena (Stage.half).
## Options: target, look (a full-screen grade, view/photo_look.gdshader), focus blur (CameraAttributesPractical
## depth of field: Forward+ only), player tags / rings, a frame with the CLOBBERSTONE logo, picture size (the window's
## or 2x, rendered in a SubViewport that shares the world).
## TAKE PICTURE saves a PNG under user://screenshots/ (SaveFile.write_bytes: tmp, read back, rename) and shows where.
## Exit puts back the camera (transform, FOV, attributes), every layer's and marker's visibility and the stage's
## faded poles, then emits closed (main.gd puts the focus back on the pause menu's PHOTO MODE button).
##
## Controls (also on screen):
##   pad: left stick move, right stick turn, LT / RT zoom out / in, LB / RB lower / raise, D-pad up / down pick a
##        setting and left / right change it, A take picture, Y next target, X hide the UI, stick click reset the
##        camera, Back open the pictures folder, B / Start exit.
##   keyboard + mouse: WASD move, Q / E lower / raise, mouse drag (left) or IJKL turn, right / middle drag pan, wheel or
##        U / O zoom (Shift + wheel: field of view), Z / C roll, - / = field of view, arrows pick / change a setting,
##        Tab next target, Space / Enter take picture, H hide the UI, R reset, F open folder, Esc exit.

signal closed

const LOOKS := ["NORMAL", "WARM", "COOL", "BLACK & WHITE", "HIGH CONTRAST", "VIGNETTE"]
const ROWS := ["TARGET", "LOOK", "FOCUS BLUR", "FIELD OF VIEW", "ROLL", "PLAYER TAGS", "FRAME", "PICTURE SIZE"]
enum { R_TARGET, R_LOOK, R_DOF, R_FOV, R_ROLL, R_TAGS, R_FRAME, R_SIZE }
const T_FIGHT := -1          # target: where the fight camera was looking
const T_CENTRE := 4          # target: the middle of the stage
const FOV_MIN := 15.0
const FOV_MAX := 90.0
const ROLL_MAX := 25.0       # degrees each way
const DIST_MIN := 1.2
const DIST_MAX := 30.0
const PITCH_MIN := -0.12     # radians (a little below level: a low hero shot)
const PITCH_MAX := 1.45
const PIVOT_MARGIN := 1.5    # m the pivot may go past the arena's edge
const CAM_MARGIN := 9.0      # m the camera may go past the arena's edge
const CAM_Y := Vector2(0.25, 24.0)
const MAX_SIDE := 8192       # px: a picture is never wider / taller than this
const TOAST_SECS := 5.0

static var DIR := "user://screenshots/"   # (tests point this at a scratch folder)
static var last_saved := ""

var main: Node = null
var from := "pause"          # "pause" (local fight) or "theater"
var active := false
var cam: Camera3D = null

# what exit puts back
var _saved_xf := Transform3D.IDENTITY
var _saved_fov := 48.0
var _saved_attr: CameraAttributes = null
var _saved_layers := {}      # CanvasLayer -> visible
var _saved_marks := {}       # Node3D -> visible (player tags, rings, markers)
var _theater_paused := false # we paused the Theater's playback (resume it on exit)

# the camera
var target := T_FIGHT
var _fight_pivot := Vector3.ZERO
var pan := Vector3.ZERO
var yaw := 0.0
var pitch := 0.6
var dist := 10.0
var roll := 0.0              # degrees
var fov := 48.0
var _start := {}             # the camera as it opened (R / stick click: back to it)

# the options
var look := 0
var dof := false
var hide_tags := true
var frame_on := false
var big := false             # 2x the window's resolution
var ui_on := true
var row := 0

var _attr: CameraAttributesPractical = null
var _last_us := 0
var _scan_t := 0.0
var _drag := 0               # 0 none, 1 orbit (left), 2 pan (right / middle)
var _hold_t := 0.0           # D-pad left / right held: repeat
var _hold_dir := 0
var busy := false            # a picture is being taken

# UI
var _ui: CanvasLayer = null
var _row_labels: Array = []  # [name Label, value Label, row Button]
var _hint: Label = null
var _toast: Label = null
var _toast_box: PanelContainer = null
var _toast_t := 0.0
var _folder_btn: Button = null
var _overlays: Array = []    # [look ColorRect, frame Control] per viewport (the window's, the 2x picture's)

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100   # (after main.gd's _process: in the Theater it still runs and sets tags / the HUD)

static func picture_dir() -> String:
	return ProjectSettings.globalize_path(DIR)

# ------------------------------------------------------------------ open / close

func open(m: Node, where: String) -> void:
	main = m
	from = where
	cam = main.get("camera")
	if cam == null: return
	active = true
	_saved_xf = cam.global_transform
	_saved_fov = cam.fov
	_saved_attr = cam.attributes
	fov = cam.fov
	_fight_pivot = main.get("cam_target")
	_from_camera(_fight_pivot)
	_start = {"pivot": _fight_pivot, "yaw": yaw, "pitch": pitch, "dist": dist, "fov": fov}
	if from == "theater":
		var rp: Node = main.get("rp_dir")
		if rp != null and not bool(rp.get("th_paused")) and not bool(rp.get("th_end")):
			rp.call("_th_act", "pause")
			_theater_paused = true
	_hide_layers()
	_build_ui()
	_overlays.append(_make_overlays(self, 100))
	_refresh()
	_last_us = Time.get_ticks_usec()
	_apply_camera()

func close() -> void:
	if not active or busy: return
	active = false
	if cam != null and is_instance_valid(cam):
		cam.global_transform = _saved_xf
		cam.fov = _saved_fov
		cam.attributes = _saved_attr
		var sn: Node = main.get("stage_node")
		if sn != null and sn.has_method("update_occlusion"): sn.call("update_occlusion", _saved_xf.origin, main.get("cam_target"), 100.0)   # (the poles back as they were)
	_show_marks()
	for l in _saved_layers:
		if is_instance_valid(l): (l as CanvasLayer).visible = _saved_layers[l]
	_saved_layers.clear()
	if _theater_paused:
		var rp: Node = main.get("rp_dir")
		if rp != null and bool(rp.get("theater")) and bool(rp.get("th_paused")): rp.call("_th_act", "pause")
	closed.emit()
	queue_free()

## yaw / pitch / dist from where the camera is now, round pivot.
func _from_camera(pivot: Vector3) -> void:
	var off := cam.global_position - pivot
	dist = clampf(off.length(), DIST_MIN, DIST_MAX)
	yaw = atan2(off.x, off.z)
	pitch = clampf(asin(clampf(off.y / maxf(off.length(), 0.01), -1.0, 1.0)), PITCH_MIN, PITCH_MAX)
	roll = 0.0

func reset_camera() -> void:
	target = T_FIGHT
	pan = Vector3.ZERO
	_fight_pivot = _start["pivot"]
	yaw = _start["yaw"]; pitch = _start["pitch"]; dist = _start["dist"]; fov = _start["fov"]
	roll = 0.0
	_refresh()

# ------------------------------------------------------------------ hiding the UI and markers

func _hide_layers() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var l := n as CanvasLayer
		if l.has_meta("photo_mode") or _saved_layers.has(l): continue
		_saved_layers[l] = l.visible
		l.visible = false

func _markers() -> Array:
	var out: Array = []
	for key in ["tags", "use_rings", "two_rings", "stone_marks", "item_rings", "combo_labels", "two_marks"]:
		var v: Variant = main.get(key)
		if v is Array: _flatten(v, out)
	var fv: Variant = main.get("fighter_views")
	if fv is Array:
		for f in fv:
			if f is Object and is_instance_valid(f):
				var r: Variant = (f as Object).get("ring")
				if r is Node3D: out.append(r)
	for ch in main.get_children():   # (chest loot names and other floating words)
		if ch is Label3D and not out.has(ch): out.append(ch)
	return out

static func _flatten(v: Array, out: Array) -> void:
	for x in v:
		if x is Array: _flatten(x, out)
		elif x is Node3D and is_instance_valid(x): out.append(x)

func _hide_marks() -> void:
	for m in _markers():
		var n := m as Node3D
		if not _saved_marks.has(n): _saved_marks[n] = n.visible
		n.visible = false

func _show_marks() -> void:
	for n in _saved_marks:
		if is_instance_valid(n): (n as Node3D).visible = _saved_marks[n]
	_saved_marks.clear()

# ------------------------------------------------------------------ the camera

func _half() -> float:
	var s: SimState = main.get("state")
	if s != null: return Stage.half(s) / 1000.0
	return Sim.ARENA_HALF / 1000.0

func targets() -> Array:
	var out: Array = [T_FIGHT]
	var s: SimState = main.get("state")
	var fv: Array = main.get("fighter_views")
	if s != null:
		for p in mini(4, mini(s.fighters.size(), fv.size())):
			if s.fighters[p][D.F_ACTIVE] == 1: out.append(p)
	out.append(T_CENTRE)
	return out

func _base_pivot() -> Vector3:
	if target == T_CENTRE: return Vector3(0, 1.0, 0)
	if target >= 0:
		var fv: Array = main.get("fighter_views")
		if target < fv.size(): return (fv[target] as Node3D).global_position + Vector3(0, 1.0, 0)
	return _fight_pivot

func pivot() -> Vector3:
	var h := _half() + PIVOT_MARGIN
	var p := _base_pivot() + pan
	p.x = clampf(p.x, -h, h)
	p.z = clampf(p.z, -h, h)
	p.y = clampf(p.y, 0.0, 10.0)
	pan = p - _base_pivot()   # (so pan can't run on past the edge and has to come all the way back)
	return p

func set_target(dir: int) -> void:
	var ts := targets()
	var i := ts.find(target)
	target = ts[(maxi(i, 0) + dir + ts.size()) % ts.size()]
	pan = Vector3.ZERO
	_refresh()

func _apply_camera() -> void:
	if cam == null or not is_instance_valid(cam): return
	var piv := pivot()
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	var pos := piv + off
	var h := _half() + CAM_MARGIN
	pos.x = clampf(pos.x, -h, h)
	pos.z = clampf(pos.z, -h, h)
	pos.y = clampf(pos.y, CAM_Y.x, CAM_Y.y)
	cam.global_position = pos
	if pos.distance_to(piv) > 0.05: cam.look_at(piv, Vector3.UP)
	cam.rotate_object_local(Vector3(0, 0, 1), deg_to_rad(roll))
	cam.fov = fov
	if dof:
		if _attr == null:
			_attr = CameraAttributesPractical.new()
			_attr.dof_blur_amount = 0.12
		var d := pos.distance_to(piv)
		_attr.dof_blur_far_enabled = true
		_attr.dof_blur_far_distance = d + 1.5
		_attr.dof_blur_far_transition = maxf(4.0, d * 0.8)
		_attr.dof_blur_near_enabled = true
		_attr.dof_blur_near_distance = maxf(0.4, d * 0.45)
		_attr.dof_blur_near_transition = maxf(0.3, d * 0.35)
		cam.attributes = _attr
	else:
		cam.attributes = _saved_attr

## One step of the camera from the held sticks / keys. rd: real seconds (the tree is paused, or the Theater's time
## scale is 0).
func _poll(rd: float) -> void:
	var turn := Vector2.ZERO
	var move := Vector2.ZERO
	var zoom := 0.0
	var lift := 0.0
	var rl := 0.0
	var fv := 0.0
	var k := func(key: int) -> float: return 1.0 if Input.is_physical_key_pressed(key) else 0.0
	turn.x += k.call(KEY_L) - k.call(KEY_J)
	turn.y += k.call(KEY_I) - k.call(KEY_K)
	move.x += k.call(KEY_D) - k.call(KEY_A)
	move.y += k.call(KEY_W) - k.call(KEY_S)
	zoom += k.call(KEY_O) - k.call(KEY_U)
	lift += k.call(KEY_E) - k.call(KEY_Q)
	rl += k.call(KEY_C) - k.call(KEY_Z)
	fv += k.call(KEY_EQUAL) + k.call(KEY_KP_ADD) - k.call(KEY_MINUS) - k.call(KEY_KP_SUBTRACT)
	var dpad := 0
	for dev in Input.get_connected_joypads():
		var rs := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
		var ls := Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		if rs.length() > 0.2: turn += Vector2(rs.x, -rs.y)
		if ls.length() > 0.2: move += Vector2(ls.x, -ls.y)
		var lt := Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
		var rt := Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
		zoom += (lt if lt > 0.1 else 0.0) - (rt if rt > 0.1 else 0.0)
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER): lift += 1.0
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_LEFT_SHOULDER): lift -= 1.0
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT): dpad = 1
		elif Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT): dpad = -1
	nudge(turn, move, zoom, lift, rd)
	if rl != 0.0 or fv != 0.0:
		roll = clampf(roll + rl * rd * 30.0, -ROLL_MAX, ROLL_MAX)
		fov = clampf(fov + fv * rd * 30.0, FOV_MIN, FOV_MAX)
		_refresh()
	# D-pad held left / right: repeat the change (after a short wait)
	if dpad != 0 and dpad == _hold_dir:
		_hold_t += rd
		if _hold_t > 0.4:
			_hold_t -= 0.08
			change(dpad)
	else:
		_hold_t = 0.0
		_hold_dir = dpad

## Move the camera: turn (x yaw, y pitch), move (x right, y forward, on the ground), zoom (+ out), lift (+ up).
func nudge(turn: Vector2, move: Vector2, zoom: float, lift: float, rd: float) -> void:
	yaw -= turn.x * rd * 1.8
	pitch = clampf(pitch + turn.y * rd * 1.2, PITCH_MIN, PITCH_MAX)
	dist = clampf(dist * (1.0 + zoom * rd * 1.2), DIST_MIN, DIST_MAX)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	pan += (right * move.x + fwd * move.y) * rd * (3.0 + dist * 0.35)
	pan.y += lift * rd * 3.0
	pivot()

# ------------------------------------------------------------------ settings rows

func change(dir: int) -> void:
	match row:
		R_TARGET: set_target(dir)
		R_LOOK: look = (look + dir + LOOKS.size()) % LOOKS.size()
		R_DOF: dof = not dof
		R_FOV: fov = clampf(roundf(fov + dir * 5.0), FOV_MIN, FOV_MAX)
		R_ROLL: roll = clampf(roundf(roll + dir * 2.0), -ROLL_MAX, ROLL_MAX)
		R_TAGS: hide_tags = not hide_tags
		R_FRAME: frame_on = not frame_on
		R_SIZE: big = not big
	if not hide_tags: _show_marks()
	_refresh()

func _value(r: int) -> String:
	match r:
		R_TARGET:
			if target == T_FIGHT: return tr("FIGHT VIEW")
			if target == T_CENTRE: return tr("STAGE CENTRE")
			var s: SimState = main.get("state")
			var nm := ""
			if s != null and target < s.fighters.size():
				nm = str(FighterDB.defs[s.fighters[target][D.F_CHAR]].get("name", "")).to_upper()
			return "P%d  %s" % [target + 1, nm]
		R_LOOK: return tr(String(LOOKS[look]))
		R_DOF:
			if Gfx.compat(): return tr("NOT ON THIS RENDERER") if dof else tr("OFF")
			return tr("ON") if dof else tr("OFF")
		R_FOV: return "%d°" % roundi(fov)
		R_ROLL: return "%+d°" % roundi(roll) if absf(roll) >= 0.5 else "0°"
		R_TAGS: return tr("HIDDEN") if hide_tags else tr("SHOWN")
		R_FRAME: return tr("LOGO") if frame_on else tr("OFF")
		R_SIZE:
			var w := _pic_size()
			return ("2x  %d × %d" if big else "1x  %d × %d") % [w.x, w.y]
	return ""

func _pic_size() -> Vector2i:
	var w: Vector2i = get_viewport().get_texture().get_size() if get_viewport() != null else Vector2i(1920, 1080)
	if w.x <= 0 or w.y <= 0: w = Vector2i(1920, 1080)
	if big: w = Vector2i(mini(w.x * 2, MAX_SIDE), mini(w.y * 2, MAX_SIDE))
	return w

# ------------------------------------------------------------------ input

func _input(e: InputEvent) -> void:
	if not active: return
	if e is InputEventMouse: return   # (the GUI first: the panel's buttons; then _unhandled_input turns / pans)
	get_viewport().set_input_as_handled()   # (nothing under photo mode sees a key or a pad: not the pause menu, not the fight)
	if GameConfig.fullscreen_key(e): return
	if busy: return
	if e is InputEventKey:
		var ke := e as InputEventKey
		if not ke.pressed: return
		var kc := ke.physical_keycode
		if ke.echo and not (kc in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]): return
		match kc:
			KEY_ESCAPE: close()
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER: take_picture()
			KEY_TAB: set_target(-1 if ke.shift_pressed else 1)
			KEY_H: toggle_ui()
			KEY_R: reset_camera()
			KEY_F: open_folder()
			KEY_UP: _pick_row(-1)
			KEY_DOWN: _pick_row(1)
			KEY_LEFT: change(-1)
			KEY_RIGHT: change(1)
	elif e is InputEventJoypadButton:
		var jb := e as InputEventJoypadButton
		if not jb.pressed: return
		match jb.button_index:
			JOY_BUTTON_B, JOY_BUTTON_START: close()
			JOY_BUTTON_A: take_picture()
			JOY_BUTTON_Y: set_target(1)
			JOY_BUTTON_X: toggle_ui()
			JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK: reset_camera()
			JOY_BUTTON_BACK: open_folder()
			JOY_BUTTON_DPAD_UP: _pick_row(-1)
			JOY_BUTTON_DPAD_DOWN: _pick_row(1)
			JOY_BUTTON_DPAD_LEFT: change(-1)
			JOY_BUTTON_DPAD_RIGHT: change(1)

func _unhandled_input(e: InputEvent) -> void:
	if not active or not (e is InputEventMouse): return
	get_viewport().set_input_as_handled()
	if busy: return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if not mb.pressed: return
			var d := -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			if mb.shift_pressed:
				fov = clampf(fov + d * 2.0, FOV_MIN, FOV_MAX)
				_refresh()
			else:
				dist = clampf(dist * (1.0 + d * 0.1), DIST_MIN, DIST_MAX)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = 1 if mb.pressed else 0
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_drag = 2 if mb.pressed else 0
	elif e is InputEventMouseMotion and _drag != 0:
		var rel := (e as InputEventMouseMotion).relative
		if _drag == 1:
			yaw -= rel.x * 0.006
			pitch = clampf(pitch + rel.y * 0.005, PITCH_MIN, PITCH_MAX)
		else:
			nudge(Vector2.ZERO, Vector2(-rel.x, rel.y) * 0.02, 0.0, 0.0, 1.0 / (3.0 + dist * 0.35))

func _pick_row(dir: int) -> void:
	row = (row + dir + ROWS.size()) % ROWS.size()
	_refresh()

func toggle_ui() -> void:
	ui_on = not ui_on
	_refresh()

func open_folder() -> void:
	if not OS.has_feature("pc"): return
	DirAccess.make_dir_recursive_absolute(picture_dir())
	OS.shell_open(picture_dir())

# ------------------------------------------------------------------ the frame loop

func _process(_delta: float) -> void:
	if not active: return
	var now := Time.get_ticks_usec()
	var rd := clampf((now - _last_us) / 1000000.0, 0.0, 0.1)
	_last_us = now
	_scan_t -= rd
	if _scan_t <= 0.0:   # (a toast or notice that opened since: hidden too)
		_scan_t = 0.5
		_hide_layers()
	for l in _saved_layers:
		if is_instance_valid(l): (l as CanvasLayer).visible = false
	if hide_tags: _hide_marks()
	if not busy: _poll(rd)
	_apply_camera()
	var sn: Node = main.get("stage_node")
	if sn != null and sn.has_method("update_occlusion"): sn.call("update_occlusion", cam.global_position, pivot(), rd)
	if _toast_t > 0.0:
		_toast_t -= rd
		if _toast_t <= 0.0: _toast_box.visible = false

# ------------------------------------------------------------------ taking the picture

## Saves the picture and returns its path ("" if it couldn't). The UI is hidden for the frame that's captured.
func take_picture() -> String:
	if busy or not active: return ""
	busy = true
	_ui.visible = false
	var img: Image = null
	var headless := DisplayServer.get_name() == "headless"   # (tests: nothing is drawn, so a plain picture)
	if big and not headless:
		img = await _render_big()
	else:
		await _drawn()
		if not headless: img = get_viewport().get_texture().get_image()
	if headless:
		var sz := _pic_size()
		img = Image.create(maxi(sz.x, 16), maxi(sz.y, 16), false, Image.FORMAT_RGB8)
		img.fill(Color(0.1, 0.12, 0.2))
	var path := ""
	if img != null and not img.is_empty():
		if img.get_format() != Image.FORMAT_RGB8: img.convert(Image.FORMAT_RGB8)
		path = _new_path()
		if not SaveFile.write_bytes(path, img.save_png_to_buffer(), false, false): path = ""
	busy = false
	if not is_inside_tree(): return path
	_refresh()
	if path != "":
		last_saved = path
		_show_toast(tr("PICTURE SAVED: %s") % ProjectSettings.globalize_path(path), true)
	else:
		_show_toast(tr("COULDN'T SAVE THE PICTURE (disk full or folder read-only?)"), false)
	return path

## After the next frame is drawn (headless there's no drawing: the next frame).
func _drawn() -> void:
	if DisplayServer.get_name() == "headless": await get_tree().process_frame
	else: await RenderingServer.frame_post_draw

func _new_path() -> String:
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var base := DIR.path_join("clobberstone_%s%s" % [stamp, "_2x" if big else ""])
	var path := base + ".png"
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s_%d.png" % [base, n]
		n += 1
	return path

## The picture at 2x the window's size: the same world from a copy of the camera in a SubViewport, with the look
## and the frame drawn over it the same way (its 2D is laid out at the window's size and scaled up).
func _render_big() -> Image:
	var vp := get_viewport()
	var sv := SubViewport.new()
	sv.size = _pic_size()
	sv.size_2d_override = Vector2i(vp.get_visible_rect().size)
	sv.size_2d_override_stretch = true
	sv.world_3d = vp.find_world_3d()
	sv.msaa_3d = vp.msaa_3d
	sv.screen_space_aa = vp.screen_space_aa
	sv.use_taa = vp.use_taa
	sv.use_debanding = vp.use_debanding
	sv.scaling_3d_scale = 1.0
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c := Camera3D.new()
	c.fov = cam.fov
	c.near = cam.near
	c.far = cam.far
	c.cull_mask = cam.cull_mask
	c.attributes = cam.attributes
	c.environment = cam.environment
	sv.add_child(c)
	add_child(sv)
	c.global_transform = cam.global_transform
	c.current = true
	var ov := _make_overlays(sv, 100)
	_overlays.append(ov)
	_refresh()
	for i in 3: await _drawn()
	var img := sv.get_texture().get_image()
	_overlays.erase(ov)
	sv.queue_free()
	return img

# ------------------------------------------------------------------ the look and the frame

## A look layer and a frame layer in parent (photo mode's own, or the 2x picture's SubViewport).
func _make_overlays(parent: Node, at: int) -> Array:
	var ll := CanvasLayer.new()
	ll.layer = at
	ll.set_meta("photo_mode", true)
	parent.add_child(ll)
	var grade := ColorRect.new()
	grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://view/photo_look.gdshader")
	grade.material = mat
	ll.add_child(grade)
	var fl := CanvasLayer.new()
	fl.layer = at + 1
	fl.set_meta("photo_mode", true)
	parent.add_child(fl)
	var frame := Control.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl.add_child(frame)
	var edge := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(1.0, 0.96, 0.86, 0.9)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(6)
	edge.add_theme_stylebox_override("panel", sb)
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	edge.offset_left = 26; edge.offset_top = 26; edge.offset_right = -26; edge.offset_bottom = -26
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(edge)
	if ResourceLoader.exists("res://assets/ui/logo.png"):
		var logo := TextureRect.new()
		logo.texture = load("res://assets/ui/logo.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.anchor_left = 1.0; logo.anchor_right = 1.0; logo.anchor_top = 1.0; logo.anchor_bottom = 1.0
		logo.offset_left = -390; logo.offset_right = -44; logo.offset_top = -238; logo.offset_bottom = -40
		logo.modulate = Color(1, 1, 1, 0.92)
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(logo)
	return [grade, frame]

# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 120
	_ui.set_meta("photo_mode", true)
	add_child(_ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.theme()
	_ui.add_child(root)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.08, 0.2, 0.82), Color(1.0, 0.85, 0.35, 0.9), 3, 14, 0))
	panel.position = Vector2(36, 36)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	var title := UiTheme.title(tr("PHOTO MODE"), 40)
	v.add_child(title)
	for r in ROWS.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.flat = true
		b.custom_minimum_size = Vector2(500, 38)
		b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("hover", UiTheme.box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 8, 0))
		b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		var h := HBoxContainer.new()
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 10; h.offset_right = -10
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(h)
		var nl := Label.new()
		nl.text = tr(String(ROWS[r]))
		nl.custom_minimum_size = Vector2(230, 0)
		nl.add_theme_font_size_override("font_size", UiTheme.fs(22))
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(nl)
		var vl := Label.new()
		vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vl.add_theme_font_size_override("font_size", UiTheme.fs(22))
		vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		h.add_child(vl)
		b.gui_input.connect(_row_click.bind(r))
		v.add_child(b)
		_row_labels.append([nl, vl, b])
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 8)
	v.add_child(bh)
	for it in [["TAKE PICTURE", take_picture], ["EXIT", close]]:
		var b := Button.new()
		b.text = tr(String(it[0]))
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", UiTheme.fs(20))
		b.pressed.connect(it[1])
		bh.add_child(b)
	if OS.has_feature("pc"):
		_folder_btn = Button.new()
		_folder_btn.text = tr("OPEN FOLDER")
		_folder_btn.focus_mode = Control.FOCUS_NONE
		_folder_btn.add_theme_font_size_override("font_size", UiTheme.fs(20))
		_folder_btn.pressed.connect(open_folder)
		bh.add_child(_folder_btn)
	var hint_box := PanelContainer.new()   # (a dark strip behind the keys: they read over a bright stage)
	hint_box.add_theme_stylebox_override("panel", UiTheme.box(Color(0.03, 0.04, 0.12, 0.66), Color(0, 0, 0, 0), 0, 12, 0))
	hint_box.anchor_left = 0.5; hint_box.anchor_right = 0.5; hint_box.anchor_top = 1.0; hint_box.anchor_bottom = 1.0
	hint_box.offset_bottom = -14
	hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hint_box)
	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", UiTheme.fs(19))
	_hint.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.1))
	_hint.add_theme_constant_override("outline_size", 6)
	_hint.text = tr("Move: WASD / left stick    Turn: mouse drag, IJKL / right stick    Zoom: wheel, U O / triggers    Lower / raise: Q E / LB RB") \
		+ "\n" + tr("Roll: Z C    Field of view: - =    Settings: arrows / D-pad    Target: Tab / Y    Picture: Space / A    Hide this: H / X    Reset: R / stick click    Exit: Esc / B")
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.add_child(_hint)
	_toast_box = PanelContainer.new()
	_toast_box.add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.08, 0.2, 0.9), Color(1.0, 0.85, 0.35, 0.9), 3, 12, 0))
	_toast_box.anchor_left = 0.5; _toast_box.anchor_right = 0.5; _toast_box.anchor_top = 1.0; _toast_box.anchor_bottom = 1.0
	_toast_box.offset_bottom = -112   # (above the keys strip, clear of the settings panel)
	_toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toast_box.visible = false
	root.add_child(_toast_box)
	_toast = Label.new()
	_toast.add_theme_font_size_override("font_size", UiTheme.fs(22))
	_toast.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_toast_box.add_child(_toast)

func _row_click(e: InputEvent, r: int) -> void:
	if not (e is InputEventMouseButton and (e as InputEventMouseButton).pressed): return
	var mb := e as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT: return
	row = r
	change(1 if mb.button_index == MOUSE_BUTTON_LEFT else -1)
	get_viewport().set_input_as_handled()

func _show_toast(text: String, ok: bool) -> void:
	if _toast == null: return
	var more := ""
	if ok and OS.has_feature("pc"): more = "\n" + tr("F / Back: open the folder")
	_toast.text = text + more
	_toast.modulate = Color(1, 1, 1) if ok else Color(1, 0.6, 0.5)
	_toast_box.visible = true
	_toast_t = TOAST_SECS

## Everything on screen from the current settings.
func _refresh() -> void:
	if _ui != null:
		_ui.visible = ui_on and not busy
		for r in _row_labels.size():
			var nl: Label = _row_labels[r][0]
			var vl: Label = _row_labels[r][1]
			vl.text = ("<  %s  >" % _value(r)) if r == row else _value(r)
			var col := Color(1.0, 0.85, 0.35) if r == row else Color(0.92, 0.94, 1.0)
			nl.add_theme_color_override("font_color", col)
			vl.add_theme_color_override("font_color", col)
	for ov in _overlays:
		var grade: ColorRect = ov[0]
		if not is_instance_valid(grade): continue
		grade.visible = look != 0
		var mat := grade.material as ShaderMaterial
		mat.set_shader_parameter("look", look)
		mat.set_shader_parameter("vignette", 0.85 if look == 5 else 0.0)
		(ov[1] as Control).visible = frame_on
