extends "res://colony_architecture.gd"
## One local, batched assembly per site. The owner positions the parent Node3D
## and only replaces it when its quantised construction stage changes.
const HEARTH = Vector3(1.86,.06,2.1)
const LINEN = "e1d3ac"
const TENT = "a4855b"
const OXIDE = "974c31"
const ROPE = "a18a69"
const DARK_GREEN = "28494b"
const OAK = "9c6840"
var produce:MultiMesh
var halves:Array[Node3D]=[]
var is_headquarters:=true
const Life = preload("res://settlement_life.gd")
var living:Life
var ground_contacts:Array[Rect2]=[]

# Apply the same wood material to shared cabin components as to new pieces.
func box(p:Vector3,size:Vector3,tone:Variant,kind:="matte",rot:=Vector3.ZERO):
	if kind=="matte" and tone is String and (tone in TIMBER or tone==BEAM):
		kind=wood
	super.box(p,size,tone,kind,rot)

func make(kind:String,ready:bool,stage:int,level:=2,site:Dictionary={}):
	if materials.has("canvas"): cloth="canvas"
	if materials.has("planks"): wood="planks"
	var serial:=int(site.get("id",0))
	# Previews for later shelters omit the unique camp radio and hearth.
	is_headquarters=serial==0 and site.has("id")
	facade=serial%3
	patched=(serial/3)%2==1
	if ready and kind=="tent" and cloth=="canvas":
		if not materials.has("oiled_linen"):
			var canvas:=ShaderMaterial.new()
			canvas.shader=preload("res://oiled_linen.gdshader")
			canvas.set_shader_parameter("surface",materials.canvas.get_shader_parameter("surface"))
			canvas.set_shader_parameter("grain",materials.matte.get_shader_parameter("grain"))
			materials["oiled_linen"]=canvas
		cloth="oiled_linen"
	if ready and kind=="tower":
		_watch(level)
		_watch_details(level,site.get("lantern",false))
	elif ready and kind=="lab": _laboratory(level)
	elif ready and kind=="smith": _workshop(level)
	elif ready and kind in ["kitchen","clinic","wind","foundry","salvage","mill","arsenal","fishery"]:
		_industry(kind,level)
	elif ready and level==1:
		match kind:
			"tent": _pioneer_tent()
			"garden": _allotment(4,true)
			"cabin": _first_home()
			_: _pioneer(kind)
	elif ready:
		match kind:
			"tent": _expedition()
			"cabin": _home()
			"lumber": _timber_yard()
			"garden": _allotment(4)
			"depot": _store()
	elif kind=="garden":
		_allotment(clampi(stage,0,3),true)
	else:
		_worksite(kind,clampi(stage,0,3))
	at()
	if ready:
		if kind=="lumber": _wood_chips()
		if kind=="tent": _camp_details(level,is_headquarters)
		if kind in ["clinic","mill","kitchen","fishery","foundry","salvage","arsenal"]:
			_trade_details(kind,level)
		if site.get("automated",false):
			_motor(kind)
		living=Life.new()
		living.assemble(self,kind,level,site.get("automated",false))
	if ready and kind=="lumber":
		for side in [-1,1]:
			var block:=Node3D.new()
			root.add_child(block)
			var g=preload("res://geometry.gd").new(block,materials,73)
			g.box(Vector3(side*.064,.135,0),Vector3(.126,.27,.198),"8f5c35",wood)
			g.box(Vector3(side*.064,.274,0),Vector3(.122,.009,.196),"d8a369",wood)
			g.box(Vector3(side*.124,.135,0),Vector3(.018,.28,.194),"543620",wood)
			g.flush()
			block.hide()
			halves.append(block)
	if ready and kind=="garden":
		# Interleave the four raised beds. A partial harvest is visible in
		# every bed. The filled vegetable box is drawn last when nearly full.
		var crop:Array=batches["produce/matte"]
		var ordered:=[]
		for i in 12:
			for bed in (2 if level==1 else 4):
				ordered.append(crop[bed*12+(i*5)%12])
		ordered.append_array(crop.slice(48))
		batches["produce/matte"]=ordered
	if site.has("id"):
		_collect_contacts()
	flush()
	if ready and kind=="garden":
		produce=root.get_node("produce_matte").multimesh

# Cache the actual projected bases while the static assembly is available.
# Upper floors, foliage, cables and crops never darken the ground mask.
func _collect_contacts():
	for key:String in batches:
		var shape:=key.get_slice("/",0)
		if shape not in ["box","tube","log"]: continue
		var radial:=.5 if shape=="box" else 1.
		for part in batches[key]:
			var xf:Transform3D=part[0]
			var c:=xf.origin
			var b:=xf.basis
			var half:Vector3=(b.x.abs()+b.z.abs())*radial+b.y.abs()*.5
			if c.y-half.y>.115 or c.y+half.y<.075: continue
			# Avoid large false shadows from diagonally sloping tent poles.
			if half.y>.45 and maxf(half.x,half.z)>.55 and absf(b.y.normalized().y)<.91: continue
			var span:=Vector2(half.x,half.z)
			if span.length_squared()<.0064: continue
			ground_contacts.append(Rect2(Vector2(c.x,c.z)-span,span*2.))

func set_stock(amount:int,limit:int):
	if produce==null: return
	var fill:=clampf(float(amount)/maxi(1,limit),0.,1.)
	var count:=roundi(fill*produce.instance_count)
	if produce.visible_instance_count!=count:
		produce.visible_instance_count=count

func _vegetable(p:Vector3,size:Vector3,tone:String):
	put("produce",p,size,tone,"matte",Basis.IDENTITY)

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tone,material:String):
	face(a,b,c,tone,material)
	face(a,c,d,tone,material)

func _lantern(p:Vector3):
	post(p,.094,.267,"ffc350","glow")
	for s in [-1,1]:
		post(p+Vector3.UP*.15*s,.133,.05,IRON,"steel")
		post(p+Vector3.RIGHT*.108*s,.013,.29,IRON,"steel")
	post(p+Vector3.UP*.222,.14,.118,"6c422c","steel","cone")
	bar(p+Vector3.UP*.233,p+Vector3.UP*.375,.021,IRON,"steel")

func _sack(p:Vector3):
	var c:String=pick(["ad9469","947851","99825f"])
	ball(p+Vector3.UP*.242,Vector3(.51,.61,.479),c,cloth,Vector3(-.11,.02,.08))
	post(p+Vector3(.021,.512,0),.084,.07,BEAM)
	ball(p+Vector3(.026,.566,0),Vector3(.207,.124,.198),c,cloth)

func _tie(p:Vector3,rad:float):
	for j in 3:
		post(p+Vector3.UP*.024*j,rad,.021,ROPE,cloth)

func _peg(p:Vector3):
	bar(p-Vector3.UP*.21,p+Vector3.UP*.275,.044,"654327")
	post(p+Vector3.UP*.27,.056,.05,"776b5a","steel")
	_tie(p+Vector3.UP*.141,.052)

func _awning(u:float,t:float)->Vector3:
	# A curved canvas visor between the open entrance and two poles.
	return Vector3(u*(.95+.27*t),2.52-.276*t-.112*sin(PI*t)-u*u*.14-.08*sin(PI*u*2.)*sin(t*PI),1.121+t*1.333)

func _canopy(side:float,u:float,t:float)->Vector3:
	var z:=-2.44+3.625*t
	var ridge:=3.785-.216*sin(t*PI)
	var scallop:=pow(sin(PI*t*4.),2.)
	var fold:=sin(t*PI*32.)*.028*sin(PI*u)
	var y:=lerpf(ridge,1.854,u)-.244*sin(PI*u)-.062*scallop*u+fold
	return Vector3(side*2.045*u,y,z)

