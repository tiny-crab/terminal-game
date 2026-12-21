class_name Sfx
extends Node
## Every sound in the game, synthesised at start-up (the design's assets carry no audio).
## Home: soft clicks, a polite two-note beep, a mains hum.
## Centauri: struck metal, crumbling bytes, a bitcrushed buzz, a factory drone.

const RATE := 22050

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _amb: AudioStreamPlayer
var _amb_tween: Tween
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1337
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_amb = AudioStreamPlayer.new()
	add_child(_amb)
	_build()


func play(sound: String, pitch := 1.0, db := 0.0) -> void:
	var s: AudioStream = _streams.get(sound)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.pitch_scale = pitch
	p.volume_db = db
	p.play()


func ambient(sound: String, db := -18.0, fade := 1.0) -> void:
	if _amb_tween:
		_amb_tween.kill()
	if _amb.stream != _streams[sound] or not _amb.playing:
		_amb.stream = _streams[sound]
		_amb.volume_db = -50.0
		_amb.play()
	_amb_tween = create_tween()
	_amb_tween.tween_property(_amb, "volume_db", db, fade)


func ambient_stop(fade := 0.5) -> void:
	if _amb_tween:
		_amb_tween.kill()
	_amb_tween = create_tween()
	_amb_tween.tween_property(_amb, "volume_db", -60.0, fade)
	_amb_tween.tween_callback(_amb.stop)


func has(sound: String) -> bool:
	return _streams.has(sound)


# --- synthesis --------------------------------------------------------------

func _n() -> float:
	return _rng.randf() * 2.0 - 1.0


static func _sq(ph: float) -> float:
	return 1.0 if fposmod(ph, 1.0) < 0.5 else -1.0


static func _saw(ph: float) -> float:
	return fposmod(ph, 1.0) * 2.0 - 1.0


static func _crush(s: float, steps: float) -> float:
	return roundf(s * steps) / steps


static func _env(t: float, dur: float, att := 0.003, rel := 0.02) -> float:
	return clampf(t / att, 0.0, 1.0) * clampf((dur - t) / rel, 0.0, 1.0)


static func _buf(sec: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(sec * RATE))
	b.fill(0.0)
	return b


static func _lp(b: PackedFloat32Array, a: float) -> PackedFloat32Array:
	var y := 0.0
	for i in b.size():
		y += a * (b[i] - y)
		b[i] = y
	return b


