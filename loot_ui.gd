extends CanvasLayer
## Expedition order preview. Read-only snapshot, no own clock or pause state.
signal closed
signal dispatch(person:int,cache_id:int,choice:int)

const Art=preload("res://play_ui_art.gd")
const SIZE:=Vector2(968,634)
const INK:=Color("0e1823")
const WELL:=Color("101e2b")
const CARD:=Color("1b2c3c")
const LINE:=Color("354a5b")
const PAPER:=Color("f7efdb")
const MUTED:=Color("afc0ce")
const GOLD:=Color("f6c577")
const COPPER:=Color("c98150")
const MINT:=Color("92ddc4")
const RED:=Color("ff9880")
const ZONE:=10.0

# A bearing diagram rather than a pathfinding preview. Only revealed enemies
# are supplied to this control. Route markers use the real pickup and HQ doors.
class Sketch extends Control:
	var home:Vector2
	var target:Vector2
	var guard:Vector2
	var danger:Array[Vector2]=[]
	var camp:Array=[]
	var centre:Vector2
	var zoom:float

	func project(p:Vector2)->Vector2:
		return Vector2(size.x*.5,size.y*.5)+(p-centre)*zoom

	func _draw():
		var extent:=Rect2(target-Vector2.ONE*ZONE,Vector2.ONE*ZONE*2.)
		extent=extent.expand(home).expand(guard)
		centre=extent.get_center()
		zoom=minf((size.x-28.)/extent.size.x,(size.y-22.)/extent.size.y)
		draw_rect(Rect2(Vector2.ZERO,size),Color("112637"))
		for i in 16:
			draw_line(Vector2(i*20,0),Vector2(i*20,size.y),Color("243d4c"))
			draw_line(Vector2(0,i*20),Vector2(size.x,i*20),Color("243d4c"))
		for building in camp:
			var footprint:=Vector2(building.w,building.d)*zoom
			draw_rect(Rect2(project(Vector2(building.pos))-footprint*.5,footprint),Color("3e5964"))
		var a:=project(home)
		var b:=project(target)
		var g:=project(guard)
		var accent:=RED if danger else GOLD
		draw_circle(b,ZONE*zoom,Color(accent,.07))
		draw_arc(b,ZONE*zoom,0,TAU,64,Color(accent,.52),1.25,true)
		if g!=b: draw_dashed_line(g,b,MINT,1.8,5.)
		if b!=a: draw_dashed_line(b,a,GOLD,1.4,4.)
		for pos in danger:
			var point:=project(pos)
			draw_circle(point,5.,Color("421e26"))
			draw_circle(point,3.,RED)
		draw_circle(a,9.,INK)
		draw_polyline(PackedVector2Array([a+Vector2(-6,4),a+Vector2(0,-5),a+Vector2(6,4),a+Vector2(-6,4)]),GOLD,2.,true)
		draw_circle(g,5.,INK)
		draw_circle(g,3.2,MINT)
		draw_circle(b,8.,INK)
		draw_rect(Rect2(b-Vector2(4,4),Vector2(8,8)),GOLD,false,2.)
		draw_line(b+Vector2(-4,0),b+Vector2(4,0),GOLD,1.)
		draw_line(Vector2(15,9),Vector2(15,28),MUTED,1.)
		draw_colored_polygon(PackedVector2Array([Vector2(15,6),Vector2(11,17),Vector2(19,17)]),PAPER)
		draw_string(ThemeDB.fallback_font,Vector2(10,42),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,12,MUTED)

var _surface:ColorRect
var _panel:Panel
var _body:Control
var _bold:FontVariation
var _art:=Art.new()
var _snapshot:Dictionary
var _cache:Dictionary
var _guards:Array[Dictionary]=[]
var _threats:Array[Vector2]=[]
var _id:=-1
var _person:=-1
var _choice:=0
var _home:Vector2
var _target:Vector2
var _signature:=-1
var _confirm:Button

