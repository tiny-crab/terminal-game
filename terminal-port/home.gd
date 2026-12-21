extends Node2D
## The home system: a plain, dependable shell. Big type, warm phosphor, nothing out of place.

signal port_requested

const BG := Color("#14110f")
const C_OUT := Color("#d1b187")
const C_IN := Color("#d2c9a5")
const C_DIM := Color("#847875")
const C_PROMPT := Color("#ba9158")
const C_BOX := Color("#927441")
const C_ERR := Color("#c77b58")
const C_OK := Color("#8caba1")
const MAX_INPUT := 40
const BASE_FILES: Array[String] = ["collec.byt", "systems.prt", "cmds", "whoami"]

enum Mode { CMD, KEY, DEAD }

@onready var term: Term = $Term

var state: GameState
var sfx: Sfx
var active := false
var busy := true
var mode := Mode.CMD
var input := ""
var input_col := 0
var history: Array[String] = []
var hist_i := 0
var typeahead: Array[InputEventKey] = []


func setup(s: GameState, fx: Sfx) -> void:
	state = s
	sfx = fx
	term.bg = BG
	term.cursor_color = C_IN
	term.ticked.connect(func() -> void: sfx.play("tick", randf_range(0.9, 1.1), -16.0))


func _draw() -> void:
	draw_rect(Rect2(-512, -512, 2048, 1792), BG)


func boot() -> void:
	active = true
	busy = true
	visible = true
	term.show_cursor = false
	sfx.play("power", 1.0, -4.0)
	await _wait(1.0)
	sfx.ambient("hum", -30.0, 2.0)
	term.show_cursor = true
	await _wait(0.6)
	await term.write("HMS-8 ROM 2.1", C_DIM, Term.Mode.CHAR, 0.025)
	term.newline()
	await _wait(0.3)
	term.say("RAM ", C_DIM)
	var at := term.col()
	for k in range(0, 641, 16):
		term.trim_line(at)
		term.say("%04dK" % k, C_DIM)
		await _wait(0.03)
	term.say(" ", C_DIM)
	await _wait(0.2)
	term.say("OK", C_OK)
	term.newline()
	await _wait(0.25)
	await term.write("DSK0 ", C_DIM, Term.Mode.WORD)
	await _wait(0.45)
	term.say("OK", C_OK)
	term.newline()
	await _wait(0.25)
	await term.write("CLK 2187-06-11 04:12", C_DIM, Term.Mode.CHAR, 0.02)
	term.newline()
	await _wait(0.5)
	term.newline()
	_prompt()


## Back from another system: the session carries on where it left off.
func resume() -> void:
	active = true
	busy = true
	visible = true
	typeahead.clear()
	sfx.play("power", 1.3, -10.0)
	sfx.ambient("hum", -30.0, 1.0)
	term.show_cursor = true
	await _wait(0.5)
	_prompt()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _prompt() -> void:
	term.say("> ", C_PROMPT)
	input = ""
	input_col = term.col()
	busy = false
	term.show_cursor = true
	while not typeahead.is_empty() and not busy and active:
		_key(typeahead.pop_front())


# --- input ------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	if mode == Mode.DEAD:
		return
	if busy:
		if typeahead.size() < 64:
			typeahead.append(event)
		return
	_key(event)


func _key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			sfx.play("key", 0.8, -6.0)
			_submit()
			return
		KEY_BACKSPACE:
			if input.length() > 0:
				input = input.left(-1)
				_render_input()
				sfx.play("key", 0.85, -10.0)
			return
		KEY_UP:
			_history(-1)
			return
		KEY_DOWN:
			_history(1)
			return
	var u := e.unicode
	if u < 32 or u == 127 or input.length() >= MAX_INPUT or not term.font.has_char(u):
		return
	input += char(u)
	_render_input()
	sfx.play("key", randf_range(0.9, 1.15), -8.0)


func _history(step: int) -> void:
	if mode != Mode.CMD or history.is_empty():
		return
	hist_i = clampi(hist_i + step, 0, history.size())
	input = history[hist_i] if hist_i < history.size() else ""
	_render_input()
	sfx.play("key", 1.2, -12.0)


func _render_input() -> void:
	term.trim_line(input_col)
	var kinds: Array[int] = []
	if mode == Mode.KEY and state.whoami_peeked:
		kinds = state.match_key(input).kinds
	for i in input.length():
		var color := C_IN
		if i < kinds.size() and kinds[i] >= 0:
			color = GameState.KIND_COLORS[kinds[i]]
		term.put(input[i], color)


func _submit() -> void:
	busy = true
	var line := input
	input = ""
	term.newline()
	if mode == Mode.KEY:
		mode = Mode.CMD
		await _try_key(line)
	elif line.strip_edges() == "":
		_prompt()
		return
	else:
		history.append(line)
		hist_i = history.size()
		term.newline()
		await _run(line)
	if busy and active and mode != Mode.DEAD:
		term.newline()
		_prompt()


# --- commands ---------------------------------------------------------------

func _commands() -> Array[String]:
	var c: Array[String] = ["list", "open", "port"]
	if state.peek_unlocked:
		c.append("peek")
	return c


func _files() -> Array[String]:
	var f: Array[String] = []
	f.append_array(BASE_FILES)
	if state.peek_found:
		f.append("peek.key")
	return f


