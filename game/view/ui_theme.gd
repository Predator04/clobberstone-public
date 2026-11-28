## The cartoon UI style shared by the menus, the pause screens and the HUD: Luckiest Guy for anything
## shouted (titles, buttons, names), chunky gold "slab" buttons that stand up off the screen (a solid navy
## side under them) and sink when pressed, slightly slanted for a fighting-game feel, cream slab panels,
## outlined and extruded text, and juice() for the pop when a button is focused or pressed. UiTheme.theme() goes on the root Control of a screen; the helpers make the
## pieces that need more than the theme.
class_name UiTheme

const INK := Color(0.09, 0.12, 0.31)         # navy outline / dark text
const GOLD := Color(1.0, 0.79, 0.24)
const GOLD_HI := Color(1.0, 0.88, 0.45)
const ORANGE := Color(1.0, 0.55, 0.16)
const CREAM := Color(1.0, 0.96, 0.87)
const SKY := Color(0.37, 0.78, 1.0)
const DIM := Color(0.04, 0.05, 0.14, 0.72)
const P_COLORS := [Color(0.95, 0.27, 0.23), Color(0.22, 0.55, 0.98), Color(0.3, 0.85, 0.4), Color(0.98, 0.8, 0.22)]
## A seat's colour in the menus and UI (the colour-blind set when that option is on). Read this, never P_COLORS directly.
static func p_color(p: int) -> Color:
	var i := clampi(p, 0, 3)
	return FighterView.PLAYER_COLORS_CB[i] if GameConfig.cb() else P_COLORS[i]

## Player-facing names for the three-stone transformation and its moves. Every HUD line, menu, move list
## and help text builds its wording from these, so renaming them is a one-line edit here.
const TERM_MODE := "Clobber Mode"     # the transformation ("CLOBBER MODE!", "in Clobber Mode")
const TERM_BURST := "Clobber Burst"   # its two big moves (Attack + Jump, Action + Jump)
const TERM_DRIVE := "Clobber Drive"   # its ranged shot (Attack at range)

static var _font: Font = null
static var _theme: Theme = null

static func font() -> Font:
	if _font == null:
		if ResourceLoader.exists("res://assets/ui/fonts/LuckiestGuy.ttf"):
			var f: FontFile = load("res://assets/ui/fonts/LuckiestGuy.ttf")
			f.fallbacks = [ThemeDB.fallback_font]   # stars, curly quotes and the like aren't in Luckiest Guy
			_font = f
			_set_cjk_fallbacks(f, true)   # (and Chinese / Japanese, from Noto Sans SC / JP Bold)
		else:
			_font = ThemeDB.fallback_font
	return _font

## "NAME: VALUE" in the player's language (each side translated on its own; numbers pass through).
static func tr_pair(t: String) -> String:
	var i := t.find(": ")
	if i < 0: return TranslationServer.translate(t)
	return TranslationServer.translate(t.substr(0, i)) + ": " + TranslationServer.translate(t.substr(i + 2))

static var _cjk := {}   # "SC-Bold" / "JP-Regular" ... -> FontFile
## Noto Sans SC or JP (regular / bold), subset to the characters the translations use; null if it isn't there.
## The family follows the language (Han glyph shapes differ: Japanese text gets JP, the rest SC); other = the other one.
static func cjk_font(bold := false, other := false) -> Font:
	var ja := TranslationServer.get_locale().begins_with("ja")
	var fam := "JP" if ja != other else "SC"
	var key := "%s-%s" % [fam, "Bold" if bold else "Regular"]
	if not _cjk.has(key):
		_cjk[key] = null
		var path := "res://assets/ui/fonts/NotoSans%s.otf" % key
		if ResourceLoader.exists(path):
			var ff: FontFile = load(path)
			ff.oversampling = 1.0   # fixed: scale tweens (juice, pops) would re-rasterize thousands-of-glyph CJK text every frame
			_cjk[key] = ff
	return _cjk[key]

## A font's CJK fallbacks: the language's Noto family first, the other one behind it (the LANGUAGE option shows
## 简体中文 and 日本語 whatever the language is); other fallbacks stay in front.
static func _set_cjk_fallbacks(f: Font, bold: bool) -> void:
	var fb: Array[Font] = []
	for x in f.fallbacks:
		if not _cjk.values().has(x): fb.append(x)
	for other in [false, true]:
		var c := cjk_font(bold, other)
		if c != null: fb.append(c)
	f.fallbacks = fb

