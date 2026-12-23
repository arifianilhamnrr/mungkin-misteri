## Dressing for the chapter 1 house. Wall positions use the map grid: a cell plus
## the side ("N" is -Z). Offsets run to the right as seen when facing that wall.
extends RefCounted

const Props = preload("res://scripts/props.gd")
const SIDES := {"N": Vector2i(0, 1), "S": Vector2i(0, -1), "E": Vector2i(1, 0), "W": Vector2i(-1, 0)}

static func wall_point(cell: Vector2i, side: String, along: float, height: float, out := 0.105) -> Transform3D:
	var step: Vector2i = SIDES[side]
	var into_wall := Vector3(step.x, 0, -step.y)
	var yaw := atan2(-into_wall.x, -into_wall.z)
	var basis := Basis(Vector3.UP, yaw)
	var centre := Vector3(cell.x * 2, height, -cell.y * 2)
	return Transform3D(basis, centre + into_wall * (1.0 - out) + basis.x * along)

static func hang(game, node: Node3D, cell: Vector2i, side: String, along: float, height: float, tilt := 0.0, out := 0.105) -> Node3D:
	node.transform = wall_point(cell, side, along, height, out)
	node.rotate_object_local(Vector3.BACK, tilt)
	game.add_child(node)
	return node

static func place(game, node: Node3D, position: Vector3, yaw := 0.0, solid := Vector3.ZERO) -> Node3D:
	node.position = position
	node.rotation.y = yaw
	game.add_child(node)
	if solid != Vector3.ZERO:
		var turned := solid if absf(sin(yaw)) < 0.7 else Vector3(solid.z, solid.y, solid.x)
		game._collider_box(position + Vector3(0, solid.y * 0.5, 0), turned)
	return node

static func build(game) -> Dictionary:
	var refs := {}
	_ceiling_beams(game)
	_windows(game)
	_walls(game)
	_rooms(game, refs)
	refs["lamps"] = _lamps(game)
	return refs

static func _ceiling_beams(game) -> void:
	for cell in game.cells:
		if (cell.x + cell.y) % 2 != 0:
			continue
		var along_z: bool = game.cells.has(cell + Vector2i(0, 1)) or game.cells.has(cell + Vector2i(0, -1))
		var beam := Node3D.new()
		Props.box(beam, Vector3(2.0, 0.12, 0.13), Vector3.ZERO, Props.wood(Color(0.42, 0.33, 0.27)))
		beam.position = Vector3(cell.x * 2, 2.94, -cell.y * 2)
		beam.rotation.y = 0.0 if along_z else PI / 2.0
		game.add_child(beam)

static func _windows(game) -> void:
	for spot in [[Vector2i(0, 4), "E"], [Vector2i(0, 7), "E"], [Vector2i(-6, 4), "W"], [Vector2i(-6, 8), "W"],
			[Vector2i(6, 9), "E"], [Vector2i(6, 13), "E"], [Vector2i(6, 17), "E"], [Vector2i(0, 15), "W"]]:
		hang(game, Props.window_frame(), spot[0], spot[1], 0.0, 1.62)

static func _walls(game) -> void:
	# Portraits with their faces removed, the house's erased names.
	var portraits := [[Vector2i(0, 1), "E", -0.3, 0.02], [Vector2i(0, 5), "W", -0.55, -0.04], [Vector2i(0, 5), "W", 0.05, 0.0],
		[Vector2i(0, 5), "W", 0.62, 0.11], [Vector2i(0, 9), "E", 0.2, -0.06], [Vector2i(-3, 11), "N", -0.4, 0.0],
		[Vector2i(-3, 11), "N", 0.35, 0.09], [Vector2i(0, 13), "E", -0.4, 0.0], [Vector2i(0, 13), "E", 0.3, 0.03],
		[Vector2i(3, 8), "N", 0.0, -0.08], [Vector2i(-2, 2), "S", -0.4, 0.05], [Vector2i(-1, 9), "N", 0.2, -0.03]]
	for index in portraits.size():
		var spot: Array = portraits[index]
		hang(game, Props.portrait(index), spot[0], spot[1], spot[2], 1.58, spot[3])
	hang(game, Props.clock(), Vector2i(0, 6), "W", 0.0, 1.95, 0.03)
	for spot in [["writing_knock", Vector2i(0, 3), "E", 1.5, 1.5], ["writing_open", Vector2i(-6, 10), "W", 0.0, 1.55],
			["writing_names", Vector2i(0, 15), "E", 0.0, 1.55], ["writing_knock", Vector2i(3, 18), "N", 0.0, 1.5]]:
		var width: float = spot[3] if spot[3] > 0.1 else 1.6
		hang(game, Props.decal(spot[0], Vector2(width, width * 0.375)), spot[1], spot[2], 0.0, spot[4])
	for spot in [["hand", Vector2i(0, 3), "E", -0.75, 1.15, 0.3, -0.3], ["hand", Vector2i(0, 2), "E", 0.55, 1.35, 0.28, 0.2],
			["hand", Vector2i(-5, 11), "N", 0.2, 1.2, 0.3, 0.35], ["hand", Vector2i(-5, 11), "N", -0.25, 0.95, 0.27, -0.5],
			["hand", Vector2i(2, 18), "S", 0.0, 1.25, 0.3, 0.1], ["smear", Vector2i(0, 10), "E", 0.0, 1.05, 1.3, -0.06],
			["smear", Vector2i(6, 14), "E", -0.2, 0.95, 1.4, 0.1], ["drips", Vector2i(-6, 9), "W", 0.3, 1.9, 0.7, 0.0],
			["drips", Vector2i(0, 12), "W", -0.2, 2.2, 0.8, 0.0], ["drips", Vector2i(2, 8), "S", 0.1, 2.1, 0.65, 0.0],
			["scratches", Vector2i(0, 7), "W", 0.4, 1.25, 0.55, 0.2], ["scratches", Vector2i(5, 8), "N", -0.3, 1.4, 0.6, -0.1],
			["scratches", Vector2i(0, 17), "E", 0.0, 1.0, 0.65, 0.05]]:
		var ratio := 0.5 if spot[0] == "smear" else (2.0 if spot[0] == "drips" else 1.0)
		hang(game, Props.decal(spot[0], Vector2(spot[5], spot[5] * ratio)), spot[1], spot[2], spot[3], spot[4], spot[6])
	for spot in [[Vector2i(0, 0), "E", -1.0], [Vector2i(0, 7), "W", 1.0], [Vector2i(-6, 3), "W", -1.0],
			[Vector2i(-6, 11), "W", -1.0], [Vector2i(6, 8), "E", -1.0], [Vector2i(6, 18), "E", 1.0],
			[Vector2i(0, 17), "W", 1.0], [Vector2i(-2, 8), "W", -1.0]]:
		var web := Props.cobweb(0.75)
		if spot[2] > 0:
			web.scale.x = -1
		hang(game, web, spot[0], spot[1], spot[2] * 0.9, 3.0, 0.0, 0.12)

