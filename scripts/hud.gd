extends CanvasLayer

signal start_requested
signal interact_requested
signal lighter_hold_changed(pressed: bool)
signal pause_requested
const Touch = preload("res://scripts/touch_controls.gd")
var profile
var menu: Control
var menu_title: Label
var menu_context_text := ""
var start_button: Button
var controls_label: Label
var prompt_group: CenterContainer
var prompt: Label
var prompt_icon: TextureRect
var toast: Label
var status: Label
var heat_group: Control
var heat_fill: ColorRect
var hold_track: ColorRect
var hold_fill: ColorRect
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
	prompt_group.size = Vector2(740, 64)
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
	prompt_icon.custom_minimum_size = Vector2(42, 42)
	prompt_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prompt_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(prompt_icon)
	prompt = _label("", 19, Color(0.91, 0.86, 0.77))
	row.add_child(prompt)
	hold_track = ColorRect.new()
	hold_track.custom_minimum_size = Vector2(180, 3)
	hold_track.color = Color(0.16, 0.15, 0.13)
	hold_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prompt_stack.add_child(hold_track)
	hold_fill = ColorRect.new()
	hold_fill.color = Color(0.77, 0.62, 0.40)
	hold_fill.size.y = 3
	hold_track.add_child(hold_fill)
	hold_track.visible = false
	prompt_group.visible = false
	toast = _label("", 17, Color(0.80, 0.77, 0.70))
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast.position = Vector2(-350, -65)
	toast.size = Vector2(700, 42)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	canvas.add_child(toast)
	heat_group = Control.new()
	heat_group.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	heat_group.position = Vector2(-252, -72)
	heat_group.size = Vector2(220, 48)
	heat_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(heat_group)
	status = _label("", 15, Color(0.72, 0.65, 0.54))
	status.size = Vector2(220, 28)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heat_group.add_child(status)
	var track := ColorRect.new()
	track.position.y = 35
	track.size = Vector2(220, 3)
	track.color = Color(0.12, 0.12, 0.11)
	heat_group.add_child(track)
	heat_fill = ColorRect.new()
	heat_fill.size.y = 3
	heat_fill.color = Color(0.72, 0.38, 0.14)
	track.add_child(heat_fill)
	heat_group.visible = false
	touch = Touch.new()
	canvas.add_child(touch)
	touch.interact_pressed.connect(func(): interact_requested.emit())
	touch.lighter_hold_changed.connect(func(pressed: bool): lighter_hold_changed.emit(pressed))
	touch.pause_pressed.connect(func(): pause_requested.emit())
	touch.visible = false
	_build_menu(canvas)
	_build_note(canvas)

func bind_profile(input_profile) -> void:
	profile = input_profile
	profile.changed.connect(_refresh_profile)
	_refresh_profile()

func icon_texture(id: String) -> Texture2D:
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
	prompt_icon.texture = icon_texture(profile.icon(prompt_action))
	if touch_enabled:
		controls_label.text = "Geser kiri untuk berjalan, kanan-tengah untuk melihat.\nTahan API untuk menyalakan korek. Ketuk untuk memadamkan.\nAMBIL untuk mengambil benda dan menyalakan lilin."
	elif profile.kind == "keyboard":
		controls_label.text = "WASD bergerak   /   Mouse melihat   /   Shift bergerak cepat\nTahan F untuk menyalakan korek. Tekan F untuk memadamkan.\nE untuk berinteraksi   /   Esc untuk jeda"
	else:
		controls_label.text = "Analog kiri bergerak   /   Analog kanan melihat\nTahan %s untuk korek. %s untuk berinteraksi.\nL3 bergerak cepat   /   %s untuk jeda" % [profile.instruction("lighter"), profile.instruction("interact"), "Options" if profile.kind == "playstation" else "Menu"]
	if not menu_context_text.is_empty():
		controls_label.text = menu_context_text
	_apply_layout()

