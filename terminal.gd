extends Node2D

enum Mode { OUTPUT, COMMAND, KEY, SOURCE, CENTAURI, FINISHED }

const Home = preload("res://home_screen.gd")
const Remote = preload("res://centauri.gd")
const FILES: Array[String] = ["collec.byt", "systems.prt", "cmds", "whoami"]
const KEY_TIERS: Array[int] = [0, 1, 0, 1, 0, 2, 1, 0, 3, 1, 0, 1, 3, 2, 0]
const MAX_INPUT: int = 48
const FILE_WIDTH: int = 49
const BYTES_PER_LINE: int = 30

var _mode: Mode = Mode.OUTPUT
var _entry: String = ""
var _candidate: String = ""
var _inventory: Dictionary[String, int] = {}
var _recovered: PackedStringArray = PackedStringArray()
var _has_peek: bool = false
var _peek_installed: bool = false
var _peeked_whoami: bool = false

@onready var _home: Home = %Home
@onready var _centauri: Remote = %Centauri


func _ready() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
    _centauri.byte_recovered.connect(_recover_byte)
    _centauri.disconnected.connect(_return_home)
    await _print_file(["POST  04/04   [OK]", "HOME  00:01   [OK]", "TTY0  ONLINE"], 0.15)
    _home.push("")
    _start_prompt()


func _input(event: InputEvent) -> void:
    if event is not InputEventKey:
        return
    var key: InputEventKey = event
    if not key.pressed:
        return

    if _mode == Mode.CENTAURI:
        get_viewport().set_input_as_handled()
        _centauri.key_pressed(key)
        return
    if _mode not in [Mode.COMMAND, Mode.KEY, Mode.SOURCE]:
        return

    get_viewport().set_input_as_handled()
    if key.meta_pressed or key.ctrl_pressed or key.alt_pressed:
        return
    match key.keycode:
        KEY_ENTER, KEY_KP_ENTER:
            if not key.echo:
                _submit()
        KEY_BACKSPACE:
            _entry = _entry.left(-1)
            _refresh_prompt()
        KEY_PAGEUP:
            _home.scroll(8)
        KEY_PAGEDOWN:
            _home.scroll(-8)
        _:
            if key.unicode >= 32 and key.unicode < 127 and _entry.length() < MAX_INPUT:
                _entry += String.chr(key.unicode)
                _refresh_prompt()


func _start_prompt(mode: Mode = Mode.COMMAND) -> void:
    _mode = mode
    _entry = ""
    _refresh_prompt()


func _refresh_prompt() -> void:
    var line: String = "> " + _entry
    _home.prompt(line, _prompt_colors(line))


func _prompt_colors(line: String) -> PackedColorArray:
    var colors: PackedColorArray = Home.tinted(line, _home.paper)
    colors[0] = _home.accent
    if _mode == Mode.KEY:
        var remaining: Dictionary[String, int] = _inventory.duplicate()
        for index in range(2, line.length()):
            var tier: int = _take_key_byte(line[index], remaining)
            colors[index] = _centauri.tier_color(tier) if tier >= 0 else Color.WHITE
    return colors


func _submit() -> void:
    if _mode == Mode.COMMAND and _entry.strip_edges().is_empty():
        _home.push(">", Home.tinted(">", _home.accent))
        _start_prompt()
        return

    var line: String = "> " + _entry
    var answer: String = _entry
    var mode: Mode = _mode
    _home.push(line, _prompt_colors(line))
    _home.hide_prompt()
    _mode = Mode.OUTPUT

    match mode:
        Mode.COMMAND:
            await _command(answer.strip_edges())
        Mode.KEY:
            _candidate = answer
            await _print_file(["Construct key from what file?", "1 - collec.byt"])
            _start_prompt(Mode.SOURCE)
        Mode.SOURCE:
            await _construct_key(answer.strip_edges())


func _command(answer: String) -> void:
    var parts: PackedStringArray = answer.replace("\t", " ").split(" ", false)
    var verb: String = parts[0].to_lower()
    var syntax: String = ""
    match verb:
        "open":
            syntax = "open <file_name>"
        "port":
            syntax = "port <external_system>"
        "peek":
            if _peek_installed:
                syntax = "peek <locked_file>"

    if verb == "list":
        if parts.size() == 1:
            await _print_file(_files())
        else:
            await _error("'%s' has extra arguments. Valid structure: list" % parts[0])
    elif syntax.is_empty():
        var commands: String = "list, open, port, peek" if _peek_installed else "list, open, port"
        await _error("'%s' command not recognized. Valid commands: %s" % [parts[0], commands])
    elif parts.size() != 2:
        var issue: String = "missing argument" if parts.size() == 1 else "has extra arguments"
        await _error("'%s' command %s. Valid structure: %s" % [parts[0], issue, syntax])
    else:
        var target: String = parts[1].to_lower()
        match verb:
            "open":
                await _open(target)
            "port":
                if target == "centauri":
                    await _port()
                else:
                    await _error("'%s' not found in systems.prt." % target)
            "peek":
                await _peek(target)

    if _mode == Mode.OUTPUT:
        _home.push("")
        _start_prompt()


func _files() -> Array[String]:
    var files: Array[String] = FILES.duplicate()
    if _has_peek:
        files.append("peek.key")
    return files