func setup():
	if _surface: return
	layer=34
	hide()
	_bold=FontVariation.new()
	_bold.base_font=ThemeDB.fallback_font
	_bold.variation_embolden=.65
	_surface=ColorRect.new()
	add_child(_surface)
	_surface.color=Color("050912bc")
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter=Control.MOUSE_FILTER_STOP
	_surface.mouse_force_pass_scroll_events=false
	_panel=Panel.new()
	_surface.add_child(_panel)
	_panel.size=SIZE
	var frame:=_style(INK,Color("997654"),6)
	frame.shadow_color=Color("03070c9a")
	frame.shadow_size=20
	_panel.add_theme_stylebox_override("panel",frame)
	_surface.resized.connect(_resize)
	_resize()

func _resize():
	var factor:=clampf(minf((_surface.size.x-24.)/SIZE.x,(_surface.size.y-24.)/SIZE.y),.1,1.15)
	_panel.scale=Vector2.ONE*factor
	_panel.position=((_surface.size-SIZE*factor)*.5).round()

func open(snap:Dictionary,cache_id:int,squad_array:Array):
	if not _surface: setup()
	_id=cache_id
	_choice=0
	_person=-1
	_signature=-1
	show()
	_resize()
	if not _read(snap): return
	for id in squad_array:
		var candidate:=_guard(id)
		if candidate and _reason(candidate)=="":
			_person=id
			break
	if _person<0:
		for person in _guards:
			if _reason(person)=="":
				_person=person.id
				break
	if _person<0: _person=_guards.front().id
	_refresh()

func close():
	if not visible: return
	hide()
	_snapshot={}
	_cache={}
	_guards.clear()
	_threats.clear()
	closed.emit()

func sync(snapshot:Dictionary):
	if not visible or not _read(snapshot): return
	_refresh()

func _read(s:Dictionary)->bool:
	if _id<0 or _id>=s.get("caches",[]).size() or s.caches[_id].empty:
		close()
		return false
	_snapshot=s
	_cache=s.caches[_id]
	_guards.clear()
	for person in s.people:
		if not person.guard.is_empty(): _guards.append(person)
	if _guards.is_empty():
		close()
		return false
	var tent:Dictionary=s.buildings[0]
	_home=Vector2(s.get("entrance",Vector2(tent.pos)+Vector2(0,int(tent.d)/2+1)))
	_target=Vector2(_cache.pos)+Vector2(0,2)
	_threats.clear()
	for z in s.zombies:
		if z.hp>0 and z.get("detected",false) and _target.distance_squared_to(z.pos)<=ZONE*ZONE:
			_threats.append(z.pos)
	return true

func _guard(id:int)->Dictionary:
	for person in _guards:
		if person.id==id: return person
	return {}

func _reason(person:Dictionary)->String:
	if not person or not person.guard.hp: return "Erholt sich"
	var g:Dictionary=person.guard
	if g.tower>=0: return "Am Hochsitz"
	if g.cache>=0: return "Auf Bergung"
	if g.get("bonus_amount",0)>0: return "Zusatzfund abliefern"
	if g.get("found_wood",0) or g.get("found_food",0) or g.get("artifacts",0):
		if _home.distance_to(person.pos)*1000.>_snapshot.get("return_mm",1600): return "Auf dem Rückweg"
	return ""

func _pick_person(id:int):
	if not visible or _reason(_guard(id))!="": return
	_person=id
	_refresh()

func _pick_choice(index:int):
	if not visible or index<0 or index>_cache.get("offers",[]).size(): return
	_choice=index
	_refresh()

func _blocker()->String:
	for person in _guards:
		if person.guard.cache==_id: return person.name+" · "+tr("Auf Bergung")
	var why:=_reason(_guard(_person))
	if why!="": return why
	if _choice>_cache.get("offers",[]).size(): return "Auftrag nicht mehr verfügbar"
	if _choice>0:
		var missing:=int(_cache.offers[_choice-1].wood_cost)-int(_snapshot.wood)
		if missing>0: return "Es fehlen %d Holz"%missing
	return ""

