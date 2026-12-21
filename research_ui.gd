extends CanvasLayer
## Research is a snapshot-only tool. Commands go through the normal fixed tick
## queue, including trading and machine settings; inspecting costs is read-only.
signal order(command:Dictionary)
signal closed
signal locate(cache:int)
signal locate_person(person:int)
signal build_lab
signal build_requested(kind:String)
signal pause_requested

const Art=preload("res://play_ui_art.gd")
const SIZE:=Vector2(1220,730)
const AXES:=["V","L","B","H","W","E","A"]
const SIGNS:=["garden","depot","palisade","clinic","tower","wind","mill"]
const EMBLEMS:={"V3":"fishery","V4":"kitchen","V5":"food","L2":"wood","L3":"depot","B2":"gate","B3":"cabin","B4":"mill","H1":"cabin","H4":"clinic","W2":"tower","E1":"lab","A2":"depot","A3":"lumber","A5":"foundry"}
const NAMES:=["Versorgung","Logistik","Bauwesen","Medizin","Wachdienst","Energie","Maschinenbau"]
const TINT:=Color("f7c16e")
const TEXT:=Color("edf1e9")
const MUTE:=Color("b1c2bc")
const GOOD:=Color("8ad7b4")
const DIM:=Color("819d99")
const WARN:=Color("f6ae8f")
const EDGE:=Color("365050")
const BASE:=Color("102426")
const CARD:=Color("1a3132")
const HOVER:=Color("314d4d")
const AMBER:=Color("54432d")
const STRONG:=Color("102021")
var _art:=Art.new()
var _screen:Control
var _panel:Panel
var _main:Control
var _bold:FontVariation
var _r:Dictionary={}
var _world:Dictionary={}
var _stocks:Dictionary={}
var _wood:=0
var _selection:="H1"
var _pinned:=""
var _page:=0
var _tab:="tree"
var _sig:=-1
var _meter:ColorRect
var _meter_label:Label
var _remaining:Label
var _prompt:Label
var _edition:=6
var _speed:=1
var _last_branch:={}
var _workshop

func set_clock(speed:int):
	if speed==_speed: return
	_speed=speed
	if visible and _edition>=8: _sig=-1

func _input(event:InputEvent):
	# Consume both edges before Godot maps Space to ui_accept on a focused
	# button. Enter remains available for navigating the workshop by keyboard.
	if not _workshop or not visible or not event is InputEventKey: return
	if event.keycode!=KEY_SPACE: return
	get_viewport().set_input_as_handled()
	if event.pressed and not event.echo: handle_key(KEY_SPACE)

func handle_key(key:int)->bool:
	if not visible or _edition<8: return false
	if key==KEY_SPACE:
		pause_requested.emit()
		return true
	if _workshop and _workshop.handle_key(key): return true
	if key in [KEY_LEFT,KEY_RIGHT] and _tab=="tree":
		_branch(posmod(AXES.find(_selection.left(1))+(1 if key==KEY_RIGHT else -1),AXES.size()))
		return true
	if key in [KEY_UP,KEY_DOWN] and _tab=="tree":
		_pick(_selection.left(1)+str(1+posmod(int(_selection.right(1))+(0 if key==KEY_DOWN else -2),5)))
		return true
	return false

func setup(generation:=6):
	_edition=generation
	if _edition>=8:
		_selection="B2"
		_workshop=preload("res://research_workbench.gd").new(self)
	layer=30
	hide()
	_bold=FontVariation.new()
	_bold.base_font=ThemeDB.fallback_font
	_bold.variation_embolden=.75
	_screen=ColorRect.new()
	_screen.color=Color("050f13b9")
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter=Control.MOUSE_FILTER_STOP
	_screen.mouse_force_pass_scroll_events=false
	_panel=_card(_screen,0,0,SIZE.x,SIZE.y,BASE,EDGE)
	_screen.resized.connect(_layout)
	_layout()

func open(snapshot:Dictionary):
	if not snapshot.has("research"): return
	if snapshot.research.rows.has(_pinned):
		_selection=_pinned
		_tab="tree"
	_sig=-1
	show()
	_layout()
	sync(snapshot)

func close():
	if not visible: return
	if _workshop: _workshop.clear()
	hide()
	closed.emit()

func _layout():
	if _panel==null: return
	var scale_now:=minf(1.0,minf((_screen.size.x-32.0)/SIZE.x,(_screen.size.y-32.0)/SIZE.y))
	if _workshop: scale_now=minf(1.34,minf((_screen.size.x-20.)/SIZE.x,(_screen.size.y-20.)/SIZE.y))
	_panel.scale=Vector2.ONE*maxf(.1,scale_now)
	_panel.position=((_screen.size-SIZE*_panel.scale)*.5).round()

