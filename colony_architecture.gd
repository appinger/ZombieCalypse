extends "res://settlement.gd"
## Permanent structures share their site's existing material batches. Only
## moving pieces get local pivots. Absolute scene time drives every animation.

const Geometry = preload("res://geometry.gd")
const PAINT := ["345759","884632","536456"]
const CEDAR := ["a48b6d","927658","a68b69","978167","927456","a38360"]
const WEATHERBOARD := ["314c4d","694032","465447"]
const LIME := "d9cba7"
const BRASS := "ba8b52"
const TRIM := "523c30"
var cloth := "matte"
var wood := "matte"
var facade := 0
var patched := false
var shutters:Array[Node3D]=[]
var front_door:Node3D
var dish_mount:Node3D
var flywheel:Node3D
var piston:Node3D
var indicator:Node3D
var beacon:Node3D

func _sheet_colours()->Array:
	var cols:Array=[
		["405452","465552","364c4c","425758","334849"],
		["824734","773e2c","94563a","6e3e30","81503c"],
		["475456","424e51","526060","636d66","515e60"]][facade]
	if patched: cols.append_array(["7d4a39","6d5743"])
	return cols

func _hinge(label:String,p:Vector3)->Node3D:
	var node:=Node3D.new()
	node.name=label
	node.position=pivot*p
	root.add_child(node)
	return node

func _shutter(p:Vector3,side:int,w:float,h:float):
	var leaf:=_hinge("Shutter",p)
	var parts:=Geometry.new(leaf,materials,421+side+facade)
	for j in 6:
		parts.box(Vector3(side*w*.5,(j-2.5)*h/6.,0),Vector3(w,h*.151,.044),PAINT[facade],wood,Vector3(.191,0,0))
	for dx in [.07,.93]:
		parts.box(Vector3(side*w*dx,0,0),Vector3(.044,h,.088),BEAM,wood)
	for dy in [-.39,.39]:
		parts.box(Vector3(side*w*.5,dy*h,0),Vector3(w,.044,.091),IRON,"steel")
		parts.post(Vector3(0,dy*h,0),.035,.119,BRASS,"steel")
	parts.flush()
	leaf.rotation.y=-side*.11
	shutters.append(leaf)

func _cabinet_door():
	front_door=_hinge("Door",Vector3(-.532,.274,1.63))
	var g:=Geometry.new(front_door,materials,168+facade)
	for j in 5:
		g.box(Vector3(.106+j*.212,1.,0),Vector3(.207,2.,.075),g.pick(TIMBER),wood)
	for h in [.33,1.71]:
		g.box(Vector3(.53,h,.053),Vector3(1.,.092,.039),PAINT[facade],"steel")
		g.post(Vector3(.012,h,.071),.052,.15,IRON,"steel")
		for i in 3:
			g.bar(Vector3(.13+i*.33,h,.067),Vector3(.13+i*.33,h,.094),.024,BRASS,"steel")
	g.box(Vector3(.936,.954,.049),Vector3(.099,.207,.04),IRON,"steel")
	g.ball(Vector3(.936,.985,.108),Vector3.ONE*.089,BRASS,"steel")
	g.flush()
	front_door.rotation.y=1.27

# Each roof has a local frame. Horizontal coordinates measure along the ridge,
# down the pitch, and out from the roof. Both gable orientations use the same
# lapped, clipped shingles. A board behind them closes the broken corners.
func _shingle_slope(crest:float,down:Vector3,span:float,run:float,columns:int,rows:int):
	var axis:=down.cross(Vector3.UP).normalized()
	var normal:=axis.cross(down)
	var origin:=Vector3.UP*crest
	var frame:=Basis(axis,down,normal)
	put("box",origin+down*(run*.5)-normal*.056,Vector3(span,run,.106),"352a23",wood,frame)
	var palette:Array=[
		["354e50","3f5354","49605f","4a5e5d","354b4a","435958"],
		["904e33","884a33","7d4734","945037","7a3d2c","a15939"],
		["4f574a","586457","636953","676f5f","4f5b50","5b665a"]][facade]
	var pitch:=run/rows
	var width:=span/columns
	var patched_row:=2+facade
	for row in rows:
		var stagger:=.5 if row%2 else 0.
		for i in columns+(row%2):
			var left:=maxf(0.,i-stagger)*width-span*.5+.005
			var right:=minf(columns,i+1.-stagger)*width-span*.5-.005
			var patch:=patched and row==patched_row and i in [3,4,5]
			var tone:Color=Color(pick(palette)) if not patch else Color(pick(["77604d","684d3c","76523b"]))
			var chip:=rand(.017,.036)
			var tail:=pitch*(row+1)+rand(-.008,.011)
			var start:=origin+down*(pitch*row-.008)+normal*.009
			var sill:=origin+down*tail+normal*rand(.046,.065)
			var a:=start+axis*left
			var b:=start+axis*right
			var c:=sill+axis*right-down*chip
			var d:=sill+axis*(right-chip)
			var e:=sill+axis*(left+chip)
			var f:=sill+axis*left-down*chip
			face(a,b,c,tone,wood)
			face(a,c,f,tone,wood)
			face(f,c,d,tone.lightened(.025),wood)
			face(f,d,e,tone.lightened(.025),wood)
			var edge:=tone.darkened(.29)
			var t:=normal*.068
			face(e,d,d-t,edge,wood)
			face(e,d-t,e-t,edge,wood)
			face(a,f,f-t,edge,wood)
			face(c,b,c-t,edge,wood)
			if patch:
				put("box",(c+f)*.5-down*.046+normal*.013,Vector3(right-left-.009,.044,.026),BRASS,"steel",frame)

func _ridge(centre:Vector3,along:Vector3,length:float):
	var count:=ceili(length/.51)
	var span:=length/count
	for i in count:
		var offset:=along*(span*(i-count*.5))
		var dark:bool=(i+facade)%4==0
		bar(centre+offset,centre+offset+along*span,.115,"60402e" if dark else "89523a","steel")
		bar(centre+offset,centre+offset+along*.049,.124,"aa7852","steel")

# A stone fireback wraps the stove pipe and ends in a salvaged coping stone.
# The original flue anchor is retained so smoke leaves the physical cap.
func _hearth_stack(p:Vector3):
	box(p+Vector3.UP*.15,Vector3(.462,.76,.473),"604838")
	for i in 6:
		for s in [-1,1]:
			var pos:=Vector3(.137*s,.135*i-.22,0)
			var rot:=Basis(Vector3.UP,PI/2.*(i%2))
			put("box",p+rot*pos,Vector3(.265,.129,.538),pick(["934e36","965d44","9c543a","815040","a76849"]),"matte",rot)
	box(p+Vector3.UP*.581,Vector3(.627,.109,.627),"968372")
	box(p+Vector3.UP*.657,Vector3(.535,.053,.528),IRON,"steel")

func _casing(p:Vector3,w:float,h:float,accent:String):
	# Recess the panes behind a warm-painted, two-step window jamb.
	for side in [-1,1]:
		box(p+Vector3(side*(w*.5+.067),0,.175),Vector3(.094,h+.211,.087),accent,wood)
		box(p+Vector3(side*(w*.5+.015),0,.177),Vector3(.032,h+.048,.033),LIME,wood)
		box(p+Vector3(0,side*(h*.5+.019),.167),Vector3(w+.084,.038,.06),LIME,wood)
		# Tied fabric on the inside of the wooden mullions. Its folds
		# leave the middle panes open for the warm light after dusk.
		var fabric:=Color(["ba603f","4c7a71","b28a49"][facade])
		var edge:=p+Vector3(side*(w*.5-.024),0,.122)
		var tie:=edge+Vector3(-side*w*.049,-h*.126,.0)
		for i in 4:
			var top:=edge+Vector3(-side*w*.056*i,h*.497,0)
			var knot:=tie+Vector3(-side*w*(i-2)*.019,0,.0)
			var hem:=edge+Vector3(-side*w*.046*i,-h*.49,0)
			beam(top,knot,.066*w,.013,fabric.darkened(.17*(i%2)),cloth)
			beam(knot,hem,.058*w,.013,fabric.darkened(.17*(i%2)),cloth)
		box(tie+Vector3.BACK*.009,Vector3(w*.124,.042,.016),LIME,wood)
	box(p+Vector3(0,-h*.5-.11,.201),Vector3(w+.305,.075,.138),accent,wood)

func _porch_post(x:float,z:float,top:float,side:int):
	box(Vector3(x,.159,z),Vector3(.211,.331,.205),"776857")
	box(Vector3(x,top*.5+.124,z),Vector3(.125,top-.247,.126),"6e4c31",wood)
	for y in [.373,top-.22]:
		box(Vector3(x,y,z),Vector3(.163,.088,.157),IRON,"steel")
		bar(Vector3(x,y,z+.068),Vector3(x,y,z+.092),.028,BRASS,"steel")
	beam(Vector3(x,top-.513,z),Vector3(x-side*.349,top-.05,z),.079,.089,BEAM,wood)
	beam(Vector3(x,top-.493,z),Vector3(x,top+.033,z-.556),.094,.104,BEAM,wood)

