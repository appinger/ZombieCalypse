extends SceneTree
## V6 tactical and research regressions. Use in-memory fixtures, real orders,
## snapshots and binary round trips. No campaign files are accessed.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
var cfg:Dictionary
var checks:=0
var failures:=0
var sequence:=0

func _init():
	call_deferred("_test")

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<=15: printerr("FAIL ",label)

func fresh(settings:Dictionary):
	var c=Sim.new()
	check(c.initialize(731,settings),"init")
	return c

func cold(c):
	var second=fresh(c._cfg)
	var state:Dictionary=c.export_state()
	check(second.import_state(bytes_to_var(var_to_bytes(state))),"cold restore")
	check(second.export_state()==state,"restored state")
	check(second.read_snapshot()==c.read_snapshot(),"restored snapshot")
	return second

func issue(c,cmd:Dictionary):
	sequence+=1
	check(c.enqueue_command(c._tick,sequence,cmd),cmd.type)

func place(c,i:int,p:Vector2i):
	c._x[i]=p.x*1000
	c._z[i]=p.y*1000
	c._next[i]=c._grid.index(p)
	c._goal[i]=c._next[i]

func centre(c)->Vector2i:
	for z in range(int(cfg.map.min_z)+6,int(cfg.map.max_z)-6):
		for x in range(int(cfg.map.min_x)+6,int(cfg.map.max_x)-6):
			var open:=true
			for i in range(-5,6):
				for j in range(-4,5):
					if not c._grid.open(Vector2i(x+i,z+j)):
						open=false
						break
				if not open: break
			for p in cfg.campaign.gates:
				if c._point(p).distance_to(Vector2i(x,z))<8: open=false
			if open: return Vector2i(x,z)
	check(false,"room for controlled corridor")
	return Vector2i.ZERO

func formation():
	var gate:=centre(fresh(cfg))
	var settings:=cfg.duplicate(true)
	for sign_x in [-1,1]:
		settings.valley.blocked.append({"point":[gate.x+sign_x*3,gate.y],"extent":[2,0],"kind":"rock","height":3.})
	var c=fresh(settings)
	# Symmetric approaches force both guards to share a one-cell passage.
	var goal:=gate+Vector2i(0,4)
	var slots:Array=c.formation(goal,2)
	check(slots.size()==2 and slots[0]!=slots[1],"distinct destinations")
	for n in 2:
		var id:=6+n
		place(c,id,gate+Vector2i(n*2-1,-4))
		c._guards[id].cool=2000
		issue(c,{"type":"team","number":2,"include":true,"person":id})
		issue(c,{"type":"move","person":id,"point":slots[n]})
	c.step_tick()
	var state:Dictionary=c.read_snapshot()
	var routes:=[]
	for n in 2:
		var person:Dictionary=state.people[n+6]
		var route:PackedVector2Array=person.route
		check(person.guard.groups==2,"team assignment")
		check(route[0]==Vector2(c._grid.point(c._next[n+6])) and route[-1]==Vector2(slots[n]),"confirmed endpoints")
		check(route.has(Vector2(gate)),"preview passes through gap")
		for cell in route: check(c._grid.open(Vector2i(cell)),"route on open ground")
		routes.append(route.duplicate())
		route.clear()
		check(c.read_snapshot().people[n+6].route==routes[n],"detached route")
	var mirror=cold(c)
	var passes:=[-1,-1]
	var closest:=10000
	for tick in 160:
		c.step_tick()
		mirror.step_tick()
		for n in 2:
			var id:=6+n
			var waypoint:=Vector2(c._grid.point(c._next[id]))
			if routes[n].size()>1 and routes[n][1]==waypoint: routes[n].remove_at(0)
			check(routes[n][0]==waypoint,"movement follows preview")
			if Vector2i(c._x[id],c._z[id])==gate*1000: passes[n]=tick
		closest=mini(closest,absi(c._x[6]-c._x[7])+absi(c._z[6]-c._z[7]))
		if not c._guards[6].moving and not c._guards[7].moving: break
	for n in 2:
		var p:Dictionary=c.read_snapshot().people[n+6]
		check(p.pos==Vector2(slots[n]) and not p.has("route"),"re-formed at destination")
	check(passes.min()>=0,"both crossed")
	check(passes[0]!=passes[1] and closest>0,"separate movement through choke")
	check(c.export_state()==mirror.export_state(),"formation replay")
	print("Formation at ",gate,": crossing ticks ",passes,", minimum L1 spacing ",closest," mm")

