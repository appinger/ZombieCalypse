extends RefCounted
## Each workshop owns one cart. Reservations stay in the local bin until
## pickup. A loaded cart occupies its return space until delivery succeeds.
const Data=preload("res://deliveries_data.gd")
var rules:Dictionary
var bins:Dictionary={}
var carts:Dictionary={}

func setup(c)->bool:
	if not c._cfg.get("deliveries") is Dictionary or not Data.valid(c._cfg,c._cfg.deliveries): return false
	rules=c._cfg.deliveries
	for j in c._sites.size(): register(j,c._sites[j].kind)
	return true

func register(j:int,kind:String):
	if rules.products.has(kind):
		bins[j]={"stock":0,"input":0,"auto":true}

func accepts(cmd:Dictionary)->bool:
	if not cmd.get("site") is int or cmd.site<0: return false
	if cmd.get("action") in ["send","recall","auto"]: return cmd.size()==3
	return cmd.get("action")=="limits" and cmd.size()==5 and cmd.get("minimum") is int and cmd.get("target") is int and cmd.minimum>=0 and cmd.minimum<cmd.target and cmd.target<=100000

func apply(c,cmd:Dictionary):
	var j:int=cmd.site
	if not accepts(cmd) or j>=c._sites.size() or not c._sites[j].ready: return
	if cmd.action=="limits":
		if not c.discovery.has("A4") or not c.discovery._machines.has(j) or cmd.target>c._cap: return
		var m:Dictionary=c.discovery._machines[j]
		m.minimum=cmd.minimum
		m.target=cmd.target
		return
	if not bins.has(j): return
	match cmd.action:
		"auto": bins[j].auto=not bins[j].auto
		"send":
			if carts.has(j): return
			var why:=_dispatch(c,j)
			if not why.is_empty(): c._notice(why)
		"recall":
			if not carts.has(j): return
			bins[j].auto=false
			var cart:Dictionary=carts[j]
			if cart.phase=="loading": carts.erase(j)
			elif cart.phase=="out": cart.phase="return"

func occupied(p:Vector2i)->bool:
	for j in carts:
		var cart:Dictionary=carts[j]
		var a:Vector2i=cart.cell
		var b:Vector2i=cart.next
		if (p.x==a.x or p.x==b.x) and (p.y==a.y or p.y==b.y): return true
	return false

func conflicts(c,kind:String,p:Vector2i)->bool:
	if carts.is_empty(): return false
	var low:Vector2i=p+c._low(kind)
	var high:Vector2i=p+c._footprint(kind)
	for j in carts:
		var a:Vector2i=carts[j].cell
		var b:Vector2i=carts[j].next
		if mini(a.x,b.x)<=high.x and maxi(a.x,b.x)>=low.x and mini(a.y,b.y)<=high.y and maxi(a.y,b.y)>=low.y:
			return true
	return false

func due(c,j:int)->bool:
	return c.discovery._machines[j].service+1>=int(rules.service_batches)

func assist(c,j:int)->bool:
	if not c.discovery._machines.has(j) or not c.discovery._machines[j].enabled or not c._staff(j): return false
	if due(c,j) and c.stores.scrap<rules.service_scrap: return false
	return c.stores.charge>=c.discovery._demand(c,j)

func service(c,j:int,with_staff:=false):
	if with_staff: c.stores.charge-=int(c.discovery.b.charge_cost)
	var m:Dictionary=c.discovery._machines[j]
	m.service+=1
	if m.service>=rules.service_batches:
		c.stores.scrap-=int(rules.service_scrap)
		m.service=0

func _loaded(j:int)->int:
	if carts.has(j) and carts[j].phase in ["out","return"]: return carts[j].amount
	return 0

func _incoming(site:int,item:String)->int:
	var count:=0
	for j in carts:
		var t:Dictionary=carts[j]
		if t.to==site and t.item==item and t.phase in ["out","loading"]: count+=t.amount
	return count

func total(c,item:String)->int:
	# Policy checks count all physical stock once, including carts in transit.
	var count:int=c.stores[item]
	if carts.has(0) and carts[0].item==item: count+=_loaded(0)
	for j in bins:
		var kind:String=c._sites[j].kind
		if rules.products[kind]==item: count+=int(bins[j].stock)+_loaded(j)
		elif rules.inputs.get(kind)==item: count+=int(bins[j].input)
	return count

func status(c,j:int)->String:
	var bin:Dictionary=bins[j]
	var site:Dictionary=c._sites[j]
	var recipe:Dictionary=c._types[site.kind].recipe
	if bin.stock+_loaded(j)+recipe.yield_by_level[site.level-1]>rules.capacity: return "Ausgangslager voll"
	var input:String=rules.inputs.get(site.kind,"")
	if input!="" and bin.input<recipe.inputs[input]: return c.rules.names[input]+" fehlt"
	return ""

func produce(c,j:int,qty:int):
	var kind:String=c._sites[j].kind
	var input:String=rules.inputs.get(kind,"")
	if input!="": bins[j].input-=int(c._types[kind].recipe.inputs[input])
	bins[j].stock+=qty

