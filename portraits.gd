extends "res://sculpt.gd"
## Heads look down local +Z, in millimetres. Each resident has a permanent
## silhouette, independent of whatever clothes their current job gives them.
# width, height, chin, eye spacing, eye width and height, iris, brow, nose, smile.
const LIKENESS=[
	[1.00,1.00,1.08,65.,31.,18.,"77a7ad",10.,1.06,50.], # Jonas
	[.96,.97,.94,66.,35.,23.,"ab7337",6.,.89,57.], # Mara
	[.94,1.03,.96,62.,33.,20.,"678473",8.,.98,44.], # Deniz
	[1.04,1.01,1.12,66.,31.,17.,"b47148",11.,1.15,47.], # Ben
	[.98,.96,1.03,66.,35.,22.,"569290",6.,.87,52.], # Leni
	[1.01,1.05,1.07,65.,30.,17.,"758e96",11.,1.19,50.], # Oskar
	[.97,1.06,.95,66.,32.,18.,"65907a",8.,1.04,46.], # Silas
	[.95,1.01,.92,63.,34.,20.,"7297a9",7.,.95,46.], # Juna
	[.99,.97,.95,66.,34.,22.,"9c7042",7.,.92,53.], # Nele
	[.95,1.00,1.,64.,34.,21.,"76a090",8.,.95,51.] # Theo
]
# Height, half-width, depth, centre of the transverse section.
const CHEEKS=[
	[-7,1,1,64],[0,43,59,64],[9,73,79,56],[24,96,98,46],
	[43,119,113,36],[58,130,124,30],[71,140,132,27],[83,147,138,22],
	[96,155,145,17],[108,160,150,13],[119,164,154,10],[129,166,156,8],
	[138,167,157,7],[147,167,158,6],[155,167,159,5],[164,167,160,5],
	[172,167,161,4],[180,167,162,4],[189,167,162,4],[199,167,163,3],
	[209,168,164,3],[221,169,165,3],[236,171,166,1],[258,171,169,-3],
	[280,167,165,-5],[307,157,156,-8],[332,141,137,-9],[355,117,112,-11],
	[374,79,81,-11],[383,44,47,-10],[388,.1,.1,-10]
]
var _likeness:Array
var _face_profile:Array
var _skin:Color
var _rose:Color
var _crease:Color
var _eye_x:float

func _front_detail(u:float,y:float)->float:
	var cheek:=hollow(u-91.,y-126.,42.,29.)
	var socket:=hollow(u-_eye_x,y-172.,39.,28.)
	var brow:=hollow(u-_eye_x,y-211.,45.,12.)
	var bridge:=hollow(u,y-160.,16.,36.)
	var chin:=hollow(u,y-35.,54.,19.)
	var lips:=hollow(u,y-76.,48.,20.)
	var dimple:=hollow(u-49.,y-84.,10.,11.)
	return 9.*cheek-6.*socket+4.*brow+11.*bridge+7.*chin+4.*lips-3.*dimple

func _skin_z(x:float,y:float)->float:
	var section:=0
	while section<_face_profile.size()-2 and y>_face_profile[section+1].x:
		section+=1
	var a:Vector4=_face_profile[section]
	var b:Vector4=_face_profile[section+1]
	var row:=a.lerp(b,clampf((y-a.x)/(b.x-a.x),0.,1.))
	return row.w+row.z*pow(maxf(0.,1.-pow(absf(x/row.y),2.3)),1./2.3)+_front_detail(absf(x),y)

func _on_face(x:float,y:float,offset:=0.)->Vector3:
	return v(x,y,_skin_z(x,y)+offset)

func _face_shell(id:int):
	_face_profile=[]
	var base:=vertices.size()
	var segments:=38
	for ring in CHEEKS:
		var y:=float(ring[0])
		var radius:=float(ring[1])*lerpf(_likeness[2],1.,smoothstep(20.,136.,y))
		_face_profile.append(Vector4(y,radius,ring[2],ring[3]))
		for i in segments:
			var a:=TAU*i/segments
			var x:=radius*sin(a)
			var u:=absf(x)
			var z:=float(ring[3])+float(ring[2])*power(1.-pow(absf(sin(a)),2.3),1./2.3)*signf(cos(a))
			var shade:=.63+.37*smoothstep(-3.,68.,y)
			var pigment:=_skin
			if cos(a)>0.:
				var fx:=smoothstep(.0,.40,cos(a))
				var cheek:=hollow(u-100.,y-126.,37.,25.)*fx
				var socket:=hollow(u-_eye_x,y-175.,41.,29.)*fx
				var mouth:=hollow(u,y-74.,47.,13.)
				var temple:=hollow(u-150.,y-181.,27.,71.)
				z+=_front_detail(u,y)*fx
				shade*=1.-.24*socket-.13*mouth-.11*temple-.18*smoothstep(227.,302.,y)
				pigment=pigment.lerp(_rose,.85*cheek+.29*mouth)
				pigment=pigment.lerp(_crease,.43*socket)
				if id in [6,9]:
					pigment=pigment.lerp(Color("523831"),(.18 if id==6 else .08)*(1.-smoothstep(54.,107.,y-u*.23)))
			emit(v(x,y,z),Vector3.UP,pigment.srgb_to_linear(),SKIN,shade)
		if _face_profile.size()>1: join_rings(base+(_face_profile.size()-2)*segments,segments)
	for k in range(base+segments,vertices.size()-segments):
		var j:=(k-base)%segments
		var cross:=vertices[k+1 if j<segments-1 else k+1-segments]-vertices[k-1 if j else k-1+segments]
		normals[k]=cross.cross(vertices[k+segments]-vertices[k-segments]).normalized()

