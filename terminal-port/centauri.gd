extends Node2D
## Centauri: a corrupted system read as raw bytes. Small type, a field of coloured ▮,
## and nothing legible but the names of the files it hands back.

signal exited

const BG := Color("#1f102a")
const C_CURSOR := Color("#ffffff")
const C_ERR := Color("#ea6262")
const C_EXIT := Color("#fcef8d")
const C_MSG := Color("#ffffff")
const C_KEY := Color("#6bc96c")
const DUMP_COLORS: Array[Color] = [Color("#4a3052"), Color("#7b5480"), Color("#a6859f"), Color("#873555"), Color("#611851"), Color("#a6555f")]
const DUMP_BRIGHT: Array[Color] = [Color("#ea6262"), Color("#fcef8d"), Color("#6bc96c"), Color("#6d80fa"), Color("#d9bdc8")]
const CODES: Array[String] = ["NUL", "SOH", "STX", "ETX", "EOT", "ENQ", "DLE", "DC1", "DC3", "DC4", "NAK", "SYN", "ETB", "ESC", "SUB", "FS", "GS", "RS", "US", "VT", "FF", "SO", "SI", "EM"]
const GARBLE_SOURCE := "¡¢£¤¥¦§¨©ª«¬®¯°±²³´µ¶·¸¹º»¼½¾¿ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖ×ØÙÚÛÜÝÞßàáâãäåæçèéêëìíîïðñòóôõö÷øùúûüýþÿ#$%&*+/<=>@[]^_{|}~\\"
const CELL := Vector2i(12, 18)
const UNIT := 2
const BLOCK := Vector2i(4, 6)
const COLS := 76
const ROWS := 33
const ORIGIN := Vector2(56, 44)
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
const HIT_TIME := 0.12
const PITCH: Array[float] = [1.25, 1.0, 0.82, 0.66]

@onready var dump: Term = $Dump
@onready var msg: Term = $Msg

var state: GameState
var sfx: Sfx
var active := false
var locked := true
## Field rows drawn so far (the field wipes in and out by row).
var reveal := 0
var cur := Vector2i(COLS / 2, ROWS / 2)
## Block index -> seconds left of its hit shudder.
var anim := {}
var flash_i := -1
var flash_c := ""
var flash_col := Color.WHITE
var glitch_row := -1
var glitch_dx := 0.0
var glitch_t := 0.0
var next_glitch := 5.0
var blink := 0.0
var pool := ""
var rng := RandomNumberGenerator.new()


func setup(s: GameState, fx: Sfx) -> void:
	state = s
	sfx = fx
	rng.randomize()
	for t: Term in [dump, msg]:
		t.bg = BG
	for ch in GARBLE_SOURCE:
		if dump.font.has_char(ch.unicode_at(0)):
			pool += ch


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func enter() -> void:
	visible = true
	active = true
	locked = true
	reveal = 0
	anim.clear()
	flash_i = -1
	msg.clear()
	dump.clear()
	msg.show_cursor = false
	dump.show_cursor = false
	state.visits += 1
	sfx.play("static", 1.0, -6.0)
	await _wait(0.25)
	sfx.ambient("drone", -12.0, 1.5)
	var n := dump.rows if state.visits == 1 else 18
	for l in n:
		dump.say_segs(_dump_line())
		dump.newline()
		if rng.randf() < 0.35:
			sfx.play("tick", rng.randf_range(0.5, 1.5), -12.0)
		await _wait(rng.randf_range(0.015, 0.06))
	await _wait(0.35)
	sfx.play("glitch", 0.6, -8.0)
	dump.clear()
	for r in ROWS:
		reveal = r + 1
		if r % 3 == 0:
			sfx.play("move", 0.7, -14.0)
		await _wait(0.018)
	blink = 0.0
	next_glitch = rng.randf_range(3.0, 7.0)
	locked = false


