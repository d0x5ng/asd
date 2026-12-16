extends Node2D
class_name Arena
## Арена: набор карт двух типов и трёх тем оформления.
##
## Типы карт (см. MAPS):
##   • "maze" — лабиринт: 4 этажа, перекрытия с шахтами и уступами, стены (сплошные /
##     с проходом / низкие «ступени»), «антресоли» из односторонних платформ, тупики;
##   • "open" — открытая арена: широкие платформы, парящие острова, минимум стен,
##     простор для перестрелок и манёвров; внизу — вода (падение в неё = поражение).
##
## Темы (THEMES): "city" (ночной город с луной и красными металлическими площадками),
## "forest" (хвойный лес), "sweet" (сладкий мир: вафли, глазурь, шоколадные реки).
##
## Сетка тайлов 48x48: лабиринт 64x30 (3072x1440), открытые карты 40x24 (1920x1152).
## Генератор лабиринта проверяет достижимость (BFS по «клеткам, где можно стоять») и
## чинит изолированные карманы; BFS учитывает и батуты (подбрасывают вверх сквозь
## односторонние платформы). Коллизии собираются из объединённых прямоугольников,
## отрисовка — процедурный пиксель-арт (кэшируется движком, перерисовка при смене карты).
##
## Как добавить карту: дописать словарь в MAPS.
##   • лабиринт: {"id","title","kind":"maze","theme":"city","seed":<int>};
##   • открытая: {"id","title","kind":"open","theme":"forest","layout":"<имя>"} +
##     функция _layout_<имя>() (раскладка _fill(...), spawn_cells, pads_info, map_pickups).
## Как добавить батут: pads_info.append({"cell": Vector2i(c, r), "force": 1250.0}) —
##   cell — клетка, где СТОИТ игрок (поверхность под ней — пол/платформа).
## Как добавить пикап: map_pickups.append({"weapon": "<id>", "cell": Vector2i(c, r)}).

signal theme_changed(theme_id: String)

const BULLET_SCENE := preload("res://scenes/Bullet.tscn")
const PICKUP_SCENE := preload("res://scenes/WeaponPickup.tscn")
const PAD_SCRIPT := preload("res://scripts/BouncePad.gd")

const VIEW := Vector2(1280.0, 720.0)
const PLAYER_HALF_HEIGHT := 32.0
## Гравитация игрока (совпадает с Player.GRAVITY) — нужна для расчёта высоты полёта с батута.
const GRAVITY := 1500.0

const CELL := 48.0
const MAZE_COLS := 64
const MAZE_ROWS := 30
const OPEN_COLS := 40
const OPEN_ROWS := 24

const EMPTY := 0
const SOLID := 1
const PLATFORM := 2

## Этажи лабиринта: нижний ряд, где можно стоять, и верхняя свободная клетка этажа.
const FLOOR_BOTTOM: Array[int] = [28, 21, 14, 7]
const FLOOR_TOP: Array[int] = [23, 16, 9, 1]
## Ряды-перекрытия между этажами (в них прорезаются шахты).
const SLAB_ROWS: Array[int] = [8, 15, 22]
## Сила батутов в шахтах лабиринта.
const MAZE_PAD_FORCE := 1250.0
## Сила батутов на открытых картах (достаёт до островов; высота ≈ 560–610 px).
const OPEN_PAD_FORCE := 1350.0

## Карты. Карта выбирается случайно в начале каждого раунда (см. Main._pick_map).
const MAPS: Array[Dictionary] = [
	{"id": "city_maze", "title": "Городская крыша", "kind": "maze", "theme": "city", "seed": 73013},
	{"id": "forest_lake", "title": "Лесное озеро", "kind": "open", "theme": "forest", "layout": "lake"},
	{"id": "forest_islands", "title": "Лесные острова", "kind": "open", "theme": "forest", "layout": "islands"},
	{"id": "sweet_maze", "title": "Сладкий мир", "kind": "maze", "theme": "sweet", "seed": 73043},
	{"id": "forest_maze", "title": "Лесной лабиринт", "kind": "maze", "theme": "forest", "seed": 73027},
	{"id": "forest_canopy", "title": "Хвойный лес", "kind": "open", "theme": "forest", "layout": "canopy"},
]

const THEMES: Dictionary = {
	"city": {
		"id": "city", "name": "Ночной город", "gravity_scale": 1.0,
		"sky_top": Color("#070b1e"), "sky_bottom": Color("#2e3268"),
		"far": Color("#1a2447"), "near": Color("#0e1428"),
		"sun": Color("#f4f1dc"), "outline": Color("#070910"),
		"solid_fill": Color("#4a4f60"), "solid_alt": Color("#565c6f"),
		"solid_top": Color("#e0563f"), "solid_top_hi": Color("#ffb08a"), "solid_line": Color("#232838"),
		"plat_top": Color("#e0563f"), "plat_body": Color("#7d2a21"), "plat_trim": Color("#ffb08a"),
		"wall_color": Color("#d4442f"),
		"maze_step": Vector2i(3, 6), "maze_closed": 0.36,
	},
	"forest": {
		"id": "forest", "name": "Хвойный лес", "gravity_scale": 1.0,
		"sky_top": Color("#2f6b5a"), "sky_bottom": Color("#b4ddc7"),
		"far": Color("#3c7a5c"), "near": Color("#24503c"),
		"sun": Color("#fff2b0"), "outline": Color("#16261c"),
		"solid_fill": Color("#666b62"), "solid_alt": Color("#757b70"),
		"solid_top": Color("#6fa24a"), "solid_top_hi": Color("#8fc463"), "solid_line": Color("#3f443b"),
		"plat_top": Color("#c8c8cc"), "plat_body": Color("#6f6f74"), "plat_trim": Color("#f09a2e"),
		"wall_color": Color("#8a8a90"),
		"maze_step": Vector2i(4, 7), "maze_closed": 0.24,
	},
	"sweet": {
		"id": "sweet", "name": "Сладкий мир", "gravity_scale": 0.92,
		"sky_top": Color("#7fb6d0"), "sky_bottom": Color("#d9eff9"),
		"far": Color("#e77fb0"), "near": Color("#c2578a"),
		"sun": Color("#ffe066"), "outline": Color("#442211"),
		"solid_fill": Color("#c8762f"), "solid_alt": Color("#b96a29"),
		"solid_top": Color("#ff77aa"), "solid_top_hi": Color("#ffb3d3"), "solid_line": Color("#8f4f1e"),
		"plat_top": Color("#f7c961"), "plat_body": Color("#e0993c"), "plat_trim": Color("#ff77aa"),
		"wall_color": Color("#c8762f"),
		"maze_step": Vector2i(3, 5), "maze_closed": 0.28,
	},
}

var theme: Dictionary = THEMES["city"]
var gravity_scale := 1.0

var map_index := 0
var map_def: Dictionary = {}
var cols := MAZE_COLS
var rows := MAZE_ROWS
var world_size := Vector2(CELL * MAZE_COLS, CELL * MAZE_ROWS)
var water_rows := 0

var grid := PackedByteArray()
var solid_rects: Array[Rect2] = []
var platform_rects: Array[Rect2] = []
var spawn_cells: Array[Vector2i] = [Vector2i(3, 28), Vector2i(60, 7)]
var pickup_spots: Array[Vector2] = []
var walls_info: Array[Dictionary] = []
## Батуты карты: {"cell": Vector2i, "force": float}.
var pads_info: Array[Dictionary] = []
## Фиксированные пикапы карты: {"weapon": String, "cell": Vector2i}.
var map_pickups: Array[Dictionary] = []
var last_repairs := 0

