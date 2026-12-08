extends Node
## Campaign progress (autoload "Campaign"): which level to play next and how many levels
## have been cleared. Levels unlock in order. Progress is saved to user://save.cfg.

const Levels = preload("res://data/levels.gd")

var level := 0  # index of the level to play
var cleared := 0  # number of levels won, in order
var save_path := "user://save.cfg"


func _ready() -> void:
	load_progress()


func level_count() -> int:
	return Levels.LEVELS.size()


func is_unlocked(i: int) -> bool:
	return i >= 0 and i <= mini(cleared, level_count() - 1)


func is_cleared(i: int) -> bool:
	return i < cleared


func has_next() -> bool:
	return level + 1 < level_count()


## Records a win on level i (unlocking the next one) and saves.
func complete(i: int) -> void:
	if i + 1 > cleared:
		cleared = mini(i + 1, level_count())
		save_progress()


func reset() -> void:
	cleared = 0
	level = 0
	save_progress()


func load_progress() -> void:
	var cf := ConfigFile.new()
	if cf.load(save_path) == OK:
		cleared = clampi(int(cf.get_value("campaign", "cleared", 0)), 0, level_count())


func save_progress() -> void:
	var cf := ConfigFile.new()
	cf.set_value("campaign", "cleared", cleared)
	cf.save(save_path)
