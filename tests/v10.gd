extends SceneTree
var main
var f := 0
var LV = load("res://scripts/level.gd")
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func say(s: String) -> void:
	print("V ", s)
func shot(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png("/tmp/%s.png" % n)
func key(code: int) -> void:
	for d in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = d
		Input.parse_input_event(e)
var reached := {}
func _process(_dt: float) -> bool:
	f += 1
	match f:
		60:
			say("mode=%s bots=%d splash=%s" % [main.mode, main.attract.bots.size(), main.title.splash.visible])
			shot("v_splash_a")
		90: shot("v_splash_b")
		400: shot("v_attract_1")
		700: shot("v_attract_2")
		1500:
			var dead: int = main.attract.bots.filter(func(b): return b.dead).size()
			say("attract map=%s decals=%d dead_now=%d" % [LV.map_name(LV.map_idx), main.decals.size(), dead])
			shot("v_attract_3")
			key(KEY_SPACE)
		1510: shot("v_menu")
		1520: main.menu.open_setup()
		1530:
			shot("v_setup")
			main.menu.tabs.current_tab = 1
		1540:
			shot("v_setup2")
			main.settings.map = 3
			main.settings.bots = 4
			main.settings.difficulty = 2
			main.menu._on_start()
		1600:
			say("sp mode=%s phase=%s round=%d map=%s bots=%d player_visible=%s skill=%d" % [main.mode, main.sp_phase, main.round_no, LV.map_name(LV.map_idx), main.enemies.size(), main.player.visible, main.enemies[0].skill])
			shot("v_alley_spawn")
			main.player.invincible = true
		2200:
			var hi := 0.0
			for e in main.enemies:
				hi = maxf(hi, e.global_position.y)
			say("bot positions: %s" % str(main.enemies.map(func(e): return e.global_position.snapped(Vector3.ONE * 0.1))))
			main.player.global_position = Vector3(10, 3.3, 14)
		2900:
			say("player upstairs at %s; bots: %s" % [str(main.player.global_position.snapped(Vector3.ONE * 0.1)), str(main.enemies.filter(func(e): return not e.dead).map(func(e): return e.global_position.snapped(Vector3.ONE * 0.1)))])
			for e in main.enemies.duplicate():
				if not e.dead:
					e.set_meta("by_player", true)
					e.die()
		2910:
			say("kills you=%d bots=%d" % [main.sp_k, main.sp_bk])
			main.sp_k = 15
		2920:
			say("phase=%s result=%s wins=%s" % [main.sp_phase, main.sp_result, str(main.sp_wins)])
			shot("v_roundover")
		3600:
			say("after break: phase=%s round=%d" % [main.sp_phase, main.round_no])
			main.round_no = 5
			main._end_round()
		4210:
			say("phase=%s (expect over)" % main.sp_phase)
			shot("v_gameover")
		6050:
			say("after game over: mode=%s menu_open=%s attract=%s" % [main.mode, main.menu.is_open(), main.attract.running])
			main.menu.close_silent()
			main.load_map(2)
			var c = main.attract.cam
			c.current = true
		6060:
			main.attract.stop()
			main.attract.running = false
			var c2 = main.attract.cam
			c2.current = true
			c2.global_position = Vector3(0, 11, 30)
			c2.look_at(Vector3(0, 1, 0))
			main.title.root_ctrl.visible = false
			main.attract.set_physics_process(false)
		6064: shot("v_alley_over")
		6065:
			quit()
	return false
