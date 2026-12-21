extends "res://colony/colony.gd"
## Guards reserve one physical deck each. The low post stays usable during
## construction. Arrow supply is carried by the same smiths as in the first camp.
const Horde=preload("res://colony/horde.gd")
const Flight=preload("res://colony/flight.gd")
var horde
var flight
var rules:Dictionary
var stores:Dictionary
var integrity:int
var events:Array=[]

func _event(kind:String,at:Vector2i):
	events.append({"type":kind,"tick":_tick,"pos":Vector2(at)/MM})

func read_events()->Array:
	return events.duplicate(true)

func _add_person(p:Vector2i):
	super(p)
	if _guards.has(_x.size()-1):
		_guards[_x.size()-1].merge({"tower":-1,"deck":-1,"climb":0,"leaving":false,"medicine":0,"cache":-1,"search":0})

func _queue_down(g:Dictionary):
	if g.tower<0: return
	g.leaving=true
	if g.climb==0: _release_deck(g)

func _release_deck(g:Dictionary):
	g.tower=-1
	g.deck=-1
	g.climb=0
	g.leaving=false

func _crew(j:int)->Array:
	var crew:=[]
	for i in _guards:
		if _guards[i].tower==j: crew.append(i)
	return crew

func _post_guard(i:int,j:int):
	var g:Dictionary=_guards[i]
	var site:Dictionary=_sites[j]
	if not g.hp or not site.ready: return
	if g.tower==j:
		_queue_down(g)
		g.moving=false
		g.enemy=-1
		return
	if g.tower>=0:
		_notice("Mit Halt zuerst vom bisherigen Hochsitz absteigen.")
		return
	var deck:=0
	var crew:=_crew(j)
	if crew.size()>=site.level:
		_notice("Alle Plattformen sind besetzt.")
		return
	for k in crew:
		if _guards[k].deck==0: deck=1
	g.cache=-1
	g.search=0
	g.tower=j
	g.deck=deck
	g.enemy=-1
	g.moving=false
	_goal[i]=_grid.index(_entrance(site))
	_notice("%s übernimmt das %s."%[_cfg.people[i].name,"Oberdeck" if deck else "Unterdeck"])

func _on_deck(g:Dictionary)->bool:
	return g.tower>=0 and not g.leaving and g.climb==(g.deck+1)*int(rules.climb_ticks)

func _order_guard(cmd:Dictionary):
	if not _guards.has(cmd.person): return
	var g:Dictionary=_guards[cmd.person]
	if not g.hp: return
	if cmd.type in ["move","attack","stop"]:
		g.cache=-1
		g.search=0
	match cmd.type:
		"move":
			if _grid.reachable(_grid.point(_next[cmd.person]),cmd.point):
				_queue_down(g)
		"stop": _queue_down(g)
		"attack":
			if g.tower>=0 and (g.leaving or not _on_deck(g)):
				_notice("Die Wache wechselt gerade ihren Posten.")
				return
		"equip":
			if g.tower>=0:
				if g.gear==2: g.gear=0
				elif _rank(cmd.person)>=int(_b.gear_rank) and stores.cells>0: g.gear=2
				else: _notice("Impulspfeile benötigen Rang 3 und Zellen.")
				return
			if g.gear==2:
				g.gear=0
				return
			if _rank(cmd.person)>=int(_b.gear_rank) and stores.cells>0 and (g.gear==1 or (not g.bolts and not _bolts)):
				g.gear=2
				_notice("Impulsarmbrust ausgerüstet.")
				return
	super(cmd)

func _in_range(i:int,rank:int)->int:
	var g:Dictionary=_guards[i]
	if _on_deck(g): return int(rules.deck_ranges[g.deck])+(int(_b.range_bonus) if rank>=2 else 0)
	return super(i,rank)+(int(rules.cell_range) if g.gear==2 else 0)

