extends SceneTree
## V7. Use a real garden, then isolate the two shortage presentations.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const View=preload("res://play_hud.gd")
const Desk=preload("res://headquarters.gd")
const Dispatch=preload("res://delivery_ui.gd")
var commands:=[]
var visits:=[]
var checks:=0
var failed:=0
var english:Translation

func _init():
	_run.call_deferred()

func _check(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("STAFF HUD ",label)

func _tap(button:Button):
	var where:=button.get_global_rect().get_center()
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=where
		click.global_position=where
		click.pressed=down
		root.push_input(click,true)

func _fits(label:Label):
	var text:=label.tr(label.text)
	var font:=label.get_theme_font("font")
	var pt:=label.get_theme_font_size("font_size")
	_check(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x<=label.size.x+1.,"too wide "+text)

func _run():
	var cfg:=Config.next_valley()
	var sim:=Sim.new()
	if cfg.is_empty() or not sim.initialize(731,cfg):
		printerr("STAFF HUD initialization failed")
		quit(1)
		return
	var hud:=View.new()
	root.add_child(hud)
	hud.setup(cfg.catalog,cfg)
	hud.order.connect(func(cmd): commands.append(cmd))
	hud.action.connect(func(evt): visits.append(evt))
	var site_ui:={"selected_building":1}
	_check(sim.enqueue_command(0,1,{"type":"build","kind":"garden","x":0,"z":9}),"build")
	sim.step_tick()
	var state:=sim.read_snapshot()
	hud.sync(state,site_ui)
	_check(not hud._staff_switch.visible,"no switch while building")
	for i in 1200:
		sim.step_tick()
		if sim.staffing.notice_site==1: break
	state=sim.read_snapshot()
	var worker:int=state.buildings[1].get("auto_person",-1)
	if worker<0:
		printerr("STAFF HUD first garden has no automatic worker")
		quit(1)
		return
	_check(state.staff_notice_site==1,"notice for garden")
	var name:String=state.people[worker].name
	var desk:=Desk.new()
	root.add_child(desk)
	desk.setup(cfg)
	desk.locate.connect(func(person,site): visits.append([person,site]))
	var dispatch:=Dispatch.new()
	root.add_child(dispatch)
	dispatch.setup(null)
	dispatch.locate.connect(func(person,site): visits.append([person,site]))
	var before:=sim.export_state()
	for locale in ["de","en"]:
		if locale=="en":
			english=preload("res://i18n/english.gd").new()
			TranslationServer.add_translation(english)
		TranslationServer.set_locale(locale)
		for size in [Vector2(1024,768),Vector2(1280,720),Vector2(1920,1080)]:
			hud._root.set_anchors_preset(Control.PRESET_TOP_LEFT)
			hud._root.size=size
			hud._layout()
			hud.sync(state,site_ui)
			hud.show_notice(state)
			await process_frame
			_check(hud._staff_card.is_visible_in_tree() and hud._staff_switch.visible,"assigned")
			_check(hud._staff_detail.text.contains(name) and hud._crew_bio.text.contains(name),"same worker")
			for label in [hud._staff_site,hud._staff_detail,hud._staff_action,hud._staff_mode,hud._duty]: _fits(label)
			if locale=="en":
				_check(hud.tr(hud._staff_detail.text)==name+" · Auto-assigned","translated worker")
				_check(hud.tr(state.message).ends_with("assigned automatically."),"assignment translation")
			else:
				_check(hud.tr(hud._staff_detail.text)==name+" · Automatisch","German worker")
			_check(not hud._staff_switch.get_global_rect().intersects(hud._crew_bio.get_global_rect()),"names clear")
			_check(hud.blocks_world_at(hud._buttons.staff_jump.get_global_rect().get_center()),"notice blocks click")
			_tap(hud._buttons.staff_jump)
			_check(visits.pop_back()=="inspect_1" and not hud._tip.visible,"staff shortcut")
			hud.toast("Pause")
			_check(not hud._staff_card.visible and hud._tip_label.visible,"normal notice")
		_waiting(desk,dispatch,hud,state)
	_check(sim.export_state()==before,"UI does not assign people directly")
	# Reset to the real viewport before tapping an inspector on the right.
	hud._root.size=root.get_visible_rect().size
	hud._layout()
	hud.sync(state,site_ui)
	await process_frame
	_tap(hud._buttons["place"+str(worker)])
	_check(commands.size()==1 and commands[0]=={"type":"station","site":1,"person":worker},"release")
	if commands.is_empty():
		TranslationServer.remove_translation(english)
		quit(1)
		return
	_check(sim.enqueue_command(state.tick,2,commands.pop_front()),"release command")
	sim.step_tick()
	state=sim.read_snapshot()
	hud.sync(state,site_ui)
	_check(not hud._auto_staff and hud._crew_bio.text=="Stelle freigehalten","release disables automation")
	await process_frame
	_tap(hud._staff_switch)
	_check(commands.size()==1 and commands[0]=={"type":"auto_staff","site":1,"enabled":true},"restore")
	if not commands.is_empty():
		_check(sim.enqueue_command(state.tick,3,commands.pop_front()),"restore command")
		sim.step_tick()
		state=sim.read_snapshot()
		hud.sync(state,site_ui)
		_check(hud._auto_staff,"restored")
		var current:int=state.buildings[1].auto_person
		var next:=0 if current!=0 else 1
		_check(current>=0 and hud._hints["place"+str(next)][0].contains(state.people[current].name),"replacement preview")
		_tap(hud._buttons["place"+str(next)])
		if not commands.is_empty():
			_check(sim.enqueue_command(state.tick,4,commands.pop_front()),"replace command")
			sim.step_tick()
			state=sim.read_snapshot()
			hud.sync(state,site_ui)
			_check(not hud._auto_staff and state.buildings[1].workers==[next],"replace in one click")
		else: _check(false,"missing replacement request")
	hud.sync(state,{"selected_building":0})
	_check(not hud._staff_switch.visible and hud._crew_bio.size.x>250,"housing")
	hud.sync(state,{"selected_person":worker})
	_check(not hud._staff_switch.visible and hud._crew_bio.size.x>250,"person")
	hud.queue_free()
	desk.queue_free()
	dispatch.queue_free()
	await process_frame
	TranslationServer.remove_translation(english)
	print("V7 STAFF HUD ",checks," checks, ",failed," failed")
	quit(1 if failed>0 else 0)

func _waiting(desk,dispatch,hud,s:Dictionary):
	var waiting:=s.duplicate(true)
	var garden:Dictionary=waiting.buildings[1]
	garden.workers=[]
	garden.auto_person=-1
	garden.staff_waiting=true
	waiting.message="Gemüsegarten · Arbeitskraft fehlt."
	hud.sync(waiting,{"selected_building":1})
	hud.show_notice(waiting)
	_check(hud._staff_card.visible and hud._staff_detail.text=="Arbeitskraft fehlt","waiting")
	_fits(hud._staff_detail)
	_fits(hud._duty)
	if TranslationServer.get_locale().begins_with("en"):
		_check(hud.tr(waiting.message).ends_with("Worker needed."),"waiting translation")
	for kind in ["garden","lab"]:
		garden.kind=kind
		desk.open(waiting)
		_check(desk._ledger.warnings.size()==1,"one opening "+kind)
		desk._next_issue()
		desk._buttons.issue.pressed.emit()
		_check(visits.pop_back()==[-1,1],"open inspector "+kind)
		desk.close()
		dispatch.open(waiting)
		_check(dispatch._warnings.size()==1,"one delivery alert "+kind)
		for control in dispatch._view.get_children():
			if control is Button and control.visible and control.position==Vector2(28,488):
				control.pressed.emit()
				break
		_check(visits.pop_back()==[-1,1],"open from deliveries "+kind)
		dispatch.close()
	hud.sync(s,{"selected_building":1})
	_check(not hud._tip.visible,"no stale warning")
