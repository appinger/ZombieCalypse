extends RefCounted
## The preview is a pure quote. The actual command is quoted again at its
## sequence position, so simultaneous work orders cannot spend wood twice.
const Grid = preload("res://colony/grid.gd")
const MM := Grid.MM
const KINDS := ["fence", "gate", "palisade"]

var rules: Dictionary
var _tiles := {}
var _gates := {}
var _undo := {}
var _redo := {}
var _approach
var _buildings := -1
var _start_ticks:=0
var _piece_ticks:=0
var _roads:={}

func setup(c) -> bool:
	if not c._cfg.get("barriers") is Dictionary: return false
	rules = c._cfg.barriers.duplicate(true)
	for kind in KINDS:
		if not c._numbers(rules.get(kind),["wood","hp"]) or not rules[kind].get("name") is String: return false
		for k in ["wood","hp"]: rules[kind][k] = int(rules[kind][k])
	if not c._numbers(rules,["gate_ticks","hold_ticks","sensor_mm","repair_wood","repair_period"]): return false
	for k in ["gate_ticks","hold_ticks","sensor_mm","repair_wood","repair_period"]: rules[k]=int(rules[k])
	if rules.hold_ticks<=rules.gate_ticks or rules.palisade.wood<=rules.fence.wood: return false
	_tiles.clear()
	_gates.clear()
	_undo.clear()
	_redo.clear()
	_buildings = -1
	_approach = null
	_start_ticks=0
	_piece_ticks=0
	_roads.clear()
	if c._cfg.has("progression"):
		if not c._numbers(c._cfg.progression,["barrier_start_ticks","barrier_piece_ticks"]): return false
		_start_ticks=int(c._cfg.progression.barrier_start_ticks)
		_piece_ticks=int(c._cfg.progression.barrier_piece_ticks)
		# A presentation hint only. The actual command must explicitly name
		# the chosen gate cell and is validated independently on the tick.
		for road in c._cfg.valley.get("roads",[]):
			var last:Variant=null
			for point in road.points:
				var cell:=Vector2i(roundi(point[0]),roundi(point[1]))
				if not _inside(cell,c._map): continue
				if last!=null:
					var d:Vector2i=cell-last
					var n:=maxi(absi(d.x),absi(d.y))
					for j in n:
						_roads[last+Vector2i(roundi(float(d.x*j)/n),roundi(float(d.y*j)/n))]=true
				_roads[cell]=true
				last=cell
	return true

func count() -> int:
	return _tiles.size()

func finished_count(tick:int)->int:
	if not _start_ticks: return count()
	var finished:=0
	for tile in _tiles.values():
		if tile.ready_at<=tick: finished+=1
	return finished

func accepts(cmd: Dictionary) -> bool:
	if cmd.get("type") in ["unfence","refence"]: return cmd.size()==1
	if cmd.get("type")!="barrier" or cmd.get("kind") not in KINDS or not cmd.get("a") is Vector2i or not cmd.get("b") is Vector2i or not cmd.get("flip") is bool: return false
	return cmd.size()==5 or (_start_ticks>0 and cmd.size()==6 and cmd.kind!="gate" and cmd.get("gate") is Vector2i)

func paint(grid):
	for p in _tiles:
		if _tiles[p].kind!="gate": grid.block(p,Vector2i.ZERO)

func _inside(p:Vector2i,limits:Dictionary) -> bool:
	return p.x>limits.min_x and p.x<limits.max_x and p.y>limits.min_z and p.y<limits.max_z

func _overlaps(c,kind:String,at:Vector2i,p:Vector2i) -> bool:
	var a:Vector2i=at+c._low(kind)-Vector2i.ONE
	var b:Vector2i=at+c._footprint(kind)+Vector2i.ONE
	return p.x>=a.x and p.x<=b.x and p.y>=a.y and p.y<=b.y

func conflicts(c,kind:String,at:Vector2i) -> bool:
	for p in _tiles:
		if _overlaps(c,kind,at,p): return true
	return false

