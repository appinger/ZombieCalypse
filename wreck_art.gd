extends "res://geometry.gd"
## x runs from the nose to the tail. Static panels and fittings join the
## field's material batches. Only the three moving hatches own separate meshes.
const RUST := "924628"
const SEAM := "302d29"
const TRIM := "b6ad91"
const TYRE := "232421"
const FRONT := -1.84
const TAIL := 1.84
const AXLE := 1.145
const FLARE := .443
const SKIN := .817

var truck := false
var van := false
var paint: Color
var roof: Color
var sill: float
var glazing: float
var front: float
var back: float
var top: float
var roof_start: float
var roof_end: float

func make(kind: String, anchor: Transform3D) -> Node3D:
	pivot = anchor
	truck = kind == "truck"
	van = kind == "van"
	paint = Color("3c8582" if truck else ("d2caba" if van else "af5030"))
	roof = Color("d3c09a" if truck else ("dbd5c6" if van else "b75b35"))
	sill = 1.051 if truck else (1.095 if van else .952)
	glazing = sill + .028
	top = 1.694 if truck else (2.017 if van else 1.493)
	front = -.945 if truck else (-1.52 if van else -1.108)
	back = .455 if truck else 1.798
	roof_start = front + (.339 if truck else (.466 if van else .497))
	roof_end = back - (.102 if truck else (.077 if van else .241))
	box(Vector3(0,.353,0),Vector3(3.48,.185,1.17),"29281f")
	box(Vector3(0,.52,0),Vector3(1.38,.338,1.56),SEAM)
	_bonnet()
	_cab()
	for side in [-1,1]:
		_side(side)
		_wheel(-AXLE,side)
		_wheel(AXLE,side)
		_windows(side)
		_trim(side)
	_nose()
	_cargo()
	_growth()
	return _hatch()

# Flipping a panel for the opposite side must flip its normal as well.
func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,normal: Vector3,colour: Variant,mat := "steel"):
	if (b-a).cross(c-a).dot(normal)<0.:
		face(a,c,b,colour,mat)
		face(a,d,c,colour,mat)
	else:
		face(a,b,c,colour,mat)
		face(a,c,d,colour,mat)

func _width(x: float) -> float:
	return SKIN - .109*smoothstep(1.59,1.84,absf(x))

func _belt(x: float) -> float:
	var rake := clampf((front-x)/(front-FRONT),0.,1.)
	return sill-.122*rake-.035*smoothstep(1.65,1.84,x)

func _side(s: float):
	# A continuous quarter panel with actual openings around the tyres.
	var lower := PackedVector2Array([Vector2(FRONT,.427),Vector2(-1.72,.329)])
	for axis: float in [-AXLE,AXLE]:
		for i in 13:
			var a := PI*i/12.
			lower.append(Vector2(axis-cos(a)*FLARE,.348+sin(a)*FLARE))
	lower.append(Vector2(1.72,.329))
	lower.append(Vector2(TAIL,.427))
	var outward := Vector3.BACK*s
	for j in lower.size()-1:
		var l := lower[j]
		var r := lower[j+1]
		var a := Vector3(l.x,l.y,s*_width(l.x))
		var b := Vector3(r.x,r.y,s*_width(r.x))
		var c := Vector3(r.x,_belt(r.x)-.055,b.z)
		var d := Vector3(l.x,_belt(l.x)-.055,a.z)
		_quad(a,b,c,d,outward,paint)
		var shoulder := Vector3(0,.055,-s*.054)
		_quad(d,c,c+shoulder,d+shoulder,outward,paint.lightened(.084))
		if j in [0,1,14,27,28]:
			_quad(a,b,b-outward*.16+Vector3.UP*.012,a-outward*.16+Vector3.UP*.012,Vector3.DOWN,SEAM)
	# Behind the wheel wells the road remains visible under the chassis.
	beam(Vector3(-.698,.343,s*.829),Vector3(.698,.343,s*.829),.069,.126,"4f4538","steel")
	if truck:
		bar(Vector3(-.696,.268,s*.899),Vector3(.65,.268,s*.899),.048,"82775f","steel")
		for x in [-.54,.56]:
			bar(Vector3(x,.268,s*.904),Vector3(x,.352,s*.741),.036,RUST,"steel")