func sync(snapshot:Dictionary):
	if not visible or not snapshot.has("research"): return
	_r=snapshot.research
	_world=snapshot
	_stocks=snapshot.stocks
	_wood=snapshot.wood
	var detail:Dictionary=_r.rows[_selection]
	var change:=[_r.tasks,_r.finished,_r.staff,_r.assigned,_r.labs,_r.hold,_r.cellar,_r.buffer,detail.needs,detail.found,_tab,_selection,_page,snapshot.locks.lab]
	if _tab=="machines": change.append([_r.sites,_r.energy,_stocks.parts,_stocks.steel])
	if _tab=="depots": change.append(_r.depots)
	if _tab=="labs":
		for person in snapshot.people: change.append([person.station,person.job])
		for site in snapshot.buildings:
			if site.kind=="lab": change.append([site.level,site.present,site.ready])
	if _tab=="watch": change.append([_r.bearing,_r.history])
	if detail.cache>=0: change.append([_wood>=_r.trade_wood,_stocks.scrap>=_r.trade_scrap,_carrier(detail.cache)])
	if _workshop:
		change.append([_speed,snapshot.threats>0 or snapshot.risk.warning>0])
		if _workshop._trade!="": change.append([_wood,_stocks.scrap])
		if _tab=="tree":
			for n in range(1,6):
				var row:Dictionary=_r.rows[_selection.left(1)+str(n)]
				change.append([row.needs,row.ready,row.found])
				if row.cache>=0 and not row.found: change.append(_workshop.journey(row.cache))
	if _sig!=change.hash():
		_sig=change.hash()
		_repaint()
	_update_time()

func _repaint():
	if _workshop and _sig==-1:
		# Commit the selection and fingerprint together. The next simulation
		# tick must not replace a button between mouse down and mouse up.
		sync(_world)
		return
	if is_instance_valid(_main):
		_panel.remove_child(_main)
		_main.queue_free()
	_remaining=null
	_main=_put(Control.new(),_panel,0,0,SIZE.x,SIZE.y)
	if _workshop:
		_workshop.draw()
		return
	_label("Forschung",27,16,254,45,31,TEXT,true)
	_label("%02d / 35    ENTDECKT"%_r.finished,30,58,224,20,13,GOOD,true)
	_button("Forschungsbaum",246,24,186,46,_switch.bind("tree"),_tab=="tree")
	_button("Labor",440,24,117,46,_switch.bind("labs"),_tab=="labs")
	_button("Maschinen",565,24,138,46,_switch.bind("machines"),_tab=="machines")
	_button("Wachbuch",711,24,133,46,_switch.bind("watch"),_tab=="watch")
	_button("Lager",852,24,117,46,_switch.bind("depots"),_tab=="depots")
	_button("Schließen    V",1019,24,173,46,close)
	_rule(28,92,1164)
	match _tab:
		"tree": _tree()
		"machines": _machines()
		"watch": _watch()
		"depots": _depots()
		"labs": _labs()
	_footer()
	_update_time()

func _switch(tab:String):
	_tab=tab
	_page=0
	_sig=-1
	_repaint()

func _pick(id:String):
	_selection=id
	_last_branch[id.left(1)]=id
	_tab="tree"
	_sig=-1
	_repaint()

func _pin():
	_pinned="" if _pinned==_selection else _selection
	_sig=-1
	_repaint()

## The tracked goal is a local UI preference. The danger alert and emergency
## repairs take priority, and following a link never starts a paid project.
func show_pin(hud,snapshot:Dictionary):
	if _pinned.is_empty() or not snapshot.get("research",{}).get("rows",{}).has(_pinned): return
	if snapshot.outcome!="playing" or snapshot.threats>0 or snapshot.risk.warning>0: return
	if snapshot.integrity*2<snapshot.max_integrity: return
	var row:Dictionary=snapshot.research.rows[_pinned]
	var note:String=tr(row.text)
	for need in row.needs:
		if not need.met:
			note=_workshop._clean(need.text) if _workshop else tr(need.text)
			break
	hud._target_kind="research"
	hud._goal_site=-1
	hud._goal_heading.text="V   ·   "+(tr("Forschungsziel") if _workshop else _pinned)+("   ✓" if row.done else "")
	hud._goal.text=tr(row.name)
	hud._hints.goal=[tr(row.name),note]

func _build(kind:String):
	close()
	build_requested.emit(kind)

