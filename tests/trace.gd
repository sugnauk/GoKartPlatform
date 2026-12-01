extends SceneTree
## Dev tool: print a bot plan's run every few ticks.  -- <level id> [every=10]
func _init():
	var a := OS.get_cmdline_user_args()
	var lv := LevelIO.load_file("res://levels/%s.json" % a[0])
	var plans = JSON.parse_string(FileAccess.open("res://tests/plans.json", FileAccess.READ).get_as_text())
	var every := int(a[1]) if a.size() > 1 else 10
	var r: Dictionary = Bot.run(lv, plans[a[0]]["main"])
	var s := Sim.new(lv)
	for inp in r["inputs"]:
		s.step(inp)
		var ev := ""
		for e in s.events:
			ev += e[0] + " "
		if s.tick % every == 0 or ev != "":
			print("t%4d (%.0f,%.0f) hd=%.0f v=%.0f %s %s" % [s.tick, s.pos.x, s.pos.y, rad_to_deg(s.heading), s.speed(), "AIR" if s.airborne else "", ev])
	print("state ", s.state)
	quit()
