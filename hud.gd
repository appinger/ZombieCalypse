extends CanvasLayer
var scene
var tabs := []
var options := []
const AMBER := Color("f6bb62")
const INK := Color("152026")
const PAPER := Color("f5eddb")
const SURFACE := Color("101b20ec")

func panel(color: Color,radius := 7) -> StyleBoxFlat:
	var flat := StyleBoxFlat.new()
	flat.bg_color=color
	flat.set_corner_radius_all(radius)
	flat.set_content_margin_all(10.)
	if color==SURFACE:
		flat.border_color=Color("fce2b72b")
		flat.set_border_width_all(1)
		flat.shadow_size=7
		flat.shadow_color=Color("00000044")
	return flat

func row(anchor: Vector2,offset: Vector2) -> HBoxContainer:
	var bg := PanelContainer.new()
	add_child(bg)
	bg.set_anchors_preset(Control.PRESET_CENTER_BOTTOM if anchor.y>0. else (Control.PRESET_TOP_RIGHT if anchor.x>0. else Control.PRESET_TOP_LEFT))
	bg.offset_left=offset.x
	bg.offset_right=offset.x
	bg.offset_top=offset.y
	bg.offset_bottom=offset.y
	bg.grow_horizontal=Control.GROW_DIRECTION_BEGIN if anchor.x==1. else (Control.GROW_DIRECTION_BOTH if anchor.x==.5 else Control.GROW_DIRECTION_END)
	bg.grow_vertical=Control.GROW_DIRECTION_BEGIN if anchor.y==1. else Control.GROW_DIRECTION_END
	var skin := panel(SURFACE,11)
	skin.set_content_margin_all(6.)
	bg.add_theme_stylebox_override("panel",skin)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",4)
	bg.add_child(line)
	return line

func caption(parent: Control,words: String,size: int,color: Color,bold := false):
	var label := Label.new()
	label.text=words
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",color)
	if bold:
		var variant := FontVariation.new()
		variant.base_font=ThemeDB.fallback_font
		variant.variation_embolden=.65
		label.add_theme_font_override("font",variant)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)

func tab(line: HBoxContainer,words: String,key: int) -> Button:
	var btn := Button.new()
	btn.text=words
	btn.focus_mode=Control.FOCUS_NONE
	btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size",15)
	btn.add_theme_stylebox_override("hover",panel(Color("455359")))
	btn.add_theme_stylebox_override("pressed",panel(AMBER))
	btn.add_theme_color_override("font_pressed_color",INK)
	btn.pressed.connect(scene.action.bind(key))
	line.add_child(btn)
	return btn

func setup(world):
	scene=world
	var brand := row(Vector2.ZERO,Vector2(24,22))
	caption(brand,"  VII ",24,AMBER,true)
	caption(brand," LASTCOLONY ",19,PAPER,true)
	caption(brand," /   3D    ",15,AMBER)
	var mode := row(Vector2(1,0),Vector2(-24,22))
	options.append(tab(mode,"  N    Nacht  ",KEY_N))
	options.append(tab(mode,"  R    Regen  ",KEY_R))
	options.append(tab(mode,"  Pause  ",KEY_SPACE))
	var views := row(Vector2(.5,1),Vector2(0,-59))
	var names := ["Übersicht","Zentrale","Lagerfeuer","Horde","Ufer","Bewohner","Infizierte"]
	for i in names.size():
		tabs.append(tab(views,"  %d    %s  "%[i+1,names[i]],KEY_1+i))
	var tip := row(Vector2(.5,1),Vector2(0,-15))
	tip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	caption(tip,"   WASD   Bewegen      •      Rechts ziehen   Drehen      •      Mausrad   Zoom      •      H   Menü ausblenden   ",14,Color("d4d8d6"))
	sync()

func style(btn: Button,selected: bool):
	btn.add_theme_stylebox_override("normal",panel(AMBER if selected else Color.TRANSPARENT))
	btn.add_theme_color_override("font_color",INK if selected else PAPER)

func sync():
	for i in tabs.size(): style(tabs[i],i==scene.shot)
	style(options[0],scene.dark)
	style(options[1],scene.wet)
	style(options[2],scene.paused)
	options[2].text="  Weiter  " if scene.paused else "  Pause  "
