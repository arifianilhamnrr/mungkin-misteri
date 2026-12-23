extends "res://scripts/main.gd"
const ArchiveChapter = preload("res://scripts/archive_chapter.gd")
const START := Vector3(-0.2,0.06,31)
var authored_map: Node3D
var pump_door: StaticBody3D
var wheel_pickup: StaticBody3D
var mounted_wheel: Node3D
var valve_handles: Array[Node3D] = []
var name_labels: Array[Label3D] = []
var water_meshes: Array[MeshInstance3D] = []
var last_safe := START
var region: NavigationRegion3D
var navigation_map: RID
var service_links: Array[NavigationLink3D] = []
var climbing := false
var climb_path: Array = []
var climb_yaw := 0.0
var climb_tread := -1
var climb_to := Vector3.ZERO

func _ready() -> void:
	super._ready()
	# The basement textures are much darker than the house, so lift the fill light.
	atmosphere.ambient_light_color = Color(.34,.42,.52)
	atmosphere.fog_light_color = Color(.03,.045,.055)
	player.floor_snap_length = .3
	if not restored_from_save: player.lighter.acquire()
	if started: _save_progress()
	if not chapter_finished: hud.menu_title.text = "Chapter 2 • Kolam Ingatan"
	if not started and saved_progress.is_empty():
		hud.start_button.text = "MASUK ARSIP BAWAH"

