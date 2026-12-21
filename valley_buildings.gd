extends "res://geometry.gd"
## Small, partially collapsed landmarks. The blocked 3x3 cell cache contains
## the interior. Searching from the doorstep peels away only this roof and wall.
const STYLES={
	"school":["SCHULE","b39a78","426168","4b5553"],
	"inn":["GASTHAUS","a58259","673e2e","824636"],
	"sawmill":["SÄGEWERK","80593e","4b372a","684533"],
	"power":["TRAFO 6","767a70","385650","405154"],
	"hall":["RATHAUS","aea18c","42575d","354b53"],
	"clinic":["KLINIK","c3c0ab","637776","594d48"],
	"watch":["WACHE","658083","314752","414440"]
}
var fronts:Dictionary={}
var books:Dictionary={}
var doors:Dictionary={}
var searches:Dictionary={}

func _init(parent:Node3D,library:Dictionary,seed_value:int):
	super(parent,library.duplicate(),seed_value)
	var pane:=ShaderMaterial.new()
	pane.shader=preload("res://valley_glass.gdshader")
	materials["valley_glass"]=pane

func make(cache:Dictionary,y:float):
	var key:String=cache.theme
	var ix:int=cache.id
	var p:=Vector3(cache.pos.x,y,cache.pos.y)
	var palette:Array=STYLES[key]
	var tint:=Color(palette[1])
	var trim:=Color(palette[2])
	var roof:=Color(palette[3])
	var main:=root
	at(p)
	# Damp foundation, partial render and sills; open volume behind the door.
	box(Vector3(0,.034,0),Vector3(3.01,.22,2.95),"48443a")
	for i in 12:
		box(Vector3((i-5.5)*.24,.163,0),Vector3(.229,.055,2.84),Color("7d6248")*rand(.79,1.08),"planks")
	box(Vector3(0,.092,1.55),Vector3(1.33,.16,.35),"726b5e")
	box(Vector3(.04,.04,1.79),Vector3(1.54,.086,.19),"655d52")
	for sign_x in [-1,1]:
		var side:=float(sign_x)
		box(Vector3(side*1.374,1.31,0),Vector3(.138,2.4,2.85),tint*.81)
		box(Vector3(side*1.45,.42,0),Vector3(.078,.39,2.88),trim)
		for edge in [-1,1]:
			box(Vector3(side*1.39,1.41,edge*1.32),Vector3(.18,2.62,.16),trim,"planks")
			_pane(Vector3(side*1.501,1.44,edge*.57),Vector3(0,0,-.4*side),.56)
			box(Vector3(side*1.48,.91,edge*.57),Vector3(.12,.066,.88),"59574a","planks")
			for k in 2:
				box(Vector3(side*1.51,1.22+k*.41,edge*.57),Vector3(.063,.117,1.03),Color("745236")*rand(.7,1.2),"planks",Vector3(rand(-.48,.48),0,0))
		for k in 15:
			var stain:=rand(.17,.61)
			box(Vector3(side*1.446,2.43-stain*.5,rand(-1.3,1.3)),Vector3(.012,stain,rand(.026,.165)),tint*rand(.47,.67))
	box(Vector3(0,1.34,-1.37),Vector3(2.81,2.42,.117),tint*.72)
	_interior(key)
	flush()
	root=Node3D.new()
	main.add_child(root)
	books[ix]=root
	_search_lamp(ix,p)
	box(Vector3(-.25,.924,.24),Vector3(.45,.1,.326),"b29c67")
	for i in [-1,1]:
		box(Vector3(-.25,.924+i*.053,.24),Vector3(.48,.023,.34),trim,"planks")
	box(Vector3(-.25,.989,.24),Vector3(.257,.014,.134),"efc974","glow")
	flush()
	root=Node3D.new()
	main.add_child(root)
	fronts[ix]=root
	# Crooked doorposts, glass panes, chipped plaster, weathered entrance sign.
	for s in [-1,1]:
		box(Vector3(s*.935,1.345,1.35),Vector3(.96,2.421,.125),tint)
		box(Vector3(s*.94,.41,1.432),Vector3(1.02,.37,.075),trim)
		box(Vector3(s*.486,1.18,1.421),Vector3(.093,2.136,.135),trim,"planks")
		_window(s*.951,1.46,trim,s==1 or key=="watch")
		_weathering(float(s),tint,trim)
	box(Vector3(0,2.32,1.35),Vector3(1.02,.444,.133),tint)
	# Set the inn's lettering proud of the gable, clear of the sagging canopy.
	var sign_height:=2.753 if key=="inn" else 2.273
	var frame:=Vector3(0,sign_height,1.53)
	box(frame,Vector3(1.948,.385,.169),trim*.69,"planks")
	box(frame+Vector3.BACK*.093,Vector3(1.859,.301,.021),trim,"planks")
	for s in [-1.,1.]:
		box(frame+Vector3(0,.162*s,.098),Vector3(1.89,.023,.042),"ac9167","planks")
		for v in [-1.,1.]:
			box(frame+Vector3(.88*s,v*.103,.111),Vector3(.033,.033,.027),"ab9468","planks")
	var plate:=Label3D.new()
	plate.text=palette[0]
	plate.font_size=50
	plate.pixel_size=.005
	plate.outline_size=3
	plate.shaded=true
	plate.modulate=Color("f1e2bb")
	plate.position=p+frame+Vector3.BACK*.112
	root.add_child(plate)
	_eaves(key,trim,roof,tint)
	flush()
	root=Node3D.new()
	main.add_child(root)
	doors[ix]=root
	root.position=p+Vector3(-.42,0,1.38)
	at()
	box(Vector3(.42,1.146,0),Vector3(.82,1.914,.091),trim*.69,"planks")
	for h in [.649,1.61]:
		box(Vector3(.42,h,.059),Vector3(.623,.707,.041),trim,"planks")
	ball(Vector3(.723,1.14,.112),Vector3.ONE*.085,"c4a873","steel")
	flush()
	root=main

