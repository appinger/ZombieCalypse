extends Node3D
## Presentation only. Original V3 cues plus the valley Foley atlas. The audio
## clock never drives gameplay. Every event retains its tick and world position.
signal mute_changed

const FX=["alarm","axe","bolt","bow","breach","build","care","craft","fall","finish",
	"fire","growl","hurt","loot","loss","pulse","rain","splash","step","thud","wind"]
const Atlas=preload("res://audio/valley_atlas.gd")
const Terrain=preload("res://audio_terrain.gd")
const VOICES:=22
const LOOPS:=["wind","rain","fire","needles","creek","drizzle","crickets","hollow","motor"]
const SCALES:=[1.,.946,.994,1.037,.96,1.044,1.053,.998,.98,1.025]
const SPATIAL_LOOPS:=["fire","creek","motor"]
const UI_KEYS:=["select","plan","deny","order"]
const PREFERENCES:="user://audio-v5.cfg"
const PREVIOUS_PREFERENCES:="user://audio-v4.cfg"
const Score=preload("res://audio_score.gd")
var score:=Score.new()
var flyby:AudioStreamPlayer3D
var bank:={}
var valley:={}
var spatial:Array[AudioStreamPlayer3D]=[]
var loops:={}
var listener:=AudioListener3D.new()
var chime:=AudioStreamPlayer.new()
var _notice:=AudioStreamPlayer.new()
var _click:=AudioStreamPlayer.new()
var _radio:=AudioStreamPlayer.new()
var _paper:=AudioStreamPlayer.new()
var _last_book_ms:=-1000
var _console:=preload("res://audio_console.gd").new()
var terrain:=Terrain.new()
const DEFAULT_LEVELS:={"world":1.,"weather":1.,"people":1.,"machines":1.,"ui":1.,"alerts":1.,"music":Score.DEFAULT_LEVEL}
var levels:=DEFAULT_LEVELS.duplicate()
var muted:=false:
	set(value):
		if muted==value: return
		muted=value
		mute_changed.emit()
var night_mode:=false
var playback:=DisplayServer.get_name()!="headless" and AudioServer.get_driver_name()!="Dummy"
var last:={}
var _ear:=Vector2.ZERO
var _voices:=[]
var _stride:={}
var _variants:={}
var _recent:={}
var _timers:={}
var _mix_target:={}
var _last_tick:=-1
var _last_click_ms:=-1000
var _last_click:=""
var _notice_gain:=-21.
var _dark:=false
var _indoor:=false
var _frozen:=false
var _started:=false
var _resume_cues:=[]
var _rain:=0.
var _speed:=1
var _duck:=0.
var _scene_tick:=-1
var _last_center:=Vector2.INF
var _night_weight:=0.
var _village:=0.
var _random:=RandomNumberGenerator.new()
var _persist:=false
var _previous:={}
var _closing:=false

func _clip(key:String)->AudioStreamWAV:
	return valley.get(key,bank.get(key))

func _load_wav(file:String)->AudioStreamWAV:
	if FileAccess.file_exists(file):
		return AudioStreamWAV.load_from_buffer(FileAccess.get_file_as_bytes(file))
	return load(file)

func _load_bank():
	for key in FX:
		bank[key]=_load_wav("res://audio/"+str(key)+".wav")
	var atlas:=_load_wav("res://audio/valley.wav")
	assert(atlas.format==AudioStreamWAV.FORMAT_16_BITS and not atlas.stereo and atlas.mix_rate==Atlas.RATE)
	var pcm:=atlas.data
	for key in Atlas.REGIONS:
		var region:Vector2i=Atlas.REGIONS[key]
		var clip:=AudioStreamWAV.new()
		clip.mix_rate=Atlas.RATE
		clip.format=AudioStreamWAV.FORMAT_16_BITS
		clip.data=pcm.slice(region.x,region.y)
		valley[key]=clip

func _spatial_player()->AudioStreamPlayer3D:
	var player:=AudioStreamPlayer3D.new()
	player.unit_size=5.5
	player.max_distance=42.
	player.max_db=-10.
	player.attenuation_filter_cutoff_hz=7900.
	player.attenuation_filter_db=-8.
	add_child(player)
	return player

