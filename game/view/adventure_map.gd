extends CanvasLayer
class_name AdventureMap
## The Adventure's map screen (view/adventure.gd holds the run): the branching road drawn left to right with an icon
## per node, the roads you can take lit up, your fighter's face on the node you're at; life, hearts, coins, pack and
## relics along the bottom; and the panels for each kind of node (getting ready for a fight, treasure, item shop,
## rest, events, a fight's spoils, a relic to choose, a lost fight) and the run summary.
## Pads / keyboard: arrows, D-pad or P1's move keys pick a road; Enter, A or P1's Attack go; Esc / B gives up (asks).
## Mouse: click a lit node or a button.
## main.gd shows it between fights (search "adv_map"); menu.gd shows a sample for screenshots (AdventureMap.demo).

signal fight_chosen              # the current node is a fight and the player is ready: main starts it
signal leave(where: String)      # the run is over: "menu", "same_seed" or "new_run"

const MAP_X0 := 190.0            # (room on the left for the start marker: START_X)
const START_X := 72.0
const MAP_X1 := 1810.0
const MAP_YC := 455.0
const ROW_GAP := 165.0
const NODE_R := 36.0
const BOSS_R := 50.0
const TYPE_COLORS := [Color(0.88, 0.32, 0.26), Color(0.62, 0.1, 0.22), Color(1.0, 0.79, 0.24), Color(0.25, 0.72, 0.42),
	Color(0.32, 0.56, 0.96), Color(0.6, 0.36, 0.86), Color(0.4, 0.12, 0.14), Color(1.0, 0.55, 0.16)]

var adv: Adventure
var counts := true               # P1's play counts for progression (main: Progress.p1_counts)
var auto := false                # a CPU stand-in plays the map too (tests): it takes the default of every screen
var auto_action := Callable()
var auto_wait := 0.0
var root: Control
var canvas: Control
var node_buttons := {}           # node id -> Button
var focus_id := -1
var panel: Control = null        # the open panel (over the map), or null
var panel_back := Callable()     # what Esc / B does on that panel
var panel_btns: Array = []       # that panel's buttons
var t := 0.0
var face: Texture2D = null
var best_before := 0
# status widgets
var top_info: Label
var hp_bar: ProgressBar
var hp_text: Label
var hearts_ctl: Control
var coins_text: Label
var pack_text: Label
var detail_twist: TextureRect
var pack_row: HBoxContainer
var relic_row: HFlowContainer
var relic_text: Label
var detail_title: Label
var detail_text: Label
var detail_img: TextureRect
var hint: Label

func setup(a: Adventure) -> void:
	adv = a
	layer = 9
	if counts: adv.known_fn = Progress.adv_recipe_known   # (the Alchemist's Cart only tells recipes you don't know)
	face = UiTheme.fighter_art(str(FighterDB.defs[clampi(adv.p1_char, 0, FighterDB.defs.size() - 1)]["id"]), "face")
	best_before = Progress.stat("adv_best_score")
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.theme()
	add_child(root)
	var under := ColorRect.new()
	under.color = Color(0.05, 0.08, 0.2)
	under.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(under)
	var bg := TextureRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists("res://assets/ui/title_bg.jpg"): bg.texture = load("res://assets/ui/title_bg.jpg")
	root.add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.06, 0.18, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	# the map (drawn) and a button over every node (focus and clicks)
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_map)
	root.add_child(canvas)
	for n in adv.nodes:
		var id: int = int(n["id"])
		var r := _radius(id)
		var b := Button.new()
		b.flat = true
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.position = _pos(id) - Vector2(r, r)
		b.size = Vector2(r, r) * 2.0
		b.custom_minimum_size = b.size
		b.focus_entered.connect(_on_node_focus.bind(id))
		b.mouse_entered.connect(_on_node_hover.bind(id))
		b.pressed.connect(_choose.bind(id))
		b.set_meta("juiced", true)
		root.add_child(b)
		node_buttons[id] = b
	# top: title and the run line
	var title := UiTheme.title("ADVENTURE", 60)
	title.position = Vector2(56, 22)
	root.add_child(title)
	top_info = UiTheme.body("", 24)
	top_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_info.position = Vector2(760, 44)
	top_info.size = Vector2(1104, 40)
	root.add_child(top_info)
	_build_status()
	hint = UiTheme.body(tr("Arrows / D-pad / %s: choose a road      Enter / A / %s: go      Esc / B: give up the run") % [_keys_move(), _key(4)], 20)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 1034 if TranslationServer.get_locale().substr(0, 2) in ["zh", "ja"] else 1042)   # (Chinese / Japanese lines sit lower: clear of the panels' bottom edge)
	hint.size = Vector2(1920, 30)
	root.add_child(hint)

func _keys_move() -> String:
	var s := ""
	for i in [0, 2, 1, 3]: s += _key(i)
	return s if s.length() == 4 else "WASD"

func _key(i: int) -> String:
	if LocalInput.kb.is_empty(): return "?"
	return LocalInput.key_name(int(LocalInput.kb[0][i]))

## Navy Luckiest Guy text for the cream panels (no outline: a navy outline on navy letters just blots them).
static func _ink(text: String, size: int) -> Label:
	var l := UiTheme.title(text, size, UiTheme.INK)
	l.add_theme_constant_override("outline_size", 0)
	return l

func _build_status() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(40, 756)   # (the cards grow to about 276 tall: at 790 they sat on the key hints below)
	row.size = Vector2(1840, 236)
	row.add_theme_constant_override("separation", 22)
	root.add_child(row)
	# you: face, name, life, hearts, coins
	var c1 := PanelContainer.new()
	c1.custom_minimum_size = Vector2(590, 236)
	row.add_child(c1)
	var h1 := HBoxContainer.new()
	h1.add_theme_constant_override("separation", 16)
	c1.add_child(h1)
	var fr := TextureRect.new()
	fr.texture = face
	fr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fr.custom_minimum_size = Vector2(170, 196)
	h1.add_child(fr)
	var v1 := VBoxContainer.new()
	v1.add_theme_constant_override("separation", 6)
	v1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h1.add_child(v1)
	var nm := _ink(str(FighterDB.defs[clampi(adv.p1_char, 0, FighterDB.defs.size() - 1)]["name"]).to_upper(), 34)
	v1.add_child(nm)
	hp_bar = ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(0, 30)
	v1.add_child(hp_bar)
	hp_text = UiTheme.body("", 22, true)
	v1.add_child(hp_text)
	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 18)
	v1.add_child(h2)
	hearts_ctl = Control.new()
	hearts_ctl.custom_minimum_size = Vector2(230, 40)   # (4 hearts to start; more with the Survivor / Phoenix / Colossus)
	hearts_ctl.draw.connect(_draw_hearts)
	h2.add_child(hearts_ctl)
	var coin := Control.new()
	coin.custom_minimum_size = Vector2(36, 40)
	coin.draw.connect(func(): _paint_coin(coin, Vector2(18, 20), 15.0))
	h2.add_child(coin)
	coins_text = _ink("0", 32)
	h2.add_child(coins_text)
	# the node in focus
	var c2 := PanelContainer.new()
	c2.custom_minimum_size = Vector2(700, 236)
	row.add_child(c2)
	var h3 := HBoxContainer.new()
	h3.add_theme_constant_override("separation", 14)
	c2.add_child(h3)
	var v2 := VBoxContainer.new()
	v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h3.add_child(v2)
	detail_title = UiTheme.title("", 32, UiTheme.ORANGE)
	v2.add_child(detail_title)
	detail_text = UiTheme.body("", 21, true)
	detail_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_text.custom_minimum_size = Vector2(380, 0)
	v2.add_child(detail_text)
	detail_img = TextureRect.new()
	detail_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	detail_img.custom_minimum_size = Vector2(240, 150)
	detail_img.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h3.add_child(detail_img)
	detail_twist = _pic_rect(null, 84)   # the fight's rule twist, over the stage picture's corner
	detail_twist.position = Vector2(240 - 70, -26)
	detail_twist.size = Vector2(84, 84)
	detail_twist.visible = false
	detail_img.add_child(detail_twist)
	# pack and relics
	var c3 := PanelContainer.new()
	c3.custom_minimum_size = Vector2(506, 236)
	row.add_child(c3)
	var v3 := VBoxContainer.new()
	v3.add_theme_constant_override("separation", 2)
	c3.add_child(v3)
	v3.add_child(_ink("PACK", 26))
	pack_text = UiTheme.body("", 20, true)
	pack_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pack_text.custom_minimum_size = Vector2(460, 0)
	v3.add_child(pack_text)
	pack_row = HBoxContainer.new()
	pack_row.add_theme_constant_override("separation", 10)
	v3.add_child(pack_row)
	v3.add_child(_ink("RELICS", 26))
	relic_row = HFlowContainer.new()
	relic_row.add_theme_constant_override("h_separation", 4)
	relic_row.add_theme_constant_override("v_separation", 2)
	v3.add_child(relic_row)
	relic_text = UiTheme.body("", 20, true)
	relic_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relic_text.custom_minimum_size = Vector2(460, 0)
	v3.add_child(relic_text)

