extends "res://geometry.gd"
## World dressing is driven from the same rectangles as navigation. Tall,
## occluding objects stay on blocked land or beyond the playable perimeter.
var land
var ridges:=[]
var perches:=[]
var bridge:=Node3D.new()
var ferry:=Node3D.new()
var pier_count:=-1
var mills:=[]
var mists:=[]
var _bounds:Dictionary={}
var _wide:=false
var _walls:=[]
var _posts:=[]

func build(data:Dictionary,terrain):
	land=terrain
	_bounds=data.get("bounds",{})
	_wide=_bounds.get("max_z",30)>50
	if _wide:
		var stone:=ShaderMaterial.new()
		stone.shader=preload("res://valley_basalt.gdshader")
		stone.set_shader_parameter("grain",materials.ground.get_shader_parameter("grain"))
		materials["basalt"]=stone
	var centers:={}
	for village in data.villages:
		var center:=_place(village.point)
		centers[village.name.to_upper()]=Vector2(center.x,center.z)
		var mist:=FogVolume.new()
		mist.position=center+Vector3.UP*.52
		mist.size=Vector3(village.radius*2.08,4.8,village.radius*2.)
		mist.shape=RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var m:=FogMaterial.new()
		m.density=.165
		m.albedo=Color("405261")
		m.edge_fade=1.28
		mist.material=m
		root.add_child(mist)
		mists.append({"volume":mist,"center":mist.position})
	for area in data.blocked:
		var origin:=_place(area.point)
		var extent:=Vector2(area.extent[0]+.43,area.extent[1]+.43)
		at(origin)
		if area.kind=="house":
			_ruin(area.theme,extent)
			brush(extent)
	flush()
	for area in data.blocked:
		if area.kind=="rock":
			var place:=_place(area.point)
			var radius:=Vector2(area.extent[0]+.39,area.extent[1]+.39)
			_peak(place,radius,area.height)
			if not _bounds.is_empty():
				var wall:Dictionary=ridges.back()
				if _wide and area.height<2.:
					var canopy:float=land.grove(wall.node,place,radius)
					wall.box.size.y=maxf(wall.box.size.y,canopy)
				_walls.append(wall)
				if not _wide: _scree(place,radius)
	# Continue each crag beyond the navigable face, in the unplayable hills.
	var skyline:=[[16,-35,7,5,10.6],[23,-36,3.8,5.9,5.9],[8,37,8.5,6.6,8.1],[12,39,4.1,5.2,12.9],[43,-5,5.5,6.7,8.4],[47,-8,6.5,6.2,11.3]]
	if not _bounds.is_empty():
		for row in skyline:
			if row[0]>37.: row[0]=maxf(row[0]+_bounds.max_x-37.,_bounds.max_x+row[2]+.83)
			elif row[1]<0.: row[1]=minf(row[1]+_bounds.min_z+30.,_bounds.min_z-row[3]-.83)
			else: row[1]=maxf(row[1]+_bounds.max_z-30.,_bounds.max_z+row[3]+.83)
	for row in skyline:
		_peak(_place(row),Vector2(row[2],row[3]),row[4])
	# Keep all obstacle footprints in the terrain batch. A cutaway must
	# hide only the canopy and rock above it, never a neighbouring ledge.
	if _wide:
		for wall in _walls:
			_scree(wall.base,wall.radius)
	for road in data.roads:
		if road.surface=="asphalt":
			_kerb(road,centers)
	# A broken electricity span starts at the transformer and trails north.
	var north:float=_bounds.get("min_z",-30.)
	if not _wide:
		_wire([Vector2(35.32,-18.3),Vector2(35.44,-23.18),Vector2(36.8,north-2.6),Vector2(38.1,north-10.3)])
		_wire([Vector2(-11.82,-25.1),Vector2(-12.2,north-4.),Vector2(-13,north-12.)])
	var signs:={"MÜHLENAU":Vector2(-8.73,-.61),"STEINRIED":Vector2(3.74,-1.67),"HOHENFELD":Vector2(-3.56,-7.62)}
	if _wide:
		# Place warnings at the approach roads instead of on the ruined facades.
		signs={"MÜHLENAU":Vector2(-4.65,7.8),"STEINRIED":Vector2(-8.55,.18),"HOHENFELD":Vector2(-3.78,-8.44)}
		flush()
	for title in signs:
		if not centers.has(title): continue
		var stop:Vector2=centers[title]+signs[title]
		if _wide:
			var post_group:=Node3D.new()
			root.add_child(post_group)
			_posts.append({"node":post_group,"position":stop})
			root=post_group
		at(_place([stop.x,stop.y]),-.208)
		_sign(title)
		if not _bounds.is_empty(): _warning()
		if _wide:
			flush()
			root=root.get_parent()
	if not _bounds.is_empty(): _bent_rail()
	flush()
	var main:=root
	main.add_child(bridge)
	main.add_child(ferry)
	root=bridge
	_bridge()
	flush()
	root=ferry
	_ferry()
	flush()
	root=main
	# The first four bird perches are parented to the bridge and ferry.
	# Append the utility spans only after those anchors are in place.
	if _wide:
		var works:Vector2=centers["STEINRIED"]
		var mill:Vector2=centers["MÜHLENAU"]
		_wire([works+Vector2(6.32,2.7),works+Vector2(6.44,-2.18),Vector2(works.x+7.8,north-2.6),Vector2(works.x+9.1,north-10.3)])
		_wire([mill+Vector2(-11.82,-1.1),Vector2(-12.2,north-4.),Vector2(-13,north-12.)])
	_orchard()
	# Fences follow remnants of courtyards rather than covering open cells.
	for row in data.caches:
		at(_place(row.point))
		_border()
		if row.theme=="school": _stop()
		elif row.theme=="inn": _beer_garden()
		elif row.theme=="clinic": _stretcher()
	flush()

