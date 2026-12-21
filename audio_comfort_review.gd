extends SceneTree
## Run only with --headless --audio-driver Dummy. Count admitted cues on the
## same one-minute timeline, then verify real mixer voices and shutdown.
const Config=preload("res://frontier_data.gd")
const Expansion=preload("res://expansion_data.gd")

class Mixer extends "res://soundscape.gd":
	var counting:=false
	var cues:={}

	func _spatial(key:String,p:Vector2,bus:String,gain:float,priority:=1,height:=.9):
		if not counting:
			super._spatial(key,p,bus,gain,priority,height)
			return
		# Don't queue a minute of samples in a single audio buffer.
		var kind:="work" if bus=="machines" else ("steps" if key=="step" else "crowd")
		cues[kind]=cues.get(kind,0)+1

var sound:=Mixer.new()
var snap:={"minute":900,"tick":1,"people":[],"buildings":[]}
var valid:=true
var checks:=0

func _init():
	call_deferred("_run")

func _check(ok:bool,label:String):
	checks+=1
	if not ok:
		valid=false
		printerr("CHECK FAILED: ",label)

func _crowd(speed:int)->Dictionary:
	sound.reset()
	sound.update(snap,Vector3.ZERO,0.,0.,false,speed)
	sound.counting=true
	sound.cues={}
	# Moving sources defeat per-source cooldowns alone. Submit a request
	# every tick at alternating positions, including a duplicate work event.
	for tick in range(1,1200*speed+1):
		var p:=Vector2(-4. if tick%2 else 4.,tick%7)
		var work:={"type":"build","tick":tick,"pos":p}
		sound.play_events([work,work,{"type":"step","tick":tick,"pos":p},
			{"type":"growl","tick":tick,"pos":p}])
	sound.counting=false
	print("60 s at ",speed,"x, accepted ",sound.cues)
	return sound.cues

func _gain(speed:int)->float:
	sound.reset()
	sound.update(snap,Vector3.ZERO,0.,0.,false,speed)
	sound.play_events([{"type":"build","tick":2,"pos":Vector2.ZERO}])
	_check(sound.spatial[0].playing,"work voice at "+str(speed)+"x")
	return sound.spatial[0].volume_db

func _run():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("Requires --headless --audio-driver Dummy")
		sound.free()
		quit(1)
		return
	var camera:=Camera3D.new()
	root.add_child(camera)
	sound.playback=true
	root.add_child(sound)
	var normal:=_crowd(1)
	var fast:=_crowd(4)
	for key in ["steps","work","crowd"]:
		_check(fast.get(key,0)>0 and fast.get(key,0)<normal.get(key,0),"fewer "+key+" at 4x")
	_check(normal.get("steps",0)<=110 and normal.get("work",0)<=72 and normal.get("crowd",0)<=80,
		"bounded routine cues across different sources")
	var standard_db:=_gain(1)
	var fast_db:=_gain(4)
	_check(is_equal_approx(standard_db-fast_db,5.),"automatic 4x attenuation")
	print("Work voice in dB at 1x / 4x ",standard_db," / ",fast_db)
	sound.play_events([{"type":"alarm","tick":3,"pos":Vector2.ZERO}])
	_check(sound.chime.playing and sound.chime.volume_db==-14.,"distinct alarm at 4x")
	sound.play_events([{"type":"loss","tick":4,"pos":Vector2.ZERO}])
	_check(sound.chime.stream==sound.bank.loss,"loss has its own sound")
	sound.ui("select")
	sound.ui("order")
	_check(sound._click.stream==sound.valley.select,"click burst suppressed")
	sound.reset()
	sound._console._sliders.alerts.value=0.
	sound.play_events([{"type":"alarm","tick":3,"pos":Vector2.ZERO}])
	_check(not sound.chime.playing and sound._duck==0.,"silent alerts leave other levels alone")
	sound._console._sliders.ui.value=0.
	sound.ui("radio")
	_check(not sound._radio.playing,"radio follows UI fader")
	sound._console._toggle_mute()
	sound._console._toggle_quiet()
	sound._console._reset()
	_check(sound.levels==sound.DEFAULT_LEVELS and not sound.muted and not sound.night_mode,
		"one set of defaults for mixer and panel")
	var cfg:=Config.definitions()
	var ground:=sound.terrain
	var track:=Vector2(10,-34)
	_check(ground.surface(track,0.)=="soil","no outer road on historical map")
	_check(Expansion.apply(cfg),"load extended valley")
	ground.configure(cfg.valley)
	_check(ground.surface(track,0.)=="gravel","new roads use actual gravel")
	_check(ground.ridge_weight(Vector2(17,-32))>.99 and ground.ridge_weight(Vector2.ZERO)==0.,
		"ridge and camp are distinct")
	_check(ground.asphalt_weight(Vector2(28,4))>.99 and ground.asphalt_weight(Vector2.ZERO)==0.,
		"street has its own wet ambience")
	snap.buildings=[{"id":0,"kind":"tent","pos":Vector2(2,1),"w":6,"d":6,"ready":true}]
	snap.tick+=1
	sound.update(snap,Vector3.ZERO,0.,.5,false)
	_check(sound.loops.fire.position.is_equal_approx(Vector3(4.36,.48,3.6)),"fire follows footprint centre")
	await physics_frame
	sound.update(snap,Vector3.ZERO,0.,.5,true)
	# --fixed-fps advances scene timers faster than the Dummy audio thread.
	# Preserve shutdown's quarter-second drain in real time even in that mode.
	var drain_until:=Time.get_ticks_msec()+250
	await sound.shutdown()
	_check(not sound.playback and sound.loops.values().all(func(v): return not v.playing),
		"paused loops stop before exit")
	_check(sound.score.players.all(func(v): return not v.playing) and
		sound.spatial.all(func(v): return not v.playing),"score and spatial voices stop")
	sound.queue_free()
	camera.queue_free()
	await process_frame
	while Time.get_ticks_msec()<drain_until:
		OS.delay_msec(8)
		await process_frame
	print("PASS" if valid else "FAIL"," audio comfort checks ",checks)
	quit(0 if valid else 1)
