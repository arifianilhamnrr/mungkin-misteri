extends Node3D

const Player = preload("res://scripts/player.gd")
const HUD = preload("res://scripts/hud.gd")
const InputProfile = preload("res://scripts/input_profile.gd")
const Haptics = preload("res://scripts/haptics.gd")
const Music = preload("res://scripts/music.gd")
const Director = preload("res://scripts/encounter_director.gd")
const Props = preload("res://scripts/props.gd")
const Decor = preload("res://scripts/decor.gd")
const Scares = preload("res://scripts/scares.gd")
const Apparition = preload("res://scripts/apparition.gd")
var scares
var decor_refs: Dictionary = {}
const SaveGame = preload("res://scripts/save_game.gd")
var save_store = SaveGame.new()
# CLI regression/capture scripts must never replace the player's real save.
var saving_enabled := not ("--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args())
var restored_from_save := false
## Explored part of the map, as stored in the save file.
var explored := ""
var restoring := false
var saved_progress: Dictionary = {}
var autosave_elapsed := 0.0
var web_build := OS.has_feature("web")
var web_mouse_was_locked := false
var save_anchor := Vector3.ZERO
var menu_audio
var music
var director = Director.new()
var haunt_enabled := true
var haunt_delay := -1.0
var haunt_duration := GHOST_DURATION
var input_profile = InputProfile.new()
var haptics
var ghost: Node3D
var apparitions: Array = []
var unconscious := false
var blackout_elapsed := 0.0
var blackout_duration := 0.0
var blackout_pitch := 0.0
var ghost_caused_blackout := false
var ghost_seen := false
var ghost_elapsed := -1.0
const GHOST_DURATION := 8.5
const CANDLE_ENERGY := 1.0
const DOOR_OPEN := 1.62
const Sounds = preload("res://scripts/sounds.gd")
## Shadow-casting lights are expensive on phones and in browsers.
var candles: Array[StaticBody3D] = []
var keeper
var swing_doors: Array = []
var lunge_at := -1.0
var lunge_started := false
var ghost_run := 0.0
var scare_light: OmniLight3D
## Apparitions are solid: nobody walks through them.
var ghost_body: StaticBody3D
const GHOST_LAYER := 8
const FLOAT_HEIGHT := 1.25
const Flame = preload("res://scripts/flame.gd")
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
const Chapter = preload("res://scripts/chapter.gd")
const Batcher = preload("res://scripts/batcher.gd")
const Quality = preload("res://scripts/quality.gd")
const FrameKeeper = preload("res://scripts/frame_keeper.gd")
const Opening = preload("res://scripts/opening.gd")
var chapter = Chapter.new()
var chapter_time := 0.0
var chapter_finished := false
var power_gate: StaticBody3D
var north_gate: StaticBody3D
var fuse_pickup: StaticBody3D
var archive_chest: StaticBody3D
var ghost_variants: Array[Node3D] = []
var haunt_events: Array[Dictionary] = []
var haunt_cooldown := 0.0
var active_ghost := 0
var emergency_lights: Array[OmniLight3D] = []
var atmosphere: Environment
var first_candle_lit := false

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
	Batcher.run(self, _movable())
	Batcher.join_parts(self)
	for child in get_children():
		if child is StaticBody3D and child.get_meta("kind", "") == "candle":
			candles.append(child)
	player = Player.new()
	player.name = "Player"
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.position = _default_spawn()
	save_anchor = player.position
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
	player.striking.connect(haptics.hold)
	player.rescued.connect(func(): hud.show_message("Kembali ke pijakan terakhir."))
	menu_audio=get_node_or_null("/root/MenuBgm")
	if menu_audio==null:
		menu_audio=preload("res://scripts/menu_music.gd").new()
		add_child(menu_audio)
	music = Music.new()
	add_child(music)
	_make_ghost()
	scares = Scares.new()
	scares.game = self
	scares.chapter_number = _chapter_number()
	scares.lamps = decor_refs.get("lamps", [])
	scares.chair = decor_refs.get("chair")
	add_child(scares)
	keeper = FrameKeeper.new()
	add_child(keeper)
	keeper.struggling_changed.connect(_apply_quality)
	hud.keeper = keeper
	hud.minimap.setup(self, _chapter_number(), explored)
	hud.quality_changed.connect(func():
		Quality.struggling = false
		_apply_quality()
		keeper.restart())
	_apply_quality()
	hud.start_requested.connect(_start_requested)
	hud.new_game_confirmed.connect(begin_game)
	hud.continue_requested.connect(_continue_game)
	var updater_service=get_node_or_null("/root/GameUpdater")
	if updater_service!=null: updater_service.status_changed.connect(_on_update_status)
	hud.update_requested.connect(func():
		var updater=get_node_or_null("/root/GameUpdater")
		if updater!=null: updater.open_menu())
	hud.save_quit_requested.connect(_save_and_quit)
	hud.interact_requested.connect(_interact)
	hud.lighter_hold_changed.connect(func(pressed: bool):
		player.touch_lighter_held = pressed and player.input_enabled)
	hud.touch.jump_pressed.connect(player.jump)
	hud.touch.sprint_hold_changed.connect(func(pressed: bool):
		player.touch_sprinting=pressed and player.input_enabled)
	hud.pause_requested.connect(_toggle_pause)
	hud.rumble_test_requested.connect(func(): hud.show_rumble_report(haptics.test()))
	player.interaction_requested.connect(_interact)
	player.pause_requested.connect(_toggle_pause)
	player.message_requested.connect(hud.show_message)
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if saving_enabled:
		get_tree().auto_accept_quit = false
		saved_progress = save_store.load_game()
	_refresh_save_menu()
	var restore_packet: Dictionary = get_tree().get_meta("saved_game_restore", {})
	if restore_packet.get("scene", "") == scene_file_path and SaveGame.valid(restore_packet):
		get_tree().remove_meta("saved_game_restore")
		_restore_snapshot(restore_packet)
	else:
		_apply_chapter_handoff()
	if not started: menu_audio.enter_menu()

func _install_input() -> void:
	if get_tree().has_meta("controls_installed"):
		return
	get_tree().set_meta("controls_installed",true)
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_fast": [KEY_SHIFT], "interact": [KEY_E],
		"lighter": [KEY_F], "jump": [KEY_SPACE], "map": [KEY_M], "pause_game": [KEY_ESCAPE],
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
	var buttons := {"interact": JOY_BUTTON_A, "jump": JOY_BUTTON_X, "map": JOY_BUTTON_BACK,
		"move_fast": JOY_BUTTON_LEFT_SHOULDER, "pause_game": JOY_BUTTON_START}
	for action in buttons:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = buttons[action]
		InputMap.action_add_event(action, event)

	var trigger := InputEventJoypadMotion.new()
	trigger.device = -1
	trigger.axis = JOY_AXIS_TRIGGER_RIGHT
	trigger.axis_value = 1.0
	InputMap.action_add_event("lighter", trigger)
	# Godot's built-in menu actions let a stick move the selection but ship without
	# any gamepad button for OK or Back.
	for action in {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}:
		var event := InputEventJoypadButton.new()
		event.device = -1
		event.button_index = {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}[action]
		InputMap.action_add_event(action, event)

## Browsers release pointer lock on Esc without delivering the key to the game.
func _web_lost_mouse() -> bool:
	if input_profile.kind != "keyboard" or hud.note_panel.visible:
		web_mouse_was_locked = false
		return false
	var locked := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var lost := web_mouse_was_locked and not locked
	web_mouse_was_locked = locked
	return lost

## Pointer lock needs a click, for example after a chapter change.
func _unhandled_input(event: InputEvent) -> void:
	if not web_build or not started or get_tree().paused or hud.note_panel.visible:
		return
	if event is InputEventMouseButton and event.pressed and input_profile.kind == "keyboard":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Nodes that scripts swing, drop or hide; everything else is joined into large meshes.
func _movable() -> Array:
	var nodes: Array = []
	for value in decor_refs.values():
		if value is Array: nodes.append_array(value)
		else: nodes.append(value)
	for door in swing_doors:
		nodes.append(door.get_meta("hinge_node"))
	return nodes

func _apply_quality() -> void:
	Quality.apply(get_viewport())
	Quality.simplify(self)
	Quality.limit_lights(self)
	Quality.limit_distance(self)
	player.flame_light.shadow_enabled = Quality.flame_shadow()
	scares.motes.amount = [30, 60, 90][Quality.level()]

func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.001, 0.002, 0.004)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.20, 0.25, 0.38)
	env.ambient_light_energy = 0.46
	# Thin blue haze: distant shapes stay readable silhouettes instead of black.
	env.fog_enabled = true
	env.fog_light_color = Color(0.028, 0.036, 0.062)
	env.fog_density = 0.05
	atmosphere = env
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.environment = env
	add_child(world)

