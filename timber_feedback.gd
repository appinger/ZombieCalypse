extends RefCounted
## Session-local decoration. Traversability and placed models belong to the
## authoritative grid and BarrierView. Undo is not a destruction event.
const Grid=preload("res://site_grid.gd")
var timber:MultiMesh
var dust:MultiMesh
var terrain
var previous:={}
var broken:={}
var falls:={}
var reclaimed:={}
var patches:={}
var _integrity:=-1
var _tick:=-1
var _dirty:=false
var _until:=-1.
var _stamp:=-1.

func _init(planks:MultiMesh,motes:MultiMesh,land):
	timber=planks
	dust=motes
	terrain=land

func _vertical(p:Vector2i,tiles:Dictionary)->bool:
	var along:=int(tiles.has(p+Vector2i.UP))+int(tiles.has(p+Vector2i.DOWN))
	return along>int(tiles.has(p+Vector2i.LEFT))+int(tiles.has(p+Vector2i.RIGHT))

func _patch(p:Vector2i,kind:String,tick:int,vertical:bool):
	var pos:=Vector3(p.x,terrain.height(p.x,p.y),p.y)
	patches[p]={"start":tick*.05,"kind":kind,"pos":pos,"vertical":vertical}
	_until=maxf(_until,tick*.05+.58)
	_dirty=true

func _sample(s:Dictionary,events:Array):
	var tick:int=s.tick
	if tick<_tick:
		previous.clear()
		broken.clear()
		falls.clear()
		reclaimed.clear()
		patches.clear()
		_integrity=-1
		_tick=-1
		_dirty=true
	var current:={}
	for piece in s.barriers: current[piece.pos]=piece
	for event in events:
		if event.tick<_tick or event.type!="breach": continue
		var p:=Vector2i(event.pos)
		if not previous.has(p) or current.has(p) or event.pos!=Vector2(p): continue
		var pos:=Vector3(p.x,terrain.height(p.x,p.y),p.y)
		var kind:String=previous[p].kind
		var height:=2.24 if kind=="gate" else (1.72 if kind=="palisade" else 1.14)
		falls[p]={"start":event.tick*.05,"height":height,"pos":pos,"vertical":_vertical(p,previous)}
		broken[p]=true
		_until=maxf(_until,event.tick*.05+2.25)
		_dirty=true
	for p in previous:
		if not current.has(p) or current[p].kind!=previous[p].kind:
			if patches.erase(p): _dirty=true
			# Cancelling a paid but unfinished section reclaims lumber. Stack
			# the boards for a moment without a breach, impact or debris.
			if not current.has(p) and previous[p].get("pending",false) and not falls.has(p):
				reclaimed[p]={"start":(tick-1)*.05,"vertical":_vertical(p,previous),
					"pos":Vector3(p.x,terrain.height(p.x,p.y),p.y)}
				_until=maxf(_until,tick*.05+.45)
				_dirty=true
	for p in current:
		var piece:Dictionary=current[p]
		if reclaimed.erase(p): _dirty=true
		if piece.get("pending",false): continue
		if broken.erase(p) or (previous.has(p) and previous[p].kind==piece.kind and previous[p].hp<piece.hp):
			falls.erase(p)
			_patch(p,piece.kind,tick-1,_vertical(p,current))
	previous=current
	if _integrity>=0 and s.get("integrity",0)>_integrity and not s.get("buildings",[]).is_empty():
		var center:=Grid.position(s.buildings[0])
		var key:=Vector2i(center)
		_patch(key,"tent",tick-1,false)
		patches[key].pos=Vector3(center.x-1.42,.09,center.y+1.54)
	_integrity=s.get("integrity",-1)
	_tick=tick

