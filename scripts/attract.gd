extends Node3D
## Title screen background: silent bots fighting each other while a camera flies over the map.

const Level = preload("res://scripts/level.gd")
const BOTS := 8
const SHOT_TIME := 6.0
const SHOTS_PER_MAP := 4

var main
var bots: Array = []
var cam: Camera3D
var running := false
var shot := 0
var shot_t := 0.0
var think_t := 0.0
var subject = null
var look := Vector3.ZERO
var fly_a := Vector3.ZERO
var fly_b := Vector3.ZERO
var angle := 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 65.0
	cam.cull_mask = 0xFFFFF
	add_child(cam)


func start() -> void:
	if running:
		return
	running = true
	var p = main.player
	p.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.collision_layer = 0
	shot = 0
	_load(0)
	cam.current = true


func stop() -> void:
	if not running:
		return
	running = false
	_clear()
	var p = main.player
	p.visible = true
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.collision_layer = main.player_layer
	p.cam.current = true


func _clear() -> void:
	for b in bots:
		if is_instance_valid(b):
			b.queue_free()
	bots.clear()
	subject = null
	for d in main.decals:
		if is_instance_valid(d):
			d.queue_free()
	main.decals.clear()


func _load(map_i: int) -> void:
	_clear()
	main.load_map(map_i)
	var spawns: Array = Level.bot_spawns()
	spawns.shuffle()
	for i in BOTS:
		bots.append(main.make_bot(spawns[i % spawns.size()], 1))
	_new_shot()
	cam.global_position = fly_a
	look = Vector3(0, 1, 0)


func _alive() -> Array:
	return bots.filter(func(b): return is_instance_valid(b) and not b.dead)


func _new_shot() -> void:
	shot_t = 0.0
	angle = randf_range(0.0, TAU)
	var alive := _alive()
	subject = alive.pick_random() if not alive.is_empty() else null
	var x := randf_range(-14.0, 14.0)
	var side := 1.0 if randf() < 0.5 else -1.0
	fly_a = Vector3(x, randf_range(9.0, 13.0), 26.0 * side)
	fly_b = Vector3(-x, randf_range(7.0, 10.0), -12.0 * side)


func _physics_process(dt: float) -> void:
	if not running:
		return
	think_t -= dt
	if think_t <= 0.0:
		think_t = 0.6
		_retarget()
		_respawn()
	shot_t += dt
	if shot_t >= SHOT_TIME:
		shot += 1
		if shot % SHOTS_PER_MAP == 0:
			_load((Level.map_idx + 1) % Level.map_count())
		else:
			_new_shot()
			if shot % 3 != 1:
				cam.global_position = fly_a
	_move_camera(dt)


func _move_camera(dt: float) -> void:
	var alive := _alive()
	var mid := Vector3.ZERO
	for b in alive:
		mid += b.global_position
	if not alive.is_empty():
		mid /= alive.size()
	var want: Vector3
	var tgt := mid + Vector3(0, 1, 0)
	var kind := shot % 3
	if kind == 1 and subject != null and is_instance_valid(subject) and not subject.dead:
		# over the shoulder of one bot
		var back: Vector3 = subject.global_transform.basis.z
		var from: Vector3 = subject.global_position + Vector3(0, 2.0, 0)
		want = from + back * 5.0 + Vector3(0, 1.8, 0)
		var q := PhysicsRayQueryParameters3D.create(from, want, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			want = (hit.position as Vector3).lerp(from, 0.15)
		tgt = subject.global_position - back * 7.0 + Vector3(0, 1.0, 0)
	elif kind == 2:
		angle += dt * 0.18
		want = Vector3(cos(angle) * 22.0, 17.0, sin(angle) * 22.0)
	else:
		want = fly_a.lerp(fly_b, shot_t / SHOT_TIME)
	cam.global_position = cam.global_position.lerp(want, 1.0 - exp(-3.0 * dt))
	look = look.lerp(tgt, 1.0 - exp(-3.0 * dt))
	if cam.global_position.distance_to(look) > 0.5:
		cam.look_at(look, Vector3.UP)


func _retarget() -> void:
	var space := get_world_3d().direct_space_state
	for b in _alive():
		var best = null
		var best_d := 1e9
		for o in _alive():
			if o == b:
				continue
			var d: float = b.global_position.distance_to(o.global_position)
			var q := PhysicsRayQueryParameters3D.create(b.eye_pos(), o.eye_pos(), 1)
			if not space.intersect_ray(q).is_empty():
				d += 40.0                          # prefer enemies it can see
			if d < best_d:
				best_d = d
				best = o
		b.target = best


func _respawn() -> void:
	for b in bots.duplicate():
		if is_instance_valid(b) and b.dead and b.dead_time > 4.0:
			bots.erase(b)
			b.queue_free()
			var spawns: Array = Level.bot_spawns()
			bots.append(main.make_bot(spawns.pick_random(), 1))
