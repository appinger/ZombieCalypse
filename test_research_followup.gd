extends SceneTree
## Read-only navigation, pinned goals and follow-up actions on the actual UI.
const Screen=preload("res://research_ui.gd")
const Frontier=preload("res://colony/frontier.gd")
const Data=preload("res://frontier_data.gd")
var checks:=0
var failures:=0
var orders:=[]
var plans:=[]

func _init(): call_deferred("_test")

func _check(condition:bool,note:String):
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL "+note)

func _button(ui,title:String):
	for b in ui._main.get_children():
		if b is Button and b.text==title: return b
	return null

func _test():
	var sim=Frontier.new()
	if not sim.initialize(731,Data.current()):
		printerr("FAIL V6")
		quit(1)
		return
	var before:Dictionary=sim.export_state()
	var state:Dictionary=sim.read_snapshot()
	var ui=Screen.new()
	root.add_child(ui)
	ui.setup()
	ui.order.connect(func(cmd):orders.append(cmd))
	ui.build_requested.connect(func(kind):plans.append(kind))
	var en=preload("res://i18n/english.gd").new()
	for locale in ["de","en"]:
		if locale=="en": TranslationServer.add_translation(en)
		TranslationServer.set_locale(locale)
		ui.open(state)
		ui._pick("B4")
		_check(ui.tr("Anheften")==("Pin goal" if locale=="en" else "Anheften"),"pin translation "+locale+" "+ui.tr("Anheften"))
		_button(ui,"Anheften").pressed.emit()
		_check(ui._pinned=="B4","pin selected technology")
		for dep in ["B2","B3"]:
			ui._pick("B4")
			var link=_button(ui,dep)
			_check(link!=null,"selectable alternative "+dep)
			if link: link.pressed.emit()
			_check(ui._selection==dep and ui._pinned=="B4","goal remains pinned "+dep)
		ui.close()
		ui.open(state)
		_check(ui._selection=="B4" and ui._tab=="tree","reopen pinned goal")
		var tray={"_target_kind":"","_goal_site":1,"_goal_heading":Label.new(),"_goal":Label.new(),"_hints":{}}
		ui.show_pin(tray,state)
		_check(tray._target_kind=="research" and tray._goal_site==-1 and tray._goal.text==ui.tr(state.research.rows.B4.name),"HUD opens tracked goal")
		var warning:=state.duplicate(true)
		warning.threats=1
		tray._target_kind="guards"
		ui.show_pin(tray,warning)
		_check(tray._target_kind=="guards","alert stays visible")
		tray._goal.free()
		tray._goal_heading.free()
		_button(ui,"Ablösen").pressed.emit()
		_check(ui._pinned.is_empty(),"unpin")
		var in_transit:=state.duplicate(true)
		var spot:int=state.research.rows.B2.cache
		in_transit.people[6].guard.artifacts=1<<spot
		ui.open(in_transit)
		ui._pick("B2")
		_check(not ui._main.get_children().any(func(b):return b is Button and b.text.begins_with("Tausch")),"no second purchase in transit")
		_check(ui._main.get_children().any(func(b):return b is Label and b.text.ends_with(state.people[6].name)),"carrier named")
		var learned:=state.duplicate(true)
		for id in learned.research.rows: learned.research.rows[id].done=true
		for id in learned.research.rows:
			ui.open(learned)
			ui._pick(id)
			var key:String=id.left(1)
			var tab:String={"W":"watch","L":"depots","E":"machines","A":"machines"}.get(key,"")
			if tab.is_empty():
				var n:=plans.size()
				_button(ui,"Im Bauplan öffnen").pressed.emit()
				_check(plans.size()==n+1 and not ui.visible,"open plan "+id)
			else:
				var button=ui._main.get_children().filter(func(b):return b is Button and b.position==Vector2(795,492))
				_check(button.size()==1,"follow-up button "+id)
				if not button.is_empty(): button[0].pressed.emit()
				_check(ui._tab==tab,"follow-up tab "+id)
		ui.close()
	_check(orders.is_empty() and sim.export_state()==before and sim.read_snapshot()==state,"inspection cannot spend stock or enqueue research")
	TranslationServer.remove_translation(en)
	print("RESEARCH FOLLOW-UP: %d checks, %d failed"%[checks,failures])
	quit(1 if failures else 0)
