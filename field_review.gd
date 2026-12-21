extends Node
## Opt-in, isolated acceptance run. Render reads and save roundtrips always
## target scratch locations. Test purchases use the same commands as play.
const PLAN=[["garden",0,9],["lumber",-8,0],["cabin",8,1],["depot",16,3]]
var g
var rendered:=false

func key_event(code:Key):
	g.qa=false
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.pressed=down
		get_viewport().push_input(event,true)
	g.qa=true

func tap(pos:Vector2,mouse_button:=MOUSE_BUTTON_LEFT):
	g.qa=false
	var motion:=InputEventMouseMotion.new()
	motion.position=pos
	get_viewport().push_input(motion,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=mouse_button
		event.position=pos
		event.pressed=down
		get_viewport().push_input(event,true)
	g.qa=true

func press_button(id:String):
	tap(g.hud._buttons[id].get_global_rect().get_center())

func measure():
	g.set_rate(4)
	var samples:=[]
	var sim_samples:=[]
	var cpu_samples:=[]
	for i in 200:
		var start:=Time.get_ticks_usec()
		g._advance_sim(1./60.)
		if i>=20: sim_samples.append(.001*(Time.get_ticks_usec()-start))
		g._render(1./60.)
		if i>=20: cpu_samples.append(.001*(Time.get_ticks_usec()-start))
		await get_tree().process_frame
		if i>=20: samples.append(.001*(Time.get_ticks_usec()-start))
	samples.sort()
	sim_samples.sort()
	cpu_samples.sort()
	print("Simulation p95 ",sim_samples[170]," max ",sim_samples[-1]," incl render prep p95 ",cpu_samples[170]," max ",cpu_samples[-1]," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("Render 4x frame ms, ",get_viewport().get_visible_rect().size," buildings ",g.snap.buildings.size()," residents ",g.snap.people.size()," median ",samples[90]," p95 ",samples[170]," max ",samples[-1])
	g.set_rate(1)

func capture(label:String):
	g._render(.0)
	if not rendered: return
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img:=get_viewport().get_texture().get_image()
	var path:=ProjectSettings.globalize_path("res://.tools/camp-"+label+".png")
	var err:=img.save_png(path)
	assert(err==OK)
	img.resize(960,600,Image.INTERPOLATE_LANCZOS)
	img.save_png(path.replace(".png","-small.png"))
	print("Rendered ",label)

func view(pos:Vector3,angle:float,incline:float,span:float):
	g.follow=""
	g.focus=pos
	g.target=pos
	g.turn=angle
	g.yaw=angle
	g.distance=span
	g.zoom=span
	g.tilt=incline
	g.pitch=incline
	g._render(0.)

func run(game):
	g=game
	rendered="--camp-review" in OS.get_cmdline_user_args()
	g.store=preload("res://camp_store.gd").new("user://test-camp-"+str(OS.get_process_id())+".save")
	await get_tree().process_frame
	g.pointer=Vector2(12,12)
	if "--wave-only" in OS.get_cmdline_user_args():
		await campaign_views()
		get_tree().quit()
		return
	if "--camp-film" in OS.get_cmdline_user_args():
		await film()
		return
	assert(g.snap.people.size()==8 and g.snap.zombies.size()==2 and g.snap.buildings.size()==1)
	assert(g.snap.buildings[0].kind=="tent" and g.snap.wood==0)
	await capture("start")
	await campaign_controls()
	key_event(KEY_SPACE)
	g._advance_sim(1.)
	assert(g.snap.tick==0)
	key_event(KEY_SPACE)
	key_event(KEY_3)
	g.pointer=g.cam.unproject_position(Vector3.ZERO)
	g._render(0.)
	assert(g.kind=="garden" and g.reason!="")
	tap(g.pointer)
	key_event(KEY_ESCAPE)
	g._advance_sim(.151)
	assert(g.snap.tick==3 and g.snap.buildings.size()==1)
	g.pointer=Vector2(12,12)
	key_event(KEY_TAB)
	assert(g.selected_person==0)
	await capture("person")
	g._clear()
	var stamps:=[]
	for row in PLAN:
		var kind:String=row[0]
		var x:int=row[1]
		var z:int=row[2]
		while not g.sim.can_build(kind,x,z).is_empty() and g.snap.tick<4500:
			g._advance_sim(.05)
		assert(g.snap.tick<4500)
		stamps.append(g.snap.tick)
		var prev:int=g.snap.buildings.size()
		var old_wood:int=g.snap.wood
		view(Vector3(x*.65,.8,z*.65),25.,42.,31.)
		press_button(kind)
		assert(g.kind==kind)
		g.pointer=g.cam.unproject_position(Vector3(x,0,z))
		g._render(0.)
		assert(g.stage_view.shape.visible and g.reason.is_empty())
		assert(g.ghost_cell==Vector2i(x,z))
		if prev==1: await capture("plan")
		tap(g.pointer)
		g._advance_sim(.05)
		assert(g.snap.buildings.size()==prev+1 and g.snap.wood<=old_wood-g.snap.catalog[kind].wood+5)
		g.pointer=Vector2(11,11)
		if prev==1:
			for i in 75: g._advance_sim(.05)
			await capture("work")
			key_event(KEY_F5)
			assert(not g.store.read().is_empty())
	for i in 1450: g._advance_sim(.05)
	assert(g.snap.people.size()==9 and g.snap.hungry==0)
	for b in g.snap.buildings: assert(b.ready)
	g._render(0.)
	view(Vector3(3.2,1.1,2.1),29.,37.,48.)
	await capture("village")
	g.night=1.
	g.dark=true
	await capture("night")
	g.night=0.
	g.dark=false
	g.action(KEY_Z)
	g._render(1.)
	await capture("forest")
	g._clear()
	view(Vector3(-16.7,.58,2.),-34.,25.,32.)
	await capture("river")
	await expansion()
	await campaign_views()
	g.home(true)
	press_button("team")
	g._render(0.)
	assert(g.selected_person==0)
	press_button("jobfood")
	g._advance_sim(.05)
	assert(g.snap.people[0].job=="food")
	g.set_rate(4)
	g._advance_sim(.2)
	var final_tick:int=g.snap.tick
	g.set_rate(0)
	g._advance_sim(.7)
	assert(g.snap.tick==final_tick)
	key_event(KEY_F9)
	assert(g.snap.people.size()==8 and g.snap.buildings.size()==2 and g.speed==0)
	g._render(.05)
	assert(g.people.cast.size()==10)
	print("PASS first playable: orders ",stamps,", tick ",final_tick,", pause, placement, construction, work, recruitment, reload")
	assert(g.land.saved_wear()==g.store.read().wear)
	print("PASS viewport input, job change and trail mask roundtrip")
	get_tree().quit()

# Offline preview with time cuts. Every shot uses the playable simulation.
func skip_to(tick:int):
	g.set_rate(1)
	while g.snap.tick<tick: g._advance_sim(.05)
	g.hud._toast_time=0.
	g.hud._tip.hide()
	g._render(.0)
	g._render(.05)

func buy(row:Array):
	var pt:=Vector3(row[1],0,row[2])
	view(pt+Vector3.UP,29.,39.,34.)
	g.plan(row[0])
	g.pointer=g.cam.unproject_position(pt)
	g._render(0.)
	assert(g.reason=="" and g.stage_view.shape.visible,"Buy "+str(row)+" "+g.reason+" "+g.kind)
	g.click(g.pointer)
	g.pointer=Vector2(8,8)
	g._advance_sim(.05)

var frame_index:=0
func roll(count:int,turn_speed:float=0.):
	g.pointer=Vector2(12,12)
	g.hud._tip.hide()
	g.hud._hover=""
	g._render(.0)
	for warm in 4: await get_tree().process_frame
	for i in count:
		g.turn+=turn_speed
		g._advance_sim(1./30.)
		g._render(1./30.)
		await RenderingServer.frame_post_draw
		var img:=get_viewport().get_texture().get_image()
		var result:=img.save_jpg(ProjectSettings.globalize_path("res://.tools/camp-v3/%04d.jpg"%frame_index),.956)
		assert(result==OK)
		frame_index+=1
	print("Clip ",frame_index," tick ",g.snap.tick)

func film():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tools/camp-v3"))
	await roll(78,-.083)
	g.hud.visible=false
	skip_to(69)
	var p:Vector2=g.snap.people[0].pos
	view(Vector3(p.x,1.,p.y),-106.,17.,7.3)
	g.selected_person=0
	g.follow="citizen"
	await roll(108,-.082)
	g._clear()
	skip_to(313)
	var carrier:=1
	for actor in g.snap.people:
		if actor.amount>0 and actor.walking:
			carrier=actor.id
			break
	p=g.snap.people[carrier].pos
	view(Vector3(p.x,1.,p.y),-65.,21.,8.7)
	g.selected_person=carrier
	g.follow="citizen"
	await roll(87,.098)
	g._clear()
	g.hud.visible=true
	for i in PLAN.size():
		while not g.sim.can_build(PLAN[i][0],PLAN[i][1],PLAN[i][2]).is_empty() and g.snap.tick<4800:
			g._advance_sim(.05)
		buy(PLAN[i])
	skip_to(4300)
	view(Vector3(3.2,1.1,2.1),29.,37.,48.)
	inspect_site(3)
	g.manual_light=0
	g.night=0.
	g.dark=false
	await roll(78,-.094)
	g._clear()
	buy(["smith",8,-7])
	step(950)
	buy(["tower",24,-14])
	skip_to(6800)
	g._post({"type":"station","person":0,"site":5})
	g._post({"type":"station","person":7,"site":6})
	g._post({"type":"upgrade","site":5})
	g._post({"type":"attack","person":6,"enemy":1})
	skip_to(6860)
	p=g.snap.people[6].pos
	view(Vector3(p.x,1.,p.y),-112.,23.,11.)
	g.select_citizen(6,false)
	g.follow="citizen"
	await roll(105,-.077)
	g._clear()
	skip_to(7550)
	view(Vector3(24.,2.34,-14.),36.,23.,17.)
	inspect_site(6)
	await roll(81,.126)
	g._clear()
	skip_to(8780)
	g._post({"type":"equip","person":6})
	skip_to(8784)
	p=g.snap.people[6].pos
	view(Vector3(p.x,1.,p.y),-138.,15.,7.9)
	g.select_citizen(6,false)
	await roll(78,-.22)
	g._clear()
	g.hud.visible=false
	for id in [0,1,3,6]:
		g._post({"type":"upgrade","site":id})
		skip_to(g.snap.tick+1080)
	g.night=1.
	g.dark=true
	view(Vector3(5.,1.4,1.),24.,35.,49.)
	await roll(105,.10)
	assert(frame_index==720)
	print("PASS 720 playable frames")
	get_tree().quit()

func step(n:int):
	for k in n:
		g._advance_sim(.05)
		if k%197==0: roundtrip()

func roundtrip():
	var candidate=g.Colony.new()
	assert(candidate.initialize(731,g.defs))
	var payload:Dictionary=g.sim.export_state()
	assert(candidate.import_state(bytes_to_var(var_to_bytes(payload))),"Cold load tick "+str(g.snap.tick))
	assert(candidate.read_snapshot()==g.snap)

func inspect_site(j:int):
	g._clear()
	g.selected_building=j
	g._render(.0)

func expansion():
	g.set_rate(1)
	g.night=0.
	g.dark=false
	g.manual_light=0
	g.hud._tip.hide()
	g._clear()
	view(Vector3(3.2,1.1,2.1),29.,37.,48.)
	inspect_site(0)
	assert(g.snap.buildings[0].residents.size()==8)
	await capture("housing")
	inspect_site(3)
	press_button("place3")
	step(1)
	assert(g.snap.people[3].home==3)
	await capture("cabin")
	g._clear()
	buy(["smith",8,-7])
	step(950)
	buy(["tower",24,-14])
	assert(g.snap.buildings.size()==7)
	step(113)
	assert(not g.snap.buildings[6].ready)
	step(1400)
	assert(g.snap.buildings[5].ready and g.snap.buildings[6].ready)
	view(Vector3(8,1.2,-6.5),33.,29.,18.)
	inspect_site(5)
	press_button("place0")
	step(1)
	assert(g.snap.people[0].station==5)
	press_button("upgrade")
	step(1)
	assert(g.snap.buildings[5].upgrading)
	step(95)
	await capture("smith")
	inspect_site(6)
	press_button("place7")
	step(200)
	assert(g.snap.buildings[6].workers==[7])
	g._clear()
	key_event(KEY_F1)
	assert(g.selected_person==6)
	view(Vector3(-3,.5,4.),24.,38.,23.)
	tap(g.cam.unproject_position(Vector3(-5,0,5)),MOUSE_BUTTON_RIGHT)
	step(70)
	assert(g.snap.people[6].pos==Vector2(-5,5))
	view(Vector3(9,1.,-23.),17.,28.,21.)
	g._render(.0)
	var pos:Vector3=g.people.cast[g.snap.people.size()+1].root.position
	tap(g.cam.unproject_position(pos+Vector3.UP),MOUSE_BUTTON_RIGHT)
	step(1)
	assert(g.snap.people[6].guard.enemy==1)
	step(545)
	assert(g.snap.people[6].rank>0 and g.snap.zombies[1].hp==0)
	var who:Vector2=g.snap.people[6].pos
	g._render(.0)
	step(1)
	view(Vector3(who.x,1.,who.y),-156.,18.,7.8)
	g.hud._tip.hide()
	await capture("guard")
	step(1150)
	assert(g.snap.buildings[6].last_shot>=0 and g.snap.zombies[0].hp==0 and g.snap.people[7].posted)
	for period in 72:
		if g.snap.bolts>0 and g.snap.people[6].rank>=3: break
		step(100)
	assert(g.snap.buildings[5].level==2 and g.snap.bolts>0)
	press_button("equip")
	step(1)
	assert(g.snap.people[6].guard.gear==1)
	step(4)
	roundtrip()
	var veteran:Dictionary=g.sim.export_state()
	var checkpoint=g.store
	g.store=preload("res://camp_store.gd").new("user://veteran-test-"+str(OS.get_process_id())+".save")
	key_event(KEY_F5)
	step(21)
	key_event(KEY_F9)
	assert(g.sim.export_state()==veteran)
	g.store=checkpoint
	g.set_rate(1)
	g.manual_light=0
	g.night=0.
	g.dark=false
	view(Vector3(who.x,1.,who.y),-156.,18.,7.8)
	key_event(KEY_F1)
	g.hud._tip.hide()
	await capture("elite")
	view(Vector3(24.,2.34,-14.),36.,23.,17.)
	inspect_site(6)
	await capture("tower")
	view(Vector3(8,1.2,-6.5),33.,29.,18.)
	inspect_site(5)
	g._render(0.)
	step(1)
	await capture("forge")
	for id in [3,0,1,2,4,6]:
		while g.snap.wood<g.snap.catalog[g.snap.buildings[id].kind].upgrade and g.snap.tick<23000: step(100)
		inspect_site(id)
		press_button("upgrade")
		step(1)
		assert(g.snap.buildings[id].upgrading)
		step(930)
		assert(g.snap.buildings[id].level==2)
	assert(g.snap.people.size()==10 and g.snap.beds==14)
	g._clear()
	view(Vector3(5.,1.4,1.),24.,35.,54.)
	g.hud._tip.hide()
	g.dark=false
	g.night=0.
	await capture("expanded")
	print("PASS homes, stations, guard orders, XP, resupply, equipment and seven upgrades at ",g.snap.tick)
	if rendered: await measure()
	g._clear()
	g._render(.0)


func campaign_controls():
	key_event(KEY_B)
	g._render(.0)
	assert(g.hud._trade.visible and g.hud._trade_rows["mill"][0].text!="")
	await capture("production")
	key_event(KEY_ESCAPE)
	key_event(KEY_M)
	assert(g.sound.muted)
	key_event(KEY_M)
	assert(not g.sound.muted and g.sound.bank.size()==21)
	for clip in g.sound.bank.values(): assert(clip.get_length()>.45 and clip.data.size()>1000)
	key_event(KEY_X)
	g.hud._tip.hide()
	g._render(1.)
	assert(g.selected_cache==0)
	await capture("cache")
	g._clear()
	g.home(true)
	g._render(0.)
	var a:Vector2=g.cam.unproject_position(g.people.cast[6].root.position+Vector3.UP)
	var b:Vector2=g.cam.unproject_position(g.people.cast[7].root.position+Vector3.UP)
	var area:=Rect2(a,b-a).abs().grow(38.)
	g.qa=false
	for i in 3:
		if i==1:
			var move:=InputEventMouseMotion.new()
			move.position=area.end
			move.relative=area.size
			get_viewport().push_input(move,true)
		else:
			var click:=InputEventMouseButton.new()
			click.button_index=MOUSE_BUTTON_LEFT
			click.pressed=i==0
			click.position=area.position if i==0 else area.end
			get_viewport().push_input(click,true)
	g.qa=true
	g._render(0.)
	assert(g.squad==[6,7])
	assert(not g.hud._buttons.who0.visible and g.hud._buttons.who7.visible)
	await capture("squad")
	tap(g.cam.unproject_position(Vector3(0,0,6)),MOUSE_BUTTON_RIGHT)
	var commands:Dictionary=g.sim.export_state().orders[0]
	assert(commands.size()==2 and commands.values()[0].point!=commands.values()[1].point)
	g._clear()
	assert(g.sim.initialize(731,g.defs))
	g.snap=g.sim.read_snapshot()
	g.order_tick=-1000
	g._render(0.)
	print("PASS marquee, two formation slots, soldier roster, 21 streams and economy panel")

func campaign_views():
	if not "--snapshots" in OS.get_cmdline_user_args(): return
	for key in ["split","fishing","tower","town","wave","final"]:
		if "--wave-only" in OS.get_cmdline_user_args() and key!="final": continue
		var path:String="user://v3-qa-"+key+".bin"
		assert(FileAccess.file_exists(path),path)
		var f:=FileAccess.open(path,FileAccess.READ)
		var data:Dictionary=f.get_var()
		f.close()
		assert(g.sim.import_state(data))
		g.snap=g.sim.read_snapshot()
		g._clear()
		g._build_content()
		g._sync_time()
		g.dark=false
		g.manual_light=0
		g.night=0.
		g.pointer=Vector2(7,7)
		g.hud._tip.hide()
		match key:
			"split": view(Vector3(-9.,1.1,2.),-22.,23.,8.4)
			"fishing": view(Vector3(-17.,.65,-18.),-32.,27.,16.)
			"tower":
				inspect_site(6)
				view(Vector3(0.,3.92,-9.),23.,19.,21.)
			"town":
				g.hud.toggle_trade()
				view(Vector3(9.,1.,0.),28.,51.,83.)
				await capture("industry")
				g.hud.toggle_trade()
				view(Vector3(12.,2.,-8.),30.,32.,57.)
			"wave","final":
				g.manual_light=1
				g.night=.86
				g.dark=true
				view(Vector3(1.,1.,-5.),23.,46.,69.)
				for enemy in g.snap.zombies:
					if enemy.kind=="brute" and enemy.hp>0:
						var p:Vector2=enemy.pos
						var dir:Vector2=enemy.direction
						view(Vector3(p.x,1.08,p.y),rad_to_deg(atan2(dir.x,dir.y))+.23,15.,6.4)
						await capture("brute")
						break
				view(Vector3(1.,1.,-5.),23.,46.,69.)
		await capture("v3-"+key)
		if key=="final" and rendered: await measure()
		if key=="tower":
			assert(g.snap.buildings[6].workers.size()==2)
			press_button("place7")
			step(90)
			g._render(.0)
			assert(g.hud._buttons.extra.visible and g.snap.buildings[6].workers==[6])
			press_button("extra")
			step(44)
			g._render(.0)
			assert(g.snap.people[6].posted and g.snap.people[6].guard.deck==1)
			press_button("place7")
			step(80)
			assert(g.snap.people[7].posted and g.snap.people[7].guard.deck==0)
			print("PASS single archer switches deck, second archer occupies lower deck")
		if key=="town":
			view(Vector3(0.,1.15,10.),112.,27.,10.)
			for step_no in 400:
				if g.snap.people[1].state=="post" or g.snap.people[1].state=="harvest" and g.snap.people[1].progress>.32: break
				g._advance_sim(.05)
				g._render(.0)
			g.hud._tip.hide()
			await capture("farmer")
		step(23)
		g._render(.05)
		roundtrip()
	print("PASS campaign scene checkpoints")
