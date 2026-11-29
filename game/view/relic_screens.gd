extends RefCounted
class_name RelicScreens
## The Relic Album and the Relic Shop's workshop (item mixing), drawn into an ExtrasMenu page with its building
## blocks (_page, _card, _shout, _ink, _scroll, _pad). ExtrasMenu.show_screen("album" / "workshop") calls these.
##   Album: every item kind (Sim.ALBUM), a dark "?" token until P1 has found it, found / used / KO counts, the
##   completion percentage and the album challenges.
##   Workshop: pick two parts you've found (or own), MIX: a good pair makes a new item for the recipe's coins (it
##   joins the match pool in every mode), a bad pair fizzles for Progress.MIX_FAIL_COST. Recipes found are listed;
##   the others show only a hint.

## Token colours by album group (cargo, food, blades, guns, throwables, gear, charms, stage objects).
const GROUP_COL := {"cargo": Color(0.7, 0.5, 0.3), "food": Color(0.95, 0.45, 0.5), "blades": Color(0.45, 0.6, 0.9),
	"guns": Color(0.55, 0.65, 0.3), "throwables": Color(0.92, 0.35, 0.25), "gear": Color(0.2, 0.7, 0.7),
	"charms": Color(0.7, 0.45, 0.95), "stage": Color(0.75, 0.55, 0.3)}

static var pick_a := ""
static var pick_b := ""
static var last_msg := ""
static var last_ok := false

static func group_of(kind: int) -> String:
	if Sim.CARGO.has(kind) or kind == Sim.IK_CHEST: return "cargo"
	if kind == Sim.IK_CANNON or kind == Sim.IK_TANK: return "stage"
	if kind == Sim.IK_FOOD: return "food"
	var names := ["blades", "guns", "throwables", "gear", "food", "charms"]
	for g in Sim.ITEM_GROUPS.size():
		if kind in Sim.ITEM_GROUPS[g][1]: return names[g]
	return "cargo"

static func _initials(title: String) -> String:
	var w := title.split(" ")
	if w.size() >= 2: return (w[0].substr(0, 1) + w[1].substr(0, 1)).to_upper()
	return title.substr(0, 2).to_upper()

static var _pics := {}   # kind -> Texture2D or null

## The item's painted picture (assets/items/<name>.png, the one that floats over it in a fight), or null.
static func item_pic(kind: int) -> Texture2D:
	if not _pics.has(kind):
		_pics[kind] = null
		# (crates and co. have no painting in assets/items: theirs are album-only, so a fight never draws them)
		for path in ["res://assets/items/%s.png" % Sim.item_name(kind), "res://assets/ui/extras/icon_item_%s.png" % Sim.item_name(kind)]:
			if ResourceLoader.exists(path):
				_pics[kind] = load(path)
				break
	return _pics[kind]

