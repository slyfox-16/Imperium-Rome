extends RefCounted
## Cheapest routes for land units over a HexMap.

const Hex := preload("res://src/sim/hex.gd")
const HexMap := preload("res://src/sim/hex_map.gd")


## Cheapest route from `from` to `to`. Returns {"path": Array[Vector2i],
## "cost": int}; the path starts with `from` and ends with `to`, and is empty
## when there is no route. Hexes listed in `blocked` (a Dictionary used as a
## set) cannot be entered. With a `search_limit` above 0 the search gives up,
## as if there were no route, after looking at that many hexes.
static func find_path(map: HexMap, from: Vector2i, to: Vector2i, blocked: Dictionary = {}, search_limit: int = 0) -> Dictionary:
	var result := {"path": [] as Array[Vector2i], "cost": 0}
	if not map.is_land(to) or blocked.has(to) or not map.has(from):
		return result
	# No land route between two landmasses: do not search for one.
	if map.landmass_at(from) != map.landmass_at(to):
		return result
	var costs := {from: 0}
	var came_from := {}
	var heap: Array = [[0, 0, from]]
	var pushes := 0
	var looked_at := 0
	while not heap.is_empty():
		var entry: Array = _pop(heap)
		var current: Vector2i = entry[2]
		if current == to:
			break
		if entry[0] - Hex.distance(current, to) > costs[current]:
			continue
		looked_at += 1
		if search_limit > 0 and looked_at > search_limit:
			return result
		for next in Hex.neighbors(current):
			var step := map.move_cost(current, next)
			if step == HexMap.IMPASSABLE or blocked.has(next):
				continue
			var cost: int = costs[current] + step
			if not costs.has(next) or cost < costs[next]:
				costs[next] = cost
				came_from[next] = current
				pushes += 1
				# Every step costs at least 1, so distance never overestimates.
				_push(heap, [cost + Hex.distance(next, to), pushes, next])
	if not costs.has(to):
		return result
	var path: Array[Vector2i] = [to]
	while path[-1] != from:
		path.append(came_from[path[-1]])
	path.reverse()
	result["path"] = path
	result["cost"] = costs[to]
	return result


## Shortest route over water from `from` to `to`, both of them water hexes,
## as an Array[Vector2i] that starts with `from`; empty when there is none.
## Every step costs 1. The search gives up after `search_limit` hexes.
static func find_sea_path(map: HexMap, from: Vector2i, to: Vector2i, blocked: Dictionary = {}, search_limit: int = 20000) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if not map.has(from) or not map.has(to) or map.is_land(from) or map.is_land(to) or blocked.has(to):
		return none
	var costs := {from: 0}
	var came_from := {}
	var heap: Array = [[0, 0, from]]
	var pushes := 0
	var looked_at := 0
	while not heap.is_empty():
		var entry: Array = _pop(heap)
		var current: Vector2i = entry[2]
		if current == to:
			break
		looked_at += 1
		if looked_at > search_limit:
			return none
		for next in Hex.neighbors(current):
			if not map.has(next) or map.is_land(next) or blocked.has(next):
				continue
			var cost: int = costs[current] + 1
			if not costs.has(next) or cost < costs[next]:
				costs[next] = cost
				came_from[next] = current
				pushes += 1
				_push(heap, [cost + Hex.distance(next, to), pushes, next])
	if not costs.has(to):
		return none
	var path: Array[Vector2i] = [to]
	while path[-1] != from:
		path.append(came_from[path[-1]])
	path.reverse()
	return path


## Every hex that can be reached from `from` for at most `budget` movement
## points, with its cost. Includes `from` at cost 0.
static func reachable(map: HexMap, from: Vector2i, budget: int, blocked: Dictionary = {}) -> Dictionary:
	var costs := {from: 0}
	var heap: Array = [[0, 0, from]]
	var pushes := 0
	while not heap.is_empty():
		var entry: Array = _pop(heap)
		var current: Vector2i = entry[2]
		if entry[0] > costs[current]:
			continue
		for next in Hex.neighbors(current):
			var step := map.move_cost(current, next)
			if step == HexMap.IMPASSABLE or blocked.has(next):
				continue
			var cost: int = costs[current] + step
			if cost <= budget and (not costs.has(next) or cost < costs[next]):
				costs[next] = cost
				pushes += 1
				_push(heap, [cost, pushes, next])
	return costs


# A binary min-heap of [priority, sequence, hex]. The sequence number breaks
# ties so that results do not depend on how Vector2i values compare.
static func _push(heap: Array, entry: Array) -> void:
	heap.append(entry)
	var i := heap.size() - 1
	while i > 0:
		@warning_ignore("integer_division")
		var parent := (i - 1) / 2
		if not _less(heap[i], heap[parent]):
			break
		var swap: Array = heap[i]
		heap[i] = heap[parent]
		heap[parent] = swap
		i = parent


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	while true:
		var smallest := i
		for child in [2 * i + 1, 2 * i + 2]:
			if child < heap.size() and _less(heap[child], heap[smallest]):
				smallest = child
		if smallest == i:
			break
		var swap: Array = heap[i]
		heap[i] = heap[smallest]
		heap[smallest] = swap
		i = smallest
	return top


static func _less(a: Array, b: Array) -> bool:
	return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])
