extends SceneTree
## Dev tool: run bot plans from tests/plans.json against levels.
## godot --headless --path . -s tests/bot_run.gd -- [only=02_broken_bend] [write=1] [verbose=1]
func _init():
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var plans = JSON.parse_string(FileAccess.open("res://tests/plans.json", FileAccess.READ).get_as_text())
	var sols := Solutions.load_all()
	var all_ok := true
	var written := {}
	for name in plans:
		if a.has("only") and not str(name).begins_with(a["only"]):
			continue
		var lv := LevelIO.load_file("res://levels/%s.json" % name)
		if a.has("plan"):
			plans[name] = {"custom": JSON.parse_string(a["plan"])}
		for line in plans[name]:
			var r: Dictionary = Bot.run(lv, plans[name][line])
			if a.has("plan"):
				var s2 := Sim.new(lv)
				for inp in r["inputs"]:
					s2.step(inp)
					for e in s2.events:
						print("   t%d %s (%.0f,%.0f) hd=%.0f v=%.0f" % [s2.tick, e[0], s2.pos.x, s2.pos.y, rad_to_deg(s2.heading), s2.speed()])
			var ok: bool = r["state"] == Sim.CLEARED
			all_ok = all_ok and ok
			print("%-20s %-6s %s time=%.2f cones=%d/%d tick=%d end=(%.0f,%.0f)" % [name, line, "CLEAR" if ok else "FAIL(%d)" % r["state"], r["time"], r["cones"], r["total"], r["tick"], r["pos"].x, r["pos"].y])
			if a.has("verbose"):
				for l in r["log"]:
					print("    t%d %s at (%.0f,%.0f) trav=%.0f" % [l[0], l[1], l[2].x, l[2].y, l[3]])
				var s: Sim = r["sim"]
			if ok and a.has("robust"):
				# for each hop: how many ticks early or late can it be pressed and still clear?
				var plan: Array = plans[name][line]
				for k in plan.size():
					if not plan[k].get("hop", false):
						continue
					var lo := 0
					var hi := 0
					for d in range(1, 25):
						var p2: Array = plan.duplicate(true)
						p2[k]["off"] = float(plan[k].get("off", 0)) - d
						if Bot.run(lv, p2)["state"] != Sim.CLEARED: break
						lo = -d
					for d in range(1, 25):
						var p2: Array = plan.duplicate(true)
						p2[k]["off"] = float(plan[k].get("off", 0)) + d
						if Bot.run(lv, p2)["state"] != Sim.CLEARED: break
						hi = d
					print("    hop %d at %s: window %d..%+d ticks (%d ms)" % [k, str(plan[k]["go"]), lo, hi, int((hi - lo + 1) * 1000.0 / 120.0)])
			if ok and a.has("write"):
				if not sols.has(name) or not written.has(name):
					sols[name] = {}
					written[name] = true
				sols[name][line] = Bot.compress(r["inputs"])
	if a.has("write"):
		var f := FileAccess.open("res://tests/solutions.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(sols, " "))
	print("ALL CLEAR" if all_ok else "SOME FAILED")
	quit()