func _origin(i:int)->Vector2i:
	var g:Dictionary=_guards[i]
	if _on_deck(g): return _sites[g.tower].pos*MM
	return Vector2i(_x[i],_z[i])

func _height(i:int)->int:
	var g:Dictionary=_guards[i]
	return 1370+(int(rules.deck_heights[g.deck]) if _on_deck(g) else 0)

func _nearest(pos:Vector2i,radius:int,shooter:=-1)->int:
	var best:=-1
	var dist:=radius*radius*MM*MM
	var gear:=int(_guards[shooter].gear) if shooter>=0 else 0
	if shooter>=0 and _on_deck(_guards[shooter]) and (gear!=2 or not stores.cells): gear=0
	for j in horde.living:
		var diff:=_enemy_pos(j)-pos
		var d:=diff.length_squared()
		if d>dist or flight.reserved(j)>=_foes[j].hp: continue
		if shooter>=0 and not flight.clear(self,pos,_height(shooter),j,gear): continue
		best=j
		dist=d
	return best

func _clear_shot(p:Vector2i,j:int,_high:bool)->bool:
	for i in _guards:
		if _guards[i].enemy==j and p==Vector2i(_x[i],_z[i]):
			return flight.clear(self,p,_height(i),j,_guards[i].gear)
	return true

func _guard_tick(i:int):
	var g:Dictionary=_guards[i]
	if g.hp>0 and g.hp<=rules.med_threshold and stores.meds>0 and _tick>=g.medicine:
		stores.meds-=1
		var care:=int(rules.med_heal)
		if g.get("talent")=="medic": care+=int(_cfg.squad.care_bonus)
		g.hp=mini(int(_b.guard_health),g.hp+care)
		g.medicine=_tick+int(rules.med_interval)
		_event("care",_origin(i))
	if g.tower<0:
		if g.hp>0 and not g.moving and g.enemy<0 and g.cool>_tick:
			_can_act(i)
			return
		super(i)
		return
	if not _can_act(i): return
	if g.leaving:
		for other in _guards:
			var peer:Dictionary=_guards[other]
			if other!=i and peer.tower==g.tower and peer.leaving and peer.deck<g.deck: return
		g.climb-=1
		if not g.climb: _release_deck(g)
		return
	if not _on_deck(g):
		if _move(i):
			for other in _guards:
				var peer:Dictionary=_guards[other]
				if other!=i and peer.tower==g.tower and peer.climb>0 and not _on_deck(peer): return
			g.climb+=1
		return
	var site:Dictionary=_sites[g.tower]
	var p:=_origin(i)
	var reach:=_in_range(i,_rank(i))
	var j:int=g.enemy
	if j>=0 and (not _foes[j].hp or (_enemy_pos(j)-p).length_squared()>reach*reach*MM*MM or not flight.clear(self,p,_height(i),j,0)):
		if _foes[j].hp>0: _notice("Ziel außer Reichweite oder verdeckt.")
		g.enemy=-1
		j=-1
	if _tick<g.cool or not site.stock: return
	if j<0: j=_nearest(p,reach,i)
	if j<0: return
	var d:=_enemy_pos(j)-p
	_face_x[i]=signi(d.x)
	_face_z[i]=signi(d.y)
	_shoot(i,j,_rank(i))

func _shoot(i:int,j:int,rank:int):
	var g:Dictionary=_guards[i]
	var p:=_origin(i)
	if _on_deck(g):
		_sites[g.tower].stock-=1
		_sites[g.tower].last_shot=_tick
		_sites[g.tower].victim=j
	else:
		if not flight.clear(self,p,_height(i),j,g.gear): return
		_supply(g)
		if g.gear==2 and stores.cells==0: g.gear=1 if g.bolts else 0
		if g.gear==1 and not g.bolts: g.gear=0
		match g.gear:
			2: stores.cells-=1
			1: g.bolts-=1
			0:
				if not g.arrows: return
				g.arrows-=1
	var gear:=int(g.gear)
	if _on_deck(g):
		gear=2 if g.gear==2 and stores.cells>0 else 0
		if gear==2: stores.cells-=1
	g.victim=j
	g.last_shot=_tick
	g.cool=_tick+(int(rules.cell_delay) if gear==2 else int(_b.shot_delay)-(int(_b.delay_bonus) if rank>=3 else 0))
	flight.launch(self,i,j,p,_height(i),gear,[1,int(_b.bolt_power),int(rules.cell_power)][gear])

