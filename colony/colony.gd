extends RefCounted
## Small independent simulation for the 3D playable prototype. Input is injected
## as definitions and commands. All production and movement run at 20 Hz.
const Grid=preload("res://colony/grid.gd")
const MM:=Grid.MM
const JOBS:=["auto","wood","food","build","guard"]
const IDLE:=0
const GO:=1
const HARVEST:=2
const CARRY:=3
const BUILD:=4
const POST:=5
const DUTY:=4
const ARROWS:=5
const STATES:=["idle","go","harvest","carry","build","post"]
const WOOD:=1
const FOOD:=2
const WORK:=3
const TASKS:=["","wood","food","build","post","arrows"]
const PERCENT:=100
var _tick:=0
var _cfg:Dictionary
var _b:Dictionary
var _types:Dictionary
var _map:Dictionary
var _grid
var _commands:={}
var _sites:Array=[]
var _nodes:Array=[]
var _wood:=0
var _food:=0
var _cap:=0
var _beds:=0
var _hungry:=0
var _bonus:=0
var _message:=""
var _message_tick:=-1
var _seed:=0
var _home:=PackedInt32Array()
var _station:=PackedInt32Array()
var _guards:Dictionary={}
var _foes:Array=[]
var _bolts:=0
var _arrows:=0
# Fixed-point resident state, indexed by permanent person ID. "_next" denotes
# the exact waypoint committed during a step, even when tasks are reassigned.
var _x:=PackedInt32Array()
var _z:=PackedInt32Array()
var _next:=PackedInt32Array()
var _goal:=PackedInt32Array()
var _face_x:=PackedInt32Array()
var _face_z:=PackedInt32Array()
var _mode:=PackedInt32Array()
var _task:=PackedInt32Array()
var _job:=PackedInt32Array()
var _timer:=PackedInt32Array()
var _amount:=PackedInt32Array()
var _total:=PackedInt32Array()
var _target:=PackedInt32Array()
var _delivered:=PackedInt32Array()
var _moving:=PackedByteArray()
# Person -> unfinished site. During clearance _next is the reserved exit,
# while _goal still describes the job or order to resume outside.
var _clearing_site:={}

static func _point(p:Array)->Vector2i:
	return Vector2i(int(p[0]), int(p[1]))

static func _valid_point(value)->bool:
	return value is Array and value.size()==2 and _integer(value[0]) and _integer(value[1])

static func _integer(value)->bool:
	return value is int or (value is float and is_finite(value) and value==floor(value))

static func _numbers(data,keys:Array,minimum:=1)->bool:
	if not data is Dictionary: return false
	for key in keys:
		if not _integer(data.get(key)) or data[key]<minimum: return false
	return true

static func _valid(cfg:Dictionary)->bool:
	if not _numbers(cfg.get("map"),["min_x","max_x","min_z","max_z"],-1000): return false
	var bounds:Dictionary=cfg.map
	if not _valid_point(bounds.get("tent")) or not _numbers(bounds,["border","clearance","source_radius"]): return false
	if bounds.min_x>=bounds.max_x or bounds.min_z>=bounds.max_z or bounds.max_x>1000 or bounds.max_z>1000: return false
	if not _numbers(cfg.get("opening"),["wood","food"],0) or not _numbers(cfg.opening,["people","capacity","beds"]): return false
	if cfg.opening.people>cfg.opening.beds or maxf(cfg.opening.wood,cfg.opening.food)>cfg.opening.capacity: return false
	if not _numbers(cfg.get("balance"),["meal_ticks","ration","hungry_rate","target_meals","walk_mm","loaded_mm",
			"retry_ticks","wood_stock","food_stock","wood_regrow_ticks","food_regrow_ticks","garden_grow_ticks",
			"garden_limit","garden_yield","garden_pick_ticks","depot_capacity","lumber_bonus","extra_beds",
			"zombie_mm","zombie_rest_ticks","crew_limit","batch_ticks","batch_size","batch_cost","watch_range","guard_range","quiver","initial_arrows","shot_delay","enemy_hp","guard_speed","tent_beds","tent_storage","arrow_capacity","guard_health","harm_range","harm_period","harm","recovery_period","recovery","safe_time","respawn","experience","kill_experience","rank_step","range_bonus","delay_bonus","armor","sprint","bolt_power","bolt_cost","bolt_ticks","bolt_size","gear_rank","revive"]): return false
	for kind in ["wood","food"]:
		if not _numbers(cfg.balance.get(kind),["work_ticks","amount"]): return false
	if not cfg.get("catalog") is Dictionary: return false
	for key in ["tent","cabin","lumber","garden","depot","smith","tower"]:
		var type=cfg.catalog.get(key)
		if not _numbers(type,["w","d","upgrade","duration"]) or not _numbers(type,["wood","food","ticks","limit"],0): return false
		if not type.get("name") is String or not type.get("desc") is String: return false
		if key!="tent" and type.ticks<=0: return false
	if not cfg.get("people") is Array or cfg.people.size()<cfg.opening.people: return false
	for i in cfg.people.size():
		var p=cfg.people[i]
		if not p is Dictionary or not p.get("job") in JOBS or not p.get("specialty") in JOBS: return false
		for k in ["name","bio","trait"]:
			if not p.get(k) is String: return false
		for k in ["work_rate","extra","loaded_rate"]:
			if p.has(k) and not _numbers(p,[k]): return false
		if i<cfg.opening.people and not _valid_point(p.get("start")): return false
	if not cfg.get("sources") is Array or not cfg.get("forest_paths") is Array: return false
	for source in cfg.sources:
		if not source is Dictionary or not _valid_point(source.get("point")) or not source.get("kind") in ["wood","food"]: return false
	for path in cfg.forest_paths:
		if not path is Array or path.size()!=2 or not _valid_point(path[0]) or not _valid_point(path[1]): return false
		var d:=_point(path[0])-_point(path[1])
		if (d.x==0)==(d.y==0): return false
	return true

