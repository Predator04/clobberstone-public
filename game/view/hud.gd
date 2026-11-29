## Player panels (life, stones, Power gauge, wins) and the round banner.
class_name Hud
extends CanvasLayer

const STONE_COLORS := StoneLook.COLORS
const GEM_EMPTY := Color(0.13, 0.15, 0.27)        # an empty stone socket: dark inside...
const GEM_EMPTY_EDGE := Color(0.6, 0.65, 0.84)    # ... with a light rim, so all three sockets read on the card
const WIN_EMPTY := Color(0.1, 0.1, 0.18)          # a round-win socket (top right of the card): dark with a gold rim...
const WIN_EDGE := Color(0.85, 0.66, 0.2)          # ... lit gold with a white rim once that round is won

var panels := []
var banner: Label
var phase_label: Label
var start_label: Label   # under the banner: "Hit ATTACK on GO!", then each player's PERFECT / FALSE START
var help: Label
var note: Label
var results: PanelContainer
var results_grid: GridContainer
var results_shown := -1
var results_hint: Label
var results_quote: Label   # the winner's line
var match_box: VBoxContainer   # the after-match choices, under the results table
var replay_label: Label
var boss_box: VBoxContainer
var boss_bar: ProgressBar
var boss_name: Label
var clock: PanelContainer      # the round clock, top centre (only with a time limit)
var clock_label: Label
var win_target := 0            # set by main.gd before setup(): rounds to win the match (win sockets on the cards); 0 = none
var seat_slots: Array = []     # main.gd's slots at the last setup() (for seat names)

## Session scoreboard (one sitting: Rematch / Change fighters / Change stage keep it; the main menu resets it):
## match wins per seat, and how many matches were decided. main.gd books them when a match is decided.
static var session_wins: Array[int] = [0, 0, 0, 0]
static var session_matches := 0
## The stone-socket hint (the first stone a person picks up shows what the sockets are): once per seat per session.
static var stone_hint_seen: Array[bool] = [false, false, false, false]
const STONE_HINT_SECS := 4.5
## "P2 HAS 2 STONES!": every time a fighter gets to one stone short of Clobber Mode, a callout under the phase line
## (in their colour) for STONE_CALL_SECS, so the other three know whom to go after (tests/stone_race_probe.gd).
var stone_call: Label
var stone_call_t := -1.0
const STONE_CALL_SECS := 2.6

## Team battles: each team's colour (the card tint and its letter badge) and letter. Not the boss / Gauntlet fights.
const TEAM_COLORS := [Color(1.0, 0.5, 0.18), Color(0.2, 0.75, 0.95)]

static func teams_shown(s: SimState) -> bool:
	return s != null and s.teams == 1 and not Boss.active(s) and not Mobs.active(s)

static func team_letter(team: int) -> String:
	return "A" if team == 0 else "B"

static func session_reset() -> void:
	session_wins = [0, 0, 0, 0]
	session_matches = 0

## --store-shot (docs/store/capture_shots.sh, capture_clips.sh): store screenshots and trailer clips of a --demo fight
## show the seats as P1-P4 and leave out the pause chip; --no-help-chip only leaves out the chip. Command line only.
static var STORE_SHOT := "--store-shot" in OS.get_cmdline_user_args()

## One naming scheme for seats everywhere (HUD cards, overhead tags, callouts, results, banners): people are "P1".."P4"
## (or the name they set, when use_name), CPUs "CPU" ("CPU 3", by seat, when more than one CPU is fighting, or with
## colour-blind colours on so colour is never the only cue), the Training dummy "DUMMY". s: the fight (who's active).
static func seat_name(slots: Array, p: int, s: SimState = null, use_name := true) -> String:
	if p < 0 or p >= slots.size(): return "P%d" % (p + 1)
	var kind: String = str(slots[p].get("kind", "human"))
	if STORE_SHOT and kind == "cpu": return "P%d" % (p + 1)   # (store screenshots of a --demo fight: seats read as players)
	if kind == "dummy": return TranslationServer.translate("DUMMY")
	if kind == "cpu":
		var cpus := 0
		for q in slots.size():
			var on: bool = int(slots[q].get("char", -1)) >= 0
			if s != null and q < s.fighters.size(): on = s.fighters[q][D.F_ACTIVE] == 1
			if on and str(slots[q].get("kind", "")) == "cpu": cpus += 1
		return TranslationServer.translate("CPU %d") % (p + 1) if cpus > 1 or GameConfig.cb() else TranslationServer.translate("CPU")
	var nm: String = GameConfig.clean_name(str(slots[p].get("name", ""))) if use_name else ""
	return "P%d" % (p + 1) if nm == "" else nm.to_upper()

## The live 3D faces from the last setup(), per seat: kept for the next one (a new round, a replay, a challenger) when
## that seat's fighter, costume and colours haven't changed, so the model isn't built again (see _take_face).
var face_cache := {}
var faces_reused := 0   # (how many the last setup() kept: main.gd's view timing log)

