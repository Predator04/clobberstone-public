## Off-screen stone arrows: a small arrow at the screen edge, in the stone's colour, pointing toward every free
## Clobberstone the camera can't see (stones hidden behind walls show through them instead, StoneLook's x-ray).
## Also shows the "FAST-FORWARD" chip while main.gd runs a CPU-only finish at triple speed (main.ff_on).
## Added by main.gd (_ready, after the HUD); reads main.state / main.camera every frame, view only.
class_name StoneArrows
extends CanvasLayer

const MARGIN := 46.0      # arrow tip this far in from the screen edge (px)
const SIZE := 22.0
const BOTTOM_KEEP := 0.24 # the player panels cover the bottom of the screen: arrows stay above them

var main: Node
var canvas: Control
var ff_label: Label
var _arrows: Array = []   # [position, angle, colour] drawn this frame
var _marks: Array = []    # off-screen fighters: [position, angle, colour, text]
var _cards: Array[Rect2] = []
var _cards_at := -1
const MARK_MARGIN := 64.0 # a fighter badge's centre this far in from the edge
const MARK_R := 30.0
const MARK_SLACK := 40.0  # a fighter this far (px) past the edge still counts as on screen (half of them shows)

## main.gd fast-forward: a local fight (not online, the demo, training, the tutorial or a replay) still being fought
## in which every human seat is out (knocked out, ghosts off) while CPUs fight on. main runs the sim at x3 until
## the round ends.
static func cpu_only_left(m: Node) -> bool:
	var s: SimState = m.get("state")
	if s == null or s.round_over > 0 or s.training == 1 or Sim.ghosts_on(s) or Sim.respawn_on(s): return false   # (the KO race: they'll be back)
	if m.get("net") != null or m.get("demo") or m.get("training") or m.get("replaying") or m.get("tutorial") != null: return false
	var slots: Array = m.get("slots")
	var humans := 0
	for p in mini(slots.size(), s.fighters.size()):
		var f: PackedInt32Array = s.fighters[p]
		if str(slots[p]["kind"]) != "human" or f[D.F_ACTIVE] == 0: continue
		humans += 1
		if f[D.F_HP] > 0 or f[D.F_STATE] == D.S_HELP: return false
	return humans > 0

func _ready() -> void:
	layer = 6
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_arrows)
	add_child(canvas)
	ff_label = Label.new()
	ff_label.text = "FAST-FORWARD  >>"
	ff_label.add_theme_font_size_override("font_size", 30)
	ff_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.5))
	ff_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.08))
	ff_label.add_theme_constant_override("outline_size", 10)
	ff_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	ff_label.position.y = 150
	ff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ff_label.visible = false
	add_child(ff_label)

func _process(_delta: float) -> void:
	_arrows.clear()
	_marks.clear()
	if main == null or not is_instance_valid(main): return
	var s: SimState = main.get("state")
	var cam: Camera3D = main.get("camera")
	var hide: bool = main.get("no_hud") == true
	ff_label.visible = not hide and main.get("ff_on") == true
	if ff_label.visible:
		ff_label.size.x = canvas.size.x
		ff_label.position.x = 0.0
		ff_label.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 160.0)
	if s == null or cam == null or hide or s.round_over > 0:
		_redraw_if_needed()
		return
	var rect := canvas.get_rect()
	var w := rect.size.x
	var full_h := rect.size.y
	# the player cards (the HUD's card rects): a stone under one counts as hidden; the arrows' box ends just above them
	# (looked up twice a second: the cards don't move)
	if _cards_at < 0 or Engine.get_process_frames() - _cards_at > 30:
		_cards_at = Engine.get_process_frames()
		_cards.clear()
		var hud: Variant = main.get("hud")
		if hud != null and is_instance_valid(hud) and (hud as CanvasLayer).visible:
			for ui in hud.get("panels"):
				var slot: Control = ui.get("panel")
				if slot == null or not is_instance_valid(slot) or not slot.is_visible_in_tree(): continue
				_cards.append(slot.get_global_rect())
	var cards := _cards
	var card_top := full_h
	for r in cards: card_top = minf(card_top, r.position.y)
	var h := card_top - 6.0 if not cards.is_empty() else full_h * (1.0 - BOTTOM_KEEP)
	var c := Vector2(w * 0.5, h * 0.5)
	var half := Vector2(w * 0.5 - MARGIN, h * 0.5 - MARGIN)
	for g in s.stones.size():
		var st: PackedInt32Array = s.stones[g]
		if st[D.G_STATE] != D.GS_FREE: continue
		var wp := FighterView.sim_to_world(st[D.G_X], st[D.G_Y] + 300, st[D.G_Z])
		var behind := cam.is_position_behind(wp)
		var sp := cam.unproject_position(wp)
		if not behind and sp.x >= 0.0 and sp.x <= w and sp.y >= 0.0 and sp.y <= full_h:   # in the viewport...
			var covered := false
			for r in cards:
				if r.has_point(sp): covered = true
			if not covered: continue   # ... and not under a card: on screen
		var d := sp - c
		if behind: d = -d
		if d.length() < 0.001: d = Vector2(0, 1)
		# where the line from the centre toward the stone meets the inset screen edge
		var k := minf(half.x / maxf(absf(d.x), 0.001), half.y / maxf(absf(d.y), 0.001))
		_arrows.append([c + d * k, d.angle(), StoneLook.color(g), g])
	# fighters the camera has lost (knocked far out, or behind it): a badge in the player's colour at the screen edge
	var tags: Variant = main.get("tags")
	var half_m := Vector2(w * 0.5 - MARK_MARGIN, h * 0.5 - MARK_MARGIN)
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0 or f[D.F_STATE] == D.S_KO: continue
		var tall: int = FighterDB.defs[f[D.F_CHAR]]["hurt_height"]
		var wp := FighterView.sim_to_world(f[D.F_X], f[D.F_Y] + tall / 2, f[D.F_Z])
		var behind := cam.is_position_behind(wp)
		var sp := cam.unproject_position(wp)
		if not behind and sp.x >= -MARK_SLACK and sp.x <= w + MARK_SLACK and sp.y >= -MARK_SLACK and sp.y <= full_h + MARK_SLACK: continue
		var d := sp - c
		if behind: d = -d
		if d.length() < 0.001: d = Vector2(0, 1)
		var k := minf(half_m.x / maxf(absf(d.x), 0.001), half_m.y / maxf(absf(d.y), 0.001))
		var text := "%dP" % (p + 1)
		if tags is Array and p < (tags as Array).size() and is_instance_valid(tags[p]):
			text = str(tags[p].get_meta("short", tags[p].get_meta("label", text))).get_slice("\n", 0)
		_marks.append([c + d * k, d.angle(), FighterView.player_color(p), text])
	_redraw_if_needed()

