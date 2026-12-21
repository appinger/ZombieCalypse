extends CanvasLayer
## Selection is local until confirmed. Inventory, training and the three
## persistent teams always come from the snapshot; commands run on resume.
signal closed
signal order(cmd:Dictionary)
signal selected(ids:Array)

const GOLD:=Color("ffc774")
const IVORY:=Color("fff3dc")
const SOFT:=Color("c0cecc")
const MINT:=Color("9ce1c4")
const COPPER:=Color("c18658")
const INK:=Color("111b22")
const WELL:=Color("14212a")
const EDGE:=Color("455763")
const RED:=Color("ff9c81")
const PANEL_SIZE:=Vector2(1056,786)
const SKILLS:=["scout","medic","stamina"]
const NAMES:=["Späher","Sanitäter","Ausdauer"]
const TRAITS:=["Selbstheilung","Reichweite","Schussrate","Schutz","Sprint"]
const KIT:=["Bogen","Armbrust","Impulsarmbrust"]
const ITEMS:={"arrows":"Pfeile","bolts":"Bolzen","wood":"Holz","food":"Nahrung"}
const SYMBOLS:={
	"arrows":'<path d="M12 48L49 11M22 51L53 20M9 39L37 11" stroke="#f9d091" stroke-width="4"/><path d="M33 8L44 4L40 16ZM45 8L57 3L53 16ZM47 21L59 13L55 28Z" fill="#caded8"/><path d="M7 32L29 54L41 40L20 20Z" fill="#985335" stroke="#f3b073" stroke-width="3"/><path d="M13 28L34 49" stroke="#ffda91" stroke-width="4"/>',
	"scout":'<circle cx="32" cy="32" r="24" stroke="#bce3d6" stroke-width="3" fill="none"/><path d="M32 2V12M32 52V62M2 32H12M52 32H62" stroke="#ffcb82" stroke-width="3"/><path d="M18 46L26 26L46 18L38 38Z" fill="#e3935b"/><path d="M26 26L46 18L38 38Z" fill="#fff3dc"/>',
	"medic":'<rect x="7" y="12" width="50" height="43" rx="9" fill="#547d72" stroke="#a9dbc9" stroke-width="3"/><path d="M22 12V6H42V12" fill="none" stroke="#ffcb82" stroke-width="4"/><path d="M27 19H37V29H47V39H37V49H27V39H17V29H27Z" fill="#fff2d6"/>',
	"stamina":'<path d="M11 53L32 10L53 53" stroke="#c6e7dc" stroke-width="5" stroke-linejoin="round" fill="none"/><path d="M18 50L32 35L46 50M7 33L17 23M57 33L47 23" stroke="#ffc774" stroke-width="5" fill="none"/>'
}

var _art:=preload("res://play_ui_art.gd").new()
var _icons:={}
var _bold:=FontVariation.new()
var _veil:=ColorRect.new()
var _panel:=Panel.new()
var _cards:=[]
var _members:Array[int]=[]
var _choice:Array[int]=[]
var _snap:Dictionary
var _rules:Dictionary
var _pending_id:=-1
var _skill:=""
var _team:=1
var _slots:Array[Button]=[]
var _save:Button
var _apply:Button
var _both:Button
var _rally:Button
var _footer:Label
var _stock:={}
var _teams:Control
var _legacy:Label

func _skin(fill:Color,edge:Color=Color.TRANSPARENT,curve:=8,width:=1)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=fill
	s.border_color=edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(curve)
	return s

func _put(parent:Control,node:Control,x:float,y:float,w:float,h:float):
	parent.add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(w,h)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE

func _box(parent:Control,x:float,y:float,w:float,h:float,skin:StyleBoxFlat)->Panel:
	var box:=Panel.new()
	_put(parent,box,x,y,w,h)
	box.add_theme_stylebox_override("panel",skin)
	return box

func _text(parent:Control,words:String,x:int,y:int,w:int,h:int,px:int,color:Color,
		bold:=false,align:=HORIZONTAL_ALIGNMENT_LEFT)->Label:
	var t:=Label.new()
	t.clip_text=true
	t.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	t.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	t.horizontal_alignment=align
	t.add_theme_font_size_override("font_size",px)
	if bold: t.add_theme_font_override("font",_bold)
	t.add_theme_color_override("font_color",color)
	t.text=words
	_put(parent,t,x,y,w,h)
	return t

