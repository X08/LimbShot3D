extends Node3D
## Round manager + hitscan resolver + screen effects.

const Body = preload("res://scripts/body.gd")
const Player = preload("res://scripts/player.gd")
const Enemy = preload("res://scripts/enemy.gd")
const Level = preload("res://scripts/level.gd")
const Smoke = preload("res://scripts/smoke.gd")
const Grenade = preload("res://scripts/grenade.gd")
const Hud = preload("res://scripts/hud.gd")
const BLOOD_SHADER := preload("res://shaders/bloodloss.gdshader")
const Menu = preload("res://scripts/menu.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Net = preload("res://scripts/net.gd")
const Title = preload("res://scripts/title.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Attract = preload("res://scripts/attract.gd")
const RESPAWN_TIME := 5.0
const SETTINGS_PATH := "user://limbshot3d_settings.cfg"

const MAX_DECALS := 150

var player
var enemies: Array = []
var level
var round_no := 0
var round_delay := 2.5
var kills := 0
var show_zones := true
var settings := {"sens": 1.0, "fov": 72.0, "vol": 0.8, "left": false, "bars": true,
	"bots": 3, "escalate": false, "feed": true, "name": "Player", "ip": "", "port": 24565, "upnp": false,
	"dmg_out": 1.0, "dmg_in": 1.0, "bleed": 3.0, "cam": 0, "map": 0, "armor": true,
	"difficulty": 1, "rounds": 5, "killlimit": 15, "roundtime": 150}
var menu
var sfx
var enemy_visible := {}
var feed: Array = []          # hit feed entries: {segs: [[text, color]], t}
var started := false
var mode := "title"            # "title", "sp" or "mp"
var net
var title
var lobby
var respawn_t := -1.0
var attract
var player_layer := 1
# singleplayer match, same structure as online: N rounds, each ends at the kill limit or the timer
var sp_phase := "wait"       # wait, play, inter, over
var sp_time := 0.0
var sp_k := 0                # your kills this round
var sp_bk := 0               # bot kills this round
var sp_wins := [0, 0]        # round wins: you, bots
var sp_total := [0, 0]       # kills over the whole game: you, bots
var sp_result := ""

const FEED_MAX := 9
const FEED_LIFE := 7.0

var fx_rect: ColorRect
var fx_mat: ShaderMaterial
var hud
var lid := 0.0
var blink_t := 0.0
var clock := 0.0

var hit_t := 0.0
var hit_text_t := 0.0
var hit_text := ""
var hit_col := Color.WHITE
var hurt_t := 0.0
var decals: Array = []
var drip_t := 0.0


func _ready() -> void:
	randomize()
	load_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	level = Level.new()
	add_child(level)
	level.build()

	sfx = Sfx.new()
	add_child(sfx)
	player = Player.new()
	player.position = Level.player_spawn()
	add_child(player)
	player_layer = player.collision_layer
	player.fired.connect(_on_fired)
	player.smoke_thrown.connect(_on_smoke_thrown)
	player.reload_started.connect(_on_reload)
	player.stepped.connect(_on_step)
	apply_settings()

	var fx_layer := CanvasLayer.new()
	fx_layer.layer = 4
	add_child(fx_layer)
	fx_rect = ColorRect.new()
	fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_mat = ShaderMaterial.new()
	fx_mat.shader = BLOOD_SHADER
	fx_rect.material = fx_mat
	fx_layer.add_child(fx_rect)
	fx_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_rect.visible = false
	var lids = Hud.new()
	lids.main = self
	lids.mode = "lids"
	fx_layer.add_child(lids)

	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 6
	add_child(ui_layer)
	hud = Hud.new()
	hud.main = self
	ui_layer.add_child(hud)

	menu = Menu.new()
	menu.main = self
	add_child(menu)
	net = Net.new()
	net.main = self
	net.name = "Net"
	add_child(net)
	net.message.connect(func(t: String): title.show_message(t))
	net.left.connect(_on_net_left)
	net.phase_changed.connect(_on_phase_changed)
	net.roster_changed.connect(func(): lobby.refresh())
	title = Title.new()
	title.main = self
	add_child(title)
	title.sync_from_settings()
	lobby = Lobby.new()
	lobby.main = self
	add_child(lobby)
	player.died.connect(_on_player_died)
	if OS.has_environment("LIMB_SKIP_SETUP"):
		started = true            # test runs go straight into the game
		mode = "sp"
		title.root_ctrl.visible = false
	hud.visible = mode != "title"
	player.locked = mode == "title"
	attract = Attract.new()
	attract.main = self
	add_child(attract)
	if mode == "title":
		attract.start()
		title.show_splash()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func others() -> Array:
	var out: Array = []
	if mode == "title":
		for b in attract.bots:
			if is_instance_valid(b):
				out.append(b)
	elif mode == "mp":
		for id in net.puppets:
			if is_instance_valid(net.puppets[id]):
				out.append(net.puppets[id])
	else:
		for e in enemies:
			if is_instance_valid(e):
				out.append(e)
	return out


func actors() -> Array:
	var out: Array = [] if mode == "title" else [player]
	out.append_array(others())
	return out


func online() -> bool:
	return mode == "mp"


## True while a round is actually being played (not on the title, in the lobby or between rounds).
func gameplay_active() -> bool:
	if mode == "sp":
		return started
	if mode == "mp":
		return net.phase == Net.Phase.PLAYING or net.phase == Net.Phase.INTERMISSION or net.phase == Net.Phase.GAMEOVER
	return false


func alive_count() -> int:
	var n := 0
	for e in enemies:
		if is_instance_valid(e) and not e.dead:
			n += 1
	return n


# ---------------------------------------------------------------------- input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not menu_open() and gameplay_active():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if not (event is InputEventKey) or not event.pressed or event.echo or not gameplay_active():
		return
	match event.physical_keycode:
		KEY_R:
			if not player.dead:
				player.start_reload()
		KEY_Q: player.use_bandage()
		KEY_G: player.throw_smoke()
		KEY_1: player.switch_weapon(0)
		KEY_2: player.switch_weapon(1)
		KEY_Z:
			show_zones = not show_zones
			for e in others():
				e.set_zone_overlay(show_zones)


# ------------------------------------------------------------------- settings
func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		settings.sens = clampf(float(cf.get_value("input", "sens", 1.0)), 0.1, 3.0)
		settings.fov = clampf(float(cf.get_value("video", "fov", 72.0)), 50.0, 110.0)
		settings.vol = clampf(float(cf.get_value("audio", "vol", 0.8)), 0.0, 1.0)
		settings.left = bool(cf.get_value("input", "left", false))
		settings.cam = clampi(int(cf.get_value("input", "cam", 0)), 0, 1)
		settings.map = clampi(int(cf.get_value("game", "map", 0)), 0, Level.map_count())
		settings.armor = bool(cf.get_value("game", "armor", true))
		settings.difficulty = clampi(int(cf.get_value("game", "difficulty", 1)), 0, 2)
		settings.rounds = clampi(int(cf.get_value("game", "rounds", 5)), 1, 20)
		settings.killlimit = clampi(int(cf.get_value("game", "killlimit", 15)), 1, 50)
		settings.roundtime = clampi(int(cf.get_value("game", "roundtime", 150)), 30, 600)
		settings.bars = bool(cf.get_value("video", "bars", true))
		settings.feed = bool(cf.get_value("video", "feed", true))
		settings.bots = clampi(int(cf.get_value("game", "bots", 3)), 1, 12)
		settings.escalate = bool(cf.get_value("game", "escalate", false))
		settings.name = str(cf.get_value("net", "name", "Player"))
		settings.ip = str(cf.get_value("net", "ip", ""))
		settings.port = int(cf.get_value("net", "port", 24565))
		settings.upnp = bool(cf.get_value("net", "upnp", false))


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("input", "sens", settings.sens)
	cf.set_value("video", "fov", settings.fov)
	cf.set_value("audio", "vol", settings.vol)
	cf.set_value("input", "left", settings.left)
	cf.set_value("input", "cam", settings.cam)
	cf.set_value("game", "map", settings.map)
	cf.set_value("game", "armor", settings.armor)
	for k in ["difficulty", "rounds", "killlimit", "roundtime"]:
		cf.set_value("game", k, settings[k])
	cf.set_value("video", "bars", settings.bars)
	cf.set_value("video", "feed", settings.feed)
	cf.set_value("game", "bots", settings.bots)
	cf.set_value("game", "escalate", settings.escalate)
	cf.set_value("net", "name", settings.name)
	cf.set_value("net", "ip", settings.ip)
	cf.set_value("net", "port", settings.port)
	cf.set_value("net", "upnp", settings.upnp)
	cf.save(SETTINGS_PATH)


func apply_settings() -> void:
	player.sens_mult = settings.sens
	player.base_fov = settings.fov
	player.left_handed = settings.left
	player.cam_style = int(settings.cam)
	Body.bleed_scale = float(net.rules.bleed) if (net != null and mode == "mp") else float(settings.bleed)
	Body.armor_on = bool(int(net.rules.armor)) if (net != null and mode == "mp") else bool(settings.armor)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(settings.vol, 0.0001)))
	if player.cam != null:
		player.cam.fov = player.base_fov   # visible immediately, even while paused


