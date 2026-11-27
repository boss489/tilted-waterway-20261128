extends Node2D

const Model = preload("res://model.gd")
const INK := Color("173f43")
const DEEP := Color("103238")
const TEAL := Color("2f7272")
const MINT := Color("80b5a2")
const CREAM := Color("f8efd9")
const PAPER := Color("fff9e9")
const CORAL := Color("e89173")
const GOLD := Color("e5b862")
const WATER := Color("93d8d9")
var model = Model.new()
var font: Font
var screen := "title"
var unlocked := 0
var selected := 0
var hint := -1
var feedback := ""
var clock := 0.0
var flow_time := 0.0
var flow_result: Dictionary = {}
var muted := false
var tone: AudioStreamPlayer
var buttons: Array = []

func _ready() -> void:
	font = load("res://assets/GowunDodum-Regular.ttf")
	var save := ConfigFile.new()
	if save.load("user://garden_progress.cfg") == OK:
		unlocked = clampi(int(save.get_value("garden", "unlocked", 0)), 0, 4)
	tone = AudioStreamPlayer.new()
	add_child(tone)
	queue_redraw()

func _process(delta: float) -> void:
	clock += delta
	if screen == "flow":
		flow_time += delta
		if flow_time > 0.32 * float(flow_result["path"].size()) + 0.38:
			finish_flow()
	queue_redraw()

func begin_level(index: int) -> void:
	if index < 0 or index > unlocked: return
	model.load_level(index)
	selected = 0
	hint = -1
	feedback = ""
	screen = "tutorial" if index == 0 and not tutorial_seen() else "game"
	queue_redraw()

func tutorial_seen() -> bool:
	var save := ConfigFile.new()
	return save.load("user://garden_progress.cfg") == OK and bool(save.get_value("garden", "tutorial", false))

func save_progress() -> void:
	var save := ConfigFile.new()
	save.set_value("garden", "unlocked", unlocked)
	save.set_value("garden", "tutorial", true)
	# Storage may be unavailable in private browser contexts; play stays possible.
	if save.save("user://garden_progress.cfg") != OK:
		feedback = "저장할 수 없지만 계속 플레이할 수 있어요"

func start_play() -> void:
	screen = "game"
	save_progress()
	queue_redraw()

func rotate_tile(cell: int) -> void:
	if screen != "game": return
	model.rotate(cell)
	selected = cell
	hint = -1
	feedback = ""
	beep(520.0, 0.045)
	queue_redraw()

func undo_move() -> void:
	if screen != "game": return
	if model.undo():
		hint = -1
		feedback = "한 수 되돌렸어요"
		beep(390.0, 0.055)
	else: feedback = "되돌릴 수가 없어요"
	queue_redraw()

func show_hint() -> void:
	if screen != "game": return
	hint = model.hint_cell()
	feedback = "빛나는 칸을 돌려 보세요" if hint >= 0 else "길이 이어졌어요. 물을 흘려 보세요!"
	queue_redraw()

func run_water() -> void:
	if screen != "game": return
	flow_result = model.trace()
	flow_time = 0.0
	screen = "flow"
	beep(650.0, 0.12)
	queue_redraw()

func finish_flow() -> void:
	if screen != "flow": return
	if flow_result["won"]:
		screen = "win"
		unlocked = model.next_unlock(model.level, unlocked)
		save_progress()
		beep(800.0, 0.18)
	else:
		screen = "fail"
		beep(280.0, 0.16)
	feedback = flow_result["reason"]
	queue_redraw()

