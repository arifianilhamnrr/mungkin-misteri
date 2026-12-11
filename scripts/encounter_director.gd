extends RefCounted
var rng := RandomNumberGenerator.new()
var previous_variant := -1
var variant_count := 6
var variant_bag: Array[int] = []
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
	var west := _sample([0, 1, 2], 3)
	west.append_array(_sample([3, 4, 5, 6], rng.randi_range(3, 4)))
	return west
func variant() -> int:
	if variant_bag.is_empty():
		var values: Array[int]=[]
		for i in variant_count: values.append(i)
		variant_bag=_sample(values,variant_count)
		if variant_bag.size()>1 and variant_bag.back()==previous_variant:
			var last: int=variant_bag[-1]
			variant_bag[-1]=variant_bag[0]
			variant_bag[0]=last
	var next: int=variant_bag.pop_back()
	previous_variant=next
	return next
func delay() -> float:
	return rng.randf_range(0.7, 2.1)
func cooldown() -> float:
	return rng.randf_range(12, 22)
func duration() -> float:
	return rng.randf_range(4.8, 8.5)
func rearm() -> float:
	return rng.randf_range(60,90)
func blackout_duration() -> float:
	return rng.randf_range(5,10)