func menu_open() -> bool:
	return menu != null and menu.is_open()


## Wipe the bots and the decals, reset the player, and start the current round over.
func restart_round() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	for d in decals:
		if is_instance_valid(d):
			d.queue_free()
	decals.clear()
	player.global_position = Level.player_spawn()
	player.reset_state()
	player.locked = false
	round_no = maxi(round_no - 1, 0)
	round_delay = 1.0
	sp_phase = "wait"
	respawn_t = -1.0
	feed.clear()
	hurt_t = 0.0
	hit_t = 0.0
	hit_text_t = 0.0
	lid = 0.0
	enemy_visible.clear()


# --------------------------------------------------------------------- rounds
func _physics_process(dt: float) -> void:
	clock += dt
	hit_t = maxf(0.0, hit_t - dt)
	hit_text_t = maxf(0.0, hit_text_t - dt)
	hurt_t = maxf(0.0, hurt_t - dt)
	for fe in feed:
		fe.t += dt
	while not feed.is_empty() and feed[0].t > FEED_LIFE:
		feed.pop_front()
	for e in enemies.duplicate():
		if is_instance_valid(e) and e.dead and e.dead_time > 12.0:
			enemies.erase(e)
			e.queue_free()
	_update_visibility()
	_update_respawn(dt)
	if mode == "sp" and started:
		_update_match(dt)
	# bleeding people leave drops on the floor
	drip_t -= dt
	if drip_t <= 0.0:
		drip_t = 0.5
		for a in actors():
			if not a.dead and a.bleed_rate() > 0.3:
				_spawn_decal(a.global_position + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2)),
					Vector3.UP, Color(0.45, 0.02, 0.02), 0.12)


