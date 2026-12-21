extends CanvasLayer
## The owner manages the simulation pause. The receiver only displays quotes
## and emits one order before closing. A page contains five dispatches.
signal closed
signal order(cmd:Dictionary)

const Art=preload("res://play_ui_art.gd")
const SIZE:=Vector2(1224,736)
const INK:=Color("102325")
const FACE:=Color("1b3335")
const EDGE:=Color("3a5656")
const PAPER:=Color("f3f2e7")
const MUTED:=Color("afc4c0")
const LIGHT:=Color("ffc77c")
const SOFT:=Color("87e2bc")
const WARN:=Color("ffa888")
const BRASS:=Color("4e3e2b")
const DARK:=Color("0c1a1b")
const PAGE:=5

# Static tuning scale and receiver grille. They remain steady while paused,
# with one indicator for every contact in the selected region of the dial.
class Receiver extends Control:
	var channel:=0
	var count:=15
	func _draw():
		var lamp:=Color("ffc77c")
		var metal:=Color("44625d")
		draw_rect(Rect2(0,0,size.x,size.y),Color("0a1a1b"))
		draw_rect(Rect2(0,0,size.x,size.y),metal,false,1.)
		for i in 12:
			draw_line(Vector2(12+i*4,11),Vector2(12+i*4,size.y-11),Color("273b3a"),2.)
		for i in 69:
			var x:=69.+i*(size.x-87.)/68.
			var h:=12. if i%5==0 else 6.
			draw_line(Vector2(x,10),Vector2(x,10+h),metal,1.)
			draw_line(Vector2(x,size.y-10),Vector2(x,size.y-10-h),metal,1.)
		var mark:=69.+float(channel)*(size.x-87.)/maxi(1,count-1)
		draw_line(Vector2(mark,4),Vector2(mark,size.y-4),Color("f6ae5528"),10.)
		draw_line(Vector2(mark,6),Vector2(mark,size.y-6),lamp,2.)
		draw_circle(Vector2(mark,size.y*.5),3.7,lamp)

var _surface:ColorRect
var _panel:Panel
var _content:Control
var _bold:FontVariation
var _art:=Art.new()
var _radio:Dictionary={}
var _selected:=0
var _submitting:=false
var _signature:=-1
var _focus:Button

func setup():
	layer=33
	hide()
	_bold=FontVariation.new()
	_bold.base_font=ThemeDB.fallback_font
	_bold.variation_embolden=.65
	_surface=ColorRect.new()
	add_child(_surface)
	_surface.color=Color("050f12bd")
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.mouse_filter=Control.MOUSE_FILTER_STOP
	_surface.mouse_force_pass_scroll_events=false
	_panel=Panel.new()
	_surface.add_child(_panel)
	_panel.size=SIZE
	_panel.add_theme_stylebox_override("panel",_style(INK,EDGE,13))
	_surface.resized.connect(_resize)
	_resize()

func _resize():
	var scale_factor:=clampf(minf((_surface.size.x-26.)/SIZE.x,(_surface.size.y-26.)/SIZE.y),.1,1.)
	_panel.scale=Vector2.ONE*scale_factor
	_panel.position=((_surface.size-SIZE*scale_factor)*.5).round()

func open(snapshot:Dictionary):
	if not snapshot.has("radio") or snapshot.radio.rows.is_empty(): return
	_submitting=false
	_selected=snapshot.radio.first
	if _selected<0:
		_selected=0
		for i in snapshot.radio.rows.size():
			if not snapshot.radio.rows[i].completed:
				_selected=i
				break
	_signature=-1
	show()
	_resize()
	sync(snapshot)

func close():
	if not visible: return
	hide()
	closed.emit()

func sync(snapshot:Dictionary):
	if not visible or not snapshot.has("radio"): return
	_radio=snapshot.radio
	if _radio.rows.is_empty():
		close()
		return
	_selected=clampi(_selected,0,_radio.total-1)
	var next:=_radio.hash()
	if _signature==next: return
	_signature=next
	_refresh()

func _choose(index:int):
	if index<0 or index>=_radio.total: return
	_selected=index
	_refresh()
	if is_instance_valid(_focus): _focus.grab_focus()

func _send(id:String,choice:int):
	if _submitting or not visible or choice not in [0,1]: return
	var row:Dictionary=_radio.rows[_selected]
	if row.id!=id or not row.offers[choice].enabled: return
	_submitting=true
	order.emit({"type":"radio","id":id,"choice":choice})
	close()

func _unhandled_key_input(event:InputEvent):
	if not visible or not event.pressed or event.echo: return
	match event.keycode:
		KEY_PAGEUP: _choose(maxi(0,_selected-PAGE))
		KEY_PAGEDOWN: _choose(mini(_selected+PAGE,_radio.total-1))
		_: return
	get_viewport().set_input_as_handled()