func _structural(c,p:Vector2i) -> String:
	if not _inside(p,c._map): return "Kartenrand freihalten"
	if not c._grid.open(p): return "Gelände belegt"
	for site in c._sites:
		if _overlaps(c,site.kind,site.pos,p): return "Weg am Gebäude freihalten"
	for source in c._nodes:
		if p==source.pos+Vector2i(0,int(c._map.source_radius)+1): return "Sammelplatz freihalten"
	for cache in c.rules.caches:
		if p==c._point(cache.point)+Vector2i(0,2): return "Fundort freihalten"
	for gate in c.rules.gates:
		if p==c._point(gate): return "Talzugang freihalten"
	for path in c._cfg.forest_paths:
		var a:Vector2i=c._point(path[0])
		var b:Vector2i=c._point(path[1])
		if p.x>=mini(a.x,b.x) and p.x<=maxi(a.x,b.x) and p.y>=mini(a.y,b.y) and p.y<=maxi(a.y,b.y):
			return "Streifgebiet freihalten"
	return ""

# Protect both endpoints and the two corner cells for the full duration of a
# committed diagonal step. Testing only the nearest cell fails at its midpoint.
func _crossing(p:Vector2i,to:Vector2i,x:int,z:int) -> bool:
	var dx:=p.x-to.x
	var dz:=p.y-to.y
	return (dx==0 or dx==signi(x-to.x*MM)) and (dz==0 or dz==signi(z-to.y*MM))

func _occupied(c,p:Vector2i) -> bool:
	if c.deliveries and c.deliveries.occupied(p): return true
	for i in c._x.size():
		if _crossing(p,c._grid.point(c._next[i]),c._x[i],c._z[i]): return true
	for j in c.horde.living:
		if c.horde.next[j]>=0 and _crossing(p,c._grid.point(c.horde.next[j]),c.horde.x[j],c.horde.z[j]): return true
	return false

func _active_goal(c,i:int) -> bool:
	return c._mode[i]!=c.IDLE or c.resting[i]<0 or (c._guards.has(i) and (c._guards[i].moving or c._guards[i].tower>=0))

# One reverse search from the camp covers all critical destinations. Temporary
# previews never populate route fields in the authoritative civilian grid.
func _connected(c,grid) -> bool:
	var hub:Vector2i=c._entrance(c._sites[0])
	for site in c._sites:
		if not grid.reachable(c._entrance(site),hub): return false
	for source in c._nodes:
		if not grid.reachable(source.pos+Vector2i(0,int(c._map.source_radius)+1),hub): return false
	for cache in c.rules.caches:
		if not grid.reachable(c._point(cache.point)+Vector2i(0,2),hub): return false
	for i in c._next.size():
		if not grid.reachable(grid.point(c._next[i]),hub): return false
		if _active_goal(c,i):
			if not grid.reachable(grid.point(c._goal[i]),hub): return false
	for entrance in c.rules.gates:
		if not grid.reachable(c._point(entrance),hub): return false
	return true

func _check_prefix(c,segments:Array,limit:int) -> bool:
	var grid=Grid.new(c._map)
	grid._solid=c._grid._solid.duplicate()
	# Any legal diagonal can be replaced by two cardinal steps. If all open
	# neighbours still form one run around the removed cell, all paths through
	# it can therefore go round it instead. Only ambiguous cuts need a flood.
	var w:int=grid._width
	var ring:=[1,w+1,w,w-1,-1,-w-1,-w,1-w]
	var possible_cut:=false
	for i in limit:
		if segments[i].kind=="gate" and segments[i].action=="replace":
			grid._solid[grid.index(segments[i].pos)]=0
	for i in limit:
		if segments[i].action!="place" or segments[i].kind=="gate": continue
		var cell:int=grid.index(segments[i].pos)
		if not possible_cut:
			var previous:int=grid._solid[cell+ring[-1]]
			var transitions:=0
			for offset in ring:
				var current:int=grid._solid[cell+offset]
				if current!=previous: transitions+=1
				previous=current
			possible_cut=transitions>2
		grid._solid[cell]=1
	return not possible_cut or _connected(c,grid)

func _line(a:Vector2i,b:Vector2i,flip:bool) -> Array:
	var result:=[a]
	var elbow:=Vector2i(a.x,b.y) if flip else Vector2i(b.x,a.y)
	for corner in [elbow,b]:
		while a!=corner:
			a+=(corner-a).sign()
			result.append(a)
	return result