## Redraw only while there is something to draw (and once more after, to clear it): most frames there is nothing.
var _drew := false
func _redraw_if_needed() -> void:
	var any := not _arrows.is_empty() or not _marks.is_empty()
	if any or _drew: canvas.queue_redraw()
	_drew = any

func _draw_arrows() -> void:
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 140.0)
	var assist := AssistMarks.on()
	var sz := SIZE * GameConfig.hud_k() * (1.25 if assist else 1.0)
	for a in _arrows:
		var p: Vector2 = a[0]
		var ang: float = a[1]
		var col: Color = a[2]
		var fwd := Vector2.from_angle(ang)
		var side := fwd.orthogonal()
		var tip := p + fwd * sz * 0.6
		var pts := PackedVector2Array([tip, p - fwd * sz * 0.6 + side * sz * 0.7, p - fwd * sz * 0.25, p - fwd * sz * 0.6 - side * sz * 0.7])
		var ink := Color(0.05, 0.04, 0.08, 0.85)
		var out := PackedVector2Array()
		for q in pts: out.append(p + (q - p) * 1.28)
		canvas.draw_colored_polygon(out, ink)
		canvas.draw_colored_polygon(pts, Color(col, pulse))
		# the stone itself, a pebble behind the arrow
		var ball := p - fwd * sz * 1.25
		if assist:   # COLOUR ASSIST: the stone's symbol instead of a plain pebble
			ball = p - fwd * sz * 1.45
			canvas.draw_circle(ball, sz * 0.62, ink)
			canvas.draw_circle(ball, sz * 0.52, Color(col.darkened(0.35), 0.9))
			var r := sz * 0.62
			canvas.draw_texture_rect(AssistMarks.stone_tex(int(a[3])), Rect2(ball - Vector2(r, r), Vector2(r, r) * 2.0), false)
			continue
		canvas.draw_circle(ball, sz * 0.42, ink)
		canvas.draw_circle(ball, sz * 0.3, Color(col.lerp(Color.WHITE, 0.25), pulse))
	var fnt: Font = UiTheme.font()
	for mk in _marks:
		var p: Vector2 = mk[0]
		var fwd := Vector2.from_angle(mk[1])
		var side := fwd.orthogonal()
		var col: Color = mk[2]
		var ink := Color(0.05, 0.04, 0.08, 0.9)
		var tip := p + fwd * (MARK_R + 20.0)
		canvas.draw_colored_polygon(PackedVector2Array([tip + fwd * 5.0, p + fwd * (MARK_R - 6.0) + side * 22.0, p + fwd * (MARK_R - 6.0) - side * 22.0]), ink)
		canvas.draw_circle(p, MARK_R + 5.0, ink)
		canvas.draw_colored_polygon(PackedVector2Array([tip, p + fwd * (MARK_R - 4.0) + side * 15.0, p + fwd * (MARK_R - 4.0) - side * 15.0]), col)
		canvas.draw_circle(p, MARK_R, col.darkened(0.25))
		canvas.draw_circle(p, MARK_R - 5.0, col.lerp(Color.WHITE, 0.1 + 0.15 * pulse))
		var text: String = mk[3]
		var fs := 26 if text.length() <= 2 else 19
		var ts := fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var at := p + Vector2(-ts.x * 0.5, fnt.get_ascent(fs) * 0.5 - fnt.get_descent(fs) * 0.5)
		canvas.draw_string_outline(fnt, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, ink)
		canvas.draw_string(fnt, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
