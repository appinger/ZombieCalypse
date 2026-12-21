extends "res://outpost.gd"
const SiteGrid=preload("res://site_grid.gd")
## Playable scene. The showcase and the playable colony share only visuals.
const Colony=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const Weather=preload("res://valley_weather.gd")
const OPTIONS="user://display.cfg"
var historical:bool="--v5" in OS.get_cmdline_user_args()
var release:int=5 if historical else (6 if "--v6" in OS.get_cmdline_user_args() else (7 if "--v7" in OS.get_cmdline_user_args() else 8))
var Slot={5:preload("res://frontier_store.gd"),6:preload("res://current_store.gd"),7:preload("res://highlands_store.gd"),8:preload("res://dawn_store.gd")}[release]
const LINES=["fence","gate","palisade"]
const STEP:=.05
const HOME_FOCUS:=Vector3(-.2,.82,1.5)
const HOME_ZOOM:=29.
const HOME_TURN:=24.
const HOME_TILT:=33.
const SPEEDS:=[0,1,2,4]
const KINDS:=["cabin","lumber","garden","depot","smith","tower","fishery","kitchen","salvage","foundry","clinic","wind","mill","arsenal","tent","lab"]
const HEIGHTS:={"tent":3.55,"cabin":4.37,"garden":.74,"lumber":3.36,"depot":3.32,"smith":3.3,"tower":6.5,"fishery":2.5,"kitchen":3.1,"salvage":3.6,"foundry":5.1,"clinic":3.3,"mill":3.7,"wind":7.6,"arsenal":3.5,"lab":4.1}
var sim
var snap:Dictionary
var defs:Dictionary
var stage_view
var dusk_view
var labels
var speed:=1
var last_speed:=1
var step_bank:=0.
var sequence:=0
var day:=1
var minute:=-1
var selected_person:=-1
var selected_building:=-1
var selected_source:=-1
var selected_zombie:=-1
var kind:=""
var prior_selection:={}
var blocked_target:=Vector3.INF
var over:={}
var reason:=""
var pointer:=Vector2.ZERO
var press_origin:=Vector2.ZERO
var button:=0
var dragging:=false
var dirty_hud:=true
var manual_light:=-1
var always_day:=false
var options:=ConfigFile.new()
var english:Translation
var language:="de"
var last_notice:=-1
var ghost_cell:=Vector2i(-999,-999)
var last_plan_tick:=-1
var follow:=""
var content:Node3D
var store=Slot.new()
var dawn=Slot.new(Slot.DAWN)
var recovery=Slot.new(Slot.RECOVERY)
const CHECKPOINT_SECONDS:=30.
var checkpoint_time:=0.
var checkpoint_writer:Thread
var checkpoint_start_us:=0
var checkpoint_tick:=0
var menu=preload("res://frontier_menu.gd").new()
var contrast_percent:=100
var archive=preload("res://research_ui.gd").new()
var atlas=preload("res://valley_map.gd").new()
var radio=preload("res://radio_ui.gd").new()
var dispatch=preload("res://delivery_ui.gd").new()
var headquarters=preload("res://headquarters.gd").new()
var roster=preload("res://squad_ui.gd").new()
var salvage=preload("res://loot_ui.gd").new()
var council=preload("res://decision_ui.gd").new()
var snapped:=false
var free_place:=false
var raw_cell:=Vector2i.ZERO
var walls
var line_anchor:Variant=null
var line_gate:Variant=null
var line_history:=0
var line_quote:={}
var line_cmd:={}
var risk_preview:={}
var flip:=false
var sentry_rate:=1
var first_light:=-1
var quality:=0
const QUALITY_LABELS=["Hoch","Ausgewogen","Sparsam"]
var next_zombie:=0
var started:=false
var squad:Array[int]=[]
var choose_escort:=false
var marquee:=false
var selected_cache:=-1
var next_cache:=0
var sound=preload("res://soundscape.gd").new()
var fx
var feedback:=[]
var last_order:=""
var session_log=preload("res://session_log.gd").new()
var quitting:=false
var handled_close:=false

func _notification(what:int):
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		session_log.record("window_close_request",snap,speed)
		if handled_close: _quit_game()

func _quit_game():
	if quitting: return
	quitting=true
	set_process(false)
	set_process_input(false)
	set_process_unhandled_input(false)
	get_viewport().gui_disable_input=true
	_finish_checkpoint()
	await sound.shutdown()
	if is_inside_tree(): get_tree().quit()

func _exit_tree():
	if handled_close: get_tree().auto_accept_quit=true
	_finish_checkpoint()
	session_log.finish(snap,speed)
	if english: TranslationServer.remove_translation(english)

func _set_language(code:String):
	language="en" if code=="en" else "de"
	if language=="en" and not english:
		english=preload("res://i18n/english.gd").new()
		TranslationServer.add_translation(english)
	elif language=="de" and english:
		TranslationServer.remove_translation(english)
		english=null
	TranslationServer.set_locale(language)
	get_window().title=tr("LastColony 3D  |  Funksignale  ·  V5.1" if historical else "LastColony 3D  |  Funksignale  ·  V%d"%release)
	dirty_hud=true

func _toggle_language():
	_set_language("en" if language=="de" else "de")
	options.set_value("display","language",language)
	_save_options()
	menu._refresh()

func _contrast_changed(value:float):
	contrast_percent=clampi(int(value),80,120)
	options.set_value("display","contrast",contrast_percent)
	_save_options()

func _save_options():
	if not qa and options.save(OPTIONS)!=OK:
		push_warning("Display settings could not be saved.")
		hud.toast("Einstellungen konnten nicht gespeichert werden.",true)

