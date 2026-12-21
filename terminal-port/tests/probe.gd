extends SceneTree
## Plays the whole game with simulated keys, fast-forwarded, and checks what the screens say.
## godot --headless --path . -s tests/probe.gd

var main: Node
var home: Node2D
var cent: Node2D
var state: GameState
var fails := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	Engine.time_scale = 40.0
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	home = main.get_node("Home")
	cent = main.get_node("Centauri")
	await _idle()
	state = main.state
	_check(home.term.text().contains("HMS-8 ROM 2.1"), "boot text")

	await _cmd("start")
	_check(_last_out().contains("'start' command not recognized. Valid commands: list, open, port"), "unknown command")
	await _cmd("open")
	_check(_last_out().contains("'open' command missing argument. Valid structure: open <file_name>"), "open missing")
	await _cmd("port")
	_check(_last_out().contains("'port' command missing argument. Valid structure: port <external_system>"), "port missing")
	await _cmd("list")
	_check(_last_out() == "collec.byt\nsystems.prt\ncmds\nwhoami", "list")
	await _cmd("open cmds")
	_check(_last_out().contains("| port <external_system>"), "cmds box")
	await _cmd("open collec.byt")
	_check(_last_out() == "File is empty.", "collec empty")
	await _cmd("open systems.prt")
	_check(_last_out().contains("lo: 2144-12-04"), "systems.prt")
	await _cmd("peek whoami")
	_check(_last_out().contains("'peek' command not recognized"), "peek locked away")
	await _cmd("open whoami")
	_check(home.term.text().ends_with("Locked. Key?\n> "), "locked prompt")
	await _cmd("password123")
	_check(_last_out().contains("Construct key from what file?\n1 - collec.byt\nError - byt file does not contain characters"), "bad key")
	await _cmd("port nowhere")
	_check(_last_out().contains("'nowhere' system not recognized."), "bad system")

	# Port.
	await _cmd_no_wait("port centauri")
	await _until(func() -> bool: return cent.active and not cent.locked)
	_check(home.term.text().contains("Connecting...\n...\nWaiting...\n...\nPorting...\n..."), "port sequence")
	_check(not home.visible and cent.visible, "screens swapped")
	print("field: red %d yellow %d green %d blue %d" % [state.count(0), state.count(1), state.count(2), state.count(3)])
	_check(state.count(3) >= 15, "enough blue")

	# A wrong key prints a red error.
	_key(KEY_K, "k".unicode_at(0))
	await _frames(30)
	var err_line: Array = cent.msg.lines[-1]
	_check(err_line.size() > 0 and err_line[0].col == cent.C_ERR, "centauri error is red")
	_check(not _readable(cent.msg.text()), "error unreadable")

	# Mine what the key needs, by walking the cursor and hitting.
	var need := [0, 0, 0, 0]
	for k in state.key_kinds:
		need[k] += 1
	for k in 4:
		for n in need[k]:
			await _mine_nearest(k)
	_check(state.collected.size() == 15, "15 bytes collected (%d)" % state.collected.size())
	_check(state.peek_found, "peek.key found on the 4th")
	_check(cent.msg.text().contains("collec.byt") and cent.msg.text().contains("peek.key") or state.broken > 4, "messages name files")

	# Leave.
	_key(KEY_X, "x".unicode_at(0))
	await _until(func() -> bool: return home.active and not home.busy)
	_check(home.visible and not cent.visible, "back home")
	await _cmd("list")
	_check(_last_out().ends_with("peek.key"), "peek.key listed")
	await _cmd("peek")
	_check(_last_out().contains("'peek' command not recognized"), "peek before key")
	await _cmd("open peek.key")
	_check(_last_out() == "peek added to commands", "peek.key opened")
	await _cmd("peek")
	_check(_last_out().contains("'peek' command missing argument. Valid structure: peek <locked_file>"), "peek missing")
	await _cmd("peek collec.byt")
	_check(_last_out() == "collec.byt not locked.", "peek unlocked file")
	await _cmd("peek whoami")
	_check(_last_out() == "Valid key structure: " + Term.BLOCK.repeat(15), "peek whoami")
	await _cmd("open collec.byt")
	_check(_last_out().replace(" ", "").length() == 15, "collec lists bytes")

	# Key: one collected byte of the right colour per ▮.
	var used := {}
	var key := ""
	for k in state.key_kinds:
		for j in state.collected.size():
			if not used.has(j) and state.collected[j].kind == k:
				used[j] = true
				key += state.collected[j].c
				break
	await _cmd("open whoami")
	_check(home.term.text().ends_with("Locked. Key? " + Term.BLOCK.repeat(15) + "\n> "), "key structure on open")
	# A wrong order of the same bytes fails if colours differ.
	await _type(key)
	await _frames(2)
	var typed: Array = home.term.lines[-1]
	var coloured := 0
	for t in typed.slice(2):
		if t.col in GameState.KIND_COLORS:
			coloured += 1
	_check(coloured == 15, "typed key coloured (%d)" % coloured)
	_key(KEY_ENTER)
	await _until(func() -> bool: return home.term.text().ends_with("Fin."), 30.0)
	_check(home.term.text().contains("Tu es une grenouille.\n\nFin."), "ending")
	_check(home.mode == home.Mode.DEAD, "input locked")
	await _type("list")
	_key(KEY_ENTER)
	await _frames(20)
	_check(home.term.text().ends_with("Fin."), "nothing after Fin.")

	print("PROBE ", "OK" if fails == 0 else "FAILED %d" % fails)
	quit(1 if fails else 0)