## Chinese / Japanese text in the body font too: Noto Sans behind Godot's default font (again on a language change).
static func add_cjk_fallback() -> void:
	var base := ThemeDB.fallback_font
	if base != null: _set_cjk_fallbacks(base, false)
	if _font != null and _font != base: _set_cjk_fallbacks(_font, true)

static func box(bg: Color, border: Color, bw := 4, radius := 18, shadow := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(INK, 0.55) if shadow > 0 else Color(0, 0, 0, 0)
	s.shadow_size = 0
	s.shadow_offset = Vector2(0, shadow)
	if shadow > 0: s.shadow_size = 1
	s.content_margin_left = 22; s.content_margin_right = 22
	s.content_margin_top = 10; s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s

## A slab: a rounded box with a solid navy side below it, so it looks like a raised 3D block.
## depth = how far it stands up (px); a pressed slab uses a small depth and sinks (see theme()).
static func slab(bg: Color, border := INK, depth := 8, radius := 18, bw := 4, skew := 0.0) -> StyleBoxFlat:
	var s := box(bg, border, bw, radius, 0)
	s.shadow_color = INK
	s.shadow_size = 1
	s.shadow_offset = Vector2(0, depth)
	s.skew = Vector2(skew, 0)
	return s

const BTN_SKEW := 0.1

static func theme() -> Theme:
	if _theme != null: return _theme
	var t := Theme.new()
	t.default_font = ThemeDB.fallback_font
	t.default_font_size = 22
	# buttons
	t.set_font("font", "Button", font())
	t.set_font_size("font_size", "Button", 28)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(INK, 0.45))
	t.set_stylebox("normal", "Button", slab(GOLD, INK, 8, 18, 4, BTN_SKEW))
	t.set_stylebox("hover", "Button", slab(GOLD_HI, INK, 8, 18, 4, BTN_SKEW))
	var down := slab(ORANGE, INK, 2, 18, 4, BTN_SKEW)
	down.expand_margin_top = -6.0      # the whole button sinks onto its base
	down.content_margin_top += 6.0
	down.content_margin_bottom -= 6.0
	t.set_stylebox("pressed", "Button", down)
	t.set_stylebox("hover_pressed", "Button", down)
	t.set_stylebox("disabled", "Button", slab(Color(0.75, 0.75, 0.78), Color(INK, 0.5), 4, 18, 4, BTN_SKEW))
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color.WHITE
	focus.set_border_width_all(5)
	focus.set_corner_radius_all(22)
	focus.set_expand_margin_all(6)
	focus.expand_margin_bottom = 14.0   # (around the slab's side too)
	focus.skew = Vector2(BTN_SKEW, 0)
	focus.anti_aliasing = true
	t.set_stylebox("focus", "Button", focus)
	# panels and popups: cream slabs
	t.set_stylebox("panel", "PanelContainer", slab(CREAM, INK, 10, 24, 5))
	t.set_stylebox("panel", "Panel", slab(CREAM, INK, 10, 24, 5))
	# labels: plain font, outlined so they read over the art
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 6)
	# line edits, checkboxes, option buttons
	t.set_stylebox("normal", "LineEdit", box(Color.WHITE, INK, 3, 12, 0))
	t.set_stylebox("focus", "LineEdit", box(Color.WHITE, ORANGE, 4, 12, 0))
	t.set_color("font_color", "LineEdit", INK)
	t.set_font_size("font_size", "LineEdit", 24)
	t.set_font("font", "CheckBox", font())
	t.set_font_size("font_size", "CheckBox", 24)
	t.set_color("font_color", "CheckBox", Color.WHITE)
	t.set_color("font_hover_color", "CheckBox", GOLD_HI)
	t.set_color("font_focus_color", "CheckBox", GOLD_HI)
	t.set_color("font_pressed_color", "CheckBox", Color.WHITE)
	t.set_color("font_outline_color", "CheckBox", INK)
	t.set_constant("outline_size", "CheckBox", 6)
	t.set_font("font", "OptionButton", font())
	t.set_font_size("font_size", "OptionButton", 24)
	t.set_stylebox("normal", "OptionButton", slab(GOLD, INK, 6, 14, 4))
	t.set_stylebox("hover", "OptionButton", slab(GOLD_HI, INK, 6, 14, 4))
	t.set_stylebox("pressed", "OptionButton", slab(ORANGE, INK, 2, 14, 4))
	t.set_stylebox("focus", "OptionButton", focus)
	t.set_color("font_color", "OptionButton", INK)
	t.set_color("font_hover_color", "OptionButton", INK)
	t.set_color("font_focus_color", "OptionButton", INK)
	# progress bars (stats): navy track, gold fill
	t.set_stylebox("background", "ProgressBar", box(Color(INK, 0.85), INK, 2, 8, 0))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, INK, 2, 8, 0))
	t.set_font_size("font_size", "TooltipLabel", 20)
	_theme = t
	return t

