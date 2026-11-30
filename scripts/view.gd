extends Node2D
## Draws a Sim in the fixed 640x360 pixel view. Purely visual.

var sim: Sim
var speckles: Array = []       # per road piece: PackedVector2Array
var town: Array = []           # distant scenery rects far below
var particles: Array = []
var flash := 0.0
var machine_state := 0.0       # 0 = running, 1 = fully stopped (stage 6 payoff)
var button_press := 0.0
var t_anim := 0.0
var machine_offset := Vector2.ZERO
var force_machine := false
var shake := 0.0
var show_paths := true
var editor_overlay: Callable   # optional extra drawing (editor)
var trace := PackedVector2Array()  # debug/verification path

const ASPHALT := Color("#4b4d5c")
const ASPHALT_SIDE := Color("#2d2c3a")
const EDGE := Color("#8a8ea3")
const LINE := Color("#e9e6da")

func set_sim(s: Sim) -> void:
	sim = s
	_prepare()
	queue_redraw()

func _prepare() -> void:
	speckles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(sim.level.get("name", "")))
	for rd in sim.roads:
		var pts := PackedVector2Array()
		var box: Rect2 = rd["box"]
		var count := int(box.get_area() / 55.0)
		for i in count:
			var p := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
			if Geometry2D.is_point_in_polygon(p, rd["poly"]):
				pts.append(p)
		speckles.append(pts)
	town.clear()
	for i in 70:
		var w := rng.randf_range(6, 22)
		var h := rng.randf_range(4, 14)
		town.append([Vector2(rng.randf_range(-10, 640), rng.randf_range(30, 370)), Vector2(w, h), rng.randf()])
	particles.clear()

func burst(p: Vector2, z: float, n: int, color: Color, spd := 60.0, up := 60.0) -> void:
	for i in n:
		var a := randf() * TAU
		particles.append({"p": p, "z": z, "v": Vector2.from_angle(a) * randf_range(0.3, 1.0) * spd,
			"vz": randf_range(0.4, 1.0) * up, "life": randf_range(0.25, 0.5), "c": color})

func _process(delta: float) -> void:
	t_anim += delta
	flash = max(0.0, flash - delta * 4.0)
	shake = max(0.0, shake - delta * 3.0)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)).round() * shake * 2.0
	for pt in particles:
		pt["p"] += pt["v"] * delta
		pt["vz"] -= 300.0 * delta
		pt["z"] = max(0.0, pt["z"] + pt["vz"] * delta)
		pt["life"] -= delta
	particles = particles.filter(func(pt): return pt["life"] > 0.0)
	queue_redraw()

