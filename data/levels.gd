extends RefCounted
## The campaign: board looks (biomes) and the levels, played in order.
##
## Maps are 10 rows of 10 characters. Row = y, column = x. The top-left character is the
## far corner of the board, the bottom-right one is the corner nearest the player.
##   .  grass        #  rock (a pillar in the ruins)   ^  tree
##   ~  water        +  gravestone
##   1-4  the heroes, in the order of "heroes"
##   a-f  the monsters, in the order of "monsters"
## Turns alternate between heroes and monsters, starting with the first hero.
## A unit entry is [role, name] or [role, name, colour override].

const MAP_SIZE := 10

const BIOMES := {
	"meadow": {
		"a": Color(0.36, 0.62, 0.33), "b": Color(0.33, 0.58, 0.31), "dry": Color(0.46, 0.6, 0.28),
		"decor": {"tuft": 0.6, "flower": 0.25, "pebble": 0.15},
		"rock": Color(0.55, 0.55, 0.6), "water": Color(0.25, 0.5, 0.78),
		"bg": [Color(0.17, 0.21, 0.30), Color(0.05, 0.06, 0.09), Color(0.10, 0.12, 0.09)],
	},
	"graveyard": {
		"a": Color(0.33, 0.43, 0.34), "b": Color(0.3, 0.4, 0.32), "dry": Color(0.42, 0.42, 0.33),
		"decor": {"tuft": 0.5, "bone": 0.2, "pebble": 0.3},
		"rock": Color(0.5, 0.5, 0.56), "water": Color(0.22, 0.35, 0.5),
		"bg": [Color(0.15, 0.13, 0.24), Color(0.04, 0.04, 0.07), Color(0.08, 0.1, 0.15)],
	},
	"camp": {
		"a": Color(0.56, 0.46, 0.31), "b": Color(0.53, 0.43, 0.29), "dry": Color(0.44, 0.55, 0.28),
		"decor": {"stick": 0.3, "pebble": 0.35, "tuft": 0.35},
		"rock": Color(0.52, 0.49, 0.46), "water": Color(0.25, 0.45, 0.65),
		"bg": [Color(0.26, 0.17, 0.12), Color(0.07, 0.05, 0.04), Color(0.2, 0.1, 0.03)],
	},
	"burrow": {
		"a": Color(0.78, 0.65, 0.42), "b": Color(0.74, 0.61, 0.39), "dry": Color(0.68, 0.52, 0.34),
		"decor": {"hole": 0.25, "pebble": 0.5, "tuft": 0.25},
		"rock": Color(0.64, 0.52, 0.42), "water": Color(0.25, 0.5, 0.7),
		"bg": [Color(0.28, 0.2, 0.14), Color(0.08, 0.06, 0.04), Color(0.15, 0.12, 0.06)],
	},
	"marsh": {
		"a": Color(0.29, 0.46, 0.36), "b": Color(0.27, 0.43, 0.34), "dry": Color(0.34, 0.42, 0.28),
		"decor": {"reed": 0.35, "tuft": 0.4, "mushroom": 0.25},
		"rock": Color(0.43, 0.48, 0.46), "water": Color(0.2, 0.4, 0.42),
		"bg": [Color(0.12, 0.2, 0.2), Color(0.03, 0.06, 0.06), Color(0.08, 0.14, 0.1)],
	},
	"ruins": {
		"a": Color(0.53, 0.54, 0.59), "b": Color(0.49, 0.5, 0.55), "dry": Color(0.42, 0.52, 0.4),
		"decor": {"crack": 0.4, "pebble": 0.3, "tuft": 0.3},
		"rock": Color(0.62, 0.62, 0.68), "water": Color(0.25, 0.45, 0.7), "pillars": true,
		"bg": [Color(0.13, 0.15, 0.26), Color(0.03, 0.04, 0.08), Color(0.08, 0.08, 0.17)],
	},
	"pool": {
		"a": Color(0.36, 0.5, 0.39), "b": Color(0.33, 0.47, 0.37), "dry": Color(0.45, 0.42, 0.5),
		"decor": {"puddle": 0.3, "mushroom": 0.3, "tuft": 0.4},
		"rock": Color(0.45, 0.5, 0.48), "water": Color(0.45, 0.78, 0.2), "bubbles": true,
		"bg": [Color(0.1, 0.19, 0.14), Color(0.03, 0.06, 0.04), Color(0.1, 0.2, 0.08)],
	},
}

