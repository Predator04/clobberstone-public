extends SceneTree
## Holds N megabytes of the graphics card's memory for S seconds and does nothing else: an experiment's stand-in
## for "another program has filled the card" (tools/vram_watch.py reads what that does to the game).
## usage: godot --path . --resolution 320x180 --script res://tests/vram_hog.gd -- <MB> <seconds>
var keep := []

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var mb := int(a[0]) if a.size() > 0 else 512
	var secs := float(a[1]) if a.size() > 1 else 30.0
	Engine.max_fps = 10
	var img := Image.create(4096, 4096, false, Image.FORMAT_RGBA8)   # 64 MB each on the card
	img.fill(Color(0.2, 0.4, 0.6))
	for i in int(mb / 64.0):
		var t := ImageTexture.create_from_image(img)
		keep.append(t)
		var r := TextureRect.new()   # (drawn, tiny, so the driver has to keep every one of them)
		r.texture = t
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.size = Vector2(8, 8)
		r.position = Vector2(8 * (i % 40), 8 * (i / 40))
		root.add_child(r)
	print("holding %d MB (video memory in use by this process: %d MB)" % [keep.size() * 64, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576])
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(secs * 1000.0): await process_frame
	quit()