func _ready():
	qa="--camp-review" in OS.get_cmdline_user_args() or "--camp-test" in OS.get_cmdline_user_args() or "--camp-film" in OS.get_cmdline_user_args()
	if not qa: session_log.begin()
	if not qa and options.load(OPTIONS)==OK:
		always_day=options.get_value("display","always_day",false)==true
	_set_language(str(options.get_value("display","language","de")))
	match release:
		5: defs=Config.definitions()
		6: defs=Config.current()
		7: defs=Config.next_valley()
		8: defs=Config.dawn()
	sim=Colony.new()
	var seed_source:=RandomNumberGenerator.new()
	if not qa: seed_source.randomize()
	if not sim.initialize(731 if qa else seed_source.randi_range(1,2147483645),defs):
		session_log.record("invalid_content",snap,speed)
		push_error("Ungültige Lagerdaten.")
		get_tree().quit(1)
		return
	snap=sim.read_snapshot()
	_setup_materials()
	preload("res://field_materials.gd").install(materials)
	_setup_environment()
	env.ssao_detail=.61
	env.ssao_light_affect=.26
	env.ssao_ao_channel_affect=.22
	env.ssao_sharpness=.88
	env.glow_bloom=.018
	env.glow_intensity=.38
	# Two overlapping cascades give the playable area more texels per metre
	# than four quarter maps. Keep the high setting identical after cycling F3.
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits=true
	sun.shadow_blur=1.26
	sun.light_angular_distance=.68
	land=Land.new(self,materials,731)
	land.configure(defs.map)
	land.build()
	_build_content()
	add_child(cam)
	sound.terrain.configure(defs.valley)
	sound.score.album=release==8
	add_child(sound)
	sound.connect("mute_changed",func(): dirty_hud=true)
	if not qa: sound.read_preferences()
	cam.fov=33.
	cam.near=.085
	cam.far=195.
	cam.attributes=optics
	optics.dof_blur_far_transition=3.7
	labels=preload("res://field_labels.gd").new()
	add_child(labels)
	labels.game=self
	hud=preload("res://play_hud.gd").new()
	add_child(hud)
	hud.setup(snap.catalog,defs)
	hud.build_selected.connect(plan)
	hud.person_selected.connect(select_citizen)
	hud.job_selected.connect(assign_job)
	hud.speed_selected.connect(set_rate)
	hud.action.connect(menu_action)
	hud.order.connect(_post)
	add_child(archive)
	archive.setup(release)
	archive.pause_requested.connect(func(): set_rate(last_speed if speed==0 else 0))
	archive.order.connect(_post)
	archive.closed.connect(_archive_closed)
	archive.locate.connect(_focus_cache)
	archive.locate_person.connect(select_citizen)
	archive.build_lab.connect(_build_lab)
	archive.build_requested.connect(plan)
	add_child(atlas)
	atlas.setup(defs)
	atlas.closed.connect(_close_map)
	atlas.focus_requested.connect(_map_focus)
	atlas.dispatch.connect(_send_scout)
	add_child(radio)
	radio.setup()
	radio.closed.connect(_close_map)
	radio.order.connect(_radio_order)
	add_child(dispatch)
	dispatch.setup(self)
	dispatch.closed.connect(_close_deliveries)
	if dispatch.has_signal("locate"): dispatch.connect("locate",_locate_from_tent)
	dispatch.order.connect(_post)
	for panel in [headquarters,roster,salvage,council]:
		add_child(panel)
		panel.closed.connect(_close_map)
	headquarters.setup(defs)
	headquarters.order.connect(_post)
	headquarters.action.connect(menu_action)
	headquarters.locate.connect(_locate_from_tent)
	roster.setup()
	roster.order.connect(_post)
	roster.selected.connect(_select_squad)
	salvage.setup()
	salvage.dispatch.connect(_dispatch_loot)
	council.setup()
	council.order.connect(_post)
	add_child(menu)
	menu.setup(historical,defs.get("generation",5))
	var saved_contrast=options.get_value("display","contrast",100)
	if saved_contrast is int:
		menu.contrast.value=clampi(saved_contrast,80,120)
		contrast_percent=int(menu.contrast.value)
	menu.contrast.value_changed.connect(_contrast_changed)
	menu.choice.connect(_choose_menu)
	menu.language_changed.connect(_toggle_language)
	home(true)
	pointer=get_viewport().get_mouse_position()
	_sync_time()
	started=true
	_render(0.)
	if qa:
		var review=preload("res://frontier_review.gd").new()
		add_child(review)
		review.call_deferred("run",self)
	else:
		get_tree().auto_accept_quit=false
		handled_close=true
		if release==8 and "--continue" in OS.get_cmdline_user_args() and _restore(store,true):
			_render(0.)
		else:
			_show_menu(false)

func add_lamp(point:Dictionary,origin:Vector3):
	var lamp:=OmniLight3D.new()
	lamp.position=origin+point.p
	lamp.light_color=point.color
	lamp.omni_range=point.radius
	lamp.omni_attenuation=point.get("attenuation",1.45)
	lamp.shadow_enabled=quality==0 and point.get("shadow",false)
	if lamp.shadow_enabled: lamp.light_size=.236
	lamp.shadow_bias=.05
	lamp.distance_fade_enabled=true
	lamp.distance_fade_begin=62.
	# Beyond the close camera, keep the warm pool without a six-view cube map.
	lamp.distance_fade_shadow=21.
	lamp.distance_fade_length=22.
	content.add_child(lamp)
	points.append(point)
	lights.append(lamp)

func _build_content():
	if hud: hud.clear_reward()
	if content:
		content.visible=false
		content.queue_free()
		points.clear()
		lights.clear()
	content=Node3D.new()
	add_child(content)
	town=Town.new(content,materials,412)
	stage_view=preload("res://field_sites.gd").new(self,defs.map)
	stage_view.update(snap)
	if release==8: dusk_view=preload("res://airmail_view.gd").new(self)
	people=preload("res://people.gd").new(town,land)
	people.build_colony(snap)
	people.crowd=preload("res://distant_infected.gd").new(content)
	fx=preload("res://field_fx.gd").new(content,materials,land,snap)
	walls=preload("res://barrier_view.gd").new()
	content.add_child(walls)
	walls.setup()

func _restore(source=null,latest:=false)->bool:
	_finish_checkpoint()
	if source==null: source=store
	session_log.record("load_begin",snap,speed,{"dawn":source==dawn,"recovery":source==recovery,"latest":latest})
	# Manual menu choices keep their selected slot and primary-before-backup order.
	var saves:=[{"path":source.slot},{"path":source.slot+".bak"}]
	if latest: saves=store.resume_candidates([store,dawn,recovery])
	for save in saves:
		var path:String=save.path
		var payload:Dictionary=save.payload if latest else source.read(path)
		if payload.is_empty(): continue
		var candidate=Colony.new()
		if not candidate.initialize(731,defs) or not candidate.import_state(payload.state): continue
		if latest and candidate.result!="playing": continue
		_clear()
		sim=candidate
		sound.reset()
		feedback.clear()
		order_tick=-1000
		sequence=payload.sequence
		snap=sim.read_snapshot()
		first_light=snap.day if snap.minute>=360 else snap.day-1
		step_bank=0.
		checkpoint_time=0.
		last_notice=snap.message_tick
		minute=-1
		manual_light=-1
		_sync_time()
		set_rate(0)
		land.restore_wear(payload.get("wear"))
		_build_content()
		home(true)
		session_log.record("loaded",snap,speed,{"backup":path.ends_with(".bak"),"slot":path.get_file()})
		hud.toast("Sicherung geladen · Pause" if path.ends_with(".bak") else "Lager geladen · Leertaste zum Fortsetzen")
		return true
	session_log.record("load_failed",snap,speed)
	hud.toast("Kein passender Spielstand für dieses Lager gefunden.",true)
	return false

func home(snap_now:=false):
	follow=""
	target=HOME_FOCUS
	turn=HOME_TURN
	tilt=HOME_TILT
	zoom=HOME_ZOOM
	if snap_now:
		focus=target
		yaw=turn
		pitch=tilt
		distance=zoom

func _clear():
	prior_selection={}
	blocked_target=Vector3.INF
	choose_escort=false
	snapped=false
	if line_anchor!=null:
		button=0
		dragging=false
	if walls: walls.clear_plan()
	line_gate=null
	line_history=0
	line_anchor=null
	line_cmd={}
	line_quote={}
	risk_preview={}
	flip=false
	squad.clear()
	selected_cache=-1
	marquee=false
	selected_building=-1
	selected_source=-1
	selected_zombie=-1
	selected_person=-1
	kind=""
	reason=""
	follow=""
	last_plan_tick=-1
	stage_view.discard_plan()
	dirty_hud=true

func _finish_plan():
	var prior:=prior_selection
	_clear()
	if prior.is_empty(): return
	selected_person=prior.person
	squad.assign(prior.squad)
	selected_building=prior.building
	if prior.cache>=0 and not snap.caches[prior.cache].empty: selected_cache=prior.cache
	if prior.source>=0 and snap.sources[prior.source].stock>0: selected_source=prior.source
	if prior.zombie>=0 and snap.zombies[prior.zombie].hp: selected_zombie=prior.zombie

func plan(choice:String):
	if hud._trade.visible: hud.toggle_trade()
	hud._tip.hide()
	if kind==choice or (choice not in KINDS and choice not in LINES):
		_finish_plan()
		return
	if choice=="palisade" and not snap.palisade:
		hud.toast("Für Palisaden sechs Felder Holzzaun bauen.",true)
		return
	if snap.locks.get(choice,"")!="":
		hud.toast(snap.locks[choice],true)
		return
	var origin:=prior_selection
	if kind=="" and not historical:
		origin={"person":selected_person,"squad":squad.duplicate(),"building":selected_building,
			"source":selected_source,"cache":selected_cache,"zombie":selected_zombie}
	_clear()
	prior_selection=origin
	kind=choice
	sound.ui("plan")
	if zoom<17.:
		zoom=23.
		tilt=42.
	if tilt<28.: tilt=36.
	_update_pointer()

