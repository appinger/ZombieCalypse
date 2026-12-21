extends CanvasLayer
## Like the radio, this inspector emits one validated request at a time.
## The cart models only interpolate the positions supplied by the simulation.
signal closed
signal order(cmd:Dictionary)
signal locate(person:int,site:int)
const Ledger=preload("res://headquarters_ledger.gd")
const SIZE:=Vector2(1096,760)
const INK:=Color("111b22")
const FACE:=Color("1a2c34")
const EDGE:=Color("425356")
const PAPER:=Color("f4f1e6")
const MUTED:=Color("b1c8c0")
const LIGHT:=Color("ffc77c")
const SOFT:=Color("87e2bc")
const WARN:=Color("ffa888")
const PAGE:=5
const ALERTS:=3
var _art=preload("res://play_ui_art.gd").new()
var _surface:ColorRect
var _panel:Panel
var _view:Control
var _world:Node3D
var _models:Dictionary={}
var _snapshot:Dictionary
var _list:Array=[]
var _selected:=-1
var _page:=0
var _minimum:=0
var _target:=1
var _tick:=-1
var _editing:=false
var _warnings:Array=[]
var _alert_page:=0
var _rendered:Array=[]
var _pool:Dictionary={}
var _used:Dictionary={}

func setup(world:Node3D):
	_world=world
	layer=33
	hide()
	_surface=ColorRect.new()
	add_child(_surface)
	_surface.color=Color("050f12c9")
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter=Control.MOUSE_FILTER_STOP
	_surface.mouse_force_pass_scroll_events=false
	_panel=Panel.new()
	_surface.add_child(_panel)
	_panel.size=SIZE
	_panel.add_theme_stylebox_override("panel",_style(INK,EDGE))
	_view=Control.new()
	_panel.add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.resized.connect(_resize)
	_resize()

func _resize():
	var scale_factor:=clampf(minf((_surface.size.x-26.)/SIZE.x,(_surface.size.y-26.)/SIZE.y),.1,1.)
	_panel.scale=Vector2.ONE*scale_factor
	_panel.position=((_surface.size-SIZE*scale_factor)*.5).round()

func open(snapshot:Dictionary,selected:=-1):
	if not snapshot.has("deliveries") or snapshot.outcome!="playing": return
	_selected=selected
	_tick=-1
	_alert_page=0
	_editing=false
	_rendered=[]
	show()
	sync(snapshot)

func close():
	if not visible: return
	hide()
	_snapshot={}
	_list=[]
	_warnings=[]
	_rendered=[]
	closed.emit()

func sync(snapshot:Dictionary):
	if not visible: return
	if not snapshot.has("deliveries") or snapshot.outcome!="playing":
		close()
		return
	if snapshot.tick==_tick and is_same(snapshot,_snapshot): return
	_snapshot=snapshot
	_tick=snapshot.tick
	_list=snapshot.research.sites
	_warnings=Ledger.collect_warnings(snapshot)
	_alert_page=mini(_alert_page,maxi(0,(_warnings.size()-1)/ALERTS))
	if _find(_list,_selected).is_empty():
		_selected=snapshot.deliveries.sites[0].id if snapshot.deliveries.sites.size() else (_list[0].id if _list.size() else -1)
		_editing=false
	# Retain the current snapshot for actions, but repaint only when a value
	# visible in this inspector changes. Paths and subsecond cart poses are
	# rendered by the map and the world, not the inspector.
	var d:Dictionary=snapshot.deliveries
	var research:Dictionary=snapshot.research
	var signature:=[_list,d.sites,_warnings,d.motor,d.priority,d.limits,research.slots,
		research.rows.A1.done,research.rows.A3.done,snapshot.stocks.charge,snapshot.stocks.scrap,
		snapshot.stocks.steel,snapshot.stocks.parts,snapshot.threats,snapshot.integrity,snapshot.day,snapshot.minute]
	for r in d.routes:
		signature.append([r.site,r.to,r.phase,r.blocked,r.amount,ceili(float(r.remaining)/20.)])
	if signature==_rendered: return
	_rendered=signature
	_refresh()

func _find(items:Array,id:int)->Dictionary:
	for entry in items:
		if entry.id==id: return entry
	return {}

func _select(id:int):
	if id!=_selected: _editing=false
	_selected=id
	_refresh()

func _refresh():
	_page=0
	for i in _list.size():
		if _list[i].id==_selected:
			_page=i/PAGE
			if _list[i].installed and not _editing:
				_minimum=_list[i].profile[0]
				_target=_list[i].profile[1]
			break
	_draw_panel()

