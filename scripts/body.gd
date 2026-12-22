extends CharacterBody3D
## A humanoid made of six hit-parts: head (sphere), torso, 2 arms, 2 legs (capsules).
## Hitscan shots are tested against these shapes analytically (ray_hit), so the damage
## zones are exact and need no physics bodies. Player and Enemy extend this and only
## override think().
##
## Conventions: the body's origin is at the feet, -Z is forward, `lean` > 0 pitches the
## whole rig forward around the feet (kneeling, crawling, collapsing).

signal fired(shooter, origin, dir, muzzle, mult, range_m)
signal died(actor)
signal reload_started(actor)
signal stepped(actor)

const ZONES_SHADER := preload("res://shaders/zones.gdshader")

static var bleed_scale := 3.0   # debug: set from the pause menu

const GRAVITY := 22.0
const RUN_SPEED := 6.5
const JUMP_SPEED := 6.5

# ---------------------------------------------------------------- damage model
# A shot is a line. Its zone depends on how close that line passes to the limb's centre
# line (radially) and to the limb's middle (axially). n = 0 is dead centre, 1 is the edge.
const ZONE_RED := 0      # centre stripe: disables a limb outright / kills (torso, head)
const ZONE_YELLOW := 1   # two of these disable a limb
const ZONE_GREEN := 2    # graze / flesh wound
const ZONE_LIMITS := [0.5, 0.8, 1.0]    # keep in sync with shaders/zones.gdshader
const AXIAL_W := 0.35                      # how much "off-centre along the limb" counts
const ZONE_DAMAGE := [100.0, 50.0, 18.0]  # before weapon multiplier; parts have 100 hp
const ZONE_NAMES := ["RED", "YELLOW", "GREEN"]
const ZONE_COLORS := [Color(0.95, 0.15, 0.15), Color(1.0, 0.85, 0.1), Color(0.25, 0.9, 0.35)]
const HELMET_Y := 0.02    # head hits above this height (local) hit the helmet

const PART_ORDER := ["head", "torso", "arm_main", "arm_off", "leg_a", "leg_b"]   # parts that own hp
const PART_LABELS := {
	"head": "HEAD", "torso": "TORSO", "arm_main": "MAIN ARM",
	"arm_off": "OFF ARM", "leg_a": "R LEG", "leg_b": "L LEG",
}
# Hit/visual segments. Every limb is two capsules (upper + lower) joined at an elbow/knee.
# A hit on either segment damages the whole limb ("limb"). r = radius, seg = straight length
# between the capsule's two end-sphere centres. Zones are measured per segment, so the middle
# of the forearm is as "red" as the middle of the upper arm.
const SEGS := {
	"head": {"limb": "head", "r": 0.11, "seg": 0.0},
	"torso": {"limb": "torso", "r": 0.22, "seg": 0.22},
	"arm_main_u": {"limb": "arm_main", "r": 0.095, "seg": 0.27},
	"arm_main_l": {"limb": "arm_main", "r": 0.08, "seg": 0.26},
	"arm_off_u": {"limb": "arm_off", "r": 0.095, "seg": 0.27},
	"arm_off_l": {"limb": "arm_off", "r": 0.08, "seg": 0.26},
	"leg_a_u": {"limb": "leg_a", "r": 0.14, "seg": 0.30},
	"leg_a_l": {"limb": "leg_a", "r": 0.105, "seg": 0.33},
	"leg_b_u": {"limb": "leg_b", "r": 0.14, "seg": 0.30},
	"leg_b_l": {"limb": "leg_b", "r": 0.105, "seg": 0.33},
}
const SEG_ORDER := ["head", "torso", "arm_main_u", "arm_main_l", "arm_off_u", "arm_off_l",
	"leg_a_u", "leg_a_l", "leg_b_u", "leg_b_l"]
const HEAD_POS := Vector3(0, 1.65, 0)
const TORSO_POS := Vector3(0, 1.2, 0)
const SHOULDER_X := 0.32
const SHOULDER_Y := 1.43
const HIP_X := 0.15
const HIP_Y := 0.74
const ARM_REACH_1 := 0.27     # shoulder -> elbow
const ARM_REACH_2 := 0.34     # elbow -> hand

# Bleeding: once total damage received passes BLEED_THRESHOLD you start losing blood.
const BLEED_THRESHOLD := 60.0
const BLEED_PER_DAMAGE := 0.02
const BLOOD_REGEN := 0.6
# Life: one pool. Damage you take and blood you lose both come out of it.
const LIFE_PER_DAMAGE := 0.2
const HOP_SPEED := 2.9
const SPAWN_PROT := 2.0        # seconds of invulnerability after (re)spawning; ends when you fire
const ARMOR_MAX := 100.0
const ARMOR_PASS := 0.2        # armor lets 20% of the damage through
const ARMOR_WEAR := 0.25       # armor points lost per point of raw damage absorbed
static var armor_on := true
const PASSOUT_BLOOD := 12.0
const WAKE_BLOOD := 22.0
const WOOZY_BLOOD := 45.0

const WEAPONS := [
	{"name": "Rifle", "interval": 0.075, "mult": 0.78, "spread": 0.35, "mag": 30, "reload": 2.4,
		"auto": true, "kick": 0.7, "range": 200.0, "len": 0.75, "burst": 3, "burst_gap": 0.38},
	{"name": "Scoped pistol", "interval": 0.22, "mult": 0.54, "spread": 0.6, "mag": 13, "reload": 1.8,
		"auto": false, "kick": 1.0, "range": 140.0, "len": 0.28, "zoom": 0.3, "ads_spread": 0.3},
]

# ----------------------------------------------------------------------- state
var hide_from_view := false     # player: own body is not drawn for the first-person camera
var body_color := Color(0.5, 0.35, 0.3)

var hp := {"head": 100.0, "torso": 100.0, "arm_main": 100.0, "arm_off": 100.0,
	"leg_a": 100.0, "leg_b": 100.0}
var blood := 100.0
var total_damage := 0.0
var bleed_damage := 0.0
var dead := false
var unconscious := false
var dead_time := 0.0

var stagger := 0.0
var fall_timer := 0.0
var flinch := 0.0
var lean := 0.0
var rig_drop := 0.0
var fall_dir := 1.0
var last_hit_dir := Vector3.ZERO
var walk_phase := 0.0
var trip_timer := 3.0
var woozy_timer := 2.0
var t := 0.0

var weapon := 0
var ammo := [30, 13]
var gun_hand := "arm_main"
var fire_cd := 0.0
var fire_latch := false
var switch_t := 0.0
var reload_t := 0.0
var reload_total := 1.0
var reload_w := 0
var shot_count := 0