func _follow_up(id:String):
	# Completed benefits are already active. Take the player to the exact
	# page or to a movable build preview, never place or purchase anything.
	var tab:String={"W":"watch","L":"depots","E":"machines","A":"machines"}.get(id.left(1),"")
	if tab!="":
		var title:String={"watch":"Wachbuch","depots":"Lager","machines":"Maschinen"}[tab]
		_button(title,795,492,374,50,_switch.bind(tab),false,true)
		return
	var plans:={"V1":"garden","V2":"garden","V3":"kitchen","V4":"kitchen","V5":"kitchen",
		"B1":"palisade","B2":"gate","B3":"cabin","B4":"mill","B5":"fence",
		"H1":"cabin","H2":"cabin","H3":"clinic","H4":"clinic","H5":"clinic"}
	_button("Im Bauplan öffnen",795,492,374,50,_build.bind(plans[id]),false,true)

func _branch(i:int):
	if _workshop and _last_branch.has(AXES[i]):
		_pick(_last_branch[AXES[i]])
		return
	var id:String=AXES[i]+"1"
	for n in range(1,6):
		var key:String=AXES[i]+str(n)
		var row:Dictionary=_r.rows[key]
		if not row.done and row.ready:
			id=key
			break
		if not row.done and _r.rows[id].done: id=key
	_pick(id)

func _issue(what:String,id:String):
	order.emit({"type":"research","action":what,"id":id})
	if _workshop:
		_workshop.note_order()
		return
	if visible and is_instance_valid(_prompt):
		_prompt.text="Auftrag erteilt. Bei Pause wird er nach dem Fortsetzen ausgeführt."
		_prompt.add_theme_color_override("font_color",TINT)

func _navigate(id:int):
	close()
	locate.emit(id)

func _locate_person(id:int):
	close()
	locate_person.emit(id)

func _carrier(cache:int)->String:
	for person in _world.people:
		if int(person.get("guard",{}).get("artifacts",0))&(1<<cache): return person.name
	return ""

func _plan():
	close()
	build_lab.emit()

func _put(node:Control,parent:Control,x:float,y:float,w:float,h:float)->Control:
	parent.add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return node

func _skin(bg:Color,line:Color,radius:=9)->StyleBoxFlat:
	var skin:=StyleBoxFlat.new()
	skin.bg_color=bg
	skin.set_corner_radius_all(radius)
	skin.set_content_margin_all(0)
	if line.a>0:
		skin.set_border_width_all(1)
		skin.border_color=line
	return skin

func _card(parent:Control,x:float,y:float,w:float,h:float,bg:Color,edge:=Color.TRANSPARENT)->Panel:
	var panel:=_put(Panel.new(),parent,x,y,w,h) as Panel
	panel.add_theme_stylebox_override("panel",_skin(bg,edge))
	return panel

func _rect(x:float,y:float,w:float,h:float,ink:Color)->ColorRect:
	var rect:=_put(ColorRect.new(),_main,x,y,w,h) as ColorRect
	rect.color=ink
	return rect

func _rule(x:float,y:float,w:float):
	_rect(x,y,w,1,EDGE)

func _label(words:String,x:float,y:float,w:float,h:float,pt:=16,ink:=TEXT,bold:=false,wrap:=false)->Label:
	var label:=_put(Label.new(),_main,x,y,w,h) as Label
	label.add_theme_font_size_override("font_size",pt)
	if bold: label.add_theme_font_override("font",_bold)
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if wrap: label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.clip_text=true
	label.text=words
	return label

func _icon(art:String,x:float,y:float,sz:float):
	var pic:=_put(TextureRect.new(),_main,x,y,sz,sz) as TextureRect
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture=_art.get_icon(art)
	if _workshop:
		pic.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_art.blend_icon(pic)

func _button(words:String,x:float,y:float,w:float,h:float,callback:Callable,active:=false,primary:=false,enabled:=true)->Button:
	var btn:=_put(Button.new(),_main,x,y,w,h) as Button
	btn.mouse_filter=Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	btn.add_theme_stylebox_override("normal",_skin(TINT if primary else (AMBER if active else CARD),TINT if active else EDGE))
	btn.add_theme_stylebox_override("hover",_skin(Color("ffd893") if primary else HOVER,TINT))
	btn.add_theme_stylebox_override("pressed",_skin(TINT,TINT))
	btn.add_theme_stylebox_override("focus",_skin(Color.TRANSPARENT,GOOD))
	btn.add_theme_stylebox_override("disabled",_skin(CARD,EDGE))
	for state in ["font_color","font_hover_color","font_focus_color"]:
		btn.add_theme_color_override(state,STRONG if primary else (TINT if active else TEXT))
	btn.add_theme_color_override("font_pressed_color",STRONG)
	btn.add_theme_color_override("font_disabled_color",DIM)
	btn.add_theme_font_size_override("font_size",16)
	btn.add_theme_font_override("font",_bold)
	btn.clip_text=true
	btn.text=words
	btn.disabled=not enabled
	if _workshop and _tab!="tree": _art.skin_button(btn,primary or active)
	btn.pressed.connect(callback)
	return btn

