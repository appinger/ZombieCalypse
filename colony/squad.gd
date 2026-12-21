extends RefCounted
## Persistent squad assignments and per-guard training. Movement uses the
## existing path fields and the same validation as an explicit move order.
const TALENTS:=["","scout","medic","stamina"]

static func valid(c,settings:Dictionary)->bool:
	if not c._numbers(settings,["escort_interval","escort_distance_mm","talent_rank","scout_bonus","endurance_mm","care_bonus"]): return false
	return settings.talent_rank<=5 and settings.escort_interval>0 and settings.escort_distance_mm>0

static func accepts(c,cmd:Dictionary)->bool:
	if not cmd.get("person") is int or not c._guards.has(cmd.person): return false
	match cmd.get("type"):
		"escort": return cmd.size()==3 and cmd.get("target") is int and cmd.target>=0 and cmd.target<c._x.size() and cmd.target!=cmd.person
		"training": return cmd.size()==3 and cmd.get("skill") in TALENTS and cmd.skill!=""
		"team": return cmd.size()==4 and cmd.get("include") is bool and cmd.get("number") is int and cmd.number in [1,2,3]
		"rally": return cmd.size()==2
	return false

static func apply(c,cmd:Dictionary):
	if not accepts(c,cmd): return
	var i:int=cmd.person
	var g:Dictionary=c._guards[i]
	match cmd.type:
		"team":
			var bit:=1<<(int(cmd.number)-1)
			g.groups=(g.groups|bit) if cmd.include else (g.groups & ~bit)
		"training":
			if c._rank(i)<c._cfg.squad.talent_rank:
				c._notice("Ausbildung ab Rang %d."%c._cfg.squad.talent_rank)
			elif g.talent=="":
				g.talent=cmd.skill
				c._notice("%s hat die Ausbildung abgeschlossen."%c._cfg.people[i].name)
		"rally":
			g.escort=-1
			c._order_guard({"type":"move","person":i,"point":c._entrance(c._sites[0])})
		"escort":
			if not g.hp: return
			if c._guards.has(cmd.target) and c._guards[cmd.target].escort==i: return
			c._order_guard({"type":"stop","person":i})
			g.escort=cmd.target
			c._notice("%s begleitet %s."%[c._cfg.people[i].name,c._cfg.people[cmd.target].name])

static func update(c,i:int,g:Dictionary):
	if g.escort<0 or g.tower>=0 or g.hp<=0 or g.cache>=0: return
	var rules:Dictionary=c._cfg.squad
	if (c._tick+i)%int(rules.escort_interval): return
	var cell:Vector2i=c._grid.point(c._next[g.escort])
	if c._distance(i,cell)<=rules.escort_distance_mm:
		if g.moving: c._order_guard({"type":"stop","person":i})
		return
	var best:=2147483647
	var choice:=cell
	for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var point:Vector2i=cell+offset
		if not c._grid.open(point): continue
		var distance:int=c._distance(i,point)
		if distance<best:
			best=distance
			choice=point
	if not g.moving or c._goal[i]!=c._grid.index(choice):
		c._order_guard({"type":"move","person":i,"point":choice})
