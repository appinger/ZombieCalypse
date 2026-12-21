extends SceneTree
## Real V8 placement, movement and binary save round trips, without player slots.
const Data=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
const GARDEN={"type":"build","kind":"garden","x":0,"z":9}
var checks:=0
var failures:=0

func _init(): _run.call_deferred()

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func fresh(cfg:Dictionary):
	var c:=Sim.new()
	check(c.initialize(731,cfg),"init")
	return c

func order(c,cmd:Dictionary,seq:=0):
	check(c.enqueue_command(c._tick,seq,cmd),"queue "+str(cmd))

func round_trip(c):
	var other=fresh(c._cfg)
	var state:Dictionary=bytes_to_var(var_to_bytes(c.export_state()))
	check(other.import_state(state),"import at tick "+str(c._tick))
	check(other.read_snapshot()==c.read_snapshot(),"same snapshot")
	return other

func _crowd():
	var cfg:=Data.dawn()
	for i in [0,2,6,7]: cfg.people[i].start=[0,9]
	cfg.people[1].start=[3,11] # far corner of an even-width plan
	cfg.people[4].start=[-3,9] # access lane, never inside the site
	var c=fresh(cfg)
	var before:Dictionary=c.export_state()
	check(c.can_build("garden",0,9)=="","workers and guards allow placement")
	check(c.export_state()==before,"preview is read-only")
	order(c,GARDEN)
	order(c,GARDEN,1)
	c.step_tick()
	check(c._sites.size()==2 and c._sites[1].pos==Vector2i(0,9),"exact requested site, once")
	check(c._wood==before._wood-cfg.catalog.garden.wood and c._food==before._food-cfg.catalog.garden.food,"charged once")
	var exits:=[]
	var people:Array=c.read_snapshot().people
	for i in [0,1,2,6,7]:
		var delta:=Vector2i(c._x[i]-before._x[i],c._z[i]-before._z[i])
		var speed:int=c._b.guard_speed if i in [6,7] else c._b.walk_mm
		check(people[i].walking and delta!=Vector2i.ZERO and delta.length_squared()<=speed*speed,"walk, no teleport "+str(i))
		check(c._grid.open(c._grid.point(c._next[i])) and not exits.has(c._next[i]),"distinct open exit "+str(i))
		exits.append(c._next[i])
	check(c._x[4]==before._x[4] and c._z[4]==before._z[4],"no displacement on the access lane")
	var saved:Dictionary=c.export_state()
	var twin=round_trip(c)
	if failures: return
	var bad:=saved.duplicate(true)
	bad._next[6]=c._grid.index(Vector2i(10,0))
	check(not twin.import_state(bad) and twin.export_state()==saved,"reject exit beyond perimeter atomically")
	bad=saved.duplicate(true)
	bad.clearing_site[6]=0
	check(not twin.import_state(bad),"no clearance through finished tent")
	for sim in [c,twin]:
		order(sim,{"type":"stop","person":6})
		order(sim,{"type":"move","person":7,"point":Vector2i(6,9)},1)
		sim.step_tick()
	twin=round_trip(twin)
	var early_work:=false
	for t in 100:
		c.step_tick()
		twin.step_tick()
		if not c._clearing_site.is_empty() and c._sites[1].work: early_work=true
	check(not early_work and c._clearing_site.is_empty(),"area cleared before work")
	check(c.export_state()==twin.export_state(),"identical continuation")
	check(Vector2i(c._x[6],c._z[6])==c._grid.point(exits[3])*c.MM,"stop cannot strand guard")
	check(Vector2i(c._x[7],c._z[7])==Vector2i(6,9)*c.MM,"new order followed after exit")
	check(not c.export_state().has("clearing_site"),"ordinary V8 saves keep original layout")
	for t in 1600:
		if c._sites[1].ready: break
		c.step_tick()
	check(c._sites[1].ready,"garden completed")
	round_trip(c)

func _in_transit():
	var cfg:=Data.dawn()
	cfg.people[6].start=[0,6]
	cfg.people[7].start=[-3,6]
	cfg.people[0].start=[1,9]
	var c=fresh(cfg)
	# Carrier in the middle of a trip, one guard approaching an exterior
	# destination and the other heading into the planned building.
	var load_size:int=c._yield_for(0,c.WOOD)
	c._amount[0]=load_size
	c._task[0]=c.WOOD
	c._dropoff(0)
	order(c,{"type":"move","person":6,"point":Vector2i(0,13)})
	order(c,{"type":"move","person":7,"point":Vector2i(0,9)},1)
	c.step_tick()
	check(c._z[6]>6*c.MM and c._x[7]>-3*c.MM,"straight and diagonal steps in progress")
	var goal:int=c._goal[0]
	order(c,GARDEN)
	c.step_tick()
	check(c._amount[0]==load_size and c._goal[0]==goal and c._mode[0]==c.CARRY,"cargo and destination retained")
	check(c._grid.open(c._grid.point(c._next[6])) and c._grid.open(c._grid.point(c._next[7])),"incoming steps redirected")
	var twin=round_trip(c)
	for t in 260:
		c.step_tick()
		twin.step_tick()
	check(twin.export_state()==c.export_state(),"in-flight save replay")
	check(c._delivered[0]==load_size,"original cargo delivered once")
	check(Vector2i(c._x[6],c._z[6])==Vector2i(0,13)*c.MM,"guard continues around reserved area")
	check(not c._guards[7].moving and c._grid.open(c._grid.point(c._next[7])),"covered target cancelled")

func _rejections():
	var cfg:=Data.dawn()
	cfg.people[6].start=[0,9]
	cfg.opening.wood=0
	var c=fresh(cfg)
	check(c.can_build("garden",0,9).contains("Holz"),"real price failure")
	order(c,GARDEN)
	c.step_tick()
	check(c._sites.size()==1 and c._clearing_site.is_empty() and c._z[6]==9*c.MM,"denied order never moves anyone")
	c._wood=20
	check(c.can_build("garden",0,0)!="" and c.can_build("garden",-9,-9)!="","buildings and resources still protected")
	c.deliveries.carts[0]={"cell":Vector2i(-3,9),"next":Vector2i(-2,9)}
	check(c.can_build("garden",0,9).contains("Transportwagen"),"cart entering the site still blocks")
	c.deliveries.carts.clear()
	c.horde.next[0]=c._grid.index(Vector2i(0,9))
	check(c.can_build("garden",0,9).contains("Infizierter"),"infected entering the site still blocks")
	var old:=Data.next_valley()
	old.people[6].start=[0,9]
	check(fresh(old).can_build("garden",0,9)!="","legacy rules unchanged")

func _recovering_guard():
	var cfg:=Data.dawn()
	cfg.people[6].start=[0,9]
	cfg.people[2].start=[0,12]
	var c=fresh(cfg)
	c._guards[6].hp=0
	c._guards[6].revive=40
	order(c,GARDEN)
	for t in 35: c.step_tick()
	check(c._mode[2]==c.BUILD and c._sites[1].work==0,"builder at entrance waits for a clear site")
	check(c._z[6]==9*c.MM and not c._moving[6],"no movement while recovering")
	c=round_trip(c)
	for t in 60: c.step_tick()
	check(c._guards[6].hp>0 and c._clearing_site.is_empty() and c._sites[1].work>0,"recovery, exit, then construction")

func _run():
	_crowd()
	_in_transit()
	_rejections()
	_recovering_guard()
	print("SITE CLEARANCE ",checks," checks, ",failures," failed")
	quit(1 if failures else 0)
