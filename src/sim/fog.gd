extends RefCounted
## Fog of war. Each faction that is tracked has one value per hex.

const Hex := preload("res://src/sim/hex.gd")
const Content := preload("res://src/sim/content.gd")

const UNEXPLORED := 0
const EXPLORED := 1  # seen before; terrain is known, stacks are hidden
const VISIBLE := 2  # in sight now


## Starts tracking fog for a faction and works out what it sees.
static func track(state: RefCounted, faction: String) -> void:
	var values := PackedByteArray()
	values.resize(state.map.width * state.map.height)
	state.fog[faction] = values
	update(state, faction)


## Recomputes what a tracked faction sees: hexes within sight of the
## settlements of its regions, of its cities and of its stacks. Hexes that
## drop out of sight stay explored. Does nothing for a faction that is not
## tracked.
static func update(state: RefCounted, faction: String) -> void:
	if not state.fog.has(faction):
		return
	var values: PackedByteArray = state.fog[faction]
	# The hexes in sight are remembered between calls so that a big map is
	# not scanned every time. The list is not saved; it is rebuilt here.
	if not state.fog_in_sight.has(faction):
		var found := PackedInt32Array()
		for index in values.size():
			if values[index] == VISIBLE:
				found.append(index)
		state.fog_in_sight[faction] = found
	for index in state.fog_in_sight[faction]:
		values[index] = EXPLORED
	var in_sight := PackedInt32Array()
	var map: RefCounted = state.map
	for id in map.regions:
		if map.regions[id]["owner"] == faction:
			_reveal(map, values, in_sight, map.regions[id]["settlement"], Content.rule("settlement_sight"))
	for id in state.cities:
		if state.cities[id]["owner"] == faction:
			_reveal(map, values, in_sight, state.cities[id]["hex"], Content.rule("city_sight"))
	for id in state.stacks:
		if state.stacks[id]["owner"] == faction:
			_reveal(map, values, in_sight, state.stacks[id]["hex"], Content.rule("stack_sight"))
	state.fog[faction] = values
	state.fog_in_sight[faction] = in_sight


## UNEXPLORED, EXPLORED or VISIBLE. A faction that is not tracked sees
## nothing.
static func at(state: RefCounted, faction: String, hex: Vector2i) -> int:
	var index: int = state.map.index_of(hex)
	if index < 0 or not state.fog.has(faction):
		return UNEXPLORED
	return state.fog[faction][index]


static func _reveal(map: RefCounted, values: PackedByteArray, in_sight: PackedInt32Array, center: Vector2i, radius: int) -> void:
	for hex in Hex.in_range(center, radius):
		var index: int = map.index_of(hex)
		if index >= 0 and values[index] != VISIBLE:
			values[index] = VISIBLE
			in_sight.append(index)
