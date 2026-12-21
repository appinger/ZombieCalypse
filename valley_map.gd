extends CanvasLayer
const SiteGrid=preload("res://site_grid.gd")
const Grid=preload("res://colony/grid.gd")
## Tactical chart of the last observed state. Camera focus and search orders
## have separate controls. Only the owner of the simulation issues commands.
signal focus_requested(pos:Vector2,cache:int)
signal dispatch(person:int,index:int)
signal closed

const S:=Vector2(1144,764)
const MAP:=Rect2(28,78,510,610)
const GOLD:=Color("ffcc78")
const MINT:=Color("9ce0bd")
const TEXT:=Color("f2f1e7")
const LOW:=Color("abc3bd")
const INK:=Color("0c191c")
const DANGER:=Color("ff9276")
const BLUE:=Color("a9dbff")
const SEAM:=Color("36514e")
const ROW_X:=560.
const ROW_W:=556.
const ROW_ACTION:=1012.
const LIST_Y:=140.
const LIST_H:=341.
const DETAIL:=Rect2(560,494,556,245)
const Art=preload("res://play_ui_art.gd")

var root:ColorRect
var board:Control
var font:=ThemeDB.fallback_font
var strong:FontVariation
var snapshot:Dictionary
var defs:Dictionary
var hover:=-1
var source_hover:=-1
var selected:=-1
var person:=-1
var confirming:=false
var camera_at:Vector2
var _labels:Array=[]
var _map_start:Vector2
var _unit:Vector2
var _frame:StyleBoxFlat
var _art:=Art.new()
var _targets:Array[Button]=[]
var _cards:Array=[]
var _send:Button
var _center:Button
var _sending:=false
var _assigned:={}
var _guards:Array=[]
var _pins:Array=[]
var _expanded:=false
var _long_valley:=false
var _chart:=MAP
var _guide:=-1
var _leg_ticks:=Vector3i.ZERO
var _blocked:=false
var _grid
var _outbound:=PackedVector2Array()
var _homeward:=PackedVector2Array()
var _distances:=Vector2.ZERO
var _flow:Control
var _tracks:Array=[]
var _phase:=0.

func _skin(fill:Color,border:Color,radius:int=7)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=fill
	box.border_color=border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box

func _style(b:Button,active:=false,primary:=false):
	var light:=GOLD if primary else MINT
	var body:=Color("294644") if not active else Color("305c50")
	var rim:=MINT if active else Color("46655f")
	b.add_theme_stylebox_override("normal",_skin(light if primary else body,light if primary else rim))
	b.add_theme_stylebox_override("hover",_skin(light.lightened(.13) if primary else Color("38605a"),light))
	b.add_theme_stylebox_override("pressed",_skin(light.darkened(.13) if primary else Color("32554c"),light))
	b.add_theme_stylebox_override("disabled",_skin(Color("1d3133"),Color("334645")))
	b.add_theme_stylebox_override("focus",_skin(Color.TRANSPARENT,GOLD))
	for state in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		b.add_theme_color_override(state,INK if primary else (MINT if active else TEXT))
	b.add_theme_color_override("font_disabled_color",LOW)

func _button(bounds:Rect2,title:String,action:Callable,pt:int=14)->Button:
	var b:=Button.new()
	b.text=title
	b.position=bounds.position
	b.size=bounds.size
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",strong)
	b.add_theme_font_size_override("font_size",pt)
	b.pressed.connect(action)
	_style(b)
	board.add_child(b)
	return b

func _field(b:Button,x:float,y:float,w:float,pt:int,emphasis:bool)->Label:
	var label:=Label.new()
	label.position=Vector2(x,y)
	label.size=Vector2(w,23)
	label.clip_text=true
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",strong if emphasis else font)
	label.add_theme_font_size_override("font_size",pt)
	b.add_child(label)
	return label

func setup(cfg:Dictionary):
	set_process(false)
	defs=cfg
	_expanded=cfg.valley.has("bounds")
	_long_valley=cfg.get("generation",0)>=7
	_map_start=Vector2(cfg.map.min_x-.5,cfg.map.min_z-.5)
	var cells:=Vector2(cfg.map.max_x-cfg.map.min_x+1,cfg.map.max_z-cfg.map.min_z+1)
	_unit=MAP.size/cells
	if _long_valley:
		# Square cells keep the shaded village limits and visible ranges true
		# to the world. The remaining strip holds the travel estimate.
		_unit=Vector2.ONE*_unit.y
		_chart.size.x=_unit.x*cells.x
	layer=11
	hide()
	strong=FontVariation.new()
	strong.base_font=font
	strong.variation_embolden=.65
	root=ColorRect.new()
	root.color=Color("050c12cd")
	root.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board=Control.new()
	root.add_child(board)
	board.size=S
	_frame=_skin(Color("122428"),Color("66847a"),14)
	_frame.shadow_size=20
	_frame.shadow_color=Color("00000033")
	board.draw.connect(_paint)
	_flow=Control.new()
	board.add_child(_flow)
	_flow.size=S
	_flow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_flow.draw.connect(_draw_flow)
	board.gui_input.connect(_hit)
	board.mouse_exited.connect(_reset_hover)
	_button(Rect2(998,18,118,39),"K   Schließen",close)
	_center=_button(Rect2(993,505,107,30),"Ansehen",_show_target)
	for i in 2:
		var b:=_button(Rect2(576+i*266,588,258,64),"",_choose_guard.bind(i))
		var portrait:=TextureRect.new()
		portrait.position=Vector2(6,5)
		portrait.size=Vector2(54,54)
		portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.mouse_filter=Control.MOUSE_FILTER_IGNORE
		b.add_child(portrait)
		_cards.append({"button":b,"portrait":portrait,"name":_field(b,67,7,179,15,true),"info":_field(b,67,32,184,13,false)})
	_send=_button(Rect2(576,666,524,53),"Wache auswählen",_submit,17)
	root.resized.connect(_layout)
	_layout()