## Which bots the player can see right now (camera-to-bot ray against the world), for health bars.
func _update_visibility() -> void:
	enemy_visible.clear()
	if player.cam == null:
		return
	var space := get_world_3d().direct_space_state
	var from: Vector3 = player.cam.global_position
	for e in others():
		if e.dead:
			continue
		var to: Vector3 = e.eye_pos() + Vector3(0, 0.3, 0)
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		enemy_visible[e] = space.intersect_ray(q).is_empty()


## A fresh singleplayer game from round 1.
func start_match() -> void:
	sp_wins = [0, 0]
	sp_total = [0, 0]
	kills = 0
	restart_round()
	round_no = 0
	round_delay = 0.5


func _update_match(dt: float) -> void:
	match sp_phase:
		"wait":
			round_delay -= dt
			if round_delay <= 0.0:
				_begin_round()
		"play":
			sp_time -= dt
			_respawn_bots()
			var limit := int(settings.killlimit)
			if sp_time <= 0.0 or sp_k >= limit or sp_bk >= limit:
				_end_round()
		"inter":
			round_delay -= dt
			if round_delay <= 0.0:
				if round_no >= int(settings.rounds):
					sp_phase = "over"
					round_delay = Net.GAMEOVER_TIME
				else:
					_begin_round()
		"over":
			round_delay -= dt
			if round_delay <= 0.0:
				to_title()
				menu.open_setup()


