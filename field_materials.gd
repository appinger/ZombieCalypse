extends RefCounted
## The generated sheet holds grass/soil over timber/canvas. The inset avoids
## colour bleed at the quadrant boundaries. Mips are made per material.
static func install(library:Dictionary):
	_atlas(library,"res://field_atlas.png",false)
	_atlas(library,"res://forest_atlas.png",true)

static func _atlas(library:Dictionary, file:String, trees:bool):
	# The Windows source launcher can run before the first editor import.
	# In an exported build only the remapped Texture2D is guaranteed to exist.
	var source:=Image.new()
	if FileAccess.file_exists(file):
		var error:=source.load_png_from_buffer(FileAccess.get_file_as_bytes(file))
		if error!=OK:
			push_error("Cannot decode "+file)
			return
	elif ResourceLoader.exists(file):
		var texture:=load(file) as Texture2D
		if texture: source=texture.get_image()
	if source==null or source.is_empty():
		push_error("Missing "+file)
		return
	var edge:=source.get_width()/2
	for i in 4:
		var region:=Rect2((i%2)*edge+6,(i/2)*edge+6,edge-12,edge-12)
		var tile:=source.get_region(region)
		tile.resize(512,512,Image.INTERPOLATE_LANCZOS)
		# Mirror the outside boundaries, so neither the surface nor the bump
		# lighting jumps on repeats. Four samplers, no per-frame baking.
		var sheet:=Image.create(1024,1024,false,tile.get_format())
		for j in 4:
			sheet.blit_rect(tile,Rect2i(0,0,512,512),Vector2i((j%2)*512,(j/2)*512))
			tile.flip_x()
			if j==1: tile.flip_y()
		sheet.generate_mipmaps()
		var tex:=ImageTexture.create_from_image(sheet)
		if trees:
			var canopy:=ShaderMaterial.new()
			canopy.shader=preload("res://forest.gdshader")
			canopy.set_shader_parameter("layer",i)
			canopy.set_shader_parameter("surface",tex)
			library[["bark","needles","leaves","bush"][i]]=canopy
			continue
		var key:String=["grass","soil","planks","canvas"][i]
		if i<2:
			library.ground.set_shader_parameter(key+"_tex",tex)
			library.ground.set_shader_parameter("use_"+key,true)
		else:
			var surface:=ShaderMaterial.new()
			surface.shader=preload("res://field_surface.gdshader")
			surface.set_shader_parameter("surface",tex)
			surface.set_shader_parameter("cloth",i==3)
			library[key]=surface