func initialize(seed_value:int, definitions:Dictionary)->bool:
	if not _valid(definitions): return false
	_cfg=definitions.duplicate(true)
	_b=_cfg.balance
	_types=_cfg.catalog
	for spec in _types.values():
		for key in ["w","d","wood","food","ticks","limit"]: spec[key]=int(spec[key])
	_map=_cfg.map
	_grid=Grid.new(_map)
	_seed=seed_value
	_tick=0
	_station.clear()
	_home.clear()
	_guards.clear()
	_arrows=0
	_bolts=0
	_foes.clear()
	for path in _cfg.forest_paths: _foes.append({"hp":int(_b.enemy_hp),"return_at":0,"attack":0})
	_hungry=0
	_bonus=0
	_commands.clear()
	_nodes.clear()
	_sites.clear()
	_x.clear()
	_z.clear()
	_next.clear()
	_goal.clear()
	_face_x.clear()
	_face_z.clear()
	_mode.clear()
	_task.clear()
	_job.clear()
	_timer.clear()
	_amount.clear()
	_total.clear()
	_target.clear()
	_delivered.clear()
	_moving.clear()
	_clearing_site.clear()
	_wood=int(_cfg.opening.wood)
	_food=int(_cfg.opening.food)
	_cap=int(_cfg.opening.capacity)
	_beds=int(_cfg.opening.beds)
	var half:=Vector2i(_types.tent.w/2,_types.tent.d/2)
	var tent:=_point(_map.tent)
	if not _grid.open(tent-half) or not _grid.open(tent+half): return false
	_add_site("tent",tent,true)
	var radius:=int(_map.source_radius)
	for source in _cfg.sources:
		var p:=_point(source.point)
		var max_stock:=int(_b[source.kind+"_stock"])
		if not _grid.open(p-Vector2i.ONE*radius) or not _grid.open(p+Vector2i.ONE*radius): return false
		_nodes.append({"kind":source.kind,"pos":p,"stock":max_stock,"max_stock":max_stock,"growth":0})
		_grid.block(p,Vector2i.ONE*radius)
	for i in int(_cfg.opening.people):
		var spawn:=_point(_cfg.people[i].start)
		if not _grid.open(spawn): return false
		_add_person(spawn)
	_notice("Das Lager steht. Die ersten Sammeltrupps brechen auf.")
	return true

func _add_person(p:Vector2i):
	var profile:Dictionary=_cfg.people[_x.size()]
	_x.append(p.x*MM)
	_z.append(p.y*MM)
	_next.append(_grid.index(p))
	_goal.append(_grid.index(p))
	_face_x.append(0)
	_face_z.append(1)
	_mode.append(IDLE)
	_task.append(0)
	_job.append(JOBS.find(profile.job))
	_home.append(0)
	_station.append(-1)
	if profile.job=="guard":
		_guards[_x.size()-1]={"hp":int(_b.guard_health),"xp":0,"arrows":int(_b.initial_arrows),"bolts":0,"gear":0,"enemy":-1,"moving":false,"cool":0,"last_hurt":-1,"last_shot":-1,"victim":-1,"revive":0}
	_timer.append(0)
	_amount.append(0)
	_total.append(0)
	_target.append(-1)
	_delivered.append(0)
	_moving.append(0)

func _add_site(kind:String,p:Vector2i,ready:bool):
	_sites.append({"kind":kind,"pos":p,"ready":ready,"work":0,"stock":0,"growth":0,"level":1,"upgrading":false,"production":0,"cool":0,"victim":-1,"last_shot":-1})
	_block_site(_grid,p,kind)

# Only a successful build order may redirect people. Rebuilding the grid
# during import happens before the saved resident positions are available.
func _clear_site(_j:int):
	for i in _guards:
		if _guards[i].moving and not _grid.open(_grid.point(_goal[i])):
			_guards[i].moving=false
			_goal[i]=_next[i]

func _block_site(grid,p:Vector2i,kind:String):
	var spec:Dictionary=_types[kind]
	grid.block(p,Vector2i(spec.w/2,spec.d/2))

func _notice(text:String):
	_message=text
	_message_tick=_tick

func _zone(kind:String,x:int,z:int)->String:
	if kind=="tent" or not _types.has(kind): return "Hierfür gibt es keinen Bauplan."
	if x<_map.min_x or x>_map.max_x or z<_map.min_z or z>_map.max_z: return "Außerhalb der freien Baufläche."
	var spec:Dictionary=_types[kind]
	var w:=int(spec.w)
	var d:=int(spec.d)
	var gap:=int(_map.clearance)*2
	if mini(x-int(_map.min_x),int(_map.max_x)-x)*2<w+int(_map.border)*2 or mini(z-int(_map.min_z),int(_map.max_z)-z)*2<d+int(_map.border)*2:
		return "Außerhalb der freien Baufläche."
	var count:=0
	for site in _sites:
		var other:Dictionary=_types[site.kind]
		if site.kind==kind: count+=1
		if absi(site.pos.x-x)*2<w+other.w+gap and absi(site.pos.y-z)*2<d+other.d+gap:
			return "Zu nah an einem Gebäude. Lass Platz für Wege."
	if spec.limit>0 and count>=spec.limit: return "%s ist schon eingeplant." % spec.name
	for resource in _nodes:
		var pad:=int(_map.source_radius)*2+gap
		if absi(resource.pos.x-x)*2<w+pad and absi(resource.pos.y-z)*2<d+pad: return "Der Sammelplatz muss zugänglich bleiben."
	return ""

func can_build(kind:String,x:int,z:int)->String:
	var reason:=_zone(kind,x,z)
	if not reason.is_empty(): return reason
	var spec:Dictionary=_types[kind]
	if _people_block(kind,x,z): return "Eine Person steht auf dem Bauplatz."
	if _wood<spec.wood: return "Noch %d Holz nötig." % (spec.wood-_wood)
	if _food<spec.food: return "Noch %d Nahrung nötig." % (spec.food-_food)
	return ""

func _people_block(kind:String,x:int,z:int)->bool:
	var spec:Dictionary=_types[kind]
	var w:=int(spec.w)
	var d:=int(spec.d)
	for i in _x.size():
		var waypoint:Vector2i=_grid.point(_next[i])
		if (absi(_x[i]-x*MM)*2<=(w+1)*MM and absi(_z[i]-z*MM)*2<=(d+1)*MM) or (absi(waypoint.x-x)*2<=w and absi(waypoint.y-z)*2<=d):
			return true
	return false

func enqueue_command(tick:int,sequence:int,command:Dictionary)->bool:
	if tick<_tick or sequence<0: return false
	var copy:Dictionary
	match command.get("type"):
		"build":
			if not command.get("kind") is String or not command.get("x") is int or not command.get("z") is int: return false
			copy={"type":"build","kind":command.kind,"x":command.x,"z":command.z}
		"upgrade":
			if not command.get("site") is int: return false
			copy={"type":"upgrade","site":command.site}
		"station","home":
			if not command.get("site") is int or not command.get("person") is int: return false
			copy={"type":command.type,"person":command.person,"site":command.site}
		"move","attack","equip","restock","stop":
			if not command.get("person") is int: return false
			if command.type=="move" and not command.get("point") is Vector2i: return false
			if command.type=="attack" and not command.get("enemy") is int: return false
			copy={"type":command.type,"person":command.person}
			if command.type=="move": copy.point=command.point
			if command.type=="attack": copy.enemy=command.enemy
		"assign":
			if command.get("job")=="guard": return false
			if not command.get("person") is int or not command.get("job") in JOBS: return false
			copy={"type":"assign","person":command.person,"job":command.job}
		_: return false
	if not _commands.has(tick): _commands[tick]={}
	if _commands[tick].has(sequence): return false
	_commands[tick][sequence]=copy
	return true

