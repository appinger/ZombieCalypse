extends RefCounted
## V8 workshop. Only the snapshot is inspected here. Purchases, staff and
## queue changes are sent through the research screen's normal command bus.
const Plate=preload("res://research_plate.gd")
const Medals=preload("res://research_medals.gd")
const GOLD:=Color("ffcf80")
const IVORY:=Color("fff1dc")
const SILVER:=Color("c4d6ce")
const MINT:=Color("92dec0")
const INK:=Color("382519")
const SEPIA:=Color("76512d")
const TEAL:=Color("164e46")
const RUST:=Color("823b1b")
const PLAN:={"V1":"garden","L1":"depot","B1":"fence","B4":"mill","H4":"clinic","E3":"wind","E5":"mill","A1":"mill"}
var ui
var art:=Medals.new()
var plate
var _clock:Label
var _duration:Label
var _work:Label
var _trade:=""
var _ordered:=""
var _issued:={}

func _init(screen):
	ui=screen

func _text(value:String,x:float,y:float,w:float,h:float,pt:=16,ink:=IVORY,bold:=false,mid:=false,wrap:=false)->Label:
	var label:Label=ui._label(value,x,y,w,h,pt,ink,bold,wrap)
	if mid: label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if not wrap:
		var font:Font=label.get_theme_font("font")
		var title:String=ui.tr(value)
		while pt>13 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>w:
			pt-=1
		label.add_theme_font_size_override("font_size",pt)
	return label

func _art(id:String,x:float,y:float,sz:float,illustration:=false)->TextureRect:
	var rect:=ui._put(TextureRect.new(),ui._main,x,y,sz,sz) as TextureRect
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.texture=ui._art.get_icon(id) if illustration else art.motif(id)
	if illustration: ui._art.blend_icon(rect)
	return rect

func _flat(value:String,x:float,y:float,w:float,h:float,action:Callable,active:=false,paper:=false)->Button:
	var btn:Button=ui._button(value,x,y,w,h,action)
	var base:=Color("71432a") if active else Color.TRANSPARENT
	var hover:=Color("814a2525") if paper else Color("84c3bb20")
	var stroke:=Color("894919") if paper else GOLD
	btn.add_theme_stylebox_override("normal",ui._skin(base,GOLD if active else Color.TRANSPARENT,5))
	btn.add_theme_stylebox_override("hover",ui._skin(hover,stroke,5))
	btn.add_theme_stylebox_override("pressed",ui._skin(Color("d0833959"),stroke,5))
	btn.add_theme_stylebox_override("focus",ui._skin(Color.TRANSPARENT,stroke,5))
	for state in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
		btn.add_theme_color_override(state,TEAL if paper else (GOLD if active else IVORY))
	btn.add_theme_font_size_override("font_size",15)
	return btn

func _key(value:String,x:float,y:float,w:float,h:float,action:Callable,primary:=false,enabled:=true)->Button:
	var b:Button=ui._button(value,x,y,w,h,action,false,primary,enabled)
	ui._art.skin_button(b,primary)
	b.add_theme_font_size_override("font_size",15 if w>185 else 14)
	return b

func _reload():
	ui._sig=-1
	ui._repaint()

func clear():
	_trade=""
	_ordered=""
	_issued.clear()

func handle_key(key:int)->bool:
	if _trade!="":
		if key==KEY_ESCAPE: _cancel_trade()
		return true
	return false

func _pause():
	ui.pause_requested.emit()

func journey(cache:int)->Dictionary:
	if cache<0: return {}
	for person in ui._world.people:
		var guard:Dictionary=person.get("guard",{})
		var carrying:bool=(int(guard.get("artifacts",0))&(1<<cache))!=0
		if carrying or guard.get("cache",-1)==cache:
			return {"id":person.id,"name":person.name,"carrying":carrying,"down":guard.get("hp",1)<=0}
	return {}

