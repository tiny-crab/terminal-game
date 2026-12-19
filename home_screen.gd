extends Node2D

const FONT: Font = preload("res://assets/home.ttf")
const PALETTE: Texture2D = preload("res://assets/home_palette.png")
const FONT_SIZE: int = 24
const ADVANCE: int = 16
const COLUMNS: int = 63
const ROWS: int = 17
const MARGIN: int = 72
const TOP: int = 108
const LEADING: int = 27
const BLINK_MSEC: int = 520

class Line:
	var text: String
	var colors: PackedColorArray

	func _init(value: String, ink: PackedColorArray) -> void:
		text = value
		colors = ink


var paper: Color
var dim: Color
var accent: Color
var warning: Color

var _lines: Array[Line] = []
var _input: Line = Line.new("", PackedColorArray())
var _show_cursor: bool = false
var _inline_cursor: bool = false
var _blink_origin: int = 0
var _blink_on: bool = false
var _scroll: int = 0


func _ready() -> void:
	var palette: Image = PALETTE.get_image()
	paper = palette.get_pixel(10, 0)
	dim = palette.get_pixel(14, 0)
	accent = palette.get_pixel(11, 0)
	warning = palette.get_pixel(1, 0)


func _process(_delta: float) -> void:
	if not visible or not _show_cursor:
		return
	var next_blink: bool = (Time.get_ticks_msec() - _blink_origin) % (2 * BLINK_MSEC) < BLINK_MSEC
	if next_blink != _blink_on:
		_blink_on = next_blink
		queue_redraw()


func push(text: String, ink: PackedColorArray = PackedColorArray()) -> void:
	if text.is_empty():
		_lines.append(Line.new("", PackedColorArray()))
	else:
		for offset in range(0, text.length(), COLUMNS):
			_lines.append(Line.new(text.substr(offset, COLUMNS), ink.slice(offset, offset + COLUMNS)))
	_scroll = 0
	queue_redraw()


func append_to_line(text: String, color: Color) -> void:
	var line: Line = _lines.back()
	if line.text.length() + text.length() > COLUMNS:
		var wrapped: String = text.strip_edges(true, false)
		push(wrapped, tinted(wrapped, color))
		return
	for index in text.length():
		line.colors.append(color)
	line.text += text
	queue_redraw()


func prompt(text: String, colors: PackedColorArray = PackedColorArray()) -> void:
	_input = Line.new(text, colors)
	_show_cursor = true
	_inline_cursor = false
	_scroll = 0
	_reset_blink()


func hide_prompt() -> void:
	_show_cursor = false
	_inline_cursor = false
	queue_redraw()


func end_cursor() -> void:
	_show_cursor = true
	_inline_cursor = true
	_reset_blink()


func scroll(rows: int) -> void:
	_scroll = clampi(_scroll + rows, 0, maxi(0, _lines.size() + 1 - ROWS))
	queue_redraw()


func _reset_blink() -> void:
	_blink_origin = Time.get_ticks_msec()
	_blink_on = true
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1152, 648), Color("#100e0d"))
	_draw_line(Line.new("HOME", tinted("HOME", accent)), Vector2(MARGIN, 61))
	var header: String = "TTY0 / 2144-12-04"
	_draw_line(Line.new(header, tinted(header, dim)),
			Vector2(MARGIN + (COLUMNS - header.length()) * ADVANCE, 61))
	var rule: String = "-".repeat(COLUMNS)
	_draw_line(Line.new(rule, tinted(rule, dim.darkened(0.36))), Vector2(MARGIN, 82))
	_draw_line(Line.new(rule, tinted(rule, dim.darkened(0.36))), Vector2(MARGIN, 580))
	if _scroll > 0:
		var page: String = "[-%d]" % _scroll
		_draw_line(Line.new(page, tinted(page, dim)), Vector2(MARGIN, 600))

	var prompt_slot: bool = _show_cursor and not _inline_cursor
	var end: int = _lines.size() + int(prompt_slot) - _scroll
	var first: int = maxi(0, end - ROWS)
	for index in range(first, end):
		var pos: Vector2 = Vector2(MARGIN, TOP + (index - first) * LEADING)
		var line: Line = _input if index == _lines.size() else _lines[index]
		_draw_line(line, pos)
		if _show_cursor and _blink_on and _scroll == 0 and index == end - 1:
			draw_rect(Rect2(pos + Vector2(line.text.length() * ADVANCE, -18),
					Vector2(ADVANCE - 1, 21)), accent if prompt_slot else paper)


func _draw_line(line: Line, origin: Vector2) -> void:
	for index in line.text.length():
		var glyph: String = line.text[index]
		if glyph == " ":
			continue
		var color: Color = line.colors[index] if index < line.colors.size() else paper
		var pos: Vector2 = origin + Vector2(index * ADVANCE, 0)
		if glyph == "▮":
			# The supplied bitmap-style font has no block elements.
			draw_rect(Rect2(pos + Vector2(3, -17), Vector2(8, 19)), color)
		else:
			draw_char(FONT, pos, glyph, FONT_SIZE, color)


static func tinted(text: String, color: Color) -> PackedColorArray:
	var ink: PackedColorArray = PackedColorArray()
	ink.resize(text.length())
	ink.fill(color)
	return ink