func bot_target_count() -> int:
	var n := int(settings.bots)
	if settings.escalate:
		n += round_no - 1
	return clampi(n, 1, 16)


func _begin_round() -> void:
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	round_no += 1
	# map rotation: a new map every round, or the fixed choice
	var i: int = (round_no - 1) % Level.map_count() if int(settings.map) == 0 else int(settings.map) - 1
	if i != Level.map_idx:
		load_map(i)
		add_feed_text("Map: %s" % Level.map_name(i), Color(0.7, 0.9, 1.0))
	for d in decals:
		if is_instance_valid(d):
			d.queue_free()
	decals.clear()
	player.global_position = Level.player_spawn()
	player.reset_state()
	player.look_yaw = 0.0
	player.rotation.y = 0.0
	player.locked = false
	respawn_t = -1.0
	sp_k = 0
	sp_bk = 0
	sp_time = float(settings.roundtime)
	sp_phase = "play"
	var spawns: Array = Level.bot_spawns()
	spawns.shuffle()
	for k in bot_target_count():
		var pos: Vector3 = spawns[k % spawns.size()]
		if k >= spawns.size():
			pos += Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))
		_add_enemy(pos)


func _end_round() -> void:
	sp_phase = "inter"
	round_delay = Net.INTERMISSION
	if sp_k > sp_bk:
		sp_wins[0] += 1
		sp_result = "You win the round"
	elif sp_bk > sp_k:
		sp_wins[1] += 1
		sp_result = "Bots win the round"
	else:
		sp_result = "Draw"
	player.locked = true
	for e in enemies:
		if is_instance_valid(e):
			e.process_mode = Node.PROCESS_MODE_DISABLED


## Dead bots come back after the same delay as online players.
func _respawn_bots() -> void:
	for e in enemies.duplicate():
		if is_instance_valid(e) and e.dead and e.dead_time > RESPAWN_TIME and not e.has_meta("replaced"):
			e.set_meta("replaced", true)
			_add_enemy(_far_spawn([player]))


func _far_spawn(from: Array) -> Vector3:
	var spawns: Array = Level.bot_spawns()
	spawns.append(Level.player_spawn())
	spawns.shuffle()
	var best: Vector3 = spawns[0]
	var best_d := -1.0
	for sp in spawns:
		var dmin := 1e9
		for a in from:
			if not a.dead:
				dmin = minf(dmin, (a.global_position - sp).length())
		if dmin > best_d:
			best_d = dmin
			best = sp
	return best


func load_map(i: int) -> void:
	if i == Level.map_idx and level.get_child_count() > 0:
		return
	level.load_map(i)
	for d in decals:
		if is_instance_valid(d):
			d.queue_free()
	decals.clear()
	for sm in get_tree().get_nodes_in_group("smoke"):
		sm.queue_free()


func _on_smoke_thrown(origin: Vector3, vel: Vector3) -> void:
	var g = Grenade.new()
	g.position = origin
	add_child(g)
	g.linear_velocity = vel
	g.popped.connect(func(pos: Vector3):
		spawn_smoke(pos)
		if mode == "mp":
			net.send_smoke(pos))


func spawn_smoke(pos: Vector3) -> void:
	var sm = Smoke.new()
	sm.position = pos
	add_child(sm)


func make_bot(pos: Vector3, skill: int):
	var e = Enemy.new()
	e.position = pos
	e.skill = skill
	e.left_handed = randf() < 0.15
	e.body_color = Color.from_hsv(randf_range(0.02, 0.1), 0.5, randf_range(0.4, 0.55))
	add_child(e)
	e.set_zone_overlay(show_zones)
	e.fired.connect(_on_fired)
	e.reload_started.connect(_on_reload)
	e.stepped.connect(_on_step)
	e.rotation.y = randf_range(0.0, TAU)
	return e


