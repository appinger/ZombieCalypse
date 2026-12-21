extends SceneTree
## Real queued waves, work, interrupted deliveries and in-memory saves.
const Data=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
var checks:=0
var failures:=0

func _init(): call_deferred("_run")

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<12: printerr("FAIL ",label)

func wave(gate:Vector2i,start:Vector2i,delay:=1):
	var cfg:=Data.dawn()
	cfg.campaign.waves[0].day=1
	cfg.campaign.waves[0].minute=int(cfg.campaign.opening_minute)+delay
	cfg.campaign.waves[0].counts=[1,0,0]
	cfg.campaign.gates=[[gate.x,gate.y]]
	cfg.people[0].start=[start.x,start.y]
	var c:=Sim.new()
	check(c.initialize(731,cfg),"init")
	for i in c._guards: c._guards[i].cool=6000
	return c

func advance(c,steps:int):
	for n in steps: c.step_tick()

func reload_sim(c):
	var state:Dictionary=c.export_state()
	var copy:=Sim.new()
	check(copy.initialize(731,c._cfg) and copy.import_state(bytes_to_var(var_to_bytes(state))),"restore at "+str(c._tick))
	check(copy.read_snapshot()==c.read_snapshot(),"same view")
	check(state==c.export_state(),"snapshot stays pure")
	return copy

func remove_threat(c):
	var j:int=c._cfg.forest_paths.size()
	c._strike(j,-1,c._foes[j].hp)
	c.horde.hit(c,j)

func cargo():
	var c=wave(Vector2i(3,13),Vector2i(1,10))
	var wood:int=c._yield_for(0,c.WOOD)
	c._amount[0]=wood
	c._task[0]=c.WOOD
	c._dropoff(0)
	var goal:int=c._goal[0]
	var old:Dictionary=c.export_state()
	old.incursions.erase("refuge")
	check(c.import_state(old),"pre-evacuation V8 save")
	advance(c,int(c.rules.minute_ticks)+1)
	var initial:=Vector2i(c._x[0],c._z[0])
	c.step_tick()
	var s:Dictionary=c.read_snapshot()
	check(s.people[0].state=="fleeing" and s.people[0].walking,"starts running")
	check(s.people[0].amount==wood and c._goal[0]==goal,"cargo still reserved")
	check(c.horde.incursions.exposed(c,0),"exposed until arrival")
	check(initial.distance_to(Vector2i(c._x[0],c._z[0]))<=c._cfg.evacuation.carry_mm,"no teleport")
	check(s.people[5].state!="fleeing","no camp-wide panic")
	var twin=reload_sim(c)
	for sim in [c,twin]:
		check(sim.enqueue_command(sim._tick,1,{"type":"move","person":7,"point":Vector2i(5,9)}),"guard order")
		for n in 180:
			if sim.horde.incursions.refuge.inside(0): break
			sim.step_tick()
		var row:Dictionary=sim.read_snapshot().people[0]
		check(row.state=="sheltered" and row.pos==Vector2(sim._entrance(sim._sites[0])),"walked to tent entrance")
		check(not sim.horde.incursions.exposed(sim,0) and not row.walking,"safe inside")
		check(sim._amount[0]==wood and not sim._delivered[0],"no phantom deposit")
		check(sim._z[7]>sim._cfg.people[7].start[1]*sim.MM,"soldier still obeys orders")
	check(c.export_state()==twin.export_state(),"identical escape after reload")
	twin=reload_sim(c)
	var before:Dictionary=c.export_state()
	for id in ["guard","timer","position","rules","type"]:
		var bad:=before.duplicate(true)
		var refuge:Dictionary=bad.incursions.refuge
		match id:
			"guard":
				refuge.remaining[6]=-1
				refuge.origin[6]=c._next[6]
			"timer": refuge.remaining[0]=int(c._cfg.evacuation.clear_ticks)+1
			"position": bad._x[0]+=1
			"rules": refuge.rules="other"
			"type": refuge.origin=[]
		check(not c.import_state(bad) and c.export_state()==before,"atomic rejection "+id)
	for sim in [c,twin]:
		var hold:int=sim._cfg.evacuation.clear_ticks
		advance(sim,hold+5)
		check(sim.horde.incursions.refuge.inside(0),"danger extends shelter")
		remove_threat(sim)
		advance(sim,hold-1)
		check(sim.horde.incursions.refuge.inside(0),"hold through last unsafe interval")
		advance(sim,40)
		check(not sim.horde.incursions.refuge.inside(0) and not sim._amount[0] and sim._delivered[0]==wood,"delivery resumes exactly once")
	check(c.export_state()==twin.export_state(),"same recovery after reload")

func worker():
	var c=wave(Vector2i(0,14),Vector2i(-3,4),164)
	check(c.enqueue_command(0,0,{"type":"build","kind":"garden","x":0,"z":9}),"garden")
	advance(c,c.horde.waves[0].at)
	var i:int=c._station.find(1)
	check(i>=0 and c._sites[1].ready,"real assigned worker")
	if i<0: return
	advance(c,2)
	var row:Dictionary=c.read_snapshot().people[i]
	check(row.state=="fleeing" and not row.working and c._staff(1)==0,"fleeing worker stops production")
	check(c._station[i]==1,"station preserved")
	var twin=reload_sim(c)
	for sim in [c,twin]:
		remove_threat(sim)
		var reached:=false
		var returned:=false
		for n in 480:
			sim.step_tick()
			if sim.horde.incursions.refuge.inside(i): reached=true
			if reached and sim._mode[i] in [sim.HARVEST,sim.POST]:
				returned=true
				break
		check(reached and returned and sim._station[i]==1,"returns to garden after all clear")
	check(c.export_state()==twin.export_state(),"shift replay")

func _run():
	cargo()
	worker()
	var bad:=Data.dawn()
	bad.evacuation.clear_mm=bad.evacuation.danger_mm
	check(not Sim.new().initialize(731,bad),"reject unsafe exit radius")
	print("EVACUATION ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
