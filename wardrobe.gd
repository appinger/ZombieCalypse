extends "res://portraits.gd"
const SOLE="261e1b"
const BOOT="54382a"
const STRAP="78452b"
const BUCKLE="c39755"
const THREAD="d6b37b"
var leg_meshes:={}

# Fabric and skin use separate values. The upper silhouette identifies the
# strain while the cut, missing sleeves and headwear vary within each group.
const THREADBARE={
	"walker":["56644e","405957","6e7055","675450"],
	"runner":["ab4729","91412e","b85b30","853a2c"],
	"brute":["394956","374647","424351","4e5348"]}
const PALLOR={
	"walker":["9fafa1","acb4a1","939f96","9fa998"],
	"runner":["b2b493","adb199","9ba986","afa693"],
	"brute":["909d97","9ba9a4","8a968e","98a495"]}

func _tattered_coat(id:int,kind:String,color:String):
	# A complete skirt with a broken, uneven edge. The longer tails hang
	# behind the thighs. The split in front keeps the footwork visible.
	var length:=234. if kind=="walker" else (104. if kind=="brute" else 60.)
	var base:=vertices.size()
	const N:=36
	loft([[-47,204,147,-7,0,.52],[-38,228,174,-9,0,.66],[-18,231,173,-9,0,.85],
		[46,219,161,-8],[117,189,136,-2],[157,168,122,-1]],color,CLOTH,.87,N)
	for j in N:
		var a:=TAU*j/N
		var tail:=length*(1.-smoothstep(-.36,.88,cos(a)))
		var cut:=tail*(.87+.17*sin(a*3+id))+rng.randf_range(-15.,42.)
		if (j+id)%4==0: cut+=43.
		for i in 4:
			var idx:=base+i*N+j
			var drop:float=cut*[1.,1.,.79,.16][i]
			vertices[idx]+=v(sin(a)*drop*.117,-drop,cos(a)*drop*.13)*.001
			tags[idx].y*=.93+.09*cos(a*7.+id)
	for k in range(base+N,vertices.size()-N):
		var j:=(k-base)%N
		var along:=vertices[k+1 if j<N-1 else k+1-N]-vertices[k-1 if j else k-1+N]
		normals[k]=along.cross(vertices[k+N]-vertices[k-N]).normalized()

func _old_uniform(id:int,kind:String,color:String):
	var faded:=tint(color,.16)
	var dark:=tint(color,-.42)
	if kind=="brute":
		# Lopsided worker's collar, riveted shoulder and a heavy hide bib.
		loft([[310,156,125,-98],[422,257,163,-107],[526,269,184,-87],[598,218,156,-65],[662,138,121,-49],[686,45,34,-42]],color,CLOTH,.87,16)
		var side:=1 if id%2 else -1
		var p:=v(side*225,514,0)
		var turn:=Basis(Vector3.BACK,side*-.24)
		loft([[-79,105,144],[-69,145,176],[11,144,167],[63,122,136],[86,69,87],[91,4,4]],"65422d",LEATHER,.67,12,turn,p)
		loft([[-59,142,172],[-55,150,178],[-26,150,176],[-21,143,161]],"c18f44",CLOTH,.67,12,turn,p)
		for i in 3:
			oval(p+v((i-1)*65,-4,159),v(11,12,9),"b68a56",BRASS,0.,0.,6)
		loft([[-36,155,83],[-12,209,161],[142,192,156],[277,157,122],[295,96,98]],"684a34",LEATHER,.68,12)
		for s in [-1,1]:
			stroke([v(s*86,399,157),v(s*116,475,149),v(s*142,553,103),v(s*112,602,-74),v(s*134,427,-228),v(s*131,164,-113)],[27,29,31,34,32,14],"463121",LEATHER,7)
		pad(v(0,315,159),v(121,118,22),"926438",LEATHER,.05)
		for i in 4:
			stroke([v(-99+i*35,331,180),v(-68+i*32,362,186),v(-51+i*39,399,182)],[1,5,1],"453428",CLOTH,5)
	elif kind=="runner":
		# Oxide running jacket with a surviving reflective stripe front and back.
		loft([[385,124,113,-79],[511,223,174,-74],[612,168,127,-37],[654,78,58,-33]],dark,CLOTH,.9,14)
		for s in [-1,1]:
			stroke([v(123*s,163,105),v(138*s,344,135),v(s*168,465,114),v(s*184,546,53),v(s*178,558,-81),v(s*128,459,-195),v(s*132,234,-122)],[19,31,33,36,37,29,9],color,CLOTH,8)
			stroke([v(128*s,283,150),v(s*169,471,145),v(s*184,570,78),v(s*174,582,-83),v(s*124,469,-225),v(s*118,339,-177)],[1,14,17,14,12,1],"cda665",CLOTH,7)
			stroke([v(105*s,397,157),v(s*74,358,176),v(0,315,177)],[10,14,8],"b49557",CLOTH,6)
		stroke([v(-39,513,153),v(-16,459,181),v(-9,387,184),v(12,327,191),v(6,196,157)],[7,7,9,7,4],"362e27",LEATHER,6)
	else:
		# High collar, rain flap and a torn shoulder seam on a long field coat.
		loft([[381,147,97,-105],[475,229,136,-77],[536,240,143,-64],[599,198,144,-47],[622,179,128,-48],[630,133,109,-51]],faded,CLOTH,.81,16)
		loft([[232,139,22,-115],[303,197,35,-148],[432,217,72,-158],[508,224,79,-116],[534,141,56,-78]],color,CLOTH,.59,12)
		stroke([v(-188,474,-162),v(-141,413,-223),v(12,379,-231),v(147,411,-209),v(199,478,-164)],[1,9,11,8,2],dark,CLOTH,6)
		for s in [-1,1]:
			stroke([v(s*66,393,167),v(s*107,479,148),v(s*168,551,122),v(s*146,598,73)],[9,39,42,19],faded,CLOTH,8)
			stroke([v(s*102,450,181),v(s*163,530,155),v(s*156,607,103)],[2,8,4],dark,CLOTH,6)
		pad(v(121,308,139),v(54,48,18),dark,CLOTH,-.27)
		pad(v(121,333,156),v(58,21,9),faded,CLOTH,-.27)
	if id%4==3:
		pad(v(-62,289,-196),v(139,171,66),"615239",LEATHER,-.27)
		pad(v(-54,358,-267),v(133,58,14),"7d5536",LEATHER,-.27)
	elif id%4==0:
		stroke([v(176,216,-79),v(143,337,-184),v(72,403,-239),v(-24,442,-253),v(-172,490,-171)],[19,22,22,23,11],"735038",LEATHER,6)