func _porch_roof(x:float,y:float,z:float,w:float,d:float,a:float):
	var pos:=Vector3(x,y,z)
	var frame:=Basis(Vector3.RIGHT,a)
	var count:=ceili(w/.478)
	var width:=w/count
	var colour:=Color(["954e31","3c5655","7d4d39"][facade])
	for i in count:
		var here:=pos+frame*Vector3((i+.5-count*.5)*width,0,0)
		put("box",here,Vector3(width-.003,.067,d),colour.darkened(rand(0,.122)),"steel",frame)
		put("box",here+frame*Vector3(-width*.478,.041,0),Vector3(.051,.062,d+.036),colour.darkened(.21),"steel",frame)
	var lip:=pos+frame*Vector3(0,-.055,d*.5)
	box(lip,Vector3(w+.081,.121,.113),BEAM,wood)
	box(lip+Vector3(0,.018,.062),Vector3(w+.029,.049,.021),"d8b27b",wood)
	if w>2.:
		# Two short strings hung from three hooks. The same day/night
		# material as the windows avoids adding dynamic lights per bulb.
		var span:=w*.427
		for hook in [-1,0,1]:
			bar(lip+Vector3(hook*span,-.03,.024),lip+Vector3(hook*span,-.088,.074),.027,BRASS,"steel")
		for side in [-1,1]:
			var end:=lip+Vector3(0,-.077,.056)
			for j in 8:
				var k:=(j+1)/8.
				var point:=lip+Vector3(side*k*span,-.073-.123*sin(k*PI),.059)
				bar(end,point,.014,IRON,"steel")
				end=point
				if j%2==0:
					post(point+Vector3.DOWN*.026,.036,.058,BRASS,"steel")
					var tone:="ffa132" if (j+facade)%3 else "ffda84"
					ball(point+Vector3.DOWN*.096,Vector3(.108,.131,.108),tone,"glass")

func _hanging_basket(top:Vector3):
	var centre:=top-Vector3.UP*.528
	for k in 3:
		var side:=Vector3(cos(k*TAU/3.),0,sin(k*TAU/3.))
		bar(top,centre+side*.147,.009,"a58051")
	post(centre,.159,.129,"99482e")
	post(centre+Vector3.UP*.061,.175,.038,"c47345")
	for i in 13:
		var v:=Vector3(cos(i*2.39),0,sin(i*2.39))
		var pos:=centre+v*rand(.104,.198)+Vector3.UP*rand(.035,.13)
		ball(pos,Vector3(.163,.108,.089),pick(["687a41","8a8b34","485620"]),"leaves",Vector3(.13,-2.39*i,.39))
		if i%2: ball(pos+Vector3.UP*.062,Vector3.ONE*.065,pick(["ffa04a","ece1b3","bf432e"]),"leaves")

func _front_steps(loft:bool):
	# Two pieces of oak per tread. The loft keeps its old stone risers
	# underneath, while the little house rests on simple timber joists.
	var width:=2.198 if loft else 1.512
	var toe:=3.314 if loft else 2.574
	var top:=.438 if loft else .267
	var rise:=.133 if loft else .078
	var run:=.33 if loft else .31
	for step in 3:
		var y:=top-(2-step)*rise
		var z:=toe-step*run
		var grain:Color=Color(pick(TIMBER))
		if not loft:
			box(Vector3(0,y-.089,z-run*.5),Vector3(width-.092,.103,run),BEAM,wood)
		box(Vector3(0,y-.091,z-.029),Vector3(width-.046,.095,.037),TRIM,wood)
		for i in 2:
			var colour:=grain.lightened(.064) if i==0 else grain
			box(Vector3(0,y-.023,z-run*(.25+i*.5)),Vector3(width,.046,run*.5-.012),colour,wood)
		box(Vector3(0,y-.012,z-.006),Vector3(width-.02,.022,.021),"c48b51",wood)
		for s in [-1,1]:
			post(Vector3(s*(width*.5-.168),y,z-.086),.021,.016,IRON,"steel")
	for s in [-1,1]:
		var a:=Vector3(s*(width*.5-.024),top+.046,toe-run*2.99)
		var b:=Vector3(a.x,top+.018-rise*3.,toe-.029)
		beam(a,b,.133,.188,BEAM,wood)
		beam(a+Vector3.UP*.096,b+Vector3.UP*.096,.14,.042,PAINT[facade],wood)
		var end:=Vector3(b.x,b.y+.011,b.z-.016)
		box(end,Vector3(.158,.214,.105),IRON,"steel")
		bar(end+Vector3.BACK*.045,end+Vector3.BACK*.075,.032,BRASS,"steel")

func _first_home():
	# An open door leads into a room with real depth. All four walls and their
	# gables are present when the camera rotates around the settlement.
	box(Vector3(0,.015,0),Vector3(4.38,.36,3.39),"544c43")
	for s in [-1,1]:
		for i in 9:
			box(Vector3(.48*(i-4),.072,s*1.677),Vector3(.461,.29,.166),pick(["776c5c","847b68","736c5c"]))
		for k in 7:
			box(Vector3(2.139*s,.085,.464*(k-3)),Vector3(.18,.28,.437),"716552")
		for t in [-1,1]:
			box(Vector3(2.013*s,1.259,t*1.55),Vector3(.165,2.45,.17),BEAM,wood)
			box(Vector3(2.013*s,.357,t*1.55),Vector3(.19,.178,.19),IRON,"steel")
		# Dark painted lower courses wrap around the bleached upper boards.
		var siding:=Color(WEATHERBOARD[facade])
		for j in 10:
			var h:=.344+j*.213
			var side_tint:=siding.darkened(rand(0,.15)) if j<3 else Color(pick(CEDAR))
			var front_tint:=siding.darkened(rand(0,.15)) if j<3 else Color(pick(CEDAR))
			box(Vector3(s*2.016,h,0),Vector3(.14,.211,3.11),side_tint,wood,Vector3(0,0,-s*.156))
			box(Vector3(s*1.32,h,1.55),Vector3(1.38,.211,.152),front_tint,wood,Vector3(.156,0,0))
		box(Vector3(s*2.095,.886,0),Vector3(.076,.056,3.103),siding,wood)
		box(Vector3(s*1.315,.886,1.641),Vector3(1.325,.056,.076),siding,wood)
		box(Vector3(s*.602,1.305,1.58),Vector3(.153,2.212,.177),BEAM,wood)
		box(Vector3(s*1.998,2.38,0),Vector3(.166,.174,3.93),BEAM,wood)
		var prev:=pivot
		at(Vector3.ZERO,s*PI/2.)
		window(.12,1.55,2.13,1.09,.79,s==1 or facade==1)
		_casing(Vector3(.12,1.55,2.13),1.09,.79,PAINT[facade])
		for side in [-1,1]:
			beam(Vector3(side*1.467,.392,2.116),Vector3(side*.85,1.224,2.116),.116,.081,BEAM,wood)
		if s==1:
			_planter(Vector3(.12,.956,2.316),1.25)
			for side in [-1,1]:
				beam(Vector3(.12+side*.476,.538,2.085),Vector3(.12+side*.476,.859,2.391),.074,.095,BEAM,wood)
		pivot=prev
		window(s*1.312,1.45,1.641,.746,.758)
		_casing(Vector3(s*1.312,1.45,1.641),.746,.758,TRIM)
		# Each leaf rests against a wall during daylight. At dusk they
		# swing through clear space in front of the sill and window panes.
		_shutter(Vector3(1.312+s*.406,1.45,1.873),s,.392,.767)
		for edge in [-1,1]:
			beam(Vector3(s*2.21,2.24,edge*1.55),Vector3(s*1.71,2.57,edge*1.55),.086,.11,BEAM,wood)
	for j in 10:
		box(Vector3(0,.344+j*.213,-1.55),Vector3(4.,.21,.13),WEATHERBOARD[facade] if j<3 else pick(CEDAR),wood)
	for k in 12:
		box(Vector3(.325*(k-5.5),.239,0),Vector3(.315,.069,3.15),pick(TIMBER),wood)
	box(Vector3(0,2.366,1.588),Vector3(4.258,.178,.193),BEAM,wood)
	var original:=pivot
	at(Vector3.ZERO,PI)
	window(.12,1.54,1.649,1.12,.73,facade==1)
	pivot=original
	_cabinet_door()
	_cottage_roof()
	# Narrow bunk, folded blanket and a table with a warm lamp.
	box(Vector3(1.292,.476,-.451),Vector3(1.07,.42,1.97),BEAM,wood)
	box(Vector3(1.292,.709,-.451),Vector3(1.06,.169,1.95),LIME,cloth)
	box(Vector3(1.293,.802,-.293),Vector3(1.064,.079,1.42),PAINT[facade],cloth)
	ball(Vector3(1.275,.848,-1.206),Vector3(.89,.22,.368),LIME,cloth)
	box(Vector3(-.483,1.064,-1.141),Vector3(1.87,.098,.68),"956a40",wood)
	for k in [-1,1]:
		box(Vector3(-.483+k*.78,.653,-1.141),Vector3(.127,.798,.533),BEAM,wood)
	_glass_lamp(Vector3(-.07,1.334,-1.121),.16)
	light(Vector3(0,1.451,-.337),1.48,2.612,Color("ffc174"))
	# The front landing and staggered flagstones lead directly to the shared
	# pedestrian aisle. Firewood stays under the eaves at the back.
	_front_steps(false)
	for i in 3:
		box(Vector3(.506*(i-1),.01,2.794),Vector3(.468,.164,.402),"877762","matte",Vector3(0,.062*i,0))
	# A lean-to covers the stoop and one side of the dwelling. Its position
	# follows the variant, leaving a clear aisle and a sunny window opposite.
	var lean:=1 if facade==1 else -1
	_porch_roof(lean*.579,2.389,2.189,3.019,1.39,.246)
	for s in [-1,1]:
		var px:float=lean*.579+s*1.379
		_porch_post(px,2.73,2.125,s)
		beam(Vector3(px,2.434,1.51),Vector3(px,2.143,2.776),.105,.107,TRIM,wood)
	_hanging_basket(Vector3(lean*1.708,2.152,2.651))
	for side in [-1,1]:
		box(Vector3(side*.623,1.264,1.699),Vector3(.076,2.031,.055),PAINT[facade],wood)
		for k in 3:
			bar(Vector3(side*.623,.428+k*.82,1.716),Vector3(side*.623,.428+k*.82,1.745),.022,BRASS,"steel")
	box(Vector3(0,2.309,1.73),Vector3(1.368,.115,.126),LIME,wood)
	_glass_lamp(Vector3(-.72,1.929,2.17),.132)
	light(Vector3(-.72,1.841,2.34),1.33,3.61,Color("ffb965"))
	# An off-centre flue sits through the sloping roof, with a square flashing.
	box(Vector3(-1.32,2.952,-.697),Vector3(.58,.092,.634),IRON,"steel",Vector3(0,0,.446))
	chimney(Vector3(-1.32,2.54,-.697),1.48)
	_hearth_stack(Vector3(-1.32,2.898,-.697))
	_firewood(Vector3(.76,.028,-2.14),.0)
	_planter(Vector3(-1.31,.887,1.803),.929)
	if facade==0:
		barrel(Vector3(1.606,-.031,2.207))
	else:
		_bench(Vector3(1.48,0,2.159))
	ivy(-2.01,1.665,1.85)
	_gravel(2.28,1.86)

