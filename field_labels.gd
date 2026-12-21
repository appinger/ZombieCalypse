extends Node2D
const SiteGrid=preload("res://site_grid.gd")
## World-space feedback is projected through the active camera; never takes input.
var game
const MINT=Color("a7ecc2")
const GOLD=Color("ffd491")
const RED=Color("ff9177")
const PAPER=Color("fff2d6")
const INK=Color("102023ee")
var font:=ThemeDB.fallback_font
var box:=StyleBoxFlat.new()

func _ready():
	box.bg_color=INK
	box.border_color=Color("fce5b43b")
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.shadow_size=4
	box.shadow_color=Color("00000055")
	visibility_changed.connect(_sync_guard_rings)

func badge(pos:Vector3,words:String,tint:Color,progress:float=-1.):
	if game.cam.is_position_behind(pos): return
	words=tr(words)
	var where:Vector2=game.cam.unproject_position(pos)
	var width:=maxf(68.,font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+22.)
	var rect:=Rect2((where-Vector2(width*.5,36)).round(),Vector2(width,30.))
	if not get_viewport_rect().encloses(rect): return
	draw_style_box(box,rect)
	draw_string(font,rect.position+Vector2(0,20),words,HORIZONTAL_ALIGNMENT_CENTER,width,15,tint)
	if progress>=0.:
		var meter:=Rect2(rect.position+Vector2(6,26),Vector2(width-12,2))
		draw_rect(meter,Color("657473"))
		meter.size.x*=clampf(progress,0.,1.)
		draw_rect(meter,tint)

func ring(center:Vector3,radius:float,color:Color):
	var points:=PackedVector2Array()
	for i in 41:
		var a:=i*TAU/40.
		var p:=center+Vector3(sin(a)*radius,.04,cos(a)*radius)
		if game.cam.is_position_behind(p): return
		points.append(game.cam.unproject_position(p))
	draw_polyline(points,Color("112120ad"),4.,true)
	draw_polyline(points,color,2.,true)

func _sync_guard_rings():
	if not game or not game.started: return
	for person in game.snap.people:
		if person.job!="guard": continue
		var marker:MeshInstance3D=game.people.cast[person.id].guard_ring
		marker.visible=is_visible_in_tree()
		if not marker.visible: continue
		var selected:bool=game.selected_person==person.id or person.id in game.squad
		marker.set_instance_shader_parameter("selected",selected)

func _lane(p:Vector2i,spec:Dictionary):
	# Show the shared pedestrian strip to scale. Grid anchors for even
	# dimensions have the extra cell on the positive side.
	var a:=SiteGrid.center(p,spec)-Vector2(spec.w,spec.d)*.5
	var z:=a+Vector2(spec.w,spec.d)
	var border:=PackedVector2Array()
	for corner in [a-Vector2.ONE,Vector2(z.x+1.,a.y-1.),z+Vector2.ONE,Vector2(a.x-1.,z.y+1.),a-Vector2.ONE]:
		var point:=Vector3(corner.x,.09,corner.y)
		if game.cam.is_position_behind(point): return
		border.append(game.cam.unproject_position(point))
	for i in 4:
		draw_dashed_line(border[i],border[i+1],Color("0c231bb3"),3.,7.,true,true)
		draw_dashed_line(border[i],border[i+1],Color("cafdddbf"),1.4,7.,true,true)
	if game.snapped:
		var o:Vector2=game.cam.unproject_position(Vector3(game.raw_cell.x,.14,game.raw_cell.y))
		var dst:Vector2=game.cam.unproject_position(Vector3(p.x,.14,p.y))
		draw_line(o,dst,INK,4.,true)
		draw_line(o,dst,GOLD,2.,true)
		draw_circle(o,4.,GOLD,false,1.8,true)
		draw_circle(dst,4.,GOLD,true,-1.,true)