func _ready():
	_load_bank()
	add_child(score)
	score.setup(_load_wav("res://audio/score.wav"))
	if score.album:
		flyby=_spatial_player()
		flyby.stream=_clip("motor")
		flyby.unit_size=8.
	_random.seed=510149
	get_viewport().audio_listener_enable_3d=true
	add_child(listener)
	listener.make_current()
	for track in [chime,_notice,_click,_radio,_paper]:
		add_child(track)
		track.volume_db=-20.
	_radio.stream=score.clips.radio
	_paper.stream=_clip("pages")
	for i in VOICES:
		spatial.append(_spatial_player())
		_voices.append({})
	for key in LOOPS:
		var clip:=_clip(key)
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_begin=0
		clip.loop_end=roundi(clip.get_length()*clip.mix_rate)
		var loop
		if key in SPATIAL_LOOPS:
			loop=_spatial_player()
			loop.unit_size=4.5
		else:
			loop=AudioStreamPlayer.new()
			add_child(loop)
		loop.stream=clip
		loop.volume_db=-80.
		loops[key]=loop
		_mix_target[key]=-80.
	loops.fire.position=_where(terrain.hearth,.48)
	add_child(_console)
	_console.setup(self)

func _settings()->Dictionary:
	var result:={"levels":levels.duplicate(),"muted":muted,"quiet":night_mode}
	if score.album: result.song=score.airwaves.choice
	return result

func reset_preferences():
	_adopt_settings({"levels":DEFAULT_LEVELS,"muted":false,"quiet":false})
	save_preferences()

func _adopt_settings(values:Dictionary,legacy:=false)->bool:
	# Validate everything first. Corrupt or incomplete settings are ignored.
	if not values.get("muted") is bool or not values.get("quiet") is bool: return false
	if not values.get("levels") is Dictionary: return false
	if legacy:
		values=values.duplicate(true)
		values.levels.music=Score.DEFAULT_LEVEL
	for bus in levels:
		var gain=values.levels.get(bus)
		if not (gain is float or gain is int) or not is_finite(gain) or gain<0 or gain>1: return false
	var song=values.get("song",-1)
	if not song is int or song< -1 or song>=score.airwaves.TITLES.size(): return false
	score.airwaves.choice=song
	for bus in levels: levels[bus]=float(values.levels[bus])
	night_mode=values.quiet
	muted=values.muted
	_console.sync_levels()
	reset()
	return true

func read_preferences():
	if not playback or DisplayServer.get_name()=="headless": return
	_persist=true
	var cfg:=ConfigFile.new()
	var path:=PREFERENCES if FileAccess.file_exists(PREFERENCES) else PREVIOUS_PREFERENCES
	if FileAccess.file_exists(path) and cfg.load(path)==OK:
		var profile=cfg.get_value("audio","mix",{})
		if profile is Dictionary: _adopt_settings(profile,path==PREVIOUS_PREFERENCES)
	_previous=_settings()

func save_preferences():
	if not _persist or not playback or DisplayServer.get_name()=="headless": return
	var values:=_settings()
	if _previous==values: return
	var cfg:=ConfigFile.new()
	cfg.set_value("audio","mix",values)
	if cfg.save(PREFERENCES)==OK: _previous=values
	else: push_warning("Klangmischung konnte nicht gespeichert werden.")

func _stop_players():
	if _closing: return
	_closing=true
	save_preferences()
	playback=false
	reset()
	for loop in loops.values(): loop.stop()

func shutdown():
	# stop() queues releases on Godot's audio thread. Keep the scene tree
	# running briefly so the mixer can retire even paused and deferred 3D
	# streams before the application shuts down the audio driver.
	var drain:=playback and _started and is_inside_tree()
	_stop_players()
	if drain: await get_tree().create_timer(.25,true,false,true).timeout

func _exit_tree():
	_stop_players()

func toggle_panel():
	_console.visible=not _console.visible
	if _console.visible:
		_console.refresh()
		ui("select")

func close_panel()->bool:
	if not _console.visible: return false
	_console.hide()
	return true

func blocks_world_at(_point:Vector2)->bool:
	return _console.visible

func reset():
	score.stop()
	if flyby: flyby.stop()
	last.clear()
	_stride.clear()
	_variants.clear()
	_recent.clear()
	_timers.clear()
	_resume_cues.clear()
	_last_tick=-1
	_scene_tick=-1
	terrain.last_tick=-1
	terrain.foe_sources.clear()
	_duck=0.
	_last_click_ms=-1000
	_last_click=""
	_random.seed=510149
	_last_book_ms=-1000
	for channel in [chime,_notice,_click,_radio,_paper]: channel.stop()
	for i in spatial.size():
		spatial[i].stop()
		_voices[i]={}
	for loop in loops.values(): loop.stream_paused=muted or _frozen

