extends Node
## Replays in the arena: added to main.gd as rp_dir (before ProgressWatch). Four jobs:
##
## 1. RECORDING (local play: not online, Training, the tutorial or while a replay shows). main calls record(state,
##    inputs) just before each live Sim.step; our _physics_process (after main's) calls after_step. The recorder
##    (view/replay_recorder.gd) keeps the whole match (every round; every fight of a Survival / Daily / Arcade run),
##    a ring of cloned states and the round's KOs. ProgressWatch calls save_now() after each round: the match's file
##    is rewritten with every round so far (ReplayStore.save_match).
##
## 2. INSTANT REPLAY: KO_AT ticks after a round's deciding KO (GameConfig.ko_replay: off / the match-deciding KO /
##    every round, where a Clobber Burst, stage hazard or ghost bomb KO from earlier takes the place of a plain
##    one), the live state is parked in main.rp_live and a copy of the ring state from ~3 s before the KO is
##    re-simulated with the logged inputs (never touching the live sim): full speed in, 0.45x round the blow,
##    a low camera on the KO'd fighter and the attacker, letterbox bars and a REPLAY tag. Any button skips. Then
##    the live state comes back and the round carries on. Local only (online keeps going underneath, so no).
##
## 3. THEATER (--theater=<file>, via ProgressWatch): plays a saved match round after round (fight after fight),
##    with pause, frame step, 0.25x-2x, +/-5 s, cameras (auto / follow P1-P4 / overview / free orbit), a clean
##    mode with no HUD, and SAVE CLIP: the last CLIP_TICKS up to here as a Theater entry of its own (pinned).
##    The stored checksums are checked as it plays: a replay that drifts is marked broken.
##
## 4. DAILY BRAWL end: the run's share code (view/daily_code.gd) with a COPY button while the result shows.

const Rec := preload("res://view/replay_recorder.gd")
const DailyCode := preload("res://view/daily_code.gd")

const KO_AT := 75              # round_over tick the instant replay starts on (after the finishing slow motion)
const SKIP_GRACE_MS := 350     # presses this soon after it starts don't skip it (a held attack from the fight)
const SPEEDS := [0.25, 0.5, 1.0, 1.5, 2.0]
const TH_SNAP := 60            # Theater: a state kept every second of playback (seeking back, clips)
const SEEK_TICKS := 300
const CLIP_TICKS := 600        # SAVE CLIP: the last 10 s
const CAM_AUTO := 0
const CAM_OVERVIEW := 5
const CAM_FREE := 6

var main: Node = null
var rec := Rec.new()
var save_path := ""            # the file this run saves to ("" = a new one on the next save)
var _run_seen := 0
var _ko_key := ""

# instant replay
var ko_on := false
var ko: Dictionary = {}
var ko_i := 0
var ko_end := 0
var ko_t0 := 0
var ko_matched := -1           # 1: the re-simulation hit the live checksum at the KO tick, 0: it didn't, -1: not reached
var _no_hud_was := false
var _bars: CanvasLayer = null
var _bar_top: ColorRect = null
var _bar_bot: ColorRect = null
var _bar_k := 0.0
var _rep_tag: Label = null

# camera
var _cam_us := 0
var _cam_cut := true
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO

# theater
var theater := false
var th_path := ""
var th_info: Dictionary = {}
var th_segs: Array = []
var th_seg := 0
var th_i := 0
var th_round := -1
var th_snaps: Array = []       # [tick, SimState] of the current segment
var th_speed := 2
var th_paused := false
var th_end := false
var th_cam := CAM_AUTO
var th_clean := false
var th_desync := false
var th_video := false          # --theater-video: rendering a clip to a video file (Theater's EXPORT VIDEO): no Theater bar,
                               # the HUD kept, a name in the corner, and the game quits when the replay ends
var _orbit_yaw := 0.0
var _orbit_pitch := 0.8
var _orbit_dist := 12.0
var _orbit_pivot := Vector3.ZERO
var _drag := false
var _th_ui: CanvasLayer = null
var _th_status: Label = null
var _th_hint: Label = null
var _th_bar_bg: ColorRect = null
var _th_bar_fill: ColorRect = null
var _th_panel: Control = null
var _toast: Label = null
var _toast_t := 0.0

# daily share code
var _daily_ui: CanvasLayer = null
var _daily_btn: Button = null
var _daily_text := ""

# screenshots: --rp-shot=PATH --rp-shot-at=N (instant replay: N ticks from the KO, e.g. -20; Theater: N frames in)
var _shot := ""
var _shot_at := 0
var _shot_done := false

func _ready() -> void:
	main = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args() + GameConfig.args:
		if a.begins_with("--rp-shot="): _shot = a.substr(10)
		if a.begins_with("--rp-shot-at="): _shot_at = int(a.substr(13))

func _shot_check() -> void:
	if _shot == "" or _shot_done: return
	var due := false
	if ko_on: due = ko_i - int(ko["n"]) >= _shot_at
	elif theater: due = Engine.get_process_frames() - _th_f0 >= _shot_at
	if not due: return
	_shot_done = true
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shot)
	print("[replay] screenshot ", _shot)
	get_tree().quit()

# ------------------------------------------------------------------ 1. recording

func _rec_ok() -> bool:
	return main != null and main.get("net") == null and not main.get("training") and main.get("tutorial") == null and not main.get("replaying")

## main.gd: just before the live Sim.step(state, inputs).
func record(s: SimState, inputs: PackedByteArray) -> void:
	if not _rec_ok(): return
	rec.before_step(s, inputs, bool(main.get("survival")) or int(main.get("arcade_stage")) > 0)
	if rec.runs != _run_seen:
		_run_seen = rec.runs
		save_path = ""

