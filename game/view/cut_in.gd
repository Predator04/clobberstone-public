## The Clobber Mode cut-in (2026-11-25): when a fighter transforms, a slanted band in their colour snaps open across the
## screen with speed lines racing through it, their transformed portrait (Higgsfield art, assets/ui/fighters/<id>_cutin.png)
## sliding in on the left and the CLOBBER MODE! logo with who it is on the right; about a second, then it snaps shut.
## View-only: the fight keeps running underneath (Hud starts it, see Hud.refresh).
class_name CutIn
extends Control

const SECS := 1.15
const BAND_H := 290.0

## The portrait for a fighter, or null (then there is no cut-in).
static func portrait(fid: String) -> Texture2D:
	return PauseScreen.tex("res://assets/ui/fighters/%s_cutin.png" % fid)

## Start a cut-in on a HUD layer. Returns null when the fighter has no portrait.
static func start(parent: Node, seat: int, fid: String, who: String) -> CutIn:
	var pic := portrait(fid)
	if pic == null: return null
	var c := CutIn.new()
	parent.add_child(c)
	c._build(seat, pic, who)
	return c

func _build(seat: int, pic: Texture2D, who: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vw: Vector2 = get_viewport().get_visible_rect().size
	var pc: Color = FighterView.player_color(seat)
	var band := ColorRect.new()   # the band: its drawn shape masks the portrait (clip_children), slant and all
	band.size = Vector2(vw.x + 400.0, BAND_H)
	band.position = Vector2(-200.0, vw.y * 0.4 - BAND_H * 0.5)
	band.pivot_offset = band.size * 0.5
	band.rotation = -0.07
	band.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = _shader()
	sm.set_shader_parameter("col", pc)
	var comic := PauseScreen.tex(PauseScreen.ART_DIR + "bg_comic.png")
	sm.set_shader_parameter("comic", comic)
	sm.set_shader_parameter("has_comic", comic != null)
	band.material = sm
	add_child(band)
	var art := TextureRect.new()
	art.texture = pic
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.size = Vector2(520, 520)
	var art_to := Vector2(200.0 + vw.x * 0.1, -60.0)
	art.position = art_to + Vector2(-700, 0)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(art)
	var logo := TextureRect.new()
	logo.texture = PauseScreen.tex("res://assets/ui/callouts/clobber.png") if GameConfig.locale_now() == "en" else null
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size = Vector2(640, 210)
	logo.position = Vector2(200.0 + vw.x * 0.5, 62.0)
	logo.pivot_offset = logo.size * 0.5
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_child(logo)
	if logo.texture == null:   # (no picture / not English: the words)
		var lt := UiTheme.title(tr(UiTheme.TERM_MODE).to_upper() + "!", 76)
		lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lt.set_anchors_preset(Control.PRESET_FULL_RECT)
		logo.add_child(lt)
	var nm := UiTheme.title(who, 46, Color.WHITE)
	nm.position = Vector2(200.0 + vw.x * 0.5, 14.0)
	nm.size = Vector2(640, 50)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	band.add_child(nm)
	# snap open, the portrait races in, hold, snap shut
	band.scale = Vector2(1.0, 0.0)
	logo.scale = Vector2(1.6, 1.6)
	logo.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(band, "scale:y", 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(art, "position", art_to, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(logo, "scale", Vector2.ONE, 0.22).set_delay(0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(logo, "modulate:a", 1.0, 0.1).set_delay(0.06)
	tw.tween_property(art, "position:x", art_to.x + 40.0, SECS - 0.5)   # (a slow drift while it holds)
	tw.tween_property(band, "scale:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)

## The band's shader is compiled the first time something is drawn with it (about 10 ms: a visible catch as the first
## fighter of the session transforms). So a 2-pixel square just off the screen's corner is drawn with it for a few
## frames while a fight loads (main.gd _ready), once a session.
static var _warmed := false
static func warm(parent: Node) -> void:
	if _warmed or DisplayServer.get_name() == "headless": return
	_warmed = true
	var r := ColorRect.new()
	r.size = Vector2(2, 2)
	r.position = Vector2(-1, -1)   # (one pixel of it on screen, so it is really drawn)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = _shader()
	sm.set_shader_parameter("col", Color(0, 0, 0, 1))
	r.material = sm
	parent.add_child(r)
	r.get_tree().create_timer(0.5).timeout.connect(r.queue_free)

static var _sh: Shader = null
static func _shader() -> Shader:
	if _sh != null: return _sh
	_sh = Shader.new()
	_sh.code = """
shader_type canvas_item;
uniform vec4 col : source_color = vec4(0.9, 0.25, 0.2, 1.0);
uniform sampler2D comic : filter_linear_mipmap, repeat_enable;
uniform bool has_comic = false;
void fragment() {
	vec2 uv = UV;
	vec3 c = mix(col.rgb * 1.2 + 0.1, col.rgb * 0.45, uv.y);
	if (has_comic) {
		float k = texture(comic, vec2(uv.x * 0.7 - TIME * 1.8, uv.y * 0.3 + 0.35)).r;
		c = mix(c * 0.75, c * 1.3 + 0.08, k);
	}
	float edge = step(uv.y, 0.03) + step(0.97, uv.y);
	float inner = step(0.045, uv.y) * step(uv.y, 0.06) + step(0.94, uv.y) * step(uv.y, 0.955);
	c = mix(c, vec3(1.0), edge);
	c = mix(c, vec3(1.0, 0.79, 0.24), inner);
	COLOR = vec4(c, 1.0);
}
"""
	return _sh
