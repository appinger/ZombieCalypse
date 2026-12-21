extends RefCounted
## Isolated quick slot, including pending player orders. No legacy slots read.
const MAGIC="LC3D-CAMP-03"
const FILE="user://camp-v3.save"
const LIMIT=2097152
const CATALOG="res://colony/v3.json"
var slot:String

func _init(path:=FILE):
	slot=ProjectSettings.globalize_path(path)

func identifier()->String: return MAGIC
func signature()->String: return FileAccess.get_sha256(CATALOG)

func most_recent()->int:
	var modified:=0
	for path in [slot,slot+".bak"]:
		if FileAccess.file_exists(path) and not read(path).is_empty():
			modified=maxi(modified,FileAccess.get_modified_time(path))
	return modified

func write(sim,sequence:int,wear:=PackedByteArray())->bool:
	return write_state(sim.export_state(),sequence,wear)

# Only the caller samples the live simulation. A checkpoint writer receives
# this private export and never accesses presentation or simulation state.
func write_state(state:Dictionary,sequence:int,wear:PackedByteArray)->bool:
	var fingerprint:=signature()
	if fingerprint.is_empty(): return false
	var data:=var_to_bytes({"id":identifier(),"sequence":sequence,"config":fingerprint,"state":state,"wear":wear})
	if data.size()+32>LIMIT: return false
	var f:=FileAccess.open(slot+".tmp",FileAccess.WRITE)
	if not f: return false
	f.store_buffer(digest(data))
	f.store_buffer(data)
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	if not ok or read(slot+".tmp").is_empty(): return false
	var prev:=slot+".bak"
	if FileAccess.file_exists(slot) and not read(slot).is_empty():
		if FileAccess.file_exists(prev) and DirAccess.remove_absolute(prev)!=OK: return false
		if DirAccess.rename_absolute(slot,prev)!=OK: return false
	elif FileAccess.file_exists(slot) and DirAccess.remove_absolute(slot)!=OK: return false
	if DirAccess.rename_absolute(slot+".tmp",slot)==OK: return true
	if FileAccess.file_exists(prev): DirAccess.rename_absolute(prev,slot)
	return false

func digest(buf:PackedByteArray)->PackedByteArray:
	var sha:=HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(buf)
	return sha.finish()

func read(file_name:="")->Dictionary:
	var path:=slot if file_name.is_empty() else file_name
	if not FileAccess.file_exists(path): return {}
	var f:=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<33 or f.get_length()>LIMIT: return {}
	var hash_bytes:=f.get_buffer(32)
	var body:=f.get_buffer(f.get_length()-32)
	if digest(body)!=hash_bytes: return {}
	var parsed=bytes_to_var(body)
	if not parsed is Dictionary or parsed.get("id")!=identifier() or parsed.get("config")!=signature(): return {}
	if not parsed.get("state") is Dictionary or not parsed.get("sequence") is int or parsed.sequence<0: return {}
	return parsed
