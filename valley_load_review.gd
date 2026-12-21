extends SceneTree
## Isolated M8 load test. Generate v7-qa-town.bin in a disposable profile
## with colony/test_frontier.gd -- --v7 --snapshots --seed=731, then run
## --audio-driver Dummy --script res://valley_load_review.gd -- --v7
## Use --v5 or --v6 in both commands for the earlier valleys.
## Default: deterministic 60 Hz input for 90 samples per condition.
## Add --seconds=60 for real-time sampling, --crowd=100 or --crowd=500,
## --phase=day|night|rain|menu, --quality=0|1|2, or --frames=180.
## No headless measurement is presented as graphics performance.
const PHASES:=["day","night","rain","menu"]
const WARMUP:=12
var village:=Vector3(29.,1.2,-20.)
const CAMP:=Vector3(2.,1.2,0.)
const FACTORY:=Vector3(22.,1.2,3.)
const FIXED:=1./60.

class QuietLog extends "res://session_log.gd":
	func begin() -> void: pass

class TimedColony extends "res://colony/frontier.gd":
	var tick_ms:Array[float]=[]
	var east:int
	var west:int
	var start_tick:int
	var replacements:=0

	func populate(n:int)->bool:
		# Only the read-only QA town is imported. Replace its old wave records
		# in memory with a fixed, mixed crowd on walkable village cells. No
		# campaign run, score or save file can result from this fixture.
		var cells:Array[Vector2i]=[]
		var offset:=Vector2i(10,-16) if _cfg.get("generation",5)>=7 else Vector2i.ZERO
		for z in range(-29+offset.y,offset.y):
			for x in range(8+offset.x,38+offset.x):
				var p:=Vector2i(x,z)
				if _grid.open(p): cells.append(p)
		if cells.size()<n: return false
		var center:=Vector2i(29,-20)+offset
		cells.sort_custom(func(a,b):
			var d:int=a.distance_squared_to(center)-b.distance_squared_to(center)
			return a<b if d==0 else d<0)
		east=_grid.index(Vector2i(37,-11)+offset)
		west=_grid.index(Vector2i(24,-29)+offset)
		if not _grid.open(_grid.point(east)) or not _grid.open(_grid.point(west)): return false
		var waves:Array=horde.waves
		horde=preload("res://colony/horde.gd").new()
		horde.setup({"campaign":rules,"forest_paths":[],"pursuit":_cfg.get("pursuit",{})})
		horde.plan.clear()
		horde.waves=waves
		horde.waves[completed].first=n
		flight.active.clear()
		_foes.clear()
		start_tick=_tick
		for j in n:
			# One actor per cell, with open lanes across the village.
			var cell:=cells[j*mini(cells.size(),n*2)/n]
			var pos:=cell*MM
			var kind:String=["walker","runner","walker","brute"][j%4]
			horde.plan.append({"kind":kind,"at":_tick,"wave":completed})
			horde._add(pos,_grid.index(cell),east if j%2 else west)
			_foes.append({"hp":int(horde.spec(j).hp),"return_at":0,"attack":0})
		return true

	func step_tick():
		# Keep the crowd moving within the village throughout long runs.
		# Only destinations are injected. Movement, avoidance, collisions and
		# the rest of the tick use the unmodified colony implementation.
		if _tick!=start_tick and (_tick-start_tick)%100==0:
			for j in horde.living:
				horde.goal[j]=east if horde.goal[j]==west else west
		var start:=Time.get_ticks_usec()
		super()
		tick_ms.append(.001*(Time.get_ticks_usec()-start))
		# The town's real defenders can thin out even this distant group.
		# Replace losses in the same slot outside the measured simulation tick.
		if horde.living.size()<_foes.size():
			for j in _foes.size():
				if _foes[j].hp>0: continue
				replacements+=1
				_foes[j].hp=int(horde.spec(j).hp)
				horde.death[j]=-1
				horde.wound[j]=-1
				horde.living.append(j)
			horde.living.sort()

var game
var town:Dictionary
var fixture:String
var config:Dictionary
var frames:=90
var seconds:=0.
var quality:=0
var phases:=PHASES.duplicate()
var counts:=[100,500]
var headless:=true

func _init():
	call_deferred("_run")

