extends RefCounted
## Stable IDs, even when a corpse disappears. Packed columns are authoritative.
## Fields and the list of living actors are derived and never saved.
const COLS:=["x","z","next","goal","dx","dz","wound","death","swing","victim","speed"]
const PURSUIT_COLS:=["phase","remaining","focus","trace","memory"]
enum { READY, WARN, SPRINT, RECOVER }
const STAGES:=["","warn","sprint","recover"]
const MM:=1000
var x:=PackedInt32Array()
var z:=PackedInt32Array()
var next:=PackedInt32Array()
var goal:=PackedInt32Array()
var dx:=PackedInt32Array()
var dz:=PackedInt32Array()
var wound:=PackedInt32Array()
var death:=PackedInt32Array()
var swing:=PackedInt32Array()
var victim:=PackedInt32Array()
var speed:=PackedInt32Array()
var pursuit:Dictionary={}
var phase:=PackedInt32Array()
var remaining:=PackedInt32Array()
var focus:=PackedInt32Array()
var trace:=PackedInt32Array()
var memory:=PackedInt32Array()
var _columns:=COLS.duplicate()
var _reserved:={}
var _tails:={}
var living:Array[int]=[]
var plan:Array=[]
var waves:Array=[]
var rules:Dictionary
var types:Dictionary
const Incursions=preload("res://colony/incursions.gd")
var incursions:Incursions

func setup(cfg:Dictionary):
	rules=cfg.campaign
	types=rules.types
	pursuit=cfg.get("pursuit",{})
	if cfg.has("incursions"): incursions=Incursions.new(cfg)
	if pursuit: _columns.append_array(PURSUIT_COLS)
	for path in cfg.forest_paths:
		plan.append({"kind":"walker","at":-1,"wave":-1})
		_add(Vector2i.ZERO,-1,-1)
	for index in rules.waves.size():
		var wave:Dictionary=rules.waves[index]
		var at:=((int(wave.day)-1)*1440+int(wave.minute)-int(rules.opening_minute))*int(rules.minute_ticks)
		var queue:Array=[]
		for k in 3:
			for n in int(wave.counts[k]):
				queue.append(["walker","runner","brute"][k])
		# A fixed shuffle keeps brutes and runners mixed into the column.
		for k in range(queue.size()-1,0,-1):
			var pick:=posmod(k*733+index*1879,k+1)
			var temp=queue[pick]
			queue[pick]=queue[k]
			queue[k]=temp
		waves.append({"day":int(wave.day),"at":at,"count":queue.size(),"first":plan.size()})
		for k in queue.size():
			plan.append({"kind":queue[k],"at":at+k*int(wave.interval),"wave":index})

func _add(p:Vector2i,waypoint:int,endpoint:int):
	living.append(x.size())
	x.append(p.x)
	z.append(p.y)
	next.append(waypoint)
	goal.append(endpoint)
	dx.append(0)
	dz.append(-1)
	wound.append(-1)
	death.append(-1)
	swing.append(-1)
	victim.append(-1)
	speed.append(0)
	if pursuit:
		phase.append(READY)
		remaining.append(0)
		focus.append(-1)
		trace.append(-1)
		memory.append(0)

func pos(j:int)->Vector2i:
	return Vector2i(x[j],z[j])

func spec(j:int)->Dictionary:
	return types[plan[j].kind]

func _ability(j:int)->Dictionary:
	return pursuit.types[plan[j].kind]

func _duration(j:int)->int:
	match phase[j]:
		WARN: return int(_ability(j).warn_ticks)
		SPRINT: return int(_ability(j).sprint_ticks)
		RECOVER: return int(_ability(j).recover_ticks)
	return 0

func _stride(j:int)->int:
	if pursuit:
		match phase[j]:
			WARN: return 0
			SPRINT: return int(_ability(j).sprint_mm)
			RECOVER: return int(_ability(j).recover_mm)
	if incursions and incursions.is_marching(j) and not memory[j]: return int(incursions.rules.approach_mm)
	return int(spec(j).speed)

func describe(row:Dictionary,j:int,_tick:int):
	var searching:=phase[j]==READY and memory[j]>0 and focus[j]<0
	row.ability="search" if searching else STAGES[phase[j]]
	row.ability_ticks=memory[j] if searching else remaining[j]
	row.ability_duration=int(pursuit.search_ticks) if searching else _duration(j)
	row.stride_mm=speed[j]

