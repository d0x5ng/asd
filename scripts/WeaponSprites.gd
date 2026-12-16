extends RefCounted
class_name WeaponSprites
## Пиксель-арт спрайты оружия 32x32 (без сглаживания, тёмный контур).
## Один источник правды для трёх мест: оружие в лапах (Player), пикап на полу (WeaponPickup)
## и иконка в HUD.
##
## Спрайты заданы битмапами прямо в коде (32 строки по 32 символа):
##   '.' — прозрачно, '#' — контур, 'l' — блик металла, 's'/'m'/'d' — светлый/средний/тёмный металл,
##   'p'/'P' — тёмный пластик, 'T' — латунь (спусковой крючок),
##   'W'/'w'/'o' — дерево / тёмное дерево / блик дерева, 'A' — акцентный цвет оружия.
##
## Внешние спрайты: если положить PNG 32x32 в res://assets/weapons/<id>.png
## (pistol.png, shotgun.png, sniper.png), он автоматически заменит битмап
## (текстура рисуется в том же 32x32-пространстве, filter = Nearest).

const SIZE := 32

const PALETTE: Dictionary = {
	"#": Color("#140f0c"),   # контур (почти чёрный, читается на любом фоне)
	"l": Color("#f8fbff"),   # блик металла
	"s": Color("#dfe6ee"),   # светлый металл
	"m": Color("#9aa6b4"),   # средний металл
	"d": Color("#566270"),   # тёмный металл
	"p": Color("#2b313a"),   # тёмный пластик
	"P": Color("#4d5764"),   # пластик
	"T": Color("#e8bf52"),   # латунь (спусковой крючок)
	"W": Color("#b3713c"),   # дерево
	"w": Color("#7a4826"),   # тёмное дерево
	"o": Color("#d59a5c"),   # блик дерева
}

## Яркие акценты (контрастны красным платформам): жёлтый / оранжевый / голубой / фиолетовый.
const ACCENTS: Dictionary = {
	"pistol": Color("#ffe066"),
	"shotgun": Color("#ffb347"),
	"sniper": Color("#7ef9ff"),
	"plasma": Color("#c77dff"),
}

## Точка хвата (за неё оружие «держится» в лапе и вращается вокруг неё).
const GRIPS: Dictionary = {
	"pistol": Vector2(10.0, 19.0),
	"shotgun": Vector2(13.0, 18.0),
	"sniper": Vector2(13.0, 18.0),
	"plasma": Vector2(11.0, 20.0),
}

## Точка дула в координатах спрайта (отсюда вылетает вспышка/пуля).
const MUZZLES: Dictionary = {
	"pistol": Vector2(30.0, 10.5),
	"shotgun": Vector2(31.0, 10.5),
	"sniper": Vector2(31.0, 11.5),
	"plasma": Vector2(30.5, 12.0),
}