func _options()->bool:
	var args:=OS.get_cmdline_user_args()
	var version:=0
	for idx in range(5,9):
		if ("--v%d"%idx) in args:
			if version: return false
			version=idx
	if version==0 or AudioServer.get_driver_name()!="Dummy": return false
	fixture="user://v%d-qa-town.bin"%version
	if version>=7: village=Vector3(39.,1.2,-36.)
	for arg in args:
		var value:=arg.get_slice("=",1)
		match arg.get_slice("=",0):
			"--v5","--v6","--v7","--v8": pass
			"--frames": frames=int(value)
			"--seconds": seconds=float(value)
			"--quality": quality=int(value)
			"--crowd": counts=[int(value)]
			"--phase": phases=[value]
			_: return false
	return frames>=12 and seconds>=0. and seconds<=120. and quality in [0,1,2] and counts[0] in [100,500] and phases[0] in PHASES

func _run():
	if not _options():
		printerr("Expected --audio-driver Dummy --script res://valley_load_review.gd -- --v5|--v6|--v7|--v8 [--crowd=100|500] [--phase=day|night|rain|menu] [--frames=90 | --seconds=60] [--quality=0|1|2]")
		quit(1)
		return
	var file:=FileAccess.open(fixture,FileAccess.READ)
	if not file or file.get_length()>2097152:
		printerr("Generate ",fixture," with colony/test_frontier.gd and the matching --v5, --v6, --v7 or --v8 plus --snapshots --seed=731 in this QA profile first.")
		quit(1)
		return
	var data=file.get_var()
	file.close()
	if not data is Dictionary:
		printerr("Invalid town fixture ",fixture)
		quit(1)
		return
	town=data
	headless=DisplayServer.get_name()=="headless"
	if headless: root.size=Vector2i(1440,900)
	root.gui_disable_input=true
	game=load("res://camp.tscn").instantiate()
	game.session_log=QuietLog.new()
	# Slots are redirected before _ready(), including initial menu queries.
	for key in ["store","dawn","recovery"]:
		game.set(key,game.Slot.new("user://load-review-%d-%s.save"%[OS.get_process_id(),key]))
	root.add_child(game)
	game.set_process(false)
	game.set_process_input(false)
	game.set_process_unhandled_input(false)
	game.qa=true
	game.sound.playback=true
	game._choose_menu("start")
	config=game.defs
	game.defs=config.duplicate(true)
	game.always_day=false
	for i in quality: game._quality()
	print("LOAD_ENV ",JSON.stringify({"engine":Engine.get_version_info().string,"cpu":OS.get_processor_name(),
		"gpu":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"headless":headless,"window":str(root.size),"viewport":str(root.get_visible_rect().size),"quality":quality,"audio":AudioServer.get_driver_name(),
		"sample_mode":"wall_clock" if seconds>0. else "fixed_60hz_input","warmup":WARMUP,
		"fixture":fixture,"town_sha256":FileAccess.get_sha256(fixture)}))
	var valid:=true
	for n in counts:
		for phase in phases:
			if not await _measure(n,phase):
				printerr("Invalid load sample: ",n," ",phase)
				valid=false
				break
		if not valid: break
	await game.sound.shutdown()
	print("PASS" if valid else "FAIL"," valley load review (", "headless CPU only" if headless else "rendered",")")
	quit(0 if valid else 1)

func _setup(n:int,phase:String)->bool:
	var sim:=TimedColony.new()
	if not sim.initialize(731,config) or not sim.import_state(town.duplicate(true)):
		printerr("Incompatible fixture. Regenerate ",fixture," with the matching rules.")
		return false
	if not sim.populate(n):
		printerr("Insufficient open village cells or incompatible routes")
		return false
	game._clear()
	game.sound.close_panel()
	game.sound.reset()
	game.sim=sim
	game.snap=sim.read_snapshot()
	if game.snap.threats!=n or game.snap.day!=8:
		printerr("Expected day 8 with ",n," active actors, got ",game.snap.day," / ",game.snap.threats)
		return false
	game.first_light=game.snap.day
	game.step_bank=0.
	game.feedback.clear()
	game._sync_time()
	game._build_content()
	game.set_rate(1)
	game.manual_light=0 if phase=="day" else 1
	# Keep weather constant for each pass by pinning only the visual clock.
	# The simulation keeps exactly the town's original day and tick.
	if phase=="menu": game.menu_action("audio")
	return true

