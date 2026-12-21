extends SceneTree
## Controlled fixtures use a real scheduled wave on a clear lane of the
## current map, and real queued guard orders. No player saves are opened.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const Data=preload("res://pursuit_data.gd")
var checks:=0
var failures:=0
var cfg:Dictionary
var lane:Vector2i

func _init():
	call_deferred("_test")

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<12: printerr("FAIL ",label)

func fresh(defs:Dictionary):
	var c=Sim.new()
	check(c.initialize(731,defs),"init")
	return c

func _lane(c)->Vector2i:
	for z in range(int(c._map.min_z)+4,int(c._map.max_z)-1):
		for x in range(int(c._map.min_x)+1,int(c._map.max_x)-12):
			var start:=Vector2i(x,z)
			if absi(z)<14: continue
			var free:=true
			for k in 13:
				var cell:=start+Vector2i(k,0)
				for dz in range(-3,2):
					if not c._grid.open(cell+Vector2i(0,dz)): free=false
				for path in c._cfg.forest_paths:
					if absi(z-int(path[0][1]))<7 and absi(cell.x-int(path[0][0]))<10: free=false
			if free: return start
	check(false,"test lane")
	return Vector2i.ZERO

func put(c,i:int,p:Vector2i):
	c._x[i]=p.x*1000
	c._z[i]=p.y*1000
	c._next[i]=c._grid.index(p)
	c._goal[i]=c._next[i]
	c._guards[i].cool=2000

func wave(kind:String):
	var defs:=cfg.duplicate(true)
	var first:Dictionary=defs.campaign.waves[0]
	first.day=1
	first.minute=int(defs.campaign.opening_minute)+1
	first.counts=[0,0,0]
	first.counts[["walker","runner","brute"].find(kind)]=1
	defs.campaign.gates=[[lane.x,lane.y]]
	var c=fresh(defs)
	put(c,6,lane+Vector2i.RIGHT*(int(defs.pursuit.types[kind].sight_mm)/1000))
	for tick in int(defs.campaign.minute_ticks): c.step_tick()
	return c

func cold(c):
	var copy=fresh(c._cfg)
	var state:Dictionary=c.export_state()
	var ok:bool=copy.import_state(bytes_to_var(var_to_bytes(state)))
	check(ok,"cold import at "+str(c._tick))
	check(ok and copy.read_snapshot()==c.read_snapshot(),"cold snapshot")
	check(c.export_state()==state,"snapshot is pure")
	return copy

func check_phases(kind:String):
	var c=wave(kind)
	var j:int=cfg.forest_paths.size()
	var stats:Dictionary=cfg.pursuit.types[kind]
	c.step_tick()
	var copy=cold(c)
	for stage in ["warn","sprint","recover"]:
		var length:=int(stats[stage+"_ticks"])
		for age in length:
			var row:Dictionary=c._wanderer(j)
			check(row.ability==stage and row.ability_ticks==length-age and row.ability_duration==length,kind+" "+stage+" clock "+str(age))
			if stage=="warn": check(not row.walking and row.pos==Vector2(lane),"warning holds position")
			if stage=="sprint": check(row.walking and row.stride_mm==stats.sprint_mm,"distinct sprint stride")
			if stage=="recover": check(row.stride_mm<=stats.recover_mm,"recovery stride")
			if age==length/2:
				copy=cold(c)
				if stage=="sprint": corrupt(c,j)
			c.step_tick()
			copy.step_tick()
			check(c.export_state()==copy.export_state() and c.read_events()==copy.read_events(),"exact replay "+kind)
	check(c._wanderer(j).ability=="","no repeated sprint on continuous sight")

func corrupt(c,j:int):
	var state:Dictionary=c.export_state()
	for key in ["phase","remaining","focus","memory","trace","speed"]:
		var bad:Dictionary=state.duplicate(true)
		bad.mob[key][j]=999999
		check(not c.import_state(bad) and c.export_state()==state,"reject bad "+key)
	var missing:Dictionary=state.duplicate(true)
	missing.mob.erase("focus")
	check(not c.import_state(missing) and c.export_state()==state,"required columns")

