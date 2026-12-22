extends Node
## Online play over ENet: host / join by IP, lobby roster + rules, round flow, and state
## replication. Every peer simulates its own player completely (movement, bleeding, damage
## taken) and streams its state ~20x/s; the others see it as a puppet Body. Shots are
## resolved on the shooter's machine against the puppets they see and sent straight to the
## victim's machine, which applies the damage and broadcasts the result. The host is only
## referee: roster, rules, scores, round timer, who wins.

const Body = preload("res://scripts/body.gd")
const Level = preload("res://scripts/level.gd")
const DEFAULT_PORT := 24565
const MAX_PLAYERS := 8
const INTERMISSION := 10.0
const GAMEOVER_TIME := 30.0
const STATE_HZ := 20.0

enum Phase { OFFLINE, LOBBY, PLAYING, INTERMISSION, GAMEOVER }

signal roster_changed
signal phase_changed
signal message(text: String)     # something the player should read (kicked, disconnected...)
signal left                      # the session ended; go back to the title screen

var main
var phase := Phase.OFFLINE
var active := false
var is_host := false
var my_id := 1
var my_name := "Player"
var names := {}                  # peer id -> display name
var rules := default_rules()
var scores := {}                 # peer id -> {k, d, tk, td, w}
var puppets := {}                # peer id -> Body
var round_no := 0
var round_time := 0.0
var inter_time := 0.0
var winners: Array = []
var standings: Array = []
var send_t := 0.0
var upnp_msg := ""
var upnp_obj: UPNP
var upnp_port := 0
var upnp_thread: Thread


static func default_rules() -> Dictionary:
	return {"rounds": 5, "time": 150, "kills": 15, "respawn": 5, "dmg": 1.0, "bleed": 3.0, "map": 0, "armor": 1}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)


# ------------------------------------------------------------------ connect
func host_game(port: int, pname: String, use_upnp: bool) -> int:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	active = true
	is_host = true
	my_id = 1
	my_name = pname
	names = {1: pname}
	rules = default_rules()
	scores = {1: _blank_score()}
	_set_phase(Phase.LOBBY)
	if use_upnp:
		upnp_msg = "UPnP: looking for your router..."
		upnp_port = port
		upnp_thread = Thread.new()
		upnp_thread.start(_upnp_job.bind(port))
	roster_changed.emit()
	return OK


var join_error := ""


# Cleans up what people paste into the IP box: spaces, "ip:port", "udp://", trailing slashes, hostnames.
func normalize_address(raw: String, default_port: int) -> Dictionary:
	var a := raw.strip_edges().replace(" ", "")
	for pre in ["udp://", "http://", "https://"]:
		if a.begins_with(pre):
			a = a.substr(pre.length())
	a = a.rstrip("/")
	var port := default_port
	if a.begins_with("["):  # [ipv6]:port
		var close := a.find("]")
		if close > 0:
			if a.length() > close + 2 and a[close + 1] == ":":
				port = int(a.substr(close + 2))
			a = a.substr(1, close - 1)
	elif a.count(":") == 1:
		var parts := a.split(":")
		a = parts[0]
		port = int(parts[1])
	if a == "":
		return {"error": "Type the host's IP address first."}
	if not a.is_valid_ip_address():
		var r := IP.resolve_hostname(a, IP.TYPE_ANY)
		if r == "":
			return {"error": "'%s' is not a valid IP address or hostname." % a}
		a = r
	if port < 1 or port > 65535:
		return {"error": "Port %d is not valid (1-65535)." % port}
	return {"ip": a, "port": port}


func join_game(ip: String, port: int, pname: String) -> int:
	join_error = ""
	var addr := normalize_address(ip, port)
	if addr.has("error"):
		join_error = addr.error
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(addr.ip, addr.port)
	if err != OK:
		join_error = "Could not open a connection to %s:%d (error %d)." % [addr.ip, addr.port, err]
		return err
	multiplayer.multiplayer_peer = peer
	active = true
	is_host = false
	my_name = pname
	names = {}
	return OK


func leave(reason: String = "") -> void:
	_close_upnp()
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for id in puppets.keys():
		_remove_puppet(id)
	var was := active
	active = false
	is_host = false
	names.clear()
	scores.clear()
	phase = Phase.OFFLINE
	if was:
		if reason != "":
			message.emit(reason)
		left.emit()


func _on_connected() -> void:
	my_id = multiplayer.get_unique_id()
	c_hello.rpc_id(1, my_name)


