extends "res://scripts/body.gd"
## First-person player. The body is the same hit-part rig as the bots (so they can cripple
## you the same way); it is just hidden from your own camera.

const MOUSE_SENS := 0.0022

var look_yaw := 0.0
var look_pitch := 0.0
var recoil := Vector2.ZERO        # degrees, x = up, y = sideways
var recoil_hold := 0.0
var shake := 0.0
var cam: Camera3D
var vm: Node3D                    # viewmodel root (child of camera)
var vm_guns: Array = []
var vm_stock: MeshInstance3D
var vm_arms := {}
signal smoke_thrown(origin: Vector3, vel: Vector3)
var throw_cd := 0.0
var vm_scope: Node3D
var vm_bandage: Node3D
var vm_rings: Array = []
var vm_roll: MeshInstance3D
var wrap_arm := {"a": Vector3.ZERO, "b": Vector3.ZERO}
var wrap_hand := Vector3.ZERO
var scope_amt := 0.0              # 0..1, drives the scope overlay in the HUD
var cam_style := 0               # 0 = head camera, 1 = bodycam (chest mounted)
var vm_kick := 0.0
var flash: OmniLight3D
var flash_t := 0.0
var sens_mult := 1.0              # from the pause menu
var base_fov := 72.0              # vertical FOV, from the pause menu
var want_ads := false
var death_zoom := 0.0             # 0 = first person .. 1 = full third-person orbit
var death_yaw := 0.0
var death_pitch := -0.4
var death_eye := Vector3.ZERO
var was_dead := false


func _init() -> void:
	hide_from_view = true
	default_bandages = 3
	bandages = 3
	default_grenades = 2
	grenades = 2
	body_color = Color(0.2, 0.34, 0.65)


func _ready() -> void:
	super._ready()
	cam = Camera3D.new()
	cam.fov = base_fov
	cam.near = 0.03
	cam.cull_mask = 0xFFFFF ^ 4        # own torso and legs (layer 2) are visible; head, arms, guns (layer 3) are not
	add_child(cam)
	cam.make_current()
	_build_viewmodel()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and dead:
		var dm := event as InputEventMouseMotion
		death_yaw -= dm.relative.x * MOUSE_SENS * sens_mult
		death_pitch = clampf(death_pitch - dm.relative.y * MOUSE_SENS * sens_mult, -1.3, -0.05)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not is_down():
		var m := event as InputEventMouseMotion
		var k := MOUSE_SENS * sens_mult * (cam.fov / base_fov)   # slower when zoomed in
		look_yaw -= m.relative.x * k
		look_pitch = clampf(look_pitch - m.relative.y * k, -1.5, 1.5)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_CTRL or event.physical_keycode == KEY_C:
			crouching = not crouching


func reset_state() -> void:
	super.reset_state()
	look_yaw = 0.0
	look_pitch = 0.0
	recoil = Vector2.ZERO
	shake = 0.0
	death_zoom = 0.0
	was_dead = false
	cam.cull_mask = 0xFFFFF ^ 4        # back to the first-person mask after the third-person death view
	cam.fov = base_fov
	rotation = Vector3.ZERO


func throw_smoke() -> void:
	if grenades <= 0 or throw_cd > 0.0 or is_down() or locked or bandaging or reload_t > 0.0:
		return
	grenades -= 1
	throw_cd = 1.0
	switch_t = maxf(switch_t, 0.55)       # gun dips while you throw
	var d := view_dir()
	smoke_thrown.emit(cam.global_position + d * 0.5, d * 13.0 + Vector3.UP * 2.5 + velocity * 0.6)


func view_dir() -> Vector3:
	var b := Basis.from_euler(Vector3(look_pitch + deg_to_rad(recoil.x), look_yaw + deg_to_rad(recoil.y), 0.0))
	return b * Vector3.FORWARD


func think(dt: float) -> void:
	throw_cd = maxf(0.0, throw_cd - dt)
	if is_down():
		ads = move_toward(ads, 0.0, dt * 7.0)
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var mv := Vector2.ZERO
	if captured and not locked:
		mv.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		mv.y = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		want_jump = Input.is_physical_key_pressed(KEY_SPACE)
		want_walk = Input.is_physical_key_pressed(KEY_SHIFT)
		want_fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		want_ads = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if want_jump and crouching:
			crouching = false             # jumping stands you up first
			want_jump = false
	else:
		want_ads = false
	if reload_t > 0.0 or switch_t > 0.0 or bandaging:
		want_ads = false
	ads = move_toward(ads, 1.0 if want_ads else 0.0, dt * 7.0)
	move_input = mv
	rotation.y = look_yaw
	aim_dir = view_dir()
	recoil_hold -= dt
	if recoil_hold <= 0.0:
		recoil = recoil.move_toward(Vector2.ZERO, 14.0 * dt)


