extends "res://colony/campaign.gd"
## V5 is data driven. Only commands and fixed ticks can change the settlement.
const Radio=preload("res://colony/radio.gd")
const Squad=preload("res://colony/squad.gd")
const Expeditions=preload("res://colony/expeditions.gd")
const Staffing=preload("res://colony/staffing.gd")
var staffing
var expeditions
var radio
var assisted:=false
const Discovery=preload("res://colony/discovery.gd")
const Barriers=preload("res://colony/barriers.gd")
const Attention=preload("res://colony/attention.gd")
var discovery
var barriers
var attention
var airmail
var _terrain:Dictionary
var _watch:Dictionary
var _routes:Array=[]
var _route_grid
var _route_sites:=-1
var _route_walls:=-1
var _route_epoch:=-1
var _clearances:={}
var _walls_epoch:=0
var _archive:=0

func _version()->int: return int(_cfg.generation) if _cfg.get("generation") in [6,7,8] else 5
func _fortified()->bool: return true

func initialize(seed_value:int,definitions:Dictionary)->bool:
	if definitions.has("incursions"):
		if not definitions.has("dawn") or not definitions.has("expeditions") or not definitions.has("pursuit"): return false
		if not definitions.incursions is Dictionary or not Horde.Incursions.valid(definitions.incursions): return false
		if not definitions.get("incursions_digest") is String or definitions.incursions_digest.length()!=64: return false
		if not definitions.get("evacuation") is Dictionary or not Horde.Incursions.Evacuation.valid(definitions.evacuation): return false
		if not definitions.get("evacuation_digest") is String or definitions.evacuation_digest.length()!=64: return false
	if definitions.has("squad") and (not definitions.squad is Dictionary or not Squad.valid(self,definitions.squad)): return false
	if not _numbers(definitions.get("aid"),["wood","food","morning_wood","morning_food","last_day"]): return false
	assisted=false
	expeditions=null
	staffing=Staffing.new() if definitions.get("generation",5)>=7 else null
	_archive=0
	if not definitions.get("valley") is Dictionary or not definitions.valley.get("blocked") is Array: return false
	if not _numbers(definitions.get("watch"),["lamp_parts","lower","upper","bonus","camp","scout","dawn","dusk"]): return false
	if not super(seed_value,definitions): return false
	_watch=_cfg.watch
	_terrain=_cfg.valley
	for rect in _terrain.blocked:
		if not rect is Dictionary or not _valid_point(rect.get("point")) or not _valid_point(rect.get("extent")): return false
		var point:=_point(rect.point)
		var radius:=_point(rect.extent)
		if radius.x<0 or radius.y<0 or not _inside(point-radius) or not _inside(point+radius): return false
		_grid.block(point,radius)
	for gate in rules.gates:
		if not _grid.open(_point(gate)): return false
	for i in _x.size():
		if not _grid.open(_grid.point(_next[i])): return false
	if not _connected(_grid): return false
	attention=Attention.new()
	barriers=Barriers.new()
	discovery=Discovery.new()
	if not attention.setup(self) or not barriers.setup(self) or not discovery.setup(self,_cfg.discovery): return false
	radio=Radio.new()
	if not radio.initialize(self): return false
	if _cfg.has("expeditions"):
		expeditions=Expeditions.new()
		if not _cfg.has("progression") or not expeditions.setup(self): return false
	if horde.incursions: horde.incursions.register(self)
	airmail=null
	if _cfg.has("airmail"):
		airmail=preload("res://colony/airmail.gd").new()
		if not airmail.setup(self): return false
	_reset_derived()
	if not _cfg.has("dawn"):
		_notice("Willkommen im Tal · Baue zuerst mit 3 einen Garten auf der Lichtung.")
	return true

func _reset_derived():
	_route_grid=null
	_route_sites=-1
	_clearances.clear()
	_routes.clear()

func _inside(p:Vector2i)->bool:
	return p.x>=_map.min_x and p.x<=_map.max_x and p.y>=_map.min_z and p.y<=_map.max_z

# Inclusive bounds. Even widths are asymmetric about a cell centre; allocating
# [-3,+3] for a 6-m hut would steal a seventh cell and block the shared lane.
func _low(kind:String)->Vector2i:
	return -Vector2i((int(_types[kind].w)-1)/2,(int(_types[kind].d)-1)/2)

func _footprint(kind:String)->Vector2i:
	return Vector2i(int(_types[kind].w)/2,int(_types[kind].d)/2)

func _block_site(grid,p:Vector2i,kind:String):
	grid.block_box(p+_low(kind),p+_footprint(kind))

