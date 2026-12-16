extends SceneTree
## Уточнённый тест простреливания: считаем только настоящие «тонели» —
## пуля жива, побывала центром в твёрдом тайле и вылетела из него живой.


func _initialize() -> void:
	_run()


func _run() -> void:
	var scene: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.phase = "idle"
	var arena = scene.arena
	scene.p1.collision_layer = 0
	scene.p2.collision_layer = 0
	scene.p1.global_position = Vector2(-9000, -9000)
	scene.p2.global_position = Vector2(-9000, -9000)

	var speeds := [940.0, 1600.0, 1250.0, 2400.0]
	for mi in [0, 3]:
		arena.clear_projectiles()
		await process_frame
		arena.build_map(mi)
		await process_frame
		var bullets: Array = []
		var meta: Array = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 777
		for k in 200:
			var c := rng.randi_range(1, arena.cols - 2)
			var r := rng.randi_range(1, arena.rows - 2)
			if not arena._is_standable(c, r):
				continue
			var origin := Vector2((float(c) + 0.5) * 48.0, float(r + 1) * 48.0 - 24.0)
			var dir := Vector2(1, 0) if (k % 2 == 0) else Vector2(-1, 0)
			var spd: float = speeds[k % speeds.size()]
			arena.spawn_bullet(origin, dir, spd, 1, Color("#ffe066"), 5.0)
			bullets.append(arena.projectiles_node.get_child(arena.projectiles_node.get_child_count() - 1))
			meta.append({"speed": spd, "from": origin})
		var tunnel := 0
		var info := ""
		var seen_solid: Array = []
		seen_solid.resize(bullets.size())
		seen_solid.fill(false)
		var leaked_idx: Array = []
		for f in 60:
			await physics_frame
			for i in bullets.size():
				var b = bullets[i]
				if not is_instance_valid(b) or b._dead or b.is_queued_for_deletion():
					continue
				var p: Vector2 = b.global_position
				var bc := int(floor(p.x / 48.0))
				var br := int(floor(p.y / 48.0))
				var solid: bool = arena._tile(bc, br) == 1
				if solid:
					seen_solid[i] = true
				elif seen_solid[i] and not leaked_idx.has(i):
					leaked_idx.append(i)
					tunnel += 1
					if info == "":
						info = "speed=%.0f from=%s now=%s frame=%d" % [float(meta[i]["speed"]), str(meta[i]["from"]), str(p), f]
		print("MAP %d %s: shots=%d tunneled_through_wall=%d %s" % [mi, arena.map_id(), bullets.size(), tunnel, info])
		arena.clear_projectiles()
		await process_frame

	# Сколько пуль умерло «правильно» при выстреле в упор в стену с разного расстояния до стены:
	# ставим стрелка (Origin) на расстоянии d от стены, дуло = origin + 52
	arena.build_map(0)
	await process_frame
	var wall_c := -1
	var wall_r := -1
	for r in range(1, arena.rows - 1):
		for c in range(2, arena.cols - 3):
			if arena._tile(c, r) == 1 and arena._tile(c - 1, r) == 0 and arena._tile(c - 2, r) == 0 and arena._tile(c + 1, r) == 0 and arena._is_standable(c - 1, r) and wall_c < 0:
				wall_c = c
				wall_r = r
	var wall_face_x := float(wall_c) * 48.0
	for gap in [0.0, 10.0, 20.0, 30.0, 40.0, 50.0]:
		var origin := Vector2(wall_face_x - gap, float(wall_r + 1) * 48.0 - 24.0)   # «дуло» на расстоянии gap от стены
		arena.spawn_bullet(origin, Vector2(1, 0), 1600.0, 1, Color("#ffe066"), 5.0)
		var b3 = arena.projectiles_node.get_child(arena.projectiles_node.get_child_count() - 1)
		var died_at := -1.0
		for f in 30:
			await physics_frame
			if not is_instance_valid(b3) or b3._dead or b3.is_queued_for_deletion():
				died_at = b3.global_position.x if is_instance_valid(b3) else -999.0
				break
		var alive: bool = is_instance_valid(b3) and not b3.is_queued_for_deletion() and not b3._dead
		print("MUZZLE gap=%.0f px from wall face: died=%s %s" % [gap, str(not alive), ("at x=%.1f (стена начинается %.1f)" % [died_at, wall_face_x]) if not alive else ("ALIVE at x=%.1f!!" % b3.global_position.x)])
		if alive:
			b3.disable()
			b3.queue_free()
		await physics_frame
	quit()
