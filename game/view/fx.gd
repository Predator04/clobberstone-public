## Visual-only effects: hit sparks, shockwave rings, flashes, camera shake, Power Change auras.
## Never affects the simulation; safe to skip, duplicate or drop during rollbacks.
class_name Fx
extends Node3D

var shake := 0.0
var _spark_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _pool: Array = []        # reusable burst nodes

func _ready() -> void:
	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.vertex_color_use_as_albedo = true
	_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.8))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_spark_mat.albedo_texture = gt
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

## A hit landed at pos. power ~ damage dealt (0..300).
func impact(pos: Vector3, power: float, color := Color(1.0, 0.85, 0.5)) -> void:
	var k := clampf(power / 100.0, 0.25, 2.5)
	var fk := GameConfig.flash_k()   # (REDUCE FLASHING: a softer ring and light pop)
	shake = maxf(shake, 0.05 + 0.12 * k)
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	# sparks
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(10 + 14 * k)
	p.lifetime = 0.35 + 0.15 * k
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0 * k + 2.0
	p.initial_velocity_max = 7.0 * k + 4.0
	p.gravity = Vector3(0, -9.8, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(color.r, color.g * 0.6, color.b * 0.2, 0))
	p.color = color
	p.color_ramp = grad
	var qm := QuadMesh.new()
	qm.size = Vector2(0.14, 0.14) * (0.8 + 0.3 * k)
	qm.material = _spark_mat
	p.mesh = qm
	root.add_child(p)
	p.emitting = true
	# shockwave ring facing the camera
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.9
	tor.outer_radius = 1.0
	tor.rings = 32
	ring.mesh = tor
	var rm := _ring_mat.duplicate() as StandardMaterial3D
	rm.albedo_color = Color(color, color.a * (1.0 if fk >= 1.0 else 0.5))
	ring.material_override = rm
	ring.rotation.x = PI / 2
	ring.scale = Vector3.ONE * 0.2
	root.add_child(ring)
	# brief light pop
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 3.0 * k * fk
	light.omni_range = 3.0 + 2.0 * k
	root.add_child(light)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * (0.7 + 0.6 * k), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rm, "albedo_color:a", 0.0, 0.22)
	tw.tween_property(light, "light_energy", 0.0, 0.18)
	tw.chain().tween_interval(0.6)
	tw.chain().tween_callback(root.queue_free)

## Big burst for Power Change, explosions and fusions.
func burst(pos: Vector3, color: Color, size := 2.0) -> void:
	shake = maxf(shake, 0.35)
	var fk := GameConfig.flash_k()   # (REDUCE FLASHING: a fainter bubble, a much dimmer light, swelling and fading slower)
	var calm := fk < 1.0
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var sph := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sph.mesh = sm
	var m := _ring_mat.duplicate() as StandardMaterial3D
	m.albedo_color = Color(color.r, color.g, color.b, 0.55 * (0.45 if calm else 1.0))
	sph.material_override = m
	sph.scale = Vector3.ONE * 0.3
	root.add_child(sph)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 8.0 * fk
	light.omni_range = 6.0 * size
	root.add_child(light)
	var tw := create_tween().set_parallel(true)
	var slow := 1.8 if calm else 1.0
	tw.tween_property(sph, "scale", Vector3.ONE * size, 0.35 * slow).set_trans(Tween.TRANS_EXPO if not calm else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45 * slow)
	tw.tween_property(light, "light_energy", 0.0, 0.5 * slow)
	tw.chain().tween_callback(root.queue_free)

func shake_offset(delta: float) -> Vector3:
	shake = maxf(shake - delta * 1.6, 0.0)
	if shake <= 0.0: return Vector3.ZERO
	return Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * 0.5
