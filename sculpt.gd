extends RefCounted
## Model in millimetres. Each moving joint gets one indexed mesh, including
## its fabric, trim, eyes or hardware. Vertex UV.x encodes the finish.
const CLOTH=0.
const SKIN=1.
const DECAY=2.
const LEATHER=3.
const EYE=4.
const SHINE=5.
const EMBER=6.
const LOCK=7.
const BRASS=8.
var vertices:=PackedVector3Array()
var normals:=PackedVector3Array()
var hues:=PackedColorArray()
var tags:=PackedVector2Array()
var indices:=PackedInt32Array()
var finish: ShaderMaterial
var rng:=RandomNumberGenerator.new()
var worn:=false
var profiles:={}
var ring_patterns:={}

func v(x:float,y:float,z:float)->Vector3:
	return Vector3(x,y,z)

func tint(c,amount:float)->Color:
	var col:=Color(c)
	return col.lightened(amount) if amount>0. else col.darkened(-amount)

func emit(p:Vector3,n:Vector3,c:Color,kind:float,shade:float):
	vertices.append(p*.001)
	normals.append(n.normalized())
	hues.append(c)
	tags.append(Vector2(kind+9. if worn and (kind==CLOTH or kind==LEATHER) else kind,shade))

func join_rings(first:int,count:int):
	if not ring_patterns.has(count):
		var pattern:=PackedInt32Array()
		for j in count:
			var b:=(j+1)%count
			pattern.append_array(PackedInt32Array([j,j+count,b,b,j+count,b+count]))
		ring_patterns[count]=pattern
	var src:PackedInt32Array=ring_patterns[count]
	var base:=indices.size()
	indices.resize(base+src.size())
	for j in src.size(): indices[base+j]=first+src[j]

func power(x:float,p:float)->float:
	return signf(x)*pow(absf(x),p)

func profile(segments:int,shape:=1.)->PackedVector2Array:
	var key:=Vector2(segments,shape)
	if profiles.has(key): return profiles[key]
	var ring:=PackedVector2Array()
	for j in segments:
		var theta:=TAU*j/segments
		ring.append(Vector2(power(sin(theta),shape),power(cos(theta),shape)))
	profiles[key]=ring
	return ring

## Rows in ascending order [height, half width, half depth, depth offset,
## horizontal offset, baked local shade]. Superellipses also form box seams.
func loft(rows:Array,tone,kind:=0.,power_value:=1.,segments:=14,rot:=Basis.IDENTITY,offset:=Vector3.ZERO):
	var base:=vertices.size()
	var col:=Color(tone).srgb_to_linear()
	var ring:=profile(segments,power_value)
	for i in rows.size():
		var row:Array=rows[i]
		var y:float=row[0]
		var rx:float=row[1]
		var rz:float=row[2]
		var z:float=row[3] if row.size()>3 else 0.
		var x:float=row[4] if row.size()>4 else 0.
		var shade:float=row[5] if row.size()>5 else 1.
		for j in segments:
			var u:=ring[j]
			var p:=v(x+rx*u.x,y,z+rz*u.y)
			var n:=Vector3.DOWN if i==0 else Vector3.UP
			emit(rot*p+offset,rot*n,col,kind,shade)
		if i>0: join_rings(base+(i-1)*segments,segments)
	# Average adjacent slopes in the same model frame (including rotated parts).
	for k in range(base+segments,vertices.size()-segments):
		var across:=(k-base)%segments
		var t:=vertices[k+1 if across<segments-1 else k+1-segments]-vertices[k-1 if across>0 else k-1+segments]
		normals[k]=t.cross(vertices[k+segments]-vertices[k-segments]).normalized()

func oval(p:Vector3,r:Vector3,tone,kind:=0.,angle:=0.,tilt:=0.,n:=12):
	var rot:=Basis(Vector3.BACK,angle)*Basis(Vector3.RIGHT,tilt)
	var col:=Color(tone).srgb_to_linear()
	var base:=vertices.size()
	var steps:=maxi(5,n/2)
	var ring:=profile(n)
	for i in steps+1:
		var a:=PI*(float(i)/steps-.5)
		var rr:=cos(a)
		var height:=sin(a)
		for j in n:
			var dir:=v(rr*ring[j].x,height,rr*ring[j].y)
			emit(p+rot*(dir*r),rot*(dir/r),col,kind,.91+.09*dir.y)
		if i: join_rings(base+(i-1)*n,n)

func pad(p:Vector3,r:Vector3,tone,kind:=0.,angle:=0.,tilt:=0.):
	var rot:=Basis(Vector3.BACK,angle)*Basis(Vector3.RIGHT,tilt)
	var bevel:=minf(r.y*.44,minf(r.x,r.z)*.4)
	loft([[-r.y,.1,.1],[-r.y,r.x-bevel,r.z-bevel],[-r.y+bevel,r.x,r.z],[r.y-bevel,r.x,r.z],[r.y,r.x-bevel,r.z-bevel],[r.y,.1,.1]],tone,kind,.21,12,rot,p)

## Sweep a changing profile along a 3D polyline. Parallel transport prevents
## hair curls, belts and fingers from twisting when they change direction.
func stroke(path:Array,radii:Array,tone,kind:=0.,n:=8):
	var ring:=profile(n)
	var col:=Color(tone).srgb_to_linear()
	var base:=vertices.size()
	var right:=Vector3.RIGHT
	var points:=path.duplicate()
	points.push_front(path[0]-(path[1]-path[0]).normalized()*.4)
	points.append(path[-1]+(path[-1]-path[-2]).normalized()*.4)
	for i in points.size():
		var d:Vector3=(points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		if absf(right.dot(d))>.985: right=Vector3.UP if absf(d.y)<.8 else Vector3.BACK
		var forward:=right.cross(d).normalized()
		right=d.cross(forward).normalized()
		var cap:=i==0 or i==points.size()-1
		var rad:float=.02 if cap else radii[mini(i-1,radii.size()-1)]
		for j in n:
			var dir:=right*ring[j].x+forward*ring[j].y
			var normal:=dir
			if cap: normal=d if i else -d
			emit(points[i]+dir*rad,normal,col,kind,.94+.06*dir.y)
		if i: join_rings(base+(i-1)*n,n)

func to_mesh()->ArrayMesh:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=hues
	arrays[Mesh.ARRAY_TEX_UV]=tags
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	vertices=PackedVector3Array()
	normals=PackedVector3Array()
	hues=PackedColorArray()
	tags=PackedVector2Array()
	indices=PackedInt32Array()
	return mesh

func attach_mesh(parent:Node3D,mesh:ArrayMesh):
	var obj:=MeshInstance3D.new()
	obj.mesh=mesh
	obj.material_override=finish
	parent.add_child(obj)

func bake(parent:Node3D):
	attach_mesh(parent,to_mesh())
