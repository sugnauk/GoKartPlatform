extends SceneTree
func lv():
	return {"start":{"x":20,"y":200,"angle":0},"pieces":[{"type":"rect","x":2000,"y":200,"w":4000,"h":4000,"angle":0}],
	"finish":{"type":"rect","x":-500,"y":-500,"w":5,"h":5},"spikes":[],"sweepers":[],"cones":[]}
func _init():
	for run_up in [30, 45, 60, 90]:
		for dticks in [6, 15, 30, 60, 90]:
			var s := Sim.new(lv())
			for i in run_up: s.step({"throttle":1})
			var v0 = s.speed()
			for i in dticks: s.step({"throttle":1,"steer":1,"drift":true})
			var pre_ang = rad_to_deg(s.vel.angle()); var pre_head = rad_to_deg(s.heading)
			var p0 = s.pos
			s.step({"throttle":1,"steer":1,"drift":true,"jump":true})
			var n=1
			while s.airborne: s.step({"throttle":1}); n+=1
			print("runup %d (v=%.0f) drift %d: v=%.0f travel=%.1f head=%.1f -> hop dist %.1f, land ang %.1f, ticks %d" % [run_up, v0, dticks, s.speed(), pre_ang, pre_head, p0.distance_to(s.pos), rad_to_deg(s.vel.angle()), n])
	# turning circle
	var s := Sim.new(lv())
	for i in 60: s.step({"throttle":1})
	var start = s.pos
	for i in 120:
		s.step({"throttle":1,"steer":1,"drift":true})
		if i % 10 == 9: print("t=%d travel=%.0f pos=%s spd=%.0f" % [i+1, rad_to_deg(s.vel.angle()), s.pos - start, s.speed()])
	quit()