func _copy_plan():
	var which:=selected_building
	if over.get("type","")=="building": which=over.id
	if which<0 or which>=snap.buildings.size():
		hud.toast("Zeige auf ein Gebäude und drücke C, um es noch einmal zu bauen.")
		return
	var source:String=snap.buildings[which].kind
	if kind==source: return
	plan(source)
	if kind==source: hud.toast(snap.catalog[source].name+" · Umschalt für weitere Exemplare.")

# Project onto the perimeter of each neighbouring footprint. A valid cursor
# position always wins. Only offer a correction up to two cells away and
# revalidate it against the current simulation, including live destinations.
func _nearby_site(cell:Vector2i)->Vector2i:
	var spec:Dictionary=snap.catalog[kind]
	var lo:=Vector2i((int(spec.w)-1)/2,(int(spec.d)-1)/2)
	var hi:=Vector2i(int(spec.w)/2,int(spec.d)/2)
	var best:=cell
	var score:=INF
	for b in snap.buildings:
		var a:=Vector2i(b.pos)-Vector2i((int(b.w)-1)/2,(int(b.d)-1)/2)-hi-Vector2i(2,2)
		var z:=Vector2i(b.pos)+Vector2i(int(b.w)/2,int(b.d)/2)+lo+Vector2i(2,2)
		if cell.x<=a.x or cell.x>=z.x or cell.y<=a.y or cell.y>=z.y: continue
		for p:Vector2i in [Vector2i(a.x,cell.y),Vector2i(z.x,cell.y),Vector2i(cell.x,a.y),Vector2i(cell.x,z.y)]:
			var dist:=cell.distance_squared_to(p)
			if dist>4: continue
			var weight:=float(dist)+minf(.99,p.length_squared()*.0001)
			if weight<score and sim.can_build(kind,p.x,p.y)=="":
				best=p
				score=weight
	return best

func _post(command:Dictionary):
	sequence+=1
	if not sim.enqueue_command(snap.tick,sequence,command):
		sound.ui("deny")
		hud.toast("Der Auftrag konnte nicht erteilt werden.",true)
	elif speed==0:
		hud.toast("Pausiert · Auftrag startet beim Fortsetzen.")
	else: sound.ui("order")

func assign_job(id:int,job:String):
	if id>=0 and id<snap.people.size():
		_post({"type":"assign","person":id,"job":job})

func select_citizen(id:int,look:=true):
	_clear()
	if id<0 or id>=snap.people.size(): return
	selected_person=id
	if snap.people[id].job=="guard": squad.append(id)
	if look:
		follow="citizen"
		zoom=clampf(distance*.68,7.,18.)
		tilt=clampf(pitch,19.,44.)

# Choose a clear angle only on double-click. Subsequent camera rotation stays
# in the player's hands, even when the subject turns to walk in a new direction.
func _portrait(id:int):
	select_citizen(id)
	if selected_person<0: return
	var actor:Node3D=people.cast[id].root
	var point:=actor.position+Vector3.UP*actor.scale.y*1.14
	var front:=rad_to_deg(actor.rotation.y)
	for angle:float in [14.,-19.,38.,-43.,69.,-74.,110.,-122.,180.]:
		var ray:=Vector3.BACK.rotated(Vector3.UP,deg_to_rad(front+angle))
		var eye:=point+4.0*ray+Vector3.UP*.94
		if _clear_view(point,eye,id):
			zoom=4.11
			turn=front+angle
			tilt=13.2
			return
	zoom=6.9
	tilt=49.

func _clear_view(point:Vector3,eye:Vector3,id:int)->bool:
	for site in snap.buildings:
		var height:float=HEIGHTS[site.kind] if site.ready else 1.8
		if site.kind=="tower" and site.level==2: height=8.7
		var span:=Vector3(site.w*.77,height,site.d*.77)
		var center:=SiteGrid.position(site)
		var box:=AABB(Vector3(center.x-span.x*.5,0,center.y-span.z*.5),span)
		if box.intersects_segment(point,eye)!=null: return false
	for i in snap.people.size():
		if i==id: continue
		var other:Node3D=people.cast[i].root
		var head:=other.position+Vector3.UP*other.scale.y*1.54
		if other.visible and Geometry3D.get_closest_point_to_segment(head,point,eye).distance_squared_to(head)<.23:
			return false
	return true

func _facade(id:int):
	menu_action("inspect_"+str(id))
	var site:Dictionary=snap.buildings[id]
	if site.kind not in ["tent","cabin","lumber","depot"] or not site.ready: return
	turn=-26. if wrapf(yaw,-180.,180.)<0. else 26.
	tilt=24.
	zoom=16. if site.kind=="tent" else 15.
	target.y=1.77 if site.kind in ["tent","cabin"] else 1.37
	target.z+=.77

func set_rate(value:int):
	if value not in SPEEDS or (value>0 and snap.outcome!="playing"): return
	speed=value
	if value>0: last_speed=value
	dirty_hud=true

func menu_action(which:String):
	if release==8:
		if which=="danger":
			if not _modal(): _look_zombie(true)
			return
		if which=="radio" and not snap.radio.unlocked:
			hud.toast("Das Funkgerät empfängt ab Tag 2 um 06 Uhr.")
			return
		if which=="council" and not snap.opportunity.unlocked:
			hud.toast("Der Lagerrat trifft sich ab Tag 3 um 06 Uhr.")
			return
		if which=="research" and not snap.research.unlocked:
			hud.toast("Forschung ab dem zweiten Morgen mit fertigem Garten.")
			return
		if which=="first_truck":
			if not snap.caches.is_empty() and not snap.caches[0].empty:
				_open_salvage(0)
			else:
				_focus_cache(0)
			return
	if which.begins_with("deliveries_"):
		var index:=int(which.get_slice("_",1))
		if index<0 or index>=snap.buildings.size(): return
		selected_building=index
		which="deliveries"
	if which.begins_with("inspect_"):
		var id:=int(which.get_slice("_",1))
		if id>=0 and id<snap.buildings.size():
			_clear()
			selected_building=id
			var loc:=SiteGrid.position(snap.buildings[id])
			target=Vector3(loc.x,1.22,loc.y)
			zoom=20.
			tilt=34.
		return
	match which:
		"council":
			if snap.has("opportunity") and not snap.opportunity.resolved and _pause_panel():
				council.open(snap)
				if release==8: sound.ui("journal")
		"roster":
			if _pause_panel(): roster.open(snap,squad)
		"headquarters":
			_open_tent(0)
		"deliveries":
			if not snap.has("deliveries") or snap.outcome!="playing": return
			if hud._trade.visible: hud.toggle_trade()
			hud.dismiss_help()
			sound.close_panel()
			hud.visible=false
			labels.visible=false
			dispatch.open(snap,selected_building)
		"escort":
			if not squad.is_empty():
				choose_escort=true
				hud.toast("Rechtsklick auf die Person, die begleitet werden soll.")
		"copy": _copy_plan()
		"radio":
			if radio.visible: radio.close()
			elif snap.outcome=="playing":
				hud.dismiss_help()
				sound.close_panel()
				archive.close()
				_clear()
				sentry_rate=speed
				set_rate(0)
				hud.visible=false
				labels.visible=false
				radio.open(snap)
				sound.ui("radio")
		"map":
			if atlas.visible: atlas.close()
			elif snap.outcome=="playing":
				hud.dismiss_help()
				sound.close_panel()
				archive.close()
				sentry_rate=speed
				set_rate(0)
				hud.visible=false
				labels.visible=false
				atlas.open(snap,Vector2(focus.x,focus.z))
		"research":
			if archive.visible: archive.close()
			elif snap.outcome=="playing":
				_clear()
				hud.dismiss_help()
				sound.close_panel()
				archive.set_clock(speed)
				archive.open(snap)
				if release==8: sound.ui("journal")
				hud.visible=false
		"audio": sound.toggle_panel()
		"restart":
			session_log.record("restart",snap,speed)
			get_tree().reload_current_scene()
		"sound":
			sound.muted=not sound.muted
			sound.reset()
			sound.save_preferences()
			hud.toast("Ton aus" if sound.muted else "Ton an")
		"cache": _look_cache()
		"guards": _select_squad([6,7])
		"new":
			if snap.outcome!="playing":
				session_log.record("new_game",snap,speed)
				get_tree().reload_current_scene()
		"save":
			session_log.record("save_begin",snap,speed)
			var ok:bool=store.write(sim,sequence,land.saved_wear())
			session_log.record("save_end",snap,speed,{"ok":ok})
			hud.toast("Lager gespeichert." if ok else "Speichern fehlgeschlagen.",not ok)
		"load":
			if snap.outcome!="playing" and dawn.most_recent()>store.most_recent(): _restore(dawn)
			else: _restore()
		"home":
			_clear()
			home()
		"cancel": _finish_plan()
		"night":
			always_day=not always_day
			manual_light=-1
			options.set_value("display","always_day",always_day)
			_save_options()
			_sync_time()
			hud.toast("Immer Tag" if always_day else "Automatischer Tag- und Nachtwechsel")
	dirty_hud=true