func _run(line: String) -> void:
	var parts := line.strip_edges().split(" ", false)
	var cmd := parts[0].to_lower()
	var arg := parts[1] if parts.size() > 1 else ""
	if not cmd in _commands():
		await _err("'%s' command not recognized. Valid commands: %s" % [parts[0], ", ".join(_commands())])
		return
	match cmd:
		"list":
			for f in _files():
				await _line(f, C_OUT)
		"open":
			await _open(arg)
		"port":
			await _port(arg)
		"peek":
			await _peek(arg)


func _err(text: String) -> void:
	sfx.play("beep", 1.0, -8.0)
	await term.write(text, C_ERR, Term.Mode.WORD)
	term.newline()


func _missing(cmd: String, structure: String) -> void:
	await _err("'%s' command missing argument. Valid structure: %s %s" % [cmd, cmd, structure])


func _line(text: String, color: Color, mode_ := Term.Mode.LINE) -> void:
	await term.write(text, color, mode_)
	term.newline()


func _find(arg: String) -> String:
	var f := arg.to_lower()
	return f if f in _files() else ""


func _open(arg: String) -> void:
	if arg == "":
		await _missing("open", "<file_name>")
		return
	var f := _find(arg)
	if f == "":
		await _err("'%s' file not recognized." % arg)
		return
	match f:
		"cmds":
			var rows: Array[String] = [
				"list", "   shows files in system",
				"open <file_name>", "   opens a file",
				"port <external_system>", "   ports to a system defined in a .prt file",
			]
			if state.peek_unlocked:
				rows.append_array(["peek <locked_file>", "   shows the key structure of a locked file"])
			await _box(rows)
		"systems.prt":
			await _box(["centauri", "   445-6.ft", "   lo: 2144-12-04", "   ca: 2139-03-15"])
		"collec.byt":
			if state.collected.is_empty():
				await _line("File is empty.", C_OUT)
			else:
				var segs := []
				for it in state.collected:
					segs.append([it.c, GameState.KIND_COLORS[it.kind]])
					segs.append([" ", C_OUT])
				await term.write_segs(segs, Term.Mode.CHAR, 0.04)
				term.newline()
		"peek.key":
			state.peek_unlocked = true
			sfx.play("msg", 0.5, -10.0)
			await _line("peek added to commands", C_OUT, Term.Mode.WORD)
		"whoami":
			await _locked()


func _box(rows: Array[String]) -> void:
	var w := 0
	for r in rows:
		w = maxi(w, r.length())
	var edge := "-".repeat(w + 4)
	var body: Array[String] = [""]
	body.append_array(rows)
	body.append("")
	await _line(edge, C_BOX)
	for r in body:
		await term.write_segs([["| ", C_BOX], [r.rpad(w), C_OUT], [" |", C_BOX]], Term.Mode.INSTANT)
		term.newline()
		await _wait(term.line_delay)
	await _line(edge, C_BOX)


func _blocks() -> Array:
	var segs := []
	for k in state.key_kinds:
		segs.append([Term.BLOCK, GameState.KIND_COLORS[k]])
	return segs


func _locked() -> void:
	await term.write("Locked. Key?", C_OUT, Term.Mode.WORD)
	if state.whoami_peeked:
		term.say(" ", C_OUT)
		await term.write_segs(_blocks(), Term.Mode.CHAR, 0.03)
	term.newline()
	mode = Mode.KEY
	_prompt()


func _try_key(key: String) -> void:
	await _line("Construct key from what file?", C_OUT, Term.Mode.WORD)
	await _wait(0.2)
	await _line("1 - collec.byt", C_OUT)
	await _wait(0.8)
	if state.match_key(key).valid:
		await _whoami()
	else:
		await _err("Error - byt file does not contain characters needed to construct key.")


func _whoami() -> void:
	mode = Mode.DEAD
	sfx.play("msg", 0.7, -8.0)
	term.newline()
	await _line("Tu es une grenouille.", C_IN)
	term.newline()
	sfx.ambient_stop(3.0)
	term.show_cursor = true
	await _wait(3.0)
	await term.write("Fin.", C_IN, Term.Mode.CHAR, 0.4)


func _peek(arg: String) -> void:
	if arg == "":
		await _missing("peek", "<locked_file>")
		return
	var f := _find(arg)
	if f == "":
		await _err("'%s' file not recognized." % arg)
		return
	if f != "whoami":
		await _err("%s not locked." % f)
		return
	state.whoami_peeked = true
	await term.write("Valid key structure: ", C_OUT, Term.Mode.WORD)
	await term.write_segs(_blocks(), Term.Mode.CHAR, 0.05)
	term.newline()


func _port(arg: String) -> void:
	if arg == "":
		await _missing("port", "<external_system>")
		return
	if arg.to_lower() != "centauri":
		await _err("'%s' system not recognized." % arg)
		return
	var steps := [["Connecting", "dial"], ["Waiting", "shriek"], ["Porting", "hiss"]]
	await _dots()
	for s in steps:
		sfx.play(s[1], 1.0, -10.0)
		await term.write(s[0], C_OUT, Term.Mode.CHAR)
		await _dots()
		await _dots()
	for i in 3:
		term.newline()
	sfx.ambient_stop(0.8)
	await _wait(0.6)
	term.show_cursor = false
	active = false
	port_requested.emit()


## Three dots, one at a time, then a line break.
func _dots() -> void:
	for i in 3:
		term.put(".", C_DIM)
		sfx.play("tick", 0.8, -14.0)
		await _wait(0.2)
	term.newline()