# ------------------------------------------------------------------ the map

func _pos(id: int) -> Vector2:
	var n: Dictionary = adv.nodes[id]
	var row: int = int(n["row"])
	var cnt: int = (adv.rows[row] as Array).size()
	var x := MAP_X0 + row * (MAP_X1 - MAP_X0) / float(Adventure.ROWS - 1)
	var y := MAP_YC + (int(n["col"]) - (cnt - 1) / 2.0) * ROW_GAP
	return Vector2(x, y)

func _radius(id: int) -> float:
	return BOSS_R if int(adv.nodes[id]["type"]) in [Adventure.N_BOSS, Adventure.N_FINAL] else NODE_R

func _in_path_pair(a: int, b: int) -> bool:
	var i := adv.path.find(a)
	return i >= 0 and i + 1 < adv.path.size() and adv.path[i + 1] == b

func _draw_map() -> void:
	var font := UiTheme.font()
	var ch := adv.choices()
	# the two halves of the journey
	var mid := (_pos(adv.rows[Adventure.BOSS_ROW][0]).x)
	_label(canvas, Vector2((MAP_X0 + mid) / 2.0, 122), tr("ACT 1: %s") % tr(adv.theme_name(0)), 30, Color(UiTheme.GOLD_HI, 0.9))
	_label(canvas, Vector2((mid + MAP_X1) / 2.0, 122), tr("ACT 2: %s") % tr(adv.theme_name(1)), 30, Color(UiTheme.GOLD_HI, 0.9))
	_label(canvas, Vector2((MAP_X0 + mid) / 2.0, 156), "THE ROAD TO THE COLOSSUS", 22, Color(UiTheme.CREAM, 0.7))
	_label(canvas, Vector2((mid + MAP_X1) / 2.0, 156), "THE ROAD TO THE SUN IDOL", 22, Color(UiTheme.CREAM, 0.7))
	if adv.heroic: _label(canvas, Vector2(960, 92), "HEROIC JOURNEY", 22, Color(1.0, 0.45, 0.35))
	# roads
	for n in adv.nodes:
		var a: int = int(n["id"])
		for b in n["links"]:
			var p0 := _pos(a)
			var p1 := _pos(int(b))
			if _in_path_pair(a, int(b)):
				canvas.draw_line(p0, p1, UiTheme.INK, 14.0, true)
				canvas.draw_line(p0, p1, UiTheme.GOLD, 8.0, true)
			elif a == adv.at and ch.has(int(b)):
				var pulse := 0.65 + 0.35 * sin(t * 5.0)
				canvas.draw_line(p0, p1, Color(UiTheme.INK, 0.8), 10.0, true)
				canvas.draw_dashed_line(p0, p1, Color(UiTheme.CREAM, pulse), 5.0, 14.0)
			else:
				canvas.draw_dashed_line(p0, p1, Color(1, 1, 1, 0.22), 3.0, 10.0)
	# the start: roads from your fighter to the first node
	var start := Vector2(START_X, MAP_YC)
	if adv.at < 0:
		for id in ch: canvas.draw_dashed_line(start, _pos(int(id)), Color(UiTheme.CREAM, 0.65 + 0.35 * sin(t * 5.0)), 5.0, 14.0)
	else:
		canvas.draw_line(start, _pos(int(adv.path[0])), UiTheme.GOLD, 8.0, true)
	# nodes
	var cur_row := int(adv.nodes[adv.at]["row"]) if adv.at >= 0 else -1
	for n in adv.nodes:
		var id: int = int(n["id"])
		var p := _pos(id)
		var r := _radius(id)
		var type: int = int(n["type"])
		var live := ch.has(id)
		var visited := adv.path.has(id)
		var gone := not visited and int(n["row"]) <= cur_row   # (a road not taken)
		var a := 0.35 if gone else 1.0
		if live:
			var ring := r + 9.0 + 3.0 * sin(t * 5.0)
			canvas.draw_circle(p, ring + 4.0, Color(UiTheme.INK, 0.9))
			canvas.draw_circle(p, ring, UiTheme.GOLD_HI)
		if id == focus_id and live:
			canvas.draw_circle(p, r + 20.0, Color.WHITE)
			canvas.draw_circle(p, r + 15.0, UiTheme.INK)
		canvas.draw_circle(p + Vector2(0, 6), r + 4.0, Color(UiTheme.INK, a))
		canvas.draw_circle(p, r + 4.0, Color(UiTheme.INK, a))
		var col: Color = TYPE_COLORS[type]
		if visited: col = col.darkened(0.35)
		canvas.draw_circle(p, r, Color(col, a))
		paint_icon(canvas, type, p, r * 0.78, Color(1, 1, 1, a))
		var twp := twist_pic(str(n.get("twist", "")))
		if twp != null and not visited:   # a fight with a rule twist: its picture pinned to the stop's top right
			var tc := p + Vector2(r * 0.8, -r * 0.8)
			canvas.draw_circle(tc, r * 0.48, Color(UiTheme.INK, a))
			canvas.draw_circle(tc, r * 0.42, Color(UiTheme.CREAM, a))
			canvas.draw_texture_rect(twp, Rect2(tc - Vector2(r * 0.4, r * 0.4), Vector2(r * 0.8, r * 0.8)), false, Color(1, 1, 1, a))
		if visited and id != adv.at:
			canvas.draw_polyline(PackedVector2Array([p + Vector2(-r * 0.45, 0), p + Vector2(-r * 0.1, r * 0.4), p + Vector2(r * 0.5, -r * 0.4)]), UiTheme.INK, 12.0, true)
			canvas.draw_polyline(PackedVector2Array([p + Vector2(-r * 0.45, 0), p + Vector2(-r * 0.1, r * 0.4), p + Vector2(r * 0.5, -r * 0.4)]), Color(0.5, 1.0, 0.55), 6.0, true)
		if live:
			_label(canvas, p + Vector2(0, r + 40), Adventure.TYPE_NAMES[type], 22, UiTheme.GOLD_HI)
	# you: your face on the node you're at (or at the start), in a ring of P1's colour
	var you := start if adv.at < 0 else _pos(adv.at)
	var yr := maxf(_radius(adv.at) if adv.at >= 0 else NODE_R, NODE_R) + 6.0 + 2.0 * sin(t * 3.0)
	canvas.draw_circle(you + Vector2(0, 6), yr + 5.0, UiTheme.INK)
	canvas.draw_circle(you, yr + 5.0, UiTheme.INK)
	canvas.draw_circle(you, yr, UiTheme.p_color(0))
	canvas.draw_circle(you, yr - 6.0, UiTheme.CREAM)
	if face != null:
		canvas.draw_texture_rect(face, Rect2(you - Vector2(yr - 6.0, yr - 6.0), Vector2(yr - 6.0, yr - 6.0) * 2.0), false)
	_label(canvas, you + Vector2(0, -yr - 12.0), "YOU", 20, UiTheme.CREAM)

