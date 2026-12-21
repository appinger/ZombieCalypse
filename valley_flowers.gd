extends RefCounted
## Low flowering plants share the meadow wind, building and footpath masks.
## A separate seed keeps the forest geometry and the clearing unchanged.
const Geometry=preload("res://geometry.gd")
const PALETTES:=[["eee1bd","f0c967","f4e3b2"],["db6b3b","b84927","e08d47"],["a4a9cc","c0badb","899cbc"]]

static func build(world)->Node3D:
	var group:=Node3D.new()
	world.content.add_child(group)
	var g:=Geometry.new(group,world.materials,24511)
	var land=world.land
	var centers:=[Vector2(5.2,2.4),Vector2(-6.4,6.1),Vector2(1.7,-5.7),Vector2(-2.8,6.2)]
	for i in 245:
		var x:=g.rand(-14.,33.)
		var z:=g.rand(-51.,51.)
		if land.bank_distance(x,z)>1. and land._clumps(x,z)>.64:
			centers.append(Vector2(x,z))
	for i in centers.size():
		var origin:Vector2=centers[i]
		var dyes:Array=PALETTES[i%PALETTES.size()]
		var orientation:=g.rand(0.,TAU)
		for j in 17:
			var offset:=Vector2(g.rand(-1.07,1.07),g.rand(-.49,.49)).rotated(orientation)
			var p:=origin+offset
			var foot:=Vector3(p.x,land.height(p.x,p.y)-.022,p.y)
			var axis:=Vector3(cos(j*2.4),0,sin(j*2.4))
			var width:=axis.cross(Vector3.UP)
			var top:=foot+axis*.075+Vector3.UP*g.rand(.21,.47)
			var stem:=Color("688044")
			g.face(foot-width*.018,foot+width*.018,top,stem,"meadow",true)
			for k in [-1,1]:
				var base:=foot.lerp(top,.34)
				var mid:Vector3=base+axis*k*.104
				var tip:Vector3=base+axis*k*.19+Vector3.UP*.09
				g.face(base,mid+width*.054,tip,"637b42","meadow",true)
				g.face(base,mid-width*.054,tip,"849551","meadow",true)
			var tint:=Color(g.pick(dyes))
			for k in 5:
				var spoke:=axis.rotated(Vector3.UP,k*TAU/5.)
				var end:=top+spoke*.086+Vector3.UP*(.023+.021*sin(j+k))
				var edge:=spoke.cross(Vector3.UP)*.042
				g.face(top,end-edge,end+edge,tint,"meadow")
			g.face(top+axis*.038,top-width*.04,top+width*.04+Vector3.UP*.042,"e2a632","meadow")
	g.flush()
	for child in group.get_children(): child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return group
