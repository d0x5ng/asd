extends CharacterBody2D
class_name Player
## Капибара-боец: движение, прыжки, стрельба, статусы способностей, отрисовка пиксель-арт тела.

signal died(player_id: int)
signal shield_changed(player_id: int, active: bool)
signal weapon_changed(player_id: int)

const SPEED := 280.0
const SPRINT_MULT := 1.5
const SLOW_MULT := 0.5
const JUMP_VELOCITY := -620.0
const AIR_JUMP_MULT := 0.92
const GRAVITY := 1500.0
const MAX_FALL_SPEED := 1200.0
const COYOTE_TIME := 0.09
const JUMP_BUFFER := 0.10
const DROP_THROUGH_TIME := 0.28
const PICKUP_RANGE := 78.0
const HALF_HEIGHT := 32.0

const DEFAULT_WEAPON: Dictionary = {
	"id": "pistol_base",
	"sprite": "pistol",
	"title": "Пистолет",
	"pellets": 1,
	"spread": 1.5,
	"speed": 900.0,
	"cooldown": 0.30,
	"ammo": -1,               # -1 = бесконечный боезапас
	"color": Color("#ffe066"),
	"radius": 5.0,
}

@onready var abilities: AbilityManager = $AbilityManager

var player_id := 1
var arena                 # Arena (без жёсткой типизации — чтобы не было циклической зависимости классов)
var opponent: Player
var action_prefix := "p1_"

var alive := true
var control_enabled := false

var facing := 1
var statuses := {"sprint": 0.0, "slow": 0.0, "double_jump": 0.0, "invincible": 0.0}
var has_shield := false

var weapon: Dictionary = DEFAULT_WEAPON
var ammo := -1
var shoot_timer := 0.0
var flash_timer := 0.0
var recoil := 0.0
var weapon_anim_t := 0.0

var air_jumps_left := 0
var coyote_timer := 0.0
var jump_buffer := 0.0
var drop_timer := 0.0
var walk_phase := 0.0
var _last_visual_key := -1


func _ready() -> void:
	collision_layer = 4          # слой 3 — игроки
	collision_mask = 1 | 2       # мир (слой 1) + односторонние платформы (слой 2)
	add_to_group("players")


func setup(id: int, arena_ref, enemy: Player, key_labels: Array, ability_actions: Array) -> void:
	player_id = id
	arena = arena_ref
	opponent = enemy
	action_prefix = "p%d_" % id
	abilities.setup(self, opponent, key_labels, ability_actions)


func reset_for_round(spawn_pos: Vector2) -> void:
	alive = true
	control_enabled = false
	collision_layer = 4
	global_position = spawn_pos
	velocity = Vector2.ZERO
	facing = 1 if player_id == 1 else -1
	has_shield = false
	for key in statuses.keys():
		statuses[key] = 0.0
	air_jumps_left = 0
	coyote_timer = 0.0
	jump_buffer = 0.0
	shoot_timer = 0.0
	drop_timer = 0.0
	flash_timer = 0.0
	recoil = 0.0
	weapon_anim_t = 0.0
	set_collision_mask_value(2, true)
	weapon = DEFAULT_WEAPON
	ammo = -1
	weapon_changed.emit(player_id)
	queue_redraw()


