extends Control
## In-game level editor. Levels are the same JSON the built-in stages use and
## can be shared as compact "DJK1:" codes.

const ViewScript := preload("res://scripts/view.gd")
const SCALE := 2.0

const TOOLS := [
	["select", "Select / move", "1"],
	["rect", "Road strip", "2"],
	["disc", "Round pad", "3"],
	["L", "L-corner", "4"],
	["spikes", "Spike strip", "5"],
	["hub", "Spike hub", "6"],
	["kerb", "Kerb (low wall)", "7"],
	["sweeper", "Sweeper", "8"],
	["arm", "Sweeper arm", "Y"],
	["boost", "Boost strip", "B"],
	["cone", "Cone", "9"],
	["start", "Start", "0"],
	["finish", "Finish", "F"],
	["prompt", "Hint sign", "T"],
]
const STYLES := ["road", "track", "apron", "pad", "button"]

var main: Node
var level: Dictionary
var path := ""                 # last saved user path
var tool := "select"
var sel := {}                  # {"kind": "pieces", "i": 0, "pt": -1}
var undo: Array = []
var redo: Array = []
var dragging := false
var drag_start_plane := Vector2.ZERO
var drag_orig := {}
var mouse_plane := Vector2.ZERO
var show_grid := true
var show_reach := true
var panning := false
var state_offset = null
var pan_moved := 0.0
var snap := 4.0

var view: Node2D
var props: VBoxContainer
var status: Label
var name_edit: LineEdit
var tool_buttons := {}
var dialog: Window

func setup(m: Node, state: Dictionary) -> void:
	main = m
	if state.has("level"):
		level = state["level"].duplicate(true)
		path = state.get("path", "")
		sel = state.get("sel", {})
		undo = state.get("undo", [])
		state_offset = state.get("offset", null)
	else:
		level = LevelIO.blank()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.stretch_shrink = int(SCALE)
	cont.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cont)
	var svp := SubViewport.new()
	svp.size = Vector2i(Gfx.VIEW)
	cont.add_child(svp)
	view = ViewScript.new()
	view.editor_overlay = _overlay
	svp.add_child(view)
	_build_ui()
	_rebuild()
	if state_offset != null:
		view.fixed_offset = state_offset
	else:
		_frame_level()
	_refresh_props()
	grab_focus()

# --- UI ---------------------------------------------------------------------
func _panel_style(alpha := 0.88) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.07, 0.13, alpha)
	sb.set_content_margin_all(6)
	sb.border_color = Color("#3d3860")
	sb.set_border_width_all(1)
	return sb

func _btn(parent: Node, text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_ui() -> void:
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", _panel_style())
	top.position = Vector2(0, 0)
	top.size = Vector2(1280, 40)
	add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	top.add_child(hb)
	var lbl := Label.new()
	lbl.text = "LEVEL EDITOR"
	lbl.add_theme_color_override("font_color", Color("#ffd166"))
	lbl.add_theme_font_size_override("font_size", 16)
	hb.add_child(lbl)
	name_edit = LineEdit.new()
	name_edit.text = str(level.get("name", ""))
	name_edit.custom_minimum_size = Vector2(170, 0)
	name_edit.add_theme_font_size_override("font_size", 15)
	name_edit.placeholder_text = "Level name"
	name_edit.text_changed.connect(func(t): level["name"] = t)
	name_edit.text_submitted.connect(func(_t): grab_focus())
	hb.add_child(name_edit)
	_btn(hb, "New", _new_level, "Start a blank level")
	_btn(hb, "Load", _show_load, "Open a built-in stage or a saved level")
	_btn(hb, "Save", _save, "Save to your levels folder (Ctrl+S)")
	_btn(hb, "Test (F5)", _test, "Play this level right now (Esc returns here)")
	_btn(hb, "Export code", _export, "Copy a share code to the clipboard")
	_btn(hb, "Import code", _show_import, "Paste a share code or level JSON")
	if not OS.has_feature("web"):
		_btn(hb, "Open folder", func(): DirAccess.make_dir_recursive_absolute(LevelIO.USER_DIR); OS.shell_open(ProjectSettings.globalize_path(LevelIO.USER_DIR)), "Open the folder with saved level files")
	_btn(hb, "Help", _show_help, "Controls and tips")
	_btn(hb, "Exit", func(): main.show_title(), "Back to the title screen")

	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", _panel_style())
	left.position = Vector2(0, 46)
	add_child(left)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	left.add_child(vb)
	for t in TOOLS:
		var b := _btn(vb, "%s  %s" % [t[2], t[1]], _set_tool.bind(t[0]), "Shortcut: %s" % t[2])
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tool_buttons[t[0]] = b
	_set_tool("select")

	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", _panel_style())
	right.position = Vector2(1040, 46)
	right.custom_minimum_size = Vector2(240, 0)
	add_child(right)
	props = VBoxContainer.new()
	props.add_theme_constant_override("separation", 3)
	right.add_child(props)

	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", _panel_style(0.8))
	bottom.position = Vector2(0, 690)
	bottom.size = Vector2(1280, 30)
	add_child(bottom)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 14)
	bottom.add_child(status)
	_status("Tool: select")