func _fresh_grid():
	var grid=Grid.new(_map)
	for site in _sites: _block_site(grid,site.pos,site.kind)
	for n in _nodes: grid.block(n.pos,Vector2i.ONE*int(_map.source_radius))
	for cache in rules.caches: grid.block(_point(cache.point),Vector2i.ONE)
	for rect in _terrain.blocked: grid.block(_point(rect.point),_point(rect.extent))
	return grid

func _hq_target(p:Vector2i,j:int)->int:
	var offset:=posmod(j*5,6)-2
	var side:=Vector2i((4 if p.x>=0 else -3),offset) if absi(p.x)>absi(p.y) else Vector2i(offset,(4 if p.y>=0 else -3))
	return _grid.index(side)

func _add_site(kind:String,p:Vector2i,ready:bool):
	super(kind,p,ready)
	var site:Dictionary=_sites.back()
	if staffing: staffing.register(site)
	site.lantern=false
	if ready and _sites.size()==1: site.work=int(_types.tent.ticks)*PERCENT
	if expeditions: expeditions.refresh(self)
	if expeditions and horde.incursions: horde.incursions.register(self)
	_clearances.clear()

func _add_person(p:Vector2i):
	super(p)
	var i:=_x.size()-1
	if _cfg.has("squad") and _guards.has(i):
		_guards[i].merge({"escort":-1,"groups":0,"talent":""})
	if _cfg.has("expeditions") and _guards.has(i):
		_guards[i].merge({"plan_index":0,"prep":0,"bonus_item":"","bonus_amount":0,"bonus_source":-1})
	if _cfg.has("progression") and _guards.has(i):
		_guards[i].found_wood=0
		_guards[i].found_food=0
		_guards[i].artifacts=0

func artifact_delivered(index:int)->bool:
	if index<0 or index>=searched.size() or not rules.caches[index].has("artifact"): return false
	if not _cfg.has("progression"): return bool(searched[index])
	return bool(_archive & (1<<index))

func barrier_lock(kind:String)->String:
	if not _cfg.has("progression") or kind not in ["fence","gate"]: return ""
	var required:String=_cfg.progression.barrier_after
	for site in _sites:
		if site.kind==required and site.ready: return ""
	return "Zuerst %s fertigstellen."%_types[required].name

func _rooms(site:Dictionary)->int:
	if site.kind=="tent" and site.pos!=_sites[0].pos:
		return int(_b.tent_beds)*int(site.level) if site.ready else 0
	return super(site)

func _connected(grid)->bool:
	var home:=_entrance(_sites[0])
	for site in _sites:
		if not grid.reachable(_entrance(site),home): return false
	for node in _nodes:
		if not grid.reachable(node.pos+Vector2i(0,int(_map.source_radius)+1),home): return false
	for cache in rules.caches:
		if not grid.reachable(_point(cache.point)+Vector2i(0,2),home): return false
	for entrance in rules.gates:
		if not grid.reachable(_point(entrance),home): return false
	return true

func _test_area(kind:String,p:Vector2i)->String:
	var low:=p+_low(kind)
	var high:=p+_footprint(kind)
	if not _inside(low-Vector2i.ONE) or not _inside(high+Vector2i.ONE): return "Der Bauplatz liegt außerhalb der Lichtung."
	if kind=="fishery" and p.x!=int(rules.bank_x): return "Wähle das westliche Flussufer."
	for site in _sites:
		var a:Vector2i=site.pos+_low(site.kind)
		var b:Vector2i=site.pos+_footprint(site.kind)
		if low.x<=b.x+1 and high.x>=a.x-1 and low.y<=b.y+1 and high.y>=a.y-1:
			return "Zwischen Gebäuden muss ein Feld als Weg frei bleiben."
	if barriers.conflicts(self,kind,p): return "Halte den Zaun und seine Zugänge frei."
	for z in range(low.y-1,high.y+2):
		for x in range(low.x-1,high.x+2):
			if not _grid.open(Vector2i(x,z)): return "Fels, Fundort oder Rohstoff im Weg. Halte den Rand frei."
	for path in _cfg.forest_paths:
		var a:=_point(path[0])
		var b:=_point(path[1])
		if low.x<=maxi(a.x,b.x) and high.x>=mini(a.x,b.x) and low.y<=maxi(a.y,b.y) and high.y>=mini(a.y,b.y):
			return "Am Rand des Dorfes streifen Infizierte umher."
	var trial=_grid.trial(low,high)
	if not _connected(trial) or not trial.reachable(p+Vector2i(0,_footprint(kind).y+1),_entrance(_sites[0])):
		return "Der letzte Weg zum Lager wäre versperrt."
	return ""