func save()->Dictionary:
	var state:={}
	for key in _columns: state[key]=get(key).duplicate()
	return state

func _valid_pursuit(c,j:int)->bool:
	if phase[j]<READY or phase[j]>RECOVER: return false
	if remaining[j]<0 or remaining[j]>_duration(j) or (phase[j]==READY)!=(remaining[j]==0): return false
	if memory[j]<0 or memory[j]>pursuit.search_ticks or (memory[j]==0)!=(trace[j]==-1): return false
	if trace[j]!=-1 and not c._inside(c._grid.point(trace[j])): return false
	if focus[j]!=-1 and (not _person_id(c,focus[j]) or memory[j]!=pursuit.search_ticks): return false
	if phase[j] in [WARN,SPRINT] and (focus[j]<0 or swing[j]>=0): return false
	if next[j]<0 or death[j]>=0:
		if memory[j] or phase[j]!=READY or speed[j]: return false
	return true

func _person_id(c,i:int)->bool:
	return (i>=0 and i<c._x.size()) if incursions else c._guards.has(i)

func restore(c,state,foes:Array)->bool:
	if not state is Dictionary or state.size()!=_columns.size(): return false
	var count:=0
	while count<plan.size() and plan[count].at<c._tick: count+=1
	if foes.size()!=count: return false
	for key in _columns:
		if not state.get(key) is PackedInt32Array or state[key].size()!=count: return false
		set(key,state[key].duplicate())
	living.clear()
	for j in count:
		if (death[j]<0)!=(foes[j].hp>0): return false
		if wound[j]>=c._tick or death[j]>=c._tick or mini(wound[j],death[j])< -1: return false
		if swing[j]< -1 or swing[j]>=c._tick: return false
		if victim[j]>=0 and not _person_id(c,victim[j]): return false
		if victim[j]< -1 and (not incursions or -1-victim[j]>=c._sites.size()): return false
		if pursuit and not _valid_pursuit(c,j): return false
		if speed[j]<0 or speed[j]>_stride(j) or absi(dx[j])>MM or absi(dz[j])>MM: return false
		if next[j]<0:
			if j>=c._cfg.forest_paths.size() or next[j]!=-1 or goal[j]!=-1: return false
		else:
			if foes[j].hp>0 and not c._grid.open(c._grid.point(next[j])) or not c._grid.open(c._grid.point(goal[j])): return false
			var offset:Vector2i=pos(j)-c._grid.point(next[j])*MM
			if maxi(absi(offset.x),absi(offset.y))>MM: return false
		if foes[j].hp>0: living.append(j)
	return true

func _gate(c,p:Vector2i)->Vector2i:
	p.x=clampi(p.x,c._map.min_x,c._map.max_x)
	p.y=clampi(p.y,c._map.min_z,c._map.max_z)
	return p

func _target(c,p:Vector2i,j:int)->int:
	if c.has_method("_hq_target"): return c._hq_target(p,j)
	# Several perimeter cells share the load. A tent always has a clear apron.
	var r:=int(c._types.tent.w)/2+1
	var offset:=posmod(j*3,2*r-1)-r+1
	var side:=Vector2i(signi(p.x)*r,offset) if absi(p.x)>absi(p.y) else Vector2i(offset,signi(p.y)*r)
	return c._grid.index(side)

func _spawn(c):
	var j:=x.size()
	if j>=plan.size() or c._tick<plan[j].at: return
	var gate:Array=rules.gates[posmod(j+c._seed+int(plan[j].wave),rules.gates.size())]
	var p:=Vector2i(int(gate[0]),int(gate[1]))
	if pursuit: p=_arrival(c,p)
	_add(p*MM,c._grid.index(p),_target(c,p,j))
	if pursuit: _reserved[next[j]]=j
	c._foes.append({"hp":int(spec(j).hp),"return_at":0,"attack":0})
	if plan[j].wave<0:
		if plan[j].get("lead",false):
			c._event("alarm",p*MM)
			c._notice("Die Horde hat den Talrand erreicht!")
	elif j==waves[plan[j].wave].first:
		c._notice("Alarm am Waldrand!  %d Infizierte im Anmarsch."%waves[plan[j].wave].count)
		c._event("alarm",Vector2i.ZERO)

