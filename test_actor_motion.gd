extends SceneTree
## Headless rendering-state regression. No user:// reads or writes.
const Actors=preload("res://people.gd")
const Field=preload("res://field_fx.gd")
const Pose=preload("res://guard_pose.gd")
const Flight=preload("res://colony/flight.gd")
const Timber=preload("res://timber_feedback.gd")
const DECKS:=[0.,3.2,5.86]
var checks:=0
var errors:=0
var baseline:={}
var worst_slip:=0.
var complete_runs:=0

class Ground:
	func height(x:float,z:float)->float:
		return .013*sin(x*.73)*cos(.6*z)

func _initialize():
	run.call_deferred()

func check(ok:bool,details:String):
	checks+=1
	if ok: return
	errors+=1
	if errors<=8: push_error(details)

func fixture(t:int,level:int)->Dictionary:
	var s:={"tick":t+1,"people":[],"zombies":[],"shots":[],"gravity":25,
		"buildings":[{"pos":Vector2.ZERO,"w":6,"d":5,"kind":"tower"}]}
	for i in 8:
		var row:={"id":i,"name":"P"+str(i),"pos":Vector2(i+2.,minf(43.,t)*.082),
			"direction":Vector2.DOWN,"walking":t<43,"state":"idle","job":"auto",
			"task":"","role":"auto","cargo":"","amount":0,"progress":0.}
		if i<4 and t>=5 and t<36:
			row.cargo="wood" if i%2==0 else "food"
			row.amount=1
		if i in [2,3] and t>=15:
			row.direction=Vector2.RIGHT
			row.pos=Vector2(i+2.+(mini(t,43)-15)*.082,15*.082)
			if i==3 and t>=30:
				row.direction=Vector2.LEFT
				row.pos.x=i+2.+(45-mini(t,43))*.082
		if i==4 and t>=4 and t<31:
			row.state="build"
			row.progress=(t-4.)/27.
		if i==5 and t>=8 and t<28:
			row.state="harvest"
			row.task="wood"
			row.progress=(t-8.)/20.
		s.people.append(row)
	for id in 2:
		var pos:=Vector2(-7.,9.) if id==0 else Vector2(8.,5.)
		s.zombies.append({"id":id,"pos":pos,"direction":-pos.normalized(),"walking":false,
			"hp":1 if t<(17 if id==0 else 37) else 0,"kind":"runner" if id==0 else "brute",
			"ability":["warn","sprint","recover","search",""][mini(t/10,4)],
			"ability_ticks":10-t%10,"ability_duration":10,"stride_mm":135,
			"death":(17 if id==0 else 37) if t>=(17 if id==0 else 37) else -1,
			"wound":17 if t>=17 and id==0 else -1})
	var last:=34 if t>=34 else 12 if t>=12 else -1
	var g:Dictionary=s.people[6]
	g.pos=Vector2(0.,.35) if level>0 else Vector2.ZERO
	g.walking=false
	g.role="guard"
	g.lift=DECKS[level]
	g.posted=level>0
	g.reach=19
	g.guard={"gear":level,"hp":10,"last_shot":last,"victim":0 if last==12 else 1,
		"enemy":0 if t<17 else 1,"cool":last+22 if last>=0 else 12,"tower":0 if level else -1}
	if last>=0 and t-last<5:
		var target:int=g.guard.victim
		var pos:Vector2=s.zombies[target].pos
		s.shots.append({"start":last,"duration":5,"shooter":6,"target":target,
			"origin":Vector3i(0,roundi((DECKS[level]+1.37)*1000),0),
			"end":Vector3i(int(pos.x*1000),1150,int(pos.y*1000)),"gear":level})
	return s

func _troupe(world:Node3D):
	var material:=ShaderMaterial.new()
	material.shader=preload("res://character.gdshader")
	var town:={"root":world,"materials":{"matte":material}}
	return Actors.new(town,Ground.new())