func survivor(head:Node3D,id:int,skin:String,hair:String,c:String)->Node3D:
	_likeness=LIKENESS[id]
	_skin=Color(skin)
	_rose=_skin.lerp(Color("b65140"),.35)
	_crease=_skin.lerp(Color("6a2725"),.6)
	_eye_x=_likeness[3]
	_face_shell(id)
	for side in [-1,1]:
		var s:=float(side)
		oval(v(164*s,139,3),v(34,49,26),_rose,SKIN,-s*.2)
		oval(v(178*s,141,21),v(16,28,12),_crease,SKIN,0,0,8)
		oval(v(174*s,128,28),v(10,15,7),_rose,SKIN,0,0,7)
		if id in [1,4,7]: oval(v(177*s,100,22),v(9,10,9),"d3ab64",BRASS,0,0,7)
		if id in [0,2,4,7,9]:
			for i in (9 if id in [2,4] else 4):
				var x:=s*rng.randf_range(76.,127.)
				var y:=rng.randf_range(108.,131.)
				var r:=rng.randf_range(1.35,3.2)
				oval(_on_face(x,y),v(r,r*.85,r),_crease,SKIN,0,0,6)
		var dy:float=6. if side<0 and id in [1,2,6,9] else 0.
		var slope:float=[-3.,-4.,-7.,2.,-3.,-5.,1.,5.,-4.,-7.][id]
		var w:float=_likeness[7]
		stroke([_on_face(s*26,215.+dy-slope,2.),_on_face(s*47,221.+dy-slope,4.),
			_on_face(s*71,226.+dy,5.),_on_face(s*93,226.+dy+slope,4.),
			_on_face(s*115,218.+dy+slope,3.),_on_face(s*129,211.+dy+slope)],
			[w*.43,w,w*.96,w*.79,w*.45,.45],tint(hair,-.09),LOCK,9)
		if id==7 and side==1:
			stroke([_on_face(111,241,4.),_on_face(100,227,11.),_on_face(93,211,4.)],[.4,2.4,.4],tint(skin,.16),SKIN)
		if id==5:
			for i in 2:
				stroke([_on_face(104*s,166-i*4),_on_face(114*s,168-i*8),_on_face(126*s,170-i*12)],[.7,1.3,.1],_crease,SKIN,5)
	# The nose tip turns into the upper lip, the bridge is part of the shell.
	var n:float=_likeness[8]
	loft([[99,1,1,155],[106,13*n,12,171],[111,20*n,18*n,176],[118,24*n,22*n,177],
		[126,22*n,22*n,176],[136,17*n,17*n,174],[151,14,13,170],[180,10,9,163],[191,1,1,156]],_skin.lerp(_rose,.31),SKIN,1.,16)
	for s in [-1,1]:
		oval(v(18*s*n,113,172),v(11*n,9,12),_rose,SKIN,0,0,8)
		oval(v(15*s*n,108,181),v(5.5,2.6,5),_crease,SKIN,0,0,6)
	if id in [0,3,5]: _whiskers(id,hair)
	_smile(id)
	_cut(id,hair,c)
	head.scale=Vector3(_likeness[0],_likeness[1],1.)*.96
	bake(head)
	# Keep the original blink transform. The sclera, iris and lid rims
	# compress around the same axis instead of sliding across one another.
	var eyes:=Node3D.new()
	head.add_child(eyes)
	eyes.position.y=.17
	for s in [-1,1]: _paint_eye(s,id,hair)
	bake(eyes)
	return eyes

func _eye_point(s:int,x:float,y:float,depth:=0.)->Vector3:
	var h:float=_likeness[5]
	var w:float=_likeness[4]
	var xp:=s*(_eye_x+x)
	var yp:=170.+y+.06*x
	var z:=_skin_z(xp,yp)+5.+8.*(1.-x*x/(w*w)-y*y/(h*h))
	return v(xp,yp-170.,z+depth)

# Nested concentric rings on a convex cornea. Ring colours make the pupil,
# the amber/green iris texture and the dark limbal rim part of the same mesh.
func _paint_eye(s:int,id:int,hair:String):
	var h:float=_likeness[5]
	var w:float=_likeness[4]
	var iris:=Color(_likeness[6])
	var start:=vertices.size()
	var seg:=20
	var rings:=[.001,.40,.44,.58,.69,.73,.77,.79,.97,1.]
	var shades:=[Color("191215"),Color("191215"),iris.darkened(.26),iris.darkened(.12),iris.darkened(.08),Color("3b2a25"),Color("382621"),Color("f6e5cb"),Color("d9b8a6"),_crease]
	for j in rings.size():
		var r:float=rings[j]
		for k in seg:
			var a:=TAU*k/seg
			var dx:=sin(a)
			var dy:=cos(a)
			var x:float=r*dx*(h*1.10 if j<8 else w)+(-2. if j<8 else 0.)
			var y:=r*dy*h*(1.09 if j<8 else 1.)
			var p:=_eye_point(s,x,y)
			var normal:=v(p.x*.0023+s*x*.015,y*.034,1.)
			var brightness:=1.-.45*maxf(0.,dy*r)
			if j in [2,3,4]: brightness*=.76-.56*dy+.16*sin(a*13.)
			emit(p,normal,shades[j].srgb_to_linear(),EYE,brightness)
		if j>0: join_rings(start+(j-1)*seg,seg)
	# The ring path starts at twelve o'clock; mirrored heads need opposite winding.
	if s<0:
		for i in range(indices.size()-(rings.size()-1)*seg*6,indices.size(),3):
			var first:=indices[i]
			indices[i]=indices[i+1]
			indices[i+1]=first
	for top in [true,false]:
		var path:=[]
		for i in 13:
			var a:=PI*float(i)/12.
			path.append(_eye_point(s,-cos(a)*w,sin(a)*h*(1. if top else -1.),.9))
		stroke(path,[1.,2.,3.,3.8,4.,4.,4.7,4.8,4.7,4.4,4.,3.,1.] if top else [1.,2.,2.,2.,2.5,2.5,2.5,2.5,2.5,2.,2.,2.,1.],tint(hair,-.4) if top else _crease,LOCK if top else SKIN,6)
	if id in [1,4,7,8]:
		stroke([_eye_point(s,w*.74,h*.67,3.),_eye_point(s,w*.94,h*.37,3.),_on_face(s*(_eye_x+w+9.),182.,4.)-v(0,170,0)],[1.,4.4,.5],tint(hair,-.52),LOCK)
	oval(_eye_point(s,-2.-s*5,h*.37,2.),v(4.3,4.7,2.6),"fff8e7",SHINE,0,0,8)