func beep(pitch: float, duration: float) -> void:
	if muted: return
	var rate := 22050
	var count := int(rate * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var envelope := pow(1.0 - float(i) / count, 2.0)
		var wave := sin(TAU * pitch * float(i) / rate) * 0.65 + sin(TAU * pitch * 1.5 * float(i) / rate) * 0.18
		bytes.encode_s16(i * 2, int(clampf(wave * envelope * 10500.0, -32767.0, 32767.0)))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	sample.data = bytes
	tone.stream = sample
	tone.play()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo: return
	var key: int = event.keycode
	if key == KEY_M:
		muted = not muted
	elif screen == "title":
		if key == KEY_ENTER or key == KEY_SPACE: begin_level(0)
		elif key >= KEY_1 and key <= KEY_5: begin_level(key - KEY_1)
	elif screen == "tutorial":
		if key == KEY_ENTER or key == KEY_SPACE: start_play()
	elif screen == "game":
		match key:
			KEY_LEFT: selected = maxi(0, selected - 1)
			KEY_RIGHT: selected = mini(15, selected + 1)
			KEY_UP: selected = maxi(0, selected - 4)
			KEY_DOWN: selected = mini(15, selected + 4)
			KEY_ENTER: rotate_tile(selected)
			KEY_SPACE: run_water()
			KEY_Z, KEY_BACKSPACE: undo_move()
			KEY_H: show_hint()
			KEY_R: begin_level(model.level)
			KEY_ESCAPE: screen = "title"
	elif screen == "fail":
		if key == KEY_ENTER or key == KEY_SPACE: screen = "game"
		elif key == KEY_R: begin_level(model.level)
	elif screen == "win":
		if key == KEY_ENTER or key == KEY_SPACE:
			if model.level < 4: begin_level(model.level + 1)
			else: screen = "title"
	queue_redraw()

func is_mobile_layout() -> bool:
	return get_viewport_rect().size.x <= 480.0

func layout_scale() -> float:
	var dimensions := get_viewport_rect().size
	return dimensions.x / 720.0 if is_mobile_layout() else minf(dimensions.x / 720.0, dimensions.y / 850.0)

func virtual_to_screen(point: Vector2) -> Vector2:
	var dimensions := get_viewport_rect().size
	var factor := layout_scale()
	return point * factor if is_mobile_layout() else (dimensions - Vector2(720, 850) * factor) * 0.5 + point * factor

func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) and not (event is InputEventScreenTouch and event.pressed): return
	var p: Vector2 = (event.position - virtual_to_screen(Vector2.ZERO)) / layout_scale()
	for button in buttons:
		if button["rect"].has_point(p):
			perform(button["action"])
			get_viewport().set_input_as_handled()
			return
	if screen == "game":
		var board_shift := 280.0 if is_mobile_layout() else 0.0
		var col := int(floor((p.x - 96.0) / 132.0))
		var row := int(floor((p.y - board_shift - 204.0) / 132.0))
		if col >= 0 and col < 4 and row >= 0 and row < 4 and Rect2(96, 204 + board_shift, 528, 528).has_point(p):
			rotate_tile(row * 4 + col)
			get_viewport().set_input_as_handled()

func perform(action: String) -> void:
	if action.begins_with("level:"): begin_level(int(action.get_slice(":", 1)))
	elif action == "start": start_play()
	elif action == "undo": undo_move()
	elif action == "hint": show_hint()
	elif action == "run": run_water()
	elif action == "retry": screen = "game"
	elif action == "reset": begin_level(model.level)
	elif action == "next":
		if model.level == 4: screen = "title"
		else: begin_level(model.level + 1)
	elif action == "home": screen = "title"
	elif action == "mute": muted = not muted
	queue_redraw()

func label(text: String, x: float, y: float, size: int, color: Color = INK, width: float = 720.0) -> void:
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)

func panel(rect: Rect2, color: Color, border: Color = INK) -> void:
	draw_rect(Rect2(rect.position + Vector2(0, 5), rect.size), Color(DEEP, 0.25))
	draw_rect(rect, color)
	draw_rect(rect, border, false, 2.0)

func button(rect: Rect2, text: String, action: String, color: Color = CREAM) -> void:
	buttons.append({"rect": rect, "action": action})
	panel(rect, color)
	label(text, rect.position.x, rect.position.y + rect.size.y * 0.64, 23, INK, rect.size.x)

func leaf(center: Vector2, length: float, rotation: float, color: Color) -> void:
	var tip := center + Vector2.UP.rotated(rotation) * length
	var side := Vector2.RIGHT.rotated(rotation) * length * 0.42
	draw_colored_polygon(PackedVector2Array([center, center + side + (tip - center) * 0.55, tip, center - side + (tip - center) * 0.55]), color)
	draw_line(center, tip, Color(color, 0.6), 1.5)

func flower(center: Vector2, number: int, grown: bool, size: float = 23.0) -> void:
	draw_line(center + Vector2(0, 18), center + Vector2(0, -7), TEAL, 3)
	leaf(center + Vector2(0, 5), 15, -0.9, MINT)
	leaf(center + Vector2(0, 2), 13, 0.9, TEAL)
	for i in range(5):
		var petals := center + Vector2.UP.rotated(i * TAU / 5.0 + clock * 0.02) * (size * 0.55)
		draw_circle(petals, size * 0.38, CORAL if grown else Color("c8bfb0"))
	draw_circle(center, size * 0.45, GOLD if grown else CREAM)
	label(str(number), center.x - size, center.y + size * 0.27, int(size * 0.85), INK, size * 2)

