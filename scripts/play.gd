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

# feel / retry loop
var hitstop := 0
var attempt_inputs: Array = []
var attempts: Array = []          # input lists of this session's attempts (for the replay)
var ghost: Sim                    # best clear, raced as a translucent kart
var ghost_inputs: Array = []
var ghost_tick := 0
var replay: Array = []            # Sims replaying every attempt after a clear
var replay_tick := 0
var lbl_deaths: Label
var speed_bg: ColorRect
var speed_fill: ColorRect
var speed_mark: ColorRect
var lbl_speed: Label
var assist := false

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
	view.use_cache = str(Options.get_opt("camera")) != "chase"
	svp.add_child(view)
	sim = Sim.new(level)
	view.set_sim(sim)
	view.preview_on = Options.preview_for(index, ed_state != null)
	var cam := str(Options.get_opt("camera"))
	view.chase = cam == "chase"
	view.climb = cam == "climb"
	view.snap_camera()
	view.kart_body = Options.kart_color()
	assist = Options.get_opt("assist")
	_build_hud()
	_load_script()
	_load_ghost()
	Music.play_theme(str(level.get("theme", "kart")))
	perf_on = main.args.has("perf")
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
	# speed meter: fills to top speed, then turns gold as drifting builds extra speed
	speed_bg = ColorRect.new()
	speed_bg.color = Color(0.05, 0.04, 0.1, 0.7)
	speed_bg.position = Vector2(16, 656)
	speed_bg.size = Vector2(220, 14)
	add_child(speed_bg)
	speed_fill = ColorRect.new()
	speed_fill.position = Vector2(18, 658)
	speed_fill.size = Vector2(0, 10)
	add_child(speed_fill)
	speed_mark = ColorRect.new()
	speed_mark.color = Color(1, 1, 1, 0.6)
	speed_mark.size = Vector2(2, 14)
	speed_mark.position = Vector2(16 + 216.0 / T.DRIFT_MAX_FRAC, 656)
	add_child(speed_mark)
	lbl_speed = _label("", 16, Vector2(244, 650), Color("#cfe9ff"))
	lbl_deaths = _label("", 18, Vector2(1000, 38), Color("#b6b3d6"))
	lbl_deaths.size = Vector2(264, 24)
	lbl_deaths.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
		_step_replay()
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
	if hitstop > 0:
		hitstop -= 1
		return
	var was_running := sim.state == Sim.RUNNING or sim.state == Sim.READY
	var inp := _gather()
	sim.step(inp)
	if sim.started and was_running:
		attempt_inputs.append(inp)
	if ghost and sim.started:
		if ghost_tick < ghost_inputs.size():
			ghost.step(ghost_inputs[ghost_tick])
		else:
			ghost.step({})
		ghost_tick += 1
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
	if sim.started and not attempt_inputs.is_empty() and attempts.size() < 50:
		attempts.append(attempt_inputs)
	attempt_inputs = []
	if ghost:
		ghost.reset()
		ghost_tick = 0
	replay.clear()
	view.ghosts = [ghost] if ghost else []
	hitstop = 0
	sim.reset()
	view.snap_camera()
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
	Sfx.set_drift(false, 0.0)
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
			"drift_flip":
				Sfx.play("skid", randf_range(1.05, 1.2))
				view.burst(sim.pos - sim.forward() * 5.0, 0.0, 5, Color("#d9d6e6"), 35.0, 20.0)
			"hop":
				Sfx.play("hop")
				view.burst(sim.pos - sim.forward() * 5.0, 0.0, 5, Color("#d9d4e8"), 40.0, 30.0)
			"land":
				Sfx.play("land")
				view.squash = 0.14
				if Options.get_opt("shake"):
					view.shake = max(view.shake, 0.12)
				view.burst(sim.pos, 0.0, 8, Color("#a7a3b8"), 55.0, 25.0)
			"edge_land":
				Sfx.play("land_edge")
			"turbo":
				Sfx.play("turbo")
				view.burst(sim.pos - sim.forward() * 6.0, 2.0, 8, Color("#ffb020"), 60.0, 30.0)
			"bump":
				Sfx.play("bump")
			"crumble_start":
				Sfx.play("bump", 0.6)
			"crumble":
				Sfx.play("clank", 0.7)
				view.burst(ev[1], -2.0, 12, Color("#5d5147"), 60.0, 20.0)
			"cone":
				# no simulation pause here: the timer must keep real time
				view.flash = max(view.flash, 0.15)
				Sfx.play("cone", randf_range(0.92, 1.12))
				_floater("+100", ev[1])
				view.burst(ev[1], 4.0, 6, Color("#ff8a2a"), 50.0, 60.0)
			"crash":
				Sfx.play("crash")
				view.flash = 1.0
				_count_death()
				if Options.get_opt("hitstop"):
					hitstop = 6
				if Options.get_opt("shake"):
					view.shake = 0.5
				view.burst(sim.pos, 3.0, 14, Color("#ffd166"), 90.0, 90.0)
			"fall":
				Sfx.play("fall")
				_count_death()
			"clear":
				Sfx.play("clear")
				view.burst(sim.pos, 2.0, 16, Color("#ffd166"), 80.0, 100.0)