func _smile(id:int):
	var w:float=_likeness[9]
	var happy:=id in [1,2,4,8,9]
	var path:=[]
	var lower:=[]
	for i in 13:
		var t:=(i-6.)/6.
		var y:=72.+t*t*(15. if happy else 9.)+t*(4. if id in [2,6,7,9] else 1.)
		path.append(_on_face(t*w,y,3.))
		lower.append(_on_face(t*w,y-8.*(1.-t*t),2.))
	stroke(lower,[.5,1.8,2.2,3.,4.,5.,5.6,5.,4.,3.,2.2,1.8,.5],_rose,SKIN)
	stroke(path,[1.5,3.,3.,3.5,4.,4.1,4.3,4.1,4.,3.5,3.,3.,1.5],"662e28")
	if id in [1,9]:
		stroke(path.slice(2,11),[1.,2.,2.7,3.3,3.6,3.3,2.7,2.,1.],"ffe3bb",SKIN)
	for j in [0,12]: oval(path[j],v(3.,4.,2.),_crease,SKIN,0.,0.,6)

func _whiskers(id:int,hair:String):
	var extra:=27. if id==5 else 13. if id==3 else 0.
	loft([[-27-extra,1,1,102],[-20-extra,51,54,94],[3,89,81,85],[32,126,112,58],[47,138,122,43],[57,139,123,33],[76,137,123,19],[109,108,93,0],[128,1,1,0]],hair,LOCK,.76,22)
	for s in [-1,1]:
		stroke([v(159*s,174,43),v(148*s,110,82),v(125*s,68,107),v(71*s,29,137),v(6*s,16,146)],[12,20,25,26,21],hair,LOCK)
		for k in 6:
			var x:float=s*(11+k*15)
			stroke([v(x,54,154-k*3),v(x*.92,25,163-k*3),v(x*.79,4,162-k*3),v(x*.67,-21-extra+rng.randf_range(0,20),133-k*3)],[4,10,9,1],tint(hair,rng.randf_range(-.05,.08)),LOCK)
		var tip:=101. if id==5 else 84.
		stroke([v(s*3,96,171),v(s*26,95,173),v(s*54,88,164),v(s*80,tip,143)],[10,15,14,1],tint(hair,.044),LOCK)

func _daisy(at:Vector3,scale:float,petal:String):
	for i in 8:
		var a:=i*TAU/8.
		oval(at+v(sin(a)*24,cos(a)*24,-3*(i%2))*scale,v(11,24,8)*scale,petal,CLOTH,-a,0,7)
	oval(at+v(0,0,8)*scale,v(17,17,11)*scale,"d68d1a",CLOTH,0.,0.,9)

func _field_hat(id:int):
	# Lift the front edge so the brim shades the forehead, leaving the eyes
	# readable. A round straw crown and a pinched felt crown share the cut.
	var straw:=id==4
	var cloth:="d6a558" if straw else "204e55"
	var band:="30605c" if straw else "653820"
	var brim:=288 if straw else 259
	var turn:=Basis(Vector3.BACK,.065 if straw else -.095)*Basis(Vector3.RIGHT,-.074)
	var centre:=v(0,296,-6)
	loft([[-11,154,158,0,0,.49],[-3,brim-6,brim-15,0,0,.69],
		[7,brim,brim-8],[14,brim-12,brim-20],[22,177,183]],cloth,CLOTH,.93,28,turn,centre)
	loft([[8,196,206],[36,203,209],[91,181,190,-9],
		[130,146,153,-18,14 if straw else -21],[141,96,116,-23],[143,4,3,-23]],
		cloth,CLOTH,1. if straw else .76,24,turn,centre)
	loft([[19,195,202],[24,207,214],[56,201,207,-2],[63,186,192,-3]],band,CLOTH,.79,24,turn,centre)
	loft([[29,209,216],[37,208,215]],"ead59b" if straw else "d89843",CLOTH,.79,24,turn,centre)
	if straw:
		for i in 3:
			var r:=brim-22-i*20
			loft([[14+i*2,r,r-8],[17+i*2,r-5,r-13]],"b57c38",CLOTH,.93,28,turn,centre)
		for i in 2:
			oval(turn*v(157-i*67,71+i*6,151+i*51)+centre,v(18,45,9),"638441",CLOTH,-.73+1.062*i,0.,8)
		_daisy(turn*v(125,57,185)+centre,.872,"fff1bd")
		_daisy(turn*v(68,51,212)+centre,.531,"ecaa31")
	else:
		# The same mountain crest as the colony's patrol tabards.
		pad(turn*v(0,44,213)+centre,v(26,26,6),"d39e52",BRASS,PI/4.-.095)
		stroke([turn*v(-16,40,221)+centre,turn*v(0,54,221)+centre,turn*v(16,40,221)+centre],[4],"223b39",CLOTH,5)