func _build_map() -> void:
	chapter = ArchiveChapter.new()
	authored_map = load("res://assets/runtime/blood_pool.scn").instantiate()
	add_child(authored_map)
	# The original map remains intact. Its existing doors become interactable.
	_source_door("Object_252",[],"authored_door")
	pump_door = _source_door("Object_250",[],"pump_door")
	_source_door("Object_254",[],"authored_door")
	_source_door("Object_241",["Object_243"],"authored_door")
	_source_door("Object_246",["Object_248"],"archive_exit")
	for mesh in authored_map.get_children():
		if mesh is MeshInstance3D and mesh.get_meta("water",false): water_meshes.append(mesh)
	region = NavigationRegion3D.new()
	region.navigation_mesh = load("res://assets/runtime/blood_pool_navigation.res")
	navigation_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_active(navigation_map,true)
	NavigationServer3D.map_set_cell_size(navigation_map,.09)
	region.set_navigation_map(navigation_map)
	add_child(region)
	# A smooth collision hull over the existing stair treads prevents capsule snagging.
	# It changes no visible mesh and requires no new jump binding.
	var stair := StaticBody3D.new()
	stair.name = "SourceStairCollision"
	var collision := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	var corners := PackedVector3Array()
	for x in [-1.5,.8]:
		corners.append(Vector3(x,-1.255,-21.2))
		corners.append(Vector3(x,.045,-18.6))
		corners.append(Vector3(x,-1.55,-21.2))
		corners.append(Vector3(x,-1.55,-18.6))
	hull.points = corners
	collision.shape = hull
	stair.add_child(collision)
	add_child(stair)
	# New props sit inside the finished rooms; no replacement corridor is generated.
	_table(Vector3(-1.4,0,29),Vector3(2.0,.82,.65))
	_make_book("maintenance",Vector3(-2.0,.97,29.1))
	for i in 3:
		var slot := _interactable("name_slot",Vector3(-1.9+i*.5,1.04,28.75),Vector3(.43,.18,.22))
		slot.set_meta("index",i)
		Props.box(slot,Vector3(.42,.05,.12),Vector3(0,-.07,0),Props.wood())
		Props.box(slot,Vector3(.36,.13,.02),Vector3(0,.01,.01),Props.surface("paper",Color.WHITE,1.0,0.0,3.0))
		for edge in [-.19,.19]: Props.box(slot,Vector3(.02,.15,.04),Vector3(edge,.01,.012),Props.brass())
		var label := Label3D.new()
		label.text = "—"
		label.font_size = 30
		label.modulate = Color(.12,.07,.03)
		label.outline_size = 0
		label.shaded = true
		label.pixel_size = .003
		label.position.z = .024
		label.position.y = .01
		slot.add_child(label)
		name_labels.append(label)
		_sign(ArchiveChapter.ACTIONS[i],slot.position+Vector3(0,.2,-.02),0,13)
		Props.bar(self,slot.position+Vector3(0,.05,-.035),slot.position+Vector3(0,.19,-.035),.006,Props.brass())
	var register := _interactable("register",Vector3(-.45,.99,29.05),Vector3(.35,.2,.35))
	var book := _visual_width("book_closed",.31)
	book.position.y = -.09
	register.add_child(book)
	Props.tube(register,.03,.05,Vector3(.21,-.06,0),Props.wood(Color(.5,.35,.25)))
	Props.ball(register,.026,Vector3(.21,-.015,0),Props.brass())
	_sign("MEJA PENCATATAN",Vector3(-1.4,1.75,28.5),0,22,true)
	# Pump controls are placed against the existing eastern maintenance-room wall.
	_pump_console()
	var install := _interactable("pump_install",Vector3(2.7,1.15,26.2),Vector3(.3,.5,.5))
	mounted_wheel = _wheel()
	mounted_wheel.rotation.z = PI/2
	mounted_wheel.visible = false
	install.add_child(mounted_wheel)
	Props.tube(install,.035,.14,Vector3(.09,0,0),Props.iron(),Vector3(0,0,PI/2))
	for i in 3:
		var lever := _interactable("valve",Vector3(2.7,1.1,25.2-i*.65),Vector3(.3,.42,.42))
		lever.set_meta("index",i)
		var pivot := Node3D.new()
		lever.add_child(pivot)
		Props.bar(pivot,Vector3(0,-.04,0),Vector3(-.02,.17,0),.018,Props.iron(Color(1.3,1.3,1.3)))
		Props.ball(pivot,.04,Vector3(-.022,.19,0),Props.surface("rust",Color(1.6,.25,.18),.45,.3))
		Props.tube(lever,.075,.05,Vector3(.11,-.04,0),Props.iron(),Vector3(0,0,PI/2))
		valve_handles.append(pivot)
		_sign(["PEMBUANGAN","SIRKULASI","PENGAMAN"][i],lever.position+Vector3(.02,.36,0),-PI/2,12)
	_sign("PANEL POMPA",Vector3(2.8,1.98,25),-PI/2,22)
	var support := Props.workbench()
	support.position = Vector3(-16,0,0)
	add_child(support)
	_collider_box(Vector3(-16,.36,0),Vector3(.95,.72,.6))
	wheel_pickup = _interactable("wheel",Vector3(-16,.92,0),Vector3(.4,.32,.4))
	var wheel := _wheel()
	wheel.position.y = -.15
	wheel_pickup.add_child(wheel)
	_sign("RODA CADANGAN",Vector3(-16,1.6,-.1),0,18,true)
	# The deep shaft belongs to the map but is closed for this chapter.
	var barrier := _interactable("unsafe_route",Vector3(-19,.9,0),Vector3(.15,1.8,1.8))
	var grate := Props.iron_gate(1.8,1.75)
	grate.rotation.y = PI/2
	grate.position.y = -.9
	barrier.add_child(grate)
	_sign("SALURAN DITUTUP",Vector3(-18.86,2.05,0),PI/2,19)
	# Service stairs cross the pool railings; the paths run from one floor to the other.
	_service_stairs([Vector3(-.5,-1.21,-23.8),Vector3(-.5,-1.21,-24.3),Vector3(-.5,-.08,-25.25),
		Vector3(-.5,-.08,-25.95),Vector3(-.5,-2.4,-28.45),Vector3(-.5,-2.38,-28.95)])
	_service_stairs([Vector3(0,-2.4,-35.6),Vector3(0,-2.41,-36.1),Vector3(0,-.02,-38.55),
		Vector3(0,-.02,-39.3),Vector3(0,-1.13,-40.15),Vector3(0,-1.13,-40.5)])
	# Records follow the authored pool floor. Crates keep papers above the wet ground.
	_record("record_darma",Vector3(9,-1.20,-25),Props.filing_cabinet(),.70)
	_record("record_ari",Vector3(-13,-2.40,-34),Props.barrel(),.73)
	_record("record_mira",Vector3(-10,-1.13,-40),Props.trolley(),.735)
	for p in [Vector3(0,0,10),Vector3(0,0,-9),Vector3(7,-1.2,-24),Vector3(-12,-2.4,-34)]:
		_make_candle(p)
	_light(Vector3(-.2,2.3,29),.9,5.5)
	_light(Vector3(2,2.2,24),.35,4)
	_light(Vector3(-16,1.8,0),.12,2.5)
	_light(Vector3(5,1.8,-29),.18,10)
	_light(Vector3(-11,1.6,-35),.12,8)
	# Cold skylight over the stairs and around each file, so they can be found.
	for spot in [Vector3(-.5,1.6,-25.6),Vector3(-.5,.2,-29.5),Vector3(0,1.6,-38.6),Vector3(0,.3,-35.0),
			Vector3(9,.6,-25),Vector3(-13,-.4,-34),Vector3(-10,.8,-40)]:
		_light(spot,.42,5.0)
	_sign("RUANG TEKNISI / PENCATATAN",Vector3(-.2,2.6,17.1),0,18,true)
	_sign("← SERVIS    KOLAM ↑",Vector3(-.2,2.25,1.0),0,18,true)
	_sign("KOLAM PENAMPUNG",Vector3(-.4,2.65,-15.15),0,20,true)
	_sign("PINTU PEMERIKSAAN",Vector3(-7.2,1.7,-41.05),PI/2,16)
	_dress_entry_room()

