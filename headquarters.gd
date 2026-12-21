extends CanvasLayer
## Tent ledger. The owner pauses the campaign and processes every request.
signal closed
signal order(cmd:Dictionary)
signal action(key:String)
signal locate(person:int,site:int)
const Ledger=preload("res://headquarters_ledger.gd")
const Data=preload("res://frontier_data.gd")
const SIZE:=Vector2(1260,790)
const INK:=Color("111b22")
const FACE:=Color("1a2931")
const SMOKE:=Color("20363b")
const LINE:=Color("425356")
const COPPER:=Color("c48657")
const GOLD:=Color("ffcc82")
const IVORY:=Color("fff3dc")
const MUTED:=Color("bdd0cc")
const MINT:=Color("98dfc8")
const RED:=Color("ff9c81")
const ROLES={"auto":"Flexibel","wood":"Holz","food":"Nahrung","build":"Bauen","guard":"Wache"}
var _art=preload("res://play_ui_art.gd").new()
var _rules:Dictionary
var _screen:ColorRect
var _panel:Panel
var _sheet:Control
var _detail:Control
var _inventory_labels:Dictionary={}
var _active:=""
var _bold:FontVariation
var _s:Dictionary
var _site:Dictionary
var _ledger:Ledger
var _goods:="food"
var _warning:=0
var _pages:=[0,0,0]
var _buttons:Dictionary={}

func setup(rules:Dictionary={}):
	_rules=rules.campaign if rules.has("campaign") else Data.definitions().campaign
	layer=34
	hide()
	_bold=FontVariation.new()
	_bold.base_font=ThemeDB.fallback_font
	_bold.variation_embolden=.65
	_screen=ColorRect.new()
	add_child(_screen)
	_screen.color=Color("050c12d6")
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter=Control.MOUSE_FILTER_STOP
	_screen.mouse_force_pass_scroll_events=false
	_panel=Panel.new()
	_screen.add_child(_panel)
	_panel.size=SIZE
	var frame:=_style(INK,Color("d3a873"),8)
	frame.shadow_size=22
	frame.shadow_color=Color("03080da0")
	_panel.add_theme_stylebox_override("panel",frame)
	_screen.resized.connect(_resize)
	_resize()

func _resize():
	var factor:=clampf(minf((_screen.size.x-24.)/SIZE.x,(_screen.size.y-24.)/SIZE.y),.1,1.12)
	_panel.scale=Vector2.ONE*factor
	_panel.position=((_screen.size-SIZE*factor)*.5).round()

func open(snapshot:Dictionary,site_id:=0):
	if site_id<0 or site_id>=snapshot.buildings.size() or snapshot.buildings[site_id].kind!="tent": return
	_site=snapshot.buildings[site_id]
	_s={}
	_goods="food"
	_warning=0
	_pages=[0,0,0]
	show()
	sync(snapshot)

func sync(snapshot:Dictionary):
	if not visible or is_same(snapshot,_s): return
	var id:int=_site.id
	if id>=snapshot.buildings.size() or snapshot.buildings[id].kind!="tent":
		close()
		return
	_s=snapshot
	_site=snapshot.buildings[id]
	_ledger=Ledger.new(snapshot)
	_warning=clampi(_warning,0,maxi(0,_ledger.warnings.size()-1))
	_paint()

func close():
	if not visible: return
	hide()
	_s={}
	_site={}
	_ledger=null
	closed.emit()

func _request(cmd:Dictionary):
	if not visible: return
	close()
	order.emit(cmd)

func _action(key:String):
	if not visible: return
	close()
	action.emit(key)

func _locate(person:int,site:int):
	if not visible: return
	close()
	locate.emit(person,site)

func _choose(key:String):
	_goods=key
	_pages=[0,0,0]
	var found:=false
	for i in _ledger.warnings.size():
		var issue:Dictionary=_ledger.warnings[i]
		if key not in issue.keys: continue
		if not found: _warning=i
		found=true
		# Prefer a missing input over a general workshop warning.
		if issue.text==_ledger.rows[key].name+" fehlt":
			_warning=i
			break
	_refresh_detail()

