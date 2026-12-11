extends Control
## Each finger is tracked separately, so moving and holding the lighter work together.
const UISkin=preload("res://scripts/ui_skin.gd")
const ART:="res://assets/ui/android_touch/"
signal interact_pressed
signal lighter_hold_changed(pressed: bool)
signal sprint_hold_changed(pressed: bool)
signal pause_pressed
var lighter_button: Button
var action_buttons: Dictionary={}
var finger_actions: Dictionary={}
var move_vector:=Vector2.ZERO
var look_delta:=Vector2.ZERO
var move_finger:=-1
var look_finger:=-1
var move_origin:=Vector2.ZERO
var move_position:=Vector2.ZERO
var joystick_base: Texture2D
var joystick_knob: Texture2D
var joystick_pressed: Texture2D

func _ready() -> void:
	theme=UISkin.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	joystick_base=load(ART+"joystick/joystick_base.png")
	joystick_knob=load(ART+"joystick/joystick_knob_normal.png")
	joystick_pressed=load(ART+"joystick/joystick_knob_pressed.png")
	_make_button("interact","interact",Vector2(-238,-148),"AMBIL")
	lighter_button=_make_button("lighter","lighter",Vector2(-124,-260),"TAHAN API")
	_make_button("sprint","sprint",Vector2(-124,-148),"LARI")
	var pause:=_make_button("pause","pause",Vector2(24,24),"")
	pause.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	pause.position=Vector2(24,24)
	pause.custom_minimum_size=Vector2(72,72)
	pause.size=Vector2(72,72)
	# Keep semantic button signals usable by keyboard/testing without relying on mouse emulation.
	lighter_button.button_down.connect(func(): lighter_hold_changed.emit(true))
	lighter_button.button_up.connect(func(): lighter_hold_changed.emit(false))
	resized.connect(queue_redraw)
	visibility_changed.connect(func():
		if not is_visible_in_tree(): reset())

func _make_button(action: String,asset: String,offset: Vector2,label_text: String) -> Button:
	var button:=Button.new()
	button.name=action.to_pascal_case()
	button.toggle_mode=true
	button.mouse_filter=Control.MOUSE_FILTER_IGNORE
	button.focus_mode=Control.FOCUS_NONE
	button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	button.position=offset
	button.size=Vector2(104,104)
	button.custom_minimum_size=Vector2(104,104)
	for state in ["normal","pressed","hover","hover_pressed","focus"]:
		var style:=StyleBoxTexture.new()
		style.texture=load(ART+"action_buttons/touch_"+asset+("_pressed.png" if state in ["pressed","hover_pressed"] else "_normal.png"))
		style.content_margin_left=0
		style.content_margin_right=0
		style.content_margin_top=0
		style.content_margin_bottom=0
		button.add_theme_stylebox_override(state,style)
	add_child(button)
	if not label_text.is_empty():
		var label:=Label.new()
		label.text=label_text
		label.add_theme_font_size_override("font_size",14)
		label.add_theme_color_override("font_color",Color("e1d9ca"))
		label.add_theme_color_override("font_shadow_color",Color.BLACK)
		label.add_theme_constant_override("shadow_offset_y",2)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter=Control.MOUSE_FILTER_IGNORE
		label.position=Vector2(-12,103)
		label.size=Vector2(128,22)
		button.add_child(label)
	action_buttons[action]=button
	return button

func _stick_center() -> Vector2:
	return Vector2(154,size.y-150)

func _set_action(action: String,pressed: bool) -> void:
	var button: Button=action_buttons[action]
	button.set_pressed_no_signal(pressed)
	match action:
		"lighter": lighter_hold_changed.emit(pressed)
		"sprint": sprint_hold_changed.emit(pressed)
		"interact":
			if pressed: interact_pressed.emit()
		"pause":
			if pressed: pause_pressed.emit()

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventScreenTouch:
		if event.pressed:
			for action in action_buttons:
				var button: Button=action_buttons[action]
				if button.get_global_rect().has_point(event.position):
					if action not in finger_actions.values():
						finger_actions[event.index]=action
						_set_action(action,true)
					get_viewport().set_input_as_handled()
					return
			if event.position.distance_to(_stick_center())<=118 and move_finger<0:
				move_finger=event.index
				move_origin=_stick_center()
				move_position=event.position
				move_vector=((move_position-move_origin)/95.0).limit_length(1)
			elif event.position.x>size.x*.42 and look_finger<0:
				look_finger=event.index
		else:
			if finger_actions.has(event.index):
				var action: String=finger_actions[event.index]
				finger_actions.erase(event.index)
				_set_action(action,false)
			if event.index==move_finger:
				move_finger=-1
				move_vector=Vector2.ZERO
			if event.index==look_finger: look_finger=-1
	elif event is InputEventScreenDrag:
		if event.index==move_finger:
			move_position=event.position
			move_vector=((move_position-move_origin)/95.0).limit_length(1)
		elif event.index==look_finger: look_delta+=event.relative
	queue_redraw()

func reset() -> void:
	for action in action_buttons:
		action_buttons[action].set_pressed_no_signal(false)
	finger_actions.clear()
	lighter_hold_changed.emit(false)
	sprint_hold_changed.emit(false)
	move_finger=-1
	look_finger=-1
	move_vector=Vector2.ZERO
	look_delta=Vector2.ZERO
	queue_redraw()

func _draw() -> void:
	if joystick_base==null: return
	var centre:=_stick_center()
	draw_texture_rect(joystick_base,Rect2(centre-Vector2(112,112),Vector2(224,224)),false,Color(1,1,1,.78))
	var knob:=joystick_pressed if move_finger>=0 else joystick_knob
	draw_texture_rect(knob,Rect2(centre+move_vector*62-Vector2(44,44),Vector2(88,88)),false,Color(1,1,1,.9))