func _layout():
	var ratio:=clampf(minf((root.size.x-32.)/S.x,(root.size.y-32.)/S.y),.1,1.15)
	board.scale=Vector2.ONE*ratio
	board.position=((root.size-S*ratio)*.5).round()

func _list():
	var n:int=snapshot.caches.size()
	var h:=minf(31.,LIST_H/maxi(1,n))
	_labels.clear()
	_pins.clear()
	while _targets.size()<n:
		var i:=_targets.size()
		var b:=_button(Rect2(ROW_ACTION,0,96,26),"Wählen",_choose.bind(i),13)
		b.mouse_entered.connect(_hover_row.bind(i))
		b.mouse_exited.connect(_reset_hover)
		_targets.append(b)
	for i in _targets.size():
		var b:=_targets[i]
		b.visible=i<n
		if not b.visible: continue
		var r:=Rect2(ROW_X,LIST_Y+i*h,ROW_W,h)
		_labels.append(r)
		_pins.append(_xy(snapshot.caches[i].pos))
		b.position=Vector2(ROW_ACTION,r.position.y+2)
		b.size=Vector2(96,h-4)

func open(s:Dictionary,center:Vector2):
	snapshot=s
	if _expanded: _grid=_navigation(s)
	camera_at=center
	hover=-1
	source_hover=-1
	confirming=false
	_sending=false
	selected=-1
	person=-1
	_assigned.clear()
	_guards.clear()
	for human in s.people:
		if human.job!="guard": continue
		_guards.append(human)
		if human.guard.hp>0 and human.guard.cache>=0: _assigned[human.guard.cache]=human.name
	_list()
	for cache in snapshot.caches:
		if cache.empty or _assigned.has(cache.id): continue
		if selected<0: selected=cache.id
		if _long_valley: break # The first outing is the abandoned vehicle.
		if cache.has("artifact"):
			selected=cache.id
			break
	if selected<0 and not snapshot.caches.is_empty(): selected=0
	show()
	_layout()
	_prepare_freight()
	_refresh()

func close():
	if not visible: return
	set_process(false)
	_tracks.clear()
	hide()
	closed.emit()

func _xy(pos:Vector2)->Vector2:
	return _chart.position+(pos-_map_start)*_unit

## Only the chart's own navigation fields are warmed. The simulation and
## its caches are untouched, even when comparing several possible orders.
func _navigation(s:Dictionary):
	var chart=Grid.new(defs.map)
	for block in defs.valley.blocked:
		chart.block(Vector2i(block.point[0],block.point[1]),Vector2i(block.extent[0],block.extent[1]))
	for b in s.buildings:
		var size:=Vector2i(b.w,b.d)
		chart.block_box(Vector2i(b.pos)-(size-Vector2i.ONE)/2,Vector2i(b.pos)+size/2)
	for src in s.sources: chart.block(Vector2i(src.pos),Vector2i.ONE*int(defs.map.source_radius))
	for cache in s.caches: chart.block(Vector2i(cache.pos),Vector2i.ONE)
	for wall in s.barriers:
		if wall.kind!="gate": chart.block(Vector2i(wall.pos),Vector2i.ZERO)
	return chart

func _entrance(s:Dictionary)->Vector2i:
	var hq:Dictionary=s.buildings[0]
	return Vector2i(hq.pos)+Vector2i(0,int(hq.d)/2+1)

func ridge_foot(pos:Vector2,s:Dictionary,eye:Vector2)->Vector2:
	if not _expanded or not pos.is_finite(): return Vector2.INF
	var click:=Vector2i(pos.round())
	for rock in defs.valley.blocked:
		if rock.kind!="rock": continue
		var r:=Vector2i(rock.extent[0],rock.extent[1])
		var box:=Rect2i(Vector2i(rock.point[0],rock.point[1])-r,r*2+Vector2i.ONE)
		if not box.has_point(click): continue
		var chart=_grid if visible and snapshot==s else _navigation(s)
		var best:=Vector2.INF
		var score:=INF
		# Adjacent ridges can share a face. Reject all blocked and cut-off
		# candidates before choosing the closest one on the viewer's side.
		for z in range(box.position.y-1,box.end.y+1):
			for x in range(box.position.x-1,box.end.x+1):
				var cell:=Vector2i(x,z)
				if box.has_point(cell) or not chart.reachable(cell,_entrance(s)): continue
				var cost:=pos.distance_squared_to(cell)+.19*eye.distance_to(cell)
				if cost<score:
					score=cost
					best=Vector2(cell)
		return best
	return Vector2.INF

func _path(a:Vector2i,b:Vector2i)->PackedVector2Array:
	var points:=PackedVector2Array()
	if not _grid.reachable(a,b): return points
	var cell:int=_grid.index(a)
	var end:int=_grid.index(b)
	points.append(a)
	while cell!=end:
		cell=_grid.next_cell(cell,end)
		points.append(_grid.point(cell))
	return points

func _walk_ticks(points:PackedVector2Array,human:Dictionary)->int:
	# The simulation stops at each cell centre and rounds diagonal strides
	# down to whole millimetres. The returning scout keeps their own pace.
	var pace:=int(defs.balance.guard_speed)
	if human.rank>=5: pace+=int(defs.balance.sprint)
	if human.guard.get("talent")=="stamina": pace+=int(defs.squad.endurance_mm)
	var ticks:=0
	for i in range(1,points.size()):
		var delta:Vector2=(points[i]-points[i-1]).abs()
		var step:=maxi(1,pace*707/1000) if delta.x>0. and delta.y>0. else pace
		var mm:=roundi(maxf(delta.x,delta.y)*Grid.MM)
		ticks+=(mm+step-1)/step
	return ticks

func _scout_preview()->int:
	if person>=0: return person
	# An example route can be shown without silently assigning a guard.
	for human in _guards:
		if _unavailable(human.guard)=="" and not _busy(human.guard): return human.id
	return -1

func _length(points:PackedVector2Array)->float:
	var total:=0.
	for j in range(1,points.size()): total+=points[j].distance_to(points[j-1])
	return total

