extends RefCounted
## Extra groups are inserted only into the still-unspawned suffix. Existing
## enemies retain their IDs. Fixed objectives keep their original sequence.
var rules:Dictionary
var history:Array=[]
var quiet:=0
var rng:=1
var starts:=0
var nominal:Array=[]

func setup(c)->bool:
	rules=c._cfg.get("attention",{})
	if not c._numbers(rules,["threshold","distance_step","weight","extra","first_day","period","warning","gap","interval","max_history","fast_every","large_every"]): return false
	if rules.warning>=rules.gap: return false
	rng=posmod(c._seed,2147483646)+1
	nominal=c.horde.waves.duplicate(true)
	for wave in nominal:
		if wave.day>=rules.first_day:
			starts=wave.at
			break
	return starts>0

func projection(c,projected=null)->Dictionary:
	var count:int=c._sites.size()
	var furthest:=0
	var center:Vector2i=c._sites[0].pos
	for site in c._sites:
		var offset:Vector2i=(site.pos-center).abs()
		furthest=maxi(furthest,maxi(offset.x,offset.y))
	if projected is Vector2i:
		var offset:Vector2i=(projected-center).abs()
		furthest=maxi(furthest,maxi(offset.x,offset.y))
		count+=1
	var step:=int(rules.distance_step)
	var points:=count+(maxi(0,furthest-int(rules.threshold))+step-1)/step
	var noise:=int(c.expeditions.noise) if c.expeditions else 0
	points+=noise
	var warning:=0
	if history.size(): warning=maxi(0,int(history.back().at)-c._tick)
	var info:={"count":count,"points":points,"distance":furthest,"percent":100.0*points/(points+int(rules.weight)),
		"group":points+int(rules.extra),"warning":(warning+19)/20,"incoming":int(history.back().count) if warning else 0,
		"checks":history.size(),"next":(int(rules.period)-quiet+19)/20}
	if c.expeditions:
		info.noise=noise
		info.weight=int(rules.weight)
	return info

func _insert(c,index:int,at:int,n:int):
	var first:int=c.horde.waves[index].first
	for k in n:
		var kind:="walker"
		if (k+1)%int(rules.large_every)==0: kind="brute"
		elif (k+1)%int(rules.fast_every)==0: kind="runner"
		c.horde.plan.insert(first+k,{"kind":kind,"at":at+k*int(rules.interval),"wave":-2,"lead":k==0})
	for w in range(index,c.horde.waves.size()): c.horde.waves[w].first+=n
	history.append({"index":index,"at":at,"count":n})

func busy(c)->bool:
	# Slow lone patrols do not suppress the scheduled chance of a raid.
	for j in c.horde.living:
		if c.horde.next[j]>=0 and not (c.horde.incursions and c.horde.incursions.is_marching(j)): return true
	return false

func step(c):
	if c._tick<starts or c.completed>=nominal.size() or history.size()>=rules.max_history: return
	var wave:Dictionary=nominal[c.completed]
	if wave.at-c._tick<=rules.gap: return
	if history.size() and c._tick<=history.back().at+(history.back().count-1)*int(rules.interval): return
	if busy(c): return
	quiet+=1
	if quiet<int(rules.period): return
	quiet=0
	var info:=projection(c)
	if c.expeditions and c.expeditions.noise>0:
		c.expeditions.noise-=1
		c.expeditions.refresh(c)
	rng=(rng*48271)%2147483647
	if rng%(int(info.points)+int(rules.weight))>=info.points: return
	var at:=int(c._tick)+int(rules.warning)
	if at+int(info.group)*int(rules.interval)>=wave.at: return
	_insert(c,c.completed,at,info.group)
	c._event("alarm",Vector2i.ZERO)
	c._notice("Deine Siedlung wurde entdeckt! %d Infizierte in %d Sekunden."%[info.group,int(rules.warning)/20])

func save()->Dictionary:
	return {"history":history.duplicate(true),"quiet":quiet,"rng":rng}

func cleared(c)->int:
	# All previous raids had to clear before another was announced.
	if history.is_empty(): return 0
	var last:Dictionary=history.back()
	if c._tick<=last.at+(last.count-1)*int(rules.interval): return history.size()-1
	for j in c.horde.living:
		if c.horde.plan[j].wave==-2: return history.size()-1
	return history.size()

func restore(c,s,tick:int)->bool:
	if not s is Dictionary or not s.get("history") is Array or s.history.size()>rules.max_history: return false
	if not s.get("quiet") is int or not s.get("rng") is int: return false
	if s.quiet<0 or s.quiet>=rules.period or s.rng<1 or s.rng>=2147483647: return false
	quiet=s.quiet
	rng=s.rng
	var last:=starts
	for event in s.history:
		if not event is Dictionary or event.size()!=3: return false
		for k in ["index","at","count"]:
			if not event.get(k) is int: return false
		if event.index<1 or event.index>=nominal.size() or event.count<1 or event.count>256: return false
		if event.at>tick+rules.warning or event.at<=last or event.at<=nominal[event.index-1].at: return false
		last=event.at+event.count*int(rules.interval)
		if last>=nominal[event.index].at: return false
		_insert(c,event.index,event.at,event.count)
	return true
