extends CanvasLayer

signal update_requested
signal continue_requested
signal save_quit_requested
signal new_game_confirmed
signal start_requested
signal interact_requested
signal lighter_hold_changed(pressed: bool)
signal pause_requested
const Sounds = preload("res://scripts/sounds.gd")
const Settings = preload("res://scripts/settings.gd")
const Quality = preload("res://scripts/quality.gd")
signal rumble_test_requested
signal quality_changed
var keeper
var meter
var minimap
var rumble_report: Label
var settings_panel: Control
var settings_button: Button
var settings_first: Control
const UISkin = preload("res://scripts/ui_skin.gd")
const Touch = preload("res://scripts/touch_controls.gd")
var blackout: ColorRect
var profile
var menu: Control
var menu_title: Label
var menu_context_text := ""
var start_button: Button
var update_button: Button
var continue_button: Button
var save_quit_button: Button
var new_game_dialog: ConfirmationDialog
var controls_label: Label
var prompt_group: CenterContainer
var prompt: Label
var prompt_icon: TextureRect
var toast: Label
var hold_track: ProgressBar
var touch
var note_panel: Control
var note_title: Label
var note_body: Label
var note_scroll: ScrollContainer
var toast_remaining := 0.0
var touch_enabled := false
var icon_cache: Dictionary = {}
var prompt_action := "interact"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var canvas := Control.new()
	canvas.theme=UISkin.theme()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	var reticle := ColorRect.new()
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.position = Vector2(-1, -1)
	reticle.size = Vector2(2, 2)
	reticle.color = Color(0.8, 0.75, 0.67, 0.5)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(reticle)
	prompt_group = CenterContainer.new()
	prompt_group.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_group.position = Vector2(-370, -132)
	prompt_group.size = Vector2(740, 76)
	prompt_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(prompt_group)
	var prompt_stack := VBoxContainer.new()
	prompt_stack.add_theme_constant_override("separation", 7)
	prompt_group.add_child(prompt_stack)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	prompt_stack.add_child(row)
	prompt_icon = TextureRect.new()
	prompt_icon.custom_minimum_size = Vector2(62, 52)
	prompt_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prompt_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(prompt_icon)
	prompt = _label("", 19, Color(0.91, 0.86, 0.77))
	row.add_child(prompt)
	hold_track = ProgressBar.new()
	hold_track.show_percentage=false
	hold_track.custom_minimum_size = Vector2(196, 18)
	hold_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prompt_stack.add_child(hold_track)
	hold_track.visible = false
	prompt_group.visible = false
	toast = _label("", 17, Color(0.80, 0.77, 0.70))
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast.position = Vector2(-350, -65)
	toast.size = Vector2(700, 42)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	canvas.add_child(toast)
	touch = Touch.new()
	canvas.add_child(touch)
	minimap = preload("res://scripts/minimap.gd").new()
	canvas.add_child(minimap)
	touch.interact_pressed.connect(func(): interact_requested.emit())
	touch.lighter_hold_changed.connect(func(pressed: bool): lighter_hold_changed.emit(pressed))
	touch.pause_pressed.connect(func(): pause_requested.emit())
	touch.visible = false
	blackout=ColorRect.new()
	blackout.name="Blackout"
	blackout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blackout.color=Color(0,0,0,0)
	blackout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(blackout)
	_build_menu(canvas)
	_build_settings(canvas)
	_build_note(canvas)
	meter = preload("res://scripts/performance_meter.gd").new()
	meter.position = Vector2(112, 20)
	canvas.add_child(meter)

func bind_profile(input_profile) -> void:
	profile = input_profile
	profile.changed.connect(_refresh_profile)
	_refresh_profile()

func icon_texture(id: String) -> Texture2D:
	var supplied:=UISkin.icon(id)
	if supplied!=null: return supplied
	if not icon_cache.has(id):
		var image := Image.new()
		var result := image.load_svg_from_string(FileAccess.get_file_as_string("res://assets/ui/input/" + id + ".svg"))
		assert(result == OK)
		icon_cache[id] = ImageTexture.create_from_image(image)
	return icon_cache[id]

