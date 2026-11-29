## The MUTATORS overlay (stage select's rules row, menu.gd _open_mutators): Versus party rules. A GHOSTS switch
## (knocked-out fighters float over the arena dropping bombs, free-for-all only) and one box per Sim mutator.
## Writes GameConfig.rules_ghosts / rules_mutators as boxes are ticked; the caller saves on DONE.
class_name MutatorsPanel

## Progression hook: set to func(name: String) -> bool returning true for a mutator not unlocked yet
## (e.g. func(n): return not Progress.is_unlocked("mut_" + n)). Locked boxes are shown greyed out and can't be ticked.
static var is_locked: Callable = Callable()

## Short text for the rules-row button.
static func summary() -> String:
	var n := 0
	for i in Sim.MUTATOR_NAMES.size():
		if GameConfig.rules_mutators & (1 << i): n += 1
	var tr_ := func(x: String) -> String: return TranslationServer.translate(x)
	return tr_.call("MUTATORS") + ": " + (tr_.call("OFF") if n == 0 else str(n)) + (("  ·  " + tr_.call("GHOSTS ON")) if GameConfig.rules_ghosts else "")

## The mutators to play with: the ticked ones that aren't locked (what main.gd / NetSession hand to Sim.set_mutators).
static func active_mask() -> int:
	var m := GameConfig.rules_mutators & Sim.MUT_ALL
	for i in Sim.MUTATOR_NAMES.size():
		if _locked(i): m &= ~(1 << i)
	return m

static func _locked(i: int) -> bool:
	return is_locked.is_valid() and bool(is_locked.call(Sim.MUTATOR_NAMES[i]))

static func _box(text: String, on: bool) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = text
	cb.add_theme_font_override("font", ThemeDB.fallback_font)
	cb.add_theme_font_size_override("font_size", UiTheme.fs(22))
	cb.add_theme_color_override("font_color", UiTheme.INK)
	cb.add_theme_color_override("font_hover_color", UiTheme.ORANGE)
	cb.add_theme_color_override("font_focus_color", UiTheme.ORANGE)
	cb.add_theme_color_override("font_pressed_color", UiTheme.INK)
	cb.add_theme_constant_override("outline_size", 0)
	cb.button_pressed = on
	return cb

## Fill overlay box v; `done` runs on DONE. Returns the control to focus first.
static func build(v: VBoxContainer, done: Callable) -> Control:
	var title := UiTheme.title("MUTATORS", 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var gb := _box("GHOSTS  (knocked out? float over the fight and drop bombs; free-for-all only)", GameConfig.rules_ghosts)
	gb.toggled.connect(func(on: bool): GameConfig.rules_ghosts = on)
	v.add_child(gb)
	v.add_child(HSeparator.new())
	for i in Sim.MUTATOR_NAMES.size():
		var bit := 1 << i
		var locked := _locked(i)
		var cb := _box(TranslationServer.translate("%s  (%s)%s") % [TranslationServer.translate(Sim.MUTATOR_LABELS[i]), TranslationServer.translate(Sim.MUTATOR_TIPS[i]), TranslationServer.translate("  LOCKED") if locked else ""], (GameConfig.rules_mutators & bit) != 0 and not locked)
		cb.disabled = locked
		cb.toggled.connect(func(on: bool):
			GameConfig.rules_mutators = (GameConfig.rules_mutators | bit) if on else (GameConfig.rules_mutators & ~bit))
		v.add_child(cb)
	var note := UiTheme.body("Versus only (not Arcade, Survival or Training). Online, the host's choice counts.", 18, true)
	note.modulate.a = 0.75
	v.add_child(note)
	var ok := Button.new()
	ok.text = "DONE"
	ok.custom_minimum_size = Vector2(0, 64)
	ok.pressed.connect(done)
	v.add_child(ok)
	return gb