var platforms_node: Node2D
var walls_node: Node2D
var projectiles_node: Node2D
var pickups_node: Node2D
var pads_node: Node2D
var _bullet_bounds := Rect2(-200.0, -200.0, world_size.x + 400.0, world_size.y + 400.0)


func _ready() -> void:
	platforms_node = _get_or_make("Platforms")
	walls_node = _get_or_make("Walls")
	projectiles_node = _get_or_make("Projectiles")
	pickups_node = _get_or_make("Pickups")
	pads_node = _get_or_make("Pads")
	build_map(0)


func _get_or_make(node_name: String) -> Node2D:
	var n := get_node_or_null(node_name)
	if n == null:
		n = Node2D.new()
		n.name = node_name
		add_child(n)
	return n as Node2D


# ---------------------------------------------------------------- карты / темы / мир

## Построить карту по индексу из MAPS (по кругу). Пересобирает сетку, коллизии,
## батуты, фиксированные пикапы и перерисовывает арену.
func build_map(index: int) -> void:
	map_index = posmod(index, MAPS.size())
	map_def = MAPS[map_index]
	theme = THEMES[str(map_def["theme"])]
	gravity_scale = float(theme["gravity_scale"])
	water_rows = 0
	walls_info.clear()
	pads_info.clear()
	map_pickups.clear()

	if str(map_def["kind"]) == "maze":
		_generate_maze(int(map_def["seed"]))
	else:
		_generate_open(str(map_def.get("layout", "lake")))

	_finalize_layout()
	_build_collision()
	_build_pads()
	_bullet_bounds = Rect2(-200.0, -200.0, world_size.x + 400.0, world_size.y + 400.0)
	queue_redraw()
	theme_changed.emit(theme_id())
	_spawn_map_pickups()


func theme_id() -> String:
	return str(theme["id"])


func theme_name() -> String:
	return str(theme["name"])


func map_id() -> String:
	return str(map_def.get("id", ""))


func map_title() -> String:
	return str(map_def.get("title", ""))


func map_kind() -> String:
	return str(map_def.get("kind", "maze"))


func maps_total() -> int:
	return MAPS.size()


func get_world_rect() -> Rect2:
	return Rect2(0.0, 0.0, world_size.x, world_size.y)


## Вода внизу открытых карт: y верхней кромки (или -1, если воды нет).
func water_top_y() -> float:
	if water_rows <= 0:
		return -1.0
	return float(rows - water_rows) * CELL


## Погиб ли игрок от падения (утонул / улетел за пределы арены).
func is_fall_death(pos: Vector2) -> bool:
	if water_rows > 0:
		return pos.y + PLAYER_HALF_HEIGHT > water_top_y() + 12.0
	return pos.y > world_size.y + 72.0


# ---------------------------------------------------------------- сетка тайлов

func _alloc_grid() -> void:
	grid = PackedByteArray()
	grid.resize(cols * rows)
	grid.fill(EMPTY)


func _tile(c: int, r: int) -> int:
	if c < 0 or c >= cols or r < 0 or r >= rows:
		return SOLID
	if grid.size() < cols * rows:
		return SOLID
	return grid[r * cols + c]


func _set_tile(c: int, r: int, v: int) -> void:
	if c < 0 or c >= cols or r < 0 or r >= rows:
		return
	grid[r * cols + c] = v


## Прямоугольник клеток [c0..c1] x [r0..r1] одним типом тайла (для ручных карт).
func _fill(c0: int, r0: int, c1: int, r1: int, kind: int) -> void:
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			_set_tile(c, r, kind)


func _column_has_wall(c: int, top: int, bottom: int) -> bool:
	for r in range(top, bottom + 1):
		if _tile(c, r) == SOLID:
			return true
	return false


# ---------------------------------------------------------------- лабиринт

func _generate_maze(seed_value: int) -> void:
	cols = MAZE_COLS
	rows = MAZE_ROWS
	world_size = Vector2(float(cols) * CELL, float(rows) * CELL)
	spawn_cells = [Vector2i(3, 28), Vector2i(60, 7)]
	_alloc_grid()

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	# внешний контур мира
	for c in cols:
		_set_tile(c, 0, SOLID)
		_set_tile(c, rows - 1, SOLID)
	for r in rows:
		_set_tile(0, r, SOLID)
		_set_tile(cols - 1, r, SOLID)

	# перекрытия между этажами
	for sr in SLAB_ROWS:
		for c in range(1, cols - 1):
			_set_tile(c, sr, SOLID)

	# шахты: проём в перекрытии + уступы-платформы через каждые 2 клетки (по две шахты
	# на перекрытие) + батут на дне шахты для быстрого подъёма наверх
	var shaft_cols: Array[int] = []
	for sr in SLAB_ROWS:
		var s1 := rng.randi_range(8, 23)
		var s2 := rng.randi_range(38, 54)
		for sc in [s1, s2]:
			for d in 3:
				var col: int = sc + d
				shaft_cols.append(col)
				_set_tile(col, sr, EMPTY)
				for pr in [sr + 1, sr + 3, sr + 5]:
					if pr < rows - 1:
						_set_tile(col, pr, PLATFORM)
			pads_info.append({"cell": Vector2i(sc + 1, sr + 6), "force": MAZE_PAD_FORCE})

	var step: Vector2i = theme["maze_step"]
	var closed_p: float = float(theme["maze_closed"])
	var step_p := 0.26

	# стены на каждом этаже: сплошные (closed), с проходом у пола (door), низкие «ступени» (step)
	for f in 4:
		var bottom: int = FLOOR_BOTTOM[f]
		var top: int = FLOOR_TOP[f]
		var c := 5
		while true:
			c += rng.randi_range(step.x, step.y)
			if c > cols - 9:
				break
			var thick := 1 if rng.randf() < 0.72 else 2
			var blocked := false
			for cc in range(c, c + thick):
				if cc <= 6 or cc >= cols - 7 or shaft_cols.has(cc):
					blocked = true
			if blocked:
				continue
			var roll := rng.randf()
			var kind := "door"
			if roll < closed_p:
				kind = "closed"
			elif roll < closed_p + step_p:
				kind = "step"
			var wcols: Array[int] = []
			for cc in range(c, c + thick):
				wcols.append(cc)
				match kind:
					"closed":
						for rr in range(top, bottom + 1):
							_set_tile(cc, rr, SOLID)
					"step":
						for rr in range(bottom - 1, bottom + 1):
							_set_tile(cc, rr, SOLID)
					_:
						for rr in range(top, bottom - 1):
							_set_tile(cc, rr, SOLID)
			walls_info.append({"cols": wcols, "top": top, "bottom": bottom, "kind": kind})
			c += thick - 1

		# «антресоли»: односторонние платформы на высоте 2 и 4 клеток над полом
		_place_decks(rng, bottom, top, shaft_cols)

	# батуты: если под выбранной клеткой дна шахты оказался проём другого перекрытия,
	# сдвигаем батут в соседнюю колонку шахты, где есть твёрдый пол
	_validate_maze_pads()


func _pad_cell_ok(cell: Vector2i) -> bool:
	if _tile(cell.x, cell.y) != EMPTY:
		return false
	if _tile(cell.x, cell.y + 1) != SOLID:
		return false   # под ногами нет твёрдой опоры (проём шахты)
	if _tile(cell.x, cell.y - 1) == SOLID:
		return false   # нет места над головой
	return true


func _validate_maze_pads() -> void:
	var fixed: Array[Dictionary] = []
	for p in pads_info:
		var cell: Vector2i = p["cell"]
		if _pad_cell_ok(cell):
			fixed.append(p)
			continue
		for dx in [-1, 1]:
			var c2 := Vector2i(cell.x + dx, cell.y)
			if _pad_cell_ok(c2):
				fixed.append({"cell": c2, "force": p["force"]})
				break
	pads_info = fixed