func _preview():
	_outbound.clear()
	_homeward.clear()
	_distances=Vector2.ZERO
	_blocked=false
	_leg_ticks=Vector3i.ZERO
	_guide=_scout_preview() if _long_valley else person
	if _guide<0 or _reason(_guide)!="": return
	var human:Dictionary=snapshot.people[_guide]
	var origin:=Vector2i(human.pos.round())
	if _long_valley and human.has("route") and not human.route.is_empty():
		# An order given mid-stride starts at the reserved cell, even when
		# the guard has not yet crossed its halfway point.
		origin=Vector2i(human.route[0])
	var door:=Vector2i(snapshot.caches[selected].pos)+Vector2i(0,2)
	_outbound=_path(origin,door)
	_homeward=_path(door,_entrance(snapshot))
	if _long_valley:
		_blocked=_outbound.is_empty() or _homeward.is_empty()
		if _blocked:
			_outbound.clear()
			_homeward.clear()
			return
		if not human.pos.is_equal_approx(Vector2(origin)): _outbound.insert(0,human.pos)
		# The final movement completes on the tick after reaching the entrance.
		_leg_ticks=Vector3i(_walk_ticks(_outbound,human),int(snapshot.search_ticks),_walk_ticks(_homeward,human)+1)
	_distances=Vector2(_length(_outbound),_length(_homeward))

func _busy(g:Dictionary)->bool:
	return g.cache>=0 or g.moving or g.enemy>=0

func _unavailable(g:Dictionary)->String:
	if g.hp<=0: return "Erholt sich"
	if g.tower>=0 or g.climb>0: return "Auf dem Hochsitz"
	return ""

func _status(g:Dictionary)->String:
	var state:=_unavailable(g)
	if state!="": return state
	if g.cache>=0: return "Sucht bei %02d"%(g.cache+1)
	if g.enemy>=0: return "Im Kampf"
	if g.moving: return "Unterwegs"
	return "Bereit"

func _reason(candidate:int=person)->String:
	if selected<0 or snapshot.outcome!="playing": return "Kein Auftrag verfügbar"
	if snapshot.caches[selected].empty: return "Dieser Ort wurde bereits durchsucht"
	if _assigned.has(selected): return "%s erkundet diesen Ort bereits"%_assigned[selected]
	if candidate<0:
		for human in _guards:
			if _unavailable(human.guard)=="": return "Wache für die Erkundung auswählen"
		return "Keine Wache am Boden verfügbar"
	if _blocked: return "Weg versperrt"
	return _unavailable(snapshot.people[candidate].guard)

func _refresh():
	if _expanded: _preview()
	for i in _targets.size():
		if i>=snapshot.caches.size(): break
		var b:=_targets[i]
		b.text="Gewählt" if selected==i else "Wählen"
		_style(b,selected==i)
	_center.disabled=selected<0
	for k in _cards.size():
		var card:Dictionary=_cards[k]
		var b:Button=card.button
		b.visible=k<_guards.size()
		if not b.visible: continue
		var human:Dictionary=_guards[k]
		var g:Dictionary=human.guard
		b.disabled=_unavailable(g)!="" or selected<0 or snapshot.caches[selected].empty or _assigned.has(selected)
		var picked:bool=person==human.id
		_style(b,picked)
		card.portrait.texture=_art.get_icon(str(human.id))
		if not card.portrait.material: _art.blend_icon(card.portrait)
		card.portrait.modulate=Color("ffffff77") if b.disabled else Color.WHITE
		card.name.text=("%d   %s    ·    %d LP"%[k+1,human.name,g.hp])
		card.name.add_theme_color_override("font_color",MINT if picked else (LOW if b.disabled else TEXT))
		var distance:float=human.pos.distance_to(snapshot.caches[selected].pos) if selected>=0 else 0.
		card.info.text=tr(_status(g))+(tr("   ·   %d m Luftlinie")%roundi(distance) if _unavailable(g)=="" else "")
		card.info.add_theme_color_override("font_color",GOLD if _busy(g) and not b.disabled else LOW)
	var reason:=_reason()
	_send.disabled=not reason.is_empty()
	_style(_send,false,true)
	if _send.disabled: _send.text=reason
	else:
		var chosen:Dictionary=snapshot.people[person]
		if confirming: _send.text="Bisherigen Auftrag abbrechen und %s schicken"%chosen.name
		elif _busy(chosen.guard): _send.text="Auftrag von %s ändern …"%chosen.name
		else: _send.text="%s zu Fundort %02d schicken"%[chosen.name,selected+1]
	board.queue_redraw()

func _choose(index:int):
	if index<0 or index>=snapshot.caches.size(): return
	selected=index
	confirming=false
	if snapshot.caches[index].empty or _assigned.has(index): person=-1
	_refresh()

func _choose_guard(slot:int):
	if slot>=_guards.size() or _cards[slot].button.disabled: return
	confirming=false
	person=_guards[slot].id
	_refresh()

func _submit():
	if not visible or _sending or _reason()!="": return
	if _busy(snapshot.people[person].guard) and not confirming:
		confirming=true
		_refresh()
		return
	_sending=true
	dispatch.emit(person,selected)
	if visible: close()

func _focus(index:int):
	var point:Vector2=snapshot.caches[index].pos
	close()
	focus_requested.emit(point,index)

func _show_target():
	if selected>=0: _focus(selected)

func _reset_hover():
	hover=-1
	source_hover=-1
	board.queue_redraw()

func _hover_row(i:int):
	hover=i
	source_hover=-1
	board.queue_redraw()

func _input(event:InputEvent):
	if not visible: return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		close()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_UP,KEY_DOWN:
				if not _labels.is_empty(): _choose(posmod(selected+(1 if event.keycode==KEY_DOWN else -1),_labels.size()))
			KEY_1,KEY_2: _choose_guard(event.keycode-KEY_1)
			KEY_ENTER,KEY_KP_ENTER: _submit()
			_: return
	else: return
	get_viewport().set_input_as_handled()

