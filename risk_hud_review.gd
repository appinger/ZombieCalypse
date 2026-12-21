extends SceneTree
## Exercise the same live controls in both languages and both dock heights.
const Config=preload("res://frontier_data.gd")
const Sim=preload("res://colony/frontier.gd")
const Hud=preload("res://play_hud.gd")
const English=preload("res://i18n/english.gd")
var checks:=0
var failures:=0
var hud:=Hud.new()
var ui:={"kind":"","time":"08:00","speed":1}

func _initialize():
	_run.call_deferred()

func _verify(test:bool,what:String):
	checks+=1
	if test: return
	failures+=1
	printerr("FAIL ",what)

func _layout():
	var button:Button=hud._buttons.risk
	_verify(button.is_visible_in_tree() and hud.blocks_world_at(button.get_global_rect().get_center()),"clickable risk")
	_verify(hud._camp_bar.get_global_rect().encloses(button.get_global_rect()),"within camp panel")
	_verify(not hud._camp_bar.get_global_rect().intersects(hud._orders.get_global_rect()),"camp vs orders")
	_verify(not hud._orders.get_global_rect().intersects(hud._dock.get_global_rect()),"orders vs dock")
	for label in button.find_children("*","Label",true,false):
		var shown:String=label.tr(label.text)
		var width:float=label.get_theme_font("font").get_string_size(shown,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		_verify(width<=label.size.x+1.,"clipped "+shown+" "+str(width)+" / "+str(label.size.x))

func _live_changes(sim,state:Dictionary):
	# Check the actual projection and the command path, including the delay
	# between an expedition order and the team making noise at the cache.
	TranslationServer.set_locale("de")
	ui.kind="garden"
	ui.preview=sim.preview_risk(Vector2i(0,9))
	hud.sync(state,ui)
	var preview:String=hud._risk_change.text
	_verify(sim.enqueue_command(0,1,{"type":"build","kind":"garden","x":0,"z":9}),"garden order")
	sim.step_tick()
	ui.kind=""
	ui.preview={}
	var built:Dictionary=sim.read_snapshot()
	hud.sync(built,ui)
	_verify(built.risk.percent>state.risk.percent and is_equal_approx(built.risk.delta,built.risk.percent-state.risk.percent),"real construction risk")
	_verify(hud._risk_change.text==preview and hud._risk_caption.text=="Zuletzt","construction matches preview")
	var dispatched:=false
	for cache in built.caches:
		for i in cache.offers.size():
			var offer:Dictionary=cache.offers[i]
			if offer.noise<=0 or offer.wood_cost>built.wood: continue
			dispatched=sim.enqueue_command(built.tick,1,{"type":"expedition","person":6,"cache":cache.id,"choice":i+1})
			if dispatched: break
		if dispatched: break
	_verify(dispatched,"noisy expedition available")
	sim.step_tick()
	_verify(sim.read_snapshot().risk.noise==0,"no noise on departure")
	var collected:Dictionary=sim.read_snapshot()
	for second in 120:
		for i in 20: sim.step_tick()
		collected=sim.read_snapshot()
		if collected.risk.noise>0: break
	hud.sync(collected,ui)
	var difference:float=collected.risk.percent-built.risk.percent
	_verify(difference>0 and is_equal_approx(collected.risk.delta,difference),"real expedition risk")
	_verify(hud._risk_change.text==("+%.1f"%difference).replace(".",",")+" Pkt.","expedition risk shown")

func _run():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var cfg:=Config.current()
	var sim:=Sim.new()
	if not sim.initialize(731,cfg):
		printerr("FAIL risk fixture")
		quit(1)
		return
	var state:=sim.read_snapshot()
	var original:=sim.export_state()
	var english:=English.new()
	TranslationServer.add_translation(english)
	root.add_child(hud)
	hud.setup(state.catalog,cfg)
	for language in ["de","en"]:
		TranslationServer.set_locale(language)
		for dims in [Vector2i(960,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1440,900),Vector2i(1920,1080)]:
			root.size=dims
			await process_frame
			await process_frame
			ui.kind=""
			ui.preview={}
			hud.sync(state,ui)
			_layout()
			_verify(hud._risk.text==hud._palette.percentage(state.risk.percent) and "7" in hud._risk_clock.text,"start risk and day")
			if language=="en": _verify(hud._risk_clock.tr(hud._risk_clock.text)=="From day 7","English start")
			var changing:=state.duplicate(true)
			changing.risk.merge({"percent":48.52,"baseline":4.,"delta":3.768,"enabled":true,"next":89,"group":24,"noise":3},true)
			hud.sync(changing,ui)
			_layout()
			_verify(hud._risk_change.text.begins_with("+3,8" if language=="de" else "+3.8"),"actual increase")
			_verify("01:29" in hud._risk_clock.text and "24" in hud._risk_group.text,"clock and extra wave")
			_verify(hud._risk_growth.visible and absf(hud._risk_growth.size.x-203*.03768)<.01,"last growth indicator")
			if language=="en":
				_verify(hud._risk_change.tr(hud._risk_change.text)=="+3.8 pp","English change")
				_verify(hud._risk_clock.tr(hud._risk_clock.text)=="Check 01:29","English timer")
				_verify(hud._risk_group.tr(hud._risk_group.text)=="24 enemies","English enemy count")
			hud._risk_info()
			_verify("3 " in hud._tip_label.text,"salvage amount visible")
			if language=="en": _verify("3 points from salvage" in hud._tip_label.tr(hud._tip_label.text),"English noise")
			ui.kind="garden"
			ui.preview={"percent":55.148,"group":27}
			hud.sync(changing,ui)
			_layout()
			_verify(hud._risk.text==hud._palette.percentage(48.52),"preview never overwrites current probability")
			_verify(hud._risk_change.text.begins_with("+6,6" if language=="de" else "+6.6"),"preview increase")
			_verify(hud._risk_caption.text.contains(hud._palette.percentage(55.148)) and "27" in hud._risk_group.text,"preview result and size")
			if language=="en": _verify(hud._risk_caption.tr(hud._risk_caption.text)=="Build 55.1 %","English preview")
			ui.kind="fence"
			hud.sync(changing,ui)
			_verify(hud._risk_caption.text=="Zuletzt","fence never adds pressure")
			changing.risk.merge({"warning":22,"incoming":17},true)
			hud.sync(changing,ui)
			_verify("00:22" in hud._risk_clock.text and "17" in hud._risk_group.text and hud._alert.visible,"additional wave countdown")
			if language=="en": _verify(hud._risk_clock.tr(hud._risk_clock.text)=="Arrival 00:22","English arrival")
			_layout()
			changing.risk.merge({"warning":0,"incoming":0,"delta":-1.42},true)
			hud.sync(changing,ui)
			_verify(hud._risk_change.text.begins_with("-1"),"pressure falls")
			if language=="en":
				_verify(hud._risk_caption.tr(hud._risk_caption.text)!="Zuletzt","localized change")
	TranslationServer.remove_translation(english)
	_verify(original==sim.export_state(),"presentation only")
	_live_changes(sim,state)
	print("RISK HUD ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
