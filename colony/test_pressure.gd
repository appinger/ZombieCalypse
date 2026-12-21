extends SceneTree
## Real probability draws, cold saves around the warning and a repeatable
## two-choke crowd fixture. All modifications are in memory.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const Grid=preload("res://colony/grid.gd")
const DRAWS:=10000
var failures:=0

func _init():
	call_deferred("_test")

func check(ok:bool,label:String):
	if ok: return
	failures+=1
	if failures<12: printerr("FAIL ",label)

func fresh(defs:Dictionary):
	var c=Sim.new()
	check(c.initialize(731,defs),"init")
	return c

func samples(defs:Dictionary):
	# Only the settlement footprint varies. Feed the very same RNG sequence
	# to the actual scheduler and undo successful insertions between trials.
	for kind in ["small","compact","spread"]:
		var c=fresh(defs)
		var scheduler=c.attention
		c._tick=scheduler.starts+1
		c.completed=0
		while c.horde.waves[c.completed].at<c._tick: c.completed+=1
		if kind!="small":
			for point in [Vector2i(-8,-8),Vector2i(0,-8),Vector2i(8,-8),Vector2i(-8,0),Vector2i(8,0),Vector2i(0,8),Vector2i(8,8)]:
				c._sites.append({"pos":point})
		if kind=="spread": c._sites.back().pos=Vector2i(30,8)
		var info:Dictionary=scheduler.projection(c)
		var nominal:Array=c.horde.plan.duplicate()
		var strikes:=0
		for trial in DRAWS:
			scheduler.quiet=int(scheduler.rules.period)-1
			scheduler.step(c)
			if scheduler.history.is_empty(): continue
			strikes+=1
			check(scheduler.history.back().count==info.group,"forecast size")
			c.horde.plan=nominal.duplicate()
			c.horde.waves=scheduler.nominal.duplicate(true)
			scheduler.history.clear()
			c.events.clear()
		var observed:=100.0*strikes/DRAWS
		var expected:=100.0*int(info.points)/(int(info.points)+int(scheduler.rules.weight))
		print("V%d %s: %d/%d, expected %.3f%%, observed %.3f%%"%[c._version(),kind,strikes,DRAWS,expected,observed])
		check(is_equal_approx(info.percent,expected) and absf(observed-expected)<=2.0,"risk "+kind)

func cold(c,state:Dictionary):
	var copy=fresh(c._cfg)
	var ok:bool=copy.import_state(bytes_to_var(var_to_bytes(state)))
	check(ok,"cold alert "+str(c._tick))
	return copy

func warning(defs:Dictionary):
	# Bring the first wave and first eligible risk check forward. Keep the
	# actual warning, arrival interval, group generator and cooldown.
	var cfg:=defs.duplicate(true)
	cfg.attention.first_day=1
	cfg.campaign.waves[0].day=1
	cfg.campaign.waves[0].minute=int(cfg.campaign.opening_minute)+1
	cfg.campaign.waves[0].counts=[1,0,0]
	var start:Array=cfg.people[6].start
	cfg.campaign.gates=[[int(start[0]),int(start[1])+3]]
	var c=fresh(cfg)
	for k in 3000:
		if c.attention.quiet==int(cfg.attention.period)-1: break
		c.step_tick()
	if c.completed!=1 or c.attention.quiet!=int(cfg.attention.period)-1:
		check(false,"first risk window")
		return
	# A completed, unstaffed lookout changes the forecast without making
	# any deliveries or disturbing the two patrol guards in the fixture.
	var p:=Vector2i(0,-9)
	check(c._zone("tower",p.x,p.y)=="","lookout placement")
	c._add_site("tower",p,true)
	c._sites.back().work=int(cfg.catalog.tower.ticks)*c.PERCENT
	c.attention.rng=int(cfg.attention.weight)+2
	var replay=cold(c,c.export_state())
	c.step_tick()
	replay.step_tick()
	check(c.export_state()==replay.export_state(),"check after cold start")
	if c.attention.history.is_empty():
		check(false,"scheduled group")
		return
	var planned:Dictionary=c.attention.history.back().duplicate()
	var saved:Dictionary=c.export_state()
	var paused=cold(c,saved)
	for k in 12: paused.read_snapshot()
	check(paused.export_state()==saved,"pause is pure")
	# No public demolition command in the historical build. Remove the
	# unoccupied final site in the fixture via the normal import validator.
	var reduced:=saved.duplicate(true)
	reduced.sites.pop_back()
	reduced.paused_jobs.resize(reduced.sites.size())
	var smaller=cold(c,reduced)
	check(smaller.attention.projection(smaller).group<planned.count,"future forecast reflects removal")
	var initial_count:int=c._foes.size()
	var arrivals:=[]
	var duration:=int(planned.at)-int(c._tick)+(int(planned.count)-1)*int(cfg.attention.interval)+8
	for block in (duration+3)/4:
		if block==int(cfg.attention.warning)/8:
			paused=cold(c,c.export_state())
			check(paused.attention.projection(paused).incoming==planned.count,"mid-warning cold load")
		for k in 4:
			c.step_tick()
			smaller.step_tick()
			if c._foes.size()>initial_count+arrivals.size(): arrivals.append(c._tick-1)
			check(c._foes.size()==smaller._foes.size() and c.attention.save()==smaller.attention.save(),"announced schedule is fixed")
		for k in 4: paused.step_tick()
		check(paused.horde.save()==c.horde.save() and paused.attention.save()==c.attention.save(),"four ticks per frame")
	check(c.export_state()==paused.export_state(),"exact future")
	check(arrivals.size()==planned.count,"arrival count")
	for i in arrivals.size(): check(arrivals[i]==planned.at+i*int(cfg.attention.interval),"arrival tick")
	var rng:int=c.attention.rng
	for tick in 3600:
		c.step_tick()
		smaller.step_tick()
		if c.attention.rng!=rng or smaller.attention.rng!=rng: break
	check(c.attention.rng!=rng and c.attention.rng==smaller.attention.rng,"next draw unchanged by removal")
	print("V%d warning saved at %d, arrivals "%[c._version(),saved._tick],arrivals,", next draw ",c._tick)