func _expedition():
	# Tent body is open at the front. Cover and seam lines hug the same sagged profile.
	for side in [-1.,1.]:
		for i in 12:
			var u:=i/12.
			var u1:=(i+1)/12.
			for j in 32:
				var t:=j/32.
				var t1:=(j+1)/32.
				var a:=_canopy(side,u,t)
				var b:=_canopy(side,u,t1)
				var c:=_canopy(side,u1,t1)
				var d:=_canopy(side,u1,t)
				var dye:=Color(["a1653b","b57b42","b6783e","a96d3c"][j/8])
				if i>=10 or i==0: dye=Color(DARK_GREEN)
				elif is_headquarters and j>=8 and j<24: dye=Color(_tent_trim())
				elif j in [0,31]: dye=Color(OXIDE)
				elif j in [7,24]: dye=Color(LINEN)
				if side>0.: _quad(a,b,c,d,dye,cloth)
				else: _quad(d,c,b,a,dye,cloth)
				if i in [0,11] or (i==6 and not is_headquarters):
					bar(a,b,.014,"876944",cloth)
				if j in [0,8,24,31] or (j==16 and not is_headquarters):
					bar(a,d,.024,TRIM,cloth)
				if i==11:
					bar(d,c,.034,ROPE,cloth)
					var drop:=Vector3.DOWN*.166
					_quad(d,c,c+drop,d+drop,"745538",cloth)
		if is_headquarters: _camp_mark(int(side),true)
		for j in 16:
			var x:float=side*1.923
			var z:=-2.35+3.43*j/16.
			var z1:=-2.35+3.43*(j+1)/16.
			var a:=Vector3(x,-.119,z)
			var b:=Vector3(x,-.119,z1)
			var c:=Vector3(side*1.893,1.959,z1)
			var d:=Vector3(side*1.893,1.959,z)
			var tone:=Color("92805d")*(.91+.091*cos(j*.91))
			if side>0.: _quad(a,d,c,b,tone,cloth)
			else: _quad(a,b,c,d,tone,cloth)
			box(Vector3(x,.119,(z+z1)*.5),Vector3(.059,.36,.226),TRIM,cloth)
		# Tack points, rain lines and timber props on both long sides.
		for j in 5:
			var end:=_canopy(side,1.,j*.25)
			var stake:=Vector3(side*2.824,0,end.z-.161)
			_peg(stake)
			bar(end,stake+Vector3.UP*.166,.021,ROPE)
			bar(end-Vector3.UP*.383,end-Vector3.UP*.255,.046,DARK_GREEN,"steel")
			if j%2==0:
				post(Vector3(side*1.988,.829,end.z),.067,2.108,BEAM,wood)
				_tie(end-Vector3.UP*.22,.08)
		# Small amber-lit mosquito screen, canvas rolled up above.
		var old:=pivot
		at(Vector3(0,0,-.685),side*PI/2.)
		box(Vector3(0,1.12,1.958),Vector3(1.298,.768,.058),TRIM,cloth)
		for i in 3:
			box(Vector3((i-1)*.39,1.12,1.99),Vector3(.358,.61,.041),"f3a347","glass")
		for i in 6:
			box(Vector3(0,.841+i*.107,2.028),Vector3(1.193,.014,.025),"594637")
		bar(Vector3(-.718,1.59,1.99),Vector3(.718,1.59,1.99),.098,LINEN,cloth)
		for x in [-.554,.554]:
			bar(Vector3(x-.033,1.59,1.99),Vector3(x+.033,1.59,1.99),.108,BEAM)
		# Canvas transom and the two slim braces below it keep the upgraded
		# bunk windows dry while allowing a wide line of sight from the camp.
		box(Vector3(0,1.741,2.127),Vector3(1.622,.049,.542),_tent_trim(),cloth,Vector3(.229,0,0))
		bar(Vector3(-.821,1.682,2.409),Vector3(.821,1.682,2.409),.031,LINEN,cloth)
		for x in [-.744,.744]:
			bar(Vector3(x,1.204,1.96),Vector3(x,1.679,2.409),.022,BRASS,"steel")
		pivot=old
		# Gables, rear canvas and rolled-open double flap.
		for t in [0.,1.]:
			var z:=1.072 if t==1. else -2.35
			for i in 12:
				var a:=_canopy(side,i/12.,t)
				var b:=_canopy(side,(i+1)/12.,t)
				a.z=z
				b.z=z
				var c:=Vector3(b.x,1.831,z)
				var d:=Vector3(a.x,1.831,z)
				if t==1.:
					# Keep the middle of the opening clear to full head height.
					c.y=1.838+.431*clampf((1.69-absf(c.x))/.76,0.,1.)
					d.y=1.838+.431*clampf((1.69-absf(d.x))/.76,0.,1.)
				if (side>0.)==(t==1.): _quad(d,c,b,a,TENT,cloth)
				else: _quad(d,a,b,c,TENT,cloth)
			if t==0.:
				box(Vector3(side*.952,.87,z),Vector3(1.916,2.1,.051),"897753",cloth)
		var upper:=Vector3(side*.79,2.285,1.076)
		var center:=Vector3(side*1.264,.932,1.149)
		var base:=Vector3(side*.953,-.15,1.125)
		var edge:=Vector3(side*1.921,-.15,1.08)
		var shoulder:=Vector3(side*1.921,1.88,1.08)
		_quad(base,edge,shoulder,center,"a38556",cloth)
		face(center,shoulder,upper,"a38556",cloth)
		for j in 4:
			var offset:=Vector3(side*.073*j,.0,.042+.031*sin(j*1.65))
			var dye:=Color(LINEN)*(.71+.101*j)
			bar(base+offset,center+offset,.058,dye,cloth,"log")
			bar(upper+offset,center+offset,.057,dye,cloth,"log")
		post(center+Vector3(.092*side,0,.052),.176,.118,TRIM,cloth)
		# Entrance canopy posts.
		var tip:=_awning(side,1.)
		post(Vector3(tip.x,.995,tip.z),.062,2.478,TRIM,wood)
		_tie(tip,.073)
		_peg(Vector3(1.102*side,0,2.895))
		bar(tip,Vector3(1.102*side,.17,2.895),.014,ROPE)
		bar(tip+Vector3.UP*.033,tip+Vector3(-side*.288,.033,0),.038,BEAM)
		_lantern(tip+Vector3(-side*.235,-.34,0))
	for j in 6:
		for i in 12:
			var u:=i/6.-1.
			var a:=_awning(u,j/6.)
			var b:=_awning(u,(j+1)/6.)
			var c:=_awning(u+1./6.,(j+1)/6.)
			var d:=_awning(u+1./6.,j/6.)
			_quad(a,b,c,d,OXIDE if i in [0,11] else DARK_GREEN,cloth)
			if i in [0,1,6,11]: bar(a,b,.019,ROPE)
			if j==5:
				bar(b,c,.022,LINEN)
				var down:=Vector3.DOWN*(.106+sin(i*1.4)*.018)
				_quad(b+down,c+down,c,b,"2e4240",cloth)
	# Round enamel badge and high signal pennant.
	var badge:=Vector3(0,2.943,1.123)
	bar(badge,badge+Vector3.BACK*.034,.391,TRIM)
	bar(badge+Vector3.BACK*.034,badge+Vector3.BACK*.06,.349,LINEN,cloth)
	bar(badge+Vector3.BACK*.061,badge+Vector3.BACK*.074,.295,OXIDE,cloth)
	for s in [-1.,1.]:
		beam(badge+Vector3(-.204*s,-.11,.089),badge+Vector3(0,.183,.089),.059,.024,LINEN)
	box(badge+Vector3(0,-.109,.089),Vector3(.073,.156,.019),LINEN)
	bar(Vector3(0,-.137,-2.324),Vector3(0,3.985,-2.324),.092,BEAM)
	bar(Vector3(0,1.477,-.222),Vector3(0,5.854,-.222),.049,BEAM)
	post(Vector3(0,5.864,-.222),.079,.145,BOLT,"steel")
	pennants.append(Vector3(0,5.741,-.222))
	# Short flue above the stove at the rear corner.
	chimney(Vector3(-1.288,2.13,-1.533),1.69)
	_interior()
	_hearth()
	light(Vector3(0,1.414,1.984),2.58,4.52,Color("ffb55d"))
	light(Vector3(0,1.427,-.331),1.59,3.63,Color("ff9c36"))


func _interior():
	# Rough flooring and a field desk with a map and lamp.
	for i in 12:
		box(Vector3((i-5.5)*.303,.047,-.643),Vector3(.289,.167,3.456),pick(TIMBER),wood)
	for i in 6:
		box(Vector3(0,.035,1.207+i*.247),Vector3(1.619,.119,.228),pick(TIMBER),wood)
	box(Vector3(0,.954,-.93),Vector3(2.108,.118,.913),OAK,wood)
	for s in [-1,1]:
		for t in [-1,1]:
			box(Vector3(s*.888,.49,-.93+t*.322),Vector3(.099,.889,.095),BEAM,wood)
	box(Vector3(-.211,1.02,-.938),Vector3(1.096,.014,.683),LINEN,cloth,Vector3(0,.108,0))
	_lantern(Vector3(.666,1.197,-.786))
	for j in 3:
		crate(Vector3(-1.43,.133+.636*(j/2),-.216+.693*(j%2)),.648)
	crate(Vector3(-1.906,.0,1.669),.876)
	crate(Vector3(-2.482,.0,2.283),.739)
	if not is_headquarters: _sack(Vector3(-1.827,.856,1.628))
	_sack(Vector3(-1.749,.0,2.444))
	barrel(Vector3(-2.564,0,1.428))
	barrel(Vector3(1.46,.136,-1.633))
	# Closed rolled bedding, bound with leather.
	for i in 2:
		var p:=Vector3(1.447,.333+i*.376,.242)
		bar(p-Vector3.BACK*.594,p+Vector3.BACK*.592,.197,"73815c",cloth)
		for s in [-1,1]:
			bar(p+Vector3.BACK*(s*.41-.036),p+Vector3.BACK*(s*.41+.036),.209,TRIM,cloth)

