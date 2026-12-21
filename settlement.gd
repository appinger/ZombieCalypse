extends "res://geometry.gd"
const TIMBER := ["845837","855a39","735037","916747","634833","996b44","76533e"]
const TIN := ["92503a","793924","96533a","985838","694338","5f5045","96412b"]
const BEAM := "473126"
const IRON := "394344"
const RUST := "774333"
const BOLT := "888579"

func crate(p: Vector3, scale := .85):
	var old := pivot
	pivot *= Transform3D(Basis(Vector3.UP,rand(-.14,.14)),p)
	var s := scale
	box(Vector3(0,s*.49,0),Vector3(s,s*.98,s),"9b7041")
	for k in 4:
		for x in [-.44,.44]:
			box(Vector3(x,.5,.5)*s,Vector3(.1,1.02,.08)*s,"59422b")
		for y in [.11,.89]:
			box(Vector3(0,y,.5)*s,Vector3(.94,.1,.08)*s,"6f492d")
		beam(Vector3(-.4,.15,.515)*s,Vector3(.4,.85,.515)*s,s*.085,s*.066,"c38d51")
		pivot.basis=pivot.basis.rotated(Vector3.UP,PI/2)
	pivot = old

func barrel(p: Vector3):
	post(p+Vector3.UP*.47,.35,.94,pick([RUST,"3e6665","84532a"]),"steel")
	for y in [.08,.32,.67,.91]: post(p+Vector3.UP*y,.362,.048,IRON,"steel")
	post(p+Vector3(.18,.95,0),.059,.028,IRON,"steel")

func window(x: float,y: float,z: float,w: float,h: float,lit := true):
	var p := Vector3(x,y,z)
	var trim := "49382b" if w<1.6 else "404a49"
	box(p,Vector3(w+.22,h+.23,.16),"30271f")
	for i in 3:
		for j in 2:
			var tone: String = pick(["fcb747","fda441","f78d27","ffcd67"]) if lit else "34505a"
			box(p+Vector3((i-1)*w/3.,(j-.5)*h/2.,.09),Vector3(w/3.-.052,h/2.-.046,.045),tone,"glass" if lit else "steel")
	for s in [-1,1]:
		box(p+Vector3(s*(w*.5+.047),0,.116),Vector3(.1,h+.12,.097),trim)
		box(p+Vector3(s*w/6.,0,.121),Vector3(.034,h,.044),trim)
		for side in [-1,1]:
			var nail:=p+Vector3(s*(w*.5+.043),side*h*.4,.162)
			bar(nail,nail+Vector3.BACK*.02,.021,BOLT,"steel")
	box(p+Vector3.BACK*.123,Vector3(w,.044,.048),trim)
	box(p+Vector3(0,-h*.5-.09,.06),Vector3(w+.33,.12,.31),"696156","steel")
	box(p+Vector3(0,h*.5+.15,.09),Vector3(w+.38,.09,.38),RUST,"steel",Vector3(.13,0,0))

func planks(w: float,h: float,z: float,base: float,metal := false):
	var n := ceili(w/(.70 if metal else .31))
	var width := w/n
	for i in n:
		var x := (i-(n-1)*.5)*width
		var c: String = pick(TIN if metal else TIMBER)
		var m := "steel" if metal else "matte"
		box(Vector3(x,base+h*.5,z),Vector3(width-.012,h,.12),c,m)
		if metal:
			for j in 5: box(Vector3(x+width*(j-2)/5.,base+h*.5,z+.062),Vector3(.042,h,.036),c,m)
		if not metal:
			for j in 2:
				box(Vector3(x+rand(-.1,.1),base+rand(.22,.78)*h,z+.061),Vector3(.012,rand(.06,.64),.005),"513827")
	for y in [base+.13,base+h-.1]:
		box(Vector3(0,y,z+.08),Vector3(w,.17,.16),BEAM)
	for x in [-w*.5,w*.5]:
		box(Vector3(x,h*.5+base,z),Vector3(.22,h+.1,.22),BEAM)

func walls(w: float,d: float,h: float,base := .2,metal := false):
	box(Vector3(0,base+h/2.,0),Vector3(w-.09,h,d-.09),BEAM)
	var old := pivot
	for side in 4:
		planks(w if side%2==0 else d,h,(d if side%2==0 else w)*.5,base,metal)
		pivot.basis=pivot.basis.rotated(Vector3.UP,PI/2)
	pivot=old