func _tree():
	var group:=_selection.left(1)
	var selected:=AXES.find(group)
	_label("FACHGEBIET",30,108,222,21,13,DIM,true)
	_label(tr("ENTWICKLUNG    /    ")+tr(NAMES[selected]).to_upper(),298,108,320,21,13,DIM,true)
	_button("Ablösen" if _selection==_pinned else "Anheften",627,102,122,31,_pin,_selection==_pinned)
	for i in AXES.size():
		var y:=139+i*61
		var number:=0
		for n in range(1,6):
			if _r.rows[AXES[i]+str(n)].done: number+=1
		_button("",28,y,235,54,_branch.bind(i),selected==i).tooltip_text=NAMES[i]
		_icon(SIGNS[i],36,y+6,43)
		_label(NAMES[i],88,y+2,138,50,16,TINT if i==selected else TEXT,true)
		_label("%d/5"%number,221,y+2,39,50,14,GOOD if number==5 else MUTE)
	# A split and a join show that either of the two branches unlocks tier four.
	var first:=GOOD if _r.rows[group+"1"].done else EDGE
	var left:=GOOD if _r.rows[group+"2"].done else EDGE
	var right:=GOOD if _r.rows[group+"3"].done else EDGE
	_rect(518,204,3,17,first)
	_rect(518,359,3,23,GOOD if left==GOOD or right==GOOD else EDGE)
	_rect(413,221,214,3,first)
	_rect(413,221,3,24,first)
	_rect(625,221,3,24,first)
	_rect(413,335,3,25,left)
	_rect(625,335,3,25,right)
	_rect(413,359,107,3,left)
	_rect(520,359,108,3,right)
	_card(_main,482,278,75,27,BASE)
	_label("ODER",499,279,55,25,13,TINT,true)
	_node_box(group+"1",373,139,292,66)
	_node_box(group+"2",290,245,190,92)
	_node_box(group+"3",559,245,190,92)
	_node_box(group+"4",373,382,292,66)
	_node_box(group+"5",373,482,292,66)
	_rect(518,448,3,34,GOOD if _r.rows[group+"4"].done else EDGE)
	_card(_main,771,111,421,458,CARD,EDGE)
	_detail()

func _node_box(id:String,x:int,y:int,w:int,h:int):
	var row:Dictionary=_r.rows[id]
	var selected:=_selection==id
	var pos:int=_r.tasks.find(id)
	var state:="Erforscht" if row.done else ("Verfügbar" if row.ready else "Gesperrt")
	if pos>=0: state="Labor" if pos==0 else "Vorgemerkt"
	var ink:=GOOD if row.done else (TINT if row.ready else MUTE)
	var btn:=_button("",x,y,w,h,_pick.bind(id),selected)
	if id in _r.rows[_selection].deps:
		btn.add_theme_stylebox_override("normal",_skin(Color("393428"),TINT))
		ink=TINT
	if _pinned==id:
		_rect(x+3,y+8,4,h-16,TINT)
	btn.tooltip_text=tr(row.name)+"  ·  "+tr(state)
	_label(id+"    "+tr(state).to_upper(),x+14,y+7,w-22,21,13,ink,true)
	_label(row.name,x+14,y+26,w-24,h-31,16,TEXT if row.ready else MUTE,true,true)