func _where(p:Vector2,height:=.9)->Vector3:
	return Vector3(p.x,height,p.y)

func fly_over(plane:Node3D):
	if not flyby: return
	if not plane.visible or _frozen or muted or not playback or levels.machines<=0.:
		if flyby.playing: flyby.stop()
		return
	flyby.global_position=plane.global_position
	var x:=plane.position.x
	flyby.pitch_scale=lerpf(1.02,1.34,smoothstep(-9.,9.,x))
	flyby.volume_db=_db("machines",-14.)+linear_to_db(maxf(.0001,1.-smoothstep(14.,26.,absf(x))))
	if not flyby.playing: flyby.play()

func _db(bus:String,level:float)->float:
	var gain:float=levels[bus]
	if muted or gain<=0.: return -80.
	if bus not in ["alerts","ui"]:
		level-=4.*smoothstep(0.,.54,_duck)
	if night_mode:
		level-=clampf((level+31.)*.4,-1.,6.)
	return clampf(level+linear_to_db(gain),-80.,-9.)

func _variant(family:String,count:int)->String:
	var previous:int=_variants.get(family,-1)
	var next:=_random.randi_range(0,count-2) if previous>=0 else _random.randi_range(0,count-1)
	if previous>=0 and next>=previous: next+=1
	_variants[family]=next
	return family+"_"+str(next)

func _signal_sound(player:AudioStreamPlayer,key:String,bus:String,gain:float):
	if not playback or muted or _frozen or levels[bus]<=0.: return
	if player==_notice: _notice_gain=gain
	player.stream=_clip(key)
	player.volume_db=_db(bus,gain)
	player.play()

func ui(key:String):
	# Opening the radio pauses the world. Its short tuning cue belongs to
	# the menu, so it remains audible independently of the gameplay pause.
	if key=="radio" and playback and not muted and levels.ui>0.:
		if _radio.playing: return
		_radio.volume_db=_db("ui",-27.)
		_radio.play()
	elif key=="journal" and playback and not muted and levels.ui>0.:
		var now:=Time.get_ticks_msec()
		if _paper.playing or now-_last_book_ms<700: return
		_last_book_ms=now
		_paper.volume_db=_db("ui",-26.)
		_paper.play()
	elif key in UI_KEYS and playback and not muted and levels.ui>0. and not _frozen:
		var now:=Time.get_ticks_msec()
		if now-_last_click_ms<(440 if key==_last_click else 240): return
		_last_click_ms=now
		_last_click=key
		_signal_sound(_click,key,"ui",-34.)

func _slot(priority:int)->int:
	var spare:=-1
	var lowest:=priority
	for i in spatial.size():
		if not spatial[i].playing: return i
		if _voices[i].get("priority",3)<lowest:
			lowest=_voices[i].priority
			spare=i
	return spare

func _spatial(key:String,p:Vector2,bus:String,gain:float,priority:=1,height:=.9):
	if not playback or muted or _frozen or levels[bus]<=0. or _ear.distance_squared_to(p)>1764.: return
	var id:=_slot(priority)
	if id<0: return
	var voice:=spatial[id]
	var hidden:=terrain.occluded(p,_ear)
	voice.stop()
	voice.position=_where(p,height)
	voice.stream=_clip(key)
	voice.pitch_scale=_random.randf_range(.968,1.038)
	voice.attenuation_filter_cutoff_hz=1480. if hidden else 7900.
	voice.attenuation_filter_db=-25. if hidden else -8.
	if hidden: gain-=7.
	# Time compression should not turn footsteps, work and distant crowds
	# into a louder foreground. Leave alerts and directed actions untouched.
	if priority==0 or bus=="machines" or key.begins_with("walker_") or key.begins_with("runner_") or key.begins_with("brute_"):
		gain-=5. if _speed==4 else (2. if _speed==2 else 0.)
	_voices[id]={"priority":priority,"gain":gain,"bus":bus,"key":key}
	voice.volume_db=_db(bus,gain)
	voice.play()

func _unique(key:String,p:Vector2,tick:int,interval:int)->bool:
	# Two simultaneous sounds at separate sources retain their positions.
	var source:=Vector3i(roundi(p.x*2.),roundi(p.y*2.),key.hash())
	if tick-int(last.get(source,-10000))<interval*_speed: return false
	last[source]=tick
	return true

