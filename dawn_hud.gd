extends Node
## A small command row keeps the construction catalog one click away.
## All unlocks and material values come from the live snapshot.
var h
var catalog_open:=false
var _story:Panel
var _intro:Label
var _row:Panel
var _pause:Panel
var _pause_label:Label
var _day:Label
var _dismissed:=false
var _garden_ready:=false
var _radio_ready:=false
var _morning:=true
var _late:=false
var _unsafe:=false
var _last:=[]
var _last_row:=[]
var _last_tick:=-1
var _paused:=false
var _selection:=[]
var _goal_allowed:=false
var flight:=preload("res://airmail_card.gd").new()

# A brass hairline catches the light on the upper edge of the inset plate.
# The content is still made of regular Godot controls, including hit tests.
class Plate extends Control:
	func _draw():
		if size.x<20 or size.y<20: return
		var inner:=Rect2(Vector2(4,4),size-Vector2(8,8))
		var ink:=StyleBoxFlat.new()
		ink.set_corner_radius_all(4)
		ink.bg_color=Color("202f30")
		ink.border_color=Color("a286555f")
		ink.set_border_width_all(1)
		draw_style_box(ink,inner)
		var points:=PackedVector2Array([Vector2(6,7),Vector2(size.x-6,7),size-Vector2(6,7),Vector2(6,size.y-7)])
		draw_polygon(points,PackedColorArray([Color("81a39d27"),Color("81a39d08"),Color("030d0e58"),Color("030d0e0e")]))
		draw_line(Vector2(12,1),Vector2(size.x-12,1),Color("ffde9557"))
		for y in [6.,size.y-6.]:
			for x in [6.,size.x-6.]:
				draw_circle(Vector2(x,y),2.,Color("161d1b"))
				draw_circle(Vector2(x,y-.5),1.2,Color("c2a773"))

func _plate(panel:Panel):
	var frame:StyleBoxFlat=h._skin(Color("101d1ef7"),7,Color("94774e"),true)
	frame.shadow_color=Color("03090ac7")
	frame.shadow_size=8
	frame.shadow_offset=Vector2(0,4)
	panel.add_theme_stylebox_override("panel",frame)
	var glow:=Plate.new()
	panel.add_child(glow)
	panel.move_child(glow,0)
	glow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _key(button:Button,brass:=false):
	h._art.skin_button(button,brass)

func setup(view):
	h=view
	for panel in [h._brand,h._resources,h._speed,h._camp_bar,h._squad,h._inspector,h._tip,h._hint,h._event_card,h._key_map,h._trade]:
		_plate(panel)
	# Reuse the stock meters and all existing pause/speed controls.
	for child in h._brand.get_children():
		if child is Label and child!=h._clock or child is ColorRect: child.hide()
	h._day_icon.position=Vector2(13,10)
	h._day_icon.size=Vector2(52,52)
	_day=h._label(h._brand,"",74,9,153,20,12,h.ACCENT,true)
	_day.add_theme_font_override("font",h._tracking)
	h._clock.position=Vector2(73,26)
	h._clock.size=Vector2(141,35)
	h._clock.add_theme_font_size_override("font_size",26)
	for id in ["wood","food","people"]:
		var button:Button=h._buttons[id]
		for child in button.get_children():
			if child is Label and child!=h._stats[id].label and child!=h._available_workers:
				child.add_theme_color_override("font_color",h.ACCENT)
				child.add_theme_font_size_override("font_size",13)
				child.add_theme_font_override("font",h._tracking)
				child.text={"wood":"HOLZ","food":"NAHRUNG","people":"BEWOHNER"}[id]
	for key in ["staff_jump","auto_staff","save","load","upgrade","extra","restart","delivery","night","help","close_help","audio","confirm_restart","cancel_restart"]:
		if key in h._buttons: _key(h._buttons[key])
	# Audio remains mouse-accessible from the help menu on the first morning.
	h._buttons.audio.reparent(h._key_map,false)
	var left:=20
	for key in ["save","load","audio"]:
		var button:Button=h._buttons[key]
		button.position=Vector2(left,h._buttons.save.position.y)
		button.size=Vector2(80 if key=="audio" else 136,42)
		for child in button.get_children():
			if child is Label: child.size=button.size
		left+=int(button.size.x)+8
	_pause=h._panel(178,72)
	_plate(_pause)
	var pause:Button=h._button(_pause,"dawn_pause",9,13,106,46,_toggle_pause)
	_key(pause)
	_pause_label=h._label(pause,"Ⅱ  Pause",0,0,106,46,16,h.PALE,true,true)
	var help:Button=h._button(_pause,"dawn_help",122,13,47,46,h._help,"Steuerung","Tasten und Mausbefehle anzeigen.")
	_key(help)
	h._label(help,"?",0,0,47,46,20,h.PALE,true,true)
	_build_story()
	_build_row()
	flight.setup(self)
	workspace()

