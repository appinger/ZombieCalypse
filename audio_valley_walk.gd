extends SceneTree
## The 45-second listening route in the backlog. A synthetic event trace, mixed
## by the real scene audio graph, with no microphone, screen or save accesses.
## Run with --headless --script audio_valley_walk.gd. Pass -- --render-wav
## only in a separate QA profile to keep a stereo reference for blind testing.
var _sound=preload("res://soundscape.gd").new()
var _speed:=4 if "--speed=4" in OS.get_cmdline_user_args() else 1
var _tap:=AudioEffectCapture.new()
var _person:={"id":6,"pos":Vector2(7,3),"walking":true,"amount":0,"state":"go","role":"guard","guard":{}}
var _state:={"tick":0,"minute":1170,"people":[],
	"buildings":[{"kind":"tent","id":0,"pos":Vector2.ZERO,"ready":true,"w":6,"d":6}],
	"barriers":[{"kind":"gate","pos":Vector2i(-4,-6)}],
	"caches":[{"kind":"truck","pos":Vector2(0,-17)}],
	"zombies":[]}

func _initialize():
	call_deferred("_mix")

func _mix():
	assert(DisplayServer.get_name()=="headless" and AudioServer.get_driver_name()=="Dummy")
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	_tap.buffer_length=.85
	AudioServer.add_bus_effect(0,_tap)
	_sound.playback=true
	root.add_child(_sound)
	_state.people=[_person]
	await physics_frame
	_tap.clear_buffer()
	var sample_rate:=roundi(AudioServer.get_mix_rate())
	var pcm:=PackedVector2Array()
	var last:=-1
	var length:=45*sample_rate
	while pcm.size()<length:
		var tick:=mini(899,pcm.size()*20/sample_rate)
		while last<tick:
			last+=1
			_step(last)
		await process_frame
		var amount:=mini(length-pcm.size(),_tap.get_frames_available())
		if amount>0: pcm.append_array(_tap.get_buffer(amount))
	assert(_tap.get_discarded_frames()==0)
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	await _sound.shutdown()
	_sound.queue_free()
	await create_timer(.28).timeout
	var cuts:=[0,8,16,26,36,45]
	for i in 5:
		var peak:=0.
		var rms:=0.
		var diff:=0.
		for frame in range(cuts[i]*sample_rate,cuts[i+1]*sample_rate):
			var x:=pcm[frame]
			peak=maxf(peak,maxf(absf(x.x),absf(x.y)))
			rms+=x.length_squared()
			diff+=absf(x.x-x.y)
		rms=sqrt(rms/((cuts[i+1]-cuts[i])*sample_rate*2))
		print("Segment %d, peak %.4f, rms %.4f"%[i+1,peak,rms])
		assert(peak>.005 and peak<1. and rms>.001 and diff>1.)
	if OS.get_cmdline_user_args().has("--render-wav"):
		var bytes:=PackedByteArray()
		bytes.resize(length*4)
		for j in length:
			bytes.encode_s16(j*4,roundi(clampf(pcm[j].x,-1.,1.)*32767.))
			bytes.encode_s16(j*4+2,roundi(clampf(pcm[j].y,-1.,1.)*32767.))
		var stream:=AudioStreamWAV.new()
		stream.format=AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate=sample_rate
		stream.stereo=true
		stream.data=bytes
		assert(stream.save_to_wav("user://v4-audio-walk.wav")==OK)
	print("PASS five-part 45 s valley mixer route, ",length," stereo frames, speed ",_speed)
	quit()

func _step(tick:int):
	var at:=tick*.05
	# Keep the listener's route and the sample count comparable at both speeds.
	_state.tick=tick*_speed
	var p:Vector2
	var focus:Vector2
	var yaw:=0.
	var wet:=smoothstep(12.,20.,at)*(1.-smoothstep(34.,40.,at))*.75
	if at<8.:
		p=Vector2(7.-at*1.41,3.2)
		focus=Vector2(3.9,3.2).lerp(Vector2(-4.,2.),smoothstep(5.,8.,at))
	elif at<16.:
		p=Vector2(-4.,lerpf(3.,-12.,(at-8.)/8.))
		focus=p+Vector2(.92,.9)
	elif at<26.:
		p=Vector2(-4.,-12.).lerp(Vector2(-1.,-21.7),minf(1.,(at-16.)/6.))
		p.x-=maxf(0.,at-22.)*.53
		focus=p+Vector2(.3,1.08)
		yaw=sin((at-16.)*.62)*54.
	elif at<36.:
		p=Vector2(-3.,lerpf(-21.7,-24.,smoothstep(26.,28.,at)))
		focus=p+Vector2(.4,-.54)
		_person.guard.search=1 if at>=29. and at<32. else 0
	else:
		p=Vector2(-3.,lerpf(-24.,-13.,(at-36.)/9.))
		focus=p.lerp(Vector2(3.6,2.4),smoothstep(38.,43.,at))
		_state.zombies=[{"pos":Vector2(-7,-12),"kind":"walker","hp":3}]
	_person.pos=p
	_person.walking=at<28. or at>=36.
	_person.amount=1 if at>=32. else 0
	_sound.update(_state,Vector3(focus.x,.4,focus.y),yaw,wet,false,_speed,.05)
	match tick:
		32: _sound._spatial("linen",Vector2(-1.,1.4),"world",-22.)
		55: _sound._spatial("dish",Vector2(.4,2.),"people",-25.)
		242: _sound.play_events([{"type":"gate","pos":Vector2(-4.,-6.),"tick":_state.tick}])
		398: _sound._spatial("roof_0",Vector2(0,-17),"weather",-18.)
		470: _sound._spatial("sign",Vector2(0.,-24.),"world",-22.)
		565: _sound._spatial("floor",Vector2(-3.,-24.1),"world",-21.)
		640: _sound.play_events([{"type":"loot","pos":p,"tick":_state.tick}])
		772: _sound._spatial("twig",Vector2(-7.,-12.),"world",-17.)
		822: _sound.play_events([{"type":"alarm","pos":Vector2.ZERO,"tick":_state.tick}])
