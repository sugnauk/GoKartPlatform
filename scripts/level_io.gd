class_name LevelIO
## Loading, saving and share codes for levels. Built-in stages and editor
## levels use the same JSON format and the same loader.

const CODE_PREFIX := "DJK1:"
const USER_DIR := "user://levels"
const BUILTIN := [
	"res://levels/01_last_lap.json",
	"res://levels/02_broken_bend.json",
	"res://levels/03_switchback.json",
	"res://levels/04_half_donut.json",
	"res://levels/05_road_crew.json",
	"res://levels/06_emergency_stop.json",
]
const PLANE_W := 1200.0   # world limits (the chase camera follows the kart)
const PLANE_H := 1200.0
const MAX_ITEMS := 120
const MEDALS := ["", "BRONZE", "SILVER", "GOLD"]
const MEDAL_COLORS := [Color.WHITE, Color("#d08a4e"), Color("#cfd6e0"), Color("#ffd166")]
const BONUS_STAGE := "res://levels/07_detour.json"

## 3 gold, 2 silver, 1 bronze, 0 none (targets are [gold, silver, bronze] seconds).
static func medal(level: Dictionary, time: float) -> int:
	var t: Array = level.get("targets", [])
	if t.size() != 3 or time == INF:
		return 0
	if time <= float(t[0]): return 3
	if time <= float(t[1]): return 2
	if time <= float(t[2]): return 1
	return 0

static func blank() -> Dictionary:
	return {
		"version": 1, "name": "New Level", "id": "",
		"start": {"x": 80.0, "y": 300.0, "angle": 0.0},
		"pieces": [{"type": "rect", "x": 150.0, "y": 300.0, "w": 200.0, "h": 40.0, "angle": 0.0}],
		"spikes": [], "sweepers": [], "cones": [], "prompts": [], "boosts": [],
		"finish": {"x": 230.0, "y": 300.0, "w": 30.0, "h": 40.0, "angle": 0.0, "style": "flag"},
	}

static func load_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	var res := parse_any(txt)
	if res.has("level"):
		var lv: Dictionary = res["level"]
		if str(lv.get("id", "")) == "":
			lv["id"] = path.get_file().get_basename()
		return lv
	push_warning("Bad level %s: %s" % [path, res.get("error", "?")])
	return {}

static func load_builtin(i: int) -> Dictionary:
	return load_file(BUILTIN[i])

static func to_json(level: Dictionary) -> String:
	return JSON.stringify(level, "  ", false)

static func to_code(level: Dictionary) -> String:
	var raw := JSON.stringify(level).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_GZIP)
	return CODE_PREFIX + Marshalls.raw_to_base64(packed)

## Accepts a share code (DJK1:...) or plain JSON. Returns {"level":...} or {"error":...}.
static func parse_any(text: String) -> Dictionary:
	var t := text.strip_edges()
	var json_text := t
	if t.begins_with(CODE_PREFIX):
		var b64 := t.substr(CODE_PREFIX.length()).replace("\n", "").replace(" ", "")
		var packed := Marshalls.base64_to_raw(b64)
		if packed.is_empty():
			return {"error": "Code is not valid base64."}
		var raw := packed.decompress_dynamic(1 << 20, FileAccess.COMPRESSION_GZIP)
		if raw.is_empty():
			return {"error": "Code could not be decompressed (incomplete copy?)."}
		json_text = raw.get_string_from_utf8()
	elif not t.begins_with("{"):
		return {"error": "Paste a level code starting with %s or level JSON." % CODE_PREFIX}
	var data = JSON.parse_string(json_text)
	if typeof(data) != TYPE_DICTIONARY:
		return {"error": "Level data is not a JSON object."}
	return validate(data)

static func _num(d: Dictionary, k: String, lo: float, hi: float, dflt: float) -> float:
	var x = d.get(k, dflt)
	if typeof(x) != TYPE_FLOAT and typeof(x) != TYPE_INT:
		x = dflt
	return clampf(float(x), lo, hi)

static func _shape(d: Dictionary) -> Dictionary:
	var out := {}
	var ty := str(d.get("type", "rect"))
	if not ty in ["rect", "disc", "L", "poly"]:
		ty = "rect"
	out["type"] = ty
	out["x"] = _num(d, "x", -100, 1300, 100)
	out["y"] = _num(d, "y", -100, 1300, 100)
	match ty:
		"rect":
			out["w"] = _num(d, "w", 1, 800, 60)
			out["h"] = _num(d, "h", 1, 800, 30)
			out["angle"] = _num(d, "angle", -720, 720, 0)
		"disc":
			out["r"] = _num(d, "r", 1, 300, 40)
		"L":
			out["a"] = _num(d, "a", 4, 800, 120)
			out["b"] = _num(d, "b", 4, 800, 120)
			out["t"] = _num(d, "t", 4, 400, 40)
			out["angle"] = _num(d, "angle", -720, 720, 0)
			out["flip"] = bool(d.get("flip", false))
		"poly":
			var pts := []
			for q in d.get("points", []):
				if typeof(q) == TYPE_ARRAY and q.size() >= 2:
					pts.append([clampf(float(q[0]), -100, 1300), clampf(float(q[1]), -100, 1300)])
			if pts.size() < 3:
				return {}
			out["points"] = pts.slice(0, 64)
	if d.has("style"):
		out["style"] = str(d["style"]).substr(0, 16)
	if d.has("crumble") and float(d["crumble"]) > 0.0:
		out["crumble"] = _num(d, "crumble", 0.05, 10.0, 0.5)
	return out

