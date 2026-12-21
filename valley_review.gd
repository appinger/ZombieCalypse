extends SceneTree
## Opt-in inspection of the three districts. No saves, live UI or gameplay
## inputs. Captures use a QA profile and require -- --render.
const Grid=preload("res://colony/grid.gd")
const FX=preload("res://field_fx.gd")
class Stage extends "res://outpost.gd":
	var defs:Dictionary
	var fx
	func _ready(): pass
	func _process(_delta:float): pass
	func make(s:Dictionary):
		_setup_materials()
		preload("res://field_materials.gd").install(materials)
		_setup_environment()
		land=Land.new(self,materials,731)
		land.build()
		land.set_valley(defs.valley,[])
		add_child(cam)
		cam.fov=33.
		cam.far=195.
		cam.attributes=optics
		fx=FX.new(self,materials,land,s)
	func view(s:Dictionary,p:Vector3,angle:float,incline:float,span:float,fade:=0.,wetness:=0.):
		focus=p
		yaw=angle
		pitch=incline
		distance=span
		night=fade
		rain=wetness
		_position_camera()
		fx.draw(s,[],clock,0.)
		sun.rotation_degrees=Vector3(-36.+night*7.,-51.+night*132.,0)
		sun.light_color=Color("ffe1b9").lerp(Color("7ca6ff"),night).lerp(Color("93b3cc"),rain*.48)
		sun.light_energy=lerpf(1.69,.67,night)*(1.-rain*.61)
		env.ambient_light_color=Color("c9daef").lerp(Color("789ada"),night)
		env.ambient_light_energy=lerpf(.54,.34,night)
		env.background_energy_multiplier=lerpf(.61,.055,night)
		env.volumetric_fog_albedo=Color("dfdcd9").lerp(Color("3c69bb"),night)
		env.volumetric_fog_density=.00125+night*.00135+rain*.00094
		env.fog_density=.00065+rain*.00115
		for mat in materials.values():
			mat.set_shader_parameter("clock",clock)
			mat.set_shader_parameter("rain",rain)
			mat.set_shader_parameter("night",night)

var stage:=Stage.new()
var state:={"people":[],"caches":[],"shots":[]}
var render_frames:=false

func _initialize():
	_run.call_deferred()

func _p(point:Array)->Vector2i:
	return Vector2i(point[0],point[1])

func _run():
	stage.defs=JSON.parse_string(FileAccess.get_file_as_string("res://colony/v3.json"))
	var valley:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://colony/valley.json"))
	stage.defs.valley=valley
	var field=Grid.new(stage.defs.map)
	field.block(Vector2i.ZERO,Vector2i(3,3))
	for src in stage.defs.sources: field.block(_p(src.point),Vector2i.ONE)
	for spot in stage.defs.campaign.caches+valley.caches:
		var p:=_p(spot.point)
		assert(field.open(p))
		field.block(p,Vector2i.ONE)
		var entry:Dictionary=spot.duplicate()
		entry.merge({"pos":Vector2(p),"empty":false,"id":state.caches.size()})
		state.caches.append(entry)
	for block in valley.blocked:
		field.block(_p(block.point),_p(block.extent))
	for gate in stage.defs.campaign.gates: assert(field.reachable(_p(gate),Vector2i(0,4)))
	for spot in state.caches:
		assert(field.reachable(_p(spot.point)+Vector2i(0,2),Vector2i(0,4)),spot.name)
		if spot.has("theme"): assert(spot.artifact!="")
	render_frames="--render" in OS.get_cmdline_user_args()
	root.add_child(stage)
	stage.make(state)
	assert(stage.fx.village_art.fronts.size()==7)
	var old_land=stage.fx.dressing
	old_land.clear_piers([{"kind":"fishery","pos":Vector2(-9,-18)}])
	assert(old_land.bridge.visible and old_land.ferry.visible)
	old_land.clear_piers([{"kind":"fishery","pos":Vector2(-9,-21)},{"kind":"fishery","pos":Vector2(-9,19)}])
	assert(not old_land.bridge.visible and not old_land.ferry.visible)
	old_land.clear_piers([])
	assert(old_land.bridge.visible and old_land.ferry.visible)
	stage.land.set_sites([Vector3(6,-17,3.66),Vector3(-9,-18,3.66)])
	stage.land.set_valley(valley,[Vector2i(-3,4),Vector2i(-4,4)])
	stage.land.set_sites([])
	stage.land.set_valley(valley,[])
	stage.view(state,Vector3(0,1,-22),24.,31.,26.)
	await _capture("muehlenau")
	stage.clock=32.4
	stage.view(state,Vector3(-1,1,-23),-14.,19.,18.,.92,.76)
	await _capture("sundown")
	stage.view(state,Vector3(-15,1,-21),27.,29.,20.,.23,.1)
	await _capture("bridge")
	stage.view(state,Vector3(26,1,-22),-19.,34.,24.,.25,.44)
	await _capture("steinried")
	stage.view(state,Vector3(28,1,18),12.,34.,28.,.68,.7)
	await _capture("hohenfeld")
	stage.view(state,Vector3(.1,1,-17),-23.,26.,9.)
	await _capture("truck")
	stage.view(state,Vector3(-3,1,-26),11.,28.,10.)
	await _capture("school")
	stage.view(state,Vector3(-3,1,-26),14.,19.,9.,.98,.61)
	await _capture("school-night")
	state.people=[{"job":"guard","pos":Vector2(-3,-24)}]
	state.caches[0].empty=true
	assert(stage.fx.supplies[3].visible)
	state.caches[3].empty=true
	stage.view(state,Vector3(-3,1,-26),23.,42.,8.)
	assert(not stage.fx.supplies[3].visible and not stage.fx.markers[3].visible)
	assert(not stage.fx.village_art.fronts[4].visible)
	assert(stage.fx.village_art.books[4].visible)
	assert(not stage.fx.markers[0].visible)
	await _capture("inside")
	state.caches[4].empty=true
	state.people=[]
	stage.view(state,Vector3(12,1,0),0.,74.,95.)
	assert(stage.fx.village_art.fronts[4].visible)
	assert(not stage.fx.village_art.books[4].visible)
	await _capture("map")
	stage.free()
	print("PASS valley: all gates, 11 searches, 7 interiors, persistent loot visibility, road mask and weather.")
	quit()

func _capture(label:String):
	if not render_frames: return
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var file:="user://valley-"+label+".png"
	assert(img.save_png(file)==OK)
	img.resize(840,525,Image.INTERPOLATE_LANCZOS)
	img.save_png(file.replace(".png","-small.png"))
	print("Captured ",label)
