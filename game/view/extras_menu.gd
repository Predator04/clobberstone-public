extends Control
class_name ExtrasMenu
## The progression screens, opened over the title menu (menu.gd: the CHALLENGES and DAILY BRAWL entries, and
## MENU_SCREEN=extras|challenges|shop|wardrobe|daily|jukebox|gallery|theater|records for screenshots):
##   extras (hub) -> CHALLENGES board, DAILY BRAWL, RELIC SHOP, WARDROBE (costumes), FIGHTER RECORDS, JUKEBOX,
##   ENDING GALLERY, THEATER (saved replays).
## While it's up it holds the menu's controls_layer, so the menu ignores input; B / Esc / Backspace goes back
## (to the hub, then out), WASD / arrows / D-pad move, Enter / J / A choose.

static var pending := ""   # a screen to reopen when the menu next loads (back from the Theater or a Daily Brawl)

const TRACKS := [["menu", "Title Theme"], ["skyhook", "Skyhook Dock"], ["foundry", "Gearworks Foundry"],
	["clock", "Clocktower Square"], ["depot", "Rivetworks Depot"], ["galleon", "Stormbreak Galleon"],
	["ruins", "Sunscorch Ruins"], ["frost", "Frostpeak Observatory"], ["arcade", "Clawtrap Arcade"], ["rail", "Rail Runner"], ["manor", "Hollowmoor Manor"], ["canopy", "Canopy Village"], ["scrapyard", "Scrapjaw Yard"], ["aquarium", "Tidewater Aquarium"], ["ending", "Ending & Credits"]]
const TIER_COLORS := [Color(0.36, 0.78, 0.42), Color(1.0, 0.62, 0.2), Color(0.92, 0.3, 0.3)]
const GREEN := Color(0.78, 0.95, 0.72)
const BG_WASH := 0.8         # how much deep blue goes over the title painting behind these screens
const BG_WASH_OWN := 0.62    # ... and over assets/ui/extras_bg.jpg, a picture painted dark for the job
const HUB_ICONS := {"challenges": "challenges", "daily": "daily", "shop": "shop", "album": "album", "wardrobe": "wardrobe",
	"records": "records", "jukebox": "jukebox", "gallery": "gallery", "theater": "theater"}   # assets/ui/extras/icon_<name>.png

var menu: Control = null
var layer: CanvasLayer = null
var page: Control = null
var screen := ""
var from_hub := false
var wardrobe_pick := 0
var wardrobe_note: Label = null
var wardrobe_portrait: Control = null
var wardrobe_name: Label = null
var wardrobe_btns: Array = []
var wardrobe_tiles: Array = []
var now_playing: Label = null
var music_changed := false
var _toast: Control = null
var _toast_t := 0.0

## Open a screen over the menu. which: extras (the hub) or one of the screens above.
static func open(m: Control, which: String) -> ExtrasMenu:
	var x := ExtrasMenu.new()
	x.menu = m
	x.layer = CanvasLayer.new()
	x.layer.layer = 6
	m.add_child(x.layer)
	x.set_anchors_preset(Control.PRESET_FULL_RECT)
	x.theme = UiTheme.theme()
	x.layer.add_child(x)
	m.set("controls_layer", x.layer)   # (the menu ignores input while an overlay holds this)
	var ml: Variant = m.get("layer")   # (the menu screen underneath: hidden while we're up; close() rebuilds it)
	if ml is CanvasItem: (ml as CanvasItem).visible = false
	# the backdrop: a painting under a deep blue wash (a flat colour looked like another program next to the menus);
	# both cover the menu underneath, which showed through a see-through wash
	var under := ColorRect.new()
	under.color = Color(0.03, 0.04, 0.13, 1.0)
	under.set_anchors_preset(Control.PRESET_FULL_RECT)
	x.add_child(under)
	for bgp in ["res://assets/ui/extras_bg.jpg", "res://assets/ui/title_bg.jpg"]:
		if not ResourceLoader.exists(bgp): continue
		var pic := TextureRect.new()
		pic.texture = load(bgp)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		x.add_child(pic)
		var dim := ColorRect.new()
		dim.color = Color(0.03, 0.04, 0.13, BG_WASH_OWN if bgp.ends_with("extras_bg.jpg") else BG_WASH)
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		x.add_child(dim)
		break
	Progress.refresh()
	x.from_hub = which == "extras"
	x.show_screen(which)
	return x

func show_screen(which: String) -> void:
	if screen == "jukebox" or screen == "gallery_one" or screen == "gallery":
		if which != "gallery" and which != "gallery_one" and music_changed: _menu_music()
	screen = which
	match which:
		"challenges": _show_challenges()
		"shop": _show_shop()
		"wardrobe": _show_wardrobe()
		"daily": _show_daily()
		"jukebox": _show_jukebox()
		"gallery": _show_gallery()
		"ending_page": _show_ending(OS.get_environment("MENU_FID") if OS.get_environment("MENU_FID") != "" else "zazzy")   # (screenshots: one ending's page)
		"theater": _show_theater()
		"records": _show_records()
		"album": RelicScreens.album(self)        # (view/relic_screens.gd)
		"workshop": RelicScreens.workshop(self)
		_:
			screen = "extras"
			_show_hub()

func close() -> void:
	if music_changed: _menu_music()
	if menu != null:
		menu.set("controls_layer", null)
		menu.call("_show_main")
	layer.queue_free()

func back() -> void:
	match screen:
		"gallery_one": show_screen("gallery")
		"workshop": show_screen("shop")
		"extras": close()
		_:
			if from_hub: show_screen("extras")
			else: close()

func _menu_music() -> void:
	music_changed = false
	var ms: Variant = menu.get("menu_sfx") if menu != null else null
	if ms != null: (ms as Node).call("music", "menu")

func _play(track: String) -> void:
	var ms: Variant = menu.get("menu_sfx") if menu != null else null
	if ms != null: (ms as Node).call("music", track)
	music_changed = track != "menu"

# ------------------------------------------------------------------ building blocks

## A fresh page: title top-left, coins top-right, "B / Esc: back" at the bottom. Returns the page.
func _page(title: String, sub := "") -> Control:
	if page != null: page.queue_free()
	page = Control.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(page)
	var tl := UiTheme.title(title, 64)
	tl.position = Vector2(80, 34)
	page.add_child(tl)
	if sub != "":
		var sl := UiTheme.body(sub, 24)
		sl.position = Vector2(84, 120)
		page.add_child(sl)
	var coins := UiTheme.badge(tr("%s COINS") % _commas(Progress.coins()), UiTheme.GOLD.darkened(0.15), 30)
	page.add_child(coins)
	coins.position = Vector2(1840 - coins.get_combined_minimum_size().x, 48)
	var hint := UiTheme.body("B / Esc: back      Enter / A: choose", 20)
	hint.position = Vector2(84, 1032)
	page.add_child(hint)
	_juice_later.call_deferred()
	return page

func _juice_later() -> void:
	if page != null and is_instance_valid(page): UiTheme.juice_tree(page)

