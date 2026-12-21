extends Control
## Painted below the interactive controls. Coordinates are in the same design
## space as the tree. The wired layout remains stable when a route unlocks.
const CENTRES:=[Vector2(519,135),Vector2(353,258),Vector2(685,258),Vector2(519,381),Vector2(519,504)]
const BOARD:=Rect2(205,80,629,521)
const NOTE:=Rect2(834,80,385,521)
const MINT:=Color("8ddaba")
const GOLD:=Color("ffd285")
const FOIL:=Color("ad8556")
var active:=""
var group:=""
var catalog:Dictionary={}
var queue:Array=[]
var pinned:=""
var progress:=0.

func paint(selection:String,data:Dictionary,goal:String):
	active=selection
	group=active.left(1)
	catalog=data.rows
	queue=data.tasks
	pinned=goal
	set_work(data.progress)

func set_work(fraction:float):
	if is_equal_approx(fraction,progress): return
	progress=fraction
	queue_redraw()

func _ring(c:Vector2,r:float,color:Color,width:=1.):
	draw_arc(c,r,0.,TAU,90,color,width,true)

func _compass(c:Vector2,r:float):
	var weak:=Color("80bdbe27")
	for d in [r,r-6,r*.57,r*.2]:
		_ring(c,d,weak)
	for i in 48:
		var v:=Vector2.from_angle(i*TAU/48.)
		draw_line(c+v*(r+1),c+v*(r-10 if i%4==0 else r-4),weak,1.,true)
	for i in 8:
		var v:=Vector2.from_angle(i*PI*.25+.28)
		draw_line(c-v.orthogonal()*4,c+v*(r+14),weak,1.,true)
		draw_line(c+v.orthogonal()*4,c+v*(r+14),weak,1.,true)

func _link(a:Vector2,b:Vector2,complete:bool):
	# All curves leave at the side of a medal. A direct vertical segment
	# would disappear behind the name and the requirement below the medal.
	var side:=signf(b.x-a.x)
	var start:=a+Vector2(side*29.,10.)
	var end:=b-Vector2(side*16.,37.)
	var c1:=start+Vector2(side*72.,5.)
	var c2:=end-Vector2(side*8.,55.)
	if a.x==b.x:
		start=a+Vector2(31,8)
		end=b+Vector2(39,0)
		c1=start+Vector2(130,3)
		c2=end+Vector2(115,-2)
	var color:=MINT if complete else Color("9bb3ab")
	var curve:=PackedVector2Array([start])
	for i in range(1,49):
		var next:=start.bezier_interpolate(c1,c2,end,float(i)/48.)
		if not complete and (i-1)%6<3: draw_line(curve[-1],next,color,2.,true)
		curve.append(next)
	if complete:
		draw_polyline(curve,Color("65d9ad36"),7.,true)
		draw_polyline(curve,color,2.7,true)
	var head:=(end-c2).normalized()
	draw_colored_polygon(PackedVector2Array([end,end-head*9+head.orthogonal()*5,end-head*9-head.orthogonal()*5]),color)

func _foil(p:Vector2,r:float,selected:bool):
	# A brushed metal chamfer. The two glints sit on opposite edges.
	draw_circle(p+Vector2(0,3),r+4,Color("021014bb"),true,-1.,true)
	draw_circle(p,r+2,Color("101c1f"),true,-1.,true)
	var dark:=Color("82441c") if selected else Color("4a5353")
	var light:=Color("fff1aa") if selected else Color("deebdc")
	for i in 56:
		var angle:=TAU*i/56.
		var amount:=.5+.49*cos(angle*2.+1.97)
		draw_arc(p,r-2.,angle,angle+.13,3,dark.lerp(light,amount),4.,true)
	_ring(p,r+.2,GOLD if selected else Color("919390"),1.1)
	draw_circle(p,r-5.,Color("392414") if selected else Color("142428"),true,-1.,true)
	_ring(p,r-6.,Color("0d191b"),2.)
	draw_circle(p,r-8.,Color("875023") if selected else Color("2c4343"),true,-1.,true)
	draw_arc(p,r-8.,PI*1.08,PI*1.9,30,Color("fbe5b23d"),1.3,true)

