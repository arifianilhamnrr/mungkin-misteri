extends SceneTree
## Records which parts of the authored map can be seen from anywhere the player can stand.
## Needs the unsplit map and a list of standing points; run several parts in parallel:
##   godot --path . --script tools/record_visible_map.gd -- <part> <parts> <out.json> <standing.json>
const DOORS:=["Object_252","Object_250","Object_254","Object_241","Object_243","Object_246","Object_248"]
const V:=1.5
func _initialize(): call_deferred("_run")
func _run():
	var a:=OS.get_cmdline_user_args(); var part:=int(a[0]); var parts:=int(a[1]); var out: String=a[2]
	var N:=320; root.size=Vector2i(N,N); root.msaa_3d=Viewport.MSAA_DISABLED
	var env:=Environment.new(); env.background_mode=Environment.BG_COLOR; env.background_color=Color.BLACK; env.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	var we:=WorldEnvironment.new(); we.environment=env; root.add_child(we)
	var map=load("res://assets/runtime/blood_pool.scn").instantiate()
	var sh:=Shader.new(); sh.code="shader_type spatial; render_mode unshaded,cull_disabled,fog_disabled; void fragment(){ vec3 c=COLOR.rgb; ALBEDO=COLOR.rgb; }"
	var mat:=ShaderMaterial.new(); mat.shader=sh
	var ids:={}; var names:=[]; var tris:=0
	for m in map.get_children():
		if not m is MeshInstance3D or str(m.name) in DOORS: continue
		var opaque:=true
		for s in m.mesh.get_surface_count(): if m.get_active_material(s).transparency!=0: opaque=false
		if not opaque: continue
		var vs:=PackedVector3Array(); var cs:=PackedColorArray()
		for s in m.mesh.get_surface_count():
			var arr=m.mesh.surface_get_arrays(s); var v: PackedVector3Array=m.transform*(arr[0] as PackedVector3Array); var ix: PackedInt32Array=arr[Mesh.ARRAY_INDEX]
			for i in range(0,ix.size(),3):
				var c: Vector3=(v[ix[i]]+v[ix[i+1]]+v[ix[i+2]])/3.0/V; var k:="%s|%d|%d|%d"%[m.name,floori(c.x),floori(c.y),floori(c.z)]
				if not ids.has(k): ids[k]=names.size()+1; names.append(k)
				var n: int=ids[k]; var col:=Color8(64+(n&31)*6,64+((n>>5)&31)*6,64+((n>>10)&31)*6); tris+=1
				for j in 3: vs.append(v[ix[i+j]]); cs.append(col)
		var arrays:=[]; arrays.resize(Mesh.ARRAY_MAX); arrays[0]=vs; arrays[Mesh.ARRAY_COLOR]=cs
		var am:=ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var mi:=MeshInstance3D.new(); mi.mesh=am; mi.material_override=mat; root.add_child(mi)
	map.free()
	var cam:=Camera3D.new(); cam.fov=92; cam.near=.04; cam.far=140; root.add_child(cam); cam.current=true
	var pts:=[]; var seen:={}
	for l in JSON.parse_string(FileAccess.get_file_as_string(a[3])):
		for p in l:
			var k:=Vector3i(roundi(p[0]/1.1),roundi(p[1]),roundi(p[2]/1.1))
			if not seen.has(k): seen[k]=1; pts.append(Vector3(p[0],p[1]+1.61,p[2]))
	var hit:={}; var bad:=0; var t:=Time.get_ticks_msec()
	for i in range(part,pts.size(),parts):
		cam.position=pts[i]
		for r in [Vector3(0,0,0),Vector3(0,PI/2,0),Vector3(0,PI,0),Vector3(0,-PI/2,0),Vector3(PI/2,0,0),Vector3(-PI/2,0,0)]:
			cam.rotation=r; await process_frame; await RenderingServer.frame_post_draw
			var d:=root.get_texture().get_image(); d.convert(Image.FORMAT_RGB8); var b:=d.get_data(); var last:=-1
			for q in range(0,b.size(),3):
				var raw:=b[q]|(b[q+1]<<8)|(b[q+2]<<16)
				if raw==last: continue
				last=raw
				if raw==0: continue
				var n:=0
				for c in 3:
					var level:=(b[q+c]-64)/6.0
					if absf(level-roundf(level))>.34: bad+=1
					n|=roundi(level)<<(5*c)
				if n<1 or n>names.size(): bad+=1
				else: hit[n]=1
		if Time.get_ticks_msec()-t>900000: print("timeout at ",i); break
	var res:=[]; for n in hit: res.append(names[n-1])
	var f:=FileAccess.open(out,FileAccess.WRITE); f.store_string(JSON.stringify(res))
	print("PVS part ",part," points ",pts.size()," tris ",tris," clusters ",names.size()," seen ",res.size()," bad ",bad," s ",(Time.get_ticks_msec()-t)/1000); quit()