func _zone(kind:String,x:int,z:int)->String:
	if not _types.has(kind): return "Kein gültiger Bauplan."
	var p:=Vector2i(x,z)
	if not _inside(p): return "Außerhalb der Karte."
	_refresh_topology()
	var key:=Vector3i(x,_types.keys().find(kind),z)
	if not _clearances.has(key):
		if _clearances.size()>256: _clearances.clear()
		_clearances[key]=_test_area(kind,p)
	return _clearances[key]

func _people_block(kind:String,x:int,z:int)->bool:
	return false if _cfg.has("dawn") else super(kind,x,z)

func can_build(kind:String,x:int,z:int)->String:
	var reason:=super(kind,x,z)
	if reason!="" or _cfg.has("dawn"): return reason
	var origin:=Vector2i(x,z)
	var low:=origin+_low(kind)
	var high:=origin+_footprint(kind)
	# Work positions can be offset by two cells from the nominal entrance.
	# An active delivery must keep its final step until that trip finishes.
	for i in _x.size():
		if _mode[i]==IDLE: continue
		var goal:Vector2i=_grid.point(_goal[i])
		if goal.x>=low.x and goal.x<=high.x and goal.y>=low.y and goal.y<=high.y:
			return "Am Ziel einer Lieferung. Warte, bis der Weg frei ist."
	return ""

# _test_area guarantees an open one-cell ring, connected to the camp.
# Prefer distinct exits, then distance and finally stable row-major order.
func _site_exit(i:int,low:Vector2i,high:Vector2i)->int:
	var best:=-1
	var best_distance:=0
	var taken:=true
	for z in range(low.y-1,high.y+2):
		for x in range(low.x-1,high.x+2):
			if x>=low.x and x<=high.x and z>=low.y and z<=high.y: continue
			var p:=Vector2i(x,z)
			var cell:int=_grid.index(p)
			var reserved:=_next.count(cell)>int(cell==_next[i])
			var distance:=(p*MM-Vector2i(_x[i],_z[i])).length_squared()
			if best<0 or (taken and not reserved) or (taken==reserved and distance<best_distance):
				taken=reserved
				best_distance=distance
				best=cell
	return best

func _redirect_work(i:int):
	# Only an offset work position can be covered. The original entrance
	# is protected by the access check and the delivery keeps its target.
	var target:=_target[i]
	var port:Vector2i
	if _task[i] in [WOOD,FOOD] and _mode[i]!=CARRY:
		var source:=_source(target)
		port=source.pos+Vector2i(0,int(_map.source_radius)+1) if target<_nodes.size() else _entrance(source)
	else:
		port=_entrance(_sites[target])
	_go(i,port,CARRY if _mode[i]==CARRY else GO,_task[i],target)

func _clear_site(j:int):
	if not _cfg.has("dawn"):
		super(j)
		return
	var site:Dictionary=_sites[j]
	var low:Vector2i=site.pos+_low(site.kind)
	var high:Vector2i=site.pos+_footprint(site.kind)
	var outside_min:=(low-Vector2i.ONE)*MM
	var outside_max:=(high+Vector2i.ONE)*MM
	for i in _x.size():
		# Include partial diagonal steps across a corner. An actor standing
		# exactly on the access lane need only cancel a step into the site.
		if _x[i]>outside_min.x and _x[i]<outside_max.x and _z[i]>outside_min.y and _z[i]<outside_max.y:
			_next[i]=_site_exit(i,low,high)
			_clearing_site[i]=j
		elif not _grid.open(_grid.point(_next[i])):
			_next[i]=_grid.index(Vector2i(_x[i],_z[i])/MM)
		var goal:Vector2i=_grid.point(_goal[i])
		if goal!=goal.clamp(low,high): continue
		if _mode[i]==IDLE:
			_goal[i]=_next[i]
			if _guards.has(i): _guards[i].moving=false
		else: _redirect_work(i)

func _refresh_topology():
	if _grid==_route_grid and _route_sites==_sites.size() and _route_walls==barriers.count() and _walls_epoch==_route_epoch: return
	_clearances.clear()
	_route_grid=_grid
	_route_sites=_sites.size()
	_route_walls=barriers.count()
	_route_epoch=_walls_epoch
	_routes.clear()
	var cells:={}
	var dest:int=_grid.index(_entrance(_sites[0]))
	for i in range(1,_sites.size()):
		var start:int=_grid.index(_entrance(_sites[i]))
		while start>=0 and not cells.has(start):
			cells[start]=true
			_routes.append(_grid.point(start))
			if start==dest: break
			start=_grid.next_cell(start,dest)