func _apply(cmd:Dictionary):
	match cmd.get("type",""):
		"build":
			if not cmd.get("kind") is String or not cmd.get("x") is int or not cmd.get("z") is int: return
			var kind:String=cmd.kind
			var reason:=can_build(kind,cmd.x,cmd.z)
			if not reason.is_empty():
				_notice(reason)
				return
			var spec:Dictionary=_types[kind]
			_wood-=int(spec.wood)
			_food-=int(spec.food)
			_add_site(kind,Vector2i(cmd.x,cmd.z),false)
			for i in _x.size():
				if _station[i]<0 and _amount[i]==0 and (_job[i]==WORK or _job[i]==0 or not _has_builder()) and _task[i]!=WORK: _release(i)
			_clear_site(_sites.size()-1)
			_notice("%s in Auftrag gegeben." % spec.name)
		"upgrade","home","station": _manage(cmd)
		"move","attack","equip","restock","stop": _order_guard(cmd)
		"assign":
			if not cmd.get("person") is int or not cmd.get("job") in JOBS: return
			var i:int=cmd.person
			if i<0 or i>=_x.size() or _guards.has(i): return
			_station[i]=-1
			_job[i]=JOBS.find(cmd.job)
			# A carrier must always finish their real delivery before switching.
			if _amount[i]==0: _release(i)
			_notice("%s hat eine neue Aufgabe." % _cfg.people[i].name)

func _has_builder()->bool:
	for k in _job.size():
		if _station[k]<0 and _job[k] in [WORK,0]: return true
	return false

func _release(i:int):
	_mode[i]=IDLE
	_task[i]=0
	_target[i]=-1
	_timer[i]=0
	_total[i]=0
	_moving[i]=0

func _distance(i:int,p:Vector2i)->int:
	return absi(_x[i]-p.x*MM)+absi(_z[i]-p.y*MM)

func _entrance(site:Dictionary)->Vector2i:
	return site.pos+Vector2i(0,int(_types[site.kind].d)/2+1)

func _go(i:int,p:Vector2i,phase:int,kind:int,target:int):
	# A small set of workstations keeps neighbours from occupying one point.
	var best_score:=2147483647
	for dx in [0,-1,1,-2,2]:
		var station:=p+Vector2i(dx,0)
		if not _grid.open(station): continue
		var cell:int=_grid.index(station)
		var score:=absi(dx)
		for j in _goal.size():
			if i!=j and _goal[j]==cell: score+=3
		if score<best_score:
			best_score=score
			_goal[i]=cell
	_mode[i]=phase
	_target[i]=target
	_task[i]=kind
	_timer[i]=0
	_total[i]=0

func _dropoff(i:int):
	var best:=0
	var distance:=2147483647
	for j in _sites.size():
		var site:Dictionary=_sites[j]
		if not site.ready: continue
		if not site.kind in ["tent","depot"] and not (site.kind=="lumber" and j==_station[i] and _task[i]==WOOD): continue
		var cost:=_distance(i,_entrance(site))
		if j==_station[i]: cost=-1
		if cost<distance:
			distance=cost
			best=j
	_go(i,_entrance(_sites[best]),CARRY,_task[i],best)

func _source(target:int)->Dictionary:
	return _nodes[target] if target<_nodes.size() else _sites[target-_nodes.size()]

func _yield_for(i:int,kind:int)->int:
	var profile:Dictionary=_cfg.people[i]
	var amount:=int(_b[TASKS[kind]].amount)
	if kind==WOOD: amount+=_bonus
	if profile.specialty==TASKS[kind]: amount+=int(profile.get("extra",0))
	return amount

func _available(kind:int)->int:
	var room:=_cap-(_wood if kind==WOOD else _food)
	for j in _x.size():
		if _task[j]!=kind: continue
		room-=_amount[j] if _amount[j]>0 else _yield_for(j,kind)
	return room

func _harvest_order(i:int,kind:int)->bool:
	if _available(kind)<=0: return false
	var best:=-1
	var point:=Vector2i.ZERO
	var distance:=2147483647
	for j in _nodes.size()+_sites.size():
		var resource:=_source(j)
		var garden:=j>=_nodes.size()
		# A deliberately vacated V7 garden stays unstaffed until released.
		if garden and _station[i]!=j-_nodes.size() and (resource.has("auto_staff") or _station.has(j-_nodes.size())): continue
		if _station[i]>=0 and _sites[_station[i]].kind=="garden" and j!=_nodes.size()+_station[i]: continue
		if garden and (kind!=FOOD or resource.kind!="garden" or not resource.ready): continue
		if not garden and resource.kind!=TASKS[kind]: continue
		if resource.stock<=0: continue
		var reserved:=0
		for k in _x.size():
			if _task[k]==kind and _target[k]==j and _mode[k]!=CARRY: reserved+=_yield_for(k,kind)
		if reserved>=resource.stock: continue
		var port:Vector2i=_entrance(resource) if garden else resource.pos+Vector2i(0,int(_map.source_radius)+1)
		var cost:=_distance(i,port)
		if garden:
			cost-=int(_b.food.work_ticks-_b.garden_pick_ticks)*int(_b.walk_mm)
		if cost<distance:
			best=j
			distance=cost
			point=port
	if best<0: return false
	_go(i,point,GO,kind,best)
	return true

func _choose(i:int):
	var job:=_job[i]
	if _station[i]>=0:
		var j:=_station[i]
		var site:Dictionary=_sites[j]
		match site.kind:
			"smith","tower": _go(i,_entrance(site),GO,DUTY,j)
			"garden":
				if not _harvest_order(i,FOOD): _go(i,_entrance(site),GO,DUTY,j)
			"lumber":
				if not _harvest_order(i,WOOD): _go(i,_entrance(site),GO,DUTY,j)
			"depot":
				var chosen:=FOOD if _food<_wood else WOOD
				if not _harvest_order(i,chosen) and not _harvest_order(i,3-chosen): _go(i,_entrance(site),GO,DUTY,j)
			_: _go(i,_entrance(site),GO,DUTY,j)
		return
	# If no builder or generalist is assigned, the first free worker steps in.
	if job==WORK or job==0 or (not _has_builder() and not _task.has(WORK)):
		for j in _sites.size():
			if _sites[j].ready and not _sites[j].upgrading: continue
			var helpers:=0
			for k in _x.size():
				if _task[k]==WORK and _target[k]==j: helpers+=1
			if helpers>=int(_b.crew_limit): continue
			_go(i,_entrance(_sites[j]),GO,WORK,j)
			return
	var preferred:=job
	if job==WORK: preferred=WOOD
	if job==0:
		preferred=FOOD if _food<_meal_cost()*int(_b.target_meals) else WOOD
	if _harvest_order(i,preferred): return
	if (job==WORK or job==0) and _harvest_order(i,FOOD if preferred==WOOD else WOOD): return
	_timer[i]=int(_b.retry_ticks)