func draw():
	_clock=null
	_duration=null
	_work=null
	plate=null
	# Tabs remain reachable without crowding the drawing field.
	ui._rect(1,1,1218,77,Color("1a2a2b"))
	_text("FELDLABOR",23,10,166,19,13,GOLD,true)
	_text("Werkstatt",22,27,178,38,27,IVORY,true)
	var labels:=["Forschungsbaum","Labor","Maschinen","Wachbuch","Lager"]
	var keys:=["tree","labs","machines","watch","depots"]
	var x:=197
	var widths:=[162,77,110,110,77]
	for i in labels.size():
		var tab:String=keys[i]
		var w:int=widths[i]
		var chosen:bool=tab==ui._tab
		_flat(labels[i],x,18,w,44,ui._switch.bind(tab))
		if chosen: ui._rect(x+4,65,w-8,3,GOLD)
		x+=w+3
	_clock=_text("",752,10,159,28,14,IVORY,true,true)
	var danger:bool=ui._world.threats>0 or ui._world.risk.warning>0
	if danger:
		var alarm:=_flat("Gefahr im Tal",753,38,154,33,ui._switch.bind("watch"))
		alarm.add_theme_color_override("font_color",Color("ffaf86"))
	else:
		_text("%d / 35    ENTDECKT"%ui._r.finished,755,36,151,27,13,MINT,true,true)
	_key("Spiel fortsetzen" if ui._speed==0 else "Spiel pausieren",915,17,163,46,_pause)
	_key("Schließen    V",1088,17,115,46,ui.close)
	if ui._tab=="tree": _tree()
	else:
		ui._rule(16,80,1188)
		match ui._tab:
			"labs": ui._labs()
			"machines": ui._machines()
			"watch": ui._watch()
			"depots": ui._depots()
	_footer()
	if _trade!="":
		if _trade!=ui._selection or ui._tab!="tree" or ui._r.rows[_trade].found or not journey(ui._r.rows[_trade].cache).is_empty():
			_trade=""
		else: _offer()
	update()

func _tree():
	var group:String=ui._selection.left(1)
	var selected:int=ui.AXES.find(group)
	plate=ui._put(Plate.new(),ui._main,0,0,1220,730)
	plate.paint(ui._selection,ui._r,ui._pinned)
	_text("FACHGEBIET",20,98,165,22,13,SILVER,true)
	_text(ui.tr(ui.NAMES[selected]).to_upper(),224,94,189,25,13,SILVER,true)
	for i in ui.AXES.size():
		var y:int=132+i*64
		var done:=0
		for n in range(1,6):
			if ui._r.rows[ui.AXES[i]+str(n)].done: done+=1
		var b:=_flat("",8,y,190,57,ui._branch.bind(i),i==selected)
		b.tooltip_text=ui.NAMES[i]
		b.name="Branch"+ui.AXES[i]
		_art(ui.SIGNS[i],10,y+8,40,true)
		_text(ui.NAMES[i],52,y+2,105,52,15,GOLD if i==selected else IVORY,true)
		_text("%d/5"%done,166,y+2,30,52,13,MINT if done==5 else SILVER,true,true)
	ui._card(ui._main,488,288,62,27,Color("1c3335"),Color("c79a5b"))
	_text("ODER",489,288,60,27,12,GOLD,true,true)
	for i in 5: _node(group+str(i+1),Plate.CENTRES[i])
	_detail()

func _short(row:Dictionary,id:String)->String:
	var pos:int=ui._r.tasks.find(id)
	if pos>=0:
		return "Vorgemerkt" if pos>0 else ("Labor pausiert" if ui._r.paused else "In Arbeit")
	if row.done: return "Erforscht"
	if row.ready: return "Verfügbar"
	if row.cache>=0 and not row.found:
		var route:=journey(row.cache)
		if not route.is_empty():
			if route.down: return "Verwundet"
			return "Auf dem Rückweg" if route.carrying else "Suche läuft"
		return row.artifact
	if not row.deps.is_empty():
		if row.deps.size()==1: return ui._r.rows[row.deps[0]].name
		return "Voraussetzungen"
	for need in row.needs:
		if not need.met:
			if "  oder  " in need.text: return "Voraussetzungen"
			return _clean(need.text)
	return "Gesperrt"