var armor := 0.0
var spawn_prot := 0.0
var burst_rem := 0
var grenades := 0
var default_grenades := 0
var vest: MeshInstance3D
var bar_until := 0.0               # enemy health bar stays visible until this clock time
var bandages := 0
var bandaging := false
var bandage_t := 0.0

# inputs, set by think() each physics frame
var move_input := Vector2.ZERO     # x = strafe right, y = forward
var want_jump := false
var want_fire := false
var want_walk := false
var aim_dir := Vector3(0, 0, -1)

var left_handed := false         # main hand is the left one
var hb_ghost := 100.0            # lagging blood value, for the health-bar "recently lost" chunks
var invincible := false          # debug, set from the pause menu
var default_bandages := 0
var crouching := false           # toggle state
var crouch_amt := 0.0            # 0 standing .. 1 fully crouched (smoothed)
var ads := 0.0                   # 0 hip .. 1 aiming down sights (set by the player)

var puppet := false              # network puppet: state comes from the owning peer, no local simulation
var locked := false              # input locked (intermission, lobby)
var last_attacker := -1          # peer id of whoever hurt us last (multiplayer scoring)
var last_hit_pos := Vector3.ZERO
var last_hit_seg := ""
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_vel := Vector3.ZERO
var net_floor := true
var net_first := true

var shape_node: CollisionShape3D
var rig: Node3D
var joints := {}
var pnodes := {}
var mats := {}
var guns: Array = []
var helmet: MeshInstance3D


func _ready() -> void:
	_build_rig()
	armor = ARMOR_MAX if armor_on else 0.0
	spawn_prot = SPAWN_PROT
	_refresh_colors()
	_update_pose()


func _build_rig() -> void:
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	shape_node = cs
	collision_layer = 2
	collision_mask = 1
	rig = Node3D.new()
	add_child(rig)
	var vis_layer := 2 if hide_from_view else 1
	for sn in SEG_ORDER:
		var def: Dictionary = SEGS[sn]
		var r: float = def.r
		var seg: float = def.seg
		var limb: String = def.limb
		var parent: Node3D
		var offset := Vector3.ZERO
		if sn == "head" or sn == "torso":
			var j := Node3D.new()
			j.position = HEAD_POS if sn == "head" else TORSO_POS
			rig.add_child(j)
			joints[sn] = j
			parent = j
		elif sn.ends_with("_u"):
			var j := Node3D.new()
			if limb.begins_with("arm"):
				j.position = Vector3(SHOULDER_X if limb == "arm_main" else -SHOULDER_X, SHOULDER_Y, 0)
			else:
				j.position = Vector3(HIP_X if limb == "leg_a" else -HIP_X, HIP_Y, 0)
			rig.add_child(j)
			joints[limb] = j
			parent = j
			offset = Vector3(0, -seg * 0.5, 0)
		else:
			var up_seg: float = SEGS[limb + "_u"].seg
			var ej := Node3D.new()
			ej.position = Vector3(0, -up_seg, 0)
			(joints[limb] as Node3D).add_child(ej)
			joints[limb + "_e"] = ej          # elbow or knee
			parent = ej
			offset = Vector3(0, -seg * 0.5, 0)
		var n := Node3D.new()
		n.position = offset
		parent.add_child(n)
		var mi := MeshInstance3D.new()
		if seg <= 0.0:
			var sm := SphereMesh.new()
			sm.radius = r
			sm.height = r * 2.0
			sm.radial_segments = 20
			sm.rings = 10
			mi.mesh = sm
		else:
			var cm := CapsuleMesh.new()
			cm.radius = r
			cm.height = seg + r * 2.0
			cm.radial_segments = 16
			cm.rings = 6
			mi.mesh = cm
		var mat := ShaderMaterial.new()
		mat.shader = ZONES_SHADER
		mat.set_shader_parameter("radius", r)
		mat.set_shader_parameter("half_len", seg * 0.5)
		mat.set_shader_parameter("axial_w", AXIAL_W)
		mat.set_shader_parameter("overlay", 0.0)
		mi.material_override = mat
		mi.layers = (4 if (hide_from_view and (sn == "head" or sn.begins_with("arm"))) else vis_layer)
		n.add_child(mi)
		pnodes[sn] = n
		mats[sn] = mat
	# helmet: dark cap on the upper head; shots that land above HELMET_Y are stopped
	helmet = MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.125
	hm.height = 0.125
	hm.is_hemisphere = true
	helmet.mesh = hm
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.2, 0.23, 0.2)
	hmat.roughness = 0.6
	helmet.material_override = hmat
	helmet.position = Vector3(0, HELMET_Y, 0)
	helmet.layers = 4 if hide_from_view else vis_layer
	pnodes["head"].add_child(helmet)
	# body armor vest: a slightly fatter dark shell over the torso, hidden once the armor is gone
	vest = MeshInstance3D.new()
	var vm_ := CapsuleMesh.new()
	vm_.radius = 0.236
	vm_.height = 0.22 + 0.472 - 0.12
	vm_.radial_segments = 16
	vm_.rings = 6
	vest.mesh = vm_
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.14, 0.16, 0.14)
	vmat.roughness = 0.8
	vest.material_override = vmat
	vest.position = Vector3(0, 0.03, 0)
	vest.layers = vis_layer
	pnodes["torso"].add_child(vest)
	vest.visible = armor_on
	# guns (third person model): origin at the grip, barrel along -Z
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.1, 0.1, 0.12)
	for gi in 2:
		var g := Node3D.new()
		var parts: Array = []
		if gi == 0:
			parts = [[Vector3(0.06, 0.09, 0.7), Vector3(0, 0, -0.25)], [Vector3(0.025, 0.025, 0.28), Vector3(0, 0.01, -0.74)],
				[Vector3(0.05, 0.12, 0.22), Vector3(0, -0.02, 0.2)]]
		else:
			parts = [[Vector3(0.045, 0.07, 0.22), Vector3(0, 0, -0.08)], [Vector3(0.04, 0.1, 0.06), Vector3(0, -0.07, 0.0)],
				[Vector3(0.03, 0.035, 0.16), Vector3(0, 0.06, -0.06)]]
		for gp in parts:
			var gm := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = gp[0]
			gm.mesh = bm
			gm.position = gp[1]
			gm.material_override = gmat
			gm.layers = 4 if hide_from_view else vis_layer
			g.add_child(gm)
		rig.add_child(g)
		guns.append(g)