func _build_story():
	_story=h._panel(706,136)
	_plate(_story)
	var frame:Panel=h._box(Panel.new(),_story,24,24,88,88)
	var medal:StyleBoxFlat=h._skin(Color("172624"),44,Color("b39458"),true)
	medal.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel",medal)
	h._icon(frame,"1",4,4,80)
	var title:Label=h._label(_story,"MARA  ·  VERSORGUNG",129,17,326,20,12,h.ACCENT,true)
	title.add_theme_font_override("font",h._tracking)
	var question:Label=h._label(_story,"Was essen wir morgen?",128,37,335,35,23,h.PALE,true)
	var serif:=SystemFont.new()
	serif.font_names=PackedStringArray(["Georgia","Constantia","Cambria","DejaVu Serif"])
	question.add_theme_font_override("font",serif)
	_intro=h._label(_story,"",129,73,338,47,15,h.PALE)
	_intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_intro.max_lines_visible=2
	var plan:Button=h._button(_story,"dawn_garden",473,24,208,47,_plan)
	_key(plan,true)
	h._label(plan,"Garten planen",15,0,146,47,16,Color("2e1f10"),true,true)
	var k:Panel=h._box(Panel.new(),plan,163,10,26,25)
	k.add_theme_stylebox_override("panel",h._skin(Color("39250d20"),4,Color("4b2d1366")))
	h._label(k,"3",0,-1,26,25,15,Color("392711"),true,true)
	var car:Button=h._button(_story,"dawn_truck",473,76,208,42,_truck)
	car.add_theme_stylebox_override("normal",h._skin(Color.TRANSPARENT,3))
	h._label(car,"Erst den Wagen prüfen",0,0,208,42,15,h.ACCENT,true,true)

func _build_row():
	_row=h._panel(404,72)
	_plate(_row)
	# Keep commands and their hotkeys in the same order as the outpost grows.
	var build:Button=h._button(_row,"dawn_build",0,0,140,51,toggle_catalog.bind(true))
	_key(build)
	h._icon(build,"build",8,5,40)
	h._label(build,"Bauen",51,0,81,51,17,h.ACCENT,true,true)
	var hub:Button=h._button(_row,"dawn_tent",0,0,110,51,h.action.emit.bind("headquarters"))
	_key(hub)
	h._icon(hub,"tent",6,4,43)
	h._label(hub,"Zelt",49,0,54,51,16,h.PALE,true,true)
	var lab:Button=h._button(_row,"dawn_lab",0,0,157,51,h.action.emit.bind("research"))
	_key(lab)
	h._icon(lab,"research",7,7,37)
	h._label(lab,"V   Forschung",45,0,109,51,14,h.MINT,true,true)
	for key in ["trade","map","guards","radio"]:
		var choice:Button=h._buttons[key]
		choice.reparent(_row,false)
		choice.size.y=51
		_key(choice)
		for child in choice.get_children():
			if child is Control: child.position.y+=6.
	for key in ["cache","sound"]: h._buttons[key].hide()
	# The original next action now has its own one-line tab under the clock.
	h._buttons.goal.position=Vector2(6,6)
	h._orders.size.y=66.
	h._buttons.goal.add_theme_stylebox_override("normal",h._skin(Color("203938"),5,Color("839e877f")))
	h._orders.add_theme_stylebox_override("panel",h._skin(Color("152425f2"),6,Color("427c70"),true))

func _toggle_pause():
	h.speed_selected.emit(1 if _paused else 0)