func _refresh_profile() -> void:
	if profile == null:
		return
	touch_enabled = profile.kind == "touch"
	touch.visible = touch_enabled and not menu.visible and not note_panel.visible
	if not touch.visible:
		touch.reset()
	prompt_icon.texture = _action_icon(prompt_action)
	if touch_enabled:
		controls_label.text = "Geser kiri untuk berjalan, kanan-tengah untuk melihat.\nTahan ikon korek untuk menyalakan api; ketuk untuk memadamkan.\nIkon tangan berinteraksi   /   Panah ganda ditahan untuk lari   /   Panah atas lompat dan memanjat.\nKetuk peta kecil untuk memperbesar."
	elif profile.kind == "keyboard":
		controls_label.text = "WASD bergerak   /   Mouse melihat   /   Shift bergerak cepat\nTahan F untuk menyalakan korek. Tekan F untuk memadamkan.\nE untuk berinteraksi   /   Spasi lompat dan memanjat   /   M peta   /   Esc untuk jeda"
	else:
		controls_label.text = "Analog kiri bergerak   /   Analog kanan melihat\nTahan %s untuk korek. %s untuk berinteraksi.\nTahan L1 untuk lari   /   %s lompat dan memanjat   /   %s untuk jeda" % [profile.instruction("lighter"), profile.instruction("interact"), "Kotak" if profile.kind == "playstation" else "X", "Options" if profile.kind == "playstation" else "Menu"]
	if not menu_context_text.is_empty():
		controls_label.text = menu_context_text
	_apply_layout()

func _apply_layout() -> void:
	var top := -192 if touch_enabled else -132
	prompt_group.offset_left = -350
	prompt_group.offset_right = 350
	prompt_group.offset_top = top
	prompt_group.offset_bottom = top + 76
	toast.offset_left = -320
	toast.offset_right = 320
	toast.offset_top = -118 if touch_enabled else -65
	toast.offset_bottom = -76 if touch_enabled else -23

## On a touch screen the hint shows the very button to press, not a generic hand.
func _action_icon(action: String) -> Texture2D:
	if profile.kind == "touch" and action in ["interact", "lighter"]:
		return load(Touch.ART + "action_buttons/touch_%s_normal.png" % action)
	return icon_texture(profile.icon(action))

func set_prompt(action: String, text: String) -> void:
	prompt_action = action
	prompt.text = text
	prompt_group.visible = not text.is_empty() and not menu.visible
	if profile != null:
		prompt_icon.texture = _action_icon(action)

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _build_menu(canvas: Control) -> void:
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(menu)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.010, 0.006, 0.008, 0.97)
	menu.add_child(shade)
	# The same night as in the opening, far off behind the panel.
	var night := TextureRect.new()
	night.texture = load("res://assets/ui/boot/intro_sky.jpg")
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	night.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	night.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	night.modulate = Color(1, 1, 1, 0.34)
	menu.add_child(night)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(center)
	var frame:=PanelContainer.new()
	frame.name="SuppliedMenuPanel"
	frame.add_theme_stylebox_override("panel",UISkin.panel_style(true))
	frame.custom_minimum_size.x=724
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 620
	stack.add_theme_constant_override("separation", 10)
	frame.add_child(stack)
	menu_title = _label("Rumah Singgah", 48, Color(0.88, 0.85, 0.78))
	stack.add_child(menu_title)
	menu_title.add_theme_font_override("font",UISkin.heading_font())
	stack.add_child(_label("Catatan yang Hilang", 19, Color("b9ad98")))
	stack.add_child(UISkin.divider())
	controls_label = _label("", 17, Color(0.72, 0.70, 0.65))
	controls_label.add_theme_constant_override("line_spacing", 7)
	controls_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(controls_label)
	continue_button=Button.new()
	continue_button.text="LANJUTKAN"
	continue_button.custom_minimum_size.y=66
	UISkin.decorate_button(continue_button)
	continue_button.visible=false
	continue_button.pressed.connect(func(): continue_requested.emit())
	stack.add_child(continue_button)
	start_button = Button.new()
	start_button.text = "MASUK"
	start_button.custom_minimum_size.y = 66
	UISkin.decorate_button(start_button)
	start_button.pressed.connect(func(): start_requested.emit())
	stack.add_child(start_button)
	start_button.grab_focus()
	settings_button=Button.new()
	settings_button.text="PENGATURAN"
	settings_button.custom_minimum_size.y=66
	UISkin.decorate_button(settings_button)
	settings_button.pressed.connect(open_settings)
	stack.add_child(settings_button)
	save_quit_button=Button.new()
	save_quit_button.text="KELUAR"
	save_quit_button.custom_minimum_size.y=66
	UISkin.decorate_button(save_quit_button)
	save_quit_button.pressed.connect(func(): save_quit_requested.emit())
	stack.add_child(save_quit_button)
	var footer:=HBoxContainer.new()
	footer.add_theme_constant_override("separation",20)
	stack.add_child(footer)
	var version:=_label("v"+str(ProjectSettings.get_setting("application/config/version","0.1.0")),16,Color(.7,.65,.55))
	version.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	footer.add_child(version)
	update_button=Button.new()
	update_button.text="PEMBARUAN"
	update_button.custom_minimum_size=Vector2(220,50)
	UISkin.decorate_button(update_button,true)
	update_button.pressed.connect(func(): update_requested.emit())
	footer.add_child(update_button)
	# A browser tab always serves the newest build and has nothing to quit.
	if OS.has_feature("web"):
		update_button.visible=false
		save_quit_button.visible=false
	new_game_dialog=ConfirmationDialog.new()
	new_game_dialog.theme=UISkin.theme()
	new_game_dialog.get_ok_button().custom_minimum_size=Vector2(180,54)
	new_game_dialog.get_cancel_button().custom_minimum_size=Vector2(140,54)
	new_game_dialog.title="Mulai permainan baru?"
	new_game_dialog.dialog_text="Progres tersimpan akan diganti setelah permainan baru dimulai."
	new_game_dialog.ok_button_text="MAIN BARU"
	new_game_dialog.cancel_button_text="BATAL"
	new_game_dialog.confirmed.connect(func(): new_game_confirmed.emit())
	new_game_dialog.canceled.connect(func():
		if continue_button.visible: continue_button.grab_focus())
	add_child(new_game_dialog)

