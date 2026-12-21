extends RefCounted
## Rules of the camp laboratory. The owner passes itself per call, never held.
## All timers are integral simulation ticks. The UI receives copies only.
const HZ:=20
const GROUPS:=["V","L","B","H","W","E","A"]
const METRICS:={"food":"Nahrung geerntet","fences":"Barrikadenfelder","kills":"Infizierte besiegt","caches":"Fundorte untersucht","repairs":"Reparaturen","capacity":"Lagerplätze","people":"Bewohner","machines":"Maschine in Betrieb"}
const SITES:=["mill","depot","garden","clinic","wind"]
const MACHINE_ORDERS:=["install","toggle","profile","priority","filter"]
const PROJECT_ORDERS:=["queue","first","remove","pause","barter","relieve","recall"]
var defs:Dictionary
var b:Dictionary
var branches:Dictionary
var cache_ids:={}
var _known:={}
var _progress:={}
var _queue:Array=[]
var _pause:=false
var _stats:={}
var _bought:={}
var _machines:={}
var _filters:={}
var _priority:=-1
var _cellar:=0
var _buffer:=0
var _emergency:=0
var _warm:=false
var _history:Array=[]
var _contact:=false
var _cached_nodes:={}
var _archive_mask:=-1
var _dirty:=true

func setup(c,data)->bool:
	if not data is Dictionary or not data.get("projects") is Dictionary or not data.get("branches") is Dictionary: return false
	if not c._numbers(data.get("balance"),["trade_wood","trade_scrap","laboratory_bonus","lab_limit","district_radius","district_rate","crew_rate","builder_rate","auto_pick_ticks","kitchen_ticks","soup","cellar","heal_ticks","heal_hp","pulse_ticks","clinic_rate","history","warning_hours","buffer","wind_length","emergency_ticks","machine_steel","machine_parts","auto_rate","sort_rate","saw_ticks","saw_wood","links","rest_saved_percent","meal_saved_percent","revive_gain","wind_rate","charge_cost","bonus_crop"]): return false
	b=data.balance
	if not b.get("profiles") is Array or b.profiles.is_empty(): return false
	for pair in b.profiles:
		if not c._valid_point(pair) or pair[0]<0 or pair[1]<=pair[0]: return false
	if not b.get("carrier") is Array or b.carrier.size()!=4 or not c._valid_point(b.get("wind_hours")): return false
	for n in b.carrier:
		if not c._integer(n) or n<=0: return false
	defs=data.projects
	branches=data.branches
	if defs.size()!=35 or branches.size()!=7: return false
	cache_ids.clear()
	for j in c.rules.caches.size():
		var artifact:String=c.rules.caches[j].get("artifact","")
		if not artifact.is_empty(): cache_ids[artifact]=j
	_known.clear()
	_progress.clear()
	_bought.clear()
	_machines.clear()
	_filters.clear()
	_history.clear()
	_stats.clear()
	_queue.clear()
	_pause=false
	_contact=false
	_priority=-1
	_buffer=0
	_cellar=0
	_emergency=0
	_warm=false
	_dirty=true
	for k in METRICS.keys()+SITES: _stats[k]=0
	for group in GROUPS:
		if not branches.get(group) is String: return false
		for n in range(1,6):
			var id:String=group+str(n)
			var row=defs.get(id)
			if not c._numbers(row,["seconds"],0) or row.seconds>3600 or not row.get("name") is String or not row.get("description") is String: return false
			if not row.get("prev") is Array or not row.get("all") is Array: return false
			for dep in row.prev:
				if not defs.has(dep): return false
			for group_cond in row.all:
				if not group_cond is Array or group_cond.is_empty(): return false
				for key in group_cond:
					if not key is String: return false
					if key in defs or key in cache_ids or key in SITES: continue
					var parts:PackedStringArray=key.split(":")
					if parts.size()!=2 or not METRICS.has(parts[0]) or not parts[1].is_valid_int() or int(parts[1])<=0: return false
			_progress[id]=0
	for id in defs:
		if not _acyclic(id,{}): return false
	_sync_facts(c)
	return true