func draw(s:Dictionary,events:Array,time:float):
	if not s.has("barriers") or not s.has("tick"): return
	if s.tick!=_tick: _sample(s,events)
	if not _dirty and (_stamp==time or _stamp>=_until): return
	_stamp=time
	_dirty=false
	var count:=0
	var motes:=0
	for p in falls.keys():
		var part:Dictionary=falls[p]
		var age:float=time-part.start
		if age>=2.25:
			falls.erase(p)
			continue
		if age<-.00001: continue
		age=maxf(0.,age)
		var turn:=Basis(Vector3.UP,PI*.5 if part.vertical else 0.)
		for i in 4:
			if count>=timber.instance_count: break
			var duration:=.37+i*.033
			var slide:=clampf(age/duration,0.,1.)
			var bounce:=maxf(0.,age-duration)
			var lift:=.18*absf(sin(bounce*16.))*exp(-bounce*6.)
			var tilt:float=(1. if i%2 else -1.)*(PI*.5*slide*slide-lift)
			var orientation:=turn*Basis(Vector3.UP,(i-1.5)*.24*slide)*Basis(Vector3.RIGHT,tilt)
			var length:float=part.height*(1.-.134*i)
			var center:Vector3=part.pos+turn*Vector3((i-1.5)*.16,.077,0.)+orientation.y*length*.5
			var scale:=Vector3(.126,length,.114)*(1.-smoothstep(1.71,2.25,age))
			timber.set_instance_transform(count,Transform3D(orientation.scaled_local(scale),center))
			timber.set_instance_color(count,Color("82492e" if i%2 else "b68352").srgb_to_linear())
			count+=1
		for i in 12:
			if motes>=dust.instance_count: break
			var u:float=(age-.32-.018*i)/1.16
			if u<0. or u>=1.: continue
			var a:=i*2.4
			var pos:Vector3=part.pos+Vector3(cos(a)*(.12+u*.88)+u*.36,.08+u*(.68+.12*(i%3)),sin(a)*(.22+.64*u))
			var scale:=Vector3(.31,.18,.23)*sin(PI*u)
			dust.set_instance_transform(motes,Transform3D(Basis.IDENTITY.scaled(scale),pos))
			dust.set_instance_color(motes,Color("b89c71").srgb_to_linear())
			motes+=1
	for p in reclaimed.keys():
		var stack:Dictionary=reclaimed[p]
		var age:float=time-stack.start
		if age>=.45:
			reclaimed.erase(p)
			continue
		var turn:=Basis(Vector3.UP,PI*.5 if stack.vertical else 0.)
		var gather:=smoothstep(.0,.24,age)
		var fade:=1.-smoothstep(.21,.45,age)
		for i in 3:
			if count>=timber.instance_count: break
			var offset:=Vector3(0.,.07+i*.077*gather+sin(gather*PI)*.22,(i-1)*.23*(1.-gather))
			var size:=Vector3(.88,.079,.12)*fade
			timber.set_instance_transform(count,Transform3D(turn.scaled_local(size),stack.pos+turn*offset))
			timber.set_instance_color(count,Color("b68352").srgb_to_linear())
			count+=1
	for patch in patches.values():
		var turn:=Basis(Vector3.UP,PI*.5 if patch.vertical else 0.)
		var age:float=time-patch.start
		var gate:bool=patch.kind=="gate"
		for i in 2:
			if count>=timber.instance_count: break
			var t:=smoothstep(.085*i,.38+.1*i,age)
			var height:=1.1 if patch.kind in ["gate","palisade"] else .69
			var arrive:=Vector3(.49 if gate else 0.,height+.164*i,.152)
			var offset:=Vector3(i*.36,.08,.54).lerp(arrive,t)
			var orientation:=turn*Basis(Vector3.BACK,.08+.17*t)
			var size:=Vector3(.234 if gate else .673,.127,.066)
			timber.set_instance_transform(count,Transform3D(orientation.scaled_local(size),patch.pos+turn*offset))
			timber.set_instance_color(count,Color("d4a36a").srgb_to_linear())
			count+=1
	timber.visible_instance_count=count
	dust.visible_instance_count=motes