static func _pic_rect(tex: Texture2D, px: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Text centred on a point (Luckiest Guy, navy outline).
func _label(ci: CanvasItem, p: Vector2, text: String, size: int, col: Color) -> void:
	var font := UiTheme.font()
	var w := 600.0
	var at := Vector2(p.x - w / 2.0, p.y)
	var s := tr(text)
	ci.draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, maxi(6, size / 4), Color(UiTheme.INK, col.a))
	ci.draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, col)

## A node type's icon, drawn at p, about r across (also used by the panels).
## The Higgsfield pictures (art/adventure, tools/make_item_icons.py): map stops, relics and events; the item
## pictures for pack and shop items. null when a picture isn't there (then the drawn icon / text stands in).
static var _pics := {}
static func pic(path: String) -> Texture2D:
	if not _pics.has(path): _pics[path] = load(path) if ResourceLoader.exists(path) else null
	return _pics[path]
static func node_pic(type: int) -> Texture2D:
	return pic("res://assets/adventure/node_%s.png" % Adventure.TYPE_KEYS[clampi(type, 0, Adventure.TYPE_KEYS.size() - 1)])
static func relic_pic(id: String) -> Texture2D:
	if Adventure.RELIC_PICS.has(id): id = str(Adventure.RELIC_PICS[id][0])   # (a newer relic: an older one's picture)
	return pic("res://assets/adventure/relic_%s.png" % id)
## A relic's tint (the newer relics borrow a picture: the tint tells them apart).
static func relic_tint(id: String) -> Color:
	return Adventure.RELIC_PICS[id][1] if Adventure.RELIC_PICS.has(id) else Color.WHITE
static func event_pic(title: String) -> Texture2D:
	if Adventure.EVENT_PICS.has(title): return pic(str(Adventure.EVENT_PICS[title]))
	return pic("res://assets/adventure/event_%s.png" % title.to_lower().trim_prefix("the ").replace(" ", "_"))
static func twist_pic(key: String) -> Texture2D:
	return null if key == "" else pic("res://assets/twists/twist_%s.png" % key)
static func item_pic(kind: int) -> Texture2D:
	if kind == Adventure.K_SHARD: return pic("res://assets/adventure/relic_lodestone.png")
	if kind == Adventure.K_TONIC: return pic("res://assets/twists/twist_clobber.png")
	return pic("res://assets/items/%s.png" % Sim.item_name(Adventure.base_kind(kind)))

static func paint_icon(ci: CanvasItem, type: int, p: Vector2, r: float, tint := Color.WHITE) -> void:
	var tex := node_pic(type)
	if tex != null:
		var hs := r * 1.3
		ci.draw_texture_rect(tex, Rect2(p - Vector2(hs, hs), Vector2(hs, hs) * 2.0), false, tint)
		return
	var ink := Color(UiTheme.INK, tint.a)
	var cream := Color(UiTheme.CREAM, tint.a)
	match type:
		Adventure.N_FIGHT, Adventure.N_ELITE:
			var off := Vector2(0, r * 0.12) if type == Adventure.N_ELITE else Vector2.ZERO
			for sgn in [-1.0, 1.0]:
				var a := p + off + Vector2(-0.6 * r * sgn, -0.6 * r)
				var b := p + off + Vector2(0.55 * r * sgn, 0.55 * r)
				ci.draw_line(a, b, ink, r * 0.32, true)
				ci.draw_line(a, b, cream, r * 0.16, true)
				var g := b.lerp(a, 0.22)
				var perp := Vector2(0.28 * r * sgn, -0.28 * r) if sgn > 0 else Vector2(0.28 * r, 0.28 * r)
				ci.draw_line(g - perp, g + perp, ink, r * 0.2, true)
				ci.draw_line(g - perp, g + perp, Color(UiTheme.GOLD, tint.a), r * 0.1, true)
			if type == Adventure.N_ELITE:
				var cr := PackedVector2Array([p + Vector2(-0.5 * r, -0.55 * r), p + Vector2(-0.5 * r, -0.95 * r), p + Vector2(-0.25 * r, -0.72 * r),
					p + Vector2(0, -1.02 * r), p + Vector2(0.25 * r, -0.72 * r), p + Vector2(0.5 * r, -0.95 * r), p + Vector2(0.5 * r, -0.55 * r)])
				ci.draw_colored_polygon(cr, Color(UiTheme.GOLD, tint.a))
				cr.append(cr[0])
				ci.draw_polyline(cr, ink, 3.0, true)
		Adventure.N_TREASURE:
			var body := Rect2(p + Vector2(-0.62 * r, -0.12 * r), Vector2(1.24 * r, 0.7 * r))
			var lid := Rect2(p + Vector2(-0.62 * r, -0.5 * r), Vector2(1.24 * r, 0.38 * r))
			ci.draw_rect(body.grow(3), ink)
			ci.draw_rect(lid.grow(3), ink)
			ci.draw_rect(body, Color(0.62, 0.36, 0.16, tint.a))
			ci.draw_rect(lid, Color(0.78, 0.47, 0.2, tint.a))
			ci.draw_rect(Rect2(p + Vector2(-0.12 * r, -0.22 * r), Vector2(0.24 * r, 0.3 * r)), Color(UiTheme.GOLD_HI, tint.a))
		Adventure.N_SHOP:
			var bag := PackedVector2Array([p + Vector2(-0.5 * r, -0.25 * r), p + Vector2(0.5 * r, -0.25 * r), p + Vector2(0.65 * r, 0.6 * r), p + Vector2(-0.65 * r, 0.6 * r)])
			ci.draw_colored_polygon(bag, Color(0.85, 0.7, 0.45, tint.a))
			bag.append(bag[0])
			ci.draw_polyline(bag, ink, 4.0, true)
			ci.draw_arc(p + Vector2(0, -0.3 * r), 0.3 * r, PI, TAU, 12, ink, 4.0, true)
			_paint_coin_static(ci, p + Vector2(0, 0.2 * r), 0.3 * r, tint.a)
		Adventure.N_REST:
			ci.draw_line(p + Vector2(-0.6 * r, 0.6 * r), p + Vector2(0.6 * r, 0.3 * r), ink, r * 0.3, true)
			ci.draw_line(p + Vector2(0.6 * r, 0.6 * r), p + Vector2(-0.6 * r, 0.3 * r), ink, r * 0.3, true)
			ci.draw_line(p + Vector2(-0.6 * r, 0.6 * r), p + Vector2(0.6 * r, 0.3 * r), Color(0.55, 0.32, 0.15, tint.a), r * 0.18, true)
			ci.draw_line(p + Vector2(0.6 * r, 0.6 * r), p + Vector2(-0.6 * r, 0.3 * r), Color(0.55, 0.32, 0.15, tint.a), r * 0.18, true)
			var fl := PackedVector2Array([p + Vector2(-0.4 * r, 0.35 * r), p + Vector2(-0.3 * r, -0.2 * r), p + Vector2(-0.1 * r, 0.0),
				p + Vector2(0.0, -0.75 * r), p + Vector2(0.15 * r, -0.1 * r), p + Vector2(0.3 * r, -0.35 * r), p + Vector2(0.4 * r, 0.35 * r)])
			ci.draw_colored_polygon(fl, Color(1.0, 0.55, 0.16, tint.a))
			var fl2 := PackedVector2Array([p + Vector2(-0.18 * r, 0.35 * r), p + Vector2(0.0, -0.3 * r), p + Vector2(0.18 * r, 0.35 * r)])
			ci.draw_colored_polygon(fl2, Color(1.0, 0.9, 0.4, tint.a))
		Adventure.N_EVENT:
			var font := UiTheme.font()
			var sz := int(r * 1.5)
			var at := p + Vector2(-r, sz * 0.36)
			ci.draw_string_outline(font, at, "?", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, sz, 8, ink)
			ci.draw_string(font, at, "?", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, sz, cream)
		Adventure.N_BOSS:
			ci.draw_circle(p + Vector2(0, -0.12 * r), 0.62 * r, ink)
			ci.draw_circle(p + Vector2(0, -0.12 * r), 0.55 * r, Color(0.86, 0.66, 0.3, tint.a))
			ci.draw_rect(Rect2(p + Vector2(-0.34 * r, 0.25 * r), Vector2(0.68 * r, 0.38 * r)), Color(0.86, 0.66, 0.3, tint.a))
			ci.draw_circle(p + Vector2(-0.22 * r, -0.15 * r), 0.15 * r, Color(1.0, 0.3, 0.2, tint.a))
			ci.draw_circle(p + Vector2(0.22 * r, -0.15 * r), 0.15 * r, Color(1.0, 0.3, 0.2, tint.a))
			for k in 3: ci.draw_line(p + Vector2((-0.17 + 0.17 * k) * r, 0.3 * r), p + Vector2((-0.17 + 0.17 * k) * r, 0.6 * r), ink, 3.0)
		Adventure.N_FINAL:
			for k in 10:
				var ang := k * TAU / 10.0 + 0.2
				ci.draw_line(p + Vector2.from_angle(ang) * 0.45 * r, p + Vector2.from_angle(ang) * 0.95 * r, ink, r * 0.22, true)
				ci.draw_line(p + Vector2.from_angle(ang) * 0.45 * r, p + Vector2.from_angle(ang) * 0.9 * r, Color(1.0, 0.9, 0.4, tint.a), r * 0.11, true)
			ci.draw_circle(p, 0.52 * r, ink)
			ci.draw_circle(p, 0.45 * r, Color(0.3, 0.1, 0.25, tint.a))   # the eclipse
			ci.draw_arc(p, 0.45 * r, -0.9, 0.9, 10, Color(1.0, 0.85, 0.3, tint.a), r * 0.1, true)

