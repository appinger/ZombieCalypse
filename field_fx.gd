extends "res://geometry.gd"
## Salvage landmarks have the same anchors as the blocked cells in the grid.
## Instanced debris and bolts replay from their simulation timestamps.
const Flight=preload("res://colony/flight.gd")
var terrain
var markers:=[]
var streaks:MultiMesh
var flecks:MultiMesh
var timber
var village_art
var dressing
var echoes
var wildlife
var lids:={}
var supplies:={}
var preview_heights:=[]

func _init(parent,library,land,snapshot):
	super(parent,library,57)
	terrain=land
	if "defs" in land.root and land.root.defs.has("valley"):
		dressing=preload("res://valley_dressing.gd").new(parent,library,153)
		dressing.build(land.root.defs.valley,land)
		echoes=preload("res://valley_echoes.gd").new(parent,library,735)
		echoes.build(land.root.defs.valley,land)
		wildlife=preload("res://valley_life.gd").new(parent,library,land,dressing.perches,land.root.defs.valley.caches)
		for j in 4:
			wildlife.roosts[j].node.reparent(dressing.bridge if j<2 else dressing.ferry,false)
	village_art=preload("res://valley_buildings.gd").new(parent,library,214)
	var wrecks=preload("res://wreck_art.gd").new(parent,library,78)
	wrecks.batches=batches
	wrecks.triangles=triangles
	for cache in snapshot.caches:
		var center:=Vector3(cache.pos.x,land.height(cache.pos.x,cache.pos.y),cache.pos.y)
		at(center,[.13,-.23,-.09,.17][cache.id%4])
		var marker_height:=1.86
		if cache.has("theme"):
			village_art.make(cache,center.y)
			marker_height=4.34 if cache.theme not in ["school","watch"] else 5.96
		elif cache.kind=="crates":
			var pile:=Node3D.new()
			parent.add_child(pile)
			pile.transform=pivot
			var cargo=preload("res://geometry.gd").new(pile,library,581+cache.id)
			_dump(cargo)
			cargo.flush()
			supplies[cache.id]=pile
			# A broken pallet still identifies the blocked ground after collection.
			for plank in 6:
				box(Vector3(0,.045,plank*.33-.84),Vector3(2.6,.083,.26),"604936","planks")
		else:
			lids[cache.id]=wrecks.make(cache.kind,pivot)
			marker_height=2.53
		preview_heights.append(marker_height+center.y)
		for j in 52:
			var a:=rand(0.,TAU)
			var p:=Vector3(cos(a)*rand(1.37,2.4),.035,sin(a)*rand(.91,1.66))
			if j%4==0:
				ball(p,Vector3(.34,.21,.33),"5b632b","bush")
			else:
				box(p,Vector3(rand(.057,.25),.053,rand(.079,.28)),pick(["65584b","78492b","8a876d","676948"]),"steel",Vector3(.15,a,.12))
		var marker:=Node3D.new()
		parent.add_child(marker)
		marker.position=center+Vector3(0,marker_height,0)
		var pin=preload("res://geometry.gd").new(marker,library,818)
		if cache.has("artifact"):
			pin.box(Vector3.ZERO,Vector3(.322,.391,.089),"493b28")
			pin.box(Vector3(.02,0,.047),Vector3(.277,.34,.029),"c78333","glow")
			pin.box(Vector3(-.106,0,.069),Vector3(.023,.335,.016),"473728")
			pin.box(Vector3(.024,.031,.067),Vector3(.152,.163,.018),"604630")
			pin.box(Vector3(.024,.031,.082),Vector3(.111,.039,.008),"e9bf73","glow")
			pin.box(Vector3(.023,-.192,.001),Vector3(.286,.023,.058),"d3c09d","glow")
		else:
			pin.box(Vector3.ZERO,Vector3(.213,.213,.067),"bc8b46","glow",Vector3(0,0,PI*.25))
			pin.box(Vector3(0,0,.042),Vector3(.129,.129,.033),"3a3831","matte",Vector3(0,0,PI*.25))
		pin.flush()
		for child in marker.get_children():
			child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		markers.append(marker)
	at()
	flush()
	streaks=_batch(primitives.box,32,"glow")
	flecks=_batch(primitives.ball,224,"matte")
	timber=preload("res://timber_feedback.gd").new(_batch(primitives.box,512,"planks"),_batch(primitives.ball,96,"matte"),land)

func _batch(mesh:Mesh,count:int,kind:String)->MultiMesh:
	var m:=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.use_colors=true
	m.mesh=mesh
	m.instance_count=count
	m.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.multimesh=m
	node.material_override=materials[kind]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	return m

