class_name Sim
extends RefCounted
## Deterministic fixed-step simulation of one attempt on one level.
## Everything happens on the flat road plane; height (z) is kept separate.

const DT := 1.0 / 120.0

enum { READY, RUNNING, CRASHED, FELL, CLEARED }

var level: Dictionary
var roads: Array = []      # {poly, box, style}
var spikes: Array = []     # {poly, box, h, style, src}
var sweepers: Array = []   # {type, pts, cum, total, speed, phase, loop, pos, dir} or arm {c, len, speed, phase, tip}
var boosts: Array = []     # {poly, box}
var cones: Array = []      # {home, pos, hit, z, vz, vel, spin}
var finish_poly := PackedVector2Array()
var finish_box := Rect2()

# Kart state
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var heading := 0.0
var z := 0.0
var airborne := false
var air_ticks := 0
var jump_prev := false
var jump_buffer := 0
var off_road_ticks := 0
var steer_in := 0.0
var turbo := 0.0            # remaining mini-turbo time
var turbo_mult := 1.1       # speed cap multiplier of the current turbo
var air_steer := 0.0        # accumulated airborne steer (rad)
var steer_ramp := 0.0       # 0..1 steering ease-in

# Attempt state
var state := READY
var started := false
var tick := 0
var time := 0.0            # attempt timer
var clock := 0.0           # hazard clock (starts with first driving input)
var score := 0
var cones_hit := 0
var fail_time := 0.0
var events: Array = []     # per-step: [name, data]
var skids: Array = []      # [Vector2 a, Vector2 b] rear-tyre segments
var last_takeoff := {}
var spin := 0.0            # crash spin visual

func _init(lv: Dictionary) -> void:
	level = lv
	_build()
	reset()

func _build() -> void:
	roads.clear()
	for p in level.get("pieces", []):
		var poly := Geom.shape_poly(p)
		if Geom.signed_area(poly) < 0:
			poly.reverse()
		roads.append({"poly": poly, "box": Geom.aabb(poly), "style": str(p.get("style", "road")), "src": p,
			"crumble": float(p.get("crumble", 0.0)), "touch": -1.0, "gone": false})
	spikes.clear()
	for s in level.get("spikes", []):
		var poly := Geom.shape_poly(s)
		var style := str(s.get("style", "spikes"))
		var h := float(s.get("h_z", T.KERB_H if style == "kerb" else T.SPIKE_H))
		spikes.append({"poly": poly, "box": Geom.aabb(poly), "h": h, "style": style, "src": s})
	boosts.clear()
	for b in level.get("boosts", []):
		var bp := Geom.shape_poly(b)
		boosts.append({"poly": bp, "box": Geom.aabb(bp), "src": b})
	sweepers.clear()
	for sw in level.get("sweepers", []):
		if str(sw.get("type", "path")) == "arm":
			sweepers.append({"type": "arm", "c": Geom.v(sw), "len": float(sw.get("len", 40.0)),
				"speed": deg_to_rad(float(sw.get("speed", 90.0))), "phase": float(sw.get("phase", 0.0)),
				"pos": Geom.v(sw), "dir": Vector2.RIGHT, "tip": Geom.v(sw)})
			continue
		var pts := PackedVector2Array()
		for q in sw["path"]:
			pts.append(Vector2(float(q[0]), float(q[1])))
		var loop := bool(sw.get("loop", false))
		if loop:
			pts.append(pts[0])
		var cum := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
		var length: float = max(cum[cum.size() - 1], 0.001)
		sweepers.append({"type": "path", "pts": pts, "cum": cum, "len": length, "total": length if loop else length * 2.0,
			"speed": float(sw.get("speed", 60.0)), "phase": float(sw.get("phase", 0.0)), "loop": loop,
			"pos": pts[0], "dir": Vector2.RIGHT})
	finish_poly = Geom.shape_poly(level["finish"])
	finish_box = Geom.aabb(finish_poly)