func _hit(event:InputEvent):
	if not (event is InputEventMouseButton or event is InputEventMouseMotion): return
	var p:Vector2=event.position
	var next:=-1
	var source:=-1
	var nearest:=15.
	for i in _pins.size():
		if _labels[i].has_point(p):
			next=i
			break
		var distance:=p.distance_to(_pins[i])
		if not snapshot.caches[i].empty and distance<nearest:
			nearest=distance
			next=i
	if next<0:
		for item in snapshot.sources:
			if item.stock>0 and p.distance_to(_xy(item.pos))<15.:
				source=item.id
				break
	if hover!=next or source_hover!=source:
		hover=next
		source_hover=source
		board.queue_redraw()
	board.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if _chart.has_point(p) or hover>=0 else Control.CURSOR_ARROW
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if hover>=0:
			if _chart.has_point(p) or p.x<ROW_X+44: _choose(hover)
			else: _focus(hover)
		elif _chart.has_point(p):
			var point:Vector2=snapshot.sources[source].pos if source>=0 else (p-_chart.position)/_unit+_map_start
			point=point.clamp(Vector2(defs.map.min_x,defs.map.min_z),Vector2(defs.map.max_x,defs.map.max_z))
			var foot:=ridge_foot(point,snapshot,camera_at)
			if foot.is_finite(): point=foot
			close()
			focus_requested.emit(point,-1)
	board.accept_event()

func _text(p:Vector2,words:String,color:=TEXT,size:=16,bold:=false,width:=-1.):
	words=tr(words)
	var face:Font=strong if bold else font
	var pt:=size
	if width>0:
		while pt>11 and face.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>width: pt-=1
	board.draw_string(face,p,words,HORIZONTAL_ALIGNMENT_LEFT,width,pt,color)

func _centered(p:Vector2,words:String,tint:Color,pt:int):
	var span:=strong.get_string_size(tr(words),HORIZONTAL_ALIGNMENT_LEFT,-1,pt)
	_text(p+Vector2(-span.x*.5,pt*.36),words,tint,pt,true)

func _disc(p:Vector2,r:float,tint:Color):
	board.draw_circle(p,r,tint,true,-1,true)

func _poly(points:Array,tint:Color):
	board.draw_colored_polygon(PackedVector2Array(points),tint)

func _danger(p:Vector2,r:float):
	_poly([p+Vector2(0,-1)*r,p+Vector2(.94,.73)*r,p+Vector2(-.94,.73)*r],DANGER)
	board.draw_line(p-Vector2(0,r*.39),p+Vector2(0,r*.06),INK,1.8,true)
	_disc(p+Vector2(0,r*.35),1.,INK)

func _shield(p:Vector2):
	_poly([p+Vector2(-7,-6),p+Vector2(7,-6),p+Vector2(6,3),p+Vector2(0,8),p+Vector2(-6,3)],INK)
	_poly([p+Vector2(-5,-4),p+Vector2(5,-4),p+Vector2(4,2),p+Vector2(0,6),p+Vector2(-4,2)],BLUE)

func _item(key:String,p:Vector2,size:float):
	var icon:Texture2D=_art.get_icon(key)
	if icon: board.draw_texture_rect(icon,Rect2(p-Vector2.ONE*size*.5,Vector2.ONE*size),false)

func _clip(points:Array,axis:int,edge:float,sign_x:float)->Array:
	var output:=[]
	if points.is_empty(): return output
	var last:Vector2=points.back()
	for p in points:
		var left:float=sign_x*(last[axis]-edge)
		var right:float=sign_x*(p[axis]-edge)
		if (left<0.)!=(right<0.): output.append(last.lerp(p,left/(left-right)))
		if right>=0.: output.append(p)
		last=p
	return output

func _zone(village:Dictionary):
	# A shaded village is hazardous terrain; actual sightings remain separate
	# and only use the simulation's detected flags. No unseen enemy data here.
	var center:=_xy(Vector2(village.point[0],village.point[1]))
	var radius:float=village.radius*_unit.x
	var bounds:=_chart.grow(-1.)
	# Clip the disc and its diagonal hatching independently. A large village
	# takes one polygon and a few straight lines even on a large display.
	var shape:=[]
	for i in 72: shape.append(center+Vector2.from_angle(i*TAU/72.)*radius)
	for axis in 2:
		shape=_clip(shape,axis,bounds.position[axis],1.)
		shape=_clip(shape,axis,bounds.end[axis],-1.)
	if shape.size()>=3: _poly(shape,Color("87403680"))
	for i in range(-floori(radius/10.),floori(radius/10.)+1):
		var offset:=i*10.
		var mid:=center+Vector2(1,-1)*(offset/sqrt(2.))
		var half:=sqrt(maxf(0.,radius*radius-offset*offset)*.5)
		var lo:=maxf(-half,maxf(bounds.position.x-mid.x,bounds.position.y-mid.y))
		var hi:=minf(half,minf(bounds.end.x-mid.x,bounds.end.y-mid.y))
		if hi>lo: board.draw_line(mid+Vector2.ONE*lo,mid+Vector2.ONE*hi,Color("ec916d36"),1.,true)
	_ring(center,radius,Color("d8825e83"),1.)

func _ring(c:Vector2,radius:float,tint:Color,thickness:float):
	var ring:=PackedVector2Array()
	for i in 121:
		var p:=c+Vector2.from_angle(i*TAU/120.)*radius
		if _chart.has_point(p): ring.append(p)
		elif not ring.is_empty():
			if ring.size()>1: board.draw_polyline(ring,tint,thickness,true)
			ring.clear()
	if ring.size()>1: board.draw_polyline(ring,tint,thickness,true)