func _set_tool(t: String) -> void:
	tool = t
	for k in tool_buttons:
		tool_buttons[k].button_pressed = (k == t)
	_status("Tool: %s" % t)

func _status(msg: String) -> void:
	if status:
		status.text = msg + "     |  G grid  H hop-reach rings  Q/E rotate  -/= size (Shift: other axis)  Del delete  Ctrl+D duplicate  Ctrl+Z/Y undo/redo"

# --- Level state ------------------------------------------------------------
func _rebuild() -> void:
	var s := Sim.new(level)
	view.set_sim(s)

## Frame the level's road in the view.
func _frame_level() -> void:
	var box := Rect2()
	for p in level["pieces"]:
		var b := Geom.aabb(Geom.shape_poly(p))
		box = b if box.size == Vector2.ZERO else box.merge(b)
	var vis := Vector2(Gfx.VIEW.x / Gfx.S, (Gfx.VIEW.y - 20.0) / (Gfx.S * Gfx.KY))
	view.fixed_offset = box.get_center() - vis * 0.5 + Vector2(Gfx.ORIGIN.x, 0) / Gfx.S

func _push_undo() -> void:
	undo.append(JSON.stringify(level))
	if undo.size() > 200:
		undo.pop_front()
	redo.clear()

func _undo() -> void:
	if undo.is_empty():
		return
	redo.append(JSON.stringify(level))
	level = JSON.parse_string(undo.pop_back())
	sel = {}
	_after_change(true)

func _redo() -> void:
	if redo.is_empty():
		return
	undo.append(JSON.stringify(level))
	level = JSON.parse_string(redo.pop_back())
	sel = {}
	_after_change(true)

func _after_change(props_too := false) -> void:
	_rebuild()
	if props_too:
		_refresh_props()

func _snap(p: Vector2) -> Vector2:
	if Input.is_key_pressed(KEY_ALT) or snap <= 0.0:
		return p
	return (p / snap).round() * snap

func _item() -> Variant:
	if sel.is_empty():
		return null
	match sel["kind"]:
		"start", "finish":
			return level[sel["kind"]]
		_:
			var arr: Array = level[sel["kind"]]
			if sel["i"] < arr.size():
				return arr[sel["i"]]
	return null

# --- Placement --------------------------------------------------------------
func _place(p: Vector2) -> void:
	_push_undo()
	var x := p.x
	var y := p.y
	match tool:
		"rect":
			level["pieces"].append({"type": "rect", "x": x, "y": y, "w": 100.0, "h": 40.0, "angle": 0.0})
			sel = {"kind": "pieces", "i": level["pieces"].size() - 1}
		"disc":
			level["pieces"].append({"type": "disc", "x": x, "y": y, "r": 58.0, "style": "pad"})
			sel = {"kind": "pieces", "i": level["pieces"].size() - 1}
		"L":
			level["pieces"].append({"type": "L", "x": x, "y": y, "a": 140.0, "b": 120.0, "t": 50.0, "angle": 0.0, "flip": false})
			sel = {"kind": "pieces", "i": level["pieces"].size() - 1}
		"spikes":
			level["spikes"].append({"type": "rect", "x": x, "y": y, "w": 40.0, "h": 10.0, "angle": 0.0})
			sel = {"kind": "spikes", "i": level["spikes"].size() - 1}
		"hub":
			level["spikes"].append({"type": "disc", "x": x, "y": y, "r": 16.0})
			sel = {"kind": "spikes", "i": level["spikes"].size() - 1}
		"kerb":
			level["spikes"].append({"type": "rect", "x": x, "y": y, "w": 60.0, "h": 5.0, "angle": 0.0, "style": "kerb"})
			sel = {"kind": "spikes", "i": level["spikes"].size() - 1}
		"sweeper":
			level["sweepers"].append({"path": [[x - 30.0, y], [x + 30.0, y]], "speed": 50.0, "phase": 0.0, "loop": false})
			sel = {"kind": "sweepers", "i": level["sweepers"].size() - 1, "pt": -1}
		"arm":
			level["sweepers"].append({"type": "arm", "x": x, "y": y, "len": 40.0, "speed": 90.0, "phase": 0.0})
			sel = {"kind": "sweepers", "i": level["sweepers"].size() - 1, "pt": -1}
		"boost":
			level["boosts"].append({"type": "rect", "x": x, "y": y, "w": 40.0, "h": 22.0, "angle": 0.0})
			sel = {"kind": "boosts", "i": level["boosts"].size() - 1}
		"cone":
			level["cones"].append([x, y])
			sel = {"kind": "cones", "i": level["cones"].size() - 1}
		"start":
			level["start"]["x"] = x
			level["start"]["y"] = y
			sel = {"kind": "start"}
		"finish":
			level["finish"]["x"] = x
			level["finish"]["y"] = y
			sel = {"kind": "finish"}
		"prompt":
			level["prompts"].append({"x": x, "y": y, "r": 40.0, "text": "Tap SPACE to hop the gap!"})
			sel = {"kind": "prompts", "i": level["prompts"].size() - 1}
	if tool != "cone":
		_set_tool("select")
	_after_change(true)

