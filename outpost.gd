extends Node3D
const Land = preload("res://landscape.gd")
const Town = preload("res://settlement.gd")
var materials := {}
var clock := 0.0
var night := 0.0
var rain := 0.0
var cam := Camera3D.new()
var optics := CameraAttributesPractical.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var lights: Array[OmniLight3D] = []
var points := []
var focus := Vector3(.35,1.35,3.8)
var yaw := 27.0
var pitch := 35.0
var distance := 56.0
var filming := false
var qa := false
var town
var land
var people
var effects
var hud
var paused := false
var dark := false
var wet := false
var target := focus
var turn := yaw
var tilt := pitch
var zoom := distance
var shot := 0
const VIEWS = [
	[Vector3(.35,1.35,3.8),27.,35.,56.],
	[Vector3(-1.83,3.57,-1.7),-23.,21.,25.],
	[Vector3(-4.42,1.08,6.76),142.,13.,6.35],
	[Vector3(3.21,1.02,14.61),-166.,10.,7.14],
	[Vector3(-11.,1.62,3.8),-76.,16.,21.],
	[Vector3(-5.45,1.42,5.84),21.,7.,2.34],
	[Vector3(2.32,1.19,12.43),-160.,6.,2.46]
]

func _ready():
	qa = "--review" in OS.get_cmdline_user_args()
	get_window().title = "LastColony 3D  |  Außenposten 07"
	_setup_materials()
	_setup_environment()
	land = Land.new(self,materials,731)
	land.build()
	town = Town.new(self,materials,412)
	town.build()
	people=preload("res://people.gd").new(town,land)
	people.build()
	effects=preload("res://atmosphere.gd").new(town)
	points = town.lamp_points
	for point in points:
		var lamp := OmniLight3D.new()
		lamp.position=point.p
		lamp.light_color=point.color
		lamp.omni_range=point.radius
		lamp.omni_attenuation=1.45
		lights.append(lamp)
		add_child(lamp)
	add_child(cam)
	cam.fov=31.
	cam.near=.1
	cam.far=170.
	cam.attributes=optics
	optics.dof_blur_far_transition=2.4
	optics.dof_blur_amount=.18
	hud=preload("res://hud.gd").new()
	add_child(hud)
	hud.setup(self)
	_update(0.)
	filming="--film" in OS.get_cmdline_user_args()
	if qa: _review()
	elif filming: _film()

func _setup_materials():
	var noise := FastNoiseLite.new()
	noise.seed=731
	noise.frequency=.041
	noise.fractal_octaves=6
	noise.fractal_gain=.6
	var img := noise.get_seamless_image(512,512)
	img.generate_mipmaps()
	var grain := ImageTexture.create_from_image(img)
	for key in ["matte","steel","glow","grass","needles","leaves","ground","water","glass"]:
		var material := ShaderMaterial.new()
		var file: String = key if key in ["ground","water","glass"] else "surfaces"
		material.shader = load("res://"+file+".gdshader")
		material.set_shader_parameter("grain",grain)
		if key=="steel": material.set_shader_parameter("metal",1.0)
		if key=="glow": material.set_shader_parameter("lamp",.69)
		if key in ["grass","needles","leaves"]: material.set_shader_parameter("wind",.083 if key=="grass" else .042)
		materials[key]=material

func _setup_environment():
	var sky := Sky.new()
	var atmosphere := ProceduralSkyMaterial.new()
	atmosphere.sky_top_color=Color("62869f")
	atmosphere.sky_horizon_color=Color("eed7b3")
	atmosphere.ground_horizon_color=Color("c9b196")
	atmosphere.ground_bottom_color=Color("423a32")
	sky.sky_material=atmosphere
	env.background_mode=Environment.BG_SKY
	env.sky=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.04
	env.ssao_enabled=true
	env.ssao_radius=1.05
	env.ssao_intensity=3.1
	env.glow_enabled=true
	env.glow_intensity=.52
	env.glow_hdr_threshold=1.1
	env.volumetric_fog_enabled=true
	env.volumetric_fog_density=.002
	env.volumetric_fog_anisotropy=.34
	env.volumetric_fog_length=86
	env.fog_enabled=true
	env.fog_density=.0018
	env.fog_sky_affect=.26
	env.adjustment_enabled=true
	env.adjustment_contrast=1.06
	env.adjustment_saturation=1.13
	var world := WorldEnvironment.new()
	world.environment=env
	add_child(world)
	add_child(sun)
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=93.
	sun.shadow_bias=.046
	sun.shadow_normal_bias=.86
	sun.light_angular_distance=.84

func _update(_delta: float):
	people.animate(clock)
	if shot==6:
		# Follow the front runner's path without inheriting the head twitch.
		var lead:Node3D=people.cast[8].root
		focus=lead.position+Vector3(-.04,1.18,-.34)
		target=focus
	_position_camera()
	_apply_scene_lighting()

