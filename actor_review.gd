extends SceneTree
# Isolated presentation smoke test. Run with --script actor_review.gd.
# -- --portraits additionally captures renders in the local QA directory.
class Ground:
	func height(x:float,z:float)->float:
		return .017*sin(.73*x)*cos(.6*z)

func _initialize():
	run.call_deferred()

var camera:=Camera3D.new()
var world:=Node3D.new()
var troupe
var checks:=0

func person(id:int)->Dictionary:
	return {"id":id,"pos":Vector2(id*1.35,0.),"direction":Vector2(0,1),"walking":false,
		"name":"P"+str(id),"state":"idle","cargo":"","amount":0,"job":"auto","task":""}

func run():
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
	world.add_child(camera)
	camera.fov=31.
	camera.near=.04
	var noise:=FastNoiseLite.new()
	noise.seed=731
	noise.frequency=.041
	noise.fractal_octaves=6
	noise.fractal_gain=.6
	var img:=noise.get_seamless_image(512,512)
	img.generate_mipmaps()
	var material:=ShaderMaterial.new()
	material.shader=preload("res://character.gdshader")
	material.set_shader_parameter("grain",ImageTexture.create_from_image(img))
	var town:=preload("res://geometry.gd").new(world,{"matte":material},412)
	var snap:={"tick":0,"people":[],"zombies":[]}
	for i in 6: snap.people.append(person(i))
	for i in 2:
		var zombie:=person(i)
		zombie.pos=Vector2(i*1.6,4.)
		snap.zombies.append(zombie)
	troupe=preload("res://people.gd").new(town,Ground.new())
	var start:=Time.get_ticks_usec()
	troupe.build_colony(snap)
	print("Cast build ms ",(Time.get_ticks_usec()-start)*.001)
	assert(troupe.cast.size()==8)
	var original:Transform3D=troupe.cast[6].head.global_transform
	for i in 20: troupe.animate_colony(snap,0.,0.)
	assert(troupe.cast[6].head.global_transform==original)
	var old_zombie:Node3D=troupe.cast[6].root
	snap.tick=1
	snap.people.append(person(6))
	snap.people[0].pos.x=1.
	troupe.animate_colony(snap,.025,.5)
	assert(is_equal_approx(troupe.cast[0].root.position.x,.5))
	assert(troupe.cast.size()==9 and troupe.cast[7].root==old_zombie)
	snap.people[0].pos.x=0.
	snap.people[0].cargo="wood"
	snap.people[0].amount=2
	snap.people[1].cargo="food"
	snap.people[1].amount=1
	snap.people[2].state="build"
	snap.people[4].state="harvest"
	snap.people[4].task="food"
	snap.tick=2
	troupe.animate_colony(snap,.053)
	assert(troupe.cast[0].cargo.visible and troupe.cast[1].cargo.visible)
	assert(troupe.cast[0].cargo.mesh!=troupe.cast[1].cargo.mesh)
	start=Time.get_ticks_usec()
	for i in 600:
		if i%3==0: snap.tick+=1
		troupe.animate_colony(snap,i/60.,(i%3)*.33333)
	print("Mean pose ms per rendered frame ",(Time.get_ticks_usec()-start)/600000.)
	if "--portraits" in OS.get_cmdline_user_args():
		for i in [7,8,0,1]:
			var actor:Dictionary=troupe.cast[i]
			var center:Vector3=actor.head.global_position+Vector3(0,.11,.07) if i>=7 else actor.body.global_position+Vector3.UP*.34
			await shoot("head-"+str(i),center,Vector3(.34,.08,1.)*(.92 if i>=7 else 2.45))
		await shoot("sick",Vector3(.8,.85,4.),Vector3(0,.69,4.2))
		await shoot("crew",Vector3(3.1,.85,0.),Vector3(0,1.3,8.35))
	for p in snap.people: p.amount=0
	snap.tick+=1
	troupe.animate_colony(snap,10.03)
	assert(not troupe.cast[0].cargo.visible and not troupe.cast[1].cargo.visible)
	snap.people.pop_back()
	snap.tick=0
	troupe.animate_colony(snap,0.)
	assert(troupe.cast.size()==8 and troupe.cast[6].root==old_zombie)
	snap.people.append(person(6))
	snap.people.back().pos=Vector2(12.,7.)
	snap.tick+=1
	troupe.animate_colony(snap,.05,0.)
	assert(troupe.cast.size()==9 and troupe.cast[6].root.position.x==12.)
	var restored:=preload("res://people.gd").new(town,Ground.new())
	restored.build_colony(snap)
	assert(restored.cast.size()==9 and restored.cast[6].root.position.x==12.)
	print("PASS actor snapshot interpolation, pause, recruitment, cargo, reset, seven-person restore")
	quit()

func shoot(label:String,focus:Vector3,offset:Vector3):
	camera.position=focus+offset
	camera.look_at(focus)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.resize(816,510,Image.INTERPOLATE_LANCZOS)
	img.save_png(ProjectSettings.globalize_path("res://.tools/actor-"+label+".png"))