# --- Hit testing ------------------------------------------------------------
func _hit(p: Vector2) -> Dictionary:
	for i in range(level["sweepers"].size() - 1, -1, -1):
		var swd: Dictionary = level["sweepers"][i]
		if swd.get("type", "path") == "arm":
			if p.distance_to(Geom.v(swd)) < float(swd["len"]):
				return {"kind": "sweepers", "i": i, "pt": -1}
			continue
		var pts: Array = swd["path"]
		for k in pts.size():
			if p.distance_to(Vector2(pts[k][0], pts[k][1])) < 6.0:
				return {"kind": "sweepers", "i": i, "pt": k}
		for k in range(1, pts.size()):
			var c := Geometry2D.get_closest_point_to_segment(p, Vector2(pts[k - 1][0], pts[k - 1][1]), Vector2(pts[k][0], pts[k][1]))
			if c.distance_to(p) < 5.0:
				return {"kind": "sweepers", "i": i, "pt": -1}
	for i in range(level["cones"].size() - 1, -1, -1):
		var c: Array = level["cones"][i]
		if p.distance_to(Vector2(c[0], c[1])) < 7.0:
			return {"kind": "cones", "i": i}
	for i in range(level["prompts"].size() - 1, -1, -1):
		if p.distance_to(Geom.v(level["prompts"][i])) < 8.0:
			return {"kind": "prompts", "i": i}
	if p.distance_to(Geom.v(level["start"])) < 9.0:
		return {"kind": "start"}
	for i in range(level["spikes"].size() - 1, -1, -1):
		var poly := Geom.shape_poly(level["spikes"][i])
		if Geom.point_hits(p, poly, Geom.aabb(poly), 3.0):
			return {"kind": "spikes", "i": i}
	for i in range(level.get("boosts", []).size() - 1, -1, -1):
		var bpoly := Geom.shape_poly(level["boosts"][i])
		if Geom.point_hits(p, bpoly, Geom.aabb(bpoly), 0.0):
			return {"kind": "boosts", "i": i}
	var fp := Geom.shape_poly(level["finish"])
	if Geom.point_hits(p, fp, Geom.aabb(fp), 0.0):
		return {"kind": "finish"}
	for i in range(level["pieces"].size() - 1, -1, -1):
		var poly := Geom.shape_poly(level["pieces"][i])
		if Geom.point_hits(p, poly, Geom.aabb(poly), 0.0):
			return {"kind": "pieces", "i": i}
	return {}

# --- Input ------------------------------------------------------------------
func _to_plane(screen: Vector2) -> Vector2:
	return Gfx.unproj(screen / SCALE)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if panning:
			pan_moved += e.relative.length()
			view.fixed_offset -= Vector2(e.relative.x, e.relative.y / Gfx.KY) / (SCALE * Gfx.S)
		mouse_plane = _to_plane(e.position)
		if dragging:
			_drag_to(mouse_plane)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		var p := _to_plane(e.position)
		if e.pressed:
			if tool != "select":
				_place(_snap(p))
				return
			sel = _hit(p)
			_refresh_props()
			if not sel.is_empty():
				_push_undo()
				dragging = true
				drag_start_plane = p
				var it = _item()
				drag_orig = {"v": it.duplicate(true) if typeof(it) in [TYPE_DICTIONARY, TYPE_ARRAY] else it}
		else:
			if dragging:
				dragging = false
				_refresh_props()
	elif e is InputEventMouseButton and (e.button_index == MOUSE_BUTTON_RIGHT or e.button_index == MOUSE_BUTTON_MIDDLE):
		if e.pressed:
			panning = true
			pan_moved = 0.0
		else:
			panning = false
			if e.button_index == MOUSE_BUTTON_RIGHT and pan_moved < 4.0:
				_set_tool("select")
				sel = {}
				_refresh_props()

func _drag_to(p: Vector2) -> void:
	var d := p - drag_start_plane
	if not Input.is_key_pressed(KEY_ALT):
		d = (d / snap).round() * snap
	var o = drag_orig["v"]
	match sel["kind"]:
		"cones":
			level["cones"][sel["i"]] = [o[0] + d.x, o[1] + d.y]
		"sweepers" when not o.has("path"):
			var it2: Dictionary = _item()
			it2["x"] = float(o["x"]) + d.x
			it2["y"] = float(o["y"]) + d.y
		"sweepers":
			var sw: Dictionary = level["sweepers"][sel["i"]]
			var pts := []
			for k in o["path"].size():
				var q: Array = o["path"][k]
				if sel.get("pt", -1) == -1 or sel["pt"] == k:
					pts.append([q[0] + d.x, q[1] + d.y])
				else:
					pts.append([q[0], q[1]])
			sw["path"] = pts
		_:
			var it: Dictionary = _item()
			it["x"] = float(o["x"]) + d.x
			it["y"] = float(o["y"]) + d.y
			if o.has("points"):
				var pts := []
				for q in o["points"]:
					pts.append([q[0] + d.x, q[1] + d.y])
				it["points"] = pts
	_after_change()

