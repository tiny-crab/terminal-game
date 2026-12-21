class_name Phosphor
extends RefCounted
## Fixed cells also for proportional pixel fonts. Only wide glyphs compress.

const HOME: Font = preload("res://assets/home.ttf")
const REMOTE: Font = preload("res://assets/centauri.ttf")
const HOME_SWATCH: Texture2D = preload("res://assets/home_palette.png")
const REMOTE_SWATCH: Texture2D = preload("res://assets/centauri_palette.png")
const BLOCK := "▮"

var paper: Color
var amber: Color
var copper: Color
var jade: Color
var patina: Color
var shade: Color
var dark: Color
var rust: Color
var white: Color
var tiers: Array[Color] = []
var _glyphs := {}


func _init() -> void:
    var home := HOME_SWATCH.get_image()
    var remote := REMOTE_SWATCH.get_image()
    paper = home.get_pixel(10, 0)
    amber = home.get_pixel(0, 0)
    copper = home.get_pixel(1, 0)
    jade = home.get_pixel(11, 0)
    patina = home.get_pixel(12, 0)
    shade = home.get_pixel(4, 0)
    dark = shade.darkened(0.74)
    rust = remote.get_pixel(19, 0)
    white = remote.get_pixel(24, 0)
    for idx in [5, 3, 1, 26]:
        tiers.append(remote.get_pixel(idx, 0))


func glyph(canvas: CanvasItem, pos: Vector2, letter: String, ink: Color, remote := false) -> void:
    if letter == " ":
        return
    if letter == BLOCK:
        canvas.draw_rect(Rect2(pos + Vector2(2, 4), Vector2(14, 24)), ink)
        return
    var font := REMOTE if remote else HOME
    var size := 24 if remote else 32
    var advance := 16 if remote else 18
    var key := letter.unicode_at(0) + size * 65536
    if not _glyphs.has(key):
        var width := font.get_char_size(letter.unicode_at(0), size).x
        var scale_x := minf(1.0, (advance - 1.0) / width) if width > 0 else 1.0
        _glyphs[key] = Vector2(roundf((advance - width * scale_x) / 2.0), scale_x)
    var metric: Vector2 = _glyphs[key]
    var point := pos + Vector2(metric.x, 21 if remote else 24)
    if metric.y == 1.0:
        canvas.draw_char(font, point, letter, size, ink)
    else:
        canvas.draw_set_transform(point, 0, Vector2(metric.y, 1))
        canvas.draw_char(font, Vector2.ZERO, letter, size, ink)
        canvas.draw_set_transform(Vector2.ZERO)
