extends RefCounted
## Detail pass for the active settlement. Static imports are batched by the
## host site. Local pivots are only used where movement is visible at play zoom.
const Geo=preload("res://geometry.gd")
const GREEN:="355a51"
const OXIDE:="a8452a"
const BRASS:="b8894b"
const IRON:="323e40"
const BIRCH:="e2c697"
var aerial:Node3D
var pulse:Node3D
var stream:Node3D
var wheel:Node3D
var crank:Node3D
var vane:Node3D
var serial:=0
var powered:=false
var working_rotor:=false
var rotor_speed:=1.0
var lift_origin:=0.0

func assemble(model,kind:String,level:int,automated:bool):
	serial=model.facade
	powered=automated
	model.at()
	if kind=="tent":
		if level==1: _canopy(model)
		if model.is_headquarters: _mast(model,level)
	elif kind=="cabin": _dwelling(model,level)
	elif kind=="garden": _irrigation(model,level)
	elif kind=="lumber": _yard(model,level)
	elif kind=="depot": _storefront(model,level)
	elif kind in ["clinic","mill","kitchen","fishery","arsenal","smith","foundry","salvage"]:
		_shed(model,kind,level)
	model.at()

func tick(time:float,night:float,site:Dictionary):
	if aerial:
		var active:bool=site.get("radio_active",false)
		pulse.visible=active
		aerial.rotation.y=.51+(.414 if active else .79)*sin(time*(1.126 if active else .347))
		var strength:=.5+.5*sin(time*(7.93 if active else 1.72))
		pulse.scale=Vector3.ONE*(.64+.467*strength if active else .428+.238*strength)
		stream.visible=active
	if vane:
		vane.rotation.y=.62+sin(time*.61+serial)*.54+.14*sin(time*1.713)
	if wheel:
		if working_rotor:
			var moving:bool=site.get("running",false) if powered else site.get("present",0)>0
			if not powered and site.has("status"): moving=site.status=="In Betrieb"
			if not moving: return
		var phase:=time*rotor_speed+.158*sin(time*.89+serial)
		wheel.rotation.z=phase
		if crank: crank.position.y=lift_origin+.106*sin(phase)

func _mast(model,level:int):
	# A braced salvage mast steps inwards above the ridge, keeping the
	# rotating directional array and every tie point inside the original plot.
	var foot:=Vector3(-2.409,0,.643)
	var mast:=Vector3(-1.879,4.307 if level==1 else 5.579,.643)
	var shoulder:=Vector3(-1.879,2.973 if level==1 else 3.63,.643)
	model.box(foot+Vector3.UP*.073,Vector3(.599,.303,.61),"716553")
	for i in 3:
		var a:=i*TAU/3.
		var b:=(i+1)*TAU/3.
		var end:=foot+Vector3(cos(a),0,sin(a))*.228
		var other:=foot+Vector3(cos(b),0,sin(b))*.228
		var top:=foot+Vector3.UP*2.347+Vector3(cos(a),0,sin(a))*.139
		var top2:=foot+Vector3.UP*2.347+Vector3(cos(b),0,sin(b))*.139
		model.bar(end,top,.049,OXIDE,"steel")
		model.bar(top,shoulder,.053,BIRCH,"steel")
		for n in 4:
			var start:=end.lerp(top,n*.25)
			var to:=other.lerp(top2,(n+1)*.25)
			model.bar(start,to,.023,IRON,"steel")
			model.bar(start,other.lerp(top2,n*.25),.027,BRASS,"steel")
	model.bar(shoulder,mast,.083,IRON,"steel")
	for i in 5:
		model.post(shoulder.lerp(mast,.083+i*.189),.108,.104,OXIDE if i%2 else BIRCH,"steel")
	for s in [-1,1]:
		var pin:=foot+Vector3(-.413,.119,s*1.496)
		model.post(pin,.057,.562,"6e4930",model.wood)
		model.bar(foot+Vector3.UP*2.213,pin+Vector3.UP*.127,.016,"b0976b",model.cloth)
	if level==2:
		# Roof relay and backup box are fitted only to the extended HQ.
		for i in 3:
			var bracket:=foot+Vector3(-.26,.531+i*.342,0)
			model.box(bracket,Vector3(.267,.298,.442),GREEN,"steel")
			for j in 3:
				model.box(bracket+Vector3(-.139,.067*(j-1),0),Vector3(.026,.037,.336),IRON,"steel")
		model.bar(shoulder+Vector3.UP*.45,shoulder+Vector3(-.544,.45,0),.031,BIRCH,"steel")
		model.post(shoulder+Vector3(-.544,.521,0),.026,1.261,IRON,"steel")
	# The top head rotates around a real bearing. All elements share one
	# material and three primitive batches, independent of the number of ribs.
	aerial=model._hinge("Funkantenne",mast)
	var array:=Geo.new(aerial,model.materials,157)
	array.post(Vector3.ZERO,.259,.196,BRASS,"steel")
	array.post(Vector3.UP*.121,.159,.131,"243f42","steel")
	var mid:=Vector3(0,.222,0)
	array.bar(mid+Vector3.FORWARD*.73,mid+Vector3.BACK*.887,.044,OXIDE,"steel")
	for i in (9 if level==2 else 6):
		var z:=lerpf(-.69,.783,i/(8. if level==2 else 5.))
		var w:=.689-.197*z
		var c:=mid+Vector3(0,z*.083,z)
		array.bar(c-Vector3.RIGHT*w,c+Vector3.RIGHT*w,.027,"d7ded1","steel")
		array.box(c,Vector3(.113,.121,.092),IRON,"steel")
		for s in [-1,1]:
			array.bar(c+Vector3.RIGHT*w*s,c+Vector3.RIGHT*(w+.068)*s,.043,OXIDE,"steel")
	for s in [-1,1]:
		var low:=mid+Vector3(s*.843,-.25,-.69)
		var high:=mid+Vector3(s*.843,.325,-.69)
		array.bar(low,high,.03,BRASS,"steel")
		if s==1:
			array.bar(low,low-Vector3.RIGHT*1.686,.023,"bfb7a5","steel")
			array.bar(high,high-Vector3.RIGHT*1.686,.023,"bfb7a5","steel")
	array.post(Vector3.UP*.424,.043,.579,IRON,"steel")
	array.post(Vector3.UP*.69,.131,.086,BRASS,"steel")
	array.flush()
	pulse=model._hinge("Funklicht",mast+Vector3.UP*.821)
	var glow:=Geo.new(pulse,model.materials,59)
	glow.ball(Vector3.ZERO,Vector3(.32,.357,.32),"67ffe5","glow")
	glow.flush()
	_receiver(model,level,foot)