func _cottage_roof():
	var slope:=.446
	var eave:=2.46
	var crest:=3.509
	for s in [-1,1]:
		var z:float=1.55*s
		for i in 8:
			var w:=4.14-.481*i
			box(Vector3(0,2.454+i*.121,z),Vector3(w,.119,.162),PAINT[facade] if i%3 else WEATHERBOARD[facade],wood)
		for j in [-1,1]:
			beam(Vector3(j*2.45,2.257,z),Vector3(0,3.452,z),.126,.157,BEAM,wood)
		box(Vector3(0,2.957,z),Vector3(.118,1.031,.197),BEAM,wood)
		_shingle_slope(crest,Vector3(s*cos(slope),-sin(slope),0),3.976,2.748,9,8)
		for edge in [-1,1]:
			beam(Vector3(s*eave,2.309,edge*1.989),Vector3(0,3.49,edge*1.989),.159,.123,PAINT[facade],wood)
			beam(Vector3(s*eave,2.319,edge*2.056),Vector3(0,3.499,edge*2.056),.045,.027,"daae7b",wood)
			beam(Vector3(.369*s,2.432,1.72*edge),Vector3(1.12*s,2.903,1.72*edge),.078,.101,BEAM,wood)
		bar(Vector3(s*2.479,2.252,-1.974),Vector3(s*2.479,2.252,1.974),.077,IRON,"steel")
		for n in 4:
			beam(Vector3(s*1.938,2.29,-1.74+n*1.137),Vector3(s*2.501,2.18,-1.74+n*1.137),.095,.084,BEAM,wood)
		# Each downspout follows its roof edge all the way to a splash block.
		bar(Vector3(s*2.455,2.244,-1.66),Vector3(s*2.247,1.997,-1.66),.061,IRON,"steel")
		bar(Vector3(s*2.247,1.997,-1.66),Vector3(s*2.247,.24,-1.66),.062,IRON,"steel")
		bar(Vector3(s*2.247,.24,-1.66),Vector3(s*2.444,.161,-1.66),.063,IRON,"steel")
		box(Vector3(s*2.477,.024,-1.66),Vector3(.636,.163,.362),"746a53")
	_ridge(Vector3(0,3.558,0),Vector3.BACK,4.145)
	_shed_dormer()
	# Loft window, circular frame and crossed mullions.
	bar(Vector3(0,2.841,1.605),Vector3(0,2.841,1.693),.285,BEAM,wood)
	bar(Vector3(0,2.841,1.691),Vector3(0,2.841,1.716),.226,"edaf59","glass")
	for s in [0,1]:
		box(Vector3(0,2.841,1.731),Vector3(.464-.428*s,.036+.428*s,.03),BEAM,wood)

func _shed_dormer():
	# A shallow salvaged-metal dormer sits against the east-facing slope.
	# Its sill clears the top course of shingles. The vanes and flue still
	# occupy the main ridge and the opposite pitch.
	var z:float=[.237,-.181,.383][facade]
	var centre:=Vector3(1.932,3.014,z)
	var frame:=Basis(Vector3.BACK,-.146)
	var top:=Vector3(1.198,3.439,z)
	var paint:=Color(["8c5036","344c4e","70452f"][facade])
	box(centre,Vector3(.096,.713,1.748),TRIM,wood)
	for s in [-1,1]:
		var wall:=centre+Vector3(0,0,.833*s)
		var upper:=wall+Vector3(0,.278,0)
		var lower:=wall-Vector3(0,.422,0)
		var peak:=upper+Vector3(-1.707,.254,0)
		if s>0: face(lower,upper,peak,PAINT[facade],wood)
		else: face(peak,upper,lower,PAINT[facade],wood)
		beam(peak,lower,.09,.108,IRON,"steel")
		beam(lower,upper,.117,.127,BEAM,wood)
		box(centre+Vector3(.086,.286*s,0),Vector3(.142,.075,1.847),LIME,wood)
		box(centre+Vector3(.063,0,.784*s),Vector3(.083,.565,.078),PAINT[facade],wood)
	# Keep panes separate so the warm line breaks up at overview distance.
	for i in 4:
		var pane:=centre+Vector3(.077,0,(i-1.5)*.381)
		box(pane,Vector3(.054,.473,.334),"f6b25f" if i!=1 else "cf893c","glass")
		if i<3: box(pane+Vector3(.038,0,.19),Vector3(.068,.518,.043),IRON,"steel")
	box(centre+Vector3(.123,.067,0),Vector3(.05,.037,1.556),BEAM,wood)
	box(centre+Vector3(.127,-.365,0),Vector3(.281,.096,1.942),IRON,"steel")
	# Folded standing seams and a deep, shaded lip on the roof overhang.
	put("box",top,Vector3(1.998,.116,2.05),paint,"steel",frame)
	put("box",top+frame*Vector3(-.949,-.084,0),Vector3(.119,.187,1.816),IRON,"steel",frame)
	for i in 6:
		put("box",top+frame*Vector3(0,.077,(i-2.5)*.398),Vector3(2.03,.057,.044),paint.darkened(.22),"steel",frame)
	put("box",top+frame*Vector3(.982,-.049,0),Vector3(.107,.114,2.091),BEAM,wood,frame)