func _hearth():
	if not is_headquarters: return
	at(HEARTH)
	for i in 12:
		var a:=i*TAU/12.
		ball(Vector3(sin(a)*.629,.077,cos(a)*.629),Vector3(.376,rand(.264,.421),.356),pick(["544439","70685b","625a46"]), "matte",Vector3(.41,a,.24))
	post(Vector3(0,.08,0),.591,.13,"21201a")
	for i in 7:
		var a:=i*TAU/7.
		var p:=Vector3(sin(a)*.552,.208,cos(a)*.552)
		bar(p,Vector3(0,.51,0),.099,BEAM,wood)
		post(p*.44+Vector3.UP*.174,.125,.253,"ff6a17","glow")
	# Only the original hearth casts dynamic shadows. A soft falloff carries
	# the warm centre across faces, passing workers and the damp campsite.
	light(Vector3(0,1.08,0),4.36,6.25,Color("ff9c40"),true)
	lamp_points.back().merge({"shadow":true,"attenuation":.83})
	at()

func _home():
	# Keep porch and eaves inside the collision footprint.
	at(Vector3(0,0,-.331))
	box(Vector3(0,.14,0),Vector3(5.4,.56,4.35),"736759")
	walls(5.,4.,2.8,.4)
	door(2.1,.4)
	window(1.67,1.96,2.12,.96,.93)
	window(-1.67,1.96,2.12,.96,.93,false)
	for s in [-1,1]:
		var old:=pivot
		pivot.basis=pivot.basis.rotated(Vector3.UP,s*PI/2)
		window(.45,1.93,2.6,1.56,1.03)
		pivot=old
	_upgraded_roof()
	chimney(Vector3(-1.81,3.55,-.77),1.97)
	box(Vector3(0,3.0,2.58),Vector3(2.48,.13,1.18),"635b45","steel",Vector3(.22,0,0))
	for x in [-1.12,1.12]: post(Vector3(x,1.36,3.03),.077,2.9,BEAM,wood)
	barrel(Vector3(-2,0,2.74))
	crate(Vector3(1.95,0,2.85),.68)
	cabin_details(facade==0)
	_renovation()

func _log(p:Vector3,length:float,r:float):
	var a:=p-Vector3.RIGHT*length*.5
	var b:=p+Vector3.RIGHT*length*.5
	bar(a,b,r,pick(["563120","654327","573727","674229"]),wood)
	for s in [-1,1]:
		var x:Vector3=Vector3.RIGHT*s
		var point:=a if s<0 else b
		bar(point,point+x*.014,r*.822,"ce965b",wood)
		bar(point+x*.014,point+x*.019,r*.53,"bd804c",wood)
		bar(point+x*.019,point+x*.022,r*.29,"d5a469",wood)

func _timber_yard():
	post(Vector3(-1.63,.32,1.72),.37,.65,TRIM,wood)
	post(Vector3(-1.63,.651,1.72),.339,.026,"d5a467",wood)
	# Half-open, weathered timber processing shed, with raw and finished stock.
	at(Vector3(-.706,0,-.756))
	for s in [-1,1]:
		for t in [-1,1]:
			var p:=Vector3(1.71*s,0,1.236*t)
			box(p+Vector3.UP*1.206,Vector3(.251,2.652,.251),BEAM,wood)
			box(p+Vector3.UP*.094,Vector3(.429,.418,.421),"706958")
			beam(p+Vector3.UP*1.612,p+Vector3(-s*.732,2.39,0),.136,.135,OAK,wood)
			beam(p+Vector3.UP*1.789,p+Vector3(0,2.399,-t*.633),.139,.148,OAK,wood)
		box(Vector3(0,2.421,s*1.234),Vector3(3.917,.282,.242),TRIM,wood)
	for i in 13:
		box(Vector3((i-6)*.269,1.172,-1.224),Vector3(.24,2.441,.127),pick(TIMBER),wood)
	for i in 6:
		box(Vector3(-1.719,.204+i*.292,0),Vector3(.131,.264,2.406),pick(TIMBER),wood)
	roof(4.327,3.134,3.176,.419,["4d635c","52645d","6c6352","803920"])
	for i in 4:
		var p:=Vector3((i-1.5)*.66,.431,-.013)
		box(p,Vector3(.163,.969,.633),BEAM,wood)
	box(Vector3(0,.911,-.013),Vector3(2.818,.131,.87),OAK,wood)
	_log(Vector3(.122,1.147,0),2.033,.168)
	_lantern(Vector3(.683,2.017,1.29))
	light(Vector3(.68,1.866,1.52),1.98,3.77)
	at(Vector3(1.735,0,-.579),PI/2)
	for j in 3:
		for i in 5-j:
			_log(Vector3(rand(-.149,.124),.196+j*.379,(i-(4-j)*.5)*.43),rand(2.53,3.138),.211)
	for s in [-1,1]:
		for t in [-1,1]:
			post(Vector3(.863*s,.446,t*1.12),.068,1.166,TRIM,wood)
	# Bundled planks sit beside the stump, clear of the splitting animation.
	at(Vector3(-2.611,0,1.485),PI/2.)
	for i in 5:
		for j in [-1,1]:
			box(Vector3(rand(-.081,.08),.068+i*.105,.157*j),Vector3(1.691,.083,.271),pick(TIMBER),wood)
	for x in [-.577,.577]:
		box(Vector3(x,.527,0),Vector3(.089,.035,.631),IRON,"steel")
		for z in [-.312,.312]:
			box(Vector3(x,.256,z),Vector3(.089,.517,.033),IRON,"steel")
	at()
	for i in 26:
		box(Vector3(rand(-1.201,1.161),.038,rand(.781,1.854)),Vector3(rand(.066,.234),.034,.046),"b48a52",wood,Vector3(.05,rand(0,PI),.029))

func _allotment(stage:int,simple:=false):
	# A foot lane between raised beds, with bean supports and a rain barrel.
	primitives["produce"]=primitives.ball
	for s in [-1,1]:
		for j in (1 if simple else 2):
			var p:=Vector3(s*1.62,0,0. if simple else j*1.789-1.134)
			box(p+Vector3.UP*.059,Vector3(1.92,.261,1.528),"513225")
			for k in [-1,1]:
				box(p+Vector3(k*.962,.137,0),Vector3(.082,.325,1.61),OAK,wood)
				box(p+Vector3(0,.137,k*.746),Vector3(1.957,.329,.082),TRIM,wood)
				for m in [-1,1]:
					post(p+Vector3(k*.976,.189,m*.754),.077,.54,BEAM,wood)
			if stage>=1:
				for k in 3:
					box(p+Vector3((k-1)*.551,.219,0),Vector3(.38,.109,1.338),"684128")
			if stage<3: continue
			for i in 12:
				var pos:=p+Vector3((i%3-1)*.551,.258,((i/3)-1.5)*.316)
				pos+=Vector3(rand(-.048,.048),0,rand(-.039,.039))
				var r:=rand(.166,.234) if stage==4 else .099
				if s==1 and j==0:
					bar(pos,pos+Vector3.UP*.886,.017,"798138")
				for k in 5:
					var d:=Vector3(cos(k*2.39),0,sin(k*2.39))
					var h:=r*(k*.674+.222) if s==1 and j==0 else r*(k*.107+.111)
					var w:=d.cross(Vector3.UP)*r*.516
					var a:=pos+Vector3.UP*h
					var mid:=a+d*r*.73+Vector3.UP*r*.521
					var tip:=a+d*r*1.31+Vector3.UP*r*.774
					var col:=Color(pick(["6d8b41","617530","789644","48602e"]))
					_quad(a,mid+w,tip,mid-w,col,"leaves")
				if stage==4:
					if s==1 and j==0:
						_vegetable(pos+Vector3(.07,.613,.063),Vector3.ONE*.138,"b8431f")
					elif s==-1 and j==1:
						_vegetable(pos+Vector3.UP*.111,Vector3(.244,.194,.236),"d48222")
					else: _vegetable(pos+Vector3.UP*.149,Vector3(.263,.241,.251),"89a647")
	if stage==4:
		_gardening(simple)
	if stage<2 or simple: return
	for s in [-1,1]:
		for x in [s*.738,s*2.535]:
			post(Vector3(x,.784,-2.047),.041,1.718,BEAM,wood)
		for y in [.618,.948,1.277,1.493]:
			bar(Vector3(s*.726,y,-2.047),Vector3(s*2.535,y,-2.047),.029,OAK,wood)
		for i in 4:
			var x:float=s*(1.+i*.429)
			post(Vector3(x,.958,-2.048),.011,1.127,ROPE)
	if stage==4:
		barrel(Vector3(-2.057,0,1.897))
		crate(Vector3(2.,0,1.849),.496)
		for i in 3:
			_vegetable(Vector3(1.856+i*.137,.497,1.883),Vector3(.132,.129,.117),"c46c24")
		post(Vector3(-2.698,.729,1.865),.041,1.721,TRIM,wood)
		bar(Vector3(-2.697,1.528,1.86),Vector3(-2.348,1.528,1.864),.044,TRIM,wood)
		_lantern(Vector3(-2.442,1.153,1.864))

