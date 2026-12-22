extends Node3D
## A smoke cloud: a cluster of soft grey spheres that grows, holds, then fades. Lasts 15 s.
## Smoke hides you from bots (see Enemy._ray_clear); it does not stop bullets.

const LIFE := 15.0
const GROW := 1.6
const FADE := 3.0
const RADIUS := 3.6

var age := 0.0
var puffs: Array = []
var mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("smoke")
	mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.72, 0.74, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_receive_shadows = true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 14:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := rng.randf_range(1.5, 2.2)
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 16
		sm.rings = 8
		mi.mesh = sm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var off := Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(0.0, 1.8), rng.randf_range(-1.6, 1.6))
		mi.position = off + Vector3(0, 1.2, 0)
		add_child(mi)
		puffs.append([mi, off])


func _process(dt: float) -> void:
	age += dt
	if age >= LIFE:
		queue_free()
		return
	var g := smoothstep(0.0, GROW, age)
	for pf in puffs:
		var mi: MeshInstance3D = pf[0]
		mi.scale = Vector3.ONE * (0.15 + 0.85 * g)
		mi.position = (pf[1] as Vector3) * g + Vector3(0, 1.2 * g + 0.3, 0)
	var a := 0.5 * clampf((LIFE - age) / FADE, 0.0, 1.0)
	mat.albedo_color.a = a


func is_active() -> bool:
	return age > 0.4 and age < LIFE - 1.0


## Does the segment from a to b pass through the dense part of the cloud?
func blocks(a: Vector3, b: Vector3) -> bool:
	if not is_active():
		return false
	var c := global_position + Vector3(0, 1.3, 0)
	var r := RADIUS * smoothstep(0.0, GROW, age) * 0.85
	var d := b - a
	var l2 := d.length_squared()
	if l2 < 0.0001:
		return false
	var t := clampf((c - a).dot(d) / l2, 0.0, 1.0)
	var closest := a + d * t
	var dist := closest.distance_to(c)
	if dist >= r:
		return false
	var chord := 2.0 * sqrt(maxf(0.0, r * r - dist * dist))
	return chord > 1.2