func _admit(group:String,p:Vector2,tick:int,interval:int,limit:=1)->bool:
	# Same-source filtering alone misses a moving worker or a large crowd.
	# Bound each family across all positions, retaining separated sources.
	if _ear.distance_squared_to(p)>1764.: return false
	var window:int=interval*_speed
	if _speed==4: window+=interval*2
	var heard:Array=_recent.get(group,[])
	while not heard.is_empty() and tick-heard.front().tick>=window:
		heard.pop_front()
	if heard.size()>=limit: return false
	for recent in heard:
		if p.distance_squared_to(recent.pos)<16.: return false
	heard.append({"pos":p,"tick":tick})
	_recent[group]=heard
	return true

func play_events(events:Array):
	if muted or not playback: return
	if _frozen:
		# The first resumed simulation step can precede this frame's mix.
		# Retain its cues, but never start a voice while paused.
		for event in events:
			if int(event.tick)>=_last_tick and _resume_cues.size()<128: _resume_cues.append(event)
		return
	for event in events:
		var key:String=event.type
		var point:=Vector2(event.get("pos",Vector2.ZERO))
		var tick:=int(event.tick)
		var cooldown:=9 if key in ["growl","gate"] else 3
		if key in ["craft","axe","build"]: cooldown=28
		if not _unique(key,point,tick,cooldown): continue
		match key:
			"axe","build","craft":
				if not _admit("work",point,tick,34,2): continue
			"growl":
				if not _admit("voices",point,tick,30,2): continue
			"bow","bolt","pulse","fall","thud":
				if not _admit("impact",point,tick,7,3): continue
			"breach","hurt":
				if not _admit(key,point,tick,13,2): continue
			"splash","step":
				if not _admit("steps",point,tick,11): continue
		match key:
			"alarm","loss":
				if key=="alarm" and not _unique("bell",Vector2.ZERO,tick,24): continue
				if levels.alerts>0.: _duck=.8
				if key=="alarm": score.alert()
				_signal_sound(chime,"bell" if key=="alarm" else "loss","alerts",-14.)
			"loot":
				_spatial("pages" if terrain.indoors(point) else "latch",point,"world",-17.,2)
				_signal_sound(_notice,"find","ui",-22.)
			"research","discovery":
				_spatial("pages",point,"world",-19.)
				_signal_sound(_notice,"discovery","ui",-20.)
			"finish","care","upgrade","lamp":
				_signal_sound(_notice,"spark" if key in ["upgrade","lamp"] else key,"ui",-21.)
			"axe": _spatial(_variant("split",5),point+Vector2(-1.63,1.72),"machines",-27.)
			"build": _spatial(_variant("hammer",5),point,"machines",-27.)
			"craft": _spatial("craft",point,"machines",-32.)
			"gate": _spatial("latch",point,"machines",-24.)
			"growl": _spatial(_variant(terrain.voice_at(point),3),point,"people",-20.,2,1.35)
			"breach": _spatial(key,point,"alerts",-16.,3)
			"hurt": _spatial(key,point,"people",-18.,3)
			"bow","bolt","pulse","fall","thud": _spatial(key,point,"people",-20.,2,1.25)
			"splash","step": _spatial(key,point,"people",-32.,0)
			_: pass

func _heel(p:Dictionary,dt:int)->bool:
	# Same gait and half-turn heel contacts as people.gd, even at changing loads.
	var i:int=p.id
	var pos:=Vector2(p.pos)
	var sample:Dictionary=_stride.get(i,{"pos":pos,"phase":i*1.86})
	var distance:=pos.distance_to(sample.pos)
	sample.pos=pos
	_stride[i]=sample
	if not p.walking or dt<=0 or distance>float(dt)*.4 or distance<.0001: return false
	var phase:float=sample.phase
	var cycle:float=(1.208+.044*sin(i*2.27))*SCALES[i%SCALES.size()]
	sample.phase=phase+distance*TAU/cycle
	return floori((phase-PI*.5)/PI)!=floori((sample.phase-PI*.5)/PI)