func _upgraded_roof():
	# The loft turns the ridge across the front of the house. Keep the
	# original pitch for the rain catcher, gutter and dormer junctions.
	const SLOPE:=.57
	const HEIGHT:=4.624
	const HALF:=2.435
	var spring:=HEIGHT-HALF*tan(SLOPE)
	for side in [-1,1]:
		_shingle_slope(HEIGHT,Vector3(0,-sin(SLOPE),side*cos(SLOPE)),5.781,HALF/cos(SLOPE),13,8)
		var lip:=Vector3(0,spring-.092,side*2.494)
		bar(lip-Vector3.RIGHT*2.9,lip+Vector3.RIGHT*2.9,.097,IRON,"steel")
		box(Vector3(0,spring-.134,side*2.348),Vector3(5.743,.176,.142),BEAM,wood)
		for i in 9:
			var hanger:=lip+Vector3.RIGHT*(i-4)*.68
			bar(hanger-Vector3.RIGHT*.026,hanger+Vector3.RIGHT*.026,.109,"9e6843","steel")
			box(hanger+Vector3(0,-.116,-.18*side),Vector3(.114,.162,.37),BEAM,wood)
		for edge in [-1,1]:
			var x:float=edge*2.891
			beam(Vector3(x,HEIGHT-.084,0),Vector3(x,spring-.077,side*2.48),.143,.157,TRIM,wood)
			beam(Vector3(x+edge*.083,HEIGHT-.052,0),Vector3(x+edge*.083,spring-.047,side*2.48),.036,.025,LIME,wood)
		# Timber-filled gable with an attic vent. The narrow end remains
		# legible in the default overhead camera and from the reverse side.
		var original:=pivot
		pivot.basis=pivot.basis.rotated(Vector3.UP,side*PI/2.)
		for row in 9:
			box(Vector3(0,3.136+row*.164,2.517),Vector3(4.382-row*.495,.161,.132),pick(TIMBER),wood)
		box(Vector3(0,3.158,2.581),Vector3(4.408,.16,.189),BEAM,wood)
		for s in [-1,1]:
			beam(Vector3(1.819*s,3.19,2.618),Vector3(.354*s,4.183,2.618),.126,.099,PAINT[facade],wood)
			beam(Vector3(1.723*s,.521,2.58),Vector3(1.723*s,3.109,2.58),.14,.136,TRIM,wood)
			beam(Vector3(1.734*s,2.437,2.58),Vector3(1.091*s,3.075,2.58),.105,.142,TRIM,wood)
		box(Vector3(0,3.696,2.612),Vector3(.804,.763,.159),BEAM,wood)
		for k in 5:
			box(Vector3(0,3.438+k*.132,2.739),Vector3(.682,.102,.127),PAINT[facade],wood,Vector3(.24,0,0))
		_casing(Vector3(.45,1.93,2.6),1.56,1.03,PAINT[facade])
		_planter(Vector3(.44,1.129,2.798),1.611)
		for s in [-1,1]:
			beam(Vector3(.44+s*.619,.665,2.568),Vector3(.44+s*.619,1.037,2.92),.094,.083,BEAM,wood)
		pivot=original
	_ridge(Vector3(0,4.681,0),Vector3.RIGHT,5.984)
	_hearth_stack(Vector3(-1.81,4.221,-.77))

func _renovation():
	# The attic is habitable after an upgrade. The dormer sill drains
	# down the same slope as the main eaves.
	var x:float=[.66,-.59,.18][facade]
	box(Vector3(x,4.118,1.187),Vector3(1.28,.987,1.206),BEAM,wood)
	window(x,4.146,1.799,.917,.519)
	_casing(Vector3(x,4.146,1.799),.917,.519,PAINT[facade])
	for s in [-1,1]:
		box(Vector3(x+s*.392,4.713,1.198),Vector3(.891,.107,1.71),PAINT[facade],"steel",Vector3(0,0,-s*.347))
		beam(Vector3(x,4.851,2.024),Vector3(x+s*.828,4.545,2.024),.108,.116,BEAM,wood)
		for i in 4:
			var z:=.59+i*.331
			beam(Vector3(x,4.931,z),Vector3(x+s*.806,4.644,z),.041,.039,BOLT,"steel")
	for j in 3:
		box(Vector3(x,4.604+.087*j,1.772),Vector3(1.426-j*.46,.093,.162),pick(TIMBER),wood)
	bar(Vector3(x,4.894,.389),Vector3(x,4.894,2.097),.073,IRON,"steel")
	var badge:=Vector3(x,4.682,2.084)
	bar(badge-Vector3.BACK*.254,badge,.161,BEAM,wood)
	bar(badge,badge+Vector3.BACK*.036,.152,BRASS,"steel")
	bar(badge+Vector3.BACK*.036,badge+Vector3.BACK*.051,.118,PAINT[facade],"steel")
	for s in [-1,1]:
		beam(badge+Vector3(s*.078,-.031,.057),badge+Vector3(0,.052,.057),.033,.02,LIME,wood)
	_porch_roof(0,3.094,2.604,2.676,1.358,.22)
	for s in [-1,1]:
		_casing(Vector3(s*1.67,1.96,2.12),.96,.93,TRIM)
		box(Vector3(s*1.119,1.483,3.027),Vector3(.112,2.449,.122),PAINT[facade],wood)
		box(Vector3(s*1.12,2.797,3.037),Vector3(.192,.138,.178),LIME,wood)
		box(Vector3(s*1.116,1.68,3.094),Vector3(.047,1.329,.046),"c59d65",wood)
	# A salvaged, separate canopy over the rain barrel or crates.
	var side:=1 if facade==1 else -1
	_porch_roof(side*1.989,2.776,2.697,1.315,1.162,.237)
	_porch_post(side*2.581,3.143,2.541,side)
	_hanging_basket(Vector3(side*1.563,2.57,3.079))
	_front_steps(true)
	var before:=pivot
	pivot.basis=pivot.basis.rotated(Vector3.UP,PI)
	window(1.27,1.92,2.12,1.34,.9)
	window(-1.21,1.92,2.12,1.34,.9,false)
	for dx in [-1.,1.]: _planter(Vector3(dx*1.28,1.269,2.313),1.12)
	pivot=before
	# Front porch lamps need an unobstructed arc, so the upper shutters
	# close on the dormer above the porch rather than through those lamps.
	for s in [-1,1]:
		_shutter(Vector3(x+s*.491,4.146,2.033),s,.458,.516)
	_gravel(2.778,2.315)

func _glass_lamp(p:Vector3,r:float):
	post(p,r*.66,r*1.81,"ffbd5b","glow")
	for side in [-1,1]: post(p+Vector3.UP*side*.931*r,r*.87,r*.189,IRON,"steel")
	for j in 4:
		var a:=j*PI*.5
		post(p+Vector3(sin(a),0,cos(a))*r*.681,r*.07,r*1.939,BRASS,"steel")
	post(p+Vector3.UP*1.216*r,r,.471*r,IRON,"steel","cone")
	bar(p+Vector3.UP*1.2*r,p+Vector3.UP*2.*r,r*.092,IRON,"steel")

func _bench(p:Vector3):
	for s in [-1,1]:
		box(p+Vector3(s*.458,.238,0),Vector3(.113,.559,.449),BEAM,wood)
		box(p+Vector3(0,.509,s*.138),Vector3(1.266,.079,.261),pick(TIMBER),wood)
		box(p+Vector3(s*.46,.674,-.208),Vector3(.081,.604,.097),BEAM,wood)
	for i in 2: box(p+Vector3(0,.754+.196*i,-.253),Vector3(1.213,.17,.052),PAINT[facade],wood)

func _gravel(x:float,z:float):
	for j in 39:
		var side:=1. if j%2==0 else -1.
		var p:=Vector3(rand(-x,x),.02,z*side) if j%4<2 else Vector3(x*side,.02,rand(-z,z))
		if absf(p.x)<.88 and p.z>0.: continue
		var radius:=rand(.059,.223)
		ball(p,Vector3(radius,.124,radius*.839),pick(["655448","675d53","837159","8b775b"]),"matte",Vector3(.129,j*1.912,.086))

func ivy(x:float,z:float,h:float):
	# Growing shoots hug the support instead of wandering into the public
	# aisle. The same geometry is reused on the rotated side of the cottage.
	for j in 6:
		var prev:=Vector3(x+rand(-.129,.129),.01,z)
		var segments:=rng.randi_range(7,17)
		for i in segments:
			var p:=prev+Vector3(rand(-.081,.068),h/17.,rand(-.022,.023))
			p.x=clampf(p.x,x-.198,x+.198)
			p.z=clampf(p.z,z-.039,z+.039)
			bar(prev,p,.011,"574c2e")
			var side:=1. if i%2 else -1.
			var tip:=p+Vector3(.108*side,-.113,.09)
			var col:Color=Color(pick(["596538","7c8031","526230","43512d","869441"]))
			var centre:=p.lerp(tip,.42)+Vector3.BACK*.045
			for r in [-1,1]:
				var mid:=p.lerp(tip,.38)+Vector3(.066*r,.061*side*r,.012)
				face(p,mid,centre,col,"needles")
				face(centre,mid,tip,col*.88,"needles")
			prev=p

func _firewood(p:Vector3,yaw:float):
	var old:=pivot
	pivot*=Transform3D(Basis(Vector3.UP,yaw),p)
	for row in 4:
		for i in 7-row:
			var a:=Vector3((i-(6-row)*.5)*.217,.107+row*.191,-.291+rand(-.071,.031))
			var b:=a+Vector3(0,0,.569)
			bar(a,b,.111,pick(["563929","674733","523928"]),wood)
			for k in [-1,1]:
				var end:=b if k==1 else a
				bar(end,end+Vector3.BACK*k*.016,.088,"c58d53",wood)
	for s in [-1,1]:
		box(Vector3(s*.807,.384,0),Vector3(.072,.879,.379),BEAM,wood)
		box(Vector3(s*.444,.859,0),Vector3(.889,.075,.94),PAINT[facade],"steel",Vector3(0,0,-s*.101))
	pivot=old

func _planter(p:Vector3,w:float):
	box(p,Vector3(w,.19,.3),"835635",wood)
	box(p+Vector3.UP*.096,Vector3(w-.061,.036,.263),"302620")
	for s in [-1,1]:
		box(p+Vector3(s*.367*w,0,0),Vector3(.071,.219,.324),IRON,"steel")
	for i in 13:
		var b:=p+Vector3(rand(-.427,.427)*w,.112,rand(-.113,.113))
		var t:=b+Vector3(rand(-.079,.062),rand(.099,.226),.064)
		bar(b,t,.011,"658146")
		ball(b.lerp(t,.6),Vector3(.149,.061,.092),pick(["5a7331","898f3c","46582e"]),"leaves",Vector3(.36,i*.93,.37))
		if i%2: ball(t,Vector3.ONE*.074,pick(["e1ad42","da7840","e4e6d3"]),"leaves")