func clear_piers(sites:Array):
	# Fisheries extend well beyond their on-land cell bounds. When one
	# replaces the derelict quay clear the old timbers and their perches.
	if pier_count==sites.size(): return
	pier_count=sites.size()
	bridge.visible=true
	ferry.visible=true
	for item in _posts: item.node.visible=true
	for site in sites:
		for item in _posts:
			var offset:Vector2=(item.position-Vector2(site.pos)).abs()
			if offset.x<.5*site.get("w",6)+1.2 and offset.y<.5*site.get("d",6)+.82:
				item.node.visible=false
		if site.kind!="fishery": continue
		if absf(site.pos.y+21.35)<3.22: bridge.visible=false
		if absf(site.pos.y-19.)<3.41: ferry.visible=false

func animate(time:float):
	for mill in mills:
		mill.rotation.z=.085*sin(time*.78)+.037*sin(time*1.43+.4)
	for i in mists.size():
		var fog:Dictionary=mists[i]
		fog.volume.position=fog.center+Vector3(1.02*sin(time*.099+i),.29*sin(time*.23+i),.49*cos(time*.14+i))

func _place(point:Array)->Vector3:
	return Vector3(point[0],land.height(point[0],point[1]),point[1])

func _bridge():
	# Collapsed river crossing beyond the western build boundary.
	at(Vector3(-13.83,.012,-21.35),-.046)
	for side in [-1.,1.]:
		for i in range(3):
			var z:float=side*(.35+.68*i)
			var length:=rand(5.33,6.83)
			box(Vector3(-length*.5,-.126,z),Vector3(length,.315,.685),"656359")
			box(Vector3(-length+.17,-.287,z),Vector3(.899,.468,.614),"51514d","matte",Vector3(.105,.029,.326))
			box(Vector3(-length*.5,-.398,z),Vector3(length+.984,.34,.23),"654436","steel")
			box(Vector3(-15.,-.19,z),Vector3(10.,.442,.682),"595850")
		for i in 6:
			var x:float=-i*.893
			box(Vector3(x,.356,side*1.882),Vector3(.092,.89,.091),"675a49","steel",Vector3(.11*side,0,.03*i))
			box(Vector3(x,.697,side*1.936),Vector3(.099,.093,.106),"bf9b62")
			if side>0. and i in [1,3]: perches.append(pivot*Vector3(x,.747,side*1.936))
		beam(Vector3(-.017,.572,side*1.91),Vector3(-4.3,.584,side*1.97),.157,.08,"7c6654","steel")
		beam(Vector3(-4.3,.584,side*1.97),Vector3(-6.07,-.24,side*2.22),.157,.08,"734836","steel")
		beam(Vector3(-10.,.529,side*1.942),Vector3(-18.9,.529,side*1.93),.167,.08,"634331","steel")
		for i in 7:
			box(Vector3(-10.-i*1.412,.324,side*1.892),Vector3(.092,.89,.091),"6d5542","steel")
	for x in [-3.6,-7.2,-11.8,-15.4]:
		box(Vector3(x,-.936,0.),Vector3(1.032,1.574,3.682),"514d47")
		box(Vector3(x,-.426,0.),Vector3(1.371,.36,4.24),"6b6857")
	for i in 2:
		box(Vector3(-1.23-i*2.75,.039,.037),Vector3(1.68,.016,.167),"b8ae86")
	# A bent chevron sign warns of the crumbled crossing.
	for i in [-1.,1.]:
		box(Vector3(-2.764,.53,i*1.094),Vector3(.123,1.011,.166),"725037","planks")
	box(Vector3(-2.68,.927,0.),Vector3(.17,.347,2.883),"ede2b8","planks")
	for i in 7:
		box(Vector3(-2.582,.926,(i-3)*.417),Vector3(.047,.399,.18),"953e2b","steel",Vector3(-.56,0,0))