func _recount_lumber():
	_bonus=0
	for site in _sites:
		if site.ready and site.kind=="lumber": _bonus=maxi(_bonus,int(site.level)*int(_b.lumber_bonus))

func _work_site(i:int):
	var j:=_target[i]
	if _damaged(j): return
	if not _clearing_site.is_empty() and _clearing_site.find_key(j)!=null: return
	var site:Dictionary=_sites[j]
	var new_job:=not bool(site.ready) and site.has("auto_staff")
	var population:=_x.size()
	super(i)
	if site.ready and not site.upgrading:
		if new_job: staffing.opened(j)
		if site.kind=="lumber": _recount_lumber()
		if site.kind=="cabin" and population==_x.size(): _notice("Wohnhütte fertig · weitere Betten verfügbar.")

func _unlock(kind:String)->String:
	if kind=="lab" and _cfg.has("dawn") and not channel_open("radio"):
		return "Das Labor ist ab dem zweiten Morgen verfügbar."
	return super(kind)

func channel_open(channel:String)->bool:
	if not _cfg.has("dawn"): return true
	var day:=int(_cfg.dawn[channel+"_day"])
	return _clock()>=(day-1)*1440+int(_watch.dawn)

func enqueue_command(tick:int,sequence:int,command:Dictionary)->bool:
	if result!="playing" or tick<_tick or sequence<0 or _commands.get(tick,{}).has(sequence): return false
	match command.get("type"):
		"airmail","donate_crate":
			if not airmail or not airmail.accepts(self,tick,command): return false
		"auto_staff":
			if not staffing or command.size()!=3 or not command.get("site") is int or command.site<0 or not command.get("enabled") is bool: return false
		"decision":
			if not channel_open("council"): return false
			if not expeditions or command.size()!=3 or not command.get("window") is int or command.window<0 or not command.get("choice") is int or command.choice not in [0,1]: return false
		"expedition":
			if not expeditions or command.size()!=4 or not command.get("person") is int or not _guards.has(command.person): return false
			if not command.get("cache") is int or command.cache<0 or command.cache>=searched.size() or not command.get("choice") is int or command.choice not in [1,2]: return false
		"escort","training","team","rally":
			if not _cfg.has("squad") or not Squad.accepts(self,command): return false
		"aid":
			if tick!=0 or assisted or command.size()!=1: return false
		"radio":
			if not channel_open("radio"): return false
			if not radio.accepts(command): return false
		"lamp":
			if not command.get("site") is int: return false
			command={"type":"lamp","site":command.site}
		"research":
			if not discovery.accepts(command): return false
		"barrier","unfence","refence":
			if not barriers.accepts(command): return false
		_: return super(tick,sequence,command)
	if not _commands.has(tick): _commands[tick]={}
	_commands[tick][sequence]=command.duplicate(true)
	return true

func _apply(cmd:Dictionary):
	if _cfg.has("squad") and cmd.type in ["move","stop","attack","station","search"] and _guards.has(cmd.get("person")):
		_guards[cmd.person].escort=-1
	if expeditions and cmd.type=="search" and _guards.has(cmd.person):
		for guard in _guards.values():
			if guard.cache==cmd.cache and guard.plan_index>0: return
		_guards[cmd.person].plan_index=0
		_guards[cmd.person].prep=0
	match cmd.type:
		"airmail","donate_crate": airmail.apply(self,cmd)
		"auto_staff": staffing.toggle(self,cmd.site,cmd.enabled)
		"station","assign":
			var i:int=cmd.person
			if not staffing or i<0 or i>=_station.size() or _guards.has(i):
				super(cmd)
				return
			var old:=_station[i]
			staffing.before_order(self,cmd)
			super(cmd)
			staffing.after_order(self,cmd,old)
		"expedition": expeditions.send(self,cmd)
		"decision": expeditions.decide(self,cmd)
		"escort","training","team","rally": Squad.apply(self,cmd)
		"aid":
			if _tick!=0 or assisted: return
			assisted=true
			_deliver_aid(int(_cfg.aid.wood),int(_cfg.aid.food))
		"radio": radio.apply(self,cmd)
		"lamp":
			if cmd.site<0 or cmd.site>=_sites.size(): return
			var site:Dictionary=_sites[cmd.site]
			if site.kind!="tower" or not site.ready or site.lantern: return
			if stores.parts<_watch.lamp_parts:
				_notice("Für die Laterne fehlen noch %d Bauteile."%(int(_watch.lamp_parts)-stores.parts))
				return
			stores.parts-=int(_watch.lamp_parts)
			site.lantern=true
			_event("lamp",site.pos*MM)
			_notice("Laterne installiert · Besetze den Hochsitz für mehr Nachtsicht.")
		"barrier","unfence","refence":
			if cmd.type=="barrier":
				var reason:=barrier_lock(cmd.kind)
				if not reason.is_empty():
					_notice(reason)
					return
			barriers.apply(self,cmd)
			_walls_epoch+=1
		"research":
			if _cfg.has("dawn") and cmd.action in Discovery.PROJECT_ORDERS and _unlock("lab")!="": return
			discovery.apply(self,cmd)
		"repair":
			var before:=integrity
			super(cmd)
			if integrity>before: discovery.repaired()
		_: super(cmd)