func setup(s: SimState, slots: Array) -> void:
	results_shown = -1   # (the cards and the results table are built anew: fill the table again. After an instant replay or a NEW CHALLENGER on the results it stayed empty)
	for k in face_cache:   # (taken off the old cards first, so freeing those doesn't free them)
		var fc: Variant = face_cache[k]
		if is_instance_valid(fc) and fc.get_parent() != null: fc.get_parent().remove_child(fc)
	for c in get_children(): c.queue_free()
	panels.clear()
	seat_slots = slots
	var old_faces := face_cache
	face_cache = {}
	faces_reused = 0
	var row := HBoxContainer.new()
	row.anchor_left = 0.0
	row.anchor_right = 1.0
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_top = -120
	row.offset_bottom = -10
	row.offset_left = 30
	row.offset_right = -30
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		var pc: Color = FighterView.player_color(p)
		# one slot per player: a raised navy slab, with the fighter's live 3D head popping out of a medallion on the left
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(360, 0)   # mini cards: the fight is the show
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)
		var panel := PanelContainer.new()
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		panel.offset_bottom = -7   # (room for the slab's side)
		var on_team: bool = teams_shown(s)
		var team_col: Color = TEAM_COLORS[0 if f[D.F_TEAM] == 0 else 1]
		# team battles: the card's slab takes a wash of the team colour, so allies' cards match at a glance
		var card_bg := Color(0.07, 0.09, 0.22, 0.88) if not on_team else Color(Color(0.07, 0.09, 0.22).lerp(team_col, 0.32), 0.9)
		var sb := UiTheme.slab(card_bg, pc, 7, 16, 4)
		sb.content_margin_left = 100; sb.content_margin_right = 10; sb.content_margin_top = 5; sb.content_margin_bottom = 5
		panel.add_theme_stylebox_override("panel", sb)
		slot.add_child(panel)
		var medal := Panel.new()
		var msb := StyleBoxFlat.new()
		msb.bg_color = pc.lerp(Color.WHITE, 0.2)
		msb.border_color = team_col if on_team else UiTheme.INK   # (team battles: a ring in the team colour)
		msb.set_border_width_all(5 if on_team else 4)
		msb.set_corner_radius_all(40)
		msb.shadow_color = Color(0, 0, 0, 0.35)
		msb.shadow_offset = Vector2(0, 4)
		msb.shadow_size = 2
		msb.anti_aliasing = true
		medal.add_theme_stylebox_override("panel", msb)
		medal.position = Vector2(10, 12)
		medal.size = Vector2(80, 80)
		medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(medal)
		var costume := 0   # (a second fighter of the same kind wears the alternate colours, as in the arena)
		for q in p:
			if s.fighters[q][D.F_ACTIVE] == 1 and s.fighters[q][D.F_CHAR] == f[D.F_CHAR]: costume = 1 - costume
		if p < slots.size() and slots[p].has("look"): costume = int(slots[p]["look"])   # (main.gd's pick for the arena)
		var face := _take_face(old_faces, p, f[D.F_CHAR], costume)
		face.position = Vector2(8, 2)
		face.size = Vector2(84, 98)
		slot.add_child(face)
		face.set_fighter(f[D.F_CHAR], costume)
		if AssistMarks.on():   # COLOUR ASSIST: the seat's shape on the medallion (as over the fighter's head)
			var shp := TextureRect.new()
			shp.texture = AssistMarks.seat_tex(p)
			shp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			shp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			shp.modulate = pc.lerp(Color.WHITE, 0.15)
			shp.position = Vector2(62, 66)
			shp.size = Vector2(34, 34)
			shp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_child(shp)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 2)
		panel.add_child(v)
		var top := HBoxContainer.new()
		v.add_child(top)
		var tag_text: String = seat_name(slots, p, s, false)   # P1 / CPU 3 / DUMMY (the seat, not the player's name: the card is small)
		var tag := UiTheme.badge(tag_text, pc, 15, 0)   # (the same size in LARGE text: the name beside it needs the room)
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(tag)
		var fnt: Font = UiTheme.font()
		var team_w := 0.0
		if on_team:   # the team's letter on its own badge, in the team colour, right after the seat
			var tb := UiTheme.badge(team_letter(f[D.F_TEAM]), team_col.darkened(0.15), 15, 0)
			tb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			top.add_child(tb)
			team_w = fnt.get_string_size("A", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 30.0
		var name_text: String = " " + String(def["name"]).to_upper()
		# 20 px, shrunk to fit what's left of the card's 250 px text column after the badges and the win sockets
		# (CAPTAIN CRABHAMMER); clipped with an ellipsis if even the smallest size won't fit
		var room: float = 250.0 - (fnt.get_string_size(tag_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 30.0) - team_w - 8.0 - float(win_target * 20)
		# (TEXT SIZE: LARGE starts two sizes up, with the same floor; the size found is used as it is, bump 0: a name
		# made bigger after it was fitted is a name cut short)
		var big := GameConfig.text_big()
		var name_px := 22 if big else 20
		while name_px > 13 and fnt.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x > room: name_px -= 1
		var name := UiTheme.title(name_text, name_px, Color.WHITE, 0)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name.clip_text = true
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top.add_child(name)
		# win sockets: one per round needed for the match (Versus), lit gold as rounds are won
		var wins := HBoxContainer.new()
		wins.add_theme_constant_override("separation", 3)
		wins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(wins)
		var sockets: Array = []
		for w in win_target:
			var sk := Panel.new()
			sk.custom_minimum_size = Vector2(17, 17)
			sk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sk.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ssb := StyleBoxFlat.new()
			ssb.set_corner_radius_all(9)
			ssb.set_border_width_all(3)
			ssb.bg_color = WIN_EMPTY
			ssb.border_color = WIN_EDGE
			ssb.anti_aliasing = true
			sk.add_theme_stylebox_override("panel", ssb)
			wins.add_child(sk)
			sockets.append(ssb)
		# life: a glossy tube; the white "chip" behind it shows the damage just taken, then drains away
		var chip := _bar(Color(1.0, 0.95, 0.85), 18)
		v.add_child(chip)
		var hp := _bar(_life_color(pc), 18)   # in the player's colour (refresh() makes it pulse when low)
		hp.set_anchors_preset(Control.PRESET_FULL_RECT)
		hp.add_theme_stylebox_override("background", StyleBoxEmpty.new())
		chip.add_child(hp)
		chip.add_child(_gloss())
		var bottom := HBoxContainer.new()
		bottom.add_theme_constant_override("separation", 4)
		v.add_child(bottom)
		var gems := []
		var gem_nodes := []
		var assist := AssistMarks.on()
		for g in D.STONE_COUNT:
			# a raised pebble that lights up in the stone's colour, with a little shine
			var c := Panel.new()
			c.custom_minimum_size = Vector2(18, 14) if not assist else Vector2(22, 18)
			c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var gsb := StyleBoxFlat.new()
			gsb.set_corner_radius_all(7)
			gsb.set_border_width_all(2)
			gsb.border_color = GEM_EMPTY_EDGE   # (an empty socket: a light rim so it reads on the navy card)
			gsb.bg_color = GEM_EMPTY
			gsb.shadow_color = UiTheme.INK
			gsb.shadow_offset = Vector2(0, 2)
			gsb.shadow_size = 1
			gsb.anti_aliasing = true
			c.add_theme_stylebox_override("panel", gsb)
			var shine := Panel.new()
			var ssb := StyleBoxFlat.new()
			ssb.bg_color = Color(1, 1, 1, 0.55)
			ssb.set_corner_radius_all(4)
			shine.add_theme_stylebox_override("panel", ssb)
			shine.position = Vector2(4, 3)
			shine.size = Vector2(6, 3)
			shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.add_child(shine)
			# the stone's own picture over the socket once it's held (bigger than the socket, so it reads)
			var gp := TextureRect.new()
			gp.texture = StoneLook.pic(g)
			gp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			gp.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			gp.size = Vector2(28, 28)
			gp.position = Vector2(-5, -7)
			gp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gp.visible = false
			c.add_child(gp)
			c.set_meta("pic", gp)
			c.set_meta("shine", shine)
			if assist:   # COLOUR ASSIST: the stone's symbol on its socket (faint while empty), no picture
				gp.texture = null
				var sym := TextureRect.new()
				sym.texture = AssistMarks.stone_tex(g)
				sym.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				sym.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				sym.size = Vector2(22, 22)
				sym.position = Vector2(0, -2)
				sym.mouse_filter = Control.MOUSE_FILTER_IGNORE
				c.add_child(sym)
				c.set_meta("sym", sym)
			bottom.add_child(c)
			gems.append(gsb)
			gem_nodes.append(c)
		var pow := _bar(UiTheme.SKY, 10)
		pow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pow.add_child(_gloss())
		bottom.add_child(pow)
		# item gauge: what you hold and how much is left in it
		var item := Label.new()
		item.add_theme_font_size_override("font_size", UiTheme.fs(14, 2))   # (>= 9 px on a Steam Deck; LARGE: 16, and clipped: a wider line here pushed the card over its neighbour)
		item.clip_text = true
		item.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
		item.add_theme_color_override("font_outline_color", UiTheme.INK)
		item.add_theme_constant_override("outline_size", 5)
		item.custom_minimum_size = Vector2(0, UiTheme.fs(14, 2) + 1)
		v.add_child(item)
		slot.visible = f[D.F_ACTIVE] == 1
		# the stone-socket hint: a little tag over the card the first time this person picks up a stone (see refresh)
		var hint := UiTheme.badge("", UiTheme.ORANGE, 16)
		hint.position = Vector2(96, -40)
		hint.visible = false
		slot.add_child(hint)
		var stones_now := 0
		for g in D.STONE_COUNT:
			if f[D.F_STONES] & (1 << g): stones_now += 1
		# the KO race (Sim.respawn_on): this seat's KO tally on a tab over the card's right end (refresh keeps it)
		var kob := UiTheme.badge("", pc.darkened(0.15), 17)
		kob.position = Vector2(250, -30)
		kob.visible = false
		slot.add_child(kob)
		# mastery (Progress.mastery_title): a person's title for this fighter, on the item line while it holds nothing
		var mtitle := ""
		if str(slots[p].get("kind", "")) == "human" and f[D.F_ACTIVE] == 1 and Progress.offline_play():
			mtitle = Progress.mastery_title(String(def["id"]))
		panels.append({"ko_badge": kob, "title": mtitle, "hp": hp, "chip": chip, "chip_hold": 0.0, "last_hp": f[D.F_HP], "shake": 0.0, "gems": gems, "gem_nodes": gem_nodes, "pow": pow,
			"wins": sockets, "panel": slot, "box": panel, "medal": medal, "style": sb, "pc": pc, "face": face, "item": item,
			"human": str(slots[p].get("kind", "")) == "human", "hint": hint, "hint_t": -1.0, "stones": stones_now})
	for k in old_faces:   # faces nobody took (that seat's fighter changed, or it's gone)
		var fc: Variant = old_faces[k]
		if is_instance_valid(fc): fc.queue_free()
	banner = Label.new()
	banner.anchor_left = 0.0
	banner.anchor_right = 1.0
	banner.anchor_top = 0.3
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 96)
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	banner.add_theme_constant_override("outline_size", 18)
	banner.add_theme_font_override("font", UiTheme.font())
	banner.add_theme_color_override("font_outline_color", UiTheme.INK)
	banner.add_theme_color_override("font_shadow_color", UiTheme.INK)   # (the logo's navy extrusion under the words)
	banner.add_theme_constant_override("shadow_offset_x", 0)
	banner.add_theme_constant_override("shadow_offset_y", 8)
	banner.add_theme_constant_override("shadow_outline_size", 18)
	_banner_px = 96
	add_child(banner)
	start_label = Label.new()
	start_label.anchor_left = 0.0
	start_label.anchor_right = 1.0
	start_label.anchor_top = 0.47
	start_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start_label.add_theme_font_size_override("font_size", 38)
	start_label.add_theme_font_override("font", UiTheme.font())
	start_label.add_theme_color_override("font_outline_color", UiTheme.INK)
	start_label.add_theme_constant_override("outline_size", 10)
	start_label.add_theme_color_override("font_shadow_color", UiTheme.INK)
	start_label.add_theme_constant_override("shadow_offset_x", 0)
	start_label.add_theme_constant_override("shadow_offset_y", 4)
	start_label.add_theme_constant_override("shadow_outline_size", 10)
	add_child(start_label)
	# the callout pictures (READY? FIGHT! 3 2 1 GO! K.O.! WINS! ...) that stand in for the banner's words: _process
	callout = TextureRect.new()
	callout.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	callout.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	callout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout.visible = false
	add_child(callout)
	callout_name = UiTheme.title("", 70, Color.WHITE)
	callout_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	callout_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout_name.visible = false
	add_child(callout_name)
	callout_sub = UiTheme.title("", 36, UiTheme.CREAM)
	callout_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	callout_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	callout_sub.visible = false
	add_child(callout_sub)
	_co_key = ""
	# results panel: this fight's tallies, shown while the winner celebrates
	results = PanelContainer.new()
	results.anchor_left = 0.5; results.anchor_right = 0.5
	results.anchor_top = 0.63; results.anchor_bottom = 0.63
	results.grow_horizontal = Control.GROW_DIRECTION_BOTH
	results.grow_vertical = Control.GROW_DIRECTION_BOTH
	var rsb := UiTheme.box(Color(0.06, 0.08, 0.2, 0.9), UiTheme.GOLD, 5, 22, 8)
	rsb.content_margin_left = 28; rsb.content_margin_right = 28
	rsb.content_margin_top = 14; rsb.content_margin_bottom = 16
	results.add_theme_stylebox_override("panel", rsb)
	results_grid = GridContainer.new()
	results_grid.columns = 5
	results_grid.add_theme_constant_override("h_separation", 36)
	results_grid.add_theme_constant_override("v_separation", 6)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	results.add_child(rv)
	results_quote = Label.new()
	results_quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	results_quote.add_theme_font_size_override("font_size", UiTheme.fs(24))
	results_quote.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	rv.add_child(results_quote)
	rv.add_child(results_grid)
	results_hint = Label.new()
	results_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	results_hint.add_theme_font_size_override("font_size", UiTheme.fs(18))
	results_hint.modulate = Color(1, 1, 1, 0.7)
	rv.add_child(results_hint)
	# after a decided match: REMATCH / CHANGE FIGHTERS / ... (filled by show_match_menu)
	match_box = VBoxContainer.new()
	match_box.theme = UiTheme.theme()
	match_box.add_theme_constant_override("separation", 10)
	match_box.visible = false
	rv.add_child(match_box)
	boss_box = VBoxContainer.new()
	boss_box.anchor_left = 0.25; boss_box.anchor_right = 0.75; boss_box.anchor_top = 0.03
	var bl := Label.new()
	boss_name = bl
	bl.text = "BRASS COLOSSUS"
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bl.add_theme_font_size_override("font_size", 30)
	bl.add_theme_font_override("font", UiTheme.font())
	bl.add_theme_color_override("font_outline_color", Color.BLACK)
	bl.add_theme_constant_override("outline_size", 8)
	bl.modulate = Color(1, 0.8, 0.45)
	boss_box.add_child(bl)
	boss_bar = _bar(Color(0.9, 0.25, 0.15), 18)
	boss_box.add_child(boss_bar)
	boss_box.visible = false
	add_child(boss_box)
	replay_label = Label.new()
	replay_label.anchor_left = 0.0; replay_label.anchor_right = 1.0; replay_label.anchor_top = 0.16
	replay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	replay_label.add_theme_font_size_override("font_size", 30)
	replay_label.add_theme_color_override("font_outline_color", Color.BLACK)
	replay_label.add_theme_constant_override("outline_size", 8)
	replay_label.modulate = Color(1, 0.4, 0.35)
	replay_label.add_theme_font_override("font", UiTheme.font())
	replay_label.add_theme_color_override("font_outline_color", UiTheme.INK)
	add_child(replay_label)
	results.visible = false
	# the winner's action art beside the results (view/pause_screen.gd fighter_splash), on a glow of their colour
	winner_glow = TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	var gg := Gradient.new()
	gg.set_color(0, Color(1, 1, 1, 0.55))
	gg.set_color(1, Color(1, 1, 1, 0.0))
	gt.gradient = gg
	gt.width = 256; gt.height = 256
	winner_glow.texture = gt
	winner_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	winner_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	winner_glow.visible = false
	add_child(winner_glow)
	winner_art = TextureRect.new()
	winner_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	winner_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	winner_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	winner_art.visible = false
	add_child(winner_art)
	add_child(results)
	phase_label = Label.new()
	phase_label.anchor_left = 0.0
	phase_label.anchor_right = 1.0
	phase_label.anchor_top = 0.08
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_label.add_theme_font_size_override("font_size", 44)
	phase_label.add_theme_color_override("font_outline_color", Color.BLACK)
	phase_label.add_theme_constant_override("outline_size", 12)
	phase_label.add_theme_font_override("font", UiTheme.font())
	phase_label.add_theme_color_override("font_outline_color", UiTheme.INK)
	phase_label.add_theme_color_override("font_shadow_color", UiTheme.INK)
	phase_label.add_theme_constant_override("shadow_offset_x", 0)
	phase_label.add_theme_constant_override("shadow_offset_y", 4)
	phase_label.add_theme_constant_override("shadow_outline_size", 12)
	add_child(phase_label)
	stone_call = Label.new()
	stone_call.anchor_left = 0.0
	stone_call.anchor_right = 1.0
	stone_call.anchor_top = 0.155
	stone_call.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stone_call.add_theme_font_size_override("font_size", 46)
	stone_call.add_theme_constant_override("outline_size", 14)
	stone_call.add_theme_font_override("font", UiTheme.font())
	stone_call.add_theme_color_override("font_outline_color", UiTheme.INK)
	stone_call.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stone_call.visible = false
	stone_call_t = -1.0
	add_child(stone_call)
	note = Label.new()
	note.anchor_left = 0.0
	note.anchor_right = 1.0
	note.anchor_top = 0.02
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 26)
	note.add_theme_color_override("font_outline_color", Color.BLACK)
	note.add_theme_constant_override("outline_size", 8)
	note.modulate = Color(1, 0.9, 0.65)
	note.add_theme_font_override("font", UiTheme.font())
	note.add_theme_color_override("font_outline_color", UiTheme.INK)
	add_child(note)
	# the round clock: a small pill at the top centre whenever there's a time limit (see _update_clock)
	clock = PanelContainer.new()
	var csb := UiTheme.box(Color(UiTheme.INK, 0.72), Color(1, 1, 1, 0.35), 2, 14, 0)
	csb.content_margin_left = 16; csb.content_margin_right = 16; csb.content_margin_top = 1; csb.content_margin_bottom = 3
	clock.add_theme_stylebox_override("panel", csb)
	clock.anchor_left = 0.5; clock.anchor_right = 0.5
	clock.offset_top = 8
	clock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_label = UiTheme.title("0:00", 30, UiTheme.CREAM)
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.add_child(clock_label)
	clock.visible = false
	add_child(clock)
	help = Label.new()   # a small chip in the corner: how to pause (the controls are in the pause menu)
	help.position = Vector2(20, 16)
	help.add_theme_font_size_override("font_size", UiTheme.fs(15))
	var hs := UiTheme.box(Color(UiTheme.INK, 0.7), Color(UiTheme.INK, 0.0), 0, 10, 0)
	hs.content_margin_left = 10; hs.content_margin_right = 10; hs.content_margin_top = 5; hs.content_margin_bottom = 5
	help.add_theme_stylebox_override("normal", hs)
	add_child(help)
	help.visible = not (STORE_SHOT or "--no-help-chip" in OS.get_cmdline_user_args())   # (store screenshots: no pause chip)
	refresh_help()
	_apply_hud_size(row)

