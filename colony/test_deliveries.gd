extends SceneTree
## Isolated V6 fixture. Production, power and transport use the live rules.
const Sim=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
const Inspector=preload("res://delivery_ui.gd")
var cfg:=Data.current()
var requests:=[]
class Ground:
	func height(_x:float,_z:float)->float: return 0.
class Stage extends Node3D:
	var land:=Ground.new()

func _init(): call_deferred("_test")

func _fresh():
	var sim:=Sim.new()
	assert(sim.initialize(731,cfg))
	return sim

func _factory():
	var c=_fresh()
	var positions:={"salvage":Vector2i(-8,0),"foundry":Vector2i(8,-7),"mill":Vector2i(8,1)}
	for kind in positions:
		var p:Vector2i=positions[kind]
		assert(c._zone(kind,p.x,p.y)=="",kind)
		c._add_site(kind,p,true)
		c._sites.back().work=int(c._types[kind].ticks)*c.PERCENT
	return c

func _cmd(c,site:int,action:String):
	assert(c.enqueue_command(c._tick,1,{"type":"delivery","action":action,"site":site}))
	c.step_tick()

func _clone(c):
	var copy=_fresh()
	var state:Dictionary=bytes_to_var(var_to_bytes(c.export_state()))
	assert(copy.import_state(state),"reload at "+str(c._tick))
	assert(copy.export_state()==state)
	assert(copy.read_snapshot()==c.read_snapshot())
	return copy

func _replay(c,ticks:int):
	var twin=_clone(c)
	for i in ticks:
		c.step_tick()
		twin.step_tick()
	assert(twin.export_state()==c.export_state())
	assert(twin.read_snapshot()==c.read_snapshot())

func _chain(automatic:bool)->int:
	# Both runs start with identical workshops and completed research.
	# Only the rule for dispatching carts differs.
	var c=_factory()
	var d=c.deliveries
	var lab=c.discovery
	for key in ["A1","A2","A4","A5","L5","E4"]: lab._known[key]=true
	c.stores.steel=int(lab.b.machine_steel)*3
	c.stores.parts=int(lab.b.machine_parts)*3
	c.stores.charge=30
	c._wood=32
	for j in [1,2,3]:
		lab._machine_order(c,j,"install")
		d.bins[j].auto=automatic
		d.apply(c,{"type":"delivery","action":"limits","site":j,"minimum":6,"target":8})
	assert(c.stores.parts==0 and c.stores.steel==0 and c.stores.scrap==0)
	var sent:=0
	for tick in 9000:
		if not automatic:
			for j in d.bins:
				if not d.carts.has(j) and d.bins[j].stock>0:
					assert(c.enqueue_command(c._tick,j,{"type":"delivery","site":j,"action":"send"}))
					sent+=1
		c.step_tick()
		if c.stores.parts>=6: break
	assert(c._x.size()==8 and c._sites.size()==4 and c.stores.parts==6)
	print("Chain automatic=",automatic," pieces=",c.stores.parts," ticks=",c._tick," player dispatches=",sent)
	return sent

