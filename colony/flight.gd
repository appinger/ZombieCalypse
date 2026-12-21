extends RefCounted
## Analytic fixed-tick arcs in millimetres. Rendering samples the same curve.
## Swept target tests use integer dot products, even on a missed frame.
const MM:=1000
var active:Array=[]

static func point(shot:Dictionary,t:int,gravity:int)->Vector3i:
	var d:Vector3i=shot.end-shot.origin
	var n:int=shot.duration
	var p:Vector3i=shot.origin+Vector3i(d.x*t/n,d.y*t/n,d.z*t/n)
	p.y+=gravity*t*(n-t)/2
	return p

func _path(c,p:Vector2i,height:int,j:int,gear:int)->Dictionary:
	var dest:Vector2i=c._enemy_pos(j)
	var diff:=dest-p
	var travel:=int([c.rules.shot_mm,c.rules.bolt_mm,c.rules.pulse_mm][gear])
	var ticks:=1
	while ticks*ticks*travel*travel<diff.length_squared(): ticks+=1
	return {"origin":Vector3i(p.x,height,p.y),"end":Vector3i(dest.x,int(c.horde.spec(j).height)*2/3,dest.y),
		"duration":ticks,"start":c._tick,"gear":gear,"target":j}

func _blocked(c,p:Vector3i)->bool:
	for site in c._sites:
		var spec:Dictionary=c._types[site.kind]
		if p.y>=int(c.rules.cover_height[site.kind]) or not site.ready: continue
		if absi(site.pos.x*MM-p.x)*2<spec.w*MM and absi(site.pos.y*MM-p.z)*2<spec.d*MM: return true
	return false

func clear(c,p:Vector2i,height:int,j:int,gear:int)->bool:
	var shot:=_path(c,p,height,j,gear)
	for t in range(1,shot.duration):
		if _blocked(c,point(shot,t,int(c.rules.gravity_mm))): return false
	return true

func launch(c,i:int,j:int,p:Vector2i,height:int,gear:int,power:int):
	var shot:=_path(c,p,height,j,gear)
	shot.shooter=i
	shot.power=power
	active.append(shot)
	c._event(["bow","bolt","pulse"][gear],p)

func reserved(j:int)->int:
	var total:=0
	for shot in active:
		if shot.target==j: total+=int(shot.power)
	return total

func advance(c):
	for k in range(active.size()-1,-1,-1):
		var shot:Dictionary=active[k]
		var age:int=c._tick-shot.start
		if age<=0: continue
		var a:=point(shot,age-1,int(c.rules.gravity_mm))
		var b:=point(shot,age,int(c.rules.gravity_mm))
		if _blocked(c,b):
			c._event("thud",Vector2i(b.x,b.z))
			active.remove_at(k)
			continue
		var d:=Vector2i(b.x-a.x,b.z-a.z)
		var length_sq:=maxi(1,d.length_squared())
		var first:=length_sq+1
		var hit:=-1
		for j in c.horde.living:
			var rel:Vector2i=c._enemy_pos(j)-Vector2i(a.x,a.z)
			var u:=clampi(rel.x*d.x+rel.y*d.y,0,length_sq)
			if u>=first: continue
			var stats:Dictionary=c.horde.spec(j)
			var nearest:=Vector2i(d.x*u/length_sq,d.y*u/length_sq)
			if (rel-nearest).length_squared()>int(stats.radius)*int(stats.radius): continue
			if a.y+(b.y-a.y)*u/length_sq>stats.height: continue
			hit=j
			first=u
		if hit>=0:
			c._strike(hit,shot.shooter,shot.power)
			c.horde.hit(c,hit)
			c._event("thud" if c._foes[hit].hp else "fall",c._enemy_pos(hit))
		if hit>=0 or age>=shot.duration: active.remove_at(k)

func restore(c,rows)->bool:
	if not rows is Array or rows.size()>32: return false
	for row in rows:
		if not row is Dictionary or not row.get("origin") is Vector3i or not row.get("end") is Vector3i: return false
		for key in ["duration","start","shooter","gear","target","power"]:
			if not row.get(key) is int: return false
		if row.duration<1 or row.duration>128 or row.start<0 or row.start>=c._tick or c._tick-row.start>row.duration: return false
		if not c._guards.has(row.shooter) or row.target<0 or row.target>=c._foes.size() or row.gear not in [0,1,2]: return false
		if row.power!=[1,int(c._b.bolt_power),int(c.rules.cell_power)][row.gear]: return false
		for p in [row.origin,row.end]:
			if p.y<0 or p.y>10000 or p.x<c._map.min_x*MM or p.x>c._map.max_x*MM or p.z<c._map.min_z*MM or p.z>c._map.max_z*MM: return false
	active=rows.duplicate(true)
	return true
