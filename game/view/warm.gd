## Loads what a fight is about to need on a background thread, so the first K.O. picture, the first Clobber Mode
## cut-in and the winner's art don't stop the fight for 40 ms while a file is read (measured: the "[slow]" lines main.gd
## prints). The game's own load() calls stay as they are: once a file is in here, load() finds it already loaded.
##   Warm.fight(ids)  the fighters in this match: their cut-in and splash art, the announcer's pictures
##   Warm.poll()      every frame (main.gd): collects what has finished; costs nothing when there is nothing waiting
class_name Warm

const CALLOUTS := ["n1", "n2", "n3", "go", "ready", "fight", "ko", "timeup", "draw", "gameover", "matchpoint", "sudden",
	"final", "round2", "round3", "round4", "round5", "clobber", "wins", "challenger", "continue", "paused"]

static var _pending: Array[String] = []
static var _kept := {}   # path -> Resource (held, so a later load() is instant)

static func request(paths: Array) -> void:
	if DisplayServer.get_name() == "headless": return
	for p in paths:
		var path := str(p)
		if _kept.has(path) or _pending.has(path) or not ResourceLoader.exists(path): continue
		if ResourceLoader.has_cached(path):
			_kept[path] = load(path)
			continue
		if ResourceLoader.load_threaded_request(path) == OK: _pending.append(path)

static func poll() -> void:
	var i := 0
	while i < _pending.size():
		var st := ResourceLoader.load_threaded_get_status(_pending[i])
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			i += 1
			continue
		if st == ResourceLoader.THREAD_LOAD_LOADED: _kept[_pending[i]] = ResourceLoader.load_threaded_get(_pending[i])
		_pending.remove_at(i)

## Everything still loading, finished now (tests; a screenshot that must not catch a half-loaded screen).
static func finish() -> void:
	for p in _pending:
		if ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: _kept[p] = ResourceLoader.load_threaded_get(p)
	_pending.clear()

static func fight(ids: Array) -> void:
	var paths := []
	for c in CALLOUTS: paths.append("res://assets/ui/callouts/%s.png" % c)
	paths.append(PauseScreen.ART_DIR + "bg_comic.png")
	for id in ids:
		for kind in ["cutin", "splash"]: paths.append("res://assets/ui/fighters/%s_%s.png" % [id, kind])
	request(paths)
	# the matches' art from two fights ago is let go (the last fight's stays: a rematch reuses it)
	if _kept.size() > 120:
		for k in _kept.keys():
			if not paths.has(k): _kept.erase(k)
