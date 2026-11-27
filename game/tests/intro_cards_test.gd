extends SceneTree
## view/intro_cards.gd: a card's clock runs on real time. The Theater's pause sets Engine.time_scale to 0 (so every
## _process delta is 0), and photo mode opened from the Theater shows the first-time "photo" card there: on scaled
## time that card stayed invisible (alpha _t / 0.2) and, since keys and pads only dismiss it after 0.3 s, it swallowed
## every key and pad press for good (photo mode couldn't be left without a mouse).
## godot --headless --path . --script res://tests/intro_cards_test.gd
var fails := 0

class FakeMain extends Node:
	var photo: Node = null
	var replaying := true
	var adventure = null
	var adv_map = null
	var state = null
	var training := false
	var tutorial = null
	var lab = null
	var net = null
	var demo := false
	var shot_dir := ""
	var ui_shot := ""
	var moves_shot := ""
	var pause_menu = null
	var vs_until := 0

var m: FakeMain
var ic: IntroCards
var saved_args: PackedStringArray
var ts := 1.0
var t0 := 0
var delta_sum := 0.0

func _initialize() -> void:
	saved_args = GameConfig.args
	GameConfig.args = PackedStringArray(["--tips"])
	m = FakeMain.new()
	m.photo = Node.new()
	root.add_child(m)
	ic = IntroCards.new(m)
	m.add_child(ic)
	ts = Engine.time_scale
	Engine.time_scale = 0.0   # the Theater paused (replay_director._th_apply_speed)
	ic.tick(0.0)              # photo mode is open: the photo card comes up
	_check(ic.key == "photo" and not ic.banner, "photo card shown over a paused Theater")
	t0 = Time.get_ticks_msec()

## main.gd calls intro.tick(delta) from _process: the same delta here (scaled by Engine.time_scale).
func _process(delta: float) -> bool:
	delta_sum += delta
	ic.tick(delta)
	if Time.get_ticks_msec() - t0 < 600: return false
	_check(delta_sum == 0.0, "_process delta is 0 while time_scale is 0 (the premise), sum=%.3f" % delta_sum)
	_check(ic._t >= 0.3, "card clock runs while time_scale is 0 (keys / pads can dismiss it), _t=%.2f" % ic._t)
	_check(ic._panel != null and ic._panel.modulate.a > 0.9, "card visible while time_scale is 0")
	Engine.time_scale = ts
	GameConfig.args = saved_args
	m.photo.free()
	m.queue_free()
	print("INTRO CARDS TEST: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
	return true

func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: fails += 1