## Sound and comfort options. Every row works with mouse, touch, keys and a gamepad:
## up/down moves between rows, left/right changes the focused one.
func _build_settings(canvas: Control) -> void:
	settings_panel = Control.new()
	settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_panel.visible = false
	canvas.add_child(settings_panel)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.006, 0.008, 0.012, 0.97)
	settings_panel.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_panel.add_child(center)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UISkin.panel_style(true))
	frame.custom_minimum_size.x = 724
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	frame.add_child(stack)
	var title := _label("Pengaturan", 34, Color(0.88, 0.85, 0.78))
	title.add_theme_font_override("font", UISkin.heading_font())
	stack.add_child(title)
	stack.add_child(UISkin.divider())
	for row in [["VOLUME UTAMA", "master", 1.5], ["MUSIK & SUASANA", "music", 1.0], ["EFEK SUARA", "effects", 1.0]]:
		_volume_row(stack, row[0], row[1], row[2])
	_toggle_row(stack, "GETARAN STIK / HP", "rumble")
	_button_row(stack, "CEK STIK", "TES GETARAN", func(): rumble_test_requested.emit())
	rumble_report = _label("", 15, Color("d8c79f"))
	rumble_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rumble_report.custom_minimum_size.x = 660
	rumble_report.visible = false
	stack.add_child(rumble_report)
	_toggle_row(stack, "PETA KECIL", "minimap")
	_quality_row(stack)
	_toggle_row(stack, "METER PERFORMA", "show_fps")
	_toggle_row(stack, "KEDIPAN LAMPU", "flicker")
	var hint := _label("Stik: atas/bawah memilih, kiri/kanan mengubah.", 16, Color("b9ad98"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(hint)
	var back := Button.new()
	back.text = "KEMBALI"
	back.custom_minimum_size.y = 52
	UISkin.decorate_button(back)
	back.pressed.connect(close_settings)
	stack.add_child(back)

func _row(stack: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 44
	row.add_theme_constant_override("separation", 18)
	var label := _label(text, 20, Color(0.86, 0.82, 0.74))
	label.custom_minimum_size.x = 250
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	stack.add_child(row)
	return row

## Lights the row name up while its control has focus, so pad users see where they are.
func _mark_focus(row: HBoxContainer, control: Control) -> void:
	var label: Label = row.get_child(0)
	control.focus_entered.connect(func(): label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.30)))
	control.focus_exited.connect(func(): label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.74)))