func draw_garden() -> void:
	draw_rect(Rect2(0, 0, 720, 850), CREAM)
	for i in range(18):
		var x := float((i * 137 + 35) % 720)
		var y := float((i * 229 + 56) % 850)
		leaf(Vector2(x, y), 15 + i % 7, sin(float(i) * 2.4), Color(MINT, 0.18))
	for i in range(5):
		draw_arc(Vector2(360, 425), 360 + i * 37, PI, TAU, 64, Color(TEAL, 0.055), 2)
	draw_rect(Rect2(0, 0, 720, 17), TEAL)
	draw_rect(Rect2(0, 833, 720, 17), TEAL)

func draw_header() -> void:
	label("물길 정원", 0, 57, 25, TEAL)
	label("기울어진 수로", 0, 106, 48, INK)
	draw_line(Vector2(240, 124), Vector2(480, 124), CORAL, 3)

func draw_board() -> void:
	var trace: Dictionary = model.trace()
	panel(Rect2(81, 190, 558, 558), Color("d9e4ce"), TEAL)
	for i in range(16):
		var x := 96.0 + (i % 4) * 132.0
		var y := 204.0 + (i / 4) * 132.0
		var center := Vector2(x + 66, y + 66)
		var cell_rect := Rect2(x + 2, y + 2, 128, 128)
		var background := PAPER if (i + i / 4) % 2 == 0 else Color("e9ddbd")
		panel(cell_rect, background, Color("b4bda3"))
		for grain in range(3):
			draw_line(Vector2(x + 14, y + 19 + grain * 41), Vector2(x + 33 + grain * 13, y + 16 + grain * 41), Color(TEAL, 0.12), 2)
		var ports: int = model.ports(model.types[i], model.rotations[i])
		for d in range(4):
			if ports & (1 << d):
				var endpoint := center + Vector2.UP.rotated(d * PI * 0.5) * 61
				draw_line(center, endpoint, Color("b79a70"), 35, true)
				draw_line(center, endpoint, Color("5c9691"), 22, true)
				draw_line(center, endpoint, Color("9cc9bd"), 7, true)
		draw_circle(center, 22, Color("b79a70"))
		draw_circle(center, 16, Color("95c8b8"))
		if trace["path"].has(i):
			draw_arc(center, 34, clock * 1.8, clock * 1.8 + PI * 1.55, 24, Color(WATER, 0.72), 5)
		if i == selected and screen == "game":
			draw_rect(cell_rect.grow(-3), CORAL, false, 4)
		if i == hint and screen == "game":
			draw_arc(center, 48, 0, TAU, 32, Color(GOLD, 0.65 + 0.3 * sin(clock * 5)), 6)
		var flower_no: int = model.goals.find(i)
		if flower_no >= 0:
			flower(center + Vector2(28, -29), flower_no + 1, trace["visited"].has(i), 20)
		if i == 0:
			draw_circle(center + Vector2(-37, 35), 13, WATER)
			label("시작", x + 9, y + 115, 17, INK, 60)
		if i == 15:
			draw_arc(center + Vector2(37, 34), 14, 0, PI, 14, TEAL, 4)
			label("도착", x + 64, y + 115, 17, INK, 60)
	# Animated bead follows the preview, then the actual flow.
	var path: Array = flow_result["path"] if screen == "flow" else trace["path"]
	if path.size() > 0:
		var fractional := flow_time / 0.32 if screen == "flow" else clock * 0.43
		var segment := clampi(int(floor(fractional)) % path.size(), 0, path.size() - 1)
		var cell: int = path[segment]
		var next_cell: int = path[mini(segment + 1, path.size() - 1)]
		var a := Vector2(162 + cell % 4 * 132, 270 + cell / 4 * 132)
		var b := Vector2(162 + next_cell % 4 * 132, 270 + next_cell / 4 * 132)
		var bead := a.lerp(b, fmod(fractional, 1.0))
		draw_circle(bead + Vector2(1, 4), 13, Color(DEEP, 0.28))
		draw_circle(bead, 11, WATER)
		draw_circle(bead + Vector2(-3, -3), 3, PAPER)