func _cycle(section:int):
	_pages[section]+=1
	_refresh_detail()

func _next_issue():
	_warning=(_warning+1)%_ledger.warnings.size()
	var key:String=_ledger.warnings[_warning].key
	if _ledger.rows.has(key): _goods=key
	_pages=[0,0,0]
	_refresh_detail()

func _style(bg:Color,edge:Color,radius:=4)->StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=bg
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(0.)
	if edge.a>0:
		style.set_border_width_all(1)
		style.border_color=edge
	return style

func _put(node:Control,x:int,y:int,w:int,h:int):
	_sheet.add_child(node)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)

func _box(x:int,y:int,w:int,h:int,bg:Color,edge:=Color.TRANSPARENT,radius:=4):
	var panel:=Panel.new()
	panel.add_theme_stylebox_override("panel",_style(bg,edge,radius))
	_put(panel,x,y,w,h)

func _line(x:int,y:int,w:int,h:int,tint:=LINE):
	var rect:=ColorRect.new()
	rect.color=tint
	_put(rect,x,y,w,h)

func _text(words:String,x:int,y:int,w:int,pt:=16,ink:=IVORY,bold:=false,align:=HORIZONTAL_ALIGNMENT_LEFT)->Label:
	var label:=Label.new()
	label.text=words
	label.add_theme_font_size_override("font_size",pt)
	if bold: label.add_theme_font_override("font",_bold)
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment=align
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	_put(label,x,y,w,pt+11)
	return label

func _icon(key:String,x:int,y:int,size:int):
	var icon:=TextureRect.new()
	icon.texture=_art.get_icon(key)
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.blend_icon(icon)
	_put(icon,x,y,size,size)

func _button(id:String,title:String,x:int,y:int,w:int,h:int,fn:Callable,active:=false,enabled:=true,flat:=false)->Button:
	var btn:=Button.new()
	btn.text=title
	btn.clip_text=true
	btn.add_theme_font_size_override("font_size",16)
	btn.add_theme_color_override("font_color",GOLD if active else IVORY)
	btn.add_theme_color_override("font_disabled_color",Color("9eafad"))
	var fill:=Color("443829") if active else (Color.TRANSPARENT if flat else SMOKE)
	var border:=COPPER if active else (Color.TRANSPARENT if flat else LINE)
	btn.add_theme_stylebox_override("normal",_style(fill,border))
	btn.add_theme_stylebox_override("hover",_style(Color("305054"),MINT))
	btn.add_theme_stylebox_override("pressed",_style(INK,GOLD))
	btn.add_theme_stylebox_override("disabled",_style(Color.TRANSPARENT if flat else INK,border))
	btn.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,GOLD))
	btn.pressed.connect(fn)
	btn.disabled=not enabled
	_put(btn,x,y,w,h)
	btn.mouse_filter=Control.MOUSE_FILTER_STOP
	_buttons[id]=btn
	return btn

func _paint():
	if _sheet:
		_sheet.hide()
		_sheet.queue_free()
	_buttons.clear()
	_inventory_labels.clear()
	_active=""
	_detail=null
	_sheet=Control.new()
	_panel.add_child(_sheet)
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header()
	_inventory()
	_people()
	_footer()
	_refresh_detail()

func _refresh_detail():
	# Selection only changes the ledger highlight and the centre column.
	# Keep the roster, header controls and their focus alive.
	if _active!=_goods:
		for key in [_active,_goods]:
			if key=="": continue
			var on:bool=key==_goods
			var style:=_style(Color("443829"),COPPER) if on else _style(Color.TRANSPARENT,Color.TRANSPARENT)
			_buttons["goods_"+key].add_theme_stylebox_override("normal",style)
			_inventory_labels[key].add_theme_color_override("font_color",GOLD if on else IVORY)
		_active=_goods
	if _detail:
		_detail.hide()
		_detail.queue_free()
		for key in ["more0","more1","more2","issue_next","issue"]: _buttons.erase(key)
	var page:=_sheet
	_detail=Control.new()
	_detail.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_detail)
	_detail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet=_detail
	_circuit()
	_sheet=page