func _build_map() -> void:
	# Two rings linked through the landing. Grid cells are two meters wide.
	for y in range(12):
		cells[Vector2i(0, y)] = true
	for y in range(3, 12):
		cells[Vector2i(-6, y)] = true
	for y in [3, 11]:
		for x in range(-6, 1):
			cells[Vector2i(x, y)] = true
	for y in range(8, 19):
		for x in [0, 6]:
			cells[Vector2i(x, y)] = true
	for y in [8, 18]:
		for x in range(7):
			cells[Vector2i(x, y)] = true
	# Furnished alcoves and rooms reached from different sides of each ring.
	for corner in [Vector2i(-2, 2), Vector2i(-5, 5), Vector2i(-2, 8), Vector2i(4, 10), Vector2i(4, 16)]:
		for x in range(corner.x, corner.x + 2):
			for y in range(corner.y, corner.y + 2):
				cells[Vector2i(x, y)] = true
	# Access to west rooms and the archive landing.
	cells[Vector2i(-5, 5)] = true
	cells[Vector2i(-1, 9)] = true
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
			if not boundary:
				continue
			if cell == Vector2i(0, 18) and step == Vector2i(0, 1):
				_make_exit(center + Vector3(0, 0, -1))
				continue
			var position := center + Vector3(step.x, 1.5, -step.y)
			var size := Vector3(0.16, 3, 2) if step.x != 0 else Vector3(2, 3, 0.16)
			_wall(position, size, step)
	# A faint entrance glow helps locate the pickup, without lighting the corridor.
	var entrance_glow := OmniLight3D.new()
	entrance_glow.position = Vector3(0, 2.25, 0.8)
	entrance_glow.light_color = Color(0.50, 0.62, 0.78)
	entrance_glow.light_energy = 2.2
	entrance_glow.omni_range = 5.5
	entrance_glow.omni_attenuation = 1.4
	add_child(entrance_glow)
	var table_glow := OmniLight3D.new()
	table_glow.position = Vector3(0.15, 1.7, -0.8)
	table_glow.light_color = Color(0.7, 0.76, 0.85)
	table_glow.light_energy = 0.8
	table_glow.omni_range = 3.0
	add_child(table_glow)
	_table(Vector3(0.32, 0, -0.95), Vector3(0.95, 0.82, 0.52))
	lighter_pickup = _interactable("lighter", Vector3(0.25, 0.99, -0.95), Vector3(0.33, 0.30, 0.35))
	var pickup_model := _visual_width("lighter", 0.18)
	pickup_model.position = Vector3(0, -0.10, 0)
	lighter_pickup.add_child(pickup_model)
	# The first reading spot stays near the pickup; later rooms require exploration.
	for location in [Vector3(-2.8, 0, -6.5), Vector3(-9, 0, -10.5), Vector3(-2.8, 0, -18), Vector3(9, 0, -20.5), Vector3(9, 0, -33)]:
		_table(location, Vector3(1.2, 0.78, 0.65))
		_make_candle(location + Vector3(0.30, 0.80, 0))
	_make_book("ledger", Vector3(-3.0, 0.91, -6.5))
	_make_book("witness_0", Vector3(-9.3, 0.91, -10.5))
	_make_book("witness_1", Vector3(8.7, 0.91, -20.5))
	_make_book("witness_2", Vector3(8.7, 0.91, -33))
	_table(Vector3(-12, 0, -20), Vector3(1.1, 0.8, 0.55))
	fuse_pickup = _interactable("fuse", Vector3(-12, 1.0, -20), Vector3(0.35, 0.25, 0.3))
	var fuse_model := Props.fuse()
	fuse_model.position.y = -0.165
	fuse_pickup.add_child(fuse_model)
	var box := _interactable("fusebox", Vector3(-0.85, 1.2, -2.7), Vector3(0.18, 0.65, 0.5))
	var box_visual := Props.fuse_panel()
	box_visual.position.x = -0.07
	box_visual.rotation.y = PI / 2
	box.add_child(box_visual)
	_sign("PANEL LAMPU\nSEKRING: GUDANG BARAT", Vector3(-0.87, 1.98, -2.7), PI / 2, 18)
	# Power latch blocks the eastern ring until the player returns to the entrance.
	power_gate = _interactable("power_gate", Vector3(1.0, 1.2, -16), Vector3(0.15, 2.4, 2.0))
	var gate := Props.iron_gate(2.0, 2.4)
	gate.rotation.y = PI / 2
	gate.position.y = -1.2
	power_gate.add_child(gate)
	north_gate = _interactable("power_gate", Vector3(0, 1.2, -23), Vector3(2, 2.4, 0.15))
	var north_visual := Props.iron_gate(2.0, 2.4)
	north_visual.position.y = -1.2
	north_gate.add_child(north_visual)
	_sign("ARSIP TIMUR • KUNCI LISTRIK", Vector3(0.9, 2.66, -16), -PI / 2, 17)
	# Three physical dials: each testimony supplies one digit and its position.
	archive_chest = _interactable("chest", Vector3(-3, 0.9, -18), Vector3(0.60, 0.18, 0.50))
	var chest := Props.trunk(Vector3(0.66, 0.34, 0.42))
	chest.position.y = -0.09
	archive_chest.add_child(chest)
	for i in 3:
		var dial := _interactable("dial", Vector3(-3.22 + i * 0.22, 1.05, -17.7), Vector3(0.19, 0.17, 0.12))
		dial.set_meta("index", i)
		var drum := Node3D.new()
		Props.tube(drum, 0.078, 0.15, Vector3(0, 0, -0.05), Props.brass(), Vector3(0, 0, PI / 2))
		for side in [-0.085, 0.085]:
			Props.tube(drum, 0.084, 0.018, Vector3(side, 0, -0.05), Props.iron(), Vector3(0, 0, PI / 2))
		dial.add_child(drum)
		var label := Label3D.new()
		label.name = "Digit"
		label.text = "0"
		label.font_size = 48
		label.pixel_size = 0.002
		label.position.z = 0.032
		label.modulate = Color(0.1, 0.06, 0.02)
		label.outline_size = 0
		dial.add_child(label)
	_sign("PETI KUNCI • URUTAN KESAKSIAN", Vector3(-3, 1.6, -18.88), 0, 17)
	for location in [Vector3(-12, 0, -8), Vector3(12, 0, -22), Vector3(0, 0, -30)]:
		var light := OmniLight3D.new()
		light.position = location + Vector3(0, 2.6, 0)
		light.light_color = Color(0.35, 0.45, 0.30)
		light.light_energy = 0.065
		light.omni_range = 2.0
		light.visible = false
		add_child(light)
		emergency_lights.append(light)
	_sign("← GUDANG BARAT", Vector3(0, 2.5, -5), 0, 24, true)
	_sign("RUANG SAKSI", Vector3(-11.12, 2.3, -10), -PI / 2)
	_sign("ARSIP TIMUR →", Vector3(0, 2.5, -15), 0, 24, true)
	_sign("RUANG PENJAGA", Vector3(12.88, 2.3, -32.8), -PI / 2)
	# Furniture occupies alcove edges, never the two meter circulation route.
	for location in [Vector3(-9, 0, -11.7), Vector3(9, 0, -21.7), Vector3(9, 0, -34.7)]:
		var cabinet := _visual_exact("cabinet", Vector3(1.05, 0.9, 0.40))
		cabinet.position = location
		add_child(cabinet)
		_collider_box(location + Vector3(0, 0.45, 0), Vector3(1.05, 0.9, 0.40))
	decor_refs = Decor.build(self)
	for spot in [Vector3(0, 0, -13), Vector3(-12, 0, -13), Vector3(12, 0, -29), Vector3(0, 0, -33)]:
		swing_doors.append(_make_swing_door(spot))

