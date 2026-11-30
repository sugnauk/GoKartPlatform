extends Node2D
## Draws a Sim in the 640x360 pixel view. Purely visual. The camera is either
## fixed (whole route, editor/menus), an upright climb camera that scrolls with
## the kart, or a tilting chase camera that keeps the
## kart's travel direction pointing up the screen.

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
var preview_on := false            # takeoff preview (assist)
var ghosts: Array = []             # extra Sims drawn as translucent karts
var ghost_alpha := 0.38
var kart_body := Color("#1fb5ad")
var squash := 0.0                  # landing squash timer
var assemble := 1.0                # ending: 0 = roads scattered, 1 = in place
var theme := {}
var fallen := {}                   # road index -> t_anim when it crumbled
var pebble_t := 0.0
var cliff_edges: Array = []        # cliff edges [a, b, outward normal] for falling pebbles
var chase := false                 # tilting chase camera
var climb := false                 # upright camera that scrolls with the kart (vertical climbs)
# Static-world cache: the roads, hazards bases, spikes and scenery are rendered once into a
# texture by a second copy of this view (layer_mode "static"); the live view just blits it.
var use_cache := false
var layer_mode := "full"           # full / static
var cache_vp: SubViewport
var cache_origin := Vector2.ZERO   # plane point drawn at CACHE_ANCHOR in the cache texture
const CACHE_ANCHOR := Vector2(0, 60)
var pred := {}                     # takeoff prediction shared by preview and landing flash
var cam_y := 0.0
var cam_pos := Vector2.ZERO
var cam_rot := 0.0
var fixed_offset := Vector2.ZERO   # fixed camera pan (editor)
var map_box := Rect2()             # level bounds for the minimap
var show_minimap := true

const CHASE_ANCHOR := Vector2(320, 190)
const LOOK_AHEAD := 45.0
const CAM_TURN := 5.5              # camera turn easing (1/s)
const CAM_FOLLOW := 9.0            # camera position easing (1/s)

const THEMES := {
	"city":       {"bands": ["#141225", "#17142a", "#1a172f", "#1d1934"], "town": "blocks", "tint": Color(0.9, 0.85, 1.3)},
	"kart":       {"bands": ["#0f1a17", "#11201b", "#13251f", "#162a22"], "town": "trees", "tint": Color(0.6, 1.0, 0.75)},
	"suburb":     {"bands": ["#16132a", "#1a1630", "#1e1935", "#221c3a"], "town": "roofs", "tint": Color(1.0, 0.85, 1.2)},
	"roundabout": {"bands": ["#10162a", "#121a30", "#141e36", "#16223c"], "town": "grid", "tint": Color(0.75, 0.9, 1.4)},
	"roadworks":  {"bands": ["#1b1410", "#201712", "#251a14", "#2a1d16"], "town": "works", "tint": Color(1.3, 1.0, 0.75)},
	"machine":    {"bands": ["#1c0f14", "#221117", "#28131a", "#2e151d"], "town": "pipes", "tint": Color(1.4, 0.8, 0.85)},
}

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
	for i in 240:
		var w := rng.randf_range(6, 22)
		var h := rng.randf_range(4, 14)
		town.append([Vector2(rng.randf_range(-450, 450), rng.randf_range(-450, 450)), Vector2(w, h), rng.randf()])
	particles.clear()
	fallen.clear()
	theme = THEMES.get(str(sim.level.get("theme", "city")), THEMES["city"])
	cliff_edges.clear()
	map_box = Rect2()
	for rd in sim.roads:
		var poly: PackedVector2Array = rd["poly"]
		map_box = rd["box"] if map_box.size == Vector2.ZERO else map_box.merge(rd["box"])
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var e := b - a
			if e.length() > 4.0:
				cliff_edges.append([a, b, Vector2(e.y, -e.x)])
	snap_camera()
	if use_cache and layer_mode == "full":
		_build_cache()

func _build_cache() -> void:
	if cache_vp:
		cache_vp.queue_free()
		cache_vp = null
	var x0: float = min(_climb_x(), map_box.position.x - 60.0)
	var y0: float = map_box.position.y - 70.0
	cache_origin = Vector2(x0, y0)
	var w: int = int(max(Gfx.VIEW.x + 16.0, (map_box.end.x + 60.0 - x0) * Gfx.S))
	var h: int = int((map_box.end.y + 70.0 - y0) * Gfx.KY * Gfx.S + CACHE_ANCHOR.y + 40.0)
	var vp := SubViewport.new()
	vp.size = Vector2i(w, mini(h, 8000))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cv: Node2D = get_script().new()
	cv.layer_mode = "static"
	cv.cache_origin = cache_origin
	cv.show_paths = show_paths
	cv.set_sim(sim)
	vp.add_child(cv)
	add_child(vp)
	cache_vp = vp