func _entrance(c,j:int)->Vector2i:
	return c._entrance(c._sites[j])

func _destination(c,j:int)->Vector2i:
	# Supply a consumer for its next batches first. Surplus goes to the camp.
	var item:String=rules.products[c._sites[j].kind]
	var best:=Vector2i(0,maxi(0,int(c._cap)-int(c.stores[item])-_incoming(0,item)))
	var priority:int=c.discovery._priority
	for k in bins:
		var site:Dictionary=c._sites[k]
		if rules.inputs.get(site.kind)!=item or not site.ready or c.paused_jobs[k]: continue
		var needs:=int(c._types[site.kind].recipe.inputs[item])*int(rules.stock_batches)
		var room:=needs-int(bins[k].input)-_incoming(k,item)
		if room<=0: continue
		if k==priority: return Vector2i(k,room)
		if best.x==0 or room>best.y: best=Vector2i(k,room)
	return best

func _reason(c,j:int,dest:Vector2i)->String:
	if not bins[j].stock: return "Kein Vorrat vor Ort"
	if dest.y<=0: return "Ziellager voll"
	if not c._grid.reachable(_entrance(c,j),_entrance(c,dest.x)): return "Weg versperrt"
	return ""

func _dispatch(c,j:int)->String:
	var dest:=_destination(c,j)
	var why:=_reason(c,j,dest)
	if why!="": return why
	var pos:=_entrance(c,j)
	var motor:bool=c.discovery.has("L5")
	carts[j]={"to":dest.x,"item":rules.products[c._sites[j].kind],
		"amount":mini(mini(dest.y,bins[j].stock),int(rules.cart_load)),
		"phase":"loading","cell":pos,"next":pos,"left":int(rules.load_ticks),
		"span":int(rules.motor_ticks if motor else rules.travel_ticks)}
	return ""

func _room(c,t:Dictionary)->bool:
	if t.to==0: return c.stores[t.item]+t.amount<=c._cap
	return bins[t.to].input+t.amount<=rules.capacity

func _goal(c,j:int,t:Dictionary)->Vector2i:
	return _entrance(c,j if t.phase in ["back","return"] else t.to)

func _advance(c,j:int,t:Dictionary):
	if t.left>0:
		t.left-=1
		return
	if t.phase=="loading":
		if not _room(c,t) or not c._grid.reachable(t.cell,_goal(c,j,t)):
			carts.erase(j)
			return
		bins[j].stock-=t.amount
		t.phase="out"
	t.cell=t.next
	var goal:=_goal(c,j,t)
	if t.cell==goal:
		match t.phase:
			"out":
				if not _room(c,t): return
				if t.to==0: c.stores[t.item]+=t.amount
				else: bins[t.to].input+=t.amount
				t.phase="back"
				t.amount=0
			"return":
				bins[j].stock+=t.amount
				carts.erase(j)
			"back": carts.erase(j)
		return
	var grid=c._grid
	var index:int=grid.next_cell(grid.index(t.cell),grid.index(goal))
	if index<0: return
	var step:Vector2i=grid.point(index)
	if c.barriers._gates.has(step):
		var tile:Dictionary=c.barriers._tiles[step]
		c.barriers._open(c,tile,step)
		if not c.discovery.has("B2") and not c.barriers._passable(tile,c._tick): return
	t.next=step
	t.left=t.span-1

func step(c):
	for j in carts.keys(): _advance(c,j,carts[j])
	if c._tick%int(rules.dispatch_ticks)!=0: return
	for j in bins:
		if carts.has(j) or not bins[j].auto or not bins[j].stock: continue
		if c._staff(j)>0 or c.discovery.has("L5"): _dispatch(c,j)
	if not carts.has(0) and c.discovery.has("L5"): _resupply(c)

func _resupply(c):
	# If the supplier stopped at its stock target, the network must draw
	# from central stock before asking the supplier to make another batch.
	for j in c.discovery._order():
		if not bins.has(j) or not bins[j].auto or c.discovery._idle(c,j): continue
		var kind:String=c._sites[j].kind
		var item:String=rules.inputs.get(kind,"")
		if item.is_empty(): continue
		var missing:=int(c._types[kind].recipe.inputs[item])-int(bins[j].input)-_incoming(j,item)
		if missing<=0 or c.stores[item]<missing: continue
		var pos:=_entrance(c,0)
		if not c._grid.reachable(pos,_entrance(c,j)): continue
		# The network cart starts at the tent. Reservation and pickup are atomic.
		var amount:=mini(missing,int(rules.cart_load))
		c.stores[item]-=amount
		carts[0]={"to":j,"item":item,"amount":amount,"phase":"out",
			"cell":pos,"next":pos,"left":0,"span":int(rules.motor_ticks)}
		return