func _base():
	board.draw_rect(_chart,Color("293f38"))
	# Small contour lines give the chart depth without adding false obstacles.
	for i in range(3,60,2):
		var line:=PackedVector2Array()
		for j in 52:
			var elevation:=sin(i*.28+j*.21)*9.+cos(j*.39-i*.43)*6.
			line.append(_chart.position+Vector2(j*_chart.size.x/51.,i*10+elevation))
		board.draw_polyline(line,Color("adceac14"),1.,true)
	for x in range(0,int(defs.map.max_x-defs.map.min_x)+1,5):
		var a:=_chart.position+Vector2(x*_unit.x,0)
		board.draw_line(a,a+Vector2(0,_chart.size.y),Color("8aafaa20"))
	for y in range(0,int(defs.map.max_z-defs.map.min_z)+1,5):
		var a:=_chart.position+Vector2(0,y*_unit.y)
		board.draw_line(a,a+Vector2(_chart.size.x,0),Color("8aafaa20"))
	for village in defs.valley.villages: _zone(village)
	board.draw_rect(Rect2(_chart.position,Vector2(12,_chart.size.y)),Color("426473"))
	for y in range(90,685,18):
		board.draw_line(Vector2(32,y),Vector2(36,y+3),Color("76a7b3"),1.,true)
	for road in defs.valley.roads:
		var chain:=PackedVector2Array()
		for coord in road.points:
			chain.append(_xy(Vector2(coord[0],coord[1])).clamp(_chart.position+Vector2.ONE*7,_chart.end-Vector2.ONE*7))
		var asphalt:bool=road.surface=="asphalt"
		board.draw_polyline(chain,Color("15272393"),road.width*_unit.x*.30+3,true)
		board.draw_polyline(chain,Color("6d746a") if asphalt else Color("857457"),road.width*_unit.x*.27,true)
		if asphalt:
			for j in range(1,chain.size()):
				if chain[j]!=chain[j-1]: board.draw_dashed_line(chain[j-1],chain[j],Color("c4be98a6"),1.,5.,true,true)
	for obstacle in defs.valley.blocked:
		var c:=_xy(Vector2(obstacle.point[0],obstacle.point[1]))
		var r:=_unit*(Vector2(obstacle.extent[0],obstacle.extent[1])+Vector2(.5,.5))
		if obstacle.kind=="rock":
			if _expanded:
				var cliff:=Rect2(c-r,r*2.)
				board.draw_rect(cliff,Color("465148"))
				board.draw_rect(cliff.grow(-.6),Color("9d9981"),false,1.)
			var peak:=c-Vector2(1,r.y)
			_poly([c-r*Vector2(1,-1),peak,c+r],Color("88988b"))
			_poly([c+Vector2(1,r.y),peak,c+r],Color("52625c"))
			_poly([peak,peak.lerp(c-r*Vector2(1,-1),.38),peak+Vector2(1,r.y*.48),peak.lerp(c+r,.33)],Color("cdd6c9"))
		else:
			var footprint:=Rect2(c-r,r*2.).grow(-3)
			board.draw_rect(footprint,Color("563b32"))
			board.draw_rect(Rect2(footprint.position,Vector2(footprint.size.x,footprint.size.y*.46)),Color("946750"))
			board.draw_rect(footprint,Color("bc9576"),false,1.)
	for village in defs.valley.villages:
		var p:=_xy(Vector2(village.point[0],village.point[1]))
		var offset:=Vector2(0.,37.) if village.point[0]<10 else Vector2(-59.,25.)
		if village.point[1]>0: offset=Vector2(-26.,27.)
		if _long_valley:
			offset=Vector2.UP*(float(village.radius)*_unit.y+13.)
			if village.point[1]>0: offset=-offset
		var label:=p+offset
		board.draw_style_box(_skin(Color("301f1dc9"),Color("bb836585"),4),Rect2(label-Vector2(48,11),Vector2(96,22)))
		_centered(label,village.name,Color("ffcca6"),14)
	if _expanded:
		for gate in defs.campaign.gates:
			var p:=_xy(Vector2(gate[0],gate[1]))
			var d:=Vector2.LEFT if gate[0]==defs.map.max_x else (Vector2.DOWN if gate[1]==defs.map.min_z else Vector2.UP)
			_arrow(p+d*5.,d,Color("dc9d73"))

func _arrow(p:Vector2,d:Vector2,color:Color):
	var left:=d.orthogonal()*4.
	_poly([p+5.*d,p-4.*d+left,p-2.*d,p-4.*d-left],color)

func _route(points:PackedVector2Array,color:Color,offset:=0.,markers:=true):
	if points.size()<2: return
	var line:=PackedVector2Array()
	for i in points.size():
		var dir:=points[maxi(0,i-1)].direction_to(points[mini(points.size()-1,i+1)])
		line.append(_xy(points[i])+dir.orthogonal()*offset)
	board.draw_polyline(line,INK,4.,true)
	board.draw_polyline(line,color,2.,true)
	if not markers: return
	var gap:=22.
	for i in range(1,line.size()):
		var a:=line[i-1]
		var b:=line[i]
		if a.is_equal_approx(b): continue
		gap+=a.distance_to(b)
		if gap>31. or (i==line.size()-1 and gap>15.):
			_arrow(a.lerp(b,.55),a.direction_to(b),color)
			gap=0.

func _freight_color(item:String)->Color:
	return {"scrap":Color("f8a66a"),"steel":BLUE,"parts":Color("d4afff")}.get(item,MINT)

func _prepare_freight():
	# Only this light overlay animates. The underlying tactical snapshot and
	# actual cart positions remain frozen while the map pauses the campaign.
	_tracks.clear()
	_phase=0.
	if _expanded:
		for run in snapshot.get("deliveries",{}).get("routes",[]):
			if not run.loaded or run.blocked: continue
			var curve:=Curve2D.new()
			var last:=_xy(run.pos)
			curve.add_point(last)
			for point in run.path:
				var next:=_xy(point)
				if not last.is_equal_approx(next):
					curve.add_point(next)
					last=next
			if curve.point_count<2: continue
			var length:=curve.get_baked_length()
			if length<6.: continue
			_tracks.append({"curve":curve,"length":length,"color":_freight_color(run.item)})
	_flow.visible=not _tracks.is_empty()
	set_process(_flow.visible)
	_flow.queue_redraw()

func _process(delta:float):
	_phase=fposmod(_phase+delta*.85,1.)
	_flow.queue_redraw()