func _draw():
	if not game or not game.started: return
	var data:Dictionary=game.snap
	# Construction previews return early. Keep the guards visible underneath.
	_sync_guard_rings()
	if game.hud.watch: _contacts(data,game.hud.watch)
	if game.marquee:
		var area:=Rect2(game.press_origin,game.pointer-game.press_origin).abs()
		draw_rect(area,Color("79ddae33"))
		draw_rect(area,MINT,false,1.5,true)
	var hover:String=game.over.get("type","")
	var idx:int=game.over.get("id",-1)
	if game.kind!="" or game.line_quote.get("history",false):
		if game.kind in game.LINES or game.line_quote.get("history",false):
			if not game.line_quote.is_empty():
				var pos:=Vector3(game.ghost_cell.x,.8,game.ghost_cell.y)
				badge(pos,game.line_quote.label,MINT if game.line_quote.ok else RED)
			return
		if game.stage_view.shape.visible:
			var p:Vector3=game.stage_view.shape.position
			if game.reason.is_empty():
				_lane(game.ghost_cell,data.catalog[game.kind])
				badge(p+Vector3.UP*2.7,data.catalog[game.kind].name+("  ·  Eingerastet" if game.snapped else "  ·  Bauen"),MINT)
			else:
				badge(p+Vector3.UP*2.7,"Nicht verfügbar",RED)
		return
	if data.tick-game.order_tick<22:
		if game.blocked_target.is_finite() and not game.cam.is_position_behind(game.blocked_target):
			var obstacle:Vector2=game.cam.unproject_position(game.blocked_target)
			for diag in [Vector2(7,7),Vector2(-7,7)]:
				draw_line(obstacle-diag,obstacle+diag,INK,5.,true)
				draw_line(obstacle-diag,obstacle+diag,RED,2.4,true)
			if game.order_point!=game.blocked_target and not game.cam.is_position_behind(game.order_point):
				draw_dashed_line(obstacle,game.cam.unproject_position(game.order_point),GOLD,1.8,5.,true,true)
		ring(game.order_point,.38+.026*(data.tick-game.order_tick),GOLD)
		badge(game.order_point+Vector3.UP*.38,game.last_order,GOLD)
	for cache in data.caches:
		if cache.empty: continue
		var p:=Vector3(cache.pos.x,.05,cache.pos.y)
		if cache.id==game.selected_cache or (hover=="cache" and idx==cache.id):
			ring(p,1.98,GOLD)
			var caption:String=cache.name
			if cache.has("artifact"): caption+="  ·  "+cache.artifact
			badge(p+Vector3.UP*(3.85 if cache.has("theme") else 2.),caption+"  ·  Wache + Rechtsklick",GOLD)
		elif not game.squad.is_empty():
			badge(p+Vector3.UP*1.9,"Fund",GOLD)
	for site in data.buildings:
		var site_center:=SiteGrid.position(site)
		var obj:=Vector3(site_center.x,0,site_center.y)
		var highlight:bool=game.selected_building==site.id or (hover=="building" and idx==site.id)
		if highlight:
			ring(obj,site.w*.63,GOLD)
			if site.kind=="tower" and site.ready:
				ring(obj,data.deck_ranges[site.level-1],Color("f9ce87ad"))
				if data.get("night_watch",false) and site.get("sight",0)>0:
					ring(obj,site.sight,Color("ffe594ee") if site.lantern else Color("8fb9debe"))
		if site.has("damage"):
			var health:int=site.max_hp-site.damage
			var status:="Reparatur · %d s"%site.repair_seconds if site.has("repair_seconds") else "%d / %d LP"%[health,site.max_hp]
			var height:float=game.HEIGHTS[site.kind] if site.ready else 2.8
			badge(obj+Vector3.UP*height,data.catalog[site.kind].name+"  ·  "+status,RED,health/float(site.max_hp))
			continue
		if site.ready and site.beds>0 and not highlight and not site.upgrading:
			var asleep:=0
			for i in site.residents:
				if data.people[i].state=="sleep": asleep+=1
			if asleep>0: badge(obj+Vector3.UP*game.HEIGHTS[site.kind],"%d schlafen"%asleep if asleep>1 else "1 schläft",Color("b1ceec"))
		if not site.ready or site.upgrading:
			badge(obj+Vector3.UP*2.8,"%s   %d %%"%[data.catalog[site.kind].name,site.progress*100],GOLD,site.progress)
		elif highlight:
			var title:String="Munitionsmacher" if site.kind=="smith" and site.level==2 else data.catalog[site.kind].name
			badge(obj+Vector3.UP*(8.7 if site.kind=="tower" and site.level==2 else game.HEIGHTS[site.kind]),title,GOLD)
	for src in data.sources:
		if src.stock<=0: continue
		if game.selected_source!=src.id and not (hover=="source" and idx==src.id): continue
		var point:=Vector3(src.pos.x,.01,src.pos.y)
		ring(point,1.63,MINT)
		var item:="Holz" if src.kind=="wood" else "Beeren"
		badge(point+Vector3.UP*1.72,"%s   %d / %d"%[item,src.stock,src.max_stock],MINT,src.stock/float(src.max_stock))
	for person in data.people:
		var pos:Vector3=game.people.cast[person.id].root.position
		if person.state in ["sleep","sheltered"]: continue
		var selected:bool=game.selected_person==person.id or person.id in game.squad
		if selected and person.job=="guard":
			var center:=Vector3(pos.x,.07,pos.z)
			if person.has("route"):
				var path:=PackedVector2Array()
				if not game.cam.is_position_behind(center): path.append(game.cam.unproject_position(center))
				for step in person.route:
					var point:=Vector3(step.x,.09,step.y)
					if game.cam.is_position_behind(point): break
					path.append(game.cam.unproject_position(point))
				if path.size()>1:
					draw_polyline(path,Color("152628a8"),4.,true)
					draw_polyline(path,MINT,1.8,true)
					draw_circle(path[-1],5.,MINT,false,2.,true)
			if person.posted:
				var tower:=SiteGrid.position(data.buildings[person.guard.tower])
				center=Vector3(tower.x,.07,tower.y)
			ring(center,person.reach,Color("8cd9b883"))
		if person.has("injury"):
			var caption:String=person.activity if person.state=="injured" else "%d LP"%person.health
			badge(pos+Vector3.UP*2.18,person.name+"  ·  "+caption,RED,person.health/float(person.health+person.injury))
		elif selected or (hover=="person" and idx==person.id):
			if person.job!="guard": ring(pos,.54,MINT)
			badge(pos+Vector3.UP*2.18,person.name+"  ·  "+person.activity,MINT,person.progress if person.guard.get("search",0)>0 else -1.)
	for z in data.zombies:
		if not z.hp or not z.get("detected",true): continue
		if z.active and z.get("detected",true) and not game.cam.is_position_behind(game.people.cast[z.id+data.people.size()].root.position):
			var base:Vector3=game.people.cast[z.id+data.people.size()].root.position
			var loc:Vector2=game.cam.unproject_position(base+Vector3.UP*(2.49 if z.kind=="brute" else 1.94))
			var tint:=Color("ffba5d") if z.kind=="runner" else (Color("ff5f4b") if z.kind=="brute" else Color("ef8878"))
			if get_viewport_rect().has_point(loc):
				var phase:String=z.get("ability","")
				if phase=="warn" or phase=="sprint":
					var mark:=loc-Vector2(0,20)
					var alert:=Color("ffcc69") if phase=="warn" else Color("ff7558")
					var progress:=1.-float(z.ability_ticks)/maxf(1.,z.ability_duration)
					draw_circle(mark,9.,INK,true,-1,true)
					draw_arc(mark,8.,-PI*.5,-PI*.5+TAU*progress,24,alert,2.,true)
					if phase=="warn":
						draw_line(mark-Vector2(0,5),mark+Vector2(0,1),alert,2.4,true)
						draw_circle(mark+Vector2(0,4),1.2,alert,true,-1,true)
					else:
						for x in [-4,0]:
							draw_polyline(PackedVector2Array([mark+Vector2(x,-4),mark+Vector2(x+4,0),mark+Vector2(x,4)]),alert,1.8,true)
				if not game.hud.watch and game.distance>16.:
					draw_circle(loc,5.,INK,true,-1,true)
					draw_circle(loc,3.3,tint,true,-1,true)
				if z.hp<z.max_hp:
					draw_rect(Rect2(loc-Vector2(12.,9.),Vector2(24,4)),INK)
					draw_rect(Rect2(loc-Vector2(11.,8.),Vector2(22.*z.hp/z.max_hp,2)),tint)
			elif not game.hud.watch:
				var center:=get_viewport_rect().size*.5
				var d:=loc-center
				var r:=center-Vector2(17,117)
				var edge:=center+d/maxf(absf(d.x/r.x),absf(d.y/r.y))
				draw_circle(edge,5.,INK)
				draw_circle(edge,3.,tint)
		if game.selected_zombie==z.id or (hover=="zombie" and idx==z.id) or z.wound>=0 and data.tick-z.wound<24:
			var pos:Vector3=game.people.cast[z.id+data.people.size()].root.position
			ring(pos,.56,RED)
			var title:String="Auf dem Weg zum Lager" if z.get("marching",false) and z.swing<0 and z.get("ability","")=="" else z.name
			badge(pos+Vector3.UP*2.18,"%s  ·  %d LP"%[title,z.hp],RED,z.hp/float(z.max_hp))