func bottlenecks(defs:Dictionary):
	# A shared field through two offset, one-cell openings. Discharge actors
	# once they have fully crossed the second opening, as at a map exit.
	var c=fresh(defs)
	c._grid=Grid.new(c._map)
	var right:=int(c._map.max_x)-11
	var left:=right-13
	for gap in [Vector2i(right,5),Vector2i(left,-5)]:
		c._grid.block_box(Vector2i(gap.x,c._map.min_z),gap+Vector2i.UP)
		c._grid.block_box(gap+Vector2i.DOWN,Vector2i(gap.x,c._map.max_z))
	for g in c._guards.values(): g.hp=0
	var h=c.horde
	h.living.clear()
	for k in 100:
		var point:=Vector2i(right+1+k%10,k/10)
		h._add(point*1000,c._grid.index(point),c._grid.index(Vector2i(left-5,-5)))
		c._foes.append({"hp":int(h.spec(h.living.back()).hp),"return_at":0,"attack":0})
	var overlap:=0
	var last_exit:=0
	for tick in 6500:
		h.step(c)
		c._tick+=1
		var occupied:={}
		for j in h.living.duplicate():
			var p:Vector2i=h.pos(j)
			if occupied.has(p): overlap+=1
			occupied[p]=true
			if p.x<=(left-2)*1000:
				last_exit=c._tick
				h.living.erase(j)
		if h.living.is_empty() or c._tick-last_exit>1300: break
	print("Bottlenecks: ",100-h.living.size()," crossed, ",overlap," stacked positions in ",c._tick," ticks")
	check(h.living.is_empty() and not overlap,"100 clear both bottlenecks without stacking")

func assault(defs:Dictionary):
	# All three kinds enter through the same gate in consecutive ticks.
	# Their spawn order must survive a cold load with the gate still full.
	var cfg:=defs.duplicate(true)
	var first:Dictionary=cfg.campaign.waves[0]
	first.day=1
	first.minute=int(cfg.campaign.opening_minute)+1
	first.interval=1
	first.counts=[5,4,3]
	cfg.campaign.gates=[cfg.campaign.gates[0]]
	var c=fresh(cfg)
	for g in c._guards.values(): g.cool=3000
	for tick in int(cfg.campaign.minute_ticks)+6: c.step_tick()
	var copy=cold(c,c.export_state())
	var struck:=false
	for k in 2300:
		c.step_tick()
		copy.step_tick()
		if k<60:
			var occupied:={}
			for j in c.horde.living:
				if c.horde.next[j]<0: continue
				var p:Vector2i=c.horde.pos(j)
				check(not occupied.has(p),"congested arrival")
				occupied[p]=true
		if c.integrity<int(c.rules.integrity):
			struck=true
			break
	check(struck and c._foes.size()==cfg.forest_paths.size()+12,"attack reaches the camp")
	check(c.export_state()==copy.export_state(),"replay through congested arrival and attack")

func _test():
	if "--chokes" not in OS.get_cmdline_user_args():
		for defs in [Config.definitions(),Config.current()]:
			samples(defs)
			warning(defs)
		assault(Config.current())
	bottlenecks(Config.current())
	print("Pressure failures: ",failures)
	quit(1 if failures else 0)