func _floater(txt: String, p: Vector2) -> void:
	var l := _label(txt, 22, Gfx.proj(p, 14.0) * SCALE - Vector2(24, 20), Color("#ffb347"))
	floaters.append([l, 0.0])

# --- Performance probe (--perf): frame cost and real vs simulated time -----------
var perf_frames: Array = []
var perf_real := 0.0
var perf_on := false
var slow_note: Label
var real_since_start := 0.0

func _perf(delta: float) -> void:
	if sim.state == Sim.RUNNING:
		real_since_start += delta
	if not perf_on:
		return
	if sim.started and sim.state == Sim.RUNNING:
		perf_frames.append(delta)
		perf_real += delta
	if sim.state == Sim.CLEARED or (sim.is_over() and perf_frames.size() > 0):
		var n := perf_frames.size()
		var worst := 0.0
		var total := 0.0
		for f in perf_frames:
			worst = max(worst, f)
			total += f
		print("PERF stage=%d frames=%d avg_ms=%.1f worst_ms=%.1f real=%.2f sim=%.2f ratio=%.3f" % [index + 1, n, 1000.0 * total / max(n, 1), worst * 1000.0, perf_real, sim.time, sim.time / max(perf_real, 0.001)])
		get_tree().quit()

func _process(delta: float) -> void:
	_perf(delta)
	lbl_time.text = _fmt(sim.time)
	var frac: float = clampf(sim.speed() / (T.MAX_SPEED * T.DRIFT_MAX_FRAC), 0.0, 1.0)
	speed_fill.size.x = 216.0 * frac
	var over := sim.speed() > T.MAX_SPEED + 1.0
	speed_fill.color = Color("#ffd166") if over else Color("#4fd1c5")
	lbl_speed.text = ("BOOST %d" % int(sim.speed())) if over else ("%d" % int(sim.speed()))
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
	var d: int = main.deaths.get(key, 0)
	lbl_deaths.text = ("Deaths %d" % d) if d > 0 else ""
	var slip := 0.0
	if sim.drifting:
		slip = clampf(absf(wrapf(sim.heading - sim.vel.angle(), -PI, PI)) / 0.8, 0.0, 1.0)
	Sfx.set_drift(sim.drifting and sim.state == Sim.RUNNING and hitstop == 0, slip)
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
func _count_death() -> void:
	main.deaths[key] = int(main.deaths.get(key, 0)) + 1