## Options > ACCESSIBILITY > HUD SIZE: the player cards and the smaller fight text drawn bigger (the banner, the phase
## line, the 2-stones callout and the results box are big already, and a bigger results box would cover the cards).
## The cards grow up from the bottom centre (four at 125% still fit a 16:9 screen), top text grows down from the top.
func _apply_hud_size(row: Control) -> void:
	var k := GameConfig.hud_k()
	if k <= 1.0: return
	for e in [[row, 0.5, 1.0], [help, 0.0, 0.0], [note, 0.5, 0.0], [boss_box, 0.5, 0.0], [replay_label, 0.5, 0.0],
			[start_label, 0.5, 0.5]]:
		var c: Control = e[0]
		var px: float = e[1]
		var py: float = e[2]
		c.scale = Vector2(k, k)
		var pin := func(): c.pivot_offset = Vector2(c.size.x * px, c.size.y * py)
		pin.call()
		c.resized.connect(pin)

var help_fam := -1   # the pad family the chip names Start for (redone when P1 picks up another kind of pad)

## The pause chip: P1's pad's name for Start (Start / Options / +) and Esc. Debug builds add F1 / F5.
func refresh_help() -> void:
	help_fam = LocalInput.seat_family(0)
	var dbg := "  ·  F1 hitboxes  F5 restart" if OS.is_debug_build() else ""   # (debug keys: editor / debug builds only)
	help.text = tr("%s / Esc: pause  ·  controls in the pause menu%s") % [LocalInput.pad_label(JOY_BUTTON_START, help_fam), dbg]

func _bar(c: Color, h: int) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(0, h)
	b.show_percentage = false
	var bg := UiTheme.box(Color(0.1, 0.11, 0.2), UiTheme.INK, 3, 10, 0)
	bg.content_margin_left = 0; bg.content_margin_right = 0; bg.content_margin_top = 0; bg.content_margin_bottom = 0
	var fg := UiTheme.box(c, UiTheme.INK, 3, 10, 0)
	fg.content_margin_left = 0; fg.content_margin_right = 0; fg.content_margin_top = 0; fg.content_margin_bottom = 0
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.set_meta("fill", fg)
	return b

## The shine along the top of a bar: makes the flat bar read as a rounded glass tube.
func _gloss() -> Panel:
	var g := Panel.new()
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(1, 1, 1, 0.28)
	gs.set_corner_radius_all(6)
	g.add_theme_stylebox_override("panel", gs)
	g.anchor_left = 0.0; g.anchor_right = 1.0; g.anchor_top = 0.0; g.anchor_bottom = 0.45
	g.offset_left = 4; g.offset_right = -4; g.offset_top = 2; g.offset_bottom = 0
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g

var _last_t := 0.0

func refresh(s: SimState, wins: Array, t: float) -> void:
	var dt := clampf(t - _last_t, 0.0, 0.1)
	_last_t = t
	for p in panels.size():
		var f: PackedInt32Array = s.fighters[p]
		var ui: Dictionary = panels[p]
		var def: Dictionary = FighterDB.defs[f[D.F_CHAR]]
		ui["hp"].max_value = def["hp"]
		ui["hp"].value = lerpf(ui["hp"].value, f[D.F_HP], 0.35)
		ui["chip"].max_value = def["hp"]
		if f[D.F_HP] < ui["last_hp"]:   # just took a hit: hold the chip, shake the panel
			ui["chip_hold"] = 0.55
			ui["shake"] = minf(1.0, ui["shake"] + 0.35 + (ui["last_hp"] - f[D.F_HP]) / maxf(float(def["hp"]), 1.0) * 4.0)
		ui["last_hp"] = f[D.F_HP]
		ui["chip_hold"] = maxf(ui["chip_hold"] - dt, 0.0)
		if ui["chip"].value < f[D.F_HP] or ui["chip_hold"] <= 0.0:
			ui["chip"].value = move_toward(ui["chip"].value, f[D.F_HP], float(def["hp"]) * 0.6 * dt) if ui["chip"].value > f[D.F_HP] else float(f[D.F_HP])
		ui["shake"] = maxf(ui["shake"] - dt * 3.0, 0.0)
		var jolt: Vector2 = Vector2(sin(t * 73.0), cos(t * 61.0) * 0.5) * 9.0 * float(ui["shake"]) * GameConfig.shake_k()
		ui["box"].position = jolt
		ui["face"].position = Vector2(8, 2) + jolt * 1.4
		ui["medal"].position = Vector2(10, 12) + jolt
		ui["face"].show_state(f, t)
		var sb: StyleBoxFlat = ui["style"]
		var edge: Color = ui["pc"].lerp(Color.WHITE, 0.35 + 0.35 * sin(t * 9.0)) if f[D.F_PC] > 0 else ui["pc"]
		if sb.border_color != edge: sb.border_color = edge
		var life: float = float(f[D.F_HP]) / maxf(float(def["hp"]), 1.0)
		var fill: StyleBoxFlat = ui["hp"].get_meta("fill")
		# the player's own colour; under a quarter it pulses towards white so low life still jumps out
		var lc: Color = _life_color(ui["pc"])
		if life <= 0.25: lc = lc.lerp(Color.WHITE, 0.25 + 0.3 * sin(t * 10.0))
		if fill.bg_color != lc: fill.bg_color = lc
		var just_won: bool = s.round_over > 70 and s.winner >= 0 and (p == s.winner or Sim._ally(s, p, s.winner))
		var won_n: int = wins[p] + (1 if just_won else 0)   # (as in the results: the sim books the win next fight)
		var sockets: Array = ui["wins"]
		var match_point: bool = won_n == sockets.size() - 1 and s.round_over == 0   # (one more round wins the match)
		for w in sockets.size():
			var ssb: StyleBoxFlat = sockets[w]
			var lit: bool = w < won_n
			var s_bg: Color = UiTheme.GOLD_HI if lit else WIN_EMPTY
			var s_edge: Color = Color.WHITE if lit else WIN_EDGE
			if match_point and w == won_n:   # the last empty socket glows on and off: this player is at match point
				var k := 0.5 + 0.5 * sin(t * 5.0)
				s_bg = WIN_EMPTY.lerp(UiTheme.GOLD, 0.45 * k)
				s_edge = WIN_EDGE.lerp(Color.WHITE, k)
			_paint(ssb, s_bg, s_edge)
		var stones_n := 0
		for g in D.STONE_COUNT:
			if (f[D.F_STONES] & (1 << g)) != 0: stones_n += 1
		var one_short: bool = stones_n == D.STONE_COUNT - 1 and f[D.F_PC] == 0
		if one_short and int(ui["stones"]) < stones_n and s.round_over == 0: _stone_call(s, p, ui)
		for g in D.STONE_COUNT:
			var has: bool = (f[D.F_STONES] & (1 << g)) != 0
			var gsb: StyleBoxFlat = ui["gems"][g]
			# (the colours are worked out first and set once, only if they changed: a StyleBoxFlat setter redraws
			# everything that uses the box, every frame, even when the colour is the same)
			var g_bg: Color = StoneLook.color(g) if has else GEM_EMPTY
			var g_edge: Color = UiTheme.INK if has else GEM_EMPTY_EDGE
			var g_shadow: Color = UiTheme.INK
			if one_short and not has:   # the last empty socket: it flashes in that stone's colour (one to go)
				var k := 0.5 + 0.5 * sin(t * 10.0)
				g_edge = GEM_EMPTY_EDGE.lerp(Color.WHITE, k)
				g_bg = GEM_EMPTY.lerp(StoneLook.color(g), 0.35 * k)
			var safe_blink: bool = has and f[D.F_STONESAFE] > 0 and (f[D.F_STONESAFE] > 60 or (s.frame / 6) % 2 == 0)
			if safe_blink:
				g_edge = Color.WHITE   # the stone just picked up can't be knocked loose yet (Sim.STONE_SAFE)
			var gnode: Control = ui["gem_nodes"][g]
			var gp: TextureRect = gnode.get_meta("pic")
			var show_pic: bool = has and gp.texture != null
			gp.visible = show_pic
			(gnode.get_meta("shine") as Control).visible = not show_pic
			if show_pic:   # the picture stands in for the lit pebble (the white blink becomes a brighter picture)
				g_bg = Color(0, 0, 0, 0)
				g_edge = Color(0, 0, 0, 0)
				g_shadow = Color(0, 0, 0, 0)
				gp.modulate = Color(1.7, 1.7, 1.7) if safe_blink else Color.WHITE
			_paint(gsb, g_bg, g_edge)
			if gsb.shadow_color != g_shadow: gsb.shadow_color = g_shadow
			if gnode.has_meta("sym"):
				var sym: Control = gnode.get_meta("sym")   # COLOUR ASSIST: lit on a held stone, a ghost of itself on an empty socket
				sym.modulate = Color.WHITE if has else Color(1, 1, 1, 0.35)
		_stone_hint(p, ui, stones_n, dt)
		ui["pow"].max_value = Sim.POW_MAX
		ui["pow"].value = f[D.F_POW]
		ui["pow"].modulate = Color(1, 1, 1, 1) if f[D.F_PC] > 0 else Color(1, 1, 1, 0.25)
		ui["item"].text = item_gauge(s, f)
		ui["item"].modulate = Color.WHITE
		if Sim.respawn_on(s) and f[D.F_STATE] == D.S_KO and s.round_over == 0:   # the KO race: back in N
			ui["item"].text = tr("BACK IN %d") % maxi(ceili((Sim.RESPAWN_DELAY - f[D.F_SFRAME]) / 60.0), 1)
		elif ui["item"].text == "" and str(ui.get("title", "")) != "":
			ui["item"].text = "★ " + Progress.title_text(str(ui["title"])).to_upper()
			ui["item"].modulate = Color(1, 1, 1, 0.7)
		var kob: PanelContainer = ui["ko_badge"]
		kob.visible = Sim.respawn_on(s) and f[D.F_ACTIVE] == 1
		if kob.visible and Sim.party_on(s):   # a party mode: this seat's points (the bomb's carrier: its tab flashes)
			var pp := Sim.party_points(s, p)
			(kob.get_child(0) as Label).text = (tr("%d PT") if pp == 1 else tr("%d PTS")) % pp
			kob.modulate = Color(1.0, 0.45, 0.3).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 12.0)) if Sim.bomb_holder(s) == p else Color.WHITE
		elif kob.visible:
			kob.modulate = Color.WHITE
			var sc: Array = [s.stat_kos[p], s.falls[p]] if p < 4 else [0, 0]
			(kob.get_child(0) as Label).text = (tr("%d KO") if sc[0] == 1 else tr("%d KOs")) % sc[0] + ("  ·  %d ✗" % sc[1] if sc[1] > 0 else "")
	help.modulate.a = 1.0 if t < 8.0 else 0.55   # the pause chip: bright while a match starts, then faint
	if Engine.get_process_frames() % 30 == 0 and LocalInput.seat_family(0) != help_fam: refresh_help()
	_update_clock(s, t)
	_phase_text(s, t)
	_update_stone_call(s, dt)
	_results(s, wins)
	boss_box.visible = Boss.active(s)
	if boss_box.visible:
		boss_bar.max_value = Boss.max_hp(s)
		boss_name.text = "THE SUN IDOL" if Boss.is_idol(s) else "BRASS COLOSSUS"
		boss_bar.value = lerpf(boss_bar.value, s.boss[Boss.B_HP], 0.2)
		# the boss bar has the top centre: the mode note and the phase line drop below it (no name over the note)
		if note.anchor_top != 0.105: note.anchor_top = 0.105
		if phase_label.anchor_top != 0.15: phase_label.anchor_top = 0.15
	if s.round_over > 0:
		banner.text = "K.O.!" if _ko_moment(s) else _winner_text(s)   # (a knockout: K.O.! first, then who won)
		banner.modulate = FighterView.player_color(s.winner) if s.winner >= 0 else Color.WHITE
	elif Sim.counting_down(s):
		# 3, 2, 1: each number pops in big and settles
		var left: int = s.countdown - s.start_t
		banner.text = str((left - 1) / Sim.COUNT_STEP + 1)
		banner.modulate = Color(1, 0.9, 0.6)
		var k := float(Sim.COUNT_STEP - 1 - (left - 1) % Sim.COUNT_STEP) / Sim.COUNT_STEP
		banner.pivot_offset = banner.size * 0.5
		_banner_size(170)
		banner.scale = Vector2.ONE * lerpf(1.6, 1.0, minf(k * 4.0, 1.0))
	elif s.countdown > 0 and s.training == 0 and s.fight_timer < 50:
		banner.text = "GO!"
		banner.modulate = UiTheme.GOLD_HI
		banner.pivot_offset = banner.size * 0.5
		_banner_size(150)
		banner.scale = Vector2.ONE * lerpf(1.7, 1.0, minf(s.fight_timer / 10.0, 1.0))
	elif s.countdown == 0 and s.fight_timer < 90:
		banner.text = round_call(s, wins) if s.fight_timer < 50 else "FIGHT!"
		banner.modulate = Color(1, 0.9, 0.6)
	else:
		banner.text = ""
	if banner.text == "" or s.round_over > 0 or not (Sim.counting_down(s) or s.fight_timer < 50):
		banner.scale = Vector2.ONE
		_banner_size(96)
	_start_text(s)
	for p in s.fighters.size():   # someone starts their transformation: the cut-in (once; a rollback replaying it doesn't repeat it)
		var pin: bool = s.fighters[p][D.F_STATE] == D.S_PCHANGE_IN and s.fighters[p][D.F_SFRAME] < 30
		if pin and not bool(_was_pin.get(p, false)) and t - float(_cut_t.get(p, -100.0)) > 3.0:
			_cut_t[p] = t
			var fid: String = str(FighterDB.defs[s.fighters[p][D.F_CHAR]].get("id", ""))
			if CutIn.start(self, p, fid, seat_name(seat_slots, p, s)) != null: cut_in_until = t + CutIn.SECS
		_was_pin[p] = pin
	for p in s.fighters.size():
		if s.fighters[p][D.F_STATE] == D.S_PCHANGE_IN and s.fighters[p][D.F_SFRAME] < 40:
			banner.text = "%s %s!" % [seat_name(seat_slots, p, s), tr(UiTheme.TERM_MODE).to_upper()]   # who: "P2 CLOBBER MODE!"
			banner.modulate = FighterView.player_color(p).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * (20.0 if not GameConfig.calm_flash else 4.0)) * GameConfig.flash_k())