func guard_rings():
	var world:=Node3D.new()
	root.add_child(world)
	var people:Actors=_troupe(world)
	var snap:=fixture(0,1)
	snap.people[6].job="guard"
	var before:=hash(snap)
	people.build_colony(snap)
	people.animate_colony(snap,0.)
	var labels=preload("res://field_labels.gd").new()
	labels.game={"started":true,"people":people,"snap":snap,"squad":[],"selected_person":-1}
	world.add_child(labels)
	labels._sync_guard_rings()
	var marker:MeshInstance3D=people.cast[6].guard_ring
	check(people.cast.filter(func(a): return a.has("guard_ring")).size()==1,"only the guard has a ring")
	check(marker.is_visible_in_tree() and marker.global_position.y>DECKS[1],"ring follows elevated feet without selection")
	check(marker.get_instance_shader_parameter("selected")==false,"unselected guard")
	labels.game.squad=[6]
	labels._sync_guard_rings()
	check(marker.get_instance_shader_parameter("selected")==true,"group selection highlights the same ring")
	labels.hide()
	check(not marker.is_visible_in_tree(),"hidden field labels hide rings")
	labels.show()
	check(marker.is_visible_in_tree() and before==hash(snap),"restored marker leaves the snapshot unchanged")
	world.free()

func record(fps:int,level:int):
	var world:=Node3D.new()
	root.add_child(world)
	var people:Actors=_troupe(world)
	people.build_colony(fixture(0,level))
	var guard:Dictionary=people.cast[6]
	var contact:={}
	var last_tick:=-1
	var snap:Dictionary
	var before:int
	for frame in range(fps*3):
		var now:=frame*20./fps
		var t:=floori(now)
		var alpha:=now-t
		if t!=last_tick:
			snap=fixture(t,level)
			before=hash(snap)
			last_tick=t
		people.animate_colony(snap,now*.05,alpha)
		var hand:Vector3=guard.tool.global_position
		check(hand.distance_to(guard.body.to_global(Pose.grip(guard.sides[0])))<.0001,"left grip")
		check(absf(guard.root.position.y-DECKS[level])<.001,"deck height")
		if t==12 or t==34:
			var shot:Dictionary=snap.shots[0]
			var pose:=Field.shot_transform(shot,t+1,25,alpha,people)
			var trajectory:=Vector3(Flight.point(shot,1,25)-shot.origin).normalized()
			check(guard.head.global_basis.z.normalized().dot(trajectory)>.997,"guard gaze "+str(t))
			if alpha==0.: check(pose.origin.distance_to(hand)<.0001,"release tick")
			var settled:=Field.shot_transform(shot,t+3,25,0.,people)
			check(settled.origin.is_equal_approx(Vector3(Flight.point(shot,2,25))*.001),"flight after release")
		if t>=49:
			check(guard.patrol.focus==0. and guard.patrol.draw==0.,"rest after shot")
		if frame%(fps/30)==0:
			var key:=Vector2i(level,frame/(fps/30))
			var points:=PackedVector3Array()
			for i in people.cast.size():
				var a:Dictionary=people.cast[i]
				points.append(a.head.global_position)
				points.append(a.head.global_basis.z)
				points.append(a.sides[1][4].to_global(Pose.GRIP))
				points.append(a.sides[0][2].global_position)
				if i<4: check(a.cargo.visible==(t>=5 and t<36),"inventory transfer")
				if i<4 and t>=11 and t<36:
					check(a.cargo.position.length()<.001,"carried grip")
			if fps==30: baseline[key]=points
			else:
				for i in points.size():
					check(points[i].distance_to(baseline[key][i])<.0002,"sampling %d at %d, point %d"%[fps,frame,i])
			people.animate_colony(snap,now*.05,alpha)
			check(hand==guard.tool.global_position,"pause")
			check(before==hash(snap),"snapshot mutation")
		for i in 4:
			var a:Dictionary=people.cast[i]
			for j in 2:
				var phase:=fposmod((lerpf(a.phase0,a.phase,alpha)+PI*j)/TAU-.25,1.)
				var key:=2*i+j
				if phase<.08 or phase>.42 or t<7 or t>41:
					contact.erase(key)
					continue
				var foot:Vector3=a.sides[j][2].global_position
				if not contact.has(key): contact[key]=foot
				worst_slip=maxf(worst_slip,foot.distance_to(contact[key]))
	world.free()
	complete_runs+=1