func torso(chest:Node3D,id:int,sick:bool,carry:bool,c:String,skin:String,pants:String,kind:="walker"):
	var heavy:=sick and kind=="brute"
	var light:=tint(c,.18)
	var edge:=tint(c,-.36)
	var flesh:=DECAY if sick else SKIN
	loft([[-47,1,1],[-32,162,112],[18,211,147],[95,186,133],[162,178,129],[225,186,137],[325,204,147],[408,219,157],[489,236,136],[532,220,118],[579,145,98],[590,1,1]],c,CLOTH,.85,18)
	if sick:
		loft([[489,106,82,3],[543,103,87,29],[595,83,82,83],[655,69,67,119],[698,61,57,132]],skin,flesh)
		_tattered_coat(id,kind,c)
	else:
		loft([[517,78,79],[585,84,86],[636,73,78,9],[708,74,79,22]],skin,flesh)
	loft([[13,184,139],[22,213,151],[74,209,148],[83,189,136]],SOLE,LEATHER,.84,20)
	pad(v(0,51,149),v(49,33,12),BUCKLE,BRASS)
	pad(v(0,51,158),v(36,21,6),BOOT,LEATHER)
	pad(v(12,51,162),v(25,4,4),BUCKLE,BRASS)
	if sick:
		# Broken jacket lapels and an uneven hem over a faded undershirt.
		_old_uniform(id,kind,c)
		loft([[87,98,149],[223,113,151],[407,104,165],[478,92,145],[547,81,116]],"383836" if kind=="runner" else "695b47")
		for s in [-1,1]:
			stroke([v(s*56,90,137),v(s*69,232,133),v(s*71,399,147),v(s*113,515,118),v(s*86,550,84)],[23,18,24,31,16],edge)
			stroke([v(s*61,96,157),v(s*69,232,151),v(s*75,399,171),v(s*112,529,135)],[3,4,5,4],light)
			for j in 3:
				var y:=139+j*53
				var l:=rng.randf_range(68.,109.)
				stroke([v(51*s,y,139),v(l*s,y+12,143),v(139*s,y+36,104)],[1,5,1],edge)
			for j in 4:
				oval(v(s*39,265+j*57,146+8*j),v(5.,6.,4.),"4d4541",LEATHER,0.,0.,6)
		for j in 4:
			stroke([v(-57,310+j*14,154),v(-13,322+j*13,165),v(28,328+j*12,158)],[1,3,2],"302925")
		if heavy:
			for s in [-1,1]:
				stroke([v(166*s,186,97),v(182*s,450,112),v(183*s,536,70),v(176*s,551,-44),v(139*s,387,-136),v(129*s,78,-121)],[23,27,29,25,24,14],"695135")
			loft([[418,126,133,-58],[483,236,177,-64],[560,215,132,-70],[658,110,81,-69],[683,1,1,-77]],edge)
			# Tarnished buckles on the old industrial bib.
			for s in [-1,1]:
				stroke([v(s*99,382,164),v(s*156,466,135),v(s*171,523,90)],[19,19,23],"49352b",LEATHER)
				pad(v(s*103,387,185),v(22,25,5),BUCKLE,BRASS)
				oval(v(s*103,387,193),v(9,9,4),BOOT,LEATHER)
		elif id%4==1:
			# Frayed collar and one loose sleeve from the old maintenance crew.
			for s in [-1,1]:
				stroke([v(s*48,409,163),v(s*102,484,153),v(s*111,541,109),v(s*77,581,67)],[1,36,29,18],light)
			pad(v(-134,381,138),v(48,22,6),"b69569",CLOTH,.13)
			for i in 4: pad(v(-165+18*i,380+2*i,146),v(5,11,2),"493a2d",CLOTH,.1)
			for i in 3:
				stroke([v(69,151+i*57,143),v(105,162+i*57,137),v(167,201+i*57,93)],[2,8,2],"2b1f1f")
		elif id%4==3:
			stroke([v(158,523,75),v(98,401,147),v(0,297,172),v(-79,195,148),v(-166,79,111)],[31,26,26,26,34],BOOT,LEATHER)
			pad(v(-133,126,134),v(75,63,46),"665138",LEATHER,-.28)
			pad(v(-131,147,178),v(77,23,9),"86724b",LEATHER,-.28)
			oval(v(-131,136,188),v(9,9,5),BUCKLE,BRASS)
		if id%4==2:
			loft([[464,129,117],[505,232,150],[573,213,178,-26],[649,192,166,-36],[668,144,135,-18]],edge)
			for s in [-1,1]:
				stroke([v(64*s,548,139),v(52*s,487,167),v(68*s,431+s*32,187)],[6,5,4],"c0a885")
				oval(v(68*s,431+s*32,187),v(6,13,6),BUCKLE,BRASS)
		for j in 5:
			var p:=v(rng.randf_range(-113,152),rng.randf_range(136,441),141)
			p.z-=p.x*p.x*.00127
			oval(p,v(7+j%5,17,6),edge,CLOTH,.33,0,7)
	else:
		_survivor_jacket(id,c,edge,light,carry)
		if carry:
			pad(v(0,234,403),v(261,182,174),"956034")
			for i in 5: pad(v(-200+i*100,234,582),v(48,168,10),tint("965f37",.038*(i%3)))
			for y in [76,388]:
				pad(v(0,y,407),v(277,32,202),"67422c")
				for s in [-1,1]: oval(v(236*s,y,610),v(10,10,5),"72716b",BRASS)
			pad(v(0,237,613),v(25,271,14),"b5804d",CLOTH,-1.)
		elif id not in [6,7]:
			_pack(id)
	if sick:
		for s in [-1,1]:
			for j in 3:
				stroke([v(s*174,114+j*31,45),v(s*126,105+j*31,107),v(s*69,118+j*33,129)],[2,9,1],edge)
	bake(chest)