func _icon(parent:Control,key:String,x:int,y:int,size:int)->TextureRect:
	var image:=TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if SYMBOLS.has(key):
		if not _icons.has(key):
			var svg:=Image.new()
			svg.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 64 64">'+SYMBOLS[key]+"</svg>")
			svg.generate_mipmaps()
			_icons[key]=ImageTexture.create_from_image(svg)
		image.texture=_icons[key]
	else:
		image.texture=_art.get_icon(key)
		_art.blend_icon(image)
	_put(parent,image,x,y,size,size)
	return image

func _button(parent:Control,words:String,x:int,y:int,w:int,h:int,press:Callable,primary:=false)->Button:
	var b:=Button.new()
	b.clip_text=true
	b.text=words
	b.add_theme_font_override("font",_bold)
	b.add_theme_font_size_override("font_size",15 if primary else 14)
	var outline:=_skin(Color.TRANSPARENT,GOLD,7,2)
	outline.draw_center=false
	b.add_theme_stylebox_override("focus",outline)
	b.add_theme_stylebox_override("normal",_skin(GOLD if primary else Color("273945"),GOLD if primary else EDGE))
	b.add_theme_stylebox_override("hover",_skin(Color("ffdda5") if primary else Color("374c55"),GOLD))
	b.add_theme_stylebox_override("pressed",_skin(Color("ecac62") if primary else Color("20433e"),MINT))
	b.add_theme_stylebox_override("disabled",_skin(Color("17252e"),Color("35444b")))
	for key in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
		b.add_theme_color_override(key,INK if primary else IVORY)
	b.add_theme_color_override("font_disabled_color",Color("8b9b9f"))
	b.pressed.connect(press)
	_put(parent,b,x,y,w,h)
	b.mouse_filter=Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	return b

func _meter(parent:Control,x:int,y:int,w:int,h:int,color:Color)->ProgressBar:
	var bar:=ProgressBar.new()
	bar.show_percentage=false
	bar.max_value=1.
	bar.step=.001
	bar.add_theme_stylebox_override("background",_skin(Color("0b151c"),Color.TRANSPARENT,3,0))
	bar.add_theme_stylebox_override("fill",_skin(color,Color.TRANSPARENT,3,0))
	_put(parent,bar,x,y,w,h)
	return bar

func setup():
	layer=75
	visible=false
	_bold.base_font=ThemeDB.fallback_font
	_bold.variation_embolden=.86
	var json=JSON.parse_string(FileAccess.get_file_as_string("res://colony/squad.json"))
	if json is Dictionary: _rules=json
	add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.color=Color("050a10c7")
	_veil.mouse_filter=Control.MOUSE_FILTER_STOP
	_veil.add_child(_panel)
	_panel.size=PANEL_SIZE
	var shell:=_skin(INK,Color("997654"),15)
	shell.shadow_size=22
	shell.shadow_color=Color("0206088a")
	_panel.add_theme_stylebox_override("panel",shell)
	_icon(_panel,"guards",23,14,54)
	_text(_panel,"Wache & Trupp",87,12,339,52,29,IVORY,true)
	_text(_panel,"LAGER",425,26,68,24,13,GOLD,true)
	var idx:=0
	for key in ["arrows","bolts","cells","meds"]:
		var x:=488+idx*103
		_icon(_panel,key,x,20,37)
		_stock[key]=_text(_panel,"",x+40,19,59,38,19,IVORY,true)
		_stock[key].mouse_filter=Control.MOUSE_FILTER_PASS
		_stock[key].tooltip_text=["Pfeile","Bolzen","Zellen","Verbände"][idx]
		idx+=1
	_button(_panel,"Schließen",916,20,118,37,close)
	for i in 2: _cards.append(_card(i))
	_teams=Control.new()
	_put(_panel,_teams,22,636,1012,54)
	_text(_teams,"TRUPPS",0,6,89,38,13,GOLD,true)
	for i in 3:
		var b:=_button(_teams,"",91+i*217,2,208,46,_recall.bind(i+1))
		b.toggle_mode=true
		_slots.append(b)
	_save=_button(_teams,"",747,2,265,46,_save_team)
	_legacy=_text(_panel,"Karten anklicken, um Wachen zu markieren.",22,638,1012,45,16,SOFT)
	_box(_panel,22,701,1012,1,_skin(EDGE,Color.TRANSPARENT,0,0))
	_footer=_text(_panel,"",24,715,348,49,17,IVORY,true)
	_both=_button(_panel,"Beide markieren",380,716,171,47,_toggle_all)
	_rally=_button(_panel,"Zum Lager",562,716,162,47,_rally_group)
	_apply=_button(_panel,"Auswahl übernehmen",736,716,298,47,_accept,true)
	_veil.resized.connect(_layout)
	_layout()

