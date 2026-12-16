extends Area2D
class_name BouncePad
## Батут: подбрасывает игрока вверх, когда тот ПРИЗЕМЛЯЕТСЯ НА НЕГО СВЕРХУ
## (падает на площадку или наступает на неё). Если игрок просто пролетает сквозь
## батут снизу вверх (прыжок/подъём), срабатывания нет — проверяются скорость
## (не летит вверх) и положение (центр игрока выше опорной поверхности батута).
##
## • Урона не наносит, работает для обоих игроков, пули сквозь него летят свободно
##   (Area2D со слоем 0, маска — только слой игроков).
## • Сила подбрасывания настраивается: setup(force) / bounce_force (px/с, вверх).
##   Высота подъёма = force² / (2·g), при force 1250 и g 1500 это ≈ 520 px (≈ 11 клеток).
## • Батут ставится на опорную поверхность: origin узла = точка на полу/платформе.
## • Визуал процедурный (пиксель-арт, тёмный контур): металлическое основание, жёлтая
##   пружина, красно-белый мат; при срабатывании мат сжимается и пружинит обратно,
##   над батутом мигают шевроны-стрелки вверх.

const DEFAULT_FORCE := 1250.0
const PAD_HALF_W := 32.0            # полуширина мата
const TRIGGER_HALF_W := 34.0        # полуширина зоны срабатывания
const TRIGGER_HEIGHT := 30.0
const COOLDOWN := 0.16
const ANIM_TIME := 0.30

const OUTLINE := Color("#140f0c")
const METAL := Color("#5b6674")
const METAL_HI := Color("#9aa6b4")
const METAL_DK := Color("#3a4250")
const SPRING_HI := Color("#ffe066")
const SPRING_LO := Color("#f0a93a")
const MAT := Color("#ff4d6d")
const MAT_HI := Color("#ff9ab0")
const MAT_DK := Color("#a82845")
const MAT_STRIPE := Color("#fff4dc")
const CHEVRON := Color("#ffe066")

var bounce_force := DEFAULT_FORCE
var _cooldown := 0.0
var _anim := -1.0            # 0..1 — идёт анимация сжатия/отскока, < 0 — покой
var _t := 0.0
var _blink_step := -1
var _shape: CollisionShape2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4          # только игроки (слой 3)
	monitoring = true
	monitorable = false
	var rect := RectangleShape2D.new()
	rect.size = Vector2(TRIGGER_HALF_W * 2.0, TRIGGER_HEIGHT)
	_shape = CollisionShape2D.new()
	_shape.shape = rect
	_shape.position = Vector2(0.0, -TRIGGER_HEIGHT * 0.5 + 3.0)   # зона над матом и чуть внутри него
	add_child(_shape)


## Настройка после создания: сила подбрасывания (px/с).
func setup(force: float = DEFAULT_FORCE) -> void:
	bounce_force = force


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown > 0.0:
		return
	for body in get_overlapping_bodies():
		var p := body as Player
		if p == null or not p.alive:
			continue
		if not _can_bounce(p):
			continue
		p.bounce(bounce_force)
		_cooldown = COOLDOWN
		_anim = 0.0
		queue_redraw()
		break


## Срабатывание только при касании сверху: игрок не летит вверх и его центр выше площадки.
func _can_bounce(p: Player) -> bool:
	if p.velocity.y < -60.0:
		return false
	if p.global_position.y > global_position.y - 2.0:
		return false
	if absf(p.global_position.x - global_position.x) > TRIGGER_HALF_W + 18.0:
		return false
	return true


func _process(delta: float) -> void:
	_t += delta
	var need_redraw := false
	if _anim >= 0.0:
		_anim += delta / ANIM_TIME
		if _anim >= 1.0:
			_anim = -1.0
		need_redraw = true
	# мигание шевронов: 3 шага в секунду
	var step := int(_t * 3.0) % 4
	if step != _blink_step:
		_blink_step = step
		need_redraw = true
	if need_redraw:
		queue_redraw()


