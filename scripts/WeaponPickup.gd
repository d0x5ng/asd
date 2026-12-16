extends Area2D
class_name WeaponPickup
## Подбираемое оружие на арене. Лежит на платформе, подбирается клавишей R (P1) / L (P2).
## Визуал: парит вверх-вниз, пульсирующее свечение по контуру, тёмная панель с яркой рамкой,
## блики-искры и подсказка клавиши, когда игрок рядом.

signal picked_up(player_id: int, weapon_id: String)

const PICKUP_RANGE := 78.0
const BOX_W := 92.0
const BOX_H := 64.0
const SPRITE_SCALE := 2.1
const KEY_HINTS := {1: "R", 2: "L"}
const PLAYER_COLORS := {1: Color("#4aa8ff"), 2: Color("#ff5a4a")}

## Описание оружия: pellets — число пуль за выстрел, spread — разброс в градусах,
## speed — скорость пули, cooldown — пауза между выстрелами, ammo — патроны (-1 = бесконечно).
const WEAPON_TYPES: Dictionary = {
	"pistol": {
		"id": "pistol", "title": "Пистолет", "pellets": 1, "spread": 1.5,
		"speed": 940.0, "cooldown": 0.22, "ammo": 9,
		"color": Color("#ffe066"), "radius": 5.0,
	},
	"shotgun": {
		"id": "shotgun", "title": "Дробовик", "pellets": 5, "spread": 11.0,
		"speed": 820.0, "cooldown": 0.75, "ammo": 4,
		"color": Color("#ff9f43"), "radius": 5.0,
	},
	"sniper": {
		"id": "sniper", "title": "Снайперка", "pellets": 1, "spread": 0.3,
		"speed": 1600.0, "cooldown": 0.95, "ammo": 3,
		"color": Color("#7ef9ff"), "radius": 4.0,
	},
	# Фиолетовый энергетический пикап: крупная плазменная пуля, мало патронов.
	"plasma": {
		"id": "plasma", "title": "Плазма", "pellets": 1, "spread": 0.8,
		"speed": 1250.0, "cooldown": 0.55, "ammo": 3,
		"color": Color("#c77dff"), "radius": 7.0,
	},
}

var weapon_id := "pistol"
var weapon: Dictionary = {}
var taken := false
var _near_mask := 0
var _bob := 0.0
var _last_key := -1


func _ready() -> void:
	add_to_group("weapon_pickups")
	collision_layer = 0
	collision_mask = 4   # игроки (слой 3)
	monitoring = true
	monitorable = false


func setup(id: String) -> void:
	weapon_id = id
	weapon = WEAPON_TYPES.get(id, WEAPON_TYPES["pistol"]).duplicate(true)
	queue_redraw()


func _process(delta: float) -> void:
	_bob += delta
	# кто из игроков в зоне подбора (бит 0 — P1, бит 1 — P2)
	var mask := 0
	for node in get_tree().get_nodes_in_group("players"):
		var p := node as Player
		if p != null and p.alive and p.control_enabled and p.global_position.distance_to(global_position) <= PICKUP_RANGE:
			mask |= 1 << (p.player_id - 1)
	# оптимизация: перерисовываем не каждый кадр, а при смене шага анимации/близости
	var key := (int(round(sin(_bob * 2.6) * 6.0)) + 8) * 64 + (int(_bob * 12.0) % 12) * 4 + mask
	if key == _last_key:
		return
	_last_key = key
	_near_mask = mask
	queue_redraw()


## Забрать оружие. Возвращает словарь оружия (или пустой, если уже забрали).
func take(player_id: int = 0) -> Dictionary:
	if taken:
		return {}
	taken = true
	picked_up.emit(player_id, weapon_id)
	queue_free()
	return weapon


