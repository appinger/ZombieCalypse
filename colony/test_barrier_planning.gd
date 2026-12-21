extends "res://colony/test_barriers.gd"
## V6-only checks. The V5 suite still verifies the original instant strokes.
var opening:Dictionary

func _ready_run(wood:int):
	var c=game()
	check(c.import_state(opening),"garden-ready fixture")
	c._wood=wood
	return c

func _timing_and_budget():
	var c=_ready_run(8)
	var request:=stroke(Vector2i(6,4),Vector2i(17,4))
	var before:Dictionary=c.export_state()
	var q:Dictionary=c.barriers.preview(c,request)
	check(before==c.export_state(),"preview does not write state")
	check(q.total==12 and q.available==8 and q.missing==4,"full price and shortage")
	check(q.count==8 and q.wood==8 and q.segments[7].status=="good" and q.segments[8].status=="short","only a prefix is affordable")
	var view=View.new()
	root.add_child(view)
	view.setup()
	view.sync(c.read_snapshot(),q)
	check(view._ghost.get_child_count()>0,"visual quote")
	view.retain_plan(q)
	send(c,request)
	send(c,request)
	check(c.barriers.count()==8 and c._wood==0,"double release spends once")
	view.sync(c.read_snapshot(),{})
	check(view._plan.size()==4 and view._ghost.get_child_count()>0,"four uncommitted hatched cells")
	view.clear_plan()
	view.sync(c.read_snapshot(),{})
	check(view._ghost.get_child_count()==0,"dismiss the plan")
	view.free()
	var quote:Dictionary=c.barriers.history_preview(c,false)
	check(quote.ok and quote.finished==0 and quote.count==8 and quote.wood==8,"full reservation preview")
	var twin=clone(c)
	for world in [c,twin]:
		send(world,{"type":"unfence"})
		check(world.barriers.count()==0 and world._wood==8,"full undo")
		world._wood=7
		check(not world.barriers.history_preview(world,true).ok,"redo budget rechecked")
		send(world,{"type":"refence"})
		check(world.barriers.count()==0 and world._wood==7,"redo is atomic")
		world._wood=12
		send(world,{"type":"refence"})
		check(world.barriers.count()==8 and world._wood==4,"free tail never ordered")
		for i in int(data.progression.barrier_start_ticks)+int(data.progression.barrier_piece_ticks): world.step_tick()
		var partial:Dictionary=world.barriers.history_preview(world,false)
		check(partial.finished==2 and partial.count==6 and partial.wood==6,"completed prefix retained")
		send(world,{"type":"unfence"})
		check(world.barriers.count()==2 and world.barriers.finished_count(world._tick)==2,"only unfinished sections removed")
	check(twin.export_state()==c.export_state(),"partial construction replay")
	twin=clone(c)
	send(twin,{"type":"refence"})
	for i in 200: twin.step_tick()
	check(twin.barriers.count()==8 and not twin.barriers.history_preview(twin,false).ok,"completed run is final")

func _gate_offer():
	var c=_ready_run(24)
	var request:=stroke(Vector2i(6,4),Vector2i(17,4))
	var q:Dictionary=c.barriers.preview(c,request)
	check(q.suggestion==Vector2i(12,4) and q.segments[6].suggested,"road offers a gate")
	request.gate=q.suggestion
	q=c.barriers.preview(c,request)
	check(q.count==12 and q.wood==17 and q.segments[6].kind=="gate","gate replaces one segment in price")
	send(c,request)
	var twin=clone(c)
	for world in [c,twin]:
		check(world.barriers._tiles[request.gate].kind=="gate" and world._grid.open(request.gate),"crossing accessible")
		check(world.barriers.history_preview(world,false).wood==17,"mixed run refund")
		send(world,{"type":"unfence"})
		check(world._wood==24,"mixed refund")
		send(world,{"type":"refence"})
		for i in 200: world.step_tick()
		check(world.barriers._tiles[request.gate].kind=="gate" and world.barriers.count()==12,"mixed redo")
	check(c.export_state()==twin.export_state(),"mixed replay")
	var view=View.new()
	root.add_child(view)
	view.setup()
	view.sync(c.read_snapshot(),{})
	check(view._leaves.size()==1,"finished gate has a hinge")
	check(not view._vertical(request.gate,view._old),"gate follows fence")
	view.rotation.y=1.36
	check(not view._vertical(request.gate,view._old),"camera-independent alignment")
	view.free()

func _last_access():
	var c=_ready_run(40)
	for edge in [
		stroke(Vector2i(-5,-5),Vector2i(6,-5)),
		stroke(Vector2i(6,-5),Vector2i(6,15)),
		stroke(Vector2i(6,15),Vector2i(-5,15))]:
		c._wood=40
		c.barriers.apply(c,edge)
	c._wood=40
	var last:=stroke(Vector2i(-5,15),Vector2i(-5,-5))
	var q:Dictionary=c.barriers.preview(c,last)
	check("Durchgang" in q.label and q.suggestion==Vector2i(-5,-4),"last access warning and exact suggestion")
	if q.suggestion==null: return
	last.gate=q.suggestion
	q=c.barriers.preview(c,last)
	check(q.ok and "Durchgang" not in q.label,"gate solves closure")
	c.barriers.apply(c,last)
	check(c._grid.open(last.gate) and c.barriers._connected(c,c._grid),"open route through gate")

func _run():
	data=Data.current()
	# Only the fixture starts full. The added road provides an exact crossing.
	data.opening.wood=data.opening.capacity
	data.opening.food=data.opening.capacity
	data.balance.meal_ticks=10000
	data.valley.roads.append({"surface":"gravel","points":[[12,0],[12,7]],"width":1.})
	var c=game()
	send(c,{"type":"build","kind":"garden","x":0,"z":9})
	for i in 1800: c.step_tick()
	check(c.barrier_lock("fence")=="","garden unlock")
	opening=c.export_state()
	_timing_and_budget()
	_gate_offer()
	_last_access()
	print("V6 BARRIER PLANNING ",checks," checks, ",failures," failed")
	quit(1 if failures else 0)