## Restores every piece of attempt state from the immutable level data.
func reset() -> void:
	var st: Dictionary = level["start"]
	pos = Vector2(float(st["x"]), float(st["y"]))
	heading = deg_to_rad(float(st.get("angle", 0.0)))
	vel = Vector2.ZERO
	z = 0.0
	airborne = false
	air_ticks = 0
	turbo = 0.0
	turbo_mult = T.BOOST_MULT
	air_steer = 0.0
	steer_ramp = 0.0
	jump_prev = true   # a held Jump from before the reset never counts as a press
	jump_buffer = 0
	off_road_ticks = 0
	steer_in = 0.0
	state = READY
	started = false
	tick = 0
	time = 0.0
	clock = 0.0
	score = 0
	cones_hit = 0
	fail_time = 0.0
	spin = 0.0
	events.clear()
	skids.clear()
	last_takeoff = {}
	for rd in roads:
		rd["touch"] = -1.0
		rd["gone"] = false
	cones.clear()
	for q in level.get("cones", []):
		var p := Vector2(float(q[0]), float(q[1]))
		cones.append({"home": p, "pos": p, "hit": false, "z": 0.0, "vz": 0.0, "vel": Vector2.ZERO, "spin": 0.0})
	_update_sweepers()

func is_over() -> bool:
	return state == CRASHED or state == FELL or state == CLEARED

func forward() -> Vector2:
	return Vector2.from_angle(heading)

# ---------------------------------------------------------------------------
## inp: {steer:-1..1, throttle:0..1, brake:0..1, jump:bool (held)}
func step(inp: Dictionary) -> void:
	events.clear()
	var steer: float = clampf(float(inp.get("steer", 0.0)), -1.0, 1.0)
	var throttle: float = clampf(float(inp.get("throttle", 0.0)), 0.0, 1.0)
	var brake: float = clampf(float(inp.get("brake", 0.0)), 0.0, 1.0)
	var jump: bool = inp.get("jump", false)
	steer_in = steer
	_animate_cones()
	if jump and not jump_prev:
		jump_buffer = T.JUMP_BUFFER_TICKS + 1
	jump_prev = jump
	if state == CRASHED or state == FELL:
		fail_time += DT
		if state == FELL:
			z -= (40.0 + fail_time * 500.0) * DT
			pos += vel * DT * 0.6
		else:
			spin += 14.0 * DT
		return
	if state == CLEARED:
		var s := vel.length()
		vel = vel.normalized() * max(0.0, s - 2400.0 * DT)  # brake to a stop on the finish
		pos += vel * DT
		return
	if not started:
		if throttle > 0.05 or brake > 0.05 or absf(steer) > T.STEER_DEADZONE or jump_buffer > 0:
			started = true
			state = RUNNING
		else:
			if jump_buffer > 0:
				jump_buffer -= 1
			return
	tick += 1
	time += DT
	clock += DT
	turbo = max(0.0, turbo - DT)
	_update_sweepers()
	_update_crumble()
	if airborne:
		_air_step(steer, brake)
	else:
		_ground_step(steer, throttle, brake)
	if jump_buffer > 0:
		jump_buffer -= 1

func _ground_step(steer: float, throttle: float, brake: float) -> void:
	# 1. Jump: a fresh (or buffered) press hops straight ahead, from road or within coyote grace.
	if jump_buffer > 0:
		_launch()
		_air_step(steer, brake)
		return
	if off_road_ticks > 0:
		# Coyote grace: the kart has just driven off the edge; only a hop saves it now.
		off_road_ticks += 1
		if off_road_ticks > T.COYOTE_TICKS:
			_fall()
			return
	# 2. Steering: full grip, no slide. It eases in (so a tap is a fine adjustment)
	#    and turns tighter at low speed, wider at top speed.
	if absf(steer) > T.STEER_DEADZONE:
		steer_ramp = min(1.0, steer_ramp + DT / max(T.STEER_RAMP, 0.001))
	else:
		steer_ramp = max(0.0, steer_ramp - 2.0 * DT / max(T.STEER_RAMP, 0.001))
	var fspeed := vel.dot(forward())
	var a := absf(fspeed)
	var rate := lerpf(T.STEER_RATE_SLOW, T.STEER_RATE_FAST, clampf(a / T.MAX_SPEED, 0.0, 1.0))
	var turn := steer * steer_ramp * rate * clampf(a / T.STEER_FULL_SPEED, 0.0, 1.0) * DT
	if fspeed < 0.0:
		turn = -turn
	heading += turn
	if absf(steer) <= T.STEER_DEADZONE and T.ALIGN_DEG > 0.0 and a > 1.0:
		# straight-line assist: a heading within a few degrees of a 45-degree line settles onto it
		var q := PI / 4.0
		var off := heading - roundf(heading / q) * q
		if absf(off) < deg_to_rad(T.ALIGN_DEG):
			heading -= off * (1.0 - exp(-T.ALIGN_RATE * DT))
	# 3. Speed
	if brake > 0.0:
		if fspeed > 0.0:
			fspeed = max(0.0, fspeed - T.BRAKE * brake * DT)
		else:
			fspeed = max(-T.REVERSE_MAX, fspeed - T.REVERSE_ACCEL * brake * DT)
	elif throttle > 0.0:
		var cap := T.MAX_SPEED * (turbo_mult if turbo > 0.0 else 1.0)
		var acc := T.ACCEL * throttle * (1.0 - T.ACCEL_TAPER * clampf(fspeed / T.MAX_SPEED, 0.0, 1.0))
		fspeed = min(cap, fspeed + acc * DT) if fspeed < cap else max(cap, fspeed * exp(-T.OVERSPEED_DRAG * DT))
	else:
		fspeed *= exp(-T.COAST_DRAG * DT)
		if absf(fspeed) < 2.0:
			fspeed = 0.0
	vel = forward() * fspeed
	if brake > 0.0 and fspeed > 60.0:
		_add_skids()
	_move()

