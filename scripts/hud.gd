extends Control
## Draws either the HUD (mode "hud") or the eyelids (mode "lids").
## main.gd owns both instances and feeds them data every frame.

const Body = preload("res://scripts/body.gd")

var main
var mode := "hud"

# static paper-doll layout: [centre, half-width, half-height]
const DOLL := {
	"head": [Vector2(0, -94), 9.0, 10.0],
	"torso": [Vector2(0, -62), 12.0, 20.0],
	"arm_main": [Vector2(20, -64), 6.0, 16.0],
	"arm_off": [Vector2(-20, -64), 6.0, 16.0],
	"leg_a": [Vector2(8, -22), 7.5, 23.0],
	"leg_b": [Vector2(-8, -22), 7.5, 23.0],
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if main == null or main.player == null:
		return
	if mode == "lids":
		_draw_lids()
	else:
		_draw_hud()


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * float(i) / 20.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _text(pos: Vector2, s: String, font_size: int = 16, col: Color = Color(1, 1, 1, 0.92)) -> void:
	draw_string(ThemeDB.fallback_font, pos + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.8))
	draw_string(ThemeDB.fallback_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)


func _draw_lids() -> void:
	var lid: float = main.lid
	if lid <= 0.01:
		return
	var h := size.y * 0.5 * lid
	draw_rect(Rect2(0, 0, size.x, h), Color(0, 0, 0, 1))
	draw_rect(Rect2(0, size.y - h, size.x, h), Color(0, 0, 0, 1))


