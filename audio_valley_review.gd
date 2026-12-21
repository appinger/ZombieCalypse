extends SceneTree
## Dummy-driver only. Measures the game bus, never system audio or a microphone.
const Mixer=preload("res://soundscape.gd")
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
var capture:=AudioEffectCapture.new()
var sound:=Mixer.new()
var snapshot:={"tick":10,"minute":990,"people":[],"barriers":[{"kind":"gate","pos":Vector2i(-5,7)}],
	"buildings":[{"kind":"tent","ready":true,"w":6,"d":6,"pos":Vector2.ZERO,"id":0},
	{"kind":"cabin","ready":true,"w":6,"d":6,"pos":Vector2(7,5),"id":1},
	{"kind":"mill","ready":true,"pos":Vector2(-7,1),"id":2,"automated":true,"running":false}],
	"zombies":[{"kind":"brute","hp":10,"pos":Vector2(3,3)}],
	"caches":[{"kind":"car","pos":Vector2(19,-22)}]}

func _initialize():
	call_deferred("_run")

func _record(seconds:float)->Vector3:
	capture.clear_buffer()
	await create_timer(seconds).timeout
	var buf:=capture.get_buffer(capture.get_frames_available())
	assert(buf.size()>800)
	var peak:=0.
	var left:=0.
	var right:=0.
	for frame in buf:
		peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
		left+=frame.x*frame.x
		right+=frame.y*frame.y
	return Vector3(peak,sqrt(left/buf.size()),sqrt(right/buf.size()))

