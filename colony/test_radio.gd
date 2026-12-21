extends SceneTree
## Isolated V5 tests. Existing profile slots and the real campaign scene are
## never opened. The late-game fixture below is not a campaign playthrough.
const Sim=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
const Receiver=preload("res://radio_ui.gd")
var cfg:=Data.definitions()
var _commands:=[]
var _clips:={}

func _init():
	call_deferred("_test")

func _sim():
	var sim:=Sim.new()
	assert(sim.initialize(731,cfg))
	return sim

func request(id:String,choice:int)->Dictionary:
	return {"type":"radio","id":id,"choice":choice}

func _test():
	var c=_sim()
	var control=_sim()
	var before:Dictionary=c.export_state()
	var snapshot:Dictionary=c.read_snapshot()
	assert(snapshot.radio.total==15 and snapshot.radio.done==0 and snapshot.radio.ready==1)
	assert(snapshot.radio.rows[0].id=="bruecke" and snapshot.radio.rows[0].ready)
	snapshot.radio.rows[0].offers[0].items[0].count=999
	assert(c.read_snapshot().radio.rows[0].offers[0].items[0].count==8)
	assert(before==c.export_state())
	for n in 31:
		c.radio.snapshot(c)
		c.step_tick()
		control.step_tick()
	assert(control.export_state()==c.export_state())
	var bad=cfg.duplicate(true)
	bad.radio.jobs[0].requires={"morgen":1}
	assert(not Sim.new().initialize(731,bad))
	bad=cfg.duplicate(true)
	bad.radio.jobs[2].rewards[1].items={"battery":-1}
	assert(not Sim.new().initialize(731,bad))
	for invalid in [request("fake",1),request("bruecke",2),request("bruecke",-1),{"type":"radio","id":"bruecke","choice":0.0},{"type":"radio","id":"bruecke","choice":0,"bonus":10}]:
		assert(not c.enqueue_command(c._tick,1,invalid))
	var fresh=_sim()
	assert(fresh.enqueue_command(0,5,request("bruecke",0)))
	assert(fresh.enqueue_command(0,2,request("bruecke",1)))
	assert(fresh.enqueue_command(0,1,request("morgen",0)))
	var twin=_sim()
	assert(twin.import_state(bytes_to_var(var_to_bytes(fresh.export_state()))))
	twin.step_tick()
	fresh.step_tick()
	assert(twin.export_state()==fresh.export_state())
	assert(fresh.stores.scrap==4 and fresh.stores.stew==0 and fresh._wood==16)
	assert(fresh.read_snapshot().radio.done==1)
	assert(twin.import_state(bytes_to_var(var_to_bytes(fresh.export_state()))))
	assert(twin.read_snapshot().radio==fresh.read_snapshot().radio)
	for key in ["day","choice","repair"]:
		var corrupt:Dictionary=fresh.export_state()
		corrupt.radio.claims.bruecke[key]=99
		assert(not twin.import_state(corrupt))
		assert(twin.export_state()==fresh.export_state())
	var false_claim:Dictionary=fresh.export_state()
	false_claim.radio.claims.saat={"choice":0,"day":1,"repair":0}
	assert(not twin.import_state(false_claim))
	assert(twin.export_state()==fresh.export_state())
	var failed=_sim()
	failed.stores.stew=failed._cap-7
	failed.radio.apply(failed,request("bruecke",0))
	assert(failed._wood==20 and failed.stores.stew==failed._cap-7 and failed.radio.snapshot(failed).done==0)
	failed._wood=3
	failed.radio.apply(failed,request("bruecke",1))
	assert(failed._wood==3 and failed.stores.scrap==0 and failed.radio.snapshot(failed).done==0)
	print("PASS optional dispatches, stock protection, pure previews, command order and pending/claimed replay")
	var complete:Dictionary={}
	for choice in 2:
		var world=_sim()
		_fixture(world)
		for job in cfg.radio.jobs:
			# Make every offer affordable and leave room for every package.
			for key in world.stores: world.stores[key]=15
			world._wood=20
			world._food=20
			world.integrity=int(world.rules.integrity)-60
			var initial:Dictionary=world.radio.snapshot(world)
			var row:Dictionary=initial.rows[initial.done]
			assert(row.ready and row.offers[choice].enabled,job.id)
			if job.id=="maschine":
				world._wood=world._cap-24
				world._task[0]=world.WOOD
				world._amount[0]=2
				assert(not world.radio.snapshot(world).rows[initial.done].offers[0].enabled)
				world._task[0]=0
				world._amount[0]=0
				world._wood=20
			var inventory:Dictionary=world.stores.duplicate()
			inventory.merge({"wood":world._wood,"food":world._food,"repair":world.integrity})
			world.radio.apply(world,request(job.id,choice))
			world.radio.apply(world,request(job.id,1-choice))
			var final:Dictionary=world.radio.snapshot(world)
			assert(final.done==initial.done+1,job.id)
			for key in inventory:
				var paid:=int(job.cost.get(key,0))
				var gain:=int(job.rewards[choice].items.get(key,0))
				if key=="repair": gain=mini(gain,60)
				assert(world.radio._stock(world,key)==inventory[key]+gain-paid,job.id+" "+key)
			var old:Dictionary=world.radio.save()
			assert(world.radio.restore(world,old))
			assert(final==world.radio.snapshot(world))
		complete=world.radio.snapshot(world)
		assert(complete.done==15 and complete.ready==0)
		var bad_history:Dictionary=world.radio.save()
		bad_history.claims.erase("schule")
		assert(not world.radio.restore(world,bad_history))
	print("PASS 15 offers × both choices, capped repairs, reservations, dependencies and history")
	var receiver:=Receiver.new()
	root.add_child(receiver)
	receiver.setup()
	receiver.order.connect(func(cmd): _commands.append(cmd))
	receiver.closed.connect(func(): _commands.append("closed"))
	receiver.open(c.read_snapshot())
	assert(receiver.visible)
	receiver._surface.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for size in [Vector2(1024,768),Vector2(1280,720),Vector2(1440,900),Vector2(1920,1080)]:
		receiver._surface.size=size
		receiver._resize()
		var corner:Vector2=receiver._panel.position+receiver._panel.size*receiver._panel.scale
		assert(receiver._panel.position.x>0 and receiver._panel.position.y>0)
		assert(corner.x<size.x and corner.y<size.y)
	receiver._surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for view in [c.read_snapshot().radio,complete]:
		receiver.sync({"radio":view})
		for n in view.total:
			receiver._choose(n)
			_layout(receiver)
		await process_frame
	receiver.close()
	_commands.clear()
	receiver.open(c.read_snapshot())
	receiver._send("bruecke",1)
	receiver._send("bruecke",0)
	assert(not receiver.visible and _commands==[request("bruecke",1),"closed"])
	assert(_clips.is_empty())
	receiver.queue_free()
	await process_frame
	print("PASS four radio layouts, paging, single order, close and input suppression")
	quit(0)

func _fixture(world):
	world._tick=(14*1440-int(world.rules.opening_minute))*int(world.rules.minute_ticks)
	world._cap=100
	world.completed=6
	world.searched.fill(1)
	world._add_person(Vector2i(-3,4))
	for k in ["garden","tower","kitchen"]: world._sites.append({"kind":k,"ready":true,"lantern":k=="tower"})
	world.discovery._known={"V1":true,"V2":true,"L1":true,"B1":true}
	world.discovery._machines[1]={}

func _layout(receiver):
	for element in receiver._content.get_children():
		if not (element is Button or element is Label) or element.text.is_empty(): continue
		var font:Font=element.get_theme_font("font")
		var pt:int=element.get_theme_font_size("font_size")
		var width:float=font.get_string_size(element.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
		var clipped:bool=width>element.size.x+1
		if element is Label and element.autowrap_mode!=TextServer.AUTOWRAP_OFF:
			var size:Vector2=font.get_multiline_string_size(element.text,HORIZONTAL_ALIGNMENT_LEFT,element.size.x,pt)
			clipped=size.y>element.size.y
		if clipped and not _clips.has(element.text):
			_clips[element.text]=true
			print("CLIP ",element.text," ",width," / ",element.size)