func _position_camera():
	optics.dof_blur_far_enabled=distance<9.
	optics.dof_blur_amount=lerpf(.155,.045,smoothstep(3.,7.,distance))
	optics.dof_blur_far_distance=distance+.41
	var a := deg_to_rad(yaw)
	var b := deg_to_rad(pitch)
	cam.position=focus+Vector3(sin(a)*cos(b),sin(b),cos(a)*cos(b))*distance
	cam.position.y=maxf(cam.position.y,land.height(cam.position.x,cam.position.z)+.68)
	cam.look_at(focus)

func _apply_scene_lighting():
	effects.animate(clock,rain)
	sun.rotation_degrees=Vector3(-36.+night*7.,-51.+night*132.,0)
	sun.light_color=Color("ffe1b9").lerp(Color("7ca6ff"),night).lerp(Color("93b3cc"),rain*.48)
	sun.light_energy=lerpf(1.69,.67,night)*(1.-rain*.61)
	env.ambient_light_color=Color("c9daef").lerp(Color("789ada"),night)
	env.ambient_light_energy=lerpf(.54,.34,night)
	env.background_energy_multiplier=lerpf(.61,.055,night)
	env.volumetric_fog_albedo=Color("dfdcd9").lerp(Color("3c69bb"),night).lerp(Color("6583a0"),rain*.66)
	env.volumetric_fog_emission=Color("e5c193").lerp(Color("344883"),night).lerp(Color("627590"),rain*.71)
	env.volumetric_fog_emission_energy=.08
	env.fog_light_color=Color("d9d4c6").lerp(Color("182846"),night).lerp(Color("69859a"),rain*.75)
	env.fog_density=.00065+rain*.00115
	env.volumetric_fog_density=.00125+night*.00135+rain*.00094
	env.volumetric_fog_sky_affect=.15
	for i in lights.size():
		lights[i].light_energy=points[i].energy*(.19+night*1.35+rain*.27)*(1.+.13*sin(clock*12.) if points[i].fire else 1.)
	for mat in materials.values():
		mat.set_shader_parameter("clock",clock)
		mat.set_shader_parameter("rain",rain)
		mat.set_shader_parameter("night",night)

func _process(delta: float):
	if qa or filming: return
	_advance(delta)
	_update(delta)

func _shot(label: String):
	_update(0.)
	for i in 12: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://.tools/3d-"+label+".png")
	print("Review ",label," ",img.get_size()," ",img.save_png(path))
	img.resize(936,585,Image.INTERPOLATE_LANCZOS)
	img.save_png(path.replace(".png","-small.png"))

func select_view(index: int,instant := false):
	shot=index
	target=VIEWS[index][0]
	turn=VIEWS[index][1]
	tilt=VIEWS[index][2]
	zoom=VIEWS[index][3]
	# Cut directly between close views to avoid flying through the cabins.
	if instant or distance<24. or zoom<24.:
		focus=target
		yaw=turn
		pitch=tilt
		distance=zoom
	hud.sync()

func action(key: int):
	match key:
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7: select_view(key-KEY_1)
		KEY_HOME: select_view(0)
		KEY_N: dark=not dark
		KEY_R: wet=not wet
		KEY_SPACE: paused=not paused
		KEY_H: hud.visible=not hud.visible
		KEY_F11:
			var win := get_window()
			win.mode=Window.MODE_WINDOWED if win.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	hud.sync()

func free_view():
	if shot>=0:
		shot=-1
		hud.sync()
	tilt=clampf(tilt,6.,78.)
	zoom=clampf(zoom,1.75,64.)
	target.x=clampf(target.x,-18.,13.)
	target.z=clampf(target.z,-10.,19.)
	target.y=clampf(target.y,.63,7.8)

func _unhandled_input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo:
		action(event.keycode)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom*=.875 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.143
			free_view()
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			turn-=event.relative.x*.29
			tilt+=event.relative.y*.24
			free_view()
		elif event.button_mask & (MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_MIDDLE):
			var move := Vector3(-event.relative.x,0,-event.relative.y/maxf(.25,sin(deg_to_rad(pitch))))
			target+=move.rotated(Vector3.UP,deg_to_rad(yaw))*distance*.555/get_viewport().get_visible_rect().size.y
			free_view()

func axis(plus: Key,minus: Key) -> float:
	return float(Input.is_physical_key_pressed(plus))-float(Input.is_physical_key_pressed(minus))

func _advance(delta: float):
	if not paused: clock+=delta
	var dir := Vector3(axis(KEY_D,KEY_A),0,axis(KEY_S,KEY_W)).limit_length()
	var spin := axis(KEY_E,KEY_Q)
	if dir!=Vector3.ZERO or spin!=0.:
		target+=dir.rotated(Vector3.UP,deg_to_rad(yaw))*maxf(2.6,distance*.36)*delta
		turn+=spin*delta*62.
		free_view()
	var blend := 1.-exp(-delta*(6.4 if shot>=0 else 15.))
	focus=focus.lerp(target,blend)
	yaw+=wrapf(turn-yaw,-180.,180.)*blend
	pitch=lerpf(pitch,tilt,blend)
	distance=lerpf(distance,zoom,blend)
	night=move_toward(night,float(dark),delta*.72)
	rain=move_toward(rain,float(wet),delta*.91)

