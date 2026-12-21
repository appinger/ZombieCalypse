extends RefCounted
## V7. One initial post per workplace. Permanent assignments still use the
## colony's station column, so transport, rest and production stay physical.
var _waiting:Array=[]
var _opened:Array=[]
var _pinned:Array=[]
var notice_site:=-1

func register(site:Dictionary):
	if site.kind not in ["tent","cabin","wind","tower"]:
		site.auto_staff=true
		site.auto_person=-1

func opened(j:int):
	_opened.append(j)

func toggle(c,j:int,enabled:bool):
	if j<0 or j>=c._sites.size(): return
	var site:Dictionary=c._sites[j]
	if not site.ready or not site.has("auto_staff") or site.auto_staff==enabled: return
	site.auto_staff=enabled
	if not enabled:
		site.auto_person=-1
		_waiting.erase(j)
	elif not c._station.has(j):
		_waiting.append(j)

# Only a post assigned by the game can be replaced with a single click.
# Manual posts and the existing station toggle retain their usual semantics.
func before_order(c,cmd:Dictionary):
	if cmd.type!="station" or cmd.site<0 or cmd.site>=c._sites.size(): return
	var site:Dictionary=c._sites[cmd.site]
	var old:int=site.get("auto_person",-1)
	if old<0 or c._station[cmd.person]==cmd.site or c._station.count(cmd.site)<site.level: return
	c._station[old]=-1
	if c._amount[old]==0: c._release(old)
	toggle(c,cmd.site,false)

func after_order(c,cmd:Dictionary,previous:int):
	var i:int=cmd.person
	if cmd.type=="assign":
		_pinned.erase(i)
		if cmd.job!="auto": _pinned.append(i)
	var now:int=c._station[i]
	if previous==now: return
	if previous>=0:
		var old:Dictionary=c._sites[previous]
		if old.auto_person==i or not c._station.has(previous): toggle(c,previous,false)
	if now>=0 and c._sites[now].auto_person<0: toggle(c,now,false)

# Compare paths in the same eight-way field walkers actually use. The end
# of an already accepted delivery is the start of the new journey.
func _distance(c,i:int,goal:int)->int:
	var pos:int=c._goal[i] if c._amount[i]>0 else c._next[i]
	var cost:=0
	while pos!=goal:
		var dest:int=c._grid.next_cell(pos,goal)
		if dest<0: return -1
		cost+=14 if (c._grid.point(dest)-c._grid.point(pos)).length_squared()==2 else 10
		pos=dest
	return cost

func _pick(c,site:Dictionary)->int:
	if c._station.count(-1)<=c._guards.size()+1: return -1
	var builders:=0
	for i in c._station.size():
		if c._station[i]<0 and c._job[i] in [0,c.WORK]: builders+=1
	var goal:int=c._grid.index(c._entrance(site))
	var preferred:="food" if site.kind=="garden" else ("wood" if site.kind=="lumber" else "")
	var best:=-1
	var best_cost:=2147483647
	for i in c._station.size():
		if c._station[i]>=0 or c._guards.has(i) or i in _pinned: continue
		if c.resting[i] or c.pier_back[i] or c._task[i]==c.WORK: continue
		if builders==1 and c._job[i] in [0,c.WORK]: continue
		var cost:=_distance(c,i,goal)
		if cost<0: continue
		# Prefer specialists at the two basic supply sites. ID breaks ties.
		if preferred!="" and c._cfg.people[i].specialty!=preferred: cost+=100
		if cost<best_cost:
			best=i
			best_cost=cost
	return best

func _announce(c,j:int,message:String):
	c._notice(message)
	notice_site=j

func step(c):
	if _opened.is_empty() and _waiting.is_empty(): return
	# A lower person ID can finish a later order first within a tick. Break
	# these ties by the construction order, retaining the older queue first.
	_opened.sort()
	_waiting.append_array(_opened)
	# A building can finish on the very tick the campaign ends. Keep the
	# queue serializable, but do not replace the outcome with a job notice.
	if c.result!="playing":
		_opened.clear()
		return
	# Machines may take over any post, even one behind a blocked vacancy.
	for k in range(_waiting.size()-1,-1,-1):
		var id:int=_waiting[k]
		if c.discovery.automatic(c,id): toggle(c,id,false)
	while not _waiting.is_empty():
		var j:int=_waiting.front()
		var site:Dictionary=c._sites[j]
		var i:=_pick(c,site)
		if i<0: break
		_waiting.pop_front()
		site.auto_person=i
		c._station[i]=j
		if c._amount[i]==0: c._release(i)
		_announce(c,j,"%s · %s automatisch zugewiesen."%[c._types[site.kind].name,c._cfg.people[i].name])
	for j in _opened:
		if j in _waiting:
			_announce(c,j,"%s · Arbeitskraft fehlt."%c._types[c._sites[j].kind].name)
			break
	_opened.clear()

func decorate(c,s:Dictionary):
	s.staff_notice_site=notice_site
	for p in s.people: p.job_locked=p.id in _pinned
	for row in s.buildings:
		var site:Dictionary=c._sites[row.id]
		if not site.ready or not site.has("auto_staff"): continue
		row.auto_staff=site.auto_staff
		row.auto_person=site.auto_person
		row.staff_waiting=row.id in _waiting

func save()->Dictionary:
	return {"waiting":_waiting.duplicate(),"pinned":_pinned.duplicate(),"notice":notice_site}

func restore(c,data)->bool:
	if not data is Dictionary or not data.get("waiting") is Array or not data.get("pinned") is Array: return false
	if not data.get("notice") is int or data.notice< -1 or data.notice>=c._sites.size(): return false
	notice_site=data.notice
	if notice_site>=0 and (not c._sites[notice_site].ready or not c._sites[notice_site].has("auto_staff")): return false
	for i in data.pinned:
		if not i is int or i<0 or i>=c._station.size() or i in _pinned or c._guards.has(i) or c._job[i]==0: return false
		_pinned.append(i)
	for j in data.waiting:
		if not j is int or j<0 or j>=c._sites.size() or j in _waiting: return false
		var site:Dictionary=c._sites[j]
		if not site.ready or not site.get("auto_staff",false) or c._station.has(j): return false
		_waiting.append(j)
	for j in c._sites.size():
		var site:Dictionary=c._sites[j]
		if not site.has("auto_staff"): continue
		if not site.ready and not site.auto_staff: return false
		var i:int=site.auto_person
		if i< -1 or i>=c._station.size(): return false
		if i>=0 and (not site.auto_staff or c._station[i]!=j or i in _pinned): return false
		if site.ready and site.auto_staff and not c._station.has(j) and j not in _waiting: return false
	return true