func orders():
	var c=fresh(cfg)
	issue(c,{"type":"escort","person":6,"target":7})
	issue(c,{"type":"escort","person":7,"target":6})
	for k in int(cfg.squad.escort_interval): c.step_tick()
	var s:Dictionary=c.read_snapshot()
	check(s.people[6].guard.escort==7 and s.people[7].guard.escort==-1,"no escort cycle")
	check(s.people[6].guard.moving and s.people[6].route.size()>0,"escort follows")
	var second=cold(c)
	for t in 100:
		c.step_tick()
		second.step_tick()
	check(c.export_state()==second.export_state(),"escort replay")
	check(c._distance(6,c._grid.point(c._next[7]))<=cfg.squad.escort_distance_mm,"escort catches up")
	issue(c,{"type":"stop","person":6})
	c.step_tick()
	check(c._guards[6].escort==-1 and not c._guards[6].moving,"stop overrides escort")
	issue(c,{"type":"escort","person":6,"target":7})
	issue(c,{"type":"rally","person":6})
	c.step_tick()
	var entrance:Vector2i=c._entrance(c._sites[0])
	check(c._guards[6].escort==-1 and c.read_snapshot().people[6].route[-1]==Vector2(entrance),"rally destination")
	for k in 100: c.step_tick()
	check(c._distance(6,entrance)==0,"rally arrives")
	check(not c.enqueue_command(c._tick,999,{"type":"escort","person":6,"target":6}),"reject self escort")
	issue(c,{"type":"training","person":6,"skill":"scout"})
	c.step_tick()
	check(c._guards[6].talent=="","rank required")
	for i in [6,7]: c._guards[i].xp=int(cfg.squad.talent_rank)*int(cfg.balance.rank_step)
	for skill in ["scout","medic"]: issue(c,{"type":"training","person":6,"skill":skill})
	issue(c,{"type":"training","person":7,"skill":"stamina"})
	issue(c,{"type":"move","person":7,"point":Vector2i(4,5)})
	c.step_tick()
	check(c._guards[6].talent=="scout" and c._guards[7].talent=="stamina","training is permanent")
	check(c._z[7]==3000+int(cfg.balance.guard_speed)+int(cfg.squad.endurance_mm),"stamina stride")
	cold(c)
	var medic=fresh(cfg)
	medic._guards[6].xp=int(cfg.squad.talent_rank)*int(cfg.balance.rank_step)
	medic._guards[6].hp=20
	medic.stores.meds=1
	issue(medic,{"type":"training","person":6,"skill":"medic"})
	medic.step_tick()
	check(medic._guards[6].hp==20+int(cfg.campaign.med_heal)+int(cfg.squad.care_bonus) and not medic.stores.meds,"medic bonus")
	var scout=fresh(cfg)
	scout._tick=(int(cfg.watch.dusk)-int(cfg.campaign.opening_minute))*int(cfg.campaign.minute_ticks)
	var reach:=int(cfg.watch.scout)+int(cfg.squad.scout_bonus)
	var edge:Vector2i=scout._point(cfg.people[6].start)+Vector2i.DOWN*reach
	scout._guards[6].xp=int(cfg.squad.talent_rank)*int(cfg.balance.rank_step)
	check(not probe(scout,edge),"untrained night range")
	issue(scout,{"type":"training","person":6,"skill":"scout"})
	scout.step_tick()
	check(probe(scout,edge) and not probe(scout,edge+Vector2i.DOWN),"trained night range")

func probe(c,p:Vector2i)->bool:
	# Put a real, living patrol actor at a test location and inspect the
	# same snapshot flag consumed by the renderer and tactical map.
	c.horde.next[0]=c._grid.index(p)
	c.horde.goal[0]=c.horde.next[0]
	c.horde.x[0]=p.x*1000
	c.horde.z[0]=p.y*1000
	return c.read_snapshot().zombies[0].detected