func _jump(id:int):
	if id<0 or id>=_snapshot.buildings.size(): return
	close()
	locate.emit(-1,id)

func _supplier(id:int):
	if _find(_list,id).is_empty(): _jump(id)
	else: _select(id)

func _submit(action:String):
	if not visible or _selected<0: return
	var cmd:={"type":"delivery","action":action,"site":_selected}
	if action=="limits":
		cmd.minimum=_minimum
		cmd.target=_target
	elif action in ["install","priority","toggle"]:
		cmd={"type":"research","action":action,"id":str(_selected)}
	close()
	order.emit(cmd)

func _style(bg:Color,edge:Color)->StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=bg
	style.set_corner_radius_all(5)
	style.set_content_margin_all(0.)
	style.set_border_width_all(1)
	style.border_color=edge
	return style

func _at(kind:int,x:int,y:int,w:int,h:int)->Control:
	# Stable controls preserve focus and pointer capture while a cart moves.
	var key:=Vector3i(x,y,kind)
	if not _pool.has(key):
		var node:Control
		match kind:
			0:
				node=Panel.new()
				node.add_theme_stylebox_override("panel",_style(FACE,EDGE))
			1: node=Label.new()
			2: node=Button.new()
			3: node=TextureRect.new()
		_view.add_child(node)
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE
		node.position=Vector2(x,y)
		node.size=Vector2(w,h)
		_pool[key]=node
	_used[key]=true
	var control:Control=_pool[key]
	control.show()
	return control

func _block(x:int,y:int,w:int,h:int):
	_at(0,x,y,w,h)

func _icon(key:String,x:int,y:int,size:int):
	var art:=_at(3,x,y,size,size) as TextureRect
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture=_art.get_icon(key)
	_art.blend_icon(art)

func _label(words:String,x:int,y:int,w:int,pt:=16,tint:=PAPER):
	var label:=_at(1,x,y,w,pt+13) as Label
	label.text=words
	if label.get_theme_font_size("font_size")!=pt: label.add_theme_font_size_override("font_size",pt)
	if label.get_theme_color("font_color")!=tint: label.add_theme_color_override("font_color",tint)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _button(words:String,x:int,y:int,w:int,call:Callable,active:=false,enabled:=true,h:=42)->Button:
	var button:=_at(2,x,y,w,h) as Button
	button.text=words
	if not button.has_meta("action"):
		button.clip_text=true
		button.add_theme_font_size_override("font_size",16)
		button.add_theme_color_override("font_disabled_color",MUTED)
		button.add_theme_stylebox_override("disabled",_style(INK,EDGE))
		button.add_theme_stylebox_override("hover",_style(Color("2a5151"),SOFT))
		button.add_theme_stylebox_override("pressed",_style(INK,LIGHT))
		button.mouse_filter=Control.MOUSE_FILTER_STOP
		button.button_down.connect(_capture.bind(button))
		button.pressed.connect(_invoke.bind(button))
	if button.get_meta("active",not active)!=active:
		button.set_meta("active",active)
		button.add_theme_color_override("font_color",LIGHT if active else PAPER)
		button.add_theme_stylebox_override("normal",_style(Color("423d30") if active else FACE,LIGHT if active else EDGE))
	button.disabled=not enabled
	button.set_meta("action",call)
	return button

func _capture(button:Button):
	button.set_meta("captured",button.get_meta("action"))

func _invoke(button:Button):
	if not visible or not button.visible or button.disabled: return
	var callback:Callable=button.get_meta("action")
	if button.has_meta("captured"):
		var held:Callable=button.get_meta("captured")
		button.remove_meta("captured")
		if held.get_method()!=callback.get_method() or held.get_bound_arguments()!=callback.get_bound_arguments(): return
	callback.call()

func _draw_panel():
	_used.clear()
	_contents()
	for key in _pool:
		if not _used.has(key): _pool[key].hide()