func _quote_point(c,p:Vector2i,kind:String) -> Dictionary:
	var piece:={"pos":p,"kind":kind,"action":"place","wood":int(rules[kind].wood),"error":"","status":"good"}
	if _tiles.has(p):
		var old:Dictionary=_tiles[p]
		if kind==old.kind and old.hp<rules[old.kind].hp:
			piece.action="repair"
			piece.wood=rules.repair_wood
		elif kind=="gate" and old.kind!="gate":
			piece.action="replace"
		elif kind=="palisade" and old.kind=="fence":
			piece.action="replace"
			piece.wood-=int(rules.fence.wood)
		else:
			piece.action="keep"
			piece.wood=0
			piece.status="keep"
		return piece
	piece.error=_structural(c,p)
	if piece.error=="" and _occupied(c,p): piece.error="Feld gerade besetzt"
	if piece.error=="" and kind!="gate":
		var cell:int=c._grid.index(p)
		for i in c._goal.size():
			if cell==c._goal[i] and _active_goal(c,i):
				piece.error="Wegziel freihalten"
				break
	return piece

func preview(c,cmd:Dictionary) -> Dictionary:
	var result:={"label":"Ungültiger Bauzug","ok":false,"segments":[],"wood":0,"count":0}
	if _start_ticks:
		result.merge({"available":c._wood,"total":0,"missing":0,"suggestion":null})
	if not accepts(cmd) or cmd.type!="barrier": return result
	var kind:String=cmd.kind
	if c.has_method("barrier_lock"):
		var lock:String=c.barrier_lock(kind)
		if not lock.is_empty():
			result.label=lock
			return result
	var a:Vector2i=cmd.b if kind=="gate" else cmd.a
	var b:Vector2i=cmd.b
	if not _inside(a,c._map):
		result.label="Kartenrand freihalten"
		return result
	# Clip the far end before interpolating to bound work for malformed orders.
	b.x=clampi(b.x,c._map.min_x,c._map.max_x)
	b.y=clampi(b.y,c._map.min_z,c._map.max_z)
	var error:=""
	if kind=="palisade" and not c.discovery.has("B1"): error="Zuerst Holzrahmen erforschen"
	var segments:Array=result.segments
	var total:=0
	var limit:=0
	var solids:=0
	for p in _line(a,b,cmd.flip):
		var piece:=_quote_point(c,p,"gate" if cmd.get("gate")==p else kind)
		segments.append(piece)
		total+=int(piece.wood)
		if error.is_empty():
			if piece.error!="": error=piece.error
			elif total>c._wood: error="Holz fehlt"
		if error.is_empty():
			limit+=1
			if piece.action=="place" and piece.kind!="gate": solids+=1
	# The connected prefix is monotone. Use a single test for normal strokes,
	# and binary search only when a stroke actually cuts an access route.
	if solids>0 and not _check_prefix(c,segments,limit):
		var lo:=0
		var hi:=limit
		while hi-lo>1:
			var mid:=(lo+hi)/2
			if _check_prefix(c,segments,mid): lo=mid
			else: hi=mid
		limit=lo
		error="Letzter Durchgang · T für Tor"
	for k in segments.size():
		var piece:Dictionary=segments[k]
		if piece.action=="keep": continue
		if k>=limit:
			piece.status="short" if error=="Holz fehlt" else "blocked"
			continue
		result.wood+=piece.wood
		result.count+=1
	result.ok=result.count>0
	result.label="%s · %d bauen · %d Holz"%[rules[kind].name,result.count,result.wood]
	if _start_ticks:
		result.total=total
		result.missing=maxi(0,total-c._wood)
		result.label="%s · %d/%d Holz"%[rules[kind].name,total,c._wood]
		if kind!="gate":
			# The last through-route takes priority over an optional road.
			var offer:Variant=null
			if error=="Letzter Durchgang · T für Tor": offer=segments[limit]
			for part in segments:
				if cmd.get("gate")==part.pos:
					offer=part
					break
				if offer!=null or part.action=="keep" or not part.error.is_empty(): continue
				if _roads.has(part.pos) or (c._route_grid==c._grid and c._routes.has(part.pos)):
					offer=part
			if offer!=null:
				result.suggestion=offer.pos
				offer.suggested=true
				if offer.kind=="gate": result.label+=" · Tor eingeplant"
				elif error!="Letzter Durchgang · T für Tor": result.label+=" · T für Tor"
	if error=="Holz fehlt": error="%d Holz fehlen"%maxi(0,total-c._wood)
	if not error.is_empty():
		result.label+=" · "+error
	elif not result.ok:
		result.label="Bereits vorhanden"
	elif segments.size()==1 and segments[0].action=="repair":
		result.label="Reparieren · %d Holz"%result.wood
	return result

