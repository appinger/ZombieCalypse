extends RefCounted
## Grid points are cell centres. Frontier puts the extra cell of an even
## footprint on its positive side. Keep the command anchor unchanged.
static func center(anchor: Vector2, spec: Dictionary) -> Vector2:
	return anchor + Vector2(1 - int(spec.w) % 2, 1 - int(spec.d) % 2) * 0.5

static func position(site: Dictionary) -> Vector2:
	return center(site.pos, site)
