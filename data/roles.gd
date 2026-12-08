extends RefCounted
## Every spell and every role (heroes and monsters), stored as data.
## Levels place roles on the map; main.gd turns them into units.

# ap: cost · min/max: range · amt: damage or heal roll ([0, 0] = no damage) · heal: heals instead
# col: effect colour · icon: spell button icon
# Optional:
#   fx       projectile: "ball" (default), "arrow", "hook" or "none"
#   cd       cooldown: can be cast once every cd turns
#   los      false = no line of sight needed (default true: rocks, trees and units block)
#   line     true = the target must be in a straight line from the caster
#   target   "unit" (default: any unit), "ally", "enemy", "tile" (any open tile), "empty"
#            (free tile: no unit, terrain or trap) or "self"
#   area     "cross" (target + 4 neighbours) or "square" (target + the 8 tiles around it).
#            Damage hits everyone in the area except the caster; heals only hit allies.
#   push     push the target n tiles away (3 damage per tile it can't travel)
#   pull     pull the target next to the caster
#   dash     the caster dashes next to the target before hitting
#   status   {"poison": [damage, turns], "stun": [0, turns], "slow": [mp, turns],
#             "haste": [mp, turns], "shield": [points, turns]}
#   selfdestruct  the caster dies after casting
#   summon   role to summon on the target tile (target "empty"); limit = how many at once
#   trap     places a trap hidden from the other side on the target tile (target "empty"):
#            the first enemy to step on it takes amt damage and can't move any further
#            this turn. limit = traps at once (the oldest one goes)
# Spells with max range 1 are melee (the caster lunges); others fire a projectile.
const SPELLS := {
	# Heroes
	"Slash":        {"ap": 3, "min": 1, "max": 1, "amt": [9, 13], "heal": false, "col": Color(0.95, 0.95, 1.0), "icon": "slash"},
	"Charge":       {"ap": 3, "min": 2, "max": 3, "amt": [5, 8],  "heal": false, "col": Color(0.6, 0.75, 1.0), "icon": "charge",
		"line": true, "dash": true, "target": "enemy", "cd": 2},
	"Firebolt":     {"ap": 4, "min": 2, "max": 5, "amt": [6, 10], "heal": false, "col": Color(1.0, 0.55, 0.15), "icon": "bolt"},
	"Fireball":     {"ap": 5, "min": 3, "max": 5, "amt": [5, 8],  "heal": false, "col": Color(1.0, 0.4, 0.1),  "icon": "fireball",
		"area": "cross", "target": "tile", "cd": 2},
	"Mend":         {"ap": 3, "min": 0, "max": 3, "amt": [7, 10], "heal": true,  "col": Color(0.45, 1.0, 0.55), "icon": "cross"},
	"Arrow":        {"ap": 3, "min": 3, "max": 7, "amt": [6, 9],  "heal": false, "col": Color(0.95, 0.85, 0.6), "icon": "arrow", "fx": "arrow"},
	"Poison Arrow": {"ap": 4, "min": 2, "max": 6, "amt": [3, 5],  "heal": false, "col": Color(0.55, 0.9, 0.3),  "icon": "poison", "fx": "arrow",
		"status": {"poison": [3, 3]}, "cd": 2},
	"Recoil Shot":  {"ap": 3, "min": 1, "max": 2, "amt": [4, 6],  "heal": false, "col": Color(0.85, 0.8, 0.95), "icon": "recoil", "fx": "arrow",
		"push": 2},
	"Shield Bash":  {"ap": 3, "min": 1, "max": 1, "amt": [5, 7],  "heal": false, "col": Color(0.7, 0.8, 1.0),  "icon": "shield",
		"status": {"stun": [0, 1]}, "cd": 3},
	"Hook":         {"ap": 3, "min": 2, "max": 4, "amt": [0, 0],  "heal": false, "col": Color(0.8, 0.75, 0.6), "icon": "hook", "fx": "hook",
		"line": true, "pull": true, "cd": 2},
	"Bulwark":      {"ap": 2, "min": 0, "max": 2, "amt": [0, 0],  "heal": false, "col": Color(0.5, 0.75, 1.0), "icon": "bulwark", "fx": "none",
		"target": "ally", "status": {"shield": [10, 2]}},
	"Smite":        {"ap": 3, "min": 1, "max": 3, "amt": [4, 7],  "heal": false, "col": Color(1.0, 0.92, 0.5), "icon": "sun"},
	"Prayer":       {"ap": 4, "min": 0, "max": 3, "amt": [5, 8],  "heal": true,  "col": Color(1.0, 0.95, 0.65), "icon": "prayer", "fx": "none",
		"area": "square", "target": "tile"},
	"Haste":        {"ap": 2, "min": 1, "max": 3, "amt": [0, 0],  "heal": false, "col": Color(1.0, 0.85, 0.3), "icon": "haste", "fx": "none",
		"target": "ally", "status": {"haste": [2, 1]}, "cd": 2},
	"Spark":        {"ap": 3, "min": 1, "max": 4, "amt": [5, 8],  "heal": false, "col": Color(0.7, 0.55, 1.0), "icon": "spark"},
	"Turret":       {"ap": 4, "min": 1, "max": 1, "amt": [0, 0],  "heal": false, "col": Color(0.7, 0.55, 1.0), "icon": "turret", "fx": "none",
		"target": "empty", "summon": "turret", "limit": 1, "cd": 3},
	"Snare Trap":   {"ap": 3, "min": 1, "max": 4, "amt": [8, 11], "heal": false, "col": Color(0.9, 0.75, 0.4), "icon": "trap", "fx": "none",
		"target": "empty", "trap": true, "limit": 2},
	"Turret Shot":  {"ap": 3, "min": 1, "max": 4, "amt": [4, 6],  "heal": false, "col": Color(0.75, 0.6, 1.0), "icon": "spark"},
	# Monsters
	"Bite":         {"ap": 3, "min": 1, "max": 1, "amt": [5, 8],  "heal": false, "col": Color(0.95, 0.3, 0.3),  "icon": "bite"},
	"Spit":         {"ap": 4, "min": 2, "max": 4, "amt": [4, 7],  "heal": false, "col": Color(0.7, 0.95, 0.25), "icon": "spit"},
	"Bone Arrow":   {"ap": 4, "min": 3, "max": 6, "amt": [5, 8],  "heal": false, "col": Color(0.92, 0.9, 0.8),  "icon": "arrow", "fx": "arrow"},
	"Hex":          {"ap": 3, "min": 1, "max": 4, "amt": [3, 6],  "heal": false, "col": Color(0.75, 0.35, 0.95), "icon": "hex",
		"status": {"slow": [1, 1]}},
	"Tribal Mend":  {"ap": 3, "min": 0, "max": 4, "amt": [6, 9],  "heal": true,  "col": Color(0.55, 0.95, 0.4), "icon": "cross"},
	"Ward":         {"ap": 2, "min": 0, "max": 4, "amt": [0, 0],  "heal": false, "col": Color(0.65, 0.45, 0.95), "icon": "bulwark", "fx": "none",
		"target": "ally", "status": {"shield": [6, 2]}, "cd": 2},
	"Detonate":     {"ap": 2, "min": 0, "max": 0, "amt": [10, 14], "heal": false, "col": Color(1.0, 0.55, 0.15), "icon": "bomb", "fx": "none",
		"target": "self", "area": "square", "selfdestruct": true},
	"Spawn":        {"ap": 3, "min": 1, "max": 1, "amt": [0, 0],  "heal": false, "col": Color(0.4, 0.9, 0.5), "icon": "spawn", "fx": "none",
		"target": "empty", "summon": "slimelet", "limit": 3, "cd": 3},
	"Nibble":       {"ap": 2, "min": 1, "max": 1, "amt": [3, 5],  "heal": false, "col": Color(0.95, 0.35, 0.3), "icon": "bite"},
	"Slam":         {"ap": 4, "min": 1, "max": 1, "amt": [8, 12], "heal": false, "col": Color(0.55, 0.95, 0.5), "icon": "fist",
		"area": "square", "push": 1},
}