func _detail():
	var id:=_selection
	var row:Dictionary=_r.rows[id]
	var status:=tr("ABGESCHLOSSEN") if row.done else (tr("SOFORT") if not row.seconds else tr("%d S LABORZEIT")%row.seconds)
	_card(_main,1094,124,80,81,BASE,EDGE)
	_icon(EMBLEMS.get(id,SIGNS[AXES.find(id.left(1))]),1100,130,68)
	_label(id+"    /    "+status,795,129,290,24,14,GOOD if row.done else TINT,true)
	_label(row.name,795,157,295,39,25,TEXT,true)
	_label(row.text,795,199,368,80,16,MUTE,false,true)
	_rule(795,287,374)
	_label("VORAUSSETZUNGEN",795,296,366,23,13,DIM,true)
	if row.needs.is_empty(): _label("Nur Laborarbeit",796,324,372,31,16,GOOD)
	for i in row.needs.size():
		var need:Dictionary=row.needs[i]
		var y:int=324+32*i
		_label("OK" if need.met else "–",795,y,35,28,14,GOOD if need.met else WARN,true)
		_label(need.text,830,y,344,30,14,GOOD if need.met else TEXT)
	if row.cache>=0:
		_label(tr("Archiv  ·  " if row.found else "Fundort  ·  ")+tr(row.location),796,394,374,27,15,GOOD if row.found else MUTE)
		var carrier:=_carrier(row.cache)
		if not row.found and not carrier.is_empty():
			_label(tr("Unterwegs · ")+carrier,796,430,374,38,16,TINT,true)
		elif not row.found:
			_button("Ort zeigen",795,430,130,38,_navigate.bind(int(row.cache)))
			var affordable:bool=_wood>=_r.trade_wood and _stocks.scrap>=_r.trade_scrap
			_button("Tausch  %d Holz · %d Schrott"%[_r.trade_wood,_r.trade_scrap],933,430,236,38,_issue.bind("barter",id),false,false,affordable).tooltip_text="Diesen Fund bei der Karawane eintauschen"
	elif row.seconds and not row.done:
		_remaining=_label("",795,426,376,30,15,TINT)
	var place:int=_r.tasks.find(id)
	if row.done:
		_follow_up(id)
	elif place>=0:
		if place>0:
			_button("Vorreihen",795,492,174,50,_issue.bind("first",id),false,true)
		else:
			_button("Fortsetzen" if _r.hold else "Pausieren",795,492,174,50,_issue.bind("pause",id))
		_button("Herausnehmen",980,492,189,50,_issue.bind("remove",id)).tooltip_text="Der Fortschritt bleibt erhalten"
	elif not row.deps.is_empty():
		var width:float=382./row.deps.size()
		for i in row.deps.size():
			var before:String=row.deps[i]
			var name:=tr(_r.rows[before].name)
			var title:=before if row.deps.size()>1 else "→  "+before+"   "+name
			_button(title,795+i*width,492,width-8.,50,_pick.bind(before)).tooltip_text=name
	elif row.ready and row.seconds>0:
		var full:bool=_r.tasks.size()>=3
		var title:="Warteschlange voll" if full else ("Vormerken" if _r.tasks.size()>0 or _r.labs==0 else "Ins Labor geben")
		_button(title,795,492,374,50,_issue.bind("queue",id),false,true,not full)
	elif row.cache<0 or row.found:
		_label("Der Fortschritt wird automatisch erfasst.",795,496,376,42,15,DIM)

func _page_to(page:int):
	_page=page
	_sig=-1
	_repaint()

func _assign(site:int,person:int):
	order.emit({"type":"station","person":person,"site":site})
	if _workshop:
		_workshop.note_order()
		return
	_prompt.text="Dienstplan geändert. Laufende Lieferungen werden zuerst abgeschlossen."