func _acyclic(id:String,path:Dictionary)->bool:
	if path.has(id): return false
	path[id]=true
	var spec:Dictionary=defs[id]
	for group in [spec.prev]+spec.all:
		for key in group:
			if defs.has(key) and not _acyclic(key,path): return false
	path.erase(id)
	return true

func has(id:String)->bool:
	return _known.has(id)

func _peak(k:String,n:int):
	if _stats[k]<n:
		_stats[k]=n
		_dirty=true

func harvest(n:int):
	if n>0: _peak("food",_stats.food+n)

func repaired():
	_peak("repairs",_stats.repairs+1)

func _sync_facts(c):
	_peak("people",c._x.size())
	_peak("capacity",c._cap)
	_peak("kills",c.kills)
	_peak("fences",c.barriers.finished_count(c._tick))
	_peak("caches",c.searched.count(1))
	for site in c._sites:
		if site.ready and site.kind in SITES: _peak(site.kind,1)

func _met(c,key:String)->bool:
	if key in defs: return has(key)
	if key in cache_ids:
		if _bought.has(key): return true
		if c._cfg.get("generation",5)>=6 and c.has_method("artifact_delivered"):
			return c.artifact_delivered(cache_ids[key])
		return bool(c.searched[cache_ids[key]])
	if key in SITES: return bool(_stats[key])
	return _stats[key.get_slice(":",0)]>=int(key.get_slice(":",1))

func _satisfied(c,group:Array)->bool:
	for item in group:
		if _met(c,item): return true
	return group.is_empty()

func _available(c,id:String)->bool:
	var spec:Dictionary=defs[id]
	if not _satisfied(c,spec.prev): return false
	for group in spec.all:
		if not _satisfied(c,group): return false
	return true

func _artifact(id:String)->String:
	for group in defs[id].all:
		for item in group:
			if item in cache_ids: return item
	return ""

func _finish(c,id:String):
	_known[id]=true
	_queue.erase(id)
	_dirty=true
	c._notice("Erforscht · "+defs[id].name)
	c._event("research",Vector2i.ZERO)

func accepts(cmd:Dictionary)->bool:
	if cmd.size()!=3 or cmd.get("type")!="research" or not cmd.get("action") is String or not cmd.get("id") is String: return false
	if cmd.action in MACHINE_ORDERS:
		return cmd.id.length()<=6 and cmd.id.is_valid_int() and str(int(cmd.id))==cmd.id and int(cmd.id)>=0
	return cmd.action in PROJECT_ORDERS and defs.has(cmd.id)

func apply(c,cmd:Dictionary):
	if not accepts(cmd): return
	var id:String=cmd.id
	if cmd.action in MACHINE_ORDERS:
		_machine_order(c,int(id),cmd.action)
		return
	match cmd.action:
		"pause": _pause=not _pause
		"remove": _queue.erase(id)
		"first":
			if id in _queue:
				_queue.erase(id)
				_queue.push_front(id)
		"queue":
			if has(id) or id in _queue or defs[id].seconds<=0 or _queue.size()>=3: return
			if not _available(c,id):
				c._notice("Eine Voraussetzung fehlt noch.")
				return
			_queue.append(id)
			c._notice("Im Labor vorgemerkt · "+defs[id].name)
		"barter":
			var item:=_artifact(id)
			if item.is_empty() or _met(c,item): return
			if c._wood<int(b.trade_wood) or c.stores.scrap<int(b.trade_scrap):
				c._notice("Tausch benötigt %d Holz und %d Schrott."%[b.trade_wood,b.trade_scrap])
				return
			c._wood-=int(b.trade_wood)
			c.stores.scrap-=int(b.trade_scrap)
			_bought[item]=true
			_dirty=true
			c._notice("Im Archiv · "+item)
			c._event("loot",Vector2i.ZERO)
		"relieve","recall": _watch_order(c,cmd.action)

func _lab(c)->Vector3i:
	var result:=Vector3i.ZERO
	for j in c._sites.size():
		var site:Dictionary=c._sites[j]
		if site.kind=="lab" and site.ready:
			result.x+=1
			result.y+=c._staff(j)
			result.z+=c._station.count(j)
	return result