const LEVELS := [
	{
		"name": "Mossy Meadow", "biome": "meadow",
		"story": "Slimes are eating the village gardens. Time to chase them off.",
		"heroes": [["knight", "Bram"], ["mage", "Luma"]],
		"monsters": [["slime", "Mossy"], ["slime", "Glob", Color(0.2, 0.75, 0.7)], ["spitter", "Fizz"]],
		"map": [
			"...c......",
			".a........",
			"...#......",
			"b......#..",
			"....##....",
			"....#.....",
			"..#.......",
			"......#..2",
			"........1.",
			"..........",
		],
	},
	{
		"name": "Old Graveyard", "biome": "graveyard",
		"story": "The slimes fled to the old graveyard, and something there shoots back. Wren joins you.",
		"heroes": [["knight", "Bram"], ["mage", "Luma"], ["archer", "Wren"]],
		"monsters": [["skeleton", "Rattle"], ["slime", "Mossy"], ["slime", "Glob", Color(0.2, 0.75, 0.7)], ["spitter", "Fizz"]],
		"map": [
			"..a...+...",
			"+...b.....",
			"..+...++..",
			".c........",
			"...##..+..",
			"..d...#...",
			"+.....#...",
			"...+.....2",
			".~~.....1.",
			".~~....3..",
		],
	},
	{
		"name": "Goblin Camp", "biome": "camp",
		"story": "A goblin shaman has been raising the dead. Ilse comes along to keep you on your feet.",
		"heroes": [["knight", "Bram"], ["archer", "Wren"], ["cleric", "Ilse"]],
		"monsters": [["shaman", "Grub"], ["skeleton", "Rattle"], ["skeleton", "Bones", Color(0.35, 0.3, 0.7)], ["slime", "Glob", Color(0.2, 0.75, 0.7)]],
		"map": [
			"a.^.......",
			"..b..#....",
			".#...#..^.",
			"c...d.....",
			"......##..",
			"..^.......",
			"....#....^",
			".#......3.",
			"......#..1",
			"^.....2...",
		],
	},
	{
		"name": "Beetle Burrows", "biome": "burrow",
		"story": "Grub escaped into the burrows, where the beetles carry bombs. Thorne and her shield go first.",
		"heroes": [["guardian", "Thorne"], ["mage", "Luma"], ["cleric", "Ilse"]],
		"monsters": [["beetle", "Tick"], ["beetle", "Tock", Color(0.15, 0.35, 0.7)], ["shaman", "Grub"], ["spitter", "Fizz"]],
		"map": [
			"..c...#...",
			"#........#",
			"...a..#...",
			".#....b...",
			"....##....",
			"d.....#..#",
			"...#......",
			"........1.",
			".#.....3..",
			"....#...2.",
		],
	},
	{
		"name": "Foggy Marsh", "biome": "marsh",
		"story": "The trail leads through the marsh. Everything you've met so far is waiting in the fog.",
		"heroes": [["knight", "Bram"], ["guardian", "Thorne"], ["archer", "Wren"], ["cleric", "Ilse"]],
		"monsters": [["skeleton", "Rattle"], ["skeleton", "Bones", Color(0.35, 0.3, 0.7)], ["shaman", "Grub"], ["beetle", "Tick"], ["slime", "Mossy"]],
		"map": [
			"....a.....",
			".c...~~..b",
			"....~~~...",
			".e...~..d.",
			"~~.....^..",
			"~~~..^....",
			".~....~~..",
			"..^..~~~..",
			"......~.21",
			"...^..3.4.",
		],
	},
	{
		"name": "Sunken Ruins", "biome": "ruins",
		"story": "Orrin, a summoner, has been watching the ruins. He joins you for the last stretch.",
		"heroes": [["guardian", "Thorne"], ["mage", "Luma"], ["archer", "Wren"], ["summoner", "Orrin"]],
		"monsters": [["shaman", "Grub"], ["skeleton", "Rattle"], ["slime", "Glob", Color(0.2, 0.75, 0.7)], ["beetle", "Tick"], ["skeleton", "Bones", Color(0.35, 0.3, 0.7)], ["spitter", "Fizz"]],
		"map": [
			"..c.#..#..",
			"a...#..#.b",
			"....f.....",
			"##..e..d.#",
			"......#...",
			"..#.......",
			".....##..#",
			".#.......3",
			".......2..",
			"..#..4..1.",
		],
	},
	{
		"name": "Gloop's Pool", "biome": "pool",
		"story": "King Gloop himself rises from the pool. Finish this!",
		"heroes": [["guardian", "Thorne"], ["mage", "Luma"], ["archer", "Wren"], ["summoner", "Orrin"]],
		"monsters": [["king", "King Gloop"], ["slime", "Mossy"], ["beetle", "Tick"], ["slime", "Glob", Color(0.2, 0.75, 0.7)], ["beetle", "Tock", Color(0.15, 0.35, 0.7)]],
		"map": [
			"~~..b...~~",
			"~...a....~",
			"......e...",
			".d..~~..c.",
			"....~~....",
			"..#....#..",
			"..........",
			"~.......3~",
			"~~...2.1~~",
			"~~~.4...~~",
		],
	},
]