func _wheel() -> Node3D:
	return Props.valve_wheel(.13)

## Riveted control cabinet with gauges and the pipes that feed the pool.
func _pump_console() -> void:
	# Solid from floor to top and back to the wall, so nobody can wedge in behind it.
	_collider_box(Vector3(3.26,1.0,24.95),Vector3(.88,2.0,3.3))
	var root := Node3D.new()
	add_child(root)
	Props.box(root,Vector3(.35,.9,3.1),Vector3(3.0,1.15,24.9),Props.iron(Color(.72,.86,.8)))
	Props.box(root,Vector3(.02,.78,2.96),Vector3(2.82,1.15,24.9),Props.iron(Color(.5,.6,.56)))
	for y in [.76,1.54]:
		for i in 9:
			Props.ball(root,.016,Vector3(2.805,y,23.5+i*.35),Props.iron())
	for z in [23.55,26.3]:
		Props.box(root,Vector3(.28,.7,.1),Vector3(3.05,.35,z),Props.iron())
	for i in 2:
		var dial := Props.gauge()
		dial.position = Vector3(2.8,1.42,25.55-i*1.3)
		dial.rotation.y = -PI/2
		root.add_child(dial)
	var pipe := Props.iron(Color(1.1,.9,.8))
	for z in [23.7,24.6,25.9]:
		Props.tube(root,.07,2.2,Vector3(3.05,2.65,z),pipe)
		for y in [1.66,2.4,3.2]:
			Props.tube(root,.095,.07,Vector3(3.05,y,z),pipe)
	Props.bar(root,Vector3(3.05,2.9,23.7),Vector3(3.05,2.9,26.6),.06,pipe)
	var valve := Props.valve_wheel(.11)
	valve.position = Vector3(2.94,2.9,25.2)
	valve.rotation.z = PI/2
	root.add_child(valve)

func _dress_entry_room() -> void:
	for spot in [[Vector3(-3.5,0,31.6),0],[Vector3(-3.45,0,30.9),1],[Vector3(3.15,0,32.2),2]]:
		var drum := Props.barrel()
		drum.position = spot[0]
		drum.rotation.y = spot[1]*1.7
		add_child(drum)
		_collider_box(spot[0]+Vector3(0,.36,0),Vector3(.55,.72,.55))
	for spot in [[Vector3(-3.7,0,28.2),PI/2,5],[Vector3(-3.7,0,27.0),PI/2,13]]:
		var shelf := Props.shelf(spot[2])
		shelf.position = spot[0]
		shelf.rotation.y = spot[1]
		add_child(shelf)
		_collider_box(spot[0]+Vector3(0,.8,0),Vector3(.3,1.6,1.0))
	var cabinet := Props.filing_cabinet(false)
	cabinet.position = Vector3(3.3,0,28.6)
	cabinet.rotation.y = -PI/2
	add_child(cabinet)
	_collider_box(cabinet.position+Vector3(0,.35,0),Vector3(.55,.7,.52))
	for i in 7:
		var paper := Node3D.new()
		Props.sheet(paper,Vector2(.21,.29),Vector3.ZERO,i*2.1,"paper_file")
		paper.position = Vector3(-1.4+sin(i*3.7)*1.3,.008+i*.001,29.6+cos(i*2.3)*.8)
		add_child(paper)
	for spot in [[Vector3(-3.95,2.0,29.6),PI/2,"writing_names",1.5],[Vector3(3.62,1.7,30.6),-PI/2,"writing_knock",1.4]]:
		var mark := Props.decal(spot[2],Vector2(spot[3],spot[3]*.375))
		mark.position = spot[0]
		mark.rotation.y = spot[1]
		add_child(mark)
	for spot in [Vector3(-.3,2.95,29.4),Vector3(-.3,2.95,20.5),Vector3(-.3,2.95,7.0)]:
		var lamp := Props.hanging_lamp()
		lamp.position = spot+Vector3(0,.55,0)
		add_child(lamp)
		Props.bar(self,lamp.position,Vector3(spot.x,4.5,spot.z),.008,Props.iron())
		decor_refs.get_or_add("lamps",[]).append(lamp)