func _work_helmet():
	loft([[266,176,179],[274,207,208],[302,209,209],[364,191,187,-8],
		[413,137,142,-16],[438,73,92,-17],[441,4,3,-18]],"be7927",CLOTH,.88,24)
	loft([[269,203,208],[275,225,249,21],[289,227,251,21],[298,202,206]],
		"db982e",CLOTH,.86,24,Basis(Vector3.RIGHT,-.044))
	loft([[302,212,212],[325,209,208]],"4a4134",LEATHER,.88,24)
	for s in [-1,1]:
		stroke([v(s*61,336,185),v(s*61,403,132),v(s*60,439,38),v(s*60,438,-65),v(s*61,402,-145),v(s*61,326,-188)],
			[4,14,16,16,14,3],"d99535",CLOTH,7)
	pad(v(0,321,210),v(48,33,13),"3b3931",LEATHER)
	oval(v(0,321,223),v(31,27,9),"b8b9a2",BRASS,0.,0.,12)

func _cut(id:int,hair:String,c:String):
	var hat:=id in [0,2,3,4,6]
	var short:=id in [2,6,9]
	oval(v(0,227,-64),v(178,142 if hat else 171,145),hair,LOCK,0,0,16)
	if not hat: oval(v(0,315,-21),v(180,98,177),hair,LOCK,0,0,16)
	for s in [-1,1]:
		stroke([v(125*s,336,55),v(157*s,274,56),v(159*s,215,58),v(148*s,152,70)],[45,36,23,3],hair,LOCK)
		for i in (4 if hat else 6):
			var drop:=12. if short else 143. if id==8 else 32.
			var root_pos:=v(s*94,356,16-i*17)
			var tip:=v(s*162,186-i*10-drop,61-i*36)
			var cur:=tint(hair,.017*(i%4))
			stroke([root_pos,v(s*139,300,50-i*35),v(s*160,239,74-i*38),tip,tip+v(-17*s,-21,-14)],[22,33,23,29 if id==8 else 9,1],cur,LOCK,7)
		if id==4:
			for j in 9:
				var p:=v(s*(163+13*sin(j*.46)),206-j*26,-62+j*14)
				oval(p,v(38-j,30,39-j),tint(hair,.02*(j%3)),LOCK,s*(.42 if j%2 else -.42),0.,8)
			oval(v(s*154,-8,59),v(31,15,32),"30605c",CLOTH,0,0,8)
			stroke([v(155*s,-6,57),v(161*s,-30,65),v(155*s,-65,86)],[22,30,3],hair,LOCK)
	if id in [0,3]:
		if id==0:
			loft([[271,172,174,-6],[282,202,206,-6],[331,201,200,-12],[370,188,183,-15],[404,154,152,-16],[423,108,115,-18],[434,2,2,-14]],"a56331",CLOTH,.87,24)
			oval(v(0,291,155),v(184,13,134),"5b3928",LEATHER,0,-.055,18)
			oval(v(0,433,-13),v(18,10,17),"452f21",LEATHER,0,0,8)
			for s in [-1,1]: stroke([v(0,434,0),v(s*58,422,111),v(79*s,391,146),v(96*s,328,173),v(94*s,285,182)],[4],"734327",CLOTH,6)
			pad(v(0,338,188),v(40,29,5),"eee1b6",CLOTH,0,.23)
			stroke([v(-26,327,197),v(-9,347,197),v(0,337,197),v(11,350,197),v(27,328,197)],[4],"334849")
		else:
			loft([[245,177,177],[251,203,205],[307,204,205],[321,192,195],[326,187,190],[351,188,190,-7],[396,165,170,-14],[428,130,142,-25],[455,80,97,-47],[469,1,1,-61]],"933c25",CLOTH,.92,24)
			for i in 28:
				var a:=TAU*i/28.
				var d:=v(sin(a),0,cos(a))
				stroke([d*194+v(0,247,0),d*207+v(0,265,0),d*207+v(0,301,0),d*198+v(0,318,0)],[1.,6.,6.,1.],"b15b36",CLOTH,5)
			pad(v(-24,280,207),v(28,20,5),"ce9458",LEATHER)
			stroke([v(-41,274,213),v(-25,290,213),v(-8,274,213)],[3],"52372a")
		return
	if id==1:
		for i in 17:
			var a:=TAU*i/17.
			var p:=v(sin(a)*139,287+18*sin(a*3.),cos(a)*139-6)
			oval(p,v(56,60,55),tint(hair,.029*(i%3)),LOCK,a,.0,9)
		loft([[313,183,187,-8],[328,202,203,-11],[370,188,190,-25],[390,157,173,-36],[395,137,156,-47]],"b74e2a",CLOTH,.87,22,Basis(Vector3.BACK,.065))
		stroke([v(-141,330,134),v(-89,340,181),v(0,355,191),v(96,368,162),v(149,369,106)],[3,6,6,6,2],"efbb6c",CLOTH,6)
		oval(v(0,417,-104),v(114,84,118),hair,LOCK)
		for i in 16:
			var a:=TAU*i/16.
			var p:=v(sin(a)*86,443+40*sin(4*a),cos(a)*83-110)
			oval(p,v(43,54,46),tint(hair,.033*(i%3)),LOCK,a,.0,8)
		# Gather the head scarf above the ear. The same gold thread runs
		# through the braid and the stitched diamonds along the border.
		for j in 7:
			var a:=(j-3)*.214
			var x:=203.*sin(a)
			var p:=v(x,333+x*.065,206.*cos(a)-8)
			pad(p,v(7,7,5),"ffcf61",CLOTH,PI/4.)
		for s in [-1,1]:
			stroke([v(-149,321,121),v(-187,319+s*26,114),v(-227,316+s*49,88)],[19,27,6],"a94528",CLOTH)
		_daisy(v(-148,327,142),.993,"ffdb8d")
		_daisy(v(-95,334,179),.554,"f4e4ae")
		return
	if id==9:
		for i in 16:
			var a:=TAU*i/16.
			var p:=v(sin(a)*125,342+18*sin(a*3.),cos(a)*117-6)
			oval(p,v(59,75,61),tint(hair,.03*(i%3)),LOCK,a,.0,9)
		for s in [-1,1]:
			stroke([v(s*132,313,155),v(s*186,304,58),v(s*186,299,-71),v(s*102,289,-165)],[15],c,CLOTH)
			oval(v(s*71,319,165),v(68,62,47),"472d1c",LEATHER)
			oval(v(s*71,323,193),v(62,58,27),"b8864e",BRASS)
			oval(v(s*71,327,205),v(53,49,26),"294e57",EYE,0,0,18)
			stroke([v(55*s,362,222),v(76*s,363,224),v(98*s,353,222)],[1,4,1],"a0cbc7",SHINE)
		stroke([v(-19,321,183),v(0,331,180),v(19,321,183)],[12],c,CLOTH)
		return
	if id in [4,6]: _field_hat(id)
	elif id==2: _work_helmet()
	else: _swept_hair(id,hair)
	if id==2:
		var pencil:=[v(178,132,-57),v(184,189,22),v(183,225,78)]
		stroke(pencil,[7],"dca331",CLOTH,6)
		stroke([pencil[2],v(183,233,90)],[7,1],"e0c493",CLOTH,6)
		stroke([pencil[0],v(176,126,-65)],[7],"784231",LEATHER)
	elif id==6:
		for s in [-1,1]:
			var rim:=[]
			for j in 21:
				var a:=j*TAU/20.
				rim.append(v(s*(67+48*sin(a)),170+38*cos(a),196-13*sin(a)))
			stroke(rim,[4.7],"5d3925",LEATHER,6)
			stroke([v(115*s,180,183),v(s*152,182,117),v(s*175,176,3)],[4.5],"b48751",BRASS,6)
			oval(v(s*115,181,183),v(6,7,5),"d8ac79",BRASS,0.,0.,6)
		stroke([v(-19,171,207),v(0,177,211),v(19,171,207)],[4.7],"5d3925",LEATHER)
	elif id==7:
		loft([[269,177,177],[275,203,202],[290,206,204],[308,204,205],[329,199,204],[338,187,190],[341,158,162,-7]],"20505a",CLOTH,.84,24)
		loft([[280,207,206],[294,208,207]],"e6a848",CLOTH,.84,24)
		oval(v(0,395,-146),v(75,62,67),"bb672d",CLOTH)
		for i in 9:
			var x:=float(i-4)
			stroke([v(x*9,380,-134),v(x*17,441,-201),v(x*20,419,-268),v(x*16,322,-281),v(x*11,243,-251),v(57+x*5,165+absf(x)*13.,-232)],[14,27,24,21,16,2],tint(hair,.024*(i%3)),LOCK)
		# Two tails coming off the headband echo the patrol's ochre hems.
		oval(v(-186,297,-74),v(41,36,47),"bc662a",CLOTH,.28,0,9)
		stroke([v(-190,295,-74),v(-207,263,-114),v(-219,228,-168),v(-206,204,-224)],[20,25,20,2],"d29840",CLOTH,7)
		stroke([v(-192,290,-74),v(-226,307,-113),v(-231,297,-170)],[17,21,2],"d29840",CLOTH,7)

