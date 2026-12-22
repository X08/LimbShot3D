extends SceneTree
## xvfb-run godot --path . --rendering-driver opengl3 --fixed-fps 60 --script res://tests/features.gd
const B = preload("res://scripts/body.gd")
var main
var p
var f := 0
var jump_max := 0.0
var t_before := 0.0
var step := ""

func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func mouse(btn: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = btn
	e.pressed = down
	e.position = Vector2(640, 360)
	Input.parse_input_event(e)

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(_dt: float) -> bool:
	f += 1
	p = main.player
	if p == null: return false
	match f:
		5:
			main.round_delay = 999.0
			print("mouse captured: ", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "  on floor: ", p.is_on_floor())
			key(KEY_SPACE, true)
		6, 7, 8, 9, 10, 15, 20, 25, 30, 35, 40, 45:
			jump_max = maxf(jump_max, p.global_position.y)
		50:
			key(KEY_SPACE, false)
			print("JUMP  peak height %.2f m (expect ~0.9)" % jump_max)
			key(KEY_CTRL, true); key(KEY_CTRL, false)
		70:
			print("CROUCH crouching=%s amt=%.2f head_y=%.2f (standing ~1.65)" % [p.crouching, p.crouch_amt, p.eye_pos().y])
			mouse(MOUSE_BUTTON_RIGHT, true)
		90:
			print("ADS   ads=%.2f fov=%.1f (base %.1f) spread=%.2f" % [p.ads, p.cam.fov, p.base_fov, p.spread_deg()])
			root.get_texture().get_image().save_png("/tmp/f_ads_crouch.png")
			mouse(MOUSE_BUTTON_RIGHT, false)
			key(KEY_CTRL, true); key(KEY_CTRL, false)   # stand up again
		110:
			print("STAND crouching=%s amt=%.2f ads=%.2f fov=%.1f" % [p.crouching, p.crouch_amt, p.ads, p.cam.fov])
			t_before = p.t
			key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
		113:
			print("MENU  open=%s paused=%s mouse_visible=%s" % [main.menu.is_open(), paused, Input.mouse_mode == Input.MOUSE_MODE_VISIBLE])
		140:
			print("MENU  player time advanced while paused: %.3f (expect 0)" % (p.t - t_before))
			main.menu.w.sens.w.value = 2.0
			main.menu.w.fov.w.value = 95.0
			main.menu.w.inv.w.button_pressed = true
			root.get_texture().get_image().save_png("/tmp/f_menu.png")
		145:
			print("MENU  sens=%.2f fov=%.0f cam.fov=%.0f invincible=%s" % [p.sens_mult, p.base_fov, p.cam.fov, p.invincible])
			key(KEY_ESCAPE, true); key(KEY_ESCAPE, false)
		150:
			print("MENU  closed=%s paused=%s captured=%s" % [not main.menu.is_open(), paused, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED])
			p.spawn_prot = 0.0; p.armor = 0.0
			p.take_hit({"part": "torso", "zone": 0}, 1.3, Vector3.FORWARD)
			print("INVINC dead=%s torso=%.0f (expect alive, 100)" % [p.dead, p.hp["torso"]])
			main.menu.w.inv.w.button_pressed = false
			p.take_hit({"part": "leg_a", "zone": 0}, 1.3, Vector3.FORWARD)
			p.take_hit({"part": "torso", "zone": 0}, 1.3, Vector3.FORWARD)
			print("DEAD  dead=%s" % p.dead)
			main.round_delay = 1.0
			main.round_no = 3
		170:
			main.restart_round()
		171, 172:
			pass
		180:
			print("RESTART dead=%s blood=%.0f legs_ok=%d pos=%s round_no=%d" % [p.dead, p.blood, p.legs_ok(), str(p.global_position), main.round_no])
		330:
			print("RESTART round respawned: round_no=%d bots alive=%d (expect 3, 4)" % [main.round_no, main.alive_count()])
			# crouched player vs bots view
			p.crouching = true
		380:
			root.get_texture().get_image().save_png("/tmp/f_round.png")
	return f >= 385