# Query only. Use a single reverse field per guard for all candidate cells
# around a blocked click. The actual command is validated again on arrival.
func reachable_formation(cell:Vector2i,ids:Array)->Array:
	var slots:=formation(cell,ids.size())
	if slots.size()<ids.size(): return []
	for k in ids.size():
		if not _guards.has(ids[k]) or _grid.next_cell(_grid.index(slots[k]),_next[ids[k]])<0: return []
	return slots

func _loaded_mm(i:int)->int:
	return discovery.loaded_mm(super(i))

func _move(i:int,goal:=-1,pace:=0)->bool:
	if horde.incursions and horde.incursions.down(i): return false
	if goal<0: goal=_goal[i]
	if barriers.wait_at_gate(self,i,goal): return false
	# A guard already walking into a shared cell has right of way. At equal
	# distance the stable guard iteration order reserves the cell first.
	# Only reserve the incoming edge, so swaps and shared towers cannot lock.
	if _cfg.has("squad") and _guards.has(i) and _next[i]!=_goal[i] and _grid.point(_next[i])*MM==Vector2i(_x[i],_z[i]):
		var dest:int=_grid.next_cell(_next[i],_goal[i])
		for peer in _guards:
			if peer==i or _next[peer]!=dest or not _guards[peer].hp: continue
			if _grid.point(dest)*MM!=Vector2i(_x[peer],_z[peer]): return false
	return super(i,goal,pace)

func _deposit(i:int):
	if _task[i]==FOOD: discovery.harvest(_amount[i])
	super(i)

func _dropoff(i:int):
	if discovery.has("L1"): discovery.dropoff(self,i)
	else: super(i)

func _rate(i:int)->int:
	return discovery.rate(self,i,super(i))

func _damaged(j:int)->bool:
	return horde.incursions!=null and horde.incursions.closed(self,j)

func _shift(i:int)->bool:
	if horde.incursions:
		if horde.incursions.down(i): return true
		if horde.incursions.refuge.shift(self,i): return true
	if super(i): return true
	if _mode[i]==POST and _damaged(_station[i]): return true
	return _mode[i]==HARVEST and _target[i]>=_nodes.size() and _damaged(_target[i]-_nodes.size())

func _staff(id:int)->int:
	if not horde.incursions: return super(id)
	if _damaged(id): return 0
	var count:=0
	for i in _station.size():
		if _station[i]==id and _mode[i]==POST and not horde.incursions.down(i): count+=1
	return count

func _status(j:int)->String:
	if _damaged(j): return "Beschädigt"
	if discovery.automatic(self,j): return discovery.automatic_status(self,j)
	return super(j)

func _duty(i:int):
	if _sites[_station[i]].kind=="lab": return
	super(i)

func _guard_tick(i:int):
	var g:Dictionary=_guards[i]
	if _on_deck(g) and _damaged(g.tower):
		_can_act(i)
		return
	if g.get("escort",-1)>=0: Squad.update(self,i,g)
	var cache:int=g.cache
	var available:=cache>=0 and not searched[cache]
	super(i)
	if available: _finish_search(i,g,cache)
	if expeditions:
		if available and searched[cache]: expeditions.collect(self,g,cache)
		if g.cache<0:
			g.plan_index=0
			g.prep=0
		if g.bonus_amount: expeditions.unload(self,i,g)
	if _has_recovery(g): _unload_recovery(i,g)

