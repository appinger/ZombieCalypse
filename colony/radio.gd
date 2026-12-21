extends RefCounted
## Radio dispatches are voluntary, atomic deliveries. No per-tick state:
## active calls and prices are computed from the current camp when inspected.
const METRICS:=["garden","school","capacity","tower","power","clinic_cache","research","lamp","waves","villages","sawmill","machines","people","kitchen","trades"]
const SEARCH:={"school":"school","power":"power","clinic":"clinic_cache","sawmill":"sawmill"}
const SUPPLIES:=["wood","food","fish","stew","scrap","steel","parts","meds","battery","charge"]
var _jobs:Dictionary={}
var _labels:Dictionary={}
var _claims:Dictionary={}

func initialize(c)->bool:
	var cfg=c._cfg.get("radio")
	if not cfg is Dictionary or not cfg.get("goals") is Dictionary or not cfg.get("jobs") is Array: return false
	if cfg.jobs.is_empty() or cfg.jobs.size()>64: return false
	_jobs.clear()
	_claims.clear()
	_labels.clear()
	for k in METRICS:
		if not cfg.goals.get(k) is String or cfg.goals[k].is_empty(): return false
		_labels[k]=cfg.goals[k]
	for row in cfg.jobs:
		if not c._numbers(row,["day"]) or not c._numbers(row,["voice"],0) or row.voice>9 or row.day>c.rules.waves.back().day: return false
		for k in ["id","title","from","place","message"]:
			if not row.get(k) is String or row[k].strip_edges().is_empty(): return false
		if _labels.has(row.id) or not row.id.is_valid_identifier(): return false
		if not row.get("requires") is Dictionary or row.requires.size()>2: return false
		for k in row.requires:
			if not _labels.has(k) or not c._numbers(row.requires,[k]): return false
			# Narrative dependencies can refer only to an earlier contact.
			if _jobs.has(k) and (row.requires[k]!=1 or _jobs[k].day>row.day): return false
		if not _valid_items(c,row.get("cost"),false): return false
		if not row.get("rewards") is Array or row.rewards.size()!=2: return false
		for pack in row.rewards:
			if not pack is Dictionary or not pack.get("name") is String or pack.name.is_empty(): return false
			if not _valid_items(c,pack.get("items"),true): return false
			for k in pack.items:
				if row.cost.has(k): return false
		if row.rewards[0].items==row.rewards[1].items: return false
		_jobs[row.id]=row.duplicate(true)
		_labels[row.id]="„"+row.title+"“ erledigt"
	return true

func _valid_items(c,items,allow_repair:bool)->bool:
	if not items is Dictionary or items.is_empty() or items.size()>2: return false
	for k in items:
		if not (k in SUPPLIES or (allow_repair and k=="repair")): return false
		if not c._numbers(items,[k]) or items[k]>1000: return false
	return true

func accepts(cmd:Dictionary)->bool:
	return cmd.size()==3 and cmd.get("type")=="radio" and cmd.get("id") is String and _jobs.has(cmd.id) and cmd.get("choice") is int and cmd.choice in [0,1]

func _facts(c)->Dictionary:
	var seen:={}
	var f:={"people":c._x.size(),"capacity":c._cap,"waves":c.completed,"trades":_claims.size(),"machines":c.discovery._machines.size(),"research":c.discovery._known.size()}
	for j in c.searched.size():
		if not c.searched[j]: continue
		var cache:Dictionary=c.rules.caches[j]
		if cache.has("village"): seen[cache.village]=true
		var key:String=cache.get("theme","")
		if SEARCH.has(key): f[SEARCH[key]]=1
	f.villages=seen.size()
	for site in c._sites:
		if not site.ready: continue
		if site.kind in ["tower","garden","kitchen"]: f[site.kind]=1
		if site.kind=="tower" and site.lantern: f.lamp=1
	for id in _claims: f[id]=1
	return f

func _stock(c,key:String)->int:
	match key:
		"wood": return c._wood
		"food": return c._food
		"repair": return c.integrity
		_: return c.stores[key]

func _room(c,key:String)->int:
	match key:
		"wood": return maxi(0,c._available(c.WOOD))
		"food": return maxi(0,c._available(c.FOOD))
		"repair": return int(c.rules.integrity)-c.integrity
		_: return c._cap-int(c.stores[key])

func _give(c,key:String,n:int):
	match key:
		"wood": c._wood+=n
		"food": c._food+=n
		"repair": c.integrity+=n
		_: c.stores[key]+=n

