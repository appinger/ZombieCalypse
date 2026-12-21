extends "res://colony/battle.gd"
## V3 uses a separate envelope. No V2 save migration. Caches, recipe progress,
## sleeping citizens, deck reservations and in-flight projectiles are replayable.
const Deliveries=preload("res://colony/deliveries.gd")
var deliveries:Deliveries
var result:="playing"
var searched:=PackedByteArray()
var resting:=PackedInt32Array()
var last_rest:=PackedInt32Array()
var chopping:=PackedInt32Array()
var pier_back:=PackedInt32Array()
var pier_site:=PackedInt32Array()
var paused_jobs:=PackedByteArray()
var kills:=0
var completed:=0

func _version()->int: return 3
func _max_gear()->int: return 2
func _max_hp(j:int)->int: return int(horde.spec(j).hp)

func _check(cfg:Dictionary)->bool:
	var r=cfg.get("campaign")
	if not _numbers(r,["minute_ticks","opening_minute","integrity","repair_wood","repair_parts","repair_hp",
		"med_threshold","med_heal","med_interval","food_reserve","wood_reserve","cell_power","cell_delay","cell_range",
		"melee_mm","alert_mm","windup_ticks","stagger_ticks","gravity_mm","shot_mm","bolt_mm","pulse_mm","climb_ticks",
		"pier_ticks","rest_ticks","rest_start","rest_gap","split_ticks","search_ticks","search_distance"]): return false
	if not _numbers(r,["bank_x"],-100) or not r.get("names") is Dictionary or not r.get("types") is Dictionary: return false
	for key in ["deck_ranges","deck_heights"]:
		if not r.get(key) is Array or r[key].size()!=2 or not _integer(r[key][0]) or not _integer(r[key][1]) or r[key][1]<=r[key][0] or r[key][0]<=0: return false
	for kind in ["walker","runner","brute"]:
		if not _numbers(r.types.get(kind),["hp","speed","damage","delay","radius","height"]) or not r.types[kind].get("name") is String: return false
	for key in ["waves","gates","caches"]:
		if not r.get(key) is Array or r[key].is_empty(): return false
	var day:=0
	for wave in r.waves:
		if not _numbers(wave,["day","minute","interval"]) or wave.day<=day or wave.minute>=1440: return false
		if not wave.get("counts") is Array or wave.counts.size()!=3: return false
		var amount:=0
		for n in wave.counts:
			if not _integer(n) or n<0 or n>100: return false
			amount+=int(n)
		if not amount: return false
		day=int(wave.day)
	for p in r.gates:
		if not _valid_point(p): return false
		if p[0]<cfg.map.min_x or p[0]>cfg.map.max_x or p[1]<cfg.map.min_z or p[1]>cfg.map.max_z: return false
	for key in ["food","wood","stew","steel","scrap","meds","parts","cells","fish","battery","charge"]:
		if not r.names.get(key) is String: return false
	for cache in r.caches:
		if not cache is Dictionary or not _valid_point(cache.get("point")) or not cache.get("name") is String or not cache.get("kind") is String: return false
		if not _costs(cache.get("loot"),r.names): return false
	if not _numbers(r.get("cover_height"),cfg.catalog.keys(),0): return false
	for k in cfg.catalog:
		var b=cfg.catalog[k]
		if not _numbers(b,["w","d","upgrade","duration"]) or not _numbers(b,["wood","food","limit","ticks"],0): return false
		if b.get("after","")!="" and not cfg.catalog.has(b.after): return false
		if not _costs(b.get("materials",{}),r.names): return false
		if not b.has("recipe"): continue
		var rec=b.recipe
		if not _numbers(b,["day"]) or not _numbers(rec,["ticks"]) or not rec.get("product") in r.names or not _costs(rec.get("inputs"),r.names): return false
		if not _valid_point(rec.get("yield_by_level")) or rec.yield_by_level.min()<=0: return false
	return true

func _costs(values,names:Dictionary)->bool:
	if not values is Dictionary: return false
	for key in values:
		if not names.has(key) or not _integer(values[key]) or values[key]<=0: return false
	return true