func roof(w: float,d: float,y: float,slope: float,palette: Array):
	var n := ceili(w/.79)
	for sign_value in [-1,1]:
		var angle: float = slope*sign_value
		var length := d*.5/cos(angle)
		var basis := Basis(Vector3.RIGHT,angle)
		for j in 2:
			for i in n:
				var pos := Vector3((i-(n-1)*.5)*w/n,y+.05*(1-j),0)+basis*Vector3(0,0,sign_value*(j+.5)*length*.5)
				var c: String = pick(palette)
				var rot := Vector3(angle,0,0)
				var width := w/n
				var depth := length*.5+rand(.03,.13)
				box(pos,Vector3(width,.085,depth),c,"steel",rot)
				for k in 5:
					box(pos+basis*Vector3(width*(k-2)*.2,.055,0),Vector3(.042,.046,depth),c,"steel",rot)
				for k in [-1,1]:
					post(pos+basis*Vector3(k*width*.36,.078,sign_value*length*.18),.029,.026,BOLT,"steel")
		var low := y-length*sin(slope)
		var lip := Vector3(0,low-.093,sign_value*(d*.5+.07))
		bar(lip-Vector3.RIGHT*w*.5,lip+Vector3.RIGHT*w*.5,.087,"494d45","steel")
		for i in n+1:
			var hanger:=lip+Vector3.RIGHT*(float(i)/n-.5)*(w-.13)
			bar(hanger-Vector3.RIGHT*.026,hanger+Vector3.RIGHT*.026,.096,"81634a","steel")
			box(hanger+Vector3(0,-.116,-.18*sign_value),Vector3(.114,.162,.37),"493327")
		box(Vector3(0,low-.095,sign_value*d*.5),Vector3(w,.19,.16),BEAM)
		for s in [-1,1]:
			var x: float = s*(w*.5-.32)
			face(Vector3(x,low-.2,0),Vector3(x,low-.2,sign_value*d*.5),Vector3(x,y,0),"573c2b")
			beam(Vector3(x,y-.07,0),Vector3(x,low-.07,sign_value*d*.5),.17,.19,"67452e")
	box(Vector3(0,y+.142,0),Vector3(w+.2,.14,.24),IRON,"steel")

func chimney(p: Vector3,h: float):
	post(p+Vector3.UP*h*.5,.155,h,IRON,"steel")
	for y in [.25,.72,.92]: post(p+Vector3.UP*h*y,.183,.076,"825537","steel")
	post(p+Vector3.UP*h,.28,.16,"4e3730","steel","cone")
	chimneys.append(pivot*(p+Vector3.UP*h))

func door(z: float,base: float):
	box(Vector3(0,base+1.15,z),Vector3(1.63,2.4,.2),"211e1a")
	for i in 6:
		box(Vector3((i-2.5)*.212,base+1.06,z+.136),Vector3(.207,2.09,.12),pick(TIMBER))
	for y in [.28,1.82]:
		box(Vector3(0,base+y,z+.215),Vector3(1.38,.118,.069),IRON,"steel")
		for i in 6:
			var bolt:=Vector3((i-2.5)*.212,base+y,z+.251)
			bar(bolt,bolt+Vector3.BACK*.025,.026,BOLT,"steel")
		post(Vector3(-.69,base+y,z+.24),.054,.244,"504039","steel")
	box(Vector3(0,base+1.414,z+.206),Vector3(.45,.24,.05),IRON,"steel")
	box(Vector3(0,base+1.414,z+.235),Vector3(.327,.138,.03),"d5873f","glass")
	for i in 4: post(Vector3((i-1.5)*.081,base+1.414,z+.267),.013,.185,IRON,"steel")
	box(Vector3(.45,base+.934,z+.21),Vector3(.174,.333,.061),IRON,"steel")
	box(Vector3(.45,base+1.01,z+.23),Vector3(.14,.08,.115),BOLT,"steel")
	for sign_value in [-1,1]:
		var p := Vector3(sign_value*.92,base+1.8,z+.23)
		post(p,.1,.38,"ffb43b","glow")
		for i in 6:
			post(p+Vector3(sin(i*PI/3.)*.107,0,cos(i*PI/3.)*.107),.011,.388,IRON,"steel")
		post(p+Vector3.UP*.268,.165,.099,"523d2b","steel","cone")
		for y in [-.20,.20]: post(p+Vector3.UP*y,.14,.067,IRON,"steel")
	light(Vector3(0,base+2.03,z+.8),2.6,4.2)
	for i in 3:
		box(Vector3(0,base*(i+1)/3.-.085,z+.99-i*.33),Vector3(2.18-i*.1,.18,.38),"847869")

