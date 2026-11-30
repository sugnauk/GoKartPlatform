class_name Solutions
## Recorded input scripts used to verify stages (and for in-game playback).
## Format: [[ticks, "keys"], ...]  keys: W throttle, S brake, L/R steer,
## D drift held, J jump held, l/r half steer.

const PATH := "res://tests/solutions.json"

static func load_all() -> Dictionary:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if typeof(d) == TYPE_DICTIONARY else {}

static func to_input(keys: String) -> Dictionary:
	var steer := 0.0
	if "L" in keys: steer -= 1.0
	if "R" in keys: steer += 1.0
	if "l" in keys: steer -= 0.5
	if "r" in keys: steer += 0.5
	return {"steer": steer, "throttle": 1.0 if "W" in keys else 0.0, "brake": 1.0 if "S" in keys else 0.0,
		"drift": "D" in keys, "jump": "J" in keys}

static func expand(segs: Array) -> Array:
	var out := []
	for s in segs:
		var inp := to_input(str(s[1]))
		for i in int(s[0]):
			out.append(inp)
	return out
