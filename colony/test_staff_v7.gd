extends SceneTree
## Fresh game, queued commands, cold saves and a deliberately tied build.
const Data=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
var checks:=0
var failed:=0
var order:=0

func _init():
	call_deferred("_test")

func check(valid:bool,label:String):
	checks+=1
	if not valid:
		failed+=1
		printerr("FAIL "+label)

func send(c,cmd:Dictionary):
	order+=1
	check(c.enqueue_command(c._tick,order,cmd),str(cmd))

func fresh(cfg:Dictionary):
	var c=Sim.new()
	check(c.initialize(731,cfg),"init")
	return c

func replay(c):
	var copy=fresh(c._cfg)
	var state:Dictionary=bytes_to_var(var_to_bytes(c.export_state()))
	if not copy.import_state(state):
		check(false,"load "+str(c._tick))
		return
	check(copy.read_snapshot()==c.read_snapshot(),"same snapshot")
	for step in 67:
		copy.step_tick()
		c.step_tick()
	check(c.export_state()==copy.export_state(),"same simulation")

func build(c,kind:String,x:int,z:int):
	var id:int=c._sites.size()
	send(c,{"type":"build","kind":kind,"x":x,"z":z})
	c.step_tick()
	if c._sites.size()!=id+1:
		check(false,"build "+kind+" failed "+c._message)
		return
	for t in 2200:
		if c._sites[id].ready: return
		c.step_tick()
	check(false,"completion "+kind)

func opening(cfg:Dictionary):
	var c=fresh(cfg)
	build(c,"garden",0,9)
	var state:Dictionary=c.read_snapshot()
	var garden:Dictionary=state.buildings[1]
	var i:int=garden.auto_person
	check(i>=0 and not c._guards.has(i) and garden.workers==[i] and garden.auto_staff and not garden.staff_waiting,"one automatic worker")
	check(state.staff_notice_site==1,"notice target")
	print("First garden at tick ",c._tick," · ",state.message)
	replay(c)
	var other:=int(i==0)
	send(c,{"type":"station","person":other,"site":1})
	c.step_tick()
	check(c._station[i]==-1 and c._station[other]==1 and not c._sites[1].auto_staff,"replace automatic worker")
	send(c,{"type":"station","person":i,"site":1})
	c.step_tick()
	check(c._station[other]==1 and c._station[i]==-1,"protect manual worker")
	send(c,{"type":"assign","person":other,"job":"wood"})
	c.step_tick()
	replay(c)
	check(not c._station.has(1) and c.read_snapshot().people[other].job_locked,"manual override persists")
	send(c,{"type":"auto_staff","site":1,"enabled":true})
	replay(c)
	check(c._station.has(1) and c._station[other]<0,"manual job retained")
	var old:int=c._sites[1].auto_person
	send(c,{"type":"station","person":old,"site":1})
	c.step_tick()
	check(not c._station.has(1) and not c._sites[1].auto_staff,"manual removal")
	for t in 230:
		c.step_tick()
		for worker in c._station.size():
			if c._task[worker]==c.FOOD and c._target[worker]>=c._nodes.size() and c._mode[worker]!=c.CARRY:
				check(false,"vacant field stays vacant")
				return
	check(c._sites[1].stock>0,"crop ready for next shift")
	var corrupt:Dictionary=c.export_state()
	corrupt.sites[1].auto_person=6
	check(not c.import_state(corrupt),"reject fake worker")
	check(not c.enqueue_command(c._tick,1,{"type":"auto_staff","site":1,"enabled":1}),"validate toggle")

func simultaneous(cfg:Dictionary):
	# A tie in completion is rare. Supply two valid sites, finish them in
	# reverse worker order and reserve all except one worker and the builder.
	var c=fresh(cfg)
	for p in [Vector2i(0,9),Vector2i(-8,0)]:
		check(c._zone("garden",p.x,p.y)=="","fixture site")
		c._add_site("garden",p,false)
	for i in [0,1,4,5]: send(c,{"type":"assign","person":i,"job":"wood"})
	c.step_tick()
	for i in 6: c._release(i)
	for j in [2,1]:
		var site:Dictionary=c._sites[j]
		site.work=int(c._types.garden.ticks)*c.PERCENT-1
		c._target[3]=j
		c._task[3]=c.WORK
		c._mode[3]=c.BUILD
		c._work_site(3)
	c.staffing.step(c)
	var s:Dictionary=c.read_snapshot()
	check(s.buildings[1].workers.size()==1 and s.buildings[2].staff_waiting,"tie by site ID")
	check(c._has_builder(),"free builder")
	replay(c)
	send(c,{"type":"assign","person":4,"job":"auto"})
	c.step_tick()
	check(c._station[4]==2 and c._has_builder(),"refill after release")
	check(c._station[6]==-1 and c._station[7]==-1,"never recruit guards")
	replay(c)

func transport(cfg:Dictionary):
	# All except Oskar and a builder have explicit jobs. Oskar is eligible,
	# but his current log must still arrive at the originally chosen depot.
	var c=fresh(cfg)
	build(c,"garden",0,9)
	var worker:int=c._sites[1].auto_person
	send(c,{"type":"station","person":worker,"site":1})
	for i in [0,1,3,4]: send(c,{"type":"assign","person":i,"job":"food"})
	for t in 950:
		c.step_tick()
		if c._amount[5]>0 and c._distance(5,Vector2i.ZERO)>8000: break
	var load_size:int=c._amount[5]
	var before:int=c._delivered[5]
	var dest:int=c._goal[5]
	check(load_size>0 and c._task[5]==c.WOOD,"real transport")
	send(c,{"type":"auto_staff","site":1,"enabled":true})
	c.step_tick()
	check(c._station[5]==1 and c._amount[5]==load_size and c._goal[5]==dest and c._mode[5]==c.CARRY,"retain load and destination")
	replay(c)
	for t in 600:
		if c._amount[5]==0: break
		c.step_tick()
	check(c._delivered[5]==before+load_size and c._station[5]==1,"deposit before reassignment")

func _test():
	var cfg:=Data.next_valley()
	if cfg.is_empty():
		printerr("V7 data unavailable")
		quit(1)
		return
	opening(cfg)
	simultaneous(cfg)
	transport(cfg)
	for old in [Data.definitions(),Data.current()]:
		var c=fresh(old)
		build(c,"garden",0,9)
		check(not c._station.has(1) and not c.export_state().has("staffing"),"legacy manual stations")
		check(not c.enqueue_command(c._tick,0,{"type":"auto_staff","site":1,"enabled":true}),"legacy command")
		replay(c)
	print("V7 staffing: ",checks," checks, ",failed," failed")
	quit(1 if failed else 0)