func _on_shot(w: Dictionary) -> void:
	# Counter-Strike-like spray: climbs, then wanders sideways
	var k: float = float(w.kick)
	var climb := minf(float(shot_count % 30), 12.0)
	recoil.x += k * (0.7 + climb * 0.05)
	recoil.y += randf_range(-0.25, 0.25) * k * (1.0 + climb * 0.15)
	recoil_hold = 0.12
	vm_kick = 0.06 if weapon == 0 else 0.09
	flash_t = 0.04


func _on_hit_taken(_res: Dictionary) -> void:
	recoil += Vector2(randf_range(2.0, 5.0), randf_range(-3.0, 3.0))
	recoil_hold = 0.2
	shake = 1.0


func fire_origin() -> Vector3:
	return cam.global_position


func muzzle_world() -> Vector3:
	var side := hand_sign() if gun_hand != "arm_off" else -hand_sign()
	return cam.global_transform * Vector3(0.16 * side, -0.14, -0.7 if weapon == 0 else -0.5)


# ------------------------------------------------------------- camera + viewmodel
func _process(dt: float) -> void:
	if cam == null:
		return
	if dead:
		_death_cam(dt)
		return
	elif was_dead:
		was_dead = false
		death_zoom = 0.0
		cam.cull_mask = 0xFFFFF ^ 4
	var woozy := 0.0
	if not dead:
		woozy = clampf((WOOZY_BLOOD - blood) / (WOOZY_BLOOD - PASSOUT_BLOOD), 0.0, 1.0)
	if unconscious:
		woozy = 1.0
	shake = lerpf(shake, 0.0, 1.0 - exp(-8.0 * dt))
	if is_down():
		ads = move_toward(ads, 0.0, dt * 7.0)
	var zoom: float = 0.62 if weapon == 0 else float(WEAPONS[weapon].get("zoom", 0.8))
	cam.fov = lerpf(base_fov, base_fov * zoom, ads)
	scope_amt = ads if weapon == 1 else 0.0
	var pitch := look_pitch + deg_to_rad(recoil.x) + sin(t * 0.7) * 0.03 * woozy
	var yaw := look_yaw + deg_to_rad(recoil.y)
	var roll := sin(t * 0.9) * 0.05 * woozy
	if is_down():
		pitch = clampf(-lean * 0.5, -1.0, 1.0) * 0.8
		yaw = rotation.y
		roll = 0.35 * fall_dir * clampf(absf(lean) - 0.5, 0.0, 1.0)
	var yb := Basis.from_euler(Vector3(0.0, yaw, 0.0))
	var anchor: Vector3
	if cam_style == 1:
		# bodycam: mounted on the chest, so you see your own shoulders and the hop/limp through the torso
		anchor = (pnodes["torso"] as Node3D).global_position + Vector3(0, 0.3, 0) + yb * Vector3(0, 0, -0.2)
	else:
		anchor = eye_pos() + yb * Vector3(0, 0.04, -0.1)       # just in front of the head
	cam.global_position = anchor + Vector3(
		sin(t * 1.3) * 0.04 * woozy + randf_range(-1, 1) * 0.02 * shake,
		cos(t * 1.1) * 0.04 * woozy + randf_range(-1, 1) * 0.02 * shake, 0.0)
	cam.global_basis = Basis.from_euler(Vector3(pitch, yaw, roll))
	_update_viewmodel(dt)
	flash_t = maxf(0.0, flash_t - dt)
	flash.visible = flash_t > 0.0


