extends SceneTree
## Standalone acceptance for the extended V6 plain and the V5 read-only chart.
const Frontier=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
const Expansion=preload("res://expansion_data.gd")
const Chart=preload("res://valley_map.gd")
const Dressing=preload("res://valley_dressing.gd")
var checks:=0
var failures:=0

class View extends "res://outpost.gd":
	func _ready(): pass
	func _process(_delta:float): pass
	func setup(cfg):
		add_child(cam)
		add_child(sun)
		_setup_materials()
		preload("res://field_materials.gd").install(materials)
		land=Land.new(self,materials,731)
		land.configure(cfg.map)

func _init(): call_deferred("_test")

func _check(condition:bool,note:String):
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL "+note)

func _cell(p:Array)->Vector2i:
	return Vector2i(p[0],p[1])

func _invalid():
	var patch:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Expansion.PATH))
	for test in 7:
		var cfg:=Data.definitions()
		var before:=cfg.duplicate(true)
		var bad:=patch.duplicate(true)
		match test:
			0: bad.map.min_x=-18
			1: bad.gates[0]=[0,0]
			2: bad.ridges[0].point=[7,0]
			3: bad.patrols[0]=[[28,24],[28,26]]
			4: bad.patrols[2]=[[12,-32],[30,-32]]
			5: bad.roads[1].points[0]=[0,-90]
			6: bad.gates[0]=bad.gates[1]
		_check(not Expansion._merge(cfg,bad) and cfg==before,"atomic invalid data "+str(test))

func _routes(cfg,sim,grid):
	var home:=Vector2i(0,4)
	for entry in cfg.campaign.gates: _check(grid.reachable(_cell(entry),home),"gate "+str(entry))
	for source in cfg.sources: _check(grid.reachable(_cell(source.point)+Vector2i(0,2),home),"source "+str(source.point))
	for site in cfg.campaign.caches:
		var front:=_cell(site.point)+Vector2i(0,2)
		_check(grid.reachable(front,home),"door "+str(site.point))
		var ways:=0
		for dir in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
			if grid.reachable(front+dir,home): ways+=1
		_check(ways>=2,"two approaches "+str(site.point))
	for site in sim._sites: _check(grid.reachable(sim._entrance(site),home),"own door")

func _layouts(cfg,sim):
	# A fixed geographic map. Test 30 distinct opening layouts without making
	# any free building available to the actual campaign.
	for i in 30:
		var grid=sim._grid
		var plans:={"garden":Vector2i(i%5-2,9+i/5%2),"lumber":Vector2i(-8,i/10-1),"cabin":Vector2i(8,1)}
		for kind in plans:
			var p:Vector2i=plans[kind]
			_check(sim._zone(kind,p.x,p.y)=="","opening "+kind+" "+str(p))
			grid=grid.trial(p+sim._low(kind),p+sim._footprint(kind))
		_routes(cfg,sim,grid)
		for kind in plans:
			var entry:Vector2i=plans[kind]+Vector2i(0,sim._footprint(kind).y+1)
			_check(grid.reachable(entry,Vector2i(0,4)),"opening access "+str(i))

func _test():
	_invalid()
	var v5:=Data.definitions()
	var cfg:=Data.current()
	var sim=Frontier.new()
	if cfg.is_empty() or not sim.initialize(731,cfg):
		printerr("FAIL V6 setup")
		quit(1)
		return
	var before:Dictionary=sim.export_state()
	var state:Dictionary=sim.read_snapshot()
	var chart=Chart.new()
	root.add_child(chart)
	chart.setup(cfg)
	chart.open(state,Vector2.ZERO)
	_check(chart._grid._solid==sim._grid._solid,"same chart and simulation topology")
	_check(cfg.map.min_x==v5.map.min_x and cfg.map.max_x>v5.map.max_x and cfg.map.min_z<v5.map.min_z and cfg.map.max_z>v5.map.max_z,"wider plain")
	_check(cfg.sources==v5.sources and cfg.valley.villages==v5.valley.villages,"sites retained")
	_check(not v5.valley.has("bounds") and v5.map.max_x==37,"V5 untouched")
	for j in cfg.forest_paths.size():
		var pair:Array=cfg.forest_paths[j]
		var start:=_cell(pair[0])
		var delta:=_cell(pair[1])-start
		var old:Array=v5.forest_paths[j]
		for i in absi(delta.x)+absi(delta.y)+1:
			var p:=start+i*delta.sign()
			_check(p.length()>=30. and p.length()>maxf(_cell(old[0]).length(),_cell(old[1]).length()),"safer opening "+str(p))
			_check(sim._grid.reachable(p,Vector2i(0,4)),"patrol "+str(p))
	_layouts(cfg,sim)
	for spot in state.caches:
		chart._choose(spot.id)
		chart._choose_guard(0)
		_check(chart._distances.x>0. and chart._distances.y>0.,"round trip preview")
		for path in [chart._outbound,chart._homeward]:
			for p in path: _check(sim._grid.open(Vector2i(p)) and chart.MAP.has_point(chart._xy(p)),"preview remains on navigable chart")
	var view:=View.new()
	root.add_child(view)
	view.setup(cfg)
	var ridges=Dressing.new(view,view.materials,153)
	ridges.build(cfg.valley,view.land)
	var flat:=true
	for z in range(int(cfg.map.min_z),int(cfg.map.max_z)+1):
		for x in range(int(cfg.map.min_x),int(cfg.map.max_x)+1):
			if absf(view.land.height(x,z))>.1 or view.land._forest_edge(x,z)>0.: flat=false
	_check(flat,"all playable terrain is flat and free of canopy")
	for ridge in ridges._walls:
		var p:Vector3=ridge.base
		_check(not sim._grid.open(Vector2i(p.x,p.z)),"visible rock blocked")
		for dir in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
			var eye:Vector3=p+dir*11.+Vector3.UP*2.
			var picked:Vector2=ridges.pick_ridge(eye,p)
			var foot:Vector2=chart.ridge_foot(picked,state,Vector2(eye.x,eye.z))
			_check(foot.is_finite() and sim._grid.reachable(Vector2i(foot),Vector2i(0,4)),"reachable rock foot "+str(p))
			view.cam.position=eye
			view.land.ease_camera(view.cam,p,1./60.)
			_check(view.cam.position.y>=view.land.height(eye.x,eye.z)+.679,"camera clearance")
	for gate in cfg.campaign.gates:
		_check(chart.MAP.has_point(chart._xy(Vector2(_cell(gate)))),"border gate on map")
	var alt:=state.duplicate(true)
	alt.night_watch=true
	alt.buildings[0].sight=14
	alt.deliveries={"routes":[{"loaded":true,"blocked":false,"item":"scrap","path":[Vector2(5,6),Vector2(8,6)],"pos":Vector2(3,6)}]}
	chart.open(alt,Vector2.ZERO)
	chart._choose_guard(1)
	await process_frame
	await process_frame
	_check(sim.export_state()==before and sim.read_snapshot()==state,"previews leave the game untouched")
	var cold=Frontier.new()
	_check(cold.initialize(731,cfg) and cold.import_state(bytes_to_var(var_to_bytes(before))),"load")
	for i in 100:
		sim.step_tick()
		cold.step_tick()
	_check(sim.export_state()==cold.export_state(),"same future")
	print("EXPANSION: %d checks, %d failed, 30 layouts, %d ridges"%[checks,failures,ridges._walls.size()])
	quit(1 if failures else 0)