func _receiver(model,level:int,foot:Vector3):
	var center:=Vector3(-1.85,.997,1.982) if level==1 else Vector3(-1.886,1.157,1.702)
	var p:=center+Vector3.BACK*.256
	model.box(center,Vector3(.921,.528,.494),"38565b","steel")
	model.box(p,Vector3(.859,.443,.047),"202625","steel")
	for s in [-1,1]:
		model.box(center+Vector3(s*.447,0,0),Vector3(.052,.576,.541),BRASS,"steel")
		model.post(center+Vector3(s*.307,.317,0),.028,.168,IRON,"steel")
	model.bar(center+Vector3(-.319,.399,0),center+Vector3(.319,.399,0),.035,"8a6041",model.wood)
	for n in 6:
		model.box(p+Vector3(-.364+n*.039,0,.042),Vector3(.018,.317,.036),"83765b","steel")
	for n in 3:
		var d:=p+Vector3(-.051+n*.181,-.103,.026)
		model.bar(d,d+Vector3.BACK*.087,.068,BRASS,"steel")
		model.bar(d+Vector3.BACK*.087,d+Vector3.BACK*.107,.047,IRON,"steel")
	model.box(p+Vector3(.122,.102,.049),Vector3(.471,.14,.04),"f5b444","glow")
	for n in 7: model.box(p+Vector3(-.066+n*.062,.126,.074),Vector3(.012,.068,.017),IRON,"steel")
	var jack:=center+Vector3(-.367,.277,-.14)
	for n in 9:
		var t:=n/9.
		var end:=foot+Vector3.UP*1.566
		var a:=jack.lerp(end,t)+Vector3.DOWN*(sin(t*PI)*.321)
		var b:=jack.lerp(end,t+1./9.)+Vector3.DOWN*(sin((t+1./9.)*PI)*.321)
		model.bar(a,b,.021,IRON,"steel")
	stream=model._hinge("Funkmeldung",center+Vector3(.305,.356,.169))
	var led:=Geo.new(stream,model.materials,39)
	led.post(Vector3.ZERO,.094,.177,"7fffe5","glow")
	led.flush()
	stream.hide()

