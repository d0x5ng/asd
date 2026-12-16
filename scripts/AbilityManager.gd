extends Node
class_name AbilityManager
## Менеджер способностей одного игрока.
## Хранит пул способностей, выдаёт 3 случайные на раунд (без повторов у игрока),
## обрабатывает активацию по клавишам, кулдауны, длительности и обновляет состояние для HUD.

signal ability_used(player_id: int, slot: int, ability_id: String)
signal abilities_changed(player_id: int)

const SLOT_COUNT := 3

## ПУЛ СПОСОБНОСТЕЙ.
## Чтобы добавить новую способность: добавьте сюда словарь и ветку в _apply().
## uses     : сколько активаций за раунд (-1 = бесконечно, ограничивается только кулдауном)
## cooldown : пауза между активациями, сек (0 = нет)
## duration : длительность эффекта, сек (0 = мгновенная)
const ABILITY_POOL: Array[Dictionary] = [
	{
		"id": "shield", "title": "Щит", "hint": "впитывает 1 пулю",
		"uses": 1, "cooldown": 0.0, "duration": 0.0, "color": Color("#5ec8ff"),
	},
	{
		"id": "double_jump", "title": "Двойной прыжок", "hint": "второй прыжок в воздухе, 10 сек",
		"uses": 1, "cooldown": 0.0, "duration": 10.0, "color": Color("#8be36a"),
	},
	{
		"id": "swap", "title": "Обмен", "hint": "мгновенный обмен местами с врагом",
		"uses": 1, "cooldown": 0.0, "duration": 0.0, "color": Color("#c77dff"),
	},
	{
		"id": "slow_enemy", "title": "Замедление", "hint": "враг -50% скорости, 10 сек",
		"uses": 1, "cooldown": 0.0, "duration": 10.0, "color": Color("#78c6ff"),
	},
	{
		"id": "sprint", "title": "Спринт", "hint": "скорость +50%, 10 сек",
		"uses": 1, "cooldown": 0.0, "duration": 10.0, "color": Color("#ffd166"),
	},
	{
		"id": "wall", "title": "Стена", "hint": "стенка в 3 блока, блокирует пули",
		"uses": 2, "cooldown": 8.0, "duration": 8.0, "blocks": 3, "color": Color("#e07a5f"),
	},
	{
		"id": "invincible", "title": "Неуязвимость", "hint": "иммунитет к урону, 3 сек",
		"uses": 1, "cooldown": 0.0, "duration": 3.0, "color": Color("#ff8fab"),
	},
]

var player            # Player, которому принадлежит менеджер
var opponent          # Player-противник
var key_labels: Array = ["Z", "X", "C"]
var action_names: Array = ["p1_ability_1", "p1_ability_2", "p1_ability_3"]
var slots: Array[Dictionary] = []
var enabled := false


func setup(owner, enemy, labels: Array, actions: Array) -> void:
	player = owner
	opponent = enemy
	key_labels = labels.duplicate()
	action_names = actions.duplicate()
	enabled = false
	slots.clear()


## Выдаёт 3 уникальные случайные способности на раунд.
func roll() -> void:
	slots.clear()
	var indices: Array[int] = []
	for i in ABILITY_POOL.size():
		indices.append(i)
	# перемешивание Фишера—Йетса
	for i in range(indices.size() - 1, 0, -1):
		var j := randi() % (i + 1)
		var tmp := indices[i]
		indices[i] = indices[j]
		indices[j] = tmp

	var count: int = mini(SLOT_COUNT, indices.size())
	for k in count:
		var data: Dictionary = ABILITY_POOL[indices[k]]
		slots.append({
			"id": data["id"],
			"title": data["title"],
			"hint": data["hint"],
			"key": key_labels[k] if k < key_labels.size() else "?",
			"color": data["color"],
			"uses_left": int(data["uses"]),
			"cooldown": float(data["cooldown"]),
			"cooldown_left": 0.0,
			"duration": float(data["duration"]),
			"active_left": 0.0,
			"blocks": int(data.get("blocks", 3)),
		})
	abilities_changed.emit(player.player_id if player != null else 0)


func _process(delta: float) -> void:
	if not enabled or player == null or not player.alive:
		return

	# ввод: клавиши способностей
	for i in slots.size():
		if i < action_names.size() and Input.is_action_just_pressed(str(action_names[i])):
			try_activate(i)

	# таймеры кулдаунов и активных эффектов
	for slot in slots:
		if float(slot["cooldown_left"]) > 0.0:
			slot["cooldown_left"] = maxf(0.0, float(slot["cooldown_left"]) - delta)
		if float(slot["active_left"]) > 0.0:
			slot["active_left"] = maxf(0.0, float(slot["active_left"]) - delta)
			if float(slot["active_left"]) == 0.0:
				abilities_changed.emit(player.player_id)


## Попытка активации способности в слоте 0..2.
func try_activate(slot_index: int) -> bool:
	if not enabled or player == null or not player.alive:
		return false
	if slot_index < 0 or slot_index >= slots.size():
		return false

	var slot: Dictionary = slots[slot_index]
	var uses_left := int(slot["uses_left"])
	if uses_left == 0:
		return false
	if float(slot["cooldown_left"]) > 0.0:
		return false
	if float(slot["active_left"]) > 0.0:
		return false

	if uses_left > 0:
		slot["uses_left"] = uses_left - 1
	slot["cooldown_left"] = float(slot["cooldown"])
	slot["active_left"] = float(slot["duration"])

	_apply(slot)

	ability_used.emit(player.player_id, slot_index, str(slot["id"]))
	abilities_changed.emit(player.player_id)
	return true


## Применение эффекта. Новая способность = новая ветка match.
func _apply(slot: Dictionary) -> void:
	match str(slot["id"]):
		"shield":
			player.give_shield()
		"double_jump":
			player.add_status("double_jump", float(slot["duration"]))
		"swap":
			_swap_players()
		"slow_enemy":
			if opponent != null and opponent.alive:
				opponent.add_status("slow", float(slot["duration"]))
		"sprint":
			player.add_status("sprint", float(slot["duration"]))
		"wall":
			_build_wall(slot)
		"invincible":
			player.add_status("invincible", float(slot["duration"]))
		_:
			push_warning("Неизвестная способность: %s" % str(slot["id"]))


func _swap_players() -> void:
	if opponent == null or not opponent.alive:
		return
	var a: Vector2 = player.global_position
	var b: Vector2 = opponent.global_position
	player.global_position = b
	opponent.global_position = a
	player.velocity = Vector2.ZERO
	opponent.velocity = Vector2.ZERO


func _build_wall(slot: Dictionary) -> void:
	if player.arena == null:
		return
	player.arena.spawn_wall(
		player.global_position,
		player.facing,
		int(slot["blocks"]),
		float(slot["duration"])
	)


## Щит лопнул от пули — уведомляем HUD.
func on_shield_lost() -> void:
	if player != null:
		abilities_changed.emit(player.player_id)
