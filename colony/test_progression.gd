extends SceneTree
## Fixed, legal openings. All runs attempt the same purchases once per second.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const Data=preload("res://progression_data.gd")
const ORDER=[["garden",0,9],["lumber",-8,0],["cabin",8,1],["depot",16,3],
	["smith",8,-7],["tower",0,-9],["fishery",-9,-18],["salvage",1,18],["foundry",17,18]]
const HZ:=20
const SEED:=731
var failures:=0

func _init():
	_run.call_deferred()

func _check(condition:bool,what:String):
	if condition: return
	failures+=1
	printerr("FAIL ",what)

func _order(sim,row:Array,tick:int):
	_check(sim.enqueue_command(tick,1,{"type":"build","kind":row[0],"x":row[1],"z":row[2]}),"enqueue "+row[0])

func _measure(cfg:Dictionary,search:bool)->Dictionary:
	var sim:=Sim.new()
	_check(sim.initialize(SEED,cfg),"opening")
	var rows:={}
	var hungry:=0
	if search:
		_check(sim.enqueue_command(0,0,{"type":"search","person":6,"cache":0}),"search truck")
	for second in 301:
		var s:=sim.read_snapshot()
		hungry=maxi(hungry,s.hungry)
		if second in [0,40,75,120,300]:
			var ready:=-1 # exclude the initial HQ
			var spent:=0
			for site in s.buildings:
				if site.id!=0: spent+=int(s.catalog[site.kind].wood)
				if site.ready: ready+=1
			rows[second]={"wood":s.wood,"food":s.food,"completed":ready,"orders":s.buildings.size()-1,
				"wood_with_investment":s.wood+spent,"max_hungry":hungry}
		if second==300: break
		var index:int=s.buildings.size()-1
		if index<ORDER.size():
			var row:Array=ORDER[index]
			if sim.can_build(row[0],row[1],row[2]).is_empty(): _order(sim,row,s.tick)
		for i in HZ: sim.step_tick()
	_check(not sim.assisted and hungry==0,"unassisted opening, no missed meals")
	_check(bool(sim.read_snapshot().caches[0].empty)==search,"same truck, distinct orders")
	print("OPENING v",cfg.get("generation",5)," seed ",SEED," search ",search," ",JSON.stringify(rows))
	return rows

func _validate(cfg:Dictionary):
	var raw=JSON.parse_string(FileAccess.get_file_as_string("res://colony/progression.json"))
	_check(Data._valid(Config.definitions(),raw),"valid patch")
	for test in ["cycle","fraction","negative","missing"]:
		var bad:Dictionary=raw.duplicate(true)
		match test:
			"cycle": bad.plans.lumber.after="smith"
			"fraction": bad.opening.wood=1.5
			"negative": bad.balance.wood.amount=-1
			"missing": bad.recovery.erase("crates")
		_check(not Data._valid(Config.definitions(),bad),"reject "+test)
	var sim:=Sim.new()
	_check(sim.initialize(SEED,cfg),"locks initialize")
	var s:=sim.read_snapshot()
	_check(s.people.size()==8 and s.buildings.size()==1,"HQ-only opening")
	for kind in s.catalog:
		var open:bool=kind in ["garden","cabin","tent"]
		_check(s.locks[kind].is_empty()==open,"plan "+kind)
		if not open: _check(s.locks[kind]==sim.can_build(kind,0,9),"sim/UI "+kind)
	_order(sim,ORDER[1],0)
	for id in 2:
		var kind:String=["fence","gate"][id]
		var order:={"type":"barrier","kind":kind,"a":Vector2i(-3,14),"b":Vector2i(-3,14),"flip":false}
		_check(not sim.barriers.preview(sim,order).ok,"locked preview "+kind)
		_check(sim.enqueue_command(0,2+id,order),"enqueue "+kind)
	sim.step_tick()
	_check(sim.read_snapshot().buildings.size()==1 and sim.barriers.count()==0,"locks enforced on tick")
	_order(sim,ORDER[0],1)
	for t in 1500: sim.step_tick()
	s=sim.read_snapshot()
	for kind in ["lumber","fishery","fence","gate"]: _check(s.locks[kind].is_empty(),"garden unlock "+kind)
	for kind in ["lab","kitchen","depot","smith"]: _check(not s.locks[kind].is_empty(),"still locked "+kind)

