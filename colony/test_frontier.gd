extends SceneTree
## Real commands only. Includes the original campaign's industry loop plus
## search, visibility, an extra tent, research, late raids and checkpoint loads.
const Sim=preload("res://colony/frontier.gd")
const Config=preload("res://frontier_data.gd")
const ORDER=[["garden",0,9],["lumber",-8,0],["cabin",8,1],["depot",16,3],["smith",8,-7],["tower",0,-9],["fishery",-9,-18],["salvage",1,18],["foundry",17,18],["kitchen",23,-6],["mill",24,2],["wind",6,-17],["clinic",-9,25],["arsenal",32,2],["lab",14,-11],["tent",10,21]]
var cfg:Dictionary
var sim
var seq:=0
var state:Dictionary
var flags:={}
var rounds:=0
var snapshots:={}
var seed_value:=731
var fixture:=false
var located:={}
var failure:=false

func _init():
	call_deferred("_run")

func cmd(command:Dictionary):
	seq+=1
	assert(sim.enqueue_command(state.tick,seq,command))

func station(i:int,j:int):
	if cfg.get("generation",5)>=7 and i<state.people.size() and state.people[i].station==j: return
	cmd({"type":"station","person":i,"site":j})

func _check()->bool:
	var copy=Sim.new()
	if not copy.initialize(731,cfg): return false
	var checkpoint:Dictionary=sim.export_state()
	if not copy.import_state(bytes_to_var(var_to_bytes(checkpoint))): return false
	if copy.read_snapshot()!=state:
		var s:Dictionary=copy.read_snapshot()
		for key in state:
			if s[key]!=state[key]: print("Snapshot mismatch: ",key)
		return false
	for t in 9:
		copy.step_tick()
		sim.step_tick()
	if copy.export_state()!=sim.export_state(): return false
	rounds+=1
	return true

func _capture(key:String):
	if not fixture or snapshots.has(key): return
	snapshots[key]=true
	var f:=FileAccess.open("user://v%d-qa-%s.bin"%[cfg.get("generation",5),key],FileAccess.WRITE)
	f.store_var(sim.export_state())
	f.close()

func _locate(row:Array)->Vector2i:
	var p:=Vector2i(row[1],row[2])
	if located.has(row[0]): return located[row[0]]
	var best:=-1
	var pick:=Vector2i(-200,-200)
	for rad in range(0,22):
		for z in range(p.y-rad,p.y+rad+1):
			for x in range(p.x-rad,p.x+rad+1):
				if maxi(absi(x-p.x),absi(z-p.y))!=rad: continue
				if sim._zone(row[0],x,z)=="":
					var score:=absi(x-p.x)+absi(z-p.y)
					if best<0 or score<best:
						best=score
						pick=Vector2i(x,z)
		if best>=0: break
	located[row[0]]=pick
	print("Plan ",row[0]," @ ",pick)
	return pick

func _fail(reason:String):
	printerr("FAIL ",reason)
	quit(1)