func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed:
		return
	var k: int = e.keycode
	var ctrl: bool = e.ctrl_pressed or e.meta_pressed
	var shift: bool = e.shift_pressed
	if ctrl and k == KEY_Z:
		_redo() if shift else _undo()
	elif ctrl and k == KEY_Y:
		_redo()
	elif ctrl and k == KEY_S:
		_save()
	elif ctrl and k == KEY_D:
		_duplicate()
	elif k == KEY_F5:
		_test()
	elif k == KEY_G:
		show_grid = not show_grid
	elif k == KEY_H:
		show_reach = not show_reach
	elif k == KEY_DELETE or k == KEY_BACKSPACE:
		_delete()
	elif k == KEY_Q or k == KEY_E:
		_rotate((-1.0 if k == KEY_Q else 1.0) * (5.0 if shift else 15.0))
	elif k == KEY_MINUS or k == KEY_EQUAL or k == KEY_KP_SUBTRACT or k == KEY_KP_ADD:
		_resize((1.0 if k in [KEY_EQUAL, KEY_KP_ADD] else -1.0) * 4.0, shift)
	elif k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var step := 8.0 if shift else 1.0
		var d: Vector2 = {KEY_LEFT: Vector2(-step, 0), KEY_RIGHT: Vector2(step, 0), KEY_UP: Vector2(0, -step), KEY_DOWN: Vector2(0, step)}[k]
		_nudge(d)
	elif k == KEY_ESCAPE:
		_set_tool("select")
		sel = {}
		_refresh_props()
	else:
		for t in TOOLS:
			if OS.get_keycode_string(k) == t[2]:
				_set_tool(t[0])
				break
	accept_event()

func _nudge(d: Vector2) -> void:
	if sel.is_empty():
		view.fixed_offset += d * 3.0
		return
	_push_undo()
	drag_orig = {"v": (_item() as Variant).duplicate(true)}
	drag_start_plane = Vector2.ZERO
	var keep := snap
	snap = 0.0001
	_drag_to(d)
	snap = keep
	_refresh_props()

func _rotate(deg: float) -> void:
	var it = _item()
	if typeof(it) != TYPE_DICTIONARY or not (it.has("angle") or sel["kind"] == "start"):
		return
	_push_undo()
	it["angle"] = wrapf(float(it.get("angle", 0.0)) + deg, -180.0, 180.0)
	_after_change(true)

func _resize(amount: float, other_axis: bool) -> void:
	var it = _item()
	if typeof(it) != TYPE_DICTIONARY:
		return
	_push_undo()
	if it.has("r"):
		it["r"] = max(4.0, float(it["r"]) + amount * 0.5)
	elif it.get("type", "") == "L":
		var key := "t" if other_axis else "a"
		it[key] = max(8.0, float(it[key]) + amount)
	elif it.has("w"):
		var key := "h" if other_axis else "w"
		it[key] = max(2.0, float(it[key]) + amount)
	elif it.has("len"):
		it["len"] = max(8.0, float(it["len"]) + amount)
	elif it.has("speed"):
		it["speed"] = max(5.0, float(it["speed"]) + amount)
	_after_change(true)

func _delete() -> void:
	if sel.is_empty() or sel["kind"] in ["start", "finish"]:
		return
	if sel["kind"] == "pieces" and level["pieces"].size() <= 1:
		_status("A level needs at least one road piece.")
		return
	_push_undo()
	level[sel["kind"]].remove_at(sel["i"])
	sel = {}
	_after_change(true)

func _duplicate() -> void:
	if sel.is_empty() or sel["kind"] in ["start", "finish"]:
		return
	_push_undo()
	var it = _item()
	var c = it.duplicate(true)
	if typeof(c) == TYPE_ARRAY:
		c = [c[0] + 12.0, c[1] + 12.0]
	elif c.has("path"):
		var pts := []
		for q in c["path"]:
			pts.append([q[0] + 12.0, q[1] + 12.0])
		c["path"] = pts
	else:
		c["x"] = float(c["x"]) + 12.0
		c["y"] = float(c["y"]) + 12.0
	level[sel["kind"]].append(c)
	sel = {"kind": sel["kind"], "i": level[sel["kind"]].size() - 1, "pt": -1}
	_after_change(true)

# --- Properties panel -------------------------------------------------------
func _prop_label(t: String, c := Color("#ffd166"), size := 16) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(228, 0)
	props.add_child(l)

func _num_field(it, key: String, lo: float, hi: float, step := 1.0) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = key
	l.custom_minimum_size = Vector2(70, 0)
	l.add_theme_font_size_override("font_size", 14)
	hb.add_child(l)
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = step
	sp.value = float(it.get(key, 0.0)) if typeof(it) == TYPE_DICTIONARY else float(it[key])
	sp.custom_minimum_size = Vector2(140, 0)
	sp.get_line_edit().add_theme_font_size_override("font_size", 14)
	sp.value_changed.connect(func(v):
		_push_undo()
		it[key] = v
		_after_change())
	hb.add_child(sp)
	props.add_child(hb)