## Односторонние платформы-«антресоли» внутри этажа (нижний ярус и верхний над ним).
func _place_decks(rng: RandomNumberGenerator, bottom: int, top: int, shaft_cols: Array[int]) -> void:
	var tier1 := bottom - 1
	var tier2 := bottom - 3
	if tier1 <= top or tier2 <= top:
		return

	# нижний ярус (2 клетки над полом — достаётся прыжком)
	var c := 7
	while c <= cols - 8:
		if _tile(c, tier1) != EMPTY or shaft_cols.has(c) or _column_has_wall(c, top, bottom):
			c += 1
			continue
		var start := c
		while c <= cols - 8 and _tile(c, tier1) == EMPTY and not shaft_cols.has(c) and not _column_has_wall(c, top, bottom):
			c += 1
		var run_len := c - start
		if run_len >= 3 and rng.randf() < 0.85:
			var pad := 0
			if run_len >= 6:
				pad = rng.randi_range(0, 1)
			var a := start + pad
			var b := c - 1 - pad
			if b - a >= 1:
				for x in range(a, b + 1):
					_set_tile(x, tier1, PLATFORM)

	# верхний ярус (4 клетки над полом) — только над нижним, чтобы гарантированно доставать прыжком
	c = 7
	while c <= cols - 8:
		if _tile(c, tier2) != EMPTY or shaft_cols.has(c) or _column_has_wall(c, top, bottom):
			c += 1
			continue
		if _tile(c, tier1) != PLATFORM or _tile(c, tier1 - 1) == SOLID:
			c += 1
			continue
		var start2 := c
		while c <= cols - 8 and _tile(c, tier2) == EMPTY and not shaft_cols.has(c) \
				and not _column_has_wall(c, top, bottom) and _tile(c, tier1) == PLATFORM and _tile(c, tier1 - 1) == EMPTY:
			c += 1
		var run2 := c - start2
		if run2 >= 2 and rng.randf() < 0.7:
			for x in range(start2, c):
				_set_tile(x, tier2, PLATFORM)


# ---------------------------------------------------------------- открытые карты

func _generate_open(layout: String) -> void:
	cols = OPEN_COLS
	rows = OPEN_ROWS
	world_size = Vector2(float(cols) * CELL, float(rows) * CELL)
	_alloc_grid()
	match layout:
		"islands":
			_layout_islands()
		"canopy":
			_layout_canopy()
		_:
			_layout_lake()


## Образец «Лесная открытая №1» — «Лесное озеро»:
## хвойный лес, внизу вода; одна широкая платформа по центру и маленькая площадка
## сверху на колонне; наверху фиолетовый пикап (плазма); спавны слева и справа на
## центральной платформе; батут под верхней площадкой подбрасывает наверх.
func _layout_lake() -> void:
	water_rows = 3
	# широкая центральная платформа (каменная плита с травой) и её утолщение
	_fill(5, 15, 34, 15, SOLID)
	_fill(8, 16, 31, 16, SOLID)
	# колонна, на которой стоит верхняя площадка
	_fill(19, 9, 20, 14, SOLID)
	# маленькая верхняя площадка — односторонняя: сквозь неё пролетает батут
	_fill(16, 8, 23, 8, PLATFORM)

	spawn_cells = [Vector2i(9, 14), Vector2i(30, 14)]
	pads_info = [
		{"cell": Vector2i(17, 14), "force": OPEN_PAD_FORCE},
	]
	map_pickups = [
		{"weapon": "pistol", "cell": Vector2i(13, 14)},
		{"weapon": "shotgun", "cell": Vector2i(27, 14)},
		{"weapon": "plasma", "cell": Vector2i(20, 7)},   # фиолетовый пикап наверху
	]


## Образец «Лесная открытая №2» — «Лесные острова»:
## широкая нижняя каменная платформа с травой и уступами; три парящих каменных
## острова сверху (большой слева, средний по центру-справа, небольшой справа);
## оружие на островах и внизу; батуты на нижней платформе под каждым островом.
func _layout_islands() -> void:
	water_rows = 2
	# нижняя платформа с утолщением и тремя уступами
	_fill(4, 20, 35, 20, SOLID)
	_fill(6, 21, 33, 21, SOLID)
	_fill(7, 19, 10, 19, SOLID)      # левый уступ
	_fill(18, 19, 21, 19, SOLID)     # центральный выступ
	_fill(29, 19, 32, 19, SOLID)     # правый уступ
	# три парящих каменных острова (односторонние — сквозь них пролетает батут)
	_fill(5, 11, 13, 11, PLATFORM)   # большой слева
	_fill(19, 8, 26, 8, PLATFORM)    # средний по центру-справа
	_fill(29, 12, 35, 12, PLATFORM)  # небольшой справа

	spawn_cells = [Vector2i(5, 19), Vector2i(34, 19)]
	pads_info = [
		{"cell": Vector2i(12, 19), "force": OPEN_PAD_FORCE},   # под большим островом
		{"cell": Vector2i(23, 19), "force": OPEN_PAD_FORCE},   # под средним островом
		{"cell": Vector2i(33, 19), "force": OPEN_PAD_FORCE},   # под малым островом
	]
	map_pickups = [
		{"weapon": "shotgun", "cell": Vector2i(9, 10)},    # большой остров
		{"weapon": "sniper", "cell": Vector2i(22, 7)},     # средний остров
		{"weapon": "plasma", "cell": Vector2i(32, 11)},    # малый остров
		{"weapon": "pistol", "cell": Vector2i(14, 19)},    # внизу
		{"weapon": "shotgun", "cell": Vector2i(26, 19)},   # внизу
	]


# ---------------------------------------------------------------- проверка достижимости (BFS)

## Можно ли стоять в клетке (c, r): клетка пуста, над головой нет твёрдого блока
## (односторонняя платформа над головой не мешает), а под ногами опора.
## Open map "Canopy": dense forest vibe (forest theme), blue water below,
## two side stone platforms, vertical wooden masts with crossbars, and two
## floating center islands (middle + top). Semi-open vertical arena.
func _layout_canopy() -> void:
	water_rows = 2

	# --- Lower side platforms (stone/grass) ---
	_fill(1, 19, 12, 21, SOLID)
	_fill(2, 18, 11, 18, SOLID)
	_fill(1, 18, 1, 18, SOLID)
	_fill(12, 18, 12, 18, SOLID)

	_fill(27, 19, 38, 21, SOLID)
	_fill(28, 18, 37, 18, SOLID)
	_fill(27, 18, 27, 18, SOLID)
	_fill(38, 18, 38, 18, SOLID)

	# Small ledges on lower platforms
	_fill(5, 16, 6, 16, PLATFORM)
	_fill(33, 16, 34, 16, PLATFORM)

	# --- Vertical wooden masts (pillars) with crossbars ---
	# Left mast
	_fill(10, 11, 10, 17, SOLID)
	_fill(6, 14, 9, 14, PLATFORM)
	_fill(7, 12, 9, 12, PLATFORM)
	# Right mast
	_fill(29, 11, 29, 17, SOLID)
	_fill(30, 14, 33, 14, PLATFORM)
	_fill(30, 12, 32, 12, PLATFORM)

	# --- Middle floating island (big, stepped bottom) ---
	_fill(14, 11, 25, 11, SOLID)
	_fill(15, 12, 24, 12, SOLID)
	_fill(17, 13, 22, 13, SOLID)
	# Side ledges on middle island
	_fill(12, 11, 13, 11, PLATFORM)
	_fill(26, 11, 27, 11, PLATFORM)

	# --- Top floating island (small) ---
	_fill(17, 5, 22, 5, SOLID)
	_fill(18, 6, 21, 6, SOLID)
	_fill(15, 6, 16, 6, PLATFORM)
	_fill(23, 6, 24, 6, PLATFORM)

	# --- Spawns (lower side platforms) ---
	spawn_cells = [Vector2i(4, 17), Vector2i(35, 17)]

	# --- Jump pads for vertical routes ---
	pads_info = [
		{"cell": Vector2i(3, 17), "force": OPEN_PAD_FORCE},    # left up to middle
		{"cell": Vector2i(36, 17), "force": OPEN_PAD_FORCE},   # right up to middle
		{"cell": Vector2i(20, 10), "force": OPEN_PAD_FORCE},   # middle up to top
	]

	# --- Weapon pickups ---
	map_pickups = [
		{"weapon": "shotgun", "cell": Vector2i(6, 17)},    # lower left
		{"weapon": "sniper", "cell": Vector2i(33, 17)},    # lower right
		{"weapon": "plasma", "cell": Vector2i(13, 10)},    # middle island left ledge
		{"weapon": "pistol", "cell": Vector2i(26, 10)},    # middle island right ledge
		{"weapon": "sniper", "cell": Vector2i(20, 4)},     # top island
	]