## ProgressWatch, after each round: (re)write this match's replay file with every round so far.
func save_now(s: SimState, mode: String) -> String:
	if s == null or s.get_instance_id() != rec.obj: return ""
	var segs: Array = rec.all_segments()
	if segs.is_empty(): return ""
	var first: SimState = segs[0]["start"]
	var sl: Array = main.get("slots")
	var names: Array = []
	var kinds: Array = []
	for p in first.fighters.size():
		var c: int = first.fighters[p][D.F_CHAR]
		names.append(str(FighterDB.defs[c]["id"]) if first.fighters[p][D.F_ACTIVE] == 1 and c >= 0 and c < FighterDB.defs.size() else "")
		kinds.append(str(sl[p]["kind"]) if p < sl.size() else "cpu")
	var wins := s.wins.duplicate()
	if s.round_over > 0 and s.winner >= 0:   # (the round just won isn't on the board until the next one starts)
		for p in s.fighters.size():
			if p == s.winner or Sim._ally(s, p, s.winner): wins[p] += 1
	var cur: Dictionary = segs[-1]
	(cur["checks"] as Dictionary)[rec.ticks()] = s.checksum()   # (where the file ends)
	save_path = ReplayStore.save_match(save_path, segs, {"mode": mode, "stage": first.stage_id, "fighters": names,
		"kinds": kinds, "winner": s.winner, "wins": Array(wins), "rounds": s.round_no + 1})
	return save_path

func _physics_process(_delta: float) -> void:
	if main == null or get_tree().paused or ko_on or theater: return
	var s: SimState = main.get("state")
	if s == null or main.get("replaying") or main.get("net") != null: return
	rec.after_step(s)
	_daily_check()
	if s.get_instance_id() != rec.obj or s.round_over != KO_AT: return
	var key := "%d:%d" % [rec.obj, s.round_no]
	if key == _ko_key: return
	_ko_key = key
	var m: Dictionary = rec.pick(GameConfig.ko_replay, _deciding(s))
	if not m.is_empty(): _start_ko(m)

## Does this round decide the match? Versus: the winner reaches MATCH_WINS (a Quick Fight: one round). Every other mode is one round a fight.
func _deciding(s: SimState) -> bool:
	if main.call("_match_mode", s):
		return s.winner >= 0 and s.winner < s.wins.size() and s.wins[s.winner] + 1 >= int(main.call("match_wins"))
	return true

# ------------------------------------------------------------------ main.gd hooks

## main._physics_process while main.replaying: true if we stepped (instant replay or Theater).
func drive_replay() -> bool:
	if ko_on:
		_ko_tick()
		return true
	if theater:
		_th_tick()
		return true
	return false

