extends Node
## Two decks. Crossfades use elapsed audio time even at 4x game speed.
const SONGS := ["morning","trail","rain","watch","signal"]
const TITLES := ["Erstes Licht","Über den Pass","Regen auf Blech","Nachtwache","Rotes Signal","Licht im Tal"]
const LIVE := 5
const AUTO := -1
const FADE := 3.2
var choice := AUTO
var current := AUTO
var decks:Array[AudioStreamPlayer]=[]
var tracks:Array[AudioStreamOggVorbis]=[]
var active:=0
var blend:=1.
var age:=0.
var next_day:=0
var _pending:=AUTO
var _hold:=0.

func setup():
	for key in SONGS:
		var file:="res://audio/%s.ogg"%key
		var song:AudioStreamOggVorbis
		if FileAccess.file_exists(file):
			song=AudioStreamOggVorbis.load_from_file(file)
		else:
			song=load(file)
		song.loop=true
		tracks.append(song)
	for i in 2:
		var deck:=AudioStreamPlayer.new()
		deck.volume_db=-80.
		add_child(deck)
		decks.append(deck)

func stop():
	for deck in decks: deck.stop()
	current=AUTO
	_pending=AUTO
	_hold=0.
	next_day=0
	age=0.
	blend=1.

func pause(on:bool):
	for deck in decks:
		if deck.playing or deck.stream_paused: deck.stream_paused=on

func _pick(s:Dictionary,state:String,village:float,rain:float)->int:
	if choice!=AUTO: return choice
	if state=="danger" or s.get("airmail",{}).get("phase","")=="falling": return 4
	if state=="night": return 3
	if rain>.48 or village>.52 or s.get("airmail",{}).get("phase","")=="offer": return 2
	if current in [0,1] and age<tracks[current].get_length()-FADE: return current
	return next_day

func advance(s:Dictionary,state:String,village:float,rain:float,dt:float,mix_db:float):
	age+=dt
	var wanted:=_pick(s,state,village,rain)
	if _pending!=wanted:
		_pending=wanted
		_hold=0.
	_hold+=dt
	# Walking along the edge of a village should not restart a piece.
	if wanted!=current and (current<0 or choice!=AUTO or wanted==4 or (_hold>=1.2 and blend>=1.)):
		active=1-active
		var deck:=decks[active]
		deck.stop()
		if wanted!=LIVE:
			deck.stream=tracks[wanted]
			deck.volume_db=-80.
			deck.play()
		blend=1. if current<0 else 0.
		current=wanted
		if current in [0,1]: next_day=1-current
		age=0.
	blend=minf(1.,blend+dt/(1.45 if current==4 else FADE))
	var phase:=blend*PI*.5
	decks[active].volume_db=mix_db+linear_to_db(maxf(.0001,sin(phase)))
	var other:=decks[1-active]
	if other.playing:
		other.volume_db=mix_db+linear_to_db(maxf(.0001,cos(phase)))
		if blend>=1.: other.stop()
