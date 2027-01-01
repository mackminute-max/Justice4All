extends SceneTree
## Saves a picture of every room with all its markers down, to check where they sit.
## xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/scene_shots.gd -- <folder> [b|m|warned]

const Investigation := preload("res://src/investigation/investigation.gd")
const RoomView := preload("res://ui/case/room_view.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[1] if args.size() > 1 else ""
	root.size = Vector2i(1280, 720)
	var inv: RefCounted = Investigation.new({"case": "starlite", "detectives": ["cruz", "price"], "seed": 1, "version": "" if mode == "warned" else mode})
	for id: String in inv.data["items"]:
		inv.marked[id] = true
	for area: String in inv.data["rooms"]:
		if mode == "warned":
			inv.cleaned.append(inv.site_of(area))
		var view := RoomView.new(inv, area, [], inv.data["items"].keys().filter(func(id: String) -> bool: return inv.data["items"][id]["area"] == area), func(id: String) -> String: return id, Callable())
		root.add_child(view)
		for i in 6:
			await process_frame
		root.get_texture().get_image().save_png("%s/%s.png" % [args[0], area])
		view.queue_free()
		await process_frame
	quit()