func _recovery(cfg:Dictionary):
	var sim:=Sim.new()
	_check(sim.initialize(SEED,cfg),"search initialize")
	for i in [6,7]:
		_check(sim.enqueue_command(0,i,{"type":"search","person":i,"cache":4}),"two guards, one school")
	for t in 1200:
		sim.step_tick()
		if sim.searched[4]: break
	var s:=sim.read_snapshot()
	var owner:int=6 if s.people[6].guard.artifacts else 7
	var other:int=13-owner
	var bit:=1<<4
	_check(s.caches[4].empty and not s.caches[4].archived and not sim.artifact_delivered(4),"book in transit")
	_check(s.people[owner].guard.artifacts==bit and not s.people[other].guard.artifacts,"single book")
	_check(s.people[owner].get("recovery")==s.caches[4].recovery and not s.people[other].has("recovery"),"single bundle")
	var checkpoint:Dictionary=sim.export_state()
	var copy:=Sim.new()
	_check(copy.initialize(SEED,cfg) and copy.import_state(bytes_to_var(var_to_bytes(checkpoint))),"cold load in transit")
	for test in ["duplicate","missing","delivered","invented","cargo"]:
		var bad:=checkpoint.duplicate(true)
		match test:
			"duplicate": bad.guards[other].artifacts=bit
			"missing": bad.guards[owner].artifacts=0
			"delivered": bad.archive=bit
			"invented": bad.guards[owner].artifacts|=1
			"cargo": bad.guards[owner].found_wood+=1
		_check(not copy.import_state(bad) and copy.export_state()==checkpoint,"reject "+test)
	for world in [sim,copy]:
		_check(world.enqueue_command(s.tick,0,{"type":"stop","person":owner}),"hold courier")
		for t in 100: world.step_tick()
		_check(not world.artifact_delivered(4),"stop does not deliver")
		_check(world.enqueue_command(s.tick+100,0,{"type":"move","person":owner,"point":Vector2i(0,5)}),"return home")
		for t in 700: world.step_tick()
		_check(world.artifact_delivered(4) and world.read_snapshot().caches[4].archived,"arrival at HQ")
	_check(sim.export_state()==copy.export_state(),"deterministic delivery")
	_check(copy.import_state(sim.export_state()) and copy.artifact_delivered(4),"permanent archive")

func _full_store(cfg:Dictionary):
	# Isolated pressure fixture, separate from the three normal opening runs.
	# No active supply, building or meal can create spare room before return.
	var fixture:=cfg.duplicate(true)
	fixture.opening.wood=fixture.opening.capacity
	fixture.opening.food=fixture.opening.capacity
	fixture.balance.meal_ticks=4000
	var sim:=Sim.new()
	_check(sim.initialize(SEED,fixture),"full store")
	_check(sim.enqueue_command(0,0,{"type":"search","person":6,"cache":4}),"full store search")
	for t in 1200:
		sim.step_tick()
		if sim.searched[4]: break
	var save:=sim.export_state()
	var g:Dictionary=save.guards[6]
	_check(g.artifacts==1<<4 and not sim.artifact_delivered(4),"book carried before revival")
	# Model a downed guard with an unclaimed book. Revival must not duplicate
	# it in the archive or erase it from the carried inventory.
	g.hp=0
	g.moving=false
	g.revive=save._tick+40
	_check(sim.import_state(save),"revival checkpoint")
	for t in 50: sim.step_tick()
	var s:=sim.read_snapshot()
	_check(s.people[6].guard.hp>0 and s.people[6].guard.artifacts==1<<4 and not s.caches[4].archived,"revival keeps book")
	_check(sim.enqueue_command(s.tick,0,{"type":"move","person":6,"point":Vector2i(0,5)}),"return after revival")
	for t in 700: sim.step_tick()
	s=sim.read_snapshot()
	_check(s.caches[4].archived and s.people[6].guard.artifacts==0,"archive despite full store")
	_check(s.wood==s.capacity and s.food==s.capacity and s.people[6].get("recovery")==s.caches[4].recovery,"no vanished cargo")
	_order(sim,ORDER[0],s.tick)
	sim.step_tick()
	s=sim.read_snapshot()
	_check(s.wood==s.capacity and s.people[6].recovery.wood==0 and s.people[6].recovery.food==s.caches[4].recovery.food-1,"only spendable room filled")

func _run():
	var cfg:=Config.current()
	if not cfg.has("progression"):
		printerr("FAIL V6 config")
		quit(1)
		return
	_validate(cfg)
	_recovery(cfg)
	_full_store(cfg)
	var old:=_measure(Config.definitions(),true)
	var passive:=_measure(cfg,false)
	var active:=_measure(cfg,true)
	_check(active[120].wood_with_investment<old[120].wood_with_investment,"slower opening at two minutes")
	_check(active[40].wood_with_investment>passive[40].wood_with_investment,"search repays before first meal")
	_check(active[300].completed>=3,"early economy online")
	print("PROGRESSION failures ",failures)
	quit(1 if failures else 0)