func _node(id:String,p:Vector2):
	var row:Dictionary=ui._r.rows[id]
	var selected:bool=ui._selection==id
	var state:=_short(row,id)
	var b:=_flat("",p.x-98,p.y-40,196,124,ui._pick.bind(id))
	b.name="Project"+id
	b.tooltip_text=ui.tr(row.name)+"  ·  "+ui.tr(state)
	var tile:=_art(id,p.x-24,p.y-24,48)
	if not row.ready and not row.done and not selected: tile.modulate=Color("c7d7d2")
	b.mouse_entered.connect(func():tile.modulate=Color(1.34,1.26,1.1))
	b.mouse_exited.connect(func():tile.modulate=Color("c7d7d2") if not row.ready and not row.done and not selected else Color.WHITE)
	var caption:Color=GOLD if selected else IVORY
	ui._card(ui._main,p.x-98,p.y+40,196,24,Color("0c2226ef"))
	_text(row.name,p.x-95,p.y+39,190,25,17,caption,true,true)
	_text(state,p.x-94,p.y+63,188,21,14,MINT if row.done else (GOLD if row.ready or selected else SILVER),true,true)

func _clean(raw:String)->String:
	var parts:=PackedStringArray()
	for part in raw.split("  oder  "):
		var id:=part.left(2)
		if ui._r.rows.has(id) and part.begins_with(id+"  "):
			parts.append(ui.tr(ui._r.rows[id].name))
		else: parts.append(ui.tr(part))
	return ("  "+ui.tr("oder")+"  ").join(parts)

func _detail():
	var id:String=ui._selection
	var row:Dictionary=ui._r.rows[id]
	var pos:int=ui._r.tasks.find(id)
	var current:bool=ui._pinned==id
	var status:="ABGESCHLOSSEN" if row.done else ("BEREIT" if row.ready else "OFFENE BEDINGUNG")
	if pos>=0: status="IN ARBEIT" if pos==0 and not ui._r.paused else "VORGEMERKT"
	var route:Dictionary=journey(row.cache) if not row.found else {}
	_text(status,862,107,277,25,13,TEAL if row.done or row.ready else RUST,true)
	_text(row.name,861,130,272,48,25,INK,true)
	_art("book" if row.cache>=0 else id,1132,117,65)
	_text(row.text,862,183,329,82,16,INK,false,false,true)
	_duration=_text("",862,268,328,26,14,SEPIA,true)
	ui._rect(862,300,326,1,Color("ab895a"))
	_text("VORAUSSETZUNGEN",862,308,328,25,13,SEPIA,true)
	if row.needs.is_empty(): _text("Nur Laborarbeit",863,339,320,26,16,TEAL,true)
	for i in row.needs.size():
		var need:Dictionary=row.needs[i]
		var y:int=335+i*32
		var links:=PackedStringArray()
		for raw in need.text.split("  oder  "):
			if ui._r.rows.has(raw.left(2)) and raw.begins_with(raw.left(2)+"  "): links.append(raw.left(2))
		var ink:=TEAL if need.met else RUST
		_text("✓" if need.met else "◇",861,y,22,31,17,ink,true,true)
		if not links.is_empty():
			var parts:PackedStringArray=need.text.split("  oder  ")
			var width:=304 if parts.size()==1 else 132
			for n in parts.size():
				var dep:String=parts[n].left(2)
				var caption:=_clean(parts[n])
				var x:=886+n*170
				if n>0: _text("oder",1018,y,38,31,13,SEPIA,true,true)
				if dep in links:
					var b:=_flat(caption,x,y,width,31,ui._pick.bind(dep),false,true)
					b.name="Need"+dep
					b.alignment=HORIZONTAL_ALIGNMENT_LEFT
					b.add_theme_font_size_override("font_size",14)
					b.tooltip_text=caption
					var line:=minf(width-4,b.get_theme_font("font").get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)
					ui._rect(x,y+25,line,1,Color("38705b"))
				else: _text(caption,x,y,width,31,14,ink,true)
		else: _text(_clean(need.text),886,y,306,31,15,ink,true)
	if row.cache>=0:
		_text(ui.tr("Archiv  ·  " if row.found else "Fundort  ·  ")+ui.tr(row.location),862,402,333,28,15,INK,true)
		if not route.is_empty():
			var status_line:String="%s ist unterwegs."%route.name
			if route.carrying: status_line="%s bringt das Buch zurück."%route.name
			if route.down: status_line="%s ist verwundet."%route.name
			_text(status_line,862,431,329,23,15,RUST if route.down else TEAL,true)
		elif not row.found: _text("Erst bei der Rückkehr im Archiv.",862,430,330,24,14,SEPIA)
	_actions(row,id,pos,route)
	var bookmark:=_flat("Ziel ablösen" if current else "Ziel anheften",862,549,328,37,ui._pin,false,true)
	bookmark.name="PinGoal"