func _draw_flow():
	for run in _tracks:
		var curve:Curve2D=run.curve
		var length:float=run.length
		var spacing:=minf(length,32.)
		var along:=_phase*spacing
		while along<length:
			var point:=curve.sample_baked(along)
			var dir:=curve.sample_baked(maxf(0.,along-2.)).direction_to(curve.sample_baked(minf(length,along+2.)))
			var side:=dir.orthogonal()
			if not dir.is_zero_approx() and _chart.has_point(point):
				var tip:=PackedVector2Array([point-5.*dir+3.5*side,point+2.*dir,point-5.*dir-3.5*side])
				_flow.draw_polyline(tip,INK,5.,true)
				_flow.draw_polyline(tip,run.color,2.8,true)
			along+=spacing

func _freight():
	for run in snapshot.get("deliveries",{}).get("routes",[]):
		if not run.loaded and not run.blocked: continue
		var color:=_freight_color(run.item)
		if run.blocked: color=DANGER
		var points:=PackedVector2Array([run.pos])
		points.append_array(PackedVector2Array(run.path))
		_route(points,color,0.,false)
		var truck:=_xy(run.pos)
		_disc(truck,7.,INK)
		if run.blocked: _danger(truck,6.)
		else: _disc(truck,4.7,color)

func _sight():
	if snapshot.night_watch:
		_ring(_xy(snapshot.buildings[0].pos),defs.watch.camp*_unit.x,Color("fed896c0"),1.25)
		for human in _guards:
			if human.guard.hp>0 and not human.get("posted",false):
				_ring(_xy(human.pos),defs.watch.scout*_unit.x,Color("9bd7feaa"),1.25)
	for building in snapshot.buildings:
		if building.sight<=0: continue
		# Follow the tower's own line tests instead of projecting a full
		# radius through mountains and shut walls.
		var origin:=Vector2i(building.pos)
		var size:=Vector2i(building.w,building.d)
		var pad:=Rect2i(origin-(size-Vector2i.ONE)/2,size)
		var tint:=GOLD if building.lantern else MINT
		var contour:=PackedVector2Array()
		for i in 121:
			var dir:=Vector2.from_angle(i*TAU/120.)
			var end:=Vector2i((dir*building.sight).round())
			var steps:=maxi(absi(end.x),absi(end.y))
			var fraction:=1.
			for j in range(1,steps):
				var delta:=Vector2i(roundi(float(end.x*j)/steps),roundi(float(end.y*j)/steps))
				if not pad.has_point(origin+delta) and not _grid.open(origin+delta):
					fraction=float(j)/steps
					break
			var p:=_xy(Vector2(origin)+dir*building.sight*fraction)
			contour.append(p.clamp(_chart.position+Vector2.ONE,_chart.end-Vector2.ONE))
		board.draw_polyline(contour,tint,1.55,true)

func _settlement():
	# Roads are shared strips of ground. Join adjacent painted cells and
	# skip the diagonal whenever the two orthogonal links already meet.
	var cells:={}
	for point in snapshot.paths: cells[Vector2i(point)]=true
	for p in cells:
		var origin:=_xy(p)
		_disc(origin,2.,Color("b7a16d"))
		for d in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i(1,1),Vector2i(-1,1)]:
			if not cells.has(p+d): continue
			if d.x and d.y and (cells.has(p+Vector2i(d.x,0)) or cells.has(p+Vector2i(0,d.y))): continue
			board.draw_line(origin,_xy(p+d),Color("b7a16d"),4.,true)
	if _expanded:
		_sight()
		_freight()
		_route(_outbound,GOLD,1.77)
		_route(_homeward,MINT,1.77)
	for b in snapshot.barriers:
		var box:=Rect2(_xy(b.pos)-_unit*.45,_unit*.9)
		board.draw_rect(box,GOLD if b.kind=="gate" else Color("aa7b51"))
		if b.kind=="gate": board.draw_rect(box.grow(-2.),INK)
	for b in snapshot.buildings:
		var center:=_xy(SiteGrid.position(b))
		var r:=Vector2(b.w,b.d)*_unit*.5
		var rect:=Rect2(center-r+Vector2.ONE*2,r*2.-Vector2.ONE*4)
		board.draw_rect(rect,Color("37605a") if b.ready else Color("625e48"))
		board.draw_rect(rect,MINT if b.ready else GOLD,false,1.)
		if b.id==0:
			board.draw_rect(rect,Color("7e5d39"))
			board.draw_rect(rect,GOLD,false,1.7)
			_centered(center,"HQ",GOLD,16)
		elif b.ready: _item(b.kind,center,minf(33.,r.x*1.52))
		else: _centered(center,"%d %%"%int(b.progress*100.),GOLD,11)
		if b.sight>0 and not _expanded: _ring(center,b.sight*_unit.x,GOLD if b.lantern else MINT,1.6)
	for item in snapshot.sources:
		if item.stock<=0: continue
		var p:=_xy(item.pos)
		_disc(p,15.,MINT if source_hover==item.id else INK)
		_disc(p,13.8,INK)
		_item(item.kind,p,20)
		var full:float=clampf(float(item.stock)/maxi(1,item.max_stock),0.,1.)
		board.draw_arc(p,14.,-PI*.5,-PI*.5+TAU*full,40,MINT,1.5,true)
	for human in snapshot.people:
		if human.state=="sheltered": continue
		if human.job=="guard": _shield(_xy(human.pos))
		else:
			_disc(_xy(human.pos),4.8,INK)
			_disc(_xy(human.pos),3.7,GOLD if human.state=="fleeing" else MINT)
	for z in snapshot.zombies:
		if z.detected and z.hp>0:
			var p:=_xy(z.pos).clamp(_chart.position+Vector2.ONE*7,_chart.end-Vector2.ONE*7)
			_disc(p,8.6,Color("2e1515d9"))
			_danger(p,7.)
	if _chart.has_point(_xy(camera_at)):
		_ring(_xy(camera_at),19.,Color("fdf9eaad"),1.35)
	for cache in snapshot.caches:
		if cache.empty: continue
		var p:Vector2=_pins[cache.id]
		var active:bool=cache.id==hover or cache.id==selected
		var tint:=BLUE if _assigned.has(cache.id) else GOLD
		if cache.id==selected:
			tint=MINT
			board.draw_circle(p,16.5,tint,false,2.,true)
		_disc(p,13.3,INK)
		_disc(p,11.8,tint)
		if not active: _disc(p,10.3,INK)
		_centered(p,str(cache.id+1),INK if active else tint,13)
	board.draw_rect(_chart,Color("759183"),false,1.)
	if source_hover>=0:
		var item:Dictionary=snapshot.sources[source_hover]
		var pos:=(_xy(item.pos)+Vector2(12,-44)).clamp(_chart.position+Vector2.ONE*4,_chart.end-Vector2(166,33))
		board.draw_style_box(_skin(INK,MINT),Rect2(pos,Vector2(160,29)))
		_text(pos+Vector2(9,20),"%s    %d / %d"%[snapshot.names[item.kind],item.stock,item.max_stock],MINT,14,true,144.)
	elif _long_valley and hover>=0 and not snapshot.caches[hover].empty:
		var spot:Dictionary=snapshot.caches[hover]
		var anchor:Vector2=_pins[hover]
		var pos:=Vector2(clampf(anchor.x-106.,_chart.position.x+4.,_chart.end.x-216.),anchor.y-54.)
		if pos.y<_chart.position.y+4.: pos.y=anchor.y+21.
		board.draw_style_box(_skin(INK,GOLD),Rect2(pos,Vector2(212,34)))
		_text(pos+Vector2(9,22),"%02d   %s"%[hover+1,tr(spot.name)],GOLD,14,true,194.)

