extends SceneTree
var main
var f := 0
var n := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt: float) -> bool:
	f += 1
	var p = main.player
	if f == 5:
		print("STEPS clips loaded: ", main.sfx.steps.size())
		p.stepped.connect(func(_w): n += 1)
	if f > 10 and f < 130:
		p.velocity = Vector3(0, 0, -5)
		p.walk_phase += 0.5
		p._check_step()
		if f % 20 == 0:
			main.sfx.step(p.global_position, 0.0)
	if f == 130:
		print("STEPS emitted while running ~2s with fixed-input: ", n)
		quit()
	return false
