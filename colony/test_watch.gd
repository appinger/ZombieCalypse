extends SceneTree
# Controlled fixtures for each passive effect. All interaction goes through
# the saved state or the normal command queue, without reaching into the sim.
const Sim=preload("res://colony/colony.gd")
var cfg:Dictionary

func fixture(rank:int,distance:int,ammo:int=6):
	var sim:=Sim.new()
	assert(sim.initialize(731,cfg))
	var state:=sim.export_state()
	var g:Dictionary=state.guards[6]
	g.xp=rank*int(cfg.balance.rank_step)
	g.arrows=ammo
	var p:=Vector2i(-4,3)
	var path:Array=cfg.forest_paths[0]
	var x:int=path[0][0]-distance
	var z:int=path[0][1]
	if distance<5:
		x=28
		z=-10
	p=Vector2i(x,z)
	var grid=preload("res://colony/grid.gd").new(cfg.map)
	state._x[6]=x*1000
	state._z[6]=z*1000
	state._next[6]=grid.index(p)
	state._goal[6]=grid.index(p)
	assert(sim.import_state(state))
	return sim

func _init():
	cfg=JSON.parse_string(FileAccess.get_file_as_string("res://colony/v2.json"))
	for rank in 6:
		var sim=fixture(rank,10)
		sim.step_tick()
		var g:Dictionary=sim.read_snapshot().people[6].guard
		assert(g.arrows==(5 if rank>=2 else 6))
		if rank>=2:
			assert(g.cool==cfg.balance.shot_delay-(cfg.balance.delay_bonus if rank>=3 else 0))
		sim=fixture(rank,2,0)
		sim.step_tick()
		g=sim.read_snapshot().people[6].guard
		assert(g.hp==cfg.balance.guard_health-cfg.balance.harm+(cfg.balance.armor if rank>=4 else 0))
		assert(g.xp==rank*cfg.balance.rank_step)
		assert(sim.enqueue_command(1,1,{"type":"move","person":6,"point":Vector2i(16,-10)}))
		sim.step_tick()
		var first:Dictionary=sim.export_state()
		assert(first._x[6]==28000-cfg.balance.guard_speed-(cfg.balance.sprint if rank==5 else 0))
		for k in 250: sim.step_tick()
		var final:Dictionary=sim.read_snapshot()
		assert(final.people[6].pos==Vector2(16,-10))
		assert(final.people[6].guard.hp==(cfg.balance.guard_health if rank>=1 else g.hp))
		print("PASS guard rank ",rank)
	var test=fixture(0,7,0)
	assert(test.enqueue_command(0,0,{"type":"equip","person":6}))
	assert(test.enqueue_command(0,1,{"type":"attack","person":6,"enemy":0}))
	assert(test.enqueue_command(0,2,{"type":"assign","person":6,"job":"wood"}))
	for k in 70: test.step_tick()
	var state:Dictionary=test.read_snapshot()
	assert(state.people[6].job=="guard" and state.people[6].guard.gear==0)
	assert(state.zombies[0].hp==cfg.balance.enemy_hp and state.people[6].guard.xp==0)
	var bad:Dictionary=test.export_state()
	bad.guards[6].arrows=-2
	assert(not test.import_state(bad) and state==test.read_snapshot())
	print("PASS no ammo, rank gate and invalid load")
	quit()