func _test():
	assert(cfg.generation==6)
	var prev=Sim.new()
	assert(prev.initialize(731,Data.definitions()))
	assert(not prev.read_snapshot().has("deliveries") and not prev.export_state().has("deliveries"))
	assert(not prev.enqueue_command(0,0,{"type":"delivery","action":"send","site":0}))
	var archive=_fresh()
	var book:int=archive.discovery.cache_ids[archive.discovery._artifact("B2")]
	archive.searched[book]=1
	assert(not archive.read_snapshot().research.rows.B2.found)
	archive._archive=1<<book
	assert(archive.read_snapshot().research.rows.B2.found)
	print("PASS cached research switches from search to delivery only on archive arrival")
	var c=_factory()
	var d=c.deliveries
	assert(not c.import_state(prev.export_state()))
	assert(not prev.import_state(c.export_state()))
	assert(not c.enqueue_command(0,0,{"type":"delivery","action":"limits","site":1,"minimum":6,"target":6}))
	assert(not c.enqueue_command(0,0,{"type":"delivery","action":"send","site":1,"count":20}))
	d.bins[1].stock=6
	_cmd(c,1,"send")
	assert(d.bins[1].stock==6 and d.carts[1].phase=="loading" and d.carts[1].to==2)
	var view:Dictionary=c.read_snapshot()
	assert(view.deliveries.sites[0].reserved==6 and view.deliveries.sites[1].incoming==6)
	view.deliveries.routes[0].path.clear()
	view.deliveries.sites[0].stock=200
	assert(d.bins[1].stock==6 and c.read_snapshot().deliveries.routes[0].path.size()>1)
	_replay(c,4)
	_cmd(c,1,"recall")
	assert(d.carts.is_empty() and d.bins[1].stock==6)
	_cmd(c,1,"send")
	_replay(c,int(d.rules.load_ticks)+41)
	assert(d.bins[1].stock==0 and d.carts[1].phase=="out" and d.total(c,"scrap")==6)
	assert(d.occupied(d.carts[1].cell) and d.occupied(d.carts[1].next))
	var bad:Dictionary=c.export_state()
	bad.deliveries.carts[1].amount=999
	assert(not c.import_state(bad) and d.total(c,"scrap")==6)
	_cmd(c,1,"recall")
	assert(d.carts[1].phase=="return" and d.total(c,"scrap")==6)
	_replay(c,140)
	assert(d.carts.is_empty() and d.bins[1].stock==6 and d.bins[2].input==0)
	_cmd(c,1,"send")
	_replay(c,500)
	assert(d.bins[2].input==6 and d.total(c,"scrap")==6 and d.carts.is_empty())
	d.bins[1].stock=4
	c.stores.scrap=c._cap
	_cmd(c,1,"send")
	assert(not d.carts.has(1) and d.bins[1].stock==4)
	c.stores.scrap=0
	_cmd(c,1,"send")
	_replay(c,400)
	assert(c.stores.scrap==4 and d.bins[1].stock==0)
	print("PASS local stock, reserve, loaded recall, full destination and replay")
	var blocked=_factory()
	blocked.deliveries.bins[1].stock=2
	var entrance:Vector2i=blocked._entrance(blocked._sites[2])
	blocked._grid.block(entrance,Vector2i.ZERO)
	_cmd(blocked,1,"send")
	assert(blocked.deliveries.carts.is_empty() and blocked.deliveries.bins[1].stock==2)
	print("PASS blocked path retains the entire load")
	var saved=_factory()
	saved.discovery._sync_facts(saved)
	saved.discovery._progress.A1=int(cfg.discovery.projects.A1.seconds)*20*100
	saved.discovery._known.A1=true
	saved.stores.steel=int(saved.discovery.b.machine_steel)
	saved.stores.parts=int(saved.discovery.b.machine_parts)
	saved.stores.charge=3
	saved.discovery._machine_order(saved,1,"install")
	saved.discovery._machines[1].service=4
	_replay(saved,50)
	bad=saved.export_state()
	bad.research.machines[1].service=int(saved.deliveries.rules.service_batches)
	assert(not saved.import_state(bad))
	print("PASS maintenance counter survives reload and rejects invalid service state")
	# Fixture with installed drives. No extra residents or building space.
	c=_factory()
	d=c.deliveries
	var lab=c.discovery
	for key in ["A1","A2","A4","A5","L5","E4"]: lab._known[key]=true
	c.stores.steel=10
	c.stores.parts=10
	c.stores.charge=15
	c.stores.scrap=3
	c._wood=25
	for j in [1,2,3]:
		lab._machine_order(c,j,"install")
		assert(lab._machines.has(j))
		d.apply(c,{"type":"delivery","action":"limits","site":j,"minimum":6,"target":18})
		assert(lab._machines[j].minimum==6 and lab._machines[j].target==18)
	lab._machine_order(c,2,"priority")
	assert(lab._priority==2)
	c.stores.charge=1
	assert(lab.automatic_status(c,1)=="In Betrieb")
	c.stores.charge=15
	var charge:int=c.stores.charge
	lab._machines[1].service=int(d.rules.service_batches)-1
	c._sites[1].production=int(c._types.salvage.recipe.ticks)*c.PERCENT-1
	lab._run(c)
	assert(d.bins[1].stock==4 and c.stores.charge==charge-1 and c.stores.scrap==2)
	assert(lab._machines[1].service==0 and lab._machines[1].running)
	c.stores.charge=0
	assert(lab.automatic_status(c,1)=="Strom fehlt")
	c._station[0]=1
	c._mode[0]=c.POST
	assert(c._status(1)=="In Betrieb")
	c._produce(1,100)
	assert(c._sites[1].production==100 and c.stores.charge==0)
	c.stores.charge=10
	c._produce(1,100)
	assert(c._sites[1].production==200+int(d.rules.assistance_percent))
	c._station[0]=-1
	c._mode[0]=c.IDLE
	c._tick=int(d.rules.dispatch_ticks)
	d.step(c)
	assert(d.carts.has(1) and d.carts[1].span==d.rules.motor_ticks)
	assert(c._x.size()==8)
	print("PASS automatic delivery, machine maintenance, priority, power loss and hand operation")
	var stage:=Stage.new()
	root.add_child(stage)
	var panel:=Inspector.new()
	root.add_child(panel)
	panel.setup(stage)
	panel.order.connect(func(cmd): requests.append(cmd))
	panel.open(c.read_snapshot(),2)
	assert(panel.visible and panel._selected==2)
	panel._adjust(0,1)
	panel._submit("limits")
	assert(not panel.visible and requests.size()==1 and requests[0].minimum==7)
	panel.animate(c.read_snapshot(),.5)
	assert(panel._models.size()==2 and d.carts.has(0))
	assert(d.carts[0].to==3 and d.total(c,"steel")==7)
	c._add_site("lab",Vector2i(-8,-9),true)
	c._station[5]=4
	c._mode[5]=c.POST
	assert(lab._slots(c)==3)
	panel.close()
	panel.queue_free()
	stage.queue_free()
	await process_frame
	print("PASS delivery inspector, stock target and cart model")
	var manual:=_chain(false)
	var automatic:=_chain(true)
	assert(manual>0 and automatic*100<=manual*40)
	print("PASS same output with 8 people and fewer dispatch orders")
	quit()