func _physics_process(delta: float) -> void:
	_tick_timers(delta)

	if not alive:
		velocity.x = move_toward(velocity.x, 0.0, 2000.0 * delta)
		velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL_SPEED)
		move_and_slide()
		return

	var gravity_mult: float = arena.gravity_scale if arena != null else 1.0
	var on_floor := is_on_floor()

	if on_floor:
		coyote_timer = COYOTE_TIME
		air_jumps_left = 1 if statuses["double_jump"] > 0.0 else 0
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)
		velocity.y = minf(velocity.y + GRAVITY * gravity_mult * delta, MAX_FALL_SPEED)

	# --- горизонтальное движение ---
	var dir := 0.0
	if control_enabled:
		dir = Input.get_axis(action_prefix + "left", action_prefix + "right")
	var target := dir * SPEED * speed_multiplier()
	velocity.x = move_toward(velocity.x, target, 2800.0 * delta)
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1

	# --- прыжки (обычный, coyote-time, буфер, двойной) ---
	if control_enabled and Input.is_action_just_pressed(action_prefix + "jump"):
		jump_buffer = JUMP_BUFFER

	if jump_buffer > 0.0:
		if coyote_timer > 0.0:
			velocity.y = JUMP_VELOCITY
			coyote_timer = 0.0
			jump_buffer = 0.0
		elif air_jumps_left > 0:
			air_jumps_left -= 1
			velocity.y = JUMP_VELOCITY * AIR_JUMP_MULT
			jump_buffer = 0.0
			flash_timer = 0.08
		else:
			jump_buffer = maxf(0.0, jump_buffer - delta)

	# --- падение вниз сквозь односторонние платформы (S / ↓) ---
	if control_enabled and on_floor and drop_timer <= 0.0 and Input.is_action_pressed(action_prefix + "down"):
		if arena != null and arena.is_one_way_below(global_position):
			drop_timer = DROP_THROUGH_TIME
			set_collision_mask_value(2, false)
			global_position.y += 3.0

	move_and_slide()

	# --- падение в воду / за пределы арены (открытые карты) ---
	if alive and arena != null and arena.is_fall_death(global_position):
		fall_death()
		return

	# --- стрельба и подбор оружия ---
	if control_enabled:
		if Input.is_action_pressed(action_prefix + "shoot") and shoot_timer <= 0.0:
			_shoot()
		if Input.is_action_just_pressed(action_prefix + "pickup"):
			_try_pickup()


func _process(delta: float) -> void:
	walk_phase += delta * absf(velocity.x) * 0.045
	# перерисовываем только когда изменилось визуальное состояние
	var key := _visual_key()
	if key != _last_visual_key:
		_last_visual_key = key
		queue_redraw()


## Ключ визуального состояния: если не меняется — _draw не вызывается.
func _visual_key() -> int:
	var k := 0
	k = k * 3 + (facing + 1)
	k = k * 2 + (1 if alive else 0)
	k = k * 2 + (1 if is_on_floor() else 0)
	k = k * 2 + (1 if absf(velocity.x) > 30.0 else 0)
	k = k * 2 + (1 if velocity.y < 0.0 else 0)
	k = k * 2 + (1 if has_shield else 0)
	k = k * 2 + (1 if statuses["invincible"] > 0.0 else 0)
	k = k * 2 + (1 if flash_timer > 0.0 else 0)
	k = k * 16 + int(recoil * 8.0)
	k = k * 16 + int(clampf(velocity.y * 0.01, -12.0, 12.0) + 12.0)
	k = k * 2048 + (int(walk_phase * 16.0) % 2048)
	if statuses["invincible"] > 0.0:
		k = k * 16 + int(Time.get_ticks_msec() / 60) % 16
	return k


func _tick_timers(delta: float) -> void:
	for key in statuses.keys():
		if statuses[key] > 0.0:
			statuses[key] = maxf(0.0, statuses[key] - delta)
			if statuses[key] == 0.0 and key == "double_jump":
				air_jumps_left = 0
	shoot_timer = maxf(0.0, shoot_timer - delta)
	flash_timer = maxf(0.0, flash_timer - delta)
	recoil = maxf(0.0, recoil - delta * 6.5)
	weapon_anim_t += delta
	if drop_timer > 0.0:
		drop_timer -= delta
		if drop_timer <= 0.0:
			set_collision_mask_value(2, true)


# ---------------------------------------------------------------- способности / урон

func speed_multiplier() -> float:
	var m := 1.0
	if statuses["sprint"] > 0.0:
		m *= SPRINT_MULT
	if statuses["slow"] > 0.0:
		m *= SLOW_MULT
	return m