func _add_enemy(pos: Vector3) -> void:
	var e = make_bot(pos, int(settings.difficulty))
	e.target = player
	e.died.connect(_on_bot_died)
	enemies.append(e)


func _on_bot_died(bot) -> void:
	if sp_phase == "play" and bot.get_meta("by_player", false):
		sp_k += 1
		sp_total[0] += 1
		kills += 1


# --------------------------------------------------------------------- hitscan
func _on_step(who) -> void:
	if mode == "title":
		return                              # the title background is silent
	var db := 0.0
	if who.want_walk: db = -8.0           # walking (Shift) is quiet
	elif who.is_crouched(): db = -10.0
	sfx.step(who.global_position + Vector3(0, 0.1, 0), db)


func _on_reload(who) -> void:
	if mode == "title":
		return
	sfx.reload(who.global_position + Vector3(0, 1.2, 0))


func _on_fired(shooter, origin: Vector3, dir: Vector3, muzzle: Vector3, mult: float, range_m: float) -> void:
	if mode != "title":
		sfx.shot(muzzle, shooter.weapon == 1)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * range_m, 1)
	var wall := space.intersect_ray(q)
	var best_t := range_m
	if not wall.is_empty():
		best_t = origin.distance_to(wall.position)
	var best := {}
	var victim = null
	for a in actors():
		if a == shooter or a.dead:
			continue
		var info: Dictionary = a.ray_hit(origin, dir, best_t)
		if not info.is_empty() and float(info.t) < best_t:
			best_t = info.t
			best = info
			victim = a
	var end := origin + dir * best_t
	_spawn_tracer(muzzle, end)
	if mode == "mp":
		net.send_shot(muzzle, end, shooter.weapon)
		if victim != null:
			net.send_hit(int(victim.get_meta("pid")), best, mult * float(net.rules.dmg), dir)
		elif not wall.is_empty():
			_spawn_decal(wall.position, wall.normal, Color(0.08, 0.08, 0.08), 0.05)
		return
	if victim != null:
		_resolve_hit(shooter, victim, best, mult, dir)
	elif not wall.is_empty():
		_spawn_decal(wall.position, wall.normal, Color(0.08, 0.08, 0.08), 0.05)
		_spawn_burst(wall.position, wall.normal, Color(0.8, 0.75, 0.6), 5, 0.012)


## Singleplayer: apply and present a hit in one go.
func _resolve_hit(shooter, victim, info: Dictionary, mult: float, dir: Vector3) -> void:
	var slider := 1.0
	if victim != player:
		victim.set_meta("by_player", shooter == player)
	if mode == "title":
		slider = 2.0                        # quicker fights for the background
	elif shooter == player:
		slider = float(settings.dmg_out)
	elif victim == player:
		slider = float(settings.dmg_in)
	var res: Dictionary = victim.take_hit(info, mult * slider, dir)
	_present_hit(shooter == player, victim == player, "", "", victim, info, res, mult, slider)


