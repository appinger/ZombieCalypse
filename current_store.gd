extends "res://camp_store.gd"
## New campaign rules and world coordinates require their own envelopes.
const Data=preload("res://frontier_data.gd")
const MANUAL="user://camp-v6.save"
const DAWN="user://dawn-v6.save"
const RECOVERY="user://recovery-v6.save"

func _init(path:=MANUAL):
	super(path)

func identifier()->String: return "LC3D-CAMP-06"
func signature()->String: return Data.fingerprint(true)
