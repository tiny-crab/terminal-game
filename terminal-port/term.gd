class_name Term
extends Node2D
## A fixed-width character grid: lines of cells, a block cursor, and timed printing.
## Every glyph sits centred in its own cell, as a terminal would draw a font.
## "▮" (missing from both fonts) is drawn as a solid bar in the font's pixel grid.

signal ticked

enum Mode { INSTANT, CHAR, WORD, LINE }

const BLINK := 0.53
const SCROLLBACK := 300
const BLOCK := "▮"

@export var font: Font
@export var font_size := 24
## One font pixel, in screen pixels.
@export var unit := 3
@export var cell := Vector2i(16, 30)
@export var cols := 56
@export var rows := 22
## The ▮ bar, in font pixels.
@export var block_units := Vector2i(4, 6)
@export var bg := Color.BLACK
@export var cursor_color := Color.WHITE
@export var show_cursor := false:
	set(v):
		show_cursor = v
		_touch()
@export var char_delay := 0.03
@export var word_delay := 0.06
@export var line_delay := 0.08

var lines: Array = [[]]
var _gen := 0
var _since := 0.0
var _blink_on := true


func _process(delta: float) -> void:
	if not show_cursor:
		return
	_since += delta
	var on := fmod(_since, BLINK * 2.0) < BLINK
	if on != _blink_on:
		_blink_on = on
		queue_redraw()


func _touch() -> void:
	_since = 0.0
	_blink_on = true
	queue_redraw()


func clear() -> void:
	interrupt()
	lines = [[]]
	_touch()


## Stops any write in progress.
func interrupt() -> void:
	_gen += 1


func newline() -> void:
	lines.append([])
	if lines.size() > SCROLLBACK:
		lines.pop_front()
	_touch()


func put(c: String, color: Color, inv := false) -> void:
	if c == "\n":
		newline()
		return
	if lines[-1].size() >= cols:
		newline()
	lines[-1].append({"c": c, "col": color, "inv": inv})
	_touch()


## Column of the cursor on the last line.
func col() -> int:
	return lines[-1].size()


func trim_line(n: int) -> void:
	var line: Array = lines[-1]
	if line.size() > n:
		line.resize(n)
	_touch()


## Darkens everything already on screen toward the background.
func fade(amount: float) -> void:
	for line in lines:
		for t in line:
			t.col = t.col.lerp(bg, amount)
	queue_redraw()


func line_text(i: int) -> String:
	var s := ""
	for t in lines[i]:
		s += t.c
	return s


func text() -> String:
	var out := PackedStringArray()
	for i in lines.size():
		out.append(line_text(i))
	return "\n".join(out)


## Prints at once, no waiting.
func say(s: String, color: Color) -> void:
	say_segs([[s, color]])


func say_segs(segs: Array) -> void:
	for t in _wrap(_flatten(segs)):
		put(t.c, t.col, t.inv)


func write(s: String, color: Color, mode := Mode.CHAR, delay := -1.0) -> void:
	await write_segs([[s, color]], mode, delay)


## segs: [[text, color], [text, color, inverse], ...]
func write_segs(segs: Array, mode := Mode.CHAR, delay := -1.0) -> void:
	var cells := _wrap(_flatten(segs))
	if mode == Mode.INSTANT:
		for t in cells:
			put(t.c, t.col, t.inv)
		return
	var gen := _gen
	if delay < 0.0:
		delay = [0.0, char_delay, word_delay, line_delay][mode]
	for i in cells.size():
		var t: Dictionary = cells[i]
		put(t.c, t.col, t.inv)
		var nxt: String = cells[i + 1].c if i + 1 < cells.size() else "\n"
		var solid: bool = t.c != " " and t.c != "\n"
		var pause := false
		match mode:
			Mode.CHAR:
				pause = solid
			Mode.WORD:
				pause = solid and (nxt == " " or nxt == "\n")
			Mode.LINE:
				pause = t.c == "\n" or i + 1 == cells.size()
		if pause:
			ticked.emit()
			await get_tree().create_timer(delay).timeout
			if gen != _gen:
				return


func _flatten(segs: Array) -> Array:
	var out := []
	for seg in segs:
		var inv: bool = seg.size() > 2 and seg[2]
		var s: String = seg[0]
		for ch in s:
			out.append({"c": ch, "col": seg[1], "inv": inv})
	return out


## Breaks lines between words where a word would run past the right edge.
func _wrap(cells: Array) -> Array:
	var out := []
	var at: int = lines[-1].size()
	var i := 0
	while i < cells.size():
		var c: String = cells[i].c
		if c == "\n":
			out.append(cells[i])
			at = 0
			i += 1
			continue
		if c == " ":
			if at < cols:
				out.append(cells[i])
				at += 1
			i += 1
			continue
		var j := i
		while j < cells.size() and cells[j].c != " " and cells[j].c != "\n":
			j += 1
		var length := j - i
		if at >= cols or (at + length > cols and at > 0 and length <= cols):
			out.append({"c": "\n", "col": Color.WHITE, "inv": false})
			at = 0
		for k in range(i, j):
			if at >= cols:
				at = 0
			out.append(cells[k])
			at += 1
		i = j
	return out


func baseline() -> float:
	return _top_pad() + font.get_ascent(font_size)


func _top_pad() -> float:
	return floorf((cell.y - font.get_height(font_size)) / 2.0)


## Draws one glyph centred in the cell whose top-left is p.
func draw_glyph(p: Vector2, c: String, color: Color) -> void:
	if c == " ":
		return
	if c == BLOCK:
		var w := block_units.x * unit
		var h := block_units.y * unit
		draw_rect(Rect2(p.x + floorf((cell.x - w) / 2.0), p.y + baseline() - h, w, h), color)
		return
	var adv := font.get_char_size(c.unicode_at(0), font_size).x
	var x := p.x + floorf((cell.x - (adv - unit)) / 2.0)
	draw_char(font, Vector2(x, p.y + baseline()), c, font_size, color)


func _draw() -> void:
	var first := maxi(0, lines.size() - rows)
	var fh := font.get_height(font_size)
	var pad := _top_pad()
	for r in range(first, lines.size()):
		var y := float((r - first) * cell.y)
		var line: Array = lines[r]
		for i in line.size():
			var t: Dictionary = line[i]
			var p := Vector2(i * cell.x, y)
			var color: Color = t.col
			if t.inv:
				draw_rect(Rect2(p.x, p.y + pad, cell.x, fh), color)
				color = bg
			draw_glyph(p, t.c, color)
	if show_cursor and _blink_on:
		var c := mini(lines[-1].size(), cols - 1)
		var y := float((lines.size() - 1 - first) * cell.y)
		draw_rect(Rect2(c * cell.x, y + pad, cell.x - unit, fh), cursor_color)
