extends Control
## Short story beats: intro, the reveal of the broken roads, and the ending.

const Menus := preload("res://scripts/menus.gd")

var id := ""
var then: Callable
var t := 0.0
var beats: Array = []      # [start_time, caption, level_index, action]
var beat := -1
var view: Node2D
var holder: Control
var caption: Label
var hint: Label

func setup(story_id: String, done: Callable) -> void:
	id = story_id
	then = done

func _ready() -> void:
	Music.play_theme("title")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder = Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	var bar := ColorRect.new()
	bar.color = Color(0.05, 0.04, 0.1, 0.8)
	bar.position = Vector2(0, 560)
	bar.size = Vector2(1280, 160)
	add_child(bar)
	caption = Menus._label(self, "", 28, Color("#fff3c4"), Vector2(60, 580))
	caption.size = Vector2(1160, 100)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint = Menus._label(self, "Space / Enter / (A): continue", 16, Color("#9a98b5"), Vector2(1000, 690))
	match id:
		"intro":
			beats = [
				[0.0, "Saturday. Last lap at the local kart track. You're leading... and going far too fast for the final corner.", 0, ""],
				[3.2, "Take it anyway. Hold DRIFT and steer to slide, and tap JUMP mid-slide.", 0, ""],
			]
		"reveal":
			beats = [
				[0.0, "You hop the kerb and win by a mile. Then the ground starts to rumble...", 0, "rumble"],
				[2.2, "THE GRAND STRAIGHTENER:  \"BENDS ARE INEFFICIENT. ALL ROADS WILL NOW BE STRAIGHT.\"", 0, "machine"],
				[5.0, "It rips up every bend on Earth, then starts on whole towns. Only scraps of road are left.", 1, "crack"],
				[8.0, "Its road sweepers still do their rounds. Drift-hop the broken roads to its controls and hit the big red button!", 2, ""],
			]
		"ending":
			beats = [
				[0.0, "CLUNK.  The Grand Straightener lets out a long, sad beep and powers down.", 5, "stop"],
				[3.0, "The broken roads bend themselves back together. The sweepers park neatly.", 3, "assemble"],
				[6.0, "THE ROADS ARE SAFE... ISH.  Thanks for playing DRIFT HOP!", 0, ""],
			]

func _show(i: int) -> void:
	beat = i
	var b: Array = beats[i]
	caption.text = b[1]
	for c in holder.get_children():
		c.queue_free()
	var w := Menus.world(LevelIO.load_builtin(b[2]))
	holder.add_child(w[0])
	view = w[1]
	match b[3]:
		"rumble":
			Sfx.play("rumble")
			view.shake = 1.0
		"machine":
			view.force_machine = true
			view.machine_offset = Vector2(0, -160)
			Sfx.play("rumble")
		"crack":
			view.flash = 1.0
			view.shake = 1.0
			view.force_machine = true
			Sfx.play("clank")
			Sfx.play("crash")
		"stop":
			view.force_machine = true
			view.machine_state = 0.0
			Sfx.play("powerdown")
		"assemble":
			view.assemble = 0.0
			Sfx.play("rumble")

func _process(delta: float) -> void:
	t += delta
	var want := 0
	for i in beats.size():
		if t >= beats[i][0]:
			want = i
	if want != beat:
		_show(want)
	if view and beat >= 0:
		match beats[beat][3]:
			"machine":
				view.machine_offset.y = lerpf(-160.0, 0.0, clampf((t - beats[beat][0]) / 1.5, 0, 1))
				view.shake = 0.4
			"stop":
				view.machine_state = clampf((t - beats[beat][0]) / 1.6, 0, 1)
			"assemble":
				view.assemble = clampf((t - beats[beat][0]) / 1.8, 0, 1)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("menu_ok") or e.is_action_pressed("jump"):
		get_viewport().set_input_as_handled()
		if beat < beats.size() - 1:
			t = beats[beat + 1][0]
		else:
			then.call()
	elif e.is_action_pressed("menu_back"):
		get_viewport().set_input_as_handled()
		then.call()
