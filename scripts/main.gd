extends Node3D

const Player = preload("res://scripts/player.gd")
const HUD = preload("res://scripts/hud.gd")
const InputProfile = preload("res://scripts/input_profile.gd")
const Haptics = preload("res://scripts/haptics.gd")
var input_profile = InputProfile.new()
var haptics
var ghost: Node3D
var ghost_materials: Array[StandardMaterial3D] = []
var ghost_seen := false
var shadow_candle: OmniLight3D
var ghost_elapsed := -1.0
const GHOST_DURATION := 8.5
var player
var hud
var started := false
var has_key := false
var lighter_pickup: StaticBody3D
var cells: Dictionary = {}
var wall_material: Material
var furniture_material: StandardMaterial3D
var current_target: StaticBody3D
var lit_candles := 0

func _ready() -> void:
	input_profile.touch_available = DisplayServer.is_touchscreen_available() or "--touch-test" in OS.get_cmdline_user_args()
	if input_profile.touch_available:
		input_profile.kind = "touch"
	_install_input()
	_setup_environment()
	wall_material = _source_material("wall")
	furniture_material = StandardMaterial3D.new()
	furniture_material.albedo_color = Color(0.10, 0.075, 0.055)
	furniture_material.roughness = 0.94
	_build_map()
	player = Player.new()
	player.name = "Player"
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.position = Vector3(0, 0.05, 0.65)
	add_child(player)
	hud = HUD.new()
	add_child(hud)
	hud.bind_profile(input_profile)
	haptics = Haptics.new()
	haptics.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(haptics)
	input_profile.changed.connect(_on_profile_changed)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	player.haptic_requested.connect(haptics.play)
	_make_ghost()
	hud.start_requested.connect(begin_game)
	hud.interact_requested.connect(_interact)
	hud.lighter_hold_changed.connect(func(pressed: bool):
		player.touch_lighter_held = pressed and player.input_enabled)
	hud.pause_requested.connect(_toggle_pause)
	player.interaction_requested.connect(_interact)
	player.pause_requested.connect(_toggle_pause)
	player.message_requested.connect(hud.show_message)
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _install_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_fast": [KEY_SHIFT], "interact": [KEY_E],
		"lighter": [KEY_F], "pause_game": [KEY_ESCAPE],
		"look_left": [], "look_right": [], "look_up": [], "look_down": [],
	}
	for action in keys:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.18)
		for code in keys[action]:
			var event := InputEventKey.new()
			event.physical_keycode = code
			InputMap.action_add_event(action, event)
	var axes := {
		"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0],
		"look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0],
		"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	}
	for action in axes:
		var event := InputEventJoypadMotion.new()
		event.device = -1
		event.axis = axes[action][0]
		event.axis_value = axes[action][1]
		InputMap.action_add_event(action, event)
	for action in {"interact": JOY_BUTTON_A, "lighter": JOY_BUTTON_Y,
		"move_fast": JOY_BUTTON_LEFT_STICK, "pause_game": JOY_BUTTON_START}:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = {"interact": JOY_BUTTON_A, "lighter": JOY_BUTTON_Y,
			"move_fast": JOY_BUTTON_LEFT_STICK, "pause_game": JOY_BUTTON_START}[action]
		InputMap.action_add_event(action, event)

	var trigger := InputEventJoypadMotion.new()
	trigger.device = -1
	trigger.axis = JOY_AXIS_TRIGGER_RIGHT
	trigger.axis_value = 1.0
	InputMap.action_add_event("lighter", trigger)

func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.001, 0.002, 0.004)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.13, 0.18, 0.26)
	env.ambient_light_energy = 0.025
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.environment = env
	add_child(world)

