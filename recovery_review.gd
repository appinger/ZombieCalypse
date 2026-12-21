extends SceneTree
## Headless integration check. Install private slots before camp._ready() so
## even the initial menu never inspects the player's saves.
class QuietLog extends "res://session_log.gd":
	func begin() -> void: pass

var checks:=0
var valid:=true

func _init():
	call_deferred("_run")

func _check(ok:bool,what:String):
	checks+=1
	if not ok:
		valid=false
		printerr("CHECK FAILED: ",what)

func _button(g,action:String)->Button:
	for button in g.menu.actions:
		if button.visible and button.get_meta("action","")==action: return button
	return null

func _corrupt(path:String):
	var file:=FileAccess.open(path,FileAccess.READ_WRITE)
	if not file:
		_check(false,"open test file for checksum damage")
		return
	var first:=file.get_8()
	file.seek(0)
	file.store_8(first^1)
	file.close()

func _checkpoint(g,seconds:float):
	g._checkpoint(seconds)
	g._finish_checkpoint()

func _exercise(g)->bool:
	var latest:String=g.recovery.slot
	var backup:=latest+".bak"
	_check(_button(g,"recovery")==null,"empty recovery slot hidden")
	g._choose_menu("start")
	_check(g.store.write(g.sim,g.sequence),"manual fixture")
	g._advance_sim(.25)
	_check(g.dawn.write(g.sim,g.sequence),"dawn fixture")
	var manual_sha:=FileAccess.get_sha256(g.store.slot)
	var dawn_sha:=FileAccess.get_sha256(g.dawn.slot)
	_check(manual_sha!=dawn_sha,"manual and dawn states differ")

	g._post({"type":"search","person":6,"cache":0})
	var first:Dictionary=g.sim.export_state()
	var sequence:int=g.sequence
	g.set_rate(4)
	_checkpoint(g,29.)
	g.set_rate(0)
	_checkpoint(g,60.)
	_check(not FileAccess.file_exists(latest),"only active real seconds count")
	g.set_rate(1)
	_checkpoint(g,1.)
	_check(g.recovery.read().get("state")==first,"first checkpoint at 30 seconds")
	_check(not FileAccess.file_exists(backup),"no previous checkpoint yet")
	g._advance_sim(.25)
	var second:Dictionary=g.sim.export_state()
	_checkpoint(g,30.)
	_check(second!=first and g.recovery.read().get("state")==second,"second checkpoint")
	_check(g.recovery.read(backup).get("state")==first,"backup keeps pending order")
	if not valid: return false

	# A later command must not leak its sequence number into either reload.
	g._post({"type":"search","person":7,"cache":1})
	g._advance_sim(.25)
	var future:Dictionary=g.sim.export_state()
	_checkpoint(g,29.)
	g._show_menu(true)
	var button:=_button(g,"recovery")
	_check(button!=null,"pause action recovery")
	if not button: return false
	button.pressed.emit()
	_check(g.menu.visible and _button(g,"cancel")!=null and _button(g,"recovery")!=null,
		"pause requires confirmation before replacing progress")
	g.menu.back()
	_check(g.menu.visible and _button(g,"resume")!=null and g.sim.export_state()==future,
		"cancel returns to pause without loading")
	g.menu.back()
	_check(not g.menu.visible and g.speed==1,"back resumes game")
	g._show_menu(false)
	for id in ["start","assisted","load","dawn","recovery","quit"]:
		_check(_button(g,id)!=null,"title action "+id)
	g._choose_menu("recovery")
	_check(g.speed==0 and not g.menu.visible and g.hud.visible,"recovery opens paused")
	_check(g.sim.export_state()==second and g.sequence==sequence,"latest state selected")
	_checkpoint(g,60.)
	g.set_rate(1)
	g._post({"type":"search","person":7,"cache":1})
	g._advance_sim(.25)
	_check(g.sim.export_state()==future,"same simulation after loading")
	_checkpoint(g,1.)
	_check(g.recovery.read().get("state")==second and g.recovery.read(backup).get("state")==first,
		"load resets elapsed checkpoint time")

	_corrupt(latest)
	_check(g.recovery.read().is_empty(),"damaged checksum rejected")
	g._show_menu(false)
	_check(_button(g,"recovery")!=null,"backup still selectable")
	g._choose_menu("recovery")
	_check(g.speed==0 and g.sim.export_state()==first and g.sequence==sequence,"paused fallback")
	g.set_rate(1)
	g._advance_sim(.25)
	_check(g.sim.export_state()==second,"pending order replays from backup")
	_corrupt(backup)
	g._show_menu(false)
	_check(_button(g,"recovery")==null,"two damaged copies hidden")
	if g.release==8: _exercise_continue(g)
	_check(FileAccess.get_sha256(g.store.slot)==manual_sha and not FileAccess.file_exists(g.store.slot+".bak"),
		"manual slot untouched")
	_check(FileAccess.get_sha256(g.dawn.slot)==dawn_sha and not FileAccess.file_exists(g.dawn.slot+".bak"),
		"dawn slot untouched")
	return valid

func _exercise_continue(g):
	g._choose_menu("resume")
	_check(g._restore(g.store,true) and g.speed==0 and g.sim.export_state()==g.dawn.read().state,
		"continue skips damaged checkpoints and selects the newer dawn over manual")
	var count:int=g.snap.buildings.size()
	g.set_rate(1)
	g._post({"type":"build","kind":"garden","x":0,"z":9})
	g._advance_sim(.1)
	_checkpoint(g,.1)
	var built:Dictionary=g.sim.export_state()
	_check(g.snap.buildings.size()==count+1 and g.recovery.read().get("state")==built,
		"new construction saved without waiting 30 seconds")
	g._post({"type":"build","kind":"garden","x":0,"z":9})
	g._advance_sim(.1)
	_checkpoint(g,.1)
	_check(g.recovery.read().get("state")==built,"rejected placement leaves checkpoint intact")
	_check(g.recovery.write_state({"_tick":g.snap.tick},g.sequence,PackedByteArray()),
		"fixture with good checksum but incomplete simulation")
	_check(g._restore(g.store,true) and g.speed==0 and g.sim.export_state()==built,
		"continue finds the playable backup after import failure")

func _run():
	var path:=ProjectSettings.globalize_path("user://recovery-review-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	if DirAccess.make_dir_absolute(path)!=OK:
		printerr("Cannot create private recovery test folder")
		quit(1)
		return
	var g=load("res://camp.tscn").instantiate()
	g.session_log=QuietLog.new()
	g.store=g.Slot.new(path.path_join("manual.save"))
	g.dawn=g.Slot.new(path.path_join("dawn.save"))
	g.recovery=g.Slot.new(path.path_join("recovery.save"))
	root.add_child(g)
	g.set_process(false)
	g.qa=true
	var passed:=_exercise(g)
	g.free()
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(name))
	if DirAccess.remove_absolute(path)!=OK:
		printerr("Failed to clean recovery test folder")
		passed=false
	print("PASS" if passed else "FAIL"," recovery checks ",checks)
	quit(0 if passed else 1)