## A button that holds a little layout (a card): [button, vbox inside it].
func _card(size: Vector2, bg: Color) -> Array:
	var b := Button.new()
	b.custom_minimum_size = size
	b.text = ""
	UiTheme.unskew(b)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := UiTheme.slab(bg if st != "hover" else bg.lightened(0.12), UiTheme.INK, 6 if st != "pressed" else 2, 16, 4)
		b.add_theme_stylebox_override(st, sb)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, 16 if side != "top" else 10)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	return [b, v]

func _ink(text: String, size := 20, col := UiTheme.INK) -> Label:
	var l := UiTheme.body(text, size, true, 2)   # (grids of cards: TEXT SIZE LARGE adds 2 px here, not more)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _shout(text: String, size := 26, col := UiTheme.INK) -> Label:
	var l := UiTheme.title(text, size, col, 1)
	if col == UiTheme.INK: l.add_theme_constant_override("outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _scroll(pos: Vector2, size: Vector2) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.position = pos
	sc.size = size
	sc.follow_focus = true
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(sc)
	return sc

## Room round the cards inside a scroll box, so a focused card's pop isn't clipped at the edges.
func _pad(sc: ScrollContainer, inner: Control) -> void:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + side, 14)
	sc.add_child(m)
	m.add_child(inner)

func _art(fid: String, kind: String, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = PauseScreen.fighter_splash(fid) if kind == "full" else UiTheme.fighter_art(fid, kind)   # (full body: the action art)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func _commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

static func _time(ticks: int) -> String:
	var secs := ticks / 60
	return "%d:%02d" % [secs / 60, secs % 60] if ticks > 0 else "-"

static func _fname(fid: String) -> String:
	var i: int = FighterDB.by_id.get(fid, -1)
	return str(FighterDB.defs[i]["name"]) if i >= 0 else fid.capitalize()

## A "CHALLENGE COMPLETE" / "UNLOCKED" toast (also used in the arena by ProgressWatch).
static func toast_panel(d: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := UiTheme.slab(UiTheme.GOLD, UiTheme.INK, 6, 16, 4)
	sb.content_margin_left = 18; sb.content_margin_right = 18; sb.content_margin_top = 8; sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var t := UiTheme.title(str(d.get("title", "")), 18, UiTheme.CREAM, 1)
	v.add_child(t)
	var n := UiTheme.title(str(d.get("text", "")), 30, UiTheme.INK)
	n.add_theme_constant_override("outline_size", 0)
	v.add_child(n)
	if str(d.get("reward", "")) != "":
		var r := UiTheme.body(str(d["reward"]), 18, true, 1)
		v.add_child(r)
	p.custom_minimum_size = Vector2(360, 0)
	return p

# ------------------------------------------------------------------ hub

func _show_hub() -> void:
	_page("EXTRAS", Progress.session_note())
	var plan := Progress.daily_plan()
	var replays := ReplayStore.list().size()
	var tiles := [
		["challenges", "CHALLENGES", tr("%d / %d done") % [Progress.done_count(), Progress.CHALLENGES.size()], ""],
		["daily", "DAILY BRAWL", tr("Today: %s  ·  best %s") % [_fname(plan["fid"]), _commas(Progress.daily_best())], "CLEARED" if Progress.daily_cleared() else ""],
		["shop", "RELIC SHOP", "Items, mixing, extras", ""],
		["album", "RELIC ALBUM", tr("%d%% complete  ·  %d / %d items") % [Progress.album_progress()["percent"], Progress.album_progress()["found"], Sim.ALBUM.size()], ""],
		["wardrobe", "WARDROBE", "Costumes and colours", ""],
		["records", "FIGHTER RECORDS", "Clears, ranks and bests", ""],
		["jukebox", "JUKEBOX", tr("%d tracks") % TRACKS.size() if Progress.is_unlocked("jukebox") else "Locked", ""],
		["gallery", "ENDING GALLERY", tr("%d / %d endings") % [Progress.endings_seen(), Progress.roster_ids().size()] if Progress.is_unlocked("gallery") else tr("Locked  ·  %d / %d endings") % [Progress.endings_seen(), Progress.roster_ids().size()], ""],
		["theater", "THEATER", (tr("%d saved replay") if replays == 1 else tr("%d saved replays")) % replays, ""],
	]
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 28)
	g.add_theme_constant_override("v_separation", 28)
	g.position = Vector2(84, 230)
	page.add_child(g)
	var first: Button = null
	for tdef in tiles:
		var locked: bool = (tdef[0] == "jukebox" or tdef[0] == "gallery") and not Progress.is_unlocked(str(tdef[0]))   # (not the label: it's translated)
		var c := _card(Vector2(410, 300 if tiles.size() <= 8 else 220), UiTheme.CREAM if not locked else Color(0.72, 0.72, 0.78))
		var b: Button = c[0]
		var v: VBoxContainer = c[1]
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		var ip := "res://assets/ui/extras/icon_%s.png" % str(HUB_ICONS.get(str(tdef[0]), ""))
		if ResourceLoader.exists(ip):   # (the tile's picture, greyed while it's locked)
			var ic := TextureRect.new()
			ic.texture = load(ip)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(0, 104)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if locked: ic.modulate = Color(0.45, 0.45, 0.5, 0.75)
			v.add_child(ic)
		var nm := _shout(str(tdef[1]), 38 if not ResourceLoader.exists(ip) else 32)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		var d := _ink(str(tdef[2]), 22)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(d)
		if str(tdef[3]) != "":
			var bd := UiTheme.badge(str(tdef[3]), Color(0.3, 0.7, 0.35), 20)
			bd.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			v.add_child(bd)
		var id: String = tdef[0]
		b.pressed.connect(func(): show_screen(id))
		b.mouse_entered.connect(func(): b.grab_focus())
		g.add_child(b)
		if first == null: first = b
	first.grab_focus.call_deferred()

# ------------------------------------------------------------------ challenges

func _show_challenges() -> void:
	var counts := [0, 0, 0]
	var dones := [0, 0, 0]
	for ch in Progress.CHALLENGES:
		counts[int(ch["tier"])] += 1
		if Progress.is_done(ch["id"]): dones[int(ch["tier"])] += 1
	_page("CHALLENGES", tr("%d / %d complete      Easy %d/%d   ·   Medium %d/%d   ·   Hard %d/%d") % [Progress.done_count(), Progress.CHALLENGES.size(), dones[0], counts[0], dones[1], counts[1], dones[2], counts[2]])
	# this week's three (Progress.weekly): a row of their own above the board
	var wl := UiTheme.body((tr("THIS WEEK  ·  %d day left") if Progress.weekly_days_left() == 1 else tr("THIS WEEK  ·  %d days left")) % Progress.weekly_days_left(), 22)
	wl.position = Vector2(84, 166)
	page.add_child(wl)
	var wrow := HBoxContainer.new()
	wrow.position = Vector2(84, 200)
	wrow.add_theme_constant_override("separation", 18)
	page.add_child(wrow)
	for w in Progress.weekly():
		var wc := _card(Vector2(572, 96), GREEN if w["done"] else UiTheme.GOLD_HI)
		var wb: Button = wc[0]
		var wv: VBoxContainer = wc[1]
		var wt := HBoxContainer.new()
		wt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wv.add_child(wt)
		var wn := _shout(tr(str(w["text"]).to_upper()), 20)
		wn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wn.clip_text = true
		wt.add_child(wn)
		wt.add_child(_ink("DONE ✓" if w["done"] else "%d / %d   ·   +%d" % [int(w["have"]), int(w["need"]), int(w["coins"])], 18))
		var wbar := ProgressBar.new()
		wbar.show_percentage = false
		wbar.max_value = 1.0
		wbar.value = 1.0 if w["done"] else float(w["have"]) / maxf(1.0, float(w["need"]))
		wbar.custom_minimum_size = Vector2(0, 14)
		wbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wv.add_child(wbar)
		wb.mouse_entered.connect(func(): wb.grab_focus())
		wrow.add_child(wb)
	var sc := _scroll(Vector2(70, 316), Vector2(1790, 704))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 18)
	_pad(sc, g)
	var first: Button = null
	for ch in Progress.CHALLENGES:
		var done := Progress.is_done(ch["id"])
		var c := _card(Vector2(424, 168), GREEN if done else UiTheme.CREAM)
		var b: Button = c[0]
		var v: VBoxContainer = c[1]
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		var tier: int = int(ch["tier"])
		var tpic := AdventureMap.pic("res://assets/badges/tier_%s.png" % String(Progress.TIER_NAMES[tier]).to_lower())
		if tpic != null:   # the tier's medal (one, two or three stars) instead of the word
			var tr2 := TextureRect.new()
			tr2.texture = tpic
			tr2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr2.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr2.custom_minimum_size = Vector2(38, 38)
			tr2.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top.add_child(tr2)
		else:
			var tb := UiTheme.badge(Progress.TIER_NAMES[tier], TIER_COLORS[tier], 14)
			top.add_child(tb)
		var nm := _shout(tr(str(ch["name"])).to_upper(), 22)
		nm.clip_text = true
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		if done:
			var ck := _shout("✓", 26, Color(0.2, 0.6, 0.25))
			top.add_child(ck)
		var d := _ink(str(ch["desc"]), 18)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(390, 44)
		v.add_child(d)
		var rw := _ink(tr("Reward: ") + Progress.reward_text(ch), 16, Color(UiTheme.INK, 0.8))
		rw.clip_text = true
		v.add_child(rw)
		var pr: Array = Progress.progress_of(ch)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(row)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.value = 1.0 if done else float(pr[0]) / maxf(1.0, float(pr[1]))
		bar.custom_minimum_size = Vector2(0, 14)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if done: bar.add_theme_stylebox_override("fill", UiTheme.box(Color(0.35, 0.75, 0.4), UiTheme.INK, 2, 8, 0))
		row.add_child(bar)
		var num := _ink(tr(" DONE") if done else " %s / %s" % [_commas(int(pr[0])), _commas(int(pr[1]))], 16)
		row.add_child(num)
		b.mouse_entered.connect(func(): b.grab_focus())
		g.add_child(b)
		if first == null: first = b
	first.grab_focus.call_deferred()