# Work clothes and the smaller, curved packs are part of the static body
# mesh. Job-dependent layers are built in make_uniforms and reused on reassignment.
# The largest colour blocks sit above the belt so they survive a high camera
# angle. Patrol members share the same indigo canvas and brass piping.
const SLEEVES=["734633","376769","95603b","405867","b79868","775942","243d49","243d49","75846a","784c37"]
const SCARVES=["244f56","dc9633","23535a","bb853b","285d63","b65b34","b64b27","d89432","c9aa75","528075"]
const LININGS=["768258","a45435","326573","998351","bd9558","8c4732","475656","854f32","b39966","487572"]

func _stud(p:Vector3,r:float=7.,color:String=BUCKLE):
	oval(p,v(r,r,.6*r),color,BRASS,0.,0.,6)

func _survivor_jacket(id:int,c:String,edge:Color,light:Color,carry:bool):
	var uniform:=id in [6,7]
	var scarf:String=SCARVES[id]
	var side:float=-1. if id in [1,3,6,8,9] else 1.
	if not uniform:
		# The seam and the fastening run flush with the front of the jacket.
		stroke([v(0,78,142),v(0,159,130),v(0,228,138),v(0,403,157),v(0,486,138),v(0,530,115)],[9,9,8,9,8,6],edge,CLOTH,6)
		for j in 5:
			var y:=111+j*78
			_stud(v(0,y,[142,143,151,159,164][j]),6.)
	for s in [-1,1]:
		# Leather belt pouch with a gently curved flap.
		pad(v(s*183,55,80),v(47,64,42),BOOT,LEATHER,s*.09)
		pad(v(s*183,72,120),v(46,27,10),STRAP,LEATHER,s*.09)
		_stud(v(s*185,62,132))
		if uniform: continue
		var strap:=[v(s*146,72,92),v(s*135,235,105),v(s*138,401,128),v(s*145,510,106),v(s*138,551,48),v(s*134,557,-18),v(s*136,509,-99),v(s*133,154,-115)]
		stroke(strap,[11,16,19,19,18,18,21,13],BOOT,LEATHER,8)
		pad(v(s*137,377,146),v(23,24,7),BUCKLE,BRASS)
		stroke([v(s*137,389,153),v(s*137,367,153)],[11.],BOOT,LEATHER,6)
		var dy:=30 if id%2==0 and s==1 else 0
		pad(v(s*79,208+dy,126),v(48,48,17),edge,CLOTH,.06*s)
		pad(v(s*79,237+dy,142),v(49,19,8),light,CLOTH,.06*s)
		_stud(v(s*79,231+dy,151))
		for j in 2:
			stroke([v(s*179,95+j*31,30),v(s*162,109+j*29,68),v(s*127,111+j*31,100),v(s*51,96+j*36,127)],[1,8,6,1],tint(c,.02 if j%2 else -.2),CLOTH,6)
	# Knotted neckerchief with a diagonal folded edge. The loose end falls
	# to the opposite side on different survivors.
	loft([[474,50,52,55,0,.46],[510,131,117,25,0,.73],[550,174,155,8],[582,167,151,1],[618,149,122,-8],[645,85,79,-7]],scarf,CLOTH,.94,18)
	for s in [-1,1]:
		var y:float=563+s*12*side
		stroke([v(s*146,y,-69),v(s*163,y,3),v(s*141,y,83),v(s*95,y-7,134),v(s*23,y-34,162)],[7,13,16,18,9],tint(scarf,.14),CLOTH,8)
	if uniform:
		# Broad folded kerchief tucked into the patrol coat.
		loft([[393,4,4,185,-20*side,.59],[466,96,23,163,3*side,.85],[530,143,45,129,0],[558,130,38,127]],scarf,CLOTH,.8,14)
		stroke([v(-125*side,522,156),v(-41*side,472,186),v(49*side,477,186),v(111*side,507,154)],[2,8,11,2],tint(scarf,.12),CLOTH,7)
	else:
		stroke([v(-5*side,518,164),v(21*side,484,186),v(44*side,441,191),v(37*side,403,191)],[25,32,22,1],scarf,CLOTH,8)
		stroke([v(4*side,504,188),v(24*side,468,210),v(39*side,424,202)],[3,5,1],tint(scarf,.24),CLOTH,6)
		oval(v(7*side,520,170),v(44,34,32),tint(scarf,-.1),CLOTH,-.36*side,0.,9)
	if carry: return
	if id in [1,2,4,8]:
		# A folded hood makes the lighter outfits recognizable from above.
		loft([[337,94,58,-132],[398,176,112,-121],[467,209,127,-124],[537,202,114,-103],[589,169,74,-80],[596,133,66,-61]],tint(c,-.11),CLOTH,.87,18)
		stroke([v(-158,569,-28),v(-135,586,-132),v(0,577,-178),v(135,586,-132),v(158,569,-28)],[9,18,24,18,9],light,CLOTH,10)

