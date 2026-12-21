extends RefCounted
## Assemble a fresh content snapshot, never modify the historic V3 JSON.
const FILES=["v3","frontier","valley","barriers","discovery","radio"]
const EXTENSIONS=["expansion","pursuit","progression","deliveries","squad","expeditions"]

static func fingerprint(current_rules:=false)->String:
	var sha:=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	for name in (FILES+EXTENSIONS if current_rules else FILES):
		var hash_text:=FileAccess.get_sha256("res://colony/"+name+".json")
		if hash_text.is_empty(): return ""
		sha.update(hash_text.to_utf8_buffer())
	return sha.finish().hex_encode()

static func current()->Dictionary:
	var cfg:=definitions()
	if cfg.is_empty(): return {}
	cfg.generation=6
	for extension in [preload("res://expansion_data.gd"),preload("res://pursuit_data.gd"),
			preload("res://progression_data.gd"),preload("res://deliveries_data.gd")]:
		if not extension.apply(cfg): return {}
	var orders=JSON.parse_string(FileAccess.get_file_as_string("res://colony/squad.json"))
	if not orders is Dictionary: return {}
	cfg.squad=orders
	var expeditions=JSON.parse_string(FileAccess.get_file_as_string("res://colony/expeditions.json"))
	if not expeditions is Dictionary: return {}
	cfg.expeditions=expeditions
	return cfg

static func next_valley()->Dictionary:
	var cfg:=current()
	if cfg.is_empty(): return {}
	cfg.generation=7
	if not preload("res://highlands_data.gd").apply(cfg): return {}
	return cfg

static func dawn()->Dictionary:
	var cfg:=next_valley()
	if cfg.is_empty(): return {}
	var settings=JSON.parse_string(FileAccess.get_file_as_string("res://colony/dawn.json"))
	if not settings is Dictionary or not settings.get("slower_builds") is Array: return {}
	for key in ["construction_percent","wood_ticks","food_ticks","initial_berries","garden_ticks","garden_pick_ticks","radio_day","council_day"]:
		if not preload("res://progression_data.gd")._integer(settings.get(key),1,3600): return {}
	if settings.radio_day>=settings.council_day or settings.council_day>cfg.campaign.waves.back().day: return {}
	cfg.generation=8
	cfg.dawn=settings
	var incursions_path:="res://colony/incursions.json"
	var pressure=JSON.parse_string(FileAccess.get_file_as_string(incursions_path))
	if not pressure is Dictionary or not preload("res://colony/incursions.gd").valid(pressure): return {}
	cfg.incursions=pressure
	cfg.incursions_digest=FileAccess.get_sha256(incursions_path)
	var flight_path:="res://colony/airmail.json"
	cfg.airmail=JSON.parse_string(FileAccess.get_file_as_string(flight_path))
	cfg.airmail_digest=FileAccess.get_sha256(flight_path)
	var refuge_path:="res://colony/evacuation.json"
	var refuge=JSON.parse_string(FileAccess.get_file_as_string(refuge_path))
	if not refuge is Dictionary or not preload("res://colony/evacuation.gd").valid(refuge): return {}
	cfg.evacuation=refuge
	cfg.evacuation_digest=FileAccess.get_sha256(refuge_path)
	cfg.balance.wood.work_ticks=int(settings.wood_ticks)
	cfg.balance.food.work_ticks=int(settings.food_ticks)
	cfg.balance.food_stock=int(settings.initial_berries)
	cfg.balance.garden_grow_ticks=int(settings.garden_ticks)
	cfg.balance.garden_pick_ticks=int(settings.garden_pick_ticks)
	for id in settings.slower_builds:
		if not cfg.catalog.has(id): return {}
		cfg.catalog[id].ticks=int(cfg.catalog[id].ticks)*int(settings.construction_percent)/100
	for job in cfg.radio.jobs:
		job.day=maxi(int(job.day),int(settings.radio_day))
	return cfg

static func definitions()->Dictionary:
	var input:={}
	for name in FILES:
		var data=JSON.parse_string(FileAccess.get_file_as_string("res://colony/"+name+".json"))
		if not data is Dictionary: return {}
		input[name]=data
	var cfg:Dictionary=input.v3
	var edits:Dictionary=input.frontier
	for key in ["opening","balance"]:
		cfg[key].merge(edits[key],true)
	for kind in edits.catalog:
		if not cfg.catalog.has(kind): cfg.catalog[kind]={}
		cfg.catalog[kind].merge(edits.catalog[kind],true)
	for spec in cfg.catalog.values(): spec.limit=0
	cfg.map.clearance=1
	cfg.campaign.cover_height.merge(edits.cover_height,true)
	cfg.campaign.caches.append_array(input.valley.caches)
	cfg.forest_paths.append_array(edits.patrols)
	for key in ["attention","watch","aid"]: cfg[key]=edits[key]
	for key in ["valley","barriers","discovery","radio"]: cfg[key]=input[key]
	return cfg
