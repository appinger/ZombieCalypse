extends RefCounted
## Three shared silhouettes for overhead views. The close rigs keep their
## anchor nodes for selection. Death and contact reactions use the full rig.
const SHADER=preload("res://distant_infected.gdshader")
var batches:Dictionary={}
var counts:Dictionary={}
var _ball:Array
var _surface:SurfaceTool

func _init(parent:Node3D):
	var part:=SphereMesh.new()
	part.radial_segments=7
	part.rings=3
	_ball=part.get_mesh_arrays()
	var material:=ShaderMaterial.new()
	material.shader=SHADER
	for kind in ["walker","runner","brute"]:
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=_silhouette(kind)
		mm.instance_count=32
		mm.visible_instance_count=0
		var node:=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.material_override=material
		node.extra_cull_margin=.65
		parent.add_child(node)
		batches[kind]=mm
		counts[kind]=0
	_ball=[]
	_surface=null

func _part(p:Vector3,extent:Vector3,tone:String,limb:=1,side:=0,angle:=0.):
	var rotation:=Basis(Vector3.RIGHT,angle)
	var color:=Color(tone).srgb_to_linear()
	var vertices:PackedVector3Array=_ball[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=_ball[Mesh.ARRAY_NORMAL]
	for id in _ball[Mesh.ARRAY_INDEX]:
		_surface.set_normal((rotation*(normals[id]/extent)).normalized())
		_surface.set_color(color)
		_surface.set_uv(Vector2(limb,side))
		_surface.add_vertex(p+rotation*(vertices[id]*extent))

func _silhouette(kind:String)->Mesh:
	_surface=SurfaceTool.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heavy:=kind=="brute"
	var fast:=kind=="runner"
	var coat:="98432d" if fast else "404850" if heavy else "515849"
	var skin:="a3aa88"
	var breadth:=.36 if heavy else .21 if fast else .245
	var head_z:=.335 if fast else .292
	var head_y:=1.384 if heavy else 1.445
	_part(Vector3(0,1.05,.08),Vector3(breadth*2.,.83,.41),coat,1,0,.33)
	_part(Vector3(0,1.26,.105),Vector3(breadth*2.35,.35,.47),coat,1,0,.37)
	_part(Vector3(0,.82,.22),Vector3(breadth*1.61,.62,.109),"815337" if heavy else "663222" if fast else "414638",1,0,.17)
	_part(Vector3(-.018,head_y,head_z),Vector3(.34,.405,.36),skin,1,0,.41)
	_part(Vector3(.008,head_y-.111,head_z+.055),Vector3(.23,.257,.231),"858766",1,0,.39)
	_part(Vector3(0,head_y-.103,head_z+.162),Vector3(.128,.065,.044),"45251f")
	_part(Vector3(0,head_y+.121,head_z-.042),Vector3(.32,.163,.327),"555944")
	for s in [-1,1]:
		_part(Vector3(s*.062,head_y+.005,head_z+.16),Vector3(.118,.08,.056),"32372a")
		_part(Vector3(s*.062,head_y+.005,head_z+.187),Vector3(.055,.032,.029),"f9da9500")
		_part(Vector3(s*.1,.57,.028),Vector3(.192,.55,.208),"363c43",0,s,-.15)
		_part(Vector3(s*.1,.235,.011),Vector3(.143,.425,.153),"45423e",0,s,.17)
		_part(Vector3(s*.1,.073,.064),Vector3(.16,.139,.29),"372f2b",0,s)
		_part(Vector3(s*breadth,1.091,.164),Vector3(.289 if heavy else .169,.456,.218),coat,2,s,-.28)
		_part(Vector3(s*breadth,.893,.319),Vector3(.205 if heavy else .12,.438,.137),skin,2,s,-1.23)
		_part(Vector3(s*breadth,.824,.504),Vector3(.124,.202,.102),skin,2,s,.3)
		if heavy: _part(Vector3(s*.325,1.289,.09),Vector3(.27,.26,.414),"976539")
		if fast: _part(Vector3(s*.221,1.156,.22),Vector3(.127,.074,.158),"d5b584",2,s)
	_surface.index()
	return _surface.commit()

func start(total:int):
	for key in batches:
		counts[key]=0
		var mm:MultiMesh=batches[key]
		if total>mm.instance_count:
			mm.instance_count=nearest_po2(total)
			mm.visible_instance_count=0

func pose(actor:Dictionary,point:Vector3,heading:float,phase:float,walk:float):
	var node:Node3D=actor.root
	node.position=point
	var key:String=actor.strain
	var mm:MultiMesh=batches[key]
	var n:int=counts[key]
	counts[key]=n+1
	var lean:=.32 if key=="runner" else .12
	match actor.ability:
		"warn": lean+=.75*actor.intensity
		"sprint": lean+=.8
		"recover": lean+=.6*sin(PI*actor.intensity)
	mm.set_instance_transform(n,Transform3D(Basis(Vector3.UP,heading).scaled(node.scale),point))
	mm.set_instance_custom_data(n,Color(phase,walk,lean,.8+.11*(actor.id%4)))

func finish():
	for key in batches:
		var mm:MultiMesh=batches[key]
		if mm.visible_instance_count!=counts[key]: mm.visible_instance_count=counts[key]
