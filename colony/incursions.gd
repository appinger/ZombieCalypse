extends RefCounted
## V8. A rising risk draws existing patrols out of the valley one by one.
## Their IDs, movement reservations and fighting phases still belong to Horde.
const MM:=1000
const Evacuation=preload("res://colony/evacuation.gd")
var refuge:Evacuation
const COLUMNS:=["marching","injury","heal_at","damage","repair_at"]
var rules:Dictionary
var charge:=0
var cursor:=0
var marching:=PackedByteArray()
var injury:=PackedInt32Array()
var heal_at:=PackedInt32Array()
var damage:=PackedInt32Array()
var repair_at:=PackedInt32Array()
# Derived footprint edges in millimetres. Even-width sites are asymmetric.
var _low:Array[Vector2i]=[]
var _high:Array[Vector2i]=[]

static func valid(data:Dictionary)->bool:
	for key in ["interval_ticks","approach_mm","worker_hp","rest_ticks","site_hp","repair_ticks"]:
		var v=data.get(key)
		if not (v is int or v is float) or v!=floor(v) or v<1 or v>1000000: return false
	if data.approach_mm>MM or not data.get("risk_percent") is Array or data.risk_percent.is_empty(): return false
	var last:=0
	for value in data.risk_percent:
		if not (value is int or value is float) or value!=floor(value) or value<=last or value>=100: return false
		last=int(value)
	return true

func _init(cfg:Dictionary):
	rules=cfg.incursions
	refuge=Evacuation.new(cfg)
	marching.resize(cfg.forest_paths.size())
	injury.resize(cfg.people.size())
	heal_at.resize(cfg.people.size())

func register(c):
	while _low.size()<c._sites.size():
		var site:Dictionary=c._sites[_low.size()]
		_low.append((site.pos+c._low(site.kind))*MM-Vector2i.ONE*(MM/2))
		_high.append((site.pos+c._footprint(site.kind))*MM+Vector2i.ONE*(MM/2))
		damage.append(0)
		repair_at.append(0)

func level(points:int,weight:int)->int:
	var result:=0
	for threshold in rules.risk_percent:
		if points*100<(points+weight)*int(threshold): break
		result+=1
	return result

func is_marching(j:int)->bool:
	return j<marching.size() and marching[j]!=0

func step(c):
	if c.airmail: c.airmail.draw_patrols(c,self)
	for i in c._x.size():
		if heal_at[i] and heal_at[i]<=c._tick:
			heal_at[i]=0
			injury[i]=0
	for k in damage.size():
		if repair_at[k] and repair_at[k]<=c._tick:
			repair_at[k]=0
			damage[k]=0
	# The forecast and the random raid generator are independent. In
	# particular, opening the build menu must never advance this clock.
	var tier:=level(c.expeditions.last_points,int(c.attention.rules.weight))
	if tier==0:
		charge=0
		return
	if marching.count(1)>=tier: return
	charge=mini(int(rules.interval_ticks),charge+tier)
	if charge<int(rules.interval_ticks): return
	if call_patrol(c):
		charge=0
		if not c._night() and c._message_tick!=c._tick: c._notice("Ein Streuner zieht aus dem Umland zur Siedlung.")

func call_patrol(c)->bool:
	var h=c.horde
	for offset in marching.size():
		var j:=(cursor+offset)%marching.size()
		if not c._foes[j].hp or h.next[j]>=0: continue
		var p:Vector2i=c._patrol_pos(j)
		var cell:Vector2i=h._cell(c,p)
		if h._occupied(c._grid.index(cell)) or not c._grid.reachable(cell,c._entrance(c._sites[0])): continue
		h.activate(c,j,p,cell)
		marching[j]=1
		cursor=(j+1)%marching.size()
		return true
	return false

func down(i:int)->bool:
	return injury[i]>=int(rules.worker_hp)

func exposed(c,i:int)->bool:
	if c._guards.has(i): return c._guards[i].hp>0 and not c._guards[i].climb
	return not down(i) and not refuge.inside(i) and c.resting[i]<=0 and not c._clearing_site.has(i)

func closed(c,k:int)->bool:
	return damage[k]>=int(rules.site_hp)*int(c._sites[k].level)

func wall(p:Vector2i,k:int)->Vector2i:
	return p.clamp(_low[k],_high[k])