## A round token: the item's picture (its initials if it has none) on its group colour, or a dark "?" while it's
## still unfound.
static func token(kind: int, title: String, found: bool, d := 64.0) -> Control:
	var p := PanelContainer.new()
	var col: Color = GROUP_COL.get(group_of(kind), Color.GRAY) if found else Color(0.12, 0.13, 0.2)
	var pic: Texture2D = item_pic(kind) if found else null
	var sb := UiTheme.box(col.lightened(0.5) if pic != null else col, UiTheme.INK if pic == null else col.darkened(0.25), 4, int(d / 2.0), 0)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(d, d)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pic != null:
		sb.set_content_margin_all(d * 0.1)   # (the box's own margins follow its corner radius: a full circle left no room)
		var shown := TextureRect.new()
		shown.texture = pic
		shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(shown)
		return p
	var l := UiTheme.title(_initials(title) if found else "?", int(d * 0.42), UiTheme.CREAM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p

# ------------------------------------------------------------------ album

static func album(x: ExtrasMenu) -> void:
	var ap := Progress.album_progress()
	x._page("RELIC ALBUM", TranslationServer.translate("%d / %d found  ·  %d%% complete  ·  %d item KOs   (pick things up in any mode but Training to fill it)") % [ap["found"], ap["total"], ap["percent"], Progress.stat("item_kos")])
	# completion bar and the album challenges along the top
	var top := HBoxContainer.new()
	top.position = Vector2(84, 166)
	top.add_theme_constant_override("separation", 18)
	x.page.add_child(top)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = float(ap["found"]) / maxf(1.0, float(ap["total"]))
	bar.custom_minimum_size = Vector2(420, 22)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", UiTheme.box(UiTheme.GOLD, UiTheme.INK, 2, 10, 0))
	top.add_child(bar)
	for id in ["album_10", "album_25", "album_all", "item_kos_25", "mix_1", "mix_all"]:
		var ch := Progress.challenge(id)
		if ch.is_empty(): continue
		var pr: Array = Progress.progress_of(ch)
		var done := Progress.is_done(id)
		top.add_child(UiTheme.badge(("✓ " if done else "") + "%s %d/%d" % [TranslationServer.translate(str(ch["name"])).to_upper(), int(pr[0]), int(pr[1])], Color(0.3, 0.7, 0.35) if done else Color(0.35, 0.38, 0.6), 16))
	var sc := x._scroll(Vector2(70, 210), Vector2(1790, 810))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 14)
	x._pad(sc, g)
	var first: Button = null
	for e in Sim.ALBUM:
		var kind: int = e[0]
		var nm: String = e[1]
		var a := Progress.album(nm)
		var found: bool = a["found"] > 0
		var src := Progress.item_source(nm)
		var c := x._card(Vector2(424, 132), UiTheme.CREAM if found else Color(0.58, 0.6, 0.7))
		var b: Button = c[0]
		var v: VBoxContainer = c[1]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		row.add_child(token(kind, str(e[2]), found, 64.0))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(head)
		var title := x._shout(TranslationServer.translate(str(e[2])).to_upper() if found else "? ? ?", 21)
		title.clip_text = true
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		if src != "":
			var owned := Progress.item_unlocked(nm)
			head.add_child(UiTheme.badge((TranslationServer.translate("SHOP") if src == "shop" else TranslationServer.translate("MIX")) + (" ✓" if owned else ""), Color(0.85, 0.55, 0.15) if not owned else Color(0.3, 0.65, 0.35), 13))
		var tip := x._ink(str(e[3]) if found else (TranslationServer.translate("Not found yet.") + (TranslationServer.translate(" Buy it in the Relic Shop.") if src == "shop" else (TranslationServer.translate(" Mix it in the workshop.") if src == "mix" else ""))), 15, Color(UiTheme.INK, 0.78))
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.custom_minimum_size = Vector2(300, 38)
		col.add_child(tip)
		v.add_child(x._ink(TranslationServer.translate("FOUND %d   ·   USED %d   ·   KOs %d") % [a["found"], a["used"], a["kos"]], 16, UiTheme.INK if found else Color(UiTheme.INK, 0.5)))
		b.mouse_entered.connect(func(): b.grab_focus())
		g.add_child(b)
		if first == null: first = b
	first.grab_focus.call_deferred()

# ------------------------------------------------------------------ workshop