func step(c):
	if c.result!="playing": return
	_sync_facts(c)
	for id in ["V1","L1","B1","W1"]:
		if not has(id) and _available(c,id): _finish(c,id)
	if not _queue.is_empty() and not _pause:
		var staff:=_lab(c).y
		if staff>0:
			var id:String=_queue[0]
			var total:=int(defs[id].seconds)*HZ*100
			_progress[id]=mini(total,_progress[id]+100+(mini(int(b.lab_limit),staff)-1)*int(b.laboratory_bonus))
			if _progress[id]==total: _finish(c,id)
	if _known.is_empty(): return
	_community(c)
	_power(c)
	if not _machines.is_empty(): _run(c)
	if has("W1"): _watch(c)

func loaded_mm(base:int)->int:
	var percent:=100
	var logistics:=["L1","L2","L4","L5"]
	for n in logistics.size():
		if has(logistics[n]): percent+=int(b.carrier[n])
	return base*percent/100

## Filters affect new trips only. A worker already carrying a load keeps
## the reserved target and a tent can always accept either resource.
func dropoff(c,i:int):
	var best:=0
	var distance:=2147483647
	var task:int=c._task[i]
	for j in c._sites.size():
		var site:Dictionary=c._sites[j]
		if not site.ready: continue
		if site.kind=="depot":
			if _filters.get(j,0) not in [0,task]: continue
		elif site.kind!="tent" and not (site.kind=="lumber" and j==c._station[i] and task==c.WOOD): continue
		var cost:int=c._distance(i,c._entrance(site))
		if j==c._station[i]: cost=-1
		elif has("L3") and site.kind=="depot" and cost<=int(b.district_radius)*c.MM: cost/=2
		if cost<distance:
			best=j
			distance=cost
	c._go(i,c._entrance(c._sites[best]),c.CARRY,task,best)

func rate(c,i:int,base:int)->int:
	if _known.is_empty(): return base
	var bonus:=0
	if c._task[i]==c.WORK:
		if has("B3"): bonus+=int(b.crew_rate)
		if has("B4"): bonus+=int(b.builder_rate)
	if has("L3"):
		var point:Vector2i=Vector2i(c._x[i],c._z[i])/c.MM
		for site in c._sites:
			if site.ready and site.kind=="depot" and point.distance_squared_to(site.pos)<=int(b.district_radius)*int(b.district_radius):
				bonus+=int(b.district_rate)
				break
	return base*(100+bonus)/100

func _free_stock(c,source:int)->int:
	var free:int=c._source(source).stock
	for i in c._task.size():
		if c._target[i]==source and c._task[i] in [c.WOOD,c.FOOD] and c._mode[i]!=c.CARRY:
			free-=c._yield_for(i,c._task[i])
	return maxi(0,free)

func _community(c):
	var t:int=c._tick
	var meal:int=c._b.meal_ticks
	if has("V4"):
		if (t+1)%meal==0:
			var shortfall:int=c._meal_cost()-c._food-c.stores.fish-c.stores.stew
			var release:=clampi(shortfall,0,_cellar)
			c.stores.stew+=release
			_cellar-=release
		elif t%int(b.pulse_ticks)==0:
			var keep:=clampi(c.stores.stew-c._meal_cost(),0,int(b.cellar)-_cellar)
			c.stores.stew-=keep
			_cellar+=keep
	if has("V5") and (t+1)%meal==0: _warm=c.stores.stew>0
	if has("H1"):
		var saved:=int(b.rest_saved_percent)+(int(b.meal_saved_percent) if _warm else 0)
		for i in c._x.size():
			if c.resting[i]==int(c.rules.rest_ticks):
				c.resting[i]=maxi(1,c.resting[i]*(100-saved)/100)
	if has("H3") or has("H5"):
		for i in c._guards:
			var g:Dictionary=c._guards[i]
			if has("H3") and _stats.clinic and not g.hp and g.revive>t: g.revive=maxi(t,g.revive-int(b.revive_gain))
			if has("H5") and g.hp>0 and t-g.last_hurt>=c._b.safe_time and t%int(b.heal_ticks)==0:
				g.hp=mini(int(c._b.guard_health),g.hp+int(b.heal_hp))
	if not (has("V1") or has("H4") or has("H2")): return
	for j in c._sites.size():
		var site:Dictionary=c._sites[j]
		if not site.ready: continue
		match site.kind:
			"garden":
				if not has("V1"): continue
				if site.growth==0 and site.stock>0:
					site.stock=mini(c._limit(site),site.stock+int(b.bonus_crop))
				if has("V2") and t%int(b.auto_pick_ticks)==0 and c._available(c.FOOD)>0 and _free_stock(c,c._nodes.size()+j)>0:
					site.stock-=1
					c._food+=1
					harvest(1)
			"kitchen":
				if not has("V3") or c.paused_jobs[j] or t%int(b.kitchen_ticks)!=0: continue
				if c.stores.fish>0 and c._food>c.rules.food_reserve and c.stores.stew+int(b.soup)<=c._cap:
					c.stores.fish-=1
					c._food-=1
					c.stores.stew+=int(b.soup)
			"cabin":
				if has("H2") and t%(1440*int(c.rules.minute_ticks))==0 and c._food>c.rules.food_reserve and c.stores.meds<c._cap:
					c._food-=1
					c.stores.meds+=1
			"clinic":
				if has("H4") and not _machines.has(j) and not c._staff(j): c._produce(j,int(b.clinic_rate))

