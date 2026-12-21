extends RefCounted
## World-space details. A load or pause reconstructs the same descent from ticks.
const Geometry=preload("res://geometry.gd")
const ANCHOR:=Vector3(-2.01,.04,2.38)
var root:Node3D
var mast:=Node3D.new()
var headquarters:Array
var library:Dictionary
var motes:=MultiMeshInstance3D.new()
var flowers:Node3D
var bulbs:=StandardMaterial3D.new()
var lamp:=OmniLight3D.new()
var beacon:=OmniLight3D.new()
var glow:=ShaderMaterial.new()
var flare:MeshInstance3D
var crate:=Node3D.new()
var silk:=Node3D.new()
var plane

func _init(world):
	root=Node3D.new()
	world.content.add_child(root)
	headquarters=world.stage_view.buildings
	root.position=headquarters[0].node.position
	library=world.materials.duplicate()
	glow.shader=preload("res://valley_halo.gdshader")
	bulbs.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	bulbs.vertex_color_use_as_albedo=true
	bulbs.emission_enabled=true
	bulbs.emission=Color("ffad48")
	library.bulbs=bulbs
	_build_lights()
	_build_motes(world)
	flowers=preload("res://valley_flowers.gd").build(world)
	_build_drop()
	plane=preload("res://courier_plane.gd").new(root,library)

func _halo(p:Vector3,width:float,tone:Color)->MeshInstance3D:
	var mesh:=QuadMesh.new()
	mesh.size=Vector2.ONE*width
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=glow
	node.position=p
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	node.set_instance_shader_parameter("tone",tone)
	node.set_instance_shader_parameter("brightness",.89)
	return node

func _build_lights():
	var frame:=Node3D.new()
	root.add_child(frame)
	var geo:=Geometry.new(frame,library,732)
	# Two bowed cables between the tent ridge and brass-tipped timber posts.
	for side in [-1.,1.]:
		var pin:=Vector3(side*2.83,2.85,1.66)
		geo.post(Vector3(pin.x,1.42,pin.z),.052,2.94,"67452e","planks")
		geo.post(pin,.074,.21,"b78540","steel")
		geo.post(Vector3(pin.x,.23,pin.z),.09,.49,"393d39","steel")
		geo.bar(pin,Vector3(side*2.9,.12,.43),.014,"826f50")
		var first:=Vector3(0,3.22,1.51)
		var prev:=first
		for i in range(1,17):
			var t:=i/16.
			var p:=first.lerp(pin,t)-Vector3.UP*(.33*sin(t*PI))
			geo.bar(prev,p,.016,"392e24")
			prev=p
			if i%3==0:
				geo.post(p-Vector3.UP*.046,.044,.116,"45382e","steel")
				geo.ball(p-Vector3.UP*.147,Vector3(.126,.153,.126),"e9ac60","bulbs")
				_halo(p-Vector3.UP*.147,1.18,Color("ff9b35"))
		geo.bar(pin-Vector3.UP*.43,pin+Vector3(side*.31,-.28,0),.035,"48362a")
		geo.bar(pin+Vector3(0,-.24,0),pin+Vector3(side*.49,-.24,0),.036,"513c27")
		var p:=pin+Vector3(side*.394,-.58,0)
		geo.bar(p,p+Vector3.UP*.36,.015,"302b27")
		geo.post(p,.101,.267,"ef9f4b","bulbs")
		for sign_y in [-1.,1.]:
			geo.post(p+Vector3.UP*sign_y*.151,.144,.061,"493932","steel")
		_halo(p,2.2,Color("ff9b3b"))
	geo.post(Vector3(0,2.86,1.51),.038,.79,"543523","planks")
	geo.bar(Vector3(0,3.22,1.51),Vector3(0,3.07,1.37),.039,"a07146")
	geo.flush()
	root.add_child(mast)
	var housing:=Geometry.new(mast,library,54)
	housing.post(Vector3.ZERO,.09,.19,"c04521","glass")
	housing.post(Vector3.UP*.1,.123,.052,"4f3c30","steel")
	housing.flush()
	flare=_halo(Vector3.ZERO,4.,Color("ff4e21"))
	flare.reparent(mast,false)
	mast.add_child(beacon)
	beacon.omni_range=6.
	beacon.light_color=Color("ff5220")
	lamp.position=Vector3(-1.28,2.41,2.62)
	lamp.omni_range=4.75
	lamp.light_color=Color("ffb762")
	root.add_child(lamp)

func _build_motes(world):
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=1750
	var rand:=RandomNumberGenerator.new()
	rand.seed=22341
	for i in mm.instance_count:
		var x:=rand.randf_range(-32.,35.)
		var z:=rand.randf_range(-53.,54.)
		var y:float=world.land.height(x,z)+rand.randf_range(.43,2.02)
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(x,y,z)))
		mm.set_instance_custom_data(i,Color(rand.randf(),0,0))
	motes.multimesh=mm
	motes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.extra_cull_margin=2.
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://dusk_motes.gdshader")
	motes.material_override=mat
	root.add_child(motes)

