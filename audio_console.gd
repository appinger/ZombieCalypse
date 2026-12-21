extends CanvasLayer
## Independent audio preferences, above the game HUD. No state in the simulation.
const LABELS := {"music":"Musik", "world":"Landschaft", "weather":"Wind und Regen", "people":"Stimmen und Schritte",
	"machines":"Handwerk und Maschinen", "ui":"Bedienung", "alerts":"Warnsignale"}
const INK:=Color("152627")
const AMBER:=Color("ffc47a")
const PALE:=Color("f0f3ed")
const MUTED:=Color("b1c6c1")
const GREEN:=Color("82d5b5")
var _sound
var _shield:=ColorRect.new()
var _card:=Panel.new()
var _quiet:=Button.new()
var _mute:=Button.new()
var _sliders:={}
var _readings:={}
var _songs:OptionButton
var _now:Label

func _style(bg:Color,curve:int,edge:=Color.TRANSPARENT)->StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=bg
	style.set_corner_radius_all(curve)
	if edge.a>0.:
		style.set_border_width_all(1)
		style.border_color=edge
	return style

func _put(control:Control,x:float,y:float,w:float,h:float):
	_card.add_child(control)
	control.position=Vector2(x,y)
	control.size=Vector2(w,h)

func _label(words:String,x:float,y:float,w:float,h:float,size:int,color:Color)->Label:
	var label:=Label.new()
	label.text=words
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_put(label,x,y,w,h)
	return label

func _action(button:Button,words:String,x:float,y:float,w:float,handler:Callable):
	button.text=words
	button.add_theme_font_size_override("font_size",14)
	button.add_theme_stylebox_override("normal",_style(Color("253b3c"),6,Color("3a5452")))
	button.add_theme_stylebox_override("hover",_style(Color("335150"),6,AMBER))
	button.add_theme_stylebox_override("pressed",_style(Color("111e20"),6,GREEN))
	button.add_theme_color_override("font_color",PALE)
	button.add_theme_color_override("font_hover_color",AMBER)
	button.pressed.connect(handler)
	_put(button,x,y,w,35)

func setup(sound):
	_sound=sound
	layer=96
	visible=false
	add_child(_shield)
	_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shield.color=Color("050e1266")
	_shield.gui_input.connect(_dismiss)
	_shield.add_child(_card)
	_card.size=Vector2(556,554 if sound.score.album else 482)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	var frame:=_style(INK,14,Color("53706b"))
	frame.shadow_size=20
	frame.shadow_color=Color("00000055")
	_card.add_theme_stylebox_override("panel",frame)
	_card.mouse_filter=Control.MOUSE_FILTER_STOP
	_label("LASTCOLONY    /    F4",26,16,236,21,12,AMBER)
	_label("Klangmischung",25,38,371,40,26,PALE)
	_action(Button.new(),"Schließen",416,26,114,hide)
	var row:=0
	for key in LABELS:
		var y:=84+row*36
		_label(LABELS[key],26,y,192,32,14,PALE)
		var bar:=HSlider.new()
		bar.min_value=0.
		bar.max_value=100.
		bar.step=1.
		bar.value=roundf(_sound.levels[key]*100.)
		bar.tooltip_text="Adaptive Musik · Regler ganz nach links zum Ausschalten" if key=="music" else LABELS[key]
		var empty:=_style(Color("0b191c"),3)
		empty.content_margin_top=3.
		empty.content_margin_bottom=3.
		bar.add_theme_stylebox_override("slider",empty)
		for state in ["grabber_area","grabber_area_highlight"]:
			bar.add_theme_stylebox_override(state,_style(GREEN if state=="grabber_area" else AMBER,3))
		bar.value_changed.connect(_change.bind(key))
		bar.drag_ended.connect(_preview.bind(key))
		_put(bar,222,y,245,32)
		_sliders[key]=bar
		var reading:=_label("%d %%"%bar.value,469,y,61,32,14,GREEN)
		reading.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		_readings[key]=reading
		row+=1
	_action(_quiet,"Leisemodus",26,344,248,_toggle_quiet)
	_action(_mute,"Ton",282,344,248,_toggle_mute)
	_label("Der Leisemodus verringert plötzliche Lautstärkesprünge.",26,382,506,30,14,MUTED)
	_label("M   Ton     ·     J   Leisemodus",26,424,285,32,14,MUTED)
	_action(Button.new(),"Zurücksetzen",359,422,171,_reset)
	if sound.score.album:
		_songs=OptionButton.new()
		_songs.add_item("Automatisch")
		for title in sound.score.airwaves.TITLES: _songs.add_item(title)
		_songs.add_theme_font_size_override("font_size",15)
		_songs.item_selected.connect(_song_selected)
		_songs.select(sound.score.airwaves.choice+1)
		_put(_songs,281,479,249,42)
		_label("SPIELMUSIK",26,470,235,20,12,AMBER)
		_now=_label("",26,490,248,33,18,PALE)
	visibility_changed.connect(_on_visible)
	refresh()

func _song_selected(index:int):
	_sound.score.airwaves.choice=index-1
	_sound.save_preferences()
	refresh()

func sync_levels():
	if _songs: _songs.select(_sound.score.airwaves.choice+1)
	for key in _sliders:
		var gain:=roundf(_sound.levels[key]*100.)
		_sliders[key].set_value_no_signal(gain)
		_readings[key].text="Aus" if gain==0. else "%d %%"%gain
	refresh()

func _on_visible():
	if not visible and is_inside_tree(): _sound.save_preferences()

func _dismiss(event:InputEvent):
	if event is InputEventMouseButton and event.pressed:
		_shield.accept_event()
		hide()

func refresh():
	if _songs:
		var player=_sound.score.airwaves
		var song:int=player.current if player.current>=0 else player.choice
		_now.text="Aus" if _sound.muted or _sound.levels.music<=0. else (player.TITLES[song] if song>=0 else "Automatisch")
	_quiet.text="Leisemodus   ·   "+("An" if _sound.night_mode else "Aus")
	_mute.text="Ton   ·   "+("Aus" if _sound.muted else "An")

func _change(value:float,key:String):
	_sound.levels[key]=value*.01
	_readings[key].text="Aus" if value==0. else "%d %%"%value

func _preview(_changed:bool,key:String):
	if _changed: _sound.save_preferences()
	if key=="ui": _sound.ui("select")

func _toggle_quiet():
	_sound.night_mode=not _sound.night_mode
	_sound.save_preferences()
	_sound.ui("select")
	refresh()

func _toggle_mute():
	_sound.muted=not _sound.muted
	_sound.reset()
	_sound.save_preferences()
	refresh()

func _reset():
	_sound.reset_preferences()
	_sound.ui("plan")