func cabin(p: Vector3, yaw: float, blue: bool):
	at(p,yaw)
	box(Vector3(0,.14,0),Vector3(5.4,.56,4.35),"736759")
	walls(5.,4.,2.8,.4)
	door(2.1,.4)
	window(1.67,1.96,2.12,.96,.93)
	window(-1.67,1.96,2.12,.96,.93,false)
	for sign_value in [-1,1]:
		var old := pivot
		pivot.basis=pivot.basis.rotated(Vector3.UP,sign_value*PI/2)
		window(.45,1.93,2.6,1.56,1.03)
		pivot=old
	roof(5.91,4.97,4.58,.57,["425a5c","495a59","616a60","404f50",RUST] if blue else TIN)
	chimney(Vector3(-1.81,3.55,-.77),1.97)
	box(Vector3(0,3.0,2.58),Vector3(2.48,.13,1.18),"635b45","steel",Vector3(.22,0,0))
	for x in [-1.12,1.12]: post(Vector3(x,1.36,3.03),.077,2.9,BEAM)
	for i in 9:
		var base := Vector3(3.07+.28*(i%3),.15+.273*(i/3),-.92+rand(-.2,.2))
		bar(base,base+Vector3.BACK*2.,.157,BEAM)
		bar(base+Vector3.BACK*2.,base+Vector3.BACK*2.013,.126,"ce9456")
	barrel(Vector3(-2,0,2.74))
	crate(Vector3(1.95,0,2.85),.68)
	var state:=rng.state
	cabin_details(blue)
	rng.state=state

func rail(a: Vector3,b: Vector3,n: int):
	for i in n+1:
		var p := a.lerp(b,float(i)/n)
		bar(p,p+Vector3.UP*1.04,.049,IRON,"steel")
	for h in [.49,1.02]: bar(a+Vector3.UP*h,b+Vector3.UP*h,.038,IRON,"steel")

func radio(p: Vector3):
	for i in 3:
		var a := Vector3(cos(i*TAU/3.),0,sin(i*TAU/3.))
		var b := Vector3(cos((i+1)*TAU/3.),0,sin((i+1)*TAU/3.))
		bar(p+a*.4,p+a*.16+Vector3.UP*5.,.054,"803d2f","steel")
		for j in 6:
			var start := p+Vector3.UP*j*.83
			bar(start+a*(.4-j*.04),start+b*(.36-j*.04)+Vector3.UP*.83,.028,BOLT,"steel")
			bar(start+a*(.4-j*.04),start+b*(.4-j*.04),.028,BOLT,"steel")
		bar(p+Vector3.UP*3.6,p+a*2.14,.014,IRON)
	post(p+Vector3.UP*5.45,.04,1.26,BOLT,"steel")
	ball(p+Vector3.UP*6.14,Vector3.ONE*.245,"fc3020","glow")
	light(p+Vector3.UP*6.14,.36,1.8,Color("ff341c"))

func dish(p: Vector3):
	post(p+Vector3.UP*.6,.105,1.3,IRON,"steel")
	var mid := p+Vector3.UP*1.19
	var aim := Vector3(.73,.59,.35).normalized()
	var axis := aim.cross(Vector3.UP).normalized()
	var other := aim.cross(axis)
	for i in 24:
		var a := mid+axis*cos(i*TAU/24.)+other*sin(i*TAU/24.)+aim*.33
		var b := mid+axis*cos((i+1)*TAU/24.)+other*sin((i+1)*TAU/24.)+aim*.33
		face(mid,a,b,"c0b9a2","steel")
		bar(a,b,.032,IRON,"steel")
		if i%6==0: bar(a,mid+aim*1.03,.024,IRON,"steel")
	bar(mid+aim*.96,mid+aim*1.14,.12,IRON,"steel")