func variants_and_climb():
	var world:=Node3D.new()
	root.add_child(world)
	var people:Actors=_troupe(world)
	var snap:=fixture(0,0)
	snap.wave={}
	snap.zombies=[]
	people.build_colony(snap)
	check(people.variants.size()==12,"four variants per strain")
	for strain in ["walker","runner","brute"]:
		var meshes:={}
		for i in 4:
			var a:Dictionary=people.variants[strain+str(i)]
			for child in a.body.get_children():
				if child is MeshInstance3D:
					meshes[child.mesh.get_instance_id()]=true
					break
		check(meshes.size()==4,strain+" unique meshes")
	for i in 24:
		snap.zombies.append({"id":i,"kind":["walker","runner","brute"][(i/4)%3],"wave":1,
			"pos":Vector2(i+3.,8.),"hp":2,"direction":Vector2.RIGHT,"walking":true})
	for tick in range(1,63):
		var guard:Dictionary=snap.people[6]
		guard.guard.tower=0
		guard.guard.deck=1
		guard.lift=lerpf(0.,5.86,tick/62.)
		guard.posted=tick==62
		guard.pos.y=2.34-.865*minf(1.,guard.lift/3.2)-.22*maxf(0.,(guard.lift-3.2)/2.66)
		snap.tick=tick+1
		people.animate_colony(snap,tick*.05-.025,.5)
		var a:Dictionary=people.cast[6]
		check(is_equal_approx(a.root.position.y,5.86*(tick-.5)/62.),"interpolated ladder height")
		check(a.tool.visible==guard.posted,"hide carried prop on ladder")
		for side in a.sides:
			check(side[4].global_transform.is_finite(),"finite ladder reach")
	check(people.variants.size()==12,"shared meshes on spawn")
	check(people.cast[8].phase!=people.cast[20].phase,"offset gait phases")
	for i in 12:
		var first:Dictionary=people.cast[8+i]
		var second:Dictionary=people.cast[20+i]
		check(first.sides[1][3].get_child(1).mesh==second.sides[1][3].get_child(1).mesh,"shared arm meshes")
	world.free()

func _batch()->MultiMesh:
	var m:=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.use_colors=true
	m.instance_count=64
	m.visible_instance_count=0
	return m

func interruptions():
	var world:=Node3D.new()
	root.add_child(world)
	var people:Actors=_troupe(world)
	var prev:=PackedVector3Array()
	var peak:=0.
	for t in 29:
		var snap:=fixture(0,0)
		snap.tick=t+1
		snap.sources=[]
		snap.zombies=[]
		snap.people.resize(5)
		for i in 4:
			var s:Dictionary=snap.people[i]
			s.pos=Vector2(1.34,2.4) if i==1 else Vector2(i,0)
			s.walking=t>14 and i%2==0
			if s.walking: s.pos.y+=(t-14)*.07
			if t>=14: continue
			s.state=["harvest","harvest","build","carry"][i]
			s.task=["wood","food","build","wood"][i]
			s.progress=t*.035
			s.target=0
			if i==3:
				s.amount=1
				s.cargo="wood"
		var scout:Dictionary=snap.people[4]
		scout.state="idle"
		scout.pos=Vector2(0.,minf(t*.1,1.4))
		scout.route=PackedVector2Array([Vector2(0,1.4),Vector2(1,1.4)])
		if t>14:
			scout.direction=Vector2.RIGHT
			scout.pos.x=(t-14)*.1
			scout.route=PackedVector2Array([Vector2(1,1.4),Vector2(2,1.4)])
		var hash_before:=hash(snap)
		if not t: people.build_colony(snap)
		for sample in 6:
			var alpha:=sample/6.
			people.animate_colony(snap,(t+alpha)*.05,alpha)
			var a:Dictionary=people.cast[4]
			if t==13:
				check(a.brake>.6 and a.turn>.5,"anticipate corner")
				check(a.body.rotation.x<0.,"brake before turn")
				check(absf(a.root.position.z-(t-1+alpha)*.1)<.00001,"simulation position")
			if t==4: check(a.brake==0.,"straight route")
			var current:=PackedVector3Array()
			for i in 4:
				var actor:Dictionary=people.cast[i]
				current.append(actor.sides[1][4].to_global(Pose.GRIP))
				if t==13: check(actor.cargo.visible if i==3 else actor.tool.visible,"active job "+str(i))
				if t==14:
					check(not actor.cargo.visible,"cancelled load")
					check(actor.weight>.7 if i==3 else actor.effort>.7,"controlled release")
				if t>=20:
					check(not actor.tool.visible and not actor.cargo.visible,"empty hands after cancellation")
					check(actor.effort==0. and actor.weight==0.,"idle or walking")
				if t>=14 and t<=20: peak=maxf(peak,current[i].distance_to(prev[i]))
			prev=current
		check(hash_before==hash(snap),"cancelled work mutated input")
	check(peak<.13,"abrupt release "+str(peak))
	print("Peak hand movement per 120 Hz sample after interruption ",peak," m")
	world.free()