func _run():
	assert(DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy")
	capture.buffer_length=.9
	AudioServer.add_bus_effect(0,capture)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	sound.playback=true
	root.add_child(sound)
	sound.update(snapshot,Vector3.ZERO,0.,0.,true)
	await process_frame
	await physics_frame
	for loop in sound.loops.values(): assert(not loop.playing)
	assert(sound.valley.size()==99 and sound.bank.size()==21)
	var hashes:={}
	for clip in sound.valley.values():
		var pcm:PackedByteArray=clip.data
		assert(clip.mix_rate==32000 and not clip.stereo and clip.get_length()>.19)
		var signature:=hash(pcm)
		assert(not hashes.has(signature))
		hashes[signature]=true
		var peak:=0
		for i in range(0,pcm.size(),32): peak=maxi(peak,absi(pcm.decode_s16(i)))
		assert(peak>1400 and peak<29000)
	for base in ["step_soil_0","step_wet_1","split","runner","walker","brute"]:
		var previous:=""
		for i in 30:
			var option:=sound._variant(base,3)
			assert(option!=previous and sound.valley.has(option))
			previous=option
	var unchanged:=snapshot.duplicate(true)
	sound.update(snapshot,Vector3.ZERO,0.,0.,false,1,.05)
	assert(snapshot==unchanged)
	var ground:=sound.terrain
	assert(ground.surface(Vector2(28,4),0.)=="asphalt")
	assert(ground.surface(Vector2(28,4),.9)=="wet")
	assert(ground.surface(Vector2(-4,1),.7)=="gravel")
	assert(ground.surface(Vector2(-5,7),0.)=="plank")
	assert(ground.surface(Vector2(8,10),0.)=="soil")
	assert(ground.surface(ground.school+Vector2(0,2),0.)=="hall")
	assert(ground.village_weight(ground.school)>.8)
	assert(ground.motor==Vector2.INF)
	assert(ground.occluded(Vector2(2,5),Vector2(13,5)))
	assert(not ground.occluded(Vector2(2,10),Vector2(13,10)))
	assert(ground.voice_at(Vector2(3,3))=="brute")
	snapshot.buildings[2].running=true
	snapshot.tick+=1
	sound.update(snapshot,Vector3.ZERO,0.,0.,false)
	assert(ground.motor.is_finite())
	sound.toggle_panel()
	assert(sound.blocks_world_at(Vector2.ZERO))
	var card:=sound._console._card
	for item in card.get_children():
		assert(card.get_global_rect().encloses(item.get_global_rect()))
		for other in card.get_children():
			if other.get_index()<=item.get_index(): continue
			assert(not other.get_global_rect().intersects(item.get_global_rect()))
	assert(sound._console._sliders.size()==7)
	assert(is_equal_approx(sound.levels.music,.42))
	sound._console._sliders.weather.value=35
	assert(is_equal_approx(sound.levels.weather,.35))
	sound._console._toggle_quiet()
	assert(sound.night_mode and sound._db("alerts",-14.)< -18.)
	var settings:=sound._settings()
	var cfg:=ConfigFile.new()
	cfg.set_value("audio","mix",settings)
	var readback:=ConfigFile.new()
	assert(readback.parse(cfg.encode_to_text())==OK)
	sound._console._reset()
	assert(sound._adopt_settings(readback.get_value("audio","mix",{})))
	assert(sound._settings()==settings)
	var invalid:=settings.duplicate(true)
	invalid.levels.weather=-1.
	assert(not sound._adopt_settings(invalid) and sound._settings()==settings)
	invalid.levels.weather=NAN
	assert(not sound._adopt_settings(invalid) and sound._settings()==settings)
	assert(not sound._adopt_settings({"muted":true}))
	sound.read_preferences()
	sound.save_preferences()
	assert(not sound._persist)
	sound._console._reset()
	assert(sound.levels.weather==1. and not sound.night_mode)
	assert(sound.close_panel() and not sound.blocks_world_at(Vector2.ZERO))
	assert(not sound.close_panel())
	sound.reset()
	sound.update(snapshot,Vector3.ZERO,0.,0.,false)
	sound.play_events([{"type":"gate","tick":12,"pos":Vector2(2,2)},
		{"type":"gate","tick":12,"pos":Vector2(2,2)},{"type":"gate","tick":12,"pos":Vector2(-4,2)}])
	assert(sound.spatial[0].playing and sound.spatial[1].playing and not sound.spatial[2].playing)
	sound.play_events([{"type":"growl","tick":13,"pos":Vector2(3,3)}])
	assert(sound._voices[2].key.begins_with("brute_"))
	sound.play_events([{"type":"alarm","tick":14,"pos":Vector2.ZERO},{"type":"finish","tick":14,"pos":Vector2.ZERO}])
	assert(sound.chime.playing and sound.chime.stream==sound.valley.bell)
	assert(sound._notice.playing and sound._notice.stream==sound.bank.finish)
	assert(sound._db("people",-21.)==-25.)
	for i in 18: sound.update(snapshot,Vector3.ZERO,0.,1.,false,4,.05)
	assert(sound._db("people",-21.)==-21.)
	sound.update(snapshot,Vector3.ZERO,0.,1.,true)
	await create_timer(.14).timeout
	assert(sound.loops.fire.stream_paused and sound.chime.stream_paused)
	var paused:=await _record(.12)
	assert(paused.x<.0002)
	sound.play_events([{"type":"lamp","pos":Vector2.ZERO,"tick":snapshot.tick}])
	snapshot.tick+=1
	sound.update(snapshot,Vector3.ZERO,0.,.9,false)
	assert(sound._notice.stream==sound.valley.spark)
	sound.muted=true
	sound.reset()
	sound.update(snapshot,Vector3.ZERO,0.,1.,false)
	assert(sound.loops.fire.stream_paused and not sound.chime.playing)
	await create_timer(.12).timeout
	var muted:=await _record(.11)
	assert(muted.x<.0002)
	sound.muted=false
	sound.reset()
	sound._console._sliders.music.value=0.
	for track in sound.loops:
		if track!="fire": sound.loops[track].stop()
	var anchor:=Vector3(-1.,0.,2.1)
	for i in 20: sound.update(snapshot,anchor,0.,0.,false)
	await create_timer(.12).timeout
	var east:=await _record(.28)
	for i in 20: sound.update(snapshot,anchor,180.,0.,false)
	await create_timer(.12).timeout
	var west:=await _record(.28)
	print("Fire, opposite camera angles [peak, L rms, R rms] ",east," / ",west)
	assert(east.z>east.y*1.1 and west.y>west.z*1.1)
	for track in sound.loops: sound.loops[track].play()
	var burst:=[]
	for i in 100:
		var point:=Vector2.RIGHT.rotated(TAU*i/100.)*6.+Vector2(0,2)
		snapshot.zombies.append({"pos":point,"kind":"runner","hp":10})
		burst.append({"type":"growl","pos":point,"tick":30})
	snapshot.tick=30
	sound.update(snapshot,Vector3.ZERO,0.,1.,false,4)
	sound.play_events(burst)
	sound.play_events([{"type":"alarm","pos":Vector2.ZERO,"tick":30}])
	sound.update(snapshot,Vector3.ZERO,0.,1.,false,4)
	assert(sound.chime.playing and sound.spatial.size()==22)
	var crowd:=await _record(.58)
	print("100 simultaneous requests, storm [peak, L rms, R rms] ",crowd)
	assert(crowd.x>.025 and crowd.x<1.)
	sound.reset()
	var sim=Sim.new()
	assert(sim.initialize(731,Config.definitions()))
	var step_sound:=false
	for tick in 50:
		sim.step_tick()
		var s:Dictionary=sim.read_snapshot()
		var before:=s.duplicate(true)
		sound.play_events(sim.read_events())
		sound.update(s,Vector3.ZERO,20.,.75,false,1,.05)
		assert(s==before)
		for info in sound._voices:
			if info.get("key","").begins_with("step_"): step_sound=true
		if tick%5==0: await process_frame
	assert(step_sound)
	for stream in sound.loops.values(): stream.stop()
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	sound.queue_free()
	await create_timer(.21).timeout
	print("PASS valley audio. 120 original clips, 6 surfaces, seven faders, directional hearth, real gait, pause, mute, alert duck, 100 requests.")
	quit()