func _ferry():
	at(Vector3(-14.,.041,19.01),-.09)
	for j in 17:
		var y:float=-maxf(0.,j-8.)*.057
		box(Vector3(-j*.303,y,0),Vector3(.296,.138,3.09+rand(-.22,.13)),Color("855935")*rand(.66,1.12),"planks")
	for s in [-1.,1.]:
		for i in 3:
			var p:=Vector3(-i*1.672,-.67,s*1.471)
			post(p,.118,2.66,"5a3d2c","planks")
			post(p+Vector3.UP*1.237,.135,.087,"675345","steel")
			if s>0. and i<2: perches.append(pivot*(p+Vector3.UP*1.33))
		bar(Vector3(-.2,.416,s*1.453),Vector3(-3.43,.433,s*1.473),.045,"634b38","planks")
	for j in 4:
		var p:=Vector3(-1.35-j*.311,.314,.94)
		box(p,Vector3(.342,.477,.44),"5a402a","planks",Vector3(.08,j*.19,.01))
		box(p+Vector3.UP*.244,Vector3(.372,.043,.461),"9d7649","planks")

func _orchard():
	# Crooked hedgerows and winter trees follow the old farm boundaries.
	for row in [[-12.61,-28.3],[-6.3,-31.2],[-3.61,-31.7],[-2.2,-32.6],[3.5,-31.3],[7.3,-33.5],[30.4,-32.4],[37.56,-24.5],[37.81,-18.],[39.34,-15.3],[38.1,14.61],[38.74,16.3],[39.8,22.7],[29.,31.8],[36.,32.6],[35.2,33.91]]:
		if not _bounds.is_empty():
			# Retain the former farms at the forest edge without planting
			# decorative trunks on the newly walkable strips.
			if _wide and row[0]<-12.: row[1]=_bounds.min_z-1.9
			elif row[0]>37.: row[0]=maxf(_bounds.max_x+1.68,row[0]+_bounds.max_x-37.)
			elif row[1]<-30.: row[1]=minf(_bounds.min_z-1.68,row[1]+_bounds.min_z+30.)
			elif row[1]>30.: row[1]=maxf(_bounds.max_z+1.68,row[1]+_bounds.max_z-30.)
		at(_place(row))
		var h:=rand(3.28,5.92)
		_dead_tree(Vector3.ZERO,h)
		for i in 11:
			var p:=Vector3(cos(i*2.399),0,sin(i*2.399))
			if i%2==0:
				var tip:=p*rand(.46,.79)+Vector3.UP*h*rand(.63,.91)
				var radius:=rand(.57,.98)
				var shade:=Color(pick(["4c4a26","43493b","494940","656149"]))
				if _wide:
					_crown(tip,p,radius,shade)
				else:
					ball(tip,Vector3(1.6,1.19,1.36)*radius,shade,"leaves")
			ball(p*rand(.24,1.46)+Vector3.UP*.221,Vector3(.856,.716,.873),pick(["535732","444630","485236"]),"bush")

func _crown(tip:Vector3,direction:Vector3,radius:float,shade:Color):
	# Broken boughs and sparse leaf clusters outline the old orchard against
	# the mountain. Reuse the same leaf surface for all sixteen trees.
	var crosswise:=direction.cross(Vector3.UP)
	var elbow:=tip-direction*.37-Vector3.UP*.52
	beam(Vector3.UP*(tip.y*.53),elbow,.085,.081,"493828","planks")
	beam(elbow,tip,.059,.046,"57483c","planks")
	for s in [-1.,1.]:
		beam(elbow,tip+crosswise*s*.44+direction*.22,.033,.036,"604932","planks")
	var saved:=rng.state
	for k in 6:
		var a:=k*2.399
		var shoot:=(crosswise*sin(a)+direction*cos(a))
		var anchor:=tip+shoot*radius*.54+Vector3.UP*rand(-.18,.31)
		var peak:=anchor+Vector3.UP*radius*rand(.34,.79)
		var previous:=anchor+direction*.54*radius
		for i in range(1,8):
			var theta:=i*TAU/7.
			var edge:=anchor+(direction*cos(theta)+crosswise*sin(theta))*rand(.35,.68)*radius+Vector3.UP*rand(-.34,.12)
			var point:=(previous+edge)*.5+shoot*rand(.074,.21)-Vector3.UP*rand(.081,.32)
			face(peak,previous,edge,shade*rand(.83,1.39),"leaves")
			face(previous,point,edge,shade*rand(.6,.95),"leaves")
			previous=edge
	rng.state=saved