func _canopy(model):
	# A bowed weather fly stretched over the framed entrance. Its rounded
	# corners, seam cords and valance meet the same curved spar.
	for i in 16:
		var u:=i/8.-1.
		var v:=(i+1)/8.-1.
		var dye:String=model._tent_trim()
		if i in [1,14]: dye="d2ab67"
		elif i in [0,15]: dye="84452b"
		for k in 6:
			var t:=k/6.
			var f:=(k+1)/6.
			var a:=_fly(u,t)
			var b:=_fly(u,f)
			var c:=_fly(v,f)
			var d:=_fly(v,t)
			model._quad(a,b,c,d,dye,model.cloth)
			if i in [0,2,8,14,15]: model.bar(a,b,.013,BIRCH,model.cloth)
			if k==5:
				model.bar(b,c,.032,BIRCH,model.cloth)
				var hem:=Vector3.DOWN*.106
				model._quad(b,c,c+hem,b+hem,dye,model.cloth)
				model.bar(b+hem,c+hem,.016,BIRCH,model.cloth)
			if k==0: model.bar(a,d,.048,"75472d",model.wood)
	for side in [-1,1]:
		var peak:=_fly(side,1.)
		model.post(Vector3(peak.x,peak.y*.45,peak.z),.067,peak.y*1.168,"674529",model.wood)
		model._tie(peak-Vector3.UP*.084,.077)
		model.bar(peak,_fly(side,0.),.041,"593826",model.wood)
		model.post(peak+Vector3.UP*.092,.081,.099,BRASS,"steel")
		model.post(peak+Vector3.DOWN*(peak.y-.197),.089,.451,IRON,"steel")
		model.bar(peak+Vector3.DOWN*.51,_fly(side,.53),.033,"875330",model.wood)
		if side<0:
			model.bar(peak+Vector3.UP*.054,peak+Vector3(-.233,.053,.041),.029,BRASS,"steel")
			model._lantern(peak+Vector3(-.213,-.306,.041))
		# A raised sleeping-bay window with physical twin frames, a waxed
		# fabric blind and leather ties. The fabric follows the bent shoulder.
		for j in 8:
			var start:=.299+j*.05
			var stop:=start+.05
			var lip:=Vector3(side*.081,.034,0)
			var a:Vector3=model._tent_panel(side,.551,start)+lip
			var b:Vector3=model._tent_panel(side,.551,stop)+lip
			var c:Vector3=model._tent_panel(side,.795,stop)+lip
			var d:Vector3=model._tent_panel(side,.795,start)+lip
			var midA:Vector3=a.lerp(d,.54)
			var midB:Vector3=b.lerp(c,.54)
			var width:=((a-d).length()+(b-c).length())*.5
			var angle:=atan2((d.y+c.y)-(a.y+b.y),absf((d.x+c.x)-(a.x+b.x)))
			var pane:Vector3=(a+b+c+d)*.25
			model.box(pane,Vector3(width,.068,.207),"eb9a3e","glass",Vector3(0,0,angle*side))
			model.bar(a,b,.064,"58432c",model.wood)
			model.bar(d,c,.047,BIRCH,model.wood)
			model.bar(midA,midB,.027,"473429",model.wood)
			if j%2==0: model.bar(a,d,.037,"493521",model.wood)
			if j==7: model.bar(b,c,.041,"493521",model.wood)
			var rise:=Vector3(-side*.177,.202,0)
			var over:=Vector3(side*.306,-.048,0)
			var left:=a+over
			var right:=b+over
			model._quad(a+rise,left,right,b+rise,model._tent_trim(),model.cloth)
			model.bar(left,right,.018,BIRCH,model.cloth)
			model.bar(left+Vector3.DOWN*.056,right+Vector3.DOWN*.056,.056,BIRCH,model.cloth)
			if j in [1,6]:
				model.bar(left+Vector3.DOWN*.056,left+Vector3(0,-.056,.081),.068,"744027",model.wood)
				model.bar(a+Vector3.DOWN*.206,left,.019,BRASS,"steel")

func _fly(u:float,t:float)->Vector3:
	var curve:=.37*u*u
	return Vector3(u*lerpf(.851,1.008,t),2.556-.152*t-curve-.101*sin(t*PI)+.028*sin(PI*t)*cos(3.*u*PI),1.427+t*1.009)