func _is_standable(c: int, r: int) -> bool:
	if c < 1 or c > cols - 2 or r < 1 or r > rows - 2:
		return false
	if _tile(c, r) != EMPTY or _tile(c, r - 1) == SOLID:
		return false
	var below := _tile(c, r + 1)
	return below == SOLID or below == PLATFORM


func _pad_force_at(c: int, r: int) -> float:
	for p in pads_info:
		var cell: Vector2i = p["cell"]
		if cell.x == c and cell.y == r:
			return float(p["force"])
	return 0.0


## Соседние «клетки стояния», достижимые из (c, r) прыжком/шагом/падением/батутом.
func _neighbors(c: int, r: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []

	# 1) шаг в сторону
	for dx in [-1, 1]:
		if _is_standable(c + dx, r):
			out.append(Vector2i(c + dx, r))

	# 2) прыжок вверх на 1 или 2 клетки (в т.ч. в сторону)
	for dy in [1, 2]:
		for dx in range(-2, 3):
			var c2: int = c + dx
			var r2: int = r - int(dy)
			if not _is_standable(c2, r2):
				continue
			if dy == 2 and _tile(c, r - 2) == SOLID:
				continue
			var ok := true
			var step := 0 if dx == 0 else (1 if dx > 0 else -1)
			var m := c + step
			while m != c2:
				if _tile(m, r - 1) == SOLID or _tile(m, r - 2) == SOLID:
					ok = false
					break
				m += step
			if ok:
				out.append(Vector2i(c2, r2))

	# 3) спрыгнуть вниз / перепрыгнуть провал / провалиться сквозь платформу
	for dx in range(-3, 4):
		var c2b: int = c + dx
		if c2b < 1 or c2b > cols - 2:
			continue
		var step_b := 0 if dx == 0 else (1 if dx > 0 else -1)
		if dx != 0:
			# проход по воздуху на высоте тела
			var ok_b := true
			var mb := c + step_b
			while mb != c2b:
				if _tile(mb, r) != EMPTY or _tile(mb, r - 1) == SOLID:
					ok_b = false
					break
				mb += step_b
			if not ok_b:
				continue
			if _tile(c2b, r) != EMPTY or _tile(c2b, r - 1) == SOLID:
				continue
			if _is_standable(c2b, r):
				if absi(dx) >= 2:
					out.append(Vector2i(c2b, r))   # прыжок через провал
				continue
		else:
			var below := _tile(c, r + 1)
			if below == SOLID:
				continue   # под нами глухой пол — падать некуда
		# ищем приземление ниже
		var rr := r + 1
		var platform_added := false
		while rr < rows - 1:
			var t := _tile(c2b, rr)
			if t == SOLID:
				break
			if t == PLATFORM and not platform_added and rr - 1 > r and _is_standable(c2b, rr - 1):
				out.append(Vector2i(c2b, rr - 1))
				platform_added = true
			rr += 1
		if _tile(c2b, rr) == SOLID and rr - 1 > r and _is_standable(c2b, rr - 1):
			out.append(Vector2i(c2b, rr - 1))

	# 4) батут под ногами: подбрасывает вверх сквозь односторонние платформы
	#    (высота подъёма = force² / (2·g·CELL) клеток; твёрдые блоки не пробить)
	var pf := _pad_force_at(c, r)
	if pf > 0.0:
		var g: float = GRAVITY * gravity_scale
		var max_dy: int = int(floor(pf * pf / (2.0 * g * CELL) - 0.5))
		for dy in range(1, max_dy + 1):
			var r2p: int = r - dy
			if r2p < 1:
				break
			if _tile(c, r2p) == SOLID:
				break
			if _is_standable(c, r2p):
				out.append(Vector2i(c, r2p))
	return out


func _compute_reachability() -> PackedByteArray:
	var total := cols * rows
	var seen := PackedByteArray()
	seen.resize(total)
	seen.fill(0)
	if spawn_cells.is_empty():
		return seen
	var start: Vector2i = spawn_cells[0]
	if not _is_standable(start.x, start.y):
		return seen
	var queue: Array[Vector2i] = [start]
	seen[start.y * cols + start.x] = 1
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for nxt in _neighbors(cur.x, cur.y):
			var ni: int = nxt.y * cols + nxt.x
			if seen[ni] == 0:
				seen[ni] = 1
				queue.append(nxt)
	return seen


## Проверяет, что все «полы» этажей и оба спавна достижимы из старта; иначе превращает
## ближайшую глухую стену в стену с проходом. Возвращает число починок.
func _validate_and_repair() -> int:
	var fixes := 0
	for attempt in 40:
		var seen := _compute_reachability()
		var bad := Vector2i(-1, -1)
		for f in 4:
			var bottom: int = FLOOR_BOTTOM[f]
			for c in range(1, cols - 1):
				if _is_standable(c, bottom) and seen[bottom * cols + c] == 0:
					bad = Vector2i(c, bottom)
					break
			if bad.x >= 0:
				break
		if bad.x < 0:
			if spawn_cells.size() > 1:
				var sb: Vector2i = spawn_cells[1]
				if seen[sb.y * cols + sb.x] == 0:
					bad = sb
			if bad.x < 0:
				break

		# ищем ближайшую глухую стену на этом этаже
		var best_i := -1
		var best_d := 99999
		for i in walls_info.size():
			var w: Dictionary = walls_info[i]
			if str(w["kind"]) != "closed" or int(w["bottom"]) != bad.y:
				continue
			var wcols: Array = w["cols"]
			var d: int = absi(int(wcols[0]) - bad.x)
			if d < best_d:
				best_d = d
				best_i = i
		if best_i < 0:
			for i in walls_info.size():
				var w2: Dictionary = walls_info[i]
				if int(w2["bottom"]) != bad.y or str(w2["kind"]) == "door":
					continue
				var cols2: Array = w2["cols"]
				var d2: int = absi(int(cols2[0]) - bad.x)
				if d2 < best_d:
					best_d = d2
					best_i = i
		if best_i < 0:
			break

		var w3: Dictionary = walls_info[best_i]
		var bottom_row: int = int(w3["bottom"])
		var top_row: int = int(w3["top"])
		for cc in w3["cols"]:
			for rr in range(top_row, bottom_row + 1):
				if rr >= bottom_row - 1:
					_set_tile(int(cc), rr, EMPTY)
		w3["kind"] = "door"
		fixes += 1
	return fixes


func _finalize_layout() -> void:
	var is_maze: bool = str(map_def.get("kind", "maze")) == "maze"
	last_repairs = _validate_and_repair() if is_maze else 0
	var seen := _compute_reachability()

	var pad_cells := {}
	for p in pads_info:
		pad_cells[p["cell"]] = true
	var fixed_cells := {}
	for pk in map_pickups:
		fixed_cells[pk["cell"]] = true

	pickup_spots.clear()
	for r in range(1, rows - 1):
		for c in range(1, cols - 1):
			if seen[r * cols + c] == 0 or not _is_standable(c, r):
				continue
			if is_maze and (c * 7 + r * 13) % 3 != 0:
				continue   # в лабиринте прореживаем, чтобы точки подбора были разнесены
			if pad_cells.has(Vector2i(c, r)) or fixed_cells.has(Vector2i(c, r)):
				continue
			var is_spawn := false
			for sc in spawn_cells:
				if Vector2i(c, r) == sc:
					is_spawn = true
			if is_spawn:
				continue
			pickup_spots.append(Vector2((float(c) + 0.5) * CELL, float(r + 1) * CELL - 34.0))

	solid_rects = _merge_tiles(SOLID)
	platform_rects = _merge_tiles(PLATFORM)


# ---------------------------------------------------------------- коллизии (объединение прямоугольников)

## Жадно сливает одинаковые тайлы в крупные прямоугольники (меньше коллизийных форм).
func _merge_tiles(kind: int) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var used := PackedByteArray()
	used.resize(cols * rows)
	used.fill(0)
	for r in rows:
		var c := 0
		while c < cols:
			if _tile(c, r) != kind or used[r * cols + c] == 1:
				c += 1
				continue
			var w := 1
			while c + w < cols and _tile(c + w, r) == kind and used[r * cols + c + w] == 0:
				w += 1
			var h := 1
			while r + h < rows:
				var fits := true
				for k in w:
					if _tile(c + k, r + h) != kind or used[(r + h) * cols + c + k] == 1:
						fits = false
						break
				if not fits:
					break
				h += 1
			for rr in h:
				for k in w:
					used[(r + rr) * cols + c + k] = 1
			rects.append(Rect2(float(c) * CELL, float(r) * CELL, float(w) * CELL, float(h) * CELL))
			c += w
	return rects


func _build_collision() -> void:
	for child in platforms_node.get_children():
		if child is StaticBody2D:
			var old_body := child as StaticBody2D
			old_body.collision_layer = 0
			old_body.collision_mask = 0
			old_body.queue_free()

	# твёрдые стены и полы (слой 1)
	var solid := StaticBody2D.new()
	solid.name = "MazeSolid"
	solid.collision_layer = 1
	solid.collision_mask = 0
	platforms_node.add_child(solid)
	for r in solid_rects:
		var shape := RectangleShape2D.new()
		shape.size = r.size
		var cs := CollisionShape2D.new()
		cs.shape = shape
		cs.position = r.get_center()
		solid.add_child(cs)

	# односторонние платформы-«антресоли», острова и уступы (слой 2)
	var one_way := StaticBody2D.new()
	one_way.name = "MazePlatforms"
	one_way.collision_layer = 2
	one_way.collision_mask = 0
	platforms_node.add_child(one_way)
	for r in platform_rects:
		var shape2 := RectangleShape2D.new()
		shape2.size = Vector2(r.size.x, 14.0)
		var cs2 := CollisionShape2D.new()
		cs2.shape = shape2
		cs2.position = Vector2(r.get_center().x, r.position.y + 7.0)
		cs2.one_way_collision = true
		cs2.one_way_collision_margin = 4.0
		one_way.add_child(cs2)


# ---------------------------------------------------------------- батуты и фиксированные пикапы

func _build_pads() -> void:
	if pads_node == null:
		return
	for child in pads_node.get_children():
		pads_node.remove_child(child)
		child.queue_free()
	for p in pads_info:
		var cell: Vector2i = p["cell"]
		var pad = PAD_SCRIPT.new()
		pad.name = "BouncePad_%d_%d" % [cell.x, cell.y]
		# origin батута — точка на опорной поверхности (верх клетки под ногами игрока)
		pad.position = Vector2((float(cell.x) + 0.5) * CELL, float(cell.y + 1) * CELL)
		pads_node.add_child(pad)
		pad.setup(float(p.get("force", MAZE_PAD_FORCE)))


func _spawn_map_pickups() -> void:
	if pickups_node == null:
		return
	for pk in map_pickups:
		var cell: Vector2i = pk["cell"]
		spawn_pickup(str(pk["weapon"]), Vector2((float(cell.x) + 0.5) * CELL, float(cell.y + 1) * CELL - 34.0))


# ---------------------------------------------------------------- запросы к арене

## Есть ли односторонняя платформа прямо под ногами (для падения вниз).
func is_one_way_below(pos: Vector2) -> bool:
	var feet_y := pos.y + PLAYER_HALF_HEIGHT
	var r := int(floor((feet_y + 4.0) / CELL))
	for dc in [-1, 0, 1]:
		var c := int(floor((pos.x + float(dc) * 14.0) / CELL))
		if _tile(c, r) == PLATFORM:
			return true
	return false


func get_spawn_points() -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for sc in spawn_cells:
		pts.append(Vector2((float(sc.x) + 0.5) * CELL, float(sc.y + 1) * CELL - PLAYER_HALF_HEIGHT))
	return pts


## Ближайшая поверхность (пол/платформа) под точкой x, начиная с высоты from_y.
func _surface_below(x: float, from_y: float) -> float:
	var c := clampi(int(floor(x / CELL)), 0, cols - 1)
	var r := clampi(int(floor((from_y + PLAYER_HALF_HEIGHT + 2.0) / CELL)), 0, rows - 1)
	while r < rows:
		var t := _tile(c, r)
		if t == SOLID or t == PLATFORM:
			return float(r) * CELL
		r += 1
	return world_size.y - CELL


## Случайная точка для спавна оружия — только на достижимых клетках, подальше от игроков.
func get_random_pickup_spot(avoid: Array, occupied: Array) -> Vector2:
	if pickup_spots.is_empty():
		return get_spawn_points()[0] + Vector2(120.0, 0.0)
	var pool := pickup_spots.duplicate()
	pool.shuffle()
	var fallback := Vector2.ZERO
	var has_fallback := false
	for s in pool:
		var ok_near := true
		for o in occupied:
			if (o as Vector2).distance_to(s) < 140.0:
				ok_near = false
				break
		if not ok_near:
			continue
		if not has_fallback:
			fallback = s
			has_fallback = true
		var far := true
		for a in avoid:
			if (a as Vector2).distance_to(s) < 420.0:
				far = false
				break
		if far:
			return s
	if has_fallback:
		return fallback
	return pool[0]


# ---------------------------------------------------------------- сущности

func spawn_bullet(origin: Vector2, dir: Vector2, speed: float, shooter_id: int, color: Color, radius: float = 5.0) -> void:
	var b: Bullet = BULLET_SCENE.instantiate()
	b.bounds = _bullet_bounds
	projectiles_node.add_child(b)
	b.setup(origin, dir, speed, shooter_id, color, radius)


func spawn_pickup(weapon_id: String, pos: Vector2) -> WeaponPickup:
	var p: WeaponPickup = PICKUP_SCENE.instantiate()
	pickups_node.add_child(p)
	p.position = pos
	p.setup(weapon_id)
	return p


## Вертикальная стенка способности высотой blocks*48 px. Блокирует пули и движение.
func spawn_wall(center_pos: Vector2, facing: int, blocks: int = 3, life: float = 8.0) -> StaticBody2D:
	var block := CELL
	var width := 32.0
	var height := block * float(blocks)

	var x := clampf(center_pos.x + float(facing) * 62.0, CELL + width * 0.5, world_size.x - CELL - width * 0.5)
	var bottom := minf(_surface_below(x, center_pos.y), world_size.y - CELL)
	if water_rows > 0:
		bottom = minf(bottom, water_top_y())
	var top := maxf(bottom - height, 24.0)
	height = bottom - top

	var body := StaticBody2D.new()
	body.name = "AbilityWall"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector2(x, (top + bottom) * 0.5)

	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, height)
	cs.shape = shape
	body.add_child(cs)

	var wall_col: Color = theme["wall_color"]
	var n_blocks := maxi(1, int(round(height / block)))
	for i in n_blocks:
		var cr := ColorRect.new()
		cr.color = wall_col if i % 2 == 0 else wall_col.darkened(0.18)
		cr.size = Vector2(width - 4.0, height / float(n_blocks) - 4.0)
		cr.position = Vector2(-(width - 4.0) * 0.5, -height * 0.5 + float(i) * (height / float(n_blocks)) + 2.0)
		body.add_child(cr)

	walls_node.add_child(body)

	if life > 0.0:
		var timer := get_tree().create_timer(life)
		timer.timeout.connect(_safe_free.bind(body))
	return body