func _rate(i:int)->int:
	var profile:Dictionary=_cfg.people[i]
	var rate:=PERCENT
	if profile.specialty==TASKS[_task[i]] or profile.specialty=="auto": rate=int(profile.get("work_rate",PERCENT))
	return maxi(1,rate*int(_b.hungry_rate)/PERCENT) if _hungry>0 else rate

func _loaded_mm(_i:int)->int:
	return int(_b.loaded_mm)

func _move(i:int,goal:=-1,pace:=0)->bool:
	if goal<0: goal=_goal[i]
	var p:=Vector2i(_x[i],_z[i])
	var to:Vector2i=_grid.point(_next[i])*MM
	if to==p:
		if _next[i]==goal: return true
		var dest:int=_grid.next_cell(_next[i],goal)
		if dest<0:
			if goal!=_goal[i]: return false
			# Defensive: no path must never silently discard cargo.
			if _amount[i]>0: _dropoff(i)
			else: _release(i)
			return false
		_next[i]=dest
		to=_grid.point(dest)*MM
	var diff:=to-p
	var speed:=int(_b.walk_mm)
	if pace>0:
		speed=pace
	elif _guards.has(i):
		speed=int(_b.guard_speed)+(int(_b.sprint) if _rank(i)>=5 else 0)
		if _guards[i].get("talent")=="stamina": speed+=int(_cfg.squad.endurance_mm)
	elif _mode[i]==CARRY:
		speed=_loaded_mm(i)*int(_cfg.people[i].get("loaded_rate",PERCENT))/PERCENT
	# Truncated 1/sqrt(2) in thousandths. Movement never uses float delta.
	if diff.x!=0 and diff.y!=0: speed=maxi(1,speed*707/1000)
	_face_x[i]=signi(diff.x)
	_face_z[i]=signi(diff.y)
	_x[i]+=clampi(diff.x,-speed,speed)
	_z[i]+=clampi(diff.y,-speed,speed)
	_moving[i]=1
	return false

func _start_work(i:int):
	_face_x[i]=0
	_face_z[i]=-1
	if _task[i]==DUTY:
		_mode[i]=POST
		return
	if _task[i]==WORK:
		_mode[i]=BUILD
		return
	var source:=_source(_target[i])
	_face_x[i]=signi(source.pos.x*MM-_x[i])
	_mode[i]=HARVEST
	_timer[i]=0
	var duration:=int(_b[TASKS[_task[i]]].work_ticks) if _target[i]<_nodes.size() else int(_b.garden_pick_ticks)
	_total[i]=duration*PERCENT

func _work_site(i:int):
	var site:Dictionary=_sites[_target[i]]
	var spec:Dictionary=_types[site.kind]
	site.work+=_rate(i)
	var required:=int(spec.duration if site.upgrading else spec.ticks)*PERCENT
	if site.work<required: return
	if site.upgrading:
		site.upgrading=false
		site.level=2
	site.work=required
	site.ready=true
	match site.kind:
		"tent":
			_beds+=int(_b.tent_beds)
			_cap+=int(_b.tent_storage)
		"cabin":
			_beds+=int(_b.extra_beds)
			if _x.size()<_cfg.people.size() and _x.size()<_beds:
				var spawn:=_entrance(site)+Vector2i(-1,0)
				_add_person(spawn if _grid.open(spawn) else _entrance(site))
				_home[_x.size()-1]=_target[i]
		"lumber": _bonus+=int(_b.lumber_bonus)
		"depot": _cap+=int(_b.depot_capacity)
	_notice("%s · Stufe %d fertig" % [spec.name,site.level] if site.kind!="cabin" else "Wohnhütte fertig. %s zieht ein."%_cfg.people[_x.size()-1].name)
	# Release all helpers, including those still on the way.
	var complete:=_target[i]
	for k in _x.size():
		if _task[k]==WORK and _target[k]==complete: _release(k)

func _work_source(i:int):
	_timer[i]+=_rate(i)
	if _timer[i]<_total[i]: return
	var source:=_source(_target[i])
	var free:=_cap-(_wood if _task[i]==WOOD else _food)
	for j in _x.size():
		if _task[j]==_task[i]: free-=_amount[j]
	var take:=mini(mini(free,source.stock),_yield_for(i,_task[i]))
	if take<=0:
		_release(i)
		return
	source.stock-=take
	_amount[i]=take
	_dropoff(i)

func _deposit(i:int):
	if _task[i]==ARROWS: _sites[_target[i]].stock+=_amount[i]
	elif _task[i]==WOOD: _wood+=_amount[i]
	else: _food+=_amount[i]
	_delivered[i]+=_amount[i]
	_amount[i]=0
	_release(i)

func _damaged(_j:int)->bool: return false

func _grow():
	for source in _nodes:
		if source.stock==source.max_stock: continue
		source.growth+=1
		var period:=int(_b[source.kind+"_regrow_ticks"])
		if source.growth>=period:
			source.growth=0
			source.stock+=1
	for j in _sites.size():
		var site:Dictionary=_sites[j]
		if site.kind!="garden" or not site.ready or site.stock>=int(_b.garden_limit)*site.level or _damaged(j): continue
		site.growth+=1
		if site.growth>=int(_b.garden_grow_ticks):
			site.growth=0
			site.stock=mini(int(_b.garden_limit)*int(site.level),site.stock+int(_b.garden_yield))

func _meal_cost()->int:
	return _x.size()*int(_b.ration)

func step_tick():
	if _commands.has(_tick):
		var batch:Dictionary=_commands[_tick]
		var seq:=batch.keys()
		seq.sort()
		for n in seq: _apply(batch[n])
		_commands.erase(_tick)
	_grow()
	for i in _x.size():
		_moving[i]=0
		if _clearing_site.has(i):
			# A stop or reassignment can change the follow-up order, never
			# strand someone inside an already reserved footprint.
			if _guards.has(i) and not _can_act(i): continue
			_move(i)
			if _grid.point(_next[i])*MM==Vector2i(_x[i],_z[i]): _clearing_site.erase(i)
			continue
		if _guards.has(i):
			_guard_tick(i)
			continue
		if _shift(i): continue
		match _mode[i]:
			IDLE:
				if _timer[i]>0: _timer[i]-=1
				else: _choose(i)
			GO:
				if _move(i): _start_work(i)
			CARRY:
				if _move(i): _deposit(i)
			HARVEST: _work_source(i)
			BUILD: _work_site(i)
			POST: _duty(i)
	_defend()
	_tick+=1
	if _tick%int(_b.meal_ticks)==0:
		var ration:=int(_b.ration)
		var fed:=_serve(_x.size(),ration)
		_hungry=_x.size()-fed
		if _hungry>0: _notice("Nahrung fehlt. Die Arbeit verlangsamt sich.")