func _finish_search(i:int,g:Dictionary,cache:int):
	var target:Dictionary=rules.caches[cache]
	if not target.has("artifact") and not target.has("recovery"): return
	# A unique book fits in the archive even when the ordinary warehouse is full.
	if not searched[cache] and g.cache<0 and g.hp>0 and _distance(i,_point(target.point))<=rules.search_distance:
		if not target.has("artifact") and _available(FOOD)<=0 and _available(WOOD)<=0: return
		searched[cache]=1
		_event("loot",_origin(i))
	if not searched[cache]: return
	if target.has("artifact"):
		if target.has("recovery"):
			g.artifacts|=1<<cache
			_notice("%s · %s im Gepäck"%[target.name,target.artifact])
		else: _notice("%s · %s im Archiv"%[target.name,target.artifact])
	# Only the guard who actually clears the cache collects the extra bundle.
	# A later order may divert the trip. The goods stay with this guard until
	# reaching the entrance, including across a save/load or a second search.
	if target.has("recovery"):
		g.found_wood+=int(target.recovery.wood)
		g.found_food+=int(target.recovery.food)
		_order_guard({"type":"move","person":i,"point":_entrance(_sites[0])})

func _has_recovery(g:Dictionary)->bool:
	return g.has("artifacts") and (g.artifacts or g.found_wood or g.found_food)

func _unload_recovery(i:int,g:Dictionary):
	if g.hp<=0: return
	if _distance(i,_entrance(_sites[0]))>_cfg.progression.return_mm: return
	# Existing reservations take priority. Anything that doesn't fit stays on
	# the guard and can be deposited after the next meal or building purchase.
	var wood:=clampi(_available(WOOD),0,g.found_wood)
	var food:=clampi(_available(FOOD),0,g.found_food)
	if wood+food>0:
		g.found_wood-=wood
		g.found_food-=food
		_wood+=wood
		_food+=food
		_notice("%s bringt %d Holz und %d Nahrung ins Lager."%[_cfg.people[i].name,wood,food])
	if g.artifacts:
		var titles:=PackedStringArray()
		for j in searched.size():
			if g.artifacts & (1<<j): titles.append(rules.caches[j].artifact)
		_archive|=g.artifacts
		g.artifacts=0
		_notice("%s · %s im Archiv"%[_cfg.people[i].name,", ".join(titles)])

func _resident(i:int)->Dictionary:
	var row:=super(i)
	var g:Dictionary=row.guard
	if g.get("moving",false) and _cfg.has("squad") and g.tower<0:
		var cell:int=_next[i]
		var path:=PackedVector2Array()
		# Follow the exact field used by _move, including reserved next cell.
		# The result is a detached polyline, never part of a save.
		for unused in int(_map.max_x-_map.min_x+_map.max_z-_map.min_z+2):
			path.append(Vector2(_grid.point(cell)))
			if cell==_goal[i]: break
			cell=_grid.next_cell(cell,_goal[i])
			if cell<0: break
		row.route=path
	if _has_recovery(g):
		row.recovery={"wood":g.found_wood,"food":g.found_food}
		if g.moving and g.cache<0 and _goal[i]==_grid.index(_entrance(_sites[0])):
			row.activity="Auf dem Rückweg"
	if _clearing_site.has(i) and g.get("hp",1)>0: row.activity="Räumt den Bauplatz"
	elif horde.incursions: horde.incursions.refuge.describe(row)
	return row

func _deliver_aid(wood:int,food:int):
	var delivered_wood:=clampi(_available(WOOD),0,wood)
	var delivered_food:=clampi(_available(FOOD),0,food)
	_wood+=delivered_wood
	_food+=delivered_food
	if delivered_wood+delivered_food>0:
		_notice("Starthilfe · %d Holz und %d Nahrung eingetroffen."%[delivered_wood,delivered_food])
	else:
		_notice("Starthilfe · Beide Vorräte sind bereits voll.")

func _notice(text:String):
	super(text)
	if staffing: staffing.notice_site=-1

func step_tick():
	if result!="playing":
		events.clear()
		return
	super()
	if result!="playing":
		if staffing: staffing.step(self)
		return
	barriers.step(self)
	discovery.step(self)
	if staffing: staffing.step(self)
	attention.step(self)
	if airmail: airmail.step(self)
	# Fire exactly on the first tick of dawn, even across a save/load.
	if assisted and _tick%int(rules.minute_ticks)==0 and _clock()%1440==int(_watch.dawn) and _day()<=_cfg.aid.last_day:
		_deliver_aid(int(_cfg.aid.morning_wood),int(_cfg.aid.morning_food))

func _night()->bool:
	var t:=_clock()%1440
	return t>=_watch.dusk or t<_watch.dawn