func _draw() -> void:
	var a := 0.0
	var push := 0.0
	if _anim >= 0.0:
		a = clampf(_anim, 0.0, 1.0)
		# сначала мат уходит вниз (сжатие пружины), затем пружинит вверх и затухает
		push = sin(a * PI * 2.0) * (1.0 - a) * 8.0

	var base_top := -8.0
	var spring_h := 16.0
	var mat_bottom := base_top - spring_h + push
	var mat_top := mat_bottom - 10.0

	# 1) основание: металлическая плита с тёмным контуром
	draw_rect(Rect2(-34.0, -12.0, 68.0, 14.0), OUTLINE)
	draw_rect(Rect2(-30.0, -8.0, 60.0, 8.0), METAL)
	draw_rect(Rect2(-30.0, -8.0, 60.0, 2.0), METAL_HI)
	draw_rect(Rect2(-26.0, -3.0, 7.0, 3.0), METAL_DK)
	draw_rect(Rect2(19.0, -3.0, 7.0, 3.0), METAL_DK)
	# заклёпки
	draw_rect(Rect2(-27.0, -6.0, 3.0, 3.0), METAL_HI)
	draw_rect(Rect2(24.0, -6.0, 3.0, 3.0), METAL_HI)

	# 2) пружина: 4 витка-перекладины (зигзаг) от основания до мата
	var bars := 4
	for j in bars:
		var t := (float(j) + 0.5) / float(bars)
		var by := base_top + (mat_bottom - base_top) * t
		var bw := 26.0 if j % 2 == 0 else 16.0
		draw_rect(Rect2(-bw * 0.5 - 2.0, by - 4.0, bw + 4.0, 6.0), OUTLINE)
		draw_rect(Rect2(-bw * 0.5, by - 2.0, bw, 2.0), SPRING_HI if j % 2 == 0 else SPRING_LO)

	# 3) мат: красно-белый с бликом и тёмным контуром
	draw_rect(Rect2(-PAD_HALF_W - 2.0, mat_top - 2.0, PAD_HALF_W * 2.0 + 4.0, 14.0), OUTLINE)
	draw_rect(Rect2(-PAD_HALF_W, mat_top, PAD_HALF_W * 2.0, 10.0), MAT)
	draw_rect(Rect2(-PAD_HALF_W, mat_top, PAD_HALF_W * 2.0, 3.0), MAT_HI)
	draw_rect(Rect2(-PAD_HALF_W, mat_top + 8.0, PAD_HALF_W * 2.0, 2.0), MAT_DK)
	for k in 4:
		draw_rect(Rect2(-26.0 + float(k) * 16.0, mat_top + 3.0, 6.0, 5.0), MAT_STRIPE)

	# 4) подсказка: мигающие шевроны вверх над матом
	var glow_tab := [0.25, 0.6, 0.95, 0.6]
	var glow: float = glow_tab[posmod(_blink_step, 4)]
	for k in 2:
		var cy := mat_top - 14.0 - float(k) * 10.0
		var ca: float = glow * (1.0 - float(k) * 0.32)
		var cc := Color(CHEVRON.r, CHEVRON.g, CHEVRON.b, ca)
		draw_rect(Rect2(-2.0, cy - 4.0, 4.0, 4.0), cc)
		draw_rect(Rect2(-6.0, cy, 4.0, 4.0), cc)
		draw_rect(Rect2(2.0, cy, 4.0, 4.0), cc)

	# 5) вспышка-кольцо в момент срабатывания
	if _anim >= 0.0 and a < 0.45:
		var grow: float = a / 0.45 * 26.0
		var ra: float = (1.0 - a / 0.45) * 0.75
		draw_rect(Rect2(-PAD_HALF_W - grow, mat_top - grow * 0.6, (PAD_HALF_W + grow) * 2.0, 10.0 + grow * 1.2), Color(1.0, 0.92, 0.6, ra), false, 3.0)