## A StyleBoxFlat tells every control drawn with it to redraw each time a colour is SET, changed or not (0.6 ms a
## frame for the four cards, measured: tests/cpu_profile.gd). So the HUD only sets a colour that is different.
static func _paint(sb: StyleBoxFlat, bg: Color, edge: Color) -> void:
	if sb.bg_color != bg: sb.bg_color = bg
	if sb.border_color != edge: sb.border_color = edge

## Before FIGHT! in a Versus match's later rounds: "ROUND 2" ... or "FINAL ROUND" when two or more sides are a win from
## the match; "READY..." otherwise (the first round has its countdown; other modes and languages keep READY...).
## main.gd's announcer says the same call (round_2, round_3, final_round voice lines).
func round_call(s: SimState, wins: Array) -> String:
	if win_target <= 0 or s.round_no <= 0 or GameConfig.locale_now() != "en": return "READY..."
	var sides := {}
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 1 and p < wins.size() and int(wins[p]) >= win_target - 1:
			sides[s.fighters[p][D.F_TEAM] if teams_shown(s) else p] = true
	return "FINAL ROUND" if sides.size() >= 2 else "ROUND %d" % (s.round_no + 1)

## The first second after a round ends on a knockout (not on time, not a boss / Gauntlet / KO-race result).
func _ko_moment(s: SimState) -> bool:
	if s.round_over >= KO_FRAMES or s.winner < 0 or Boss.active(s) or Mobs.active(s) or Sim.respawn_on(s): return false
	return not (s.time_limit > 0 and s.fight_timer >= s.time_limit + Sim.SUDDEN_TICKS)

const KO_FRAMES := 66
const CALLOUT_DIR := "res://assets/ui/callouts/"
var callout: TextureRect     # the picture standing in for the banner's words
var callout_name: Label      # who, over it ("P1" WINS!, "P2" CLOBBER MODE!)
var callout_sub: Label       # a line under it ("3 KOs", a team's members)
var _co_key := ""
var _co_t := 0.0
var _sd_t := -1.0            # seconds into Sudden Death (its callout shows for the first two)
var _txt_last := ""          # the banner's words last frame (a change pops them in)
var _txt_t := 0.0
var _was_pin := {}           # seat -> was transforming last refresh (the cut-in starts on the change)
var _cut_t := {}             # seat -> when its last cut-in started (HUD time)
var cut_in_until := -1.0     # a cut-in is playing until then: it carries the CLOBBER MODE! logo, so the banner doesn't

## Which picture (assets/ui/callouts/<name>.png) stands in for the banner's words: [picture, name line, line under],
## or [] to keep the words (other wording, or not playing in English: the pictures are English).
static func callout_for(txt: String) -> Array:
	if txt == "" or GameConfig.locale_now() != "en": return []
	match txt:
		"1", "2", "3": return ["n" + txt, "", ""]
		"GO!": return ["go", "", ""]
		"READY...": return ["ready", "", ""]
		"FIGHT!": return ["fight", "", ""]
		"K.O.!": return ["ko", "", ""]
		"TIME UP!": return ["timeup", "", ""]
		"DRAW", "TIME UP!  DRAW": return ["draw", "", ""]
		"GAME OVER": return ["gameover", "", ""]
		"MATCH POINT!": return ["matchpoint", "", ""]
		"SUDDEN DEATH!": return ["sudden", "", ""]
		"FINAL ROUND": return ["final", "", ""]
	if txt.begins_with("ROUND ") and txt.substr(6).is_valid_int(): return ["round" + txt.substr(6), "", ""]
	var mode := " " + UiTheme.TERM_MODE.to_upper() + "!"
	if txt.ends_with(mode): return ["clobber", txt.trim_suffix(mode), ""]
	var i := txt.find(" WINS!")
	if i > 0:
		var who := txt.substr(0, i)
		var rest := txt.substr(i + 6).strip_edges()
		if who.begins_with("TEAM ") and rest.begins_with("("):   # "TEAM A WINS!  (P1 & CPU 3)"
			return ["wins", who, rest.trim_prefix("(").trim_suffix(")")]
		return ["wins", who, rest]
	if txt.begins_with("NEW CHALLENGER!"): return ["challenger", txt.substr(15).strip_edges(), ""]
	return []

## Every frame (after main.gd has had its say on the banner): show the picture for the banner's words, popping in
## when it changes; the words themselves go see-through. No picture installed: the words as before.
func _process(delta: float) -> void:
	if banner == null or not is_instance_valid(banner) or callout == null: return
	var txt := banner.text
	if phase_label != null and phase_label.text.begins_with("SUDDEN DEATH!"):
		_sd_t = delta if _sd_t < 0.0 else _sd_t + delta
		if txt == "" and _sd_t < 2.2: txt = "SUDDEN DEATH!"
	else:
		_sd_t = -1.0
	var want: Array = callout_for(txt) if banner.visible else []
	if _last_t < cut_in_until and txt.ends_with(" " + UiTheme.TERM_MODE.to_upper() + "!"):   # (the cut-in says it)
		banner.self_modulate.a = 0.0
		callout.visible = false
		callout_name.visible = false
		callout_sub.visible = false
		_co_key = ""
		return
	var tex: Texture2D = PauseScreen.tex(CALLOUT_DIR + str(want[0]) + ".png") if not want.is_empty() else null
	var key := "" if tex == null else "%s|%s|%s" % want
	if key != _co_key:
		if key != "" and (_co_key == "" or key.get_slice("|", 0) != _co_key.get_slice("|", 0)): _co_t = 0.0
		_co_key = key
	var on := key != ""
	banner.self_modulate.a = 0.0 if on else 1.0
	callout.visible = on
	callout_name.visible = on and str(want[1]) != ""
	callout_sub.visible = on and str(want[2]) != ""
	if not on:   # words without a picture (ROUND 2, STAGE 3, BOSS!...): they pop in the same way
		if banner.text != _txt_last:
			_txt_last = banner.text
			_txt_t = 0.0
		_txt_t += delta
		if banner.text != "" and banner.visible and GameConfig.locale_now() == "en":
			var kt := clampf(_txt_t / 0.24, 0.0, 1.0)
			var bk := 1.0 + 2.70158 * pow(kt - 1.0, 3) + 1.70158 * pow(kt - 1.0, 2)
			banner.pivot_offset = banner.size * 0.5
			banner.scale = Vector2.ONE * lerpf(1.7, 1.0, bk)
		return
	_txt_last = ""
	_co_t += delta
	var pic: String = want[0]
	callout.texture = tex
	var vw: Vector2 = get_viewport().get_visible_rect().size
	var box := Vector2(980, 270)
	if pic.begins_with("n"): box = Vector2(420, 360)
	elif pic in ["clobber", "sudden", "challenger", "matchpoint", "gameover", "final"]: box = Vector2(860, 330)
	elif pic == "go" or pic == "ko": box = Vector2(900, 330)
	if results != null and results.visible: box *= 0.75   # (the results table is up under it)
	var cy: float = banner.anchor_top * vw.y + 70.0
	if pic.begins_with("n"): cy -= 40.0   # (clear of the "Hit ATTACK right on GO!" line under it)
	var ts: Vector2 = tex.get_size()
	var drawn_h: float = minf(box.y, box.x * ts.y / maxf(ts.x, 1.0))   # (the picture keeps its shape inside the box)
	if callout_name.visible: cy += 34.0
	callout.size = box
	callout.position = Vector2(vw.x * 0.5 - box.x * 0.5, cy - box.y * 0.5)
	callout.pivot_offset = box * 0.5
	var k := clampf(_co_t / 0.24, 0.0, 1.0)
	var back := 1.0 + 2.70158 * pow(k - 1.0, 3) + 1.70158 * pow(k - 1.0, 2)   # (ease out, a little overshoot)
	callout.scale = Vector2.ONE * lerpf(2.0, 1.0, back)
	callout.modulate.a = clampf(_co_t / 0.08, 0.0, 1.0)
	callout.rotation = sin(_co_t * 2.2) * 0.012
	if callout_name.visible:
		callout_name.text = str(want[1])
		callout_name.modulate = Color(banner.modulate, 1.0) if banner.modulate != Color.WHITE else Color.WHITE
		callout_name.size = Vector2(vw.x, 90)
		callout_name.position = Vector2(0, cy - drawn_h * 0.5 - 70.0)
		callout_name.pivot_offset = Vector2(vw.x * 0.5, 45)
		callout_name.scale = callout.scale
	if callout_sub.visible:
		callout_sub.text = str(want[2])
		callout_sub.size = Vector2(vw.x, 50)
		callout_sub.position = Vector2(0, cy + drawn_h * 0.5 - 6.0)
		callout_sub.modulate.a = callout.modulate.a