func _dump(cargo):
	for i in 5:
		var p:=Vector3((i%3-1)*.84,.365+(i/3)*.74,(i%2-.5)*.51)
		cargo.box(p,Vector3(.81,.72,.91),"805635","planks")
		for s in [-1,1]:
			cargo.box(p+Vector3(s*.272,0,0),Vector3(.071,.737,.933),"445447","steel")
			cargo.box(p+Vector3(0,s*.276,.47),Vector3(.799,.075,.05),"b68955","planks")
		cargo.box(p+Vector3(0,.01,.46),Vector3(.29,.22,.036),"d8c090")
	for s in [-1,1]:
		var p:=Vector3(s*1.04,.47,-.92)
		cargo.post(p,.323,.96,"893920","steel")
		for y in [-.32,0.,.32]: cargo.post(p+Vector3.UP*y,.33,.041,"705951","steel")

func draw(s:Dictionary,events:Array,time:float,alpha:float,people=null):
	timber.draw(s,events,time)
	if dressing:
		dressing.clear_piers(s.get("buildings",[]))
		dressing.animate(time)
		echoes.update(time,terrain.root.night)
		dressing.view(terrain.root.cam.position,terrain.root.focus)
		wildlife.update(time,terrain.root.night,s.people)
	village_art.update_view(s)
	for id in supplies: supplies[id].visible=not s.caches[id].empty
	for id in lids:
		var open_angle:=-1.42 if s.caches[id].kind=="truck" else 1.24
		lids[id].rotation.z=open_angle if s.caches[id].empty else 0.
	for j in markers.size():
		var marker:Node3D=markers[j]
		marker.visible=not s.caches[j].empty
		if dressing:
			marker.basis=terrain.root.cam.basis*Basis(Vector3.BACK,.08*sin(.9*time+j))
		else: marker.rotation.y=time*2.7
		var hidden:bool=village_art.fronts.has(j) and not village_art.fronts[j].visible
		marker.position.y=(1.58 if hidden else preview_heights[j])+.13*sin(2.4*time+j)
	var count:=0
	for shot in s.shots:
		var color:=Color("75e4eb") if shot.gear==2 else Color("f5c074")
		streaks.set_instance_transform(count,shot_transform(shot,s.tick,s.gravity,alpha,people))
		streaks.set_instance_color(count,color.srgb_to_linear())
		count+=1
	streaks.visible_instance_count=count
	count=0
	for e in events:
		if e.type not in ["fall","thud","hurt","axe","breach","splash","build","craft"]: continue
		var age:=time-float(e.tick)*.05
		if age<-.00001 or age>.85: continue
		age=maxf(0.,age)
		var p:=Vector3(e.pos.x,terrain.height(e.pos.x,e.pos.y)+.84,e.pos.y)
		if e.type in ["thud","fall","hurt"]: p.y+=.31
		if e.type=="axe": p+=Vector3(-1.63,0,1.72)
		if e.type=="splash": p+=Vector3(-13.33,-1.34,0.)
		var color:=Color("99d1d1") if e.type=="splash" else Color("d7a259" if e.type in ["axe","craft","build"] else "995e36")
		if e.type=="thud": color=Color("efd194")
		if e.type in ["fall","hurt"]: color=Color("88432c")
		for j in 10:
			if count>=flecks.instance_count: break
			var a:=j*2.4+float(e.tick)
			var q:=p+Vector3(cos(a)*1.47,1.1+sin(a*2.)*1.3,sin(a)*1.47)*age
			q.y-=4.905*age*age
			var floor_y:float=terrain.height(q.x,q.z)+.018
			if q.y<floor_y:
				q.y=floor_y+minf(.084,(floor_y-q.y)*.17)*(1.-age/.85)
			var basis:=Basis(Vector3.RIGHT,8.*age+a).scaled_local(Vector3(.066,.107,.041)*(1.-age/.85))
			flecks.set_instance_transform(count,Transform3D(basis,q))
			flecks.set_instance_color(count,color.srgb_to_linear())
			count+=1
	flecks.visible_instance_count=count

static func shot_transform(shot:Dictionary,tick:int,gravity:int,alpha:float,people=null)->Transform3D:
	var age:int=tick-1-shot.start
	var p:=Vector3(Flight.point(shot,age,gravity))*.001
	var q:=Vector3(Flight.point(shot,age+1,gravity))*.001
	var facing:=Basis(Quaternion(Vector3.BACK,(q-p).normalized()))
	var center:=p.lerp(q,alpha)
	# Only blend the first few frames away from the raised hand. Meet the
	# exact collision curve again by tick two, even on a one-tick flight.
	var blend_time:=minf(2.,float(shot.duration))
	if people!=null and age+alpha<blend_time:
		var offset:Vector3=people.shot_socket(shot)-Vector3(shot.origin)*.001
		center+=offset*(1.-smoothstep(0.,blend_time,age+alpha))
	return Transform3D(facing.scaled_local(Vector3(.042,.042,.85)),center)
