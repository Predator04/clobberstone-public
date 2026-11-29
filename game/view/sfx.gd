## Sound playback: a pool of one-shot players for effects, one announcer channel with a queue,
## and one voice channel per player seat for fighter lines.
##
## Voice files are discovered at startup:
##   res://assets/voice/<name>.wav              announcer lines   -> announce("<name>")
##   res://assets/voice/<fighter>/<event>_<n>.wav  fighter lines   -> say(seat, "<fighter>", "<event>")
## Any number of numbered variants per event; one is picked at random (never the same twice in a row).
class_name Sfx
extends Node

## A voice line just started: seat -1 / who "announcer" + the file's name, or a fighter's seat, id and "<id>/<event>_<n>";
## secs: the clip's length. CAPTIONS (view/captions.gd) shows them.
signal line_played(seat: int, who: String, line: String, secs: float)

const SFX_DIR := "res://assets/sfx/"
const VOICE_DIR := "res://assets/voice/"
const MUSIC_DIR := "res://assets/music/"
const MUSIC_DB := -11.0
const AMB_DB := -15.0
const AMB_DIR := "res://assets/ambience/"

var _pool: Array[AudioStreamPlayer] = []
var _voice: AudioStreamPlayer
var _music: AudioStreamPlayer
var _music_name := ""
var _amb: AudioStreamPlayer
var _seat_voice: Array[AudioStreamPlayer] = []
var _seat_prio := [0, 0, 0, 0]
var _cache := {}
var _warming: Array[String] = []   # background loads warm() started: picked up by _stream(), the rest on _exit_tree()
var _last_played := {}   # name -> msec, to avoid stacking the same sound on one frame
var _lines := {}         # "corvo/hurt" -> [paths]
var _last_pick := {}     # "corvo/hurt" -> last path, to avoid repeats
var _announce_queue: Array = []   # [play_at_msec, name]
var _say_queue: Array = []        # [play_at_msec, seat, who, event, prio]
var log_events := false  # --sfx-log: print every sound (for testing without an audio device)
## The instant KO replay is on (main.gd sets it): voices and the announcer are not heard a second time (a second
## "KNOCKOUT!", the scream and the attack shouts of the last seconds, which players heard as the game's audio doubling;
## 2026-11-27). Hits and the rest of the replay's sounds still play. Lines queued before it (the winner's) still do.
var quiet_voices := false
var _draining := false
## Chatter limits (msec). prio 1 = attack/hurt chatter, 2 = reactions, 3 = big moments (never limited).
const SEAT_GAP := {1: 7000, 2: 3500}   # quiet time per fighter after they speak
const CHATTER_GAP := 2500              # any fighter's chatter blocks everyone's chatter this long
var _seat_last := [-100000, -100000, -100000, -100000]
var _chatter_last := -100000

func _ready() -> void:
	GameConfig.load_settings()
	GameConfig.apply_volumes()
	GameConfig.apply_window()
	for i in 20:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_pool.append(p)
	_voice = AudioStreamPlayer.new()
	_voice.volume_db = 2.0
	_voice.bus = "Voices"
	add_child(_voice)
	for i in 4:
		var v := AudioStreamPlayer.new()
		v.volume_db = -1.0
		v.bus = "Voices"
		add_child(v)
		_seat_voice.append(v)
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_DB
	_music.bus = "Music"
	add_child(_music)
	_amb = AudioStreamPlayer.new()
	_amb.volume_db = AMB_DB
	_amb.bus = "Effects"
	add_child(_amb)
	_scan_voices()
	_warming.append_array(_left)   # (the last scene's loads still going when it closed)
	_left.clear()

## Find fighter voice lines on disk (works in exported builds too, where files appear as *.import).
func _scan_voices() -> void:
	for dir in DirAccess.get_directories_at(VOICE_DIR):
		for file in DirAccess.get_files_at(VOICE_DIR + dir):
			var f := file.trim_suffix(".import").trim_suffix(".remap")
			if not f.ends_with(".wav"): continue
			var base := f.trim_suffix(".wav")
			var cut := base.rfind("_")
			var event := base.substr(0, cut) if cut > 0 and base.substr(cut + 1).is_valid_int() else base
			var key: String = dir + "/" + event
			if not _lines.has(key): _lines[key] = []
			var path: String = VOICE_DIR + dir + "/" + f
			if not _lines[key].has(path): _lines[key].append(path)