# At phone widths the same 720-wide board fits horizontally, while the
# extra vertical canvas is used for readable instructions and larger targets.
func draw_mobile() -> void:
	var height := get_viewport_rect().size.y / layout_scale()
	draw_rect(Rect2(0, 0, 720, height), CREAM)
	draw_rect(Rect2(0, 0, 720, 18), TEAL)
	draw_rect(Rect2(0, height - 18, 720, 18), TEAL)
	label("물길 정원", 0, 120, 34, TEAL)
	label("기울어진 수로", 0, 215, 62)
	draw_line(Vector2(190, 235), Vector2(530, 235), CORAL, 4)
	match screen:
		"title":
			label("돌려서 잇고,", 0, 355, 38, TEAL)
			label("순서대로 피워요", 0, 412, 38, TEAL)
			panel(Rect2(70, 475, 580, 290), Color("dbebd9"), TEAL)
			for i in range(4):
				draw_arc(Vector2(170 + i * 125, 610), 43, PI * 0.2 + i * 0.75, PI * 1.8 + i * 0.75, 20, TEAL, 11)
				flower(Vector2(170 + i * 125, 620), i + 1, true, 25)
			label("한 방울의 길을 만드세요", 0, 855, 36)
			label("열린 단계 선택 · 이어하기", 0, 925, 31, TEAL)
			for i in range(5):
				var x := 65.0 + i * 119.0
				if i <= unlocked: button(Rect2(x, 1000, 108, 110), "%02d" % (i + 1), "level:%d" % i, PAPER)
				else:
					panel(Rect2(x, 1000, 108, 90), Color("d9d4c3"), MINT)
					label("잠김", x, 1059, 28, TEAL, 108)
			label("각 단계마다 길과 화분 순서가 달라요", 0, 1190, 29, TEAL)
			label("버튼을 눌러 시작하세요", 0, 1250, 31, TEAL)
		"tutorial":
			panel(Rect2(54, 315, 612, 980), PAPER, TEAL)
			label("정원 관리인의 짧은 편지", 0, 405, 38)
			flower(Vector2(360, 515), 1, true, 47)
			label("① 칸을 눌러 수로를", 0, 660, 35)
			label("90° 회전하세요", 0, 711, 35)
			label("② 빛나는 물방울의 길을", 0, 795, 34)
			label("미리 보세요", 0, 846, 34)
			label("③ 화분 1 → 2 → 저장조", 0, 930, 34)
			label("순으로 연결하세요!", 0, 981, 34)
			button(Rect2(95, 1100, 530, 110), "정원으로 들어가기  →", "start", CORAL)
		"game", "flow", "fail", "win":
			label("%02d / 05 · %s" % [model.level + 1, Model.NAMES[model.level]], 0, 365, 35, TEAL)
			draw_set_transform(Vector2(0, 280 * layout_scale()), 0, Vector2.ONE * layout_scale())
			draw_board()
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * layout_scale())
			if screen == "game":
				button(Rect2(45, 1110, 300, 100), "↶ 되돌리기", "undo", PAPER)
				button(Rect2(375, 1110, 300, 100), "힌트", "hint", PAPER)
				button(Rect2(45, 1235, 440, 110), "물 흘리기  ▶", "run", CORAL)
				button(Rect2(505, 1235, 170, 110), "처음", "reset", PAPER)
				if feedback != "": label(feedback, 0, 1080, 29)
			elif screen == "flow":
				label("물방울이 수로를 따라 흘러요…", 0, 1190, 33, TEAL)
			else:
				draw_rect(Rect2(0, 400, 720, 700), Color(DEEP, 0.55))
				panel(Rect2(55, 590, 610, 415), PAPER, CORAL if screen == "fail" else TEAL)
				if screen == "win":
					flower(Vector2(360, 670), model.goals.size(), true, 38)
					label("정원에 물이 닿았어요!", 0, 780, 40)
					label("%02d번째 수로를 완성했습니다" % (model.level + 1), 0, 840, 31, TEAL)
					button(Rect2(125, 875, 470, 105), "모두 완료 · 단계 선택" if model.level == 4 else "다음 정원  →", "next", CORAL)
				else:
					label("물이 길을 잃었어요", 0, 700, 40)
					label(feedback, 0, 775, 31, TEAL)
					button(Rect2(80, 850, 265, 105), "수정하기", "retry", CORAL)
					button(Rect2(375, 850, 265, 105), "다시 시작", "reset", CREAM)
	if screen != "flow": button(Rect2(25, 25, 160, 90), "소리" if muted else "음악 ♪", "mute", PAPER)

