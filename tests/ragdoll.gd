extends SceneTree
## godot --headless --path . --script res://tests/ragdoll.gd
const B = preload("res://scripts/body.gd")
const Level = preload("res://scripts/level.gd")
var f := 0
var a
var b
var fails := 0
func check(c: bool, m: String) -> void:
	print(("PASS  " if c else "FAIL  "), m)
	if not c: fails += 1
func _initialize() -> void:
	var lv = Level.new()
	root.add_child(lv)
	lv.build()
	a = B.new(); b = B.new()
	a.position = Vector3(0, 0.05, 20)
	b.position = Vector3(3, 0.05, 20)
	root.add_child(a); root.add_child(b)
func _process(_dt: float) -> bool:
	f += 1
	match f:
		5:
			# disable an arm and a leg on a, kill b
			a.hp["arm_main"] = 0.0
			a.hp["leg_a"] = 0.0
			b.last_hit_dir = Vector3(0, 0, -1)
			b.last_hit_seg = "torso"
			b.last_hit_pos = b.pnodes["torso"].global_position
			b.hp["torso"] = 0.0
			b.die()
		8:
			check(a.rag_limbs.has("arm_main") and a.rag_limbs.has("leg_a"), "disabled arm + leg went limp")
			check(a.rag_bodies.size() == 4, "4 rigid segments (%d)" % a.rag_bodies.size())
			check(b.rag_full and b.rag_bodies.size() == 10, "dead body is a full ragdoll (%d bodies)" % b.rag_bodies.size())
			check(b.rag_joints.size() == 9, "9 joints (%d)" % b.rag_joints.size())
		150:
			var tp: Vector3 = b.pnodes["torso"].global_position
			print("dead torso at ", tp, "  head ", b.pnodes["head"].global_position)
			check(tp.y < 0.6, "dead torso has fallen to the floor (y=%.2f)" % tp.y)
			var spread := 0.0
			for sn in b.rag_bodies:
				spread = maxf(spread, (b.rag_bodies[sn].global_position - tp).length())
			check(spread < 1.6, "ragdoll stays together (max %.2f m from torso)" % spread)
			check(is_finite(tp.x) and absf(tp.x) < 50.0, "no physics explosion")
			# limp leg should hang near the hip, not fly away
			var hip: Vector3 = a.rig.global_transform * Vector3(0.15, 0.74, 0)
			var shin: Vector3 = a.pnodes["leg_a_l"].global_position
			check(shin.distance_to(hip) < 0.9, "limp leg stays attached (%.2f m)" % shin.distance_to(hip))
			# hit test follows the ragdoll
			var h: Dictionary = a.ray_hit(a.pnodes["leg_a_u"].global_position + Vector3(0, 0, -5), Vector3(0, 0, 1), 20.0)
			print("ray vs limp thigh: ", h.get("seg", "none"))
			# reset restores everything
			b.reset_state()
		155:
			check(not b.rag_full and b.rag_bodies.is_empty(), "reset clears the ragdoll")
			check((b.pnodes["torso"] as Node3D).get_parent() == b.joints["torso"], "torso mesh back on the rig")
			check((b.pnodes["torso"] as Node3D).position == Vector3.ZERO, "torso mesh position restored")
			a.hp["arm_main"] = 100.0
			a.reset_state()
		160:
			check(a.rag_limbs.is_empty() and a.rag_bodies.is_empty(), "limp limbs restored on reset")
			print("FAILS: ", fails)
			quit()
	return false
