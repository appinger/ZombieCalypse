extends SceneTree
## V8 catalog. Real first-day snapshot, late material and progression fixtures.
const HUD=preload("res://play_hud.gd")
const Sim=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
var hud:=HUD.new()
var checks:=0
var failed:=0
var requested:=[]
var english:Translation
var page:Dictionary={"speed":1,"kind":"","time":"08:00","selected_building":-1,"selected_person":-1}
var render:=false

func _init():
	_run.call_deferred()

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("CATALOG FAIL ",what)

func _tap(button:Button):
	check(button.is_visible_in_tree(),"hidden "+button.name)
	var pos:=button.get_global_rect().get_center()
	check(hud.blocks_world_at(pos),"click-through "+button.name)
	for down in [true,false]:
		var click:=InputEventMouseButton.new()
		click.position=pos
		click.global_position=pos
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=down
		root.push_input(click,true)

func _wheel(button:Button,way:MouseButton):
	var pos:=button.get_global_rect().get_center()
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=way
		event.pressed=down
		event.position=pos
		event.global_position=pos
		root.push_input(event,true)

func _fit():
	var viewport:=Rect2(Vector2.ZERO,hud._root.size)
	check(viewport.grow(1.).encloses(hud._dock.get_global_rect()),"dock position")
	if hud._palette.preview.visible:
		check(viewport.grow(1.).encloses(hud._palette.preview.get_global_rect()),"preview at "+str(hud._palette.preview.get_global_rect()))
	for b in hud._dock.find_children("*","Button",true,false):
		if not b.is_visible_in_tree(): continue
		check(hud._dock.get_global_rect().grow(1.).encloses(b.get_global_rect()),"button "+b.name)
	for c in [hud._dock,hud._palette.preview]:
		for lbl in c.find_children("*","Label",true,false):
			if not lbl.is_visible_in_tree() or lbl.autowrap_mode!=TextServer.AUTOWRAP_OFF: continue
			var txt:String=lbl.tr(lbl.text)
			var width:float=lbl.get_theme_font("font").get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,lbl.get_theme_font_size("font_size")).x
			check(width<=lbl.size.x+1.,"width %s / %d requires %d"%[txt,lbl.size.x,width])

func _frame(key:String):
	await process_frame
	_fit()
	if render and root.size.x in [1024,1440]:
		await RenderingServer.frame_post_draw
		var path:="user://catalog-%s-%s-%d.png"%[key,TranslationServer.get_locale(),root.size.x]
		check(root.get_texture().get_image().save_png(path)==OK,path)

