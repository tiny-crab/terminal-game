extends Node2D

signal byte_recovered(glyph: String, tier: int)
signal disconnected

enum Tier { RED, YELLOW, GREEN, BLUE }

const Bell = preload("res://terminal_bell.gd")
const FONT: Font = preload("res://assets/centauri.ttf")
const PALETTE: Texture2D = preload("res://assets/centauri_palette.png")
const HARDNESS: Array[int] = [3, 5, 15, 25]
const BANDS: Array[float] = [0.50, 0.86, 0.94, 1.0]
const BANKS: Array[String] = ["aehnrs01", "bdfgpt24cikmu37", "jloqw58", "vxyz69BDFHKN"]
const SWATCHES: Array[int] = [5, 3, 1, 27]
const GRID: Vector2i = Vector2i(53, 20)
const PITCH: Vector2 = Vector2(18, 22)
const ORIGIN: Vector2 = Vector2(95, 98)
const REVEAL_TIME: float = 0.94

var _colors: PackedColorArray = PackedColorArray()
var _tiers: PackedByteArray = PackedByteArray()
var _health: PackedByteArray = PackedByteArray()
var _wear: PackedFloat32Array = PackedFloat32Array()
var _glyphs: PackedStringArray = PackedStringArray()
var _prng: RandomNumberGenerator = RandomNumberGenerator.new()
var _cursor: Vector2i
var _bg: Color
var _trace: Color
var _white: Color
var _status: String = ""
var _status_color: Color
var _status_until: int = 0
var _cursor_since: int = 0
var _leaving: bool = false
var _reveal_index: int = -1
var _reveal_since: int = 0
var _damage_index: int = -1
var _damage_until: int = 0

@onready var _bell: Bell = %Bell


func _ready() -> void:
	var palette: Image = PALETTE.get_image()
	for index in SWATCHES:
		_colors.append(palette.get_pixel(index, 0))
	_bg = palette.get_pixel(19, 0).darkened(0.65)
	_trace = palette.get_pixel(21, 0)
	_white = palette.get_pixel(24, 0)
	_build_field()


func _process(_delta: float) -> void:
	if visible:
		var now: int = Time.get_ticks_msec()
		if _status_until > 0 and now >= _status_until:
			_status = ""
			_status_until = 0
		queue_redraw()


func tier_color(tier: int) -> Color:
	return _colors[tier]


func connect_screen() -> void:
	_status = ""
	_status_until = 0
	_leaving = false
	_cursor_since = Time.get_ticks_msec()
	show()


func key_pressed(event: InputEventKey) -> void:
	if _leaving or _reveal_index >= 0:
		return
	match event.keycode:
		KEY_UP:
			_move(Vector2i.UP)
		KEY_DOWN:
			_move(Vector2i.DOWN)
		KEY_LEFT:
			_move(Vector2i.LEFT)
		KEY_RIGHT:
			_move(Vector2i.RIGHT)
		KEY_SPACE:
			if not event.echo:
				_hit()
		KEY_Q, KEY_X:
			if not event.echo:
				_disconnect()
		_:
			if not event.echo:
				_print_status(0xEC, "", _colors[Tier.RED], 1.8)
				_bell.ring(Bell.Cue.ERROR)


func _build_field() -> void:
	var total: int = GRID.x * GRID.y
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = 4456
	noise.frequency = 0.092
	_prng.seed = 4456
	var ranks: Array[int] = []
	var scores: PackedFloat32Array = PackedFloat32Array()
	for row in GRID.y:
		for column in GRID.x:
			ranks.append(ranks.size())
			var noise_value: float = noise.get_noise_2d(column, row)
			scores.append(noise_value + _prng.randf_range(-0.075, 0.075))
			_wear.append(clampf(noise_value * 0.3 + _prng.randf_range(0.04, 0.25), 0.0, 0.4))
	ranks.sort_custom(func(a: int, b: int) -> bool: return scores[a] < scores[b])

	_tiers.resize(total)
	_health.resize(total)
	_glyphs.resize(total)
	var tier: int = 0
	for rank in total:
		while float(rank) / total >= BANDS[tier]:
			tier += 1
		var index: int = ranks[rank]
		_tiers[index] = tier
		_health[index] = HARDNESS[tier]
		_glyphs[index] = BANKS[tier][_prng.randi_range(0, BANKS[tier].length() - 1)]

	var center: Vector2i = GRID / 2
	var nearest: float = INF
	for index in total:
		var cell: Vector2i = Vector2i(index % GRID.x, index / GRID.x)
		var distance: float = cell.distance_squared_to(center)
		if _tiers[index] == Tier.RED and distance < nearest:
			_cursor = cell
			nearest = distance


func _move(direction: Vector2i) -> void:
	_cursor = (_cursor + direction).clamp(Vector2i.ZERO, GRID - Vector2i.ONE)
	_cursor_since = Time.get_ticks_msec()