func _plan():
	_dismissed=true
	workspace()
	h.build_selected.emit("garden")

func _truck():
	_dismissed=true
	workspace()
	h.action.emit("first_truck")

func toggle_catalog(show_it:bool):
	if show_it==catalog_open: return
	catalog_open=show_it
	_dismissed=true
	h._hover=""
	h._palette.reset_keyboard()
	h._refresh_hint()
	workspace()
	h._layout()

func workspace():
	if not is_instance_valid(_row): return
	var blocked:bool=h._key_map.visible or h._trade.visible or h._end.visible
	var quiet:bool=h._kind=="" and h._person<0 and h._building<0
	var current:=[h._kind,h._person,h._building]
	if not quiet:
		_dismissed=true
		if _selection!=current: catalog_open=false
	_selection=current
	h._dock.visible=not blocked and (catalog_open or h._kind!="")
	h._inspector.visible=not blocked and not h._dock.visible and (h._person>=0 or h._building>=0)
	_story.visible=not blocked and quiet and not _dismissed and not catalog_open and _morning
	_row.visible=not blocked and not h._dock.visible
	flight.panel.visible=not blocked and not h._dock.visible and not flight.phase.is_empty()
	h._orders.visible=not blocked and quiet and not _story.visible and not catalog_open and _goal_allowed and not flight.panel.visible
	_layout_row()

func _input(event:InputEvent):
	if not h.visible or not (_story.visible or catalog_open): return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and not h.blocks_world_at(event.position):
		if catalog_open:
			toggle_catalog(false)
		else:
			_dismissed=true
			workspace()

func _layout_row():
	if not _row.visible: return
	var choices:=["dawn_build"]
	if not _story.visible:
		choices.append("dawn_tent")
		choices.append("map")
		if _garden_ready or _late: choices.append("trade")
		if _late or _unsafe or h._person in [6,7]: choices.append("guards")
		if _radio_ready: choices.append("radio")
		if h._buttons.research.visible: choices.append("dawn_lab")
	if _last_row!=choices:
		_last_row=choices
		var x:=10
		for child in _row.get_children():
			if child is Button: child.hide()
		for key in choices:
			var btn:Button=h._buttons[key]
			btn.show()
			btn.position=Vector2(x,10)
			x+=int(btn.size.x)+7
		_row.size.x=x+3
	var width:float=h._root.size.x
	var height:float=h._root.size.y
	_row.scale=Vector2.ONE*minf(1.,(width-36.)/_row.size.x)
	_row.position=Vector2((width-_row.size.x*_row.scale.x)*.5,height-23.-_row.size.y*_row.scale.y).round()
	if _story.visible:
		_row.position=Vector2(20.,height-28.-_row.size.y)
		_story.scale=Vector2.ONE*minf(1.,(width-382.)/_story.size.x)
		_story.position=Vector2((width-_story.size.x*_story.scale.x)*.5,height-28.-_story.size.y*_story.scale.y).round()

func hint_y()->float:
	var limit:float=_story.position.y if _story.visible else _row.position.y
	return limit-h._hint.size.y*h._hint.scale.y-10.

func layout():
	if not is_instance_valid(_row): return
	_pause.position=Vector2(h._root.size.x-18-_pause.size.x,16)
	_layout_row()
	var top:float=h._brand.position.y+(h._brand.size.y+8.)*h._brand.scale.y
	if h._squad.visible:
		h._squad.position=Vector2(18,top).round()
		top+=(h._squad.size.y+8.)*h._squad.scale.y
	h._camp_bar.position=Vector2(18,top).round()
	h._orders.position=Vector2(18,top+h._camp_bar.size.y*h._camp_bar.scale.y+8.).round()
	flight.layout()
	if not h._dock.visible:
		var y:float=_row.position.y
		var start:float=h.YTOP+h.TOP*h._brand.scale.y+12.
		h._inspector.scale=Vector2.ONE*minf(1.,(y-start-14.)/h.LONG)
		h._inspector.position=Vector2(h._root.size.x-h.MARGIN-h.WIDTH*h._inspector.scale.x,y-h.LONG*h._inspector.scale.y-14).round()
		if h._inspector.visible and h._event_card: h._event_card.hide()

