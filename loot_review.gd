extends SceneTree
## Inspect the real loot panel and callback order without running a user campaign.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const Loot=preload("res://loot_ui.gd")
const English=preload("res://i18n/english.gd")
var ui:=Loot.new()
var checks:=0
var failures:=0
var events:=[]
var minimum:=99

func _init():
	call_deferred("_test")

func check(ok:bool,what:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<18: printerr("FAIL ",what)

func audit():
	var panel:Rect2=ui._panel.get_global_rect()
	check(Rect2(Vector2.ZERO,ui._surface.size).encloses(panel),"modal on screen")
	for node in ui._body.get_children():
		if node is Label:
			var font:Font=node.get_theme_font("font")
			var pt:int=node.get_theme_font_size("font_size")
			var translated:String=node.tr(node.text)
			var width:=font.get_string_size(translated,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
			minimum=mini(minimum,pt)
			check(width<=node.size.x+1,"text "+translated+" "+str(width)+" / "+str(node.size.x))
			check(node.get_line_count()==1 and node.position.x>=0 and node.position.y>=0 and node.position.x+node.size.x<=Loot.SIZE.x and node.position.y+node.size.y<=Loot.SIZE.y,"bounds "+translated)

func _test():
	var c:=Sim.new()
	check(c.initialize(731,Config.current()),"init")
	var s:=c.read_snapshot()
	for cache in s.caches: check(cache.get("offers",[]).size()==2,"two current offers")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.add_child(ui)
	ui.setup()
	ui.closed.connect(func(): events.append("closed"))
	ui.dispatch.connect(func(id,cache,option): events.append([id,cache,option]))
	var english:=English.new()
	TranslationServer.add_translation(english)
	var before:=s.duplicate(true)
	for locale in ["de","en"]:
		TranslationServer.set_locale(locale)
		for sz in [Vector2i(1024,768),Vector2i(1440,900),Vector2i(1280,720)]:
			root.size=sz
			await process_frame
			for i in s.caches.size():
				ui.open(s,i,[7,6])
				check(ui.visible and ui._person==7 and ui._choice==0,"selected guard and normal")
				var body:=ui._body
				ui.sync(s)
				check(body==ui._body,"idle sync retained")
				audit()
				ui.close()
	check(s==before,"no mutation")
	ui.open(s,0,[7])
	ui._pick_person(6)
	ui._pick_choice(2)
	events.clear()
	ui._confirm.pressed.emit()
	ui._send()
	check(events==["closed",[6,0,2]],"close then dispatch once")
	var edited:=s.duplicate(true)
	edited.wood=0
	edited.caches[0].offers[0].wood_cost=3
	edited.people[7].guard.bonus_amount=4
	edited.people[7].guard.bonus_item="cells"
	edited.people[7].guard.found_wood=12
	edited.people[7].guard.found_food=15
	edited.people[7].guard.artifacts=4
	edited.zombies=[{"hp":1,"detected":false,"pos":edited.caches[0].pos},{"hp":0},{"hp":3,"detected":true,"pos":edited.caches[0].pos}]
	ui.open(edited,0,[7])
	check(ui._person==6 and ui._threats.size()==1,"cargo lock and fog")
	ui._pick_choice(1)
	check(ui._confirm.disabled,"cost")
	audit()
	edited.wood=9
	ui.sync(edited)
	check(not ui._confirm.disabled,"affordable")
	edited.people[7].guard.cache=0
	ui.sync(edited)
	check(ui._confirm.disabled,"same site already assigned")
	edited.people[7].guard.cache=-1
	edited.people[6].guard.tower=1
	ui.sync(edited)
	check(ui._confirm.disabled,"tower")
	edited.people[6].guard.tower=-1
	edited.people[6].guard.cache=2
	ui.sync(edited)
	check(ui._confirm.disabled,"busy")
	edited.people[6].guard.cache=-1
	edited.people[6].guard.hp=0
	ui.sync(edited)
	check(ui._confirm.disabled,"wounded")
	edited.caches[0].empty=true
	ui.sync(edited)
	check(not ui.visible,"depleted")
	TranslationServer.remove_translation(english)
	ui.queue_free()
	await process_frame
	await process_frame
	print("Loot UI queries ",checks," failures ",failures," minimum font ",minimum)
	quit(1 if failures else 0)
