## A round map in the corner, drawn by the character while walking: empty at first, with
## lines only where they have been. Burning candles and the next task are marked too, but
## only in places already found, so it never gives the way away. Tap to enlarge.
extends Control

const PLANS := "res://assets/ui/map/"
const SMALL := 176.0
const LARGE := 420.0
const SCALE := 8.0
const CELL := 0.5
## How far along the floor (never through walls) the surroundings are remembered.
const SIGHT := 4.0
const SHADER := """
shader_type canvas_item;
uniform sampler2D plan : filter_linear, repeat_disable;
uniform sampler2D seen : filter_linear, repeat_disable;
uniform vec2 centre;
uniform vec2 room;
uniform float reach = 9.0;
uniform float heading = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float edge = length(p);
	vec2 q = mat2(vec2(cos(heading), -sin(heading)), vec2(sin(heading), cos(heading))) * p;
	vec2 at = (centre + q * reach) / room;
	vec3 colour = vec3(0.035, 0.026, 0.026);
	if (all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0)))) {
		vec3 here = texture(plan, at).rgb;
		float known = smoothstep(0.15, 0.75, texture(seen, at).r);
		vec3 ground = mix(vec3(0.30, 0.255, 0.215), vec3(0.13, 0.165, 0.20), smoothstep(0.55, 0.85, here.b));
		colour = mix(colour, ground, here.r * known);
		colour = mix(colour, vec3(0.80, 0.74, 0.62), here.g * known);
	}
	colour *= 1.0 - 0.45 * smoothstep(0.55, 1.0, edge);
	COLOR = vec4(colour, 0.90 * (1.0 - smoothstep(0.965, 0.985, edge)));
}
"""

var game
var disc: ColorRect
var ring: Control
var marks: Control
var material_: ShaderMaterial
var origin := Vector2.ZERO
var room := Vector2.ONE
var columns := 0
var rows := 0
var open := PackedByteArray()
var seen := PackedByteArray()
var seen_picture: Image
var seen_texture: ImageTexture
var last_cell := Vector2i(-99, -99)
var enlarged := false
var reach := 9.0
var elapsed := 0.0

func _ready() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc = ColorRect.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material_ = ShaderMaterial.new()
	material_.shader = Shader.new()
	material_.shader.code = SHADER
	disc.material = material_
	add_child(disc)
	ring = Control.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(_draw_ring)
	add_child(ring)
	marks = Control.new()
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	add_child(marks)
	_resize(SMALL)
	visible = false

func setup(owner_game, chapter: int, remembered := "") -> void:
	game = owner_game
	var name_ := "chapter%d" % chapter
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLANS + "plans.json"))
	var plan: Texture2D = load(PLANS + name_ + ".png")
	origin = Vector2(places[name_].origin[0], places[name_].origin[1])
	room = Vector2(places[name_].size[0], places[name_].size[1])
	columns = ceili(room.x / CELL)
	rows = ceili(room.y / CELL)
	open.resize(columns * rows)
	seen.resize(columns * rows)
	seen.fill(0)
	var picture := plan.get_image()
	if picture.is_compressed(): picture.decompress()
	for y in rows:
		for x in columns:
			var pixel := Vector2i(mini(int((x + 0.5) * CELL * SCALE), picture.get_width() - 1), mini(int((y + 0.5) * CELL * SCALE), picture.get_height() - 1))
			open[y * columns + x] = int(picture.get_pixelv(pixel).r > 0.5)
	_remember(remembered)
	seen_picture = Image.create_from_data(columns, rows, false, Image.FORMAT_L8, _shades())
	seen_texture = ImageTexture.create_from_image(seen_picture)
	material_.set_shader_parameter("plan", plan)
	material_.set_shader_parameter("seen", seen_texture)
	material_.set_shader_parameter("room", Vector2(columns, rows) * CELL)
	last_cell = Vector2i(-99, -99)

func _shades() -> PackedByteArray:
	var shades := PackedByteArray()
	shades.resize(seen.size())
	for i in seen.size(): shades[i] = 255 if seen[i] else 0
	return shades

## The explored cells, one bit each, for the save file.
func memory() -> String:
	var bits := PackedByteArray()
	bits.resize(ceili(seen.size() / 8.0))
	for i in seen.size():
		if seen[i]: bits[i >> 3] |= 1 << (i & 7)
	return Marshalls.raw_to_base64(bits)

func _remember(text: String) -> void:
	if text.is_empty() or text.length() > 8192: return
	var bits := Marshalls.base64_to_raw(text)
	if bits.size() != ceili(seen.size() / 8.0): return
	for i in seen.size(): seen[i] = (bits[i >> 3] >> (i & 7)) & 1

func update(delta: float, wanted: bool) -> void:
	visible = wanted and game != null
	if game == null:
		return
	var at: Vector3 = game.player.global_position
	var here := (Vector2(at.x, at.z) - origin)
	var cell := Vector2i((here / CELL).floor())
	# Exploring counts even while the map is switched off.
	if cell != last_cell:
		last_cell = cell
		_look_around(cell)
	if not visible:
		return
	elapsed += delta
	reach = lerpf(reach, 19.0 if enlarged else 9.0, minf(delta * 9.0, 1.0))
	var wide := lerpf(size.x, LARGE if enlarged else SMALL, minf(delta * 12.0, 1.0))
	if absf(wide - size.x) > 0.3: _resize(wide)
	material_.set_shader_parameter("centre", here)
	material_.set_shader_parameter("reach", reach)
	material_.set_shader_parameter("heading", game.player.rotation.y)
	marks.queue_redraw()