static func _paint_coin_static(ci: CanvasItem, p: Vector2, r: float, a := 1.0) -> void:
	ci.draw_circle(p, r + 3.0, Color(UiTheme.INK, a))
	ci.draw_circle(p, r, Color(UiTheme.GOLD, a))
	ci.draw_circle(p, r * 0.62, Color(UiTheme.GOLD_HI, a))

func _paint_coin(ci: CanvasItem, p: Vector2, r: float) -> void:
	_paint_coin_static(ci, p, r)

func _draw_hearts() -> void:
	for k in maxi(adv.hearts, 0):
		var c := Vector2(20 + k * minf(40.0, 190.0 / maxf(adv.hearts - 1, 1)), 20)
		_heart(hearts_ctl, c, 15.0, UiTheme.INK)
		_heart(hearts_ctl, c, 11.5, Color(0.95, 0.27, 0.32))
	if adv.hearts <= 0:
		var l := tr("NO HEARTS LEFT")
		hearts_ctl.draw_string(UiTheme.font(), Vector2(0, 28), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.INK)

static func _heart(ci: CanvasItem, c: Vector2, s: float, col: Color) -> void:
	ci.draw_circle(c + Vector2(-s * 0.5, -s * 0.2), s * 0.55, col)
	ci.draw_circle(c + Vector2(s * 0.5, -s * 0.2), s * 0.55, col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 1.02, -s * 0.05), c + Vector2(s * 1.02, -s * 0.05), c + Vector2(0, s * 1.05)]), col)

# ------------------------------------------------------------------ refresh / focus

func _process(delta: float) -> void:
	if not visible: return
	t += delta
	if canvas != null: canvas.queue_redraw()
	if auto and auto_action.is_valid():
		auto_wait += delta
		if auto_wait > 0.2:
			auto_wait = 0.0
			var act := auto_action
			auto_action = Callable()
			act.call()

func refresh() -> void:
	var ch := adv.choices()
	hp_bar.max_value = adv.hp_max
	hp_bar.value = adv.hp
	var frac := float(adv.hp) / maxf(adv.hp_max, 1.0)
	hp_bar.add_theme_stylebox_override("fill", UiTheme.box(Color(0.3, 0.85, 0.4) if frac > 0.5 else (UiTheme.GOLD if frac > 0.25 else Color(0.95, 0.3, 0.25)), UiTheme.INK, 2, 8, 0))
	hp_text.text = tr("LIFE  %d / %d") % [adv.hp, adv.hp_max]
	coins_text.text = str(adv.coins)
	hearts_ctl.queue_redraw()
	var names := PackedStringArray()
	for k in adv.pack: names.append(tr(Adventure.item_name(int(k))))
	pack_text.text = ("%s   (%d / %d)" % [", ".join(names), adv.pack.size(), adv.pack_size()]) if not names.is_empty() else tr("Empty (%d slots). Shops, treasure and events fill it.") % adv.pack_size()
	var rn := PackedStringArray()
	for id in adv.relics: rn.append(tr(str(Adventure.relic_def(str(id))[1])))
	relic_text.text = ", ".join(rn) if not rn.is_empty() else "None yet. Elite fights, bosses and shops have them."
	# their pictures: each pack item with its name under it (then the line above is just the count), the relics in a row
	for c in pack_row.get_children(): c.queue_free()
	for c in relic_row.get_children(): c.queue_free()
	var all_pics := not adv.pack.is_empty()
	for k in adv.pack: all_pics = all_pics and item_pic(int(k)) != null
	if all_pics:
		pack_text.text = tr("%d / %d slots") % [adv.pack.size(), adv.pack_size()]
		for k in adv.pack:
			var tile := VBoxContainer.new()
			tile.add_theme_constant_override("separation", 0)
			tile.add_child(_pic_rect(item_pic(int(k)), 54))
			var nl := UiTheme.body(tr(Adventure.item_name(int(k))), 14, true)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tile.add_child(nl)
			pack_row.add_child(tile)
	pack_row.visible = all_pics
	for id in adv.relics:
		var rt := relic_pic(str(id))
		if rt == null: continue
		var rr := _pic_rect(rt, 44)
		rr.modulate = relic_tint(str(id))
		rr.tooltip_text = "%s: %s" % [tr(str(Adventure.relic_def(str(id))[1])), tr(str(Adventure.relic_def(str(id))[2]))]
		rr.mouse_filter = Control.MOUSE_FILTER_STOP
		relic_row.add_child(rr)
	relic_row.visible = relic_row.get_child_count() > 0
	relic_text.add_theme_font_size_override("font_size", 16 if relic_row.visible else 20)
	if hint != null:
		hint.text = (tr("Up / Down / %s%s: choose      Enter / A / %s: select      Esc / B: back") % [_key(0), _key(1), _key(4)]) if panel != null \
			else (tr("Arrows / D-pad / %s: choose a road      Enter / A / %s: go      Esc / B: give up the run") % [_keys_move(), _key(4)])
	top_info.text = tr("SEED %d     NODE %d / %d     SCORE %s     BEST %s") % [adv.seed, mini(adv.path.size() + (0 if adv.at >= 0 and bool(adv.nodes[adv.at]["done"]) else 1), Adventure.ROWS), Adventure.ROWS, _commas(adv.score), _commas(maxi(best_before, 0))]
	for id in node_buttons:
		var b: Button = node_buttons[id]
		var live := ch.has(id) and panel == null
		b.focus_mode = Control.FOCUS_ALL if live else Control.FOCUS_NONE
		b.disabled = not live
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if live else Control.CURSOR_ARROW
	# up / down step through the roads you can take (and wrap); left / right stay put
	for i in ch.size():
		var b2: Button = node_buttons[int(ch[i])]
		var up: Button = node_buttons[int(ch[(i - 1 + ch.size()) % ch.size()])]
		var dn: Button = node_buttons[int(ch[(i + 1) % ch.size()])]
		b2.focus_neighbor_top = b2.get_path_to(up)
		b2.focus_neighbor_bottom = b2.get_path_to(dn)
		b2.focus_neighbor_left = b2.get_path_to(up)
		b2.focus_neighbor_right = b2.get_path_to(dn)
	if canvas != null: canvas.queue_redraw()