func _build_map() -> void:
	for y in range(11):
		cells[Vector2i(0, y)] = true
	for room_y in [2, 5, 8]:
		var side := 1 if room_y == 5 else -1
		for x in [side, side * 2]:
			for y in [room_y, room_y + 1]:
				cells[Vector2i(x, y)] = true
	for cell in cells:
		var center := Vector3(cell.x * 2, 0, -cell.y * 2)
		var floor_model := _visual_exact("floor", Vector3(2, 0.16, 2))
		floor_model.position = center - Vector3(0, 0.16, 0)
		add_child(floor_model)
		_collider_box(center - Vector3(0, 0.09, 0), Vector3(2, 0.18, 2))
		_box(center + Vector3(0, 3.06, 0), Vector3(2, 0.12, 2), wall_material)
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var neighbor: Vector2i = cell + step
			var boundary := not cells.has(neighbor)
			# Side rooms have a single doorway rather than a full open wall.
			if cells.has(neighbor) and cell.x == 0 and step.x != 0:
				boundary = cell.y in [2, 5, 8]
			if not boundary:
				continue
			if cell == Vector2i(0, 10) and step == Vector2i(0, 1):
				_make_exit(center + Vector3(0, 0, -1))
				continue
			var position := center + Vector3(step.x, 1.5, -step.y)
			var size := Vector3(0.16, 3, 2) if step.x != 0 else Vector3(2, 3, 0.16)
			_wall(position, size, step)
	# A faint entrance glow helps locate the pickup, without lighting the corridor.
	var entrance_glow := OmniLight3D.new()
	entrance_glow.position = Vector3(0, 2.25, 0.8)
	entrance_glow.light_color = Color(0.30, 0.40, 0.56)
	entrance_glow.light_energy = 0.14
	entrance_glow.omni_range = 2.6
	entrance_glow.omni_attenuation = 1.4
	add_child(entrance_glow)
	_table(Vector3(0.32, 0, -0.95), Vector3(0.95, 0.82, 0.52))
	lighter_pickup = _interactable("lighter", Vector3(0.25, 0.99, -0.95), Vector3(0.33, 0.30, 0.35))
	var pickup_model := _visual_width("lighter", 0.18)
	pickup_model.position = Vector3(0, -0.10, 0)
	lighter_pickup.add_child(pickup_model)
	# Unlit safe spots. These become light sources only after player ignition.
	for location in [Vector3(-2.8, 0, -6.5), Vector3(3.0, 0, -12.3), Vector3(-2.8, 0, -18)]:
		_table(location, Vector3(1.2, 0.78, 0.65))
		_make_candle(location + Vector3(0.30, 0.80, 0))
	var book := _interactable("book", Vector3(-3.0, 0.91, -6.5), Vector3(0.65, 0.25, 0.50))
	var book_model := _visual_width("book_open", 0.58)
	book_model.position.y = -0.11
	book.add_child(book_model)
	var key := _interactable("key", Vector3(2.7, 0.88, -12.3), Vector3(0.4, 0.22, 0.3))
	var key_model := _visual_width("key", 0.22)
	var key_dimensions: Vector3 = key_model.get_meta("dimensions")
	key_model.scale *= key_dimensions.x / key_dimensions.y
	key_model.rotation.x = PI / 2.0
	key_model.position.y = -0.035
	key.add_child(key_model)
	for location in [Vector3(-4, 0, -4.7), Vector3(4, 0, -10.5), Vector3(-4, 0, -16.5)]:
		var cabinet := _visual_exact("cabinet", Vector3(1.05, 0.9, 0.48))
		cabinet.position = location
		add_child(cabinet)
		_collider_box(location + Vector3(0, 0.45, 0), Vector3(1.05, 0.9, 0.48))
	var crate := _visual_width("crate", 0.65)
	crate.position = Vector3(0.55, 0, -9.8)
	add_child(crate)
	_collider_box(crate.position + Vector3(0, 0.23, 0), Vector3(0.65, 0.46, 0.55))

func _source_material(id: String) -> Material:
	var model = load("res://assets/runtime/" + id + ".scn").instantiate()
	var mesh: MeshInstance3D = model.get_child(0)
	var result := mesh.get_active_material(0)
	model.free()
	return result

func _visual_width(id: String, width: float) -> Node3D:
	var model = load("res://assets/runtime/" + id + ".scn").instantiate()
	var dimensions: Vector3 = model.get_meta("dimensions")
	model.scale = Vector3.ONE * width / maxf(0.0001, dimensions.x)
	return model