func _risk(expanded:bool,full:bool):
	for child in [h._wave,h._info,h._hp,h._supply]: child.visible=full
	var starts:int=h._rules.get("attention",{}).get("first_day",7)
	h._risk_title.size.x=116 if expanded else 126
	h._risk.position.x=125 if expanded else 136
	h._risk.size.x=88 if expanded else 77
	h._risk.add_theme_font_size_override("font_size",21 if expanded else 19)
	h._risk_title.text="Zusatzhorde" if expanded else "Horde ab Tag %d"%starts
	h._risk_title.add_theme_font_size_override("font_size",15 if expanded else 14)
	var face:=Color("412924") if expanded else Color("273432")
	h._buttons.risk.add_theme_stylebox_override("normal",h._skin(face,4,Color("9e553c") if expanded else Color.TRANSPARENT))
	h._risk.add_theme_color_override("font_color",Color("ffb28a") if expanded else h.ACCENT)
	h._buttons.risk.position.y=68. if full else 6.
	h._buttons.risk.size.y=81. if expanded else 39.
	for child in [h._risk_caption,h._risk_change,h._risk_clock,h._risk_group]: child.visible=expanded
	for item in h._buttons.risk.get_children():
		if item is ColorRect and item!=h._risk_growth: item.size.y=h._buttons.risk.size.y-4
	h._camp_bar.size.y=h._buttons.risk.position.y+h._buttons.risk.size.y+6.

func sync(s:Dictionary,ui:Dictionary):
	var now:int=s.tick
	if _last_tick>now: _dismissed=true
	_last_tick=now
	var available:bool=s.radio.get("unlocked",false)
	_garden_ready=s.buildings.any(func(b):return b.kind=="garden" and b.ready)
	var research:bool=available and _garden_ready and s.research.get("unlocked",true)
	h._buttons.research.visible=research
	h._buttons.lab_status.visible=research and s.research.current!=""
	var hour:=int(ui.get("time","08:00").left(2))
	var phase:="TAG %d  ·  NACHT" if ui.get("night",false) else "TAG %d  ·  MORGEN" if hour<12 else "TAG %d  ·  ABEND" if hour>=17 else "TAG %d  ·  MITTAG"
	_day.text=phase%s.day
	_paused=ui.get("speed",1)==0
	_pause_label.text="▶  Weiter" if _paused else "Ⅱ  Pause"
	_radio_ready=available
	_unsafe=s.threats>0 or h._alert.visible
	_late=s.day>=3
	_goal_allowed=h._goal_site>=0 or _unsafe or (_garden_ready and s.locks.get(h._target_kind,"")=="" and (research or h._target_kind not in ["lab","research"]))
	_morning=s.day==1 and not _unsafe and s.buildings.size()==1 and not s.caches[0].empty and now<1800
	if _morning:
		var item:Dictionary=h._catalog.garden
		_intro.text="Ein Garten kostet %d Holz und %d Nahrung. Danach bleiben %d Holz übrig."%[item.wood,item.food,maxi(0,int(s.wood)-int(item.wood))]
	var speed:bool=_garden_ready or s.day>1 or ui.get("speed",1)>1
	var full:bool=_unsafe or _late or s.integrity<s.max_integrity
	var expanded:bool=full or h._kind!="" or s.day>=7
	var squad:bool=_unsafe or h._person in [6,7] or not h._chosen.is_empty()
	var signature:=[_morning,_garden_ready,_late,_unsafe,_radio_ready,research,speed,full,expanded,squad,h._kind,h._person,h._building,_goal_allowed,h._key_map.visible,h._trade.visible,h._end.visible]
	flight.sync(s.get("airmail",{}))
	signature.append(flight.phase)
	if signature==_last: return
	_last=signature
	h._speed.visible=speed
	_pause.visible=not speed and s.outcome=="playing"
	h._help_hotkeys.text="V / T / F" if research else "T / F" if available else "T"
	h._help_channels.text="Forschung / Tor / Funk" if research else "Tor / Funk" if available else "Tor"
	h._squad.visible=squad
	_risk(expanded,full)
	workspace()
	h._layout()