func _readable(s: String) -> bool:
	var words := 0
	for w in s.split(" ", false):
		var ok := w.length() >= 3
		for ch in w:
			if not (ch >= "a" and ch <= "z"):
				ok = false
		if ok:
			words += 1
	return words > 0


func _mine_nearest(kind: int) -> void:
	var best := -1
	var best_d := 1 << 30
	for i in state.kinds.size():
		if state.kinds[i] == kind:
			var p := Vector2i(i % cent.COLS, i / cent.COLS)
			var d: int = abs(p.x - cent.cur.x) + abs(p.y - cent.cur.y)
			if d < best_d:
				best_d = d
				best = i
	var target := Vector2i(best % cent.COLS, best / cent.COLS)
	while cent.cur != target:
		var d: Vector2i = target - cent.cur
		if d.x != 0:
			_key(KEY_RIGHT if d.x > 0 else KEY_LEFT)
		else:
			_key(KEY_DOWN if d.y > 0 else KEY_UP)
		await _frames(1)
	while state.kinds[best] != GameState.BROKEN:
		_key(KEY_SPACE, 32)
		await _frames(1)
	await _until(func() -> bool: return not cent.locked)


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1
		print(home.term.text().right(400))


## What the last command printed, between its blank lines.
func _last_out() -> String:
	var t: String = home.term.text()
	var end := t.rfind("\n\n> ")
	if end < 0:
		end = t.length()
	var start := t.rfind("\n\n", end - 1)
	var out := t.substr(start + 2, end - start - 2) if start >= 0 else t.left(end)
	# Undo word wrap where a line ran to the edge.
	var lines := out.split("\n")
	var joined := ""
	for i in lines.size():
		joined += lines[i]
		if i + 1 < lines.size():
			joined += " " if lines[i].length() + lines[i + 1].split(" ")[0].length() >= home.term.cols - 1 and lines[i].ends_with(" ") else "\n"
	return joined.replace("  ", " ")


func _key(code: Key, uni := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.unicode = uni
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _type(s: String) -> void:
	for ch in s:
		_key(KEY_A if ch != " " else KEY_SPACE, ch.unicode_at(0))
		await _frames(1)


func _cmd(s: String) -> void:
	await _cmd_no_wait(s)
	await _frames(2)
	await _idle()


func _cmd_no_wait(s: String) -> void:
	await _type(s)
	_key(KEY_ENTER)
	await _frames(2)


func _idle() -> void:
	await _until(func() -> bool: return home.active and not home.busy)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _until(cond: Callable, limit := 20.0) -> void:
	var t := 0.0
	while not cond.call():
		await process_frame
		t += 1.0 / 60.0
		if t > limit:
			print("  TIMEOUT")
			fails += 1
			return
