extends CanvasLayer
class_name HUD
## Компактный полупрозрачный HUD по самым краям экрана:
##   • верхние углы — мини-панели игроков (аватар, имя, счёт-пипсы, счёт, иконка оружия и патроны);
##   • верх по центру — маленький бейдж «РАУНД N · до X побед» и подсказка «G — обзор арены»;
##   • нижние углы — узкие карточки способностей (иконка + клавиша + статус/таймер, название мелко);
##   • по центру — временный баннер («РАУНД N», «БОЙ!», «ПОБЕДА ...»).
## Вся отрисовка процедурная (без ассетов), в одном Control через _draw.

const COL_P1 := Color("#4aa8ff")
const COL_P2 := Color("#ff5a4a")
const EDGE := 4.0                # отступ от края экрана
const PANEL_W := 172.0
const PANEL_H := 42.0
const CARD_W := 92.0
const CARD_H := 34.0
const CARD_GAP := 3.0
const BADGE_W := 164.0
const BADGE_H := 20.0
const PANEL_BG := Color(0.05, 0.06, 0.09, 0.62)
const CARD_BG := Color(0.05, 0.06, 0.09, 0.6)
const CARD_BG_OFF := Color(0.05, 0.06, 0.09, 0.34)

## Короткие подписи способностей для узких карточек.
const SHORT_TITLES := {
	"shield": "Щит", "double_jump": "Прыжок x2", "swap": "Обмен", "slow_enemy": "Замедление",
	"sprint": "Спринт", "wall": "Стена", "invincible": "Неуязв.",
}

## Пиксельные значки 8x8 для карточек способностей.
const GLYPHS := {
	"shield": ["########", "########", ".######.", ".######.", "..####..", "...##...", "........", "........"],
	"double_jump": ["...##...", "..####..", ".######.", "...##...", "...##...", "..####..", ".######.", "........"],
	"swap": ["..#...#.", ".##...##", "########", "########", ".##...##", "..#...#.", "........", "........"],
	"slow_enemy": ["########", ".######.", "..####..", "...##...", "...##...", "..####..", ".######.", "########"],
	"sprint": ["....###.", "...###..", "..###...", ".######.", "...###..", "..###...", ".###....", "........"],
	"wall": ["###.###.", "###.###.", "........", ".###.###", ".###.###", "........", "###.###.", "###.###."],
	"invincible": ["...##...", "...##...", ".######.", "########", ".######.", "..####..", ".##..##.", "........"],
	"_default": ["........", "..####..", "..####..", "........", "..####..", "..####..", "........", "........"],
}

var main
var canvas: Control
var rounds_to_win := 5
var banner := ""
var banner_sub := ""
var banner_time := 0.0


class HudCanvas extends Control:
	var hud
	var _sig := -1
	func _draw() -> void:
		if hud != null:
			hud.draw_all(self)
	func _process(_delta: float) -> void:
		if hud == null:
			return
		# оптимизация: перерисовка только при смене состояния (таймеры квантованы до 0.05 с)
		var s: int = hud.state_signature()
		if s != _sig:
			_sig = s
			queue_redraw()


func _ready() -> void:
	layer = 10
	canvas = HudCanvas.new()
	canvas.hud = self
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func bind(main_node) -> void:
	main = main_node


func set_banner(text: String, sub: String = "", duration: float = 1.6) -> void:
	banner = text
	banner_sub = sub
	banner_time = duration


func _process(delta: float) -> void:
	if banner_time > 0.0:
		banner_time = maxf(0.0, banner_time - delta)


## Дешёвая подпись состояния для HUD (кэш чисел, без отрисовки).
func state_signature() -> int:
	if main == null:
		return 0
	var k := int(main.round_number) * 7 + int(main.scores.get(1, 0)) * 131 + int(main.scores.get(2, 0)) * 977
	k = k * 31 + int(banner_time * 12.0)
	k = k * 31 + banner.hash() + banner_sub.hash() * 7
	for p in [main.p1, main.p2]:
		if p == null:
			continue
		k = k * 31 + (1 if p.has_shield else 0)
		k = k * 31 + int(p.ammo) + 2
		k = k * 31 + str(p.weapon.get("id", "")).hash()
		for s in p.abilities.slots:
			k = k * 31 + str(s.get("id", "")).hash()
			k = k * 31 + int(s.get("uses_left", 0)) * 7
			k = k * 31 + int(float(s.get("active_left", 0.0)) * 20.0)
			k = k * 31 + int(float(s.get("cooldown_left", 0.0)) * 20.0)
	# режим камеры (G — обзор арены) и карта раунда
	if main.camera != null and main.camera.overview:
		k = k * 31 + 7
	else:
		k = k * 31 + 3
	if main.arena != null:
		k = k * 31 + str(main.arena.map_id()).hash()
	return k