func _process(delta: float) -> void:
	if not active:
		return
	blink += delta
	for i in anim.keys():
		anim[i] -= delta
		if anim[i] <= 0.0:
			anim.erase(i)
	if glitch_t > 0.0:
		glitch_t -= delta
		if glitch_t <= 0.0:
			glitch_row = -1
	elif not locked:
		next_glitch -= delta
		if next_glitch <= 0.0:
			glitch_row = rng.randi_range(0, ROWS - 1)
			glitch_dx = CELL.x * (1 if rng.randf() < 0.5 else -1)
			glitch_t = 0.09
			next_glitch = rng.randf_range(3.0, 9.0)
			sfx.play("glitch", rng.randf_range(0.7, 1.2), -16.0)
	queue_redraw()


# --- input ------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not active or not event is InputEventKey or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	if locked:
		return
	var e := event as InputEventKey
	match e.keycode:
		KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK:
			return
		KEY_LEFT:
			_move(Vector2i.LEFT)
		KEY_RIGHT:
			_move(Vector2i.RIGHT)
		KEY_UP:
			_move(Vector2i.UP)
		KEY_DOWN:
			_move(Vector2i.DOWN)
		KEY_SPACE:
			_hit()
		KEY_Q, KEY_X:
			if not e.echo:
				_exit()
		_:
			if not e.echo:
				_error()


func _move(d: Vector2i) -> void:
	var to := Vector2i(clampi(cur.x + d.x, 0, COLS - 1), clampi(cur.y + d.y, 0, ROWS - 1))
	if to == cur:
		sfx.play("thud", 1.6, -18.0)
		return
	cur = to
	blink = 0.0
	sfx.play("move", rng.randf_range(0.9, 1.1), -14.0)


func _hit() -> void:
	var i := cur.y * COLS + cur.x
	var k := state.kinds[i]
	if k == GameState.BROKEN:
		sfx.play("thud", rng.randf_range(0.9, 1.1), -10.0)
		return
	state.hits[i] += 1
	anim[i] = HIT_TIME
	blink = 0.0
	sfx.play("hit", PITCH[k] * rng.randf_range(0.95, 1.05), -4.0)
	if state.hits[i] >= GameState.HARDNESS[k]:
		_break(i, k)


func _break(i: int, k: int) -> void:
	locked = true
	state.kinds[i] = GameState.BROKEN
	anim.erase(i)
	var base: Color = GameState.KIND_COLORS[k]
	flash_i = i
	flash_c = state.chars[i]
	sfx.play("break", PITCH[k], -2.0)
	for n in 3:
		flash_col = base.lerp(Color.WHITE, 0.55)
		sfx.play("flash", 1.0 + n * 0.12, -8.0)
		await _wait(0.13)
		flash_col = base.darkened(0.7)
		await _wait(0.13)
	flash_i = -1
	var count := state.collect(flash_c, k)
	await _say(_garble(rng.randi_range(16, 40)) + " collec.byt", C_MSG, "msg")
	if count == GameState.PEEK_AT:
		state.peek_found = true
		await _say(_garble(rng.randi_range(16, 34)) + " peek.key", C_KEY, "keyfile")
	locked = false


## Prints a message on the bottom lines, dimming the ones before it.
func _say(text: String, color: Color, sound: String) -> void:
	msg.interrupt()
	msg.fade(0.45)
	if msg.col() > 0:
		msg.newline()
	sfx.play(sound, 1.0, -6.0)
	await msg.write(text, color, Term.Mode.WORD, 0.035)


func _error() -> void:
	sfx.play("err", rng.randf_range(0.93, 1.07), -6.0)
	_say(_garble(rng.randi_range(10, 36)), C_ERR, "tick")


func _exit() -> void:
	locked = true
	msg.interrupt()
	msg.fade(0.45)
	if msg.col() > 0:
		msg.newline()
	sfx.play("exit", 1.0, -6.0)
	await msg.write(_garble(rng.randi_range(14, 30)), C_EXIT, Term.Mode.CHAR, 0.025)
	msg.cursor_color = C_EXIT
	msg.show_cursor = true
	await _wait(1.6)
	msg.show_cursor = false
	sfx.ambient_stop(0.6)
	sfx.play("static", 1.0, -10.0)
	for r in range(ROWS - 1, -1, -1):
		reveal = r
		await _wait(0.012)
	msg.clear()
	dump.clear()
	await _wait(0.2)
	active = false
	visible = false
	exited.emit()


# --- garble -----------------------------------------------------------------

