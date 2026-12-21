class_name TerminalAudio
extends Node
## The source folder has no samples. Scan the silhouettes of two 16px
## tiles into wavetables. Their different outlines give the machines their
## own voices. Bake every cue once so input never waits for synthesis.

const HOME_SHAPE: Texture2D = preload("res://assets/tile_0205.png")
const REMOTE_SHAPE: Texture2D = preload("res://assets/tile_0272.png")
const RATE := 22050
const POLYPHONY := 10
# Start time, duration, initial Hz, final Hz, volume, noise mix.
const HOME_NOTES := {
    &"type": [[0, .029, 890, 240, .075, .35]],
    &"enter": [[0, .05, 410, 190, .09, .3], [.028, .05, 960, 790, .055, .1]],
    &"ready": [[0, .19, 523, 523, .095, 0], [.085, .31, 784, 784, .085, 0]],
    &"reject": [[0, .11, 311, 311, .088, 0], [.085, .16, 233, 220, .08, .04]],
    &"port": [[0, .13, 880, 872, .062, .04], [.053, .19, 1320, 1305, .043, .04]],
    &"open": [[0, .64, 262, 262, .095, 0], [.16, .56, 392, 392, .075, 0],
            [.32, .97, 659, 659, .054, 0]],
}
const REMOTE_NOTES := {
    &"connect": [[0, .39, 86, 41, .15, .6], [.11, .48, 175, 911, .056, .32],
            [.44, .19, 96, 52, .15, .25]],
    &"disconnect": [[0, .45, 630, 98, .07, .1], [.15, .72, 91, 40, .12, .44]],
    &"fault": [[0, .19, 134, 97, .15, .13], [.082, .17, 141, 90, .125, .11]],
    &"seek": [[0, .027, 660, 310, .06, .32]],
    &"hit": [[0, .1, 208, 54, .22, .16], [0, .044, 1304, 610, .072, .41],
            [.012, .14, 683, 666, .035, .09]],
    &"break": [[0, .18, 202, 44, .21, .32], [.016, .22, 982, 262, .11, .32]],
    &"collect": [[0, .17, 660, 660, .087, 0], [.074, .25, 989, 989, .08, 0]],
    &"peek": [[0, .14, 740, 740, .08, 0], [.08, .15, 988, 988, .08, 0],
            [.16, .51, 1480, 1480, .055, 0]],
}

var _voices: Array[AudioStreamPlayer] = []
var _bank := {}
var _next := 0
var _hum := AudioStreamPlayer.new()
var _fade: Tween
var _random := RandomNumberGenerator.new()


func _ready() -> void:
    _random.seed = 445
    for i in POLYPHONY:
        var voice := AudioStreamPlayer.new()
        add_child(voice)
        _voices.append(voice)
    var home := _scan(HOME_SHAPE)
    var remote := _scan(REMOTE_SHAPE)
    for cue: StringName in HOME_NOTES:
        _bank[cue] = _bake(HOME_NOTES[cue], home)
    for cue: StringName in REMOTE_NOTES:
        _bank[cue] = _bake(REMOTE_NOTES[cue], remote)
    add_child(_hum)
    _hum.volume_db = -60
    _hum.stream = _drone(remote)


func play(cue: StringName, pitch: float = 1.0) -> void:
    var voice := _voices[_next]
    _next = (_next + 1) % POLYPHONY
    voice.stream = _bank[cue]
    voice.pitch_scale = pitch
    voice.play()


func machine(on: bool) -> void:
    if _fade:
        _fade.kill()
    _fade = create_tween()
    if on:
        _hum.play()
    _fade.tween_property(_hum, "volume_db", -21.0 if on else -60.0, 0.42)
    if not on:
        _fade.tween_callback(_hum.stop)


func _scan(texture: Texture2D) -> PackedFloat32Array:
    var tile := texture.get_image()
    var table := PackedFloat32Array()
    var avg := 0.0
    for x in 16:
        var depth := 0.0
        for y in 16:
            depth += tile.get_pixel(x, y).a
        table.append(depth)
        avg += depth / 16
    var peak := 1.0
    for i in 16:
        table[i] -= avg
        peak = maxf(peak, absf(table[i]))
    for i in 16:
        table[i] /= peak
    return table


func _wave(table: PackedFloat32Array, phase: float) -> float:
    var index := fposmod(phase, 1.0) * 16.0
    var i := floori(index)
    return lerpf(table[i % 16], table[(i + 1) % 16], index - i)


func _bake(notes: Array, table: PackedFloat32Array) -> AudioStreamWAV:
    var samples := PackedFloat32Array()
    for note: Array in notes:
        var start := int(note[0] * RATE)
        var count := int(note[1] * RATE)
        samples.resize(maxi(samples.size(), start + count))
        var phase := 0.0
        for frame in count:
            var f := float(frame) / count
            var env := minf(1.0, frame / 35.0) * pow(1.0 - f, 2.5)
            phase += lerpf(note[2], note[3], f) / RATE
            var tone := _wave(table, phase)
            samples[start + frame] += env * note[4] * lerpf(tone, _random.randf_range(-1, 1), note[5])
    return _stream(samples)


func _drone(table: PackedFloat32Array) -> AudioStreamWAV:
    # Integer cycles over four seconds keep the flywheel loop seamless.
    var samples := PackedFloat32Array()
    samples.resize(RATE * 4)
    for frame in samples.size():
        var t := float(frame) / RATE
        var pulse := 0.15 + 0.06 * sin(TAU * t * 1.5)
        samples[frame] = pulse * _wave(table, t * 53.0) + 0.13 * sin(TAU * 106.5 * t)
        samples[frame] += 0.025 * sin(TAU * 427.75 * t) * sin(TAU * t * 0.5)
    var wav := _stream(samples)
    wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
    wav.loop_end = samples.size()
    return wav


func _stream(samples: PackedFloat32Array) -> AudioStreamWAV:
    var bytes := PackedByteArray()
    bytes.resize(2 * samples.size())
    for frame in samples.size():
        bytes.encode_s16(frame * 2, roundi(clampf(samples[frame], -1, 1) * 32767))
    var audio := AudioStreamWAV.new()
    audio.format = AudioStreamWAV.FORMAT_16_BITS
    audio.mix_rate = RATE
    audio.data = bytes
    return audio