func _send():
	if not visible or _blocker()!="": return
	var id:=_id
	var person:=_person
	var option:=_choice
	close()
	dispatch.emit(person,id,option)

func _input(event:InputEvent):
	if not visible: return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: close()
			KEY_1,KEY_2,KEY_3: _pick_choice(event.keycode-KEY_1)
			_: return
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		close()
	else: return
	get_viewport().set_input_as_handled()

func _style(bg:Color,edge:Color,radius:=4)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=bg
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(0.)
	if edge.a>0:
		box.set_border_width_all(1)
		box.border_color=edge
	return box

func _put(node:Control,x:float,y:float,w:float,h:float)->Control:
	_body.add_child(node)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	return node

func _box(x:float,y:float,w:float,h:float,bg:Color,edge:=Color.TRANSPARENT,radius:=4):
	var panel:=_put(Panel.new(),x,y,w,h) as Panel
	panel.add_theme_stylebox_override("panel",_style(bg,edge,radius))

func _line(x:float,y:float,w:float,h:=1.,ink:=LINE):
	var line:=_put(ColorRect.new(),x,y,w,h) as ColorRect
	line.color=ink

func _icon(key:String,x:float,y:float,sz:float):
	var pic:=_put(TextureRect.new(),x,y,sz,sz) as TextureRect
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture=_art.get_icon(key)
	pic.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_art.blend_icon(pic)