func _dwelling(model,level:int):
	# A ridge-mounted weather vane, with the arrow balanced around a pin.
	var mount:=Vector3(0,3.603,-1.02) if level==1 else Vector3(1.61,4.739,-.331)
	if serial==1 and level==1: mount.z=1.036
	model.post(mount+Vector3.UP*.291,.041,.832,IRON,"steel")
	model.post(mount,.167,.224,IRON,"steel","cone")
	for i in [0,1]:
		var arm:=Vector3.RIGHT*.314 if i==0 else Vector3.BACK*.314
		model.bar(mount+Vector3.UP*.324-arm,mount+Vector3.UP*.324+arm,.028,BRASS,"steel")
	vane=model._hinge("Wetterfahne",mount+Vector3.UP*.619)
	var vane_art:=Geo.new(vane,model.materials,321)
	vane_art.box(Vector3.ZERO,Vector3(1.263,.043,.039),BRASS,"steel")
	vane_art.box(Vector3(-.442,.012,0),Vector3(.357,.229,.05),OXIDE,"steel",Vector3(0,0,.104))
	vane_art.box(Vector3(-.583,.0,0),Vector3(.044,.263,.062),BRASS,"steel")
	for s in [-1,1]:
		vane_art.beam(Vector3(.461,s*.133,0),Vector3(.691,0,0),.052,.049,BRASS,"steel")
	vane_art.box(Vector3(0,.026,0),Vector3(.083,.173,.088),BIRCH,"steel")
	vane_art.flush()
	# The starter cottage receives an inset sloping skylight made from
	# salvaged glass. The larger one gains a dormer and a covered log rack.
	if level==1:
		var scuttle:=Vector3(1.176,3.104,-.372)
		var rot:=Vector3(0,0,-.446)
		var frame:=Basis.from_euler(rot)
		model.box(scuttle,Vector3(1.276,.116,1.487),IRON,"steel",rot)
		for s in [-1,1]:
			for t in [-1,1]:
				var c:=scuttle+frame*Vector3(.274*s,.076,.321*t)
				model.box(c,Vector3(.483,.05,.57),"eead5c" if serial!=1 else "81a698","glass",rot)
			model.box(scuttle+frame*Vector3(s*.581,.094,0),Vector3(.067,.093,1.461),BRASS,"steel",rot)
			model.box(scuttle+frame*Vector3(0,.095,s*.685),Vector3(1.216,.099,.062),BRASS,"steel",rot)
		model.box(scuttle+frame*Vector3(0,.077,0),Vector3(.076,.097,1.456),BIRCH,model.wood,rot)
		# A wicker rack for the dry kindling sits opposite the front bench.
		for i in 5:
			var p:=Vector3(-1.628+.185*i,.288,2.411+.059*sin(i*1.561))
			model.bar(p-Vector3.UP*.289,p+Vector3(.066,.293,.051),.089,model.pick(model.TIMBER),model.wood)
			model.post(p+Vector3(.066,.306,.051),.063,.017,BIRCH,model.wood)
		for i in 3:
			model.box(Vector3(-1.217,.090+i*.122,2.568),Vector3(1.035,.089,.057),model.pick(model.TIMBER),model.wood)
		for s in [-1,1]:
			model.box(Vector3(-1.217+s*.446,.173,2.571),Vector3(.079,.467,.078),IRON,"steel")
	else:
		# A small rain catcher is mounted on the reverse slope. Its rails
		# and upper braces follow the angle of the finished roof.
		var rot:=Vector3(-.57,0,0)
		var frame:=Basis.from_euler(rot)
		var center:=Vector3(.772,3.989,-1.625)
		model.box(center,Vector3(2.33,.16,1.596),IRON,"steel",rot)
		for i in 6:
			model.box(center+frame*Vector3((i-2.5)*.371,.104,0),Vector3(.319,.068,1.492),"48635c","steel",rot)
		for d in [-.737,.731]:
			model.box(center+frame*Vector3(0,.139,d),Vector3(2.259,.077,.064),BRASS,"steel",rot)
		for side in [-1,1]:
			var foot:=Vector3(1.109*side,.223,2.706)
			model.box(foot,Vector3(.184,.345,.175),"6a6356")
			model.bar(foot+Vector3.UP*2.347,foot+Vector3(-side*.287,2.174,0),.034,BRASS,"steel")
			model.box(foot+Vector3(0,2.139,.046),Vector3(.153,.177,.054),"af9257","steel")

