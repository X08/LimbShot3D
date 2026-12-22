extends SceneTree
var main
var f := 0
var LV = load("res://scripts/level.gd")
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func shot(n: String) -> void:
	root.get_texture().get_image().save_png("/tmp/%s.png" % n)
func key(code: int) -> void:
	for d in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = d
		Input.parse_input_event(e)
func view(pos: Vector3, at: Vector3) -> void:
	var c = main.attract.cam
	c.current = true
	c.global_position = pos
	c.look_at(at)
func _process(_dt: float) -> bool:
	f += 1
	match f:
		40: shot("v_splash")
		41: key(KEY_SPACE)
		45: shot("v_menu")
		46: main.menu.open_setup()
		50:
			shot("v_setup")
			main.menu.tabs.current_tab = 1
		54:
			shot("v_setup2")
			main.menu.close_silent()
			main.load_map(2)
			main.attract.set_physics_process(false)
			main.title.root_ctrl.visible = false
			main.menu.root_ctrl.visible = false
			for i in main.attract.bots.size():
				main.attract.bots[i].global_position = LV.bot_spawns()[i]
			view(Vector3(0, 13, 33), Vector3(0, 0, 4))
		62:
			shot("v_alley_over")
			view(Vector3(1.0, 1.7, 27), Vector3(0, 2.2, 0))
		68:
			shot("v_alley_street")
			view(Vector3(22, 1.7, -1), Vector3(17, 2.0, 14))
		74:
			shot("v_alley_ramp")
			main.net.host_game(24599, "Host", false)
		90: shot("v_lobby")
		92:
			main.net.leave()
		96:
			main.title.root_ctrl.visible = false
			main.menu._on_start()
		100:
			main.player.spawn_prot = 0.0
			main.player.bleed_damage = 100.0
			main.player.use_bandage()
			main.player.look_pitch = -0.4
		112: shot("v_bandage_start")
		150: shot("v_bandage_mid")
		151: quit()
	return false
