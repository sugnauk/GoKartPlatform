extends Control
## One stage: fixed camera, fixed-step sim, HUD, instant retries, results.

const ViewScript := preload("res://scripts/view.gd")
const SCALE := 2.0

var main: Node
var level: Dictionary
var index := -1
var ed_state = null
var key := ""
var sim: Sim
var view: Node2D
var svp: SubViewport

var lbl_name: Label
var lbl_time: Label
var lbl_cones: Label
var lbl_prompt: Label
var lbl_hint: Label
var results: PanelContainer
var floaters: Array = []
var clear_wait := 0.0
var ending := -1.0
var results_shown := false

# scripted playback (verification): per-tick input dicts
var script_inputs: Array = []
var script_tick := 0
var shots: Array = []
var shot_dir := ""
var quit_after := false
var frames_seen := 0

func setup(m: Node, lv: Dictionary, i: int, eds) -> void:
	main = m
	level = lv
	index = i
	ed_state = eds
	key = LevelIO.key_for(lv)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.stretch_shrink = int(SCALE)
	cont.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cont)
	svp = SubViewport.new()
	svp.size = Vector2i(Gfx.VIEW)
	svp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	svp.snap_2d_transforms_to_pixel = true
	svp.snap_2d_vertices_to_pixel = true
	cont.add_child(svp)
	view = ViewScript.new()
	svp.add_child(view)
	sim = Sim.new(level)
	view.set_sim(sim)
	_build_hud()
	_load_script()
	Engine.physics_ticks_per_second = 120

func _label(txt: String, size: int, pos: Vector2, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = txt
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("#0d0b16"))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l

func _build_hud() -> void:
	var title := str(level.get("name", "Custom"))
	if index >= 0:
		title = "%d  %s" % [index + 1, title]
	lbl_name = _label(title, 20, Vector2(16, 8), Color("#ffd166"))
	lbl_time = _label("0:00.00", 26, Vector2(16, 30))
	lbl_cones = _label("", 22, Vector2(1000, 10), Color("#ff9a3c"))
	lbl_cones.size = Vector2(264, 30)
	lbl_cones.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_prompt = _label("", 24, Vector2(0, 6), Color("#fff3c4"))
	lbl_prompt.size = Vector2(1280, 40)
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var back := "Esc: editor" if ed_state != null else "Esc: menu"
	lbl_hint = _label("R / (Y): retry    %s" % back, 16, Vector2(16, 692), Color("#9a98b5"))

func _fmt(t: float) -> String:
	var m := int(t / 60.0)
	return "%d:%05.2f" % [m, t - m * 60.0]

# ---------------------------------------------------------------------------
func _gather() -> Dictionary:
	if not script_inputs.is_empty() or main.args.has("replay"):
		var inp: Dictionary = script_inputs[script_tick] if script_tick < script_inputs.size() else {}
		script_tick += 1
		return inp
	return {
		"steer": Input.get_axis("steer_left", "steer_right"),
		"throttle": Input.get_action_strength("accelerate"),
		"brake": Input.get_action_strength("brake"),
		"drift": Input.is_action_pressed("drift"),
		"jump": Input.is_action_pressed("jump"),
	}

func _physics_process(_delta: float) -> void:
	if results_shown:
		return
	if Input.is_action_just_pressed("retry"):
		_retry()
		return
	if Input.is_action_just_pressed("menu_back"):
		_leave()
		return
	if ending >= 0.0:
		_ending_step()
		sim.step({})
		return
	sim.step(_gather())
	_handle_events()
	if (sim.state == Sim.CRASHED and sim.fail_time >= T.CRASH_DELAY) or (sim.state == Sim.FELL and sim.fail_time >= T.FALL_DELAY):
		_retry()
	elif sim.state == Sim.CLEARED:
		clear_wait += 1.0 / 120.0
		if level.get("decor", "") == "machine" and ending < 0.0:
			ending = 0.0
		elif clear_wait > 0.45 and ending < 0.0:
			_show_results()
	_check_shots()