func _wheel(x: float,s: float):
	var out := Vector3.BACK*s
	var axis := Vector3(x,.348,s*SKIN)
	var damaged := x>0. and s>0.
	for i in 12:
		var a := PI*i/12.
		var b := PI*(i+1)/12.
		var u := Vector3(-cos(a),sin(a),0)
		var v := Vector3(-cos(b),sin(b),0)
		var p := axis+u*FLARE+out*.071
		var q := axis+v*FLARE+out*.071
		var lip := Color(RUST) if i in [0,1,8,11] else paint.darkened(.24)
		_quad(p,q,axis+v*(FLARE+.046),axis+u*(FLARE+.046),out,lip)
		_quad(p,q,q-out*.273,p-out*.273,-u,SEAM,"matte")
	var radius := .367 if truck else .344
	var centre := axis-out*.052
	if damaged: centre += Vector3(.016,-.053,.019)
	var rim := centre+out*.123
	# Rolled outer edge, dished wheel rim, recessed lug holes and axle cap.
	bar(centre-out*.124,rim-out*.036,radius,TYRE)
	for i in 16:
		var a := TAU*i/16.
		var b := TAU*(i+1)/16.
		var u := Vector3(cos(a),sin(a),0)
		var v := Vector3(cos(b),sin(b),0)
		var p := rim-out*.036
		_quad(p+u*radius,p+v*radius,rim+v*(radius-.04),rim+u*(radius-.04),out,"343331","matte")
		_quad(rim+u*(radius-.04),rim+v*(radius-.04),rim+v*.204,rim+u*.204,out,TYRE,"matte")
		_quad(rim+u*.204,rim+v*.204,p+v*.153,p+u*.153,out,"887662" if not damaged else "6b4834")
	bar(rim-out*.036,rim-out*.025,.159,"45423c","steel")
	bar(rim-out*.025,rim+out*.014,.082,"a08b72","steel")
	for i in 5:
		var a := TAU*i/5.
		var pos := rim+Vector3(cos(a),sin(a),0)*.119
		bar(pos-out*.024,pos+out*.002,.031,"25241e")

func _bonnet():
	# Folded leading edge and a raised spine that follows the bonnet rake.
	var last := PackedVector3Array()
	for t: float in [0.,.11,.27,.68,1.]:
		var x := lerpf(FRONT,front,t)
		var w := _width(x)-.054
		var h := _belt(x)
		var rise := .043*smoothstep(0.,.27,t)
		var row := PackedVector3Array([Vector3(x,h,-w),Vector3(x,h+rise,-w*.78),
			Vector3(x,h+rise+.011,0.),Vector3(x,h+rise,w*.78),Vector3(x,h,w)])
		if not last.is_empty():
			for j in 4:
				_quad(last[j],last[j+1],row[j+1],row[j],Vector3.UP,paint if j in [1,2] else paint.darkened(.07))
		last=row
	for side in [-1,1]:
		var z: float = side*.554
		beam(Vector3(lerpf(FRONT,front,.29),sill-.041,z),Vector3(front-.036,sill+.04,z),.015,.025,SEAM)
	# A layer of peeled enamel follows the upper skin rather than floating.
	for i in 8:
		var t:=rand(.33,.9)
		var z:=rand(-.43,.43)
		_patina(Vector3(lerpf(FRONT,front,t),_belt(lerpf(FRONT,front,t))+.061-absf(z)*.018,z),
			Vector3(front-FRONT,.122,0)*rand(.036,.103),Vector3.FORWARD*rand(.024,.077))

func _patina(p: Vector3,u: Vector3,v: Vector3):
	var last:=p+u
	for i in range(1,8):
		var angle:=TAU*i/7.
		var point:=p+u if i==7 else p+(u*cos(angle)+v*sin(angle))*rand(.48,1.4)
		face(p,last,point,"713925" if i%3 else "844226","steel")
		last=point

