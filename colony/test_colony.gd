extends SceneTree
# Run as --headless --path . --quit-after 3 --script colony/test_colony.gd.
# An assertion failure emits a SCRIPT ERROR. Require the final PASS line too.
const Colony=preload("res://colony/colony.gd")
const PLAN=[["garden",0,9],["lumber",-8,0],["cabin",8,1],["depot",16,3]]
var cfg:Dictionary

func _init():
	cfg=JSON.parse_string(FileAccess.get_file_as_string("res://colony/v2.json"))
	_opening()
	_dispatch()
	_starve()
	_run()
	_measure()
	print("PASS colony 3D")
	quit()

func _fresh()->RefCounted:
	var c:=Colony.new()
	assert(c.initialize(731,cfg))
	return c

func _order(row:Array)->Dictionary:
	return {"type":"build","kind":row[0],"x":row[1],"z":row[2]}

func _opening():
	var c=_fresh()
	var s:Dictionary=c.read_snapshot()
	assert(s.buildings.size()==1 and s.buildings[0].kind=="tent")
	assert(s.wood==0 and s.food==12 and s.meal_in==800)
	assert(s.people.size()==8 and s.zombies.size()==2)
	assert(s.people[0].name=="Jonas" and s.people[2].job=="build")
	s.catalog.garden.wood=0
	s.people[0].name="Edited"
	s.sources[0].stock=0
	var old:Dictionary=c.export_state()
	var invalid:=cfg.duplicate(true)
	invalid.balance.meal_ticks=0
	assert(not c.initialize(731,invalid))
	assert(c.initialize(731,cfg) and c.export_state()==old)
	assert(not c.can_build("garden",0,9).is_empty())
	var prefunded:=cfg.duplicate(true)
	prefunded.opening.wood=40
	assert(c.initialize(731,prefunded))
	assert(c.can_build("garden",0,9)=="")
	for p in [[0,0],[4,2],[-9,-9],[-8,7],[28,-11],[13,-20],[-14,-10]]:
		assert(not c.can_build("garden",p[0],p[1]).is_empty())
	assert(c.can_build("tent",9,9)!="")
	assert(c.enqueue_command(0,20,_order(["cabin",0,9])))
	assert(c.enqueue_command(0,10,_order(PLAN[0])))
	assert(not c.enqueue_command(0,10,_order(PLAN[0])))
	c.step_tick()
	s=c.read_snapshot()
	assert(s.buildings.size()==2 and s.buildings[1].kind=="garden" and s.wood==32 and s.food==11)
	assert(not c.enqueue_command(0,30,_order(PLAN[1])))
	assert(not c.enqueue_command(1,1,{"type":"assign","person":1,"job":"invalid"}))
	print("PASS opening, placement, costs, command order")

func _dispatch():
	var c=_fresh()
	var state:Dictionary=c.read_snapshot()
	while state.tick<800 and state.people[0].amount==0:
		c.step_tick()
		state=c.read_snapshot()
	var amount:int=state.people[0].amount
	assert(amount>0 and state.people[0].cargo=="wood")
	var cmd:={"type":"assign","person":0,"job":"food"}
	assert(c.enqueue_command(state.tick,0,cmd))
	cmd.job="auto"
	c.step_tick()
	state=c.read_snapshot()
	assert(state.people[0].job=="food" and state.people[0].cargo=="wood")
	while state.tick<1400 and state.people[0].delivered==0:
		c.step_tick()
		state=c.read_snapshot()
	assert(state.people[0].delivered==amount and state.wood>=amount)
	c.step_tick()
	assert(c.read_snapshot().people[0].task=="food")
	print("PASS changing jobs preserves cargo")

func _starve():
	var c=_fresh()
	for i in 6: c.enqueue_command(0,i,{"type":"assign","person":i,"job":"wood"})
	for i in 2400: c.step_tick()
	assert(c.read_snapshot().food==0 and c.read_snapshot().hungry==8)
	assert(c.enqueue_command(2400,0,_order(PLAN[2])))
	c.step_tick()
	assert(c.read_snapshot().buildings.size()==2)
	for i in 2600: c.step_tick()
	assert(c.read_snapshot().buildings[1].ready)
	print("PASS meals, hunger and fallback builder")