func _labs():
	var labs:Array=[]
	var team:Array=[]
	var free:=0
	for site in _world.buildings:
		if site.kind=="lab" and site.ready: labs.append(site)
	for person in _world.people:
		if person.job=="guard": continue
		if person.station<0: free+=1
		team.append(person)
	_card(_main,28,116,357,442,CARD,EDGE)
	_icon("lab",51,138,86)
	_label("Forschungsteam",145,150,226,40,22,TEXT,true)
	_label("%d anwesend"%_r.staff,146,191,205,29,16,GOOD)
	if labs.is_empty():
		if _workshop:
			_label("Ab Tag 2 kannst du ein Labor bauen, sobald dein Garten fertig ist. Ein Ausbau schafft einen zweiten Arbeitsplatz.",51,244,312,166,17,TEXT,false,true)
			_workshop._laboratory(50,468,309)
		else:
			_label("Erst einen Garten fertigstellen, dann ein Labor bauen. Dort kannst du eine Person einteilen. Ein Ausbau bringt einen zweiten Platz.",51,244,312,166,17,TEXT,false,true)
			_button("Labor bauen",50,468,309,53,_plan,false,true)
	else:
		_page=clampi(_page,0,labs.size()-1)
		var selected:Dictionary=labs[_page]
		_label("Labor  %d    ·    Stufe %d"%[selected.id,selected.level],50,243,302,43,22,TINT,true)
		_label("X %d     Z %d   ·   %d von %d Plätzen belegt"%[selected.pos.x,selected.pos.y,selected.workers.size(),selected.level],51,291,318,33,15,MUTE)
		_label("Bis zu drei Forschende arbeiten gemeinsam. Jede weitere Person im Labor steigert das Tempo um 50 %.",51,334,309,103,16,TEXT,false,true)
		if labs.size()>1:
			_button("Zurück",50,473,114,42,_page_to.bind(_page-1),false,false,_page>0)
			_label("%d / %d"%[_page+1,labs.size()],180,474,80,40,16,MUTE)
			_button("Weiter",243,473,116,42,_page_to.bind(_page+1),false,false,_page+1<labs.size())
		else: _button("Weiteres Labor bauen",50,472,307,47,_plan)
	_label("Arbeitsplätze",414,123,459,44,24,TEXT,true)
	_label("Eine Person bleibt für freie Aufgaben verfügbar.",415,168,751,30,16,MUTE)
	for n in team.size():
		var p:Dictionary=team[n]
		var x:int=414+(n%2)*391
		var y:int=210+(n/2)*85
		var id:int=labs[_page].id if labs.size()>0 else -1
		var assigned:bool=id>=0 and p.station==id
		var available:bool=id>=0 and (assigned or (labs[_page].workers.size()<labs[_page].level and (free>1 or p.station>=0)))
		var text:="Freie Aufgabe"
		if p.station>=0:
			var source:Dictionary=_world.buildings[p.station]
			text=_world.catalog[source.kind].name+" "+str(source.id)
		_card(_main,x,y,382,76,CARD,GOOD if assigned else EDGE)
		_icon(str(p.id),x+8,y+7,61)
		_label(p.name,x+78,y+7,159,30,19,TEXT,true)
		_label(text,x+78,y+38,172,26,14,GOOD if assigned else MUTE)
		var title:="Abmelden" if assigned else ("Wechseln" if p.station>=0 else "Einteilen")
		_button(title,x+248,y+14,124,48,_assign.bind(id,p.id),assigned,false,available)

func _depots():
	var count:int=_r.depots.size()
	var pages:=maxi(1,(count+4)/5)
	_page=clampi(_page,0,pages-1)
	_label("Warensortierung",31,111,316,49,26,TEXT,true)
	_label("Wähle die Waren für jedes Lager. Begonnene Transporte behalten ihr Ziel.",31,157,776,35,16,MUTE)
	for i in range(_page*5,mini(count,_page*5+5)):
		var row:Dictionary=_r.depots[i]
		var y:int=201+63*(i%5)
		var label:String=["Alle Waren","Nur Holz","Nur Nahrung"][row.filter]
		_card(_main,28,y,697,56,CARD,EDGE)
		_icon("depot",41,y+6,44)
		_label("Lager  %d"%row.id,95,y+5,118,45,17,TEXT,true)
		_label("X %d     Z %d"%[row.pos.x,row.pos.y],221,y+4,124,23,14,MUTE)
		_label("+ %d Plätze je Ware"%row.capacity,221,y+26,202,25,15,GOOD)
		_button(label+"    ›",461,y+7,251,42,_issue.bind("filter",str(row.id)),row.filter!=0)
	if count==0:
		_card(_main,28,202,697,229,CARD,EDGE)
		_icon("depot",63,247,118)
		_label("Zuerst ein Lager bauen",204,245,472,49,24,TEXT,true)
		_label("Mit der Fertigstellung des ersten Lagers wird die Warensortierung automatisch freigeschaltet.",204,295,461,87,17,MUTE,false,true)
		if _workshop: _button("Im Bauplan öffnen",206,398,311,49,_build.bind("depot"),false,true)
	if pages>1:
		_button("Zurück",389,523,106,38,_page_to.bind(_page-1),false,false,_page>0)
		_label("%d / %d"%[_page+1,pages],516,522,70,38,16,MUTE)
		_button("Weiter",616,523,106,38,_page_to.bind(_page+1),false,false,_page+1<pages)
	_card(_main,758,119,434,433,CARD,EDGE)
	_label("Lieferbezirke",784,140,363,44,24,TEXT,true)
	_label("Ist das nächste Lager für eine Ware gesperrt, weichen die Träger auf ein anderes Depot oder ein Zelt aus.",784,190,374,95,16,MUTE,false,true)
	_rule(783,302,382)
	var status:="Aktiv" if _r.rows.L3.done else "Noch nicht erforscht"
	_label(status,784,312,374,41,17,GOOD if _r.rows.L3.done else TINT,true)
	_label(_r.rows.L3.text,784,357,374,96,16,MUTE,false,true)
	_button("Zur Logistik",784,476,377,49,_pick.bind("L3"))