func _bool_field(it: Dictionary, key: String, label: String) -> void:
	var cb := CheckBox.new()
	cb.text = label
	cb.button_pressed = bool(it.get(key, false))
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 14)
	cb.toggled.connect(func(v):
		_push_undo()
		it[key] = v
		_after_change())
	props.add_child(cb)

func _option_field(it: Dictionary, key: String, options: Array, dflt: String, on_change := Callable()) -> void:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 14)
	for o in options:
		ob.add_item(o)
	ob.select(max(0, options.find(str(it.get(key, dflt)))))
	ob.item_selected.connect(func(idx):
		_push_undo()
		it[key] = options[idx]
		if on_change.is_valid():
			on_change.call()
		_after_change(true))
	props.add_child(ob)

func _refresh_props() -> void:
	for c in props.get_children():
		c.queue_free()
	if sel.is_empty():
		_prop_label("Level")
		_prop_label("Click an object to edit it, or pick a tool on the left and click to place.", Color("#c9c6e6"), 13)
		var cb := CheckBox.new()
		cb.text = "Roadworks machine backdrop"
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 14)
		cb.button_pressed = level.get("decor", "") == "machine"
		cb.toggled.connect(func(v):
			_push_undo()
			if v: level["decor"] = "machine"
			else: level.erase("decor")
			_after_change())
		props.add_child(cb)
		_prop_label("Theme", Color("#c9c6e6"), 13)
		_option_field(level, "theme", ["city", "kart", "suburb", "roundabout", "roadworks", "machine"], "city")
		_prop_label("Medal times: gold / silver / bronze (s)", Color("#c9c6e6"), 13)
		if not level.has("targets") or level["targets"].size() != 3:
			level["targets"] = [5.0, 6.0, 8.0]
		var tg: Array = level["targets"]
		for k in 3:
			var sp := SpinBox.new()
			sp.min_value = 0.5
			sp.max_value = 120.0
			sp.step = 0.1
			sp.value = float(tg[k])
			sp.get_line_edit().add_theme_font_size_override("font_size", 14)
			var kk := k
			sp.value_changed.connect(func(v): tg[kk] = v)
			props.add_child(sp)
		_btn(props, "Check level", _show_check, "Look for gaps that are too small or too far to hop")
		var n := "%d road pieces, %d hazards, %d sweepers, %d cones" % [level["pieces"].size(), level["spikes"].size(), level["sweepers"].size(), level["cones"].size()]
		_prop_label(n, Color("#9a98b5"), 13)
		return
	var it = _item()
	var kind: String = sel["kind"]
	match kind:
		"pieces":
			_prop_label("Road piece (%s)" % it.get("type", "rect"))
			_shape_fields(it)
			_prop_label("Style", Color("#c9c6e6"), 13)
			_option_field(it, "style", STYLES, "road")
			_prop_label("Crumbles this many seconds after you touch it (0 = solid)", Color("#c9c6e6"), 13)
			_num_field(it, "crumble", 0, 10, 0.05)
		"boosts":
			_prop_label("Boost strip (a burst of speed for long jumps)")
			_shape_fields(it)
		"spikes":
			var style := str(it.get("style", "spikes"))
			_prop_label("Kerb (low wall)" if style == "kerb" else "Spikes")
			_shape_fields(it)
			if it.get("type", "rect") == "rect":
				_option_field(it, "style", ["spikes", "kerb"], "spikes")
		"sweepers" when it.get("type", "path") == "arm":
			_prop_label("Sweeper arm (rotates round its hub)")
			_num_field(it, "x", -50, 550, 1)
			_num_field(it, "y", -50, 400, 1)
			_num_field(it, "len", 8, 200, 1)
			_num_field(it, "speed", -720, 720, 5)
			_num_field(it, "phase", 0, 1, 0.01)
		"sweepers":
			_prop_label("Sweeper")
			_num_field(it, "speed", 5, 400, 1)
			_num_field(it, "phase", 0, 1, 0.01)
			_bool_field(it, "loop", "Loop path (else ping-pong)")
			_prop_label("%d waypoints. Drag the dots to move them." % it["path"].size(), Color("#c9c6e6"), 13)
			_btn(props, "Add waypoint", func():
				_push_undo()
				var last: Array = it["path"][-1]
				it["path"].append([last[0] + 30.0, last[1]])
				_after_change(true))
			_btn(props, "Remove last waypoint", func():
				if it["path"].size() > 2:
					_push_undo()
					it["path"].pop_back()
					_after_change(true))
		"cones":
			_prop_label("Cone (100 pts)")
			var c: Array = it
			_prop_label("x %.0f   y %.0f  (drag or arrows)" % [c[0], c[1]], Color("#c9c6e6"), 13)
		"start":
			_prop_label("Start")
			_num_field(it, "x", -50, 550, 1)
			_num_field(it, "y", -50, 400, 1)
			_num_field(it, "angle", -180, 180, 5)
		"finish":
			_prop_label("Finish")
			_option_field(it, "style", ["flag", "button"], "flag", func():
				if it["style"] == "button":
					it["type"] = "disc"
					it["r"] = float(it.get("r", 18.0))
				else:
					it["type"] = "rect"
					it["w"] = float(it.get("w", 30.0))
					it["h"] = float(it.get("h", 40.0))
					it["angle"] = float(it.get("angle", 0.0)))
			_shape_fields(it)
		"prompts":
			_prop_label("Hint sign (shows text near it)")
			_num_field(it, "x", -50, 550, 1)
			_num_field(it, "y", -50, 400, 1)
			_num_field(it, "r", 5, 300, 1)
			var le := LineEdit.new()
			le.text = str(it["text"])
			le.add_theme_font_size_override("font_size", 13)
			le.text_changed.connect(func(t): it["text"] = t)
			le.text_submitted.connect(func(_t): grab_focus())
			props.add_child(le)
	if kind != "start" and kind != "finish":
		_btn(props, "Duplicate (Ctrl+D)", _duplicate)
		_btn(props, "Delete (Del)", _delete)

