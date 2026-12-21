extends SceneTree
## M2.06 / M2.07. Ignore price, day and construction duration in this
## placement fixture. Every instance goes through a real build command.
const Frontier=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
const ORDER:=[["cabin",8,1],["cabin",15,1],["mill",0,9],["mill",-8,0],
	["tower",0,-9],["tower",8,-7],["clinic",-9,25],["clinic",24,-6],
	["lumber",17,18],["lumber",24,2]]
var failures:=0
var checks:=0

func _init(): call_deferred("_test")

func _check(condition:bool,note:String):
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL "+note)

func _test():
	for cfg in [Data.definitions(),Data.current()]:
		_exercise(cfg)
	print("REPEATED BUILDINGS: %d checks, %d failed"%[checks,failures])
	quit(1 if failures else 0)

func _exercise(cfg):
	for plan in ORDER:
		var spec:Dictionary=cfg.catalog[plan[0]]
		_check(spec.limit==0,"instance limit removed "+plan[0])
		spec.day=1
		spec.erase("after")
		spec.erase("materials")
		spec.wood=1
		spec.food=0
		spec.ticks=8
	cfg.opening.wood=40
	var sim=Frontier.new()
	_check(sim.initialize(731,cfg),"init")
	if failures: return
	for plan in ORDER:
		var pos:=Vector2i(plan[1],plan[2])
		var why:String=sim.can_build(plan[0],pos.x,pos.y)
		_check(why=="",str(plan)+" "+why)
		if why!="": return
		var size:int=sim._sites.size()
		_check(sim.enqueue_command(sim._tick,size,{"type":"build","kind":plan[0],"x":pos.x,"z":pos.y}),"create "+str(plan))
		sim.step_tick()
		_check(sim._sites.size()==size+1,"distinct instance "+str(plan))
		if size==1:
			_check(not sim.can_build("cabin",14,1).is_empty(),"12 m is too narrow")
			_check(sim.can_build("cabin",15,1).is_empty(),"13 m fits the common lane")
	for y in range(-1,5):
		_check(sim._grid.reachable(Vector2i(12,y),Vector2i(0,4)),"walkable shared strip")
		_check(not sim._grid.open(Vector2i(11,y)) and not sim._grid.open(Vector2i(13,y)),"no hidden strip")
	for i in 2800:
		if sim._sites.all(func(site):return site.ready): break
		sim.step_tick()
	_check(sim._sites.all(func(site):return site.ready),"all ten completed")
	if failures: return
	for person in 8:
		_check(sim.enqueue_command(sim._tick,person,{"type":"station","person":person,"site":[3,4,7,8,9,10,5,6][person]}),"station")
	sim.step_tick()
	# Different magazine levels expose accidental sharing between towers.
	sim._sites[5].stock=1
	sim._sites[6].stock=2
	var known:Dictionary=sim.read_snapshot()
	var doors:={}
	for j in range(1,11):
		var door:Vector2i=sim._entrance(sim._sites[j])
		_check(not doors.has(door) and known.paths.has(door),"individual entrance "+str(j))
		doors[door]=true
	for i in 8:
		_check(known.buildings[i+3].workers==[[0],[1],[6],[7],[2],[3],[4],[5]][i],"specific workplace "+str(i+3))
	_check(known.buildings[5].stock==1 and known.buildings[6].stock==2,"independent stock")
	var cold=Frontier.new()
	_check(cold.initialize(731,cfg) and cold.import_state(bytes_to_var(var_to_bytes(sim.export_state()))),"reload")
	if failures: return
	_check(known.buildings==cold.read_snapshot().buildings,"all individual workers, stock and state")
	for i in 70:
		sim.step_tick()
		cold.step_tick()
	_check(sim.export_state()==cold.export_state(),"same future and assignments")
