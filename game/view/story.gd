## Arcade story beats (data/story.json): each fighter's opening (why they're after the Sun Idol, shown before the
## first Arcade fight), their rival (who turns up in the last free-for-all) and the line they say to them.
## Words only: nothing here reaches the simulation.
class_name Story

const PATH := "res://data/story.json"
static var _data := {}
static var _loaded := false

static func of(id: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary: _data = d
	var e: Variant = _data.get(id, {})
	return e if e is Dictionary else {}

static func opening(id: String) -> String:
	return str(of(id).get("opening", ""))

static func rival(id: String) -> String:
	return str(of(id).get("rival", ""))

static func line(id: String) -> String:
	return str(of(id).get("line", ""))