# ---------------------------------------------------------------------------
func _draw() -> void:
	_draw_void()
	if sim == null:
		return
	var decor := "machine" if force_machine else str(sim.level.get("decor", ""))
	if decor == "machine":
		_draw_machine_back()
	var falling_behind := sim.state == Sim.FELL and sim.z < -3.0
	if falling_behind:
		_draw_kart()
	for rd in sim.roads:
		_draw_road_sides(rd)
	for i in sim.roads.size():
		_draw_road_top(sim.roads[i], speckles[i] if i < speckles.size() else PackedVector2Array())
	_draw_finish_flat()
	if show_paths:
		for sw in sim.sweepers:
			_draw_sweeper_path(sw)
	for s in sim.spikes:
		_draw_spike_base(s)
	_draw_skids()
	for i in range(1, trace.size(), 2):
		draw_line(Gfx.proj(trace[i - 1]), Gfx.proj(trace[i]), Color(0.3, 1.0, 0.6, 0.8))
	# Shadows on the ground plane
	if sim.state != Sim.FELL:
		Gfx.shadow(self, sim.pos + Vector2(1.5, 1.5), T.KART_HALF_LEN + 0.5, T.KART_HALF_WID + 0.5, sim.heading, 0.42 if sim.z > 0.5 else 0.3)
	for sw in sim.sweepers:
		draw_colored_polygon(Gfx.ellipse(sw["pos"] + Vector2(1.5, 1.5), T.SWEEPER_R + 0.5), Color(0, 0, 0, 0.3))
	# Depth-sorted upright objects
	var items: Array = []
	for s in sim.spikes:
		if s["style"] == "kerb":
			items.append([Geom.aabb(s["poly"]).end.y, _draw_kerb.bind(s)])
		else:
			for p in _teeth(s):
				items.append([p.y, Gfx.tooth.bind(self, p, s["h"])])
	for c in sim.cones:
		if c["z"] > -40.0:
			items.append([c["pos"].y, _draw_cone.bind(c)])
	for sw in sim.sweepers:
		items.append([sw["pos"].y, _draw_sweeper.bind(sw)])
	if str(sim.level["finish"].get("style", "flag")) == "button":
		items.append([sim.finish_box.get_center().y, _draw_button])
	else:
		items.append([sim.finish_box.position.y, _draw_flag])
	if not falling_behind:
		items.append([sim.pos.y + 0.1, _draw_kart])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		it[1].call()
	for pt in particles:
		var sp := Gfx.proj(pt["p"], pt["z"])
		draw_rect(Rect2(sp.floor(), Vector2(1, 1)), pt["c"])
	if decor == "machine":
		_draw_machine_front()
	if editor_overlay.is_valid():
		editor_overlay.call(self)
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Gfx.VIEW), Color(1, 1, 1, flash * 0.35))

func _draw_void() -> void:
	var bands := [Color("#141225"), Color("#17142a"), Color("#1a172f"), Color("#1d1934")]
	for i in bands.size():
		draw_rect(Rect2(0, i * 90, 640, 90), bands[i])
	for b in town:
		var p: Vector2 = b[0]
		var s: Vector2 = b[1]
		var shade: float = 0.16 + b[2] * 0.08
		draw_rect(Rect2(p, s), Color(shade * 0.9, shade * 0.85, shade * 1.3))
		draw_rect(Rect2(p, Vector2(s.x, 2)), Color(shade * 1.3, shade * 1.2, shade * 1.6))
		if b[2] > 0.6:
			draw_rect(Rect2(p + Vector2(2, 4), Vector2(1, 1)), Color("#6d5a3a"))

func _draw_road_sides(rd: Dictionary) -> void:
	var poly: PackedVector2Array = rd["poly"]
	var n := poly.size()
	var side := Color("#5a2f2f") if rd["style"] == "button" else ASPHALT_SIDE
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var e := b - a
		var nrm := Vector2(e.y, -e.x)
		if nrm.y <= 0.0001:
			continue
		var q := PackedVector2Array([Gfx.proj(a), Gfx.proj(b), Gfx.proj(b, -Gfx.ROAD_THICK), Gfx.proj(a, -Gfx.ROAD_THICK)])
		draw_colored_polygon(q, Gfx.shade(side, nrm))
		# exposed strata line and crumbly underside
		draw_line(Gfx.proj(a, -3.5), Gfx.proj(b, -3.5), Gfx.shade(Color("#5d5147"), nrm))
		draw_line(Gfx.proj(a, -Gfx.ROAD_THICK), Gfx.proj(b, -Gfx.ROAD_THICK), Color("#121020"))

func _road_color(style: String) -> Color:
	match style:
		"track": return Color("#43434f")
		"apron": return Color("#6b6a72")
		"button": return Color("#3c3a44")
		"pad": return Color("#4f5060")
	return ASPHALT