## A shouted line: Luckiest Guy, a colour, a thick navy outline.
## TEXT SIZE: LARGE (Options > ACCESSIBILITY; on by default on a handheld) draws small print bigger, for a 7-inch
## 1080p screen or a TV across the room: anything under 26 px goes up 3 px and to at least 22 px. Titles and big
## labels are left alone. Every small font size in the menus and the HUD goes through this.
## bump: dense places (a grid of cards, a row of buttons that only just fits) pass 1 or 2 and get only that much
## bigger, or 0 to stay as they are.
static func fs(size: int, bump := 3) -> int:
	if size >= 26 or bump <= 0 or not GameConfig.text_big(): return size
	if bump < 3: return size + bump
	return mini(26, maxi(22, size + 3))

static func title(text: String, size := 64, col := GOLD, bump := 3) -> Label:
	size = fs(size, bump)
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", INK)
	l.add_theme_constant_override("outline_size", maxi(6, size / 5))
	# extruded: a solid navy copy of the text just below it (not for navy text, where it would just smudge)
	if col == INK: return l
	l.add_theme_color_override("font_shadow_color", INK)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(2, size / 12))
	l.add_theme_constant_override("shadow_outline_size", maxi(6, size / 5))
	return l

## Straight (unslanted) slab styles for a button that holds a picture (stage cards), so the picture fits the box.
static func unskew(b: Control) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var sb: StyleBox = theme().get_stylebox(st, "Button")
		if sb is StyleBoxFlat:
			var c := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			c.skew = Vector2.ZERO
			b.add_theme_stylebox_override(st, c)

## The pop: a button grows a little when focused or hovered, and squashes when pressed.
static func juice(c: Control) -> void:
	if c.has_meta("juiced"): return
	c.set_meta("juiced", true)
	var to := func(sc: float, secs: float) -> void:
		if not c.is_inside_tree(): return
		c.pivot_offset = c.size * 0.5
		var tw := c.create_tween()
		tw.tween_property(c, "scale", Vector2.ONE * sc, secs).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	c.focus_entered.connect(func(): to.call(_pop_scale(c), 0.18))
	c.focus_exited.connect(func(): to.call(1.0, 0.12))
	if c is BaseButton:
		(c as BaseButton).button_down.connect(func(): to.call(2.0 - _pop_scale(c), 0.06))
		(c as BaseButton).button_up.connect(func(): to.call(_pop_scale(c) if c.has_focus() else 1.0, 0.18))

## How much a focused button grows: 6%, but inside a scrolling list (where the edges get clipped) at most
## ~8 px on each side, so wide rows and tall cards don't spill out of the list.
static func _pop_scale(c: Control) -> float:
	var grow := minf(0.06, 32.0 / maxf(c.size.x, 1.0))   # (very wide rows: 16 px a side at most anywhere)
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			grow = minf(grow, minf(16.0 / maxf(c.size.x, 1.0), 12.0 / maxf(c.size.y, 1.0)))
			break
		p = p.get_parent()
	return 1.0 + grow

## juice() every button under a node (call after building a screen).
static func juice_tree(n: Node) -> void:
	if n is BaseButton: juice(n)
	for ch in n.get_children(): juice_tree(ch)