func initialize(seed_value:int,definitions:Dictionary)->bool:
	if not _valid(definitions) or not _check(definitions): return false
	deliveries=null
	paused_jobs.clear()
	if not super(seed_value,definitions): return false
	rules=_cfg.campaign
	if _cfg.get("generation",5)>=6:
		deliveries=Deliveries.new()
		if not deliveries.setup(self): return false
	integrity=int(rules.integrity)
	result="playing"
	kills=0
	completed=0
	events.clear()
	flight=Flight.new()
	horde=Horde.new()
	horde.setup(_cfg)
	stores={}
	for key in rules.names:
		if key not in ["wood","food"]: stores[key]=0
	for col in [resting,last_rest,chopping,pier_back,pier_site]:
		col.resize(_cfg.people.size())
		col.fill(0)
	searched.resize(rules.caches.size())
	searched.fill(0)
	for cache in rules.caches:
		var p:=_point(cache.point)
		if not _grid.open(p-Vector2i.ONE) or not _grid.open(p+Vector2i.ONE) or not _grid.open(p+Vector2i(0,2)): return false
		_grid.block(p,Vector2i.ONE)
	_notice("Erste Nacht vorbereiten · Sichere Nahrung mit Garten oder Fischfang.")
	return true

func _clock()->int: return _tick/int(rules.minute_ticks)+int(rules.opening_minute)
func _day()->int: return _clock()/1440+1

func _unlock(kind:String)->String:
	var spec:Dictionary=_types[kind]
	if _day()<int(spec.get("day",1)): return "Ab Tag %d verfügbar."%spec.day
	var after:String=spec.get("after","")
	if after!="":
		for s in _sites:
			if s.kind==after and s.ready: return ""
		return "Zuerst %s fertigstellen."%_types[after].name
	return ""

func _zone(kind:String,x:int,z:int)->String:
	var reason:=super(kind,x,z)
	if reason!="": return reason
	if kind=="fishery" and x!=rules.bank_x: return "Wähle das westliche Flussufer."
	for cache in rules.caches:
		var p:=_point(cache.point)
		if absi(x-p.x)*2<_types[kind].w+6 and absi(z-p.y)*2<_types[kind].d+6:
			return "Halte den Fundort und den Zugang frei."
	return ""

func can_build(kind:String,x:int,z:int)->String:
	if _types.has(kind):
		var locked:=_unlock(kind)
		if locked!="": return locked
		for key in _types[kind].get("materials",{}):
			if stores[key]<_types[kind].materials[key]: return "Benötigt %d %s."%[_types[kind].materials[key],rules.names[key]]
		if deliveries and deliveries.conflicts(self,kind,Vector2i(x,z)): return "Ein Transportwagen ist im Weg."
	return super(kind,x,z)

func _add_site(kind:String,p:Vector2i,ready:bool):
	super(kind,p,ready)
	paused_jobs.append(0)
	if deliveries: deliveries.register(_sites.size()-1,kind)

func enqueue_command(tick:int,sequence:int,command:Dictionary)->bool:
	if result!="playing": return false
	var kind=command.get("type")
	if kind=="delivery":
		if not deliveries or not deliveries.accepts(command): return false
		if tick<_tick or sequence<0 or _commands.get(tick,{}).has(sequence): return false
		if not _commands.has(tick): _commands[tick]={}
		_commands[tick][sequence]=command.duplicate()
		return true
	if kind not in ["repair","search","toggle","upper"]: return super(tick,sequence,command)
	if tick<_tick or sequence<0 or _commands.get(tick,{}).has(sequence): return false
	var copy:={"type":kind}
	if kind=="search":
		if not command.get("person") is int or not command.get("cache") is int: return false
		copy.person=command.person
		copy.cache=command.cache
	if kind in ["toggle","upper"]:
		if not command.get("site") is int: return false
		copy.site=command.site
	if not _commands.has(tick): _commands[tick]={}
	_commands[tick][sequence]=copy
	return true