var _banner_px := 96
func _banner_size(px: int) -> void:
	if px == _banner_px: return
	_banner_px = px
	banner.add_theme_font_size_override("font_size", px)
	banner.add_theme_constant_override("outline_size", px * 18 / 96)
	banner.add_theme_constant_override("shadow_offset_y", maxi(4, px / 12))
	banner.add_theme_constant_override("shadow_outline_size", px * 18 / 96)

## The round clock shows while a timed fight is on (not in boss fights: the boss bar has the top centre; not in Sudden
## Death, which has its own countdown).
func _clock_on(s: SimState) -> bool:
	return s.time_limit > 0 and s.training == 0 and s.round_over == 0 and not Boss.active(s) and not Sim.is_sudden_death(s)

## The round clock (m:ss), small and quiet; gold under 30 s, red and pulsing under 10 s. The top-centre note and the
## phase line move down a little under it.
var _clock_col := Color(0, 0, 0, 0)
var _note_measured := "\n"
var _note_w := 0.0
func _update_clock(s: SimState, t: float) -> void:
	var on := _clock_on(s)
	clock.visible = on
	# (a long note, Training's, would run under the pause chip in the corner: it drops a line too)
	if note.text != _note_measured:   # (measuring text shapes it: once per wording, not every frame)
		_note_measured = note.text
		_note_w = UiTheme.font().get_string_size(note.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var wide: bool = not on and _note_w * 0.5 > note.size.x * 0.5 - (help.position.x + help.size.x + 16.0)
	var note_top := 0.058 if on or wide else 0.02
	var phase_top := 0.105 if on or wide else 0.08
	if note.anchor_top != note_top: note.anchor_top = note_top
	if phase_label.anchor_top != phase_top: phase_label.anchor_top = phase_top
	if not on: return
	var left: int = maxi(0, ceili((s.time_limit - s.fight_timer) / 60.0))
	clock_label.text = "%d:%02d" % [left / 60, left % 60]
	var col := UiTheme.CREAM
	var sc := 1.0
	if left <= 10:
		col = Color(1, 0.4, 0.3)
		sc = 1.0 + 0.12 * maxf(0.0, sin(t * 6.3))
	elif left <= 30: col = UiTheme.GOLD_HI
	if col != _clock_col:   # (a theme override re-lays the label out: only when the colour changes)
		_clock_col = col
		clock_label.add_theme_color_override("font_color", col)
	clock.pivot_offset = Vector2(clock.size.x * 0.5, 0.0)
	clock.scale = Vector2.ONE * sc * GameConfig.hud_k()

func _stone_call(s: SimState, p: int, ui: Dictionary) -> void:
	stone_call.text = tr("%s HAS 2 STONES!") % seat_name(seat_slots, p, s)
	stone_call.add_theme_color_override("font_color", (ui["pc"] as Color).lerp(Color.WHITE, 0.3))
	stone_call_t = 0.0
	stone_call.visible = true

func _update_stone_call(s: SimState, dt: float) -> void:
	if stone_call_t < 0.0: return
	stone_call_t += dt
	if stone_call_t >= STONE_CALL_SECS or s.round_over > 0:
		stone_call_t = -1.0
		stone_call.visible = false
		return
	var ct := stone_call_t
	stone_call.modulate.a = clampf(ct / 0.12, 0.0, 1.0) * clampf((STONE_CALL_SECS - ct) / 0.4, 0.0, 1.0)
	stone_call.pivot_offset = stone_call.size * 0.5
	stone_call.scale = Vector2.ONE * lerpf(1.35, 1.0, clampf(ct / 0.18, 0.0, 1.0))   # (pops in)

## The first time a person picks up a stone this session, a tag over their card says what the three sockets are for.
func _stone_hint(p: int, ui: Dictionary, n: int, dt: float) -> void:
	var hint: PanelContainer = ui["hint"]
	if n > int(ui["stones"]) and bool(ui["human"]) and p < stone_hint_seen.size() and not stone_hint_seen[p]:
		stone_hint_seen[p] = true
		ui["hint_t"] = 0.0
		hint.visible = true
		hint.modulate.a = 0.0
	ui["stones"] = n
	var ht: float = ui["hint_t"]
	if ht < 0.0: return
	ht += dt
	ui["hint_t"] = ht
	(hint.get_child(0) as Label).text = tr("STONES %d / %d  ·  ALL %d = %s!") % [n, D.STONE_COUNT, D.STONE_COUNT, tr(UiTheme.TERM_MODE).to_upper()]
	hint.modulate.a = clampf(ht / 0.25, 0.0, 1.0) * clampf((STONE_HINT_SECS - ht) / 0.5, 0.0, 1.0)
	hint.position.y = -40.0 - 6.0 * absf(sin(ht * 5.0)) * clampf(1.5 - ht, 0.0, 1.0)   # (a little bounce as it appears)
	if ht >= STONE_HINT_SECS:
		ui["hint_t"] = -1.0
		hint.visible = false

## Under the countdown: how to get a perfect start (first round), then who got one (or jumped the gun).
func _start_text(s: SimState) -> void:
	start_label.text = ""
	if s.countdown <= 0 or s.training != 0 or s.round_over > 0: return
	if Sim.counting_down(s):
		if s.round_no == 0 and s.start_t > 20:
			start_label.text = tr("Hit %s right on GO!") % LocalInput.button_label(0, LocalInput.ACT_ATTACK).to_upper()
			start_label.modulate = Color.WHITE
		return
	if s.fight_timer > 100: return
	var lines: PackedStringArray = []
	var who := -1
	for p in s.fighters.size():
		var f: PackedInt32Array = s.fighters[p]
		if f[D.F_ACTIVE] == 0: continue
		if f[D.F_START] == Sim.START_PERFECT: lines.append(tr("%s PERFECT START!") % seat_name(seat_slots, p, s))
		elif f[D.F_START] == Sim.START_FALSE or f[D.F_START] == Sim.START_STUMBLED: lines.append(tr("%s FALSE START") % seat_name(seat_slots, p, s))
		else: continue
		who = p
	start_label.text = "\n".join(lines)
	var col: Color = FighterView.player_color(who).lerp(Color.WHITE, 0.35) if lines.size() == 1 else Color.WHITE
	col.a = clampf((100 - s.fight_timer) / 30.0, 0.0, 1.0)
	start_label.modulate = col

const ITEM_LABEL := {Sim.IK_CRATE: "CRATE", Sim.IK_BOMB: "BOMB", Sim.IK_SWORD: "SWORD", Sim.IK_PISTOL: "PISTOL",
	Sim.IK_BARREL: "BARREL", Sim.IK_BIGCRATE: "BIG CRATE", Sim.IK_CHEST: "CHEST", Sim.IK_HAMMER: "HAMMER",
	Sim.IK_LAUNCHER: "ROCKETS", Sim.IK_SHOTGUN: "SHOTGUN", Sim.IK_SPEAR: "SPEAR", Sim.IK_UMBRELLA: "UMBRELLA",
	Sim.IK_SHIELD: "SHIELD", Sim.IK_FROSTBLADE: "FROST BLADE", Sim.IK_FIREBOTTLE: "FIRE BOTTLE", Sim.IK_CANNON: "CANNON",
	Sim.IK_MINE: "MINE", Sim.IK_BOOMERANG: "BOOMERANG", Sim.IK_TANK: "TANK", Sim.IK_SHACKLES: "SHACKLES",
	Sim.IK_GUSTFAN: "GUST FAN", Sim.IK_GRAPPLE: "GRAPPLE", Sim.IK_PIE: "CREAM PIE", Sim.IK_DRUM: "THUNDER DRUM",
	Sim.IK_ROCKETHAMMER: "ROCKET HAMMER", Sim.IK_CYCLONEBOMB: "CYCLONE BOMB", Sim.IK_STORMBLADE: "STORM BLADE"}
const USES_KINDS := {Sim.IK_PISTOL: 6, Sim.IK_HAMMER: Sim.HAMMER_USES, Sim.IK_SWORD: Sim.SWORD_USES, Sim.IK_FROSTBLADE: Sim.FROST_USES,
	Sim.IK_SPEAR: Sim.SPEAR_USES, Sim.IK_UMBRELLA: Sim.UMBRELLA_USES, Sim.IK_SHOTGUN: Sim.SHOTGUN_USES, Sim.IK_SHIELD: Sim.SHIELD_USES,
	Sim.IK_LAUNCHER: Sim.LAUNCHER_USES, Sim.IK_BOOMERANG: Sim.BOOM_USES, Sim.IK_GUSTFAN: Sim.FAN_USES, Sim.IK_GRAPPLE: Sim.HOOK_USES,
	Sim.IK_DRUM: Sim.DRUM_USES, Sim.IK_ROCKETHAMMER: Sim.RHAMMER_USES, Sim.IK_STORMBLADE: Sim.STORM_USES}

## The item gauge line for a fighter: the held item and how much is left (uses as a bar, a bomb's fuse in seconds).
static func item_gauge(s: SimState, f: PackedInt32Array) -> String:
	var i := f[D.F_ITEM]
	if i < 0 or f[D.F_ACTIVE] == 0: return ""
	var it: PackedInt32Array = s.items[i]
	var k: int = it[D.I_KIND]
	var name: String = TranslationServer.translate(ITEM_LABEL.get(k, "ITEM"))
	if USES_KINDS.has(k):
		var mx: int = USES_KINDS[k]
		var n: int = clampi(it[D.I_USES], 0, mx)
		var cells := 10
		var full: int = ceili(n * cells / float(mx)) if n > 0 else 0
		return "%s  %s  %d" % [name, "▮".repeat(full) + "▯".repeat(cells - full), maxi(it[D.I_USES], 0)]   # (the count unclamped: an Adventure tuned item has twice the uses)
	if k == Sim.IK_TANK:   # armour left
		var full2: int = clampi(it[D.I_HP], 0, Sim.TANK_HP)
		return "%s  %s" % [name, "▮".repeat(full2) + "▯".repeat(Sim.TANK_HP - full2)]
	if (k == Sim.IK_BOMB or k == Sim.IK_CYCLONEBOMB) and it[D.I_TIMER] > 0:
		return "%s  %.1f s" % [name, it[D.I_TIMER] / 60.0]
	return name

func _phase_text(s: SimState, t: float) -> void:
	var txt := ""
	var col := Color(1, 0.9, 0.6)
	match s.stage_phase:
		Stage.PH_DOCK:
			var wst := Stage.winch_state(s)
			var wown := Sim.obj_field(s, Stage.DOCK_WINCH, D.O_OWNER)
			if wst == 1:
				txt = tr("P%d SWUNG THE CARGO NET!  OUT OF ITS PATH!") % (wown + 1) if wown >= 0 else "THE CARGO NET!  OUT OF ITS PATH!"
				col = Color(1, 0.6, 0.2).lerp(Color(1, 0.95, 0.7), 0.5 + 0.5 * sin(t * 16.0))
			elif wst == 2:
				txt = "JUMP IT!"
				col = Color(1, 0.75, 0.35)
		Stage.PH_WARN:
			txt = "THE DOCK IS BREAKING LOOSE!"
			col = Color(1, 0.35, 0.2).lerp(Color(1, 0.9, 0.5), 0.5 + 0.5 * sin(t * 14.0))
		Stage.PH_FALL:
			txt = tr("FREEFALL!  STEER WITH THE STICK, JUMP TO FLAP   ALT %d m") % Stage.altitude(s) if s.stage_timer < 180 else tr("ALT %d m") % Stage.altitude(s)
			col = Color(0.75, 0.9, 1.0)
		Stage.PH_DECK:
			if s.stage_timer < 150: txt = "AIRSHIP DECK!"
		Stage.PH_FOUNDRY:
			var fl := Stage.flood_state(s)
			var ft := s.stage_timer % Stage.FLOOD_CYCLE
			if s.stage_timer < 150: txt = "GEARWORKS FOUNDRY"
			elif fl == 1:
				txt = "THE FURNACE IS OVERFLOWING!  GET UP HIGH!"
				col = Color(1, 0.4, 0.1).lerp(Color(1, 0.9, 0.5), 0.5 + 0.5 * sin(t * 14.0))
			elif fl == 2:
				txt = tr("MOLTEN FLOOR!   %d") % ceili((Stage.FLOOD_END - ft) / 60.0)
				col = Color(1, 0.55, 0.15)
			else:
				var lst := Stage.ladle_state(s)
				var lown := Sim.obj_field(s, Stage.FOUNDRY_LADLE, D.O_OWNER)
				if lst == 1:
					txt = tr("P%d TIPPED THE LADLE!  OFF THE MARKED STRIP!") % (lown + 1) if lown >= 0 else "THE LADLE IS TIPPING!  OFF THE MARKED STRIP!"
					col = Color(1, 0.45, 0.1).lerp(Color(1, 0.92, 0.55), 0.5 + 0.5 * sin(t * 16.0))
				elif lst == 2:
					txt = "MOLTEN POUR!"
					col = Color(1, 0.6, 0.2)
		Stage.PH_CLOCK, Stage.PH_MIDNIGHT:
			var hs := Stage.hand_state(s)
			var bst := Stage.bell_state(s)
			var bown := Sim.obj_field(s, Stage.CLOCK_BELL, D.O_OWNER)
			if bst == 1:
				txt = tr("P%d RANG THE BELL!  JUMP THE SHOCKWAVE!") % (bown + 1) if bown >= 0 else "THE BELL!  JUMP THE SHOCKWAVE!"
				col = Color(1, 0.8, 0.3).lerp(Color(1, 1, 0.8), 0.5 + 0.5 * sin(t * 16.0))
			elif bst == 2:
				txt = "BONG!"
				col = Color(1, 0.88, 0.5)
			elif s.stage_phase == Stage.PH_MIDNIGHT and s.stage_timer < 210:
				txt = "MIDNIGHT!  UP ON THE HOUR STONES!"
				col = Color(0.7, 0.8, 1.0).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 10.0))
			elif s.stage_phase == Stage.PH_CLOCK and Stage.shift_warning(s) > 0:
				txt = tr("THE CLOCK STRIKES TWELVE!   %d") % Stage.shift_warning(s)
				col = Color(0.75, 0.82, 1.0).lerp(Color(1, 1, 0.85), 0.5 + 0.5 * sin(t * 14.0))
			elif s.stage_phase == Stage.PH_CLOCK and s.stage_timer < 150: txt = "CLOCKTOWER SQUARE"
			elif hs == 1:
				txt = "THE CLOCK STRIKES!  GET OFF THE GROUND!"
				col = Color(1, 0.75, 0.3).lerp(Color(1, 1, 0.8), 0.5 + 0.5 * sin(t * 14.0))
			elif hs == 2:
				txt = "JUMP THE HAND!"
				col = Color(1, 0.85, 0.45)
		Stage.PH_SHIP:
			var wv := Stage.wave_state(s)
			var hs := Stage.heel_state(s)
			var hown := Sim.obj_field(s, Stage.SHIP_HELM, D.O_OWNER)
			if s.stage_timer < 150: txt = "STORMBREAK GALLEON"
			elif wv == 2: txt = "HOLD ON!"
			elif hs == 2:
				txt = "SHE'S HEELING OVER!  HOLD ON!"
				col = Color(0.75, 0.92, 1.0)
			elif wv == 1:
				txt = "BIG WAVE!  GET UP ON THE FORE OR AFT DECK!"
				col = Color(0.6, 0.9, 1.0).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 14.0))
			elif hs == 1:
				txt = tr("P%d SPUN THE WHEEL!  OFF THE ROOF, THE BOOM IS COMING!") % (hown + 1) if hown >= 0 else "HARD OVER!  OFF THE ROOF, THE BOOM IS COMING!"
				col = Color(1, 0.5, 0.25).lerp(Color(1, 0.95, 0.65), 0.5 + 0.5 * sin(t * 16.0))
		Stage.PH_SINK:
			txt = "SHE'S BREAKING UP ON THE REEF!"
			col = Color(1, 0.5, 0.3).lerp(Color(1, 0.9, 0.6), 0.5 + 0.5 * sin(t * 14.0))
		Stage.PH_ISLAND:
			var dg := Stage.dig_ago(s)
			var down := Sim.obj_field(s, Stage.ISLAND_DIG, D.O_OWNER)
			if s.stage_timer < 150: txt = "CASTAWAY ISLAND!"
			elif s.stage_timer < 330 and Stage.dig_ready(s): txt = "X MARKS THE SPOT!  HIT IT TO DIG!"
			elif dg >= 0 and dg < 120:
				txt = tr("P%d DUG UP SOME TREASURE!") % (down + 1) if down >= 0 else "TREASURE!"
				col = Color(1, 0.85, 0.35)
		Stage.PH_FROST, Stage.PH_BLIZZARD:
			var ic := Stage.icicle_state(s)
			var gs := Stage.gust_state(s)
			if s.stage_phase == Stage.PH_BLIZZARD and s.stage_timer < 120:
				txt = "BLIZZARD!"
				col = Color(0.8, 0.92, 1.0).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 12.0))
			elif gs == 1:
				txt = "A GUST IS COMING!  GET UP OFF THE ICE!"
				col = Color(0.75, 0.9, 1.0).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 14.0))
			elif gs == 2:
				txt = "HOLD ON!"
				col = Color(0.8, 0.92, 1.0)
			elif s.stage_phase == Stage.PH_FROST and Stage.shift_warning(s) > 0:
				txt = tr("A BLIZZARD IS COMING!   %d") % Stage.shift_warning(s)
				col = Color(0.75, 0.9, 1.0).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 14.0))
			elif s.stage_phase == Stage.PH_FROST and s.stage_timer < 150: txt = "FROSTPEAK OBSERVATORY"
			elif ic == 1:
				txt = "ICICLES!  STEP OUT OF THE RINGS!"
				col = Color(0.7, 0.9, 1.0).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 14.0))
			else:
				var cst := Stage.cannon_state(s)
				var cown := Sim.obj_field(s, Stage.FROST_CANNON, D.O_OWNER)
				if cst == 1:
					txt = tr("P%d MANS THE SNOW CANNON!  OUT OF ITS AIM!") % (cown + 1) if cown >= 0 else "THE SNOW CANNON IS AIMING!  OUT OF ITS AIM!"
					col = Color(0.55, 0.85, 1.0).lerp(Color(1, 1, 1), 0.5 + 0.5 * sin(t * 16.0))
				elif cst == 2:
					txt = "SNOWBALLS!"
					col = Color(0.8, 0.93, 1.0)
		Stage.PH_RAIL:
			var lb := Stage.lowbridge_state(s)
			var lv_ago := Stage.lever_ago(s)
			if s.stage_timer < 150: txt = "RAIL RUNNER"
			elif lb == 1:
				txt = tr("LOW BRIDGE!  GET DOWN OFF THE ROOFS!   %d") % ceili((Stage.LOWB_SWEEP_AT - s.stage_timer % Stage.LOWB_EVERY) / 60.0)
				col = Color(1, 0.35, 0.2).lerp(Color(1, 0.95, 0.6), 0.5 + 0.5 * sin(t * 16.0))
			elif lb == 2:
				txt = "DUCK!"
				col = Color(1, 0.5, 0.3)
			elif Stage.on_viaduct(s) and lv_ago < 120:
				txt = "SWITCHED TO THE VIADUCT!  NO BRIDGES, BUT HOLD ON!"
				col = Color(0.6, 1.0, 0.65).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 12.0))
			elif not Stage.on_viaduct(s) and lv_ago < 120:
				txt = "BACK ON THE MAIN LINE!"
				col = Color(1, 0.85, 0.45)
			elif Stage.rattle_state(s) >= 1:
				txt = "HOLD ON!"
				col = Color(0.85, 0.95, 1.0)
		Stage.PH_MANOR:
			var chs := Stage.chand_state(s)
			var tst := Stage.trap_state(s)
			if s.stage_timer < 150: txt = "HOLLOWMOOR MANOR"
			elif chs == 1 or chs == 2:
				txt = tr("THE CHANDELIER!  GET OUT FROM UNDER IT!   %d") % maxi(ceili(Stage.chand_left(s) / 60.0), 1)
				col = Color(1, 0.55, 0.2).lerp(Color(1, 0.95, 0.65), 0.5 + 0.5 * sin(t * 16.0))
			elif chs == 3 and s.stage_timer % Stage.CHAND_EVERY < Stage.CHAND_LAND_AT + 60:
				txt = "CRASH!"
				col = Color(1, 0.8, 0.45)
			elif tst == 2:
				txt = "TRAPDOORS!  STEP OFF!"
				col = Color(1, 0.45, 0.2).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 18.0))
			elif tst == 1 and Stage.trap_left(s) > 300:
				txt = "DOWN TO THE CELLAR!"
				col = Color(0.65, 1.0, 0.6)
			elif Stage.book_state(s) == 1:
				txt = "THE BOOKCASES ARE TURNING!"
				col = Color(0.8, 0.6, 1.0).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 12.0))
		Stage.PH_CANOPY:
			var cst := Stage.coco_state(s)
			var snapped := -1
			for i in Stage.CANOPY_BRIDGES:
				if Sim.obj_state(s, i) == 1 and s.frame - Sim.obj_last(s, i) < 75: snapped = i
			if s.stage_timer < 150: txt = "CANOPY VILLAGE"
			elif cst == 1 or cst == 2:
				txt = tr("COCONUTS!  OUT FROM UNDER THE BRANCH!   %d") % maxi(ceili(Stage.coco_left(s) / 60.0), 1)
				col = Color(1, 0.7, 0.25).lerp(Color(1, 0.97, 0.7), 0.5 + 0.5 * sin(t * 16.0))
			elif cst == 3 and s.stage_timer % Stage.COCO_EVERY < Stage.COCO_HIT_AT + 50:
				txt = "BONK!"
				col = Color(1, 0.85, 0.5)
			elif snapped >= 0:
				txt = "SNAP!  THE BRIDGE IS DOWN!"
				col = Color(1, 0.75, 0.4)
		Stage.PH_SCRAP:
			var crs := Stage.crush_state(s)
			var mop := Sim.crane_operator(s, Stage.SCRAP_MAGNET)
			var took := s.frame - Sim.obj_last(s, Stage.SCRAP_BOOTH)
			if s.stage_timer < 150: txt = "SCRAPJAW YARD"
			elif crs == 1 or crs == 2:
				txt = tr("THE CRUSHER!  OUT OF ITS JAWS!   %d") % maxi(ceili(Stage.crush_left(s) / 60.0), 1)
				col = Color(1, 0.55, 0.15).lerp(Color(1, 0.95, 0.55), 0.5 + 0.5 * sin(t * 16.0))
			elif crs == 3 and s.stage_timer % Stage.CRUSH_EVERY < Stage.CRUSH_HIT_AT + 45:
				txt = "CRUNCH!"
				col = Color(1, 0.8, 0.4)
			elif Sim.obj_state(s, Stage.SCRAP_MAGNET) == Stage.CR_CHARGE:
				txt = "MAGNET!  OUT FROM UNDER IT!"
				col = Color(1, 0.35, 0.3).lerp(Color(1, 0.95, 0.6), 0.5 + 0.5 * sin(t * 20.0))
			elif mop >= 0 and took < 120:
				txt = tr("P%d HAS THE MAGNET CRANE!") % (mop + 1)
				col = Color(0.55, 0.8, 1.0).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 12.0))
		Stage.PH_AQUA:
			var ws := Stage.water_state(s)
			var ago := Stage.flood_ago(s)
			var vown := Sim.obj_field(s, Stage.AQUA_VALVE, D.O_OWNER)
			var cst := Stage.clam_state(s, Stage.AQUA_CLAM)
			var cl := Sim.obj_last(s, Stage.AQUA_CLAM)
			var burst := false
			for ti in Stage.AQUA_TANKS:
				if Sim.obj_state(s, ti) == 1 and s.frame - Sim.obj_last(s, ti) < 60: burst = true
			if s.stage_timer < 150: txt = "TIDEWATER AQUARIUM"
			elif cst == Stage.CL_WARN:
				txt = tr("THE CLAM IS CLOSING!  GET OUT!   %d") % maxi(ceili(Stage.clam_left(s, Stage.AQUA_CLAM) / 60.0), 1)
				col = Color(1, 0.45, 0.6).lerp(Color(1, 0.95, 0.7), 0.5 + 0.5 * sin(t * 16.0))
			elif cl >= 0 and s.frame - cl < 50 and Sim.obj_field(s, Stage.AQUA_CLAM, D.O_OWNER) > 0:
				txt = "CHOMP!"
				col = Color(1, 0.6, 0.75)
			elif burst:
				txt = "SPLASH!"
				col = Color(0.55, 0.9, 1.0)
			elif ws == 1:
				txt = tr("P%d OPENED THE FLOOD VALVE!") % (vown + 1) if vown >= 0 else "THE FLOOD VALVE IS OPEN!"
				col = Color(0.5, 0.85, 1.0).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 12.0))
			elif ws == 2 or (ws == 3 and ago < Stage.FLOOD_FULL_AT + 90):
				txt = "FLOOD!  MIND THE CURRENT!"
				col = Color(0.45, 0.8, 1.0).lerp(Color(0.85, 1.0, 1.0), 0.5 + 0.5 * sin(t * 10.0))
		Stage.PH_ARCADE:
			var cs := Stage.claw_state(s)
			if s.stage_timer < 150: txt = "CLAWTRAP ARCADE"
			elif cs == 1:
				txt = "THE CLAW!  GET UP ON A BLOCK OR OUT OF ITS LANE!"
				col = Color(1, 0.85, 0.3).lerp(Color(1, 1, 0.85), 0.5 + 0.5 * sin(t * 14.0))
			elif cs == 2: txt = "JUMP IT!"
			elif s.stage_timer % Stage.CLAW_EVERY < 90 and s.stage_timer > Stage.CLAW_EVERY: txt = "A PRIZE!"
			else:
				# (2026-11-28) somebody just bounced off a pinball bumper
				for i in mini(Sim.obj_count(s), Stage.BUMPERS.size()):
					var bo := Sim.obj_field(s, i, D.O_OWNER)
					if bo >= 0 and Sim.obj_last(s, i) >= 0 and s.frame - Sim.obj_last(s, i) < 40:
						txt = "BOING!"
						col = Color(1, 0.55, 0.85).lerp(Color(1, 0.95, 0.5), 0.5 + 0.5 * sin(t * 18.0))
		Stage.PH_RUINS:
			var bs := Stage.boulder_state(s)
			var rst := Stage.roll_state(s)
			var rown := Sim.obj_field(s, Stage.RUINS_IDOL, D.O_OWNER)
			if s.stage_timer < 150: txt = "SUNSCORCH RUINS"
			elif rst == 1:
				txt = tr("P%d WOKE THE SUN IDOL!  OFF THE STONE LANE!") % (rown + 1) if rown >= 0 else "THE SUN IDOL STIRS!  OFF THE STONE LANE!"
				col = Color(1, 0.75, 0.25).lerp(Color(1, 0.95, 0.65), 0.5 + 0.5 * sin(t * 16.0))
			elif rst == 2:
				txt = "ROLLING STONE!"
				col = Color(1, 0.8, 0.4)
			elif bs == 1:
				txt = tr("BOULDER!  CLEAR THE NORTH AVENUE!") if Stage.boulder_lane(s)[0] > 0 else tr("BOULDER!  CLEAR THE SOUTH AVENUE!")
				col = Color(1, 0.7, 0.3).lerp(Color(1, 0.95, 0.7), 0.5 + 0.5 * sin(t * 14.0))
			elif bs == 2: txt = "JUMP IT!"
			elif Stage.fire_state(s) == 1:
				txt = "THE FACE IS ABOUT TO BREATHE FIRE!  OUT OF THE MIDDLE!"
				col = Color(1, 0.5, 0.2).lerp(Color(1, 0.9, 0.5), 0.5 + 0.5 * sin(t * 16.0))
			elif s.gimmick[0] == 2 and s.gimmick[1] < 120:
				var jack: bool = s.gimmick[2] == 4 and s.gimmick[3] == 4 and s.gimmick[4] == 4
				var pair: bool = s.gimmick[2] == s.gimmick[3] or s.gimmick[3] == s.gimmick[4] or s.gimmick[2] == s.gimmick[4]
				txt = "JACKPOT!  7 7 7" if jack else ("A PAIR!  A PRIZE!" if pair else "NO LUCK...  BOMB!")
				col = Color(1, 0.85, 0.3).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * 20.0)) if jack else Color(1, 0.8, 0.5)
			elif Stage.spike_state(s) == 1:
				txt = "SPIKE TRAPS!"
				col = Color(1, 0.55, 0.3)
		Stage.PH_DEPOT:
			var cst := Stage.cart_state(s)
			var cown := Sim.obj_field(s, Stage.DEPOT_CART, D.O_OWNER)
			if cst == 1:
				txt = tr("P%d SENT THE CART!  OFF THE TRACK!") % (cown + 1) if cown >= 0 else "THE CART IS COMING!  OFF THE TRACK!"
				col = Color(1, 0.6, 0.15).lerp(Color(1, 0.95, 0.65), 0.5 + 0.5 * sin(t * 16.0))
			elif cst == 2:
				txt = "CLEAR THE TRACK!"
				col = Color(1, 0.75, 0.3)
			elif s.stage_timer < 150: txt = "RIVETWORKS DEPOT"
			elif Stage.belts_about_to_turn(s) or (s.hazards == 1 and absi(Stage.belt_speed(s)) < Stage.BELT_SPEED and s.stage_timer > Stage.BELT_RAMP):
				txt = "BELTS REVERSING!"
				col = Color(1, 0.7, 0.2).lerp(Color(1, 0.95, 0.6), 0.5 + 0.5 * sin(t * 14.0))
	if Boss.gaze_state(s) == 1:
		txt = "THE IDOL'S GAZE!  GET OUT OF THE LINE!"
		col = Color(1, 0.6, 0.25).lerp(Color(1, 0.95, 0.7), 0.5 + 0.5 * sin(t * 14.0))
	if Boss.sunfall_state(s) == 1:   # (Arcade Remix: the Idol's third phase)
		txt = "SUNFALL!  OFF THE BURNING CIRCLES!"
		col = Color(1, 0.4, 0.15).lerp(Color(1, 0.95, 0.6), 0.5 + 0.5 * sin(t * 18.0))	# gauntlet: which wave, how many left
	if Mobs.active(s):
		col = Color(1, 0.85, 0.5)
		if Mobs.cleared(s): txt = "GAUNTLET CLEARED!"
		elif s.stage_timer < 120: txt = "THE CLOCKWORK GAUNTLET"
		else: txt = tr("WAVE %d / %d     SOLDIERS LEFT  %d") % [s.mob_wave + 1, Mobs.waves(s).size(), Mobs.remaining(s)]
		# the clock only shows near the end; then Sudden Death counts down
	if txt == "" and Sim.party_on(s):
		var pl := _party_line(s, t)
		txt = str(pl[0])
		if txt != "": col = pl[1]
	if Sim.is_sudden_death(s):
		var sd := ceili((s.time_limit + Sim.SUDDEN_TICKS - s.fight_timer) / 60.0)
		txt = tr("SUDDEN DEATH!   %d") % sd
		col = Color(1, 0.25, 0.15).lerp(Color(1, 0.85, 0.4), 0.5 + 0.5 * sin(t * 16.0))
	elif s.time_limit > 0 and s.fight_timer > s.time_limit - 30 * 60 and txt == "" and not _clock_on(s):   # (the clock pill shows it otherwise)
		var left := ceili((s.time_limit - s.fight_timer) / 60.0)
		txt = tr("TIME  0:%02d") % left
		col = Color(1, 0.9, 0.6) if left > 10 else Color(1, 0.4, 0.3)
	phase_label.text = txt if s.round_over == 0 else ""
	phase_label.modulate = col

