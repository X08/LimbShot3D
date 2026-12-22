extends SceneTree
## LIMB_SKIP_SETUP unset: the setup screen must show first, pause the game, and Start must begin with N bots.
var main
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt: float) -> bool:
	f += 1
	match f:
		10:
			print("SETUP open=%s paused=%s started=%s title=%s" % [main.menu.is_open(), paused, main.started, main.menu.title.text])
			root.get_texture().get_image().save_png("/tmp/f3_setup.png")
			main.menu.w.bots.w.value = 6
			main.menu.w.escalate.w.button_pressed = false
			main.menu.start_btn.pressed.emit()
		12:
			print("START started=%s paused=%s bots_setting=%d" % [main.started, paused, main.settings.bots])
			main.round_delay = 0.01
		60:
			print("BOTS alive=%d (expect 6)" % main.alive_count())
			var e = main.enemies[0]
			var pl = main.player
			e.global_position = pl.global_position + Vector3(0, 0, -6)
			e.set_physics_process(false)
			var info: Dictionary = e.ray_hit(e.eye_pos() + Vector3(0, -0.45, 3), Vector3(0, 0, -1), 20.0)
			if not info.is_empty():
				main._resolve_hit(pl, e, info, 1.0, Vector3(0, 0, -1))
				main._resolve_hit(pl, e, info, 1.0, Vector3(0, 0, -1))
		70:
			root.get_texture().get_image().save_png("/tmp/f3_feed.png")
			for fe in main.feed:
				var line := ""
				for sg in fe.segs: line += sg[0]
				print("FEED ", line)
			quit()
	return false
