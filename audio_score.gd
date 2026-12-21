extends Node
## "Licht im Tal" · adaptive chamber music. Four-bar progressions, flexible
## voicings and breathing space between phrases. Every note rings out in its
## original key during a transition. No looping premix or simulation clock.
const Atlas=preload("res://audio/score_atlas.gd")
const DEFAULT_LEVEL:=.42
const LIMIT:=14
const KEYS:={"felt":[50,57,64,71],"nylon":[50,57,64,71],"glass":[62,69,76],
	"bow":[38,45,52,59],"trem":[38,45]}
# Root, fifth, octave, melody tone, colour tone. The open D/A voicing is
# shared at each boundary, allowing the third to change from F# to F.
const DAY:=[
	[38,45,50,54,64], [43,50,55,59,66], [35,42,47,50,57],
	[33,40,45,52,59], [40,47,52,55,62]]
const NIGHT:=[
	[38,45,50,53,64], [34,41,46,50,57], [43,50,55,58,65],
	[33,40,45,52,62], [36,43,48,52,62]]
const ROUTES:=[[0,1,2,3],[0,2,4,3],[1,0,2,4],[0,4,1,3],[2,1,0,3]]
const BRIDGE:=[38,45,50,57,64]
const TWILIGHT:=[38,45,50,53,60]
const THEMES:=[
	[[.06,2],[.39,3],[.62,4],[.88,2]],
	[[.03,4],[.26,3],[.71,2]],
	[[.0,2],[.22,1],[.51,2],[.76,3]],
	[[.11,3],[.52,4],[.85,3]],
	[[.0,1],[.44,2],[.65,4]]]
var clips:={}
var players:Array[AudioStreamPlayer]=[]
var _gains:=PackedFloat32Array()
var _random:=RandomNumberGenerator.new()
var _events:=[]
var _counter:=-1
var _remaining:=0.
var _route:=-1
var _theme:=-1
var _last_state:=""
var _rest:=0
var _tension:=0.
var _night:=0.
var _alarm:=0.
var _finished:=false
var _stopped:=false
var _enabled:=true
var _seconds:=0.
var album:= false
var airwaves:=preload("res://airwaves.gd").new()

func setup(atlas:AudioStreamWAV):
	add_child(airwaves)
	if album: airwaves.setup()
	assert(atlas.format==AudioStreamWAV.FORMAT_16_BITS and atlas.stereo and atlas.mix_rate==Atlas.RATE)
	var pcm:=atlas.data
	for key in Atlas.REGIONS:
		var region:Vector2i=Atlas.REGIONS[key]
		var clip:=AudioStreamWAV.new()
		clip.mix_rate=Atlas.RATE
		clip.stereo=true
		clip.format=AudioStreamWAV.FORMAT_16_BITS
		clip.data=pcm.slice(region.x,region.y)
		clips[key]=clip
	_random.seed=722839
	for i in LIMIT:
		var player:=AudioStreamPlayer.new()
		player.volume_db=-80.
		add_child(player)
		players.append(player)
		_gains.append(0.)

func pause(silent:bool):
	if _stopped==silent: return
	_stopped=silent
	airwaves.pause(silent)
	for voice in players:
		if voice.playing or voice.stream_paused: voice.stream_paused=silent

func stop():
	airwaves.stop()
	for voice in players: voice.stop()
	_events.clear()
	_counter=-1
	_remaining=0.
	_seconds=0.
	_last_state=""
	_tension=0.
	_night=0.
	_alarm=0.
	_rest=0
	_finished=false

func alert():
	_alarm=6.

func _other(previous:int,count:int)->int:
	if previous<0: return _random.randi_range(0,count-1)
	return (previous+_random.randi_range(1,count-1))%count

func _note(instrument:String,midi:int,at:float,gain:float):
	var key:=instrument
	var pitch:=1.
	if KEYS.has(instrument):
		var root:int=KEYS[instrument][0]
		for candidate in KEYS[instrument]:
			if absi(midi-candidate)<absi(midi-root): root=candidate
		key+="_"+str(root)
		pitch=pow(2.,float(midi-root)/12.)
	_events.append({"at":_seconds+maxf(0.,at+_random.randf_range(-.013,.018)),
		"key":key,"pitch":pitch,"gain":gain+_random.randf_range(-1.,.55)})