func has_line(who: String, event: String) -> bool:
	return _lines.has(who + "/" + event)

func _stream(path: String) -> AudioStream:
	if _cache.has(path): return _cache[path]
	var t0 := Time.get_ticks_usec()
	var s: AudioStream = null
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS or st == ResourceLoader.THREAD_LOAD_LOADED:
		s = ResourceLoader.load_threaded_get(path)
	elif ResourceLoader.exists(path):
		s = load(path)
	_cache[path] = s
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if ms > 4.0: print("[load] %s took %.0f ms during play" % [path.get_file(), ms])
	return s

## Start loading every sound effect, the announcer and these fighters' voice lines on background threads,
## so the first hit / first line of a fight doesn't stop the game to read a file. main.gd calls this when
## a match starts; _stream() picks the finished loads up.
func warm(fighters: Array) -> void:
	var paths: Array = []
	for dir in [SFX_DIR, VOICE_DIR]:
		for file in DirAccess.get_files_at(dir):
			var f := file.trim_suffix(".import").trim_suffix(".remap")
			if f.ends_with(".wav"): paths.append(dir + f)
	for key in _lines:
		if fighters.has(String(key).get_slice("/", 0)): paths.append_array(_lines[key])
	for p in paths:
		if _cache.has(p) or not ResourceLoader.exists(p): continue
		if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(p, "", true)
			_warming.append(p)

## A background load nobody picks up stays in the ResourceLoader for the rest of the run (its token and the loaded
## sound; at exit "ObjectDB instances leaked"): before this scene goes, let go of the finished ones it never played.
## Still loading: never waited on here (blocking on the loader while the scene is torn down), handed on to the next
## Sfx instead (_left), which collects them the same way.
static var _left: Array[String] = []

func _exit_tree() -> void:
	for p in _warming:
		if _cache.has(p): continue
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_LOADED: ResourceLoader.load_threaded_get(p)
		elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not _left.has(p): _left.append(p)
	_warming.clear()

func play(name: String, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(name, -1000)) < 30: return
	_last_played[name] = now
	if log_events: print("[sfx] ", name)
	var s := _stream(SFX_DIR + name + ".wav")
	if s == null: return
	var player: AudioStreamPlayer = null
	for p in _pool:
		if not p.playing:
			player = p
			break
	if player == null: player = _pool[0]
	player.stream = s
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	player.play()

## Looping background track (assets/music/<name>.ogg); "" stops it. Respects GameConfig.music_on.
func music(name: String) -> void:
	_music_name = name
	if name == "" or not GameConfig.music_on:
		_music.stop()
		return
	var path := MUSIC_DIR + name + ".ogg"
	if not ResourceLoader.exists(path): return
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis: (st as AudioStreamOggVorbis).loop = true
	if _music.stream == st and _music.playing: return
	if _music.playing:
		# another track is on: fade it out first, then fade the new one in (no hard cut)
		var out := create_tween()
		out.tween_property(_music, "volume_db", -40.0, 0.45)
		out.tween_callback(func():
			if _music_name == name: _start_music(st))
		return
	_start_music(st)

## Start a track quietly and fade it up (scene changes and track switches don't cut in at full volume).
func _start_music(st: AudioStream) -> void:
	_music.stream = st
	_music.volume_db = -30.0
	_music.play()
	create_tween().tween_property(_music, "volume_db", MUSIC_DB, 1.2)

## Fade the music out (before a scene change); returns how long it takes.
func fade_out_music(t := 0.35) -> float:
	if not _music.playing: return 0.0
	create_tween().tween_property(_music, "volume_db", -40.0, t)
	return t

