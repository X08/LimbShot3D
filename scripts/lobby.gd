extends CanvasLayer
## Lobby: player list, the rules (host edits, everyone sees), Start / Leave.

var main
var root_ctrl: Control
var list_box: VBoxContainer
var info: Label
var status: Label
var start_btn: Button
var rule_w := {}


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_ctrl = Control.new()
	add_child(root_ctrl)
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.visible = false
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.06, 0.78)
	root_ctrl.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	root_ctrl.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(m)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	m.add_child(outer)
	var title := Label.new()
	title.text = "LOBBY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	outer.add_child(title)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	outer.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	cols.add_child(left)
	var lh := Label.new()
	lh.text = "Players"
	lh.modulate = Color(1, 0.8, 0.4)
	left.add_child(lh)
	list_box = VBoxContainer.new()
	left.add_child(list_box)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(340, 0)
	right.add_theme_constant_override("separation", 5)
	cols.add_child(right)
	var rh := Label.new()
	rh.text = "Rules"
	rh.modulate = Color(1, 0.8, 0.4)
	right.add_child(rh)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 6)
	right.add_child(grid)
	_rule(grid, "rounds", "Rounds per game", 1, 20, 1, "%d")
	_rule(grid, "time", "Round length", 30, 600, 15, "%d s")
	_rule(grid, "kills", "Kill limit (0 = off)", 0, 50, 1, "%d")
	_rule(grid, "respawn", "Respawn delay", 3, 10, 1, "%d s")
	_rule(grid, "dmg", "Damage multiplier", 0.5, 3.0, 0.1, "%.1fx")
	_rule(grid, "bleed", "Bleed speed", 0.5, 6.0, 0.1, "%.1fx")
	var map_names: Array = ["Rotate"]
	for mi in main.Level.map_count():
		map_names.append(main.Level.map_name(mi))
	_rule(grid, "map", "Map", 0, main.Level.map_count(), 1, "%d", map_names)
	_rule(grid, "armor", "Body armor", 0, 1, 1, "%d", ["Off", "On"])

	info = Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(620, 0)
	info.modulate = Color(0.8, 0.9, 1.0)
	outer.add_child(info)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(status)
	start_btn = Button.new()
	start_btn.text = "START GAME"
	start_btn.pressed.connect(func(): main.net.host_start_game())
	outer.add_child(start_btn)
	var lb := Button.new()
	lb.text = "Leave lobby"
	lb.pressed.connect(func(): main.net.leave())
	outer.add_child(lb)


func _rule(parent: Control, key: String, text: String, lo: float, hi: float, step: float, fmt: String, names: Array = []) -> void:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(240, 0)
	parent.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)
	var v := Label.new()
	top.add_child(v)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.custom_minimum_size = Vector2(0, 20)
	box.add_child(sl)
	sl.value_changed.connect(func(x: float):
		v.text = String(names[int(x)]) if not names.is_empty() else fmt % x
		if main.net.is_host:
			main.net.set_rule(key, x if key in ["dmg", "bleed"] else int(x)))
	rule_w[key] = {"w": sl, "label": v, "fmt": fmt, "names": names}


func show_lobby(on: bool) -> void:
	root_ctrl.visible = on
	if on:
		refresh()


func refresh() -> void:
	var net = main.net
	if net == null or not root_ctrl.visible:
		return
	for c in list_box.get_children():
		c.queue_free()
	for id in net.names:
		var l := Label.new()
		var t: String = net.names[id]
		if id == 1: t += "  (host)"
		if id == net.my_id: t += "  (you)"
		l.text = t
		list_box.add_child(l)
	for k in rule_w:
		var d: Dictionary = rule_w[k]
		var sl: HSlider = d.w
		sl.set_value_no_signal(float(net.rules[k]))
		var nm: Array = d.names
		(d.label as Label).text = String(nm[int(net.rules[k])]) if not nm.is_empty() else String(d.fmt) % float(net.rules[k])
		sl.editable = net.is_host
	start_btn.visible = net.is_host
	if net.is_host:
		var ips: PackedStringArray = []
		for a in IP.get_local_addresses():
			if a.find(":") == -1 and not a.begins_with("127.") and not a.begins_with("169.254."):
				ips.append(a)
		info.text = "Friends join with your IP address, UDP port %d.\nSame network / VPN: %s\nOver the internet: your public IP, with the port forwarded to this PC.\n%s" % [
			int(main.settings.port), ", ".join(ips), net.upnp_msg]
		status.text = "%d player(s) in the lobby. Rules are yours to set." % net.names.size()
	else:
		info.text = "Connected. The host sets the rules and starts the game."
		status.text = "Waiting for the host..."