func _actions(row:Dictionary,id:String,pos:int,route:Dictionary):
	if row.done:
		var tab:String={"W":"watch","L":"depots","E":"machines","A":"machines"}.get(id.left(1),"")
		if tab!="":
			_key({"watch":"Wachbuch","depots":"Lager","machines":"Maschinen"}[tab],862,471,328,47,ui._switch.bind(tab),true)
		else:
			var kind:String={"V1":"garden","V2":"garden","V3":"kitchen","V4":"kitchen","V5":"kitchen",
				"B1":"palisade","B2":"gate","B3":"cabin","B4":"mill","B5":"fence",
				"H1":"cabin","H2":"cabin","H3":"clinic","H4":"clinic","H5":"clinic"}[id]
			_key("Im Bauplan öffnen",862,471,328,47,ui._build.bind(kind),true)
	elif pos>=0:
		if pos>0: _key("Vorreihen",862,463,328,46,_submit.bind("first",id),true)
		elif ui._r.labs==0: _laboratory(862,463,328)
		elif ui._r.staff==0: _key("Personal einteilen",862,463,328,46,ui._switch.bind("labs"),true)
		else: _key("Labor fortsetzen" if ui._r.hold else "Labor anhalten",862,463,328,46,_submit.bind("pause",id))
		_flat("Herausnehmen",862,510,328,37,_submit.bind("remove",id),false,true).tooltip_text="Der Fortschritt bleibt erhalten"
	elif row.cache>=0 and not row.found:
		if not route.is_empty():
			_key("%s zeigen"%route.name,862,462,328,46,ui._locate_person.bind(route.id),true).name="ShowScout"
			_text("Das Labor wartet auf die Rückkehr.",862,510,328,37,14,TEAL,false,true)
		else:
			_key("Fundort zeigen",862,462,328,46,ui._navigate.bind(int(row.cache)),true).name="Locate"
			var trade:=_flat("Tausch  %d Holz · %d Schrott"%[ui._r.trade_wood,ui._r.trade_scrap],862,509,328,38,_start_trade.bind(id),false,true)
			trade.name="Trade"
	elif row.ready and row.seconds>0:
		var full:bool=ui._r.tasks.size()>=3
		var title:="Warteschlange voll" if full else ("Vormerken" if ui._r.tasks.size()>0 or ui._r.labs==0 else "Forschung starten")
		_key(title,862,471,328,47,_submit.bind("queue",id),true,not full).name="StartProject"
	elif not row.deps.is_empty():
		var before:String=row.deps[0]
		_key(ui.tr(_r_name(before))+"   ›",862,470,328,45,ui._pick.bind(before),true)
		if row.deps.size()>1:
			var second:String=row.deps[1]
			_flat(ui.tr(_r_name(second))+"   ›",862,515,328,32,ui._pick.bind(second),false,true)
	elif PLAN.has(id):
		var kind:String=PLAN[id]
		var lock:String=ui._world.locks.get(kind,"")
		if lock!="": _text(lock,862,434,328,33,14,RUST,true,true,true)
		_key("Zaun planen" if kind=="fence" else "Im Bauplan öffnen",862,471,328,47,ui._build.bind(kind),true,lock=="")
	elif not row.seconds: _text("Der Fortschritt wird automatisch erfasst.",862,460,328,57,15,SEPIA,true,true,true)
	else: _text("Erfülle die offenen Bedingungen.",862,460,328,57,15,SEPIA,true,true,true)