func fences():
	var fx:=Timber.new(_batch(),_batch(),Ground.new())
	var p:=Vector2i(1,1)
	var tile:={"pos":p,"kind":"fence","hp":4}
	var snap:={"tick":1,"barriers":[tile],"integrity":50,"buildings":[{"pos":Vector2.ZERO,"w":6,"d":6}]}
	fx.draw(snap,[],0.)
	snap.tick=2
	snap.barriers=[]
	fx.draw(snap,[],.05)
	check(fx.falls.is_empty(),"undo causes no collapse")
	snap.tick=3
	snap.barriers=[tile]
	fx.draw(snap,[],.1)
	snap.tick=4
	snap.barriers=[]
	var events:=[{"type":"breach","tick":3,"pos":Vector2(p)}]
	fx.draw(snap,events,.15)
	check(fx.falls.has(p) and fx.timber.visible_instance_count==4,"breach releases boards")
	snap.tick=17
	fx.draw(snap,[],.8)
	check(fx.dust.visible_instance_count>0,"impact dust")
	fx.draw(snap,[],.8)
	check(fx.falls.size()==1,"paused fall")
	snap.tick=61
	fx.draw(snap,[],3.)
	check(fx.falls.is_empty() and not fx.timber.visible_instance_count,"settled debris clears")
	snap.tick=62
	snap.barriers=[tile]
	fx.draw(snap,[],3.05)
	check(fx.patches.has(p),"rebuild patches")
	var other:={"pos":Vector2i(2,1),"kind":"palisade","hp":1}
	snap.tick=63
	snap.barriers=[tile,other]
	fx.draw(snap,[],3.1)
	snap.tick=64
	var healed:=other.duplicate()
	healed.hp=4
	snap.barriers=[tile,healed]
	snap.integrity=80
	fx.draw(snap,[],3.15)
	check(fx.patches.size()==3,"camp and fence repairs")
	snap.tick=1
	fx.draw(snap,[],0.)
	check(fx.patches.is_empty() and fx.timber.visible_instance_count==0,"reset clears patches")
	snap.tick=2
	snap.barriers=[{"pos":p,"kind":"fence","hp":4,"pending":true}]
	fx.draw(snap,[],.05)
	snap.tick=3
	snap.barriers=[]
	fx.draw(snap,[],.10)
	check(fx.reclaimed.has(p) and fx.timber.visible_instance_count==3,"unfinished lumber reclaimed")
	check(fx.falls.is_empty() and not fx.dust.visible_instance_count,"undo without impact")
	fx.draw(snap,[],.58)
	check(fx.reclaimed.is_empty() and fx.timber.visible_instance_count==0,"refund cleanup")

func run():
	guard_rings()
	fences()
	interruptions()
	variants_and_climb()
	for level in 3:
		for fps in [30,60,120]: record(fps,level)
	check(complete_runs==9,"complete actor recordings")
	check(worst_slip<=.05,"loaded foot slip")
	print("Actor motion: ",checks," checks, ",errors," failures, maximum stance drift ",worst_slip," m")
	if not errors: print("PASS 30/60/120 fps, ground, lower and upper deck, release, target change, rest, pause and cargo")
	quit(1 if errors else 0)