func _legend():
	var y:=711.
	_item("wood",Vector2(40,y),23)
	_text(Vector2(55,y+5),"Holz",TEXT,14)
	_item("food",Vector2(114,y),23)
	_text(Vector2(129,y+5),"Nahrung",TEXT,14)
	_shield(Vector2(210,y))
	_text(Vector2(223,y+5),"Wache",TEXT,14)
	_disc(Vector2(296,y),4.5,MINT)
	_text(Vector2(306,y+5),"Team",TEXT,14)
	_danger(Vector2(370,y),8.)
	_text(Vector2(383,y+5),"Infiziert",TEXT,14)
	board.draw_circle(Vector2(463,y),7.,MINT,false,1.5,true)
	_text(Vector2(477,y+5),"Sicht",TEXT,14)
	_text(Vector2(28,741),"Schraffur zeigt Risikogebiete. Dreiecke markieren Sichtungen.",LOW,14,false,509.)

func _loot(cache:Dictionary)->String:
	var items:=PackedStringArray()
	for key in cache.loot:
		var amount:=int(cache.loot[key])
		var name:String=snapshot.names.get(key,key)
		if amount==1: name={"battery":"Batterie","parts":"Bauteil","meds":"Verband"}.get(key,name)
		items.append("%d %s"%[amount,name])
	return "  ·  ".join(items)

func _header():
	_text(Vector2(28,48),"DAS TAL",TEXT,27,true,138.)
	_item("moon" if snapshot.night_watch else "sun",Vector2(189,38),29.)
	_text(Vector2(213,44),"Tag %d   ·   %02d:%02d   ·   Pause"%[snapshot.day,snapshot.minute/60,snapshot.minute%60],GOLD,17,true)
	var risk:Dictionary=snapshot.risk
	var stat:=tr("Hordenrisiko    %.1f %% je Prüfung   ·   %d Gebäude")%[risk.percent,risk.count]
	if TranslationServer.get_locale().begins_with("de"): stat=stat.replace(".",",")
	if snapshot.day<7: stat=tr("Ab Tag 7    ·    ")+stat
	if risk.warning>0: stat="Horde in %d s   ·   %d Infizierte im Anmarsch"%[risk.warning,risk.incoming]
	_text(Vector2(560,44),stat,DANGER if risk.warning>0 else LOW,15,true,420.)
	board.draw_line(Vector2(28,66),Vector2(1116,66),SEAM,1.)

func _places():
	var left:=0
	for cache in snapshot.caches:
		if not cache.empty: left+=1
	_text(Vector2(560,99),"FUNDORTE",GOLD,18,true)
	_text(Vector2(692,99),"%d von %d offen"%[left,snapshot.caches.size()],MINT,15,true)
	_text(Vector2(844,98),"↑ ↓  Ziel     1 / 2  Wache     Enter  Senden",LOW,13,false,271.)
	_text(Vector2(560,125),"Name zum Ansehen anklicken. Kartenpunkt oder „Wählen“ für einen Auftrag.",LOW,14,false,555.)
	for cache in snapshot.caches:
		var area:Rect2=_labels[cache.id]
		var chosen:bool=selected==cache.id
		var active:bool=hover==cache.id
		var tint:=MINT if chosen else (LOW if cache.empty else GOLD)
		if chosen or active:
			board.draw_rect(area,Color("294b45") if chosen else Color("263f40"))
			board.draw_rect(Rect2(area.position,Vector2(3,area.size.y)),tint)
		elif cache.id%2==0: board.draw_rect(area,Color("193035"))
		var y:=area.get_center().y+5.25
		_text(Vector2(572,y),"%02d"%(cache.id+1),tint,14,true)
		_text(Vector2(605,y),cache.name,LOW if cache.empty else TEXT,15,chosen,216.)
		if not cache.empty and not _assigned.has(cache.id) and not cache.has("artifact"):
			var x:=838.
			for key in cache.loot:
				_item(key,Vector2(x,y-5.),23.)
				_text(Vector2(x+15.,y),str(int(cache.loot[key])),LOW,14,true)
				x+=55.
			continue
		var note:String=cache.get("artifact","")
		if _assigned.has(cache.id): note="Unterwegs · "+_assigned[cache.id]
		if cache.empty: note="Durchsucht"
		_text(Vector2(829,y),note,LOW if cache.empty else (GOLD if cache.has("artifact") else LOW),13,false,172.)

