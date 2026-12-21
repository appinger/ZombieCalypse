extends SceneTree
## Real patrols and a single timed wave. All checkpoints stay in memory.
const Data=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
const Hud=preload("res://play_hud.gd")
var checks:=0
var failures:=0

func _init(): _run.call_deferred()

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<12: printerr("FAIL ",label)

func fresh(cfg:Dictionary):
	var c:=Sim.new()
	check(c.initialize(731,cfg),"init")
	return c

func reload_sim(c):
	var copy=fresh(c._cfg)
	var state:Dictionary=c.export_state()
	check(copy.import_state(bytes_to_var(var_to_bytes(state))),"restore at "+str(c._tick))
	check(copy.read_snapshot()==c.read_snapshot(),"same view at "+str(c._tick))
	check(c.export_state()==state,"view is pure")
	return copy

func advance(c,steps:int):
	for n in steps: c.step_tick()

func pressure():
	var cfg:=Data.dawn()
	var c=fresh(cfg)
	var raids=c.horde.incursions
	for pair in [[1,0],[5,0],[6,1],[11,1],[12,2],[19,2],[20,3]]:
		check(raids.level(pair[0],24)==pair[1],"risk tier "+str(pair))
	var interval:int=cfg.incursions.interval_ticks
	advance(c,interval+20)
	check(c.read_snapshot().threats==0 and raids.charge==0,"quiet opening")
	var old:Dictionary=c.export_state()
	old.erase("incursions")
	check(fresh(cfg).import_state(old),"pre-change V8 save")
	var legacy=fresh(Data.next_valley())
	check(legacy.horde.incursions==null and not legacy.import_state(old),"separate V7")
	c.expeditions.noise=5
	c.expeditions.refresh(c)
	advance(c,interval-1)
	var before:Dictionary=c.export_state()
	for n in 12: c.preview_risk(Vector2i(12,4))
	check(before==c.export_state() and c.read_snapshot().risk.marching==0,"preview cannot wake patrols")
	var twin=reload_sim(c)
	var p:Vector2i=c._patrol_pos(0)
	c.step_tick()
	twin.step_tick()
	var s:Dictionary=c.read_snapshot()
	check(s.risk.marching==1 and s.threats==1 and s.zombies.size()==cfg.forest_paths.size(),"one real patrol, no new spawn")
	check(c.horde.pos(0).distance_to(p)<=cfg.incursions.approach_mm,"no teleport from route")
	check(c.attention.rng==before.attention.rng and not c.attention.busy(c),"no draw or raid suppression")
	check(c.export_state()==twin.export_state(),"same activation after reload")
	twin=reload_sim(c)
	var max_speed:=0
	for n in 500:
		c.step_tick()
		twin.step_tick()
		max_speed=maxi(max_speed,c.horde.speed[0])
	check(max_speed==int(cfg.incursions.approach_mm) and max_speed<int(cfg.campaign.types.walker.speed),"slow approach")
	check(c.horde.pos(0).length_squared()<p.length_squared(),"heads towards settlement")
	check(c.export_state()==twin.export_state(),"mid-march replay")
	c.expeditions.noise=19
	c.expeditions.refresh(c)
	advance(c,interval/3+1)
	check(raids.marching.count(1)==2,"second patrol staggered")
	advance(c,interval/3+1)
	check(raids.marching.count(1)==3,"high risk third patrol")
	var bad:Dictionary=c.export_state()
	bad.incursions.marching[0]=2
	check(not twin.import_state(bad),"reject malformed patrol marker")
	bad=c.export_state()
	bad.incursions.rules="different"
	check(not twin.import_state(bad),"reject rule mismatch")
	c._foes[0].hp=0
	c.horde.hit(c,0)
	check(not raids.is_marching(0),"dead patrol releases slot")

func wave(gate:Vector2i,worker:Vector2i,guard:Vector2i,slow:=false):
	var cfg:=Data.dawn()
	if slow:
		# Keep the worker within reach through several strikes for the
		# injury/recovery case, while leaving the actual flight order intact.
		cfg.evacuation.run_mm=1
		cfg.evacuation.carry_mm=1
	cfg.campaign.waves[0].day=1
	cfg.campaign.waves[0].minute=int(cfg.campaign.opening_minute)+1
	cfg.campaign.waves[0].counts=[1,0,0]
	cfg.campaign.gates=[[gate.x,gate.y]]
	cfg.people[0].start=[worker.x,worker.y]
	cfg.people[6].start=[guard.x,guard.y]
	var c=fresh(cfg)
	c._guards[6].cool=2000
	c._guards[7].cool=2000
	c._timer[0]=int(c._b.retry_ticks)
	check(c.enqueue_command(0,0,{"type":"build","kind":"garden","x":0,"z":9}),"garden order")
	advance(c,int(cfg.campaign.minute_ticks)+1)
	check(c._sites.size()==2 and c._foes.size()==cfg.forest_paths.size()+1,"one live wave")
	return c