# ------------------------------------------------------------------ shop

func _show_shop(focus_key := "") -> void:
	_page("RELIC SHOP", "Coins come from every fight, win and KO, and from challenges. Never real money.")
	var sc := _scroll(Vector2(70, 170), Vector2(1790, 850))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_pad(sc, col)
	var groups := {"ITEMS: JOIN THE POOL IN EVERY MODE": [], "EXTRAS": [], "SECRET FIGHTERS": [], "MUTATORS": [], "COSTUMES": []}
	# the workshop and its recipes first (mixing makes new match items), then the shop-only items
	var items_g: Array = groups["ITEMS: JOIN THE POOL IN EVERY MODE"]
	items_g.append({"key": "@workshop", "name": "Workshop: mix items", "price": 0, "owned": false,
		"hint": tr("Combine two items you've found into a new one (%d / %d recipes)") % [Progress.stat("recipes"), Progress.RECIPES.size()]})
	for q in Progress.recipes():
		items_g.append({"key": "@recipe", "name": (tr("Mix: ") + tr(str(q["name"]))) if q["found"] else tr("Mix: ? ? ?"), "price": int(q["cost"]),
			"owned": q["found"], "hint": ("%s + %s" % [Progress.item_label(str(q["a"])), Progress.item_label(str(q["b"]))]) if q["found"] else tr("Hint: ") + tr(str(q["hint"]))})
	for row in Progress.shop_items():
		var k: String = row["key"]
		var gname := "EXTRAS"
		if k.begins_with("item_"): gname = "ITEMS: JOIN THE POOL IN EVERY MODE"
		elif k.begins_with("fighter_"): gname = "SECRET FIGHTERS"
		elif k.begins_with("mut_"): gname = "MUTATORS"
		elif k.begins_with("costume_"): gname = "COSTUMES"
		(groups[gname] as Array).append(row)
	var first: Button = null
	var focus_b: Button = null
	for gname in groups.keys():
		var rows: Array = groups[gname]
		if rows.is_empty(): continue
		col.add_child(UiTheme.title(gname, 30, UiTheme.GOLD))
		var g := GridContainer.new()
		g.columns = 3
		g.add_theme_constant_override("h_separation", 16)
		g.add_theme_constant_override("v_separation", 14)
		col.add_child(g)
		for row in rows:
			var owned: bool = row["owned"]
			var afford: bool = Progress.coins() >= int(row["price"])
			var c := _card(Vector2(568, 104), GREEN if owned else (UiTheme.GOLD_HI if str(row["key"]) == "@workshop" else (UiTheme.CREAM if afford else Color(0.86, 0.84, 0.8))))
			var b: Button = c[0]
			var v: VBoxContainer = c[1]
			var top := HBoxContainer.new()
			top.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(top)
			var nm := _shout(tr(str(row["name"])).to_upper(), 20)
			nm.clip_text = true
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			top.add_child(nm)
			var tag := "OWNED" if owned else tr("%s c") % _commas(int(row["price"]))
			if str(row["key"]) == "@workshop": tag = "OPEN ▶"
			var tag_l := _shout(tag, 22, Color(0.2, 0.55, 0.25) if owned else (UiTheme.INK if afford or str(row["key"]) == "@workshop" else Color(0.6, 0.25, 0.2)))
			top.add_child(tag_l)
			var hint := _ink(tr(str(row["hint"])) if not owned or str(row["key"]).begins_with("@") else "Unlocked", 17, Color(UiTheme.INK, 0.75))
			hint.clip_text = true
			v.add_child(hint)
			var key: String = row["key"]
			if key.begins_with("@"): b.pressed.connect(func(): show_screen("workshop"))   # (recipes are made at the workshop's bench)
			else:
				var price: int = int(row["price"])
				b.pressed.connect(func(): _buy(key, price, owned, tag_l, tag))
				b.focus_exited.connect(func(): _disarm_buy(key, tag_l, tag))
			b.mouse_entered.connect(func(): b.grab_focus())
			g.add_child(b)
			if first == null: first = b
			if key == focus_key: focus_b = b
	(focus_b if focus_b != null else first).grab_focus.call_deferred()

## Relic Shop: the first press arms the card ("PRESS AGAIN: BUY · 600" for BUY_CONFIRM_SECS), the second buys.
## Too dear: a short note instead.
const BUY_CONFIRM_SECS := 2.0
var _buy_armed := ""
var _buy_arm_n := 0

