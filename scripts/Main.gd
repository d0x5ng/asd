extends Node2D
class_name Main
## Точка входа: регистрация управления, раунды, счёт, спавн оружия, связь сигналов.

signal round_started(round_number: int)
signal round_ended(winner_id: int)
signal match_ended(winner_id: int)
signal player_died(player_id: int)

const ROUNDS_TO_WIN := 5
const INTRO_TIME := 1.5
const ROUND_END_TIME := 2.2
const PICKUP_INTERVAL := 4.5
const MAX_PICKUPS := 3
const WEAPON_IDS: Array[String] = ["pistol", "shotgun", "sniper", "plasma"]

## Раскладка клавиш (физические клавиши, работают при любой раскладке).
## P1: W — прыжок, A/D — ходьба, S — падение вниз, E — огонь, R — подобрать, Z/X/C — способности.
## P2: стрелки, K — огонь, L — подобрать, U/I/O — способности.
const INPUT_MAP := {
	"p1_left": [KEY_A], "p1_right": [KEY_D], "p1_jump": [KEY_W], "p1_down": [KEY_S],
	"p1_shoot": [KEY_E], "p1_pickup": [KEY_R],
	"p1_ability_1": [KEY_Z], "p1_ability_2": [KEY_X], "p1_ability_3": [KEY_C],

	"p2_left": [KEY_LEFT], "p2_right": [KEY_RIGHT], "p2_jump": [KEY_UP], "p2_down": [KEY_DOWN],
	"p2_shoot": [KEY_K], "p2_pickup": [KEY_L],
	"p2_ability_1": [KEY_U], "p2_ability_2": [KEY_I], "p2_ability_3": [KEY_O],

	"restart": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE],
	# G — переключить камеру: обычный вид ↔ обзор всей арены (работает в любой момент раунда)
	"toggle_camera": [KEY_G],
}

@onready var arena: Arena = $Arena
@onready var p1: Player = $Players/Player1
@onready var p2: Player = $Players/Player2
@onready var hud: HUD = $HUD
@onready var camera: CameraController = $Camera

var scores := {1: 0, 2: 0}
var round_number := 0
var phase := "idle"          # idle / intro / fight / round_end / match_end
var phase_time := 0.0
var pickup_timer := 0.0
var round_winner := 0
var match_winner := 0
var map_index := 0           # карта текущего раунда (индекс в Arena.MAPS)
var last_map_index := -1     # чтобы карта не повторялась два раунда подряд


func _enter_tree() -> void:
	_setup_input()


