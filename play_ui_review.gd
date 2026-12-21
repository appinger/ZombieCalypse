extends SceneTree
## Standalone control and layout check. Append -- --render for local captures.
const View=preload("res://play_hud.gd")
const Sim=preload("res://colony/colony.gd")
var hud:=View.new()
var events:=[]
var failures:=0
var render:=false

func _initialize():
	_run.call_deferred()

func _run():
	render="--render" in OS.get_cmdline_user_args()
	var sim:=Sim.new()
	sim.initialize(731,JSON.parse_string(FileAccess.get_file_as_string("res://colony/v2.json")))
	var state:=sim.read_snapshot()
	var ui:={"day":1,"time":"08:00","speed":1,"night":false,"rain":false}
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	if render:
		var photo:=Image.new()
		if photo.load(ProjectSettings.globalize_path("res://.tools/3d-hq.png"))==OK:
			var bg:=TextureRect.new()
			root.add_child(bg)
			bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			bg.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
			bg.texture=ImageTexture.create_from_image(photo)
			bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			bg.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	hud.setup(state.catalog)
	hud.build_selected.connect(func(value):events.append(value))
	hud.job_selected.connect(func(i,key):events.append([i,key]))
	hud.person_selected.connect(func(i):events.append(i))
	hud.speed_selected.connect(func(i):events.append(i))
	hud.action.connect(func(key):events.append(key))
	for size in [Vector2i(1440,900),Vector2i(1024,768),Vector2i(1280,720)]:
		root.size=size
		await process_frame
		await process_frame
		ui.kind=""
		ui.selected_person=-1
		ui.selected_building=-1
		hud.sync(state,ui)
		await _sample("opening")
		_check(hud.blocks_world_at(hud._dock.get_global_rect().get_center()),"Dock blocks click")
		_check(not hud.blocks_world_at(hud._root.size*.5),"World centre remains clear")
		for kind in View.BUILDINGS: hud._buttons[kind].pressed.emit()
		ui.kind="garden"
		ui.reason="Zu wenig Holz"
		hud.sync(state,ui)
		await _sample("building")
		ui.kind=""
		hud._buttons.team.pressed.emit()
		ui.selected_person=0
		hud.sync(state,ui)
		hud._buttons.jobfood.pressed.emit()
		hud._buttons.who2.pressed.emit()
		ui.selected_person=2
		hud.sync(state,ui)
		await _sample("person")
		hud._buttons.speed2.pressed.emit()
		hud._buttons.home.pressed.emit()
		_check(events==["cabin","lumber","garden","depot","smith","tower",0,[0,"food"],2,2,"home"],"All controls emitted their requests")
		events.clear()
		ui.selected_person=-1
		ui.selected_building=0
		hud.sync(state,ui)
		await _sample("site")
		hud._buttons.help.pressed.emit()
		await _sample("help")
		hud._buttons.save.pressed.emit()
		hud._buttons.help.pressed.emit()
		hud._buttons.load.pressed.emit()
		_check(events==["save","load"] and not hud._key_map.visible,"Save and load buttons")
		events.clear()
		hud._buttons.help.pressed.emit()
		_check(hud.dismiss_help() and not hud.dismiss_help(),"Esc closes help once")
	hud.queue_free()
	await process_frame
	var campaign=preload("res://colony/campaign.gd").new()
	assert(campaign.initialize(731,JSON.parse_string(FileAccess.get_file_as_string("res://colony/v3.json"))))
	state=campaign.read_snapshot()
	hud=View.new()
	root.add_child(hud)
	hud.setup(state.catalog)
	for size in [Vector2i(1024,768),Vector2i(1440,900),Vector2i(1280,720)]:
		root.size=size
		await process_frame
		await process_frame
		ui.selected_building=-1
		ui.selected_person=6
		ui.squad=[6,7]
		ui.speed=0
		hud.sync(state,ui)
		_check(not hud._buttons.who0.visible and hud._buttons.who6.visible and hud._buttons.who7.visible,"Only soldiers in the guard palette")
		await _sample("guards")
		hud._buttons.trade.pressed.emit()
		_check(hud._trade_rows.mill[0].text!="" and hud._stock_grid[0].text!="","Paused economy shows stock and formulas")
		await _sample("v3")
		hud.dismiss_help()
		ui.selected_person=1
		ui.squad=[]
		hud.sync(state,ui)
		_check(hud._buttons.who0.visible,"Full team roster restored")
		await _sample("worker")
	print("play_ui_review: %d failures"%failures)
	quit(int(failures!=0))

func _check(ok:bool,what:String):
	if not ok:
		push_error(what)
		failures+=1

func _sample(caption:String):
	await process_frame
	var bounds:=Rect2(Vector2.ZERO,hud._root.size)
	for panel in hud._panels:
		if panel.visible: _check(bounds.encloses(panel.get_global_rect()),"Panel outside viewport %s"%caption)
	_check(not hud._brand.get_global_rect().intersects(hud._resources.get_global_rect()),"Clock overlap")
	_check(not hud._speed.get_global_rect().intersects(hud._resources.get_global_rect()),"Speed overlap")
	_check(hud._stats.wood.bar.size.y<=5 and hud._meter.size.y<=5,"Compact stock and activity bars")
	if render:
		await RenderingServer.frame_post_draw
		var path:=ProjectSettings.globalize_path("res://.tools/play-ui-%d-%s.png"%[root.size.x,caption])
		root.get_texture().get_image().save_png(path)