func _apply_layout() -> void:
	var top := -192 if touch_enabled else -132
	prompt_group.offset_left = -350
	prompt_group.offset_right = 350
	prompt_group.offset_top = top
	prompt_group.offset_bottom = top + 64
	toast.offset_left = -320
	toast.offset_right = 320
	toast.offset_top = -118 if touch_enabled else -65
	toast.offset_bottom = -76 if touch_enabled else -23
	heat_group.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT if touch_enabled else Control.PRESET_BOTTOM_RIGHT)
	heat_group.offset_left = -252
	heat_group.offset_right = -32
	heat_group.offset_top = 24 if touch_enabled else -72
	heat_group.offset_bottom = 72 if touch_enabled else -24

func set_prompt(action: String, text: String) -> void:
	prompt_action = action
	prompt.text = text
	prompt_group.visible = not text.is_empty() and not menu.visible
	if profile != null:
		prompt_icon.texture = icon_texture(profile.icon(action))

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
	shade.color = Color(0.008, 0.01, 0.014, 0.96)
	menu.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.add_child(center)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 620
	stack.add_theme_constant_override("separation", 24)
	center.add_child(stack)
	menu_title = _label("Rumah Singgah", 52, Color(0.88, 0.85, 0.78))
	stack.add_child(menu_title)
	stack.add_child(_label("Catatan yang Hilang", 21, Color(0.70, 0.65, 0.55)))
	controls_label = _label("", 18, Color(0.72, 0.70, 0.65))
	controls_label.add_theme_constant_override("line_spacing", 10)
	stack.add_child(controls_label)
	start_button = Button.new()
	start_button.text = "MASUK"
	start_button.custom_minimum_size.y = 54
	start_button.pressed.connect(func(): start_requested.emit())
	stack.add_child(start_button)
	start_button.grab_focus()

func _build_note(canvas: Control) -> void:
	note_panel = PanelContainer.new()
	note_panel.anchor_left = 0.12
	note_panel.anchor_right = 0.88
	note_panel.anchor_top = 0.10
	note_panel.anchor_bottom = 0.90
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.105, 0.08)
	style.content_margin_left = 30
	style.content_margin_right = 30
	style.content_margin_top = 25
	style.content_margin_bottom = 25
	note_panel.add_theme_stylebox_override("panel", style)
	canvas.add_child(note_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 18)
	note_panel.add_child(stack)
	note_title = _label("CATATAN PENGELOLA", 23, Color(0.88, 0.78, 0.61))
	note_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(note_title)
	var body := _label("Mereka datang dengan keyakinan yang berbeda. Ketika api membesar, mereka saling membangunkan dan membuka kamar satu per satu.\n\nSeseorang telah menghapus nama orang yang terakhir kembali ke dalam bangunan.", 20, Color(0.85, 0.80, 0.69))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_body = body
	note_scroll = ScrollContainer.new()
	note_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	note_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(note_scroll)
	note_scroll.add_child(body)
	var close := Button.new()
	close.text = "Tutup"
	close.pressed.connect(func(): interact_requested.emit())
	stack.add_child(close)
	note_panel.visible = false

func show_note(title: String, body: String) -> void:
	note_title.text = title
	note_body.text = body
	note_scroll.scroll_vertical = 0

func set_playing(playing: bool) -> void:
	menu.visible = not playing
	if not playing:
		touch.reset()
		start_button.grab_focus()
	_refresh_profile()

func show_message(text: String) -> void:
	toast.text = text
	toast_remaining = 2.5

func update_lighter(lighter, _speed: float) -> void:
	heat_group.visible = lighter.has_extinguished and lighter.state in [2, 3] and not menu.visible
	heat_fill.size.x = 220.0 * lighter.heat_seconds / 40.0
	status.text = "Mendinginkan  %.1f dtk" % lighter.cooldown_remaining if lighter.state == 3 else "Korek  %.1f dtk" % (40.0 - lighter.heat_seconds)
	hold_track.visible = lighter.state == 4
	hold_fill.size.x = 180.0 * lighter.ignition_progress()

func _process(delta: float) -> void:
	if note_panel.visible:
		note_scroll.scroll_vertical += roundi(Input.get_axis("look_up", "look_down") * 360.0 * delta)
	if not get_tree().paused:
		toast_remaining = maxf(0.0, toast_remaining - delta)
		if toast_remaining <= 0.0:
			toast.text = ""