func _sync_time():
	# One in-game day takes six real minutes at normal speed.
	var current:int=snap.minute
	minute=current
	day=snap.day
	dark=(not always_day and (minute<360 or minute>=1200)) if manual_light<0 else manual_light==1
	dirty_hud=true

func _sync_hud():
	if not dirty_hud: return
	dirty_hud=false
	if archive.visible:
		archive.set_clock(speed)
		archive.sync(snap)
	if radio.visible: radio.sync(snap)
	if dispatch.visible: dispatch.sync(snap)
	if headquarters.visible: headquarters.sync(snap)
	if roster.visible: roster.sync(snap)
	if salvage.visible: salvage.sync(snap)
	hud.sync(snap,{"kind":kind,"selected_person":selected_person,"selected_building":selected_building,
		"line_text":line_quote.get("label",""),"preview":risk_preview,"snapped":snapped,
		"squad":squad.duplicate(),"muted":sound.muted,"speed":speed,"reason":reason,"always_day":always_day,"night":dark,"day":day,"time":"%02d:%02d"%[minute/60,minute%60]})
	archive.show_pin(hud,snap)

func _advance_sim(delta:float):
	if speed<=0 or snap.outcome!="playing": return
	step_bank+=delta*speed
	var steps:=0
	# Keep backlogged ticks on slow frames. Never discard work or scale rates.
	# Account for roundoff at exact 50 ms boundaries (e.g. 60 × 1/30).
	while step_bank+1.e-10>=STEP and steps<64:
		step_bank=maxf(0.,step_bank-STEP)
		sim.step_tick()
		var cues:Array=sim.read_events()
		if not cues.is_empty():
			sound.play_events(cues)
			feedback.append_array(cues)
		steps+=1
	if steps>0:
		var previous:Dictionary=snap
		snap=sim.read_snapshot()
		hud.show_progress(previous,snap,speed)
		if selected_source>=0 and snap.sources[selected_source].stock<=0: selected_source=-1
		if selected_cache>=0 and snap.caches[selected_cache].empty: selected_cache=-1
		if snap.outcome!="playing":
			session_log.record("outcome",snap,speed)
			archive.close()
			sound.close_panel()
			_clear()
			set_rate(0)
			hud.visible=true
		if snap.minute>=360 and snap.day>first_light:
			if first_light>=0 and snap.outcome=="playing" and (not qa or "--test-dawn" in OS.get_cmdline_user_args()):
				session_log.record("dawn_begin",snap,speed)
				var ok:bool=dawn.write(sim,sequence,land.saved_wear())
				session_log.record("dawn_end",snap,speed,{"ok":ok})
				if not ok: hud.toast("Morgensicherung fehlgeschlagen.",true)
			first_light=snap.day
		while feedback.size() and feedback.front().tick<snap.tick-30: feedback.pop_front()
		_sync_time()
		stage_view.update(snap)
		land.track_walks(snap)
		if snap.message_tick>last_notice and snap.message!="":
			last_notice=snap.message_tick
			hud.show_notice(snap)
		if release==8 and snap.outcome=="playing":
			# Queue the existing background writer only after a site actually appears.
			if snap.buildings.size()>previous.buildings.size():
				checkpoint_time=CHECKPOINT_SECONDS
			if snap.radio.unlocked and not previous.radio.unlocked:
				sound.ui("radio")
				hud.toast("F   Erste Nachricht von Ida · Die alte Brücke")
			elif snap.opportunity.unlocked and not previous.opportunity.unlocked:
				hud.toast("R   Der Lagerrat hat sich versammelt.")
		dirty_hud=true

func _checkpoint(delta:float):
	if checkpoint_writer and not checkpoint_writer.is_alive(): _finish_checkpoint()
	# Count active real time, independent of the chosen simulation speed.
	# Do not replace a usable checkpoint from a menu, a paused load or a loss.
	if menu.visible or speed<=0 or snap.outcome!="playing": return
	checkpoint_time+=delta
	if checkpoint_time<CHECKPOINT_SECONDS or checkpoint_writer: return
	checkpoint_time=0.
	checkpoint_start_us=Time.get_ticks_usec()
	checkpoint_tick=snap.tick
	session_log.record("checkpoint_begin",snap,speed)
	# Capture on the game thread. Serialize, verify and rotate off the render
	# path. A single writer must join before reading, exiting or changing slots.
	var save:Callable=recovery.write_state.bind(sim.export_state(),sequence,land.saved_wear().duplicate())
	checkpoint_writer=Thread.new()
	if checkpoint_writer.start(save,Thread.PRIORITY_LOW)!=OK:
		checkpoint_writer=null
		_checkpoint_result(save.call())

func _finish_checkpoint():
	if not checkpoint_writer: return
	var ok:bool=checkpoint_writer.wait_to_finish()==true
	checkpoint_writer=null
	_checkpoint_result(ok)

func _checkpoint_result(ok:bool):
	session_log.record("checkpoint_end",snap,speed,{"ok":ok,"saved_tick":checkpoint_tick,"duration_us":Time.get_ticks_usec()-checkpoint_start_us})
	if not ok and is_instance_valid(hud) and hud.is_inside_tree():
		hud.toast("Zwischenstand konnte nicht gesichert werden.",true)

func _process(delta:float):
	if qa or not started: return
	session_log.pulse(snap,speed,menu.visible)
	if menu.visible:
		sound.update(snap,focus,yaw,rain,true,0,delta)
		return
	_advance_sim(delta)
	_checkpoint(delta)
	_render(delta)