func _visual_exact(id: String, target_size: Vector3) -> Node3D:
	var model = load("res://assets/runtime/" + id + ".scn").instantiate()
	var dimensions: Vector3 = model.get_meta("dimensions")
	model.scale = target_size / dimensions.max(Vector3.ONE * 0.0001)
	return model

func _box(position: Vector3, size: Vector3, material: Material) -> StaticBody3D:
	var body := _collider_box(position, size)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	body.add_child(mesh)
	return body

func _wall(position: Vector3, size: Vector3, step: Vector2i) -> void:
	var body := _collider_box(position, size)
	var panel := _visual_exact("wall", Vector3(2.0, 3.0, 0.18))
	panel.position.y = -1.5
	if step.x > 0:
		panel.rotation.y = -PI / 2.0
	elif step.x < 0:
		panel.rotation.y = PI / 2.0
	elif step.y < 0:
		panel.rotation.y = PI
	body.add_child(panel)
	var occluder := MeshInstance3D.new()
	var solid := BoxMesh.new()
	solid.size = Vector3(0.025, size.y, size.z) if step.x != 0 else Vector3(size.x, size.y, 0.025)
	occluder.position = Vector3(step.x, 0, -step.y) * 0.105
	occluder.mesh = solid
	occluder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	body.add_child(occluder)

func _collider_box(position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	add_child(body)
	return body

func _table(position: Vector3, size: Vector3) -> void:
	_box(position + Vector3(0, size.y, 0), Vector3(size.x, 0.08, size.z), furniture_material)
	for x in [-1, 1]:
		for z in [-1, 1]:
			_box(position + Vector3(x * size.x * 0.40, size.y * 0.5, z * size.z * 0.35),
				Vector3(0.065, size.y, 0.065), furniture_material)

func _interactable(kind: String, position: Vector3, size: Vector3) -> StaticBody3D:
	var body := _collider_box(position, size)
	body.set_meta("kind", kind)
	return body

func _make_candle(position: Vector3) -> void:
	var candle := _interactable("candle", position + Vector3(0, 0.23, 0), Vector3(0.42, 0.48, 0.42))
	candle.set_meta("lit", false)
	var model := _visual_width("candle", 0.32)
	model.position.y = -0.23
	model.get_child(0).visible = false
	candle.add_child(model)
	var light := OmniLight3D.new()
	light.name = "CandleLight"
	light.position.y = 0.23
	light.light_color = Color(1, 0.56, 0.23)
	light.light_energy = 0.72
	light.omni_range = 2.7
	light.omni_attenuation = 1.8
	light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	light.shadow_bias = 0.025
	light.shadow_normal_bias = 0.10
	light.visible = false
	candle.add_child(light)
	var fire := MeshInstance3D.new()
	fire.name = "Flame"
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 0.011
	sphere.height = 0.045
	fire.mesh = sphere
	fire.position.y = 0.21
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1, 0.65, 0.23)
	fire.material_override = material
	fire.visible = false
	candle.add_child(fire)

func _make_exit(position: Vector3) -> void:
	_box(position + Vector3(-0.83, 1.5, 0), Vector3(0.34, 3, 0.18), wall_material)
	_box(position + Vector3(0.83, 1.5, 0), Vector3(0.34, 3, 0.18), wall_material)
	_box(position + Vector3(0, 2.7, 0), Vector3(1.32, 0.6, 0.18), wall_material)
	var door := _interactable("door", position + Vector3(0, 1.15, 0), Vector3(1.32, 2.3, 0.15))
	var visual := _visual_exact("door", Vector3(1.32, 2.3, 0.15))
	visual.position.y = -1.15
	door.add_child(visual)
	var sign := Label3D.new()
	sign.text = "ARSIP BAWAH"
	sign.position = position + Vector3(0, 2.55, 0.13)
	sign.font_size = 28
	sign.pixel_size = 0.003
	sign.modulate = Color(0.10, 0.13, 0.10)
	add_child(sign)

