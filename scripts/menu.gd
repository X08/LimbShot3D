extends CanvasLayer
## Setup screen (shown before the first round) and pause menu (Esc). Pauses the whole tree;
## only this node keeps processing.

var main
var root_ctrl: Control
var setup_mode := false
var title: Label
var start_btn: Button
var resume_btn: Button
var restart_btn: Button
var hint: Label
var back_btn: Button
var leave_btn: Button
var tabs: TabContainer
var w := {}          # widgets by name


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_ctrl = Control.new()
	add_child(root_ctrl)
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.visible = false

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	root_ctrl.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	root_ctrl.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)

	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	outer.add_child(title)

	tabs = TabContainer.new()
	outer.add_child(tabs)
	var match_tab := _tab("Match")
	var player_tab := _tab("Controls & video")
	var debug_tab := _tab("Debug")

	# ---- match
	var ml := _column(match_tab)
	var mr := _column(match_tab)
	_option(ml, "difficulty", "Bot difficulty", ["Easy", "Normal", "Hard"], func(i): main.settings.difficulty = i)
	_option(ml, "map", "Map", ["Rotate every round"] + _map_names(), func(i): main.settings.map = i)
	_slider(ml, "bots", "Bots", 1, 12, 1, func(v): main.settings.bots = int(v), "%d")
	_check(ml, "escalate", "Add one bot every round", func(on): main.settings.escalate = on)
	_check(ml, "armor", "Body armor (torso takes 20%)", func(on): main.settings.armor = on)
	_slider(mr, "rounds", "Rounds per game", 1, 20, 1, func(v): main.settings.rounds = int(v), "%d")
	_slider(mr, "killlimit", "Kills to win a round", 1, 50, 1, func(v): main.settings.killlimit = int(v), "%d")
	_slider(mr, "roundtime", "Round length", 30, 600, 15, func(v): main.settings.roundtime = int(v), "%d s")

	# ---- controls and video
	var pl := _column(player_tab)
	var pr := _column(player_tab)
	_option(pl, "hand", "Main hand", ["Right", "Left"], func(i): main.settings.left = i == 1; main.apply_settings())
	_option(pl, "cam", "Camera", ["Head", "Bodycam (chest)"], func(i): main.settings.cam = i; main.apply_settings())
	_slider(pl, "sens", "Mouse sensitivity", 0.1, 3.0, 0.05, func(v): main.settings.sens = v; main.apply_settings(), "%.2fx")
	_slider(pl, "fov", "Field of view (vertical)", 50, 110, 1, func(v): main.settings.fov = v; main.apply_settings(), "%d")
	_slider(pr, "vol", "Master volume", 0.0, 1.0, 0.05, func(v): main.settings.vol = v; main.apply_settings(), "%d%%", 100.0)
	_check(pr, "bars", "Enemy health bars", func(on): main.settings.bars = on)
	_check(pr, "feed", "Hit feed", func(on): main.settings.feed = on)

	# ---- debug
	var dl := _column(debug_tab)
	var dr := _column(debug_tab)
	_slider(dl, "dmg_out", "Damage dealt (time to kill)", 0.1, 5.0, 0.1, func(v): main.settings.dmg_out = v, "%.1fx")
	_slider(dl, "dmg_in", "Damage taken", 0.1, 5.0, 0.1, func(v): main.settings.dmg_in = v, "%.1fx")
	_slider(dl, "bleed", "Bleed speed", 0.0, 6.0, 0.1, func(v): main.settings.bleed = v; main.apply_settings(), "%.1fx")
	_check(dr, "inv", "Invincible", func(on): main.player.invincible = on)
	var note := Label.new()
	note.text = "Debug values are not saved.\nHeadshots always kill."
	note.modulate = Color(1, 1, 1, 0.5)
	dr.add_child(note)

	# ---- buttons
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	outer.add_child(row)
	start_btn = _button(row, "START", _on_start)
	resume_btn = _button(row, "Resume", close)
	restart_btn = _button(row, "Restart round", _on_restart)
	back_btn = _button(row, "Back", _on_back)
	leave_btn = _button(row, "Leave to title screen", _on_leave)
	_button(row, "Quit game", func(): get_tree().quit())
	for b in row.get_children():
		b.custom_minimum_size = Vector2(130, 36)
	hint = Label.new()
	hint.text = "Esc resumes"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(1, 1, 1, 0.5)
	outer.add_child(hint)


