extends Node3D
## Finished runs are batched across the map. Only the leaves of a gate need a
## moving pivot. All animation phases are derived from simulation snapshots.
const Geometry=preload("res://geometry.gd")
const DIRECTIONS:=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const TONES:=["70472f","915c39","79452a","835135","a06b44","885737"]
const IRON:="51443b"
const FLASH:={"short":"ef9b42","blocked":"f95543","keep":"aecec9","good":"5bffc4","undo":"ff9564"}
var _land
var _materials:Dictionary={}
var _fixed:Node3D
var _ghost:Node3D
var _leaves:Dictionary={}
var _old:Dictionary={}
var _quote:=[]
var _ghost_dirty:=true
var _plan:=[]

# The unpaid tail is drawing assistance only. It never becomes a queued
# command, even when a delivery makes the remaining cells affordable.
func retain_plan(quote:Dictionary):
	_plan.clear()
	for piece in quote.get("segments",[]):
		if piece.status=="short": _plan.append(piece.duplicate())
	_ghost_dirty=true

func clear_plan():
	if _plan.is_empty(): return
	_plan.clear()
	_ghost_dirty=true

func setup():
	var scene=get_parent()
	while scene!=null and not ("land" in scene and "materials" in scene): scene=scene.get_parent()
	if scene!=null:
		_land=scene.land
		_materials=scene.materials.duplicate()
	for k in ["planks","steel","matte","glow","ghost"]:
		if _materials.has(k): continue
		var m:=StandardMaterial3D.new()
		m.vertex_color_use_as_albedo=true
		m.roughness=.92
		if k=="ghost":
			m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color=Color(1.,1.,1.,.79)
		_materials[k]=m

func _at(p:Vector2i) -> Vector3:
	return Vector3(p.x,_land.height(p.x,p.y) if _land else 0.,p.y)

func _vertical(p:Vector2i,tiles:Dictionary) -> bool:
	var horizontal:=int(tiles.has(p+Vector2i.LEFT))+int(tiles.has(p+Vector2i.RIGHT))
	var vertical:=int(tiles.has(p+Vector2i.UP))+int(tiles.has(p+Vector2i.DOWN))
	return vertical>horizontal

func _replace(node:Node3D) -> Node3D:
	if node:
		node.hide()
		node.queue_free()
	var batch:=Node3D.new()
	add_child(batch)
	return batch

func _gate(g,row:Dictionary,tiles:Dictionary):
	var p:Vector2i=row.pos
	var yaw:=PI*.5 if _vertical(p,tiles) else 0.
	g.at(_at(p),yaw)
	for sign_x in [-1,1]:
		var x:float=sign_x*.493
		g.box(Vector3(x,1.08,0.),Vector3(.158,2.38,.22),"704126","planks")
		g.box(Vector3(x,2.28,0.),Vector3(.203,.091,.268),"a5673d","planks")
		for height in [.22,1.22,2.08]:
			g.box(Vector3(x,height,0.),Vector3(.184,.088,.253),IRON,"steel")
			g.bar(Vector3(x,height,-.134),Vector3(x,height,.134),.024,"999283","steel")
		g.beam(Vector3(x,1.91,.0),Vector3(sign_x*.263,2.17,.0),.087,.097,"9a6745","planks")
	g.box(Vector3(0.,2.193,0.),Vector3(1.38,.163,.232),"794628","planks")
	g.box(Vector3(0.,2.301,0.),Vector3(1.488,.074,.32),"49685e","steel",Vector3(.03,0.,0.))
	for k in 6:
		g.box(Vector3(-.351+.14*k,2.195,.122),Vector3(.068,.135,.017),"efb442","matte",Vector3(0.,0.,-.27))
	g.box(Vector3(.485,1.77,.22),Vector3(.146,.209,.118),"ffd280","glow")
	for h in [1.667,1.876]: g.box(Vector3(.485,h,.22),Vector3(.198,.046,.169),IRON,"steel")
	var pivot:=Node3D.new()
	pivot.transform=Transform3D(Basis(Vector3.UP,yaw),_at(p))
	_fixed.add_child(pivot)
	var leaf:=Node3D.new()
	leaf.position.x=-.418
	pivot.add_child(leaf)
	_leaves[p]=leaf
	var wing=Geometry.new(leaf,_materials,421)
	for j in 6:
		var outer:bool=j%3==0 or j==5
		var h:=1.52-absf(j-2.5)*.032
		if row.hp*2<row.max_hp and j==2: h*=.68
		wing.box(Vector3(.086+j*.13,.09+h*.5,0.),Vector3(.119,h,.083),
			"80502f" if outer else "915d38","planks")
	for h in [.296,1.243]:
		for side in [-1,1]:
			wing.box(Vector3(.414,h,side*.063),Vector3(.816,.089,.056),IRON,"steel")
			for x in [.068,.416,.745]:
				wing.post(Vector3(x,h,.094*side),.019,.038,"d6b890","steel")
		wing.post(Vector3(.003,h,0.),.041,.209,"8f7a58","steel")
	wing.beam(Vector3(.072,.317,.083),Vector3(.774,1.267,.083),.084,.055,"b48557","planks")
	wing.box(Vector3(.697,.906,.094),Vector3(.172,.069,.061),"342f2b","steel")
	wing.flush()