func _apply(cmd:Dictionary):
	match cmd.type:
		"delivery": deliveries.apply(self,cmd)
		"build":
			var count:=_sites.size()
			super(cmd)
			if _sites.size()>count:
				for key in _types[cmd.kind].get("materials",{}): stores[key]-=int(_types[cmd.kind].materials[key])
				_event("build",_sites.back().pos*MM)
		"repair":
			if integrity>=rules.integrity: return
			if _wood<rules.repair_wood or stores.parts<rules.repair_parts:
				_notice("Reparatur benötigt %d Holz und %d Bauteil."%[rules.repair_wood,rules.repair_parts])
				return
			_wood-=int(rules.repair_wood)
			stores.parts-=int(rules.repair_parts)
			integrity=mini(int(rules.integrity),integrity+int(rules.repair_hp))
			_event("build",Vector2i.ZERO)
			_notice("Lagerzelt repariert.")
		"search":
			if not _guards.has(cmd.person) or cmd.cache<0 or cmd.cache>=searched.size(): return
			var g:Dictionary=_guards[cmd.person]
			if searched[cmd.cache] or not g.hp:
				_notice("Keine Beute verfügbar.")
				return
			_order_guard({"type":"move","person":cmd.person,"point":_point(rules.caches[cmd.cache].point)+Vector2i(0,2)})
			g.cache=cmd.cache
			g.search=0
			_notice("%s sucht nach Vorräten."%_cfg.people[cmd.person].name)
		"upper":
			if cmd.site<0 or cmd.site>=_sites.size(): return
			var site:Dictionary=_sites[cmd.site]
			var crew:=_crew(cmd.site)
			if site.kind!="tower" or site.level<2 or crew.size()!=1: return
			var guard:Dictionary=_guards[crew[0]]
			if guard.deck==0 and _on_deck(guard):
				guard.deck=1
				_notice("%s steigt auf das Oberdeck."%_cfg.people[crew[0]].name)
		"toggle":
			if cmd.site>=0 and cmd.site<_sites.size() and _types[_sites[cmd.site].kind].has("recipe"):
				paused_jobs[cmd.site]=1-paused_jobs[cmd.site]
		"home","station","upgrade":
			if cmd.site<0 or cmd.site>=_sites.size(): return
			var site:Dictionary=_sites[cmd.site]
			if cmd.type=="station":
				if site.kind=="tower":
					if _guards.has(cmd.person): _post_guard(cmd.person,cmd.site)
					else: _notice("Nur Bogenschützen können den Hochsitz besetzen.")
					return
				if site.kind=="wind": return
			if cmd.type=="home" and cmd.person>=0 and cmd.person<_x.size() and resting[cmd.person]: return
			super(cmd)
		_: super(cmd)

func _guard_tick(i:int):
	super(i)
	var g:Dictionary=_guards[i]
	var j:int=g.cache
	if j<0: return
	if searched[j] or not g.hp:
		g.cache=-1
		g.search=0
		return
	if g.moving or g.tower>=0 or _distance(i,_point(rules.caches[j].point))>rules.search_distance: return
	g.search+=1
	if g.search<int(rules.search_ticks)+int(g.get("prep",0)): return
	var found:=PackedStringArray()
	for key in rules.caches[j].loot:
		var take:=mini(_cap-int(stores[key]),int(rules.caches[j].loot[key]))
		if take>0:
			stores[key]+=take
			found.append("%d %s"%[take,rules.names[key]])
	if not found.is_empty():
		searched[j]=1
		_notice("%s findet %s."%[_cfg.people[i].name,", ".join(found)])
		_event("loot",_origin(i))
	else: _notice("Lager voll. Später erneut suchen.")
	g.cache=-1
	g.search=0

func _release(i:int):
	# A shift change cannot teleport a fisher from the water to the door.
	if _mode[i]==POST and _sites[_target[i]].kind=="fishery" and _timer[i]>0:
		pier_back[i]=_timer[i]
		pier_site[i]=_target[i]
	super(i)

func _shift(i:int)->bool:
	if pier_back[i]>0:
		pier_back[i]-=1
		_moving[i]=1
		if not pier_back[i]: pier_site[i]=0
		return true
	if resting[i]!=0:
		if resting[i]<0:
			if _move(i): resting[i]=int(rules.rest_ticks)
		else:
			resting[i]-=1
			if not resting[i]: _release(i)
		return true
	var night:=_clock()-int(rules.rest_start)-i*int(rules.rest_gap)
	if night<0 or last_rest[i]>=night/1440+1 or night%1440>180 or _amount[i] or _task[i]==WORK: return false
	last_rest[i]=night/1440+1
	_release(i)
	_goal[i]=_grid.index(_entrance(_sites[_home[i]]))
	resting[i]=-1
	return true