func _draw_road_top(rd: Dictionary, spk: PackedVector2Array) -> void:
	var poly: PackedVector2Array = rd["poly"]
	var style: String = rd["style"]
	draw_colored_polygon(Gfx.ppoly(poly), _road_color(style))
	var dark := _road_color(style).darkened(0.18)
	for p in spk:
		draw_rect(Rect2(Gfx.proj(p).floor(), Vector2(1, 1)), dark)
	match style:
		"track":
			_draw_kerb_stripes(poly)
		"apron":
			pass
		_:
			for ring in Geometry2D.offset_polygon(poly, -3.0):
				var pp := Gfx.ppoly(ring)
				pp.append(pp[0])
				draw_polyline(pp, Color(LINE, 0.55), 1.0)
	if style == "pad":
		var c: Vector2 = rd["box"].get_center()
		var r: float = rd["box"].size.x * 0.5
		var ring := Gfx.ngon(c, r * 0.62, 24)
		for i in range(0, 24, 2):
			draw_line(Gfx.proj(ring[i]), Gfx.proj(ring[(i + 1) % 24]), Color(LINE, 0.5))
	# crisp lit edge against the drop
	var pp := Gfx.ppoly(poly)
	pp.append(pp[0])
	draw_polyline(pp, EDGE, 1.0)

func _draw_kerb_stripes(poly: PackedVector2Array) -> void:
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var e := b - a
		var len := e.length()
		var d := e / len
		var inward := -Vector2(e.y, -e.x).normalized()
		var k := 0
		var s := 0.0
		while s < len:
			var s2: float = min(len, s + 6.0)
			var q := PackedVector2Array([Gfx.proj(a + d * s), Gfx.proj(a + d * s2), Gfx.proj(a + d * s2 + inward * 3.0), Gfx.proj(a + d * s + inward * 3.0)])
			draw_colored_polygon(q, Color("#d8323c") if k % 2 == 0 else Color("#f1ede4"))
			s = s2
			k += 1

func _draw_finish_flat() -> void:
	var fin: Dictionary = sim.level["finish"]
	if str(fin.get("style", "flag")) == "button":
		var c := Geom.v(fin)
		var r := float(fin.get("r", 20.0))
		var ring := Gfx.ngon(c, r, 28)
		for i in 28:
			var q := PackedVector2Array([Gfx.proj(c + (ring[i] - c) * 0.78), Gfx.proj(ring[i]), Gfx.proj(ring[(i + 1) % 28]), Gfx.proj(c + (ring[(i + 1) % 28] - c) * 0.78)])
			draw_colored_polygon(q, Color("#f2c230") if i % 2 == 0 else Color("#1b1b22"))
		return
	var box := sim.finish_box
	var cell := 5.0
	var y := box.position.y
	var row := 0
	while y < box.end.y:
		var x := box.position.x
		var col := 0
		while x < box.end.x:
			var cc := Vector2(x + cell * 0.5, y + cell * 0.5)
			if Geometry2D.is_point_in_polygon(cc, sim.finish_poly):
				var q := PackedVector2Array([Gfx.proj(Vector2(x, y)), Gfx.proj(Vector2(x + cell, y)), Gfx.proj(Vector2(x + cell, y + cell)), Gfx.proj(Vector2(x, y + cell))])
				draw_colored_polygon(q, Color("#f4f2ec") if (row + col) % 2 == 0 else Color("#24232c"))
			x += cell
			col += 1
		y += cell
		row += 1

func _draw_flag() -> void:
	var p := Vector2(sim.finish_box.end.x - 2, sim.finish_box.position.y + 2)
	Gfx.box(self, p, 0, Vector3(1.6, 1.6, 26), 0, Color("#c9c9d1"))
	var top := Gfx.proj(p, 26)
	var wave := sin(t_anim * 6.0)
	for i in 3:
		for j in 4:
			var r := Rect2(top + Vector2(1 + j * 3, i * 3 + wave * (j * 0.3)), Vector2(3, 3))
			draw_rect(r, Color("#f4f2ec") if (i + j) % 2 == 0 else Color("#24232c"))

func _draw_button() -> void:
	var fin: Dictionary = sim.level["finish"]
	var c := Geom.v(fin)
	var r := float(fin.get("r", 20.0)) * 0.72
	var h: float = lerp(5.0, 1.0, button_press)
	var top := Color("#e0262d").lerp(Color("#8c1b20"), machine_state * 0.5)
	Gfx.prism(self, Gfx.ngon(c, r, 24), 0.0, h, top, Color("#a3171d"))
	draw_colored_polygon(Gfx.ellipse(c + Vector2(-r * 0.3, -r * 0.3), r * 0.35, h, 12), top.lightened(0.35))

