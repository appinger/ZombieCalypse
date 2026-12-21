extends RefCounted
const SiteGrid=preload("res://site_grid.gd")
## The scene cache is disposable. Only simulation snapshots decide what exists.
const Buildings=preload("res://play_buildings.gd")
const Land=preload("res://landscape.gd")
const Geometry=preload("res://geometry.gd")
var scene:Node3D
var library:Dictionary
var buildings:Array=[]
var sources:Array=[]
var preview:Node3D
var shape:MeshInstance3D
var grid:MeshInstance3D
var access:=preload("res://site_access.gd").new()
var ghost_material:=StandardMaterial3D.new()
var footprint_material:=ShaderMaterial.new()
var preview_kind:=""
var bounds:Dictionary
var prototypes:Dictionary={}
var foundation_texture:ImageTexture

func _init(world:Node3D,area:Dictionary):
	scene=world
	scene.content.add_child(access)
	library=scene.materials
	bounds=area
	ghost_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	ghost_material.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_ALWAYS
	footprint_material.shader=preload("res://footprint.gdshader")
	shape=_plane(footprint_material)
	grid=_plane(footprint_material.duplicate())
	grid.material_override.set_shader_parameter("map_grid",true)
	grid.scale=Vector3(area.max_x-area.min_x+1,1,area.max_z-area.min_z+1)
	grid.position=Vector3((area.max_x+area.min_x)*.5,.083,(area.max_z+area.min_z)*.5)

func _plane(mat:Material)->MeshInstance3D:
	var mesh:=PlaneMesh.new()
	mesh.size=Vector2.ONE
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	item.material_override=mat
	item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.visible=false
	scene.content.add_child(item)
	return item

func _at(p:Vector2)->Vector3:
	return Vector3(p.x,scene.land.height(p.x,p.y),p.y)

func _new_node(p:Vector2)->Node3D:
	var node:=Node3D.new()
	scene.content.add_child(node)
	node.position=_at(p)
	return node

func _patch(source:Dictionary):
	var base:=_new_node(source.pos)
	var fruit:=Node3D.new()
	base.add_child(fruit)
	var geo:=Geometry.new(base,library,150+source.id)
	var loadable:=Geometry.new(fruit,library,581+source.id)
	if source.kind=="wood":
		var cluster:=Land.new(base,library,721+source.id)
		cluster.fir(Vector3(-.69,0,-.52),6.87)
		cluster.fir(Vector3(.81,0,-.71),5.41)
		cluster.fir(Vector3(.6,0,.61),3.29)
		cluster.at()
		for i in 9:
			var t:=i*2.39
			var pos:=Vector3(cos(t),.039,sin(t))*cluster.rand(.73,1.35)
			cluster.fern(pos,cluster.rand(.37,.84))
			var apex:=Vector3(-.69,.67,-.52)
			var foot:=Vector3(-.69,.018,-.52)+Vector3(cos(t),0,sin(t))*cluster.rand(.36,.79)
			cluster.bar(apex,foot,.079,"493423","bark","cone")
		cluster.flush()
		geo.post(Vector3(-.72,.24,.68),.34,.54,"654332","planks")
		geo.post(Vector3(-.72,.518,.68),.307,.028,"b88c57","planks")
		for i in 6:
			var end:=Vector3(.34+(i%3)*.249,.121+(i/3)*.224,1.05)
			loadable.bar(end-Vector3(.45,0,1.16),end,.126,"553721","planks")
			loadable.bar(end,end+Vector3.BACK*.019,.104,"c1945e","planks")
	else:
		for i in 9:
			var p:=Vector3(sin(i*2.39),0,cos(i*2.39))*(.32 if i<3 else .97)
			var crown:=p+Vector3(0,geo.rand(.51,1.02),0)
			geo.bar(p,crown,.05,"543623")
			for j in 9:
				var pos:=crown+Vector3(geo.rand(-.3,.3),geo.rand(-.17,.23),geo.rand(-.26,.26))
				var leaf=geo.pick(["617737","344e28","586a32","758343"])
				geo.ball(pos,Vector3(.62,.48,.56),leaf,"bush",Vector3(.46,i,j*.9))
				for n in 9:
					var angle:=j*1.26+n*2.4
					var radial:=Vector3(cos(angle),0,sin(angle))
					var mid:=pos+radial*.215+Vector3.UP*(n%3-1)*.113
					var span:=radial.cross(Vector3.UP)*.061
					var tip:=mid+radial*.144+Vector3.UP*(.121-.048*(n%4))
					geo.face(mid-span,tip,mid+span,leaf,"bush")
				var d:=Vector3(cos(j*2.4),.84,sin(j*2.4))
				for k in 3:
					var f:=pos+d*.224+Vector3(k*.074-.074,k%2*.075,0.)
					loadable.ball(f,Vector3.ONE*.091,geo.pick(["b83820","d44b24","932a1a"]))
	for i in 18:
		var p:=Vector3(cos(i),.04,sin(i))*geo.rand(.96,1.49)
		geo.ball(p,Vector3(.37,.23,.26)*geo.rand(.65,1.15),geo.pick(["655943","807465","605544"]))
		if i%2==0:
			var top:=p+Vector3(.032,geo.rand(.215,.47),-.05)
			geo.bar(p,top,.009,"607139")
			for j in 6:
				var ray:=Vector3(cos(j*TAU/6.),0,sin(j*TAU/6.))
				var tangent:=ray.cross(Vector3.UP)*.023
				geo.face(top,top+ray*.078+tangent+Vector3.UP*.027,top+ray*.078-tangent+Vector3.UP*.027,"d8c789" if source.kind=="wood" else "eee8d1")
			geo.ball(top+Vector3.UP*.018,Vector3(.064,.048,.068),"d98b2f")
	geo.flush()
	loadable.flush()
	sources.append(fruit)