## Feed line + effects for a hit that has already been applied. `mine`: you fired it,
## `taken`: it hit you. `res` carries part/zone/dmg/left/helmet/killed/disabled.
func _present_hit(mine: bool, taken: bool, shooter_name: String, victim_name: String, victim, info: Dictionary,
		res: Dictionary, wmult: float, rmult: float) -> void:
	if mine and victim != null and victim != player:
		victim.bar_until = clock + 1.0          # enemy health bars only show for a second after you hit them
	if mode == "title":
		if not res.get("protected", false) and not res.helmet:
			_spawn_burst(info.pos, Vector3.UP, Color(0.6, 0.02, 0.02), 10, 0.02)
		return
	if res.get("protected", false):
		if settings.feed:
			_feed_add([["> " if mine else "< ", Color(0.7, 0.85, 1.0)], ["SPAWN PROTECTED - no damage", Color(0.6, 0.8, 1.0)]])
		return
	var label: String = Body.PART_LABELS[res.part]
	var zc: Color = Body.ZONE_COLORS[res.zone]
	var seg := String(info.seg)
	var sub := ""
	if res.part != "head" and res.part != "torso":
		sub = ("upper " if seg.ends_with("_u") else "lower ")
	var base: float = float(Body.ZONE_DAMAGE[res.zone])
	var raw: float = base * wmult * rmult
	var line: Array = []
	if mine:
		line.append(["> " + (victim_name + " " if victim_name != "" else ""), Color(0.7, 0.85, 1.0)])
	else:
		line.append(["< " + (shooter_name if shooter_name != "" else "YOU") + " ", Color(1.0, 0.55, 0.45)])
	line.append(["[%s] " % Body.ZONE_NAMES[res.zone], zc])
	line.append(["%s%s  " % [sub, label.to_lower()], Color.WHITE])
	if res.helmet:
		line.append(["HELMET - bullet stopped", Color(0.8, 0.8, 0.8)])
	elif res.part == "head":
		line.append(["HEADSHOT - instant kill", Color(1.0, 0.3, 0.3)])
	else:
		line.append(["-%.0f hp" % float(res.dmg), Color(1, 0.95, 0.7)])
		line.append(["  (%.0f base x %.2f wpn x %.2f dbg = %.0f)" % [base, wmult, rmult, raw], Color(0.75, 0.75, 0.75)])
		line.append(["  limb %.0f" % float(res.left), Color(0.75, 0.75, 0.75)])
		line.append(["  life %.0f" % float(res.life), Color(0.9, 0.5, 0.5)])
		if res.get("armor", false):
			line.append(["  ARMOR x0.2", Color(0.6, 0.75, 1.0)])
			if res.get("armor_broke", false):
				line.append([" (broke)", Color(0.6, 0.75, 1.0)])
		if res.killed:
			line.append(["  FATAL", Color(1.0, 0.3, 0.3)])
		elif res.disabled:
			line.append(["  DISABLED", Color(1.0, 0.6, 0.2)])
		elif float(res.before) <= 0.0:
			line.append(["  (already disabled)", Color(0.6, 0.6, 0.6)])
	if settings.feed:
		_feed_add(line)
	if res.helmet:
		_spawn_burst(info.pos, -(res.get("dir", Vector3.UP) as Vector3), Color(1, 0.9, 0.6), 6, 0.012)
		if mine:
			_show_hit("HELMET", Color(0.8, 0.8, 0.8))
		return
	_spawn_burst(info.pos, Vector3.UP, Color(0.6, 0.02, 0.02), 10, 0.02)
	if mine:
		var s: String = "%s %s" % [Body.ZONE_NAMES[res.zone], label]
		if res.part == "head":
			s = "HEADSHOT"
		elif res.killed:
			s += "  FATAL"
		elif res.disabled:
			s += "  DISABLED"
		_show_hit(s, zc)
	if taken and not player.invincible:
		hurt_t = 0.4


func _feed_add(line: Array) -> void:
	feed.append({"segs": line, "t": 0.0})
	while feed.size() > FEED_MAX:
		feed.pop_front()


func add_feed_text(text: String, col: Color) -> void:
	_feed_add([[text, col]])


# ------------------------------------------------------------------ multiplayer glue
func start_hosting() -> void:
	var err: int = net.host_game(int(settings.port), String(settings.name), bool(settings.upnp))
	if err != OK:
		title.show_message("Could not host on UDP port %d (error %d). Is another copy already hosting?" % [int(settings.port), err])


func start_joining() -> void:
	var err: int = net.join_game(String(settings.ip), int(settings.port), String(settings.name))
	if err != OK:
		title.show_message(net.join_error if net.join_error != "" else "Could not start connecting (error %d)." % err)


func _on_phase_changed() -> void:
	match net.phase:
		Net.Phase.LOBBY:
			if mode != "mp":
				attract.stop()
				mode = "mp"
				enter_menu_state()
			title.root_ctrl.visible = false
			lobby.show_lobby(true)
		_:
			lobby.show_lobby(false)
	hud.visible = gameplay_active()


