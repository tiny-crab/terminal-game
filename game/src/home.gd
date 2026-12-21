class_name HomeTerminal
extends Control
## Scrollback is a sequence of immutable printed rows. Only the last row
## under the print head can be partially visible. The prompt is separate.

signal ported
signal sounded(cue: StringName, pitch: float)

enum Mode { COMMAND, KEY, SOURCE, PORTING, ENDING, HALTED }
enum Pace { LINE, WORD, LETTER }

const Banner := preload("res://src/banner.gd")
const COLS := 72
const ROWS := 25
const MARGIN := Vector2(72, 50)
const CELL := Vector2(18, 32)
const HISTORY_LIMIT := 400
const KEY_HINT := "Valid key structure: "
const SYSTEM := ["centauri", "   445-6.ft", "   lo: 2144-12-04", "   ca: 2139-03-15"]

class Row:
    var text: String
    var inks: PackedColorArray
    var delay: float
    var pace: Pace
    var art := -1
    var cue: StringName

    func _init(content: String, colors: PackedColorArray, wait: float, speed: Pace) -> void:
        text = content
        inks = colors
        delay = wait
        pace = speed


var session: Session
var p: Phosphor
var mode := Mode.COMMAND
var lines: Array[Row] = []
var printed := 0
var revealed := 0
var entry := ""
var caret := 0

var _pending_key := ""
var _history: Array[String] = []
var _history_index := 0
var _draft := ""
var _elapsed := 0.0
var _blink := 0.0
var _scroll := 0
var _banner_inks: Dictionary


func boot(state: Session, palette: Phosphor) -> void:
    session = state
    p = palette
    _banner_inks = {
        "i": p.paper.lightened(0.31), "a": p.amber, "g": p.copper, "r": p.copper.darkened(0.24),
        "j": p.jade, "p": p.patina.lightened(0.09), "b": p.patina.darkened(0.22),
        "d": p.patina.darkened(0.48),
    }
    for j in 11:
        _row("", p.paper, 0.033).art = j
    _row("")
    var version := "Home Operating System  v4.45"
    var date := "2144-12-04"
    var header := _row(version.rpad(COLS - date.length()) + date, p.jade, 0.09)
    _tint(header, 0, 21, p.amber)
    _row("")
    _boot_test("Memory check", "64K OK")
    _boot_test("Mounting /home", "OK")
    _row("", p.paper, 0.08)
    _row("Ready.", p.paper, 0.12, Pace.LETTER).cue = &"ready"
    _row("")
    queue_redraw()


func _boot_test(label: String, result: String) -> void:
    var body := (label + " ").rpad(28, ".") + " "
    var row := _row(body + result, p.jade, 0.14)
    _tint(row, 0, label.length(), p.paper)
    _tint(row, label.length(), 28, p.patina)


func _row(text: String, color := Color.TRANSPARENT, wait := 0.036, pace := Pace.LINE) -> Row:
    var inks := PackedColorArray()
    inks.resize(text.length())
    inks.fill(p.paper if color == Color.TRANSPARENT else color)
    var row := Row.new(text, inks, wait, pace)
    lines.append(row)
    return row


func _tint(row: Row, start: int, stop: int, ink: Color) -> void:
    for i in range(start, mini(stop, row.inks.size())):
        row.inks[i] = ink


func _message(text: String, color: Color) -> void:
    while text.length() > COLS:
        var cut := text.rfind(" ", COLS)
        if cut < COLS / 2:
            cut = COLS
        _row(text.left(cut), color, 0.06, Pace.WORD)
        text = text.substr(cut).strip_edges()
    _row(text, color, 0.06, Pace.WORD)


func _error(text: String) -> void:
    _message(text, p.copper.lightened(0.18))
    sounded.emit(&"reject", 1.0)


func _process(delta: float) -> void:
    if not visible or not p:
        return
    var old := _blink < 0.54
    _blink = fmod(_blink + delta, 1.0)
    if old != (_blink < 0.54):
        queue_redraw()
    if printed < lines.size():
        advance(delta)


func advance(delta: float) -> void:
    _elapsed += delta
    while printed < lines.size():
        var row := lines[printed]
        var wait := row.delay
        if revealed > 0:
            wait = 0.055 if row.pace == Pace.WORD else 0.066
            if mode == Mode.ENDING:
                wait = 0.26
        if _elapsed < wait:
            return
        _elapsed -= wait
        if revealed == 0 and row.cue != &"":
            sounded.emit(row.cue, 1.0)
        match row.pace:
            Pace.LETTER:
                revealed += 1
                if mode == Mode.ENDING:
                    sounded.emit(&"type", 0.75)
            Pace.WORD:
                var space := row.text.find(" ", revealed)
                revealed = row.text.length() if space == -1 else space + 1
            Pace.LINE:
                revealed = row.text.length()
        if revealed >= row.text.length():
            revealed = 0
            printed += 1
        _blink = 0.0
        queue_redraw()
    _elapsed = 0
    if mode == Mode.PORTING:
        ported.emit()
    elif mode == Mode.ENDING:
        mode = Mode.HALTED
    elif printed > HISTORY_LIMIT:
        lines = lines.slice(printed - HISTORY_LIMIT)
        printed = lines.size()