func _refresh_colors() -> void:
	var skin := Color(0.9, 0.72, 0.58)
	for sn in SEG_ORDER:
		var limb: String = SEGS[sn].limb
		var upper: bool = sn.ends_with("_u")
		var base: Color
		match limb:
			"head": base = skin
			"torso": base = body_color
			"arm_main", "arm_off":
				base = body_color.lightened(0.08)
				if not upper: base = base.lerp(skin, 0.45)
			_: base = body_color.darkened(0.3 if upper else 0.42)
		var c := base
		if limb != "head":
			var frac := clampf(float(hp[limb]) / 100.0, 0.0, 1.0)
			c = base.lerp(Color(0.55, 0.05, 0.05), (1.0 - frac) * 0.55)
			if frac <= 0.0:
				c = c.lerp(Color(0.12, 0.02, 0.02), 0.6)
		if dead:
			c = c.darkened(0.3)
		(mats[sn] as ShaderMaterial).set_shader_parameter("base_color", c)


func set_zone_overlay(on: bool) -> void:
	for sn in SEG_ORDER:
		(mats[sn] as ShaderMaterial).set_shader_parameter("overlay", 1.0 if (on and not dead) else 0.0)


# ------------------------------------------------------------------ simple queries
func is_down() -> bool:
	return dead or unconscious


func is_crouched() -> bool:
	return crouching and legs_ok() == 2 and not is_down() and fall_timer <= 0.0


func reset_state() -> void:
	ragdoll_clear()
	for pn in PART_ORDER:
		hp[pn] = 100.0
	blood = 100.0
	hb_ghost = 100.0
	total_damage = 0.0
	bleed_damage = 0.0
	dead = false
	unconscious = false
	dead_time = 0.0
	stagger = 0.0
	fall_timer = 0.0
	flinch = 0.0
	lean = 0.0
	rig_drop = 0.0
	fall_dir = 1.0
	last_hit_dir = Vector3.ZERO
	weapon = 0
	ammo = [30, 13]
	gun_hand = "arm_main"
	fire_cd = 0.0
	switch_t = 0.0
	reload_t = 0.0
	bandaging = false
	bandages = default_bandages
	armor = ARMOR_MAX if armor_on else 0.0
	spawn_prot = SPAWN_PROT
	burst_rem = 0
	grenades = default_grenades
	crouching = false
	crouch_amt = 0.0
	ads = 0.0
	velocity = Vector3.ZERO
	collision_layer = 2
	_refresh_colors()
	set_zone_overlay(false)
	_update_pose()


func part_ok(pn: String) -> bool:
	return float(hp[pn]) > 0.0


func legs_ok() -> int:
	return int(part_ok("leg_a")) + int(part_ok("leg_b"))


func arms_ok() -> int:
	return int(part_ok("arm_main")) + int(part_ok("arm_off"))


func hand_sign() -> float:
	return -1.0 if left_handed else 1.0


func bleed_rate() -> float:
	return maxf(0.0, bleed_damage - BLEED_THRESHOLD) * BLEED_PER_DAMAGE * bleed_scale


func hspeed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func move_speed() -> float:
	var s := RUN_SPEED * (0.5 if want_walk else 1.0)
	s *= lerpf(1.0, 0.5, crouch_amt)
	s *= lerpf(1.0, 0.7, ads)
	match legs_ok():
		1: s *= 0.42
		0: s *= 0.15
	if blood < 35.0: s *= 0.8
	if blood < 22.0: s *= 0.7
	return s


func arm_aims(pn: String) -> bool:
	if is_down() or gun_hand == "" or not part_ok(pn):
		return false
	if weapon == 0:
		return true            # rifle needs both arms
	return pn == gun_hand


func can_shoot() -> bool:
	return not is_down() and gun_hand != "" and switch_t <= 0.0 and reload_t <= 0.0 \
		and fall_timer <= 0.0 and not bandaging


func spread_deg() -> float:
	var w: Dictionary = WEAPONS[weapon]
	var s: float = w.spread
	if not part_ok("arm_main"): s *= 2.4              # shooting with the off hand
	s += hspeed() / RUN_SPEED * 2.0                   # moving
	if not is_on_floor(): s += 4.0
	if stagger > 0.0: s += 6.0
	if flinch > 0.0: s += 4.0 * flinch / 0.3
	if legs_ok() < 2: s += 1.0
	if blood < WOOZY_BLOOD: s += (WOOZY_BLOOD - blood) * 0.12
	s *= lerpf(1.0, 0.8, crouch_amt)
	s *= lerpf(1.0, float(w.get("ads_spread", 0.5)), ads)
	return s


func fire_origin() -> Vector3:
	return eye_pos()


func eye_pos() -> Vector3:
	return (pnodes["head"] as Node3D).global_position


func muzzle_world() -> Vector3:
	var w: Dictionary = WEAPONS[weapon]
	var g: Node3D = guns[weapon]
	return g.global_transform * Vector3(0, 0, -float(w.len))


# ---------------------------------------------------------------- hit testing
## Ray vs capsule (a-b = axis end-sphere centres, r = radius). Returns distance or -1.
func _ray_capsule(o: Vector3, d: Vector3, pa: Vector3, pb: Vector3, r: float) -> float:
	var ba := pb - pa
	var oa := o - pa
	var baba := ba.dot(ba)
	if baba < 1e-8:
		var b0 := d.dot(oa)
		var c0 := oa.dot(oa) - r * r
		var h0 := b0 * b0 - c0
		if h0 < 0.0:
			return -1.0
		var t0 := -b0 - sqrt(h0)
		return t0 if t0 >= 0.0 else -1.0
	var bard := ba.dot(d)
	var baoa := ba.dot(oa)
	var rdoa := d.dot(oa)
	var oaoa := oa.dot(oa)
	var a := baba - bard * bard
	var b := baba * rdoa - baoa * bard
	var c := baba * oaoa - baoa * baoa - r * r * baba
	var h := b * b - a * c
	if h >= 0.0 and a > 1e-8:
		var tt := (-b - sqrt(h)) / a
		var y := baoa + tt * bard
		if y > 0.0 and y < baba:
			return tt if tt >= 0.0 else -1.0
		var oc := oa if y <= 0.0 else o - pb
		var b2 := d.dot(oc)
		var c2 := oc.dot(oc) - r * r
		var h2 := b2 * b2 - c2
		if h2 > 0.0:
			var t2 := -b2 - sqrt(h2)
			return t2 if t2 >= 0.0 else -1.0
	elif a <= 1e-8:
		# ray parallel to the axis: only the end caps can be hit
		for c3 in [pa, pb]:
			var oc3: Vector3 = o - c3
			var b3 := d.dot(oc3)
			var h3 := b3 * b3 - (oc3.dot(oc3) - r * r)
			if h3 > 0.0:
				var t3 := -b3 - sqrt(h3)
				if t3 >= 0.0:
					return t3
	return -1.0


