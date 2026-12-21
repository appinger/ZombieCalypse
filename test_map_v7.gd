extends SceneTree
## Read-only cartography and a real round trip. No user slots are accessed.
const Chart=preload("res://valley_map.gd")
const Data=preload("res://frontier_data.gd")
const Frontier=preload("res://colony/frontier.gd")
var checks:=0
var failures:=0
var orders:=[]
var focuses:=[]

func _init(): call_deferred("_test")

func _check(ok:bool,what:String):
	checks+=1
	if not ok:
		printerr("FAIL "+what)
		failures+=1

func _tap(chart,pos:Vector2):
	var event:=InputEventMouseButton.new()
	event.position=pos
	event.pressed=true
	event.button_index=MOUSE_BUTTON_LEFT
	chart._hit(event)

func _test():
	var cfg:=Data.next_valley()
	var sim=Frontier.new()
	if cfg.is_empty() or not sim.initialize(731,cfg):
		printerr("FAIL V7 setup")
		quit(1)
		return
	var before:Dictionary=sim.export_state()
	var state:Dictionary=sim.read_snapshot()
	var chart=Chart.new()
	root.add_child(chart)
	chart.setup(cfg)
	chart.dispatch.connect(func(g,id): orders.append([g,id]))
	chart.focus_requested.connect(func(p,id): focuses.append([p,id]))
	chart.open(state,Vector2.ZERO)
	await process_frame
	await process_frame
	_check(chart._long_valley and is_equal_approx(chart._unit.x,chart._unit.y),"no distortion")
	_check(chart._grid._solid==sim._grid._solid,"simulation and chart agree")
	_check(chart._send.disabled and chart.person==-1 and chart.selected==0,"preview vehicle, no implicit order")
	_tap(chart,Vector2(470,350))
	_check(chart.visible and focuses.is_empty(),"travel estimate is not map terrain")
	for gate in cfg.campaign.gates:
		_check(chart._chart.has_point(chart._xy(Vector2(gate[0],gate[1]))),"gate "+str(gate))
	for cache in state.caches:
		var marker:Vector2=chart._pins[cache.id]
		_tap(chart,marker)
		_check(chart._chart.has_point(marker) and chart.selected==cache.id,"select "+cache.name)
		_check(chart._guide>=0 and chart._leg_ticks.y==state.search_ticks,"preview "+cache.name)
		for i in 2:
			chart._choose_guard(i)
			_check(not chart._send.disabled and chart._leg_ticks.x>0 and chart._leg_ticks.z>0,"timing "+cache.name)
			_check(chart._outbound[-1]==cache.pos+Vector2(0,2) and chart._homeward[-1]==Vector2(state.entrance),"doors "+cache.name)
			for path in [chart._outbound,chart._homeward]:
				var valid:=true
				for p in path:
					if not sim._grid.open(Vector2i(p)) or not chart._chart.has_point(chart._xy(p)): valid=false
				_check(valid,"reachable "+cache.name)
	_check(orders.is_empty() and sim.export_state()==before and sim.read_snapshot()==state,"previews post no orders")
	var closed:=state.duplicate(true)
	closed.barriers.append({"kind":"fence","pos":closed.caches[0].pos+Vector2(0,2)})
	chart.open(closed,Vector2.ZERO)
	chart._choose_guard(0)
	chart._submit()
	_check(chart._blocked and chart._send.disabled and orders.is_empty(),"no order for blocked entrance")
	chart._choose(4)
	_check(not chart._blocked and not chart._send.disabled,"recalculate after changing target")
	var night:=state.duplicate(true)
	night.minute=1435
	night.night_watch=true
	night.people[6].guard.tower=3
	chart.open(night,Vector2.ZERO)
	_check(chart._guide==7 and chart.person==-1,"preview respects unavailable guards")
	await process_frame
	await process_frame
	var faster:=state.duplicate(true)
	faster.people[6].rank=5
	faster.people[6].guard.talent="stamina"
	chart.open(faster,Vector2.ZERO)
	chart._choose_guard(0)
	var fast:Vector3i=chart._leg_ticks
	chart.open(state,Vector2.ZERO)
	chart._choose_guard(0)
	_check(fast.x<chart._leg_ticks.x and fast.z<chart._leg_ticks.z,"speed bonuses")
	chart._choose(0)
	var trip:Vector3i=chart._leg_ticks
	chart._submit()
	_check(orders==[[6,0]],"one explicit order")
	_check(sim.enqueue_command(0,1,{"type":"search","person":6,"cache":0}),"trip accepted")
	var predicted:=trip.x+trip.y+trip.z
	for tick in predicted+4:
		sim.step_tick()
		if sim.searched[0] and not sim._guards[6].moving: break
	_check(sim.searched[0] and not sim._guards[6].moving and sim._tick==predicted,"return timing")
	print("VALLEY MAP V7: %d checks, %d failed, round trip %d ticks, forecast %d"%[checks,failures,sim._tick,predicted])
	quit(1 if failures else 0)