func _shift(_i:int)->bool: return false

func _serve(count:int,ration:int)->int:
	var fed:=mini(count,_food/ration)
	_food-=fed*ration
	return fed

func _progress(site:Dictionary)->float:
	if site.ready and not site.upgrading: return 1.
	var spec:Dictionary=_types[site.kind]
	return float(site.work)/(int(spec.duration if site.upgrading else spec.ticks)*PERCENT)

func _activity(i:int)->String:
	if _guards.has(i):
		var g:Dictionary=_guards[i]
		if g.hp==0: return "Erholt sich"
		if g.moving: return "Unterwegs"
		if g.arrows+g.bolts==0: return "Vorrat leer"
		if g.enemy>=0: return "Greift an"
		return "Hält Wache"
	if _mode[i]==POST: return "Im Dienst"
	if _task[i]==ARROWS: return "Liefert Pfeile"
	if _task[i]==DUTY: return "Zum Arbeitsplatz"
	match _mode[i]:
		GO: return ["","Zum Wald","Zur Ernte","Zur Baustelle"][_task[i]]
		HARVEST:
			if _task[i]==WOOD: return "Sammelt Holz"
			return "Erntet Gemüse" if _target[i]>=_nodes.size() else "Pflückt Beeren"
		CARRY: return "Bringt Holz" if _task[i]==WOOD else "Bringt Nahrung"
		BUILD: return "Baut "+_types[_sites[_target[i]].kind].name
	if (_job[i]==WOOD and _wood==_cap) or (_job[i]==FOOD and _food==_cap) or (_food==_cap and _wood==_cap): return "Lager voll"
	return "Bereit"

func _resident(i:int)->Dictionary:
	var profile:Dictionary=_cfg.people[i]
	var progress:=0.
	if _mode[i]==BUILD: progress=_progress(_sites[_target[i]])
	elif _mode[i]==HARVEST: progress=float(_timer[i])/_total[i]
	return {"id":i,"name":profile.name,"trait":profile.trait,"bio":profile.bio,"specialty":profile.specialty,
		"job":JOBS[_job[i]],"task":TASKS[_task[i]],"activity":_activity(i),"state":STATES[_mode[i]],
		"pos":Vector2(_x[i],_z[i])/MM,"direction":Vector2(_face_x[i],_face_z[i]).normalized(),
		"walking":bool(_moving[i]),"cargo":TASKS[_task[i]] if _amount[i]>0 else "","amount":_amount[i],
		"home":_home[i],"station":_station[i],"target":_target[i],"guard":_guards.get(i,{}).duplicate(),
		"role":_sites[_station[i]].kind if _station[i]>=0 else JOBS[_job[i]],"rank":_rank(i) if _guards.has(i) else 0,
		"delivered":_delivered[i],"progress":progress}

func _wanderer(i:int)->Dictionary:
	var path:Array=_cfg.forest_paths[i]
	var a:=_point(path[0])*MM
	var b:=_point(path[1])*MM
	var unit:=(b-a).sign()
	var speed:=int(_b.zombie_mm)
	var length:=absi(b.x-a.x)+absi(b.y-a.y)
	var leg:=(length+speed-1)/speed+int(_b.zombie_rest_ticks)
	var phase:=posmod(_tick+posmod(_seed+i,leg),leg*2)
	var elapsed:=phase%leg
	var travelled:=mini(length,elapsed*speed)
	if phase>=leg:
		a=b
		unit=-unit
	return {"id":i,"hp":_foes[i].hp,"pos":Vector2(a+unit*travelled)/MM,"direction":Vector2(unit),"walking":travelled<length}

func _snapshot_zombies()->Array:
	var zombies:=[]
	for i in _foes.size(): zombies.append(_wanderer(i))
	return zombies

func read_snapshot()->Dictionary:
	var residents:=[]
	var buildings:=[]
	var sources:=[]
	for i in _x.size(): residents.append(_resident(i))
	for i in _sites.size():
		var site:Dictionary=_sites[i]
		var type:Dictionary=_types[site.kind]
		buildings.append({"id":i,"kind":site.kind,"pos":Vector2(site.pos),"w":type.w,"d":type.d,
			"ready":site.ready,"progress":_progress(site),"stock":site.stock,"level":site.level,"upgrading":site.upgrading,
			"beds":_rooms(site),"workers":_members(_station,i),"residents":_members(_home,i),"present":_staff(i),
			"production":site.production,"limit":_limit(site),"last_shot":site.last_shot,"victim":site.victim})
	for i in _nodes.size():
		var n:Dictionary=_nodes[i]
		sources.append({"id":i,"kind":n.kind,"pos":Vector2(n.pos),"stock":n.stock,"max_stock":n.max_stock})
	return {"tick":_tick,"wood":_wood,"food":_food,"capacity":_cap,"arrows":_arrows,"bolts":_bolts,"beds":_beds,"stats":_b.duplicate(true),"hungry":_hungry,
		"meal_cost":_meal_cost(),"meal_in":int(_b.meal_ticks)-_tick%int(_b.meal_ticks),
		"people":residents,"buildings":buildings,"sources":sources,"zombies":_snapshot_zombies(),
		"catalog":_types.duplicate(true),"message":_message,"message_tick":_message_tick}


# Only these fields cross the binary save boundary. Geometry, definition
# tables, snapshots and route fields are always rebuilt in fresh buffers.
const RESIDENT_COLUMNS := ["_x","_z","_next","_goal","_face_x","_face_z","_mode","_task","_job",
	"_timer","_amount","_total","_target","_delivered","_moving","_station","_home"]
const COUNTERS := ["_seed","_tick","_wood","_food","_hungry","_message_tick","_arrows","_bolts"]

func _version()->int: return 2
func _max_gear()->int: return 1
func _max_hp(_j:int)->int: return int(_b.enemy_hp)
func _adopt_extra(_candidate): pass

func export_state()->Dictionary:
	var state:={"version":_version(),"guards":_guards.duplicate(true),"foes":_foes.duplicate(true),"message":_message,"orders":_commands.duplicate(true),
		"sites":_sites.duplicate(true),"sources":_nodes.duplicate(true)}
	for key in RESIDENT_COLUMNS: state[key]=get(key).duplicate()
	for key in COUNTERS: state[key]=get(key)
	return state