## Returns {part, seg, t, zone, n, helmet, pos} for the nearest hit segment within max_t, or {}.
## `part` is the limb that owns the hp (arm_main, leg_a...), `seg` the capsule that was hit.
func ray_hit(o: Vector3, d: Vector3, max_t: float) -> Dictionary:
	# cheap reject: a prone body is at most ~2m long around its feet
	var c := global_position + Vector3(0, 0.9, 0)
	if (c - o).cross(d).length() > 2.2:
		return {}
	var best := {}
	var best_t := max_t
	for sn in SEG_ORDER:
		var node: Node3D = pnodes[sn]
		var def: Dictionary = SEGS[sn]
		var r: float = def.r
		var half: float = float(def.seg) * 0.5
		var ctr := node.global_position
		var ax := node.global_transform.basis.y.normalized()
		var pa := ctr - ax * half
		var pb := ctr + ax * half
		var th := _ray_capsule(o, d, pa, pb, r)
		if th < 0.0 or th >= best_t:
			continue
		# closest approach between the ray line and the axis segment
		var ba := pb - pa
		var e := ba.dot(ba)
		var rr := o - pa
		var dist: float
		var axial := 0.0
		if e < 1e-8:
			var s0 := maxf(0.0, -rr.dot(d))
			dist = (o + d * s0 - pa).length()
		else:
			var b := d.dot(ba)
			var cc := d.dot(rr)
			var f := ba.dot(rr)
			var denom := e - b * b
			var u := (f - b * cc) / denom if denom > 1e-6 else 0.5
			u = clampf(u, 0.0, 1.0)
			var s1 := maxf(0.0, u * b - cc)
			dist = (o + d * s1 - (pa + ba * u)).length()
			axial = (u - 0.5) * sqrt(e) / (0.5 * sqrt(e) + r)
		var n := sqrt(pow(dist / r, 2.0) + pow(AXIAL_W * axial, 2.0))
		var zone := ZONE_GREEN
		if n <= ZONE_LIMITS[0]: zone = ZONE_RED
		elif n <= ZONE_LIMITS[1]: zone = ZONE_YELLOW
		var hp_pos := o + d * th
		var is_helmet: bool = (sn == "head") and node.to_local(hp_pos).y > HELMET_Y
		best_t = th
		best = {"part": def.limb, "seg": sn, "t": th, "zone": zone, "n": n, "helmet": is_helmet, "pos": hp_pos}
	return best


# ---------------------------------------------------------------------- damage
func take_hit(info: Dictionary, mult: float, bullet_dir: Vector3) -> Dictionary:
	var pn: String = info.part
	var res := {"part": pn, "zone": info.zone, "helmet": false, "killed": false, "dmg": 0.0, "disabled": false,
		"before": float(hp[pn]), "left": float(hp[pn]), "life": blood}
	if dead or invincible or spawn_prot > 0.0:
		res["protected"] = spawn_prot > 0.0
		return res
	last_hit_dir = bullet_dir
	last_hit_pos = info.get("pos", global_position + Vector3(0, 1.2, 0))
	last_hit_seg = String(info.get("seg", ""))
	velocity += Vector3(bullet_dir.x, 0, bullet_dir.z) * 0.8
	if pn == "head":
		if info.helmet:
			res.helmet = true
			stagger = maxf(stagger, 0.35)
			flinch = 0.3
			_on_hit_taken(res)
			return res
		res.killed = true
		res.dmg = 999.0
		res.left = 0.0
		res.life = 0.0
		hp["head"] = 0.0
		die()
		_on_hit_taken(res)
		return res
	var before: float = hp[pn]
	var dmg: float = float(ZONE_DAMAGE[info.zone]) * mult
	if pn == "torso" and armor > 0.0:
		res["armor"] = true
		armor = maxf(0.0, armor - dmg * ARMOR_WEAR)
		dmg *= ARMOR_PASS
		if armor <= 0.0:
			res["armor_broke"] = true
	hp[pn] = maxf(0.0, before - dmg)
	var applied: float = before - float(hp[pn])
	res.left = float(hp[pn])
	total_damage += applied
	bleed_damage += applied
	blood = maxf(0.0, blood - applied * LIFE_PER_DAMAGE)     # damage drains the same life bar as bleeding
	res.life = blood
	res.dmg = applied
	flinch = 0.3
	var just_disabled: bool = before > 0.0 and float(hp[pn]) <= 0.0
	res.disabled = just_disabled
	if pn == "torso":
		if float(hp[pn]) <= 0.0:
			res.killed = true
			die()
		else:
			stagger = maxf(stagger, 0.25)
	elif pn.begins_with("leg"):
		if just_disabled:
			fall_timer = 0.9            # leg gives out, target drops to a knee
			stagger = 0.0
		else:
			stagger = maxf(stagger, 0.45)
	else:
		stagger = maxf(stagger, 0.15)
	if blood <= 0.0 and not dead:
		res.killed = true
		die()
	_refresh_colors()
	_on_hit_taken(res)
	return res


## Presentation-only reaction on a puppet when the owning peer reports a hit on it.
func puppet_react(info: Dictionary, res: Dictionary, bullet_dir: Vector3) -> void:
	last_hit_dir = bullet_dir
	last_hit_pos = info.get("pos", global_position + Vector3(0, 1.2, 0))
	last_hit_seg = String(info.get("seg", ""))
	if res.helmet:
		stagger = maxf(stagger, 0.35)
	elif res.killed and not dead:
		die()
	else:
		flinch = 0.3
		stagger = maxf(stagger, 0.25 if res.part == "torso" else 0.15)


func die() -> void:
	if dead:
		return
	dead = true
	bandaging = false
	reload_t = 0.0
	collision_layer = 0
	if last_hit_dir.length() > 0.0:
		var fwd := -global_transform.basis.z
		fall_dir = 1.0 if last_hit_dir.dot(fwd) > 0.0 else -1.0
	_refresh_colors()
	set_zone_overlay(false)
	ragdoll_full()
	died.emit(self)


func use_bandage() -> void:
	if bandages <= 0 or bandaging or is_down() or bleed_rate() <= 0.0:
		return
	bandaging = true
	bandage_t = 2.2


func _on_hit_taken(_res: Dictionary) -> void:
	pass


func _on_shot(_w: Dictionary) -> void:
	pass


# ------------------------------------------------------------------- weapons
func switch_weapon(w: int) -> void:
	if w == weapon or is_down():
		return
	if w == 0 and arms_ok() < 2:
		return                           # can't hold a rifle with one arm
	weapon = w
	switch_t = 0.5
	reload_t = 0.0
	burst_rem = 0


func start_reload() -> void:
	if reload_t > 0.0 or is_down() or gun_hand == "" or switch_t > 0.0:
		return
	var w: Dictionary = WEAPONS[weapon]
	if int(ammo[weapon]) >= int(w.mag):
		return
	reload_total = float(w.reload) * (1.6 if not part_ok("arm_main") else 1.0)
	reload_t = reload_total
	reload_w = weapon
	reload_started.emit(self)


