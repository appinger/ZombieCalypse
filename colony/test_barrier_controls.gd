extends SceneTree
## Run headless, in the same isolated QA profile as the other scene tests.
## Sends events through the scene viewport, never through the native desktop.
const Game=preload("res://camp.gd")
var game
var failures:=0
var checks:=0

func _init():
	_run.call_deferred()

func _check(condition:bool,what:String):
	checks+=1
	if condition: return
	failures+=1
	printerr("FAIL ",what)

func _send(event:InputEvent):
	game.qa=false
	root.push_input(event,true)
	game.qa=true

func _key(code:Key,down:=true,control:=false):
	var key:=InputEventKey.new()
	key.keycode=code
	key.pressed=down
	key.ctrl_pressed=control
	_send(key)

func _button(p:Vector2,down:bool,index:=MOUSE_BUTTON_LEFT):
	var event:=InputEventMouseButton.new()
	event.position=p
	event.pressed=down
	event.button_index=index
	_send(event)

func _move(p:Vector2):
	var event:=InputEventMouseMotion.new()
	event.position=p
	event.relative=p-game.pointer
	_send(event)

func _tick():
	game._advance_sim(.051)
	game._render(0.)

func _run():
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	game=Game.new()
	root.add_child(game)
	game.qa=true
	await process_frame
	game._choose_menu("start")
	var cfg:Dictionary=game.defs.duplicate(true)
	cfg.opening.wood=cfg.opening.capacity
	cfg.opening.food=cfg.opening.capacity
	cfg.balance.meal_ticks=10000
	_check(game.sim.initialize(731,cfg),"init")
	_check(game.sim.enqueue_command(0,0,{"type":"build","kind":"garden","x":0,"z":9}),"garden")
	for i in 1800: game.sim.step_tick()
	game.snap=game.sim.read_snapshot()
	game.stage_view.update(game.snap)
	game._sync_time()
	game.plan("fence")
	var camera=preload("res://field_review.gd").new()
	camera.g=game
	camera.view(Vector3(8,.8,4),16.,50.,32.)
	camera.free()
	await process_frame
	var a:Vector2=game.cam.unproject_position(Vector3(7,0,0))
	var mid:Vector2=game.cam.unproject_position(Vector3(7,0,2))
	var b:Vector2=game.cam.unproject_position(Vector3(7,0,5))
	var end:Vector2=game.cam.unproject_position(Vector3(10,0,5))
	var ui:Vector2=game.hud._buttons.values()[0].get_global_rect().get_center()
	_check(game._blocked(ui) and not game._blocked(a),"real HUD and world")
	var seq:int=game.sequence
	_move(a)
	_button(a,true)
	_move(b)
	_button(ui,false)
	_check(game.line_anchor==null and game.sequence==seq,"release over HUD cancels")
	_move(a)
	_button(a,true)
	_move(end)
	var elbow:Array=game.line_quote.get("segments",[])
	_key(KEY_SHIFT)
	game._render(0.)
	var reverse:Array=game.line_quote.get("segments",[])
	_check(elbow.size()==9 and reverse.size()==9 and elbow[1].pos!=reverse[1].pos,"shift changes bend")
	_key(KEY_SHIFT,false)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE,false)
	_button(end,false)
	_check(game.kind=="" and game.sequence==seq,"escape before release")
	game.plan("fence")
	_move(a)
	_button(a,true)
	_move(b)
	_button(b,true,MOUSE_BUTTON_RIGHT)
	_button(b,false,MOUSE_BUTTON_RIGHT)
	_button(b,false)
	_check(game.kind=="" and game.sequence==seq,"right click before release")
	game.plan("fence")
	_move(a)
	_button(a,true)
	_move(mid)
	_key(KEY_T)
	_key(KEY_T,false)
	_move(b)
	_check(game.line_quote.get("wood")==11 and game.line_cmd.get("gate")==Vector2i(7,2),"T inserts inline gate while dragging")
	_button(b,false)
	_tick()
	_check(game.snap.barriers.size()==6 and game.snap.barriers.any(func(row): return row.kind=="gate"),"release posts line")
	_key(KEY_CTRL,true,true)
	game._render(0.)
	_check(game.line_quote.get("history")==1 and game.line_quote.get("wood")==11,"ctrl previews full refund")
	_key(KEY_Z,true,true)
	_key(KEY_Z,false,true)
	_tick()
	_check(game.snap.barriers.is_empty() and game.line_quote.get("history")==2,"undo and preview redo")
	seq=game.sequence
	game.menu.show()
	_key(KEY_Y,true,true)
	_key(KEY_Y,false,true)
	_check(game.sequence==seq,"modal blocks redo")
	game.menu.hide()
	_move(ui)
	_key(KEY_Y,true,true)
	_key(KEY_Y,false,true)
	_check(game.sequence==seq,"HUD blocks redo")
	_move(b)
	_key(KEY_Y,true,true)
	_key(KEY_Y,false,true)
	_key(KEY_CTRL,false)
	_tick()
	_check(game.snap.barriers.size()==6 and not game.line_quote.has("history"),"redo in world only")
	print("BARRIER INPUT ",checks," checks, ",failures," failed")
	await game.sound.shutdown()
	quit(1 if failures else 0)