func hit(c,j:int):
	wound[j]=c._tick
	if not c._foes[j].hp:
		if incursions and incursions.is_marching(j): incursions.marching[j]=0
		death[j]=c._tick
		swing[j]=-1
		if pursuit:
			_stage(j,READY)
			focus[j]=-1
			trace[j]=-1
			memory[j]=0
			speed[j]=0
		living.erase(j)

func _guard(c,p:Vector2i)->int:
	var closest:=-1
	var limit:=int(rules.alert_mm)
	var nearest:=limit*limit
	for i in c._guards:
		if not c._guards[i].hp or c._guards[i].climb>0: continue
		var delta:=Vector2i(c._x[i],c._z[i])-p
		var d:=delta.length_squared()
		if d<=nearest:
			closest=i
			nearest=d
	return closest

# Integer cell traversal in world millimetres. At a corner both flanking
# cells must be clear, matching the diagonal rule of the shared route field.
func _cell(c,p:Vector2i)->Vector2i:
	var origin:Vector2i=c._grid._corner
	return origin+(p-origin*MM+Vector2i.ONE*(MM/2))/MM

func _clear(c,cell:Vector2i)->bool:
	if not c._grid.open(cell): return false
	if not c.barriers._gates.has(cell): return true
	return c.barriers._passable(c.barriers._tiles[cell],c._tick)

func _visible(c,a:Vector2i,b:Vector2i)->bool:
	var cell:=_cell(c,a)
	var end:=_cell(c,b)
	if not _clear(c,cell): return false
	var diff:=b-a
	var sx:=signi(diff.x)
	var sz:=signi(diff.y)
	var tx:=(MM/2+(cell.x*MM-a.x)*sx)*absi(diff.y)
	var tz:=(MM/2+(cell.y*MM-a.y)*sz)*absi(diff.x)
	while cell!=end:
		if cell.x==end.x or (cell.y!=end.y and tz<tx):
			cell.y+=sz
			tz+=MM*absi(diff.x)
		elif cell.y==end.y or tx<tz:
			cell.x+=sx
			tx+=MM*absi(diff.y)
		else:
			if not _clear(c,cell+Vector2i(sx,0)) or not _clear(c,cell+Vector2i(0,sz)): return false
			cell+=Vector2i(sx,sz)
			tx+=MM*absi(diff.y)
			tz+=MM*absi(diff.x)
		if not _clear(c,cell): return false
	return true

func _spot(c,j:int,p:Vector2i,observers:Array[Vector3i])->int:
	var reach:=int(_ability(j).sight_mm)
	var nearest:=reach*reach
	var closest:=-1
	for observation in observers:
		var target:=Vector2i(observation.x,observation.y)
		var d:=(target-p).length_squared()
		# A preceding actor can change HP during this very loop.
		if d>nearest: continue
		if incursions:
			if (d==nearest and closest>=0) or not incursions.exposed(c,observation.z): continue
		elif not c._guards[observation.z].hp: continue
		if not _visible(c,p,target): continue
		closest=observation.z
		nearest=d
	return closest

# These are events from this simulation tick only. Indoor work gives away
# the workshop door, never the position of a person inside the building.
func _sounds(c)->Array[Vector3i]:
	var sounds:Array[Vector3i]=[]
	for i in c._guards:
		var g:Dictionary=c._guards[i]
		if g.hp and g.search==1:
			sounds.append(Vector3i(c._x[i],c._z[i],int(pursuit.rummage_mm)))
	for event in c.events:
		if event.type!="craft": continue
		for site in c._sites:
			if site.pos!=Vector2i(event.pos): continue
			var door:Vector2i=c._entrance(site)*MM
			sounds.append(Vector3i(door.x,door.y,int(pursuit.workshop_mm)))
			break
	return sounds

func _stage(j:int,value:int):
	phase[j]=value
	remaining[j]=_duration(j)

func _remember(c,j:int,p:Vector2i,i:int,sounds:Array[Vector3i]):
	focus[j]=i
	if i>=0:
		trace[j]=c._next[i]
		memory[j]=int(pursuit.search_ticks)
		return
	if memory[j]>0:
		memory[j]-=1
		if not memory[j]: trace[j]=-1
	if plan[j].wave!=-1: return
	for source in sounds:
		var offset:=Vector2i(source.x,source.y)-p
		if offset.length_squared()>source.z*source.z: continue
		trace[j]=c._grid.index(_cell(c,p+offset))
		memory[j]=int(pursuit.search_ticks)
		break