static func _wav(b: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		data.encode_s16(i * 2, int(clampf(b[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = b.size()
	return w


## Square-wave notes: [[freq, start, length], ...]
func _notes(notes: Array, amp: float, total: float, soften := 0.3) -> PackedFloat32Array:
	var b := _buf(total)
	for nt in notes:
		var f: float = nt[0]
		var start := int(nt[1] * RATE)
		var dur: float = nt[2]
		for i in int(dur * RATE):
			if start + i >= b.size():
				break
			var t := i / float(RATE)
			b[start + i] += _sq(f * t) * amp * _env(t, dur, 0.004, 0.03)
	return _lp(b, soften)


## Struck metal: inharmonic partials over a noise transient.
func _metal(b: PackedFloat32Array, at: float, base: float, amp: float, decay: float) -> void:
	var partials := [[1.0, 0.5], [2.32, 0.3], [4.25, 0.2], [6.63, 0.12]]
	var start := int(at * RATE)
	var y := 0.0
	for i in int(RATE / decay * 6.0):
		if start + i >= b.size():
			break
		var t := i / float(RATE)
		var s := 0.0
		for k in partials.size():
			s += sin(TAU * base * partials[k][0] * t) * partials[k][1] * exp(-t * decay * (1.0 + k * 0.6))
		y += 0.4 * (_n() - y)
		s += y * exp(-t * 180.0) * 0.6
		b[start + i] += s * amp


func _build() -> void:
	var b: PackedFloat32Array

	# Home keystroke.
	b = _buf(0.035)
	var y := 0.0
	for i in b.size():
		var t := i / float(RATE)
		y += 0.45 * (_n() - y)
		b[i] = y * exp(-t * 220.0) * 0.55 + sin(TAU * 1700.0 * t) * exp(-t * 500.0) * 0.18
	_streams["key"] = _wav(b)

	# Printed character.
	b = _buf(0.012)
	for i in b.size():
		var t := i / float(RATE)
		b[i] = _n() * exp(-t * 700.0) * 0.35
	_streams["tick"] = _wav(_lp(b, 0.6))

	# Home error.
	_streams["beep"] = _wav(_notes([[392.0, 0.0, 0.09], [294.0, 0.12, 0.14]], 0.22, 0.28))

	# Power on: a relay thunk and a rising whine.
	b = _buf(1.4)
	y = 0.0
	var ph := 0.0
	for i in b.size():
		var t := i / float(RATE)
		y += 0.3 * (_n() - y)
		ph += (140.0 + 90.0 * t) / RATE
		b[i] = sin(TAU * 48.0 * t) * exp(-t * 5.0) * 0.55 + y * exp(-t * 40.0) * 0.5 \
			+ sin(TAU * ph) * 0.07 * exp(-t * 1.5) * clampf(t * 8.0, 0.0, 1.0)
	_streams["power"] = _wav(b)

	# Port: tone dialling, the handshake shriek, the carrier hiss.
	b = _buf(0.75)
	var pairs := [[697.0, 1209.0], [770.0, 1336.0], [852.0, 1477.0], [941.0, 1336.0], [697.0, 1477.0]]
	for d in pairs.size():
		var start := int(d * 0.14 * RATE)
		for i in int(0.09 * RATE):
			var t := i / float(RATE)
			b[start + i] += (sin(TAU * pairs[d][0] * t) + sin(TAU * pairs[d][1] * t)) * 0.12 * _env(t, 0.09)
	_streams["dial"] = _wav(b)

	b = _buf(1.5)
	ph = 0.0
	y = 0.0
	for i in b.size():
		var t := i / float(RATE)
		var s := 0.0
		if t < 0.45:
			var f := 2100.0 if int(t * 10.0) % 2 == 0 else 1300.0
			s = sin(TAU * f * t) * 0.35
		else:
			ph += (1800.0 + 600.0 * sin(TAU * 11.0 * t) + 300.0 * _sq(t * 3.0)) / RATE
			y += 0.5 * (_n() - y)
			s = _crush(sin(TAU * ph) * 0.5 + y * 0.35, 6.0)
		b[i] = s * 0.32 * _env(t, 1.5, 0.01, 0.1)
	_streams["shriek"] = _wav(b)

	b = _buf(1.4)
	y = 0.0
	for i in b.size():
		var t := i / float(RATE)
		y += 0.5 * (_n() - y)
		b[i] = (y * (0.6 + 0.4 * sin(TAU * 25.0 * t)) * 0.4 + sin(TAU * 2400.0 * t) * 0.06) * _env(t, 1.4, 0.05, 0.3)
	_streams["hiss"] = _wav(b)

	# Static burst: switching screens.
	b = _buf(0.45)
	for i in b.size():
		var t := i / float(RATE)
		b[i] = _crush(_n(), 3.0) * 0.4 * _env(t, 0.45, 0.002, 0.2)
	_streams["static"] = _wav(b)

	# Home mains hum (loops: whole cycles in 2 s).
	b = _buf(2.0)
	y = 0.0
	for i in b.size():
		var t := i / float(RATE)
		y += 0.05 * (_n() - y)
		b[i] = sin(TAU * 60.0 * t) * 0.3 + sin(TAU * 120.0 * t) * 0.15 + sin(TAU * 180.0 * t) * 0.05 + y * 0.3
	_streams["hum"] = _wav(b, true)

	_streams["drone"] = _wav(_drone(), true)

	# Centauri: a hit, a hit on nothing, a block giving way.
	b = _buf(0.35)
	_metal(b, 0.0, 210.0, 0.6, 14.0)
	_streams["hit"] = _wav(b)

	b = _buf(0.15)
	y = 0.0
	for i in b.size():
		var t := i / float(RATE)
		y += 0.2 * (_n() - y)
		b[i] = sin(TAU * 80.0 * t) * exp(-t * 30.0) * 0.4 + y * exp(-t * 40.0) * 0.4
	_streams["thud"] = _wav(b)

	b = _buf(0.6)
	y = 0.0
	for i in b.size():
		var t := i / float(RATE)
		y += 0.2 * (_n() - y)
		var crackle := _n() * 0.8 if _rng.randf() < 0.02 else 0.0
		b[i] = _crush((y * 1.2 + crackle) * exp(-t * 7.0) * 0.6 + sin(TAU * 65.0 * t) * exp(-t * 12.0) * 0.5, 24.0)
	_metal(b, 0.0, 150.0, 0.3, 9.0)
	_streams["break"] = _wav(b)

	b = _buf(0.05)
	for i in b.size():
		var t := i / float(RATE)
		b[i] = _sq(1320.0 * t) * exp(-t * 60.0) * 0.15
	_streams["flash"] = _wav(_lp(b, 0.4))

	_streams["msg"] = _wav(_notes([[660.0, 0.0, 0.05], [990.0, 0.06, 0.08]], 0.16, 0.16))
	_streams["keyfile"] = _wav(_notes([[523.0, 0.0, 0.07], [659.0, 0.08, 0.07], [784.0, 0.16, 0.07], [1047.0, 0.24, 0.3]], 0.15, 0.6))

	# Centauri error: two detuned saws, crushed.
	b = _buf(0.3)
	for i in b.size():
		var t := i / float(RATE)
		var s := (_saw(92.0 * t) + _saw(97.5 * t)) * 0.5
		b[i] = (_crush(s, 3.0) * 0.4 + _n() * 0.08) * _env(t, 0.3, 0.003, 0.08)
	_streams["err"] = _wav(b)

	b = _buf(0.7)
	ph = 0.0
	for i in b.size():
		var t := i / float(RATE)
		ph += (60.0 + 700.0 * exp(-t * 4.0)) / RATE
		b[i] = _sq(ph) * 0.16 * _env(t, 0.7, 0.003, 0.2)
	_streams["exit"] = _wav(_lp(b, 0.5))

	b = _buf(0.012)
	for i in b.size():
		var t := i / float(RATE)
		b[i] = _n() * exp(-t * 600.0) * 0.25
	_streams["move"] = _wav(_lp(b, 0.5))

	b = _buf(0.12)
	for i in b.size():
		var t := i / float(RATE)
		b[i] = (_crush(_n(), 2.0) * 0.2 + _sq(50.0 * t) * 0.1) * _env(t, 0.12)
	_streams["glitch"] = _wav(b)


## An 8 s loop: a low saw, rumble, distant clanks and a creaking joint.
func _drone() -> PackedFloat32Array:
	var n := 8 * RATE
	var fade := RATE / 2
	var b := _buf((n + fade) / float(RATE))
	var br := 0.0
	var s1 := 0.0
	for i in b.size():
		var t := i / float(RATE)
		br = br * 0.996 + _n() * 0.04
		s1 += 0.04 * (_saw(55.0 * t) - s1)
		b[i] = br * 0.5 + s1 * 0.35 + sin(TAU * 27.5 * t) * 0.15
	for ct in [0.9, 2.7, 4.6, 6.4, 7.2]:
		_metal(b, ct, _rng.randf_range(120.0, 320.0), _rng.randf_range(0.08, 0.2), _rng.randf_range(5.0, 9.0))
	var start := int(3.6 * RATE)
	var ph := 0.0
	for i in int(1.1 * RATE):
		var t := i / float(RATE)
		ph += (95.0 - 30.0 * t) / RATE
		b[start + i] += _saw(ph) * 0.06 * sin(PI * t / 1.1)
	for i in fade:
		var a := i / float(fade)
		b[i] = b[i] * a + b[n + i] * (1.0 - a)
	b.resize(n)
	var peak := 0.0
	for v in b:
		peak = maxf(peak, absf(v))
	for i in b.size():
		b[i] *= 0.8 / peak
	return b