func _safe_free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()


## Убрать пули, пикапы и стены (между раундами).
## Удаление откладывается через call_deferred: метод может вызываться изнутри
## физического колбэка (попадание пули → смерть → конец раунда).
func clear_transients() -> void:
	for container in [projectiles_node, pickups_node, walls_node]:
		if container == null:
			continue
		for child in container.get_children():
			if child is WeaponPickup:
				var pickup := child as WeaponPickup
				pickup.taken = true
				pickup.remove_from_group("weapon_pickups")
			elif child is Bullet:
				(child as Bullet).disable()
			call_deferred("_detach_and_free", container, child)


func clear_projectiles() -> void:
	if projectiles_node == null:
		return
	for child in projectiles_node.get_children():
		if child is Bullet:
			(child as Bullet).disable()
		call_deferred("_detach_and_free", projectiles_node, child)


func _detach_and_free(container: Node, child: Node) -> void:
	if not is_instance_valid(container) or not is_instance_valid(child):
		return
	if child.get_parent() == container:
		container.remove_child(child)
	child.queue_free()


# ---------------------------------------------------------------- отрисовка (пиксель-арт)

## Пиксельный круг по сетке px (мелкие — 4 px, крупные фоновые — 8 px).
func _px_circle(center: Vector2, radius: float, color: Color, px: float = 4.0) -> void:
	var r := int(ceil(radius / px))
	var r2 := (radius / px) * (radius / px)
	for iy in range(-r, r + 1):
		for ix in range(-r, r + 1):
			if float(ix * ix + iy * iy) <= r2:
				draw_rect(Rect2(center.x + float(ix) * px - px * 0.5, center.y + float(iy) * px - px * 0.5, px, px), color)