func _cache_ready() -> bool:
	return use_cache and cache_vp != null and not chase and assemble >= 1.0

# --- Camera ----------------------------------------------------------------------
func _travel_dir() -> Vector2:
	if sim.speed() > 25.0:
		return sim.vel.normalized()
	return sim.forward()

## Climb camera: x frames the level's width, y keeps the kart low on screen.
const CLIMB_VIEW_H := Gfx.CLIMB_VIEW_H
const CLIMB_FOLLOW := 7.0

func _climb_x() -> float:
	return map_box.get_center().x - (Gfx.VIEW.x - Gfx.ORIGIN.x) / Gfx.S * 0.5

func _climb_target() -> float:
	return Gfx.climb_target(map_box, sim.pos.y)

func snap_camera() -> void:
	if sim == null:
		return
	cam_y = _climb_target()
	var d := _travel_dir()
	cam_rot = d.angle() + PI / 2.0
	cam_pos = sim.pos + d * LOOK_AHEAD

func _update_camera(delta: float) -> void:
	if sim == null:
		return
	if climb:
		if sim.state != Sim.FELL:
			cam_y = lerpf(cam_y, _climb_target(), 1.0 - exp(-CLIMB_FOLLOW * delta))
		return
	if not chase:
		return
	if sim.state == Sim.FELL or sim.state == Sim.CRASHED:
		return
	var d := _travel_dir()
	if not sim.airborne:
		var target := d.angle() + PI / 2.0
		cam_rot += wrapf(target - cam_rot, -PI, PI) * (1.0 - exp(-CAM_TURN * delta))
	var want := sim.pos + Vector2.from_angle(cam_rot - PI / 2.0) * LOOK_AHEAD
	cam_pos = cam_pos.lerp(want, 1.0 - exp(-CAM_FOLLOW * delta))

func apply_camera() -> void:
	if climb:
		Gfx.cam_pos = Vector2(_climb_x(), cam_y)
		Gfx.cam_rot = 0.0
		Gfx.anchor = Gfx.ORIGIN
	elif chase:
		Gfx.cam_pos = cam_pos
		Gfx.cam_rot = cam_rot
		Gfx.anchor = CHASE_ANCHOR
	else:
		Gfx.set_fixed(fixed_offset)

func burst(p: Vector2, z: float, n: int, color: Color, spd := 60.0, up := 60.0) -> void:
	for i in n:
		var a := randf() * TAU
		particles.append({"p": p, "z": z, "v": Vector2.from_angle(a) * randf_range(0.3, 1.0) * spd,
			"vz": randf_range(0.4, 1.0) * up, "life": randf_range(0.25, 0.5), "c": color})

func _process(delta: float) -> void:
	if layer_mode == "static":
		set_process(false)
		return
	t_anim += delta
	flash = max(0.0, flash - delta * 4.0)
	shake = max(0.0, shake - delta * 3.0)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)).round() * shake * 2.0
	squash = max(0.0, squash - delta)
	_update_camera(delta)
	pred = sim.predict_hop() if sim and sim.state == Sim.RUNNING and (sim.drifting or sim.airborne) else {}
	for pt in particles:
		pt["p"] += pt["v"] * delta
		pt["vz"] -= 300.0 * delta
		pt["z"] = pt["z"] + pt["vz"] * delta
		if not pt.get("fall", false):
			pt["z"] = max(0.0, pt["z"])
		pt["life"] -= delta
	particles = particles.filter(func(pt): return pt["life"] > 0.0)
	if sim:
		_spawn_ambient(delta)
	queue_redraw()