func _weathering(side:float,tint:Color,trim:Color):
	# A broken edge where the lime wash has peeled away from the brickwork.
	# Keep all of this in the existing facade multimeshes so it lifts away
	# with the wall during a search. Nothing extends into the walkable cells.
	var origin:=Vector3(side*1.382,.606,1.416)
	var widths:=[.78,.57,.53,.27,.12]
	for row in widths.size():
		var width:float=widths[row]*rand(.75,1.11)
		var a:=origin+Vector3(0,row*.086,0)
		box(a-Vector3(side*width*.5,0,0),Vector3(width,.087,.017),"594c3e")
		var x:=0.
		while x<width:
			var length:=minf(width-x,.19 if row%2==0 or x>0. else .095)
			if length<.038: break
			box(a-Vector3(side*(x+.5*length),0,-.013),Vector3(length-.012,.067,.024),pick(["764733","7e5946","9f7158","874633"]))
			x+=length
	# Broken panes. Shards retain flecks of reflected sky at the sill.
	var pane:=Vector3(.951*side,1.461,1.505)
	var hole:=pane+Vector3(-.173*side,rand(.244,.267) if side<0. else -.211,.001)
	var start:=hole+Vector3(-.141,0,0)
	var first:=start
	for i in 9:
		var tilt:=(i+1)*TAU/9.
		var edge:=hole+Vector3(-cos(tilt)*rand(.054,.125),-sin(tilt)*rand(.075,.148),0.)
		if i==8: edge=first
		face(hole,start,edge,"172221")
		if i==2 or i==6:
			face(hole,edge,edge+Vector3((.018 if i==2 else -.009),(-.097 if i==2 else .144),.002),"293e40")
			var corner:=hole.lerp(edge,.68)+Vector3.BACK*.003
			face(corner,start,edge,"859492")
		start=edge
	box(pane+Vector3(0,.498,.017),Vector3(.817,.057,.118),trim*.75,"planks")
	for i in 6:
		var length:=rand(.05,.414)
		box(Vector3(side*rand(1.025,1.4),2.474-.5*length,1.416),Vector3(rand(.018,.049),length,.016),tint*rand(.47,.78))
	# A narrow climbing stem with ragged silhouettes, not a solid green mass.
	var node:=Vector3(1.365*side,.205,1.499)
	for j in (10 if side<0. else 6):
		var end:=node+Vector3(rand(-.051,.039)*side,rand(.159,.247),.005)
		beam(node,end,.026,.032,"4a392a","planks")
		for k in [-1.,1.]:
			var middle:=node+Vector3(k*rand(.047,.094),rand(.046,.176),.039)
			var outer:=middle+Vector3(k*rand(.033,.118),rand(-.085,.06),.033)
			var tip:=middle+Vector3(0,.066,.049)
			var tone:=Color(pick(["504a20","485128","55623b","737339","756033"]))
			face(node,middle-Vector3.UP*.054,outer,tone*.73)
			face(node,outer,tip,tone)
		node=end