# Compare the actual facade with the nearest visible person. The accessible
# ring surrounding each building is guaranteed connected by _test_area.
# People win an exact tie, then the lower stable ID wins.
func closest_site(c,p:Vector2i,person:int)->int:
	var best:=-1
	var distance:=9223372036854775807
	if person>=0: distance=(Vector2i(c._x[person],c._z[person])-p).length_squared()
	for k in damage.size():
		var d:=(wall(p,k)-p).length_squared()
		if d>=distance or (damage[k] and closed(c,k)): continue
		best=k
		distance=d
	return best

func approach(c,p:Vector2i,k:int)->int:
	var cell:Vector2i=c.horde._cell(c,p)
	var half:=Vector2i.ONE*(MM/2)
	var low:=(_low[k]-half)/MM
	var high:=(_high[k]+half)/MM
	return c._grid.index(cell.clamp(low,high))

func hit_worker(c,i:int,amount:int):
	injury[i]=mini(int(rules.worker_hp),injury[i]+amount)
	heal_at[i]=c._tick+int(rules.rest_ticks)
	if down(i):
		c._moving[i]=0
		c._notice("%s ist verletzt und muss sich erholen."%c._cfg.people[i].name)

func hit_site(c,k:int,amount:int):
	if k==0:
		c.integrity=maxi(0,c.integrity-amount)
		return
	damage[k]=mini(int(rules.site_hp)*int(c._sites[k].level),damage[k]+amount)
	repair_at[k]=c._tick+int(rules.repair_ticks)
	if closed(c,k): c._notice("%s beschädigt · Reparatur läuft."%c._types[c._sites[k].kind].name)

func decorate(c,s:Dictionary):
	s.risk.marching=0
	s.risk.march_level=level(s.risk.points,s.risk.weight)
	s.risk.march_threshold=int(rules.risk_percent[0])
	for i in marching.size():
		if marching[i] and s.zombies[i].detected:
			s.zombies[i].marching=true
			s.risk.marching+=1
	for row in s.people:
		var i:int=row.id
		if not injury[i]: continue
		row.injury=injury[i]
		row.health=int(rules.worker_hp)-injury[i]
		if down(i):
			row.state="injured"
			row.working=false
			row.activity="Erholt sich · %d s"%ceili((heal_at[i]-c._tick)/20.)
	for row in s.buildings:
		var k:int=row.id
		if not damage[k]: continue
		row.damage=damage[k]
		row.max_hp=int(rules.site_hp)*row.level
		if closed(c,k):
			row.repair_seconds=ceili((repair_at[k]-c._tick)/20.)
			row.status="Beschädigt"
			row.running=false

func save(c)->Dictionary:
	var data:={"rules":c._cfg.incursions_digest,"charge":charge,"cursor":cursor}
	data.refuge=refuge.save(c)
	for key in COLUMNS: data[key]=get(key).duplicate()
	return data

func restore(c,data)->bool:
	if not data is Dictionary or data.get("rules")!=c._cfg.incursions_digest: return false
	if data.size()!=COLUMNS.size()+3+int(data.has("refuge")): return false
	if not data.get("cursor") is int or data.cursor<0 or data.cursor>=marching.size(): return false
	if not data.get("charge") is int or data.charge<0 or data.charge>rules.interval_ticks: return false
	for key in COLUMNS:
		if typeof(data.get(key))!=typeof(get(key)) or data[key].size()!=get(key).size(): return false
		set(key,data[key].duplicate())
	charge=data.charge
	cursor=data.cursor
	for j in marching.size():
		if marching[j]>1 or (marching[j] and (c.horde.next[j]<0 or not c._foes[j].hp)): return false
	for i in injury.size():
		if injury[i]<0 or injury[i]>rules.worker_hp or (injury[i]==0)!=(heal_at[i]==0): return false
		if injury[i] and (i>=c._x.size() or c._guards.has(i) or heal_at[i]<c._tick or heal_at[i]>c._tick+rules.rest_ticks): return false
	for k in damage.size():
		if damage[k]<0 or damage[k]>rules.site_hp*c._sites[k].level or (damage[k]==0)!=(repair_at[k]==0): return false
		if damage[k] and (not k or repair_at[k]<c._tick or repair_at[k]>c._tick+rules.repair_ticks): return false
	# Pre-evacuation V8 checkpoints have no interrupted journeys.
	if data.has("refuge") and not refuge.restore(c,data.refuge): return false
	return true