func _store():
	# Low corrugated goods depot, deep loading bay and roof-mounted vents.
	at(Vector3(0,0,-.347))
	box(Vector3(0,.053,0),Vector3(4.324,.402,3.432),"6b6354")
	walls(4.13,3.209,2.448,.236,true)
	var old:=pivot
	for s in [-1,1]:
		pivot=old
		pivot.basis=pivot.basis.rotated(Vector3.UP,s*PI/2.)
		window(.021,1.944,2.177,1.766,.673)
	pivot=old
	roof(4.613,3.892,3.25,.289,["445859","3d5354","3d595d","45545a","8d4127"])
	for s in [-1,1]:
		var c:=Vector3(s*.727,1.318,1.731)
		box(c,Vector3(1.426,2.179,.093),BEAM)
		for i in 7:
			box(c+Vector3((i-3)*.199,0,.057),Vector3(.187,2.098,.089),pick(TIMBER),wood)
		beam(c+Vector3(-s*.601,-.807,.128),c+Vector3(s*.631,.839,.128),.121,.069,TRIM,wood)
		for y in [-.94,.937]:
			box(c+Vector3(0,y,.126),Vector3(1.343,.112,.081),IRON,"steel")
		box(c+Vector3(-s*.584,0,.184),Vector3(.076,.302,.062),BOLT,"steel")
		var vent:=Vector3(s*.88,3.062,.279)
		post(vent,.242,.899,IRON,"steel")
		for i in 4: post(vent+Vector3.UP*(.33+i*.063),.269,.032,"6d6f66","steel")
		post(vent+Vector3.UP*.616,.329,.18,RUST,"steel","cone")
		box(Vector3(s*1.53,1.291,1.842),Vector3(.11,2.622,.18),IRON,"steel")
		_lantern(Vector3(s*1.781,2.191,1.883))
	box(Vector3(0,2.648,2.048),Vector3(4.107,.127,1.146),DARK_GREEN,"steel",Vector3(.18,0,0))
	for i in 12:
		box(Vector3((i-5.5)*.32,.128,2.106),Vector3(.304,.249,1.093),pick(TIMBER),wood)
	crate(Vector3(-1.332,.259,2.249),.736)
	crate(Vector3(-2.024,.255,2.207),.506)
	crate(Vector3(-1.342,.977,2.271),.542)
	barrel(Vector3(1.563,.251,2.19))
	light(Vector3(0,2.146,2.378),2.39,4.21)

func _worksite(kind:String,stage:int):
	var w:=1.957 if kind=="depot" else 2.438
	var d:=1.597 if kind=="depot" else (1.916 if kind=="cabin" else 1.53)
	var h:=2.831 if kind=="cabin" else 2.341
	var rise:=1.13 if kind=="cabin" else .669
	for s in [-1,1]:
		box(Vector3(s*w,.12,0),Vector3(.203,.353,2.*d),TRIM,wood)
		box(Vector3(0,.12,s*d),Vector3(2.*w,.353,.197),TRIM,wood)
		for t in [-1,1]:
			var p:=Vector3(s*w,0,t*d)
			box(p+Vector3.UP*.129,Vector3(.459,.421,.453),"7b6f5f")
			post(p+Vector3.UP*.291,.062,.676,OAK,wood)
			if stage>0:
				box(p+Vector3.UP*h*.5,Vector3(.191,h,.186),OAK,wood)
			if stage>1:
				beam(p+Vector3.UP*(h-.941),p+Vector3(-s*.71,h,0),.111,.099,OAK,wood)
		if stage>0:
			box(Vector3(s*w,h,0),Vector3(.187,.207,d*2.),BEAM,wood)
			box(Vector3(0,h,s*d),Vector3(2.*w,.209,.154),BEAM,wood)
		if stage>1:
			for i in 4:
				var z:=d*(2.*i/3.-1.)
				beam(Vector3(s*w,h,z),Vector3(0,h+rise,z),.154,.136,OAK,wood)
				if stage>2 and i%2==0:
					beam(Vector3(.0,h+rise+.09,z),Vector3(s*w,h+.09,z),.121,.948,"654236",wood)
		if stage>2:
			for i in 9:
				box(Vector3(s*w,.246+.5*h*.86,(i-4)*d*.207),Vector3(.137,h*.86,d*.192),pick(TIMBER),wood)
	for j in 6:
		box(Vector3(-1.423+rand(-.036,.036),.083+j*.123,d+.489),Vector3(1.801,.092,.402),OAK,wood)
	crate(Vector3(1.436,.0,d+.469),.698)
	if stage==0: return
	for x in [-.304,.304]:
		bar(Vector3(x,.04,-d+.943),Vector3(x,h+.28,-d+.077),.043,OAK,wood)
	for i in 8:
		var p:=Vector3(0,.229+i*.121*h,-d+.876-i*.103)
		bar(p-Vector3.RIGHT*.322,p+Vector3.RIGHT*.322,.033,BEAM,wood)

# A second skin above the command tent. The short port wing clears the
# rotating aerial. The wider wing shades the bunk window and equipment.
func _camp_cover(side:int,u:float,v:float)->Vector3:
	var ridge:=3.64-.152*sin(PI*v)
	var width:=2.398 if side>0 else lerpf(2.12,1.851,v)
	var height:=2.213 if side>0 else 2.371
	var sag:=sin(PI*v)
	var y:=lerpf(ridge,height-.274*sag,u)-.136*sin(PI*u)
	return Vector3(side*(width-.139*sag)*u,y,-2.564+3.983*v+.061*sin(PI*u)*(1.-2.*v))

func _camp_fly():
	for side in [-1,1]:
		for i in 6:
			for j in 16:
				var a:=_camp_cover(side,i/6.,j/16.)
				var b:=_camp_cover(side,i/6.,(j+1)/16.)
				var c:=_camp_cover(side,(i+1)/6.,(j+1)/16.)
				var d:=_camp_cover(side,(i+1)/6.,j/16.)
				var tint:=_tent_trim()
				if j<4: tint="a66435"
				if j>=12: tint="bd7b3b"
				if j in [0,15]: tint="84422a"
				if i==5: tint=DARK_GREEN
				if side>0: _quad(a,b,c,d,tint,cloth)
				else: _quad(d,c,b,a,tint,cloth)
				if j in [0,4,12]: bar(a,d,.024,LINEN,cloth)
				if j==15: bar(b,c,.026,LINEN,cloth)
				if i==5:
					var hem:=Vector3.DOWN*.123
					if side>0: _quad(d,c,c+hem,d+hem,DARK_GREEN,cloth)
					else: _quad(d+hem,c+hem,c,d,DARK_GREEN,cloth)
					bar(d,c,.032,"786047",cloth)
					bar(d+hem,c+hem,.019,LINEN,cloth)
		_camp_mark(side,false)
		for end in [0.,1.]:
			var tip:=_camp_cover(side,1.,end)
			bar(Vector3(tip.x,-.094,tip.z),tip+Vector3.UP*.113,.058,TRIM,wood)
			_tie(tip-Vector3.UP*.12,.073)
			post(tip+Vector3.UP*.119,.074,.069,BRASS,"steel")
			var front_z:=1.247 if side>0 else 1.363
			var anchor:=Vector3(side*2.731,.164,-2.768 if end==0. else front_z)
			bar(tip,anchor,.018,ROPE,cloth)
			if end==0.: _peg(anchor-Vector3.UP*.164)
	for end in [0.,1.]:
		var ridge:=_camp_cover(1,0.,end)
		bar(_tent_panel(1,0.,end)-Vector3.UP*.161,ridge+Vector3.UP*.085,.056,TRIM,wood)
		post(ridge+Vector3.UP*.095,.079,.084,BRASS,"steel")
	for i in 12:
		bar(_camp_cover(1,0.,i/12.),_camp_cover(1,0.,(i+1)/12.),.049,TRIM,wood)

# The doorway's stitched peak and trunk enlarged on the roof. Split the
# print into short strips so it follows the actual sag on both tent levels.
func _camp_mark(side:int,upgraded:bool):
	for direction:float in [-1.,1.]:
		for i in 5:
			var corners:PackedVector3Array=[]
			for corner:Vector2 in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(1,0)]:
				var t:=(i+corner.x)/5.
				var u:=.191+.373*t+.108*corner.y
				var v:=.5+.181*t*direction
				var p:=_canopy(side,u,v) if upgraded else _camp_cover(side,u,v)
				corners.append(p+Vector3.UP*.025)
			if side*direction>0.: corners.reverse()
			_quad(corners[0],corners[1],corners[2],corners[3],LINEN,cloth)
	var stem:PackedVector3Array=[]
	for point in [Vector2(.463,.472),Vector2(.463,.528),Vector2(.767,.528),Vector2(.767,.472)]:
		var p:=_canopy(side,point.x,point.y) if upgraded else _camp_cover(side,point.x,point.y)
		stem.append(p+Vector3.UP*.025)
	if side<0: stem.reverse()
	_quad(stem[0],stem[1],stem[2],stem[3],LINEN,cloth)

