## Options > ACCESSIBILITY > COLOUR ASSIST: shapes that tell the three Clobberstones and the four seats apart without
## colour. Stones: Peak = a chevron over a dot, Ring = a ring, Star = a four-point star (the runes carved into them,
## StoneLook). Seats: P1 a circle, P2 a square, P3 a triangle, P4 a diamond. White, outlined in ink, so they read on
## any background; callers tint them (modulate). Textures are drawn once from distance functions and cached. View only.
class_name AssistMarks

const SIZE := 96   # texture px (drawn smaller: always crisp)
const INK := Color(0.05, 0.04, 0.08)
const STONE_SHAPES := ["chevron", "ring", "star"]
const SEAT_SHAPES := ["circle", "square", "triangle", "diamond"]
static var _cache := {}

static func on() -> bool:
	return GameConfig.assist()

## Stone g's symbol (0 Peak, 1 Ring, 2 Star).
static func stone_tex(g: int) -> Texture2D:
	return _tex(STONE_SHAPES[posmod(g, 3)])

## Seat p's shape (0..3).
static func seat_tex(p: int) -> Texture2D:
	return _tex(SEAT_SHAPES[clampi(p, 0, 3)])

static func _tex(shape: String) -> Texture2D:
	if _cache.has(shape): return _cache[shape]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var aa := 2.6 / SIZE   # (a pixel and a bit, in the -1..1 box)
	var ow := 0.15         # ink outline width
	for y in SIZE:
		for x in SIZE:
			var q := Vector2((x + 0.5) / SIZE * 2.0 - 1.0, 1.0 - (y + 0.5) / SIZE * 2.0)   # (y up)
			var d := _sdf(shape, q)
			var fill := clampf(0.5 - d / aa, 0.0, 1.0)
			var a := clampf(0.5 - (d - ow) / aa, 0.0, 1.0)
			var c := INK.lerp(Color.WHITE, fill)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache[shape] = t
	return t

## Signed distance (negative inside) to a shape in a -1..1 box, leaving room for the outline.
static func _sdf(shape: String, q: Vector2) -> float:
	match shape:
		"circle": return q.length() - 0.66
		"ring": return absf(q.length() - 0.56) - 0.17
		"square":
			var b := Vector2(absf(q.x), absf(q.y)) - Vector2(0.58, 0.58)
			return Vector2(maxf(b.x, 0.0), maxf(b.y, 0.0)).length() + minf(maxf(b.x, b.y), 0.0)
		"diamond": return _poly(q, [Vector2(0, 0.82), Vector2(0.82, 0), Vector2(0, -0.82), Vector2(-0.82, 0)])
		"triangle": return _poly(q, [Vector2(0, 0.8), Vector2(0.78, -0.58), Vector2(-0.78, -0.58)])
		"chevron":   # a peak over a dot (the Peak stone's rune)
			var v := minf(_seg(q, Vector2(-0.6, -0.12), Vector2(0, 0.5)), _seg(q, Vector2(0, 0.5), Vector2(0.6, -0.12))) - 0.17
			return minf(v, (q - Vector2(0, -0.56)).length() - 0.19)
		"star":
			var pts: Array = []
			for i in 8:
				var ang := PI / 2 + i * PI / 4
				pts.append(Vector2(cos(ang), sin(ang)) * (0.84 if i % 2 == 0 else 0.3))
			return _poly(q, pts)
	return 1.0

static func _seg(q: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var h := clampf((q - a).dot(ab) / ab.dot(ab), 0.0, 1.0)
	return (q - a - ab * h).length()

static func _poly(q: Vector2, pts: Array) -> float:
	var d := INF
	var inside := false
	var n := pts.size()
	for i in n:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		d = minf(d, _seg(q, a, b))
		if (a.y > q.y) != (b.y > q.y) and q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x: inside = not inside
	return -d if inside else d

## A billboard sprite showing tex at a fixed size on screen (px tall), drawn over everything (arena markers).
static func sprite(tex: Texture2D, px: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.fixed_size = true
	s.pixel_size = 0.0011 * px / SIZE   # (as the overhead tags: 0.0011 per label px)
	s.no_depth_test = true
	s.shaded = false
	s.render_priority = 11
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return s