## After death: the camera leaves the head and swings out to a third-person orbit around the
## ragdoll. Mouse orbits it.
func _death_cam(dt: float) -> void:
	if not was_dead:
		was_dead = true
		death_zoom = 0.0
		death_yaw = look_yaw
		death_pitch = -0.4
		death_eye = cam.global_position
		cam.cull_mask = 0xFFFFF               # our own body is visible now
		shake = 0.0
	death_zoom = minf(1.0, death_zoom + dt / 1.1)
	var z := smoothstep(0.0, 1.0, death_zoom)
	var focus := (pnodes["torso"] as Node3D).global_position + Vector3(0, 0.25, 0)
	var back := Basis.from_euler(Vector3(death_pitch, death_yaw, 0.0)) * Vector3(0, 0, 1)
	var want := focus + back * 3.6
	var q := PhysicsRayQueryParameters3D.create(focus, want, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		want = focus + back * maxf(0.4, focus.distance_to(hit.position) - 0.25)
	var pos := death_eye.lerp(want, z)
	cam.global_position = pos
	var dir := focus - pos
	if dir.length() > 0.05:
		cam.look_at(pos + dir, Vector3.UP)
	cam.fov = lerpf(cam.fov, base_fov, 1.0 - exp(-6.0 * dt))
	vm.visible = false


func _make_mesh_box(size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.7
	mi.material_override = m
	return mi


func _build_viewmodel() -> void:
	vm = Node3D.new()
	cam.add_child(vm)
	var dark := Color(0.1, 0.1, 0.12)
	var rifle := Node3D.new()
	rifle.add_child(_make_mesh_box(Vector3(0.04, 0.055, 0.45), Vector3(0, 0, -0.15), dark))
	rifle.add_child(_make_mesh_box(Vector3(0.016, 0.016, 0.2), Vector3(0, 0.006, -0.46), dark))
	vm_stock = _make_mesh_box(Vector3(0.03, 0.05, 0.12), Vector3(0, -0.01, 0.1), Color(0.35, 0.22, 0.12))
	rifle.add_child(vm_stock)
	rifle.add_child(_make_mesh_box(Vector3(0.025, 0.06, 0.03), Vector3(0, -0.055, -0.01), dark))
	rifle.add_child(_make_mesh_box(Vector3(0.006, 0.02, 0.01), Vector3(0, 0.036, 0.02), dark))     # rear sight
	rifle.add_child(_make_mesh_box(Vector3(0.004, 0.026, 0.006), Vector3(0, 0.04, -0.42), dark))  # front post
	var pistol := Node3D.new()
	pistol.add_child(_make_mesh_box(Vector3(0.03, 0.045, 0.15), Vector3(0, 0, -0.05), dark))
	pistol.add_child(_make_mesh_box(Vector3(0.028, 0.065, 0.04), Vector3(0, -0.05, 0.0), dark))
	pistol.add_child(_make_mesh_box(Vector3(0.006, 0.014, 0.01), Vector3(0, 0.029, 0.04), dark))
	pistol.add_child(_make_mesh_box(Vector3(0.004, 0.018, 0.006), Vector3(0, 0.031, -0.115), dark))
	vm.add_child(rifle)
	vm.add_child(pistol)
	vm_guns = [rifle, pistol]
	for pn in ["arm_main", "arm_off"]:
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.05
		cm.height = 0.3
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.16, 0.2, 0.3)
		mi.material_override = m
		vm.add_child(mi)
		vm_arms[pn] = mi
	# scope on the pistol (hidden while aiming through it)
	vm_scope = Node3D.new()
	vm_scope.add_child(_make_mesh_box(Vector3(0.026, 0.026, 0.12), Vector3(0, 0.05, -0.05), Color(0.06, 0.06, 0.08)))
	vm_scope.add_child(_make_mesh_box(Vector3(0.012, 0.03, 0.012), Vector3(0, 0.03, -0.02), dark))
	pistol.add_child(vm_scope)
	# bandage: roll, strip and wrapped rings (shown while bandaging)
	vm_bandage = Node3D.new()
	vm.add_child(vm_bandage)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.92, 0.9, 0.82)
	cloth.roughness = 0.95
	for i in 12:
		var ring := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.058
		cy.bottom_radius = 0.058
		cy.height = 0.026
		ring.mesh = cy
		ring.material_override = cloth
		vm_bandage.add_child(ring)
		vm_rings.append(ring)
	vm_roll = MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 0.032
	rc.bottom_radius = 0.032
	rc.height = 0.05
	vm_roll.mesh = rc
	vm_roll.material_override = cloth
	vm_bandage.add_child(vm_roll)
	vm_bandage.visible = false
	flash = OmniLight3D.new()
	flash.light_color = Color(1.0, 0.8, 0.4)
	flash.light_energy = 3.0
	flash.omni_range = 6.0
	flash.position = Vector3(0.15, -0.08, -0.9)
	flash.visible = false
	vm.add_child(flash)