func _people(s:Dictionary,dt:int):
	var candidates:=[]
	for p in s.get("people",[]):
		var pos:=Vector2(p.pos)
		var d2:=_ear.distance_squared_to(pos)
		if _heel(p,dt) and d2<84.:
			candidates.append({"pos":pos,"d2":d2,"loaded":p.get("amount",0)>0})
		if d2>130.: continue
		var state:String=p.get("state","")
		var role:String=p.get("role","")
		var active:bool=state=="build" or (state=="harvest" and p.task=="wood") or (state=="post" and role=="smith")
		if active and (int(s.tick)+p.id*9)%25<dt and _unique("tools",pos,s.tick,46) and _admit("work",pos,s.tick,34,2):
			var family:="hammer" if state=="build" or role=="smith" else "saw"
			_spatial(_variant(family,5),pos,"machines",-32.,0)
		if p.get("guard",{}).get("search",0)>0 and _unique("rummage",pos,s.tick,40):
			_spatial("floor" if terrain.indoors(pos) else "linen",pos,"world",-21.)
	candidates.sort_custom(func(a,b): return a.d2<b.d2)
	for near in candidates:
		var position2:Vector2=near.pos
		if not _unique("step",position2,s.tick,4): continue
		if not _admit("steps",position2,s.tick,11): break
		var ground:=terrain.surface(position2,_rain)
		var family:="step_%s_%d"%[ground,1 if near.loaded else 0]
		_spatial(_variant(family,4),position2,"people",-32.,0,.18)
		break

func _due(key:String,tick:int,lo:int,hi:int)->bool:
	if not _timers.has(key):
		_timers[key]=tick+_random.randi_range(1,hi)
		return false
	if tick<_timers[key]: return false
	_timers[key]=tick+_random.randi_range(lo,hi)*_speed
	return true

func _details(tick:int):
	if _ear.distance_squared_to(terrain.hearth)<170.:
		if _due("ember",tick,26,117):
			_spatial("ember",terrain.hearth,"world",-23.,0,.48)
		if _due("linen",tick,111,308):
			_spatial("linen",Vector2(-1.4,1.3),"world",-29.,0,1.75)
		if not _dark and _due("dish",tick,201,620):
			_spatial("dish",Vector2(.6,2.),"people",-32.,0)
	if _village>.06 and _due("sign",tick,104,326):
		_spatial("sign",terrain.signpost,"world",-25.,0,2.1)
	if _indoor and _due("floor",tick,83,195):
		_spatial("floor",_ear+Vector2(-1.,.4),"world",-24.,0)
	if _rain>.13 and terrain.nearest_roof.is_finite() and _due("roof",tick,12,54):
		_spatial(_variant("roof",3),terrain.nearest_roof,"weather",-22.+linear_to_db(_rain),0,1.65)
	if _village<.2 and not _dark and _rain<.29 and _due("finch",tick,216,570):
		var offset:=Vector2.RIGHT.rotated(_random.randf_range(-PI,PI))*_random.randf_range(7.,11.)
		_spatial("finch",_ear+offset,"world",-26.,0,2.)
	if terrain.threat>.22 and _due("twig",tick,73,170) and not terrain.foe_sources.is_empty():
		var foe:Dictionary=terrain.foe_sources[_random.randi_range(0,terrain.foe_sources.size()-1)]
		_spatial("twig",foe.pos,"world",-20.,0,.27)

func _environment(s:Dictionary):
	var minute:=int(s.get("minute",720))
	_night_weight=1.-smoothstep(300.,430.,minute) if minute<720 else smoothstep(1110.,1240.,minute)
	var now_dark:=_night_weight>.55
	if _last_tick>=0 and _dark!=now_dark and terrain.cabin.is_finite():
		_spatial("shutter",terrain.cabin,"world",-22.,0,1.4)
	_dark=now_dark
	_indoor=terrain.indoors(_ear)
	_village=terrain.village_weight(_ear)
	var damp:=-11. if _indoor else 0.
	var wet_gain:=linear_to_db(maxf(.0001,_rain))
	var wind_edge:=smoothstep(8.,27.,maxf(absf(_ear.x-8.),absf(_ear.y)))
	var ridge:=terrain.ridge_weight(_ear)
	var asphalt:=terrain.asphalt_weight(_ear)
	# Multiple periods avoid resetting the weather on a six-second cycle.
	var swell:=sin(float(s.tick)*.018)*1.45+sin(float(s.tick)*.0401)*.92
	_mix_target.wind=-34.+wind_edge*3.+ridge*2.+_rain*2.+damp+swell
	_mix_target.rain=-26.+wet_gain+damp+swell*.45
	_mix_target.drizzle=-32.+wet_gain+damp-swell+asphalt*5.-ridge*3.
	_mix_target.needles=-37.+wind_edge*3.+ridge*7.-asphalt*4.-_village*5.+damp-swell*.74
	_mix_target.crickets=-34.+linear_to_db(maxf(.0001,_night_weight))-_rain*13.-_village*12.+damp
	_mix_target.hollow=-29.+linear_to_db(maxf(.0001,maxf(_village,terrain.threat)))
	loops.fire.position=_where(terrain.hearth,.48)
	var blocked:=terrain.occluded(terrain.hearth,_ear)
	loops.fire.attenuation_filter_cutoff_hz=1350. if blocked else 8000.
	loops.fire.attenuation_filter_db=-24. if blocked else -7.
	_mix_target.fire=-23.-(8. if blocked else 0.)-maxf(0.,_ear.distance_to(terrain.hearth)-6.)*1.58
	loops.creek.position=Vector3(-17.2,.03,_ear.y)
	_mix_target.creek=-22.+damp-maxf(0.,_ear.x+12.)*1.47
	if terrain.motor.is_finite():
		loops.motor.position=_where(terrain.motor,.78)
		_mix_target.motor=-27. if not terrain.occluded(terrain.motor,_ear) else -34.
	else: _mix_target.motor=-80.