func _pack(id:int):
	var lining:String=LININGS[id]
	var small:=id in [1,2,4,8]
	var top:=400 if small else 503
	var skin:=tint(STRAP,-.13 if id in [1,3,9] else .02)
	loft([[78,15,10,-196],[84,112,68,-196],[108,148,91,-202],[193,163,91,-206],[top-123,165,100,-201],[top-28,147,86,-208],[top,86,59,-195],[top+6,3,4,-202]],skin,LEATHER,.55,16)
	loft([[112,17,5,-284],[118,103,23,-285],[154,129,42,-289],[218,123,49,-287],[253,92,24,-283],[256,2,4,-272]],lining,CLOTH,.56,12)
	loft([[top-151,41,9,-308],[top-138,121,18,-309],[top-111,146,29,-303],[top-69,156,48,-274],[top-31,158,83,-231],[top,113,80,-218],[top+10,1,1,-208]],tint(skin,.14),LEATHER,.63,16)
	if not small:
		# Rolled sleeping mat with wrapped ends.
		stroke([v(-191,532,-209),v(-151,532,-209),v(-87,532,-209),v(0,530,-209),v(87,532,-209),v(151,532,-209),v(191,532,-209)],[65,69,62,72,62,69,65],lining,CLOTH,14)
		for s in [-1,1]:
			var spiral:=[]
			for i in 16:
				var rad:=9.+i*3.
				spiral.append(v(s*193,532+rad*sin(i*.7),-209+rad*cos(i*.7)))
			stroke(spiral,[4],tint(lining,-.46),CLOTH,5)
	for s in [-1,1]:
		var belt:=[v(s*85,121,-314),v(s*85,188,-338),v(s*85,top-125,-329),v(s*85,top-69,-319)]
		if not small:
			for i in 9:
				var a:=PI*i/8.
				belt.append(v(s*85,532+64*sin(a),-209-64*cos(a)))
		else: belt.append_array([v(s*85,top+4,-278),v(s*85,top+15,-204)])
		stroke(belt,[10],BOOT,LEATHER,8)
		pad(v(s*85,top-123,-340),v(22,25,7),BUCKLE,BRASS)
		pad(v(s*85,top-123,-347),v(13,17,4),BOOT,LEATHER)
	_stud(v(0,215,-339),10.)

func shadow_tone(c):
	return tint(c,-.2)

func arm(upper:Node3D,elbow:Node3D,s:int,sick:bool,carry:bool,id:int,c:String,skin:String,kind:="walker"):
	var fabric:String=c if sick else SLEEVES[id]
	var flesh:=DECAY if sick else SKIN
	var heavy:=sick and kind=="brute"
	var torn:=sick and ((id%2==0)==(s<0) or kind=="runner")
	var end:=-153 if torn else -267
	loft([[end,27,32],[end+4,74,78],[end+32,77,86],[-104,85,91],[-40,97,103],[8,99,96],[53,82,74],[77,47,51],[84,1,1]],fabric)
	if sick:
		loft([[-335,29,39],[-287,60,55],[-219,55,61],[-142,71,77],[-97,68,72]],skin,flesh)
		if kind=="runner":
			loft([[-121,84,91],[-111,91,97],[-87,93,99],[-83,86,92]],"dbad64",CLOTH)
		if heavy:
			loft([[-111,93,103],[-98,113,116],[-24,116,124],[51,98,115],[86,42,61],[91,1,1]],"64402a",LEATHER,.84,12)
			loft([[-89,111,118],[-81,117,122],[-59,118,124],[-53,109,113]],"b48139",CLOTH,.84,12)
		for i in 6:
			var d:=v(sin(i*TAU/6),0,cos(i*TAU/6))
			var p:=d*62+v(0,end+28,0)
			stroke([p,p+d*8+v(0,-35,0),p+d*14+v(7,-rng.randf_range(53,114),-8)],[26,19,1],tint(c,-.17),CLOTH,6)
		for j in 4:
			var y:=end+47.+j*36.
			stroke([v(52*s,y-9.,65),v(82*s,y+5.,19),v(82*s,y,-35)],[1.,6.,1.],tint(c,-.34))
		if heavy:
			pad(v(87*s,-72,0),v(8,46,54),tint(c,-.16),CLOTH,-s*.09)
			for j in 3:
				pad(v(95*s,-89+j*17,0),v(3.,4.,42.-j*8.),"97846d",CLOTH,0,.03)
	else:
		var sleeve:=Color(fabric)
		var rolled:=tint(fabric,.22)
		if id in [6,7]:
			loft([[-303,60,65],[-261,80,87],[-219,85,87],[-202,83,84],[-190,74,78]],tint(fabric,-.17),CLOTH)
		else:
			loft([[-310,45,46],[-299,78,79],[-281,83,84],[-265,80,82],[-253,88,91],[-244,90,93],[-232,84,86],[-218,87,88],[-204,71,77]],rolled,CLOTH,.87)
			stroke([v(s*39,-244,76),v(s*73,-235,52),v(s*87,-236,8),v(s*79,-245,-41)],[1,5,5,2],tint(sleeve,.4),CLOTH,6)
		for j in 2:
			stroke([v(-s*29,-122-j*42,77),v(s*52,-150-j*31,70),v(s*81,-144-j*26,11),v(s*48,-122-j*21,-62)],[1,7,9,1],tint(sleeve,-.16 if j%2 else .11),CLOTH,7)
		if id in [6,7]:
			loft([[-134,84,89],[-125,93,97],[-73,100,106],[-67,93,96]],"cf8f34",CLOTH,.92,12)
			stroke([v(96*s,-112,-38),v(104*s,-83,0),v(96*s,-112,38)],[6,9,6],"293f42",CLOTH,6)
		elif s==1:
			# One reinforced shoulder where the pack strap rubs.
			loft([[-69,92,96],[-47,103,109],[14,104,101],[67,74,68],[88,15,21]],tint(c,-.14),CLOTH,.93,12)
			stroke([v(82,-35,-62),v(100,-53,-22),v(100,-53,22),v(82,-35,62)],[1,5,5,1],THREAD,CLOTH,6)
	bake(upper)
	loft([[-257 if sick else -218,45 if sick else 34,43],[-201,49,44],[-88,65,66],[-39,68,65],[7,62,62],[37,28,31],[41,1,1]],skin,flesh)
	if not sick:
		var guard:=id in [6,7]
		if guard or id in [2,3,5,9]:
			loft([[-222,50,45],[-112,62,69],[-83,70,78],[-64,66,74],[-18,77,80],[13,72,70]],fabric,CLOTH)
		if guard:
			loft([[-222,55,60],[-204,60,63],[-135,67,72],[-78,77,82],[-62,74,77],[-57,69,72]],"4f3930",LEATHER,.84)
			for y in [-196,-115,-69]:
				var w:float=77.+.13*(y+69)
				loft([[y-8,w,w+5],[y-5,w+5,w+10],[y+5,w+5,w+10],[y+8,w,w+5]],"b58245",BRASS,.84)
		else:
			loft([[-220,47,50],[-213,60,63],[-197,62,65],[-168,64,67],[-161,54,58]],STRAP,LEATHER,.88)
		oval(v(s*62,-182,6),v(7,12,12),BUCKLE,BRASS,0.,0.,8)
		# A thumb saddle, rounded knuckle ridge, individually curling fingers.
		var glove:=BOOT if guard else ("744631" if id%2 else "60402b")
		var top:=tint(glove,.19)
		loft([[-319,24,38,8,-11*s],[-305,35,55,9,-10*s],[-288,43,60,9,-10*s],[-253,45,58,8,-7*s],[-227,45,53,5,-4*s],[-211,48,53,1],[-201,49,54]],glove,LEATHER,.83,12)
		oval(v(26*s,-258,6),v(12,38,45),top,LEATHER,.04*s,0.,9)
		stroke([v(s*24,-223,-31),v(s*36,-220,4),v(s*25,-222,39)],[2,4,2],THREAD,LEATHER,6)
		for k in 4:
			var z:float=(k-1.5)*26.+9.
			var dy:float=[-32,-42,-49,-41][k]
			var finger:=[v(-6*s,-293,z),v(-8*s,-308,z+1),v(-19*s,-302+dy*.72,z+1),v(-40*s,-301+dy*.82,z),v(-53*s,-295+dy*.69,z)]
			stroke(finger,[15,15,14,12,6],glove if guard or k==0 else skin,LEATHER if guard or k==0 else SKIN,7)
			oval(v(12*s,-295,z),v(10,14,12),top,LEATHER,0.,0.,6)
		stroke([v(-11*s,-245,33),v(-24*s,-254,58),v(-44*s,-275,66),v(-62*s,-295,51)],[23,21,17,10],glove,LEATHER,9)
		bake(elbow)
		return
	for j in range(3):
		stroke([v(s*45,-58,17+j*9),v(s*54,-101,11+j*11),v(s*42,-189,5+j*8)],[1,5,1],tint(skin,-.28),DECAY)
	if heavy or (id%2==1)==(s<0):
		# Frayed wraps step down around one wrist, leaving the other bare.
		var band:="69452e" if heavy else ("b1a378" if kind=="runner" else "847f67")
		for j in 3:
			var y:=-191+j*33
			loft([[-22,50+j*4,51+j*4],[-18,57+j*5,59+j*5],[16,59+j*5,61+j*5],[20,51+j*5,53+j*5]],
				tint(band,j*.05),CLOTH,.94,10,Basis(Vector3.BACK,s*(.13 if j%2 else -.09)),v(0,y,0))
	var palm:=v(-s*9,-265,4)
	oval(palm,v(48,70,62),skin,DECAY)
	for k in 4:
		var len_f:float=[67,91,96,82][k]
		var p:=palm+v(-s*8,-34,(k-1.5)*25)
		var mid:=p+v(-s*6,-len_f*.64,(k-1.5)*9)
		var tip:=p+v(-s*(31+4*k),-len_f,(k-1.5)*15)
		stroke([p,mid,tip,tip+v(-s*16,9,0)],[15,13,10,5],skin,DECAY)
		oval(tip,v(9,8,7),"514232",DECAY,0.,0.,6)
	stroke([palm+v(0,14,39),palm+v(-s*28,-11,65),palm+v(-s*47,-33,56)],[23,19,10],skin,DECAY)
	bake(elbow)