func _layout():
	var available:=_veil.size-Vector2(34,34)
	var k:=clampf(minf(available.x/PANEL_SIZE.x,available.y/PANEL_SIZE.y),.1,1.18)
	_panel.scale=Vector2.ONE*k
	_panel.position=((_veil.size-PANEL_SIZE*k)*.5).round()

func _card(index:int)->Dictionary:
	var normal:=_skin(Color("1d2b35"),EDGE,12,2)
	var marked:=_skin(Color("21353a"),GOLD,12,2)
	var panel:=_box(_panel,22+index*514,80,498,542,normal)
	var mark:=_button(panel,"",6,6,486,125,_toggle.bind(index))
	mark.add_theme_stylebox_override("normal",_skin(Color("192731")))
	mark.add_theme_stylebox_override("hover",_skin(Color("293e46"),COPPER))
	var backdrop:=TextureRect.new()
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.texture=_art.valley()
	backdrop.modulate=Color("c5cecc76")
	_put(mark,backdrop,3,3,127,119)
	var glow:=TextureRect.new()
	glow.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	glow.texture=_art.halo()
	glow.modulate=Color("ffd39c96") if index==0 else Color("afdfdf96")
	_put(mark,glow,3,3,127,119)
	var portrait:=_icon(mark,str(6+index),5,0,124)
	var nameplate:=_text(mark,"",146,9,180,37,27,IVORY,true)
	var tag:=_box(mark,335,11,138,33,_skin(INK,EDGE))
	var caption:=_text(tag,"",0,0,138,33,14,IVORY,true,HORIZONTAL_ALIGNMENT_CENTER)
	var activity:=_text(mark,"",147,47,322,25,15,SOFT)
	var hp:=_text(mark,"",147,74,325,20,13,MINT,true)
	var hp_bar:=_meter(mark,147,101,322,8,MINT)
	var rank:=_text(panel,"",21,142,82,28,17,GOLD,true)
	var next:=_text(panel,"",103,142,239,28,13,SOFT)
	var xp:=_text(panel,"",343,142,133,28,15,IVORY,true,HORIZONTAL_ALIGNMENT_RIGHT)
	var bars:=[]
	var badges:=[]
	for j in 5:
		bars.append(_meter(panel,22+j*92,177,86,8,GOLD))
		badges.append(_text(panel,TRAITS[j],19+j*92,190,92,25,12,SOFT,false,HORIZONTAL_ALIGNMENT_CENTER))
	_box(panel,22,224,454,1,_skin(EDGE,Color.TRANSPARENT,0,0))
	_text(panel,"INVENTAR",22,232,140,27,13,GOLD,true)
	var restock:=_button(panel,"Auffüllen",348,231,128,30,_command.bind(index,"restock"))
	var amounts:={}
	var col:=0
	for key in ITEMS:
		var slot:=_box(panel,22+col*115,269,109,66,_skin(WELL,Color("344650")))
		_icon(slot,key,6,11,40)
		_text(slot,ITEMS[key],47,7,61,23,12,SOFT)
		amounts[key]=_text(slot,"",47,27,61,31,16,IVORY,true)
		col+=1
	var loot:=_text(panel,"",22,339,454,25,14,SOFT)
	loot.mouse_filter=Control.MOUSE_FILTER_PASS
	var gear:=_text(panel,"",22,367,317,31,15,IVORY,true)
	var equip:=_button(panel,"Wechseln",348,367,128,31,_command.bind(index,"equip"))
	_box(panel,22,410,454,1,_skin(EDGE,Color.TRANSPARENT,0,0))
	_text(panel,"AUSBILDUNG",22,418,137,28,13,GOLD,true)
	var state:=_text(panel,"",158,418,318,28,14,SOFT,false,HORIZONTAL_ALIGNMENT_RIGHT)
	var talents:=[]
	for j in 3:
		var action:=_button(panel,"",22+154*j,452,146,69,_train.bind(index,j))
		action.toggle_mode=true
		_icon(action,SKILLS[j],6,13,39)
		var title:=_text(action,NAMES[j],47,9,98,25,14,IVORY,true)
		var sub:=_text(action,"",47,33,98,24,12,MINT)
		talents.append({"button":action,"title":title,"sub":sub})
	return {"panel":panel,"normal":normal,"marked":marked,"tag":tag,"caption":caption,
		"mark":mark,"portrait":portrait,"nameplate":nameplate,"activity":activity,
		"hp":hp,"meter":hp_bar,"rank":rank,"xp":xp,"bars":bars,"badges":badges,"next":next,"gear":gear,
		"restock":restock,"amounts":amounts,"equip":equip,"loot":loot,"state":state,"talents":talents}

