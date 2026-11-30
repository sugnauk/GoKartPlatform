extends Node
## Player options, saved to user://options.cfg and applied on change.

const PATH := "user://options.cfg"
const KART_COLORS := [
	["Teal", Color("#1fb5ad")], ["Tomato", Color("#e5533d")], ["Sky", Color("#4f8fe6")],
	["Lime", Color("#8fd13f")], ["Grape", Color("#9b59d0")], ["Gold", Color("#e8b630")],
]
const FREE_COLORS := 3            # the rest unlock by collecting every cone
const REBINDABLE := ["steer_left", "steer_right", "accelerate", "brake", "drift", "jump", "retry"]

var cfg := ConfigFile.new()
var defaults := {
	"camera": "climb",    # climb (upright, scrolls with the kart) / chase (turns with the kart) / fixed
	"preview": "on",      # takeoff preview: on / early (stages 1-2 and the editor) / off
	"shake": true,
	"hitstop": true,
	"music": 0.6,
	"sfx": 0.9,
	"colorblind": false,
	"ghost": true,
	"assist": false,      # wider grace windows + 85% game speed (records are not saved)
	"kart_color": 0,
}
var music_bus := -1
var sfx_bus := -1

func _ready() -> void:
	cfg.load(PATH)
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Music")
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "SFX")
	music_bus = AudioServer.get_bus_index("Music")
	sfx_bus = AudioServer.get_bus_index("SFX")
	apply()

func get_opt(k: String):
	return cfg.get_value("options", k, defaults.get(k))

func set_opt(k: String, v) -> void:
	cfg.set_value("options", k, v)
	cfg.save(PATH)
	apply()

func apply() -> void:
	AudioServer.set_bus_volume_db(music_bus, linear_to_db(max(0.0001, float(get_opt("music")))))
	AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(max(0.0001, float(get_opt("sfx")))))
	var assist: bool = get_opt("assist")
	T.JUMP_BUFFER_TICKS = 10 if assist else 7
	T.COYOTE_TICKS = 9 if assist else 6
	T.EDGE_TOLERANCE = 3.0 if assist else 2.0
	T.LAND_ASSIST = 9.0 if assist else 6.0
	Engine.time_scale = 0.85 if assist else 1.0
	apply_binds()

func kart_color() -> Color:
	var i := clampi(int(get_opt("kart_color")), 0, KART_COLORS.size() - 1)
	if i >= FREE_COLORS and not Save.get_flag("all_cones", false):
		i = 0
	return KART_COLORS[i][1]

func preview_for(index: int, from_editor: bool) -> bool:
	match str(get_opt("preview")):
		"on": return true
		"off": return false
	return from_editor or (index >= 0 and index < 2)

# --- Key remapping ------------------------------------------------------------
## Stores one keyboard key and one pad button per action; these replace the
## first keyboard / pad-button binding of that action.
func set_bind(action: String, ev: InputEvent) -> void:
	var kind := "key" if ev is InputEventKey else "pad"
	var val: int = ev.physical_keycode if ev is InputEventKey else ev.button_index
	if ev is InputEventKey and val == 0:
		val = ev.keycode
	cfg.set_value("binds", "%s/%s" % [action, kind], val)
	cfg.save(PATH)
	apply_binds()

func reset_binds() -> void:
	if cfg.has_section("binds"):
		cfg.erase_section("binds")
	cfg.save(PATH)
	var m := get_tree().root.get_node_or_null("Main")
	if m:
		m._setup_input()
	apply_binds()

func apply_binds() -> void:
	for action in REBINDABLE:
		if not InputMap.has_action(action):
			continue
		for kind in ["key", "pad"]:
			if not cfg.has_section_key("binds", "%s/%s" % [action, kind]):
				continue
			var v = cfg.get_value("binds", "%s/%s" % [action, kind])
			for ev in InputMap.action_get_events(action):
				if (kind == "key" and ev is InputEventKey) or (kind == "pad" and ev is InputEventJoypadButton):
					InputMap.action_erase_event(action, ev)
					break
			var ne: InputEvent
			if kind == "key":
				ne = InputEventKey.new()
				ne.physical_keycode = int(v)
			else:
				ne = InputEventJoypadButton.new()
				ne.button_index = int(v)
			InputMap.action_add_event(action, ne)

func bind_label(action: String) -> String:
	var parts := []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var code: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
			parts.append(OS.get_keycode_string(code))
		elif ev is InputEventJoypadButton:
			parts.append("Pad %d" % ev.button_index)
		elif ev is InputEventJoypadMotion:
			parts.append("Axis %d%s" % [ev.axis, "+" if ev.axis_value > 0 else "-"])
	return ", ".join(parts)