func _pioneer_tent():
	var band:=_tent_trim()
	# The body, gables, rain cover and gathered door flaps share their
	# control points. Tension at ridge, shoulder and hem gives a bell profile.
	for s in [-1,1]:
		for i in 12:
			var u:=i/12.
			var u1:=(i+1)/12.
			for j in 24:
				var p:=_tent_panel(s,u,j/24.)
				var q:=_tent_panel(s,u,(j+1)/24.)
				var r:=_tent_panel(s,u1,(j+1)/24.)
				var t:=_tent_panel(s,u1,j/24.)
				var tone:String=["a07c4e","b4935f","bd985d","ad844e"][j/6]
				if i<3: tone=band
				elif i>=10: tone=DARK_GREEN
				elif j<3 or j>20: tone=OXIDE
				elif patched and j in [6,7,8] and i in [3,4,5]: tone="826548"
				if s>0: _quad(p,q,r,t,tone,cloth)
				else: _quad(t,r,q,p,tone,cloth)
				if (j%6==0 or j==23) and (not is_headquarters or i>=5):
					var shift:=Vector3(.012*s,.012,0)
					bar(p+shift,t+shift,.023,TRIM if j==23 else "947048",cloth)
				if i==10 or (i==3 and not is_headquarters): bar(p,q,.021,LINEN,cloth)
			var front:=_tent_panel(s,u,1.)
			var edge:=_tent_panel(s,u1,1.)
			var lip:=_door_flap(s,u)
			var next:=_door_flap(s,u1)
			# Narrow folds radiate into the belt on each side.
			for k in 4:
				var points:=[]
				for j in [k,k+1]:
					var f:float=j/4.
					var taper:=sin(f*PI)
					var fold:float=(.086 if j%2==1 else -.018)*taper
					points.append(front.lerp(lip,f)+Vector3.BACK*fold)
					points.append(edge.lerp(next,f)+Vector3.BACK*fold)
				var tint:String=["935534","a3693d","bb8449","c8995e"][k]
				if s>0: _quad(points[0],points[2],points[3],points[1],tint,cloth)
				else: _quad(points[0],points[1],points[3],points[2],tint,cloth)
			bar(front,edge,.039,TRIM,wood)
			bar(lip,next,.059,"e5c592",cloth)
			if i>=4:
				var tuck:=Vector3(s*.121,0,.026)
				bar(lip+tuck,next+tuck,.045,"a17e52",cloth)
			var rear:=_tent_panel(s,u,0.)
			var end:=_tent_panel(s,u1,0.)
			_quad(rear,end,Vector3(end.x,0,end.z),Vector3(rear.x,0,rear.z),TENT,cloth)
			bar(rear,end,.032,TRIM,wood)
		var belt:=_door_flap(s,.667)
		box(belt+Vector3(s*.159,.016,.028),Vector3(.54,.137,.097),"6b3924",wood,Vector3(0,0,-s*.145))
		box(belt+Vector3(s*.075,.009,.087),Vector3(.107,.123,.039),BRASS,"steel")
		for j in 4:
			var p:=_tent_panel(s,1.,j/3.)
			var q:=p+Vector3(s*.39,-.21,.09)
			_peg(q)
			bar(p,q,.021,ROPE)
		# Two low cot frames with separate pillows and bound wool rolls.
		for z in [-1.824,.284]:
			box(Vector3(s*1.024,.188,z),Vector3(.806,.193,1.012),"687960",cloth)
			box(Vector3(s*1.024,.177,z+.711),Vector3(.806,.184,.429),"7e7952",cloth)
			box(Vector3(s*1.024,.314,z-.318),Vector3(.647,.161,.341),LINEN,cloth)
			bar(Vector3(s*.631,.356,z+.759),Vector3(s*1.409,.356,z+.759),.111,band,cloth)
			for k in [.828,1.199]:
				bar(Vector3(s*k,.356,z+.759),Vector3(s*(k+.064),.356,z+.759),.119,TRIM,cloth)
		for j in 3:
			box(Vector3(s*.723,.049,-1.936+j*1.145),Vector3(1.42,.155,1.131),pick(TIMBER),wood)
		var anchor:=Vector3(2.731*s,0,1.247 if s>0 else 1.363)
		if not is_headquarters: bar(_tent_panel(s,.485,1.),anchor+Vector3.UP*.164,.019,LINEN,cloth)
		_peg(anchor)
	if is_headquarters: _camp_fly()
	for j in 16:
		bar(_tent_panel(1,0,j/16.),_tent_panel(1,0,(j+1)/16.),.074,TRIM,wood)
	# Entrance badge matches the emblem on the upgraded headquarters.
	var badge:=Vector3(0,2.822,1.496)
	bar(badge,badge+Vector3.BACK*.06,.264,TRIM,wood)
	bar(badge+Vector3.BACK*.061,badge+Vector3.BACK*.074,.241,LINEN,cloth)
	bar(badge+Vector3.BACK*.075,badge+Vector3.BACK*.083,.209,band,cloth)
	for s in [-1.,1.]:
		beam(badge+Vector3(-.14*s,-.073,.099),badge+Vector3(0,.128,.099),.047,.027,LINEN)
	box(badge+Vector3(0,-.076,.099),Vector3(.05,.101,.027),LINEN)
	crate(Vector3(-1.85,0,1.95),.71)
	for n in 3: _log(Vector3(-1.52,.146+.215*(n/2),2.56+(n%2)*.24),1.22,.13)
	if not is_headquarters: _sack(Vector3(-1.85,.704,1.95))
	for n in 3:
		_sack(Vector3(2.56,.02,-1.62+n*.56))
	_lantern(Vector3(-2.41,.2,1.99))
	_lantern(Vector3(0,1.942,-1.951))
	bar(Vector3(0,2.276,-1.951),Vector3(0,3.015,-1.951),.013,BRASS,"steel")
	_hearth()
	light(Vector3(0,1.36,1.42),2.3,4.1)

func _tent_trim()->String:
	return "28545a" if is_headquarters else PAINT[facade]

func _door_flap(side:int,u:float)->Vector3:
	if u<=1./3.:
		var w:=u*3.
		return Vector3(side*.824*w,2.288-.217*w*w,1.479)
	var v:=(u-1./3.)*1.5
	return Vector3(side*(.824+.112*v+.296*sin(PI*v)),2.071-2.032*v,1.479+sin(PI*v)*.099)

func _tent_panel(side:int,u:float,v:float)->Vector3:
	var curve:=sin(PI*u)
	var ridge:=sin(PI*v)
	var tension:=sin(4.*PI*v)*sin(4.*PI*v)*curve
	var pleat:=(.045*cos(TAU*v*8.+u*2.)+.024*sin(TAU*v*13.-u))*curve*ridge
	return Vector3(side*(2.15*u+.226*curve-.083*tension+pleat),3.12-2.86*u+.442*curve-.126*ridge*(1.-u)-.115*tension+pleat,-2.36+3.78*v)