func open(snap:Dictionary,squad_array:Array):
	_members.clear()
	_choice.clear()
	_team=1
	_pending_id=-1
	_skill=""
	for p in snap.people:
		if p.job!="guard" or p.guard.is_empty() or _members.size()>=2: continue
		_members.append(p.id)
		if p.id in squad_array: _choice.append(p.id)
	visible=true
	_layout()
	sync(snap)

func close():
	if not visible: return
	hide()
	closed.emit()

func sync(snapshot:Dictionary):
	if not visible: return
	_snap=snapshot
	for key in _stock:
		_stock[key].text=str(_snap.get(key,_snap.stocks.get(key,0)))
	for i in _cards.size():
		_cards[i].panel.visible=i<_members.size()
		if i<_members.size(): _sync_card(i,_cards[i],_snap.people[_members[i]])
	_refresh_selection()

func _sync_card(i:int,c:Dictionary,p:Dictionary):
	var g:Dictionary=p.guard
	var steps:=int(_snap.stats.rank_step)
	var cap:=int(_snap.stats.quiver)
	var rank:=int(p.rank)
	c.nameplate.text=p.name
	c.portrait.texture=_art.get_icon(str(p.id))
	c.activity.text=tr("Begleitet %s")%_snap.people[g.escort].name if g.get("escort",-1)>=0 else p.activity
	c.hp.text=tr("Gesundheit   %d / %d")%[g.hp,_snap.stats.guard_health]
	c.hp.add_theme_color_override("font_color",RED if g.hp<_snap.stats.guard_health*.35 else MINT)
	c.meter.value=float(g.hp)/_snap.stats.guard_health
	c.rank.text=tr("Rang %d")%rank
	c.xp.text=tr("%d / %d EP")%[g.xp,(rank+1)*steps] if rank<5 else tr("%d EP")%g.xp
	for j in 5:
		c.bars[j].value=clampf(float(g.xp)/steps-j,0.,1.)
		c.badges[j].add_theme_color_override("font_color",GOLD if j<rank else (MINT if j==rank else Color("9cabb2")))
	c.next.text=tr("Nächster Rang   ·   %s")%tr(TRAITS[rank]) if rank<5 else tr("Höchster Rang erreicht")
	var bonuses:=[]
	for j in 5: bonuses.append("%d   %s   ·   %d %s"%[j+1,tr(TRAITS[j]),(j+1)*steps,tr("EP")])
	c.mark.tooltip_text="\n".join(bonuses)
	c.amounts.arrows.text="%d/%d"%[g.arrows,cap]
	c.amounts.bolts.text="%d/%d"%[g.bolts,cap]
	c.amounts.wood.text=str(g.get("found_wood",0))
	c.amounts.food.text=str(g.get("found_food",0))
	var cargo:=[]
	if g.get("bonus_amount",0)>0:
		cargo.append("%d × %s"%[g.bonus_amount,tr(_snap.names.get(g.bonus_item,g.bonus_item))])
	if p.get("amount",0)>0:
		cargo.append("%d × %s"%[p.amount,tr(_snap.names.get(p.cargo,p.cargo))])
	for j in _snap.caches.size():
		if int(g.get("artifacts",0))&(1<<j):
			cargo.append(tr(_snap.caches[j].get("artifact","Fundstück")))
	c.loot.text=tr("Weitere Funde   ·   %s")%"  ·  ".join(cargo) if cargo else tr("Keine weiteren Funde")
	c.loot.tooltip_text="\n".join(cargo)
	c.gear.text=tr("%s   ·   %d m")%[tr(KIT[g.gear]),p.reach]
	if p.get("posted",false): c.gear.text+="   ·   "+tr("Posten %d")%p.reserve
	var ready:bool=rank>=_snap.stats.gear_rank
	c.equip.disabled=not g.hp or not ready or (not g.gear and not _snap.cells and not g.bolts and not _snap.bolts)
	c.equip.tooltip_text=tr("Ausrüstung ab Rang %d")%_snap.stats.gear_rank if not ready else tr("Ausrüstung wechseln")
	c.restock.disabled=not g.hp or not ((g.arrows<cap and _snap.arrows>0) or (ready and g.bolts<cap and _snap.bolts>0))
	c.restock.tooltip_text=tr("Aus dem gemeinsamen Lager auffüllen")
	_sync_training(i,c,p)

