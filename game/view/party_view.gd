## Versus party modes in the arena (Sim.PARTY_*): King of the Hill's ring on the floor and Bomb Tag's lit bomb over
## its carrier's head, plus their sounds. View only: everything it shows is read from the SimState each frame.
class_name PartyView
extends Node3D

var main: Node = null
var ring: MeshInstance3D = null      # the hill: a gold ring, HILL_R across ...
var disc: MeshInstance3D = null      # ... over a faint disc
var bomb: Node3D = null             # the bomb the carrier holds up: the Bomb item's picture (as on the floor), or its mesh
var spark: MeshInstance3D = null     # its fuse
const BOMB_M := 0.95                 # the picture's height (m)
var last_spot := -1
var last_holder := -2
var last_blasts := 0

func _init(p_main: Node) -> void:
	main = p_main
	name = "PartyView"

func _build() -> void:
	ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	var r := Sim.HILL_R / 1000.0
	tor.inner_radius = r - 0.16; tor.outer_radius = r; tor.rings = 64; tor.ring_segments = 8
	ring.mesh = tor
	ring.material_override = _flat(Color(1, 0.85, 0.3, 0.9))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	disc = MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = r; cy.bottom_radius = r; cy.height = 0.02; cy.radial_segments = 48
	disc.mesh = cy
	disc.material_override = _flat(Color(1, 0.85, 0.3, 0.18))
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	var tex: Texture2D = main.call("_item_icon", Sim.IK_BOMB)
	if tex != null:
		var sp3 := Sprite3D.new()
		sp3.texture = tex
		sp3.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp3.pixel_size = BOMB_M / float(maxi(tex.get_height(), 1))
		bomb = sp3
	else:
		var mi := MeshInstance3D.new()
		var bm: Array = main.call("_item_mesh", Sim.IK_BOMB)
		mi.mesh = bm[0]
		mi.material_override = bm[1]
		bomb = mi
	add_child(bomb)
	spark = MeshInstance3D.new()
	var sp := SphereMesh.new(); sp.radius = 0.1; sp.height = 0.2
	spark.mesh = sp
	var sm := _flat(Color(1, 0.75, 0.25, 1.0))
	spark.material_override = sm
	bomb.add_child(spark)
	spark.position = Vector3(0.18, 0.5, 0) if tex != null else Vector3(0, 0.45, 0)

static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	return m

func update(s: SimState, fighter_views: Array, t: float, quiet: bool) -> void:
	if ring == null: _build()
	ring.visible = false
	disc.visible = false
	bomb.visible = false
	if s == null or not Sim.party_on(s) or s.round_over > 0:
		last_spot = -1
		last_holder = -2
		return
	var sfx: Variant = main.get("sfx")
	if s.party == Sim.PARTY_HILL: _hill(s, t, sfx, quiet)
	elif s.party == Sim.PARTY_BOMB: _bomb(s, fighter_views, t, sfx, quiet)

func _hill(s: SimState, t: float, sfx: Variant, quiet: bool) -> void:
	var h := Sim.hill_at(s)
	if int(h[1]) == Stage.NO_FLOOR: return
	var spot: int = s.pst[Sim.PST_SPOT]
	if last_spot >= 0 and spot != last_spot and sfx != null and not quiet: sfx.play("bell", -2.0, 0.0)
	last_spot = spot
	# its colour: gold when nobody's in it, the holder's colour when one side has it, red-hot when it's contested
	var col := Color(1, 0.85, 0.3)
	var side := -1
	var holder := -1
	var contested := false
	for p in mini(s.fighters.size(), 4):
		if not Sim.in_hill(s.fighters[p], h): continue
		var tm: int = s.fighters[p][D.F_TEAM]
		if side < 0:
			side = tm
			holder = p
		elif tm != side: contested = true
	if contested: col = Color(1, 0.3, 0.15).lerp(Color(1, 0.9, 0.6), 0.5 + 0.5 * sin(t * 14.0))
	elif holder >= 0: col = FighterView.player_color(holder).lerp(Color.WHITE, 0.25)
	var a := 0.9
	if s.pst[Sim.PST_TIMER] <= Sim.HILL_WARN: a = 0.35 + 0.6 * (0.5 + 0.5 * sin(t * 18.0))   # about to move: it blinks
	var pos := FighterView.sim_to_world(int(h[0]), int(h[1]), int(h[2]))
	ring.position = pos + Vector3(0, 0.07, 0)
	var k := 1.0 + 0.03 * sin(t * 5.0)
	ring.scale = Vector3(k, 0.12, k)
	(ring.material_override as StandardMaterial3D).albedo_color = Color(col, a)
	disc.position = pos + Vector3(0, 0.04, 0)
	(disc.material_override as StandardMaterial3D).albedo_color = Color(col, 0.16 + (0.1 if holder >= 0 and not contested else 0.0))
	ring.visible = true
	disc.visible = true

func _bomb(s: SimState, fighter_views: Array, t: float, sfx: Variant, quiet: bool) -> void:
	var hp := Sim.bomb_holder(s)
	var blasts: int = s.pst[Sim.PST_BLASTS]
	if hp >= 0 and hp != last_holder and sfx != null and not quiet: sfx.play("ignite", 0.0, 0.08)   # handed out / passed on
	last_holder = hp
	last_blasts = blasts
	if hp < 0 or hp >= fighter_views.size(): return
	var f: PackedInt32Array = s.fighters[hp]
	var fv: Node3D = fighter_views[hp]
	var hh: float = FighterDB.defs[f[D.F_CHAR]]["hurt_height"] / 1000.0
	var left: float = s.pst[Sim.PST_FUSE] / 60.0
	var rate := 6.0 if left > 5.0 else 18.0   # the last 5 s: it throbs
	bomb.visible = true
	bomb.position = fv.position + Vector3(0, hh + 0.35 + 0.08 * sin(t * 5.0), 0)   # held up overhead (under the name tag's arrow)
	if bomb is MeshInstance3D: bomb.rotation = Vector3(0.2 * sin(t * 2.0), t * 1.5, 0)
	var sc := (1.0 if bomb is Sprite3D else 1.5) + (0.15 * (0.5 + 0.5 * sin(t * rate)) if left <= 5.0 else 0.0)
	if bomb is Sprite3D: (bomb as Sprite3D).modulate = Color(1, 0.55, 0.45).lerp(Color.WHITE, 0.5 + 0.5 * sin(t * rate)) if left <= 5.0 else Color.WHITE
	bomb.scale = Vector3.ONE * sc
	spark.scale = Vector3.ONE * (0.7 + 0.6 * randf())
