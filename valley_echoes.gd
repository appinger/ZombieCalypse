extends "res://geometry.gd"
## V5. Street profiles belong to the old settlement. Nothing here changes
## collision or resources. All motion is a function of the presentation clock.
var lamps:=[]
var terrain
const Lights=preload("res://valley_lights.gd")
const PIECES=["rags","spores","leaf_drift"]
const TONES=["d05a27","bb4226","99503d","c68136"]

func build(valley:Dictionary,land):
	terrain=land
	var wide:bool=valley.get("bounds",{}).get("max_z",30)>50
	for k in PIECES.size():
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://valley_wind.gdshader")
		mat.set_shader_parameter("effect",k)
		materials[PIECES[k]]=mat
	var bank:=ShaderMaterial.new()
	bank.shader=preload("res://valley_mist.gdshader")
	bank.set_shader_parameter("grain",materials.ground.get_shader_parameter("grain"))
	materials["low_fog"]=bank
	for area in valley.blocked:
		if area.kind!="house": continue
		var point:=_point(area.point)
		var r:=Vector2(area.extent[0]+.37,area.extent[1]+.37)
		at(point)
		for s in [-1.,1.]:
			_growth(Vector3(s*(r.x-.21),.08,r.y-.14),Vector3(-s,0,0),2.37,5)
		# Torn pennants on the three abandoned municipal buildings.
		if area.theme in ["windmill","kiln","chapel"]:
			var height:=3.74 if area.theme=="kiln" else 3.14
			var x:=r.x-.46
			var p:=Vector3(x,.0,r.y-.02)
			var q:=Vector3(-x,.0,r.y-.02)
			bar(p,p+Vector3.UP*(height+.16),.048,"635348","steel")
			bar(q,q+Vector3.UP*(height-.17),.041,"604b3d","steel")
			_streamer(q+Vector3.UP*(height-.23),p+Vector3.UP*height,area.theme=="windmill")
		var axis:=Vector3(r.x-.39,.18,r.y-.25)
		for k in 27: _mote(axis+Vector3(rand(-1.54,1.54),rand(.01,.28),rand(-1.12,1.43)))
	for cache in valley.caches:
		var p:=_point(cache.point)
		at(p)
		for s in [-1.,1.]:
			var h:=rand(1.33,2.38)
			_growth(Vector3(s*1.472,.14,rand(-1.19,.67)),Vector3(0,0,1),h,3)
		_growth(Vector3(-1.327,.09,1.455),Vector3(1,0,0),.931,3)
		# House-specific visual storytelling and lamps, all outside the door.
		match cache.theme:
			"school":
				_bicycle()
				_sconce(p,cache.theme,Color("ffb35a"),1.07)
			"inn":
				_drapery()
				_notice(Vector3(1.091,.84,1.52),.31)
				if wide: _sconce(p,"inn",Color("ff863f"),.73)
			"sawmill":
				_cable_drum()
				_notice(Vector3(1.084,.85,1.48),-.15)
				_sconce(p,cache.theme,Color("f98447"),1.)
			"power":
				_fuse_box()
			"clinic":
				_triage()
			"watch":
				_warning()
				_sconce(p,cache.theme,Color("ed5632"),.966)
			"hall":
				_notice(Vector3(-.871,.85,1.53),-.065)
				_notice(Vector3(1.132,.927,1.512),.168)
		for j in 17:
			_mote(Vector3(rand(-1.692,1.651),rand(.0,.28),rand(1.32,2.42)))
		for j in 18:
			var side:=1. if j%2 else -1.
			_fallen(Vector3(side*rand(.7,1.96),.072,rand(1.38,2.76)),j%5==1)
	at()
	for village in valley.villages:
		var base:=_point(village.point)
		for j in 8:
			var off:=Vector3(rand(-.55,.55),.0,rand(-.5,.57))*float(village.radius)
			_mist(base+off,rand(2.49,5.04),rand(.69,1.85),rand(-1.8,1.4))
		if wide:
			# One billow beyond the roofs and two lower wisps in the street.
			_mist(base+Vector3(-1.,0.,-5.3),9.2,3.8,.17)
			_mist(base+Vector3(4.1,0.,.26),5.87,1.62,-.54)
			_mist(base+Vector3(-3.3,0.,3.5),6.31,1.23,.16)
	for p in [[-15,-22],[-17,-9],[-18,4],[-18,11],[-16,22]]:
		_mist(Vector3(p[0],-.38,p[1]),4.91,.81,1.37)
	if valley.get("bounds",{}).get("max_z",30)>50:
		for p in [[-18,-51],[-19,-39],[-17,34],[-19,46],[-18,53]]:
			_mist(Vector3(p[0],-.38,p[1]),5.2,.88,1.37)
	# Keep drifting litter local to asphalt, away from village entries.
	for row in valley.roads:
		if row.surface!="asphalt": continue
		for i in range(1,row.points.size()):
			var p:=_point(row.points[i-1])
			var q:=_point(row.points[i])
			var side:=Vector3.UP.cross(p.direction_to(q))
			for j in range(5):
				var mid:=p.lerp(q,rand(.01,.99))+side*rand(-1.28,1.28)
				mid.y=land.height(mid.x,mid.z)+.041
				_fallen(mid,j==0)
	var first:=root.get_child_count()
	flush()
	for i in range(first,root.get_child_count()):
		var part:=root.get_child(i) as GeometryInstance3D
		if part and (part.material_override==bank or part.material_override in [materials.spores,materials.leaf_drift,materials.rags]):
			part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.extra_cull_margin=2.8

