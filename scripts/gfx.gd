class_name Gfx
## High three-quarter projection and pixel-art drawing helpers.
## One projection serves road surfaces, hazard bases, the kart's ground
## position and its shadow. The camera can sit anywhere on the plane and turn
## about the vertical axis (chase camera); with cam_pos = 0, cam_rot = 0 and
## anchor = ORIGIN it is the original fixed view:
##   q = (p - cam_pos).rotated(-cam_rot);  screen = anchor + (q.x, q.y*KY - z*KZ) * S

const ORIGIN := Vector2(8, 20)
const S := 1.25                      # world scale (pixels per plane unit)
const KY := 0.8
const KZ := 0.6
const VIEW := Vector2(640, 360)
const ROAD_THICK := 16.0
const LIGHT := Vector2(-0.8, -0.6)   # light from top-left

static var cam_pos := Vector2.ZERO
static var cam_rot := 0.0
static var anchor := ORIGIN

static func set_fixed(offset := Vector2.ZERO) -> void:
	cam_pos = offset
	cam_rot = 0.0
	anchor = ORIGIN

static func proj(p: Vector2, z := 0.0) -> Vector2:
	var q := p - cam_pos
	if cam_rot != 0.0:
		q = q.rotated(-cam_rot)
	return anchor + Vector2(q.x, q.y * KY - z * KZ) * S

static func unproj(s: Vector2) -> Vector2:
	var v := (s - anchor) / S
	return Vector2(v.x, v.y / KY).rotated(cam_rot) + cam_pos

## Climb camera: the camera's top edge (plane y) for a kart at kart_y, clamped to the level.
const CLIMB_KART_Y := 205.0         # plane units between the top of the view and the kart
const CLIMB_VIEW_H := 338.0         # plane units visible vertically

static func climb_target(box: Rect2, kart_y: float) -> float:
	var lo := box.position.y - 12.0
	var hi: float = max(lo, box.end.y + 18.0 - CLIMB_VIEW_H)
	return clampf(kart_y - CLIMB_KART_Y, lo, hi)

## A plane direction as seen by the camera (+y = towards the viewer).
static func view_normal(n: Vector2) -> Vector2:
	return n.rotated(-cam_rot) if cam_rot != 0.0 else n

static func shade(c: Color, n: Vector2) -> Color:
	var k := 0.66 + 0.26 * view_normal(n).normalized().dot(LIGHT)
	return Color(c.r * k, c.g * k, c.b * k, c.a)

static func ppoly(poly: PackedVector2Array, z := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in poly.size():
		out[i] = proj(poly[i], z)
	return out

static func oriented(poly: PackedVector2Array) -> PackedVector2Array:
	if Geom.signed_area(poly) < 0:
		var c := poly.duplicate()
		c.reverse()
		return c
	return poly

## Extruded polygon from z0 to z0+h: visible side faces then the top.
static func prism(ci: CanvasItem, poly: PackedVector2Array, z0: float, h: float, top: Color, side: Color = Color(0, 0, 0, 0), outline := Color(0, 0, 0, 0)) -> void:
	poly = oriented(poly)
	if side.a == 0.0:
		side = top
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var e := b - a
		var nrm := Vector2(e.y, -e.x)
		if view_normal(nrm).y <= 0.0001:
			continue
		var q := PackedVector2Array([proj(a, z0 + h), proj(b, z0 + h), proj(b, z0), proj(a, z0)])
		ci.draw_colored_polygon(q, shade(side, nrm))
	var t := ppoly(poly, z0 + h)
	if t.size() >= 3:
		ci.draw_colored_polygon(t, top)
	if outline.a > 0.0:
		t.append(t[0])
		ci.draw_polyline(t, outline, 1.0)

## Oriented box: centre c (plane), size = (length along yaw, width, height).
static func box(ci: CanvasItem, c: Vector2, z0: float, size: Vector3, yaw: float, top: Color, side: Color = Color(0, 0, 0, 0)) -> void:
	prism(ci, Geom.rect_poly(c, Vector2(size.x, size.y), yaw), z0, size.z, top, side)

static func ngon(c: Vector2, r: float, n: int, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		out.append(c + Vector2.from_angle(rot + TAU * i / n) * r)
	return out

## Projected ellipse (a circle lying on the plane at height z).
static func ellipse(c: Vector2, r: float, z := 0.0, n := 16) -> PackedVector2Array:
	return ppoly(ngon(c, r, n), z)

static func shadow(ci: CanvasItem, c: Vector2, rx: float, ry: float, yaw: float, alpha := 0.45) -> void:
	ci.draw_colored_polygon(ppoly(Geom.rect_poly(c, Vector2(rx * 2.0, ry * 2.0), yaw)), Color(0, 0, 0, alpha))

## Traffic cone: orange body with a white band, darker on the right.
static func cone(ci: CanvasItem, c: Vector2, z: float, tilt: float) -> void:
	var base := c
	ci.draw_colored_polygon(ppoly(Geom.rect_poly(base, Vector2(8, 8), tilt), z), Color("#b2501f"))
	# silhouette built in screen space so it reads the same at any camera angle
	var bp := proj(base, z + 1.0)
	var tip := proj(base, z + T.CONE_H) + Vector2(sin(tilt) * 2.0, 0)
	var l := bp + Vector2(-3.2, 0) * S
	var r := bp + Vector2(3.2, 0) * S
	var m := bp + Vector2(0, 3.0 * KY) * S
	ci.draw_colored_polygon(PackedVector2Array([l, m, tip]), Color("#ff8a2a"))
	ci.draw_colored_polygon(PackedVector2Array([m, r, tip]), Color("#d05a18"))
	var band_a := l.lerp(tip, 0.4)
	var band_b := m.lerp(tip, 0.4)
	var band_c := m.lerp(tip, 0.62)
	var band_d := l.lerp(tip, 0.62)
	ci.draw_colored_polygon(PackedVector2Array([band_a, band_b, band_c, band_d]), Color("#f4f1ea"))
	var band_e := r.lerp(tip, 0.4)
	var band_f := r.lerp(tip, 0.62)
	ci.draw_colored_polygon(PackedVector2Array([band_b, band_e, band_f, band_c]), Color("#c8c2b6"))

## One spike tooth (a small pyramid) seen from the camera.
static func tooth(ci: CanvasItem, p: Vector2, h: float, s := 2.4) -> void:
	var bp := proj(p)
	var l := bp + Vector2(-s, 0) * S
	var r := bp + Vector2(s, 0) * S
	var f := bp + Vector2(0, s * KY) * S
	var t := proj(p, h)
	ci.draw_colored_polygon(PackedVector2Array([l, f, t]), Color("#e8ecf2"))
	ci.draw_colored_polygon(PackedVector2Array([f, r, t]), Color("#7d8796"))
	ci.draw_line(t, t + Vector2(0, 1), Color("#ffffff"))