## Ordinary text (the plain font; dark on cream panels when dark = true).
static func body(text: String, size := 22, dark := false, bump := 3) -> Label:
	size = fs(size, bump)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if dark:
		l.add_theme_color_override("font_color", INK)
		l.add_theme_constant_override("outline_size", 0)
	return l

## A stat bar: label + a chunky bar, 0..1.
static func stat(label: String, value: float, col := GOLD, dark := true) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(96, 0)
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", 20)
	if dark:
		l.add_theme_color_override("font_color", INK)
		l.add_theme_constant_override("outline_size", 0)
	h.add_child(l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = clampf(value, 0.06, 1.0)
	bar.custom_minimum_size = Vector2(0, 18)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", box(col, INK, 2, 8, 0))
	h.add_child(bar)
	return h

static var _knobs: Array = [null, null]
## The slider knob: a gold pebble with a navy rim and a shine (hi: the brighter one for focus / hover).
static func knob(hi := false) -> Texture2D:
	var i := 1 if hi else 0
	if _knobs[i] == null:
		var n := 44
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var c := Vector2(n, n) * 0.5 - Vector2(0.5, 0.5)
		var face: Color = GOLD_HI if hi else GOLD
		for y in n:
			for x in n:
				var d := Vector2(x, y).distance_to(c)
				var a := clampf(n * 0.5 - d, 0.0, 1.0)   # (soft edge)
				var col := Color(INK, a)
				if d <= n * 0.5 - 5.0:
					col = face.lerp(Color.WHITE, clampf((c.y - y) / float(n) * 1.2, 0.0, 0.55) if d < n * 0.32 else 0.0)
				img.set_pixel(x, y, col)
		_knobs[i] = ImageTexture.create_from_image(img)
	return _knobs[i]

## A chunky slider for the cartoon screens: a thick navy track, a gold fill and the pebble knob.
static func chunky_slider(sl: Slider) -> void:
	var track := box(Color(INK, 0.92), INK, 3, 10, 0)
	track.content_margin_top = 9; track.content_margin_bottom = 9
	var fill := box(GOLD, INK, 3, 10, 0)
	fill.content_margin_top = 9; fill.content_margin_bottom = 9
	var fill_hi := box(GOLD_HI, INK, 3, 10, 0)
	fill_hi.content_margin_top = 9; fill_hi.content_margin_bottom = 9
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	sl.add_theme_icon_override("grabber", knob())
	sl.add_theme_icon_override("grabber_highlight", knob(true))
	var fo := StyleBoxFlat.new()
	fo.draw_center = false
	fo.border_color = Color.WHITE
	fo.set_border_width_all(4)
	fo.set_corner_radius_all(16)
	fo.set_expand_margin_all(10)
	fo.anti_aliasing = true
	sl.add_theme_stylebox_override("focus", fo)

## A badge: "1P" in a rounded pill of the player's colour.
static func badge(text: String, col: Color, size := 26, bump := 3) -> PanelContainer:
	var p := PanelContainer.new()
	var s := slab(col, INK, 4, 14, 4)
	s.content_margin_left = 12; s.content_margin_right = 12; s.content_margin_top = 2; s.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", s)
	var l := title(text, size, Color.WHITE, bump)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

## The fighter art made by tests/render_fighter_art.gd (assets/ui/fighters/<id>_<kind>.png): kind face / full / power.
static func fighter_art(id: String, kind: String) -> Texture2D:
	var p := "res://assets/ui/fighters/%s_%s.png" % [id, kind]
	return load(p) if ResourceLoader.exists(p) else null

## A fighter's Arcade ending illustration (assets/ui/endings/<id>.jpg, tools/hf/endings_batch.sh), or null.
static func ending_art(id: String) -> Texture2D:
	var p := "res://assets/ui/endings/%s.jpg" % id
	return load(p) if ResourceLoader.exists(p) else null

## A stage's picture for cards and backdrops: the painted one (assets/ui/stagecard_<n>.jpg, tools/install_ui_art.py)
## or, without it, the old screenshot (stage_<n>.jpg). "" if the stage has neither.
static func stage_card(idx: int) -> String:
	for p in ["res://assets/ui/stagecard_%d.jpg" % idx, "res://assets/ui/stage_%d.jpg" % idx]:
		if ResourceLoader.exists(p): return p
	return ""