func headquarters():
	at(Vector3(-2,0,-3.3))
	box(Vector3(0,.19,0),Vector3(8.64,.87,6.84),"797162")
	walls(8.12,6.38,3.53,.61,true)
	for i in 4:
		var width := 8.12 if i%2==0 else 6.38
		var z := 3.31 if i%2==0 else 4.18
		for s in [-1,1]:
			var x: float = s*(width*.5-.55)
			box(Vector3(x,2.39,z),Vector3(.35,3.84,.39),IRON,"steel")
			box(Vector3(x,.54,z+.08),Vector3(.79,1.37,.78),"817967")
			for y in [1.73,3.77]:
				box(Vector3(x,y,z),Vector3(.42,.27,.46),RUST,"steel")
			if i==0: window(s*2.29,2.52,z+.1,1.53,1.18)
		if i!=0:
			window(0,2.47,z+.12,3.94,1.31)
			for x in [-1.6,1.6]:
				bar(Vector3(x,.51,z+.22),Vector3(x,4.28,z+.22),.083,IRON,"steel")
		pivot.basis=pivot.basis.rotated(Vector3.UP,PI/2)
	door(3.4,.61)
	box(Vector3(0,3.4,4.0),Vector3(3.19,.13,1.67),"596b68","steel",Vector3(.22,0,0))
	for x in [-1.4,1.4]:
		post(Vector3(x,1.58,4.68),.086,3.24,IRON,"steel")
		bar(Vector3(x,2.38,4.68),Vector3(x,3.44,3.55),.064,BOLT,"steel")
	box(Vector3(0,4.15,0),Vector3(8.85,.29,7.16),"55534a","steel")
	for s in [-1,1]:
		rail(Vector3(-4.3,4.28,s*3.48),Vector3(4.3,4.28,s*3.48),8)
		rail(Vector3(s*4.29,4.28,-3.48),Vector3(s*4.29,4.28,3.48),6)
	var old := pivot
	pivot.origin+=Vector3(-.82,4.24,-.56)
	walls(4.85,3.82,2.24,0.)
	window(0,1.26,2,3.96,1.05)
	pivot.basis=pivot.basis.rotated(Vector3.UP,PI/2)
	window(0,1.26,2.51,2.73,1.05)
	pivot.basis=Basis.IDENTITY
	roof(5.51,4.61,2.94,.29,TIN)
	pivot=old
	dish(Vector3(2.97,4.3,1.31))
	radio(Vector3(3.04,4.29,-2.14))
	chimney(Vector3(-3.76,3.58,-.32),3.38)
	bar(Vector3(-3.88,4.3,3),Vector3(-3.88,9.43,3),.065,IRON,"steel")
	pennants.append(pivot*Vector3(-3.88,9.34,3))
	for i in 7:
		var pos := Vector3(4.39,1.2+i*.42,-1.7)
		bar(pos,pos+Vector3.BACK*.78,.045,BOLT,"steel")
	for z in [-1.7,-.92]: bar(Vector3(4.4,.68,z),Vector3(4.4,5.1,z),.055,IRON,"steel")
	for i in 3: crate(Vector3(-3.43+(i%2)*.95,(i/2)*.88,4.23),.9)
	barrel(Vector3(3.23,0,4.27))
	barrel(Vector3(3.99,0,4.57))
	hq_details()
	at()

func build():
	headquarters()
	cabin(Vector3(-10.68,0,.63),.14,false)
	cabin(Vector3(-10.78,0,-6.8),.37,true)
	cabin(Vector3(6.65,0,-6.19),-.37,false)
	tower()
	perimeter()
	courtyard()
	wreck()
	flush()