func _post(g,p:Vector2i,pale:bool,h:float,scar:bool):
	var r:=.127 if pale else .089
	var tone:String=g.pick(TONES)
	g.post(Vector3(0.,h*.5-.04,0.),r,h+.15,tone,"planks","log")
	g.post(Vector3(0.,h+.044,0.),r*.765,.026,"c39562","planks")
	g.post(Vector3(0.,.062,0.),r*1.12,.224,"493b30","planks")
	if pale:
		g.post(Vector3(0.,h+.156,0.),r*.79,.219,"b48254","planks","cone")
	if posmod(p.x+2*p.y,4)==0:
		for j in 3: g.post(Vector3(0.,h-.18+.022*j,0.),r*.89,.021,"b09b69","matte")
	if scar:
		g.box(Vector3(0.,h*.86,.0),Vector3(.29,.094,.28),"b34e2c","steel",Vector3(.04,0.,.09))
		g.box(Vector3(.07,.063,.17),Vector3(.35,.059,.071),"c49764","planks",Vector3(0.,.92,.1))

func _rail(g,p:Vector2i,axis:Vector2i,length:float,pale:bool,scar:bool):
	g.at(_at(p),-atan2(float(axis.y),float(axis.x)))
	var offset:float=(_at(p+axis).y-_at(p).y)*length
	var top:=1.214 if pale else .924
	for h in [.434,top]:
		if scar and h>.6:
			g.beam(Vector3(0.,h,.088),Vector3(.37*length,h-.24,.10),.121,.072,"ab7348","planks")
			continue
		g.beam(Vector3(-.018,h,.07),Vector3(length+.017,h+offset,.07),.134,.071,g.pick(TONES),"planks")
		g.bar(Vector3(.0,h,.092),Vector3(.0,h,.119),.022,"64564c","steel")
	if pale:
		var logs:=maxi(1,roundi(length*4.))
		for j in range(1,logs+1):
			var x:float=j*length/(logs+1.)
			var h:float=g.rand(1.43,1.697)+offset*x/length
			if scar and j==2: h*=.54
			g.post(Vector3(x,h*.5-.047,-.034),.115,h+.144,g.pick(TONES),"planks","log")
			g.post(Vector3(x,h+.117,-.034),.091,.191,"b88657","planks","cone")
	elif length>.65 and not scar and posmod(p.x+3*p.y,3)==1:
		g.beam(Vector3(.037,.37,-.061),Vector3(.95,.966+offset,-.061),.108,.061,"6e4933","planks")

func _assemble(rows:Array):
	_fixed=_replace(_fixed)
	_leaves.clear()
	_old.clear()
	var g=Geometry.new(_fixed,_materials,177)
	var tiles:={}
	for row in rows:
		tiles[row.pos]=row
		_old[row.pos]=[row.kind,row.hp*2<row.max_hp,row.get("pending",false)]
	for row in rows:
		var p:Vector2i=row.pos
		if row.get("pending",false):
			g.at(_at(p),PI*.5 if _vertical(p,tiles) else 0.)
			# Short layout stakes and stacked timber distinguish reserved
			# sections from a finished rail or a functioning gate leaf.
			for side in [-1,1]:
				g.post(Vector3(side*.378,.217,0),.059,.558,"795238","planks")
				g.post(Vector3(side*.378,.462,0),.062,.087,"e8b453","matte")
			g.box(Vector3(0,.387,0),Vector3(.848,.052,.045),"d7bb88","matte")
			for z in [-.135,.135]:
				g.box(Vector3(0,.112,z),Vector3(.854,.124,.119),"976641","planks")
			continue
		if row.kind=="gate":
			_gate(g,row,tiles)
			continue
		var pale:bool=row.kind=="palisade"
		var damaged:bool=row.hp*2<row.max_hp
		g.rng.seed=177+p.x*331+p.y*577
		g.at(_at(p))
		_post(g,p,pale,(1.636 if pale else 1.105)+g.rand(-.074,.095),damaged)
		var neighbors:=0
		for d in DIRECTIONS:
			if not tiles.has(p+d): continue
			neighbors+=1
			var gate:bool=tiles[p+d].kind=="gate"
			if gate or d==Vector2i.RIGHT or d==Vector2i.DOWN:
				_rail(g,p,d,.534 if gate else 1.,pale,damaged)
		if neighbors==0:
			_rail(g,p,Vector2i.RIGHT,.42,pale,damaged)
			_rail(g,p,Vector2i.LEFT,.42,pale,damaged)
	g.flush()
	_ghost_dirty=true