func _shop_sfx(n: String, db: float) -> void:
	var ms: Variant = menu.get("menu_sfx") if menu != null else null
	if ms != null: (ms as Node).call("play", n, db, 0.0)

func _buy(key: String, price: int, owned: bool, tag_l: Label, tag: String) -> void:
	if owned:
		_shop_sfx("block", -4.0)
		return
	if Progress.coins() < price:
		_disarm_buy(key, tag_l, tag)
		_shop_sfx("block", -4.0)
		_flash(tr("Not enough coins: %s more to go") % _commas(price - Progress.coins()), 1026.0, 760.0)
		return
	if _buy_armed != key:
		_buy_armed = key
		_buy_arm_n += 1
		var n := _buy_arm_n
		tag_l.text = tr("PRESS AGAIN: BUY · %s") % _commas(price)
		tag_l.add_theme_color_override("font_color", Color(0.75, 0.3, 0.1))
		_shop_sfx("pickup", -6.0)
		get_tree().create_timer(BUY_CONFIRM_SECS).timeout.connect(func():
			if n == _buy_arm_n and is_instance_valid(tag_l): _disarm_buy(key, tag_l, tag))
		return
	_buy_armed = ""
	if Progress.buy(key):
		_shop_sfx("chest_open", 0.0)
		_show_shop(key)
	else:
		_shop_sfx("block", -4.0)

func _disarm_buy(key: String, tag_l: Label, tag: String) -> void:
	if _buy_armed != key: return
	_buy_armed = ""
	if is_instance_valid(tag_l):
		tag_l.text = tag
		tag_l.add_theme_color_override("font_color", UiTheme.INK)

# ------------------------------------------------------------------ wardrobe

func _show_wardrobe() -> void:
	_page("WARDROBE", "Pick the colours you wear. A second copy of the same fighter in a match takes the next set.")
	var ids := Progress.roster_ids()
	for s in Progress.unlocked_secrets():
		if FighterDB.by_id.has(s): ids.append(s)
	wardrobe_pick = clampi(wardrobe_pick, 0, maxi(ids.size() - 1, 0))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	g.position = Vector2(84, 190)
	page.add_child(g)
	var tiles: Array = []
	for i in ids.size():
		var fid: String = ids[i]
		var c := _card(Vector2(200, 230), UiTheme.CREAM)
		var b: Button = c[0]
		var v: VBoxContainer = c[1]
		v.add_child(_art(fid, "face", Vector2(160, 150)))
		var nm := _shout(_fname(fid).to_upper(), 15)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		v.add_child(nm)
		var cu := Progress.costumes_unlocked(fid)
		var dots := _ink(tr("colours %d / %d") % [cu.size(), Progress.COSTUMES], 15)
		dots.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(dots)
		var k := i
		b.focus_entered.connect(func(): _wardrobe_show(ids, k))
		b.mouse_entered.connect(func(): b.grab_focus())
		# choosing a fighter (A / Enter / a click) goes to its colour buttons: with a pad they could only be reached
		# by pressing Right from the last column, so only three of the twelve fighters could be changed
		b.pressed.connect(_wardrobe_to_buttons)
		g.add_child(b)
		tiles.append(b)
	wardrobe_tiles = tiles
	# preview and the costume buttons
	var right := VBoxContainer.new()
	right.position = Vector2(1000, 180)
	right.size = Vector2(840, 820)
	right.add_theme_constant_override("separation", 12)
	page.add_child(right)
	wardrobe_name = UiTheme.title("", 40)
	wardrobe_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(wardrobe_name)
	var p3: Control = Portrait3D.new("full", 0, false)
	p3.custom_minimum_size = Vector2(840, 520)
	right.add_child(p3)
	wardrobe_portrait = p3
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	right.add_child(row)
	wardrobe_btns = []
	for c2 in Progress.COSTUMES:
		var cb := Button.new()
		cb.custom_minimum_size = Vector2(250, 70)
		cb.add_theme_font_size_override("font_size", UiTheme.fs(24))
		var cc := c2
		cb.pressed.connect(func(): _wardrobe_set(ids, cc))
		row.add_child(cb)
		wardrobe_btns.append(cb)
	wardrobe_note = UiTheme.body("", 22)
	wardrobe_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wardrobe_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(wardrobe_note)
	if not tiles.is_empty():
		_wardrobe_show(ids, wardrobe_pick)
		(tiles[wardrobe_pick] as Button).grab_focus.call_deferred()

func _wardrobe_show(ids: Array, i: int) -> void:
	wardrobe_pick = i
	var fid: String = ids[i]
	var cid: int = FighterDB.by_id.get(fid, 0)
	var cur := Progress.chosen_costume(fid)
	wardrobe_name.text = _fname(fid).to_upper()
	if wardrobe_portrait != null and wardrobe_portrait.has_method("set_fighter"):
		ModelFighterView.preload_fighters([cid])
		wardrobe_portrait.call("set_fighter", cid, cur)
	var have := Progress.costumes_unlocked(fid)
	var names := ["NORMAL", "ALT", "THIRD"]
	var hints: Array = []
	for c in wardrobe_btns.size():
		var b: Button = wardrobe_btns[c]
		var ok: bool = have.has(c)
		b.text = ("> %s <" % tr(names[c])) if c == cur else (names[c] if ok else tr("%s (locked)") % tr(names[c]))
		b.disabled = not ok
		if not ok:
			var key := "costume_%s_%d" % [fid, c]
			hints.append(tr("%s: %s c in the shop %s") % [tr(names[c].capitalize()), _commas(Progress.PRICE_ALT if c == 1 else Progress.PRICE_ALT2), Progress.unlock_hint(key)])
	wardrobe_note.text = "\n".join(hints) if not hints.is_empty() else "Every colour set unlocked."
	# from the colour buttons, up / down (and left from the first) go back to this fighter's tile
	if i < wardrobe_tiles.size() and is_instance_valid(wardrobe_tiles[i]):
		var tile: Button = wardrobe_tiles[i]
		for c in wardrobe_btns.size():
			var cb: Button = wardrobe_btns[c]
			cb.focus_neighbor_top = cb.get_path_to(tile)
			cb.focus_neighbor_bottom = cb.get_path_to(tile)
			if c == 0: cb.focus_neighbor_left = cb.get_path_to(tile)

func _wardrobe_to_buttons() -> void:
	if wardrobe_btns.is_empty() or wardrobe_pick >= wardrobe_tiles.size(): return
	var fid_cur := -1
	for c in wardrobe_btns.size():
		if String((wardrobe_btns[c] as Button).text).begins_with(">"): fid_cur = c   # (the set being worn)
	(wardrobe_btns[maxi(fid_cur, 0)] as Button).grab_focus()

func _wardrobe_set(ids: Array, c: int) -> void:
	var fid: String = ids[wardrobe_pick]
	Progress.set_costume(fid, c)
	_wardrobe_show(ids, wardrobe_pick)
	if wardrobe_portrait != null and wardrobe_portrait.has_method("cheer"): wardrobe_portrait.call("cheer")

# ------------------------------------------------------------------ daily brawl