func _contents():
	var s:=_snapshot
	var d:Dictionary=s.deliveries
	_label("LIEFERUNGEN",28,16,320,26,LIGHT)
	_label(tr("Hauptzelt")+"   %d / %d"%[s.integrity,s.max_integrity],370,22,195,17,WARN if s.threats else SOFT)
	_label(tr("Strom")+"   "+str(s.stocks.charge)+"     ·     "+tr("Schrott")+"   "+str(s.stocks.scrap),570,22,298,17)
	_button("Esc   ·   Schließen",874,14,194,close)
	_label("BETRIEBE",28,79,130,15,MUTED)
	for slot in PAGE:
		var i:=_page*PAGE+slot
		if i>=_list.size(): break
		var m:Dictionary=_list[i]
		var y:=116+slot*64
		var row:=_button("",28,y,308,_select.bind(m.id),_selected==m.id,true,59)
		row.tooltip_text=tr(m.label)
		_icon(m.kind,38,y+4,50)
		_label(tr(m.label)+"   #"+str(m.id),103,y+2,220,17)
		_label(tr(s.buildings[m.id].get("status",m.status)),103,y+27,220,15,MUTED)
	if _list.size()>PAGE:
		_button("‹",175,76,43,_select.bind(_list[maxi(0,(_page-1)*PAGE)].id),false,_page>0,32)
		_label("%d / %d"%[_page+1,ceili(float(_list.size())/PAGE)],235,78,56)
		_button("›",293,76,43,_select.bind(_list[mini(_list.size()-1,(_page+1)*PAGE)].id),false,(_page+1)*PAGE<_list.size(),32)
	_draw_warnings()
	_label("Transportwagen" if d.motor else "Handkarren",28,710,262,16,MUTED)
	if s.threats>0:
		_label(tr("LAGER IN GEFAHR")+"   ·   "+str(s.threats),362,710,690,17,WARN)
	else:
		_label(tr("Tag")+" %d    ·    %02d:%02d"%[s.day,s.minute/60,s.minute%60],362,710,690,17,MUTED)
	if _selected<0:
		_block(362,107,706,214)
		_label("Noch keine Betriebe",386,135,640,22)
		_label("Baue ein Holzfällerlager und danach einen Schrottplatz.",386,196,652,17,MUTED)
		_label("Schrottplatz  →  Gießerei  →  Werkstatt  →  Lagerzelt",386,249,660,17,LIGHT)
		return
	var machine:=_find(_list,_selected)
	_button("→   "+tr(machine.label)+"   #"+str(_selected),362,68,353,_jump.bind(_selected))
	_label(tr(machine.product)+"   ·   "+str(machine.stock),759,75,298,18,SOFT)
	var local:=_find(d.sites,_selected)
	_block(362,117,706,235)
	if local.is_empty():
		_label("Direktversorgung",385,140,640,20,SOFT)
		_label("Dieser Betrieb verwendet den gemeinsamen Vorrat.",385,193,652,17)
		_direct_link(machine)
	else: _draw_supply(d,local)
	_draw_machine(d,machine)
	_draw_drive(machine)

func _shortage(local:Dictionary)->int:
	if local.is_empty() or local.input=="": return 0
	var needs:Dictionary=_snapshot.catalog[local.kind].recipe.inputs
	return maxi(0,int(needs.get(local.input,0))-int(local.received))

func _missing(local:Dictionary)->String:
	var qty:=_shortage(local)
	var name:=tr(_snapshot.names[local.input])
	return tr("%d %s fehlt" if qty==1 else "%d %s fehlen")%[qty,name]

func _alerts_next():
	_alert_page=(_alert_page+1)%ceili(float(_warnings.size())/ALERTS)
	_draw_panel()

func _draw_warnings():
	_label("ENGPÄSSE",28,448,158,15,WARN if _warnings.size() else MUTED)
	if _warnings.size()>ALERTS:
		_button("%d / %d   ›"%[_alert_page+1,ceili(float(_warnings.size())/ALERTS)],222,446,114,_alerts_next,false,true,32)
	if _warnings.is_empty():
		_label("Keine gemeldeten Engpässe",28,491,305,16,SOFT)
	for slot in ALERTS:
		var i:=_alert_page*ALERTS+slot
		if i>=_warnings.size(): break
		var issue:Dictionary=_warnings[i]
		var ids:Array=issue.ids
		var id:int=ids[(ids.find(_selected)+1)%ids.size()]
		var cause:=tr(issue.text)
		var local:=_find(_snapshot.deliveries.sites,id)
		if _shortage(local)>0 and issue.text==_snapshot.names[local.input]+" fehlt": cause=_missing(local)
		if ids.size()>1: cause+="   ×%d"%ids.size()
		var label:=tr(_snapshot.catalog[_snapshot.buildings[id].kind].name)+"   #"+str(id)
		var y:=488+slot*69
		var jump:=_jump.bind(id) if issue.text=="Arbeitskraft fehlt" else _supplier.bind(id)
		var btn:=_button("",28,y,308,jump,id==_selected,true,62)
		btn.tooltip_text=label+"\n"+cause
		_label(cause,41,y+3,270,16,WARN)
		_label("→   "+label,41,y+29,270,15,MUTED)

