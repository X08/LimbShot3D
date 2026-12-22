extends SceneTree
var main
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt: float) -> bool:
	f += 1
	var p = main.player
	if f == 30:
		p.take_hit({"part": "head", "seg": "head", "zone": 0, "helmet": false}, 1.0, Vector3(0, 0, -1))
	if f == 60:
		print("DEAD cull_mask=", p.cam.cull_mask, " dead=", p.dead)
	if f == 61:
		main.restart_round()
	if f == 100:
		print("RESPAWN cull_mask=", p.cam.cull_mask, " expect ", 0xFFFFF ^ 4, " dead=", p.dead, " lid=", main.lid)
		root.get_texture().get_image().save_png("/tmp/respawn.png")
		quit()
	return false
