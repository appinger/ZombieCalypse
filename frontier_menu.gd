extends CanvasLayer
## One overlay for the title and pause screens. A slot is selectable only
## when its envelope and content fingerprint match this release.
signal choice(action:String)
signal language_changed
var language_button:=Button.new()
var contrast:=HSlider.new()
var contrast_label:=Label.new()
var backdrop:Control
var picture:TextureRect
var shade:TextureRect
var panel:Control
var title:Label
var subtitle:Label
var hint:Label
var actions:=[]
var paused:=false
var confirm:=""
var manual_time:=0
var dawn_time:=0
var recovery_time:=0
var morning:=false
var symbols:={}
const DawnTitle=preload("res://dawn_title.gd")
const IVORY=Color("f6efdb")
const AMBER=Color("ffbf64")
const DARK=Color("102426")
const SAGE=Color("b8d6ca")

func _fill(node:Control):
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _label(words:String,top:int,size:int,tint:Color,bold:=false)->Label:
	var t:=Label.new()
	panel.add_child(t)
	t.position=Vector2(0,top)
	t.size=Vector2(555,size+18)
	t.text=words
	t.add_theme_color_override("font_color",tint)
	t.add_theme_font_size_override("font_size",size)
	if bold:
		var variant:=FontVariation.new()
		variant.base_font=ThemeDB.fallback_font
		variant.variation_embolden=.85
		variant.spacing_glyph=1
		t.add_theme_font_override("font",variant)
	t.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return t

func _style(bg:Color,edge:Color)->StyleBoxFlat:
	var skin:=StyleBoxFlat.new()
	skin.bg_color=bg
	skin.set_corner_radius_all(3)
	skin.border_color=edge
	skin.set_border_width_all(1)
	skin.content_margin_left=22
	skin.content_margin_right=20
	return skin

func setup(historical:=false,generation:=6):
	morning=generation>=8
	var art:=preload("res://play_ui_art.gd").new()
	layer=14
	visible=false
	backdrop=Control.new()
	add_child(backdrop)
	_fill(backdrop)
	backdrop.mouse_filter=Control.MOUSE_FILTER_STOP
	picture=TextureRect.new()
	backdrop.add_child(picture)
	_fill(picture)
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var img:=Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://valley_cover.png"))==OK:
		picture.texture=ImageTexture.create_from_image(img)
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if morning: picture.add_child(DawnTitle.new())
	shade=TextureRect.new()
	backdrop.add_child(shade)
	_fill(shade)
	var grad:=Gradient.new()
	grad.offsets=PackedFloat32Array([0.,.21,.47,.77,1.])
	grad.colors=PackedColorArray([Color("0c151dfc"),Color("101c25f5"),Color("101b21c9"),Color("0e1e241c"),Color("0c171c11")])
	var tex:=GradientTexture1D.new()
	tex.gradient=grad
	shade.texture=tex
	shade.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel=Control.new()
	backdrop.add_child(panel)
	panel.size=Vector2(540,666)
	var crest:=TextureRect.new()
	panel.add_child(crest)
	crest.texture=art.get_icon("crest")
	crest.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	crest.size=Vector2(103,103)
	crest.position=Vector2(-3,1)
	var edition:="F U N K S I G N A L E      /      3 D     ·     V 7" if generation==7 else "F U N K S I G N A L E      /      3 D     ·     V 6"
	if morning: edition="M O R G E N R O T      /      3 D     ·     V 8"
	var band:=_label("F U N K S I G N A L E      /      3 D     ·     V 5 . 1" if historical else edition,10,14,AMBER,true)
	band.position.x=119
	title=_label("LAST COLONY",29,55,IVORY,true)
	title.position.x=115
	var line:=ColorRect.new()
	panel.add_child(line)
	line.color=AMBER
	line.position=Vector2(0,122)
	line.size=Vector2(470,1)
	for x in [0,470]:
		var diamond:=ColorRect.new()
		panel.add_child(diamond)
		diamond.size=Vector2(6,6)
		diamond.position=Vector2(x,118)
		diamond.rotation=PI*.25
		diamond.color=AMBER
	subtitle=_label("",145,19,IVORY)
	subtitle.size=Vector2(525,83)
	subtitle.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for i in 6:
		var b:=Button.new()
		panel.add_child(b)
		b.position=Vector2(0,242+i*58)
		b.size=Vector2(470,49)
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size",18)
		b.add_theme_stylebox_override("normal",_style(AMBER if i==0 else Color("1b2933de"),AMBER if i==0 else Color("b79a6f69")))
		b.add_theme_stylebox_override("hover",_style(Color("ffdda0") if i==0 else Color("244440"),AMBER))
		b.add_theme_stylebox_override("pressed",_style(Color("f3ac4a") if i==0 else Color("152f30"),AMBER))
		var ring:=_style(Color.TRANSPARENT,AMBER)
		ring.border_width_left=5
		b.add_theme_stylebox_override("focus",ring)
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(key,DARK if i==0 else IVORY)
		if morning:
			art.skin_button(b,i==0)
			b.add_theme_constant_override("h_separation",15)
			b.alignment=HORIZONTAL_ALIGNMENT_LEFT
			b.expand_icon=true
			b.add_theme_constant_override("icon_max_width",26)
			for state in ["normal","hover","pressed","disabled"]:
				var skin:=b.get_theme_stylebox(state)
				skin.content_margin_left=18
				skin.content_margin_right=12
				skin.content_margin_bottom=4 if state!="pressed" else 0
			for key in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_focus_color"]:
				b.add_theme_color_override(key,Color("50341b") if i==0 else Color("efca8f"))
		b.pressed.connect(_press.bind(i))
		actions.append(b)
	hint=_label("",602,15,SAGE)
	hint.size=Vector2(545,56)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	backdrop.add_child(language_button)
	language_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	language_button.offset_left=-234
	language_button.offset_right=-24
	language_button.offset_top=22
	language_button.offset_bottom=66
	language_button.add_theme_stylebox_override("normal",_style(Color("102523ed"),Color("779c8b93")))
	language_button.add_theme_stylebox_override("hover",_style(Color("244440"),AMBER))
	language_button.add_theme_stylebox_override("pressed",_style(DARK,AMBER))
	language_button.add_theme_color_override("font_color",IVORY)
	if morning: art.skin_button(language_button)
	language_button.pressed.connect(language_changed.emit)
	var box:=Panel.new()
	backdrop.add_child(box)
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.offset_left=-234
	box.offset_right=-24
	box.offset_top=74
	box.offset_bottom=148
	box.add_theme_stylebox_override("panel",_style(Color("102523ed"),Color("779c8b93")))
	box.add_child(contrast_label)
	contrast_label.position=Vector2(17,8)
	contrast_label.size=Vector2(176,25)
	contrast_label.add_theme_color_override("font_color",IVORY)
	box.add_child(contrast)
	contrast.position=Vector2(17,34)
	contrast.size=Vector2(176,28)
	contrast.min_value=80
	contrast.max_value=120
	contrast.step=5
	contrast.tick_count=9
	contrast.value=100
	contrast.value_changed.connect(_refresh_contrast)
	backdrop.resized.connect(_layout)
	_layout()

