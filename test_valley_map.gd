extends SceneTree
## Exercise the same GUI signal path as camp.gd, without opening a user slot.
const Map=preload("res://valley_map.gd")
const Frontier=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
var atlas
var snapshot:Dictionary
var checks:=0
var failures:=0
var focused:=[]
var orders:=[]
var closes:=0
var close_on_order:=false

func _init():
	call_deferred("_run")

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",what)

func dispatch(id:int,index:int):
	orders.append([id,index])
	if close_on_order: atlas.close()

func tap(point:Vector2):
	var p:Vector2=atlas.board.get_global_rect().position+point*atlas.board.scale
	var motion:=InputEventMouseMotion.new()
	motion.position=p
	root.push_input(motion,true)
	for pressed in [true,false]:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=p
		click.pressed=pressed
		root.push_input(click,true)

func key(code:int):
	for pressed in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=pressed
		e.keycode=code
		root.push_input(e,true)

func show_map(data:Dictionary):
	atlas.open(data,Vector2.ZERO)
	await process_frame
	await process_frame

func _run():
	var defs:Dictionary=Data.definitions()
	var sim=Frontier.new()
	check(sim.initialize(731,defs),"V5 data")
	atlas=Map.new()
	root.add_child(atlas)
	atlas.setup(defs)
	atlas.focus_requested.connect(func(p:Vector2,id:int): focused.append([p,id]))
	atlas.dispatch.connect(dispatch)
	atlas.closed.connect(func(): closes+=1)
	snapshot=sim.read_snapshot()
	var before:=snapshot.duplicate(true)
	var preserved:Dictionary=sim.export_state()
	await show_map(snapshot)
	check(atlas.visible and atlas._send.disabled,"no implicit assignment")
	for p in atlas._pins: check(atlas.MAP.has_point(p),"cache reachable in chart")
	for button in atlas._targets: check(button.position.x+button.size.x<atlas.S.x,"row button fits")
	tap(Vector2(710,276))
	check(not atlas.visible and focused.size()==1 and focused[0][1]==4,"legacy school focus")
	check(orders.is_empty(),"focus does not dispatch")
	await show_map(snapshot)
	tap(Vector2(1055,309))
	check(atlas.visible and atlas.selected==5,"pick inn from table")
	tap(Vector2(916,621))
	check(atlas.person==7 and not atlas._send.disabled,"explicit Juna")
	tap(Vector2(830,690))
	check(orders==[[7,5]] and not atlas.visible and closes==2,"single dispatch then close")
	atlas._submit()
	check(orders.size()==1,"no duplicate after close")
	await show_map(snapshot)
	tap(atlas._pins[4])
	check(atlas.visible and atlas.selected==4,"map pin selects school")
	key(KEY_DOWN)
	check(atlas.selected==5,"keyboard next target")
	key(KEY_UP)
	key(KEY_1)
	close_on_order=true
	key(KEY_ENTER)
	check(orders==[[7,5],[6,4]] and closes==3 and not atlas.visible,"owner closes exactly once")
	close_on_order=false
	await show_map(snapshot)
	tap(atlas._xy(snapshot.sources[0].pos))
	check(not atlas.visible and focused.back()==[snapshot.sources[0].pos,-1],"source camera focus")
	check(snapshot==before and sim.export_state()==preserved,"read only presentation")
	var busy:=snapshot.duplicate(true)
	busy.people[6].guard.moving=true
	busy.people[7].guard.tower=3
	await show_map(busy)
	check(atlas._cards[1].button.disabled,"post cannot be vacated accidentally")
	tap(atlas._pins[0])
	tap(Vector2(654,620))
	tap(Vector2(830,690))
	check(atlas.confirming and atlas.visible and orders.size()==2,"busy guard requires confirmation")
	tap(atlas._pins[2])
	check(not atlas.confirming and atlas.selected==2,"new destination revokes confirmation")
	tap(Vector2(830,690))
	tap(Vector2(830,690))
	check(not atlas.visible and orders.back()==[6,2] and orders.size()==3,"confirmed reassignment")
	var unavailable:=snapshot.duplicate(true)
	unavailable.people[6].guard.hp=0
	unavailable.people[7].guard.cache=4
	unavailable.caches[0].empty=true
	await show_map(unavailable)
	tap(atlas._pins[4])
	check(atlas._send.disabled and atlas._cards[1].button.disabled,"existing order protected")
	# Depleted loot leaves the chart. The visit remains in the history list.
	tap(atlas._pins[0])
	check(not atlas.visible and focused.back()[1]==-1 and orders.size()==3,"former pin is now ordinary ground")
	await show_map(unavailable)
	tap(atlas._labels[0].position+Vector2(12,12))
	check(atlas.visible and atlas.selected==0 and atlas._send.disabled and atlas._cards[1].button.disabled,"empty cache cannot be ordered")
	tap(atlas._pins[3])
	check(atlas._cards[0].button.disabled and not atlas._cards[1].button.disabled,"recovery")
	tap(Vector2(1045,521))
	check(not atlas.visible and focused.back()[1]==3 and orders.size()==3,"view selected cache")
	var full:=snapshot.duplicate(true)
	full.paths=[Vector2i(6,5),Vector2i(7,6),Vector2i(8,6),Vector2i(8,7)]
	full.risk.warning=16
	full.risk.incoming=28
	full.night_watch=true
	for i in 12:
		full.buildings.append({"id":i+1,"kind":"tower","pos":Vector2(12+i,5),"w":6,"d":6,"ready":true,"sight":19,"lantern":i%2==1})
	for i in 100:
		full.zombies.append({"detected":i%2==0,"hp":5,"pos":Vector2(i%9,4+i/10)})
	await show_map(full)
	for size in [Vector2(1280,720),Vector2(1024,768),Vector2(1440,900)]:
		atlas.root.size=size
		atlas._layout()
		await process_frame
		var bounds:Rect2=atlas.board.get_global_rect()
		check(bounds.position.x>=0 and bounds.position.y>=0 and bounds.end.x<=size.x and bounds.end.y<=size.y,"board fits "+str(size))
		check(atlas._send.size.x>=atlas._send.get_combined_minimum_size().x,"action width")
	tap(Vector2(710,276))
	check(not atlas.visible and focused.back()[1]==4,"legacy school focus after resize")
	# Complete an actual search using only the public command boundary. The
	# card click selects Juna, and the owner posts the resulting command.
	atlas.dispatch.connect(func(resident:int,cache:int):
		check(sim.enqueue_command(0,1,{"type":"search","person":resident,"cache":cache}),"map order accepted by frontier"))
	await show_map(snapshot)
	tap(atlas._pins[0])
	tap(Vector2(917,615))
	tap(Vector2(826,689))
	check(orders.back()==[7,0] and not atlas.visible,"dispatch to old vehicle")
	check(sim.read_snapshot()==before,"no simulation advance on click")
	sim.step_tick()
	var active:Dictionary=sim.read_snapshot()
	check(active.people[7].guard.cache==0 and active.people[6].guard.cache==-1,"Juna receives the order, Silas keeps post")
	for i in 560: sim.step_tick()
	var found:Dictionary=sim.read_snapshot()
	check(found.caches[0].empty and found.stocks.battery>before.stocks.battery,"search yields real batteries")
	print("VALLEY MAP: %d checks, %d failed"%[checks,failures])
	quit(1 if failures else 0)