func _make_book(id: String, location: Vector3) -> void:
	var book := _interactable("book", location, Vector3(0.55, 0.22, 0.45))
	book.set_meta("note_id", id)
	var visual: Node3D
	match id:
		"witness_0": visual = Props.envelope()
		"witness_1": visual = Props.diary()
		"witness_2": visual = _visual_width("book_closed", 0.34)
		"maintenance": visual = Props.clipboard()
		_: visual = _visual_width("book_open", 0.5)
	visual.position.y = -0.11
	book.add_child(visual)

## Wooden boards; hanging ones get two chains up to the ceiling and a back face.
func _sign(text: String, location: Vector3, yaw: float = 0.0, font: int = 24, hanging := false) -> void:
	var sign := Node3D.new()
	sign.position = location
	sign.rotation.y = yaw
	var front := Props.signboard(text, font)
	sign.add_child(front)
	if hanging:
		var back := Props.signboard(text, font)
		back.rotation.y = PI
		back.position.z = -0.032
		sign.add_child(back)
		for x in [-0.22, 0.22]:
			Props.bar(sign, Vector3(x, 0.07, -0.016), Vector3(x, 3.0 - location.y, -0.016), 0.005, Props.iron())
	add_child(sign)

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
	var model := Props.table(size.x, size.y, size.z)
	model.position = position
	add_child(model)
	_collider_box(position + Vector3(0, size.y, 0), Vector3(size.x, 0.08, size.z))
	for x in [-1, 1]:
		for z in [-1, 1]:
			_collider_box(position + Vector3(x * size.x * 0.40, size.y * 0.5, z * size.z * 0.35),
				Vector3(0.065, size.y, 0.065))

func _interactable(kind: String, position: Vector3, size: Vector3) -> StaticBody3D:
	var body := _collider_box(position, size)
	body.set_meta("kind", kind)
	# Levers, books and candles can be aimed at but never snag someone walking past.
	if kind not in ["door", "power_gate", "unsafe_route"]:
		body.collision_layer = 4
	return body

func _make_candle(position: Vector3) -> void:
	var candle := _interactable("candle", position + Vector3(0, 0.23, 0), Vector3(0.42, 0.48, 0.42))
	candle.set_meta("lit", false)
	var model := _visual_width("candle", 0.32)
	model.position.y = -0.23
	model.get_child(0).visible = false
	# The flame sits on top of the holder; its own mesh must not shade the table.
	for part in model.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	candle.add_child(model)
	var light := OmniLight3D.new()
	light.name = "CandleLight"
	light.position.y = 0.27
	light.light_color = Color(1, 0.57, 0.25)
	light.light_energy = CANDLE_ENERGY
	light.omni_range = 3.8
	light.omni_attenuation = 1.5
	light.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	light.shadow_bias = 0.025
	light.shadow_normal_bias = 0.10
	light.shadow_opacity = 0.8
	light.visible = false
	candle.add_child(light)
	var fire := Flame.create(0.085, 0.034, position.x * 7.0 + position.z)
	fire.name = "Flame"
	fire.position.y = 0.205
	fire.visible = false
	candle.add_child(fire)

## A doorway across a corridor. It stands open; the player may close or open it.
func _make_swing_door(centre: Vector3) -> StaticBody3D:
	var frame := Props.wood(Color(0.5, 0.4, 0.32))
	for side in [-1.0, 1.0]:
		_box(centre + Vector3(side * 0.77, 1.5, 0), Vector3(0.46, 3.0, 0.12), wall_material)
		Props.box(self, Vector3(0.07, 2.24, 0.18), centre + Vector3(side * 0.555, 1.12, 0), frame)
	_box(centre + Vector3(0, 2.62, 0), Vector3(1.08, 0.76, 0.12), wall_material)
	Props.box(self, Vector3(1.18, 0.08, 0.18), centre + Vector3(0, 2.25, 0), frame)
	var hinge := Node3D.new()
	hinge.position = centre + Vector3(-0.52, 0, 0)
	hinge.rotation.y = DOOR_OPEN
	add_child(hinge)
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.04, 2.18, 0.07)
	collision.shape = shape
	collision.position = Vector3(0.52, 1.09, 0)
	body.add_child(collision)
	var leaf := _visual_exact("door", Vector3(1.04, 2.18, 0.07))
	leaf.position.x = 0.52
	# The model carries its handle on the -X edge, which is where the hinges are.
	leaf.rotation.y = PI
	body.add_child(leaf)
	body.set_meta("kind", "swing_door")
	body.set_meta("hinge_node", hinge)
	body.set_meta("open", true)
	body.set_meta("centre", centre)
	hinge.add_child(body)
	return body

func swing_door(door: StaticBody3D, open: bool, slam := false) -> void:
	if door.get_meta("busy", false) or door.get_meta("open") == open:
		return
	door.set_meta("busy", true)
	door.set_meta("open", open)
	var hinge: Node3D = door.get_meta("hinge_node")
	var centre: Vector3 = door.get_meta("centre")
	# Swing away from whoever pushes it.
	var angle := 0.0
	if open:
		angle = DOOR_OPEN if player.position.z > centre.z else -DOOR_OPEN
	var seconds := 0.13 if slam else (1.0 if open else 0.62)
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tween.tween_property(hinge, "rotation:y", angle, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN if slam else Tween.EASE_IN_OUT)
	tween.tween_callback(func(): door.set_meta("busy", false))
	if slam:
		tween.tween_callback(slam_impact.bind(centre + Vector3(0, 1.2, 0), "door_slam"))
	else:
		Sounds.play_at(self, centre + Vector3(0, 1.1, 0), "door_open" if open else "door_close", -6.0, randf_range(0.94, 1.05))
		haptics.play("door")

