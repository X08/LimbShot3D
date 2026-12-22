extends "res://scripts/body.gd"
const Level = preload("res://scripts/level.gd")
## Bot AI: close in to a preferred range, strafe, fire bursts when it has line of sight,
## bandage when hurt. It uses exactly the same body/damage rules as the player, so a
## crippled bot limps, swaps to its pistol, fires one-handed, crawls and bleeds out.

var target = null
var desired_range := 16.0
var strafe_dir := 1.0
var strafe_t := 1.0
var burst_left := 0
var burst_cd := 1.0
var react := 0.8
var aggro_t := 0.0
var has_los := false
var los_t := 0.0
var aim_noise := Vector3.ZERO
var noise_t := 0.0
var last_shot_count := 0
var bandage_cd := 2.0
var stuck_t := 0.0
var last_pos := Vector3.ZERO
var detour_t := 0.0
var detour_dir := 1.0
var path := PackedVector3Array()
var path_i := 0
var repath_t := 0.0

# aim: error multiplier, reaction time and pause between bursts
const DIFFICULTY := [
	{"name": "Easy", "noise": 1.15, "react": Vector2(1.2, 2.7), "pause": Vector2(1.1, 2.5)},
	{"name": "Normal", "noise": 0.55, "react": Vector2(0.55, 1.3), "pause": Vector2(0.6, 1.5)},
	{"name": "Hard", "noise": 0.35, "react": Vector2(0.35, 0.85), "pause": Vector2(0.4, 1.0)},
]
var skill := 1


func _ready() -> void:
	desired_range = randf_range(10.0, 20.0)
	var d: Dictionary = DIFFICULTY[skill]
	react = randf_range(d.react.x, d.react.y)
	burst_cd = randf_range(d.pause.x, d.pause.y)
	bandages = 1
	last_pos = global_position
	super._ready()


