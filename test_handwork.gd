extends "res://actor_review.gd"
## Verify the in-world presentation contract independently of simulation saves.
const Pose=preload("res://guard_pose.gd")
var failures:=0

func _check(ok:bool,why:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<=5: push_error(why)

func _piece_contacts(a:Dictionary,cooking:bool):
	var prop:MeshInstance3D=a.workpiece
	_check(prop.visible and a.tool.visible,"Both hands are equipped")
	var left:=Vector3(-.127,-.017,0.) if cooking else Vector3(-.147,-.008,-.021)
	_check((prop.transform*left).distance_to(Pose.grip(a.sides[0]))<.002,"Left hand follows bowl or book")
	var tool_in_body:Transform3D=a.sides[1][3].transform*a.sides[1][4].transform*a.tool.transform
	_check(tool_in_body.origin.distance_to(Pose.grip(a.sides[1]))<.002,"Right hand follows handle")
	var tip:=tool_in_body*(Vector3.DOWN*(.129 if cooking else .092))
	tip=prop.transform.affine_inverse()*tip
	if cooking:
		_check(Vector2(tip.x,tip.z).length()<=.074 and tip.y>=.0 and tip.y<.042,"Spoon stays in bowl")
	else:
		_check(tip.x>.02 and tip.x<.12 and absf(tip.z)<.03 and tip.y>.013 and tip.y<.097,"Pencil stays on the page")

func run():
	root.add_child(world)
	world.add_child(camera)
	var material:=ShaderMaterial.new()
	material.shader=preload("res://character.gdshader")
	var town:=preload("res://geometry.gd").new(world,{"matte":material},412)
	var snap:={"tick":1,"people":[],"zombies":[]}
	for i in 4:
		var s:=person(i)
		s.state="post"
		s.role=["kitchen","lab","clinic","depot"][i]
		s.working=true
		snap.people.append(s)
	troupe=preload("res://people.gd").new(town,Ground.new())
	troupe.build_colony(snap)
	for j in 240:
		troupe.animate_colony(snap,j/30.)
		for i in 4: _piece_contacts(troupe.cast[i],i==0)
	var kitchen:Dictionary=troupe.cast[0]
	var before:Transform3D=kitchen.tool.global_transform
	troupe.animate_colony(snap,239./30.)
	_check(kitchen.tool.global_transform==before,"Paused hands remain still")
	snap.people[0].working=false
	snap.people[1].state="carry"
	snap.people[1].cargo="wood"
	snap.people[1].amount=1
	snap.people[2].state="idle"
	snap.people[3].state="go"
	snap.tick+=5
	troupe.animate_colony(snap,8.)
	_check(troupe.cast[1].cargo.visible,"Real cargo takes over on the inventory tick")
	for a in troupe.cast:
		_check(not a.workpiece.visible and not a.tool.visible,"Work props hidden during interruptions")
		_check(a.tool.transform==Transform3D.IDENTITY,"Reset joint before the next task")
	print("Handwork: ",checks," checks, ",failures," failures.")
	world.queue_free()
	await process_frame
	quit(1 if failures else 0)