func try_fire() -> bool:
	if not can_shoot() or fire_cd > 0.0 or burst_rem > 0:
		return false
	var w: Dictionary = WEAPONS[weapon]
	if not w.auto and fire_latch:
		return false
	if int(ammo[weapon]) <= 0:
		start_reload()
		return false
	var ok := _fire_round()
	if ok and int(w.get("burst", 0)) > 1:
		burst_rem = int(w.burst) - 1
	return ok


## One bullet: ammo, spread, recoil (via _on_shot) and the fired signal.
func _fire_round() -> bool:
	var w: Dictionary = WEAPONS[weapon]
	if int(ammo[weapon]) <= 0:
		return false
	ammo[weapon] = int(ammo[weapon]) - 1
	spawn_prot = 0.0                      # shooting ends spawn protection
	fire_cd = float(w.interval) * (1.7 if not part_ok("arm_main") else 1.0)
	fire_latch = true
	var sp := deg_to_rad(spread_deg())
	var ang := randf_range(0.0, TAU)
	var rad := sp * sqrt(randf())
	var up := Vector3.UP if absf(aim_dir.y) < 0.99 else Vector3.FORWARD
	var basis := Basis.looking_at(aim_dir, up)
	var dir := (basis * Vector3(sin(rad) * cos(ang), sin(rad) * sin(ang), -cos(rad))).normalized()
	shot_count += 1
	flinch = maxf(flinch, 0.08)
	_on_shot(w)
	fired.emit(self, fire_origin(), dir, muzzle_world(), float(w.mult), float(w.range))
	return true


# -------------------------------------------------------------------- per frame
func think(_dt: float) -> void:
	pass


func _physics_process(dt: float) -> void:
	if puppet:
		_puppet_step(dt)
		return
	move_input = Vector2.ZERO
	want_jump = false
	want_fire = false
	want_walk = false
	if not dead:
		think(dt)
	_step(dt)


func _step(dt: float) -> void:
	t += dt
	fire_cd = maxf(0.0, fire_cd - dt)
	switch_t = maxf(0.0, switch_t - dt)
	stagger = maxf(0.0, stagger - dt)
	fall_timer = maxf(0.0, fall_timer - dt)
	flinch = maxf(0.0, flinch - dt)
	spawn_prot = maxf(0.0, spawn_prot - dt)
	if not want_fire:
		fire_latch = false
	if dead:
		dead_time += dt
	else:
		_update_blood(dt)
	if is_down():
		bandaging = false
		reload_t = 0.0
	else:
		_update_loadout(dt)
		if burst_rem > 0:
			if not can_shoot() or int(ammo[weapon]) <= 0:
				burst_rem = 0
			elif fire_cd <= 0.0:
				_fire_round()
				burst_rem -= 1
				if burst_rem == 0:
					fire_cd = float(WEAPONS[weapon].get("burst_gap", 0.3)) * (1.7 if not part_ok("arm_main") else 1.0)
		elif want_fire:
			try_fire()
	if blood >= hb_ghost:
		hb_ghost = blood
	else:
		hb_ghost = move_toward(hb_ghost, blood, 14.0 * dt)
	_update_movement(dt)
	_update_lean(dt)
	_update_pose()
	_check_ragdoll()


func _update_blood(dt: float) -> void:
	var rate := bleed_rate()
	if rate > 0.0:
		blood -= rate * dt
	else:
		blood = minf(100.0, blood + BLOOD_REGEN * dt)
	if blood <= 0.0:
		blood = 0.0
		die()
		return
	if not unconscious and blood < PASSOUT_BLOOD:
		unconscious = true
		fall_dir = 1.0
	elif unconscious and blood >= WAKE_BLOOD:
		unconscious = false


func _update_loadout(dt: float) -> void:
	# the gun moves to the other hand when the main arm goes
	var nh := ""
	if part_ok("arm_main"): nh = "arm_main"
	elif part_ok("arm_off"): nh = "arm_off"
	if nh != gun_hand:
		if gun_hand != "" and nh != "":
			switch_t = maxf(switch_t, 0.9)
		gun_hand = nh
	# rifle needs both arms, so fall back to the pistol
	if weapon == 0 and arms_ok() < 2:
		weapon = 1
		switch_t = maxf(switch_t, 0.7)
		reload_t = 0.0
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			reload_t = 0.0
			ammo[reload_w] = int(WEAPONS[reload_w].mag)
	if bandaging:
		bandage_t -= dt
		if bandage_t <= 0.0:
			bandaging = false
			bandages -= 1
			bleed_damage = minf(bleed_damage, BLEED_THRESHOLD)


func _update_movement(dt: float) -> void:
	var free := not is_down() and fall_timer <= 0.0
	var wish := Vector3.ZERO
	if free:
		var fwd := -global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := global_transform.basis.x
		right.y = 0.0
		right = right.normalized()
		var mi := move_input.limit_length(1.0)
		wish = (right * mi.x + fwd * mi.y) * move_speed()
		if stagger > 0.0:
			wish *= 0.25
	var on_floor := is_on_floor()
	var accel := 38.0 if on_floor else 5.0
	if not free: accel = 20.0
	var hv := Vector2(velocity.x, velocity.z).move_toward(Vector2(wish.x, wish.z), accel * dt)
	velocity.x = hv.x
	velocity.z = hv.y
	if free and on_floor and want_jump and legs_ok() == 2 and crouch_amt < 0.3:
		velocity.y = JUMP_SPEED
	hop_cd -= dt
	if free and on_floor and legs_ok() == 1 and move_input.length() > 0.1 and hop_cd <= 0.0 and crouch_amt < 0.5:
		velocity.y = HOP_SPEED               # one leg: you hop
		hop_cd = 0.12
	if not on_floor:
		velocity.y -= GRAVITY * dt
	elif velocity.y < 0.0:
		velocity.y = -0.5
	move_and_slide()
	# limp trips and woozy stumbles
	if free and on_floor and move_input.length() > 0.1:
		if legs_ok() == 1:
			trip_timer -= dt
			if trip_timer <= 0.0:
				stagger = 0.5
				trip_timer = randf_range(1.8, 3.8)
		if blood < 22.0:
			woozy_timer -= dt
			if woozy_timer <= 0.0:
				stagger = 0.45
				woozy_timer = randf_range(1.2, 2.5)
	if on_floor:
		walk_phase += hspeed() / RUN_SPEED * dt * 9.0
		if legs_ok() == 1:
			if not was_floor and hspeed() > 0.5 and not dead and not unconscious:
				stepped.emit(self)          # a hop lands: one footstep
		else:
			_check_step()
	was_floor = on_floor