## main._update_camera: true if we placed the camera this frame.
func drive_camera(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	var rd := clampf((now - _cam_us) / 1000000.0, 0.0, 0.1)
	_cam_us = now
	if ko_on:
		_ko_camera(rd)
		return true
	if theater and th_cam != CAM_AUTO:
		_th_camera(rd)
		return true
	_cam_cut = true
	return false

# ------------------------------------------------------------------ 2. instant replay

func _start_ko(m: Dictionary) -> void:
	ko = m
	ko_on = true
	ko_i = int(m["snap_n"])
	ko_end = mini(int(m["n"]) + Rec.POST, rec.ticks())
	ko_t0 = Time.get_ticks_msec()
	ko_matched = -1
	main.set("slowmo_until", 0)
	main.set("rp_live", main.get("state"))
	main.set("state", (m["snap"] as SimState).clone())
	main.set("replaying", true)
	_no_hud_was = main.get("no_hud")
	main.set("no_hud", true)
	main.call("_rebuild_views")
	var hud: Node = main.get("hud")
	if hud != null:
		(hud as CanvasLayer).visible = false
		(hud.get("replay_label") as Label).text = ""
	_cam_cut = true
	_show_bars(_ko_title(m))
	if OS.get_environment("REPLAY_LOG") == "1" or (main.get("sfx") != null and main.get("sfx").get("log_events")):
		print("[ko-replay] %s: P%d KO'd by %d at tick %d, from tick %d" % [m["kind"], int(m["victim"]) + 1, int(m["by"]), int(m["n"]), ko_i])

func _ko_title(m: Dictionary) -> String:
	match str(m["kind"]):
		"burst": return tr(UiTheme.TERM_BURST.to_upper() + " KO!")
		"hazard": return "STAGE HAZARD KO!"
		"ghost": return "GHOST BOMB KO!"
	var s: SimState = main.get("rp_live")
	if s != null and main.call("_match_mode", s) and _deciding(s): return "MATCH POINT!"
	return "KNOCKOUT!"

## Game speed round the blow: full speed in, 0.45x for the hit itself, easing out after.
func _ko_speed(rel: int) -> float:
	if rel < -80: return 1.0
	if rel < -50: return lerpf(1.0, 0.45, (rel + 80) / 30.0)
	if rel < 10: return 0.45
	return lerpf(0.45, 0.75, clampf((rel - 10) / 30.0, 0.0, 1.0))

func _ko_tick() -> void:
	if ko_i >= ko_end:
		_end_ko()
		return
	var s: SimState = main.get("state")
	Engine.time_scale = _ko_speed(ko_i - int(ko["n"]))
	Sim.step(s, rec.input_at(ko_i))
	ko_i += 1
	if ko_i == int(ko["n"]):
		ko_matched = 1 if s.checksum() == int(ko["sum"]) else 0
		if ko_matched == 0: push_warning("instant replay: the re-simulation drifted from the live fight at tick %d" % ko_i)
		elif OS.get_environment("REPLAY_LOG") == "1": print("[ko-replay] checksum matches the live fight at the KO tick")
	main.call("on_tick", s)

func _end_ko() -> void:
	if not ko_on: return
	ko_on = false
	Engine.time_scale = 3.0 if main.get("ff_on") else 1.0
	main.set("no_hud", _no_hud_was)
	main.call("_end_replay")
	var hud: Node = main.get("hud")
	if hud != null: (hud as CanvasLayer).visible = not _no_hud_was
	_hide_bars()

func _ko_camera(rd: float) -> void:
	var cam: Camera3D = main.get("camera")
	var fv: Array = main.get("fighter_views")
	var s: SimState = main.get("state")
	var v: int = int(ko["victim"])
	var by: int = int(ko["by"])
	if cam == null or v >= fv.size(): return
	var vp: Vector3 = (fv[v] as Node3D).position + Vector3(0, 1.0, 0)
	var have_a: bool = by >= 0 and by < fv.size() and by != v and s.fighters[by][D.F_ACTIVE] == 1
	var ap: Vector3 = (fv[by] as Node3D).position + Vector3(0, 1.0, 0) if have_a else vp
	var center := vp.lerp(ap, 0.45) if have_a else vp
	center.y = clampf(center.y, 0.8, 7.0)
	var sep := Vector2(ap.x - vp.x, ap.z - vp.z).length()
	var rel := ko_i - int(ko["n"])
	var close := clampf(1.0 - absf(rel + 8) / 60.0, 0.0, 1.0)   # pushes in round the blow
	var dist := clampf(4.0 + sep * 0.8, 4.4, 10.5) * (1.0 - 0.2 * close)
	var yaw0: float = Sim.input_yaw * TAU / 4096.0
	var back := Vector3(-sin(yaw0), 0, cos(yaw0))   # (from the fight toward where the usual camera sits)
	var side := back
	if have_a and sep > 0.3:
		var line := Vector3(ap.x - vp.x, 0, ap.z - vp.z).normalized()
		var perp := Vector3(-line.z, 0, line.x)
		side = ((perp if perp.dot(back) >= 0.0 else -perp) + back * 0.7).normalized()   # side-on, but not quite: walls sit behind the usual camera less often
	side = side.rotated(Vector3.UP, (Time.get_ticks_msec() - ko_t0) / 1000.0 * 0.1)
	var pitch := deg_to_rad(15.0 + 12.0 * (1.0 - close))
	var want := center + (side * cos(pitch) + Vector3.UP * sin(pitch)) * dist
	if _cam_cut:
		_cam_cut = false
		_cam_pos = want
		_cam_look = center
	else:
		var k := 1.0 - exp(-rd * 4.5)
		_cam_pos = _cam_pos.lerp(want, k)
		_cam_look = _cam_look.lerp(center, 1.0 - exp(-rd * 7.0))
	cam.position = _cam_pos
	cam.look_at(_cam_look)
	var sn: Node = main.get("stage_node")
	if sn != null and sn.has_method("update_occlusion"): sn.call("update_occlusion", cam.position, _cam_look, rd)

func _show_bars(title: String) -> void:
	if _bars == null:
		_bars = CanvasLayer.new()
		_bars.layer = 11
		add_child(_bars)
		_bar_top = ColorRect.new()
		_bar_bot = ColorRect.new()
		for b in [_bar_top, _bar_bot]:
			(b as ColorRect).color = Color(0, 0, 0, 1)
			(b as ColorRect).mouse_filter = Control.MOUSE_FILTER_IGNORE
			_bars.add_child(b)
		_rep_tag = Label.new()
		_rep_tag.add_theme_font_override("font", UiTheme.font())
		_rep_tag.add_theme_font_size_override("font_size", 44)
		_rep_tag.add_theme_color_override("font_color", Color(1, 0.36, 0.3))
		_bars.add_child(_rep_tag)
		var sub := Label.new()
		sub.name = "Sub"
		sub.add_theme_font_override("font", UiTheme.font())
		sub.add_theme_font_size_override("font_size", 40)
		sub.add_theme_color_override("font_color", UiTheme.GOLD)
		_bars.add_child(sub)
		var skip := Label.new()
		skip.name = "Skip"
		skip.text = "ANY BUTTON: SKIP"
		skip.add_theme_font_size_override("font_size", UiTheme.fs(22))
		skip.modulate = Color(1, 1, 1, 0.65)
		_bars.add_child(skip)
	(_bars.get_node("Sub") as Label).text = title
	_bars.visible = true
	_bar_k = 0.0
	_layout_bars()

func _hide_bars() -> void:
	if _bars != null: _bars.visible = false

func _layout_bars() -> void:
	if _bars == null or not _bars.visible: return
	var vs := get_viewport().get_visible_rect().size
	var h := vs.y * 0.115 * ease(_bar_k, 0.5)
	_bar_top.position = Vector2.ZERO
	_bar_top.size = Vector2(vs.x, h)
	_bar_bot.position = Vector2(0, vs.y - h)
	_bar_bot.size = Vector2(vs.x, h)
	var a := clampf(_bar_k * 2.0 - 1.0, 0.0, 1.0)
	var blink := int(Time.get_ticks_msec() / 450) % 2 == 0
	_rep_tag.text = ("●  REPLAY" if blink else "    REPLAY")
	_rep_tag.position = Vector2(56, h * 0.5 - 30)
	_rep_tag.modulate.a = a
	var sub: Label = _bars.get_node("Sub")
	sub.position = Vector2(56, vs.y - h * 0.5 - 28)
	sub.modulate.a = a
	var skip: Label = _bars.get_node("Skip")
	skip.position = Vector2(vs.x - 330, vs.y - h * 0.5 - 14)
	skip.modulate.a = a * 0.65

# ------------------------------------------------------------------ 3. Theater

## ProgressWatch, for --theater=<file>. False if it can't be played (the caller goes back to the Theater).
func start_theater(path: String) -> bool:
	var rp := ReplayStore.load_replay(path)
	if not rp.get("ok", false):
		push_warning("theater: " + str(rp.get("why", "can't read the replay")))
		return false
	theater = true
	th_path = path
	th_info = rp["info"]
	th_segs = rp["segs"]
	th_speed = 2
	th_paused = false
	th_end = false
	th_cam = CAM_AUTO
	th_clean = false
	th_desync = false
	_th_build_ui()
	(_th_panel.get_node("Tag") as Label).text = tr("●  THEATER     ") + ReplayStore.describe(th_info).to_upper()
	_th_load(0)
	var hud: Node = main.get("hud")
	if hud != null: (hud.get("replay_label") as Label).text = ""
	for a in OS.get_cmdline_user_args() + GameConfig.args:   # (screenshots: --theater-cam=N, --theater-clean)
		if a.begins_with("--theater-cam="): th_cam = clampi(int(a.substr(14)), 0, CAM_FREE)
		if a == "--theater-clean": _th_set_clean(true)
		if a == "--theater-video": _th_video_mode()
		if a.begins_with("--theater-do="):   # (tests / screenshots: --theater-do=120:pause,130:step,300:cam ... frames after the start)
			for it in a.substr(13).split(","):
				var kv := it.split(":")
				if kv.size() == 2: _th_script.append([int(kv[0]), kv[1]])
	_th_f0 = Engine.get_process_frames()
	if th_cam == CAM_FREE: _orbit_from_camera()
	_th_refresh()
	return true

func _th_load(seg: int) -> void:
	th_seg = seg
	var st: SimState = th_segs[seg]["start"]
	var sl: Array = main.get("slots")
	var kinds: Array = th_info.get("kinds", [])
	for p in mini(sl.size(), st.fighters.size()):
		sl[p]["char"] = st.fighters[p][D.F_CHAR] if st.fighters[p][D.F_ACTIVE] == 1 else -1
		sl[p]["kind"] = str(kinds[p]) if p < kinds.size() else "cpu"
		if sl[p]["kind"] == "dummy": sl[p]["kind"] = "cpu"
	main.call("start_match", st.clone())   # (builds the stage, boss, views; clears replaying)
	main.set("rp_live", null)
	main.set("replaying", true)
	th_i = 0
	th_end = false
	th_round = (main.get("state") as SimState).round_no
	th_snaps = [[0, st]]
	_th_apply_speed()

func _seg_len() -> int:
	return (th_segs[th_seg]["log"] as PackedByteArray).size() / 4

## One tick of the replay (quiet: no on_tick, for seeking). False at the end of the segment.
func _th_step_raw() -> bool:
	var lg: PackedByteArray = th_segs[th_seg]["log"]
	if th_i * 4 >= lg.size(): return false
	var s: SimState = main.get("state")
	Sim.step(s, lg.slice(th_i * 4, th_i * 4 + 4))
	th_i += 1
	var ck: Dictionary = th_segs[th_seg]["checks"]
	if ck.has(th_i) and int(ck[th_i]) != s.checksum() and not th_desync:
		th_desync = true
		ReplayStore.mark_broken(th_path, "it drifted while playing back: recorded on a different build")
		_th_toast("OUT OF SYNC: this replay doesn't match this build", 5.0)
	if th_i % TH_SNAP == 0 and int(th_snaps[-1][0]) < th_i: th_snaps.append([th_i, s.clone()])
	return true

func _th_step() -> bool:
	if not _th_step_raw():
		if th_seg + 1 < th_segs.size():
			_th_load(th_seg + 1)
		else:
			th_end = true
			th_paused = true
			if th_video:
				get_tree().create_timer(0.6, true, false, true).timeout.connect(func(): get_tree().quit())   # (a beat on the last frame)
			_th_apply_speed()
			_th_refresh()
		return false
	var s: SimState = main.get("state")
	if s.round_no != th_round:
		th_round = s.round_no
		main.call("_rebuild_views")
	main.call("on_tick", s)
	return true

func _th_tick() -> void:
	if th_paused or th_end: return
	var s: SimState = main.get("state")
	var n := 1
	if s.round_over > 100 and s.round_over < Sim.ROUND_END_HOLD - 4: n = 4   # (the banner between rounds goes by quicker)
	for k in n:
		if not _th_step(): break
	_th_refresh()

func _th_apply_speed() -> void:
	Engine.time_scale = 0.0 if (th_paused or th_end) else float(SPEEDS[th_speed])

## Jump to tick t of this segment (back: from the nearest kept state; forward: simulated quietly).
func _th_seek(t: int) -> void:
	if t < 0 and th_seg > 0:
		_th_load(th_seg - 1)
		_th_refresh()
		return
	t = clampi(t, 0, _seg_len())
	if t < th_i:
		var best: Array = th_snaps[0]
		for e in th_snaps:
			if int(e[0]) <= t and int(e[0]) > int(best[0]): best = e
		main.set("state", (best[1] as SimState).clone())
		th_i = int(best[0])
	while th_i < t:
		if not _th_step_raw(): break
	th_end = th_i >= _seg_len() and th_seg == th_segs.size() - 1
	if th_end: th_paused = true
	var s: SimState = main.get("state")
	th_round = s.round_no
	main.call("_rebuild_views")
	_th_apply_speed()
	_th_refresh()

func _th_frame_step() -> void:
	th_paused = true
	_th_apply_speed()
	if th_end: return
	_th_step()
	var s: SimState = main.get("state")
	var fv: Array = main.get("fighter_views")
	for p in mini(fv.size(), s.fighters.size()): (fv[p] as Node).call("push_state", s.fighters[p], s)   # (no in-between pose while paused)
	_th_refresh()

func _th_save_clip() -> void:
	if th_desync:
		_th_toast("Can't save a clip from a replay that's out of sync", 2.5)
		return
	var from := maxi(0, th_i - CLIP_TICKS)
	var best: Array = th_snaps[0]
	for e in th_snaps:
		if int(e[0]) <= from and int(e[0]) > int(best[0]): best = e
	var n := th_i - int(best[0])
	if n < 60:
		_th_toast("Play a little more first: a clip is the last 10 seconds", 2.5)
		return
	var st: SimState = best[1]
	var lg: PackedByteArray = (th_segs[th_seg]["log"] as PackedByteArray).slice(int(best[0]) * 4, th_i * 4)
	var head := {"mode": str(th_info.get("mode", "fight")), "stage": st.stage_id, "fighters": [], "kinds": th_info.get("kinds", []),
		"winner": -1, "rounds": 1, "clip": true, "from": th_path.get_file()}
	for p in st.fighters.size():
		var c: int = st.fighters[p][D.F_CHAR]
		(head["fighters"] as Array).append(str(FighterDB.defs[c]["id"]) if st.fighters[p][D.F_ACTIVE] == 1 and c >= 0 and c < FighterDB.defs.size() else "")
	var pinned := ReplayStore.pin_count() < ReplayStore.PIN_MAX
	var path := ReplayStore.save_match("", [{"start": st, "log": lg, "checks": {n: (main.get("state") as SimState).checksum()}}], head, pinned)
	if path == "":
		_th_toast("Couldn't save the clip", 2.5)
		return
	_th_toast(tr("CLIP SAVED: %d s%s  ·  VIDEO in the Theater list makes a file to share") % [roundi(n / 60.0), tr(" (pinned)") if pinned else tr(" (pins full: it'll rotate out)")], 3.5)

func _th_exit() -> void:
	theater = false   # (ProgressWatch sees replaying go off and takes us back to the Theater)
	Engine.time_scale = 1.0
	main.set("replaying", false)

## Video export (the Theater's EXPORT VIDEO starts a second copy of the game with --write-movie and this): the
## replay plays once, HUD on, no Theater controls, a small game name in the corner, then the game quits.
func _th_video_mode() -> void:
	th_video = true
	if _th_ui != null: _th_panel.visible = false
	var mark := CanvasLayer.new()
	mark.layer = 90
	add_child(mark)
	var l := UiTheme.title("CLOBBERSTONE", 34)
	l.modulate = Color(1, 1, 1, 0.8)
	l.anchor_left = 1.0; l.anchor_right = 1.0
	l.offset_left = -330; l.offset_right = -28; l.offset_top = 22; l.offset_bottom = 70
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mark.add_child(l)

func _th_set_clean(on: bool) -> void:
	th_clean = on
	main.set("no_hud", on)
	var hud: Node = main.get("hud")
	if hud != null: (hud as CanvasLayer).visible = not on
	if _th_ui != null: _th_panel.visible = not on

func _th_cam_next(dir: int) -> void:
	var s: SimState = main.get("state")
	for k in 8:
		th_cam = (th_cam + dir + 7) % 7
		if th_cam >= 1 and th_cam <= 4:
			var p := th_cam - 1
			if p >= s.fighters.size() or s.fighters[p][D.F_ACTIVE] == 0: continue
		break
	if th_cam == CAM_FREE: _orbit_from_camera()
	var cam: Camera3D = main.get("camera")   # (glide from where the camera is now)
	if cam != null:
		_cam_pos = cam.position
		_cam_look = cam.position + (-cam.global_transform.basis.z) * 10.0
	_cam_cut = false
	_th_toast(tr("CAMERA: ") + _cam_name(), 1.4)
	_th_refresh()

func _cam_name() -> String:
	match th_cam:
		CAM_AUTO: return tr("AUTO")
		CAM_OVERVIEW: return tr("OVERVIEW")
		CAM_FREE: return tr("FREE (mouse drag / right stick, wheel / triggers, WASD)")
	return tr("FOLLOW ") + Hud.seat_name(main.get("slots"), th_cam - 1, main.get("state"))

func _orbit_from_camera() -> void:
	var cam: Camera3D = main.get("camera")
	if cam == null: return
	_orbit_pivot = main.get("cam_target")
	var off := cam.position - _orbit_pivot
	_orbit_dist = clampf(off.length(), 3.0, 40.0)
	_orbit_yaw = atan2(off.x, off.z)
	_orbit_pitch = clampf(asin(clampf(off.y / maxf(off.length(), 0.01), -1.0, 1.0)), 0.08, 1.45)

func _th_camera(rd: float) -> void:
	var cam: Camera3D = main.get("camera")
	if cam == null: return
	var fv: Array = main.get("fighter_views")
	var yaw0: float = Sim.input_yaw * TAU / 4096.0
	var back := Vector3(-sin(yaw0), 0, cos(yaw0))
	var look := Vector3.ZERO
	var want := Vector3.ZERO
	if th_cam >= 1 and th_cam <= 4:
		var p := th_cam - 1
		if p >= fv.size(): return
		look = (fv[p] as Node3D).position + Vector3(0, 1.1, 0)
		var pitch := deg_to_rad(28.0)
		want = look + (back * cos(pitch) + Vector3.UP * sin(pitch)) * 7.0
	elif th_cam == CAM_OVERVIEW:
		look = Vector3(0, 0.5, 0) + back * 3.5   # (the arena sits a little up the screen, clear of the strip and the HUD)
		var pitch := deg_to_rad(58.0)
		want = look + (back * cos(pitch) + Vector3.UP * sin(pitch)) * 29.0
	else:
		_orbit_input(rd)
		look = _orbit_pivot
		want = look + Vector3(sin(_orbit_yaw) * cos(_orbit_pitch), sin(_orbit_pitch), cos(_orbit_yaw) * cos(_orbit_pitch)) * _orbit_dist
	if _cam_cut or th_cam == CAM_FREE:
		_cam_cut = false
		_cam_pos = want
		_cam_look = look
	else:
		_cam_pos = _cam_pos.lerp(want, 1.0 - exp(-rd * 6.0))
		_cam_look = _cam_look.lerp(look, 1.0 - exp(-rd * 8.0))
	cam.position = _cam_pos
	cam.look_at(_cam_look)
	var sn: Node = main.get("stage_node")
	if sn != null and sn.has_method("update_occlusion"): sn.call("update_occlusion", cam.position, _cam_look, rd)

## Free orbit: J / L and I / K (or the right stick) turn, U / O (triggers, wheel) zoom, WASD (left stick) move the
## point it turns round.
func _orbit_input(rd: float) -> void:
	var turn := Vector2.ZERO
	var pan := Vector2.ZERO
	var zoom := 0.0
	if Input.is_physical_key_pressed(KEY_J): turn.x -= 1.0
	if Input.is_physical_key_pressed(KEY_L): turn.x += 1.0
	if Input.is_physical_key_pressed(KEY_I): turn.y += 1.0
	if Input.is_physical_key_pressed(KEY_K): turn.y -= 1.0
	if Input.is_physical_key_pressed(KEY_U): zoom -= 1.0
	if Input.is_physical_key_pressed(KEY_O): zoom += 1.0
	if Input.is_physical_key_pressed(KEY_W): pan.y += 1.0
	if Input.is_physical_key_pressed(KEY_S): pan.y -= 1.0
	if Input.is_physical_key_pressed(KEY_A): pan.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): pan.x += 1.0
	for dev in Input.get_connected_joypads():
		var rs := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
		var ls := Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		if rs.length() > 0.2: turn += Vector2(rs.x, -rs.y)
		if ls.length() > 0.2: pan += Vector2(ls.x, -ls.y)
		zoom += Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	_orbit_yaw -= turn.x * rd * 1.8
	_orbit_pitch = clampf(_orbit_pitch + turn.y * rd * 1.2, 0.08, 1.45)
	_orbit_dist = clampf(_orbit_dist * (1.0 + zoom * rd * 1.2), 2.5, 45.0)
	var fwd := Vector3(-sin(_orbit_yaw), 0, -cos(_orbit_yaw))
	var right := Vector3(cos(_orbit_yaw), 0, -sin(_orbit_yaw))
	_orbit_pivot += (right * pan.x + fwd * pan.y) * rd * (4.0 + _orbit_dist * 0.4)
	_orbit_pivot.y = clampf(_orbit_pivot.y, 0.0, 8.0)

