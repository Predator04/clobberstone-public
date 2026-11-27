## The pause screen's look (2026-11-25). The frozen fight is blurred and darkened behind it; a slanted comic band in
## the pausing player's colour fills the left with their fighter's action art (Higgsfield), name and seat; the PAUSED
## logo sits over the button column on the right, an info strip (mode, stage, time left) above it and the button hints
## below. main.gd still builds the buttons and the pages (move list, sound, controls): they go in `column`.
## Everything here is view-only: nothing in the sim or the inputs changes.
class_name PauseScreen
extends Control

const ART_DIR := "res://assets/ui/pause/"
const ICONS := ["play", "restart", "home", "scroll", "sound", "pad", "monitor", "shake", "music", "door", "dummy",
	"stones", "chest", "hitbox", "back", "star"]   # icons.png's 4 x 4 grid, in reading order (tools/install_ui_art.py cuts it)
const COL_W := 600.0        # the button column (one column of buttons)
const COL_W_TWO := 920.0    # Training's long list: two columns
const COL_W_PAGE := 1120.0  # a page (move list, sound, controls)
const COL_RIGHT := 80.0     # the column's gap to the right edge
const INTRO := 0.32         # seconds for the band, the art and the logo to come in

var column: VBoxContainer   # main.gd fills it: the buttons, or a page
var backdrop: ColorRect
var band: ColorRect
var art: TextureRect
var art_shadow: TextureRect
var logo: TextureRect
var info: Label
var hints: Label
var plate: Control          # the fighter's name and seat, bottom left
var page_mode := false
var _t := 0.0
var _art_y := 0.0
var _snd: Array[AudioStreamPlayer] = []
var _quiet := true          # no focus tick for the focus main.gd gives on opening
var stats_text := ""        # set before build(): a line under the name ("DAMAGE 240 · 1 KO")
static var _tex_cache := {}

## Resume: the screen fades out over a moment instead of vanishing (main.gd has already let go of it and unpaused;
## its buttons stop taking input at once).
func fade_out() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in find_children("*", "Control", true, false):
		var cc: Control = c
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cc.focus_mode = Control.FOCUS_NONE
	if get_viewport() != null: get_viewport().gui_release_focus()
	play("whoosh", -8.0, 1.2)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.14)
	if band != null and band.material != null:
		var sm := band.material as ShaderMaterial
		tw.tween_method(func(v: float): sm.set_shader_parameter("reveal", v), 1.0, 0.0, 0.14)
	tw.chain().tween_callback(_free_layer)

## Free the pause layer this screen sits on (or just the screen).
func _free_layer() -> void:
	var p := get_parent()
	if p is CanvasLayer: p.queue_free()
	else: queue_free()

static func tex(path: String) -> Texture2D:
	if _tex_cache.has(path): return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t

## A button icon by name (ICONS), or null when the art isn't installed.
static func icon(name: String) -> Texture2D:
	return tex(ART_DIR + "icon_" + name + ".png")

## The fighter's action art (assets/ui/fighters/<id>_splash.png), else the rendered full-body picture.
static func fighter_splash(id: String) -> Texture2D:
	var t := tex("res://assets/ui/fighters/%s_splash.png" % id)
	return t if t != null else UiTheme.fighter_art(id, "full")