func _sync_training(i:int,c:Dictionary,p:Dictionary):
	var known:String=p.guard.get("talent","")
	var legacy:bool=not p.guard.has("talent")
	var locked:bool=p.rank<int(_rules.talent_rank)
	var confirm:=i==_pending_id
	var effects:=[tr("+%d Sicht")%_rules.scout_bonus,tr("+%d Heilung")%_rules.care_bonus,tr("Mehr Tempo")]
	if legacy: c.state.text=tr("In dieser Version nicht verfügbar")
	elif not known.is_empty(): c.state.text=tr("Ausgebildet")
	elif locked: c.state.text=tr("Verfügbar ab Rang %d")%_rules.talent_rank
	elif confirm: c.state.text=tr("Dauerhafte Wahl bestätigen")
	else: c.state.text=tr("Eine Fähigkeit wählen")
	for j in 3:
		var t:Dictionary=c.talents[j]
		var active:bool=known==SKILLS[j]
		var pending:bool=confirm and _skill==SKILLS[j]
		t.button.disabled=legacy or locked or not known.is_empty()
		t.button.set_pressed_no_signal(active or pending)
		t.title.text="Bestätigen" if pending else NAMES[j]
		t.sub.text=NAMES[j] if pending else effects[j]
		t.button.modulate.a=.52 if t.button.disabled and not active else 1.
		t.title.add_theme_color_override("font_color",MINT if active else (GOLD if pending else IVORY))
		t.button.tooltip_text=[tr("Erweitert die Sicht bei Nacht."),tr("Verbände heilen mehr Lebenspunkte."),tr("Erhöht das Lauftempo.")][j]

func _refresh_selection():
	var legacy:bool=_members.is_empty() or not _snap.people[_members[0]].guard.has("groups")
	for i in _members.size():
		var active:bool=_members[i] in _choice
		var c:Dictionary=_cards[i]
		c.panel.add_theme_stylebox_override("panel",c.marked if active else c.normal)
		c.tag.add_theme_stylebox_override("panel",_skin(MINT if active else INK,MINT if active else EDGE))
		c.caption.add_theme_color_override("font_color",INK if active else IVORY)
		c.caption.text="Markiert" if active else "Markieren"
	_teams.visible=not legacy
	_legacy.visible=legacy
	_rally.visible=not legacy
	for j in 3:
		var names:=[]
		for id in _group(j+1): names.append(_snap.people[id].name)
		_slots[j].text="%d    %s"%[j+1," + ".join(names) if names else tr("Frei")]
		_slots[j].set_pressed_no_signal(j+1==_team)
	_save.text=tr("Als Trupp %d speichern")%_team
	_save.disabled=_choice.is_empty() or _group(_team)==_choice
	_both.text="Auswahl lösen" if _choice.size()==2 else "Beide markieren"
	_apply.disabled=_choice.is_empty()
	_rally.disabled=_choice.is_empty()
	if _choice.is_empty(): _footer.text="Wachen auf den Karten markieren"
	elif _choice.size()==1: _footer.text=tr("%s markiert")%_snap.people[_choice[0]].name
	else: _footer.text="Beide Wachen markiert"
	_apply.text="Trupp auswählen" if _choice.size()>1 else "Auswahl übernehmen"

func _toggle(i:int):
	var id:=_members[i]
	if id in _choice: _choice.erase(id)
	else:
		_choice.append(id)
		_choice.sort()
	_refresh_selection()

func _toggle_all():
	if _choice.size()==_members.size(): _choice.clear()
	else: _choice.assign(_members)
	_refresh_selection()

func _group(number:int)->Array[int]:
	var ids:Array[int]=[]
	for id in _members:
		if int(_snap.people[id].guard.get("groups",0))&(1<<(number-1)): ids.append(id)
	return ids

func _recall(number:int):
	_team=number
	var group:=_group(number)
	if not group.is_empty(): _choice.assign(group)
	_refresh_selection()

func _save_team():
	if _choice.is_empty(): return
	for id in _members:
		order.emit({"type":"team","number":_team,"include":id in _choice,"person":id})
	_accept()

func _accept():
	if _choice.is_empty(): return
	selected.emit(_choice.duplicate())
	close()

func _command(i:int,kind:String):
	order.emit({"type":kind,"person":_members[i]})
	close()

func _rally_group():
	for id in _choice: order.emit({"type":"rally","person":id})
	_accept()

func _train(i:int,j:int):
	if i==_pending_id and _skill==SKILLS[j]:
		order.emit({"type":"training","skill":_skill,"person":_members[i]})
		close()
		return
	_pending_id=i
	_skill=SKILLS[j]
	for k in _members.size(): _sync_training(k,_cards[k],_snap.people[_members[k]])