func _launch() -> void:
	jump_buffer = 0
	airborne = true
	air_ticks = 0
	air_steer = 0.0
	# what you see is where you go: straight along the nose, keeping speed
	vel = forward() * max(0.0, vel.dot(forward()))
	off_road_ticks = 0
	last_takeoff = {"pos": pos, "vel": vel, "tick": tick}
	events.append(["hop", 0])

## In the air: a little steering and an air brake, for fine landings.
func _air_step(steer: float, brake: float) -> void:
	var n := int(round(T.HOP_TIME / DT))
	air_ticks += 1
	if absf(steer) > T.STEER_DEADZONE and T.AIR_STEER_DEG > 0.0:
		var lim := deg_to_rad(T.AIR_STEER_DEG)
		var nd := clampf(air_steer + signf(steer) * lim * 3.0 / n, -lim, lim) - air_steer
		air_steer += nd
		vel = vel.rotated(nd)
		heading += nd
	if brake > 0.0:
		var spd := vel.length()
		vel = vel.normalized() * max(spd * T.AIR_BRAKE_MIN, spd - T.AIR_BRAKE * brake * DT) if spd > 0.0 else vel
	var u := float(air_ticks) / n
	z = 4.0 * T.HOP_HEIGHT * u * (1.0 - u)
	if air_ticks >= n:
		z = 0.0
	_move()
	if state != RUNNING:
		return
	if air_ticks >= n:
		_land()

func _land() -> void:
	airborne = false
	z = 0.0
	if not _supported() and not _land_assist():
		_fall()
		return
	events.append(["land", 0])
	if near_edge():
		events.append(["edge_land", pos])
	_check_finish()

func _touch_ground() -> void:
	for rd in roads:
		if rd["crumble"] > 0.0 and rd["touch"] < 0.0 and Geom.point_hits(pos, rd["poly"], rd["box"], 0.0):
			rd["touch"] = clock
			events.append(["crumble_start", rd["box"].get_center()])
	for b in boosts:
		if turbo < T.BOOST_TIME * 0.5 and Geom.point_hits(pos, b["poly"], b["box"], 0.0):
			_start_turbo(T.BOOST_MULT, T.BOOST_TIME)

func _update_crumble() -> void:
	for rd in roads:
		if rd["crumble"] > 0.0 and rd["touch"] >= 0.0 and not rd["gone"] and clock - rd["touch"] >= rd["crumble"]:
			rd["gone"] = true
			events.append(["crumble", rd["box"].get_center()])

## A landing just off the edge is nudged onto the nearest road instead of falling.
func _land_assist() -> bool:
	if T.LAND_ASSIST <= 0.0:
		return false
	var best := INF
	var best_p := pos
	for rd in roads:
		if rd["gone"] or not rd["box"].grow(T.LAND_ASSIST + 8.0).has_point(pos):
			continue
		var poly: PackedVector2Array = rd["poly"]
		for k in poly.size():
			var c := Geometry2D.get_closest_point_to_segment(pos, poly[k], poly[(k + 1) % poly.size()])
			var dd := pos.distance_to(c)
			if dd < best:
				best = dd
				best_p = c
	if best > T.LAND_ASSIST:
		return false
	var dir := (best_p - pos).normalized() if best > 0.01 else Vector2.ZERO
	for inset in [3.0, 5.0, 7.0]:
		var cand: Vector2 = best_p + dir * inset
		if supported_at(cand, heading):
			pos = cand
			events.append(["assist", pos])
			return true
	return false