func _enemy_pos(j:int)->Vector2i:
	if horde.next[j]>=0: return horde.pos(j)
	return _patrol_pos(j)

func _patrol_pos(j:int)->Vector2i:
	return Vector2i((super._wanderer(j).pos*MM).round())

func _wanderer(j:int)->Dictionary:
	# Build the one mutable row required by the view, avoiding a temporary
	# merge dictionary and repeated type lookups for every moving actor.
	var crowd:Horde=horde
	var active:=crowd.next[j]>=0
	var row:Dictionary
	if not active: row=super(j)
	else:
		row={"id":j,"hp":_foes[j].hp,"pos":Vector2(crowd.pos(j))/MM,
			"direction":Vector2(crowd.dx[j],crowd.dz[j]).normalized(),"walking":crowd.speed[j]>0}
	var plan:Dictionary=crowd.plan[j]
	var stats:Dictionary=crowd.types[plan.kind]
	row["active"]=active
	row["kind"]=plan.kind
	row["name"]=stats.name
	row["max_hp"]=int(stats.hp)
	row["wave"]=plan.wave
	row["wound"]=crowd.wound[j]
	row["death"]=crowd.death[j]
	row["swing"]=crowd.swing[j]
	if crowd.pursuit: crowd.describe(row,j,_tick)
	return row

func _defend():
	flight.advance(self)
	horde.step(self)

func _resident(i:int)->Dictionary:
	var row:=super(i)
	if not _guards.has(i): return row
	var g:Dictionary=_guards[i]
	row.reach=_in_range(i,row.rank)
	row.lift=0.
	row.posted=_on_deck(g)
	row.reserve=[g.arrows,g.bolts,stores.cells][g.gear]
	if g.tower>=0:
		var tower:Dictionary=_sites[g.tower]
		if g.climb>0:
			var u:float=float(g.climb)/((g.deck+1)*int(rules.climb_ticks))
			var high:bool=g.deck==1
			var half:=u*2. if high else u
			var approach:=smoothstep(.0,.184,half)
			var first:=clampf((half-.184)/.816,0.,1.)
			var second:=clampf(half-1.,0.,1.)
			var z:=lerpf(3.,2.34,approach)-.865*first-.22*second
			var step_in:=smoothstep(.88,1.,u)
			row.pos=Vector2(tower.pos)+Vector2(0,lerpf(z,.35,step_in))
			row.lift=first*int(rules.deck_heights[0])/MM+second*int(rules.deck_heights[1]-rules.deck_heights[0])/MM
		row.activity="Steigt ab" if g.leaving else ("Steigt auf" if g.climb else "Zum Hochsitz")
		if row.posted:
			row.activity="Oberdeck" if g.deck else "Unterdeck"
			row.reserve=tower.stock
	elif g.gear==2 and stores.cells>0 and not g.moving and g.hp>0:
		row.activity="Impulsarmbrust"
	return row

func can_build(kind:String,x:int,z:int)->String:
	var reason:=super(kind,x,z)
	if reason!="": return reason
	var spec:Dictionary=_types[kind]
	for j in horde.living:
		var p:=_enemy_pos(j)
		var dest:Vector2i=_grid.point(horde.next[j])*MM if horde.next[j]>=0 else p
		for point in [p,dest]:
			if absi(point.x-x*MM)*2<=(spec.w+1)*MM and absi(point.y-z*MM)*2<=(spec.d+1)*MM:
				return "Ein Infizierter steht auf dem Bauplatz."
	return ""
