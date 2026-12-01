extends SceneTree
## Dev tool: which sweeper phases let a stage's bot plan clear?  -- <level id> <sweeper index>
## Prints a 20-step strip (# clears, . fails) for that sweeper's phase, others unchanged.
func _init():
	var a := OS.get_cmdline_user_args()
	var lv := LevelIO.load_file("res://levels/%s.json" % a[0])
	var plans = JSON.parse_string(FileAccess.open("res://tests/plans.json", FileAccess.READ).get_as_text())
	var k := int(a[1])
	var strip := ""
	for n in 20:
		var l2: Dictionary = lv.duplicate(true)
		l2["sweepers"][k]["phase"] = n / 20.0
		strip += "#" if Bot.run(l2, plans[a[0]]["main"])["state"] == Sim.CLEARED else "."
	print("sweeper %d phases 0..0.95: %s" % [k, strip])
	quit()