func _start_turbo(mult: float, time: float) -> void:
	turbo_mult = mult
	turbo = time
	vel = vel.normalized() * max(vel.length(), T.MAX_SPEED * turbo_mult)
	events.append(["turbo", 0])

func _move() -> void:
	var disp := vel * DT
	var n := maxi(1, ceili(disp.length() / T.SUBSTEP_DIST))
	var stepv := disp / n
	for i in n:
		pos += stepv
		_resolve_walls()
		if _hazard_hit():
			_crash()
			return
		_collect_cones()
		if not airborne:
			if off_road_ticks == 0 and not _supported():
				if T.COYOTE_TICKS > 0:
					off_road_ticks = 1
				else:
					_fall()
					return
			if _check_finish():
				return
			_touch_ground()

# --- Checks ---------------------------------------------------------------
func footprint() -> Array:
	return footprint_at(pos, heading)

func footprint_at(p: Vector2, h: float) -> Array:
	var fw := Vector2.from_angle(h)
	var f := fw * T.KART_HALF_LEN
	var r := fw.orthogonal() * T.KART_HALF_WID
	return [p + f + r, p + f - r, p - f - r, p - f + r]

func on_road(pt: Vector2, tol: float) -> bool:
	for rd in roads:
		if rd["gone"]:
			continue
		if Geom.point_hits(pt, rd["poly"], rd["box"], tol):
			return true
	return false

func _supported() -> bool:
	return supported_at(pos, heading)

func supported_at(p0: Vector2, h: float) -> bool:
	if not on_road(p0, T.EDGE_TOLERANCE):
		return false
	var c := 0
	for p in footprint_at(p0, h):
		if on_road(p, T.EDGE_TOLERANCE):
			c += 1
	return c >= 3

## Landing within a few units of an edge (some footprint corner off the strict road).
func near_edge() -> bool:
	for p in footprint():
		if not on_road(p, 0.0):
			return true
	return false

## Where a hop taken now (or the current hop) will go: [Vector3(x, y, z)...], landing, ok.
func predict_hop() -> Dictionary:
	var n := int(round(T.HOP_TIME / DT))
	var k := air_ticks if airborne else 0
	var p := pos
	var v := vel
	if not airborne:
		v = forward() * max(0.0, vel.dot(forward()))
	var pts := []
	while k < n:
		k += 1
		p += v * DT
		var u := float(k) / n
		pts.append(Vector3(p.x, p.y, 4.0 * T.HOP_HEIGHT * u * (1.0 - u)))
	var ok := supported_at(p, v.angle())
	if ok:
		for sp in spikes:
			if sp["style"] != "kerb" and Geom.point_hits(p, sp["poly"], sp["box"], T.KART_HIT_R):
				ok = false
				break
	return {"pts": pts, "land": p, "ok": ok, "heading": v.angle()}

func supported_now() -> bool:
	return _supported()

func _hit_points() -> Array:
	var f := forward() * (T.KART_HALF_LEN - T.KART_HIT_R)
	return [pos + f, pos, pos - f]

func _hazard_hit() -> bool:
	for s in spikes:
		if z >= s["h"] or s["style"] == "kerb":
			continue
		for p in _hit_points():
			if Geom.point_hits(p, s["poly"], s["box"], T.KART_HIT_R):
				return true
	if z < T.SWEEPER_H:
		for sw in sweepers:
			if sw["type"] == "arm":
				for p in _hit_points():
					var c := Geometry2D.get_closest_point_to_segment(p, sw["c"], sw["tip"])
					if p.distance_to(c) < T.ARM_HALF_WID + T.KART_HIT_R:
						return true
				continue
			for p in _hit_points():
				if p.distance_to(sw["pos"]) < T.SWEEPER_R + T.KART_HIT_R:
					return true
	return false