func _on_failed() -> void:
	leave("Could not connect. Check the IP, the port (UDP %d) and that the host is running." % DEFAULT_PORT)


func _on_server_gone() -> void:
	leave("The host closed the game.")


func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	if phase != Phase.LOBBY or names.size() >= MAX_PLAYERS:
		s_kick.rpc_id(id, "A game is already in progress." if phase != Phase.LOBBY else "The lobby is full.")
		get_tree().create_timer(0.4).timeout.connect(func():
			if multiplayer.multiplayer_peer != null and id in multiplayer.get_peers():
				multiplayer.multiplayer_peer.disconnect_peer(id))


func _on_peer_disconnected(id: int) -> void:
	if not is_host:
		return
	if names.has(id):
		names.erase(id)
		scores.erase(id)
		_remove_puppet(id)
		_broadcast_roster()
		if phase == Phase.PLAYING:
			s_scores.rpc(scores)
			s_scores(scores)


# -------------------------------------------------------------------- roster
func _blank_score() -> Dictionary:
	return {"k": 0, "d": 0, "tk": 0, "td": 0, "w": 0}


func _unique_name(n: String) -> String:
	n = n.strip_edges()
	if n == "":
		n = "Player"
	var base := n
	var i := 2
	while n in names.values():
		n = "%s %d" % [base, i]
		i += 1
	return n


func _broadcast_roster() -> void:
	s_roster.rpc(names, rules, phase)
	roster_changed.emit()


func set_rule(key: String, value) -> void:
	if not is_host or phase != Phase.LOBBY:
		return
	rules[key] = value
	_broadcast_roster()


@rpc("any_peer", "call_remote", "reliable")
func c_hello(pname: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	names[id] = _unique_name(pname)
	scores[id] = _blank_score()
	_broadcast_roster()


@rpc("authority", "call_remote", "reliable")
func s_roster(n: Dictionary, r: Dictionary, ph: int) -> void:
	names = n
	rules = r
	if phase == Phase.OFFLINE:
		_set_phase(Phase.LOBBY)
	for id in puppets.keys():
		if not names.has(id):
			_remove_puppet(id)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func s_kick(msg: String) -> void:
	leave(msg)


# ----------------------------------------------------------------- game flow
func _set_phase(p: Phase) -> void:
	phase = p
	phase_changed.emit()


func host_start_game() -> void:
	if not is_host or phase != Phase.LOBBY:
		return
	for id in names:
		scores[id] = _blank_score()
	round_no = 0
	var ids: Array = names.keys()
	s_start_game.rpc(rules, names, ids)
	s_start_game(rules, names, ids)
	_host_begin_round()


@rpc("authority", "call_remote", "reliable")
func s_start_game(r: Dictionary, n: Dictionary, ids: Array) -> void:
	rules = r
	names = n
	for id in ids:
		scores[id] = _blank_score()
	for id in puppets.keys():
		_remove_puppet(id)
	for id in ids:
		if id != my_id:
			_add_puppet(id)
	main.on_game_start()
	_set_phase(Phase.PLAYING)


func _spawn_list(map_i: int = -1) -> Array:
	var l: Array = Level.bot_spawns(map_i)
	l.append(Level.player_spawn(map_i))
	return l


func _spawn_yaw(pos: Vector3) -> float:
	var f := (Vector3(0, 0, 0) - pos)
	f.y = 0.0
	f = f.normalized()
	return atan2(-f.x, -f.z)


func _host_begin_round() -> void:
	round_no += 1
	var map_i: int = (round_no - 1) % Level.map_count() if int(rules.map) == 0 else int(rules.map) - 1
	var sp := _spawn_list(map_i)
	sp.shuffle()
	var assign := {}
	var i := 0
	for id in names:
		var pos: Vector3 = sp[i % sp.size()]
		assign[id] = [pos, _spawn_yaw(pos)]
		i += 1
	s_round_start.rpc(round_no, float(rules.time), assign, map_i)
	s_round_start(round_no, float(rules.time), assign, map_i)


@rpc("authority", "call_remote", "reliable")
func s_round_start(n: int, secs: float, assign: Dictionary, map_i: int) -> void:
	main.load_map(map_i)
	round_no = n
	round_time = secs
	winners = []
	for id in scores:
		scores[id].k = 0
		scores[id].d = 0
	for id in puppets:
		(puppets[id] as Node).call("reset_state")
	_set_phase(Phase.PLAYING)
	var mine: Array = assign.get(my_id, [Level.player_spawn(), 0.0])
	main.on_round_start(mine[0], mine[1])


func pick_spawn() -> Array:
	# farthest from every other living player
	var best: Vector3 = Level.player_spawn()
	var best_d := -1.0
	for sp in _spawn_list():
		var dmin := 1e9
		for id in puppets:
			var pb = puppets[id]
			if not pb.dead:
				dmin = minf(dmin, (pb.global_position - sp).length())
		if dmin > best_d:
			best_d = dmin
			best = sp
	return [best, _spawn_yaw(best)]


func _host_end_round() -> void:
	var best_k := -1
	var best_d := 1 << 30
	for id in scores:
		var sc: Dictionary = scores[id]
		if sc.k > best_k or (sc.k == best_k and sc.d < best_d):
			best_k = sc.k
			best_d = sc.d
	var w: Array = []
	if best_k > 0:
		for id in scores:
			var sc: Dictionary = scores[id]
			if sc.k == best_k and sc.d == best_d:
				w.append(id)
				sc.w += 1
	var last := round_no >= int(rules.rounds)
	s_round_end.rpc(w, scores, last)
	s_round_end(w, scores, last)


@rpc("authority", "call_remote", "reliable")
func s_round_end(w: Array, sc: Dictionary, last: bool) -> void:
	winners = w
	scores = sc
	inter_time = INTERMISSION
	_set_phase(Phase.INTERMISSION)
	main.on_round_end()


func _host_game_over() -> void:
	var st: Array = []
	for id in scores:
		var sc: Dictionary = scores[id]
		st.append([id, sc.w, sc.tk, sc.td])
	st.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and a[2] > b[2]))
	s_game_over.rpc(st)
	s_game_over(st)


