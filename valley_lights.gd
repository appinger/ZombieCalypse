extends RefCounted

## Shared, depth-tested lamp geometry. The instance follows the source
## intensity, including brownouts, and is culled on the strategic view.
static func attach(parent:Node3D,origin:Vector3,tone:Color,diameter:float)->MeshInstance3D:
	var glow:=MeshInstance3D.new()
	var shape:=QuadMesh.new()
	shape.size=Vector2.ONE*diameter
	var surface:=ShaderMaterial.new()
	surface.shader=preload("res://valley_halo.gdshader")
	shape.material=surface
	glow.mesh=shape
	glow.position=origin
	glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end=50.
	glow.extra_cull_margin=diameter*.5
	glow.set_instance_shader_parameter("tone",tone)
	parent.add_child(glow)
	return glow
