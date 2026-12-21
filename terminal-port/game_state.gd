class_name GameState
extends RefCounted
## Everything that outlives a visit: centauri's blocks, what was pulled out of them,
## and what the home system has unlocked.

## Red, yellow, green, blue: softest and most common first.
const KIND_COLORS: Array[Color] = [Color("#ea6262"), Color("#fcef8d"), Color("#6bc96c"), Color("#6d80fa")]
const HARDNESS: Array[int] = [5, 10, 25, 50]
## Share of the field of each kind.
const SHARE: Array[float] = [0.64, 0.24, 0.09, 0.03]
const KEY_COUNTS: Array[int] = [8, 4, 2, 1]
const BROKEN := 255
const ALNUM := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
## The byte that drops peek.key.
const PEEK_AT := 4

var rng := RandomNumberGenerator.new()
var cols := 0
var rows := 0
var kinds := PackedByteArray()
var hits := PackedInt32Array()
var chars: Array[String] = []
## {c: String, kind: int}, in the order they were pulled out.
var collected: Array[Dictionary] = []
var broken := 0
var visits := 0
var peek_found := false
var peek_unlocked := false
var whoami_peeked := false
## whoami's key: the kind each of its characters must come from.
var key_kinds: Array[int] = []


func _init(seed_value := -1) -> void:
	if seed_value < 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	for k in KEY_COUNTS.size():
		for n in KEY_COUNTS[k]:
			key_kinds.append(k)
	for i in range(key_kinds.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t := key_kinds[i]
		key_kinds[i] = key_kinds[j]
		key_kinds[j] = t


## Fills the field from smooth noise: the highest ground is blue, ringed by green,
## then yellow, in a sea of red.
func generate(c: int, r: int) -> void:
	cols = c
	rows = r
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	var vals := PackedFloat32Array()
	for y in r:
		for x in c:
			# Cells are half again as tall as wide.
			vals.append(noise.get_noise_2d(x, y * 1.5) + rng.randf_range(-0.05, 0.05))
	var sorted := vals.duplicate()
	sorted.sort()
	var n := vals.size()
	var cuts: Array[float] = []
	var acc := 0.0
	for k in SHARE.size() - 1:
		acc += SHARE[k]
		cuts.append(sorted[int(n * acc)])
	kinds.resize(n)
	hits.resize(n)
	chars.clear()
	for i in n:
		var k := 0
		while k < cuts.size() and vals[i] >= cuts[k]:
			k += 1
		kinds[i] = k
		hits[i] = 0
		chars.append(ALNUM[rng.randi_range(0, ALNUM.length() - 1)])


func count(kind: int) -> int:
	var total := 0
	for k in kinds:
		if k == kind:
			total += 1
	return total


## Adds a byte to collec.byt; returns how many have been broken out so far.
func collect(c: String, kind: int) -> int:
	collected.append({"c": c, "kind": kind})
	broken += 1
	return broken


## Which kind each typed character is drawn from in collec.byt (-1: not in it), and
## whether the text is a valid key: one character per ▮, each from collec.byt and of
## that ▮'s colour, no byte used twice.
func match_key(text: String) -> Dictionary:
	var pool := {}
	for it in collected:
		var id := "%s|%d" % [it.c, it.kind]
		pool[id] = pool.get(id, 0) + 1
	var kinds_of: Array[int] = []
	kinds_of.resize(text.length())
	kinds_of.fill(-1)
	for i in text.length():
		if i < key_kinds.size():
			var id := "%s|%d" % [text[i], key_kinds[i]]
			if pool.get(id, 0) > 0:
				pool[id] -= 1
				kinds_of[i] = key_kinds[i]
	var valid := text.length() == key_kinds.size() and not kinds_of.has(-1)
	for i in text.length():
		if kinds_of[i] != -1:
			continue
		for k in KIND_COLORS.size():
			var id := "%s|%d" % [text[i], k]
			if pool.get(id, 0) > 0:
				pool[id] -= 1
				kinds_of[i] = k
				break
	return {"kinds": kinds_of, "valid": valid}