func _open(file: String) -> void:
    if file not in _files():
        await _error("'%s' not found." % file)
        return
    match file:
        "cmds":
            var rows: Array[String] = [
                "", "list", "   shows files in system", "open <file_name>", "   opens a file",
                "port <external_system>", "   ports to a system defined in a .prt file",
            ]
            if _peek_installed:
                rows.append_array(["peek <locked_file>", "   shows the structure of a key"])
            rows.append("")
            await _print_box(rows)
        "systems.prt":
            await _print_box(["", "centauri", "   445-6.ft", "   lo: 2144-12-04", "   ca: 2139-03-15", ""])
        "collec.byt":
            await _list_bytes()
        "whoami":
            if _peeked_whoami:
                _print_pattern("Locked. Key? ")
            else:
                _home.push("Locked. Key?")
            _start_prompt(Mode.KEY)
        "peek.key":
            if _peek_installed:
                await _print_file(["peek already added to commands"])
            else:
                _peek_installed = true
                await _print_file(["peek added to commands"])


func _peek(file: String) -> void:
    if file == "whoami":
        _peeked_whoami = true
        _print_pattern("Valid key structure: ")
    elif file in _files():
        await _error("%s not locked." % file)
    else:
        await _error("'%s' not found." % file)


func _print_pattern(prefix: String) -> void:
    var colors: PackedColorArray = Home.tinted(prefix, _home.paper)
    for tier in KEY_TIERS:
        colors.append(_centauri.tier_color(tier))
    _home.push(prefix + "▮".repeat(KEY_TIERS.size()), colors)


func _list_bytes() -> void:
    if _recovered.is_empty():
        await _print_file(["File is empty."])
        return
    for offset in range(0, _recovered.size(), BYTES_PER_LINE):
        var line: String = ""
        var colors: PackedColorArray = PackedColorArray()
        for index in range(offset, mini(offset + BYTES_PER_LINE, _recovered.size())):
            var glyph: String = _recovered[index]
            line += glyph + " "
            colors.append(_centauri.tier_color(_glyph_tier(glyph)))
            colors.append(_home.paper)
        _home.push(line, colors)
        await get_tree().create_timer(0.045).timeout


func _construct_key(source: String) -> void:
    if source not in ["1", "collec.byt"]:
        await _error("Error - invalid source.")
        _home.push("")
        _start_prompt()
        return

    var remaining: Dictionary[String, int] = _inventory.duplicate()
    var colors_match: bool = _candidate.length() == KEY_TIERS.size()
    for index in _candidate.length():
        var tier: int = _take_key_byte(_candidate[index], remaining)
        if tier < 0:
            await _error("Error - byt file does not contain characters needed to construct key.")
            _home.push("")
            _start_prompt()
            return
        if index < KEY_TIERS.size() and tier != KEY_TIERS[index]:
            colors_match = false

    if not colors_match:
        await _error("Error - invalid key structure.")
        _home.push("")
        _start_prompt()
        return

    _mode = Mode.FINISHED
    await _print_file(["", "Tu es une grenouille.", ""])
    await get_tree().create_timer(3.0).timeout
    _home.push("")
    for glyph in "Fin.":
        _home.append_to_line(glyph, _home.paper)
        _home.end_cursor()
        await get_tree().create_timer(0.23).timeout


func _port() -> void:
    await _print_file(["...", "Connecting...", "...", "Waiting...", "...", "Porting...", "..."], 0.16)
    _mode = Mode.CENTAURI
    _home.hide()
    _centauri.connect_screen()


func _return_home() -> void:
    _home.show()
    _home.push("")
    _start_prompt()


func _recover_byte(glyph: String, _tier: int) -> void:
    _inventory[glyph] = _inventory.get(glyph, 0) + 1
    _recovered.append(glyph)
    if _recovered.size() == 4:
        _has_peek = true
        _centauri.show_key_drop()


func _take_key_byte(glyph: String, remaining: Dictionary[String, int]) -> int:
    var copies: int = remaining.get(glyph, 0)
    if copies == 0:
        return -1
    remaining[glyph] = copies - 1
    return _glyph_tier(glyph)


func _glyph_tier(glyph: String) -> int:
    if not _inventory.has(glyph):
        return -1
    for tier in Remote.BANKS.size():
        if Remote.BANKS[tier].contains(glyph):
            return tier
    return -1


func _print_box(rows: Array[String]) -> void:
    var border: String = "-".repeat(FILE_WIDTH)
    _home.push(border, Home.tinted(border, _home.dim))
    for row in rows:
        await get_tree().create_timer(0.045).timeout
        var line: String = "| " + row.rpad(FILE_WIDTH - 4) + " |"
        var ink: PackedColorArray = Home.tinted(line, _home.paper)
        ink[0] = _home.dim
        ink[ink.size() - 1] = _home.dim
        _home.push(line, ink)
    await get_tree().create_timer(0.045).timeout
    _home.push(border, Home.tinted(border, _home.dim))


func _print_file(lines: Array[String], step: float = 0.06) -> void:
    for line in lines:
        _home.push(line)
        await get_tree().create_timer(step).timeout


func _error(message: String) -> void:
    _home.push("")
    var words: PackedStringArray = message.split(" ", false)
    for index in words.size():
        var word: String = words[index] if index == 0 else " " + words[index]
        _home.append_to_line(word, _home.warning)
        await get_tree().create_timer(0.024).timeout
