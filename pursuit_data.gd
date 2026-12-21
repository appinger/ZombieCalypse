extends RefCounted
## Only the new campaign opts into pursuit. Do not edit the historical balance
## or attach a partial set of ability definitions if the file is malformed.
const SOURCE:="res://colony/pursuit.json"

static func _integer(value,low:int,high:int)->bool:
	return (value is int or value is float) and value>=low and value<=high and value==int(value)

static func _valid(data,cfg:Dictionary)->bool:
	if not data is Dictionary or not data.get("types") is Dictionary: return false
	if not cfg.get("balance") is Dictionary or not cfg.get("campaign") is Dictionary: return false
	if not cfg.campaign.get("types") is Dictionary or not _integer(cfg.campaign.get("melee_mm"),1,9999): return false
	if not _integer(data.get("guard_speed"),1,500) or not _integer(data.get("sprint"),1,500): return false
	if not _integer(data.get("search_ticks"),1,1200): return false
	for key in ["rummage_mm","workshop_mm"]:
		if not _integer(data.get(key),1,30000): return false
	for kind in ["walker","runner","brute"]:
		var ability=data.types.get(kind)
		var actor=cfg.campaign.types.get(kind)
		if not ability is Dictionary or not actor is Dictionary or not _integer(actor.get("speed"),1,999): return false
		if not _integer(ability.get("sight_mm"),int(cfg.campaign.melee_mm)+1,30000): return false
		if not _integer(ability.get("sprint_mm"),int(actor.speed)+1,1000): return false
		if not _integer(ability.get("recover_mm"),1,int(actor.speed)): return false
		for key in ["warn_ticks","sprint_ticks","recover_ticks"]:
			if not _integer(ability.get(key),1,1200): return false
	return true

static func apply(cfg:Dictionary)->bool:
	var data=JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not _valid(data,cfg): return false
	cfg.balance.guard_speed=int(data.guard_speed)
	cfg.balance.sprint=int(data.sprint)
	cfg.pursuit=data
	return true
