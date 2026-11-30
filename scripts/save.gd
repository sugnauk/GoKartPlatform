extends Node
## Local personal bests. Only successful clears are recorded.

var PATH := "user://progress.cfg"
var cfg := ConfigFile.new()

func _ready() -> void:
	cfg.load(PATH)

func get_best(key: String) -> Dictionary:
	if not cfg.has_section(key):
		return {}
	return {
		"time": cfg.get_value(key, "best_time", INF),
		"score": cfg.get_value(key, "best_score", -1),
		"score_time": cfg.get_value(key, "best_score_time", INF),
		"cones": cfg.get_value(key, "best_cones", 0),
		"cones_total": cfg.get_value(key, "cones_total", 0),
	}

func is_cleared(key: String) -> bool:
	return cfg.has_section(key)

## Records a clear. Returns {"new_time":bool, "new_score":bool}.
func record_clear(key: String, time: float, score: int, cones: int, cones_total: int) -> Dictionary:
	var b := get_best(key)
	var res := {"new_time": false, "new_score": false, "first": b.is_empty()}
	if b.is_empty() or time < float(b["time"]):
		cfg.set_value(key, "best_time", time)
		res["new_time"] = true
	if b.is_empty() or score > int(b["score"]) or (score == int(b["score"]) and time < float(b["score_time"])):
		cfg.set_value(key, "best_score", score)
		cfg.set_value(key, "best_score_time", time)
		cfg.set_value(key, "best_cones", cones)
		res["new_score"] = not b.is_empty() and score > int(b["score"])
	cfg.set_value(key, "cones_total", cones_total)
	cfg.save(PATH)
	return res

func get_flag(name: String, dflt = false):
	return cfg.get_value("_flags", name, dflt)

func set_flag(name: String, value) -> void:
	cfg.set_value("_flags", name, value)
	cfg.save(PATH)

func wipe() -> void:
	cfg = ConfigFile.new()
	cfg.save(PATH)