func _light(pos: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color(.65,.72,.78)
	light.light_energy = energy
	light.omni_range = reach
	add_child(light)

## Each file rests on a different piece of the archive: cabinet, drum, trolley.
func _record(id: String, floor_pos: Vector3, stand: Node3D, top: float) -> void:
	stand.position = floor_pos
	add_child(stand)
	_collider_box(floor_pos+Vector3(0,.35,0),Vector3(.7,.7,.65))
	var record := _interactable("archive_record",floor_pos+Vector3(0,.80,0),Vector3(.5,.2,.4))
	record.set_meta("note_id",id)
	var visual := Props.folder()
	visual.position.y = top-.80
	record.add_child(visual)
	_sign("BERKAS",floor_pos+Vector3(0,1.5,-.2),0,17,true)

func _door_latch(visual: MeshInstance3D, extra: Array, bounds: AABB, width_axis: int) -> Vector3:
	# Some source doors have a separate handle; others include it in the leaf mesh.
	if not extra.is_empty():
		var handle: MeshInstance3D = authored_map.get_node(extra[0])
		return (handle.global_transform*handle.get_aabb()).get_center()
	var depth_axis := 2 if width_axis == 0 else 0
	var candidates: Array[Vector3] = []
	for surface in visual.mesh.get_surface_count():
		var arrays := visual.mesh.surface_get_arrays(surface)
		for vertex in arrays[Mesh.ARRAY_VERTEX]:
			var point: Vector3 = visual.global_transform*vertex
			var middle_height := point.y > bounds.position.y+bounds.size.y*.30 and point.y < bounds.position.y+bounds.size.y*.70
			if middle_height and absf(point[depth_axis]-bounds.get_center()[depth_axis]) > bounds.size[depth_axis]*.30:
				candidates.append(point)
	assert(not candidates.is_empty(),"No handle geometry found for "+str(visual.name))
	candidates.sort_custom(func(a: Vector3,b: Vector3): return a[width_axis]<b[width_axis])
	return candidates[candidates.size()/2]

func _source_door(id: String, extra: Array, kind: String) -> StaticBody3D:
	var body: StaticBody3D = authored_map.get_node(id+"_Collision")
	var visual: MeshInstance3D = authored_map.get_node(id)
	var bounds: AABB = visual.global_transform*visual.get_aabb()
	var width_axis := 0 if bounds.size.x>bounds.size.z else 2
	var handle := _door_latch(visual,extra,bounds,width_axis)
	var hinge_position := bounds.get_center()
	hinge_position.y = bounds.position.y
	# The vertical hinge edge is opposite the latch, independent of map orientation.
	hinge_position[width_axis] = bounds.position[width_axis] if handle[width_axis]>bounds.get_center()[width_axis] else bounds.end[width_axis]
	var hinge := Node3D.new()
	hinge.name = id+"_Hinge"
	add_child(hinge)
	hinge.global_position = hinge_position
	visual.reparent(hinge,true)
	body.reparent(hinge,true)
	for name in extra:
		var part := authored_map.get_node_or_null(name)
		if part != null: part.reparent(hinge,true)
		var collider := authored_map.get_node_or_null(name+"_Collision")
		if collider != null: collider.queue_free()
	body.set_meta("kind",kind)
	body.set_meta("hinge",hinge)
	body.set_meta("leaf",visual)
	body.set_meta("leaf_center",bounds.get_center())
	body.set_meta("leaf_direction",(bounds.get_center()-hinge_position)*Vector3(1,0,1))
	body.set_meta("opened",false)
	body.set_meta("source_mesh",id)
	return body

func _service_stairs(path: Array) -> void:
	var a: Vector3 = path[0]
	var b: Vector3 = path[path.size()-1]
	var link := NavigationLink3D.new()
	link.start_position = a
	link.end_position = b
	link.bidirectional = true
	link.enabled = false
	link.set_navigation_map(navigation_map)
	add_child(link)
	service_links.append(link)
	var backwards := path.duplicate()
	backwards.reverse()
	for route in [path,backwards]:
		var from: Vector3 = route[0]
		var use := _interactable("service_ladder",from+Vector3(0,.9,0),Vector3(.7,.65,.4))
		use.collision_layer = 4
		use.set_meta("landing",route[route.size()-1])
		use.set_meta("route",route)
		_sign("TANGGA SERVIS",from+Vector3(.62,1.35,0),0,13)
		Props.bar(self,from+Vector3(.62,0,0),from+Vector3(.62,1.3,0),.018,Props.iron())
	add_child(Props.stairs(path.slice(1,path.size()-1)))

func _use_ladder(target: StaticBody3D) -> void:
	if not chapter.drained:
		hud.show_message("Kuras saluran sebelum menggunakan tangga servis.")
		return
	if player.position.distance_to(target.position-Vector3(0,.9,0)) > 2.4: return
	climbing = true
	climb_path = [player.position]
	var route: Array = target.get_meta("route")
	climb_path.append_array(route.slice(1))
	climb_to = target.get_meta("landing")+Vector3(0,.05,0)
	climb_path[climb_path.size()-1] = climb_to
	climb_yaw = player.rotation.y
	player.cancel_actions()
	player.input_enabled = false
	player.climbing = true
	player.velocity = Vector3.ZERO
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tween.tween_method(_climb_pose,0.0,1.0,1.75)
	tween.tween_callback(func():
		climbing = false
		player.climbing = false
		player.input_enabled = true
		player.velocity = Vector3.ZERO
		last_safe = climb_to)

## Walks the stair path at an even pace, bobbing once per tread.
func _climb_pose(t: float) -> void:
	var total := 0.0
	for i in climb_path.size()-1: total += climb_path[i].distance_to(climb_path[i+1])
	var walked := t*total
	for i in climb_path.size()-1:
		var from: Vector3 = climb_path[i]
		var to: Vector3 = climb_path[i+1]
		var length := from.distance_to(to)
		if walked <= length or i == climb_path.size()-2:
			var bob := absf(sin(t*total*PI/.3))*.03*sin(t*PI)
			player.position = from.lerp(to,clampf(walked/maxf(length,.001),0,1))+Vector3.UP*bob
			var tread := int(t*total/.45)
			if tread != climb_tread:
				climb_tread = tread
				Sounds.play_at(self,player.position,"metal_step",-3.0,randf_range(.92,1.08))
			var heading := Vector2(to.x-from.x,to.z-from.z)
			if heading.length() > .05:
				player.rotation.y = lerp_angle(climb_yaw,atan2(-heading.x,-heading.y),clampf(t*5.0,0,1))
			return
		walked -= length

func begin_game() -> void:
	super.begin_game()
	if climbing: player.input_enabled = false

func _toggle_pause() -> void:
	super._toggle_pause()
	if climbing: player.input_enabled = false

func _make_ghost() -> void:
	super._make_ghost()
	haunt_events = [
		{"at":Vector3(-.4,0,12),"done":false},
		{"at":Vector3(-8,0,0),"done":false},
		{"at":Vector3(-16,0,0),"done":false},
		{"at":Vector3(-.4,0,-10),"done":false,"power_return":true},
		{"at":Vector3(7,-1.2,-25),"done":false},
		{"at":Vector3(-12,-2.4,-34),"done":false},
		{"at":Vector3(-.4,0,23),"done":false,"all_notes":true}]
	var selected: Array[int] = director.plan()
	for i in haunt_events.size(): haunt_events[i]["enabled"] = i in selected

func _process(delta: float) -> void:
	super._process(delta)
	if not started or get_tree().paused: return
	if chapter.drain_remaining >= 0 and not chapter.drained:
		if chapter.advance(delta):
			for water in water_meshes: water.visible = false
			for link in service_links: link.enabled = true
			_save_progress()
			hud.show_message("Saluran surut. Pintu kolam dan tangga servis sudah bisa digunakan.")
	if not climbing and player.is_on_floor() and player.position.y > -3.2: last_safe = player.position
	if player.position.y < -6:
		player.position = last_safe+Vector3(0,.08,0)
		player.velocity = Vector3.ZERO
		hud.show_message("Kembali ke pijakan terakhir. Jalur itu tidak aman.")

func _target_description(target: StaticBody3D) -> String:
	match str(target.get_meta("kind")):
		"authored_door": return "Pintu terbuka" if target.get_meta("opened") else "Buka pintu"
		"pump_door": return "Buka pintu kolam" if chapter.drained else "Periksa pintu kolam"
		"archive_exit": return "Bawa daftar ke pintu pemeriksaan"
		"service_ladder": return "Gunakan tangga servis"
		"wheel": return "Ambil roda katup"
		"pump_install": return "Pasang roda katup"
		"valve": return "Putar " + ["pembuangan","sirkulasi","pengaman"][target.get_meta("index")]
		"archive_record": return "Baca dan catat berkas"
		"name_slot": return "Ganti nama • " + ArchiveChapter.ACTIONS[target.get_meta("index")]
		"register": return "Pulihkan daftar nama"
		"unsafe_route": return "Periksa pagar saluran"
	return super._target_description(target)

func _open_note(note: Array) -> void:
	hud.show_note(note[0],note[1])
	hud.note_panel.visible = true
	player.cancel_actions()
	player.input_enabled = false
	player.velocity = Vector3.ZERO
	hud.touch.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _open_source_door(door: StaticBody3D) -> void:
	if door.get_meta("opened"): return
	door.set_meta("opened",true)
	var hinge: Node3D = door.get_meta("hinge")
	var positive_swing := Vector3.UP.cross(door.get_meta("leaf_direction"))
	var towards_player: Vector3 = player.global_position-door.get_meta("leaf_center")
	var angle := -PI/2 if positive_swing.dot(towards_player)>0 else PI/2
	door.set_meta("open_angle",angle)
	Sounds.play_at(self,door.get_meta("leaf_center"),"door_open",-5.0,.9,40.0)
	haptics.play("door")
	create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP).tween_property(hinge,"rotation:y",angle,.4)

