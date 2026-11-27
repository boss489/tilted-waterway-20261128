extends SceneTree
var failures := 0
func check(v: bool, name: String) -> void:
	if not v: failures += 1; printerr("FAIL ", name)
	else: print("PASS ", name)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	root.size = Vector2i(720, 900)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	check(game.screen == "title", "title shown")
	var tutorial_expected: bool = not game.tutorial_seen()
	game.begin_level(0)
	check(game.screen == ("tutorial" if tutorial_expected else "game"), "tutorial only on first visit")
	game.start_play()
	check(game.screen == "game", "tutorial enters game")
	await process_frame
	var arrow := InputEventKey.new()
	arrow.keycode = KEY_RIGHT
	arrow.pressed = true
	game._unhandled_key_input(arrow)
	check(game.selected == 1, "keyboard arrow selects tile")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	var keyboard_prior: int = game.model.rotations[1]
	game._unhandled_key_input(enter)
	check(game.model.rotations[1] != keyboard_prior, "keyboard Enter rotates tile")
	var initial_mouse: int = game.model.rotations[0]
	var sf: float = minf(game.get_viewport_rect().size.x / 720.0, game.get_viewport_rect().size.y / 850.0)
	var pos: Vector2 = (game.get_viewport_rect().size - Vector2(720, 850) * sf) * 0.5 + Vector2(161, 270) * sf
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = pos
	game._input(mouse)
	check(game.model.rotations[0] != initial_mouse, "mouse click rotates tile")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = pos
	var after_mouse: int = game.model.rotations[0]
	game._input(touch)
	check(game.model.rotations[0] != after_mouse, "touch rotates tile")
	game.show_hint()
	check(game.hint >= 0, "hint marks a useful tile")
	var prior: int = game.model.rotations[0]
	game.rotate_tile(0)
	check(game.model.rotations[0] != prior, "rotation input changes tile")
	game.undo_move()
	check(game.model.rotations[0] == prior, "undo input restores tile")
	game.model.solve_for_test()
	game.run_water()
	check(game.screen == "flow", "run starts animated flow")
	game.finish_flow()
	check(game.screen == "win", "solved flow shows win")
	check(game.unlocked >= 1, "winning unlocks the next stage")
	var saved := ConfigFile.new()
	check(saved.load("user://garden_progress.cfg") == OK and int(saved.get_value("garden", "unlocked", 0)) >= 1, "progress persisted")
	game.begin_level(1)
	check(game.screen == "game", "unlocked stage selectable")
	game.run_water()
	game.finish_flow()
	check(game.screen == "fail", "unsolved flow shows failure")
	game.perform("retry")
	check(game.screen == "game", "failure allows retry")
	game.perform("reset")
	check(game.model.level == 1 and game.screen == "game", "restart resets current stage")
	var mobile_view := SubViewport.new()
	mobile_view.size = Vector2i(320, 700)
	root.add_child(mobile_view)
	var mobile = load("res://main.tscn").instantiate()
	mobile_view.add_child(mobile)
	await process_frame
	check(mobile.is_mobile_layout(), "320px uses tall mobile reflow")
	check(mobile.buttons.size() > 0 and mobile.buttons[0]["rect"].size.y >= 80, "mobile stage buttons are tall enough")
	var mobile_stage := mobile.buttons[0]["rect"] as Rect2
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = mobile.virtual_to_screen(mobile_stage.get_center())
	mobile._input(tap)
	check(mobile.screen == ("tutorial" if not mobile.tutorial_seen() else "game"), "mobile stage tap keeps hit testing aligned")
	mobile.start_play()
	mobile.queue_redraw()
	await process_frame
	var before_mobile: int = mobile.model.rotations[0]
	tap.position = mobile.virtual_to_screen(Vector2(162, 490))
	mobile._input(tap)
	check(mobile.model.rotations[0] != before_mobile, "mobile board tap maps to shifted board")
	mobile.queue_free()
	mobile_view.queue_free()
	game.queue_free()
	await process_frame
	var reloaded = load("res://main.tscn").instantiate()
	root.add_child(reloaded)
	await process_frame
	check(reloaded.unlocked >= 1, "new game loads saved progress")
	reloaded.queue_free()
	await process_frame
	print("RESULT: %d failures" % failures)
	quit(1 if failures else 0)