## Noise, camera jolt and rumble, all fading with distance.
func slam_impact(position: Vector3, kind: String) -> void:
	Sounds.play_at(self, position, kind, 4.0, randf_range(0.95, 1.03), 60.0)
	var closeness := clampf(1.0 - player.global_position.distance_to(position) / 14.0, 0.15, 1.0)
	player.jolt = maxf(player.jolt, closeness)
	haptics.play("slam")

func _open_gate(gate: StaticBody3D, animated: bool) -> void:
	if not is_instance_valid(gate) or gate.is_queued_for_deletion():
		return
	# The bars stay in the house, folded back against the wall.
	var along_x := gate == north_gate
	var hinge := Node3D.new()
	hinge.position = gate.position + (Vector3(-0.94, -1.2, 0) if along_x else Vector3(0, -1.2, -0.94))
	add_child(hinge)
	var bars: Node3D = gate.get_child(1)
	bars.reparent(hinge, true)
	gate.queue_free()
	var angle := 1.5 if along_x else 1.5
	if not animated:
		hinge.rotation.y = angle
		return
	Sounds.play_at(self, hinge.global_position + Vector3(0, 1.2, 0), "gate_open", 3.0, 0.95 if along_x else 1.05, 45.0)
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).tween_property(hinge, "rotation:y", angle, 1.6).set_trans(Tween.TRANS_SINE)

func _make_exit(position: Vector3) -> void:
	_box(position + Vector3(-0.83, 1.5, 0), Vector3(0.34, 3, 0.18), wall_material)
	_box(position + Vector3(0.83, 1.5, 0), Vector3(0.34, 3, 0.18), wall_material)
	_box(position + Vector3(0, 2.7, 0), Vector3(1.32, 0.6, 0.18), wall_material)
	var door := _interactable("door", position + Vector3(0, 1.15, 0), Vector3(1.32, 2.3, 0.15))
	var visual := _visual_exact("door", Vector3(1.32, 2.3, 0.15))
	visual.position.y = -1.15
	door.add_child(visual)
	_sign("ARSIP BAWAH", position + Vector3(0, 2.55, 0.12), 0.0, 28)

