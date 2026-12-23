extends SceneTree
## Walks every floor the player can reach on foot (steps, ramps, open doors) and writes
## the standing points; input for tools/build_maps.py and the map recorders.
##   godot --headless --path . --script tools/record_floor.gd -- <main|chapter2> <out.json>
const GRID := 0.25
var game
var space: PhysicsDirectSpaceState3D
var body := PhysicsShapeQueryParameters3D.new()

func _initialize() -> void: call_deferred("_run")

func _floor(x: float, z: float, y: float) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y + 0.45, z), Vector3(x, y - 0.55, z), 1, [game.player.get_rid()]))
	return hit.position.y if hit else NAN

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	game = load("res://scenes/%s.tscn" % a[0]).instantiate()
	root.add_child(game)
	game.haunt_enabled = false
	await process_frame
	game.begin_game()
	for part in [game, game.scares]: part.set_process(false)
	game.player.set_physics_process(false)
	var start := Vector3(0, 0, 0)
	if a[0] == "main":
		for gate in [game.power_gate, game.north_gate]: gate.queue_free()
		for door in game.swing_doors: door.collision_layer = 0
	else:
		start = Vector3(-0.2, 0, 31)
		for door in game.scares._doors(): door.collision_layer = 0
	await physics_frame
	await physics_frame
	space = game.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.24
	capsule.height = 1.4
	body.shape = capsule
	body.collision_mask = 1
	body.exclude = [game.player.get_rid()]
	var first := Vector3i(roundi(start.x / GRID), 0, roundi(start.z / GRID))
	var cells := {first: _floor(start.x, start.z, start.y)}
	var open: Array = [first]
	while not open.is_empty():
		var here: Vector3i = open.pop_back()
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var x: float = (here.x + step.x) * GRID
			var z: float = (here.z + step.y) * GRID
			if absf(x) > 19.0: continue
			var y := _floor(x, z, cells[here])
			if is_nan(y) or absf(y - cells[here]) > 0.33: continue
			var key := Vector3i(here.x + step.x, roundi(y * 2.0), here.z + step.y)
			if cells.has(key): continue
			body.transform = Transform3D(Basis.IDENTITY, Vector3(x, y + 1.04, z))
			if not space.intersect_shape(body, 1).is_empty(): continue
			cells[key] = y
			open.append(key)
	var points: Array = []
	for key in cells: points.append([key.x * GRID, snappedf(cells[key], 0.01), key.z * GRID])
	FileAccess.open(a[1], FileAccess.WRITE).store_string(JSON.stringify([points]))
	print("FLOOR ", a[0], " points ", points.size())
	quit()