func _sight(site:Dictionary)->int:
	var deck:=-1
	for i in site.workers:
		var g:Dictionary=_guards[i]
		if g.hp and _on_deck(g) and not _damaged(g.tower): deck=maxi(deck,g.deck)
	if deck<0: return 0
	if not _night(): return int(rules.deck_ranges[deck])
	return int(_watch.lower if deck==0 else _watch.upper)+(int(_watch.bonus) if site.lantern else 0)

func _line_open(start:Vector2i,end:Vector2i,site:Dictionary)->bool:
	var delta:=end-start
	var n:=maxi(absi(delta.x),absi(delta.y))
	var low:=start+_low(site.kind)
	var high:=start+_footprint(site.kind)
	for i in range(1,n):
		var p:=Vector2i(start.x+roundi(float(delta.x*i)/n),start.y+roundi(float(delta.y*i)/n))
		if p.x>=low.x and p.x<=high.x and p.y>=low.y and p.y<=high.y: continue
		if not _grid.open(p): return false
	return true

func _scout_sight()->Array[Vector3]:
	# Snapshot-local circles (x, z, squared radius). Keep them out of the
	# saved state so a reassignment or change of watch takes effect at once.
	var circles:Array[Vector3]=[Vector3(0,0,int(_watch.camp)*int(_watch.camp))]
	for i in _guards:
		if not _guards[i].hp or _on_deck(_guards[i]): continue
		var reach:=int(_watch.scout)
		if _guards[i].get("talent")=="scout": reach+=int(_cfg.squad.scout_bonus)
		var p:=Vector2(_x[i],_z[i])/MM
		circles.append(Vector3(p.x,p.y,reach*reach))
	return circles

func _detected(pos:Vector2,sites:Array,circles:Array[Vector3])->bool:
	for circle in circles:
		if pos.distance_squared_to(Vector2(circle.x,circle.y))<=circle.z: return true
	for site in sites:
		if site.sight<=0 or site.pos.distance_squared_to(pos)>site.sight*site.sight: continue
		if _line_open(Vector2i(site.pos),Vector2i(pos.round()),site): return true
	return false

func preview_risk(p:Vector2i)->Dictionary:
	return attention.projection(self,p)

func _snapshot_zombies()->Array:
	# Keep stable IDs and fresh mutable rows even for expired wave actors.
	# Forest patrols can respawn and always need the full animation payload.
	var deaths:PackedInt32Array=horde.death
	var plan:Array=horde.plan
	var patrols:int=_cfg.forest_paths.size()
	var rows:=[]
	rows.resize(_foes.size())
	for j in rows.size():
		var death:=deaths[j]
		if death>=0 and _tick-death>=64 and j>=patrols:
			rows[j]={"id":j,"hp":0,"wave":plan[j].wave,"death":death,"detected":false}
		else:
			var row:=_wanderer(j)
			if row.hp==0: row.detected=false
			rows[j]=row
	return rows

func read_snapshot()->Dictionary:
	var s:=super()
	if staffing: staffing.decorate(self,s)
	_refresh_topology()
	s.paths=_routes.duplicate()
	s.risk=attention.projection(self)
	if expeditions: expeditions.decorate(self,s)
	s.risk.cleared=attention.cleared(self)
	s.barriers=barriers.snapshot(self)
	s.research=discovery.snapshot(self)
	if _cfg.has("dawn"): s.research.unlocked=_unlock("lab")==""
	s.assisted=assisted
	s.radio=radio.snapshot(self)
	s.buildings[0].radio_active=s.radio.ready>0
	s.palisade=discovery.has("B1")
	s.night_watch=_night()
	if _cfg.has("progression"):
		for kind in ["fence","gate"]: s.locks[kind]=barrier_lock(kind)
		for cache in s.caches:
			if cache.has("artifact"): cache.archived=artifact_delivered(cache.id)
	var lookouts:=[]
	for site in s.buildings:
		site.lantern=_sites[site.id].lantern
		site.sight=_sight(site) if site.kind=="tower" else 0
		if site.sight>0: lookouts.append(site)
		site.automated=false
		site.running=false
		if site.kind=="lab":
			site.status="In Betrieb" if site.present and s.research.current!="" and not s.research.paused else "Bereit"
	for machine in s.research.sites:
		var site:Dictionary=s.buildings[machine.id]
		site.automated=machine.installed
		site.running=machine.installed and machine.status=="In Betrieb"
	var circles:Array[Vector3]=[]
	if s.night_watch: circles=_scout_sight()
	for j in horde.living:
		var z:Dictionary=s.zombies[j]
		z.detected=not s.night_watch or _detected(z.pos,lookouts,circles)
	if horde.incursions: horde.incursions.decorate(self,s)
	if airmail: s.airmail=airmail.snapshot(self)
	return s

