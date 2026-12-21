extends CanvasLayer
## Presentation only. The view owner validates commands and passes a fresh
## snapshot. No simulation arrays are kept or modified by this HUD.
signal build_selected(kind: String)
signal person_selected(person: int)
signal job_selected(person: int, job: String)
signal speed_selected(speed: int)
signal action(name: String)
signal order(command: Dictionary)
var _site_tools:Control
var _guard_tools:Control
var _duty:Label
var _staff_switch:Button
var _staff_mode:Label
var _staff_badge:TextureRect
var _auto_staff:=false
var _staff_card:Control
var _staff_icon:TextureRect
var _staff_site:Label
var _staff_detail:Label
var _staff_action:Label
var _notice_site:=-1
var _notice_worker:=-1
var _upgrade:Label
var _upgrade_detail:Label
var _kit:Label
var _skills:Label
var _house:=false
var _squad:Panel
var _unit_cards:=[]
var _available_workers:Label
var _reward:Panel
var _reward_icon:TextureRect
var _reward_title:Label
var _reward_detail:Label
var _reward_until:=-1
var _reward_begin:=-1
var _trade_snapshot:Dictionary={}
var _trade:Panel
var _camp_bar:Panel
var _orders:Panel
var _stock_grid:={}
var _stock_art:={}
var _trade_rows:={}
var _wave:Label
var _hp:ProgressBar
var _info:Label
var _supply:Label
var _end:Panel
var _end_backdrop:Panel
var _recap:Label
var _outcome:Label
var _result_text:Label
var _extra:Button
var _extra_label:Label
var _extra_cmd:=""
var _chosen:Array=[]
var _sound_label:Label
var _palette=preload("res://play_catalog.gd").new()
var _risk:Label
var _risk_title:Label
var _help_channels:Label
var _help_hotkeys:Label
var _event_card:Panel
var _event_title:Label
var _event_deadline:Label
var _risk_bar:ProgressBar
var _risk_growth:ColorRect
var _risk_caption:Label
var _risk_change:Label
var _risk_clock:Label
var _risk_group:Label
var _risk_signature:=[]
var _alert:Panel
var _alert_text:Label
var _alert_bar:ProgressBar
const DangerWatch=preload("res://danger_watch.gd")
var watch:DangerWatch
var _research_status:Label
var _radio_badge:Panel
var _radio_count:Label
var _copy_button:Button
var _goal:Label
var _goal_heading:Label
var _lamp_btn:Button
var _lamp_label:Label
var _restart:Button
var _confirmation:Control
var _target_kind:=""
var _goal_site:=-1
var _v4:=false
const INDUSTRY=["fishery","kitchen","salvage","foundry","clinic","mill","wind","arsenal"]

const Art = preload("res://play_ui_art.gd")
const BUILDINGS := ["cabin", "lumber", "garden", "depot", "smith", "tower"]
const ROLES := {"wood":"Holz", "food":"Nahrung", "build":"Bauen", "auto":"Flexibel"}
const ROLE_HINTS := {
	"wood":"Holz sammeln und zum Lager tragen.",
	"food":"Im Wald und im Garten Nahrung sammeln.",
	"build":"Baustellen versorgen und Gebäude errichten.",
	"auto":"Je nach Bedarf beim Bauen und Sammeln helfen."
}
const INK := Color("16212aec")
const EDGE := Color("e6c69069")
const ACCENT := Color("ffc169")
const PALE := Color("fff3dc")
const MUTED := Color("c2d0cb")
const MINT := Color("98dfc8")
const CORAL := Color("ff9c81")
const SUB := Color("9ab7bf18")
const SHADOW := Color("060e1166")
const TRANSPARENT := Color.TRANSPARENT
const MARGIN := 18
const YTOP := 16
const TOP := 72
const WIDTH := 342
const PADDING := 18
const LONG := 400

var _art := Art.new()
var _root: Control
var _catalog: Dictionary
var _bold: FontVariation
var _tracking: FontVariation
var _panels: Array[Control] = []
var _brand: Panel
var _resources: Panel
var _speed: Panel
var _dock: Panel
var _inspector: Panel
var _key_map: Panel
var _hint: Panel
var _tip: Panel
var _clock: Label
var _day_icon: TextureRect
var _stats := {}
var _buttons := {}
var _portraits := []
var _roster: Control
var _jobs: Control
var _crew_art: TextureRect
var _crew_name: Label
var _crew_type: Label
var _crew_bio: Label
var _activity: Label
var _numbers: Label
var _meter: ProgressBar
var _close: Button
var _hint_title: Label
var _hint_text: Label
var _tip_label: Label
var _toast_time := 0.
var _hover := ""
var _kind := ""
var _person := -1
var _building := -1
var _next_meal := ""
var _reason := ""
var _team_size := 0
var _hints := {}
var _idle_skin: StyleBoxFlat
var _focus_skin: StyleBoxFlat
var _hot_skin: StyleBoxFlat
var _select_hover: StyleBoxFlat
var _last_details := ""
var _last_hint := ""
var _last_weather := -1
var _last_status := ""
var _stores_total:=0

var _rules:Dictionary={}
var _morning

func setup(definitions: Dictionary, rules:Dictionary={}):
	_rules=rules
	_catalog = definitions
	_v4=definitions.has("lab")
	layer = 12
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bold = FontVariation.new()
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = .72
	_tracking = _bold.duplicate() as FontVariation
	_tracking.spacing_glyph = 2
	_idle_skin = _skin(SUB, 3)
	_focus_skin = _skin(Color("9b502c"), 3, ACCENT)
	_hot_skin = _skin(Color("3f555c"), 3, Color("ffe6b574"))
	_select_hover = _skin(Color("b45f34"), 3, ACCENT)
	_build_top()
	_build_dock()
	_build_inspector()
	_build_feed()
	_build_help()
	if _catalog.has("wind"): _campaign_panels()
	if _rules.get("generation",5)>=8:
		_morning=preload("res://dawn_hud.gd").new()
		add_child(_morning)
		_morning.setup(self)
	_root.resized.connect(_layout)
	_layout()
	set_process(false)

