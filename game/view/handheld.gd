## Is this a handheld gaming PC (ROG Ally, Legion Go, Steam Deck, MSI Claw ...)? Godot can't ask Windows for the
## device form, so this goes by what it can see: the machine's model name, the processor's name (the handheld
## chips have their own names), and, failing those, built-in graphics driving one small screen.
## Used for first-run defaults only (GameConfig.first_run_defaults): a frame cap that suits a battery, larger small
## text, fullscreen. Everything it sets is an ordinary option the player can change, and nothing is forced later.
## --handheld=1 / --handheld=0 (or HANDHELD=1 / 0 in the environment) overrides the guess for one run: tests,
## screenshots, and a player whose device isn't recognised.
class_name Handheld

const MODELS := ["rog ally", "rog xbox ally", "legion go", "claw", "steam deck", "jupiter", "galileo", "ayaneo",
	"aya neo", "gpd win", "onexplayer", "onexfly", "zotac zone", "ayn loki", "antec core hs"]
const CHIPS := ["ryzen z1", "ryzen z2", "ryzen ai z2", "z1 extreme", "z2 extreme", "custom apu 0405", "custom apu 0932"]
const SMALL_SCREEN_INCHES := 9.5   # the largest handhelds are 8.8 inches; the smallest laptops 10 and up

static var _known := -1   # -1 not asked yet, 0 no, 1 yes
static var why := ""      # what gave it away (the log line at start-up)

static func is_handheld() -> bool:
	if _known < 0:
		_known = 1 if _guess() else 0
	return _known == 1

static func _override() -> int:
	var env := OS.get_environment("HANDHELD")
	if env == "1" or env == "0": return int(env)
	for a in OS.get_cmdline_user_args():
		if a == "--handheld=1" or a == "--handheld": return 1
		if a == "--handheld=0": return 0
	return -1

static func _guess() -> bool:
	var o := _override()
	if o >= 0:
		why = "set by hand"
		return o == 1
	if DisplayServer.get_name() == "headless": return false
	return guess(OS.get_model_name(), OS.get_processor_name(), RenderingServer.get_video_adapter_type(),
		screen_inches(), DisplayServer.get_screen_count())

## The rule itself, on plain values (tests/handheld_test.gd runs it on made-up machines).
static func guess(model: String, chip: String, adapter_type: int, inches: float, screens: int) -> bool:
	var m := model.to_lower()
	for w in MODELS:
		if m.contains(w):
			why = "model \"%s\"" % model
			return true
	var c := chip.to_lower()
	for w in CHIPS:
		if c.contains(w):
			why = "processor \"%s\"" % chip
			return true
	# an unknown handheld: built-in graphics and one small built-in screen (not a tablet docked to a monitor)
	if adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU and screens == 1 and inches >= 5.0 and inches <= SMALL_SCREEN_INCHES:
		why = "built-in graphics on a %.1f-inch screen" % inches
		return true
	why = ""
	return false

## The main screen's diagonal in inches from its size and dots per inch (0 if the system doesn't say; Windows
## reports 96 dpi for a screen it knows nothing about, which makes any screen look big, never small).
static func screen_inches() -> float:
	var scr := DisplayServer.window_get_current_screen()
	var size := DisplayServer.screen_get_size(scr)
	var dpi := DisplayServer.screen_get_dpi(scr)
	if dpi <= 0 or size.x <= 0: return 0.0
	return Vector2(size).length() / float(dpi)