func _shape_fields(it: Dictionary) -> void:
	_num_field(it, "x", -50, 550, 1)
	_num_field(it, "y", -50, 400, 1)
	match str(it.get("type", "rect")):
		"rect":
			_num_field(it, "w", 2, 800, 1)
			_num_field(it, "h", 2, 800, 1)
			_num_field(it, "angle", -180, 180, 1)
		"disc":
			_num_field(it, "r", 2, 300, 1)
		"L":
			_num_field(it, "a", 8, 800, 1)
			_num_field(it, "b", 8, 800, 1)
			_num_field(it, "t", 4, 400, 1)
			_num_field(it, "angle", -180, 180, 1)
			_bool_field(it, "flip", "Mirror")

# --- Overlay drawn inside the pixel view -------------------------------------
func _overlay(ci: CanvasItem) -> void:
	# world bounds and a grid over the visible area (right/middle-drag or arrows pan)
	var fr := PackedVector2Array([Gfx.proj(Vector2(0, 0)), Gfx.proj(Vector2(LevelIO.PLANE_W, 0)), Gfx.proj(Vector2(LevelIO.PLANE_W, LevelIO.PLANE_H)), Gfx.proj(Vector2(0, LevelIO.PLANE_H)), Gfx.proj(Vector2(0, 0))])
	ci.draw_polyline(fr, Color(1, 1, 1, 0.18), 1.0)
	if show_grid:
		var g := 16.0
		var tl := Gfx.unproj(Vector2.ZERO)
		var br := Gfx.unproj(Gfx.VIEW)
		var x := floorf(tl.x / g) * g
		while x <= br.x:
			ci.draw_line(Gfx.proj(Vector2(x, tl.y)), Gfx.proj(Vector2(x, br.y)), Color(1, 1, 1, 0.05))
			x += g
		var y := floorf(tl.y / g) * g
		while y <= br.y:
			ci.draw_line(Gfx.proj(Vector2(tl.x, y)), Gfx.proj(Vector2(br.x, y)), Color(1, 1, 1, 0.05))
			y += g
	# start arrow
	var st := Geom.v(level["start"])
	var ang := deg_to_rad(float(level["start"].get("angle", 0.0)))
	ci.draw_line(Gfx.proj(st), Gfx.proj(st + Vector2.from_angle(ang) * 22.0), Color("#7cff9e"), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([Gfx.proj(st + Vector2.from_angle(ang) * 26.0), Gfx.proj(st + Vector2.from_angle(ang + 2.6) * 6.0 + Vector2.from_angle(ang) * 20.0), Gfx.proj(st + Vector2.from_angle(ang - 2.6) * 6.0 + Vector2.from_angle(ang) * 20.0)]), Color("#7cff9e"))
	# hint signs
	for pr in level["prompts"]:
		var c := Geom.v(pr)
		var ring := Gfx.ppoly(Gfx.ngon(c, float(pr["r"]), 24))
		ring.append(ring[0])
		ci.draw_polyline(ring, Color(1, 0.95, 0.6, 0.25), 1.0)
		ci.draw_rect(Rect2(Gfx.proj(c) - Vector2(3, 6), Vector2(6, 5)), Color("#fff3c4"))
	# sweeper waypoints
	for sw in level["sweepers"]:
		for q in sw.get("path", []):
			ci.draw_rect(Rect2(Gfx.proj(Vector2(q[0], q[1])) - Vector2(2, 2), Vector2(4, 4)), Color("#ffb020"))
	# selection
	if not sel.is_empty():
		var it = _item()
		var col := Color("#5ad1ff")
		match sel["kind"]:
			"cones":
				ci.draw_polyline(_closed(Gfx.ellipse(Vector2(it[0], it[1]), 7.0)), col, 1.0)
			"sweepers" when it.get("type", "path") == "arm":
				ci.draw_polyline(_closed(Gfx.ellipse(Geom.v(it), float(it["len"]), 0.0, 32)), col, 1.0)
			"sweepers":
				for k in it["path"].size():
					var q: Array = it["path"][k]
					var big: bool = sel.get("pt", -1) == k
					ci.draw_rect(Rect2(Gfx.proj(Vector2(q[0], q[1])) - Vector2(3, 3), Vector2(6, 6)), col, big)
			"start":
				ci.draw_polyline(_closed(Gfx.ellipse(st, 9.0)), col, 1.0)
			"prompts":
				ci.draw_polyline(_closed(Gfx.ellipse(Geom.v(it), 8.0)), col, 1.0)
			_:
				ci.draw_polyline(_closed(Gfx.ppoly(Geom.shape_poly(it))), col, 1.0)
				if sel["kind"] == "pieces":
					# how far a full-speed hop can reach from this piece
					var reach := T.MAX_SPEED * T.HOP_TIME
					for ring in Geometry2D.offset_polygon(Geom.shape_poly(it), reach):
						ci.draw_polyline(_closed(Gfx.ppoly(ring)), Color(0.5, 1.0, 0.7, 0.3), 1.0)
	# hop reach rings at the cursor: hop length at top speed (and at a slower 120 u/s)
	if show_reach and tool == "select" and not dragging:
		var full := T.MAX_SPEED * T.HOP_TIME
		var slow := 120.0 * T.HOP_TIME
		ci.draw_polyline(_closed(Gfx.ellipse(mouse_plane, full, 0.0, 48)), Color(0.5, 1.0, 0.7, 0.35), 1.0)
		ci.draw_polyline(_closed(Gfx.ellipse(mouse_plane, slow, 0.0, 48)), Color(0.5, 1.0, 0.7, 0.18), 1.0)
	elif tool != "select":
		var p := _snap(mouse_plane)
		ci.draw_line(Gfx.proj(p) - Vector2(4, 0), Gfx.proj(p) + Vector2(4, 0), Color("#5ad1ff"))
		ci.draw_line(Gfx.proj(p) - Vector2(0, 4), Gfx.proj(p) + Vector2(0, 4), Color("#5ad1ff"))