func _laboratory(level:int):
	# A former rail depot converted into a research station. Books, sample
	# trays and a brass sighting instrument identify the open workshop.
	var teal:="35625e"
	box(Vector3(0,.01,0),Vector3(5.28,.371,3.718),"73695b")
	for j in 17:
		box(Vector3((j-8)*.299,.212,0),Vector3(.289,.06,3.62),pick(TIMBER),wood)
	for s in [-1,1]:
		for t in [-1,1]:
			box(Vector3(s*2.381,1.239,t*1.584),Vector3(.16,2.479,.163),BEAM,wood)
			box(Vector3(s*2.381,.341,t*1.584),Vector3(.211,.143,.226),BRASS,"steel")
		for i in 5: box(Vector3(s*2.381,.379+i*.216,0),Vector3(.165,.209,3.16),teal,wood)
		box(Vector3(s*2.381,2.344,0),Vector3(.157,.162,3.45),BEAM,wood)
		var prev:=pivot
		at(Vector3.ZERO,s*PI*.5)
		for j in [-1,1]: window(.763*j,1.808,2.397,1.276,.836,j==1)
		pivot=prev
		beam(Vector3(s*2.353,1.938,1.591),Vector3(s*1.63,2.69,1.591),.116,.091,BEAM,wood)
		box(Vector3(s*1.612,.57,1.317),Vector3(1.465,.961,.787),PAINT[facade],wood)
		box(Vector3(s*1.612,1.118,1.317),Vector3(1.582,.144,.866),"b17a47",wood)
		for j in 3:
			box(Vector3(s*1.594,.424+j*.241,1.732),Vector3(1.316,.206,.051),"714829",wood)
			box(Vector3(s*1.594,.44+j*.241,1.788),Vector3(.19,.049,.043),BRASS,"steel")
	for i in 3:
		box(Vector3(0,.147-i*.056,1.871+i*.221),Vector3(1.69,.122,.234),pick(TIMBER),wood)
	for i in 11:
		box(Vector3(0,.347+i*.197,-1.621),Vector3(4.846,.193,.151),pick(TIMBER),wood)
	# Ribbed barrel vault with an alternating line of skylights. Damage is
	# painted on the metal strips and never changes the collision footprint.
	for k in 12:
		var a:=(k-6)*PI/20.
		var b:=a+PI/20.
		var left:=Vector3(sin(a)*3.121,3.631-(1.-cos(a))*3.121,0.)
		var right:=Vector3(sin(b)*3.121,3.631-(1.-cos(b))*3.121,0.)
		var skylight:=k in [3,4,7,8]
		for j in 3:
			var offset:=Vector3.BACK*(j-1)*1.219
			var glass:=skylight and j!=0
			beam(left+offset,right+offset,.089 if glass else .117,1.207,"89c4b8" if glass else (teal if j!=1 else "426861"),"glass" if glass else "steel")
		for z in [-1.836,-.613,.613,1.836]:
			var rim:Vector3=Vector3.BACK*z+Vector3.UP*.044
			beam(left+rim,right+rim,.119,.079,BRASS if level==2 else IRON,"steel")
		bar(left+Vector3.FORWARD*1.85,left+Vector3.BACK*1.85,.068,IRON,"steel")
		var last:=Vector3(left.x,2.325,-1.661)
		face(left+Vector3.FORWARD*1.661,last,right+Vector3.FORWARD*1.661,teal,wood)
		face(right+Vector3.FORWARD*1.661,last,Vector3(right.x,2.325,-1.661),teal,wood)
	box(Vector3(0,2.465,1.61),Vector3(4.953,.166,.188),BEAM,wood)
	# Open-book enamel sign, visible even at high camera inclination.
	var badge:=Vector3(0,2.864,1.701)
	bar(badge,badge+Vector3.BACK*.093,.552,"243e40","steel")
	bar(badge+Vector3.BACK*.093,badge+Vector3.BACK*.133,.489,teal,"steel")
	for s in [-1,1]:
		box(badge+Vector3(s*.183,.007,.155),Vector3(.342,.462,.035),LIME,cloth,Vector3(0,0,s*.14))
		for y in [-.076,.007,.09]:
			box(badge+Vector3(s*.189,y,.178),Vector3(.212,.023,.019),BEAM,wood,Vector3(0,0,s*.14))
	# Rear archive shelves. Physical spines retain legible variation under
	# changes in camera angle without any view-facing labels.
	for h in [.649,1.188,1.719,2.235]:
		box(Vector3(-.72,h,-1.279),Vector3(2.897,.061,.455),BEAM,wood)
		for i in (0 if h>2.2 else 13):
			var tall:=rand(.241,.429)
			box(Vector3(-2.086+i*.219,h+.03+tall*.5,-1.245),Vector3(.16,tall,.3),pick([teal,BEAM,"89482a","6e6437"]),wood)
			box(Vector3(-2.086+i*.219,h+.113,-1.09),Vector3(.152,.028,.018),BRASS,"steel")
	for i in 4:
		var p:=Vector3(-1.85,1.233+i*.097,1.344)
		box(p,Vector3(.434,.081,.532),LIME,cloth)
		box(p+Vector3.UP*.045,Vector3(.458,.021,.572),[BEAM,teal,"9d4a36",IRON][i],wood)
		box(p+Vector3.BACK*.269,Vector3(.458,.109,.024),[BEAM,teal,"9d4a36",IRON][i],wood)
	for s in [-1,1]:
		box(Vector3(-1.207+s*.163,1.215,1.443),Vector3(.321,.039,.398),LIME,cloth,Vector3(0,0,s*.122))
	for i in 4:
		var p:=Vector3(1.122+i*.228,1.32,1.433+sin(i)*.1)
		ball(p,Vector3(.195,.227,.195),"5d978f" if i%2 else "ac7341","glass")
		post(p+Vector3.UP*.133,.044,.138,"447a72","glass")
		post(p+Vector3.UP*.217,.051,.041,LIME,cloth)
	_glass_lamp(Vector3(-2.126,2.064,1.658),.162)
	light(Vector3(-1.372,1.966,1.877),2.,4.18,Color("ffc47c"))
	light(Vector3(1.284,1.762,.582),1.6,3.95,Color("7ed4c6"))
	# Survey dish mounted on a pedestal penetrating the curved roof.
	var anchor:=Vector3(1.253,3.788,-.563)
	post(anchor-Vector3.UP*.391,.359,.913,IRON,"steel")
	for h in [-.19,-.046,.083]:
		post(anchor+Vector3.UP*h,.415,.066,BRASS,"steel")
	if level==2:
		post(anchor+Vector3.UP*.27,.371,.431,teal,"steel")
		anchor.y+=.393
		for i in 3:
			var p:=Vector3(-1.613+i*.246,3.197,-1.023)
			post(p+Vector3.UP*.43,.108,.996,IRON,"steel")
			post(p+Vector3.UP*.938,.141,.098,BRASS,"steel")
			ball(p+Vector3.UP*1.014,Vector3.ONE*.157,"7be5df","glow")
	dish_mount=_hinge("Survey dish",anchor)
	var instrument:=preload("res://settlement.gd").new(dish_mount,materials,72)
	instrument.dish(Vector3.ZERO)
	instrument.box(Vector3(.021,.573,0),Vector3(.443,.264,.478),teal,"steel")
	instrument.post(Vector3(.022,.811,0),.166,.152,BRASS,"steel")
	instrument.flush()
	if level==1: dish_mount.scale=Vector3.ONE*.747
	indicator=_hinge("Research indicator",Vector3(2.03,1.379,1.436))
	var pilot:=Geometry.new(indicator,materials,49)
	pilot.post(Vector3.ZERO,.106,.363,"62ead4","glow")
	for side in [-1,1]: pilot.post(Vector3.UP*.196*side,.128,.062,IRON,"steel")
	pilot.flush()
	indicator.hide()
	_gravel(2.719,1.937)