func _setup_input() -> void:
	for action in INPUT_MAP.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.3)
		if not InputMap.action_get_events(action).is_empty():
			continue
		for code in INPUT_MAP[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(action, ev)


func _ready() -> void:
	p1.setup(1, arena, p2, ["Z", "X", "C"], ["p1_ability_1", "p1_ability_2", "p1_ability_3"])
	p2.setup(2, arena, p1, ["U", "I", "O"], ["p2_ability_1", "p2_ability_2", "p2_ability_3"])

	p1.died.connect(_on_player_died)
	p2.died.connect(_on_player_died)
	p1.abilities.ability_used.connect(_on_ability_used)
	p2.abilities.ability_used.connect(_on_ability_used)
	p1.abilities.abilities_changed.connect(_on_abilities_changed)
	p2.abilities.abilities_changed.connect(_on_abilities_changed)

	hud.bind(self)
	hud.rounds_to_win = ROUNDS_TO_WIN
	camera.setup(p1, p2, arena.get_world_rect(), Arena.VIEW)
	_start_match()


func _start_match() -> void:
	scores = {1: 0, 2: 0}
	round_number = 0
	round_winner = 0
	match_winner = 0
	last_map_index = -1
	_start_round()


## Случайная карта на раунд (лабиринт или открытая), без повтора прошлой.
func _pick_map() -> int:
	var total: int = Arena.MAPS.size()
	if total <= 1:
		map_index = 0
		last_map_index = 0
		return map_index
	var idx := randi() % total
	var guard := 0
	while idx == last_map_index and guard < 8:
		idx = randi() % total
		guard += 1
	last_map_index = idx
	map_index = idx
	return map_index


func _start_round() -> void:
	round_number += 1
	arena.clear_transients()
	_pick_map()
	arena.build_map(map_index)            # случайная карта: лабиринт или открытая арена
	camera.set_world(arena.get_world_rect())

	var spawns := arena.get_spawn_points()
	p1.reset_for_round(spawns[0])
	p2.reset_for_round(spawns[1])
	camera.snap()

	# каждому игроку — 3 случайные способности, сразу на клавиши Z/X/C и U/I/O
	p1.abilities.roll()
	p2.abilities.roll()

	pickup_timer = PICKUP_INTERVAL
	_spawn_pickup()   # одно оружие уже лежит на старте (если на карте ещё нет фиксированных пикапов)

	phase = "intro"
	phase_time = INTRO_TIME
	hud.set_banner("РАУНД %d" % round_number, "%s  •  до %d побед" % [arena.map_title(), ROUNDS_TO_WIN], INTRO_TIME)
	round_started.emit(round_number)


func _start_fight() -> void:
	phase = "fight"
	phase_time = 0.0
	p1.control_enabled = true
	p2.control_enabled = true
	p1.abilities.enabled = true
	p2.abilities.enabled = true
	hud.set_banner("БОЙ!", "", 0.7)


func _process(delta: float) -> void:
	# G — камера: обычный вид ↔ обзор всей арены (доступно в любой фазе, в т.ч. в бою)
	if Input.is_action_just_pressed("toggle_camera"):
		camera.toggle_overview()

	match phase:
		"intro":
			phase_time -= delta
			if phase_time <= 0.0:
				_start_fight()
		"fight":
			pickup_timer -= delta
			if pickup_timer <= 0.0:
				pickup_timer = PICKUP_INTERVAL
				_spawn_pickup()
		"round_end":
			phase_time -= delta
			if phase_time <= 0.0:
				if int(scores[round_winner]) >= ROUNDS_TO_WIN:
					_end_match(round_winner)
				else:
					_start_round()
		"match_end":
			if Input.is_action_just_pressed("restart"):
				_start_match()


func _spawn_pickup() -> void:
	var occupied: Array = []
	for node in get_tree().get_nodes_in_group("weapon_pickups"):
		occupied.append((node as Node2D).global_position)
	if occupied.size() >= MAX_PICKUPS:
		return

	var avoid: Array = [p1.global_position, p2.global_position]
	var spot := arena.get_random_pickup_spot(avoid, occupied)
	var weapon_id: String = WEAPON_IDS[randi() % WEAPON_IDS.size()]
	arena.spawn_pickup(weapon_id, spot)


func _on_player_died(player_id: int) -> void:
	if phase != "fight":
		return

	var winner := 2 if player_id == 1 else 1
	round_winner = winner
	scores[winner] = int(scores[winner]) + 1
	player_died.emit(player_id)

	# осколки на месте погибшего
	var loser: Player = p1 if player_id == 1 else p2
	arena.spawn_burst(loser.global_position, Color("#b07c4f") if player_id == 1 else Color("#cfa36a"), 18)
	camera.shake(16.0)

	p1.control_enabled = false
	p2.control_enabled = false
	p1.abilities.enabled = false
	p2.abilities.enabled = false
	arena.clear_transients()

	phase = "round_end"
	phase_time = ROUND_END_TIME
	hud.set_banner("ПОБЕДА P%d" % winner, "Счёт  %d : %d" % [int(scores[1]), int(scores[2])], ROUND_END_TIME)
	round_ended.emit(winner)


func _end_match(winner: int) -> void:
	phase = "match_end"
	match_winner = winner
	arena.clear_transients()
	hud.set_banner("МАТЧ ЗА ИГРОКА %d" % winner, "Enter / Space — новый матч", 9999.0)
	match_ended.emit(winner)


func _on_ability_used(_player_id: int, _slot: int, _ability_id: String) -> void:
	pass  # HUD читает состояние слотов каждый кадр; хук оставлен для звука/эффектов


func _on_abilities_changed(_player_id: int) -> void:
	pass