## seat: whose screen (their colour, fighter and buttons); fid / fname: their fighter; info_text: the strip at the top;
## hint_text: the button hints; quick: a rebuild (a setting changed, back from a page): no intro, no whoosh.
func build(seat: int, fid: String, fname: String, info_text: String, hint_text: String, two_cols: bool, quick: bool) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # (in the tree already: offsets too, or it stays 0 x 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.theme()
	var pc: Color = FighterView.player_color(seat) if seat >= 0 else UiTheme.GOLD
	for i in 3:
		var a := AudioStreamPlayer.new()
		a.bus = "Effects"
		add_child(a)
		_snd.append(a)
	# 1. the fight behind, blurred, greyed a little and pushed back into navy, with a vignette
	backdrop = ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bm := ShaderMaterial.new()
	bm.shader = _backdrop_shader()
	bm.set_shader_parameter("amount", 1.0 if quick else 0.0)
	backdrop.material = bm
	add_child(backdrop)
	# 2. the comic band, the player's colour, slanted right edge with a white and a gold stripe
	band = ColorRect.new()
	band.set_anchors_preset(Control.PRESET_FULL_RECT)
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = _band_shader()
	sm.set_shader_parameter("base_col", pc)
	sm.set_shader_parameter("reveal", 1.0 if quick else 0.0)
	var comic := tex(ART_DIR + "bg_comic.png")
	sm.set_shader_parameter("comic", comic)
	sm.set_shader_parameter("has_comic", comic != null)
	band.material = sm
	add_child(band)
	# 3. the fighter: action art with a hard navy shadow behind it
	var at := fighter_splash(fid)
	art_shadow = TextureRect.new()
	art = TextureRect.new()
	for r in [art_shadow, art]:
		var tr_: TextureRect = r
		tr_.texture = at
		tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr_.size = Vector2(700, 1000)
		add_child(tr_)
	art_shadow.modulate = Color(UiTheme.INK, 0.75)
	_art_y = 30.0
	art.position = Vector2(70, _art_y)
	art_shadow.position = art.position + Vector2(18, 14)
	# 4. the name plate: seat badge and the fighter's name
	plate = VBoxContainer.new()
	plate.position = Vector2(56, 900)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(plate as VBoxContainer).add_theme_constant_override("separation", -6)
	var badge := UiTheme.badge("P%d" % (seat + 1) if seat >= 0 else "P1", pc.lerp(UiTheme.INK, 0.15), 26)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	plate.add_child(badge)
	var nm := UiTheme.title(fname.to_upper(), 64 if fname.length() <= 14 else 50, Color.WHITE)
	plate.add_child(nm)
	if stats_text != "":
		var st := UiTheme.title(stats_text, 24, UiTheme.GOLD_HI)
		st.add_theme_constant_override("shadow_offset_y", 2)
		plate.add_child(st)
		plate.position.y -= 26.0
	add_child(plate)
	# 5. the info strip (top right) and the PAUSED logo under it
	info = UiTheme.title(info_text, 24, UiTheme.CREAM)
	info.add_theme_constant_override("shadow_offset_y", 2)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.anchor_left = 1.0; info.anchor_right = 1.0
	info.offset_left = -900; info.offset_right = -COL_RIGHT; info.offset_top = 26
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info)
	logo = TextureRect.new()
	logo.texture = tex("res://assets/ui/callouts/paused.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.size = Vector2(560, 210)
	add_child(logo)
	if logo.texture == null:   # (no art installed: the old shouted title)
		var lt := UiTheme.title("PAUSED", 96)
		lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lt.set_anchors_preset(Control.PRESET_FULL_RECT)
		logo.add_child(lt)
	# 6. the column main.gd fills, and the button hints under it
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.anchor_left = 1.0; column.anchor_right = 1.0
	column.anchor_top = 0.0; column.anchor_bottom = 1.0
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(column)
	hints = UiTheme.title(hint_text, 22, Color(1, 1, 1, 0.85))
	hints.add_theme_constant_override("shadow_offset_y", 2)
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hints.anchor_left = 1.0; hints.anchor_right = 1.0; hints.anchor_top = 1.0; hints.anchor_bottom = 1.0
	hints.offset_left = -1100; hints.offset_right = -COL_RIGHT; hints.offset_top = -62; hints.offset_bottom = -26
	hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hints)
	_layout(COL_W_TWO if two_cols else COL_W)
	if quick: return
	# the intro: band sweeps in, the fighter slides in behind it, the logo pops, a whoosh
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float): sm.set_shader_parameter("reveal", v), 0.0, 1.0, INTRO).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): bm.set_shader_parameter("amount", v), 0.0, 1.0, INTRO * 0.8)
	for r in [art, art_shadow]:
		var c: Control = r
		var to: Vector2 = c.position
		c.position = to + Vector2(-260, 0)
		c.modulate.a = 0.0
		tw.tween_property(c, "position", to, INTRO * 1.2).set_delay(0.05).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(art, "modulate:a", 1.0, INTRO * 0.6).set_delay(0.05)
	tw.tween_property(art_shadow, "modulate:a", 0.75, INTRO * 0.6).set_delay(0.05)
	plate.modulate.a = 0.0
	tw.tween_property(plate, "modulate:a", 1.0, 0.2).set_delay(INTRO * 0.8)
	logo.pivot_offset = logo.size * 0.5
	logo.scale = Vector2(0.3, 0.3)
	tw.tween_property(logo, "scale", Vector2.ONE, 0.35).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	play("whoosh_big", -6.0, 1.0)

## Lay the column out for a width (one column, two columns, a page); the logo centres over it.
func _layout(w: float) -> void:
	column.offset_right = -COL_RIGHT
	column.offset_left = -COL_RIGHT - w
	column.offset_top = 70.0 if page_mode else 300.0
	column.offset_bottom = -84.0
	logo.position = Vector2(get_viewport_rect().size.x - COL_RIGHT - w * 0.5 - logo.size.x * 0.5, 66)
	logo.visible = not page_mode

## A page (move list, sound, controls) is up: the column widens over the art and the logo makes way.
func set_page(on: bool) -> void:
	page_mode = on
	_layout(COL_W_PAGE if on else COL_W)
	var dim := 0.55 if on else 1.0   # (the art steps back behind a page)
	art.modulate = Color(dim, dim, dim, 1.0)

