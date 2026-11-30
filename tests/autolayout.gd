extends SceneTree
## Dev tool: drive a bot plan on open ground and emit road "ribbons" that cover
## every grounded stretch, so gaps fall exactly where the hops are.
## godot --headless --path . -s tests/autolayout.gd -- '<plan json>' x,y,deg halfwidth [pre=18] [post=10]
func _init():
	var a := OS.get_cmdline_user_args()
	var plan = JSON.parse_string(a[0])
	var st := a[1].split(",")
	var hw := float(a[2]) if a.size() > 2 else 20.0
	var pre := float(a[3]) if a.size() > 3 else 18.0
	var post := float(a[4]) if a.size() > 4 else 10.0
	var lv := {"start":{"x":float(st[0]),"y":float(st[1]),"angle":float(st[2])},"pieces":[{"type":"rect","x":0,"y":0,"w":8000,"h":8000}],
		"finish":{"type":"rect","x":-3900,"y":-3900,"w":5,"h":5},"spikes":[],"sweepers":[],"cones":[]}
	if a.size() > 5:
		var extra = JSON.parse_string(a[5])
		for k in extra:
			lv[k] = extra[k]
	var s := Sim.new(lv)
	var b := Bot.new(plan)
	var runs := [[]]          # grounded polylines
	var dirs := [[]]
	var marks := []
	var arcs := []
	var seg := -1
	var n := 0
	while n < 4000 and not b.done():
		s.step(b.next_input(s))
		n += 1
		for e in s.events:
			if e[0] in ["hop", "land", "drift", "turbo"]:
				marks.append([e[0], snappedf(s.pos.x, 0.1), snappedf(s.pos.y, 0.1), snappedf(rad_to_deg(s.vel.angle()), 0.1), s.tick])
			if e[0] == "drift":
				seg += 1
			if e[0] == "hop":
				runs.append([])
				dirs.append([])
		if s.drifting and s.drift_ticks % 5 == 0:
			arcs.append([snappedf(s.pos.x, 0.1), snappedf(s.pos.y, 0.1), seg])
		if not s.airborne:
			runs[-1].append(s.pos)
			dirs[-1].append(s.vel.normalized() if s.vel.length() > 1 else Vector2.from_angle(s.heading))
	var pieces := []
	var box := Rect2(runs[0][0], Vector2.ZERO)
	for k in runs.size():
		var pts: Array = runs[k]
		if pts.size() < 2: continue
		var dd: Array = dirs[k]
		# extend: back before a landing, forward after a takeoff
		var first: Vector2 = pts[0] - dd[0] * (pre if k > 0 else 12.0)
		var last: Vector2 = pts[-1] + dd[-1] * post
		var samp := [first]
		var acc := 0.0
		for i in range(1, pts.size()):
			acc += pts[i].distance_to(pts[i - 1])
			if acc >= 10.0:
				samp.append(pts[i]); acc = 0.0
		samp.append(last)
		var left := []
		var right := []
		for i in samp.size():
			var t: Vector2 = (samp[min(i + 1, samp.size() - 1)] - samp[max(i - 1, 0)]).normalized()
			var nrm := t.orthogonal()
			left.append(samp[i] + nrm * hw)
			right.append(samp[i] - nrm * hw)
		right.reverse()
		var poly := []
		for q in left + right:
			poly.append([snappedf(q.x, 0.5), snappedf(q.y, 0.5)])
			box = box.expand(q)
		while poly.size() > 64:
			var thin := []
			for i in poly.size():
				if i % 2 == 0 or i == poly.size() - 1: thin.append(poly[i])
			poly = thin
		pieces.append({"type": "poly", "points": poly})
	print(JSON.stringify({"pieces": pieces, "marks": marks, "arcs": arcs, "bounds": [box.position.x, box.position.y, box.end.x, box.end.y], "end": [s.pos.x, s.pos.y], "time": s.time}))
	quit()