func _hit() -> void:
	var index: int = _cursor.y * GRID.x + _cursor.x
	if _health[index] == 0:
		_print_status(0x00, "", _colors[Tier.RED], 1.3)
		_bell.ring(Bell.Cue.ERROR)
		return

	_health[index] -= 1
	_cursor_since = Time.get_ticks_msec()
	_damage_index = index
	_damage_until = _cursor_since + 90
	if _health[index] > 0:
		return

	_reveal_index = index
	_reveal_since = Time.get_ticks_msec()
	_print_status(0x1A, "collec.byt", _white, 3.0)
	_bell.ring(Bell.Cue.BYTE)
	await get_tree().create_timer(REVEAL_TIME).timeout
	byte_recovered.emit(_glyphs[index], _tiers[index])
	_reveal_index = -1


func show_key_drop() -> void:
	_print_status(0x04, "peek.key", _colors[Tier.GREEN], 4.0)
	_bell.ring(Bell.Cue.KEY)


func _disconnect() -> void:
	_leaving = true
	_cursor_since = Time.get_ticks_msec()
	_print_status(0xFF, "", _colors[Tier.YELLOW], 0.0)
	await get_tree().create_timer(1.12).timeout
	hide()
	disconnected.emit()


func _print_status(code: int, filename: String, color: Color, seconds: float) -> void:
	const NOISE: String = "%@#!?+*;:=~/<>{}^&"
	var scramble: String = ""
	for index in 34:
		if index in [5, 12, 16, 25]:
			scramble += " "
		else:
			scramble += NOISE[_prng.randi_range(0, NOISE.length() - 1)]
	_status = "[%02X]  %s" % [code, scramble]
	if not filename.is_empty():
		_status += "  >>  " + filename
	_status_color = color
	_status_until = Time.get_ticks_msec() + roundi(seconds * 1000.0) if seconds > 0.0 else 0


func _draw() -> void:
	if _tiers.is_empty():
		return
	draw_rect(Rect2(0, 0, 1152, 648), _bg)
	var now: int = Time.get_ticks_msec()
	_draw_mono("<<  44:05:06  ;;  #!%/|{~    00 FF 00", Vector2(95, 67), _colors[Tier.RED])
	var address: String = "%04X:%02X" % [_cursor.y * GRID.x + _cursor.x, _health[_cursor.y * GRID.x + _cursor.x]]
	_draw_mono(address, Vector2(968, 67), _trace.lightened(0.25))

	for row in GRID.y:
		var row_origin: Vector2 = ORIGIN + Vector2(0, row * PITCH.y)
		_draw_mono("%03X" % (row * GRID.x), row_origin + Vector2(-41, 16), _trace.darkened(0.24), 16, 9)
		for column in GRID.x:
			var index: int = row * GRID.x + column
			var pos: Vector2 = row_origin + Vector2(column * PITCH.x, 0)
			_draw_byte(index, pos, now)

	var blink: bool = (now - _cursor_since) % 720 < 420
	if not _leaving and (blink or _reveal_index >= 0):
		var pos: Vector2 = ORIGIN + Vector2(_cursor) * PITCH
		draw_rect(Rect2(pos, PITCH - Vector2.ONE), _white, false, 1.0)

	var status: String = _status if not _status.is_empty() else "[00]  ::  //"
	var color: Color = _status_color if not _status.is_empty() else _trace
	_draw_mono(status, Vector2(95, 573), color)
	if _leaving and blink:
		draw_rect(Rect2(95 + (status.length() + 1) * 12, 557, 10, 18), color)


func _draw_byte(index: int, pos: Vector2, now: int) -> void:
	var color: Color = _colors[_tiers[index]]
	if _reveal_index == index:
		var bright: bool = (now - _reveal_since) % 310 < 154
		_draw_mono(_glyphs[index], pos + Vector2(3, 17), _white if bright else color.darkened(0.40), 21)
		return
	if _health[index] == 0:
		return

	# A terminal block glyph, eroding from the top as the byte loses integrity.
	var integrity: float = float(_health[index]) / HARDNESS[_tiers[index]]
	var height: float = maxf(2.0, ceilf(integrity * 16.0))
	var ink: Color = color.darkened(_wear[index] + (1.0 - integrity) * 0.26)
	if _damage_index == index and now < _damage_until:
		ink = ink.lightened(0.26)
	draw_rect(Rect2(pos + Vector2(5, 19 - height), Vector2(8, height)), ink)
	if height < 13.0 and height > 4.0:
		draw_rect(Rect2(pos + Vector2(7, 19 - height), Vector2(2, 3)), _bg)


func _draw_mono(text: String, pos: Vector2, ink: Color, size: int = 20, pitch: int = 12) -> void:
	for index in text.length():
		if text[index] != " ":
			draw_char(FONT, pos + Vector2(index * pitch, 0), text[index], size, ink)
