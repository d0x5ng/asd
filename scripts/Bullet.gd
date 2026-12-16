extends Area2D
class_name Bullet
## Пуля: летит по прямой, при попадании в игрока вызывает take_hit(), в стену — исчезает.

signal hit_player(player_id: int)

var velocity := Vector2.ZERO
var shooter_id := 0
var color := Color("#ffe066")
var radius := 5.0
var life := 2.5
var bounds := Rect2(-200.0, -200.0, 4000.0, 2600.0)   # мир арены (ставит Arena при спавне)
var _dead := false


func _ready() -> void:
	collision_layer = 8      # слой 4 — пули
	collision_mask = 1 | 4   # мир (слой 1) + игроки (слой 3)
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)


func setup(start_pos: Vector2, dir: Vector2, speed: float, owner_id: int, col: Color, rad: float = 5.0) -> void:
	position = start_pos
	velocity = dir.normalized() * speed
	shooter_id = owner_id
	color = col
	radius = rad
	rotation = velocity.angle()
	queue_redraw()


## Безопасно «выключить» пулю (можно вызывать из физического колбэка).
func disable() -> void:
	_dead = true
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	var motion := velocity * delta
	var from := global_position
	var to := from + motion

	# Raycast against solid walls (layer 1) to prevent tunneling through colliders.
	var space := get_world_2d().direct_space_state
	if space:
		var query := PhysicsRayQueryParameters2D.create(from, to, 1)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit["collider"] is StaticBody2D:
			global_position = hit["position"]
			_dead = true
			queue_free()
			return

	global_position = to
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	# Вылет за пределы карты
	if bounds.size.x > 0.0 and not bounds.has_point(global_position):
		queue_free()


func _on_body_entered(body: Node) -> void:
	if _dead:
		return
	if body is Player:
		var target := body as Player
		if target.player_id == shooter_id or not target.alive:
			return   # своя пуля или труп — пролетаем
		_dead = true
		target.take_hit(shooter_id)
		hit_player.emit(target.player_id)
		queue_free()
		return
	# любое статичное тело на слое 1: земля, стены, стена способности
	if body is StaticBody2D:
		_dead = true
		queue_free()


func _draw() -> void:
	# хвост
	draw_rect(Rect2(-radius * 3.0, -radius * 0.32, radius * 2.4, radius * 0.64), Color(color.r, color.g, color.b, 0.45))
	# ядро
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius * 0.5, Color(1, 1, 1, 0.9))