func _map_names() -> Array:
	var l: Array = []
	for i in main.Level.map_count():
		l.append(main.Level.map_name(i))
	return l


func _tab(tab_name: String) -> HBoxContainer:
	var m := MarginContainer.new()
	m.name = tab_name
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	tabs.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 34)
	m.add_child(h)
	return h


func _column(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(340, 0)
	v.add_theme_constant_override("separation", 8)
	parent.add_child(v)
	return v


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _slider(parent: Control, key: String, text: String, lo: float, hi: float, step: float, cb: Callable, fmt: String, scale: float = 1.0) -> void:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)
	var val := Label.new()
	top.add_child(val)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.custom_minimum_size = Vector2(0, 22)
	box.add_child(sl)
	sl.value_changed.connect(func(v: float):
		val.text = fmt % (v * scale)
		cb.call(v))
	w[key] = {"w": sl, "label": val, "fmt": fmt, "scale": scale}


func _check(parent: Control, key: String, text: String, cb: Callable) -> void:
	var c := CheckButton.new()
	c.text = text
	c.toggled.connect(cb)
	parent.add_child(c)
	w[key] = {"w": c}


func _option(parent: Control, key: String, text: String, items: Array, cb: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var o := OptionButton.new()
	for it in items:
		o.add_item(it)
	o.item_selected.connect(cb)
	row.add_child(o)
	w[key] = {"w": o}


func _sync() -> void:
	var st: Dictionary = main.settings
	for k in ["rounds", "killlimit", "roundtime", "bots", "sens", "fov", "vol", "dmg_out", "dmg_in", "bleed"]:
		var d: Dictionary = w[k]
		(d.w as HSlider).set_value_no_signal(float(st[k]))
		(d.label as Label).text = String(d.fmt) % (float(st[k]) * float(d.scale))
	(w.escalate.w as CheckButton).set_pressed_no_signal(st.escalate)
	(w.map.w as OptionButton).select(int(st.map))
	(w.difficulty.w as OptionButton).select(int(st.difficulty))
	(w.armor.w as CheckButton).set_pressed_no_signal(st.armor)
	(w.bars.w as CheckButton).set_pressed_no_signal(st.bars)
	(w.feed.w as CheckButton).set_pressed_no_signal(st.feed)
	(w.inv.w as CheckButton).set_pressed_no_signal(main.player.invincible)
	(w.hand.w as OptionButton).select(1 if st.left else 0)
	(w.cam.w as OptionButton).select(int(st.cam))


func is_open() -> bool:
	return root_ctrl.visible


func _show(setup: bool) -> void:
	setup_mode = setup
	title.text = "LIMBSHOT3D  -  SETUP" if setup else "PAUSED"
	var mp: bool = main.online()
	start_btn.visible = setup
	back_btn.visible = setup
	resume_btn.visible = not setup
	restart_btn.visible = not setup and not mp
	leave_btn.visible = not setup
	leave_btn.text = "Leave game" if mp else "Leave to title screen"
	hint.visible = not setup
	# match and debug settings belong to singleplayer; online uses the lobby rules
	tabs.set_tab_hidden(0, mp)
	tabs.set_tab_hidden(2, mp)
	tabs.current_tab = 1 if mp else 0
	if setup:
		main.title.root_ctrl.visible = false
	_sync()
	root_ctrl.visible = true
	get_tree().paused = not mp and main.started   # online (and the title background) keep running
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_setup() -> void:
	_show(true)


func open() -> void:
	_show(false)


func close() -> void:
	root_ctrl.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	main.save_settings()


func _on_start() -> void:
	main.attract.stop()
	main.started = true
	main.mode = "sp"
	main.player.locked = false
	main.hud.visible = true
	main.apply_settings()
	main.load_map(0 if int(main.settings.map) == 0 else int(main.settings.map) - 1)
	main.start_match()
	close()


func _on_back() -> void:
	main.save_settings()
	root_ctrl.visible = false
	setup_mode = false
	main.title.root_ctrl.visible = true


func _on_leave() -> void:
	main.save_settings()
	main.to_title()


## Hide without touching the mouse or saving (used when the game state changes underneath).
func close_silent() -> void:
	root_ctrl.visible = false
	setup_mode = false
	get_tree().paused = false


func _on_restart() -> void:
	main.restart_round()
	close()


func _unhandled_input(event: InputEvent) -> void:
	if setup_mode and is_open():
		return
	if not main.gameplay_active():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