func begin_game() -> void:
	started = true
	get_tree().paused = false
	player.input_enabled = true
	hud.set_playing(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.touch_enabled else Input.MOUSE_MODE_CAPTURED
	_on_profile_changed()

func _toggle_pause() -> void:
	if hud.note_panel.visible:
		hud.note_panel.visible = false
		player.input_enabled = true
		hud._refresh_profile()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.touch_enabled else Input.MOUSE_MODE_CAPTURED
		return
	if not started:
		begin_game()
		return
	get_tree().paused = not get_tree().paused
	player.input_enabled = not get_tree().paused
	player.cancel_actions()
	haptics.stop()
	hud.menu_title.text = "Jeda" if get_tree().paused else "Rumah Singgah"
	hud.start_button.text = "LANJUTKAN"
	hud.set_playing(not get_tree().paused)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if get_tree().paused or hud.touch_enabled else Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	input_profile.observe(event)
	if event.is_action_pressed("pause_game"):
		_toggle_pause()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not started or get_tree().paused:
		return
	player.touch_move = hud.touch.move_vector if hud.touch_enabled else Vector2.ZERO
	player.touch_look += hud.touch.look_delta
	hud.touch.look_delta = Vector2.ZERO
	_advance_ghost(delta)
	_update_candle_shadows()
	hud.update_lighter(player.lighter, player.horizontal_speed)
	current_target = _find_target()
	var lighter = player.lighter
	if hud.note_panel.visible:
		hud.set_prompt("interact", "Tutup catatan")
	elif player.reach_elapsed >= 0.0:
		hud.set_prompt("interact", "")
	elif lighter.state == 4:
		hud.set_prompt("lighter", "Menyalakan korek")
	elif lighter.awaiting_release and lighter.holding:
		hud.set_prompt("lighter", "Lepaskan, lalu tahan lagi")
	elif current_target != null:
		var kind: String = current_target.get_meta("kind")
		var descriptions := {"lighter": "Ambil korek", "book": "Baca catatan", "key": "Ambil kunci", "door": "Buka pintu arsip"}
		if kind == "candle":
			if current_target.get_meta("lit"):
				hud.set_prompt("interact", "Padamkan lilin")
			elif lighter.is_lit():
				hud.set_prompt("interact", "Nyalakan lilin")
			else:
				hud.set_prompt("lighter", "Tahan untuk menyalakan korek" if lighter.state != 3 else "")
		else:
			hud.set_prompt("interact", str(descriptions.get(kind, "Periksa")))
	elif lighter.state == 1:
		hud.set_prompt("lighter", "Tahan untuk menyalakan")
	else:
		hud.set_prompt("interact", "")

func _on_profile_changed() -> void:
	if haptics != null and haptics.device_id != input_profile.device_id:
		haptics.stop()
		haptics.device_id = input_profile.device_id
	if hud != null and started and not get_tree().paused and not hud.note_panel.visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if input_profile.kind == "touch" else Input.MOUSE_MODE_CAPTURED

func _on_joy_connection_changed(id: int, connected: bool) -> void:
	if not connected:
		var was_active: bool = id == input_profile.device_id
		input_profile.disconnected(id)
		if was_active:
			player.cancel_actions()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and started and haptics != null:
		haptics.stop()
		player.cancel_actions()

func _update_candle_shadows() -> void:
	var closest: OmniLight3D
	var nearest := 7.0
	for child in get_children():
		if child is StaticBody3D and child.get_meta("kind", "") == "candle":
			var light: OmniLight3D = child.get_node("CandleLight")
			var distance: float = player.global_position.distance_to(child.global_position)
			if child.get_meta("lit") and distance < nearest:
				closest = light
				nearest = distance
	if closest != shadow_candle:
		if is_instance_valid(shadow_candle):
			shadow_candle.shadow_enabled = false
		shadow_candle = closest
		if is_instance_valid(shadow_candle):
			shadow_candle.shadow_enabled = true

func _make_ghost() -> void:
	ghost = load("res://assets/runtime/ghost.scn").instantiate()
	var dimensions: Vector3 = ghost.get_meta("dimensions")
	ghost.scale = Vector3.ONE * 1.75 / dimensions.y
	ghost.position = Vector3(0, 0, -12.5)
	add_child(ghost)
	_prepare_ghost_nodes(ghost)
	ghost.visible = false

func _prepare_ghost_nodes(node: Node) -> void:
	if node is MeshInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface in node.mesh.get_surface_count():
			var material: StandardMaterial3D = node.get_active_material(surface).duplicate()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color(0.13, 0.17, 0.19, 0)
			node.set_surface_override_material(surface, material)
			ghost_materials.append(material)
	for child in node.get_children():
		_prepare_ghost_nodes(child)

func _start_haunt() -> void:
	if ghost_elapsed >= 0.0:
		return
	ghost_seen = true
	ghost_elapsed = 0.0
	ghost.visible = true
	ghost.position = Vector3(0, 0, player.position.z - 4.5)
	player.lighter.set_haunted(true)
	if player.lighter.is_lit():
		player.lighter.extinguish("presence")
	haptics.play("ghost")
	_start_ghost_animation(ghost)

func _start_ghost_animation(node: Node) -> void:
	if node is AnimationPlayer:
		for animation in node.get_animation_list():
			if animation != "RESET":
				node.speed_scale = 0.65
				node.play(animation)
				break
	for child in node.get_children():
		_start_ghost_animation(child)

func _advance_ghost(delta: float) -> void:
	if not ghost_seen and player.position.z < -7.2 and player.lighter.state != 0:
		_start_haunt()
	if ghost_elapsed < 0.0:
		return
	ghost_elapsed += delta
	var alpha := minf(ghost_elapsed / 0.3, 1.0) * clampf((GHOST_DURATION - ghost_elapsed) / 1.2, 0.0, 1.0)
	for material in ghost_materials:
		material.albedo_color.a = alpha * 0.82
	if ghost_elapsed >= GHOST_DURATION:
		ghost_elapsed = -1.0
		ghost.visible = false
		player.lighter.set_haunted(false)

func _find_target() -> StaticBody3D:
	var from: Vector3 = player.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - player.camera.global_basis.z * 2.4)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider is StaticBody3D and hit.collider.has_meta("kind"):
		return hit.collider
	return null