## A Daily Brawl party fight's rule, short (Sim.PARTY_*).
const DAILY_PARTY_HOW := ["", "most points: hold the stones", "most points: hold the ring alone", "most points: don't hold the bomb"]

func _show_daily() -> void:
	var plan := Progress.daily_plan()
	_page("DAILY BRAWL", "Today's run: the same fighter and fights for everyone. Three fights in a row; life carries over.")
	var fid: String = plan["fid"]
	var art := _art(fid, "full", Vector2(520, 620))
	art.position = Vector2(110, 210)
	page.add_child(art)
	var nm := UiTheme.title(_fname(fid).to_upper(), 44)
	nm.position = Vector2(110, 840)
	nm.size = Vector2(520, 60)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(nm)
	var v := VBoxContainer.new()
	v.position = Vector2(720, 210)
	v.size = Vector2(1100, 780)
	v.add_theme_constant_override("separation", 10)
	page.add_child(v)
	v.add_child(UiTheme.title(str(plan["date"]), 34, UiTheme.CREAM))
	for k in (plan["stages"] as Array).size():
		var st: int = plan["stages"][k]
		var foes: Array = []
		for f in plan["foes"][k]: foes.append(_fname(str(f)))
		var c := _card(Vector2(1060, 96), UiTheme.CREAM)
		var row: VBoxContainer = c[1]
		(c[0] as Button).focus_mode = Control.FOCUS_NONE
		(c[0] as Button).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var party := Progress.daily_party(plan, k)   # (a party-mode fight: its name after the stage, its rule under the line-up)
		row.add_child(_shout(tr("FIGHT %d   ·   %s") % [k + 1, tr(str(Stage.STAGES[st][0])).to_upper()] + ("   ·   " + tr(Sim.PARTY_NAMES[party]) if party > 0 else ""), 26))
		row.add_child(_ink(tr("vs ") + ", ".join(foes) + ("   ·   " + tr(DAILY_PARTY_HOW[party]) if party > 0 else ""), 20))
		v.add_child(c[0])
	if str(plan["mutator"]) != "": v.add_child(UiTheme.body(tr("Today's mutator: ") + tr(str(plan["mutator"]).capitalize()), 24))
	var best := Progress.daily_best()
	v.add_child(UiTheme.title(tr("TODAY'S BEST: %s%s") % [_commas(best), tr("   ·   CLEARED!") if Progress.daily_cleared() else ""], 30, UiTheme.GOLD))
	var any_party := (plan.get("party", []) as Array).any(func(x): return int(x) > 0)
	v.add_child(UiTheme.body("Score: 10 a point of damage, 1,000 a KO, 5,000 a win plus a bonus for quick wins. Party fights: 100 a point; most points wins." if any_party else "Score: 10 a point of damage, 1,000 a KO, 5,000 a win plus a bonus for quick wins.", 20))
	var go := Button.new()
	go.text = "START TODAY'S BRAWL"
	go.custom_minimum_size = Vector2(560, 90)
	go.add_theme_font_size_override("font_size", 36)
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	go.pressed.connect(_start_daily)
	v.add_child(go)
	go.grab_focus.call_deferred()
	var gap := Control.new()   # (room for the START button's focus pop)
	gap.custom_minimum_size = Vector2(0, 6)
	v.add_child(gap)
	_daily_share(v, str(plan["date"]))

const DailyCode := preload("res://view/daily_code.gd")
var _friend_edit: LineEdit = null
var _friend_note: Label = null

## Daily Brawl share codes (view/daily_code.gd, no server): your best run's code with COPY, a box for a friend's
## code (that day's only; a typo or an edited score fails the check) and everyone's scores for the day.
func _daily_share(v: VBoxContainer, date: String) -> void:
	var code := Progress.daily_code(date)
	var mine := HBoxContainer.new()
	mine.add_theme_constant_override("separation", 16)
	v.add_child(mine)
	if code != "":
		mine.add_child(UiTheme.title("YOUR CODE:", 28, UiTheme.GOLD))
		var cl := UiTheme.title(code, 34, UiTheme.CREAM)
		mine.add_child(cl)
		var cb := Button.new()
		cb.text = "COPY"
		cb.custom_minimum_size = Vector2(150, 56)
		cb.add_theme_font_size_override("font_size", UiTheme.fs(24))
		var share := DailyCode.share_text(GameConfig.player_name, date, Progress.daily_best(date), code)
		cb.pressed.connect(func():
			DisplayServer.clipboard_set(share)
			cb.text = "COPIED!")
		mine.add_child(cb)
	else:
		mine.add_child(UiTheme.body("Finish today's run to get a code to send your friends.", 22))
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 16)
	v.add_child(fr)
	_friend_edit = LineEdit.new()
	_friend_edit.placeholder_text = "ENTER A FRIEND'S CODE (e.g. 7K3M-0QXA-9DPR)"
	_friend_edit.set_meta("pad_kb", "address")
	_friend_edit.set_meta("pad_kb_title", "A FRIEND'S CODE")
	_friend_edit.custom_minimum_size = Vector2(700, 56)
	_friend_edit.text_submitted.connect(func(_t: String): _add_friend(date))
	fr.add_child(_friend_edit)
	var ab := Button.new()
	ab.text = "ADD"
	ab.custom_minimum_size = Vector2(150, 56)
	ab.add_theme_font_size_override("font_size", UiTheme.fs(24))
	ab.pressed.connect(func(): _add_friend(date))
	fr.add_child(ab)
	_friend_note = UiTheme.body(_board_text(date), 22)
	_friend_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_friend_note.custom_minimum_size = Vector2(1060, 0)
	v.add_child(_friend_note)

func _board_text(date: String) -> String:
	var rows: Array = []
	if Progress.daily_code(date) != "":
		rows.append({"name": "You", "score": Progress.daily_best(date), "wins": Progress.daily_best_wins(date), "you": true})
	for r in Progress.daily_friends(date): rows.append(r)
	if rows.size() < 2 and Progress.daily_friends(date).is_empty(): return "Friends' scores for today show up here."
	rows.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	var parts: Array = []
	for i in rows.size():
		var r: Dictionary = rows[i]
		parts.append("%d. %s %s (%d/%d)" % [i + 1, (tr("YOU") if r.get("you", false) else str(r["name"])), _commas(int(r["score"])), int(r["wins"]), Progress.DAILY_FIGHTS])
	return tr("TODAY:   ") + "     ".join(parts)

func _add_friend(date: String) -> void:
	if _friend_edit == null: return
	var sp: Array = DailyCode.split_paste(_friend_edit.text)
	var res: Dictionary = DailyCode.decode(str(sp[1]), date)
	if not res.get("ok", false):
		_friend_note.text = str(res["why"])
		_friend_note.modulate = Color(1, 0.7, 0.55)
		return
	var raw := DailyCode.pretty(DailyCode.normalize(str(sp[1])))
	if raw == Progress.daily_code(date):
		_friend_note.text = "That's your own code."
		_friend_note.modulate = Color(1, 0.7, 0.55)
		return
	Progress.add_daily_friend(date, str(sp[0]), int(res["score"]), int(res["wins"]), raw)
	_friend_edit.text = ""
	_friend_note.modulate = Color.WHITE
	var mine := Progress.daily_best(date)
	var theirs := int(res["score"])
	var vs := "" if Progress.daily_code(date) == "" else (tr("   You're ahead by %s.") % _commas(mine - theirs) if mine > theirs else (tr("   They're ahead by %s.") % _commas(theirs - mine) if theirs > mine else tr("   Dead level!")))
	_friend_note.text = _board_text(date) + "\n" + tr("Added: %s, %s.%s") % [str(sp[0]) if str(sp[0]) != "" else tr("a friend"), _commas(theirs), vs]

