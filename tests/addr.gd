extends SceneTree
func _initialize() -> void:
	var N = load("res://scripts/net.gd").new()
	for t in ["1.2.3.4", " 1.2.3.4 ", "1.2.3.4:5000", "udp://1.2.3.4:24565/", "", "bad ip!!", "1.2.3.4:99999", "localhost"]:
		print("ADDR '", t, "' -> ", N.normalize_address(t, 24565))
	var err: int = N.join_game("127.0.0.1", 24565, "x")
	print("JOIN ", err, " ", N.join_error)
	quit()
