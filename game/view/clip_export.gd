class_name ClipExport
## Theater's EXPORT VIDEO: a replay (a saved 10 s clip, or any short one) rendered to a video file anyone can
## post. Godot's Movie Maker does the work (the docs' own pattern: --write-movie works in exported projects, started
## as a second copy): the copy starts with --write-movie <file>.ogv (Theora + Vorbis; ~11 MB for 10 s at the
## [editor] movie_writer quality in project.godot; plays in browsers and VLC) and, should a build lack the OGV
## writer, again as .avi (Motion JPEG, ~75 MB / 10 s, plays everywhere). The copy plays the replay once with
## --theater-video (view/replay_director.gd: HUD on, no Theater bar, the game's name in a corner) and quits. It
## renders frame by frame, so its window may run slower than real time; the file still plays at full speed.

const DIR := "user://clips"
const FPS := 30
const SIZE := "1280x720"
const MAX_TICKS := 60 * 60   # longer replays aren't offered (a minute of 720p Motion JPEG is already ~150 MB)

## Can this Theater row be exported? (head: ReplayStore's header)
static func offer(head: Dictionary) -> bool:
	return int(head.get("ticks", 0)) > 0 and int(head.get("ticks", 0)) <= MAX_TICKS

static func clips_dir() -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	return ProjectSettings.globalize_path(DIR)

## The second copy's command line (after the executable).
static func args_for(replay_path: String, stage: int, out_file: String) -> PackedStringArray:
	var a := PackedStringArray()
	if OS.has_feature("editor"): a.append_array(["--path", ProjectSettings.globalize_path("res://")])   # (run from the editor binary)
	a.append_array(["--write-movie", out_file, "--fixed-fps", str(FPS), "--resolution", SIZE, "--windowed",
		"--", "--local", "--training", "--theater=" + replay_path, "--theater-video", "--stage=%d" % stage, "--p1=0", "--p2=1"])
	return a

## Start the export (OGV first). Returns {pid, out}; pid <= 0 if the second copy couldn't start.
static func start(replay_path: String, stage: int, ext := "ogv") -> Dictionary:
	var out := clips_dir().path_join("clobberstone_%s.%s" % [Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_"), ext])
	var pid := OS.create_process(OS.get_executable_path(), args_for(replay_path, stage, out))
	return {"pid": pid, "out": out}

## Start it and follow it: done(path) when the video is written ("" if neither format came out). From a Node in
## the tree (its timers do the polling).
static func export_video(host: Node, replay_path: String, stage: int, done: Callable) -> bool:
	var job := start(replay_path, stage)
	if int(job["pid"]) <= 0: return false
	_follow(host, job, replay_path, stage, done, false)
	return true

static func _follow(host: Node, job: Dictionary, replay_path: String, stage: int, done: Callable, retried: bool) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree(): return
	if OS.is_process_running(int(job["pid"])):
		host.get_tree().create_timer(0.5, true, false, true).timeout.connect(func(): _follow(host, job, replay_path, stage, done, retried))
		return
	var out: String = job["out"]
	var ok := false
	if FileAccess.file_exists(out):   # (its size, without reading ~75 MB in)
		var vf := FileAccess.open(out, FileAccess.READ)
		ok = vf != null and vf.get_length() > 100000
		if vf != null: vf.close()
	if ok:
		done.call(out)
	elif not retried:
		var job2 := start(replay_path, stage, "avi")
		if int(job2["pid"]) <= 0:
			done.call("")
			return
		_follow(host, job2, replay_path, stage, done, true)
	else:
		done.call("")

## True in the copy that's rendering a video.
static func rendering() -> bool:
	return "--theater-video" in OS.get_cmdline_user_args()