func _header():
	_box(2,2,1256,112,Color("192930"))
	var landscape:=TextureRect.new()
	landscape.texture=_art.valley()
	landscape.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	landscape.modulate=Color("d3c4a865")
	_put(landscape,3,3,176,110)
	_icon("tent",38,4,110)
	_line(178,4,1,108,COPPER)
	_line(2,113,1256,1,COPPER)
	_text("Lagerzentrale",201,14,310,29,GOLD,true)
	var time:="%02d:%02d"%[_s.minute/60,_s.minute%60]
	_text(tr("Tag")+" %d    ·    "%_s.day+time+"    ·    "+tr("Zelt")+" #%d"%_site.id,202,61,305,16,MUTED)
	var integrity:float=float(_s.integrity)/_s.max_integrity
	var capacity:int=_site.beds
	var assigned:int=_site.residents.size()
	for i in 2:
		var x:=515+i*174
		_text("Hauptzelt" if i==0 else "Betten im Zelt",x,14,157,15,MUTED)
		var count:="%d / %d"%[_s.integrity,_s.max_integrity] if i==0 else "%d / %d"%[assigned,capacity]
		_text(count,x,39,160,20,IVORY,true)
		var pct:=integrity if i==0 else float(assigned)/maxi(1,capacity)
		_line(x,81,138,4,LINE)
		_line(x,81,int(138*pct),4,(MINT if integrity>.5 else RED) if i==0 else GOLD)
	var spec:Dictionary=_s.catalog.tent
	var upgrade:=tr("Ausbauen")+"   ·   %d "%int(spec.upgrade)+tr("Holz")
	if not _site.ready or _site.upgrading: upgrade=tr("Im Bau")+"   %d %%"%int(_site.progress*100.)
	elif _site.level>=2: upgrade=tr("Voll ausgebaut")
	var can:bool=_site.ready and _site.level<2 and not _site.upgrading and _s.wood>=spec.upgrade
	_button("upgrade",upgrade,858,14,265,40,_request.bind({"type":"upgrade","site":_site.id}),can,can).tooltip_text=tr(spec.benefit)
	var repair:=tr("Reparieren")+"   ·   %d "%_rules.repair_wood+tr("Holz")+" + %d "%_rules.repair_parts+tr("Bauteil")
	can=_s.integrity<_s.max_integrity and _s.wood>=_rules.repair_wood and _s.stocks.parts>=_rules.repair_parts
	if _s.integrity==_s.max_integrity: repair=tr("Hauptzelt intakt")
	_button("repair",repair,858,61,265,40,_request.bind({"type":"repair"}),false,can).tooltip_text=tr("Hauptzelt")+"   +%d"%_rules.repair_hp
	_button("close","Esc   ×",1134,14,105,40,close)
	_button("copy","Kopie",1134,61,105,40,_action.bind("copy")).tooltip_text=tr("Zelt als Bauplan wählen")

