extends RefCounted

# Tile ports: north, east, south, west. Types: bend, straight, fork, crossing, end.
const BASE := [3, 5, 7, 15, 1]
const ROUTES := [
	[0, 1, 2, 3, 7, 11, 15],
	[0, 4, 5, 1, 2, 6, 10, 11, 15],
	[0, 1, 5, 4, 8, 9, 10, 6, 7, 11, 15],
	[0, 4, 8, 9, 5, 1, 2, 3, 7, 6, 10, 11, 15],
	[0, 4, 5, 1, 2, 3, 7, 6, 10, 9, 8, 12, 13, 14, 15]
]
const NAMES := ["첫 물길", "이끼 사이", "굽이진 정원", "작은 미로", "마지막 개화"]
const D := [-4, 1, 4, -1]
var types: Array = []
var rotations: Array = []
var solution: Array = []
var goals: Array = []
var undo_stack: Array = []
var level := 0

func level_count() -> int:
	return ROUTES.size()

func direction(a: int, b: int) -> int:
	for d in range(4):
		if a + D[d] == b and (d % 2 == 0 or a / 4 == b / 4):
			return d
	return -1

func ports(kind: int, rotation: int) -> int:
	var base: int = BASE[kind]
	var result := 0
	for d in range(4):
		if base & (1 << d):
			result |= 1 << ((d + rotation) % 4)
	return result

func load_level(index: int) -> void:
	level = clampi(index, 0, 4)
	types.clear(); rotations.clear(); solution.clear(); goals.clear(); undo_stack.clear()
	var route: Array = ROUTES[level]
	for i in range(16):
		types.append([0, 1, 2, 4, 0, 2, 1, 4][(i * 3 + level) % 8])
		rotations.append((i + level * 2) % 4)
		solution.append(-1)
	for j in range(route.size()):
		var cell: int = route[j]
		var entry: int = 3 if j == 0 else (direction(cell, route[j - 1]))
		var departure: int = 1 if j == route.size() - 1 else direction(cell, route[j + 1])
		var target := (1 << entry) | (1 << departure)
		var kind := 1 if abs(entry - departure) == 2 else 0
		types[cell] = kind
		for r in range(4):
			if ports(kind, r) == target:
				solution[cell] = r
				break
		rotations[cell] = (solution[cell] + 1 + (j + level) % 3) % 4
	var count := 2 if level < 2 else 3
	for k in range(count):
		goals.append(route[1 + ((k + 1) * (route.size() - 2)) / (count + 1)])

func rotate(cell: int) -> void:
	if cell < 0 or cell >= 16: return
	undo_stack.append(rotations.duplicate())
	if undo_stack.size() > 32: undo_stack.pop_front()
	rotations[cell] = (rotations[cell] + 1) % 4

func undo() -> bool:
	if undo_stack.is_empty(): return false
	rotations = undo_stack.pop_back()
	return true

func hint_cell() -> int:
	var route: Array = ROUTES[level]
	for cell in route:
		if ports(types[cell], rotations[cell]) != ports(types[cell], solution[cell]):
			return cell
	return -1

func solve_for_test() -> void:
	for cell in ROUTES[level]: rotations[cell] = solution[cell]

func next_unlock(completed: int, previously: int) -> int:
	return maxi(previously, mini(4, completed + 1))

func trace() -> Dictionary:
	var path: Array = []
	var visited: Array = []
	var seen := {}
	var cell := 0
	var travel := 1 # Enters source from the west.
	var reason := "막힌 수로"
	for _step in range(65):
		if cell < 0 or cell > 15:
			reason = "정원 밖으로 흘렀어요"
			break
		var key := cell * 4 + travel
		if seen.has(key):
			reason = "물이 제자리에서 맴돌아요"
			break
		seen[key] = true
		path.append(cell)
		if goals.has(cell):
			if not visited.has(cell): visited.append(cell)
			if visited != goals.slice(0, visited.size()):
				reason = "화분을 순서대로 지나야 해요"
				break
		var mask := ports(types[cell], rotations[cell])
		if not mask & (1 << ((travel + 2) % 4)):
			break
		var outgoing := -1
		# Straight ahead first; on forks turn right before left. One droplet, one exit.
		for candidate in [travel, (travel + 1) % 4, (travel + 3) % 4]:
			if mask & (1 << candidate):
				outgoing = candidate
				break
		if outgoing == -1: break
		if cell == 15 and outgoing == 1:
			return {"won": visited == goals, "path": path, "visited": visited, "reason": "모든 화분이 피었어요!" if visited == goals else "화분을 모두 지나지 않았어요"}
		if (outgoing == 1 and cell % 4 == 3) or (outgoing == 3 and cell % 4 == 0) or (outgoing == 0 and cell < 4) or (outgoing == 2 and cell >= 12):
			reason = "정원 밖으로 흘렀어요"
			break
		cell += D[outgoing]
		travel = outgoing
	return {"won": false, "path": path, "visited": visited, "reason": reason}