func _pioneer_roof(kind:String):
	# All three lean-tos share a structural frame. Their roof skins, fascia,
	# edge details and ridge silhouettes distinguish the jobs from above.
	var shakes:=kind=="lumber"
	var stock:=kind=="depot"
	var cladding:=["9d7956","79563f","845c42","906449","a4815d"] if shakes else (
		["345459","456161","526b68","394f50","4e655e"] if stock else ["714a3a","7d4733","8b4935","945438","7a4636"])
	for side in [-1,1]:
		var rot:=Vector3(0,0,-side*.386)
		box(Vector3(.859*side,2.351,0),Vector3(1.871,.098,3.407),BEAM,wood,rot)
		if shakes:
			# Four staggered courses of hand-split cedar shakes. Each course
			# overlaps the next with a raised butt and uneven exposed ends.
			for row in 4:
				var offset:float=.5*(row%2)
				for n in (10+row%2):
					var a:=maxf(-1.764,-1.764+(n-offset)*.3528)
					var b:=minf(1.764,-1.764+(n+1-offset)*.3528)
					var x:=.206+.436*row+rand(-.013,.018)
					var y:=2.811-.406*x
					var mid:=Vector3(side*x,y,(a+b)*.5)
					var shade:String=pick(cladding)
					box(mid,Vector3(rand(.518,.572),.069,b-a-.008),shade,wood,Vector3(0,0,-side*.292))
					if (n+row)%3==0: post(mid+Vector3(side*.116,.009,0),.017,.02,IRON,"steel")
			# A split in the shakes covered by a riveted scrap of sheet metal.
			if side==1:
				var frame:=Basis(Vector3.BACK,-.386)
				var patch:=Vector3(1.143,2.433,-.961)
				put("box",patch,Vector3(1.152,.046,1.022),"495652","steel",frame)
				for k in [-1,0,1]:
					var rib:=patch+frame*Vector3(0,.034,k*.431)
					put("box",rib,Vector3(1.155,.044,.049),"687066","steel",frame)
					for end in [-1,1]:
						put("tube",rib+frame*Vector3(end*.489,.027,0),Vector3(.029,.032,.029),BRASS,"steel",frame)
		else:
			# Folded metal, fastened along the high ribs instead of a
			# repetition of flat wooden planks across every building.
			for i in 7:
				var z:float=(i-3)*.51
				var mid:=Vector3(.879*side,2.426,z)
				var color:String=pick(cladding)
				if stock and i==5: color="a76a34"
				elif stock and i==0: color="704733"
				box(mid,Vector3(1.932,.067,.507),color,"steel",rot)
				box(mid+Vector3(0,.044,.247),Vector3(1.945,.061,.041),color,"steel",rot)
				for u in [-.712,.711]:
					post(mid+Vector3(u*side,.087-.406*u,.246),.022,.028,BRASS,"steel")
			bar(Vector3(side*1.791,1.959,-1.805),Vector3(side*1.791,1.959,1.793),.069,IRON,"steel")
			for u in [-1.59,-.552,.554,1.59]:
				bar(Vector3(side*1.791,1.959,u-.033),Vector3(side*1.791,1.959,u+.033),.08,BRASS,"steel")
		for end in [-1,1]:
			var z:float=1.799*end
			var tip:=Vector3(side*1.811,2.005,z)
			var crest:=Vector3(0,2.743,z)
			beam(tip,crest,.139,.111,TRIM,wood)
			beam(tip+Vector3.UP*.067,crest+Vector3.UP*.067,.043,.126,"cc985b",wood)
			for t in [.06,.681,.918]:
				var p:=tip.lerp(crest,t)
				bar(p,p+Vector3.BACK*(.077*end),.033,BRASS,"steel")
			if shakes:
				beam(Vector3(side*.872,2.028,z),Vector3(0,2.673,z),.101,.079,BEAM,wood)
	# Ridge roll and independent end ties.
	bar(Vector3(0,2.819,-1.883),Vector3(0,2.819,1.872),.109,"644328" if shakes else IRON,wood if shakes else "steel")
	for z in [-1.768,-.638,.637,1.768]:
		bar(Vector3(0,2.819,z-.053),Vector3(0,2.819,z+.053),.121,BRASS,"steel")
	if stock:
		# The high gutter drains into the bung of a reclaimed drum.
		var tank:=Vector3(1.977,0,-1.679)
		barrel(tank)
		var elbow:=Vector3(1.791,1.526,tank.z)
		bar(elbow,elbow+Vector3.UP*.44,.054,IRON,"steel")
		bar(elbow,tank+Vector3(.18,1.308,0),.055,IRON,"steel")
		post(tank+Vector3(.18,1.129,0),.056,.391,IRON,"steel")
		post(tank+Vector3(.18,1.05,0),.068,.068,BRASS,"steel")
		# The little upper vent is louvred on both sides.
		box(Vector3(0,2.864,-.48),Vector3(.756,.508,1.342),TRIM,wood)
		for side in [-1,1]:
			for k in 3:
				box(Vector3(side*.382,2.833+.109*k,-.48),Vector3(.105,.068,1.158),"577169","steel",Vector3(0,0,side*.4))
			box(Vector3(side*.24,3.16,-.48),Vector3(.508,.073,1.532),"3c6865","steel",Vector3(0,0,-side*.207))
		bar(Vector3(0,3.223,-1.313),Vector3(0,3.223,.341),.053,BRASS,"steel")
	elif shakes:
		var pin:=Vector3(0,2.338,1.765)
		for j in 4:
			var r:=.258-.058*j
			bar(pin+Vector3.BACK*(.048*j),pin+Vector3.BACK*(.048*(j+1)),r,["593921","dfa869","ad7343","d4a36a"][j],wood)

func _pioneer(kind:String,roof_skin:=true):
	var half:=1.48
	for s in [-1,1]:
		for t in [-1,1]:
			var foot:=Vector3(s*half,.0,t*1.23)
			post(foot+Vector3.UP*.914,.097,2.14,TRIM,wood)
			box(foot+Vector3.UP*.086,Vector3(.311,.358,.317),"706651")
			post(foot+Vector3.UP*.326,.115,.114,IRON,"steel")
			beam(foot+Vector3.UP*1.389,foot+Vector3(-s*.616,1.964,0),.107,.11,BEAM,wood)
			beam(foot+Vector3.UP*1.383,foot+Vector3(0,1.93,-t*.58),.106,.108,BEAM,wood)
			beam(Vector3(s*1.711,1.944,t*1.668),Vector3(0,2.637,t*1.668),.139,.102,PAINT[facade],wood)
		box(Vector3(0,1.948,s*1.231),Vector3(3.312,.113,.148),TRIM,wood)
		box(Vector3(s*1.48,1.933,0),Vector3(.148,.124,3.349),BEAM,wood)
	if roof_skin: _pioneer_roof(kind)
	if kind in ["lumber","depot"]:
		for j in 8:
			box(Vector3(0,.126+j*.231,-1.246),Vector3(2.94,.215,.12),pick(TIMBER),wood)
		bar(Vector3(.805,1.908,1.241),Vector3(.805,1.908,1.584),.045,IRON,"steel")
		_lantern(Vector3(.805,1.546,1.521))
		light(Vector3(.79,1.396,1.686),1.3,3.379,Color("ffb864"))
	if kind=="lumber":
		for side in [-1,1]:
			box(Vector3(side*1.272,.519,.883),Vector3(.101,1.061,.12),TRIM,wood)
			for z in [-.818,.817]:
				box(Vector3(side*1.358,.764,z),Vector3(.104,1.51,.116),OAK,wood)
			box(Vector3(0,.209,side*.724),Vector3(2.795,.131,.163),BEAM,wood)
		for i in 7: _log(Vector3(.0,.181+i/3*.369,(i%3-1)*.41),2.61,.192)
		post(Vector3(-1.63,.32,1.72),.37,.65,TRIM,wood)
		post(Vector3(-1.63,.651,1.72),.339,.026,"d5a467",wood)
		for i in 4:
			post(Vector3(-1.63-.008*i,.668+.006*i,1.72),.258-.056*i,.007,"ab7042" if i%2==0 else "cb9250",wood)
		for i in 6: _log(Vector3(1.91,.123+.218*(i/2),1.5+(i%2)*.25),1.17,.119)
	elif kind=="depot":
		for j in 5: box(Vector3(-1.477,.123+j*.219,0),Vector3(.111,.208,2.36),pick(TIMBER),wood)
		for i in 5: crate(Vector3((i%3-1)*.882,.0,-.52+i/3*1.04),.78)
		barrel(Vector3(.97,0,1.17))
		for j in 3: _sack(Vector3(-1.739+j*.503,0,1.918))
		for j in 3: box(Vector3(.293,.056,1.556+j*.286),Vector3(1.128,.162,.26),pick(TIMBER),wood)
		for j in 3: box(Vector3(0,2.084+j*.12,1.405),Vector3(1.579-j*.37,.111,.145),PAINT[facade],wood)

func _watch(level:int):
	for s in [-1,1]:
		for t in [-1,1]:
			var p:=Vector3(s*.97,0,t*.97)
			bar(p*1.29,p+Vector3.UP*3.94,.127,TRIM,wood)
			beam(p*1.21+Vector3.UP*.38,Vector3(-s,3.04,t),.114,.136,OAK,wood)
			beam(p*1.21+Vector3.UP*.38,Vector3(s,3.04,-t),.114,.136,OAK,wood)
			if level==2: post(p+Vector3.UP*5.42,.091,4.94,OAK,wood)
		for h in [3.43,3.72,4.01]:
			var rail:String=pick(CEDAR) if h==3.72 else "425955"
			box(Vector3(s*1.12,h,0),Vector3(.096,.205,2.41),rail,wood)
			box(Vector3(s*.827,h,1.12),Vector3(.756,.2,.096),rail,wood)
			if s<0: box(Vector3(0,h,-1.12),Vector3(2.41,.2,.096),rail,wood)
		post(Vector3(s*.476,3.68,1.121),.056,.917,TRIM,wood)
		bar(Vector3(s*.39,.0,2.05),Vector3(s*.39,3.29,1.16),.059,OAK,wood)
	for i in 11:
		box(Vector3(i*.227-1.135,3.124,0),Vector3(.219,.176,2.5),pick(TIMBER),wood)
		bar(Vector3(-.413,.18+i*.294,2.-i*.079),Vector3(.413,.18+i*.294,2.-i*.079),.044,LINEN,wood)
	if level==2:
		for i in 12:
			box(Vector3((i-5.5)*.216,5.773,0),Vector3(.211,.17,2.65),pick(TIMBER),wood)
		for s in [-1,1]:
			for h in [6.11,6.45,6.74]:
				box(Vector3(s*1.14,h,0),Vector3(.105,.18,2.42),"47726b",wood)
				box(Vector3(s*.827,h,1.13),Vector3(.766,.18,.12),"48746a",wood)
				if s<0: box(Vector3(0,h,-1.13),Vector3(2.42,.18,.12),"48746a",wood)
			post(Vector3(s*.476,6.43,1.116),.059,.948,TRIM,wood)
			beam(Vector3(s,4.,-1),Vector3(-s,5.69,-1),.101,.14,TRIM,wood)
			bar(Vector3(s*.31,3.19,1.58),Vector3(s*.31,6.15,1.22),.055,ROPE,wood)
		for i in 10: bar(Vector3(-.34,3.44+i*.27,1.55-i*.034),Vector3(.34,3.44+i*.27,1.55-i*.034),.044,LINEN,wood)
		_lantern(Vector3(-1.22,6.62,1.22))
		light(Vector3(-1.48,6.71,1.41),1.96,4.)
	_lantern(Vector3(1.19,3.49,1.28))
	light(Vector3(1.39,3.78,1.37),1.78,4.)