func tower():
	at(Vector3(9.25,0,1.01),-.18)
	for i in 4:
		box(Vector3(1.11,2.38,1.11),Vector3(.28,5.1,.28),BEAM)
		box(Vector3(1.11,.22,1.11),Vector3(.48,.71,.48),"726c60")
		beam(Vector3(-1.11,.5,1.23),Vector3(1.11,3.88,1.23),.19,.13,pick(TIMBER))
		beam(Vector3(1.11,.5,1.31),Vector3(-1.11,3.88,1.31),.19,.13,pick(TIMBER))
		box(Vector3(0,3.94,1.26),Vector3(3.38,.22,.21),BEAM)
		rail(Vector3(-1.56,4.16,1.56),Vector3(1.56,4.16,1.56),4)
		box(Vector3(1.12,5.48,1.12),Vector3(.17,2.7,.17),BEAM)
		for j in 9:
			box(Vector3((j-4)*.25,4.67,1.11),Vector3(.24,1.1,.12),pick(TIMBER))
		box(Vector3(0,5.22,1.11),Vector3(2.42,.09,.26),IRON)
		pivot.basis=pivot.basis.rotated(Vector3.UP,PI/2)
	box(Vector3(0,4.09,0),Vector3(3.35,.17,3.35),BEAM)
	roof(3.52,3.49,7.17,.31,["4d615d","576969","844633","404646"])
	for x in [-.42,.42]:
		bar(Vector3(x,0,2.37),Vector3(x,4.39,1.51),.064,"86633a")
	for i in 13:
		var p := Vector3(0,.3+i*.31,2.31-i*.061)
		bar(p-Vector3.RIGHT*.44,p+Vector3.RIGHT*.44,.054,"a37c55")
	post(Vector3(0,6.14,0),.14,.36,"ffb348","glow")
	light(Vector3(0,5.99,0),2.1,4.6)
	crate(Vector3(1.93,0,1.05))
	crate(Vector3(2,0,.03))
	barrel(Vector3(-1.7,0,1.09))

func cable(a: Vector3,b: Vector3,sag: float,bulbs: bool):
	var prev := a
	for i in range(1,21):
		var t := i/20.
		var p := a.lerp(b,t)-Vector3.UP*(4.*t*(1.-t)*sag)
		bar(prev,p,.021,"201f21")
		if bulbs and i%2==1:
			post(p-Vector3.UP*.042,.038,.12,IRON)
			ball(p-Vector3.UP*.15,Vector3(.126,.172,.126),"ffb13e","glow")
		prev=p

func fence(a: Vector3,b: Vector3):
	var n := ceili(a.distance_to(b)/.29)
	for i in n:
		var pos := a.lerp(b,(i+.5)/n)
		var h := rand(1.47,1.93) if i%6!=0 else 2.13
		var tip := pos+Vector3(rand(-.06,.06),h,rand(-.065,.065))
		var c: String=pick(TIMBER)
		bar(pos-Vector3.UP*.21,tip,.152,c)
		bar(tip,tip+Vector3.UP*.29,.152,"ab8050","matte","cone")
	for y in [.49,1.25]:
		var d: Vector3 = Vector3.UP*y+(b-a).normalized().cross(Vector3.UP)*.16
		bar(a+d,b+d,.091,BEAM)
	for i in range(1,n-2,7):
		var d := Vector3.UP*.95+(b-a).normalized().cross(Vector3.UP)*.19
		box(a.lerp(b,float(i)/n)+d,Vector3(.63,1.16,.045),pick(TIN),"steel",Vector3(0,atan2(a.z-b.z,b.x-a.x),rand(-.2,.2)))