func _lookout_roof(level:int):
	# Both decks keep a clear centre and an open ladder bay. The upper roof
	# overhang clears the separately purchased swinging beacon on the right.
	var eave:=7.968 if level==2 else 5.768
	var ridge:=eave+.566
	for s in [-1,1]:
		for end in [-1,1]:
			var corner:=Vector3(s*.97,eave,end*.97)
			var edge:=Vector3(1.7*s,eave,1.63*end)
			var peak:=Vector3(0,ridge,edge.z)
			if level==1: post(corner-Vector3.UP*.921,.092,2.284,TRIM,wood)
			post(corner-Vector3.UP*.421,.114,.104,IRON,"steel")
			beam(corner-Vector3.UP*.576,corner+Vector3(0,.071,end*.542),.113,.113,TRIM,wood)
			beam(edge,peak,.151,.117,TRIM,wood)
			beam(edge+Vector3.UP*.062,peak+Vector3.UP*.062,.059,.139,"c08440",wood)
		box(Vector3(0,eave+.027,s*.97),Vector3(3.147,.169,.151),BEAM,wood)
		box(Vector3(s*1.644,eave-.024,0),Vector3(.158,.139,3.319),BEAM,wood)
		for k in 8:
			var z:float=(k-3.5)*.406
			var rot:=Vector3(0,0,-s*.321)
			var panel:=Vector3(s*.856,eave+.345,z)
			var tone:String=["325256","406166","384e4e","3f5b59"][k%4]
			if k in [1,6]: tone="a75e31"
			box(panel,Vector3(1.812,.07,.407),tone,"steel",rot)
			box(panel+Vector3(0,.062,.197),Vector3(1.84,.062,.051),IRON,"steel",rot)
	# A raised signal pennon distinguishes the tall lookout from ground sheds.
	bar(Vector3(0,ridge+.081,-1.72),Vector3(0,ridge+.081,1.72),.102,IRON,"steel")
	var apex:=Vector3(0,ridge+.962,-.807)
	post(apex-Vector3.UP*.437,.042,1.103,IRON,"steel")
	post(apex+Vector3.UP*.148,.072,.097,BRASS,"steel")
	for i in 3:
		var mid:=apex+Vector3(.170+i*.331,-.141-i*.041,.027*sin(i*PI*.5))
		box(mid,Vector3(.345,.342-.078*i,.034),LIME if i==1 else "a44827",wood,Vector3(0,.079*(i-1),-.12))

func _watch_details(level:int,lantern:bool):
	_lookout_roof(level)
	for s in [-1,1]:
		for t in [-1,1]:
			var foot:=Vector3(1.256*s,.094,1.256*t)
			box(foot,Vector3(.503,.442,.492),"736a5a")
			post(foot+Vector3.UP*.246,.159,.119,IRON,"steel")
			post(Vector3(1.196*s,1.093,1.196*t),.148,.163,IRON,"steel")
		for h in ([3.228,5.907] if level==2 else [3.228]):
			box(Vector3(0,h,s*1.181),Vector3(2.652,.154,.161),"304547",wood)
			box(Vector3(s*1.181,h,0),Vector3(.161,.154,2.652),"304547",wood)
			box(Vector3(s*1.143,h+.856,0),Vector3(.172,.092,2.548),"b07d3f",wood)
			box(Vector3(s*.847,h+.856,1.12),Vector3(.806,.092,.166),"b07d3f",wood)
			beam(Vector3(s*.957,h-.836,1.047),Vector3(s*1.254,h-.077,1.047),.136,.141,TRIM,wood)
			for t in [-1,1]:
				box(Vector3(1.11*t,h+.419,s*1.184),Vector3(.089,.912,.127),BEAM,wood)
				for k in [0,.689]: ball(Vector3(t*1.11,h+.109+k,s*1.259),Vector3.ONE*.074,BRASS,"steel")
	# The small service lamp built into the tower is independent of the
	# larger, suspended night lantern and its outward-facing light source.
	if not lantern: return
	var y:=7.813 if level==2 else 5.613
	var top:=Vector3(1.092,y,1.071)
	post(Vector3(1.092,y-1.189,1.071),.083,2.507,BEAM,wood)
	bar(top-Vector3.RIGHT*.161,top+Vector3.RIGHT*1.368,.097,IRON,"steel")
	beam(top-Vector3.UP*.777,top+Vector3.RIGHT*.748,.089,.092,BRASS,"steel")
	for i in 4: post(top-Vector3.UP*(.108+.055*i),.11,.042,BRASS,"steel")
	beacon=_hinge("Beacon",top+Vector3.RIGHT*1.144)
	var lamp:=Geometry.new(beacon,materials,102)
	lamp.post(Vector3.DOWN*.156,.036,.34,IRON,"steel")
	lamp.post(Vector3.DOWN*.394,.396,.27,"884322","steel","cone")
	lamp.post(Vector3.DOWN*.799,.228,.627,"ffce65","glow")
	for h in [-.525,-1.116]:
		lamp.post(Vector3.UP*h,.307,.083,BRASS,"steel")
	for i in 6:
		var a:=i*TAU/6.
		lamp.post(Vector3(.249*sin(a),-.81,.249*cos(a)),.023,.641,IRON,"steel")
	lamp.ball(Vector3.DOWN*1.169,Vector3.ONE*.144,IRON,"steel")
	lamp.flush()
	light(top+Vector3(1.144,-.899,0),4.3,11.73,Color("ffc56c"))
	lamp_points.back().attenuation=.861

func _camp_details(level:int,headquarters:bool):
	if level==1:
		# Protect the rolled edges and bring the canvas down to the soil.
		for s in [-1,1]:
			box(Vector3(s*2.098,.131,-.464),Vector3(.158,.428,3.825),"6e523b",cloth)
			for k in 6:
				bar(Vector3(s*2.091,.366,-2.337+.73*k),Vector3(s*2.23,-.047,-2.337+.73*k),.043,BEAM,wood)
			box(Vector3(s*.503,.062,1.644),Vector3(.99,.106,.66),pick(TIMBER),wood)
			box(Vector3(s*.447,.051,2.104),Vector3(.886,.095,.23),pick(TIMBER),wood)
		box(Vector3(0,.122,1.443),Vector3(1.194,.024,.955),PAINT[facade],cloth)
		for edge in [-.512,.512]: box(Vector3(edge,.136,1.443),Vector3(.059,.012,.934),LIME,cloth)
		if headquarters:
			# The cloth itself is animated by the existing atmosphere system.
			post(Vector3(0,2.567,-1.236),.051,5.451,BEAM,wood)
			post(Vector3(0,5.341,-1.236),.084,.119,BRASS,"steel")
			pennants.append(Vector3(0,5.204,-1.236))
	if not headquarters:
		# Additional shelters have laundry and a barrel instead of the
		# unique hearth. They do not spawn another set of weather effects.
		barrel(Vector3(2.083,.0,1.698))
		for s in [-1,1]: post(Vector3(s*.824,1.018,-2.744),.036,2.181,BEAM,wood)
		bar(Vector3(-.848,1.963,-2.744),Vector3(.848,1.963,-2.744),.016,LIME)
		for i in 3:
			box(Vector3((i-1)*.473,1.669,-2.74),Vector3(.393,.614,.027),LIME if i!=1 else PAINT[facade],cloth,Vector3(.094,0,.026*i))
	else:
		# A broken circle of split stone and coals grounds the fire basket.
		for i in 18:
			var a:=i*TAU/18.
			var p:=Vector3(1.86+sin(a)*.842,.023,2.10+cos(a)*.77)
			ball(p,Vector3(rand(.111,.212),rand(.124,.175),.137),pick(["544439","796653","5b5545"]))
		for i in 5:
			var p:=Vector3(-.751+i*.299,.024,2.66+rand(-.061,.061))
			box(p,Vector3(.272,.127,.391),"84745b","matte",Vector3(.024,rand(-.081,.067),-.026))

func _wood_chips():
	for i in 41:
		var angle:=i*2.4
		var d:=rand(.345,.791)
		box(Vector3(-1.63+sin(angle)*d,.053,1.72+cos(angle)*d*.72),Vector3(.053,.038,rand(.058,.171)),pick(["b19156","cba066","eed095"]),wood,Vector3(.179,i*2.11,-.227))
	# Three split sections stand against the chopping block, leaving room
	# for the worker and the two moving halves in front.
	for i in 3:
		box(Vector3(-2.123,.203,1.467+i*.208),Vector3(.196,.393,.168),"be8856",wood,Vector3(0,.185,-.239))