func sight():
	var j:int=cfg.forest_paths.size()
	var c=wave("runner")
	var wall:=lane+Vector2i(2,0)
	c._grid.block(wall,Vector2i.ZERO)
	c.step_tick()
	check(c._wanderer(j).ability=="" and c.horde.focus[j]==-1,"solid wall")
	check(not c.horde._visible(c,(wall+Vector2i.LEFT)*1000,(wall+Vector2i.DOWN)*1000),"diagonal crack")
	c=wave("runner")
	c.barriers._gates[wall]=true
	c.barriers._tiles[wall]={"kind":"gate","opened":-1,"until":-1}
	check(not c.horde._visible(c,lane*1000,(wall+Vector2i.RIGHT)*1000),"closed gate")
	c.barriers._tiles[wall].opened=c._tick-int(c.barriers.rules.gate_ticks)
	c.barriers._tiles[wall].until=c._tick+1
	check(c.horde._visible(c,lane*1000,(wall+Vector2i.RIGHT)*1000),"open gate")
	for wait in [2, int(cfg.pursuit.types.runner.warn_ticks)+2]:
		c=wave("runner")
		for k in wait: c.step_tick()
		var seen:int=c.horde.trace[j]
		put(c,6,lane+Vector2i(12,0))
		c.step_tick()
		check(c._wanderer(j).ability=="recover" and c.horde.trace[j]==seen and c.horde.focus[j]==-1,"loss of sight")
		var copy=cold(c)
		for k in int(cfg.pursuit.types.runner.recover_ticks):
			c.step_tick()
			copy.step_tick()
		check(c.export_state()==copy.export_state() and c._wanderer(j).ability=="search","last known cell replay")
	c=wave("runner")
	c.step_tick()
	c.horde.hit(c,j)
	c.step_tick()
	check(c._wanderer(j).ability=="recover" and not c._wanderer(j).walking,"stagger cancels warning")
	c._strike(j,6,int(c._foes[j].hp))
	c.horde.hit(c,j)
	c.step_tick()
	check(c._wanderer(j).ability=="","death clears intent")
	cold(c)

func patrol():
	var defs:=cfg.duplicate(true)
	defs.forest_paths[0]=[[lane.x,lane.y],[lane.x+1,lane.y]]
	defs.campaign.caches[0].point=[lane.x+9,lane.y-2]
	var c=fresh(defs)
	var quiet=fresh(defs)
	for s in [c,quiet]: put(s,6,lane+Vector2i(9,0))
	check(c.enqueue_command(0,1,{"type":"search","person":6,"cache":0}),"search command")
	c.step_tick()
	quiet.step_tick()
	check(c._wanderer(0).ability=="search" and not quiet._wanderer(0).active,"sound alone starts search")
	check(c.enqueue_command(c._tick,2,{"type":"stop","person":6}),"end search")
	c.step_tick()
	put(c,6,c._point(cfg.people[6].start))
	var copy=cold(c)
	var max_move:=0
	for tick in 450:
		var p:Vector2i=c._enemy_pos(0)
		c.step_tick()
		copy.step_tick()
		max_move=maxi(max_move,absi(c._enemy_pos(0).x-p.x))
	check(c.export_state()==copy.export_state(),"return replay")
	check(not c._wanderer(0).active and max_move<=int(cfg.campaign.types.walker.speed)+int(cfg.balance.zombie_mm),"patrol resumed without teleport")
	var shop:={"kind":"smith","pos":lane+Vector2i(6,0)}
	c._sites.append(shop)
	c._event("craft",shop.pos*1000)
	var sounds:Array=c.horde._sounds(c)
	check(sounds.size()==1 and Vector2i(sounds[0].x,sounds[0].y)==c._entrance(shop)*1000,"indoor sound at entrance")

func guards():
	var old:=Config.definitions()
	var c=fresh(cfg)
	var v5=fresh(old)
	check(not v5.export_state().mob.has("phase") and not v5._wanderer(0).has("ability"),"V5 unchanged")
	check(not v5.import_state(c.export_state()) and not c.import_state(v5.export_state()),"V5/V6 isolation")
	for rank in [0,5]:
		c=fresh(cfg)
		var rate:=int(cfg.balance.guard_speed)+(int(cfg.balance.sprint) if rank else 0)
		var base:=int(old.balance.guard_speed)+(int(old.balance.sprint) if rank else 0)
		check((999+rate)/rate<(999+base)/base,"faster grid travel")
		var slots:Array=c.formation(lane+Vector2i(6,0),2)
		for n in 2:
			var id:=6+n
			put(c,id,lane+Vector2i(n,0))
			c._guards[id].xp=rank*int(cfg.balance.rank_step)
			check(c.enqueue_command(0,n,{"type":"move","person":id,"point":slots[n]}),"group order")
		c.step_tick()
		check(c._x[6]==lane.x*1000+rate and c._x[7]==(lane.x+1)*1000+rate,"rank stride")
		for k in 64: c.step_tick()
		for n in 2: check(Vector2i(c._x[n+6],c._z[n+6])==slots[n]*1000,"formation reached")

func _test():
	cfg=Config.current()
	check(cfg.has("pursuit"),"V6 pursuit")
	var bad:Dictionary=cfg.pursuit.duplicate(true)
	bad.types.runner.warn_ticks=0
	check(not Data._valid(bad,cfg),"invalid timing")
	lane=_lane(fresh(cfg))
	guards()
	for kind in ["walker","runner","brute"]: check_phases(kind)
	sight()
	patrol()
	print("Pursuit: ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