func _update_lean(dt: float) -> void:
	var lt := 0.0
	var drop := 0.0
	crouch_amt = move_toward(crouch_amt, 1.0 if is_crouched() else 0.0, dt * 6.0)
	if shape_node != null:
		var h := lerpf(1.8, 1.3, crouch_amt)
		(shape_node.shape as CapsuleShape3D).height = h
		shape_node.position.y = h * 0.5
	if dead:
		lt = 1.45 * fall_dir
	elif unconscious:
		lt = 1.4 * fall_dir + sin(t * 3.0) * 0.05
	elif fall_timer > 0.0:
		lt = 0.3
		drop = 0.29
	elif legs_ok() == 0:
		lt = 1.3
	elif stagger > 0.0:
		lt = 0.25 + sin(t * 18.0) * 0.04
	elif legs_ok() == 1:
		lt = 0.07
	if crouch_amt > 0.0 and not is_down() and fall_timer <= 0.0:
		drop = maxf(drop, 0.26 * crouch_amt)
		lt += 0.15 * crouch_amt
	if not is_down() and blood < WOOZY_BLOOD:
		lt += sin(t * 1.7) * 0.04 * (WOOZY_BLOOD - blood) / 20.0
	var k := 1.0 - exp(-10.0 * dt)
	lean = lerpf(lean, lt, k)
	rig_drop = lerpf(rig_drop, drop, k)


# ------------------------------------------------------------------------ pose
func _look_basis(d: Vector3) -> Basis:
	var up := Vector3.UP if absf(d.y) < 0.98 else Vector3.FORWARD
	return Basis.looking_at(d, up)


