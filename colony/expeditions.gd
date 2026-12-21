extends RefCounted
## Offers are stable for a seed and never draw from the wave generator.
## Noise is spent one point per eligible horde check, even on a quiet roll.
const ITEMS:=["scrap","steel","stew","meds","parts","cells"]
var noise:=0
var last_delta:=0.
var last_points:=1
var resolved:=-1
var offers:Array=[]
var stories:Array=[]
var length_days:int

func setup(c)->bool:
	offers.clear()
	var defs:Dictionary=c._cfg.expeditions
	if not c._numbers(defs,["window_days"]): return false
	if not defs.get("events") is Array or defs.events.size()<2 or not defs.get("offers") is Array or defs.offers.size()<2: return false
	length_days=int(defs.window_days)
	for o in defs.offers:
		if not o is Dictionary or not o.get("name") is String or o.get("item") not in ITEMS: return false
		if not c._numbers(o,["quantity","wood_cost","time","noise"],0) or o.quantity<1 or o.time>60 or o.noise>8: return false
	for e in defs.events:
		if not e is Dictionary or not e.get("name") is String or not e.get("text") is String or not e.get("choices") is Array or e.choices.size()!=2: return false
		for o in e.choices:
			if not o is Dictionary or not o.get("title") is String or o.get("item") not in ITEMS or o.get("cost") not in ["wood","food"]: return false
			if not c._numbers(o,["price","quantity"]) or not c._integer(o.get("noise")) or absf(o.noise)>8: return false
	# Fisher-Yates with local integer state. Both route choices differ, and
	# every story plays once before the same cycle can repeat.
	var rng:=posmod(int(c._seed),2147483646)+1
	stories=defs.events.duplicate(true)
	for i in range(stories.size()-1,0,-1):
		rng=(rng*48271)%2147483647
		var j:=rng%(i+1)
		var tmp=stories[i]
		stories[i]=stories[j]
		stories[j]=tmp
	var n:int=defs.offers.size()
	for cache in c.rules.caches:
		rng=(rng*48271)%2147483647
		var first:=rng%n
		rng=(rng*48271)%2147483647
		var second:=(first+1+rng%(n-1))%n
		offers.append([defs.offers[first],defs.offers[second]])
	return true

func window(c)->int:
	if not c._cfg.has("dawn"): return (int(c._day())-1)/length_days
	var start:=(int(c._cfg.dawn.council_day)-1)*1440+int(c._watch.dawn)
	return maxi(0,int(c._clock())-start)/(length_days*1440)

func refresh(c):
	var r:Dictionary=c.attention.projection(c)
	if last_points==r.points: return
	last_delta=r.percent-100.*last_points/(last_points+int(c.attention.rules.weight))
	last_points=r.points

func decide(c,cmd:Dictionary):
	if c._cfg.has("dawn") and not c.channel_open("council"): return
	var turn:=window(c)
	if turn!=cmd.window or resolved>=turn: return
	var o:Dictionary=stories[turn%stories.size()].choices[cmd.choice]
	if (c._wood if o.cost=="wood" else c._food)<o.price or c.stores[o.item]+o.quantity>c._cap:
		c._notice("Zu wenig Vorräte oder Lagerplatz.")
		return
	if o.cost=="wood": c._wood-=int(o.price)
	else: c._food-=int(o.price)
	c.stores[o.item]+=int(o.quantity)
	resolved=turn
	noise=maxi(0,noise+int(o.noise))
	refresh(c)
	c._notice("%s · +%d %s"%[o.title,o.quantity,c.rules.names[o.item]])
	c._event("loot",Vector2i.ZERO)

func send(c,cmd:Dictionary):
	var g:Dictionary=c._guards[cmd.person]
	if not g.hp or g.tower>=0 or g.cache>=0 or g.bonus_amount or c.searched[cmd.cache]: return
	for guard in c._guards.values():
		if guard.cache==cmd.cache:
			c._notice("Hier sucht bereits eine Wache.")
			return
	var o:Dictionary=offers[cmd.cache][cmd.choice-1]
	if c._wood<o.wood_cost:
		c._notice("Holz fehlt")
		return
	var point:Vector2i=c._point(c.rules.caches[cmd.cache].point)+Vector2i(0,2)
	if not c._grid.reachable(c._grid.point(c._next[cmd.person]),point): return
	c._apply({"type":"search","person":cmd.person,"cache":cmd.cache})
	if g.cache!=cmd.cache: return
	c._wood-=int(o.wood_cost)
	g.plan_index=cmd.choice
	g.prep=int(o.time)*20