func _ray_clear(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return false
	for sm in get_tree().get_nodes_in_group("smoke"):
		if sm.blocks(from, to):             # smoke grenades hide you from bots
			return false
	return true


func think(dt: float) -> void:
	if is_down() or target == null or target.dead:
		return
	los_t -= dt
	if los_t <= 0.0:
		los_t = 0.15
		var tp: Vector3 = (target.pnodes["torso"] as Node3D).global_position
		has_los = _ray_clear(eye_pos(), tp)
	var to: Vector3 = target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir_to := to.normalized() if dist > 0.01 else Vector3.ZERO

	noise_t -= dt
	if noise_t <= 0.0:
		noise_t = 0.25
		# aim error grows with range and with how fast the target is moving
		var tgt_speed: float = target.hspeed() if target != null else 0.0
		var sigma: float = (0.22 + dist * 0.03) * (1.0 + tgt_speed * 0.12) * float(DIFFICULTY[skill].noise)
		aim_noise = Vector3(randfn(0.0, sigma), randfn(0.0, sigma * 0.8), randfn(0.0, sigma))
	var aim_pt: Vector3 = (target.pnodes["torso"] as Node3D).global_position + aim_noise
	aim_dir = (aim_pt - eye_pos()).normalized()

	# --- where to walk (world direction)
	var wm := Vector3.ZERO
	strafe_t -= dt
	if strafe_t <= 0.0:
		strafe_t = randf_range(0.8, 2.0)
		strafe_dir = -strafe_dir if randf() < 0.5 else strafe_dir
	var side := dir_to.cross(Vector3.UP) * strafe_dir
	var way := _follow_path(dt)
	if way != Vector3.ZERO:
		wm = way
	elif not has_los or dist > desired_range + 3.0:
		wm = dir_to
	elif dist < desired_range - 5.0:
		wm = -dir_to * 0.6 + side * 0.6
	else:
		wm = side * 0.7
	# whisker avoidance + unstick
	if wm.length() > 0.01 and way == Vector3.ZERO:
		wm = _steer(wm.normalized())
	stuck_t += dt
	if stuck_t > 1.0:
		if global_position.distance_to(last_pos) < 0.5 and wm.length() > 0.1:
			detour_t = 1.2
			detour_dir = -1.0 if randf() < 0.5 else 1.0
		last_pos = global_position
		stuck_t = 0.0
	if detour_t > 0.0:
		detour_t -= dt
		wm = wm.rotated(Vector3.UP, detour_dir * 1.2)

	# --- facing: look at the target when we can see it, else where we walk
	var face := dir_to if has_los or wm.length() < 0.1 else wm.normalized()
	var yaw_t := atan2(-face.x, -face.z)
	rotation.y = lerp_angle(rotation.y, yaw_t, 1.0 - exp(-9.0 * dt))
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	move_input = Vector2(wm.dot(right), wm.dot(fwd))

	bandage_cd -= dt
	if bandage_cd <= 0.0 and bleed_rate() > 0.5 and blood < 70.0 and bandages > 0 and not has_los:
		use_bandage()
		bandage_cd = 3.0

	aggro_t += dt
	if aggro_t < react or not has_los or dist > 60.0:
		return
	var aligned := absf(angle_difference(rotation.y, yaw_t)) < 0.15
	var fired_now := shot_count - last_shot_count
	last_shot_count = shot_count
	if burst_left > 0:
		burst_left = maxi(0, burst_left - fired_now)
		want_fire = aligned
		if burst_left == 0:
			var d: Dictionary = DIFFICULTY[skill]
			burst_cd = randf_range(d.pause.x, d.pause.y)
	else:
		burst_cd -= dt
		if burst_cd <= 0.0:
			burst_left = randi_range(2, 4)
			if weapon == 0:
				burst_left = 3 * randi_range(1, 2)      # the rifle fires 3-round bursts
			else:
				burst_left = mini(burst_left, 2)


## On maps with waypoints: walk the graph while the target is out of sight. Returns a world direction,
## or zero when the normal direct movement should be used.
func _follow_path(dt: float) -> Vector3:
	var nav: AStar3D = Level.nav
	if nav == null or has_los:
		path = PackedVector3Array()
		return Vector3.ZERO
	repath_t -= dt
	if repath_t <= 0.0 and (path_i >= path.size() or repath_t < -2.5):
		repath_t = 0.6
		var from := _nearest_node(nav, global_position)
		var to := _nearest_node(nav, target.global_position)
		path = nav.get_point_path(from, to) if from >= 0 and to >= 0 else PackedVector3Array()
		path_i = 0
	while path_i < path.size():
		var d: Vector3 = path[path_i] - global_position
		if Vector2(d.x, d.z).length() < 0.7 and absf(d.y) < 1.0:
			path_i += 1
			continue
		return Vector3(d.x, 0.0, d.z).normalized()
	return Vector3.ZERO


## Closest waypoint that can be reached in a straight line (same floor preferred).
func _nearest_node(nav: AStar3D, p: Vector3) -> int:
	var cand: Array = []
	for id in nav.get_point_ids():
		var q: Vector3 = nav.get_point_position(id)
		var d := Vector2(q.x - p.x, q.z - p.z).length() + absf(q.y - p.y) * 4.0
		cand.append([d, id])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(6, cand.size()):
		var q: Vector3 = nav.get_point_position(cand[i][1])
		if _ray_hits_nothing(p + Vector3(0, 0.9, 0), q + Vector3(0, 0.9, 0)):
			return cand[i][1]
	return cand[0][1] if not cand.is_empty() else -1


func _ray_hits_nothing(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _steer(dir: Vector3) -> Vector3:
	var origin := global_position + Vector3(0, 0.6, 0)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 1.8, 1)
	var space := get_world_3d().direct_space_state
	if space.intersect_ray(q).is_empty():
		return dir
	for ang in [0.7, -0.7, 1.4, -1.4]:
		var d2: Vector3 = dir.rotated(Vector3.UP, ang)
		var q2 := PhysicsRayQueryParameters3D.create(origin, origin + d2 * 1.8, 1)
		if space.intersect_ray(q2).is_empty():
			return d2
	return -dir
