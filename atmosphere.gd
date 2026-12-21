extends RefCounted
var town
var smoke := []
var fire := []
var sparks := []
var showers := MultiMeshInstance3D.new()

var hearth:Vector3
var puff_mesh:QuadMesh
var puff_mat:StandardMaterial3D

func _init(buildings,fire_position:Vector3=Vector3.INF):
	town=buildings
	hearth=town.FIRE if fire_position==Vector3.INF else fire_position
	var banner := ShaderMaterial.new()
	banner.shader=preload("res://flag.gdshader")
	town.materials.banner=banner
	for p in town.pennants:
		var cloth := PlaneMesh.new()
		cloth.orientation=PlaneMesh.FACE_Z
		cloth.subdivide_width=32
		cloth.subdivide_depth=12
		cloth.size=Vector2(2.61,1.43)
		place(cloth,banner,p+Vector3(1.305,-.716,0))
	build_smoke()
	build_flame()
	build_rain()

func place(mesh: Mesh,material: Material,p: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	town.root.add_child(node)
	node.position=p
	return node

func build_smoke():
	var puff := GradientTexture2D.new()
	puff.fill=GradientTexture2D.FILL_RADIAL
	puff.fill_from=Vector2(.5,.5)
	puff.fill_to=Vector2(1.,.5)
	puff.gradient=Gradient.new()
	puff.gradient.colors=PackedColorArray([Color(1,1,1,.29),Color(1,1,1,0)])
	var sprite := QuadMesh.new()
	sprite.size=Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_texture=puff
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale=true
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color("afa99f")
	puff_mesh=sprite
	puff_mat=mat
	for p in town.chimneys+[hearth+Vector3.UP*.94]:
		add_chimney(p)

func add_chimney(p:Vector3):
	for i in 10:
		var node := place(puff_mesh,puff_mat,p)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.append([node,p,i/10.+p.x*.49])

func build_flame():
	var ember:=ShaderMaterial.new()
	ember.shader=preload("res://embers.gdshader")
	ember.set_shader_parameter("grain",town.materials.matte.get_shader_parameter("grain"))
	town.materials.flame=ember
	var tongue:=SphereMesh.new()
	tongue.radius=1.
	tongue.height=1.
	tongue.radial_segments=12
	tongue.rings=11
	var mat := StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("ff891e")
	mat.emission_enabled=true
	mat.emission=mat.albedo_color
	mat.emission_energy_multiplier=3.4
	for i in 26:
		var point := place(tongue,ember,hearth)
		point.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire.append(point)
		var spark := place(town.primitives.ball,mat,hearth)
		spark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.append(spark)

func build_rain():
	var drops := MultiMesh.new()
	drops.transform_format=MultiMesh.TRANSFORM_3D
	drops.use_custom_data=true
	var drop := BoxMesh.new()
	drop.size=Vector3(.013,.27,.013)
	drops.mesh=drop
	drops.instance_count=5400
	for i in drops.instance_count:
		drops.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(town.rand(-23.,23.),7.,town.rand(-23.,23.))))
		drops.set_instance_custom_data(i,Color(town.rand(0.,1.),town.rand(0.,1.),0))
	var rain := ShaderMaterial.new()
	rain.shader=preload("res://rain.gdshader")
	town.materials.showers=rain
	showers.multimesh=drops
	showers.material_override=rain
	showers.extra_cull_margin=10.
	showers.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	town.root.add_child(showers)

func animate(t: float,rain: float):
	showers.visible=rain>.01
	for item in smoke:
		var u := fposmod(t*.189+float(item[2]),1.)
		var node: MeshInstance3D=item[0]
		node.position=item[1]+Vector3((2.26+rain*3.)*u*u+sin(u*9.+t)*.18*u,u*4.5,u*.42*cos(u*6.+t))
		node.scale=Vector3.ONE*(.45+u*2.56)
		node.transparency=.22+.78*smoothstep(.04,1.,u)
	for i in fire.size():
		var a := i*2.4
		var r := .33*(i%7)/6.
		var h := .33+(.79-r)*(.61+.34*sin(t*9.5+a)+.21*sin(t*16.+a*.9))
		fire[i].position=hearth+Vector3(cos(a)*r,.29+h*.5,sin(a)*r)
		fire[i].scale=Vector3(.161,h,.161)
		fire[i].rotation.z=-.143+.21*cos(a+t*7.)
		var u := fposmod(t*.69+i*.127,1.)
		sparks[i].position=hearth+Vector3(cos(a+u)*.47+u*u,.62+u*2.13,sin(a+u)*.54)
		sparks[i].scale=Vector3(.029,.072,.029)*(1.-u)