## The phase line in a party mode: [text, colour] (what to do at the start, then who's scoring / where the bomb is).
func _party_line(s: SimState, t: float) -> Array:
	var hot := Color(1, 0.45, 0.2).lerp(Color(1, 0.95, 0.6), 0.5 + 0.5 * sin(t * 14.0))
	if s.fight_timer < 240: return [str(Sim.PARTY_NAMES[s.party]) + "!", Color(1, 0.85, 0.4)]
	match s.party:
		Sim.PARTY_KEEPER:   # who's ahead (a tie: nobody)
			var lead := -1
			var best := 0
			for p in mini(s.fighters.size(), 4):
				var pp := Sim.party_points(s, p)
				if s.fighters[p][D.F_ACTIVE] == 0 or pp <= 0: continue
				if pp > best:
					best = pp
					lead = p
				elif pp == best:
					lead = -1
			if best == 0: return ["GRAB THE STONES!", Color(1, 0.9, 0.6)]
			if lead < 0: return [tr("LEVEL AT %d PTS") % best, Color(1, 0.9, 0.6)]
			return [tr("%s LEADS  ·  %d PTS") % [seat_name(seat_slots, lead, s), best], FighterView.player_color(lead).lightened(0.35)]
		Sim.PARTY_HILL:
			if s.pst[Sim.PST_TIMER] <= Sim.HILL_WARN: return [tr("THE RING MOVES IN %d!") % ceili(s.pst[Sim.PST_TIMER] / 60.0), hot]
			var h := Sim.hill_at(s)
			var inside: Array[int] = []
			for p in mini(s.fighters.size(), 4):
				if Sim.in_hill(s.fighters[p], h): inside.append(p)
			if inside.is_empty(): return ["GET TO THE RING!", Color(1, 0.9, 0.6)]
			var side: int = s.fighters[inside[0]][D.F_TEAM]
			for p in inside:
				if s.fighters[p][D.F_TEAM] != side: return ["THE RING IS CONTESTED!", hot]
			return [tr("%s HOLDS THE RING!") % seat_name(seat_slots, inside[0], s), FighterView.player_color(inside[0]).lightened(0.35)]
		Sim.PARTY_BOMB:
			var hp := Sim.bomb_holder(s)
			if hp < 0: return ["THE BOMB IS COMING...", Color(1, 0.9, 0.6)]
			var left := ceili(s.pst[Sim.PST_FUSE] / 60.0)
			return [tr("%s HAS THE BOMB!   %d") % [seat_name(seat_slots, hp, s), left], hot if left <= 5 else FighterView.player_color(hp).lightened(0.35)]
	return ["", Color.WHITE]