func _r_name(id:String)->String:
	return ui._r.rows[id].name

func _laboratory(x:int,y:int,width:int):
	var lock:String=ui._world.locks.get("lab","")
	var pending:bool=ui._world.buildings.any(func(site):return site.kind=="garden" and not site.ready)
	var garden:bool=lock!="" and not ui._r.rows.V1.done and not pending
	var eligible:=lock=="" or garden
	var text:="Garten planen" if garden else ("Labor bauen" if eligible else "Labor ab Tag 2")
	if pending and lock!="": text="Garten im Bau"
	if ui._world.buildings.any(func(site):return site.kind=="lab" and not site.ready):
		text="Labor im Bau"
		eligible=false
	var b:=_key(text,x,y,width,46,ui._plan,false,eligible)
	if not eligible: b.tooltip_text=lock

func _footer():
	var r:Dictionary=ui._r
	ui._rect(1,602,1218,127,Color("1a2a2b"))
	var hint:="Wähle ein Projekt. Zwei weitere können warten."
	var staff:="Labor frei"
	if r.labs==0:
		staff="Labor fehlt"
		hint="Garten fertigstellen und Tag 2 erreichen." if ui._world.locks.lab!="" else "Baue ein Labor und weise eine Person zu."
	elif r.staff==0:
		hint="Die Forschung ruht, bis jemand im Labor ist."
		staff="Auf dem Weg" if r.assigned else "Personal fehlt"
	elif r.hold:
		staff="Labor pausiert"
		hint="Die Forschung ist angehalten. Dein Fortschritt bleibt erhalten."
	elif r.tasks.size()>0:
		hint="Wähle ein Projekt, um seine Reihenfolge zu ändern."
		staff="Forschung aktiv"
	var face:="lab"
	if r.assigned>0:
		for person in ui._world.people:
			if person.station>=0 and ui._world.buildings[person.station].kind=="lab":
				face=str(person.id)
				break
	_art(face,17,617,50,true)
	_text(staff,76,613,170,26,16,GOLD,true)
	var crew:="%d im Labor  ·  %d zugeteilt"%[r.staff,r.assigned]
	if r.labs==0: crew="Garten und Tag 2" if ui._world.locks.lab!="" else "Bau freigeschaltet"
	_text(crew,76,639,180,27,14,SILVER)
	var rowx:=267
	if r.tasks.is_empty():
		_text("Kein Auftrag",rowx,612,518,28,17,IVORY,true)
		_text("3 freie Plätze",rowx,639,518,27,15,SILVER)
	else:
		for i in 3:
			var start:=rowx+i*187
			if i>=r.tasks.size():
				_text("Platz "+str(i+1)+" frei",start,615,177,49,15,SILVER,false,true)
				continue
			var id:String=r.tasks[i]
			var b:=_flat("",start,615,180,48,ui._pick.bind(id),i==0)
			b.tooltip_text=ui._r.rows[id].name
			_text(ui._r.rows[id].name,start+3,615,174,48,15,IVORY,true,true)
	if r.labs==0: _laboratory(840,617,166)
	else: _key("Personal einteilen" if r.assigned==0 else "Besetzung",840,617,166,46,ui._switch.bind("labs"))
	_key("Labor fortsetzen" if r.hold else "Labor anhalten",1017,617,184,46,_submit.bind("pause",ui._selection),false,not r.tasks.is_empty() or r.hold).name="LabToggle"
	ui._rect(21,676,1178,5,Color("314d4f"))
	ui._meter=ui._rect(21,676,0,5,MINT)
	if ui._pinned!="":
		var pinned:Dictionary=ui._r.rows[ui._pinned]
		_flat(ui.tr(pinned.name)+"  ›",620,687,239,35,ui._pick.bind(ui._pinned),true)
	ui._prompt=_text(hint,22,685,589 if ui._pinned!="" else 826,39,14,SILVER)
	_work=_text("",866,685,330,39,15,GOLD,true)
	_work.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	ui._meter_label=_work

