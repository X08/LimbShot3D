extends SceneTree
## xvfb-run godot --path . --rendering-driver opengl3 --fixed-fps 60 --script res://tests/integration.gd
var main
var frames := 0

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(_dt: float) -> bool:
	frames += 1
	var p = main.player
	if p == null: return false
	# auto-aim at the nearest living bot and shoot it
	var best = null
	var bd := 1e9
	for e in main.enemies:
		if is_instance_valid(e) and not e.dead:
			var d: float = e.global_position.distance_to(p.global_position)
			if d < bd: bd = d; best = e
	if best != null and frames > 120 and frames < 900:
		var tp: Vector3 = (best.pnodes["torso"] as Node3D).global_position
		var v: Vector3 = tp - p.eye_pos()
		p.look_yaw = atan2(-v.x, -v.z)
		p.look_pitch = asin(v.y / v.length())
		if frames % 6 == 0: p.try_fire()
	if frames in [200, 330, 500, 700]:
		root.get_texture().get_image().save_png("/tmp/g_%d.png" % frames)
	if frames % 100 == 0:
		print("f=%d round=%d alive=%d kills=%d blood=%.0f hp=%s dead=%s" % [frames, main.round_no, main.alive_count(), main.kills, p.blood, str(p.hp), p.dead])
	return frames >= 800