func _on_node_focus(id: int) -> void:
	focus_id = id
	_show_detail(id)

func _on_node_hover(id: int) -> void:
	var b: Button = node_buttons[id]
	if b.focus_mode != Control.FOCUS_NONE: b.grab_focus()
	else: _show_detail(id)

func _show_detail(id: int) -> void:
	var d := adv.describe(id)
	detail_title.text = str(d[0])
	detail_text.text = str(d[1])
	var st: int = int(adv.nodes[id]["stage"])
	var tp := UiTheme.stage_card(st)
	detail_img.texture = load(tp) if st >= 0 and tp != "" else null
	detail_img.visible = detail_img.texture != null
	var twp := twist_pic(str(adv.nodes[id].get("twist", "")))
	detail_twist.texture = twp
	detail_twist.visible = twp != null and detail_img.visible

## Back to the map: pick the next road.
func show_map() -> void:
	_close_panel()
	visible = true
	refresh()
	if adv.kit == "" and adv.at < 0 and not adv.over:   # a new run: choose a starting kit first
		_start_panel()
		return
	var ch := adv.choices()
	if ch.is_empty():
		if adv.over: show_summary()
		return
	var want: int = focus_id if ch.has(focus_id) else int(ch[0])
	(node_buttons[want] as Button).grab_focus.call_deferred()
	_on_node_focus(want)
	auto_action = func(): _choose(int(ch[adv.path.size() % ch.size()]))

# ------------------------------------------------------------------ panels

## A panel over the map: title, a line of text, buttons ([label, callable, tip, enabled]), and a tip line under them.
func _open_panel(title: String, text: String, buttons: Array, back := Callable(), icon := -1, focus_index := 0, picture: Texture2D = null) -> void:
	_close_panel()
	panel = Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.offset_bottom = -120   # (sits over the map, above the status row's middle)
	panel.add_child(cc)
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(900, 0)
	cc.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(head)
	if picture != null:   # an event's (or a relic's) own picture, big
		var pr := TextureRect.new()
		pr.texture = picture
		pr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pr.custom_minimum_size = Vector2(150, 150)
		head.add_child(pr)
	elif icon >= 0:
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(72, 72)
		var type := icon
		ic.draw.connect(func():
			ic.draw_circle(Vector2(36, 40), 34, UiTheme.INK)
			ic.draw_circle(Vector2(36, 36), 30, TYPE_COLORS[type])
			paint_icon(ic, type, Vector2(36, 36), 24.0))
		head.add_child(ic)
	var tl := UiTheme.title(title, 50, UiTheme.ORANGE)
	head.add_child(tl)
	var body := UiTheme.body(text, 24, true)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.custom_minimum_size = Vector2(840, 0)
	v.add_child(body)
	var note := UiTheme.body("", 21, true)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size = Vector2(840, 30)
	note.modulate = Color(1, 1, 1, 0.85)
	var btns: Array = []
	var cols := 2 if buttons.size() > 9 else 1   # (the mixing bench's 16 recipes: two columns of smaller buttons)
	var box: Container = v
	if cols > 1:
		pc.custom_minimum_size = Vector2(1500, 0)
		body.custom_minimum_size = Vector2(1440, 0)
		note.custom_minimum_size = Vector2(1440, 30)
		var grid := GridContainer.new()
		grid.columns = cols
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 8)
		v.add_child(grid)
		box = grid
	for bd in buttons:
		var b := Button.new()
		b.text = str(bd[0])
		b.custom_minimum_size = Vector2(0, 62) if cols == 1 else Vector2(714, 50)
		b.add_theme_font_size_override("font_size", 30 if cols == 1 else 21)
		b.disabled = bd.size() > 3 and not bool(bd[3])
		if bd.size() > 4 and bd[4] is Texture2D:   # a picture of what the button gets you
			b.icon = bd[4]
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 54)
		var cb: Callable = bd[1]
		b.pressed.connect(func() -> void:
			if panel != null: cb.call())
		var tip: String = str(bd[2]) if bd.size() > 2 else ""
		b.focus_entered.connect(func(): note.text = tip)
		b.mouse_entered.connect(func(): if not b.disabled: b.grab_focus())
		if cols > 1:
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_constant_override("icon_max_width", 40)
		box.add_child(b)
		btns.append(b)
	v.add_child(note)
	var nb := btns.size()
	for i in nb:   # wrap round, and keep the focus inside the panel (two columns: left / right step across)
		var b2: Button = btns[i]
		b2.focus_neighbor_top = b2.get_path_to(btns[(i - cols + nb) % nb])
		b2.focus_neighbor_bottom = b2.get_path_to(btns[(i + cols) % nb])
		b2.focus_neighbor_left = b2.get_path_to(btns[(i - 1 + nb) % nb] if cols > 1 else b2)
		b2.focus_neighbor_right = b2.get_path_to(btns[(i + 1) % nb] if cols > 1 else b2)
	panel_back = back
	panel_btns = btns
	UiTheme.juice_tree.call_deferred(v)
	refresh()
	var fi := clampi(focus_index, 0, btns.size() - 1)
	for k in btns.size():   # (the first enabled one from focus_index)
		var cand: Button = btns[(fi + k) % btns.size()]
		if not cand.disabled:
			cand.grab_focus.call_deferred()
			note.text = str(buttons[(fi + k) % btns.size()][2]) if buttons[(fi + k) % btns.size()].size() > 2 else ""
			break
	# the stand-in takes the first enabled button
	auto_action = func():
		for b3 in btns:
			if not (b3 as Button).disabled:
				(b3 as Button).pressed.emit()
				return

func _close_panel() -> void:
	if panel != null:
		panel.queue_free()
		panel = null
	panel_back = Callable()
	panel_btns = []

## Put the focus on one of the open panel's buttons (the item shop's Esc: LEAVE THE SHOP).
func _focus_panel_button(i: int) -> void:
	if i < 0 or i >= panel_btns.size(): return
	var b: Button = panel_btns[i]
	if is_instance_valid(b) and not b.disabled: b.grab_focus()

## A plain message panel with one button that carries on.
func _message(title: String, text: String, then: Callable, icon := -1, label := "CARRY ON", picture: Texture2D = null) -> void:
	_open_panel(title, text, [[label, then, ""]], then, icon, 0, picture)