func _submit(action:String,id:String):
	var key:=action if action=="pause" else action+"."+id
	if _issued.has(key): return
	_issued[key]=true
	ui._issue(action,id)

func note_order():
	_ordered=str(ui._world.tick)
	if ui._speed==0 and is_instance_valid(ui._prompt): ui._prompt.text="Zum Fortsetzen vorgemerkt."

func _start_trade(id:String):
	_trade=id
	_reload()

func _cancel_trade():
	_trade=""
	_reload()

func _pay():
	if _trade=="": return
	var id:=_trade
	_cancel_trade()
	if ui._r.rows[id].found or not journey(ui._r.rows[id].cache).is_empty(): return
	if ui._wood>=ui._r.trade_wood and ui._stocks.scrap>=ui._r.trade_scrap: _submit("barter",id)

func _offer():
	# Opening a quote only reads stocks. Space toggles world time, Enter
	# cannot buy anything until a specific action has received keyboard focus.
	for child in ui._main.get_children():
		if child is Button: child.focus_mode=Control.FOCUS_NONE
	var veil:ColorRect=ui._rect(0,0,1220,730,Color("051012d0"))
	veil.mouse_filter=Control.MOUSE_FILTER_STOP
	ui._card(ui._main,361,197,498,330,Color("1b3336"),GOLD)
	var item:String=ui._r.rows[_trade].artifact
	_art("book",746,229,73)
	_text("TAUSCH MIT DER KARAWANE",391,225,350,28,13,GOLD,true)
	_text(item,391,254,342,46,24,IVORY,true)
	_text("Tausch  %d Holz · %d Schrott"%[ui._r.trade_wood,ui._r.trade_scrap],391,318,447,32,18,IVORY,true)
	var wood:int=ui._wood-ui._r.trade_wood
	var scrap:int=ui._stocks.scrap-ui._r.trade_scrap
	var enough:=wood>=0 and scrap>=0
	var status:="Übrig nach Tausch    %d Holz · %d Schrott"%[wood,scrap] if enough else "Es fehlen    %d Holz · %d Schrott"%[maxi(0,-wood),maxi(0,-scrap)]
	_text(status,391,359,447,32,16,MINT if enough else Color("f6ae8f"))
	_key("Abbrechen",391,441,165,48,_cancel_trade).name="CancelTrade"
	_key("Tausch bestätigen",576,441,251,48,_pay,true,enough).name="PayTrade"

func duration(id:String,staff:int)->int:
	var total:int=ui._r.rows[id].seconds*2000
	var rate:=100+(clampi(staff,1,3)-1)*50
	return ceili(float(total-ui._r.work[id])/(20*rate))

func update():
	if _ordered!="" and _ordered!=str(ui._world.tick):
		_ordered=""
		_issued.clear()
	var minutes:int=ui._world.minute
	_clock.text=ui.tr("TAG %d"%ui._world.day)+"   %02d:%02d  ·  "%[minutes/60,minutes%60]+("%d×"%ui._speed if ui._speed else ui.tr("Pause"))
	if _ordered!="" and ui._speed==0:
		ui._prompt.text="Zum Fortsetzen vorgemerkt."
	if plate:
		plate.set_work(ui._r.progress)
		var row:Dictionary=ui._r.rows[ui._selection]
		if row.done: _duration.text="Aktiv"
		elif not row.seconds: _duration.text="Automatische Freischaltung"
		else:
			var n:=maxi(1,mini(3,int(ui._r.staff)))
			var secs:=duration(ui._selection,n)
			_duration.text="%d s mit 1 Laborkraft"%secs if n==1 else "%d s mit %d Laborkräften"%[secs,n]
	ui._meter.size.x=1178.*ui._r.progress
	if not ui._r.tasks.is_empty():
		var first:String=ui._r.tasks[0]
		_work.text="%d %%    ·    %d s übrig"%[int(100.*ui._r.progress),duration(first,ui._r.staff)] if ui._r.staff else "%d %%"%int(ui._r.progress*100)
	elif ui._r.rows.V4.done: _work.text="Eintopf im Keller   %d"%ui._r.cellar
	else: _work.text="V    ·    "+ui.tr("Zurück zum Lager")