func _teeth(s: Dictionary) -> Array:
	if s.has("teeth"):
		return s["teeth"]
	var out := []
	var poly: PackedVector2Array = s["poly"]
	var box: Rect2 = s["box"]
	var step := 5.0
	var y := box.position.y + step * 0.5
	var row := 0
	while y < box.end.y:
		var x := box.position.x + step * (0.5 if row % 2 == 0 else 1.0)
		while x < box.end.x:
			var p := Vector2(x, y)
			if Geometry2D.is_point_in_polygon(p, poly) or Geom.dist_to_poly_edge(p, poly) < 1.2:
				out.append(p)
			x += step
		y += step * 0.75
		row += 1
	if out.is_empty():
		out.append(box.get_center())
	s["teeth"] = out
	return out

func _draw_spike_base(s: Dictionary) -> void:
	var poly: PackedVector2Array = s["poly"]
	if s["style"] == "kerb":
		return
	draw_colored_polygon(Gfx.ppoly(poly), Color("#3a1d26"))
	var pp := Gfx.ppoly(poly)
	pp.append(pp[0])
	draw_polyline(pp, Color("#ff5a4f"), 1.0)

func _draw_kerb(s: Dictionary) -> void:
	var src: Dictionary = s["src"]
	var c := Geom.v(src)
	var w := float(src.get("w", 40))
	var h := float(src.get("h", 6))
	var ang := deg_to_rad(float(src.get("angle", 0)))
	var long_ax := w >= h
	var length: float = max(w, h)
	var thick: float = min(w, h)
	var dir := Vector2.from_angle(ang) if long_ax else Vector2.from_angle(ang + PI / 2)
	var nseg := maxi(1, int(length / 6.0))
	var seg := length / nseg
	var order := range(nseg)
	if dir.y < 0:
		order.reverse()
	for i in order:
		var pc: Vector2 = c + dir * (-length * 0.5 + seg * (i + 0.5))
		Gfx.box(self, pc, 0, Vector3(seg, thick, s["h"]), dir.angle(), Color("#e2343d") if i % 2 == 0 else Color("#f4f0e6"))

func _draw_cone(c: Dictionary) -> void:
	if c["hit"]:
		Gfx.cone(self, c["pos"], c["z"], c["spin"])
	else:
		draw_colored_polygon(Gfx.ellipse(c["pos"] + Vector2(1.5, 1.5), 4.0), Color(0, 0, 0, 0.3))
		Gfx.cone(self, c["pos"], 0.0, 0.0)

func _draw_sweeper_path(sw: Dictionary) -> void:
	var pts: PackedVector2Array = sw["pts"]
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var len := a.distance_to(b)
		var d: Vector2 = (b - a) / max(len, 0.001)
		var s := 0.0
		while s < len:
			draw_line(Gfx.proj(a + d * s), Gfx.proj(a + d * min(len, s + 4.0)), Color("#e7b53a", 0.75), 1.0)
			s += 8.0
	for p in [pts[0], pts[pts.size() - 1]]:
		draw_colored_polygon(Gfx.ellipse(p, 2.0), Color("#e7b53a", 0.75))