func _point(row:Array)->Vector3:
	return Vector3(row[0],terrain.height(row[0],row[1]),row[1])

func _triangle(a:Vector3,b:Vector3,c:Vector3,tone:Color,kind:String,weights:Vector3):
	if not triangles.has(kind): triangles[kind]=[PackedVector3Array(),PackedVector3Array(),PackedColorArray()]
	var group:Array=triangles[kind]
	var col:=tone.srgb_to_linear()
	var normal:=pivot.basis*((c-a).cross(b-a)).normalized()
	for pt in [a,b,c]:
		group[0].append(pivot*pt)
		group[1].append(normal)
		col.a=weights.x if pt==a else (weights.y if pt==b else weights.z)
		group[2].append(col)

func _mist(p:Vector3,w:float,h:float,heading:float):
	var tangent:=Vector3(cos(heading),0,sin(heading))*w
	var top:=Vector3.UP*h
	var center:=p+top*.53
	var last:=center+tangent
	for i in range(1,17):
		var angle:=float(i)*TAU/16.
		var current:=center+tangent*cos(angle)+top*.475*sin(angle)
		_triangle(last,current,center,Color("c7d6de"),"low_fog",Vector3(0,0,.51))
		last=current

func _mote(p:Vector3):
	var tone:=Color(pick(["e88536","e1b063","a17c51","cd562b"]))
	var r:=rand(.008,.028)
	var phase:=Vector3.ONE*rng.randf()
	var a:=Vector3(r,0,0)
	var b:=Vector3(0,r*1.52,0)
	_triangle(p-a,p+a,p+b,tone,"spores",phase)
	_triangle(p-Vector3.BACK*r,p+Vector3.BACK*r,p+b,tone,"spores",phase)

func _fallen(p:Vector3,paper:bool):
	var a:=rand(0.,TAU)
	var d:=Vector3(cos(a),0,sin(a))*(.112 if paper else .079)
	var w:=d.cross(Vector3.UP)*(.72 if paper else .43)
	var color:=Color(pick(["ae9474","d7bda0","bfb091"] if paper else ["9b5720","aa612b","bf8336","805733"]))
	var phase:=Vector3.ONE*rng.randf()
	if paper:
		_triangle(p-d-w,p-d+w,p+d-w,color,"leaf_drift",phase)
		_triangle(p+d-w,p-d+w,p+d+w+Vector3.UP*.048,color*.91,"leaf_drift",phase)
	else:
		_triangle(p-d,p+w+Vector3.UP*.013,p+d,color,"leaf_drift",phase)
		_triangle(p-d,p-w+Vector3.UP*.02,p+d,color*.71,"leaf_drift",phase)

func _growth(p:Vector3,side:Vector3,h:float,arms:int):
	var outward:=side.cross(Vector3.UP)
	for arm in arms:
		var cur:=p+side*rand(-.16,.17)
		var height:=h*rand(.47,1.02)
		for i in 7:
			var q:=cur+Vector3.UP*height/7.+side*rand(-.124,.126)
			bar(cur,q,.041-.004*i,pick(["483829","4b382d","493b30","3c392a"]),"bark","log")
			var u:=float(1 if i%2 else -1)
			var sprig:=q+side*u*rand(.079,.172)+Vector3.UP*.067
			var leaf:=Color(pick(["66582b","3e5532","545c32","78602b","78612f"]))
			face(q,sprig+Vector3.UP*.051,sprig+outward*.109-Vector3.UP*.093,leaf,"leaves")
			if i in [1,3,5] and arm%2==0:
				var patch:=q+side*u*.021
				var size:=rand(.076,.191)*(1.08-.069*i)
				ball(patch,Vector3(size*1.51,size*.69,size*1.31),"582a1c","matte",Vector3(.23,.18,.16))
				ball(patch+Vector3.UP*size*.216,Vector3(size*1.241,size*.489,size*1.065),pick(TONES),"matte",Vector3(.23,.18,.16))
			cur=q

func _streamer(a:Vector3,b:Vector3,fair:bool):
	var start:=a
	for k in 10:
		var u:float=(k+1)*.1
		var stop:=a.lerp(b,u)-Vector3.UP*sin(u*PI)*.346
		bar(start,stop,.017,"3f352b","matte")
		if k!=6:
			var mid:=start.lerp(stop,rand(.33,.63))
			var tip:=mid-Vector3.UP*rand(.32,.709)
			var tone:=Color(pick(["b04b34","4b7271","b39a69"] if fair else ["ba4329","a98a45","85321e"]))
			_triangle(start,stop,tip,tone,"rags",Vector3(0,0,1))
		start=stop

