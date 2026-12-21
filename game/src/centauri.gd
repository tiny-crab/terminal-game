class_name Centauri
extends Control
## A single page of bytes. The page belongs to Session, the transient read
## head, status register and connection animation belong to this view.

signal disconnected
signal sounded(cue: StringName, pitch: float)

enum Phase { LOADING, LIVE, EXTRACTING, CLOSING }
const PITCH := Vector2(20, 28)
const ORIGIN := Vector2(60, 44)
const BOOT_TIME := 0.64
const EXTRACT_TIME := 0.93
const EXIT_TIME := 1.28
const JUNK := "£§!?%/>@#*+&^~|[]{}0123456789ÐþßÆñ£÷¿Ø°çÿÁÑúý¼ø¬«»¥ö±"
const DIRECTIONS := {KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN,
        KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT}

var session: Session
var p: Phosphor
var phase := Phase.LOADING
var status := ""
var ink: Color
var prior := ""
var prior_ink: Color

var _age := 0.0
var _tick := 0
var _clock := 0.0
var _flash := 0.0
var _blink := 0.0
var _repeat := -1.0
var _status_age := 0.0
var _written := false


func connect_page(state: Session, palette: Phosphor) -> void:
    session = state
    p = palette
    phase = Phase.LOADING
    _age = 0
    _flash = 0
    _repeat = -1
    _blink = 0
    _log(_garble(74), p.tiers[0].darkened(0.26))
    _log(_garble(48), p.tiers[1].darkened(0.19))
    sounded.emit(&"connect", 1.0)
    queue_redraw()


func _garble(count: int) -> String:
    var text := ""
    for i in count:
        if i % 11 == 5 or i % 19 == 12:
            text += " "
        elif randf() < 0.09:
            text += Phosphor.BLOCK
        else:
            text += JUNK[randi() % JUNK.length()]
    return text


func _log(text: String, color: Color) -> void:
    prior = status
    prior_ink = ink
    status = text
    ink = color
    _status_age = 0
    queue_redraw()


func handle(key: InputEventKey) -> void:
    if key.keycode == KEY_SPACE and not key.pressed:
        stop_repeat()
        return
    if not key.pressed or phase != Phase.LIVE:
        return
    if DIRECTIONS.has(key.keycode):
        stop_repeat()
        session.move(DIRECTIONS[key.keycode])
        _flash = 0.0
        _blink = 0.0
        sounded.emit(&"seek", randf_range(0.86, 1.14))
        queue_redraw()
    elif not key.echo:
        match key.keycode:
            KEY_Q, KEY_X:
                phase = Phase.CLOSING
                stop_repeat()
                _age = 0
                _log(_garble(46), p.tiers[1])
                sounded.emit(&"disconnect", 1.0)
            KEY_SPACE:
                _repeat = 0.32
                _strike()
            _:
                _fault()


func stop_repeat() -> void:
    _repeat = -1


func _fault() -> void:
    _log(_garble(randi_range(26, 68)), p.tiers[0])
    sounded.emit(&"fault", randf_range(0.94, 1.06))


func _strike() -> void:
    var cell := session.selected()
    if session.health[cell] == 0:
        stop_repeat()
        _fault()
        return
    _blink = 0
    _flash = 0.095
    if session.hit():
        phase = Phase.EXTRACTING
        _written = false
        stop_repeat()
        _age = 0
        sounded.emit(&"break", 1.0)
    else:
        var k := session.kinds[cell]
        var amount: float = 1.0 - float(session.health[cell]) / Session.HARDNESS[k]
        sounded.emit(&"hit", 0.88 - k * 0.08 + amount * 0.42 + randf_range(-0.05, 0.05))
    queue_redraw()


func _process(delta: float) -> void:
    if not visible or not session:
        return
    advance(delta)


func advance(delta: float) -> void:
    _age += delta
    _clock += delta
    _blink += delta
    _status_age += delta
    _flash = maxf(0, _flash - delta)
    match phase:
        Phase.LOADING:
            if _age >= BOOT_TIME:
                phase = Phase.LIVE
                _blink = 0.0
        Phase.LIVE:
            if _repeat >= 0:
                _repeat -= delta
                if _repeat <= 0:
                    _repeat = 0.074
                    _strike()
        Phase.EXTRACTING:
            if _age > 0.35 and not _written:
                _written = true
                _log(_garble(27) + "  >>  collec.byt", p.white)
                sounded.emit(&"collect", 1.0)
            if _age >= EXTRACT_TIME:
                if session.collected.size() == 4:
                    _log(_garble(34) + "  >>  peek.key", p.tiers[2])
                    sounded.emit(&"peek", 1.0)
                phase = Phase.LIVE
                _blink = 0
        Phase.CLOSING:
            if _age >= EXIT_TIME:
                disconnected.emit()
                return
    # Only the signal jitter, blink and print head need a refresh when idle.
    var tick := int(_clock * 12.0)
    if tick != _tick or phase != Phase.LIVE or _status_age < 0.3 or _flash > 0.0:
        _tick = tick
        queue_redraw()


