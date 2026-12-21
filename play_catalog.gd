extends RefCounted
## The construction palette owns no game state. In particular, prices and
## colony exposure are read from the same snapshots as the placement ghost.
const GROUPS := {
	"Schnellbau":["cabin","lumber","garden","depot","gate","tower"],
	"Lager":["tent","cabin","depot","lab","clinic","tower"],
	"Versorgung":["garden","fishery","kitchen","lumber","depot","clinic"],
	"Industrie":["salvage","foundry","mill","wind","smith","arsenal"],
	"Schutz":["fence","gate","palisade","tower","smith","arsenal"]
}
const HOTKEYS := {"cabin":"1","lumber":"2","garden":"3","depot":"4","smith":"5","tower":"6","gate":"T"}
const BARRIERS := {
	"fence":{"name":"Holzzaun","desc":"Ziehen und loslassen. Nur bezahlbare Abschnitte werden gebaut.","wood":1},
	"palisade":{"name":"Palisade","desc":"Verstärkt einen vorhandenen Zaun oder baut eine neue Palisade.","wood":3},
	"gate":{"name":"Tor","desc":"Auf freiem Boden oder im Zaun bauen. Bewohner können passieren.","wood":6}
}
const WIDTH := 1120
const HEIGHT := 212
const CARD_W := 176
const CARD_H := 156
const SHORT_HEIGHT := 178
const CARD_TONES := {
	"garden":"a7cd6a","fishery":"76b6d2","kitchen":"f4b66b","clinic":"74c4a0",
	"tower":"8ad2cd","arsenal":"69b7e0","wind":"93c3e3","lab":"82d6cc",
	"foundry":"f2955b","gate":"d79555","fence":"c29369","palisade":"db8552"
}
const COMPACT := 52
const FIELD_HEIGHT:=226
const FIELD_CARD:=164
const FIELD_SHORT_DELTA:=18
const BASIC_WIDTH:=568
const BASICS:=["garden","cabin","tent"]
const BRASS_TEXT:=Color("2e1f10")
const IVORY:=Color("fff1d7")
var hud
var dock:Panel
var preview:Panel
var cards := {}
var active := "Schnellbau"
var groups := {}
var compact := false
var state := {}
var ui := {}
var heading:Label
var icon:TextureRect
var spec:Label
var price:Label
var text:Label
var exposure:Label
var risk_guide:Panel
var risk_after:ColorRect
var risk_before:ColorRect
var upgrade_price:Label
var upgrade_detail:Label
var status:Label
var help:Label
var tag:Label
var barriers:={}
var header:Control
var selection_bar:Control
var selected_illustration:TextureRect
var summary:Label
var practice:Label
var _last_preview:Array=[]
var _last_cards:Array=[]
var _active_kind:=""
var _current_hover:=""
var _hover_animation:Tween
var _keyboard_kind:=""
var _keyboard_slot:=0
var _focus_style:StyleBoxFlat
var _normal_style:StyleBoxFlat
var _short:=false
var _titles:={}
var _hot_tab:StyleBoxFlat
var _field:=false
var _starter:=false
var _availability:Array=[]
var _tab_order:Array=[]
var _starter_title:Control
var _edge:StyleBoxFlat