func _contacts(data:Dictionary,watch):
	if not watch.visible: return
	var camera:Camera3D=game.cam
	var center:=get_viewport_rect().size*.5
	var bounds:=center-Vector2(35.,132.)
	if bounds.x<=0. or bounds.y<=0.: return
	var edges:={}
	var panels:Array[Rect2]=[]
	for panel in game.hud._panels:
		if panel.visible: panels.append(panel.get_global_rect().grow(12.))
	var pulse:=.5+.5*sin(game.clock*TAU/1.2)
	for id in watch.contacts:
		var z:Dictionary=data.zombies[id]
		var urgent:bool=watch.close_ids.has(id)
		var primary:bool=id==watch.target
		var base:Vector3=game.people.cast[id+data.people.size()].root.position
		var top:=base+Vector3.UP*(2.49 if z.kind=="brute" else 1.94)
		var behind:=camera.is_position_behind(top)
		var point:=Vector2.ZERO if behind else camera.unproject_position(top)
		var on_screen:=not behind and get_viewport_rect().grow(-12.).has_point(point)
		if on_screen:
			for rect in panels:
				if rect.has_point(point):
					on_screen=false
					break
		if on_screen:
			var tint:Color=watch.RED if urgent else watch.AMBER
			var tip:=point+Vector2(0,3.)
			if primary:
				if game.distance<38.: ring(base,.72,tint)
				tip.y-=pulse*3.
			var span:=10. if primary else (7. if urgent else 5.)
			var v:=PackedVector2Array([tip-Vector2(span,span*.64),tip,tip+Vector2(span,-span*.64)])
			draw_polyline(v,INK,7. if primary else 5.,true)
			draw_polyline(v,tint,4. if primary else 2.8,true)
			continue
		# A behind-camera projection is mirrored. Camera-local coordinates
		# keep arrows correct while orbiting. Collapse a crowd to one marker
		# per sector, with the most urgent member setting the direction.
		var direction:=point-center
		if behind:
			var local:=camera.to_local(top)
			direction=Vector2(local.x,-local.y)
		if direction.is_zero_approx(): direction=Vector2.DOWN
		var key:=posmod(roundi(direction.angle()*16./TAU),16)
		var rank:=2 if primary else (1 if urgent else 0)
		if not edges.has(key): edges[key]={"count":0,"rank":-1}
		var edge:Dictionary=edges[key]
		edge.count+=1
		if edge.rank<rank:
			edge.rank=rank
			edge.direction=direction
			edge.tint=watch.RED if urgent else watch.AMBER
	for edge in edges.values():
		_edge_arrow(edge,center,bounds,pulse,panels)
	for p in data.people:
		if p.state!="fleeing": continue
		var head:Vector3=game.people.cast[p.id].root.position+Vector3.UP*2.12
		if camera.is_position_behind(head): continue
		var pt:=camera.unproject_position(head)
		draw_circle(pt,10.,INK,true,-1,true)
		draw_polyline(PackedVector2Array([pt+Vector2(-6,4),pt-Vector2(0,6),pt+Vector2(6,4)]),GOLD,2.,true)
		draw_line(pt+Vector2(-4,4),pt+Vector2(4,4),GOLD,2.,true)

