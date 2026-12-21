extends RefCounted
## High-wing relief aircraft. Local -X points forward, Z runs along the spars.
const Geometry=preload("res://geometry.gd")
const RED:="b54929"
const TEAL:="275353"
const CREAM:="efd69b"
var body:=Node3D.new()
var prop:=Node3D.new()

func _init(parent:Node3D,library:Dictionary):
	parent.add_child(body)
	body.add_child(prop)
	var g:=Geometry.new(body,library,28)
	g.ball(Vector3(-.36,0,0),Vector3(3.12,.93,.97),RED)
	g.ball(Vector3(.83,.035,0),Vector3(3.43,.58,.64),TEAL)
	g.bar(Vector3(-1.73,0,0),Vector3(-1.38,0,0),.443,TEAL)
	g.bar(Vector3(-1.86,0,0),Vector3(-1.71,0,0),.374,CREAM)
	g.ball(Vector3(-1.96,0,0),Vector3(.462,.34,.34),RED)
	# Cockpit glazing, wing roots and the narrow dorsal fin.
	g.box(Vector3(-.565,.4,0),Vector3(1.05,.47,.77),"345666","steel")
	g.box(Vector3(-1.093,.397,0),Vector3(.081,.496,.741),"7cadaa","matte",Vector3(0,0,-.353))
	g.box(Vector3(-.49,.674,0),Vector3(1.15,.122,6.53),TEAL)
	g.bar(Vector3(-1.044,.657,-3.22),Vector3(-1.044,.657,3.22),.084,CREAM)
	g.box(Vector3(2.07,.23,0),Vector3(.96,.106,2.1),RED)
	g.box(Vector3(2.16,.52,0),Vector3(.64,.85,.115),TEAL,"matte",Vector3(0,0,-.35))
	g.box(Vector3(2.23,.67,0),Vector3(.59,.127,.123),CREAM)
	for side in [-1.,1.]:
		g.ball(Vector3(-.486,.659,side*3.23),Vector3(1.15,.121,.68),RED)
		g.box(Vector3(-.48,.676,side*2.9),Vector3(1.15,.127,.68),RED)
		g.box(Vector3(-.48,.676,side*2.5),Vector3(1.15,.13,.151),CREAM)
		g.box(Vector3(-.48,.676,side*1.72),Vector3(.205,.14,.67),CREAM)
		g.box(Vector3(-.48,.676,side*1.72),Vector3(.72,.143,.208),CREAM)
		g.ball(Vector3(-.6,.68,side*3.52),Vector3(.093,.115,.093),"ff3d30" if side<0. else "86ffbf","glow")
		g.bar(Vector3(-.19,-.22,.381*side),Vector3(-.69,.61,2.02*side),.034,CREAM)
		for x in [-1.,-.51,-.08]:
			g.bar(Vector3(x,.24,.397*side),Vector3(x,.634,.397*side),.032,CREAM)
		var axle:=Vector3(-.72,-.75,side*.667)
		g.bar(axle,Vector3(-.25,-.16,.1*side),.056,TEAL)
		g.bar(axle,Vector3(-1.04,-.16,.1*side),.042,TEAL)
		g.bar(axle-Vector3.BACK*.077,axle+Vector3.BACK*.077,.213,"252523")
		g.bar(axle-Vector3.BACK*.082,axle+Vector3.BACK*.082,.089,CREAM)
	g.flush()
	prop.position=Vector3(-1.953,0,0)
	var blade:=Geometry.new(prop,library,27)
	for i in 3:
		var axis:=Vector3.UP.rotated(Vector3.RIGHT,TAU*i/3.)
		blade.beam(axis*.09,axis*.79,.036,.097,"3b3330")
		blade.beam(axis*.79,axis*.932,.037,.097,"e4ae52")
	blade.flush()
	body.hide()

func animate(fraction:float,release:float,anchor:Vector3,t:float):
	var offset:=(fraction-release)*105.
	body.visible=absf(offset)<32.
	if not body.visible: return
	body.position=anchor+Vector3(-2.14-offset,9.24+.002*offset*offset,2.48-.34*offset)
	body.rotation=Vector3(-.12+.008*offset,-.328,-.004*offset)
	prop.rotation.x=t*36.