func _new_tile(kind:String,tick:int) -> Dictionary:
	var tile:={"kind":kind,"hp":int(rules[kind].hp),"born":tick,"hurt":-1,"opened":-1,"until":-1}
	if _start_ticks: tile.ready_at=tick
	return tile

func _rebuild(c):
	c._grid=c._fresh_grid()
	paint(c._grid)

func apply(c,cmd:Dictionary):
	if not accepts(cmd): return
	if cmd.type=="unfence":
		_cancel(c)
		return
	var redo:bool=cmd.type=="refence"
	if redo:
		if _redo.is_empty():
			c._notice("Kein Bauzug zum Wiederholen.")
			return
		cmd=_redo.command
	var quote:=preview(c,cmd)
	if not quote.ok:
		c._notice(quote.label)
		return
	var placed:=[]
	var fresh:=true
	for piece in quote.segments:
		if piece.status!="good": continue
		placed.append(piece.pos)
		if piece.action!="place": fresh=false
	if redo and (not fresh or placed!=_redo.positions):
		c._notice("Für den früheren Bauzug fehlen Holz oder Platz.")
		return
	c._wood-=int(quote.wood)
	var next_ready:int=c._tick+_start_ticks
	for piece in quote.segments:
		if piece.status!="good": continue
		if piece.action=="repair": c.discovery.repaired()
		var tile:=_new_tile(piece.kind,c._tick)
		# Reserve the whole paid footprint atomically. Individual sections are
		# completed in stroke order. A repair or refit is a finished action.
		if _start_ticks and piece.action=="place":
			tile.ready_at=next_ready
			next_ready+=_piece_ticks
		_tiles[piece.pos]=tile
		if piece.kind=="gate": _gates[piece.pos]=true
	_redo={}
	_undo={}
	if fresh:
		var request:=cmd.duplicate(true)
		# End exactly where the paid prefix stopped, even if stock rises later.
		request.b=placed.back()
		if not placed.has(request.get("gate")): request.erase("gate")
		if cmd.kind=="gate": request.a=request.b
		_undo={"command":request,"positions":placed}
	_rebuild(c)
	c._event("build",placed.front()*MM)
	c._notice("%s · %d Abschnitte · %d Holz verbaut"%[rules[cmd.kind].name,placed.size(),quote.wood])

func history_preview(c,redo:bool)->Dictionary:
	var result:={"ok":false,"count":0,"wood":0,"finished":0,"segments":[],
		"label":"Kein Bauzug zum Wiederholen." if redo else "Kein unbeschädigter Bauzug zum Zurücknehmen."}
	if redo:
		if _redo.is_empty(): return result
		var quote:=preview(c,_redo.command)
		var placed:=[]
		for part in quote.segments:
			if part.status=="good" and part.action=="place": placed.append(part.pos)
		result.segments=quote.segments
		result.count=quote.count
		result.wood=quote.wood
		result.ok=quote.ok and placed==_redo.positions and placed.size()==quote.count
		result.label="%d erneut · %d Holz"%[result.count,result.wood] if result.ok else "Für den früheren Bauzug fehlen Holz oder Platz."
		return result
	if _undo.is_empty(): return result
	for p in _undo.positions:
		var tile:Dictionary=_tiles[p]
		var done:bool=_start_ticks and tile.ready_at<=c._tick
		result.segments.append({"pos":p,"kind":tile.kind,"status":"keep" if done else "undo"})
		if done:
			result.finished+=1
		else:
			result.count+=1
			result.wood+=int(rules[tile.kind].wood)
	if result.count==0:
		result.label="Bauzug abgeschlossen"
		return result
	var inbound:=0
	for i in c._x.size():
		if c._task[i]==c.WOOD: inbound+=c._amount[i]
	result.ok=c._wood+inbound+result.wood<=c._cap
	result.label="%d fertig · %d zurück · %d Holz"%[result.finished,result.count,result.wood]
	if not result.ok: result.label="Für die Rückgabe von %d Holz fehlt Lagerplatz."%result.wood
	return result