func _power(c):
	if has("E2"):
		if c.stores.charge>=c._cap and _buffer<b.buffer:
			var n:=mini(int(b.buffer)-_buffer,c.stores.charge/2)
			_buffer+=n
			c.stores.charge-=n
		elif c.stores.charge<c._cap/2 and _buffer>0:
			var n:=mini(_buffer,c._cap/2-c.stores.charge)
			_buffer-=n
			c.stores.charge+=n
	if has("E3"):
		var hour:int=(c._clock()/60)%24
		for start in b.wind_hours:
			if hour>=start and hour<start+b.wind_length:
				for j in c._sites.size():
					if c._sites[j].kind=="wind" and c._sites[j].ready: c._produce(j,int(b.wind_rate))
				break

func _eligible(c,j:int)->bool:
	if j<0 or j>=c._sites.size(): return false
	var site:Dictionary=c._sites[j]
	return site.ready and (site.kind=="lumber" or (site.kind!="wind" and c._types[site.kind].has("recipe")))

func _machine_order(c,j:int,action:String):
	if action=="filter":
		if not has("L1") or j<0 or j>=c._sites.size() or not c._sites[j].ready or c._sites[j].kind!="depot": return
		var mode:int=(_filters.get(j,0)+1)%3
		if not mode: _filters.erase(j)
		else: _filters[j]=mode
		return
	if not has("A1") or not _eligible(c,j): return
	if action=="install":
		if _machines.has(j) or (c._sites[j].kind=="lumber" and not has("A3")): return
		if c.stores.parts<b.machine_parts or c.stores.steel<b.machine_steel:
			c._notice("Umbau benötigt %d Bauteile und %d Stahl."%[b.machine_parts,b.machine_steel])
			return
		c.stores.parts-=int(b.machine_parts)
		c.stores.steel-=int(b.machine_steel)
		_machines[j]={"enabled":true,"running":false,"profile":mini(1,b.profiles.size()-1),"work":0}
		if c.deliveries:
			var pair:Array=b.profiles[_machines[j].profile]
			_machines[j].merge({"minimum":int(pair[0]),"target":int(pair[1]),"service":0})
		c._event("build",c._sites[j].pos*c.MM)
		c._notice("Antrieb eingebaut · Ohne Personal übernimmt die Maschine.")
	elif _machines.has(j):
		var machine:Dictionary=_machines[j]
		if action=="toggle": machine.enabled=not machine.enabled
		if action=="profile" and has("A4"):
			machine.profile=(machine.profile+1)%b.profiles.size()
			if c.deliveries:
				machine.minimum=int(b.profiles[machine.profile][0])
				machine.target=int(b.profiles[machine.profile][1])
		if action=="priority" and has("E4"): _priority=-1 if _priority==j else j

func _slots(c)->int:
	return maxi(1,_lab(c).y*int(b.links)) if has("A5") else 1

func _order()->Array:
	var ids:=_machines.keys()
	ids.sort()
	if _priority>=0:
		ids.erase(_priority)
		ids.push_front(_priority)
	return ids