## Used by the scares: a door the player left open throws itself shut again.
func slam_source_door(door: StaticBody3D) -> void:
	if not door.get_meta("opened"): return
	door.set_meta("opened",false)
	door.set_meta("open_angle",0.0)
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tween.tween_property(door.get_meta("hinge"),"rotation:y",0.0,.14).set_ease(Tween.EASE_IN)
	tween.tween_callback(slam_impact.bind(door.get_meta("leaf_center"),"gate_slam"))
	_save_progress()

func _interact() -> void:
	if climbing or unconscious: return
	if not started or get_tree().paused or hud.note_panel.visible:
		super._interact()
		return
	var target := _find_target()
	if target == null: return
	match str(target.get_meta("kind")):
		"service_ladder":
			_use_ladder(target)
		"wheel":
			chapter.take_wheel()
			Sounds.play_at(self,target.global_position,"clank",-4.0,1.5)
			target.queue_free()
			hud.show_message("Roda ditemukan. Kembali ke panel pompa di ruangan masuk.")
		"pump_install":
			hud.show_message(chapter.mount_pump())
			Sounds.play_at(self,target.global_position,"valve" if chapter.pump_mounted else "door_locked",0.0)
			mounted_wheel.visible = chapter.pump_mounted
		"valve":
			var i: int = target.get_meta("index")
			hud.show_message(chapter.turn_valve(i))
			Sounds.play_at(self,target.global_position,"valve",0.0,[1.0,1.12,.9][i])
			if chapter.drain_remaining > 0:
				Sounds.play_at(self,target.global_position,"pump",4.0)
				Sounds.play_at(self,Vector3(-.4,-1,-16),"drain",6.0,1.0,70.0)
			for handle in valve_handles: handle.rotation.x = 0
			for n in chapter.pump_progress: valve_handles[ArchiveChapter.PUMP_ORDER[n]].rotation.x = PI/3
		"pump_door":
			if chapter.drained: _open_source_door(target)
			else:
				Sounds.play_at(self,target.global_position,"door_locked",2.0,.8)
				hud.show_message("Saluran masih penuh. Perbaiki pompa di ruangan masuk.")
		"authored_door": _open_source_door(target)
		"archive_record": _open_note(chapter.read_note(target.get_meta("note_id")))
		"name_slot":
			var i: int = target.get_meta("index")
			var message: String = chapter.cycle_name(i)
			Sounds.play_at(self,target.global_position,"dial",0.0,.8)
			if chapter.placements[i] >= 0: name_labels[i].text = ArchiveChapter.NAMES[chapter.placements[i]]
			hud.show_message(message)
		"register":
			hud.show_message(chapter.restore_register())
			if chapter.restored: _open_note(chapter.read_note("restored"))
		"archive_exit":
			if chapter.restored: _finish_chapter()
			else: hud.show_message("Bawa daftar asli yang telah dipulihkan dari meja pencatatan.")
		"unsafe_route": hud.show_message("Akses saluran dalam ditutup. Roda cadangan ada sebelum pagar.")
		_: super._interact()

	_save_progress()