func _draw() -> void:
	_draw_sky()
	match theme_id():
		"city":
			_draw_city_bg()
		"forest":
			_draw_forest_bg()
		"sweet":
			_draw_sweet_bg()
	if water_rows > 0:
		_draw_water()
	_draw_maze()


func _sun_pos() -> Vector2:
	return Vector2(world_size.x * 0.74, 160.0)


func _draw_sky() -> void:
	# небо с запасом за пределы мира (камера может чуть выходить за границы при малом зуме)
	var area := Rect2(-400.0, -400.0, world_size.x + 800.0, world_size.y + 800.0)
	var bands := 24
	var band_h := area.size.y / float(bands)
	var top_col: Color = theme["sky_top"]
	var bot_col: Color = theme["sky_bottom"]
	for i in bands:
		var t := float(i) / float(bands - 1)
		draw_rect(Rect2(area.position.x, area.position.y + float(i) * band_h, area.size.x, band_h + 1.0), top_col.lerp(bot_col, t))
	# пиксельное солнце / луна
	var sun_col: Color = theme["sun"]
	var sun_pos := _sun_pos()
	if theme_id() == "city":
		# луна: ореол + диск (кратеры дорисует _draw_city_bg)
		_px_circle(sun_pos, 112.0, Color(sun_col.r, sun_col.g, sun_col.b, 0.10), 8.0)
		_px_circle(sun_pos, 92.0, Color(sun_col.r, sun_col.g, sun_col.b, 0.16), 8.0)
		_px_circle(sun_pos, 72.0, sun_col, 8.0)
		_px_circle(sun_pos + Vector2(-26.0, -22.0), 20.0, sun_col.lightened(0.25), 8.0)
	else:
		_px_circle(sun_pos, 110.0, sun_col.darkened(0.15), 8.0)
		_px_circle(sun_pos, 86.0, sun_col, 8.0)
		_px_circle(sun_pos + Vector2(-24.0, -24.0), 22.0, sun_col.lightened(0.25), 8.0)


## Ночной город: звёзды, луна с кратерами, силуэты небоскрёбов с горящими окнами.
func _draw_city_bg() -> void:
	var far: Color = theme["far"]
	var near: Color = theme["near"]
	var moon: Color = theme["sun"]
	var moon_pos := _sun_pos()

	# звёзды (детерминированный «шум», чтобы карта всегда выглядела одинаково)
	for i in 110:
		var sx := fposmod(float(i) * 433.7, world_size.x + 200.0) - 100.0
		var sy := 10.0 + fposmod(float(i) * 197.3, 430.0)
		var ss := 2.0 + float(i % 3) * 2.0
		var sa := 0.45 + 0.2 * float(i % 3)
		draw_rect(Rect2(sx, sy, ss, ss), Color(0.86, 0.9, 1.0, sa))

	# кратеры на луне
	_px_circle(moon_pos + Vector2(-18.0, 18.0), 14.0, moon.darkened(0.13), 8.0)
	_px_circle(moon_pos + Vector2(22.0, -14.0), 11.0, moon.darkened(0.11), 8.0)
	_px_circle(moon_pos + Vector2(-2.0, -30.0), 7.0, moon.darkened(0.09), 8.0)

	var base_y := world_size.y
	# дальние небоскрёбы
	var i := 0
	var x := -160.0
	while x < world_size.x + 80.0:
		var w := 160.0 + float((i * 53) % 7) * 30.0
		var h := 560.0 + float((i * 31) % 5) * 130.0
		draw_rect(Rect2(x, base_y - h, w, h), far)
		draw_rect(Rect2(x, base_y - h, w, 8.0), far.lightened(0.14))
		if i % 3 == 0:
			var ax := x + w * 0.5
			draw_rect(Rect2(ax - 3.0, base_y - h - 56.0, 6.0, 56.0), far.lightened(0.14))
			draw_rect(Rect2(ax - 6.0, base_y - h - 68.0, 12.0, 12.0), Color(1.0, 0.34, 0.3, 0.92))
		x += w + 18.0
		i += 1

	# ближние дома с окнами
	i = 0
	x = -90.0
	while x < world_size.x + 80.0:
		var w2 := 150.0 + float((i * 41) % 5) * 34.0
		var h2 := 380.0 + float((i * 17) % 4) * 120.0
		var r := Rect2(x, base_y - h2, w2, h2)
		draw_rect(r, near)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 8.0), near.lightened(0.22))
		for cx in int(w2 / 36.0):
			for cy in int(h2 / 52.0):
				if (cx + cy + i) % 3 == 0:
					continue
				var wcol := Color(1.0, 0.82, 0.45, 0.74)
				if (cx * 3 + cy + i) % 5 == 0:
					wcol = Color(0.55, 0.9, 1.0, 0.62)
				draw_rect(Rect2(r.position.x + 12.0 + float(cx) * 36.0, r.position.y + 20.0 + float(cy) * 52.0, 12.0, 24.0), wcol)
		x += w2 + 22.0
		i += 1

	# ночная дымка
	for k in 12:
		draw_rect(Rect2(-10.0 + float(k) * 250.0, 230.0 + float(k % 3) * 70.0, 130.0, 10.0), Color(0.45, 0.5, 0.85, 0.1))