func _gardening(simple:bool):
	# A bean frame holds individual tomato vines. It leaves the path between
	# the two growing beds clear and does not masquerade as harvestable stock.
	var center:=0. if simple else -1.134
	for i in 3:
		var x:=1.066+i*.554
		for s in [-1,1]:
			var start:=Vector3(x,.23,center+s*.683)
			var top:=Vector3(x,1.399,center)
			bar(start,top,.026,"996b42",wood)
			var span:=Vector3.RIGHT*.55
			if i==2: continue
			for j in 3:
				var p:=start.lerp(top,.22+j*.241)
				bar(p,p+span,.012,LIME,cloth)
	bar(Vector3(.941,1.38,center),Vector3(2.303,1.38,center),.041,"866041",wood)
	for s in [-1,1]:
		var signpost:=Vector3(s*.854,.354,.856 if simple else 1.517)
		post(signpost,.031,.759,BEAM,wood)
		box(signpost+Vector3.UP*.211,Vector3(.403,.201,.066),LIME,wood)
		ball(signpost+Vector3(0,.203,.045),Vector3(.131,.121,.043),"6d893b" if s<0 else "ac4821")
		for k in 5:
			ball(Vector3(s*.551,.034,.316*k-.336),Vector3(.106,.133,.154),"837763")
	if simple:
		# Potting bench with a shaded seed tray at the back of the first plot.
		for s in [-1,1]:
			post(Vector3(-1.644+s*.761,.737,-1.883),.062,1.69,TRIM,wood)
			box(Vector3(-1.644+s*.761,.248,-1.562),Vector3(.126,.671,.682),BEAM,wood)
		box(Vector3(-1.644,.642,-1.566),Vector3(1.82,.114,.801),"946140",wood)
		for j in 6:
			box(Vector3(-2.471+j*.329,1.442,-1.557),Vector3(.323,.057,1.092),PAINT[facade] if j%3 else LIME,cloth,Vector3(.24,0,0))
		bar(Vector3(-2.551,1.554,-1.969),Vector3(-.727,1.554,-1.969),.064,TRIM,wood)
		for j in 4:
			var pos:=Vector3(-2.209+j*.334,.829,-1.611)
			post(pos,.127,.258,"8d4a2d")
			post(pos+Vector3.UP*.091,.147,.05,"bc6f43")
			post(pos+Vector3.UP*.133,.116,.018,"4f3427")
			for s in [-1,1]:
				ball(pos+Vector3(s*.061,.213,0),Vector3(.158,.059,.127),"768942","leaves",Vector3(0,0,s*.619))
		barrel(Vector3(-2.16,-.058,1.364))
	else:
		for i in 3:
			var p:=Vector3(-2.257+i*.579,.566,-2.047)
			for j in 6:
				var vine:=Vector3(.108*sin(j*.92),j*.136,.063*cos(j*.92))
				ball(p+vine,Vector3(.174,.089,.129),pick(["7e8e44","4e662c","668337"]),"leaves",Vector3(0,j*.55,.411))

func _trade_details(kind:String,level:int):
	# A continuous, low shelter plinth bridges procedural ground variations.
	for x in [-2.276,2.276]:
		box(Vector3(x,-.036,0),Vector3(.301,.261,3.756),BEAM,wood)
	for z in [-1.824,1.824]:
		box(Vector3(0,-.041,z),Vector3(4.847,.254,.229),BEAM,wood)
	for s in [-1,1]:
		for t in [-1,1]:
			var p:=Vector3(s*2.19,0,t*1.58)
			post(p+Vector3.UP*.291,.167,.179,IRON,"steel")
			post(p+Vector3.UP*2.271,.127,.099,BRASS,"steel")
			beam(p+Vector3.UP*1.945,p+Vector3(0,2.594,-t*.639),.101,.113,BEAM,wood)
		if kind not in ["salvage","foundry"] or (kind=="foundry" and s==1):
			box(Vector3(s*2.491,2.594,0),Vector3(.139,.15,4.059),BEAM,wood)
			bar(Vector3(s*2.532,2.637,-2.01),Vector3(s*2.532,2.637,2.01),.059,IRON,"steel")
			for i in 3:
				beam(Vector3(s*2.518,2.599,-1.483+i*1.481),Vector3(0,3.261,-1.483+i*1.481),.088,.092,BEAM,wood)
			if level==2:
				bar(Vector3(s*2.483,2.524,-1.828),Vector3(s*2.438,.249,-1.828),.053,IRON,"steel")
				bar(Vector3(s*2.438,.249,-1.828),Vector3(s*2.634,.128,-1.931),.059,IRON,"steel")
	if kind not in ["salvage","foundry"]:
		bar(Vector3(0,3.279,-2.07),Vector3(0,3.279,2.07),.077,IRON,"steel")
	if kind in ["kitchen","fishery","mill","clinic"]:
		_market_front(kind,level)
	if kind=="kitchen":
		for j in 3:
			var pos:=Vector3(.982+j*.39,.347,-.88)
			post(pos,.121,.437,"59705d","glass")
			post(pos+Vector3.UP*.238,.122,.041,BRASS,"steel")
		_bench(Vector3(1.141,.135,-1.281))
	elif kind=="clinic":
		_bench(Vector3(-.919,.113,-1.102))
		for s in [-1,1]:
			box(Vector3(s*2.263,1.209,0),Vector3(.089,.89,.898),LIME,cloth)
			box(Vector3(s*2.316,1.207,0),Vector3(.048,.614,.146),"a13529")
			box(Vector3(s*2.316,1.207,0),Vector3(.045,.146,.614),"a13529")
	elif kind=="fishery":
		for s in [-1,1]:
			bar(Vector3(1.77,.328,s*1.381),Vector3(1.77,2.079,s*1.381),.043,BEAM,wood)
		bar(Vector3(1.77,2.079,-1.381),Vector3(1.77,2.079,1.381),.039,BEAM,wood)
		for i in 8:
			var pos:=Vector3(1.77,1.613,(i-3.5)*.291)
			bar(pos,pos+Vector3.UP*.482,.011,LIME,cloth)
			ball(pos,Vector3(.098,.421,.139),pick(["8c9284","878f83","617472"]),"steel")
			post(pos+Vector3.UP*.164,.131,.15,"7b8a80","steel","cone")
	elif kind=="foundry":
		# Iron hoops follow the outer brick face. Leave the hot opening clear.
		for h in [1.73,2.47]:
			for i in 12:
				var a:=TAU*i/12.
				var b:=TAU*(i+1)/12.
				beam(Vector3(-.62+sin(a)*1.21,h,-.21+cos(a)*1.21),Vector3(-.62+sin(b)*1.21,h,-.21+cos(b)*1.21),.066,.093,IRON,"steel")
		post(Vector3(-.62,4.532,-.21),.617,.078,IRON,"steel")
	elif kind=="salvage":
		for k in 4:
			var start:=Vector3(-1.639+.392*k,3.521,.101)
			beam(start,start+Vector3(.092,.183,0),.074,.042,IRON,"steel")
	elif kind=="mill":
		for i in 6:
			box(Vector3(-1.961+i*.334,1.779,-1.534),Vector3(.154,.431,.073),pick(TIMBER),wood)
		box(Vector3(-1.157,1.719,-1.603),Vector3(2.19,.086,.099),BEAM,wood)

func _market_front(kind:String,level:int):
	# All woodwork, fittings and stock use the existing material batches.
	# A waist-high wall leaves the pier open and the front clear for staff.
	var dye:String={"kitchen":"9e4930","mill":"365961","fishery":"276965","clinic":"546c60"}[kind]
	if level==1:
		for side in [-1,1]:
			if side<0 and kind=="fishery": continue
			for j in 4:
				box(Vector3(side*2.186,.235+.215*j,0),Vector3(.119,.209,3.073),dye if j!=2 else TRIM,wood)
			box(Vector3(side*2.186,1.016,0),Vector3(.215,.096,3.277),CEDAR[0],wood)
			for n in [-1,0,1]:
				box(Vector3(side*2.26,.545,1.392*n),Vector3(.085,.872,.115),BEAM,wood)
	for j in 5:
		box(Vector3(0,.248+j*.235,-1.59),Vector3(4.217,.224,.141),dye if j%3 else TRIM,wood)
	box(Vector3(0,1.346,-1.57),Vector3(4.44,.107,.342),CEDAR[0],wood)
	for side in [-1,1]:
		var post_top:=Vector3(2.19*side,2.526,1.58)
		beam(post_top,Vector3(2.19*side,2.526,2.074),.136,.129,TRIM,wood)
		beam(post_top+Vector3.DOWN*.344,Vector3(2.19*side,2.526,1.976),.076,.071,CEDAR[0],wood)
		box(Vector3(2.19*side,2.522,2.032),Vector3(.16,.208,.061),BRASS,"steel")
		beam(Vector3(side*.637,2.754,2.),Vector3(side*2.092,2.535,2.),.215,.096,dye,wood)
		beam(Vector3(side*.611,2.696,2.052),Vector3(side*2.088,2.474,2.052),.038,.018,LIME,wood)
		box(Vector3(side*.66,2.824,2.),Vector3(.086,.524,.096),TRIM,wood)
		for j in 3:
			box(Vector3(side*(1.064+j*.315),2.72-j*.047,2.055),Vector3(.102,.102,.018),LIME,"steel",Vector3(0,0,.785))
	if kind!="clinic": _enamel_sign(kind,dye)
	else:
		# Hang the clinic's existing white cross on a deep cedar frame.
		for s in [-1,1]:
			box(Vector3(.587*s,1.97,1.632),Vector3(.073,1.206,.087),dye,wood)
			box(Vector3(0,1.97+.584*s,1.632),Vector3(1.146,.068,.087),dye,wood)
	match kind:
		"kitchen":
			# Covered serving hatch with produce, baked loaves and glazed dishes.
			for side in [-1,1]:
				var c:=Vector3(1.454*side,0,1.634)
				for n in 5:
					box(c+Vector3.UP*(.217+.168*n),Vector3(1.309,.157,.572),dye if n%3 else TRIM,wood)
				for edge in [-1,1]:
					box(c+Vector3(edge*.569,.529,.299),Vector3(.084,.841,.078),BEAM,wood)
				box(c+Vector3.UP,Vector3(1.394,.131,.754),CEDAR[0],wood)
				if side>0:
					for j in 5:
						post(c+Vector3(.351,1.113+.067*j,0),.192,.071,LIME if j%2 else "38716c","steel")
					for j in 3:
						var loaf:=c+Vector3(-.413+j*.207,1.142,0)
						ball(loaf,Vector3(.241,.208,.611),"cb823d","matte",Vector3(0,.132,0))
						for k in [-1,0,1]:
							box(loaf+Vector3(.016*k,.097,.117*k),Vector3(.132,.017,.024),"fbd286",wood,Vector3(0,-.418,0))
				else:
					for j in 4:
						box(c+Vector3(0,1.1+j*.069,.262),Vector3(1.101,.054,.044),CEDAR[0],wood)
					for j in 10:
						var p:=c+Vector3(-.448+.226*(j%5),1.308+.093*(j/5),.107-.184*(j/5))
						ball(p,Vector3(.249,.219,.226),["dd582e","8ca23e","e9951e"][j%3])
						ball(p+Vector3.UP*.101,Vector3(.114,.049,.081),"447545")
			for j in 5:
				var jar:=Vector3(-1.828+.322*j,1.596,-1.54)
				post(jar,.127,.376,"a94a28" if j%2 else "648644","glass")
				post(jar+Vector3.UP*.193,.131,.059,BRASS,"steel")
				box(jar+Vector3.BACK*.123,Vector3(.151,.132,.013),LIME,wood)
		"mill":
			# Workbench drawers and a paint-worn machine bed. Keep the
			# flywheel plane and the automatic drive mounting unobstructed.
			for side in [-1,1]:
				for j in 3:
					var drawer:=Vector3(side*1.215,.264+j*.203,1.211)
					box(drawer,Vector3(.748,.182,.307),dye,wood)
					box(drawer+Vector3.BACK*.158,Vector3(.256,.052,.059),BRASS,"steel")
				box(Vector3(side*.73,1.295,.991),Vector3(.336,.549,.556),dye,"steel")
				for k in 3:
					box(Vector3(side*.739,1.217+k*.095,1.275),Vector3(.228,.047,.049),IRON,"steel")
			for n in 6:
				var center:=Vector3(1.383,1.056+.099*n,.958)
				post(center,.233,.097,IRON if n%2 else BRASS,"steel")
				post(center+Vector3.UP*.063,.104,.052,"252427","steel")
			box(Vector3(-1.326,1.161,.94),Vector3(.535,.313,.418),"a74a2b","steel")
			bar(Vector3(-1.582,1.307,.943),Vector3(-1.071,1.307,.943),.04,BRASS,"steel")
		"fishery":
			for i in 5:
				var rope:=Vector3(-1.637+i*.469,1.485,-1.566)
				bar(rope-Vector3.BACK*.066,rope+Vector3.BACK*.077,.144,"d15031" if i%2 else LIME,"steel")
				bar(rope-Vector3.BACK*.11,rope+Vector3.BACK*.11,.045,TRIM,wood)

