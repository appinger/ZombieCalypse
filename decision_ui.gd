extends CanvasLayer
signal closed
signal order(command:Dictionary)
const Art=preload("res://play_ui_art.gd")
const PAPER:=Color("fff1d6")
const GOLD:=Color("ffbf64")
const SAGE:=Color("99e3c9")
var art=Art.new()
var shade:=ColorRect.new()
var page:=Panel.new()
var story:Dictionary

func _skin(tint:Color,edge:Color)->StyleBoxFlat:
	var skin:=StyleBoxFlat.new()
	skin.bg_color=tint
	skin.border_color=edge
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(5)
	return skin

func _layout():
	var k:=minf(1.13,minf((shade.size.x-40)/page.size.x,(shade.size.y-40)/page.size.y))
	page.position=((shade.size-page.size*k)*.5).round()
	page.scale=Vector2.ONE*k

func setup():
	layer=35
	hide()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color=Color("050f17b6")
	shade.add_child(page)
	page.size=Vector2(814,478)
	page.add_theme_stylebox_override("panel",_skin(Color("14212a"),Color("b38e61")))
	shade.resized.connect(_layout)
	_layout()

func _label(words:String,rect:Rect2,size:int,tint:Color):
	var text:=Label.new()
	page.add_child(text)
	text.position=rect.position
	text.size=rect.size
	text.text=words
	text.mouse_filter=Control.MOUSE_FILTER_IGNORE
	text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size",size)
	text.add_theme_color_override("font_color",tint)

func _button(words:String,rect:Rect2,callback:Callable)->Button:
	var btn:=Button.new()
	page.add_child(btn)
	btn.position=rect.position
	btn.size=rect.size
	art.skin_button(btn)
	btn.text=words
	btn.pressed.connect(callback)
	return btn

func open(s:Dictionary):
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	story=s.opportunity
	var deadline:=tr("LAGERRAT    /    BIS TAG %d")%story.until
	if story.has("minute"): deadline+="   ·   %02d:%02d"%[int(story.minute)/60,int(story.minute)%60]
	_label(deadline,Rect2(34,26,550,22),14,GOLD)
	_label(story.name,Rect2(32,49,715,51),33,PAPER)
	_label(story.text,Rect2(34,107,740,58),19,PAPER)
	for j in 2:
		var option:Dictionary=story.choices[j]
		var x:=34+383*j
		var btn:=_button("",Rect2(x,180,363,188),_choose.bind(j))
		var icon:=TextureRect.new()
		page.add_child(icon)
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		icon.texture=art.get_icon(option.item)
		art.blend_icon(icon)
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.position=Vector2(x+18,200)
		icon.size=Vector2(63,63)
		var room:bool=s.capacity-s.stocks[option.item]>=option.quantity
		var affordable:bool=s[option.cost]>=option.price
		btn.disabled=not room or not affordable
		if btn.disabled: btn.mouse_default_cursor_shape=Control.CURSOR_ARROW
		_label(option.title,Rect2(x+95,199,258,37),20,GOLD)
		_label("+%d %s"%[option.quantity,tr(s.names[option.item])],Rect2(x+95,235,240,28),18,SAGE)
		_label("−%d %s"%[option.price,tr(s.names[option.cost])],Rect2(x+24,281,300,27),17,PAPER)
		var points:int=s.risk.points+maxi(-int(s.risk.noise),int(option.noise))
		var next:=100.*points/(points+int(s.risk.weight))
		var warning:=tr("Zusatzhorde")+"   %.1f %%  →  %.1f %%"%[s.risk.percent,next]
		if btn.disabled: warning=tr("Lager voll" if not room else "Vorrat reicht nicht")
		_label(warning,Rect2(x+24,320,329,32),16,Color("ffac8c") if btn.disabled or next>s.risk.percent else SAGE)
	_label("Du kannst nur eine Option wählen. Ohne Entscheidung gehen keine Vorräte verloren.",Rect2(34,398,536,60),15,Color("b3c9c5"))
	var later:=_button("Später    Esc",Rect2(584,394,195,49),close)
	show()
	later.grab_focus()

func _choose(index:int):
	close()
	order.emit({"type":"decision","window":story.window,"choice":index})

func close():
	if not visible: return
	hide()
	closed.emit()
