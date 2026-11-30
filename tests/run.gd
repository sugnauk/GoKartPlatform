extends SceneTree
## Dev tool: run an input script on a level (or an infinite plane) and print events.
## godot --headless --path . -s tests/run.gd -- level=res://levels/x.json segs='[[60,"W"]]' [start=x,y,deg] [every=10]
func _init():
	var a := {}
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=", true, 1)
		a[kv[0]] = kv[1] if kv.size() > 1 else ""
	var lv: Dictionary
	if a.get("level", "inf") == "inf":
		lv = {"start":{"x":0,"y":0,"angle":0},"pieces":[{"type":"rect","x":0,"y":0,"w":5000,"h":5000}],
			"finish":{"type":"rect","x":-3000,"y":-3000,"w":5,"h":5},"spikes":[],"sweepers":[],"cones":[]}
	else:
		lv = LevelIO.load_file(a["level"])
	if a.has("start"):
		var p = a["start"].split(",")
		lv["start"] = {"x": float(p[0]), "y": float(p[1]), "angle": float(p[2])}
	var segs = JSON.parse_string(a.get("segs", "[]"))
	if a.has("sol"):
		var sp = a["sol"].split(":")
		segs = Solutions.load_all()[sp[0]][sp[1]]
	var inputs := Solutions.expand(segs)
	var sim := Sim.new(lv)
	var every := int(a.get("every", "0"))
	for i in inputs.size() + 240:
		var inp = inputs[i] if i < inputs.size() else {}
		sim.step(inp)
		for e in sim.events:
			print("t%4d %-9s pos=(%.1f,%.1f) vel=%.0f trav=%.1f head=%.1f %s" % [sim.tick, e[0], sim.pos.x, sim.pos.y, sim.speed(), rad_to_deg(sim.vel.angle()), rad_to_deg(sim.heading), str(e[1]) if e[0]!="cone" else ""])
		if every > 0 and sim.tick % every == 0 and sim.state == Sim.RUNNING:
			print("     t%4d pos=(%.1f,%.1f) v=%.0f trav=%.1f z=%.1f %s" % [sim.tick, sim.pos.x, sim.pos.y, sim.speed(), rad_to_deg(sim.vel.angle()), sim.z, "D" if sim.drifting else ""])
		if sim.is_over() and sim.fail_time > 0.05 or sim.state == Sim.CLEARED:
			break
	print("END state=%d time=%.2f score=%d cones=%d/%d pos=(%.1f,%.1f)" % [sim.state, sim.time, sim.score, sim.cones_hit, sim.cones_total(), sim.pos.x, sim.pos.y])
	quit()
