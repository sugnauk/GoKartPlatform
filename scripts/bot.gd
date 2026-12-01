class_name Bot
extends RefCounted
## Closed-loop test driver used to verify stages. It only produces digital
## (keyboard-style) inputs: steer -1/0/1, throttle on/off, brake, jump.
##
## Plan steps (dictionaries, run in order):
##   {"go": [x, y], "r": 10, "speed": v}   drive toward a point until within r (or past it);
##       optional "speed" caps speed (lift off, brake if well over).
##   {"go": [x, y], "hop": true}           drive toward a point and hop when it's reached.
##       "off": ticks shifts the hop later (+) or earlier (-) for robustness sweeps.
##       "air_brake": n brakes for n ticks in the air, "air_steer": -1|1 steers in the air.
##   {"slow": v}                           brake until speed <= v
##   {"face": deg, "speed": v}             steer until facing a heading
##   {"hold": ticks, "keys": "W"}          raw keys for a number of ticks
##   {"keep": deg, "ticks": n}             throttle on, steering to hold a heading
##   {"wait_clock": t}                     idle (no input) until hazard clock >= t (sim must be started)

var plan: Array
var i := 0
var sub := 0
var jump_down := false
var air := {}             # airborne actions of the last hop
var log: Array = []

func _init(p: Array) -> void:
	plan = p

static func _ang(a: float, b: float) -> float:
	return wrapf(a - b, -180.0, 180.0)

func done() -> bool:
	return i >= plan.size()

## Returns the input for this tick given the sim's current state.
func next_input(s: Sim) -> Dictionary:
	var inp := {"steer": 0.0, "throttle": 1.0, "brake": 0.0, "jump": false}
	if s.airborne:
		sub += 1
		if sub <= int(air.get("air_brake", 0)):
			inp["brake"] = 1.0
			inp["throttle"] = 0.0
		if sub <= int(air.get("air_steer_ticks", 40)):
			inp["steer"] = float(air.get("air_steer", 0))
		return inp
	jump_down = false
	while i < plan.size():
		var st: Dictionary = plan[i]
		if st.has("go"):
			var tgt := Vector2(st["go"][0], st["go"][1])
			var to := tgt - s.pos
			var r := float(st.get("r", 10.0))
			var line_dir := s.forward()
			if st.has("dir"):
				# a hop along a set line: aim at a point beyond the hop point, on that line
				line_dir = Vector2.from_angle(deg_to_rad(float(st["dir"])))
				to = tgt + line_dir * 60.0 - s.pos
			if st.get("hop", false):
				# hop when the point is reached along the direction of travel (shifted by "off" ticks)
				var rem := (tgt - s.pos).dot(line_dir)
				var lead := -float(st.get("off", 0)) * s.speed() * Sim.DT
				var aimed := absf(_ang(rad_to_deg(line_dir.angle()), rad_to_deg(s.heading))) < float(st.get("aim", 12.0))
				if (rem <= lead and aimed) or rem < -60.0:
					inp["jump"] = true
					jump_down = true
					air = st
					sub = 0
					log.append([s.tick, "hop", s.pos, rad_to_deg(s.heading)])
					i += 1
					return inp
			else:
				var passed := to.dot(s.vel) < 0.0 and to.length() < r * 3.0
				if to.length() < r or passed:
					i += 1
					sub = 0
					continue
			if to.length() > minf(14.0, r * 1.5):
				var err := _ang(rad_to_deg(to.angle()), rad_to_deg(s.heading))
				if absf(err) > float(st.get("tol", 2.0)):
					inp["steer"] = signf(err)
			if st.has("speed"):
				var cap := float(st["speed"])
				if s.speed() > cap:
					inp["throttle"] = 0.0
				if s.speed() > cap + 12.0:
					inp["brake"] = 1.0
			return inp
		elif st.has("face"):
			# turn to face a heading (degrees), holding speed at or under "speed"
			var e := _ang(float(st["face"]), rad_to_deg(s.heading))
			if absf(e) < 4.0:
				i += 1
				continue
			inp["steer"] = signf(e)
			if s.speed() > float(st.get("speed", 999)):
				inp["throttle"] = 0.0
			return inp
		elif st.has("slow"):
			# brake (straight on) until at or under this speed
			if s.speed() <= float(st["slow"]):
				i += 1
				continue
			inp["throttle"] = 0.0
			inp["brake"] = 1.0
			return inp
		elif st.has("keep"):
			if sub >= int(st.get("ticks", 30)):
				i += 1
				sub = 0
				continue
			sub += 1
			var err := _ang(float(st["keep"]), rad_to_deg(s.heading))
			if absf(err) > 1.5:
				inp["steer"] = signf(err)
			return inp
		elif st.has("hold"):
			if sub >= int(st["hold"]):
				i += 1
				sub = 0
				continue
			sub += 1
			return Solutions.to_input(str(st.get("keys", "W")))
		elif st.has("wait_clock"):
			if s.started and s.clock >= float(st["wait_clock"]):
				i += 1
				continue
			inp["throttle"] = 0.0 if s.started else 1.0
			inp["brake"] = 1.0 if s.started and s.speed() > 5.0 else 0.0
			return inp
		else:
			i += 1
	return inp

## Runs a plan to completion. Returns {"state", "time", "score", "inputs":[...], "log"}.
static func run(level: Dictionary, p: Array, max_ticks := 6000) -> Dictionary:
	var s := Sim.new(level)
	var b := Bot.new(p)
	var inputs := []
	var n := 0
	while n < max_ticks:
		var inp := b.next_input(s)
		inputs.append(inp)
		s.step(inp)
		n += 1
		if s.is_over():
			break
	return {"state": s.state, "time": s.time, "score": s.score, "cones": s.cones_hit, "total": s.cones_total(),
		"inputs": inputs, "log": b.log, "pos": s.pos, "tick": s.tick, "sim": s}

## Compresses per-tick inputs to [[ticks, "keys"], ...].
static func compress(inputs: Array) -> Array:
	var out := []
	for inp in inputs:
		var k := ""
		if inp["throttle"] > 0.5: k += "W"
		if inp["brake"] > 0.5: k += "S"
		if inp["steer"] < -0.5: k += "L"
		if inp["steer"] > 0.5: k += "R"
		if inp["jump"]: k += "J"
		if not out.is_empty() and out[-1][1] == k:
			out[-1][0] += 1
		else:
			out.append([1, k])
	return out
