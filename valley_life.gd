extends RefCounted
## Purely visual cues. Positions, wings, lamps and idle poses derive from
## the simulation clock, including when a paused save is reloaded.
const Geometry=preload("res://geometry.gd")
const Lights=preload("res://valley_lights.gd")
var roosts:=[]
var lamps:=[]
var parent:Node3D
var library:Dictionary

func _init(root:Node3D,mats:Dictionary,land,perches:Array,caches:Array):
	parent=root
	library=mats
	var body_mesh:=_model()
	# Perches run along the broken bridge, utility line and the old docks.
	for point in perches:
		var bird:Node3D=body_mesh.duplicate()
		parent.add_child(bird)
		var base:Vector3=point+Vector3.UP*.105
		roosts.append({"node":bird,"right":bird.get_node("Right"),"left":bird.get_node("Left"),"base":base})
	body_mesh.free()
	var corners:={"school":Vector2(-1,1),"power":Vector2(-1,1),"clinic":Vector2(1,1),"hall":Vector2(-1,-1)}
	for cache in caches:
		if not cache.theme in corners: continue
		var offset:Vector2=corners[cache.theme]
		var pos:=Vector2(cache.point[0],cache.point[1])+offset*1.32
		var lit:bool=cache.theme in ["clinic","power"]
		_lamp(Vector3(pos.x,land.height(pos.x,pos.y),pos.y),offset.y,lamps.size()+1 if lit else 0)

func _model()->Node3D:
	var base:=Node3D.new()
	var geo:=Geometry.new(base,library,24)
	geo.ball(Vector3(0,.037,0),Vector3(.128,.134,.268),"13181c","matte",Vector3(.31,0,0))
	geo.ball(Vector3(0,.127,-.101),Vector3(.124,.127,.148),"1a2028")
	geo.bar(Vector3(0,.12,-.149),Vector3(0,.107,-.237),.031,"292322","matte","cone")
	geo.box(Vector3(0.,-.013,.147),Vector3(.106,.021,.156),"11161c","matte",Vector3(.177,0,0))
	for f in [-1,1]:
		geo.bar(Vector3(f*.023,.01,0),Vector3(f*.024,-.104,-.027),.008,"25262a")
		geo.ball(Vector3(f*.059,.14,-.132),Vector3.ONE*.016,"777259")
	geo.flush()
	for s in [-1.,1.]:
		var wing:=Node3D.new()
		base.add_child(wing)
		wing.name="Right" if s>0 else "Left"
		wing.position=Vector3(s*.039,.071,-.056)
		var fan:=Geometry.new(wing,library,17)
		var root:=Vector3(0,0,.022)
		var elbow:=Vector3(s*.194,.038,-.012)
		var back:=Vector3(0,0,.18)
		fan.face(root,elbow,back,"131a20")
		for i in 7:
			var start:=elbow.lerp(back,float(i)/7.)
			var end:=elbow.lerp(back,float(i+1)/7.)
			var tip:=elbow+Vector3(s*(.226-.014*i),-.026,.023+i*.031)
			fan.face(start,tip,end,"18212b" if i%2 else "191e25")
			fan.face(start,tip,tip+Vector3(-s*.041,.006,.029),"171d24")
		fan.flush()
	return base

func _lamp(base:Vector3,side:float,id:int):
	var g:=Geometry.new(parent,library,58+id)
	var bend:=Vector3(.15*side,3.54,.18*side)
	var top:=base+bend
	var end:=top+Vector3(0,.184,side*.947)
	g.post(base+Vector3.UP*.404,.116,.881,"514a3e","steel")
	g.bar(base+Vector3.UP*.443,top,.061,"4f534c","steel")
	g.bar(top-Vector3.UP*.073,end,.048,"414643","steel")
	g.bar(top-Vector3.UP*.441,top+Vector3(0,.047,.438*side),.024,"505649","steel")
	g.box(end,Vector3(.381,.115,.693),"424440","steel",Vector3(.017,0,.091*side))
	g.box(end-Vector3.UP*.071,Vector3(.292,.062,.561),"7d8277")
	g.flush()
	if id==1 or id==2:
		var bulb:=Node3D.new()
		parent.add_child(bulb)
		bulb.position=end-Vector3.UP*.111
		var glow:=Geometry.new(bulb,library,id)
		glow.box(Vector3.ZERO,Vector3(.261,.031,.473),"77aeba","glow")
		glow.flush()
		var lamp:=OmniLight3D.new()
		bulb.add_child(lamp)
		lamp.position=Vector3.DOWN*.277
		lamp.light_color=Color("74b7da")
		lamp.omni_range=5.63
		lamp.omni_attenuation=1.38
		var mist:=Lights.attach(bulb,Vector3.DOWN*.06,lamp.light_color,3.33)
		lamps.append({"source":bulb,"glow":mist,"light":lamp,"id":id})

func update(time:float,night:float,people:Array):
	for lamp in lamps:
		var phase:=fposmod(time+lamp.id*7.,13.)
		# A brief brownout, with long calm intervals.
		var voltage:=1.-smoothstep(.0,.32,phase)*smoothstep(.0,.31,1.67-phase)
		lamp.source.visible=night>.43 and voltage>.18
		lamp.light.light_energy=night*voltage*2.7
		lamp.glow.set_instance_shader_parameter("brightness",night*voltage*.91)
	for i in roosts.size():
		var roost:Dictionary=roosts[i]
		var bird:Node3D=roost.node
		var p:Vector3=roost.base
		var angle:=time*1.14+(i%2)*.17
		var phase:=fposmod(time+float(i/2)*9.1,31.)
		var airborne:=smoothstep(.0,1.23,phase)*smoothstep(.0,1.52,6.99-phase)
		for person in people:
			if person.job!="guard": continue
			var distance:float=person.pos.distance_to(Vector2(p.x,p.z))
			airborne=maxf(airborne,1.-smoothstep(3.,6.,distance))
		bird.position=p+Vector3(cos(angle)*4.6,3.66+.327*sin(time*2.71+i),sin(angle)*2.88)*airborne
		var facing:=atan2(4.6*sin(angle),-2.88*cos(angle))
		bird.rotation.y=lerp_angle(i*2.1+.238*sin(time*2.28+i),facing,airborne)
		bird.rotation.x=.104*sin(time*4.116+i)*airborne
		var beat:=sin(time*22.2+i*.283)*.732
		roost.left.rotation=Vector3(.21,1.29,-.29).lerp(Vector3(.0,0,-beat),airborne)
		roost.right.rotation=Vector3(.21,-1.29,.29).lerp(Vector3(.0,0,beat),airborne)