func _retry() -> void:
	sim.reset()
	view.particles.clear()
	view.machine_state = 0.0
	view.button_press = 0.0
	ending = -1.0
	clear_wait = 0.0
	script_tick = 0
	for f in floaters:
		f[0].queue_free()
	floaters.clear()

func _leave() -> void:
	Sfx.set_engine(false, 0, false)
	if ed_state != null:
		main.show_editor(ed_state)
	elif index >= 0:
		main.show_select()
	else:
		main.show_custom()

func _handle_events() -> void:
	for ev in sim.events:
		match ev[0]:
			"drift":
				Sfx.play("skid", randf_range(0.9, 1.1))
				view.burst(sim.pos - sim.forward() * 5.0, 0.0, 4, Color("#b9b5c9"), 30.0, 20.0)
			"hop":
				Sfx.play("hop")
				view.burst(sim.pos - sim.forward() * 5.0, 0.0, 5, Color("#d9d4e8"), 40.0, 30.0)
			"land":
				Sfx.play("land")
				view.burst(sim.pos, 0.0, 6, Color("#a7a3b8"), 50.0, 25.0)
			"cone":
				Sfx.play("cone", randf_range(0.95, 1.08))
				_floater("+100", ev[1])
				view.burst(ev[1], 4.0, 6, Color("#ff8a2a"), 50.0, 60.0)
			"crash":
				Sfx.play("crash")
				view.flash = 1.0
				view.burst(sim.pos, 3.0, 14, Color("#ffd166"), 90.0, 90.0)
			"fall":
				Sfx.play("fall")
			"clear":
				Sfx.play("clear")
				view.burst(sim.pos, 2.0, 16, Color("#ffd166"), 80.0, 100.0)

func _floater(txt: String, p: Vector2) -> void:
	var l := _label(txt, 22, Gfx.proj(p, 14.0) * SCALE - Vector2(24, 20), Color("#ffb347"))
	floaters.append([l, 0.0])

func _process(delta: float) -> void:
	lbl_time.text = _fmt(sim.time)
	var tot := sim.cones_total()
	lbl_cones.text = ("Cones %d/%d   %d pts" % [sim.cones_hit, tot, sim.score]) if tot > 0 else ""
	var prompt := ""
	if sim.state == Sim.READY:
		prompt = "Accelerate to start   (W / RT)"
	if sim.state <= Sim.RUNNING:
		for pr in level.get("prompts", []):
			if sim.pos.distance_to(Geom.v(pr)) < float(pr["r"]):
				prompt = str(pr["text"])
	if sim.state == Sim.CRASHED:
		prompt = "CRUNCH!"
	elif sim.state == Sim.FELL:
		prompt = "Whoops - no road there!"
	lbl_prompt.text = prompt
	for f in floaters:
		f[1] += delta
		f[0].position.y -= 40.0 * delta
		f[0].modulate.a = clampf(1.2 - f[1] * 1.5, 0.0, 1.0)
	for f in floaters.filter(func(x): return x[1] > 0.9):
		f[0].queue_free()
	floaters = floaters.filter(func(x): return x[1] <= 0.9)
	Sfx.set_engine(sim.state == Sim.RUNNING, sim.speed() / T.MAX_SPEED, sim.airborne)
	if results_shown:
		if Input.is_action_just_pressed("retry"):
			_close_results()
			_retry()
		elif Input.is_action_just_pressed("menu_back"):
			_leave()
		elif Input.is_action_just_pressed("menu_ok"):
			_next()

# --- Stage 6 payoff: the kart lands on the emergency stop ---------------
func _ending_step() -> void:
	ending += 1.0 / 120.0
	view.button_press = clampf(ending / 0.15, 0.0, 1.0)
	if absf(ending - 0.15) < 0.005:
		Sfx.play("clank")
		Sfx.play("powerdown")
		view.flash = 0.6
	if ending > 0.2:
		view.machine_state = clampf((ending - 0.2) / 1.4, 0.0, 1.0)
		if int(ending * 120.0) % 9 == 0 and ending < 1.6:
			view.burst(Vector2(randf_range(220, 420), randf_range(-40, 0)), 60.0, 6, Color("#ffcf5a"), 70.0, 50.0)
	if ending > 1.9:
		ending = -2.0
		_show_results()