# ------------------------------------------------------------------ the start: a kit (and Heroic)

## A new run's first screen: one of three starting kits (drawn from the seed), the two acts ahead, and Heroic
## Journey (opens after the first clear; until then it's shown locked, with how to open it).
func _start_panel(focus_i := 0) -> void:
	var unlocked := Progress.adv_unlocked() if counts else true
	var bs: Array = []
	for id in adv.start_offer(unlocked):
		var kd := Adventure.kit_def(str(id))
		var kid: String = str(id)
		var take := func() -> void:
			adv.choose_kit(kid)
			show_map()
		var kpic: Texture2D = relic_pic(str(kd[3][0])) if not (kd[3] as Array).is_empty() else (item_pic(int(kd[4][0])) if not (kd[4] as Array).is_empty() else null)
		bs.append([tr(str(kd[1])), take, tr(str(kd[2])), true, kpic])
	var heroic_i := bs.size()
	var toggle := func() -> void:
		adv.set_heroic(not adv.heroic)
		_start_panel(heroic_i)   # (the focus stays on HEROIC: it went to the first kit, so a second A started the run)
	var htip := tr("Tougher CPUs, one heart less, and half as much score again at the end.") if unlocked else tr("Finish an Adventure to open Heroic Journeys (and two more starting kits).")
	bs.append([tr("HEROIC JOURNEY: %s") % (tr("ON") if adv.heroic else tr("OFF")), toggle, htip, unlocked])
	var body := tr("This journey: %s, then %s.") % [tr(adv.theme_name(0)), tr(adv.theme_name(1))] + "\n" + tr("Choose how you set off:")
	_open_panel("SET OFF", body, bs, Callable(), Adventure.N_TREASURE, focus_i)

# ------------------------------------------------------------------ choosing a node

func _choose(id: int) -> void:
	if panel != null or not adv.choices().has(id): return
	var type: int = int(adv.nodes[id]["type"])
	if adv.is_fight(id):
		_prepare(id)
		return
	adv.enter(id)
	match type:
		Adventure.N_TREASURE:
			var line := adv.take_treasure(id)
			_message("TREASURE!", line, _node_done, type)
		Adventure.N_SHOP: _shop(0)
		Adventure.N_REST:
			var heal_pct := 100 if adv.relics.has("first_aid") else int(Adventure.REST_HEAL * 100)
			var do_rest := func() -> void: _message("REST", adv.rest("rest"), _node_done, type)
			var do_forage := func() -> void: _message("REST", adv.rest("forage"), _node_done, type)
			_open_panel("REST", "A quiet camp by the road. The fire crackles.", [
				["REST", do_rest, tr("Get back %d%% of your life.") % heal_pct, adv.hp < adv.hp_max],
				["FORAGE", do_forage, "Search the camp for an item for your pack."]], Callable(), type)
		Adventure.N_EVENT: _event_panel()
	refresh()

## The event at the node you're on: its picture, its story and its choices.
func _event_panel() -> void:
	var type := Adventure.N_EVENT
	var e := adv.event_def()
	var opts: Array = e[2]
	var bs: Array = []
	for i in opts.size():
		var k := i
		var pick := func() -> void:
			var line := adv.resolve_event(k)
			if counts:
				for rid in adv.learned: Progress.adv_recipe_told(str(rid))   # (the Alchemist's secret: known for good)
			_message(str(e[0]), line, _node_done, type, "CARRY ON", event_pic(str(e[0])))
		bs.append([str(opts[i][0]), pick, str(opts[i][1]), adv.event_option_ok(i)])
	_open_panel(str(e[0]), str(e[1]), bs, Callable(), type, 0, event_pic(str(e[0])))

## Before a fight: who you face, and an item from your pack to take in (a weapon starts in your hands).
func _prepare(id: int) -> void:
	var d := adv.describe(id)
	var bs: Array = []
	for i in adv.pack.size():
		var k: int = int(adv.pack[i])
		bs.append([tr("TAKE THE %s") % tr(Adventure.item_name(k)).to_upper(), _go_fight.bind(id, i), Adventure.item_tip(k), true, item_pic(k)])
	bs.append(["FIGHT!" if adv.pack.is_empty() else "FIGHT EMPTY-HANDED", _go_fight.bind(id, -1), "Keep your pack for later." if not adv.pack.is_empty() else "Good luck!"])
	bs.append(["BACK TO THE MAP", show_map, "Choose another road."])
	_open_panel(str(d[0]), str(d[1]) + ("\n\n" + tr("Take an item from your pack into the fight? It's used up.") if not adv.pack.is_empty() else ""), bs, show_map, int(adv.nodes[id]["type"]), 0, twist_pic(str(adv.nodes[id].get("twist", ""))))
	# the stand-in takes its first item, if it has one
	auto_action = func(): _go_fight(id, 0 if not adv.pack.is_empty() else -1)

func _go_fight(id: int, pack_index: int) -> void:
	adv.enter(id)
	adv.ready_item(pack_index)
	_close_panel()
	refresh()
	fight_chosen.emit()

## The current node is done: back to the map (or the summary at the end).
func _node_done() -> void:
	var n := adv.node()
	adv.complete_node()
	if counts:
		Progress.event("adventure_node", {"fid": _fid(), "type": Adventure.TYPE_KEYS[int(n.get("type", 0))], "cleared": adv.cleared_nodes, "score": adv.score})
	if adv.over:
		show_summary()
		return
	show_map()

func _fid() -> String:
	return str(FighterDB.defs[clampi(adv.p1_char, 0, FighterDB.defs.size() - 1)]["id"])

# ------------------------------------------------------------------ the item shop

func _shop(focus_index: int) -> void:
	var stock: Array = adv.nodes[adv.at].get("stock", [])
	if stock.is_empty():
		stock = adv.shop_stock(adv.at)
		adv.nodes[adv.at]["stock"] = stock
	var bs: Array = []
	for i in stock.size():
		var row: Dictionary = stock[i]
		var k := i
		var label := ""
		var tip := ""
		var ok := not bool(row["sold"])
		var bpic: Texture2D = null
		match str(row["what"]):
			"item":
				var kind: int = int(row["kind"])
				label = "%s   ·   %d" % [tr(Adventure.item_name(kind)).to_upper(), adv.price(kind)]
				tip = Adventure.item_tip(kind)
				bpic = item_pic(kind)
				if adv.pack_full(): tip = tr("Your pack is full. ") + tip
				ok = ok and adv.coins >= adv.price(kind) and not adv.pack_full()
			"meal":
				label = tr("HEARTY MEAL   ·   %d") % adv.meal_price()
				tip = tr("Get back %d life now.") % Adventure.MEAL_HEAL
				bpic = pic("res://assets/items/food.png")
				ok = ok and adv.coins >= adv.meal_price() and adv.hp < adv.hp_max
			"relic":
				var rd := Adventure.relic_def(str(row["relic"]))
				label = tr("RELIC: %s   ·   %d") % [tr(str(rd[1])).to_upper(), adv.relic_price()]
				tip = str(rd[2])
				bpic = relic_pic(str(row["relic"]))
				ok = ok and adv.coins >= adv.relic_price()
		if bool(row["sold"]): label = "SOLD"
		var buy_it := func() -> void:
			if adv.buy(stock[k]):
				refresh()
				_shop(k)
		bs.append([label, buy_it, tip, ok, null if bool(row["sold"]) else bpic])
	var mixable := 0
	for r in Adventure.MIX_RECIPES:
		if adv.can_mix(str(r[0])): mixable += 1
	bs.append([tr("MIXING BENCH") + (tr("   ·   %d READY") % mixable if mixable > 0 else ""), _bench.bind(0), tr("Turn two pack items into one stronger one (%s).") % (tr("free") if adv.mix_fee() == 0 else tr("%d coins a mix") % adv.mix_fee())])
	bs.append(["LEAVE THE SHOP", _node_done, "Back on the road."])
	var have := PackedStringArray()
	for k2 in adv.pack: have.append(tr(Adventure.item_name(int(k2))))
	var head := tr("\"Take a look, traveller!\"   You have %d coins and %d / %d pack slots free.") % [adv.coins, adv.pack_size() - adv.pack.size(), adv.pack_size()]
	head += "\n" + tr("Your pack: %s") % (", ".join(have) if not have.is_empty() else tr("empty"))
	# Esc / B doesn't walk out of the shop (you can't come back): it puts the focus on LEAVE THE SHOP
	_open_panel("ITEM SHOP", head, bs, _focus_panel_button.bind(bs.size() - 1), Adventure.N_SHOP, focus_index)
	# the stand-in buys the cheapest thing it can, once per visit, then leaves
	auto_action = func():
		var best := -1
		for i in stock.size():
			var row2: Dictionary = stock[i]
			if str(row2["what"]) == "item" and not bool(row2["sold"]) and adv.coins >= adv.price(int(row2["kind"])) and not adv.pack_full():
				if best < 0 or adv.price(int(row2["kind"])) < adv.price(int(stock[best]["kind"])): best = i
		if best >= 0 and not adv.nodes[adv.at].get("auto_bought", false):
			adv.nodes[adv.at]["auto_bought"] = true
			adv.buy(stock[best])
			_shop(best)
		else:
			_node_done()

