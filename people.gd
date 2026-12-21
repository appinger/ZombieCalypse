extends "res://wardrobe.gd"
const SiteGrid=preload("res://site_grid.gd")
const GuardPose=preload("res://guard_pose.gd")
const VARIANTS:=4
var town
var land
var cast:=[]
var _uniforms:Dictionary={}
var _citizens:=0
var _last_tick:=-1
var _last_snapshot:Dictionary={}
var _last_time:=-1.
var _last_mix:=-1.
var crowd
var observer:=Vector3.INF
var _last_observer:=Vector3.INF
var crowd_range:=42.
var _last_range:=0.
var _cargo:={}
var variants:={}
var tools:={}
var shade:=PlaneMesh.new()
var guard_ring:=PlaneMesh.new()
const JACKETS=["cf8327","316766","a44728","395675","b97436","36586a","284c52","453956","49644b","81402c"]
const FACES=["da9361","ae6943","efab76","996045","f2ae80","d99769","bf8057","de976d","aa704d","c5875a"]
const HAIR=["63361d","301c16","863519","35231b","80361c","68574a","362619","573327","2b201e","483525"]
const RAGS=["4c403b","594242","3e5350","494853","574a3b","38484f","6c4435"]
const DEAD=["9b9784","999781","918879","9b9686","8b8b76","979785"]

func _init(buildings,terrain):
	town=buildings
	land=terrain
	rng.seed=1212
	finish=ShaderMaterial.new()
	finish.shader=preload("res://character.gdshader")
	finish.set_shader_parameter("grain",town.materials.matte.get_shader_parameter("grain"))
	town.materials.character=finish
	var falloff:=GradientTexture2D.new()
	falloff.fill=GradientTexture2D.FILL_RADIAL
	falloff.fill_from=Vector2(.5,.5)
	falloff.fill_to=Vector2(1.,.5)
	falloff.gradient=Gradient.new()
	falloff.gradient.offsets=PackedFloat32Array([0.,.26,.62,1.])
	falloff.gradient.colors=PackedColorArray([Color(.052,.031,.023,.8),Color(.079,.045,.032,.63),Color(.083,.053,.04,.22),Color(.08,.05,.04,0.)])
	var shade_mat:=StandardMaterial3D.new()
	shade_mat.albedo_texture=falloff
	shade_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	shade_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.size=Vector2(1.02,.76)
	shade.material=shade_mat
	var ring_material:=ShaderMaterial.new()
	ring_material.shader=preload("res://guard_ring.gdshader")
	guard_ring.material=ring_material