func _th_build_ui() -> void:
	if _th_ui != null: return
	_th_ui = CanvasLayer.new()
	_th_ui.layer = 11
	add_child(_th_ui)
	_th_panel = Control.new()
	_th_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_th_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_th_ui.add_child(_th_panel)
	var strip := ColorRect.new()
	strip.name = "Strip"
	strip.color = Color(0.03, 0.04, 0.13, 0.82)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_th_panel.add_child(strip)
	_th_bar_bg = ColorRect.new()
	_th_bar_bg.color = Color(1, 1, 1, 0.18)
	_th_panel.add_child(_th_bar_bg)
	_th_bar_fill = ColorRect.new()
	_th_bar_fill.color = UiTheme.GOLD
	_th_panel.add_child(_th_bar_fill)
	_th_status = Label.new()
	_th_status.add_theme_font_override("font", UiTheme.font())
	_th_status.add_theme_font_size_override("font_size", 28)
	_th_status.add_theme_color_override("font_color", UiTheme.CREAM)
	_th_panel.add_child(_th_status)
	_th_hint = Label.new()
	_th_hint.add_theme_font_size_override("font_size", UiTheme.fs(19))
	_th_hint.modulate = Color(1, 1, 1, 0.75)
	_th_hint.text = "Space / A: pause    F / RB: frame step    Up / Down: speed    Left / Right: 5 s back / on    C / Y: camera    H / X: hide HUD    V / LB: save clip    G / R3: photo    Esc / B: back"
	_th_panel.add_child(_th_hint)
	var tag := Label.new()
	tag.name = "Tag"
	tag.add_theme_font_override("font", UiTheme.font())
	tag.add_theme_font_size_override("font_size", 30)
	tag.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
	tag.add_theme_color_override("font_outline_color", UiTheme.INK)
	tag.add_theme_constant_override("outline_size", 10)
	tag.text = "●  THEATER"
	_th_panel.add_child(tag)
	_toast = Label.new()
	_toast.add_theme_font_override("font", UiTheme.font())
	_toast.add_theme_font_size_override("font_size", 34)
	_toast.add_theme_color_override("font_color", UiTheme.GOLD)
	_toast.add_theme_color_override("font_outline_color", UiTheme.INK)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	_th_ui.add_child(_toast)