func _product(c,j:int)->String:
	var k:String=c._sites[j].kind
	return "wood" if k=="lumber" else c._types[k].recipe.product

func _demand(c,j:int)->int:
	var kind:String=c._sites[j].kind
	if kind=="lumber": return int(b.charge_cost)
	return int(b.charge_cost)+int(c._types[kind].recipe.inputs.get("charge",0))

func _auto_cost(c,j:int)->int:
	if has("E5") and c._tick>=_emergency and c.stores.charge<_demand(c,j): return 0
	return int(b.charge_cost)

func _stock(c,j:int)->int:
	var product:=_product(c,j)
	if c.deliveries and c.deliveries.bins.has(j): return c.deliveries.total(c,product)
	return c._wood if product=="wood" else c.stores[product]

func _standby(c,j:int)->bool:
	if not has("A4"): return false
	var m:Dictionary=_machines[j]
	if c.deliveries: return _stock(c,j)>=int(m.target if m.running else m.minimum)
	var pair:Array=b.profiles[m.profile]
	return _stock(c,j)>=int(pair[1] if m.running else pair[0])

func _idle(c,j:int)->bool:
	return c.paused_jobs[j] or not _machines[j].enabled or c._staff(j)>0 or _standby(c,j)

func _reserves_slot(c,j:int)->bool:
	if _idle(c,j): return false
	if not c.deliveries: return true
	# Don't withhold the last technician or charge from the supplier
	# needed to restart a workshop waiting for material or service.
	if c.deliveries.due(c,j) and c.stores.scrap<c.deliveries.rules.service_scrap: return false
	return not c.deliveries.bins.has(j) or c.deliveries.status(c,j)==""

func _slot(c,j:int)->bool:
	var n:=_slots(c)
	for id in _order():
		if id==j: return n>0
		if _reserves_slot(c,id): n-=1
	return false

func automatic(c,j:int)->bool:
	if j<0 or j>=c._sites.size() or not c._sites[j].ready or c._staff(j)>0: return false
	return _machines.has(j) or (has("H4") and c._sites[j].kind=="clinic")

func _tree(c)->int:
	for n in c._nodes.size():
		if c._nodes[n].kind=="wood" and _free_stock(c,n)>0: return n
	return -1

func automatic_status(c,j:int)->String:
	if c._damaged(j): return "Beschädigt"
	var site:Dictionary=c._sites[j]
	if c.paused_jobs[j]: return "Pausiert"
	var charge:=0
	if _machines.has(j):
		if not _machines[j].enabled: return "Antrieb aus"
		if c.deliveries and c.deliveries.due(c,j) and c.stores.scrap<c.deliveries.rules.service_scrap: return "Wartung braucht Schrott"
		if _standby(c,j): return "Zielbestand"
		if not _slot(c,j): return "Wartet auf Techniker"
		charge=_auto_cost(c,j)
		if _priority>=0 and _priority!=j and _reserves_slot(c,_priority):
			charge+=_demand(c,_priority)
	if site.kind=="lumber":
		if c.stores.charge<charge: return "Strom fehlt"
		if c._available(c.WOOD)<=0: return "Lager voll"
		if _tree(c)<0: return "Wald erschöpft"
	else:
		var recipe:Dictionary=c._types[site.kind].recipe
		var local:bool=c.deliveries and c.deliveries.bins.has(j)
		if local:
			var why:String=c.deliveries.status(c,j)
			if not why.is_empty(): return why
		elif c.stores[recipe.product]+recipe.yield_by_level[site.level-1]>c._cap: return "Lager voll"
		charge+=int(recipe.inputs.get("charge",0))
		if c.stores.charge<charge: return "Strom fehlt"
		for k in recipe.inputs:
			if local and k==c.deliveries.rules.inputs.get(site.kind): continue
			var free:int=c._wood-c.rules.wood_reserve if k=="wood" else (c._food-c.rules.food_reserve if k=="food" else c.stores[k])
			if free<recipe.inputs[k]: return c.rules.names[k]+" fehlt"
	return "In Betrieb"