func _start_daily() -> void:
	pending = "daily"
	menu.set("controls_layer", null)
	menu.call("_go", ["--local", "--daily"])

# ------------------------------------------------------------------ jukebox

func _show_jukebox() -> void:
	if not Progress.is_unlocked("jukebox"):
		_locked_page("JUKEBOX", "jukebox")
		return
	_page("JUKEBOX", "Play any track. It keeps playing until you leave the Jukebox.")
	now_playing = UiTheme.title("", 30, UiTheme.CREAM)
	now_playing.position = Vector2(84, 170)
	page.add_child(now_playing)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 16)
	g.position = Vector2(84, 240)
	page.add_child(g)
	var first: Button = null
	for tr in TRACKS:
		var b := Button.new()
		b.text = str(tr[1]).to_upper()
		b.custom_minimum_size = Vector2(820, 76)
		var id: String = tr[0]
		var nm: String = tr[1]
		b.pressed.connect(func():
			_play(id)
			now_playing.text = TranslationServer.translate("NOW PLAYING: ") + TranslationServer.translate(nm).to_upper())
		b.mouse_entered.connect(func(): b.grab_focus())
		g.add_child(b)
		if first == null: first = b
	first.grab_focus.call_deferred()

func _locked_page(title: String, key: String) -> void:
	_page(title)
	var v := VBoxContainer.new()
	v.position = Vector2(84, 260)
	v.add_theme_constant_override("separation", 20)
	page.add_child(v)
	# what's locked, with the padlock over it (assets/ui/extras: the hub's tile picture, greyed)
	var ip := "res://assets/ui/extras/icon_%s.png" % str(HUB_ICONS.get(key, ""))
	var lp := "res://assets/ui/extras/icon_lock.png"
	if ResourceLoader.exists(ip) and ResourceLoader.exists(lp):
		var pic := TextureRect.new()
		pic.texture = load(ip)
		pic.modulate = Color(0.5, 0.52, 0.62, 0.9)
		pic.position = Vector2(1280, 280)
		pic.size = Vector2(340, 340)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(pic)
		var lock := TextureRect.new()
		lock.texture = load(lp)
		lock.position = Vector2(1490, 480)
		lock.size = Vector2(170, 170)
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(lock)
	v.add_child(UiTheme.title("LOCKED", 56, UiTheme.ORANGE))
	var price: int = int(Progress.PRICE.get(key, 0))
	v.add_child(UiTheme.body(tr("Buy it in the Relic Shop for %s coins %s.") % [_commas(price), Progress.unlock_hint(key)], 28))
	var b := Button.new()
	b.text = "TO THE RELIC SHOP"
	b.custom_minimum_size = Vector2(520, 80)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func():   # (the shop opens on this extra's card: press it twice to buy)
		screen = "shop"
		_show_shop(key))
	v.add_child(b)
	b.grab_focus.call_deferred()

# ------------------------------------------------------------------ ending gallery

func _show_gallery() -> void:
	if not Progress.is_unlocked("gallery"):
		_locked_page("ENDING GALLERY", "gallery")
		return
	_page("ENDING GALLERY", tr("%d / %d endings seen. Clear the Arcade with a fighter to see theirs.") % [Progress.endings_seen(), Progress.roster_ids().size()])
	var seen := Progress.seen_endings()
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 18)
	g.position = Vector2(84, 200)
	page.add_child(g)
	var first: Button = null
	var ids := Progress.roster_ids()
	for s in Progress.SECRET:
		if seen.has(s) and FighterDB.by_id.has(s): ids.append(s)
	for fid in ids:
		var ok: bool = seen.has(fid)
		var c := _card(Vector2(278, 370), UiTheme.CREAM if ok else Color(0.4, 0.42, 0.5))
		var b: Button = c[0]
		var v: VBoxContainer = c[1]
		var a := _art(fid, "full", Vector2(240, 270))
		if not ok: a.modulate = Color(0, 0, 0, 0.75)
		v.add_child(a)
		var nm := _shout(_fname(fid).to_upper() if ok else "???", 20, UiTheme.INK if ok else UiTheme.CREAM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		v.add_child(nm)
		var id: String = fid
		if ok: b.pressed.connect(func(): _show_ending(id))
		b.mouse_entered.connect(func(): b.grab_focus())
		g.add_child(b)
		if first == null: first = b
	first.grab_focus.call_deferred()

func _show_ending(fid: String) -> void:
	screen = "gallery_one"
	var i: int = FighterDB.by_id.get(fid, -1)
	var e: Array = FighterDB.defs[i].get("ending", []) if i >= 0 else []
	if e.size() != 2: e = [_fname(fid).to_upper(), "The Colossus is scrap, the Idol is rubble, the relics are yours, and the arena is quiet at last."]
	_page("ENDING")
	_play("ending")
	var etex := UiTheme.ending_art(fid)
	var text_w := 1000.0
	var v := VBoxContainer.new()
	if etex != null:
		# the ending illustration, framed, with the story beside it
		text_w = 580.0
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", UiTheme.slab(UiTheme.INK, UiTheme.GOLD, 10, 22, 6))
		frame.position = Vector2(84, 200)
		frame.custom_minimum_size = Vector2(1080, 620)
		page.add_child(frame)
		var fm := MarginContainer.new()
		for side in ["left", "right", "top", "bottom"]: fm.add_theme_constant_override("margin_" + side, 10)
		frame.add_child(fm)
		var pic := TextureRect.new()
		pic.texture = etex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.custom_minimum_size = Vector2(1060, 596)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fm.add_child(pic)
		v.position = Vector2(1256, 210)
	else:
		var art := _art(fid, "full", Vector2(560, 760))
		art.position = Vector2(110, 180)
		page.add_child(art)
		v.position = Vector2(760, 260)
	v.custom_minimum_size = Vector2(text_w, 0)
	v.add_theme_constant_override("separation", 22)
	page.add_child(v)
	v.add_child(UiTheme.body("THE SUN IDOL CRUMBLES", 28))
	var etitle := UiTheme.title(str(e[0]), 60 if etex == null else 48)
	etitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	etitle.custom_minimum_size = Vector2(text_w, 0)
	v.add_child(etitle)
	var story := UiTheme.body(str(e[1]), 28)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size = Vector2(text_w, 0)
	v.add_child(story)
	var r := Progress.fighter_record(fid)
	var best := UiTheme.title(tr("BEST RANK %s   ·   BEST SCORE %s") % [str(r["rank"]) if str(r["rank"]) != "" else "-", _commas(int(r["best_score"]))], 28, UiTheme.GOLD)
	best.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	best.custom_minimum_size = Vector2(text_w, 0)
	v.add_child(best)
	var b := Button.new()
	b.text = "BACK"
	b.custom_minimum_size = Vector2(300, 70)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func(): show_screen("gallery"))
	v.add_child(b)
	b.grab_focus.call_deferred()

