extends SceneTree
const Director=preload("res://scripts/encounter_director.gd")
var checks:=0
var failures:=0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func run() -> void:
	var director=Director.new()
	director.rng.seed=2436
	var valid_bags:=true
	var last:=-1
	for cycle in 20:
		var seen: Dictionary={}
		for n in 6:
			var next: int=director.variant()
			valid_bags=valid_bags and next!=last
			seen[next]=true
			last=next
		valid_bags=valid_bags and seen.size()==6
	check(valid_bags,"Every shuffled cycle includes six distinct models without adjacent repeats")
	var bounds:=true
	for n in 100:
		var cooldown=director.cooldown()
		var faint=director.blackout_duration()
		bounds=bounds and cooldown>=12 and cooldown<=22 and faint>=5 and faint<=10
	check(bounds,"Faster encounter intervals and blackout durations stay in bounds")
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.haunt_enabled=false
	game.begin_game()
	game.player.set_physics_process(false)
	game.pick_up_lighter()
	await physics_frame
	check(game.ghost_variants.size()==6,"All six apparition slots load")
	var paths: Dictionary={}
	for model in game.ghost_variants: paths[model.get_meta("loaded_path")]=true
	var expected: Dictionary={}
	for id in ["ghost","zombie","resident_body","creeping_flesh","flyboy","doll_head"]:
		var path="res://assets/runtime/"+id+".scn"
		expected[path if ResourceLoader.exists(path) else "res://assets/runtime/ghost.scn"]=true
	check(paths.size()==expected.size(),"Each installed asset is distinct; absent private downloads use the documented fallback")
	game.player.position=Vector3(0,.05,-.6)
	game._start_haunt(5)
	check(game.ghost_elapsed<0 and game.haunt_delay>0,"Nothing comes through a closed door; it waits instead")
	game.haunt_delay=-1.0
	game.player.position=Vector3(0,.05,-10)
	game.player.lighter.state=2
	game._start_haunt(5)
	check(game.ghost.get_meta("asset_id")=="doll_head" and game.ghost.visible,"The special apparition is the new doll head")
	game._advance_ghost(1.21)
	check(game.unconscious and not game.player.input_enabled,"Doll apparition causes unconsciousness after it is visible")
	check(game.blackout_duration>=5 and game.blackout_duration<=10,"Actual blackout chooses a random 5–10 seconds")
	check(not game.player.lighter.is_lit(),"The lighter goes out when fainting")
	var position: Vector3=game.player.position
	game._advance_blackout(.7)
	check(is_equal_approx(game.hud.blackout.color.a,1) and game.player.camera.position.y<.65,"Fainting lowers the camera and blacks out the view")
	var before: float=game.blackout_elapsed
	game._toggle_pause()
	game._process(2)
	check(is_equal_approx(game.blackout_elapsed,before),"Pause freezes unconsciousness duration")
	game.begin_game()
	check(not game.player.input_enabled,"Clicking Resume cannot bypass unconsciousness")
	game._interact()
	check(game.player.position==position,"Unconscious interaction cannot move the player")
	game._advance_blackout(game.blackout_duration-1.6)
	check(game.unconscious,"Player remains unconscious until the full interval ends")
	Input.action_press("lighter")
	game._advance_blackout(1)
	check(not game.unconscious and game.player.input_enabled and game.hud.blackout.color.a==0,"Player regains control and vision after the interval")
	check(game.player.position==position and is_equal_approx(game.player.camera.position.y,1.61),"Waking restores the view at the same safe position")
	check(game.player.block_hold_until_release,"Waking requires a new lighter hold rather than an automatic ignition")
	Input.action_release("lighter")
	game._begin_blackout(5)
	check(game.unconscious and is_equal_approx(game.blackout_duration,5),"Minimum-duration blackout is supported")
	game._advance_blackout(5)
	check(not game.unconscious,"Five-second blackout wakes normally")
	# Recurring zones must wait their own cooldown before becoming eligible again.
	game.haunt_events[0].done=true
	game.haunt_events[0]["rearm"]=70.0
	game._advance_ghost(30)
	check(game.haunt_events[0].done,"A used zone does not immediately retrigger")
	game._advance_ghost(41)
	check(not game.haunt_events[0].done,"A used zone becomes available again after its rearm interval")
	game.music.wind.stop()
	game.music.designed.stop()
	game.player.audio.ghost_player.stop()
	await create_timer(.25).timeout
	game.queue_free()
	await process_frame
	await create_timer(.2).timeout
	print("PASS: " if failures==0 else "FAILED: ",checks," haunt checks")
	quit(0 if failures==0 else 1)