func _interact() -> void:
	if not started or get_tree().paused:
		return
	if hud.note_panel.visible:
		hud.note_panel.visible = false
		player.input_enabled = true
		hud._refresh_profile()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.touch_enabled else Input.MOUSE_MODE_CAPTURED
		return
	var target := _find_target()
	if target == null:
		return
	match str(target.get_meta("kind")):
		"lighter":
			pick_up_lighter()
		"candle":
			if target.get_meta("lit"):
				_set_candle(target, false)
			elif player.lighter.is_lit():
				player.reach_to_candle(target.global_position + Vector3(0, 0.23, 0), func():
					if is_instance_valid(target) and player.lighter.is_lit() and player.global_position.distance_to(target.global_position) < 2.7:
						_set_candle(target, true))
			else:
				hud.show_message("Nyalakan korek terlebih dahulu untuk menyalakan lilin.")
		"book":
			hud.note_panel.visible = true
			player.cancel_actions()
			player.input_enabled = false
			hud.touch.visible = false
			# Reading doesn't freeze a burning lighter's heat or cooldown.
			player.velocity = Vector3.ZERO
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		"key":
			has_key = true
			target.queue_free()
			hud.show_message("Kunci arsip ditemukan. Pintu ada di ujung lorong.")
		"door":
			if not has_key:
				hud.show_message("Terkunci. Temukan kunci di ruang sebelah kanan.")
			else:
				hud.show_message("Kunci cocok. Area selanjutnya belum tersedia dalam prototipe mekanik ini.")

func pick_up_lighter() -> void:
	player.lighter.acquire()
	if is_instance_valid(lighter_pickup):
		lighter_pickup.queue_free()
	hud.show_message("Korek ditemukan.")

func _set_candle(candle: StaticBody3D, lit: bool) -> void:
	candle.set_meta("lit", lit)
	candle.get_node("CandleLight").visible = lit
	candle.get_node("Flame").visible = lit
	lit_candles += 1 if lit else -1
	hud.show_message("Lilin menyala." if lit else "Lilin dipadamkan.")