func _draw_hud() -> void:
	var p = main.player
	var cx := size.x * 0.5
	var cy := size.y * 0.5

	# blood bar
	_text(Vector2(20, 28), "LIFE", 14)
	draw_rect(Rect2(80, 14, 220, 14), Color(0, 0, 0, 0.55))
	var bcol := Color(0.8, 0.1, 0.1).lerp(Color(0.95, 0.35, 0.3), p.blood / 100.0)
	draw_rect(Rect2(80, 14, 220.0 * clampf(p.blood / 100.0, 0.0, 1.0), 14), bcol)
	draw_rect(Rect2(80, 14, 220, 14), Color(1, 1, 1, 0.4), false, 1.0)
	var rate: float = p.bleed_rate()
	if rate > 0.0 and not p.dead:
		_text(Vector2(310, 28), "BLEEDING -%.1f/s" % rate, 14, Color(1, 0.35, 0.3))
	# body armor bar under the life bar
	if Body.armor_on:
		draw_rect(Rect2(80, 31, 220, 7), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(80, 31, 220.0 * clampf(p.armor / Body.ARMOR_MAX, 0.0, 1.0), 7), Color(0.45, 0.62, 0.95))
		_text(Vector2(20, 39), "ARMOR", 11, Color(0.6, 0.75, 1.0))
	_text(Vector2(20, 58), "Bandages: %d (Q)    Smokes: %d (G)" % [p.bandages, p.grenades], 14)
	if p.spawn_prot > 0.0 and not p.dead:
		_text(Vector2(cx - 110, 70), "SPAWN PROTECTION  %.1f" % p.spawn_prot, 16, Color(0.6, 0.8, 1.0))

	# paper doll
	var origin := Vector2(70, 215)
	var sc := 1.25
	for pn in DOLL.keys():
		var d: Array = DOLL[pn]
		var off: Vector2 = d[0]
		if p.left_handed:
			off.x = -off.x
		var c: Vector2 = origin + off * sc
		var pts := _ellipse(c, float(d[1]) * sc, float(d[2]) * sc)
		var col: Color
		if pn == "head":
			col = Color(0.3, 0.8, 0.35) if not p.dead else Color(0.15, 0.02, 0.02)
		else:
			var f: float = float(p.hp[pn]) / 100.0
			if f <= 0.0: col = Color(0.15, 0.02, 0.02)
			elif f < 0.34: col = Color(0.95, 0.2, 0.15)
			elif f < 0.67: col = Color(1.0, 0.85, 0.15)
			else: col = Color(0.3, 0.8, 0.35)
		draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.85))
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1, 1, 1, 0.5), 1.0)
		if pn != "head" and float(p.hp[pn]) <= 0.0:
			draw_line(c + Vector2(-5, -5), c + Vector2(5, 5), Color(1, 0.3, 0.3), 2.0)
			draw_line(c + Vector2(-5, 5), c + Vector2(5, -5), Color(1, 0.3, 0.3), 2.0)

	if main.settings.bars:
		_draw_enemy_bars()
	if main.settings.feed:
		_draw_feed()

	# weapon / ammo, bottom right
	var w: Dictionary = Body.WEAPONS[p.weapon]
	var wl := "%s   %d / %d" % [w.name, p.ammo[p.weapon], w.mag]
	if p.dead: wl = "-"
	elif p.gun_hand == "": wl = "NO USABLE ARM"
	elif p.reload_t > 0.0: wl += "   RELOADING"
	elif p.switch_t > 0.0: wl += "   SWITCHING"
	_text(Vector2(size.x - 330, size.y - 40), wl, 22, Color(1, 0.95, 0.7))
	if p.gun_hand == "arm_off":
		_text(Vector2(size.x - 330, size.y - 18), "firing with off hand", 14, Color(1, 0.6, 0.4))

	# round info, top right
	if main.mode == "mp":
		_draw_mp_top()
	else:
		_draw_sp_top()

	_text(Vector2(20, size.y - 14),
		"WASD move  Shift walk  Space jump  Ctrl/C crouch  LMB fire  RMB aim  R reload  Q bandage  G smoke  1 rifle  2 pistol  Z zones  Tab scores  Esc menu",
		13, Color(1, 1, 1, 0.55))
	var vt := "v" + str(ProjectSettings.get_setting("application/config/version", ""))
	var vw := ThemeDB.fallback_font.get_string_size(vt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	_text(Vector2(size.x - vw - 12.0, size.y - 6.0), vt, 12, Color(1, 1, 1, 0.45))

	# crosshair: four lines, gap follows the real spread
	if not p.is_down():
		var fov_t := tan(deg_to_rad(main.player.cam.fov * 0.5))
		var gap := tan(deg_to_rad(p.spread_deg())) / fov_t * size.y * 0.5
		gap = clampf(gap, 3.0, 260.0)
		var ccol := Color(0.3, 1.0, 0.3, 0.9)
		ccol.a *= 1.0 - p.ads * 0.7
		if p.ads < 0.6 and p.weapon == 0 or (p.weapon == 1 and p.ads < 0.3):
			for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				draw_line(Vector2(cx, cy) + v * gap, Vector2(cx, cy) + v * (gap + 9.0), ccol, 2.0)
		draw_circle(Vector2(cx, cy), 1.2, ccol)

	# pistol scope: black mask with a ring, reticle and mil-dots
	if p.scope_amt > 0.05 and not p.is_down():
		var a2: float = clampf((p.scope_amt - 0.3) / 0.7, 0.0, 1.0)
		var R := size.y * 0.4
		var thick := size.length()
		draw_arc(Vector2(cx, cy), R + thick * 0.5, 0.0, TAU, 160, Color(0, 0, 0, a2), thick)
		draw_arc(Vector2(cx, cy), R, 0.0, TAU, 128, Color(0, 0, 0, a2), 3.0)
		var rc := Color(0, 0, 0, 0.85 * a2)
		draw_line(Vector2(cx - R, cy), Vector2(cx + R, cy), rc, 1.0)
		draw_line(Vector2(cx, cy - R), Vector2(cx, cy + R), rc, 1.0)
		for k in range(-4, 5):
			if k != 0:
				draw_line(Vector2(cx + k * 22, cy - 4), Vector2(cx + k * 22, cy + 4), rc, 1.0)
				draw_line(Vector2(cx - 4, cy + k * 22), Vector2(cx + 4, cy + k * 22), rc, 1.0)
		draw_circle(Vector2(cx, cy), 1.8, Color(1, 0.1, 0.1, a2))

	# hit marker + what was hit
	if main.hit_t > 0.0:
		var a: float = clampf(main.hit_t / 0.25, 0.0, 1.0)
		var hc: Color = main.hit_col
		hc.a = a
		for v in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(Vector2(cx, cy) + v * 7.0, Vector2(cx, cy) + v * 15.0, hc, 2.5)
	if main.hit_text_t > 0.0:
		var tc: Color = main.hit_col
		tc.a = clampf(main.hit_text_t / 0.6, 0.0, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(cx - 90, cy + 70), main.hit_text,
			HORIZONTAL_ALIGNMENT_CENTER, 180, 18, tc)

	# damage direction flash
	if main.hurt_t > 0.0:
		var ha: float = clampf(main.hurt_t / 0.4, 0.0, 1.0) * 0.35
		draw_rect(Rect2(0, 0, size.x, size.y), Color(0.8, 0.0, 0.0, ha))

	# status banners
	if p.dead:
		_text(Vector2(cx - 90, size.y * 0.16), "YOU DIED", 40, Color(0.9, 0.15, 0.15))
		if main.respawn_t > 0.0:
			var n := int(ceil(main.respawn_t))
			_text(Vector2(cx - 120, size.y * 0.16 + 44), "Respawning in %d" % n, 26)
		elif main.mode == "mp":
			_text(Vector2(cx - 150, size.y * 0.16 + 44), "Respawning when the next round starts", 20)
	elif p.unconscious:
		_text(Vector2(cx - 20, size.y * 0.5), "...", 40, Color(1, 1, 1, 0.5))
	if main.mode == "mp":
		_draw_mp_overlays()
	elif main.mode == "sp":
		_draw_sp_overlays()
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not p.dead and not main.menu_open():
		_text(Vector2(cx - 120, size.y * 0.3), "Click to capture the mouse", 20)


## Floating health bars: 10 chunks of blood. A dark-red "ghost" shows what was just lost,
## and the chunk being drained pulses while the bot bleeds.
func _draw_enemy_bars() -> void:
	var cam: Camera3D = main.player.cam
	for e in main.others():
		var left_t: float = e.bar_until - main.clock
		if e.dead or left_t <= 0.0:
			continue
		var wp: Vector3 = e.eye_pos() + Vector3(0, 0.4, 0)
		if cam.is_position_behind(wp):
			continue
		var dist := cam.global_position.distance_to(wp)
		var fade := clampf(1.0 - (dist - 40.0) / 20.0, 0.0, 1.0) * clampf(left_t / 0.25, 0.0, 1.0)
		if fade <= 0.0:
			continue
		var sp := cam.unproject_position(wp)
		var chunks := 10
		var cw := 7.0
		var gap := 2.0
		var w := chunks * cw + (chunks - 1) * gap
		var x0 := sp.x - w * 0.5
		var h := 7.0
		draw_rect(Rect2(x0 - 2, sp.y - 2, w + 4, h + 4), Color(0, 0, 0, 0.55 * fade))
		var cur: float = clampf(float(e.blood) / 100.0, 0.0, 1.0) * chunks
		var ghost: float = clampf(float(e.hb_ghost) / 100.0, 0.0, 1.0) * chunks
		var bleeding: bool = e.bleed_rate() > 0.0
		var pulse := 0.6 + 0.4 * sin(main.clock * 8.0)
		for i in chunks:
			var r := Rect2(x0 + i * (cw + gap), sp.y, cw, h)
			var fill := clampf(cur - i, 0.0, 1.0)
			var gfill := clampf(ghost - i, 0.0, 1.0)
			draw_rect(r, Color(0.15, 0.15, 0.15, 0.8 * fade))
			if gfill > fill:
				draw_rect(Rect2(r.position.x + r.size.x * fill, r.position.y, r.size.x * (gfill - fill), h), Color(0.45, 0.05, 0.05, 0.9 * fade))
			if fill > 0.0:
				var col := Color(0.9, 0.15, 0.12) if cur < 3.5 else (Color(0.95, 0.75, 0.2) if cur < 6.5 else Color(0.35, 0.85, 0.35))
				if e.unconscious:
					col = Color(0.55, 0.55, 0.6)
				elif bleeding and fill < 1.0:
					col = col.lerp(Color(1, 1, 1), 0.35 * pulse)
				col.a = fade
				draw_rect(Rect2(r.position, Vector2(r.size.x * fill, h)), col)
		if e.unconscious:
			_text(Vector2(sp.x - 28, sp.y - 6), "OUT", 12, Color(0.8, 0.8, 0.85, fade))
		if main.mode == "mp" and e.has_meta("pid"):
			var nm: String = main.net.name_of(int(e.get_meta("pid")))
			var nw := ThemeDB.fallback_font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			_text(Vector2(sp.x - nw * 0.5, sp.y - 8), nm, 14, Color(1, 1, 1, fade))


## Hit feed (right side): every hit you land or take, with zone, damage and the multipliers behind it.
func _draw_feed() -> void:
	var font := ThemeDB.fallback_font
	var fs := 13
	var y := 84.0
	for fe in main.feed:
		var a := clampf((main.FEED_LIFE - float(fe.t)) / 1.5, 0.0, 1.0)
		var total := 0.0
		for sg in fe.segs:
			total += font.get_string_size(String(sg[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := size.x - 14.0 - total
		draw_rect(Rect2(x - 6, y - 14, total + 12, 19), Color(0, 0, 0, 0.45 * a))
		for sg in fe.segs:
			var c: Color = sg[1]
			c.a *= a
			draw_string(font, Vector2(x, y), String(sg[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
			x += font.get_string_size(String(sg[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		y += 22.0


func _fmt_time(t: float) -> String:
	var s := int(ceil(t))
	return "%d:%02d" % [s / 60, s % 60]


func _draw_sp_top() -> void:
	var cx := size.x * 0.5
	var t := "ROUND %d / %d" % [maxi(main.round_no, 1), int(main.settings.rounds)]
	if main.sp_phase == "play":
		t += "     %s" % _fmt_time(main.sp_time)
	t += "     FIRST TO %d" % int(main.settings.killlimit)
	var tw := ThemeDB.fallback_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	_text(Vector2(cx - tw * 0.5, 26), t, 18)
	var mine := "You %d  -  %d Bots      Round wins %d - %d" % [main.sp_k, main.sp_bk, main.sp_wins[0], main.sp_wins[1]]
	var mw := ThemeDB.fallback_font.get_string_size(mine, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_text(Vector2(cx - mw * 0.5, 46), mine, 14, Color(1, 0.95, 0.7))


func _draw_sp_overlays() -> void:
	if main.sp_phase != "inter" and main.sp_phase != "over":
		return
	var cx := size.x * 0.5
	var cy := size.y * 0.5
	draw_rect(Rect2(0, 0, size.x, size.y), Color(0, 0, 0, 0.55))
	var secs := int(ceil(main.round_delay))
	var over: bool = main.sp_phase == "over"
	if over:
		var verdict := "You won the game" if main.sp_wins[0] > main.sp_wins[1] else ("The bots won the game" if main.sp_wins[1] > main.sp_wins[0] else "The game is a draw")
		_text(Vector2(cx - 220, cy - 150), "GAME OVER", 42, Color(1, 0.9, 0.5))
		_text(Vector2(cx - 220, cy - 108), verdict, 24)
	else:
		_text(Vector2(cx - 220, cy - 150), "ROUND %d OVER" % main.round_no, 36, Color(1, 0.9, 0.5))
		_text(Vector2(cx - 220, cy - 108), main.sp_result, 22)
	var rows := [["You", main.sp_total[0] if over else main.sp_k, main.sp_wins[0], true],
		["Bots", main.sp_total[1] if over else main.sp_bk, main.sp_wins[1], false]]
	var colx := [0.0, 190.0, 290.0]
	var heads := ["", "Kills", "Round wins"]
	for i in 3:
		_text(Vector2(cx - 220 + colx[i], cy - 50), heads[i], 14, Color(1, 0.8, 0.4))
	for r in rows.size():
		var c := Color(1, 0.95, 0.6) if rows[r][3] else Color(1, 1, 1, 0.9)
		for i in 3:
			_text(Vector2(cx - 220 + colx[i], cy - 22 + r * 26), str(rows[r][i]), 18, c)
	var nxt := "Next round in %d" % secs
	if over:
		nxt = "Back to setup in %d" % secs
	elif main.round_no >= int(main.settings.rounds):
		nxt = "Final result in %d" % secs
	_text(Vector2(cx - 220, cy + 90), nxt, 18, Color(1, 1, 1, 0.7))


func _draw_mp_top() -> void:
	var net = main.net
	var cx := size.x * 0.5
	var t := "ROUND %d / %d" % [net.round_no, int(net.rules.rounds)]
	if net.phase == net.Phase.PLAYING:
		t += "     %s" % _fmt_time(net.round_time)
	if int(net.rules.kills) > 0:
		t += "     FIRST TO %d" % int(net.rules.kills)
	var tw := ThemeDB.fallback_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	_text(Vector2(cx - tw * 0.5, 26), t, 18)
	var sc: Dictionary = net.scores.get(net.my_id, {"k": 0, "d": 0, "w": 0})
	var mine := "You   K %d   D %d   Round wins %d" % [sc.k, sc.d, sc.w]
	var mw := ThemeDB.fallback_font.get_string_size(mine, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_text(Vector2(cx - mw * 0.5, 46), mine, 14, Color(1, 0.95, 0.7))


func _rows_in_round() -> Array:
	var net = main.net
	var rows: Array = []
	for id in net.names:
		var sc: Dictionary = net.scores.get(id, {"k": 0, "d": 0, "w": 0})
		rows.append([net.names[id], sc.k, sc.d, sc.w, id == net.my_id])
	rows.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and a[2] < b[2]))
	return rows


func _draw_table(x: float, y: float, heads: Array, rows: Array) -> float:
	var colx := [0.0, 190.0, 250.0, 320.0]
	for i in heads.size():
		_text(Vector2(x + colx[i], y), String(heads[i]), 14, Color(1, 0.8, 0.4))
	y += 24.0
	for r in rows:
		var c := Color(1, 0.95, 0.6) if r[4] else Color(1, 1, 1, 0.9)
		_text(Vector2(x + colx[0], y), String(r[0]), 16, c)
		for i in range(1, heads.size()):
			_text(Vector2(x + colx[i], y), str(r[i]), 16, c)
		y += 24.0
	return y


func _draw_mp_overlays() -> void:
	var net = main.net
	var cx := size.x * 0.5
	var cy := size.y * 0.5
	var show_board: bool = Input.is_physical_key_pressed(KEY_TAB) and net.phase == net.Phase.PLAYING
	if net.phase == net.Phase.PLAYING and not show_board:
		return
	draw_rect(Rect2(0, 0, size.x, size.y), Color(0, 0, 0, 0.55 if net.phase != net.Phase.PLAYING else 0.4))
	if net.phase == net.Phase.INTERMISSION:
		var wn := "Draw - nobody scored"
		if not net.winners.is_empty():
			var ns: PackedStringArray = []
			for id in net.winners:
				ns.append(net.name_of(id))
			wn = "Round winner: " + ", ".join(ns)
		_text(Vector2(cx - 220, cy - 150), "ROUND %d OVER" % net.round_no, 36, Color(1, 0.9, 0.5))
		_text(Vector2(cx - 220, cy - 110), wn, 22)
		_draw_table(cx - 220, cy - 60, ["Player", "Kills", "Deaths", "Wins"], _rows_in_round())
		var nxt := "Next round in %d" % int(ceil(net.inter_time))
		if net.round_no >= int(net.rules.rounds):
			nxt = "Final results in %d" % int(ceil(net.inter_time))
		_text(Vector2(cx - 220, cy + 190), nxt, 18, Color(1, 1, 1, 0.7))
	elif net.phase == net.Phase.GAMEOVER:
		_text(Vector2(cx - 220, cy - 170), "GAME OVER", 42, Color(1, 0.9, 0.5))
		var rows: Array = []
		for st in net.standings:
			rows.append([net.name_of(st[0]), st[2], st[3], st[1], st[0] == net.my_id])
		if not rows.is_empty():
			_text(Vector2(cx - 220, cy - 126), "Winner: " + String(rows[0][0]), 24)
		_draw_table(cx - 220, cy - 80, ["Player", "Kills", "Deaths", "Round wins"], rows)
		_text(Vector2(cx - 220, cy + 190), "Back to the lobby in %d" % int(ceil(net.inter_time)), 18, Color(1, 1, 1, 0.7))
	else:
		_text(Vector2(cx - 220, cy - 150), "SCOREBOARD  -  round %d / %d" % [net.round_no, int(net.rules.rounds)], 26)
		_draw_table(cx - 220, cy - 100, ["Player", "Kills", "Deaths", "Wins"], _rows_in_round())