func lantern():
	var c=fresh(cfg)
	var origin:=Vector2i(0,-9)
	var direction:=Vector2i.ZERO
	for side in [Vector2i.RIGHT,Vector2i.UP]:
		var clear:=true
		for d in range(4,22):
			if not c._grid.open(origin+side*d): clear=false
		if clear:
			direction=side
			break
	check(direction!=Vector2i.ZERO and c._zone("tower",origin.x,origin.y)=="","clear sight line")
	if direction==Vector2i.ZERO: return
	c._tick=(int(cfg.watch.dusk)-int(cfg.campaign.opening_minute))*int(cfg.campaign.minute_ticks)
	c._add_site("tower",origin,true)
	var tower:Dictionary=c._sites.back()
	tower.level=2
	tower.work=int(cfg.catalog.tower.duration)*c.PERCENT
	check(not probe(c,origin+direction*9),"unoccupied lookout")
	var g:Dictionary=c._guards[6]
	place(c,6,c._entrance(tower))
	g.tower=1
	g.deck=0
	g.climb=int(c.rules.climb_ticks)
	check(probe(c,origin+direction*10) and not probe(c,origin+direction*11),"lower unlit edge")
	g.deck=1
	g.climb*=2
	check(probe(c,origin+direction*14) and not probe(c,origin+direction*15),"upper unlit edge")
	c.stores.parts=int(cfg.watch.lamp_parts)
	issue(c,{"type":"lamp","site":1})
	c.step_tick()
	check(tower.lantern and not c.stores.parts,"real lamp purchase")
	check(probe(c,origin+direction*20) and not probe(c,origin+direction*21),"lit upper edge")
	g.deck=0
	g.climb=int(c.rules.climb_ticks)
	check(probe(c,origin+direction*16) and not probe(c,origin+direction*17),"lit lower edge")
	g.leaving=true
	check(not probe(c,origin+direction*9),"lamp alone is not a guard")
	g.leaving=false
	c._grid.block(origin+direction*12,Vector2i.ZERO)
	check(probe(c,origin+direction*11) and not probe(c,origin+direction*13),"real actor before and behind wall")
	c._tick=1
	var daylight:int=c.read_snapshot().buildings[1].sight
	tower.lantern=false
	check(daylight==int(c.rules.deck_ranges[0]) and daylight==c.read_snapshot().buildings[1].sight,"daylight unchanged")
	print("Night sight: lower 10/16, upper 14/20, empty and blocked")

func finish(c,kind:String,p:Vector2i):
	check(c._zone(kind,p.x,p.y)=="","test building location "+kind)
	c._add_site(kind,p,false)
	var j:int=c._sites.size()-1
	c._sites[j].work=int(c._types[kind].ticks)*c.PERCENT-1
	c._target[0]=j
	c._task[0]=c.WORK
	c._mode[0]=c.BUILD
	c._work_site(0)
	check(c._sites[j].ready,"completed "+kind)

func records():
	var c=fresh(cfg)
	var opening:Dictionary=c.export_state()
	var start:Dictionary=opening.research.stats
	check(start.capacity==c._cap and start.people==8 and start.kills==0,"opening history")
	var risk:int=c.read_snapshot().risk.points
	finish(c,"cabin",Vector2i(8,1))
	finish(c,"depot",Vector2i(16,3))
	c.step_tick()
	var stats:Dictionary=c.export_state().research.stats
	check(stats.people==9 and stats.capacity==start.capacity+int(c._b.depot_capacity),"actual population and capacity peaks")
	check(c.read_snapshot().risk.points>risk,"current township pressure")
	# The current command set has no demolition order. Use the validated
	# stock opening layout as a smaller site/population fixture, carrying
	# forward just the historical records from the larger settlement.
	opening.research.stats=stats.duplicate()
	check(c.import_state(opening),"historic values on smaller map")
	for tick in 8: c.step_tick()
	var after:Dictionary=c.export_state().research.stats
	check(c._x.size()==8 and c._cap==start.capacity and c.read_snapshot().risk.points==risk,"pressure returns to opening level")
	check(after.capacity==stats.capacity and after.people==stats.people and after.kills==0,"no credit for removal")
	finish(c,"cabin",Vector2i(8,1))
	finish(c,"depot",Vector2i(16,3))
	c.step_tick()
	var again:Dictionary=c.export_state().research.stats
	check(again.capacity==stats.capacity and again.people==stats.people,"rebuilding cannot stack a peak")
	cold(c)

func duplicate_kill():
	var c=fresh(cfg)
	var at:Vector2i=c._enemy_pos(0)
	c._foes[0].hp=1
	# Two lethal hits on the same living target in the same fixed tick.
	for i in [6,7]: c.flight.launch(c,i,0,at,1370,0,1)
	c.step_tick()
	c.step_tick()
	check(c._foes[0].hp==0 and c.kills==1 and not c.horde.living.has(0),"one actual death")
	var saved:Dictionary=c.export_state()
	for k in 6: c.read_snapshot()
	check(saved==c.export_state() and saved.research.stats.kills==1,"reads never credit a death")
	c=cold(c)
	var xp:int=c._guards[6].xp
	c._strike(0,6,1)
	c.step_tick()
	check(c.kills==1 and c._guards[6].xp==xp and c.export_state().research.stats.kills==1,"duplicate death cannot advance research or experience")

func _test():
	cfg=Config.current()
	formation()
	orders()
	lantern()
	records()
	duplicate_kill()
	print("V6 tactical checks ",checks," failures ",failures)
	quit(1 if failures else 0)
