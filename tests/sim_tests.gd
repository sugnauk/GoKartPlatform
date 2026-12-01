extends SceneTree
## Headless verification of the handling, hazards, scoring, retries,
## determinism, level codes and every stage solution.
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
	check(s.airborne, "Jump while driving hops straight away (no drift needed)")
	s = Sim.new(flat())
	run(s, [[2, ""], [1, "J"]])
	check(s.airborne, "A hop works from a standstill too")
	var hops := 0
	s = Sim.new(flat())
	for inp in Solutions.expand([[60, "W"], [1, "WJ"], [80, "WJ"]]):
		s.step(inp)
		for e in s.events:
			if e[0] == "hop": hops += 1
	check(hops == 1, "Holding Jump through a landing does not hop again (needs a fresh press)")
	s = Sim.new(flat())
	run(s, [[60, "W"], [1, "WJ"], [41, "W"], [1, "WJ"]])
	check(s.airborne, "A fresh press after landing hops again")
	s = Sim.new(flat())
	run(s, [[60, "W"], [1, "WJ"], [36, "W"], [1, "WJ"], [3, "W"]])
	check(s.airborne, "A press just before touchdown is buffered and hops on landing")

	print("Hop shape")
	var hop_from := func(run_ticks: int, air: String) -> Dictionary:
		var k := Sim.new(flat())
		run(k, [[run_ticks, "W"], [1, "WJ"]])
		var t0: Dictionary = k.last_takeoff
		var nair := 0
		while k.airborne:
			k.step(Solutions.to_input(air))
			nair += 1
		return {"dist": k.pos.distance_to(t0["pos"]), "speed0": t0["vel"].length(), "vel": k.vel, "v0": t0["vel"], "pos": k.pos, "ticks": nair}
	var fast: Dictionary = hop_from.call(90, "W")
	var slowh: Dictionary = hop_from.call(15, "W")
	check(absf(fast["dist"] - T.MAX_SPEED * T.HOP_TIME) < 1.0, "A top-speed hop covers speed x airtime (%.1f u)" % fast["dist"])
	check(slowh["dist"] < fast["dist"] - 15.0, "Slower takeoffs land shorter (%.0f u at %.0f u/s vs %.0f u)" % [slowh["dist"], slowh["speed0"], fast["dist"]])
	check(absf(rad_to_deg(fast["vel"].angle_to(fast["v0"]))) < 0.01 and absf(fast["pos"].y) < 0.01, "Hops go dead straight with no steering")
	check(fast["ticks"] + 1 == int(round(T.HOP_TIME / Sim.DT)) and slowh["ticks"] == fast["ticks"], "Airtime is fixed (%d ticks) whatever the speed" % (fast["ticks"] + 1))
	var braked: Dictionary = hop_from.call(90, "S")
	check(braked["dist"] < fast["dist"] - 8.0 and braked["dist"] > fast["dist"] * T.AIR_BRAKE_MIN, "Braking in the air shortens the hop (%.0f u vs %.0f u)" % [braked["dist"], fast["dist"]])
	var steered: Dictionary = hop_from.call(90, "WR")
	var air_turn := rad_to_deg(steered["vel"].angle_to(steered["v0"]) * -1.0)
	check(absf(air_turn - T.AIR_STEER_DEG) < 0.2, "Steering in the air bends the hop by at most %.0f deg (got %.2f)" % [T.AIR_STEER_DEG, air_turn])

	print("Hazards and support")
	var spikes := flat({"spikes": [{"type": "rect", "x": 120, "y": 0, "w": 4, "h": 40, "angle": 0}]})
	var g := Sim.new(spikes)
	run(g, [[200, "W"]])
	check(g.state == Sim.CRASHED, "Grounded contact with a thin spike strip crashes at top speed (no tunnelling)")
	var probe := Sim.new(flat())
	run(probe, [[60, "W"], [1, "WJ"]])
	var tk: Vector2 = probe.last_takeoff["pos"]
	var hop_over := Sim.new(flat({"spikes": [{"type": "rect", "x": tk.x + 28.0, "y": tk.y, "w": 4, "h": 60, "angle": 0}]}))
	run(hop_over, [[60, "W"], [1, "WJ"], [60, "W"]])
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
	run(f2, [[30, "W"], [1, "WJ"], [100, "W"]])
	check(f2.state == Sim.FELL, "A hop that lands in empty space falls")
	var co := Sim.new(gap)
	var coy_hop := false
	for inp in Solutions.expand([[80, "W"]]):
		co.step(inp)
		if co.off_road_ticks > 0 and not coy_hop:
			coy_hop = true
			co.step({"throttle": 1.0, "jump": true})
	check(coy_hop and (co.airborne or co.state == Sim.RUNNING), "A hop pressed just after driving off the edge still counts (coyote time)")
	var lprobe := Sim.new(flat())
	run(lprobe, [[24, "W"], [1, "WJ"]])
	while lprobe.airborne:
		lprobe.step({"throttle": 1.0})
	var landing_spikes := flat({"spikes": [{"type": "rect", "x": lprobe.pos.x, "y": lprobe.pos.y, "w": 30, "h": 30, "angle": 0}]})
	var ls := Sim.new(landing_spikes)
	run(ls, [[24, "W"], [1, "WJ"], [80, "W"]])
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
	var over := Sim.new(flat({"cones": [[tk.x + 28.0, tk.y + 2.0]]}))
	run(over, [[60, "W"], [1, "WJ"], [40, "W"]])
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

	print("Hazards, boosts and preview")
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
	check(bs.turbo > 0.0 and bs.speed() > T.MAX_SPEED * 1.2, "Boost strips push speed past the normal top speed (%.0f)" % bs.speed())
	var bhop := Sim.new(bo)
	run(bhop, [[70, "W"], [1, "WJ"]])
	var b0: Vector2 = bhop.last_takeoff["pos"]
	while bhop.airborne:
		bhop.step({"throttle": 1.0})
	check(bhop.pos.distance_to(b0) > T.MAX_SPEED * T.HOP_TIME + 15.0, "A boosted hop goes further (%.0f u)" % bhop.pos.distance_to(b0))
	var pd := Sim.new(flat())
	run(pd, [[60, "W"], [12, "WR"], [5, "W"]])
	var pr := pd.predict_hop()
	run(pd, [[1, "WJ"]])
	while pd.airborne:
		pd.step({"throttle": 1.0})
	check(pr.size() > 0 and pd.pos.distance_to(pr["land"]) < 0.5, "Takeoff marker predicts the landing point (off by %.2f u)" % pd.pos.distance_to(pr["land"]))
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
	var quick := Sim.new(flat())
	run(quick, [[40, "W"], [1, "WR"]])
	var full := Sim.new(flat())
	run(full, [[40, "W"], [1, "W"]])
	var one_tick := rad_to_deg(quick.heading - full.heading)
	check(one_tick > 0.0 and one_tick < rad_to_deg(T.STEER_RATE_SLOW * Sim.DT) * 0.5, "Steering eases in, so a tap is a fine adjustment (%.2f deg on the first tick)" % one_tick)
	var slip := Sim.new(flat())
	run(slip, [[90, "W"], [60, "WR"]])
	check(absf(wrapf(slip.vel.angle() - slip.heading, -PI, PI)) < 0.001, "Full grip: the kart always travels where it points (no sliding)")
	var radius := func(speed: float) -> float:
		# hold a speed with throttle taps while steering a full circle quarter; return the turn radius
		var k := Sim.new(flat())
		run(k, [[150, "W"]])
		k.vel = k.forward() * speed
		var p0 := k.pos
		var h0 := k.heading
		while k.heading - h0 < PI / 2.0:
			k.step({"steer": 1.0, "throttle": 1.0 if k.speed() < speed else 0.0})
		return p0.distance_to(k.pos) / sqrt(2.0)
	var r_slow: float = radius.call(70.0)
	var r_fast: float = radius.call(180.0)
	check(r_slow < r_fast * 0.5, "Slow down to turn tight: radius %.0f u at 70 u/s vs %.0f u at top speed" % [r_slow, r_fast])
	var al := Sim.new(flat())
	run(al, [[60, "W"], [3, "WR"], [60, "W"]])
	check(absf(al.heading) < deg_to_rad(0.2), "Letting go of steer a hair off a straight line settles back onto it (%.2f deg)" % rad_to_deg(al.heading))

	print("Forgiveness")
	var aprobe := Sim.new(flat())
	run(aprobe, [[60, "W"], [1, "WJ"]])
	while aprobe.airborne:
		aprobe.step({"throttle": 1.0})
	var lp := aprobe.pos
	var tko: Vector2 = aprobe.last_takeoff["pos"]
	var edge_lv := {"start": {"x": 0, "y": 0, "angle": 0}, "pieces": [{"type": "rect", "x": (tko.x + 8.0 - 40.0) / 2.0, "y": 0, "w": tko.x + 8.0 + 40.0, "h": 60},
		{"type": "rect", "x": lp.x + 3.0 + 60.0, "y": lp.y, "w": 120, "h": 60}],
		"finish": {"type": "rect", "x": lp.x + 110.0, "y": lp.y, "w": 10, "h": 60}, "spikes": [], "sweepers": [], "cones": []}
	var asg := Sim.new(edge_lv)
	var assisted := false
	for inp in Solutions.expand([[60, "W"], [1, "WJ"], [60, "W"]]):
		asg.step(inp)
		for e in asg.events:
			if e[0] == "assist": assisted = true
	check(assisted and asg.state != Sim.FELL, "A landing a few units short of the road is nudged onto it")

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
