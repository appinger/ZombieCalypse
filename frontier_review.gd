extends "res://field_review.gd"
## Runs only from explicit CLI QA flags. Uses dedicated ephemeral slots.
var visual:=false
var checks:=0
var valid:=true

func verify(ok:bool,what:String):
	checks+=1
	if not ok:
		valid=false
		printerr("CHECK FAILED: ",what)

func feedback_checks():
	var before:Dictionary=g.sim.export_state()
	verify(not g.hud._buttons.has("rain"),"automatic weather has no manual rain button")
	g.menu.language_button.pressed.emit()
	verify(g.language=="en" and g.tr("Neues Lager gründen")=="Start a new camp","English title")
	g.menu.contrast.value=110
	verify(g.contrast_percent==110 and "Contrast" in g.menu.contrast_label.text,"contrast control")
	g.menu.contrast.value=100
	verify(g.tr("Vortrupp · Tag 3, 20 Uhr")=="Scouts · Day 3, 20:00","English formatted wave")
	verify(g.tr("8 Holz · 1 Nahrung")=="8 wood · 1 food" and g.tr("Platz 2 frei")=="Slot 2 free","English cost and lab slot")
	verify(g.tr("Das Dach der Schule")=="The school roof" and g.tr("Bauwesen")=="Construction","radio and research")
	await frame("english")
	g.menu.language_button.pressed.emit()
	verify(g.language=="de" and g.tr("Holz")=="Holz","return to German")
	var weather=preload("res://valley_weather.gd")
	var rain_peak:=0.
	var previous:=0.
	for m in range(480,1441):
		var amount:float=weather.rainfall(1,m)
		rain_peak=maxf(rain_peak,amount)
		if absf(amount-previous)>.05: verify(false,"rain discontinuity at "+str(m))
		previous=amount
	verify(rain_peak==1. and previous==0.,"automatic shower starts and ends")
	g.menu_action("night")
	verify(g.always_day and not g.dark,"daylight override")
	g.menu_action("night")
	verify(not g.always_day,"back to natural light")
	# Check the actual ground plane and preview against the inclusive cell
	# interval of every catalogue entry, including the riverbank.
	for kind in g.snap.catalog:
		var spec:Dictionary=g.snap.catalog[kind]
		var at:=Vector2i(int(g.defs.campaign.bank_x) if kind=="fishery" else -7, -13)
		var low:Vector2i=at+g.sim._low(kind)
		var high:Vector2i=at+g.sim._footprint(kind)
		var expected:=(Vector2(low)+Vector2(high))*.5
		g.stage_view.show_plan(kind,at,true,spec)
		var plane:Node3D=g.stage_view.shape
		var ghost:Node3D=g.stage_view.preview
		verify(Vector2(plane.position.x,plane.position.z)==expected and
			Vector2(ghost.position.x,ghost.position.z)==expected and
			Vector2(plane.scale.x,plane.scale.z)==Vector2(high-low+Vector2i.ONE),"cell edges "+kind)
	g.stage_view.discard_plan()
	var fixture:Dictionary=g.snap.duplicate(true)
	for src in fixture.sources: src.stock=0
	g.stage_view.update(fixture)
	verify(g.stage_view.sources.all(func(node): return not node.visible),"empty resources hidden")
	g.stage_view.update(g.snap)
	verify(g.stage_view.sources.all(func(node): return node.visible),"available resources visible")
	verify(before==g.sim.export_state(),"locale, weather and previews preserve the campaign")

func frame(label:String):
	g._render(0.)
	await get_tree().process_frame
	if not visual: return
	for i in 12: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img:=get_viewport().get_texture().get_image()
	var path:=ProjectSettings.globalize_path("user://v%d-%s.png"%[g.defs.get("generation",5),label])
	verify(img.save_png(path)==OK,"save "+label)
	img.resize(960,600,Image.INTERPOLATE_LANCZOS)
	img.save_png(path.replace(".png","-small.png"))

