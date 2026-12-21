extends RefCounted
## One metre cells. The impassable sentinel border avoids bounds branches in BFS.
## A field grows lazily from one destination and is shared by every walker.
## Rebuilds discard the whole cache. Frontier order cannot change a route.

const MM := 1000

class Field:
	var next := PackedInt32Array()
	var queue := PackedInt32Array()
	var head := 0
	var tail := 1

	func _init(count:int, goal:int):
		next.resize(count)
		queue.resize(count)
		next[goal] = goal
		queue[0] = goal

var _width:int
var _corner:Vector2i
var _solid := PackedByteArray()
var _directions := PackedInt32Array()
var _fields := {}

func _init(bounds:Dictionary):
	_width = int(bounds.max_x)-int(bounds.min_x)+3
	_corner = Vector2i(int(bounds.min_x)-1,int(bounds.min_z)-1)
	var height := int(bounds.max_z)-int(bounds.min_z)+3
	_solid.resize(_width*height)
	for x in _width:
		_solid[x]=1
		_solid[(_solid.size()-_width)+x]=1
	for z in height:
		_solid[z*_width]=1
		_solid[z*_width+_width-1]=1
	_directions = PackedInt32Array([1,_width,-1,-_width,1+_width,_width-1,-1-_width,1-_width])

func index(p:Vector2i)->int:
	var delta:=p-_corner
	return delta.y*_width+delta.x

func point(cell:int)->Vector2i:
	return _corner + Vector2i(cell%_width,cell/_width)

func block(center:Vector2i, extent:Vector2i):
	block_box(center-extent,center+extent)

func block_box(low:Vector2i,high:Vector2i):
	for z in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			_solid[index(Vector2i(x,z))]=1
	_fields.clear()

func trial(low:Vector2i,high:Vector2i):
	var result=get_script().new({"min_x":_corner.x+1,"max_x":_corner.x+_width-2,
		"min_z":_corner.y+1,"max_z":_corner.y+_solid.size()/_width-2})
	result._solid=_solid.duplicate()
	result.block_box(low,high)
	return result

func open(p:Vector2i)->bool:
	var delta:=p-_corner
	return delta.x>0 and delta.x<_width-1 and delta.y>0 and delta.y<_solid.size()/_width-1 and not _solid[index(p)]

func next_cell(start:int, goal:int)->int:
	if start == goal: return goal
	if _solid[start] or _solid[goal]: return -1
	if not _fields.has(goal):
		# Player clicks can introduce arbitrarily many transient destinations.
		if _fields.size()>=48: _fields.erase(_fields.keys()[0])
		_fields[goal]=Field.new(_solid.size(),goal)
	var f:Field=_fields[goal]
	while f.next[start]==0 and f.head<f.tail:
		var cell:=f.queue[f.head]
		f.head+=1
		for i in 8:
			var dest:=cell+_directions[i]
			if _solid[dest] or f.next[dest]: continue
			if i>=4:
				if _solid[cell+_directions[i-4]] or _solid[cell+_directions[(i-3)%4]]: continue
			f.next[dest]=cell
			f.queue[f.tail]=dest
			f.tail+=1
	return f.next[start] if f.next[start]!=0 else -1

func reachable(start:Vector2i,goal:Vector2i)->bool:
	if not open(start) or not open(goal): return false
	return next_cell(index(start),index(goal))>=0