func add_status(key: String, duration: float) -> void:
	statuses[key] = maxf(float(statuses.get(key, 0.0)), duration)
	if key == "double_jump" and not is_on_floor():
		air_jumps_left = 1


func give_shield() -> void:
	has_shield = true
	shield_changed.emit(player_id, true)


## Вызывается пулей. Возвращает true, если пуля поглощена/попала.
func take_hit(_shooter_id: int = 0) -> bool:
	if not alive:
		return true
	if statuses["invincible"] > 0.0:
		flash_timer = 0.08
		return true
	if has_shield:
		has_shield = false
		flash_timer = 0.12
		shield_changed.emit(player_id, false)
		abilities.on_shield_lost()
		return true
	die()
	return true


func die() -> void:
	if not alive:
		return
	alive = false
	has_shield = false
	control_enabled = false
	velocity = Vector2.ZERO
	set_deferred("collision_layer", 0)
	abilities.enabled = false
	died.emit(player_id)


## Подбрасывание батутом: мгновенно задаёт вертикальную скорость вверх.
## Сбрасывает буферы прыжка/падения сквозь платформу и возвращает маску односторонних платформ.
func bounce(force: float) -> void:
	if not alive:
		return
	velocity.y = -force
	coyote_timer = 0.0
	jump_buffer = 0.0
	drop_timer = 0.0
	set_collision_mask_value(2, true)


## Гибель от падения в воду/пропасть: всплеск и смерть (очко сопернику).
func fall_death() -> void:
	if not alive:
		return
	if arena != null:
		arena.spawn_burst(global_position + Vector2(0.0, 18.0), Color("#9fe0f2"), 16)
	die()


# ---------------------------------------------------------------- оружие

func _shoot() -> void:
	if arena == null or weapon.is_empty():
		return
	shoot_timer = float(weapon["cooldown"])
	var pellets := int(weapon["pellets"])
	var spread := float(weapon["spread"])
	var muzzle := global_position + Vector2(float(facing) * 52.0, -3.0)

	for i in pellets:
		var angle_deg := 0.0
		if pellets > 1:
			angle_deg = lerpf(-spread, spread, float(i) / float(pellets - 1)) + randf_range(-1.2, 1.2)
		else:
			angle_deg = randf_range(-spread, spread)
		var dir := Vector2(float(facing), 0.0).rotated(deg_to_rad(angle_deg))
		arena.spawn_bullet(muzzle, dir, float(weapon["speed"]), player_id, weapon["color"], float(weapon["radius"]))

	flash_timer = 0.06
	recoil = minf(1.0, recoil + 0.7)

	if ammo > 0:
		ammo -= 1
		if ammo == 0:
			weapon = DEFAULT_WEAPON
			ammo = -1
			weapon_changed.emit(player_id)


func _try_pickup() -> void:
	var best: WeaponPickup = null
	var best_dist := PICKUP_RANGE
	for node in get_tree().get_nodes_in_group("weapon_pickups"):
		var pickup := node as WeaponPickup
		if pickup == null or pickup.taken:
			continue
		var d := global_position.distance_to(pickup.global_position)
		if d <= best_dist:
			best_dist = d
			best = pickup
	if best == null:
		return
	var data := best.take(player_id)
	if not data.is_empty():
		equip_weapon(data)


func equip_weapon(data: Dictionary) -> void:
	weapon = data
	ammo = int(data.get("ammo", -1))
	shoot_timer = 0.0
	recoil = 0.0
	weapon_changed.emit(player_id)


## Имя спрайта оружия в руках (см. WeaponSprites).
func weapon_art_id() -> String:
	if weapon.has("sprite"):
		return str(weapon["sprite"])
	return WeaponSprites.sprite_id(str(weapon.get("id", "pistol")))




# ---------------------------------------------------------------- отрисовка (двуногая капибара, пиксель-арт с обводкой)