func _spawn_ambient(delta: float) -> void:
	# drift sparks from the rear tyres; colour shows how long the drift has been held
	if sim.drifting and sim.state == Sim.RUNNING:
		var held := sim.drift_ticks * Sim.DT
		var col := Color("#d9d6e6")
		if held >= 1.0:
			col = Color("#6ad1ff")
		elif held >= T.TURBO_DRIFT_TIME:
			col = Color("#ffd166")
		var f := sim.forward()
		for side in [-1.0, 1.0]:
			var rear: Vector2 = sim.pos - f * 5.0 + f.orthogonal() * side * 4.5
			particles.append({"p": rear, "z": 0.5, "v": -f * randf_range(30, 70) + f.orthogonal() * side * randf_range(5, 25),
				"vz": randf_range(20, 50), "life": randf_range(0.08, 0.18), "c": col})
	# turbo flames
	if sim.turbo > 0.0 and sim.state == Sim.RUNNING:
		var f2 := sim.forward()
		particles.append({"p": sim.pos - f2 * 7.0, "z": 2.0 + sim.z, "v": -f2 * 50.0, "vz": 10.0, "life": 0.12,
			"c": Color("#ff9a3c") if randf() < 0.5 else Color("#ffe08a"), "fall": true})
	# sweeper brush dust
	for sw in sim.sweepers:
		if sw["type"] == "path" and randf() < 0.25 and sim.started:
			particles.append({"p": sw["pos"] - sw["dir"] * 6.0, "z": 0.5, "v": -sw["dir"] * 15.0 + Vector2(randf_range(-8, 8), randf_range(-8, 8)),
				"vz": 15.0, "life": 0.3, "c": Color(0.7, 0.66, 0.6, 0.7)})
	# pebbles crumbling off the cliffs
	pebble_t -= delta
	if pebble_t <= 0.0 and not cliff_edges.is_empty():
		pebble_t = randf_range(0.15, 0.4)
		var e: Array = cliff_edges[randi() % cliff_edges.size()]
		if Gfx.view_normal(e[2]).y <= 0.0:
			return
		var p: Vector2 = (e[0] as Vector2).lerp(e[1], randf())
		particles.append({"p": p, "z": -Gfx.ROAD_THICK - 1.0, "v": Vector2.ZERO, "vz": -10.0, "life": 0.9,
			"c": Color(0.42, 0.37, 0.34), "fall": true})

# ---------------------------------------------------------------------------
func _draw() -> void:
	if layer_mode == "static":
		_draw_static()
		return
	apply_camera()
	if _cache_ready():
		_draw_fast()
		return
	_draw_void()
	if sim == null:
		return
	var decor := "machine" if force_machine else str(sim.level.get("decor", ""))
	if decor == "machine":
		_draw_machine_back()
	var falling_behind := sim.state == Sim.FELL and sim.z < -3.0
	if falling_behind:
		_draw_kart()
	for i in sim.roads.size():
		if _piece_xform(i):
			_draw_road_sides(sim.roads[i])
	for i in sim.roads.size():
		if _piece_xform(i):
			_draw_road_top(sim.roads[i], speckles[i] if i < speckles.size() else PackedVector2Array())
	draw_set_transform(Vector2.ZERO)
	for b in sim.boosts:
		_draw_boost(b)
	_draw_landing_flash()
	_draw_finish_flat()
	if show_paths:
		for sw in sim.sweepers:
			_draw_sweeper_path(sw)
	for s in sim.spikes:
		_draw_spike_base(s)
	_draw_skids()
	for i in range(1, trace.size(), 2):
		draw_line(Gfx.proj(trace[i - 1]), Gfx.proj(trace[i]), Color(0.3, 1.0, 0.6, 0.8))
	if preview_on:
		_draw_preview()
	# Shadows on the ground plane
	for g in ghosts:
		Gfx.shadow(self, g.pos + Vector2(1.5, 1.5), T.KART_HALF_LEN, T.KART_HALF_WID, g.heading, 0.12)
	if sim.state != Sim.FELL:
		Gfx.shadow(self, sim.pos + Vector2(1.5, 1.5), T.KART_HALF_LEN + 0.5, T.KART_HALF_WID + 0.5, sim.heading, 0.42 if sim.z > 0.5 else 0.3)
	for sw in sim.sweepers:
		draw_colored_polygon(Gfx.ellipse(sw["pos"] + Vector2(1.5, 1.5), T.SWEEPER_R + 0.5), Color(0, 0, 0, 0.3))
		if Options.get_opt("colorblind"):
			var ring := Gfx.ellipse(sw["pos"], T.SWEEPER_R + T.KART_HIT_R, 0.0, 16)
			ring.append(ring[0])
			draw_polyline(ring, Color("#ffe14d"), 1.0)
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
		if sw["type"] == "arm":
			items.append([sw["c"].y, _draw_arm.bind(sw)])
		else:
			items.append([sw["pos"].y, _draw_sweeper.bind(sw)])
	for g in ghosts:
		items.append([g.pos.y, _draw_ghost.bind(g)])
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
	if (chase or (climb and map_box.size.y > CLIMB_VIEW_H)) and show_minimap:
		_draw_minimap()
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Gfx.VIEW), Color(1, 1, 1, flash * 0.35))