func _look_around(start: Vector2i) -> void:
	# Standing against a wall can put the player just outside the drawn floor.
	var first := Vector2i(-1, -1)
	for y in range(-1, 2):
		for x in range(-1, 2):
			if first.x < 0 and _is_open(start + Vector2i(x, y)): first = start + Vector2i(x, y)
	if _is_open(start): first = start
	if first.x < 0:
		return
	var limit := int(SIGHT / CELL)
	var steps := {first: 0}
	var line: Array[Vector2i] = [first]
	var changed := false
	var index := 0
	while index < line.size():
		var cell := line[index]
		index += 1
		var place := cell.y * columns + cell.x
		if not seen[place]:
			seen[place] = 1
			changed = true
			# The outline lies just outside the floor.
			for y in range(-1, 2):
				for x in range(-1, 2):
					var beside := cell + Vector2i(x, y)
					if beside.x >= 0 and beside.y >= 0 and beside.x < columns and beside.y < rows:
						seen_picture.set_pixelv(beside, Color.WHITE)
		if steps[cell] >= limit:
			continue
		for way in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + way
			if not steps.has(next) and _is_open(next):
				steps[next] = steps[cell] + 1
				line.append(next)
	if changed:
		seen_texture.update(seen_picture)

func _is_open(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < columns and cell.y < rows and open[cell.y * columns + cell.x] == 1

func has_seen(point: Vector3) -> bool:
	var cell := Vector2i(((Vector2(point.x, point.z) - origin) / CELL).floor())
	for y in range(-1, 2):
		for x in range(-1, 2):
			var near := cell + Vector2i(x, y)
			if _is_open(near) and seen[near.y * columns + near.x]: return true
	return false

## The next task, once the character has been where it is.
func known_goal() -> Vector3:
	var goal: Vector3 = game.objective_position()
	return goal if goal.is_finite() and has_seen(goal) else Vector3.INF

# --- drawing ------------------------------------------------------------------

func _resize(wide: float) -> void:
	size = Vector2(wide, wide)
	set_anchors_preset(Control.PRESET_TOP_RIGHT, true)
	offset_left = -wide - 22.0
	offset_right = -22.0
	offset_top = 20.0
	offset_bottom = 20.0 + wide
	for part in [disc, ring, marks]:
		part.size = size
	ring.queue_redraw()

## A worn double line like the one around the touch buttons.
func _draw_ring() -> void:
	var middle := ring.size * 0.5
	for line in [[0.985, Color(0.74, 0.69, 0.60, 0.95), 2.6, 0.011], [0.93, Color(0.74, 0.69, 0.60, 0.32), 1.0, 0.004]]:
		var points := PackedVector2Array()
		for i in 61:
			var turn := (i % 60) * TAU / 60.0
			var wobble: float = 1.0 + (sin(turn * 7.0) * 0.6 + sin(turn * 17.0 + 1.3) * 0.4) * line[3]
			points.append(middle + Vector2.from_angle(turn) * middle.x * line[0] * wobble)
		ring.draw_polyline(points, line[1], line[2], true)

func _on_map(point: Vector3) -> Vector2:
	var away := Vector2(point.x - game.player.global_position.x, point.z - game.player.global_position.z)
	return away.rotated(game.player.rotation.y) / reach * marks.size.x * 0.5

func _draw_marks() -> void:
	var middle := marks.size * 0.5
	var rim := middle.x * 0.86
	# North, so notes that say "barat" and "timur" make sense.
	var north := Vector2(0, -1).rotated(game.player.rotation.y) * rim
	var font := get_theme_default_font()
	marks.draw_string(font, middle + north + Vector2(-5, 5), "U", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.80, 0.74, 0.62, 0.85))
	for candle in game.candles:
		if is_instance_valid(candle) and candle.get_meta("lit") and has_seen(candle.global_position):
			var spot := _on_map(candle.global_position)
			if spot.length() < rim:
				marks.draw_circle(middle + spot, 6.0, Color(1.0, 0.55, 0.16, 0.22))
				marks.draw_circle(middle + spot, 2.6, Color(1.0, 0.72, 0.34))
	var goal: Vector3 = known_goal()
	if goal.is_finite():
		var spot := _on_map(goal)
		var beyond := spot.length() > rim
		if beyond: spot = spot.normalized() * rim
		var beat := 0.75 + 0.25 * sin(elapsed * 4.0)
		var red := Color(0.90, 0.16, 0.10, beat)
		if beyond:
			var way := spot.normalized()
			var side := way.orthogonal()
			marks.draw_colored_polygon(PackedVector2Array([middle + spot + way * 8.0, middle + spot + side * 6.0 - way * 5.0, middle + spot - side * 6.0 - way * 5.0]), red)
		else:
			marks.draw_circle(middle + spot, 9.0 * beat, Color(0.90, 0.16, 0.10, 0.22))
			marks.draw_colored_polygon(PackedVector2Array([middle + spot + Vector2(0, -6), middle + spot + Vector2(5, 0), middle + spot + Vector2(0, 6), middle + spot + Vector2(-5, 0)]), red)
	marks.draw_colored_polygon(PackedVector2Array([middle + Vector2(0, -9), middle + Vector2(6.5, 7), middle + Vector2(0, 3.5), middle + Vector2(-6.5, 7)]), Color(0.95, 0.90, 0.80))

func _input(event: InputEvent) -> void:
	if visible and event is InputEventScreenTouch and event.pressed and get_global_rect().has_point(event.position):
		enlarged = not enlarged
		get_viewport().set_input_as_handled()