func _machines():
	var count:int=_r.sites.size()
	var pages:=maxi(1,(count+4)/5)
	_page=clampi(_page,0,pages-1)
	_label("Werksteuerung",30,108,243,40,25,TEXT,true)
	_label("%d Plätze    ·    %d Strom    ·    %d im Puffer"%[_r.slots,_r.energy,_r.buffer],293,112,477,32,17,GOOD)
	_label("%d Bauteile    ·    %d Stahl"%[_stocks.parts,_stocks.steel],782,112,373,32,17,TINT)
	var tip:="Nach dem Umbau übernimmt der Antrieb, sobald keine Arbeitskraft mehr vor Ort ist."
	if not _r.rows.A1.done:
		tip="Erforsche den Riemenantrieb und baue ein Windrad, um die erste Maschine zu betreiben."
	elif _r.rows.A4.done:
		tip="Die beiden Werte steuern Start und Stopp. Ein Klick wechselt das Vorratsprofil."
	_label(tip,31,149,868,35,16,MUTE)
	_button("Zur Technik",1007,144,181,41,_pick.bind("A1" if not _r.rows.A1.done else ("A4" if not _r.rows.A4.done else "A5")))
	if count==0:
		_card(_main,31,202,1157,231,CARD,EDGE)
		_icon("mill",79,253,120)
		_label("Deine erste Maschine",234,249,656,44,26,TEXT,true)
		_label("Sobald ein Holzfällerlager oder eine Produktionsstätte fertig ist, kannst du hier den Antrieb nachrüsten.",235,294,720,82,18,MUTE,false,true)
		if _workshop: _button("Im Bauplan öffnen",235,397,311,49,_build.bind("mill"),false,true)
	for i in range(_page*5,mini(count,_page*5+5)):
		var data:Dictionary=_r.sites[i]
		var y:int=196+(i%5)*63
		var number:=str(data.id)
		_card(_main,28,y,1164,57,CARD,EDGE)
		_icon(data.kind,39,y+6,44)
		_label(data.label+"   "+number,95,y+4,209,24,16,TEXT,true)
		_label("%d %s"%[data.stock,data.product],95,y+27,213,24,14,MUTE)
		_label(data.status,310,y+4,223,24,15,GOOD if data.status=="In Betrieb" else MUTE,true)
		if _r.rows.E1.done: _label("%d Strom je Charge"%data.cost,310,y+27,213,24,14,TINT)
		if data.installed:
			var profile:="Profil  %d / %d"%[data.profile[0],data.profile[1]] if _r.rows.A4.done else "A4 · Profil"
			if _workshop and not _r.rows.A4.done:
				_button(tr(_r.rows.A4.name)+"   ›",536,y+8,211,41,_pick.bind("A4"))
			else: _button(profile,536,y+8,211,41,_issue.bind("profile",number),false,false,_r.rows.A4.done)
			if _workshop and not _r.rows.E4.done:
				_button(tr(_r.rows.E4.name)+"   ›",759,y+8,202,41,_pick.bind("E4"))
			else: _button("Vorrang" if _r.rows.E4.done else "E4 · Vorrang",759,y+8,202,41,_issue.bind("priority",number),data.priority,false,_r.rows.E4.done)
			_button("Ausschalten" if data.enabled else "Einschalten",974,y+8,207,41,_issue.bind("toggle",number),data.enabled)
		elif not _r.rows.A1.done or (data.kind=="lumber" and not _r.rows.A3.done):
			var dep:="A1" if not _r.rows.A1.done else "A3"
			_button("Zu "+_r.rows[dep].name,817,y+8,361,41,_pick.bind(dep))
		else:
			var can:bool=_stocks.parts>=_r.parts and _stocks.steel>=_r.steel
			_button("Umbau   ·   %d Bauteile + %d Stahl"%[_r.parts,_r.steel],817,y+8,361,41,_issue.bind("install",number),false,true,can)
	_label("Ein Labor mit Personal erweitert nach dem Verbundbetrieb die Zahl der Maschinenplätze.",30,519,821,48,15,MUTE,false,true)
	if pages>1:
		_button("Zurück",872,523,106,38,_page_to.bind(_page-1),false,false,_page>0)
		_label("%d / %d"%[_page+1,pages],1001,522,70,38,16,MUTE)
		_button("Weiter",1077,523,106,38,_page_to.bind(_page+1),false,false,_page+1<pages)