func _detail():
	board.draw_style_box(_skin(Color("0e1e21"),SEAM,10),DETAIL)
	if selected<0: return
	var target:Dictionary=snapshot.caches[selected]
	_text(Vector2(576,527),"%02d    %s"%[selected+1,target.name],GOLD,18,true,406.)
	var cargo:=_loot(target)
	if target.has("artifact"): cargo=target.artifact+"    ·    "+cargo
	if target.empty: cargo="Bereits durchsucht"
	_text(Vector2(576,552),cargo,TEXT,15,false,520.)
	var area:="Freies Gelände"
	for village in defs.valley.villages:
		if target.pos.distance_to(Vector2(village.point[0],village.point[1]))<=village.radius:
			area="Risikogebiet"
			break
	var seen:=0
	for enemy in snapshot.zombies:
		if enemy.detected and enemy.hp>0 and enemy.pos.distance_to(target.pos)<=6.: seen+=1
	var sightings:="%d Infizierte im Umkreis von 6 m sichtbar"%seen
	if seen==0: sightings="Keine Sichtung im Umkreis von 6 m"
	if seen==1: sightings="1 Infizierter im Umkreis von 6 m sichtbar"
	var preview:=_expanded and not _long_valley and not _outbound.is_empty() and not _homeward.is_empty()
	_text(Vector2(576,575),area+"    ·    "+sightings,DANGER if seen or area=="Risikogebiet" else LOW,14,false,353. if preview else 517.)
	if preview:
		_text(Vector2(938,575),"→ %d m"%roundi(_distances.x),GOLD,14,true,76.)
		_text(Vector2(1019,575),"↩ %d m"%roundi(_distances.y),MINT,14,true,76.)

func _travel_plan():
	var side:=Rect2(_chart.end.x+8.,MAP.position.y,MAP.end.x-_chart.end.x-8.,MAP.size.y)
	board.draw_style_box(_skin(Color("0e1e21"),SEAM),side)
	var x:=side.get_center().x
	var w:=side.size.x-20.
	var left:=side.position.x+10.
	_centered(Vector2(x,104),"ROUTE",GOLD,16)
	# Scale and bearing remain useful even when the location is depleted.
	_arrow(Vector2(x-39.,645.),Vector2.UP,LOW)
	_centered(Vector2(x-39.,630.),"N",LOW,12)
	var mark:=Vector2(x-12.,644.)
	var end:=mark+Vector2.RIGHT*_unit.x*10.
	board.draw_line(mark,end,LOW,2.)
	for p in [mark,end]: board.draw_line(p-Vector2(0,4),p+Vector2(0,4),LOW,1.5)
	_centered((mark+end)*.5-Vector2(0,15),"10 m",LOW,13)
	if selected<0: return
	_centered(Vector2(x,131),"FUNDORT %02d"%(selected+1),TEXT,14)
	board.draw_line(Vector2(left,149.),Vector2(left+w,149.),SEAM)
	if _outbound.is_empty() or _homeward.is_empty():
		var title:="Wache wählen" if person<0 else "Nicht verfügbar"
		if _blocked: title="Weg versperrt"
		elif snapshot.caches[selected].empty: title="Durchsucht"
		elif _assigned.has(selected): title="Unterwegs"
		_item("tent",Vector2(x,328.),62.)
		_centered(Vector2(x,388.),title,LOW,14)
		return
	var human:Dictionary=snapshot.people[_guide]
	_centered(Vector2(x,170.),"Vorschau" if person<0 else "Wache",LOW,14)
	_disc(Vector2(x,211.),28.,Color("223939"))
	board.draw_circle(Vector2(x,211.),28.,MINT if person>=0 else SEAM,false,1.5,true)
	_item(str(_guide),Vector2(x,211.),53.)
	_centered(Vector2(x,258.),human.name,TEXT,17)
	var total:=_leg_ticks.x+_leg_ticks.y+_leg_ticks.z
	# Round cumulative times, so displayed legs always sum to the estimate.
	var arrival:=roundi(_leg_ticks.x/20.)
	var departure:=roundi((_leg_ticks.x+_leg_ticks.y)/20.)
	var seconds:=roundi(total/20.)
	var legs:=Vector3i(arrival,departure-arrival,seconds-departure)
	var minute:=int(defs.campaign.minute_ticks)
	var finish:=int(snapshot.minute)+(int(snapshot.tick)%minute+total)/minute
	var clock:="%02d:%02d"%[(finish/60)%24,finish%60]
	if finish>=1440: clock+="  +%d"%(finish/1440)
	board.draw_line(Vector2(left+4.,294.),Vector2(left+4.,438.),SEAM,2.)
	for i in 3:
		var y:=299.+i*69.
		var color:Color=[GOLD,TEXT,MINT][i]
		_disc(Vector2(left+4.,y-5.),6.,INK)
		_disc(Vector2(left+4.,y-5.),4.,color)
		_text(Vector2(left+16.,y),["Hinweg","Vor Ort","Rückweg"][i],color,14,true,w-16.)
		var duration:="%d s"%legs[i]
		if i!=1: duration="%d m · "%roundi(_distances[i/2])+duration
		_text(Vector2(left+16.,y+21.),duration,TEXT,14,false,w-16.)
	board.draw_line(Vector2(left,480.),Vector2(left+w,480.),SEAM)
	_centered(Vector2(x,503.),"Gesamt bei 1×",LOW,14)
	_centered(Vector2(x,531.),"≈ %d s"%seconds,TEXT,22)
	_centered(Vector2(x,565.),"Rückkehr ca.",LOW,14)
	_centered(Vector2(x,592.),clock,MINT,22)

func _paint():
	if snapshot.is_empty(): return
	board.draw_style_box(_frame,Rect2(Vector2.ZERO,S))
	_header()
	_base()
	_settlement()
	if _long_valley: _travel_plan()
	_legend()
	_places()
	_detail()