func _interior(key:String):
	box(Vector3(0,.835,.26),Vector3(1.625,.119,.66),"806043","planks")
	for side in [-1,1]:
		for z in [.023,.49]:
			box(Vector3(side*.667,.525,z),Vector3(.108,.68,.093),"463729","planks")
	for k in 4:
		var y:=.34+k*.455
		box(Vector3(.61,y,-1.001),Vector3(1.247,.084,.412),"483328","planks")
		for b in 6:
			if (k+b)%5==0: continue
			var x:=.144+b*.185
			if key in ["clinic","inn","power"]:
				post(Vector3(x,y+.164,-.977),.075,.238,pick(["889687","74624b","5c7973","775744"]),"steel")
			else:
				box(Vector3(x,y+.179,-.996),Vector3(.122,rand(.217,.317),.28),pick(["60422a","5b3c2a","716453","49615c"]))
	if key=="school":
		box(Vector3(-.69,1.53,-1.245),Vector3(1.125,.862,.088),"273f39")
		for k in 6:
			box(Vector3(-.714,1.84-k*.123,-1.191),Vector3(rand(.36,.88),.015,.026),"aba48d")
	else:
		box(Vector3(-.66,.541,-.907),Vector3(1.01,.759,.647),"6b4c36","planks")
		for y in [.428,.697]:
			box(Vector3(-.66,y,-.55),Vector3(.899,.213,.071),"866546","planks")
			box(Vector3(-.66,y,-.482),Vector3(.211,.043,.058),"baa684","steel")
	for i in 12:
		box(Vector3(rand(-1.14,1.15),.195+i*.0017,rand(-.68,1.26)),Vector3(.214,.01,.154),pick(["ae9268","7c6e55","cbb691"]),"matte",Vector3(0,rand(-2.,2.),0))

func _pane(center:Vector3,right:Vector3,height:float):
	var up:=Vector3.UP*height
	face(center-right-up,center+right-up,center+right+up,"35474a","valley_glass")
	face(center-right-up,center+right+up,center-right+up,"35474a","valley_glass")

func _window(x:float,h:float,trim:Color,boarded:bool):
	box(Vector3(x,h,1.426),Vector3(.747,1.02,.086),trim,"planks")
	_pane(Vector3(x,h,1.499),Vector3(.312,0,0),.442)
	box(Vector3(x,h,1.511),Vector3(.034,.894,.043),trim,"planks")
	box(Vector3(x,h+.056,1.511),Vector3(.678,.042,.044),trim,"planks")
	box(Vector3(x,h-.496,1.507),Vector3(.802,.072,.227),"77654c","planks")
	if boarded:
		for i in 2:
			var nail:=Vector3(x,h-.182+i*.347,1.57+i*.052)
			var angle:=rand(-.38,.38)
			box(nail,Vector3(.898,.136,.052),Color("795940")*rand(.68,1.2),"planks",Vector3(0,0,angle))
			for s in [-1.,1.]:
				box(nail+Vector3(s*.341*cos(angle),s*.341*sin(angle),.031),Vector3(.036,.036,.022),"33261e","planks")

