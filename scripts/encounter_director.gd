extends RefCounted
var rng := RandomNumberGenerator.new()
var previous_variant := -1
func _init() -> void:
	rng.randomize()
func _sample(values: Array[int], count: int) -> Array[int]:
	var shuffled := values.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var saved: int = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = saved
	shuffled.resize(count)
	return shuffled
func plan() -> Array[int]:
	var west := _sample([0, 1, 2], rng.randi_range(2, 3))
	west.append_array(_sample([3, 4, 5, 6], rng.randi_range(2, 3)))
	return west
func variant() -> int:
	var next := rng.randi_range(0, 2)
	if next == previous_variant:
		next = (next + rng.randi_range(1, 2)) % 3
	previous_variant = next
	return next
func delay() -> float:
	return rng.randf_range(0.7, 2.1)
func cooldown() -> float:
	return rng.randf_range(24, 44)
func duration() -> float:
	return rng.randf_range(4.8, 8.5)