func reconnect() -> void:
    mode = Mode.COMMAND
    _elapsed = 0
    _scroll = 0
    _row("")
    _row("/home", p.jade, 0.08, Pace.LETTER).cue = &"ready"
    _row("")
    queue_redraw()


func handle(key: InputEventKey) -> void:
    if mode >= Mode.PORTING:
        return
    if key.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
        _scroll = clampi(_scroll + (ROWS - 2) * (1 if key.keycode == KEY_PAGEUP else -1),
                0, maxi(0, printed - ROWS + 1))
        queue_redraw()
        return
    # A fast typist may type through the boot log or a command response.
    if printed < lines.size():
        if key.unicode < 32 and key.keycode not in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_UP]:
            return
        advance(10000.0)
    _scroll = 0
    _blink = 0
    queue_redraw()
    if key.ctrl_pressed or key.meta_pressed:
        if key.keycode == KEY_C:
            _cancel()
        elif key.keycode == KEY_U:
            _set_entry("")
        return
    match key.keycode:
        KEY_ESCAPE:
            _cancel()
        KEY_BACKSPACE:
            if caret > 0:
                caret -= 1
                entry = entry.erase(caret, 1)
                sounded.emit(&"type", 0.8)
        KEY_DELETE:
            if caret < entry.length():
                entry = entry.erase(caret, 1)
        KEY_HOME:
            caret = 0
        KEY_END:
            caret = entry.length()
        KEY_LEFT:
            caret = maxi(0, caret - 1)
        KEY_RIGHT:
            caret = mini(entry.length(), caret + 1)
        KEY_UP, KEY_DOWN:
            if mode == Mode.COMMAND:
                _recall(-1 if key.keycode == KEY_UP else 1)
        KEY_ENTER, KEY_KP_ENTER:
            if not key.echo:
                _submit()
        _:
            if key.unicode >= 32 and key.unicode <= 126 and entry.length() < COLS - 3:
                entry = entry.insert(caret, String.chr(key.unicode))
                caret += 1
                sounded.emit(&"type", randf_range(0.93, 1.1))


func _set_entry(text: String) -> void:
    entry = text
    caret = text.length()


func _recall(step: int) -> void:
    if _history_index == _history.size():
        _draft = entry
    _history_index = clampi(_history_index + step, 0, _history.size())
    _set_entry(_draft if _history_index == _history.size() else _history[_history_index])


func _cancel() -> void:
    if mode != Mode.COMMAND:
        _row("^C", p.jade, 0)
        mode = Mode.COMMAND
        _pending_key = ""
    _history_index = _history.size()
    _set_entry("")


func _prompt() -> Row:
    var text := "> " + entry
    var ink := PackedColorArray()
    ink.resize(text.length())
    ink.fill(p.paper.lightened(0.18))
    ink[0] = p.amber
    if mode == Mode.KEY and session.inspected:
        var colors := session.match_key(entry)
        for j in colors.size():
            ink[2 + j] = p.white if colors[j] < 0 else p.tiers[colors[j]]
    return Row.new(text, ink, 0.0, Pace.LINE)


func _submit() -> void:
    lines.append(_prompt())
    printed += 1
    var text := entry.strip_edges()
    _set_entry("")
    sounded.emit(&"enter", 1.0)
    match mode:
        Mode.COMMAND:
            if not text.is_empty():
                if _history.is_empty() or _history.back() != text:
                    _history.append(text)
                    if _history.size() > HISTORY_LIMIT:
                        _history.pop_front()
                _row("", p.paper, 0)
                _command(text)
        Mode.KEY:
            _pending_key = text
            mode = Mode.SOURCE
            _row("Construct key from what file?", p.amber, 0.08, Pace.WORD)
            _row("1 - collec.byt", p.jade)
        Mode.SOURCE:
            _select_source(text.to_lower())
    if mode == Mode.COMMAND and not text.is_empty():
        _row("")
    _history_index = _history.size()


func _command(text: String) -> void:
    var parts := text.to_lower().split(" ", false)
    var command := parts[0]
    if not command in session.commands():
        _error("'%s' command not recognized. Valid commands: %s" % [
            parts[0], ", ".join(session.commands())])
        return
    var arg: String = Session.COMMANDS[command][0]
    var count := 1 if arg.is_empty() else 2
    if parts.size() != count:
        var why := "missing argument" if parts.size() < count else "too many arguments"
        var usage := (command + " " + arg).strip_edges()
        _error("'%s' command %s. Valid structure: %s" % [command, why, usage])
        return
    match command:
        "list":
            for file: String in session.files():
                var ink := p.jade if "." in file else p.paper
                _row(file, p.amber if file == "peek.key" else ink, 0.071)
        "open", "peek":
            if not parts[1] in session.files():
                _error("%s not found." % parts[1])
            elif command == "peek":
                if parts[1] == "whoami":
                    session.inspected = true
                    _structure(KEY_HINT)
                else:
                    _message("%s not locked." % parts[1], p.paper)
            else:
                _open(parts[1])
        "port":
            if parts[1] != "centauri":
                _error("'%s' system not found." % parts[1])
                return
            mode = Mode.PORTING
            for stage: String in ["Connecting...", "Waiting...", "Porting..."]:
                _row("...", p.patina, 0.06, Pace.LETTER)
                _row(stage, p.jade, 0.17).cue = &"port"
            _row("...", p.patina, 0.1, Pace.LETTER)
            _row("", p.paper, 0.2)