## Хвойный лес: облака, дальние и ближние ели (ступенчатые пиксельные ярусы).
func _draw_forest_bg() -> void:
	var far: Color = theme["far"]
	var near: Color = theme["near"]
	var base_y := world_size.y

	# облака
	var n_cloud := int(world_size.x / 300.0) + 3
	for i in n_cloud:
		var cx := 150.0 + float(i) * 300.0
		var cy := 92.0 + float((i * 37) % 5) * 46.0
		_px_circle(Vector2(cx, cy), 44.0, Color(1, 1, 1, 0.85), 8.0)
		_px_circle(Vector2(cx + 52.0, cy + 10.0), 32.0, Color(1, 1, 1, 0.85), 8.0)
		_px_circle(Vector2(cx - 46.0, cy + 14.0), 28.0, Color(1, 1, 1, 0.78), 8.0)

	# дальние ели (в дымке)
	var count_far := int((world_size.x + 200.0) / 240.0) + 2
	for i in count_far:
		var x := 40.0 + float(i) * 240.0 + float((i * 53) % 70)
		var h := 620.0 + float((i * 29) % 4) * 110.0
		var hw := 122.0 + float((i * 13) % 3) * 16.0
		_draw_fir(x, base_y, h, hw, far.lerp(theme["sky_bottom"], 0.2), far.lightened(0.12))

	# ближние ели
	var count_near := int((world_size.x + 200.0) / 250.0) + 2
	for i in count_near:
		var x2 := 170.0 + float(i) * 250.0 + float((i * 37) % 60)
		var h2 := 440.0 + float((i * 23) % 4) * 90.0
		var hw2 := 104.0 + float((i * 17) % 3) * 14.0
		_draw_fir(x2, base_y, h2, hw2, near, near.lightened(0.16))


## Одна ель: ствол + 7 ступенчатых ярусов-«треугольников» (сетка 8 px, свет слева).
func _draw_fir(x: float, base: float, height: float, half_w: float, col: Color, hi: Color) -> void:
	var trunk_h := height * 0.2
	draw_rect(Rect2(x - 14.0, base - trunk_h, 28.0, trunk_h), col.darkened(0.35))
	draw_rect(Rect2(x - 14.0, base - trunk_h, 8.0, trunk_h), col.darkened(0.18))
	var fol_h := height - trunk_h
	var tiers := 7
	var step := 8.0
	for t in tiers:
		var f0 := float(t) / float(tiers)
		var span := fol_h / float(tiers) * 1.5
		var y_bot := base - trunk_h - fol_h * f0
		var y_top := maxf(base - height, y_bot - span)
		var w_bot := half_w * (1.0 - f0 * 0.8)
		var n_rows := maxi(1, int(round((y_bot - y_top) / step)))
		for i in n_rows:
			var k := float(i + 1) / float(n_rows)       # 0..1 к верхушке яруса
			var hw := w_bot * (1.0 - k * 0.86)
			var py := y_bot - float(i + 1) * step
			draw_rect(Rect2(x - hw, py, hw * 2.0, step + 1.0), col)
			draw_rect(Rect2(x - hw, py, maxf(6.0, hw * 0.28), step + 1.0), hi)


func _draw_sweet_bg() -> void:
	# сливочные облака по всему миру
	for i in 22:
		var x := 80.0 + float(i) * 140.0
		var y := 90.0 + float((i * 29) % 6) * 150.0 + float((i * 13) % 3) * 40.0
		_px_circle(Vector2(x, y), 30.0, Color(1, 1, 1, 0.9), 8.0)
		_px_circle(Vector2(x + 34.0, y + 8.0), 22.0, Color(1, 1, 1, 0.9), 8.0)
		_px_circle(Vector2(x - 32.0, y + 10.0), 20.0, Color(1, 1, 1, 0.86), 8.0)

	# шоколадные реки в фоне (волнистые полосы с бликами)
	for row in 2:
		var ry := world_size.y * (0.60 + 0.22 * float(row))
		draw_rect(Rect2(-300.0, ry, world_size.x + 600.0, 84.0), Color("#5a2f1a"))
		draw_rect(Rect2(-300.0, ry, world_size.x + 600.0, 8.0), Color("#8a5230"))
		draw_rect(Rect2(-300.0, ry + 78.0, world_size.x + 600.0, 6.0), Color("#3d1f11"))
		var n_wave := int(world_size.x / 120.0) + 4
		for i in n_wave:
			var rx := float(i) * 120.0 - 60.0 + float((i * 37) % 60)
			draw_rect(Rect2(rx, ry + 20.0 + float((i % 3) * 18), 46.0, 6.0), Color("#7d4a2c"))
			draw_rect(Rect2(rx + 18.0, ry + 8.0 + float((i % 2) * 26), 16.0, 4.0), Color("#b3713c"))

	# леденцы на палочках
	var stick := Color("#f5f0e6")
	var n_pop := int(world_size.x / 340.0) + 1
	for i in n_pop:
		var x2 := 150.0 + float(i) * 340.0
		var top_y := 250.0 + float((i * 41) % 4) * 200.0
		draw_rect(Rect2(x2 - 6.0, top_y, 12.0, 420.0), stick)
		draw_rect(Rect2(x2 - 6.0, top_y, 4.0, 420.0), stick.darkened(0.15))
		_px_circle(Vector2(x2, top_y), 56.0, Color("#442211"), 4.0)
		_px_circle(Vector2(x2, top_y), 50.0, Color("#ff77aa"), 4.0)
		_px_circle(Vector2(x2, top_y), 32.0, Color("#fff2f8"), 4.0)
		_px_circle(Vector2(x2, top_y), 16.0, Color("#ff77aa"), 4.0)


## Вода внизу открытых карт: полосы глубины, светлая кромка, пенные гребни.
func _draw_water() -> void:
	var top_y := water_top_y()
	var w := world_size.x
	var rest := float(water_rows) * CELL + 420.0
	draw_rect(Rect2(-400.0, top_y, w + 800.0, rest), Color("#2f7f9e"))
	draw_rect(Rect2(-400.0, top_y + 48.0, w + 800.0, rest), Color("#236a87"))
	draw_rect(Rect2(-400.0, top_y + 110.0, w + 800.0, rest), Color("#1b5470"))
	draw_rect(Rect2(-400.0, top_y, w + 800.0, 6.0), Color("#a8e6f5"))
	draw_rect(Rect2(-400.0, top_y + 6.0, w + 800.0, 14.0), Color("#56b0cc"))
	for c in range(-8, cols + 8):
		var wx := float(c) * CELL
		var odd: int = posmod(c, 2)
		var off := 14.0 if odd == 0 else 0.0
		draw_rect(Rect2(wx + 6.0 + off, top_y + 12.0 + off * 0.5, 24.0, 4.0), Color("#bdeef9"))
		draw_rect(Rect2(wx + 26.0 - off, top_y + 30.0, 20.0, 4.0), Color("#7fd0e4"))
		draw_rect(Rect2(wx + 10.0 + off, top_y + 62.0, 30.0, 5.0), Color("#2c86a4"))
		if posmod(c, 3) == 0:
			draw_rect(Rect2(wx + 30.0 - off, top_y + 96.0, 16.0, 4.0), Color("#4aa6c2"))


