extends SceneTree
## Off-screen CLI review with an isolated profile. No player saves or input.
var g
var failures:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func _init():
	if OS.get_environment("LASTCOLONY_TEST_PROFILE")!=OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	begin.call_deferred()

func frame(label:String):
	g._render(.016)
	for i in 6: await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.save_png(OS.get_user_data_dir()+"/"+label+".png")==OK,"capture")
	print(label," ",g.snap.tick," ",g.snap.minute," ",image.get_size())

func jump(to:int):
	while g.sim._tick<to and g.sim.result=="playing": g.sim.step_tick()
	g.snap=g.sim.read_snapshot()
	g.stage_view.update(g.snap)
	g._sync_time()
	g._render(0.)

func begin():
	g=load("res://camp.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	g.qa=true
	g.sound.playback=true
	g._choose_menu("start")
	g.pointer=Vector2(7,7)
	g._set_language("de")
	check(g.sim.initialize(731,g.defs),"fresh run")
	jump(1)
	await frame("Morgenlicht")
	g.action(KEY_F4)
	await frame("Musikauswahl")
	g.action(KEY_F4)
	g._post({"type":"build","kind":"garden","x":0,"z":9})
	var start:int=(g.defs.airmail.minute-g.defs.campaign.opening_minute)*g.defs.campaign.minute_ticks
	jump(start+400)
	await frame("Versorgungsflug")
	var flight=g.hud._morning.flight
	check(flight.panel.visible and not g.hud._orders.visible,"flight visible")
	for b in flight.choices: check(g._blocked(b.get_global_rect().get_center()),"capture pointer")
	var p:Vector2=flight.choices[1].get_global_rect().get_center()
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.pressed=down
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=p
		e.global_position=p
		root.push_input(e,true)
	jump(g.snap.tick+43)
	check(g.dusk_view.plane.body.visible and not g.dusk_view.crate.visible,"plane approach")
	await frame("Kurier")
	check(g.sound.flyby.playing,"engine sound")
	jump(g.snap.tick+118)
	check(g.snap.airmail.get("phase")=="falling","dispatched by click")
	check(g.dusk_view.crate.visible and g.dusk_view.silk.visible,"crate and chute")
	await frame("Luftpost")
	check(not g.sound.flyby.playing,"engine leaves")
	g.set_rate(0)
	var pos:Transform3D=g.dusk_view.crate.transform
	var state:Dictionary=g.sim.export_state()
	g._advance_sim(1.)
	g._render(.1)
	check(pos==g.dusk_view.crate.transform and state==g.sim.export_state(),"paused")
	var test_slot=g.Slot.new("user://airmail-"+str(OS.get_process_id())+".save")
	check(test_slot.write(g.sim,g.sequence),"isolated V8 save")
	check(g._restore(test_slot),"V8 reload")
	g._render(0.)
	check(pos==g.dusk_view.crate.transform and state==g.sim.export_state() and g.speed==0,"identical descent after load")
	g.set_rate(1)
	jump(start+1030)
	check(not g.dusk_view.crate.visible or g.snap.airmail.get("phase")=="landed","arrival")
	await frame("Abendwache")
	g.hud.hide()
	g.manual_light=1
	await frame("Laternen")
	g._quality()
	g._quality()
	await frame("Sparmodus")
	await g.sound.shutdown()
	g.queue_free()
	await process_frame
	print("FLIGHT SCENE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