func _render(delta:float):
	var mix:=clampf(step_bank/STEP,0.,1.)
	clock=maxf(0.,(snap.tick-1+mix)*STEP)
	# Sub-minute interpolation prevents four visible shadow jumps per second.
	# Compute the day from the same clock to avoid a discontinuity at midnight.
	var total_minutes:float=defs.campaign.opening_minute+clock/(STEP*defs.campaign.minute_ticks)
	var solar_time:=fposmod(total_minutes,1440.)
	rain=Weather.rainfall(1+floori(total_minutes/1440.),solar_time)
	wet=rain>0.
	if manual_light>=0:
		night=float(manual_light)
	else:
		night=0. if always_day else Weather.daylight_mix(solar_time)
	if always_day and manual_light<0: solar_time=780.
	people.observer=cam.position
	# Crowds use the shared animated meshes sooner in overhead views. Use
	# active threats only, so dead waves never degrade a later close-up.
	var density:=smoothstep(24.,84.,float(snap.threats))
	people.crowd_range=lerpf([42.,34.,27.][quality],[23.,20.,17.][quality],density)
	people.animate_colony(snap,clock,mix)
	dispatch.animate(snap,mix)
	stage_view.animate(snap,clock)
	fx.draw(snap,feedback,clock,mix,people)
	sound.update(snap,focus,yaw,rain,speed==0 and snap.outcome=="playing",speed,delta)
	if not qa and not _modal() and not sound.blocks_world_at(pointer) and not hud._trade.visible:
		var dir:=Vector3(axis(KEY_D,KEY_A),0,axis(KEY_S,KEY_W)).limit_length()
		var spin:=axis(KEY_E,KEY_Q)
		if dir!=Vector3.ZERO or spin!=0.:
			if not dir.is_zero_approx(): follow=""
			target+=dir.rotated(Vector3.UP,deg_to_rad(yaw))*maxf(2.6,distance*.37)*delta
			turn+=spin*delta*71.
	if follow=="citizen" and selected_person>=0:
		var actor:Node3D=people.cast[selected_person].root
		var height:=lerpf(1.51,1.05,smoothstep(1.65,4.2,distance))
		if snap.people[selected_person].state=="sheltered":
			target=HOME_FOCUS
			zoom=maxf(zoom,15.)
			tilt=maxf(tilt,35.)
		else: target=actor.position+Vector3.UP*(height*actor.scale.y)
	elif follow=="zombie" and selected_zombie>=0:
		if snap.zombies[selected_zombie].detected:
			target=people.cast[snap.people.size()+selected_zombie].root.position+Vector3.UP*.94
	if selected_zombie>=0 and (snap.zombies[selected_zombie].hp==0 or not snap.zombies[selected_zombie].detected):
		selected_zombie=-1
		follow=""
	_free_bounds()
	var blend:=1.-exp(-delta*(17. if dragging else 9.))
	focus=focus.lerp(target,blend)
	yaw+=wrapf(turn-yaw,-180.,180.)*blend
	pitch=lerpf(pitch,tilt,blend)
	distance=lerpf(distance,zoom,blend)
	if not follow.is_empty() and distance<10.:
		focus=target
	_position_camera()
	if defs.valley.has("bounds"): land.ease_camera(cam,focus,delta)
	# Tighten the first cascade when inspecting a resident. Long-range
	# coverage remains available when the camera moves back to the town.
	var far_camera:=smoothstep(6.,43.,distance)
	sun.directional_shadow_max_distance=clampf(distance*1.72+10.,26.,[106.,88.,72.][quality])
	sun.directional_shadow_split_1=lerpf(.25,.55,far_camera)
	env.ssao_radius=lerpf(.36,1.18,smoothstep(3.,25.,distance))
	env.ssao_intensity=lerpf(2.57,3.18,far_camera)
	if distance<9.:
		optics.dof_blur_amount=lerpf(.084,.035,smoothstep(1.7,7.,distance))
		optics.dof_blur_far_distance=distance+.62
	effects.showers.position=Vector3(focus.x,0,focus.z)
	_apply_scene_lighting()
	var arc:=clampf((solar_time-360.)/840.,0.,1.)
	var daylight:=sin(arc*PI)
	var sunset:=(1.-daylight)*(1.-night) if manual_light<0 else 0.
	sun.rotation_degrees=Vector3(-lerpf(19.+30.*daylight,32.,night),lerpf(-77.+137.*arc,81.,night),0)
	sun.light_color=sun.light_color.lerp(Color("ffae74"),sunset*.77)
	sun.light_energy*=1.-sunset*.25
	env.adjustment_saturation=lerpf(1.09,1.04,night)
	env.adjustment_contrast=Weather.contrast(night,contrast_percent)
	env.ambient_light_color=Color("accde5").lerp(Color("71add4"),night)
	env.ambient_light_energy=lerpf(.64,.39,night)
	sun.light_color=sun.light_color.lerp(Color("fff4df"),.54*(1.-night)*(1.-rain))
	sun.light_color=sun.light_color.lerp(Color("8fd0ed"),.5*night)
	env.volumetric_fog_density=env.volumetric_fog_density*.68+.0009*sunset
	env.volumetric_fog_emission=env.volumetric_fog_emission.lerp(Color("a7cdd7"),.58*(1.-night))
	env.volumetric_fog_emission=env.volumetric_fog_emission.lerp(Color("ff894d"),sunset)
	if release==8: Weather.district(env,sun,defs.valley,focus,distance,night,rain)
	if dusk_view:
		dusk_view.animate(snap,clock,mix,night,rain,quality)
		sound.fly_over(dusk_view.plane.body)
		Weather.evening(env,sun,night,rain,sunset)
	_update_pointer()
	walls.sync(snap,line_quote)
	_sync_hud()
	labels.visible=hud.visible and not _modal()
	if labels.visible: labels.queue_redraw()

func _free_bounds():
	zoom=clampf(zoom,1.59 if follow=="citizen" else 2.1,79.)
	tilt=clampf(tilt,8.,79.)
	target.x=clampf(target.x,defs.map.min_x-7.,defs.map.max_x+4.)
	target.z=clampf(target.z,defs.map.min_z-4.,defs.map.max_z+4.)
	target.y=clampf(target.y,.55,6.)

func _modal()->bool:
	return menu.visible or archive.visible or atlas.visible or radio.visible or dispatch.visible or headquarters.visible or roster.visible or salvage.visible or council.visible

func _pause_panel()->bool:
	if _modal() or snap.outcome!="playing": return false
	hud.dismiss_help()
	if hud._trade.visible: hud.toggle_trade()
	sound.close_panel()
	sentry_rate=speed
	set_rate(0)
	hud.visible=false
	labels.visible=false
	button=0
	dragging=false
	marquee=false
	return true

func _open_tent(id:int):
	if id<0 or id>=snap.buildings.size() or not _pause_panel(): return
	_clear()
	selected_building=id
	over={}
	headquarters.open(snap,id)

func _locate_from_tent(person:int,site:int):
	if person>=0: select_citizen(person)
	elif site>=0: menu_action("inspect_"+str(site))

func _open_salvage(id:int):
	if id<0 or id>=snap.caches.size() or snap.caches[id].empty or not _pause_panel(): return
	selected_cache=id
	salvage.open(snap,id,squad)

func _dispatch_loot(person:int,cache_id:int,choice:int):
	_select_squad([person])
	selected_cache=cache_id
	var source:Dictionary=snap.caches[cache_id]
	order_point=Vector3(source.pos.x,.84,source.pos.y)
	order_tick=snap.tick
	last_order="Durchsuchen"
	if choice==0: _post({"type":"search","person":person,"cache":cache_id})
	else: _post({"type":"expedition","person":person,"cache":cache_id,"choice":choice})

func _blocked(p:Vector2)->bool:
	return _modal() or sound.blocks_world_at(p) or (hud.visible and hud.blocks_world_at(p))

func ground_point(p:Vector2)->Vector3:
	var o:=cam.project_ray_origin(p)
	var dir:=cam.project_ray_normal(p)
	if dir.y>=-.002: return Vector3.INF
	var floor_y:=0.
	var hit:Vector3
	for i in 3:
		hit=o+dir*((floor_y-o.y)/dir.y)
		floor_y=land.height(hit.x,hit.z)
	return hit

func _update_pointer():
	if _blocked(pointer) or (dragging and line_anchor==null):
		over={}
		stage_view.hide_plan()
		if not line_quote.is_empty():
			line_quote={}
			dirty_hud=true
		return
	if line_history and button==0 and (kind=="" or kind in LINES) and snap.outcome=="playing":
		if line_quote.get("history",0)!=line_history or last_plan_tick!=snap.tick:
			line_quote=sim.barriers.history_preview(sim,line_history==2)
			line_quote.history=line_history
			last_plan_tick=snap.tick
			if not line_quote.segments.is_empty(): ghost_cell=line_quote.segments.back().pos
			dirty_hud=true
		if not line_quote.segments.is_empty(): return
		line_quote={}
	elif line_quote.has("history"):
		line_quote={}
		last_plan_tick=-1
		dirty_hud=true
	if kind=="":
		over=pick_at(pointer)
		return
	over={}
	var hit:=ground_point(pointer)
	if not hit.is_finite():
		stage_view.hide_plan()
		line_quote={}
		return
	var cell:=Vector2i(roundi(hit.x),roundi(hit.z))
	if kind in LINES:
		_line_preview(cell)
		return
	if cell==raw_cell and snap.tick==last_plan_tick and stage_view.shape.visible: return
	raw_cell=cell
	if not free_place:
		if kind=="fishery" and absi(cell.x-int(defs.campaign.bank_x))<8: cell.x=int(defs.campaign.bank_x)
		if sim.can_build(kind,cell.x,cell.y)!="": cell=_nearby_site(cell)
	snapped=cell!=raw_cell
	ghost_cell=cell
	last_plan_tick=snap.tick
	risk_preview=sim.preview_risk(cell)
	dirty_hud=true
	var result:String=sim.can_build(kind,cell.x,cell.y)
	if result!=reason:
		reason=result
		dirty_hud=true
	stage_view.show_plan(kind,cell,result=="",snap.catalog[kind])

