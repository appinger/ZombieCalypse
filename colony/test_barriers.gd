extends SceneTree
## Integrated tests use the published definitions and a fresh, memory-only run.
const Frontier=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
const View=preload("res://barrier_view.gd")
var checks:=0
var failures:=0
var seq:=0
var data:Dictionary

func _init():
	call_deferred("_run")

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(what)

func game():
	var c=Frontier.new()
	check(c.initialize(731,data),"frontier initialize")
	return c

func stroke(a:Vector2i,b:Vector2i,kind:="fence",flip:=false) -> Dictionary:
	return {"type":"barrier","a":a,"b":b,"kind":kind,"flip":flip}

func send(c,cmd:Dictionary):
	seq+=1
	check(c.enqueue_command(c._tick,seq,cmd),"order accepted: "+str(cmd))
	c.step_tick()

func clone(c):
	var copy=game()
	check(copy.import_state(bytes_to_var(var_to_bytes(c.export_state()))),"cold load at "+str(c._tick))
	return copy

func quote_and_history():
	var c=game()
	c._wood=8
	var order:=stroke(Vector2i(6,4),Vector2i(17,4))
	var snap:Dictionary=c.export_state()
	var q:Dictionary=c.barriers.preview(c,order)
	check(q.ok and q.segments.size()==12 and q.count==8 and q.wood==8,"8 of 12")
	check(q.segments[7].status=="good" and q.segments[8].status=="short","unaffordable suffix")
	check(c.export_state()==snap,"preview never mutates simulation")
	check(not c.barriers.preview(c,stroke(Vector2i(6,4),Vector2i(9,4),"palisade")).ok,"research gates palisades")
	check(not c.barriers.preview(c,stroke(Vector2i(4,4),Vector2i(8,4))).ok,"HQ perimeter clear")
	check(not c.barriers.preview(c,stroke(Vector2i(90000,1),Vector2i(8,4))).ok,"invalid oversized line")
	check(not c.barriers.accepts({"type":"barrier","a":Vector2.ZERO}),"malformed command")
	var angle:Dictionary=c.barriers.preview(c,stroke(Vector2i(6,4),Vector2i(9,6)))
	var inverse:Dictionary=c.barriers.preview(c,stroke(Vector2i(6,4),Vector2i(9,6),"fence",true))
	check(angle.segments.size()==6 and angle.segments[1].pos==Vector2i(7,4),"connected elbow")
	check(inverse.segments.size()==6 and inverse.segments[1].pos==Vector2i(6,5),"Shift elbow")
	seq+=1
	check(c.enqueue_command(c._tick,seq,order),"first of two")
	check(c.enqueue_command(c._tick,seq+1,order),"same pending plan")
	var twin=clone(c)
	c.step_tick()
	twin.step_tick()
	check(c.export_state()==twin.export_state(),"replay pending orders")
	check(c._wood==0 and c.barriers.count()==8,"no duplicate placement")
	check(not c._grid.open(Vector2i(8,4)),"committed topology")
	check(c.barriers.conflicts(c,"cabin",Vector2i(8,7)),"building overlap")
	check(not c.barriers.conflicts(c,"cabin",Vector2i(8,8)),"single free lane allowed")
	var copy=clone(c)
	check(c.read_snapshot()==copy.read_snapshot(),"save after partial line")
	send(c,{"type":"unfence"})
	check(c.barriers.count()==0 and c._wood==8 and c._grid.open(Vector2i(8,4)),"single atomic undo")
	send(c,{"type":"unfence"})
	check(c._wood==8,"refund once")
	c=clone(c)
	send(c,{"type":"refence"})
	check(c.barriers.count()==8 and c._wood==0,"redo exact paid subset")
	var broken:Dictionary=c.export_state()
	broken.barriers.undo.positions.append(Vector2i(13,4))
	var before:Dictionary=c.export_state()
	check(not c.import_state(broken) and c.export_state()==before,"no duplicate refund from corrupted save")
	broken=c.export_state()
	broken.barriers.tiles[Vector2i(6,4)].hp=-1
	check(not c.import_state(broken),"invalid condition rejected")
	var display:Dictionary=c.read_snapshot()
	display.barriers[0].hp=0
	check(c.export_state()==before,"snapshot isolation")
	c._wood=20
	send(c,stroke(Vector2i(7,4),Vector2i(7,4),"gate"))
	check(c.barriers.count()==8 and c._grid.open(Vector2i(7,4)) and c._wood==14,"retrofit gate replaces fence")
	check(c.discovery.has("B1"),"six sections unlock B1")
	send(c,stroke(Vector2i(6,4),Vector2i(9,4),"palisade"))
	check(c.barriers.count()==8 and c._wood==8,"palisade upgrades skip gate")
	check(c.barriers._tiles[Vector2i(7,4)].kind=="gate","existing gate protected")
	twin=clone(c)
	var view=View.new()
	root.add_child(view)
	view.setup()
	view.sync(c.read_snapshot(),q)
	check(view._leaves.size()==1 and view._fixed.get_child_count()>1 and view._ghost.get_child_count()>0,"visual batches")
	view.sync(c.read_snapshot(),{})
	check(view._ghost.get_child_count()==0,"discard preview")
	view.free()
	for tick in 201:
		c.step_tick()
		twin.step_tick()
	check(c.export_state()==twin.export_state(),"replay with multiple barrier types")