func leg(thigh:Node3D,knee:Node3D,foot:Node3D,s:int,sick:bool,pants:String):
	var key:=pants+str(s)+str(sick)
	if leg_meshes.has(key):
		var meshes:Array=leg_meshes[key]
		attach_mesh(thigh,meshes[0])
		attach_mesh(knee,meshes[1])
		attach_mesh(foot,meshes[2])
		return
	var edge:=tint(pants,-.31)
	loft([[-448,38,53],[-418,83,84],[-349,84,86],[-261,91,97],[-144,107,115],[-64,115,126],[9,115,129],[46,89,101],[57,8,7]],pants)
	pad(v(91*s,-208,8),v(18,73,71),edge)
	pad(v(110*s,-164,8),v(10,26,75),tint(pants,.12))
	oval(v(s*120,-171,7),v(5,9,10),BUCKLE,BRASS)
	if not sick:
		for i in 2:
			stroke([v(97*s,-268+i*35,9),v(93*s,-194+i*35,40),v(105*s,-127+i*35,43),v(114*s,-69+i*35,28)],[2,5,4,1],tint(pants,.15),CLOTH,6)
		for i in 3:
			stroke([v(81*s,-286-32*i,13),v(61*s,-305-26*i,70),v(8,-314-22*i,89),v(-55*s,-301-17*i,63)],[1,6,9,1],tint(pants,-.18 if i%2 else .05),CLOTH,6)
	else:
		for i in 3:
			stroke([v(s*75,-288-i*37,35),v(16,-310-i*23,86),v(-s*70,-312-i*21,52)],[2,9,2],edge)
	var upper_mesh:=to_mesh()
	attach_mesh(thigh,upper_mesh)
	loft([[-306,54,49],[-213,69,75],[-126,81,92,-8],[-59,83,88],[4,83,86],[57,62,69],[72,1,1]],pants)
	if not sick:
		var leather:String={"464249":"74482f","574332":"674333","3e4950":"71422b"}.get(pants,BOOT)
		# Formed knee patch and soft trouser folds tucked into gaiters.
		loft([[-101,23,5,84],[-88,51,14,81],[-41,67,27,73],[14,63,22,78],[47,51,16,75],[56,25,11,72]],edge,CLOTH,.77,12)
		stroke([v(-49,-60,93),v(-34,-78,100),v(0,-84,104),v(34,-78,100),v(49,-60,93)],[2,3,3,3,2],tint(pants,.25),CLOTH,5)
		for j in 2:
			stroke([v(-72*s,-116-j*26,25),v(-11*s,-139-j*26,89),v(51*s,-155-j*24,61),v(81*s,-138-j*31,11)],[1,9,6,1],tint(pants,.08),CLOTH,7)
		loft([[-410,60,68],[-368,80,89],[-331,75,82],[-311,74,79],[-240,81,91],[-194,87,95],[-182,72,77]],leather,LEATHER,.84)
		loft([[-228,83,91],[-219,91,99],[-189,93,102],[-178,84,91],[-177,67,76]],tint(leather,-.32),LEATHER,.9,12)
		stroke([v(-66*s,-211,72),v(0,-209,101),v(75*s,-206,62),v(92*s,-196,3),v(76*s,-188,-59)],[4,9,10,9,6],STRAP,LEATHER,8)
		oval(v(s*87,-204,37),v(8,15,15),BUCKLE,BRASS,0.,0.,7)
		for y in [-270,-315]:
			var z:=87. if y==-270 else 81.
			for sign_x in [-1,1]:
				stroke([v(sign_x*45,y+22,z-9),v(0,y,z+6),v(-sign_x*43,y-22,z-11)],[5],THREAD,CLOTH,6)
		var boot_mesh:=to_mesh()
		attach_mesh(knee,boot_mesh)
		# Keep the sole at -98 mm to match the analytical foot contact.
		loft([[-98,1,1,51],[-97,86,149,53],[-84,93,154,53],[-69,92,151,53],[-66,85,148,53]],SOLE,LEATHER,.64,16)
		loft([[-70,89,151,53],[-64,93,153,53],[-55,93,153,53],[-52,89,149,53]],"9e6637",LEATHER,.67,16)
		loft([[-56,90,150,53],[-42,92,147,53],[-21,88,139,49],[11,77,102,17],[42,72,82,2],[49,23,22]],leather,LEATHER,.68,16)
		loft([[-61,65,41,151],[-56,84,48,153],[-39,82,47,153],[-17,76,45,148],[-4,53,37,139],[2,25,23,134]],tint(leather,-.3),LEATHER,.77,12)
		stroke([v(-75,-21,139),v(-46,-2,124),v(0,4,120),v(46,-2,124),v(75,-21,139)],[2,4,4,4,2],STRAP,LEATHER,6)
		for sign_x in [-1,1]:
			stroke([v(sign_x*46,41,65),v(0,31,91),v(-sign_x*42,14,107)],[5],THREAD,CLOTH,7)
		var shoe_mesh:=to_mesh()
		attach_mesh(foot,shoe_mesh)
		leg_meshes[key]=[upper_mesh,boot_mesh,shoe_mesh]
		return
	pad(v(0,-20,79),v(60,73,23),edge if sick else BOOT,LEATHER)
	for i in 4:
		pad(v(0,-64+i*30,102),v(44,4,3),tint(BOOT,-.32),LEATHER)
	loft([[-408,59,61],[-377,80,87],[-321,72,78],[-248,84,91],[-213,89,96],[-207,74,78]],BOOT,LEATHER)
	for y in [-313,-261,-212]:
		loft([[y-12,80,87],[y-8,90,98],[y+9,90,97],[y+12,83,91]],SOLE,LEATHER)
	var lower_mesh:=to_mesh()
	attach_mesh(knee,lower_mesh)
	loft([[-98,1,1,51],[-97,85,146,53],[-78,93,154,53],[-64,92,151,53],[-62,85,148,53]],SOLE,LEATHER,.62,16)
	loft([[-65,89,149,53],[-52,90,148,53],[-16,88,131,43],[12,77,94,12],[39,70,78,-1],[51,19,21]],BOOT,LEATHER,.71,16)
	for j in 3:
		stroke([v(-44,23-j*11,66+j*25),v(0,29-j*11,72+j*25),v(44,23-j*11,66+j*25)],[4],STRAP,LEATHER)
	var foot_mesh:=to_mesh()
	attach_mesh(foot,foot_mesh)
	leg_meshes[key]=[upper_mesh,lower_mesh,foot_mesh]

