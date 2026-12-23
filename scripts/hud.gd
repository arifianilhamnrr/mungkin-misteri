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
	_build_note(canvas)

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
	prompt_icon.texture = icon_texture(profile.icon(prompt_action))
	if touch_enabled:
		controls_label.text = "Geser kiri untuk berjalan, kanan-tengah untuk melihat.\nTahan ikon korek untuk menyalakan api; ketuk untuk memadamkan.\nAMBIL untuk berinteraksi   /   Tahan LARI untuk bergerak cepat."
	elif profile.kind == "keyboard":
		controls_label.text = "WASD bergerak   /   Mouse melihat   /   Shift bergerak cepat\nTahan F untuk menyalakan korek. Tekan F untuk memadamkan.\nE untuk berinteraksi   /   Esc untuk jeda"
	else:
		controls_label.text = "Analog kiri bergerak   /   Analog kanan melihat\nTahan %s untuk korek. %s untuk berinteraksi.\nTahan L1 untuk lari   /   %s untuk jeda" % [profile.instruction("lighter"), profile.instruction("interact"), "Options" if profile.kind == "playstation" else "Menu"]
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
	if is_inside_tree():
		var rustle := AudioStreamPlayer.new()
		rustle.stream = Sounds.get_stream("paper")
		rustle.volume_db = -6.0
		add_child(rustle)
		rustle.finished.connect(rustle.queue_free)
		rustle.play()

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
	if note_panel.visible:
		note_scroll.scroll_vertical += roundi(Input.get_axis("look_up", "look_down") * 360.0 * delta)
	if not get_tree().paused:
		toast_remaining = maxf(0.0, toast_remaining - delta)
		if toast_remaining <= 0.0:
			toast.text = ""

func set_blackout(alpha: float) -> void:
	blackout.color.a=clampf(alpha,0,1)