func _volume_row(stack: Control, text: String, key: String, top: float) -> void:
	var row := _row(stack, text)
	var slider := HSlider.new()
	slider.name = key
	slider.min_value = 0.0
	slider.max_value = top
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 40
	slider.add_theme_stylebox_override("slider", UISkin.sliced("settings_ui/slider_track.png", 10, Vector4(0, 9, 0, 9)))
	for state in ["grabber_area", "grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state, UISkin.sliced("settings_ui/slider_fill.png", 10, Vector4(0, 9, 0, 9)))
	slider.add_theme_icon_override("grabber", UISkin.texture("settings_ui/slider_grabber_normal.png"))
	slider.add_theme_icon_override("grabber_highlight", UISkin.texture("settings_ui/slider_grabber_hover.png"))
	row.add_child(slider)
	var amount := _label("", 20, Color(0.86, 0.82, 0.74))
	amount.custom_minimum_size.x = 76
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(amount)
	slider.value = Settings.values[key]
	amount.text = "%d%%" % roundi(slider.value * 100)
	slider.value_changed.connect(func(value: float):
		Settings.set_value(key, value)
		amount.text = "%d%%" % roundi(value * 100)
		if key != "music": Sounds.play(self, "dial", 0.0))
	_mark_focus(row, slider)
	if settings_first == null:
		settings_first = slider

func _toggle_row(stack: Control, text: String, key: String) -> void:
	var row := _row(stack, text)
	var button := Button.new()
	button.name = key
	button.toggle_mode = true
	button.button_pressed = Settings.values[key]
	button.text = "NYALA" if button.button_pressed else "MATI"
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 42
	UISkin.decorate_button(button, true)
	button.toggled.connect(func(on: bool):
		Settings.set_value(key, on)
		button.text = "NYALA" if on else "MATI"
		Sounds.play(self, "dial", 0.0)
		if key == "rumble" and on: rumble_test_requested.emit())
	row.add_child(button)
	_mark_focus(row, button)

func _button_row(stack: Control, text: String, caption: String, action: Callable) -> Button:
	var row := _row(stack, text)
	var button := Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 42
	UISkin.decorate_button(button, true)
	button.pressed.connect(action)
	row.add_child(button)
	_mark_focus(row, button)
	return button

func _quality_row(stack: Control) -> void:
	var caption := func() -> String:
		var chosen: int = Settings.values.graphics
		return "OTOMATIS (%s)" % Quality.NAMES[Quality.automatic()] if chosen == 0 else Quality.NAMES[chosen - 1]
	var button := _button_row(stack, "KUALITAS GAMBAR", caption.call(), func(): pass)
	button.name = "graphics"
	button.pressed.connect(func():
		Settings.set_value("graphics", (Settings.values.graphics + 1) % 4)
		button.text = caption.call()
		Sounds.play(self, "dial", 0.0)
		quality_changed.emit())

func show_rumble_report(text: String) -> void:
	rumble_report.text = text
	rumble_report.visible = not text.is_empty()

func open_settings() -> void:
	rumble_report.visible = false
	settings_panel.visible = true
	settings_first.grab_focus()

func close_settings() -> void:
	settings_panel.visible = false
	Settings.save()
	if menu.visible: settings_button.grab_focus()

## A click or tap can leave nothing focused; the next pad or key press restores it.
func ensure_menu_focus() -> void:
	if get_viewport().gui_get_focus_owner() != null:
		return
	if settings_panel.visible:
		settings_first.grab_focus()
	elif menu.visible:
		(continue_button if continue_button.visible else start_button).grab_focus()

func configure_save_menu(available: bool, chapter_number: int, playing: bool, finished: bool) -> void:
	continue_button.visible=available and not playing and not finished
	continue_button.text="LANJUTKAN • CHAPTER %d" % chapter_number
	save_quit_button.text="SIMPAN & KELUAR" if playing else "KELUAR"
	if not playing and not finished and available:
		start_button.text="MAIN BARU"
	if menu.visible and continue_button.visible: continue_button.grab_focus()

const INK := Color(0.11, 0.075, 0.05)

## Documents read as paper: each kind has its own sheet, and testimonies lean like handwriting.
func _build_note(canvas: Control) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.visible = false
	canvas.add_child(dim)
	note_panel = PanelContainer.new()
	note_panel.anchor_left = 0.19
	note_panel.anchor_right = 0.81
	note_panel.anchor_top = 0.04
	note_panel.anchor_bottom = 0.96
	canvas.add_child(note_panel)
	note_panel.visibility_changed.connect(func():
		dim.visible = note_panel.visible
		_refresh_profile())
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	note_panel.add_child(stack)
	note_title = _label("CATATAN PENGELOLA", 25, Color(0.3, 0.07, 0.04))
	note_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_title.add_theme_font_override("font",UISkin.heading_font())
	stack.add_child(note_title)
	var rule := ColorRect.new()
	rule.color = Color(0.3, 0.07, 0.04, 0.55)
	rule.custom_minimum_size.y = 2
	stack.add_child(rule)
	var body := _label("", 21, INK)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("line_spacing",5)
	note_body = body
	note_scroll = ScrollContainer.new()
	note_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	note_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(note_scroll)
	note_scroll.add_child(body)
	var close := Button.new()
	close.text = "TUTUP CATATAN"
	close.custom_minimum_size.y=58
	UISkin.decorate_button(close)
	close.pressed.connect(func(): interact_requested.emit())
	stack.add_child(close)
	_style_note("")
	note_panel.visible = false

func _style_note(title: String) -> void:
	var sheet := "paper"
	if title.begins_with("CATATAN"): sheet = "paper_ledger"
	elif title.begins_with("BERKAS") or title.begins_with("DAFTAR"): sheet = "paper_file"
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/textures/%s.jpg" % sheet)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 64)
	style.set_content_margin(SIDE_LEFT, 72 if sheet != "paper" else 52)
	style.set_content_margin(SIDE_RIGHT, 52)
	style.set_content_margin(SIDE_TOP, 40)
	style.set_content_margin(SIDE_BOTTOM, 34)
	note_panel.add_theme_stylebox_override("panel", style)
	var font: Font = UISkin.reading_font()
	if title.begins_with("KESAKSIAN") or title.begins_with("BERKAS"):
		var hand := FontVariation.new()
		hand.base_font = font
		hand.variation_transform = Transform2D(Vector2(1, 0.2), Vector2(0, 1), Vector2.ZERO)
		font = hand
	note_body.add_theme_font_override("font", font)

func show_note(title: String, body: String) -> void:
	_style_note(title)
	note_title.text = title
	note_body.text = body
	note_scroll.scroll_vertical = 0
	# The sheet settles into view with a soft rustle.
	note_panel.modulate.a = 0.0
	note_panel.pivot_offset = note_panel.size * 0.5
	note_panel.scale = Vector2(0.94, 0.94)
	note_panel.rotation = -0.012
	var tween := create_tween().set_parallel().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(note_panel, "modulate:a", 1.0, 0.18)
	tween.tween_property(note_panel, "scale", Vector2.ONE, 0.22).set_ease(Tween.EASE_OUT)
	tween.tween_property(note_panel, "rotation", 0.0, 0.22).set_ease(Tween.EASE_OUT)
	Sounds.play(self, "paper", -2.0)

func set_playing(playing: bool) -> void:
	menu.visible = not playing
	if not playing:
		touch.reset()
		if continue_button.visible: continue_button.grab_focus()
		else: start_button.grab_focus()
	_refresh_profile()

func show_message(text: String) -> void:
	toast.text = text
	toast_remaining = 2.5

func update_lighter(lighter, _speed: float) -> void:
	hold_track.visible = lighter.state == 4
	hold_track.value = 100.0 * lighter.ignition_progress()

func _process(delta: float) -> void:
	meter.keeper = keeper
	meter.update(delta, Settings.values.show_fps)
	minimap.update(delta, Settings.values.minimap and not menu.visible and not note_panel.visible and not settings_panel.visible and blackout.color.a < 0.4)
	if note_panel.visible:
		var scroll := clampf(Input.get_axis("look_up", "look_down") + Input.get_axis("ui_up", "ui_down"), -1.0, 1.0)
		note_scroll.scroll_vertical += roundi(scroll * 420.0 * delta)
	if not get_tree().paused:
		toast_remaining = maxf(0.0, toast_remaining - delta)
		if toast_remaining <= 0.0:
			toast.text = ""

## From the M key or the pad: the same switch as in the settings.
func toggle_minimap() -> void:
	var on: bool = not Settings.values.minimap
	Settings.set_value("minimap", on)
	Settings.save()
	var row: Button = settings_panel.find_child("minimap", true, false)
	row.set_pressed_no_signal(on)
	row.text = "NYALA" if on else "MATI"
	show_message("Peta kecil nyala." if on else "Peta kecil mati.")

func set_blackout(alpha: float) -> void:
	blackout.color.a=clampf(alpha,0,1)
