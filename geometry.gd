extends RefCounted
## Static primitives share one MultiMesh per shape/material pair. Geometry is
## constructed in metre-scale local coordinates, with a pivot for each building.
var root: Node3D
var materials: Dictionary
var rng := RandomNumberGenerator.new()
var pivot := Transform3D.IDENTITY
var batches := {}
var triangles := {}
var primitives := {}
var lamp_points: Array[Dictionary] = []
var chimneys: Array[Vector3] = []
var pennants: Array[Vector3] = []

func _init(parent: Node3D, library: Dictionary, seed_value: int):
	root = parent
	materials = library
	rng.seed = seed_value
	primitives.box = BoxMesh.new()
	var ball := SphereMesh.new()
	ball.radial_segments = 9
	ball.rings = 5
	primitives.ball = ball
	for shape in ["tube","cone","log"]:
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 10 if shape == "tube" else 7
		# Straight sides require only the two end loops.
		mesh.rings = 0
		mesh.height = 1
		mesh.bottom_radius = 1
		mesh.top_radius = 1 if shape == "tube" else 0.0 if shape == "cone" else 0.72
		primitives[shape] = mesh

func rand(a: float,b: float) -> float:
	return rng.randf_range(a,b)

func pick(list: Array):
	return list[rng.randi_range(0,list.size()-1)]

func at(origin := Vector3.ZERO, yaw := 0.0):
	pivot = Transform3D(Basis(Vector3.UP,yaw),origin)

func color_of(value: Variant) -> Color:
	return value if value is Color else Color(value)

func put(shape: String, p: Vector3, size: Vector3, color: Variant, kind: String, basis: Basis):
	var key := shape+"/"+kind
	if not batches.has(key): batches[key] = []
	batches[key].append([pivot*Transform3D(basis.scaled_local(size),p),color_of(color).srgb_to_linear()])

func box(p: Vector3,size: Vector3,color: Variant,kind := "matte",rot := Vector3.ZERO):
	put("box",p,size,color,kind,Basis.from_euler(rot))

func ball(p: Vector3,size: Vector3,color: Variant,kind := "matte",rot := Vector3.ZERO):
	put("ball",p,size,color,kind,Basis.from_euler(rot))

func post(p: Vector3,r: float,h: float,color: Variant,kind := "matte",shape := "tube"):
	put(shape,p,Vector3(r,h,r),color,kind,Basis.IDENTITY)

func bar(a: Vector3,b: Vector3,r: float,color: Variant,kind := "matte",shape := "tube"):
	var delta := b-a
	if delta.length_squared()<0.000001: return
	var rot := Basis(Quaternion(Vector3.UP,delta.normalized()))
	put(shape,(a+b)*.5,Vector3(r,delta.length(),r),color,kind,rot)

func beam(a: Vector3,b: Vector3,w: float,depth: float,color: Variant,kind := "matte"):
	var d := b-a
	var back := Vector3.BACK if absf(d.normalized().z)<.98 else Vector3.RIGHT
	var right := d.normalized().cross(back).normalized()
	var basis := Basis(right,d.normalized(),right.cross(d.normalized()))
	put("box",(a+b)*.5,Vector3(w,d.length(),depth),color,kind,basis)

func face(a: Vector3,b: Vector3,c: Vector3,tone: Variant,kind := "matte",flutter := false):
	if not triangles.has(kind): triangles[kind] = [PackedVector3Array(),PackedVector3Array(),PackedColorArray()]
	var group: Array = triangles[kind]
	var col := color_of(tone).srgb_to_linear()
	var normal := pivot.basis*((b-a).cross(c-a)).normalized()
	for pos in [a,c,b]:
		group[0].append(pivot*pos)
		group[1].append(normal)
		col.a = 0.0 if flutter and pos != c else 1.0
		group[2].append(col)

func light(p: Vector3,energy := 2.0,radius := 5.0,tone := Color("ffac56"),fire := false):
	lamp_points.append({"p":pivot*p,"energy":energy,"radius":radius,"color":tone,"fire":fire})

func flush():
	for key in batches:
		var list: Array = batches[key]
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_colors = true
		# Supply batched timber and metal panels with their physical sizes
		# so that material wear can follow the edges in local coordinates.
		var edged:bool=key in ["box/planks","box/steel","box/matte"]
		group.use_custom_data=edged
		group.mesh = primitives[key.get_slice("/",0)]
		group.instance_count = list.size()
		for i in list.size():
			group.set_instance_transform(i,list[i][0])
			group.set_instance_color(i,list[i][1])
			if edged:
				var dimensions:Vector3=list[i][0].basis.get_scale().abs()
				group.set_instance_custom_data(i,Color(dimensions.x,dimensions.y,dimensions.z,1.))
		var node := MultiMeshInstance3D.new()
		node.multimesh = group
		node.material_override = materials[key.get_slice("/",1)]
		node.name = key.replace("/","_")
		root.add_child(node)
	for kind in triangles:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = triangles[kind][0]
		arrays[Mesh.ARRAY_NORMAL] = triangles[kind][1]
		arrays[Mesh.ARRAY_COLOR] = triangles[kind][2]
		var terrain := ArrayMesh.new()
		terrain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node := MeshInstance3D.new()
		node.mesh = terrain
		node.material_override = materials[kind]
		if kind=="grass": node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
	batches.clear()
	triangles.clear()