func setup(view):
	hud=view
	_field=hud._rules.get("generation",0)>=8
	_focus_style=hud._skin(Color("33444a"),3,hud.ACCENT)
	_focus_style.set_border_width_all(2)
	_normal_style=hud._skin(Color("1d2c33"),3,Color("827663"))
	_hot_tab=hud._skin(Color("f3bb6c"),3,Color("ffe5a7"))
	dock=hud._panel(WIDTH,HEIGHT)
	hud._dock=dock
	dock.add_theme_stylebox_override("panel",hud._skin(Color("111c24ed"),5,hud.EDGE,true))
	if _field:
		_edge=hud._skin(Color("122123fa"),8,Color("9e8058"),true)
		_edge.border_width_bottom=3
		_edge.shadow_size=10
		dock.add_theme_stylebox_override("panel",_edge)
		_focus_style=hud._skin(Color("314b48"),6,Color("ffe8a6"),true)
		_focus_style.set_border_width_all(3)
		_normal_style=hud._skin(Color("1d2e31"),6,Color("867252"))
		_normal_style.border_width_bottom=3
	dock.gui_input.connect(_scroll)
	header=hud._box(Control.new(),dock,0,0,WIDTH,44)
	var v4:bool=hud._catalog.has("lab")
	barriers=BARRIERS.duplicate(true)
	for key in barriers:
		if hud._rules.get("barriers",{}).has(key):
			barriers[key].merge(hud._rules.barriers[key],true)
	groups=GROUPS.duplicate(true) if v4 else {"Schnellbau":hud.BUILDINGS.duplicate()}
	_tab_order=groups.keys()
	var left:=11
	for group in groups:
		var w:int={"Schnellbau":129,"Lager":90,"Versorgung":128,"Industrie":108,"Schutz":92}[group]
		var tab:Button=hud._button(header,"tab_"+group,left,6,w,33,_tab.bind(group))
		_titles[group]=hud._label(tab,group,0,0,w,33,16,hud.PALE,true,true)
		if _field:
			tab.size.y=40
			_titles[group].size.y=38
			_titles[group].add_theme_font_size_override("font_size",15)
		tab.gui_input.connect(_scroll)
		left+=w+5
	var zones:=[["home","Zelt","tent",1009,99],["team","Team","people",891,112]]
	if v4: zones.append(["research","V   Forschung","research",723,161])
	if _field:
		zones=[["home","Zelt","tent",980,80],["team","Team","people",879,95],["research","V   Forschung","research",721,152]]
		_starter_title=hud._box(Control.new(),header,12,4,270,42)
		hud._icon(_starter_title,"build",0,2,38)
		hud._label(_starter_title,"Baupläne",49,0,195,40,20,IVORY,true)
		var close:Button=hud._button(header,"close_catalog",1067,6,42,40,hud._hide_catalog,"Baumenü schließen","Zurück zum Lager.")
		hud._art.skin_button(close)
		hud._label(close,"×",0,-2,42,40,23,IVORY,true,true)
	for rec in zones:
		var btn:Button=hud._button(header,rec[0],rec[3],6,rec[4],33,hud._team if rec[0]=="team" else hud.action.emit.bind(rec[0]))
		if _field:
			hud._art.skin_button(btn)
			btn.size.y=40
			hud._icon(btn,rec[2],5,4,29)
			hud._label(btn,rec[1],37,0,rec[4]-39,38,14,hud.ACCENT if rec[0]=="research" else IVORY,true)
		else:
			hud._icon(btn,rec[2],6,2,29)
			hud._label(btn,rec[1],40,0,rec[4]-44,33,15,hud.ACCENT if rec[0]=="research" else hud.PALE,true)
	hud._hints.home=["Zum Lagerzelt","Pos1 zentriert die Kamera auf das Hauptquartier."]
	hud._hints.team=["Bewohner","Eine Person auswählen und ihr eine Aufgabe geben."]
	if v4: hud._hints.research=["Forschung öffnen","Projekte vormerken, Fundstücke ansehen und Maschinen verwalten."]
	for group in groups:
		for kind in groups[group]:
			if not cards.has(kind): _card(kind)
	selection_bar=hud._box(Control.new(),dock,0,0,WIDTH,COMPACT)
	selected_illustration=hud._icon(selection_bar,"garden",14,3,46)
	summary=hud._label(selection_bar,"",71,0,413,COMPACT,16,hud.ACCENT,true)
	practice=hud._label(selection_bar,"",490,0,452,COMPACT,16,hud.PALE,true)
	var back:Button=hud._button(selection_bar,"cancel_plan",955,7,152,38,hud.action.emit.bind("cancel"))
	if _field: hud._art.skin_button(back)
	hud._label(back,"Esc   Abbrechen",0,0,145,38,14,hud.PALE,true,true)
	selection_bar.hide()
	_build_preview()
	_select_tab(active)

# The garden is the first prerequisite for advanced plans. Use the same
# unlock values as the simulation and only regroup when they actually change.
func _update_groups():
	if not _field: return
	var available:=[state.get("locks",{}),state.get("palisade",false),TranslationServer.get_locale()]
	if _availability==available: return
	_availability=available.duplicate(true)
	var chosen:=_keyboard_kind
	reset_keyboard()
	_starter=_lock("lumber")!="" and _lock("fence")!=""
	groups=GROUPS.duplicate(true)
	_tab_order.clear()
	if _starter:
		groups["Schnellbau"]=BASICS.duplicate()
		_tab_order.append("Schnellbau")
	else:
		for group in groups:
			for kind in groups[group]:
				if _lock(kind)=="":
					_tab_order.append(group)
					break
		# Keep the six actionable plans up front as the camp grows.
		var quick:Array=[]
		for kind in GROUPS["Schnellbau"]+["fence","fishery","tent","kitchen","lab"]:
			if _lock(kind)=="": quick.append(kind)
			if quick.size()==6: break
		if quick.size()==6: groups["Schnellbau"]=quick
	_starter_title.visible=_starter
	_select_tab(active if active in _tab_order else "Schnellbau")
	if chosen!="" and chosen in groups[active]:
		_keyboard_slot=groups[active].find(chosen)
		_keyboard_kind=chosen
		cards[chosen].button.add_theme_stylebox_override("normal",_focus_style)
	if hud._hover in cards and hud._hover not in groups[active]:
		hud._hover=""
	_reflow()