## Stage ambience loop (wind, machinery...) under the music; "" stops it.
func ambience(name: String) -> void:
	if name == "":
		_amb.stop()
		return
	var path := AMB_DIR + name + ".ogg"
	if not ResourceLoader.exists(path): return
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis: (st as AudioStreamOggVorbis).loop = true
	if _amb.stream == st and _amb.playing: return
	_amb.stream = st
	_amb.play()

func set_music_on(on: bool) -> void:
	GameConfig.music_on = on
	GameConfig.save_settings()
	music(_music_name)

## Announcer line. interrupt=false waits for the current call to finish; delay is in seconds.
func announce(name: String, interrupt := true, delay := 0.0) -> void:
	if quiet_voices and not _draining: return
	var now := Time.get_ticks_msec()
	if delay > 0.0 or (not interrupt and _voice.playing):
		var at := now + int(delay * 1000.0)
		if not interrupt: at = maxi(at, _announce_free_at())
		_announce_queue.append([at, name])
		return
	if log_events: print("[voice] ", name)
	var s := _stream(VOICE_DIR + name + ".wav")
	if s == null: return
	_voice.stream = s
	_voice.play()
	line_played.emit(-1, "announcer", name, s.get_length())

## When the announcer channel is next free (msec), counting queued lines.
func _announce_free_at() -> int:
	var now := Time.get_ticks_msec()
	var free := now
	if _voice.playing and _voice.stream != null:
		free = now + int((_voice.stream.get_length() - _voice.get_playback_position()) * 1000.0) + 120
	for q in _announce_queue:
		var s := _stream(VOICE_DIR + q[1] + ".wav")
		free = maxi(free, q[0] + (int(s.get_length() * 1000.0) + 120 if s != null else 0))
	return free

## Fighter line on that seat's own channel. Higher prio cuts lower prio off, never the reverse.
## prio: 1 chatter (attacks, light hurt), 2 reactions, 3 big moments (KO, transform, fusion, win).
func say(seat: int, who: String, event: String, prio := 1, chance := 1.0, delay := 0.0) -> void:
	if seat < 0 or seat >= _seat_voice.size(): return
	if quiet_voices and not _draining: return
	if chance < 1.0 and randf() > chance: return
	var key := who + "/" + event
	if not _lines.has(key): return
	if delay > 0.0:
		_say_queue.append([Time.get_ticks_msec() + int(delay * 1000.0), seat, who, event, prio])
		return
	var pl := _seat_voice[seat]
	if pl.playing and _seat_prio[seat] > prio: return
	var now := Time.get_ticks_msec()
	if prio < 3:
		if now - _seat_last[seat] < SEAT_GAP[prio]: return
		if prio == 1 and now - _chatter_last < CHATTER_GAP: return
		for v in _seat_voice:   # chatter never talks over someone else
			if prio == 1 and v != pl and v.playing: return
	var opts: Array = _lines[key]
	var pick: String = opts[randi() % opts.size()]
	if opts.size() > 1 and pick == _last_pick.get(key, ""):
		pick = opts[(opts.find(pick) + 1) % opts.size()]
	_last_pick[key] = pick
	var s := _stream(pick)
	if s == null: return
	if log_events: print("[say] p", seat + 1, " ", pick.get_file(), " @", now)
	pl.stream = s
	pl.pitch_scale = 1.0 + randf_range(-0.02, 0.02)
	pl.play()
	_seat_prio[seat] = prio
	_seat_last[seat] = now
	if prio == 1: _chatter_last = now
	line_played.emit(seat, who, who + "/" + pick.get_file().get_basename(), s.get_length())

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not _announce_queue.is_empty():
		_announce_queue.sort_custom(func(a, b): return a[0] < b[0])
		if _announce_queue[0][0] <= now and not _voice.playing:
			var q: Array = _announce_queue.pop_front()
			_draining = true
			announce(q[1])
			_draining = false
	var i := 0
	while i < _say_queue.size():
		var q: Array = _say_queue[i]
		if q[0] <= now:
			_say_queue.remove_at(i)
			_draining = true
			say(q[1], q[2], q[3], q[4])
			_draining = false
		else:
			i += 1