## Two-bone IK. Rotates j_up (shoulder) and j_mid (elbow) so the hand reaches `target`
## (rig space). `pole` says which way the elbow bends.
func _ik_limb(j_up: Node3D, j_mid: Node3D, root: Vector3, target: Vector3, l1: float, l2: float, pole: Vector3) -> void:
	var to := target - root
	var raw := to.length()
	var u := to / raw if raw > 0.001 else Vector3.DOWN
	var dist := clampf(raw, absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pv := pole - u * pole.dot(u)
	pv = pv.normalized() if pv.length() > 0.001 else Vector3.RIGHT
	var elbow := root + u * a + pv * h
	var hand := root + u * dist
	var d1 := (elbow - root).normalized()
	var d2 := (hand - elbow).normalized()
	var b1 := Basis(Quaternion(Vector3.DOWN, d1))
	j_up.basis = b1
	j_mid.basis = Basis(Quaternion(Vector3.DOWN, b1.inverse() * d2))


func _update_pose() -> void:
	if vest != null:
		vest.visible = armor > 0.0
	if rig == null or rag_full:
		return
	var hs := hand_sign()
	var sw := sin(walk_phase)
	var speed_f := clampf(hspeed() / RUN_SPEED, 0.0, 1.0)
	var moving := (net_floor if puppet else is_on_floor()) and hspeed() > 0.3 and not is_down()
	var limp := legs_ok() == 1
	var lying := clampf((absf(lean) - 1.0) / 0.45, 0.0, 1.0)
	var airborne := (not net_floor) if puppet else (not is_on_floor())
	var good_side := 1.0 if part_ok("leg_b") else -1.0      # hopping: lean over the leg that still works
	var hop_lean := 0.0
	if limp and not is_down() and fall_timer <= 0.0 and (moving or airborne):
		hop_lean = 0.09 * good_side * (0.6 if airborne else 1.0)
	rig.rotation = Vector3(-lean, 0.0, hop_lean)
	rig.position = Vector3(0, -rig_drop + 0.14 * lying, 0)

	# ---- legs: thigh swing + knee bend (FK)
	var kneel := fall_timer > 0.0 and not is_down()
	var amp := 0.6 * speed_f if moving else 0.0
	var front_leg := "leg_a" if part_ok("leg_a") else "leg_b"
	for i in 2:
		var pn: String = "leg_a" if i == 0 else "leg_b"
		var phi := walk_phase + (0.0 if i == 0 else PI)
		var th := sin(phi) * amp
		var kn := -0.04 - (maxf(0.0, cos(phi)) * amp * 1.5 if moving else 0.0)
		if not part_ok(pn):
			th = -0.35 + (sw * 0.12 if moving else 0.0)      # hurt leg trails behind
			kn = -0.75
		elif limp and not is_down() and (moving or airborne):
			# hopping on the good leg: stiff and extended in the air, flexed to take the landing
			th = 0.22 if airborne else -0.05
			kn = -0.06 if airborne else -0.45
		if crouch_amt > 0.0 and not kneel and part_ok(pn):
			th = lerpf(th, 1.05, crouch_amt)                   # squat: thighs forward, shins back
			kn = lerpf(kn, -1.75, crouch_amt)
		if kneel:
			if pn == front_leg:
				th = 1.5
				kn = -1.6
			else:
				th = 0.35                                       # one knee on the ground
				kn = -1.7
		if legs_ok() == 0 and not is_down():
			th = -0.2                                           # crawling: legs dragged straight
			kn = -0.2
		(joints[pn] as Node3D).rotation = Vector3(th, 0, 0)
		(joints[pn + "_e"] as Node3D).rotation = Vector3(kn, 0, 0)

	# ---- arms: IK to the gun grip / support grip, or hang / clutch when hurt
	var d := (rig.global_transform.basis.inverse() * aim_dir).normalized()
	var rv := d.cross(Vector3.UP)
	rv = rv.normalized() if rv.length() > 0.05 else Vector3.RIGHT
	var gside := hs if gun_hand != "arm_off" else -hs
	var grip := Vector3(0, 1.38, 0) + d * 0.36 + rv * 0.06 * gside
	var have_gun := gun_hand != "" and not is_down()
	for pn in ["arm_main", "arm_off"]:
		var sgn := hs if pn == "arm_main" else -hs
		var jt := joints[pn] as Node3D
		jt.position = Vector3(SHOULDER_X * sgn, SHOULDER_Y, 0)
		var target: Vector3
		var pole := Vector3(sgn * 0.8, -0.6, 0.3)
		if not part_ok(pn):
			target = Vector3(sgn * 0.10, 1.2, -0.22)                   # clutched against the body
		elif have_gun and pn == gun_hand:
			target = grip
			pole = Vector3(sgn * 0.7, -0.8, 0.2)
		elif have_gun:
			if weapon == 0:
				target = grip + d * 0.1 + Vector3.DOWN * 0.04 - rv * 0.03 * gside   # support hand on the forend
			else:
				target = grip + Vector3.DOWN * 0.04 - rv * 0.05 * gside  # both hands on the pistol
			pole = Vector3(sgn * 0.7, -0.8, 0.2)
		else:
			var sa := sw * 0.45 * speed_f * (1.0 if pn == "arm_main" else -1.0) if moving else 0.0
			target = jt.position + Vector3(sgn * 0.03, -0.55 * cos(sa), -0.55 * sin(sa))
		_ik_limb(jt, joints[pn + "_e"] as Node3D, jt.position, target, ARM_REACH_1, ARM_REACH_2, pole)

	(joints["head"] as Node3D).rotation = Vector3(clampf(asin(clampf(aim_dir.y, -1.0, 1.0)), -0.7, 0.7) * 0.5, 0, 0)

	for gi in guns.size():
		var g: Node3D = guns[gi]
		var show := gi == weapon and have_gun
		g.visible = show
		if show:
			g.position = grip
			g.basis = _look_basis(d)


# --------------------------------------------------------------- network puppet
func _puppet_step(dt: float) -> void:
	t += dt
	stagger = maxf(0.0, stagger - dt)
	fall_timer = maxf(0.0, fall_timer - dt)
	flinch = maxf(0.0, flinch - dt)
	if dead:
		dead_time += dt
	else:
		var k := 1.0 - exp(-14.0 * dt)
		var off := net_pos - global_position
		if net_first or off.length() > 4.0:
			global_position = net_pos
			net_first = false
		else:
			global_position += off * k
		rotation.y = lerp_angle(rotation.y, net_yaw, k)
		velocity = net_vel
		if net_floor:
			walk_phase += hspeed() / RUN_SPEED * dt * 9.0
			_check_step()
		var nh := ""
		if part_ok("arm_main"): nh = "arm_main"
		elif part_ok("arm_off"): nh = "arm_off"
		gun_hand = nh
		if weapon == 0 and arms_ok() < 2:
			weapon = 1
		if reload_t > 0.0:
			reload_t = maxf(0.0, reload_t - dt)
	if blood >= hb_ghost:
		hb_ghost = blood
	else:
		hb_ghost = move_toward(hb_ghost, blood, 14.0 * dt)
	_update_lean(dt)
	_update_pose()
	_check_ragdoll()


## state = [pos, vel, yaw, pitch, flags, weapon, hp(PackedFloat32Array), blood, ads]
func puppet_apply(st: Array) -> void:
	net_pos = st[0]
	net_vel = st[1]
	net_yaw = st[2]
	var fl: int = st[4]
	weapon = st[5]
	blood = st[7]
	ads = st[8]
	aim_dir = Basis.from_euler(Vector3(float(st[3]), net_yaw, 0.0)) * Vector3.FORWARD
	crouching = (fl & 1) != 0
	unconscious = (fl & 4) != 0
	bandaging = (fl & 8) != 0
	left_handed = (fl & 32) != 0
	net_floor = (fl & 64) != 0
	bleed_damage = 100.0 if (fl & 128) != 0 else 0.0
	armor = ARMOR_MAX if (fl & 256) != 0 else 0.0
	var is_dead := (fl & 2) != 0
	if not is_dead and dead:
		reset_state()
		net_first = true
	var reloading := (fl & 16) != 0
	if reloading and reload_t <= 0.0:
		reload_t = 1.2
		reload_started.emit(self)
	elif not reloading:
		reload_t = 0.0
	var h: PackedFloat32Array = st[6]
	var changed := false
	for i in PART_ORDER.size():
		var pn: String = PART_ORDER[i]
		if absf(float(hp[pn]) - h[i]) > 0.01:
			if float(hp[pn]) > 0.0 and h[i] <= 0.0 and pn.begins_with("leg"):
				fall_timer = 0.9
			hp[pn] = h[i]
			changed = true
	if changed:
		_refresh_colors()
	if is_dead and not dead:
		die()


# ---------------------------------------------------------------------- ragdoll
# Physical rigid-body ragdoll built from the same capsules as the hit-parts. When a limb is
# disabled it goes limp (jointed to an anchor that follows the animated body); on death the
# whole body becomes one. The existing mesh nodes are re-parented onto the rigid bodies, so
# hit testing keeps following what you see.
const RAG_MASS := {"head": 5.0, "torso": 20.0, "arm_main_u": 3.0, "arm_main_l": 2.0, "arm_off_u": 3.0,
	"arm_off_l": 2.0, "leg_a_u": 9.0, "leg_a_l": 5.0, "leg_b_u": 9.0, "leg_b_l": 5.0}
const RAG_LAYER := 4
var rag_bodies := {}        # seg -> RigidBody3D
var rag_home := {}          # seg -> [original parent, original local position]
var rag_joints: Array = []
var rag_anchors := {}       # limb -> AnimatableBody3D
var rag_anchor_off := {}    # limb -> Transform3D relative to the rig
var rag_limbs := {}
var rag_full := false


func _check_ragdoll() -> void:
	if rag_full:
		return
	for limb in ["arm_main", "arm_off", "leg_a", "leg_b"]:
		if float(hp[limb]) <= 0.0 and not rag_limbs.has(limb):
			_rag_limb(limb)
	_rag_follow()


func _rag_follow() -> void:
	for limb in rag_anchors:
		var an: AnimatableBody3D = rag_anchors[limb]
		if is_instance_valid(an):
			an.global_transform = rig.global_transform * (rag_anchor_off[limb] as Transform3D)


func _rag_seg(sn: String) -> RigidBody3D:
	if rag_bodies.has(sn):
		return rag_bodies[sn]
	var def: Dictionary = SEGS[sn]
	var r: float = def.r
	var sl: float = def.seg
	var node: Node3D = pnodes[sn]
	var rb := RigidBody3D.new()
	rb.collision_layer = RAG_LAYER
	rb.collision_mask = 1
	rb.mass = RAG_MASS[sn]
	rb.linear_damp = 0.5
	rb.angular_damp = 3.0
	var pm := PhysicsMaterial.new()
	pm.friction = 1.2
	pm.bounce = 0.0
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	if sl <= 0.0:
		var sp := SphereShape3D.new()
		sp.radius = r
		cs.shape = sp
	else:
		var cp := CapsuleShape3D.new()
		cp.radius = r
		cp.height = sl + r * 2.0
		cs.shape = cp
	rb.add_child(cs)
	var gt := node.global_transform
	get_parent().add_child(rb)
	rb.global_transform = Transform3D(gt.basis.orthonormalized(), gt.origin)
	rb.linear_velocity = velocity
	rag_home[sn] = [node.get_parent(), node.position]
	node.reparent(rb, false)
	node.transform = Transform3D.IDENTITY
	rag_bodies[sn] = rb
	return rb


func _rag_joint(a: Node3D, b: Node3D, at: Vector3, lim: Array) -> void:
	var j := Generic6DOFJoint3D.new()
	get_parent().add_child(j)
	j.global_transform = Transform3D(rig.global_transform.basis.orthonormalized(), at)
	var fl := [Callable(j, "set_flag_x"), Callable(j, "set_flag_y"), Callable(j, "set_flag_z")]
	var pr := [Callable(j, "set_param_x"), Callable(j, "set_param_y"), Callable(j, "set_param_z")]
	for ax in 3:
		fl[ax].call(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
		pr[ax].call(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
		pr[ax].call(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
		fl[ax].call(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
		pr[ax].call(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, float(lim[ax][0]))
		pr[ax].call(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, float(lim[ax][1]))
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	rag_joints.append(j)


func _seg_top(sn: String) -> Vector3:
	var rb: RigidBody3D = rag_bodies[sn]
	return rb.global_position + rb.global_transform.basis.y.normalized() * float(SEGS[sn].seg) * 0.5


func _seg_bottom(sn: String) -> Vector3:
	var rb: RigidBody3D = rag_bodies[sn]
	return rb.global_position - rb.global_transform.basis.y.normalized() * float(SEGS[sn].seg) * 0.5


## Limits for elbow (hinge that folds one way) or knee (the other way), relative to the pose
## the joint is created in.
func _flex_limits(limb: String) -> Array:
	var ya: Vector3 = (rag_bodies[limb + "_u"] as RigidBody3D).global_transform.basis.y.normalized()
	var yb: Vector3 = (rag_bodies[limb + "_l"] as RigidBody3D).global_transform.basis.y.normalized()
	var f0 := acos(clampf(ya.dot(yb), -1.0, 1.0))
	var mx := 2.4
	if limb.begins_with("arm"):
		return [[-f0, maxf(mx - f0, 0.0)], [-0.04, 0.04], [-0.04, 0.04]]
	return [[-maxf(mx - f0, 0.0), f0], [-0.04, 0.04], [-0.04, 0.04]]


func _rag_limb_joints(limb: String, parent_body: Node3D) -> void:
	var shoulder := _seg_top(limb + "_u")
	var lim: Array = [[-1.3, 1.3], [-0.6, 0.6], [-0.9, 0.9]] if limb.begins_with("arm") else [[-1.1, 1.1], [-0.3, 0.3], [-0.45, 0.45]]
	_rag_joint(parent_body, rag_bodies[limb + "_u"], shoulder, lim)
	_rag_joint(rag_bodies[limb + "_u"], rag_bodies[limb + "_l"], _seg_bottom(limb + "_u"), _flex_limits(limb))


func _rag_limb(limb: String) -> void:
	rag_limbs[limb] = true
	var up := _rag_seg(limb + "_u")
	var lo := _rag_seg(limb + "_l")
	var an := AnimatableBody3D.new()
	an.collision_layer = 0
	an.collision_mask = 0
	an.sync_to_physics = true
	get_parent().add_child(an)
	var shoulder := _seg_top(limb + "_u")
	an.global_transform = Transform3D(rig.global_transform.basis.orthonormalized(), shoulder)
	rag_anchors[limb] = an
	rag_anchor_off[limb] = rig.global_transform.affine_inverse() * an.global_transform
	_rag_limb_joints(limb, an)
	# a little kick away from the hit so the limb visibly flops
	if last_hit_dir.length() > 0.0:
		up.apply_central_impulse(last_hit_dir * 1.2)
		lo.apply_central_impulse(last_hit_dir * 0.8)


func ragdoll_full() -> void:
	if rag_full or rig == null or not is_inside_tree():
		return
	rag_full = true
	for g in guns:
		(g as Node3D).visible = false
	# drop the anchors of already-limp limbs; every joint is rebuilt body-to-body below
	for j in rag_joints:
		if is_instance_valid(j):
			j.queue_free()
	rag_joints.clear()
	for limb in rag_anchors:
		if is_instance_valid(rag_anchors[limb]):
			(rag_anchors[limb] as Node).queue_free()
	rag_anchors.clear()
	for sn in SEG_ORDER:
		_rag_seg(sn)
	var torso: RigidBody3D = rag_bodies["torso"]
	var head: RigidBody3D = rag_bodies["head"]
	var neck := (head.global_position - head.global_transform.basis.y * 0.1 + torso.global_position + torso.global_transform.basis.y * 0.33) * 0.5
	_rag_joint(torso, head, neck, [[-0.6, 0.6], [-0.7, 0.7], [-0.5, 0.5]])
	for limb in ["arm_main", "arm_off", "leg_a", "leg_b"]:
		_rag_limb_joints(limb, torso)
	# knock the body along the bullet's direction
	var kick := last_hit_dir
	if kick.length() < 0.01:
		kick = Vector3.ZERO
	for sn in rag_bodies:
		(rag_bodies[sn] as RigidBody3D).linear_velocity += kick * 0.7
	if rag_bodies.has(last_hit_seg) and kick != Vector3.ZERO:
		var hb: RigidBody3D = rag_bodies[last_hit_seg]
		hb.apply_impulse(kick * hb.mass * 0.9, last_hit_pos - hb.global_position)


func ragdoll_clear() -> void:
	if rag_bodies.is_empty() and rag_joints.is_empty() and rag_anchors.is_empty():
		rag_full = false
		return
	for j in rag_joints:
		if is_instance_valid(j):
			j.queue_free()
	rag_joints.clear()
	for limb in rag_anchors:
		if is_instance_valid(rag_anchors[limb]):
			(rag_anchors[limb] as Node).queue_free()
	rag_anchors.clear()
	rag_anchor_off.clear()
	for sn in rag_bodies:
		var node: Node3D = pnodes[sn]
		var home: Array = rag_home[sn]
		if is_instance_valid(home[0]):
			node.reparent(home[0], false)
			node.position = home[1]
			node.basis = Basis.IDENTITY
		(rag_bodies[sn] as Node).queue_free()
	rag_bodies.clear()
	rag_home.clear()
	rag_limbs.clear()
	rag_full = false


func _exit_tree() -> void:
	for j in rag_joints:
		if is_instance_valid(j):
			j.queue_free()
	for limb in rag_anchors:
		if is_instance_valid(rag_anchors[limb]):
			(rag_anchors[limb] as Node).queue_free()
	for sn in rag_bodies:
		if is_instance_valid(rag_bodies[sn]):
			(rag_bodies[sn] as Node).queue_free()


# ------------------------------------------------------------------- footsteps
var step_idx := 0
var hop_cd := 0.0
var was_floor := true

## One footstep per half walk cycle (each foot touching down).
func _check_step() -> void:
	var idx := int(floor(walk_phase / PI))
	if idx == step_idx:
		return
	step_idx = idx
	if dead or unconscious or hspeed() < 0.8:
		return
	stepped.emit(self)
