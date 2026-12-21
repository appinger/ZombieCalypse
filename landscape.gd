extends "res://geometry.gd"
## Broad flat floodplain framed by a wooded ridge. All coordinates in metres.
## Tall vegetation respects the entire playable clearing, including the
## eastern extension in the campaign. All new cover is presentation only.
const EXTENT := 66.0
const MASK_RES := 512
const WATER_Y := -.59
const TERRAIN_STEPS := 220
const CANOPY_TILE := 24.
## Masks cover the playable grid in every version. Only the distant scenery
## extends past the texture edge. Keep saved trail pixels on their original grid.
const WIDE_RIM := 90.
var _wide:=false
var _sites: Array = []
var _wear: Image
var _wear_tex: ImageTexture
var _valley
var _plain:=Rect2()
var _last_eye:=Vector2.INF
var _camera_floor:=-INF

## Called before build for campaign maps. Keep the whole playable perimeter
## flat, with the old showcase fallback for scenes without a simulation.
func configure(bounds:Dictionary):
	_plain=Rect2(bounds.min_x,bounds.min_z,bounds.max_x-bounds.min_x,bounds.max_z-bounds.min_z)
	_wide=_plain.size.y>100.

## Anticipate a rising bank and release the clearance smoothly on descent.
## Only the rendered view moves. Keep the actual target and zoom untouched.
func ease_camera(camera:Camera3D,focus:Vector3,delta:float):
	var eye:=Vector2(camera.position.x,camera.position.z)
	var floor_y:=height(eye.x,eye.y)+.68
	if not _last_eye.is_finite() or eye.distance_squared_to(_last_eye)>64.:
		_camera_floor=floor_y
	else:
		var lead:=eye+((eye-_last_eye)*(.19/maxf(.001,delta))).limit_length(2.4)
		var ahead:=maxf(floor_y,height(lead.x,lead.y)+.62)
		_camera_floor=maxf(floor_y,lerpf(_camera_floor,ahead,1.-exp(-delta*7.)))
	_last_eye=eye
	if camera.position.y<_camera_floor:
		camera.position.y=_camera_floor
		camera.look_at(focus)

func set_valley(data:Dictionary,paths:Array):
	if _valley==null:
		_valley=preload("res://valley_ground.gd").new(data,materials,EXTENT)
	_valley.set_paths(paths,_sites)

func shore(z: float) -> float:
	return -16.6+1.45*sin(z*.21)+.53*sin(z*.73)

func west_bank(z: float) -> float:
	return -31.4-1.11*sin(z*.42)+2.35*sin(.119*z+.92)

func bank_distance(x:float,z:float) -> float:
	return maxf(x-shore(z),west_bank(z)-x)

func _interior(x:float,z:float) -> float:
	if _plain.size.x>0.:
		return maxf(maxf(x-_plain.end.x,_plain.position.x-x),maxf(z-_plain.end.y,_plain.position.y-z))
	if materials.has("canvas"): return maxf(maxf(x-37.,-13.-x),absf(z)-30.)
	return maxf(maxf(x-28.,-13.-x),absf(z)-22.)

func _forest_edge(x:float,z:float)->float:
	return _interior(x,z)-4.5-1.54*sin(.27*x+.31*z)-.89*sin(.51*x-.37*z)

func _sun_grass(x:float,z:float)->float:
	return clampf(.5+.26*sin(.29*x+.245*z)+.19*cos(.44*z-.17*x)+.07*sin(.78*x-.59*z),0.,1.)

func _clumps(x:float,z:float)->float:
	return clampf(.5+.28*sin(.64*x+.33*z)+.17*cos(.92*z-.38*x)+.1*cos(1.32*x+.81*z),0.,1.)