func _start_haunt(variant: int = 0) -> void:
	super._start_haunt(variant)
	if ghost_elapsed >= 0:
		var floor_point := NavigationServer3D.map_get_closest_point(navigation_map,ghost.position)
		if floor_point.distance_to(ghost.position) < 3:
			ghost.position = floor_point+Vector3(0,1.25 if variant==5 else 0,0)
			player.audio.ghost_player.global_position = floor_point+Vector3(0,1.1,0)

## The basement has steps and ledges; keep the body on whatever floor is below.
func _ground_ghost() -> void:
	if active_ghost == 5: return
	var query := PhysicsRayQueryParameters3D.create(ghost.position+Vector3(0,.7,0),ghost.position-Vector3(0,.8,0))
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var floor: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if floor: ghost.position.y = floor.position.y

func _next_chapter_scene() -> String:
	return ""

func _finish_chapter() -> void:
	_show_chapter_ending("Chapter 2 selesai", "Darma. Ari. Mira. Nama mereka kembali tercatat.\nMereka berbeda keyakinan dan tetap memilih saling melindungi.\n\nWaktu bermain %d:%02d" % [int(chapter_time)/60,int(chapter_time)%60], "ULANGI CHAPTER 2")

func _exit_tree() -> void:
	if navigation_map.is_valid(): NavigationServer3D.free_rid(navigation_map)

