extends SceneTree
## Real modal controls, command queue and snapshots. No campaign save access.
const Data=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
var modal=preload("res://squad_ui.gd").new()
var sim=Sim.new()
var commands:=[]
var chosen:=[]
var closes:=0
var valid:=true
var checks:=0

func _init():
	call_deferred("_run")

func _check(ok:bool,what:String):
	checks+=1
	if not ok:
		valid=false
		printerr("CHECK FAILED: ",what)

func _tap(control:Control):
	var p:=control.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new()
	motion.position=p
	root.push_input(motion,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=p
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)

func _apply(cmd:Dictionary):
	commands.append(cmd)
	_check(sim.enqueue_command(sim.read_snapshot().tick,commands.size(),cmd),"valid command "+cmd.type)

func _fit():
	for node in modal._panel.find_children("*","Control",true,false):
		if not node.is_visible_in_tree(): continue
		var rect:Rect2=modal._panel.get_global_rect().grow(.01)
		_check(rect.encloses(node.get_global_rect()),"outside frame "+str(node.get_path()))
		if node is Label or node is Button:
			var words:String=node.tr(node.text)
			var extent:Vector2=node.get_theme_font("font").get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,node.get_theme_font_size("font_size"))
			_check(extent.x<=node.size.x+.5,"text too wide "+words)

func _run():
	if not sim.initialize(731,Data.current()):
		quit(1)
		return
	root.size=Vector2i(1024,768)
	root.add_child(modal)
	modal.setup()
	modal.order.connect(_apply)
	modal.selected.connect(func(ids): chosen.assign(ids))
	modal.closed.connect(func(): closes+=1)
	await process_frame
	var s:Dictionary=sim.read_snapshot()
	var before:Dictionary=sim.export_state()
	modal.open(s,[])
	await process_frame
	_check(modal.visible and modal._apply.disabled,"selection required")
	_check(modal._cards[0].talents[0].button.disabled,"locked before rank one")
	_check(modal._cards[0].amounts.arrows.text=="%d/%d"%[s.people[6].guard.arrows,s.stats.quiver],"quiver")
	_fit()
	_tap(modal._cards[0].mark)
	_check(modal._choice==[6] and not modal._apply.disabled,"select Silas")
	_tap(modal._cards[1].mark)
	_check(modal._choice==[6,7],"mark both")
	_tap(modal._cards[0].mark)
	_tap(modal._apply)
	_check(chosen==[7] and closes==1 and not modal.visible,"confirm Juna alone")
	_check(commands.is_empty() and before==sim.export_state(),"selection is presentation-only")
	modal.open(s,chosen)
	_tap(modal._both)
	_tap(modal._slots[1])
	_tap(modal._save)
	_check(commands.size()==2 and chosen==[6,7] and closes==2,"save and select pair")
	sim.step_tick()
	s=sim.read_snapshot()
	_check(s.people[6].guard.groups==2 and s.people[7].guard.groups==2,"stored in group two")
	modal.open(s,[])
	_tap(modal._slots[1])
	_check(modal._choice==[6,7],"recall group")
	_tap(modal._cards[1].mark)
	_tap(modal._save)
	sim.step_tick()
	s=sim.read_snapshot()
	_check(s.people[6].guard.groups==2 and s.people[7].guard.groups==0,"overwrite removes old member")
	sim._guards[6].xp=int(s.stats.rank_step)
	s=sim.read_snapshot()
	var f:Dictionary=s.duplicate(true)
	var guard:Dictionary=f.people[6].guard
	guard.found_food=3
	guard.found_wood=4
	guard.bonus_amount=2
	guard.bonus_item="parts"
	guard.artifacts=1<<4
	modal.open(f,[6])
	var card:Dictionary=modal._cards[0]
	_check(card.amounts.wood.text=="4" and card.amounts.food.text=="3","physical cargo")
	_check(card.loot.text.contains("Bauteile") and card.loot.text.contains(f.caches[4].artifact),"bonus and document")
	_check(card.bars[0].value==1. and card.bars[1].value==0.,"rank progress")
	var count:=commands.size()
	_tap(card.talents[0].button)
	_check(commands.size()==count and modal.visible,"training requires confirmation")
	_tap(card.talents[1].button)
	_check(commands.size()==count,"changing proposed training is safe")
	_tap(card.talents[1].button)
	sim.step_tick()
	s=sim.read_snapshot()
	_check(not modal.visible and s.people[6].guard.talent=="medic","confirmed talent applied")
	root.size=Vector2i(1440,900)
	modal.open(s,[6,7])
	await process_frame
	_check(card.talents.all(func(t): return t.button.disabled),"one training per guard")
	_fit()
	modal.close()
	var english=preload("res://i18n/english.gd").new()
	var locale:=TranslationServer.get_locale()
	TranslationServer.add_translation(english)
	TranslationServer.set_locale("en")
	sim._arrows=5
	sim._guards[7].arrows=7
	sim._guards[7].xp=5*int(s.stats.rank_step)
	s=sim.read_snapshot()
	modal.open(s,[7])
	await process_frame
	_check(modal._apply.tr(modal._apply.text)=="Confirm selection","English squad actions")
	_check(modal._cards[1].next.text=="Maximum rank reached","maximum rank label")
	_fit()
	_tap(modal._cards[1].restock)
	sim.step_tick()
	s=sim.read_snapshot()
	_check(not modal.visible and s.arrows==2 and s.people[7].guard.arrows==10,"restock shares real inventory")
	modal.open(s,[6,7])
	count=commands.size()
	_tap(modal._rally)
	_check(commands.size()==count+2 and commands.back().type=="rally" and not modal.visible,"rally selected guards")
	TranslationServer.remove_translation(english)
	TranslationServer.set_locale(locale)
	var legacy=Sim.new()
	_check(legacy.initialize(731,Data.definitions()),"legacy fixture")
	modal.open(legacy.read_snapshot(),[6])
	_check(not modal._teams.visible and not modal._rally.visible and modal._legacy.visible,"legacy actions hidden")
	modal.close()
	print("PASS" if valid else "FAIL"," squad UI checks ",checks)
	quit(0 if valid else 1)