func _direct_link(m:Dictionary):
	var b:Dictionary=_snapshot.buildings[m.id]
	var status:String=b.get("status",m.status)
	var source:=-1
	for site in _snapshot.buildings:
		if not site.ready or site.id==m.id: continue
		var product:String=_snapshot.catalog[site.kind].get("recipe",{}).get("product","")
		if site.kind=="lumber": product="wood"
		elif site.kind=="garden": product="food"
		if product!="" and status==_snapshot.names[product]+" fehlt":
			source=site.id
			break
	if source<0:
		_label(status,385,243,652,17,LIGHT)
		return
	var title:=tr(_snapshot.catalog[_snapshot.buildings[source].kind].name)
	_button(tr(status)+"    →    "+title+"   #"+str(source),382,240,663,_supplier.bind(source))

func _draw_drive(m:Dictionary):
	_block(362,640,706,56)
	var manual:bool=not m.installed or not m.enabled
	var mode:=tr("Handbetrieb") if manual else tr("Mechanische Hilfe" if m.get("assisted",false) else "Automatisch")
	if m.installed and m.enabled and m.status=="Personal vor Ort" and not m.get("assisted",false): mode=tr("Handbetrieb")
	_icon(m.kind,377,644,47)
	_label(mode,438,653,211,16,SOFT if not manual else PAPER)
	if not m.installed:
		_label(tr("Arbeitskräfte")+"   "+str(_snapshot.buildings[m.id].present),722,653,308,16,MUTED)
		return
	var name:=tr("Sägeautomat" if m.kind=="lumber" else "Riemenantrieb")
	if _snapshot.research.rows.A2.done: name+="   +   "+tr("Sortiertisch")
	_label(name,678,653,366,16,LIGHT)

func _draw_supply(d:Dictionary,local:Dictionary):
	var numbers:=[["Vor Ort",local.stock],["Reserviert",local.reserved],["Unterwegs",local.moving],["Freie Plätze",int(d.capacity)-int(local.stock)-int(local.moving)]]
	for i in numbers.size():
		_label(numbers[i][0],382+i*170,128,165,15,MUTED)
		_label(str(numbers[i][1]),382+i*170,153,155,23,SOFT)
	if local.input!="":
		var supplier:=-1
		for source in d.sites:
			if source.item==local.input:
				supplier=source.id
				break
		var arrival:=""
		for r in d.routes:
			if r.to==_selected and r.item==local.input and r.phase in ["out","loading"]:
				supplier=r.site
				arrival="   ·   "+(tr("Blockiert") if r.blocked else "~ %d s"%ceili(float(r.remaining)/20.))
				break
		var origin:=tr("Kein Lieferant")
		if supplier>=0: origin=tr(_snapshot.catalog[_snapshot.buildings[supplier].kind].name)+"   #"+str(supplier)
		var title:=_missing(local) if _shortage(local)>0 else tr(_snapshot.names[local.input])+"   "+str(local.received)
		if local.incoming>0: title+="   ·   "+str(local.incoming)+" "+tr("Unterwegs")+arrival
		_button(title+"    →    "+origin,382,193,663,_supplier.bind(supplier),_shortage(local)>0,supplier>=0,34)
	else: _label("Schrott wird vor Ort geborgen.",382,193,650,16)
	var route:Dictionary={}
	for r in d.routes:
		if r.site==_selected: route=r
	var dest:Dictionary=_snapshot.buildings[local.destination]
	var destination:=tr(_snapshot.catalog[dest.kind].name)+"   #"+str(local.destination)
	var status:String=tr(local.reason) if local.reason!="" else tr("Abholbereit")
	if route:
		status=tr({"loading":"Beladen","out":"Unterwegs","back":"Leerfahrt","return":"Rücktransport"}[route.phase])
		status+="   ·   "+(tr("Blockiert") if route.blocked else "~ %d s"%ceili(float(route.remaining)/20.))
	_button(status+"    →    "+destination,382,237,663,_supplier.bind(local.destination),false,local.destination!=_selected,34)
	_button("Jetzt liefern",382,290,196,_submit.bind("send"),false,route.is_empty() and local.stock>0)
	_button("Zurückrufen",588,290,194,_submit.bind("recall"),false,route.get("phase") in ["loading","out"])
	_button("Automatisch" if local.auto else "Einzelaufträge",792,290,253,_submit.bind("auto"),local.auto)