func _cab():
	var left:=Vector3(front,glazing,-.749)
	var crown:=Vector3(roof_start,top-.073,-.624)
	var right:=left*Vector3(1,1,-1)
	var crest:=crown*Vector3(1,1,-1)
	_quad(left,right,crest,crown,Vector3.LEFT,"30484b","matte")
	# Cold sky along the unbroken windshield, a dark wiper and a star crack.
	var edge:=left.lerp(crown,.78)
	_quad(edge,edge*Vector3(1,1,-1),crest,crown,Vector3.LEFT,"476265","matte")
	bar(left,right,.043,SEAM)
	bar(crown,crest,.035,TRIM,"steel")
	var out:=Vector3(-.012,.013,0)
	var impact:=right.lerp(crest,.54)+out-Vector3.BACK*.206
	for tip in [right.lerp(crest,.35),right.lerp(crest,.89),crown.lerp(crest,.598),left.lerp(right,.58)]:
		var bend:=impact.lerp(tip+out,.42)+Vector3.BACK*.049
		bar(impact,bend,.006,"849a90")
		bar(bend,tip+out,.004,"758888")
	bar(left.lerp(right,.12)+out,left.lerp(crown,.18)+Vector3.BACK*.69+out,.014,"23282a")
	# Roof sections form a rolled drip rail and rounded corners in plan view.
	var prev:=PackedVector3Array()
	for k in 5:
		var x:float=[roof_start-.028,roof_start+.068,(roof_start+roof_end)*.5,roof_end-.068,roof_end+.028][k]
		var w:float=[.616,.671,.682,.671,.616][k]
		var h:=top-(.046 if k in [0,4] else 0.)
		var section:=PackedVector3Array([Vector3(x,top-.09,-w),Vector3(x,h,-w+.084),
			Vector3(x,h,w-.084),Vector3(x,top-.09,w)])
		if k>0:
			for j in 3:
				_quad(prev[j],prev[j+1],section[j+1],section[j],Vector3.UP,roof if j==1 else roof.darkened(.086))
		prev=section
	box(Vector3((roof_start+roof_end)*.5,top-.089,0),Vector3(roof_end-roof_start,.056,1.235),SEAM)
	for i in 13:
		var p:=Vector3(rand(roof_start+.138,roof_end-.14),top+.006,rand(-.474,.474))
		_patina(p,Vector3.RIGHT*rand(.027,.122),Vector3.FORWARD*rand(.022,.069))
	# Interior detail through the missing side pane.
	box(Vector3((back+front)*.5,sill-.022,0),Vector3(back-front,.096,1.49),"282925")
	for side in [-1,1]:
		var seat:=Vector3(roof_start+.51,sill+.129,side*.33)
		box(seat,Vector3(.136,.35,.426),"594639","canvas",Vector3(0,0,-.116))
		box(seat+Vector3(.021,.189,0),Vector3(.118,.133,.244),"473e32","canvas")
func _windows(s: float):
	var out:=Vector3.BACK*s
	var a:=Vector3(front,glazing,s*.749)
	var b:=Vector3(back,glazing,s*.749)
	var c:=Vector3(roof_end,top-.073,s*.624)
	var d:=Vector3(roof_start,top-.073,s*.624)
	var pillar_x:=back if truck else (.066 if van else .129)
	var foot:=Vector3(pillar_x,glazing,a.z)
	var cap:=Vector3(roof_end if truck else pillar_x+.033,d.y,d.z)
	beam(a,d,.071,.089,paint,"steel")
	beam(b,c,.103,.097,paint,"steel")
	beam(a,b,.059,.054,TRIM,"steel")
	bar(d,c,.037,roof,"steel")
	# The near window is smashed, with one shard remaining by the mirror.
	if s<0.: _quad(a,foot,cap,d,out,"263b41","matte")
	else: face(a,a.lerp(foot,.281),d,"415a5f","matte")
	if truck:
		if s>0.: _quad(b,b-2.*out*.749,c-2.*out*.624,c,Vector3.RIGHT,"25363b","matte")
		return
	beam(foot,cap,.098,.08,paint,"steel")
	if van:
		_quad(foot,b,c,cap,out,paint)
		# The rescue van has a broad enamel badge and a faded warning stripe.
		# Match their lean to the side wall instead of using a vertical sticker.
		var tilt:=-s*atan(.125/(d.y-a.y))
		box(Vector3(.912,glazing+.351,s*.704),Vector3(.854,.588,.039),"b24a26","matte",Vector3(tilt,0,0))
		for extent in [Vector2(.432,.129),Vector2(.129,.432)]:
			box(Vector3(.912,glazing+.351,s*.728),Vector3(extent.x,extent.y,.019),"f3dcab","matte",Vector3(tilt,0,0))
	else:
		_quad(foot,b,c,cap,out,"253a3f","matte")
		var mid:=foot.lerp(b,.573)
		var upper:=cap.lerp(c,.61)
		beam(mid,upper,.088,.071,paint,"steel")
		face(mid+out*.005,b+out*.005,c+out*.005,"354f55","matte")