func _mix(delta:float):
	var blend:=1.-exp(-maxf(delta,.00001)*8.)
	for key in LOOPS:
		var channel:String="weather" if key in ["wind","rain","drizzle","needles"] else ("machines" if key=="motor" else "world")
		var target:=_db(channel,_mix_target[key])
		var loop=loops[key]
		loop.volume_db=lerpf(loop.volume_db,target,blend) if levels[channel]>0. else -80.
	for i in spatial.size():
		if not spatial[i].playing: continue
		var slot:Dictionary=_voices[i]
		if not slot.is_empty(): spatial[i].volume_db=_db(slot.bus,slot.gain)
	if chime.playing: chime.volume_db=_db("alerts",-14.)
	if _notice.playing: _notice.volume_db=_db("ui",_notice_gain)
	if _click.playing: _click.volume_db=_db("ui",-34.)

func _confirm_pause():
	# AudioStreamPlayer3D starts on a physics frame, even when the pause
	# arrived during the preceding draw. Catch that one pending start.
	await get_tree().physics_frame
	await get_tree().process_frame
	if _frozen:
		for key in SPATIAL_LOOPS: loops[key].stream_paused=true

func update(s:Dictionary,focus:Vector3,yaw:float,rain:float,freeze:bool,speed:=1,delta:=.05):
	if _closing: return
	listener.position=focus+Vector3.UP*2.
	listener.rotation.y=deg_to_rad(yaw)
	_ear=Vector2(focus.x,focus.z)
	_speed=clampi(speed,1,4)
	var silent:=muted or freeze
	if _radio.playing:
		if muted or levels.ui<=0.: _radio.stop()
		else: _radio.volume_db=_db("ui",-27.)
	if _paper.playing:
		if muted or levels.ui<=0.: _paper.stop()
		else: _paper.volume_db=_db("ui",-26.)
	if _console.visible: _console.refresh()
	if silent!=_frozen:
		_frozen=silent
		score.pause(silent)
		if silent and flyby: flyby.stop()
		# 3D play() is deferred to the next physics step. A concurrent pause
		# cannot suspend a pending voice, so cancel transient cues outright.
		for voice in spatial:
			if silent: voice.stop()
			else: voice.stream_paused=false
		for channel in [chime,_notice,_click]: channel.stream_paused=silent
		for loop in loops.values():
			if silent: loop.volume_db=-80.
			loop.stream_paused=silent
		if silent and _started: _confirm_pause()
	if silent or not playback: return
	if not _started:
		for loop in loops.values(): loop.play()
		_started=true
	if s.tick<_last_tick: reset()
	var changed:bool=s.tick!=_last_tick
	var dt:=0 if _last_tick<0 else maxi(0,int(s.tick)-_last_tick)
	if changed: terrain.refresh(s,_ear)
	if not _resume_cues.is_empty():
		if changed: play_events(_resume_cues)
		_resume_cues.clear()
	if changed or _last_center.distance_squared_to(_ear)>.01 or absf(_rain-rain)>.005:
		_rain=clampf(rain,0.,1.)
		_last_center=_ear
		_environment(s)
	if changed:
		_people(s,dt)
		_details(s.tick)
		_last_tick=s.tick
		if _scene_tick<0 or int(s.tick)-_scene_tick>=200:
			_scene_tick=s.tick
			for source in last.keys():
				if int(s.tick)-int(last[source])>=200: last.erase(source)
	_mix(delta)
	score.advance(s,_night_weight,_village,terrain.threat,delta,_db("music",-20.),levels.music>0.,_rain)
	_duck=maxf(0.,_duck-delta)