func _run(c):
	for j in _order():
		var machine:Dictionary=_machines[j]
		if _idle(c,j):
			if _standby(c,j): machine.running=false
			continue
		if automatic_status(c,j)!="In Betrieb": continue
		_peak("machines",1)
		var rate_now:=int(b.auto_rate)+(int(b.sort_rate) if has("A2") else 0)
		machine.running=true
		var cost:=_auto_cost(c,j)
		var site:Dictionary=c._sites[j]
		if site.kind=="lumber":
			machine.work+=rate_now
			if machine.work<int(b.saw_ticks)*100: continue
			machine.work=0
			var n:=_tree(c)
			var take:=mini(mini(c._available(c.WOOD),_free_stock(c,n)),int(b.saw_wood))
			c._nodes[n].stock-=take
			c._wood+=take
			c._event("axe",site.pos*c.MM)
		else:
			var before:=_stock(c,j)
			c._produce(j,rate_now)
			if _stock(c,j)==before: continue
		if c.deliveries: c.deliveries.service(c,j)
		if cost==0: _emergency=c._tick+int(b.emergency_ticks)
		else: c.stores.charge-=cost

func _watch_order(c,action:String):
	var recall:=action=="recall"
	if not has("W5" if recall else "W2"): return
	var best:=-1
	var tower:=-1
	var shortest:=2147483647
	for i in c._guards:
		var g:Dictionary=c._guards[i]
		if g.hp<=0 or g.tower>=0 or g.cache>=0 or g.enemy>=0 or g.moving: continue
		for j in c._sites.size():
			var site:Dictionary=c._sites[j]
			if recall:
				if j!=0: continue
			elif site.kind!="tower" or not site.ready or c._crew(j).size()>=site.level: continue
			var distance:int=c._distance(i,c._entrance(site))
			if distance<shortest:
				shortest=distance
				best=i
				tower=j
	if best<0:
		c._notice("Keine freie Wache oder kein freier Posten.")
	elif recall:
		c._order_guard({"type":"move","person":best,"point":c._entrance(c._sites[0])})
	else: c._post_guard(best,tower)

func _bearing(c)->String:
	var counts:={"Nord":0,"Ost":0,"Süd":0,"West":0}
	# A journal entry must never disclose an undetected group. Reuse the
	# same occupancy, lantern, line-of-sight and clock checks as the map.
	var night:bool=c._night()
	var lookouts:=[]
	var circles:Array[Vector3]=[]
	if night:
		circles=c._scout_sight()
		for i in c._sites.size():
			var site:Dictionary=c._sites[i]
			if site.kind!="tower" or not site.ready: continue
			var sight:int=c._sight({"workers":c._crew(i),"lantern":site.lantern})
			if sight>0: lookouts.append({"kind":"tower","pos":Vector2(site.pos),"sight":sight})
	for j in c.horde.living:
		if c.horde.next[j]<0: continue
		var p:Vector2i=c.horde.pos(j)
		if night and not c._detected(Vector2(p)/c.MM,lookouts,circles): continue
		var face:String=("Ost" if p.x>0 else "West") if absi(p.x)>absi(p.y) else ("Süd" if p.y>0 else "Nord")
		counts[face]+=1
	var groups:=PackedStringArray()
	for k in counts:
		if counts[k]: groups.append("%s %d"%[k,counts[k]])
	return "  ·  ".join(groups)

func _watch(c):
	if has("W4") and c.completed<c.horde.waves.size():
		var wave:Dictionary=c.horde.waves[c.completed]
		if c._tick==wave.at-int(c.rules.minute_ticks)*60*int(b.warning_hours):
			c._notice("Frühwarnung · In %d Stunden nähern sich %d Infizierte."%[b.warning_hours,wave.count])
			c._event("alarm",Vector2i.ZERO)
	if c._tick%int(b.pulse_ticks)!=0: return
	var bearing:=_bearing(c)
	if not bearing.is_empty() and not _contact:
		var minutes:int=c._clock()
		var sighting:="Tag %d   %02d.%02d Uhr    %s"%[c._day(),minutes/60%24,minutes%60,bearing]
		_history.push_front(sighting)
		if _history.size()>int(b.history): _history.pop_back()
		c._notice("Spurenkunde · "+bearing)
	_contact=not bearing.is_empty()

