extends SceneTree
# Isolated construction-stage and dimensions check. With -- --render, also
# captures individual building portraits in the local QA folder.
class Site extends "res://play_buildings.gd":
	# Measure original batch transforms. The dummy headless backend returns
	# identity transforms when querying already-uploaded MultiMesh instances.
	var bounds:=AABB()

	func flush():
		for key in batches:
			var shape:Mesh=primitives[key.get_slice("/",0)]
			for element in batches[key]:
				bounds=bounds.merge(element[0]*shape.get_aabb())
		for key in triangles:
			for point in triangles[key][0]:
				bounds=bounds.expand(point)
		super.flush()

const HALF={"tent":Vector2(3,3),"cabin":Vector2(3,3),"lumber":Vector2(3,2.5),"garden":Vector2(3,2.5),"depot":Vector2(2.5,2.5),"tower":Vector2(3,2.5),"smith":Vector2(3,2.5)}
var HALF_WORK:=HALF.duplicate()
var view:=Camera3D.new()
var world:=Node3D.new()
var library:={}
var bad:=0

func _initialize():
	_run.call_deferred()

func _run():
	root.add_child(world)
	var sun:=DirectionalLight3D.new()
	world.add_child(sun)
	sun.rotation_degrees=Vector3(-36.,-51.,0.)
	sun.light_color=Color("ffe1b9")
	sun.light_energy=1.69
	sun.shadow_enabled=true
	var backdrop:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("31444c")
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("c9daef")
	env.ambient_light_energy=.54
	env.ssao_enabled=true
	env.ssao_radius=.5
	env.ssao_intensity=3.
	backdrop.environment=env
	world.add_child(backdrop)
	world.add_child(view)
	view.fov=31.
	var noise:=FastNoiseLite.new()
	noise.seed=731
	noise.frequency=.041
	var img:=noise.get_seamless_image(512,512)
	img.generate_mipmaps()
	var grain:=ImageTexture.create_from_image(img)
	for key in ["matte","steel","glow","grass","needles","leaves","ground","water","glass"]:
		var material:=ShaderMaterial.new()
		var file:String=key if key in ["ground","water","glass"] else "surfaces"
		material.shader=load("res://"+file+".gdshader")
		material.set_shader_parameter("grain",grain)
		if key=="steel": material.set_shader_parameter("metal",1.0)
		if key=="glow": material.set_shader_parameter("lamp",.69)
		library[key]=material
	var render:bool="--render" in OS.get_cmdline_user_args()
	if render: preload("res://field_materials.gd").install(library)
	var floor_mesh:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(42,42)
	floor_mesh.mesh=plane
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("868053")
	floor_mesh.material_override=mat
	world.add_child(floor_mesh)
	for key in ["kitchen","foundry","salvage","clinic","wind","mill","arsenal","fishery"]: HALF_WORK[key]=Vector2(12.,2.5) if key=="fishery" else Vector2(3,2.5)
	for kind in HALF_WORK:
		for stage in 6:
			var parent:=Node3D.new()
			world.add_child(parent)
			var model:=Site.new(parent,library,717)
			model.make(kind,stage>=4,stage,2 if stage==5 else 1)
			var bounds:=model.bounds
			var half:Vector2=HALF_WORK[kind]
			if bounds.size.length()<1. or absf(bounds.position.x)>half.x+.075 or bounds.end.x>half.x+.075 or absf(bounds.position.z)>half.y+.075 or bounds.end.z>half.y+.075:
				bad+=1
				push_error("%s stage %d exceeds bounds %s"%[kind,stage,bounds])
			if stage>=4:
				print(kind,": ",parent.get_child_count()," batches, ",bounds)
				if kind=="garden":
					var expected:=24 if stage==4 else 51
					assert(model.produce.instance_count==expected)
					for stock in [0,6,12]:
						model.set_stock(stock,12)
						assert(model.produce.visible_instance_count==roundi(float(expected)*stock/12.))
				if render:
					for light in model.lamp_points:
						var lamp:=OmniLight3D.new()
						lamp.position=light.p
						lamp.light_color=light.color
						lamp.light_energy=light.energy*.21
						lamp.omni_range=light.radius
						parent.add_child(lamp)
					view.position=Vector3(6.7,8.48,11.24)
					view.look_at(Vector3(0,2.24 if kind in ["cabin","tent"] else 1.56,0))
					for i in 5: await process_frame
					await RenderingServer.frame_post_draw
					var capture:=root.get_texture().get_image()
					capture.resize(854,534,Image.INTERPOLATE_LANCZOS)
					capture.save_png(ProjectSettings.globalize_path("res://.tools/structure-%s.png"%kind))
			parent.free()
	print("90 assemblies tested, %d invalid"%bad)
	quit(1 if bad else 0)