func _deposit(i:int):
	var site:Dictionary=_sites[_target[i]]
	if site.kind=="lumber" and _task[i]==WOOD:
		chopping[i]+=1
		if chopping[i]%24==1: _event("axe",site.pos*MM)
		if chopping[i]<rules.split_ticks: return
		chopping[i]=0
	super(i)

func _resident(i:int)->Dictionary:
	var row:=super(i)
	if pier_back[i]>0:
		row.pier=float(pier_back[i])/int(rules.pier_ticks)
		row.activity="Vom Steg zurück"
		row.pier_site=pier_site[i]
	elif resting[i]!=0:
		row.activity="Schläft" if resting[i]>0 else "Auf dem Heimweg"
		row.state="sleep" if resting[i]>0 else "home"
	elif chopping[i]>0 and Vector2i(_x[i],_z[i])==_grid.point(_goal[i])*MM:
		row.activity="Spaltet Holz"
		row.state="split"
		row.progress=float(chopping[i])/int(rules.split_ticks)
	elif _guards.has(i) and _guards[i].cache>=0:
		row.activity="Durchsucht Fundort" if _guards[i].search else "Zum Fundort"
		row.progress=float(_guards[i].search)/(int(rules.search_ticks)+int(_guards[i].get("prep",0)))
	elif _mode[i]==POST and _types[row.role].has("recipe"):
		row.activity=_status(_station[i])
		if row.role=="fishery":
			row.pier=float(_timer[i])/int(rules.pier_ticks)
			if row.pier<1.: row.activity="Zum Steg"
		row.working=row.activity=="In Betrieb"
		row.progress=float(_sites[_station[i]].production)/(int(_types[row.role].recipe.ticks)*PERCENT)
	return row

func _serve(count:int,ration:int)->int:
	var remaining:=count
	for product in ["stew","fish"]:
		var portions:=mini(remaining,int(stores[product])/ration)
		stores[product]-=portions*ration
		remaining-=portions
	return count-remaining+super(remaining,ration)

func _status(j:int)->String:
	var site:Dictionary=_sites[j]
	var rec:Dictionary=_types[site.kind].recipe
	if paused_jobs[j]: return "Pausiert"
	if site.kind!="wind" and not _staff(j): return "Wartet auf Personal"
	var local:bool=deliveries and deliveries.bins.has(j)
	if local:
		var why:=deliveries.status(self,j)
		if why!="": return why
	elif stores[rec.product]+rec.yield_by_level[site.level-1]>_cap: return "Lager voll"
	for key in rec.inputs:
		if local and key==deliveries.rules.inputs.get(site.kind): continue
		var stock:=_wood-int(rules.wood_reserve) if key=="wood" else (_food-int(rules.food_reserve) if key=="food" else int(stores[key]))
		if stock<rec.inputs[key]: return rules.names[key]+" fehlt"
	return "In Betrieb"

func _produce(j:int,rate:int):
	var site:Dictionary=_sites[j]
	if _status(j)!="In Betrieb": return
	var rec:Dictionary=_types[site.kind].recipe
	var assisted_work:bool=deliveries and deliveries.assist(self,j)
	if assisted_work: rate=rate*(100+int(deliveries.rules.assistance_percent))/100
	site.production+=rate
	if site.production<int(rec.ticks)*PERCENT: return
	var local:bool=deliveries and deliveries.bins.has(j)
	for key in rec.inputs:
		if local and key==deliveries.rules.inputs.get(site.kind): continue
		if key=="wood": _wood-=int(rec.inputs[key])
		elif key=="food": _food-=int(rec.inputs[key])
		else: stores[key]-=int(rec.inputs[key])
	var qty:=int(rec.yield_by_level[site.level-1])
	if local: deliveries.produce(self,j,qty)
	else: stores[rec.product]+=qty
	if assisted_work: deliveries.service(self,j,true)
	site.production=0
	_event("splash" if site.kind=="fishery" else "craft",site.pos*MM)

func _duty(i:int):
	if _sites[_station[i]].kind=="garden":
		# A full store leaves the farmer tending the beds, without a repeated
		# trip to the entrance on every unsuccessful stock check.
		_timer[i]+=1
		if _timer[i]%int(_b.retry_ticks)==0: _harvest_order(i,FOOD)
		return
	if _sites[_station[i]].kind=="fishery" and _timer[i]<int(rules.pier_ticks):
		_timer[i]+=1
		_moving[i]=1
		return
	var site:Dictionary=_sites[_station[i]]
	if _types[site.kind].has("recipe"): _produce(_station[i],_rate(i))
	else:
		var before:int=site.production
		super(i)
		if horde.pursuit and site.kind=="smith" and before>0 and site.production==0: _event("craft",site.pos*MM)