func _condition(c,key:String)->String:
	if key in defs: return key+"  "+defs[key].name
	if key in cache_ids: return key
	if key in SITES: return c._types[key].name+" fertig"
	var fact:=key.get_slice(":",0)
	var goal:=int(key.get_slice(":",1))
	var label:String=METRICS[fact]
	if fact=="caches": label="Fundorte"
	return "%d/%d %s"%[mini(goal,_stats[fact]),goal,label]

func _rows(c)->Dictionary:
	# In V6 a search and the return to camp can be many ticks apart.
	if c._cfg.get("generation",5)>=6 and c.has_method("artifact_delivered"):
		var mask:=0
		for key in cache_ids: mask=(mask<<1)|int(c.artifact_delivered(cache_ids[key]))
		if mask!=_archive_mask:
			_archive_mask=mask
			_dirty=true
	if _dirty:
		_cached_nodes={}
		for id in defs:
			var spec:Dictionary=defs[id]
			var needs:=[]
			var deps:=[]
			var item:=_artifact(id)
			var cache:int=cache_ids.get(item,-1)
			for group in [spec.prev]+spec.all:
				if group.is_empty(): continue
				var labels:=PackedStringArray()
				var met:=_satisfied(c,group)
				for req in group:
					labels.append(_condition(c,req))
					if not met and req in defs: deps.append(req)
				needs.append({"met":met,"text":"  oder  ".join(labels)})
			_cached_nodes[id]={"name":spec.name,"text":spec.description,"seconds":int(spec.seconds),"needs":needs,"ready":_available(c,id),
				"deps":deps,"done":has(id),"artifact":item,"found":cache>=0 and _met(c,item),"cache":cache,
				"location":c.rules.caches[cache].name if cache>=0 else ""}
		_dirty=false
	return _cached_nodes.duplicate(true)

func snapshot(c)->Dictionary:
	var lab:=_lab(c)
	var current:String=_queue[0] if not _queue.is_empty() else ""
	var sites:=[]
	var depots:=[]
	for j in c._sites.size():
		if c._sites[j].ready and c._sites[j].kind=="depot":
			var source:Dictionary=c._sites[j]
			depots.append({"id":j,"pos":source.pos,"level":source.level,"filter":_filters.get(j,0),"capacity":int(c._b.depot_capacity)*source.level})
		if not _eligible(c,j): continue
		var site:Dictionary=c._sites[j]
		var product:=_product(c,j)
		var installed:=_machines.has(j)
		var machine:Dictionary=_machines.get(j,{})
		var state:="Handbetrieb"
		if installed: state="Personal vor Ort" if c._staff(j)>0 else automatic_status(c,j)
		elif automatic(c,j): state="Pflegeschicht"
		sites.append({"id":j,"label":c._types[site.kind].name,"kind":site.kind,"installed":installed,"enabled":machine.get("enabled",false),"priority":j==_priority,
			"profile":b.profiles[machine.profile].duplicate() if installed else [],"status":state,"cost":_demand(c,j),"stock":_stock(c,j),"product":c.rules.names[product]})
		if c.deliveries and installed:
			sites.back().profile=[machine.minimum,machine.target]
			sites.back().service=machine.service
			sites.back().assisted=c.deliveries.assist(c,j)
	return {"current":defs[current].name if current!="" else "","progress":float(_progress[current])/(HZ*100*defs[current].seconds) if current!="" else 0.0,
		"finished":_known.size(),"labs":lab.x,"staff":lab.y,"assigned":lab.z,"paused":_pause or lab.y==0,"hold":_pause,"machines":_machines.size(),
		"palisade":has("B1"),"auto_gate":has("B2"),"repairs":has("B5"),"tasks":_queue.duplicate(),"work":_progress.duplicate(),"rows":_rows(c),
		"branches":branches.duplicate(),"trade_wood":int(b.trade_wood),"trade_scrap":int(b.trade_scrap),"sites":sites,"slots":_slots(c),
		"steel":int(b.machine_steel),"parts":int(b.machine_parts),"cellar":_cellar,"buffer":_buffer,"energy":c.stores.charge,
		"depots":depots,"bearing":_bearing(c) if has("W1") else "","history":_history.duplicate() if has("W3") else []}