func make_cargo()->Dictionary:
	# All parts are in chest space. Small independent wood and food meshes
	# can be swapped with a single assignment on hand-off ticks.
	var axis:=Vector3.RIGHT
	for j in 3:
		var p:=v(0,276 if j<2 else 389,328+131*j if j<2 else 391)
		var length:=359.+j*23.
		var a:=p-axis*length
		var b:=p+axis*length
		stroke([a,b],[69],"714126" if j%2 else "854e2c",LEATHER,12)
		for end in [-1,1]:
			var cut:Vector3=p+axis*length*end
			stroke([cut,cut+axis*end*4],[58],"d59556",CLOTH,12)
			stroke([cut+axis*end*4,cut+axis*end*6],[31],"ba7a41",CLOTH,12)
		for i in 8:
			var shift:=v(0,sin(i*TAU/8.),cos(i*TAU/8.))*68.
			stroke([a+shift,b+shift],[4],"492917",LEATHER,5)
	for s in [-1,1]:
		var seam:=[]
		for i in 17:
			var a:=i*TAU/16.
			seam.append(v(s*194,319+136*cos(a),391+138*sin(a)))
		stroke(seam,[13],"d5ae6a")
	var wood:=to_mesh()
	for j in 3:
		var y:=166+j*61
		for s in [-1,1]:
			pad(v(0,y,400+s*151),v(262,26,13),"b48750")
			pad(v(s*249,y,400),v(12,26,147),"906637")
	for s in [-1,1]:
		for k in [-1,1]: pad(v(225*s,232,400+132*k),v(15,107,15),"735035")
	pad(v(0,140,400),v(255,12,149),"775537")
	for j in 3:
		for i in 5:
			var p:=v((i-2)*92,294+15*sin(i*3.+j),305+j*92)
			oval(p,v(47,51,48),["a4331b","c83f17","de9425","8d9b36"][(i+j*3)%4],SKIN)
			stroke([p+v(0,30,0),p+v(9,65,3)],[5],"533f24",LEATHER,5)
			oval(p+v(27,57,0),v(25,6,14),"657c34",CLOTH,.32,0,7)
	var food:=to_mesh()
	pad(v(0,275,372),v(240,110,140),"755137",LEATHER)
	for x in [-157,157]: pad(v(x,275,372),v(17,119,145),"c8a05a",BRASS)
	pad(v(0,275,516),v(48,50,5),"315e64")
	return {"wood":wood,"food":food,"arrows":to_mesh()}

