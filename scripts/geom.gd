class_name Geom
## Shape helpers on the flat road plane. Every road piece, hazard base and
## finish zone becomes a polygon here; the same polygons drive collision and drawing.

const DISC_SEGS := 32

static func v(d: Dictionary, kx := "x", ky := "y") -> Vector2:
	return Vector2(float(d.get(kx, 0.0)), float(d.get(ky, 0.0)))

static func rect_poly(c: Vector2, size: Vector2, ang: float) -> PackedVector2Array:
	var hx := Vector2(size.x * 0.5, 0).rotated(ang)
	var hy := Vector2(0, size.y * 0.5).rotated(ang)
	return PackedVector2Array([c - hx - hy, c + hx - hy, c + hx + hy, c - hx + hy])

static func disc_poly(c: Vector2, r: float, segs := DISC_SEGS) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in segs:
		out.append(c + Vector2.from_angle(TAU * i / segs) * r)
	return out

## L-piece: outer corner at (x,y); arm A runs along `angle`, arm B at +90 deg (or -90 if flip).
static func l_poly(p: Dictionary) -> PackedVector2Array:
	var a := float(p.get("a", 120.0))
	var b := float(p.get("b", 120.0))
	var t := float(p.get("t", 40.0))
	var s := -1.0 if p.get("flip", false) else 1.0
	var local := [Vector2(0, 0), Vector2(a, 0), Vector2(a, t * s), Vector2(t, t * s), Vector2(t, b * s), Vector2(0, b * s)]
	if s < 0:
		local.reverse()
	var ang := deg_to_rad(float(p.get("angle", 0.0)))
	var o := v(p)
	var out := PackedVector2Array()
	for q in local:
		out.append(o + q.rotated(ang))
	return out

static func shape_poly(p: Dictionary) -> PackedVector2Array:
	match str(p.get("type", "rect")):
		"disc":
			return disc_poly(v(p), float(p.get("r", 40.0)))
		"L":
			return l_poly(p)
		"poly":
			var out := PackedVector2Array()
			for q in p.get("points", []):
				out.append(Vector2(float(q[0]), float(q[1])))
			return out
		_:
			return rect_poly(v(p), Vector2(float(p.get("w", 60.0)), float(p.get("h", 30.0))), deg_to_rad(float(p.get("angle", 0.0))))

static func aabb(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	return r

static func dist_to_poly_edge(pt: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	var n := poly.size()
	for i in n:
		var c := Geometry2D.get_closest_point_to_segment(pt, poly[i], poly[(i + 1) % n])
		best = min(best, pt.distance_to(c))
	return best

## True when pt is inside poly or within `tol` of its edge.
static func point_hits(pt: Vector2, poly: PackedVector2Array, box: Rect2, tol: float) -> bool:
	if not box.grow(tol + 0.01).has_point(pt):
		return false
	if Geometry2D.is_point_in_polygon(pt, poly):
		return true
	return tol > 0.0 and dist_to_poly_edge(pt, poly) <= tol

## Signed area > 0 means clockwise on screen (y down). Used to orient edge normals.
static func signed_area(poly: PackedVector2Array) -> float:
	var s := 0.0
	var n := poly.size()
	for i in n:
		s += poly[i].x * poly[(i + 1) % n].y - poly[(i + 1) % n].x * poly[i].y
	return s * 0.5
