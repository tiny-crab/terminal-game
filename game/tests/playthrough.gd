extends SceneTree
## Run with godot --headless --script res://tests/playthrough.gd after import.
## Drives the main scene with keyboard events. Animation time is stepped
## directly so this can exercise an entire run without real-time sleeps.

var game
var home: HomeTerminal
var remote: Centauri
var state: Session
var checks := 0
var failures := 0
var sounds: Array[StringName] = []


func _initialize() -> void:
    _run.call_deferred()


func _run() -> void:
    _check_pages()
    _check_duplicates()
    game = load("res://main.tscn").instantiate()
    state = Session.new(445)
    game.session = state
    root.add_child(game)
    home = game.home
    remote = game.centauri
    home.set_process(false)
    remote.set_process(false)
    remote.sounded.connect(func(cue: StringName, _pitch: float) -> void: sounds.append(cue))
    _check_home()
    _check_first_port()
    _check_discovery()
    _check_finish()
    print("%d checks, %d failures" % [checks, failures])
    game.queue_free()
    await process_frame
    await process_frame
    await create_timer(1.6).timeout
    quit(1 if failures else 0)


func _check(test: bool, description: String) -> void:
    checks += 1
    if not test:
        failures += 1
        push_error(description)


func _check_pages() -> void:
    for page in 64:
        var s := Session.new(page)
        _check(s.kinds[s.selected()] == 0, "start on red")
        _check(s.contents.length() == Session.TOTAL, "page length")
        var previous := Session.TOTAL
        for k in 4:
            var count := s.kinds.count(k)
            _check(count < previous and count >= Session.STRUCTURE.count(k), "tier inventory")
            previous = count
        s.move(Vector2i(-1000, -1000))
        _check(s.selected() == 0, "left/top edge")
        s.move(Vector2i(1000, 1000))
        _check(s.selected() == Session.TOTAL - 1, "right/bottom edge")


func _check_duplicates() -> void:
    var s := Session.new(25)
    s.contents = "aaa"
    s.kinds = PackedByteArray([1, 0, 1])
    s.collected = PackedInt32Array([0, 1, 2])
    _check(Array(s.match_key("aaaa")) == [0, 1, 1, -1], "prioritize matching copies, no reuse")
    _check(Array(s.match_key("z")) == [-1], "unavailable characters are white")
    _check(not s.key_error("aaa").is_empty(), "valid characters alone are insufficient")


func _key(code: Key, unicode := 0, pressed := true) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.unicode = unicode
    event.pressed = pressed
    game._input(event)


func _type(text: String) -> void:
    for c in text:
        _key(c.to_upper().unicode_at(0) as Key, c.unicode_at(0))


func _send(text: String) -> String:
    var start := home.lines.size()
    _type(text)
    _key(KEY_ENTER)
    home.advance(20.0)
    var output := PackedStringArray()
    for row: HomeTerminal.Row in home.lines.slice(start + 1):
        output.append(row.text)
    return "\n".join(output).strip_edges()


func _check_home() -> void:
    _check(_send("start") == "'start' command not recognized. Valid commands: list, open, port",
            "type through startup")
    _check(_send("open").ends_with("open <file_name>"), "open usage")
    _check(_send("port").ends_with("port <external_system>"), "port usage")
    _check(_send("list") == "collec.byt\nsystems.prt\ncmds\nwhoami", "initial directory")
    _check("peek" not in _send("open cmds"), "hidden command")
    _check(_send("open collec.byt") == "File is empty.", "initial inventory")
    _check("445-6.ft" in _send("open systems.prt"), "port directory")
    _check("not found" in _send("open xyz"), "missing file")
    _check("not found" in _send("port xyz"), "missing system")
    _check("not recognized" in _send("peek whoami"), "peek unavailable")
    _check(_send("open whoami") == "Locked. Key?", "hidden structure")
    _check(_send("password123").ends_with("1 - collec.byt"), "source request")
    _check("not found" in _send("2"), "source retry")
    _check("does not contain" in _send("1"), "bad key error")
    _type("lst")
    _key(KEY_LEFT)
    _key(KEY_LEFT)
    _type("i")
    _check(home.entry == "list", "edit in place")
    _key(KEY_END)
    _key(KEY_BACKSPACE)
    _check(home.entry == "lis", "backspace")
    _key(KEY_UP)
    _check(home.entry == "open whoami", "history excludes passwords")
    _key(KEY_DOWN)
    _check(home.entry == "lis", "restore draft")
    _key(KEY_ESCAPE)
    _check(home.entry.is_empty(), "clear line")
    _send("open whoami")
    _key(KEY_ESCAPE)
    _check(home.mode == HomeTerminal.Mode.COMMAND, "cancel key request")


func _port() -> void:
    _send("port centauri")
    _check(remote.visible and not home.visible, "enter centauri")
    remote.advance(1.0)
    _check(remote.phase == Centauri.Phase.LIVE, "page loaded")


func _exit_page(code: Key) -> void:
    _key(code)
    _check(remote.phase == Centauri.Phase.CLOSING and remote.ink == game.palette.tiers[1],
            "yellow exit signal")
    remote.advance(1.5)
    home.advance(1.0)
    _check(home.visible and not remote.visible, "return home")


