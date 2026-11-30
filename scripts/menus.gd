extends RefCounted
## Title, stage select and custom level screens (built in code).

const ViewScript := preload("res://scripts/view.gd")

static func world(lv: Dictionary) -> Array:
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.stretch_shrink = 2
	cont.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var svp := SubViewport.new()
	svp.size = Vector2i(Gfx.VIEW)
	cont.add_child(svp)
	var v: Node2D = ViewScript.new()
	svp.add_child(v)
	var s := Sim.new(lv)
	v.set_sim(s)
	return [cont, v, s]

static func _root() -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

static func _label(parent: Node, text: String, size: int, color: Color, pos := Vector2.ZERO) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("#0d0b16"))
	l.add_theme_constant_override("outline_size", 8)
	l.position = pos
	parent.add_child(l)
	return l

static func _button(parent: Node, text: String, cb: Callable, enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(420, 44)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		Sfx.play("ui")
		cb.call())
	parent.add_child(b)
	return b

static func _dim(parent: Node) -> void:
	var r := ColorRect.new()
	r.color = Color(0.05, 0.04, 0.1, 0.55)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)

static func _panel(parent: Node, pos: Vector2) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.position = pos
	vb.add_theme_constant_override("separation", 8)
	parent.add_child(vb)
	return vb

class BackHandler extends Node:
	var cb: Callable
	func _unhandled_input(e: InputEvent) -> void:
		if e.is_action_pressed("menu_back"):
			get_viewport().set_input_as_handled()
			cb.call()

static func _on_back(parent: Node, cb: Callable) -> void:
	var h := BackHandler.new()
	h.cb = cb
	parent.add_child(h)

static func title(main: Node) -> Control:
	var root := _root()
	var w := world(LevelIO.load_builtin(0))
	root.add_child(w[0])
	_dim(root)
	_label(root, "DRIFT HOP", 72, Color("#ffd166"), Vector2(80, 70))
	_label(root, "a go-kart that can only jump mid-drift", 24, Color("#e0dcff"), Vector2(86, 160))
	var vb := _panel(root, Vector2(80, 250))
	var first := _button(vb, "Play", func(): main.start_story())
	_button(vb, "Stage select", func(): main.show_select())
	_button(vb, "Custom levels", func(): main.show_custom())
	_button(vb, "Level editor", func(): main.show_editor({}))
	_button(vb, "Options", func(): main.show_options())
	if not OS.has_feature("web"):
		_button(vb, "Quit", func(): main.get_tree().quit())
	_label(root, "Steer A/D   Accelerate W   Brake S   Drift Shift   Jump Space   Retry R\nPad: stick, RT, LT, RB, (A), (Y)", 18, Color("#9a98b5"), Vector2(80, 620))
	first.call_deferred("grab_focus")
	Music.play_theme("title")
	return root

static func _fmt(t: float) -> String:
	if t == INF:
		return "--"
	var m := int(t / 60.0)
	return "%d:%05.2f" % [m, t - m * 60.0]

static func stage_select(main: Node) -> Control:
	var root := _root()
	var w := world(LevelIO.load_builtin(3))
	root.add_child(w[0])
	_dim(root)
	_label(root, "STAGE SELECT", 44, Color("#ffd166"), Vector2(80, 50))
	var vb := _panel(root, Vector2(80, 130))
	var first: Button = null
	for i in LevelIO.BUILTIN.size():
		var lv := LevelIO.load_builtin(i)
		var ok: bool = main.unlocked(i)
		var best := Save.get_best(LevelIO.key_for(lv))
		var txt := "%d  %s" % [i + 1, lv.get("name", "?")]
		if not ok:
			txt += "   (locked)"
		elif not best.is_empty():
			txt += "    best %s   %d pts (%d/%d)" % [_fmt(best["time"]), best["score"], best["cones"], best["cones_total"]]
			var m := LevelIO.medal(lv, float(best["time"]))
			if m > 0:
				txt += "   " + LevelIO.MEDALS[m]
		var idx := i
		var b := _button(vb, txt, func(): main.play_builtin(idx), ok)
		b.custom_minimum_size = Vector2(900, 44)
		if first == null and ok:
			first = b
	var bonus_ok: bool = Save.get_flag("all_cones", false)
	var bonus := LevelIO.load_file(LevelIO.BONUS_STAGE)
	if not bonus.is_empty():
		var bt := "★  Bonus: %s" % bonus.get("name", "?")
		var bb := Save.get_best(LevelIO.key_for(bonus))
		if not bonus_ok:
			bt += "   (collect every cone in stages 1-6)"
		elif not bb.is_empty():
			bt += "    best %s   %d pts" % [_fmt(bb["time"]), bb["score"]]
		var b2 := _button(vb, bt, func(): main.play_custom(bonus), bonus_ok)
		b2.custom_minimum_size = Vector2(900, 44)
	_button(vb, "Back", func(): main.show_title())
	_on_back(root, func(): main.show_title())
	if first:
		first.call_deferred("grab_focus")
	return root

# --- Options --------------------------------------------------------------
static func _cycle(parent: Node, label: String, key: String, values: Array, names: Array) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(620, 40)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var refresh := func():
		var v = Options.get_opt(key)
		var i := values.find(v)
		b.text = "%s:  %s" % [label, names[max(0, i)]]
	refresh.call()
	b.pressed.connect(func():
		var i := values.find(Options.get_opt(key))
		Options.set_opt(key, values[(i + 1) % values.size()])
		Sfx.play("ui")
		refresh.call())
	parent.add_child(b)
	return b