func enter_menu_state() -> void:
	player.locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func make_puppet(id: int):
	var b = Body.new()
	b.puppet = true
	b.set_meta("pid", id)
	b.body_color = Color.from_hsv(fmod(float(id) * 0.137, 1.0), 0.55, 0.55)
	b.position = Level.player_spawn()
	add_child(b)
	b.set_zone_overlay(show_zones)
	b.reload_started.connect(_on_reload)
	b.stepped.connect(_on_step)
	return b


func on_game_start() -> void:
	mode = "mp"
	started = true
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	feed.clear()
	apply_settings()
	player.reset_state()
	player.locked = true
	respawn_t = -1.0
	menu.close_silent()
	hud.visible = true
	title.root_ctrl.visible = false


func on_round_start(pos: Vector3, yaw: float) -> void:
	Body.bleed_scale = float(net.rules.bleed)
	Body.armor_on = bool(int(net.rules.armor))
	player.reset_state()
	player.global_position = pos
	player.look_yaw = yaw
	player.rotation.y = yaw
	player.locked = false
	respawn_t = -1.0
	hurt_t = 0.0
	lid = 0.0
	for e in others():
		e.set_zone_overlay(show_zones)
	if not menu_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.visible = true


func on_round_end() -> void:
	player.locked = true


func on_return_to_lobby() -> void:
	player.reset_state()
	player.locked = true
	respawn_t = -1.0
	feed.clear()
	menu.close_silent()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.visible = false


func _on_net_left() -> void:
	mode = "title"
	started = false
	player.reset_state()
	player.locked = true
	respawn_t = -1.0
	feed.clear()
	lobby.show_lobby(false)
	menu.close_silent()
	title.root_ctrl.visible = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Body.bleed_scale = float(settings.bleed)
	attract.start()


## Leave singleplayer for the title screen.
func to_title() -> void:
	if mode == "mp":
		net.leave()
		return
	restart_round()
	for e in enemies:
		if is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	mode = "title"
	started = false
	player.locked = true
	menu.close_silent()
	title.root_ctrl.visible = true
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	attract.start()


func _on_player_died(_actor) -> void:
	if mode == "mp":
		net.report_local_death()
	elif sp_phase == "play":
		sp_bk += 1
		sp_total[1] += 1


func _update_respawn(dt: float) -> void:
	if not player.dead or not gameplay_active():
		respawn_t = -1.0
		return
	if respawn_t < 0.0:
		respawn_t = float(net.rules.respawn) if mode == "mp" else RESPAWN_TIME
	if (mode == "mp" and net.phase != Net.Phase.PLAYING) or (mode == "sp" and sp_phase != "play"):
		return                               # between rounds: the next round respawns everyone
	respawn_t -= dt
	if respawn_t > 0.0:
		return
	if mode == "mp":
		var sp: Array = net.pick_spawn()
		player.reset_state()
		player.global_position = sp[0]
		player.look_yaw = sp[1]
		player.rotation.y = sp[1]
		respawn_t = -1.0
		lid = 0.0
		hurt_t = 0.0
	else:
		player.reset_state()
		player.global_position = _far_spawn(others())
		respawn_t = -1.0
		lid = 0.0
		hurt_t = 0.0


func net_shot_fx(shooter: int, muzzle: Vector3, end: Vector3, weapon: int) -> void:
	_spawn_tracer(muzzle, end)
	sfx.shot(muzzle, weapon == 1)


## The owner of the victim: apply the damage, then tell everyone what happened.
func net_take_hit(shooter: int, info: Dictionary, mult: float, dir: Vector3) -> void:
	if player.dead or player.locked:
		return
	var before: float = float(player.hp[info.part])
	player.last_attacker = shooter
	var res: Dictionary = player.take_hit(info, mult, dir)
	res["left"] = float(player.hp[info.part])
	res["before"] = before
	net.send_result(shooter, info, res, mult, dir)