func _panel(a:float,v:float)->Vector3:
	var rad:=(.14+sin(v*PI*.49)*1.17)*(1.-.043*cos(a*12.))
	return Vector3(cos(a)*rad,3.74-.87*(1.-cos(v*PI*.5))-.056*cos(a*12.)*v,sin(a)*rad)

func _build_drop():
	root.add_child(crate)
	crate.add_child(silk)
	var box:=Geometry.new(crate,library,57)
	box.box(Vector3(0,.388,0),Vector3(1.13,.702,.84),"86603d","planks")
	for i in 5:
		box.box(Vector3((i-2)*.22,.759,0),Vector3(.206,.062,.89),"b08249","planks")
	for side in [-1.,1.]:
		for y in [.11,.68]:
			box.box(Vector3(0,y,side*.44),Vector3(1.19,.114,.078),"b98c52","planks")
		box.box(Vector3(side*.348,.43,0),Vector3(.089,.83,.979),"424237","steel")
		box.box(Vector3(0,.412,side*.438),Vector3(.411,.383,.059),"ab3825")
		for w in [.075,.253]:
			box.box(Vector3(0,.41,side*.48),Vector3(w,.327-w,.024),"e4d8b8")
	box.flush()
	var dome:=Geometry.new(silk,library,58)
	for i in 48:
		var a:=TAU*i/48.
		var b:=TAU*(i+1)/48.
		if i%4==0:
			var end:=Vector3(signf(cos(a))*.35,.8,signf(sin(a))*.39)
			dome.bar(_panel(a,1.),end,.01,"e7dfb3")
		for j in 8:
			var v:=j/8.
			var p:=_panel(a,v)
			var q:=_panel(b,v)
			var r:=_panel(b,v+.125)
			var t:=_panel(a,v+.125)
			var dye:String="194648" if j==7 else ["be4128","f1d59d","c75a28","eace9a"][(i/4)%4]
			dome.face(p,q,r,dye,"canvas")
			dome.face(r,t,p,dye,"canvas")
			if i%4==0: dome.bar(p,t,.014,"f1c778")
	dome.flush()

func animate(s:Dictionary,t:float,mix:float,night:float,rain:float,quality:int):
	# Both HQ models provide the local origin of their own flag.
	var flags:Array=headquarters[0].art.pennants
	mast.visible=not flags.is_empty()
	if mast.visible: mast.position=flags[0]+Vector3.UP*.28
	var drop:Dictionary=s.get("airmail",{})
	var phase:String=drop.get("phase","")
	var flying:=phase=="falling"
	var warning:bool=s.risk.warning>0 or s.risk.get("marching",0)>0 or s.threats>0
	var pulse:=pow(.5+.5*sin(t*4.85),3.)
	var danger:=flying or warning
	var energy:float=(.28+pulse*2.45) if danger else (.26+.25*sin(t*2.)) if phase=="offer" else 0.
	beacon.visible=energy>.01
	beacon.light_energy=energy
	flare.visible=beacon.visible
	flare.set_instance_shader_parameter("brightness",energy*2.9)
	var warmth:=.09+night*1.48+rain*.28
	lamp.light_energy=warmth*(1.+.037*sin(t*3.13))
	bulbs.emission_energy_multiplier=.22+warmth*1.26
	motes.visible=quality<2 and rain<.98
	flowers.visible=quality<2
	if motes.visible:
		motes.material_override.set_shader_parameter("clock",t)
		motes.material_override.set_shader_parameter("rain",rain)
		motes.material_override.set_shader_parameter("night",night)
	var elapsed:float=1.-(float(drop.ticks)+1.-mix)/drop.total if flying else 1.
	var release:=.25
	plane.animate(elapsed,release,ANCHOR,t)
	crate.visible=(flying and elapsed>=release) or phase=="landed"
	if not crate.visible: return
	var u:=clampf((elapsed-release)/(1.-release),0.,1.)
	var h:=1.-u
	crate.position=ANCHOR+Vector3(-h*(2.14+.78*sin(11.*u)),h*(6.22+1.53*h),h*(1.74+.74*cos(11.*u)))
	crate.rotation=Vector3(.12*h*sin(11.*u),-.35+.48*h,.16*h*cos(9.*u))
	silk.visible=flying and u<.999
	var inflate:=smoothstep(.0,.13,u)
	silk.scale=Vector3.ONE*(.02+.98*inflate)
	silk.scale.y*=maxf(.01,1.-smoothstep(.925,1.,u))
	silk.rotation.z=.12*sin(10.*u)