func _eaves(key:String,trim:Color,roof:Color,tint:Color):
	var rise:=.538 if key in ["sawmill","power","clinic"] else 1.047
	var slope:=atan2(rise,1.62)
	for s in [-1,1]:
		face(Vector3(-1.415,2.495,s*1.355),Vector3(1.415,2.495,s*1.355),Vector3(0,2.51+rise,s*1.355),tint)
		beam(Vector3(s*1.63,2.497,1.595),Vector3(0,2.49+rise,1.595),.12,.145,trim,"planks")
		box(Vector3(s*1.576,2.419,0),Vector3(.154,.122,3.319),"574434","steel")
		bar(Vector3(s*1.54,2.385,-1.186),Vector3(s*1.509,.167,-1.156),.051,"545047","steel")
		for i in 12:
			var z:float=-1.477+i*.271
			var axis:=Vector3(0,0,-s*slope)
			var span:=Vector2(1.725,rise).length()
			if i==4 and s==1 and key!="school": continue
			box(Vector3(s*.804,2.52+rise*.5,z),Vector3(span,.105,.269),roof*rand(.79,1.14),"steel",axis)
			box(Vector3(s*.809,2.58+rise*.5,z+.105),Vector3(span,.052,.044),roof*.88,"steel",axis)
		if rise>.7:
			for j in 3:
				var k:=float(j+1)*.25
				box(Vector3(s*k*1.61,2.582+rise*(1.-k),.016),Vector3(.083,.084,3.243),roof*.89,"steel",Vector3(0,0,-s*slope))
	bar(Vector3(0,2.58+rise,-1.695),Vector3(0,2.58+rise,1.692),.101,roof*.71,"steel")
	# Each landmark can be distinguished from overhead without UI badges.
	if key=="school":
		for s in [-1,1]:
			for z in [-.363,.363]:
				box(Vector3(s*.357,3.87,z),Vector3(.107,1.22,.104),trim,"planks")
		box(Vector3(0,4.399,0),Vector3(.988,.128,.988),trim,"planks")
		post(Vector3(0,4.867,0),.679,.964,"4f625b","steel","cone")
		post(Vector3(0,4.028,0),.188,.38,"84623b","steel","log")
		post(Vector3(0,3.822,0),.263,.08,"9a7649","steel")
		bar(Vector3.UP*5.25,Vector3.UP*5.62,.024,"534031")
	elif key=="clinic":
		for j in 2:
			box(Vector3(0,2.796,1.654),Vector3(.55-.396*j,.159+.396*j,.08),"a93227")
			box(Vector3(.718,2.884,.43),Vector3((1.28-.95*j),.098,.305+.946*j),"af3e31","matte",Vector3(0,0,-slope))
	elif key=="hall":
		var a:=Vector3(0,2.893,1.431)
		bar(a,a+Vector3.BACK*.105,.328,"2d3634","steel")
		bar(a+Vector3.BACK*.106,a+Vector3.BACK*.112,.28,"d7bf8f")
		bar(a+Vector3.BACK*.121,a+Vector3(.183,.112,.121),.019,"3b2e25")
		bar(a+Vector3.BACK*.121,a+Vector3(-.084,-.127,.121),.019,"3b2e25")
	elif key=="watch":
		bar(Vector3(0,2.,-.75),Vector3(0,5.784,-.75),.041,"675645","steel")
		for k in 4:
			box(Vector3(0,5.651-k*.237,-.75),Vector3(1.46-k*.23,.041,.045),"685f58","steel")
	elif key=="inn":
		for s in [-1.,1.]:
			bar(Vector3(s*1.315,1.727,1.566),Vector3(s*1.315,1.977,2.184),.022,"4d4036","steel")
		bar(Vector3(-1.41,1.973,2.185),Vector3(1.41,1.973,2.185),.028,"5e4331","steel")
		for i in 13:
			var x:=(i-6)*.216
			var shade:=Color("b19e75" if i%2 else "8f432f")*rand(.77,1.12)
			for k in 3:
				if i==3 and k==2: continue
				var y:=2.191-k*.092-.046*sin(k*PI*.5)
				box(Vector3(x,y,1.563+k*.25),Vector3(.215,.054,.278),shade,"canvas",Vector3(.474-k*.154,0,0))
			var length:=rand(.034,.144)
			if i!=3: box(Vector3(x,1.987-length*.5,2.209),Vector3(.215,length,.032),shade*.8,"canvas",Vector3(0,0,rand(-.085,.085)))
	elif key=="power":
		for j in 3:
			var p:=Vector3((j-1)*.467,3.024,-.688)
			post(p,.06,1.045,"68604f","steel")
			for k in 4: post(p+Vector3.UP*(.121+k*.108),.124,.069,"988f78")
	else:
		for j in 8:
			var p:=Vector3(-1.31,.285+j*.233,1.56)
			bar(p,p+Vector3.BACK*.231,.118,"67432a","planks")
			bar(p+Vector3.BACK*.222,p+Vector3.BACK*.241,.103,"c49a61","planks")
	if key in ["inn","school","sawmill"]:
		box(Vector3(-.91,3.217,-.883),Vector3(.382,1.79,.402),"7f4f3d")
		for k in 6:
			var brick:=Vector3(-.91,3.11+.148*k,-.883)
			box(brick,Vector3(.388,.025,.411),"4e3931")
			box(brick+Vector3(-.074+(.142 if k%2 else 0.),.079,.204),Vector3(.014,.15,.019),"493630")
			box(brick+Vector3(.194,.079,-.061+(.11 if k%2 else 0.)),Vector3(.016,.15,.015),"493630")
		box(Vector3(-.91,3.951,-.883),Vector3(.428,.083,.446),"a46749")
		box(Vector3(-.91,4.063,-.883),Vector3(.442,.148,.468),"574539")
		box(Vector3(-.91,4.139,-.883),Vector3(.299,.021,.291),"222120")

