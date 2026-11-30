extends Node
## Tiny procedural chiptune: one 4-bar loop per stage theme, generated once and
## cached. Keeps playing across retries (only changes when the theme changes).

const RATE := 11025
const BPM := 132.0
const THEMES := {
	# root MIDI note, chord roots (scale degrees in semitones), lead pattern seed
	"title":      [57, [0, 5, 3, 7], 11],
	"kart":       [60, [0, 9, 5, 7], 3],
	"suburb":     [62, [0, 7, 9, 5], 7],
	"roundabout": [57, [0, 3, 8, 10], 5],
	"roadworks":  [55, [0, 3, 5, 3], 13],
	"machine":    [52, [0, 1, 0, 6], 17],
}
var player: AudioStreamPlayer
var cache := {}
var current := ""

func _ready() -> void:
	player = AudioStreamPlayer.new()
	player.bus = "Music"
	player.volume_db = -8.0
	add_child(player)

var job := {}          # incremental generation in progress

func play_theme(theme: String) -> void:
	if not THEMES.has(theme):
		theme = "kart"
	if theme == current and (player.playing or not job.is_empty()):
		return
	current = theme
	if cache.has(theme):
		player.stream = cache[theme]
		player.play()
		return
	player.stop()
	_start_job(theme)

## Builds a loop a few thousand samples per frame so no frame stalls.
func _process(_delta: float) -> void:
	if job.is_empty():
		return
	var end: int = min(job["i"] + 4000, job["n"])
	_fill(job, job["i"], end)
	job["i"] = end
	if end >= job["n"]:
		var w := _finish(job)
		cache[job["theme"]] = w
		var theme: String = job["theme"]
		job = {}
		if theme == current:
			player.stream = w
			player.play()

func stop() -> void:
	current = ""
	player.stop()

static func _freq(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)

func _start_job(theme: String) -> void:
	var def: Array = THEMES[theme]
	var rng := RandomNumberGenerator.new()
	rng.seed = def[2]
	var step_len := 60.0 / BPM / 4.0
	var n := int(step_len * 64 * RATE)
	var pattern := []
	for i in 16:
		pattern.append(-1 if rng.randf() < 0.3 else rng.randi_range(0, 3))
	var data := PackedByteArray()
	data.resize(n * 2)
	job = {"theme": theme, "def": def, "rng": rng, "pattern": pattern, "n": n, "i": 0, "step_len": step_len, "data": data}

## Writes samples [from, to) of the loop into job["data"].
func _fill(j: Dictionary, from: int, to: int) -> void:
	var def: Array = j["def"]
	var root: int = def[0]
	var chords: Array = def[1]
	var rng: RandomNumberGenerator = j["rng"]
	var pattern: Array = j["pattern"]
	var step_len: float = j["step_len"]
	var data: PackedByteArray = j["data"]
	var minor: bool = int(chords[1]) in [3, 8]
	var third := 3 if minor else 4
	var tones := [0, third, 7, 12]
	for i in range(from, to):
		var tg := float(i) / RATE
		var st := int(tg / step_len)
		var t := tg - st * step_len
		var bar := st / 16
		var chord_root: int = root + int(chords[bar % chords.size()])
		var bass_f := _freq(chord_root - 24 + (12 if st % 4 == 2 else 0))
		var lead_i: int = pattern[st % 16]
		var v := 0.0
		var ph := fmod(tg * bass_f, 1.0)
		v += (absf(ph * 4.0 - 2.0) - 1.0) * 0.32 * exp(-t * 3.0)
		if lead_i >= 0:
			var lead_f := _freq(chord_root + tones[lead_i])
			v += (0.16 if fmod(tg * lead_f, 1.0) < 0.25 else -0.16) * exp(-t * 9.0)
		if st % 4 == 0 and t < 0.12:
			v += sin(TAU * (90.0 - t * 400.0) * t) * 0.5 * (1.0 - t / 0.12)
		if st % 2 == 1 and t < 0.03:
			v += rng.randf_range(-1, 1) * 0.12 * (1.0 - t / 0.03)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))

func _finish(j: Dictionary) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = j["data"]
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = j["n"]
	return w
