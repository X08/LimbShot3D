extends Node3D
## Greybox arena built in code: floor, outer walls, a mid wall with a doorway,
## long walls, crates, low cover, pillars and a platform. Add or move boxes in BOXES.

# [centre, size, kind]  kind: 0 = ground, 1 = wall, 2 = crate/cover
const BOXES_WAREHOUSE := [
	[Vector3(0, -0.5, 0), Vector3(64, 1, 64), 0],
	# outer walls
	[Vector3(0, 3, -32), Vector3(64, 6, 1), 1],
	[Vector3(0, 3, 32), Vector3(64, 6, 1), 1],
	[Vector3(32, 3, 0), Vector3(1, 6, 64), 1],
	[Vector3(-32, 3, 0), Vector3(1, 6, 64), 1],
	# mid wall with a wide doorway (x from -1 to 8)
	[Vector3(-10, 1.75, 0), Vector3(18, 3.5, 1.2), 1],
	[Vector3(14, 1.75, 0), Vector3(12, 3.5, 1.2), 1],
	# long side walls
	[Vector3(-16, 1.75, -13), Vector3(1, 3.5, 14), 1],
	[Vector3(16, 1.75, 13), Vector3(1, 3.5, 14), 1],
	[Vector3(22, 1.75, -15), Vector3(10, 3.5, 1), 1],
	[Vector3(-22, 1.75, 15), Vector3(10, 3.5, 1), 1],
	# crates
	[Vector3(3, 1, 7), Vector3(2, 2, 2), 2],
	[Vector3(5, 1, 7), Vector3(2, 2, 2), 2],
	[Vector3(4, 3, 7), Vector3(2, 2, 2), 2],
	[Vector3(-6, 1, -9), Vector3(2, 2, 2), 2],
	[Vector3(-8.2, 1, -9), Vector3(2, 2, 2), 2],
	[Vector3(8, 0.75, -6), Vector3(1.5, 1.5, 1.5), 2],
	[Vector3(-4, 0.75, 12), Vector3(1.5, 1.5, 1.5), 2],
	# low walls
	[Vector3(0, 0.6, -14), Vector3(8, 1.2, 0.6), 2],
	[Vector3(-10, 0.6, 11), Vector3(6, 1.2, 0.6), 2],
	[Vector3(12, 0.6, 22), Vector3(7, 1.2, 0.6), 2],
	# pillars
	[Vector3(-6, 2, -22), Vector3(1.2, 4, 1.2), 1],
	[Vector3(6, 2, -22), Vector3(1.2, 4, 1.2), 1],
	[Vector3(0, 2, 18), Vector3(1.2, 4, 1.2), 1],
	# platform (jumpable)
	[Vector3(22, 0.4, -24), Vector3(10, 0.8, 8), 2],
]


const PLAYER_SPAWN := Vector3(0, 0.05, 25)
const BOTS_WAREHOUSE := [
	Vector3(-24, 0.05, -26), Vector3(-12, 0.05, -26), Vector3(0, 0.05, -27),
	Vector3(12, 0.05, -26), Vector3(26, 0.05, -20), Vector3(-26, 0.05, -8),
	Vector3(26, 0.05, -6), Vector3(-26, 0.05, 6),
]



