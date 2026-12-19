extends AudioStreamPlayer

enum Cue { ERROR, BYTE, KEY }

const PALETTE: Texture2D = preload("res://assets/centauri_palette.png")
const SAMPLE_RATE: int = 22050

var _cues: Array[AudioStreamWAV] = []


func _ready() -> void:
	# Read the supplied palette as a looping 32-sample wavetable for the terminal bell.
	var image: Image = PALETTE.get_image()
	var table: PackedFloat32Array = PackedFloat32Array()
	var mean: float = 0.0
	for x in image.get_width():
		var sample: float = image.get_pixel(x, 0).get_luminance()
		table.append(sample)
		mean += sample
	mean /= table.size()
	for index in table.size():
		table[index] = (table[index] - mean) * 1.6

	_cues.append(_make_cue(table, [153.0, 112.0], 0.075))
	_cues.append(_make_cue(table, [510.0, 792.0], 0.070))
	_cues.append(_make_cue(table, [510.0, 680.0, 1020.0], 0.085))


func ring(cue: Cue) -> void:
	stream = _cues[cue]
	play()


func _make_cue(table: PackedFloat32Array, notes: Array[float], duration: float) -> AudioStreamWAV:
	var note_size: int = roundi(SAMPLE_RATE * duration)
	var data: PackedByteArray = PackedByteArray()
	data.resize(note_size * notes.size() * 2)
	for note in notes.size():
		for index in note_size:
			var time: float = float(index) / SAMPLE_RATE
			var phase: float = fposmod(time * notes[note], 1.0) * table.size()
			var sample_index: int = floori(phase)
			var wave: float = lerpf(table[sample_index], table[(sample_index + 1) % table.size()],
					phase - sample_index)
			var envelope: float = minf(time / 0.005, 1.0) * (1.0 - time / duration)
			data.encode_s16((note * note_size + index) * 2, roundi(wave * envelope * 32767.0))
	var cue: AudioStreamWAV = AudioStreamWAV.new()
	cue.format = AudioStreamWAV.FORMAT_16_BITS
	cue.mix_rate = SAMPLE_RATE
	cue.data = data
	return cue