func save()->Dictionary:
	return {"known":_known.duplicate(),"progress":_progress.duplicate(),"queue":_queue.duplicate(),"pause":_pause,"stats":_stats.duplicate(),"filters":_filters.duplicate(),
		"trades":_bought.duplicate(),"machines":_machines.duplicate(true),"priority":_priority,"cellar":_cellar,"buffer":_buffer,"emergency":_emergency,
		"warm":_warm,"history":_history.duplicate(),"contact":_contact}

func restore(c,state)->bool:
	if not state is Dictionary or state.size()!=save().size(): return false
	for key in ["known","progress","stats","trades","machines","filters"]:
		if not state.get(key) is Dictionary: return false
	for key in ["pause","warm","contact"]:
		if not state.get(key) is bool: return false
	for key in ["cellar","buffer","emergency"]:
		if not state.get(key) is int or state[key]<0: return false
	if not state.get("priority") is int or state.priority< -1: return false
	if not state.get("history") is Array or state.history.size()>int(b.history): return false
	for record in state.history:
		if not record is String or record.length()>160: return false
	if not state.get("queue") is Array or state.queue.size()>3: return false
	if state.cellar>int(b.cellar) or state.buffer>int(b.buffer) or state.emergency>c._tick+int(b.emergency_ticks): return false
	if state.progress.size()!=defs.size() or state.stats.size()!=_stats.size(): return false
	for key in _stats:
		if not state.stats.get(key) is int or state.stats[key]<0 or state.stats[key]>2147483647: return false
		if key in SITES and state.stats[key]>1: return false
	if state.stats.caches>c.searched.size() or state.stats.people>c._cfg.people.size(): return false
	for item in state.trades:
		if not cache_ids.has(item) or not state.trades[item] is bool or not state.trades[item]: return false
	for id in state.known:
		if not defs.has(id) or not state.known[id] is bool or not state.known[id]: return false
	_known=state.known.duplicate()
	_bought=state.trades.duplicate()
	_stats=state.stats.duplicate()
	for id in defs:
		var total:=int(defs[id].seconds)*HZ*100
		if not state.progress.get(id) is int or state.progress[id]<0 or state.progress[id]>total: return false
		if (has(id) or state.progress[id]>0) and not _available(c,id): return false
		if total>0 and has(id)!=(state.progress[id]==total): return false
	for id in state.queue:
		if not defs.has(id) or has(id) or state.queue.count(id)!=1 or not _available(c,id) or defs[id].seconds<=0: return false
	for j in state.machines:
		if not has("A1") or not j is int or not _eligible(c,j): return false
		if c._sites[j].kind=="lumber" and not has("A3"): return false
		var m=state.machines[j]
		if not m is Dictionary or m.size()!=(7 if c.deliveries else 4) or not m.get("enabled") is bool or not m.get("running") is bool: return false
		if c.deliveries:
			if not m.get("service") is int or m.service<0 or m.service>=c.deliveries.rules.service_batches: return false
			if not m.get("minimum") is int or not m.get("target") is int or m.minimum<0 or m.target<=m.minimum or m.target>maxi(c._cap,int(b.profiles.back()[1])): return false
		if not m.get("profile") is int or m.profile<0 or m.profile>=b.profiles.size(): return false
		if not m.get("work") is int or m.work<0 or m.work>=int(b.saw_ticks)*100: return false
	for j in state.filters:
		if not has("L1") or not j is int or j<0 or j>=c._sites.size(): return false
		if c._sites[j].kind!="depot" or not c._sites[j].ready or state.filters[j] not in [c.WOOD,c.FOOD]: return false
	if state.priority>=0 and (not state.machines.has(state.priority) or not has("E4")): return false
	if (state.cellar and not has("V4")) or (state.buffer and not has("E2")) or (state.emergency and not has("E5")): return false
	_progress=state.progress.duplicate()
	_queue=state.queue.duplicate()
	_pause=state.pause
	_machines=state.machines.duplicate(true)
	_filters=state.filters.duplicate()
	_priority=state.priority
	_cellar=state.cellar
	_buffer=state.buffer
	_emergency=state.emergency
	_warm=state.warm
	_history=state.history.duplicate()
	_contact=state.contact
	_dirty=true
	return true