@rpc("authority", "call_remote", "reliable")
func s_game_over(st: Array) -> void:
	standings = st
	inter_time = GAMEOVER_TIME
	_set_phase(Phase.GAMEOVER)


func _host_to_lobby() -> void:
	s_to_lobby.rpc()
	s_to_lobby()


@rpc("authority", "call_remote", "reliable")
func s_to_lobby() -> void:
	for id in puppets.keys():
		_remove_puppet(id)
	for id in scores:
		scores[id] = _blank_score()
	_set_phase(Phase.LOBBY)
	main.on_return_to_lobby()
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func s_scores(sc: Dictionary) -> void:
	scores = sc


@rpc("authority", "call_remote", "reliable")
func s_kill(killer: int, victim: int) -> void:
	main.add_feed_text(_n(killer) + " eliminated " + _n(victim) if killer > 0 and killer != victim else _n(victim) + " bled out", Color(1.0, 0.8, 0.5))


func _n(id: int) -> String:
	return String(names.get(id, "?"))


func name_of(id: int) -> String:
	return _n(id)


@rpc("any_peer", "call_remote", "reliable")
func h_died(victim: int, killer: int) -> void:
	if not is_host or phase != Phase.PLAYING:
		return
	_host_record_death(victim, killer)


func _host_record_death(victim: int, killer: int) -> void:
	if not scores.has(victim):
		return
	scores[victim].d += 1
	scores[victim].td += 1
	if killer > 0 and killer != victim and scores.has(killer):
		scores[killer].k += 1
		scores[killer].tk += 1
	s_scores.rpc(scores)
	s_kill.rpc(killer, victim)
	s_kill(killer, victim)
	var limit := int(rules.kills)
	if limit > 0 and killer > 0 and scores.has(killer) and scores[killer].k >= limit:
		_host_end_round()


func report_local_death() -> void:
	var killer: int = main.player.last_attacker
	if is_host:
		if phase == Phase.PLAYING:
			_host_record_death(my_id, killer)
	else:
		h_died.rpc_id(1, my_id, killer)


# ----------------------------------------------------------------- replication
func _add_puppet(id: int) -> void:
	var b = main.make_puppet(id)
	puppets[id] = b


func _remove_puppet(id: int) -> void:
	if puppets.has(id):
		if is_instance_valid(puppets[id]):
			(puppets[id] as Node).queue_free()
		puppets.erase(id)