func double_tap(pos:Vector3):
	var event:=InputEventMouseButton.new()
	event.position=g.cam.unproject_position(pos)
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	event.double_click=true
	g.qa=false
	get_viewport().push_input(event,true)
	event=event.duplicate()
	event.pressed=false
	event.double_click=false
	get_viewport().push_input(event,true)
	g.qa=true

func drag(a:Vector2,b:Vector2):
	g.qa=false
	var event:=InputEventMouseButton.new()
	event.position=a
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	get_viewport().push_input(event,true)
	var motion:=InputEventMouseMotion.new()
	motion.position=b
	motion.relative=b-a
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(motion,true)
	event=event.duplicate()
	event.pressed=false
	event.position=b
	get_viewport().push_input(event,true)
	g.qa=true

func load_test(label:String)->bool:
	var file:=FileAccess.open("user://v%d-qa-%s.bin"%[g.defs.get("generation",5),label],FileAccess.READ)
	if not file: return false
	var payload=file.get_var()
	if not g.sim.import_state(payload): return false
	g._clear()
	g.snap=g.sim.read_snapshot()
	g._sync_time()
	g._build_content()
	g.feedback.clear()
	g.order_tick=-1000
	g.last_notice=g.snap.message_tick
	g.step_bank=0.
	g.pointer=Vector2(7,7)
	g._render(0.)
	return true

func clock_checks():
	var start:Dictionary=g.sim.export_state()
	var expected:Dictionary={}
	for mode in [[1,120,1./30],[2,120,1./60],[4,60,1./60],[1,1,4.]]:
		verify(g.sim.import_state(start),"reset clock fixture")
		g.snap=g.sim.read_snapshot()
		g.step_bank=0.
		if not g.historical:
			verify(g.sim.enqueue_command(start._tick,1,{"type":"team","number":1,"person":6,"include":true}),"same team order")
			verify(g.sim.enqueue_command(start._tick+2,2,{"type":"expedition","cache":0,"person":6,"choice":1}),"same search order")
			if g.release>=8:
				verify(not g.sim.enqueue_command(start._tick+30,3,{"type":"decision","choice":0,"window":0}),"no premature council")
				# At +20 the forager will be crossing this site.
				verify(g.sim.enqueue_command(start._tick+10,4,{"type":"build","kind":"garden","x":0,"z":9}),"same site order")
			else:
				verify(g.sim.enqueue_command(start._tick+30,3,{"type":"decision","choice":0,"window":0}),"same council order")
		g.set_rate(0)
		var pending:Dictionary=g.sim.export_state()
		g._advance_sim(2.)
		verify(pending==g.sim.export_state(),"paused commands stay pending")
		g.set_rate(mode[0])
		for i in mode[1]: g._advance_sim(mode[2])
		if mode[1]==1:
			verify(g.snap.tick==start._tick+64 and g.step_bank>.79,"long frame keeps backlog")
			g.set_rate(0)
			g._advance_sim(1.)
			verify(g.snap.tick==start._tick+64,"pause retains backlog")
			g.set_rate(1)
			g._advance_sim(0.)
		verify(g.snap.tick==start._tick+80,"exact 20 Hz "+str(mode))
		if not g.historical:
			var progress:bool=g.snap.opportunity.resolved
			if g.release>=8:
				progress=not g.snap.opportunity.unlocked and g.snap.buildings.size()==2 and g.snap.buildings[1].kind=="garden"
			verify(progress and g.snap.people[6].guard.groups==1 and g.snap.people[6].guard.cache==0,"orders ran exactly once")
		if expected.is_empty(): expected=g.sim.export_state()
		else: verify(g.sim.export_state()==expected,"speed and frame partition equivalence")

