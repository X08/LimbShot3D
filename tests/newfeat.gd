extends SceneTree
var main
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func say(s: String) -> void:
	print("NF ", s)
func shot(n: String) -> void:
	root.get_texture().get_image().save_png("/tmp/%s.png" % n)
func _process(_dt: float) -> bool:
	f += 1
	var p = main.player
	var B = load("res://scripts/body.gd")
	match f:
		5:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			say("armor=%.0f spawn_prot=%.1f grenades=%d weapons=%s" % [p.armor, p.spawn_prot, p.grenades, B.WEAPONS[0].mult])
			# spawn protection blocks damage
			var info := {"part": "torso", "zone": 0, "helmet": false, "seg": "torso", "pos": p.global_position}
			var r = p.take_hit(info, 1.0, Vector3.FORWARD)
			say("protected hit dmg=%.1f protected=%s" % [r.dmg, str(r.get("protected"))])
			p.spawn_prot = 0.0
			r = p.take_hit(info, 0.78, Vector3.FORWARD)
			say("armor hit dmg=%.1f (expect 15.6) armor=%.1f left torso=%.1f armor_flag=%s" % [r.dmg, p.armor, p.hp.torso, str(r.get("armor"))])
			# burst fire
			p.reset_state(); p.spawn_prot = 0.0
			p.ammo[0] = 30
			p.aim_dir = Vector3(0, 0, -1)
			p.fire_cd = 0.0
		6:
			var n0: int = p.shot_count
			p.want_fire = true
			p.try_fire()
			say("burst first round shots=%d burst_rem=%d" % [p.shot_count - n0, p.burst_rem])
		50:
			say("after 44 frames shots=%d (expect 3 then gap)" % p.shot_count)
		60:
			p.reset_state(); p.spawn_prot = 0.0
			p.bandages = 3
			p.bleed_damage = 100.0
			p.use_bandage()
			p.look_pitch = -0.5
		80: shot("nf_bandage_a")
		110: shot("nf_bandage_b")
		160:
			p.reset_state(); p.spawn_prot = 0.0
			p.look_pitch = 0.0
			p.switch_weapon(1)
		190:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_RIGHT
			e.pressed = true
			Input.parse_input_event(e)
		218: shot("nf_scope")
		219:
			var e2 := InputEventMouseButton.new()
			e2.button_index = MOUSE_BUTTON_RIGHT
			e2.pressed = false
			Input.parse_input_event(e2)
		221:
			p.switch_weapon(0)
			p.throw_smoke()
			say("grenades left=%d" % p.grenades)
		260: pass
		330: shot("nf_smoke_a")
		420:
			shot("nf_smoke_b")
			for q in 1:
				pass
			var sm := root.get_tree().get_nodes_in_group("smoke")
			say("smokes=%d" % sm.size())
			if sm.size() > 0:
				var sp: Vector3 = sm[0].global_position
				say("blocks through cloud: %s" % str(sm[0].blocks(sp + Vector3(-6, 1.3, 0), sp + Vector3(6, 1.3, 0))))
		421:
			var sm2 := root.get_tree().get_nodes_in_group("smoke")
			if sm2.size() > 0:
				var sp2: Vector3 = sm2[0].global_position
				say("age=%.1f blocks through cloud: %s ; clear line outside: %s" % [sm2[0].age, str(sm2[0].blocks(sp2 + Vector3(-6, 1.3, 0), sp2 + Vector3(6, 1.3, 0))), str(sm2[0].blocks(sp2 + Vector3(-6, 1.3, 8), sp2 + Vector3(6, 1.3, 8)))])
		422:
			main.load_map(1)
			p.global_position = main.Level.player_spawn()
			say("map now %s spawn=%s" % [main.Level.map_name(main.Level.map_idx), str(p.global_position)])
		440: shot("nf_map2")
		441:
			quit()
	return false