func _work_site(i:int):
	var site:Dictionary=_sites[_target[i]]
	super(i)
	if site.ready and not site.upgrading: _event("finish",site.pos*MM)

func _strike(j:int,i:int,power:int):
	if _cfg.has("squad") and _foes[j].hp<=0: return
	super(j,i,power)
	if _foes[j].hp==0: kills+=1

func step_tick():
	events.clear()
	if result!="playing": return
	super()
	for j in _sites.size():
		if _sites[j].kind=="wind" and _sites[j].ready: _produce(j,PERCENT)
	if deliveries: deliveries.step(self)
	if not integrity:
		result="lost"
		_event("loss",Vector2i.ZERO)
		return
	if completed<horde.waves.size():
		var wave:Dictionary=horde.waves[completed]
		if _tick==wave.at-int(rules.minute_ticks)*120:
			_notice("Noch zwei Spielstunden · %d Infizierte nähern sich."%wave.count)
			_event("alarm",Vector2i.ZERO)
		if _foes.size()<wave.first+wave.count: return
		for j in range(wave.first,wave.first+wave.count):
			if _foes[j].hp: return
		completed+=1
		_notice("Angriff abgewehrt · %d Infizierte besiegt."%wave.count)
		_event("finish",Vector2i.ZERO)
		if completed==horde.waves.size(): result="won"

func read_snapshot()->Dictionary:
	var s:=super()
	if deliveries: s.deliveries=deliveries.snapshot(self)
	var caches:=[]
	for j in searched.size():
		var cache:Dictionary=rules.caches[j].duplicate(true)
		cache.id=j
		cache.pos=Vector2(_point(cache.point))
		cache.empty=bool(searched[j])
		caches.append(cache)
	var threats:=0
	for j in horde.living:
		if horde.next[j]>=0: threats+=1
	var unlocked:={}
	for kind in _types: unlocked[kind]=_unlock(kind)
	for site in s.buildings:
		if site.kind in ["lumber","garden"]:
			for id in site.workers:
				var p:Dictionary=s.people[id]
				if (p.state=="split" and p.target==site.id) or (p.state=="harvest" and p.target==_nodes.size()+site.id): site.present+=1
		if site.kind=="tower":
			site.workers=_crew(site.id)
			site.present=0
			for i in site.workers:
				if _on_deck(_guards[i]): site.present+=1
		if _types[site.kind].has("recipe"):
			site.status=_status(site.id)
			site.paused=bool(paused_jobs[site.id])
	var upcoming:Dictionary=horde.waves[completed].duplicate() if completed<horde.waves.size() else {}
	s.merge({"day":_day(),"minute":_clock()%1440,"outcome":result,"kills":kills,"integrity":integrity,
		"max_integrity":int(rules.integrity),"cells":stores.cells,"stocks":stores.duplicate(),"names":rules.names.duplicate(),
		"locks":unlocked,"caches":caches,"threats":threats,"wave":upcoming,"completed":completed,
		"shots":flight.active.duplicate(true),"gravity":int(rules.gravity_mm),
		"deck_ranges":rules.deck_ranges.duplicate(),"windup":int(rules.windup_ticks)})
	return s

func export_state()->Dictionary:
	var s:=super()
	if deliveries: s.deliveries=deliveries.save()
	s.merge({"stocks":stores.duplicate(),"integrity":integrity,"searched":searched.duplicate(),"resting":resting.duplicate(),
		"last_rest":last_rest.duplicate(),"pier_back":pier_back.duplicate(),"pier_site":pier_site.duplicate(),"chopping":chopping.duplicate(),"paused_jobs":paused_jobs.duplicate(),
		"shots":flight.active.duplicate(true),"mob":horde.save(),"outcome":result,"kills":kills,"completed":completed})
	return s