static func validate(src: Dictionary) -> Dictionary:
	var lv := {"version": 1}
	lv["name"] = str(src.get("name", "Untitled")).substr(0, 40)
	lv["id"] = str(src.get("id", "")).substr(0, 40)
	if not src.has("start") or typeof(src["start"]) != TYPE_DICTIONARY:
		return {"error": "Level needs a start position."}
	if not src.has("finish") or typeof(src["finish"]) != TYPE_DICTIONARY:
		return {"error": "Level needs a finish."}
	var st: Dictionary = src["start"]
	lv["start"] = {"x": _num(st, "x", 0, PLANE_W, 50), "y": _num(st, "y", 0, PLANE_H, 50), "angle": _num(st, "angle", -720, 720, 0)}
	var fin := _shape(src["finish"])
	if fin.is_empty():
		return {"error": "Finish shape is invalid."}
	fin["style"] = str(src["finish"].get("style", "flag")).substr(0, 16)
	lv["finish"] = fin
	for key in ["pieces", "spikes"]:
		var arr := []
		for d in src.get(key, []):
			if typeof(d) == TYPE_DICTIONARY and arr.size() < MAX_ITEMS:
				var s := _shape(d)
				if not s.is_empty():
					if d.has("h_z"):
						s["h_z"] = _num(d, "h_z", 1, 40, T.SPIKE_H)
					arr.append(s)
		lv[key] = arr
	if lv["pieces"].is_empty():
		return {"error": "Level has no road pieces."}
	var sws := []
	for d in src.get("sweepers", []):
		if typeof(d) != TYPE_DICTIONARY or sws.size() >= 16:
			continue
		if str(d.get("type", "path")) == "arm":
			sws.append({"type": "arm", "x": _num(d, "x", -100, 1300, 100), "y": _num(d, "y", -100, 1300, 100),
				"len": _num(d, "len", 8, 200, 40), "speed": _num(d, "speed", -720, 720, 90), "phase": _num(d, "phase", 0, 1, 0)})
			continue
		var pts := []
		for q in d.get("path", []):
			if typeof(q) == TYPE_ARRAY and q.size() >= 2:
				pts.append([clampf(float(q[0]), -100, 1300), clampf(float(q[1]), -100, 1300)])
		if pts.size() < 2:
			continue
		sws.append({"path": pts.slice(0, 16), "speed": _num(d, "speed", 5, 400, 60),
			"phase": _num(d, "phase", 0, 1, 0), "loop": bool(d.get("loop", false))})
	lv["sweepers"] = sws
	var boosts := []
	for d in src.get("boosts", []):
		if typeof(d) == TYPE_DICTIONARY and boosts.size() < 24:
			var b := _shape(d)
			if not b.is_empty():
				boosts.append(b)
	lv["boosts"] = boosts
	var cones := []
	for q in src.get("cones", []):
		if typeof(q) == TYPE_ARRAY and q.size() >= 2 and cones.size() < 60:
			cones.append([clampf(float(q[0]), -100, 1300), clampf(float(q[1]), -100, 1300)])
	lv["cones"] = cones
	var prompts := []
	for d in src.get("prompts", []):
		if typeof(d) == TYPE_DICTIONARY and prompts.size() < 12:
			prompts.append({"x": _num(d, "x", -100, 1300, 0), "y": _num(d, "y", -100, 1300, 0),
				"r": _num(d, "r", 5, 400, 60), "text": str(d.get("text", "")).substr(0, 80)})
	lv["prompts"] = prompts
	if typeof(src.get("targets")) == TYPE_ARRAY and src["targets"].size() == 3:
		var tg := []
		for x in src["targets"]:
			tg.append(clampf(float(x), 0.1, 600.0))
		tg.sort()
		lv["targets"] = tg
	if src.has("theme"):
		lv["theme"] = str(src["theme"]).substr(0, 16)
	if typeof(src.get("decor_at")) == TYPE_ARRAY and src["decor_at"].size() == 2:
		lv["decor_at"] = [clampf(float(src["decor_at"][0]), -300, 1500), clampf(float(src["decor_at"][1]), -300, 1500)]
	if src.has("decor"):
		lv["decor"] = str(src["decor"]).substr(0, 16)
	return {"level": lv}

static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif not out.ends_with("_"):
			out += "_"
	out = out.strip_edges().trim_suffix("_").trim_prefix("_")
	return out if out != "" else "level"

static func save_user(level: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(USER_DIR)
	var path := "%s/%s.json" % [USER_DIR, slug(str(level.get("name", "level")))]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(to_json(level))
	return path

## Shared levels added to the game itself (drop .json files in res://levels/bonus).
static func list_bonus() -> Array:
	var out := []
	var d := DirAccess.open("res://levels/bonus")
	if d == null:
		return out
	for fn in d.get_files():
		if fn.ends_with(".json"):
			out.append("res://levels/bonus/" + fn)
	out.sort()
	return out

static func list_user() -> Array:
	var out := []
	var d := DirAccess.open(USER_DIR)
	if d == null:
		return out
	for fn in d.get_files():
		if fn.ends_with(".json"):
			out.append(USER_DIR + "/" + fn)
	out.sort()
	return out

static func key_for(level: Dictionary) -> String:
	var id := str(level.get("id", ""))
	if id.begins_with("0") and id.length() > 2:
		return id
	var copy := level.duplicate(true)
	copy.erase("name")
	copy.erase("id")
	return "custom_" + JSON.stringify(copy).md5_text().substr(0, 12)
