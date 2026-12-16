extends Camera2D
class_name CameraController
## Камера боя (отдельный Camera2D внутри Main, HUD — в своём CanvasLayer).
## Два режима, переключаются клавишей G (действие "toggle_camera", см. Main.gd):
##   • обычный — держит в кадре обоих игроков, плавно ездит за серединой между ними
##     и подбирает зум (1.0 … min_zoom), чтобы оба помещались в «безопасную зону»
##     экрана без полос, занятых HUD;
##   • обзор всей арены — зум равен fit_zoom (в мире видна вся карта целиком),
##     камера стоит в центре арены. Работает в любой момент раунда.
## Переход между режимами плавный (тот же экспоненциальный сглаживатель).

signal overview_changed(on: bool)

var target_a: Node2D
var target_b: Node2D
var world := Rect2(0.0, 0.0, 3072.0, 1440.0)
var view := Vector2(1280.0, 720.0)
var min_zoom := 0.44
## Запас вокруг игроков, чтобы они не липли к краям безопасной зоны.
var padding := Vector2(300.0, 240.0)
var smooth := 7.0
## Отступы под HUD (экрана, px): сверху — панели и бейдж, снизу — карточки способностей.
var hud_top := 52.0
var hud_bottom := 44.0
var hud_side := 6.0
## true — включён обзор всей арены (клавиша G).
var overview := false

var _pos := Vector2.ZERO
var _zoom := 1.0
var _shake := 0.0

const SHAKE_DECAY := 30.0


func setup(a: Node2D, b: Node2D, world_rect: Rect2, view_size: Vector2) -> void:
	target_a = a
	target_b = b
	view = view_size
	set_world(world_rect)
	snap()


## Размеры мира могли смениться (другая карта) — обновляем лимиты и минимальный зум.
func set_world(world_rect: Rect2) -> void:
	world = world_rect
	limit_left = int(world.position.x)
	limit_top = int(world.position.y)
	limit_right = int(world.end.x)
	limit_bottom = int(world.end.y)
	min_zoom = maxf(0.44, fit_zoom())


## Зум, при котором вся арена видна целиком (режим обзора).
func fit_zoom() -> float:
	if world.size.x <= 0.0 or world.size.y <= 0.0:
		return 1.0
	return minf(view.x / world.size.x, view.y / world.size.y)


## Переключить «обычный вид ↔ обзор всей арены». Возвращает новое состояние.
func toggle_overview() -> bool:
	overview = not overview
	overview_changed.emit(overview)
	return overview


func set_overview(on: bool) -> void:
	if overview == on:
		return
	overview = on
	overview_changed.emit(overview)


## Мгновенно поставить камеру в целевое положение (старт раунда).
func snap() -> void:
	var t := _target()
	_pos = t[0]
	_zoom = t[1]
	position = _pos
	zoom = Vector2(_zoom, _zoom)


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## Размер безопасной зоны кадра (без полос HUD).
func safe_size() -> Vector2:
	return Vector2(maxf(160.0, view.x - hud_side * 2.0), maxf(120.0, view.y - hud_top - hud_bottom))


func _target() -> Array:
	if overview:
		return [world.get_center(), fit_zoom()]
	if target_a == null or target_b == null or not is_instance_valid(target_a) or not is_instance_valid(target_b):
		return [world.get_center(), 1.0]
	var pa: Vector2 = target_a.global_position
	var pb: Vector2 = target_b.global_position
	var mid: Vector2 = (pa + pb) * 0.5
	var span: Vector2 = (pa - pb).abs() + padding
	var safe := safe_size()
	# зум подбираем так, чтобы игроки с запасом влезли именно в безопасную зону
	var zx: float = safe.x / maxf(span.x, safe.x)
	var zy: float = safe.y / maxf(span.y, safe.y)
	var z: float = clampf(minf(zx, zy), min_zoom, 1.0)
	# смещение центра кадра: середина безопасной зоны не совпадает с центром экрана
	var bias := Vector2(0.0, (hud_top - hud_bottom) * 0.5)
	return [mid - bias / z, z]


func _process(delta: float) -> void:
	if target_a == null:
		return
	var t := _target()
	var k: float = 1.0 - exp(-smooth * delta)
	_pos = _pos.lerp(t[0] as Vector2, k)
	_zoom = lerpf(_zoom, float(t[1]), k)

	var offset := Vector2.ZERO
	if _shake > 0.05:
		_shake = maxf(0.0, _shake - SHAKE_DECAY * delta)
		offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake)) / maxf(_zoom, 0.4)
	else:
		_shake = 0.0

	position = _pos + offset
	zoom = Vector2(_zoom, _zoom)
