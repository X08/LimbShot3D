extends SceneTree
## godot --headless --path . --script res://tests/selftest.gd
var fails := 0
const B = preload("res://scripts/body.gd")

func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  "), msg)
	if not cond: fails += 1

func make() -> Node3D:
	var a = B.new()
	root.add_child(a)
	a.global_position = Vector3.ZERO
	a.spawn_prot = 0.0      # these tests check raw damage rules
	a.armor = 0.0
	a._update_pose()
	return a

# shoot a ray along -Z at a part's centre, offset sideways by `off` metres
func shoot(a, part: String, off: float) -> Dictionary:
	var c: Vector3 = (a.pnodes[part] as Node3D).global_position
	return a.ray_hit(c + Vector3(off, 0, 5), Vector3(0, 0, -1), 50.0)

func _initialize() -> void:
	await process_frame
	await process_frame
	var a = make()
	var i: Dictionary = shoot(a, "torso", 0.0)
	check(i.part == "torso" and i.zone == B.ZONE_RED, "torso centre = RED")
	i = shoot(a, "torso", float(B.SEGS.torso.r) * 0.65)
	check(i.zone == B.ZONE_YELLOW, "torso 60%% off-centre = YELLOW (%s)" % str(i.get("zone")))
	i = shoot(a, "torso", float(B.SEGS.torso.r) * 0.92)
	check(i.zone == B.ZONE_GREEN, "torso edge = GREEN")
	check(shoot(a, "torso", 0.6).is_empty(), "miss returns empty")
	i = shoot(a, "arm_main_u", 0.0)
	check(i.part == "arm_main" and i.zone == B.ZONE_RED, "upper arm centre line = RED, owned by arm_main")
	var fc: Vector3 = (a.pnodes["arm_main_l"] as Node3D).global_position
	i = a.ray_hit(fc + Vector3(0, 0, -5), Vector3(0, 0, 1), 50.0)
	check(i.part == "arm_main" and i.seg == "arm_main_l" and i.zone == B.ZONE_RED, "forearm centre (front-on) = RED, same limb as upper arm")
	i = shoot(a, "leg_a_u", 0.0)
	check(i.part == "leg_a" and i.zone == B.ZONE_RED, "thigh centre line = RED")
	i = shoot(a, "leg_a_l", 0.0)
	check(i.part == "leg_a" and (i.seg == "leg_a_l" or i.seg == "leg_a_u"), "shin shot hits the same leg")

	# nearest part wins: from the right side the main arm is in front of the torso
	var ac: Vector3 = (a.pnodes["arm_main_u"] as Node3D).global_position
	i = a.ray_hit(ac + Vector3(5, 0, 0), Vector3(-1, 0, 0), 50.0)
	check(i.part == "arm_main", "side shot hits the near arm before the torso (%s)" % i.part)
	i = a.ray_hit(ac + Vector3(-5, 0, 0), Vector3(1, 0, 0), 50.0)
	check(i.part != "arm_main", "from the other side the torso/other arm shields it (%s)" % i.part)

	# head / helmet
	var hc: Vector3 = (a.pnodes["head"] as Node3D).global_position
	i = a.ray_hit(hc + Vector3(0, 0.07, 5), Vector3(0, 0, -1), 50.0)
	check(i.part == "head" and i.helmet, "upper head = helmet")
	i = a.ray_hit(hc + Vector3(0, -0.06, 5), Vector3(0, 0, -1), 50.0)
	check(i.part == "head" and not i.helmet, "lower head = face")
	var b = make()
	b.take_hit(a.ray_hit(hc + Vector3(0, 0.07, 5), Vector3(0, 0, -1), 50.0), 1.3, Vector3(0, 0, -1))
	check(not b.dead, "helmet hit does not kill")
	b.take_hit(a.ray_hit(hc + Vector3(0, -0.06, 5), Vector3(0, 0, -1), 50.0), 1.3, Vector3(0, 0, -1))
	check(b.dead, "face hit kills instantly")

	var rifle := 1.3
	b = make()
	var r: Dictionary = b.take_hit({"part": "arm_main", "zone": B.ZONE_RED}, rifle, Vector3.FORWARD)
	check(r.disabled and not b.part_ok("arm_main"), "RED arm hit disables arm in one shot")
	b = make()
	b.take_hit({"part": "leg_a", "zone": B.ZONE_YELLOW}, rifle, Vector3.FORWARD)
	check(b.part_ok("leg_a"), "one YELLOW hit does not disable leg")
	b.take_hit({"part": "leg_a", "zone": B.ZONE_YELLOW}, rifle, Vector3.FORWARD)
	check(not b.part_ok("leg_a") and b.legs_ok() == 1 and b.fall_timer > 0.0, "two YELLOW hits disable leg and drop target")
	check(b.move_speed() < B.RUN_SPEED * 0.5, "one leg down = limp speed")
	b.take_hit({"part": "leg_b", "zone": B.ZONE_RED}, rifle, Vector3.FORWARD)
	check(b.legs_ok() == 0 and b.move_speed() < B.RUN_SPEED * 0.2, "both legs down = crawl")

	b = make()
	b.take_hit({"part": "arm_main", "zone": B.ZONE_RED}, rifle, Vector3.FORWARD)
	b._step(0.016)
	check(b.gun_hand == "arm_off" and b.weapon == 1, "main arm lost: pistol in off hand")
	check(b.switch_t > 0.0 and not b.can_shoot(), "swapping hands takes time")
	check(b.spread_deg() > float(B.WEAPONS[1].spread) * 2.0, "off-hand shooting is much less accurate")
	b.take_hit({"part": "arm_off", "zone": B.ZONE_RED}, rifle, Vector3.FORWARD)
	b._step(2.0)
	check(b.gun_hand == "" and not b.can_shoot(), "both arms lost: cannot shoot")

	b = make()
	b.take_hit({"part": "torso", "zone": B.ZONE_RED}, rifle, Vector3.FORWARD)
	check(b.dead, "RED torso hit kills")

	b = make()
	b.take_hit({"part": "arm_off", "zone": B.ZONE_GREEN}, rifle, Vector3.FORWARD)
	b.take_hit({"part": "arm_off", "zone": B.ZONE_GREEN}, rifle, Vector3.FORWARD)
	check(b.bleed_rate() == 0.0, "light damage alone does not bleed")
	b.take_hit({"part": "leg_a", "zone": B.ZONE_RED}, rifle, Vector3.FORWARD)
	check(b.bleed_rate() > 0.0, "damage past threshold causes bleeding")
	b.bandages = 1
	b.use_bandage()
	for k in 200: b._step(0.016)
	check(b.bleed_rate() == 0.0 and b.bandages == 0, "bandage stops bleeding")
	b = make()
	b.bleed_damage = 220.0
	var passed := false
	var tt := 0.0
	while not b.dead and tt < 300.0:
		b._step(0.1); tt += 0.1
		if b.unconscious: passed = true
	check(passed and b.dead, "heavy bleeding -> passes out -> dies (%.0fs)" % tt)
	b = make()
	b.bleed_damage = 100.0
	b.blood = 11.0
	b._step(0.1)
	check(b.unconscious, "low blood = unconscious")
	b.bleed_damage = 0.0
	for k in 400: b._step(0.1)
	check(not b.unconscious and not b.dead, "bleeding stopped: regains consciousness")
	# beefier limbs: a ray 8 cm off the centre line still hits an arm / 12 cm still hits a leg
	a = make()
	check(not shoot(a, "arm_main_u", 0.08).is_empty(), "upper arm is hit 8 cm off its centre line")
	check(not shoot(a, "leg_a_u", 0.12).is_empty(), "thigh is hit 12 cm off its centre line")
	check(float(B.SEGS.arm_main_u.r) >= 0.095 and float(B.SEGS.leg_a_u.r) >= 0.14, "limb radii are the beefy ones")

	# crouch: head drops, speed and spread drop
	b = make()
	var head_y: float = (b.pnodes["head"] as Node3D).global_position.y
	var spread0: float = b.spread_deg()
	var speed0: float = b.move_speed()
	b.crouching = true
	for k in 40: b._step(0.016)
	var head_c: float = (b.pnodes["head"] as Node3D).global_position.y
	check(b.is_crouched() and head_y - head_c > 0.25, "crouching lowers the head by %.2f m" % (head_y - head_c))
	check(b.move_speed() < speed0 * 0.6 and b.spread_deg() < spread0, "crouching is slower and steadier")
	b.take_hit({"part": "leg_a", "zone": B.ZONE_RED}, 1.3, Vector3.FORWARD)
	check(not b.is_crouched(), "a disabled leg forces you out of the crouch")

	# ADS: tighter spread, slower
	b = make()
	spread0 = b.spread_deg()
	speed0 = b.move_speed()
	b.ads = 1.0
	check(b.spread_deg() < spread0 * 0.6 and b.move_speed() < speed0, "ADS halves spread and slows movement")

	# invincibility + reset
	b = make()
	b.invincible = true
	b.take_hit({"part": "torso", "zone": B.ZONE_RED}, 1.3, Vector3.FORWARD)
	check(not b.dead and b.hp["torso"] == 100.0, "invincible ignores damage")
	b.invincible = false
	b.take_hit({"part": "torso", "zone": B.ZONE_RED}, 1.3, Vector3.FORWARD)
	b.reset_state()
	check(not b.dead and b.hp["torso"] == 100.0 and b.blood == 100.0 and b.collision_layer == 2, "reset_state fully heals")

	# elbows/knees: arm IK puts the hand on the gun grip, knees bend when crouching
	b = make()
	b.aim_dir = Vector3(0.3, 0.1, -1.0).normalized()
	b._update_pose()
	var gun: Node3D = b.guns[0]
	for pn in ["arm_main", "arm_off"]:
		var low: Node3D = b.pnodes[pn + "_l"]
		var hand: Vector3 = low.global_position - low.global_transform.basis.y.normalized() * (float(B.SEGS[pn + "_l"].seg) * 0.5 + 0.08)
		var target: Vector3 = gun.global_position if pn == "arm_main" else gun.global_position + b.aim_dir * 0.1 + Vector3.DOWN * 0.04 - b.aim_dir.cross(Vector3.UP).normalized() * 0.03
		check(hand.distance_to(target) < 0.1, "%s hand reaches its grip (%.3f m off)" % [pn, hand.distance_to(target)])
	var el: Node3D = b.joints["arm_main_e"]
	check(el.global_position.distance_to((b.joints["arm_main"] as Node3D).global_position) > 0.2, "elbow sits a forearm-length from the shoulder")
	b.crouching = true
	for k in 40: b._step(0.016)
	var knee: Basis = (b.joints["leg_a_e"] as Node3D).basis
	check(absf(knee.get_euler().x) > 1.2, "knee bends when crouched (%.2f rad)" % knee.get_euler().x)
	var foot: Node3D = b.pnodes["leg_a_l"]
	var foot_y: float = foot.global_position.y - b.global_position.y
	check(foot_y > -0.05, "crouched shin stays above ground")

	# left-handed: main arm moves to the other side, gun goes to that hand
	b = make()
	b.left_handed = true
	b._update_pose()
	check((b.joints["arm_main"] as Node3D).position.x < 0.0 and (b.joints["arm_off"] as Node3D).position.x > 0.0, "left-handed: main arm is on the left")
	check((b.guns[0] as Node3D).position.x < 0.0, "left-handed: rifle is held on the left of centre")

	# spawn protection, armor, burst
	b = B.new()
	root.add_child(b)
	b._update_pose()
	var inf: Dictionary = {"part": "torso", "zone": 0, "helmet": false, "seg": "torso"}
	var rp: Dictionary = b.take_hit(inf, 1.0, Vector3.FORWARD)
	check(rp.dmg == 0.0 and rp.get("protected", false), "spawn protection blocks damage for 2 s")
	b.spawn_prot = 0.0
	var ra: Dictionary = b.take_hit(inf, 0.5, Vector3.FORWARD)
	check(absf(ra.dmg - 10.0) < 0.01 and ra.get("armor", false), "armor reduces torso damage to 20%")
	check(B.WEAPONS[0].burst == 3, "rifle fires 3-round bursts")
	b.free()

	# bleed scale (debug slider)
	b = make()
	b.bleed_damage = 160.0
	var old_bs: float = B.bleed_scale
	B.bleed_scale = 1.0
	var r1: float = b.bleed_rate()
	B.bleed_scale = 2.0
	check(absf(b.bleed_rate() - r1 * 2.0) < 0.001, "bleed_scale doubles bleeding")
	B.bleed_scale = old_bs

	# health-bar ghost lags behind blood
	b = make()
	b.blood = 60.0
	b._step(0.1)
	check(b.hb_ghost > 60.0 and b.hb_ghost < 100.0, "health-bar ghost trails the real blood (%.1f)" % b.hb_ghost)

	print("\nFAILS: ", fails)
	quit(1 if fails > 0 else 0)