func _workshop(level:int):
	_pioneer("workshop",level==1)
	for i in 6:
		box(Vector3(-1.34,.114+i*.216,-.62),Vector3(1.31,.209,1.21),"625851")
	box(Vector3(-1.34,1.32,-.62),Vector3(.97,.153,.88),"ee6023","glow")
	for k in 4:
		post(Vector3(-1.34,1.56+k*.52,-.62),.364,.534,"594532","steel")
	# A broad hood, cold dark flue opening and warm brick reveal are visible
	# even when looking down over the smaller first-stage workshop.
	post(Vector3(-1.34,1.807,-.62),.683,.492,IRON,"steel","log")
	for k in [1.961,2.391,2.993,3.354]:
		post(Vector3(-1.34,k,-.62),.389,.074,IRON,"steel")
	post(Vector3(-1.34,3.539,-.62),.453,.219,"825036","steel")
	post(Vector3(-1.34,3.658,-.62),.337,.029,"211e1a")
	for i in 5:
		for j in 3:
			var x:=.341*(j-1)+(.073 if i%2==0 else -.073)
			box(Vector3(-1.34+x,.194+i*.228,.013),Vector3(.323,.213,.082),["734030","a66044","934429"][(i+j)%3])
	box(Vector3(.41,.82,1.39),Vector3(2.55,.18,.79),OAK,wood)
	for s in [-1,1]:
		box(Vector3(.41+s,.424,1.39),Vector3(.15,.83,.62),TRIM,wood)
	box(Vector3(.22,1.074,1.41),Vector3(.34,.338,.45),"4b4945","steel")
	box(Vector3(.22,1.275,1.41),Vector3(.82,.147,.38),"484644","steel")
	if level==2:
		for s in [-1,1]:
			for i in 10: box(Vector3(s*1.59,.111+i*.203,0),Vector3(.152,.195,2.51),pick(TIMBER),wood)
		for s in [-1,1]:
			for i in 9:
				var z:=-1.623+i*.407
				box(Vector3(s*.888,2.451,z),Vector3(1.959,.079,.399),"485f59","steel",Vector3(0,0,-s*.386))
				beam(Vector3(0,2.87,z),Vector3(s*1.813,2.134,z),.045,.049,IRON,"steel")
		bar(Vector3(0,2.861,-1.854),Vector3(0,2.861,1.866),.093,IRON,"steel")
		for i in 4: post(Vector3(-1.34,2.659+i*.22,-.62),.401,.062,IRON,"steel")
		post(Vector3(-1.34,3.432,-.62),.472,.121,IRON,"steel")
		crate(Vector3(1.87,0,1.36),.79)
		_lantern(Vector3(.94,1.82,1.51))
	light(Vector3(-1.23,1.69,.13),2.63,4.03,Color("ff7a39"),true)


var rotor:Node3D
var mechanism:Node3D
var bobber:Node3D
var magnet:Node3D
var lift_cable:Node3D