func perimeter():
	at()
	fence(Vector3(-13,0,10.45),Vector3(-.2,0,10.45))
	fence(Vector3(4.2,0,10.45),Vector3(12.45,0,10.45))
	fence(Vector3(12.45,0,10.45),Vector3(12.45,0,4.22))
	fence(Vector3(12.45,0,2.78),Vector3(12.45,0,-9.41))
	for x in [-.18,4.18]:
		box(Vector3(x,1.94,10.45),Vector3(.52,4.31,.53),BEAM)
		for y in [.31,2.36,3.71]:
			box(Vector3(x,y,10.45),Vector3(.58,.29,.58),IRON,"steel")
			for s in [-1,1]: post(Vector3(x+s*.15,y+.155,10.67),.038,.04,BOLT)
		beam(Vector3(x,2.39,10.45),Vector3(lerpf(x,2,.56),3.49,10.45),.23,.26,BEAM)
		post(Vector3(x,2.9,10.89),.149,.43,"ffae40","glow")
		for y in [2.67,3.17]: post(Vector3(x,y,10.89),.21,.1,IRON,"steel")
		light(Vector3(x,2.8,11.06),2.29,5.62)
	box(Vector3(2,3.55,10.45),Vector3(5.58,.38,.43),"694837")
	box(Vector3(2,3.67,10.7),Vector3(2.14,.88,.13),"2a4141","steel")
	for s in [-1,1]:
		for i in 3:
			box(Vector3(2+s*(1.34+.21*i),3.54,10.69),Vector3(.125,.33,.06),"d19338","matte",Vector3(0,0,s*.34))
	# Painted station number on the gate.
	var label := Label3D.new()
	label.text="VII"
	label.font_size=104
	label.pixel_size=.0073
	label.outline_size=0
	label.modulate=Color("f7c579")
	label.position=Vector3(2,3.71,10.78)
	label.shaded=true
	root.add_child(label)
	cable(Vector3(4.18,4.01,10.45),Vector3(10,5.85,2.1),1.08,true)
	cable(Vector3(-.18,4.01,10.45),Vector3(-11,3.9,8.35),1.06,true)
	post(Vector3(-11,1.95,8.35),.103,4.06,BEAM)
	cable(Vector3(-11,3.9,8.35),Vector3(-9.64,4,1.6),.66,false)
	cable(Vector3(2.19,5.25,-1.23),Vector3(8.13,6.27,1.86),.91,false)
	crate(Vector3(5.63,0,9.37))
	crate(Vector3(6.6,0,9.28))
	crate(Vector3(5.98,.83,9.38),.74)
	barrel(Vector3(-1.39,0,9.72))

const FIRE = Vector3(-4.42,.04,6.76)
func courtyard():
	at(FIRE)
	for i in 13:
		var a := i*TAU/13.
		ball(Vector3(sin(a)*.75,.09,cos(a)*.75),Vector3(.42,rand(.24,.45),.34),pick(["544439","70685b","625a46"]))
	post(Vector3(0,.085,0),.61,.12,"242125")
	for i in 7:
		var a := i*TAU/7.
		bar(Vector3(sin(a)*.58,.21,cos(a)*.58),Vector3(0,.57,0),.1,BEAM)
		post(Vector3(sin(a)*.25,.25,cos(a)*.25),.132,.27,"ff6416","glow")
	light(Vector3(0,.91,0),4.21,6.55,Color("ff8526"),true)
	for i in [-1,1]:
		bar(Vector3(i*2.15,.22,-.92),Vector3(i*2.15,.22,.92),.245,"684636")
		for s in [-1,1]: bar(Vector3(i*2.15,.22,s*.92),Vector3(i*2.15,.22,s*.93),.19,"b48c59")
	at(Vector3(-16.4,0,5))
	for i in 21:
		box(Vector3((i-12)*.36,.039,0),Vector3(.345,.2,rand(1.93,2.13)),pick(TIMBER))
	for z in [-.85,.85]:
		for x in [-4.25,-2.14,0.,2.52]:
			post(Vector3(x,-.78,z),.11,2.38,BEAM)
			post(Vector3(x,.26,z),.12,.11,BOLT)
	crate(Vector3(-3.49,.14,.24),.71)
	at()


