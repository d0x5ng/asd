extends SceneTree
## Проверка: влияет ли monitorable=false на обнаружение CharacterBody2D (игрока) и StaticBody2D.


func _initialize() -> void:
	_run()


func _make(layer: int, mask: int, monitorable: bool, parent: Node, pos: Vector2) -> Area2D:
	var a := Area2D.new()
	a.collision_layer = layer
	a.collision_mask = mask
	a.monitoring = true
	a.monitorable = monitorable
	var cs := CollisionShape2D.new()
	var circ := CircleShape2D.new()
	circ.radius = 5.0
	cs.shape = circ
	a.add_child(cs)
	parent.add_child(a)
	a.global_position = pos
	return a


func _run() -> void:
	var scene: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.phase = "idle"
	var arena = scene.arena
	arena.build_map(0)
	await physics_frame
	await physics_frame
	var p = scene.p1
	print("p1 layer=%d alive=%s pos=%s" % [p.collision_layer, str(p.alive), str(p.global_position)])
	var pt: Vector2 = p.global_position
	var a1 := _make(0, 4, false, arena, pt)
	var a2 := _make(0, 4, true, arena, pt)
	var a3 := _make(8, 5, false, arena, pt)
	var a4 := _make(8, 5, true, arena, pt)
	for i in 4:
		await physics_frame
	for pair in [["mask4 mon=false", a1], ["mask4 mon=true", a2], ["mask5 mon=false", a3], ["mask5 mon=true", a4]]:
		print("%-18s overlap=%s" % [pair[0], str((pair[1] as Area2D).get_overlapping_bodies())])

	# и настоящий BouncePad: упадёт ли игрок на него и отскочит ли
	var pad_scene = load("res://scripts/BouncePad.gd")
	print("BouncePad script loaded: ", pad_scene != null)
	quit()