func joint(parent: Node3D,p: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position=p
	return node


func spawn(a:Vector2,b:Vector2,id:int,sick:=false,carry:=false,heading:=0.,kind:="walker"):
	worn=sick
	var root:=joint(town.root,Vector3.ZERO)
	var contact:=MeshInstance3D.new()
	contact.mesh=shade
	contact.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	contact.position=v(0,.019,.035)
	root.add_child(contact)
	var pelvis:=joint(root,Vector3.UP*.83)
	var chest:=joint(pelvis,Vector3.ZERO)
	var heavy:=sick and kind=="brute"
	var fast:=sick and kind=="runner"
	var head:=joint(chest,v(0,.625,.04))
	if sick: head.position=v(.021 if id%2 else -.014,.526 if heavy else (.601 if fast else .566),.195 if heavy else .155)
	if fast:
		# The runner pitches forward even further when accelerating. Lift the
		# gaze at the neck while retaining the animated head shake and search.
		head.rotation.x=-.285
		head=joint(head,Vector3.ZERO)
	var c:String=THREADBARE.get(kind,RAGS)[id%4] if sick else JACKETS[id]
	var skin:String=PALLOR.get(kind,DEAD)[id%4] if sick else FACES[id]
	var pants:String=["34343a","433836","2c3941"][id%3] if sick else ["464249","574332","3e4950"][id%3]
	var size:float=[1.135,.956,1.02,.985][id%4] if sick else [1.,.946,.994,1.037,.96,1.044,1.053,.998,.98,1.025][id]
	var width:float=[.99,.78,.85,.82][id%4] if sick else [1.,.92,.98,1.03,.916,1.04,1.055,.94,.91,.98][id]
	if sick: width=(1.34 if heavy else (.76 if fast else .87))*[1.04,.98,1.02,.96][id%4]
	root.scale=Vector3.ONE*size
	chest.scale.x=width
	var expression:=infected_face(head,id,skin,c,kind) if sick else survivor(head,id,skin,HAIR[id],c)
	head.scale.x/=sqrt(width)
	torso(chest,id,sick,carry,c,skin,pants,kind)
	var limbs:=[]
	for s in [-1,1]:
		var thigh:=joint(pelvis,v(s*(.087 if sick else .112),0,0))
		# Knee and ankle pitch in the YZ plane. Scaling either of those axes
		# would lift the sole or push it through the ground as the knee bends.
		if heavy:
			thigh.position.x=.115*s
			thigh.scale.x=1.09
		elif sick:
			thigh.scale.x=.73 if fast else .84
		var knee:=joint(thigh,Vector3.DOWN*.414)
		var foot:=joint(knee,Vector3.DOWN*.382)
		var upper:=joint(chest,v(s*.24,.49 if not sick else .463,0))
		if sick:
			upper.scale=v(1.,1.07,1.11) if heavy else v(.81,1.13 if fast else 1.06,.78)
		var elbow:=joint(upper,Vector3.DOWN*.285)
		leg(thigh,knee,foot,s,sick,pants)
		arm(upper,elbow,s,sick,carry,id,c,skin,kind)
		limbs.append([thigh,knee,foot,upper,elbow])
	cast.append({"root":root,"hips":pelvis,"body":chest,"head":head,"sides":limbs,
		"id":id,"start":a,"end":b,"sick":sick,"load":carry,"heading":heading,"expression":expression})

func _add_citizen(person:Dictionary):
	spawn(person.pos,person.pos,person.id)
	var actor:Dictionary=cast.back()
	actor.root.name=person.get("name","Settler")
	actor.cargo=MeshInstance3D.new()
	actor.body.add_child(actor.cargo)
	actor.cargo.material_override=finish
	actor.cargo.visible=false
	actor.goods=""
	actor.task=""
	actor.effort=0.
	actor.outfit=MeshInstance3D.new()
	actor.body.add_child(actor.outfit)
	actor.outfit.material_override=finish
	actor.costume=""
	actor.tool=MeshInstance3D.new()
	actor.sides[1][4].add_child(actor.tool)
	actor.tool.material_override=finish
	actor.tool.visible=false
	# Only the torso prop is extra. Reuse the right hand's tool slot
	# for both the short pencil and the long wooden spoon.
	actor.workpiece=MeshInstance3D.new()
	actor.body.add_child(actor.workpiece)
	actor.workpiece.material_override=finish
	actor.workpiece.hide()
	actor.line=MeshInstance3D.new()
	town.root.add_child(actor.line)
	actor.line.visible=false
	actor.line.mesh=BoxMesh.new()
	var thread:=StandardMaterial3D.new()
	thread.albedo_color=Color("c2b9a2")
	actor.line.material_override=thread
	if not person.get("guard",{}).is_empty():
		actor.patrol=GuardPose.new(actor)
		# Follow the animated feet, including sleep visibility and tower height.
		var marker:=MeshInstance3D.new()
		marker.mesh=guard_ring
		marker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.position.y=.045
		marker.hide()
		actor.root.add_child(marker)
		actor.guard_ring=marker

func build_colony(snapshot:Dictionary):
	# All resources are built once. A citizen recruited during play only
	# needs to join the cast; animation never allocates meshes or geometry.
	_cargo=make_cargo()
	_make_tools()
	_uniforms=make_uniforms()
	for person in snapshot.people: _add_citizen(person)
	_citizens=cast.size()
	for zombie in snapshot.zombies: _infected(zombie,snapshot.tick)
	# Bake the remaining appearance variants before the player takes control.
	# In a horde only duplicate articulated transforms. Mesh buffers stay shared.
	if snapshot.has("wave"):
		for strain in ["walker","runner","brute"]:
			for j in VARIANTS:
				if variants.has(strain+str(j)): continue
				_infected({"pos":Vector2.ZERO,"kind":strain,"id":j},snapshot.tick)
				var template:Dictionary=cast.pop_back()
				template.root.hide()
	animate_colony(snapshot,0.)

func animate_colony(snapshot:Dictionary,time:float,alpha:=1.):
	# Frozen frames reuse an immutable snapshot. Interpolated frames of the
	# same tick still need a full pose when either the clock or blend changes.
	if time==_last_time and alpha==_last_mix and snapshot.tick==_last_tick and is_same(snapshot,_last_snapshot) and observer==_last_observer and crowd_range==_last_range:
		if snapshot.people.size()==_citizens and cast.size()==_citizens+snapshot.zombies.size(): return
	while snapshot.people.size()<_citizens:
		_citizens-=1
		var leaving:Dictionary=cast.pop_at(_citizens)
		leaving.line.queue_free()
		leaving.root.queue_free()
		_last_tick=-1
	while snapshot.people.size()>_citizens:
		_add_citizen(snapshot.people[_citizens])
		var arriving:Dictionary=cast.pop_back()
		cast.insert(_citizens,arriving)
		_citizens+=1
	var tick:int=snapshot.tick
	while cast.size()<_citizens+snapshot.zombies.size():
		_infected(snapshot.zombies[cast.size()-_citizens],tick)
	var changed:=tick!=_last_tick
	_last_observer=observer
	_last_range=crowd_range
	if crowd: crowd.start(snapshot.zombies.size())
	var mix_pos:=clampf(alpha,0.,1.)
	for i in cast.size():
		var actor:Dictionary=cast[i]
		var sick:bool=actor.sick
		if sick and actor.get("expired",false): continue
		var state:Dictionary=snapshot.zombies[i-_citizens] if sick else snapshot.people[i]
		if sick:
			var dead:int=state.get("death",-1)
			if not (state.get("hp",1)>0 or (dead>=0 and tick-dead<64)):
				actor.root.visible=false
				if not actor.get("expired",false) and state.get("wave",-1)!=-1 and not actor.get("template",false):
					for child in actor.root.get_children(): child.queue_free()
					cast[i]={"root":actor.root,"expired":true,"sick":true}
				continue
		else:
			actor.line.visible=false
			actor.root.visible=state.state not in ["sleep","sheltered"]
			if not actor.root.visible: continue
		if changed or not actor.has("next"):
			_sample(actor,state,snapshot)
		var here:Vector2=actor.prev.lerp(actor.next,mix_pos)
		var heading:=lerp_angle(actor.angle0,actor.heading,mix_pos)
		var ph:=lerpf(actor.phase0,actor.phase,mix_pos)
		var walk:=lerpf(actor.walk0,actor.walk,mix_pos)
		if sick and state.get("ability","")!="":
			var duration:=maxf(1.,state.get("ability_duration",1))
			actor.ability=state.ability
			actor.intensity=clampf(1.-(state.get("ability_ticks",0)-mix_pos)/duration,0.,1.)
		elif sick:
			actor.ability=""
		else:
			actor.weight=lerpf(actor.weight0,actor.weight1,mix_pos)
			actor.effort=lerpf(actor.effort0,actor.effort1,mix_pos)
			actor.lift=lerpf(actor.lift0,actor.lift1,mix_pos)
			actor.progress=lerpf(actor.progress0,actor.progress1,mix_pos)
			actor.turn=lerpf(actor.turn0,actor.turn1,mix_pos)
			actor.brake=lerpf(actor.brake0,actor.brake1,mix_pos)
		if sick:
			if crowd and state.hp>0 and (state.wound<0 or tick-state.wound>8) and state.swing<0:
				var pos:=Vector3(here.x,land.height(here.x,here.y),here.y)
				var radius:=crowd_range if actor.root.visible else crowd_range-3.
				if observer.distance_squared_to(pos)>radius*radius:
					if actor.root.visible: actor.root.hide()
					crowd.pose(actor,pos,heading,ph,walk)
					continue
			if not actor.root.visible: actor.root.show()
		_pose(actor,here,heading,time+actor.id*1.641+2.6,ph,walk,false)
		if sick: _infected_pose(actor,state,time,snapshot.get("windup",10))
		else:
			_occupation(actor,state,snapshot,time,mix_pos)
			if actor.has("patrol"):
				var patrol:GuardPose=actor.patrol
				if actor.get("held",-1)!=patrol.gear:
					actor.held=patrol.gear
					actor.tool.mesh=tools[["guard","elite","pulse"][patrol.gear]]
				patrol.animate(actor,state,tick-1.+mix_pos,mix_pos)
	_last_tick=tick
	_last_snapshot=snapshot
	_last_time=time
	_last_mix=alpha
	if crowd: crowd.finish()

func _sample(actor:Dictionary,state:Dictionary,snapshot:Dictionary):
	var tick:int=snapshot.tick
	var cold:=_last_tick<0 or tick<_last_tick or not actor.has("next")
	var steps:=clampi(tick-_last_tick,1,6)
	var sick:bool=actor.sick
	var pos:Vector2=state.pos
	var direction:Vector2=state.direction
	actor.prev=pos if cold else actor.next
	actor.next=pos
	var desired:float=actor.heading if direction.length_squared()<.001 else atan2(direction.x,direction.y)
	actor.angle0=desired if cold else actor.heading
	actor.heading=lerp_angle(actor.angle0,desired,1.-pow(.75 if sick else (.73 if state.get("amount",0)>0 else .64),steps))
	actor.walk0=0. if cold else actor.walk
	actor.walk=move_toward(actor.walk0,1. if state.walking else 0.,steps*(.27 if sick else .195))
	actor.phase0=actor.id*1.86 if cold else actor.phase
	var stride:float=(1.03 if actor.get("strain","")=="runner" else (.89 if actor.get("strain","")=="brute" else .72)) if sick else _stride(actor)
	if sick and state.get("stride_mm",0)>90:
		stride*=1.+.22*smoothstep(90.,180.,state.stride_mm)
	actor.phase=actor.phase0+actor.prev.distance_to(pos)*TAU/(stride*actor.root.scale.y)
	if sick: return
	actor.turn0=0. if cold else actor.turn1
	actor.turn1=clampf(angle_difference(actor.angle0,desired),-1.6,1.6) if state.walking else 0.
	# Patrols expose the actual detached route. Start settling weight before
	# the next corner. Other residents supply just the incoming direction:
	# in that case anticipate the new heading during snapshot interpolation.
	var approach:=0.
	if state.walking and state.has("route") and not state.route.is_empty():
		var corner:Vector2=state.route[0]
		var distance:=pos.distance_to(corner)
		if distance<.74:
			var ease:=1.-smoothstep(.06,.74,distance)
			if state.route.size()>1:
				var after:Vector2=state.route[1]-corner
				var change:=angle_difference(desired,atan2(after.x,after.y))
				approach=ease*smoothstep(.35,1.67,absf(change))
				actor.turn1=clampf(actor.turn1+clampf(change,-1.6,1.6)*ease*.73,-1.6,1.6)
			else: approach=.83*ease
	actor.brake0=0. if cold else actor.brake1
	actor.brake1=move_toward(actor.brake0,maxf(approach,smoothstep(.4,1.62,absf(actor.turn1))),steps*.34)
	if state.walking: actor.phase+=absf(angle_difference(actor.angle0,actor.heading))*.112*TAU/stride
	if cold: actor.plants=[Vector2.INF,Vector2.INF]
	# Record each heel contact exactly where it crossed the terrain between
	# snapshots. The planted foot stays there as the pelvis turns above it.
	if state.walking and actor.phase>actor.phase0:
		var forward:Vector2=actor.prev.direction_to(pos)
		var across:=Vector2(forward.y,-forward.x)
		for j in 2:
			var start:float=actor.phase0/TAU+.5*j-.25
			var finish_phase:float=actor.phase/TAU+.5*j-.25
			if floorf(start)==floorf(finish_phase) and actor.plants[j].is_finite(): continue
			var u:float=(floorf(finish_phase)-start)/(finish_phase-start)
			var step:Vector2=actor.prev.lerp(pos,u)
			actor.plants[j]=step+(forward*stride*.233+across*(j*2-1)*.112)*actor.root.scale.y
	elif not state.walking:
		actor.plants[0]=Vector2.INF
		actor.plants[1]=Vector2.INF
	actor.progress0=state.get("progress",0.) if cold or actor.action!=state.state else actor.progress1
	actor.progress1=state.get("progress",0.)
	if not actor.has("patrol"): _work_sample(actor,state,snapshot,cold,steps)
	actor.action=state.state
	var role:String=state.get("role","")
	if role=="guard" and state.guard.gear: role="pulse" if state.guard.gear==2 else "elite"
	if actor.costume!=role:
		actor.costume=role
		actor.outfit.mesh=_uniforms.get(role)
		actor.outfit.visible=_uniforms.has(role)
	actor.exhausted=state.state=="injured" or (not state.get("guard",{}).is_empty() and state.guard.hp==0)
	actor.lift0=state.get("lift",0.) if cold else actor.lift1
	actor.lift1=state.get("lift",0.)
	if actor.has("patrol"): actor.patrol.sample(state,snapshot,cold,steps)
	actor.weight0=0. if cold else actor.weight1
	actor.weight1=move_toward(actor.weight0,1. if state.amount>0 and state.state!="split" else 0.,steps*.24)
	actor.effort0=0. if cold else actor.effort1
	actor.effort1=move_toward(actor.effort0,1. if state.state in ["harvest","build","split"] else 0.,steps*.22)
	if state.state=="split": actor.task="split"
	if state.state=="harvest": actor.task=state.get("task",state.job)
	if state.state=="build": actor.task="build"
	var goods:String=state.cargo if state.amount>0 and state.state!="split" else ""
	if goods!=actor.goods:
		actor.goods=goods
		actor.load=_cargo.has(goods)
		actor.cargo.visible=actor.load
		if actor.load:
			actor.hand_goods=goods
			actor.cargo.mesh=_cargo[goods]

func _stride(actor:Dictionary)->float:
	return 1.208+.044*sin(actor.id*2.27)

func _work_sample(a:Dictionary,s:Dictionary,snapshot:Dictionary,cold:bool,steps:int):
	# Retain the last active stroke while lowering the arms. Store only
	# detached values so cancelled orders never dereference a removed site.
	var working:bool=s.state in ["split","harvest","build"]
	var offset:=Vector2.ZERO
	var face:=0.
	var u:float=a.progress1
	if working:
		a.stroke=s.state
		a.stroke_task=s.get("task","")
		a.stroke_phase=u
		a.bed=false
		var index:int=s.get("target",-1)
		if s.state=="split" and index>=0 and index<snapshot.buildings.size():
			face=smoothstep(.0,.18,u)*(1.-smoothstep(.83,1.,u))
			offset=(SiteGrid.position(snapshot.buildings[index])+Vector2(-1.63,2.42)-s.pos)*face
		elif s.state=="harvest" and a.stroke_task=="food" and index>=snapshot.get("sources",[]).size():
			index-=snapshot.get("sources",[]).size()
			if index<snapshot.buildings.size():
				a.bed=true
				face=smoothstep(.0,.35,u)*(1.-smoothstep(.65,1.,u))
				offset=(SiteGrid.position(snapshot.buildings[index])+Vector2(.84 if s.id%2 else -.84,1.91)-s.pos)*face
	elif cold:
		a.stroke=""
		a.stroke_task=""
		a.stroke_phase=0.
		a.bed=false
	a.offset0=offset if cold else a.offset1
	a.offset1=a.offset0.move_toward(offset,.125*steps)
	a.face0=face if cold else a.face1
	a.face1=move_toward(a.face0,face,.15*steps)

func shot_socket(shot:Dictionary)->Vector3:
	var i:int=shot.shooter
	if i>=0 and i<_citizens:
		var a:Dictionary=cast[i]
		if a.get("release_tick",-1)==shot.start:
			return a.release_point
	return Vector3(shot.origin)*.001

func build():
	spawn(Vector2(-9.9,4.32),Vector2(.23,5.21),0,false,true)
	spawn(Vector2(-1.86,2.13),Vector2(.44,7.12),1)
	spawn(Vector2(5.85,-2.62),Vector2(5.89,5.13),2,false,true)
	spawn(Vector2(7.76,6.12),Vector2(1.52,6.01),3)
	spawn(Vector2(-5.45,5.84),Vector2(-5.45,5.84),4,false,false,.77)
	spawn(Vector2(-3.19,6.83),Vector2(-3.19,6.83),5,false,false,-1.62)
	spawn(Vector2(-12.2,4.8),Vector2(-15.84,5.1),6)
	for i in 11:
		var col := i%3
		var row := i/3
		var x := 1.34+col*1.8+row*.43+sin(i*4.1)*.39
		var z := 12.64+row*2.08+.5*cos(i*7.9)
		spawn(Vector2(x,z+1.25),Vector2(x-.58,z),i,true)


func animate(time:float):
	for actor in cast:
		var sick:bool=actor.sick
		var id:int=actor.id
		var a:Vector2=actor.start
		var b:Vector2=actor.end
		var t:=time+id*1.641+2.6
		var speed:=.345+id*.015 if sick else 1.29
		var span:=a.distance_to(b)
		var walk:=0.
		var facing:float=actor.heading
		var here:=a
		if span>.01:
			var u:=fposmod(t*speed/span,2.)
			var leg_time:=1.-absf(u-1.)
			here=a.lerp(b,leg_time)
			var ease:=minf(.17,.43/span)
			var turn:=smoothstep(1.-ease,1.+ease,u)+smoothstep(2.-ease,2.+ease,u)+smoothstep(-ease,ease,u)-1.
			facing=atan2(b.x-a.x,b.y-a.y)+turn*PI
			walk=smoothstep(.0,ease*.68,minf(leg_time,1.-leg_time))
			if sick:
				facing=PI+.175*sin(t*.71)-.22*clampf(2.-here.x,-1.,1.)
				walk*=signf(1.-u)
		var heavy:=sick and id%4==0
		var ph:float=t*speed*TAU/((.74 if heavy else .61) if sick else _stride(actor))/actor.root.scale.y
		_pose(actor,here,facing,t,ph,walk,true)

func _pose(actor:Dictionary,here:Vector2,facing:float,t:float,ph:float,walk:float,demo:bool):
	var root_node:Node3D=actor.root
	var hips:Node3D=actor.hips
	var chest:Node3D=actor.body
	var head:Node3D=actor.head
	var expression:Node3D=actor.expression
	var id:int=actor.id
	var sick:bool=actor.sick
	var heavy:bool=sick and actor.get("strain","brute" if id%4==0 else "")=="brute"
	var weight:float=float(actor.load) if demo else actor.get("weight",0.)
	if not sick: walk=smoothstep(.0,1.,walk)
	var turn:float=actor.get("turn",0.) if not sick else 0.
	var brake:float=actor.get("brake",0.) if not sick else 0.
	var effort:float=actor.get("effort",0.)
	var task:String=actor.get("task","")
	var wave:=sin(t*(4.7+id*.19))
	var reach_work:=effort*(.55+.45*wave)
	var bob:float
	var ground:float=land.height(here.x,here.y)
	if demo and id==6 and not sick: ground=lerpf(ground,.142,smoothstep(13.45,13.85,-here.x))
	root_node.position=Vector3(here.x,ground,here.y)
	root_node.rotation.y=facing
	var rest:=.769
	var idle:=0.
	var lean:=0.
	var stance:=0.
	var inhale:=0.
	var glance:=0.
	var shift:float
	if sick:
		bob=sin(t*2.87)*.005+(.018+.019*cos(ph*2.))*absf(walk)
		shift=.022*sin(ph)*absf(walk)
		if actor.get("ability","")=="warn": rest-=.113*smoothstep(0.,.45,actor.intensity)
	else:
		# The fixed phase belongs to the individual. Feet stay planted while
		# weight shifts and eyes/head move between brief points of interest.
		idle=(1.-walk)*(1.-maxf(effort,weight))
		var phase:=float(id)*2.39996
		inhale=sin(t*(1.71+float(id%4)*.11)+phase)
		stance=(.047+.027*sin(phase))*(1. if id%2==0 else -1.)*idle
		lean=idle*(.69*sin(t*.54+phase)+.31*sin(t*.95-phase))
		var watch:=1. if actor.get("costume","") in ["guard","elite","pulse"] else .57
		glance=idle*watch*(smoothstep(.47,.9,sin(t*.94+phase))-.82*smoothstep(.57,.91,cos(t*.74-phase)))
		bob=.004*sin(t*2.35)+walk*(.021*cos(ph*2.-.24)-.012*weight)
		rest=lerpf(.872,.817,walk)-.006*absf(lean)-.018*absf(turn)
		shift=.032*cos(ph-.12)*walk+.028*lean
		chest.position.y=.0042*inhale
		rest-=effort*(.25 if task=="food" else .067)+reach_work*.06
	rest-=.046*brake
	hips.position=Vector3(shift,rest+bob,0.)
	if sick:
		var shake:=sin(t*2.9)+.18*sin(t*9.3)
		var twitch:=pow(maxf(0.,sin(t*1.98)),10.)*sin(t*10.)
		chest.rotation=Vector3((.34 if heavy else .56)+.049*shake,.14*sin(ph)*walk+.067*sin(t*.83),.09*cos(ph*.55)+.08*sin(t*1.12))
		head.rotation=Vector3((-.19 if heavy else -.37)+.15*twitch,.24*sin(t*.77)+.18*twitch,.135*sin(ph*.67)+.065)
		expression.rotation.x=.075+.058*sin(t*2.27)+.14*twitch
	else:
		var twist:=.121*sin(ph-.32)*walk*(1.-weight*.66)
		chest.rotation=Vector3(.033+.063*walk-.063*weight+.013*inhale+.014*sin(2.*ph-.36)*walk,twist-stance*1.65+.083*glance,-.055*cos(ph-.21)*walk+.035*lean)
		head.rotation=Vector3(-.046+.029*sin(t)-.012*sin(ph*2.)*walk+.035*absf(glance),.127*sin(t*1.22)*(1.-walk*.7)-twist*.73+.318*glance,.028*cos(t*.85)+.031*cos(ph-.14)*walk-.042*lean)
		if not demo:
			var acceleration:float=actor.walk-actor.walk0
			chest.rotation+=Vector3(.34*acceleration-.19*brake,.18*turn,-.091*turn)
			head.rotation.y+=.21*turn
		if effort>0.:
			chest.rotation.x+=effort*(.69 if task=="food" else .27)+reach_work*.21
			chest.rotation.y+=wave*.19*effort
			head.rotation.x+=effort*.26
		var blink:=fposmod(t,3.04+.34*(id%5))
		expression.scale.y=1.-.94*smoothstep(.0,.067,blink)*(1.-smoothstep(.067,.17,blink))
	var stride_length:=_stride(actor) if not sick else (.185 if heavy else .153)
	var sides:Array=actor.sides
	for j in 2:
		var cycle:=ph+PI*j
		var side:=j*2-1
		var limb:Array=sides[j]
		var thigh_joint:Node3D=limb[0]
		var knee:Node3D=limb[1]
		var foot:Node3D=limb[2]
		var upper:Node3D=limb[3]
		var elbow:Node3D=limb[4]
		var swing:float
		var z:float
		var lateral:=0.
		var roll:float
		if sick:
			swing=maxf(0.,cos(cycle))*absf(walk)
			z=stride_length*walk*asin(sin(cycle))*2./PI
			roll=-swing*.18
		else:
			# Heel contact at 0, toe-off at 0.5. During stance the ankle travels
			# backwards at body speed. Cubic return matches both tangents.
			var phase:=fposmod(cycle/TAU-.25,1.)
			var flight:=clampf(phase*2.-1.,0.,1.)
			z=stride_length*walk*(.25-phase+smoothstep(.0,1.,flight))+stance*side
			swing=pow(maxf(0.,sin(PI*flight)),1.6)*walk
			roll=walk*(.39*exp(-pow((phase-.61)/.119,2.))-.16*cos(phase*TAU)*pow(maxf(0.,cos(phase*TAU)),6.))
			if not demo and phase<.65 and actor.plants[j].is_finite():
				var plant:Vector2=(actor.plants[j]-here).rotated(facing)/root_node.scale.y
				var lock:=walk*smoothstep(.0,.08,phase)*(1.-smoothstep(.42,.65,phase))
				lateral=lock*(plant.x-side*.112-shift)
				z=lerpf(z,plant.y,lock)
		var p:Vector3=root_node.to_global(Vector3(side*.112+lateral+shift,0,z))
		var ankle:float=.098+swing*(.054 if sick else .106)+(land.height(p.x,p.z)-ground)/root_node.scale.y
		if not sick: ankle+=maxf(0.,roll)*.163+maxf(.0,-roll)*.086
		if demo and id==6 and not sick and here.x< -13.45: ankle=.098+swing*.106
		var down:float=hips.position.y-ankle
		var tilt:=atan2(lateral,down)
		if lateral!=0.: down=Vector2(lateral,down).length()
		var d:=clampf(Vector2(z,down).length(),.1,.79599)
		var bend:=acos(clampf((d*d-.414*.414-.382*.382)/(2.*.414*.382),-1.,1.))
		var thigh:float=-atan2(z,down)-atan2(.382*sin(bend),.414+.382*cos(bend))
		# Counter-rotate each ankle so its sole stays level. Spread the
		# resting feet a little and turn the toes out as the stride ends.
		var spread:=0. if sick else (side*(.041+.015*cos(id*1.917))*idle-lean*.028)/maxf(.56,down)
		knee.rotation.x=bend
		if lateral!=0.:
			var pivot:=Basis(Vector3.BACK,tilt+spread)
			thigh_joint.basis=pivot*Basis(Vector3.RIGHT,thigh)
			foot.basis=Basis(Vector3.RIGHT,-bend-thigh)*pivot.transposed()*Basis.from_euler(Vector3(roll,side*.16*idle,0.))
		else:
			thigh_joint.rotation=Vector3(thigh,0.,spread)
			foot.rotation=Vector3(-bend-thigh+roll,side*.16*idle,-spread)
		if sick:
			var stride:=sin(cycle)*walk
			var drag:=j==id%2
			var grope:=pow(maxf(0.,sin(t*.72+side)),3.)
			var lift:=chest.rotation.x*-.58+(.09 if drag else -.33)+.21*stride-.72*grope+.11*sin(t*2.1+side)
			upper.rotation=Vector3(lift,upper.rotation.y,side*(.153+.046*sin(t*1.7)))
			elbow.rotation.x=(-.19 if drag else -.44)+.12*sin(t*1.9+side)-.25*grope
		else:
			var gesture:=smoothstep(.47,.92,sin(t*(.67+.025*(id%5))+id*1.34))*idle if j==id%2 else 0.
			var arm_wave:=sin(cycle-.17)*walk*(1.-.53*brake)
			var settle:=1. if id%3==0 else -.42
			upper.rotation=Vector3(.112+.4*arm_wave+.13*gesture*settle+.027*sin(t*2.3+side)+side*stance,side*(.11*idle-.42*gesture),side*(.131+.172*gesture+.024*cos(cycle)*walk+.016*inhale))
			elbow.rotation=Vector3(-.315-.21*walk+.152*sin(cycle-.58)*walk-gesture*(.91 if id%3==0 else .6)+.04*lean,0.,0.)
			if effort>0.:
				var forward:=(-.73 if task=="food" else -1.)+sin(t*5.2+side)*.32
				upper.rotation=upper.rotation.lerp(Vector3(forward,0,side*.11),effort)
				elbow.rotation.x=lerpf(elbow.rotation.x,-.43-.39*cos(t*5.2+side),effort)
			if actor.get("exhausted",false): chest.rotation.x=.74
			if weight>0. and demo:
				upper.rotation=upper.rotation.lerp(Vector3(-.25+.014*sin(2.*ph)*walk,0,side*.19),weight)
				elbow.rotation.x=lerpf(elbow.rotation.x,-1.25 if actor.get("goods","")=="wood" else -1.41,weight)
	if not sick and not demo and (actor.load or weight>0.):
		var grip:=Vector3(.194,.216,.345) if actor.get("hand_goods","")=="wood" else Vector3(.254,.221,.374)
		var center:=Vector3.ZERO
		for j in 2:
			var spot:=Vector3(grip.x*(j*2-1),grip.y,grip.z)
			GuardPose.reach(sides[j],spot,Vector3((j*2-1)*.52,-1.,-.3),weight)
			center+=GuardPose.grip(sides[j])-spot
		# The inventory tick owns visibility. Raise the newly received bundle
		# with the hands rather than letting it hover at chest height.
		actor.cargo.position=center*.5

func _make_tools():
	worn=false
	# Held props share the guard's hand pivot and are baked only once.
	stroke([v(0,505,-150),v(0,327,-49),v(0,135,0),v(0,0,0),v(0,-135,0),v(0,-327,-49),v(0,-505,-150)],[9,19,23,21,23,19,9],"b67c40",LEATHER)
	stroke([v(0,-91,0),v(0,91,0)],[28],"68402a",LEATHER)
	tools.guard=to_mesh()
	for kind in ["elite","pulse"]:
		stroke([v(-362,0,-103),v(-166,0,37),v(0,0,72),v(161,0,37),v(362,0,-103)],[12,24,31,24,12],"b58954",LEATHER)
		stroke([v(0,0,-86),v(0,0,167)],[35,28],"513528",LEATHER)
		if kind=="pulse": pad(v(0,36,82),v(33,16,56),"68ecdb",SHINE)
		tools[kind]=to_mesh()
	stroke([v(0,-267,-132),v(0,-267,392)],[21,24],"975f36",LEATHER)
	pad(v(0,-274,368),v(62,108,52),"77827e",BRASS)
	pad(v(0,-355,374),v(69,22,65),"bdc6b8",BRASS)
	tools.split=to_mesh()
	stroke([v(0,-264,-190),v(0,-271,574)],[17,15],"945927")
	pad(v(0,-332,559),v(97,64,16),"575f60",BRASS)
	tools.garden=to_mesh()
	stroke([v(0,-261,-153),v(0,-865,448),v(0,-1550,839),v(0,-2220,990)],[21,17,11,6],"a37944")
	oval(v(0,-425,128),v(61,62,47),"493e33",BRASS)
	tools.fishery=to_mesh()
	stroke([v(0,-269,-78),v(0,-269,247)],[18,24],"b58249")
	pad(v(0,-289,240),v(56,76,45),"697579",BRASS)
	tools.build=to_mesh()
	_field_journal()
	tools.journal=to_mesh()
	stroke([v(0,-89,0),v(0,-71,0),v(0,104,0)],[1,8,8],"e9a63d",LEATHER,6)
	stroke([v(0,-92,0),v(0,-85,0)],[1,4],"362e24",LEATHER,6)
	stroke([v(0,87,0),v(0,103,0),v(0,106,0)],[9,9,7],"913528",LEATHER,6)
	tools.pencil=to_mesh()
	loft([[-86,1,1],[-85,83,83],[-66,110,110],[-21,133,133],[26,142,142],[30,137,137],[28,132,132],[12,129,129]],"357171",BRASS,1.,20)
	loft([[9,140,140],[13,144,144],[20,144,144],[23,140,140]],"ffdc8c",BRASS,1.,20)
	oval(v(0,9,0),v(129,9,129),"d78130",CLOTH,0.,0.,18)
	for i in 8:
		var phase:=TAU*i/8.
		oval(v(89*sin(phase),16,89*cos(phase)),v(21,8,15),["e7b84d","729034","b63720"][i%3],CLOTH,0.,0.,7)
	tools.bowl=to_mesh()
	oval(v(0,-129,0),v(24,41,11),"8f512c",LEATHER,.0,.13)
	stroke([v(0,-114,0),v(0,92,0),v(0,106,0)],[10,14,9],"ac6b38",LEATHER)
	tools.spoon=to_mesh()

func _field_journal():
	# The binding, paper leaves and drawn lines share one baked mesh.
	pad(v(0,-14,0),v(161,9,119),"205855",LEATHER)
	pad(v(0,0,0),v(155,9,113),"e8ca85")
	for s in [-1,1]:
		pad(v(s*77,10,0),v(74,5,111),"fee7b3")
		for i in 6:
			pad(v(s*78,16,76-i*29),v(41+i%3*8,1,2),"927353")
		pad(v(s*151,-24,0),v(5,2,111),"d8aa58",BRASS)
		pad(v(0,-24,s*107),v(151,2,4),"d8aa58",BRASS)
	pad(v(0,-23,0),v(46,4,46),"da9f4f",BRASS,0.,0.)
	pad(v(0,-28,0),v(37,3,37),"205855",LEATHER)
	for s in [-1,1]:
		stroke([v(0,-33,29*s),v(14*s,-33,0),v(0,-33,-29*s)],[4],THREAD,CLOTH,6)
	stroke([v(-9,17,89),v(-7,17,0),v(-3,18,-132),v(7,-7,-154)],[6],"a53d2a")

func _handwork(a:Dictionary,t:float,cooking:bool):
	# Solve the wrists from the work surface each frame. Hands, spoon and
	# pencil then follow the same breathing and head-turn cycle as the torso.
	var time:float=t+a.id*1.633
	var piece:MeshInstance3D=a.workpiece
	var tool:MeshInstance3D=a.tool
	var left:Vector3
	var tip:Vector3
	var shaft:Vector3
	var glance:=smoothstep(.59,.94,cos(time*1.23))
	a.body.rotation.x=.114+.026*sin(time*2.39)
	a.head.rotation.x=.686-.597*glance+.037*cos(time*3.1)
	a.head.rotation.y=glance*.32-.08+.067*sin(time*1.9)
	if cooking:
		var phase:=time*3.73
		piece.mesh=tools.bowl
		tool.mesh=tools.spoon
		piece.transform=Transform3D(Basis(Vector3.RIGHT,-a.body.rotation.x),Vector3(-.031,.277+.013*sin(time*1.7),.364))
		left=piece.transform*Vector3(-.127,-.017,0.)
		tip=piece.transform*Vector3(.069*cos(phase),.007+.029*glance,.066*sin(phase))
		shaft=Vector3(.079+.029*cos(phase),.103,.026*sin(phase)).normalized()*.129
	else:
		piece.mesh=tools.journal
		tool.mesh=tools.pencil
		piece.transform=Transform3D(Basis(Vector3.RIGHT,-.601+.044*sin(time*1.87)),Vector3(-.025,.323+.013*sin(time*1.77),.382))
		left=piece.transform*Vector3(-.147,-.008,-.021)
		var line:=fposmod(time*.637,1.)
		var across:=smoothstep(.0,.82,line)-smoothstep(.82,.99,line)
		var lift:=.031*smoothstep(.76,.88,line)*(1.-smoothstep(.88,.99,line))
		tip=piece.transform*Vector3(.028+.088*across,.017+lift+.043*glance,.021+.007*sin(time*27.))
		shaft=Vector3(.054,.063,-.037).normalized()*.092
	GuardPose.reach(a.sides[0],left,Vector3(-.57,-1.,-.37),1.)
	GuardPose.reach(a.sides[1],tip+shaft,Vector3(.83,-1.,-.39),1.)
	var hand:Basis=a.sides[1][3].basis*a.sides[1][4].basis
	tool.transform=Transform3D(hand.transposed()*Basis(Quaternion(Vector3.UP,shaft.normalized())),GuardPose.GRIP)
	piece.show()
	tool.show()

func _counterpart(original:Node,clone:Node,part:Node)->Node:
	if part==original: return clone
	return _counterpart(original,clone,part.get_parent()).get_child(part.get_index())

func _infected(state:Dictionary,tick:int):
	if state.get("wave",-1)!=-1 and state.get("death",-1)>=0 and tick-state.death>=64:
		var archived:=joint(town.root,Vector3.ZERO)
		archived.hide()
		cast.append({"root":archived,"expired":true,"sick":true})
		return
	var strain:String=state.get("kind","walker")
	var variant:int=state.id%VARIANTS
	var key:=strain+str(variant)
	if variants.has(key):
		var proto:Dictionary=variants[key]
		var copy:Node3D=proto.root.duplicate()
		town.root.add_child(copy)
		var actor:={"root":copy,"id":state.id,"sick":true,"load":false,"heading":0.,"strain":strain,"sides":[]}
		for part in ["hips","body","head","expression"]:
			actor[part]=_counterpart(proto.root,copy,proto[part])
		for side in proto.sides:
			var parts:=[]
			for joint_node in side: parts.append(_counterpart(proto.root,copy,joint_node))
			actor.sides.append(parts)
		cast.append(actor)
		return
	# Canonical appearances keep late-wave and restored actors identical,
	# independent of which actor of each type happened to be visible first.
	var old_random:=rng.state
	rng.seed=1212+variant+strain.hash()
	spawn(state.pos,state.pos,variant,true,false,0.,strain)
	var actor:Dictionary=cast.back()
	actor.id=state.id
	actor.template=true
	actor.strain=strain
	var size:float=(1.26 if strain=="brute" else (.91 if strain=="runner" else 1.))*[1.024,.981,.957,1.][variant]
	actor.root.scale=Vector3.ONE*size
	rng.state=old_random
	variants[key]=actor

func _infected_pose(a:Dictionary,s:Dictionary,time:float,windup:int):
	var now:=time*20.
	var attack:=0.
	if s.get("swing",-1)>=0: attack=clampf((now-s.swing)/windup,0.,1.)
	var flinch:=0.
	if s.get("wound",-1)>=0: flinch=clampf(1.-(now-s.wound)/6.,0.,1.)
	var hips:Node3D=a.hips
	var fall:=0.
	if s.get("death",-1)>=0:
		var elapsed:=maxf(0.,(now-s.death)/20.)
		fall=clampf(2.94*elapsed*elapsed,0.,1.)
		a.root.position.y-=smoothstep(2.25,3.15,elapsed)*.81
		hips.position.y=lerpf(hips.position.y,.26,fall)
		hips.position.z-=fall*.21
	hips.rotation=Vector3(-1.52*fall,hips.rotation.y,sin(a.id*5.7)*.29*fall)
	if fall==0. and a.ability!="":
		var progress:float=a.intensity
		match a.ability:
			"warn":
				var tense:=smoothstep(0.,.45,progress)
				a.body.rotation.x+=.32*tense
				a.head.rotation.x-=.4*tense
				for limb in a.sides: limb[3].rotation.x+=.63*tense
			"sprint":
				var surge:=1.-smoothstep(.76,1.,progress)
				a.body.rotation.x+=.27*surge
				a.head.rotation.x-=.19*surge
				for j in 2: a.sides[j][3].rotation.x+=surge*(.34+.55*sin(a.phase+j*PI))
			"recover":
				var fatigue:=sin(progress*PI)
				a.body.rotation.x+=.42*fatigue
				a.head.rotation.x+=.19*fatigue
				for limb in a.sides: limb[3].rotation.x+=.45*fatigue
			"search":
				a.head.rotation.y+=.61*sin(progress*TAU)
	if a.strain=="brute": a.body.rotation.z+=.13*hips.position.x/.022
	var rush:float=a.walk if a.strain=="runner" else 0.
	if rush==0. and attack==0. and flinch==0. and fall==0.: return
	var swing:=smoothstep(.42,.93,attack)
	a.body.rotation.x+=.17*rush-.44*flinch-.34*attack+.71*swing-.43*fall
	a.head.rotation.x-=.33*flinch+.16*swing
	a.expression.rotation.x+=.32*attack
	for side in 2:
		var arm:Node3D=a.sides[side][3]
		arm.rotation.x+=rush*.62*sin(a.phase+PI*side)-attack*1.17-.42*swing
		arm.rotation.z+=(side*2-1)*(.46*fall+.31*flinch)

func _climb(a:Dictionary,center:Vector2):
	# Match the rung rows of play_buildings._watch. Drive alternate reaches
	# by the interpolated elevation, so descent also reverses the footwork.
	var lift:float=a.lift
	a.root.rotation.y=PI
	a.body.rotation=Vector3(.34,0.,0.)
	var high:=smoothstep(2.51,3.55,lift)
	var distance:float=a.root.position.z-center.y
	var enter:=smoothstep(.41,1.16,distance)
	a.root.position.z+=.38*high*enter
	var y:float=lift+1.36*a.root.scale.y
	for j in 2:
		var phase:=lift/.294*PI+j*PI
		var upper:=y>=3.29
		var base:=3.44 if upper else .18
		var gap:=.27 if upper else .294
		var row:=(y-base)/gap
		var step:=(row-j+1.)*.5
		var grip:=clampf(2.*floorf(step)+j-1.+2.*smoothstep(.23,.77,fposmod(step,1.)),0.,9. if upper else 10.)
		var rung:=Vector3(center.x+(1-2*j)*.22,base+gap*grip,center.y+(1.55-grip*.034 if upper else 2.-grip*.079))
		GuardPose.reach(a.sides[j],a.body.to_local(rung),Vector3(j*2.-1.,-.3,-.6),enter)
		a.sides[1-j][0].rotation.x=-.76-.46*sin(phase)
		a.sides[1-j][1].rotation.x=1.08+.44*sin(phase)

func _idle_gesture(a:Dictionary,t:float):
	# Individual short cycles, sampled from simulation time. Blend on both
	# sides of the gesture, and release the shoulder before the first step.
	var id:int=a.id
	var phase:=fposmod(t*(.86+.044*(id%4))+id*1.657+.823,10.451)
	var blend:=smoothstep(.0,.681,phase)*(1.-smoothstep(1.792,2.553,phase))
	if blend<=0.: return
	blend*=1.-smoothstep(.0,.462,a.walk)
	var side:=id%2
	var sign_x:=2.*side-1.
	var target:Vector3
	var pole:=Vector3(sign_x,-.33,-.184)
	if id in [0,2,4,9]:
		# Shade the eyes under the cap, then look along the tree line.
		var look:=sin((phase-1.11)*2.34)
		a.head.rotation.y=lerpf(a.head.rotation.y,.251*look,blend)
		a.head.rotation.x=lerpf(a.head.rotation.x,-.114,blend)
		target=a.head.transform*Vector3(sign_x*.136,.215,.269)
		pole.y=.19
	else:
		# Briefly hitch up a slipped shoulder strap.
		var tug:=sin(phase*6.124)
		target=Vector3(sign_x*.141,.371+.044*tug,.192)
		a.body.rotation.z+=.047*sign_x*blend
		a.head.rotation.x+=.284*blend
		a.head.rotation.y+=.293*sign_x*blend
	GuardPose.reach(a.sides[side],target,pole,blend)

func _occupation(a:Dictionary,s:Dictionary,snapshot:Dictionary,t:float,alpha:float):
	var work:=""
	var cycle:=t*5.2
	var role:String=s.get("role","")
	if a.lift>0. and s.guard.get("tower",-1)>=0:
		a.root.position.y=a.lift
		var tower:Dictionary=snapshot.buildings[s.guard.tower]
		var offset:=SiteGrid.position(tower)-Vector2(tower.pos)
		a.root.position+=Vector3(offset.x,0,offset.y)*smoothstep(0.,1.,a.lift)
		if not s.posted: _climb(a,SiteGrid.position(tower))
	if a.has("patrol"):
		if s.guard.get("search",0)>0:
			a.body.rotation.x=.81+.11*sin(cycle)
			a.sides[1][3].rotation.x=-1.34+.31*sin(cycle)
		return
	var cooking:bool=role=="kitchen" and s.get("working",false)
	if s.state=="post" and (cooking or role in ["lab","clinic","depot"]) and not a.load and a.weight<.01 and a.effort<.01:
		_handwork(a,t,cooking)
		return
	if a.workpiece.visible:
		a.workpiece.hide()
		a.tool.transform=Transform3D.IDENTITY
	if s.state=="idle" and not a.load and a.weight<.01 and a.effort<.01:
		_idle_gesture(a,t)
	var envelope:=1.
	var face:=lerpf(a.face0,a.face1,alpha)
	if face>0. or a.offset0!=Vector2.ZERO or a.offset1!=Vector2.ZERO:
		var offset:Vector2=a.offset0.lerp(a.offset1,alpha)
		a.root.position+=Vector3(offset.x,0.,offset.y)
		a.root.position.y=lerpf(a.root.position.y,.02,face)
		a.root.rotation.y=lerp_angle(a.root.rotation.y,PI,face)
	var active:bool=s.state in ["split","harvest","build"]
	var stroke:String=a.stroke if active or a.effort>0. else ""
	var u:float=a.progress if active else a.stroke_phase
	if stroke=="split":
		work="split"
		cycle=u*TAU*3.5
		envelope=a.effort*smoothstep(.0,.18,u)*(1.-smoothstep(.83,1.,u))
	elif stroke=="harvest" and a.stroke_task=="wood":
		work="split"
		cycle=TAU*(u*2.+.5)
		envelope=a.effort*(1.-smoothstep(.83,1.,u))
	elif stroke=="harvest" and a.stroke_task=="food":
		work="garden" if a.bed else "pick"
		cycle=TAU*(u*3.+.15)
		envelope=a.effort*smoothstep(.0,.14,u)*(1.-smoothstep(.8,1.,u))
	elif stroke=="build":
		work="build"
		envelope=a.effort*(1.-smoothstep(.955,1.,u))
	elif s.state=="post" and role=="garden" and s.has("station"):
		var loc:=SiteGrid.position(snapshot.buildings[s.station])
		a.root.position=Vector3(loc.x+.48*sin(t*1.52),.02,loc.y+1.79)
		a.root.rotation.y=PI+.53*sin(t*1.3)
		work="garden"
	elif s.has("pier_site") or (s.state=="post" and role=="fishery"):
		var center:=SiteGrid.position(snapshot.buildings[s.get("pier_site",s.station)])
		var shift:float=s.get("pier",0.)
		var dest:=Vector3(center.x-10.61,.192,center.y+(s.id%2-.5)*.8)
		var start:=Vector3(center.x-2.27,.191,center.y)
		a.root.position=a.root.position.lerp(start,minf(1.,shift*4.)).lerp(dest,clampf((shift-.25)/.75,0.,1.))
		a.root.rotation.y=PI/2. if s.has("pier_site") else -PI/2.
		if shift>=1. and not s.has("pier_site"): work="fishery"
		else:
			var gait:=shift*TAU*10.
			for j in 2:
				var step:=sin(gait+j*PI)
				a.sides[j][0].rotation.x=-.24+step*.46
				a.sides[j][1].rotation.x=.37-.21*step
				a.sides[j][2].rotation.x=-.13-.25*step
				a.sides[j][3].rotation.x=-step*.36
	elif (s.get("working",false) and role not in ["lab","clinic","kitchen","depot"]) or (s.state=="post" and role=="smith"):
		work="build"
	a.tool.visible=work!="" and work!="pick" and envelope>.025 and not a.load
	if work!="":
		if a.tool.visible: a.tool.mesh=tools[work]
		# Let the load take over both hands on the authoritative transfer.
		envelope*=1.-a.weight
		var phase:=fposmod(cycle/TAU,1.)
		var strike:=1.-smoothstep(.045,.65,phase)+smoothstep(.69,1.,phase)
		if work=="fishery":
			var cast_back:=smoothstep(.83,.96,a.progress)*(1.-smoothstep(.96,1.,a.progress))
			a.sides[1][3].rotation.x=-.49-.55*cast_back
			a.sides[1][4].rotation.x=-.93-.35*cast_back
			a.body.rotation.y=.18
			var center:=SiteGrid.position(snapshot.buildings[s.station])
			var tip:Vector3=a.tool.to_global(Vector3(0,-2.22,.99))
			var end:=Vector3(center.x-13.33,-.55+.088*sin(t*3.1),center.y)
			var line:Vector3=end-tip
			a.line.visible=true
			var basis:=Basis(Quaternion(Vector3.BACK,line.normalized()))
			a.line.global_transform=Transform3D(basis.scaled_local(Vector3(.008,.008,line.length())),(tip+end)*.5)
		elif work=="split" or work=="build":
			a.body.rotation.x=lerpf(a.body.rotation.x,.07+strike*.39,envelope)
			var arm:Node3D=a.sides[1][3]
			var wrist:Node3D=a.sides[1][4]
			arm.rotation=arm.rotation.lerp(Vector3(-2.17+1.83*strike,-.29,-.28),envelope)
			wrist.rotation=wrist.rotation.lerp(Vector3(-.6+.29*strike,0.,-.23),envelope)
			if work=="split":
				var handle:Vector3=arm.transform*(wrist.transform*Vector3(0.,-.267,-.092))
				GuardPose.reach(a.sides[0],handle,Vector3(-1.,-.35,-.65),envelope)
		else:
			a.body.rotation.x=lerpf(a.body.rotation.x,.71+strike*.29,envelope)
			a.sides[1][3].rotation.x=lerpf(a.sides[1][3].rotation.x,-1.06+.34*strike,envelope)