func _show_results() -> void:
	Sfx.set_engine(false, 0, false)
	Sfx.set_drift(false, 0.0)
	results_shown = true
	var rec := {}
	var prev_best := Save.get_best(key)
	if ed_state == null and not assist:
		rec = Save.record_clear(key, sim.time, sim.score, sim.cones_hit, sim.cones_total())
		if prev_best.is_empty() or sim.time < float(prev_best["time"]):
			_save_ghost()
		_check_all_cones()
	var best := Save.get_best(key)
	if attempt_inputs.size() > 0 and attempts.size() < 50:
		attempts.append(attempt_inputs)
	attempt_inputs = []
	_start_replay()
	results = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1b1830ee")
	sb.border_color = Color("#ffd166")
	sb.set_border_width_all(3)
	sb.set_content_margin_all(24)
	results.add_theme_stylebox_override("panel", sb)
	results.position = Vector2(780, 90)
	results.custom_minimum_size = Vector2(470, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	results.add_child(vb)
	var head := "STAGE CLEAR!" if index != LevelIO.BUILTIN.size() - 1 else "MACHINE STOPPED!"
	_rl(vb, head, 34, Color("#ffd166"))
	_rl(vb, "Time   %s%s" % [_fmt(sim.time), "   NEW BEST!" if rec.get("new_time", false) and not rec.get("first", false) else ""], 26, Color.WHITE)
	_rl(vb, "Points %d%s" % [sim.score, "   NEW BEST!" if rec.get("new_score", false) else ""], 26, Color.WHITE)
	_rl(vb, "Cones  %d / %d" % [sim.cones_hit, sim.cones_total()], 26, Color("#ff9a3c"))
	var medal := LevelIO.medal(level, sim.time)
	if medal > 0:
		_rl(vb, "%s MEDAL" % LevelIO.MEDALS[medal], 26, LevelIO.MEDAL_COLORS[medal])
	var targets: Array = level.get("targets", [])
	if targets.size() == 3:
		_rl(vb, "Gold %s  Silver %s  Bronze %s" % [_fmt(targets[0]), _fmt(targets[1]), _fmt(targets[2])], 16, Color("#b6b3d6"))
	var d: int = main.deaths.get(key, 0)
	_rl(vb, "Deaths this visit: %d%s" % [d, "   (assist on: records not saved)" if assist else ""], 18, Color("#b6b3d6"))
	if replay.size() > 1:
		_rl(vb, "Replaying all %d attempts..." % replay.size(), 16, Color("#9fe0ff"))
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

# --- Ghosts and the every-attempt replay --------------------------------------
func _ghost_path() -> String:
	return "user://ghosts/%s.json" % key

func _load_ghost() -> void:
	view.ghosts = []
	if ed_state != null or assist or not Options.get_opt("ghost") or main.args.has("replay"):
		return
	var f := FileAccess.open(_ghost_path(), FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY or not d.has("inputs"):
		return
	ghost_inputs = Solutions.expand(d["inputs"])
	ghost = Sim.new(level)
	view.ghosts = [ghost]

func _save_ghost() -> void:
	DirAccess.make_dir_recursive_absolute("user://ghosts")
	var f := FileAccess.open(_ghost_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"time": sim.time, "inputs": Bot.compress(attempt_inputs)}))

func _check_all_cones() -> void:
	for i in LevelIO.BUILTIN.size():
		var lv := LevelIO.load_builtin(i)
		var b := Save.get_best(LevelIO.key_for(lv))
		if b.is_empty() or int(b["cones"]) < lv.get("cones", []).size():
			return
	if not Save.get_flag("all_cones", false):
		Save.set_flag("all_cones", true)
		_floater("ALL CONES! Bonus stage and kart colours unlocked", sim.pos)

func _start_replay() -> void:
	replay.clear()
	if attempts.size() < 2:
		view.ghosts = []
		return
	for a in attempts:
		replay.append(Sim.new(level))
	replay_tick = 0
	view.ghosts = replay
	view.ghost_alpha = 0.32

func _step_replay() -> void:
	if replay.is_empty():
		return
	var any := false
	for k in replay.size():
		var a: Array = attempts[k]
		var r: Sim = replay[k]
		if replay_tick < a.size():
			r.step(a[replay_tick])
			any = true
		elif r.is_over():
			r.step({})
	replay_tick += 1
	if not any and replay_tick > 60:
		for r in replay:
			r.reset()
		replay_tick = 0

func _close_results() -> void:
	results_shown = false
	view.ghost_alpha = 0.38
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