func _layout():
	var rect:=backdrop.size
	var s:=minf(1.13,minf((rect.y-84.)/666.,rect.x/1150.))
	panel.position=Vector2(rect.x*.075,(rect.y-666*s)*.5)
	panel.scale=Vector2.ONE*s

func _time_text(value:int)->String:
	var d:=Time.get_datetime_dict_from_unix_time(value+Time.get_time_zone_from_system().bias*60)
	return "%02d.%02d.   %02d:%02d"%[d.day,d.month,d.hour,d.minute]

func open(in_game:bool,a:int,b:int,c:=0):
	paused=in_game
	manual_time=a
	dawn_time=b
	recovery_time=c
	picture.visible=not paused
	confirm=""
	visible=true
	_layout()
	_refresh()

func _refresh_contrast(value:float):
	contrast_label.text=tr("Kontrast")+"     %d %%"%int(value)

func _refresh():
	_refresh_contrast(contrast.value)
	language_button.text="English  →  Deutsch" if TranslationServer.get_locale()=="en" else "Deutsch  →  English"
	for b in actions: b.hide()
	title.text="PAUSE" if paused else "LAST COLONY"
	subtitle.text="Dein Lager wartet. Mit F erreichst du die Menschen in den Nachbardörfern." if paused else "Acht Menschen und ein Zelt. Am Funkgerät meldet sich eine Stimme aus dem Tal. Übersteht gemeinsam die siebte Welle an Tag 15."
	if morning:
		subtitle.text="Die Zeit steht still. Hier kannst du speichern oder zum letzten Morgen zurückkehren." if paused and dawn_time else ("Die Zeit steht still. Dein Lager wartet auf dich." if paused else "Acht Menschen teilen sich ein Zelt. Das Essen reicht für zwei Mahlzeiten. Was kommt morgen auf den Tisch?")
	var rows:=[]
	if confirm!="":
		subtitle.text="Ungespeicherte Fortschritte gehen verloren. Möchtest du fortfahren?"
		rows=[["cancel","Zurück"],[confirm,"Spiel beenden" if confirm=="quit" else "Laden und aktuellen Stand verlassen"]]
	else:
		if paused: rows=[["resume","Weiterspielen"],["save","Spiel speichern      ·      F5"]]
		else: rows=[["start","Neues Lager gründen"],["assisted","Mit Starthilfe    ·    Nachschub bis Tag 6"]]
		if recovery_time: rows.append(["recovery","Zwischenstand      ·      "+_time_text(recovery_time)])
		if manual_time: rows.append(["load","Spielstand laden      ·      "+_time_text(manual_time)])
		if dawn_time: rows.append(["dawn","Morgensicherung      ·      "+_time_text(dawn_time)])
		rows.append(["quit","Spiel beenden"])
	for i in rows.size():
		var b:Button=actions[i]
		b.text=rows[i][1]
		if morning:
			var key:String=rows[i][0]
			if not symbols.has(key): symbols[key]=DawnTitle.mark(key)
			b.icon=symbols[key]
		b.set_meta("action",rows[i][0])
		b.show()
	hint.text="Esc   Fortsetzen      ·      F11   Vollbild\nIm Spiel     F3   Grafik      ·      F4   Klangmischung" if paused else "Die Starthilfe liefert Holz und Nahrung.\nDein Lager wird ab dem zweiten Morgen automatisch gesichert."
	if not paused: hint.text="Alle 30 Sekunden entsteht ein Zwischenstand.\nDie Morgensicherung folgt ab dem zweiten Tag."
	actions[0].grab_focus()

func back():
	if confirm!="":
		confirm=""
		_refresh()
	elif paused: choice.emit("resume")

func _press(i:int):
	var key:String=actions[i].get_meta("action")
	if key=="cancel":
		back()
		return
	if paused and key in ["load","dawn","recovery","quit"] and confirm=="":
		confirm=key
		_refresh()
		return
	choice.emit(key)