func _stop():
	# The enamel school-bus stop survives just at the edge of the porch.
	var p:=Vector3(1.35,0,1.401)
	bar(p,p+Vector3(.088,2.07,.044),.037,"777564","steel")
	var mid:=p+Vector3(.088,1.886,.086)
	bar(mid,mid+Vector3.BACK*.077,.223,"325443")
	bar(mid+Vector3.BACK*.083,mid+Vector3.BACK*.094,.191,"d9ac4b")
	for s in [-1.,1.]:
		box(mid+Vector3(s*.066,0,.103),Vector3(.043,.223,.021),"264632")
	box(mid+Vector3(0,0,.103),Vector3(.156,.037,.021),"264632")
	box(p+Vector3(.061,1.37,.103),Vector3(.259,.376,.05),"bcb599")
	for i in 5: box(p+Vector3(.061,1.493-i*.05,.136),Vector3(.201,.019,.016),"454337")

func _beer_garden():
	var p:=Vector3(-1.02,.08,1.552)
	post(p+Vector3.UP*.34,.238,.637,"6d4029","planks")
	for j in [.07,.31,.566]:
		post(p+Vector3.UP*j,.25,.032,"4a4841","steel")
	for j in 2:
		var spot:=p+Vector3(-.09+j*.16,.733,.055)
		post(spot,.047,.162,"384333","glass")
		post(spot+Vector3.UP*.107,.023,.067,"394a38","glass")

func _stretcher():
	var p:=Vector3(1.087,.42,1.681)
	box(p,Vector3(.54,.154,1.183),"726c56","canvas",Vector3(.09,.022,0))
	for side in [-1.,1.]:
		for dir in [-1.,1.]:
			var base:=p+Vector3(side*.22,-.352,dir*.54)
			bar(base-Vector3.RIGHT*.026,base+Vector3.RIGHT*.032,.104,"39352c")
			beam(base,p+Vector3(side*.221,0,-dir*.558),.044,.044,"a69984","steel")
		bar(p+Vector3(side*.261,.057,.674),p+Vector3(side*.261,.057,-.657),.024,"9b927f","steel")

func _ruin(theme:String,r:Vector2):
	var wide:=r.x-.28
	var deep:=r.y-.24
	var h:=rand(1.48,2.52)
	var paint:=Color(pick(["504c44","575953","7a6653","706553"]))
	box(Vector3(0,.085,0),Vector3(wide*2.,.263,deep*2.),"514b45")
	box(Vector3(0,h*.5,-deep),Vector3(wide*2.,h,.184),paint)
	for side in [-1,1]:
		var d:=float(side)
		box(Vector3(wide*d,h*.5,0),Vector3(.171,h,deep*2.),paint*.86)
		for y in range(3):
			box(Vector3(wide*d,h+y*.127,rand(-.66,.25)*deep),Vector3(.186,.129,(1.-y*.216)*deep),"6a493c")
		var n:=int((wide-.56)/.15)
		for board in range(n):
			var size:=rand(.61,1.05)*h
			if board==n-2: size*=.49
			box(Vector3(d*(.572+board*.15),size*.5,deep),Vector3(.142,size,.109),Color("66513f")*rand(.55,1.08),"planks")
		for z in [-deep,0.,deep]:
			var peak:=h+(1.14 if z<deep else .31)
			beam(Vector3(d*wide,h,z),Vector3(0,peak,z),.126,.132,"342e2a","planks")
		for i in 8:
			var u:float=(i+.5)/8.
			if u>.54 and d>0: continue
			var eave:=Vector3(d*(wide+.142),h+.038,(u*2.-1)*deep)
			var tip:=Vector3(0,h+1.219-maxf(u-.5,0.)*1.58,eave.z)
			if i==4: tip=tip.lerp(eave,.39)
			beam(eave,tip,.086,deep*.246,Color("524638")*rand(.73,1.14),"steel")
		box(Vector3(d*.506,h*.5,deep+.014),Vector3(.123,h,.123),"3d3228","planks")
	for i in 31:
		var p:=Vector3(rand(-wide,wide),.253,rand(-deep,deep))
		box(p,Vector3(.271,rand(.1,.31),.156),pick(["674534","795443","464341"]),"matte",Vector3(.183,rand(-2.,2.),.322))
	for i in 4:
		box(Vector3(rand(-.71,.59),.42,rand(-.47,.66)),Vector3(wide*.98,.109,.114),"312d29","planks",Vector3(.25,rand(-1.,1.),.26))
	if theme=="windmill":
		post(Vector3(0,2.28,-.43),1.01,4.61,"786854","planks","log")
		post(Vector3(0,5.143,-.43),1.259,1.24,"3f413c","steel","cone")
		var hub:=Vector3(0,3.804,1.924)
		bar(hub-Vector3.BACK*2.,hub+Vector3.BACK*.153,.224,"574137","planks")
		var blade:=Node3D.new()
		root.add_child(blade)
		blade.transform=pivot*Transform3D(Basis.IDENTITY,hub)
		mills.append(blade)
		var sails=preload("res://geometry.gd").new(blade,materials,355)
		for i in 4:
			var ray:=Vector3(cos(.77+PI*.5*i),sin(.77+PI*.5*i),0.)
			var side:=ray.cross(Vector3.BACK)
			var reach:=1.52 if i==1 else 2.891
			sails.beam(Vector3.ZERO,ray*reach,.135,.12,"715538","planks")
			for k in range(4,ceili(4.*reach)):
				var mid:=ray*(k*.247)
				sails.beam(mid,mid+side*.466,.215,.067,"9f8760","planks")
		sails.flush()
	elif theme=="kiln":
		for i in 28:
			var radius:=.61-.0087*i
			post(Vector3(.64,(i+.5)*.242,-.55),radius,.241,"613d32" if i%7 else "4c3b32")
		post(Vector3(.64,6.772,-.55),.454,.177,"413634")
		post(Vector3(.64,6.866,-.55),.362,.037,"1e2020")
	elif theme=="chapel":
		bar(Vector3(-.69,.04,-.48),Vector3(-.43,4.7,-.48),.112,"483828","planks")
		bar(Vector3(-1.19,3.91,-.48),Vector3(.243,3.794,-.48),.097,"493728","planks")
	elif theme=="siding":
		for j in 3:
			for k in range(4-j):
				var mid:=Vector3((k-1.42+j*.5)*.532,.393+j*.468,.424)
				bar(mid-Vector3.BACK*.84,mid+Vector3.BACK*.909,.264,"4f3427","planks")
				bar(mid+Vector3.BACK*.912,mid+Vector3.BACK*.92,.213,"ae875f","planks")
	_dead_tree(Vector3(-wide*.91,0.,deep*.61),rand(3.1,4.6))