func _th_layout() -> void:
	if _th_ui == null: return
	var vs := get_viewport().get_visible_rect().size
	var h := 104.0
	var y0 := vs.y - h - vs.y * 0.118   # (just above the HUD's player panels)
	var strip: ColorRect = _th_panel.get_node("Strip")
	strip.position = Vector2(0, y0)
	strip.size = Vector2(vs.x, h)
	_th_status.position = Vector2(40, y0 + 12)
	_th_bar_bg.position = Vector2(40, y0 + 56)
	_th_bar_bg.size = Vector2(vs.x - 80, 8)
	_th_hint.position = Vector2(40, y0 + 70)
	(_th_panel.get_node("Tag") as Label).position = Vector2(40, 22)
	_toast.position = Vector2(0, vs.y * 0.2)
	_toast.size = Vector2(vs.x, 60)

func _th_refresh() -> void:
	if _th_ui == null: return
	var hud: Node = main.get("hud")
	var chip: Variant = hud.get("help") if hud != null else null
	if chip is Control: (chip as Control).visible = false   # (the fight's "Esc: pause" chip: the Theater has its own keys)
	var s: SimState = main.get("state")
	var len := maxi(_seg_len(), 1)
	var state_txt := tr("END") if th_end else (tr("❚❚ PAUSED") if th_paused else "▶ %sx" % _speed_txt())
	var part := ""
	if th_segs.size() > 1: part = tr("FIGHT %d / %d    ") % [th_seg + 1, th_segs.size()]
	elif not bool(th_info.get("clip", false)): part = tr("ROUND %d    ") % (s.round_no + 1)
	_th_status.text = tr("%s    %s%s / %s    CAMERA: %s%s") % [state_txt, part, _clock(th_i), _clock(len), _cam_name().split(" (")[0],
		tr("    OUT OF SYNC") if th_desync else ""]
	_th_bar_fill.position = _th_bar_bg.position
	_th_bar_fill.size = Vector2(_th_bar_bg.size.x * clampf(float(th_i) / len, 0.0, 1.0), _th_bar_bg.size.y)

