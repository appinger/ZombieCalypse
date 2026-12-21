extends SceneTree
## Opening choices and contextual controls, including pointer events and live day gates.
const HUD=preload("res://play_hud.gd")
const Sim=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
var hud
var clicks:=[]
var failures:=0
var checks:=0
var ui:={"speed":1,"kind":"","time":"08:00","selected_building":-1,"selected_person":-1}

func _init():
	_run.call_deferred()

func _check(condition:bool,why:String):
	checks+=1
	if condition: return
	failures+=1
	printerr("DAWN HUD FAIL ",TranslationServer.get_locale()," ",root.size," ",why)

func _tap(button:Button):
	_check(button.is_visible_in_tree(),"hidden "+button.name)
	var pos:=button.get_global_rect().get_center()
	_check(hud.blocks_world_at(pos),"click-through "+button.name)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=pos
		event.global_position=pos
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)

func _fit():
	var d=hud._morning
	var visible:=[]
	var area:=Rect2(Vector2.ZERO,hud._root.size).grow(1.)
	for panel in [d._story,d._row,d._pause,hud._camp_bar,hud._brand,hud._resources,hud._speed,hud._orders,hud._squad,hud._event_card,hud._inspector]:
		if not panel.is_visible_in_tree(): continue
		var rect:Rect2=panel.get_global_rect()
		_check(area.encloses(rect),"panel outside "+str(rect))
		for other in visible: _check(not rect.intersects(other),"overlap %s / %s"%[rect,other])
		visible.append(rect)
		if panel==hud._inspector: continue
		for label in panel.find_children("*","Label",true,false):
			if not label.is_visible_in_tree() or label.autowrap_mode!=TextServer.AUTOWRAP_OFF: continue
			var txt:String=label.tr(label.text)
			var width:float=label.get_theme_font("font").get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
			_check(width<=label.size.x+1.,"width %s / %d requires %d"%[txt,label.size.x,width])

func _scenario(moments:Array):
	var opening:Dictionary=moments[0]
	hud._morning._last_tick=-1
	hud._morning._dismissed=false
	hud.sync(opening,ui)
	await process_frame
	var d=hud._morning
	var b:Dictionary=hud._buttons
	_check(d._story.visible and not hud._orders.visible and not hud._dock.visible,"one opening prompt")
	_check(not b.radio.is_visible_in_tree() and not hud._event_card.visible and not b.research.visible,"early gates")
	_check(b.risk.is_visible_in_tree() and not hud._wave.visible,"compact risk")
	_check(d._intro.get_line_count()<=2 and "4 Holz" in d._intro.text,"dynamic price")
	_check(hud._hints.people==["8 Bewohner  ·  8 Betten","Freie Arbeitskräfte  ·  6 wach und ohne feste Stelle"],"population, beds and free workers")
	_fit()
	_tap(b.dawn_pause)
	_check(clicks.pop_back()==0,"pause")
	ui.speed=0
	hud.sync(opening,ui)
	_fit()
	_tap(b.dawn_pause)
	_check(clicks.pop_back()==1,"resume")
	ui.speed=1
	hud.sync(opening,ui)
	_tap(b.dawn_help)
	_check(hud._key_map.visible and not d._story.visible,"open controls")
	_check(hud._help_channels.text=="Tor" and b.audio.is_visible_in_tree(),"audio and early controls")
	_tap(b.audio)
	_check(clicks.pop_back()=="audio" and not hud._key_map.visible,"audio settings")
	_tap(b.dawn_help)
	_check(hud.dismiss_help() and d._story.visible,"return to choice")
	var garden:bool=root.size.x in [1024,1440]
	_tap(b.dawn_garden if garden else b.dawn_truck)
	_check(clicks.pop_back()==("garden" if garden else "first_truck") and clicks.is_empty(),"exact opening action")
	_check(not d._story.visible and b.dawn_tent.is_visible_in_tree(),"dismiss choice")
	_tap(b.dawn_tent)
	_check(clicks.pop_back()=="headquarters","tent")
	_tap(b.dawn_build)
	_check(hud._dock.visible and not d._row.visible,"open building menu")
	hud._hide_catalog()
	_check(not hud._dock.visible and d._row.visible,"close building menu")
	ui.kind="garden"
	hud.sync(opening,ui)
	_check(not d._story.visible and hud._dock.visible and hud._risk_clock.is_visible_in_tree(),"placement and projected risk")
	ui.kind=""
	ui.selected_person=1
	hud.sync(opening,ui)
	_check(hud._inspector.visible and not hud._dock.visible,"manual assignment")
	_fit()
	_tap(b.dawn_build)
	_check(hud._dock.visible and not hud._inspector.visible,"open plans from inspector")
	hud._hide_catalog()
	_check(hud._inspector.visible,"restore inspector")
	ui.selected_person=-1
	hud.sync(moments[1],ui)
	_check(not b.radio.is_visible_in_tree() and not b.research.visible and not d._story.visible,"completed garden before radio")
	var harvest:Dictionary=moments[1].duplicate(true)
	harvest.staff_notice_site=1
	hud.show_notice(harvest)
	var worker:int=harvest.buildings[1].auto_person
	_check(worker>=0 and hud._staff_detail.text=="%s übernimmt die Ernte"%harvest.people[worker].name,"actual harvest worker")
	hud.clear_reward()
	_fit()
	hud.sync(moments[2],ui)
	_check(b.radio.is_visible_in_tree() and b.dawn_lab.is_visible_in_tree() and not hud._event_card.visible,"second morning")
	_tap(b.dawn_lab)
	_check(clicks.pop_back()=="research","research")
	_fit()
	hud.sync(moments[3],ui)
	_check(hud._event_card.visible and not d._story.visible,"third morning")
	_fit()
	var missing:Dictionary=moments[2].duplicate(true)
	missing.buildings.pop_back()
	missing.research.unlocked=false
	hud.sync(missing,ui)
	_check(not b.research.visible and not b.dawn_lab.is_visible_in_tree(),"no garden, no lab")

func _run():
	var cfg:=Data.dawn()
	var sim:=Sim.new()
	if cfg.is_empty() or not sim.initialize(731,cfg):
		printerr("DAWN HUD FAIL cannot initialize")
		quit(1)
		return
	var moments:=[sim.read_snapshot()]
	_check(sim.enqueue_command(0,1,{"type":"build","kind":"garden","x":0,"z":9}),"garden command")
	for i in 13800:
		sim.step_tick()
		if i+1 in [6599,6600,13800]: moments.append(sim.read_snapshot())
	_check(moments[1].buildings.size()==2 and moments[1].buildings[1].ready,"completed garden")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	hud=HUD.new()
	root.add_child(hud)
	hud.setup(moments[0].catalog,cfg)
	hud.build_selected.connect(func(key):clicks.append(key))
	hud.action.connect(func(key):clicks.append(key))
	hud.speed_selected.connect(func(key):clicks.append(key))
	var english=preload("res://i18n/english.gd").new()
	for locale in ["de","en"]:
		if locale=="en": TranslationServer.add_translation(english)
		TranslationServer.set_locale(locale)
		for dims in [Vector2i(1024,768),Vector2i(1280,720),Vector2i(1440,900),Vector2i(1920,1080)]:
			root.size=dims
			await process_frame
			await _scenario(moments)
	hud.queue_free()
	await process_frame
	await process_frame
	TranslationServer.remove_translation(english)
	print("DAWN HUD ",checks," checks, ",failures," failures")
	quit(1 if failures>0 else 0)