func _dead_tree(p:Vector3,h:float):
	var top:=p+Vector3(-.38,h,.08)
	bar(p-Vector3.UP*.15,top,.157,"463d36","bark","cone")
	for j in 9:
		var start:=p.lerp(top,.41+j*.053)
		var dir:=Vector3(cos(j*2.39),rand(.12,.81),sin(j*2.39))
		var out:=start+dir*(1.32-j*.093)
		var mid:=start.lerp(out,.42)-Vector3.UP*.173
		bar(start,mid,.052,"473f35","bark","log")
		bar(mid,out,.043,"484037","bark","cone")
		bar(mid,mid+dir*.193+Vector3.UP*.536,.027,"504739","bark","cone")

func brush(r:Vector2):
	for k in 27:
		var a:=k*2.397
		var dist:=rand(.82,.99)
		var p:=Vector3(sin(a)*r.x*dist,.217,cos(a)*r.y*dist)
		var size:=rand(.227,.567)
		ball(p,Vector3(.984,1.19,1.1)*size,pick(["475033","313924","46513f","665d34"]),"bush")
		for j in 3:
			var d:=Vector3(cos(a+j),0,sin(a+j))*.073
			face(p-d,p+d,p+Vector3.UP*rand(.27,.57)+d,pick(["766f45","5f633a"]),"grass",true)

func _stone(center:Vector3,radius:float,height:float,heading:float,tone:Color):
	# Fractured talus uses the same ArrayMesh as the cliff, avoiding a sphere
	# multimesh per ridge. A shallow version remains under a camera cutaway.
	var apex:=center+Vector3(.126*radius,height,-.16*radius)
	var last:=Vector3.ZERO
	var top:=Vector3.ZERO
	for i in 7:
		var a:=heading+i*TAU/6.
		var edge:=radius*Vector3(.95*cos(a),0.,.86*sin(a))*(.91+.085*sin(3.*a))
		var point:=center+edge-Vector3.UP*.15
		var cap:=center+edge*(.71+.16*cos(a*3.))+Vector3.UP*height*(.67+.19*sin(a*2.))
		if i:
			face(last,cap,point,tone*.73,"basalt")
			face(last,top,cap,tone*.89,"basalt")
			face(top,apex,cap,tone*1.14,"basalt")
		last=point
		top=cap