func height(x: float,z: float) -> float:
	var rough := sin(x*.54+z*.37)*.024+.015*cos(x*1.2-z*.97)+sin(x*.29-z*.38)*.022
	var edge:=bank_distance(x,z)
	var rise:=smoothstep(-2.2,1.24,edge)
	var bottom:= -1.84+.24*sin(.94*x+.37*z)+.1*cos(2.06*z-.74*x)
	# Suppress hills near the river and within the playable clearing.
	var hills:=smoothstep(2.6,18.,_interior(x,z))*smoothstep(0.,10.,edge)
	var roll:=2.8+1.68*sin(x*.32)*cos(z*.34)+.65*cos(z*.8)+.39*sin(x*.72+z*.54)
	var ridge:=smoothstep(35.,64.,maxf(absf(x),absf(z)))*(11.+4.8*sin(x*.26+z*.13)+3.6*cos(z*.47))
	var surface:=lerpf(bottom,rough+(roll+ridge)*hills,rise)
	if _wide:
		# A last mountain saddle closes the river vista beyond the banks.
		# Ease toward wider landforms where the mesh is sampled less often.
		var distance:=maxf(absf(x),absf(z))
		if distance>79.:
			var far_ridge:=22.+6.*sin(x*.104+z*.074)+4.8*cos(z*.16-x*.21)+4.*sin(z*.39+x*.28)
			surface=lerpf(surface,far_ridge,smoothstep(79.,119.,distance))
	return surface

var _footfalls:Dictionary={}
var _last_flush:=-1
var _worn:=false

## Both grass and ground use this cosmetic mask. Paint only actual movement.
## Distance sampling avoids frame-rate dependent wear and standing footprints.
func track_walks(snapshot:Dictionary):
	var scale:=MASK_RES/(2.*EXTENT)
	for walker in snapshot.people:
		if not walker.walking: continue
		var point:Vector2=walker.pos
		if point.distance_squared_to(_footfalls.get(walker.id,Vector2.INF))<.082: continue
		_footfalls[walker.id]=point
		var center:=(point+Vector2.ONE*EXTENT)*scale
		for y in range(int(center.y)-3,int(center.y)+4):
			for x in range(int(center.x)-3,int(center.x)+4):
				var r:=center.distance_squared_to(Vector2(x+.5,y+.5))
				if r>=8.: continue
				var old:=_wear.get_pixel(x,y).r
				if old>=.92: continue
				var amount:=.035*(1.-r*.125)
				_wear.set_pixel(x,y,Color(minf(.92,old+amount),0,0))
				_worn=true
	if _worn and snapshot.tick>=_last_flush+12:
		_wear_tex.update(_wear)
		_worn=false
		_last_flush=snapshot.tick

func saved_wear()->PackedByteArray:
	return _wear.get_data()

func restore_wear(data):
	_footfalls.clear()
	_last_flush=-1
	_worn=false
	_sites.clear()
	if data is PackedByteArray and data.size()==MASK_RES*MASK_RES:
		_wear.set_data(MASK_RES,MASK_RES,false,Image.FORMAT_L8,data)
	else:
		_wear.fill(Color.BLACK)

## Sites are only ever added. A restore clears or replaces the whole mask.
func set_sites(sites:Array):
	if sites==_sites and _wear_tex!=null: return
	if _wear==null:
		_wear=Image.create_empty(MASK_RES,MASK_RES,false,Image.FORMAT_L8)
	# Append-only growth need not rasterise the whole town repeatedly.
	# A restore clears the prefix. Repaint on any reordered anchor list.
	var first:=_sites.size()
	if first>sites.size() or _sites!=sites.slice(0,first): first=0
	_sites=sites.duplicate()
	var scale:=MASK_RES/(2.*EXTENT)
	for index in range(first,sites.size()):
		var site:Vector3=sites[index]
		var center:=(Vector2(site.x,site.y)+Vector2.ONE*EXTENT)*scale
		var radius:=maxf(.4,site.z)*scale
		var side:=radius*1.38+2.
		for y in range(maxi(0,floori(center.y-side)),mini(MASK_RES,ceili(center.y+side))):
			for x in range(maxi(0,floori(center.x-side)),mini(MASK_RES,ceili(center.x+side))):
				var r:=center.distance_to(Vector2(x+.5,y+.5))
				var level:=1.-smoothstep(.74*radius,1.38*radius,r)
				if level>_wear.get_pixel(x,y).r:
					_wear.set_pixel(x,y,Color(level,0,0))
	if _wear_tex==null:
		_wear_tex=ImageTexture.create_from_image(_wear)
	else:
		_wear_tex.update(_wear)

