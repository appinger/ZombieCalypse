extends SceneTree
## Run headless in an isolated test profile.
const Sim=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
const Screen=preload("res://research_ui.gd")
var cfg:=Data.definitions()
var sim
var seq:=0
var issued:=[]
var location:=-1
var _coverage:={}

func _layout(ui):
	for element in ui._main.get_children():
		if not (element is Button or element is Label) or element.text.is_empty(): continue
		if element is Label and element.autowrap_mode!=TextServer.AUTOWRAP_OFF: continue
		var font:Font=element.get_theme_font("font")
		var pt:int=element.get_theme_font_size("font_size")
		var width:float=font.get_string_size(element.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
		if width>element.size.x+1 and not _coverage.has(element.text):
			_coverage[element.text]=true
			print("CLIP ",element.text," ",width," / ",element.size.x)

func _init():
	call_deferred("_test")

func _post(cmd:Dictionary):
	seq+=1
	assert(sim.enqueue_command(sim._tick,seq,cmd))

func _research(id:String,action:="queue"):
	_post({"type":"research","id":id,"action":action})

func _run(n:int):
	for tick in n: sim.step_tick()

func _replay():
	var other:=Sim.new()
	assert(other.initialize(731,cfg))
	var state:Dictionary=bytes_to_var(var_to_bytes(sim.export_state()))
	assert(other.import_state(state),"import at "+str(sim._tick))
	assert(other.read_snapshot().research==sim.read_snapshot().research)
	for t in 17:
		other.step_tick()
		sim.step_tick()
	assert(sim.export_state()==other.export_state())
	var bad:Dictionary=other.export_state()
	bad.research.progress.W5=9999999
	assert(not other.import_state(bad))
	assert(sim.export_state()==other.export_state())

func _test():
	var invalid:=cfg.duplicate(true)
	invalid.discovery.projects.V1.prev=["V5"]
	assert(not Sim.new().initialize(731,invalid))
	sim=Sim.new()
	assert(sim.initialize(731,cfg))
	var d=sim.discovery
	var snap:Dictionary=sim.read_snapshot()
	assert(snap.research.rows.size()==35 and d.cache_ids.size()==7)
	assert(not d.accepts({"type":"research","action":"queue","id":"W9"}))
	assert(not d.accepts({"type":"research","action":"install","id":"-1"}))
	assert(snap.research.rows.B2.artifact=="Physikbuch" and not snap.research.rows.B2.found)
	snap.research.rows.H1.needs.append("test")
	assert(sim.read_snapshot().research.rows.H1.needs.is_empty())
	snap=sim.read_snapshot()
	_research("H1")
	_research("E1")
	_research("A5")
	_research("H1")
	_post({"type":"build","kind":"garden","x":0,"z":9})
	_run(1260)
	assert(d.save().queue==["H1","E1"] and d.save().progress.H1==0)
	assert(d.has("V1"))
	_post({"type":"build","kind":"lab","x":8,"z":1})
	_run(1310)
	assert(sim._sites.size()==3 and sim._sites[2].ready)
	_post({"type":"station","person":5,"site":2})
	_run(380)
	var before:int=d.save().progress.H1
	assert(before>0 and before<60000)
	_research("H1","pause")
	_run(32)
	assert(d.save().progress.H1==before)
	_research("H1","pause")
	_research("E1","first")
	_run(39)
	assert(d.save().progress.H1==before and d.save().progress.E1>0)
	_research("E1","remove")
	_replay()
	_run(621)
	assert(d.has("H1"))
	print("PASS legal construction, pause, queue, replay, rejection")
	# Fixture with enough workshops, research staff and stores. Expose all
	# requirements and exercise each dependency and actual project duration.
	var locations:={"mill":Vector2i(-8,0),"depot":Vector2i(16,3),"clinic":Vector2i(0,-9),"wind":Vector2i(8,-7),"lumber":Vector2i(-8,-9),"salvage":Vector2i(16,-9)}
	for k in locations:
		sim._add_site(k,locations[k],true)
		sim._sites.back().work=int(sim._types[k].ticks)*100
	sim._cap+=int(sim._b.depot_capacity)
	sim.stores.parts=12
	sim.stores.steel=8
	sim.stores.scrap=10
	sim.stores.charge=16
	sim._wood=25
	_research("B2","barter")
	_research("B2","barter")
	_run(1)
	assert(sim._wood==5 and sim.stores.scrap==6)
	assert(sim.read_snapshot().research.rows.B2.found)
	sim.searched.fill(1)
	sim.kills=100
	d._peak("people",10)
	d._peak("capacity",100)
	d._peak("fences",6)
	d.harvest(20)
	# Exercise exact project tick counts without advancing world threats.
	var installed:=false
	for id in ["E1","V2","V3","V4","V5","L2","L3","L4","L5","B2","B3","B4","B5","H2","H3","H4","H5","W2","W3","W4","W5","E2","E3","E4","E5","A1","A2","A3","A4","A5"]:
		d.step(sim)
		assert(d._available(sim,id),id)
		d.apply(sim,{"type":"research","id":id,"action":"queue"})
		var remaining:=int(cfg.discovery.projects[id].seconds)*20-int(d.save().progress[id])/100
		for t in remaining-1: d.step(sim)
		assert(not d.has(id),id)
		d.step(sim)
		assert(d.has(id),id)
		if id=="A1":
			d.apply(sim,{"type":"research","action":"install","id":"8"})
			assert(d.save().machines.size()==1)
			var scrap:int=sim.stores.scrap
			var power:int=sim.stores.charge
			for t in int(sim._types.salvage.recipe.ticks): d.step(sim)
			assert(sim.stores.scrap>scrap and sim.stores.charge<power)
			installed=true
	assert(installed and sim.read_snapshot().research.finished==35)
	assert(d.loaded_mm(100)>100)
	d.apply(sim,{"type":"research","action":"filter","id":"4"})
	assert(sim.read_snapshot().research.depots[0].filter==sim.WOOD)
	var copy=sim.Discovery.new()
	assert(copy.setup(sim,cfg.discovery) and copy.restore(sim,d.save()))
	assert(copy.snapshot(sim)==d.snapshot(sim))
	d.apply(sim,{"type":"research","action":"toggle","id":"8"})
	assert(d.automatic_status(sim,8)=="Antrieb aus")
	print("PASS 35 projects, 7 artefacts, barter and autonomous production")
	var ui:=Screen.new()
	root.add_child(ui)
	ui.setup()
	ui.order.connect(func(cmd): issued.append(cmd))
	ui.locate.connect(func(j): location=j)
	ui.open(sim.read_snapshot())
	assert(ui.visible)
	for id in cfg.discovery.projects:
		ui._pick(id)
		_layout(ui)
	ui._switch("machines")
	_layout(ui)
	ui._switch("watch")
	_layout(ui)
	ui._switch("depots")
	_layout(ui)
	ui._switch("labs")
	_layout(ui)
	ui._assign(2,5)
	assert(issued.pop_back()=={"type":"station","person":5,"site":2})
	ui.sync(snap)
	for id in cfg.discovery.projects:
		ui._pick(id)
		_layout(ui)
	ui._switch("machines")
	_layout(ui)
	ui._switch("watch")
	_layout(ui)
	ui._switch("depots")
	_layout(ui)
	ui._switch("labs")
	_layout(ui)
	ui._issue("queue","H1")
	assert(issued.size()==1)
	ui._navigate(4)
	assert(location==4 and not ui.visible)
	assert(_coverage.is_empty())
	# Previously reserved deliveries keep their target when a filter changes.
	var depot:Vector2i=sim._entrance(sim._sites[4])*sim.MM
	sim._x[0]=depot.x
	sim._z[0]=depot.y
	sim._task[0]=sim.FOOD
	sim._amount[0]=1
	sim._dropoff(0)
	assert(sim._target[0]==0)
	d.apply(sim,{"type":"research","action":"filter","id":"4"})
	assert(sim._target[0]==0)
	sim._dropoff(0)
	assert(sim._target[0]==4)
	# Hysteresis is not an output cap. Batches that cross the threshold
	# must finish, then wait until the lower threshold is breached.
	d.apply(sim,{"type":"research","action":"toggle","id":"8"})
	sim.stores.scrap=18
	assert(d.automatic_status(sim,8)=="Zielbestand")
	d.step(sim)
	sim.stores.scrap=9
	assert(d.automatic_status(sim,8)=="Zielbestand")
	sim.stores.scrap=5
	assert(d.automatic_status(sim,8)=="In Betrieb")
	d.step(sim)
	sim.stores.scrap=9
	assert(d.automatic_status(sim,8)=="In Betrieb")
	print("PASS depot filters, in-flight reservations, automatic demand thresholds")
	await process_frame
	ui.queue_free()
	await process_frame
	print("PASS laboratory screen, project selection, machines, watch and cache navigation")
	quit(0)