func _draw_void() -> void:
	var th: Dictionary = theme if not theme.is_empty() else THEMES["city"]
	var bands: Array = th["bands"]
	for i in bands.size():
		draw_rect(Rect2(0, i * 90, 640, 90), Color(bands[i]))
	var tint: Color = th["tint"]
	var kind: String = th["town"]
	var centre := Gfx.VIEW * 0.5
	var par := (cam_pos * 0.3) if chase else (Vector2(0, cam_y) * 0.3 if climb else fixed_offset * 0.3)
	for b in town:
		var v: Vector2 = b[0] - par
		v = Vector2(fposmod(v.x + 450.0, 900.0) - 450.0, fposmod(v.y + 450.0, 900.0) - 450.0)
		if chase:
			v = v.rotated(-cam_rot)
		var p: Vector2 = centre + v
		var s: Vector2 = b[1]
		if p.x < -30 or p.y < -30 or p.x > Gfx.VIEW.x + 10 or p.y > Gfx.VIEW.y + 10:
			continue
		var r: float = b[2]
		var shade: float = 0.13 + r * 0.07
		var col := Color(shade * tint.r, shade * tint.g, shade * tint.b)
		match kind:
			"trees":
				draw_circle(p + s * 0.5, s.y * 0.6, col)
				draw_circle(p + s * 0.5 + Vector2(-1, -1), s.y * 0.35, col.lightened(0.12))
			"roofs":
				draw_rect(Rect2(p + Vector2(0, s.y * 0.4), Vector2(s.x, s.y * 0.6)), col)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-1, s.y * 0.4), p + Vector2(s.x * 0.5, 0), p + Vector2(s.x + 1, s.y * 0.4)]), col.lightened(0.15))
				if r > 0.5:
					draw_rect(Rect2(p + Vector2(2, s.y * 0.6), Vector2(2, 2)), Color("#8a7340"))
			"grid":
				draw_rect(Rect2(p, s), col)
				for k in int(s.x / 4):
					if fmod(r * 13.0 + k, 3.0) < 1.2:
						draw_rect(Rect2(p + Vector2(1 + k * 4, 2), Vector2(1, 1)), Color("#9fb6e0") * 0.6)
				if r > 0.85:
					var on := fmod(t_anim * 0.5 + r * 7.0, 1.0) < 0.5
					draw_rect(Rect2(p + Vector2(s.x, -2), Vector2(1, 1)), Color("#ff4040") if on else Color("#40ff70"))
			"works":
				draw_rect(Rect2(p, Vector2(s.x, 2)), col.lightened(0.1))
				if r > 0.55:
					for k in int(s.x / 3):
						draw_rect(Rect2(p + Vector2(k * 3, -2), Vector2(1, 2)), Color("#b5642a") * 0.7 if k % 2 == 0 else Color("#7a6a5a") * 0.7)
				else:
					draw_rect(Rect2(p + Vector2(0, 2), s * Vector2(1, 0.5)), col.darkened(0.2))
			"pipes":
				draw_rect(Rect2(p, Vector2(s.x, 3)), col)
				draw_rect(Rect2(p + Vector2(s.x * 0.4, 0), Vector2(3, s.y)), col.lightened(0.1))
				if r > 0.7 and int(t_anim * 2.0 + r * 10.0) % 2 == 0:
					draw_rect(Rect2(p + Vector2(1, -1), Vector2(1, 1)), Color("#ff6a3a"))
			_:
				draw_rect(Rect2(p, s), col)
				draw_rect(Rect2(p, Vector2(s.x, 2)), col.lightened(0.2))
				if r > 0.6:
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
		if Gfx.view_normal(nrm).y <= 0.0001:
			continue
		# cliff face with a ragged, crumbly bottom edge
		var steps := maxi(1, int(e.length() / 4.0))
		var face := PackedVector2Array([Gfx.proj(a), Gfx.proj(b)])
		for k in range(steps, -1, -1):
			var q := a.lerp(b, float(k) / steps)
			var jag := fmod(absf(q.x * 12.9898 + q.y * 78.233), 1.0) * 5.0
			face.append(Gfx.proj(q, -Gfx.ROAD_THICK - jag))
		draw_colored_polygon(face, Gfx.shade(side, nrm))
		# asphalt layer, strata and soil
		draw_line(Gfx.proj(a, -2.5), Gfx.proj(b, -2.5), Gfx.shade(Color("#5d5147"), nrm))
		draw_line(Gfx.proj(a, -8.0), Gfx.proj(b, -8.0), Gfx.shade(Color("#3b3035"), nrm))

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
	if rd["crumble"] > 0.0:
		_draw_cracks(rd)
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
	if Options.get_opt("colorblind"):
		draw_polyline(pp, Color("#ffe14d"), 2.0)
		for k in range(0, pp.size() - 1, 2):
			draw_line(pp[k], pp[k + 1], Color("#1b1b22"), 2.0)
	else:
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
	# body (bobs as it works)
	var bob := absf(sin(t_anim * 9.0)) * 0.8
	Gfx.prism(self, Gfx.ngon(p, 6.0, 8, yaw + PI / 8), 0.5 + bob, 5.5, Color("#f0bd2d"), Color("#c6901a"))
	if sim.state == Sim.RUNNING and sim.pos.distance_to(p) < 18.0:
		var ex := Gfx.proj(p, 14.0)
		draw_rect(Rect2(ex + Vector2(0, -5), Vector2(2, 4)), Color("#ffe14d"))
		draw_rect(Rect2(ex + Vector2(0, 0), Vector2(2, 1)), Color("#ffe14d"))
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
	var from: int = max(0, sim.skids.size() - 600)
	for k in range(from, sim.skids.size()):
		var s: Array = sim.skids[k]
		draw_line(Gfx.proj(s[0]), Gfx.proj(s[1]), Color(0.08, 0.07, 0.1, 0.55), 1.0)