static func _slider(parent: Node, label: String, key: String) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(200, 0)
	hb.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(Options.get_opt(key))
	s.custom_minimum_size = Vector2(400, 30)
	s.value_changed.connect(func(v): Options.set_opt(key, v))
	hb.add_child(s)
	parent.add_child(hb)

class Rebinder extends Node:
	var action := ""
	var kind := ""
	var done: Callable
	func _input(e: InputEvent) -> void:
		if action == "":
			return
		var ok: bool = (kind == "key" and e is InputEventKey and e.pressed) or (kind == "pad" and e is InputEventJoypadButton and e.pressed)
		if ok:
			get_viewport().set_input_as_handled()
			if not (e is InputEventKey and e.keycode == KEY_ESCAPE):
				Options.set_bind(action, e)
			action = ""
			done.call()

static func options(main: Node) -> Control:
	var root := _root()
	var bg := ColorRect.new()
	bg.color = Color("#17142a")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_label(root, "OPTIONS", 44, Color("#ffd166"), Vector2(80, 30))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(80, 100)
	scroll.size = Vector2(1140, 560)
	root.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	scroll.add_child(vb)
	var first := _cycle(vb, "Camera", "camera", ["climb", "chase", "fixed"], ["Climb (upright, scrolls with you)", "Chase (turns with the kart)", "Fixed (no scrolling)"])
	_cycle(vb, "Takeoff preview", "preview", ["early", "on", "off"], ["Stages 1-2 and editor", "Always", "Off"])
	_cycle(vb, "Assist (wider timing, 85% speed, no records)", "assist", [false, true], ["Off", "On"])
	_cycle(vb, "Screen shake", "shake", [true, false], ["On", "Off"])
	_cycle(vb, "Hit-stop on cones and crashes", "hitstop", [true, false], ["On", "Off"])
	_cycle(vb, "Best-time ghost", "ghost", [true, false], ["On", "Off"])
	_cycle(vb, "Colour-blind hazard outlines", "colorblind", [false, true], ["Off", "On"])
	var colours := []
	var cnames := []
	for i in Options.KART_COLORS.size():
		if i < Options.FREE_COLORS or Save.get_flag("all_cones", false):
			colours.append(i)
			cnames.append(Options.KART_COLORS[i][0])
	if colours.size() < Options.KART_COLORS.size():
		cnames[cnames.size() - 1] += "   (more colours: collect every cone)"
	_cycle(vb, "Kart colour", "kart_color", colours, cnames)
	_slider(vb, "Music volume", "music")
	_slider(vb, "Effects volume", "sfx")
	var hdr := Label.new()
	hdr.text = "Controls (press a button, then the new key or pad button; Esc cancels)"
	hdr.add_theme_color_override("font_color", Color("#ffd166"))
	vb.add_child(hdr)
	var rb := Rebinder.new()
	root.add_child(rb)
	for action in Options.REBINDABLE:
		var hb := HBoxContainer.new()
		var l := Label.new()
		l.custom_minimum_size = Vector2(520, 0)
		l.add_theme_font_size_override("font_size", 18)
		var refresh := func(): l.text = "%s:  %s" % [action.capitalize(), Options.bind_label(action)]
		refresh.call()
		hb.add_child(l)
		for kind in ["key", "pad"]:
			var b := Button.new()
			b.text = "Set key" if kind == "key" else "Set pad"
			b.pressed.connect(func():
				b.text = "Press..."
				rb.action = action
				rb.kind = kind
				rb.done = func():
					b.text = "Set key" if kind == "key" else "Set pad"
					refresh.call())
			hb.add_child(b)
		vb.add_child(hb)
	_button(vb, "Reset controls to defaults", func(): Options.reset_binds(); main.show_options())
	_button(vb, "Back", func(): main.show_title())
	_on_back(root, func(): main.show_title())
	first.call_deferred("grab_focus")
	return root

static func custom_list(main: Node) -> Control:
	var root := _root()
	var bg := ColorRect.new()
	bg.color = Color("#17142a")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_label(root, "CUSTOM LEVELS", 44, Color("#ffd166"), Vector2(80, 50))
	_label(root, "Levels saved or imported in the editor live in: " + ProjectSettings.globalize_path(LevelIO.USER_DIR), 16, Color("#9a98b5"), Vector2(80, 105))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(80, 140)
	scroll.size = Vector2(1100, 440)
	root.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)
	var first: Button = null
	for path in LevelIO.list_bonus() + LevelIO.list_user():
		var lv := LevelIO.load_file(path)
		if lv.is_empty():
			continue
		var best := Save.get_best(LevelIO.key_for(lv))
		var txt := ("Bonus: " if path.begins_with("res://") else "") + str(lv.get("name", path.get_file()))
		if not best.is_empty():
			txt += "    best %s   %d pts" % [_fmt(best["time"]), best["score"]]
		var b := _button(vb, txt, func(): main.play_custom(lv))
		b.custom_minimum_size = Vector2(760, 44)
		if first == null:
			first = b
	if first == null:
		_label(vb, "No custom levels yet. Build one in the Level editor, or import a code there.", 20, Color("#e0dcff"))
	var hb := HBoxContainer.new()
	hb.position = Vector2(80, 620)
	root.add_child(hb)
	var bk := _button(hb, "Back", func(): main.show_title())
	bk.custom_minimum_size = Vector2(200, 44)
	var ed := _button(hb, "Level editor", func(): main.show_editor({}))
	ed.custom_minimum_size = Vector2(240, 44)
	_on_back(root, func(): main.show_title())
	(first if first else bk).call_deferred("grab_focus")
	return root