func gates_and_routes():
	var c=game()
	for cmd in [
		stroke(Vector2i(-5,-5),Vector2i(6,-5)),
		stroke(Vector2i(6,-5),Vector2i(6,6)),
		stroke(Vector2i(6,6),Vector2i(-5,6)),
		stroke(Vector2i(-5,6),Vector2i(-5,-5))]:
		c._wood=c._cap
		c.barriers.apply(c,cmd)
	check(c.barriers.count()==43,"enclosing ring stops one tile short: "+str(c.barriers.count()))
	var gap:=Vector2i(-5,-4)
	check(c._grid.open(gap),"last exit is passable")
	var q:Dictionary=c.barriers.preview(c,stroke(gap,gap))
	check(not q.ok and "Durchgang" in q.label,"sealing is rejected")
	c.barriers.apply(c,stroke(gap,gap,"gate"))
	check(c.barriers.count()==44 and c._grid.open(gap),"gate preserves route")
	var tile:Dictionary=c.barriers._tiles[gap]
	var first:=-1
	var crossing:=false
	var moved:=false
	send(c,{"type":"move","person":6,"point":Vector2i(-7,-3)})
	for step in 155:
		c.step_tick()
		if tile.opened>=0 and first==-1:
			first=c._tick
			var copy=clone(c)
			check(copy.export_state()==c.export_state(),"opening gate state retained")
		if c.barriers._passable(tile,c._tick): crossing=true
		if c._x[6]<gap.x*1000: moved=true
	check(first>0 and crossing and moved,"gate opens while walking")
	var twin=clone(c)
	for step in 51:
		c.step_tick()
		twin.step_tick()
	check(c.export_state()==twin.export_state(),"read/write gate replay")

func pressure():
	var c=game()
	var center:=Vector2i(6,0)
	c.barriers.apply(c,stroke(Vector2i(6,-4),Vector2i(6,4)))
	var src:int=c._grid.index(Vector2i(7,0))
	var dst:int=c._grid.index(Vector2i(4,0))
	var tile:Dictionary=c.barriers._tiles[center]
	var life:int=tile.hp
	check(c.barriers.enemy_step(c,0,src,dst)<0 and tile.hp<life,"horde strikes closed segment")
	var after:int=tile.hp
	c.barriers.enemy_step(c,0,src,dst)
	check(tile.hp==after,"cooldown respected")
	var wood:int=c._wood
	c.barriers.apply(c,{"type":"unfence"})
	check(c._wood==wood and c.barriers.count()==9,"damaged run cannot be refunded")
	c.barriers.apply(c,stroke(center,center))
	check(c.barriers._tiles[center].hp==life and c._wood==wood-1,"repair damaged segment")
	for i in 4:
		c._tick+=int(c.horde.spec(0).delay)
		c.barriers.enemy_step(c,0,src,dst)
	check(c.barriers.count()==8 and c._grid.open(center),"breach updates topology")
	check(c.barriers.enemy_step(c,0,src,dst)==c._grid.index(center),"pass through breach")