func _swept_hair(id:int,hair:String):
	# Broad swept volume, then finer grouped ridges that follow its curvature.
	var flip:=1. if id in [5,7] else -1.
	for i in 7:
		var j:=i*1.
		var arc:=[v(112-j*13,301+j*14,94-j*16),v(84-j*19,303+j*15,139-j*6),
			v(51-j*22,293+j*15,152-j*7),v(7-j*23,277+j*14,166-j*11),
			v(-44-j*18,268+j*10,159-j*13),v(-82-j*15,255+j*7,141-j*15),v(-115-j*10,230-j*6,108-j*12)]
		for k in arc.size(): arc[k].x*=flip
		var shade:=.13 if id==5 and i%3==0 else .015*(i%4)
		stroke(arc,[25,37,35,29,25,19,3],tint(hair,shade),LOCK,9)
		for k in arc.size(): arc[k]+=v(0,4,[24,36,35,29,24,18,0][k])
		stroke(arc,[1,2,3,2,2,1,1],tint(hair,shade+.074),LOCK,5)
	stroke([v(98*flip,320,99),v(117*flip,295,122),v(142*flip,251,104),v(142*flip,204,88)],[22,32,18,1],hair,LOCK,9)

# Upper skull in millimetres. Lowering each lateral cheek and shaping
# the orbital cavities directly into one grid keeps the profile continuous.
# At each height: half-width, front plane, occipital plane.
const CRANIUM=[
	[40.,53.,92.,-44.],[47.,56.,92.,-50.],[55.,57.,88.,-63.],
	[63.,59.,84.,-76.],[72.,62.,83.,-88.],[81.,66.,83.,-94.],
	[90.,69.,82.,-98.],[99.,68.,80.,-102.],[107.,67.,80.,-105.],
	[115.,66.,82.,-106.],[123.,68.,86.,-107.],[131.,69.,85.,-106.],
	[141.,72.,83.,-105.],[152.,74.,81.,-103.],[163.,75.,79.,-100.],
	[174.,74.,75.,-96.],[185.,71.,69.,-91.],[196.,65.,61.,-84.],
	[206.,56.,51.,-76.],[216.,43.,37.,-61.],[223.,28.,21.,-43.],
	[227.,14.,7.,-25.],[228.,.1,-9.,-9.2]]