func import_state(state:Dictionary)->bool:
	if _cfg.is_empty(): return false
	var candidate=get_script().new()
	if not candidate.initialize(0,_cfg) or not candidate._restore(state): return false
	# Atomic publication. No mutable values from the caller survive _restore.
	for key in COUNTERS: set(key,candidate.get(key))
	for key in RESIDENT_COLUMNS: set(key,candidate.get(key))
	_message=candidate._message
	_commands=candidate._commands
	_sites=candidate._sites
	_guards=candidate._guards
	_foes=candidate._foes
	_nodes=candidate._nodes
	_cap=candidate._cap
	_beds=candidate._beds
	_bonus=candidate._bonus
	_grid=candidate._grid
	_clearing_site=candidate._clearing_site
	_adopt_extra(candidate)
	return true

func _restore(state:Dictionary)->bool:
	if not state.get("version") is int or state.version!=_version(): return false
	if not state.get("message") is String or state.message.length()>512: return false
	_message=state.message
	for key in COUNTERS:
		if not state.get(key) is int: return false
		set(key,state[key])
	if _tick<0 or _message_tick<0 or _message_tick>_tick: return false
	if not state.get("orders") is Dictionary: return false
	for when in state.orders:
		if not when is int or not state.orders[when] is Dictionary: return false
		for seq in state.orders[when]:
			if not seq is int or not state.orders[when][seq] is Dictionary: return false
			if not enqueue_command(when,seq,state.orders[when][seq]): return false
	if not state.get("sources") is Array or state.sources.size()!=_nodes.size(): return false
	for i in _nodes.size():
		var row=state.sources[i]
		var original:Dictionary=_nodes[i]
		if not row is Dictionary or not row.get("stock") is int or not row.get("growth") is int: return false
		if row.stock<0 or row.stock>original.max_stock or row.growth<0 or row.growth>=int(_b[original.kind+"_regrow_ticks"]): return false
		original.stock=row.stock
		original.growth=row.growth
		if original!=row: return false
	if not state.get("sites") is Array or state.sites.is_empty() or not state.sites[0] is Dictionary: return false
	if _arrows<0 or _bolts<0 or _arrows>int(_b.arrow_capacity)*2 or _bolts>int(_b.arrow_capacity)*2: return false
	if not state.get("guards") is Dictionary or state.guards.size()!=_guards.size(): return false
	for i in _guards:
		var g=state.guards.get(i)
		if not g is Dictionary or g.size()!=_guards[i].size(): return false
		for key in _guards[i]:
			if not g.has(key) or typeof(g[key])!=typeof(_guards[i][key]): return false
		if g.hp<0 or g.hp>_b.guard_health or g.gear<0 or g.gear>_max_gear() or g.xp<0 or g.arrows<0 or g.arrows>_b.quiver or g.bolts<0 or g.bolts>_b.quiver: return false
		if g.enemy< -1 or g.enemy>=_foes.size() or g.victim< -1 or g.victim>=_foes.size(): return false
		_guards[i]=g.duplicate()
	if not state.get("foes") is Array or state.foes.size()!=_foes.size(): return false
	for j in _foes.size():
		var row=state.foes[j]
		if not row is Dictionary or row.size()!=_foes[j].size(): return false
		for key in _foes[j]:
			if not row.get(key) is int or row[key]<0: return false
		if row.hp>_max_hp(j): return false
		_foes[j]=row.duplicate()
	var population:=int(_cfg.opening.people)
	for i in state.sites.size():
		var site=state.sites[i]
		if not site is Dictionary or not site.get("kind") is String or not site.get("pos") is Vector2i or not site.get("ready") is bool: return false
		if i==0:
			if site.kind!="tent" or site.pos!=_sites[0].pos or not site.ready: return false
		else:
			if not _zone(site.kind,site.pos.x,site.pos.y).is_empty(): return false
			_add_site(site.kind,site.pos,site.ready)
		if site.size()!=_sites[i].size(): return false
		for key in _sites[i]:
			if not site.has(key) or typeof(site[key])!=typeof(_sites[i][key]): return false
		if site.level not in [1,2] or (site.upgrading and (not site.ready or site.level!=1)) or (not site.ready and site.level!=1): return false
		if site.victim< -1 or site.victim>=_foes.size() or site.cool<0 or site.production<0: return false
		for key in ["work","growth","stock"]:
			if not site.get(key) is int or site[key]<0: return false
		var required:=int(_types[site.kind].duration if site.upgrading or site.level==2 else _types[site.kind].ticks)*PERCENT
		if site.work>required or (site.ready and not site.upgrading)!=(site.work==required): return false
		if site.growth>=int(_b.garden_grow_ticks) or site.stock>_limit(site): return false
		if not site.kind in ["tower","garden"] and site.stock!=0: return false
		if site.kind!="garden" and site.growth!=0: return false
		if not site.ready and (site.stock or site.growth or site.production): return false
		_sites[i]=site.duplicate()
		if site.ready:
			match site.kind:
				"tent":
					var additions:int=site.level-1 if i==0 else site.level
					_beds+=int(_b.tent_beds)*additions
					_cap+=int(_b.tent_storage)*additions
				"lumber": _bonus+=int(_b.lumber_bonus)*int(site.level)
				"cabin":
					_beds+=_rooms(site)
					population=mini(population+int(site.level),mini(_cfg.people.size(),_beds))
				"depot": _cap+=int(_b.depot_capacity)*int(site.level)
	if _hungry<0 or _hungry>population or _food<0 or _food>_cap or _wood<0 or _wood>_cap: return false
	for key in RESIDENT_COLUMNS:
		if typeof(state.get(key))!=typeof(get(key)) or state[key].size()!=population: return false
		set(key,state[key].duplicate())
	for j in _sites.size():
		if _home.count(j)>_rooms(_sites[j]) or _station.count(j)>_sites[j].level: return false
	var inbound:=[0,_wood,_food]
	for i in population:
		if not _valid_person(i): return false
		if _mode[i]==CARRY and _task[i]!=ARROWS:
			inbound[_task[i]]+=_amount[i]
			if inbound[_task[i]]>_cap: return false
	return true

func _valid_step(i:int,next:Vector2i)->bool:
	return absi(_x[i]-next.x*MM)<=MM and absi(_z[i]-next.y*MM)<=MM