# --- Results ----------------------------------------------------------------
func _show_results() -> void:
	Sfx.set_engine(false, 0, false)
	results_shown = true
	var rec := {}
	if ed_state == null:
		rec = Save.record_clear(key, sim.time, sim.score, sim.cones_hit, sim.cones_total())
	var best := Save.get_best(key)
	results = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1b1830ee")
	sb.border_color = Color("#ffd166")
	sb.set_border_width_all(3)
	sb.set_content_margin_all(24)
	results.add_theme_stylebox_override("panel", sb)
	results.position = Vector2(400, 170)
	results.custom_minimum_size = Vector2(480, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	results.add_child(vb)
	var head := "STAGE CLEAR!" if index != LevelIO.BUILTIN.size() - 1 else "MACHINE STOPPED!"
	_rl(vb, head, 34, Color("#ffd166"))
	_rl(vb, "Time   %s%s" % [_fmt(sim.time), "   NEW BEST!" if rec.get("new_time", false) and not rec.get("first", false) else ""], 26, Color.WHITE)
	_rl(vb, "Points %d%s" % [sim.score, "   NEW BEST!" if rec.get("new_score", false) else ""], 26, Color.WHITE)
	_rl(vb, "Cones  %d / %d" % [sim.cones_hit, sim.cones_total()], 26, Color("#ff9a3c"))
	if not best.is_empty():
		_rl(vb, "Best time %s   Best points %d (%d/%d cones)" % [_fmt(best["time"]), best["score"], best["cones"], best["cones_total"]], 18, Color("#b6b3d6"))
	var nxt := "Next stage" if index >= 0 and index < LevelIO.BUILTIN.size() - 1 else ("Back to editor" if ed_state != null else "Continue")
	_rl(vb, "", 8, Color.WHITE)
	_rl(vb, "Enter / Space / (A):  %s" % nxt, 20, Color("#fff3c4"))
	_rl(vb, "R / (Y):  Replay        Esc / (B):  %s" % ("Editor" if ed_state != null else "Stage select"), 20, Color("#fff3c4"))
	add_child(results)

func _rl(vb: VBoxContainer, t: String, s: int, c: Color) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", s)
	l.add_theme_color_override("font_color", c)
	vb.add_child(l)

func _close_results() -> void:
	results_shown = false
	if results:
		results.queue_free()
		results = null

func _next() -> void:
	if ed_state != null:
		main.show_editor(ed_state)
	elif index >= 0:
		main.after_stage(index)
	else:
		main.show_custom()

# --- Scripted playback for verification ------------------------------------
func _load_script() -> void:
	var a: Dictionary = main.args
	if a.has("replay") and index >= 0:
		var sol := Solutions.load_all()
		var name: String = LevelIO.BUILTIN[index].get_file().get_basename()
		var which := str(a.get("line", "main"))
		if sol.has(name) and sol[name].has(which):
			script_inputs = Solutions.expand(sol[name][which])
	if a.has("shots"):
		for s in str(a["shots"]).split(","):
			shots.append(int(s))
		shot_dir = str(a.get("out", "user://shots"))
		DirAccess.make_dir_recursive_absolute(shot_dir)
		quit_after = true

func _check_shots() -> void:
	if shots.is_empty():
		return
	frames_seen += 1
	if frames_seen < 20:
		return
	if sim.tick >= shots[0] or (sim.is_over() and clear_wait > 0.2):
		var t: int = shots.pop_front()
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var name: String = LevelIO.BUILTIN[index].get_file().get_basename() if index >= 0 else "custom"
		img.save_png("%s/%s_%04d.png" % [shot_dir, name, t])
		if shots.is_empty() and quit_after:
			get_tree().quit()

