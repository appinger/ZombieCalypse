extends RefCounted
## An interruption of the current shift. The regular job, station and
## outstanding cargo reservation still belong to the resident.
const RUNNING:=-1
var _rules:Dictionary
var _remaining:=PackedInt32Array()
var _origin:=PackedInt32Array()
var _sample_tick:=-1
var _positions:Array[Vector2i]=[]
var _danger_sq:int
var _clear_sq:int

static func valid(data:Dictionary)->bool:
	for key in ["danger_mm","clear_mm","clear_ticks","run_mm","carry_mm"]:
		var v=data.get(key)
		if not (v is int or v is float) or v!=floor(v) or v<1 or v>100000: return false
	return data.danger_mm<data.clear_mm and data.carry_mm<=data.run_mm and data.run_mm<=1000

func _init(cfg:Dictionary):
	_rules=cfg.evacuation
	_remaining.resize(cfg.people.size())
	_origin.resize(cfg.people.size())
	_danger_sq=int(_rules.danger_mm)*int(_rules.danger_mm)
	_clear_sq=int(_rules.clear_mm)*int(_rules.clear_mm)

func inside(i:int)->bool:
	return _remaining[i]>0

func _sample(c):
	if _sample_tick==c._tick: return
	_sample_tick=c._tick
	_positions.clear()
	for j in c.horde.living:
		_positions.append(c._enemy_pos(j))

func _near(point:Vector2i,radius_sq:int)->bool:
	for p in _positions:
		if (p-point).length_squared()<=radius_sq: return true
	return false

func shift(c,i:int)->bool:
	# Guards and people still clearing a building footprint never enter this
	# phase. Sleeping residents are already indoors.
	if c.resting[i]>0: return false
	_sample(c)
	var here:=Vector2i(c._x[i],c._z[i])
	if not _remaining[i]:
		if not _near(here,_danger_sq): return false
		_origin[i]=c._next[i]
		_remaining[i]=RUNNING
		c.resting[i]=0
		if not c._amount[i]: c._release(i)
	if inside(i):
		# Do not send people straight back to an occupied work site or
		# through an attack on the far side of the tent.
		var unsafe:=_near(here,_clear_sq) or _near(c._grid.point(_origin[i])*c.MM,_clear_sq)
		if not unsafe:
			for p in _positions:
				if (c.horde.incursions.wall(p,0)-p).length_squared()<=_clear_sq:
					unsafe=true
					break
		_remaining[i]=int(_rules.clear_ticks) if unsafe else _remaining[i]-1
		if not _remaining[i]: _origin[i]=0
		return true
	# Finish walking back along a fishing pier before taking the shared
	# reverse field to the real entrance. Never replace a delivery goal.
	if c.pier_back[i]>0: return false
	var door:Vector2i=c._entrance(c._sites[0])
	var pace:=int(_rules.carry_mm if c._amount[i] else _rules.run_mm)
	c._move(i,c._grid.index(door),pace)
	if Vector2i(c._x[i],c._z[i])==door*c.MM:
		_remaining[i]=int(_rules.clear_ticks)
		c._moving[i]=0
	return true

func describe(row:Dictionary):
	if not _remaining[row.id]: return
	var safe:=inside(row.id)
	row.state="sheltered" if safe else "fleeing"
	row.activity="Im Lagerzelt in Sicherheit" if safe else "Flieht zum Lagerzelt"
	row.working=false
	row.progress=0.

func save(c)->Dictionary:
	return {"rules":c._cfg.evacuation_digest,"remaining":_remaining.duplicate(),"origin":_origin.duplicate()}

func restore(c,data)->bool:
	if not data is Dictionary or data.size()!=3 or data.get("rules")!=c._cfg.evacuation_digest: return false
	for key in ["remaining","origin"]:
		if not data.get(key) is PackedInt32Array or data[key].size()!=_remaining.size(): return false
	var door:Vector2i=c._entrance(c._sites[0])
	for i in _remaining.size():
		var timer:int=data.remaining[i]
		var cell:int=data.origin[i]
		if not timer:
			if cell: return false
			continue
		if timer<RUNNING or timer>_rules.clear_ticks or i>=c._x.size() or c._guards.has(i): return false
		if c.resting[i] or c._mode[i] not in [c.IDLE,c.CARRY]: return false
		# A construction order may have covered the old cell during flight.
		if cell<=0 or not c._inside(c._grid.point(cell)): return false
		if timer>0 and (c._next[i]!=c._grid.index(door) or Vector2i(c._x[i],c._z[i])!=door*c.MM or c._moving[i] or c.pier_back[i] or c.horde.incursions.down(i)): return false
	_remaining=data.remaining.duplicate()
	_origin=data.origin.duplicate()
	return true
