extends SceneTree
## Headless verification of the handling, hazards, scoring, retries,
## determinism, level codes and all six stage solutions.
## Run: godot --headless --path . -s tests/sim_tests.gd

var fails := 0
var passes := 0

func check(cond: bool, what: String) -> void:
	if cond:
		passes += 1
		print("  ok   " + what)
	else:
		fails += 1
		print("  FAIL " + what)

func flat(extra := {}) -> Dictionary:
	var lv := {"start": {"x": 0, "y": 0, "angle": 0}, "pieces": [{"type": "rect", "x": 0, "y": 0, "w": 3000, "h": 3000}],
		"finish": {"type": "rect", "x": -1400, "y": -1400, "w": 5, "h": 5}, "spikes": [], "sweepers": [], "cones": []}
	for k in extra:
		lv[k] = extra[k]
	return lv

func run(sim: Sim, segs: Array) -> void:
	for inp in Solutions.expand(segs):
		sim.step(inp)

func _init() -> void:
	print("Jump rules")
	var s := Sim.new(flat())
	run(s, [[60, "W"], [1, "WJ"]])
	check(not s.airborne, "Jump while driving straight leaves the kart grounded")
	s = Sim.new(flat())
	run(s, [[60, "W"], [10, "WRD"], [1, "WRDJ"]])
	check(s.airborne, "Jump during a grounded drift launches")
	s = Sim.new(flat())
	run(s, [[60, "W"], [1, "WRDJ"]])
	check(s.airborne, "Drift entry is evaluated before jump on the same tick")
	s = Sim.new(flat())
	run(s, [[60, "W"], [10, "WRD"], [1, "WRDJ"], [60, "WRDJ"]])
	var hops := 0
	s = Sim.new(flat())
	for inp in Solutions.expand([[60, "W"], [10, "WRD"], [1, "WRDJ"], [80, "WRDJ"]]):
		s.step(inp)
		for e in s.events:
			if e[0] == "hop": hops += 1
	check(hops == 1, "Holding Jump through a landing does not hop again (needs a fresh press)")
	s = Sim.new(flat())
	run(s, [[60, "W"], [10, "WRD"], [1, "WRDJ"], [39, "WRD"], [2, "WRD"], [1, "WRDJ"]])
	check(s.airborne, "A fresh press after landing hops again")

	print("Hop shape")
	var land := func(dir: String, drift_ticks: int) -> Dictionary:
		var k := Sim.new(flat())
		run(k, [[60, "W"], [drift_ticks, "W%sD" % dir], [1, "W%sDJ" % dir]])
		var v0 := k.vel
		var p0 := k.pos
		var t0: Vector2 = k.last_takeoff.get("vel", v0)
		while k.airborne:
			k.step({"throttle": 1.0})
		return {"turn": rad_to_deg(k.vel.angle_to(t0) * -1.0), "pos": k.pos, "p0": p0, "v0": t0, "vel": k.vel, "speed0": t0.length()}
	var r: Dictionary = land.call("R", 12)
	var l: Dictionary = land.call("L", 12)
	check(absf(r["turn"] - T.HOP_CURVE_DEG) < 0.05 and absf(l["turn"] + T.HOP_CURVE_DEG) < 0.05, "Left/right hops bend by +/-%.0f deg (got %.2f / %.2f)" % [T.HOP_CURVE_DEG, r["turn"], l["turn"]])
	check(absf(r["pos"].x - l["pos"].x) < 0.01 and absf(r["pos"].y + l["pos"].y) < 0.01, "Left and right hops are exact mirror images")
	var a: Dictionary = land.call("R", 6)
	var b: Dictionary = land.call("R", 24)
	check(absf(rad_to_deg(a["v0"].angle() - b["v0"].angle())) > 10.0, "Jumping at different points of a drift gives different takeoff directions (%.0f vs %.0f deg)" % [rad_to_deg(a["v0"].angle()), rad_to_deg(b["v0"].angle())])
	var slow := Sim.new(flat())
	run(slow, [[30, "W"], [40, ""], [8, "WRD"], [1, "WRDJ"]])
	var sp0 := slow.pos
	var sv := slow.speed()
	while slow.airborne:
		slow.step({})
	check(sp0.distance_to(slow.pos) < r["p0"].distance_to(r["pos"]) - 5.0, "Faster approaches cover more ground (%.0f u at %.0f u/s vs %.0f u)" % [sp0.distance_to(slow.pos), sv, r["p0"].distance_to(r["pos"])])
	check(absf(r["vel"].length() - r["speed0"]) < 0.01, "Takeoff speed is carried through the hop")

	print("Queued drift on landing")
	var q := Sim.new(flat())
	var land_tick := -1
	var drift_tick := -1
	var drift_dir := 0
	for inp in Solutions.expand([[60, "W"], [10, "WRD"], [1, "WRDJ"], [10, "WRD"], [40, "WLD"]]):
		q.step(inp)
		for e in q.events:
			if e[0] == "land" and land_tick < 0: land_tick = q.tick
			if e[0] == "drift" and land_tick > 0 and drift_tick < 0:
				drift_tick = q.tick
				drift_dir = e[1]
	check(land_tick > 0 and drift_tick == land_tick and drift_dir == -1, "A queued opposite drift starts on the touchdown tick")
	var q2 := Sim.new(flat())
	run(q2, [[60, "W"], [10, "WRD"], [1, "WRDJ"], [10, "WRD"], [28, "WLD"]])
	var nq := Sim.new(flat())
	run(nq, [[60, "W"], [10, "WRD"], [1, "WRDJ"], [38, "W"]])
	check(q2.pos.distance_to(nq.pos) < 0.001, "Queuing a drift in the air does not change the current hop's curve")

	print("Hazards and support")
	var spikes := flat({"spikes": [{"type": "rect", "x": 120, "y": 0, "w": 4, "h": 40, "angle": 0}]})
	var g := Sim.new(spikes)
	run(g, [[200, "W"]])
	check(g.state == Sim.CRASHED, "Grounded contact with a thin spike strip crashes at top speed (no tunnelling)")
	var probe := Sim.new(flat())
	run(probe, [[60, "W"], [3, "WRD"], [1, "WRDJ"]])
	var tk: Vector2 = probe.last_takeoff["pos"]
	var hop_over := Sim.new(flat({"spikes": [{"type": "rect", "x": tk.x + 28.0, "y": tk.y, "w": 4, "h": 60, "angle": 0}]}))
	run(hop_over, [[60, "W"], [3, "WRD"], [1, "WRDJ"], [60, "W"]])
	check(hop_over.state == Sim.RUNNING, "A hop clears a low spike strip at height")
	var sw := Sim.new(flat({"sweepers": [{"path": [[150, -40], [150, 40]], "speed": 10, "phase": 0.25}]}))
	run(sw, [[200, "W"]])
	check(sw.state == Sim.CRASHED, "Driving into a sweeper crashes")
	var gap := {"start": {"x": 20, "y": 0, "angle": 0}, "pieces": [{"type": "rect", "x": 50, "y": 0, "w": 100, "h": 40}, {"type": "rect", "x": 260, "y": 0, "w": 100, "h": 40}],
		"finish": {"type": "rect", "x": 300, "y": 0, "w": 10, "h": 40}, "spikes": [], "sweepers": [], "cones": []}
	var f := Sim.new(gap)
	run(f, [[200, "W"]])
	check(f.state == Sim.FELL, "Driving off the edge falls")
	var f2 := Sim.new(gap)
	run(f2, [[30, "W"], [3, "WRD"], [1, "WRDJ"], [100, "W"]])
	check(f2.state == Sim.FELL, "A hop that lands in empty space falls")
	var lprobe := Sim.new(flat())
	run(lprobe, [[24, "W"], [3, "WRD"], [1, "WRDJ"]])
	while lprobe.airborne:
		lprobe.step({"throttle": 1.0})
	var landing_spikes := flat({"spikes": [{"type": "rect", "x": lprobe.pos.x, "y": lprobe.pos.y, "w": 30, "h": 30, "angle": 0}]})
	var ls := Sim.new(landing_spikes)
	run(ls, [[24, "W"], [3, "WRD"], [1, "WRDJ"], [80, "W"]])
	check(ls.state == Sim.CRASHED, "Landing on spikes crashes")

	print("Cones and retries")
	var cl := flat({"cones": [[100, 0]]})
	var c := Sim.new(cl)
	var ctrl := Sim.new(flat())
	for inp in Solutions.expand([[120, "W"]]):
		c.step(inp)
		ctrl.step(inp)
	check(c.score == 100 and c.cones_hit == 1, "Clipping a cone awards 100 points once")
	check(c.vel.is_equal_approx(ctrl.vel) and c.pos.is_equal_approx(ctrl.pos), "Clipping a cone keeps the kart's speed and heading")
	var over := Sim.new(flat({"cones": [[70, 3]]}))
	run(over, [[40, "W"], [3, "WRD"], [1, "WRDJ"], [40, "W"]])
	check(over.cones_hit == 0, "A hop above a cone clears it without scoring")
	c.reset()
	check(c.score == 0 and c.cones_hit == 0 and not c.cones[0]["hit"] and c.cones[0]["pos"] == c.cones[0]["home"], "Retry restores the cone and zeroes the run score")

	print("Determinism and reset")
	var lv5 := LevelIO.load_builtin(4)
	var sols := Solutions.load_all()
	var ins := Solutions.expand(sols["05_road_crew"]["main"])
	var d1 := Sim.new(lv5)
	for inp in ins: d1.step(inp)
	var d2 := Sim.new(lv5)
	for i in 50: d2.step(ins[i])
	d2.reset()
	for inp in ins: d2.step(inp)
	check(d1.pos == d2.pos and d1.tick == d2.tick and d1.sweepers[0]["pos"] == d2.sweepers[0]["pos"] and d1.state == d2.state, "Identical inputs give identical results, including after a mid-run reset")
	var idle := Sim.new(lv5)
	var p_sw: Vector2 = idle.sweepers[0]["pos"]
	for i in 200: idle.step({})
	check(idle.time == 0.0 and idle.sweepers[0]["pos"] == p_sw, "Timer and sweepers wait for the first driving input")

	print("Feel extras and new hazards")
	var tq := Sim.new(flat())
	var turbo_seen := false
	for inp in Solutions.expand([[60, "W"], [10, "WRD"], [1, "WRDJ"], [20, "WRDL"], [20, "WLD"]]):
		tq.step(inp)
		for e in tq.events:
			if e[0] == "turbo": turbo_seen = true
	check(turbo_seen and tq.speed() > T.MAX_SPEED, "Landing into a queued drift fires a mini-turbo (speed %.0f)" % tq.speed())
	var nl := Sim.new(flat())
	run(nl, [[60, "W"], [10, "WRD"], [1, "WRDJ"], [39, "WR"]])
	var nn := Sim.new(flat())
	run(nn, [[60, "W"], [10, "WRD"], [1, "WRDJ"], [39, "W"]])
	var nudge := rad_to_deg(nn.vel.angle_to(nl.vel))
	check(absf(nudge - T.AIR_NUDGE_DEG) < 0.2, "Steering in the air (without Drift) nudges the hop by at most %.1f deg (got %.2f)" % [T.AIR_NUDGE_DEG, nudge])
	var cr := flat()
	cr["pieces"] = [{"type": "rect", "x": 0, "y": 0, "w": 40, "h": 40, "crumble": 0.3}, {"type": "rect", "x": -1200, "y": 0, "w": 10, "h": 10}]
	var cs := Sim.new(cr)
	run(cs, [[1, "S"], [80, ""]])
	check(cs.state == Sim.FELL, "Crumbling road drops a kart that waits on it")
	cs.reset()
	check(not cs.roads[0]["gone"] and cs.roads[0]["touch"] < 0.0, "Retry restores crumbled road")
	var am := flat({"sweepers": [{"type": "arm", "x": 60, "y": 0, "len": 40, "speed": 0, "phase": 0.25}]})
	var ar := Sim.new(am)
	run(ar, [[200, "W"]])
	check(ar.state == Sim.CRASHED, "A sweeper arm across the road crashes a grounded kart")
	var bo := flat({"boosts": [{"type": "rect", "x": 60, "y": 0, "w": 30, "h": 30}]})
	var bs := Sim.new(bo)
	run(bs, [[70, "W"]])
	check(bs.turbo > 0.0 or bs.speed() > T.MAX_SPEED, "Boost strips trigger the mini-turbo")
	var pd := Sim.new(flat())
	run(pd, [[60, "W"], [12, "WRD"]])
	var pr := pd.predict_hop()
	run(pd, [[1, "WRDJ"]])
	while pd.airborne:
		pd.step({"throttle": 1.0})
	check(pr.size() > 0 and pd.pos.distance_to(pr["land"]) < 0.5, "Takeoff preview predicts the landing point (off by %.2f u)" % pd.pos.distance_to(pr["land"]))
	var lv3 := LevelIO.load_builtin(2)
	var rec_in := Solutions.expand(sols["03_switchback"]["main"])
	var live := Sim.new(lv3)
	var recorded := []
	for inp in rec_in:
		live.step(inp)
		if live.started: recorded.append(inp)
		if live.is_over(): break
	var gh := Sim.new(lv3)
	for inp in recorded:
		gh.step(inp)
		if gh.is_over(): break
	check(gh.state == live.state and gh.pos == live.pos and gh.time == live.time, "A recorded attempt replays exactly as a ghost")

	print("Camera and steering")
	var saved := [Gfx.cam_pos, Gfx.cam_rot, Gfx.anchor]
	var ok_cam := true
	for ang in [0.0, 0.7, -2.1, 3.0]:
		Gfx.cam_pos = Vector2(123, -45)
		Gfx.cam_rot = ang
		Gfx.anchor = Vector2(320, 190)
		for qq in [Vector2(10, 20), Vector2(-300, 512), Vector2(777, -3)]:
			if Gfx.unproj(Gfx.proj(qq)).distance_to(qq) > 0.001:
				ok_cam = false
	Gfx.cam_pos = saved[0]; Gfx.cam_rot = saved[1]; Gfx.anchor = saved[2]
	check(ok_cam, "Chase-camera projection round-trips at any angle")
	var box := Rect2(Vector2(50, 40), Vector2(300, 900))
	var low := Gfx.climb_target(box, 900.0)
	var high := Gfx.climb_target(box, 60.0)
	var mid := Gfx.climb_target(box, 500.0)
	check(is_equal_approx(high, 28.0) and is_equal_approx(low, 940.0 + 18.0 - Gfx.CLIMB_VIEW_H) and is_equal_approx(mid, 500.0 - Gfx.CLIMB_KART_Y), "Climb camera follows the kart and clamps to the level's top and bottom")
	var sr1 := Sim.new(flat())
	var sr2 := Sim.new(flat())
	run(sr1, [[40, "W"], [6, "WR"], [10, "W"], [12, "WL"]])
	run(sr2, [[40, "W"], [6, "WR"], [10, "W"], [12, "WL"]])
	check(sr1.heading == sr2.heading and sr1.pos == sr2.pos, "Steering ramp is deterministic")
	var quick := Sim.new(flat())
	run(quick, [[40, "W"], [1, "WR"]])
	var full := Sim.new(flat())
	run(full, [[40, "W"], [1, "W"]])
	var one_tick := rad_to_deg(quick.heading - full.heading)
	check(one_tick > 0.0 and one_tick < rad_to_deg(T.STEER_RATE * Sim.DT) * 0.5, "Steering eases in rather than snapping to full lock (%.2f deg on the first tick)" % one_tick)

	print("Aim and forgiveness")
	var nose := Sim.new(flat())
	run(nose, [[80, "W"], [20, "WRD"]])
	var head_before := nose.heading
	run(nose, [[1, "WRDJ"]])
	check(absf(wrapf(nose.last_takeoff["vel"].angle() - head_before, -PI, PI)) < deg_to_rad(6.0), "The hop launches along the kart's nose (where it points), not the slide")
	var aprobe := Sim.new(flat())
	run(aprobe, [[60, "W"], [3, "WRD"], [1, "WRDJ"]])
	while aprobe.airborne:
		aprobe.step({"throttle": 1.0})
	var lp := aprobe.pos
	var tko: Vector2 = aprobe.last_takeoff["pos"]
	var edge_lv := {"start": {"x": 0, "y": 0, "angle": 0}, "pieces": [{"type": "rect", "x": (tko.x + 8.0 - 40.0) / 2.0, "y": 0, "w": tko.x + 8.0 + 40.0, "h": 60},
		{"type": "rect", "x": lp.x + 4.0 + 60.0, "y": lp.y, "w": 120, "h": 60}],
		"finish": {"type": "rect", "x": lp.x + 110.0, "y": lp.y, "w": 10, "h": 60}, "spikes": [], "sweepers": [], "cones": []}
	var asg := Sim.new(edge_lv)
	var assisted := false
	for inp in Solutions.expand([[60, "W"], [3, "WRD"], [1, "WRDJ"], [60, "W"]]):
		asg.step(inp)
		for e in asg.events:
			if e[0] == "assist": assisted = true
	check(assisted and asg.state != Sim.FELL, "A landing a few units short of the road is nudged onto it")

	print("Drift flip and speed build")
	var fl := Sim.new(flat())
	run(fl, [[80, "W"], [30, "WRD"]])
	var sp_before := fl.speed()
	var flipped := false
	for inp in Solutions.expand([[2, "WLD"]]):
		fl.step(inp)
		for e in fl.events:
			if e[0] == "drift_flip": flipped = true
	check(flipped and fl.drifting and fl.drift_dir == -1 and fl.speed() >= sp_before - 1.0, "Steering hard the other way flips the drift and keeps its speed")
	var half := Sim.new(flat())
	run(half, [[80, "W"], [30, "WRD"], [2, "WlD"]])
	check(half.drift_dir == 1, "A light counter-steer only widens the drift (no flip)")
	var shortd := Sim.new(flat())
	run(shortd, [[80, "W"], [30, "WRD"]])
	var longd := Sim.new(flat())
	run(longd, [[80, "W"], [150, "WRD"]])
	check(shortd.speed() <= T.MAX_SPEED + 0.5 and longd.speed() > T.MAX_SPEED * 1.1, "Holding a drift builds speed (%.0f u/s after 1.25 s; short drifts stay at %.0f)" % [longd.speed(), shortd.speed()])
	var grip := Sim.new(flat())
	run(grip, [[90, "W"]])
	var g_t := 0
	var g_prev := grip.vel.angle()
	var g_turn := 0.0
	while g_turn < PI / 2.0 and g_t < 600:
		grip.step({"throttle": 1.0, "steer": 1.0}); g_t += 1
		g_turn += wrapf(grip.vel.angle() - g_prev, -PI, PI); g_prev = grip.vel.angle()
	var dr := Sim.new(flat())
	run(dr, [[90, "W"]])
	var d_t := 0
	var d_prev := dr.vel.angle()
	var d_turn := 0.0
	while d_turn < PI / 2.0 and d_t < 600:
		dr.step({"throttle": 1.0, "steer": 1.0, "drift": true}); d_t += 1
		d_turn += wrapf(dr.vel.angle() - d_prev, -PI, PI); d_prev = dr.vel.angle()
	check(d_t < g_t, "Drifting turns 90 deg faster than normal steering (%.2f s vs %.2f s)" % [d_t / 120.0, g_t / 120.0])

	print("Level codes")
	for i in LevelIO.BUILTIN.size():
		var lv := LevelIO.load_builtin(i)
		var back := LevelIO.parse_any(LevelIO.to_code(lv))
		check(back.has("level") and JSON.stringify(back["level"]) == JSON.stringify(LevelIO.validate(lv)["level"]), "Stage %d survives a share-code round trip" % (i + 1))
	check(LevelIO.parse_any("DJK1:not-a-code!!").has("error"), "A damaged code is rejected cleanly")
	check(LevelIO.parse_any("hello").has("error"), "Random text is rejected cleanly")

	print("Records")
	var svs: Node = load("res://scripts/save.gd").new()
	svs.PATH = "user://test_progress.cfg"
	svs.wipe()
	svs.record_clear("k", 5.0, 100, 1, 3)
	svs.record_clear("k", 4.0, 0, 0, 3)
	svs.record_clear("k", 4.5, 100, 1, 3)
	var bst: Dictionary = svs.get_best("k")
	check(bst["time"] == 4.0 and bst["score"] == 100 and bst["score_time"] == 4.5, "Fastest time and best score are kept separately; ties go to the faster time")
	var sv2: Node = load("res://scripts/save.gd").new()
	sv2.PATH = "user://test_progress.cfg"
	sv2.cfg.load(sv2.PATH)
	check(sv2.get_best("k")["time"] == 4.0, "Records persist across a reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_progress.cfg"))
	svs.free()
	sv2.free()

	print("Stage solutions (recorded keyboard-style inputs, replayed open-loop)")
	var all_paths: Array = LevelIO.BUILTIN + [LevelIO.BONUS_STAGE]
	for i in all_paths.size():
		var name: String = all_paths[i].get_file().get_basename()
		var lv := LevelIO.load_file(all_paths[i])
		for line in sols.get(name, {}):
			var st := Sim.new(lv)
			for inp in Solutions.expand(sols[name][line]):
				st.step(inp)
				if st.is_over(): break
			check(st.state == Sim.CLEARED, "Stage %d %s line clears in %.2f s with %d/%d cones" % [i + 1, line, st.time, st.cones_hit, st.cones_total()])

	print("\n%d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