func _valid_person(i:int)->bool:
	if _job[i]<0 or _job[i]>=JOBS.size() or _task[i]<0 or _task[i]>=TASKS.size(): return false
	if _mode[i]<0 or _mode[i]>=STATES.size() or _moving[i]>1 or _delivered[i]<0: return false
	if _amount[i]<0 or _timer[i]<0 or _total[i]<0 or absi(_face_x[i])>1 or absi(_face_z[i])>1: return false
	if _next[i]<0 or _goal[i]<0: return false
	var next:Vector2i=_grid.point(_next[i])
	if not _grid.open(next) or not _valid_step(i,next): return false
	if _home[i]<0 or _home[i]>=_sites.size() or _station[i]< -1 or _station[i]>=_sites.size(): return false
	if _station[i]>=0 and (_guards.has(i) or not _sites[_station[i]].ready or _rooms(_sites[_station[i]])>0): return false
	if _guards.has(i)!=(_job[i]==JOBS.find("guard")): return false
	if _guards.has(i) and (_mode[i]!=IDLE or not _grid.open(_grid.point(_goal[i])) and _guards[i].moving): return false
	if _mode[i]==IDLE:
		return _task[i]==0 and _target[i]==-1 and _amount[i]==0 and _timer[i]<=int(_b.retry_ticks) and _total[i]==0
	if _task[i]==0 or _target[i]<0: return false
	var destination:Vector2i=_grid.point(_goal[i])
	if not _grid.reachable(next,destination): return false
	var port:Vector2i
	var target:=_target[i]
	if _task[i] in [DUTY,ARROWS]:
		if target>=_sites.size() or not _sites[target].ready: return false
		port=_entrance(_sites[target])
		if destination.y!=port.y or absi(destination.x-port.x)>2: return false
		if _task[i]==ARROWS: return _mode[i]==CARRY and _sites[target].kind=="tower" and _amount[i]>0 and _amount[i]<=int(_b.batch_size)
		return target==_station[i] and _amount[i]==0 and (_mode[i]==GO or (_mode[i]==POST and next==destination and Vector2i(_x[i],_z[i])==destination*MM))
	if _mode[i]==CARRY:
		if _task[i]==WORK or target>=_sites.size() or not _sites[target].ready or not _sites[target].kind in ["tent","depot","lumber"]: return false
		if _sites[target].kind=="lumber" and _task[i]!=WOOD: return false
		if _amount[i]<=0 or _amount[i]>_yield_for(i,_task[i]): return false
		port=_entrance(_sites[target])
	else:
		if _amount[i]!=0: return false
		if _task[i]==WORK:
			if not _mode[i] in [GO,BUILD] or target>=_sites.size() or (_sites[target].ready and not _sites[target].upgrading): return false
			port=_entrance(_sites[target])
		else:
			if not _mode[i] in [GO,HARVEST] or target>=_nodes.size()+_sites.size(): return false
			var source:=_source(target)
			if target<_nodes.size():
				if source.kind!=TASKS[_task[i]]: return false
				port=source.pos+Vector2i(0,int(_map.source_radius)+1)
			else:
				if source.kind!="garden" or not source.ready or _task[i]!=FOOD: return false
				port=_entrance(source)
	if _mode[i]==HARVEST:
		var duration:=int(_b[TASKS[_task[i]]].work_ticks) if target<_nodes.size() else int(_b.garden_pick_ticks)
		if _total[i]!=duration*PERCENT or _timer[i]>=_total[i]: return false
	elif _total[i]!=0 or _timer[i]!=0: return false
	if _mode[i] in [BUILD,HARVEST] and (destination!=next or Vector2i(_x[i],_z[i])!=destination*MM): return false
	return destination.y==port.y and absi(destination.x-port.x)<=2


func _members(column:PackedInt32Array,id:int)->Array:
	var ids:=[]
	for i in column.size():
		if column[i]==id: ids.append(i)
	return ids

func _staff(id:int)->int:
	var count:=0
	for i in _station.size():
		if _station[i]==id and _mode[i]==POST: count+=1
	return count

func _rooms(site:Dictionary)->int:
	if not site.ready: return 0
	if site.kind=="tent": return int(_cfg.opening.beds)+(int(_b.tent_beds) if site.level==2 else 0)
	return int(_b.extra_beds)*int(site.level) if site.kind=="cabin" else 0

func _limit(site:Dictionary)->int:
	return int(_b.garden_limit if site.kind=="garden" else _b.arrow_capacity)*int(site.level)

func _manage(cmd:Dictionary):
	var j:int=cmd.site
	if j<0 or j>=_sites.size(): return
	var site:Dictionary=_sites[j]
	if not site.ready: return
	if cmd.type=="upgrade":
		if site.level>=2 or site.upgrading: return
		var cost:=int(_types[site.kind].upgrade)
		if _wood<cost:
			_notice("Noch %d Holz für den Ausbau nötig."%(cost-_wood))
			return
		_wood-=cost
		site.upgrading=true
		site.work=0
		for k in _job.size():
			if _station[k]<0 and _amount[k]==0 and _job[k] in [WORK,0] and _task[k]!=WORK: _release(k)
		_notice("Ausbau beauftragt.")
		return
	var i:int=cmd.person
	if i<0 or i>=_x.size(): return
	if cmd.type=="home":
		if _home[i]==j: return
		if _home.count(j)>=_rooms(site):
			_notice("Alle Betten sind belegt.")
			return
		_home[i]=j
		_notice("%s zieht um."%_cfg.people[i].name)
		return
	if _rooms(site)>0 or _guards.has(i): return
	if _station[i]==j:
		_station[i]=-1
	else:
		if _station.count(j)>=site.level:
			_notice("Arbeitsplätze belegt. Erst jemanden abmelden.")
			return
		if _station.count(-1)<=_guards.size()+1 and _station[i]<0:
			_notice("Eine freie Person muss für Baustellen bleiben.")
			return
		_station[i]=j
	if _amount[i]==0: _release(i)
	_notice("%s · %s"%[_cfg.people[i].name,"Zuweisung aufgehoben" if _station[i]<0 else _types[site.kind].name])

func _duty(i:int):
	var site:Dictionary=_sites[_station[i]]
	if site.kind=="tower": return
	if site.kind!="smith":
		_timer[i]+=1
		if _timer[i]>=int(_b.retry_ticks): _release(i)
		return
	for j in _sites.size():
		var tower:Dictionary=_sites[j]
		if tower.kind!="tower" or not tower.ready: continue
		var room:=_limit(tower)-int(tower.stock)
		for k in _task.size():
			if _task[k]==ARROWS and _target[k]==j: room-=_amount[k]
		if room>0 and _arrows>0:
			_amount[i]=mini(_arrows,mini(room,int(_b.batch_size)))
			_arrows-=_amount[i]
			_go(i,_entrance(tower),CARRY,ARROWS,j)
			return
	var advanced:bool=site.level==2 and _arrows>=int(_b.batch_size) and _bolts<_limit(site)
	if not advanced and _arrows>=_limit(site): return
	var cost:=int(_b.bolt_cost if advanced else _b.batch_cost)
	if _wood<cost: return
	site.production+=_rate(i)
	var period:=int(_b.bolt_ticks if advanced else _b.batch_ticks)*PERCENT
	if site.production<period: return
	site.production=0
	_wood-=cost
	if advanced: _bolts=mini(_limit(site),_bolts+int(_b.bolt_size))
	else: _arrows=mini(_limit(site),_arrows+int(_b.batch_size))