func activate(c,j:int,p:Vector2i,cell:Vector2i):
	next[j]=c._grid.index(cell)
	_reserved[next[j]]=j
	goal[j]=next[j]
	x[j]=p.x
	z[j]=p.y

func _pursue(c,j:int,p:Vector2i,sounds:Array[Vector3i],observers:Array[Vector3i]):
	var previous:=focus[j]
	var i:=_spot(c,j,p,observers)
	var advancing:bool=plan[j].wave!=-1 or (incursions and incursions.is_marching(j))
	var site:=-1
	if incursions:
		site=incursions.closest_site(c,p,i)
		# A patrol can spot a new outlying house without a risk roll. Only
		# waves and patrollers already on the march seek distant buildings.
		if not advancing and site>=0:
			var sight:=int(_ability(j).sight_mm)
			if (incursions.wall(p,site)-p).length_squared()<=sight*sight:
				var edge:Vector2i=c._grid.point(incursions.approach(c,p,site))*MM
				advancing=_visible(c,p,edge)
			if not advancing: site=-1
		if site>=0: i=-1
		# A person who went down has not escaped into the fog. Do not
		# search their last cell until they recover and get hit again.
		if previous>=0 and not incursions.exposed(c,previous):
			memory[j]=0
			trace[j]=-1
	_remember(c,j,p,i,sounds)
	if next[j]<0:
		if not memory[j] and not advancing: return
		var cell:=_gate(c,_cell(c,p))
		if _occupied(c._grid.index(cell)):
			focus[j]=-1
			trace[j]=-1
			memory[j]=0
			return
		activate(c,j,p,cell)

	# Stage durations include their first visible tick. Losing sight, being
	# hit or changing target always ends the burst before this tick's stride.
	var stunned:bool=wound[j]>=0 and c._tick-wound[j]<rules.stagger_ticks
	if phase[j] in [WARN,SPRINT] and (i!=previous or stunned):
		_stage(j,RECOVER)
	elif remaining[j]>0:
		remaining[j]-=1
		if not remaining[j]: _stage(j,READY if phase[j]==RECOVER else phase[j]+1)
	if stunned: return
	# Nonnegative victim IDs are people. -1 remains the HQ in old saves,
	# with the other structures encoded as -1 minus their stable site ID.
	if _fight(c,j,p,-1-site if site>=0 else i):
		if phase[j] in [WARN,SPRINT]: _stage(j,RECOVER)
		return
	if i>=0 and previous<0 and phase[j]==READY:
		_stage(j,WARN)
		if plan[j].kind=="brute": c._event("growl",p)
	if phase[j]==WARN:
		dx[j]=clampi(c._x[i]-p.x,-MM,MM)
		dz[j]=clampi(c._z[i]-p.y,-MM,MM)
		return

	# Follow the last observed cell, never the unseen guard's live position.
	# Waves then continue to the camp. A patrol rejoins its moving route.
	var dest:=trace[j] if memory[j] else goal[j]
	if advancing and site>=0 and (not memory[j] or (incursions.wall(p,site)-p).length_squared()<=(c._grid.point(dest)*MM-p).length_squared()):
		dest=incursions.approach(c,p,site)
	elif not advancing and not memory[j]:
		var home:Vector2i=c._patrol_pos(j)
		if phase[j]==READY and (home-p).length_squared()<=_stride(j)*_stride(j):
			next[j]=-1
			goal[j]=-1
			wound[j]=-1
			return
		dest=c._grid.index(_cell(c,home))
		if next[j]==dest and (p.x==home.x or p.y==home.y):
			_move_towards(j,p,home)
			return
	_walk(c,j,p,dest)

# Reserve the swept cells of each committed step until the next centre.
# The two flanks of a diagonal must stay free: otherwise a large actor can
# end up waiting forever on someone who in turn needs its reserved cell.
# This table is rebuilt each tick from the saved coordinates and waypoints.
func _reserve(c,j:int):
	var cell:=next[j]
	var b:Vector2i=c._grid.point(cell)
	var offset:=(pos(j)-b*MM).sign()
	_reserved[cell]=j
	if offset==Vector2i.ZERO: return
	var row:int=offset.y*c._grid._width
	_tails[cell+offset.x+row]=j
	if offset.x and offset.y:
		_reserved[cell+offset.x]=j
		_reserved[cell+row]=j

func _occupied(cell:int)->bool:
	return _reserved.has(cell) or _tails.has(cell)