func _cancel(c):
	if _undo.is_empty():
		c._notice("Kein unbeschädigter Bauzug zum Zurücknehmen.")
		return
	var quote:=history_preview(c,false)
	if not quote.ok:
		c._notice(quote.label)
		return
	var refund:int=quote.wood
	var released:=[]
	for segment in quote.segments:
		if segment.status!="undo": continue
		var p:Vector2i=segment.pos
		released.append(p)
		_tiles.erase(p)
		_gates.erase(p)
	_redo=_undo
	if _start_ticks:
		_redo.positions=released
		_redo.command.a=released.front()
		if not released.has(_redo.command.get("gate")): _redo.command.erase("gate")
	_undo={}
	c._wood+=refund
	_rebuild(c)
	c._notice("Bauzug zurückgenommen · %d Holz zurück."%refund)

func _open(c,tile:Dictionary,p:Vector2i):
	if c._tick>=tile.until:
		tile.opened=c._tick
		c._event("gate",p*MM)
	tile.until=c._tick+int(rules.hold_ticks)

func _passable(tile:Dictionary,tick:int) -> bool:
	if tile.kind=="gate" and tile.get("ready_at",0)>tick: return true
	return tile.kind=="gate" and tick<tile.until and tick-tile.opened>=rules.gate_ticks

func wait_at_gate(c,i:int,goal:int) -> bool:
	if _gates.is_empty(): return false
	var cell:int=c._next[i]
	if Vector2i(c._x[i],c._z[i])==c._grid.point(cell)*MM and cell!=goal:
		cell=c._grid.next_cell(cell,goal)
	if cell<0: return false
	var p:Vector2i=c._grid.point(cell)
	if not _gates.has(p): return false
	var tile:Dictionary=_tiles[p]
	_open(c,tile,p)
	return not _passable(tile,c._tick) and not c.discovery.has("B2")

func step(c):
	if _tiles.is_empty(): return
	var automatic:bool=c.discovery.has("B2")
	for p in _gates:
		var tile:Dictionary=_tiles[p]
		if automatic:
			for i in c._next.size():
				var dx:int=c._x[i]-p.x*MM
				var dz:int=c._z[i]-p.y*MM
				if dx*dx+dz*dz<=int(rules.sensor_mm)*int(rules.sensor_mm):
					_open(c,tile,p)
					break
		# Keep the aperture clear while a body is crossing.
		if tile.until==c._tick and _occupied(c,p): tile.until+=1
	if c._tick%int(rules.repair_period)!=0 or not c.discovery.has("B5"): return
	if c._wood<c.rules.wood_reserve+rules.repair_wood: return
	var repair:Dictionary={}
	for p in _tiles:
		var tile:Dictionary=_tiles[p]
		if tile.hurt==-1: continue
		if repair.is_empty() or tile.hurt<repair.hurt: repair=tile
	if not repair.is_empty():
		c._wood-=int(rules.repair_wood)
		repair.hp=int(rules[repair.kind].hp)
		repair.hurt=-1

# Routes for the horde ignore destructible fences. A closed crossing is a
# temporary obstacle, never a permanent no-path. A nearby opening takes
# precedence over hitting timber. Normal movement remains on the shared field.
func enemy_step(c,j:int,origin:int,dest:int) -> int:
	if _tiles.is_empty(): return c._grid.next_cell(origin,dest)
	if _buildings!=c._sites.size():
		_approach=c._fresh_grid()
		_buildings=c._sites.size()
	var target:int=_approach.next_cell(origin,dest)
	if target<0 or origin==target: return target
	var a:Vector2i=_approach.point(origin)
	var b:Vector2i=_approach.point(target)
	var hits:=[b]
	if a.x!=b.x and a.y!=b.y: hits=[Vector2i(a.x,b.y),Vector2i(b.x,a.y),b]
	for p in hits:
		if not _tiles.has(p) or _passable(_tiles[p],c._tick): continue
		var other:int=c._grid.next_cell(origin,dest)
		if other>=0 and other!=origin and other!=target:
			var q:Vector2i=c._grid.point(other)
			if _gates.has(q) and _passable(_tiles[q],c._tick): return other
		_hit(c,j,p,a)
		return -1
	return target