func wreck():
	at(Vector3(9.49,0,14.01),-2.27)
	pivot.basis=pivot.basis*Basis.from_euler(Vector3(.026,0,-.071))
	var paint := "985338"
	var glass := "243336"
	box(Vector3(0,.54,0),Vector3(1.86,.52,4.52),paint,"steel")
	box(Vector3(0,.94,1.58),Vector3(1.82,.38,1.34),paint,"steel")
	box(Vector3(0,.86,.27),Vector3(1.85,.56,1.35),paint,"steel")
	box(Vector3(0,1.46,.21),Vector3(1.68,.74,1.08),glass,"steel")
	box(Vector3(0,1.89,.2),Vector3(1.91,.132,1.23),"737267","steel")
	box(Vector3(0,1.47,.79),Vector3(.064,.78,.09),BEAM,"steel")
	box(Vector3(0,.79,2.25),Vector3(.91,.42,.072),IRON,"steel")
	box(Vector3(0,.45,2.31),Vector3(2.,.19,.25),BOLT,"steel",Vector3(0,.03,.063))
	box(Vector3(0,.93,-2.16),Vector3(1.81,.61,.12),RUST,"steel")
	for i in 5: box(Vector3(0,.65+i*.067,2.296),Vector3(.85,.024,.051),BOLT,"steel")
	for s in [-1,1]:
		for z in [-1.57,1.57]:
			bar(Vector3(s*.78,.43,z),Vector3(s*1.065,.43,z),.454,"232220")
			bar(Vector3(s*1.067,.43,z),Vector3(s*1.083,.43,z),.224,BOLT,"steel")
			bar(Vector3(s*1.085,.43,z),Vector3(s*1.10,.43,z),.113,IRON,"steel")
			box(Vector3(s*.94,.96,z),Vector3(.24,.12,.97),RUST,"steel")
		for z in [-.38,.79]:
			box(Vector3(s*.856,1.44,z),Vector3(.112,.85,.132),paint,"steel")
		box(Vector3(s*.91,.96,-1.31),Vector3(.12,.6,1.78),paint,"steel")
		box(Vector3(s*.68,.87,2.27),Vector3(.31,.22,.069),"d1b07e","steel")
		box(Vector3(s*.93,.92,.21),Vector3(.05,.2,1.13),"c2935b")
		box(Vector3(s*.99,1.,-.12),Vector3(.084,.07,.224),BOLT,"steel")
		box(Vector3(s*1.076,1.29,.68),Vector3(.31,.2,.11),IRON,"steel")
	crate(Vector3(.39,.8,-1.36),.67)
	barrel(Vector3(-.36,.8,-1.76))
	at()


func masonry(width:float,depth:float,h:float):
	var old:=pivot
	for side in 4:
		var w:=width if side%2==0 else depth
		var z:float=(depth if side%2==0 else width)*.5
		for row in 2:
			var start:float=-w*.5
			while start<w*.5-.01:
				var span:=minf(rand(.47,.98),w*.5-start)
				if span>.045:
					box(Vector3(start+span*.5,(row+.48)*h*.5,z),Vector3(span-.024,h*.46,rand(.05,.13)),pick(["6d6658","847968","756c5b","625954","8b8272"]))
				start+=span
		pivot.basis=pivot.basis.rotated(Vector3.UP,PI/2)
	pivot=old

func ivy(x:float,z:float,h:float):
	for j in 6:
		var prev:=Vector3(x+rand(-.12,.12),.04,z)
		var count:=rng.randi_range(6,17)
		for i in count:
			var p:=prev+Vector3(rand(-.076,.071),h/17.,rand(-.017,.015))
			bar(prev,p,.011,"574c2e")
			var s:=1. if i%2 else -1.
			var tip:=p+Vector3(.108*s,-.113,.09)
			var col:Color=Color(pick(["596538","7c8031","526230","43512d","869441"]))
			var centre:=p.lerp(tip,.42)+Vector3.BACK*.045
			for r in [-1,1]:
				var mid:=p.lerp(tip,.38)+Vector3(.066*r,.061*s*r,.012)
				face(p,mid,centre,col,"needles")
				face(centre,mid,tip,col*.88,"needles")
			prev=p