func _irrigation(model,level:int):
	# The wind rotor drives a separate connecting rod down to the cistern.
	# Its axle is perpendicular to the blade disk, aligned to the yard.
	var pos:=Vector3(1.726,0,-1.572) if level==1 else Vector3(1.603,0,-2.116)
	var height:=1.756 if level==1 else 2.633
	var radius:=.617 if level==1 else .813
	rotor_speed=-1.24-.117*serial
	for side in [-1,1]:
		var base:=pos+Vector3(side*.378,0,0)
		model.beam(base,pos+Vector3(side*.081,height,0),.117,.129,"79512d",model.wood)
		model.box(base+Vector3.UP*.093,Vector3(.277,.341,.242),"696354")
		if level==2:
			model.beam(base+Vector3.UP*1.036,pos+Vector3(-side*.121,height-.171,0),.073,.065,model.BEAM,model.wood)
	var axle:=pos+Vector3.UP*height
	model.bar(axle-Vector3.BACK*.163,axle+Vector3.BACK*.369,.086,IRON,"steel")
	model.box(axle,Vector3(.463,.313,.281),GREEN,"steel")
	wheel=model._hinge("Bewässerungsrad",axle+Vector3.BACK*.316)
	var g:=Geo.new(wheel,model.materials,51)
	for i in 8:
		var a:=i*TAU/8.
		var d:=Vector3(cos(a),sin(a),0)
		var blade:=d*radius*.671
		g.box(d*radius*.329,Vector3(radius*.669,.047,.044),IRON,"steel",Vector3(0,0,a))
		g.box(blade,Vector3(.69*radius,.289*radius,.037),BIRCH if i%2 else "b55c38","steel",Vector3(.19,0,a))
		g.box(d*radius*.972+Vector3.BACK*.024,Vector3(.083*radius,.294*radius,.046),GREEN,"steel",Vector3(.19,0,a))
	g.bar(Vector3.FORWARD*.061,Vector3.BACK*.134,.128,BRASS,"steel")
	g.bar(Vector3.RIGHT*.106,Vector3(.106,0,.181),.037,IRON,"steel")
	g.flush()
	crank=model._hinge("Pumpenstange",axle+Vector3.BACK*.483)
	lift_origin=crank.position.y
	var linkage:=Geo.new(crank,model.materials,87)
	linkage.post(Vector3.DOWN*(height*.362),.025,height*.734,"999985","steel")
	linkage.post(Vector3.DOWN*height*.634,.062,.166,BRASS,"steel")
	linkage.flush()
	model.post(pos+Vector3(0,.32,.484),.106,.833,GREEN,"steel")
	model.post(pos+Vector3(0,.707,.484),.131,.061,BRASS,"steel")
	# The upper garden has no dry floor behind its full row of beds.
	if level==1:
		var tank:=Vector3(2.412,0,-1.572)
		model.post(tank+Vector3.UP*.416,.339,1.012,"416761","steel")
		for y in [.126,.678,.917]: model.post(tank+Vector3.UP*y,.358,.051,BRASS,"steel")
		model.post(tank+Vector3.UP*.951,.29,.118,IRON,"steel","cone")
		model.bar(pos+Vector3(0,.536,.484),tank+Vector3.UP*.536,.047,IRON,"steel")

func _yard(model,level:int):
	# A crooked hoist over the log-end stack. Iron pulleys rotate only
	# while the workstation is manned or its powered drive is active.
	var frame:=Vector3(1.99,0,.762)
	var high:=2.04 if level==1 else 2.523
	model.post(frame+Vector3.UP*(high*.47),.119,high*1.079,"68472b",model.wood)
	model.box(frame+Vector3.UP*.069,Vector3(.358,.361,.32),"655c52")
	model.box(frame+Vector3.UP*high,Vector3(1.734,.15,.168),model.OAK,model.wood)
	model.beam(frame+Vector3.UP*(high-.812),frame+Vector3(.581,high-.116,0),.123,.111,model.BEAM,model.wood)
	for s in [-1,1]:
		model.box(frame+Vector3(.691*s,high,0),Vector3(.081,.182,.201),IRON,"steel")
	var p:=frame+Vector3(.501,high-.229,.132)
	model.bar(p-Vector3.BACK*.072,p+Vector3.BACK*.087,.063,IRON,"steel")
	working_rotor=true
	rotor_speed=1.691
	_spokes(model,p,.28)
	for s in [-1,1]:
		model.bar(p+Vector3(s*.273,0,0),frame+Vector3(.501+s*.171,1.124,.131),.019,"ac8b61",model.cloth)
	model.bar(frame+Vector3(.329,1.124,.131),frame+Vector3(.672,1.124,.131),.069,IRON,"steel")
	if level==2:
		model.box(frame+Vector3(-.088,high+.169,0),Vector3(.676,.249,.322),GREEN,"steel")

