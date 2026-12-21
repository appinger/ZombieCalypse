extends "res://camp_store.gd"
const Data=preload("res://frontier_data.gd")
const MANUAL="user://camp-v5.save"
const DAWN="user://dawn-v5.save"
const RECOVERY="user://recovery-v5.save"

func _init(path:=MANUAL):
	super(path)

func identifier()->String: return "LC3D-CAMP-05"
func signature()->String: return Data.fingerprint()