func _preview(segments:Array):
	_ghost=_replace(_ghost)
	_ghost_dirty=false
	_quote=segments.duplicate(true)
	if not _plan.is_empty():
		var active:={}
		for part in segments: active[part.pos]=true
		segments=segments.duplicate()
		for part in _plan:
			if not active.has(part.pos) and not _old.has(part.pos): segments.append(part)
	if segments.is_empty(): return
	var g=Geometry.new(_ghost,_materials,14)
	var all:=_old.duplicate()
	for segment in segments: all[segment.pos]=true
	for segment in segments:
		var p:Vector2i=segment.pos
		var tint:String=FLASH[segment.status]
		g.at(_at(p)+Vector3.UP*.105,PI*.5 if _vertical(p,all) else 0.)
		for side in [-1.,1.]:
			g.box(Vector3(side*.43,.011,0.),Vector3(.051,.033,.921),tint,"ghost")
			g.box(Vector3(0.,.011,side*.43),Vector3(.828,.033,.051),tint,"ghost")
		if segment.status=="keep": continue
		if segment.status=="short":
			# Parallel diagonals clipped to the square, distinct even without
			# colour from the X of a blocked or cancelled segment.
			for k in range(-2,3):
				var d:=k*.142
				g.box(Vector3(d,.051,d),Vector3(.072,.048,1.141-absf(d)*2.828),tint,"ghost",Vector3(0.,-.7854,0.))
		elif segment.status in ["blocked","undo"]:
			for sign_x in [1.,-1.]:
				g.box(Vector3(0.,.061,0.),Vector3(.08,.063,1.016),tint,"ghost",Vector3(0.,sign_x*.79,0.))
		if segment.get("suggested",false) and segment.kind!="gate":
			for side in [-1.,1.]:
				g.box(Vector3(.449*side,1.03,0.),Vector3(.095,2.042,.118),"ffd372","ghost")
			g.box(Vector3(0.,2.05,0.),Vector3(1.195,.132,.136),"ffd372","ghost")
		if segment.status=="undo": continue
		if segment.kind=="gate":
			for x in [-.46,.46]:
				g.box(Vector3(x,1.058,0.),Vector3(.151,2.116,.162),tint,"ghost")
			g.box(Vector3(0.,2.143,0.),Vector3(1.375,.132,.179),tint,"ghost")
			g.box(Vector3(0.,1.777,0.),Vector3(.776,.083,.162),tint,"ghost")
		else:
			var h:=1.46 if segment.kind=="palisade" else .938
			g.box(Vector3(0.,h*.5,.0),Vector3(.122,h+.119,.122),tint,"ghost")
			g.box(Vector3(0.,h-.126,.06),Vector3(.874,.114,.061),tint,"ghost")
			g.box(Vector3(0.,.338,.06),Vector3(.777,.078,.061),tint,"ghost")
	g.flush()
	for child in _ghost.get_children(): child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func sync(snapshot:Dictionary,preview:Dictionary):
	var rows:Array=snapshot.get("barriers",[])
	var changed:=_old.size()!=rows.size()
	if not changed:
		for row in rows:
			var before:Array=_old.get(row.pos,[])
			if before.is_empty() or before[0]!=row.kind or before[1]!=(row.hp*2<row.max_hp) or before[2]!=row.get("pending",false):
				changed=true
				break
	if changed:
		_assemble(rows)
		for i in range(_plan.size()-1,-1,-1):
			if _old.has(_plan[i].pos): _plan.remove_at(i)
	for row in rows:
		if row.kind=="gate" and _leaves.has(row.pos):
			_leaves[row.pos].rotation.y=-smoothstep(.0,1.,row.lift)*1.577
	var segments:Array=preview.get("segments",[])
	if _ghost_dirty or segments!=_quote: _preview(segments)