func _draw_kart() -> void:
	var yaw := sim.heading + sim.spin
	var sq := Vector2.ONE
	if squash > 0.0:
		var k := squash / 0.14
		sq = Vector2(1.0 + 0.22 * k, 1.0 - 0.32 * k)
	elif sim.airborne:
		var u := sim.z / T.HOP_HEIGHT
		sq = Vector2(1.0 - 0.06 * u, 1.0 + 0.18 * u)
	var lean := float(sim.drift_dir) * 1.1 if sim.drifting else 0.0
	draw_kart(self, sim.pos, sim.z, yaw, sim.steer_in, kart_body, sq, lean)

func _draw_ghost(g: Sim) -> void:
	if g.state == Sim.FELL and g.z < -20.0:
		return
	draw_kart(self, g.pos, g.z, g.heading, g.steer_in, Color("#e8e6ff"), Vector2.ONE, 0.0, ghost_alpha)

static func draw_kart(ci: CanvasItem, pos: Vector2, z: float, heading: float, steer: float, body: Color, sq := Vector2.ONE, lean := 0.0, alpha := 1.0) -> void:
	# 32 sprite headings, relative to the camera
	var yaw: float = round((heading - Gfx.cam_rot) / (TAU / 32.0)) * (TAU / 32.0) + Gfx.cam_rot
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
		var local: Vector2 = (pr[0] as Vector2) * sq.x
		if pr[1] >= 2.5:
			local.y += lean          # upper body leans into the drift
		var c: Vector2 = pos + local.rotated(yaw)
		rot.append([c.y + pr[1] * 0.08, c, pr])
	rot.sort_custom(func(a, b): return a[0] < b[0])
	for r in rot:
		var pr: Array = r[2]
		var size: Vector3 = pr[2] * Vector3(sq.x, sq.x, sq.y)
		var top: Color = pr[3]
		var side: Color = pr[4]
		if alpha < 1.0:
			top = Color(top, alpha)
			side = Color(side, alpha)
		Gfx.box(ci, r[1], z + pr[1] * sq.y, size, yaw + pr[5], top, side)
	# nose number stripe
	var tip := pos + Vector2(7.2, 0).rotated(yaw)
	ci.draw_line(Gfx.proj(tip + Vector2(0, -1.5).rotated(yaw), z + 2.6 * sq.y), Gfx.proj(tip + Vector2(0, 1.5).rotated(yaw), z + 2.6 * sq.y), Color(body, alpha))

# --- The roadworks machine (stage 6 backdrop) ---------------------------
func _machine_anchor() -> Vector2:
	if sim.level.has("decor_at"):
		var a: Array = sim.level["decor_at"]
		return Vector2(float(a[0]), float(a[1]))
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