# ------------------------------------------------------------------ theater

func _show_theater() -> void:
	_page("THEATER", tr("Your last %d matches, every round. PIN up to %d to keep them. Replays play only on the build that recorded them.") % [ReplayStore.KEEP, ReplayStore.PIN_MAX])
	var rows := ReplayStore.list()
	if rows.is_empty():
		var e := UiTheme.body("No replays yet: finish a fight and it shows up here.", 30)
		e.position = Vector2(84, 260)
		page.add_child(e)
		return
	var sc := _scroll(Vector2(70, 190), Vector2(1790, 820))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_pad(sc, col)
	var first: Button = null
	var keep_focus := theater_focus
	theater_focus = ""
	for r in rows:
		var head: Dictionary = r["head"]
		var ok: bool = r["ok"]
		var pinned: bool = r.get("pinned", false)
		var line := HBoxContainer.new()   # [the replay's card: watch] [PIN]
		line.add_theme_constant_override("separation", 12)
		var c := _card(Vector2(1342, 88), (UiTheme.CREAM if ok else Color(0.78, 0.78, 0.82)) if not pinned else (UiTheme.GOLD_HI if ok else Color(0.85, 0.8, 0.62)))
		var b: Button = c[0]
		var pb := Button.new()
		pb.text = "UNPIN" if pinned else "PIN"
		pb.custom_minimum_size = Vector2(186, 88)
		var rpath: String = r["path"]
		pb.pressed.connect(func():
			if not ReplayStore.set_pinned(rpath, not pinned):
				_flash(tr("Pins full (%d): unpin one first") % ReplayStore.PIN_MAX)
				return
			theater_focus = rpath
			_show_theater())
		pb.mouse_entered.connect(func(): pb.grab_focus())
		var vb := Button.new()   # EXPORT VIDEO (short replays: saved clips)
		vb.text = "VIDEO"
		vb.custom_minimum_size = Vector2(186, 88)
		vb.disabled = not (ok and ClipExport.offer(head))
		vb.tooltip_text = "Save it as a video file to share" if not vb.disabled else "Only short replays (SAVE CLIP in the Theater makes 10 s ones)"
		var vstage: int = int(head.get("stage", 0))
		vb.pressed.connect(func():
			var started := ClipExport.export_video(self, rpath, vstage, func(out: String) -> void:
				if out == "":
					_flash("The video didn't come out: try again, or SAVE CLIP a shorter one")
					return
				_flash(tr("Video saved: ") + out.get_file())
				if not Handheld.is_handheld(): OS.shell_open(ClipExport.clips_dir()))   # (not on a handheld: a file window over the game, with no mouse to close it)
			_flash("Recording the video in a second window (it closes by itself)..." if started else "Couldn't start the video export"))
		vb.mouse_entered.connect(func(): if not vb.disabled: vb.grab_focus())
		line.add_child(b)
		line.add_child(pb)
		line.add_child(vb)
		if keep_focus == rpath: pb.grab_focus.call_deferred()
		var v: VBoxContainer = c[1]
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		var t := _shout(ReplayStore.describe(head).to_upper() if not head.is_empty() else "DAMAGED FILE", 22)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.clip_text = true
		top.add_child(t)
		top.add_child(_ink(str(head.get("date", "")), 20))
		var w: int = int(head.get("winner", -1))
		var wtxt := tr("Draw") if w < 0 else tr("Won by P%d") % (w + 1)
		if bool(head.get("clip", false)): wtxt = tr("Clip")
		var wins: Array = head.get("wins", [])
		var score := ""
		if int(head.get("rounds", 1)) > 1 and int(head.get("segs", 1)) == 1:
			var parts: Array = []
			for p in mini(wins.size(), (head.get("fighters", []) as Array).size()):
				if str(head["fighters"][p]) != "": parts.append(str(wins[p]))
			score = "   (%s)" % "-".join(parts)
		var star := tr("★ PINNED   ·   ") if pinned else ""
		v.add_child(_ink((tr("%s%s   ·   %s%s   ·   %s   ·   ▶ watch") % [star, wtxt, ReplayStore.rounds_text(head), score, _time(int(head.get("ticks", 0)))]) if ok else star + tr("Unplayable: ") + tr(str(r["why"])), 18, UiTheme.INK if ok else Color(0.55, 0.2, 0.2)))
		var path: String = r["path"]
		var stg: int = int(head.get("stage", 0))
		if ok: b.pressed.connect(func(): _watch(path, stg))
		b.mouse_entered.connect(func(): b.grab_focus())
		col.add_child(line)
		if first == null: first = b
	if keep_focus == "": first.grab_focus.call_deferred()

## Theater: the replay whose PIN was just pressed (its button keeps the focus when the list is rebuilt).
var theater_focus := ""

## A short note over the page (Theater pins full, Daily code problems).
func _flash(text: String, y := 990.0, x := 84.0) -> void:
	var l := UiTheme.body(text, 26)
	l.position = Vector2(x, y)
	l.modulate = Color(1, 0.75, 0.5)
	page.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)

func _watch(path: String, stage: int) -> void:
	pending = "theater"
	menu.set("controls_layer", null)
	menu.call("_go", ["--local", "--training", "--theater=" + path, "--stage=%d" % stage, "--p1=0", "--p2=1"])

# ------------------------------------------------------------------ fighter records

func _show_records() -> void:
	var br: int = Progress.stat("bossrush_best")
	_page("FIGHTER RECORDS", tr("Boss Rush best %s   ·   Survival best %d   ·   Training combo best %d   ·   %d / %d endings") % [_time(br), Progress.stat("survival_best_run"), Progress.stat("tr_combo_best"), Progress.endings_seen(), Progress.roster_ids().size()])
	var rr := Progress.remix_best_rank()
	if Progress.stat("remix_clears") > 0:   # (the Remix's own records)
		var sl := UiTheme.body((tr("Arcade Remix: %d clear   ·   best rank %s   ·   best score %s   ·   best time %s") if Progress.stat("remix_clears") == 1 else tr("Arcade Remix: %d clears   ·   best rank %s   ·   best score %s   ·   best time %s")) % [Progress.stat("remix_clears"), rr if rr != "" else "-", _commas(Progress.stat("remix_best_score")), _time(Progress.stat("remix_best_time"))], 20)
		sl.position = Vector2(84, 150)
		page.add_child(sl)
	var sc := _scroll(Vector2(70, 184), Vector2(1790, 836))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_pad(sc, col)
	var ids := Progress.roster_ids()
	for s in Progress.unlocked_secrets():
		if FighterDB.by_id.has(s): ids.append(s)
	var first: Control = null
	for fid in ids:
		var row := _record_row(fid)
		col.add_child(row)
		if first == null: first = row
	var note := UiTheme.body("★ = ending seen   ·   mastery: each milestone is a level (titles, tile frames, win quotes, coins)", 20)
	note.position = Vector2(900, 1032)
	page.add_child(note)
	if first != null: first.grab_focus.call_deferred()