func _arrival(c,p:Vector2i)->Vector2i:
	if not _occupied(c._grid.index(p)): return p
	# Keep the arrival tick and permanent ID even if the gate is congested.
	for radius in range(1,maxi(c._grid._width,c._grid._solid.size()/c._grid._width)):
		for offset in range(-radius,radius+1):
			for edge in [Vector2i(radius,offset),Vector2i(offset,radius),Vector2i(-radius,offset),Vector2i(offset,-radius)]:
				var cell:Vector2i=p+edge
				if not _occupied(c._grid.index(cell)) and _clear(c,cell) and c._grid.reachable(cell,p): return cell
	return p

func _free_step(c,j:int,cell:int,dest:int)->int:
	if cell==next[j]: return -1
	# A following actor can share the trailing cell only on the exact same
	# heading. Its stride is then limited by the physical clearance below.
	var free:=not _reserved.has(cell)
	if free and _tails.has(cell): free=next[_tails[cell]]-cell==cell-next[j]
	# next_cell always returns a neighbour on the same sentinel-bordered
	# grid. In a diagonal the vertical component is one signed row.
	var delta:=cell-next[j]
	var width:int=c._grid._width
	if absi(delta)==1 or absi(delta)==width: return cell if free else -1
	var row:=signi(delta)*width
	var x_cell:=cell-row
	var z_cell:=next[j]+row
	if free and not _occupied(x_cell) and not _occupied(z_cell): return cell
	# Take a free side lane only if the existing shared field leads on.
	for flank in [x_cell,z_cell]:
		if _occupied(flank): continue
		var onward:int=c._grid.next_cell(flank,dest)
		if onward>=0 and (onward==cell or onward==c._grid.next_cell(cell,dest)): return flank
		# Two queues can cross diagonally at the end of a ridge. When the
		# destination tile is free but a neighbour blocks the swept corner,
		# let one queue continue straight, even if its route rejoins later.
		# Only take a walkable side cell whose next step does not turn back.
		if free and onward>=0 and onward!=next[j] and c._cfg.get("generation",5)>=7:
			return flank
	return -1

func _contact(c,p:Vector2i,i:int)->bool:
	if incursions:
		var reach:=int(rules.melee_mm)
		if i<0:
			var k:=-1-i
			return not incursions.closed(c,k) and (incursions.wall(p,k)-p).length_squared()<=reach*reach
		if not incursions.exposed(c,i): return false
		var target:=Vector2i(c._x[i],c._z[i])
		return (target-p).length_squared()<=reach*reach and _visible(c,p,target)
	if i<0:
		return maxi(absi(p.x),absi(p.y))<=int(c._types.tent.w)*MM/2+int(rules.melee_mm)
	var delta:=Vector2i(c._x[i],c._z[i])-p
	return c._guards[i].hp>0 and not c._guards[i].climb and delta.length_squared()<=int(rules.melee_mm)*int(rules.melee_mm) and (not pursuit or _visible(c,p,p+delta))

func _fight(c,j:int,p:Vector2i,i:int)->bool:
	if swing[j]>=0:
		if c._tick-swing[j]<rules.windup_ticks: return true
		var foe:Dictionary=c._foes[j]
		var stats:=spec(j)
		i=victim[j]
		swing[j]=-1
		foe.attack=c._tick+int(stats.delay)
		# Recheck at impact. A moving guard can evade the lunge.
		if not _contact(c,p,i): return true
		if i<0:
			if incursions:
				incursions.hit_site(c,-1-i,int(stats.damage))
				c._event("breach",incursions.wall(p,-1-i))
			else:
				c.integrity=maxi(0,c.integrity-int(stats.damage))
				c._event("breach",p)
		elif not c._guards.has(i):
			incursions.hit_worker(c,i,int(stats.damage))
			c._event("hurt",Vector2i(c._x[i],c._z[i]))
		else:
			var g:Dictionary=c._guards[i]
			g.hp=maxi(0,g.hp-int(stats.damage)+(int(c._b.armor) if c._rank(i)>=4 else 0))
			g.last_hurt=c._tick
			c._event("hurt",p)
			if not g.hp:
				g.moving=false
				g.enemy=-1
				g.revive=c._tick+int(c._b.revive)
				c._notice("%s muss sich erholen."%c._cfg.people[i].name)
		return true
	if not incursions and i>=0 and not _contact(c,p,i): i=-1
	if not _contact(c,p,i): return false
	var diff:Vector2i=Vector2i(c._x[i],c._z[i])-p if i>=0 else -p
	if i<0 and incursions: diff=incursions.wall(p,-1-i)-p
	dx[j]=clampi(diff.x,-MM,MM)
	dz[j]=clampi(diff.y,-MM,MM)
	if c._tick>=c._foes[j].attack:
		swing[j]=c._tick
		victim[j]=i
		c._event("growl",p)
	return true

