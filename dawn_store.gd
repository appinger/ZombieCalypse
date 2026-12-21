extends "res://camp_store.gd"
## The longer founding phase and delayed offers use separate V8 slots.
const Data=preload("res://frontier_data.gd")
const MANUAL="user://camp-v8.save"
const DAWN="user://dawn-v8.save"
const RECOVERY="user://recovery-v8.save"

func _init(path:=MANUAL):
	super(path)

func identifier()->String: return "LC3D-CAMP-08"

func resume_candidates(slots:Array)->Array:
	var saves:=[]
	for source in slots:
		for path in [source.slot,source.slot+".bak"]:
			var payload:Dictionary=source.read(path)
			if payload.is_empty() or not payload.state.get("_tick") is int: continue
			saves.append({"path":path,"payload":payload,"time":FileAccess.get_modified_time(path)})
	# Filesystem times have second precision. Prefer the furthest progress on ties.
	saves.sort_custom(func(a,b):
		if a.time!=b.time: return a.time>b.time
		if a.payload.state._tick!=b.payload.state._tick: return a.payload.state._tick>b.payload.state._tick
		return a.payload.sequence>b.payload.sequence)
	return saves

func signature()->String:
	var base:=Data.fingerprint(true)
	if base.is_empty(): return ""
	for extra in ["highlands","dawn"]:
		var digest:=FileAccess.get_sha256("res://colony/%s.json"%extra)
		if digest.is_empty(): return ""
		base+=digest
	return base.sha256_text()
