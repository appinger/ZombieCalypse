extends SceneTree
## Render the in-game models in a studio into a single transparent atlas.
## Offline tool. Run with --resolution 1600x640 --script bake_portraits.gd,
## review user://residents.png and copy the approved render to res://ui/.
class Ground:
	func height(_x:float,_z:float)->float:
		return 0.

func _initialize():
	_render_sheet.call_deferred()

func _render_sheet():
	const SIDE:=320
	var stage:=SubViewport.new()
	stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	stage.transparent_bg=true
	stage.size=Vector2i(SIDE*5,SIDE*2)
	root.add_child(stage)
	var matte:=ShaderMaterial.new()
	matte.shader=preload("res://character.gdshader")
	var n:=FastNoiseLite.new()
	n.seed=731
	n.frequency=.041
	n.fractal_octaves=6
	n.fractal_gain=.6
	var grain:=n.get_seamless_image(512,512)
	grain.generate_mipmaps()
	matte.set_shader_parameter("grain",ImageTexture.create_from_image(grain))
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color.TRANSPARENT
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("cadbec")
	env.ambient_light_energy=.43
	env.ssao_enabled=true
	env.ssao_radius=.32
	env.ssao_intensity=2.3
	env.adjustment_enabled=true
	env.adjustment_contrast=1.065
	env.adjustment_saturation=1.03
	var fade:=ShaderMaterial.new()
	fade.shader=Shader.new()
	fade.shader.code="""
shader_type canvas_item;
void fragment() {
	vec4 c=texture(TEXTURE,UV);
	c.a*=1.-smoothstep(.42,.49,distance(UV,vec2(.5,.485)));
	COLOR=c;
}"""
	var actors:=[]
	for i in 10:
		var frame:=SubViewportContainer.new()
		frame.material=fade
		frame.size=Vector2(SIDE,SIDE)
		frame.position=Vector2(i%5,i/5)*SIDE
		stage.add_child(frame)
		var studio:=SubViewport.new()
		studio.size=Vector2i(SIDE,SIDE)
		studio.own_world_3d=true
		studio.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		studio.transparent_bg=true
		studio.msaa_3d=Viewport.MSAA_4X
		frame.add_child(studio)
		var holder:=Node3D.new()
		studio.add_child(holder)
		var fixtures:=preload("res://geometry.gd").new(holder,{"matte":matte},412)
		var cast:=preload("res://people.gd").new(fixtures,Ground.new())
		cast.spawn(Vector2.ZERO,Vector2.ZERO,i)
		actors.append(cast)
		var person:Dictionary=cast.cast[0]
		var main:=DirectionalLight3D.new()
		main.rotation_degrees=Vector3(-29.,-31.,0.)
		main.light_color=Color("ffead5")
		main.light_energy=1.11
		main.shadow_enabled=true
		main.directional_shadow_max_distance=6.
		holder.add_child(main)
		var rim:=DirectionalLight3D.new()
		rim.rotation_degrees=Vector3(-24.,124.,0.)
		rim.light_color=Color("ffcd82")
		rim.light_energy=1.71
		holder.add_child(rim)
		var camera:=Camera3D.new()
		camera.environment=env
		camera.fov=31.
		camera.near=.04
		holder.add_child(camera)
		var high:=i in [1,2,3,5,6]
		var point:Vector3=person.head.global_position+Vector3(0,.174 if high else .137,.064)
		var side:=1. if i%2 else -1.
		camera.position=point+Vector3(.328*side,.143,1.34 if i==1 else 1.235)*person.root.scale.y
		camera.look_at(point)
	for k in 12: await process_frame
	await RenderingServer.frame_post_draw
	var sheet:=stage.get_texture().get_image()
	assert(sheet.get_size()==Vector2i(5*SIDE,2*SIDE))
	for row in 2:
		for col in 5: assert(sheet.get_pixel(col*SIDE+SIDE/2,row*SIDE+SIDE/2).a>.95)
	assert(sheet.save_png("user://residents.png")==OK)
	print("Created portrait sheet ",sheet.get_size())
	quit()
