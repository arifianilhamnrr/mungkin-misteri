extends SceneTree
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func finger(controls,index: int,point: Vector2,pressed: bool) -> void:
	var event:=InputEventScreenTouch.new()
	event.index=index
	event.position=point
	event.pressed=pressed
	controls._input(event)
func drag(controls,index: int,point: Vector2,relative: Vector2) -> void:
	var event:=InputEventScreenDrag.new()
	event.index=index
	event.position=point
	event.relative=relative
	controls._input(event)
func run() -> void:
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled=false
	game.begin_game()
	game.player.set_physics_process(false)
	game.input_profile._set_profile("touch",-1)
	await process_frame
	var touch=game.hud.touch
	check(touch.visible and touch.action_buttons.size()==5,"Android shows only the five implemented touch actions")
	check(touch.find_children("*","Label",true,false).is_empty(),"Buttons speak through their pictures, without captions")
	game.hud.set_prompt("lighter","Tahan untuk menyalakan")
	check(game.hud.prompt_icon.texture.resource_path.contains("touch_lighter"),"The hint shows the lighter button when the lighter is meant")
	game.hud.set_prompt("interact","Baca")
	check(game.hud.prompt_icon.texture.resource_path.contains("touch_interact"),"And the hand when something can be used")
	var centre: Vector2=touch._stick_center()
	finger(touch,0,centre,true)
	drag(touch,0,centre+Vector2(0,-50),Vector2(0,-50))
	check(touch.move_vector.y<-.5,"Virtual joystick responds to actual touch displacement")
	var lighter: Vector2=touch.lighter_button.get_global_rect().get_center()
	finger(touch,1,lighter,true)
	check(game.player.touch_lighter_held and touch.move_finger==0,"A second finger can hold the lighter while moving")
	finger(touch,1,lighter,false)
	check(not game.player.touch_lighter_held and touch.move_vector.y<-.5,"Releasing the lighter does not release the joystick")
	var sprint: Vector2=touch.action_buttons.sprint.get_global_rect().get_center()
	finger(touch,2,sprint,true)
	check(game.player.touch_sprinting,"The sprint artwork drives the actual sprint input")
	finger(touch,0,centre,false)
	check(touch.move_vector==Vector2.ZERO and game.player.touch_sprinting,"Releasing movement leaves the independent sprint finger intact")
	finger(touch,2,sprint,false)
	check(not game.player.touch_sprinting,"Sprint hold ends on finger release")
	var look:=Vector2(650,300)
	finger(touch,3,look,true)
	drag(touch,3,look+Vector2(25,12),Vector2(25,12))
	check(touch.look_delta==Vector2(25,12),"Swipe looking remains independent of the action buttons")
	finger(touch,1,lighter,true)
	game.input_profile._set_profile("keyboard",-1)
	check(not touch.visible and not game.player.touch_lighter_held and touch.look_finger<0,"Switching to keyboard releases every held touch")
	game.input_profile._set_profile("touch",-1)
	finger(touch,0,centre,true)
	drag(touch,0,centre+Vector2(0,-50),Vector2(0,-50))
	finger(touch,2,sprint,true)
	touch.visible=false
	check(touch.move_vector==Vector2.ZERO and not game.player.touch_sprinting,"Opening a note cannot leave movement or sprint stuck")
	touch.visible=true
	var paused_before:=paused
	finger(touch,4,touch.action_buttons.pause.get_global_rect().get_center(),true)
	check(paused!=paused_before and not touch.visible,"The pause icon opens the existing pause menu")
	check(not game.player.touch_lighter_held and not game.player.touch_sprinting,"Pause clears action holds")
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("PASS: " if failures==0 else "FAILED: ",checks," multitouch checks")
	quit(0 if failures==0 else 1)