func closest():
	var c=wave(Vector2i(0,13),Vector2i(0,12),Vector2i(2,13))
	var j:int=c._cfg.forest_paths.size()
	check(c.horde.swing[j]>=0 and c.horde.victim[j]==0,"nearest worker before guard and wall")
	advance(c,int(c.rules.windup_ticks))
	check(c.read_snapshot().people[0].state=="fleeing" and c.horde.incursions.injury[0]==0,"worker dodges during windup")
	c=wave(Vector2i(0,13),Vector2i(0,12),Vector2i(2,13),true)
	var twin=reload_sim(c)
	for sim in [c,twin]:
		for n in 60:
			if not sim.horde.incursions.down(0): sim._timer[0]=int(sim._b.retry_ticks)
			sim.step_tick()
	check(c.horde.incursions.down(0) and c.read_snapshot().people[0].state=="injured","worker disabled")
	var hud:=Hud.new()
	root.add_child(hud)
	hud.setup(c._cfg.catalog,c._cfg)
	hud.sync(c.read_snapshot(),{"selected_person":0})
	check(hud._activity.text.begins_with("Erholt sich") and hud._meter.value==0.,"worker recovery visible")
	hud.queue_free()
	check(c._guards[6].hp==c._b.guard_health and c.integrity==c.rules.integrity,"only the actual target was hit")
	check(c.export_state()==twin.export_state(),"worker strike replay")
	twin=reload_sim(c)
	c=wave(Vector2i(0,13),Vector2i(-1,13),Vector2i(1,13))
	check(c.horde.victim[j]==0,"stable tie by ID")
	c=wave(Vector2i(0,13),Vector2i(-2,13),Vector2i(1,13))
	check(c.horde.victim[j]==6,"closer guard")
	check(c.enqueue_command(c._tick,1,{"type":"move","person":6,"point":Vector2i(5,13)}),"dodge")
	advance(c,int(c.rules.windup_ticks))
	check(c._guards[6].hp==c._b.guard_health,"recheck reach at impact")

func buildings():
	var c=wave(Vector2i(0,12),Vector2i(2,12),Vector2i(1,12))
	var j:int=c._cfg.forest_paths.size()
	check(c.horde.swing[j]>=0 and c.horde.victim[j]==-2,"near wall beats closer-than-centre guard")
	var twin=reload_sim(c)
	for sim in [c,twin]: advance(sim,int(c.rules.windup_ticks))
	check(c.horde.incursions.damage[1]==c.horde.spec(j).damage and c.integrity==c.rules.integrity,"damage stays local")
	check(c.export_state()==twin.export_state(),"wall strike replay")
	for n in 200:
		if c._damaged(1): break
		c.step_tick()
	check(c._damaged(1) and c.read_snapshot().buildings[1].repair_seconds>0,"disabled site under repair")
	var hud:=Hud.new()
	root.add_child(hud)
	hud.setup(c._cfg.catalog,c._cfg)
	hud.sync(c.read_snapshot(),{"selected_building":1})
	check(hud._activity.text.begins_with("Reparatur") and "LP" in hud._crew_type.text,"repair visible on site")
	hud.queue_free()
	var snapshot:Dictionary=c.export_state()
	var bad:=snapshot.duplicate(true)
	bad.incursions.damage[0]=1
	check(not c.import_state(bad) and c.export_state()==snapshot,"invalid damage rejected atomically")
	twin=reload_sim(c)
	for sim in [c,twin]:
		sim._strike(j,-1,sim._foes[j].hp)
		sim.horde.hit(sim,j)
		advance(sim,200)
		check(sim._sites[1].work==0,"construction paused during repair")
		advance(sim,int(sim._cfg.incursions.repair_ticks))
		check(not sim._damaged(1) and sim._sites[1].work>0,"repair resumes work")
	check(c.export_state()==twin.export_state(),"identical after repairs")

func cabin():
	var cfg:=Data.dawn()
	cfg.campaign.waves[0].day=1
	cfg.campaign.waves[0].minute=int(cfg.campaign.opening_minute)+600
	cfg.campaign.waves[0].counts=[1,0,0]
	cfg.campaign.gates=[[12,1]]
	var c=fresh(cfg)
	c._guards[7].cool=4000
	check(c.enqueue_command(0,0,{"type":"build","kind":"cabin","x":8,"z":1}),"cabin order")
	advance(c,600*int(cfg.campaign.minute_ticks)+1)
	var j:int=cfg.forest_paths.size()
	check(c._sites.size()==2 and c._sites[1].ready,"completed home")
	check(c.horde.victim[j]==-2 and c.horde.swing[j]>=0,"approach from east attacks the house")
	advance(c,int(c.rules.windup_ticks))
	check(c.horde.incursions.damage[1]>0 and c.integrity==c.rules.integrity,"home takes the hit, tent untouched")
	reload_sim(c)

func _run():
	pressure()
	closest()
	buildings()
	cabin()
	print("INCURSIONS ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
