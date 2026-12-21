extends SceneTree
## Round trip through the real binary state while approaching, searching,
## carrying, waiting for space, and resolving a camp choice.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
var cfg:Dictionary
var checks:=0
var failures:=0

func _init(): call_deferred("_test")

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<=15: printerr("FAIL ",label)

func fresh(seed_id:=731):
	var c=Sim.new()
	check(c.initialize(seed_id,cfg),"init")
	return c

func replay(c):
	var frozen:Dictionary=c.export_state()
	var other=fresh(42)
	check(other.import_state(bytes_to_var(var_to_bytes(frozen))),"cold load "+str(c._tick))
	check(other.export_state()==frozen and other.read_snapshot()==c.read_snapshot(),"visible and hidden state "+str(c._tick))
	return other

func choices():
	var c=fresh()
	var alt=fresh(991)
	check(c.expeditions.stories!=alt.expeditions.stories and c.expeditions.offers!=alt.expeditions.offers,"seed changes choices")
	var names:={}
	for e in c.expeditions.stories: names[e.name]=true
	check(names.size()==cfg.expeditions.events.size(),"unique stories")
	for pair in c.expeditions.offers: check(pair[0].name!=pair[1].name,"distinct loot")
	var story:Dictionary=c.read_snapshot().opportunity
	var choice:Dictionary=story.choices[0]
	var before:int=c.stores[choice.item]
	var old:int=c._wood if choice.cost=="wood" else c._food
	check(not c.enqueue_command(0,0,{"type":"decision","window":0,"choice":2}),"invalid choice")
	for i in 2: check(c.enqueue_command(0,i,{"type":"decision","window":0,"choice":i}),"two presses")
	var mirror=replay(c)
	for i in 200:
		c.step_tick()
		mirror.step_tick()
		if i==0:
			check(c.read_snapshot().opportunity.resolved,"resolved")
			check(c.stores[choice.item]==before+int(choice.quantity),"one award")
			check((c._wood if choice.cost=="wood" else c._food)==old-int(choice.price),"one payment")
			check(c.expeditions.noise==maxi(0,int(choice.noise)),"choice noise")
			check(c.export_state()==mirror.export_state(),"same resolution")
			mirror=replay(c)
	check(c.export_state()==mirror.export_state(),"replay after choice")
	c._tick+=int(c._cfg.expeditions.window_days)*7200
	check(not c.read_snapshot().opportunity.resolved and c.read_snapshot().opportunity.name!=story.name,"next story")
	var was:Dictionary=c.export_state()
	c.expeditions.decide(c,{"window":0,"choice":0})
	check(c.export_state()==was,"expired event")
	var legacy=Sim.new()
	check(legacy.initialize(731,Config.definitions()) and not legacy.enqueue_command(0,1,{"type":"decision","window":0,"choice":0}),"V5 unchanged")

func salvage(index:int):
	var c=fresh()
	var g:Dictionary=c._guards[6]
	var offer:Dictionary=c.read_snapshot().caches[0].offers[index-1]
	var wood:int=c._wood
	var base:float=c.read_snapshot().risk.percent
	check(not c.enqueue_command(0,0,{"type":"expedition","person":6,"cache":0,"choice":3}),"invalid plan")
	for i in [6,7]: check(c.enqueue_command(0,i,{"type":"expedition","person":i,"cache":0,"choice":index}),"duplicate request")
	c.step_tick()
	check(g.plan_index==index and g.prep==int(offer.time)*20 and c._guards[7].cache==-1,"one reservation")
	check(c._wood==wood-int(offer.wood_cost),"cost once")
	var mirror=replay(c)
	var searched:=false
	var started:=false
	for tick in 1500:
		c.step_tick()
		mirror.step_tick()
		if g.search>0 and not started:
			started=true
			check(c.export_state()==mirror.export_state(),"same approach")
			mirror=replay(c)
		if c.searched[0]:
			searched=true
			break
	check(started and searched,"reached truck")
	check(c.export_state()==mirror.export_state() and g.bonus_item==offer.item and g.bonus_amount==int(offer.quantity),"cargo")
	check(c.expeditions.noise==int(offer.noise) and (c.read_snapshot().risk.percent>base)==(offer.noise>0),"actual change in risk")
	var bad:Dictionary=c.export_state()
	bad.guards[6].bonus_amount=500
	check(not c.import_state(bad),"reject fabricated cargo")
	c.stores[offer.item]=c._cap
	mirror=replay(c)
	for tick in 1000:
		c.step_tick()
		mirror.step_tick()
		if not g.moving: break
	check(not g.moving and g.bonus_amount==int(offer.quantity) and c.export_state()==mirror.export_state(),"full store retains haul")
	c.stores[offer.item]=0
	mirror=replay(c)
	for tick in 25:
		c.step_tick()
		mirror.step_tick()
	check(g.bonus_amount==0 and c.stores[offer.item]==int(offer.quantity),"unload once")
	check(c.export_state()==mirror.export_state() and c.read_snapshot()==mirror.read_snapshot(),"unloading replay")
	check(c.enqueue_command(c._tick,1,{"type":"expedition","person":6,"cache":0,"choice":1}),"revisit")
	c.step_tick()
	check(g.cache==-1 and g.bonus_amount==0,"empty truck")
	print("Loot ",index," ",offer.name," risk ",base," -> ",c.read_snapshot().risk.percent," return tick ",c._tick)

func _test():
	cfg=Config.current()
	choices()
	for i in [1,2]: salvage(i)
	print("EXPEDITIONS ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