const JAW_HINGE=Vector3(0.,63.,8.)
const GAUNT=Color("414a49")
const BRUISE=Color("574243")
const LIP=Color("463132")

func hollow(x:float,y:float,w:float,h:float)->float:
	return exp(-(x*x/(w*w)+y*y/(h*h)))

func upper_face(id:int,skin:String,kind:String):
	var base:=vertices.size()
	var col:=Color(skin)
	# Subdivide the orbit area only. The broad upper vault is smooth using
	# the control sections alone, which saves geometry for each wave.
	var side_count:=40
	var i:=0
	for row in (CRANIUM.size()-1)*2+1:
		if row%2==1 and (row<8 or row>23): continue
		var low:Array=CRANIUM[row/2]
		var high:Array=CRANIUM[mini(row/2+1,CRANIUM.size()-1)]
		var f:float=(row%2)*.5
		var h:=lerpf(low[0],high[0],f)
		var rx:=lerpf(low[1],high[1],f)
		var front:=lerpf(low[2],high[2],f)
		var back:=lerpf(low[3],high[3],f)
		for j in side_count:
			var a:=TAU*j/side_count
			var x:=rx*sin(a)
			var u:=absf(x)
			var y:=h
			var z:float=(front+back)*.5+(front-back)*.5*power(cos(a),.78)
			var shade:=.98
			var color:=col
			var lobe:=hollow(x-39.,h-164.,30.,35.)*smoothstep(.0,.43,cos(a))
			if kind=="brute":
				x*=1.+.14*smoothstep(103.,142.,h)+.13*(1.-smoothstep(49.,85.,h))
				z+=9.*lobe
			elif kind=="runner":
				x*=.87+.13*smoothstep(56.,95.,h)
				z-=smoothstep(136.,217.,h)*14.
			x+=smoothstep(126.,211.,h)*(8. if id%2==0 else -7.)
			color=color.lerp(Color("645354" if id%2 else "818454"),lobe*.73)
			if cos(a)>.02:
				var fx:=smoothstep(.02,.42,cos(a))
				var dy:=y-106.-x*.025*(1.-2.*(id%2))
				var orbit:=hollow(u-31.,dy,23.,15.)
				var socket:=hollow(u-31.,dy,29.,24.)
				var under:=hollow(u-32.,dy+11.,17.,6.)
				var brow:=hollow(u-29.,dy-15.-u*.052,21.,6.)
				var cheek:=hollow(u-44.,y-88.-u*.085,16.,8.)
				var sunken:=hollow(u-37.,y-69.,13.,14.)
				var fold:=hollow(u-26.+(y-53.)*.52,y-56.,2.8,14.)
				var bridge:=hollow(u,y-88.,7.,21.)
				var mouse:=hollow(u-9.,y-46.,13.,4.)
				z+=fx*(8.*brow-14.*orbit+9.*cheek-14.*sunken-4.*fold+5.*mouse+7.*bridge)
				y+=smoothstep(6.,36.,u)*(1.-smoothstep(40.,66.,h))*4.3
				x+=.9*sin(a*7.+h*.091)*fx
				color=color.lerp(GAUNT,clampf(sunken*.78+socket*.94,0.,1.))
				color=color.lerp(BRUISE,clampf(under*.81+fold*.68,0.,1.))
				color=color.lerp(LIP,mouse*.78)
				shade=clampf(1.+.11*brow+.11*cheek-.68*orbit-.32*sunken-.23*fold-.21*under,.28,1.14)
			if i==0: shade*=.64
			emit(v(x,y,z),Vector3.UP,color.srgb_to_linear(),DECAY,shade)
		if i: join_rings(base+(i-1)*side_count,side_count)
		i+=1
	for k in range(base,vertices.size()-side_count):
		var j:=(k-base)%side_count
		var tangent:=vertices[k+1 if j<side_count-1 else k+1-side_count]-vertices[k-1 if j else k-1+side_count]
		var above:=vertices[k+side_count]-vertices[k-side_count if k>=base+side_count else k]
		normals[k]=tangent.cross(above).normalized()

