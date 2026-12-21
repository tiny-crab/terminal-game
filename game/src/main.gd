extends Control

var session := Session.new()
var palette := Phosphor.new()

@onready var home: HomeTerminal = $Home
@onready var centauri: Centauri = $Centauri
@onready var sound: TerminalAudio = $Sound


func _ready() -> void:
    _fit_retina_window()
    Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
    home.ported.connect(_connect_page)
    centauri.disconnected.connect(_return_home)
    home.sounded.connect(sound.play)
    centauri.sounded.connect(sound.play)
    home.boot(session, palette)


func _fit_retina_window() -> void:
    # Godot measures desktop windows in physical pixels. Leave embedded,
    # maximized and explicitly sized runs under the caller's control.
    var window := get_window()
    if DisplayServer.get_name() != "macOS" or window.mode != Window.MODE_WINDOWED:
        return
    if window.size != Vector2i(1152, 720) or Engine.is_embedded_in_editor():
        return
    var screen := window.current_screen
    if DisplayServer.screen_get_scale(screen) < 2.0:
        return
    var area := DisplayServer.screen_get_usable_rect(screen)
    var factor := mini(180, floori(minf(area.size.x / 16.0, area.size.y / 10.0) * 0.92))
    window.size = Vector2i(16, 10) * factor
    window.position = area.get_center() - window.size / 2


func _input(event: InputEvent) -> void:
    if event is not InputEventKey:
        return
    var key := event as InputEventKey
    if centauri.visible:
        centauri.handle(key)
    elif key.pressed:
        home.handle(key)
    get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
        centauri.stop_repeat()


func _connect_page() -> void:
    home.hide()
    centauri.show()
    centauri.connect_page(session, palette)
    sound.machine(true)


func _return_home() -> void:
    centauri.hide()
    home.show()
    home.reconnect()
    sound.machine(false)
