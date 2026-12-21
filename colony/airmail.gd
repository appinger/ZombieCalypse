extends RefCounted
## A signal is optional. Only a command can turn an overflight into a drop.
## Retain a partly unloaded crate across nights. Carriers always have priority.
var rules:Dictionary
var at:=-1
var pack:=-1
var amount:=0
var item:="wood"
var food:=0
var drawn:=0

func setup(c)->bool:
	if not c.horde.incursions or not c._cfg.get("airmail_digest") is String or c._cfg.airmail_digest.length()!=64: return false
	var cfg=c._cfg.airmail
	if not c._numbers(cfg,["minute","window_minutes","fall_ticks","rotation_day"]): return false
	if cfg.minute>1440 or cfg.window_minutes>1440 or cfg.fall_ticks>1440: return false
	if cfg.minute+cfg.window_minutes+ceili(cfg.fall_ticks/float(c.rules.minute_ticks))>=1440: return false
	if not cfg.get("days") is Array or cfg.days.is_empty() or not cfg.get("rotation") is Array or cfg.rotation.is_empty(): return false
	var last:=0
	for day in cfg.days:
		if not c._integer(day) or day<=last or day>c.rules.waves.back().day: return false
		last=int(day)
	if not cfg.days.has(cfg.rotation_day): return false
	for pair in [cfg.get("packs")]+cfg.rotation:
		if not pair is Array or pair.size()!=2: return false
		for offer in pair:
			if not c._numbers(offer,["amount","food","patrols"],0): return false
			if not offer.get("item") is String or (offer.item!="wood" and not c.stores.has(offer.item)): return false
			if offer.amount>c._cap or offer.food>c._cap or offer.food<1: return false
			if offer.patrols<1 or offer.patrols>c._cfg.forest_paths.size(): return false
	rules=cfg
	return true

func _start(c,day:int)->int:
	return ((day-1)*1440+int(rules.minute)-int(c.rules.opening_minute))*int(c.rules.minute_ticks)

func _offers(c,day:int)->Array:
	if day<rules.rotation_day: return rules.packs
	var visit:int=rules.days.find(float(day))-rules.days.find(rules.rotation_day)
	return rules.rotation[posmod(c._seed+visit,rules.rotation.size())]

func _open(c,day:int,tick:int)->bool:
	if day<1 or day>int(rules.days.back()) or not rules.days.has(float(day)): return false
	var elapsed:=tick-_start(c,day)
	return elapsed>=0 and elapsed<int(rules.window_minutes)*int(c.rules.minute_ticks)

func accepts(c,tick:int,cmd:Dictionary)->bool:
	if cmd.type=="donate_crate":
		return cmd.size()==2 and cmd.get("at") is int and cmd.at>=0 and cmd.at<=tick-int(rules.fall_ticks)
	return cmd.size()==3 and cmd.get("pack") is int and cmd.pack in [-1,0,1] and cmd.get("day") is int and _open(c,cmd.day,tick)

func _available(c,day:int)->bool:
	return amount+food==0 and at<_start(c,day) and _open(c,day,c._tick)

func apply(c,cmd:Dictionary):
	if cmd.type=="donate_crate":
		if cmd.at!=at or amount+food==0 or c._tick<at+int(rules.fall_ticks): return
		food=0
		amount=0
		c._notice("Rest gespendet. Der Platz für den nächsten Abwurf ist frei.")
		return
	if not _available(c,cmd.day): return
	at=c._tick
	pack=cmd.pack
	drawn=0
	if pack<0:
		c._notice("Der Pilot fliegt weiter. Das Lager bleibt dunkel.")
		return
	var cargo:Dictionary=_offers(c,cmd.day)[pack]
	item=cargo.item
	amount=int(cargo.amount)
	food=int(cargo.food)
	c._event("alarm",Vector2i.ZERO)

func draw_patrols(c,incursions):
	# Only after Horde has reserved this tick's occupied cells.
	if at!=c._tick or pack<0: return
	for i in int(_offers(c,c._day())[pack].patrols):
		if not incursions.call_patrol(c): break
		drawn+=1
	c._notice("Signal bestätigt. Abwurf unterwegs.")

func step(c):
	if amount+food<=0 or c._tick<at+int(rules.fall_ticks): return
	var space:int=c._available(c.WOOD) if item=="wood" else c._cap-c.stores[item]-c.deliveries._incoming(0,item)
	var goods:=clampi(space,0,amount)
	var meals:=clampi(c._available(c.FOOD),0,food)
	amount-=goods
	food-=meals
	if item=="wood": c._wood+=goods
	else: c.stores[item]+=goods
	c._food+=meals
	if c._tick==at+int(rules.fall_ticks): c._event("loot",Vector2i.ZERO)
	if goods+meals>0:
		var parts:=PackedStringArray()
		if goods>0: parts.append("+%d %s"%[goods,c.rules.names[item]])
		if meals>0: parts.append("+%d Nahrung"%meals)
		c._notice("Luftpost · "+", ".join(parts))

func snapshot(c)->Dictionary:
	if c.result!="playing": return {}
	if amount+food>0:
		var ticks:int=at+int(rules.fall_ticks)-c._tick
		return {"phase":"falling" if ticks>0 else "landed","ticks":maxi(ticks,0),"at":at,
			"total":int(rules.fall_ticks),"drawn":drawn,"amount":amount,"label":c.rules.names[item],"food":food}
	var day:int=c._day()
	if not _available(c,day): return {}
	var duration:=int(rules.window_minutes)*int(c.rules.minute_ticks)
	var options:=_offers(c,day).duplicate(true)
	for o in options: o.label=c.rules.names[o.item]
	return {"phase":"offer","day":day,"ticks":_start(c,day)+duration-c._tick,"total":duration,"packs":options}

func save(c)->Dictionary:
	return {"rules":c._cfg.airmail_digest,"at":at,"pack":pack,"food":food,"amount":amount,"drawn":drawn}

func restore(c,data)->bool:
	if not data is Dictionary or data.size()!=6 or not data.get("rules") is String or data.rules!=c._cfg.airmail_digest: return false
	for key in ["at","pack","food","amount","drawn"]:
		if not data.get(key) is int: return false
	if data.at<0 or data.at>=c._tick or data.pack not in [-1,0,1]: return false
	var day:int=(data.at/int(c.rules.minute_ticks)+int(c.rules.opening_minute))/1440+1
	if not _open(c,day,data.at): return false
	if data.food<0 or data.amount<0 or data.drawn<0: return false
	if data.pack<0:
		if data.food or data.amount or data.drawn: return false
	else:
		var cargo:Dictionary=_offers(c,day)[data.pack]
		if data.food>cargo.food or data.amount>cargo.amount or data.drawn>cargo.patrols: return false
		if c._tick-data.at<int(rules.fall_ticks) and (data.food!=cargo.food or data.amount!=cargo.amount): return false
		item=cargo.item
	at=data.at
	pack=data.pack
	food=data.food
	amount=data.amount
	drawn=data.drawn
	return true