func _run():
	cfg=Config.current() if "--v6" in OS.get_cmdline_user_args() else Config.definitions()
	if "--v7" in OS.get_cmdline_user_args(): cfg=Config.next_valley()
	if "--v8" in OS.get_cmdline_user_args(): cfg=Config.dawn()
	sim=Sim.new()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed_value=int(arg.get_slice("=",1))
		if arg=="--snapshots": fixture=true
	if not sim.initialize(seed_value,cfg):
		_fail("initialize")
		return
	state=sim.read_snapshot()
	if state.day!=1 or state.people.size()!=8 or state.buildings.size()!=1 or state.caches.size()!=11:
		_fail("opening")
		return
	if "--idle" in OS.get_cmdline_user_args():
		for i in 115000:
			sim.step_tick()
			if sim.result!="playing": break
		state=sim.read_snapshot()
		print("Idle outcome ",state.outcome," tick ",state.tick)
		_capture("lost")
		quit(0 if state.outcome=="lost" and _check() else 1)
		return
	cmd({"type":"search","person":6,"cache":0})
	if "--aid" in OS.get_cmdline_user_args():
		cmd({"type":"aid"})
		if not cfg.has("dawn"): cmd({"type":"radio","id":"bruecke","choice":1})
	var old_day:=0
	var old_wave:=0
	var next_check:=0
	var hungry:=0
	var old_history:=0
	var request_drops:bool="--airmail" in OS.get_cmdline_user_args()
	var drops:=0
	while state.tick<115000 and state.outcome=="playing":
		if request_drops and state.get("airmail",{}).get("phase")=="offer":
			cmd({"type":"airmail","day":state.day,"pack":drops%2})
			drops+=1
		elif request_drops and state.get("airmail",{}).get("phase")=="landed":
			cmd({"type":"donate_crate","at":state.airmail.at})
		var n:int=state.buildings.size()
		if n<ORDER.size()+1:
			var row:Array=ORDER[n-1]
			var p:=_locate(row)
			var why:String=sim.can_build(row[0],p.x,p.y)
			if why=="": cmd({"type":"build","kind":row[0],"x":p.x,"z":p.y})
			elif state.day>7 and n<ORDER.size()+1:
				_fail(row[0]+why)
				return
		if state.caches[0].empty and not flags.has("school"):
			cmd({"type":"search","person":6,"cache":4})
			flags.school=true
		if state.caches[4].empty and not flags.has("home"):
			cmd({"type":"move","person":6,"point":Vector2i(0,5)})
			flags.home=true
		for site in state.buildings:
			if not site.ready: continue
			if not flags.has(site.id):
				flags[site.id]=true
				match site.kind:
					"garden": station(1,site.id)
					"lumber": station(5,site.id)
					"smith": station(0,site.id)
					"tower": station(7,site.id)
					"salvage": station(3,site.id)
					"foundry": station(8,site.id)
					"mill":
						# V7: keep one builder free by transferring the depot's
						# gatherer when the workshop opens.
						var stockroom:Array=state.buildings[4].workers
						station(stockroom[0] if cfg.get("generation",5)>=7 and not stockroom.is_empty() else 9,site.id)
					"arsenal": station(5,site.id)
					"fishery": station(4,site.id)
					"lab":
						station(4,site.id)
						cmd({"type":"research","action":"queue","id":"V2"})
						cmd({"type":"research","action":"queue","id":"A1"})
			if (site.kind in ["tent","tower","cabin","smith"] or (cfg.has("progression") and site.kind=="lumber")) and site.level==1 and not site.upgrading and state.wood>=state.catalog[site.kind].upgrade:
				cmd({"type":"upgrade","site":site.id})
			if site.kind=="tower" and site.level==2 and site.workers.size()==1 and not flags.has("posted"):
				cmd({"type":"upper","site":site.id})
				flags.posted=true
			if site.kind=="tower" and not site.lantern and state.stocks.parts>=2: cmd({"type":"lamp","site":site.id})
			if site.kind=="tower" and state.day>=5 and state.stocks.cells>0:
				for i in [6,7]:
					if state.people[i].guard.gear!=2 and state.people[i].rank>=3: cmd({"type":"equip","person":i})
		if state.day>=4 and not flags.has("fence") and state.wood>=12:
			cmd({"type":"barrier","kind":"fence","a":Vector2i(-3,14),"b":Vector2i(4,14),"flip":false})
			flags.fence=true
		if state.palisade and state.caches[4].empty and not flags.has("queue"):
			cmd({"type":"research","action":"queue","id":"B2"})
			flags.queue=true
		if sim.discovery.has("A1") and state.research.machines==0 and state.stocks.parts>=2 and state.stocks.steel>0:
			cmd({"type":"research","action":"install","id":"7"})
		if state.integrity<235 and state.wood>6 and state.stocks.parts>0: cmd({"type":"repair"})
		if state.day!=old_day or state.completed!=old_wave:
			print("Day ",state.day," @",state.tick," sites ",n," food ",state.food," wood ",state.wood," wave ",state.completed," HP ",state.integrity," kills ",state.kills," raids ",state.risk.checks," tech ",state.research.finished)
			old_day=state.day
			old_wave=state.completed
		if state.tick>=next_check or state.risk.checks!=old_history:
			next_check=state.tick+3200
			old_history=state.risk.checks
			if not _check():
				_fail("cold replay "+str(state.tick))
				return
		if state.day==7 and state.threats>=7: _capture("wave")
		if state.day==8: _capture("town")
		if state.day==15 and state.minute>=1200 and state.threats>=10: _capture("final")
		if state.risk.warning>0: _capture("warning")
		hungry=maxi(hungry,state.hungry)
		for t in 37: sim.step_tick()
		state=sim.read_snapshot()
	if request_drops:
		print("Supply flights ",drops)
		if drops!=cfg.airmail.days.size():
			_fail("missing airmail drops")
			return
	var replay:=_check()
	_capture("won")
	print("Result ",state.outcome," tick ",state.tick," kills ",state.kills," max hungry ",hungry," cold replays ",rounds," attacks ",state.risk.checks," B2 ",sim.discovery.has("B2")," lamp ",state.buildings[6].lantern)
	if state.outcome!="won" or state.completed!=7 or state.buildings.size()!=ORDER.size()+1 or not replay or not state.caches[4].empty or not state.buildings[6].lantern or not sim.discovery.has("B2") or hungry>0 or state.research.machines<1:
		_fail("objectives")
		return
	print("PASS frontier ",seed_value," machines ",state.research.machines)
	quit()