func _enamel_sign(kind:String,dye:String):
	# Common salvaged brass rim, raised trade marks cut from sheet metal.
	var p:=Vector3(0,2.697,2.062)
	box(p+Vector3.FORWARD*.101,Vector3(1.411,.204,.134),BEAM,wood)
	bar(p-Vector3.BACK*.121,p,.636,TRIM,wood)
	bar(p,p+Vector3.BACK*.048,.61,"e1ac58","steel")
	bar(p+Vector3.BACK*.046,p+Vector3.BACK*.079,.553,dye,"steel")
	p.z+=.093
	var ivory:="ffe8ae"
	match kind:
		"kitchen":
			box(p+Vector3.DOWN*.031,Vector3(.776,.07,.043),ivory,"steel")
			for j in 5:
				box(p+Vector3.DOWN*(.078+.047*j),Vector3(.631-.064*j,.056,.043),ivory,"steel")
			box(p+Vector3.DOWN*.312,Vector3(.361,.041,.046),ivory,"steel")
			for j in [-1,0,1]:
				var wisp:=p+Vector3(.153*j,.062,0)
				beam(wisp,wisp+Vector3(-.038,.128,0),.062,.046,ivory,"steel")
				beam(wisp+Vector3(-.038,.113,0),wisp+Vector3(.033,.261-.047*absf(j),0),.062,.046,ivory,"steel")
		"mill":
			for j in 10:
				var angle:=j*TAU/10.
				box(p+.338*Vector3(cos(angle),sin(angle),0),Vector3(.148,.107,.038),ivory,"steel",Vector3(0,0,angle))
			bar(p,p+Vector3.BACK*.034,.318,ivory,"steel")
			bar(p+Vector3.BACK*.034,p+Vector3.BACK*.053,.177,dye,"steel")
			bar(p+Vector3.BACK*.054,p+Vector3.BACK*.073,.081,BRASS,"steel")
		"fishery":
			ball(p+Vector3.RIGHT*.064,Vector3(.661,.366,.098),ivory,"steel")
			for side in [-1,1]:
				beam(p-Vector3.RIGHT*.202,p+Vector3(-.36,.135*side,0),.108,.039,ivory,"steel")
			bar(p+Vector3(.242,.036,.021),p+Vector3(.242,.036,.077),.041,dye,"steel")

func _motor(kind:String):
	# A readable flywheel, piston and enamel housing belong entirely to the
	# existing footprint. No animation for paused or stalled production.
	var base:=Vector3(1.812,.112,1.823)
	if kind=="garden": base=Vector3(1.652,.066,-1.759)
	elif kind=="depot": base=Vector3(-1.672,.102,-1.517)
	elif kind=="lumber": base=Vector3(.067,.057,1.797)
	elif kind=="fishery": base=Vector3(-.64,.124,1.465)
	elif kind in ["foundry","salvage"]: base=Vector3(-1.377,.129,1.608)
	elif kind in ["arsenal","mill","clinic"]: base=Vector3(-1.542,.137,1.61)
	elif kind=="smith": base=Vector3(1.728,.047,-1.293)
	var old:=pivot
	at(base,PI if base.z<0. else 0.)
	box(Vector3(0,.057,0),Vector3(1.242,.288,.695),IRON,"steel")
	box(Vector3(0,.456,-.068),Vector3(1.101,.698,.462),"427977","steel")
	box(Vector3(-.29,.95,-.121),Vector3(.459,.398,.401),"49635f","steel")
	post(Vector3(-.291,.917,.059),.107,.604,IRON,"steel")
	for i in 6:
		box(Vector3(.321,.316+i*.088,.174),Vector3(.361,.041,.067),IRON,"steel")
	for i in [-1,1]: post(Vector3(.507*i,.211,.279),.042,.037,BRASS,"steel")
	bar(Vector3(.291,.876,-.112),Vector3(.291,1.287,-.112),.047,IRON,"steel")
	post(Vector3(.291,1.277,-.112),.127,.086,BRASS,"steel")
	indicator=_hinge("Machine indicator",Vector3(.291,1.404,-.112))
	var pilot:=Geometry.new(indicator,materials,39)
	pilot.post(Vector3.ZERO,.099,.176,"73ffe4","glow")
	pilot.flush()
	indicator.hide()
	flywheel=_hinge("Flywheel",Vector3(-.245,.581,.232))
	piston=_hinge("Piston",Vector3(-.29,1.171,.053))
	if base.z<0.:
		flywheel.rotation.y=PI
		piston.rotation.y=PI
	var wheel:=Geometry.new(flywheel,materials,37)
	for i in 14:
		var a:=TAU*i/14.
		var b:=a+TAU/14.
		var start:=Vector3(sin(a),cos(a),0)*.365
		wheel.bar(start,Vector3(sin(b),cos(b),0)*.365,.044,BRASS,"steel")
		if i%2: wheel.bar(start,Vector3.ZERO,.024,"b99a69","steel")
	wheel.bar(Vector3.ZERO,Vector3.BACK*.105,.086,IRON,"steel")
	wheel.bar(Vector3(.189,0,.008),Vector3(.189,0,.099),.047,BRASS,"steel")
	wheel.flush()
	var crank:=Geometry.new(piston,materials,61)
	crank.post(Vector3.DOWN*.106,.061,.353,BOLT,"steel")
	crank.post(Vector3.ZERO,.124,.141,BRASS,"steel")
	crank.flush()
	pivot=old

func animate_life(time:float,night:float,site:Dictionary):
	if not shutters.is_empty():
		var close:=smoothstep(.26,.65,night)
		for i in shutters.size():
			var side:=1 if i%2 else -1
			shutters[i].rotation.y=-side*lerpf(.11,PI,close)
		if front_door: front_door.rotation.y=lerpf(1.27,.015,close)
	if beacon:
		beacon.rotation.z=.034*sin(time*1.84)+.018*sin(time*.78)
	if flywheel or dish_mount or indicator:
		var running:bool=site.get("status","In Betrieb")=="In Betrieb"
		if flywheel: running=site.get("running",running)
		if indicator: indicator.visible=running
		if not running: return
		if flywheel:
			var cycle:=time*4.62
			flywheel.rotation.z=cycle
			piston.position.y=flywheel.position.y+.612+.092*cos(cycle)
		if dish_mount: dish_mount.rotation.y=.72*sin(time*.38)+.1*cos(time*.26)
