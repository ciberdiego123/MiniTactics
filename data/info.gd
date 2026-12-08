extends RefCounted
## Text about spells and roles, built from the data, for the spell buttons, the unit card,
## the spell tooltips and the bestiary.

const Roles = preload("res://data/roles.gd")
const Levels = preload("res://data/levels.gd")


## One-line description of a spell, built from its data.
static func spell_summary(sn: String) -> String:
	var s = Roles.SPELLS[sn]
	var parts := ["%d AP" % s["ap"]]
	if s.get("target", "") == "self":
		parts.append("on itself")
	else:
		var r := str(s["max"]) if s["min"] == s["max"] else "%d-%d" % [s["min"], s["max"]]
		parts.append("range %s%s" % [r, " in a line" if s.get("line", false) else ""])
	match s.get("area", ""):
		"cross":
			parts.append("cross area")
		"square":
			parts.append("3x3 area")
	if s["amt"][1] > 0 and not s.get("trap", false):
		parts.append(("heals %d-%d" if s["heal"] else "%d-%d damage") % [s["amt"][0], s["amt"][1]])
	if s.get("dash", false):
		parts.append("dashes next to the target")
	if s.has("push"):
		parts.append("pushes back %d" % s["push"])
	if s.get("pull", false):
		parts.append("pulls the target in")
	var st: Dictionary = s.get("status", {})
	for k in st:
		match k:
			"poison":
				parts.append("poison %d per turn for %d turns" % st[k])
			"stun":
				parts.append("stuns for a turn")
			"slow":
				parts.append("-%d MP next turn" % st[k][0])
			"haste":
				parts.append("+%d MP next turn" % st[k][0])
			"shield":
				parts.append("shield of %d for %d turns" % st[k])
	if s.has("summon"):
		var r: Dictionary = Roles.ROLES[s["summon"]]
		parts.append("summons a %s (%d HP)" % [r["title"].to_lower(), r["hp"]])
		if s.get("limit", 99) < 99:
			parts.append("%d at a time" % s["limit"])
	if s.get("trap", false):
		parts.append("hidden trap: stops the first enemy on it and deals %d-%d" % [s["amt"][0], s["amt"][1]])
		parts.append("up to %d traps" % s.get("limit", 99))
	if s.get("target", "") == "ally":
		parts.append("allies only")
	if s.get("selfdestruct", false):
		parts.append("the caster dies")
	if s.get("cd", 0) > 1:
		parts.append("once every %d turns" % s["cd"])
	return ", ".join(parts)


## The spell explained line by line: [[label, text], ...].
static func spell_details(sn: String) -> Array:
	var s: Dictionary = Roles.SPELLS[sn]
	var rows := []
	var target: String = s.get("target", "unit")
	# Range
	var r := ""
	if target == "self":
		r = "on itself"
	else:
		if s["max"] == 1 and s["min"] == 1:
			r = "1 (next to the caster)"
		else:
			r = str(s["max"]) if s["min"] == s["max"] else "%d-%d" % [s["min"], s["max"]]
			if s["min"] == 0:
				r += ", the caster included"
		if s.get("line", false):
			r += ", in a straight line"
		if not s.get("los", true):
			r += ", ignores line of sight"
		elif s["max"] > 1:
			r += ", needs line of sight"
	rows.append(["Range", r])
	# Target
	var t := ""
	match target:
		"enemy":
			t = "an enemy"
		"ally":
			t = "an ally or itself" if s["min"] == 0 else "an ally"
		"tile":
			t = "any open tile"
		"empty":
			t = "an empty tile"
		"self":
			t = ""
		_:
			t = "any unit, friend or foe"
	if t != "":
		rows.append(["Target", t])
	match s.get("area", ""):
		"cross":
			rows.append(["Area", "cross: the tile and the 4 next to it" + area_note(s)])
		"square":
			rows.append(["Area", ("3x3: every tile around the caster" if target == "self" else "3x3: the tile and the 8 around it") + area_note(s)])
	rows.append(["Effect", effect_text(s)])
	if s.get("cd", 0) > 1:
		rows.append(["Cooldown", "once every %d turns" % s["cd"]])
	return rows