func _position(i: int) -> Vector2:
    return ORIGIN + Vector2(i % Session.WIDTH, floori(float(i) / Session.WIDTH)) * PITCH


func _draw() -> void:
    if not p:
        return
    var bg := p.rust.darkened(0.5)
    draw_rect(Rect2(Vector2.ZERO, size), bg)
    var selected := _position(session.selected())
    var count := Session.TOTAL
    if phase == Phase.LOADING:
        count = int(count * minf(_age / BOOT_TIME, 1.0))
    for i in count:
        if session.health[i] == 0:
            continue
        var pos := _position(i)
        var k := session.kinds[i]
        var fraction: float = float(session.health[i]) / Session.HARDNESS[k]
        var luminance := session.luma[i]
        # A few bytes drop in and out of phase like a damaged text buffer.
        var interference := (i * 7457 + _tick * 83) % 997
        var tint := p.tiers[k].darkened(1.0 - luminance)
        # Dim adjacent cells so the cursor is still legible against yellow.
        var distance := ((pos - selected) / PITCH).length_squared()
        if distance > 0.0 and phase == Phase.LIVE and distance <= 2:
            tint = tint.darkened(0.41 if distance == 1 else 0.23)
        elif phase == Phase.EXTRACTING and distance <= 8:
            tint = tint.darkened(0.95 - distance * 0.10)
        if (interference < 7 and distance > 2) or (phase == Phase.LOADING and i > count - 146):
            p.glyph(self, pos + Vector2(2, 0), JUNK[(i + _tick) % JUNK.length()], tint, true)
            continue
        if interference < 23:
            tint = tint.darkened(0.38)
        if i == session.selected() and _flash > 0:
            tint = tint.lerp(p.white, 0.85 * _flash / 0.095)
        # The full block erodes into a shaded block as bits drop out.
        var block := Rect2(pos + Vector2(3, 2), Vector2(14, 24))
        draw_rect(block, tint.darkened(0.46 * (1.0 - fraction)))
        if fraction < 1.0:
            for bit in 48:
                if float((bit * 31 + i) % 48) / 48.0 < (1.0 - fraction) * 0.85:
                    var offset := Vector2(bit % 6 * 2, floori(bit / 6.0) * 3)
                    draw_rect(Rect2(block.position + offset, Vector2(2, 3)), bg)
    if phase == Phase.EXTRACTING:
        var lit := int(_age / 0.15) % 2 == 0
        var letter := session.contents[session.selected()]
        var width := Phosphor.REMOTE.get_char_size(letter.unicode_at(0), 32).x
        var baseline := selected + Vector2(roundf((PITCH.x - width) * 0.5), 23)
        draw_char(Phosphor.REMOTE, baseline, letter, 32, p.white if lit else p.patina)
    elif phase == Phase.LIVE:
        var frame := Rect2(selected - Vector2(2, 2), PITCH + Vector2(4, 4))
        draw_rect(frame, bg, false, 7)
        var color := p.white if fmod(_blink, 0.77) < 0.47 else p.white.darkened(0.68)
        draw_rect(frame, color, false, 3)
        if session.health[session.selected()] > 0:
            draw_rect(Rect2(selected + Vector2(3, 2), Vector2(14, 24)), color, false, 1)
    _draw_log(prior, prior_ink.darkened(0.36), 790, false)
    _draw_log(status.left(ceili(_status_age * 300)), ink, 822, phase == Phase.CLOSING)


func _draw_log(text: String, color: Color, y: int, blink: bool) -> void:
    for x in text.length():
        var pos := Vector2(62 + x * 16, y)
        if x % 17 in [5, 6, 7] and x < text.length() - 16:
            draw_rect(Rect2(pos, Vector2(16, 26)), color)
            p.glyph(self, pos, text[x], p.rust, true)
        else:
            p.glyph(self, pos, text[x], color, true)
    if blink and fmod(_age, 0.54) < 0.31:
        p.glyph(self, Vector2(78 + text.length() * 16, y), Phosphor.BLOCK, color, true)