func _draw_sweeper(sw: Dictionary) -> void:
	var p: Vector2 = sw["pos"]
	var d: Vector2 = sw["dir"]
	var yaw := d.angle()
	# rotating brush in front
	var bc := p + d * 6.0
	Gfx.prism(self, Gfx.ngon(bc, 3.2, 8, t_anim * 9.0), 0.0, 2.0, Color("#3f78d6"), Color("#2b4f94"))
	for k in 3:
		var a := t_anim * 12.0 + k * TAU / 3.0
		draw_line(Gfx.proj(bc, 2.0), Gfx.proj(bc + Vector2.from_angle(a) * 3.8, 2.0), Color("#9fc2ff"))
	# body
	Gfx.prism(self, Gfx.ngon(p, 6.0, 8, yaw + PI / 8), 0.5, 5.5, Color("#f0bd2d"), Color("#c6901a"))
	# black hazard stripes on the lid
	for k in [-1, 1]:
		var a: Vector2 = p + d.orthogonal() * 2.4 * k
		draw_line(Gfx.proj(a - d * 4.0, 6.0), Gfx.proj(a + d * 4.0, 6.0), Color("#26222b"))
	# beacon
	var blink := int(t_anim * 6.0) % 2 == 0
	Gfx.box(self, p - d * 1.0, 6.0, Vector3(2.4, 2.4, 2.6), yaw, Color("#ffb020") if blink else Color("#a0601a"))
	# eyes
	var e1 := Gfx.proj(p + d * 5.2 + d.orthogonal() * 2.0, 4.5)
	var e2 := Gfx.proj(p + d * 5.2 - d.orthogonal() * 2.0, 4.5)
	draw_rect(Rect2(e1.floor(), Vector2(1, 1)), Color.WHITE)
	draw_rect(Rect2(e2.floor(), Vector2(1, 1)), Color.WHITE)

func _draw_skids() -> void:
	for s in sim.skids:
		draw_line(Gfx.proj(s[0]), Gfx.proj(s[1]), Color(0.08, 0.07, 0.1, 0.55), 1.0)

func _draw_kart() -> void:
	var yaw := sim.heading + sim.spin
	draw_kart(self, sim.pos, sim.z, yaw, sim.steer_in, Color("#1fb5ad"))

static func draw_kart(ci: CanvasItem, pos: Vector2, z: float, heading: float, steer: float, body: Color) -> void:
	var yaw: float = round(heading / (TAU / 32.0)) * (TAU / 32.0)  # 32 sprite headings
	var parts := [
		# local centre, z0, size(len, wid, height), top colour, side colour, extra yaw
		[Vector2(-3.8, 4.5), 0.0, Vector3(3.8, 2.6, 3.4), Color("#3a3946"), Color("#151419"), 0.0],
		[Vector2(-3.8, -4.5), 0.0, Vector3(3.8, 2.6, 3.4), Color("#3a3946"), Color("#151419"), 0.0],
		[Vector2(4.3, 4.0), 0.0, Vector3(2.8, 2.0, 2.6), Color("#3a3946"), Color("#151419"), steer * 0.4],
		[Vector2(4.3, -4.0), 0.0, Vector3(2.8, 2.0, 2.6), Color("#3a3946"), Color("#151419"), steer * 0.4],
		[Vector2(0.0, 0.0), 1.0, Vector3(11.0, 6.4, 1.8), body, body.darkened(0.3), 0.0],
		[Vector2(6.3, 0.0), 1.0, Vector3(2.6, 4.4, 1.5), Color("#f6f3ea"), Color("#b9b4a6"), 0.0],
		[Vector2(-5.8, 0.0), 1.6, Vector3(2.2, 4.0, 2.4), Color("#9aa0ab"), Color("#5b606b"), 0.0],
		[Vector2(-1.2, 0.0), 2.8, Vector3(3.2, 3.8, 2.4), Color("#353a8c"), Color("#232662"), 0.0],
		[Vector2(-0.9, 0.0), 5.2, Vector3(3.4, 3.4, 3.0), Color("#ff4f9a"), Color("#c02e6e"), 0.0],
		[Vector2(0.9, 0.0), 6.0, Vector3(0.6, 2.6, 1.4), Color("#2a2d3a"), Color("#1a1c26"), 0.0],
	]
	var rot := []
	for pr in parts:
		var c: Vector2 = pos + (pr[0] as Vector2).rotated(yaw)
		rot.append([c.y + pr[1] * 0.08, c, pr])
	rot.sort_custom(func(a, b): return a[0] < b[0])
	for r in rot:
		var pr: Array = r[2]
		Gfx.box(ci, r[1], z + pr[1], pr[2], yaw + pr[5], pr[3], pr[4])
	# nose number stripe
	var tip := pos + Vector2(7.2, 0).rotated(yaw)
	ci.draw_line(Gfx.proj(tip + Vector2(0, -1.5).rotated(yaw), z + 2.6), Gfx.proj(tip + Vector2(0, 1.5).rotated(yaw), z + 2.6), body)