func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var c := p.duplicate()
	c.append(p[0])
	return c

# --- Files, codes, testing ----------------------------------------------------
func _problems() -> Array:
	var out := []
	var s := Sim.new(level)
	if not s.supported_now():
		out.append("The start is not on road.")
	var fbox := Geom.aabb(Geom.shape_poly(level["finish"]))
	if not s.on_road(fbox.get_center(), 0.0):
		out.append("The finish is not on road.")
	for p in level["pieces"]:
		var b := Geom.aabb(Geom.shape_poly(p))
		if b.position.x < -2 or b.position.y < -2 or b.end.x > LevelIO.PLANE_W + 2 or b.end.y > LevelIO.PLANE_H + 2:
			out.append("Some road is outside the world bounds (0-1200 wide, 0-2000 tall).")
			break
	return out

## Gaps between road pieces: too narrow (looks like a gap but barely matters)
## or too wide (farther than a full-speed hop reaches).
func _check() -> Array:
	var out := _problems()
	var polys := []
	for p in level["pieces"]:
		polys.append(Geom.shape_poly(p))
	var reach := T.MAX_SPEED * T.HOP_TIME
	for i in polys.size():
		var nearest := INF
		for j in polys.size():
			if i == j:
				continue
			var d := _poly_dist(polys[i], polys[j])
			nearest = min(nearest, d)
			if j > i and d > 0.5 and d < 10.0:
				out.append("Pieces %d and %d are only %.0f u apart: widen the gap (14+) or join them." % [i + 1, j + 1, d])
		if polys.size() > 1 and nearest > reach - 8.0:
			out.append("Piece %d is %.0f u from its nearest neighbour: a full-speed hop only reaches about %.0f u." % [i + 1, nearest, reach])
	return out

func _poly_dist(a: PackedVector2Array, b: PackedVector2Array) -> float:
	if not Geometry2D.intersect_polygons(a, b).is_empty():
		return 0.0
	var best := INF
	for p in a:
		best = min(best, Geom.dist_to_poly_edge(p, b))
	for p in b:
		best = min(best, Geom.dist_to_poly_edge(p, a))
	return best

func _show_check() -> void:
	var out := _check()
	if out.is_empty():
		_text_dialog("Check level", "No problems found.", "Start and finish are on road, everything is inside the camera frame, and every gap looks hoppable.", false)
	else:
		_text_dialog("Check level", "%d things to look at:" % out.size(), "\n".join(out), false)

func _state() -> Dictionary:
	return {"level": level.duplicate(true), "path": path, "sel": sel, "undo": undo, "offset": view.fixed_offset}

func _test() -> void:
	var probs := _problems()
	if probs.size() > 0 and probs[0].begins_with("The start"):
		_status("Can't test: " + probs[0])
		return
	main.test_from_editor(level.duplicate(true), _state())

func _new_level() -> void:
	_push_undo()
	level = LevelIO.blank()
	name_edit.text = level["name"]
	sel = {}
	path = ""
	_after_change(true)

func _save() -> void:
	level["name"] = name_edit.text if name_edit.text != "" else "Untitled"
	if str(level.get("id", "")).begins_with("0"):
		level["id"] = ""   # an edited copy of a built-in stage gets its own records
	path = LevelIO.save_user(level)
	var probs := _problems()
	_status("Saved to %s%s" % [ProjectSettings.globalize_path(path), ("   (warning: " + probs[0] + ")") if probs.size() > 0 else ""])