func _open(file: String) -> void:
    match file:
        "cmds":
            var entries := []
            for verb: String in session.commands():
                var info: Array = Session.COMMANDS[verb]
                entries.append((verb + " " + info[0]).strip_edges())
                entries.append("   " + info[1])
            _box(entries, 47)
        "systems.prt":
            _box(SYSTEM, 39)
        "collec.byt":
            if session.collected.is_empty():
                _message("File is empty.", p.paper)
            else:
                for j in range(0, session.collected.size(), COLS):
                    var row := _row("", p.white, 0.06)
                    for index in session.collected.slice(j, j + COLS):
                        row.text += session.contents[index]
                        row.inks.append(p.tiers[session.kinds[index]])
        "whoami":
            mode = Mode.KEY
            if session.inspected:
                _structure("Locked. Key? ")
            else:
                _message("Locked. Key?", p.amber)
        "peek.key":
            session.installed = true
            _message("peek added to commands", p.jade)
            sounded.emit(&"ready", 1.1)


func _box(entries: Array, width: int) -> void:
    var rule := "-".repeat(width)
    _row(rule, p.patina)
    for text: String in [""] + entries + [""]:
        var row := _row("| " + text.rpad(width - 4) + " |", p.patina, 0.053)
        var color := p.paper if text.begins_with(" ") else p.amber
        _tint(row, 2, text.length() + 2, color)
    _row(rule, p.patina)


func _structure(prefix: String) -> void:
    var row := _row(prefix + Phosphor.BLOCK.repeat(Session.STRUCTURE.size()), p.amber, 0.14)
    for i in Session.STRUCTURE.size():
        row.inks[prefix.length() + i] = p.tiers[Session.STRUCTURE[i]]


func _select_source(text: String) -> void:
    if text not in ["1", "collec.byt", ""]:
        _error("%s not found." % text)
        _row("1 - collec.byt", p.jade)
        return
    var error := session.key_error(_pending_key)
    _pending_key = ""
    if not error.is_empty():
        mode = Mode.COMMAND
        _error(error)
        return
    mode = Mode.ENDING
    _row("", p.paper, 0)
    _row("Tu es une grenouille.", p.paper.lightened(0.22), 0.32).cue = &"open"
    _row("", p.paper, 0)
    _row("Fin.", p.amber, 3.0, Pace.LETTER)


func _draw() -> void:
    if not p:
        return
    draw_rect(Rect2(Vector2.ZERO, size), p.dark)
    var prompt := mode < Mode.PORTING and printed == lines.size()
    var end := printed + (1 if prompt or revealed else 0)
    var first := maxi(0, end - ROWS - _scroll)
    for idx in range(first, mini(first + ROWS, end)):
        var pos := MARGIN + Vector2(0, (idx - first) * CELL.y)
        if prompt and idx == printed:
            _draw_row(_prompt(), pos, COLS, caret + 2)
        else:
            var row := lines[idx]
            if row.art >= 0:
                _draw_banner(row.art, pos)
                continue
            var length := revealed if idx == printed else row.text.length()
            var cursor := -1
            if idx == printed or (mode == Mode.HALTED and idx == end - 1):
                cursor = length
            _draw_row(row, pos, length, cursor)


func _draw_row(row: Row, pos: Vector2, length: int, cursor: int) -> void:
    var lit := _blink < 0.54
    if cursor >= 0 and cursor < COLS and lit:
        draw_rect(Rect2(pos + Vector2(cursor * CELL.x, 3), Vector2(16, 26)), p.amber)
    for col in mini(length, row.text.length()):
        var ink := p.dark if col == cursor and lit else row.inks[col]
        p.glyph(self, pos + Vector2(col * CELL.x, 0), row.text[col], ink)


func _draw_banner(index: int, pos: Vector2) -> void:
    # The supplied fonts lack block elements, so paint the upper and lower
    # halves of each small terminal cell independently.
    for y in 4:
        var line: String = Banner.ROWS[index * 4 + y]
        var x := 0
        while x < line.length():
            var start := x
            var symbol := line[x]
            while x < line.length() and line[x] == symbol:
                x += 1
            if symbol != " ":
                draw_rect(Rect2(pos + Vector2(start * 9, y * 8),
                        Vector2((x - start) * 9, 8)), _banner_inks[symbol])
