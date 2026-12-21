extends Button
## One read-only contact list for the warning, field markers and Z. Detection
## is already resolved by the simulation, including night watch and lanterns.
const SiteGrid=preload("res://site_grid.gd")
const DIRECTIONS:=["Ost","Südost","Süd","Südwest","West","Nordwest","Nord","Nordost"]
const AMBER:=Color("ffbf65")
const RED:=Color("ff7860")
const MINT:=Color("98e6c6")
var contacts:=PackedInt32Array()
var close_ids:={}
var target:=-1
var sheltered:=0
var fleeing:=0
var _title:Label
var _detail:Label
var _key:Label
var _tint:=Color.TRANSPARENT
var _pulse:=0.
var _range_sq:float
var _view:Dictionary

func setup(h):
	_range_sq=pow(float(h._rules.evacuation.danger_mm)/1000.,2)
	focus_mode=Control.FOCUS_NONE
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	mouse_force_pass_scroll_events=false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	add_theme_stylebox_override("hover",h._skin(Color("ffffff15"),8))
	add_theme_stylebox_override("pressed",h._skin(Color("ffffff26"),8))
	_title=h._label(self,"",47,2,246,23,16,h.PALE,true)
	_detail=h._label(self,"",47,24,246,20,14,h.PALE)
	_key=h._label(self,"",292,7,64,34,14,h.PALE,true,true)
	pressed.connect(func(): h.action.emit("danger"))

func scan(s:Dictionary):
	if is_same(s,_view): return
	_view=s
	contacts.clear()
	close_ids.clear()
	target=-1
	fleeing=0
	sheltered=0
	var residents:=PackedVector2Array()
	var guards:=PackedVector2Array()
	for person in s.people:
		if person.state=="sheltered": sheltered+=1
		if person.state=="fleeing": fleeing+=1
		if person.state in ["sheltered","sleep","injured"]: continue
		if person.job!="guard": residents.append(person.pos)
		elif person.guard.hp>0: guards.append(person.pos)
	var sites:Array[Rect2]=[]
	for site in s.buildings:
		var span:=Vector2(site.w,site.d)
		sites.append(Rect2(SiteGrid.position(site)-span*.5,span))
	var best_priority:=4
	var best_dist:=INF
	for z in s.zombies:
		if not z.hp or not z.detected: continue
		var p:Vector2=z.pos
		var dist:=INF
		for at in residents: dist=minf(dist,p.distance_squared_to(at))
		var priority:=0
		if dist>_range_sq:
			priority=1
			for at in guards: dist=minf(dist,p.distance_squared_to(at))
			for box in sites: dist=minf(dist,p.distance_squared_to(p.clamp(box.position,box.end)))
		if dist<=_range_sq: close_ids[z.id]=true
		elif not z.active: continue
		else: priority=2
		contacts.append(z.id)
		if priority<best_priority or (priority==best_priority and dist<best_dist):
			best_priority=priority
			best_dist=dist
			target=z.id

func next_contact(current:int)->int:
	if target<0 or current<0: return target
	var index:=contacts.find(current)
	return target if index<0 else contacts[(index+1)%contacts.size()]

func sync(s:Dictionary,warning:int):
	scan(s)
	visible=s.outcome=="playing" and (target>=0 or fleeing+sheltered>0)
	if not visible:
		if _tint!=Color.TRANSPARENT:
			var original:StyleBoxFlat=get_parent().get_theme_stylebox("panel")
			original.bg_color=Color("38201efa")
			original.border_color=Color("d57651")
			_tint=Color.TRANSPARENT
		return
	var urgent:=not close_ids.is_empty() or fleeing>0
	var tint:=RED if urgent else (AMBER if target>=0 else MINT)
	if _tint!=tint:
		_tint=tint
		_title.add_theme_color_override("font_color",tint)
		_key.add_theme_color_override("font_color",tint)
		var panel:StyleBoxFlat=get_parent().get_theme_stylebox("panel")
		panel.bg_color=Color("321b19fa") if urgent else (Color("302619fa") if target>=0 else Color("142c29fa"))
		panel.border_color=tint.darkened(.2)
	_pulse=.5+.5*sin(s.tick*TAU/24.)
	var details:=PackedStringArray()
	if target>=0:
		var delta:Vector2=s.zombies[target].pos-s.buildings[0].pos
		var face:String=DIRECTIONS[posmod(roundi(delta.angle()*4./PI),8)]
		var count:=contacts.size()
		var title:=tr("1 Infizierter") if count==1 else tr("%d Infizierte")%count
		if s.night_watch and s.threats>count: title=tr("%d gesichtet")%count
		_title.text=title+"  ·  "+tr(face)+"  ·  %d m"%roundi(delta.length())
		_key.text=tr("Ziel [Z]")
		tooltip_text="Zur dringendsten Sichtung springen. Z wechselt das Ziel. Richtung und Abstand gelten ab dem Lagerzelt."
		if fleeing+sheltered==0:
			details.append(tr("Alarm in der Nähe") if close_ids else tr("Im Anmarsch"))
			if not warning: details.append(tr("Distanz zum Zelt"))
		elif close_ids and not warning: details.append(tr("%d nah")%close_ids.size())
	else:
		_title.text=tr("Flucht zum Lagerzelt") if fleeing else tr("Schutz im Lagerzelt")
		_key.text=tr("Zelt")+"  ›"
		tooltip_text="Zum Lagerzelt springen"
	if fleeing: details.append(tr("%d fliehen")%fleeing if fleeing>1 else tr("1 flieht"))
	if sheltered: details.append(tr("%d im Zelt")%sheltered)
	if warning: details.append(tr("Welle in %d s")%warning)
	_detail.text="  ·  ".join(details)
	queue_redraw()

func _draw():
	var center:=Vector2(24,24)
	draw_circle(center,14.+3.*_pulse,Color(_tint,.1),true,-1,true)
	draw_arc(center,12.,0,TAU,36,_tint,1.8,true)
	if target<0 and not fleeing:
		draw_polyline(PackedVector2Array([center+Vector2(-6,2),center+Vector2(0,-6),center+Vector2(6,2)]),_tint,2.,true)
		draw_line(center+Vector2(-4,4),center+Vector2(4,4),_tint,2.,true)
	else:
		draw_line(center-Vector2(0,7),center+Vector2(0,2),_tint,3.,true)
		draw_circle(center+Vector2(0,6),1.6,_tint,true,-1,true)
	draw_line(Vector2(293,10),Vector2(293,38),Color(_tint,.32),1.,true)