func _run():
	var cfg:=Data.dawn()
	var sim:=Sim.new()
	if cfg.is_empty() or not sim.initialize(731,cfg):
		printerr("CATALOG FAIL initialising V8")
		quit(1)
		return
	render="--render" in OS.get_cmdline_user_args()
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	if render:
		var paper:=ColorRect.new()
		paper.color=Color("4a665a")
		paper.mouse_filter=Control.MOUSE_FILTER_IGNORE
		root.add_child(paper)
		paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	var opening:=sim.read_snapshot()
	check(sim.enqueue_command(0,1,{"type":"build","kind":"garden","x":0,"z":9}),"first garden")
	for i in 3000:
		sim.step_tick()
		if i%30==29 and sim.read_snapshot().locks.lumber=="": break
	var middle:=sim.read_snapshot()
	check(middle.locks.lumber=="" and middle.locks.depot!="","garden unlocks lumber before depot")
	var before:=sim.export_state()
	hud.setup(opening.catalog,cfg)
	hud.build_selected.connect(func(key):requested.append(key))
	var palette=hud._palette
	var later:Dictionary=opening.duplicate(true)
	var garden:Dictionary=later.buildings[0].duplicate(true)
	garden.kind="garden"
	garden.id=1
	later.buildings.append(garden)
	later.palisade=true
	later.day=5
	later.radio.unlocked=true
	later.research.unlocked=true
	for k in later.locks: later.locks[k]=""
	later.wood=12
	later.stocks.battery=1
	later.stocks.steel=0
	for locale in ["de","en"]:
		if locale=="en":
			english=preload("res://i18n/english.gd").new()
			TranslationServer.add_translation(english)
		TranslationServer.set_locale(locale)
		for dims in [Vector2i(1024,768),Vector2i(1280,720),Vector2i(1440,900),Vector2i(1920,1080)]:
			root.size=dims
			await process_frame
			hud.sync(opening,page)
			hud._morning.toggle_catalog(true)
			await _frame("early")
			check(palette._starter and palette._tab_order.size()==1,"one group")
			_wheel(hud._buttons.cabin,MOUSE_BUTTON_WHEEL_UP)
			check(palette.active=="Schnellbau","no future categories via wheel")
			check(not hud._buttons.research.visible and not hud._buttons.tab_Industrie.visible,"deferred controls")
			for key in palette.cards:
				check(hud._buttons[key].visible==(key in ["garden","tent","cabin"]),"initial card "+key)
			hud.catalog_key(KEY_RIGHT)
			check(palette._keyboard_kind=="garden","keyboard starts at garden")
			hud.catalog_key(KEY_ENTER)
			check(requested==["garden"],"one garden request")
			requested.clear()
			hud.catalog_key(KEY_LEFT)
			check(palette._keyboard_kind=="tent","navigate starter")
			palette.reset_keyboard()
			hud.catalog_key(KEY_RIGHT)
			hud.sync(middle,page)
			check(palette._keyboard_kind=="garden","retain focused plan on unlock")
			check(not palette._starter and palette._tab_order==["Schnellbau","Lager","Versorgung","Schutz"],"hide locked industry")
			palette.reset_keyboard()
			_wheel(hud._buttons.cabin,MOUSE_BUTTON_WHEEL_UP)
			check(palette.active=="Schutz","wheel wraps back")
			_wheel(hud._buttons.fence,MOUSE_BUTTON_WHEEL_UP)
			check(palette.active=="Versorgung","wheel skips locked category")
			await _frame("middle")
			_tap(hud._buttons.depot)
			check(requested.is_empty(),"locked plan does not request construction")
			_tap(hud._buttons.close_catalog)
			check(not hud._dock.visible,"close")
			hud.sync(later,page)
			hud._morning.toggle_catalog(true)
			await process_frame
			_tap(hud._buttons.tab_Industrie)
			check(palette.active=="Industrie","select industry")
			hud._enter("wind")
			await _frame("late")
			var wind:Dictionary=palette.cards.wind
			check(wind.charges.size()==3,"all windmill costs")
			check(wind.detail.text.contains("1 Batterie,") and wind.detail.text.contains("2 Stahl") and wind.detail.text.contains("2 Holz"),"exact deficits "+wind.detail.text)
			if locale=="en":
				check(palette.spec.tr(palette.spec.text).contains("builders"),"builder translation")
				check(wind.detail.tr(wind.detail.text).contains("1 Battery,"),"singular battery translation")
			check(palette.price.text.contains("14 Holz") and palette.price.text.contains("2 Stahl"),"costs in preview")
			var empty:Dictionary=later.duplicate(true)
			empty.wood=0
			empty.stocks.battery=0
			hud.sync(empty,page)
			await process_frame
			_fit()
			hud._leave("wind")
			var enough:Dictionary=later.duplicate(true)
			enough.wood=20
			enough.stocks.battery=2
			enough.stocks.steel=2
			hud.sync(enough,page)
			check(not wind.detail.text.contains("Stahl"),"delivered")
			_tap(wind.button)
			check(requested==["wind"],"mouse request")
			requested.clear()
			page.kind="wind"
			hud.sync(enough,page)
			await _frame("compact")
			page.kind=""
			hud.sync(enough,page)
			hud._morning.toggle_catalog(true)
			check(palette.active=="Industrie","retained category")
			for tab in palette._tab_order:
				_tap(hud._buttons["tab_"+tab])
				check(palette.active==tab,"tab "+tab)
				await process_frame
				_fit()
			hud._morning.toggle_catalog(false)
	check(before==sim.export_state(),"preview does not modify simulation")
	if english: TranslationServer.remove_translation(english)
	hud.queue_free()
	await process_frame
	print("CATALOG V8 ",checks," checks, ",failed," failed")
	quit(0 if not failed else 1)