func _peak(p:Vector3,r:Vector2,h:float):
	var main:=root
	root=Node3D.new()
	main.add_child(root)
	var box_bounds:=AABB(p-Vector3(r.x,.2,r.y),Vector3(r.x*2.,h+.45,r.y*2.))
	ridges.append({"node":root,"base":p,"height":h,"radius":r,"box":box_bounds,"fade":0.})
	at(p)
	var segments:=15
	var surface:="basalt" if _wide else "matte"
	var heel:=PackedVector3Array()
	var offset:=rand(.0,.32)
	for i in segments:
		var a:=float(i)*TAU/segments+offset
		var dir:=Vector2(cos(a),sin(a))
		var edge:Vector2=dir/maxf(absf(dir.x),absf(dir.y))*r*rand(.914,1.0)
		heel.append(Vector3(edge.x,-.32,edge.y))
	var previous:=heel
	var light:=Color(pick(["5c5b55","535456","686555"]))
	var lean:=Vector3(rand(-.16,.22)*r.x,0,rand(-.29,.19)*r.y)
	for row in 6:
		var ring:=PackedVector3Array()
		var t:=float(row+1)/6.
		var radius:=pow(1.-t*.948,.58)
		for i in segments:
			var y:=h*t+rand(-.074,.042)*h
			var pos:=heel[i]*radius*rand(.79,1.13)+lean*t
			pos.x=clampf(pos.x,-r.x,r.x)
			pos.z=clampf(pos.z,-r.y,r.y)
			pos.y=y
			ring.append(pos)
		for i in segments:
			var a:=previous[i-1]
			var b:=previous[i]
			var c:=ring[i]
			var d:=ring[i-1]
			var tint:=light*rand(.79,1.15)*(.78+t*.38)
			if row==3: tint=tint*.74
			face(a,c,b,tint,surface)
			face(a,d,c,tint*rand(.84,1.21),surface)
			if row==5: face(d,lean+Vector3.UP*h,c,Color("a69c81"),surface)
		previous=ring
	for i in 38:
		var edge:=heel[i%segments]
		edge.y=.13
		var scale:=minf(r.x,r.y)*rand(.113,.348)
		edge.x=clampf(edge.x,-r.x+scale*.74,r.x-scale*.74)
		edge.z=clampf(edge.z,-r.y+scale*.74,r.y-scale*.74)
		var tone:=Color(pick(["656461","5f605a","58554e","49473b"]))
		var rotation:=Vector3(rand(-.481,.49),rand(-.65,.53),.14)
		if _wide:
			edge.y=.012
			_stone(edge,scale*.77,scale*(.78+rotation.x*.38),rotation.y,tone)
		else:
			ball(edge,Vector3(1.43,1.21,1.34)*scale,tone,"matte",rotation)
	for i in 6:
		var pos:=heel[i*2]*.938
		pos.y=.16
		ball(pos,Vector3(.591,.42,.55),"40442b","bush")
	if h>=4.:
		var pos:=heel[3]*.83
		pos.y=0.
		_dead_tree(pos,h*.8)
	flush()
	root=main

func _wire(points:Array):
	at()
	var top:=Vector3.ZERO
	for point in points:
		var foot:=Vector3(point.x,land.height(point.x,point.y),point.y)
		var p:=foot+Vector3(rand(-.29,.27),rand(4.66,5.02),.08)
		bar(foot-Vector3.UP*.13,p,.087,"544437","bark","log")
		box(p,Vector3(1.881,.122,.151),"483d34","planks")
		if point.x>30. and point.y> (-43. if _wide else -27.): perches.append(p+Vector3(-.442,.063,0.))
		for s in [-1.,1.]:
			var d:=Vector3(.759*s,.145,0)
			post(p+d,.072,.237,"77938b")
			if top!=Vector3.ZERO:
				var previous:=top+d
				for i in range(1,9):
					var t:=float(i)/8.
					var end:=top.lerp(p,t)+d-Vector3.UP*sin(t*PI)*.773
					bar(previous,end,.014,"2b2924")
					previous=end
		top=p

func _sign(title:String):
	box(Vector3(-.649,.796,0),Vector3(.095,1.68,.083),"615444","steel")
	box(Vector3(.649,.796,0),Vector3(.095,1.68,.083),"615444","steel")
	box(Vector3(0.,1.55,0),Vector3(1.938,.604,.097),"352f29")
	box(Vector3(0.,1.55,.058),Vector3(1.863,.541,.052),"c49b4d","steel")
	var label:=Label3D.new()
	label.text=title
	label.font_size=40
	label.pixel_size=.0057
	label.outline_size=0
	label.shaded=true
	label.modulate=Color("291e18")
	label.transform=pivot*Transform3D(Basis.IDENTITY,Vector3(0.,1.55,.096))
	root.add_child(label)
	if _wide:
		box(Vector3(0.,1.55,-.058),Vector3(1.863,.541,.052),"c49b4d","steel")
		for s in [-1.,1.]:
			box(Vector3(s*.649,.168,0),Vector3(.186,.353,.197),"48463e")
			for side in [-1.,1.]:
				for v in [-1.,1.]:
					box(Vector3(s*.853,1.55+v*.204,.089*side),Vector3(.047,.046,.023),"5b4b37","steel")
		# The battered warning slat is part of the post group, so building
		# here clears the entire assembly in one go.
		var angle:=-.109
		var center:=Vector3(0,.841,.005)
		box(center,Vector3(1.714,.235,.127),"332e26","steel",Vector3(0,0,angle))
		for j in 8:
			var x:=(j-3.5)*.198
			box(center+Vector3(x,x*angle,0),Vector3(.101,.201,.135),"b67237","steel",Vector3(0,0,angle-.405))
		var reverse:=label.duplicate() as Label3D
		reverse.transform=pivot*Transform3D(Basis(Vector3.UP,PI),Vector3(0.,1.55,-.096))
		root.add_child(reverse)