func _review():
	await _shot("day")
	action(KEY_N)
	action(KEY_SPACE)
	_advance(2.)
	assert(clock==0. and night==1.)
	await _shot("night")
	action(KEY_H)
	select_view(6,true)
	await _shot("infected")
	select_view(5,true)
	night=0.
	await _shot("resident")
	night=1.
	for key in [KEY_4,KEY_3,KEY_2,KEY_5]:
		action(key)
		_advance(2.)
		assert(focus.distance_to(target)<.001 and clock==0.)
		await _shot(["day","hq","crew","horde","shore"][shot])
		if key==KEY_4: action(KEY_N)
		if key==KEY_2: action(KEY_R)
	action(KEY_HOME)
	action(KEY_SPACE)
	_advance(4.)
	assert(clock>0. and rain==1. and shot==0)
	await _shot("rain")
	_check_controls()
	get_tree().quit()

# Deterministic camera takes for a silent render reel. Use individual
# frames so the demo itself never relies on an installed encoder.
func _film():
	hud.visible=false
	var path := ProjectSettings.globalize_path("res://.tools/colony-cast-reel")
	if DirAccess.make_dir_recursive_absolute(path)!=OK:
		get_tree().quit(1)
		return
	var frame := 0
	for take in [[0,78],[1,78],[5,106],[2,88],[4,94],[3,64],[6,112],[0,100]]:
		var duration: int=take[1]
		for i in range(-6,duration):
			var u := clampf(i/float(duration),0.,1.)
			select_view(take[0],true)
			clock=frame/30.
			night=0.
			rain=0.
			match shot:
				0:
					night=float(frame>120)
					yaw=lerpf(33.,18.,u) if night==0. else lerpf(16.,32.,u)
					distance=lerpf(57.,49.,u) if night==0. else lerpf(45.,57.,u)
					pitch=lerpf(34.,28.,u) if night==0. else lerpf(28.,38.,u)
				1:
					yaw=lerpf(-24.,10.,u)
					distance=26.-u*2.
				2:
					yaw=lerpf(133.,142.,u)
					clock=15.92+u*2.9
					distance=6.9-u*.62
				5:
					clock=u*3.53
					yaw=lerpf(16.,47.,u)
					distance=lerpf(2.94,1.94,u)
				6:
					clock=u*3.73
					yaw=lerpf(-169.,-142.,u)
					distance=lerpf(3.,1.98,u)
					night=1.
				4:
					clock=9.5+u*3.
					distance=lerpf(21.,16.,u)
					rain=1.
					night=smoothstep(.03,.96,u)
				3:
					clock=12.4+u*2.1
					distance=lerpf(7.43,6.53,u)
					night=1.
			_update(0.)
			await RenderingServer.frame_post_draw
			if i<0: continue
			var img := get_viewport().get_texture().get_image()
			if img.save_jpg(path+"/%04d.jpg"%frame,.96)!=OK:
				get_tree().quit(1)
				return
			frame+=1
		print("Take ",shot," complete at frame ",frame)
	get_tree().quit()


func _check_controls():
	assert(people.cast.size()==18)
	var event := InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_WHEEL_UP
	event.pressed=true
	_unhandled_input(event)
	assert(zoom<56. and shot==-1)
	var motion := InputEventMouseMotion.new()
	motion.relative=Vector2(90,11)
	motion.button_mask=MOUSE_BUTTON_MASK_RIGHT
	_unhandled_input(motion)
	assert(turn!=27. and tilt!=35.)
	motion.button_mask=MOUSE_BUTTON_MASK_MIDDLE
	_unhandled_input(motion)
	assert(target!=VIEWS[0][0])
	action(KEY_H)
	hud.tabs[2].pressed.emit()
	assert(shot==2 and hud.visible)
	hud.options[2].pressed.emit()
	var moment := clock
	_advance(1.)
	assert(paused and clock==moment)
	hud.tabs[5].pressed.emit()
	_update(0.)
	assert(shot==5 and cam.is_position_in_frustum(people.cast[4].head.global_position))
	hud.tabs[6].pressed.emit()
	_update(0.)
	var pose:Transform3D=people.cast[8].expression.global_transform
	var camera_pose:=cam.global_transform
	_advance(.2)
	_update(0.)
	assert(clock==moment and cam.global_transform.is_equal_approx(camera_pose))
	assert(people.cast[8].expression.global_transform.is_equal_approx(pose))
	action(KEY_SPACE)
	for step in 48:
		_advance(.125)
		_update(.125)
		assert(shot==6 and cam.is_position_in_frustum(people.cast[8].head.global_position))
		for actor in people.cast:
			for chain in actor.sides:
				assert(chain[2].global_transform.is_finite())
	assert(not people.cast[8].expression.global_transform.is_equal_approx(pose))
	print("Portrait framing, jaw animation, pause and 36 foot transforms checked")
	for button in hud.tabs+hud.options:
		var bounds: Rect2=button.get_global_rect()
		assert(get_viewport().get_visible_rect().encloses(bounds) and bounds.size.y<60.)
	print("Checks passed: overview, camera, HUD bounds, pause, weather, cast")
