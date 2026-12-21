extends SceneTree
## Compare fresh V6 and V7 maps on the production grid. All saves stay in memory.
const Sim=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
const V6={"Mühlenau":Vector2i(0,-24),"Steinried":Vector2i(29,-21),"Hohenfeld":Vector2i(30,19)}
const V7={"Mühlenau":Vector2i(0,-39),"Steinried":Vector2i(39,-37),"Hohenfeld":Vector2i(40,38)}
const BOOKS=["Physikbuch","Kochbuch","Maschinenhandbuch","Schaltplan","Stadtplan","Pflegefibel","Einsatzbericht"]
var checks:=0
var failures:=0

func _init():
	call_deferred("_test")

func _check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL "+label)

func _test():
	var old:=Sim.new()
	var current:=Sim.new()
	var cfg:=Data.next_valley()
	_check(old.initialize(731,Data.current()),"initialize V6")
	_check(not cfg.is_empty() and current.initialize(731,cfg),"initialize V7")
	if not failures:
		_compare(old,current)
		_round_trip(cfg)
		_crossing(current)
	print("VALLEY V7: %d checks, %d failed"%[checks,failures])
	quit(1 if failures else 0)

func _compare(old,current):
	var a:=_bounds(old._map)
	var b:=_bounds(current._map)
	_check(a==Rect2i(-13,-34,57,69) and b==Rect2i(-13,-56,69,114),"inclusive bounds")
	_check(b.get_area()==2*a.get_area() and b.encloses(a),"double area around existing valley")
	_check(old._sites[0].pos==current._sites[0].pos and old._entrance(old._sites[0])==current._entrance(current._sites[0]),"same starting point")
	_check(old.rules.caches[0].point==current.rules.caches[0].point,"first truck remains near camp")
	var saved:Dictionary=old.export_state()
	_check(saved.version==6 and current.export_state().version==7,"distinct save versions")
	_check(not old.import_state(current.export_state()) and not current.import_state(saved),"cannot reinterpret the other valley")
	_check(old.import_state(bytes_to_var(var_to_bytes(saved))) and old.export_state()==saved,"old save retains all V6 locations")
	var near:=_routes(old,V6,a)
	var far:=_routes(current,V7,b)
	for name in V6:
		var before:int=near.get(name,-1)
		var after:int=far.get(name,-1)
		print("%s, shortest grid route to edge in steps: V6 %d, V7 %d"%[name,before,after])
		_check(before>0 and after*2>=before*3,name+" at least 50% farther on foot")

func _bounds(area:Dictionary)->Rect2i:
	return Rect2i(area.min_x,area.min_z,area.max_x-area.min_x+1,area.max_z-area.min_z+1)

func _routes(sim,centers:Dictionary,bounds:Rect2i)->Dictionary:
	var home:Vector2i=sim._entrance(sim._sites[0])
	var routes:={}
	var gates:={}
	for raw in sim.rules.gates:
		var p:Vector2i=sim._point(raw)
		_check(not bounds.grow(-1).has_point(p) and sim._grid.reachable(p,home),"accessible border gate "+str(p))
		gates[p]=true
	_check(gates.size()==6,"six distinct gates")
	for village in sim._terrain.villages:
		var p:Vector2i=sim._point(village.point)
		var radius:=int(village.radius)
		_check(centers.get(village.name)==p and radius==(11 if village.name=="Mühlenau" else 12),village.name+" position and radius")
		# V6 clipped Mühlenau by one northern cell. V7 must fit the entire area.
		if sim._cfg.generation==7:
			_check(bounds.grow(-radius).has_point(p),village.name+" contained in map")
		routes[village.name]=_nearest(sim._grid,home,p,radius)
	_check(routes.size()==3,"three villages")
	var books:=[]
	for cache in sim.rules.caches:
		if not cache.has("artifact"): continue
		var p:Vector2i=sim._point(cache.point)
		var door:=p+Vector2i(0,2)
		var name:String=cache.artifact
		var radius:=11 if cache.village=="Mühlenau" else 12
		_check(centers.has(cache.village) and p.distance_squared_to(centers[cache.village])<=radius*radius,name+" is inside its village")
		_check(sim._grid.reachable(home,door) and sim._grid.reachable(door,home),name+" outbound and return")
		# Blocking the doorstep rules out counting a dead end reached via the door.
		var blocked=sim._grid.trial(door,door)
		var approaches:=0
		for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.UP]:
			if blocked.reachable(door+offset,home): approaches+=1
		_check(approaches>=2,name+" has two accessible door approaches")
		_check(sim._terrain.caches.any(func(v):return v.artifact==name and v.point==cache.point),name+" map and simulation agree")
		books.append(name)
	_check(books.size()==7 and BOOKS.all(func(book):return books.has(book)),"seven unique village finds")
	return routes

# The simulation's eight-way grid has symmetric edges and forbids corner cutting.
# Its one reverse field yields shortest step counts to every walkable circle cell.
func _nearest(grid,home:Vector2i,center:Vector2i,radius:int)->int:
	var target:int=grid.index(home)
	var best:=-1
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var pos:=center+Vector2i(x,y)
			if x*x+y*y>radius*radius or not grid.open(pos): continue
			var cell:int=grid.index(pos)
			var steps:=0
			while cell>=0 and cell!=target and (best<0 or steps<best):
				cell=grid.next_cell(cell,target)
				steps+=1
			if cell==target: best=steps
	return best

# At the east ridge, two separate flow fields can request the diagonals
# crossing one square. Neither actor may cut through the other's flank.
func _crossing(sim):
	var h=sim.horde
	var grid=sim._grid
	var a:int=grid.index(Vector2i(41,1))
	var b:int=grid.index(Vector2i(41,2))
	var side:int=grid.index(Vector2i(40,1))
	var diagonal:int=grid.index(Vector2i(40,2))
	h.next[0]=a
	h.next[1]=b
	h._reserved[a]=0
	h._reserved[b]=1
	_check(h._free_step(sim,0,diagonal,grid.index(Vector2i(4,2)))==side,"side lane breaks diagonal deadlock")
	h._reserved[side]=2
	_check(h._free_step(sim,0,diagonal,grid.index(Vector2i(4,2)))==-1,"still respect blocked corners")

func _round_trip(cfg:Dictionary):
	var sim:=Sim.new()
	_check(sim.initialize(731,cfg),"start school expedition")
	var school:int=sim.rules.caches.find_custom(func(c):return c.get("artifact")=="Physikbuch")
	_check(school>=0 and sim.enqueue_command(0,1,{"type":"search","person":6,"cache":school}),"send Silas")
	if school<0: return
	for i in 2000:
		sim.step_tick()
		if sim.searched[school]: break
	_check(sim.searched[school] and not sim.artifact_delivered(school),"book still in transit")
	var cold:=Sim.new()
	var loaded:=cold.initialize(731,cfg) and cold.import_state(bytes_to_var(var_to_bytes(sim.export_state())))
	_check(loaded,"load courier in transit")
	if not loaded: return
	for i in 2000:
		sim.step_tick()
		cold.step_tick()
		if sim.artifact_delivered(school): break
	_check(sim.artifact_delivered(school) and cold.read_snapshot().caches[school].archived,"book delivered after reload")
	_check(sim.export_state()==cold.export_state(),"same order and delivery on both timelines")
	print("School search and return at tick ",sim._tick)
