extends SceneTree
const Campaign=preload("res://colony/campaign.gd")
const Previous=preload("res://colony/colony.gd")
const Store=preload("res://camp_store.gd")
const Flight=preload("res://colony/flight.gd")
var cfg:Dictionary

func _init():
	cfg=JSON.parse_string(FileAccess.get_file_as_string(Store.CATALOG))
	var sim:=Campaign.new()
	var old:=Previous.new()
	assert(old.initialize(731,JSON.parse_string(FileAccess.get_file_as_string("res://colony/v2.json"))))
	assert(sim.initialize(731,cfg))
	assert(not sim.import_state(old.export_state()) and not old.import_state(sim.export_state()))
	assert(Store.FILE=="user://camp-v3.save")
	var initial:=sim.export_state()
	var view:=sim.read_snapshot()
	view.stocks.scrap=999
	view.caches[0].loot.clear()
	view.catalog.arsenal.recipe.inputs.clear()
	view.zombies[0].hp=0
	view.people[6].guard.gear=2
	assert(initial==sim.export_state() and sim.read_snapshot().catalog.arsenal.recipe.inputs.size()==3)
	var before:=sim.export_state()
	for key in ["mob","stocks","searched","shots","resting","completed","integrity","guards"]:
		var corrupt:=before.duplicate(true)
		match key:
			"mob": corrupt.mob.next[0]=-44
			"guards": corrupt.guards[6].deck=1
			"stocks": corrupt.stocks.cells=-1
			"searched": corrupt.searched[0]=3
			"shots": corrupt.shots=[{}]
			"resting": corrupt.resting[6]=11
			"completed": corrupt.completed=1
			"integrity": corrupt.integrity=999
		assert(not sim.import_state(corrupt),key)
		assert(sim.export_state()==before,key)
	var broken:=cfg.duplicate(true)
	broken.catalog.arsenal.recipe.inputs.steel=-2
	assert(not sim.initialize(731,broken))
	broken=cfg.duplicate(true)
	broken.campaign.waves[0].counts=[0,0,0]
	assert(not sim.initialize(731,broken))
	assert(not sim.enqueue_command(0,0,{"type":"search","person":6,"cache":"bad"}))
	print("PASS v2/v3 rejection, snapshots, malformed orders and cold saves")
	var sample:={"origin":Vector3i(0,1200,0),"end":Vector3i(8400,1200,0),"duration":10}
	assert(Flight.point(sample,0,25)==sample.origin)
	assert(Flight.point(sample,10,25)==sample.end)
	assert(Flight.point(sample,5,25).y>1200)
	assert(Flight.point(sample,3,25).y==Flight.point(sample,7,25).y)
	assert(sim.enqueue_command(0,1,{"type":"search","person":6,"cache":0}))
	assert(sim.enqueue_command(0,2,{"type":"search","person":7,"cache":0}))
	for i in 550: sim.step_tick()
	var state:=sim.read_snapshot()
	assert(state.caches[0].empty and state.stocks.battery==2 and state.stocks.steel==4)
	assert(sim.enqueue_command(state.tick,3,{"type":"search","person":6,"cache":0}))
	sim.step_tick()
	assert(sim.read_snapshot().stocks==state.stocks)
	assert(not sim.can_build("wind",24,0).is_empty())
	assert(not sim.can_build("fishery",24,0).is_empty())
	print("PASS ballistic arc, duplicated search, placement and unlock gates")
	assert(sim.initialize(42,cfg))
	var hungry:=false
	for k in 43000:
		sim.step_tick()
		if k%800==0: hungry=hungry or sim.read_snapshot().hungry>0
	state=sim.read_snapshot()
	assert(hungry and state.integrity==0 and state.outcome=="lost")
	var stopped:=sim.export_state()
	sim.step_tick()
	assert(not sim.enqueue_command(state.tick,5,{"type":"repair"}))
	assert(stopped==sim.export_state() and sim.import_state(stopped))
	print("PASS unattended food shortage, defeat and frozen outcome at tick ",state.tick)
	quit()
