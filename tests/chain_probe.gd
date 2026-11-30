extends SceneTree
func _init():
	var plan = JSON.parse_string(OS.get_cmdline_user_args()[0])
	var st = JSON.parse_string(OS.get_cmdline_user_args()[1])
	var lv = {"start":{"x":st[0],"y":st[1],"angle":st[2]},"pieces":[{"type":"rect","x":0,"y":0,"w":5000,"h":5000}],
		"finish":{"type":"rect","x":-3000,"y":-3000,"w":5,"h":5},"spikes":[],"sweepers":[],"cones":[]}
	var s := Sim.new(lv)
	var b := Bot.new(plan)
	for n in 2000:
		s.step(b.next_input(s))
		for e in s.events:
			print("t%4d %-6s pos=(%.1f,%.1f) trav=%.1f head=%.1f v=%.0f" % [s.tick, e[0], s.pos.x, s.pos.y, rad_to_deg(s.vel.angle()), rad_to_deg(s.heading), s.speed()])
		if OS.get_cmdline_user_args().size() > 2 and s.tick % 6 == 0: print("   (%.0f,%.0f) trav=%.0f" % [s.pos.x, s.pos.y, rad_to_deg(s.vel.angle())])
		if b.done(): break
	quit()