func _warning():
	# A broken black triangle with a bold exclamation mark can be read even
	# without colour. Both sides share the already batched sign materials.
	box(Vector3(0,2.073,0),Vector3(.09,.59,.08),"554838","steel")
	for side in [-1.,1.]:
		var a:=Vector3(-.69*side,1.874,.05*side)
		var b:=Vector3(.69*side,1.874,.05*side)
		var c:=Vector3(0,3.027,.05*side)
		var center:Vector3=(a+b+c)/3.+Vector3.BACK*.034*side
		face(a,b,c,"792e21" if _wide else "242321")
		face(center.lerp(a,.79),center.lerp(b,.79),center.lerp(c,.79),"e5d6a5")
		box(Vector3(0,2.386,.079*side),Vector3(.113,.351,.031),"26221e")
		box(Vector3(0,2.093,.079*side),Vector3(.113,.113,.031),"26221e")

func _bent_rail():
	# The station wagon has pushed the road edge down around its nose.
	# The broken ends stop short of the car and its open boot.
	at()
	for section in [[[13.84,-22.96,.68],[15.2,-22.64,.66],[16.36,-22.42,.51],[16.91,-22.74,.23]],
			[[21.04,-21.7,.26],[21.64,-21.17,.54],[22.75,-20.97,.68],[23.74,-20.78,.65]]]:
		var previous:=Vector3.ZERO
		for row in section:
			var foot:=_place(row)
			var p:Vector3=foot+Vector3.UP*row[2]
			var upright:=p+Vector3(0,0,-.074)
			beam(foot-Vector3.UP*.04,upright,.106,.112,"694636","steel")
			if row[2]>.6:
				box(upright+Vector3.UP*.081,Vector3(.099,.112,.082),"dcc58a")
			if previous!=Vector3.ZERO:
				beam(previous,p,.225,.067,"766352","steel")
				beam(previous+Vector3(0,.067,.039),p+Vector3(0,.067,.039),.058,.046,"998d75","steel")
				beam(previous+Vector3(0,-.073,.039),p+Vector3(0,-.073,.039),.041,.046,"513c30","steel")
			previous=p

func _kerb(road:Dictionary,centers:Dictionary):
	at()
	var a:=_place(road.points[0])
	var r:=float(road.width)*.5
	for point in road.points.slice(1):
		var b:=_place(point)
		var dir:=a.direction_to(b)
		var side:=Vector3(dir.z,0,-dir.x)
		for i in int(a.distance_to(b)*3.3):
			var s:=1. if i%2 else -1.
			var p:=a.lerp(b,rand(0.,1.))+side*(r+rand(-.24,.49))*s
			p.y=land.height(p.x,p.z)+.027
			box(p,Vector3(rand(.041,.143),rand(.041,.072),rand(.057,.169)),pick(["6d665c","504c41","4e5034"]),"matte",Vector3(.163,rand(-1.,1.),.066))
		if _wide:
			# Interrupted stone kerbs survive in the streets, then give way
			# to the grass shoulders between villages. No collision geometry.
			var state:=rng.state
			var n:=floori(a.distance_to(b)/.72)
			for j in range(1,n-1):
				var mid:=a.lerp(b,(j+.5)/n)
				var in_street:=false
				for center in centers.values():
					if Vector2(mid.x,mid.z).distance_squared_to(center)<145.:
						in_street=true
						break
				if not in_street: continue
				for s in [-1.,1.]:
					if cos(j*.73+s*2.7)+sin(j*1.479)<-.53: continue
					var p:Vector3=mid+side*(r+.069+rand(-.087,.076))*s
					p.y=land.height(p.x,p.z)+rand(.023,.059)
					var angle:=atan2(dir.x,dir.z)+rand(-.12,.12)
					box(p,Vector3(.216,.119,rand(.492,.686)),pick(["746c5d","615e53","5f594e","514f45"]),"matte",Vector3(rand(-.096,.096),angle,rand(-.064,.064)))
					if (j+int(s)*6)%19==11:
						var grate:Vector3=p-side*s*.403
						grate.y=land.height(grate.x,grate.z)+.028
						box(grate,Vector3(.417,.027,.489),"292b29","matte",Vector3(0,angle,0))
						for k in 6:
							box(grate+Vector3.UP*.021+dir*.077*(k-2.5),Vector3(.412,.023,.037),"695244","matte",Vector3(0,angle,0))
			rng.state=state
		a=b

