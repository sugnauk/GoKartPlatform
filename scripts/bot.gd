class_name Bot
extends RefCounted
## Closed-loop test driver used to verify stages. It only produces digital
## (keyboard-style) inputs: steer -1/0/1, throttle on/off, drift, jump.
##
## Plan steps (dictionaries, run in order):
##   {"go": [x, y], "r": 10}            drive toward a point until within r (or passed it)
##   {"drift": 1|-1, "to": deg, "hop": true, "queue": 1|-1|0, "steer": 1|0|-1}
##       drift until travel direction reaches `to` (absolute degrees), then
##       optionally hop; while airborne optionally queue the next drift.
##   {"hold": ticks, "keys": "W"}       raw keys for a number of ticks
##   {"keep": deg, "ticks": n}          throttle on, steering to hold a travel direction
##   {"wait_clock": t}                  idle (no input) until hazard clock >= t (sim must be started)
##   {"land": true}                     keep inputs neutral-throttle until grounded

var plan: Array
var i := 0
var sub := 0
var jump_down := false
var queued := 0
var log: Array = []
var trav_u := 0.0      # unwrapped travel angle during a drift step
var trav_prev := 0.0

func _init(p: Array) -> void:
	plan = p

static func _ang(a: float, b: float) -> float:
	return wrapf(a - b, -180.0, 180.0)

func done() -> bool:
	return i >= plan.size()

## Returns the input for this tick given the sim's current state.
func next_input(s: Sim) -> Dictionary:
	var inp := {"steer": 0.0, "throttle": 1.0, "brake": 0.0, "drift": false, "jump": false}
	if s.airborne:
		if queued != 0:
			inp["drift"] = true
			inp["steer"] = float(queued)
		inp["throttle"] = 1.0
		return inp
	while i < plan.size():
		var st: Dictionary = plan[i]
		if st.has("go"):
			var tgt := Vector2(st["go"][0], st["go"][1])
			var to := tgt - s.pos
			var r := float(st.get("r", 10.0))
			var passed := to.dot(s.vel) < 0.0 and to.length() < r * 3.0
			if to.length() < r or passed:
				i += 1
				sub = 0
				continue
			var err := _ang(rad_to_deg(to.angle()), rad_to_deg(s.heading))
			if absf(err) > float(st.get("tol", 3.0)):
				inp["steer"] = signf(err)
			if st.has("speed") and s.speed() > float(st["speed"]):
				inp["throttle"] = 0.0
			return inp
		elif st.has("drift"):
			var dir := int(st["drift"])
			queued = 0
			if s.drifting or sub > 0:
				sub += 1
				# hop steps aim with the nose (that's where the hop goes); turns follow travel
				var trav := rad_to_deg(s.heading if (st.get("hop", true) and T.HOP_ALONG_NOSE) else s.vel.angle())
				trav_u += _ang(trav, trav_prev)
				trav_prev = trav
				var rem := (float(st["to"]) - trav_u) * dir
				if rem <= float(st.get("tol", 2.0)) or sub > 600:
					if st.get("hop", true):
						if jump_down:
							# release for a tick so the next press is fresh
							jump_down = false
							inp["drift"] = true
							inp["steer"] = float(dir)
							return inp
						inp["jump"] = true
						inp["drift"] = true
						inp["steer"] = float(dir)
						jump_down = true
						queued = int(st.get("queue", 0))
						log.append([s.tick, "hop", s.pos, trav])
					i += 1
					sub = 0
					return inp
				inp["drift"] = true
				inp["steer"] = float(dir) * float(st.get("steer", 1.0))
				if st.get("lift", false):
					inp["throttle"] = 0.0
				return inp
			sub = 1
			trav_prev = rad_to_deg(s.heading if (st.get("hop", true) and T.HOP_ALONG_NOSE) else s.vel.angle())
			trav_u = trav_prev
			# keep the unwrapped angle so the remaining turn (in drift direction) is in (-90, 270]
			while (float(st["to"]) - trav_u) * dir > 270.0:
				trav_u += 360.0 * dir
			while (float(st["to"]) - trav_u) * dir <= -90.0:
				trav_u -= 360.0 * dir
			inp["drift"] = true
			inp["steer"] = float(dir)
			return inp
		elif st.has("keep"):
			# drive straight along a travel direction (degrees), steering like a player would
			if sub >= int(st.get("ticks", 30)):
				i += 1
				sub = 0
				continue
			sub += 1
			var err := _ang(float(st["keep"]), rad_to_deg(s.vel.angle() if s.speed() > 20.0 else s.heading))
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
		if inp["drift"]: k += "D"
		if inp["jump"]: k += "J"
		if not out.is_empty() and out[-1][1] == k:
			out[-1][0] += 1
		else:
			out.append([1, k])
	return out