func _trim(s: float):
	var z:=s*(SKIN+.011)
	var stripe:Color=Color("c35a30" if van else ("e0c393" if truck else "c89057"))
	var h:=sill-.142
	var start:=-1.52 if van else -.987
	var stop:=.425 if truck else 1.53
	box(Vector3((stop+start)*.5,h,z),Vector3(stop-start,.116 if van else .057,.018),stripe,"matte")
	if truck:
		box(Vector3(1.038,h,s*.828),Vector3(1.049,.057,.018),stripe,"matte")
	for x:float in [-.663,.364 if truck else .095]:
		beam(Vector3(x,.392,z),Vector3(x,sill-.056,z),.015,.021,SEAM)
	if not truck:
		beam(Vector3(.674,.386,z),Vector3(.956,sill-.053,z),.017,.02,SEAM)
	for x:float in ([.173] if truck else [-.124,.714]):
		box(Vector3(x,h-.072,s*.843),Vector3(.165,.033,.044),TRIM,"steel")
	var mirror:=Vector3(front+.182,glazing+.073,s*.947)
	bar(mirror,Vector3(front+.251,sill,s*.755),.027,SEAM,"steel")
	box(mirror,Vector3(.073,.123,.16),SEAM,"steel",Vector3(.09,.172*s,.07))
	box(mirror+Vector3.RIGHT*.04,Vector3(.019,.098,.137),"768c8a","matte",Vector3(.09,.172*s,.07))
	for i in 10:
		var chip:=Vector3(rand(-.599,.61),rand(.389,sill-.165),s*.833)
		_patina(chip,Vector3.RIGHT*rand(.024,.135),Vector3.UP*s*rand(.023,.055))

func _nose():
	var h:=_belt(FRONT)
	box(Vector3(FRONT+.039,(h+.39)*.5,0),Vector3(.09,h-.39,1.411),paint,"steel")
	var lamp_y:=h-.169
	box(Vector3(FRONT-.02,lamp_y,0),Vector3(.058,.258,.76),"232829")
	for j in 4:
		box(Vector3(FRONT-.054,lamp_y-.093+j*.057,0),Vector3(.022,.019,.744),"9c8b73","steel")
	# Buckled bumper with a plate twisted off one rivet.
	box(Vector3(FRONT-.025,.426,0),Vector3(.145,.116,1.62),"736c5c","steel",Vector3(.041,.024,0))
	box(Vector3(FRONT-.102,.424,.04),Vector3(.024,.109,.415),"c4b998","steel",Vector3(.136,.04,.16))
	for s in [-1,1]:
		var lamp:=Vector3(FRONT-.029,lamp_y,.536*s)
		bar(lamp+Vector3.RIGHT*.033,lamp-Vector3.RIGHT*.027,.138,SEAM)
		bar(lamp-Vector3.RIGHT*.028,lamp-Vector3.RIGHT*.043,.111,"ddc892" if s>0 else "524e43")
		if s<0:
			bar(lamp-Vector3(.047,.079,.063),lamp+Vector3(-.047,.062,.091),.014,"211e1a")
		box(Vector3(FRONT-.016,h-.338,s*.625),Vector3(.061,.053,.12),"d47822")
		box(Vector3(TAIL-.006,sill-.218,s*.697),Vector3(.093,.254,.103),"782b1f")
		box(Vector3(TAIL+.017,sill-.132,s*.697),Vector3(.058,.07,.111),"de8632")
	box(Vector3(TAIL,.409,0),Vector3(.137,.139,1.591),"544d43","steel",Vector3(.033,0,0))

func _cargo():
	var mid:=(roof_end+roof_start)*.5
	if truck:
		# Recessed bed with flanged sides and bare planks. The bars stay
		# behind the cab when the tailgate drops after a successful search.
		box(Vector3(1.128,.596,0),Vector3(1.39,.113,1.349),SEAM)
		for j in 7:
			box(Vector3(1.128,.657,(j-3)*.171),Vector3(1.315,.026,.162),"66503d","planks")
		for s in [-1,1]:
			box(Vector3(1.126,.809,s*.66),Vector3(.826,.336,.261),"324743","steel")
			beam(Vector3(.45,sill,s*.756),Vector3(1.821,sill-.034,s*.704),.068,.112,paint,"steel")
			bar(Vector3(.56,sill,s*.71),Vector3(.552,top-.136,s*.584),.043,"675342","steel")
			bar(Vector3(.552,top-.136,s*.584),Vector3(1.107,sill,s*.742),.037,"664c3d","steel")
		bar(Vector3(.552,top-.136,-.584),Vector3(.552,top-.136,.584),.046,"715c45","steel")
		post(Vector3(1.196,.762,.043),.347,.177,TYRE)
		post(Vector3(1.196,.851,.043),.191,.026,"736050","steel")
		post(Vector3(1.196,.866,.043),.093,.01,"352d21")
	elif van:
		box(Vector3(roof_start+.42,top+.035,0),Vector3(.231,.066,1.077),SEAM)
		for s in [-1,1]:
			box(Vector3(roof_start+.42,top+.108,s*.379),Vector3(.201,.101,.268),"4d8faa")
		box(Vector3(.936,top+.055,0),Vector3(.603,.091,.665),"b6ad98","steel")
		for i in 6:
			box(Vector3(.737+.073*i,top+.112,0),Vector3(.032,.025,.5),"695c48","steel")
	else:
		# Rusty station wagon with a partly collapsed luggage rack.
		for s in [-1,1]:
			var rail:=Vector3(mid,top+.124,s*.529)
			bar(rail-Vector3.RIGHT*.769,rail+Vector3.RIGHT*.769,.023,"865736","steel")
			for x in [-.736,.736]:
				bar(rail+Vector3.RIGHT*x,rail+Vector3.RIGHT*x-Vector3.UP*.124,.027,"514439","steel")
		for i in [0,1,2,4,5]:
			box(Vector3(mid+.277*(i-2.5),top+.082,0),Vector3(.093,.049,1.056),"776452","planks",Vector3(0,.172 if i==4 else 0.,0))