func _rank(i:int)->int:
	return mini(5,int(_guards[i].xp)/int(_b.rank_step))

func _order_guard(cmd:Dictionary):
	var i:int=cmd.person
	if not _guards.has(i): return
	var g:Dictionary=_guards[i]
	if not g.hp: return
	match cmd.type:
		"move":
			if not _grid.reachable(_grid.point(_next[i]),cmd.point):
				_notice("Wähle einen freien Punkt auf der Lichtung.")
				return
			g.enemy=-1
			_goal[i]=_grid.index(cmd.point)
			g.moving=true
		"attack":
			var id:int=cmd.enemy
			if id<0 or id>=_foes.size() or not _foes[id].hp: return
			g.enemy=id
			g.moving=false
		"stop":
			g.enemy=-1
			g.moving=false
		"restock":
			_supply(g)
		"equip":
			if g.gear==1: g.gear=0
			elif _rank(i)<int(_b.gear_rank): _notice("Für die Armbrust ist Rang %d nötig."%int(_b.gear_rank))
			else:
				_supply(g)
				if g.bolts>0: g.gear=1
				else: _notice("Bolzen fehlen. Baue die Schmiede aus und besetze sie.")

func _supply(g:Dictionary):
	var taken:=mini(_arrows,int(_b.quiver)-int(g.arrows))
	_arrows-=taken
	g.arrows+=taken
	taken=mini(_bolts,int(_b.quiver)-int(g.bolts))
	if g.xp<int(_b.gear_rank)*int(_b.rank_step): return
	_bolts-=taken
	g.bolts+=taken

func _enemy_pos(j:int)->Vector2i:
	return Vector2i((_wanderer(j).pos*MM).round())

func _in_range(i:int,rank:int)->int:
	return int(_b.guard_range)+(int(_b.range_bonus) if rank>=2 else 0)

func _nearest(pos:Vector2i,radius:int,_shooter:=-1)->int:
	var best:=-1
	var dist:=radius*radius*MM*MM
	for j in _foes.size():
		if _foes[j].hp==0: continue
		var diff:=_enemy_pos(j)-pos
		var d:=diff.x*diff.x+diff.y*diff.y
		if d<=dist:
			best=j
			dist=d
	return best

func _strike(j:int,i:int,power:int):
	var foe:Dictionary=_foes[j]
	foe.hp=maxi(0,foe.hp-power)
	if foe.hp==0: foe.return_at=_tick+int(_b.respawn)
	if i>=0:
		var old:=_rank(i)
		_guards[i].xp+=int(_b.experience)+(int(_b.kill_experience) if foe.hp==0 else 0)
		if old!=_rank(i): _notice("%s · Rang %d erreicht"%[_cfg.people[i].name,_rank(i)])

func _can_act(i:int)->bool:
	var g:Dictionary=_guards[i]
	if g.hp<=0:
		if _tick>=g.revive: g.hp=int(_b.guard_health)
		return false
	var rank:=_rank(i)
	if g.hp<int(_b.guard_health) and rank>=1 and _tick-g.last_hurt>=int(_b.safe_time) and _tick%int(_b.recovery_period)==0:
		g.hp=mini(int(_b.guard_health),g.hp+int(_b.recovery))
	return true

func _guard_tick(i:int):
	if not _can_act(i): return
	var g:Dictionary=_guards[i]
	var rank:=_rank(i)
	if g.moving:
		if not _grid.open(_grid.point(_goal[i])) or _move(i): g.moving=false
		return
	var pos:=Vector2i(_x[i],_z[i])
	var reach:=_in_range(i,rank)
	var j:int=g.enemy
	if j>=0 and not _foes[j].hp:
		g.enemy=-1
		j=-1
	if j<0: j=_nearest(pos,reach,i)
	if j<0: return
	var target:=_enemy_pos(j)
	var delta:=target-pos
	if delta.x*delta.x+delta.y*delta.y>reach*reach*MM*MM or not _clear_shot(pos,j,false):
		var cell:=target/MM
		cell.x=clampi(cell.x,_map.min_x,_map.max_x)
		cell.y=clampi(cell.y,_map.min_z,_map.max_z)
		if _grid.open(cell):
			_goal[i]=_grid.index(cell)
			_move(i)
		return
	_face_x[i]=signi(delta.x)
	_face_z[i]=signi(delta.y)
	if _tick<g.cool: return
	_shoot(i,j,rank)

func _shoot(i:int,j:int,rank:int):
	var g:Dictionary=_guards[i]
	if (g.gear==1 and g.bolts==0) or (g.gear==0 and g.arrows==0): _supply(g)
	if g.gear==1:
		if g.bolts<=0: return
		g.bolts-=1
	else:
		if g.arrows<=0: return
		g.arrows-=1
	g.last_shot=_tick
	g.victim=j
	g.cool=_tick+int(_b.shot_delay)-(int(_b.delay_bonus) if rank>=3 else 0)
	_strike(j,i,int(_b.bolt_power) if g.gear==1 else 1)

func _defend():
	_towers()
	_ambush()

func _clear_shot(_from:Vector2i,_enemy:int,_high:bool)->bool: return true

func _towers():
	for j in _sites.size():
		var site:Dictionary=_sites[j]
		if site.kind!="tower" or not site.ready or site.stock<=0 or site.cool>_tick or _staff(j)==0: continue
		var enemy:=_nearest(site.pos*MM,int(_b.watch_range))
		if enemy>=0 and _clear_shot(site.pos*MM,enemy,true):
			site.stock-=1
			site.last_shot=_tick
			site.victim=enemy
			site.cool=_tick+int(_b.shot_delay)
			_tower_fire(j,enemy)

func _tower_fire(_site:int,enemy:int):
	_strike(enemy,-1,1)

func _ambush():
	for j in _foes.size():
		var foe:Dictionary=_foes[j]
		if foe.hp==0:
			if _tick>=foe.return_at: foe.hp=int(_b.enemy_hp)
			continue
		if foe.attack>_tick: continue
		var pos:=_enemy_pos(j)
		for i in _guards:
			var g:Dictionary=_guards[i]
			if g.hp<=0: continue
			var delta:=Vector2i(_x[i],_z[i])-pos
			var r:=int(_b.harm_range)*MM
			if delta.x*delta.x+delta.y*delta.y>r*r: continue
			g.hp=maxi(0,g.hp-int(_b.harm)+(int(_b.armor) if _rank(i)>=4 else 0))
			g.last_hurt=_tick
			foe.attack=_tick+int(_b.harm_period)
			if not g.hp:
				g.moving=false
				g.enemy=-1
				g.revive=_tick+int(_b.revive)
				_notice("%s muss sich erholen."%_cfg.people[i].name)
			break