func _walk(c,j:int,p:Vector2i,dest:int):
	var waypoint:Vector2i=c._grid.point(next[j])*MM
	if waypoint==p:
		var cell:int=c.barriers.enemy_step(c,j,next[j],dest) if c.has_method("_fortified") else c._grid.next_cell(next[j],dest)
		if cell<0: return
		if pursuit:
			cell=_free_step(c,j,cell,dest)
			if cell<0: return
		next[j]=cell
		if pursuit: _reserve(c,j)
		waypoint=c._grid.point(cell)*MM
	_move_towards(j,p,waypoint)

func _move_towards(j:int,p:Vector2i,waypoint:Vector2i):
	var diff:=waypoint-p
	if diff==Vector2i.ZERO: return
	var stride:=_stride(j)
	if diff.x and diff.y: stride=stride*707/1000
	if pursuit and _tails.has(next[j]):
		var leader:int=_tails[next[j]]
		var r:=int(spec(j).radius)+int(spec(leader).radius)
		if diff.x and diff.y: r=(r*708+999)/1000
		var gap:=(pos(leader)-p).abs()
		stride=mini(stride,maxi(gap.x,gap.y)-r)
		if stride<=0: return
	var motion:=Vector2i(clampi(diff.x,-stride,stride),clampi(diff.y,-stride,stride))
	# Historical campaigns keep their original, ID-ordered separation rule.
	if not pursuit:
		for other in living:
			if other==j or next[other]<0: continue
			var gap:=p-pos(other)
			if absi(gap.x)>2*MM or absi(gap.y)>2*MM: continue
			var r:=int(spec(j).radius)+int(spec(other).radius)
			if (gap+motion).length_squared()>=r*r: continue
			if gap.x*motion.x+gap.y*motion.y>=0: continue
			if j>other or speed[other]>0 or swing[other]>=0: return
	x[j]+=motion.x
	z[j]+=motion.y
	dx[j]=motion.x
	dz[j]=motion.y
	speed[j]=stride

func step(c):
	if pursuit:
		_reserved.clear()
		_tails.clear()
		for j in living:
			if next[j]>=0: _reserve(c,j)
	_spawn(c)
	for j in c._cfg.forest_paths.size():
		var foe:Dictionary=c._foes[j]
		if not foe.hp and c._tick>=foe.return_at:
			foe.hp=int(spec(j).hp)
			next[j]=-1
			goal[j]=-1
			wound[j]=-1
			death[j]=-1
			living.append(j)
			living.sort()
	if pursuit:
		var sounds:=_sounds(c)
		# Coordinates and climbing states are stable during this step. Gather
		# them once, preserving insertion order for equal distances.
		var observers:Array[Vector3i]=[]
		if incursions:
			incursions.step(c)
			for i in c._x.size():
				if incursions.exposed(c,i): observers.append(Vector3i(c._x[i],c._z[i],i))
		else:
			for i in c._guards:
				if c._guards[i].hp and c._guards[i].climb<=0:
					observers.append(Vector3i(c._x[i],c._z[i],i))
		for j in living:
			speed[j]=0
			_pursue(c,j,pos(j) if next[j]>=0 else c._enemy_pos(j),sounds,observers)
		return
	for j in living:
		speed[j]=0
		var p:Vector2i=c._enemy_pos(j)
		var i:=_guard(c,p)
		if next[j]<0:
			if i<0 and wound[j]<0: continue
			# Crossing the forest boundary starts on the nearest free rim cell.
			var gate:=_gate(c,p/MM)
			next[j]=c._grid.index(gate)
			goal[j]=_target(c,gate,j)
			x[j]=gate.x*MM
			z[j]=gate.y*MM
			p=pos(j)
		if wound[j]>=0 and c._tick-wound[j]<rules.stagger_ticks: continue
		if not _fight(c,j,p,i): _walk(c,j,p,c._next[i] if i>=0 else goal[j])