func _watch():
	_card(_main,29,116,694,435,CARD,EDGE)
	_icon("tower",53,129,69)
	_label("Wachbuch",140,131,488,39,26,TEXT,true)
	_label("LAGE DER KOLONIE",141,170,448,21,13,DIM,true)
	var msg:String=_r.bearing if _r.bearing!="" else "Keine Bewegung am Rand des Lagers"
	if not _r.rows.W1.done: msg="Spurenkunde wird nach fünf besiegten Infizierten frei."
	_label(msg,56,211,640,47,19,TINT,true,true)
	_rule(55,269,634)
	_label("SICHTUNGEN",55,286,600,26,13,DIM,true)
	if _r.history.is_empty():
		_label("Noch keine Sichtungen verzeichnet." if _r.rows.W3.done else "Die Lagekarte speichert bis zu drei Sichtungen.",55,319,633,39,17,MUTE)
	for i in _r.history.size():
		_label(_r.history[i],55,320+i*49,634,43,16,TEXT)
	_button("Zur Lagekarte",55,478,222,47,_pick.bind("W3"))
	_label("Dienstplan",760,126,409,52,25,TEXT,true)
	_label("Eine freie Wache übernimmt einen offenen Platz am nächsten Hochsitz.",761,186,414,71,17,MUTE,false,true)
	var transfer:bool=_r.rows.W2.done
	_button("Posten besetzen" if transfer else "Wachwechsel erforschen",761,270,417,50,_issue.bind("relieve","W2") if transfer else _pick.bind("W2"),false,transfer)
	_label("Rufe die nächstgelegene freie Wache zum Lagerzelt zurück. Ein Suchauftrag hat Vorrang.",761,348,416,93,17,MUTE,false,true)
	var recall:bool=_r.rows.W5.done
	_button("Wache zurückrufen" if recall else "Einsatzleitung erforschen",761,475,417,50,_issue.bind("recall","W5") if recall else _pick.bind("W5"),false,recall)

func _footer():
	_rule(28,585,1164)
	var state:="Labor bauen" if _r.labs==0 else ("%d im Labor  ·  %d zugeteilt"%[_r.staff,_r.assigned])
	var hint:="Wähle ein Projekt. Zwei weitere können warten."
	if _r.labs==0:
		hint="Baue ein Labor und weise eine Person zu."
		if _world.locks.lab!="": hint="Stelle zuerst den Garten fertig. Er schaltet das Labor frei."
	elif _r.staff==0: hint="Die Forschung ruht, bis jemand im Labor ist."
	elif _r.hold: hint="Die Forschung ist angehalten. Dein Fortschritt bleibt erhalten."
	elif _r.tasks.size()>0: hint="Wähle ein Projekt, um seine Reihenfolge zu ändern."
	if _r.labs==0:
		_button(state,28,604,226,46,_plan,false,true)
	else:
		_button(state if _r.assigned>0 else "Personal einteilen",28,604,244,46,_switch.bind("labs"),_tab=="labs",_r.assigned==0)
	for i in 3:
		var x:=286+i*239
		if i<_r.tasks.size():
			var id:String=_r.tasks[i]
			_button("",x,602,226,48,_pick.bind(id),i==0)
			_label(str(i+1),x+12,604,21,43,14,TINT,true)
			_label(_r.rows[id].name,x+34,604,187,43,15,TEXT,true)
		else:
			_label("Platz "+str(i+1)+" frei",x+8,606,201,36,15,DIM)
	_button("Weiter" if _r.hold else "Pause",1007,602,181,48,_issue.bind("pause",_selection),_r.hold,false,_r.tasks.size()>0 or _r.hold)
	_rect(29,663,1159,5,EDGE)
	_meter=_rect(29,663,0,5,TINT)
	if _pinned!="":
		var pinned:Dictionary=_r.rows[_pinned]
		var title:="✓ " if pinned.done else "→ "
		_button(title+_pinned+"   "+tr(pinned.name),573,676,264,37,_pick.bind(_pinned),true)
	_prompt=_label(hint,30,677,816 if _pinned=="" else 533,36,15,MUTE)
	_meter_label=_label("",855,677,331,36,15,TINT,true)
	_meter_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

func _update_time():
	if _workshop:
		_workshop.update()
		return
	_meter.size.x=1159.0*_r.progress
	_meter_label.text="Eintopf im Keller   %d"%_r.cellar if _r.rows.V4.done else "1 Projekt  +  2 vorgemerkt"
	if _r.tasks.size()>0:
		_meter_label.text="%s   ·   %d %%"%[_r.current,int(100.0*_r.progress)]
	if is_instance_valid(_remaining):
		var work:int=_r.work[_selection]
		var total:int=_r.rows[_selection].seconds
		_remaining.text="%d von %d Sekunden erarbeitet"%[work/2000,total] if work>0 else "Fortschritt bleibt beim Wechsel erhalten."