func _hit(c,j:int,p:Vector2i,a:Vector2i):
	var foe:Dictionary=c._foes[j]
	c.horde.dx[j]=p.x-a.x
	c.horde.dz[j]=p.y-a.y
	if c._tick<foe.attack: return
	var stats:Dictionary=c.horde.spec(j)
	foe.attack=c._tick+int(stats.delay)
	if not _undo.is_empty() and _undo.positions.has(p): _undo={}
	var tile:Dictionary=_tiles[p]
	tile.hp-=int(stats.damage)
	tile.hurt=c._tick
	c._event("breach",p*MM)
	if tile.hp>0: return
	_tiles.erase(p)
	_gates.erase(p)
	_rebuild(c)
	c._notice("Durchbruch · %s zerstört!"%rules[tile.kind].name)

func snapshot(c) -> Array:
	var output:=[]
	for p in _tiles:
		var row:Dictionary=_tiles[p].duplicate()
		row.pos=p
		row.max_hp=rules[row.kind].hp
		if _start_ticks: row.pending=row.ready_at>c._tick
		row.open=_passable(row,c._tick)
		row.lift=0.0
		if row.opened>=0:
			row.lift=clampf(float(mini(c._tick-row.opened,row.until-c._tick+int(rules.gate_ticks)))/int(rules.gate_ticks),0.,1.)
		output.append(row)
	return output

func save() -> Dictionary:
	return {"tiles":_tiles.duplicate(true),"undo":_undo.duplicate(true),"redo":_redo.duplicate(true)}

func _history_valid(c,history,undo:bool) -> bool:
	if not history is Dictionary: return false
	if history.is_empty(): return true
	if history.size()!=2 or not history.get("command") is Dictionary or not history.get("positions") is Array: return false
	var cmd:Dictionary=history.command
	if not accepts(cmd) or cmd.type!="barrier" or not _inside(cmd.a,c._map) or not _inside(cmd.b,c._map): return false
	var positions:Array=history.positions
	if positions.is_empty() or positions.back()!=cmd.b: return false
	var path:=_line(cmd.b if cmd.kind=="gate" else cmd.a,cmd.b,cmd.flip)
	var at:=-1
	for p in positions:
		if not p is Vector2i: return false
		at=path.find(p,at+1)
		if at<0: return false
		if undo:
			var expected:String="gate" if cmd.get("gate")==p else cmd.kind
			if not _tiles.has(p) or _tiles[p].kind!=expected or _tiles[p].hurt!=-1: return false
		elif _tiles.has(p): return false
	return true

func restore(c,state) -> bool:
	if not state is Dictionary or state.size()!=3 or not state.get("tiles") is Dictionary: return false
	if state.tiles.size()>c._grid._solid.size(): return false
	_tiles.clear()
	_gates.clear()
	for p in state.tiles:
		var tile=state.tiles[p]
		if not p is Vector2i or not _structural(c,p).is_empty(): return false
		if not tile is Dictionary or not tile.get("kind") in KINDS: return false
		if tile.kind=="palisade" and not c.discovery.has("B1"): return false
		var template:=_new_tile(tile.kind,0)
		if template.size()!=tile.size(): return false
		for key in template:
			if typeof(tile.get(key))!=typeof(template[key]): return false
		if tile.hp<=0 or tile.hp>rules[tile.kind].hp or tile.born<0 or tile.born>c._tick: return false
		if _start_ticks and (tile.ready_at<tile.born or tile.ready_at>tile.born+_start_ticks+_piece_ticks*(c._map.max_x-c._map.min_x+c._map.max_z-c._map.min_z)): return false
		if (tile.hurt==-1)!=(tile.hp==rules[tile.kind].hp): return false
		if tile.hurt!=-1 and (tile.hurt<tile.born or tile.hurt>c._tick): return false
		if tile.opened==-1:
			if tile.until!=-1: return false
		elif tile.kind!="gate" or tile.opened<tile.born or tile.opened>c._tick or tile.until<=tile.opened or tile.until>c._tick+rules.hold_ticks:
			return false
		if tile.kind=="gate": _gates[p]=true
		elif _occupied(c,p): return false
		_tiles[p]=tile.duplicate()
	if not _history_valid(c,state.get("undo"),true) or not _history_valid(c,state.get("redo"),false): return false
	if not state.undo.is_empty() and not state.redo.is_empty(): return false
	_undo=state.undo.duplicate(true)
	_redo=state.redo.duplicate(true)
	if not _tiles.is_empty():
		paint(c._grid)
		if not _connected(c,c._grid): return false
	return true
