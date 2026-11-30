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
						print("   t%d %s (%.0f,%.0f) trav=%.0f" % [s2.tick, e[0], s2.pos.x, s2.pos.y, rad_to_deg(s2.vel.angle())])
			var ok: bool = r["state"] == Sim.CLEARED
			all_ok = all_ok and ok
			print("%-20s %-6s %s time=%.2f cones=%d/%d tick=%d end=(%.0f,%.0f)" % [name, line, "CLEAR" if ok else "FAIL(%d)" % r["state"], r["time"], r["cones"], r["total"], r["tick"], r["pos"].x, r["pos"].y])
			if a.has("verbose"):
				for l in r["log"]:
					print("    t%d %s at (%.0f,%.0f) trav=%.0f" % [l[0], l[1], l[2].x, l[2].y, l[3]])
				var s: Sim = r["sim"]
			if a.has("arcs"):
				var s3 := Sim.new(lv)
				var line_pts := ""
				for inp in r["inputs"]:
					s3.step(inp)
					if s3.drifting and s3.drift_ticks % 5 == 0:
						line_pts += "(%.0f,%.0f) " % [s3.pos.x, s3.pos.y]
					for e in s3.events:
						if e[0] == "hop": line_pts += "HOP "
				print("    arcs: " + line_pts)
			if ok and a.has("robust"):
				var plan: Array = plans[name][line]
				for k in plan.size():
					if not plan[k].has("drift") or not plan[k].get("hop", true):
						continue
					var good := []
					for dd in range(-20, 21, 2):
						var p2: Array = plan.duplicate(true)
						p2[k]["to"] = float(plan[k]["to"]) + dd * plan[k]["drift"]
						var r2: Dictionary = Bot.run(lv, p2)
						if r2["state"] == Sim.CLEARED:
							good.append(dd)
						elif a.has("adapt"):
							# could a player recover by adjusting the next drift(s)?
							var nxt := []
							for m in range(k + 1, plan.size()):
								if plan[m].has("drift"):
									nxt.append(m)
								if nxt.size() == 3:
									break
							var found := false
							for o1 in [0, -8, -4, 4, 8]:
								for o2 in [0, -6, 6]:
									for o3 in [0, -6, 6]:
										if found: break
										var p3: Array = p2.duplicate(true)
										if nxt.size() > 0: p3[nxt[0]]["to"] = float(plan[nxt[0]]["to"]) + o1 * plan[nxt[0]]["drift"]
										if nxt.size() > 1: p3[nxt[1]]["to"] = float(plan[nxt[1]]["to"]) + o2 * plan[nxt[1]]["drift"]
										if nxt.size() > 2: p3[nxt[2]]["to"] = float(plan[nxt[2]]["to"]) + o3 * plan[nxt[2]]["drift"]
										if Bot.run(lv, p3)["state"] == Sim.CLEARED:
											found = true
							if found:
								good.append(dd)
					print("    step %d drift%+d to %s: clears for offsets %s" % [k, plan[k]["drift"], plan[k]["to"], str(good)])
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
