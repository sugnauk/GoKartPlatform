extends Node
## Procedurally generated sound effects (no external audio files).

const RATE := 22050
var sounds := {}
var players: Array[AudioStreamPlayer] = []
var engine: AudioStreamPlayer
var skid: AudioStreamPlayer
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 1234
	sounds["skid"] = _make(0.16, func(t, i): return _noise() * 0.5 * _env(t, 0.005, 0.16) * (0.6 + 0.4 * sin(t * 900.0)))
	sounds["hop"] = _make(0.14, func(t, i): return _sq(t, 300.0 + t * 2600.0) * 0.35 * _env(t, 0.003, 0.14))
	sounds["land"] = _make(0.1, func(t, i): return (sin(TAU * (110.0 - t * 500.0) * t) * 0.8 + _noise() * 0.25) * _env(t, 0.002, 0.1))
	sounds["cone"] = _make(0.16, func(t, i): return (_sq(t, 980.0 - t * 3000.0) * 0.35 + (_noise() * 0.6 if t < 0.015 else 0.0)) * _env(t, 0.001, 0.16))
	sounds["crash"] = _make(0.35, func(t, i): return (_noise() * 0.7 + sin(TAU * 60.0 * t) * 0.5) * _env(t, 0.002, 0.35))
	sounds["fall"] = _make(0.4, func(t, i): return _sq(t, 700.0 - t * 1400.0) * 0.25 * _env(t, 0.01, 0.4))
	sounds["clear"] = _make(0.7, func(t, i): return _sq(t, [523.0, 659.0, 784.0, 1047.0][mini(3, int(t / 0.12))]) * 0.25 * _env(fmod(t, 0.12) if t < 0.36 else t - 0.36, 0.002, 0.34 if t >= 0.36 else 0.12))
	sounds["ui"] = _make(0.05, func(t, i): return _sq(t, 880.0) * 0.2 * _env(t, 0.001, 0.05))
	sounds["rumble"] = _make(1.2, func(t, i): return (_noise() * 0.4 + sin(TAU * 38.0 * t) * 0.6) * _env(t, 0.2, 1.2))
	sounds["powerdown"] = _make(1.6, func(t, i): return (_saw(t, 220.0 * pow(0.12, t / 1.6)) * 0.35 + _noise() * 0.1 * (1.0 - t / 1.6)) * _env(t, 0.01, 1.6))
	sounds["clank"] = _make(0.25, func(t, i): return (_sq(t, 160.0) * 0.4 + _noise() * 0.5) * _env(t, 0.001, 0.25))
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	engine = AudioStreamPlayer.new()
	engine.stream = _make_engine()
	engine.volume_db = -14.0
	add_child(engine)
	skid = AudioStreamPlayer.new()
	skid.stream = sounds["skid"]
	skid.volume_db = -6.0
	add_child(skid)

func _noise() -> float:
	return rng.randf_range(-1.0, 1.0)

func _sq(t: float, f: float) -> float:
	return 1.0 if fmod(t * f, 1.0) < 0.5 else -1.0

func _saw(t: float, f: float) -> float:
	return fmod(t * f, 1.0) * 2.0 - 1.0

func _env(t: float, a: float, length: float) -> float:
	if t < a:
		return t / a
	return clampf(1.0 - (t - a) / max(length - a, 0.001), 0.0, 1.0)

func _make(length: float, fn: Callable) -> AudioStreamWAV:
	var n := int(length * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := clampf(float(fn.call(float(i) / RATE, i)), -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w

func _make_engine() -> AudioStreamWAV:
	# One exact cycle-multiple loop of a buzzy two-stroke note at 70 Hz.
	var f := 70.0
	var n := int(RATE / f) * 8
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var ph := fmod(t * f, 1.0)
		var s := (ph * 2.0 - 1.0) * 0.5 + (0.4 if fmod(t * f * 2.0, 1.0) < 0.3 else -0.1)
		data.encode_s16(i * 2, int(clampf(s, -1, 1) * 22000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w

func play(name: String, pitch := 1.0, vol_db := 0.0) -> void:
	if not sounds.has(name):
		return
	if name == "skid":
		skid.pitch_scale = pitch
		skid.play()
		return
	for p in players:
		if not p.playing:
			p.stream = sounds[name]
			p.pitch_scale = pitch
			p.volume_db = vol_db
			p.play()
			return

func set_engine(active: bool, speed_frac: float, airborne: bool) -> void:
	if not active:
		if engine.playing:
			engine.stop()
		return
	if not engine.playing:
		engine.play()
	var target := 0.8 + speed_frac * 1.5 + (0.25 if airborne else 0.0)
	engine.pitch_scale = lerpf(engine.pitch_scale, target, 0.25)
