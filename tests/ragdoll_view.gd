extends SceneTree
## xvfb-run godot --path . --rendering-driver opengl3 --fixed-fps 60 --script res://tests/ragdoll_view.gd
const B = preload("res://scripts/body.gd")
const Level = preload("res://scripts/level.gd")
var f := 0
var bodies := []
var cam: Camera3D
func _initialize() -> void:
	var lv = Level.new()
	root.add_child(lv)
	lv.build()
	cam = Camera3D.new()
	cam.position = Vector3(0, 2.0, 27.0)
	cam.fov = 60
	root.add_child(cam)
	cam.make_current()
	for i in 4:
		var b = B.new()
		b.position = Vector3(-3.6 + i * 2.4, 0.05, 23.0)
		b.rotation.y = PI + 0.15 * (i - 1.5)
		b.aim_dir = Vector3(0, 0, -1)
		root.add_child(b)
		bodies.append(b)
func _process(_dt: float) -> bool:
	f += 1
	match f:
		3:
			bodies[0].hp["arm_main"] = 0.0
			bodies[0].hp["arm_off"] = 0.0
			bodies[1].hp["leg_a"] = 0.0
			bodies[1].hp["arm_off"] = 0.0
			bodies[2].last_hit_dir = Vector3(0, 0, -1)
			bodies[2].last_hit_seg = "torso"
			bodies[2].last_hit_pos = Vector3(1.2, 1.2, 23.0)
			bodies[2].hp["torso"] = 0.0
			bodies[2].die()
			bodies[3].last_hit_dir = Vector3(0.5, 0, 1).normalized()
			bodies[3].last_hit_seg = "head"
			bodies[3].last_hit_pos = Vector3(3.6, 1.65, 23.0)
			bodies[3].hp["head"] = 0.0
			bodies[3].die()
		40:
			root.get_texture().get_image().save_png("/tmp/rag1.png")
		140:
			root.get_texture().get_image().save_png("/tmp/rag2.png")
			quit()
	return false