## "P3 WINS!" / "BILLY WINS!" (the name a player set) / "CPU 2 WINS!", "TEAM A WINS! (P1 & CPU 3)", "TIME UP" or "DRAW".
func _winner_text(s: SimState) -> String:
	if Boss.is_idol(s): return "THE IDOL CRUMBLES!" if s.winner >= 0 else "DEFEATED..."
	if Boss.active(s): return "THE COLOSSUS FALLS!" if s.winner >= 0 else "DEFEATED..."
	if Mobs.active(s): return "GAUNTLET CLEARED!" if s.winner >= 0 else "OVERRUN..."
	if Sim.respawn_on(s):   # the KO race: time's up, the tallies decided it
		if s.winner < 0: return "TIME UP!  DRAW"
		if Sim.party_on(s) and s.teams == 0: return tr("%s WINS!  %d PTS") % [seat_name(seat_slots, s.winner, s), Sim.party_points(s, s.winner)]
		if s.teams == 0: return (tr("%s WINS!  %d KO") if s.stat_kos[s.winner] == 1 else tr("%s WINS!  %d KOs")) % [seat_name(seat_slots, s.winner, s), s.stat_kos[s.winner]]
	if s.winner < 0:
		return "TIME UP!" if s.time_limit > 0 and s.fight_timer >= s.time_limit + Sim.SUDDEN_TICKS else "DRAW"
	if s.teams == 1:
		var seats := []
		for p in s.fighters.size():
			if s.fighters[p][D.F_ACTIVE] == 1 and s.fighters[p][D.F_TEAM] == s.fighters[s.winner][D.F_TEAM]: seats.append(seat_name(seat_slots, p, s))
		return tr("TEAM %s WINS!  (%s)") % ["A" if s.fighters[s.winner][D.F_TEAM] == 0 else "B", " & ".join(seats)]
	return tr("%s WINS!") % seat_name(seat_slots, s.winner, s)