# --- Feel and readability helpers ----------------------------------------------
## Sets the draw offset for road piece i (crumbled pieces fall away, the ending
## re-assembles the roads). Returns false when the piece is not drawn.
func _piece_xform(i: int) -> bool:
	var rd: Dictionary = sim.roads[i]
	var off := Vector2.ZERO
	if rd["gone"]:
		if not fallen.has(i):
			fallen[i] = t_anim
		var ft: float = t_anim - fallen[i]
		if ft > 0.7:
			draw_set_transform(Vector2.ZERO)
			return false
		off.y += ft * ft * 260.0
	else:
		fallen.erase(i)
		if rd["crumble"] > 0.0 and rd["touch"] >= 0.0:
			off += Vector2(randf_range(-1, 1), randf_range(-1, 1)).round()
	if assemble < 1.0:
		var seed := float(i) * 1.618
		off += Vector2(cos(seed * 5.0), sin(seed * 3.0) - 1.4) * 260.0 * pow(1.0 - assemble, 2.0)
	draw_set_transform(off)
	return true

func _draw_cracks(rd: Dictionary) -> void:
	var box: Rect2 = rd["box"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(box.position.x * 31.0 + box.position.y * 7.0)
	var col := Color("#1d1b26")
	for k in 4:
		var p := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
		if not Geometry2D.is_point_in_polygon(p, rd["poly"]):
			continue
		for j in 4:
			var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3, 7)
			if not Geometry2D.is_point_in_polygon(q, rd["poly"]):
				break
			draw_line(Gfx.proj(p), Gfx.proj(q), col, 1.0)
			p = q
	var warn: bool = rd["touch"] >= 0.0
	var pp := Gfx.ppoly(rd["poly"])
	pp.append(pp[0])
	draw_polyline(pp, Color("#ff9a3c") if warn else Color("#b0866a"), 1.0)

func _draw_boost(b: Dictionary) -> void:
	var src: Dictionary = b["src"]
	draw_colored_polygon(Gfx.ppoly(b["poly"]), Color("#3b2d1a"))
	var ang := deg_to_rad(float(src.get("angle", 0.0)))
	var d := Vector2.from_angle(ang)
	var c := Geom.v(src)
	var length := float(src.get("w", 30.0))
	var half := float(src.get("h", 20.0)) * 0.35
	var scroll := fmod(t_anim * 30.0, 8.0)
	var s := -length * 0.5 + scroll
	while s < length * 0.5 - 3.0:
		var m := c + d * s
		var col := Color("#ffb020") if int((s - scroll) / 8.0) % 2 == 0 else Color("#ff6a2a")
		draw_line(Gfx.proj(m - d * 3.0 + d.orthogonal() * half), Gfx.proj(m), col, 1.0)
		draw_line(Gfx.proj(m - d * 3.0 - d.orthogonal() * half), Gfx.proj(m), col, 1.0)
		s += 8.0

func _draw_arm(sw: Dictionary) -> void:
	var c: Vector2 = sw["c"]
	var d: Vector2 = sw["dir"]
	var length: float = sw["len"]
	Gfx.prism(self, Gfx.ngon(c, 5.0, 8), 0.0, 7.0, Color("#f0bd2d"), Color("#c6901a"))
	var mid := c + d * length * 0.5
	Gfx.box(self, mid, 4.0, Vector3(length, T.ARM_HALF_WID * 2.0, 3.0), d.angle(), Color("#e8e4da"), Color("#a9a49a"))
	for k in int(length / 8.0):
		var p := c + d * (6.0 + k * 8.0)
		draw_line(Gfx.proj(p + d.orthogonal() * 2.0, 7.0), Gfx.proj(p - d.orthogonal() * 2.0, 7.0), Color("#26222b"))
	var tip: Vector2 = sw["tip"]
	Gfx.prism(self, Gfx.ngon(tip, 3.5, 8, t_anim * 9.0), 0.0, 3.0, Color("#3f78d6"), Color("#2b4f94"))
	var blink := int(t_anim * 6.0) % 2 == 0
	Gfx.box(self, c, 7.0, Vector3(2.4, 2.4, 2.6), 0.0, Color("#ffb020") if blink else Color("#a0601a"))
	if Options.get_opt("colorblind"):
		draw_line(Gfx.proj(c), Gfx.proj(tip), Color("#ffe14d"), 1.0)

func _draw_preview() -> void:
	if sim.state != Sim.RUNNING or not (sim.drifting or sim.airborne):
		return
	var pr := pred
	if pr.is_empty():
		return
	var pts: Array = pr["pts"]
	for i in range(0, pts.size(), 3):
		var q: Vector3 = pts[i]
		draw_rect(Rect2(Gfx.proj(Vector2(q.x, q.y), q.z).floor(), Vector2(1, 1)), Color(1, 1, 1, 0.55))
	var col := Color("#5dff8f") if pr["ok"] else Color("#ff5a4f")
	var fp := Gfx.ppoly(Geom.rect_poly(pr["land"], Vector2(T.KART_HALF_LEN * 2.0, T.KART_HALF_WID * 2.0), pr["heading"]))
	fp.append(fp[0])
	draw_polyline(fp, Color(col, 0.85), 1.0)

