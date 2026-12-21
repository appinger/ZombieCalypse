extends RefCounted
## Assemble V7 from a private V6 configuration. Keep the order of caches,
## as search commands, the archive and saved inventories use stable indices.
const PATH:="res://colony/highlands.json"
const Expansion=preload("res://expansion_data.gd")

static func apply(cfg:Dictionary)->bool:
	var patch=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not patch is Dictionary or not patch.get("centres") is Dictionary: return false
	var valley:Dictionary=cfg.valley
	var shifts:={}
	for village in valley.villages:
		var centre=patch.centres.get(village.name)
		if not Expansion._pair(centre): return false
		shifts[village.name]=Expansion._cell(centre)-Expansion._cell(village.point)
		village.point=centre
	# References to a given cache occur in both arrays, so move each one once.
	for item in cfg.campaign.caches:
		var town:String=item.get("village","Hohenfeld" if item.kind=="van" else "")
		if town.is_empty(): continue
		if not shifts.has(town): return false
		var cell:Vector2i=Expansion._cell(item.point)+shifts[town]
		item.point=[cell.x,cell.y]
	# Houses and local lanes are attached to the nearest original town. The
	# through road and the paths connecting the camp remain in the inner valley.
	for site in valley.blocked:
		if site.kind!="house": continue
		var cell:=Expansion._cell(site.point)
		var town:String=_nearest(cell,valley.villages,shifts)
		cell+=shifts[town]
		site.point=[cell.x,cell.y]
	# Keep the original ring, two east branches, camp path and west-bank trail.
	# V6's three other edge spurs end in empty fields on this map.
	var roads:Array=valley.roads.slice(0,4)
	roads.append(valley.roads[18])
	if not patch.get("lanes") is Dictionary: return false
	for town in patch.lanes:
		if not shifts.has(town) or not patch.lanes[town] is Array: return false
		var offset:Vector2i=shifts[town]
		for i in patch.lanes[town]:
			if not Expansion._integer(i) or i<4 or i>=18: return false
			var road:Dictionary=valley.roads[int(i)]
			for p in road.points:
				p[0]+=offset.x
				p[1]+=offset.y
			roads.append(road)
	valley.roads=roads
	return Expansion._merge(cfg,patch)

static func _nearest(point:Vector2i,towns:Array,shifts:Dictionary)->String:
	var closest:=""
	var best:=2147483647
	for village in towns:
		var old:Vector2i=Expansion._cell(village.point)-shifts[village.name]
		var d:=point.distance_squared_to(old)
		if d<best:
			best=d
			closest=village.name
	return closest