func _draw_maze() -> void:
	var outline: Color = theme["outline"]
	var tid := theme_id()

	# проход 1: тёмная обводка всех блоков (обнажится только на открытых краях)
	for r in rows:
		for c in cols:
			var t := _tile(c, r)
			if t == EMPTY:
				continue
			var x := float(c) * CELL
			var y := float(r) * CELL
			if t == SOLID:
				draw_rect(Rect2(x - 3.0, y - 3.0, CELL + 6.0, CELL + 6.0), outline)
			else:
				draw_rect(Rect2(x - 3.0, y - 3.0, CELL + 6.0, 23.0), outline)

	# проход 2: заливка и детали
	for r in rows:
		for c in cols:
			var t := _tile(c, r)
			if t == SOLID:
				_draw_solid_tile(c, r, tid)
			elif t == PLATFORM:
				_draw_platform_tile(c, r, tid)


func _draw_solid_tile(c: int, r: int, tid: String) -> void:
	var x := float(c) * CELL
	var y := float(r) * CELL
	var fill: Color = theme["solid_fill"] if (c * 7 + r * 3) % 2 == 0 else theme["solid_alt"]
	var top_col: Color = theme["solid_top"]
	var top_hi: Color = theme["solid_top_hi"]
	var line: Color = theme["solid_line"]
	var top_open := _tile(c, r - 1) == EMPTY

	draw_rect(Rect2(x, y, CELL, CELL), fill)

	match tid:
		"city":
			# каменные колонны + красная металлическая кромка с заклёпками
			draw_rect(Rect2(x, y + 26.0, CELL, 3.0), line)
			var jx := 16.0 if (c + r) % 2 == 0 else 30.0
			draw_rect(Rect2(x + jx, y, 3.0, 26.0), line)
			draw_rect(Rect2(x + CELL - jx, y + 29.0, 3.0, 19.0), line)
			if top_open:
				draw_rect(Rect2(x, y, CELL, 12.0), top_col)
				draw_rect(Rect2(x, y, CELL, 4.0), top_hi)
				draw_rect(Rect2(x, y + 12.0, CELL, 3.0), line)
				draw_rect(Rect2(x + 8.0, y + 6.0, 4.0, 4.0), top_hi)
				draw_rect(Rect2(x + 36.0, y + 6.0, 4.0, 4.0), top_hi)
		"forest":
			# каменные блоки с трещинами и мхом
			draw_rect(Rect2(x + 4.0, y + 28.0, 18.0, 3.0), line)
			draw_rect(Rect2(x + 30.0, y + 14.0, 3.0, 14.0), line)
			if (c * 3 + r) % 4 == 0:
				draw_rect(Rect2(x + 10.0, y + 38.0, 12.0, 4.0), line.lightened(0.12))
			if top_open:
				draw_rect(Rect2(x, y, CELL, 9.0), top_col)
				draw_rect(Rect2(x, y, CELL, 3.0), top_hi)
				draw_rect(Rect2(x + 6.0, y - 5.0, 4.0, 6.0), top_col)
				draw_rect(Rect2(x + 26.0, y - 6.0, 4.0, 7.0), top_hi)
		"sweet":
			if r == rows - 1:
				# шоколадный пол внизу
				draw_rect(Rect2(x, y, CELL, CELL), Color("#5a2f1a"))
				draw_rect(Rect2(x + 6.0, y + 18.0, 22.0, 5.0), Color("#6b3a22"))
				draw_rect(Rect2(x + 26.0, y + 32.0, 16.0, 4.0), Color("#7d4a2c"))
				draw_rect(Rect2(x, y, CELL, 6.0), Color("#ff77aa"))
				draw_rect(Rect2(x, y, CELL, 2.0), Color("#ffb3d3"))
			else:
				# вафельная сетка
				draw_rect(Rect2(x, y + 22.0, CELL, 4.0), line)
				draw_rect(Rect2(x + 22.0, y, 4.0, CELL), line)
				if top_open:
					# розовая глазурь с потёками
					draw_rect(Rect2(x, y, CELL, 10.0), top_col)
					draw_rect(Rect2(x, y, CELL, 3.0), top_hi)
					if (c + r) % 2 == 0:
						draw_rect(Rect2(x + 9.0, y + 10.0, 8.0, 11.0), top_col)
						draw_rect(Rect2(x + 11.0, y + 12.0, 3.0, 6.0), top_hi)


func _draw_platform_tile(c: int, r: int, tid: String) -> void:
	var x := float(c) * CELL
	var y := float(r) * CELL
	var top_col: Color = theme["plat_top"]
	var body_col: Color = theme["plat_body"]
	var trim_col: Color = theme["plat_trim"]

	# плита толщиной 16 px
	draw_rect(Rect2(x, y, CELL, 16.0), body_col)
	draw_rect(Rect2(x, y, CELL, 6.0), top_col)
	draw_rect(Rect2(x, y + 12.0, CELL, 4.0), body_col.darkened(0.3))

	match tid:
		"city":
			# красные металлические фермы-раскосы
			draw_rect(Rect2(x + 4.0, y + 6.0, 12.0, 3.0), trim_col)
			draw_rect(Rect2(x + 30.0, y + 6.0, 12.0, 3.0), trim_col)
			draw_rect(Rect2(x + 21.0, y + 6.0, 4.0, 7.0), body_col.lightened(0.22))
		"forest":
			# оранжевая трава на кромке
			draw_rect(Rect2(x + 4.0, y - 6.0, 4.0, 7.0), trim_col)
			draw_rect(Rect2(x + 12.0, y - 4.0, 4.0, 5.0), trim_col.darkened(0.15))
			draw_rect(Rect2(x + 24.0, y - 7.0, 4.0, 8.0), trim_col)
			draw_rect(Rect2(x + 36.0, y - 4.0, 4.0, 5.0), trim_col.darkened(0.15))
		"sweet":
			# глазурь с потёками
			draw_rect(Rect2(x, y - 4.0, CELL, 5.0), trim_col)
			draw_rect(Rect2(x, y - 4.0, CELL, 2.0), trim_col.lightened(0.35))
			draw_rect(Rect2(x + 10.0, y + 4.0, 8.0, 10.0), trim_col)
			draw_rect(Rect2(x + 12.0, y + 6.0, 3.0, 6.0), trim_col.lightened(0.35))
			draw_rect(Rect2(x + 32.0, y + 4.0, 6.0, 7.0), trim_col)


# ---------------------------------------------------------------- эффекты

## Осколки (смерть игрока, попадание).
class Debris extends Node2D:
	var parts: Array = []

	func _process(delta: float) -> void:
		var any_alive := false
		for p in parts:
			if float(p["life"]) <= 0.0:
				continue
			p["life"] = float(p["life"]) - delta
			var v: Vector2 = p["vel"]
			v.y += 1500.0 * delta
			p["vel"] = v
			p["pos"] = (p["pos"] as Vector2) + v * delta
			if float(p["life"]) > 0.0:
				any_alive = true
		queue_redraw()
		if not any_alive:
			queue_free()

	func _draw() -> void:
		for p in parts:
			if float(p["life"]) <= 0.0:
				continue
			var sz: float = p["size"]
			var c: Color = p["color"]
			var fade: float = clampf(float(p["life"]) / 0.5, 0.0, 1.0)
			draw_rect(Rect2(p["pos"] as Vector2, Vector2(sz, sz)), Color(c.r, c.g, c.b, fade))


func spawn_burst(pos: Vector2, color: Color, count: int = 14) -> Debris:
	var d := Debris.new()
	d.z_index = 5
	add_child(d)
	for i in count:
		var ang := randf_range(-PI, 0.0)
		var spd := randf_range(160.0, 520.0)
		d.parts.append({
			"pos": pos + Vector2(randf_range(-12.0, 12.0), randf_range(-12.0, 12.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"size": float(4 * (1 + (i % 3))),
			"color": color if i % 2 == 0 else color.lightened(0.3),
			"life": randf_range(0.35, 0.75),
		})
	return d
