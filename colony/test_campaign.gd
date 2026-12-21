extends SceneTree
const Sim=preload("res://colony/campaign.gd")
const ORDER=[["garden",0,9],["lumber",-8,0],["cabin",8,1],["depot",16,3],["smith",8,-7],["tower",0,-9],["fishery",-9,-18],["salvage",1,18],["foundry",17,18],["kitchen",24,-6],["mill",24,2],["wind",6,-17],["clinic",-9,25],["arsenal",32,2]]
var cfg:Dictionary
var sim
var seq:=0
var state:Dictionary
var flags:={}
var rounds:=0
var snapshots:={}
var seed_value:=731

func cmd(command:Dictionary):
	seq+=1
	assert(sim.enqueue_command(state.tick,seq,command))

func station(i:int,j:int):
	cmd({"type":"station","person":i,"site":j})

func _check():
	var copy:=Sim.new()
	assert(copy.initialize(731,cfg))
	var checkpoint:Dictionary=sim.export_state()
	assert(copy.import_state(bytes_to_var(var_to_bytes(checkpoint))),"cold load "+str(state.tick))
	assert(copy.read_snapshot()==state)
	for t in 9:
		copy.step_tick()
		sim.step_tick()
	assert(copy.export_state()==sim.export_state(),"replay "+str(state.tick))
	rounds+=1

func _init():
	cfg=JSON.parse_string(FileAccess.get_file_as_string("res://colony/v3.json"))
	sim=Sim.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed_value=int(arg.get_slice("=",1))
	assert(sim.initialize(seed_value,cfg))
	state=sim.read_snapshot()
	assert(state.day==1 and state.people.size()==8 and state.buildings.size()==1)
	assert(state.locks.arsenal!="")
	cmd({"type":"search","person":6,"cache":0})
	var old_day:=0
	var old_wave:=0
	var old_count:=0
	var top:=false
	var lower:=false
	var seen_sleep:=false
	var seen_split:=false
	var seen_fish:=false
	var next_check:=0
	var hungry:=0
	while state.tick<115000 and state.outcome=="playing":
		var n:int=state.buildings.size()
		if n<ORDER.size()+1:
			var row:Array=ORDER[n-1]
			var why:String=sim.can_build(row[0],row[1],row[2])
			if why=="":
				cmd({"type":"build","kind":row[0],"x":row[1],"z":row[2]})
			elif state.day>6 and n<15: assert(false,row[0]+why)
		for site in state.buildings:
			if not site.ready: continue
			if not flags.has(site.id):
				flags[site.id]=true
				match site.kind:
					"garden": station(1,site.id)
					"lumber": station(5,site.id)
					"smith": station(0,site.id)
					"tower":
						station(3,site.id)
						station(6,site.id)
						station(7,site.id)
					"salvage": station(3,site.id)
					"foundry": station(8,site.id)
					"mill": station(9,site.id)
					"arsenal": station(5,site.id)
					"fishery": station(4,site.id)
					"clinic": pass
			if site.kind in ["tent","tower","cabin","smith"] and site.level==1 and not site.upgrading and state.wood>=state.catalog[site.kind].upgrade:
				cmd({"type":"upgrade","site":site.id})
			if site.kind=="tower" and site.level==2 and site.workers.size()==1 and not flags.has("posted"):
				station(7,site.id)
				flags.posted=true
			if site.kind=="tower" and state.day>=5 and state.stocks.cells>0:
				for i in [6,7]:
					if state.people[i].guard.gear!=2 and state.people[i].rank>=3: cmd({"type":"equip","person":i})
			if site.kind=="tower" and state.day==5 and site.workers.size()==2:
				cmd({"type":"move","person":6,"point":Vector2i(0,5)})
		var unit:Dictionary=state.people[7]

		if state.integrity<235 and state.wood>6 and state.stocks.parts>0: cmd({"type":"repair"})
		if state.day!=old_day or state.completed!=old_wave:
			print("Day ",state.day," @",state.tick," sites ",n," stock ",state.stocks," food ",state.food," wood ",state.wood," wave ",state.completed," HP ",state.integrity," XP ",state.people[6].rank,",",unit.rank," kills ",state.kills)
			old_day=state.day
			old_wave=state.completed
		if state.tick>=next_check or state.zombies.size()!=old_count and not state.shots.is_empty():
			next_check=state.tick+1827
			_check()
		old_count=state.zombies.size()
		if flags.has(6):
			assert(3 not in state.buildings[6].workers)
			top=top or (unit.posted and unit.guard.deck==1 and unit.reach>=26)
			lower=lower or (state.people[6].posted and state.people[6].guard.deck==0 and state.people[6].reach>=19)
		for p in state.people:
			seen_sleep=seen_sleep or p.state=="sleep"
			seen_split=seen_split or p.state=="split"
			seen_fish=seen_fish or p.get("pier",0.)==1.
			if p.state=="split": _capture("split")
			if p.get("pier",0.)==1.: _capture("fishing")
		if unit.posted and state.people[6].posted: _capture("tower")
		if state.day==7 and state.threats>=7: _capture("wave")
		if state.day==8: _capture("town")
		if state.day==15 and state.threats>=12: _capture("final")
		hungry=maxi(hungry,state.hungry)
		for t in 37: sim.step_tick()
		state=sim.read_snapshot()
	_check()
	print("Result ",state.outcome," tick ",state.tick," kills ",state.kills," max hungry ",hungry," cold replays ",rounds)
	assert(state.outcome=="won" and state.completed==7 and state.buildings.size()==15)
	assert(state.caches[0].empty and state.stocks.battery==0 and state.stocks.charge>0)
	assert(seen_split and seen_sleep and seen_fish and lower and top)
	assert(state.people[7].guard.gear==2)
	print("PASS campaign ",seed_value)
	quit()

func _capture(key:String):
	if not "--snapshots" in OS.get_cmdline_user_args() or snapshots.has(key): return
	snapshots[key]=true
	var f:=FileAccess.open("user://v3-qa-"+key+".bin",FileAccess.WRITE)
	f.store_var(sim.export_state())
	f.close()