func _hatch() -> Node3D:
	var door:=Node3D.new()
	root.add_child(door)
	var hinge:=Vector3(TAIL,.641,0) if truck else Vector3(roof_end,top-.057,0)
	door.transform=pivot*Transform3D(Basis.IDENTITY,hinge)
	# All parts on a given hinge are vertex-coloured faces of one moving mesh.
	var art=get_script().new(door,materials,347)
	var bottom:=Vector3(TAIL-hinge.x,.49-hinge.y,0)
	var slope:=Vector3(TAIL-hinge.x,sill+.022-hinge.y,0)
	var w:=Vector3.BACK*.671
	if truck:
		slope.y=.389
		bottom.y=0.
		box(Vector3(TAIL-.021,.558,0),Vector3(.087,.19,1.345),paint,"steel")
	else:
		var edge:=Vector3.BACK*.617
		art._quad(-edge,edge,slope+w,slope-w,Vector3.RIGHT,"314143","matte")
		for s: float in [-1.,1.]:
			var high:=edge*s+Vector3.RIGHT*.019
			var low:=slope+w*s+Vector3.RIGHT*.019
			var inset:=s*Vector3.BACK*.068
			art._quad(high,low,low-inset,high-inset,Vector3.RIGHT,paint,"matte")
			art._quad(high,low,low-Vector3.RIGHT*.074,high-Vector3.RIGHT*.074,Vector3.BACK*s,paint.darkened(.17),"matte")
	art._quad(bottom-w,bottom+w,slope+w,slope-w,Vector3.RIGHT,paint,"matte")
	var fold:=Vector3.LEFT*.063
	art._quad(slope-w,slope+w,slope+w+fold,slope-w+fold,Vector3.UP,TRIM,"matte")
	art._quad(bottom-w,bottom+w,bottom+w+fold,bottom-w+fold,Vector3.DOWN,SEAM,"matte")
	for s: float in [-1.,1.]:
		art._quad(bottom+s*w,slope+s*w,slope+s*w+fold,bottom+s*w+fold,Vector3.BACK*s,paint.darkened(.23),"matte")
	art._hatch_detail(slope,.018,.67,.023,TRIM)
	art._hatch_detail(slope,.097,.142,.031,SEAM)
	art._hatch_detail(slope,.245,.201,.068,"52453a")
	art._hatch_detail(slope+Vector3.RIGHT*.008,.245,.188,.052,"bcb18e")
	art.flush()
	return door

func _hatch_detail(anchor: Vector3,drop: float,width: float,height: float,tone: String):
	var p:=anchor+Vector3(.013,-drop,0.)
	var w:=Vector3.BACK*width
	var h:=Vector3.UP*height
	_quad(p-w-h,p+w-h,p+w+h,p-w+h,Vector3.RIGHT,tone,"matte")

func _growth():
	# Grounded creepers spread over the dented rear wheel on the near side.
	for j in 4:
		var start:=Vector3(1.61,.045,.892+j*.017)
		for i in 10:
			var step:=Vector3(-.014-.016*j,.085+.014*cos(i),.013*sin(i+j))
			var next:=start+step
			bar(start,next,.01,"554c2d")
			var d:=Vector3(-step.y,step.x,.041)*(-1 if i%2 else 1)
			var tip:=next+d*rand(.74,1.62)
			face(start,tip,next,pick(["47552c","59612d","626438"]),"bush")
			start=next