static func area_note(s: Dictionary) -> String:
	if s["heal"]:
		return " (heals allies only)"
	if s["amt"][1] > 0:
		return " (hits friends too)"
	return ""


## What the spell does, as one sentence.
static func effect_text(s: Dictionary) -> String:
	var parts := []
	if s.has("summon"):
		var r: Dictionary = Roles.ROLES[s["summon"]]
		parts.append("summons a %s (%d HP) that acts on its own right after its summoner, %d at a time" % [r["title"].to_lower(), r["hp"], s.get("limit", 1)])
	elif s.get("trap", false):
		parts.append("hides a trap: the first enemy to step on it takes %d-%d damage and can't move any further. Up to %d traps" % [s["amt"][0], s["amt"][1], s.get("limit", 99)])
	elif s["amt"][1] > 0:
		parts.append(("heals %d-%d" if s["heal"] else "%d-%d damage") % [s["amt"][0], s["amt"][1]])
	if s.get("dash", false):
		parts.append("dashes next to the target first")
	if s.has("push"):
		parts.append("pushes back %d tile%s (3 damage for each tile blocked)" % [s["push"], "" if s["push"] == 1 else "s"])
	if s.get("pull", false):
		parts.append("pulls the target next to the caster")
	var st: Dictionary = s.get("status", {})
	for k in st:
		parts.append(status_phrase(k, st[k]))
	if s.get("selfdestruct", false):
		parts.append("the caster dies")
	if parts.is_empty():
		return "-"
	var out := ", ".join(parts)
	return out[0].to_upper() + out.substr(1)


static func status_phrase(kind: String, v: Array) -> String:
	match kind:
		"poison":
			return "poison: %d damage at the start of each turn for %d turns (ignores shields)" % v
		"stun":
			return "stun: skips its next turn"
		"slow":
			return "slow: -%d MP next turn" % v[0]
		"haste":
			return "haste: +%d MP next turn" % v[0]
		"shield":
			return "shield of %d for %d turns (absorbs damage)" % v
	return kind


## "Hero", "Summon", "Monster" or "Boss".
static func role_kind(role: String) -> String:
	var r: Dictionary = Roles.ROLES[role]
	if r.get("summon", false):
		return "Hero summon" if r["team"] == 0 else "Monster summon"
	if r.get("boss", false):
		return "Boss"
	return "Hero" if r["team"] == 0 else "Monster"


## Roles that summon this one (empty unless it is a summon).
static func summoners_of(role: String) -> Array:
	var out := []
	for rid in Roles.ROLES:
		for sn in Roles.ROLES[rid]["spells"]:
			if Roles.SPELLS[sn].get("summon", "") == role and not out.has(rid):
				out.append(rid)
	return out


## Where a role shows up: [{level, name}, ...] in level order. Summons show up wherever
## their summoner does.
static func appearances(role: String) -> Array:
	var out := []
	var by := summoners_of(role)
	for i in Levels.LEVELS.size():
		var lv: Dictionary = Levels.LEVELS[i]
		for e in lv["heroes"] + lv["monsters"]:
			if e[0] == role:
				out.append({"level": i, "name": e[1]})
			elif by.has(e[0]):
				out.append({"level": i, "name": Roles.ROLES[role]["title"]})
				break
	return out


## First level (0-based) a role appears in, or -1.
static func first_level(role: String) -> int:
	var a := appearances(role)
	return a[0]["level"] if not a.is_empty() else -1


## Unique names a role goes by, e.g. ["Mossy", "Glob"].
static func names_of(role: String) -> Array:
	var out := []
	for a in appearances(role):
		if not out.has(a["name"]):
			out.append(a["name"])
	return out


## "Levels 1, 2 and 5" (1-based, as shown to the player).
static func levels_text(role: String) -> String:
	var ls := []
	for a in appearances(role):
		var n := str(a["level"] + 1)
		if not ls.has(n):
			ls.append(n)
	if ls.is_empty():
		return ""
	if ls.size() == 1:
		return "Level " + ls[0]
	return "Levels " + ", ".join(ls.slice(0, ls.size() - 1)) + " and " + ls[-1]