## After main.gd adds the buttons: icons, staggered slide-in (unless quick), a tick when the focus moves, a clank on press.
func wire(buttons: Array, icons: Array, quick: bool) -> void:
	for i in buttons.size():
		var b: Button = buttons[i]
		var ic: Texture2D = icon(str(icons[i])) if i < icons.size() and str(icons[i]) != "" else null
		if ic != null:
			b.icon = ic
			b.add_theme_constant_override("icon_max_width", 40)
			b.add_theme_constant_override("h_separation", 14)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_entered.connect(_on_focus)
		b.pressed.connect(play.bind("hit_light", -8.0, 1.1))
	UiTheme.juice_tree(column)
	get_tree().create_timer(0.05, true, false, true).timeout.connect(func(): _quiet = false)
	if quick: return
	for i in buttons.size():
		var b: Button = buttons[i]
		b.modulate.a = 0.0
		var tw := b.create_tween()
		tw.tween_interval(0.06 + i * 0.03)
		tw.tween_property(b, "modulate:a", 1.0, 0.16)
	_slide_in.call_deferred(buttons)

func _on_focus() -> void:
	if not _quiet: play("pickup", -10.0, 1.25)

## The buttons slide in from the right once the column has laid them out.
func _slide_in(buttons: Array) -> void:
	for i in buttons.size():
		var b: Button = buttons[i]
		if not is_instance_valid(b): continue
		var to: float = b.position.x
		b.position.x = to + 120.0
		var tw := b.create_tween()
		tw.tween_interval(0.06 + i * 0.03)
		tw.tween_property(b, "position:x", to, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func play(name: String, db := 0.0, pitch := 1.0) -> void:
	var s: AudioStream = tex_audio(name)
	if s == null: return
	for a in _snd:
		if not a.playing:
			a.stream = s
			a.volume_db = db
			a.pitch_scale = pitch
			a.play()
			return

static var _audio := {}
static func tex_audio(name: String) -> AudioStream:
	if not _audio.has(name):
		var p := "res://assets/sfx/%s.wav" % name
		_audio[name] = load(p) if ResourceLoader.exists(p) else null
	return _audio[name]

func _process(delta: float) -> void:
	_t += delta
	if art != null and not page_mode:   # the fighter breathes; the logo bobs
		var bob := sin(_t * 1.7) * 7.0
		if art.modulate.a >= 1.0:
			art.position.y = _art_y + bob
			art_shadow.position.y = _art_y + 14 + bob
	if logo != null and logo.scale.x >= 0.999:
		logo.rotation = sin(_t * 1.3) * 0.015

static var _bshader: Shader = null
static func _backdrop_shader() -> Shader:
	if _bshader != null: return _bshader
	_bshader = Shader.new()
	_bshader.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	float lod = 3.0 * amount;
	vec2 px = SCREEN_PIXEL_SIZE * 5.0 * amount;
	vec3 c = textureLod(screen_tex, SCREEN_UV, lod).rgb * 2.0;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, px.y), lod).rgb;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, px.y), lod).rgb;
	c += textureLod(screen_tex, SCREEN_UV + vec2(px.x, -px.y), lod).rgb;
	c += textureLod(screen_tex, SCREEN_UV + vec2(-px.x, -px.y), lod).rgb;
	c /= 6.0;
	float g = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(g), 0.4 * amount);
	c = mix(c, vec3(0.04, 0.06, 0.18), 0.55 * amount);
	float v = distance(UV, vec2(0.62, 0.5));
	c *= 1.0 - smoothstep(0.3, 0.95, v) * 0.55 * amount;
	COLOR = vec4(c, 1.0);
}
"""
	return _bshader

static var _sshader: Shader = null
static func _band_shader() -> Shader:
	if _sshader != null: return _sshader
	_sshader = Shader.new()
	_sshader.code = """
shader_type canvas_item;
uniform vec4 base_col : source_color = vec4(0.9, 0.25, 0.2, 1.0);
uniform sampler2D comic : filter_linear_mipmap, repeat_enable;
uniform bool has_comic = false;
uniform float reveal = 1.0;
uniform float edge_top = 0.47;
uniform float edge_bot = 0.36;
void fragment() {
	vec2 uv = UV;
	float e = mix(edge_top, edge_bot, uv.y) * reveal;
	float x = uv.x;
	vec4 col = vec4(0.0);
	if (x < e) {
		vec3 c = base_col.rgb;
		// a lighter top-left, a deep bottom (the name reads on it)
		c = mix(c * 1.25 + 0.06, c * 0.42, smoothstep(0.0, 1.0, uv.y * 0.75 + x * 0.6));
		if (has_comic) {
			vec2 cuv = vec2(x * 1.4 - TIME * 0.015, uv.y);
			float k = texture(comic, cuv).r;
			c = mix(c * 0.78, c * 1.25 + 0.05, k);
		}
		float bottom = smoothstep(0.72, 1.0, uv.y);
		c = mix(c, vec3(0.04, 0.05, 0.16), bottom * 0.75);
		col = vec4(c, 0.96);
	} else if (x < e + 0.007) {
		col = vec4(1.0, 1.0, 1.0, 1.0);
	} else if (x > e + 0.013 && x < e + 0.021) {
		col = vec4(1.0, 0.79, 0.24, 1.0);
	} else if (x > e + 0.027 && x < e + 0.031) {
		col = vec4(base_col.rgb, 0.8);
	}
	COLOR = col;
}
"""
	return _sshader
