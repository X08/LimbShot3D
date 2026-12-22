extends SceneTree
var main
var f := 0
var LV = load("res://scripts/level.gd")
var track := {}
var spots := [Vector3(10, 3.3, 14), Vector3(-10, 3.3, -14), Vector3(0, 0.05, 0), Vector3(10, 0.05, -20)]
var k := 0
var fails := 0
var deaths := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt: float) -> bool:
	f += 1
	if f < 3000:                      # attract mode: count kills between bots for 50 s
		for b in main.attract.bots:
			if is_instance_valid(b) and b.dead and not track.has(b.get_instance_id()):
				track[b.get_instance_id()] = true
				deaths += 1
	if f == 3000:
		print("V attract deaths in 50 s: %d" % deaths)
		main.settings.map = 3
		main.settings.bots = 5
		main.settings.roundtime = 600
		main.settings.killlimit = 50
		main.menu._on_start()
		track = {}
	if f >= 3060 and (f - 3060) % 2400 == 0:
		if f > 3060:
			var close := 0
			for id in track:
				if track[id] < 14.0:
					close += 1
			print("V player at %s: %d of %d bots got within sight or 14 m (dists %s)" % [str(spots[k]), close, track.size(), str(track.values().map(func(v): return snappedf(v, 0.1)))])
			if close < track.size() - 1:
				fails += 1
			k += 1
		if k >= spots.size():
			print("V nav fails: %d" % fails)
			quit()
			return false
		track = {}
		main.player.invincible = true
		main.player.global_position = spots[k]
		main.restart_round()
		main.round_delay = 0.0
	if f > 3062 and k < spots.size():
		main.player.invincible = true
		main.player.global_position = spots[k]
		for e in main.enemies:
			if not e.dead:
				var d: float = e.global_position.distance_to(main.player.global_position)
				if e.has_los:
					d = minf(d, 1.0)
				var id: int = e.get_instance_id()
				track[id] = minf(track.get(id, 999.0), d)
	return false