static func workshop(x: ExtrasMenu, focus := "") -> void:
	x._page("WORKSHOP", TranslationServer.translate("Mix two items you've found. A good pair: pay the recipe, the new item joins every mode. A dud: %d coins.") % Progress.MIX_FAIL_COST)
	# left: the bench (two slots, MIX, CLEAR, the result)
	var bench := VBoxContainer.new()
	bench.position = Vector2(84, 200)
	bench.custom_minimum_size = Vector2(520, 0)
	bench.add_theme_constant_override("separation", 14)
	x.page.add_child(bench)
	bench.add_child(UiTheme.title("THE BENCH", 30, UiTheme.GOLD))
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 14)
	bench.add_child(slots)
	for which in [pick_a, pick_b]:
		var sl := x._card(Vector2(240, 150), UiTheme.CREAM if which != "" else Color(0.5, 0.52, 0.62))
		var sv: VBoxContainer = sl[1]
		sv.alignment = BoxContainer.ALIGNMENT_CENTER
		var tk: Control = token(Sim.item_kind(which), Progress.item_label(which), which != "", 66.0)
		tk.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		sv.add_child(tk)
		var ln := x._shout(Progress.item_label(which).to_upper() if which != "" else "PICK A PART", 18)
		ln.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ln.clip_text = true
		sv.add_child(ln)
		(sl[0] as Button).focus_mode = Control.FOCUS_NONE
		slots.add_child(sl[0])
	var r := Progress.recipe_for(pick_a, pick_b) if pick_a != "" and pick_b != "" else {}
	var known: bool = not r.is_empty() and Progress.recipes().any(func(q): return q["id"] == r["id"] and q["found"])
	var price_txt := "pick two parts"
	if pick_a != "" and pick_b != "":
		price_txt = (TranslationServer.translate("Already made: ") + Progress.item_label(str(r["out"]))) if known else TranslationServer.translate("Works: you pay that recipe's price (RECIPES). Fizzles: %d coins.") % Progress.MIX_FAIL_COST
	var mix := Button.new()
	mix.text = "MIX!"
	mix.custom_minimum_size = Vector2(494, 80)
	mix.disabled = pick_a == "" or pick_b == "" or known
	mix.pressed.connect(func(): _do_mix(x))
	bench.add_child(mix)
	bench.add_child(UiTheme.body(price_txt, 20))
	var clr := Button.new()
	clr.text = "CLEAR THE BENCH"
	clr.custom_minimum_size = Vector2(494, 56)
	clr.pressed.connect(func():
		pick_a = ""; pick_b = ""; last_msg = ""
		workshop(x))
	bench.add_child(clr)
	if last_msg != "":
		var res := UiTheme.body(last_msg, 24)
		res.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		res.custom_minimum_size = Vector2(494, 0)
		res.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6) if last_ok else Color(1.0, 0.75, 0.55))
		bench.add_child(res)
	# middle: the parts
	var mid := VBoxContainer.new()
	mid.position = Vector2(650, 200)
	mid.add_theme_constant_override("separation", 10)
	x.page.add_child(mid)
	mid.add_child(UiTheme.title("PARTS", 30, UiTheme.GOLD))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(700, 780)
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(sc)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 10)
	x._pad(sc, g)
	var first: Button = null
	var focus_b: Button = null
	for nm in Progress.mix_parts():
		var ok := Progress.can_mix_part(nm)
		var on: bool = nm == pick_a or nm == pick_b
		var c := x._card(Vector2(210, 74), (UiTheme.GOLD_HI if on else UiTheme.CREAM) if ok else Color(0.45, 0.47, 0.56))
		var b: Button = c[0]
		var v: VBoxContainer = c[1]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		row.add_child(token(Sim.item_kind(nm), Progress.item_label(nm), ok, 44.0))
		var l := x._shout(Progress.item_label(nm).to_upper() if ok else "? ? ?", 15)
		l.clip_text = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		var part: String = nm
		if ok: b.pressed.connect(func(): _pick(x, part))
		b.mouse_entered.connect(func(): b.grab_focus())
		g.add_child(b)
		if first == null and ok: first = b
		if part == focus: focus_b = b
	# right: the recipe book
	var book := VBoxContainer.new()
	book.position = Vector2(1400, 200)
	book.custom_minimum_size = Vector2(440, 0)
	book.add_theme_constant_override("separation", 12)
	x.page.add_child(book)
	book.add_child(UiTheme.title("RECIPES", 30, UiTheme.GOLD))
	for q in Progress.recipes():
		var found: bool = q["found"]
		var c2 := x._card(Vector2(440, 118), Color(0.78, 0.95, 0.72) if found else UiTheme.CREAM)
		var v2: VBoxContainer = c2[1]
		(c2[0] as Button).focus_mode = Control.FOCUS_NONE
		v2.add_child(x._shout(TranslationServer.translate(str(q["name"])).to_upper() if found else "? ? ?", 21))
		var line := ("%s + %s" % [Progress.item_label(str(q["a"])), Progress.item_label(str(q["b"]))]) if found else str(q["hint"])
		var ll := x._ink(line, 16)
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ll.custom_minimum_size = Vector2(400, 0)
		v2.add_child(ll)
		v2.add_child(x._ink("MADE  ·  in the item pool" if found else TranslationServer.translate("%s coins to mix") % ExtrasMenu._commas(int(q["cost"])), 16, Color(0.2, 0.5, 0.25) if found else UiTheme.INK))
		book.add_child(c2[0])
	var hint := UiTheme.body("Parts: anything you've picked up in a match (see the Relic Album), plus items you own.", 18)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(440, 0)
	book.add_child(hint)
	var want: Button = focus_b if focus_b != null else (mix if not mix.disabled else first)
	if want == null: want = clr
	want.grab_focus.call_deferred()

static func _pick(x: ExtrasMenu, nm: String) -> void:
	last_msg = ""
	if pick_a == nm: pick_a = ""
	elif pick_b == nm: pick_b = ""
	elif pick_a == "": pick_a = nm
	elif pick_b == "": pick_b = nm
	else: pick_b = nm
	workshop(x, nm if pick_a == "" or pick_b == "" else "")

static func _do_mix(x: ExtrasMenu) -> void:
	if pick_a == "" or pick_b == "": return
	var res := Progress.mix(pick_a, pick_b)
	last_msg = str(res["msg"])
	last_ok = bool(res["ok"])
	var ms: Variant = x.menu.get("menu_sfx") if x.menu != null else null
	if ms != null: (ms as Node).call("play", "chest_open" if last_ok else "block", 0.0, 0.0)
	if last_ok or int(res["cost"]) > 0:
		pick_a = ""
		pick_b = ""
	workshop(x)
