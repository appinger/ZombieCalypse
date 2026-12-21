extends SceneTree
## Exercise the software mixer without sending audio to the user's speakers.
const Sound=preload("res://soundscape.gd")
var sound:=Sound.new()
var tap:=AudioEffectCapture.new()
var failures:=0
var checks:=0
var s:={"tick":0,"minute":600,"people":[],"risk":{},"threats":0,"outcome":"playing"}

func _init(): run.call_deferred()

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		printerr("FAIL ",what)
		failures+=1

func play(frames:int,paused:=false):
	for i in frames:
		if not paused: s.tick+=1
		sound.update(s,Vector3.ZERO,0.,0.,paused,1,.05)

func meter()->Vector3:
	# Wait for the dummy driver to retire previously mixed buffers. Its
	# thread does not necessarily advance at the same rate as SceneTree.
	tap.clear_buffer()
	var n:=ceili(AudioServer.get_mix_rate()*.4)
	var drain:=ceili(AudioServer.get_mix_rate()*.23)
	var deadline:=Time.get_ticks_msec()+4000
	while tap.get_frames_available()<drain+n and Time.get_ticks_msec()<deadline: await process_frame
	check(tap.get_frames_available()>=drain+n,"mixer frames")
	if tap.get_frames_available()<drain+n: return Vector3.ZERO
	tap.get_buffer(drain)
	var energy:=0.
	var stereo:=0.
	var peak:=0.
	for frame in tap.get_buffer(n):
		energy+=frame.length_squared()
		stereo+=absf(frame.x-frame.y)
		peak=maxf(peak,maxf(absf(frame.x),absf(frame.y)))
	return Vector3(peak,sqrt(.5*energy/n),stereo/n)

func run():
	assert(AudioServer.get_driver_name()=="Dummy" and DisplayServer.get_name()=="headless")
	tap.buffer_length=1.
	AudioServer.add_bus_effect(0,tap)
	root.add_child(Camera3D.new())
	sound.score.album=true
	sound.playback=true
	root.add_child(sound)
	await physics_frame
	var player:=sound.score.airwaves
	check(player.tracks.size()==5 and player.decks.size()==2,"playlist")
	var profile:=sound._settings()
	profile.erase("song")
	check(sound._adopt_settings(profile) and player.choice==-1,"existing audio preferences")
	profile.song=6
	check(not sound._adopt_settings(profile),"invalid track")
	for key in sound.levels:
		if key!="music": sound.levels[key]=0.
	play(1)
	for loop in sound.loops.values(): loop.stop()
	for i in 5:
		sound._console._songs.item_selected.emit(i+1)
		play(75)
		check(player.current==i and player.tracks[i].get_length()>60.,"song "+str(i))
		check(player.decks[1-player.active].playing==false,"fade complete")
		var stats:=await meter()
		print(player.TITLES[i]," peak / RMS / stereo ",stats)
		check(stats.x<.4 and stats.y>.00045 and stats.z>.00005,"stereo signal")
	check(sound._settings().song==4,"choice saved")
	play(1,true)
	var before:float=player.age
	play(8,true)
	var silence:=await meter()
	print("Paused ",silence)
	check(player.age==before and silence.x<.0002,"pause")
	sound._console._songs.item_selected.emit(0)
	play(90)
	check(player.current in [0,1],"return to day")
	var day:=player.current
	player.age=player.tracks[day].get_length()-2.
	play(28)
	check(player.current!=day and player.decks.all(func(d): return d.playing),"both decks during transition")
	s.minute=1300
	play(120)
	check(player.current==3,"night")
	s.risk.warning=30
	play(30)
	check(player.current==4,"danger")
	s.risk.warning=0
	s.minute=600
	play(180)
	check(player.current in [0,1],"stand down")
	sound._console._songs.item_selected.emit(6)
	play(80)
	check(player.current==player.LIVE and sound.score._counter>=0 and player.decks.all(func(d): return not d.playing),"chamber score")
	sound._console._songs.item_selected.emit(1)
	play(80)
	check(player.current==0 and sound.score.players.all(func(v): return not v.playing),"back to recordings")
	sound._console._sliders.music.value=0.
	play(1)
	var quiet:=await meter()
	print("Music off ",quiet," playing ",player.decks[0].playing," / ",player.decks[1].playing)
	check(quiet.x<.0002 and not player.decks[0].playing and not player.decks[1].playing,"zero")
	sound._console._sliders.music.value=100.
	play(10)
	s.outcome="won"
	play(10)
	check(player.current==-1 and sound.score._finished,"ending")
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	await sound.shutdown()
	print("AIRWAVES ",checks," checks, ",failures," failed")
	quit(1 if failures else 0)