func export_state()->Dictionary:
	var s:=super()
	if horde.incursions: s.incursions=horde.incursions.save(self)
	if airmail and airmail.at>=0: s.airmail=airmail.save(self)
	if not _clearing_site.is_empty(): s.clearing_site=_clearing_site.duplicate()
	if staffing: s.staffing=staffing.save()
	s.attention=attention.save()
	if expeditions: s.expeditions=expeditions.save()
	s.barriers=barriers.save()
	s.research=discovery.save()
	s.assisted=assisted
	s.radio=radio.save()
	if _cfg.has("progression"): s.archive=_archive
	return s

func _valid_step(i:int,next:Vector2i)->bool:
	if not _clearing_site.has(i): return super(i,next)
	# The only permitted longer step is to the perimeter of this exact
	# reserved site, before construction starts. Never cross other terrain.
	var j:int=_clearing_site[i]
	if j<=0 or j>=_sites.size(): return false
	var site:Dictionary=_sites[j]
	if site.ready or site.work!=0 or _mode[i] not in [IDLE,GO,CARRY]: return false
	var low:Vector2i=site.pos+_low(site.kind)-Vector2i.ONE
	var high:Vector2i=site.pos+_footprint(site.kind)+Vector2i.ONE
	var pos:=Vector2i(_x[i],_z[i])
	if pos!=pos.clamp(low*MM,high*MM) or pos==next*MM: return false
	return next==next.clamp(low,high) and (next.x in [low.x,high.x] or next.y in [low.y,high.y])

func _restore(s:Dictionary)->bool:
	if not s.get("assisted") is bool: return false
	assisted=s.assisted
	if s.has("clearing_site"):
		if not _cfg.has("dawn") or not s.clearing_site is Dictionary: return false
		for i in s.clearing_site:
			if not i is int or i<0 or not s.clearing_site[i] is int: return false
		_clearing_site=s.clearing_site.duplicate()
	if not s.get("_tick") is int or not attention.restore(self,s.get("attention"),s._tick): return false
	if not super(s): return false
	if s.has("incursions"):
		if not horde.incursions or not horde.incursions.restore(self,s.incursions): return false
	if s.has("airmail"):
		if not airmail or not s.has("incursions") or not airmail.restore(self,s.airmail): return false
	for i in _clearing_site:
		if i>=_x.size(): return false
	if expeditions and not expeditions.restore(self,s.get("expeditions")): return false
	if _cfg.has("squad"):
		for i in _guards:
			var g:Dictionary=_guards[i]
			if g.talent not in Squad.TALENTS or g.groups<0 or g.groups>7: return false
			if g.talent!="" and _rank(i)<_cfg.squad.talent_rank: return false
			if g.escort < -1 or g.escort>=_x.size() or g.escort==i: return false
			if _guards.has(g.escort) and _guards[g.escort].escort==i: return false
	if _cfg.has("progression"):
		if not s.get("archive") is int or s.archive<0: return false
		_archive=s.archive
		var pending:=0
		var wood:=0
		var food:=0
		for j in searched.size():
			if searched[j]:
				if rules.caches[j].has("artifact"): pending|=1<<j
				wood+=int(rules.caches[j].recovery.wood)
				food+=int(rules.caches[j].recovery.food)
		if (_archive & pending)!=_archive: return false
		pending^=_archive
		for g in _guards.values():
			if (pending & g.artifacts)!=g.artifacts: return false
			pending^=g.artifacts
			if g.found_wood<0 or g.found_food<0 or g.found_wood>wood or g.found_food>food: return false
			wood-=g.found_wood
			food-=g.found_food
		if pending!=0: return false
	for site in _sites:
		if site.lantern and (site.kind!="tower" or not site.ready): return false
	_recount_lumber()
	if not discovery.restore(self,s.get("research")): return false
	if staffing and not staffing.restore(self,s.get("staffing")): return false
	if not barriers.restore(self,s.get("barriers")): return false
	if not radio.restore(self,s.get("radio")): return false
	if not _connected(_grid): return false
	_reset_derived()
	return true

func _adopt_extra(candidate):
	super(candidate)
	staffing=candidate.staffing
	_archive=candidate._archive
	expeditions=candidate.expeditions
	attention=candidate.attention
	airmail=candidate.airmail
	barriers=candidate.barriers
	discovery=candidate.discovery
	assisted=candidate.assisted
	radio=candidate.radio
	_reset_derived()
