extends SceneTree
## Renders bots in different injury states for visual checking.
const Body = preload("res://scripts/body.gd")
var main
var frames := 0
var bots := []

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(_dt: float) -> bool:
	frames += 1
	var p = main.player
	if frames == 5:
		main.round_delay = 999.0
		p.global_position = Vector3(24.0, 0.05, 12.0)
		p.look_yaw = 0.0
		p.look_pitch = -0.05
		var states := ["crouch", "leg", "legs", "arm", "ok", "down"]
		for i in states.size():
			var e = load("res://scripts/enemy.gd").new()
			e.position = Vector3(19.0 + i * 2.2, 0.05, 6.0)
			e.body_color = Color(0.5, 0.25, 0.15)
			main.add_child(e)
			e.rotation.y = 0.0
			e.target = null
			e.set_zone_overlay(true)
			bots.append(e)
			main.enemies.append(e)
	if frames == 8:
		bots[0].crouching = true
		var R := {"part": "x", "zone": Body.ZONE_RED}
		bots[1].take_hit({"part": "leg_a", "zone": 0}, 1.3, Vector3.FORWARD)
		bots[2].take_hit({"part": "leg_a", "zone": 0}, 1.3, Vector3.FORWARD)
		bots[2].take_hit({"part": "leg_b", "zone": 0}, 1.3, Vector3.FORWARD)
		bots[3].take_hit({"part": "arm_main", "zone": 0}, 1.3, Vector3.FORWARD)
		bots[4].take_hit({"part": "arm_main", "zone": 0}, 1.3, Vector3.FORWARD)
		bots[4].take_hit({"part": "arm_off", "zone": 0}, 1.3, Vector3.FORWARD)
		bots[5].take_hit({"part": "torso", "zone": 0}, 1.3, Vector3.FORWARD)
	if frames == 8:
		for e in bots:
			e.aim_dir = Vector3(0, 0, 1)   # face the player
			e.rotation.y = PI
	if frames in [90, 91] or (frames > 95 and frames < 140):
		for e in bots:
			e.aim_dir = (p.eye_pos() - e.eye_pos()).normalized() if frames < 95 else Vector3(1, 0, 0)
	if frames == 95:
		root.get_texture().get_image().save_png("/tmp/lineup.png")
		# second view: from the side, overlay off
		main.show_zones = false
		for e in bots: e.set_zone_overlay(false)
		for e in bots:
			e.aim_dir = Vector3(1, 0, 0)
			e.rotation.y = -PI / 2.0
	if frames == 140:
		root.get_texture().get_image().save_png("/tmp/lineup_side.png")
	return frames >= 145