func collect(c,g:Dictionary,cache:int):
	if g.plan_index==0: return
	var o:Dictionary=offers[cache][g.plan_index-1]
	g.bonus_item=o.item
	g.bonus_amount=int(o.quantity)
	g.bonus_source=cache
	noise+=int(o.noise)
	refresh(c)
	c._notice("%s · +%d %s"%[o.name,o.quantity,c.rules.names[o.item]])

func unload(c,i:int,g:Dictionary):
	if not g.bonus_amount or not g.hp or c._distance(i,c._entrance(c._sites[0]))>c._cfg.progression.return_mm: return
	var amount:=mini(g.bonus_amount,c._cap-int(c.stores[g.bonus_item]))
	if amount<=0: return
	c.stores[g.bonus_item]+=amount
	c._notice("%s · +%d %s"%[c._cfg.people[i].name,amount,c.rules.names[g.bonus_item]])
	g.bonus_amount-=amount
	if g.bonus_amount==0:
		g.bonus_item=""
		g.bonus_source=-1

func decorate(c,s:Dictionary):
	var turn:=window(c)
	s.return_mm=int(c._cfg.progression.return_mm)
	s.entrance=c._entrance(c._sites[0])
	s.search_ticks=int(c.rules.search_ticks)
	var story:Dictionary=stories[turn%stories.size()].duplicate(true)
	story.window=turn
	story.until=(turn+1)*length_days
	story.resolved=resolved==turn
	if c._cfg.has("dawn"):
		story.unlocked=c.channel_open("council")
		story.until+=int(c._cfg.dawn.council_day)
		story.minute=int(c._watch.dawn)
	s.opportunity=story
	s.risk.delta=last_delta
	s.risk.baseline=100./(1+int(c.attention.rules.weight))
	s.risk.enabled=c._tick>=c.attention.starts and c.completed<c.attention.nominal.size()
	# Show a countdown only when the quiet-time scheduler is actually running.
	# The risk itself remains visible for comparing growth and salvage plans.
	var a=c.attention
	if c.completed>=a.nominal.size() or a.history.size()>=a.rules.max_history or c._tick>=a.nominal.back().at:
		s.risk.status="finished"
	elif s.risk.enabled and (a.busy(c) or a.nominal[c.completed].at-c._tick<=a.rules.gap or (a.history.size() and c._tick<=a.history.back().at+(a.history.back().count-1)*int(a.rules.interval))):
		s.risk.status="waiting"
	for cache in s.caches:
		if not cache.empty: cache.offers=offers[cache.id].duplicate(true)

func save()->Dictionary:
	return {"noise":noise,"resolved":resolved,"delta":last_delta,"points":last_points}

func restore(c,s)->bool:
	# Loading a different seed must also rebuild its choice order.
	if not setup(c): return false
	if not s is Dictionary or not s.get("resolved") is int or not s.get("noise") is int or not s.get("points") is int: return false
	if not s.get("delta") is float or not is_finite(s.delta) or absf(s.delta)>100.: return false
	if s.resolved< -1 or s.resolved>window(c) or s.noise<0 or s.noise>8*(offers.size()+window(c)+1): return false
	if c._cfg.has("dawn") and not c.channel_open("council") and s.resolved!=-1: return false
	if s.points<1 or s.points>10000: return false
	var seen:={}
	for g in c._guards.values():
		if g.plan_index not in [0,1,2] or g.prep<0 or g.prep>1200: return false
		if g.plan_index and (g.cache<0 or g.prep>int(offers[g.cache][g.plan_index-1].time)*20): return false
		if g.plan_index==0 and g.prep: return false
		if not g.bonus_amount:
			if g.bonus_source!=-1 or g.bonus_item!="": return false
			continue
		if g.bonus_amount<0 or g.bonus_source<0 or g.bonus_source>=offers.size() or not c.searched[g.bonus_source] or seen.has(g.bonus_source): return false
		seen[g.bonus_source]=true
		var ok:=false
		for o in offers[g.bonus_source]:
			if g.bonus_item==o.item and g.bonus_amount<=o.quantity: ok=true
		if not ok: return false
	noise=s.noise
	resolved=s.resolved
	last_delta=s.delta
	last_points=s.points
	return true