func _speed_txt() -> String:
	var v: float = SPEEDS[th_speed]
	return str(v) if v != roundf(v) else str(int(v))

static func _clock(ticks: int) -> String:
	var sec := ticks / 60
	return "%d:%02d" % [sec / 60, sec % 60]

func _th_toast(text: String, secs := 1.6) -> void:
	if _toast == null: return
	_toast.text = text
	_toast_t = secs

# ------------------------------------------------------------------ input

func _input(e: InputEvent) -> void:
	if main == null: return
	var press: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed) or (e is InputEventMouseButton and e.pressed)
	if ko_on:
		if not press: return
		if GameConfig.fullscreen_key(e): return
		get_viewport().set_input_as_handled()
		if Time.get_ticks_msec() - ko_t0 >= SKIP_GRACE_MS: _end_ko()
		return
	if theater:
		if main.get("photo") != null: return   # (photo mode has the keys)
		_th_input(e, press)
		return
	if _daily_ui != null and _daily_ui.visible and press:
		if (e is InputEventKey and e.physical_keycode == KEY_C) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_Y):
			get_viewport().set_input_as_handled()
			_daily_copy()

func _th_input(e: InputEvent, press: bool) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if not mb.pressed: return
			if th_cam != CAM_FREE:
				th_cam = CAM_FREE
				_orbit_from_camera()
			_orbit_dist = clampf(_orbit_dist * (0.9 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 2.5, 45.0)
			_th_refresh()
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion: _th_idle = 0.0
	if e is InputEventMouseMotion and _drag:
		if th_cam != CAM_FREE:
			th_cam = CAM_FREE
			_orbit_from_camera()
		var rel: Vector2 = (e as InputEventMouseMotion).relative
		_orbit_yaw -= rel.x * 0.006
		_orbit_pitch = clampf(_orbit_pitch + rel.y * 0.005, 0.08, 1.45)
		_th_refresh()
		return
	if not press: return
	if GameConfig.fullscreen_key(e): return
	get_viewport().set_input_as_handled()
	var act := ""
	if e is InputEventKey:
		match (e as InputEventKey).physical_keycode:
			KEY_SPACE, KEY_P: act = "pause"
			KEY_F, KEY_PERIOD: act = "step"
			KEY_UP: act = "faster"
			KEY_DOWN: act = "slower"
			KEY_LEFT: act = "back"
			KEY_RIGHT: act = "on"
			KEY_C: act = "cam_prev" if (e as InputEventKey).shift_pressed else "cam"
			KEY_H: act = "clean"
			KEY_V: act = "clip"
			KEY_G: act = "photo"
			KEY_ESCAPE, KEY_BACKSPACE, KEY_R: act = "exit"
	elif e is InputEventJoypadButton:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_A: act = "pause"
			JOY_BUTTON_RIGHT_SHOULDER: act = "step"
			JOY_BUTTON_DPAD_UP: act = "faster"
			JOY_BUTTON_DPAD_DOWN: act = "slower"
			JOY_BUTTON_DPAD_LEFT: act = "back"
			JOY_BUTTON_DPAD_RIGHT: act = "on"
			JOY_BUTTON_Y: act = "cam"
			JOY_BUTTON_X: act = "clean"
			JOY_BUTTON_LEFT_SHOULDER: act = "clip"
			JOY_BUTTON_RIGHT_STICK: act = "photo"
			JOY_BUTTON_B, JOY_BUTTON_BACK, JOY_BUTTON_START: act = "exit"
	_th_act(act)

const TH_IDLE_SECS := 4.0
var _th_idle := 0.0

func _th_act(act: String) -> void:
	_th_idle = 0.0
	match act:
		"pause":
			if th_end:
				_th_seek(0)
				th_paused = false
			else:
				th_paused = not th_paused
			_th_apply_speed()
			if th_paused:   # (hold the pose: no in-between frame)
				var s: SimState = main.get("state")
				var fv: Array = main.get("fighter_views")
				for p in mini(fv.size(), s.fighters.size()): (fv[p] as Node).call("push_state", s.fighters[p], s)
		"step": _th_frame_step()
		"faster", "slower":
			th_speed = clampi(th_speed + (1 if act == "faster" else -1), 0, SPEEDS.size() - 1)
			_th_apply_speed()
			_th_toast(tr("SPEED %sx") % _speed_txt(), 1.0)
		"back": _th_seek(th_i - SEEK_TICKS)
		"on": _th_seek(th_i + SEEK_TICKS)
		"cam": _th_cam_next(1)
		"cam_prev": _th_cam_next(-1)
		"clean":
			_th_set_clean(not th_clean)
			if not th_clean: _th_toast("HUD ON", 1.0)
		"clip": _th_save_clip()
		"photo":
			if not th_video: main.call("_open_photo", "theater")
		"exit": _th_exit()
	_th_refresh()

var _th_script: Array = []   # [frame, action] from --theater-do
var _th_f0 := 0

func _process(delta: float) -> void:
	_shot_check()
	if theater and not _th_script.is_empty() and Engine.get_process_frames() - _th_f0 >= int(_th_script[0][0]):
		var act: String = _th_script.pop_front()[1]
		_th_act(act)
		print("[theater] %s -> tick %d of %d, seg %d, round %d, speed %s, paused %s, cam %d, clean %s, desync %s, files %d" % [act, th_i, _seg_len(), th_seg, (main.get("state") as SimState).round_no, _speed_txt(), th_paused, th_cam, th_clean, th_desync, ReplayStore.list().size()])
	var rd := clampf(delta / maxf(Engine.time_scale, 0.05), 0.0, 0.1) if Engine.time_scale > 0.0 else 1.0 / 60.0
	if _bars != null and _bars.visible:
		_bar_k = minf(_bar_k + rd / 0.25, 1.0)
		_layout_bars()
	if _th_ui != null:
		_th_layout()
		# the strip fades out after a few seconds of playing untouched (clean viewing), back on any key or pause
		_th_idle += rd
		var show := th_paused or th_end or _th_idle < TH_IDLE_SECS
		_th_panel.modulate.a = move_toward(_th_panel.modulate.a, 1.0 if show else 0.0, rd * 3.0)
		if _toast_t > 0.0:
			_toast_t -= rd
			_toast.modulate.a = clampf(_toast_t / 0.3, 0.0, 1.0)

# ------------------------------------------------------------------ 4. Daily Brawl share code

func _daily_check() -> void:
	var dl: Variant = main.get("daily")
	if not (dl is Dictionary) or (dl as Dictionary).is_empty() or main.get("demo"): return
	if float(main.get("survival_over_at")) < 0.0 or _daily_ui != null: return
	var d: Dictionary = dl
	var score: int = int(main.get("arcade_score"))
	var code := DailyCode.encode(str(d["date"]), str(d["fid"]), score, int(main.get("survival_wins")))
	_daily_text = DailyCode.share_text(GameConfig.player_name, str(d["date"]), score, code)
	_daily_ui = CanvasLayer.new()
	_daily_ui.layer = 11
	add_child(_daily_ui)
	var panel := PanelContainer.new()
	var sb := UiTheme.slab(Color(0.09, 0.12, 0.31, 0.94), UiTheme.GOLD, 6, 18, 4)
	sb.content_margin_left = 28; sb.content_margin_right = 28; sb.content_margin_top = 14; sb.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", sb)
	panel.theme = UiTheme.theme()
	_daily_ui.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	panel.add_child(row)
	var col := VBoxContainer.new()
	row.add_child(col)
	col.add_child(UiTheme.title("SHARE CODE", 24, UiTheme.GOLD))
	var cl := UiTheme.title(code, 46, UiTheme.CREAM)
	col.add_child(cl)
	col.add_child(UiTheme.body("Friends type it on the Daily Brawl screen to see your score next to theirs.", 18))
	_daily_btn = Button.new()
	_daily_btn.text = "COPY"
	_daily_btn.custom_minimum_size = Vector2(180, 72)
	_daily_btn.pressed.connect(_daily_copy)
	row.add_child(_daily_btn)
	var vs := get_viewport().get_visible_rect().size
	panel.position = Vector2(vs.x * 0.5 - 420, vs.y * 0.6)
	panel.custom_minimum_size = Vector2(840, 0)
	_daily_btn.grab_focus.call_deferred()
	if OS.get_environment("REPLAY_LOG") == "1": print("[daily] share code ", code, " for ", score, ": ", _daily_text)

func _daily_copy() -> void:
	if _daily_text == "": return
	DisplayServer.clipboard_set(_daily_text)
	if _daily_btn != null: _daily_btn.text = "COPIED!"