func cabin_details(blue:bool):
	masonry(5.4,4.35,.405)
	var green:="3d5551" if blue else "526154"
	for s in [-1,1]:
		var x:float=s*2.35
		for k in 6:
			box(Vector3(x,1.52+.171*k,2.238),Vector3(.256,.148,.065),green,"matte",Vector3(.19,0,0))
		for y in [1.45,2.46]:
			box(Vector3(x,y,2.289),Vector3(.304,.062,.1),BEAM)
		# Porch bracing and a bolted corner strap.
		beam(Vector3(s*1.12,2.09,3.03),Vector3(s*.61,2.83,3.03),.095,.087,"63452c")
		for y in [.29,2.14,2.73]:
			post(Vector3(s*1.12,y,3.03),.092,.101,IRON,"steel")
		for y in [.71,2.92]:
			box(Vector3(s*2.51,y,2.08),Vector3(.23,.135,.098),RUST,"steel")
	# Eaves connect to the rain barrel by a crooked downspout.
	var bends:=[Vector3(-2.61,2.935,2.557),Vector3(-2.61,2.69,2.557),Vector3(-2.61,2.39,2.25),Vector3(-2.61,1.49,2.25),Vector3(-2.27,1.17,2.61),Vector3(-2.11,1.09,2.68)]
	for i in bends.size()-1:
		bar(bends[i],bends[i+1],.071,"51574d","steel")
		ball(bends[i],Vector3.ONE*.164,"785141","steel")
	# A shallow herb box under the shutter.
	var tray:=Vector3(1.667,1.26,2.31)
	box(tray,Vector3(1.04,.216,.331),"744932")
	box(tray+Vector3.UP*.11,Vector3(.976,.027,.275),"312921")
	for x in [-.42,.42]:
		box(tray+Vector3(x,0,.165),Vector3(.052,.24,.055),IRON,"steel")
	for i in 23:
		var p:=tray+Vector3(rand(-.46,.46),.1,rand(-.12,.12))
		var tip:=p+Vector3(rand(-.081,.081),rand(.087,.27),rand(-.09,.096))
		bar(p,tip,.01,"526229")
		ball(p.lerp(tip,.65),Vector3(.176,.061,.099),pick(["617834","8b8d3c","46582e"]),"leaves",Vector3(.39,i*.73,.36))
		if i%2: ball(tip,Vector3(.078,.06,.076),pick(["e2ad4e","c76329","eddaaf"]),"leaves")
	ivy(2.6,2.22,2.82)
	ivy(-2.48,2.29,1.36)
	var saved:=pivot
	pivot.basis=pivot.basis.rotated(Vector3.UP,PI/2)
	ivy(-1.26,2.69,2.61)
	for x in [-1.58,-1.03]:
		box(Vector3(x,1.97,2.62),Vector3(.49,1.17,.085),pick(TIN),"steel")
		for y in [1.53,2.41]:
			bar(Vector3(x,y,2.67),Vector3(x,y,2.69),.04,BOLT,"steel")
	pivot=saved

func hq_details():
	masonry(8.64,6.84,.6)
	# Faded enamel plate, lit by a narrow hood above the entrance.
	var pos:=Vector3(0,3.62,4.815)
	box(pos,Vector3(2.54,.56,.117),"263b3b","steel")
	for y in [-.241,.241]: box(pos+Vector3(0,y,.065),Vector3(2.49,.022,.036),"caa269")
	var signboard:=Label3D.new()
	signboard.font_size=96
	signboard.text="S E K T O R   0 7"
	signboard.modulate=Color("f1ddb1")
	signboard.outline_size=0
	signboard.pixel_size=.00331
	signboard.position=pivot*(pos+Vector3.BACK*.078)
	root.add_child(signboard)
	for x in [-1.15,1.15]:
		bar(pos+Vector3(x,-.29,0),pos+Vector3(x,-.51,-.22),.05,IRON,"steel")
		for y in [-.15,.15]:
			bar(pos+Vector3(x,y,.06),pos+Vector3(x,y,.096),.032,BOLT,"steel")
	for s in [-1,1]:
		# External service conduits, corner gussets and ventilation slats.
		var x:float=s*3.48
		for j in 2:
			var a:=Vector3(x+s*(j*.16-.087),.41,3.68)
			bar(a,a+Vector3.UP*3.56,.058,IRON,"steel")
			for y in [.66,1.71,2.41,3.12]:
				post(a+Vector3.UP*y,.073,.061,BOLT,"steel")
		for i in 9:
			box(Vector3(s*2.25,.84+.084*i,3.425),Vector3(1.12,.053,.13),"394341","steel",Vector3(.23,0,0))
		for y in [1.77,3.55]:
			box(Vector3(x,y,3.75),Vector3(.542,.103,.08),RUST,"steel")
		for i in 5:
			var y:=2.17+i*.156
			box(Vector3(s*2.99,y,3.55),Vector3(.084,.101,.048),"bc8e49","matte",Vector3(0,0,.37))
	ivy(-3.92,3.64,2.73)
	ivy(3.13,3.58,1.66)
	for x in [-3.61,-2.61]:
		crate(Vector3(x,4.29,2.36),.774)
	for i in 12:
		var p:=Vector3(-4.2+i*.76,4.164,3.601)
		bar(p,p+Vector3.BACK*.047,.049,BOLT,"steel")
	# Bolted repairs to the canopy.
	for i in 14:
		box(Vector3((i-6.5)*.212,3.486,4.),Vector3(.033,.025,1.68),"778078","steel",Vector3(.22,0,0))
