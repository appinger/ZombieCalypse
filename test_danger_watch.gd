extends SceneTree
## Real V8 camp, projection, HUD clicks and keyboard control. Rendering is
## optional, only the explicitly requested review writes captures to user://.
const Game=preload("res://camp.gd")
var checks:=0
var failures:=0
var g
var rendered:=false

func _init(): call_deferred("_run")

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<18: printerr("FAIL ",label)

func advance(n:int):
	for step in n: g.sim.step_tick()
	g.snap=g.sim.read_snapshot()
	g._sync_time()
	g.stage_view.update(g.snap)
	g._render(.0)

func capture(label:String):
	if not rendered: return
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	check(frame.save_png("user://"+label+".png")==OK,"capture "+label)

func fits():
	var w=g.hud.watch
	var panel:Rect2=w.get_global_rect()
	check(g.hud.blocks_world_at(panel.get_center()),"click never issues a world order")
	for other in [g.hud._resources,g.hud._squad,g.hud._inspector,g.hud._camp_bar,g.hud._speed]:
		if other.visible: check(not panel.intersects(other.get_global_rect()),"clear of "+str(other.get_global_rect())+" "+str(panel)+" "+str(root.size))
	for label in [w._title,w._detail,w._key]:
		var title:String=label.tr(label.text)
		var width:float=label.get_theme_font("font").get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		check(width<=label.size.x+1.,"width "+title)

func _run():
	rendered="--render-review" in OS.get_cmdline_user_args()
	g=Game.new()
	root.add_child(g)
	g.qa=true
	await process_frame
	g._choose_menu("start")
	g.set_rate(0)
	var cfg:Dictionary=g.defs.duplicate(true)
	cfg.people[0].start=[0,8]
	cfg.people[1].start=[-3,7]
	cfg.campaign.waves[0].day=1
	cfg.campaign.waves[0].minute=int(cfg.campaign.opening_minute)+1
	cfg.campaign.waves[0].interval=4
	cfg.campaign.waves[0].counts=[3,0,0]
	cfg.campaign.gates=[[0,11],[-3,12],[0,-30]]
	check(g.sim.initialize(731,cfg),"init")
	for id in g.sim._guards: g.sim._guards[id].cool=3000
	advance(1)
	var w=g.hud.watch
	check(g.hud._alert.visible and g.hud._alert_text.visible and not w.visible,"wave countdown remains")
	advance(20)
	var camera=preload("res://field_review.gd").new()
	g.add_child(camera)
	camera.g=g
	camera.view(Vector3(0,.8,5),22.,42.,25.)
	g._select_squad([6,7])
	g._render(.0)
	await process_frame
	check(w.visible and w.contacts.size()==3 and w.close_ids.size()==2,"only relevant patrols and wave contacts")
	check(w.fleeing>0 and w.close_ids.has(w.target),"civilian priority")
	var prior:Dictionary=g.sim.export_state()
	var primary:int=w.target
	fits()
	await capture("watch")
	camera.tap(w.get_global_rect().get_center())
	check(g.follow=="zombie" and g.selected_zombie==primary and g.squad==[6,7],"click focuses danger and keeps guards selected")
	camera.key_event(KEY_Z)
	check(g.selected_zombie>=0 and g.selected_zombie!=primary and g.squad==[6,7],"Z cycles visible contacts")
	camera.view(Vector3(0,1,1),182.,27.,10.)
	await capture("behind")
	check(prior==g.sim.export_state(),"paused camera and warnings are pure")
	var hidden:Dictionary=g.snap.duplicate(true)
	hidden.night_watch=true
	for z in hidden.zombies: z.detected=false
	w.sync(hidden,0)
	check(w.visible and w.target<0 and w.contacts.is_empty() and not " m" in w._title.text,"flight without revealing unseen positions")
	g.snap=hidden
	camera.tap(w.get_global_rect().get_center())
	check(g.squad==[6,7] and g.target==g.HOME_FOCUS,"no sighting returns to tent with squad")
	var distant:Dictionary=hidden.duplicate(true)
	for p in distant.people: p.state="idle"
	w.sync(distant,0)
	check(not w.visible,"no hidden or dead contacts")
	var j:int=cfg.forest_paths.size()
	distant=distant.duplicate(true)
	distant.zombies[j].detected=true
	distant.zombies[j].pos=Vector2(-28.,-31.)
	w.sync(distant,0)
	check(w.visible and w.target==j and w.close_ids.is_empty() and "Nordwest" in w._title.text,"incoming bearing from tent")
	g._clear()
	advance(84)
	check(w.sheltered>0,"evacuated indoors")
	for p in g.snap.people:
		if p.state=="sheltered": check(not g.people.cast[p.id].root.visible,"no actor at entrance")
	camera.view(Vector3(0,1,3),-31.,39.,26.)
	await capture("shelter")
	if not rendered:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		for lang in ["de","en"]:
			g._set_language(lang)
			for dims in [Vector2i(960,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1440,900)]:
				root.size=dims
				await process_frame
				g._select_squad([6,7])
				g._render(.0)
				await process_frame
				fits()
	for id in range(j,g.snap.zombies.size()):
		g.sim._strike(id,-1,g.sim._foes[id].hp)
		g.sim.horde.hit(g.sim,id)
	advance(220)
	check(not w.visible and not g.hud._alert.visible,"danger clears automatically")
	for p in g.snap.people:
		check(g.people.cast[p.id].root.visible,"actors return "+str(p.id))
	# Repeat at dusk with two close sightings and a third beyond all lights.
	cfg.campaign.opening_minute=1220
	cfg.campaign.waves[0].minute=1221
	cfg.campaign.gates=[[1,6],[-4,7],[0,-30]]
	g._clear()
	g._set_language("de")
	g.manual_light=1
	check(g.sim.initialize(731,cfg),"night scenario")
	for id in g.sim._guards: g.sim._guards[id].cool=3000
	g.snap=g.sim.read_snapshot()
	g._build_content()
	advance(18)
	camera.view(Vector3(0,1,4),11.,41.,22.)
	check(g.snap.night_watch and g.snap.threats==3 and w.contacts.size()==2,"night watch hides the distant arrival")
	check("2 gesichtet" in w._title.text,"sightings distinct from active total")
	for id in w.contacts: check(g.snap.zombies[id].detected,"night indicator belongs to a sighting")
	check(w.fleeing+w.sheltered>0 and w.target>=0,"night attack triggers retreat")
	await capture("watch-night")
	camera.free()
	print("DANGER WATCH ",checks," checks, ",failures," failures")
	await g.sound.shutdown()
	quit(1 if failures else 0)
