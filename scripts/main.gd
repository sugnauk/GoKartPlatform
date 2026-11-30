extends Control
## Scene flow: title -> story -> stages -> results; stage select, custom levels, editor.

const PlayScene := preload("res://scripts/play.gd")
const EditorScene := preload("res://scripts/editor.gd")
const StoryScene := preload("res://scripts/story.gd")
const Menus := preload("res://scripts/menus.gd")

var current: Node
var ui_theme := Theme.new()
var args := {}
var deaths := {}   # level key -> deaths this session

func _init() -> void:
	_setup_input()

func _ready() -> void:
	Options.apply_binds()
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	ui_theme.default_font_size = 22
	if args.has("snap"):
		_snap_later(int(args["snap"]), str(args.get("out", "user://shots")))
	if args.has("stage"):
		var i := int(args["stage"]) - 1
		play_builtin(i)
	elif args.has("editor"):
		var st := {}
		if args.has("edit"):
			st = {"level": LevelIO.load_file(args["edit"])}
		show_editor(st)
	elif args.has("options"):
		show_options()
	elif args.has("select"):
		show_select()
	elif args.has("story"):
		show_story(args["story"], show_title)
	else:
		show_title()

func _swap(n: Node) -> void:
	if current:
		current.queue_free()
	current = n
	if n is Control:
		n.theme = ui_theme
	add_child(n)

func show_title() -> void:
	_swap(Menus.title(self))

func show_select() -> void:
	_swap(Menus.stage_select(self))

func show_options() -> void:
	_swap(Menus.options(self))

func show_custom() -> void:
	_swap(Menus.custom_list(self))

func start_story() -> void:
	if Save.get_flag("seen_intro", false):
		play_builtin(0)
		return
	Save.set_flag("seen_intro", true)
	show_story("intro", func(): play_builtin(0))

func show_story(id: String, then: Callable) -> void:
	var s := StoryScene.new()
	s.setup(id, then)
	_swap(s)

func play_builtin(i: int) -> void:
	var lv := LevelIO.load_builtin(i)
	var p := PlayScene.new()
	p.setup(self, lv, i, null)
	_swap(p)

func play_custom(lv: Dictionary) -> void:
	var p := PlayScene.new()
	p.setup(self, lv, -1, null)
	_swap(p)

func test_from_editor(lv: Dictionary, ed_state: Dictionary) -> void:
	var p := PlayScene.new()
	p.setup(self, lv, -1, ed_state)
	_swap(p)

func show_editor(state: Dictionary) -> void:
	var e := EditorScene.new()
	e.setup(self, state)
	_swap(e)

## Called when a stage is cleared and the player chooses "next".
func after_stage(i: int) -> void:
	if i == 0 and not Save.get_flag("seen_reveal", false):
		Save.set_flag("seen_reveal", true)
		show_story("reveal", func(): play_builtin(1))
	elif i >= 0 and i < LevelIO.BUILTIN.size() - 1:
		play_builtin(i + 1)
	elif i == LevelIO.BUILTIN.size() - 1:
		show_story("ending", show_select)
	else:
		show_select()

func unlocked(i: int) -> bool:
	if i == 0:
		return true
	var prev := LevelIO.load_builtin(i - 1)
	return Save.is_cleared(LevelIO.key_for(prev))

# ---------------------------------------------------------------------------
func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e

func _btn(b: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e

func _axis(ax: int, dir: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = ax
	e.axis_value = dir
	return e

func _setup_input() -> void:
	var map := {
		"steer_left": [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0), _btn(JOY_BUTTON_DPAD_LEFT)],
		"steer_right": [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0), _btn(JOY_BUTTON_DPAD_RIGHT)],
		"accelerate": [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"brake": [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"drift": [_key(KEY_SHIFT), _btn(JOY_BUTTON_RIGHT_SHOULDER)],
		"jump": [_key(KEY_SPACE), _btn(JOY_BUTTON_A)],
		"retry": [_key(KEY_R), _btn(JOY_BUTTON_Y)],
		"menu_back": [_key(KEY_ESCAPE), _btn(JOY_BUTTON_B), _btn(JOY_BUTTON_START)],
		"menu_ok": [_key(KEY_ENTER), _key(KEY_KP_ENTER), _key(KEY_SPACE), _btn(JOY_BUTTON_A)],
	}
	for action in map:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, 0.2)
		for ev in map[action]:
			InputMap.action_add_event(action, ev)

func _snap_later(frames: int, out: String) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	var name := str(args.get("name", "screen"))
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	get_tree().quit()
