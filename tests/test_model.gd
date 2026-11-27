extends SceneTree

const M = preload("res://model.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	else:
		print("PASS ", label)

func _initialize() -> void:
	var m = M.new()
	check(m.level_count() == 5, "five authored stages")
	for i in range(5):
		m.load_level(i)
		check(not m.trace()["won"], "stage %d initially unsolved" % i)
		m.solve_for_test()
		var t: Dictionary = m.trace()
		check(t["won"], "stage %d solvable" % i)
		check(t["visited"] == m.goals, "stage %d flowers visited in sequence" % i)
		check(t["path"][0] == 0 and t["path"][-1] == 15, "stage %d source to reservoir" % i)
	m.load_level(0)
	var initial: int = m.rotations[0]
	for n in range(4): m.rotate(0)
	check(m.rotations[0] == initial, "four rotations restore orientation")
	m.rotate(0)
	check(m.undo(), "undo exists")
	check(m.rotations[0] == initial, "undo restores orientation")
	m.solve_for_test()
	var swap: Array = m.goals.duplicate()
	swap.reverse()
	m.goals = swap
	check(not m.trace()["won"], "wrong flower order rejects route")
	m.load_level(0)
	m.solve_for_test()
	m.types[1] = 4
	m.rotations[1] = 0
	check(not m.trace()["won"], "broken route fails")
	m.load_level(0)
	m.types[0] = 3
	m.rotations[0] = 0
	check(not m.trace()["won"], "loop or bad branch terminates")
	check(m.next_unlock(0, 0) == 1 and m.next_unlock(3, 1) == 4 and m.next_unlock(4, 4) == 4, "progress unlock monotonic and capped")
	print("RESULT: %d failures" % failures)
	quit(1 if failures else 0)
