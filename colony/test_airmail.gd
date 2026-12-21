extends SceneTree
const Data=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
var cfg:=Data.dawn()
var checks:=0
var failed:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func fresh():
	var s:=Sim.new()
	check(s.initialize(731,cfg),"initialization")
	return s

func copy(c):
	var twin=fresh()
	check(twin.import_state(bytes_to_var(var_to_bytes(c.export_state()))),"load at %d"%c._tick)
	check(twin.read_snapshot()==c.read_snapshot(),"cold snapshot")
	return twin

func _init():
	var c=fresh()
	var legacy:=Sim.new()
	check(legacy.initialize(731,Data.next_valley()),"V7 fixture")
	var large:={"type":"airmail","day":1,"pack":1}
	var start:int=(cfg.airmail.minute-cfg.campaign.opening_minute)*cfg.campaign.minute_ticks
	var end:int=start+cfg.airmail.window_minutes*cfg.campaign.minute_ticks
	check(not legacy.enqueue_command(start,1,large),"V7 separate")
	check(not c.enqueue_command(start-1,1,large) and not c.enqueue_command(end,1,large),"time bounds")
	for k in [true,1.1,null,"0",-2,2]:
		check(not c.enqueue_command(start,1,{"type":"airmail","day":1,"pack":k}),"invalid pack")
	for i in start: c.step_tick()
	var state:Dictionary=c.export_state()
	check(not state.has("airmail"),"unmodified V8 state")
	var view:Dictionary=c.read_snapshot()
	check(view.airmail.phase=="offer" and view.airmail.ticks==end-start,"window")
	view.airmail.packs[1].food=500
	check(c.read_snapshot().airmail.packs[1].food==10 and c.export_state()==state,"detached snapshot")
	var skipped=copy(c)
	var idle=copy(c)
	check(skipped.enqueue_command(start,1,{"type":"airmail","day":1,"pack":-1}),"pass")
	for i in end-start:
		skipped.step_tick()
		idle.step_tick()
	check(skipped.read_snapshot().airmail.is_empty() and idle.read_snapshot().airmail.is_empty(),"closed")
	check(idle._food==skipped._food and idle._wood==skipped._wood and idle._foes==skipped._foes,"no unintended cost or enemies")
	var small=copy(c)
	check(small.enqueue_command(start,0,{"type":"airmail","day":1,"pack":0}),"small")
	small.step_tick()
	check(small.airmail.drawn==1 and small.airmail.food==8 and small.airmail.amount==0,"low signal")
	check(c.enqueue_command(start,9,{"type":"airmail","day":1,"pack":0}) and c.enqueue_command(start,2,large),"queued by sequence")
	var twin=copy(c)
	for i in 83:
		c.step_tick()
		twin.step_tick()
	check(c.export_state()==twin.export_state(),"pending order replay")
	check(c.airmail.drawn==3 and c.airmail.food==10 and c.airmail.amount==12,"one large drop")
	check(c.horde.incursions.marching.count(1)==3 and c._foes.size()==cfg.forest_paths.size(),"actual patrols")
	print("Ticks ",c._tick," drawn ",c.airmail.drawn," remaining ",c.airmail.food," / ",c.airmail.amount)
	var before:Dictionary=c.export_state()
	for key in ["rules","amount","food","drawn","at","pack"]:
		var corrupt:=before.duplicate(true)
		corrupt.airmail[key]=999999
		check(not c.import_state(corrupt) and before==c.export_state(),"atomic rejection "+key)
	twin=copy(c)
	while c._tick<start+int(cfg.airmail.fall_ticks)-1:
		c.step_tick()
		twin.step_tick()
	check(c.export_state()==twin.export_state() and c.airmail.amount==12,"no early delivery")
	c._food+=c._available(c.FOOD)
	c._wood+=c._available(c.WOOD)
	c.step_tick()
	check(c.airmail.food==10 and c.airmail.amount==12 and c.read_snapshot().airmail.phase=="landed","hold at cap")
	var gift=copy(c)
	var old_stock:=Vector2i(gift._wood,gift._food)
	check(gift.enqueue_command(gift._tick,1,{"type":"donate_crate","at":start-1}),"old ticket")
	gift.step_tick()
	check(gift.airmail.food==10 and gift.airmail.amount==12,"stale command protected")
	check(gift.enqueue_command(gift._tick,2,{"type":"donate_crate","at":start}),"release remaining cargo")
	gift.step_tick()
	check(gift.read_snapshot().airmail.is_empty() and Vector2i(gift._wood,gift._food)==old_stock,"release without spending stock")
	twin=copy(c)
	var expected:=Vector2i(c._wood-8,c._food-5)
	for sim in [c,twin]:
		sim._food-=15
		sim._wood-=20
		sim.step_tick()
	check(c.airmail.food==0 and c.airmail.amount==0 and Vector2i(c._wood,c._food)==expected,"full delivery once")
	check(c.export_state()==twin.export_state(),"landed replay")
	check(c.enqueue_command(c._tick,1,large),"same window retry")
	c.step_tick()
	check(c.airmail.at==start and c.airmail.food==0,"duplicate payment refused")
	var day4:int=start+3*1440*cfg.campaign.minute_ticks
	while idle.result=="playing" and idle._tick<day4: idle.step_tick()
	check(idle._tick==day4,"reach fourth evening")
	var offer:Dictionary=idle.read_snapshot().airmail.packs[1]
	check(offer.item!="wood" and offer.amount>0,"later cargo")
	check(idle.enqueue_command(day4,1,{"type":"airmail","day":4,"pack":1}),"later order")
	var stock:int=idle.stores[offer.item]
	idle.step_tick()
	var again=copy(idle)
	for i in int(cfg.airmail.fall_ticks):
		idle.step_tick()
		again.step_tick()
	check(idle.stores[offer.item]==stock+int(offer.amount),"special supplies")
	check(idle.export_state()==again.export_state(),"late flight replay")
	var bad:=cfg.duplicate(true)
	bad.airmail.packs[0].patrols=0
	check(not Sim.new().initialize(1,bad),"malformed data")
	print("AIRMAIL ",checks," checks, ",failed," failed")
	quit(1 if failed else 0)
