## CAPTIONS (Options > ACCESSIBILITY): what the announcer (ANNOUNCER) or everyone (ALL) just said, as short subtitles at
## the bottom centre above the player cards. Fighter lines start with the fighter's name in their player colour
## ("ZAZZY: Zap!"). Each line fades out once its clip has played; at most MAX_LINES at a time, a seat's new line
## replaces its old one. Moves up above the results box while that shows, and hides under the pause menu.
## The text comes from data/captions.json (tools/make_captions.py, from the voice scripts); zh_CN in the locale files.
## Sfx.line_played feeds it (main.gd makes one per fight; tests/captions_test.gd).
class_name Captions
extends CanvasLayer

const DATA := "res://data/captions.json"
const MAX_LINES := 3
const MIN_SECS := 1.6        # shortest time on screen ("Ha!")
const HOLD_SECS := 0.7       # kept up after the clip ends
const FADE_SECS := 0.3
const CARD_GAP := 14.0       # above the player cards
const CARD_H := 120.0        # the card row's height at HUD SIZE 100% (hud.gd setup: offset_top -120)

static var _text := {}       # {"announcer": {name: text}, "fighters": {"who/event_n": text}}

var main: Node = null        # main.gd: its hud (results box, cards) and pause menu
var box: VBoxContainer
var _lines: Array = []       # [{node, seat, until (_t), text}], oldest first
var _t := 0.0                # seconds shown so far: real time, stopped while paused (the voices pause too)

## The English text of a line (who "announcer" + a file name, or a fighter id + "who/event_n"); "" if none.
static func text_of(who: String, line: String) -> String:
	if _text.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
		_text = d if d is Dictionary else {"announcer": {}, "fighters": {}}
	var part: Dictionary = _text.get("announcer" if who == "announcer" else "fighters", {})
	return str(part.get(line, ""))

## Whether a line from this speaker is captioned under the current setting (0 off, 1 announcer, 2 all).
static func wanted(who: String) -> bool:
	var m := GameConfig.captions_mode()
	return m >= 2 or (m == 1 and who == "announcer")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # (so it can hide itself while the game is paused)
	box = VBoxContainer.new()
	box.anchor_left = 0.0; box.anchor_right = 1.0
	box.anchor_top = 1.0; box.anchor_bottom = 1.0
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.alignment = BoxContainer.ALIGNMENT_END
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_place()

## Connect to the scene's sound player.
func listen(sfx: Sfx) -> void:
	sfx.line_played.connect(show_line)

## A line just started playing: seat -1 for the announcer. secs: the clip's length.
func show_line(seat: int, who: String, line: String, secs: float) -> void:
	if not wanted(who): return
	var en := text_of(who, line)
	if en == "": return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pan := PanelContainer.new()
	var sb := UiTheme.box(Color(UiTheme.INK, 0.78), Color(1, 1, 1, 0.18), 2, 12, 0)
	sb.content_margin_left = 16; sb.content_margin_right = 16; sb.content_margin_top = 4; sb.content_margin_bottom = 6
	pan.add_theme_stylebox_override("panel", sb)
	pan.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pan.add_child(row)
	var px := int(28 * GameConfig.hud_k())
	var who_txt: String = String(TranslationServer.translate("ANNOUNCER")) if seat < 0 else who.to_upper()
	var name_l := _label(who_txt + ("：" if TranslationServer.get_locale().begins_with("zh") else ": "), px, UiTheme.GOLD if seat < 0 else FighterView.player_color(seat).lerp(Color.WHITE, 0.15))
	row.add_child(name_l)
	row.add_child(_label(String(TranslationServer.translate(en)), px, UiTheme.CREAM))
	for l in _lines.duplicate():   # this speaker's last line gives way
		if int(l["seat"]) == seat: _drop(l)
	while _lines.size() >= MAX_LINES: _drop(_lines[0])
	box.add_child(pan)
	_lines.append({"node": pan, "seat": seat, "until": _t + maxf(secs + HOLD_SECS, MIN_SECS), "text": en})
	_place()

## The lines on screen now (English text, oldest first): for tests.
func shown() -> Array:
	var out: Array = []
	for l in _lines: out.append(str(l["text"]))
	return out

func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", UiTheme.INK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _drop(l: Dictionary) -> void:
	_lines.erase(l)
	var n: Node = l["node"]
	if is_instance_valid(n): n.queue_free()

## Bottom edge: above the player cards, or above the results box while it shows (it sits over the lower middle).
func _place() -> void:
	if box == null: return
	var bottom := -(CARD_H * GameConfig.hud_k() + CARD_GAP)
	var hud: Variant = main.get("hud") if main != null else null
	if hud is Hud and (hud as Hud).results != null and is_instance_valid((hud as Hud).results) and (hud as Hud).results.visible:
		var top := (hud as Hud).results.get_global_rect().position.y
		var vh := get_viewport().get_visible_rect().size.y if get_viewport() != null else 1080.0
		bottom = minf(bottom, top - vh - 10.0)
	box.offset_top = bottom
	box.offset_bottom = bottom

func _process(d: float) -> void:
	if not get_tree().paused: _t += d / maxf(Engine.time_scale, 0.05)   # (the KO slow motion doesn't stretch them)
	for l in _lines.duplicate():
		var left: float = float(l["until"]) - _t
		var n: Control = l["node"]
		if left <= 0.0: _drop(l)
		elif is_instance_valid(n): n.modulate.a = clampf(left / FADE_SECS, 0.0, 1.0)
	var hide := GameConfig.captions_mode() == 0 or get_tree().paused
	if main != null:
		var hud: Variant = main.get("hud")
		if main.get("pause_menu") != null or main.get("photo") != null: hide = true
		if hud is CanvasLayer and not (hud as CanvasLayer).visible: hide = true
	box.visible = not hide and not _lines.is_empty()
	if box.visible: _place()