## Kerbs are low solid walls: grounded or low karts bump off them.
func _resolve_walls() -> void:
	for s in spikes:
		if s["style"] != "kerb" or z >= s["h"]:
			continue
		var src: Dictionary = s["src"]
		if str(src.get("type", "rect")) != "rect":
			continue
		var c := Geom.v(src)
		var ang := deg_to_rad(float(src.get("angle", 0.0)))
		var hx := float(src.get("w", 10.0)) * 0.5 + T.KART_HIT_R
		var hy := float(src.get("h", 10.0)) * 0.5 + T.KART_HIT_R
		for p in _hit_points():
			var l: Vector2 = (p - c).rotated(-ang)
			if absf(l.x) >= hx or absf(l.y) >= hy:
				continue
			var nrm: Vector2
			var depth: float
			if hx - absf(l.x) < hy - absf(l.y):
				nrm = Vector2(signf(l.x) if l.x != 0.0 else 1.0, 0)
				depth = hx - absf(l.x)
			else:
				nrm = Vector2(0, signf(l.y) if l.y != 0.0 else 1.0)
				depth = hy - absf(l.y)
			nrm = nrm.rotated(ang)
			pos += nrm * depth
			var into := vel.dot(nrm)
			if into < 0.0:
				vel -= nrm * into * 1.25
				if into < -40.0:
					events.append(["bump", pos])

func _collect_cones() -> void:
	if z >= T.CONE_H:
		return
	for c in cones:
		if c["hit"]:
			continue
		if pos.distance_to(c["home"]) < T.CONE_REACH + T.CONE_R:
			c["hit"] = true
			var away: Vector2 = (c["home"] - pos).normalized()
			c["vel"] = vel * 0.7 + away * 60.0
			c["vz"] = 70.0
			score += 100
			cones_hit += 1
			events.append(["cone", c["home"]])

func _check_finish() -> bool:
	if airborne:
		return false
	if Geom.point_hits(pos, finish_poly, finish_box, 0.0):
		state = CLEARED
		events.append(["clear", 0])
		return true
	return false

func _crash() -> void:
	state = CRASHED
	fail_time = 0.0
	events.append(["crash", pos])

func _fall() -> void:
	state = FELL
	fail_time = 0.0
	airborne = false
	events.append(["fall", pos])

# --- Hazards / visuals ---------------------------------------------------
func _update_sweepers() -> void:
	for sw in sweepers:
		if sw["type"] == "arm":
			var a: float = sw["phase"] * TAU + sw["speed"] * clock
			sw["dir"] = Vector2.from_angle(a)
			sw["tip"] = sw["c"] + sw["dir"] * sw["len"]
			sw["pos"] = sw["c"]
			continue
		var d: float = fmod(sw["phase"] * sw["total"] + sw["speed"] * clock, sw["total"])
		var back := false
		if not sw["loop"] and d > sw["len"]:
			d = sw["total"] - d
			back = true
		var pts: PackedVector2Array = sw["pts"]
		var cum: PackedFloat32Array = sw["cum"]
		var i := 1
		while i < pts.size() - 1 and cum[i] < d:
			i += 1
		var seg: float = max(cum[i] - cum[i - 1], 0.001)
		var t := clampf((d - cum[i - 1]) / seg, 0.0, 1.0)
		sw["pos"] = pts[i - 1].lerp(pts[i], t)
		var dir := (pts[i] - pts[i - 1]).normalized()
		sw["dir"] = -dir if back else dir

func _animate_cones() -> void:
	for c in cones:
		if c["hit"]:
			c["pos"] += c["vel"] * DT
			c["vel"] *= exp(-2.0 * DT)
			c["vz"] -= 400.0 * DT
			c["z"] = c["z"] + c["vz"] * DT
			c["spin"] += 15.0 * DT
			if c["z"] < -60.0:
				c["z"] = -60.0

func _add_skids() -> void:
	var f := forward()
	var r := f.orthogonal() * (T.KART_HALF_WID + 0.5)
	var rear := pos - f * (T.KART_HALF_LEN - 1.5)
	var prev := vel * DT
	skids.append([rear + r - prev, rear + r])
	skids.append([rear - r - prev, rear - r])
	if skids.size() > 1400:
		skids = skids.slice(skids.size() - 1200)

func speed() -> float:
	return vel.length()

## Visual helper: is the cone on the board (not yet hit)?
func cones_total() -> int:
	return cones.size()