const BOXES_FOUNDRY := [
	[Vector3(0, -0.5, 0), Vector3(64, 1, 64), 0],
	# outer walls
	[Vector3(0, 3, -32), Vector3(64, 6, 1), 1],
	[Vector3(0, 3, 32), Vector3(64, 6, 1), 1],
	[Vector3(32, 3, 0), Vector3(1, 6, 64), 1],
	[Vector3(-32, 3, 0), Vector3(1, 6, 64), 1],
	# central hall with a doorway in every side
	[Vector3(-5, 1.75, -8), Vector3(6, 3.5, 1.2), 1],
	[Vector3(5, 1.75, -8), Vector3(6, 3.5, 1.2), 1],
	[Vector3(-5, 1.75, 8), Vector3(6, 3.5, 1.2), 1],
	[Vector3(5, 1.75, 8), Vector3(6, 3.5, 1.2), 1],
	[Vector3(-8, 1.75, -5), Vector3(1.2, 3.5, 6), 1],
	[Vector3(-8, 1.75, 5), Vector3(1.2, 3.5, 6), 1],
	[Vector3(8, 1.75, -5), Vector3(1.2, 3.5, 6), 1],
	[Vector3(8, 1.75, 5), Vector3(1.2, 3.5, 6), 1],
	[Vector3(0, 1.5, 0), Vector3(2, 3, 2), 1],
	[Vector3(-4, 0.75, 3.5), Vector3(1.5, 1.5, 1.5), 2],
	[Vector3(4, 0.75, -3.5), Vector3(1.5, 1.5, 1.5), 2],
	# L-shaped corner bunkers
	[Vector3(20, 1.75, -18), Vector3(10, 3.5, 1), 1],
	[Vector3(25, 1.75, -14), Vector3(1, 3.5, 8), 1],
	[Vector3(-20, 1.75, -18), Vector3(10, 3.5, 1), 1],
	[Vector3(-25, 1.75, -14), Vector3(1, 3.5, 8), 1],
	[Vector3(20, 1.75, 18), Vector3(10, 3.5, 1), 1],
	[Vector3(25, 1.75, 14), Vector3(1, 3.5, 8), 1],
	[Vector3(-20, 1.75, 18), Vector3(10, 3.5, 1), 1],
	[Vector3(-25, 1.75, 14), Vector3(1, 3.5, 8), 1],
	# container stacks
	[Vector3(0, 1.25, -21), Vector3(6, 2.5, 2.4), 2],
	[Vector3(0, 1.25, 21), Vector3(6, 2.5, 2.4), 2],
	[Vector3(1, 3.75, -21), Vector3(3, 2.5, 2.4), 2],
	# low walls and crates
	[Vector3(-15, 0.6, 0), Vector3(0.6, 1.2, 8), 2],
	[Vector3(15, 0.6, 0), Vector3(0.6, 1.2, 8), 2],
	[Vector3(-13, 1, -12), Vector3(2, 2, 2), 2],
	[Vector3(13, 1, 12), Vector3(2, 2, 2), 2],
	[Vector3(-13, 0.75, 13), Vector3(1.5, 1.5, 1.5), 2],
	[Vector3(13, 0.75, -13), Vector3(1.5, 1.5, 1.5), 2],
	[Vector3(-20, 1, 4), Vector3(2, 2, 2), 2],
	[Vector3(20, 1, -4), Vector3(2, 2, 2), 2],
	# jumpable platform
	[Vector3(27, 0.4, 0), Vector3(6, 0.8, 10), 2],
]
const PLAYER_FOUNDRY := Vector3(0, 0.05, 27)
const BOTS_FOUNDRY := [
	Vector3(-26, 0.05, -27), Vector3(-12, 0.05, -27), Vector3(12, 0.05, -27),
	Vector3(26, 0.05, -27), Vector3(-27, 0.05, 0), Vector3(-27, 0.05, 27),
	Vector3(27, 0.05, 27), Vector3(10, 0.05, -14),
]

# --- Alley: one central street, a building in each quadrant (two storeys, balconies over the street),
# side alleys across the middle and back lanes with ramps up to the first floor.
const UP := 3.2                      # first floor height
const PLAYER_ALLEY := Vector3(0, 0.05, 28)
const BOTS_ALLEY := [
	Vector3(0, 0.05, -28), Vector3(10, 0.05, -14), Vector3(-10, 0.05, -14), Vector3(10, 3.3, -14),
	Vector3(-10, 3.3, -14), Vector3(21, 0.05, -24), Vector3(-21, 0.05, -24), Vector3(21, 0.05, 24),
	Vector3(-21, 0.05, 24), Vector3(10, 3.3, 14), Vector3(-10, 3.3, 14),
]