## Terrain of a level: {Vector2i: kind} for every blocked tile.
static func terrain(level: Dictionary) -> Dictionary:
	var kinds := {"#": "rock", "~": "water", "^": "tree", "+": "grave"}
	var out := {}
	for y in level["map"].size():
		var row: String = level["map"][y]
		for x in row.length():
			if kinds.has(row[x]):
				out[Vector2i(x, y)] = kinds[row[x]]
	return out


## Starting tiles: {"1": Vector2i, "a": Vector2i, ...}.
static func spawns(level: Dictionary) -> Dictionary:
	var out := {}
	for y in level["map"].size():
		var row: String = level["map"][y]
		for x in row.length():
			if row[x] in "123456abcdef":
				out[row[x]] = Vector2i(x, y)
	return out


## Units in turn order, alternating sides: [{role, name, pos, color (or null)}, ...].
static func roster(level: Dictionary) -> Array:
	var sp := spawns(level)
	var heroes := []
	var monsters := []
	for i in level["heroes"].size():
		heroes.append(entry(level["heroes"][i], sp.get(str(i + 1))))
	for i in level["monsters"].size():
		monsters.append(entry(level["monsters"][i], sp.get("abcdef"[i])))
	var out := []
	for i in maxi(heroes.size(), monsters.size()):
		if i < heroes.size():
			out.append(heroes[i])
		if i < monsters.size():
			out.append(monsters[i])
	return out


static func entry(e: Array, pos) -> Dictionary:
	return {"role": e[0], "name": e[1], "pos": pos, "color": e[2] if e.size() > 2 else null}


## Roles that appear for the first time in level i.
static func new_roles(i: int) -> Array:
	var seen := {}
	for j in i:
		for e in LEVELS[j]["heroes"] + LEVELS[j]["monsters"]:
			seen[e[0]] = true
	var out := []
	for e in LEVELS[i]["heroes"] + LEVELS[i]["monsters"]:
		if not seen.has(e[0]) and not out.has(e[0]):
			out.append(e[0])
	return out
