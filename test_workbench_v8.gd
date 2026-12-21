extends SceneTree
## Exercise the presentation independently from a save slot. The tree always
## uses the live definitions, even when supplying alternate UI states.
const View=preload("res://research_ui.gd")
const Sim=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
var checks:=0
var failures:=0
var commands:=[]
var visits:=[]
var scouts:=[]
var pauses:=0
var ui
var visual:=false

func _init(): call_deferred("_test")

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		printerr("FAIL "+what)
		failures+=1

func capture(label:String):
	if not visual: return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.save_png("user://v8-lab-"+label+".png")==OK,"capture "+label)

func button(name:String):
	return ui._main.get_node_or_null(name)

func _tap(control:Control,snap:Dictionary):
	var p:=control.get_global_rect().get_center()
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.position=p
		event.global_position=p
		root.push_input(event,true)
		if down: ui.sync(snap)

func _space(control:Control):
	control.grab_focus()
	var before:=pauses
	var pending:=commands.size()
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=KEY_SPACE
		event.pressed=down
		root.push_input(event,true)
	check(pauses==before+1 and commands.size()==pending,"space toggles time even with confirmation focused")

func _test():
	visual=DisplayServer.get_name()!="headless" and "--images" in OS.get_cmdline_user_args()
	var cfg:=Data.dawn()
	var sim=Sim.new()
	if not sim.initialize(731,cfg):
		printerr("FAIL startup")
		quit(2)
		return
	var initial:Dictionary=sim.export_state()
	var snap:Dictionary=sim.read_snapshot()
	var en=preload("res://i18n/english.gd").new()
	ui=View.new()
	root.add_child(ui)
	ui.setup(8)
	ui.order.connect(func(cmd):commands.append(cmd))
	ui.locate.connect(func(cache):visits.append(cache))
	ui.locate_person.connect(func(person):scouts.append(person))
	ui.pause_requested.connect(func():pauses+=1)
	for locale in ["de","en"]:
		if locale=="en": TranslationServer.add_translation(en)
		TranslationServer.set_locale(locale)
		ui.open(snap)
		ui._pick("B2")
		await capture(locale+"-entry")
		if visual:
			check(root.get_visible_rect().encloses(ui._panel.get_global_rect()),"fits viewport")
			_tap(button("ProjectB4"),snap)
			check(ui._selection=="B4","project by mouse")
			_tap(button("BranchA"),snap)
			_tap(button("BranchB"),snap)
			check(ui._selection=="B4","remember last project")
		for id in snap.research.rows:
			ui._pick(id)
			check(button("Project"+id)!=null,"reachable "+id)
			check(ui._workshop.art.motif(id)!=null,"illustration "+id)
			check(ui._workshop.plate.active==id,"selected "+id)
			var data:Dictionary=snap.research.rows[id]
			check(data.needs.size()<=2 or data.cache<0,"requirements fit above book "+id)
			for label in ui._main.get_children():
				if not label is Label or label.text!=data.text: continue
				check(label.get_line_count()<=label.get_visible_line_count(),"full benefit "+locale+" "+id)
			if id in ["A5","B4","B5","V1","W4"]: await capture(locale+"-"+id)
		ui._pick("B4")
		check(button("NeedB2")!=null and button("NeedB3")!=null,"selectable alternatives")
		button("NeedB2").pressed.emit()
		check(ui._selection=="B2","follow a prerequisite")
		button("PinGoal").pressed.emit()
		ui._pick("V2")
		ui.close()
		ui.open(snap)
		check(ui._selection=="B2","reopen pinned")
		button("PinGoal").pressed.emit()
		check(button("Locate")!=null and button("Trade")!=null,"artifact choices")
		button("Trade").pressed.emit()
		check(button("PayTrade").disabled,"insufficient stock")
		ui.handle_key(KEY_ESCAPE)
		check(button("PayTrade")==null and ui.visible,"escape one level")
		button("Locate").pressed.emit()
		check(not ui.visible and visits.back()==snap.research.rows.B2.cache,"school link")
		ui.open(snap)
		var traveling:Dictionary=snap.duplicate(true)
		var cache:int=traveling.research.rows.B2.cache
		traveling.people[6].guard.cache=cache
		ui.sync(traveling)
		check(button("Trade")==null and button("ShowScout")!=null,"search in progress")
		traveling.people[6].guard.cache=-1
		traveling.people[6].guard.artifacts=1<<cache
		ui.sync(traveling)
		check(button("Trade")==null and button("ShowScout")!=null,"no barter for book in transit")
		await capture(locale+"-journey")
		traveling.people[6].guard.hp=0
		ui.sync(traveling)
		check(ui._workshop.journey(cache).down,"injured courier keeps book")
		if button("ShowScout"): button("ShowScout").pressed.emit()
		check(not ui.visible and not scouts.is_empty() and scouts.back()==6,"locate courier")
		ui.open(snap)
		var loaded:Dictionary=snap.duplicate(true)
		loaded.wood=30
		loaded.stocks.scrap=7
		loaded.research.staff=2
		loaded.research.labs=1
		loaded.research.assigned=2
		var site:int=loaded.buildings.size()
		loaded.buildings.append({"kind":"lab","workers":[0,1],"ready":true,"level":2,"pos":Vector2i(3,5),"present":2,"id":site})
		for i in [0,1]: loaded.people[i].station=site
		loaded.day=2
		loaded.locks.lab=""
		loaded.research.rows.B1.done=true
		loaded.research.rows.B2.needs[0].met=true
		loaded.research.rows.B2.deps.clear()
		loaded.research.finished=1
		ui.sync(loaded)
		check(ui._workshop.duration("B2",1)==90 and ui._workshop.duration("B2",2)==60 and ui._workshop.duration("B2",3)==45,"duration for staff")
		await capture(locale+"-B2")
		button("Trade").pressed.emit()
		await capture(locale+"-trade")
		check(not button("PayTrade").disabled,"affordable")
		_space(button("PayTrade"))
		var n:=commands.size()
		button("PayTrade").pressed.emit()
		check(commands.size()==n+1 and commands.back()=={"type":"research","action":"barter","id":"B2"},"single payment")
		ui.close()
		ui.open(snap)
		ui._pick("H1")
		ui.set_clock(0)
		ui.sync(snap)
		button("StartProject").pressed.emit()
		check(commands.back().action=="queue","enqueue")
		check(ui._prompt.text=="Zum Fortsetzen vorgemerkt.","pending request on world pause")
		var sent:=commands.size()
		button("StartProject").pressed.emit()
		check(commands.size()==sent,"no duplicate while paused")
		await capture(locale+"-paused")
		ui.handle_key(KEY_SPACE)
		check(pauses>0,"pause command")
		ui.set_clock(1)
		loaded.research.tasks=["H1","B2","L1"]
		loaded.research.paused=false
		loaded.research.progress=0.36
		ui.sync(loaded)
		await capture(locale+"-queue")
		for tab in ["labs","depots","machines","watch"]:
			ui._switch(tab)
			check(ui._tab==tab,"tab "+tab)
			if locale=="de": await capture(locale+"-"+tab)
		ui._switch("tree")
		ui.close()
	check(initial==sim.export_state(),"inspections never mutate simulation")
	TranslationServer.remove_translation(en)
	ui.queue_free()
	await process_frame
	print("WORKBENCH V8: %d checks, %d failed"%[checks,failures])
	quit(1 if failures else 0)