func _spokes(model,p:Vector3,r:float):
	wheel=model._hinge("Riemenrad",p)
	var g:=Geo.new(wheel,model.materials,61)
	for i in 12:
		var a:=i*TAU/12.
		var b:=(i+1)*TAU/12.
		var start:=Vector3(cos(a),sin(a),0)*r
		g.bar(start,Vector3(cos(b),sin(b),0)*r,.047,BRASS,"steel")
		if i%2: g.bar(start,Vector3.ZERO,.028,IRON,"steel")
	g.bar(Vector3.FORWARD*.047,Vector3.BACK*.073,.087,OXIDE,"steel")
	g.flush()

func _storefront(model,level:int):
	# A weather-stained loading apron and enamel parcel emblem.
	var y:=2.281 if level==1 else 2.892
	var z:=1.47 if level==1 else 1.509
	if level==1:
		for i in 9:
			var x:=(i-4)*.303
			var color:=BIRCH if i in [0,4,8] else GREEN
			model.box(Vector3(x,1.955,1.905),Vector3(.303,.066,.813),color,model.cloth,Vector3(.198,0,0))
			model.box(Vector3(x,1.82,2.289),Vector3(.303,.129,.036),color,model.cloth)
			model.bar(Vector3(x-.15,1.754,2.289),Vector3(x+.15,1.754,2.289),.021,BRASS,model.cloth)
		model.bar(Vector3(-1.39,1.88,2.306),Vector3(1.39,1.88,2.306),.036,model.BEAM,model.wood)
		for s in [-1,1]:
			model.post(Vector3(s*1.336,.932,2.26),.049,2.042,model.BEAM,model.wood)
			model.bar(Vector3(1.318*s,1.879,2.264),Vector3(1.339*s,2.034,1.55),.038,BRASS,"steel")
	else:
		for s in [-1,1]:
			model.box(Vector3(1.531*s,2.386,1.966),Vector3(.097,.109,.342),BRASS,"steel")
			model.post(Vector3(1.534*s,1.307,2.085),.059,2.285,IRON,"steel")
	var p:=Vector3(0,y,z)
	model.box(p,Vector3(.799,.558,.079),GREEN,"steel")
	model.box(p+Vector3.BACK*.059,Vector3(.447,.363,.066),BIRCH,model.wood)
	model.box(p+Vector3.BACK*.106,Vector3(.061,.368,.034),IRON,"steel")
	model.box(p+Vector3(0,.074,.106),Vector3(.451,.053,.035),IRON,"steel")

func _shed(model,kind:String,level:int):
	# Mechanical extraction on upgraded shops and machine-driven premises.
	# The canvas roofs stay light until an actual structural upgrade.
	if level==1 and not powered: return
	if kind=="salvage":
		for s in [-1,1]:
			model.box(Vector3(s*2.157,1.165,-1.575),Vector3(.28,.413,.264),OXIDE,"steel")
			model.post(Vector3(s*2.13,2.796,-1.582),.082,.223,"ffbc69","glow")
		return
	var root:=Vector3(1.272,2.916,-.659)
	if kind=="smith": root=Vector3(.987,2.394,-.657)
	var casing:=root+Vector3.UP*.445
	model.box(casing,Vector3(.941,1.349,.759),GREEN,"steel")
	model.box(casing+Vector3.UP*.696,Vector3(1.038,.098,.874),IRON,"steel")
	for s in [-1,1]:
		model.box(casing+Vector3(s*.41,.186,.409),Vector3(.052,.873,.057),BRASS,"steel")
		for j in 5:
			model.box(casing+Vector3(.471*s,.389-j*.099,0),Vector3(.071,.061,.581),IRON,"steel",Vector3(0,0,s*.188))
	var center:=casing+Vector3(0,.189,.414)
	model.bar(center-Vector3.BACK*.059,center+Vector3.BACK*.016,.382,IRON,"steel")
	working_rotor=true
	rotor_speed=5.177
	wheel=model._hinge("Abluftgebläse",center+Vector3.BACK*.046)
	var fan:=Geo.new(wheel,model.materials,39)
	for i in 5:
		var a:=i*TAU/5.
		fan.box(Vector3(cos(a),sin(a),0)*.209,Vector3(.297,.104,.041),BRASS,"steel",Vector3(.262,0,a+.169))
	fan.bar(Vector3.ZERO,Vector3.BACK*.063,.116,BIRCH,"steel")
	fan.flush()
