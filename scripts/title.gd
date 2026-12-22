extends CanvasLayer
## Title screen: singleplayer, host a game, join an IP.

var main
var root_ctrl: Control
var name_edit: LineEdit
var ip_edit: LineEdit
var port_edit: LineEdit
var upnp_check: CheckButton
var msg: Label
var bg: ColorRect
var center: CenterContainer
var splash: Control
var prompt: Label
var splash_t := 0.0


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_ctrl = Control.new()
	add_child(root_ctrl)
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg = ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.06, 0.55)
	root_ctrl.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center = CenterContainer.new()
	root_ctrl.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(430, 0)
	center.add_child(panel)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 20)
	panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 9)
	m.add_child(vb)

	var title := Label.new()
	title.text = "LIMBSHOT3D"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	vb.add_child(title)

	vb.add_child(_label("Your name"))
	name_edit = LineEdit.new()
	name_edit.max_length = 16
	vb.add_child(name_edit)

	_button(vb, "Singleplayer (vs bots)", func(): main.menu.open_setup())

	vb.add_child(HSeparator.new())
	var hrow := HBoxContainer.new()
	vb.add_child(hrow)
	var hb := _button(hrow, "Host a game", _on_host)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(_label("UDP port"))
	port_edit = LineEdit.new()
	port_edit.custom_minimum_size = Vector2(80, 0)
	hrow.add_child(port_edit)
	upnp_check = CheckButton.new()
	upnp_check.text = "Try to open the port on my router (UPnP)"
	vb.add_child(upnp_check)

	vb.add_child(HSeparator.new())
	vb.add_child(_label("Join a game: host's IP address"))
	var jrow := HBoxContainer.new()
	vb.add_child(jrow)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "e.g. 192.168.1.20"
	ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jrow.add_child(ip_edit)
	_button(jrow, "Join", _on_join)

	msg = Label.new()
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.modulate = Color(1, 0.6, 0.4)
	msg.custom_minimum_size = Vector2(380, 0)
	vb.add_child(msg)
	vb.add_child(HSeparator.new())
	_button(vb, "Quit", func(): get_tree().quit())
	var by := Label.new()
	by.text = "Made by X08 Games"
	by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	by.modulate = Color(1, 1, 1, 0.5)
	vb.add_child(by)
	_build_splash()
	# version number, bottom right of the title screens
	var ver := Label.new()
	ver.text = "v" + str(ProjectSettings.get_setting("application/config/version", ""))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.modulate = Color(1, 1, 1, 0.6)
	root_ctrl.add_child(ver)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.offset_right = -12.0
	ver.offset_bottom = -8.0


func _build_splash() -> void:
	splash = Control.new()
	splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash.visible = false
	root_ctrl.add_child(splash)
	splash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_splash_line("LIMBSHOT3D", 84, 0.14, 0.32, 1.0)
	prompt = _splash_line("Press Any Key to Start", 26, 0.68, 0.76, 1.0)
	_splash_line("Made by X08 Games", 18, 0.91, 0.97, 0.75)


func _splash_line(text: String, size: int, top: float, bottom: float, alpha: float) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	l.modulate.a = alpha
	splash.add_child(l)
	l.anchor_left = 0.0
	l.anchor_right = 1.0
	l.anchor_top = top
	l.anchor_bottom = bottom
	return l


func show_splash() -> void:
	splash.visible = true
	center.visible = false
	bg.color.a = 0.2
	splash_t = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _process(dt: float) -> void:
	if splash != null and splash.visible:
		splash_t += dt
		prompt.modulate.a = 0.15 + 0.85 * (0.5 - 0.5 * cos(splash_t * 2.4))


func _input(event: InputEvent) -> void:
	if splash == null or not splash.visible or not root_ctrl.visible:
		return
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	var click: bool = event is InputEventMouseButton and event.pressed
	var pad: bool = event is InputEventJoypadButton and event.pressed
	if key or click or pad:
		splash.visible = false
		center.visible = true
		bg.color.a = 0.55
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func sync_from_settings() -> void:
	name_edit.text = String(main.settings.name)
	ip_edit.text = String(main.settings.ip)
	port_edit.text = str(int(main.settings.port))
	upnp_check.set_pressed_no_signal(bool(main.settings.upnp))


func show_message(t: String) -> void:
	msg.text = t


func _read() -> void:
	main.settings.name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Player"
	main.settings.ip = ip_edit.text.strip_edges()
	var pt := int(port_edit.text) if port_edit.text.is_valid_int() else 24565
	main.settings.port = clampi(pt, 1024, 65535)
	main.settings.upnp = upnp_check.button_pressed
	main.save_settings()


func _on_host() -> void:
	_read()
	msg.text = ""
	main.start_hosting()


func _on_join() -> void:
	_read()
	if String(main.settings.ip) == "":
		msg.text = "Type the host's IP address first."
		return
	msg.text = "Connecting..."
	main.start_joining()