func _medal(p:Vector2,id:String):
	var row:Dictionary=catalog[id]
	var selected:=id==active
	var done:bool=row.done
	var place:=queue.find(id)
	var color:=GOLD if selected or row.ready else Color("c2d1cd")
	if done: color=MINT
	if selected:
		for n in 7: draw_circle(p,52.-n*2,Color("ffb64a0a"),true,-1.,true)
		_ring(p,40,GOLD,1.3)
		for n in 16: draw_arc(p,43,TAU*n/16.,TAU*n/16.+.26,6,Color("e9b56870"),1.,true)
	_foil(p,35.,selected)
	if done: _ring(p,37,MINT,1.7)
	if place==0: draw_arc(p,37.,-PI/2.,TAU*progress-PI/2.,86,GOLD,3.8,true)
	var badge:=p+Vector2(27,22)
	draw_circle(badge,11.,Color("142629"),true,-1.,true)
	_ring(badge,11,color,1.5)
	if done:
		draw_polyline(PackedVector2Array([badge+Vector2(-5,0),badge+Vector2(-1,4),badge+Vector2(5,-5)]),color,2.4,true)
	elif place>=0:
		draw_arc(badge,6.,-PI*.44,PI*1.4,22,color,1.5,true)
		draw_polyline(PackedVector2Array([badge-Vector2(0,4),badge,badge+Vector2(3,2)]),color,1.6,true)
	elif not row.ready:
		draw_arc(badge+Vector2(0,-2),3.2,PI,TAU,10,color,1.6,true)
		draw_rect(Rect2(badge+Vector2(-4,-2),Vector2(8,7)),color,false,1.6)
		draw_line(badge,badge+Vector2(0,3),color,1.3)
	else:
		draw_line(badge+Vector2(0,-5),badge+Vector2(0,5),color,1.8)
		draw_line(badge+Vector2(-5,0),badge+Vector2(5,0),color,1.8)
	if id==pinned:
		var b:=p-Vector2(28,30)
		draw_colored_polygon(PackedVector2Array([b,b+Vector2(15,0),b+Vector2(15,25),b+Vector2(8,20),b+Vector2(0,25)]),Color("c7542f"))
		draw_line(b+Vector2(3,1),b+Vector2(3,19),GOLD,1.0)

func _draw():
	if group.is_empty(): return
	draw_rect(BOARD,Color("153037"))
	for n in 17:
		draw_circle(BOARD.get_center(),250.-n*8,Color("549b9505"))
	for x in 35:
		draw_line(Vector2(205+x*18,80),Vector2(205+x*18,601),Color("a5d9d513") if x%5==0 else Color("a5d9d508"))
	for y in 29:
		draw_line(Vector2(205,80+y*18),Vector2(834,80+y*18),Color("a5d9d513") if y%5==0 else Color("a5d9d508"))
	_compass(Vector2(734,165),60)
	_compass(Vector2(315,483),79)
	for i in [1,2]:
		_link(CENTRES[0],CENTRES[i],catalog[group+"1"].done)
		_link(CENTRES[i],CENTRES[3],catalog[group+str(i+1)].done)
	_link(CENTRES[3],CENTRES[4],catalog[group+"4"].done)
	for i in 5: _medal(CENTRES[i],group+str(i+1))
	draw_rect(Rect2(1,80,204,521),Color("1a2c2e"))
	draw_line(Vector2(205,80),Vector2(205,601),Color("486263"))
	# Faint paper fibres, dark spine, red marker.
	draw_rect(NOTE,Color("b59362"))
	for i in 14:
		draw_rect(NOTE.grow(-i),Color("ffe5b8").lerp(Color("bd9b6c"),(.62-i*.043)))
	for i in 173: draw_line(Vector2(846,89+i*2.9),Vector2(1209,89+i*2.9),Color("70401d05"))
	draw_rect(Rect2(834,80,5,521),Color("58402c"))
	draw_rect(Rect2(841,80,2,521),Color("86643d"))
	draw_colored_polygon(PackedVector2Array([Vector2(1176,80),Vector2(1197,80),Vector2(1197,112),Vector2(1186,105),Vector2(1176,112)]),Color("aa4322"))
	draw_line(Vector2(1180,80),Vector2(1180,108),Color("dc8c59"),2.)
	draw_line(Vector2(1,80),Vector2(1219,80),FOIL)
	draw_line(Vector2(1,601),Vector2(1219,601),FOIL)