func pick_at(p:Vector2)->Dictionary:
	# Use the exact rendered actor roots, including interpolation between ticks.
	var best:={}
	var dist:=INF
	for i in people.cast.size():
		if i<snap.people.size() and not people.cast[i].root.visible: continue
		if i>=snap.people.size() and not snap.zombies[i-snap.people.size()].hp: continue
		var base:Vector3=people.cast[i].root.position
		if cam.is_position_behind(base): continue
		var feet:=cam.unproject_position(base)
		var head:=cam.unproject_position(base+Vector3.UP*1.97)
		var near:=Geometry2D.get_closest_point_to_segment(p,feet,head)
		var score:=near.distance_to(p)
		var is_human:bool=i<snap.people.size()
		if score<clampf(feet.distance_to(head)*.24,10.,82.) and score<dist:
			best={"type":"person" if is_human else "zombie","id":i if is_human else i-snap.people.size()}
			dist=score
	if not best.is_empty(): return best
	var o:=cam.project_ray_origin(p)
	var d:=cam.project_ray_normal(p)
	for group in [snap.buildings,snap.sources,snap.caches]:
		for item in group:
			var b:bool=item.has("ready")
			if not b and (item.get("empty",false) or item.get("stock",1)<=0): continue
			var size:Vector3
			if b:
				size=Vector3(item.w*.91,(8.7 if item.kind=="tower" and item.level==2 else HEIGHTS[item.kind]) if item.ready else 1.8,item.d*.9)
			else:
				size=Vector3(2.83,5.17 if item.kind=="wood" else (3.8 if item.has("theme") else 1.8),2.83)
			var center:Vector2=SiteGrid.position(item) if b else item.pos
			var box:=AABB(Vector3(center.x-size.x*.5,0,center.y-size.z*.5),size)
			var point=box.intersects_ray(o,d)
			if point!=null and o.distance_to(point)<dist:
				dist=o.distance_to(point)
				best={"type":"building" if b else ("cache" if item.has("loot") else "source"),"id":item.id}
	return best

func click(p:Vector2,repeat:bool=false):
	if _blocked(p): return
	pointer=p
	if kind!="":
		_update_pointer()
		if kind in LINES:
			_place_line()
			return
		if not stage_view.shape.visible: return
		if reason!="":
			sound.ui("deny")
			hud.toast(reason,true)
			return
		_post({"type":"build","kind":kind,"x":ghost_cell.x,"z":ghost_cell.y})
		if not repeat: _finish_plan()
		return
	var obj:=pick_at(p)
	if not obj.is_empty(): sound.ui("select")
	if obj.get("type")=="cache" and not historical:
		_open_salvage(obj.id)
		return
	if obj.get("type")=="building" and snap.buildings[obj.id].kind=="tent" and snap.buildings[obj.id].ready:
		_open_tent(obj.id)
		return
	if repeat and obj.get("type")=="person" and snap.people[obj.id].job=="guard":
		var chosen:=squad.duplicate()
		if chosen.has(obj.id): chosen.erase(obj.id)
		else: chosen.append(obj.id)
		_select_squad(chosen)
		return
	_clear()
	match obj.get("type",""):
		"person": select_citizen(obj.id,false)
		"building": selected_building=obj.id
		"source": selected_source=obj.id
		"cache": selected_cache=obj.id
		"zombie": selected_zombie=obj.id

var order_point:=Vector3.ZERO
var order_tick:=-1000
func _select_squad(ids:Array):
	_clear()
	for i in ids:
		if i>=0 and i<snap.people.size() and snap.people[i].job=="guard" and i not in squad:
			squad.append(i)
	if not squad.is_empty(): selected_person=squad[0]

func _marquee(extend:bool):
	var ids:Array=squad.duplicate() if extend else []
	var area:=Rect2(press_origin,pointer-press_origin).abs()
	for p in snap.people:
		if p.job!="guard": continue
		var point:Vector3=people.cast[p.id].root.position
		if cam.is_position_behind(point): continue
		var a:=cam.unproject_position(point)
		var b:=cam.unproject_position(point+Vector3.UP*1.82)
		if area.intersects(Rect2(a,b-a).abs().grow(5.)): ids.append(p.id)
	_select_squad(ids)

func _look_cache():
	for k in snap.caches.size():
		var j:int=next_cache%snap.caches.size()
		next_cache+=1
		var cache:Dictionary=snap.caches[j]
		if cache.empty: continue
		var group:=squad.duplicate()
		_select_squad(group)
		selected_cache=j
		target=Vector3(cache.pos.x,.84,cache.pos.y)
		zoom=14.
		tilt=29.
		return
	hud.toast("Alle Fundorte sind durchsucht.")

func _command_at(p:Vector2):
	if squad.is_empty():
		_finish_plan()
		return
	blocked_target=Vector3.INF
	var obj:=pick_at(p)
	var mode:String=obj.get("type","")
	if choose_escort:
		if mode!="person" or obj.id in squad:
			hud.toast("Wähle eine andere Person als Ziel.",true)
			return
		for i in squad: _post({"type":"escort","person":i,"target":obj.id})
		choose_escort=false
		return
	var hit:=ground_point(p)
	if not hit.is_finite(): return
	last_order="Marsch"
	order_point=hit
	if mode=="person" and snap.people[obj.id].get("posted",false):
		obj.id=snap.people[obj.id].guard.tower
		mode="building"
	if mode=="zombie":
		last_order="Angriff"
		for i in squad: _post({"type":"attack","person":i,"enemy":obj.id})
		order_point=people.cast[snap.people.size()+obj.id].root.position
	elif mode=="cache":
		if not historical:
			_open_salvage(obj.id)
			return
		selected_cache=obj.id
		last_order="Durchsuchen"
		_post({"type":"search","person":squad[0],"cache":obj.id})
	elif mode=="building" and snap.buildings[obj.id].kind=="tower":
		var site:Dictionary=snap.buildings[obj.id]
		var free:int=site.level-site.workers.size()
		if not site.ready or free<=0:
			hud.toast("Hochsitz noch im Bau." if not site.ready else "Alle Plattformen belegt.",true)
			return
		last_order="Aufsteigen"
		for i in squad:
			if i in site.workers or free<=0: continue
			_post({"type":"station","person":i,"site":obj.id})
			free-=1
		var center:=SiteGrid.position(site)
		order_point=Vector3(center.x,.05,center.y)
	else:
		if defs.valley.has("bounds") and fx.dressing:
			var foot:Vector2=atlas.ridge_foot(fx.dressing.pick_ridge(cam.project_ray_origin(p),hit),snap,Vector2(cam.position.x,cam.position.z))
			if foot.is_finite(): hit=Vector3(foot.x,0,foot.y)
		var cell:=Vector2i(roundi(hit.x),roundi(hit.z))
		var slots:Array=sim.reachable_formation(cell,squad)
		if slots.size()<squad.size():
			blocked_target=Vector3(cell.x,.15,cell.y)
			# Find the nearest walkable group footprint in a small search ring.
			# No world click may issue a partial order for just one guard.
			for radius in [1,2,3,4,5,6]:
				var best_dist:=2147483647
				for z in range(-radius,radius+1):
					for x in range(-radius,radius+1):
						if maxi(absi(x),absi(z))!=radius: continue
						if x*x+z*z>=best_dist: continue
						var candidate:Array=sim.reachable_formation(cell+Vector2i(x,z),squad)
						if candidate.size()==squad.size():
							slots=candidate
							best_dist=x*x+z*z
				if slots.size()==squad.size(): break
			if slots.size()<squad.size():
				order_point=blocked_target
				order_tick=snap.tick
				last_order="Kein Zugang"
				hud.toast("Kein erreichbarer Platz in der Nähe.",true)
				return
			cell=slots[0]
			hud.toast("Weg blockiert · Nächstes freies Feld gewählt.")
		for idx in squad.size(): _post({"type":"move","person":squad[idx],"point":slots[idx]})
		order_point=Vector3(cell.x,.05,cell.y)
	order_tick=snap.tick

