extends SceneTree
## Exercise the same inspector used by a world click, without any disk save.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const Desk=preload("res://headquarters.gd")
var sent:=[]
var exits:=0
var visits:=[]
var actions:=[]
var checked:=0
var clips:={}

func _init(): call_deferred("_test")

func _check(condition:bool,what:String):
	checked+=1
	if not condition:
		printerr("FAIL HQ ",what)
		quit(1)
		assert(condition,what)

func _tap(button:Button):
	var p:=button.get_global_rect().get_center()
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=p
		event.global_position=p
		event.pressed=pressed
		root.push_input(event,true)

func _layout(ui):
	for node in ui._sheet.get_children()+ui._detail.get_children():
		if not (node is Label or node is Button) or node.text.is_empty(): continue
		var font:Font=node.get_theme_font("font")
		var pt:int=node.get_theme_font_size("font_size")
		var width:float=font.get_string_size(node.tr(node.text),HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
		if width>node.size.x+1.: clips[node.text]=[width,node.size.x]
		_check(node.position.x>=0 and node.position.x+node.size.x<=Desk.SIZE.x+.1 and node.position.y>=0 and node.position.y+node.size.y<=Desk.SIZE.y+.1,"panel bounds")

func _exercise(ui,s):
	ui.open(s,0)
	_check(ui.visible and ui._buttons.size()>=30,"opening")
	for key in Desk.Ledger.GOODS:
		ui._buttons["goods_"+key].pressed.emit()
		_check(ui._goods==key,"clicked "+key)
		var row:Dictionary=ui._ledger.rows[key]
		_check(row.stock==s.get(key,s.stocks.get(key,0)),"warehouse "+key)
		_check(row.total==row.stock+row.local+row.moving,"conservation "+key)
		_layout(ui)
		for index in 3:
			var id:="more"+str(index)
			if ui._buttons.has(id):
				ui._buttons[id].pressed.emit()
				_layout(ui)
	ui._buttons.who0.pressed.emit()
	_check(not ui.visible and visits.pop_back()==Vector2i(0,-1),"resident link")
	for key in ["map","research","radio","copy","deliveries","roster"]:
		if key=="deliveries" and not s.has("deliveries"): continue
		ui.open(s,0)
		ui._buttons[key].pressed.emit()
		_check(not ui.visible and actions.pop_back()==key,"action "+key)

func _test():
	var english:Translation
	if "--english" in OS.get_cmdline_user_args():
		english=preload("res://i18n/english.gd").new()
		TranslationServer.add_translation(english)
		TranslationServer.set_locale("en")
	else: TranslationServer.set_locale("de")
	var cfg:=Config.current()
	var sim:=Sim.new()
	_check(sim.initialize(731,cfg),"init")
	var initial:=sim.export_state()
	var s:=sim.read_snapshot()
	var ui:=Desk.new()
	root.add_child(ui)
	ui.setup(cfg)
	ui._screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ui.closed.connect(func(): exits+=1)
	ui.order.connect(func(cmd): sent.append(cmd))
	ui.locate.connect(func(person,site): visits.append(Vector2i(person,site)))
	ui.action.connect(func(key): actions.append(key))
	for size in [Vector2(1024,768),Vector2(1280,720),Vector2(1920,1080)]:
		ui._screen.size=size
		ui._resize()
		var end:Vector2=ui._panel.position+ui._panel.size*ui._panel.scale
		_check(end.x<=size.x and end.y<=size.y,"responsive")
	ui._screen.size=root.get_visible_rect().size
	ui._resize()
	ui.open(s,0)
	await process_frame
	_tap(ui._buttons.goods_wood)
	_check(ui._goods=="wood","click inventory")
	_tap(ui._buttons.flow1)
	_check(not ui.visible and actions.pop_back()=="map","click transport")
	_exercise(ui,s)
	_check(initial==sim.export_state() and s==sim.read_snapshot(),"opening and browsing are pure")
	ui.open(s,0)
	_check(ui._buttons.repair.disabled and ui._buttons.home0.disabled,"intact and already housed")
	var changed:=s.duplicate(true)
	changed.integrity-=10
	changed.stocks.parts=5
	changed.wood=30
	ui.sync(changed)
	_layout(ui)
	_check(not ui._buttons.repair.disabled,"repair unlocked")
	ui._buttons.repair.pressed.emit()
	_check(sent.pop_back()=={"type":"repair"},"repair")
	ui.open(changed,0)
	ui._buttons.upgrade.pressed.emit()
	_check(sent.pop_back()=={"type":"upgrade","site":0},"upgrade")
	var second:Dictionary=changed.buildings[0].duplicate(true)
	second.id=1
	second.beds=2
	second.residents=[]
	changed.buildings.append(second)
	ui.open(changed,1)
	_check(not ui._buttons.home0.disabled,"vacant tent")
	ui._buttons.home0.pressed.emit()
	_check(sent.pop_back()=={"type":"home","site":1,"person":0},"housing assignment")
	var freight:=s.duplicate(true)
	freight.deliveries.sites=[{"id":0,"item":"scrap","stock":7,"input":"","reserved":3,"received":0,"reason":""}]
	freight.deliveries.routes=[{"site":0,"from":0,"to":0,"item":"scrap","amount":3,"loaded":false,"blocked":false,"remaining":79}]
	ui.open(freight,0)
	var row:Dictionary=ui._ledger.rows.scrap
	_check(row.local==7 and row.reserved==3 and row.moving==0 and row.total==row.stock+7,"reservation")
	freight=freight.duplicate(true)
	freight.deliveries.sites[0].stock=4
	freight.deliveries.sites[0].reserved=0
	freight.deliveries.routes[0].loaded=true
	ui.sync(freight)
	var next:Dictionary=ui._ledger.rows.scrap
	_check(next.moving==3 and next.total==row.total,"loaded stock is counted once")
	ui._buttons.goods_scrap.pressed.emit()
	ui._buttons.flow1.pressed.emit()
	_check(actions.pop_back()=="deliveries","delivery inspector")
	_check(sent.is_empty() and not ui.visible and exits>=10,"modal lifecycle")
	await process_frame
	if "--snapshots" in OS.get_cmdline_user_args():
		var old:=Sim.new()
		_check(old.initialize(731,Config.definitions()),"legacy fixture")
		for stage in ["town","final"]:
			var fixture:=FileAccess.open("user://v5-qa-"+stage+".bin",FileAccess.READ)
			_check(fixture and old.import_state(fixture.get_var()),"fixture "+stage)
			_exercise(ui,old.read_snapshot())
			await process_frame
	_check(clips.is_empty(),"text overflow "+str(clips))
	ui.queue_free()
	await process_frame
	if english: TranslationServer.remove_translation(english)
	print("PASS HQ ",checked," checks, 13 goods, routes, people, tent actions and three window sizes")
	quit()
