extends MeshInstance3D
## An independent trial field gives the exact HQ route after placement.
## Reuse the same mesh until the cursor or the walkable topology changes.
const Grid=preload("res://colony/grid.gd")
var route:Array[Vector2i]=[]
var _signature:=[]
var _mesh:=ImmediateMesh.new()

func _init():
	mesh=_mesh
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	material_override=mat
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible=false

func _block(grid:Grid,p:Vector2i,spec:Dictionary):
	grid.block_box(p-Vector2i((int(spec.w)-1)/2,(int(spec.d)-1)/2),p+Vector2i(int(spec.w)/2,int(spec.d)/2))

func project(s:Dictionary,defs:Dictionary,cell:Vector2i,spec:Dictionary):
	var key:=[cell,spec.w,spec.d,s.buildings.size()]
	for site in s.buildings: key.append(site.pos)
	for wall in s.barriers:
		if wall.kind!="gate": key.append(wall.pos)
	if _signature==key:
		visible=not route.is_empty()
		return
	_signature=key
	_mesh.clear_surfaces()
	route.clear()
	visible=false
	var grid:=Grid.new(defs.map)
	var start:=cell+Vector2i(0,int(spec.d)/2+1)
	var hq:Dictionary=s.buildings[0]
	var end:=Vector2i(hq.pos)+Vector2i(0,int(hq.d)/2+1)
	if not grid.open(start) or not grid.open(cell-Vector2i(int(spec.w)/2,int(spec.d)/2)) or not grid.open(cell+Vector2i(int(spec.w)/2,int(spec.d)/2)): return
	for site in s.buildings: _block(grid,Vector2i(site.pos),site)
	for src in s.sources: grid.block(Vector2i(src.pos),Vector2i.ONE*int(defs.map.source_radius))
	for cache in s.caches: grid.block(Vector2i(cache.pos),Vector2i.ONE)
	for rect in defs.valley.blocked:
		grid.block(Vector2i(rect.point[0],rect.point[1]),Vector2i(rect.extent[0],rect.extent[1]))
	for wall in s.barriers:
		if wall.kind!="gate": grid.block(wall.pos,Vector2i.ZERO)
	_block(grid,cell,spec)
	if not grid.reachable(start,end): return
	var cursor:=grid.index(start)
	var goal:=grid.index(end)
	while cursor!=goal:
		route.append(grid.point(cursor))
		cursor=grid.next_cell(cursor,goal)
	route.append(end)
	_draw_route()
	visible=true

func _draw_route():
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in route.size():
		var p:=Vector3(route[i].x,.143,route[i].y)
		var last:=i==route.size()-1
		var step:=Vector2.UP if last else Vector2(route[i+1]-route[i]).normalized()
		var ahead:=Vector3(step.x,0,step.y)
		var side:=ahead.cross(Vector3.UP)
		# A gold diamond highlights the new doorway. Mint arrows run home.
		var marker:=i==0 or last
		for outline in [true,false]:
			var radius:=(.47 if marker else .34)-(.085 if not outline else 0.)
			var center:=p if outline else p+Vector3.UP*.008
			var tail:=center-ahead*radius if marker else center-ahead*.05
			var tip:=center+ahead*radius
			var wing:=center if marker else center-ahead*radius*.75
			_mesh.surface_set_color(Color("143033") if outline else Color("ffcd68") if i==0 else Color("87ffe0"))
			for signum in [-1,1]:
				_mesh.surface_add_vertex(tip)
				_mesh.surface_add_vertex(wing+side*radius*signum)
				_mesh.surface_add_vertex(tail)
	_mesh.surface_end()