## While airborne, the road piece under the predicted landing pulses so the
## edges you are about to land near stand out.
func _draw_landing_flash() -> void:
	if not sim.airborne:
		return
	var pr := pred
	if pr.is_empty():
		return
	var land: Vector2 = pr["land"]
	var pulse := 0.5 + 0.5 * sin(t_anim * 30.0)
	for rd in sim.roads:
		if rd["gone"] or not Geom.point_hits(land, rd["poly"], rd["box"], 6.0):
			continue
		var pp := Gfx.ppoly(rd["poly"])
		pp.append(pp[0])
		draw_polyline(pp, Color(1, 1, 1, 0.35 + 0.45 * pulse), 1.0)


## North-up outline of the route with the kart and finish (chase camera, or a tall climb).
func _draw_minimap() -> void:
	if map_box.size.x <= 0.0:
		return
	var area := Rect2(Vector2(Gfx.VIEW.x - 118, Gfx.VIEW.y - 92), Vector2(110, 84))
	if climb:
		area = Rect2(Vector2(Gfx.VIEW.x - 34, 34), Vector2(26, Gfx.VIEW.y - 60))
	var k: float = min(area.size.x / map_box.size.x, area.size.y / map_box.size.y)
	var off := area.position + (area.size - map_box.size * k) * 0.5
	var mp := func(p: Vector2) -> Vector2: return off + (p - map_box.position) * k
	draw_rect(area.grow(3), Color(0.04, 0.03, 0.08, 0.6))
	for rd in sim.roads:
		if rd["gone"]:
			continue
		var pts := PackedVector2Array()
		for q in rd["poly"]:
			pts.append(mp.call(q))
		draw_colored_polygon(pts, Color(0.55, 0.56, 0.68, 0.75))
	var fc: Vector2 = mp.call(sim.finish_box.get_center())
	draw_rect(Rect2(fc - Vector2(2, 2), Vector2(4, 4)), Color("#ffd166"))
	var kc: Vector2 = mp.call(sim.pos)
	draw_rect(Rect2(kc - Vector2(1.5, 1.5), Vector2(3, 3)), kart_body.lightened(0.3))


# --- Cached static world ------------------------------------------------------
## Static copy: scenery, roads, finish markings, sweeper paths, spike bases, teeth and kerbs.
func _draw_static() -> void:
	Gfx.cam_pos = cache_origin
	Gfx.cam_rot = 0.0
	Gfx.anchor = CACHE_ANCHOR
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(sim.level.get("name", ""))) + 7
	var th: Dictionary = theme if not theme.is_empty() else THEMES["city"]
	var tint: Color = th["tint"]
	var area := Rect2(Vector2.ZERO, Vector2(get_viewport().size))
	var count := int(area.get_area() / 1500.0)
	for i in count:
		var p := Vector2(rng.randf_range(0, area.size.x), rng.randf_range(0, area.size.y))
		var sz := Vector2(rng.randf_range(6, 22), rng.randf_range(4, 14))
		_draw_scenery_item(str(th["town"]), p, sz, rng.randf(), tint)
	for i in sim.roads.size():
		if sim.roads[i]["crumble"] <= 0.0:
			_draw_road_sides(sim.roads[i])
	for i in sim.roads.size():
		if sim.roads[i]["crumble"] <= 0.0:
			_draw_road_top(sim.roads[i], speckles[i] if i < speckles.size() else PackedVector2Array())
	_draw_finish_flat()
	if show_paths:
		for sw in sim.sweepers:
			if sw["type"] == "path":
				_draw_sweeper_path(sw)
	for sp in sim.spikes:
		_draw_spike_base(sp)
	var items: Array = []
	for sp in sim.spikes:
		if sp["style"] == "kerb":
			items.append([Geom.aabb(sp["poly"]).end.y, _draw_kerb.bind(sp)])
		else:
			for p in _teeth(sp):
				items.append([p.y, Gfx.tooth.bind(self, p, sp["h"])])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		it[1].call()