## The results table: shown from a second after the fight ends until the next one starts.
func _results(s: SimState, wins: Array) -> void:
	var show := s.round_over > 70
	results.visible = show
	if not show:
		results_shown = -1
		winner_art.visible = false
		winner_glow.visible = false
		return
	if results_shown == s.round_no: return
	results_shown = s.round_no
	_fill_results(s, wins, s.stat_dmg, s.stat_kos, s.stat_items, "", _round_pts(s))
	_show_winner_art(s)

## This round's party mode points per seat (whole points; empty outside a party mode).
static func _round_pts(s: SimState) -> PackedInt32Array:
	if not Sim.party_on(s): return PackedInt32Array()
	var out := PackedInt32Array([0, 0, 0, 0])
	for p in 4: out[p] = Sim.party_points(s, p)
	return out

var winner_art: TextureRect
var winner_glow: TextureRect

## The winner's action art slides in on the left as the results come up (not for bosses, the Gauntlet or a draw).
func _show_winner_art(s: SimState) -> void:
	var w := s.winner
	var tex: Texture2D = null
	if w >= 0 and w < s.fighters.size() and not Boss.active(s) and not Mobs.active(s):
		tex = PauseScreen.fighter_splash(str(FighterDB.defs[s.fighters[w][D.F_CHAR]].get("id", "")))
	winner_art.visible = tex != null
	winner_glow.visible = tex != null
	if tex == null: return
	winner_art.texture = tex
	var vh: float = get_viewport().get_visible_rect().size.y
	var to := Vector2(30, vh - 140 - 820)
	winner_art.size = Vector2(560, 820)
	winner_art.position = to + Vector2(-420, 0)
	winner_art.modulate.a = 0.0
	winner_glow.size = Vector2(900, 900)
	winner_glow.position = to + Vector2(280 - 450, 410 - 450)
	winner_glow.modulate = Color(FighterView.player_color(w), 0.0)
	var tw := winner_art.create_tween().set_parallel(true)
	tw.tween_property(winner_art, "position", to, 0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(winner_art, "modulate:a", 1.0, 0.18)
	tw.tween_property(winner_glow, "modulate:a", 0.9, 0.5)

## At a decided match: the table shows the whole match's totals (main.gd adds up the finished rounds), the same
## numbers the awards under it count, and says so.
## pts: a party mode's points for the whole match (empty: none; then the Items column stays).
func show_match_totals(s: SimState, wins: Array, dmg: PackedInt32Array, kos: PackedInt32Array, items: PackedInt32Array, pts := PackedInt32Array()) -> void:
	results_shown = s.round_no
	_fill_results(s, wins, dmg, kos, items, tr("MATCH TOTALS"), pts)

func _fill_results(s: SimState, wins: Array, dmg: PackedInt32Array, kos: PackedInt32Array, items: PackedInt32Array, title: String, pts := PackedInt32Array()) -> void:
	for c in results_grid.get_children():
		results_grid.remove_child(c)
		c.queue_free()
	results_quote.text = ""
	if s.winner >= 0 and not Boss.active(s) and not Mobs.active(s):
		var wd: Dictionary = FighterDB.defs[s.fighters[s.winner][D.F_CHAR]]
		var qs: Array = (wd.get("win_quotes", []) as Array).duplicate()
		if s.winner < seat_slots.size() and str(seat_slots[s.winner].get("kind", "")) == "human" and Progress.offline_play():
			qs.append_array(Progress.mastery_quotes(String(wd["id"])))   # (extra lines a person unlocked with this fighter's mastery)
		if not qs.is_empty():
			results_quote.text = "\u201c%s\u201d  \u2014 %s" % [tr(qs[(s.round_no * 7 + s.frame / 13) % qs.size()]), String(wd["name"])]
	results_quote.visible = results_quote.text != "" and not match_box.visible
	var party := pts.size() >= 4   # (a party mode: its points take the Items column, and order the table)
	var head := [title, "Damage", "KOs", "Points" if party else "Items", "Wins"]
	for h in head: results_grid.add_child(_cell(h, Color(1, 0.85, 0.5), 20))
	# best first: the winner, then by damage dealt
	var order := []
	for p in s.fighters.size():
		if s.fighters[p][D.F_ACTIVE] == 1: order.append(p)
	var won := func(p: int) -> bool: return p == s.winner or Sim._ally(s, p, s.winner)
	order.sort_custom(func(a, b):
		if won.call(a) != won.call(b): return won.call(a)
		if party and pts[a] != pts[b]: return pts[a] > pts[b]
		return dmg[a] > dmg[b])
	for p in order:
		var f: PackedInt32Array = s.fighters[p]
		var col: Color = FighterView.player_color(p).lightened(0.3)
		var name := "%s  %s" % [seat_name(seat_slots, p, s), FighterDB.defs[f[D.F_CHAR]]["name"]]
		if won.call(p): name = "★ " + name
		results_grid.add_child(_cell(name, col, 24))
		results_grid.add_child(_cell(str(dmg[p]), Color.WHITE, 24))
		results_grid.add_child(_cell(str(kos[p]), Color.WHITE, 24))
		results_grid.add_child(_cell(str(pts[p] if party else items[p]), Color(1, 0.85, 0.4) if party else Color.WHITE, 24))
		var w: int = wins[p] + (1 if won.call(p) else 0)   # (the sim books the win when the next fight starts)
		results_grid.add_child(_cell(str(w), Color(1, 0.85, 0.4), 24))

func _cell(text: String, col: Color, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UiTheme.font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", UiTheme.INK)
	l.add_theme_constant_override("outline_size", 6)
	l.modulate = col
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if text.is_valid_int() else HORIZONTAL_ALIGNMENT_LEFT
	return l

## A line of text at the top centre (game mode, stage).
func set_note(text: String) -> void:
	note.text = text

## A player's life bar fill: their colour, a little lighter so it stands out on the dark track.
static func _life_color(pc: Color) -> Color:
	return pc.lerp(Color.WHITE, 0.18)

## The after-match choices under the results table: a heading and a row of buttons (left / right, up / down
## wrap round). Returns the buttons in order; the caller connects them and gives one the focus.
## hud.setup() (every round, replay or new challenger) clears it, so the caller rebuilds it when its buttons are gone.
## lines: extra rows between the heading and the buttons (awards, the session scoreboard, tips), each a String or
## [text, Color] or [text, Color, font px].
func show_match_menu(heading: String, labels: Array, lines: Array = []) -> Array:
	for c in match_box.get_children(): c.queue_free()
	# the panel gets taller: it grows up from just above the player cards (clear of the winner banner), and the
	# winner's quote makes way for the awards
	results_quote.visible = false
	results.anchor_top = 0.885; results.anchor_bottom = 0.885
	results.grow_vertical = Control.GROW_DIRECTION_BEGIN
	banner.anchor_top = 0.07   # the winner banner moves up out of the taller panel's way (setup() puts it back)
	var head := UiTheme.title(heading, 28, UiTheme.GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	match_box.add_child(head)
	for ln in lines:
		var txt: String = str(ln[0]) if ln is Array else str(ln)
		var col: Color = ln[1] if ln is Array and ln.size() > 1 else Color(0.95, 0.92, 0.85)
		var px: int = int(ln[2]) if ln is Array and ln.size() > 2 else 21
		var l := UiTheme.title(txt, px, col)
		l.add_theme_constant_override("shadow_offset_y", 1)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		match_box.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	match_box.add_child(row)
	var out: Array = []
	for l in labels:
		var b := Button.new()
		b.text = str(l)
		b.custom_minimum_size = Vector2(0, 58)
		b.add_theme_font_size_override("font_size", UiTheme.fs(22))
		row.add_child(b)
		out.append(b)
	for i in out.size():
		var b: Button = out[i]
		var prev: Button = out[(i + out.size() - 1) % out.size()]
		var next: Button = out[(i + 1) % out.size()]
		b.focus_neighbor_left = b.get_path_to(prev)
		b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_neighbor_right = b.get_path_to(next)
		b.focus_neighbor_bottom = b.get_path_to(next)
		b.focus_previous = b.get_path_to(prev)
		b.focus_next = b.get_path_to(next)
	UiTheme.juice_tree(row)
	match_box.visible = true
	return out

## Seat p's HUD face: last setup's one when it shows the same fighter in the same costume and colours (it is put back
## to normal: not greyed out), otherwise a new Portrait3D. Taken out of `old` (what's left there gets freed).
func _take_face(old: Dictionary, p: int, cid: int, costume: int) -> Portrait3D:
	var face: Portrait3D = null
	if old.has(p):
		var o: Variant = old[p]
		if is_instance_valid(o) and o is Portrait3D and o.cid == cid and o.costume == costume and o.view != null and bool(o.get_meta("cb", false)) == GameConfig.cb():
			face = o
			old.erase(p)
			face.modulate = Color.WHITE
			faces_reused += 1
	if face == null:
		face = Portrait3D.new("face", p, true)
		face.set_meta("cb", GameConfig.cb())
	face_cache[p] = face
	return face

