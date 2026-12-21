extends RefCounted
## Compact masks pinned to the same metre grid as the simulation. The permanent
## layer is baked once. Planned lanes and actual wear have separate lifetimes.
const SIZE:=1024
const PATH_SIZE:=512
var _scale:float
var _map:Image
var _lanes:ImageTexture
var _mask:ImageTexture
var _paths:Array=[]
var _sites:Array=[]

func _init(data:Dictionary,materials:Dictionary,extent:float):
	_scale=SIZE/(2.*extent)
	_map=Image.create_empty(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	# All four channels are independent scalar masks. TRANSPARENT is white.
	_map.fill(Color(0,0,0,0))
	var wide:bool=data.get("bounds",{}).get("max_z",30)>50
	for village in data.villages:
		_darken(_pixel(village.point),float(village.radius)*_scale,wide)
	for road in data.roads:
		var start:=_pixel(road.points[0])
		var distance:=0.
		for k in range(1,road.points.size()):
			var finish:=_pixel(road.points[k])
			_strip(start,finish,float(road.width)*.5*_scale,distance,road.surface=="asphalt")
			distance+=start.distance_to(finish)/_scale
			start=finish
	# Detect accidental default-white RGBA masks, which turn the map into one road.
	assert(_map.get_pixel(0,0).r==0. and _map.get_pixel(0,0).b==0.)
	assert(_map.get_pixelv(Vector2i(_pixel(data.roads[0].points[0]))).r>.8)
	# Traces of the school crossing and the emergency bay survive beneath
	# the same fractured paint as the centre lines, in world space.
	var crossing:=Vector2.ZERO
	var bay:=Vector2.ZERO
	for cache in data.caches:
		var location:=Vector2(cache.point[0],cache.point[1])
		if cache.theme=="school": crossing=location-Vector2(-3,-26)
		if cache.theme=="clinic": bay=location-Vector2(34,15)
	for j in 6:
		_mark(crossing+Vector2(-2.87,-23.24+j*.54),Vector2(.94,.137),-.032)
	for z in [-22.94,-21.9,-20.82]: _mark(crossing+Vector2(-.37,z),Vector2(.141,.332),.036)
	for j in 3:
		_mark(bay+Vector2(33.+j*.87,18.75),Vector2(.061,1.11),-.059)
	_damage(data.roads)
	_mask=ImageTexture.create_from_image(_map)
	_map=null
	_lanes=ImageTexture.create_from_image(Image.create_empty(PATH_SIZE,PATH_SIZE,false,Image.FORMAT_RG8))
	for key in ["ground","meadow"]:
		materials[key].set_shader_parameter("valley_tex",_mask)
		materials[key].set_shader_parameter("lane_tex",_lanes)
		materials[key].set_shader_parameter("valley_enabled",true)

func _pixel(point:Array)->Vector2:
	return Vector2(point[0],point[1])*_scale+Vector2.ONE*(SIZE*.5-.5)

func _mark(p:Vector2,half:Vector2,angle:float):
	var center:=_pixel([p.x,p.y])
	var r:=ceili(half.length()*_scale)
	for z in range(int(center.y)-r,int(center.y)+r+1):
		for x in range(int(center.x)-r,int(center.x)+r+1):
			var q:=(Vector2(x,z)-center).rotated(angle).abs()/_scale
			if q.x>half.x or q.y>half.y: continue
			var c:=_map.get_pixel(x,z)
			c.g=.97
			_map.set_pixel(x,z,c)

func _darken(center:Vector2,r:float,wide:bool):
	# Frayed margins rather than a circular stain. Bake once into the existing
	# soil mask, leaving route wear and the simulation's danger radius intact.
	var border:=r*(1.22 if wide else 1.)
	for y in range(maxi(0,floori(center.y-border)),mini(SIZE,ceili(center.y+border))):
		for x in range(maxi(0,floori(center.x-border)),mini(SIZE,ceili(center.x+border))):
			var dist:=center.distance_to(Vector2(x,y))
			if dist>=border: continue
			var c:=_map.get_pixel(x,y)
			if wide:
				var ripple:=.071*sin((x+y*.6)/_scale)*cos((y*.5-x*.32)/_scale)+.048*sin((x-y*1.3)*2.1/_scale)
				c.a=maxf(c.a,1.-smoothstep(.55,1.10,dist/r+ripple))
			else:
				c.a=maxf(c.a,1.-smoothstep(.42*r,r,dist))
			_map.set_pixel(x,y,c)

func _strip(start:Vector2,finish:Vector2,r:float,offset:float,paved:bool):
	var dir:=start.direction_to(finish)
	var length:=start.distance_to(finish)
	var margin:=Vector2.ONE*(r+_scale)
	var a:=Vector2i((start.min(finish)-margin).floor().max(Vector2.ZERO))
	var b:=Vector2i((start.max(finish)+margin).ceil().min(Vector2.ONE*SIZE))
	for y in range(a.y,b.y):
		for x in range(a.x,b.x):
			var delta:=Vector2(x,y)-start
			var along:=clampf(delta.dot(dir),0.,length)
			var radial:=(delta-dir*along).length()
			if radial>r+_scale: continue
			var c:=_map.get_pixel(x,y)
			var strip:=1.-smoothstep(r-_scale*.61,r+_scale*.52,radial)
			c.b=maxf(c.b,1.-smoothstep(r-_scale*.19,r+_scale*.87,radial) if paved else strip)
			if paved:
				var station:=offset+along/_scale
				var stripe:=0.
				if fposmod(station,3.8)<1.76: stripe=1.-smoothstep(.07,.18,radial/_scale)
				if along>0. and along<length:
					stripe=maxf(stripe,.71*(1.-smoothstep(.045,.126,absf((radial-r)/_scale+.38))))
				if strip>c.r+.02: c.g=stripe
				elif strip>c.r-.01: c.g=maxf(stripe,c.g)
				c.r=maxf(c.r,strip)
			elif c.r==0. and r>_scale*.95:
				# Twin tracks follow the existing gravel centreline. Reuse
				# the paint channel only on ground without any asphalt.
				var rut:=1.-smoothstep(.047,.23,absf(radial-r*.53)/_scale)
				c.g=maxf(c.g,rut*strip)
			_map.set_pixel(x,y,c)

func _damage(roads:Array):
	# Eroded verges, broad patches and lost paint share one static map. Rain
	# follows this surface rather than an unrelated second strip of geometry.
	var rng:=RandomNumberGenerator.new()
	rng.seed=8209
	for road in roads:
		if road.surface!="asphalt": continue
		var a:=_pixel(road.points[0])
		var r:=float(road.width)*.5*_scale
		for p in road.points.slice(1):
			var b:=_pixel(p)
			var side:=a.direction_to(b).orthogonal()
			for j in ceili(2.4*a.distance_to(b)/_scale):
				var shift:=rng.randf_range(-.74,.74) if j%3==0 else (1. if j%2 else -1.)*rng.randf_range(.62,1.14)
				var center:=a.lerp(b,rng.randf())+r*side*shift
				var size:=rng.randf_range(.166,.68)*_scale
				if j%9==2: size*=1.93
				var missing:=rng.randf_range(.46,1.1)
				for y in range(maxi(0,floori(center.y-size)),mini(SIZE,ceili(center.y+size))):
					for x in range(maxi(0,floori(center.x-size)),mini(SIZE,ceili(center.x+size))):
						var value:=1.-smoothstep(.24*size,size,center.distance_to(Vector2(x,y)))
						if value<=0.: continue
						var c:=_map.get_pixel(x,y)
						c.g*=1.-value
						c.r*=1.-minf(1.,value*missing*rng.randf_range(.75,1.22))
						if j%4: c.b*=1.-value*.8
						_map.set_pixel(x,y,c)
			a=b

func set_paths(cells:Array,sites:Array=[]):
	if cells==_paths and sites==_sites: return
	_paths=cells.duplicate()
	_sites=sites.duplicate()
	var lanes:=Image.create_empty(PATH_SIZE,PATH_SIZE,false,Image.FORMAT_RG8)
	var scale:=_scale*PATH_SIZE/SIZE
	for cell in cells:
		var center:=Vector2(cell)*scale+Vector2.ONE*(PATH_SIZE*.5-.5)
		for y in range(maxi(0,int(center.y)-3),mini(PATH_SIZE,int(center.y)+5)):
			for x in range(maxi(0,int(center.x)-3),mini(PATH_SIZE,int(center.x)+5)):
				var p:=(Vector2(x,y)-center).abs()
				var d:=.74*maxf(p.x,p.y)+.26*p.length()
				var value:=1.-smoothstep(scale*.38,scale*.79,d)
				if value>lanes.get_pixel(x,y).r: lanes.set_pixel(x,y,Color(value,0,0))
	# An old road can be reused as a building site. The anchoring apron
	# suppresses painted lines and contaminated ground beneath foundations.
	for site in sites:
		var center:=Vector2(site.x,site.y)*scale+Vector2.ONE*(PATH_SIZE*.5-.5)
		var width:float=site.z/.61*.5
		var pad:=ceili((width+.91)*scale)
		for y in range(int(center.y)-pad,int(center.y)+pad+1):
			for x in range(int(center.x)-pad,int(center.x)+pad+1):
				var q:=(Vector2(x,y)-center).abs()/scale
				var p:=lanes.get_pixel(x,y)
				p.g=maxf(p.g,1.-smoothstep(width-.46,width+.7,maxf(q.x,q.y)))
				lanes.set_pixel(x,y,p)
	_lanes.update(lanes)
