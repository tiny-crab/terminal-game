extends "res://tests/probe.gd"
## Saves frames of each screen, CRT included. Needs a window:
## godot --path . -s tests/render_screens.gd -- <out_dir>

var out := "user://shots"
var n := 0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Engine.time_scale = 8.0
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	home = main.get_node("Home")
	cent = main.get_node("Centauri")
	await _idle()
	state = main.state
	await _cmd("start")
	await _cmd("open cmds")
	await _cmd("open systems.prt")
	await _shot("home")
	await _cmd_no_wait("port centauri")
	await _until(func() -> bool: return cent.active and cent.dump.lines.size() > 20)
	await _shot("centauri_boot")
	await _until(func() -> bool: return cent.active and not cent.locked)
	# Wear some blocks in.
	for i in range(cent.COLS * 14 + 30, cent.COLS * 14 + 44):
		if state.kinds[i] != GameState.BROKEN:
			state.hits[i] = int(GameState.HARDNESS[state.kinds[i]] * float(i % 10) / 10.0)
	_key(KEY_K, 107)
	await _frames(20)
	await _mine_nearest(1)
	await _mine_nearest(0)
	await _mine_nearest(0)
	_key(KEY_LEFT)
	await _frames(3)
	for i in 2:
		_key(KEY_SPACE, 32)
		await _frames(2)
	await _shot("centauri")
	await _mine_nearest(2)
	# Mid-flash on the next break.
	await _mine_nearest_until_flash(0)
	await _shot("centauri_flash")
	await _until(func() -> bool: return not cent.locked)
	await _shot("centauri_peek")
	_key(KEY_Q, 113)
	await _until(func() -> bool: return cent.msg.show_cursor)
	await _frames(4)
	await _shot("centauri_exit")
	await _until(func() -> bool: return home.active and not home.busy)
	await _cmd("open peek.key")
	await _cmd("peek whoami")
	await _cmd("open collec.byt")
	await _cmd("open whoami")
	await _type("aB3xYz")
	await _frames(4)
	await _shot("home_key")
	print("SHOTS ", n)
	quit()


func _mine_nearest_until_flash(kind: int) -> void:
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
	while cent.flash_i < 0:
		_key(KEY_SPACE, 32)
		await _frames(1)
	await _frames(2)


func _shot(name: String) -> void:
	await _frames(3)
	var img := root.get_viewport().get_texture().get_image()
	n += 1
	img.save_png("%s/%02d_%s.png" % [out, n, name])
