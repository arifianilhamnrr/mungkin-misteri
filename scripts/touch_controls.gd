extends Control

signal interact_pressed
signal lighter_hold_changed(pressed: bool)
var lighter_button: Button
signal pause_pressed
var move_vector := Vector2.ZERO
var look_delta := Vector2.ZERO
var move_finger := -1
var look_finger := -1
var move_origin := Vector2.ZERO
var move_position := Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_button("AMBIL", Vector2(-220, -110), interact_pressed)
	lighter_button = _add_button("API", Vector2(-110, -210), Signal())
	lighter_button.keep_pressed_outside = true
	lighter_button.button_down.connect(func(): lighter_hold_changed.emit(true))
	lighter_button.button_up.connect(func(): lighter_hold_changed.emit(false))
	var pause := Button.new()
	var image := Image.new()
	image.load_svg_from_string(FileAccess.get_file_as_string("res://assets/ui/input/pause.svg"))
	pause.icon = ImageTexture.create_from_image(image)
	pause.expand_icon = true
	pause.position = Vector2(22, 22)
	pause.custom_minimum_size = Vector2(60, 52)
	pause.pressed.connect(func(): pause_pressed.emit())
	add_child(pause)

func _add_button(text: String, offset: Vector2, action: Signal) -> Button:
	var button := Button.new()
	button.text = text
	button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	button.position = offset
	button.size = Vector2(96, 76)
	button.modulate = Color(1, 1, 1, 0.75)
	if not action.is_null():
		button.pressed.connect(func(): action.emit())
	add_child(button)
	return button

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < size.x * 0.42 and event.position.y > size.y * 0.35 and move_finger == -1:
				move_finger = event.index
				move_origin = event.position
				move_position = event.position
			elif event.position.x > size.x * 0.42 and event.position.x < size.x - 230 and look_finger == -1:
				look_finger = event.index
		else:
			if event.index == move_finger:
				move_finger = -1
				move_vector = Vector2.ZERO
			if event.index == look_finger:
				look_finger = -1
	elif event is InputEventScreenDrag:
		if event.index == move_finger:
			move_position = event.position
			move_vector = ((move_position - move_origin) / 95.0).limit_length(1.0)
		elif event.index == look_finger:
			look_delta += event.relative
	queue_redraw()

func reset() -> void:
	lighter_hold_changed.emit(false)
	move_finger = -1
	look_finger = -1
	move_vector = Vector2.ZERO
	look_delta = Vector2.ZERO
	queue_redraw()

func _draw() -> void:
	if move_finger >= 0:
		draw_circle(move_origin, 95, Color(0.7, 0.7, 0.7, 0.12))
		draw_arc(move_origin, 95 * 0.6, 0, TAU, 48, Color(0.85, 0.6, 0.3, 0.4), 2)
		draw_circle(move_origin + move_vector * 95, 25, Color(0.85, 0.8, 0.7, 0.3))
