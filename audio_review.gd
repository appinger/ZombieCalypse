extends SceneTree
# Test only the game's own mix in the headless driver.
func _initialize():
	_run.call_deferred()

func _run():
	assert(DisplayServer.get_name()=="headless")
	var capture:=AudioEffectCapture.new()
	capture.buffer_length=.7
	AudioServer.add_bus_effect(0,capture)
	root.audio_listener_enable_3d=true
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	var sound=preload("res://soundscape.gd").new()
	sound.playback=true
	root.add_child(sound)
	assert(sound.bank.size()==21)
	for key in sound.bank:
		var clip:AudioStreamWAV=sound.bank[key]
		assert(clip.mix_rate==22050 and not clip.stereo and clip.get_length()>.45)
		var peak:=0
		for i in range(0,clip.data.size(),200): peak=maxi(peak,absi(clip.data.decode_s16(i)))
		assert(peak>1100)
	await process_frame
	await physics_frame
	capture.clear_buffer()
	var snapshot:={"tick":10,"people":[]}
	sound.update(snapshot,Vector3.ZERO,0.,.4,false)
	sound.play_events([{"type":"bow","pos":Vector2(6,-3),"tick":10},{"type":"alarm","pos":Vector2.ZERO,"tick":10}])
	assert(sound.spatial[0].playing and sound.chime.playing)
	await create_timer(.38).timeout
	var buf:=capture.get_buffer(capture.get_frames_available())
	var highest:=0.
	var stereo:=0.
	for frame in buf:
		highest=maxf(highest,maxf(absf(frame.x),absf(frame.y)))
		stereo=maxf(stereo,absf(frame.x-frame.y))
	print("Game mixer frames ",buf.size()," peak ",highest," channel delta ",stereo)
	assert(highest>.001 and highest<1. and stereo>.00001)
	sound.reset()
	sound.muted=true
	sound.update(snapshot,Vector3.ZERO,0.,1.,false)
	assert(sound.loops.fire.stream_paused)
	for stream in sound.loops.values(): stream.stop()
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	sound.queue_free()
	await create_timer(.32).timeout
	print("PASS original clips, 3D positioning, signal, ambience and mute")
	quit()
