extends SceneTree
var main
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt: float) -> bool:
	f += 1
	if f == 20:
		root.get_texture().get_image().save_png("/tmp/ver_title.png")
		main.title.root_ctrl.visible = false
		main.menu._on_start()
	if f == 40:
		root.get_texture().get_image().save_png("/tmp/ver_hud.png")
		quit()
	return false
