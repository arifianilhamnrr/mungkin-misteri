extends CanvasLayer
## The way into the game: the house lights its windows, opens its door and bites, then the
## name burns in while everything loads behind it. Between chapters only the name shows.
## Stays above the new scene until that is really ready, so nobody sees it being built.

const Sounds = preload("res://scripts/sounds.gd")
const Settings = preload("res://scripts/settings.gd")
const UISkin = preload("res://scripts/ui_skin.gd")
const ART := "res://assets/ui/boot/"
const PAGE := Vector2(1280, 720)
## The house square on that page, and the middle of its mouth.
const HOUSE := Rect2(340, 83.7, 600, 600)
const MOUTH := Vector2(640, 577)
const RUNTIME := "res://assets/runtime/"
const MODELS := ["wall", "floor", "door", "cabinet", "candle", "book_open", "book_closed", "lighter",
	"ghost", "zombie", "resident_body", "creeping_flesh", "flyboy", "doll_head", "military_right", "military_left"]
const HINTS := ["Pakai headphone. Matikan lampu.", "Api menuntunmu. Api juga memanggil mereka.",
	"Jangan percaya pintu yang terbuka sendiri.", "Kalau semua lilin padam, jangan diam.",
	"Baca setiap catatan. Ada nama yang dihapus.", "Yang mengetuk dua kali selalu menunggu jawaban."]

var target := ""
var title := "RUMAH SINGGAH"
var subtitle := "Catatan yang Hilang"
var with_house := false
var page: Control
var world: Node2D
var parts: Dictionary = {}
var letters: Array[Label] = []
var name_box: Control
var ember: ColorRect
var ember_glow: ColorRect
var act: Tween
var waiting: Array[String] = []
## Keeps loaded models alive until the scene that needs them exists.
var held: Array = []
var shown := 0.0
var named_for := -1.0
var needed := 1.6
var leaving := false
var zoom := 1.0
var focus := PAGE * 0.5

## Shows the overlay and moves on to `path` when it is loaded.
static func travel(tree: SceneTree, path: String, name := "", under := "") -> void:
	if DisplayServer.get_name() == "headless":
		tree.change_scene_to_file(path)
		return
	var overlay = load("res://scripts/opening.gd").new()
	overlay.target = path
	overlay.title = name if not name.is_empty() else "RUMAH SINGGAH"
	overlay.subtitle = under
	overlay.needed = 0.9
	tree.root.add_child(overlay)

func _ready() -> void:
	name = "Opening"
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	page = Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(page)
	var black := ColorRect.new()
	black.color = Color(0.012, 0.006, 0.008)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(black)
	if with_house:
		_build_house()
	_build_name()
	_request(target)
	if with_house:
		for id in MODELS:
			_request(RUNTIME + id + ".scn")
		_play()
	else:
		page.modulate.a = 0.0
		create_tween().tween_property(page, "modulate:a", 1.0, 0.25)
		_show_name()

func _request(path: String) -> void:
	if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
		waiting.append(path)

# --- pictures ---------------------------------------------------------------

func _build_house() -> void:
	world = Node2D.new()
	page.add_child(world)
	var sky := _picture("intro_sky.jpg", Rect2(Vector2.ZERO, PAGE))
	sky.modulate = Color(0, 0, 0)
	var house := _picture("intro_house.png", HOUSE)
	house.modulate = Color(0, 0, 0)
	_picture("intro_mouth.png", _on_house(0.3125, 0.65625, 0.375, 0.34375)).modulate = Color(0.12, 0.08, 0.08)
	_picture("intro_door_left.png", _on_house(0.3125, 0.65625, 0.1875, 0.34375)).modulate = Color(0, 0, 0)
	var right := _picture("intro_door_right.png", _on_house(0.5, 0.65625, 0.1875, 0.34375))
	# Hinged on its outer edge.
	right.offset.x = -right.texture.get_width()
	right.position.x += 0.1875 * HOUSE.size.x
	right.modulate = Color(0, 0, 0)
	for side in ["left", "right"]:
		var light := _picture("intro_window_%s.png" % side, _on_house(0.125 if side == "left" else 0.5, 0.375, 0.375, 0.375))
		var glow := CanvasItemMaterial.new()
		glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		light.material = glow
		light.modulate = Color(0, 0, 0)
	_picture("intro_figure.png", _on_house(0.25, 0.5, 0.1875, 0.1875)).modulate.a = 0.0