## One fighter's line in FIGHTER RECORDS: art, name and mastery title, the 8 mastery pips with the next milestone's
## progress bar, and the records (wins, KOs, Arcade / Remix rank, bests).
func _record_row(fid: String) -> Button:
	var r := Progress.fighter_record(fid)
	var md := Progress.mastery(fid)
	var c := _card(Vector2(1680, 112), UiTheme.CREAM)   # (room for the focused card's pop inside the scroll box)
	var b: Button = c[0]
	var v: VBoxContainer = c[1]
	v.get_parent().add_theme_constant_override("margin_top", 6)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	h.add_child(_art(fid, "face", Vector2(92, 92)))
	# name + title
	var nv := VBoxContainer.new()
	nv.custom_minimum_size = Vector2(420, 0)
	nv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nv.add_theme_constant_override("separation", 0)
	h.add_child(nv)
	nv.add_child(_shout(_fname(fid).to_upper() + ("  ★" if bool(r["ending_seen"]) else ""), 26))
	var tl := _ink(("★ " + Progress.title_text(str(md["title"]))) if str(md["title"]) != "" else "No title yet", 20, Color(0.75, 0.35, 0.05) if str(md["title"]) != "" else Color(UiTheme.INK, 0.6))
	nv.add_child(tl)
	var fr: int = int(md["frame"])
	if fr > 0:
		var frow := HBoxContainer.new()
		frow.add_theme_constant_override("separation", 6)
		frow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var medal := Progress.frame_medal(fr)
		if medal != null:
			var mr := TextureRect.new()
			mr.texture = medal
			mr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			mr.custom_minimum_size = Vector2(30, 30)
			mr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frow.add_child(mr)
		var fl := _ink(tr("%s FRAME") % tr(Progress.FRAME_NAMES[fr]), 15, Color(UiTheme.INK, 0.7))
		fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frow.add_child(fl)
		nv.add_child(frow)
	# mastery: 8 pips, then the bar to the next milestone
	var mv := VBoxContainer.new()
	mv.custom_minimum_size = Vector2(500, 0)
	mv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_theme_constant_override("separation", 4)
	h.add_child(mv)
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 6)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_child(pips)
	pips.add_child(_shout(tr("MASTERY %d / %d") % [md["level"], md["max"]], 20))
	for i in Progress.MASTERY.size():
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(22, 22)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.tooltip_text = "%s: %s" % [tr(Progress.MASTERY[i]["desc"]), Progress.mastery_reward_text(fid, i)]
		pip.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.GOLD if bool(md["done"][i]) else Color(1, 1, 1, 0.5), UiTheme.INK, 2, 11, 0))
		pips.add_child(pip)
	var nxt: Dictionary = md["next"]
	var brow := HBoxContainer.new()
	brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mv.add_child(brow)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = 1.0 if nxt.is_empty() else float(md["have"]) / maxf(1.0, float(md["need"]))
	bar.custom_minimum_size = Vector2(200, 14)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if nxt.is_empty(): bar.add_theme_stylebox_override("fill", UiTheme.box(Color(0.35, 0.75, 0.4), UiTheme.INK, 2, 8, 0))
	brow.add_child(bar)
	var nt := tr("  MASTERED") if nxt.is_empty() else tr("  Next: %s  (%d / %d)") % [tr(nxt["desc"]), md["have"], md["need"]]
	brow.add_child(_ink(nt, 17))
	if not nxt.is_empty():
		var nx: int = Progress.MASTERY.find(nxt)
		var rw := _ink(tr("Reward: ") + Progress.mastery_reward_text(fid, nx), 15, Color(UiTheme.INK, 0.7))
		rw.clip_text = true
		rw.custom_minimum_size = Vector2(480, 0)
		mv.add_child(rw)
	# records
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 22)
	g.add_theme_constant_override("v_separation", 0)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(g)
	var cells := [["WINS", str(r["wins"])], ["KOs", str(r["kos"])],
		["ARCADE", str(r["rank"]) if str(r["rank"]) != "" else ("CLEAR" if bool(r["cleared"]) else "-")],
		["REMIX", str(r["remix_rank"]) if str(r["remix_rank"]) != "" else "-"],
		["BEST SCORE", _commas(int(r["best_score"])) if int(r["best_score"]) > 0 else "-"], ["BEST TIME", _time(int(r["best_time"]))],
		["SURVIVAL", tr("%d wins") % int(r["survival_best"]) if int(r["survival_best"]) > 0 else "-"], ["COMBO", tr("%d hits") % int(r["tr_combo"]) if int(r["tr_combo"]) > 0 else "-"]]
	for cell in cells:
		var cv := VBoxContainer.new()
		cv.custom_minimum_size = Vector2(150, 0)
		cv.add_theme_constant_override("separation", -4)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(_ink(cell[0], 14, Color(UiTheme.INK, 0.6)))
		cv.add_child(_shout(cell[1], 21))
		g.add_child(cv)
	b.mouse_entered.connect(func(): b.grab_focus())
	return b

# ------------------------------------------------------------------ input and toasts

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if PadKeyboard.is_open(get_tree()): return
	if PadKeyboard.open_for_event(e, get_viewport()): return   # (a pad's A on the friend's-code box: on-screen keyboard)
	if GameConfig.fullscreen_key(e):
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and get_viewport().gui_get_focus_owner() is LineEdit and (e as InputEventKey).physical_keycode != KEY_ESCAPE:
		return   # (typing a Daily Brawl friend's code: letters and Backspace go to the box, not the menu)
	var back_key := false
	var step := ""
	var press := false
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.physical_keycode
		var kb: Array = LocalInput.kb[0]
		if k == KEY_ESCAPE or k == KEY_BACKSPACE or k == kb[5]: back_key = true
		elif k == kb[0]: step = "ui_up"
		elif k == kb[1]: step = "ui_down"
		elif k == kb[2]: step = "ui_left"
		elif k == kb[3]: step = "ui_right"
		elif (k == kb[4] or k == kb[6]) and k != KEY_ENTER and k != KEY_SPACE: press = true
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B:
		back_key = true
	if back_key:
		get_viewport().set_input_as_handled()
		back()
	elif step != "" and not e.physical_keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		var ev := InputEventAction.new()
		ev.action = step
		ev.pressed = true
		Input.parse_input_event(ev)
	elif press:
		get_viewport().set_input_as_handled()
		var f := get_viewport().gui_get_focus_owner()
		if f is BaseButton and not (f as BaseButton).disabled: (f as BaseButton).pressed.emit()

func _process(delta: float) -> void:
	if _toast == null:
		if Progress.toasts.is_empty(): return
		_toast = toast_panel(Progress.pop_toast())
		add_child(_toast)
		_toast.position = Vector2(1920 - 400, 1090)
		_toast_t = 0.0
		return
	_toast_t += delta
	var y := 1080.0 - _toast.size.y - 40.0
	var k := clampf(_toast_t / 0.25, 0.0, 1.0) if _toast_t < 3.0 else 1.0 - clampf((_toast_t - 3.0) / 0.25, 0.0, 1.0)
	_toast.position = Vector2(1880 - _toast.size.x, lerpf(1100.0, y, k))
	if _toast_t > 3.3:
		_toast.queue_free()
		_toast = null
