extends SceneTree
## Run via tools/Test-V6.ps1. This test needs a fresh, isolated profile.
## Exercise the regular _process loop, logging, saves and shutdown, with
## wall-clock checkpoints on both sides of the reported two-minute exit.
var g

func _init():
	if OS.get_environment("LASTCOLONY_TEST_PROFILE")!=OS.get_user_data_dir().replace("\\","/") or "--v5" in OS.get_cmdline_user_args():
		printerr("FAIL use Test-V6.ps1 with a dedicated disposable profile")
		quit(2)
		return
	AudioServer.set_bus_mute(0,true)
	call_deferred("_start")

func _start():
	g=load("res://camp.tscn").instantiate()
	var generation:=6 if "--v6" in OS.get_cmdline_user_args() else (7 if "--v7" in OS.get_cmdline_user_args() else 8)
	g.store=g.Slot.new("user://v%d-soak-m.bin"%generation)
	g.dawn=g.Slot.new("user://v%d-soak-d.bin"%generation)
	g.recovery=g.Slot.new("user://v%d-soak-r.bin"%generation)
	root.add_child(g)
	current_scene=g
	root.gui_disable_input=true
	g._choose_menu("start")
	if g.defs.get("generation")!=generation or g.sim._version()!=generation:
		printerr("FAIL wrong ruleset")
		quit(3)
		return
	if generation>=8:
		g._post({"type":"build","kind":"garden","x":0,"z":9})
	else:
		g.action(KEY_R)
		g.council._choose(0)
	g._dispatch_loot(6,0,1)
	g.set_rate(2)
	var start:=Time.get_ticks_msec()
	for mark in [0,5,45,65,90,110,119,120,121,125,140,155,165]:
		while Time.get_ticks_msec()-start<mark*1000: await process_frame
		print("SOAK ",JSON.stringify({"s":mark,"elapsed_ms":Time.get_ticks_msec()-start,
			"tick":g.snap.tick,"day":g.snap.day,"minute":g.snap.minute,"status":g.snap.outcome,
			"nodes":get_node_count(),"memory":OS.get_static_memory_usage(),"fps":Engine.get_frames_per_second(),
			"orphan":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}))
		if mark==45: g.menu_action("save")
		if mark==90: g._set_language("en")
		if mark==125:
			var progress:bool=g.snap.opportunity.resolved
			if generation>=8:
				progress=g.snap.buildings.size()>1 and g.snap.buildings[1].ready and not g.snap.buildings[1].workers.is_empty() and not g.snap.opportunity.unlocked
			if g.snap.outcome!="playing" or g.speed!=2 or not progress or not g.snap.caches[0].empty:
				printerr("FAIL missing progress, search or play state")
				quit(4)
				return
			var previous:int=g.snap.tick
			g._show_menu(true)
			g._choose_menu("recovery")
			if g.snap.outcome!="playing" or g.speed!=0 or g.snap.tick<=0 or g.snap.tick>=previous:
				printerr("FAIL recovery did not restore an earlier playable state")
				quit(5)
				return
			g.set_rate(1)
	if g.speed!=1 or g.snap.outcome!="playing" or g.recovery.most_recent()<=0 or g.store.most_recent()<=0:
		printerr("FAIL missing saves or stopped simulation")
		quit(8)
		return
	print("PASS V%d real time, progress, salvage, checkpoint and restore"%generation)
	g._choose_menu("quit")