func run(game):
	g=game
	visual="--camp-review" in OS.get_cmdline_user_args()
	var suffix:=str(OS.get_process_id())
	g.store=g.Slot.new("user://test-manual-"+suffix+".save")
	g.dawn=g.Slot.new("user://test-dawn-"+suffix+".save")
	g.recovery=g.Slot.new("user://test-recovery-"+suffix+".save")
	await get_tree().process_frame
	g.pointer=Vector2(9,8)
	g._show_menu(false)
	await frame("title")
	verify(g.menu.visible and not g.hud.visible,"title screen")
	await feedback_checks()
	g._advance_sim(1.)
	verify(g.snap.tick==0,"inactive menu")
	tap(g.menu.actions[0].get_global_rect().get_center())
	await frame("start")
	verify(g.speed==1 and not g.menu.visible and g.hud.visible,"new settlement")
	verify(g.snap.buildings.size()==1 and g.snap.people.size()==8 and g.snap.caches.size()==11,"opening")
	if g.release==8:
		var before_truck:Dictionary=g.sim.export_state()
		tap(g.hud._buttons.dawn_truck.get_global_rect().get_center())
		await frame("truck")
		verify(g.salvage.visible and g.speed==0 and g.salvage._person==6 and g.salvage._departure().begins_with("Silas"),"preview first search with Silas")
		g.salvage._pick_person(7)
		verify(g.salvage._departure().begins_with("Juna"),"reverse guard roles")
		key_event(KEY_ESCAPE)
		verify(not g.salvage.visible and g.speed==1 and before_truck==g.sim.export_state(),"inspect truck without making an order")
		for key in [KEY_F,KEY_R,KEY_V]:
			key_event(key)
			verify(g.speed==1 and not g._modal() and g.hud.visible,"only an explanation at first light")
	else:
		await _radio_panel()
	var stable:Dictionary=g.sim.export_state()
	if not g.historical:
		tap(g.cam.unproject_position(Vector3(0,1.8,0)))
		await frame("headquarters")
		verify(g.headquarters.visible and g.speed==0,"single click on tent")
		key_event(KEY_ESCAPE)
		g._clear()
		key_event(KEY_G)
		key_event(KEY_I)
		await frame("squad")
		verify(g.roster.visible and g.speed==0 and g.squad.size()==2,"group and inventory")
		key_event(KEY_ESCAPE)
		key_event(KEY_3)
		verify(g.kind=="garden" and g.squad.is_empty(),"enter construction with team selected")
		key_event(KEY_ESCAPE)
		verify(g.kind=="" and g.squad==[6,7],"return to selected team")
		g.plan("cabin")
		g._command_at(Vector2(400.,300.))
		verify(g.kind=="" and g.squad==[6,7],"right click restores selection")
		verify(g.sim.reachable_formation(Vector2i.ZERO,g.squad).is_empty(),"tent blocks formation")
		verify(g.sim.reachable_formation(Vector2i(0,-6),g.squad).size()==2,"two reachable slots by tent")
		g._open_salvage(0)
		await frame("loot")
		verify(g.salvage.visible and g.speed==0,"compare loot")
		key_event(KEY_ESCAPE)
		if g.release!=8: await _council_panel()
		g._clear()
		verify(g.speed==1 and stable==g.sim.export_state(),"inspect without submitting orders")
	for i in 3:
		key_event(KEY_F3)
		verify(g.quality==(i+1)%3 and stable==g.sim.export_state(),"quality does not change simulation")
	g.hud._tip.hide()
	key_event(KEY_SPACE)
	g._advance_sim(1.)
	verify(g.snap.tick==0 and g.speed==0,"pause")
	verify(g.stage_view.foundation_texture!=null and not g.stage_view.buildings[0].contacts.is_empty(),"grounded tent")
	var actor:Node3D=g.people.cast[1].root
	double_tap(actor.position+Vector3.UP*1.1)
	verify(g.selected_person==1 and g.follow=="citizen" and g.zoom<5.,"double-click portrait")
	for i in 12: g._render(.055)
	await frame("portrait")
	g.zoom=1.59
	for i in 12: g._render(.055)
	verify(g.focus.y>actor.position.y+actor.scale.y*1.45,"portrait zoom follows face")
	g._clear()
	g.home(true)
	g._render(0.)
	double_tap(Vector3(0,1.8,0))
	verify(g.selected_building==0 and g.zoom==16. and g.tilt==24.,"double-click tent facade")
	for i in 12: g._render(.055)
	await frame("facade")
	verify(g.sim.export_state()==stable,"detail camera does not modify paused game")
	g._clear()
	g.home(true)
	g.pointer=Vector2(9,8)
	g._render(0.)
	key_event(KEY_SPACE)
	if g.release!=8: await _research_panel()
	key_event(KEY_K)
	await frame("map")
	verify(g.atlas.visible and g.speed==0,"map pauses orders")
	tap(g.atlas.board.get_global_rect().position+Vector2(710,276)*g.atlas.board.scale)
	verify(not g.atlas.visible and g.speed==1 and g.selected_cache==4,"focus school on map "+str([g.atlas.visible,g.speed,g.selected_cache]))
	g._clear()
	key_event(KEY_F4)
	await frame("mix")
	verify(g.sound.blocks_world_at(Vector2.ZERO),"mix panel")
	key_event(KEY_ESCAPE)
	verify(not g.sound.blocks_world_at(Vector2.ZERO),"close mix panel")
	key_event(KEY_B)
	await frame("industry")
	verify(g.hud._trade.visible,"industry")
	key_event(KEY_ESCAPE)
	if not g.historical:
		key_event(KEY_L)
		await frame("deliveries")
		verify(g.dispatch.visible and g.speed==1 and not g.hud.visible,"live deliveries")
		key_event(KEY_SPACE)
		key_event(KEY_1)
		verify(g.kind=="" and g.speed==1,"delivery overlay blocks world")
		key_event(KEY_ESCAPE)
		verify(not g.dispatch.visible and g.speed==1 and g.hud.visible,"delivery resume")
		key_event(KEY_SPACE)
		g.menu_action("deliveries_0")
		verify(g.dispatch.visible and g.selected_building==0 and g.speed==0,"paused delivery shortcut")
		key_event(KEY_ESCAPE)
		verify(g.speed==0,"preserve user pause")
		key_event(KEY_SPACE)
	g._clear()
	g._render(0.)
	view(Vector3(0,.8,-5),25.,53.,31.)
	key_event(KEY_3)
	var saved:Dictionary=g.sim.export_state()
	g.pointer=g.cam.unproject_position(Vector3(0,0,-5))
	await frame("snap")
	verify(g.snapped and g.reason=="" and g.ghost_cell==Vector2i(0,-6),"preserve the one-cell lane at the tent "+str([g.ghost_cell,g.reason,g.sim.can_build("garden",0,-6)]))
	key_event(KEY_F)
	key_event(KEY_ESCAPE)
	key_event(KEY_3)
	var alt:=InputEventKey.new()
	alt.keycode=KEY_ALT
	alt.pressed=true
	get_viewport().push_input(alt,true)
	g._update_pointer()
	verify(not g.snapped and g.reason!="" and g.ghost_cell==Vector2i(0,-5),"precise placement without correction")
	alt=alt.duplicate()
	alt.pressed=false
	get_viewport().push_input(alt,true)
	view(Vector3(0,.8,6),25.,42.,31.)
	g.pointer=g.cam.unproject_position(Vector3(0,0,6))
	g._update_pointer()
	verify(not g.snapped and g.reason!="" and g.sim.can_build("garden",0,7)!="","residents block automatic placement")
	verify(saved==g.sim.export_state(),"preview does not mutate settlement")
	g.pointer=g.cam.unproject_position(Vector3(0,0,9))
	await frame("garden")
	verify(g.kind=="garden" and g.reason=="" and g.ghost_cell==Vector2i(0,9),"garden preview")
	var garden_preview:Vector3=g.stage_view.preview.position
	tap(g.pointer)
	g._advance_sim(.051)
	g._render(0.)
	var remaining:int=g.defs.opening.wood-g.snap.catalog.garden.wood
	verify(g.snap.buildings.size()==2 and g.snap.wood==remaining,"build via projected mouse")
	verify(g.stage_view.buildings[1].node.position==garden_preview,"built garden matches preview")
	g.selected_building=1
	g.over={}
	key_event(KEY_C)
	verify(g.kind=="garden" and g.selected_building==-1 and g.snap.wood==remaining,"copy as unpurchased plan")
	g._clear()
	key_event(KEY_F5)
	var checkpoint:Dictionary=g.sim.export_state()
	key_event(KEY_ESCAPE)
	await frame("pause")
	verify(g.menu.visible and g.speed==0,"pause overlay")
	key_event(KEY_ESCAPE)
	verify(not g.menu.visible and g.speed==1,"pause resume")
	if not g.historical:
		for locked in ["lumber","gate","fence","smith","tower"]:
			g.plan(locked)
			verify(g.kind=="" and g.snap.locks[locked]!="","construction lock "+locked)
		for i in 95:
			if g.snap.buildings[1].ready and g.snap.wood>=13: break
			g._advance_sim(3.2)
		verify(g.snap.locks.lumber=="" and g.snap.locks.fence=="","garden unlocks wood and walls")
		g._render(0.)
	view(Vector3(8,.8,4),16.,50.,32.)
	g.plan("fence")
	var a:Vector2=g.cam.unproject_position(Vector3(7,0,0))
	var b:Vector2=g.cam.unproject_position(Vector3(7,0,5))
	drag(a,b)
	g._advance_sim(.051)
	await frame("fence")
	verify(g.snap.barriers.size()==6,"six fence posts from drag, got "+str(g.snap.barriers.size()))
	key_event(KEY_T)
	tap(g.cam.unproject_position(Vector3(7,0,2)))
	g._advance_sim(.051)
	verify(g.snap.barriers.any(func(row): return row.kind=="gate"),"insert gate")
	g._clear()
	key_event(KEY_F9)
	verify(g.speed==0 and g.sim.export_state()==checkpoint,"manual slot")
	if g.release==8:
		g.set_rate(1)
		while g.snap.tick<6600 and g.snap.outcome=="playing": g._advance_sim(3.2)
		verify(g.snap.radio.unlocked and not g.snap.opportunity.unlocked,"radio before council")
		remaining=g.snap.wood
		await _radio_panel()
		await _research_panel()
		g.set_rate(0)
	key_event(KEY_F)
	await get_tree().process_frame
	var origin:Vector2=g.radio._panel.get_global_rect().position
	tap(origin+Vector2(636.,610.)*g.radio._panel.scale)
	verify(not g.radio.visible and g.speed==0 and g.snap.radio.done==0,"radio quote queued from pause")
	key_event(KEY_SPACE)
	g._advance_sim(.051)
	verify(g.snap.radio.done==1 and g.snap.wood==remaining-4 and g.snap.stocks.stew==8,"radio pays only once and charges four wood")
	if g.release==8:
		while g.snap.tick<13800 and g.snap.outcome=="playing": g._advance_sim(3.2)
		verify(g.snap.opportunity.unlocked and g.snap.opportunity.window==0 and not g.snap.opportunity.resolved,"full first decision")
		await _council_panel()
	key_event(KEY_K)
	await get_tree().process_frame
	tap(g.atlas._targets[4].get_global_rect().get_center())
	tap(g.atlas._cards[0].button.get_global_rect().get_center())
	tap(g.atlas._send.get_global_rect().get_center())
	g._advance_sim(.051)
	verify(not g.atlas.visible and g.speed==1 and g.snap.people[6].guard.cache==4 and g.selected_cache==4,"map dispatch to school")
	key_event(KEY_F9)
	verify(g.speed==0 and g.sim.export_state()==checkpoint,"manual checkpoint unaffected by later orders")
	key_event(KEY_SPACE)
	if "--test-dawn" in OS.get_cmdline_user_args():
		for i in 112: g._advance_sim(3.2)
		verify(g.snap.day==2 and g.dawn.most_recent()>0,"dawn checkpoint")
		verify(g._restore(g.dawn) and g.snap.day==2 and g.speed==0,"dawn load")
	if "--snapshots" in OS.get_cmdline_user_args():
		for name in ["town","warning","wave","final","won","lost"]:
			var loaded:=load_test(name)
			verify(loaded,"load "+name)
			if not loaded: continue
			g.hud._tip.hide()
			g.night=0. if name=="town" else 1.
			g.manual_light=0 if name=="town" else 1
			view(Vector3(5,1.3,1),24.,38.,47.)
			await frame(name)
			if name in ["won","lost"]:
				verify(g.hud._end.visible and g.snap.outcome==name,"result "+name)
				if name=="won": verify(g.snap.risk.cleared==g.snap.risk.checks,"count extra attacks in results")
			if name=="town":
				g.menu_action("map")
				await frame("routes")
				g.atlas.close()
				g.menu_action("research")
				await frame("advanced")
				g.archive.close()
				g._focus_cache(4)
				var centre:Array=g.defs.valley.villages[0].point
				view(Vector3(centre[0],1,centre[1]),23.,34.,20.)
				await frame("village")
				g._clear()
				g.hud._tip.hide()
				g.night=1.
				g.manual_light=1
				view(Vector3(0,.84,-3),-33.,30.,22.)
				await frame("hearth")
				g.selected_building=6
				g.dirty_hud=true
				view(Vector3(0,1,-9),21.,28.,28.)
				await frame("lantern")
				g._clear()
			if name=="final" and visual and "--benchmark" in OS.get_cmdline_user_args():
				await measure()
				g._quality()
				g._quality()
				load_test(name)
				await frame("low")
				await measure()
				g._quality()
	g._clear()
	g.sim=g.Colony.new()
	verify(g.sim.initialize(731,g.defs),"fresh sim for assisted start")
	g.snap=g.sim.read_snapshot()
	g._build_content()
	g._show_menu(false)
	await get_tree().process_frame
	tap(g.menu.actions[1].get_global_rect().get_center())
	g._advance_sim(.051)
	verify(g.speed==1 and g.snap.assisted and g.snap.wood==g.defs.opening.wood+g.defs.aid.wood and g.snap.food==g.defs.opening.food+g.defs.aid.food,"assisted start from title")
	verify(not g.sim.enqueue_command(g.snap.tick,402,{"type":"aid"}),"aid cannot be switched on again")
	clock_checks()
	if valid: print("PASS Frontier scene checks ",checks)
	else: printerr("FAIL Frontier scene checks ",checks)
	get_tree().quit(0 if valid else 1)

func _radio_panel():
	key_event(KEY_F)
	verify(g.radio.visible and g.speed==0 and not g.hud.visible and g.snap.radio.ready>=1,"radio opens and pauses")
	await frame("radio")
	key_event(KEY_1)
	key_event(KEY_SPACE)
	verify(g.kind=="" and g.speed==0,"no build or speed shortcut through radio")
	key_event(KEY_ESCAPE)
	verify(not g.radio.visible and g.speed==1 and g.hud.visible,"radio returns to earlier speed")

func _council_panel():
	key_event(KEY_R)
	await frame("council")
	verify(g.council.visible and g.speed==0,"camp choices")
	key_event(KEY_ESCAPE)

func _research_panel():
	key_event(KEY_V)
	await frame("research")
	verify(g.archive.visible,"open research")
	if g.release==8:
		key_event(KEY_SPACE)
		verify(g.speed==0 and g.archive.visible,"world pause inside research")
		key_event(KEY_SPACE)
		verify(g.speed==1 and g.archive.visible,"world resume inside research")
	key_event(KEY_V)
	verify(not g.archive.visible and g.hud.visible,"close research")
