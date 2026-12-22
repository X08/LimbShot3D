extends SceneTree
## xvfb-run godot --path . --rendering-driver opengl3 --fixed-fps 60 --script res://tests/features2.gd
var main
var p
var f := 0
var bot

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func shot(n: String) -> void:
	root.get_texture().get_image().save_png("/tmp/%s.png" % n)

func _process(_dt: float) -> bool:
	f += 1
	p = main.player
	if p == null: return false
	match f:
		5:
			main.round_delay = 0.01
		30:
			print("bots: ", main.enemies.size(), " sfx pool: ", main.sfx.pool.size())
			main.settings.left = true
			main.apply_settings()
			print("left_handed=", p.left_handed, " muzzle x rel cam: ", p.cam.global_transform.affine_inverse() * p.muzzle_world())
			bot = main.enemies[0]
			# place bot in front, wounded and bleeding
			bot.global_position = p.global_position + Vector3(0, 0, -6)
			bot.target = null
			bot.set_physics_process(false)
			bot.hp["leg_a"] = 0.0
			bot.hp["arm_off"] = 0.0
			bot.blood = 55.0
			bot.bleed_damage = 120.0
			bot._refresh_colors()
		60:
			print("bleed rate ", bot.bleed_rate(), " blood ", bot.blood, " ghost ", bot.hb_ghost, " vis ", main.enemy_visible.get(bot))
			shot("f2_left_bars")
		61:
			main.settings.dmg_out = 0.1
			var info: Dictionary = bot.ray_hit(bot.eye_pos() + Vector3(0, -0.5, 3), Vector3(0, 0, -1), 20.0)
			print("hit info empty? ", info.is_empty())
			if not info.is_empty():
				var hp0: float = bot.hp[info.part]
				main._resolve_hit(p, bot, info, 1.0, Vector3(0, 0, -1))
				print("dmg_out 0.1 -> part ", info.part, " lost ", hp0 - bot.hp[info.part])
			main.settings.dmg_out = 1.0
			key_esc()
		70:
			print("feed entries: ", main.feed.size())
			for fe in main.feed:
				var line := ""
				for sg in fe.segs: line += sg[0]
				print("  FEED ", line)
			print("menu open ", main.menu.is_open(), " hand_opt ", main.menu.w.hand.w.selected, " bars ", main.menu.w.bars.w.button_pressed)
			shot("f2_menu")
			main.menu.w.bleed.w.value = 3.0
			print("bleed_scale ", preload("res://scripts/body.gd").bleed_scale)
			print("save then quit")
			main.save_settings()
			quit()
	return false

func key_esc() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_ESCAPE
	e.keycode = KEY_ESCAPE
	e.pressed = true
	Input.parse_input_event(e)