## The mixing bench: every recipe, found ones in full (Progress.adv_recipe_found), the rest as hints. A row is
## pickable when the pack holds both parts; making one also finds it for good.
func _bench(focus_index: int) -> void:
	var bs: Array = []
	for i in Adventure.MIX_RECIPES.size():
		var r: Array = Adventure.MIX_RECIPES[i]
		var id := str(r[0])
		var known: bool = (Progress.adv_recipe_known(id) or adv.learned.has(id)) if counts else true
		var label := ("%s + %s  =  %s" % [tr(Adventure.item_name(int(r[1]))), tr(Adventure.item_name(int(r[2]))), tr(Adventure.item_name(int(r[3])))]).to_upper() if known else "???  =  " + tr(Adventure.item_name(int(r[3]))).to_upper()
		var tip := Adventure.item_tip(int(r[3])) if known else tr("Hint: %s.") % tr(str(r[4]))
		var k := i
		var make := func() -> void:
			var line := adv.mix(id)
			if line == "": return
			if counts: Progress.adv_recipe_found(id, _fid())
			refresh()
			_message("MIXED!", line, _bench.bind(k), Adventure.N_SHOP, "BACK TO THE BENCH")
		bs.append([label, make, tip, adv.can_mix(id), item_pic(int(r[3]))])
	bs.append(["BACK TO THE SHOP", _shop.bind(0), "Done mixing."])
	var have := PackedStringArray()
	for k2 in adv.pack: have.append(tr(Adventure.item_name(int(k2))))
	_open_panel("MIXING BENCH", tr("Two pack items in, one new item out (%s).   Your pack: %s") % [tr("free with the Tinker's Kit") if adv.mix_fee() == 0 else tr("%d coins a mix") % adv.mix_fee(), ", ".join(have) if not have.is_empty() else tr("empty")], bs, _shop.bind(0), Adventure.N_SHOP, focus_index)
	auto_action = func(): _shop(0)

# ------------------------------------------------------------------ after a fight (main calls these)

## A won fight: the spoils, then a relic to choose (elites and the Colossus), then the map.
func show_after_fight(res: Dictionary) -> void:
	visible = true
	var n := adv.node()
	var t2 := int(n.get("type", 0))
	if adv.over:   # the Eclipse Idol is down
		_message("THE ECLIPSE IS OVER!", tr("The Sun Idol crumbles and the bombs stop falling. +%d coins.") % int(res.get("coins", 0)), _node_done, t2, "SEE HOW YOU DID")
		return
	var line := tr("+%d coins     +%d life") % [int(res.get("coins", 0)), int(res.get("heal", 0))] + str(res.get("bet", ""))
	if t2 == Adventure.N_BOSS: line += "     " + tr("+1 heart!")
	var offer: Array = res.get("relics", [])
	var then: Callable = _node_done if offer.is_empty() else _relic_pick.bind(offer)
	_message("VICTORY!" if t2 != Adventure.N_BOSS else "THE COLOSSUS FALLS!", line, then, t2)

func _relic_pick(offer: Array) -> void:
	var bs: Array = []
	for id in offer:
		var rd := Adventure.relic_def(str(id))
		var rid: String = str(id)
		var take := func() -> void:
			adv.add_relic(rid)
			_node_done()
		bs.append([tr(str(rd[1])).to_upper(), take, str(rd[2]), true, relic_pic(rid)])
	bs.append(["NO THANKS", _node_done, "Travel light."])
	_open_panel("CHOOSE A RELIC", "It stays with you for the rest of the journey.", bs, Callable())

## A lost fight: spend a heart to try again, or end the run.
func show_lost(can_retry: bool) -> void:
	visible = true
	var type := int(adv.node().get("type", 0))
	if not can_retry:
		_message("KNOCKED OUT!", "No hearts left. The journey ends here.", _end_run, type, "SEE HOW YOU DID")
		return
	var again := func() -> void:
		adv.retry()
		_close_panel()
		refresh()
		fight_chosen.emit()
	_open_panel("KNOCKED OUT!", (tr("You have %d heart left.") if adv.hearts == 1 else tr("You have %d hearts left.")) % adv.hearts, [
		["TRY AGAIN", again, "Spend a heart: the same fight again, from at least half your life. Any item you took in comes back too."],
		["END THE JOURNEY", _end_run, "Give up and see how you did."]], Callable(), type)

func _end_run() -> void:
	adv.give_up()
	show_summary()

## Esc / B on the map: give up the run? (asks first)
func _ask_give_up() -> void:
	_open_panel("GIVE UP THE RUN?", "Your journey ends here, and the score counts as it stands.", [
		["KEEP GOING", show_map, ""], ["GIVE UP", _end_run, ""]], show_map)
	auto_action = Callable()

# ------------------------------------------------------------------ the summary

var _summary_done := false

