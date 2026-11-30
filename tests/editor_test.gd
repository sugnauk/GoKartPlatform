extends SceneTree
## Drives the real editor UI: builds a small level with mouse clicks and keys,
## exports a share code, re-imports it and checks the bot can clear it.
## Run (needs a display): godot --path . -s tests/editor_test.gd
var fails := 0

func check(c: bool, w: String) -> void:
	print(("  ok   " if c else "  FAIL ") + w)
	if not c: fails += 1

func click(plane: Vector2) -> void:
	var sp := Gfx.proj(plane) * 2.0
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = sp
		e.global_position = sp
		Input.parse_input_event(e)
		await process_frame

func key(code: int, shift := false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.shift_pressed = shift
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.show_editor({})
	for i in 5: await process_frame
	var ed = main.current
	ed.view.fixed_offset = Vector2.ZERO   # the classic framing the click positions below assume
	await process_frame
	await process_frame
	ed.grab_focus()
	# blank level: strip at (150,300) 200x40, start (80,300), finish (230,300)
	await key(KEY_2)                       # road strip tool
	await click(Vector2(336, 300))          # second strip after a gap
	check(ed.level["pieces"].size() == 2, "Clicking with the road tool places a strip")
	await key(KEY_EQUAL); await key(KEY_EQUAL)   # widen it a little
	check(is_equal_approx(float(ed.level["pieces"][1]["w"]), 108.0), "= widens the selected strip")
	await key(KEY_F)                        # finish tool
	await click(Vector2(372, 300))
	check(absf(float(ed.level["finish"]["x"]) - 372) < 3, "Finish moved by clicking")
	await key(KEY_9)                        # cone tool
	await click(Vector2(140, 300))
	await key(KEY_1)
	check(ed.level["cones"].size() == 1, "Cone placed")
	# select the finish and nudge it with an arrow key
	await click(Vector2(372, 300))
	var fx := float(ed.level["finish"]["x"])
	await key(KEY_RIGHT, true)
	check(is_equal_approx(float(ed.level["finish"]["x"]), fx + 8.0), "Shift+Right nudges the selection by 8")
	await key(KEY_Z, false)  # (plain Z does nothing)
	var e := InputEventKey.new()
	e.keycode = KEY_Z; e.ctrl_pressed = true; e.pressed = true
	Input.parse_input_event(e); await process_frame
	e = e.duplicate(); e.pressed = false; Input.parse_input_event(e); await process_frame
	check(is_equal_approx(float(ed.level["finish"]["x"]), fx), "Ctrl+Z undoes the nudge")
	ed.name_edit.text = "Editor Test Gap"
	ed.level["name"] = "Editor Test Gap"
	var code := LevelIO.to_code(ed.level)
	check(code.begins_with("DJK1:") and code.length() < 2000, "Export produces a compact share code (%d chars)" % code.length())
	var back := LevelIO.parse_any(code)
	check(back.has("level") and back["level"]["pieces"].size() == 2, "The share code imports back")
	var r := Bot.run(back["level"], [{"go": [236, 300]}, {"drift": 1, "to": 6, "queue": -1}, {"drift": -1, "to": -4, "hop": false}, {"go": [400, 300]}])
	check(r["state"] == Sim.CLEARED, "The editor-built level is clearable (%.2f s, %d/%d cones)" % [r["time"], r["cones"], r["total"]])
	await RenderingServer.frame_post_draw
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	root.get_texture().get_image().save_png(out + "/editor_test.png")
	print("%s" % ("EDITOR TEST PASSED" if fails == 0 else "EDITOR TEST FAILED (%d)" % fails))
	quit(fails)