func _init_cover():
	if _wear_tex==null: set_sites([])
	var cover:=ShaderMaterial.new()
	cover.shader=preload("res://biome_cover.gdshader")
	materials["meadow"]=cover
	for mat in [cover,materials.ground]:
		mat.set_shader_parameter("wear_tex",_wear_tex)
		mat.set_shader_parameter("extent",EXTENT)

func _mesh_axis(value:float)->float:
	# Stretch only the final 20 rows into the distance. No extra triangles or
	# change to the metre scale of the near field, trail masks and roads.
	if not _wide: return value
	var outer:=maxf(0.,absf(value)-78.)
	return value+signf(value)*outer*outer*.48

func floor_mesh():
	var rim:=WIDE_RIM if _wide else EXTENT
	var step:=2.*EXTENT/TERRAIN_STEPS
	var n:=roundi(2.*rim/step)
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	var normals:=PackedVector3Array()
	var axis:=PackedFloat32Array()
	for i in n+1: axis.append(_mesh_axis(i*step-rim))
	for i in n+1:
		var z:=axis[i]
		for j in n+1:
			var x:=axis[j]
			var edge:=bank_distance(x,z)
			var wood:=smoothstep(-2.2,2.1,_forest_edge(x,z))
			var soil:=_sun_grass(x,z)
			vertices.append(Vector3(x,height(x,z),z))
			colors.append(Color(soil,1.-smoothstep(-.31,2.45,edge),wood,_clumps(x,z)))
	# Reuse grid neighbours for normals rather than evaluating height 4x per vertex.
	for i in n+1:
		for j in n+1:
			var a:=i*(n+1)+j
			var dx:float=vertices[a-mini(j,1)].y-vertices[a+mini(n-j,1)].y
			var dz:float=vertices[a-mini(i,1)*(n+1)].y-vertices[a+mini(n-i,1)*(n+1)].y
			if _wide:
				if absf(axis[j])>=78.: dx*=2.*step/(axis[mini(j+1,n)]-axis[maxi(j-1,0)])
				if absf(axis[i])>=78.: dz*=2.*step/(axis[mini(i+1,n)]-axis[maxi(i-1,0)])
			normals.append(Vector3(dx,2.*step,dz).normalized())
			if i<n and j<n:
				indices.append_array(PackedInt32Array([a,a+1,a+n+1,a+1,a+n+2,a+n+1]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var ground:=ArrayMesh.new()
	ground.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new()
	node.mesh=ground
	node.material_override=materials.ground
	root.add_child(node)
	# Restrict the water pass to a narrow strip instead of the full valley.
	var lake:=MeshInstance3D.new()
	var surface:=PlaneMesh.new()
	surface.size=Vector2(24.,228. if _wide else 2.*rim)
	surface.subdivide_width=45
	surface.subdivide_depth=180
	lake.mesh=surface
	lake.position=Vector3(-24.6,WATER_Y,0.)
	lake.material_override=materials.water
	lake.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lake)

func fir(p:Vector3,h:float):
	# A bent leader and overlapping fans keep the outer branches readable
	# against the clearing. Each layer has its own gaps and overhang.
	at(p,rand(0.,TAU))
	var shade:Color=pick([Color("344b39"),Color("31483e"),Color("475a40"),Color("41584b")])
	var bark:="bark" if materials.has("bark") else "matte"
	var lean:=Vector3(.028*h,0,.013*h)
	var lower:=Vector3.UP*h*.58
	bar(Vector3.DOWN*.2,lower,.029*h,"51392b",bark,"log")
	bar(lower,Vector3.UP*h*.985+lean,.019*h,"503824",bark,"cone")
	for i in 5:
		var foot:=Vector3(sin(i*2.37),0,cos(i*2.37))*.075*h
		bar(Vector3.UP*h*.079,foot-Vector3.UP*.04,.013*h,"574132",bark,"cone")
	for i in 9:
		var t:=float(i)/9.
		var y:=h*(.2+.76*t)
		var radius:=h*(.238-.191*t)
		var phase:=rand(0.,TAU)
		var count:=9-i/3
		var heart:=Vector3.UP*y+lean*t*t
		var peak:=heart+Vector3.UP*h*(.219-.073*t)
		for j in count:
			var a:=phase+(j+rand(-.16,.16))*TAU/count
			var d:=Vector3(cos(a),0,sin(a))
			var across:=d.cross(Vector3.UP)*radius*.39
			var shoot:=heart+rand(.73,1.24)*radius*d-Vector3.UP*h*rand(.014,.092)
			var elbow:=heart.lerp(shoot,.63)+Vector3.UP*radius*.21
			var colour:=shade*(.75+.48*t)*rand(.89,1.11)
			var left:=elbow-across
			var right:=elbow+across
			face(peak,left,elbow,colour,"needles")
			face(peak,elbow,right,colour*.9,"needles")
			face(peak,heart,left,colour*.78,"needles")
			face(peak,right,heart,colour*.88,"needles")
			face(left,shoot,elbow,colour*1.04,"needles")
			face(elbow,shoot,right,colour*.92,"needles")
			_sprigs(peak,shoot,across,colour)
			if i<4 and j%2==0:
				bar(heart,elbow,.005*h,"473729",bark,"cone")

func _sprigs(top:Vector3,end:Vector3,side:Vector3,col:Color):
	var branch:=end-top
	for k in 3:
		var t:=.32+k*.221
		var base:=top+branch*t
		var width:=side*(1.16-.7*t)
		for s in [-1.,1.]:
			var leaf:Vector3=base+branch*.27+width*s
			leaf.y-=side.length()*(.23+.14*sin(k*2.7+end.x))
			face(base-width*.56,leaf,base+width*.56,col*(.89+.224*t),"needles")

func birch(p: Vector3,h: float):
	at(p,rand(0,TAU))
	var tone: Color = pick([Color("aa723e"),Color("ad893f"),Color("7e874d"),Color("9e5833"),Color("a49854")])
	bar(Vector3.DOWN*.18,Vector3(.1,h*.86,.3),h*.021,"887450","bark" if materials.has("bark") else "matte","log")
	for i in 9:
		var a := i*2.4
		var b := Vector3(cos(a)*h*.16,h*(.42+i*.057),sin(a)*h*.16)
		bar(Vector3(0,h*(.22+i*.035),0),b,.055,"5e422c","matte","log")
		for j in 2:
			var at_branch := b+Vector3(rand(-.55,.55),rand(-.4,.4),rand(-.55,.55))
			var r := h*rand(.09,.15)
			ball(at_branch,Vector3(r*2.45,r*1.84,r*2.),tone*rand(.68,1.17),"leaves",Vector3(rand(0,.8),a,.35))
			for leaf in 7:
				var pos := at_branch+Vector3(rand(-r,r),rand(-r,r),rand(-r,r))
				face(pos+Vector3(-.25,0,.14),pos+Vector3(.16,.18,-.21),pos+Vector3(.13,-.25,.25),tone*rand(.8,1.32),"leaves")

func fern(p:Vector3,size:float):
	var col:Color=Color(pick(["667336","78873e","526b3a","8c8c42"]))
	for i in 8:
		var a:=i*2.4
		var d:=Vector3(sin(a),0,cos(a))
		var across:=d.cross(Vector3.UP)
		var reach:=size*rand(.55,1.14)
		var stem:=p
		for j in range(1,8):
			var t:=j/7.
			var q:=p+reach*(d*t*.74+Vector3.UP*(1.55*t-1.11*t*t))
			var w:=reach*(1.-t*.79)*.16
			face(stem-across*.009,stem+across*.009,q,col,"needles")
			for s in [-1,1]:
				var tip:Vector3=q+across*s*w+d*w*.7+Vector3.UP*.044
				var center:=stem.lerp(tip,.56)+Vector3.UP*.022
				face(stem,center,tip,col*(.61+.56*t),"needles")
				face(stem,q,center,col*(.48+.65*t),"needles")
				face(center,q,tip,col*(.78+.52*t),"needles")
			stem=q

func _spruce(p:Vector3,h:float,close:bool):
	at(p,rand(0.,TAU))
	var shade:Color=pick([Color("344938"),Color("334f43"),Color("415238"),Color("445440"),Color("28443b")])
	bar(Vector3.DOWN*.36,Vector3.UP*h*.9,h*.022,"503c2f","bark" if materials.has("bark") else "matte","cone")
	var levels:=7 if close else 5
	var steps:=8 if close else 6
	var radius:=rand(.18,.249)*h
	var top_lean:=Vector3(.026,0,-.014)*h
	for i in levels:
		var t:=float(i)/levels
		var y:=h*(.16+t*.76)
		var r:=radius*(1.-t*.935)
		var a:=rand(0,TAU)
		var bend:=top_lean*t*t
		var peak:=Vector3.UP*minf(y+h*(.273-.082*t),.955*h)+bend
		var last:=Vector3.ZERO
		for j in steps+1:
			var angle:=a+j*TAU/steps
			var d:=Vector3(sin(angle),0,cos(angle))
			var prev:=last
			last=d*r*(.77+.12*cos(angle*3.))+Vector3.UP*(y+.042*h)+bend
			if not j: continue
			var tone:=shade*(.69+t*.69)*rand(.89,1.08)
			var mid:=(prev+last)*.5
			var tip:=mid-Vector3.UP*rand(.028,.102)*h+(mid-Vector3.UP*mid.y-bend)*rand(.23,.78)
			face(prev,peak,tip,tone,"needles")
			face(tip,peak,last,tone*.88,"needles")
			if close:
				var upper:=mid.lerp(peak,.52)
				var elbow:=mid.lerp(tip,.42)+Vector3.UP*r*.21
				var side:=(last-prev)*.38
				face(upper,elbow-side,tip,tone*1.08,"needles")
				face(upper,tip,elbow+side,tone*.94,"needles")
				# Separate tips along each tier interrupt the conical outline.
				var spur:=tip.lerp(elbow,.34)+d*r*.27
				face(elbow,elbow+side,spur,tone*1.12,"needles")
				face(elbow-side,elbow,spur-side*1.43,tone*.91,"needles")
				if i<4 and h>4.: _sprigs(peak,tip,side*.73,tone)
	# A crooked, feathery leader instead of a tall smooth spike.
	if close:
		var crown:=Vector3.UP*h*.901+top_lean*.74
		var tip:=Vector3.UP*h+top_lean
		for i in 7:
			var d:=Vector3(sin(2.4*i),0,cos(2.4*i))
			var half:=d.cross(Vector3.UP)*h*.014
			var base:=crown.lerp(tip,i*.087)
			var end:=base+(d*1.25-Vector3.UP*.43)*h*(.045-.004*i)
			face(base-half,tip,end,shade*1.39,"needles")
			face(base+half,end,tip,shade*1.17,"needles")
		for i in 5:
			var root_pos:=Vector3(cos(i*1.27),0,sin(i*1.27))*h*.068
			bar(root_pos-Vector3.UP*.1,Vector3.UP*h*.066,h*.012,"503c2f","matte","log")

## Grow trees on the solid, low rock shelves, inside their collision area.
## The trees and the rock are culled together when they obscure the camera.
func grove(group:Node3D,center:Vector3,radius:Vector2)->float:
	var original:=root
	root=group
	var tallest:=0.
	var count:=clampi(ceili(radius.x*radius.y*1.48),3,11)
	var birches:=rng.randf()<.45
	for i in count:
		var t:=sqrt((i+.12)/count)
		var theta:=i*2.399+center.x
		var location:=center+Vector3(cos(theta)*(radius.x-.32),0,sin(theta)*(radius.y-.32))*t
		var h:=rand(4.75,7.56)*(1.-.46*t)
		if i==0: h*=1.24
		if birches and i%3==1:
			birch(location,h)
		else:
			_spruce(location,h,true)
		tallest=maxf(tallest,h*1.12)
	flush()
	at()
	root=original
	return tallest

func _forest_tile(x0:float,z0:float):
	# A limited number of batched canopy groups allow camera-frustum culling.
	var limit:=76. if _wide else 54.
	for i in 57:
		var x:=rand(x0,x0+CANOPY_TILE)
		var z:=rand(z0,z0+CANOPY_TILE)
		var bank:=bank_distance(x,z)
		if maxf(absf(x),absf(z))>limit or bank<2.: continue
		var margin:=_interior(x,z)
		if _wide and margin>15. and i%2: continue
		var lip:=_forest_edge(x,z)
		if lip<0.: continue
		# Older trees form the back of each grove, with shorter saplings on
		# the winding edge. Birches grow in pockets rather than singly.
		var grove:=_sun_grass(x,z)
		if grove<.15 and i%3: continue
		var p:=Vector3(x,height(x,z),z)
		var close:=margin<11. or (x< -24. and x> -39. and absf(z)<28.)
		var h:=rand(4.8,10.1)*lerpf(.43,1.,smoothstep(.0,4.7,lip))
		h*=lerpf(.43,1.,smoothstep(1.7,14.,bank))
		if z>23. and z<32.: h*=.68
		if close and grove>.70 and rng.randf()<.51: birch(p,h*.87)
		else: _spruce(p,h,close)
	for i in 8:
		var x:=rand(x0,x0+CANOPY_TILE)
		var z:=rand(z0,z0+CANOPY_TILE)
		if maxf(absf(x),absf(z))>limit+2. or _interior(x,z)<13. or bank_distance(x,z)<5.: continue
		var h:=rand(1.43,6.6)
		at(Vector3(x,height(x,z),z),rand(0,TAU))
		var radius:=rand(1.48,3.8)
		var rock:String=pick(["57524a","706253","6e675d","544c45"])
		if _wide:
			ball(Vector3(0,h*.16,0),Vector3(radius*1.86,h*1.44,radius*1.51),rock,"matte",Vector3(.1*i,.4,.32))
			ball(Vector3(radius*.69,-.38,.05),Vector3(radius*1.18,h*1.32,radius),Color(rock)*.82,"matte",Vector3(.65,1.3,.15*i))
		else:
			post(Vector3(0,h*.23,0),radius,h,rock,"matte","log")
	at()
	flush()

func _cover_tile(x0:float,z0:float):
	at()
	# The broad clumps are also baked into the ground mesh alpha channel.
	# Long stems are concentrated in swathes with a quiet, low grazing edge.
	var attempts:=690 if _wide and absf(z0+12.)>24. else 990
	for i in attempts:
		var x:=rand(x0,x0+CANOPY_TILE)
		var z:=rand(z0,z0+CANOPY_TILE)
		var edge:=bank_distance(x,z)
		if edge<.46 or _interior(x,z)>9.: continue
		var clump:=_clumps(x,z)
		if clump<.46 and i%9: continue
		var wet:=1.-smoothstep(.9,4.2,edge)
		var dry:=smoothstep(.25,.87,_sun_grass(x,z))*(1.-wet)
		var fullness:=smoothstep(.38,.93,clump)
		var meadow:=Color("547455").lerp(Color("879048"),dry)
		var tips:=meadow.lerp(Color("bc9a58"),dry*fullness)
		var size:=rand(.155,.287)*(1.+fullness*.82)
		var lean:=Vector3(.051+.076*fullness,0,.026)
		for j in 7:
			var u:=x+rand(-.39,.39)
			var w:=z+rand(-.31,.31)
			var p:=Vector3(u,height(u,w)-.018,w)
			var a:=rand(0.,TAU)
			var d:=Vector3(sin(a),0,cos(a))
			var width:=d.cross(Vector3.UP)*rand(.021,.055)
			var q:=p+lean+d*rand(.063,.21)+Vector3.UP*rand(.63,.99)*size
			face(p-width,p+width,q,tips*rand(.8,1.08),"meadow",true)
		if fullness<.58 or i%5: continue
		# Dense oat heads and cream yarrow share a stem with the blades.
		# Keep them low so that a worker always reads above the grass.
		var seed:=dry>.44
		var colour:=Color("c49c59") if seed else Color("ceb983")
		for j in 4:
			var px:=x+rand(-.29,.29)
			var pz:=z+rand(-.31,.31)
			var p:=Vector3(px,height(px,pz)-.01,pz)
			var q:=p+lean+Vector3(rand(-.047,.047),size+rand(.026,.11),.03)
			var stalk:=Vector3(.016,0,.012) if j%2 else Vector3(-.011,0,.018)
			face(p-stalk,p+stalk,q,meadow.lerp(colour,.51),"meadow",true)
			var across:=Vector3(.034,.009,.021)
			if seed:
				var head:=q+lean*.42+Vector3.UP*.126
				var mid:=q.lerp(head,.53)
				face(mid-across,q,mid+across,colour*.82,"meadow")
				face(mid-across,mid+across,head,colour,"meadow")
			else:
				var spread:=Vector3(-.031,0,.06)
				face(q-across,q+across,q+spread,colour,"meadow")
				face(q+across,q-across,q-spread,colour*.9,"meadow")
				face(q-spread,q+spread,q+Vector3.UP*.044,colour*.89,"meadow")
	# Leaf litter collects in sheltered folds along the edges of the wood.
	for i in 36:
		var center:=Vector2(rand(x0,x0+CANOPY_TILE),rand(z0,z0+CANOPY_TILE))
		if bank_distance(center.x,center.y)<.8 or _interior(center.x,center.y)>9.: continue
		if _forest_edge(center.x,center.y)<-3. and _clumps(center.x,center.y)<.82: continue
		for j in 9:
			var x:=center.x+rand(-.73,.73)
			var z:=center.y+rand(-.44,.44)
			var p:=Vector3(x,height(x,z)+.011,z)
			var d:=Vector3(sin(i+j),0,cos(i+j))*rand(.054,.135)
			var mid:=p+Vector3.UP*.018
			var w:=d.cross(Vector3.UP)*.42
			var color:=Color(pick(["86562d","976339","77432e","a1824a","706139"]))
			for s in [-1,1]:
				face(p-d,p+s*w,mid,color*.78,"matte")
				face(mid,p+s*w,p+d,color,"matte")
	var first:=root.get_child_count()
	flush()
	for i in range(first,root.get_child_count()):
		var mesh:=root.get_child(i) as GeometryInstance3D
		if mesh: mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _landing(side:float,z:float)->bool:
	return side>0. and (absf(z-5.)<1.6 or absf(z+21.35)<1.9 or absf(z-19.)<1.6)

func _banks():
	at()
	var rocks_end:=64. if _wide else 49.
	var reeds_end:=62. if _wide else 41.
	for side in [1.,-1.]:
		# Shelves of tilted, moss-capped rock taper into softer reed beds.
		for i in 37:
			var center:=rand(-rocks_end,rocks_end)
			var lean:=rand(-.35,.35)
			var width:=rand(.56,1.56)
			var scale:=rand(.34,.62) if side>0. else rand(.62,1.15)
			var stone:Color=Color(pick(["857559","80755c","544e43","585c56","6c6758"]))
			for j in 8:
				var k:=rand(-1.,1.)
				var z:=center+k*width
				if _landing(side,z): continue
				var x:float=(shore(z) if side>0. else west_bank(z))+rand(-.44,1.06)*side
				var r:=scale*(1.-absf(k)*.65)*rand(.64,1.13)
				var p:=Vector3(x,height(x,z)-.06,z)
				var rot:=Vector3(rand(-.26,.24),lean,.38*side)
				ball(p,Vector3(1.9,1.18,1.52)*r,stone.darkened(rand(.0,.17)),"matte",rot)
				if r>.38 and p.y>WATER_Y:
					ball(p+Vector3.UP*r*.126,Vector3(1.68,1.02,1.34)*r,"5c623d","matte",rot)
		for i in 238:
			var z:=rand(-reeds_end,reeds_end)
			if _landing(side,z) or cos(z*.91)+.57*sin(z*1.83)<.05: continue
			var x:float=(shore(z) if side>0. else west_bank(z))+rand(-.32,.71)*side
			var p:=Vector3(x,height(x,z)-.13,z)
			var tip:=p+Vector3(rand(-.07,.19),rand(.79,1.34),rand(-.15,.15))
			bar(p,tip,.019,"948552")
			if i%2: bar(tip-Vector3.UP*.33,tip-Vector3.UP*.067,.048,"75462b")
			for j in 6:
				var d:=Vector3(sin(j),0,cos(j))
				var top:=p+d*rand(.07,.38)+Vector3.UP*rand(.45,1.22)
				var w:=d.cross(Vector3.UP)*.059
				face(p-w,p+w,top,pick(["7d8049","606933","9a8f52"]),"grass",true)
		for i in 39:
			var z:=rand(-reeds_end,reeds_end)
			if _landing(side,z) or sin(z*.83)<-.36: continue
			var x:float=(shore(z) if side>0. else west_bank(z))+rand(1.,1.45)*side
			fern(Vector3(x,height(x,z),z),rand(.51,.89))
		flush()
	for i in 92:
		var x:=rand(-15.,64. if _wide else 34.)
		var z:=rand(-65.,66.) if _wide else rand(-30.,30.)
		if bank_distance(x,z)<.3 or _interior(x,z)<3.8: continue
		for k in 5:
			var q:=Vector3(x+rand(-.68,.68),0,z+rand(-.51,.51))
			q.y=height(q.x,q.z)
			var r:=rand(.18,.75)
			var rot:=Vector3(rand(-.34,.4),rand(-.61,.62),.1)
			ball(q,Vector3(1.7,1.,1.4)*r,pick(["676056","565342","544c3c"]),"matte",rot)
			ball(q+Vector3.UP*r*.11,Vector3(1.52,.89,1.2)*r,"50562e","matte",rot)
		fern(Vector3(x,height(x,z),z),rand(.49,.91))
	flush()

func build():
	_init_cover()
	# Landscape materials are batched separately from close-up architecture.
	# Detail comes from grouped silhouettes, not costly hidden cylinder faces.
	primitives.ball.radial_segments=7
	primitives.ball.rings=3
	for shape in ["log","cone","tube"]:
		primitives[shape].radial_segments=6
		primitives[shape].rings=0
	floor_mesh()
	var border:=3 if _wide else 2
	for i in range(-2,border+1):
		for j in range(-border,border+1):
			_forest_tile((i-.5)*CANOPY_TILE,(j-.5)*CANOPY_TILE)
	var north:=-72. if _wide else -36.
	for i in range(4 if _wide else 3):
		for j in range(6 if _wide else 3):
			_cover_tile(-24.+i*CANOPY_TILE,north+j*CANOPY_TILE)
	_banks()
