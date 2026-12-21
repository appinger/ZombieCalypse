extends SceneTree
## Exercise real buttons on a live V4 snapshot. Synthetic view models below
## cover the later inspectors without writing a slot or injecting commands.
const HUD=preload("res://play_hud.gd")
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
var hud:=HUD.new()
var signals:=[]
var failures:=0
var checks:=0
var ui:={"day":1,"time":"08:00","speed":1,"kind":"","night":false,"rain":false}
var render:=false
var inspected:={}

func _initialize():
	_run.call_deferred()

func _run():
	var defs:=Config.definitions()
	var sim:=Sim.new()
	if not sim.initialize(731,defs):
		push_error("Frontier fixture could not initialize")
		quit(1)
		return
	render="--render" in OS.get_cmdline_user_args()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	if render:
		var bg:=ColorRect.new()
		bg.color=Color("65705b")
		bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	var state:=sim.read_snapshot()
	var before:=sim.export_state()
	hud.setup(state.catalog,defs)
	hud.build_selected.connect(func(key):signals.append("build_"+key))
	hud.action.connect(func(key):signals.append(key))
	hud.order.connect(func(cmd):signals.append(cmd))
	hud.person_selected.connect(func(n):signals.append(n))
	for dims in [Vector2i(1440,900),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=dims
		await process_frame
		await process_frame
		ui.merge({"selected_person":-1,"selected_building":-1,"kind":"","speed":1},true)
		hud.sync(state,ui)
		_click("tab_Schnellbau")
		hud.toast("3   Gemüsegarten wählen   ·   Linksklick zum Bauen   ·   Leertaste für Pause")
		await _layout("start")
		_expect(hud._tip_label.get_line_count()<=2,"fully readable toast")
		_expect(hud._goal.text.contains("Garten"),"guided first task")
		_click("radio")
		_signal("radio")
		var incoming:Dictionary=state.duplicate(true)
		incoming.radio={"ready":3}
		hud.sync(incoming,ui)
		_expect(hud._radio_badge.visible and hud._radio_count.text=="3","radio counter")
		incoming.erase("radio")
		hud.sync(incoming,ui)
		_expect(not hud._radio_badge.visible,"legacy default without radio")
		hud.sync(state,ui)
		_scroll("garden",MOUSE_BUTTON_WHEEL_DOWN)
		_expect(hud._palette.active=="Lager","wheel to next category")
		_scroll("depot",MOUSE_BUTTON_WHEEL_UP)
		_expect(hud._palette.active=="Schnellbau","wheel to previous category")
		_expect(hud._palette.cards.garden.art.size.y>=100. if dims.y>810 else hud._palette.cards.garden.art.size.y<90.,"responsive card height")
		_click("goal")
		_signal("build_garden")
		_click("garden")
		_signal("build_garden")
		hud.catalog_key(KEY_RIGHT)
		hud.catalog_key(KEY_RIGHT)
		hud.catalog_key(KEY_ENTER)
		_signal("build_lumber")
		hud.catalog_key(KEY_UP)
		hud.catalog_key(KEY_ENTER)
		_signal("build_fence")
		_expect(hud.dismiss_help(),"Esc cancels keyboard palette")
		_click("tab_Schnellbau")
		_click("research")
		_signal("research")
		_click("audio")
		_signal("audio")
		_click("map")
		_signal("map")
		_click("tab_Lager")
		_click("tent")
		_signal("build_tent")
		_expect(hud._buttons.lab.visible,"lab plan")
		_click("tab_Industrie")
		await _layout("industry")
		_click("tab_Schutz")
		_click("gate")
		_signal("build_gate")
		_click("fence")
		_signal("build_fence")
		_click("palisade")
		_expect(signals.is_empty(),"research lock")
		_click("tab_Versorgung")
		_click("fishery")
		_signal("build_fishery")
		_click("tab_Schnellbau")
		for kind in hud._palette.cards:
			_expect(hud._palette.cards[kind].art.texture is AtlasTexture,"original art "+kind)
			hud._enter(kind)
			_expect(hud._palette.preview.visible,"hover "+kind)
			_expect(hud._palette.text.get_line_count()<=2,"short description "+kind)
			_expect(hud._palette.status.get_line_count()<=2,"status "+kind)
			hud._leave(kind)
		ui.kind="garden"
		ui.snapped=true
		ui.preview={"percent":27.27,"group":11}
		hud.sync(state,ui)
		_expect(hud._palette.practice.text.contains("Alt"),"snap override hint")
		ui.snapped=false
		hud.sync(state,ui)
		_expect(not hud._palette.practice.text.contains("Alt"),"free selection returned without a tick")
		_expect(hud._palette.exposure.text.contains("27,3"),"live risk")
		_expect(hud._palette.risk_after.size.x>hud._palette.risk_before.size.x,"extra risk highlighted")
		_expect(absf(hud._palette.risk_after.size.x-280*.2727)<.1,"risk meter proportional")
		await _layout("garden")
		_click("cancel_plan")
		_signal("cancel")
		ui.kind="fence"
		ui.line_text="12 Felder   ·   8 gebaut"
		hud.sync(state,ui)
		_expect(hud._palette.status.text==ui.line_text,"drag budget")
		await _layout("fence")
		ui.kind=""
		ui.line_text=""
		ui.selected_person=6
		ui.speed=0
		hud.sync(state,ui)
		await _layout("person")
		_expect(not hud._copy_button.is_visible_in_tree(),"no copying a person")
		_expect(not hud._buttons.who0.visible and hud._buttons.who7.visible,"guard list")
		_click("trade")
		await _layout("trade")
		_expect(not hud._dock.is_visible_in_tree() and not hud._inspector.visible,"economy replaces build tray")
		_expect(not hud._trade.get_global_rect().intersects(hud._orders.get_global_rect()),"trade keeps actions accessible")
		hud.catalog_key(KEY_DOWN)
		hud.catalog_key(KEY_ENTER)
		_expect(signals.is_empty(),"trade blocks keyboard palette")
		_click("plan_fishery")
		_signal("build_fishery")
		_expect(hud._dock.is_visible_in_tree(),"dock restored after economy")
		_click("help")
		_click("restart")
		_expect(signals.is_empty(),"restart confirmation")
		_click("cancel_restart")
		_expect(hud._buttons.restart.visible and signals.is_empty(),"safe restart cancellation")
		_click("restart")
		_click("close_help")
		_click("help")
		_click("restart")
		_expect(signals.is_empty(),"restart rearmed after cancel")
		await _layout("help")
		_click("confirm_restart")
		_signal("restart")
		ui.selected_building=1
		ui.selected_person=-1
		var fake:=state.duplicate(true)
		var site:Dictionary=fake.buildings[0].duplicate(true)
		site.merge({"kind":"tower","id":1,"beds":0,"w":6,"d":5,"workers":[],"present":0,"level":1,"lantern":false,"sight":0},true)
		fake.buildings.append(site)
		hud.sync(fake,ui)
		await _layout("tower")
		_click("copy")
		_signal("copy")
		_expect(not hud._copy_button.get_global_rect().intersects(hud._crew_type.get_global_rect()),"copy and stats separated")
		_click("lamp")
		_signal({"type":"lamp","site":1})
		site.lantern=true
		hud.sync(fake,ui)
		_click("lamp")
		_expect(signals.is_empty(),"no duplicate lamp")
		site.kind="lab"
		fake.research.current="Gegengewicht"
		fake.research.progress=0.56
		hud.sync(fake,ui)
		_click("map")
		_signal("map")
		_click("lab_status")
		_signal("research")
		_click("extra")
		_signal("research")
		site.kind="fishery"
		site.status="Bereit"
		site.paused=false
		hud.sync(fake,ui)
		_click("trade")
		_click("inspect_fishery")
		_signal("inspect_1")
		_click("trade")
		_click("plan_fishery")
		_signal("build_fishery")
		fake.risk.warning=23
		fake.risk.incoming=11
		hud.sync(fake,ui)
		_expect(hud._alert.visible and hud._alert_text.text.contains("23 s"),"random horde countdown")
		hud.toast("Benachrichtigung")
		_expect(hud._tip.visible and not hud._tip.get_global_rect().intersects(hud._alert.get_global_rect()),"notification below alert")
		_click("goal")
		_signal("guards")
		fake.risk.warning=0
		fake.wave.at=fake.tick+197
		hud.sync(fake,ui)
		_expect(hud._alert.visible and hud._alert_text.text.contains("10 s"),"scheduled wave countdown")
		fake.wave.at=fake.tick+800
		fake.integrity=10
		hud.sync(fake,ui)
		_expect(not hud._alert.visible,"cleared warning")
		_click("goal")
		_signal("inspect_0")
		fake.outcome="won"
		hud.sync(fake,ui)
		await _layout("won")
		_expect(hud.blocks_world_at(Vector2(400,200)),"end backdrop blocks orders")
		_click("end1")
		_signal("new")
		fake.outcome="lost"
		hud.sync(fake,ui)
		_click("end0")
		_signal("load")
	_expect(before==sim.export_state(),"UI never touched simulated state")
	_expect(inspected.is_empty(),"Clipped labels: "+str(inspected))
	print("play_catalog_review: ",checks," checks, ",failures," failures")
	quit(int(failures!=0))

func _signal(result):
	_expect(signals==[result],"wanted %s, got %s"%[str(result),str(signals)])
	signals.clear()

func _scroll(key:String,wheel:int):
	var event:=InputEventMouseButton.new()
	event.position=hud._buttons[key].get_global_rect().get_center()
	event.button_index=wheel
	event.pressed=true
	root.push_input(event,true)
	event.pressed=false
	root.push_input(event,true)

func _click(key:String):
	var button:Button=hud._buttons[key]
	_expect(button.is_visible_in_tree(),"visible "+key)
	var center:=button.get_global_rect().get_center()
	_expect(hud.blocks_world_at(center),"world shield "+key)
	var move:=InputEventMouseMotion.new()
	move.position=center
	root.push_input(move,true)
	for pressed in [true,false]:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=center
		click.pressed=pressed
		root.push_input(click,true)

func _layout(label:String):
	await process_frame
	var bounds:=Rect2(Vector2.ZERO,hud._root.size)
	for panel in hud._panels:
		if panel.visible: _expect(bounds.encloses(panel.get_global_rect()),"viewport "+label+" at "+str(panel.get_global_rect()))
	_expect(not hud._orders.get_global_rect().intersects(hud._dock.get_global_rect()),"orders vs dock")
	_expect(not hud._brand.get_global_rect().intersects(hud._resources.get_global_rect()),"clock vs stock")
	_expect(not hud._resources.get_global_rect().intersects(hud._speed.get_global_rect()),"stock vs speed")
	if hud._inspector.visible: _expect(not hud._inspector.get_global_rect().intersects(hud._dock.get_global_rect()),"inspector vs dock")
	for lbl in hud._root.find_children("*","Label",true,false):
		if not lbl.is_visible_in_tree() or lbl.autowrap_mode!=TextServer.AUTOWRAP_OFF or lbl.text.contains("\n"): continue
		var width:float=lbl.get_theme_font("font").get_string_size(lbl.text,HORIZONTAL_ALIGNMENT_LEFT,-1,lbl.get_theme_font_size("font_size")).x
		if width>lbl.size.x+1.: inspected[lbl.text]=ceili(width-lbl.size.x)
	if render and root.size.x==1440:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://catalog-"+label+".png")

func _expect(value:bool,what:String):
	checks+=1
	if not value:
		failures+=1
		push_error(what)
