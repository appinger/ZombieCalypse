extends RefCounted
## Integrated with the existing HUD hit regions and keyboard suppression.
var h
var panel:Panel
var title:Label
var time:Label
var bar:ProgressBar
var detail:Label
var cargo:Label
var choices:Array[Button]=[]
var donate:Button
var icons:Array[TextureRect]=[]
var flight:Dictionary
var phase:=""

class Insignia extends Control:
	func _draw():
		var ink:=Color("e7b365")
		draw_circle(Vector2(22,22),22,Color("112125"))
		draw_arc(Vector2(22,22),21,0,TAU,48,Color("987451"),1.4,true)
		var center:=Vector2(22,19)
		for i in 3:
			draw_arc(center+Vector2((i-1)*8,0),4,PI,TAU,12,ink,1.7,true)
		draw_arc(center,12,PI,TAU,24,ink,1.8,true)
		for x in [-12,-4,4,12]:
			draw_line(center+Vector2(x,0),center+Vector2(signi(x)*4,10),ink,1.2,true)
		draw_rect(Rect2(17,29,10,7),Color("f88851"))
		draw_rect(Rect2(21,29,2,7),ink)

func setup(owner):
	h=owner.h
	panel=h._panel(274,234)
	owner._plate(panel)
	h._box(Insignia.new(),panel,14,13,44,44)
	title=h._label(panel,"",68,13,145,22,14,h.ACCENT,true)
	time=h._label(panel,"",200,12,60,24,16,h.PALE,true)
	time.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	bar=h._bar(panel,68,42,190,5,h.ACCENT)
	detail=h._label(panel,"",14,57,246,25,14,h.PALE,true,true)
	cargo=h._label(panel,"",14,85,246,23,14,h.MINT,true,true)
	for i in 2:
		var b:Button=h._button(panel,"drop_"+str(i),13,85+53*i,248,49,_choose.bind(i))
		owner._key(b)
		icons.append(h._icon(b,"food" if i==0 else "wood",8,8,32))
		h._label(b,"",48,2,194,23,15,h.PALE,true)
		h._label(b,"",48,23,194,22,13,Color("ffb285"))
		choices.append(b)
	var skip:Button=h._button(panel,"pass",13,192,248,31,_choose.bind(-1))
	owner._key(skip)
	h._label(skip,"Vorbeiziehen lassen",0,0,248,31,14,h.MUTED,true,true)
	choices.append(skip)
	donate=h._button(panel,"donate_crate",13,113,248,35,_donate,"Reste spenden","Gib nur den Kisteninhalt ab. Das macht Platz für den nächsten Abwurf.")
	owner._key(donate)
	h._label(donate,"Reste spenden",0,0,248,35,14,h.MUTED,true,true)
	panel.hide()

func _donate():
	if phase=="landed": h.order.emit({"type":"donate_crate","at":flight.at})

func _choose(index:int):
	if phase!="offer": return
	h.order.emit({"type":"airmail","day":flight.day,"pack":index})

func sync(row:Dictionary):
	flight=row
	phase=row.get("phase","")
	if phase.is_empty(): return
	var offer:=phase=="offer"
	donate.visible=phase=="landed"
	panel.size.y=234 if offer else 161 if donate.visible else 121
	for b in choices: b.visible=offer
	cargo.visible=not offer
	bar.visible=phase!="landed"
	time.text="%d s"%ceili(row.ticks/20.) if bar.visible else ""
	bar.value=float(row.ticks)/row.total
	if offer:
		title.text="VERSORGUNGSFLUG"
		detail.text="Dein Signal lockt Streuner an."
		for i in 2:
			var pack:Dictionary=row.packs[i]
			var b:=choices[i]
			var amount:Label=b.get_child(-2)
			var risk:Label=b.get_child(-1)
			icons[i].texture=h._art.get_icon(pack.item if pack.amount else "food")
			amount.text="+%d Nahrung"%pack.food if not pack.amount else "+%d Nahrung · +%d %s"%[pack.food,pack.amount,pack.label]
			risk.text="Bis zu %d Streuner"%pack.patrols
	else:
		title.text="IM ANFLUG" if bar.visible else "KISTE AM ZELT"
		detail.text=("%d Streuner angelockt"%row.drawn) if bar.visible else "Wartet auf freien Lagerplatz"
		cargo.text=("%d Nahrung"%row.food if row.food else "")+(" · " if row.food and row.amount else "")+("%d %s"%[row.amount,row.label] if row.amount else "")

func layout():
	if not panel.visible: return
	panel.position=h._orders.position
	var room:float=h._root.size.y-panel.position.y-112.
	panel.scale=Vector2.ONE*clampf(minf(h._brand.scale.x,room/panel.size.y),.65,1.)
