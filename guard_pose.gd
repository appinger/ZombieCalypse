extends RefCounted
## Presentation only. Sample intent once per simulation tick, then pose the
## joints at the same fractional tick used for the visible flight.
const Flight=preload("res://colony/flight.gd")
const Sculpt=preload("res://sculpt.gd")
const GRIP:=Vector3(0.,-.267,0.)
const UPPER:=.285
const LOWER:=.267
var aim0:=Vector2.ZERO
var aim:=Vector2.ZERO
var focus0:=0.
var focus:=0.
var draw0:=0.
var draw:=0.
var released:=-1
var direction:=Vector2.ZERO
var gear:=0
var thread:MeshInstance3D
var patch:MeshInstance3D
var badges:={}
var talent:=""

func _init(actor:Dictionary):
	actor.tool.reparent(actor.body,false)
	thread=MeshInstance3D.new()
	thread.mesh=actor.line.mesh
	thread.material_override=actor.line.material_override
	actor.body.add_child(thread)
	thread.hide()
	patch=MeshInstance3D.new()
	patch.material_override=actor.outfit.material_override
	patch.position=Vector3(.119,.361,.159)
	patch.rotation.y=.35
	actor.body.add_child(patch)
	patch.hide()
	# Pre-bake embroidered insignia. Only a change of talent swaps the mesh.
	var cloth:=Sculpt.new()
	for skill in ["scout","medic","stamina"]:
		var color:String={"scout":"275747","medic":"953820","stamina":"975624"}[skill]
		cloth.pad(Vector3.ZERO,Vector3(53,53,9),"c39856",Sculpt.BRASS,PI*.25)
		cloth.pad(Vector3(0,0,9),Vector3(45,45,6),color,Sculpt.CLOTH,PI*.25)
		match skill:
			"scout":
				for s in [-1,1]:
					cloth.stroke([Vector3(-37,0,17),Vector3(0,s*21,17),Vector3(37,0,17)],[4,6,4],"f1dfab",Sculpt.CLOTH,6)
				cloth.oval(Vector3(0,0,18),Vector3(10,11,4),"efd796",Sculpt.CLOTH,0.,0.,8)
			"medic":
				cloth.pad(Vector3(0,0,16),Vector3(11,35,3),"f1e4c9")
				cloth.pad(Vector3(0,0,17),Vector3(35,11,3),"f1e4c9")
			"stamina":
				for y in [-12,13]:
					cloth.stroke([Vector3(-25,y-10,17),Vector3(0,y+11,17),Vector3(25,y-10,17)],[6,9,6],"ffda87",Sculpt.CLOTH,6)
		badges[skill]=cloth.to_mesh()

## Solve a two-link arm in chest space. This also keeps the two hands on
## the same grips during carry, climbing and work regardless of body scale.
static func reach(side:Array,point:Vector3,pole:Vector3,weight:float):
	var upper:Node3D=side[3]
	var lower:Node3D=side[4]
	var offset:=point-upper.position
	var axis:=offset.normalized()
	if axis.is_zero_approx(): return
	var distance:=clampf(offset.length(),.07,UPPER+LOWER-.0001)
	var along:=(UPPER*UPPER-LOWER*LOWER+distance*distance)/(2.*distance)
	var across:=pole.slide(axis).normalized()
	if across.is_zero_approx(): across=axis.cross(Vector3.RIGHT).normalized()
	var elbow:=axis*along+across*sqrt(maxf(0.,UPPER*UPPER-along*along))
	var top:=Quaternion(Vector3.DOWN,elbow.normalized())
	var bottom:=top.inverse()*Quaternion(Vector3.DOWN,(axis*distance-elbow).normalized())
	upper.quaternion=upper.quaternion.slerp(top,weight)
	lower.quaternion=lower.quaternion.slerp(bottom,weight)

static func grip(side:Array)->Vector3:
	return side[3].transform*(side[4].transform*GRIP)

func _look_at(state:Dictionary,foes:Array)->int:
	# A nearby living figure may attract a glance. Never invent a release,
	# damage or cooldown from this visual cue.
	var explicit:int=state.guard.get("enemy",-1)
	if explicit>=0 and explicit<foes.size() and foes[explicit].get("hp",0)>0:
		return explicit
	var radius:float=state.get("reach",0.)+1.5
	var nearest:=radius*radius
	var who:=-1
	for i in foes.size():
		if foes[i].get("hp",0)<=0: continue
		var d:float=state.pos.distance_squared_to(foes[i].pos)
		if d<nearest:
			nearest=d
			who=i
	return who