func _phrase(state:String):
	_counter+=1
	var index:=_counter%4
	if index==0: _route=_other(_route,ROUTES.size())
	var shifted:=_last_state!="" and _last_state!=state
	var chord:Array=(NIGHT if _night>.52 or state=="danger" else DAY)[ROUTES[_route][index]]
	var bar:=3.84-.35*_tension+.23*sin(_counter*.587)
	if shifted:
		chord=TWILIGHT if state=="night" else BRIDGE
		_rest=0
		if state=="night":
			_note("glass",69,.22,-4.)
			_note("glass",65,1.56,-6.)
		elif state=="day":
			_note("nylon",62,.2,-3.)
			_note("felt",66,1.08,-2.)
	_last_state=state
	_remaining=bar
	if state=="danger":
		# Low, irregular frame drum. Keep room for warnings and footsteps.
		_note("trem",chord[0],0.,-2.)
		_note("bow",chord[1],.18,-6.)
		_note("skin",0,.02,-2.)
		_note("skin",0,.5*bar,-5.)
		if index%2==1:
			_note("rim",0,.375*bar,-10.)
			_note("skin",0,.826*bar,-7.)
		if index==2: _note("glass",chord[2]+12,.27*bar,-6.)
		return
	# Two short breaths per minute on average, with natural decay left intact.
	if _rest>0:
		_rest-=1
		return
	if index==3 and _counter>3 and not shifted and _random.randf()<.52:
		_rest=_random.randi_range(0,1)
		return
	var dark:=state=="night"
	_note("bow",chord[0],0.,-2. if dark else -4.)
	if index%2==0 or shifted:
		_note("bow",chord[1],.28,-7.)
	if shifted: return
	if dark:
		_note("felt",chord[2],.54,-4.)
		if index%2==0:
			_note("glass",chord[3]+12,bar*.49,-6.)
			_note("nylon",chord[1]+12,bar*.81,-7.)
		elif index==3:
			_note("felt",chord[4],bar*.36,-4.)
		return
	if index%2==0:
		_theme=_other(_theme,THEMES.size())
		for entry in THEMES[_theme]:
			var midi:int=chord[entry[1]]
			if midi<48: midi+=12
			_note("felt" if entry[1]>=3 else "nylon",midi,bar*entry[0],-.9)
	else:
		_note("nylon",chord[1]+12,.065,-4.)
		_note("felt",chord[3]+12,bar*.46,-2.)
		if _random.randf()<.49: _note("nylon",chord[2],bar*.71,-4.)

func _dispatch(mix_db:float):
	var i:=0
	while i<_events.size():
		var entry:Dictionary=_events[i]
		if entry.at>_seconds:
			i+=1
			continue
		_events.remove_at(i)
		for j in players.size():
			var voice:=players[j]
			if voice.playing: continue
			_gains[j]=entry.gain
			voice.volume_db=mix_db+entry.gain
			voice.stream=clips[entry.key]
			voice.pitch_scale=entry.pitch
			voice.play()
			break

func advance(s:Dictionary,night:float,village:float,local:float,delta:float,mix_db:float,enabled:bool,rain:=0.):
	if _stopped: return
	if not enabled:
		if _enabled: stop()
		_enabled=false
		return
	_enabled=true
	var dt:=clampf(delta,0.,.25)
	_seconds+=dt
	_remaining-=dt
	_alarm=maxf(0.,_alarm-dt)
	_night=night
	var target:=maxf(village*.39,local*.71+village*.09)
	if s.get("risk",{}).get("warning",0)>0 or _alarm>0.: target=maxf(target,.85)
	if s.get("threats",0)>0: target=maxf(target,.66+local*.34)
	_tension=lerpf(_tension,target,1.-exp(-dt*(1.55 if target>_tension else .27)))
	var state:="danger" if _tension>(.44 if _last_state=="danger" else .62) else ("night" if _night>.52 else "day")
	var outcome:String=s.get("outcome","playing")
	if outcome!="playing" and not _finished:
		airwaves.stop()
		_events.clear()
		_finished=true
		_note("bow",38,.1,-3.)
		_note("felt",50,.29,-2.)
		if outcome=="won":
			_note("nylon",57,.85,-2.)
			_note("felt",66,1.7,-1.)
			_note("glass",74,2.2,-4.)
		else: _note("felt",45,1.39,-5.)
	if not _finished and album:
		var was_live:=airwaves.current==airwaves.LIVE
		airwaves.advance(s,state,village,rain,dt,mix_db)
		if airwaves.current!=airwaves.LIVE:
			if was_live:
				_events.clear()
				_remaining=0.
			_last_state=state
			# Let the last chamber notes decay while the next piece fades in.
			for j in players.size():
				if not players[j].playing: continue
				if airwaves.blend>=1.: players[j].stop()
				else: players[j].volume_db=mix_db+_gains[j]+linear_to_db(cos(airwaves.blend*PI*.5))
			return
		mix_db+=linear_to_db(maxf(.0001,sin(airwaves.blend*PI*.5)))
	if not _finished:
		if state=="danger" and _last_state!="danger" and _remaining>.6:
			# One short pickup before the downbeat, not a hard cut.
			_events.clear()
			_remaining=.45
		if _remaining<=0.: _phrase(state)
	for i in players.size():
		if players[i].playing: players[i].volume_db=mix_db+_gains[i]
	_dispatch(mix_db)