func update(snapshot:Dictionary):
	var added:bool=buildings.size()!=snapshot.buildings.size()
	var changed:=added
	for src in snapshot.sources:
		if sources.size()<=src.id: _patch(src)
		sources[src.id].visible=src.stock>0
	for site in snapshot.buildings:
		var stage:=3+int(site.level) if site.ready else clampi(int(site.progress*4.),0,3)
		if buildings.size()<=site.id: buildings.append({"stage":-1})
		var old:Dictionary=buildings[site.id]
		var lantern:=bool(site.get("lantern",false))
		var auto_work:=bool(site.get("automated",false))
		if old.stage==stage and old.get("lantern",false)==lantern and old.get("automated",false)==auto_work:
			if site.ready and site.kind=="garden" and old.stock!=site.stock:
				old.stock=site.stock
				old.art.set_stock(site.stock,site.limit)
			continue
		changed=true
		if old.has("node"):
			for k in range(scene.lights.size()-1,-1,-1):
				if scene.lights[k].get_meta("site",-1)==site.id:
					scene.lights[k].queue_free()
					scene.lights.remove_at(k)
					scene.points.remove_at(k)
			old.node.visible=false
			old.node.queue_free()
		var node:=_new_node(SiteGrid.position(site))
		var key:String=site.kind+str(stage)+"_"+str(int(lantern))+str(int(auto_work))
		# Reuse meshes for repeatable structures, never regenerate them each frame.
		if prototypes.has(key):
			var cached:Dictionary=prototypes[key]
			for child in cached.node.get_children():
				node.add_child(child.duplicate())
			buildings[site.id]={"node":node,"stage":stage,"lantern":lantern,"automated":auto_work,"contacts":cached.contacts}
			continue
		var art:=Buildings.new(node,library,639+site.id)
		art.make(site.kind,site.ready,stage,site.level,site)
		buildings[site.id]={"node":node,"stage":stage,"art":art,"stock":site.stock,"lantern":lantern,"automated":auto_work,"contacts":art.ground_contacts}
		if stage>=4:
			if site.kind=="garden":
				art.set_stock(site.stock,site.limit)
			# Only unlit assemblies can be copied without cloning effects.
			if stage==5 and site.kind=="depot" and not auto_work and art.lamp_points.is_empty() and art.chimneys.is_empty() and art.pennants.is_empty():
				prototypes[key]=buildings[site.id]
			for point in art.lamp_points:
				scene.add_lamp(point,node.position)
				scene.lights.back().set_meta("site",site.id)
			if site.kind=="tent" and site.id==0:
				scene.effects=preload("res://atmosphere.gd").new(art,Buildings.HEARTH)
				for other in range(1,buildings.size()):
					_add_smoke(other)
			else:
				if old.has("node"):
					for i in range(scene.effects.smoke.size()-1,-1,-1):
						var puff:Node=scene.effects.smoke[i][0]
						if puff.get_meta("chimney",-1)==site.id:
							scene.effects.smoke.remove_at(i)
							puff.queue_free()
				_add_smoke(site.id)
	if changed and library.get("ground") is ShaderMaterial:
		_repaint_contacts()
	if added and scene.land.has_method("set_sites"):
		var sites:Array[Vector3]=[]
		for b in snapshot.buildings:
			var center:=SiteGrid.position(b)
			sites.append(Vector3(center.x,center.y,maxf(b.w,b.d)*.61))
		scene.land.set_sites(sites)
	if scene.defs.has("valley"):
		scene.land.set_valley(scene.defs.valley,snapshot.get("paths",[]))