func _restore(s:Dictionary)->bool:
	if not s.get("foes") is Array or s.foes.size()>horde.plan.size() or s.foes.size()<_foes.size(): return false
	while _foes.size()<s.foes.size(): _foes.append({"hp":0,"attack":0,"return_at":0})
	if not super(s): return false
	if deliveries and not deliveries.restore(self,s.get("deliveries")): return false
	if not horde.restore(self,s.get("mob"),_foes) or not flight.restore(self,s.get("shots")): return false
	if not s.get("stocks") is Dictionary or s.stocks.size()!=stores.size(): return false
	for key in stores:
		if not s.stocks.get(key) is int or s.stocks[key]<0 or s.stocks[key]>_cap: return false
		stores[key]=s.stocks[key]
	for key in ["resting","last_rest","pier_back","pier_site","searched","chopping","paused_jobs"]:
		if typeof(s.get(key))!=typeof(get(key)) or s[key].size()!=get(key).size(): return false
		set(key,s[key].duplicate())
	for col in [paused_jobs,searched]:
		for v in col:
			if v>1: return false
	for key in ["integrity","kills","completed"]:
		if not s.get(key) is int or s[key]<0: return false
		set(key,s[key])
	if integrity>rules.integrity or completed>horde.waves.size(): return false
	result="lost" if integrity==0 else ("won" if completed==horde.waves.size() else "playing")
	if result!=s.get("outcome"): return false
	for j in completed:
		var wave:Dictionary=horde.waves[j]
		if wave.first+wave.count>_foes.size(): return false
		for n in range(wave.first,wave.first+wave.count):
			if _foes[n].hp: return false
	for i in _x.size():
		if resting[i]< -1 or resting[i]>rules.rest_ticks or last_rest[i]<0 or last_rest[i]>_day(): return false
		if resting[i] and (_guards.has(i) or _mode[i]!=IDLE or _goal[i]!=_grid.index(_entrance(_sites[_home[i]]))): return false
		if pier_back[i]<0 or pier_back[i]>rules.pier_ticks or pier_site[i]<0 or pier_site[i]>=_sites.size(): return false
		if pier_back[i]>0 and (_guards.has(i) or _mode[i]!=IDLE or _sites[pier_site[i]].kind!="fishery"): return false
		if chopping[i]<0 or chopping[i]>=rules.split_ticks: return false
		if chopping[i] and (_mode[i]!=CARRY or _task[i]!=WOOD or _sites[_target[i]].kind!="lumber"): return false
		if _station[i]>=0 and _sites[_station[i]].kind in ["tower","wind"]: return false
		if _mode[i]==POST and _sites[_station[i]].kind=="fishery" and _timer[i]>rules.pier_ticks: return false
	for j in _sites.size():
		var spec:Dictionary=_types[_sites[j].kind]
		if spec.has("recipe") and _sites[j].production>=int(spec.recipe.ticks)*PERCENT: return false
	var taken:={}
	for i in _guards:
		var g:Dictionary=_guards[i]
		if g.cache< -1 or g.cache>=searched.size() or g.search<0 or g.search>=rules.search_ticks+g.get("prep",0): return false
		if g.tower< -1 or g.tower>=_sites.size() or g.climb<0: return false
		if g.gear and _rank(i)<int(_b.gear_rank): return false
		if g.leaving and not g.climb: return false
		if g.tower<0:
			if g.deck!=-1 or g.climb or g.leaving: return false
			continue
		var site:Dictionary=_sites[g.tower]
		if not site.ready or site.kind!="tower" or g.deck<0 or g.deck>=site.level or g.climb>(g.deck+1)*int(rules.climb_ticks): return false
		if not g.leaving and _goal[i]!=_grid.index(_entrance(site)): return false
		if g.climb and Vector2i(_x[i],_z[i])!=_entrance(site)*MM: return false
		if taken.has(Vector2i(g.tower,g.deck)): return false
		taken[Vector2i(g.tower,g.deck)]=true
	return true

func _adopt_extra(candidate):
	deliveries=candidate.deliveries
	for key in ["horde","flight","stores","integrity","searched","resting","last_rest","pier_back","pier_site","chopping","paused_jobs","result","kills","completed"]:
		set(key,candidate.get(key))
	events.clear()

func formation(cell:Vector2i,count:int)->Array:
	var slots:=[]
	if not _grid.open(cell): return slots
	for offset in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN]:
		if _grid.open(cell+offset): slots.append(cell+offset)
		if slots.size()>=count: break
	return slots