func infected_face(head:Node3D,id:int,skin:String,rag:String,kind:="walker")->Node3D:
	var bruised:=Color(skin).lerp(BRUISE,.42)
	var deep:=Color(skin).lerp(Color("281f22"),.68)
	var shadow:=Color(skin).lerp(Color("2c3027"),.32)
	var brow:=tint(skin,.065)
	var heavy:=kind=="brute"
	var fast:=kind=="runner"
	var eyes:="e79d44" if fast else ("eaca70" if heavy else "cfdda9")
	upper_face(id,skin,kind)
	for s in [-1,1]:
		var dy:float=s*(2.1 if id%2==0 else -1.6)
		var eye_y:=106.+dy
		var x:float=s*31
		# The entire socket is cool and hollow. The small cloudy iris catches
		# light even when the brow and lashes fall into deep shade.
		var gap:=.72 if s==1 and id%2 else (1.07 if fast else .91)
		oval(v(x,eye_y,62),v(22,16,12),"282d2c",DECAY,s*.18,0.,12)
		oval(v(x,eye_y,70),v(16.,8.7*gap,7.3),"787d68",EYE,s*.13,0.,12)
		oval(v(x-s,eye_y,76),v(7.7,7.2*gap,2.9),eyes,EMBER,0.,0.,12)
		oval(v(x-s,eye_y,78.6),v(2.4,3.1*gap,.72),"373226",EYE,0.,0.,8)
		oval(v(x-3.,eye_y+2.6,79.),v(1.5,1.6,.57),"f5f3d9",SHINE,0.,0.,6)
		stroke([v(s*11,eye_y-2,81),v(s*23,eye_y+4.5*gap,78),v(s*31,eye_y+7*gap,76),v(s*39,eye_y+8*gap,73),v(s*51,eye_y+4,62)],[.6,2.3,2.5,2.,.4],shadow,DECAY,7)
		stroke([v(s*12,eye_y-4,80),v(s*26,eye_y-8*gap,75),v(s*35,eye_y-8*gap,73),v(s*43,eye_y-5,67),v(s*50,eye_y,61)],[.45,2.,2.,1.,.4],bruised,DECAY,7)
		stroke([v(s*15,eye_y-7,79),v(s*24,eye_y-13,77),v(s*35,eye_y-15,74),v(s*45,eye_y-9,65),v(s*49,eye_y-5,63)],[.4,2.,2.8,1.,.1],shadow,DECAY,6)
		stroke([v(s*7,117+dy,87),v(22*s,120+dy,86),v(34*s,126+dy,81),v(s*44,129+dy,72),v(s*57,127+dy,56)],[2.,8. if heavy else 5.,7.,4.,.2],shadow,DECAY)
		# Sharpened cheek plane and the dark hollow below it.
		stroke([v(27*s,84,86),v(42*s,90,74),v(53*s,93,65),v(68*s,94,23)],[1.,4.7,4.6,.4],brow,DECAY,7)
		stroke([v(s*37,77,69),v(s*47,75,61),v(s*57,83,45)],[1.,4.,.3],deep,DECAY,6)
		# Shell of ear and tendon running down to the jaw.
		oval(v(s*68,87,-8),v(12,24 if s<0 else 21,12),bruised,DECAY,-s*.29)
		oval(v(s*74,89,-1),v(6,14,7),deep,DECAY,-s*.22)
		stroke([v(67*s,104,-4),v(75*s,109,-5),v(81*s,101,-8),v(79*s,89,-7),v(72*s,70,-3)],[1.,3.,3.5,2.6,.7],skin,DECAY)
		stroke([v(s*19,67,86),v(s*24,60,85),v(s*28,49,82),v(s*31,38,77),v(s*34,29,72)],[.2,1.5,2.1,1.4,.15],shadow,DECAY)
		stroke([v(s*49,103,64),v(s*55,102,57),v(s*62,100,47)],[.6,.7,.15],bruised,DECAY)
	# Nasal cartilage. The two sides of the nose have uneven discolouration.
	loft([[57,1,1,90],[60,8,7,92],[64,14,9,92],[68,13,14,93],[73,10,14,92],[79,8,11,91],[90,7,11,87],[104,6,6,84],[114,5,5,82],[121,1,1,82]],bruised,DECAY,.94,16)
	for s in [-1,1]:
		oval(v(s*12,65,91),v(7.,6.,8.),bruised,DECAY)
		oval(v(s*9.5,62.2,98),v(4.,2.,3.),"281e1b",DECAY,s*.29)
	# Fractured pigment follows the temporal ridge down to the cheek.
	for i in 3:
		var y:=138.+i*8.
		var z:=84.-i*1.6
		stroke([v(-48,y-2,z-18),v(-30,y+1,z-6),v(-5,y,z),v(21,y+2,z-3),v(38,y,z-12)],[.15,.85,1.1,.73,.11],shadow,DECAY,6)
		stroke([v(-32,y+2,z-7),v(-12,y+.8,z),v(6,y+2.,z-.3),v(24,y+3,z-5)],[.2,.7,.73,.1],brow,DECAY,5)
	var scar_x:=1 if id%2 else -1
	var crevice:=[v(60*scar_x,175,46),v(51*scar_x,161,61),v(48*scar_x,153,66),v(43*scar_x,146,71),v(47*scar_x,137,69),v(42*scar_x,128,73),v(43*scar_x,124,70)]
	stroke(crevice,[.4,2.5,2.,1.4,1.8,1.,.1],"553832",DECAY)
	for i in 5:
		var x:=rng.randf_range(24.,53.)
		var y:=rng.randf_range(132.,154.)
		var d:=rng.randf_range(1.,3.)
		oval(v(scar_x*x,y,82.-.0069*x*x),v(d,d*1.24,d*.64),shadow,DECAY,0,0,6)
	# Upper and lower teeth follow the dental arch and remain behind lip rims.
	oval(v(0,30,68),v(35,21,21),"211a1b",CLOTH,-.12,0.,12)
	for i in range(-4,5):
		if (i+id)%7==0 and i: continue
		var z:=89.-i*i*.72
		oval(v(i*6.,38.5+i*i*.074,z),v(3.2,5.2+rng.randf_range(-1.,1.),2.6),"cab38a",SKIN,rng.randf_range(-.23,.14),.0,7)
	stroke([v(-32,37,77),v(-24,41,85),v(-8,45,94),v(4,44,96),v(15,43,92),v(28,35,83),v(32,33,78)],[.3,1.8,2.6,2.5,2.,1.9,.4],LIP,DECAY)
	_scalp(id,rag,kind)
	head.scale=v(1.58 if heavy else (1.38 if fast else 1.47),1.31 if heavy else 1.4,1.45)
	bake(head)
	var jaw:=Node3D.new()
	head.add_child(jaw)
	jaw.position=(JAW_HINGE+v(2. if id%2 else -3.,-7. if fast else -3.,0.))*.001
	jaw.rotation.z=(.1 if id%2 else -.13) if not heavy else -.035
	jaw.scale.x=1.17 if heavy else (.89 if fast else 1.)
	loft([[-66,1,1,58],[-62,18,19,57],[-53,31,37,42],[-41,45,45,34],[-29,50,45,34],[-24,47,41,34],[-21,1,1,39]],skin,DECAY,.76,22)
	for s in [-1,1]:
		stroke([v(s*56,19,-9),v(s*50,-16,6),v(s*42,-32,37),v(s*23,-44,61)],[9.,13.,12.,8.],shadow,DECAY,11)
		stroke([v(s*47,-14,40),v(s*40,-27,55),v(s*32,-34,62)],[.3,2.,.2],bruised,DECAY)
	oval(v(0,-29,60),v(33,8,22),"472c26")
	for i in range(-4,5):
		if (i+id)%6==0 and i: continue
		oval(v(i*5.7,-29,76-i*i*.58),v(2.85,4.8,2.25),"b69d79",SKIN,i*.05,0.,6)
	stroke([v(-33,-23,68),v(-16,-32,78),v(3,-34,82),v(19,-31,78),v(31,-26,68)],[.3,2.8,3.3,2.1,.5],LIP,DECAY)
	bake(jaw)
	return jaw