func _garble(n: int) -> String:
	var s := ""
	var run := rng.randi_range(2, 8)
	for i in n:
		if run == 0 and i < n - 1:
			s += " "
			run = rng.randi_range(2, 8)
			continue
		s += pool[rng.randi_range(0, pool.length() - 1)]
		run -= 1
	return s.strip_edges()


## One line of the boot dump: bytes in dim colours, control codes in reverse video.
func _dump_line() -> Array:
	var segs := []
	var length := COLS if rng.randf() < 0.6 else rng.randi_range(8, COLS)
	var at := 0
	while at < length:
		var r := rng.randf()
		if r < 0.07 and at + 3 < length:
			var code := CODES[rng.randi_range(0, CODES.size() - 1)]
			segs.append([code, DUMP_COLORS[rng.randi_range(1, 2)], true])
			at += code.length()
		elif r < 0.13:
			segs.append([" ", BG])
			at += 1
		else:
			var color := DUMP_COLORS[rng.randi_range(0, DUMP_COLORS.size() - 1)]
			if rng.randf() < 0.04:
				color = DUMP_BRIGHT[rng.randi_range(0, DUMP_BRIGHT.size() - 1)]
			segs.append([pool[rng.randi_range(0, pool.length() - 1)], color])
			at += 1
	return segs


# --- drawing ----------------------------------------------------------------

static func _hash01(i: int, u: int, v: int) -> float:
	return fposmod(sin(i * 12.9898 + u * 78.233 + v * 37.719) * 43758.5453, 1.0) * 0.999


func _draw() -> void:
	draw_rect(Rect2(-512, -512, 2048, 1792), BG)
	if not active:
		return
	var base := dump.baseline()
	for r in reveal:
		var dx := glitch_dx if r == glitch_row else 0.0
		for c in COLS:
			var i := r * COLS + c
			var p := ORIGIN + Vector2(c * CELL.x + dx, r * CELL.y)
			var k := state.kinds[i]
			if k == GameState.BROKEN:
				if i == flash_i:
					_draw_char(p, flash_c, flash_col, base)
				continue
			_draw_block(p, i, k, base)
	if reveal >= ROWS:
		if fmod(blink, 1.0) < 0.55:
			var p := ORIGIN + Vector2(cur.x * CELL.x, cur.y * CELL.y)
			var bx := p.x + (CELL.x - BLOCK.x * UNIT) / 2.0
			var by := p.y + base - BLOCK.y * UNIT
			draw_rect(Rect2(bx - 3, by - 3, BLOCK.x * UNIT + 6, BLOCK.y * UNIT + 6), C_CURSOR, false, UNIT)


func _draw_char(p: Vector2, c: String, color: Color, base: float) -> void:
	var f := dump.font
	var adv := f.get_char_size(c.unicode_at(0), dump.font_size).x
	draw_char(f, Vector2(p.x + floorf((CELL.x - (adv - UNIT)) / 2.0), p.y + base), c, dump.font_size, color)


## A ▮ worn away by its hits: pixels drop out in a dither order, so it passes
## through ▓ ▒ ░ on its way to nothing.
func _draw_block(p: Vector2, i: int, k: int, base: float) -> void:
	var color: Color = GameState.KIND_COLORS[k]
	var dmg := float(state.hits[i]) / GameState.HARDNESS[k]
	color = color.lerp(BG, dmg * 0.3)
	if anim.has(i):
		var a: float = anim[i] / HIT_TIME
		color = color.lerp(Color.WHITE, 0.6 * a)
		p.x += UNIT * (1.0 if fmod(a * 6.0, 2.0) < 1.0 else -1.0)
	var bx := p.x + (CELL.x - BLOCK.x * UNIT) / 2.0
	var by := p.y + base - BLOCK.y * UNIT
	if dmg <= 0.0:
		draw_rect(Rect2(bx, by, BLOCK.x * UNIT, BLOCK.y * UNIT), color)
		return
	for v in BLOCK.y:
		for u in BLOCK.x:
			var th: float = (BAYER[v % 4][u % 4] + _hash01(i, u, v)) / 16.0
			if th >= dmg:
				draw_rect(Rect2(bx + u * UNIT, by + v * UNIT, UNIT, UNIT), color)
