extends SceneTree
## xvfb-run godot --path . --rendering-driver opengl3 --fixed-fps 60 --script res://tests/ui_shots.gd
var main
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func shot(n: String) -> void:
	root.get_texture().get_image().save_png("/tmp/%s.png" % n)
func _process(_dt: float) -> bool:
	f += 1
	var net = main.net
	var p = main.player
	match f:
		20: shot("ui_title")
		25:
			main.settings.port = 25001
			main.settings.name = "ExOAte"
			main.start_hosting()
		60: shot("ui_lobby")
		65:
			net.set_rule("rounds", 5)
			net.set_rule("respawn", 5)
			net.host_start_game()
		150:
			var ep: Vector3 = p.eye_pos()
			p.last_attacker = 1
			p.take_hit({"part": "head", "seg": "head", "zone": 0, "helmet": false, "pos": ep, "t": 1.0, "n": 0.0}, 1.0, Vector3(0, 0, -1))
		230: shot("ui_deathcam")
		231:
			var e := InputEventKey.new()
			e.physical_keycode = KEY_TAB
			e.keycode = KEY_TAB
			e.pressed = true
			Input.parse_input_event(e)
		240:
			shot("ui_scoreboard")
			quit()
	return false
