extends RefCounted
## A flat road survey in meters. Buildings attach by short entrance paths.
## Cache only derived geometry. Route points in a shipment are saveable pairs.

var graph := AStar2D.new()
var junctions := {}
var entrances := {}
var routes := {}
var reach := {}


static func point(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


static func pair(p: Vector2) -> Array:
	return [p.x, p.y]


static func projection(p: Vector2, road: Array) -> Vector2:
	return Geometry2D.get_closest_point_to_segment(p, point(road[0]), point(road[1]))


static func nearest(p: Vector2, roads: Array, reach: float) -> Vector2:
	var best := Vector2.INF
	for road in roads:
		var hit := projection(p, road)
		if p.distance_to(hit) <= reach:
			best = hit
			reach = p.distance_to(hit)
	return best


func _node(pos: Vector2) -> int:
	var key := Vector2i((pos * 100.0).round())
	if not junctions.has(key):
		var id := graph.get_available_point_id()
		junctions[key] = id
		graph.add_point(id, pos)
	return junctions[key]


func rebuild(roads: Array, sites: Array, definitions: Dictionary) -> void:
	graph.clear()
	junctions.clear()
	entrances.clear()
	routes.clear()
	reach.clear()
	for r in roads.size():
		var road: Array = roads[r]
		_node(point(road[0]))
		_node(point(road[1]))
		for n in r:
			var other: Array = roads[n]
			var cross: Variant = Geometry2D.segment_intersects_segment(
				point(road[0]), point(road[1]), point(other[0]), point(other[1]))
			if cross != null:
				_node(cross)
	for i in sites.size():
		var site: Dictionary = sites[i]
		var radius := float(definitions[site.kind].radius) + 5.5
		var door := nearest(point(site.door),roads,0.1) if site.get("door",[]) else nearest(point(site.pos),roads,radius)
		if door.is_finite():
			entrances[i] = _node(door)
	for road in roads:
		var start := point(road[0])
		var along: Array[int] = []
		for id in graph.get_point_ids():
			var pos := graph.get_point_position(id)
			if projection(pos, road).distance_to(pos) < 0.02:
				along.append(id)
		along.sort_custom(func(a: int, b: int) -> bool:
			return start.distance_squared_to(graph.get_point_position(a)) < start.distance_squared_to(graph.get_point_position(b)))
		for i in range(1, along.size()):
			graph.connect_points(along[i - 1], along[i])
	for i in entrances:
		if sites[i].kind == "arch" and sites[i].get("closed",false):
			graph.set_point_disabled(entrances[i],true)


# One sparse distance map per origin for service queries. Only create
# actual route geometry when a cart or carrier needs it.
func distance(a: int, b: int) -> float:
	if not entrances.has(a) or not entrances.has(b):
		return INF
	var start: int = entrances[a]
	var finish: int = entrances[b]
	if graph.is_point_disabled(start) or graph.is_point_disabled(finish):
		return INF
	if reach.has(finish):
		return reach[finish].get(start,INF)
	if not reach.has(start):
		var best := {start:0.0}
		var queue := [start]
		var k := 0
		while k<queue.size():
			var here: int = queue[k]
			k += 1
			for next in graph.get_point_connections(here):
				if graph.is_point_disabled(next):
					continue
				var cost := float(best[here])+graph.get_point_position(here).distance_to(graph.get_point_position(next))
				if cost+0.00001<best.get(next,INF):
					best[next] = cost
					queue.append(next)
		reach[start] = best
	return reach[start].get(finish,INF)


static func redirect(job: Dictionary, path: Array) -> void:
	var p := position(job.path,job.distance)
	var along := 0.0
	var nearest_offset := 0.0
	var best := INF
	for k in range(1,path.size()):
		var a := point(path[k-1])
		var b := point(path[k])
		var hit := Geometry2D.get_closest_point_to_segment(p,a,b)
		if hit.distance_to(p)<best:
			best = hit.distance_to(p)
			nearest_offset = along+a.distance_to(hit)
		along += a.distance_to(b)
	job.path = path
	job.distance = nearest_offset


func route(from: int, to: int) -> Array:
	if not entrances.has(from) or not entrances.has(to):
		return []
	if graph.is_point_disabled(entrances[from]) or graph.is_point_disabled(entrances[to]):
		return []
	var key := Vector2i(from, to)
	if not routes.has(key):
		var path := []
		for p in graph.get_point_path(entrances[from], entrances[to]):
			path.append(pair(p))
		routes[key] = path
	return routes[key]


static func length(path: Array) -> float:
	var meters := 0.0
	for i in range(1, path.size()):
		meters += point(path[i - 1]).distance_to(point(path[i]))
	return meters


static func position(path: Array, distance: float) -> Vector2:
	for i in range(1, path.size()):
		var a := point(path[i - 1])
		var b := point(path[i])
		if distance <= a.distance_to(b):
			return a.move_toward(b, distance)
		distance -= a.distance_to(b)
	return point(path.back())
