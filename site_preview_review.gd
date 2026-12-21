extends SceneTree
## Use real campaign data and a real viewport, without creating a save.
const Game=preload("res://camp.gd")
var checks:=0
var failures:=0

func _init():
	_run.call_deferred()

func _check(ok:bool,label:String):
	checks+=1
	if ok: return
	failures+=1
	printerr("FAIL ",label)

func _fits(label:Label):
	var text:=label.tr(label.text)
	var width:=label.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
	_check(width<=label.size.x+1.,"width "+text)

func _run():
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	var g:=Game.new()
	root.add_child(g)
	g.qa=true
	await process_frame
	g._choose_menu("start")
	var cfg:Dictionary=g.defs.duplicate(true)
	if g.release==8:
		cfg.people[0].start=[1,9]
		cfg.people[6].start=[0,9]
	_check(g.sim.initialize(731,cfg),"campaign")
	var s:Dictionary=g.sim.read_snapshot()
	g.snap=s
	g.stage_view.update(s)
	var before:Dictionary=g.sim.export_state()
	var at:=Vector2i(0,9)
	var spec:Dictionary=s.catalog.garden
	var access=g.stage_view.access
	_check(g.sim.can_build("garden",at.x,at.y)=="","available plot")
	g.stage_view.show_plan("garden",at,true,spec)
	var route:Array=access.route.duplicate()
	_check(access.is_visible_in_tree() and route.size()>1 and access.mesh.get_surface_count()==1,"entrance and path")
	_check(route.front()==at+Vector2i(0,int(spec.d)/2+1) and route.back()==s.entrance,"doorway to HQ")
	g.stage_view.show_plan("garden",at,false,spec)
	_check(not access.visible,"blocked")
	g.stage_view.show_plan("garden",at,true,spec)
	_check(access.visible and access.route==route,"reused")
	var altered:=s.duplicate(true)
	var crossing:Vector2i=route[route.size()/2]
	altered.barriers=[{"kind":"fence","pos":crossing}]
	access.project(altered,g.defs,at,spec)
	_check(access.visible and not crossing in access.route,"wall detour")
	altered.barriers[0].kind="gate"
	access.project(altered,g.defs,at,spec)
	_check(access.route==route,"gate opens original route without changing wall count")
	g.stage_view.discard_plan()
	_check(not access.visible and before==g.sim.export_state(),"cancel without mutation")
	if g.release==8:
		var camera=preload("res://field_review.gd").new()
		camera.g=g
		camera.view(Vector3(0,.8,9),16.,50.,32.)
		camera.free()
		g.pointer=g.cam.unproject_position(Vector3(0,0,9))
		g.plan("garden")
		_check(g.stage_view.shape.visible and g.reason=="" and g.ghost_cell==at and not g.snapped,"occupied preview stays on cursor")
		_check(before==g.sim.export_state(),"preview does not move anyone")
		g.click(g.pointer)
	else:
		_check(g.sim.enqueue_command(0,1,{"type":"build","kind":"garden","x":0,"z":9}),"build")
	g.sim.step_tick()
	if g.release==8:
		var placed:Dictionary=g.sim.read_snapshot()
		_check(placed.buildings.size()==2 and placed.buildings[1].pos==Vector2(at),"click builds at occupied location")
		for i in [0,6]:
			_check(placed.people[i].walking and placed.people[i].activity=="Räumt den Bauplatz","visible clearance "+str(i))
	for i in 1799: g.sim.step_tick()
	s=g.sim.read_snapshot()
	_check(s.paths==route,"preview equals actual route")
	_check(s.buildings[1].ready,"upgrade available")
	before=g.sim.export_state()
	var ui:={"kind":"garden","time":"08:00","preview":g.sim.preview_risk(Vector2i(-8,0))}
	var p=g.hud._palette
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	for dims in [Vector2i(960,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1440,900),Vector2i(1920,1080)]:
		root.size=dims
		await process_frame
		await process_frame
		for mode in ["","garden"]:
			ui.kind=mode
			g.hud.sync(s,ui)
			if mode=="":
				if g.release==8: g.hud._morning.toggle_catalog(true)
				g.hud._enter("garden")
			var rect:Rect2=p.preview.get_global_rect()
			_check(p.upgrade_detail.is_visible_in_tree() and Rect2(Vector2.ZERO,g.hud._root.size).encloses(rect),"visible "+str(dims)+mode)
			_check(not rect.intersects(g.hud._dock.get_global_rect()) and not rect.intersects(g.hud._speed.get_global_rect()),"dock and speed "+str(dims)+mode)
			if mode=="": g.hud._leave("garden")
	var english=preload("res://i18n/english.gd").new()
	TranslationServer.add_translation(english)
	for language in ["de","en"]:
		TranslationServer.set_locale(language)
		ui.kind="garden"
		ui.selected_building=-1
		g.hud.sync(s,ui)
		_check(p.upgrade_price.visible and p.upgrade_detail.visible,"compare in placement")
		_check(str(int(spec.upgrade))+" Holz" in p.upgrade_price.text and str(ceili(spec.duration/20.))+" s" in p.upgrade_detail.text,"cost and upgrade duration")
		_check("+0 m²" in p.upgrade_detail.text and p.percentage(s.risk.percent) in p.upgrade_detail.text,"same space and probability")
		_check(str(ceili(spec.ticks/20.))+" s" in p.spec.text and p.percentage(ui.preview.percent) in p.exposure.text,"new construction")
		_check(p.upgrade_detail.get_rect().end.y<=p.status.position.y and p.help.get_rect().end.y<=p.preview.size.y,"no overlap")
		_fits(p.upgrade_detail)
		_fits(p.upgrade_price)
		if language=="en": _check("Risk stays at" in p.upgrade_detail.tr(p.upgrade_detail.text),"translated expansion")
		ui.kind=""
		ui.selected_building=1
		g.hud.sync(s,ui)
		_check(g.hud._upgrade_detail.is_visible_in_tree() and g.hud._upgrade_detail.text==p.upgrade_detail.text,"inspector matches")
		_fits(g.hud._upgrade_detail)
	TranslationServer.remove_translation(english)
	_check(before==g.sim.export_state(),"comparison without sim changes")
	print("SITE PREVIEW ",checks," checks, ",failures," failures")
	await g.sound.shutdown()
	quit(1 if failures else 0)