func _look_zombie(priority:=false):
	if hud.watch:
		hud.watch.scan(snap)
		var current:=selected_zombie if follow=="zombie" and not priority else -1
		var id:int=hud.watch.next_contact(current)
		if id>=0:
			_select_squad(squad.duplicate())
			selected_zombie=id
			follow="zombie"
			# Keep orientation and enough ground in view for squad orders.
			tilt=43.
			zoom=20.
			return
		if priority or hud.watch.fleeing+hud.watch.sheltered>0:
			home()
			return
	var group:=squad.duplicate()
	_select_squad(group)
	if snap.zombies.is_empty(): return
	for trial in snap.zombies.size():
		var idx:int=next_zombie%snap.zombies.size()
		next_zombie+=1
		if snap.zombies[idx].hp>0 and snap.zombies[idx].detected and (snap.threats==0 or snap.zombies[idx].active):
			selected_zombie=idx
			break
	if selected_zombie<0:
		hud.toast("Momentan keine Sichtung.")
		return
	follow="zombie"
	turn=-90. if selected_zombie==0 else 0.
	tilt=18.
	zoom=19. if selected_person>=0 else 6.4

func _show_menu(in_game:bool):
	if menu.visible: return
	_finish_checkpoint()
	_clear()
	sound.close_panel()
	hud.dismiss_help()
	sentry_rate=speed
	set_rate(0)
	hud.visible=false
	labels.visible=false
	menu.open(in_game,store.most_recent(),dawn.most_recent(),recovery.most_recent())

func _quality():
	quality=(quality+1)%QUALITY_LABELS.size()
	var viewport:=get_viewport()
	viewport.scaling_3d_scale=[1.,.85,.70][quality]
	viewport.msaa_3d=Viewport.MSAA_2X if quality==0 else Viewport.MSAA_DISABLED
	viewport.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED if quality==0 else Viewport.SCREEN_SPACE_AA_FXAA
	env.ssao_enabled=quality<2
	env.volumetric_fog_enabled=quality<2
	for i in lights.size(): lights[i].shadow_enabled=quality==0 and points[i].get("shadow",false)
	hud.toast("Grafik · "+QUALITY_LABELS[quality])

func _choose_menu(id:String):
	session_log.record("menu_"+id,snap,speed)
	if id=="quit":
		_quit_game()
		return
	menu.hide()
	hud.visible=true
	if id in ["load","dawn","recovery"]:
		if not _restore({"load":store,"dawn":dawn,"recovery":recovery}[id]):
			set_rate(0)
		return
	set_rate(1 if id in ["start","assisted"] else sentry_rate)
	if id=="assisted":
		_post({"type":"aid"})
		hud.toast("Starthilfe aktiv" if release==8 else "Starthilfe aktiv · 3 wählt den Garten.")
	if id=="save": menu_action("save")
	if id=="start":
		if release!=8: hud.toast("3   Garten wählen   ·   Klick zum Bauen   ·   Leertaste für Pause")
		last_notice=snap.message_tick
	dirty_hud=true

func _archive_closed():
	hud.visible=true
	dirty_hud=true

func _build_lab():
	archive.close()
	if snap.locks.lab!="" and not snap.buildings.any(func(b): return b.kind=="garden"): plan("garden")
	else: plan("lab")

func _close_map():
	hud.visible=true
	set_rate(sentry_rate)

func _close_deliveries():
	hud.visible=true
	dirty_hud=true

func _radio_order(cmd:Dictionary):
	radio.close()
	_post(cmd)

func _send_scout(person:int,index:int):
	if person<0 or person>=snap.people.size() or index<0 or index>=snap.caches.size(): return
	var cache:Dictionary=snap.caches[index]
	var resident:Dictionary=snap.people[person]
	if resident.job!="guard" or resident.guard.hp<=0 or resident.guard.tower>=0 or cache.empty: return
	atlas.close()
	_select_squad([person])
	selected_cache=index
	target=Vector3(cache.pos.x,.84,cache.pos.y)
	zoom=20.
	tilt=36.
	last_order=resident.name+" · Durchsuchen"
	order_tick=snap.tick
	order_point=target
	_post({"type":"search","person":person,"cache":index})

func _map_focus(point:Vector2,index:int):
	if index>=0:
		_focus_cache(index)
		return
	follow=""
	target=Vector3(point.x,.85,point.y)
	zoom=25.
	tilt=41.

func _focus_cache(index:int):
	archive.close()
	if index<0 or index>=snap.caches.size(): return
	if snap.caches[index].empty:
		_map_focus(snap.caches[index].pos,-1)
		hud.toast("Bereits durchsucht")
		return
	var available:=[]
	for i in [6,7]:
		if snap.people[i].guard.hp>0 and snap.people[i].guard.tower<0: available.append(i)
	if not available.is_empty(): _select_squad([available[0]])
	selected_cache=index
	var cache:Dictionary=snap.caches[index]
	target=Vector3(cache.pos.x,.84,cache.pos.y)
	follow=""
	zoom=15.
	tilt=36.
	hud.toast(cache.name+" · Rechtsklick mit einer Wache zum Durchsuchen.")

func _line_preview(cell:Vector2i):
	var query:={"type":"barrier","kind":kind,"a":cell if line_anchor==null else line_anchor,"b":cell,"flip":flip}
	if line_gate!=null and line_anchor!=null and kind!="gate": query.gate=line_gate
	if query==line_cmd and last_plan_tick==snap.tick and not line_quote.is_empty(): return
	ghost_cell=cell
	line_cmd=query
	line_quote=sim.barriers.preview(sim,query)
	last_plan_tick=snap.tick
	risk_preview=snap.risk
	reason="" if line_quote.ok else str(line_quote.label)
	dirty_hud=true

func _place_line():
	if not _blocked(pointer) and not line_quote.has("history"):
		if line_quote.get("ok",false):
			walls.retain_plan(line_quote)
			_post(line_cmd)
		elif not line_quote.is_empty():
			sound.ui("deny")
			hud.toast(line_quote.label,true)
	line_gate=null
	line_anchor=null
	line_quote={}
	line_cmd={}
	dirty_hud=true

func _group(number:int,remember:bool):
	if remember:
		if squad.is_empty(): return
		for p in snap.people:
			if p.job=="guard": _post({"type":"team","person":p.id,"number":number,"include":p.id in squad})
		if speed>0: hud.toast("Trupp %d gespeichert."%number)
		return
	var ids:=[]
	for p in snap.people:
		if p.job=="guard" and (int(p.guard.groups)&(1<<(number-1))): ids.append(p.id)
	if ids.is_empty():
		hud.toast("Trupp %d ist noch leer."%number)
		return
	_select_squad(ids)
	dirty_hud=true