func _draw() -> void:
	var dims := get_viewport_rect().size
	var sf := minf(dims.x / 720.0, dims.y / 850.0)
	draw_rect(Rect2(Vector2.ZERO, dims), DEEP)
	draw_set_transform((dims - Vector2(720, 850) * sf) * 0.5, 0, Vector2.ONE * sf)
	buttons.clear()
	if is_mobile_layout():
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * layout_scale())
		draw_mobile()
		draw_set_transform(Vector2.ZERO)
		return
	draw_garden()
	draw_header()
	match screen:
		"title":
			label("돌려서 잇고, 순서대로 피워요", 0, 161, 24, TEAL)
			panel(Rect2(97, 191, 526, 215), Color("dbebd9"), TEAL)
			for i in range(4):
				draw_arc(Vector2(195 + i * 110, 280), 37, PI * 0.2 + i * 0.75, PI * 1.8 + i * 0.75, 20, TEAL, 11)
				flower(Vector2(195 + i * 110, 288), i + 1, true, 19)
			label("한 방울의 길을 만드세요", 0, 452, 27, INK)
			label("열린 단계 선택 · 이어하기", 0, 497, 20, TEAL)
			for i in range(5):
				var x := 85.0 + i * 112.0
				if i <= unlocked: button(Rect2(x, 530, 100, 66), "%02d" % (i + 1), "level:%d" % i, PAPER)
				else:
					panel(Rect2(x, 530, 100, 66), Color("d9d4c3"), MINT)
					label("잠김", x, 573, 18, TEAL, 100)
			label("각 단계는 길과 화분 순서가 달라집니다", 0, 657, 19, TEAL)
			label("키보드 1–5 또는 버튼으로 시작", 0, 693, 19, TEAL)
		"tutorial":
			panel(Rect2(76, 181, 568, 498), PAPER, TEAL)
			label("정원 관리인의 짧은 편지", 0, 237, 30, INK)
			flower(Vector2(360, 314), 1, true, 39)
			label("① 칸을 눌러 수로를 90° 회전하세요", 0, 388, 22)
			label("② 빛나는 물방울의 길을 미리 보세요", 0, 431, 22)
			label("③ 화분 1 → 2 → 저장조 순으로 연결!", 0, 474, 22)
			label("키: 방향키·Enter 회전 / Space 물 흘리기", 0, 519, 19, TEAL)
			button(Rect2(192, 557, 336, 75), "정원으로 들어가기  →", "start", CORAL)
		"game", "flow", "fail", "win":
			label("%02d / 05   ·   %s" % [model.level + 1, Model.NAMES[model.level]], 0, 158, 24, TEAL)
			draw_board()
			if screen == "game":
				button(Rect2(80, 756, 133, 64), "↶  되돌리기", "undo", PAPER)
				button(Rect2(225, 756, 108, 64), "힌트", "hint", PAPER)
				button(Rect2(345, 756, 185, 64), "물 흘리기  ▶", "run", CORAL)
				button(Rect2(541, 756, 100, 64), "처음", "reset", PAPER)
				if feedback != "": label(feedback, 0, 188, 17, INK)
			elif screen == "flow":
				label("물방울이 수로를 따라 흘러요…", 0, 801, 24, TEAL)
			else:
				draw_rect(Rect2(0, 0, 720, 850), Color(DEEP, 0.55))
				panel(Rect2(86, 293, 548, 350), PAPER, CORAL if screen == "fail" else TEAL)
				if screen == "win":
					flower(Vector2(360, 353), model.goals.size(), true, 34)
					label("정원에 물이 닿았어요!", 0, 421, 32)
					label("%02d번째 수로를 완성했습니다" % (model.level + 1), 0, 466, 22, TEAL)
					button(Rect2(194, 511, 332, 75), "모두 완료 · 단계 선택" if model.level == 4 else "다음 정원  →", "next", CORAL)
				else:
					label("물이 길을 잃었어요", 0, 372, 32)
					label(feedback, 0, 425, 21, TEAL)
					button(Rect2(151, 502, 196, 72), "수정하기", "retry", CORAL)
					button(Rect2(363, 502, 196, 72), "다시 시작", "reset", CREAM)
	if screen != "flow":
		button(Rect2(17, 19, 85, 47), "소리" if muted else "음악 ♪", "mute", PAPER)
	if screen == "game": label("←→↑↓ 이동 · Enter 회전 · Space 실행 · Z 되돌리기 · H 힌트", 0, 839, 15, CREAM)
	draw_set_transform(Vector2.ZERO)