func _draw_machine(d:Dictionary,m:Dictionary):
	_block(362,367,706,260)
	_label("MASCHINEN",382,378,234,16,LIGHT)
	var research:Dictionary=_snapshot.research
	_label(tr("Technikerplätze")+"   "+str(research.slots),746,378,280,16,MUTED)
	if not m.installed:
		_label("Handbetrieb",382,419,490,20)
		_label(tr("Umbau")+"   ·   "+str(research.parts)+" "+tr("Bauteile")+"   ·   "+str(research.steel)+" "+tr("Stahl"),382,470,655,17)
		var tech:="A3" if m.kind=="lumber" else "A1"
		var ready:bool=research.rows[tech].done and _snapshot.stocks.steel>=research.steel and _snapshot.stocks.parts>=research.parts
		_button(tech+"   ·   "+tr("Antrieb einbauen"),382,538,324,_submit.bind("install"),false,ready)
		return
	var mode:String=tr("Mechanische Hilfe") if m.get("assisted",false) else tr(m.status)
	_label(mode+"   ·   "+tr("Wartung")+"   "+str(m.service)+" / "+str(d.service),382,413,660,17,SOFT)
	_button("Antrieb aus" if m.enabled else "Antrieb ein",382,452,316,_submit.bind("toggle"),m.enabled)
	_button("E4   ·   "+tr("Vorrang"),711,452,334,_submit.bind("priority"),m.priority,d.priority)
	_label("Mindestbestand",382,502,210,15,MUTED)
	_label("Zielbestand",603,502,200,15,MUTED)
	for i in 2:
		var x:=382+221*i
		_button("−",x,543,52,_adjust.bind(i,-1),false,d.limits)
		_label(str(_minimum if i==0 else _target),x+78,548,68,18)
		_button("+",x+145,543,52,_adjust.bind(i,1),false,d.limits)
	_button("A4   ·   "+tr("Übernehmen"),824,543,221,_submit.bind("limits"),false,d.limits)
	_label("Unter dem Mindestbestand starten, am Ziel anhalten.",382,591,660,14,MUTED)

func _adjust(which:int,step:int):
	_editing=true
	if which==0: _minimum=clampi(_minimum+step,0,_target-1)
	else: _target=clampi(_target+step,_minimum+1,_snapshot.capacity)
	_draw_panel()

func _part(parent:Node3D,pos:Vector3,extent:Vector3,tint:Color,wheel:=false)->MeshInstance3D:
	var piece:=MeshInstance3D.new()
	if wheel:
		var tire:=CylinderMesh.new()
		tire.top_radius=extent.x
		tire.bottom_radius=extent.x
		tire.height=extent.y
		tire.radial_segments=12
		piece.mesh=tire
		piece.rotation.z=PI*.5
	else:
		var box:=BoxMesh.new()
		box.size=extent
		piece.mesh=box
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=.86
	piece.material_override=mat
	piece.position=pos
	parent.add_child(piece)
	return piece

func _cart(item:String)->Node3D:
	var cart:=Node3D.new()
	_world.add_child(cart)
	var frame:=Color("986037")
	_part(cart,Vector3(0,.29,0),Vector3(.72,.12,1.08),frame)
	for side in [-1,1]:
		_part(cart,Vector3(side*.35,.43,0),Vector3(.055,.185,1.06),Color("c48c50"))
		for axle in [-1,1]:
			_part(cart,Vector3(side*.43,.21,axle*.35),Vector3(.21,.105,0),INK,true)
			_part(cart,Vector3(side*.49,.21,axle*.35),Vector3(.092,.028,0),LIGHT,true)
	var paint:Color={"scrap":Color("ac563a"),"steel":Color("98b5b4"),"parts":Color("eab665")}[item]
	var cargo:=_part(cart,Vector3(0,.54,0),Vector3(.61,.39,.87),paint)
	cargo.name="Cargo"
	for z in [-.28,.28]: _part(cargo,Vector3(0,.2,z),Vector3(.62,.027,.059),INK)
	return cart

func animate(snapshot:Dictionary,mix:float):
	if not snapshot.has("deliveries"): return
	var routes:Array=snapshot.deliveries.routes
	if routes.is_empty() and _models.is_empty(): return
	var active:={}
	for route in routes:
		var key:String=str(route.site)+route.item
		active[key]=true
		if not _models.has(key): _models[key]=_cart(route.item)
		var cart:Node3D=_models[key]
		cart.show()
		cart.get_node("Cargo").visible=route.loaded
		var point:Vector2=route.prev.lerp(route.pos,mix)
		var floor_y:float=_world.land.height(point.x,point.y)
		cart.position=Vector3(point.x,floor_y,point.y)
		var heading:Vector2=route.pos-route.prev
		if not heading.is_zero_approx(): cart.rotation.y=atan2(heading.x,heading.y)
	for key in _models:
		if not active.has(key): _models[key].hide()