func begin_game() -> void:
	if chapter_finished:
		var next_scene := _next_chapter_scene()
		if next_scene.is_empty():
			get_tree().paused = false
			get_tree().reload_current_scene()
		else:
			get_tree().set_meta("chapter_handoff", {
				"target":next_scene,"state":player.lighter.state,
				"heat":player.lighter.heat_seconds,"cooldown":player.lighter.cooldown_remaining,
				"extinguished":player.lighter.has_extinguished,
				"profile":input_profile.kind,"device":input_profile.device_id})
			get_tree().paused = false
			Opening.travel(get_tree(), next_scene, "CHAPTER 2", "Kolam Ingatan")
		return
	if not started:
		menu_audio.leave_menu()
		music.start()
	started = true
	_refresh_save_menu()
	get_tree().paused = false
	player.input_enabled = not unconscious
	hud.set_playing(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.touch_enabled else Input.MOUSE_MODE_CAPTURED
	_on_profile_changed()
	_save_progress()

func _toggle_pause() -> void:
	if chapter_finished:
		return
	if hud.note_panel.visible:
		hud.note_panel.visible = false
		player.input_enabled = true
		hud._refresh_profile()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if hud.touch_enabled else Input.MOUSE_MODE_CAPTURED
		return
	if not started:
		_start_requested()
		return
	get_tree().paused = not get_tree().paused
	player.input_enabled = not get_tree().paused and not unconscious
	player.cancel_actions()
	haptics.stop()
	hud.menu_title.text = "Jeda" if get_tree().paused else "Rumah Singgah"
	hud.start_button.text = "LANJUTKAN"
	_refresh_save_menu()
	hud.set_playing(not get_tree().paused)
	if get_tree().paused: _save_progress()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if get_tree().paused or hud.touch_enabled else Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	input_profile.observe(event)
	if hud != null and hud.new_game_dialog.visible: return
	var updater=get_node_or_null("/root/GameUpdater")
	if updater!=null and updater.panel.visible: return
	if hud != null and _menu_input(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map") and started and not get_tree().paused:
		hud.toggle_minimap()
	if event.is_action_pressed("pause_game"):
		_toggle_pause()
		get_viewport().set_input_as_handled()

## Back closes the innermost layer first: settings, then a note, then the pause menu.
func _menu_input(event: InputEvent) -> bool:
	var back := event.is_action_pressed("ui_cancel")
	if hud.settings_panel.visible:
		if back or event.is_action_pressed("pause_game"):
			hud.close_settings()
			return true
	elif back and event is InputEventJoypadButton:
		if hud.note_panel.visible:
			_interact()
			return true
		if started and get_tree().paused and not chapter_finished:
			_toggle_pause()
			return true
	if hud.menu.visible or hud.settings_panel.visible:
		for action in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
			if event.is_action_pressed(action):
				hud.ensure_menu_focus()
				break
	return false

func _process(delta: float) -> void:
	if not started or get_tree().paused:
		web_mouse_was_locked = false
		return
	if web_build and _web_lost_mouse():
		_toggle_pause()
		return
	# After a chapter change the browser needs one click before the view can turn.
	if web_build and input_profile.kind == "keyboard" and not hud.note_panel.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		hud.show_message("Klik layar untuk menggerakkan pandangan.")
	if player.is_on_floor() and player.climb_elapsed < 0.0 and player.position.y > -4:
		save_anchor = player.position
	autosave_elapsed += delta
	if autosave_elapsed >= 15.0: _save_progress()
	_advance_blackout(delta)
	player.touch_move = hud.touch.move_vector if hud.touch_enabled else Vector2.ZERO
	player.touch_look += hud.touch.look_delta
	hud.touch.look_delta = Vector2.ZERO
	var ambient_target := 0.44 if scares.dark_time > 0.0 else 0.38 if first_candle_lit else (0.42 if player.lighter.state != 0 else 0.46)
	atmosphere.ambient_light_energy = move_toward(atmosphere.ambient_light_energy, ambient_target, delta * (0.3 if scares.dark_time > 0.0 else 0.018))
	chapter_time += delta
	music.haunting = ghost_elapsed >= 0.0
	music.sfx_duck_db = 4.0 if player.audio.is_ghost_playing() else 0.0
	music.danger = 0.0
	for event in haunt_events:
		if event.enabled and not event.done:
			music.danger = maxf(music.danger, clampf(1.0 - player.position.distance_to(event.at) / 7.0, 0.0, 1.0))
	_advance_ghost(delta)
	_update_candles()
	hud.update_lighter(player.lighter, player.horizontal_speed)
	current_target = _find_target()
	var lighter = player.lighter
	if unconscious:
		hud.set_prompt("interact", "")
	elif hud.note_panel.visible:
		hud.set_prompt("interact", "Tutup catatan")
	elif player.reach_elapsed >= 0.0:
		hud.set_prompt("interact", "")
	elif lighter.state == 4:
		hud.set_prompt("lighter", "Menyalakan korek")
	elif lighter.awaiting_release and lighter.holding:
		hud.set_prompt("lighter", "Lepaskan, lalu tahan lagi")
	elif current_target != null:
		var kind: String = current_target.get_meta("kind")
		if kind == "candle":
			if current_target.get_meta("lit"):
				hud.set_prompt("interact", "Padamkan lilin")
			elif lighter.is_lit():
				hud.set_prompt("interact", "Nyalakan lilin")
			else:
				hud.set_prompt("lighter", "Tahan untuk menyalakan korek" if lighter.state != 3 else "")
		else:
			hud.set_prompt("interact", _target_description(current_target))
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
		_save_progress()
	if what == NOTIFICATION_WM_CLOSE_REQUEST and saving_enabled:
		_save_and_quit()
	if what == NOTIFICATION_APPLICATION_PAUSED and started:
		_save_progress()

## Candles flicker, and the two nearest cast shadows so light stays in its room.
func _update_candles() -> void:
	var lit: Array = []
	var time := Time.get_ticks_msec() * 0.001
	for child in candles:
		if child.get_meta("lit"):
			var light: OmniLight3D = child.get_node("CandleLight")
			var seed: float = child.position.x * 7.0 + child.position.z
			light.light_energy = CANDLE_ENERGY * (1.0 + sin(time * 13.0 + seed) * 0.05 + sin(time * 29.0 + seed * 2.0) * 0.035)
			# The source wanders with the flame, so the shadows breathe with it.
			light.position = Vector3(sin(time * 7.3 + seed) * 0.007, 0.27 + sin(time * 9.1 + seed) * 0.006, cos(time * 6.1 + seed) * 0.007)
			lit.append([player.global_position.distance_to(child.global_position), light])
		else:
			child.get_node("CandleLight").shadow_enabled = false
	lit.sort_custom(func(a: Array, b: Array): return a[0] < b[0])
	for index in lit.size():
		lit[index][1].shadow_enabled = index < Quality.candle_shadows() and lit[index][0] < 12.0

func _make_ghost() -> void:
	for id in ["ghost", "zombie", "resident_body", "creeping_flesh", "flyboy", "doll_head"]:
		var path: String = "res://assets/runtime/" + id + ".scn"
		if not ResourceLoader.exists(path):
			path = "res://assets/runtime/ghost.scn"
		var model: Node3D = load(path).instantiate()
		var dimensions: Vector3 = model.get_meta("dimensions")
		model.scale = Vector3.ONE * 1.7 / dimensions.y
		if id == "resident_body":
			model.scale = Vector3.ONE * 1.8 / maxf(dimensions.x, dimensions.z)
		if id == "doll_head": model.scale=Vector3.ONE*.5/maxf(dimensions.x,maxf(dimensions.y,dimensions.z))
		model.set_meta("asset_id",id)
		model.set_meta("loaded_path",path)
		add_child(model)
		var apparition := Apparition.new()
		apparition.setup(model, id if path.ends_with(id + ".scn") else "ghost")
		apparitions.append(apparition)
		model.visible = false
		ghost_variants.append(model)
	ghost = ghost_variants[0]
	ghost_body = StaticBody3D.new()
	ghost_body.collision_layer = 0
	ghost_body.collision_mask = 0
	var trunk := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.7
	trunk.shape = capsule
	trunk.position.y = 0.85
	ghost_body.add_child(trunk)
	add_child(ghost_body)
	player.collision_mask |= GHOST_LAYER
	haunt_events = [
		{"at": Vector3(-12, 0, -11), "variant": 0, "done": false},
		{"at": Vector3(-12, 0, -20), "variant": 2, "done": false},
		{"at": Vector3(0, 0, -5), "variant": 1, "done": false, "power_return": true},
		{"at": Vector3(8, 0, -16), "variant": 1, "done": false},
		{"at": Vector3(12, 0, -28), "variant": 0, "done": false},
		{"at": Vector3(4, 0, -36), "variant": 2, "done": false},
		{"at": Vector3(-2, 0, -22), "variant": 1, "done": false, "all_notes": true},
	]
	var selected: Array[int] = director.plan()
	for i in haunt_events.size():
		haunt_events[i]["enabled"] = i in selected

func _start_haunt(variant: int = 0) -> void:
	if ghost_elapsed >= 0.0:
		return
	var spot := find_ghost_spot()
	if not spot.is_finite():
		# Nowhere it could really stand: wait until the player is somewhere better.
		haunt_delay = 1.5
		return
	ghost_caused_blackout = false
	ghost_seen = true
	ghost_elapsed = 0.0
	haunt_duration = director.duration()
	active_ghost = variant
	# Sometimes it does not fade away at the end.
	lunge_started = false
	lunge_at = haunt_duration - 1.6 if variant in [0, 1, 3, 4] and director.rng.randf() < 0.6 else -1.0
	ghost = ghost_variants[variant]
	ghost.visible = true
	ghost.position = spot + Vector3(0, FLOAT_HEIGHT if variant == 5 else 0.0, 0)
	ghost.rotation.y = player.rotation.y
	apparitions[variant].reset()
	ghost_run = 0.0
	player.lighter.set_haunted(true)
	if player.lighter.is_lit():
		player.lighter.extinguish("presence")
	haptics.play("ghost")
	player.audio.play_ghost(ghost.global_position + Vector3(0, 1.1 if variant != 2 else 0.25, 0), variant)

func _advance_ghost(delta: float) -> void:
	for event in haunt_events:
		if event.done:
			event["rearm"]=maxf(0,event.get("rearm",90.0)-delta)
			if event.rearm<=0: event.done=false
	haunt_cooldown = maxf(0, haunt_cooldown - delta)
	if haunt_enabled and not unconscious and not hud.note_panel.visible and ghost_elapsed < 0 and haunt_cooldown <= 0:
		if haunt_delay >= 0.0:
			haunt_delay -= delta
			if haunt_delay <= 0.0:
				haunt_delay = -1.0
				_start_haunt(director.variant())
		elif player.lighter.state != 0:
			for event in haunt_events:
				if not event.enabled or event.done or (event.get("power_return", false) and not chapter.has_fuse) or (event.get("all_notes", false) and chapter.witnesses.size() < 3):
					continue
				if player.position.distance_to(event.at) < 2.5:
					event.done = true
					event["rearm"] = director.rearm()
					haunt_delay = director.delay()
					break
	if ghost_elapsed < 0.0:
		return
	ghost_elapsed += delta
	if active_ghost==5 and ghost_elapsed>=1.2 and not ghost_caused_blackout:
		ghost_caused_blackout=true
		_begin_blackout(director.blackout_duration())
	var alpha := minf(ghost_elapsed / 0.3, 1.0) * clampf((haunt_duration - ghost_elapsed) / 1.2, 0.0, 1.0)
	if lunge_at > 0.0 and ghost_elapsed >= lunge_at and ghost_elapsed < haunt_duration:
		if lunge_started or _can_lunge():
			_lunge(ghost_elapsed - lunge_at, delta)
			_solidify_ghost()
			return
		lunge_at = -1.0
	apparitions[active_ghost].set_fade(alpha)
	_move_ghost(delta)
	_solidify_ghost()
	if not unconscious: player.audio.haunt_voice(delta, ghost.global_position + Vector3(0, 1.1 if active_ghost != 2 else 0.25, 0), active_ghost)
	player.audio.ghost_player.global_position = ghost.global_position + Vector3(0, 1.1 if active_ghost != 2 else 0.25, 0)
	if ghost_elapsed >= haunt_duration:
		_end_lunge()
		ghost_elapsed = -1.0
		ghost.visible = false
		_solidify_ghost()
		player.audio.finish_ghost()
		haunt_cooldown = director.cooldown()
		player.lighter.set_haunted(false)

func _can_lunge() -> bool:
	if hud.note_panel.visible or unconscious or not player.input_enabled:
		return false
	return _free_way(player.global_position, -player.global_basis.z, 2.6) > 0.95

## A held breath of darkness, then its face fills the view.
func _lunge(t: float, delta: float) -> void:
	if not lunge_started:
		lunge_started = true
		ghost.visible = false
		if scares != null: scares.cut_lights(1.0)
		player.audio.finish_ghost()
	if t < 0.32:
		return
	if t > 1.45:
		ghost.visible = false
		_end_lunge()
		return
	if not ghost.visible:
		ghost.visible = true
		# It starts a few steps away in the world, not glued to the view.
		var ahead: Vector3 = -player.global_basis.z
		ghost.position = player.global_position + ahead * maxf(_free_way(player.global_position, ahead, 2.6), 0.8)
		_ground_ghost()
		Sounds.play(self, "sting", 2.0, randf_range(0.94, 1.04))
		player.audio.play_lunge(ghost.global_position + Vector3(0, 1.4, 0), active_ghost)
		player.jolt = 1.0
		haptics.play("lunge")
		if scare_light == null:
			scare_light = OmniLight3D.new()
			scare_light.light_color = Color(0.75, 0.85, 1.0)
			scare_light.omni_range = 3.4
			player.camera.add_child(scare_light)
			scare_light.position = Vector3(0.1, 0.25, -0.15)
	var toward: Vector3 = (player.global_position - ghost.position) * Vector3(1, 0, 1)
	var gap := toward.length()
	# A real sprint: it closes in fast, keeps up if the player backs away, and is
	# left behind when they turn and run.
	var moved: float = apparitions[active_ghost].advance(delta, gap + 0.6, 1.0, 2.1)
	if gap > 0.74:
		_step_ghost(toward.normalized(), minf(moved, gap - 0.74))
	ghost.rotation.y = lerp_angle(ghost.rotation.y, atan2(toward.x, toward.z), minf(delta * 14.0, 1.0))
	scare_light.light_energy = 0.9 + sin(t * 83.0) * 0.25
	apparitions[active_ghost].set_fade(1.0)
	player.camera.fov = lerpf(72.0, 63.0, clampf(1.6 - gap, 0.0, 1.0))

func _end_lunge() -> void:
	if scare_light != null: scare_light.light_energy = 0.0
	player.camera.fov = 72.0

## It comes toward the player, stopping at arm's length and never through a wall.
func _move_ghost(delta: float) -> void:
	var toward: Vector3 = (player.global_position - ghost.position) * Vector3(1, 0, 1)
	var distance := toward.length()
	# Walk while the player is close; break into a run when they try to get away.
	var fleeing: bool = distance > 2.6 and ghost_elapsed > 1.0
	ghost_run = move_toward(ghost_run, 1.0 if fleeing else 0.0, delta * 1.4)
	var moved: float = apparitions[active_ghost].advance(delta, distance, ghost_run)
	if distance < 0.05:
		return
	ghost.rotation.y = lerp_angle(ghost.rotation.y, atan2(toward.x, toward.z), minf(delta * (3.0 + ghost_run * 5.0), 1.0))
	if moved <= 0.0 or distance <= 1.15:
		return
	_step_ghost(toward.normalized(), moved)

## A body needs room to stand: `foot` is on the floor, the capsule starts at 0.3 m.
func _body_query(foot: Vector3, radius: float, top := 1.75) -> PhysicsShapeQueryParameters3D:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = top - 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	query.transform = Transform3D(Basis.IDENTITY, foot + Vector3(0, (top + 0.3) * 0.5, 0))
	return query

## How far a body can walk from `foot` before something is in the way.
func _free_way(foot: Vector3, direction: Vector3, reach: float) -> float:
	var query := _body_query(foot, 0.25)
	query.motion = direction * reach
	return get_world_3d().direct_space_state.cast_motion(query)[0] * reach

## Height of the floor under a point, or NAN over a drop.
func _floor_height(point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3(0, 0.9, 0), point - Vector3(0, 0.9, 0), 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else NAN

## A place with solid floor, headroom, elbow room and an open way to the player.
## Prefers what the player is looking at; Vector3.INF when there is none.
func find_ghost_spot(distances: Array = [4.0, 3.3, 2.6, 2.0], angles: Array = [0.0, 0.3, -0.3, 0.6, -0.6, 2.6, -2.6, PI, 1.6, -1.6]) -> Vector3:
	var forward: Vector3 = Vector3(-player.global_basis.z.x, 0, -player.global_basis.z.z).normalized()
	for angle in angles:
		var direction: Vector3 = forward.rotated(Vector3.UP, angle)
		for distance in distances:
			var foot: Vector3 = player.global_position + direction * distance
			var height := _floor_height(foot)
			if is_nan(height) or absf(height - player.global_position.y) > 0.6:
				continue
			foot.y = height
			if not get_world_3d().direct_space_state.intersect_shape(_body_query(foot, 0.45, 2.1), 1).is_empty():
				continue
			var way: Vector3 = player.global_position - foot
			if _free_way(foot, way.normalized(), way.length()) < way.length() - 0.05:
				continue
			return foot
	return Vector3.INF

## One step on real floor, going around small obstacles, never under or through them.
func _step_ghost(heading: Vector3, length: float) -> void:
	var lift := Vector3(0, FLOAT_HEIGHT if active_ghost == 5 else 0.0, 0)
	var foot: Vector3 = ghost.position - lift
	for turn in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var direction: Vector3 = heading.rotated(Vector3.UP, turn)
		if _free_way(foot, direction, length + 0.1) < length:
			continue
		var next := foot + direction * length
		var height := _floor_height(next)
		if is_nan(height) or absf(height - foot.y) > 0.35:
			continue
		next.y = height
		ghost.position = next + lift
		return

func _solidify_ghost() -> void:
	ghost_body.collision_layer = GHOST_LAYER if ghost.visible and active_ghost != 5 else 0
	ghost_body.global_position = Vector3(ghost.position.x, player.global_position.y if active_ghost == 5 else ghost.position.y, ghost.position.z)

func _ground_ghost() -> void:
	var height := _floor_height(ghost.position)
	if not is_nan(height): ghost.position.y = height

func _find_target() -> StaticBody3D:
	var from: Vector3 = player.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from - player.camera.global_basis.z * 2.4)
	query.exclude = [player.get_rid(), ghost_body.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider is StaticBody3D and hit.collider.has_meta("kind"):
		return hit.collider
	return null

func _interact() -> void:
	if unconscious: return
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
			var note_id: String = target.get_meta("note_id", "ledger")
			var note: Array = chapter.read_note(note_id)
			hud.show_note(note[0], note[1])
			hud.note_panel.visible = true
			player.cancel_actions()
			player.input_enabled = false
			hud.touch.visible = false
			# Reading doesn't freeze a burning lighter's heat or cooldown.
			player.velocity = Vector3.ZERO
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		"fuse":
			chapter.has_fuse = true
			Sounds.play_at(self, target.global_position, "pickup", 0.0)
			target.queue_free()
			hud.show_message("Sekring ditemukan. Kembali ke panel di dekat pintu masuk.")
		"fusebox":
			if not chapter.has_fuse:
				hud.show_message("Sekring putus. Cari penggantinya di ujung gudang barat, lewat ruang saksi.")
			elif not chapter.power_on:
				chapter.power_on = true
				Sounds.play_at(self, target.global_position, "power_up", 4.0)
				_open_gate(power_gate, true)
				_open_gate(north_gate, true)
				for light in emergency_lights:
					light.visible = true
				hud.show_message("Panel menyala. Pintu arsip timur terbuka. Cari tiga kesaksian untuk peti kunci.")
			else:
				hud.show_message("Lampu darurat aktif. Tiga kesaksian menyimpan urutan angka peti.")
		"power_gate":
			Sounds.play_at(self, target.global_position, "door_locked", 2.0)
			hud.show_message("Pintu terkunci listrik. Pasang sekring di panel dekat pintu masuk.")
		"swing_door":
			swing_door(target, not target.get_meta("open"))
		"dial":
			var index: int = target.get_meta("index")
			chapter.turn_dial(index)
			target.get_node("Digit").text = str(chapter.digits[index])
			Sounds.play_at(self, target.global_position, "dial", 2.0, randf_range(0.95, 1.06))
		"chest":
			var had_key: bool = chapter.has_key
			var result: String = chapter.open_chest()
			Sounds.play_at(self, target.global_position, "chest_open" if chapter.has_key and not had_key else "door_locked", 0.0, 1.0 if chapter.has_key else 1.4)
			has_key = chapter.has_key
			hud.show_message(result)
		"door":
			if not chapter.has_key:
				Sounds.play_at(self, target.global_position, "door_locked", 2.0)
				hud.show_message("Pintu arsip terkunci. Kuncinya ada di peti ruang pengelola di jalur barat.")
			else:
				Sounds.play(menu_audio, "door_open", 2.0)
				_finish_chapter()

	_save_progress()

func _target_description(target: StaticBody3D) -> String:
	if target.get_meta("kind") == "swing_door":
		return "Tutup pintu" if target.get_meta("open") else "Buka pintu"
	var descriptions := {"lighter":"Ambil korek","book":"Baca catatan","key":"Ambil kunci","door":"Buka pintu arsip","fuse":"Ambil sekring","fusebox":"Periksa panel listrik","power_gate":"Periksa pintu listrik","dial":"Putar angka peti","chest":"Buka peti kunci"}
	return descriptions.get(str(target.get_meta("kind")),"Periksa")

func _next_chapter_scene() -> String:
	return "res://scenes/chapter2.tscn"

func _apply_chapter_handoff() -> void:
	var packet: Dictionary = get_tree().get_meta("chapter_handoff", {})
	if packet.get("target", "") != scene_file_path:
		return
	get_tree().remove_meta("chapter_handoff")
	player.lighter.acquire()
	var saved_state: int = packet.get("state",1)
	player.lighter.state = saved_state if saved_state in [1,2,3] else 1
	player.lighter.heat_seconds = clampf(packet.get("heat",0),0,40)
	player.lighter.cooldown_remaining = clampf(packet.get("cooldown",0),0,5)
	player.lighter.has_extinguished = packet.get("extinguished",false)
	player.block_hold_until_release = Input.is_action_pressed("lighter")
	var kind: String = packet.get("profile","keyboard")
	var device: int = packet.get("device",-1)
	if device >= 0 and device not in Input.get_connected_joypads():
		kind = "keyboard"
		device = -1
	input_profile._set_profile(kind,device)
	player._update_flame(0)
	begin_game()

## What the map points at: the next thing to do, or Vector3.INF when there is nothing.
func objective_position() -> Vector3:
	if player.lighter.state == 0:
		return lighter_pickup.global_position if is_instance_valid(lighter_pickup) else Vector3.INF
	if not chapter.power_on:
		return Vector3(-0.85, 0, -2.7) if chapter.has_fuse else fuse_pickup.global_position
	if chapter.has_key:
		return Vector3(0, 0, -37)
	if chapter.witnesses.size() < 3:
		return _nearest_unread("book", chapter.witnesses, "witness_")
	return archive_chest.global_position

func _nearest_unread(kind: String, read: Dictionary, prefix: String) -> Vector3:
	var best := Vector3.INF
	for child in get_children():
		if child is StaticBody3D and child.get_meta("kind", "") == kind:
			var id: String = child.get_meta("note_id", "")
			if id.begins_with(prefix) and not read.has(id) and player.global_position.distance_to(child.global_position) < player.global_position.distance_to(best):
				best = child.global_position
	return best

func _finish_chapter() -> void:
	_show_chapter_ending("Chapter 1 selesai", "Pintu arsip bawah terbuka.\nDaftar asli masih menunggu di area kolam penampung.\n\nWaktu bermain %d:%02d" % [int(chapter_time)/60,int(chapter_time)%60], "LANJUT KE CHAPTER 2")

func _show_chapter_ending(title: String, body: String, button: String) -> void:
	chapter_finished = true
	player.cancel_actions()
	player.input_enabled = false
	haptics.stop()
	hud.note_panel.visible = false
	hud.menu_title.text = title
	hud.menu_context_text = body
	hud.start_button.text = button
	hud.set_playing(false)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_save_menu()
	_save_progress()

func pick_up_lighter() -> void:
	Sounds.play_at(self, player.global_position + Vector3(0, 1.2, 0), "pickup", 0.0)
	player.lighter.acquire()
	if is_instance_valid(lighter_pickup):
		lighter_pickup.queue_free()
	_save_progress()
	hud.show_message("Korek ditemukan. Periksa panel dekat pintu masuk dan catatan di ruang sebelah kiri.")

## Every flame dies at once. Returns how many candles were burning.
func snuff_everything() -> int:
	var count := 0
	for child in get_children():
		if child is StaticBody3D and child.get_meta("kind", "") == "candle" and child.get_meta("lit"):
			count += 1
			child.set_meta("lit", false)
			child.get_node("CandleLight").visible = false
			child.get_node("Flame").visible = false
	lit_candles -= count
	if player.lighter.is_lit():
		player.lighter.extinguish("presence")
	_save_progress()
	return count

func _set_candle(candle: StaticBody3D, lit: bool) -> void:
	if candle.get_meta("lit") == lit: return
	Sounds.play_at(self, candle.global_position + Vector3(0, 0.25, 0), "flame_on" if lit else "flame_out", -9.0, 0.95)
	if lit:
		first_candle_lit = true
	candle.set_meta("lit", lit)
	candle.get_node("CandleLight").visible = lit
	candle.get_node("Flame").visible = lit
	lit_candles += 1 if lit else -1
	hud.show_message("Lilin menyala." if lit else "Lilin dipadamkan.")

	_save_progress()

func _chapter_number() -> int:
	return 1

func _default_spawn() -> Vector3:
	return Vector3(0,.05,.65)

func _refresh_save_menu() -> void:
	hud.configure_save_menu(not saved_progress.is_empty(), 2 if saved_progress.get("scene","").ends_with("chapter2.tscn") else 1, started, chapter_finished)

func _start_requested() -> void:
	if not started and not saved_progress.is_empty():
		hud.new_game_dialog.popup_centered()
		hud.new_game_dialog.get_cancel_button().grab_focus()
		return
	begin_game()

func _continue_game() -> void:
	if started or saved_progress.is_empty(): return
	menu_audio.leave_menu()
	# Reload even when the chapter matches so the world always starts clean.
	get_tree().set_meta("saved_game_restore",saved_progress)
	get_tree().paused = false
	var second: bool = "chapter2" in saved_progress.scene
	Opening.travel(get_tree(), saved_progress.scene, "CHAPTER 2" if second else "CHAPTER 1", "Kolam Ingatan" if second else "Catatan yang Hilang")

func _save_and_quit() -> void:
	if started and not _save_progress(): return
	get_tree().quit()

func _world_save_data() -> Dictionary:
	var candles: Array = []
	for child in get_children():
		if child is StaticBody3D and child.get_meta("kind","") == "candle":
			candles.append(bool(child.get_meta("lit")))
	var encounters: Array = []
	for event in haunt_events:
		encounters.append({"enabled":event.enabled,"done":event.done,"rearm":event.get("rearm",0.0)})
	if hud != null and hud.minimap.game != null: explored = hud.minimap.memory()
	return {"map":explored,"candles":candles,"first_candle":first_candle_lit,"encounters":encounters,"ghost_seen":ghost_seen,"cooldown":maxf(haunt_cooldown,22.0 if ghost_elapsed>=0 or haunt_delay>=0 else 0)}

func _snapshot() -> Dictionary:
	var lighter = player.lighter
	var position := save_anchor
	return {"version":SaveGame.VERSION,"scene":scene_file_path,"elapsed":chapter_time,"finished":chapter_finished,
		"chapter":chapter.save_data(),"world":_world_save_data(),
		"player":{"position":[position.x,position.y,position.z],"yaw":player.rotation.y,"pitch":blackout_pitch if unconscious else player.camera.rotation.x,
			"lighter":{"state":1 if lighter.state==4 else int(lighter.state),"heat":lighter.heat_seconds,"cooldown":lighter.cooldown_remaining,"extinguished":lighter.has_extinguished}}}

func _save_progress() -> bool:
	if not saving_enabled or not started or restoring: return true
	autosave_elapsed = 0
	if not save_store.write_game(_snapshot()):
		hud.show_message("Progres belum tersimpan. "+save_store.last_error)
		return false
	return true

func _restore_world(data: Dictionary) -> void:
	explored = data.map if data.get("map") is String else ""
	if hud != null and hud.minimap.game != null: hud.minimap.setup(self, _chapter_number(), explored)
	lit_candles = 0
	var index := 0
	for child in get_children():
		if child is StaticBody3D:
			var kind: String = child.get_meta("kind","")
			if kind == "candle":
				var lit: bool = data.candles[index] if index<data.candles.size() else false
				child.set_meta("lit",lit)
				child.get_node("CandleLight").visible = lit
				child.get_node("Flame").visible = lit
				if lit: lit_candles += 1
				index += 1
			elif kind == "dial": child.get_node("Digit").text = str(chapter.digits[child.get_meta("index")])
	if player.lighter.state != 0 and is_instance_valid(lighter_pickup): lighter_pickup.queue_free()
	if chapter.has_fuse and is_instance_valid(fuse_pickup): fuse_pickup.queue_free()
	if chapter.power_on:
		_open_gate(power_gate, false)
		_open_gate(north_gate, false)
		for light in emergency_lights: light.visible = true
	first_candle_lit = data.first_candle
	ghost_seen = data.ghost_seen
	haunt_cooldown = data.cooldown
	for i in mini(haunt_events.size(),data.encounters.size()):
		haunt_events[i].enabled = data.encounters[i].enabled
		haunt_events[i].done = data.encounters[i].done
		haunt_events[i]["rearm"] = data.encounters[i].get("rearm",90.0)

func _restore_snapshot(data: Dictionary) -> void:
	restoring = true
	restored_from_save = true
	chapter.restore_data(data.chapter)
	has_key = chapter.has_key
	chapter_time = data.elapsed
	var p: Dictionary = data.player
	player.position = Vector3(p.position[0],p.position[1],p.position[2])
	save_anchor = player.position
	player.rotation.y = p.yaw
	player.camera.rotation.x = clampf(p.pitch,-1.35,1.35)
	player.lighter.state = int(p.lighter.state)
	player.lighter.heat_seconds = p.lighter.heat
	player.lighter.cooldown_remaining = p.lighter.cooldown
	player.lighter.has_extinguished = p.lighter.extinguished
	player.block_hold_until_release = Input.is_action_pressed("lighter")
	player.velocity = Vector3.ZERO
	_restore_world(data.world)
	player._update_flame(0)
	begin_game()
	if data.finished: _finish_chapter()
	restoring = false

func _begin_blackout(duration: float) -> void:
	if unconscious or hud.note_panel.visible: return
	unconscious=true
	blackout_elapsed=0
	blackout_duration=clampf(duration,5,10)
	blackout_pitch=player.camera.rotation.x
	player.cancel_actions()
	player.input_enabled=false
	player.velocity=Vector3.ZERO
	player.touch_move=Vector2.ZERO
	player.touch_look=Vector2.ZERO
	player.lighter.extinguish("presence")
	hud.touch.reset()
	hud.set_prompt("interact", "")
	haptics.play("ghost")
	# The ghost falls silent; what is left is inside the player's own head.
	player.audio.finish_ghost()
	Sounds.play(self, "faint", 3.0)
	_save_progress()

func _advance_blackout(delta: float) -> void:
	if not unconscious: return
	blackout_elapsed+=delta
	var fall:=clampf(blackout_elapsed/.65,0,1)
	var wake:=clampf((blackout_elapsed-(blackout_duration-.8))/.8,0,1)
	hud.set_blackout(minf(fall,1-wake))
	player.camera.position.y=lerpf(1.61,.58,fall*(1-wake))
	player.camera.rotation.x=lerpf(blackout_pitch,-.85,fall*(1-wake))
	if blackout_elapsed>=blackout_duration:
		unconscious=false
		hud.set_blackout(0)
		player.camera.position.y=1.61
		player.camera.rotation.x=blackout_pitch
		player.cancel_actions()
		player.input_enabled=true
		haunt_cooldown=maxf(haunt_cooldown,12)

func _prepare_update_install() -> bool:
	if started and not _save_progress(): return false
	if started and not get_tree().paused and not chapter_finished:
		if hud.note_panel.visible: _toggle_pause()
		_toggle_pause()
	player.cancel_actions()
	haptics.stop()
	return true

func _on_update_status(_text: String) -> void:
	var updater=get_node_or_null("/root/GameUpdater")
	if updater!=null:
		hud.update_button.text="UPDATE TERSEDIA" if updater.phase in ["available","ready"] else "PEMBARUAN"