# ---------------------------------------------------------------- отрисовка

func draw_all(c: Control) -> void:
	if main == null:
		return
	var font: Font = ThemeDB.fallback_font
	var w: float = c.size.x
	var h: float = c.size.y

	# верхние панели вплотную к верхним углам
	_draw_player_panel(c, font, main.p1, 1, EDGE, EDGE)
	_draw_player_panel(c, font, main.p2, 2, w - EDGE - PANEL_W, EDGE)

	# компактный бейдж раунда сверху по центру (между панелями) и подсказка камеры
	_draw_round_badge(c, font, w)
	_draw_camera_hint(c, font, w)

	# карточки способностей вплотную к нижнему краю
	var cards_y := h - EDGE - CARD_H
	_draw_cards(c, font, main.p1, 1, EDGE, cards_y, 1.0)
	_draw_cards(c, font, main.p2, 2, w - EDGE - CARD_W, cards_y, -1.0)

	# временный баннер («РАУНД N», «БОЙ!», «ПОБЕДА ...»)
	if banner_time > 0.0:
		var a: float = clampf(banner_time / 0.35, 0.0, 1.0)
		var by := h * 0.24
		c.draw_rect(Rect2(0.0, by, w, 96.0), Color(0, 0, 0, 0.34 * a))
		c.draw_rect(Rect2(0.0, by, w, 2.0), Color(1.0, 0.85, 0.4, a))
		c.draw_rect(Rect2(0.0, by + 94.0, w, 2.0), Color(1.0, 0.85, 0.4, a))
		c.draw_string(font, Vector2(0.0, by + 52.0), banner, HORIZONTAL_ALIGNMENT_CENTER, w, 44, Color(1.0, 0.93, 0.75, a))
		if banner_sub != "":
			c.draw_string(font, Vector2(0.0, by + 82.0), banner_sub, HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color(0.9, 0.85, 0.75, a))


func _draw_round_badge(c: Control, font: Font, w: float) -> void:
	var bx := w * 0.5 - BADGE_W * 0.5
	var rect := Rect2(bx, EDGE, BADGE_W, BADGE_H)
	c.draw_rect(rect, Color(0.05, 0.06, 0.09, 0.5))
	c.draw_rect(rect, Color(0.85, 0.65, 0.35, 0.45), false, 1.0)
	var text := "РАУНД %d  ·  до %d побед" % [int(main.round_number), rounds_to_win]
	c.draw_string(font, Vector2(bx, EDGE + 14.0), text, HORIZONTAL_ALIGNMENT_CENTER, BADGE_W, 11, Color(0.93, 0.86, 0.7, 0.95))


## Подсказка про камеру под бейджем раунда: «G — обзор арены» / «G — обычный вид».
func _draw_camera_hint(c: Control, font: Font, w: float) -> void:
	var on: bool = main.camera != null and main.camera.overview
	var text := "G — обычный вид" if on else "G — обзор арены"
	var col := Color(1.0, 0.88, 0.45, 0.98) if on else Color(0.9, 0.86, 0.74, 0.75)
	var tw := 124.0
	var bx := w * 0.5 - tw * 0.5
	var by := EDGE + BADGE_H + 2.0
	if on:
		c.draw_rect(Rect2(bx, by, tw, 17.0), Color(0.28, 0.2, 0.05, 0.72))
		c.draw_rect(Rect2(bx, by, tw, 17.0), Color(1.0, 0.8, 0.4, 0.85), false, 1.0)
	c.draw_string(font, Vector2(bx, by + 13.0), text, HORIZONTAL_ALIGNMENT_CENTER, tw, 11, col)
	# в режиме обзора подсказываем и название карты
	if on and main.arena != null:
		var t2: String = str(main.arena.map_title())
		c.draw_string(font, Vector2(0.0, by + 31.0), t2, HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color(1.0, 0.95, 0.82, 0.85))