func _on_house(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(HOUSE.position + Vector2(x, y) * HOUSE.size, Vector2(w, h) * HOUSE.size)

func _picture(file: String, place: Rect2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = load(ART + file)
	sprite.centered = false
	sprite.position = place.position
	sprite.scale = place.size / sprite.texture.get_size()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	world.add_child(sprite)
	parts[file.get_basename().trim_prefix("intro_")] = sprite
	return sprite

func _build_name() -> void:
	name_box = Control.new()
	name_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(name_box)
	var font := UISkin.heading_font()
	var size := 78 if title.length() < 16 else 50
	var gap := 8.0 if title.length() < 16 else 3.0
	var width := -gap
	for letter in title: width += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap
	var x := -width * 0.5
	for letter in title:
		var label := _text(letter, size, font)
		label.position = Vector2(x, -78)
		label.modulate = Color(1.0, 0.16, 0.06, 0.0)
		x += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + gap
		letters.append(label)
	for thickness in [9.0, 2.0]:
		var line := ColorRect.new()
		line.color = Color(0.9, 0.16, 0.05, 0.16) if thickness > 5.0 else Color(0.95, 0.30, 0.10)
		line.size = Vector2(0, thickness)
		line.position = Vector2(-170, 40 - thickness * 0.5)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_box.add_child(line)
		if thickness > 5.0: ember_glow = line
		else: ember = line
	var under := _text(subtitle, 25, UISkin.reading_font())
	under.name = "Under"
	under.size.x = 900
	under.position = Vector2(-450, 56)
	under.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	under.modulate = Color(0.72, 0.65, 0.55, 0.0)
	var hint := _text(HINTS[randi() % HINTS.size()], 18, UISkin.reading_font())
	hint.name = "Hint"
	hint.size.x = 900
	hint.position = Vector2(-450, 250)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(0.55, 0.49, 0.43, 0.0)

func _text(content: String, size: int, font: Font) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_box.add_child(label)
	return label

# --- the opening ------------------------------------------------------------

func _play() -> void:
	var calm: bool = not Settings.values.flicker
	act = create_tween()
	# Night comes up around the house while the view creeps closer.
	act.tween_method(_look, 0.0, 1.0, 3.9).set_trans(Tween.TRANS_SINE)
	act.parallel().tween_property(parts.sky, "modulate", Color(0.86, 0.80, 0.80), 1.3)
	for piece in ["house", "door_left", "door_right"]:
		act.parallel().tween_property(parts[piece], "modulate", Color.WHITE, 1.5)
	_at(0.45, func(): _sound("creak", -8.0, 0.75))
	# One eye. Somebody is standing in it.
	_at(1.25, func():
		parts.figure.modulate.a = 1.0
		_flick("window_left", calm)
		_sound("lamp_buzz", -4.0))
	_at(2.0, func():
		_flick("window_right", calm)
		_sound("lamp_buzz", -7.0, 1.2))
	# A blink, and the window is empty.
	_at(2.65, func():
		for side in ["window_left", "window_right"]: _glow(side, 0.0, 0.3 if calm else 0.04))
	_at(2.85, func():
		parts.figure.modulate.a = 0.0
		_sound("whisper", -3.0))
	_at(2.98, func():
		for side in ["window_left", "window_right"]: _glow(side, 1.15, 0.3 if calm else 0.05))
	# The door was never a door.
	_at(3.15, func():
		_sound("door_open", -1.0, 0.8)
		_sound("heartbeat", 0.0)
		var open := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		for leaf in ["door_left", "door_right"]:
			open.tween_property(parts[leaf], "scale:x", parts[leaf].scale.x * 0.10, 0.72)
			open.tween_property(parts[leaf], "modulate", Color(0.35, 0.3, 0.3), 0.72)
		open.tween_property(parts.mouth, "modulate", Color(1.1, 1.0, 0.95), 0.8))
	act.tween_callback(func():
		_sound("cry_ghost", -3.0, 0.92)
		_sound("sting", -8.0))
	act.tween_method(_lunge, 0.0, 1.0, 0.36).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	act.tween_callback(_show_name)

func _at(seconds: float, what: Callable) -> void:
	act.parallel().tween_callback(what).set_delay(seconds)

func _look(t: float) -> void:
	zoom = lerpf(1.0, 1.16, t)
	focus = (PAGE * 0.5).lerp(Vector2(640, 420), t)

func _lunge(t: float) -> void:
	zoom = lerpf(1.16, 7.5, t)
	focus = Vector2(640, 420).lerp(MOUTH, minf(t * 3.0, 1.0))
	world.modulate = Color.WHITE.lerp(Color(0.25, 0.02, 0.01), smoothstep(0.55, 1.0, t))

func _flick(side: String, calm: bool) -> void:
	if calm:
		_glow(side, 1.0, 0.5)
		return
	var lamp := create_tween()
	for step in [[0.9, 0.03], [0.1, 0.09], [0.7, 0.04], [0.35, 0.12], [1.0, 0.06]]:
		lamp.tween_property(parts[side], "modulate", Color(step[0], step[0], step[0]), step[1])

func _glow(side: String, power: float, seconds: float) -> void:
	create_tween().tween_property(parts[side], "modulate", Color(power, power, power), seconds)

func _sound(kind: String, volume: float, pitch := 1.0) -> void:
	Sounds.play(self, kind, volume, pitch)

func _show_name() -> void:
	if named_for >= 0.0:
		return
	named_for = 0.0
	if world != null:
		world.queue_free()
		world = null
		parts.clear()
	# Letters catch like paper: red first, then ash.
	for index in letters.size():
		var burn := create_tween()
		burn.tween_interval(0.05 + randf() * 0.42)
		burn.tween_property(letters[index], "modulate:a", 1.0, 0.05)
		burn.tween_property(letters[index], "modulate:a", 0.35, 0.06)
		burn.tween_property(letters[index], "modulate:a", 1.0, 0.08)
		burn.tween_property(letters[index], "modulate", Color(0.88, 0.82, 0.70), 1.1)
	var rest := create_tween().set_parallel()
	rest.tween_property(name_box.get_node("Under"), "modulate:a", 1.0, 0.8).set_delay(0.45)
	rest.tween_property(name_box.get_node("Hint"), "modulate:a", 1.0, 0.8).set_delay(0.8)
	if with_house:
		_sound("flame_on", -6.0, 0.8)

# --- loading ----------------------------------------------------------------

func _process(delta: float) -> void:
	if world != null:
		var room := page.size
		var cover := maxf(room.x / PAGE.x, room.y / PAGE.y) * zoom
		world.scale = Vector2(cover, cover)
		world.position = room * 0.5 - focus * cover
	if leaving:
		return
	var progress := 0.0
	var count := 0
	for path in waiting.duplicate():
		var part: Array = []
		match ResourceLoader.load_threaded_get_status(path, part):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				progress += part[0]
				count += 1
			ResourceLoader.THREAD_LOAD_LOADED:
				held.append(ResourceLoader.load_threaded_get(path))
				waiting.erase(path)
			_:
				waiting.erase(path)
	var total := held.size() + count
	var done := (held.size() + progress) / total if total > 0 else 1.0
	if named_for < 0.0:
		return
	named_for += delta
	# The line keeps a little for building the level, which happens in one go at the end.
	shown = move_toward(shown, minf(done, named_for / needed) * 0.92, delta * 1.6)
	_line(shown)
	if waiting.is_empty() and named_for >= needed and shown > 0.9:
		_enter()

func _line(part: float) -> void:
	ember.size.x = 340.0 * part
	ember_glow.size.x = ember.size.x
	ember.modulate.a = 0.85 + sin(Time.get_ticks_msec() * 0.011) * 0.15

func _enter() -> void:
	leaving = true
	get_tree().change_scene_to_file(target)
	# The swap happens at the end of a frame; wait until the new scene has drawn as well.
	for i in 4: await get_tree().process_frame
	_line(1.0)
	var out := create_tween()
	out.tween_interval(0.12)
	out.tween_property(page, "modulate:a", 0.0, 0.55)
	out.tween_callback(queue_free)

## Any key, tap or button goes straight to the name; loading decides the rest.
func _input(event: InputEvent) -> void:
	var pressed: bool = event is InputEventKey and event.pressed and not event.echo or event is InputEventScreenTouch and event.pressed \
		or event is InputEventMouseButton and event.pressed or event is InputEventJoypadButton and event.pressed
	if pressed and named_for < 0.0:
		skip()
	if not leaving or page.modulate.a > 0.5:
		get_viewport().set_input_as_handled()

func skip() -> void:
	if act != null and act.is_valid():
		act.kill()
	for child in get_children():
		if child is AudioStreamPlayer:
			create_tween().tween_property(child, "volume_db", -60.0, 0.25)
	needed = 0.8
	_show_name()
