extends "res://play_structure_review.gd"
## V5 structure tests. In render mode, also exercise real material shaders
## and save inspection frames to the isolated local QA directory.
const CASES:=["tent","cabin","tower","lab","garden","lumber","depot","smith","clinic","mill","kitchen","fishery","foundry","salvage","arsenal"]
const AUTOMATIC:=["lumber","clinic","mill","kitchen","fishery","foundry","salvage","arsenal"]
var failures:Array[String]=[]
var sun:DirectionalLight3D
var environment:Environment
var render:=false
var total:=0

func _init_render():
	sun=DirectionalLight3D.new()
	world.add_child(sun)
	sun.rotation_degrees=Vector3(-36.,-51.,0.)
	sun.shadow_enabled=true
	var backdrop:=WorldEnvironment.new()
	environment=Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("31444c")
	environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ssao_enabled=true
	environment.ssao_radius=.75
	environment.ssao_intensity=3.
	environment.glow_enabled=true
	environment.glow_intensity=.52
	backdrop.environment=environment
	world.add_child(backdrop)
	world.add_child(view)
	view.fov=29.
	var noise:=FastNoiseLite.new()
	noise.seed=731
	noise.frequency=.041
	var img:=noise.get_seamless_image(512,512)
	img.generate_mipmaps()
	var grain:=ImageTexture.create_from_image(img)
	for key in library:
		var material:ShaderMaterial=library[key]
		material.shader=load("res://"+("glass" if key=="glass" else "surfaces")+".gdshader")
		material.set_shader_parameter("grain",grain)
		if key=="steel": material.set_shader_parameter("metal",1.0)
		if key=="glow": material.set_shader_parameter("lamp",.69)
	library.ground.shader=preload("res://ground.gdshader")
	preload("res://field_materials.gd").install(library)
	var floor_mesh:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(42,42)
	floor_mesh.mesh=plane
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("7d714f")
	floor_mesh.material_override=mat
	world.add_child(floor_mesh)

func _check(condition:bool,problem:String):
	if not condition:
		failures.append(problem)
		push_error(problem)

func _capture(site:Site,kind:String,id:int,level:int,night:float):
	sun.light_energy=lerpf(1.69,.67,night)
	sun.light_color=Color("ffe1b9").lerp(Color("7ca6ff"),night)
	environment.ambient_light_color=Color("c9daef").lerp(Color("789ada"),night)
	environment.ambient_light_energy=lerpf(.54,.34,night)
	var effects
	if kind=="tent" and id==0:
		effects=preload("res://atmosphere.gd").new(site,site.HEARTH)
		effects.animate(1.3,0.)
	for mat in library.values():
		mat.set_shader_parameter("night",night)
		mat.set_shader_parameter("clock",1.3)
	for light in site.lamp_points:
		var lamp:=OmniLight3D.new()
		lamp.position=light.p
		lamp.light_color=light.color
		lamp.light_energy=light.energy*(.19+night*1.35)
		lamp.omni_range=light.radius
		lamp.omni_attenuation=light.get("attenuation",1.45)
		lamp.shadow_enabled=light.get("shadow",false)
		if lamp.shadow_enabled: lamp.light_size=.236
		site.root.add_child(lamp)
	view.position=Vector3(6.6,8.51,13.43)
	var focus:=Vector3(0,1.81,0)
	if kind=="tower":
		view.position*=1.35
		focus.y=3.92
	if kind in ["lab","cabin"]: focus.y=2.416
	if kind=="lab":
		focus.y=2.885
		view.position*=1.143
	if kind=="tent": view.position=Vector3(6.7,10.43,14.57)
	if kind=="garden": focus.y=.824
	view.look_at(focus)
	site.animate_life(1.3,night,{"status":"In Betrieb"})
	site.animate_work(1.3,true)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	image.resize(810,506,Image.INTERPOLATE_LANCZOS)
	var path:=ProjectSettings.globalize_path("res://.tools/buildings-qa/%s-%d-%d.png"%[kind,id,level])
	_check(image.save_png(path)==OK,path)