func _place_limb(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var dir := b - a
	var l := dir.length()
	if l < 0.001:
		return
	mi.position = (a + b) * 0.5
	mi.basis = Basis(Quaternion(Vector3.UP, dir / l))
	(mi.mesh as CapsuleMesh).height = l + 0.1


func _update_viewmodel(dt: float) -> void:
	vm_kick = lerpf(vm_kick, 0.0, 1.0 - exp(-18.0 * dt))
	var show := not dead and not unconscious and not locked
	vm.visible = show
	if not show:
		return
	var has_gun := gun_hand != ""
	_update_bandage_anim()
	vm_stock.visible = ads < 0.3          # stock would block the sight picture
	vm_scope.visible = ads < 0.3
	var side := hand_sign() if gun_hand != "arm_off" else -hand_sign()
	var w: Dictionary = WEAPONS[weapon]
	var dip := 0.0
	if switch_t > 0.0:
		dip += clampf(switch_t / 0.7, 0.0, 1.0) * 0.35
	if reload_t > 0.0:
		var f := 1.0 - reload_t / maxf(reload_total, 0.01)
		dip += sin(f * PI) * 0.3
	if bandaging:
		dip += 0.4
	var sp := clampf(hspeed() / RUN_SPEED, 0.0, 1.0)
	var bob := Vector3(sin(walk_phase) * 0.012, absf(cos(walk_phase)) * 0.014, 0.0) * sp
	var base := Vector3(0.2 * side, -0.2, -0.55) if weapon == 0 else Vector3(0.16 * side, -0.17, -0.45)
	if stagger > 0.0:
		base += Vector3(sin(t * 25.0) * 0.02, 0.0, 0.0)
	# aiming down sights: gun slides to the screen centre so the sights line up with the view
	var ads_pos := Vector3(0.0, -0.047, -0.4) if weapon == 0 else Vector3(0.0, -0.04, -0.34)
	base = base.lerp(ads_pos, ads)
	bob *= (1.0 - ads * 0.8)
	var gpos := base + bob + Vector3(0, -dip, vm_kick)
	for gi in 2:
		var g: Node3D = vm_guns[gi]
		g.visible = has_gun and gi == weapon and not bandaging
		g.position = gpos
		g.rotation = Vector3(vm_kick * 2.5 + dip * 0.6, 0, 0)
	# arms: the one holding the gun, the support hand (rifle), or a limp arm at the screen edge
	for pn in ["arm_main", "arm_off"]:
		var mi: MeshInstance3D = vm_arms[pn]
		var s := hand_sign() if pn == "arm_main" else -hand_sign()
		var mat := mi.material_override as StandardMaterial3D
		var a: Vector3
		var b: Vector3
		if bandaging:
			mat.albedo_color = Color(0.16, 0.2, 0.3)
			a = wrap_arm.a if pn == "arm_off" else Vector3(0.3 * s, -0.25, -0.2)
			b = wrap_arm.b if pn == "arm_off" else wrap_hand
		elif not part_ok(pn):
			a = Vector3(0.3 * s, -0.2, -0.2)
			b = Vector3(0.34 * s, -0.5, -0.2)
			mat.albedo_color = Color(0.25, 0.05, 0.05)
		else:
			mat.albedo_color = Color(0.16, 0.2, 0.3)
			if not has_gun:
				a = Vector3(0.3 * s, -0.2, -0.2)
				b = Vector3(0.34 * s, -0.5, -0.2)
			elif pn == gun_hand:
				a = Vector3(0.3 * s, -0.42, -0.2)
				b = gpos + Vector3(0, -0.03, 0.05)
			elif weapon == 0:
				a = Vector3(-0.28 * side, -0.42, -0.2)
				b = gpos + Vector3(0, -0.03, -0.2)
			else:
				a = Vector3(0.3 * s, -0.2, -0.2)
				b = Vector3(0.34 * s, -0.5, -0.2)
		_place_limb(mi, a, b)


## Bandage animation: the support forearm is held up in front of you and the main hand winds
## cloth around it, turn by turn, from the elbow towards the wrist.
func _update_bandage_anim() -> void:
	vm_bandage.visible = bandaging
	if not bandaging:
		return
	var f := clampf(1.0 - bandage_t / 2.2, 0.0, 1.0)
	var so := -hand_sign()                         # side of the wrapped (off) arm
	var pa := Vector3(0.24 * so, -0.15, -0.3)      # elbow end
	var pb := Vector3(0.03 * so, -0.04, -0.52)     # wrist end
	wrap_arm = {"a": pa, "b": pb}
	var axis := (pb - pa).normalized()
	var perp1 := axis.cross(Vector3.UP).normalized()
	var perp2 := axis.cross(perp1).normalized()
	var p := clampf(f / 0.88, 0.0, 1.0)           # winding progress; the last 12% is tucking the end in
	var turns := 6.0
	var ang := p * turns * TAU
	var along := lerpf(0.08, 0.95, p)
	var roll_pos := pa.lerp(pb, along) + (perp1 * cos(ang) + perp2 * sin(ang)) * 0.085
	wrap_hand = roll_pos + Vector3(0, -0.04, 0.03)
	vm_roll.position = roll_pos
	vm_roll.basis = Basis(Quaternion(Vector3.UP, axis)) * Basis(Vector3(0, 0, 1), ang)
	var n := vm_rings.size()
	for i in n:
		var ring: MeshInstance3D = vm_rings[i]
		var u := (float(i) + 0.5) / float(n)
		ring.visible = u * 0.95 + 0.04 <= p + 0.001
		if ring.visible:
			ring.position = pa.lerp(pb, lerpf(0.08, 0.95, u * 0.95 + 0.04))
			var tilt := Basis(perp1, 0.22 if i % 2 == 0 else -0.22)
			ring.basis = tilt * Basis(Quaternion(Vector3.UP, axis))