func _chapter_number() -> int:
	return 2

func _default_spawn() -> Vector3:
	return START

func _world_save_data() -> Dictionary:
	var data:=super._world_save_data()
	var doors: Dictionary = {}
	for node in get_children():
		if node is Node3D:
			for child in node.get_children():
				if child is StaticBody3D and child.has_meta("hinge"):
					doors[child.get_meta("source_mesh")]=float(child.get_meta("open_angle",0))
	data["doors"]=doors
	return data

func _restore_world(data: Dictionary) -> void:
	super._restore_world(data)
	last_safe=player.position
	if chapter.has_wheel: wheel_pickup.queue_free()
	mounted_wheel.visible=chapter.pump_mounted
	for n in chapter.pump_progress: valve_handles[ArchiveChapter.PUMP_ORDER[n]].rotation.x=PI/3
	for water in water_meshes: water.visible=not chapter.drained
	for link in service_links: link.enabled=chapter.drained
	for i in 3:
		name_labels[i].text=ArchiveChapter.NAMES[chapter.placements[i]] if chapter.placements[i]>=0 else "—"
	for node in get_children():
		if node is Node3D:
			for child in node.get_children():
				if child is StaticBody3D and child.has_meta("hinge"):
					var angle: float=data.doors.get(child.get_meta("source_mesh"),0)
					node.rotation.y=angle
					child.set_meta("opened",not is_zero_approx(angle))
					child.set_meta("open_angle",angle)