func _run():
	var c=_fresh()
	var clone=_fresh()
	var state:Dictionary=c.read_snapshot()
	var built:=0
	var checkpoints:=0
	var carry_seen:=false
	var garden_stock:=false
	var garden_taken:=false
	var amount_after_lumber:=false
	var progress:=false
	var depot_used:=false
	var in_transit:=0
	var food_consumed:=0
	var paid:=0
	var order_times:=[]
	assert(c.enqueue_command(1500,200,{"type":"assign","person":1,"job":"food"}))
	while state.tick<5000:
		if built<PLAN.size():
			var order:Array=PLAN[built]
			if c.can_build(order[0],order[1],order[2])=="":
				assert(c.enqueue_command(state.tick,built,_order(order)))
				if checkpoints>0: assert(clone.enqueue_command(state.tick,built,_order(order)))
				paid+=int(state.catalog[order[0]].wood)+int(state.catalog[order[0]].food)
				order_times.append(state.tick)
				built+=1
		if state.tick%97==0:
			var before:Dictionary=c.export_state()
			for k in 3: c.can_build("cabin",8,1)
			assert(before==c.export_state())
			var binary:=var_to_bytes(before)
			var decoded:Dictionary=bytes_to_var(binary)
			assert(clone.import_state(decoded),"Failed to restore at %d" % state.tick)
			assert(clone.export_state()==before)
			decoded._x[0]=99999
			decoded.sites[0].kind="garden"
			assert(clone.export_state()==before)
			checkpoints+=1
		c.step_tick()
		clone.step_tick()
		state=c.read_snapshot()
		assert(state==clone.read_snapshot(),"Replay diverged at %d" % state.tick)
		assert(state.wood<=state.capacity and state.food<=state.capacity and state.hungry==0)
		if state.tick%800==0: food_consumed+=state.meal_cost
		var delivered:=0
		in_transit=0
		for person in state.people:
			delivered+=person.delivered
			assert(person.progress>=0 and person.progress<=1)
			if person.amount>0:
				in_transit+=person.amount
				carry_seen=true
				assert(person.state=="carry" and person.cargo in ["wood","food"])
				if person.cargo=="wood" and person.amount==5: amount_after_lumber=true
			if person.activity=="Erntet Gemüse": garden_taken=true
			if person.state=="build": progress=true
			for b in state.buildings:
				assert(absf(person.pos.x-b.pos.x)>b.w*.5 or absf(person.pos.y-b.pos.y)>b.d*.5)
				if b.kind=="garden" and b.stock>0: garden_stock=true
				if b.kind=="depot" and b.ready and person.state=="carry" and person.pos.distance_to(b.pos)<4.0: depot_used=true
		assert(state.wood+state.food+paid+food_consumed==delivered+12)
	assert(carry_seen and garden_stock and garden_taken and amount_after_lumber and progress)
	assert(built==4 and state.buildings.all(func(b):return b.ready))
	assert(state.people.size()==9 and state.beds==10 and state.capacity==75)
	assert(state.people[8].name=="Nele")
	assert(depot_used)
	print("Orders ",order_times,"; depot seen ",depot_used)
	var saved:Dictionary=c.export_state()
	for key in ["_next","_mode","_job","_goal","_amount","_x"]:
		var corrupt:=saved.duplicate(true)
		corrupt[key][0]=-999999
		assert(not clone.import_state(corrupt),key)
		assert(clone.export_state()==saved)
	for key in ["_seed","orders","sites","sources","_next","_x"]:
		var corrupt:=saved.duplicate(true)
		corrupt.erase(key)
		assert(not clone.import_state(corrupt))
		assert(clone.export_state()==saved)
	print("PASS %d round-trips, %d ticks, delivery conservation, all four upgrades and malformed saves" % [checkpoints,state.tick])

func _measure():
	# Isolate the headless simulation and descriptor copy from GPU draw time.
	var c=_fresh()
	var simulation:=PackedInt64Array()
	var snapshots:=PackedInt64Array()
	var built:=0
	for tick in 3200:
		if built<PLAN.size():
			var order:Array=PLAN[built]
			if c.can_build(order[0],order[1],order[2])=="":
				c.enqueue_command(tick,built,_order(order))
				built+=1
		var before:=Time.get_ticks_usec()
		c.step_tick()
		var after:=Time.get_ticks_usec()
		c.read_snapshot()
		snapshots.append(Time.get_ticks_usec()-after)
		simulation.append(after-before)
	simulation.sort()
	snapshots.sort()
	print("Headless 3200 ticks, 4 orders, step p95 %d us max %d us, snapshot p95 %d us max %d us" %
		[simulation[3039],simulation[-1],snapshots[3039],snapshots[-1]])
