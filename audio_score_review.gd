extends SceneTree
## Dummy-driver QA only. Records the software mixer, never a microphone.
const Sound=preload("res://soundscape.gd")
var sound:=Sound.new()
var tap:=AudioEffectCapture.new()
var snap:={"minute":600,"tick":1,"people":[],"threats":0,"risk":{},"outcome":"playing"}

func _initialize():
	call_deferred("_run")

func _measure(seconds:float)->Vector3:
	tap.clear_buffer()
	# Dummy driver and the main thread advance independently. Count PCM
	# frames to sample the requested interval even in a slow or hidden window.
	var frames:=ceili(AudioServer.get_mix_rate()*seconds)
	var until:=Time.get_ticks_msec()+4000
	while tap.get_frames_available()<frames and Time.get_ticks_msec()<until:
		await process_frame
	assert(tap.get_frames_available()>=frames)
	var buf:=tap.get_buffer(frames)
	var peak:=0.
	var energy:=0.
	var stereo:=0.
	for frame in buf:
		peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
		energy+=frame.length_squared()
		stereo+=absf(frame.x-frame.y)
	return Vector3(peak,sqrt(energy/buf.size()*.5),stereo/buf.size())

func _step(count:int,paused:=false):
	for i in count:
		if not paused: snap.tick+=1
		var copy:=snap.duplicate(true)
		sound.update(snap,Vector3.ZERO,0.,0.,paused,0 if paused else 1,.05)
		assert(snap==copy)

func _run():
	assert(DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy")
	tap.buffer_length=.85
	AudioServer.add_bus_effect(0,tap)
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	sound.playback=true
	root.add_child(sound)
	await physics_frame
	var score:=sound.score
	var legacy:=sound._settings()
	legacy.levels.erase("music")
	legacy.levels.weather=.37
	assert(not sound._adopt_settings(legacy))
	assert(sound._adopt_settings(legacy,true))
	assert(sound.levels.weather==.37 and sound.levels.music==.42 and not legacy.levels.has("music"))
	assert(score.clips.size()==20)
	var hashes:={}
	for clip in score.clips.values():
		assert(clip.stereo and clip.mix_rate==22050 and clip.get_length()>.5)
		var data:PackedByteArray=clip.data
		assert(data.size()%4==0 and data.decode_s16(0)==0 and data.decode_s16(data.size()-2)==0)
		assert(not hashes.has(hash(data)))
		hashes[hash(data)]=true
	# Isolate the score. The world still advances through the public sound API.
	for bus in ["world","weather","people","machines","ui","alerts"]: sound.levels[bus]=0.
	assert(sound.levels.music==.42)
	assert(is_equal_approx(sound._console._sliders.music.value,42.))
	_step(1,true)
	assert(score._counter<0)
	_step(1)
	# Silence even the -80 dB floor of otherwise active ambient sources.
	for track in sound.loops.values(): track.stop()
	_step(17)
	assert(score._last_state=="day")
	var day:=await _measure(.41)
	print("Music only, day [peak, rms, stereo difference] ",day)
	assert(day.x>.002 and day.x<.3 and day.y>.0008 and day.z>.00005)
	var before:=score._seconds
	_step(6,true)
	assert(score._seconds==before)
	await _measure(.11)
	var still:=await _measure(.15)
	print("Paused mix [peak, rms, stereo difference] ",still)
	assert(still.x<.0002)
	# A one-shot UI tuning cue must work while the game clock is paused.
	sound.ui("radio")
	assert(not sound._radio.playing)
	sound.ui("journal")
	assert(not sound._paper.playing)
	sound.levels.ui=1.
	sound.ui("radio")
	_step(3,true)
	assert(sound._radio.playing and score._seconds==before)
	var radio:=await _measure(.26)
	assert(radio.x>.005 and radio.x<.25)
	sound.ui("journal")
	_step(1,true)
	assert(sound._paper.playing and score._seconds==before)
	sound.muted=true
	_step(1,true)
	sound.ui("radio")
	assert(not sound._radio.playing)
	sound.muted=false
	assert(not sound._paper.playing)
	_step(1)
	snap.minute=1350
	_step(90)
	assert(score._last_state=="night")
	assert(score._night>.95)
	snap.risk.warning=30
	_step(38)
	assert(score._last_state=="danger")
	snap.risk.warning=0
	snap.threats=18
	_step(35)
	assert(score._last_state=="danger")
	snap.threats=0
	snap.minute=630
	_step(210)
	assert(score._last_state=="day")
	sound._console._sliders.music.value=0.
	assert(sound._console._readings.music.text=="Aus")
	_step(1)
	assert(not score._enabled)
	for voice in score.players: assert(not voice.playing)
	await _measure(.17)
	var off:=await _measure(.14)
	print("Score fader at zero ",off)
	assert(off.x<.0002)
	sound._console._sliders.music.value=100.
	_step(20)
	var full:=await _measure(.38)
	print("Music alone at full fader ",full," / radio while world paused ",radio)
	assert(full.x>.005 and full.x<.5 and full.y>.001)
	sound._console._reset()
	assert(sound.levels.music==.42)
	snap.outcome="won"
	_step(18)
	assert(score._finished)
	var tail:=score._counter
	_step(100)
	assert(score._counter==tail)
	sound.reset()
	snap.outcome="playing"
	_step(1)
	assert(not score._finished and score._counter==0)
	sound.reset()
	for track in sound.loops.values(): track.stop()
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	sound.queue_free()
	await create_timer(.28).timeout
	print("PASS adaptive score, 19 stereo instruments, radio, silent fader, mute, pause, alarm, recovery and ending.")
	quit()
