extends Node
## One screen, two systems: home and centauri take turns under the same CRT glass.

@onready var sfx: Sfx = $Sfx
@onready var home: Node2D = $Home
@onready var centauri: Node2D = $Centauri

var state: GameState


func _ready() -> void:
    var seed_value := -1
    var args := OS.get_cmdline_user_args()
    var at := args.find("--seed")
    if at >= 0 and at + 1 < args.size():
        seed_value = int(args[at + 1])
    state = GameState.new(seed_value)
    state.generate(centauri.COLS, centauri.ROWS)
    home.setup(state, sfx)
    centauri.setup(state, sfx)
    home.port_requested.connect(_on_port)
    centauri.exited.connect(_on_exited)
    if OS.get_name() != "Web":
        Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
    home.boot()


func _on_port() -> void:
    await get_tree().create_timer(0.3).timeout
    home.visible = false
    centauri.enter()


func _on_exited() -> void:
    await get_tree().create_timer(0.4).timeout
    home.resume()


func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
        var win := get_window()
        var full := win.mode == Window.MODE_FULLSCREEN
        win.mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
        get_viewport().set_input_as_handled()
