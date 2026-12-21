extends "res://camp_store.gd"
## V7 slots keep both the original village positions and old work orders
## available through the V6 launcher.
const Data=preload("res://frontier_data.gd")
const MANUAL="user://camp-v7.save"
const DAWN="user://dawn-v7.save"
const RECOVERY="user://recovery-v7.save"

func _init(path:=MANUAL):
	super(path)

func identifier()->String: return "LC3D-CAMP-07"

func signature()->String:
	var base:=Data.fingerprint(true)
	var valley:=FileAccess.get_sha256("res://colony/highlands.json")
	return "" if base.is_empty() or valley.is_empty() else (base+valley).sha256_text()