func _row(c,row:Dictionary,f:Dictionary)->Dictionary:
	var id:String=row.id
	var completed:bool=_claims.has(id)
	var active:bool=not completed and c.result=="playing" and c._day()>=int(row.day)
	var needs:=[]
	var price:=[]
	for key in row.requires:
		var goal:=int(row.requires[key])
		var amount:=int(f.get(key,0))
		needs.append({"label":_labels[key],"now":mini(amount,goal),"goal":goal})
		if amount<goal: active=false
	for key in row.cost:
		var amount:=_stock(c,key)
		var count:=int(row.cost[key])
		price.append({"key":key,"name":c.rules.names[key],"now":amount,"count":count})
		if amount<count: active=false
	var offers:=[]
	var ready:=false
	for i in 2:
		var pack:Dictionary=row.rewards[i]
		var items:=[]
		var reason:=""
		for key in pack.items:
			var qty:=int(pack.items[key])
			var room:=_room(c,key)
			if key=="repair":
				if room==0: reason="Zelt unbeschädigt"
				elif not completed: qty=mini(qty,room)
				if completed and _claims[id].choice==i: qty=_claims[id].repair
			elif room<qty: reason="Platz für %s fehlt"%c.rules.names[key]
			var title:String="Zeltpunkte" if key=="repair" else c.rules.names[key]
			items.append({"key":key,"name":title,"count":qty,"now":_stock(c,key),"fits":room>=qty})
		var allowed:=active and reason.is_empty()
		offers.append({"name":pack.name,"items":items,"enabled":allowed,"reason":reason if active else ""})
		ready=ready or allowed
	return {"id":id,"title":row.title,"voice":int(row.voice),"from":row.from,"place":row.place,"day":int(row.day),"message":row.message,
		"needs":needs,"price":price,"offers":offers,"ready":ready,"active":active,"completed":completed,
		"choice":_claims[id].choice if completed else -1,"delivered":_claims[id].day if completed else 0}

func snapshot(c)->Dictionary:
	if c._cfg.has("dawn") and not c.channel_open("radio"):
		return {"ready":0,"done":0,"total":_jobs.size(),"rows":[],"first":-1,"day":c._day(),"unlocked":false}
	var facts:=_facts(c)
	var list:=[]
	var ready:=0
	var first:=-1
	for id in _jobs:
		var row:=_row(c,_jobs[id],facts)
		if row.ready:
			ready+=1
			if first<0: first=list.size()
		list.append(row)
	var result:={"ready":ready,"done":_claims.size(),"total":list.size(),"rows":list,"first":first,"day":c._day()}
	if c._cfg.has("dawn"): result.unlocked=true
	return result

func apply(c,cmd:Dictionary):
	if c._cfg.has("dawn") and not c.channel_open("radio"): return
	if c.result!="playing" or not accepts(cmd) or _claims.has(cmd.id): return
	# Quote again at this command's position. Never take partial payment or
	# encroach on cargo that is already reserved by returning residents.
	var row:=_row(c,_jobs[cmd.id],_facts(c))
	var pack:Dictionary=row.offers[cmd.choice]
	if not pack.enabled:
		c._notice("Funk · "+(pack.reason if pack.reason!="" else "Voraussetzungen oder Waren fehlen."))
		return
	for p in row.price: _give(c,p.key,-p.count)
	var aid:=0
	var names:=PackedStringArray()
	for item in pack.items:
		_give(c,item.key,item.count)
		if item.key=="repair": aid=item.count
		names.append("%d %s"%[item.count,item.name])
	_claims[cmd.id]={"choice":cmd.choice,"day":c._day(),"repair":aid}
	c._event("loot",Vector2i.ZERO)
	c._notice("Funk · %s liefert %s."%[row.from,", ".join(names)])

func save()->Dictionary:
	return {"claims":_claims.duplicate(true)}

func restore(c,data)->bool:
	if not data is Dictionary or data.size()!=1 or not data.get("claims") is Dictionary or data.claims.size()>_jobs.size(): return false
	if c._cfg.has("dawn") and not c.channel_open("radio") and not data.claims.is_empty(): return false
	var seen:={}
	# All current world requirements persist for the lifetime of a V5 run.
	# Payments are consumable, so they cannot be validated from today's stock.
	var facts:=_facts(c)
	var day:=0
	for id in data.claims:
		if not _jobs.has(id): return false
		var r=data.claims[id]
		var job:Dictionary=_jobs[id]
		if not r is Dictionary or r.size()!=3: return false
		for k in ["choice","day","repair"]:
			if not r.get(k) is int: return false
		if r.choice not in [0,1] or r.day<day or r.day>c._day() or r.day<job.day: return false
		var repair:=int(job.rewards[r.choice].items.get("repair",0))
		if r.repair<0 or r.repair>repair or (repair>0 and r.repair==0): return false
		for key in job.requires:
			if _jobs.has(key):
				if not seen.has(key): return false
			elif key=="trades":
				if seen.size()<int(job.requires[key]): return false
			elif facts.get(key,0)<int(job.requires[key]): return false
		seen[id]=r.duplicate()
		day=r.day
	_claims=seen
	return true
