extends RefCounted
## Add the outer V6 routes only after the historical V5 sources have been
## merged. A failed validation leaves the caller's definitions untouched.
const Grid=preload("res://colony/grid.gd")
const PATH:="res://colony/expansion.json"

static func apply(cfg:Dictionary)->bool:
	var patch=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return patch is Dictionary and _merge(cfg,patch)

static func _integer(value)->bool:
	return (value is int or value is float) and is_finite(value) and absf(value)<=128. and value==floorf(value)

static func _pair(a)->bool:
	return a is Array and a.size()==2 and _integer(a[0]) and _integer(a[1])

static func _cell(a:Array)->Vector2i:
	return Vector2i(a[0],a[1])

static func _bounds(area:Dictionary)->Rect2i:
	return Rect2i(area.min_x,area.min_z,area.max_x-area.min_x+1,area.max_z-area.min_z+1)

static func _merge(cfg:Dictionary,patch:Dictionary)->bool:
	if not cfg.get("map") is Dictionary or not patch.get("map") is Dictionary: return false
	if not cfg.get("campaign") is Dictionary or not cfg.get("valley") is Dictionary: return false
	if not cfg.get("forest_paths") is Array or not cfg.campaign.get("gates") is Array: return false
	if not cfg.get("sources") is Array or not cfg.campaign.get("caches") is Array: return false
	if not cfg.valley.get("blocked") is Array or not cfg.valley.get("roads") is Array: return false
	for key in ["ridges","gates","patrols","roads"]:
		if not patch.get(key) is Array or patch[key].is_empty(): return false
	if patch.patrols.size()!=cfg.forest_paths.size() or patch.gates.size()!=cfg.campaign.gates.size(): return false
	var area:Dictionary=patch.map
	if area.size()!=4: return false
	var limit:=64. if cfg.get("generation")==7 else 54.
	for key in ["min_x","min_z","max_x","max_z"]:
		if not _integer(area.get(key)) or not _integer(cfg.map.get(key)) or absf(area[key])>limit: return false
	# Keep the river on the west edge. No new obstacle may cover the old plain.
	var old:=_bounds(cfg.map)
	var limits:=_bounds(area)
	if not limits.encloses(old) or old==limits or area.min_x!=cfg.map.min_x: return false
	var additions:Array=[]
	for ridge in patch.ridges:
		if not ridge is Dictionary or ridge.get("kind")!="rock": return false
		if not _pair(ridge.get("point")) or not _pair(ridge.get("extent")): return false
		if not (ridge.get("height") is float or ridge.get("height") is int) or not (ridge.height>0. and ridge.height<=16.): return false
		var radius:=_cell(ridge.extent)
		if radius.x<1 or radius.y<1: return false
		var cells:=Rect2i(_cell(ridge.point)-radius,2*radius+Vector2i.ONE)
		if not limits.encloses(cells) or cells.intersects(old): return false
		for other in additions:
			if cells.intersects(other): return false
		additions.append(cells)
	for road in patch.roads:
		if not road is Dictionary or road.get("surface") not in ["asphalt","gravel"]: return false
		if not road.get("points") is Array or road.points.size()<2: return false
		if not (road.get("width") is float or road.get("width") is int) or not (road.width>0. and road.width<=5.): return false
		for xy in road.points:
			if not xy is Array or xy.size()!=2: return false
			for i in 2:
				if not (xy[i] is int or xy[i] is float) or not (xy[i]>=limits.position[i] and xy[i]<limits.end[i]): return false
	var grid=Grid.new(area)
	for obstacle in cfg.valley.blocked+patch.ridges:
		grid.block(_cell(obstacle.point),_cell(obstacle.extent))
	for source in cfg.sources: grid.block(_cell(source.point),Vector2i.ONE*int(cfg.map.source_radius))
	for cache in cfg.campaign.caches: grid.block(_cell(cache.point),Vector2i.ONE)
	var tent:=_cell(cfg.map.tent)
	var size:=Vector2i(cfg.catalog.tent.w,cfg.catalog.tent.d)
	grid.block_box(tent-(size-Vector2i.ONE)/2,tent+size/2)
	var home:=tent+Vector2i(0,size.y/2+1)
	var occupied:={}
	for gate in patch.gates:
		if not _pair(gate): return false
		var p:=_cell(gate)
		if limits.grow(-1).has_point(p) or occupied.has(p) or not grid.reachable(p,home): return false
		occupied[p]=true
	for patrol in patch.patrols:
		if not patrol is Array or patrol.size()!=2 or not _pair(patrol[0]) or not _pair(patrol[1]): return false
		var a:=_cell(patrol[0])
		var b:=_cell(patrol[1])
		if a==b or (a.x!=b.x and a.y!=b.y): return false
		var step:=(b-a).sign()
		for i in absi(b.x-a.x)+absi(b.y-a.y)+1:
			var p:=a+step*i
			if occupied.has(p) or not grid.reachable(p,home): return false
			occupied[p]=true
	cfg.map.merge(area,true)
	cfg.campaign.gates=patch.gates
	cfg.forest_paths=patch.patrols
	cfg.valley.blocked.append_array(patch.ridges)
	cfg.valley.roads.append_array(patch.roads)
	cfg.valley.bounds=area.duplicate()
	return true