static func _rooms(game, refs: Dictionary) -> void:
	# Manager's alcove.
	place(game, Props.shelf(3), Vector3(-4.72, 0, -4.1), PI / 2, Vector3(1.0, 1.6, 0.3))
	place(game, Props.covered(), Vector3(-4.45, 0, -3.45), 0.4, Vector3(0.6, 1.3, 0.6))
	# Witness room: a dormitory nobody came back to.
	place(game, Props.bed(), Vector3(-7.55, 0, -10.9), 0.0, Vector3(0.9, 0.6, 1.9))
	place(game, Props.shelf(8), Vector3(-10.0, 0, -12.72), 0.0, Vector3(1.0, 1.6, 0.3))
	place(game, Props.suitcase(), Vector3(-7.6, 0, -12.45), -0.5)
	refs["chair"] = place(game, Props.chair(), Vector3(-8.62, 0, -9.62), PI - 0.45)
	# Office with the chest.
	place(game, Props.wardrobe(), Vector3(-4.66, 0, -16.2), PI / 2, Vector3(0.96, 2.0, 0.46))
	place(game, Props.shelf(21), Vector3(-3.6, 0, -15.3), PI, Vector3(1.0, 1.6, 0.3))
	place(game, Props.chair(true), Vector3(-4.35, 0, -18.2), 0.8)
	for i in 9:
		var paper := Node3D.new()
		Props.sheet(paper, Vector2(0.21, 0.29), Vector3.ZERO, i * 2.4)
		place(game, paper, Vector3(-3.0 + sin(i * 4.1) * 1.1, 0.006 + i * 0.001, -16.9 + cos(i * 2.7) * 0.8))
	# East archive store.
	place(game, Props.suitcase(), Vector3(7.45, 0, -19.5), 1.2)
	place(game, Props.suitcase(), Vector3(7.55, 0, -20.15), 1.75)
	place(game, Props.filing_cabinet(), Vector3(7.35, 0, -21.1), PI / 2, Vector3(0.52, 0.7, 0.55))
	place(game, Props.shelf(34), Vector3(8.2, 0, -22.72), 0.0, Vector3(1.0, 1.6, 0.3))
	place(game, Props.covered(), Vector3(10.2, 0, -22.45), -0.6, Vector3(0.6, 1.3, 0.6))
	# Guard room: six buckets, one for each person who carried water.
	place(game, Props.bed(), Vector3(7.55, 0, -33.6), 0.0, Vector3(0.9, 0.6, 1.9))
	for i in 6:
		place(game, Props.bucket(i % 2 == 0), Vector3(7.45 + i * 0.3, 0, -31.3 - (i % 2) * 0.12), i)
	hang(game, Props.clock(), Vector2i(4, 17), "W", 0.0, 1.9, -0.12)
	place(game, Props.chair(), Vector3(9.9, 0, -32.4), -2.2)

static func _lamps(game) -> Array:
	var lamps: Array = []
	for spot in [Vector3(0, 3.0, -9), Vector3(-12, 3.0, -15), Vector3(-5, 3.0, -22), Vector3(12, 3.0, -26), Vector3(0, 3.0, -29), Vector3(6, 3.0, -36)]:
		var lamp: Node3D = Props.hanging_lamp()
		lamp.position = spot
		game.add_child(lamp)
		lamps.append(lamp)
	return lamps