func _scalp(id:int,rag:String,kind:String):
	var hair:String=["392f29","65635b","403829","5e5147"][id%4]
	if id%4==2:
		# Pull the hood over the crown and into its rolled edge. The broadest
		# skull must stay covered even when seen from high above the wearer.
		loft([[-22,95,72,-44],[16,106,82,-48],[96,111,91,-52],[161,111,100,-47],
			[190,108,104,-45],[216,94,105,-38],[235,78,97,-33],[251,57,79,-30],
			[263,27,42,-30],[265,1,1,-30]],rag,CLOTH,.87,18)
		for s in [-1,1]:
			var edge:=[v(0,236,47),v(s*55,219,64),v(s*87,165,48),v(s*86,87,41),v(s*89,-15,14)]
			stroke(edge,[23,23,21,19,34],tint(rag,-.22),CLOTH,9)
			for i in edge.size(): edge[i].z+=21
			stroke(edge,[4,5,5,6,4],tint(rag,.18),CLOTH,6)
			for j in 3:
				stroke([v(s*91,51,-11-j*19),v(s*98,5+j*8,3-j*16),v(s*102,-17+j*9,8-j*16)],[9.,6.,1.],rag,CLOTH,6)
		return
	for s in [-1,1]:
		for i in 8:
			var q:float=i/7.
			var p:=v(s*lerpf(74.,23.,q*q),171.+8*sin(q*PI),22.-126.*q)
			var drop:=rng.randf_range(29.,67.)
			var variation:=tint(hair,rng.randf_range(-.12,.12))
			stroke([p+v(-8*s,18,-2),p,p+v(2*s,-23,-7),p+v(0,-drop,-14)],[1.3,7.,5.,.2],variation,LOCK,6)
	if id%4==1:
		# Exposed crown, mottled temples and a ragged fringe above the ears.
		for i in 8:
			var x:=float(i-4)
			var p:=v(54.+x*3.,185.-x*5.,27.+x*1.1)
			oval(p,v(7.,11.,6.),"888665",DECAY,-.32,0.,6)
		return
	if id%4==3:
		if kind=="brute":
			# Dented ochre work cap.
			loft([[158,76,88,-12],[163,97,113,-13],[173,101,119,-8],[183,90,104,-12],[217,76,85,-12],[244,37,48,-17],[248,3,3,-20]],"98703a",CLOTH,.87,18,Basis(Vector3.BACK,.08))
			stroke([v(-5,179,93),v(-5,227,58),v(-5,248,-13),v(-5,222,-78),v(-5,168,-114)],[3,9,10,9,3],"6a5034",CLOTH)
			return
		# A faded tied headcloth with one loose end.
		loft([[143,69,87,-8],[152,85,101,-9],[177,81,98,-7],[188,70,91,-8]],"8e5732" if kind=="walker" else "40392d",CLOTH,.9,16,Basis(Vector3.BACK,-.08))
		stroke([v(-73,153,-51),v(-94,161,-93),v(-105,118,-116),v(-88,61,-128)],[13,21,14,1],rag,CLOTH,7)
	if kind=="runner":
		for i in 11:
			var z:=float(i*13-91)
			var y:=218.-.005*z*z
			stroke([v(0,y-18,z),v(3,y+13,z-8),v(8,y+27+i%3*8,z-25),v(18,y+32+i%3*9,z-53)],[19,16,10,1],tint(hair,.036*(i%3)),LOCK,7)
		return
	if kind=="brute":
		loft([[161,79,98,-14],[183,82,91,-18],[211,66,79,-19],[228,44,59,-23],[232,2,2,-26]],hair,LOCK,.83,14)
		return
	# Stringy, asymmetrical clumps dragged down over one temple.
	oval(v(4,191,-36),v(71,43,76),hair,LOCK,0,0,14)
	for i in 12:
		var x:float=i*9-44
		var length:=rng.randf_range(43.,89.)+(.15*x if x<0. else .34*x)
		var variation:=tint(hair,rng.randf_range(-.09,.12))
		var p:=v(x,219.-x*x*.005,-24.)
		stroke([p,p+v(7,11,45),p+v(14,-17,79),p+v(19,-38,92.-x*x*.005),p+v(23,-length,108.-x*x*.009)],[6.,12.,10.,7.,.3],variation,LOCK,7)