func _check_art(site:Site,kind:String,id:int,level:int,properties:Dictionary):
	var active:={"status":"In Betrieb"}
	var inactive:={"status":"Bereit"}
	if kind=="lab": active.running=false
	var label:="%s %d #%d"%[kind,level,id]
	var b:=site.bounds
	var half:Vector2=HALF.get(kind,Vector2(12.,2.5) if kind=="fishery" else Vector2(3,2.5))
	_check(b.size.length()>1. and b.position.x>=-half.x-.075 and b.end.x<=half.x+.075 and b.position.z>=-half.y-.075 and b.end.z<=half.y+.075,label+" bounds "+str(b))
	if kind=="tent":
		var sources:=site.lamp_points.filter(func(p):return p.get("shadow",false))
		_check(sources.size()==int(id==0),label+" hearth count")
		if id==0 and sources.size():
			_check(sources[0].radius>6. and sources[0].attenuation<1.,label+" firelight")
		_check((site.living.aerial!=null)==(id==0),label+" unique HQ aerial")
		if id==0 and site.living.aerial:
			site.animate_life(1.,.04,{"radio_active":false})
			var prior:Transform3D=site.living.aerial.transform
			_check(not site.living.stream.visible,label+" idle radio")
			site.animate_life(1.,.04,{"radio_active":true})
			_check(site.living.stream.visible and prior!=site.living.aerial.transform,label+" received message")
			var pulse:Transform3D=site.living.pulse.transform
			site.animate_life(1.,.04,{"radio_active":true})
			_check(pulse==site.living.pulse.transform,label+" paused radio")
			site.animate_life(1.37,.04,{"radio_active":true})
			_check(pulse!=site.living.pulse.transform,label+" animated pulse")
	if kind=="garden":
		_check(site.living.wheel!=null and site.living.crank!=null,label+" irrigation")
		if site.living.wheel and site.living.crank:
			site.animate_life(.337,0.,active)
			var height:float=site.living.crank.position.y
			site.animate_life(1.211,0.,active)
			_check(absf(height-site.living.crank.position.y)>.001,label+" crank follows axle")
	if site.living.working_rotor:
		site.animate_life(1.,.4,{"present":1,"running":true,"status":"In Betrieb"})
		var phase:Transform3D=site.living.wheel.transform
		site.animate_life(1.648,.4,{"present":0,"running":false,"status":"Wartet"})
		_check(site.living.wheel.transform==phase,label+" paused rotor")
		site.animate_life(1.648,.4,{"present":1,"running":true,"status":"In Betrieb"})
		_check(site.living.wheel.transform!=phase,label+" working rotor")
	if kind=="cabin":
		_check(site.shutters.size()==2,label+" shutters")
		if site.shutters.size()==2:
			site.animate_life(2.,0.,active)
			var open:Transform3D=site.shutters[0].transform
			var yaw:float=site.living.vane.rotation.y
			site.animate_life(2.,1.,active)
			_check(open!=site.shutters[0].transform,label+" shutter animation")
			_check(site.living.vane.rotation.y==yaw,label+" frozen weather vane")
			site.animate_life(2.411,1.,active)
			_check(site.living.vane.rotation.y!=yaw,label+" working weather vane")
	if kind=="tower":
		_check((site.beacon!=null)==properties.lantern,label+" beacon")
		_check(site.lamp_points.size()==level+int(properties.lantern),label+" lamps")
	if kind=="salvage":
		site.animate_work(.253,true)
		var height:=site.magnet.position.y
		site.animate_work(.999,false)
		_check(site.magnet.position.y==height,label+" idle lift")
		site.animate_work(1.122,true)
		_check(site.magnet.position.y>height and is_equal_approx(site.lift_cable.scale.y+site.magnet.position.y,site.lift_cable.position.y),label+" taut lift_cable")
	if properties.automated or kind=="lab":
		var part:Node3D=site.dish_mount if kind=="lab" else site.flywheel
		_check(is_instance_valid(part),label+" machine")
		if part:
			site.animate_life(1.,.51,active)
			var initial:=part.transform
			site.animate_life(1.,.51,active)
			_check(initial==part.transform,label+" frozen time")
			site.animate_life(2.,.51,active)
			_check(initial!=part.transform,label+" working")
			var stop:=part.transform
			site.animate_life(4.,.51,inactive)
			_check(stop==part.transform and not site.indicator.visible,label+" idle")
	total+=1

func _run():
	root.add_child(world)
	for key in ["matte","steel","glow","grass","needles","leaves","ground","water","glass"]:
		library[key]=ShaderMaterial.new()
	render="--render" in OS.get_cmdline_user_args()
	if render: _init_render()
	else: view.free()
	for kind in CASES:
		for id in (12 if kind=="cabin" else 3):
			for level in [1,2]:
				var parent:=Node3D.new()
				world.add_child(parent)
				var site:=Site.new(parent,library,639+id)
				var properties:={"id":id,"lantern":kind=="tower" and id>0,"automated":kind in AUTOMATIC and id>0}
				site.make(kind,true,3+level,level,properties)
				_check_art(site,kind,id,level,properties)
				if render and ((id==0 and kind=="tent") or (id==1 and kind!="tent") or (id==2 and kind=="cabin")):
					await _capture(site,kind,id,level,1. if kind in ["tent","tower"] or id==2 else 0.)
				parent.free()
	print("V5 architecture: %d assemblies, %d failures."%[total,failures.size()])
	quit(0 if failures.is_empty() else 1)
