## Hides the parts of the map that walls keep out of sight from where the player stands.
## The camera already skips what is behind it; this also skips what is in front but
## covered. The lists were recorded offline (tools/record_visible_blocks.gd).
extends RefCounted

const SIZE := Vector3(2.0, 1.2, 2.0)
var blocks: Array = []
var zones: Dictionary = {}
var current := Vector3i.MAX
var shown := 0

static func key_at(foot: Vector3) -> Vector3i:
	return Vector3i(floori(foot.x / SIZE.x), floori((foot.y + 0.3) / SIZE.y), floori(foot.z / SIZE.z))

## Water comes and goes with the pump, so it is left alone.
static func blocks_of(map: Node3D) -> Array:
	return map.get_children().filter(func(node): return node is MeshInstance3D and "_Block" in str(node.name) and not node.get_meta("water", false))

func setup(map: Node3D) -> void:
	zones = map.get_meta("zones", {})
	blocks = blocks_of(map)

func update(foot: Vector3) -> void:
	var key := key_at(foot)
	if key == current or zones.is_empty():
		return
	current = key
	# Somewhere nobody was expected to stand: show everything rather than a hole.
	var everything := not zones.has(key)
	var visible := {}
	for index in zones.get(key, []):
		visible[index] = true
	shown = 0
	for index in blocks.size():
		blocks[index].visible = everything or visible.has(index)
		shown += int(blocks[index].visible)