func _reflow():
	if not _field: return
	var span:=BASIC_WIDTH if _starter and not compact else WIDTH
	header.size.x=span
	hud._buttons.close_catalog.position.x=span-53
	hud._buttons.home.position.x=span-140
	hud._buttons.team.position.x=span-241
	if hud._buttons.has("lab_status"):
		hud._art.skin_button(hud._buttons.lab_status)
	if dock.size.x!=span:
		dock.size.x=span
		hud._layout()

func _item(kind:String)->Dictionary:
	return barriers[kind] if barriers.has(kind) else hud._catalog[kind]

func _card(kind:String):
	var item:=_item(kind)
	var btn:Button=hud._button(dock,kind,0,45,CARD_W,CARD_H,_request.bind(kind))
	btn.add_theme_stylebox_override("normal",_normal_style)
	btn.add_theme_stylebox_override("hover",hud._skin(Color("776246"),3,hud.ACCENT))
	btn.add_theme_stylebox_override("pressed",hud._skin(Color("984e28"),3,hud.ACCENT))
	btn.gui_input.connect(_scroll)
	var glow:TextureRect=hud._box(TextureRect.new(),btn,2,2,CARD_W-4,106)
	glow.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	glow.texture=hud._art.valley()
	glow.self_modulate=Color(CARD_TONES.get(kind,"f5b269")).lerp(Color.WHITE,.66)
	var foot:Panel=hud._box(Panel.new(),btn,2,103,CARD_W-4,51)
	var footer:StyleBoxFlat=hud._skin(Color("18242ae6"),3)
	footer.corner_radius_top_left=0
	footer.corner_radius_top_right=0
	foot.add_theme_stylebox_override("panel",footer)
	var art:TextureRect=hud._icon(btn,kind,(CARD_W-108)*.5,0,108)
	art.pivot_offset=art.size*.5
	var letter:String=HOTKEYS.get(kind,"")
	if letter!="":
		var keycap:Panel=hud._box(Panel.new(),btn,7,8,24,24)
		keycap.add_theme_stylebox_override("panel",hud._skin(Color("101922f5"),3,Color("f9d38f95")))
		hud._label(keycap,letter,0,0,24,23,15,hud.ACCENT,true,true)
	var locked:TextureRect=hud._icon(btn,"locked",CARD_W-29,9,20)
	locked.hide()
	var marker:Label=hud._label(btn,"",CARD_W-42,6,40,25,14,hud.MINT,true,true)
	marker.add_theme_color_override("font_outline_color",hud.INK)
	marker.add_theme_constant_override("outline_size",5)
	var name_label:Label=hud._label(btn,item.name,3,104,CARD_W-6,25,17,hud.PALE,true,true)
	if hud._bold.get_string_size(item.name,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x>CARD_W-8: name_label.add_theme_font_size_override("font_size",15)
	var cost:Label=hud._label(btn,"",3,129,CARD_W-6,22,15,hud.ACCENT,true,true)
	var wood:TextureRect=hud._icon(btn,"wood",24,128,24)
	cards[kind]={"button":btn,"art":art,"lock":locked,"badge":marker,"cost":cost,"name":name_label,"glow":glow,"foot":foot,"wood":wood}
	if _field: _engrave(cards[kind],item,kind)
	btn.hide()

func _goods_for(item:Dictionary)->Dictionary:
	var materials:={"wood":item.wood}
	if item.get("food",0): materials.food=item.food
	materials.merge(item.get("materials",{}))
	return materials

func _engrave(c:Dictionary,item:Dictionary,kind:String):
	var button:Button=c.button
	c.art_inset=-7 if kind=="garden" else 0
	button.position.y=51
	button.add_theme_stylebox_override("hover",_focus_style)
	var down:StyleBoxFlat=hud._skin(Color("172423"),6,Color("d9a25a"))
	down.border_width_top=4
	button.add_theme_stylebox_override("pressed",down)
	button.button_down.connect(_press.bind(c.art,c.art_inset,true))
	button.button_up.connect(_press.bind(c.art,c.art_inset,false))
	c.foot.size.y=71
	c.foot.add_theme_stylebox_override("panel",hud._skin(Color("142224ee"),4))
	c.edge=hud._box(ColorRect.new(),button,11,0,CARD_W-22,1)
	c.edge.color=Color("f1c27e80")
	c.chips=hud._box(Control.new(),button,4,0,CARD_W-8,28)
	c.charges=[]
	for key in _goods_for(item):
		var image:TextureRect=hud._icon(c.chips,key,0,0,25)
		var number:Label=hud._label(c.chips,"",0,0,40,26,15,IVORY,true)
		c.charges.append({"kind":key,"image":image,"number":number})
	c.detail=hud._label(button,"",4,0,CARD_W-8,21,13,hud.MUTED,true,true)
	c.cost.add_theme_font_size_override("font_size",14)
	_place_card(c)

func _press(art:TextureRect,inset:int,pressed:bool):
	art.position.y=inset+(3 if pressed else 0)
	art.modulate.a=.8 if pressed else 1.

func _place_card(c:Dictionary):
	var h:=FIELD_CARD-(FIELD_SHORT_DELTA if _short else 0)
	var horizon:=h-73
	c.button.size.y=h
	c.glow.size.y=horizon
	c.art.size=Vector2.ONE*(horizon+2-2*c.art_inset)
	c.art.position.y=c.art_inset
	c.art.position.x=(CARD_W-c.art.size.x)*.5
	c.art.pivot_offset=c.art.size*.5
	c.foot.position.y=horizon
	c.edge.position.y=horizon
	c.name.position.y=horizon+1
	c.cost.position.y=horizon+25
	c.chips.position.y=horizon+24
	c.detail.position.y=horizon+49

func _quantity(key:String,amount:int)->String:
	var title:String=state.get("names",{}).get(key,"Holz" if key=="wood" else "Nahrung")
	if amount==1 and key=="battery": title="Batterie"
	return "%d %s"%[amount,title]

# Draw a row of individual illustrated costs. An extra line reports the
# outstanding units only, so raw stock is never mistaken for a price.
func _cost_row(c:Dictionary,item:Dictionary,kind:String,stock:Dictionary,lock:String):
	var locked:=not lock.is_empty()
	c.chips.visible=not locked
	c.cost.visible=locked
	c.wood.hide()
	c.detail.add_theme_color_override("font_color",hud.MUTED)
	if locked:
		c.cost.text="Gesperrt"
		c.cost.add_theme_color_override("font_color",hud.ACCENT)
		if int(item.get("day",1))>int(state.get("day",1)):
			c.detail.text="Ab Tag %d"%item.day
		elif kind=="palisade": c.detail.text="Holzrahmen"
		elif kind in ["gate","fence"]: c.detail.text="Erst Gemüsegarten"
		elif item.has("after"): c.detail.text="Erst "+hud._catalog[item.after].name
		else: c.detail.text=lock
		_fit(c.detail,13)
		return
	var goods:=_goods_for(item)
	var shortage:Array[String]=[]
	var row_width:=0.
	var count:int=goods.size()
	var gap:=7 if count<3 else 10
	var unit:=25 if count<3 else 23
	for rec in c.charges:
		var key:String=rec.kind
		var label:Label=rec.number
		var needed:=int(goods[key])
		var missing:=needed-int(state.get(key,stock.get(key,0)))
		if missing>0: shortage.append(_quantity(key,missing))
		label.text=_quantity(key,needed) if count==1 else str(needed)
		label.add_theme_color_override("font_color",hud.CORAL if missing>0 else IVORY)
		label.size.x=ceilf(hud._bold.get_string_size(hud.tr(label.text),HORIZONTAL_ALIGNMENT_LEFT,-1,15).x)+2
		rec.image.size=Vector2.ONE*unit
		row_width+=unit+2+label.size.x+gap
	var left:=roundf((c.chips.size.x-row_width+gap)*.5)
	for rec in c.charges:
		rec.image.position.x=left
		rec.number.position.x=left+unit+2
		left+=unit+2+rec.number.size.x+gap
	if not shortage.is_empty():
		c.detail.text="Fehlt noch   ·   "+", ".join(shortage)
		if _measure(c.detail,13)>c.detail.size.x: c.detail.text="− "+", ".join(shortage)
		c.detail.add_theme_color_override("font_color",hud.CORAL)
	elif kind in ["fence","palisade"]: c.detail.text="Preis je Feld"
	elif kind=="gate": c.detail.text="Einzelnes Tor"
	else: c.detail.text="%d × %d m  ·  ~%d s"%[item.w,item.d,ceili(item.ticks/20.)]
	_fit(c.detail,13)

func _measure(label:Label,pt:int)->float:
	return hud._bold.get_string_size(hud.tr(label.text),HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x

func _fit(label:Label,pt:int):
	while pt>11 and _measure(label,pt)>label.size.x-2: pt-=1
	label.add_theme_font_size_override("font_size",pt)

func _select_tab(key:String):
	if _field and key not in _tab_order: return
	active=key
	var present:Array=groups[active]
	var x:=11
	for group in groups:
		var tab:Button=hud._buttons["tab_"+group]
		var chosen:bool=group==key
		if _field:
			tab.visible=not _starter and group in _tab_order
			tab.position.x=x
			if tab.visible: x+=int(tab.size.x)+5
			hud._art.skin_button(tab,chosen)
			_titles[group].add_theme_color_override("font_color",BRASS_TEXT if chosen else IVORY)
			continue
		tab.add_theme_stylebox_override("normal",_hot_tab if chosen else hud._idle_skin)
		tab.add_theme_stylebox_override("hover",_hot_tab if chosen else hud._hot_skin)
		_titles[group].add_theme_color_override("font_color",Color("202320") if chosen else hud.PALE)
	for kind in cards:
		var btn:Button=cards[kind].button
		var idx:=present.find(kind)
		btn.visible=idx>=0 and not compact
		if idx>=0: btn.position.x=12+184*idx
	_last_cards=[]
	_paint()

func _scroll(event:InputEvent):
	if compact or not event is InputEventMouseButton or not event.pressed: return
	if event.button_index not in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: return
	# Cycling over a card should never zoom the map behind it.
	var step:=1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
	var slot:int=groups[active].find(hud._hover)
	reset_keyboard()
	_select_tab(_tab_order[posmod(_tab_order.find(active)+step,_tab_order.size())])
	if slot>=0: hud._enter(groups[active][slot])
	hud.get_viewport().set_input_as_handled()

func _tab(key:String):
	if hud._trade and hud._trade.visible: hud.toggle_trade()
	reset_keyboard()
	_select_tab(key)

func _request(kind:String):
	if not state.is_empty() and state.get("outcome","playing")!="playing": return
	var lock:=_lock(kind)
	if lock!="":
		hud.toast(lock,true)
		return
	hud.build_selected.emit(kind)

func _lock(kind:String)->String:
	if kind=="palisade" and not state.get("palisade",state.get("research",{}).get("palisade",false)):
		return "Erforsche Holzrahmen (B1)."
	return state.get("locks",{}).get(kind,"")

func _paint():
	if compact: return
	var n:int=state.get("buildings",[]).size()
	# Compare the displayed values directly. Copy nested stock and lock data only on change.
	var stock:Dictionary=state.get("stocks",{})
	var signature:=[active,state.get("wood"),state.get("food"),stock.get("battery"),stock.get("steel"),
		state.get("day"),n,state.get("locks",{}),state.get("research",{}).get("palisade"),state.get("palisade"),TranslationServer.get_locale()]
	if signature==_last_cards: return
	_last_cards=signature.duplicate(true)
	var counts:={}
	for site in state.get("buildings",[]): counts[site.kind]=counts.get(site.kind,0)+1
	for kind in groups[active]:
		var data:=_item(kind)
		var c:Dictionary=cards[kind]
		var lock:=_lock(kind)
		var cost:Label=c.cost
		c.lock.visible=lock!=""
		c.art.modulate=Color("a3aeaf") if lock!="" else Color.WHITE
		c.glow.modulate.a=.18 if lock!="" else .81
		c.wood.visible=false
		cost.position.x=3
		c.badge.text="×%d"%counts[kind] if counts.has(kind) and lock=="" else ""
		if _field:
			_cost_row(c,data,kind,stock,lock)
			_fit(c.name,17)
			continue
		if lock!="":
			cost.text="Gesperrt"
			if int(data.get("day",1))>int(state.get("day",1)): cost.text="Ab Tag %d"%data.day
			elif kind=="palisade": cost.text="Holzrahmen (B1)"
			elif kind in ["gate","fence"]: cost.text="Erst Gemüsegarten"
			elif data.has("after") and hud._catalog.has(data.after): cost.text="Erst "+hud._catalog[data.after].name
			cost.add_theme_color_override("font_color",hud.MUTED)
		else:
			cost.text="%d Holz"%data.wood
			if data.get("food",0): cost.text+=" · %d Nahrung"%data.food
			if data.has("materials"): cost.text+="   +   Material"
			if kind in ["palisade","fence"]: cost.text+=" je Feld"
			var enough:bool=state.get("wood",0)>=data.wood and state.get("food",0)>=data.get("food",0)
			for key in data.get("materials",{}):
				if state.get("stocks",{}).get(key,0)<data.materials[key]: enough=false
			if not data.get("food",0) and not data.has("materials"):
				c.wood.visible=true
				cost.position.x=15
				c.wood.position.x=roundf((CARD_W-hud._bold.get_string_size(cost.text,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x-26.)*.5)
			cost.add_theme_color_override("font_color",hud.ACCENT if enough else hud.CORAL)

func _build_preview():
	preview=hud._panel(312,290)
	preview.add_theme_stylebox_override("panel",hud._skin(Color("0b191df7"),13,Color("bead7b9b"),true))
	if _field: preview.add_theme_stylebox_override("panel",_edge)
	preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
	preview.hide()
	tag=hud._label(preview,"BAUVORSCHAU",16,10,184,20,12,hud.ACCENT,true)
	tag.add_theme_font_override("font",hud._tracking)
	var glow:TextureRect=hud._box(TextureRect.new(),preview,205,1,105,87)
	glow.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	glow.texture=hud._art.halo()
	glow.self_modulate=Color("f7ce816b")
	icon=hud._icon(preview,"cabin",216,4,84)
	heading=hud._label(preview,"",16,31,205,29,20,hud.PALE,true)
	spec=hud._label(preview,"",16,60,205,22,13,hud.MUTED)
	hud._line(preview,16,89,280,1)
	price=hud._label(preview,"",16,94,280,24,16,hud.ACCENT,true)
	text=hud._wrapped(preview,16,121,280,45)
	risk_guide=hud._box(Panel.new(),preview,16,194,280,6)
	risk_guide.add_theme_stylebox_override("panel",hud._skin(Color("35454a"),2))
	risk_after=hud._box(ColorRect.new(),risk_guide,0,0,0,6)
	risk_after.color=hud.CORAL
	risk_before=hud._box(ColorRect.new(),risk_guide,0,0,0,6)
	risk_before.color=hud.ACCENT
	exposure=hud._label(preview,"",16,166,280,24,15,hud.PALE,true)
	upgrade_price=hud._label(preview,"",16,205,280,22,15,hud.ACCENT,true)
	upgrade_detail=hud._label(preview,"",16,227,280,21,14,hud.PALE)
	status=hud._wrapped(preview,16,211,280,45)
	help=hud._label(preview,"",16,258,280,23,14,hud.MUTED)

func _layout_preview():
	var scale_factor:=minf(1.,(dock.position.y-114.)/preview.size.y)
	preview.scale=Vector2.ONE*scale_factor
	var right:float=hud._root.size.x-hud.MARGIN
	if hud._inspector.visible: right=hud._inspector.position.x-10.
	var top:float=hud._speed.position.y+hud._speed.size.y*hud._speed.scale.y+12.
	preview.position=Vector2(roundf(right-preview.size.x*scale_factor),roundf(top if compact else dock.position.y-preview.size.y*scale_factor-12.))
	preview.mouse_filter=Control.MOUSE_FILTER_STOP if compact else Control.MOUSE_FILTER_IGNORE

func adapt(height:float):
	var want_short:=height<810.
	if want_short!=_short:
		_short=want_short
		var shift:=HEIGHT-SHORT_HEIGHT if _short else 0
		for c in cards.values():
			if _field:
				_place_card(c)
				continue
			c.button.size.y=CARD_H-shift
			c.glow.size.y=106-shift
			c.art.size=Vector2.ONE*(108-shift)
			c.art.pivot_offset=c.art.size*.5
			c.art.position.x=(CARD_W-c.art.size.x)*.5
			c.foot.position.y=103-shift
			c.name.position.y=104-shift
			c.cost.position.y=129-shift
			c.wood.position.y=128-shift
	dock.size.y=COMPACT if compact else SHORT_HEIGHT if _short else HEIGHT
	if _field and not compact: dock.size.y=FIELD_HEIGHT-(FIELD_SHORT_DELTA if _short else 0)

func layout():
	if preview.visible: _layout_preview()

func reset_keyboard()->bool:
	if _keyboard_kind=="": return false
	cards[_keyboard_kind].button.add_theme_stylebox_override("normal",_normal_style)
	_keyboard_kind=""
	return true

func keyboard(key:int):
	if compact or groups.is_empty(): return
	if key in [KEY_ENTER,KEY_KP_ENTER]:
		if _keyboard_kind!="": _request(_keyboard_kind)
		return
	var selecting:=reset_keyboard()
	hud._hover=""
	if key in [KEY_UP,KEY_DOWN]:
		var delta:=-1 if key==KEY_UP else 1
		var idx:=posmod(_tab_order.find(active)+delta,_tab_order.size())
		_tab(_tab_order[idx])
		_keyboard_slot=0
	elif selecting:
		_keyboard_slot=posmod(_keyboard_slot+(-1 if key==KEY_LEFT else 1),groups[active].size())
	else: _keyboard_slot=groups[active].size()-1 if key==KEY_LEFT else 0
	_keyboard_kind=groups[active][_keyboard_slot]
	cards[_keyboard_kind].button.add_theme_stylebox_override("normal",_focus_style)
	_last_preview=[]
	hud._refresh_hint()

func refresh():
	var hovered:String=_keyboard_kind if _keyboard_kind!="" else hud._hover if hud._hover in cards else ""
	if hovered!=_current_hover:
		if _hover_animation: _hover_animation.kill()
		if _current_hover!="": cards[_current_hover].art.scale=Vector2.ONE
		_current_hover=hovered
		if hovered!="":
			_hover_animation=dock.create_tween()
			_hover_animation.tween_property(cards[hovered].art,"scale",Vector2.ONE*1.05,.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if state.is_empty(): return
	var kind:String=_active_kind if compact else hovered
	if kind not in cards or (_field and not compact and (not dock.visible or kind not in groups[active])) or hud._key_map.visible or (hud._trade and hud._trade.visible) or state.get("outcome","playing")!="playing":
		preview.hide()
		_last_preview=[]
		return
	var current:Dictionary=state.get("risk",{})
	var after:Dictionary=ui.get("preview",{}) if compact else {}
	var reason:String=ui.get("reason","") if compact else _lock(kind)
	var stock:Dictionary=state.get("stocks",{})
	var line:String=ui.get("line_text","")
	var builders:=0
	for citizen in state.people:
		if citizen.station<0 and citizen.job in ["build","auto"]: builders+=1
	var can_upgrade:=false
	if not current.is_empty() and kind not in BARRIERS:
		for site in state.buildings:
			if site.kind==kind and site.ready and site.level==1 and not site.upgrading:
				can_upgrade=true
				break
	var signature:=[kind,compact,current.get("percent"),after.get("percent"),after.get("group"),reason,line,
		state.wood,state.food,stock,ui.get("speed"),ui.get("snapped",false),
		state.get("research",{}).get("auto_gate"),builders,can_upgrade,_keyboard_kind,TranslationServer.get_locale()]
	if signature==_last_preview: return
	_last_preview=signature.duplicate(true)
	var item:=_item(kind)
	var barrier:=kind in BARRIERS
	var shortage:=[]
	var materials:=_goods_for(item)
	var total:=[]
	for key in materials:
		total.append(_quantity(key,materials[key]))
		var missing:int=materials[key]-state.get(key,stock.get(key,0))
		if missing>0: shortage.append(_quantity(key,missing))
	# Keep both choices visible at the cursor, even when supplies are short.
	var extra:=44 if can_upgrade else 0
	upgrade_price.visible=can_upgrade
	upgrade_detail.visible=can_upgrade
	if can_upgrade:
		upgrade_price.text="Ausbauen   ·   %d Holz"%item.upgrade
		upgrade_price.add_theme_color_override("font_color",hud.ACCENT if state.wood>=item.upgrade else hud.CORAL)
		upgrade_detail.text=upgrade_summary(item,current.percent)
	preview.size.y=290+extra
	status.position.y=211+extra
	help.position.y=258+extra
	preview.show()
	_layout_preview()
	tag.text="BAUVORSCHAU" if compact else "BAUPLAN"
	heading.text=item.name
	icon.texture=hud._art.get_icon(kind)
	if barrier: spec.text="Einzelnes Tor" if kind=="gate" else "Linie ziehen"
	else:
		var workers:="1 Baukraft" if builders==1 else "%d Baukräfte"%builders
		spec.text="%d × %d m  ·  ~%d s  ·  %s"%[item.w,item.d,ceili(item.ticks/20.),workers]
	price.text=" · ".join(total)
	price.add_theme_font_size_override("font_size",14 if total.size()>2 else 16)
	if kind in ["fence","palisade"]: price.text+=" je Feld"
	if kind=="palisade": price.text+="   ·   Ausbau %d Holz"%(item.wood-barriers.fence.wood)
	text.text="Weise jemanden zu. Funde aus den Dörfern eröffnen neue Projekte." if kind=="lab" else item.desc
	if _field and kind=="lab": text.text="Eine freie Person forscht hier. Funde eröffnen neue Projekte."
	if kind=="gate" and state.get("research",{}).get("auto_gate",false): text.text="Gegengewicht erforscht. Das Tor öffnet automatisch für Lieferungen."
	exposure.text="Wege bleiben frei" if barrier else "1 Feld Abstand zum Nachbarn"
	risk_guide.visible=not current.is_empty()
	if not current.is_empty():
		var a:=percentage(current.percent)
		risk_before.size.x=risk_guide.size.x*clampf(current.percent*.01,0.,1.)
		risk_after.size.x=risk_guide.size.x*clampf(after.get("percent",current.percent)*.01,0.,1.) if not barrier else risk_before.size.x
		if barrier: exposure.text="Risiko bleibt bei %s"%a
		elif not after.is_empty(): exposure.text="Risiko  %s → %s · %d Gegner"%[a,percentage(after.percent),after.group]
		else: exposure.text="Hordenrisiko vor dem Bau   %s"%a
	status.text="Halten und ziehen, dann loslassen." if barrier and kind!="gate" else "Einen Bauplatz auswählen." if barrier else "1 Feld Abstand für einen freien Weg."
	status.add_theme_color_override("font_color",hud.MINT)
	if reason!="":
		status.text=reason
		status.add_theme_color_override("font_color",hud.CORAL)
	elif line!="" and barrier:
		status.text=line
	elif shortage.size():
		status.text="Fehlt noch   ·   "+", ".join(shortage)
		status.add_theme_color_override("font_color",hud.CORAL)
	help.text="Mausrad für andere Baugruppen" if not compact else "Pause   ·   Weiter mit Leertaste" if ui.get("speed")==0 else "Strg+Z / Y   ·   Zurück / Wiederholen" if barrier else "C kopiert ein gewähltes Gebäude"
	if _starter and not compact: help.text="Karte wählen, dann Bauplatz anklicken"
	if _keyboard_kind!="": help.text="Pfeile zum Wechseln · Enter wählt"
	if compact:
		summary.text=item.name+"   ·   "+price.text
		practice.text="Linksklick zum Bauen   ·   Umschalt für mehrere"
		if not barrier and ui.get("snapped",false):
			practice.text="Eingerastet   ·   Alt für freie Wahl"
		practice.add_theme_color_override("font_color",hud.MINT if ui.get("snapped",false) else hud.PALE)
		if kind in ["palisade","fence"]: practice.text="Ziehen   ·   Umschalt wechselt die Knickrichtung"
		elif kind=="gate": practice.text="Klick auf freien Boden oder Zaun"

func sync(snapshot:Dictionary,view:Dictionary):
	state=snapshot
	ui=view
	_update_groups()
	_active_kind=ui.get("kind","")
	var want_compact:=_active_kind in cards
	if compact!=want_compact:
		reset_keyboard()
		compact=want_compact
		header.visible=not compact
		selection_bar.visible=compact
		if compact: selected_illustration.texture=hud._art.get_icon(_active_kind)
		dock.size.y=COMPACT if compact else HEIGHT
		_select_tab(active)
		_reflow()
		hud._layout()
	elif compact:
		selected_illustration.texture=hud._art.get_icon(_active_kind)
	_paint()
	refresh()

static func upgrade_summary(item:Dictionary,risk:float)->String:
	return "~%d s · +0 m² · Risiko bleibt bei %s"%[ceili(item.duration/20.),percentage(risk)]

static func percentage(amount:float)->String:
	var formatted:="%.1f %%"%amount
	return formatted.replace(".",",") if TranslationServer.get_locale().begins_with("de") else formatted
