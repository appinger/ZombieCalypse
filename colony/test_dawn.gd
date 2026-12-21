extends SceneTree
## The first contact, first decision and morning economy are tested with
## actual time progression and orders. No player saves or files are read.
const Data=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
const FIRST=[["garden",0,9],["lumber",-8,0],["cabin",8,1],["depot",16,3],["smith",8,-7],["tower",0,-9],["fishery",-9,-18],["salvage",1,18],["foundry",17,18]]
const RADIO={"type":"radio","id":"bruecke","choice":0}
const COUNCIL={"type":"decision","window":0,"choice":0}
var count:=0
var failed:=0

func _init(): call_deferred("_run")

func check(valid:bool,label:String):
	count+=1
	if not valid:
		failed+=1
		printerr("FAIL "+label)

func _advance(c,t:int):
	while c._tick<t and c.result=="playing": c.step_tick()
	check(c._tick==t,"reach tick "+str(t))

func _reload(cfg:Dictionary,c):
	var b:=Sim.new()
	check(b.initialize(42,cfg) and b.import_state(bytes_to_var(var_to_bytes(c.export_state()))),"reload at "+str(c._tick))
	check(b.read_snapshot()==c.read_snapshot(),"stable preview "+str(c._tick))
	return b

func contacts(cfg:Dictionary):
	var c:=Sim.new()
	check(c.initialize(731,cfg),"contact init")
	var a:=c.read_snapshot()
	check(not a.radio.unlocked and not a.opportunity.unlocked and not a.research.unlocked,"quiet start")
	check(c.enqueue_command(0,0,{"type":"build","kind":"garden","x":0,"z":9}),"garden")
	_advance(c,6599)
	check(c._day()==2 and c._clock()%1440==359 and c._sites[1].ready,"second morning 05:59")
	check(not c.enqueue_command(c._tick,1,RADIO) and not c.enqueue_command(c._tick,2,COUNCIL),"no commands before unlock")
	check(c._unlock("lab")!="","no early laboratory")
	var restored=_reload(cfg,c)
	_advance(restored,6600)
	_advance(c,6600)
	check(restored.export_state()==c.export_state(),"same dawn across load")
	a=c.read_snapshot()
	check(a.radio.unlocked and a.radio.done==0 and a.radio.ready>0 and not a.opportunity.unlocked and a.research.unlocked,"day two 06:00")
	check(c.enqueue_command(c._tick,1,RADIO),"accept first call")
	c.step_tick()
	check(c.read_snapshot().radio.done==1 and c.stores.stew==8,"call applied")
	_advance(c,13799)
	check(not c.enqueue_command(c._tick,1,COUNCIL),"council remains locked")
	c=_reload(cfg,c)
	_advance(c,13800)
	a=c.read_snapshot()
	check(a.opportunity.unlocked and not a.opportunity.resolved and a.opportunity.window==0 and a.opportunity.until==5 and a.opportunity.minute==360,"full council window")
	check(c.enqueue_command(c._tick,1,COUNCIL),"first council")
	c.step_tick()
	check(c.read_snapshot().opportunity.resolved,"decision received")
	c=_reload(cfg,c)
	check(c.read_snapshot().opportunity.resolved and c.read_snapshot().radio.done==1,"accepted contacts remain")
	check(c.expeditions.window(c)==0,"window stays open")
	# Older runs must still have immediate decisions and the same slot type.
	var old:=Sim.new()
	check(old.initialize(731,Data.next_valley()),"V7 init")
	check(old.enqueue_command(0,1,RADIO) and old.enqueue_command(0,2,COUNCIL),"legacy availability")
	check(not old.import_state(c.export_state()),"legacy save separation")
	var empty:=Sim.new()
	check(empty.initialize(731,cfg),"idle dawn")
	_advance(empty,6600)
	check(empty.read_snapshot().radio.unlocked and not empty.read_snapshot().research.unlocked,"radio independent of garden")

func measure(cfg:Dictionary,mode:String)->Dictionary:
	var c:=Sim.new()
	check(c.initialize(731,cfg),"init "+mode)
	var order:=FIRST.duplicate(true)
	if mode=="cabin": order.push_front(order.pop_at(2))
	if mode=="truck": check(c.enqueue_command(0,0,{"type":"search","person":6,"cache":0}),"send to truck")
	var row:={"mode":mode,"version":c._version(),"hungry":0}
	for t in 6001:
		if t%20==0 and mode!="idle" and c._sites.size()<=order.size() and (mode!="garden" or c._sites.size()==1):
			var k:Array=order[c._sites.size()-1]
			if c.can_build(k[0],k[1],k[2])=="":
				check(c.enqueue_command(c._tick,1,{"type":"build","kind":k[0],"x":k[1],"z":k[2]}),"plan "+k[0])
		if t in [2400,6000]:
			row[str(t/20)]={"wood":c._wood,"food":c._food,"built":c._sites.filter(func(b):return b.ready).size()-1}
		if t%20==0: row.hungry=maxi(row.hungry,c.read_snapshot().hungry)
		if t==6000: break
		c.step_tick()
		if c._sites.size()>1 and c._sites[1].ready and not row.has("first_ticks"): row.first_ticks=c._tick
		if mode in ["normal","truck"] and c._sites.size()>2 and c._sites[2].ready and not row.has("lumber"): row.lumber=c._tick
	print("OPENING ",JSON.stringify(row))
	return row

func _run():
	var cfg:=Data.dawn()
	if cfg.is_empty():
		printerr("No config");quit(2);return
	var old:=Data.next_valley()
	var before:=measure(old,"truck")
	var idle:=measure(cfg,"idle")
	var garden:=measure(cfg,"garden")
	var normal:=measure(cfg,"normal")
	var truck:=measure(cfg,"truck")
	var cabin:=measure(cfg,"cabin")
	check(normal.first_ticks in range(700,901) and truck.first_ticks>before.first_ticks,"35 to 45 seconds for first plot")
	check(truck.lumber<normal.lumber and truck["300"].built<before["300"].built,"search matters and pace is slower")
	check(normal.hungry==0 and cabin.hungry==0 and truck.hungry==0 and garden.hungry==0,"no early hunger with a sensible plan")
	check(garden["300"].food>=16 and idle["300"].food<=8,"garden keeps a two meal buffer")
	contacts(cfg)
	print("DAWN ",count," checks, ",failed," failed")
	quit(1 if failed>0 else 0)