func _style(bg:Color,edge:Color,radius:=8)->StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=bg
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(0.)
	if edge.a>0:
		style.set_border_width_all(1)
		style.border_color=edge
	return style

func _put(node:Control,x:float,y:float,w:float,h:float)->Control:
	_content.add_child(node)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	return node

func _block(x:float,y:float,w:float,h:float,bg:Color,edge:=Color.TRANSPARENT,radius:=8):
	var panel:=_put(Panel.new(),x,y,w,h) as Panel
	panel.add_theme_stylebox_override("panel",_style(bg,edge,radius))

func _line(x:float,y:float,w:float,h:=1.,ink:=EDGE):
	var line:=_put(ColorRect.new(),x,y,w,h) as ColorRect
	line.color=ink

func _icon(key:String,x:float,y:float,sz:float):
	var pic:=_put(TextureRect.new(),x,y,sz,sz) as TextureRect
	pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture=_art.get_icon("tent" if key=="repair" else key)
	pic.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _text(words:String,x:float,y:float,w:float,h:float,pt:=16,ink:=PAPER,bold:=false,wrap:=false,align:=HORIZONTAL_ALIGNMENT_LEFT)->Label:
	var label:=_put(Label.new(),x,y,w,h) as Label
	label.add_theme_font_size_override("font_size",pt)
	if bold: label.add_theme_font_override("font",_bold)
	label.add_theme_color_override("font_color",ink)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment=align
	if wrap: label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.clip_text=true
	label.text=words
	return label

func _button(words:String,x:float,y:float,w:float,h:float,action:Callable,active:=false,primary:=false,enabled:=true)->Button:
	var button:=_put(Button.new(),x,y,w,h) as Button
	button.mouse_filter=Control.MOUSE_FILTER_STOP
	_art.skin_button(button,primary or active)
	if not enabled: button.mouse_default_cursor_shape=Control.CURSOR_ARROW
	button.add_theme_font_size_override("font_size",16)
	button.add_theme_font_override("font",_bold)
	button.text=words
	button.clip_text=true
	button.disabled=not enabled
	button.pressed.connect(action)
	return button

func _refresh():
	if is_instance_valid(_content):
		_panel.remove_child(_content)
		_content.queue_free()
	_content=Control.new()
	_panel.add_child(_content)
	_content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_content.size=SIZE
	_text("Funkbuch",29,15,243,46,31,PAPER,true)
	_text("TAG %02d    /    TALFUNK"%_radio.day,31,60,237,24,14,SOFT,true)
	var receiver:=_put(Receiver.new(),286,24,414,53) as Receiver
	receiver.channel=_selected
	receiver.count=_radio.total
	_text("%02d / %02d   ERLEDIGT"%[_radio.done,_radio.total],731,22,242,26,15,MUTED,true)
	_text("%d lieferbereit"%_radio.ready,731,48,244,31,19,SOFT,true)
	_button("Schließen    F",1025,27,170,48,close)
	_line(29,101,1166)
	_line(440,120,1,527)
	_list()
	var row:Dictionary=_radio.rows[_selected]
	_dispatch(row)
	_reward(row,0)
	_reward(row,1)
	_line(29,672,1166)
	var tip:="Das Spiel pausiert. Wähle ein Paket, um das Funkbuch zu schließen und die Waren zu tauschen."
	if row.completed: tip="Die Lieferung ist abgeschlossen. Beide ursprünglichen Angebote bleiben im Funkbuch."
	elif row.day>_radio.day: tip="Dieser Kontakt sendet ab Tag %d. Bereits erreichte Ziele zählen mit."%row.day
	elif not row.active: tip="Erfülle die Ziele und lege die gezeigten Waren auf Lager. Der Kontakt wartet."
	elif not row.ready: tip="Prüfe den Platz im Lager oder den Zustand des Zeltes. Es wurde noch nichts abgezogen."
	_text(tip,30,681,930,41,16,MUTED)
	_text("FREIWILLIG",997,681,196,41,14,LIGHT,true,false,HORIZONTAL_ALIGNMENT_RIGHT)