func _apron(role:String,color:String):
	var coat:=role in ["clinic","lab","kitchen"]
	var material:=CLOTH if coat or role in ["garden","fishery","food"] else LEATHER
	var edge:=tint(color,-.27)
	# The bib follows the curve of the chest and widens to a split skirt
	# around the belt. Keeping the lower edge short clears the moving thighs.
	loft([[-47,141,5,129,0,.7],[-34,181,53,121],[-19,186,61,119],[78,171,66,119],[156,153,49,135],[248,145,44,138],[377,127,33,151],[412,119,24,155],[422,101,12,155]],color,material,.7,16)
	for s in [-1,1]:
		stroke([v(s*101,398,166),v(s*126,475,134),v(s*141,535,82),v(s*145,557,3),v(s*139,508,-106)],[15,16,19,19,14],color,material)
		_stud(v(s*103,396,174),9)
		stroke([v(s*109,390,168),v(s*126,248,169),v(s*148,106,157),v(s*157,-22,146)],[3],edge,material,6)
		stroke([v(s*86,71,180),v(s*97,12,177),v(s*116,-41,153)],[2,8,2],tint(color,.08),material,6)
	stroke([v(-103,412,164),v(0,414,179),v(103,412,164)],[4],edge,material,6)
	if coat:
		for i in 4: _stud(v(-23,344-i*64,185),7,"675044")
		if role=="clinic":
			# White cross woven into a deep blue circular patch.
			oval(v(49,328,181),v(52,52,10),"127077",CLOTH)
			pad(v(49,328,191),v(11,33,4),"edead4")
			pad(v(49,328,192),v(33,11,4),"edead4")
		elif role=="lab":
			for i in 3:
				stroke([v(31+17*i,252,183),v(34+17*i,350+i*9,192)],[7,7],["5d475f","af482d","cca659"][i],LEATHER,6)
			pad(v(51,283,191),v(47,32,5),edge)
		else:
			stroke([v(81,293,183),v(59,365,186)],[10],"94613c",LEATHER)
			oval(v(54,369,189),v(22,31,9),"b38040",LEATHER,.27)
		pad(v(0,96,181),v(108,43,9),edge)
		stroke([v(-105,137,191),v(0,129,195),v(105,137,191)],[4],THREAD,CLOTH,6)
	else:
		pad(v(0,211,183),v(94,59,9),edge,material)
		pad(v(0,219,192),v(87,48,5),tint(color,.08),material)
		stroke([v(-87,263,197),v(0,255,201),v(87,263,197)],[5],edge,CLOTH,6)
		stroke([v(-157,113,160),v(0,109,193),v(157,111,160)],[13,16,13],BOOT,LEATHER)
		pad(v(36,109,202),v(30,18,6),BUCKLE,BRASS)
		if role=="garden":
			for s in [-1,1]:
				oval(v(29*s,326,183),v(18,42,6),"eade9d",CLOTH,-s*.75)
		if role=="fishery":
			for i in 3:
				stroke([v(-65+i*46,325,184),v(-42+i*46,309,190),v(-19+i*46,325,184)],[6],"e2cca1",CLOTH,6)

func _trade_yoke(role:String,color:String):
	for s in [-1,1]:
		stroke([v(s*147,522,-104),v(s*152,556,-6),v(s*141,510,117),v(s*116,380,150),v(s*97,131,152)],[17,28,21,17,13],color,LEATHER)
		pad(v(s*116,360,164),v(22,12,7),BUCKLE,BRASS)
	var side:=1 if role=="build" else -1
	var band:=[v(-172*side,490,93),v(-99*side,402,151),v(29*side,265,172),v(139*side,155,134)]
	stroke(band,[28,30,27,24],color,LEATHER)
	for i in band.size(): band[i].z+=25
	stroke(band,[2,4,4,2],tint(color,.39),CLOTH,6)
	# A different satchel for each trade. Builders carry a rolled plan,
	# foragers a basket and woodworkers a short coil of rope.
	var p:=v(142*side,125,155)
	pad(p,v(71,73,28),tint(color,-.34),LEATHER,-.2*side)
	pad(p+v(0,31,27),v(73,26,10),color,LEATHER,-.2*side)
	_stud(p+v(0,19,38),9)
	if role=="food":
		for i in 4:
			oval(p+v(-42+i*29,75+i%2*14,-3),v(21,27,19),["a03b24","cab137","98a538","af4629"][i],SKIN,0,0,8)
		for y in [-47,-27,-7]:
			stroke([p+v(-59,y+13,26),p+v(0,y,32),p+v(57,y-9,24)],[4],"c39957",CLOTH,5)
	elif role=="build":
		stroke([p+v(-79,57,14),p+v(76,84,11)],[25],"ded6b1",CLOTH,10)
		stroke([p+v(-14,69,13),p+v(12,74,13)],[28],BOOT,LEATHER,8)
	else:
		for n in 2:
			var coil:=[]
			for i in 15:
				coil.append(p+v(45*cos(i*TAU/14.)-n*10,53*sin(i*TAU/14.)-9,38.+n*9))
			stroke(coil,[8],"be924e",CLOTH,6)

func _patrol_cape(color:String,trim:String):
	# Front and back follow the same folds. Bake the flared hem and its
	# border into the shared uniform rather than adding a cloth simulation.
	const STEPS:=12
	const STRIDE:=2*(STEPS+1)
	var base:=vertices.size()
	var shade:=tint(color,-.34)
	# Height, half width, depth, pigment. The stripe follows the cut edge.
	var rows:=[
		[-171,262,-291,shade],[-150,260,-283,shade],[-145,260,-281,trim],
		[-110,256,-269,trim],[-105,256,-267,color],[90,223,-213,color],
		[311,221,-189,color],[456,255,-161,shade],[539,212,-101,color],
		[566,147,-65,color]]
	for i in rows.size():
		var row:Array=rows[i]
		var fall:=clampf((455.-float(row[0]))/560.,0.,1.)
		var tint_linear:=Color(row[3]).srgb_to_linear()
		for side in [1,-1]:
			for j in STEPS+1:
				var x:float=side*(2.*j/STEPS-1.)
				var fold:=cos(PI*(x*3.+.24))
				var hem:float=fall*(64.*x*x-44.*x+13.*fold)
				var z:float=row[2]+x*x*54.+fold*(16.+10.*fall)+side*7.
				var p:=v(x*row[1]-26.*fall,row[0]+hem,z)
				emit(p,v(0,0,side),tint_linear,CLOTH,.87-.11*fold)
		if i: join_rings(base+(i-1)*STRIDE,STRIDE)
	for k in range(base+STRIDE,vertices.size()-STRIDE):
		var j:=(k-base)%STRIDE
		var across:=vertices[k+1 if j<STRIDE-1 else k+1-STRIDE]-vertices[k-1 if j else k-1+STRIDE]
		normals[k]=across.cross(vertices[k+STRIDE]-vertices[k-STRIDE]).normalized()

