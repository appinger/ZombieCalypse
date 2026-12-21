extends RefCounted
## Acoustic geography from the same world data as the valley renderer.
## No interaction with simulation arrays, random streams or saved progress.

const Grid=preload("res://site_grid.gd")
const HEARTH := Vector2(1.86, 2.1) # Local offset in the starting shelter.
var hearth:=HEARTH
var villages := []
var ridges: Array[Rect2] = []
var static_walls: Array[Rect2] = []
var walls: Array[Rect2] = []
var floors: Array[Rect2] = []
var planks: Array[Rect2] = []
var roads := []
var school := Vector2.INF
var motor := Vector2.INF
var cabin := Vector2.INF
var nearest_roof := Vector2.INF
var signpost := Vector2.INF
var threat := 0.
var foe_sources := []
var last_tick := -1

func _init():
	const FILE := "res://colony/valley.json"
	if not FileAccess.file_exists(FILE): return
	var shape = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not shape is Dictionary: return
	configure(shape)

func configure(shape:Dictionary):
	# Reuse the active map's merged road and ridge data. Older campaigns
	# never inherit acoustic obstacles from the larger valley.
	last_tick=-1
	villages.clear()
	ridges.clear()
	static_walls.clear()
	floors.clear()
	roads.clear()
	school=Vector2.INF
	for spot in shape.get("villages", []):
		villages.append({"pos": _pos(spot.point), "r": float(spot.radius)})
	for solid in shape.get("blocked", []):
		var half := _pos(solid.extent) + Vector2(.42,.42)
		static_walls.append(Rect2(_pos(solid.point)-half, half*2.))
		if solid.get("kind")=="rock": ridges.append(static_walls.back())
	for cache in shape.get("caches", []):
		var p := _pos(cache.point)
		if cache.get("theme","") == "school": school=p
		static_walls.append(Rect2(p-Vector2(1.48,1.48), Vector2(2.96,2.96)))
		# Include the doorstep where the explorer kneels.
		floors.append(Rect2(p-Vector2(1.55,1.55), Vector2(3.1,3.98)))
	for road in shape.get("roads", []):
		for i in range(1,road.points.size()):
			var a := _pos(road.points[i-1])
			var b := _pos(road.points[i])
			roads.append({"a":a,"b":b,"surface":road.surface,"bounds":Rect2(a,b-a).abs().grow(road.width*.5),"width":road.width*.5})

func _pos(p:Array)->Vector2:
	return Vector2(p[0],p[1])

func _nearer(center:Vector2,old:Vector2,p:Vector2)->Vector2:
	return p if center.distance_squared_to(p)<center.distance_squared_to(old) else old

func refresh(s:Dictionary,center:Vector2):
	if last_tick == s.tick: return
	last_tick=s.tick
	motor=Vector2.INF
	hearth=HEARTH
	cabin=Vector2.INF
	nearest_roof=Vector2.INF
	signpost=Vector2.INF
	walls.assign(static_walls)
	planks.clear()
	for barrier in s.get("barriers",[]):
		if barrier.kind=="gate":
			planks.append(Rect2(Vector2(barrier.pos)-Vector2(.6,.6),Vector2(1.2,1.2)))
	for site in s.get("buildings",[]):
		if not site.ready: continue
		var point := Grid.position(site) if site.has("w") and site.has("d") else Vector2(site.pos)
		if site.id==0: hearth=point+HEARTH
		if site.kind=="cabin": cabin=_nearer(center,cabin,point)
		if site.kind=="fishery": planks.append(Rect2(point-Vector2(5.,1.4),Vector2(6.7,5.)))
		if site.kind=="tower": planks.append(Rect2(point-Vector2(1.4,1.4),Vector2(2.8,4.1)))
		if site.kind in ["tent","cabin","clinic","mill","kitchen","depot","lab","arsenal","foundry","smith"]:
			var half:=Vector2(site.get("w",4),site.get("d",4))*.4
			if site.id==0:
				# The tent canvas stops before the fire pit at the front.
				half.y=1.38
			walls.append(Rect2(point-half,half*2.))
		if site.get("running",false) or (not site.get("automated",false) and site.kind in ["mill","foundry","wind"] and site.get("status","")=="In Betrieb"):
			motor=_nearer(center,motor,point+Vector2(1.8,1.83))
	for cache in s.get("caches",[]):
		if cache.get("kind","") in ["car","van","truck"]:
			nearest_roof=_nearer(center,nearest_roof,cache.pos)
	for v in villages: signpost=_nearer(center,signpost,v.pos)
	foe_sources.clear()
	threat=0.
	for enemy in s.get("zombies",[]):
		if enemy.hp<=0: continue
		var d2:=center.distance_squared_to(enemy.pos)
		if d2>1156.: continue
		foe_sources.append({"pos":enemy.pos,"kind":enemy.get("kind","walker")})
		threat=maxf(threat,1.-smoothstep(5.,21.,sqrt(d2)))

func voice_at(point:Vector2)->String:
	var closest:=4.
	var kind:="walker"
	for source in foe_sources:
		var d2:=point.distance_squared_to(source.pos)
		if d2<closest:
			closest=d2
			kind=source.kind
	return kind if kind in ["walker","runner","brute"] else "walker"

func occluded(point:Vector2,center:Vector2)->bool:
	if point.distance_squared_to(center)<1.: return false
	var mid:=(point+center)*.5
	var half:=(point-center)*.5
	var span:=half.abs()
	for rect in walls:
		if rect.has_point(point): continue
		var delta:=mid-rect.get_center()
		var extent:=rect.size*.5
		if absf(delta.x)>extent.x+span.x or absf(delta.y)>extent.y+span.y: continue
		if absf(half.cross(delta))<=span.y*extent.x+span.x*extent.y: return true
	return false

func village_weight(point:Vector2)->float:
	var amount:=0.
	for village in villages:
		amount=maxf(amount,1.-smoothstep(village.r*.39,village.r+1.,point.distance_to(village.pos)))
	return amount

func ridge_weight(point:Vector2)->float:
	var d2:=100.
	for ridge in ridges:
		d2=minf(d2,point.distance_squared_to(point.clamp(ridge.position,ridge.end)))
	return 1.-smoothstep(1.,10.,sqrt(d2))

func asphalt_weight(point:Vector2)->float:
	var amount:=0.
	for road in roads:
		if road.surface!="asphalt" or not road.bounds.grow(2.).has_point(point): continue
		var closest:=Geometry2D.get_closest_point_to_segment(point,road.a,road.b)
		amount=maxf(amount,1.-smoothstep(road.width*.5,road.width+2.,point.distance_to(closest)))
	return amount

func indoors(point:Vector2)->bool:
	for floor_rect in floors:
		if floor_rect.has_point(point): return true
	return false

func surface(point:Vector2,rain:float)->String:
	for planks_rect in planks:
		if planks_rect.has_point(point): return "plank"
	if indoors(point): return "hall"
	for road in roads:
		if not road.bounds.has_point(point): continue
		var near:=Geometry2D.get_closest_point_to_segment(point,road.a,road.b)
		if point.distance_to(near)<=road.width:
			return "wet" if rain>.26 and road.surface=="asphalt" else road.surface
	return "soil"