static func alley_boxes() -> Array:
	var out: Array = [
		[Vector3(0, -0.5, 0), Vector3(48, 1, 62), 0],
		[Vector3(0, 3.5, -31), Vector3(48, 7, 1), 1],
		[Vector3(0, 3.5, 31), Vector3(48, 7, 1), 1],
		[Vector3(23.5, 3.5, 0), Vector3(1, 7, 62), 1],
		[Vector3(-23.5, 3.5, 0), Vector3(1, 7, 62), 1],
	]
	# one building written for the (+x, +z) quadrant, then mirrored: [x0, x1, y0, y1, z0, z1, kind]
	var parts: Array = [
		# ground floor: street side with a doorway, side-alley side with a doorway, back and end walls
		[5.0, 5.4, 0.0, 2.9, 3.5, 12.0, 1], [5.0, 5.4, 0.0, 2.9, 15.0, 25.0, 1],
		[5.4, 9.0, 0.0, 2.9, 3.5, 3.9, 1], [12.0, 16.0, 0.0, 2.9, 3.5, 3.9, 1],
		[15.6, 16.0, 0.0, 2.9, 3.9, 25.0, 1], [5.4, 15.6, 0.0, 2.9, 24.6, 25.0, 1],
		# first floor slab
		[5.0, 16.0, 2.9, UP, 3.5, 25.0, 2],
		# first floor, street side: two doors to the balcony and a window between them
		[5.0, 5.4, UP, 5.8, 3.5, 9.0, 1], [5.0, 5.4, UP, 5.8, 11.4, 13.0, 1],
		[5.0, 5.4, UP, 4.15, 13.0, 15.5, 1], [5.0, 5.4, 5.3, 5.8, 13.0, 15.5, 1],
		[5.0, 5.4, UP, 5.8, 15.5, 17.0, 1], [5.0, 5.4, UP, 5.8, 19.4, 25.0, 1],
		# first floor back wall with the doorway from the ramp landing
		[15.6, 16.0, UP, 5.8, 3.9, 18.0, 1], [15.6, 16.0, UP, 5.8, 21.4, 25.0, 1],
		# first floor window to the side alley, solid end wall
		[5.4, 9.0, UP, 5.8, 3.5, 3.9, 1], [9.0, 12.0, UP, 4.15, 3.5, 3.9, 1],
		[12.0, 16.0, UP, 5.8, 3.5, 3.9, 1], [5.4, 15.6, UP, 5.8, 24.6, 25.0, 1],
		# balcony over the street, with a railing
		[3.4, 5.0, 2.9, UP, 8.0, 20.4, 2], [3.4, 3.55, UP, 4.1, 8.0, 20.4, 2],
		[3.55, 5.0, UP, 4.1, 8.0, 8.15, 2], [3.55, 5.0, UP, 4.1, 20.25, 20.4, 2],
		# ramp landing and its rail
		[16.0, 18.6, 2.9, UP, 18.0, 21.6, 2], [18.45, 18.6, UP, 4.1, 18.0, 21.6, 2],
		[16.0, 18.45, UP, 4.1, 21.45, 21.6, 2],
		# cover: in the street, inside the building and in the back lane
		[1.6, 3.2, 0.0, 1.3, 5.0, 6.4, 2], [1.8, 3.4, 0.0, 1.1, 19.0, 20.2, 2],
		[8.5, 10.0, 0.0, 1.2, 19.0, 20.5, 2], [9.5, 11.0, UP, 4.3, 6.5, 8.0, 2],
		[22.2, 23.0, 0.0, 1.5, 13.0, 14.6, 2],
	]
	for sx in [1.0, -1.0]:
		for sz in [1.0, -1.0]:
			for p in parts:
				var c := Vector3(sx * (p[0] + p[1]) * 0.5, (p[2] + p[3]) * 0.5, sz * (p[4] + p[5]) * 0.5)
				out.append([c, Vector3(p[1] - p[0], p[3] - p[2], p[5] - p[4]), p[6]])
			# ramp: from the ground at |z| = 8 up to the landing at |z| = 18
			var ang := atan2(UP, 10.0)
			var th := 0.3
			var mid := Vector3(sx * 17.2, UP * 0.5 - th * 0.5 / cos(ang), sz * 13.0)
			out.append([mid, Vector3(2.4, th, sqrt(100.0 + UP * UP)), 2, -sz * ang])
	return out


static func boxes_for(i: int) -> Array:
	var m: Dictionary = MAPS[i % MAPS.size()]
	return alley_boxes() if m.name == "Alley" else m.boxes


## Waypoints for bots on maps with upper floors (null on the flat maps).
static func nav_for(i: int) -> AStar3D:
	if MAPS[i % MAPS.size()].name != "Alley":
		return null
	var a := AStar3D.new()
	var ids := {}
	var node := func(p: Vector3) -> int:
		var key := "%.1f,%.1f,%.1f" % [p.x + 0.0, p.y, p.z + 0.0]
		key = key.replace("-0.0", "0.0")
		if not ids.has(key):
			ids[key] = a.get_available_point_id()
			a.add_point(ids[key], p)
		return ids[key]
	var chain := func(pts: Array) -> void:
		for k in pts.size() - 1:
			a.connect_points(node.call(pts[k]), node.call(pts[k + 1]))
	# street and end lanes
	chain.call([Vector3(0, 0, -28), Vector3(0, 0, -23), Vector3(0, 0, -13.5), Vector3(0, 0, -8), Vector3(0, 0, 0),
		Vector3(0, 0, 8), Vector3(0, 0, 13.5), Vector3(0, 0, 23), Vector3(0, 0, 28)])
	for sx in [1.0, -1.0]:
		chain.call([Vector3(0, 0, 0), Vector3(sx * 10.5, 0, 0), Vector3(sx * 21, 0, 0)])
		for sz in [1.0, -1.0]:
			var P := func(x: float, y: float, z: float) -> Vector3: return Vector3(sx * x, y, sz * z)
			chain.call([Vector3(0, 0, sz * 28), P.call(21, 0, 28), P.call(21, 0, 21), P.call(21, 0, 8), P.call(21, 0, 0)])
			chain.call([P.call(10.5, 0, 0), P.call(10.5, 0, 2.4), P.call(10.5, 0, 6), P.call(10.5, 0, 13.5)])
			chain.call([Vector3(0, 0, sz * 13.5), P.call(3.8, 0, 13.5), P.call(7, 0, 13.5), P.call(10.5, 0, 13.5)])
			# ramp
			chain.call([P.call(21, 0, 8), P.call(17.2, 0, 7), P.call(17.2, UP, 18.6), P.call(17.2, UP, 19.7),
				P.call(14, UP, 19.7), P.call(10.5, UP, 18.2), P.call(10.5, UP, 10.2)])
			# doors to the balcony
			chain.call([P.call(10.5, UP, 10.2), P.call(6.6, UP, 10.2), P.call(4.3, UP, 10.2), P.call(4.3, UP, 14),
				P.call(4.3, UP, 18.2), P.call(6.6, UP, 18.2), P.call(10.5, UP, 18.2)])
	return a