func _mantle(role:String,color:String):
	var edge:=tint(color,-.3)
	var trim:="e2b363" if role in ["elite","pulse"] else "ca8937"
	# Fitted layered mantle over both shoulders, anchored to the chest.
	# Front edge and brooch stay clear of both the scarf and the belt.
	loft([[84,186,138],[105,195,148],[148,189,145],[299,213,159],[430,228,175],[496,235,152],[519,202,136]],color,LEATHER,.76,18)
	_patrol_cape(color,trim)
	for s in [-1,1]:
		var shoulder:=v(s*228,507,0)
		loft([[-50,92,127],[-42,113,142],[-19,116,147],[13,108,136],[42,85,110],[61,54,76],[67,3,7]],"603822",LEATHER,.77,12,Basis(Vector3.BACK,-s*.25),shoulder)
		loft([[-26,115,148],[-19,121,154],[4,121,154],[11,115,144]],trim,CLOTH,.8,12,Basis(Vector3.BACK,-s*.25),shoulder)
		loft([[4,122,155],[17,117,146],[42,102,128],[68,69,85],[77,27,31],[80,2,2]],tint(color,.08),CLOTH,.77,12,Basis(Vector3.BACK,-s*.25),shoulder)
		_stud(shoulder+v(4,23,143),10)
		stroke([v(s*17,431,180),v(s*105,455,161),v(s*174,505,127),v(s*191,537,81)],[4,7,9,5],BUCKLE,BRASS,7)
		for j in 2:
			var z:=158.+j*7.
			stroke([v(s*23,174+j*49,z),v(s*111,198+j*49,z-10),v(s*174,216+j*49,z-49)],[8,17,8],edge,LEATHER,7)
	stroke([v(-180,488,127),v(-89,391,175),v(59,253,172),v(168,112,117)],[31,34,32,28],"81502d",LEATHER)
	pad(v(-51,354,206),v(40,40,9),trim,BRASS,PI/4.)
	stroke([v(-78,345,218),v(-51,374,218),v(-24,345,218)],[6,9,6],edge,CLOTH,6)

func _pannier():
	# Sloping willow ribs follow a flared basket tied to the existing pack.
	# Kept inside the uniform mesh so the load and hands stay independent.
	var p:=v(0,0,-328)
	loft([[76,6,6],[82,143,78],[118,173,92],[391,223,129],[408,224,132],[408,204,120],[371,194,106]],"986031",LEATHER,.94,20,Basis.IDENTITY,p)
	for j in 9:
		var y:=118.+34*j
		var width:=175.+j*6.
		var depth:=94.+j*4.4
		loft([[y-11,width,depth],[y,width+7,depth+6],[y+11,width+3,depth+3]],"ca8f49" if j%2 else "b7793d",LEATHER,.94,18,Basis.IDENTITY,p)
	for j in 11:
		var angle:=j*PI/10.
		var d:=v(cos(angle),0,-sin(angle))
		stroke([p+v(d.x*168,97,d.z*93),p+v(d.x*212,279,d.z*124),p+v(d.x*235,409,d.z*138)],[8,9,7],"dca45d",CLOTH,5)
	for s in [-1,1]:
		stroke([v(s*214,401,-371),v(s*188,422,-253),v(s*138,509,-101)],[17,21,17],BOOT,LEATHER,7)
	for j in 6:
		var root:=p+v(-162.+65*j,393+22.*sin(j),-61.+23.*(j%2))
		oval(root,v(62,64,61),["ad3a24","ec8b28","a3b73d"][j%3],CLOTH,0.,0.,9)
		stroke([root+v(0,43,0),root+v(13,83,-12)],[7,4],"704729",LEATHER,5)
		oval(root+v(22,68,-7),v(36,8,19),"729431",CLOTH,.26,0.,7)
	for j in 7:
		var x:=(j-3)*49.
		var base:=p+v(x,390,5)
		var top:=base+v(x*.78,206+73.*sin(j*3.92),-53.)
		var mid:=base.lerp(top,.59)
		stroke([base,mid,top],[11,47,2],["4a7336","8ca23a","6e8d39"][j%3],CLOTH,7)
		stroke([base+v(0,0,-11),mid+v(0,0,-46),top],[5,4,1],"afbe65",CLOTH,5)

func make_uniforms()->Dictionary:
	var meshes:={}
	var palette:={"wood":"995636","lab":"9cbab3","lumber":"a35934","build":"d09938","garden":"748345","food":"5f864a","depot":"356275","smith":"563832","tower":"344c55","guard":"205761","elite":"423e59","pulse":"244c55","fishery":"427588","kitchen":"caac7b","salvage":"b96633","foundry":"5e4336","mill":"537a7a","clinic":"dfdfd1","arsenal":"475950"}
	for role in palette:
		var color:String=palette[role]
		var military:bool=role in ["guard","elite","tower","pulse"]
		if role in ["wood","food","build"]:
			_trade_yoke(role,color)
		elif military:
			_mantle(role,color)
			stroke([v(-149,5,-264),v(125,575,-211)],[83,101],"67402a",LEATHER)
			for k in 5: stroke([v(93+k*21,559,-211),v(106+k*33,712+19*(k%2),-220)],[12,17],"e2c895",CLOTH,6)
			if role=="pulse":
				for n in 3: pad(v(81,260+n*57,207),v(54,16,14),"68ecdb",SHINE)
		else:
			_apron(role,color)
		if role in ["food","garden"]: _pannier()
		meshes[role]=to_mesh()
	return meshes