func _edge_arrow(edge:Dictionary,center:Vector2,bounds:Vector2,pulse:float,panels:Array[Rect2]):
	var d:Vector2=edge.direction
	var axis:=d.normalized()
	var normal:=axis.orthogonal()
	# Keep the marker inside the unobstructed area when the crew list,
	# building palette or the inspector would otherwise cover it.
	var point:=center+d/maxf(absf(d.x/bounds.x),absf(d.y/bounds.y))
	for area in panels:
		var rect:=area.grow(17.)
		if not rect.has_point(point) or rect.has_point(center): continue
		var enter:=0.
		for i in 2:
			if is_zero_approx(d[i]): continue
			var side:=rect.position[i] if d[i]>0. else rect.end[i]
			enter=maxf(enter,(side-center[i])/d[i])
		point=center+d*enter
	var tint:Color=edge.tint
	var radius:=14. if edge.count<10 else 18.
	var tip:=point+axis*(radius+9.)
	var head:=PackedVector2Array([tip,point+axis*(radius-2.)+normal*8.,point+axis*(radius-2.)-normal*8.])
	draw_colored_polygon(head,tint)
	if edge.rank==2: draw_circle(point,radius+4.*pulse,Color(tint,.35),true,-1,true)
	draw_circle(point,radius,INK,true,-1,true)
	draw_circle(point,radius,tint,false,2.,true)
	draw_string(font,point+Vector2(-radius,5),str(edge.count),HORIZONTAL_ALIGNMENT_CENTER,2.*radius,14,PAPER)