func _notice(p:Vector3,angle:float):
	box(p,Vector3(.327,.431,.028),"b4a07f","matte",Vector3(0,0,angle))
	for j in 4:
		var q:=Vector3(0.,.132-j*.078,.019).rotated(Vector3.BACK,angle)
		box(p+q,Vector3(.248 if j==0 else .19,.045 if j==0 else .018,.016),"772e22" if j==0 else "4a433a","matte",Vector3(0,0,angle))

func _sconce(p:Vector3,theme:String,color:Color,intensity:float):
	var base:=Vector3(1.078,2.263,1.87)
	var hinge:=Vector3(1.38,2.415,1.41)
	if theme=="inn":
		base=Vector3(-1.366,1.693,2.161)
		hinge=Vector3(-1.348,1.954,2.162)
	bar(hinge,base+Vector3.UP*.193,.033,"413731","steel")
	bar(base+Vector3.UP*.191,base,.022,"343832","steel")
	post(base,.136,.135,"55433a","steel","log")
	post(base-Vector3.UP*.127,.073,.138,color,"glow")
	for i in 4:
		var v:=base+Vector3(sin(i*PI*.5),0,cos(i*PI*.5))*.09
		bar(v,v-Vector3.UP*.24,.011,"5f4b39","steel")
	post(base-Vector3.UP*.234,.091,.055,"4c433c","steel")
	var lamp:=OmniLight3D.new()
	lamp.light_color=color
	lamp.position=p+base+Vector3(.0,-.343,.22)
	lamp.omni_range=4.46
	lamp.omni_attenuation=1.097
	lamp.light_energy=.34
	root.add_child(lamp)
	var glow:=Lights.attach(root,p+base-Vector3.UP*.127,color,2.56)
	lamps.append({"node":lamp,"glow":glow,"intensity":intensity,"phase":rand(0.,TAU),"theme":theme})

func _bicycle():
	var a:=Vector3(-1.263,.349,1.68)
	var b:=Vector3(-.49,.348,1.656)
	for center in [a,b]:
		for i in 12:
			var u:=TAU*i/12.
			var x:=Vector3(cos(u),sin(u),0)*.282
			var y:=x.rotated(Vector3.BACK,TAU/12.)
			bar(center+x,center+y,.026,"2a2a27")
			if i%2==0: bar(center,center+x,.008,"856b48","steel")
	var mid:=a.lerp(b,.55)
	var head:=a+Vector3(.09,.57,-.056)
	var seat:=b+Vector3(-.24,.461,-.068)
	for pair in [[a,head],[mid,head],[mid,seat],[head,seat],[seat,b],[b,mid]]:
		bar(pair[0],pair[1],.023,"905538","steel")
	bar(head+Vector3.FORWARD*.19,head+Vector3.BACK*.189,.023,"524234","steel")
	box(seat,Vector3(.221,.059,.142),"40372d")

func _drapery():
	for i in 5:
		var p:=Vector3(-1.086+i*.536,1.91,2.184)
		var tone:=Color("ad492e" if i%2 else "b19975")
		_triangle(p-Vector3.RIGHT*.164,p+Vector3.RIGHT*.164,p+Vector3.DOWN*rand(.171,.398),tone,"rags",Vector3(0,0,1))

func _cable_drum():
	var center:=Vector3(1.01,.471,1.61)
	bar(center-Vector3.BACK*.216,center+Vector3.BACK*.21,.287,"443e38","steel")
	for s in [-1,1]:
		var f:Vector3=center+Vector3.BACK*s*.21
		bar(f,f+Vector3.BACK*s*.058,.399,"826141","planks")
		bar(f,f+Vector3.BACK*s*.069,.134,"39332d","steel")

func _fuse_box():
	var p:=Vector3(1.088,.58,1.615)
	box(p,Vector3(.598,.977,.264),"444e4b","steel")
	for j in 7: box(p+Vector3(0,.309-j*.067,.149),Vector3(.421,.029,.022),"232b29")
	for j in 3: ball(p+Vector3(j*.11-.111,-.266,.159),Vector3.ONE*.065,"b55124","glow")

func _triage():
	for j in 3:
		var p:=Vector3(-1.32+.36*j,.3,1.67)
		post(p,.17,.55,"81512e","steel")
		post(p+Vector3.UP*.079,.177,.142,"c7b283")
		post(p+Vector3.UP*.276,.174,.02,"4d4536","steel")

func _warning():
	for i in 3:
		var p:=Vector3(-1.13,.53,1.576)
		box(p+Vector3.UP*i*.17,Vector3(.649,.11,.053),"b1813f","planks",Vector3(.0,.0,.078))
		for j in 3: box(p+Vector3((j-1)*.174,.17*i,.029),Vector3(.062,.127,.039),"342d23","matte",Vector3(.0,.0,.41))

func update(time:float,night:float):
	for lamp in lamps:
		var phase:float=lamp.phase
		var pulse:=.96+.037*sin(time*4.5+phase)+.051*sin(time*2.7+phase)
		lamp.node.light_energy=(.67+3.17*night)*pulse*lamp.intensity
		lamp.glow.set_instance_shader_parameter("brightness",(.22+.97*night)*pulse*lamp.intensity)