func _text(words:String,x:float,y:float,w:float,h:float,pt:=16,ink:=PAPER,bold:=false,align:=HORIZONTAL_ALIGNMENT_LEFT):
	var label:=_put(Label.new(),x,y,w,h) as Label
	var font:Font=_bold if bold else ThemeDB.fallback_font
	var shown:=tr(words)
	while pt>12 and font.get_string_size(shown,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>w-1: pt-=1
	label.add_theme_font_size_override("font_size",pt)
	if bold: label.add_theme_font_override("font",font)
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment=align
	label.clip_text=true
	label.text=words
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _button(x:float,y:float,w:float,h:float,action:Callable,active:=false,enabled:=true,primary:=false)->Button:
	var button:=_put(Button.new(),x,y,w,h) as Button
	button.mouse_filter=Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	button.disabled=not enabled
	button.add_theme_stylebox_override("normal",_style(GOLD if primary else (Color("2d333b") if active else CARD),GOLD if active else LINE))
	button.add_theme_stylebox_override("hover",_style(Color("ffdb9c") if primary else Color("304454"),GOLD))
	button.add_theme_stylebox_override("pressed",_style(COPPER if primary else Color("41362d"),GOLD))
	button.add_theme_stylebox_override("disabled",_style(WELL,LINE))
	button.add_theme_stylebox_override("focus",_style(Color.TRANSPARENT,MINT))
	if primary:
		_art.skin_button(button,true)
		if not enabled: button.mouse_default_cursor_shape=Control.CURSOR_ARROW
	button.pressed.connect(action)
	return button

func _refresh():
	var signature:=[_cache,_guards,_person,_choice,_snapshot.wood,_snapshot.risk,_threats,_home,_snapshot.buildings.size(),TranslationServer.get_locale()].hash()
	if signature==_signature: return
	_signature=signature
	if _body:
		_panel.remove_child(_body)
		_body.queue_free()
	_body=Control.new()
	_panel.add_child(_body)
	_body.size=SIZE
	_body.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_line(22,0,124,3,GOLD)
	_icon("cache",21,13,51)
	_text("BERGUNG   /   FUNDORT %02d"%(_id+1),83,10,461,20,13,GOLD,true)
	_text(_cache.name,82,28,511,36,26,PAPER,true)
	var seen:=_threats.size()
	var danger:=RED if seen else MINT
	_line(611,19,3,36,danger)
	_text("IM UMKREIS VON 10 M",628,14,244,20,12,MUTED,true)
	_text("%d Infizierte gesichtet"%seen if seen!=1 else "1 Infizierter gesichtet",628,34,258,23,17,danger,true)
	_button(906,18,38,38,close)
	_text("×",906,16,38,38,25,PAPER,false,HORIZONTAL_ALIGNMENT_CENTER)
	_line(23,73,922)
	_location()
	_text("WACHE WÄHLEN",24,269,182,24,14,GOLD,true)
	var pair:=_departure()
	if pair!="": _text(pair,209,269,395,24,15,MINT,true,HORIZONTAL_ALIGNMENT_CENTER)
	_text("Entfernungen als Luftlinie",550,269,394,24,13,MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in _guards.size(): _person_card(_guards[i],24.+i*466.)
	_text("AUFTRAG WÄHLEN",24,397,302,24,14,GOLD,true)
	_text("%d Holz im Lager"%int(_snapshot.wood),617,397,327,24,14,PAPER,false,HORIZONTAL_ALIGNMENT_RIGHT)
	var offers:Array=_cache.get("offers",[])
	_plan(0,{},24.)
	for i in mini(offers.size(),2): _plan(i+1,offers[i],24.+(i+1)*310.)
	_footer()

func _departure()->String:
	# Only promise that a guard stays behind if both are available in camp.
	if _guards.size()!=2 or _person<0 or _blocker()!="": return ""
	var other:Dictionary=_guards[0] if _guards[0].id!=_person else _guards[1]
	if _reason(other)!="" or _home.distance_to(other.pos)>8.: return ""
	return tr("%s geht  ·  %s bleibt")%[_guard(_person).name,other.name]

func _location():
	var chosen:=_guard(_person)
	var pos:Vector2=chosen.pos if chosen else _home
	_box(24,87,278,172,WELL,LINE)
	var sketch:=_put(Sketch.new(),25,88,276,138) as Sketch
	sketch.clip_contents=true
	sketch.home=_home
	sketch.guard=pos
	sketch.target=_target
	sketch.camp=_snapshot.buildings
	sketch.danger=_threats.duplicate()
	_text("Hin %d m"%roundi(pos.distance_to(_target)),38,228,104,27,15,MINT,true)
	_text("Rückweg %d m"%roundi(_home.distance_to(_target)),140,228,148,27,15,GOLD,true,HORIZONTAL_ALIGNMENT_RIGHT)
	_box(314,87,630,172,WELL,LINE)
	_text("BEI JEDEM AUFTRAG",331,96,330,21,13,MUTED,true)
	var base:Dictionary=_cache.get("recovery",{}).duplicate()
	base.merge(_cache.loot)
	var spacing:=600./maxi(1,base.size())
	var x:=329.
	for key in base:
		_icon(key,x+(spacing-54.)*.5,119,54)
		_text("%d %s"%[int(base[key]),_snapshot.names[key]],x+1,174,spacing-2,24,15,PAPER,true,HORIZONTAL_ALIGNMENT_CENTER)
		x+=spacing
	_line(330,206,598)
	if _cache.has("artifact"):
		_icon("research",330,214,35)
		_text(_cache.artifact,373,216,549,30,17,GOLD,true)
	else:
		_icon("tent",330,214,35)
		_text("Die Wache bringt Holz und Nahrung zum Lager.",373,216,549,30,15,MUTED)

func _cargo(g:Dictionary)->String:
	var items:=PackedStringArray()
	for key in ["wood","food"]:
		var n:=int(g.get("found_"+key,0))
		if n>0: items.append("%d %s"%[n,_snapshot.names[key]])
	if g.get("artifacts",0): items.append("Archivfund")
	if g.get("bonus_amount",0)>0:
		items.append("%d %s"%[g.bonus_amount,_snapshot.names[g.bonus_item]])
	return "Keine Ladung" if items.is_empty() else " · ".join(items)

func _person_card(person:Dictionary,x:float):
	var why:=_reason(person)
	var selected:bool=person.id==_person
	var g:Dictionary=person.guard
	var card:=_button(x,300,454,86,_pick_person.bind(person.id),selected,why=="")
	card.tooltip_text=why if why!="" else person.activity
	if selected: _line(x+1,303,3,80,GOLD)
	_icon(str(person.id),x+8,302,82)
	_text(person.name,x+94,306,171,24,18,GOLD if selected else PAPER,true)
	_text(why if why!="" else "%d m entfernt"%roundi(_target.distance_to(person.pos)),x+241,307,197,23,14,RED if why!="" else MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	var health:=clampf(float(g.hp)/maxi(1,int(_snapshot.stats.guard_health)),0.,1.)
	_text("%d LP"%g.hp,x+94,331,60,20,13,PAPER,true)
	_line(x+151,339,110,5,INK)
	_line(x+151,339,110*health,5,MINT if health>.4 else RED)
	_text("Rang %d"%person.rank,x+280,331,158,20,13,MUTED,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(_cargo(g),x+94,354,344,23,14,MUTED)

func _plan(index:int,offer:Dictionary,x:float):
	var cost:=int(offer.get("wood_cost",0))
	var noise:=int(offer.get("noise",0))
	var active:=index==_choice
	var button:=_button(x,428,300,125,_pick_choice.bind(index),active)
	if active: _line(x+2,429,296,3,GOLD)
	_box(x+13,441,24,23,GOLD if active else WELL)
	_text(str(index+1),x+13,441,24,23,14,INK if active else MUTED,true,HORIZONTAL_ALIGNMENT_CENTER)
	_text(offer.get("name","Direkt bergen"),x+46,439,240,26,17,GOLD if active else PAPER,true)
	_icon(offer.get("item","cache"),x+12,469,45)
	var reward:="Nur die Grundausstattung" if not index else "+%d %s"%[int(offer.quantity),_snapshot.names[offer.item]]
	_text(reward,x+65,474,222,31,18,MINT if index else PAPER,true)
	_line(x+13,515,274)
	var seconds:=int(offer.get("time",0))+ceili(float(_snapshot.get("search_ticks",120))/20.)
	_text("%d s"%seconds,x+14,519,54,30,15,PAPER,true)
	_text("%d Holz"%cost,x+69,519,89,30,14,RED if cost>_snapshot.wood else MUTED)
	_text("+%d Lärm"%noise if noise else "Leise",x+157,519,129,30,14,RED if noise else MINT,true,HORIZONTAL_ALIGNMENT_RIGHT)
	button.tooltip_text="Die Zeit gilt für die Suche vor Ort. Holz wird beim Aufbruch verbraucht."

func _footer():
	_line(24,568,920)
	var block:=_blocker()
	var noise:=int(_cache.offers[_choice-1].noise) if _choice and _choice<=_cache.get("offers",[]).size() else 0
	var risk:Dictionary=_snapshot.risk
	var before:=float(risk.percent)
	var points:=int(risk.points)+noise
	var after:=100.*points/maxi(1,points+int(risk.weight)) if risk.has("weight") else before
	_text("Hordenrisiko    %.1f %%  →  %.1f %%"%[before,after],24,573,524,27,18,RED if after>before else MINT,true)
	var hint:="Pro Prüfung sinkt der Lärm um einen Punkt." if noise or risk.get("noise",0) else "Die leise Bergung erhöht das Hordenrisiko nicht."
	_text(block if block!="" else hint,24,598,589,23,14,RED if block!="" else MUTED)
	_confirm=_button(630,578,314,44,_send,false,block=="",true)
	var chosen:=_guard(_person)
	_text("%s losschicken"%chosen.name if chosen else "Auftrag erteilen",637,578,300,44,18,INK if block=="" else MUTED,true,HORIZONTAL_ALIGNMENT_CENTER)