func _draw_scenery_item(kind: String, p: Vector2, s: Vector2, r: float, tint: Color) -> void:
	var shade: float = 0.13 + r * 0.07
	var col := Color(shade * tint.r, shade * tint.g, shade * tint.b)
	match kind:
		"trees":
			draw_circle(p + s * 0.5, s.y * 0.6, col)
			draw_circle(p + s * 0.5 + Vector2(-1, -1), s.y * 0.35, col.lightened(0.12))
		"roofs":
			draw_rect(Rect2(p + Vector2(0, s.y * 0.4), Vector2(s.x, s.y * 0.6)), col)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-1, s.y * 0.4), p + Vector2(s.x * 0.5, 0), p + Vector2(s.x + 1, s.y * 0.4)]), col.lightened(0.15))
			if r > 0.5:
				draw_rect(Rect2(p + Vector2(2, s.y * 0.6), Vector2(2, 2)), Color("#8a7340"))
		"grid":
			draw_rect(Rect2(p, s), col)
			for k in int(s.x / 4):
				if fmod(r * 13.0 + k, 3.0) < 1.2:
					draw_rect(Rect2(p + Vector2(1 + k * 4, 2), Vector2(1, 1)), Color("#9fb6e0") * 0.6)
		"works":
			draw_rect(Rect2(p, Vector2(s.x, 2)), col.lightened(0.1))
			if r > 0.55:
				for k in int(s.x / 3):
					draw_rect(Rect2(p + Vector2(k * 3, -2), Vector2(1, 2)), Color("#b5642a") * 0.7 if k % 2 == 0 else Color("#7a6a5a") * 0.7)
		"pipes":
			draw_rect(Rect2(p, Vector2(s.x, 3)), col)
			draw_rect(Rect2(p + Vector2(s.x * 0.4, 0), Vector2(3, s.y)), col.lightened(0.1))
		_:
			draw_rect(Rect2(p, s), col)
			draw_rect(Rect2(p, Vector2(s.x, 2)), col.lightened(0.2))

## Live view on top of the cached static world: only things that move or animate.
func _draw_fast() -> void:
	var th: Dictionary = theme if not theme.is_empty() else THEMES["city"]
	var bands: Array = th["bands"]
	for i in bands.size():
		draw_rect(Rect2(0, i * 90, 640, 90), Color(bands[i]))
	if sim == null:
		return
	var decor := "machine" if force_machine else str(sim.level.get("decor", ""))
	if decor == "machine":
		_draw_machine_back()
	var falling_behind := sim.state == Sim.FELL and sim.z < -3.0
	if falling_behind:
		_draw_kart()
	draw_texture(cache_vp.get_texture(), (Gfx.proj(cache_origin) - CACHE_ANCHOR).round())
	for i in sim.roads.size():
		if sim.roads[i]["crumble"] > 0.0 and _piece_xform(i):
			_draw_road_sides(sim.roads[i])
			_draw_road_top(sim.roads[i], speckles[i] if i < speckles.size() else PackedVector2Array())
	draw_set_transform(Vector2.ZERO)
	for b in sim.boosts:
		_draw_boost(b)
	_draw_landing_flash()
	_draw_skids()
	if preview_on:
		_draw_preview()
	for g in ghosts:
		Gfx.shadow(self, g.pos + Vector2(1.5, 1.5), T.KART_HALF_LEN, T.KART_HALF_WID, g.heading, 0.12)
	if sim.state != Sim.FELL:
		Gfx.shadow(self, sim.pos + Vector2(1.5, 1.5), T.KART_HALF_LEN + 0.5, T.KART_HALF_WID + 0.5, sim.heading, 0.42 if sim.z > 0.5 else 0.3)
	var cb: bool = Options.get_opt("colorblind")
	for sw in sim.sweepers:
		draw_colored_polygon(Gfx.ellipse(sw["pos"] + Vector2(1.5, 1.5), T.SWEEPER_R + 0.5), Color(0, 0, 0, 0.3))
		if cb:
			var ring := Gfx.ellipse(sw["pos"], T.SWEEPER_R + T.KART_HIT_R, 0.0, 16)
			ring.append(ring[0])
			draw_polyline(ring, Color("#ffe14d"), 1.0)
	var items: Array = []
	for c in sim.cones:
		if c["z"] > -40.0:
			items.append([c["pos"].y, _draw_cone.bind(c)])
	for sw in sim.sweepers:
		if sw["type"] == "arm":
			items.append([sw["c"].y, _draw_arm.bind(sw)])
		else:
			items.append([sw["pos"].y, _draw_sweeper.bind(sw)])
	for g in ghosts:
		items.append([g.pos.y, _draw_ghost.bind(g)])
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
	if editor_overlay.is_valid():
		editor_overlay.call(self)
	if (climb and map_box.size.y > CLIMB_VIEW_H) and show_minimap:
		_draw_minimap()
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Gfx.VIEW), Color(1, 1, 1, flash * 0.35))