func _skin(color:Color, radius:int, edge:=TRANSPARENT, shadow:=false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.border_color = edge
	if edge.a>0.: style.set_border_width_all(1)
	if shadow:
		style.shadow_color = SHADOW
		style.shadow_size = 5
		style.shadow_offset = Vector2(0,3)
	style.set_content_margin_all(0.)
	return style

func _box(object:Control,parent:Node,x:float,y:float,w:float,h:float) -> Control:
	parent.add_child(object)
	object.position=Vector2(x,y)
	object.size=Vector2(w,h)
	object.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return object

func _panel(w:float,h:float) -> Panel:
	var result := _box(Panel.new(),_root,0,0,w,h) as Panel
	var paper:=_skin(INK,4,EDGE,true)
	paper.border_width_top=2
	result.add_theme_stylebox_override("panel",paper)
	result.mouse_filter=Control.MOUSE_FILTER_STOP
	result.mouse_force_pass_scroll_events=false
	_panels.append(result)
	return result

func _line(panel:Control,x:float,y:float,w:float,h:float,color:=EDGE):
	var line := _box(ColorRect.new(),panel,x,y,w,h) as ColorRect
	line.color=color

func _label(parent:Control,words:String,x:float,y:float,w:float,h:float,pt:=15,tint:=PALE,strong:=false,center:=false) -> Label:
	var lbl:=_box(Label.new(),parent,x,y,w,h) as Label
	lbl.clip_text=true
	lbl.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if center: lbl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override("font_color",tint)
	lbl.add_theme_font_size_override("font_size",pt)
	if strong: lbl.add_theme_font_override("font",_bold)
	lbl.text=words
	return lbl

func _wrapped(parent:Control,x:float,y:float,w:float,h:float) -> Label:
	var lbl:=_label(parent,"",x,y,w,h,14,MUTED)
	lbl.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	lbl.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	lbl.add_theme_constant_override("line_spacing",1)
	return lbl

func _icon(parent:Control,key:String,x:float,y:float,size:float) -> TextureRect:
	var rect:=_box(TextureRect.new(),parent,x,y,size,size) as TextureRect
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.texture=_art.get_icon(key)
	_art.blend_icon(rect)
	return rect

func _bar(parent:Control,x:float,y:float,w:float,h:float,tint:Color) -> ProgressBar:
	var bar:=_box(ProgressBar.new(),parent,x,y,w,h) as ProgressBar
	bar.show_percentage=false
	bar.add_theme_stylebox_override("background",_skin(Color("080e12cc"),2))
	bar.add_theme_stylebox_override("fill",_skin(tint,2))
	# The default theme reserves a full text row before percentages are hidden.
	bar.size=Vector2(w,h)
	bar.max_value=1.
	bar.step=.001
	return bar

func _button(parent:Control,key:String,x:float,y:float,w:float,h:float,callback:Callable,title:="",description:="") -> Button:
	var btn:=_box(Button.new(),parent,x,y,w,h) as Button
	btn.focus_mode=Control.FOCUS_NONE
	btn.mouse_filter=Control.MOUSE_FILTER_STOP
	btn.mouse_force_pass_scroll_events=false
	btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal",_idle_skin)
	btn.add_theme_stylebox_override("hover",_hot_skin)
	btn.add_theme_stylebox_override("pressed",_select_hover)
	btn.pressed.connect(callback)
	btn.mouse_entered.connect(_enter.bind(key))
	btn.mouse_exited.connect(_leave.bind(key))
	_buttons[key]=btn
	if title!="": _hints[key]=[title,description]
	return btn

func _set_selected(key:String,active:bool):
	var btn:Button=_buttons[key]
	if active==btn.get_meta("chosen",false): return
	btn.set_meta("chosen",active)
	btn.add_theme_stylebox_override("normal",_focus_skin if active else _idle_skin)
	btn.add_theme_stylebox_override("hover",_select_hover if active else _hot_skin)

func _enter(key:String):
	_palette.reset_keyboard()
	_hover=key
	_refresh_hint()

func _leave(key:String):
	if _hover==key: _hover=""
	_refresh_hint()

func _build_top():
	_brand=_panel(236,TOP)
	_brand.add_theme_stylebox_override("panel",_skin(Color("182631f5"),4,EDGE,true))
	_line(_brand,0,4,4,TOP-8,ACCENT)
	_day_icon=_icon(_brand,"sun",11,8,56)
	_label(_brand,"LAST COLONY",76,6,146,25,14,ACCENT,true).add_theme_font_override("font",_tracking)
	_clock=_label(_brand,"",76,29,152,34,19,PALE,true)
	_resources=_panel(496,TOP)
	var meta:=[
		["wood","Holz",ACCENT,"Baustoff für Hütten und Betriebe."],
		["food","Nahrung",MINT,""],
		["people","Bewohner",Color("9fcddb"),"Personen ansehen und Aufgaben vergeben."]
	]
	for i in meta.size():
		var rec:Array=meta[i]
		var key:String=rec[0]
		var btn:=_button(_resources,key,6+i*162,5,160,TOP-10,_show_stock.bind(key),rec[1],rec[3])
		btn.add_theme_stylebox_override("normal",_skin(TRANSPARENT,8))
		_icon(btn,key,1,3,54)
		_label(btn,rec[1],58,0,100,21,14,MUTED,true)
		var total:=_label(btn,"",57,18,100,31,21,PALE,true)
		if key=="people" and _rules.has("squad"):
			_available_workers=_label(btn,"",113,21,45,25,12,MINT,true,true)
			total.size.x=55
		var bar:=_bar(btn,57,51,91,4,rec[2])
		_stats[key]={"label":total,"bar":bar}
		if i<2: _line(_resources,167+i*162,13,1,46)
	_speed=_panel(287,TOP)
	for i in 4:
		var factor:int=[0,1,2,4][i]
		var k:="speed"+str(factor)
		var btn:=_button(_speed,k,7+i*44,11,41,50,speed_selected.emit.bind(factor),"Pause" if not factor else "Tempo ×%d"%factor,"Leertaste für Pause, + und − für das Tempo.")
		if i==0:
			_line(btn,13,17,5,16,PALE)
			_line(btn,23,17,5,16,PALE)
		else:
			_label(btn,str(factor)+"×",0,0,41,50,16,PALE,true,true)
	_line(_speed,186,15,1,42)
	var night:=_button(_speed,"night",192,11,42,50,action.emit.bind("night"),"Immer Tag","N hält die Welt hell. Spielzeit und Angriffe laufen weiter. Erneut drücken für den natürlichen Wechsel.")
	_icon(night,"sun",7,11,28)
	var help:=_button(_speed,"help",237,11,42,50,_help,"Steuerung","Tasten und Mausbefehle anzeigen.")
	_label(help,"?",0,0,42,50,21,PALE,true,true)
	_squad=_panel(236,61)
	for n in 2:
		var id:=6+n
		var card:=_button(_squad,"unit"+str(id),5+n*115,5,111,51,person_selected.emit.bind(id))
		_icon(card,str(id),2,1,45)
		var name_label:=_label(card,"",49,0,61,24,15,PALE,true)
		var details:=_label(card,"",49,20,61,22,13,ACCENT,true)
		var record:=[name_label,details,_bar(card,6,45,99,3,MINT)]
		if _rules.has("squad"):
			var badge:=_box(Panel.new(),card,30,24,18,18) as Panel
			badge.add_theme_stylebox_override("panel",_skin(Color("172329"),8,ACCENT))
			record.append(_label(badge,"",0,-1,18,19,12,ACCENT,true,true))
			badge.hide()
		_unit_cards.append(record)

func _show_stock(key:String):
	if key=="people":
		_team()
	else:
		toast(_next_meal if key=="food" else "Holz wird beim Bauen aus dem Vorrat bezahlt.")

func _team():
	if _person>=0: action.emit("cancel")
	elif _team_size: person_selected.emit(0)

func _build_dock():
	_palette.setup(self)

func _build_inspector():
	_inspector=_panel(WIDTH,LONG)
	_inspector.hide()
	_roster=_box(Control.new(),_inspector,12,10,WIDTH-24,45)
	for i in 10:
		var avatar:=_button(_roster,"who"+str(i),i*32,0,31,42,person_selected.emit.bind(i))
		_icon(avatar,str(i),0,5,31)
		_portraits.append(avatar)
	_close=_button(_inspector,"cancel",WIDTH-46,64,32,32,action.emit.bind("cancel"))
	_label(_close,"×",0,0,32,30,22,PALE,false,true)
	_crew_art=_icon(_inspector,"0",13,61,65)
	_crew_name=_label(_inspector,"",87,63,WIDTH-137,33,21,PALE,true)
	if _v4:
		_copy_button=_button(_inspector,"copy",234,48,94,31,action.emit.bind("copy"),"Gleichen Bauplan nehmen","C übernimmt den Gebäudetyp. Erst der nächste Klick erteilt den Auftrag.")
		_icon(_copy_button,"copy",3,4,22)
		_label(_copy_button,"C  Kopie",28,0,64,31,14,ACCENT,true)
		_copy_button.hide()
	_crew_type=_label(_inspector,"",88,94,WIDTH-100,26,15,ACCENT)
	_crew_bio=_wrapped(_inspector,PADDING,136,WIDTH-PADDING*2,51)
	if _rules.get("generation",5)>=7:
		_staff_badge=_icon(_inspector,"0",13,80,48)
		_staff_badge.hide()
		_staff_switch=_button(_inspector,"auto_staff",187,83,137,42,_toggle_staff)
		_staff_mode=_label(_staff_switch,"",0,0,137,42,14,PALE,true,true)
		_staff_switch.hide()
	_activity=_label(_inspector,"",PADDING,185,WIDTH-36,26,15,PALE,true)
	_meter=_bar(_inspector,PADDING,217,WIDTH-36,5,MINT)
	_numbers=_label(_inspector,"",PADDING,226,WIDTH-36,26,14,MUTED)
	_jobs=_box(Control.new(),_inspector,0,260,WIDTH,139)
	_line(_jobs,PADDING,0,WIDTH-36,1)
	_label(_jobs,"AUFGABE",PADDING,8,WIDTH-36,20,11,MUTED,true).add_theme_font_override("font",_tracking)
	for i in 4:
		var key:String=ROLES.keys()[i]
		var btn:=_button(_jobs,"job"+key,PADDING+(i%2)*156,34+(i/2)*49,149,43,_assign.bind(key),ROLES[key],ROLE_HINTS[key])
		_icon(btn,key,11,6,31)
		_label(btn,ROLES[key],53,0,93,43,14,PALE,true)

	_site_tools=_box(Control.new(),_inspector,0,209,WIDTH,186)
	_duty=_label(_site_tools,"",16,1,311,23,13,ACCENT,true)
	for i in 10:
		var avatar:=_button(_site_tools,"place"+str(i),12+i*32,28,31,41,_staff_click.bind(i))
		_icon(avatar,str(i),0,4,31)
	var update:=_button(_site_tools,"upgrade",16,81,310,45,_upgrade_click)
	_upgrade=_label(update,"",2,0,306,45,15,ACCENT,true,true)
	_upgrade_detail=_label(update,"",2,22,306,21,13,PALE,false,true)
	_kit=_wrapped(_site_tools,18,134,308,46)
	_guard_tools=_box(Control.new(),_inspector,0,257,WIDTH,143)
	_skills=_wrapped(_guard_tools,18,0,308,64)
	var has_teams:=_rules.has("squad")
	if has_teams:
		_skills.size.y=46
		_skills.add_theme_font_size_override("font_size",13)
		for i in 3:
			var skill:String=["scout","medic","stamina"][i]
			var title:String=["Spähen","Erste Hilfe","Ausdauer"][i]
			var hint:String=["Größere Nachtsicht am Boden.","Medizin stellt mehr LP wieder her.","Schneller auf dem Weg zum Ziel."][i]
			var train:=_button(_guard_tools,skill,18+i*103,49,97,26,_train.bind(skill),title,hint+" Einmalige Wahl ab Rang 1.")
			_label(train,title,0,0,97,26,13,MINT,true,true)
		var escort:=_button(_guard_tools,"escort",18,109,149,27,action.emit.bind("escort"),"Begleiten","Rechtsklick auf eine Person. Halt beendet die Begleitung.")
		_label(escort,"Begleiten",0,0,149,27,13,PALE,true,true)
		var rally:=_button(_guard_tools,"rally",173,109,148,27,_guard_click.bind("rally"),"Rückkehr","Zurück zum Lagerzelt.")
		_label(rally,"Rückkehr",0,0,148,27,13,PALE,true,true)
	for row in [["equip","Wechseln"],["restock","Auffüllen"],["stop","Halt"]]:
		var btn:=_button(_guard_tools,row[0],18+["equip","restock","stop"].find(row[0])*103,78 if has_teams else 75,97,28 if has_teams else 46,_guard_click.bind(row[0]))
		_label(btn,row[1],0,0,97,btn.size.y,14,ACCENT,true,true)
	_site_tools.hide()
	_guard_tools.hide()

func _upgrade_click():
	order.emit({"type":"upgrade","site":_building})

func _staff_click(i:int):
	order.emit({"type":"home" if _house else "station","site":_building,"person":i})

func _toggle_staff():
	if _building>=0 and _staff_switch.is_visible_in_tree():
		order.emit({"type":"auto_staff","site":_building,"enabled":not _auto_staff})

func _inspect_staff():
	var id:=_notice_site
	if id<0 or not _staff_card.is_visible_in_tree(): return
	_tip.hide()
	_notice_site=-1
	action.emit("inspect_"+str(id))

func _guard_click(kind:String):
	for i in _chosen if not _chosen.is_empty() else [_person]: order.emit({"type":kind,"person":i})

func _train(skill:String):
	if _person>=0 and _chosen.size()<=1:
		order.emit({"type":"training","person":_person,"skill":skill})

func _assign(job:String):
	if _person>=0: job_selected.emit(_person,job)

func _build_help():
	_key_map=_panel(408,580 if _v4 else 496)
	_key_map.hide()
	_label(_key_map,"Steuerung",20,12,266,32,21,PALE,true)
	var close:=_button(_key_map,"close_help",358,12,32,32,_help)
	_label(close,"×",0,0,32,30,22,PALE,false,true)
	var rows:=[
		["Links ziehen / G","Wachen wählen / alle"],
		["B / X / M","Betriebe / Funde / Ton"],
		["Rechtsklick / Esc","Wachbefehl / Abbrechen"],
		["1 – 6 / F1, F2","Bauen / Wachen wählen"],
		["Tab / K","Nächste Person / Karte"] if _v4 else ["Tab","Nächste Person"],
		["WASD / Mitteltaste","Kamera bewegen"],
		["Q, E / Rechts ziehen","Ansicht drehen"],
		["Mausrad","Zoomen"],
		["Pos1 / Z","Zum Zelt / zu Infizierten"],
		["Leertaste / + −","Pause / Tempo"],
		["N","Immer Tag / Automatik"],
		["H / F11","Menü aus / Vollbild"]
	]
	if _v4:
		rows.insert(3,["V / T / F","Forschung / Tor / Funk"])
		rows.insert(4,["C / Alt","Kopie / frei platzieren"])
		rows.insert(4,["F4 / J","Tonmischung / Nachtmodus"])
		rows.insert(5,["Umschalt","Mehrfachbau / Zaunknick"])
		rows.insert(6,["Strg+Z / Strg+Y","Zaun zurück / wiederholen"])
		rows.insert(7,["Pfeile / Enter","Bauplan wählen / nehmen"])
	if _rules.has("squad"):
		rows.insert(1,["Strg / Alt + 1–3","Trupp speichern / wählen"])
		rows.insert(2,["L","Lieferungen"])
	for i in rows.size():
		var above:=51+i*(21 if _rules.has("squad") else 23 if _v4 else 26)
		_line(_key_map,20,above,368,1)
		var shortcut:=_label(_key_map,rows[i][0],20,above+1,158,25,14,ACCENT,true)
		var description:=_label(_key_map,rows[i][1],179,above+1,211,25,14)
		if rows[i][0]=="V / T / F":
			_help_hotkeys=shortcut
			_help_channels=description
	var y:=477 if _v4 else 384
	var save:=_button(_key_map,"save",20,y,179,42,_file_action.bind("save"))
	var load_btn:=_button(_key_map,"load",209,y,179,42,_file_action.bind("load"))
	_label(save,"F5   Speichern",0,0,179,42,15,PALE,true,true)
	_label(load_btn,"F9   Laden",0,0,179,42,15,PALE,true,true)
	if _v4:
		_restart=_button(_key_map,"restart",20,527,368,39,_restart_selected.bind(true))
		_label(_restart,"Neues Lager beginnen",0,0,368,39,14,ACCENT,true,true)
		_confirmation=_box(Control.new(),_key_map,20,523,368,48)
		var cancel:=_button(_confirmation,"cancel_restart",0,0,202,48,_restart_selected.bind(false))
		_label(cancel,"Abbrechen",0,0,202,48,14,PALE,true,true)
		var confirm:=_button(_confirmation,"confirm_restart",210,0,158,48,_file_action.bind("restart"))
		_label(confirm,"Fortschritt verwerfen",0,0,158,48,13,CORAL,true,true)
		_confirmation.hide()

func _restart_selected(confirm:bool):
	_confirmation.visible=confirm
	_restart.visible=not confirm

func _file_action(key:String):
	_help()
	action.emit(key)

func _help():
	_palette.reset_keyboard()
	if _v4: _restart_selected(false)
	if _trade:
		_trade.hide()
		_set_selected("trade",false)
	_key_map.visible=not _key_map.visible
	_set_selected("help",_key_map.visible)
	_reveal_workspace()
	_refresh_hint()

func _reveal_workspace():
	var open:bool=not _key_map.visible and not (_trade and _trade.visible)
	_dock.visible=open
	_inspector.visible=open and (_person>=0 or _building>=0)
	if _morning: _morning.workspace()

func _hide_catalog():
	if _morning: _morning.toggle_catalog(false)

func dismiss_help() -> bool:
	if _trade and _trade.visible:
		toggle_trade()
		return true
	if not _key_map.visible:
		if _palette.reset_keyboard():
			_refresh_hint()
			return true
		if _morning and _morning.catalog_open:
			_hide_catalog()
			return true
		return false
	_help()
	return true

func catalog_key(key:int):
	if not visible or _key_map.visible or (_trade and _trade.visible) or (_end and _end.visible): return
	if _morning and _kind=="" and not _morning.catalog_open:
		_morning.toggle_catalog(true)
	_palette.keyboard(key)

func _build_feed():
	_hint=_panel(558,73)
	_hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_hint.hide()
	_hint_title=_label(_hint,"",14,7,530,27,16,ACCENT,true,true)
	_hint_text=_label(_hint,"",14,34,530,27,14,PALE,false,true)
	_tip=_panel(640,48)
	_tip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_tip.hide()
	_tip_label=_label(_tip,"",12,0,616,48,15,PALE,true,true)
	_tip_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_tip_label.add_theme_constant_override("line_spacing",0)
	_tip_label.max_lines_visible=2
	if _rules.get("generation",5)>=7:
		_staff_card=_box(Control.new(),_tip,0,0,640,48)
		_staff_icon=_icon(_staff_card,"garden",5,2,44)
		_staff_site=_label(_staff_card,"",56,1,300,23,15,PALE,true)
		_staff_detail=_label(_staff_card,"",56,22,300,23,14,MINT)
		var jump:=_button(_staff_card,"staff_jump",532,4,100,40,_inspect_staff)
		_staff_action=_label(jump,"",0,0,100,40,14,ACCENT,true,true)
		_staff_card.hide()
	if _rules.has("squad"):
		_reward=_panel(308,62)
		_reward.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_reward.add_theme_stylebox_override("panel",_skin(Color("16272bf9"),7,Color("d4a967"),true))
		_reward_icon=_icon(_reward,"guards",8,5,52)
		_reward_title=_label(_reward,"",68,4,232,26,17,ACCENT,true)
		_reward_detail=_label(_reward,"",68,30,232,24,14,PALE,true)
		_reward.hide()
	if _v4:
		_alert=_panel(364,48)
		_alert.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_alert.add_theme_stylebox_override("panel",_skin(Color("38201efa"),9,Color("d57651"),true))
		_alert_text=_label(_alert,"",8,0,348,40,16,Color("ffd4aa"),true,true)
		_alert_bar=_bar(_alert,14,39,336,3,CORAL)
		if _rules.has("evacuation"):
			watch=DangerWatch.new()
			_alert.add_child(watch)
			watch.setup(self)
		_alert.hide()

func _layout():
	if not is_instance_valid(_key_map): return
	var w:=_root.size.x
	var h:=_root.size.y
	_palette.adapt(h)
	var scale_top:=minf(1.,(w-2*MARGIN-24)/1064.)
	var scale_dock:=minf(.94,(w-2*MARGIN)/_dock.size.x)
	if _v4 and _orders and not _morning:
		# Keep the entire left column above the expanded building dock, even
		# on shorter windows. Switching into placement must not move this HUD.
		var dock_height:float=_palette.SHORT_HEIGHT if h<810. else _palette.HEIGHT
		var space:=h-MARGIN-dock_height*scale_dock-YTOP-32.
		scale_top=minf(scale_top,maxf(.1,space/(TOP+61.+_camp_bar.size.y+_orders.size.y)))
	_brand.scale=Vector2.ONE*scale_top
	_resources.scale=_brand.scale
	_speed.scale=_brand.scale
	_brand.position=Vector2(MARGIN,YTOP)
	_squad.scale=_brand.scale
	_squad.position=_brand.position+Vector2(0,TOP*scale_top+8)
	_speed.position=Vector2(w-MARGIN-_speed.size.x*scale_top,YTOP)
	if _event_card:
		_event_card.position=_speed.position+Vector2(0,TOP*scale_top+10)
		_event_card.scale=_speed.scale
	var left:=MARGIN+_brand.size.x*scale_top+12
	var right:=_speed.position.x-12-_resources.size.x*scale_top
	_resources.position=Vector2(roundf(clampf((w-_resources.size.x*scale_top)*.5,left,right)),YTOP)
	_dock.scale=Vector2.ONE*scale_dock
	_dock.position=Vector2(roundf((w-_dock.size.x*scale_dock)*.5),h-MARGIN-_dock.size.y*scale_dock)
	var start_y:=YTOP+TOP*scale_top+12.
	_inspector.scale=Vector2.ONE*minf(1.,(_dock.position.y-start_y-14.)/LONG)
	_inspector.position=Vector2(w-MARGIN-WIDTH*_inspector.scale.x,_dock.position.y-LONG*_inspector.scale.y-14)
	_key_map.scale=Vector2.ONE*minf(1.,(h-start_y-MARGIN)/_key_map.size.y)
	_key_map.position=Vector2(w-MARGIN-_key_map.size.x*_key_map.scale.x,start_y)
	var room_left:float=_squad.position.x+_squad.size.x*scale_top+10.
	var room_right:float=w-MARGIN-maxf(WIDTH*_inspector.scale.x,312.)-10.
	_tip.size.x=clampf(room_right-room_left,320.,372. if _staff_card and _staff_card.visible else 640.)
	_tip_label.size.x=_tip.size.x-24.
	if _staff_card:
		_staff_card.size.x=_tip.size.x
		_buttons.staff_jump.position.x=_tip.size.x-108
		_staff_site.size.x=_tip.size.x-170
		_staff_detail.size.x=_staff_site.size.x
	_tip.position=Vector2(roundf(clampf((w-_tip.size.x)*.5,room_left,room_right-_tip.size.x)),YTOP+TOP*scale_top+12)
	if _alert:
		_alert.position=Vector2(roundf((w-_alert.size.x)*.5),_tip.position.y)
		if _alert.visible: _tip.position.y+=55
	if _trade:
		_camp_bar.position=_squad.position+Vector2(0,61*scale_top+8)
		_camp_bar.scale=_brand.scale
		_orders.position=_camp_bar.position+Vector2(0,_camp_bar.size.y*scale_top+8)
		_orders.scale=_brand.scale
		var available:=Vector2(w-room_left-MARGIN,h-start_y-58.-MARGIN)
		_trade.scale=Vector2.ONE*minf(1.,minf(available.y/_trade.size.y,available.x/_trade.size.x))
		var center:Vector2=(Vector2(w,h)-_trade.size*_trade.scale)*.5
		_trade.position=Vector2(maxf(center.x,room_left),maxf(center.y,start_y+58.)).round()
		_end.position=((Vector2(w,h)-_end.size)*.5).round()
	if _morning: _morning.layout()
	if watch:
		# Dawn can expand the inspector after the common layout pass.
		var limit:=w-MARGIN
		for panel in [_inspector,_key_map,_event_card]:
			if panel and panel.visible and panel.position.y<_alert.position.y+_alert.size.y:
				limit=minf(limit,panel.position.x-8.)
		_alert.scale=Vector2.ONE*clampf((limit-room_left)/_alert.size.x,.5,1.)
		var span:=_alert.size.x*_alert.scale.x
		_alert.position.x=roundf(clampf((w-span)*.5,room_left,limit-span))
	_palette.layout()
	_position_hint()

func _position_hint():
	var limit:=_root.size.x
	if _inspector.visible: limit=_inspector.position.x-10
	_hint.scale=Vector2.ONE*minf(1.,(limit-18.)/_hint.size.x)
	_hint.position=Vector2(roundf((limit-_hint.size.x*_hint.scale.x)*.5),_dock.position.y-_hint.size.y*_hint.scale.y-12)
	if _morning and not _dock.visible: _hint.position.y=_morning.hint_y()

func blocks_world_at(point:Vector2) -> bool:
	if not visible: return false
	for panel in _panels:
		if panel.visible and panel.mouse_filter!=Control.MOUSE_FILTER_IGNORE and panel.get_global_rect().has_point(point):
			return true
	return false

func toast(message:String,bad:=false):
	if message.is_empty(): return
	if _staff_card and _staff_card.visible:
		_notice_site=-1
		_staff_card.hide()
		_tip_label.show()
		_tip.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_layout()
	_tip_label.text=message
	_tip_label.add_theme_color_override("font_color",CORAL if bad else PALE)
	_tip.modulate.a=1.
	_tip.show()
	_toast_time=3.1
	set_process(true)

func show_notice(s:Dictionary):
	# All notices share the same timer and space. Only a fresh assignment
	# from the simulation gets a shortcut, never a restored or inferred one.
	toast(s.message)
	var id:int=s.get("staff_notice_site",-1)
	if not _staff_card or id<0 or id>=s.buildings.size(): return
	var site:Dictionary=s.buildings[id]
	var worker:int=site.get("auto_person",-1)
	if worker<0 and not site.get("staff_waiting",false): return
	_notice_site=id
	_notice_worker=worker
	_staff_icon.texture=_art.get_icon(str(worker) if worker>=0 else site.kind)
	_staff_site.text=_catalog[site.kind].name
	_staff_detail.text="%s · Automatisch"%s.people[worker].name if worker>=0 else "Arbeitskraft fehlt"
	if _morning and site.kind=="garden" and worker>=0:
		_staff_detail.text="%s übernimmt die Ernte"%s.people[worker].name
	_staff_detail.add_theme_color_override("font_color",MINT if worker>=0 else CORAL)
	_staff_action.text="Umteilen" if worker>=0 else "Besetzen"
	_tip_label.hide()
	_staff_card.show()
	_tip.mouse_filter=Control.MOUSE_FILTER_STOP
	_toast_time=4.2
	_layout()

func _process(delta:float):
	_toast_time=maxf(0.,_toast_time-delta)
	_tip.modulate.a=minf(1.,_toast_time/.28)
	if _toast_time==0.:
		_tip.hide()
		set_process(false)

func clear_reward():
	_reward_until=-1
	if _reward: _reward.hide()
	if _notice_site>=0:
		_tip.hide()
		_notice_site=-1

func show_progress(before:Dictionary,after:Dictionary,rate:int):
	if not _reward or after.outcome!="playing": return
	# Compare only successive live frames. A loaded rank, returned cargo or
	# reopened inventory must never trigger the reward a second time.
	for i in [6,7]:
		var p:Dictionary=after.people[i]
		if p.rank<=before.people[i].rank: continue
		var trait_name:String=preload("res://squad_ui.gd").TRAITS[p.rank-1]
		_reward_icon.texture=_art.get_icon(str(i))
		_reward_title.text=p.name+"   ·   "+tr("Rang %d")%p.rank
		_reward_detail.text=tr(trait_name)+"   ·   I  "+tr("Ausbildung")
		_reward_begin=after.tick
		_reward_until=after.tick+60*rate
		return
	for i in [6,7]:
		var p:Dictionary=after.people[i]
		var g:Dictionary=p.guard
		if g.bonus_amount<=before.people[i].guard.bonus_amount: continue
		_reward_icon.texture=_art.get_icon(g.bonus_item)
		_reward_title.text="+%d "%g.bonus_amount+tr(_rules.campaign.names[g.bonus_item])
		_reward_detail.text=p.name+"   ·   "+tr("Auf dem Rückweg")
		_reward_begin=after.tick
		_reward_until=after.tick+52*rate
		return

func sync(snapshot:Dictionary,ui:Dictionary):
	if _notice_site>=0 and _tip.visible:
		var site:Dictionary=snapshot.buildings[_notice_site] if _notice_site<snapshot.buildings.size() else {}
		if site.get("auto_person",-1)!=_notice_worker or (_notice_worker<0 and not site.get("staff_waiting",false)):
			_tip.hide()
			_notice_site=-1
	var next_kind:String=ui.get("kind","")
	var next_person:int=ui.get("selected_person",-1)
	var next_building:int=ui.get("selected_building",-1)
	if next_person>=snapshot.people.size(): next_person=-1
	if next_building>=snapshot.buildings.size(): next_building=-1
	var details_changed:=next_person!=_person or next_building!=_building
	if next_kind!=_kind or details_changed:
		_palette.reset_keyboard()
		_kind=next_kind
		_person=next_person
		_building=next_building
		_key_map.hide()
		_set_selected("help",false)
		_set_selected("team",_person>=0)
		if _trade and _trade.visible:
			_trade.hide()
			_set_selected("trade",false)
		_reveal_workspace()
		_hover=""
		_last_details=""
		_position_hint()
	_reason=ui.get("reason","")
	var rate:int=ui.get("speed",1)
	_chosen=ui.get("squad",[])
	if _trade: _sync_campaign(snapshot,ui)
	if _event_card:
		var story:Dictionary=snapshot.get("opportunity",{})
		_event_card.visible=not story.is_empty() and story.get("unlocked",true) and not story.resolved and snapshot.outcome=="playing" and _kind=="" and _person<0 and _building<0 and not _key_map.visible and not _trade.visible
		if _event_card.visible:
			_event_title.text=story.name
			_event_deadline.text="R    ENTSCHEIDUNG  ·  BIS TAG %d"%story.until
	_palette.sync(snapshot,ui)
	var dark:=int(ui.get("night",false))
	if dark!=_last_weather:
		_last_weather=dark
		_day_icon.texture=_art.get_icon("moon" if dark else "sun")
	var hours:String=ui.get("time","") if _morning else "Tag %d   %s"%[ui.get("day",1),ui.get("time","")]
	if _clock.text!=hours: _clock.text=hours
	for speed in [0,1,2,4]: _set_selected("speed"+str(speed),rate==speed)
	_set_selected("night",ui.get("always_day",false))
	_sync_stocks(snapshot)
	if _reward:
		_reward.visible=_reward_until>snapshot.tick and not _key_map.visible and not _trade.visible and snapshot.outcome=="playing"
		if _reward.visible:
			var fade:=clampf(float(_reward_until-snapshot.tick)/maxf(1.,(_reward_until-_reward_begin)*.16),0.,1.)
			_reward.modulate.a=fade
			_reward.position=Vector2(roundf((_root.size.x-_reward.size.x)*.5),_tip.position.y+55.-8.*(1.-fade))
	for i in 2:
		var unit:Dictionary=snapshot.people[6+i]
		var guard:Dictionary=unit.guard
		var card:Array=_unit_cards[i]
		var key:="unit"+str(6+i)
		_set_selected(key,6+i in _chosen or _person==6+i)
		card[0].text=unit.name
		card[1].text="F%d  ·  %d"%[i+1,unit.get("reserve",guard.bolts if guard.gear else guard.arrows)]
		card[2].value=guard.hp/float(snapshot.stats.guard_health)
		if card.size()>3:
			card[3].get_parent().visible=unit.rank>0
			card[3].text=str(unit.rank)
		_hints[key]=[unit.name+"   ·   "+str(guard.xp)+" EP", "F%d wählen   ·   Rechtsklick für Marsch, Ziel, Hochsitz oder Fundort"%[i+1]]
	if _person>=0:
		_sync_person(snapshot.people[_person],snapshot)
	elif _building>=0:
		var site:Dictionary=snapshot.buildings[_building]
		_sync_site(snapshot,site)
		if site.has("damage"):
			_crew_type.text="Stufe %d   ·   %d / %d LP"%[site.level,site.max_hp-site.damage,site.max_hp]
			if site.has("repair_seconds"): _activity.text="Reparatur · %d s"%site.repair_seconds
	if _morning: _morning.sync(snapshot,ui)
	_refresh_hint(false)

func _sync_stocks(s:Dictionary):
	var team:int=s.people.size()
	if _available_workers:
		var free_workers:=0
		for person in s.people:
			if person.job!="guard" and person.station<0 and person.state not in ["sleep","injured","sheltered","fleeing"]: free_workers+=1
		_available_workers.text=tr("%d frei")%free_workers
		_hints.people=["Bewohner","Wach und ohne feste Arbeitsstelle"]
		if _morning:
			_hints.people=["%d Bewohner  ·  %d Betten"%[team,s.beds],"Freie Arbeitskräfte  ·  %d wach und ohne feste Stelle"%free_workers]
	var meal_left:=ceili(s.meal_in/20.)
	var signature:="%d,%d,%d,%d,%d,%d,%d,%d"%[s.wood,s.food,s.capacity,team,s.beds,meal_left,s.meal_cost,s.hungry]
	_stores_total=int(s.get("stocks",{}).get("fish",0)+s.get("stocks",{}).get("stew",0))
	signature+=","+str(_stores_total)
	if signature==_last_status: return
	_last_status=signature
	_next_meal="Nächste Mahlzeit in %d s   ·   %d Nahrung benötigt"%[meal_left,s.meal_cost]
	if _stores_total: _next_meal+=" · %d Fisch/Eintopf"%_stores_total
	if s.hungry>0: _next_meal+="   ·   %d hungrig"%s.hungry
	_hints.food=["Nahrung",_next_meal]
	if team!=_team_size:
		_team_size=team
		for i in _portraits.size():
			_portraits[i].visible=i<team
			if i<team:
				var individual:Dictionary=s.people[i]
				_hints["who"+str(i)]=[individual.name,individual.bio]
	for key in _stats:
		var record:Dictionary=_stats[key]
		var total:int=s[key] if key!="people" else team
		var capacity:int=s.capacity if key!="people" else s.beds
		var value:="%d / %d"%[total,capacity]
		if key=="people" and _available_workers: value="%d/%d"%[total,capacity]
		if record.label.text!=value:
			record.label.text=value
			var pt:=19 if value.length()>8 else 21
			if key=="people" and _available_workers: pt=15 if value.length()>4 else 19
			record.label.add_theme_font_size_override("font_size",pt)
			record.bar.value=float(total)/maxi(1,capacity)
		if key=="food":
			record.label.add_theme_color_override("font_color",CORAL if total+_stores_total<s.meal_cost or s.hungry>0 else PALE)

func _mode(is_person:bool):
	var dy:=0 if is_person else -49
	if _staff_switch:
		_staff_switch.hide()
		_staff_badge.hide()
		_crew_bio.position.x=PADDING
		_crew_bio.size.x=WIDTH-2*PADDING
	if _copy_button:
		_copy_button.visible=not is_person
		_crew_type.size.x=WIDTH-100 if is_person else 146
	_jobs.visible=is_person
	_roster.visible=is_person
	_site_tools.visible=not is_person
	_guard_tools.hide()
	_inspector.size.y=LONG
	_close.position.y=64+dy
	_crew_name.position.y=63+dy
	_crew_type.position.y=94+dy
	_crew_art.position.y=61+dy
	_crew_bio.position.y=136+dy
	_activity.position.y=185+dy
	_meter.position.y=217+dy
	_numbers.position.y=226+dy
	if not _morning: _inspector.position.y=_dock.position.y-_inspector.size.y*_inspector.scale.y-14

func _sync_person(person:Dictionary,s:Dictionary):
	if _last_details!=person.name:
		_mode(true)
		_last_details=person.name
		_crew_art.texture=_art.get_icon(str(_person))
		_crew_name.text=person.name
		_crew_type.text=person.trait
		_crew_bio.text=person.bio
		for i in _portraits.size(): _set_selected("who"+str(i),_person==i)
	for i in _portraits.size():
		var guard_only:bool=person.job=="guard"
		_portraits[i].visible=i<s.people.size() and (not guard_only or s.people[i].job=="guard")
		_portraits[i].position.x=(i-6)*42 if guard_only else i*32
		if guard_only: _set_selected("who"+str(i),i in _chosen or _person==i)
	if _extra: _extra.hide()
	var home:String=_catalog[s.buildings[person.home].kind].name
	if person.job=="guard":
		var g:Dictionary=person.guard
		_jobs.hide()
		_guard_tools.show()
		_crew_type.text="Rang %d   ·   %d EP   ·   %d LP"%[person.rank,g.xp,g.hp]
		var weapon:String=["Bogen","Armbrust","Impulsarmbrust"][g.gear]
		_crew_name.text=person.name if _chosen.size()<2 else "Silas + Juna"
		_crew_bio.text="%s   ·   %d m Reichweite\nRechtsklick auf Boden, Ziel oder Hochsitz."%[weapon,person.get("reach",s.stats.guard_range)]
		if person.get("posted",false): _crew_bio.text="Hochsitz   ·   %d m Reichweite\nHalt zum Absteigen · Rechtsklick auf Ziel"%person.reach
		_meter.show()
		_meter.value=g.hp/float(s.stats.guard_health)
		_activity.text="%s   ·   %d Pfeile   ·   %d Bolzen"%[person.activity,g.arrows,g.bolts]
		_numbers.text="Lager   ·   %d Pfeile   ·   %d Bolzen   ·   %d Zellen"%[s.arrows,s.bolts,s.get("cells",0)]
		if person.get("posted",false): _activity.text="%s   ·   %d Pfeile am Hochsitz"%[person.activity,person.reserve]
		if g.get("search",0)>0:
			_meter.value=person.progress
			_activity.text="Durchsucht Fundort   ·   %d %%"%int(person.progress*100.)
		if _chosen.size()>1:
			_crew_type.text="2 Wachen   ·   Gruppenbefehle"
			_activity.text="Silas  %d LP     ·     Juna  %d LP"%[s.people[6].guard.hp,s.people[7].guard.hp]
			_meter.value=(s.people[6].guard.hp+s.people[7].guard.hp)/(2.*s.stats.guard_health)
		var traits:=["Selbstheilung","Reichweite","Schussrate","Schutz","Sprint"]
		var learned:=" · ".join(traits.slice(0,person.rank))
		_skills.text=learned if person.rank else "Erfahrung pro Treffer und besiegtem Gegner"
		if person.rank<5: _skills.text+="\nAb %d EP   ·   %s"%[(person.rank+1)*s.stats.rank_step,traits[person.rank]]
		if _chosen.size()>1: _skills.text="Rechtsklick erteilt beiden Wachen einen Befehl. Einzelporträt für Rang und Fähigkeiten."
		if _buttons.has("scout") and g.has("talent"):
			if _chosen.size()>1:
				_skills.text="Strg + 1–3 speichert den Trupp. Alt + 1–3 wählt ihn aus."
			elif g.escort>=0: _skills.text="Begleitet "+s.people[g.escort].name
			for skill in ["scout","medic","stamina"]:
				var button:Button=_buttons[skill]
				_set_selected(skill,g.talent==skill)
				button.disabled=not g.talent.is_empty() or _chosen.size()>1 or person.rank<_rules.squad.talent_rank
				button.modulate.a=.56 if button.disabled and g.talent!=skill else 1.
		_hints.equip=["Ausrüstung wechseln","Ab Rang 3 mit Bolzen oder mit Zellen aus dem Arsenal."]
		_hints.restock=["Vorrat ergänzen","Füllt die Köcher aus dem gemeinsamen Lager."]
		return
	_crew_type.text=person.trait+"  ·  "+home
	if person.has("job_locked"):
		_hints.jobauto=["Flexibel","Gibt die Person für neue Arbeitsplätze frei."]
		if person.job_locked: _crew_type.text=person.trait+"  ·  "+tr("Feste Aufgabe")
	for key in ROLES: _set_selected("job"+key,person.station<0 and key==person.job)
	if _activity.text!=person.activity: _activity.text=person.activity
	_meter.visible=person.state in ["harvest","build","split"] or person.get("working",false)
	_meter.value=person.progress
	var cargo:="Leere Hände" if person.amount==0 else "%d %s dabei"%[person.amount,ROLES.get(person.cargo,"Pfeile")]
	var status:="%s   ·   %d geliefert"%[cargo,person.delivered]
	if person.station>=0: status=_catalog[s.buildings[person.station].kind].name+"   ·   "+cargo
	if person.has("injury"):
		status="%d / %d LP   ·   %s"%[person.health,person.health+person.injury,cargo]
		_meter.visible=true
		_meter.value=person.health/float(person.health+person.injury)
	if _numbers.text!=status: _numbers.text=status

func _sync_site(s:Dictionary,site:Dictionary):
	var item:Dictionary=_catalog[site.kind]
	if _last_details!=site.kind:
		_mode(false)
		_last_details=site.kind
		_crew_art.texture=_art.get_icon(site.kind)
		_crew_name.text=item.name
		_crew_type.text="%d × %d m"%[site.w,site.d]
		_crew_bio.text=item.desc
	_house=site.beds>0
	if _lamp_btn: _lamp_btn.hide()
	if _extra: _extra.hide()
	_kit.show()
	_crew_name.text="Munitionsmacher" if site.kind=="smith" and site.level==2 else item.name
	_crew_type.text="Stufe %d   ·   %d × %d m"%[site.level,site.w,site.d]
	_meter.visible=not site.ready or site.upgrading
	_meter.value=site.progress
	_site_tools.visible=site.ready
	if _staff_switch:
		_staff_switch.visible=site.ready and site.has("auto_staff")
		_staff_badge.visible=_staff_switch.visible and site.workers.size()==1
		_crew_bio.position.x=63 if _staff_badge.visible else PADDING
		_crew_bio.size.x=178-_crew_bio.position.x if _staff_switch.visible else WIDTH-2*PADDING
	if not site.ready:
		_activity.text="Im Bau   ·   %d %%"%floori(site.progress*100.)
		var builders:PackedStringArray=[]
		for p in s.people:
			if p.task=="build" and p.target==site.id: builders.append(p.name)
		_numbers.text=", ".join(builders) if builders.size() else "Wartet auf Baukräfte"
		return
	var members:Array=site.residents if _house else site.workers
	var names:PackedStringArray=[]
	for id in members: names.append(s.people[id].name+(" (schläft)" if s.people[id].state=="sleep" else ""))
	if _staff_badge and _staff_badge.visible:
		var worker:Dictionary=s.people[members[0]]
		_staff_badge.texture=_art.get_icon(str(worker.id))
		var detail:String=worker.activity
		if detail=="Zum Arbeitsplatz": detail="Unterwegs"
		if worker.state=="post": detail="Im Dienst"
		_crew_bio.text=worker.name+"\n"+tr(detail)
	else:
		_crew_bio.text=", ".join(names) if names.size() else ("Noch unbewohnt" if _house else "Noch keine feste Arbeitskraft")
	_activity.text="%d / %d Betten belegt"%[members.size(),site.beds] if _house else "%d / %d zugewiesen   ·   %d vor Ort"%[members.size(),site.level,site.present]
	match site.kind:
		"garden": _numbers.text="%d / %d Gemüse zur Abholung"%[site.stock,site.limit]
		"cabin": _numbers.text="Wohnraum für die Siedlung"
		"tent","depot": _numbers.text="Gemeinsames Lager   ·   %d je Ware"%s.capacity
		"smith": _numbers.text="Vorrat   ·   %d Pfeile   ·   %d Bolzen"%[s.arrows,s.bolts]
		"tower":
			var mode:="Wache fehlt" if not site.present else ("Pfeile fehlen" if not site.stock else "Einsatzbereit")
			_numbers.text="%s   ·   %d / %d Pfeile"%[mode,site.stock,site.limit]
		_: _numbers.text="+%d Holz je Lieferung"%site.level
	_duty.text="Einziehen per Klick" if _house else "Arbeitsplatz zuweisen oder freigeben"
	if _staff_switch and _staff_switch.visible:
		_auto_staff=site.auto_staff
		_set_selected("auto_staff",_auto_staff)
		_staff_mode.text="Automatik an" if _auto_staff else "Automatik aus"
		if _auto_staff:
			_hints.auto_staff=["Automatik ausschalten","Besetzte Stellen bleiben erhalten. Freie Stellen bleiben offen."]
		else:
			_hints.auto_staff=["Automatisch besetzen","Die nächste freie Person übernimmt. Eine Baukraft bleibt frei."]
		if site.staff_waiting:
			_crew_bio.text="Arbeitskraft fehlt"
			_duty.text="Wartet auf eine freie Person"
		elif members.is_empty() and not _auto_staff:
			_crew_bio.text="Stelle freigehalten"
			_duty.text="Porträt wählen oder Automatik einschalten"
		elif site.auto_person>=0:
			_duty.text="Porträt wählen · Umteilen oder freigeben"
	for i in 10:
		var key:="place"+str(i)
		var present:bool=i<s.people.size() and (_house or (s.people[i].job=="guard" if site.kind=="tower" and _trade else s.people[i].job!="guard"))
		if site.kind=="wind": present=false
		_buttons[key].position.x=12+((i-6)*43 if site.kind=="tower" and _trade else i*32)
		_buttons[key].visible=present
		if not present: continue
		_set_selected(key,i in members)
		var p:Dictionary=s.people[i]
		var desc:String="Wohnort · "+_catalog[s.buildings[p.home].kind].name if _house else ("Frei einteilbar" if p.station<0 else "Arbeitsplatz · "+_catalog[s.buildings[p.station].kind].name)
		_hints[key]=[p.name,desc+"   ·   "+p.activity]
		if site.has("auto_staff"):
			if i in members:
				_hints[key]=[p.name+" · "+tr("Abmelden"),"Dieser Platz bleibt frei, bis du die Automatik wieder einschaltest."]
			elif members.size()>=site.level and site.auto_person>=0:
				_hints[key]=["%s übernimmt für %s"%[p.name,s.people[site.auto_person].name],desc]
	_buttons.upgrade.disabled=site.level==2 or site.upgrading
	_upgrade_detail.visible=not _buttons.upgrade.disabled and s.has("risk") and _palette!=null
	_upgrade.size.y=23 if _upgrade_detail.visible else 45
	if _upgrade_detail.visible: _upgrade_detail.text=_palette.upgrade_summary(item,s.risk.percent)
	_upgrade.text="Ausbauen   ·   %d Holz"%item.upgrade
	if site.level==2: _upgrade.text="Voll ausgebaut"
	if site.upgrading: _upgrade.text="Ausbau   ·   %d %%"%int(site.progress*100.)
	_kit.text=("Ausgebaut   ·   " if site.level==2 else "Stufe 2   ·   ")+item.benefit
	if site.kind=="smith" and site.level==2: _kit.text="Stellt Pfeile und Bolzen für die Armbrust her."
	if site.kind=="tower" and not site.stock: _kit.text="Die besetzte Schmiede liefert Pfeile direkt zum Hochsitz."
	if not _trade: return
	if site.kind=="tower":
		_duty.text="Bogenschützen · 1 Wache pro Plattform"
		var decks:=["Unten frei","Oben frei" if site.level==2 else "Ausbau für Oberdeck"]
		for i in site.workers:
			var p:Dictionary=s.people[i]
			decks[p.guard.deck]=p.name+(" oben" if p.guard.deck else " unten")+(" · %d m"%p.reach if p.posted else " unterwegs")
		_crew_bio.text="   /   ".join(decks)
		_kit.text="Unten %d m · Oben %d m · Rangbonus extra. Pfeile liefert die Schmiede."%s.deck_ranges
		if _v4:
			_lamp_btn.show()
			var sight_rules:Dictionary=_rules.get("watch",{})
			var parts:int=sight_rules.get("lamp_parts",2)
			var bonus:int=sight_rules.get("bonus",6)
			var on:bool=site.get("lantern",false)
			var sight:int=site.get("sight",0)
			_lamp_label.text="Laterne  ·  %d Bauteile"%parts
			if on: _lamp_label.text="Sicht   ·   %d m"%sight if sight else "Laterne   ·   Bereit"
			_lamp_label.add_theme_color_override("font_color",MINT if on else CORAL if s.stocks.parts<parts else ACCENT)
			_hints.lamp=["Hochsitzlaterne   ·   +%d m Nachtsicht"%bonus,"Nur bei besetztem Hochsitz. Wände und Felsen verdecken die Sicht."]
			_activity.text="%d / %d Wachen   ·   %d m Sicht"%[site.present,site.level,sight]
			_kit.text="Nachtsicht mit Laterne   ·   unten %d m, oben %d m. Die Sicht benötigt eine Wache."%[sight_rules.get("lower",10)+bonus,sight_rules.get("upper",14)+bonus]
		if site.level==2 and site.workers.size()==1:
			var only:Dictionary=s.people[site.workers[0]]
			if only.posted and only.guard.deck==0:
				_extra.show()
				_extra_cmd="upper"
				_extra_label.text=only.name+" aufs Oberdeck schicken"
	elif site.kind=="lab" and _v4:
		var tree:Dictionary=s.research
		var project:String=tree.current
		_numbers.text="%d Technologien erforscht"%tree.finished if project=="" else "%s · %d %%"%[project,int(tree.progress*100)]
		_meter.visible=site.upgrading or project!=""
		if not site.upgrading: _meter.value=tree.progress
		_extra.show()
		_extra_cmd="research"
		_extra_label.text="Forschungsbaum öffnen   ·   V"
	elif site.kind=="tent" and site.id==0:
		_numbers.text="Zelt   ·   %d / %d LP   ·   %d Betten"%[s.integrity,s.max_integrity,site.beds]
		_extra.visible=s.integrity<s.max_integrity
		_extra_cmd="repair"
		_extra_label.text="Reparieren · 6 Holz + 1 Bauteil"
	elif item.has("recipe"):
		if site.get("automated",false):
			_activity.text="Automatisiert   ·   V für Einstellungen"
		if site.kind=="wind":
			_duty.text="Automatischer Betrieb ohne Personal"
			_crew_bio.text="Batterien speichern die erzeugte Energie."
			_activity.text="Windkraft"
		_numbers.text="%s   ·   %d %s"%[site.status,s.stocks[item.recipe.product],s.names[item.recipe.product]]
		_meter.visible=true
		if not site.upgrading: _meter.value=site.production/(100.*item.recipe.ticks)
		_extra.show()
		_extra_cmd="toggle"
		_extra_label.text=("Fortsetzen" if site.paused else "Anhalten")+"   ·   "+("%d Zellen"%item.recipe.yield_by_level[site.level-1] if site.kind=="arsenal" else _recipe(item.recipe,s.names,site.level))

	_kit.visible=not _extra.visible

func _refresh_hint(refresh_palette:=true):
	if not is_instance_valid(_hint): return
	# sync() already updated the catalog. Direct hover events still need it immediately.
	if refresh_palette: _palette.refresh()
	var title:=""
	var desc:=""
	var color:=ACCENT
	if _key_map.visible or (_trade and _trade.visible) or (_end and _end.visible):
		_hint.hide()
		_last_hint=""
		return
	if _hover in _hints:
		title=_hints[_hover][0]
		desc=_hints[_hover][1]
	elif _palette.compact and _reason!="" and not _palette.preview.visible:
		title=_reason
		color=CORAL
	var signature:=title+desc
	if signature==_last_hint: return
	_last_hint=signature
	_hint.visible=title!=""
	if _hint.visible:
		_hint_title.text=title
		_hint_title.add_theme_color_override("font_color",color)
		_hint_text.text=desc
		_position_hint()


func _campaign_panels():
	_camp_bar=_panel(236,155 if _v4 else 95)
	_wave=_label(_camp_bar,"",13,2,211,23,16,ACCENT,true)
	_info=_label(_camp_bar,"",13,24,211,18,14,PALE)
	_hp=_bar(_camp_bar,14,43,207,4,MINT)
	_supply=_label(_camp_bar,"",13,48,211,19,14,MUTED)
	if _v4:
		var risk_button:=_button(_camp_bar,"risk",7,68,222,81,_risk_info)
		risk_button.add_theme_stylebox_override("normal",_skin(Color("412924"),4,Color("9e553c")))
		risk_button.add_theme_stylebox_override("hover",_skin(Color("583326"),4,Color("e99161")))
		_line(risk_button,0,2,3,77,Color("f67b55"))
		_risk_title=_label(risk_button,"Zusatzhorde",10,2,116,26,15,PALE,true)
		_risk=_label(risk_button,"",125,0,88,30,21,Color("ffb28a"),true)
		_risk.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		_risk_bar=_bar(risk_button,10,30,203,5,Color("f87e54"))
		_risk_growth=_box(ColorRect.new(),risk_button,10,30,0,5) as ColorRect
		_risk_growth.color=ACCENT
		_risk_caption=_label(risk_button,"",10,36,113,22,14,PALE)
		_risk_change=_label(risk_button,"",121,35,92,23,16,ACCENT,true)
		_risk_change.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		_risk_clock=_label(risk_button,"",10,57,115,21,14,MUTED)
		_risk_group=_label(risk_button,"",123,57,90,21,14,MUTED)
		_risk_group.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_orders=_panel(236,198 if _v4 else 94)
	if _rules.has("expeditions"):
		_event_card=_panel(287,68)
		var choice:=_button(_event_card,"council",4,4,279,60,action.emit.bind("council"))
		_line(choice,0,1,3,58,ACCENT)
		_icon(choice,"radio",12,11,38)
		_event_deadline=_label(choice,"",58,4,218,23,11,ACCENT,true)
		_event_title=_label(choice,"",58,25,218,29,17,PALE,true)
		_event_card.hide()
	for row in [["trade","B  Vorräte",6,6,110],["cache","X  Funde",6,50,110],["guards","I  Trupp" if _rules.has("squad") else "G  Trupp",120,50,110]]:
		var command:String="roster" if row[0]=="guards" and _rules.has("squad") else row[0]
		var btn:=_button(_orders,row[0],row[2],row[3],row[4],38,toggle_trade if row[0]=="trade" else action.emit.bind(command))
		_icon(btn,row[0],6,6,26)
		_label(btn,row[1],34,0,row[4]-36,38,14,PALE,true,true)
	var mute:=_button(_orders,"sound",104 if _v4 else 120,94 if _v4 else 6,60 if _v4 else 110,38,action.emit.bind("sound"),"Ton umschalten","M schaltet alle Geräusche ein oder aus.")
	_sound_label=_label(mute,"M  Ton",0,0,mute.size.x,38,14,PALE,true,true)
	if _v4:
		var radio:=_button(_orders,"radio",120,6,110,38,action.emit.bind("radio"),"Funk öffnen","F zeigt die Nachrichten im Tal.")
		radio.add_theme_stylebox_override("normal",_skin(Color("493525"),3,Color("ad7945")))
		_icon(radio,"radio",4,5,28)
		_label(radio,"F Funk",33,0,51,38,14,ACCENT,true,true)
		_radio_badge=_box(Panel.new(),radio,84,8,22,22)
		_radio_badge.add_theme_stylebox_override("panel",_skin(ACCENT,11))
		_radio_count=_label(_radio_badge,"",0,0,22,22,13,INK,true,true)
		_radio_badge.hide()
		var show_audio:=_file_action.bind("audio") if _rules.get("generation",5)>=8 else action.emit.bind("audio")
		var audio:=_button(_orders,"audio",168,94,62,38,show_audio,"Tonmischung","Lautstärke einstellen und Nachtmodus aktivieren.")
		_label(audio,"F4  Mix",0,0,62,38,14,PALE,true,true)
		var map:=_button(_orders,"map",6,94,94,38,action.emit.bind("map"),"Karte öffnen","K zeigt Wege, Gebäude und Fundorte im Tal.")
		_icon(map,"map",5,8,22)
		_label(map,"K  Karte",28,0,62,38,14,PALE,true,true)
		var lab:=_button(_palette.header,"lab_status",597,6,113,33,action.emit.bind("research"))
		_research_status=_label(lab,"",0,0,113,33,14,MINT,true,true)
		lab.hide()
		var goal:=_button(_orders,"goal",6,138,224,54,_next_step)
		goal.add_theme_stylebox_override("normal",_skin(Color("21413f"),3,Color("427c70")))
		_line(goal,0,0,3,54,MINT)
		_goal_heading=_label(goal,"NÄCHSTER SCHRITT",12,2,204,21,12,MINT,true)
		_goal_heading.add_theme_font_override("font",_tracking)
		_goal=_label(goal,"",12,21,204,27,16,PALE,true)
		_lamp_btn=_button(_site_tools,"lamp",110,27,216,42,_lamp)
		_icon(_lamp_btn,"lantern",4,6,30)
		_lamp_label=_label(_lamp_btn,"",36,0,179,42,13,ACCENT,true)
		_lamp_btn.hide()
	_extra=_button(_site_tools,"extra",16,132,310,44,_do_extra)
	_extra_label=_label(_extra,"",4,0,302,44,13,MINT,true,true)
	_extra.hide()
	_trade=_panel(794,516)
	_trade.hide()
	_label(_trade,"Wirtschaft",22,13,217,40,25,PALE,true)
	if _rules.has("deliveries"):
		var shipments:=_button(_trade,"deliveries",510,14,207,38,action.emit.bind("deliveries"))
		_label(shipments,"L   Lieferungen",0,0,207,38,16,ACCENT,true,true)
	else:
		_label(_trade,"Karte zum Bauen oder Standort ansehen",235,19,470,30,15,MUTED)
	var close:=_button(_trade,"trade_close",738,14,38,38,toggle_trade)
	_label(close,"×",0,0,38,36,22,PALE,true,true)
	for j in INDUSTRY.size():
		var kind:String=INDUSTRY[j]
		var item:Dictionary=_catalog[kind]
		var btn:=_button(_trade,"plan_"+kind,18+j%2*382,68+j/2*89,375,82,_industry.bind(kind))
		_icon(btn,kind,6,12,54)
		_label(btn,item.name,67,4,162,26,17,PALE,true)
		_label(btn,"%d Holz"%item.wood,262,4,100,25,14,ACCENT,true)
		_trade_rows[kind]=[_label(btn,"",67,30,302,22,13,MUTED),_label(btn,"",67,53,214,22,13,MINT,true)]
		var inspect:=_button(btn,"inspect_"+kind,281,50,88,27,_inspect_industry.bind(kind))
		_label(inspect,"Ansehen",0,0,88,27,13,ACCENT,true,true)
		inspect.hide()
	for j in 10:
		_stock_art[j]=_icon(_trade,"wood",20+j%5*153,432+j/5*36,33)
		var col:=_label(_trade,"",57+j%5*153,435+j/5*36,113,27,14,PALE,true)
		_stock_grid[j]=col
	_end_backdrop=_panel(1,1)
	_end_backdrop.add_theme_stylebox_override("panel",_skin(Color("081515a8"),0))
	_end_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_backdrop.hide()
	_end=_panel(498,256)
	_end.hide()
	_outcome=_label(_end,"",12,20,474,48,26,ACCENT,true,true)
	_result_text=_label(_end,"",12,71,474,36,16,PALE,false,true)
	_recap=_label(_end,"",12,106,474,32,14,MINT,true,true)
	_line(_end,24,151,450,1)
	for j in 2:
		var btn:=_button(_end,"end"+str(j),24+j*231,176,218,54,action.emit.bind(["load","new"][j]))
		_label(btn,["Spielstand laden","Neues Lager"][j],0,0,218,54,16,MINT,true,true)

func _do_extra():
	if _extra_cmd=="research":
		action.emit("research")
		return
	order.emit({"type":_extra_cmd,"site":_building})

func toggle_trade():
	if not _trade: return
	_palette.reset_keyboard()
	if _key_map.visible: _help()
	_trade.visible=not _trade.visible
	if _trade.visible and not _trade_snapshot.is_empty(): _update_trade(_trade_snapshot)
	_set_selected("trade",_trade.visible)
	_reveal_workspace()
	_refresh_hint()

func _industry(kind:String):
	toggle_trade()
	build_selected.emit(kind)

func _inspect_industry(kind:String):
	var ids:=[]
	for site in _trade_snapshot.buildings:
		if site.kind==kind: ids.append(int(site.id))
	if ids.is_empty():
		_industry(kind)
		return
	var idx:=(ids.find(_building)+1)%ids.size()
	toggle_trade()
	action.emit("inspect_"+str(ids[idx]))

func _recipe(rec:Dictionary,names:Dictionary,level:int)->String:
	var inputs:=PackedStringArray()
	for key in rec.inputs: inputs.append("%d %s"%[rec.inputs[key],names[key]])
	var line:=" + ".join(inputs)
	if line!="": line+=" → "
	return line+"%d %s"%[rec.yield_by_level[level-1],names[rec.product]]

func _sync_campaign(s:Dictionary,ui:Dictionary):
	_sound_label.text="M  Aus" if ui.get("muted",false) else "M  Ton"
	if _radio_badge:
		var ready:int=s.get("radio",{}).get("ready",0)
		_radio_badge.visible=ready>0
		_radio_count.text=str(ready) if ready<10 else "9+"
	_info.text="Zelt   %d / %d LP"%[s.integrity,s.max_integrity]
	_hp.value=s.integrity/float(s.max_integrity)
	var wave_text:="Lager gesichert"
	var wave_color:=CORAL if s.threats else ACCENT
	if not s.wave.is_empty():
		var label:="Vortrupp" if s.wave.day<7 else "Welle %d"%(s.completed-1)
		wave_text="%s · Tag %d, 20 Uhr"%[label,s.wave.day]
		if s.tick>=s.wave.at or s.threats:
			wave_text="Angriff   ·   %d aktiv"%s.threats if s.threats else "Angriff im Anmarsch"
	_supply.text="%d Pfeile   ·   %d Zellen"%[s.arrows,s.stocks.cells]
	_end.visible=s.outcome!="playing"
	_end_backdrop.visible=_end.visible
	if _end.visible:
		_outcome.text="Ihr habt überlebt!" if s.outcome=="won" else "Das Lager ist gefallen"
		_result_text.text="Tag %d   ·   %d Angriffe abgewehrt   ·   %d besiegt"%[s.day,s.completed+int(s.get("risk",{}).get("cleared",0)),s.kills]
		_recap.text="%d Gebäude   ·   %d Bewohner"%[s.buildings.size(),s.people.size()]
		if s.has("research"): _recap.text+="   ·   %d Technologien"%s.research.finished
		if _trade.visible or _key_map.visible:
			_trade.hide()
			_key_map.hide()
			_reveal_workspace()
	_trade_snapshot=s
	if _v4: _sync_frontier(s,wave_text,wave_color,ui)
	else: _set_wave(wave_text,wave_color)
	if _trade.visible: _update_trade(s)

func _update_trade(s:Dictionary):
	for kind in INDUSTRY:
		var item:Dictionary=_catalog[kind]
		var row:Array=_trade_rows[kind]
		var locked:String=s.locks[kind]
		var details:="Freier Bauplatz" if kind!="fishery" else "Westliches Flussufer"
		if kind=="wind": details="Bau mit 2 Batterien und 2 Stahl"
		var level:=1
		var amount:=0
		for site in s.buildings:
			if site.kind==kind:
				amount+=1
				level=site.level
				details="Stufe %d · %s"%[level,site.status] if site.ready else "Im Bau"
		_buttons["inspect_"+kind].visible=amount>0
		row[1].size.x=211 if amount else 300
		if amount>1: details="%d Standorte"%amount
		row[0].text=_recipe(item.recipe,s.names,level)+"  /  %d s"%ceili(item.recipe.ticks/20.)
		row[1].text=locked if locked!="" else details
		row[1].add_theme_color_override("font_color",MINT if locked=="" else ACCENT)
		_buttons["plan_"+kind].modulate=Color.WHITE if locked=="" else Color("b9bdbb")
	var keys:Array=s.stocks.keys()+["bolts"]
	for j in keys.size():
		var key:String=keys[j]
		if not _stock_grid.has(j): break
		_stock_art[j].texture=_art.get_icon(key)
		_stock_grid[j].text="%s   %d"%[s.names.get(key,"Bolzen"),s.stocks.get(key,s.bolts)]


func _risk_info():
	if not _trade_snapshot.has("risk"): return
	var risk:Dictionary=_trade_snapshot.risk
	toast("%d Gebäude · %d m Radius · %d Punkte durch Bergung"%[risk.count,risk.distance,risk.get("noise",0)])

func _point_change(amount:float)->String:
	# Subtract unrounded probabilities, then round the difference once.
	var value:int=roundi(amount*10.)
	var text:="%.1f"%(value*.1)
	if TranslationServer.get_locale().begins_with("de"): text=text.replace(".",",")
	return ("+" if value>0 else "")+text

func _sync_risk(s:Dictionary,ui:Dictionary,risk:Dictionary):
	var starts:int=_rules.get("attention",{}).get("first_day",7)
	var enabled:bool=risk.get("enabled",s.day>=starts)
	var current:float=risk.percent
	var projected:Dictionary=ui.get("preview",{})
	var placing:bool=_catalog.has(ui.get("kind","")) and projected.has("percent")
	var after:float=projected.percent if placing else current
	var weight:float=risk.get("weight",_rules.get("attention",{}).get("weight",24))
	var baseline:float=risk.get("baseline",100./(1.+weight))
	var change:float=after-current if placing else risk.get("delta",current-baseline)
	var incoming:int=risk.get("warning",0)
	var seconds:int=incoming if incoming else risk.get("next",0)
	var group:int=risk.incoming if incoming else projected.get("group",risk.group) if placing else risk.group
	var schedule:String=risk.get("status","")
	var signature:=[current,after,change,baseline,placing,enabled,incoming,seconds,group,schedule,TranslationServer.get_locale()]
	if signature==_risk_signature: return
	_risk_signature=signature
	_risk.text=_palette.percentage(current)
	_risk_bar.value=clampf(current*.01,0.,1.)
	_risk_caption.text="Bau %s"%_palette.percentage(after) if placing else "Zuletzt"
	_risk_change.text="%s Pkt."%_point_change(change)
	_risk_change.add_theme_color_override("font_color",ACCENT if placing else CORAL if change>0 else MINT if change<0 else MUTED)
	# Highlight only the new interval. Never add a preview to the actual risk.
	var lo:=current if placing else current-change
	var unit:=_risk_bar.size.x*.01
	_risk_growth.position.x=_risk_bar.position.x+clampf(minf(lo,after),0.,100.)*unit
	_risk_growth.size.x=absf(after-lo)*unit
	_risk_growth.visible=absf(change)>=.05
	_risk_growth.color=ACCENT if placing else MINT if change<0 else Color("ffc19c")
	var time:="%02d:%02d"%[seconds/60,seconds%60]
	if incoming: _risk_clock.text="Ankunft %s"%time
	elif schedule=="finished": _risk_clock.text="Abgeschlossen"
	elif schedule=="waiting": _risk_clock.text="Prüfung ruht"
	elif enabled: _risk_clock.text="Prüfung %s"%time
	else: _risk_clock.text="Ab Tag %d"%starts
	_risk_group.text="—" if schedule=="finished" and not incoming else "%d Gegner"%group
	_hints.risk=["%s Prozentpunkte seit Start"%_point_change(current-baseline),
		"Neubauten und Bergungen erhöhen das Risiko. Ausbauen spart Platz."]
	if risk.has("march_threshold"):
		_hints.risk[1]="Bau und Bergung erhöhen das Risiko. Ab %d %% ziehen Streuner zum Lager."%risk.march_threshold

func _lamp():
	if _building<0: return
	if _trade_snapshot.buildings[_building].get("lantern",false):
		toast("Die Laterne erweitert die Nachtsicht einer anwesenden Wache.")
		return
	order.emit({"type":"lamp","site":_building})

func _next_step():
	if _goal_site>=0: action.emit("inspect_"+str(_goal_site))
	elif _target_kind=="guards": action.emit("guards")
	elif _target_kind=="research": action.emit("research")
	elif _target_kind=="cache": action.emit("cache")
	elif _target_kind!="": build_selected.emit(_target_kind)

func _set_wave(value:String,tint:Color):
	if _wave.text!=value: _wave.text=value
	if _wave.get_theme_color("font_color")!=tint: _wave.add_theme_color_override("font_color",tint)

func _sync_frontier(s:Dictionary,wave_text:String,wave_color:Color,ui:Dictionary):
	var risk:Dictionary=s.get("risk",{})
	var window:int=int(_rules.get("attention",{}).get("warning",600))/20
	var warning:int=risk.get("warning",0)
	var count:int=risk.get("incoming",0)
	if not warning and not s.wave.is_empty() and s.wave.at>s.tick and s.wave.at-s.tick<=window*20:
		warning=ceili((s.wave.at-s.tick)/20.)
		count=s.wave.count
	var show_warning:bool=warning>0 and s.outcome=="playing"
	if watch:
		watch.sync(s,warning)
		show_warning=show_warning or watch.visible
		_alert.mouse_filter=Control.MOUSE_FILTER_STOP if watch.visible else Control.MOUSE_FILTER_IGNORE
		_alert_text.visible=not watch.visible
		_alert_bar.visible=not watch.visible
	if show_warning!=_alert.visible:
		_alert.visible=show_warning
		if show_warning: _tip.hide()
		_tip.position.y=_alert.position.y+(55 if show_warning else 0)
	if _alert.visible and _alert_text.visible:
		_alert_text.text="%d Infizierte   ·   Ankunft in %d s"%[count,warning]
		_alert_bar.value=warning/float(maxi(window,1))
	if not risk.is_empty():
		_sync_risk(s,ui,risk)
		if s.threats>0 and s.threats==risk.get("marching",0):
			wave_text="%d Streuner im Anmarsch"%s.threats
		if warning>0:
			wave_text="%d Infizierte in %d s"%[count,warning]
			wave_color=CORAL
	_set_wave(wave_text,wave_color)
	var tree:Dictionary=s.get("research",{})
	if tree.is_empty(): return
	_buttons.lab_status.visible=tree.current!=""
	if tree.current!="":
		_research_status.text="Labor pausiert" if tree.paused else "Labor  %d %%"%int(tree.progress*100.)
		_hints.lab_status=[tree.current,"Labor pausiert" if tree.paused else "Im Labor arbeiten %d Personen."%tree.staff]
	_goal_site=-1
	var danger:bool=s.threats>0 or warning>0 or (watch and (watch.target>=0 or watch.fleeing>0))
	var goal_tint:=CORAL if danger else MINT
	if _goal_heading.get_theme_color("font_color")!=goal_tint: _goal_heading.add_theme_color_override("font_color",goal_tint)
	if danger:
		_goal_heading.text="LAGER IN GEFAHR"
		_target_kind="guards"
		_goal.text="G   Wachen wählen"
		_hints.goal=["Lager schützen","G wählt beide Wachen. Mit Z zur nächsten Gefahr springen."]
		return
	_goal_heading.text="NÄCHSTER SCHRITT"
	if s.integrity*2<s.max_integrity:
		_goal_site=0
		_goal.text="Zelt reparieren"
		_hints.goal=["Zelt reparieren","Zum Hauptquartier springen und die Reparatur starten."]
		return
	var first:={}
	for site in s.buildings:
		if not first.has(site.kind): first[site.kind]=site
	var priority:=["garden","lumber","cabin","smith","tower","lab"]
	var hints:=["Sichert Nahrung für das Lager.","Erhöht den Ertrag beim Holzsammeln.","Neue Betten schaffen Platz für weitere Bewohner.","Eine feste Arbeitskraft versorgt die Hochsitze.","Eine Wache zuweisen und den Vorrat im Blick behalten.","Im Labor können die ersten Projekte beginnen."]
	for j in priority.size():
		var kind:String=priority[j]
		if not first.has(kind):
			_target_kind=kind
			_goal.text=["3   Garten anlegen","2   Holzfällerlager","1   Hütte bauen","5   Schmiede bauen","6   Hochsitz bauen","Labor bauen"][j]
			_hints.goal=[_catalog[kind].name,hints[j]]
			return
		var b:Dictionary=first[kind]
		if not b.ready:
			_goal_site=b.id
			_goal.text="Baustelle   ·   %d %%"%int(b.progress*100.)
			_hints.goal=[_catalog[kind].name,"Zur Baustelle springen. "+hints[j]]
			return
		if kind in ["tower","smith","lab"] and b.workers.is_empty() and not b.get("automated",false):
			var staffed:=false
			for site in s.buildings:
				if site.kind==kind and not site.workers.is_empty(): staffed=true
			if staffed: continue
			_goal_site=b.id
			_goal.text={"smith":"Schmiede besetzen","tower":"Wache zuweisen","lab":"Labor besetzen"}[kind]
			_hints.goal=[_catalog[kind].name,hints[j]]
			return
	if tree.labs>0 and s.day>=2:
		for cache in s.caches:
			if not cache.empty and cache.has("artifact"):
				_target_kind="cache"
				_goal.text="X   Funde erkunden"
				_hints.goal=["Verlassene Dörfer","Mit G die Wachen wählen, mit X einen Fundort zeigen und rechts anklicken."]
				return
	_target_kind="research"
	_goal.text="Forschung öffnen"
	_hints.goal=["Forschung und Maschinen","Mit wenigen Personen mehr produzieren."]