func action(key:int):
	if snap.outcome!="playing" and key not in [KEY_F9,KEY_F11,KEY_F3,KEY_M]: return
	if key!=KEY_F11:
		for panel in [headquarters,roster,salvage,council]:
			if panel.visible:
				if key==KEY_ESCAPE or (panel==roster and key==KEY_I) or (panel==headquarters and key==KEY_O) or (panel==council and key==KEY_R):
					panel.close()
				return
	if dispatch.visible and key!=KEY_F11:
		if key in [KEY_L,KEY_ESCAPE]: dispatch.close()
		return
	if radio.visible and key!=KEY_F11:
		if key in [KEY_F,KEY_ESCAPE]: radio.close()
		return
	if atlas.visible and key!=KEY_F11:
		if key in [KEY_K,KEY_ESCAPE]: atlas.close()
		return
	if menu.visible and key!=KEY_F11:
		if key==KEY_ESCAPE: menu.back()
		return
	if archive.visible and key!=KEY_F11:
		if archive.handle_key(key): return
		if key in [KEY_ESCAPE,KEY_V]: archive.close()
		return
	if sound.blocks_world_at(pointer) and key not in [KEY_M,KEY_J,KEY_F11]:
		if key in [KEY_F4,KEY_ESCAPE]: sound.close_panel()
		return
	match key:
		KEY_O: menu_action("headquarters")
		KEY_I: menu_action("roster")
		KEY_R: menu_action("council")
		KEY_L: menu_action("deliveries")
		KEY_C: _copy_plan()
		KEY_F: menu_action("radio")
		KEY_K: menu_action("map")
		KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_ENTER,KEY_KP_ENTER: hud.catalog_key(key)
		KEY_T:
			if _blocked(pointer): return
			if not historical and line_anchor!=null and kind in ["fence","palisade"]:
				if line_gate!=null: line_gate=null
				else:
					line_gate=line_quote.get("suggestion")
					if line_gate==null: line_gate=ghost_cell
				_update_pointer()
			else: plan("gate")
		KEY_V: menu_action("research")
		KEY_F4: menu_action("audio")
		KEY_F3: _quality()
		KEY_J:
			sound.night_mode=not sound.night_mode
			sound.save_preferences()
			hud.toast("Leisemodus an" if sound.night_mode else "Leisemodus aus")
		KEY_B: hud.toggle_trade()
		KEY_M: menu_action("sound")
		KEY_X: menu_action("cache")
		KEY_G: menu_action("guards")
		KEY_F1,KEY_F2: select_citizen(6+key-KEY_F1,false)
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6: plan(KINDS[key-KEY_1])
		KEY_SPACE: set_rate(last_speed if speed==0 else 0)
		KEY_EQUAL,KEY_PLUS,KEY_KP_ADD: set_rate(SPEEDS[mini(SPEEDS.find(speed)+1,3)])
		KEY_MINUS,KEY_KP_SUBTRACT: set_rate(SPEEDS[maxi(SPEEDS.find(speed)-1,0)])
		KEY_TAB:
			if not squad.is_empty(): select_citizen(7 if selected_person==6 else 6)
			else: select_citizen((selected_person+1)%snap.people.size())
		KEY_HOME: menu_action("home")
		KEY_ESCAPE:
			if hud.dismiss_help(): return
			if not hud.visible: hud.visible=true
			elif kind!="" or selected_person>=0 or selected_cache>=0 or selected_zombie>=0 or selected_building>=0 or selected_source>=0:
				menu_action("cancel")
			elif snap.outcome=="playing": _show_menu(true)
		KEY_H:
			hud.visible=not hud.visible
			dirty_hud=true
		KEY_N: menu_action("night")
		KEY_Z: _look_zombie()
		KEY_F5: menu_action("save")
		KEY_F9: menu_action("load")
		KEY_F11:
			var win:=get_window()
			win.mode=Window.MODE_WINDOWED if win.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

func _input(event:InputEvent):
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.double_click and started and not qa and not _blocked(event.position) and kind=="" and snap.outcome=="playing":
		var item:=pick_at(event.position)
		match item.get("type",""):
			"building": _facade(item.id)
			"person": _portrait(item.id)
			"cache": _focus_cache(item.id)
			_: return
		button=0
		dragging=false
		marquee=false
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode==KEY_ALT:
		free_place=event.pressed
		last_plan_tick=-1
	if event is InputEventKey and event.keycode==KEY_SHIFT:
		flip=event.pressed
	if event is InputEventKey and event.keycode==KEY_CTRL and not event.echo:
		if not event.pressed:
			line_history=0
		elif started and not qa and not historical and button==0 and not _blocked(pointer):
			line_history=1
	# A release above the HUD must end a world drag as well.
	if event is InputEventMouseMotion:
		pointer=event.position
	elif event is InputEventMouseButton and not event.pressed and event.button_index==button and _blocked(event.position):
		button=0
		marquee=false
		dragging=false
		line_anchor=null
		line_gate=null
		line_cmd={}
		line_quote={}
		dirty_hud=true

func _unhandled_input(event:InputEvent):
	if not started or qa: return
	if snap.outcome!="playing" and not event is InputEventKey: return
	if event is InputEventKey and event.pressed and not event.echo:
		if not historical and event.keycode in [KEY_1,KEY_2,KEY_3] and (event.ctrl_pressed or event.alt_pressed) and snap.outcome=="playing" and not _modal() and not hud._trade.visible and not sound.blocks_world_at(pointer):
			_group(1+event.keycode-KEY_1,event.ctrl_pressed)
			return
		if event.ctrl_pressed and event.keycode in [KEY_Z,KEY_Y]:
			if _blocked(pointer) or button!=0 or snap.outcome!="playing": return
			var redo:bool=event.keycode==KEY_Y
			var quote:Dictionary=sim.barriers.history_preview(sim,redo)
			if not quote.ok:
				hud.toast(quote.label,true)
				return
			_post({"type":"refence" if redo else "unfence"})
			if not historical:
				line_history=1 if redo else 2
				last_plan_tick=-1
				walls.clear_plan()
			return
		action(event.keycode)
	elif event is InputEventMouseButton:
		pointer=event.position
		if _blocked(pointer): return
		if event.pressed:
			line_history=0
			if line_anchor!=null and event.button_index==MOUSE_BUTTON_RIGHT:
				_finish_plan()
				return
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				var next:=clampf(zoom*(.875 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./.875),1.59 if follow=="citizen" else 2.1,79.)
				if follow=="" and pitch>=23.:
					var hit:=ground_point(pointer)
					if hit.is_finite():
						var diff:=hit-focus
						diff.y=0.
						target+=diff.limit_length(distance)*(zoom-next)/distance
				zoom=next
			elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
				button=event.button_index
				press_origin=pointer
				dragging=false
				if button==MOUSE_BUTTON_LEFT and kind in LINES:
					flip=event.shift_pressed
					_update_pointer()
					if not line_quote.is_empty(): line_anchor=ghost_cell
		elif button==event.button_index:
			if button==MOUSE_BUTTON_LEFT and line_anchor!=null:
				flip=event.shift_pressed
				_update_pointer()
				_place_line()
			elif marquee: _marquee(event.shift_pressed)
			elif not dragging:
				if button==MOUSE_BUTTON_RIGHT: _command_at(pointer)
				if button==MOUSE_BUTTON_LEFT: click(pointer,event.shift_pressed)
			button=0
			marquee=false
			dragging=false
	elif event is InputEventMouseMotion and button!=0:
		if _blocked(event.position): return
		if not dragging and event.position.distance_to(press_origin)>5.: dragging=true
		if not dragging: return
		if button==MOUSE_BUTTON_LEFT and line_anchor!=null:
			flip=event.shift_pressed
			_update_pointer()
			return
		if button==MOUSE_BUTTON_LEFT and kind=="":
			marquee=true
			return
		if button==MOUSE_BUTTON_RIGHT:
			turn-=event.relative.x*.285
			tilt+=event.relative.y*.24
		else:
			follow=""
			var move:=Vector3(-event.relative.x,0,-event.relative.y/maxf(.25,sin(deg_to_rad(pitch))))
			target+=move.rotated(Vector3.UP,deg_to_rad(yaw))*distance*.59/get_viewport().get_visible_rect().size.y