func _physics_process(dt: float) -> void:
	if not active:
		return
	if phase == Phase.PLAYING:
		round_time = maxf(0.0, round_time - dt)
	elif phase == Phase.INTERMISSION or phase == Phase.GAMEOVER:
		inter_time = maxf(0.0, inter_time - dt)
	if phase >= Phase.PLAYING:
		send_t += dt
		if send_t >= 1.0 / STATE_HZ:
			send_t = 0.0
			u_state.rpc(_local_state())
	if is_host:
		match phase:
			Phase.PLAYING:
				if round_time <= 0.0:
					_host_end_round()
			Phase.INTERMISSION:
				if inter_time <= 0.0:
					if round_no >= int(rules.rounds):
						_host_game_over()
					else:
						_host_begin_round()
			Phase.GAMEOVER:
				if inter_time <= 0.0:
					_host_to_lobby()


func _local_state() -> Array:
	var p = main.player
	var fl := 0
	if p.crouching: fl |= 1
	if p.dead: fl |= 2
	if p.unconscious: fl |= 4
	if p.bandaging: fl |= 8
	if p.reload_t > 0.0: fl |= 16
	if p.left_handed: fl |= 32
	if p.is_on_floor(): fl |= 64
	if p.bleed_rate() > 0.0 and not p.dead: fl |= 128
	if p.armor > 0.0: fl |= 256
	var h := PackedFloat32Array()
	for pn in Body.PART_ORDER:
		h.append(float(p.hp[pn]))
	return [p.global_position, p.velocity, p.rotation.y, p.look_pitch, fl, p.weapon, h, p.blood, p.ads]


@rpc("any_peer", "call_remote", "unreliable_ordered")
func u_state(st: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not puppets.has(id) or st.size() < 9:
		return
	(puppets[id] as Node).call("puppet_apply", st)


# ----------------------------------------------------------------------- combat
func send_smoke(pos: Vector3) -> void:
	if active:
		a_smoke.rpc(pos)


@rpc("any_peer", "call_remote", "reliable")
func a_smoke(pos: Vector3) -> void:
	main.spawn_smoke(pos)


func send_shot(muzzle: Vector3, end: Vector3, weapon: int) -> void:
	if active and phase == Phase.PLAYING:
		a_shot.rpc(my_id, muzzle, end, weapon)


@rpc("any_peer", "call_remote", "unreliable")
func a_shot(shooter: int, muzzle: Vector3, end: Vector3, weapon: int) -> void:
	main.net_shot_fx(shooter, muzzle, end, weapon)


func send_hit(victim: int, info: Dictionary, mult: float, dir: Vector3) -> void:
	if active and phase == Phase.PLAYING:
		c_take_hit.rpc_id(victim, my_id, info, mult, dir)


@rpc("any_peer", "call_remote", "reliable")
func c_take_hit(shooter: int, info: Dictionary, mult: float, dir: Vector3) -> void:
	if phase != Phase.PLAYING:
		return
	main.net_take_hit(shooter, info, mult, dir)


func send_result(shooter: int, info: Dictionary, res: Dictionary, mult: float, dir: Vector3) -> void:
	a_hit_result.rpc(shooter, my_id, info, res, mult, dir)
	a_hit_result(shooter, my_id, info, res, mult, dir)


@rpc("any_peer", "call_remote", "reliable")
func a_hit_result(shooter: int, victim: int, info: Dictionary, res: Dictionary, mult: float, dir: Vector3) -> void:
	main.net_present_hit(shooter, victim, info, res, mult, dir)


# ------------------------------------------------------------------------ UPnP
func _upnp_job(port: int) -> void:
	var up := UPNP.new()
	var msg := ""
	var err := up.discover(2000, 2, "InternetGatewayDevice")
	if err != UPNP.UPNP_RESULT_SUCCESS or up.get_gateway() == null or not up.get_gateway().is_valid_gateway():
		msg = "UPnP: no router answered. Forward UDP port %d to this PC yourself." % port
	else:
		var r := up.add_port_mapping(port, port, "LimbShot3D", "UDP", 0)
		if r != UPNP.UPNP_RESULT_SUCCESS:
			msg = "UPnP: the router refused the port mapping. Forward UDP port %d yourself." % port
		else:
			upnp_obj = up
			msg = "UPnP: port %d opened. Public address: %s" % [port, up.query_external_address()]
	call_deferred("_set_upnp_msg", msg)


func _set_upnp_msg(m: String) -> void:
	upnp_msg = m
	roster_changed.emit()


func _close_upnp() -> void:
	if upnp_thread != null:
		upnp_thread.wait_to_finish()
		upnp_thread = null
	if upnp_obj != null:
		upnp_obj.delete_port_mapping(upnp_port, "UDP")
		upnp_obj = null
	upnp_msg = ""


func _exit_tree() -> void:
	_close_upnp()