func _industry(kind:String,level:int):
	var accent:String={"fishery":"396a79","salvage":"ad532c","foundry":"67453b","wind":"577a78",
		"kitchen":"a17436","clinic":"40756f","mill":"4d6771","arsenal":"4e5150"}[kind]
	var iron:="515654"
	for n in 17:
		box(Vector3((n-8)*.299,.056,0),Vector3(.289,.137,3.98),pick(TIMBER),wood)
	if kind=="wind":
		for s in [-1,1]:
			for t in [-1,1]:
				var foot:=Vector3(s*1.52,0,t*1.52)
				box(foot,Vector3(.66,.5,.66),"75746b")
				beam(foot,Vector3(s*.32,5.51,t*.32),.198,.195,iron,"steel")
				for k in 3:
					var f:=1.52-.36*k
					beam(Vector3(s*f,.28+k*1.62,t*f),Vector3(-s*(f-.36),1.9+k*1.62,t*(f-.36)),.087,.12,accent,"steel")
		box(Vector3(0,5.54,0),Vector3(1.25,1.08,1.8),accent,"steel")
		rotor=Node3D.new()
		root.add_child(rotor)
		rotor.position=Vector3(0,5.57,1.18)
		var wheel=preload("res://geometry.gd").new(rotor,materials,39)
		for j in 8:
			var a:=TAU*j/8.
			var dir:=Vector3(sin(a),cos(a),0)
			wheel.bar(dir*.18,dir*2.39,.044,iron,"steel")
			wheel.box(dir*1.66,Vector3(.68,1.48,.079),"d8cfb0","steel",Vector3(.19,0,-a))
			wheel.box(dir*2.24+Vector3.BACK*.14,Vector3(.67,.184,.076),OXIDE,"steel",Vector3(.19,0,-a))
		wheel.ball(Vector3.ZERO,Vector3.ONE*.62,OXIDE,"steel")
		wheel.flush()
		for n in 2+level: _battery(Vector3(-1.04+n*.67,.15,1.25))
		return
	if kind=="fishery":
		for n in 36:
			var x:=-1.85-.269*n
			box(Vector3(x,.104,0),Vector3(.259,.177,1.97),pick(TIMBER),wood)
			if n%5==0:
				for s in [-1,1]:
					post(Vector3(x,-.61,s*.97),.118,2.38,TRIM,wood)
					_tie(Vector3(x,.38,s*.97),.12)
		for i in 4:
			bar(Vector3(-9.51,.59,-.92+i*.58),Vector3(-10.2,.26,-.99+i*.58),.035,"cab37c")
		bobber=Node3D.new()
		root.add_child(bobber)
		bobber.position=Vector3(-13.33,-.55,0.)
		var buoy=preload("res://geometry.gd").new(bobber,materials,88)
		buoy.post(Vector3.ZERO,.071,.23,OXIDE)
		buoy.post(Vector3.UP*.1,.07,.07,LINEN)
		buoy.flush()
		barrel(Vector3(-1.73,.14,1.46))
		crate(Vector3(.92,.14,1.45),.69)
		for j in 6:
			ball(Vector3(.69+j*.081,.87,1.46+sin(j)*.077),Vector3(.137,.111,.509),"92b3ad","steel",Vector3(0,.35,0))
	elif kind=="salvage":
		for k in 22:
			var p:=Vector3(rand(-1.85,-.54),.24+.077*(k%6),rand(-1.,1.4))
			box(p,Vector3(rand(.43,.98),.19,.43),pick(["97603a","545f60","78604d","8b3924"]),"steel",Vector3(rand(-.48,.53),k*1.71,.26))
		for s in [-1,1]:
			beam(Vector3(1.34,.12,s*1.),Vector3(1.34,3.63,0),.21,.2,OAK,wood)
		beam(Vector3(1.9,3.51,0),Vector3(-1.7,3.51,0),.22,.19,"c58936","steel")
		magnet=_hinge("Lift",Vector3(-1.,1.74,0))
		lift_cable=_hinge("Cable",Vector3(-1.,3.51,0))
		var line:=Geometry.new(lift_cable,materials,19)
		line.post(Vector3.DOWN*.5,.019,1.,"282623","steel")
		line.flush()
		lift_cable.scale.y=1.77
		var head:=Geometry.new(magnet,materials,34)
		head.box(Vector3.ZERO,Vector3(.95,.38,.77),accent,"steel")
		head.box(Vector3.DOWN*.182,Vector3(1.029,.101,.826),IRON,"steel")
		head.post(Vector3.UP*.231,.14,.123,BRASS,"steel")
		head.flush()
		crate(Vector3(1.64,.18,1.47),.79)
	elif kind=="foundry":
		for j in 14:
			for k in 12:
				var a:=(k+(j%2)*.5)*TAU/12
				if j in [1,2,3,4,5] and absi(k-6)<=1: continue
				box(Vector3(-.62+sin(a),.224+j*.207,-.21-cos(a)),Vector3(.518,.2,.29),pick(["764033","955139","663d2d","603b35"]),"matte",Vector3(0,-a,0))
		post(Vector3(-.62,3.64,-.21),.55,1.71,iron,"steel")
		for n in 4: post(Vector3(-.62,3.1+n*.42,-.21),.62,.109,OXIDE,"steel")
		box(Vector3(-.62,.842,.61),Vector3(1.11,1.11,.26),"ff6b25","glow")
		for n in 6: bar(Vector3(-1.21+n*.22,.24,.92),Vector3(-1.21+n*.22,1.54,.92),.041,iron,"steel")
		light(Vector3(-.62,.94,1.71),3.7,5.,Color("ff782e"),true)
		for n in 8: box(Vector3(1.42,.204+n/2*.178,.9+n%2*.35),Vector3(.82,.158,.313),"9da8a6","steel")
	elif kind=="kitchen":
		for s in [-1,1]:
			post(Vector3(s*.96,.94,1.24),.076,1.74,TRIM,wood)
		bar(Vector3(-1.15,1.77,1.24),Vector3(1.15,1.77,1.24),.066,TRIM,wood)
		bar(Vector3(0,1.77,1.24),Vector3(0,1.462,1.24),.028,iron,"steel")
		for s in [-1,1]: bar(Vector3(0,1.462,1.24),Vector3(s*.578,.943,1.24),.027,iron,"steel")
		ball(Vector3(0,.659,1.24),Vector3(1.11,.606,1.11),iron,"steel")
		post(Vector3(0,.844,1.24),.565,.32,iron,"steel")
		post(Vector3(0,1.015,1.24),.589,.116,IRON,"steel")
		post(Vector3(0,1.077,1.24),.519,.024,"bd7641")
		for i in 7:
			ball(Vector3(.346*sin(i*2.39),1.094,1.24+.346*cos(i*2.39)),Vector3(.122,.04,.109),pick(["7e8d46","be5027","d4ac68"]))
		# Reclaimed iron stove with an ember bed behind the grate. Keep
		# the lower portion of the hanging cauldron clear of the fire.
		var pit:=Vector3(0,.142,1.24)
		post(pit+Vector3.UP*.021,.481,.132,IRON,"steel")
		post(pit+Vector3.UP*.103,.353,.059,"e54f13","glow")
		for k in 12:
			var angle:=k*TAU/12.
			var dir:=Vector3(cos(angle),0,sin(angle))
			box(pit+dir*.413+Vector3.UP*.175,Vector3(.093,.218,.088),IRON,"steel",Vector3(0,-angle,0))
			ball(pit+dir*.31+Vector3.UP*.148,Vector3(.131,.107,.194),"bb4221" if k%3 else "623328","matte",Vector3(0,-angle,.214))
			if k%2==0:
				post(pit+dir*.265+Vector3.UP*.205,.078,.164+.029*cos(angle),"ff962e","glow","cone")
		post(pit+Vector3.UP*.312,.481,.064,IRON,"steel")
		post(pit+Vector3.UP*.28,.459,.028,BRASS,"steel")
		for j in 5: _sack(Vector3(-1.85,.13,-.94+j*.52))
		light(Vector3(0,.42,1.74),2.,3.1,Color("ff9947"),true)
	else:
		box(Vector3(.0,.91,.92),Vector3(3.76,.18,.91),OAK,wood)
		for s in [-1,1]: box(Vector3(s*1.66,.51,.92),Vector3(.19,.89,.73),TRIM,wood)
		if kind=="clinic":
			for j in 14:
				var p:=Vector3(-1.48+j*.21,1.12,.91+sin(j)*.11)
				post(p,.081,.235,"497669" if j%2 else "8e5232","glass")
				post(p+Vector3.UP*.13,.045,.089,LINEN)
			box(Vector3(0,2.688,1.613),Vector3(4.44,.129,.15),TRIM,wood)
			for s in [-1,1]:
				bar(Vector3(s*.417,2.697,1.64),Vector3(s*.417,2.409,1.64),.034,IRON,"steel")
			box(Vector3(0,1.97,1.62),Vector3(1.14,1.12,.078),"efe7cd",cloth)
			for s in [0,1]: box(Vector3(0,1.97,1.67),Vector3(.79-.55*s,.24+.55*s,.06),"ad332b")
		elif kind=="mill":
			box(Vector3(0,1.14,.91),Vector3(1.98,.24,.71),iron,"steel")
			mechanism=Node3D.new()
			root.add_child(mechanism)
			mechanism.position=Vector3(0,1.49,1.31)
			var gear=preload("res://geometry.gd").new(mechanism,materials,22)
			gear.bar(Vector3.FORWARD*.11,Vector3.BACK*.11,.48,iron,"steel")
			for n in 12:
				var a:=n*TAU/12.
				gear.box(Vector3(sin(a),cos(a),0)*.487,Vector3(.115,.19,.24),"b28a54","steel",Vector3(0,0,-a))
			gear.ball(Vector3(0,0,.14),Vector3.ONE*.29,OXIDE,"steel")
			gear.flush()
		else:
			for k in 4: _battery(Vector3(-1.15+k*.75,1.01,1.01))
			for j in 6: box(Vector3(0,.35+j*.31,-1.45),Vector3(4.14,.29,.12),accent,"steel")
	for s in [-1,1]:
		for t in [-1,1]: post(Vector3(s*2.19,1.33,t*1.58),.113,2.67,TRIM,wood)
		beam(Vector3(s*2.24,2.64,-1.77),Vector3(s*2.24,2.64,1.77),.183,.154,TRIM,wood)
		if level==2 and (kind!="fishery" or s>0):
			for k in 9: box(Vector3(s*2.21,.31+k*.248,0),Vector3(.16,.233,3.19),pick(TIMBER),wood)
		if kind=="salvage" or (kind=="foundry" and s<0): continue
		for end in [-1,1]:
			beam(Vector3(s*2.19,2.073,end*1.58),Vector3(s*1.488,2.785,end*1.58),.115,.118,TRIM,wood)
			_tie(Vector3(s*2.19,2.205,end*1.58),.116)
		if level==1 and kind!="foundry":
			_stall_fly(s,accent)
		else:
			for n in 13:
				var z:=-1.83+n*.302
				box(Vector3(s*1.24,2.96,z),Vector3(2.57,.097,.3),accent if n%4 else "864635","steel",Vector3(0,0,-s*.245))
				beam(Vector3(0,3.34,z),Vector3(s*2.49,2.716,z),.055,.052,"8d8a76","steel")
			for end in [-1,1]:
				beam(Vector3(0,3.28,end*1.987),Vector3(s*2.487,2.658,end*1.987),.146,.089,TRIM,wood)
	if kind!="salvage":
		bar(Vector3(0,3.336,-2.047),Vector3(0,3.336,2.047),.093,TRIM,wood)
		for end in [-1,1]:
			bar(Vector3(0,3.336,end*1.947),Vector3(0,3.336,end*2.06),.108,BRASS,"steel")
	_lantern(Vector3(2.19,1.97,1.72))
	light(Vector3(2.19,1.87,1.89),1.79,4.)

func _fly_point(side:int,u:float,v:float)->Vector3:
	var sag:=sin(PI*u)*(.138+.079*pow(sin(PI*v*3.),2.))
	return Vector3(2.491*side*u,3.335-.638*u-sag,-1.98+3.94*v)

func _stall_fly(side:int,accent:String):
	# Stretched canvas spans three bays with tensioned hems over the rafters.
	for j in 26:
		var v:=j/26.
		var v1:=(j+1)/26.
		var tint:=LINEN if (j/2)%4==0 else accent
		for i in 6:
			var p:=_fly_point(side,i/6.,v)
			var q:=_fly_point(side,i/6.,v1)
			var r:=_fly_point(side,(i+1)/6.,v1)
			var t:=_fly_point(side,(i+1)/6.,v)
			if side>0: _quad(p,q,r,t,tint,cloth)
			else: _quad(t,r,q,p,tint,cloth)
			if j in [0,8,18]: bar(p,t,.029,TRIM,cloth)
			if j==25: bar(q,r,.039,TRIM,cloth)
		var a:=_fly_point(side,1.,v)
		var b:=_fly_point(side,1.,v1)
		var c:=b-Vector3.UP*(.108+.062*((j+1)%2))
		var d:=a-Vector3.UP*(.108+.062*(j%2))
		if side>0: _quad(a,b,c,d,tint,cloth)
		else: _quad(d,c,b,a,tint,cloth)
	bar(_fly_point(side,1.,0.),_fly_point(side,1.,1.),.039,TRIM,wood)

func _battery(p:Vector3):
	box(p+Vector3.UP*.27,Vector3(.59,.54,.42),"2b393e","steel")
	box(p+Vector3.UP*.51,Vector3(.62,.096,.46),"a79259","steel")
	for s in [-1,1]: post(p+Vector3(s*.18,.59,0),.061,.12,"c65b3b" if s>0 else "858e88","steel")
	box(p+Vector3(0,.27,.22),Vector3(.35,.069,.021),"74dbcf","glow")

func animate_work(time:float,running:bool):
	if rotor: rotor.rotation.z=-time*.94
	if mechanism and running: mechanism.rotation.z=time*3.
	if bobber: bobber.position.y=-.55+.088*sin(time*3.1)
	if magnet and running:
		magnet.position.y=1.939+.632*sin(time*1.584)
		lift_cable.scale.y=lift_cable.position.y-magnet.position.y

func animate_life(time:float,night:float,site:Dictionary):
	super(time,night,site)
	if living: living.tick(time,night,site)

func split_log(progress:float):
	var phase:=fposmod(progress*3.5,1.)
	var u:=clampf(phase*1.72,0.,1.)
	for i in halves.size():
		var piece:Node3D=halves[i]
		var side:=i*2-1
		piece.visible=progress>0. and phase<.92
		piece.position=Vector3(-1.63+side*u*.55,.668+u*.36-u*u*.36,1.72)
		piece.rotation.z=-side*u*1.44
		if u>.61: piece.position.y=maxf(.05,piece.position.y-4.9*pow(u-.61,2.))
