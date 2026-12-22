extends RigidBody3D
## Thrown smoke grenade: bounces around, then pops after the fuse and asks main for a cloud.

signal popped(pos: Vector3)

var fuse := 1.7


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	mass = 0.4
	continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.35
	pm.friction = 0.9
	physics_material_override = pm
	linear_damp = 0.25
	angular_damp = 1.0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.07
	cs.shape = sh
	add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.05
	cm.height = 0.16
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.5, 0.42)
	mi.material_override = m
	add_child(mi)


func _physics_process(dt: float) -> void:
	fuse -= dt
	if fuse <= 0.0:
		popped.emit(global_position)
		queue_free()