func _export() -> void:
	_save()
	var code := LevelIO.to_code(level)
	DisplayServer.clipboard_set(code)
	_text_dialog("Share code", ("Copied to the clipboard (if your browser blocked that, select the text below and press Ctrl+C). " if OS.has_feature("web") else "Copied to the clipboard. ") + "Paste this code to share \"%s\":" % level["name"], code, false)

func _show_import() -> void:
	_text_dialog("Import level", "Paste a level code (DJK1:...) or level JSON, then press Import.", "", true)

func _text_dialog(title: String, msg: String, body: String, importing: bool) -> void:
	if dialog:
		dialog.queue_free()
	dialog = AcceptDialog.new()
	dialog.title = title
	dialog.size = Vector2i(760, 420)
	var vb := VBoxContainer.new()
	var l := Label.new()
	l.text = msg
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(l)
	var te := TextEdit.new()
	te.text = body
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(720, 300)
	vb.add_child(te)
	dialog.add_child(vb)
	if importing:
		dialog.ok_button_text = "Import"
		dialog.confirmed.connect(func():
			var res := LevelIO.parse_any(te.text)
			if res.has("error"):
				_status("Import failed: " + res["error"])
				return
			_push_undo()
			level = res["level"]
			level["id"] = ""
			name_edit.text = str(level.get("name", ""))
			sel = {}
			path = LevelIO.save_user(level)
			_after_change(true)
			_frame_level()
			_status("Imported \"%s\" and saved it to your levels." % level["name"]))
	else:
		dialog.ok_button_text = "Close"
	add_child(dialog)
	dialog.popup_centered()
	if not importing:
		te.select_all()

func _show_load() -> void:
	if dialog:
		dialog.queue_free()
	dialog = AcceptDialog.new()
	dialog.title = "Load level"
	dialog.ok_button_text = "Cancel"
	dialog.size = Vector2i(520, 460)
	var il := ItemList.new()
	il.custom_minimum_size = Vector2(480, 380)
	var paths := []
	for i in LevelIO.BUILTIN.size():
		var lv := LevelIO.load_builtin(i)
		il.add_item("Stage %d: %s (built-in)" % [i + 1, lv.get("name", "?")])
		paths.append(LevelIO.BUILTIN[i])
	for p in LevelIO.list_bonus():
		il.add_item("Bonus: " + p.get_file())
		paths.append(p)
	for p in LevelIO.list_user():
		il.add_item(p.get_file())
		paths.append(p)
	il.item_activated.connect(func(idx):
		var lv := LevelIO.load_file(paths[idx])
		if lv.is_empty():
			_status("Could not load " + paths[idx])
			return
		_push_undo()
		level = lv
		if str(paths[idx]).begins_with("res://"):
			level["id"] = ""
			level["name"] = str(level["name"]) + " (copy)"
			path = ""
		else:
			path = paths[idx]
		name_edit.text = str(level.get("name", ""))
		sel = {}
		_after_change(true)
		dialog.hide()
		_frame_level()
		_status("Loaded " + str(paths[idx])))
	dialog.add_child(il)
	add_child(dialog)
	dialog.popup_centered()

func _show_help() -> void:
	_text_dialog("Editor help", "How to build and share a level", """BUILDING
- Pick a tool on the left (or press its number key) and click to place.
- Select tool: click to select, drag to move. Sweeper dots move one waypoint.
- Q / E rotate (Shift = 5 degree steps). - / = resize (Shift = other axis).
- Arrow keys nudge (Shift = 8). Hold Alt while dragging to ignore the grid.
- Del deletes, Ctrl+D duplicates, Ctrl+Z / Ctrl+Y undo / redo.
- Right-click or Esc deselects. Right- or middle-drag pans the view (arrow keys
  pan too when nothing is selected). G toggles the grid.
- H toggles the hop-reach rings: the outer ring is how far a hop at top
  speed carries the kart, the inner one is a slower (120 u/s) hop.
- Levels can be up to 1200 x 1200; in play the chase camera follows the kart.

- Sweeper arm (Y) spins round its hub; Boost strip (B) gives a burst of speed.
- Select a road piece to see how far a hop can reach from it (green outline)
  and set "crumble" to make it fall that many seconds after the kart touches it.
- With nothing selected: theme, medal times and the Check level button.

RULES THE GAME USES
- The kart needs road under its footprint; gaps must be hopped.
- Space hops straight ahead at any time. Hop length is speed x 0.33 s:
  about 59 u at top speed, 80 u off a boost strip, less if you brake.
- Spikes and sweepers crash a grounded or low kart. Kerbs are low walls.
- Cones are worth 100 points each. Finish: flag zone or big red button.

TESTING AND SHARING
- F5 tests the level instantly; Esc in the test returns here.
- Save writes a .json file to your levels folder (Open folder shows it).
- Export code copies a DJK1: code to the clipboard. Paste that code (or
  the .json file) to share the level; Import code loads one.
""", false)