func _check_first_port() -> void:
    _port()
    _key(KEY_A)
    _check(remote.ink == game.palette.tiers[0] and sounds.back() == &"fault", "red error with sound")
    var cell := state.selected()
    _key(KEY_SPACE)
    _key(KEY_SPACE, 0, false)
    _check(state.health[cell] == 4, "one hit")
    _exit_page(KEY_X)
    _port()
    _check(state.health[state.selected()] == 4, "damage persists")
    _key(KEY_SPACE)
    for step in 8:
        remote.advance(0.1)
    _key(KEY_SPACE, 0, false)
    _check(remote.phase == Centauri.Phase.EXTRACTING, "held space mines")
    _key(KEY_Q)
    _key(KEY_RIGHT)
    _key(KEY_SPACE)
    _check(state.selected() == cell and state.collected.size() == 1, "reveal locks input")
    remote.advance(0.95)
    _check(remote.status.ends_with("collec.byt") and remote.ink == game.palette.white,
            "retrieval status")
    _key(KEY_SPACE)
    _key(KEY_SPACE, 0, false)
    _check(state.collected.size() == 1, "no double mining")
    for k in [1, 2, 3]:
        _mine(k)
        if k == 2:
            _check("peek.key" not in state.files(), "no early peek")
    _check(remote.status.ends_with("peek.key") and remote.ink == game.palette.tiers[2],
            "fourth block drops peek.key")
    _check(&"peek" in sounds and &"collect" in sounds, "recovery sounds")
    _exit_page(KEY_Q)


func _mine(kind: int) -> void:
    var cell := -1
    for i in Session.TOTAL:
        if state.kinds[i] == kind and state.health[i] > 0:
            cell = i
            break
    _check(cell >= 0, "solvable page")
    if cell < 0:
        return
    var target := Vector2i(cell % Session.WIDTH, floori(float(cell) / Session.WIDTH))
    var travel := target - state.cursor
    for x in absi(travel.x):
        _key(KEY_RIGHT if travel.x > 0 else KEY_LEFT)
    for y in absi(travel.y):
        _key(KEY_DOWN if travel.y > 0 else KEY_UP)
    _check(cell == state.selected(), "arrow navigation")
    var hits: int = [5, 10, 25, 50][kind]
    for j in hits:
        _key(KEY_SPACE)
        _key(KEY_SPACE, 0, false)
        _check(state.health[cell] == hits - j - 1, "exact hardness")
    _check(state.collected[-1] == cell and remote.phase == Centauri.Phase.EXTRACTING, "extracted")
    remote.advance(1.0)


func _check_discovery() -> void:
    _check(_send("list").ends_with("peek.key"), "file appears")
    _check("not recognized" in _send("peek whoami"), "install required")
    _check(_send("open peek.key") == "peek added to commands", "install")
    _check("peek <locked_file>" in _send("open cmds"), "cmds updated")
    _check(_send("peek").ends_with("peek <locked_file>"), "peek usage")
    _check(_send("peek collec.byt") == "collec.byt not locked.", "unlocked file")
    var expected := Phosphor.BLOCK.repeat(15)
    _check(_send("peek whoami") == "Valid key structure: " + expected, "15-slot structure")
    var recovered := _send("open collec.byt")
    for j in 4:
        _check(recovered[j] == state.contents[state.collected[j]], "collection order")
        _check(home.lines[-2].inks[j] == game.palette.tiers[j], "preserve original color")
    _check(_send("open whoami") == "Locked. Key? " + expected, "key hint persists")
    _type(recovered[0] + "!")
    var prompt := home._prompt()
    _check(prompt.inks[2] == game.palette.tiers[0] and prompt.inks[3] == Color.WHITE,
            "live key colors")
    _key(KEY_ESCAPE)
    _port()


func _check_finish() -> void:
    var bank: Array = [[], [], [], []]
    for cell in state.collected:
        bank[state.kinds[cell]].append(state.contents[cell])
    for k in 4:
        for j in Session.STRUCTURE.count(k) - bank[k].size():
            _mine(k)
            bank[k].append(state.contents[state.collected[-1]])
    _exit_page(KEY_X)
    _check(_send("open collec.byt").length() == 15, "all 15 recovered")
    var solution := ""
    for kind in Session.STRUCTURE:
        solution += bank[kind].pop_back()
    _send("open whoami")
    _send(solution)
    _type("collec.byt")
    _key(KEY_ENTER)
    home.advance(0.33)
    _check(home.mode == HomeTerminal.Mode.ENDING and home.lines[home.printed - 2].text ==
            "Tu es une grenouille.", "identity revealed")
    _type("list")
    home.advance(2.97)
    _check(home.revealed == 0 and home.entry.is_empty(), "three-second silence, no prompt")
    home.advance(0.03)
    _check(home.revealed == 1, "Fin. types one character at a time")
    home.advance(1.0)
    _check(home.mode == HomeTerminal.Mode.HALTED and home.lines[-1].text == "Fin.", "ending")
    var count := home.lines.size()
    _send("port centauri")
    _key(KEY_ESCAPE)
    _check(home.lines.size() == count and home.entry.is_empty() and home.visible, "terminal locked")