# The filtered levels give the sill, doorsteps, posts and barrels a shared
# penumbra on the actual terrain. Rebuild only on an assembly change.
func _repaint_contacts():
	const RES:=1024
	var pixel:=RES/(2.*Land.EXTENT)
	var mask:=Image.create_empty(RES,RES,false,Image.FORMAT_R8)
	for building in buildings:
		var at:Vector3=building.node.position
		var offset:=Vector2(at.x,at.z)+Vector2.ONE*Land.EXTENT
		for r:Rect2 in building.contacts:
			var a:=Vector2i(((offset+r.position)*pixel).floor())
			var b:=Vector2i(((offset+r.end)*pixel).ceil())
			mask.fill_rect(Rect2i(a,b-a),Color.WHITE)
	mask.generate_mipmaps()
	if foundation_texture==null:
		foundation_texture=ImageTexture.create_from_image(mask)
		library.ground.set_shader_parameter("footing_tex",foundation_texture)
	else:
		foundation_texture.update(mask)

func _add_smoke(id:int):
	var b:Dictionary=buildings[id]
	if b.stage<4 or not b.has("art"): return
	var first:int=scene.effects.smoke.size()
	for p in b.art.chimneys: scene.effects.add_chimney(b.node.position+p)
	for i in range(first,scene.effects.smoke.size()):
		scene.effects.smoke[i][0].set_meta("chimney",id)

func show_plan(kind:String,cell:Vector2i,legal:bool,spec:Dictionary):
	if kind!=preview_kind:
		discard_plan()
		preview_kind=kind
		preview=_new_node(cell)
		var shell:=Buildings.new(preview,library,890)
		shell.make(kind,true,4,1)
		for child in preview.get_children():
			if child is MeshInstance3D or child is MultiMeshInstance3D:
				child.material_override=ghost_material
				child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else: child.visible=false
	var color:=Color("61e4ae") if legal else Color("fd7051")
	ghost_material.albedo_color=Color(color,.24)
	var center:=SiteGrid.center(cell,spec)
	preview.position=_at(center)
	preview.visible=true
	footprint_material.set_shader_parameter("tint",color)
	shape.position=Vector3(center.x,.11,center.y)
	shape.scale=Vector3(spec.w,1,spec.d)
	grid.visible=true
	shape.visible=true
	if legal and scene.defs.has("valley"):
		access.project(scene.snap,scene.defs,cell,spec)
	else: access.hide()

func hide_plan():
	access.hide()
	grid.visible=false
	shape.visible=false
	if is_instance_valid(preview): preview.visible=false

func discard_plan():
	hide_plan()
	if is_instance_valid(preview): preview.queue_free()
	preview=null
	preview_kind=""

func animate(s:Dictionary,time:float):
	for site in s.buildings:
		if not site.ready: continue
		if site.kind=="lumber":
			var progress:=-1.
			for person in s.people:
				if person.state=="split" and person.target==site.id: progress=person.progress
			buildings[site.id].art.split_log(progress)
		var b:Dictionary=buildings[site.id]
		if b.has("art"): b.art.animate_life(time,scene.night,site)
		if not site.has("status"): continue
		if b.has("art"): b.art.animate_work(time,site.status=="In Betrieb")