func _inventory():
	_box(20,130,342,580,FACE,LINE)
	_text("VORRÄTE",37,139,145,17,GOLD,true)
	_text("Lager",175,141,96,14,MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_text("Transit",279,141,64,14,MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(35,175,310,1)
	for i in Ledger.GOODS.size():
		var key:String=Ledger.GOODS[i]
		var item:Dictionary=_ledger.rows[key]
		var y:=184+i*40
		var active:=_goods==key
		var button:=_button("goods_"+key,"",27,y,328,38,_choose.bind(key),active,true,true)
		button.tooltip_text=tr(item.name)+"   ·   "+tr("Vor Ort")+" %d   ·   "%item.local+tr("Unterwegs")+" %d"%item.moving
		_icon(_ledger.icon(key),34,y+2,33)
		_inventory_labels[key]=_text(item.name,76,y+5,110,16)
		if _ledger.issue(key): _line(28,y+9,3,20,RED)
		_text("%d / %d"%[item.stock,item.limit],187,y+5,85,16,IVORY,true,HORIZONTAL_ALIGNMENT_RIGHT)
		_text("+%d"%item.moving if item.moving else "–",281,y+5,59,16,MINT if item.moving else LINE,false,HORIZONTAL_ALIGNMENT_RIGHT)
		if not active: _line(74,y+37,265,1,Color("ffffff0b"))

func _people():
	_box(894,130,346,580,FACE,LINE)
	_button("roster","",902,134,168,38,_action.bind("roster"),false,true,true)
	_text("BEWOHNER",910,139,132,17,GOLD,true)
	_text("›",1042,135,19,23,GOLD,true)
	_text("%d / %d "%[_s.people.size(),_s.beds]+tr("Betten"),1054,141,170,15,MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(910,175,313,1)
	for person in _s.people:
		var id:int=person.id
		var y:=183+id*52
		var here:bool=person.home==_site.id
		var job:String=ROLES.get(person.job,person.job)
		if person.station>=0: job=_s.catalog[_s.buildings[person.station].kind].name
		var title:String=person.name+"   ·   "+tr(job)
		var btn:=_button("who"+str(id),"",900,y,249,50,_locate.bind(id,-1),false,true,true)
		btn.tooltip_text=title+"\n"+tr(person.activity)+"\n"+tr("Wohnort")+"   ·   "+_name(person.home)
		_icon(str(id),904,y+1,48)
		_text(person.name,959,y,60,16,IVORY,true)
		_text(job,1021,y+1,121,14,MINT if person.job=="guard" else MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
		_text(person.activity,959,y+22,184,14,MUTED)
		var ready:bool=_site.ready and not here and person.state not in ["sleep","home"] and _site.residents.size()<_site.beds
		var move:=_button("home"+str(id),"Hier" if here else "Einzug",1154,y+8,72,34,_request.bind({"type":"home","site":_site.id,"person":id}),here,ready)
		move.tooltip_text=tr("Wohnort")+"   ·   "+_name(person.home)
		if id+1<_s.people.size(): _line(957,y+50,267,1,Color("ffffff10"))

func _name(id:int)->String:
	var site:Dictionary=_s.buildings[id]
	return tr(_s.catalog[site.kind].name)+"  #"+str(id)

func _inspect_site(id:int):
	if _s.has("deliveries"):
		for machine in _s.research.sites:
			if machine.id==id:
				_action("deliveries_"+str(id))
				return
	_locate(-1,id)

func _circuit():
	var item:Dictionary=_ledger.rows[_goods]
	_box(378,130,500,580,FACE,LINE)
	_text("WARENKREISLAUF",396,139,320,17,GOLD,true)
	_text("%02d   /   %02d"%[Ledger.GOODS.find(_goods)+1,Ledger.GOODS.size()],736,140,122,15,MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(395,175,465,1)
	_icon(_ledger.icon(_goods),395,181,57)
	_text(item.name,463,191,218,23,IVORY,true)
	_text(tr("Gesamt")+"   "+str(item.total),671,193,186,19,MINT,true,HORIZONTAL_ALIGNMENT_RIGHT)
	var parts:=[["Lager",item.stock,GOLD],["Vor Ort",item.local,COPPER],["Unterwegs",item.moving,MINT]]
	_line(400,243,456,6,LINE)
	var x:=400
	for i in parts.size():
		var part:Array=parts[i]
		var width:=roundi(456.*float(part[1])/maxi(1,item.total))
		if width>0: _line(x,243,width,6,part[2])
		x+=width
		_text(tr(part[0])+"   "+str(part[1]),400+149*i,253,157,15,part[2])
	var held:=tr("Davon vor Ort reserviert")+"   "+str(item.reserved)
	var recipe:Dictionary=_s.catalog.get(item.maker,{}).get("recipe",{})
	if not item.reserved and not recipe.get("inputs",{}).is_empty():
		var needs:=PackedStringArray()
		for key in recipe.inputs: needs.append("%d "%int(recipe.inputs[key])+tr(_s.names[key]))
		var level:int=_s.buildings[item.sources[0]].level if item.sources.size() else 1
		held=" + ".join(needs)+"   →   %d "%int(recipe.yield_by_level[level-1])+tr(item.name)
	_text(held,400,280,454,14,MUTED)
	var active:=_circuit_rows(item)
	for i in 3:
		var entries:Array=active[i]
		var index:int=_pages[i]%entries.size()
		var entry:Dictionary=entries[index]
		var y:=318+i*83
		var jump:Callable
		if entry.has("person"): jump=_locate.bind(entry.person,-1)
		elif entry.has("site"): jump=_inspect_site.bind(entry.site)
		elif entry.has("action"): jump=_action.bind(entry.action)
		else: jump=_action.bind("map")
		var btn:=_button("flow"+str(i),"",395,y,388 if entries.size()>1 else 465,68,jump,false,true,true)
		btn.tooltip_text=entry.title+"\n"+entry.note
		_box(403,y+5,57,57,SMOKE,LINE)
		_icon(entry.art,406,y+8,51)
		if i<2:
			_line(431,y+62,2,20,COPPER)
			_text("⌄",418,y+60,28,21,GOLD,false,HORIZONTAL_ALIGNMENT_CENTER)
		var heading:String=tr(["Quelle","Transport","Verbrauch"][i])+"    ·    "+entry.title
		var width:=300 if entries.size()>1 else 378
		_text(heading,475,y+5,width,16,IVORY,true)
		_text(entry.note,475,y+32,width,15,MINT if i==1 else MUTED)
		if entries.size()>1:
			_button("more"+str(i),"%d/%d  ›"%[index+1,entries.size()],785,y+14,75,38,_cycle.bind(i))
	_warning_strip()

func _circuit_rows(item:Dictionary)->Array:
	var sources:=[]
	var trips:=[]
	var sinks:=[]
	for id in item.sources:
		sources.append(_building_link(id,true))
	if _goods in ["wood","food"]:
		var left:=0
		for source in _s.sources:
			if source.kind==_goods: left+=int(source.stock)
		sources.append({"title":tr("Wald" if _goods=="wood" else "Beerensträucher"),"note":tr("In der Natur")+"   ·   "+str(left),"art":_goods,"action":"map"})
	if sources.is_empty():
		if item.maker!="":
			var spec:Dictionary=_s.catalog[item.maker]
			var lock:String=_s.locks.get(item.maker,"")
			var cost:=tr("Baukosten")+"   ·   %d "%int(spec.wood)+tr("Holz")
			sources.append({"title":tr(spec.name),"note":tr(lock) if lock!="" else cost,"art":item.maker,"action":"map"})
		else:
			sources.append({"title":tr("Fundorte und Funk"),"note":tr("Auf der Karte erkunden"),"art":"cache","action":"map"})
	for trip in item.trips:
		if trip.has("person"):
			var p:Dictionary=_s.people[trip.person]
			trips.append({"title":p.name,"note":str(trip.amount)+"   ·   "+tr(p.activity),"person":p.id,"art":str(p.id)})
		else:
			var eta:=tr("Blockiert") if trip.blocked else "~ %d s"%ceili(trip.remaining/20.)
			var source:int=trip.site if trip.site>0 else trip.to
			trips.append({"title":_name(trip.to),"note":str(trip.amount)+"   ·   "+_name(trip.from)+"   →   "+eta,"action":"deliveries_"+str(source) if source>0 else "deliveries","art":"trade"})
	if trips.is_empty():
		var key:="deliveries" if _s.has("deliveries") and _goods in ["scrap","steel","parts"] else "map"
		trips.append({"title":tr("Keine Fracht unterwegs"),"note":tr("Lieferungen öffnen" if key=="deliveries" else "Karte öffnen"),"art":"trade","action":key})
	for id in item.sinks:
		sinks.append(_building_link(id,false))
	if sinks.is_empty() or _goods in ["food","fish","stew","wood","parts","scrap"]:
		var note:=tr("Lagerbestand")+"   ·   %d / %d"%[item.stock,item.limit]
		if _goods in ["food","fish","stew"]:
			note=tr("Nächste Mahlzeit")+"   ·   %d s"%_ledger.remaining
		sinks.append({"title":tr(Ledger.USES[_goods]),"note":note,"art":"people" if _goods in ["food","fish","stew"] else "tent","action":"map"})
	return [sources,trips,sinks]

func _building_link(id:int,source:bool)->Dictionary:
	var b:Dictionary=_s.buildings[id]
	var detail:=tr(b.get("status","In Betrieb"))
	if not b.ready or b.upgrading:
		detail=tr("Im Bau")+"   ·   %d %%"%int(b.progress*100.)
	elif b.get("staff_waiting",false): detail=tr("Arbeitskraft fehlt")
	elif b.kind=="tower" or b.kind=="garden":
		detail=tr("Vor Ort")+"   ·   %d / %d"%[b.stock,b.limit]
	elif b.kind=="lumber": detail=tr("Holz je Lieferung")+"   +%d"%b.level
	elif b.kind=="smith": detail=tr("Arbeitskräfte")+"   ·   %d / %d"%[b.present,b.level]
	else:
		var recipe:Dictionary=_s.catalog[b.kind].get("recipe",{})
		if source and not recipe.is_empty():
			detail+="   ·   +%d / %d s"%[recipe.yield_by_level[b.level-1],ceili(recipe.ticks/20.)]
		elif not source and recipe.get("inputs",{}).has(_goods):
			detail+="   ·   %d "%recipe.inputs[_goods]+tr("je Charge")
	return {"title":_name(id),"note":detail,"art":b.kind,"site":id}

func _warning_strip():
	var items:=_ledger.warnings
	_box(396,572,464,117,Color("342d28") if not items.is_empty() else SMOKE,Color("775643") if not items.is_empty() else LINE)
	if items.is_empty():
		_text("VERSORGUNG",413,581,421,15,MINT,true)
		_text("Keine gemeldeten Engpässe",413,614,421,18,IVORY,true)
		_text("Wähle links eine Ware für ihren Weg durchs Lager.",413,648,425,15,MUTED)
		return
	var item:Dictionary=items[_warning]
	_text("ENGPÄSSE",413,581,237,15,RED,true)
	if items.size()>1: _button("issue_next","%d / %d   ›"%[_warning+1,items.size()],741,581,104,34,_next_issue)
	var key:String=_goods if _goods in item.keys else item.key
	var id:int=item.by_item[key]
	var fn:=_inspect_site.bind(id) if id>=0 else _choose.bind(key)
	if item.text=="Arbeitskraft fehlt": fn=_locate.bind(-1,id)
	_button("issue","",404,615,446,68,fn,false,true,true)
	_text(tr(item.text)+("   ×%d"%item.ids.size() if item.ids.size()>1 else ""),413,616,395,17,IVORY,true)
	var origin:=_name(id) if id>=0 else tr("Bewohner")
	var subject:=tr(_ledger.rows[key].name) if _ledger.rows.has(key) else tr("Personal einteilen")
	_text(origin+"    ·    "+subject,413,646,397,15,MUTED)
	_text("›",820,621,20,25,GOLD,true)

func _footer():
	_line(20,724,1220,1,LINE)
	_icon("food",23,733,45)
	_text(tr("Nächste Mahlzeit")+"   ·   %d s"%_ledger.remaining,79,731,380,16,IVORY,true)
	var desc:=tr("Volle Mahlzeiten")+"   "+str(_ledger.meals)+"    ·    "+tr("Hungrig")+"   "+str(_s.hungry)
	_text(desc,79,755,380,15,RED if _s.hungry or not _ledger.meals else MUTED)
	var links:=[["map","Karte","map"]]
	if _s.radio.get("unlocked",true): links.append(["radio","Funk","radio"])
	if _s.research.get("unlocked",true): links.append(["research","Forschung","research"])
	links.append(["deliveries","Lieferungen","trade"])
	for i in links.size():
		var key:String=links[i][0]
		if key=="deliveries" and not _s.has("deliveries"): continue
		var x:=488+190*i
		_button(key,"",x,735,182,43,_action.bind(key))
		_icon(links[i][2],x+10,740,33)
		var words:=tr(links[i][1])
		if key=="radio" and _s.radio.ready>0: words+="   ·   "+str(_s.radio.ready)
		_text(words,x+54,743,122,16,IVORY,true)
