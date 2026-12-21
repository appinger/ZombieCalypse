extends RefCounted
## Applied only to fresh V6 definitions, after the historical layers.
## Validate the complete edit before writing to any part of the config.

static func _integer(value:Variant,low:int,high:int)->bool:
	return (value is int or value is float) and value>=low and value<=high and value==int(value)

static func _pair(data:Variant,capacity:int)->bool:
	return data is Dictionary and data.size()==2 and _integer(data.get("wood"),1,capacity) and _integer(data.get("food"),1,capacity)

static func _valid(cfg:Dictionary,edits:Variant)->bool:
	if not edits is Dictionary or not cfg.get("opening") is Dictionary or not cfg.get("catalog") is Dictionary: return false
	if not cfg.get("balance") is Dictionary or not cfg.get("campaign") is Dictionary or not cfg.campaign.get("caches") is Array: return false
	if not _integer(cfg.opening.get("capacity"),1,10000): return false
	var capacity:=int(cfg.opening.capacity)
	if not _pair(edits.get("opening"),capacity) or not _integer(edits.get("return_mm"),1,2500): return false
	if not edits.get("balance") is Dictionary or edits.balance.size()!=6: return false
	if not _integer(edits.balance.get("lumber_bonus"),1,capacity): return false
	if not edits.get("lumber_benefit") is String or edits.lumber_benefit.strip_edges().is_empty(): return false
	for kind in ["wood","food"]:
		var work=edits.balance.get(kind)
		if not work is Dictionary or work.size()!=2 or not _integer(work.get("amount"),1,capacity) or not _integer(work.get("work_ticks"),1,3600): return false
	for key in ["garden_grow_ticks","garden_pick_ticks","garden_yield"]:
		if not _integer(edits.balance.get(key),1,capacity if key=="garden_yield" else 3600): return false
	if not edits.get("plans") is Dictionary or not edits.get("barrier_after") in cfg.catalog: return false
	for key in ["barrier_start_ticks","barrier_piece_ticks"]:
		if not _integer(edits.get(key),1,1200): return false
	for kind in ["lumber","fishery","depot","smith","lab","kitchen"]:
		if not edits.plans.has(kind): return false
	for kind in edits.plans:
		var rule=edits.plans[kind]
		if not cfg.catalog.has(kind) or not rule is Dictionary or rule.size()!=2: return false
		if not rule.get("after") is String or not rule.after in cfg.catalog or not _integer(rule.get("day"),1,15): return false
	for kind in cfg.catalog:
		var plan:String=kind
		var chain:={}
		while not plan.is_empty():
			if chain.has(plan) or not cfg.catalog.get(plan) is Dictionary: return false
			chain[plan]=true
			var next=edits.plans.get(plan,cfg.catalog[plan]).get("after","")
			if not next is String: return false
			plan=next
	if not edits.get("recovery") is Dictionary or cfg.campaign.caches.size()>63: return false
	for cache in cfg.campaign.caches:
		if not cache is Dictionary or not _pair(edits.recovery.get(cache.get("kind")),capacity): return false
	return true

static func apply(cfg:Dictionary)->bool:
	var edits=JSON.parse_string(FileAccess.get_file_as_string("res://colony/progression.json"))
	if not _valid(cfg,edits): return false
	cfg.opening.merge(edits.opening,true)
	cfg.balance.merge(edits.balance,true)
	cfg.catalog.lumber.benefit=edits.lumber_benefit
	for kind in edits.plans: cfg.catalog[kind].merge(edits.plans[kind],true)
	for cache in cfg.campaign.caches:
		var parcel:Dictionary=edits.recovery[cache.kind]
		cache.recovery={"wood":int(parcel.wood),"food":int(parcel.food)}
	cfg.progression={"barrier_after":edits.barrier_after,"return_mm":int(edits.return_mm),
		"barrier_start_ticks":int(edits.barrier_start_ticks),"barrier_piece_ticks":int(edits.barrier_piece_ticks)}
	return true