func sample(state:Dictionary,snap:Dictionary,cold:bool,steps:int):
	var g:Dictionary=state.guard
	if talent!=g.get("talent",""):
		talent=g.get("talent","")
		patch.mesh=badges.get(talent)
		patch.visible=badges.has(talent)
	var tick:int=snap.tick
	var last:int=g.get("last_shot",-1)
	var ready:bool=g.hp>0 and not state.walking and not g.get("moving",false) and (g.get("tower",-1)<0 or state.get("posted",false)) and g.get("search",0)==0
	if cold:
		released=-1
		draw=0.
		focus=0.
		aim=Vector2(atan2(state.direction.x,state.direction.y),0.)
	if last>=0 and last!=released:
		released=last
		direction=aim
		gear=g.gear
		for shot in snap.get("shots",[]):
			if shot.shooter!=state.id or shot.start!=last: continue
			gear=shot.gear
			var segment:=Vector3(Flight.point(shot,1,snap.gravity)-shot.origin)
			direction=Vector2(atan2(segment.x,segment.z),-atan2(segment.y,Vector2(segment.x,segment.z).length()))
			break
	var age:=tick-1-last
	var recovering:=last>=0 and age>=0 and age<11
	if not recovering: gear=g.gear
	var target:=-1
	if ready and not (recovering and age<3): target=_look_at(state,snap.zombies)
	aim0=aim
	draw0=draw
	focus0=focus
	var desired:=aim
	var wanted:=0.
	if recovering and age<3:
		aim0=direction
		desired=direction
	elif target>=0:
		var delta:Vector2=snap.zombies[target].pos-state.pos
		desired=Vector2(atan2(delta.x,delta.y),atan2(state.get("lift",0.)+.24,delta.length()))
		var remaining:float=g.get("cool",0)-tick
		if state.get("reserve",1)>0: wanted=1.-smoothstep(0.,10.,remaining)
	aim=Vector2(lerp_angle(aim0.x,desired.x,1.-pow(.53,steps)),lerpf(aim0.y,desired.y,1.-pow(.6,steps)))
	focus=move_toward(focus,1. if target>=0 or recovering else 0.,steps*.22)
	draw=move_toward(draw,wanted,steps*(.17 if wanted>draw else .27))
	if cold: aim0=aim

func animate(a:Dictionary,s:Dictionary,now:float,alpha:float):
	var tool:MeshInstance3D=a.tool
	var hidden:bool=s.guard.hp<=0 or s.guard.get("search",0)>0 or (s.get("lift",0.)>0. and not s.posted)
	tool.visible=not hidden
	thread.hide()
	a.line.hide()
	if hidden: return
	var hurt:int=s.guard.get("last_hurt",-1)
	var flinch:=1.-smoothstep(0.,6.,now-hurt) if hurt>=0 else 0.
	var age:=now-released if released>=0 else 1000.
	var release:=1.-smoothstep(.15,2.4,age)
	var recovery:=1.-smoothstep(2.4,11.,age)
	var follow:=1.-smoothstep(3.,9.,age)
	var ready:=lerpf(draw0,draw,alpha)
	var lift:=maxf(ready,recovery)
	var watch:=maxf(lerpf(focus0,focus,alpha),recovery)
	var yaw:=lerp_angle(lerp_angle(aim0.x,aim.x,alpha),direction.x,follow)
	var pitch:=clampf(lerpf(lerpf(aim0.y,aim.y,alpha),direction.y,follow),-.51,1.11)
	var pull:=maxf(ready,release)
	var bow:=gear==0
	var body:Node3D=a.body
	var head:Node3D=a.head
	var base:Node3D=a.root
	# Lead with the eyes; the shoulders settle after the hands do.
	base.rotation.y=lerp_angle(base.rotation.y,yaw,maxf(lift,watch*.62))
	var turn:=.46 if bow else .24
	body.rotation=body.rotation.lerp(Vector3(pitch*.56,turn,-.055*pull),lift)
	body.rotation.x-=.33*flinch
	body.rotation.z+=.14*flinch
	var local_look:=body.basis.inverse()*(Basis.from_euler(Vector3(pitch,angle_difference(base.rotation.y,yaw),0))*Vector3.BACK)
	var gaze:=Vector3(-atan2(local_look.y,Vector2(local_look.x,local_look.z).length()),atan2(local_look.x,local_look.z),-.06*pull)
	head.rotation=head.rotation.lerp(gaze,watch)
	var left:Array=a.sides[0]
	var right:Array=a.sides[1]
	var raised:=Vector3(-.245,.49-.18*pitch,.531 if bow else .415)
	reach(left,Vector3(-.364,.116,.232).lerp(raised,lift),Vector3(-.48,-1.,-.12),1.)
	var back:=Vector3(.09,.48,.393).lerp(Vector3(.178,.591,.194),pull) if bow else Vector3(.127,.414,.235)
	reach(right,back,Vector3(1.,-.45,-.66),lift)
	var hand:=grip(left)
	tool.transform=Transform3D(Basis.from_euler(Vector3(pitch*.44*lift,-turn*lift,-.47*(1.-lift))),hand)
	a.release_tick=released
	a.release_point=body.global_transform*hand
	if not bow: return
	# Reuse two small strips. They stay connected to the animated prop and
	# the hand throughout the wind-up and spring back at the event timestamp.
	var mid:Vector3=tool.transform*Vector3(0.,0.,-.15)
	mid=mid.lerp(grip(right),pull)
	for j in 2:
		var strip:MeshInstance3D=a.line if j==0 else thread
		var tip:=tool.transform*Vector3(0.,.505 if j==0 else -.505,-.15)
		var d:=tip-mid
		var basis:=Basis(Quaternion(Vector3.BACK,d.normalized())).scaled_local(Vector3(.006,.006,d.length()))
		strip.global_transform=body.global_transform*Transform3D(basis,(tip+mid)*.5)
		strip.show()