func net_present_hit(shooter: int, victim: int, info: Dictionary, res: Dictionary, mult: float, dir: Vector3) -> void:
	var vb = player if victim == net.my_id else net.puppets.get(victim)
	if vb == null:
		return
	if vb.puppet:
		vb.puppet_react(info, res, dir)
	var rm := float(net.rules.dmg)
	_present_hit(shooter == net.my_id, victim == net.my_id, net.name_of(shooter), net.name_of(victim), vb, info,
		res, mult / maxf(rm, 0.001), rm)


func _show_hit(s: String, c: Color) -> void:
	hit_t = 0.25
	hit_text_t = 0.9
	hit_text = s
	hit_col = c


# ------------------------------------------------------------------------- fx
func _emissive(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m


func _spawn_tracer(a: Vector3, b: Vector3) -> void:
	var l := a.distance_to(b)
	if l < 1.5:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.012, minf(l, 14.0))
	mi.mesh = bm
	mi.material_override = _emissive(Color(1.0, 0.9, 0.5))
	add_child(mi)
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD
	mi.global_transform = Transform3D(Basis.looking_at(dir, up), a + dir * (bm.size.z * 0.5 + 0.2))
	get_tree().create_timer(0.05).timeout.connect(mi.queue_free)


func _spawn_burst(pos: Vector3, normal: Vector3, col: Color, count: int, size: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = count
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = normal
	p.spread = 40.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -9.8, 0)
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	p.mesh = sm
	p.material_override = _emissive(col)
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


func _spawn_decal(pos: Vector3, normal: Vector3, col: Color, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = qm
	mi.material_override = _emissive(col)
	add_child(mi)
	var up := Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(-normal, up), pos + normal * 0.012)
	decals.append(mi)
	if decals.size() > MAX_DECALS:
		var old = decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()


# ----------------------------------------------------------- blood-loss effects
func _process(dt: float) -> void:
	if player == null:
		return
	var sev := 0.0
	if not player.dead:
		sev = clampf((Body.WOOZY_BLOOD - player.blood) / (Body.WOOZY_BLOOD - Body.PASSOUT_BLOOD), 0.0, 1.0)
	if player.unconscious:
		sev = 1.0
	fx_rect.visible = sev > 0.01 or player.dead
	if fx_rect.visible:
		var pulse := 0.5 + 0.5 * sin(clock * (2.0 + sev * 3.0))
		if player.dead:
			# third-person death view: just drain the colour, no blur and no closed eyes
			fx_mat.set_shader_parameter("blur", 0.0)
			fx_mat.set_shader_parameter("vignette", 0.35)
			fx_mat.set_shader_parameter("desat", 0.7)
		else:
			fx_mat.set_shader_parameter("blur", sev * 3.5 + (1.0 if player.unconscious else 0.0))
			fx_mat.set_shader_parameter("vignette", minf(1.0, sev * 0.8 + pulse * 0.12 * sev))
			fx_mat.set_shader_parameter("desat", sev * 0.7)
	_update_lids(dt, sev)
	hud.queue_redraw()
	for c in fx_rect.get_parent().get_children():
		if c is Control and c != fx_rect:
			c.queue_redraw()


func _update_lids(dt: float, sev: float) -> void:
	if player.dead:
		lid = lerpf(lid, 0.0, 1.0 - exp(-8.0 * dt))
		return
	if player.unconscious:
		# struggling: the eyes try to open, then fall shut again
		var s := maxf(0.0, sin(clock * 1.3))
		lid = 1.0 - 0.3 * s * s
		return
	if sev <= 0.0:
		lid = lerpf(lid, 0.0, 1.0 - exp(-8.0 * dt))
		return
	var period := lerpf(5.0, 1.6, sev)
	var close_dur := lerpf(0.4, 1.0, sev)     # blinks get slower as it gets worse
	blink_t += dt
	var phase := fmod(blink_t, period)
	var droop := sev * 0.22 * (0.6 + 0.4 * sin(clock * 0.8))
	if phase < close_dur:
		lid = maxf(droop, sin(phase / close_dur * PI) * lerpf(0.3, 1.0, sev * sev))
	else:
		lid = droop
