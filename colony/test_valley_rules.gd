extends SceneTree
## Topology, replay and risk acceptance. Higher initial timber is an explicit
## fixture for placement tests only. test_frontier always uses shipped data.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const Slot=preload("res://frontier_store.gd")
var checks:=0
var problems:=0
var cfg:Dictionary

func _init():
	call_deferred("_test")

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		problems+=1
		printerr("FAIL "+what)

func fresh():
	var s=Sim.new()
	check(s.initialize(731,cfg),"init")
	return s

func compare_replay(sim):
	var loaded=fresh()
	check(loaded.import_state(bytes_to_var(var_to_bytes(sim.export_state()))),"load")
	check(loaded.read_snapshot()==sim.read_snapshot(),"same snapshot")
	for step in 67:
		loaded.step_tick()
		sim.step_tick()
	check(loaded.export_state()==sim.export_state(),"same future")

func _test():
	cfg=Config.definitions()
	cfg.opening.wood=40
	var s=fresh()
	for kind in s._types:
		check(s._types[kind].limit==0,kind+" cap removed")
	for z in cfg.valley.blocked:
		check(not s._grid.open(s._point(z.point)),"terrain blocked")
	for rec in s.rules.caches:
		check(s._grid.reachable(s._point(rec.point)+Vector2i(0,2),s._entrance(s._sites[0])),"cache reached")
	var before:Dictionary=s.export_state()
	for k in 50:
		s.can_build("cabin",8,1)
		s.preview_risk(Vector2i(k,3))
		var copy:Dictionary=s.read_snapshot()
		copy.paths.append(Vector2i.ZERO)
		copy.buildings[0].lantern=true
	check(s.export_state()==before,"no side effects on preview or snapshot")
	check(not s.enqueue_command(0,0,{"type":"lamp","site":false}),"reject invalid lamp")
	check(s.enqueue_command(0,1,{"type":"build","kind":"cabin","x":8,"z":1}),"first hut")
	s.step_tick()
	check(s._sites.size()==2,"first accepted")
	check(s.can_build("cabin",14,1)!="","12 cells rejected")
	check(s.can_build("cabin",15,1)=="","13 cells accepted")
	check(s.enqueue_command(1,2,{"type":"build","kind":"cabin","x":15,"z":1}),"second hut")
	check(s.enqueue_command(1,3,{"type":"build","kind":"cabin","x":15,"z":1}),"double click")
	s.step_tick()
	check(s._sites.size()==3 and s._wood==16,"spend once")
	for y in range(-1,5):
		check(s._grid.open(Vector2i(12,y)) and not s._grid.open(Vector2i(11,y)) and not s._grid.open(Vector2i(13,y)),"exact shared path")
		check(s._grid.reachable(Vector2i(12,y),Vector2i(0,4)),"path connected")
	var snap:Dictionary=s.read_snapshot()
	for site in s._sites:
		check(snap.paths.has(s._entrance(site)),"auto path reaches door")
	compare_replay(s)
	for t in 4500: s.step_tick()
	check(s._x.size()==10 and s._sites[1].ready and s._sites[2].ready,"independent houses")
	compare_replay(s)
	var slot=Slot.new("user://v5-validation-"+str(OS.get_process_id())+".save")
	check(slot.write(s,2),"first write")
	s.step_tick()
	check(slot.write(s,3),"second write")
	check(slot.read().sequence==3 and slot.read(slot.slot+".bak").sequence==2,"backup")
	var f:=FileAccess.open(slot.slot,FileAccess.WRITE)
	f.store_string("incomplete")
	f.close()
	check(slot.read().is_empty() and not slot.read(slot.slot+".bak").is_empty(),"corruption does not affect backup")
	var bad:Dictionary=s.export_state()
	bad.sites[1].lantern=true
	var good:Dictionary=s.export_state()
	check(not s.import_state(bad) and s.export_state()==good,"illegal lamp rejected atomically")
	bad=s.export_state()
	bad.version=3
	check(not s.import_state(bad),"no v3 reinterpretation")
	bad.version=4
	check(not s.import_state(bad),"no v4 reinterpretation")
	bad=s.export_state()
	bad.attention.history=[{"index":3,"at":3,"count":20}]
	check(not s.import_state(bad),"invalid event")
	var d=fresh()
	for k in 7: d._sites.append({"pos":Vector2i(14,0)})
	var risk:Dictionary=d.attention.projection(d)
	check(is_equal_approx(risk.percent,25.0) and risk.group==10,"compact risk")
	risk=d.preview_risk(Vector2i(14,0))
	check(roundi(risk.percent*10)==273 and risk.group==11,"next building")
	risk=d.preview_risk(Vector2i(26,0))
	check(roundi(risk.percent*10)==333 and risk.group==14,"distant building")
	var scout=fresh()
	scout._tick=(1200-480)*5
	scout._add_site("tower",Vector2i(0,-9),true)
	var post:Dictionary=scout._sites[1]
	post.level=2
	var g:Dictionary=scout._guards[6]
	var station:={"workers":[6],"lantern":true}
	check(scout._sight(station)==0,"empty lookout")
	g.tower=1
	g.deck=0
	g.climb=int(scout.rules.climb_ticks)
	check(scout._sight(station)==16,"lower platform")
	g.deck=1
	g.climb*=2
	check(scout._sight(station)==20,"upper platform")
	station.lantern=false
	check(scout._sight(station)==14,"unlit")
	scout._apply({"type":"lamp","site":1})
	check(not post.lantern,"insufficient parts")
	scout.stores.parts=5
	var old_risk:Dictionary=scout.attention.projection(scout)
	for i in 2: scout._apply({"type":"lamp","site":1})
	check(post.lantern and scout.stores.parts==3 and old_risk==scout.attention.projection(scout),"lamp paid once, risk unchanged")
	check(scout._line_open(Vector2i(0,-9),Vector2i(8,-9),post),"clear sight")
	scout._grid.block(Vector2i(6,-9),Vector2i.ZERO)
	check(not scout._line_open(Vector2i(0,-9),Vector2i(8,-9),post),"wall occludes")
	scout._tick=0
	check(scout._sight(station)==26,"daytime")
	print("Valley acceptance: ",checks," checks, ",problems," failures")
	quit(1 if problems else 0)
