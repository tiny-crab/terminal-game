class_name Session
extends RefCounted
## The virtual filesystem and the mutable contents of one Centauri page.
## A cell's index is also its identity in collec.byt. Nothing touches the host OS.

const WIDTH := 66
const HEIGHT := 26
const TOTAL := WIDTH * HEIGHT
const HARDNESS := [5, 10, 25, 50]
const STRUCTURE := [0, 1, 0, 0, 2, 0, 1, 0, 3, 0, 1, 2, 0, 1, 0]
const ALPHABET := "abcdefghijkmnpqrstuvwxyz23456789"
const FILES := ["collec.byt", "systems.prt", "cmds", "whoami"]
const COMMANDS := {
    "list": ["", "shows files in system"],
    "open": ["<file_name>", "opens a file"],
    "port": ["<external_system>", "ports to a system defined in a .prt file"],
    "peek": ["<locked_file>", "shows the key structure"],
}

var kinds := PackedByteArray()
var health := PackedByteArray()
var luma := PackedFloat32Array()
var contents := ""
var collected := PackedInt32Array()
var cursor := Vector2i(WIDTH / 2, HEIGHT / 2)
var installed := false
var inspected := false


func _init(page_seed: int = randi()) -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = page_seed
    var field := FastNoiseLite.new()
    field.seed = rng.randi()
    field.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    field.frequency = 0.071
    field.fractal_octaves = 3
    field.fractal_gain = 0.43

    kinds.resize(TOTAL)
    health.resize(TOTAL)
    luma.resize(TOTAL)
    var levels := PackedFloat32Array()
    for y in HEIGHT:
        for x in WIDTH:
            levels.append(field.get_noise_2d(x, y * 1.34))
            var fine := field.get_noise_2d(7 * x + 113, 6 * y)
            luma[y * WIDTH + x] = clampf(0.87 + fine * 0.42 + rng.randf_range(-0.14, 0.09), 0.5, 1.0)
            contents += ALPHABET[rng.randi_range(0, ALPHABET.length() - 1)]

    # Quantiles give every noise seed enough of each color to finish.
    var ranks := levels.duplicate()
    ranks.sort()
    for i in TOTAL:
        var k := 0
        for threshold in [0.59, 0.84, 0.96]:
            if levels[i] > ranks[int(TOTAL * threshold)]:
                k += 1
        kinds[i] = k
        health[i] = HARDNESS[k]
    # Land on an easy byte, even if the middle of this page is solid blue.
    var best := INF
    for i in TOTAL:
        var pos := Vector2i(i % WIDTH, floori(float(i) / WIDTH))
        var distance := pos.distance_squared_to(Vector2i(WIDTH / 2, HEIGHT / 2))
        if kinds[i] == 0 and distance < best:
            cursor = pos
            best = distance


func files() -> Array:
    return FILES + (["peek.key"] if collected.size() >= 4 else [])


func commands() -> Array:
    return COMMANDS.keys().slice(0, 4 if installed else 3)


func selected() -> int:
    return cursor.y * WIDTH + cursor.x


func move(step: Vector2i) -> void:
    cursor = (cursor + step).clamp(Vector2i.ZERO, Vector2i(WIDTH - 1, HEIGHT - 1))


func hit() -> bool:
    var i := selected()
    if health[i] == 0:
        return false
    health[i] -= 1
    if health[i] != 0:
        return false
    collected.append(i)
    return true


## Give exact color matches first pick when one letter exists in several
## colors. Then color other available letters for feedback. Never reuse a byte.
func match_key(key: String) -> PackedInt32Array:
    var stock := {}
    for i in collected:
        var letter := contents[i]
        if not stock.has(letter):
            stock[letter] = [0, 0, 0, 0]
        stock[letter][kinds[i]] += 1
    var colors := PackedInt32Array()
    colors.resize(key.length())
    colors.fill(-1)
    for j in mini(key.length(), STRUCTURE.size()):
        var kind: int = STRUCTURE[j]
        if stock.has(key[j]) and stock[key[j]][kind] > 0:
            colors[j] = kind
            stock[key[j]][kind] -= 1
    for j in key.length():
        if colors[j] != -1 or not stock.has(key[j]):
            continue
        for k in HARDNESS.size():
            if stock[key[j]][k] > 0:
                colors[j] = k
                stock[key[j]][k] -= 1
                break
    return colors


func key_error(key: String) -> String:
    var colors := match_key(key)
    if colors.has(-1) or key.is_empty():
        return "Error - byt file does not contain characters needed to construct key."
    if Array(colors) != STRUCTURE:
        return "Error - invalid key structure."
    return ""