const OUTLINE := Color("#241208")


func _mirror(rect: Rect2) -> Rect2:
	if facing >= 0:
		return rect
	return Rect2(-rect.position.x - rect.size.x, rect.position.y, rect.size.x, rect.size.y)


## Блок с тёмной обводкой (координаты «лицом вправо», зеркалится по facing).
func _blk(rect: Rect2, fill: Color, t: float = 3.0, outline: Color = OUTLINE) -> void:
	var r := _mirror(rect)
	if t > 0.0:
		draw_rect(Rect2(r.position.x - t, r.position.y - t, r.size.x + t * 2.0, r.size.y + t * 2.0), outline)
	draw_rect(r, fill)


func _ring(center: Vector2, radius: float, color: Color, thick: float = 4.0, seg: int = 32) -> void:
	for i in seg:
		var a := TAU * float(i) / float(seg)
		var p := center + Vector2(cos(a), sin(a)) * radius
		draw_rect(Rect2(round(p.x / 4.0) * 4.0 - thick * 0.5, round(p.y / 4.0) * 4.0 - thick * 0.5, thick, thick), color)


func _draw() -> void:
	var fur := Color("#b07c4f") if player_id == 1 else Color("#cfa36a")
	var fur_dark := fur.darkened(0.26)
	var fur_light := fur.lightened(0.2)
	var accent := Color("#3f9bff") if player_id == 1 else Color("#ff5a4a")
	var accent_dark := accent.darkened(0.4)

	if not alive:
		# лежащая капибара
		draw_rect(Rect2(-26, 24, 52, 5), Color(0, 0, 0, 0.28))
		_blk(Rect2(-24, 12, 46, 16), fur_dark)
		_blk(Rect2(-12, 2, 22, 16), fur)
		draw_rect(Rect2(-6, 7, 5, 3), OUTLINE)
		draw_rect(Rect2(-1, 7, 5, 3), OUTLINE)
		return

	# тень под ногами
	draw_rect(Rect2(-20, 28, 40, 5), Color(0, 0, 0, 0.28))

	var on_floor := is_on_floor()
	var moving := on_floor and absf(velocity.x) > 30.0
	var swing := 0.0
	var bob := 0.0
	if moving:
		swing = sin(walk_phase) * 4.0
		bob = -absf(sin(walk_phase * 2.0)) * 1.5
	elif not on_floor:
		swing = 3.0 if velocity.y < 0.0 else -2.0

	# --- ноги (задняя темнее) ---
	_blk(Rect2(-13.0 - swing, 12.0 + bob, 11.0, 14.0), fur_dark, 2.5)
	_blk(Rect2(-16.0 - swing, 24.0 + bob, 15.0, 8.0), fur_dark.darkened(0.15), 2.5)
	_blk(Rect2(1.0 + swing, 12.0 + bob, 11.0, 14.0), fur, 2.5)
	_blk(Rect2(-2.0 + swing, 24.0 + bob, 15.0, 8.0), fur_dark, 2.5)

	# --- хвост-обрубок ---
	_blk(Rect2(-20.0, 0.0 + bob, 8.0, 9.0), fur_dark, 2.0)

	# --- туловище ---
	_blk(Rect2(-14.0, -10.0 + bob, 28.0, 25.0), fur)
	_blk(Rect2(-8.0, 4.0 + bob, 20.0, 10.0), fur_light, 0.0)     # светлое брюхо
	_blk(Rect2(-14.0, -10.0 + bob, 8.0, 25.0), fur_dark, 0.0)    # тень на спине

	# --- голова (длинная морда капибары) ---
	_blk(Rect2(-17.0, -33.0 + bob, 36.0, 25.0), fur)
	_blk(Rect2(-17.0, -12.0 + bob, 36.0, 4.0), fur_dark, 0.0)    # челюсть в тени
	_blk(Rect2(11.0, -24.0 + bob, 12.0, 14.0), fur_light, 0.0)   # морда
	# уши
	_blk(Rect2(-12.0, -40.0 + bob, 7.0, 8.0), fur_dark, 2.0)
	_blk(Rect2(4.0, -40.0 + bob, 7.0, 8.0), fur_dark, 2.0)
	# глаза с бликами
	_blk(Rect2(0.0, -27.0 + bob, 6.0, 6.0), Color("#1b1410"), 0.0)
	_blk(Rect2(10.0, -27.0 + bob, 6.0, 6.0), Color("#1b1410"), 0.0)
	_blk(Rect2(1.0, -26.0 + bob, 2.0, 2.0), Color("#ffffff"), 0.0)
	_blk(Rect2(11.0, -26.0 + bob, 2.0, 2.0), Color("#ffffff"), 0.0)
	# нос и рот
	_blk(Rect2(18.0, -18.0 + bob, 6.0, 5.0), Color("#3a2317"), 0.0)
	_blk(Rect2(13.0, -11.0 + bob, 10.0, 2.0), OUTLINE, 0.0)

	# --- бандана на шее ---
	_blk(Rect2(-10.0, -12.0 + bob, 24.0, 8.0), accent, 2.0, accent_dark)
	_blk(Rect2(-4.0, -11.0 + bob, 3.0, 6.0), accent.lightened(0.35), 0.0)
	_blk(Rect2(-16.0, -10.0 + bob, 6.0, 10.0), accent_dark, 2.0)

	# --- плечо (предплечье и оружие рисуются в локальной системе ствола) ---
	_blk(Rect2(6.0, -5.0 + bob, 12.0, 12.0), fur, 2.5)

	# --- оружие поверх тела: поворачивается в сторону стрельбы ---
	# в воздухе ствол наклоняется по вектору падения, на земле — кик отдачи вверх
	var tilt := 0.0
	if not on_floor:
		tilt = clampf(velocity.y * 0.0007, -0.32, 0.32)
	tilt -= recoil * 0.22
	var sid := weapon_art_id()
	var grip: Vector2 = WeaponSprites.grip_point(sid)
	var hand := Vector2(27.0 * float(facing), -1.0 + bob + recoil * 2.0)
	var gun_scale := 1.35
	draw_set_transform(hand, tilt * float(facing), Vector2(gun_scale * float(facing), gun_scale))
	WeaponSprites.draw_weapon(self, sid, Vector2.ZERO)

	# вспышка выстрела из дула (координаты спрайта оружия)
	if flash_timer > 0.0:
		var mp: Vector2 = WeaponSprites.muzzle_point(sid) - grip
		draw_rect(Rect2(mp.x - 1.0, mp.y - 3.0, 8.0, 6.0), Color("#fff3b0"))
		draw_rect(Rect2(mp.x + 2.0, mp.y - 9.0, 4.0, 7.0), Color("#ffe066"))
		draw_rect(Rect2(mp.x + 2.0, mp.y + 2.0, 4.0, 7.0), Color("#ffe066"))
		draw_rect(Rect2(mp.x + 6.0, mp.y - 2.0, 4.0, 4.0), Color("#ffffff"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# --- лапа поверх рукоятки ---
	_blk(Rect2(23.0, 1.0 + bob, 9.0, 9.0), fur_dark, 2.0)

	# --- щит ---
	if has_shield:
		_ring(Vector2(0, -6), 42.0, Color(0.37, 0.78, 1.0, 0.9), 4.0)
		_ring(Vector2(0, -6), 38.0, Color(0.75, 0.93, 1.0, 0.45), 2.0)
	# --- неуязвимость ---
	if statuses["invincible"] > 0.0:
		var a := 0.55 + 0.35 * sin(float(Time.get_ticks_msec()) * 0.02)
		_ring(Vector2(0, -6), 40.0, Color(1.0, 0.85, 0.3, a), 4.0)