func _draw_player_panel(c: Control, font: Font, player, pid: int, x: float, y: float) -> void:
	var col: Color = COL_P1 if pid == 1 else COL_P2
	var panel := Rect2(x, y, PANEL_W, PANEL_H)

	# полупрозрачная панель с тонкой рамкой цвета игрока
	c.draw_rect(panel, PANEL_BG)
	c.draw_rect(Rect2(x + 1.5, y + 1.5, PANEL_W - 3.0, 1.5), Color(1.0, 1.0, 1.0, 0.07))
	c.draw_rect(panel, Color(col.r, col.g, col.b, 0.85), false, 1.5)

	# аватар 32x32
	var ax := x + 5.0
	var ay := y + 5.0
	c.draw_rect(Rect2(ax, ay, 32.0, 32.0), col.darkened(0.68))
	c.draw_rect(Rect2(ax, ay, 32.0, 32.0), Color(col.r, col.g, col.b, 0.7), false, 1.5)
	_draw_mini_capybara(c, ax, ay, pid, col)
	if player != null and player.has_shield:
		c.draw_arc(Vector2(ax + 16.0, ay + 16.0), 18.0, 0.0, TAU, 20, Color(0.37, 0.78, 1.0, 0.9), 2.0)

	# имя
	c.draw_string(font, Vector2(x + 43.0, y + 14.0), "ИГРОК %d" % pid, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col.lightened(0.3))

	# пипсы побед
	var score := int(main.scores.get(pid, 0))
	var pips_w := float(rounds_to_win) * 8.0 - 2.0
	var pips_x := x + PANEL_W - 4.0 - pips_w
	for i in rounds_to_win:
		var filled: bool = i < score
		var px := pips_x + float(i) * 8.0
		c.draw_rect(Rect2(px, y + 7.0, 6.0, 6.0), col if filled else Color(0.24, 0.22, 0.2, 0.85))
		c.draw_rect(Rect2(px, y + 7.0, 6.0, 6.0), col.darkened(0.45) if filled else Color(0.0, 0.0, 0.0, 0.5), false, 1.0)

	# счёт
	c.draw_string(font, Vector2(x + 43.0, y + 36.0), str(score), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#f7ecd6"))

	# оружие: иконка тем же спрайтом, что в руках, + название и патроны
	var weapon_text := "—"
	if player != null:
		var sid: String = WeaponSprites.sprite_id(str(player.weapon.get("id", "pistol")))
		if player.weapon.has("sprite"):
			sid = str(player.weapon["sprite"])
		WeaponSprites.draw_weapon(c, sid, Vector2(x + 64.0, y + 30.0), 0.5, Vector2(16.0, 16.0))
		var ammo_val: int = int(player.ammo)
		weapon_text = "%s  %s" % [str(player.weapon.get("title", "—")), "∞" if ammo_val < 0 else str(ammo_val)]
	c.draw_string(font, Vector2(x + 82.0, y + 35.0), weapon_text, HORIZONTAL_ALIGNMENT_LEFT, PANEL_W - 85.0, 11, Color(0.88, 0.83, 0.74))


func _draw_mini_capybara(c: Control, ax: float, ay: float, pid: int, col: Color) -> void:
	var fur: Color = Color("#b07c4f") if pid == 1 else Color("#cfa36a")
	var fur_dark: Color = fur.darkened(0.3)
	# туловище и лапы
	c.draw_rect(Rect2(ax + 9.0, ay + 21.0, 14.0, 8.0), fur)
	c.draw_rect(Rect2(ax + 10.0, ay + 27.0, 4.0, 4.0), fur_dark)
	c.draw_rect(Rect2(ax + 18.0, ay + 27.0, 4.0, 4.0), fur_dark)
	# уши
	c.draw_rect(Rect2(ax + 6.0, ay + 3.0, 4.0, 4.0), fur_dark)
	c.draw_rect(Rect2(ax + 14.0, ay + 3.0, 4.0, 4.0), fur_dark)
	# голова и морда
	c.draw_rect(Rect2(ax + 4.0, ay + 7.0, 18.0, 12.0), fur)
	c.draw_rect(Rect2(ax + 18.0, ay + 11.0, 8.0, 8.0), fur.lightened(0.16))
	# глаза и нос
	c.draw_rect(Rect2(ax + 8.0, ay + 11.0, 3.0, 3.0), Color("#1b1410"))
	c.draw_rect(Rect2(ax + 14.0, ay + 11.0, 3.0, 3.0), Color("#1b1410"))
	c.draw_rect(Rect2(ax + 23.0, ay + 14.0, 3.0, 3.0), Color("#3a2317"))
	# бандана
	c.draw_rect(Rect2(ax + 4.0, ay + 18.0, 18.0, 3.0), col)


func _draw_cards(c: Control, font: Font, player, pid: int, x_start: float, y: float, dir: float) -> void:
	if player == null or player.abilities == null:
		return
	var slots: Array = player.abilities.slots
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var x: float = x_start + dir * float(i) * (CARD_W + CARD_GAP)
		_draw_card(c, font, slot, player, pid, Vector2(x, y))


func _draw_card(c: Control, font: Font, slot: Dictionary, player, pid: int, pos: Vector2) -> void:
	var col: Color = slot.get("color", Color.WHITE)
	var rect := Rect2(pos.x, pos.y, CARD_W, CARD_H)
	var uses_left: int = int(slot.get("uses_left", 1))
	var active: float = float(slot.get("active_left", 0.0))
	var cd: float = float(slot.get("cooldown_left", 0.0))
	var duration: float = float(slot.get("duration", 0.0))
	var id: String = str(slot.get("id", ""))
	var shield_active: bool = (id == "shield" and player.has_shield)
	var used_up: bool = (uses_left == 0 and active <= 0.0 and not shield_active)
	var dim := 0.5 if used_up else 1.0

	# полупрозрачный фон и тонкая рамка
	c.draw_rect(rect, CARD_BG_OFF if used_up else CARD_BG)
	c.draw_rect(rect, Color(col.r * dim, col.g * dim, col.b * dim, 0.9), false, 1.5)

	# иконка способности: цветной квадрат + белый пиксельный значок
	var icon := Rect2(pos.x + 3.0, pos.y + 3.0, 18.0, 18.0)
	c.draw_rect(icon, Color(col.r, col.g, col.b, 0.9 * dim))
	c.draw_rect(icon, col.darkened(0.55), false, 1.5)
	c.draw_rect(Rect2(icon.position.x + 2.0, icon.position.y + 2.0, 4.0, 2.0), Color(1.0, 1.0, 1.0, 0.35 * dim))
	_draw_glyph(c, id, Vector2(icon.position.x + 5.0, icon.position.y + 5.0), Color(1.0, 1.0, 1.0, 0.95 * dim))

	# бейдж клавиши
	var badge := Rect2(pos.x + 23.0, pos.y + 4.0, 16.0, 16.0)
	c.draw_rect(badge, col.darkened(0.72) if not used_up else Color(0.16, 0.16, 0.16))
	c.draw_rect(badge, Color(col.r * dim, col.g * dim, col.b * dim, 0.95), false, 1.5)
	c.draw_string(font, Vector2(badge.position.x, badge.position.y + 12.0), str(slot.get("key", "?")), HORIZONTAL_ALIGNMENT_CENTER, 16.0, 11, Color("#fff4dc") if not used_up else Color(0.6, 0.6, 0.6))

	# название (мелко, сокращённо) и статус/таймер
	var title: String = str(SHORT_TITLES.get(id, str(slot.get("title", ""))))
	var tx := pos.x + 42.0
	var tw := CARD_W - 45.0
	c.draw_string(font, Vector2(tx, pos.y + 13.0), title, HORIZONTAL_ALIGNMENT_LEFT, tw, 9, Color("#f7ecd6") if not used_up else Color(0.55, 0.55, 0.55))

	var status_text := "готово"
	var status_col := Color("#7ddc7d")
	if shield_active:
		status_text = "активен"
		status_col = col
	elif active > 0.0:
		status_text = "%.1f с" % active
		status_col = col
	elif cd > 0.0:
		status_text = "КД %.1f" % cd
		status_col = Color("#ffb347")
	elif uses_left == 0:
		status_text = "использ."
		status_col = Color(0.55, 0.55, 0.55)
	elif uses_left > 1:
		status_text = "x%d готово" % uses_left
	c.draw_string(font, Vector2(tx, pos.y + 27.0), status_text, HORIZONTAL_ALIGNMENT_LEFT, tw, 10, status_col)

	# нижняя полоска: остаток длительности или тонкий индикатор готовности
	if active > 0.0 and duration > 0.0:
		var frac: float = clampf(active / duration, 0.0, 1.0)
		c.draw_rect(Rect2(pos.x + 3.0, pos.y + CARD_H - 4.0, (CARD_W - 6.0) * frac, 2.0), col)
	elif not used_up:
		c.draw_rect(Rect2(pos.x + 3.0, pos.y + CARD_H - 4.0, CARD_W - 6.0, 2.0), Color(col.r, col.g, col.b, 0.35))


## Пиксельный значок 8x8 (склейка одинаковых пикселей в строке).
func _draw_glyph(c: Control, id: String, top_left: Vector2, col: Color) -> void:
	var rows: Array = GLYPHS.get(id, GLYPHS["_default"])
	for y in rows.size():
		var row: String = rows[y]
		var x := 0
		var n := row.length()
		while x < n:
			var ch := row[x]
			if ch == ".":
				x += 1
				continue
			var x2 := x + 1
			while x2 < n and row[x2] == ch:
				x2 += 1
			c.draw_rect(Rect2(top_left.x + float(x), top_left.y + float(y), float(x2 - x), 1.0), col)
			x = x2
