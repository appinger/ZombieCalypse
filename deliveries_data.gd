extends RefCounted

static func apply(cfg:Dictionary)->bool:
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://colony/deliveries.json"))
	if not data is Dictionary or not valid(cfg,data): return false
	cfg.deliveries=data
	return true

static func valid(cfg:Dictionary,data:Dictionary)->bool:
	for key in ["capacity","stock_batches","cart_load","load_ticks","travel_ticks","motor_ticks","dispatch_ticks","service_batches","service_scrap","assistance_percent"]:
		if typeof(data.get(key)) not in [TYPE_FLOAT,TYPE_INT] or data[key]!=int(data[key]) or data[key]<1 or data[key]>1000: return false
	if data.cart_load>data.capacity or data.motor_ticks>data.travel_ticks: return false
	if not data.get("products") is Dictionary or not data.get("inputs") is Dictionary: return false
	if data.products.keys().size()!=3 or data.inputs.size()!=2: return false
	for kind in ["salvage","foundry","mill"]:
		var recipe:Dictionary=cfg.catalog[kind].recipe
		if recipe.product!=data.products.get(kind) or recipe.yield_by_level.max()>data.capacity: return false
		if kind=="salvage": continue
		var input=data.inputs.get(kind)
		if not input is String or not recipe.inputs.has(input) or input not in data.products.values(): return false
		if recipe.inputs[input]*data.stock_batches>data.capacity: return false
	return true