const BITMAPS: Dictionary = {
	# --- Пистолет: компактный, затвор с насечками, целик и мушка, окно выброса,
	#     жёлтая полоса у дула, спусковая скоба с латунным курком, рукоятка с накладками ---
	"pistol": [
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"........##.................##...",
		"........##.................##...",
		"....###########################.",
		"....#ll##ll##ll##llllllllssAAs#.",
		"....#ss##ss##ss##sssssssssssAA#.",
		"....#mm##mm##mm##mmmdddmmsssAA#.",
		"....#mm##mm##mm##mmsssssssssAA#.",
		"....#dd##dd##dd##dddddddddddd#..",
		"....##########################..",
		"....#PPPPPPPddddddddd#..........",
		"....#pppppppddddddddd#..........",
		"....##################..........",
		"....#PPPPPPP##TT....##..........",
		"....#ppppppp##......##..........",
		"....#PPPPPPP##......##..........",
		"....#ppppppp##########..........",
		"....#PPPPPPP#...................",
		"....#ppppppp#...................",
		"....#PPPPPPP#...................",
		"....#ppppppp#...................",
		"....#########...................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
	],
	# --- Дробовик: длинный широкий ствол с бликом и оранжевой муфтой у дула,
	#     деревянный приклад с текстурой, ствольная коробка, деревянное цевьё, спуск ---
	"shotgun": [
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"..............#################.",
		"..............#lllllllllllllss#.",
		"..............#ssssssssssssAAs#.",
		"..............#mmmmmmmmmmmmAAd#.",
		"..............#################.",
		".#############################..",
		".#oooooo#lllllll#ooWWoWoWW#.....",
		".#WWWWWW#mmmmmmm#WWWWWWWWW#.....",
		".#WWWWWW#mmddddm#WoWWWWoWW#.....",
		".#WWWWWW#########WWWWWWWWW#.....",
		".#oWWWWW#.#T#...#########.......",
		".#WWWWWW#.#T#...................",
		".#WWWWWW#.......................",
		".#oooooo#.......................",
		".#WWWWWW#.......................",
		".#WWWWWW#.......................",
		"..#WWWWW#.......................",
		"..#######.......................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
	],
	# --- Снайперка: длинный ствол с голубым акцентом, оптика с линзами и бликом,
	#     крепления прицела, деревянный приклад, коробка с затвором, спусковая скоба ---
	"sniper": [
		"................................",
		"................................",
		"................................",
		".........#############..........",
		".........#dAAlllllAAd#..........",
		".........#AAAlllllAAA#..........",
		".........#AAAdddddAAA#..........",
		".........#dAAdddddAAd#..........",
		"..........###..###..##..........",
		"................################",
		".#oooooo#lllllll#llllllllllllll#",
		".#WWWWWW#mmmmmmm#sssssssssssAAA#",
		".#WWWWWW#mmmmmmm#mmmmmmmmmmmAAA#",
		".#WWWWWW#ddddddd################",
		".#WWWWWW#mmmmmmm#...............",
		".#oWWWWW#mmmmmmm#...............",
		".#WWWWWW#mmddddm#...............",
		".#WWWWWW#########...............",
		".#WWWWWW#.#T#..#................",
		".#WWWWWW#.#T#..#................",
		".#WWWWWW########................",
		".#oWWWWW#.......................",
		".#WWWWWW#.......................",
		".#WWWWWW#.......................",
		"..#WWWWW#.......................",
		"..#######.......................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
	],
	# --- Плазма (фиолетовый энергетический пикап): колба с энергией сверху,
	#     металлический корпус с фиолетовыми катушками, деревянный приклад, эмиттер у дула ---
	"plasma": [
		"................................",
		"................................",
		"................................",
		"................................",
		".........############...........",
		".........#llAAAAAAll#...........",
		".........#AAAllllAAA#...........",
		".........#AAAAddAAAA#...........",
		"......######################....",
		"......#llllllllllllllldAAA#.....",
		".#ooo##sssssssssssssssdAAAA#....",
		".#WWW##mmmmmmAAAddddAAAmmmd#....",
		".#oWW##ddddddAAAddddAAAddAA#....",
		".#WWW##sssssssssssssssdAAAA#....",
		".#WWW##dddddddddddddddddAAA#....",
		".#WWW##dddddddddddddddddddd#....",
		".#WWW#######################....",
		".#WWW#..#PPPPP#..T..............",
		".#WWW#..#ppppp#..T..............",
		".#WWW#..#PPPPP#..T..............",
		".#WWW#..#ppppp#.##T##...........",
		".#WWW#..#PPPPP#.................",
		".#oWW#..#ppppp#.................",
		".#WWW#..#PPPPP#.................",
		".#WWW#..#ppppp#.................",
		".#####..#######.................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
		"................................",
	],
}

static var _tex_cache: Dictionary = {}


## Нормализует id оружия к имени спрайта ("pistol_base" → "pistol").
static func sprite_id(weapon_id: String) -> String:
	if BITMAPS.has(weapon_id) or ResourceLoader.exists("res://assets/weapons/%s.png" % weapon_id):
		return weapon_id
	if weapon_id.begins_with("pistol"):
		return "pistol"
	return "pistol"


static func grip_point(weapon_id: String) -> Vector2:
	return GRIPS.get(sprite_id(weapon_id), Vector2(16.0, 16.0))


static func muzzle_point(weapon_id: String) -> Vector2:
	return MUZZLES.get(sprite_id(weapon_id), Vector2(30.0, 10.0))


static func accent(weapon_id: String) -> Color:
	return ACCENTS.get(sprite_id(weapon_id), Color("#ffe066"))


## Внешняя текстура из res://assets/weapons/<id>.png (или null, если её нет).
static func texture(weapon_id: String) -> Texture2D:
	var sid := sprite_id(weapon_id)
	if _tex_cache.has(sid):
		return _tex_cache[sid] as Texture2D
	var path := "res://assets/weapons/%s.png" % sid
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[sid] = tex
	return tex


## Рисует оружие так, чтобы точка anchor (по умолчанию — хват) оказалась в pos.
## px — масштаб (1.0 = пиксель спрайта = 1 px).
static func draw_weapon(canvas: CanvasItem, weapon_id: String, pos: Vector2, px: float = 1.0, anchor: Vector2 = Vector2(-1.0, -1.0), accent_override: Color = Color(0, 0, 0, 0)) -> void:
	var sid := sprite_id(weapon_id)
	var a := anchor
	if a.x < 0.0:
		a = grip_point(sid)
	var origin := pos - a * px
	var tex := texture(sid)
	if tex != null:
		canvas.draw_texture_rect(tex, Rect2(origin, Vector2(SIZE, SIZE) * px), false)
		return
	var rows: Array = BITMAPS[sid]
	var acc: Color = accent(sid)
	if accent_override.a > 0.0:
		acc = accent_override
	for y in rows.size():
		var row: String = rows[y]
		var x := 0
		var n := row.length()
		while x < n:
			var ch := row[x]
			if ch == "." or ch == " ":
				x += 1
				continue
			# склеиваем подряд идущие одинаковые пиксели в один прямоугольник (оптимизация отрисовки)
			var x2 := x + 1
			while x2 < n and row[x2] == ch:
				x2 += 1
			var col: Color = acc if ch == "A" else (PALETTE.get(ch, Color("#ff00ff")) as Color)
			canvas.draw_rect(Rect2(origin.x + float(x) * px, origin.y + float(y) * px, float(x2 - x) * px, px), col)
			x = x2
