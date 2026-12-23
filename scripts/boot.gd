extends Node
## First scene of the game: hands over to the opening, which stays on top while the house
## is built underneath.

const FIRST := "res://scenes/main.tscn"

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_file.call_deferred(FIRST)
		return
	var opening := preload("res://scripts/opening.gd").new()
	opening.target = FIRST
	opening.with_house = true
	get_tree().root.add_child.call_deferred(opening)
