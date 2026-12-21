extends RefCounted
## A disposable account of the visible stock. Loaded cargo leaves its source
## bin at pickup. Reservations are a subset of the local bin, never extra goods.
const GOODS=["wood","food","fish","stew","meds","scrap","steel","parts","battery","charge","arrows","bolts","cells"]
const TITLES={"arrows":"Pfeile","bolts":"Bolzen"}
const MAKERS={"wood":"lumber","food":"garden","arrows":"smith","bolts":"smith"}
const USES={"wood":"Bau und Ausbau","food":"Mahlzeiten","fish":"Mahlzeiten","stew":"Mahlzeiten",
	"meds":"Versorgung der Wachen","scrap":"Wartung und Tausch","steel":"Maschinen und Windräder",
	"parts":"Umbau und Reparatur","battery":"Bau von Windrädern","charge":"Maschinenbetrieb",
	"arrows":"Wachen und Hochsitze","bolts":"Wachen","cells":"Wachen"}
var rows:Dictionary={}
var warnings:Array=[]
var meals:=0
var remaining:=0

func _init(s:Dictionary):
	for key in GOODS:
		var limit:int=s.stats.arrow_capacity if key in ["arrows","bolts"] else s.capacity
		rows[key]={"name":s.names.get(key,TITLES.get(key,"")),"stock":int(s.get(key,s.stocks.get(key,0))),
			"limit":limit,"local":0,"reserved":0,"moving":0,"total":0,
			"maker":MAKERS.get(key,""),"sources":[],"sinks":[],"trips":[]}
	for kind in s.catalog:
		var recipe:Dictionary=s.catalog[kind].get("recipe",{})
		if not recipe.is_empty() and rows.has(recipe.product): rows[recipe.product].maker=kind
	# Cellar and accumulator are separate physical reserves outside stores.
	rows.stew.local=int(s.research.get("cellar",0))
	rows.charge.local=int(s.research.get("buffer",0))
	for person in s.people:
		for key in ["arrows","bolts"]: rows[key].local+=int(person.guard.get(key,0))
		if person.amount>0 and rows.has(person.cargo): _carrier(person,person.cargo,person.amount)
		for key in person.get("recovery",{}):
			if person.recovery[key]>0: _carrier(person,key,person.recovery[key])
	for b in s.buildings:
		if b.kind=="smith" and b.ready:
			for key in ["arrows","bolts"]: rows[key].limit=maxi(rows[key].limit,b.limit)
		if b.kind=="tower": rows.arrows.local+=int(b.stock)
		if b.kind=="garden": rows.food.local+=int(b.stock)
		for key in GOODS:
			if rows[key].maker==b.kind: rows[key].sources.append(b.id)
		var rec:Dictionary=s.catalog[b.kind].get("recipe",{})
		for key in rec.get("inputs",{}):
			if rows.has(key): rows[key].sinks.append(b.id)
		if b.kind=="tower": rows.arrows.sinks.append(b.id)
		if b.kind=="wind": rows.battery.sinks.append(b.id)
		if b.kind=="smith": rows.wood.sinks.append(b.id)
		if b.kind=="clinic": rows.meds.sinks.append(b.id)
		if b.get("automated",false) and b.id not in rows.charge.sinks: rows.charge.sinks.append(b.id)
	warnings=collect_warnings(s)
	var deliveries:Dictionary=s.get("deliveries",{})
	for site in deliveries.get("sites",[]):
		rows[site.item].local+=int(site.stock)
		rows[site.item].reserved+=int(site.reserved)
		if site.input!="": rows[site.input].local+=int(site.received)
	for route in deliveries.get("routes",[]):
		if route.amount<=0: continue
		if route.loaded: rows[route.item].moving+=int(route.amount)
		rows[route.item].trips.append(route)
	for key in GOODS:
		var row:Dictionary=rows[key]
		row.total=row.stock+row.local+row.moving
	var ration:=int(s.stats.ration)
	var portions:=int(s.food)/ration+int(s.stocks.fish)/ration+(int(s.stocks.stew)+int(rows.stew.local))/ration
	meals=portions/maxi(1,s.people.size())
	remaining=ceili(float(s.meal_in)/20.)
	if meals<1: warnings.push_front({"key":"food","keys":["food"],"id":-1,"ids":[-1],"by_item":{"food":-1},"text":"Zu wenig für die nächste Mahlzeit"})

func _carrier(person:Dictionary,key:String,amount:int):
	rows[key].moving+=amount
	rows[key].trips.append({"person":person.id,"amount":amount})

static func _warning(groups:Dictionary,key:String,id:int,reason:String):
	if not groups.has(reason):
		groups[reason]={"key":key,"id":id,"text":reason,"ids":[],"keys":[],"by_item":{}}
	var group:Dictionary=groups[reason]
	if id not in group.ids: group.ids.append(id)
	if key not in group.keys:
		group.keys.append(key)
		group.by_item[key]=id

static func collect_warnings(s:Dictionary)->Array:
	# Rebuild from current orders only. An idle, disabled or deliberately
	# paused drive is not a shortage. Equivalent causes share one row.
	var groups:={}
	var deliveries:Dictionary=s.get("deliveries",{})
	for route in deliveries.get("routes",[]):
		if route.blocked and route.amount>0:
			_warning(groups,route.item,route.site if route.site>0 else route.to,"Lieferung blockiert")
	for b in s.buildings:
		if not b.ready: continue
		if b.get("staff_waiting",false):
			# One staff shortage per site, even when its recipe is waiting too.
			# A research lab has no output in the goods ledger.
			var supply:String=s.catalog[b.kind].get("recipe",{}).get("product","")
			if b.kind=="garden": supply="food"
			elif b.kind=="lumber": supply="wood"
			elif b.kind=="smith": supply="arrows"
			_warning(groups,supply,b.id,"Arbeitskraft fehlt")
			continue
		var status:String=b.get("status","")
		if status in ["","In Betrieb","Pausiert","Zielbestand","Antrieb aus"]: continue
		var rec:Dictionary=s.catalog[b.kind].get("recipe",{})
		if rec.is_empty(): continue
		var item:String=rec.product
		for key in s.names:
			if status==s.names[key]+" fehlt": item=key
		if status=="Wartung braucht Schrott": item="scrap"
		_warning(groups,item,b.id,status)
	for machine in s.research.sites:
		if machine.kind=="lumber" and machine.installed and machine.status in ["Strom fehlt","Wald erschöpft","Wartet auf Techniker","Wartung braucht Schrott","Lager voll"]:
			var item:="charge" if machine.status=="Strom fehlt" else ("scrap" if machine.status=="Wartung braucht Schrott" else "wood")
			_warning(groups,item,machine.id,machine.status)
	for site in deliveries.get("sites",[]):
		if site.stock>0 and site.reason!="": _warning(groups,site.item,site.id,site.reason)
	return groups.values()

func icon(key:String)->String:
	return "bolts" if key=="arrows" else key

func issue(key:String)->bool:
	for item in warnings:
		if key in item.keys: return true
	return false