func _list():
	var page:=_selected/PAGE
	var start:=page*PAGE
	var finish:=mini(_radio.total,start+PAGE)
	var pages:=(int(_radio.total)+PAGE-1)/PAGE
	for i in pages:
		var first:int=_radio.rows[i*PAGE].day
		var last:int=_radio.rows[mini(_radio.total-1,(i+1)*PAGE-1)].day
		var width:=390./pages
		_button("Tag %d–%d"%[first,last],28+i*width,120,width-6,43,_choose.bind(i*PAGE),i==page)
	for i in range(start,finish):
		var r:Dictionary=_radio.rows[i]
		var y:int=176+(i-start)*94
		var selected:bool=i==_selected
		var btn:=_button("",28,y,384,84,_choose.bind(i),selected)
		btn.tooltip_text=r.title
		if selected: _focus=btn
		var status:="LIEFERBEREIT" if r.ready else "OFFEN"
		var tone:=SOFT if r.ready else MUTED
		if r.completed:
			status="ERLEDIGT"
			tone=SOFT
		elif _radio.day<r.day:
			status="AB TAG %d"%r.day
			tone=MUTED
		_text("%02d    %s"%[i+1,tr(r.place).to_upper()],44,y+8,218,23,13,LIGHT if selected else MUTED,true)
		_text(status,250,y+8,145,23,13,tone,true,false,HORIZONTAL_ALIGNMENT_RIGHT)
		_text(r.title,44,y+33,349,38,19,PAPER,true)
		var total:int=r.needs.size()+r.price.size()+1
		var count:=int(_radio.day>=r.day)
		for req in r.needs:
			if req.now>=req.goal: count+=1
		for p in r.price:
			if p.now>=p.count: count+=1
		_line(45,y+73,350,2,EDGE)
		_line(45,y+73,350.0 if r.completed else 350.*count/total,2,SOFT if r.completed or r.ready else LIGHT)

func _dispatch(row:Dictionary):
	_text("%s    /    %s    /    AB TAG %d"%[row.from.to_upper(),tr(row.place).to_upper(),row.day],469,117,723,28,14,LIGHT,true)
	_text(row.title,468,144,722,48,29,PAPER,true)
	_text(row.message,469,194,714,82,17,PAPER,false,true)
	if row.completed:
		_text("Zugestellt an Tag %d    ·    %s gewählt"%[row.delivered,row.offers[row.choice].name],469,281,719,38,17,SOFT,true)
	elif row.needs.is_empty():
		_text("Alle Waren sind verfügbar. Du kannst direkt liefern." if row.ready else "Für diesen Kontakt genügt eine Warenlieferung.",469,281,717,38,16,SOFT if row.ready else MUTED)
	else:
		for i in row.needs.size():
			var req:Dictionary=row.needs[i]
			var x:int=469+366*i
			var ok:bool=req.now>=req.goal
			_block(x,280,356,42,DARK,EDGE)
			_text("%d/%d"%[req.now,req.goal],x+10,284,66,33,15,SOFT if ok else LIGHT,true)
			_text(req.label,x+76,284,275,33,15,PAPER)
	_text("GELIEFERT" if row.completed else "DEINE LIEFERUNG",469,333,719,28,13,MUTED,true)
	for i in row.price.size():
		var item:Dictionary=row.price[i]
		var x:int=469+366*i
		_icon(item.key,x,363,49)
		_text("%d %s"%[item.count,item.name],x+61,363,273,27,18,PAPER,true)
		if not row.completed:
			var balance:int=item.now-item.count
			var desc:="%d im Lager  ·  %d bleiben"%[item.now,balance] if balance>=0 else "%d im Lager  ·  %d fehlen"%[item.now,-balance]
			_text(desc,x+61,390,283,24,15,SOFT if balance>=0 else WARN)
	_text("ANGEBOTE" if row.completed else "WÄHLE EIN PAKET",469,425,721,25,13,MUTED,true)

func _reward(row:Dictionary,index:int):
	var offer:Dictionary=row.offers[index]
	var x:=469+366*index
	var accepted:bool=row.choice==index
	_block(x,455,356,199,FACE,SOFT if accepted else EDGE)
	_text(offer.name,x+16,463,325,35,20,PAPER,true)
	for i in offer.items.size():
		var item:Dictionary=offer.items[i]
		var only:bool=offer.items.size()==1
		var y:int=499+39*i
		_icon(item.key,x+16,y+5 if only else y,68 if only else 38)
		var left:=x+95 if only else x+64
		_text("+%d %s"%[item.count,item.name],left,y+4 if only else y,177,38,18 if only else 17,SOFT if offer.enabled or accepted else MUTED,true)
		if not row.completed:
			var forecast:="%d  →  %d"%[item.now,item.now+item.count]
			if not item.fits: forecast="Zelt intakt" if item.key=="repair" else "Platz fehlt"
			if only:
				_text(forecast,left,y+40,218,28,16,MUTED if item.fits else WARN)
			else:
				_text(forecast,x+231,y,109,38,14,MUTED if item.fits else WARN,false,false,HORIZONTAL_ALIGNMENT_RIGHT)
	var label:=str(offer.name)+" wählen"
	if row.completed: label="Zugestellt" if accepted else "Ausgeschlagen"
	elif offer.reason!="": label=offer.reason
	elif _radio.day<row.day: label="Ab Tag %d"%row.day
	elif not offer.enabled: label="Noch nicht lieferbereit"
	_button(label,x+15,591,326,48,_send.bind(row.id,index),false,offer.enabled,offer.enabled)