func _search_lamp(id:int,origin:Vector3):
	# Only the patch of light moves indoors. The guard, hit tests and
	# commands all stay at the simulated location outside the doorway.
	var lamp:=SpotLight3D.new()
	lamp.visible=false
	lamp.shadow_enabled=false
	lamp.light_color=Color("ffe5af")
	lamp.light_specular=0.
	lamp.spot_range=2.6
	lamp.spot_angle=21.
	lamp.spot_angle_attenuation=1.6
	lamp.rotation.x=-PI*.5
	root.add_child(lamp)
	searches[id]={"lamp":lamp,"origin":origin,"step":0}

func _search(id:int,step:int,progress:float):
	var row:Dictionary=searches[id]
	if row.step==step: return
	row.step=step
	var lamp:SpotLight3D=row.lamp
	lamp.visible=step>0
	if not lamp.visible: return
	# Sweep the threshold and floorboards, check the shelves, settle on
	# the document on the desk. A paused or reloaded tick gives the same pose.
	var t:=clampf(progress,0.,1.)
	var x:=sin(t*TAU*1.52)*.87*smoothstep(0.,.24,t)
	var z:=lerpf(1.33,-.77,smoothstep(.04,.67,t))
	var point:=Vector3(x,1.99,z).lerp(Vector3(-.25,1.99,.24),smoothstep(.66,.93,t))
	lamp.position=row.origin+point
	lamp.light_energy=(4.8-2.9*smoothstep(.53,.86,t))*smoothstep(0.,.09,t)*(1.-smoothstep(.95,1.,t))

func update_view(snapshot:Dictionary):
	for id in fronts:
		var cache:Dictionary=snapshot.caches[id]
		var open:=false
		var step:=0
		var progress:=0.
		for member in snapshot.people:
			if member.job=="guard" and member.pos.distance_squared_to(cache.pos)<9.:
				open=true
				var guard:Dictionary=member.get("guard",{})
				if not cache.empty and guard.get("cache",-1)==id and guard.get("search",0)>0 and not guard.get("moving",false):
					step=guard.search
					progress=member.progress
					break
		_search(id,step,progress)
		fronts[id].visible=not open
		books[id].visible=not cache.empty
		doors[id].rotation.y=-1.34 if open or cache.empty else -.07
		doors[id].visible=not open