func _draw() -> void:
	var sid := WeaponSprites.sprite_id(weapon_id)
	var accent: Color = WeaponSprites.accent(sid)
	var t := _bob
	var bob := sin(t * 2.6) * 4.0             # парение вверх-вниз
	var pulse := 0.5 + 0.5 * sin(t * 3.6)     # пульсация свечения и рамки
	var lift := bob * 0.6                     # панель следует за спрайтом мягче
	var near := _near_mask != 0

	# 1) тень на полу — сжимается, когда пикап поднялся выше
	var sh := 1.0 - bob * 0.04
	draw_rect(Rect2(-30.0 * sh, 32.0, 60.0 * sh, 5.0), Color(0.0, 0.0, 0.0, 0.26))

	# 2) мягкое пиксельное свечение по контуру панели (3 слоя, пульсирует);
	#    цвет светлее акцента, чтобы ореол читался и на красных платформах
	var glow_col: Color = accent.lerp(Color(1.0, 1.0, 1.0), 0.45)
	for i in 3:
		var grow := 6.0 + float(i) * 6.0
		var alpha := (0.09 + 0.07 * pulse) * (1.0 - float(i) * 0.3)
		draw_rect(Rect2(-BOX_W * 0.5 - grow, lift - BOX_H * 0.5 - grow, BOX_W + grow * 2.0, BOX_H + grow * 2.0), Color(glow_col.r, glow_col.g, glow_col.b, alpha))

	# 3) панель-«витрина»: тёмная подложка, тёмный кант, яркая рамка, уголки-заклёпки
	var box := Rect2(-BOX_W * 0.5, lift - BOX_H * 0.5, BOX_W, BOX_H)
	draw_rect(box.grow(2.5), Color("#0a0812"))
	draw_rect(box, Color(0.07, 0.08, 0.13, 0.9))
	draw_rect(Rect2(box.position.x + 3.0, box.position.y + 3.0, box.size.x - 6.0, 7.0), Color(1.0, 1.0, 1.0, 0.06))
	var frame_col: Color = accent.lightened(0.1 + 0.35 * pulse)
	if near:
		frame_col = frame_col.lightened(0.25)
	draw_rect(box, frame_col, false, 3.0)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			draw_rect(Rect2(sx * (BOX_W * 0.5 - 1.0) - 3.0, lift + sy * (BOX_H * 0.5 - 1.0) - 3.0, 6.0, 6.0), Color(1.0, 1.0, 1.0, 0.85))
	# диагональный блик «стекла»
	draw_rect(Rect2(box.position.x + 6.0, box.position.y + 12.0, 30.0, 3.0), Color(1.0, 1.0, 1.0, 0.05))
	draw_rect(Rect2(box.position.x + 6.0, box.position.y + 17.0, 16.0, 2.0), Color(1.0, 1.0, 1.0, 0.045))

	# 4) спрайт оружия 32x32 (масштаб 2.1 → 67 px), парит чуть сильнее панели
	WeaponSprites.draw_weapon(self, sid, Vector2(0.0, -1.0 + bob), SPRITE_SCALE, Vector2(16.0, 16.0))

	# 5) искры-блёстки вокруг (разные фазы)
	_draw_sparkle(Vector2(-40.0, -22.0 + lift), t * 0.85, accent.lightened(0.5))
	_draw_sparkle(Vector2(40.0, -16.0 + lift), t * 0.85 + 0.37, Color(1.0, 1.0, 1.0))
	_draw_sparkle(Vector2(32.0, 22.0 + lift), t * 0.85 + 0.71, accent.lightened(0.4))

	# 6) подсказка клавиши подбора для игроков рядом: R (P1, синий) / L (P2, красный)
	if _near_mask != 0:
		var font: Font = ThemeDB.fallback_font
		var ids: Array[int] = []
		if (_near_mask & 1) != 0:
			ids.append(1)
		if (_near_mask & 2) != 0:
			ids.append(2)
		for i in ids.size():
			var pid: int = ids[i]
			var bx: float = (float(i) - float(ids.size() - 1) * 0.5) * 27.0
			var by: float = -46.0 + lift
			var pcol: Color = PLAYER_COLORS.get(pid, Color.WHITE)
			draw_rect(Rect2(bx - 13.0, by - 13.0, 26.0, 26.0), Color("#0a0812"))
			draw_rect(Rect2(bx - 11.0, by - 11.0, 22.0, 22.0), pcol.darkened(0.15))
			draw_rect(Rect2(bx - 11.0, by - 11.0, 22.0, 22.0), Color(1.0, 1.0, 1.0, 0.9), false, 2.0)
			draw_string(font, Vector2(bx - 11.0, by + 6.0), str(KEY_HINTS.get(pid, "R")), HORIZONTAL_ALIGNMENT_CENTER, 22.0, 15, Color("#ffffff"))


## Маленькая пиксельная звёздочка-блик: вспыхивает и гаснет по фазе.
func _draw_sparkle(center: Vector2, phase: float, col: Color) -> void:
	var k: float = fposmod(phase, 1.0)
	if k > 0.34:
		return
	var s: float = sin(k / 0.34 * PI)
	var arm: float = 2.0 + 4.0 * s
	draw_rect(Rect2(center.x - arm, center.y - 1.0, arm * 2.0, 2.0), Color(col.r, col.g, col.b, 0.9 * s))
	draw_rect(Rect2(center.x - 1.0, center.y - arm, 2.0, arm * 2.0), Color(col.r, col.g, col.b, 0.9 * s))
	draw_rect(Rect2(center.x - 2.0, center.y - 2.0, 4.0, 4.0), Color(1.0, 1.0, 1.0, 0.95 * s))