# team: 0 = hero, 1 = monster · kind: how the unit is drawn (see draw/characters.gd)
# ai (monsters): "kite" keeps its distance, "support" stays behind and helps,
#   "bomber" runs into groups of heroes; anything else walks up and attacks.
# explodes: the unit casts Detonate when it dies.
# behaviour: how the AI plays the unit, shown on its card and in the bestiary.
# boss: shown as a boss in the bestiary.
# summon: only appears when summoned (not placed by levels). Summons are played by the AI,
#   act right after their summoner, vanish when it dies and don't count for victory.
const ROLES := {
	# Heroes
	"knight": {"title": "Knight", "team": 0, "kind": "knight", "hp": 40, "ap": 6, "mp": 3,
		"spells": ["Slash", "Charge"], "color": Color(0.25, 0.5, 0.95),
		"lore": "Bram holds the front line. Hits hard up close and takes hits for the others."},
	"mage": {"title": "Mage", "team": 0, "kind": "mage", "hp": 28, "ap": 6, "mp": 3,
		"spells": ["Firebolt", "Fireball", "Mend"], "color": Color(0.65, 0.35, 0.9),
		"lore": "Luma throws fire from a distance and can patch up a friend. Can't hit what's right next to her."},
	"archer": {"title": "Archer", "team": 0, "kind": "archer", "hp": 26, "ap": 6, "mp": 3,
		"spells": ["Arrow", "Poison Arrow", "Recoil Shot"], "color": Color(0.3, 0.62, 0.35),
		"lore": "Wren shoots from very far away. Keep her out of reach: she can't shoot what's close."},
	"guardian": {"title": "Guardian", "team": 0, "kind": "guardian", "hp": 46, "ap": 6, "mp": 3,
		"spells": ["Shield Bash", "Hook", "Bulwark"], "color": Color(0.8, 0.55, 0.2),
		"lore": "Thorne carries a door-sized shield. Slow to kill, and the monsters know it."},
	"cleric": {"title": "Cleric", "team": 0, "kind": "cleric", "hp": 30, "ap": 6, "mp": 3,
		"spells": ["Smite", "Prayer", "Haste"], "color": Color(0.95, 0.78, 0.3),
		"lore": "Ilse keeps everyone standing, and her Smite stings more than it looks."},
	"summoner": {"title": "Summoner", "team": 0, "kind": "summoner", "hp": 24, "ap": 6, "mp": 3,
		"spells": ["Spark", "Turret", "Snare Trap"], "color": Color(0.45, 0.3, 0.75),
		"lore": "Orrin speaks to the runes. Fragile, but he raises turrets and hides snares the monsters never see coming."},
	"turret": {"title": "Rune turret", "team": 0, "kind": "turret", "hp": 15, "ap": 3, "mp": 0,
		"spells": ["Turret Shot"], "color": Color(0.55, 0.4, 0.85), "summon": true,
		"behaviour": "Shoots the closest monster it can see, every turn.",
		"lore": "A stone post with a humming crystal. It can't move, but it shoots whatever comes close."},
	# Monsters
	"slime": {"title": "Slime", "team": 1, "kind": "slime", "hp": 26, "ap": 6, "mp": 3,
		"spells": ["Bite"], "color": Color(0.35, 0.8, 0.35),
		"behaviour": "Walks up to the nearest hero and bites.",
		"lore": "Wobbly, hungry and surprisingly brave. Bites whatever is closest."},
	"spitter": {"title": "Spitter", "team": 1, "kind": "spitter", "hp": 20, "ap": 6, "mp": 3,
		"spells": ["Spit"], "color": Color(0.95, 0.55, 0.2),
		"behaviour": "Looks for a tile 2-4 away from a hero and spits from there.",
		"lore": "A slime that learned to spit acid from a few tiles away."},
	"skeleton": {"title": "Skeleton archer", "team": 1, "kind": "skeleton", "hp": 22, "ap": 6, "mp": 3,
		"spells": ["Bone Arrow"], "color": Color(0.75, 0.2, 0.2), "ai": "kite",
		"behaviour": "Shoots from far away, then backs off. Can't shoot heroes standing close.",
		"lore": "Rattling bones with a long bow. Shoots, then backs away. Corner it: it can't aim at anyone close."},
	"shaman": {"title": "Goblin shaman", "team": 1, "kind": "goblin", "hp": 24, "ap": 6, "mp": 3,
		"spells": ["Hex", "Tribal Mend", "Ward"], "color": Color(0.6, 0.25, 0.6), "ai": "support",
		"behaviour": "Stays behind its friends: heals the hurt ones, shields the ones in danger, hexes heroes.",
		"lore": "Hides behind the others, heals and shields them, and slows heroes with its hex. Take it down first."},
	"beetle": {"title": "Bomb beetle", "team": 1, "kind": "beetle", "hp": 14, "ap": 6, "mp": 4,
		"spells": ["Detonate"], "color": Color(0.75, 0.18, 0.15), "ai": "bomber", "explodes": true,
		"behaviour": "Runs at the biggest group of heroes and blows up. Also explodes when it dies.",
		"lore": "Fast, fragile, and carrying something that fizzes. It blows up next to you, or when it dies: kill it from a distance!"},
	"king": {"title": "Slime king", "team": 1, "boss": true, "kind": "king", "hp": 110, "ap": 8, "mp": 2,
		"spells": ["Slam", "Spawn", "Bite"], "color": Color(0.3, 0.75, 0.45),
		"behaviour": "Slams heroes standing around him, bites, and keeps spawning Slimelets.",
		"lore": "King Gloop rules the pool. Slow, huge, hits like a falling boulder, and keeps budding off little slimes."},
	"slimelet": {"title": "Slimelet", "team": 1, "kind": "slimelet", "hp": 10, "ap": 4, "mp": 3,
		"spells": ["Nibble"], "color": Color(0.45, 0.85, 0.5), "summon": true,
		"behaviour": "Rushes the nearest hero and nibbles.",
		"lore": "A bit of King Gloop with a mind of its own. Small, but it never comes alone."},
}