func overlap_and_validation():
	var c=game()
	var a:=stroke(Vector2i(7,4),Vector2i(7,9))
	var b:=stroke(Vector2i(5,6),Vector2i(9,6))
	c.barriers.apply(c,a)
	var q:Dictionary=c.barriers.preview(c,b)
	check(q.count==4 and q.wood==4 and q.segments[2].status=="keep","existing crossing costs nothing")
	c.barriers.apply(c,b)
	check(c.barriers.count()==10 and c._wood==10,"one common post")
	c=clone(c)
	c._wood=c._cap
	c.barriers.apply(c,{"type":"unfence"})
	check(c._wood==c._cap and c.barriers.count()==10,"refund cannot exceed capacity")
	c._wood=10
	c.barriers.apply(c,{"type":"unfence"})
	check(c.barriers.count()==6 and c._wood==14 and c.barriers._tiles.has(Vector2i(7,6)),"undo preserves original crossing")
	c._wood=2
	c.barriers.apply(c,{"type":"refence"})
	check(c.barriers.count()==6 and c._wood==2,"no partial redo")
	c._wood=14
	c.barriers.apply(c,{"type":"refence"})
	check(c.barriers.count()==10 and c._wood==10,"exact redo with existing crossing")
	var saved:Dictionary=c.export_state()
	var grid_keys:Array=c._grid._fields.keys()
	var material:PackedByteArray=c._grid._solid.duplicate()
	var current:=Time.get_ticks_usec()
	for i in 30:
		c.barriers.preview(c,stroke(Vector2i(-1,-6),Vector2i(12,-6)))
	print("Preview 14 cells, µs average: ",(Time.get_ticks_usec()-current)/30)
	check(c._grid._fields.keys()==grid_keys and c._grid._solid==material and c.export_state()==saved,"preview preserves derived fields and authoritative state")
	q=c.barriers.preview(c,stroke(Vector2i(-4,-9),Vector2i(-11,-9)))
	check(q.count==4 and q.segments[4].status=="blocked","stop before trees")
	q=c.barriers.preview(c,stroke(Vector2i(28,-11),Vector2i(28,-11)))
	check(not q.ok,"forest patrol remains clear")
	for key in ["tiles","undo","redo"]:
		var broken:=saved.duplicate(true)
		broken.barriers[key]=false
		check(not c.import_state(broken) and c.export_state()==saved,"malformed "+key)
	var bad:=saved.duplicate(true)
	bad.barriers.tiles[Vector2i(7,5)].opened=c._tick
	check(not c.import_state(bad),"invalid opening phase")
	var order:=stroke(Vector2i(6,-6),Vector2i(26,-6))
	c._wood=4
	c.barriers.apply(c,order)
	c.barriers.apply(c,{"type":"unfence"})
	c._wood=20
	c=clone(c)
	c.barriers.apply(c,{"type":"refence"})
	check(c.barriers.count()==14 and c._wood==16,"redo never extends to formerly unaffordable suffix")

func destination_lock():
	var c=game()
	var target:=Vector2i(10,4)
	send(c,{"type":"move","person":7,"point":target})
	check(c._guards[7].moving,"guard has committed goal")
	var q:Dictionary=c.barriers.preview(c,stroke(Vector2i(8,4),Vector2i(13,4)))
	check(q.count==2 and q.segments[2].status=="blocked","committed destination kept reachable")
	c.barriers.apply(c,stroke(Vector2i(8,4),Vector2i(13,4)))
	check(c._grid.open(target),"occupied target stays open")
	var twin=clone(c)
	for step in 92:
		c.step_tick()
		twin.step_tick()
	check(c.export_state()==twin.export_state() and c._x[7]==10000 and c._z[7]==4000,"guard reroutes after cold load")

func route_equivalence():
	# Compare the optimised local-ring proof to a fresh reverse search, also
	# including intersecting runs, partial budgets and map boundaries.
	var c=game()
	var tried:=0
	for i in 66:
		var a:=Vector2i(posmod(i*13,29)-10,posmod(i*19,31)-15)
		var b:=a+Vector2i(posmod(i*7,17)-8,posmod(i*11,15)-7)
		var cmd:=stroke(a,b,"fence",bool(i%2))
		c._wood=3+i%17
		var q:Dictionary=c.barriers.preview(c,cmd)
		if not q.ok: continue
		tried+=1
		var grid=c._fresh_grid()
		c.barriers.paint(grid)
		for piece in q.segments:
			if piece.status=="good": grid.block(piece.pos,Vector2i.ZERO)
		check(c.barriers._connected(c,grid),"prefix matches full flood "+str(i))
		c.barriers.apply(c,cmd)
		check(c._grid._solid==grid._solid,"cold and live topology "+str(i))
		if tried%9==0:
			c=clone(c)
	check(tried>=18,"varied routes exercised")
	var twin=clone(c)
	for step in 240:
		c.step_tick()
		twin.step_tick()
	check(c.export_state()==twin.export_state(),"replay through mixed topology")

func _run():
	data=Data.definitions()
	quote_and_history()
	gates_and_routes()
	pressure()
	overlap_and_validation()
	destination_lock()
	route_equivalence()
	print("V4 BARRIERS • %d checks, %d failed"%[checks,failures])
	quit(1 if failures else 0)
