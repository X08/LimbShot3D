extends SceneTree
## Two-process multiplayer test. Run the host and the client at the same time:
##   godot --headless --fixed-fps 60 --path . --script res://tests/mp_host.gd &
##   godot --headless --fixed-fps 60 --path . --script res://tests/mp_client.gd
var main
var f := 0
var state := 0
var round_seen := 0
var was_dead := false
var kills_seen := 0
var t_state := 0
func say(s: String) -> void:
	print("[HOST f=%d] %s" % [f, s])
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func place() -> void:
	main.player.global_position = Vector3(-8, 0.05, 25)
	main.player.velocity = Vector3.ZERO
func _process(_dt: float) -> bool:
	f += 1
	var net = main.net
	var p = main.player
	match state:
		0:
			if f == 5:
				main.settings.port = 24999
				main.settings.name = "Hosty"
				main.start_hosting()
				say("hosting, phase=%d" % net.phase)
				state = 1
		1:
			if net.names.size() == 2:
				say("lobby roster: %s" % str(net.names))
				net.set_rule("rounds", 2)
				net.set_rule("time", 25)
				net.set_rule("kills", 2)
				net.set_rule("respawn", 3)
				net.host_start_game()
				state = 2
		2:
			if net.phase == net.Phase.PLAYING and not p.locked:
				say("round %d started, locked=%s mode=%s" % [net.round_no, p.locked, main.mode])
				round_seen = net.round_no
				place()
				t_state = f
				state = 3
		3:
			# let the client appear, then shoot it
			if f - t_state > 90 and net.puppets.size() == 1:
				var pb = net.puppets.values()[0]
				if pb.dead:
					pass
				elif net.phase == net.Phase.PLAYING:
					var tp: Vector3 = pb.pnodes["torso"].global_position
					var dir: Vector3 = (tp - p.eye_pos()).normalized()
					p.look_yaw = atan2(-dir.x, -dir.z)
					p.look_pitch = asin(dir.y)
					p.rotation.y = p.look_yaw
					p.aim_dir = dir
					p.fire_cd = 0.0
					p.ammo[0] = 30
					p.try_fire()
			if net.round_no != round_seen and net.phase == net.Phase.PLAYING:
				round_seen = net.round_no
				place()
				t_state = f
				say("new round %d, scores %s" % [round_seen, str(net.scores)])
			if f % 120 == 0 and net.puppets.size() == 1:
				var pb = net.puppets.values()[0]
				say("phase=%d t=%.0f puppet dead=%s hp_torso=%.0f blood=%.0f feed=%d scores=%s" % [net.phase, net.round_time, pb.dead, pb.hp["torso"], pb.blood, main.feed.size(), str(net.scores)])
			if net.phase == net.Phase.INTERMISSION and f % 60 == 0:
				say("intermission winners=%s inter=%.1f" % [str(net.winners), net.inter_time])
			if net.phase == net.Phase.GAMEOVER and f % 120 == 0:
				say("GAMEOVER standings=%s" % str(net.standings))
			if net.phase == net.Phase.LOBBY and f > t_state + 200:
				say("back in LOBBY, rules=%s  mode=%s  puppets=%d" % [str(net.rules), main.mode, net.puppets.size()])
				state = 4
				t_state = f
		4:
			if f - t_state > 120:
				say("DONE")
				quit()
	if f > 20000:
		say("TIMEOUT")
		quit()
	return false