func show_summary() -> void:
	visible = true
	_close_panel()
	if not _summary_done:
		_summary_done = true
		if counts:
			Progress.event("adventure_end", {"fid": _fid(), "cleared": adv.cleared, "nodes": adv.cleared_nodes, "score": adv.score,
				"seed": adv.seed, "coins": adv.coins, "elites": adv.elites_won, "heroic": adv.heroic, "kit": adv.kit,
				"relics": adv.relics.size(), "pcs": adv.pcs})
	var new_best := adv.score > best_before and counts
	panel = Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.12, 0.9)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(dim)
	var art := TextureRect.new()
	art.texture = PauseScreen.fighter_splash(_fid())   # (the action art; the render if it isn't there)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = Vector2(80, 120)
	art.size = Vector2(620, 860)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(art)
	var head := UiTheme.title("JOURNEY COMPLETE!" if adv.cleared else "THE JOURNEY ENDS", 84, UiTheme.GOLD if adv.cleared else UiTheme.ORANGE)
	head.position = Vector2(760, 50)
	panel.add_child(head)
	var pc := PanelContainer.new()
	pc.position = Vector2(760, 190)
	pc.custom_minimum_size = Vector2(1080, 0)
	panel.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 6)
	v.add_child(g)
	var secs := adv.elapsed_msec() / 1000
	var relic_names := PackedStringArray()
	for id in adv.relics: relic_names.append(tr(str(Adventure.relic_def(str(id))[1])))
	var rows := [["Nodes cleared", "%d / %d" % [adv.cleared_nodes, Adventure.ROWS]], ["Fights won", str(adv.fights_won)],
		["Elites beaten", str(adv.elites_won)], ["KOs", str(adv.kos)], ["Damage dealt", _commas(adv.dmg)],
		["Coins earned", _commas(adv.coins_earned)], ["Coins spent", _commas(adv.coins_spent)], ["Items found", str(adv.items_found)],
		["Hearts left", str(adv.hearts)], ["Time", "%d:%02d" % [secs / 60, secs % 60]],
		["Items mixed", str(adv.mixes)], ["Clobber Modes", str(adv.pcs)]]
	for r in rows:
		var l := UiTheme.body(str(r[0]), 24, true)
		l.modulate = Color(1, 1, 1, 0.7)
		g.add_child(l)
		g.add_child(_ink(str(r[1]), 28))
	var kd := Adventure.kit_def(adv.kit)
	var rl := UiTheme.body((tr("Kit: %s") % tr(str(kd[1])) + "   " if not kd.is_empty() else "") + ("[" + tr("HEROIC JOURNEY") + "]   " if adv.heroic else "") + tr("Relics: ") + (", ".join(relic_names) if not relic_names.is_empty() else tr("none")), 22, true)
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rl.custom_minimum_size = Vector2(1000, 0)
	v.add_child(rl)
	var sc := HBoxContainer.new()
	sc.add_theme_constant_override("separation", 30)
	v.add_child(sc)
	sc.add_child(UiTheme.title(tr("SCORE  ") + _commas(adv.score), 54, UiTheme.ORANGE))
	sc.add_child(UiTheme.title(tr("RANK  ") + adv.rank(), 54, UiTheme.GOLD))
	var best := UiTheme.body((tr("NEW BEST SCORE!   (was %s)") % _commas(best_before)) if new_best else tr("Best score: %s") % _commas(maxi(best_before, adv.score if counts else 0)), 24, true)
	v.add_child(best)
	var sd := UiTheme.body(tr("Run seed: %d   (the same seed always draws the same map)") % adv.seed, 22, true)
	v.add_child(sd)
	var bv := VBoxContainer.new()
	bv.position = Vector2(760, 760)
	bv.custom_minimum_size = Vector2(620, 0)
	bv.add_theme_constant_override("separation", 14)
	panel.add_child(bv)
	var btns: Array = []
	for bd in [["SAME SEED AGAIN", "same_seed"], ["NEW ADVENTURE", "new_run"], ["MAIN MENU", "menu"]]:
		var b := Button.new()
		b.text = bd[0]
		b.custom_minimum_size = Vector2(620, 66)
		var where: String = bd[1]
		b.pressed.connect(func(): leave.emit(where))
		b.mouse_entered.connect(func(): b.grab_focus())
		bv.add_child(b)
		btns.append(b)
	for i in btns.size():
		var b2: Button = btns[i]
		b2.focus_neighbor_top = b2.get_path_to(btns[(i - 1 + btns.size()) % btns.size()])
		b2.focus_neighbor_bottom = b2.get_path_to(btns[(i + 1) % btns.size()])
	UiTheme.juice_tree.call_deferred(bv)
	(btns[2] as Button).grab_focus.call_deferred()
	panel_back = func(): leave.emit("menu")
	auto_action = Callable()   # (the test reads the summary and stops)
	refresh()

static func _commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

# ------------------------------------------------------------------ input (main.gd's _unhandled_input hands it over)

## P1's move keys step the focus, Attack / Jump press the focused button, Esc / Back / B back out.
## (Arrows, Enter, the D-pad and A already work through the GUI focus.)
func handle_input(e: InputEvent) -> void:
	if not visible: return
	var back := false
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		if k == KEY_ESCAPE or k == KEY_BACKSPACE: back = true
		elif not LocalInput.kb.is_empty():
			var kb: Array = LocalInput.kb[0]
			if k == int(kb[5]): back = true
			elif k == int(kb[0]): _focus_step("ui_up")
			elif k == int(kb[1]): _focus_step("ui_down")
			elif k == int(kb[2]): _focus_step("ui_left")
			elif k == int(kb[3]): _focus_step("ui_right")
			elif k == int(kb[4]) or k == int(kb[6]):
				var f := get_viewport().gui_get_focus_owner()
				if f is BaseButton and not (f as BaseButton).disabled: (f as BaseButton).pressed.emit()
	elif e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_B, JOY_BUTTON_BACK]:
		back = true
	if not back: return
	get_viewport().set_input_as_handled()
	if panel != null:
		if panel_back.is_valid(): panel_back.call()
	else:
		_ask_give_up()

func _focus_step(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)

# ------------------------------------------------------------------ screenshots (menu.gd: MENU_SCREEN=adventure...)

## A sample run on the map for screenshots: "adventure" (the map a few nodes in), "adventure_shop" (an item shop),
## "adventure_bench" (the mixing bench), "adventure_event" (an event), "adventure_end" (the summary).
static func demo(parent: Node, which: String) -> AdventureMap:
	var a := Adventure.new(20261031, 0)
	a.kit = "none"   # (the samples are under way: no start screen)
	a.add_relic("wind_boots")
	for rid in ["lucky_coin", "treasure_map", "fury_band"]: a.add_relic(rid)
	a.add_item(Sim.IK_HAMMER)
	a.add_coins(140)
	for step in 4:   # walk a few nodes along the first roads, everything won
		var ch := a.choices()
		if ch.is_empty(): break
		a.enter(int(ch[step % ch.size()]))
		if a.is_fight(): a.fight_won(620, 1, 340, 60 * 70)
		a.complete_node()
	a.hp = 640
	var m := AdventureMap.new()
	m.counts = false
	parent.add_child(m)
	m.setup(a)
	match which:
		"adventure_shop":
			for n in a.nodes:
				if int(n["type"]) == Adventure.N_SHOP:
					a.at = int(n["id"])
					break
			m.show_map()
			m._shop(0)
		"adventure_bench":
			for n in a.nodes:
				if int(n["type"]) == Adventure.N_SHOP:
					a.at = int(n["id"])
					break
			a.pack = [Sim.IK_SHIELD, Sim.IK_BOMB, Sim.IK_SWORD, Sim.IK_WINDCHARM]
			a.relics.append("big_pack")
			a.add_relic("alchemist")
			m.show_map()
			m._bench(0)
		"adventure_event", "adventure_altar", "adventure_merchant":
			for n in a.nodes:
				if int(n["type"]) == Adventure.N_EVENT:
					a.at = int(n["id"])
					n["event"] = {"adventure_event": 6, "adventure_altar": Adventure.E_ALTAR, "adventure_merchant": Adventure.E_MERCHANT}[which]   # (the Cursed Idol, the Storm Altar, the Stone Merchant)
					break
			m.show_map()
			m._event_panel()
		"adventure_start":
			var b := Adventure.new(20261104, 3)
			m.queue_free()
			m = AdventureMap.new()
			m.counts = false
			parent.add_child(m)
			m.setup(b)
			m.show_map()
		"adventure_end":
			a.kos = 14; a.dmg = 6120; a.fights_won = 7; a.elites_won = 2; a.score = 187650
			a.give_up()
			a.cleared = true
			m.show_summary()
		_:
			m.show_map()
	return m
