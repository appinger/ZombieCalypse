extends SceneTree
## CPU-only repeatable comparison. Prepare an isolated APPDATA with the normal
## test_frontier.gd -- --v8 --snapshots --seed=731 town fixture. Pass --v7
## here and to the campaign test to check the previous large map as well.
## No production save is opened. Never treat these times as rendering FPS.
const Data=preload("res://frontier_data.gd")
const Timed=preload("res://valley_load_review.gd").TimedColony
const WARMUP:=12
const TICKS:=120

func _init():
	call_deferred("_test")

func _summary(times:Array)->Dictionary:
	times.sort()
	return {"median_ms":times[times.size()/2],"p95_ms":times[times.size()*95/100]}

func _measure(cfg:Dictionary,state:Dictionary,count:int)->Dictionary:
	var colony:=Timed.new()
	if not colony.initialize(731,cfg) or not colony.import_state(state.duplicate(true)):
		return {}
	if not colony.populate(count): return {}
	var digest:=HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var samples:=[]
	for i in WARMUP+TICKS:
		colony.step_tick()
		if i<WARMUP: continue
		# Include an exact snapshot and unmodified gameplay state in the
		# comparison checksum. Hashing stays outside both timed sections.
		if (i-WARMUP)%3==2:
			var start:=Time.get_ticks_usec()
			var view:=colony.read_snapshot()
			samples.append((Time.get_ticks_usec()-start)*.001)
			if view.threats!=count or view.outcome!="playing": return {}
			digest.update(var_to_bytes(view.zombies))
			digest.update(var_to_bytes(view.research.bearing))
			digest.update(var_to_bytes(colony.export_state()))
	return {"actors":count,"version":cfg.generation,"ticks":TICKS,
		"tick":_summary(colony.tick_ms.slice(WARMUP)),"snapshot":_summary(samples),
		"digest":digest.finish().hex_encode()}

func _test():
	var v7:="--v7" in OS.get_cmdline_user_args()
	var cfg:=Data.next_valley() if v7 else Data.dawn()
	var path:="user://v7-qa-town.bin" if v7 else "user://v8-qa-town.bin"
	var f:=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>2097152:
		printerr("Generate ",path," in a test profile with colony/test_frontier.gd before this benchmark.")
		quit(1)
		return
	var town=f.get_var()
	f.close()
	if not town is Dictionary:
		quit(1)
		return
	for n in [100,500]:
		var result:=_measure(cfg,town,n)
		if result.is_empty():
			printerr("FAIL incompatible fixture or unexpected crowd size: ",n)
			quit(1)
			return
		print("CROWD ",JSON.stringify(result))
	quit()