func _border():
	for s in [-1.,1.]:
		for i in 7:
			var p:=Vector3(s*1.347,rand(.136,.934),rand(-1.394,1.293))
			ball(p,Vector3(.298,.49,.5),pick(["4a512c","3d4d36","4b5134"]),"bush")
		for i in 4:
			var d:=Vector3(s*1.255,.147,1.372-i*.725)
			box(d,Vector3(.384,.204,.331),"56534b","matte",Vector3(.161,.763,-.24))

func _scree(p:Vector3,r:Vector2):
	# Basalt shelf and light seams stay visible through the cutaway. They
	# stop just inside the outer half-cell and never occupy the valley path.
	at(p)
	if _wide:
		# A broken silhouette still describes the full blocked tile. Alternating
		# slabs, lichen and grass soften the straight edges around older peaks.
		box(Vector3(0.,-.1,0.),Vector3(2.*r.x-.26,.35,2.*r.y-.26),"514d41")
		var state:=rng.state
		var n_slabs:=ceili(r.x*r.y*2.1)
		for i in n_slabs:
			var radius:=minf(minf(r.x,r.y)*.5,rand(.43,1.13))
			var a:=i*2.399
			var point:=Vector3(cos(a)*(r.x-.36-radius),0.,sin(a)*(r.y-.36-radius))*sqrt(i/float(n_slabs))
			_stone(point,radius,rand(.125,.376),a,Color(pick(["666457","756b55","535646","676258"])))
		rng.state=state
		for edge in 4:
			var dir:=Vector3.RIGHT.rotated(Vector3.UP,edge*PI*.5)
			var tangent:=dir.cross(Vector3.UP)
			var span:=r.y if edge%2==0 else r.x
			var side:=r.x if edge%2==0 else r.y
			var n:=ceili(span*3.1)
			for j in n:
				var mid:=dir*(side-.27)+tangent*span*(2.*(j+.5)/n-1.)
				var length:=span*2./n
				var rot:=Vector3(rand(-.24,.24),edge*PI*.5+rand(-.14,.14),rand(-.17,.17))
				var tint:String=pick(["625c4e","736651","736c5a","585b52","514d46"])
				var h:=rand(.18,.48)
				box(mid,Vector3(rand(.41,.6),h,length*.91),tint,"matte",rot)
				if j%3==0:
					box(mid+Vector3.UP*(h*.46),Vector3(.32,.041,length*.73),"666842","matte",rot)
				if (j+edge)%2==1:
					var base:=mid+tangent*(length*.43)+dir*.061
					for i in 5:
						var lean:=tangent*rand(-.17,.17)+dir*rand(-.07,.08)
						face(base-tangent*.051,base+tangent*.051,base+lean+Vector3.UP*rand(.29,.64),pick(["7f8039","6f7136","565932"]),"grass",true)
		return
	box(Vector3(0,-.077,0),Vector3(r.x*2.,.39,r.y*2.),"514d41","matte")
	for side in [-1,1]:
		box(Vector3(side*r.x,.12,0),Vector3(.108,.11,r.y*2.),"a69878","matte")
		box(Vector3(0,.12,side*r.y),Vector3(r.x*2.,.11,.108),"a69878","matte")
	for i in 5:
		var d:=Vector3(-r.x*.62+.29*r.x*i,.124,0.)
		beam(d+Vector3(-.2,.0,-r.y*.8),d+Vector3(.2,.0,r.y*.8),.05,.034,"756858")

func pick_ridge(eye:Vector3,ground:Vector3)->Vector2:
	# Only solid foreground crags are pickable. An occluded mountain is
	# transparent to camera picking but remains blocked in the simulation.
	var result:=Vector2.INF
	var distance:=INF
	for wall in _walls:
		if wall.fade>.45: continue
		var hit=wall.box.intersects_segment(eye,ground)
		if hit==null or hit.distance_squared_to(eye)>=distance: continue
		result=Vector2(hit.x,hit.z)
		distance=hit.distance_squared_to(eye)
	return result

func view(camera:Vector3,focus:Vector3):
	# Remove only foreground crags crossing the sightline. Never touch the
	# terrain grid, so turning the camera cannot open a route.
	var ray:=focus-camera
	for ridge in ridges:
		var box_bounds:AABB=ridge.box
		var clear:=box_bounds.has_point(focus) or ray.length_squared()<.01 or box_bounds.intersects_segment(camera,focus)==null
		if _bounds.is_empty():
			ridge.node.visible=clear
			continue
		var target:=0. if clear else 1.
		if ridge.fade==target: continue
		ridge.fade=move_toward(ridge.fade,target,root.get_process_delta_time()*7.)
		ridge.node.visible=ridge.fade<1.
		for mesh in ridge.node.get_children():
			if mesh is GeometryInstance3D: mesh.transparency=ridge.fade