func _camera(t:float,phase:String):
	var p:Vector3
	var distance:float
	if phase=="menu":
		p=CAMP.lerp(village,.5)
		distance=61.
	else:
		p=CAMP.lerp(FACTORY,smoothstep(0.,.32,t)).lerp(village,smoothstep(.32,.68,t))
		distance=lerpf(39.,33.,smoothstep(.48,.84,t))
	game.focus=p
	game.target=p
	game.yaw=34.+(0. if phase=="menu" else 14.*sin(TAU*t))
	game.turn=game.yaw
	game.distance=distance
	game.zoom=distance
	game.pitch=42.
	game.tilt=42.
	var minute:=780 if phase=="day" else (60 if phase=="night" else 1160)
	game.defs.campaign.opening_minute=minute-float(game.snap.tick)/game.defs.campaign.minute_ticks

func _summary(values:Array[float])->Dictionary:
	if values.is_empty(): return {"count":0}
	values.sort()
	return {"count":values.size(),"median":values[ceili(.5*values.size())-1],
		"p95":values[ceili(.95*values.size())-1],"max":values.back()}

func _measure(n:int,phase:String)->bool:
	if not _setup(n,phase): return false
	for i in WARMUP:
		_camera(0.,phase)
		game._advance_sim(FIXED)
		game._render(FIXED)
		await process_frame
	var wet:=phase in ["rain","menu"]
	if (game.rain>.99)!=wet or (game.night==0.)!=(phase=="day"):
		printerr("Unexpected weather: rain ",game.rain,", night ",game.night)
		return false
	if game.sound.blocks_world_at(Vector2.ZERO)!=(phase=="menu"):
		printerr("Unexpected F4 menu state")
		return false
	var burst:=[]
	for zombie in game.snap.zombies:
		burst.append({"type":"growl","pos":zombie.pos})
	burst.append({"type":"alarm","pos":Vector2.ZERO})
	var sim:TimedColony=game.sim
	sim.tick_ms.clear()
	var frame_ms:Array[float]=[]
	var advance_ms:Array[float]=[]
	var render_ms:Array[float]=[]
	var cpu_ms:Array[float]=[]
	var memory_start:=OS.get_static_memory_usage()
	var memory_max:=memory_start
	var draws:=0
	var alarm:=false
	var alarm_sent:=false
	var dt:=FIXED
	var progress:=0.
	var start:=Time.get_ticks_usec()
	var before:=start
	while true:
		_camera(progress,phase)
		var begin_sim:=Time.get_ticks_usec()
		game._advance_sim(dt)
		var begin_view:=Time.get_ticks_usec()
		if progress>=.72 and not alarm_sent:
			alarm_sent=true
			for event in burst: event.tick=game.snap.tick
			game.sound.play_events(burst)
			alarm=game.sound.chime.playing and game.sound.chime.stream==game.sound.valley.bell
		game._render(dt)
		var finish:=Time.get_ticks_usec()
		await process_frame
		var now:=Time.get_ticks_usec()
		frame_ms.append(.001*(now-before))
		advance_ms.append(.001*(begin_view-begin_sim))
		render_ms.append(.001*(finish-begin_view))
		cpu_ms.append(.001*(finish-begin_sim))
		memory_max=maxi(memory_max,OS.get_static_memory_usage())
		draws=maxi(draws,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		if seconds>0.:
			dt=(now-before)*.000001
			progress=(now-start)*.000001/seconds
		else: progress=float(frame_ms.size())/frames
		before=now
		if progress>=1.: break
	var memory_end:=OS.get_static_memory_usage()
	var row:={"crowd":n,"phase":phase,"quality":quality,"headless":headless,
		"active_at_end":game.snap.threats,"replacements":sim.replacements,"buildings":game.snap.buildings.size(),
		"elapsed_s":(before-start)*.000001,"tick_ms":_summary(sim.tick_ms),
		"advance_including_snapshot_ms":_summary(advance_ms),"view_cpu_ms":_summary(render_ms),
		"scene_cpu_ms":_summary(cpu_ms),"frame_wall_ms":_summary(frame_ms),
		"max_draw_calls":draws,"memory_start_bytes":memory_start,"memory_max_bytes":maxi(memory_max,memory_end),
		"memory_end_bytes":memory_end,"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"pending_sim_s":game.step_bank,"alarm_playing":alarm,"rain":game.rain,"night":game.night}
	print("LOAD_SAMPLE ",JSON.stringify(row))
	return alarm and game.snap.threats==n and game.snap.outcome=="playing" and not sim.tick_ms.is_empty()
