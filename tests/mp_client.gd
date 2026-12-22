extends SceneTree
var main
var f := 0
var state := 0
var round_seen := 0
var was_dead := false
var deaths := 0
var respawned := 0
var t_state := 0
func say(s: String) -> void:
	print("[CLIENT f=%d] %s" % [f, s])
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func place() -> void:
	main.player.global_position = Vector3(-8, 0.05, 15)
	main.player.velocity = Vector3.ZERO
func _process(_dt: float) -> bool:
	f += 1
	var net = main.net
	var p = main.player
	match state:
		0:
			if f == 30:
				main.settings.port = 24999
				main.settings.ip = "127.0.0.1"
				main.settings.name = "Clienty"
				main.start_joining()
				state = 1
		1:
			if net.phase == net.Phase.LOBBY:
				say("in lobby: names=%s rules=%s lobby_visible=%s" % [str(net.names), str(net.rules), main.lobby.root_ctrl.visible])
				state = 2
		2:
			if net.phase == net.Phase.PLAYING and not p.locked:
				say("playing, mode=%s puppets=%d" % [main.mode, net.puppets.size()])
				round_seen = net.round_no
				place()
				state = 3
		3:
			if net.round_no != round_seen and net.phase == net.Phase.PLAYING:
				round_seen = net.round_no
				place()
				say("round %d" % round_seen)
			if p.dead and not was_dead:
				was_dead = true
				deaths += 1
				say("I died (#%d). ragdoll=%s cam_zoom=%.2f respawn_t=%.1f last_attacker=%d" % [deaths, p.rag_full, p.death_zoom, main.respawn_t, p.last_attacker])
			if was_dead and p.dead and f % 60 == 0:
				say("dead... respawn_t=%.1f cam_zoom=%.2f cam_dist_from_torso=%.2f" % [main.respawn_t, p.death_zoom, p.cam.global_position.distance_to(p.pnodes["torso"].global_position)])
			if was_dead and not p.dead:
				was_dead = false
				respawned += 1
				place()
				say("respawned (#%d) hp=%s rag=%s" % [respawned, str(p.hp), p.rag_full])
			if net.phase == net.Phase.LOBBY:
				say("back in lobby. deaths=%d respawns=%d lobby_visible=%s" % [deaths, respawned, main.lobby.root_ctrl.visible])
				state = 4
				t_state = f
		4:
			if f - t_state > 100:
				say("DONE")
				quit()
	if f > 20000:
		say("TIMEOUT")
		quit()
	return false