# --- The roadworks machine (stage 6 backdrop) ---------------------------
func _machine_anchor() -> Vector2:
	if str(sim.level.get("decor", "")) == "machine":
		return Geom.v(sim.level["finish"])
	return Vector2(250, 120)

func _draw_machine_back() -> void:
	var shake := Vector2(sin(t_anim * 40.0), 0) * (1.0 - machine_state) * 0.6
	var b := _machine_anchor() + shake + machine_offset
	var body := Color("#d8a23a").lerp(Color("#6f6a62"), machine_state * 0.6)
	var dark := Color("#2b2a30")
	# caterpillar treads
	for dx in [-105.0, 105.0]:
		Gfx.box(self, b + Vector2(dx, -46), 0.0, Vector3(64, 34, 14), 0.0, dark, Color("#18171c"))
		for k in 6:
			var p := Gfx.proj(b + Vector2(dx - 28 + k * 11, -29), 7.0)
			draw_rect(Rect2(p, Vector2(4, 2)), Color("#47454f"))
	# hull
	Gfx.box(self, b + Vector2(0, -58), 12.0, Vector3(270, 46, 30), 0.0, body, body.darkened(0.25))
	# hazard stripes on the hull front face
	for k in 26:
		var a := Gfx.proj(b + Vector2(-130 + k * 10, -35), 14.0)
		draw_line(a, a + Vector2(5, -6), Color("#1b1b22"), 2.0)
	# straightening roller drum on the right
	Gfx.box(self, b + Vector2(150, -52), 0.0, Vector3(26, 60, 26), 0.0, Color("#8d8a92"), Color("#5c5961"))
	# cab with angry windows
	Gfx.box(self, b + Vector2(-70, -66), 42.0, Vector3(80, 30, 26), 0.0, body.lightened(0.1), body.darkened(0.3))
	var lit := Color("#ffe38a").lerp(Color("#3a3640"), machine_state)
	var w := Gfx.proj(b + Vector2(-100, -51), 60.0)
	draw_rect(Rect2(w, Vector2(18, 7)), lit)
	draw_rect(Rect2(w + Vector2(36, 0), Vector2(18, 7)), lit)
	draw_line(w + Vector2(0, -3), w + Vector2(18, 0), Color("#1b1b22"), 2.0)
	draw_line(w + Vector2(54, -3), w + Vector2(36, 0), Color("#1b1b22"), 2.0)
	# exhaust stacks puffing while it runs
	for k in 3:
		var e := b + Vector2(30 + k * 22, -70)
		Gfx.box(self, e, 42.0, Vector3(7, 7, 30), 0.0, Color("#59545a"), Color("#3d393f"))
		if machine_state < 1.0:
			var puff := fmod(t_anim * 1.5 + k * 0.33, 1.0)
			var pp := Gfx.proj(e, 74.0 + puff * 30.0)
			draw_circle(pp, 2.0 + puff * 4.0, Color(0.45, 0.42, 0.48, 0.6 * (1.0 - puff)))
	# control arm reaching down to the big red button
	Gfx.box(self, b + Vector2(0, -32), 10.0, Vector3(14, 12, 6), 0.0, Color("#4a4750"), Color("#2f2d34"))
	if machine_state < 1.0 and int(t_anim * 3.0) % 2 == 0:
		var beacon := Gfx.proj(b + Vector2(-70, -66), 70.0)
		draw_rect(Rect2(beacon - Vector2(2, 2), Vector2(5, 4)), Color("#ff3b30"))

func _draw_machine_front() -> void:
	# giant roller drum that eats bends (sits left of the route)
	pass