func _route(c,j:int,t:Dictionary)->Dictionary:
	var loading:bool=t.phase=="loading"
	var a:=Vector2(t.cell)
	var b:=Vector2(t.next)
	var fraction:=0. if loading else 1.-float(t.left)/float(t.span)
	var pos:=a.lerp(b,fraction)
	var previous:=a.lerp(b,maxf(0.,fraction-1./float(t.span)))
	var path:=[b]
	var grid=c._grid
	var index:int=grid.index(t.next)
	var goal:int=grid.index(_goal(c,j,t))
	var remaining:int=t.left+1
	while index!=goal:
		index=grid.next_cell(index,goal)
		if index<0: break
		path.append(Vector2(grid.point(index)))
		remaining+=int(t.span)
	var home:bool=t.phase in ["return","back"]
	var blocked:bool=index<0 or (not home and not _room(c,t))
	return {"site":j,"from":int(t.to) if home else j,"to":j if home else int(t.to),"item":t.item,
		"amount":t.amount,"loaded":_loaded(j)>0,"blocked":blocked,"phase":t.phase,
		"remaining":-1 if blocked else remaining,"path":path,"pos":pos,"prev":previous}

func snapshot(c)->Dictionary:
	var routes:=[]
	var sites:=[]
	if carts.has(0): routes.append(_route(c,0,carts[0]))
	for j in bins:
		var site:Dictionary=c._sites[j]
		if not site.ready: continue
		var point:Dictionary=bins[j]
		var item:String=rules.products[site.kind]
		var input:String=rules.inputs.get(site.kind,"")
		var route:Dictionary={}
		var why:=""
		var dest:=0
		if carts.has(j):
			route=_route(c,j,carts[j])
			routes.append(route)
			dest=route.to
		else:
			var target:=_destination(c,j)
			dest=target.x
			why=_reason(c,j,target)
			if why=="" and point.auto and not c._staff(j) and not c.discovery.has("L5"):
				why="Wartet auf Abholung"
		sites.append({"id":j,"kind":site.kind,"item":item,"stock":point.stock,"input":input,"received":point.input,
			"incoming":_incoming(j,input),"auto":point.auto,"reason":why,"destination":dest,
			"reserved":route.get("amount",0) if route.get("phase")=="loading" else 0,"moving":_loaded(j)})
	return {"sites":sites,"routes":routes,"capacity":int(rules.capacity),"motor":c.discovery.has("L5"),
		"limits":c.discovery.has("A4"),"priority":c.discovery.has("E4"),"service":int(rules.service_batches)}

func save()->Dictionary:
	return {"bins":bins.duplicate(true),"carts":carts.duplicate(true)}

func restore(c,state)->bool:
	if not state is Dictionary or state.size()!=2 or not state.get("bins") is Dictionary or not state.get("carts") is Dictionary: return false
	var count:=0
	for j in c._sites.size():
		var site:Dictionary=c._sites[j]
		if not rules.products.has(site.kind): continue
		count+=1
		var bin=state.bins.get(j)
		if not bin is Dictionary or bin.size()!=3 or not bin.get("auto") is bool: return false
		for field in ["stock","input"]:
			if not bin.get(field) is int or bin[field]<0 or bin[field]>rules.capacity: return false
			if bin[field] and not site.ready: return false
		if bin.input and not rules.inputs.has(site.kind): return false
	if state.bins.size()!=count or state.carts.size()>count+1: return false
	for j in state.carts:
		if not j is int or (j!=0 and not state.bins.has(j)) or not c._sites[j].ready: return false
		var t=state.carts[j]
		if not t is Dictionary or t.size()!=8 or not t.get("to") is int or t.to<0 or t.to>=c._sites.size(): return false
		if not c._sites[t.to].ready or not t.get("item") is String: return false
		if j==0:
			if not state.bins.has(t.to) or t.get("phase") not in ["out","back"] or t.get("span")!=int(rules.motor_ticks): return false
		elif t.item!=rules.products[c._sites[j].kind]: return false
		if t.to!=0 and rules.inputs.get(c._sites[t.to].kind)!=t.item: return false
		if t.get("phase") not in ["loading","out","return","back"]: return false
		if not t.get("amount") is int or t.amount<0 or t.amount>rules.cart_load or (t.amount==0)!=(t.phase=="back"): return false
		if not t.get("span") is int or t.span not in [int(rules.travel_ticks),int(rules.motor_ticks)]: return false
		if not t.get("left") is int or t.left<0: return false
		for field in ["cell","next"]:
			if not t.get(field) is Vector2i or not c._grid.open(t[field]): return false
		var delta:Vector2i=(t.cell-t.next).abs()
		if maxi(delta.x,delta.y)>1: return false
		if t.phase=="loading":
			if t.left>rules.load_ticks or t.cell!=t.next or t.cell!=_entrance(c,j) or t.amount>state.bins[j].stock: return false
		elif t.left>=t.span or (j!=0 and state.bins[j].stock+t.amount>rules.capacity): return false
	bins=state.bins.duplicate(true)
	carts=state.carts.duplicate(true)
	for j in bins:
		var kind:String=c._sites[j].kind
		if rules.inputs.has(kind) and bins[j].input+_incoming(j,rules.inputs[kind])>rules.capacity: return false
	return true
