extends SceneTree
var main
var f := 0
var ys := []
var steps := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
func shot(n: String) -> void:
	root.get_texture().get_image().save_png("/tmp/%s.png" % n)
func _process(_dt: float) -> bool:
	f += 1
	var p = main.player
	match f:
		10:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			p.look_pitch = -1.25
		30: shot("bv_down_head")
		31:
			main.settings.cam = 1
			main.apply_settings()
		50: shot("bv_down_chest")
		51:
			main.settings.cam = 0
			main.apply_settings()
			p.look_pitch = -0.1
			p.hp["leg_a"] = 0.0
			p._refresh_colors()
			p.stepped.connect(func(_w): steps += 1)
			key(KEY_W, true)
		60: pass
	if f > 70 and f < 190:
		ys.append(p.cam.global_position.y)
	if f == 120: shot("bv_hop")
	if f == 190:
		var lo: float = ys.min()
		var hi: float = ys.max()
		print("HOP cam y range %.3f..%.3f (%.2f m of hop), steps=%d speed=%.2f legs_ok=%d" % [lo, hi, hi - lo, steps, p.hspeed(), p.legs_ok()])
		quit()
	return false