# name, boxes, player spawn, bot spawns, look (ground, wall, crate, sun colour, sun rotation, sun energy, sky top, sky horizon)
const MAPS := [
	{"name": "Warehouse", "boxes": BOXES_WAREHOUSE, "player": PLAYER_SPAWN, "bots": BOTS_WAREHOUSE,
		"ground": Color(0.42, 0.37, 0.3), "wall": Color(0.5, 0.5, 0.48), "crate": Color(0.42, 0.29, 0.17),
		"sun": Color(1, 1, 1), "sun_rot": Vector3(-52, 35, 0), "sun_e": 0.75,
		"sky_top": Color(0.38, 0.5, 0.7), "sky_hor": Color(0.65, 0.7, 0.75)},
	{"name": "Foundry", "boxes": BOXES_FOUNDRY, "player": PLAYER_FOUNDRY, "bots": BOTS_FOUNDRY,
		"ground": Color(0.3, 0.3, 0.32), "wall": Color(0.45, 0.33, 0.28), "crate": Color(0.25, 0.4, 0.45),
		"sun": Color(1.0, 0.78, 0.55), "sun_rot": Vector3(-28, -55, 0), "sun_e": 0.85,
		"sky_top": Color(0.35, 0.38, 0.55), "sky_hor": Color(0.9, 0.65, 0.45)},
	{"name": "Alley", "boxes": [], "player": PLAYER_ALLEY, "bots": BOTS_ALLEY,
		"ground": Color(0.24, 0.24, 0.25), "wall": Color(0.5, 0.3, 0.24), "crate": Color(0.28, 0.36, 0.3),
		"sun": Color(0.92, 0.94, 1.0), "sun_rot": Vector3(-62, 62, 0), "sun_e": 0.95,
		"sky_top": Color(0.3, 0.42, 0.62), "sky_hor": Color(0.62, 0.66, 0.72)},
]

static var map_idx := 0
static var nav: AStar3D = null


static func map_count() -> int:
	return MAPS.size()


static func map_name(i: int) -> String:
	return String(MAPS[i % MAPS.size()].name)


static func player_spawn(i: int = -1) -> Vector3:
	return MAPS[(map_idx if i < 0 else i) % MAPS.size()].player


static func bot_spawns(i: int = -1) -> Array:
	return (MAPS[(map_idx if i < 0 else i) % MAPS.size()].bots as Array).duplicate()


func _grid_texture(base: Color, line: Color) -> ImageTexture:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	img.fill(base)
	for i in 64:
		for k in [0, 1, 63]:
			img.set_pixel(i, k, line)
			img.set_pixel(k, i, line)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _material(kind: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var mp: Dictionary = MAPS[map_idx % MAPS.size()]
	var base: Color = mp.ground if kind == 0 else (mp.wall if kind == 1 else mp.crate)
	var line := base.darkened(0.22)
	m.albedo_texture = _grid_texture(base, line)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	m.roughness = 0.95
	return m


## Throw the current map away and build map i (used by the map rotation).
func load_map(i: int) -> void:
	for c in get_children():
		c.queue_free()
		remove_child(c)
	map_idx = i % MAPS.size()
	build()


func build() -> void:
	var mp: Dictionary = MAPS[map_idx % MAPS.size()]
	var mats := [_material(0), _material(1), _material(2)]
	nav = nav_for(map_idx)
	for b in boxes_for(map_idx):
		var body := StaticBody3D.new()
		body.position = b[0]
		if b.size() > 3:
			body.rotation.x = b[3]
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[1]
		shape.shape = bs
		body.add_child(shape)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[1]
		mi.mesh = bm
		mi.material_override = mats[b[2]]
		body.add_child(mi)
		add_child(body)

	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = mp.sky_top
	psm.sky_horizon_color = mp.sky_hor
	psm.ground_horizon_color = mp.sky_hor
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = mp.sun_rot
	sun.light_color = mp.sun
	sun.shadow_enabled = true
	sun.light_energy = mp.sun_e
	add_child(sun)
